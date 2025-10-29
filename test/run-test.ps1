# PowerShell script to run queue trigger test
# Sets environment variable and runs test

$env:AZURE_STORAGE_CONNECTION_STRING = "DefaultEndpointsProtocol=https;EndpointSuffix=core.windows.net;AccountName=YOUR_STORAGE_ACCOUNT_NAME;AccountKey=YOUR_STORAGE_ACCOUNT_KEY;BlobEndpoint=https://YOUR_STORAGE_ACCOUNT_NAME.blob.core.windows.net/;FileEndpoint=https://YOUR_STORAGE_ACCOUNT_NAME.file.core.windows.net/;QueueEndpoint=https://YOUR_STORAGE_ACCOUNT_NAME.queue.core.windows.net/;TableEndpoint=https://YOUR_STORAGE_ACCOUNT_NAME.table.core.windows.net/"

Write-Host ""
Write-Host "============================================" -ForegroundColor Cyan
Write-Host "Azure Queue Trigger Test Suite" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan
Write-Host ""

Write-Host "[1/3] Checking queue status BEFORE test..." -ForegroundColor Yellow
python check-queues.py
Write-Host ""

Write-Host "[2/3] Running queue trigger test..." -ForegroundColor Yellow
python test-queue-trigger.py
Write-Host ""

Write-Host "[3/3] Checking queue status AFTER test..." -ForegroundColor Yellow
python check-queues.py
Write-Host ""

Write-Host "============================================" -ForegroundColor Cyan
Write-Host "Test Complete!" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan

