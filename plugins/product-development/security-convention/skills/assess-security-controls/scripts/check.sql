-- psql variable :policy is a JSON document validated by check.py.
WITH
policy AS (SELECT :'policy'::jsonb AS spec),
settings AS (
    SELECT current_setting('server_version_num')::integer AS version,
           CASE WHEN current_setting('server_version_num')::integer >= 160000
                THEN 'SET' ELSE 'MEMBER' END AS switch_privilege,
           (SELECT oid FROM pg_database WHERE datname = current_database()) AS db_oid
),
db AS (SELECT d.* FROM pg_database d JOIN settings s ON d.oid = s.db_oid),
roles AS (
    SELECT kind, expected.name, r.*
    FROM policy, jsonb_each_text(spec->'roles') AS expected(kind, name)
    LEFT JOIN pg_roles r ON r.rolname = expected.name
),
actors AS (SELECT * FROM roles WHERE kind IN ('app', 'reader')),
-- A login can exercise inherited privileges again after switching roles.
as_role AS (
    SELECT a.kind, r.oid
    FROM actors a CROSS JOIN settings s JOIN pg_roles r
      ON a.oid = r.oid OR pg_has_role(a.oid, r.oid, s.switch_privilege)
),
schemas AS (
    SELECT expected.name, n.oid FROM policy,
    jsonb_array_elements_text(spec->'schemas') AS expected(name)
    LEFT JOIN pg_namespace n ON n.nspname = expected.name
),
extension_members AS (
    SELECT classid, objid FROM pg_depend
    WHERE deptype = 'e' AND refclassid = 'pg_extension'::regclass AND objsubid = 0
),
user_namespaces AS (
    SELECT oid, nspname FROM pg_namespace
    WHERE left(nspname, 3) <> 'pg_' AND (nspname <> 'information_schema' OR oid >= 16384)
),
user_tables AS (
    SELECT c.oid, format('%I.%I', n.nspname, c.relname) AS target,
           c.relrowsecurity AND c.relforcerowsecurity AS forced
    FROM user_namespaces n JOIN pg_class c ON c.relnamespace = n.oid
    WHERE c.relkind IN ('r','p','f') AND NOT EXISTS (
        SELECT 1 FROM extension_members e WHERE e.classid = 'pg_class'::regclass AND e.objid = c.oid
    )
),
relations AS (
    SELECT c.*, format('%I.%I', s.name, c.relname) AS target
    FROM schemas s JOIN pg_class c ON c.relnamespace = s.oid
    WHERE c.relkind IN ('r','p','v','m','S','f')
),
routines AS (
    SELECT p.*, format('%I.%I(%s)', s.name, p.proname, pg_get_function_identity_arguments(p.oid)) AS target
    FROM schemas s JOIN pg_proc p ON p.pronamespace = s.oid
    WHERE p.prokind IN ('f','p','w')
),
expected_relations AS (
    SELECT scope.kind, t.name, r.oid
    FROM policy, (VALUES ('audit'), ('views')) AS scope(kind)
    CROSS JOIN LATERAL jsonb_array_elements_text(spec->scope.kind) AS t(name)
    LEFT JOIN relations r ON r.target = t.name AND CASE scope.kind
        WHEN 'audit' THEN r.relkind IN ('r','p')
        WHEN 'views' THEN r.relkind = 'v' END
),
coverage AS (
    SELECT s.version,
           s.version BETWEEN 150000 AND 199999
           AND EXISTS (SELECT 1 FROM relations WHERE relkind IN ('r','p'))
           AND NOT EXISTS (SELECT 1 FROM roles WHERE oid IS NULL)
           AND NOT EXISTS (SELECT 1 FROM schemas WHERE oid IS NULL)
           AND NOT EXISTS (SELECT 1 FROM expected_relations WHERE oid IS NULL)
           AND NOT EXISTS (SELECT 1 FROM policy, jsonb_each(spec->'access') e
                           WHERE NOT EXISTS (SELECT 1 FROM relations r WHERE r.target = e.key))
           AND NOT EXISTS (SELECT 1 FROM policy, jsonb_each(spec->'definers') e
                           WHERE NOT EXISTS (SELECT 1 FROM routines f WHERE f.target = e.key AND f.prosecdef))
           AND NOT EXISTS (
               SELECT 1 FROM policy,
               jsonb_array_elements_text(spec->'public_creators' || spec->'trusted_writers' || spec->'extra_power_roles'
                   || coalesce((SELECT jsonb_agg(names.name)
                                FROM jsonb_each(spec->'definers') d
                                CROSS JOIN LATERAL jsonb_array_elements_text(d.value) names(name)), '[]'::jsonb)
               ) t(name)
               WHERE NOT EXISTS (SELECT 1 FROM pg_roles r WHERE r.rolname = t.name)
           )
           AS complete
    FROM settings s
),
role_options AS (
    SELECT a.kind, split_part(option, '=', 1) AS name,
           substr(option, strpos(option, '=') + 1) AS value
    FROM actors a CROSS JOIN settings s JOIN pg_db_role_setting cfg
         ON cfg.setrole = a.oid AND cfg.setdatabase = s.db_oid
    CROSS JOIN LATERAL unnest(cfg.setconfig) AS option
),
limits AS (
    SELECT a.kind, e.key, e.value::numeric AS max_ms,
           CASE WHEN o.value ~ '^[0-9]+$' THEN o.value::numeric
                ELSE extract(epoch FROM o.value::interval) * 1000 END AS ms
    FROM actors a CROSS JOIN policy CROSS JOIN LATERAL jsonb_each_text(spec->'timeouts_ms') e
    LEFT JOIN role_options o ON o.kind = a.kind AND o.name = e.key
),
-- Resolve the login default: role + database, role, then database.
search_paths AS (
    SELECT DISTINCT ON (a.kind) a.kind, substr(option, length('search_path=') + 1) AS value
    FROM actors a CROSS JOIN settings s JOIN pg_db_role_setting cfg
      ON cfg.setrole IN (0, a.oid) AND cfg.setdatabase IN (0, s.db_oid)
    CROSS JOIN LATERAL unnest(cfg.setconfig) AS option
    WHERE a.oid IS NOT NULL AND starts_with(option, 'search_path=')
    ORDER BY a.kind, (cfg.setrole <> 0) DESC, (cfg.setdatabase <> 0) DESC
),
paths AS (
    SELECT CASE WHEN spec->>'trusted_schema' IS NULL THEN 'pg_catalog, pg_temp'
                ELSE format('pg_catalog, %I, pg_temp', spec->>'trusted_schema') END AS expected,
           NOT EXISTS (
               SELECT 1 FROM schemas n CROSS JOIN pg_roles r CROSS JOIN settings s
               WHERE n.name = spec->>'trusted_schema'
               AND NOT r.rolsuper
               AND NOT (spec->'trusted_writers' ? r.rolname::text)
               AND EXISTS (
                   SELECT 1 FROM pg_roles assumed
                   WHERE pg_has_role(r.oid, assumed.oid, s.switch_privilege)
                   AND has_schema_privilege(assumed.oid, n.oid, 'CREATE')
               )
           )
           AND NOT EXISTS (
               SELECT 1 FROM schemas s JOIN pg_namespace n ON n.oid = s.oid
               CROSS JOIN LATERAL aclexplode(coalesce(n.nspacl, acldefault('n', n.nspowner))) acl
               WHERE s.name = spec->>'trusted_schema' AND acl.grantee = 0 AND acl.privilege_type = 'CREATE'
           ) AS protected
    FROM policy
),
creators AS (
    SELECT r.oid, r.rolname FROM roles r WHERE r.kind IN ('migration','operations')
),
default_acls AS (
    SELECT c.rolname, s.name, k.label,
           NOT EXISTS (
               SELECT 1 FROM pg_default_acl d
               CROSS JOIN LATERAL aclexplode(d.defaclacl) acl
               WHERE d.defaclrole = c.oid AND d.defaclobjtype = k.objtype
               AND d.defaclnamespace = s.oid AND acl.grantee = 0
           ) AND NOT EXISTS (
               SELECT 1 FROM aclexplode(coalesce(
                   (SELECT defaclacl FROM pg_default_acl
                    WHERE defaclrole = c.oid AND defaclnamespace = 0 AND defaclobjtype = k.objtype),
                   acldefault(k.acltype, c.oid))) acl
               WHERE acl.grantee = 0
           ) AS ok
    FROM creators c CROSS JOIN schemas s
    CROSS JOIN (VALUES ('table', 'r'::"char", 'r'::"char"),
                       ('sequence', 'S'::"char", 's'::"char"),
                       ('routine', 'f'::"char", 'f'::"char")) k(label,objtype,acltype)
    WHERE c.oid IS NOT NULL AND s.oid IS NOT NULL
),
privileges AS (
    SELECT a.kind, r.target, privilege.name,
           bool_or(CASE WHEN r.relkind = 'S'
                  THEN has_sequence_privilege(a.oid, r.oid, privilege.name)
                  ELSE has_table_privilege(a.oid, r.oid, privilege.name)
                    OR CASE WHEN privilege.name IN ('SELECT','INSERT','UPDATE','REFERENCES')
                            THEN has_any_column_privilege(a.oid, r.oid, privilege.name) ELSE false END
                  END AND has_schema_privilege(a.oid, r.relnamespace, 'USAGE')) AS available
    FROM as_role a CROSS JOIN relations r CROSS JOIN settings s
    CROSS JOIN LATERAL unnest(CASE WHEN r.relkind = 'S' THEN ARRAY['USAGE','SELECT','UPDATE']
        ELSE ARRAY['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER']
             || CASE WHEN s.version >= 170000 THEN ARRAY['MAINTAIN'] ELSE ARRAY[]::text[] END
        END) privilege(name)
    GROUP BY a.kind, r.target, privilege.name
),
reviewed_roles AS (
    SELECT r.* FROM pg_roles r CROSS JOIN policy
    WHERE (r.rolcanlogin AND left(r.rolname, 3) <> 'pg_')
       OR EXISTS (SELECT 1 FROM roles e WHERE e.oid = r.oid)
),
role_powers AS (
    SELECT a.rolname, p.power
    FROM reviewed_roles a CROSS JOIN pg_roles r CROSS JOIN settings s
    CROSS JOIN LATERAL (VALUES ('SUPERUSER', r.rolsuper), ('CREATEROLE', r.rolcreaterole),
        ('CREATEDB', r.rolcreatedb), ('REPLICATION', r.rolreplication), ('BYPASSRLS', r.rolbypassrls)
    ) p(power, enabled)
    WHERE p.enabled AND (a.oid = r.oid OR (NOT a.rolsuper AND pg_has_role(a.oid, r.oid, s.switch_privilege)))
    UNION
    SELECT a.rolname, 'member:' || r.rolname
    FROM reviewed_roles a CROSS JOIN pg_roles r CROSS JOIN policy
    WHERE (left(r.rolname, 3) = 'pg_' OR (spec->'extra_power_roles') ? r.rolname::text)
      AND (a.oid = r.oid OR (NOT a.rolsuper AND pg_has_role(a.oid, r.oid, 'MEMBER')))
),
policy_definitions AS (
    SELECT t.target, p.polname, p.polcmd, p.polpermissive, who.names,
           pg_get_expr(p.polqual, p.polrelid) AS using_expr,
           pg_get_expr(p.polwithcheck, p.polrelid) AS check_expr
    FROM user_tables t JOIN pg_policy p ON p.polrelid = t.oid
    CROSS JOIN LATERAL (
        SELECT array_agg(role_name ORDER BY role_name COLLATE "C") AS names
        FROM (SELECT DISTINCT CASE WHEN id = 0 THEN 'PUBLIC' ELSE quote_ident(pg_get_userbyid(id)) END AS role_name
              FROM unnest(p.polroles) AS roles(id)) AS names
    ) who
),
policy_facts AS (
    SELECT d.target, d.polname AS name, d.polcmd AS command, d.polpermissive AS permissive, d.names AS roles,
           encode(sha256(convert_to(jsonb_build_array(d.polcmd, d.polpermissive, d.names,
               d.using_expr, d.check_expr)::text, 'UTF8')), 'hex') AS fingerprint,
           u.expr = 'true' AS using_true, w.expr = 'true' AS check_true,
           strpos(u.expr, subject.call) > 0 AS using_subject, strpos(w.expr, subject.call) > 0 AS check_subject
    FROM policy_definitions d CROSS JOIN policy
    CROSS JOIN LATERAL (SELECT 'current_setting(' || quote_literal(spec->>'rls_subject_setting') AS call) subject
    CROSS JOIN LATERAL (SELECT CASE WHEN d.polcmd <> 'a' THEN coalesce(d.using_expr, 'true') END AS expr) u
    CROSS JOIN LATERAL (SELECT CASE WHEN d.polcmd IN ('*','a','w')
                                  THEN coalesce(d.check_expr, d.using_expr, 'true') END AS expr) w
),
checks(item, target, ok) AS (
    SELECT 'coverage', '対象一覧と対応版', CASE WHEN complete THEN true END FROM coverage
    UNION ALL
    SELECT 'connection-limit', a.kind, a.rolconnlimit BETWEEN 1 AND (spec->'connection_limits'->>a.kind)::int
    FROM actors a CROSS JOIN policy
    UNION ALL
    SELECT 'timeouts', kind || '/' || key, ms > 0 AND ms <= max_ms FROM limits
    UNION ALL
    SELECT 'role-separation', a.kind || '/' || b.kind,
           CASE WHEN a.oid IS NOT NULL AND b.oid IS NOT NULL
                THEN (a.kind NOT IN ('app','reader') OR a.rolcanlogin)
                 AND NOT pg_has_role(a.oid, b.oid, 'MEMBER') END
    FROM roles a JOIN roles b ON a.kind <> b.kind
    WHERE a.kind IN ('app','reader')
    UNION ALL
    SELECT 'role-separation', 'migration/operations',
           CASE WHEN a.oid IS NOT NULL AND b.oid IS NOT NULL THEN a.oid <> b.oid END
    FROM roles a CROSS JOIN roles b WHERE a.kind = 'migration' AND b.kind = 'operations'
    UNION ALL
    SELECT 'table-owner', a.kind || '/' || r.target, NOT bool_or(pg_has_role(a.oid, r.relowner, 'USAGE'))
    FROM relations r CROSS JOIN as_role a WHERE r.relkind IN ('r','p','f')
    GROUP BY a.kind, r.target
    UNION ALL
    SELECT 'credential-expiry', a.kind,
           CASE WHEN a.oid IS NOT NULL THEN a.rolcanlogin AND coalesce(
               isfinite(a.rolvaliduntil) AND a.rolvaliduntil > now()
               AND a.rolvaliduntil <= now() + make_interval(days => (spec->>'max_password_days')::int),
               false) END
    FROM roles a CROSS JOIN policy WHERE (spec->'password_roles') ? a.kind
    UNION ALL
    SELECT 'public-schema', 'PUBLIC', NOT EXISTS (
        SELECT 1 FROM aclexplode(coalesce(n.nspacl, acldefault('n', n.nspowner))) acl
        WHERE acl.grantee = 0 AND acl.privilege_type = 'CREATE'
    ) FROM pg_namespace n WHERE n.nspname = 'public'
    UNION ALL
    SELECT 'public-schema', '未許可ロール', NOT EXISTS (
        SELECT 1 FROM pg_roles r CROSS JOIN settings s
        WHERE NOT r.rolsuper AND NOT (spec->'public_creators' ? r.rolname::text)
        AND EXISTS (
            SELECT 1 FROM pg_roles assumed WHERE pg_has_role(r.oid, assumed.oid, s.switch_privilege)
            AND has_schema_privilege(assumed.oid, n.oid, 'CREATE')
        )
    ) FROM pg_namespace n CROSS JOIN policy WHERE n.nspname = 'public'
    UNION ALL
    SELECT 'search-path', a.kind, CASE WHEN o.value IS NOT NULL THEN o.value = p.expected AND p.protected END
    FROM actors a CROSS JOIN paths p LEFT JOIN search_paths o ON o.kind = a.kind
    UNION ALL
    SELECT 'public-db', 'CONNECT/TEMPORARY', NOT EXISTS (
        SELECT 1 FROM aclexplode(coalesce(datacl, acldefault('d', datdba))) acl WHERE acl.grantee = 0
    ) FROM db
    UNION ALL
    SELECT 'public-relations', r.target, NOT EXISTS (
        SELECT 1 FROM aclexplode(coalesce(r.relacl, acldefault(
            (CASE WHEN r.relkind = 'S' THEN 's' ELSE 'r' END)::"char", r.relowner))) acl WHERE acl.grantee = 0
    ) AND NOT EXISTS (
        SELECT 1 FROM pg_attribute a CROSS JOIN LATERAL aclexplode(a.attacl) acl
        WHERE a.attrelid = r.oid AND a.attnum > 0 AND NOT a.attisdropped AND acl.grantee = 0
    ) FROM relations r
    UNION ALL
    SELECT 'public-routines', f.target, NOT EXISTS (
        SELECT 1 FROM aclexplode(coalesce(f.proacl, acldefault('f', f.proowner))) acl WHERE acl.grantee = 0
    ) FROM routines f
    UNION ALL
    SELECT 'default-privileges', rolname || '/' || name || '/' || label, ok FROM default_acls
    UNION ALL
    SELECT 'audit-integrity', p.kind || '/' || p.target || '/' || p.name,
           p.available = (p.kind = 'app' AND p.name = 'INSERT')
    FROM privileges p JOIN expected_relations e ON e.name = p.target AND e.kind = 'audit'
    UNION ALL
    SELECT 'reach', p.kind || '/' || p.target || '/' || p.name,
           NOT p.available OR (p.kind <> 'reader' OR p.name = 'SELECT')
                            AND coalesce((spec->'access'->p.target->p.kind) ? p.name, false)
    FROM privileges p CROSS JOIN policy WHERE NOT (spec->'audit' ? p.target)
    UNION ALL
    SELECT 'view-invoker', r.target, coalesce(r.reloptions @> ARRAY['security_invoker=true'], false)
    FROM relations r JOIN expected_relations e ON e.oid = r.oid AND e.kind = 'views'
    UNION ALL
    SELECT 'definer-path', f.target, coalesce(f.proconfig @> ARRAY['search_path=' || p.expected], false) AND p.protected
    FROM routines f CROSS JOIN paths p WHERE f.prosecdef
    UNION ALL
    SELECT 'definer-execute', f.target,
           (spec->'definers') ? f.target AND NOT EXISTS (
               SELECT 1 FROM pg_roles r
               WHERE r.rolcanlogin AND NOT r.rolsuper
               AND NOT (spec->'definers'->f.target ? r.rolname::text)
               AND EXISTS (
                   SELECT 1 FROM pg_roles assumed WHERE pg_has_role(r.oid, assumed.oid, s.switch_privilege)
                   AND has_schema_privilege(assumed.oid, f.pronamespace, 'USAGE')
                   AND has_function_privilege(assumed.oid, f.oid, 'EXECUTE')
               )
           )
    FROM routines f CROSS JOIN policy CROSS JOIN settings s WHERE f.prosecdef
    UNION ALL
    SELECT 'extensions', e.extname::text, spec->'extensions' ? e.extname::text FROM pg_extension e CROSS JOIN policy
    UNION ALL
    SELECT 'log-settings', name, setting = expected
    FROM (VALUES ('log_parameter_max_length','0'), ('log_parameter_max_length_on_error','0'),
                 ('log_statement','none'), ('log_min_error_statement','panic'),
                 ('log_min_duration_statement','-1'), ('log_min_duration_sample','-1'),
                 ('log_transaction_sample_rate','0')) e(name,expected)
    LEFT JOIN pg_settings USING (name)
)
SELECT jsonb_build_object(
    'server_major', c.version / 10000, 'coverage_complete', c.complete,
    'declarations', jsonb_build_object('roles', spec->'roles', 'login_roles', spec->'login_roles',
        'schemas', spec->'schemas', 'rls', spec->'rls', 'rls_policy_reviews', spec->'rls_policy_reviews',
        'rls_subject_setting', spec->'rls_subject_setting'),
    'inventory', jsonb_build_object(
        'schemas', ARRAY(SELECT nspname FROM user_namespaces n WHERE n.oid <> 2200 AND NOT EXISTS (
            SELECT 1 FROM extension_members e WHERE e.classid = 'pg_namespace'::regclass AND e.objid = n.oid)),
        'tables', ARRAY(SELECT to_jsonb(t) - 'oid' FROM user_tables t),
        'roles', ARRAY(SELECT jsonb_build_object('name', a.rolname, 'powers', ARRAY(
            SELECT p.power FROM role_powers p WHERE p.rolname = a.rolname ORDER BY p.power)) FROM reviewed_roles a),
        'policies', ARRAY(SELECT to_jsonb(p) FROM policy_facts p)
    ),
    'catalog', coalesce((SELECT jsonb_object_agg(item, result) FROM (
        SELECT item, jsonb_build_object(
                    'checked', count(ok),
                    'violations', coalesce(jsonb_agg(target ORDER BY target) FILTER (WHERE NOT ok), '[]'::jsonb),
                    'unknown', coalesce(jsonb_agg(target ORDER BY target) FILTER (WHERE ok IS NULL), '[]'::jsonb)
               ) AS result
        FROM checks GROUP BY item
    ) grouped), '{}'::jsonb)
)
FROM coverage c CROSS JOIN policy;
