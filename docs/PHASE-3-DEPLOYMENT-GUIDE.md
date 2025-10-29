# Phase 3: Azure Functions Deployment Guide

> **Status:** Ready to Deploy  
> **Estimated Time:** 30-45 minutes  
> **Prerequisites:** Phase 2 complete (Azure infrastructure created)

---

## 📋 Overview

This guide covers deploying the two Azure Functions to the `procesadora-functions` Function App:

1. **func_blob_trigger_upload** - Triggers when .pbit files are uploaded
2. **func_queue_trigger_process** - Processes events from the processing-events queue

---

## 🚀 Option 1: Automated Deployment (Recommended)

### Using Azure Cloud Shell

1. **Open Azure Cloud Shell**
   - Go to https://portal.azure.com
   - Click the Cloud Shell icon (>_) in the top menu
   - Select **Bash** if prompted

2. **Upload the deployment script**
   ```bash
   # Upload the deploy-functions.sh script using the "Upload/Download files" button
   # Or copy-paste the script content directly
   ```

3. **Make the script executable**
   ```bash
   chmod +x deploy-functions.sh
   ```

4. **Run the deployment script**
   ```bash
   ./deploy-functions.sh
   ```

5. **Wait for completion**
   - The script will:
     - Get the storage account connection string
     - Configure Function App settings
     - Create deployment package
     - Deploy both functions
     - Show success message

---

## 🔧 Option 2: Manual Deployment via Azure Portal

### Step 1: Configure Function App Settings

1. Go to **Azure Portal** → **Resource Groups** → **procesadora_group**
2. Click on **procesadora-functions**
3. In the left menu, click **Configuration** (under Settings)
4. Click **+ New application setting** and add each of these:

   | Name | Value |
   |------|-------|
   | `CONTAINER_PBITS_IN` | `pbits-in` |
   | `CONTAINER_RESULTS_STRUCTURE` | `results-structure` |
   | `CONTAINER_RESULTS_UNIFIED` | `results-unified` |
   | `CONTAINER_LOGS` | `logs` |
   | `CONTAINER_ERROR_HANDLING` | `error-handling` |
   | `QUEUE_PBITS_TO_PROCESS` | `pbits-to-process` |
   | `QUEUE_PROCESSING_EVENTS` | `processing-events` |
   | `QUEUE_MANUAL_REVIEW` | `manual-review` |
   | `QUEUE_MERGES_TO_RUN` | `merges-to-run` |

5. Click **Save** at the top

### Step 2: Deploy Functions via VS Code (if available)

1. **Install VS Code Azure Functions Extension**
   - Open VS Code
   - Install "Azure Functions" extension

2. **Sign in to Azure**
   - Click Azure icon in sidebar
   - Sign in with your Azure account

3. **Deploy**
   - Right-click on the `functions` folder
   - Select "Deploy to Function App..."
   - Choose `procesadora-functions`
   - Confirm deployment

### Step 3: Deploy Functions via ZIP (Alternative)

1. **Create ZIP file**
   ```bash
   cd Azure-Sequential-Processing-Project/functions
   zip -r functions.zip .
   ```

2. **Upload via Azure Portal**
   - Go to Function App → **Deployment Center**
   - Select **ZIP Deploy**
   - Upload `functions.zip`
   - Wait for deployment to complete

---

## ✅ Verification Steps

### 1. Check Function App Status

```bash
az functionapp list --resource-group procesadora_group --output table
```

Expected output:
```
Name                   Location    State    ResourceGroup
---------------------  ----------  -------  -----------------
procesadora-functions  East US     Running  procesadora_group
```

### 2. List Deployed Functions

```bash
az functionapp function list \
    --name procesadora-functions \
    --resource-group procesadora_group \
    --output table
```

Expected output:
```
Name                         Status
---------------------------  --------
func_blob_trigger_upload     Enabled
func_queue_trigger_process   Enabled
```

### 3. Check Function Logs

```bash
az functionapp logs tail \
    --name procesadora-functions \
    --resource-group procesadora_group
```

