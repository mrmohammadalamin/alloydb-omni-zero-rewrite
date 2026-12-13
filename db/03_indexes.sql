-- 03_indexes.sql
-- Identical high-performance Google ScaNN vector index & relational indexes
-- for both AlloyDB Omni and Cloud AlloyDB.

CREATE INDEX IF NOT EXISTS idx_knowledge_articles_category_region
    ON knowledge_articles (category, region);

-- ScaNN Approximate Nearest Neighbor (ANN) index on 768-dim embeddings.
-- Using mode = 'AUTO' allows creating the index cleanly on an empty table;
-- AlloyDB automatically manages centroid training & maintenance as rows grow.
-- For explicit manual tuning on 10k+ rows, use:
--   WITH (mode = 'MANUAL', num_leaves = 100, quantizer = 'SQ8', auto_maintenance = 'ON')
CREATE INDEX IF NOT EXISTS idx_knowledge_articles_scann
    ON knowledge_articles
    USING scann (embedding cosine)
    WITH (mode = 'AUTO');
