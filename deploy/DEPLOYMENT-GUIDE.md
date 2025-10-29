# Azure Function Deployment Guide
**Date:** 2025-10-21  
**Purpose:** Deploy updated func_queue_trigger_process with bug fix  
**Estimated Time:** 5 minutes  

---

## 🎯 What We're Deploying

**Updated Function:** `func_queue_trigger_process`  
**Bug Fixed:** In-memory state issue (state now persists using job number parsing)  
**Version:** Simple test version (no external dependencies)  

---

## 📋 Prerequisites

- ✅ Azure Cloud Shell access
- ✅ Contributor access to `procesadora_group` resource group
- ✅ Azure Functions Core Tools (pre-installed in Cloud Shell)

---

## 🚀 Deployment Steps

### Step 1: Open Azure Cloud Shell

1. Go to: https://shell.azure.com
2. Select **Bash** (not PowerShell)
3. Wait for shell to initialize

---

### Step 2: Upload Deployment Script

**Option A: Copy-Paste (Easiest)**

1. Copy the entire content of `deploy/deploy-updated-function.sh`
2. In Cloud Shell, run:
   ```bash
   nano deploy-function.sh
   ```
3. Paste the script content
4. Press `Ctrl+X`, then `Y`, then `Enter` to save

**Option B: Upload File**

1. Click the **Upload/Download files** button (📁 icon) in Cloud Shell toolbar
2. Select **Upload**
3. Choose `deploy/deploy-updated-function.sh` from your local machine
4. Wait for upload to complete

---

### Step 3: Make Script Executable

```bash
chmod +x deploy-function.sh
```

---

### Step 4: Run Deployment Script

```bash
./deploy-function.sh
```

**Expected Output:**
```
==========================================
Azure Function Deployment Script
==========================================

📋 Configuration:
  Resource Group: procesadora_group
  Function App: procesadora-functions
  Deploy Directory: /home/caua/functions-deploy

📁 Step 1: Creating deployment directory...
✅ Deployment directory created

📝 Step 2: Creating function.json for func_queue_trigger_process...
✅ function.json created

📝 Step 3: Creating __init__.py for func_queue_trigger_process...
✅ __init__.py created

📝 Step 4: Creating function.json for func_blob_trigger_upload...
✅ function.json created

📝 Step 5: Creating __init__.py for func_blob_trigger_upload...
✅ __init__.py created

📝 Step 6: Creating requirements.txt...
✅ requirements.txt created

📝 Step 7: Creating host.json...
✅ host.json created

🚀 Step 8: Deploying to Azure...

⚠️  This will take 2-3 minutes. Please wait...

Getting site publishing info...
Creating archive for current directory...
Uploading 2.45 KB [###############################################]
Upload completed successfully.
Deployment completed successfully.
Syncing triggers...
Functions in procesadora-functions:
    func_blob_trigger_upload - [blobTrigger]
    func_queue_trigger_process - [queueTrigger]

✅ Deployment complete!

🔄 Step 9: Restarting Function App...
✅ Function App restarted

==========================================
✅ DEPLOYMENT SUCCESSFUL!
==========================================

Next steps:
  1. Wait 30-60 seconds for functions to initialize
  2. Run test script: python test/test-queue-trigger.py
  3. Verify merge message is created

To view logs:
  az functionapp logs show --name procesadora-functions --resource-group procesadora_group --max-events 20
```

---

### Step 5: Wait for Initialization

**Important:** Wait 30-60 seconds for the functions to fully initialize before testing.

You can check the status with:
```bash
az functionapp show --name procesadora-functions --resource-group procesadora_group --query "state" -o tsv
```

Expected output: `Running`

---

### Step 6: Verify Deployment

Check that both functions are enabled:

```bash
az functionapp function list --name procesadora-functions --resource-group procesadora_group --query "[].{name:name, status:config.disabled}" -o table
```

Expected output:
```
Name                        Status
--------------------------  --------
func_blob_trigger_upload    False
func_queue_trigger_process  False
```

(`False` means **enabled**)

---

## ✅ Verification

### Test the Updated Function

After deployment, run the test script from your local machine:

```powershell
cd Azure-Sequential-Processing-Project/test
python test-queue-trigger.py
```

**Expected Result:**
```
✅ Sent 5 job-done events to processing-events queue
✅ Waiting 15 seconds for Azure Function to process...
✅ Checked processing-events queue: 0 messages (all consumed)
✅ Merge message found in merges-to-run queue!

Merge Message:
{
  "type": "merge-user",
  "mergeId": "merge-20251021-235959-test-user",
  "userId": "test-user",
  "expected": {"kind": "structure-only"},
  "timestamp": "2025-10-21T23:59:59.123456Z"
}

✅ Queue trigger test PASSED!
```

---

## 🔍 Troubleshooting

### Issue 1: "func: command not found"

**Solution:** Azure Functions Core Tools is not installed in Cloud Shell.

Install it:
```bash
npm install -g azure-functions-core-tools@4 --unsafe-perm true
```

---

### Issue 2: Deployment fails with authentication error

**Solution:** Re-authenticate with Azure:

```bash
az login
az account set --subscription "Azure subscription 1"
```

---

### Issue 3: Functions not triggering after deployment

**Solution:** Restart the Function App:

```bash
az functionapp restart --name procesadora-functions --resource-group procesadora_group
```

Wait 60 seconds and try again.

---

### Issue 4: Want to see function logs

**View recent logs:**
```bash
az functionapp logs show --name procesadora-functions --resource-group procesadora_group --max-events 20
```

**Stream live logs:**
```bash
az webapp log tail --name procesadora-functions --resource-group procesadora_group
```

---

## 📊 What Changed

### Before (Buggy Version):
```python
# In-memory state (resets between invocations)
user_state = {}

def handle_job_done(event_data, mergeMsg):
    user_id = event_data.get("userId")
    
    if user_id not in user_state:
        user_state[user_id] = {"processedPbits": 0}
    
    user_state[user_id]["processedPbits"] += 1
    # ❌ State lost after function ends!
```

### After (Fixed Version):
```python
# Parse job number from jobId
def handle_job_done(event_data, mergeMsg):
    job_id = event_data.get("jobId")  # "pbit-test-005"
    user_id = event_data.get("userId")
    
    # Extract job number
    parts = job_id.split('-')
    job_num = int(parts[-1])  # 5
    
    # Trigger merge if multiple of 5
    if job_num % 5 == 0:
        trigger_merge(user_id, mergeMsg)
    # ✅ No state needed!
```

---

## 🎯 Next Steps After Deployment

1. ✅ **Re-run Test 2** - Verify queue trigger works
2. ✅ **Test 3: VM Runner** - Test .pbit processing
3. ✅ **Test 4: End-to-End** - Full pipeline test
4. ✅ **Phase 5 Complete** - Send update to client
5. ✅ **Phase 6: Documentation** - Final docs

---

## 📞 Support

If you encounter any issues:

1. Check the logs (see Troubleshooting section)
2. Verify Azure resources are running
3. Ensure connection string is correct
4. Contact me for assistance

---

**Deployment prepared by:** Caua Alves  
**Date:** 2025-10-21  
**Version:** 1.0  

