-- 01_extensions.sql
-- Identical extension setup for BOTH AlloyDB Omni (local) and Cloud AlloyDB.

CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS alloydb_scann;
CREATE EXTENSION IF NOT EXISTS google_ml_integration CASCADE;
