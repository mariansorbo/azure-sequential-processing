# Deploy Updated Function to Azure

## Option 1: Via Azure Cloud Shell (RECOMMENDED)

### Step 1: Upload files to Cloud Shell

1. Open Azure Cloud Shell: https://shell.azure.com
2. Upload these files:
   - `functions/func_queue_trigger_process/__init__.py`
   - `functions/requirements.txt`

### Step 2: Create deployment directory

```bash
mkdir -p ~/functions-deploy/func_queue_trigger_process
```

### Step 3: Move uploaded files

```bash
mv __init__.py ~/functions-deploy/func_queue_trigger_process/
mv requirements.txt ~/functions-deploy/
```

### Step 4: Copy other function files

```bash
# Copy function.json for func_queue_trigger_process
cat > ~/functions-deploy/func_queue_trigger_process/function.json << 'EOF'
{
  "scriptFile": "__init__.py",
  "bindings": [
    {
      "name": "msg",
      "type": "queueTrigger",
      "direction": "in",
      "queueName": "processing-events",
      "connection": "AzureWebJobsStorage"
    },
    {
      "name": "mergeMsg",
      "type": "queue",
      "direction": "out",
      "queueName": "merges-to-run",
      "connection": "AzureWebJobsStorage"
    }
  ]
}
EOF

# Copy host.json
cat > ~/functions-deploy/host.json << 'EOF'
{
  "version": "2.0",
  "logging": {
    "applicationInsights": {
      "samplingSettings": {
        "isEnabled": true,
        "maxTelemetryItemsPerSecond": 20
      }
    }
  },
  "extensionBundle": {
    "id": "Microsoft.Azure.Functions.ExtensionBundle",
    "version": "[3.*, 4.0.0)"
  }
}
EOF
```

### Step 5: Deploy using Azure Functions Core Tools

```bash
cd ~/functions-deploy
func azure functionapp publish procesadora-functions --python
```

---

## Option 2: Manual Update via Azure Portal

### Step 1: Open Azure Portal

1. Go to: https://portal.azure.com
2. Navigate to: **procesadora-functions** > **Functions** > **func_queue_trigger_process**

### Step 2: Update Code

1. Click on **"Code + Test"** in the left menu
2. Select `__init__.py` from the file dropdown
3. Replace the entire content with the updated code from:
   `Azure-Sequential-Processing-Project/functions/func_queue_trigger_process/__init__.py`
4. Click **"Save"**

### Step 3: Update Requirements

1. Go back to **procesadora-functions** (Function App level)
2. Click on **"App Files"** in the left menu
3. Select `requirements.txt` from the dropdown
4. Add this line: `azure-data-tables==12.4.0`
5. Click **"Save"**

### Step 4: Restart Function App

1. Go to **Overview** page
2. Click **"Restart"**
3. Wait 30-60 seconds for restart to complete

---

## Option 3: Quick Fix (Simplest)

Since the main issue is the in-memory state, I can create a simpler version that doesn't require Azure Table Storage for testing purposes.

### Create a test version that uses a simple counter approach:

Instead of tracking state per user, we can:
1. Count messages in the queue
2. Trigger merge when queue has 5+ messages for same user

This is less robust but will work for testing.

Would you like me to create this simpler version?

---

## Verification After Deployment

After deploying, run this test:

```bash
cd ~/Azure-Sequential-Processing-Project/test
python test-queue-trigger.py
```

Expected output:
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

## Current Status

- ✅ Updated code created (`__init___v2.py`)
- ✅ Requirements.txt updated
- ✅ `__init__.py` replaced with v2
- 🔄 **PENDING:** Deploy to Azure
- 🔄 **PENDING:** Re-run tests

Choose the deployment option that works best for you!

