param(
    [string]$ProjectId = "my-project-45563-tpusprint",
    [string]$Region = "us-central1",
    [string]$Zone = "us-central1-a",
    [string]$ClusterId = "alloydb-sprint-demo",
    [string]$InstanceId = "alloydb-sprint-primary",
    [string]$VmName = "alloydb-omni-runner",
    [string]$Password = "AlloydbDemo2026!",
    [string]$Network = "default"
)

$ErrorActionPreference = "Stop"

Write-Host "[1/6] Setting project & enabling required APIs (alloydb, compute, servicenetworking, aiplatform)..." -ForegroundColor Cyan
gcloud config set project $ProjectId | Out-Null
gcloud services enable alloydb.googleapis.com compute.googleapis.com servicenetworking.googleapis.com aiplatform.googleapis.com --project=$ProjectId

Write-Host "[2/6] Ensuring Private Services Access peering on VPC '$Network'..." -ForegroundColor Cyan
$rangeExists = gcloud compute addresses list --global --filter="name=alloydb-psa-range" --format="value(name)" --project=$ProjectId
if (-not $rangeExists) {
    gcloud compute addresses create alloydb-psa-range `
        --global --purpose=VPC_PEERING --prefix-length=16 --network=$Network --project=$ProjectId
}
$peeringExists = gcloud services vpc-peerings list --network=$Network --project=$ProjectId --format="value(network)" 2>$null
if (-not $peeringExists) {
    gcloud services vpc-peerings connect `
        --service=servicenetworking.googleapis.com --ranges=alloydb-psa-range --network=$Network --project=$ProjectId
}

Write-Host "[3/6] Creating minimal Cloud AlloyDB cluster & ZONAL 2-vCPU primary instance (lowest demo cost)..." -ForegroundColor Cyan
$clusterExists = gcloud alloydb clusters list --region=$Region --filter="name~$ClusterId" --format="value(name)" --project=$ProjectId
if (-not $clusterExists) {
    gcloud alloydb clusters create $ClusterId `
        --region=$Region --network=$Network --password=$Password --database-version=POSTGRES_16 --project=$ProjectId
}

$instanceExists = gcloud alloydb instances list --cluster=$ClusterId --region=$Region --filter="name~$InstanceId" --format="value(name)" --project=$ProjectId
if (-not $instanceExists) {
    gcloud alloydb instances create $InstanceId `
        --cluster=$ClusterId --region=$Region --instance-type=PRIMARY `
        --cpu-count=2 --availability-type=ZONAL `
        --database-flags="google_columnar_engine.enabled=on,google_ml_integration.enable_model_support=on" `
        --project=$ProjectId
}

Write-Host "[4/6] Granting AlloyDB Service Agent Vertex AI User role (roles/aiplatform.user)..." -ForegroundColor Cyan
$projectNumber = gcloud projects describe $ProjectId --format="value(projectNumber)"
$serviceAgent = "service-$projectNumber@gcp-sa-alloydb.iam.gserviceaccount.com"
gcloud projects add-iam-policy-binding $ProjectId `
    --member="serviceAccount:$serviceAgent" --role="roles/aiplatform.user" --quiet | Out-Null

Write-Host "[5/6] Creating demo GCE runner VM ($VmName, e2-standard-2) with Docker + Auth Proxy..." -ForegroundColor Cyan
$vmExists = gcloud compute instances list --zones=$Zone --filter="name=$VmName" --format="value(name)" --project=$ProjectId
if (-not $vmExists) {
    gcloud compute instances create $VmName `
        --zone=$Zone --machine-type=e2-standard-2 --image-family=debian-12 --image-project=debian-cloud `
        --boot-disk-size=50GB --scopes=cloud-platform --tags=alloydb-demo --project=$ProjectId
}

Write-Host "[6/6] Fetching Cloud AlloyDB private IP & connection info..." -ForegroundColor Cyan
$alloydbIp = gcloud alloydb instances describe $InstanceId --cluster=$ClusterId --region=$Region --format="value(ipAddress)" --project=$ProjectId
Write-Host ""
Write-Host "Provisioning Complete!" -ForegroundColor Green
Write-Host "Cloud AlloyDB Private IP : $alloydbIp"
Write-Host "Demo VM                  : $VmName ($Zone)"
Write-Host "IMPORTANT: Run .\scripts\cleanup_gcp.ps1 as soon as you finish recording your demo!" -ForegroundColor Yellow
