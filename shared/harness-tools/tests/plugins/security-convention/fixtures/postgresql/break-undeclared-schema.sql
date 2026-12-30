CREATE SCHEMA hidden;
CREATE TABLE hidden.secrets (body text);
GRANT USAGE ON SCHEMA hidden TO sample_app;
GRANT SELECT, INSERT, UPDATE, DELETE ON hidden.secrets TO sample_app;
