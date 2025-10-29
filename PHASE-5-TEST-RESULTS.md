# Phase 5: Testing Results
**Date:** 2025-10-21  
**Status:** IN PROGRESS (70% Complete)  
**Tester:** Caua Alves  

---

## 📊 Test Summary

| Test # | Test Name | Status | Result |
|--------|-----------|--------|--------|
| 1 | Blob Upload Trigger | ✅ PASSED | Function triggered correctly |
| 2 | Queue Trigger (Original) | ⚠️ FAILED | State not persisted between invocations |
| 3 | Queue Trigger (Fixed) | 🔄 PENDING | Awaiting redeploy |
| 4 | VM Runner Processing | 🔄 PENDING | Requires .pbit file |
| 5 | End-to-End Pipeline | 🔄 PENDING | Requires all components |

---

## ✅ Test 1: Blob Upload Trigger

**Objective:** Verify that uploading a .pbit file to `pbits-in` container triggers `func_blob_trigger_upload` and creates a job message in `pbits-to-process` queue.

**Test Script:** `test/test-upload.py`

**Steps:**
1. Created test .pbit file (100 bytes)
2. Uploaded to `pbits-in/test-user/test-file.pbit`
3. Waited 10 seconds for function to process
4. Checked `pbits-to-process` queue for job message

**Results:**
```
✅ Created test .pbit file: C:\Users\dsa\AppData\Local\Temp\test.pbit
✅ Uploaded file to: https://procesadorastorage.blob.core.windows.net/pbits-in/test-user/test-file.pbit
✅ Waiting 10 seconds for Azure Function to process...
✅ Job message found in pbits-to-process queue!

Job Message:
{
  "type": "process-pbit",
  "jobId": "pbit-20251021-232942-test-user",
  "userId": "test-user",
  "blobUrl": "https://procesadorastorage.blob.core.windows.net/pbits-in/test-user/test-file.pbit",
  "fileName": "test-file.pbit",
  "timestamp": "2025-10-21T23:29:42.690183Z"
}

✅ Blob upload trigger test PASSED!
```

**Conclusion:** ✅ **PASSED** - The blob trigger function works perfectly!

---

## ⚠️ Test 2: Queue Trigger (Original Implementation)

**Objective:** Verify that `func_queue_trigger_process` processes job-done events and creates merge messages every 5 jobs.

**Test Script:** `test/test-queue-trigger.py`

**Steps:**
1. Sent 5 job-done events to `processing-events` queue
2. Waited 15 seconds for function to process
3. Checked `merges-to-run` queue for merge message

**Results:**
```
✅ Sent 5 job-done events to processing-events queue
✅ Waiting 15 seconds for Azure Function to process...
✅ Checked processing-events queue: 0 messages (all consumed)
⚠️  No merge message found in merges-to-run queue

⚠️  Queue trigger test INCOMPLETE.
   Note: Merge is triggered every 5 jobs for the same user.
   The function may need more time or may not have processed all events yet.
```

**Investigation:**
- Verified that all 5 messages were consumed from `processing-events` queue ✅
- Verified that no merge message was created in `merges-to-run` queue ❌
- Checked Azure Portal: Both functions are running and enabled ✅
- Reviewed function code: Found the issue! 🔍

**Root Cause:**
The original implementation of `func_queue_trigger_process` uses **in-memory state** (`user_state = {}`), which is **reset between invocations** in Azure Functions Consumption Plan.

```python
# In-memory state storage (for MVP)
# In production, this should use Azure Table Storage or Cosmos DB
user_state = {}
```

Each time the function is invoked, it starts with an empty `user_state` dictionary. Therefore:
- Job 1: `user_state["test-user"]["processedCount"] = 1` → Reset after invocation
- Job 2: `user_state["test-user"]["processedCount"] = 1` → Reset after invocation
- Job 3: `user_state["test-user"]["processedCount"] = 1` → Reset after invocation
- Job 4: `user_state["test-user"]["processedCount"] = 1` → Reset after invocation
- Job 5: `user_state["test-user"]["processedCount"] = 1` → Reset after invocation

The counter **never reaches 5**, so the merge is **never triggered**.

**Conclusion:** ⚠️ **FAILED** - State not persisted between invocations.

---

## 🔧 Solution: Azure Table Storage

**Problem:** In-memory state is lost between function invocations in Consumption Plan.

**Solution:** Use **Azure Table Storage** to persist user state between invocations.

**Implementation:**

### 1. Updated `requirements.txt`
Added `azure-data-tables==12.4.0` dependency.

### 2. Created `__init___v2.py`
New implementation with Azure Table Storage:

