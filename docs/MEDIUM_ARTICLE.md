# Develop Locally, Scale Globally: Build an AI-Powered PostgreSQL App with AlloyDB Omni and Promote to Cloud AlloyDB (Zero Rewrites)

**Subtitle:** *Stop paying for idle cloud dev clusters or rewriting queries between staging and production. Here is a step-by-step guide to running Google's ScaNN vector search, Columnar Engine, and in-database embeddings completely offline in Docker Compose—then promoting seamlessly to managed Google Cloud AlloyDB.*

---

## Medium Publishing Checklist & Instructions

Before pasting into Medium:
1. **Title:** `Develop Locally, Scale Globally: Zero-Rewrite PostgreSQL AI with AlloyDB Omni and Cloud AlloyDB`
2. **Subtitle:** `Run ScaNN vector search, local Ollama embeddings, and HTAP analytics offline in Docker Compose—then promote to managed Google Cloud AlloyDB without changing a single line of app code.`
3. **Recommended Medium Tags (pick up to 5):** `PostgreSQL`, `Google Cloud`, `AlloyDB`, `Vector Database`, `Docker`
4. **Code Blocks:** Paste each fenced snippet using Medium's ` ``` ` code block shortcut (or embed GitHub Gists for syntax highlighting).
5. **Visuals to Insert:**
   - **Image 1 (Hero):** Screenshot of the interactive Architecture & GCP Resource Mind Map (`architecture_mindmap.html`).
   - **Image 2 (Local Demo):** Screenshot of `http://localhost:8000` showing `Local AlloyDB Omni (Offline)` badge + `vector`, `alloydb_scann`, `google_ml_integration` pills.
   - **Image 3 (Cloud Demo):** Screenshot of the exact same app UI showing `Google Cloud AlloyDB (Managed)` badge + `verify_parity.py` terminal output.
6. **Footer CTA:** Link to the GitHub repository (`https://github.com/mrmohammadalamin/alloydb-omni-zero-rewrite`) and the YouTube demo walkthrough (`https://youtu.be/S26EHwq1w9w`), and remind readers to tear down cloud demo clusters when finished.

---

## Part 1: The Problem with Cloud-First AI Database Development

Every engineering team building AI-powered search on PostgreSQL hits the same friction:
- **Costly dev/staging clusters:** Keeping managed cloud database instances running 24/7 just for local development and CI tests burns budget quickly.
- **Extension drift:** Vanilla `postgres:16` Docker containers do not include Google's `alloydb_scann` index, `google_columnar_engine`, or `google_ml_integration`.
- **Vendor lock-in fears:** Teams worry that adopting cloud AI extensions locks their codebase into a single cloud runtime.

**AlloyDB Omni** eliminates that gap. It packages AlloyDB's core PostgreSQL engine and extensions into a container (`google/alloydbomni:16`) that runs locally on your laptop—and even **100% offline**—while keeping full SQL and extension parity with managed **Google Cloud AlloyDB**.

---

## Part 2: Architecture & The Two Secrets to "Zero Rewrites"

To make local-to-cloud promotion genuinely require **zero application or schema rewrites**, our architecture solves two subtle traps:

1. **Same Embedding Dimensions (`768`):**
   - Local model (`nomic-embed-text` in Ollama): **768 dimensions**
   - Cloud model (`text-embedding-004` in Vertex AI): **768 dimensions**
   - Because both produce `vector(768)`, the table column and `USING scann` index never break during `pg_dump` / `pg_restore`.
2. **Unified SQL Contract (`public.generate_embedding(TEXT)`):**
   - Instead of hardcoding `'text-embedding-004'` inside application queries (which fails offline), the app calls `public.generate_embedding(TEXT)`.
   - Only a one-time environment bootstrap file swaps the backend model:
     - `db/env/bootstrap_local.sql` → routes to local Ollama (`http://ollama:11434/api/embeddings`)
     - `db/env/bootstrap_cloud.sql` → routes to Vertex AI `text-embedding-004`

---

## Part 3: Step-by-Step Build Guide

