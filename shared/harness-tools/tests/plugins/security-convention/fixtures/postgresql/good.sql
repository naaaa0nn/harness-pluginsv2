CREATE ROLE sample_app LOGIN CONNECTION LIMIT 5;
CREATE ROLE sample_reader LOGIN CONNECTION LIMIT 3;
CREATE ROLE sample_migration NOLOGIN;
CREATE ROLE sample_operations NOLOGIN;
CREATE ROLE sample_checker LOGIN;
CREATE ROLE sample_group NOLOGIN;

SELECT format('ALTER ROLE sample_app VALID UNTIL %L', now() + interval '7 days') \gexec

GRANT sample_group TO sample_app;
REVOKE ALL ON DATABASE postgres FROM PUBLIC;
GRANT CONNECT ON DATABASE postgres TO sample_app, sample_reader, sample_checker;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
CREATE SCHEMA sample_data AUTHORIZATION sample_migration;

ALTER DATABASE postgres SET search_path TO pg_catalog, pg_temp;
ALTER ROLE sample_app IN DATABASE postgres SET statement_timeout = '5s';
ALTER ROLE sample_app IN DATABASE postgres SET lock_timeout = '1s';
ALTER ROLE sample_app IN DATABASE postgres SET idle_in_transaction_session_timeout = '5s';
ALTER ROLE sample_reader IN DATABASE postgres SET statement_timeout = '5s';
ALTER ROLE sample_reader IN DATABASE postgres SET lock_timeout = '1s';
ALTER ROLE sample_reader IN DATABASE postgres SET idle_in_transaction_session_timeout = '5s';

ALTER DEFAULT PRIVILEGES FOR ROLE sample_migration REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
ALTER DEFAULT PRIVILEGES FOR ROLE sample_operations REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
SET ROLE sample_migration;
GRANT USAGE ON SCHEMA sample_data TO sample_app, sample_reader;
CREATE TABLE sample_data.documents (
    tenant text NOT NULL,
    body text NOT NULL
);
INSERT INTO sample_data.documents VALUES ('a', 'alpha'), ('b', 'beta');
ALTER TABLE sample_data.documents ENABLE ROW LEVEL SECURITY;
ALTER TABLE sample_data.documents FORCE ROW LEVEL SECURITY;
CREATE POLICY tenant_documents ON sample_data.documents TO sample_app, sample_reader
    USING (tenant = nullif(current_setting('sample.tenant', true), ''));

GRANT SELECT ON sample_data.documents TO sample_app, sample_reader;
GRANT UPDATE (body) ON sample_data.documents TO sample_app;
CREATE VIEW sample_data.visible_documents WITH (security_invoker = true)
    AS SELECT * FROM sample_data.documents;
GRANT SELECT ON sample_data.visible_documents TO sample_app;

CREATE SEQUENCE sample_data.ticket_ids;
GRANT USAGE ON SEQUENCE sample_data.ticket_ids TO sample_app;

CREATE TABLE sample_data.events (event text NOT NULL);
GRANT INSERT ON sample_data.events TO sample_app;

CREATE FUNCTION sample_data.status() RETURNS int LANGUAGE sql SECURITY DEFINER
    SET search_path TO pg_catalog, pg_temp AS 'SELECT 1';
GRANT EXECUTE ON FUNCTION sample_data.status() TO sample_app;
CREATE FUNCTION sample_data.ping() RETURNS int LANGUAGE sql AS 'SELECT 1';
RESET ROLE;
