-- Inspect parsed rules only. Credential-related options and values are excluded.
WITH policy AS (SELECT :'policy'::jsonb AS spec),
rules AS (
    SELECT type, address, netmask, auth_method, error IS NOT NULL AS invalid, line_number
    FROM pg_hba_file_rules
),
allowed AS (SELECT * FROM rules WHERE NOT invalid AND auth_method <> 'reject'),
hosts AS (
    SELECT *
    FROM allowed WHERE type <> 'local'
),
checks(item, target, ok) AS (
    SELECT 'hba-auth', type || ':' || line_number, h.spec->'hba_methods' ? auth_method
    FROM allowed CROSS JOIN policy h
    UNION ALL
    SELECT 'hba-cidr', type || ':' || line_number,
           CASE WHEN address = 'all' THEN false
                WHEN netmask IS NULL THEN null
                ELSE EXISTS (
                    SELECT 1 FROM jsonb_array_elements_text(h.spec->'hba_cidrs') AS cidr(value)
                    WHERE family(address::inet) = family(cidr.value::inet)
                      AND address::inet <<= cidr.value::inet
                      AND (netmask::inet & netmask(cidr.value::inet)) = netmask(cidr.value::inet)
                ) END
    FROM hosts CROSS JOIN policy h
    UNION ALL
    SELECT 'hba-tls', type || ':' || line_number,
           type = 'hostssl' AND current_setting('ssl') = 'on'
    FROM hosts
    UNION ALL
    SELECT item, 'HBA ファイルの構文', NULL::boolean
    FROM (VALUES ('hba-auth'), ('hba-cidr'), ('hba-tls')) c(item)
    WHERE EXISTS (SELECT 1 FROM rules WHERE invalid)
)
SELECT coalesce(jsonb_object_agg(item, result), '{}'::jsonb)
FROM (
    SELECT item, jsonb_build_object(
                'checked', count(ok),
                'violations', coalesce(jsonb_agg(target ORDER BY target) FILTER (WHERE NOT ok), '[]'::jsonb),
                'unknown', coalesce(jsonb_agg(target ORDER BY target) FILTER (WHERE ok IS NULL), '[]'::jsonb)
           ) AS result
    FROM checks GROUP BY item
) grouped;