### 4. Test Blob Trigger Function

1. **Upload a test file**
   ```bash
   # Get storage account connection string
   CONN=$(az storage account show-connection-string \
       --name procesadorastorage \
       --resource-group procesadora_group \
       --query connectionString -o tsv)
   
   # Create a test file
   echo "test" > test.pbit
   
   # Upload to pbits-in/testuser/
   az storage blob upload \
       --connection-string "$CONN" \
       --container-name pbits-in \
       --name testuser/test.pbit \
       --file test.pbit
   ```

2. **Check if message was created in queue**
   ```bash
   az storage message peek \
       --connection-string "$CONN" \
       --queue-name pbits-to-process
   ```

   Expected: You should see a JSON message with job details

### 5. Test Queue Trigger Function

1. **Send a test message to processing-events queue**
   ```bash
   TEST_MSG='{
     "type": "job-done",
     "jobId": "test-job-001",
     "userId": "testuser",
     "structureUrl": "https://test.com/file.xlsx",
     "logUrl": "https://test.com/log.txt",
     "durationSec": 100,
     "timestamp": "2025-10-21T12:00:00Z"
   }'
   
   az storage message put \
       --connection-string "$CONN" \
       --queue-name processing-events \
       --content "$TEST_MSG"
   ```

2. **Check function logs**
   ```bash
   az functionapp logs tail \
       --name procesadora-functions \
       --resource-group procesadora_group
   ```

   Expected: You should see log entries showing the message was processed

---

## 🐛 Troubleshooting

### Functions not appearing

**Problem:** Functions don't show up after deployment

**Solution:**
1. Check deployment logs:
   ```bash
   az functionapp deployment list \
       --name procesadora-functions \
       --resource-group procesadora_group
   ```

2. Restart Function App:
   ```bash
   az functionapp restart \
       --name procesadora-functions \
       --resource-group procesadora_group
   ```

### Blob trigger not firing

**Problem:** Uploading files doesn't trigger the function

**Solution:**
1. Check if `AzureWebJobsStorage` is configured:
   ```bash
   az functionapp config appsettings list \
       --name procesadora-functions \
       --resource-group procesadora_group \
       --query "[?name=='AzureWebJobsStorage']"
   ```

2. Verify blob container exists:
   ```bash
   az storage container list \
       --connection-string "$CONN" \
       --query "[?name=='pbits-in']"
   ```

### Queue trigger not processing messages

**Problem:** Messages stay in queue and aren't processed

**Solution:**
1. Check queue exists:
   ```bash
   az storage queue list \
       --connection-string "$CONN" \
       --query "[?name=='processing-events']"
   ```

2. Check function binding configuration in `function.json`

3. Restart Function App

---

## 📊 Expected Results

After successful deployment:

✅ **Function App Status:** Running  
✅ **Functions Deployed:** 2 (func_blob_trigger_upload, func_queue_trigger_process)  
✅ **Application Settings:** 9 settings configured  
✅ **Blob Trigger:** Fires when files uploaded to `pbits-in/{userId}/{fileName}`  
✅ **Queue Trigger:** Processes messages from `processing-events` queue  
✅ **Logs:** Visible in Azure Portal and via CLI  

---

## 🎯 Next Steps

After Phase 3 is complete:

1. **Phase 4:** Configure VM Runner
2. **Phase 5:** End-to-end testing
3. **Phase 6:** Documentation
4. **Phase 7:** Delivery to client

---

## 📝 Notes

- **Deployment time:** ~5-10 minutes
- **Cold start:** First function execution may take 10-30 seconds
- **Logs retention:** 7 days by default
- **Cost:** Consumption plan = pay per execution (likely stays in free tier)

---

## 🔗 Useful Links

- [Azure Functions Python Developer Guide](https://docs.microsoft.com/azure/azure-functions/functions-reference-python)
- [Azure Functions Triggers and Bindings](https://docs.microsoft.com/azure/azure-functions/functions-triggers-bindings)
- [Azure Functions Best Practices](https://docs.microsoft.com/azure/azure-functions/functions-best-practices)

