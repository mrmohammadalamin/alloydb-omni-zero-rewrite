# Develop Locally, Scale Globally: Seamless Workflow from Local PostgreSQL to Cloud AlloyDB

[![AlloyDB Omni](https://img.shields.io/badge/AlloyDB_Omni-PostgreSQL_16-4f8cff?style=flat-square)](https://cloud.google.com/alloydb/omni)
[![Cloud AlloyDB](https://img.shields.io/badge/Google_Cloud-AlloyDB-34a853?style=flat-square)](https://cloud.google.com/alloydb)
[![Zero Rewrites](https://img.shields.io/badge/Portability-Zero_Code_Rewrites-2bd576?style=flat-square)](#what-we-solved)

> **AlloyDB AEO Content Sprint Submission** — A complete, runnable reference architecture proving you can build, test, and run AI-enabled PostgreSQL features (`pgvector`, Google `alloydb_scann`, `google_ml_integration`, and the AlloyDB Columnar Engine) **100% offline** using **AlloyDB Omni** in Docker Compose, then promote the exact same schema, extensions, precomputed vectors, and FastAPI code to managed **Google Cloud AlloyDB** with **zero rewrites**.

---

## Demo Video & Interactive Diagrams

* **YouTube Demo Walkthrough:** [Watch the Full Demo on YouTube (`https://youtu.be/S26EHwq1w9w`)](https://youtu.be/S26EHwq1w9w) | [Local 1080p MP4 (`demo/alloydb_sprint_demo_v2.mp4`)](demo/alloydb_sprint_demo_v2.mp4)
* **Interactive Animated Architecture Workflow:** [`docs/architecture_workflow_animated.html`](docs/architecture_workflow_animated.html) *(open in browser to animate packet-level SQL, `ml_agent_omni.par`, Ollama, promotion, and Vertex AI flows)*
* **Interactive GCP Resource Mind Map & Cost Estimator:** [`docs/architecture_mindmap.html`](docs/architecture_mindmap.html)
* **Companion Guides:** [Medium Step-by-Step Tutorial](docs/MEDIUM_ARTICLE.md) | [AEO Sprint Technical Article & FAQ](docs/AEO_ARTICLE.md)

---

## What Is This Project?

**AlloyDB Portable AI Hub** is a hybrid semantic search and real-time analytics web application (FastAPI + pure `psycopg2` + interactive UI) built to demonstrate true local-to-cloud database portability. Instead of maintaining expensive always-on cloud clusters for development—or compromising with vanilla `postgres` containers that lack Google's AI and HTAP extensions—teams run **AlloyDB Omni** locally via Docker Compose and deploy the identical codebase to **Google Cloud AlloyDB**.

## What We Solved

| Engineering Challenge | How This Project Solves It |
| :--- | :--- |
| **Cloud database lock-in** | Application layer ([`app/db.py`](app/db.py)) uses standard `psycopg2` and PostgreSQL SQL with **zero GCP SDK imports**. Switching from local to cloud requires changing only `DATABASE_URL`. |
| **Offline AI & embedding drift** | Standard tutorials hardcode Vertex AI model IDs (`text-embedding-004`), which fail offline. We expose a unified SQL contract `public.generate_embedding(TEXT) RETURNS vector(768)` backed locally by **Ollama `nomic-embed-text` (768 dims)** and in production by **Vertex AI `text-embedding-004` (768 dims)**. |
| **AlloyDB Omni `google_ml` sidecar wiring** | When running `google/alloydbomni:16` directly in Docker Compose, `google_ml_integration` routes calls to the bundled `/usr/bin/ml_agent_omni.par` on port `10000` (`optimized_ml_agent = 'off'`). We automated this with a dedicated `alloydb-ml-agent` sidecar service in [`docker-compose.yml`](docker-compose.yml). |
| **Empty-table ScaNN index failures** | Creating a `MANUAL` ScaNN index before data exists fails centroid training. Using `WITH (mode = 'AUTO')` in [`db/03_indexes.sql`](db/03_indexes.sql) allows clean, zero-error schema migrations across fresh local and cloud clusters. |
| **Zero-re-embedding vector migration** | [`scripts/promote_to_cloud.sh`](scripts/promote_to_cloud.sh) / [`.ps1`](scripts/promote_to_cloud.ps1) exports precomputed `vector(768)` rows with `pg_dump --on-conflict-do-nothing` and restores directly into Cloud AlloyDB. |

---

## Architecture & Mind Map

### 1. Live Animated Technical Architecture Workflow
*Traces packet-level execution across Local Offline AlloyDB Omni (`ml_agent_omni.par` + Ollama), Zero-Rewrite Cloud Promotion, and Managed Cloud AlloyDB (`Vertex AI text-embedding-004`):*

<img src="docs/assets/architecture_workflow.gif" alt="Animated Technical Solution Architecture Workflow" width="900" />

```mermaid
flowchart TB
    UI["Browser Demo UI (:8000 Local / :8001 Cloud)"] --> APP["FastAPI + Pure psycopg2 (app/db.py)<br/>Switch target via DATABASE_URL only"]

    subgraph LOCAL["Local Offline Environment (Docker Compose)"]
        OMNI["AlloyDB Omni (google/alloydbomni:16)<br/>vector + alloydb_scann + google_ml + columnar"]
        AGENT["alloydb-ml-agent Sidecar<br/>/usr/bin/ml_agent_omni.par :10000"]
        OLLAMA["Ollama Container (:11434)<br/>nomic-embed-text (768-dim offline)"]
        OMNI <-->|"gRPC 127.0.0.1:10000"| AGENT
        AGENT <-->|"HTTP /api/embeddings"| OLLAMA
    end

    subgraph CLOUD["Managed Google Cloud (my-project-45563-tpusprint)"]
        PROXY["VPC Private Services Access / Auth Proxy (:5432)"]
        ALLOY["Managed Cloud AlloyDB (PG 16 Zonal)<br/>vector + alloydb_scann + google_ml + columnar"]
        VERTEX["Vertex AI (text-embedding-004, 768-dim)<br/>IAM roles/aiplatform.user"]
        PROXY --> ALLOY
        ALLOY <-->|"IAM Internal RPC"| VERTEX
    end

    APP -->|"Local PostgreSQL Wire"| OMNI
    APP -->|"Cloud SSL / Auth Proxy"| PROXY
    OMNI -.->|"Zero-Rewrite Promotion:<br/>01-03 SQL + pg_dump / psql"| ALLOY
```

### 2. Google Cloud Resource Mind Map (`my-project-45563-tpusprint`)

<img src="docs/assets/gcp_mindmap.gif" alt="Interactive Google Cloud Resource Mind Map and Architecture Modes" width="900" />

```mermaid
mindmap
  root((my-project-45563-tpusprint))
    Local Docker Compose
      google/alloydbomni:16
      alloydb-ml-agent sidecar
      ollama/ollama nomic-embed-text
      FastAPI app :8000
    Cloud AlloyDB
      Cluster: alloydb-sprint-demo
      Instance: alloydb-sprint-primary 2 vCPU Zonal
      PostgreSQL 16 + ScaNN + Columnar
    Networking and Security
      default VPC + /16 PSA range
      servicenetworking.googleapis.com
      AlloyDB Auth Proxy / SSL :5432
    Vertex AI and IAM
      aiplatform.googleapis.com
      AlloyDB Service Agent
      roles/aiplatform.user
      text-embedding-004 768-dim
    Lifecycle Automation
      scripts/provision_gcp.ps1
      scripts/promote_to_cloud.ps1
      scripts/verify_parity.py
      scripts/cleanup_gcp.ps1
```

---

## Live Screenshots

### 1. Local AlloyDB Omni — Live Parity Status & HTAP Analytics
Running offline in Docker Compose with `alloydb_scann`, `google_ml_integration`, `vector`, and `google_columnar_engine` active:

<img src="screenshots/Screenshot%202026-12-13%20at%2020-07-06%20AlloyDB%20Portable%20AI%20Hub%20%E2%80%94%20Local%20Omni%20to%20Cloud%20AlloyDB.png" alt="Local AlloyDB Omni Live Parity Status and HTAP Rollup" width="900" />

### 2. Hybrid Vector Search (ScaNN Cosine Ranking + SQL)
Semantic similarity search computed in-database using `public.generate_embedding()` and `embedding <=> query_vec`:

<img src="screenshots/Screenshot%202026-12-13%20at%2020-07-20%20AlloyDB%20Portable%20AI%20Hub%20%E2%80%94%20Local%20Omni%20to%20Cloud%20AlloyDB.png" alt="Hybrid Vector Search Results in AlloyDB Omni" width="900" />

### 3. Relational Filtering + Live `EXPLAIN` Execution Plan
Combining SQL `WHERE` category filters with cosine similarity ranking and inspecting the query plan in real time:

<img src="screenshots/Screenshot%202026-12-13%20at%2020-08-02%20AlloyDB%20Portable%20AI%20Hub%20%E2%80%94%20Local%20Omni%20to%20Cloud%20AlloyDB.png" alt="Filtered Hybrid Search and EXPLAIN Plan" width="900" />

### 4. Managed Google Cloud AlloyDB Cluster (`us-central1`)
Cluster `alloydb-sprint-demo` running PostgreSQL 16 in Google Cloud Console:

<img src="screenshots/Screenshot%202026-12-13%20at%2021-03-10%20alloydb-sprint-demo%20%E2%80%93%20Overview%20%E2%80%93%20AlloyDB%20for%20Postgre%E2%80%A6%20%E2%80%93%20My%20Project%2045563-tp%E2%80%A6%20%E2%80%93%20Google%20Cloud%20console.png" alt="Managed Cloud AlloyDB Cluster in Google Cloud Console" width="900" />

### 5. Compute Engine Runner VM (`alloydb-omni-runner`)
GCE Debian 12 instance running the Docker Compose AlloyDB Omni stack alongside Cloud AlloyDB parity tests:

<img src="screenshots/Screenshot%202026-12-13%20210325.png" alt="Compute Engine alloydb-omni-runner VM in Google Cloud Console" width="900" />

---

## Step-by-Step Guide

### Prerequisites
* Docker Engine + Docker Compose v2 (4+ GB RAM)
* `psql` (PostgreSQL CLI client) for cloud promotion
* Python 3.11+ (optional, for running [`scripts/verify_parity.py`](scripts/verify_parity.py) and unit tests)

### Step 1: Spin Up Local AlloyDB Omni Offline
**Linux / macOS:**
```bash
chmod +x scripts/setup_local.sh scripts/promote_to_cloud.sh
./scripts/setup_local.sh
```
**Windows (PowerShell):**
```powershell
.\scripts\setup_local.ps1
```
What this automates:
1. Starts `google/alloydbomni:16`, the `alloydb-ml-agent` sidecar (`ml_agent_omni.par --port=10000`), `ollama/ollama`, and the FastAPI app (`:8000`).
2. Enables `vector`, `alloydb_scann`, and `google_ml_integration` ([`db/01_extensions.sql`](db/01_extensions.sql)) plus `google_columnar_engine.enabled = 'on'` and `google_ml_integration.optimized_ml_agent = 'off'`.
3. Pulls `nomic-embed-text` (768 dims) into Ollama — after this pull, the entire stack operates **100% offline**.
4. Creates `knowledge_articles` ([`db/02_schema.sql`](db/02_schema.sql)), builds the `USING scann` index ([`db/03_indexes.sql`](db/03_indexes.sql)), binds `public.generate_embedding()` to Ollama ([`db/env/bootstrap_local.sql`](db/env/bootstrap_local.sql)), and embeds sample rows ([`db/seed.sql`](db/seed.sql)).

Open **http://localhost:8000** to verify the UI, search, `EXPLAIN` plans, in-DB article ingestion, and HTAP analytics.

### Step 2: Provision Managed Google Cloud AlloyDB (Optional Demo Setup)
```powershell
.\scripts\provision_gcp.ps1 -ProjectId "YOUR_PROJECT_ID"
```
This enables `alloydb`, `compute`, `servicenetworking`, and `aiplatform` APIs, creates Private Services Access VPC peering, provisions a Zonal PostgreSQL 16 AlloyDB instance with `google_columnar_engine.enabled=on` and `google_ml_integration.enable_model_support=on`, and grants `roles/aiplatform.user` to the AlloyDB service agent.

### Step 3: Promote Schema, Extensions & Vectors with Zero Rewrites
**Linux / macOS:**
```bash
./scripts/promote_to_cloud.sh "postgresql://postgres:YOUR_CLOUD_PASSWORD@127.0.0.1:5432/knowledge_hub?sslmode=require"
```
**Windows (PowerShell):**
```powershell
.\scripts\promote_to_cloud.ps1 -CloudDatabaseUrl "postgresql://postgres:YOUR_CLOUD_PASSWORD@127.0.0.1:5432/knowledge_hub?sslmode=require"
```
This applies the exact same `01–03` SQL files, runs [`db/env/bootstrap_cloud.sql`](db/env/bootstrap_cloud.sql) (binding `public.generate_embedding()` to Vertex AI `text-embedding-004`), and migrates data + precomputed vectors via `pg_dump` / `psql`.

### Step 4: Switch the App & Verify Local-to-Cloud Parity
Point `DATABASE_URL` in `.env` to your Cloud AlloyDB connection string (zero code edits), then verify both databases side-by-side:
```bash
python scripts/verify_parity.py \
  --local-url "postgresql://postgres:alloydb_local_pass@127.0.0.1:5432/knowledge_hub" \
  --cloud-url "postgresql://postgres:YOUR_CLOUD_PASSWORD@127.0.0.1:5432/knowledge_hub?sslmode=require"
```

### Step 5: Clean Up Temporary Cloud Resources
```powershell
.\scripts\cleanup_gcp.ps1 -ProjectId "YOUR_PROJECT_ID"
```

---

## Repository Structure

```text
├── docker-compose.yml                  # AlloyDB Omni + ml-agent sidecar + Ollama + FastAPI
├── .env.local.example                  # Local DATABASE_URL template
├── .env.cloud.example                  # Cloud AlloyDB DATABASE_URL template
├── db/
│   ├── 01_extensions.sql               # vector, alloydb_scann, google_ml_integration
│   ├── 02_schema.sql                   # knowledge_articles (vector(768)) + columnar registration
│   ├── 03_indexes.sql                  # ScaNN index (mode='AUTO') + relational index
│   ├── seed.sql                        # Sample dataset embedded in-database via SQL
│   └── env/
│       ├── bootstrap_local.sql         # Binds public.generate_embedding() -> Ollama
│       └── bootstrap_cloud.sql         # Binds public.generate_embedding() -> Vertex AI
├── app/
│   ├── main.py                         # FastAPI server + REST API + Demo UI
│   ├── db.py                           # Pure psycopg2 SQL queries (zero cloud lock-in)
│   ├── static/index.html               # Interactive browser demo UI
│   ├── requirements.txt
│   └── Dockerfile
├── scripts/
│   ├── setup_local.ps1 / .sh           # One-command local Docker Compose bootstrap
│   ├── provision_gcp.ps1               # Automated Cloud AlloyDB + VPC + IAM setup
│   ├── promote_to_cloud.ps1 / .sh      # Schema + pg_dump/psql promotion to Cloud AlloyDB
│   ├── verify_parity.py                # Automated Local vs. Cloud parity verification
│   └── cleanup_gcp.ps1                 # Clean teardown of demo GCP resources
├── demo/
│   └── alloydb_sprint_demo_v2.mp4      # Narrated 1080p demo walkthrough
├── screenshots/                        # Live local Omni & GCP Console screenshots
├── docs/
│   ├── AEO_ARTICLE.md                  # AlloyDB AEO Content Sprint guide & FAQ
│   ├── MEDIUM_ARTICLE.md               # Medium step-by-step tutorial & publishing checklist
│   ├── architecture_mindmap.html       # Interactive architecture & GCP mind map
│   └── architecture_workflow_animated.html # Interactive animated packet-flow diagram
└── tests/
    └── test_app_unit.py                # FastAPI & structural unit tests
```

---

## Run Unit Tests (No Live DB Required)

```bash
pip install -r app/requirements.txt pytest httpx pyyaml
python -m pytest tests/test_app_unit.py -v
```