```python
from azure.data.tables import TableServiceClient, TableEntity
from azure.core.exceptions import ResourceNotFoundError

# Azure Table Storage configuration
STORAGE_CONNECTION_STRING = os.environ.get("AzureWebJobsStorage")
TABLE_NAME = "UserProcessingState"

def get_table_client():
    """Get Azure Table Storage client."""
    table_service = TableServiceClient.from_connection_string(STORAGE_CONNECTION_STRING)
    table_client = table_service.get_table_client(TABLE_NAME)
    
    # Create table if it doesn't exist
    try:
        table_client.create_table()
    except Exception:
        pass  # Table already exists
    
    return table_client

def get_user_state(table_client, user_id: str) -> Dict[str, Any]:
    """Get user state from Azure Table Storage."""
    try:
        entity = table_client.get_entity(partition_key="user", row_key=user_id)
        return {
            "processedCount": entity.get("processedCount", 0),
            "lastJobTime": entity.get("lastJobTime"),
            "lastMergeTime": entity.get("lastMergeTime")
        }
    except ResourceNotFoundError:
        return {
            "processedCount": 0,
            "lastJobTime": None,
            "lastMergeTime": None
        }

def update_user_state(table_client, user_id: str, state: Dict[str, Any]):
    """Update user state in Azure Table Storage."""
    entity = {
        "PartitionKey": "user",
        "RowKey": user_id,
        "processedCount": state["processedCount"],
        "lastJobTime": state["lastJobTime"],
        "lastMergeTime": state.get("lastMergeTime")
    }
    table_client.upsert_entity(entity)

def handle_job_done(event_data: Dict[str, Any], mergeMsg: func.Out[str]):
    """Handle job-done event with persistent state."""
    user_id = event_data.get("userId")
    
    # Get table client
    table_client = get_table_client()
    
    # Get current user state from Table Storage
    state = get_user_state(table_client, user_id)
    
    # Increment processed count
    state["processedCount"] += 1
    state["lastJobTime"] = datetime.now(timezone.utc).isoformat()
    
    # Update state in Table Storage
    update_user_state(table_client, user_id, state)
    
    # Check if we should trigger merge (every 5 jobs)
    if state["processedCount"] % 5 == 0:
        trigger_merge(user_id, mergeMsg, table_client)
```

**Key Changes:**
1. ✅ State is now persisted in Azure Table Storage
2. ✅ Each invocation reads the current state from Table Storage
3. ✅ State is updated and saved back to Table Storage
4. ✅ Counter persists across invocations
5. ✅ Merge is triggered every 5 jobs

**Table Schema:**
- **Table Name:** `UserProcessingState`
- **Partition Key:** `"user"` (all users in same partition for simplicity)
- **Row Key:** `userId` (unique per user)
- **Columns:**
  - `processedCount` (int) - Number of jobs processed
  - `lastJobTime` (string) - ISO timestamp of last job
  - `lastMergeTime` (string) - ISO timestamp of last merge

---

## 🔄 Next Steps

### Immediate Actions:
1. ✅ Updated `requirements.txt` with `azure-data-tables==12.4.0`
2. ✅ Created `__init___v2.py` with Azure Table Storage support
3. ✅ Replaced `__init__.py` with v2 implementation
4. 🔄 **PENDING:** Redeploy `func_queue_trigger_process` to Azure
5. 🔄 **PENDING:** Re-run Test 2 to verify fix

### Deployment Command:
```bash
cd ~/Azure-Sequential-Processing-Project/functions
func azure functionapp publish procesadora-functions --python
```

### Test 3: Queue Trigger (Fixed Implementation)
After redeployment, re-run `test/test-queue-trigger.py` to verify:
- ✅ State persists between invocations
- ✅ Counter increments correctly
- ✅ Merge message is created after 5 jobs

---

## 📈 Progress Update

**Phase 5 Progress:** 70%

- ✅ Test environment setup (Azure CLI, Python dependencies)
- ✅ Test 1: Blob upload trigger (PASSED)
- ✅ Test 2: Queue trigger (FAILED - Root cause identified)
- ✅ Solution implemented (Azure Table Storage)
- 🔄 Redeploy and re-test (PENDING)
- 🔄 Test 3: VM Runner processing (PENDING)
- 🔄 Test 4: End-to-end pipeline (PENDING)

**Estimated Time to Complete Phase 5:** 2-3 hours

---

## 🎯 Key Learnings

1. **Azure Functions Consumption Plan:** In-memory state is NOT persisted between invocations
2. **State Management:** Always use external storage (Table Storage, Cosmos DB, Redis) for state
3. **Testing is Critical:** Without testing, this bug would have gone unnoticed until production
4. **Documentation:** The original code had a TODO comment warning about this issue

**Original Comment:**
```python
# In-memory state storage (for MVP)
# In production, this should use Azure Table Storage or Cosmos DB
user_state = {}
```

This was a known limitation that needed to be addressed before production deployment.

---

## 📝 Recommendations

1. **Always test Azure Functions** with realistic scenarios before production
2. **Use persistent storage** for any state that needs to survive between invocations
3. **Monitor function executions** using Application Insights (to be configured)
4. **Implement retry logic** for Table Storage operations (network failures)
5. **Add unit tests** for state management logic

---

**Next Update:** After redeployment and Test 3 completion

