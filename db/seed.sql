-- seed.sql
-- Idempotent sample dataset for the Portable AI Knowledge Hub.
-- Generates 768-dimension embeddings in-database via `public.generate_embedding(...)`.
-- Works identically offline (Ollama via AlloyDB Omni) and in Cloud (Vertex AI via Cloud AlloyDB).

INSERT INTO knowledge_articles (slug, title, category, region, priority_score, view_count, resolution_mins, content)
VALUES
(
    'alloydb-omni-offline-dev',
    'Running AlloyDB Omni Offline in Docker Compose',
    'architecture',
    'global',
    95,
    1420,
    8.5,
    'AlloyDB Omni packages Google''s PostgreSQL-compatible database engine, ScaNN vector index, columnar engine, and google_ml_integration into a single container image that runs locally with zero internet dependency.'
),
(
    'scann-vector-indexing',
    'Accelerating Vector Similarity Search with alloydb_scann',
    'ai-search',
    'us-east',
    92,
    2310,
    12.0,
    'The alloydb_scann extension brings Google Research''s Scalable Nearest Neighbors algorithm into PostgreSQL, using quantization and tree partitioning for low-latency cosine, L2, and dot-product ANN search.'
),
(
    'columnar-engine-htap',
    'Real-Time Hybrid Analytics with the AlloyDB Columnar Engine',
    'analytics',
    'eu-west',
    88,
    980,
    14.2,
    'AlloyDB''s columnar engine caches hot analytical columns in an in-memory columnar format alongside row storage, accelerating GROUP BY aggregations and rollups without ETL pipelines.'
),
(
    'zero-rewrite-cloud-promotion',
    'Promoting Local Schemas and Vectors to Managed Cloud AlloyDB',
    'migration',
    'global',
    97,
    1890,
    10.0,
    'Because AlloyDB Omni and Cloud AlloyDB share extensions and vector(768) types, teams can dump precomputed embeddings with pg_dump and restore them to Cloud AlloyDB with pg_restore without application rewrites.'
),
(
    'local-ollama-embeddings',
    'Custom Input and Output Transforms for Local Ollama Models',
    'ai-search',
    'apac',
    85,
    1150,
    16.5,
    'Using google_ml.create_model with custom PL/pgSQL transform functions lets AlloyDB Omni call local Ollama /api/embeddings endpoints completely offline while exposing the same SQL embedding contract.'
),
(
    'vertex-ai-text-embedding-004',
    'Switching Seamlessly to Vertex AI text-embedding-004 in Production',
    'ai-search',
    'us-west',
    90,
    1640,
    9.0,
    'In Google Cloud AlloyDB, google_ml.embedding invokes Vertex AI text-embedding-004 over IAM-authenticated internal channels, returning 768-dimensional vectors that match local nomic-embed-text dimensions.'
),
(
    'pg-dump-restore-portability',
    'Avoiding Cloud Database Lock-In with Standard PostgreSQL Tooling',
    'migration',
    'eu-central',
    84,
    870,
    11.5,
    'Standard PostgreSQL tools like psql, pg_dump, pg_restore, and psycopg work identically against AlloyDB Omni and Cloud AlloyDB, eliminating proprietary SDK lock-in.'
),
(
    'alloydb-auth-proxy-security',
    'Connecting Safely to Cloud AlloyDB Using the Auth Proxy',
    'security',
    'us-east',
    91,
    1310,
    7.5,
    'The AlloyDB Auth Proxy provides IAM-based authentication and encrypted TLS tunnels on 127.0.0.1:5432, mirroring local container connection strings without exposing public database IPs.'
),
(
    'hybrid-sql-vector-filtering',
    'Combining Relational Predicates with Cosine Vector Ranking',
    'ai-search',
    'global',
    89,
    1540,
    13.0,
    'Unlike standalone vector stores, AlloyDB executes relational WHERE filters on category, region, and priority alongside vector distance sorting in a single ACID transaction.'
),
(
    'dev-cost-reduction-containers',
    'Cutting Staging and Dev Cloud Bills with Local Container Parity',
    'architecture',
    'apac',
    86,
    1095,
    6.8,
    'Running realistic AI and HTAP integration tests inside Docker Compose on developer laptops reduces idle cloud cluster hours while catching extension or SQL regressions before CI/CD.'
)
ON CONFLICT (slug) DO NOTHING;

-- Generate embeddings only for rows that don't have one yet
UPDATE knowledge_articles
SET embedding = public.generate_embedding(title || E'\n\n' || content),
    updated_at = NOW()
WHERE embedding IS NULL;

ANALYZE knowledge_articles;
