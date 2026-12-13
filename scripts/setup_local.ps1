param(
    [string]$PgUser = "postgres",
    [string]$PgDb = "knowledge_hub"
)

$ErrorActionPreference = "Stop"

Write-Host "[1/6] Starting AlloyDB Omni, Ollama, and App containers..." -ForegroundColor Cyan
docker compose up -d --build

Write-Host "[2/6] Waiting for AlloyDB Omni healthcheck..." -ForegroundColor Cyan
do {
    Start-Sleep -Seconds 3
    $health = docker inspect -f "{{.State.Health.Status}}" alloydb-omni-local 2>$null
} while ($health -ne "healthy")

Write-Host "[3/6] Enabling extensions, columnar engine, and Omni local ML agent flags..." -ForegroundColor Cyan
docker exec -i alloydb-omni-local psql -U $PgUser -d $PgDb -v ON_ERROR_STOP=1 -f /workspace/db/01_extensions.sql
docker exec alloydb-omni-local psql -U $PgUser -d $PgDb -v ON_ERROR_STOP=1 -c "ALTER SYSTEM SET google_columnar_engine.enabled = 'on';"
docker exec alloydb-omni-local psql -U $PgUser -d $PgDb -v ON_ERROR_STOP=1 -c "ALTER SYSTEM SET google_ml_integration.request_timeout_in_seconds = 600;"
docker exec alloydb-omni-local psql -U $PgUser -d $PgDb -v ON_ERROR_STOP=1 -c "ALTER SYSTEM SET google_ml_integration.optimized_ml_agent = 'off';"

Write-Host "[4/6] Restarting AlloyDB Omni and ML agent sidecar so system flags take effect..." -ForegroundColor Cyan
docker restart alloydb-omni-local | Out-Null
do {
    Start-Sleep -Seconds 3
    $health = docker inspect -f "{{.State.Health.Status}}" alloydb-omni-local 2>$null
} while ($health -ne "healthy")
docker restart alloydb-omni-ml-agent | Out-Null

Write-Host "[5/6] Pulling offline embedding model (nomic-embed-text, 768 dims) in Ollama..." -ForegroundColor Cyan
docker exec alloydb-local-ollama ollama pull nomic-embed-text

Write-Host "[6/6] Applying schema, ScaNN index, local ML binding, and seed data..." -ForegroundColor Cyan
docker exec -i alloydb-omni-local psql -U $PgUser -d $PgDb -v ON_ERROR_STOP=1 -f /workspace/db/02_schema.sql
docker exec -i alloydb-omni-local psql -U $PgUser -d $PgDb -v ON_ERROR_STOP=1 -f /workspace/db/03_indexes.sql
docker exec -i alloydb-omni-local psql -U $PgUser -d $PgDb -v ON_ERROR_STOP=1 -f /workspace/db/env/bootstrap_local.sql
docker exec -i alloydb-omni-local psql -U $PgUser -d $PgDb -v ON_ERROR_STOP=1 -f /workspace/db/seed.sql

Write-Host ""
Write-Host "Local AlloyDB Omni is ready! Open http://localhost:8000" -ForegroundColor Green
