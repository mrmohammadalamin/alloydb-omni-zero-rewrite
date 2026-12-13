-- 01_extensions.sql
-- Identical extension setup for BOTH AlloyDB Omni (local) and Cloud AlloyDB.

CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS alloydb_scann;
CREATE EXTENSION IF NOT EXISTS google_ml_integration CASCADE;

-- Optional: Enable AlloyDB Columnar Engine for HTAP analytics queries.
-- Note: On AlloyDB Omni, ALTER SYSTEM requires a container restart once.
-- On Managed Cloud AlloyDB, configure `google_columnar_engine.enabled=on` via cluster/instance flags.
DO $$
BEGIN
    IF current_setting('is_superuser') = 'on' THEN
        EXECUTE 'ALTER SYSTEM SET google_columnar_engine.enabled = ''on''';
        EXECUTE 'ALTER SYSTEM SET google_ml_integration.request_timeout_in_seconds = 600';
    END IF;
EXCEPTION
    WHEN insufficient_privilege THEN
        RAISE NOTICE 'Skipping ALTER SYSTEM (manage flags via Cloud AlloyDB console/gcloud in managed mode).';
END $$;
