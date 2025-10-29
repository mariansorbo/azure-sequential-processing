# Troubleshooting Guide
**Azure Sequential Processing System**  
**Version:** 1.0.0  
**Last Updated:** 2025-10-22  

---

## 📋 Table of Contents

- [Common Issues](#common-issues)
- [Azure Functions Issues](#azure-functions-issues)
- [VM Runner Issues](#vm-runner-issues)
- [Storage Issues](#storage-issues)
- [Queue Issues](#queue-issues)
- [PowerShell Script Issues](#powershell-script-issues)
- [Diagnostic Tools](#diagnostic-tools)
- [Getting Help](#getting-help)

---

## 🔧 Common Issues

### Issue: File uploaded but no processing starts

**Symptoms:**
- .pbit file uploaded to `pbits-in` container
- No message appears in `pbits-to-process` queue
- No processing activity

**Possible Causes:**
1. Azure Function `func_blob_trigger_upload` is disabled
2. Function has an error and is not running
3. File uploaded to wrong container or path

**Solutions:**

```bash
# 1. Check if function is enabled
az functionapp function show \
  --name procesadora-functions \
  --resource-group procesadora_group \
  --function-name func_blob_trigger_upload

# 2. Check function logs
az functionapp logs show \
  --name procesadora-functions \
  --resource-group procesadora_group \
  --max-events 50

# 3. Verify file path
# Correct: pbits-in/{userId}/filename.pbit
# Wrong: pbits-in/filename.pbit (missing userId)
```

---

### Issue: VM Runner not processing jobs

**Symptoms:**
- Messages in `pbits-to-process` queue
- VM Runner is running but not processing
- No error messages

**Possible Causes:**
1. Connection string not configured
2. VM Runner not polling correctly
3. Network connectivity issues

**Solutions:**

```powershell
# 1. Verify connection string
$env:AZURE_STORAGE_CONNECTION_STRING
# Should output: DefaultEndpointsProtocol=https;...

# 2. Test connectivity
az storage queue list --connection-string $env:AZURE_STORAGE_CONNECTION_STRING

# 3. Check VM Runner logs
# Look for "Polling queues..." message
# Should appear every 10 seconds
```

---

### Issue: Merge not triggered after 5 jobs

**Symptoms:**
- 5 or more jobs completed
- No merge message in `merges-to-run` queue
- Individual results uploaded correctly

**Known Issue:** This is a documented issue (#1 in KNOWN-ISSUES.md)

**Root Cause:** Azure Functions Consumption Plan resets in-memory state between invocations

**Workaround:**

```bash
# Manual merge trigger
# Create merge message manually
az storage message put \
  --queue-name merges-to-run \
  --content '{
    "type": "merge-user",
    "mergeId": "merge-manual-001",
    "userId": "your-user-id",
    "expected": {"kind": "structure-only"},
    "timestamp": "2025-10-22T00:00:00Z"
  }' \
  --connection-string $env:AZURE_STORAGE_CONNECTION_STRING
```

**Permanent Solution:** Deploy `__init___v2.py` version with Azure Table Storage (see KNOWN-ISSUES.md)

---

## ⚡ Azure Functions Issues

### Issue: Function deployment fails

**Error:** `WEBSITE_RUN_FROM_PACKAGE` blocks deployment

**Solution:**

```bash
# Remove the blocking setting
az functionapp config appsettings delete \
  --name procesadora-functions \
  --resource-group procesadora_group \
  --setting-names WEBSITE_RUN_FROM_PACKAGE

# Restart function app
az functionapp restart \
  --name procesadora-functions \
  --resource-group procesadora_group

# Wait 30 seconds, then re-deploy
```

---

### Issue: Function shows "Read-only mode" in Azure Portal

**Cause:** `WEBSITE_RUN_FROM_PACKAGE` setting is configured

**Solution:** See "Function deployment fails" above

---

### Issue: Function logs show errors

**How to view logs:**

```bash
# Method 1: Azure CLI
az functionapp logs show \
  --name procesadora-functions \
  --resource-group procesadora_group \
  --max-events 100

# Method 2: Live streaming
az webapp log tail \
  --name procesadora-functions \
  --resource-group procesadora_group

# Method 3: Azure Portal
# Navigate to: Function App > Functions > [Function Name] > Monitor
```

**Common errors:**

| Error | Cause | Solution |
|-------|-------|----------|
| `ModuleNotFoundError` | Missing Python package | Update `requirements.txt` and redeploy |
| `Connection timeout` | Network issue | Check firewall rules |
| `Queue not found` | Queue doesn't exist | Run `create-azure-resources.sh` |
| `Blob not found` | File deleted before processing | Check retention policy |

---

## 🖥️ VM Runner Issues

### Issue: VM Runner crashes immediately

**Symptoms:**
- Script starts then exits
- Error message about missing modules

**Solution:**

```powershell
# Install dependencies
cd vm-runner
pip install -r requirements.txt

# Verify installation
python -c "import azure.storage.queue; print('OK')"
python -c "import azure.storage.blob; print('OK')"
python -c "import pandas; print('OK')"
```

---

### Issue: PowerShell script fails

**Symptoms:**
- Job downloaded successfully
- PowerShell script execution fails
- Error in logs container

**Common causes:**

1. **Power BI Desktop not installed**
   ```powershell
   # Check if Power BI is installed
   Test-Path "C:\Program Files\Microsoft Power BI Desktop\bin\PBIDesktop.exe"
   ```

2. **PowerShell version too old**
   ```powershell
   # Check PowerShell version (need 7.0+)
   $PSVersionTable.PSVersion
   ```

3. **File corrupted**
   - Download .pbit file manually and test
   - Try opening in Power BI Desktop

---

### Issue: Results not uploaded

**Symptoms:**
- PowerShell script completes successfully
- Excel file created locally
- File not appearing in `results-structure` container

**Solution:**

```powershell
# Check if file exists locally
Get-ChildItem -Path ".\temp\results" -Recurse

# Test upload manually
az storage blob upload \
  --account-name procesadorastorage \
  --container-name results-structure \
  --name test-user/test-result.xlsx \
  --file .\temp\results\test-result.xlsx

# Check VM Runner logs for upload errors
```

---

## 💾 Storage Issues

### Issue: Cannot access storage account

**Error:** `AuthenticationFailed` or `Connection timeout`

**Solutions:**

```bash
# 1. Verify connection string
az storage account show-connection-string \
  --name procesadorastorage \
  --resource-group procesadora_group

# 2. Check firewall rules
az storage account show \
  --name procesadorastorage \
  --resource-group procesadora_group \
  --query networkRuleSet

# 3. Test connectivity
az storage container list \
  --connection-string $env:AZURE_STORAGE_CONNECTION_STRING
```

---

### Issue: Blob not found

**Symptoms:**
- File uploaded successfully
- Later operations fail with "Blob not found"

**Possible causes:**
1. File deleted by another process
2. Wrong container or path
3. Lifecycle policy deleted file

**Solution:**

```bash
# Check blob exists
az storage blob exists \
  --account-name procesadorastorage \
  --container-name pbits-in \
  --name test-user/test-file.pbit

# List all blobs in container
az storage blob list \
  --account-name procesadorastorage \
  --container-name pbits-in \
  --prefix test-user/
```

---

## 📬 Queue Issues

### Issue: Messages stuck in queue

**Symptoms:**
- Messages visible in queue
- Not being processed
- DequeueCount increasing

**Causes:**
1. VM Runner not running
2. Processing fails repeatedly
3. Message format invalid

**Solutions:**

```bash
# 1. Check message count
az storage queue show \
  --name pbits-to-process \
  --account-name procesadorastorage

# 2. Peek at message content
az storage message peek \
  --queue-name pbits-to-process \
  --num-messages 5 \
  --account-name procesadorastorage

# 3. Clear stuck messages (CAUTION!)
az storage message clear \
  --queue-name pbits-to-process \
  --account-name procesadorastorage
```

---

### Issue: Queue not found

**Error:** `QueueNotFound`

**Solution:**

```bash
# Create missing queue
az storage queue create \
  --name pbits-to-process \
  --account-name procesadorastorage

# Or run full setup script
cd deploy
bash create-azure-resources.sh
```

---

## 📜 PowerShell Script Issues

### Issue: Script timeout

**Symptoms:**
- Script runs for long time
- Eventually times out
- Large .pbit file

**Solution:**

Increase timeout in `runner.py`:

```python
# Find this line in runner.py:
timeout_sec = 600  # 10 minutes

# Increase to:
timeout_sec = 1800  # 30 minutes
```

---

### Issue: Script returns error code

**Common error codes:**

| Code | Meaning | Solution |
|------|---------|----------|
| 1 | General error | Check script logs |
| 2 | File not found | Verify file path |
| 3 | Power BI error | Check .pbit file validity |
| 5 | Access denied | Check file permissions |

**How to debug:**

```powershell
# Run script manually
cd vm-runner
.\MASTER-DMV-EXTRACTION.ps1 -PbitPath "test.pbit" -OutputPath "output.xlsx"

# Check error details
$LASTEXITCODE
$Error[0]
```

---

## 🔍 Diagnostic Tools

### Check System Health

```bash
# Check all Azure resources
az resource list \
  --resource-group procesadora_group \
  --output table

# Check function app status
az functionapp show \
  --name procesadora-functions \
  --resource-group procesadora_group \
  --query state

# Check all queues
az storage queue list \
  --account-name procesadorastorage \
  --output table
```

### Monitor Queue Activity

```python
# Use check-queues.py script
cd test
python check-queues.py

# Output shows message count in all queues
```

### View Function Logs

```bash
# Real-time logs
az webapp log tail \
  --name procesadora-functions \
  --resource-group procesadora_group

# Recent logs
az functionapp logs show \
  --name procesadora-functions \
  --resource-group procesadora_group \
  --max-events 100
```

---

## 🆘 Getting Help

### Before Asking for Help

Collect this information:

1. **Error message** (full text)
2. **Steps to reproduce**
3. **Function logs** (last 50 events)
4. **Queue status** (message counts)
5. **Environment details** (Azure region, VM OS, etc.)

### Diagnostic Commands

```bash
# Run full diagnostic
cd test
python check-queues.py > diagnostic.txt
az functionapp logs show --name procesadora-functions --resource-group procesadora_group --max-events 50 >> diagnostic.txt
az storage account show --name procesadorastorage --resource-group procesadora_group >> diagnostic.txt
```

### Contact Information

- **Project Documentation:** See README.md
- **Known Issues:** See KNOWN-ISSUES.md
- **Project Status:** See PROJECT-STATUS.md

---

## 📚 Additional Resources

- [Azure Functions Troubleshooting](https://docs.microsoft.com/en-us/azure/azure-functions/functions-diagnostics)
- [Azure Storage Troubleshooting](https://docs.microsoft.com/en-us/azure/storage/common/storage-monitoring-diagnosing-troubleshooting)
- [PowerShell Debugging](https://docs.microsoft.com/en-us/powershell/scripting/dev-cross-plat/debugging)

---

**Last Updated:** 2025-10-22  
**Version:** 1.0.0

