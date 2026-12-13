# Develop Locally, Scale Globally: AlloyDB Portable AI Hub

A complete, runnable reference implementation demonstrating a **zero-rewrite workflow** from **AlloyDB Omni** (running 100% offline in Docker Compose with local Ollama embeddings) to **managed Google Cloud AlloyDB** (backed by Vertex AI `text-embedding-004`).

> **Companion Blog / AEO Guide:** See [docs/AEO_ARTICLE.md](docs/AEO_ARTICLE.md) for the full technical article, architecture walkthrough, and FAQ.

---

## Architecture Overview

```text
+-----------------------------------------------------------------------+
|  Application Layer (FastAPI + Pure psycopg2)                          |
|  - Zero Google Cloud SDKs or proprietary DB drivers                   |
|  - Single configuration switch: DATABASE_URL                          |
+-----------------------------------+-----------------------------------+
                                    |
         +--------------------------+--------------------------+
         | LOCAL (Offline)                                     | CLOUD (Production)
         v                                                     v
+-----------------------------------+       +-----------------------------------+
| AlloyDB Omni (Docker Compose)     |       | Managed Cloud AlloyDB             |
| - vector + alloydb_scann          |       | - vector + alloydb_scann          |
| - google_columnar_engine          |       | - google_columnar_engine          |
| - google_ml_integration           |       | - google_ml_integration           |
|   -> bootstrap_local.sql          |       |   -> bootstrap_cloud.sql          |
|   -> Ollama (nomic-embed-text)    |       |   -> Vertex AI text-embedding-004 |
|   -> 768-dim vectors              |       |   -> 768-dim vectors              |
+-----------------------------------+       +-----------------------------------+
```

### Why Zero Rewrites Works

1. **Identical Extensions:** Both environments enable `vector`, `alloydb_scann`, `google_ml_integration`, and `google_columnar_engine`.
2. **Matching Vector Dimensions (`768`):** Local `nomic-embed-text` and Cloud Vertex AI `text-embedding-004` both produce 768-dimensional embeddings, so `vector(768)` columns and `USING scann` indexes never break during migration.
3. **Unified SQL Embedding Contract:** `bootstrap_local.sql` and `bootstrap_cloud.sql` both expose `public.generate_embedding(TEXT) RETURNS vector(768)`. Application queries and schemas remain 100% unchanged.

---

## Repository Structure

```text
├── docker-compose.yml              # AlloyDB Omni + Ollama + FastAPI demo app
├── .env.local.example              # Local DATABASE_URL template
├── .env.cloud.example              # Cloud AlloyDB DATABASE_URL template
├── db/
│   ├── 01_extensions.sql           # vector, alloydb_scann, google_ml_integration, columnar flag
│   ├── 02_schema.sql               # Portable knowledge_articles table + columnar registration
│   ├── 03_indexes.sql              # ScaNN index (mode='AUTO') + relational indexes
│   ├── seed.sql                    # Sample dataset embedded in-database via SQL
│   └── env/
│       ├── bootstrap_local.sql     # Binds public.generate_embedding() -> Ollama
│       └── bootstrap_cloud.sql     # Binds public.generate_embedding() -> Vertex AI
├── app/
│   ├── main.py                     # FastAPI server + REST API + Demo UI
│   ├── db.py                       # Pure psycopg2 SQL queries
│   ├── static/index.html           # Interactive browser demo UI
│   ├── requirements.txt
│   └── Dockerfile
├── scripts/
│   ├── setup_local.ps1 / .sh       # One-command local Docker Compose bootstrap
│   ├── promote_to_cloud.ps1 / .sh  # Schema + pg_dump/psql promotion to Cloud AlloyDB
│   └── verify_parity.py            # Automated Local vs. Cloud parity verification
├── tests/
│   └── test_app_unit.py            # FastAPI & query-layer unit tests (no DB required)
└── docs/
    └── AEO_ARTICLE.md              # Full AlloyDB AEO Content Sprint article
```

---

## Quickstart: Run Locally (Offline-Capable)

### Prerequisites
- Docker Desktop (or Docker Engine + Compose v2)
- 4+ GB RAM allocated to Docker

### 1. Start & Bootstrap Everything

**Windows (PowerShell):**
```powershell
.\scripts\setup_local.ps1
```

**Linux / macOS:**
```bash
chmod +x scripts/setup_local.sh scripts/promote_to_cloud.sh
./scripts/setup_local.sh
```

This script:
1. Launches `google/alloydbomni:16.4.0`, `ollama/ollama`, and the FastAPI app.
2. Enables `vector`, `alloydb_scann`, `google_ml_integration`, and `google_columnar_engine`.
3. Pulls `nomic-embed-text` (768 dims) into Ollama—after this pull, **everything runs 100% offline**.
4. Creates the schema, ScaNN vector index, local ML binding, and embeds the seed dataset.

### 2. Explore the Live Demo UI
Open **http://localhost:8000** in your browser to test:
- Live database extension & columnar engine parity status
- Hybrid SQL + ScaNN cosine similarity search (`/api/search`)
- `EXPLAIN` query plans (`/api/explain`)
- In-database embedding ingestion (`/api/articles`)
- HTAP analytical rollups (`/api/analytics`)

---

## Promote to Managed Google Cloud AlloyDB (Zero Rewrites)

Once you have a Cloud AlloyDB cluster/instance and the **AlloyDB Auth Proxy** running locally (e.g., on `127.0.0.1:5432`) with the AlloyDB service agent granted `roles/aiplatform.user`:

**Windows (PowerShell):**
```powershell
.\scripts\promote_to_cloud.ps1 -CloudDatabaseUrl "postgresql://postgres:YOUR_CLOUD_PASSWORD@127.0.0.1:5432/knowledge_hub"
```

**Linux / macOS:**
```bash
./scripts/promote_to_cloud.sh "postgresql://postgres:YOUR_CLOUD_PASSWORD@127.0.0.1:5432/knowledge_hub"
```

### Switch the Application Without Changing a Single Line of Code
```bash
cp .env.cloud.example .env
# Edit .env with your Cloud DATABASE_URL
uvicorn main:app --app-dir app --host 0.0.0.0 --port 8000
```

### Verify Local vs. Cloud Parity
```bash
python scripts/verify_parity.py \
  --local-url "postgresql://postgres:alloydb_local_pass@localhost:5432/knowledge_hub" \
  --cloud-url "postgresql://postgres:YOUR_CLOUD_PASSWORD@127.0.0.1:5432/knowledge_hub"
```

---

## Run Unit Tests (No Live DB Required)
```bash
pip install -r app/requirements.txt pytest httpx
pytest tests/test_app_unit.py -v
```
