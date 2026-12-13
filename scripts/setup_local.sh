#!/usr/bin/env bash
set -euo pipefail

PG_USER="${POSTGRES_USER:-postgres}"
PG_DB="${POSTGRES_DB:-knowledge_hub}"

echo "[1/6] Starting AlloyDB Omni, Ollama, and App containers..."
docker compose up -d --build

echo "[2/6] Waiting for AlloyDB Omni healthcheck..."
until [ "$(docker inspect -f '{{.State.Health.Status}}' alloydb-omni-local 2>/dev/null)" = "healthy" ]; do
  sleep 3
done

echo "[3/6] Enabling extensions, columnar engine, and Omni local ML agent flags..."
docker exec -i alloydb-omni-local psql -U "$PG_USER" -d "$PG_DB" -v ON_ERROR_STOP=1 -f /workspace/db/01_extensions.sql
docker exec alloydb-omni-local psql -U "$PG_USER" -d "$PG_DB" -v ON_ERROR_STOP=1 -c "ALTER SYSTEM SET google_columnar_engine.enabled = 'on';"
docker exec alloydb-omni-local psql -U "$PG_USER" -d "$PG_DB" -v ON_ERROR_STOP=1 -c "ALTER SYSTEM SET google_ml_integration.request_timeout_in_seconds = 600;"
docker exec alloydb-omni-local psql -U "$PG_USER" -d "$PG_DB" -v ON_ERROR_STOP=1 -c "ALTER SYSTEM SET google_ml_integration.optimized_ml_agent = 'off';"

echo "[4/6] Restarting AlloyDB Omni and ML agent sidecar so system flags take effect..."
docker restart alloydb-omni-local >/dev/null
until [ "$(docker inspect -f '{{.State.Health.Status}}' alloydb-omni-local 2>/dev/null)" = "healthy" ]; do
  sleep 3
done
docker restart alloydb-omni-ml-agent >/dev/null

echo "[5/6] Pulling offline embedding model (nomic-embed-text, 768 dims) in Ollama..."
docker exec alloydb-local-ollama ollama pull nomic-embed-text

echo "[6/6] Applying schema, ScaNN index, local ML binding, and seed data..."
docker exec -i alloydb-omni-local psql -U "$PG_USER" -d "$PG_DB" -v ON_ERROR_STOP=1 -f /workspace/db/02_schema.sql
docker exec -i alloydb-omni-local psql -U "$PG_USER" -d "$PG_DB" -v ON_ERROR_STOP=1 -f /workspace/db/03_indexes.sql
docker exec -i alloydb-omni-local psql -U "$PG_USER" -d "$PG_DB" -v ON_ERROR_STOP=1 -f /workspace/db/env/bootstrap_local.sql
docker exec -i alloydb-omni-local psql -U "$PG_USER" -d "$PG_DB" -v ON_ERROR_STOP=1 -f /workspace/db/seed.sql

echo "Local AlloyDB Omni is ready! Open http://localhost:8000"
