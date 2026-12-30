-- Run as the actual app login on one backend.
BEGIN READ ONLY;
SET LOCAL sample.tenant = 'a';
DO $$
BEGIN
    IF NOT row_security_active('sample_data.documents')
       OR (SELECT array_agg(body ORDER BY body) FROM sample_data.visible_documents)
          IS DISTINCT FROM ARRAY['alpha'] THEN
        RAISE EXCEPTION 'expected exactly one own row';
    END IF;
END
$$;
COMMIT;

BEGIN READ ONLY;
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM sample_data.documents) THEN
        RAISE EXCEPTION 'missing subject returned rows';
    END IF;
END
$$;
COMMIT;

BEGIN;
SET LOCAL sample.tenant = 'a';
DO $$
BEGIN
    UPDATE sample_data.documents SET body = 'changed' WHERE tenant = 'b';
    IF FOUND THEN
        RAISE EXCEPTION 'cross-tenant update was applied';
    END IF;
END
$$;
ROLLBACK;

BEGIN READ ONLY;
SET LOCAL sample.tenant = 'b';
DO $$
BEGIN
    IF (SELECT array_agg(body) FROM sample_data.visible_documents)
       IS DISTINCT FROM ARRAY['beta'] THEN
        RAISE EXCEPTION 'other subject row missing or modified';
    END IF;
END
$$;
COMMIT;