### Step 1: Define the Local Stack (`docker-compose.yml`)
Pair `google/alloydbomni:16` (`shm_size: 1gb`) with an `ollama/ollama` container and a standard FastAPI app:
- `alloydb-omni` exposes PostgreSQL on port `5432` and mounts `./db` read-only.
- `ollama` serves `nomic-embed-text` locally on port `11434` (no internet needed after initial pull).
- `app` connects via a single `DATABASE_URL` environment variable.

### Step 2: Enable Identical Extensions (`db/01_extensions.sql`)
```sql
CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS alloydb_scann;
CREATE EXTENSION IF NOT EXISTS google_ml_integration CASCADE;
```
On AlloyDB Omni, we also enable `google_columnar_engine.enabled = 'on'` via `ALTER SYSTEM` (followed by one container restart); on Cloud AlloyDB, this is set as an instance database flag.

### Step 3: Create the Portable Schema & Deferred ScaNN Index
In `db/02_schema.sql`, define `knowledge_articles` with `embedding vector(768)` and register hot analytical columns in `google_columnar_engine_add(...)`.

In `db/03_indexes.sql`, create the ScaNN index using `mode = 'AUTO'`:
```sql
CREATE INDEX IF NOT EXISTS idx_knowledge_articles_scann
    ON knowledge_articles
    USING scann (embedding cosine)
    WITH (mode = 'AUTO');
```
Using `mode = 'AUTO'` avoids empty-table centroid errors during fresh migrations and lets AlloyDB manage index maintenance automatically as data grows.

### Step 4: Bind Offline vs. Cloud Embeddings
In `db/env/bootstrap_local.sql`, register Ollama via `google_ml.create_model` with PL/pgSQL JSON transform functions, and wrap it in `public.generate_embedding(input_text TEXT)`.

In `db/env/bootstrap_cloud.sql`, wrap `google_ml.embedding('text-embedding-004', input_text)::vector(768)` in the exact same function name.

### Step 5: Build the Application Using Pure `psycopg2`
In `app/db.py`, every endpoint (`GET /api/search`, `POST /api/articles`, `GET /api/analytics`, `GET /api/explain`) uses standard SQL and `psycopg2`. There are zero GCP SDK imports or `if cloud else local` branches.

### Step 6: Run Offline Locally & Inspect Results
Run `./scripts/setup_local.sh` (or `.\scripts\setup_local.ps1` on Windows) and open `http://localhost:8000`. Disconnect from the internet—you can still ingest new articles, compute 768-dim embeddings in SQL, run hybrid ScaNN cosine searches, and inspect `EXPLAIN` plans.

### Step 7: Promote to Managed Google Cloud AlloyDB
1. Provision a Cloud AlloyDB cluster (`my-project-45563-tpusprint`) with `aiplatform.googleapis.com` enabled and grant the AlloyDB service agent `roles/aiplatform.user`.
2. Connect securely via the **AlloyDB Auth Proxy** on `127.0.0.1:5432`.
3. Run `./scripts/promote_to_cloud.sh` (or `.ps1`), which applies `01–03` SQL files, runs `bootstrap_cloud.sql`, and migrates all local rows **and precomputed vectors** via `pg_dump --data-only --on-conflict-do-nothing` + `psql`.
4. Update `DATABASE_URL` in `.env` and run `python scripts/verify_parity.py` to confirm 100% parity.

---

## Part 4: 3-Minute Demo Recording Script (Proof Checklist)

1. **0:00–0:45 (Offline Local Run):** Show `docker compose ps`, disconnect Wi-Fi (or note offline container network), open `http://localhost:8000`, highlight the `Local AlloyDB Omni (Offline)` badge + `alloydb_scann` / `google_ml_integration` pills, insert a new article, and search it semantically.
2. **0:45–1:30 (Zero-Rewrite Architecture):** Show `app/db.py` (pure `psycopg2`, zero GCP SDKs) and `db/env/bootstrap_local.sql` vs `bootstrap_cloud.sql`.
3. **1:30–2:30 (Cloud Promotion):** Run `promote_to_cloud.ps1` / `.sh`, switch `DATABASE_URL` to the Cloud AlloyDB Auth Proxy, refresh `http://localhost:8000` (now showing `Google Cloud AlloyDB (Managed)`), and run `verify_parity.py --local-url ... --cloud-url ...`.
4. **2:30–3:00 (Clean Teardown):** Show deleting the demo cluster/VM so readers see responsible cloud cost hygiene.
