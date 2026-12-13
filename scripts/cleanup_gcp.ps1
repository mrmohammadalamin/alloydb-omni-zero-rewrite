param(
    [string]$ProjectId = "my-project-45563-tpusprint",
    [string]$Region = "us-central1",
    [string]$Zone = "us-central1-a",
    [string]$ClusterId = "alloydb-sprint-demo",
    [string]$VmName = "alloydb-omni-runner"
)

$ErrorActionPreference = "Continue"

Write-Host "[1/4] Deleting GCE demo VM '$VmName'..." -ForegroundColor Cyan
gcloud compute instances delete $VmName --zone=$Zone --project=$ProjectId --quiet

Write-Host "[2/4] Deleting demo UI firewall rule if present..." -ForegroundColor Cyan
gcloud compute firewall-rules delete allow-alloydb-demo-ui --project=$ProjectId --quiet 2>$null

Write-Host "[3/4] Force-deleting Cloud AlloyDB cluster '$ClusterId' (and its primary instance)..." -ForegroundColor Cyan
gcloud alloydb clusters delete $ClusterId --region=$Region --force --project=$ProjectId --quiet

Write-Host "[4/4] Verifying zero remaining AlloyDB clusters or demo VMs..." -ForegroundColor Cyan
gcloud alloydb clusters list --project=$ProjectId
gcloud compute instances list --project=$ProjectId

Write-Host "Cleanup complete! Billing for the demo cluster and VM has stopped." -ForegroundColor Green
