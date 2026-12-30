CREATE FUNCTION local_report(rel text, id int) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
    -- # ruleid: plpgsql-dynamic-sql
    EXECUTE format('SELECT id FROM %s WHERE id = $1', rel) USING id;
    -- # ruleid: plpgsql-dynamic-sql
    EXECUTE 'SELECT id FROM local_reports WHERE id = ' || id;
    -- # ok: plpgsql-dynamic-sql
    EXECUTE 'SELECT id FROM local_reports WHERE id = $1' USING id;
    -- # ok: plpgsql-dynamic-sql
    EXECUTE format('SELECT id FROM %I WHERE id = $1',
                   CASE rel WHEN 'archive' THEN 'archived_reports' ELSE 'local_reports' END) USING id;
    -- # ok: plpgsql-dynamic-sql
    EXECUTE format('SELECT id FROM local_reports WHERE name LIKE ''%%sample%%''');
END
$$;
