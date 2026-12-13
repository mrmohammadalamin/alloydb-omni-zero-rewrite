param(
    [Parameter(Mandatory = $true)]
    [string]$CloudDatabaseUrl,
    [string]$LocalPgUser = "postgres",
    [string]$LocalPgDb = "knowledge_hub"
)

$ErrorActionPreference = "Stop"
$DumpFile = Join-Path $env:TEMP "alloydb_omni_knowledge_data.sql"

Write-Host "[1/4] Applying identical extensions, schema, and ScaNN index to Cloud AlloyDB..." -ForegroundColor Cyan
psql "$CloudDatabaseUrl" -v ON_ERROR_STOP=1 -f db/01_extensions.sql
psql "$CloudDatabaseUrl" -v ON_ERROR_STOP=1 -f db/02_schema.sql
psql "$CloudDatabaseUrl" -v ON_ERROR_STOP=1 -f db/03_indexes.sql

Write-Host "[2/4] Binding Cloud Vertex AI (text-embedding-004) to public.generate_embedding()..." -ForegroundColor Cyan
psql "$CloudDatabaseUrl" -v ON_ERROR_STOP=1 -f db/env/bootstrap_cloud.sql

Write-Host "[3/4] Exporting local data + precomputed 768-dim vectors from AlloyDB Omni..." -ForegroundColor Cyan
docker exec alloydb-omni-local pg_dump -U $LocalPgUser -d $LocalPgDb --data-only --column-inserts --on-conflict-do-nothing --table=knowledge_articles > $DumpFile

Write-Host "[4/4] Restoring data into Cloud AlloyDB & updating planner stats..." -ForegroundColor Cyan
psql "$CloudDatabaseUrl" -v ON_ERROR_STOP=1 -f $DumpFile
psql "$CloudDatabaseUrl" -v ON_ERROR_STOP=1 -c "SELECT setval(pg_get_serial_sequence('knowledge_articles', 'id'), COALESCE(MAX(id), 1)) FROM knowledge_articles; ANALYZE knowledge_articles;"

Remove-Item $DumpFile -ErrorAction SilentlyContinue
Write-Host ""
Write-Host "Promotion complete! Run the exact same app with DATABASE_URL pointed to Cloud AlloyDB." -ForegroundColor Green
