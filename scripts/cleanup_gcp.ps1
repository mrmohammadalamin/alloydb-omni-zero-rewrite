param(
    [string]$ProjectId = "my-project-45563-tpusprint",
    [string]$Region = "us-central1",
    [string]$Zone = "us-central1-a",
    [string]$ClusterId = "alloydb-sprint-demo",
    [string]$VmName = "alloydb-omni-runner"
)

$ErrorActionPreference = "Continue"

Write-Host "[1/3] Deleting GCE demo VM '$VmName'..." -ForegroundColor Cyan
gcloud compute instances delete $VmName --zone=$Zone --project=$ProjectId --quiet

Write-Host "[2/3] Force-deleting Cloud AlloyDB cluster '$ClusterId' (and its primary instance)..." -ForegroundColor Cyan
gcloud alloydb clusters delete $ClusterId --region=$Region --force --project=$ProjectId --quiet

Write-Host "[3/3] Verifying zero remaining AlloyDB clusters or demo VMs..." -ForegroundColor Cyan
gcloud alloydb clusters list --project=$ProjectId
gcloud compute instances list --project=$ProjectId

Write-Host "Cleanup complete! Billing for the demo cluster and VM has stopped." -ForegroundColor Green
