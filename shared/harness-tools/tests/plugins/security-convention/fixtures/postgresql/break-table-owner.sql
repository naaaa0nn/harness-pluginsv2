ALTER TABLE sample_data.events OWNER TO sample_app;
REVOKE ALL ON TABLE sample_data.events FROM sample_app;
