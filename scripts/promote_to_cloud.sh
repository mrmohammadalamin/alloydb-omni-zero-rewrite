#!/usr/bin/env bash
set -euo pipefail

CLOUD_DATABASE_URL="${1:?Usage: $0 <CLOUD_DATABASE_URL>}"
LOCAL_PG_USER="${POSTGRES_USER:-postgres}"
LOCAL_PG_DB="${POSTGRES_DB:-knowledge_hub}"
DUMP_FILE="$(mktemp /tmp/alloydb_omni_data.XXXXXX.sql)"
trap 'rm -f "$DUMP_FILE"' EXIT

# Ensure target database exists on Cloud AlloyDB before running migrations
ADMIN_URL="$(python3 -c '
import sys, urllib.parse as u
p = u.urlparse(sys.argv[1])
print(u.urlunparse(p._replace(path="/postgres")))
' "$CLOUD_DATABASE_URL")"
TARGET_DB="$(python3 -c '
import sys, urllib.parse as u
print(u.urlparse(sys.argv[1]).path.lstrip("/") or "knowledge_hub")
' "$CLOUD_DATABASE_URL")"

if ! psql "$ADMIN_URL" -tAc "SELECT 1 FROM pg_database WHERE datname='${TARGET_DB}'" | grep -q 1; then
  echo "[0/4] Creating database '${TARGET_DB}' on Cloud AlloyDB..."
  psql "$ADMIN_URL" -v ON_ERROR_STOP=1 -c "CREATE DATABASE \"${TARGET_DB}\";"
fi

echo "[1/4] Applying identical extensions, schema, and ScaNN index to Cloud AlloyDB..."
psql "$CLOUD_DATABASE_URL" -v ON_ERROR_STOP=1 -f db/01_extensions.sql
psql "$CLOUD_DATABASE_URL" -v ON_ERROR_STOP=1 -f db/02_schema.sql
psql "$CLOUD_DATABASE_URL" -v ON_ERROR_STOP=1 -f db/03_indexes.sql

echo "[2/4] Binding Cloud Vertex AI (text-embedding-004) to public.generate_embedding()..."
psql "$CLOUD_DATABASE_URL" -v ON_ERROR_STOP=1 -f db/env/bootstrap_cloud.sql

echo "[3/4] Exporting local data + precomputed 768-dim vectors from AlloyDB Omni..."
docker exec alloydb-omni-local pg_dump -U "$LOCAL_PG_USER" -d "$LOCAL_PG_DB" \
  --data-only --column-inserts --on-conflict-do-nothing --table=knowledge_articles > "$DUMP_FILE"

echo "[4/4] Restoring data into Cloud AlloyDB & updating planner stats..."
psql "$CLOUD_DATABASE_URL" -v ON_ERROR_STOP=1 -f "$DUMP_FILE"
psql "$CLOUD_DATABASE_URL" -v ON_ERROR_STOP=1 -c \
  "SELECT setval(pg_get_serial_sequence('knowledge_articles', 'id'), COALESCE(MAX(id), 1)) FROM knowledge_articles; ANALYZE knowledge_articles;"

echo "Promotion complete! Point DATABASE_URL to Cloud AlloyDB with zero app rewrites."
