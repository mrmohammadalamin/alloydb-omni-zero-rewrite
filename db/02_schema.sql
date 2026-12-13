-- 02_schema.sql
-- Identical portable schema for Local AlloyDB Omni and Cloud AlloyDB.
-- Uses 768-dimension embeddings to match BOTH local `nomic-embed-text` (768)
-- and Google Cloud Vertex AI `text-embedding-004` (768).

CREATE TABLE IF NOT EXISTS knowledge_articles (
    id              BIGSERIAL PRIMARY KEY,
    slug            TEXT NOT NULL UNIQUE,
    title           TEXT NOT NULL,
    category        TEXT NOT NULL,
    region          TEXT NOT NULL DEFAULT 'global',
    priority_score  INTEGER NOT NULL DEFAULT 50 CHECK (priority_score BETWEEN 1 AND 100),
    view_count      INTEGER NOT NULL DEFAULT 0,
    resolution_mins NUMERIC(8,2) NOT NULL DEFAULT 15.0,
    content         TEXT NOT NULL,
    embedding       vector(768),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Pre-populate / refresh columnar engine relation if available
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_proc WHERE proname = 'google_columnar_engine_add') THEN
        PERFORM google_columnar_engine_add(
            relation => 'knowledge_articles',
            columns => 'id, category, region, priority_score, view_count, resolution_mins, created_at'
        );
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Columnar engine relation add skipped: %', SQLERRM;
END $$;
