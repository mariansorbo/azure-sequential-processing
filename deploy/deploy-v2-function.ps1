# Deploy Updated Function (v2 with Azure Table Storage)
# =====================================================
# This script deploys the updated func_queue_trigger_process with Azure Table Storage support
#
# Prerequisites:
# - Azure CLI installed and logged in
# - Contributor access to procesadora_group resource group
#
# Author: Caua Alves
# Date: 2025-10-23

# Configuration
$RESOURCE_GROUP = "procesadora_group"
$FUNCTION_APP = "procesadora-functions"
$LOCATION = "eastus"

Write-Host "=========================================" -ForegroundColor Cyan
Write-Host "Deploy Updated Function (v2)" -ForegroundColor Cyan
Write-Host "=========================================" -ForegroundColor Cyan
Write-Host ""

# Step 1: Navigate to functions directory
Write-Host "Step 1: Navigating to functions directory..." -ForegroundColor Yellow
$scriptPath = Split-Path -Parent $MyInvocation.MyCommand.Path
$functionsPath = Join-Path (Split-Path -Parent $scriptPath) "functions"
Set-Location $functionsPath
Write-Host "Current directory: $(Get-Location)" -ForegroundColor Green

# Step 2: Create deployment package
Write-Host ""
Write-Host "Step 2: Creating deployment package..." -ForegroundColor Yellow

# Remove old zip if exists
if (Test-Path "functions-v2.zip") {
    Remove-Item "functions-v2.zip" -Force
}

# Create zip file (excluding git, pycache, etc.)
$compress = @{
    Path = "func_blob_trigger_upload", "func_queue_trigger_process", "host.json", "requirements.txt"
    DestinationPath = "functions-v2.zip"
    CompressionLevel = "Optimal"
}
Compress-Archive @compress

Write-Host "✅ Created functions-v2.zip" -ForegroundColor Green

# Step 3: Deploy to Azure
Write-Host ""
Write-Host "Step 3: Deploying to Azure Function App..." -ForegroundColor Yellow

az functionapp deployment source config-zip `
    --resource-group $RESOURCE_GROUP `
    --name $FUNCTION_APP `
    --src functions-v2.zip

if ($LASTEXITCODE -eq 0) {
    Write-Host ""
    Write-Host "✅ Deployment complete!" -ForegroundColor Green
} else {
    Write-Host ""
    Write-Host "❌ Deployment failed!" -ForegroundColor Red
    exit 1
}

# Step 4: Verify deployment
Write-Host ""
Write-Host "Step 4: Verifying deployment..." -ForegroundColor Yellow

az functionapp function show `
    --resource-group $RESOURCE_GROUP `
    --name $FUNCTION_APP `
    --function-name func_queue_trigger_process

Write-Host ""
Write-Host "=========================================" -ForegroundColor Cyan
Write-Host "✅ DEPLOYMENT SUCCESSFUL!" -ForegroundColor Green
Write-Host "=========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Next steps:" -ForegroundColor Yellow
Write-Host "1. Verify the function is enabled in Azure Portal"
Write-Host "2. Check that PROCESADORA_TABLE environment variable is set"
Write-Host "3. Test with sample .pbit files"
Write-Host ""

