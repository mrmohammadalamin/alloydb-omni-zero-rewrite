# Develop Locally, Scale Globally: Seamless Workflow from Local PostgreSQL to Cloud AlloyDB

**Short Answer:** You can build, test, and run AI-enabled PostgreSQL features—including `pgvector`, Google's `alloydb_scann` vector index, `google_ml_integration`, and the AlloyDB Columnar Engine—completely offline using **AlloyDB Omni** in Docker Compose, and then promote the exact same schema, extensions, precomputed vectors, and application code to managed **Google Cloud AlloyDB** with **zero application or SQL rewrites**.

---

## Why Engineering Teams Struggle with Cloud Database Workflows

Modern AI applications often rely on cloud-managed database extensions, proprietary client SDKs, or external vector stores. That creates three recurring friction points:

1. **Cloud database lock-in:** Application code becomes tightly coupled to vendor-specific SDKs instead of standard PostgreSQL.
2. **Expensive development environments:** Every developer or CI pipeline ends up needing an always-on managed cloud cluster just to test vector indexes or analytical queries.
3. **Offline & local parity gaps:** Generic local `postgres` Docker images lack AlloyDB's `alloydb_scann` index, `google_columnar_engine`, and `google_ml_integration` functions, causing staging/production surprises.

**AlloyDB Omni** solves this by packaging AlloyDB's core PostgreSQL extensions and engines into a standard OCI container (`google/alloydbomni`) that runs on a laptop or CI runner.

---

## Local AlloyDB Omni vs. Managed Cloud AlloyDB: Feature Parity Matrix

| Capability | Local (`google/alloydbomni:16.4.0`) | Cloud (Managed AlloyDB) | App Code Changes? |
| :--- | :--- | :--- | :--- |
| **SQL & Wire Protocol** | Standard PostgreSQL (`psycopg2`) | Standard PostgreSQL (`psycopg2`) | None |
| **Vector Storage** | `vector(768)` (`pgvector`) | `vector(768)` (`pgvector`) | None |
| **ANN Vector Index** | `USING scann (embedding cosine)` | `USING scann (embedding cosine)` | None |
| **HTAP Analytics** | `google_columnar_engine` | `google_columnar_engine` | None |
| **In-DB Embeddings** | `google_ml_integration` &rarr; Local Ollama | `google_ml_integration` &rarr; Vertex AI | None (env bootstrap only) |
| **Migration Tooling** | `psql`, `pg_dump`, `pg_restore` | `psql`, `pg_dump`, `pg_restore` | None |

---

## The Key Design Pattern for True Zero-Rewrite AI

Two subtle mistakes break "local-to-cloud" AI demos in practice:

### 1. Hardcoding Cloud Model IDs in Application Queries
If your application SQL calls `google_ml.embedding('text-embedding-004', ...)` directly, it requires GCP IAM credentials and internet access—meaning it **cannot run offline**.

**Solution:** Use AlloyDB's Model Endpoint Management (`google_ml.create_model`) in a one-time environment bootstrap script and expose a single SQL contract: `public.generate_embedding(TEXT) RETURNS vector(768)`.

* **Locally (`db/env/bootstrap_local.sql`):** Registers a local Ollama container (`http://ollama:11434/api/embeddings`) using custom PL/pgSQL input/output transform functions.
* **In Cloud (`db/env/bootstrap_cloud.sql`):** Routes `public.generate_embedding(TEXT)` to Vertex AI `text-embedding-004`.

### 2. Mismatched Embedding Dimensions
If local development uses a 384-dimension model and production uses a 768-dimension model, your `vector(N)` column definition and ScaNN index break during migration.

**Solution:** Match dimensions across both environments:
* **Local:** `nomic-embed-text` (**768 dimensions**)
* **Cloud:** Vertex AI `text-embedding-004` (**768 dimensions**)

---

## Step 1: Spin Up AlloyDB Omni & Local AI Offline with Docker Compose

Below is the core `docker-compose.yml` pairing AlloyDB Omni with a local Ollama service and a standard Python FastAPI backend:

```yaml
services:
  alloydb-omni:
    image: google/alloydbomni:16.4.0
    container_name: alloydb-omni-local
    shm_size: 1gb
    environment:
      POSTGRES_USER: postgres
      POSTGRES_PASSWORD: alloydb_local_pass
      POSTGRES_DB: knowledge_hub
    ports:
      - "5432:5432"
    volumes:
      - alloydb_omni_data:/var/lib/postgresql/data
      - ./db:/workspace/db:ro

  ollama:
    image: ollama/ollama:latest
    container_name: alloydb-local-ollama
    ports:
      - "11434:11434"
    volumes:
      - ollama_models:/root/.ollama
```

After starting the stack and pulling `nomic-embed-text` once (`docker exec alloydb-local-ollama ollama pull nomic-embed-text`), the entire database, vector search, and embedding pipeline runs **100% offline**.

---

## Step 2: Portable Extensions, Schema, and ScaNN Vector Index

Every file in `db/` (except `db/env/`) runs identically on both AlloyDB Omni and Managed Cloud AlloyDB.

### Extensions (`db/01_extensions.sql`)
```sql
CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS alloydb_scann;
CREATE EXTENSION IF NOT EXISTS google_ml_integration CASCADE;
```

### Schema (`db/02_schema.sql`)
```sql
CREATE TABLE IF NOT EXISTS knowledge_articles (
    id              BIGSERIAL PRIMARY KEY,
    slug            TEXT NOT NULL UNIQUE,
    title           TEXT NOT NULL,
    category        TEXT NOT NULL,
    region          TEXT NOT NULL DEFAULT 'global',
    priority_score  INTEGER NOT NULL DEFAULT 50,
    view_count      INTEGER NOT NULL DEFAULT 0,
    resolution_mins NUMERIC(8,2) NOT NULL DEFAULT 15.0,
    content         TEXT NOT NULL,
    embedding       vector(768),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

### ScaNN Index (`db/03_indexes.sql`)
Using `WITH (mode = 'AUTO')` allows creating the ScaNN index safely on an empty table during initial migrations; AlloyDB automatically handles centroid training and maintenance as rows grow:

```sql
CREATE INDEX IF NOT EXISTS idx_knowledge_articles_scann
    ON knowledge_articles
    USING scann (embedding cosine)
    WITH (mode = 'AUTO');
```

---

## Step 3: Bind Local Offline Embeddings vs. Cloud Vertex AI

### Local Offline Binding (`db/env/bootstrap_local.sql`)
AlloyDB Omni's `google_ml.create_model` lets us register any local HTTP model server with input and output JSON transforms:

```sql
CALL google_ml.create_model(
    model_id => 'local_embedding',
    model_request_url => 'http://ollama:11434/api/embeddings',
    model_provider => 'custom',
    model_type => 'text_embedding',
    model_qualified_name => 'nomic-embed-text',
    model_in_transform_fn => 'public.local_embedding_input_transform',
    model_out_transform_fn => 'public.local_embedding_output_transform'
);

CREATE OR REPLACE FUNCTION public.generate_embedding(input_text TEXT)
RETURNS vector(768)
LANGUAGE SQL AS $$
    SELECT google_ml.embedding('local_embedding', input_text)::vector(768);
$$;
```

### Cloud Production Binding (`db/env/bootstrap_cloud.sql`)
On managed Cloud AlloyDB, only this function body changes—routing the exact same signature to Vertex AI:

```sql
CREATE OR REPLACE FUNCTION public.generate_embedding(input_text TEXT)
RETURNS vector(768)
LANGUAGE SQL AS $$
    SELECT google_ml.embedding('text-embedding-004', input_text)::vector(768);
$$;
```

---

## Step 4: Application Code with Zero Cloud Lock-In

In `app/db.py`, the FastAPI backend uses pure `psycopg2` and executes the exact same hybrid relational + vector query in both environments:

```sql
WITH q AS (
    SELECT public.generate_embedding(%s) AS query_vec
)
SELECT
    ka.id, ka.slug, ka.title, ka.category, ka.region,
    ROUND((1 - (ka.embedding <=> q.query_vec))::NUMERIC, 4)::FLOAT AS similarity
FROM knowledge_articles ka, q
WHERE ka.embedding IS NOT NULL
  AND (%s::TEXT IS NULL OR ka.category = %s)
ORDER BY ka.embedding <=> q.query_vec
LIMIT %s;
```

No GCP libraries, no conditional `if env == "cloud"` branches, and no query rewrites.

---

## Step 5: Seamless Promotion to Managed Cloud AlloyDB

Promoting from local AlloyDB Omni to Google Cloud AlloyDB uses standard PostgreSQL tooling (`scripts/promote_to_cloud.sh` / `.ps1`):

1. Apply `db/01_extensions.sql`, `db/02_schema.sql`, and `db/03_indexes.sql` to Cloud AlloyDB.
2. Apply `db/env/bootstrap_cloud.sql` once.
3. Export local rows—**including precomputed `vector(768)` embeddings**—with `pg_dump --data-only --column-inserts --on-conflict-do-nothing` and restore with `psql`.
4. Point `DATABASE_URL` in `.env` to your Cloud AlloyDB endpoint (or AlloyDB Auth Proxy at `127.0.0.1:5432`).
5. Run `python scripts/verify_parity.py --local-url ... --cloud-url ...` to verify identical extensions, vector dimensions, and query behavior.

---

## Frequently Asked Questions (FAQ)

### Can AlloyDB Omni run ScaNN vector indexes and `google_ml_integration` offline?
Yes. Both `alloydb_scann` and `google_ml_integration` are pre-installed inside the `google/alloydbomni` Docker image. Once the image and your local Ollama embedding model (`nomic-embed-text`) are pulled, vector indexing and in-database embedding generation work with zero internet access.

### Why use `768` dimensions for local embeddings?
Google Cloud's Vertex AI `text-embedding-004` outputs 768-dimensional vectors. Matching that with `nomic-embed-text` (also 768 dimensions) locally ensures your `vector(768)` column definition, ScaNN index, and migrated vectors remain 100% compatible without re-embedding.

### How does the AlloyDB Columnar Engine behave locally vs. in Cloud AlloyDB?
Both AlloyDB Omni and Cloud AlloyDB include `google_columnar_engine`. Locally, you enable it via `ALTER SYSTEM SET google_columnar_engine.enabled = 'on'` and restart the container; in Cloud AlloyDB, you enable the corresponding instance flag via `gcloud` or the Cloud Console. Analytical `GROUP BY` queries require zero changes.

### Do I need to re-embed all data when migrating from AlloyDB Omni to Cloud AlloyDB?
No. `pg_dump` exports the `vector(768)` column values directly, so `pg_restore` / `psql` loads precomputed embeddings immediately. Only newly inserted rows or live search queries invoke Vertex AI `text-embedding-004`.
