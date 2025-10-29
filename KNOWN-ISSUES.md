# Known Issues
**Last Updated:** 2025-10-22  
**Project:** Azure Sequential Processing  

---

## 🔴 Issue #1: Queue Trigger State Persistence

**Status:** OPEN  
**Priority:** MEDIUM  
**Discovered:** 2025-10-22  
**Phase:** Phase 5 - Testing  

### Description

The `func_queue_trigger_process` function does not correctly track the number of processed jobs per user, preventing the merge operation from being triggered after 5 jobs.

### Root Cause

Azure Functions Consumption Plan creates new instances for each function invocation. Global variables (like `user_state = {}`) are reset for each new instance, causing the processed job counter to never accumulate to 5.

### Impact

- ❌ Merge operations are not triggered automatically after 5 jobs
- ✅ Individual job processing works correctly
- ✅ Blob upload trigger works correctly
- ⚠️ Workaround: Manual merge trigger can be implemented

### Reproduction Steps

1. Send 5 job-done events to `processing-events` queue
2. Wait for function to process all events
3. Check `merges-to-run` queue
4. Expected: 1 merge message
5. Actual: 0 merge messages

### Solutions Implemented

#### Solution 1: Azure Table Storage (Production-Ready)
**File:** `functions/func_queue_trigger_process/__init___v2.py`

**Approach:**
- Uses Azure Table Storage to persist user state
- State survives across all function invocations
- Supports multiple users concurrently

**Requirements:**
- Add `azure-data-tables==12.4.0` to requirements.txt
- Create `UserProcessingState` table in Azure Table Storage

**Status:** Code created, deployment pending verification

#### Solution 2: Job Number Parsing (Test Version)
**File:** `functions/func_queue_trigger_process/__init___simple.py`

**Approach:**
- Parses job number from jobId (e.g., `pbit-test-005`)
- Triggers merge when job number is multiple of 5
- No external dependencies required

**Limitations:**
- Only works with specific jobId format
- Not suitable for production use
- Requires sequential job numbering

**Status:** Code created, deployment pending verification

### Deployment Status

**Attempted Actions:**
1. ✅ Created ZIP deployment package
2. ✅ Uploaded via `az functionapp deployment source config-zip`
3. ✅ Removed `WEBSITE_RUN_FROM_PACKAGE` setting
4. ✅ Restarted Function App
5. ❌ Verification failed - merge still not triggered

**Possible Causes:**
- Azure cache may still be using old code
- Updated code may have runtime error
- JobId format may not match expected pattern

### Recommended Actions

**Short-term:**
1. Verify code is actually updated in Azure Portal
2. Check Function App logs for runtime errors
3. Test with different jobId formats
4. Consider manual code upload via Portal

**Long-term:**
1. Deploy Solution 1 (Azure Table Storage) for production
2. Add comprehensive logging to debug execution
3. Create integration tests with actual Azure environment
4. Consider upgrading to Premium plan for persistent instances

### Workarounds

**Option A: Manual Merge Trigger**
- Remove automatic merge-every-5-jobs logic
- Implement manual merge endpoint
- User triggers merge when needed

**Option B: Simplified Logic**
- Trigger merge for every job (no batching)
- Process merge operations more frequently
- Simpler to implement and test

**Option C: External Scheduler**
- Use Azure Logic Apps or Durable Functions
- Schedule periodic merge checks
- More robust state management

### Related Files

- `functions/func_queue_trigger_process/__init__.py` - Original buggy version
- `functions/func_queue_trigger_process/__init___v2.py` - Table Storage solution
- `functions/func_queue_trigger_process/__init___simple.py` - Simple test solution
- `test/test-queue-trigger.py` - Test script
- `test/test-single-message.py` - Single message test
- `PHASE-5-TEST-RESULTS.md` - Detailed test results
- `PHASE-5-FINAL-STATUS.md` - Final status report

### References

- [Azure Functions Consumption Plan Limits](https://docs.microsoft.com/en-us/azure/azure-functions/functions-scale#consumption-plan)
- [Azure Table Storage Documentation](https://docs.microsoft.com/en-us/azure/storage/tables/)
- [Azure Functions Best Practices](https://docs.microsoft.com/en-us/azure/azure-functions/functions-best-practices)

---

## 📝 Issue Template

```markdown
## 🔴 Issue #X: [Title]

**Status:** OPEN | IN PROGRESS | RESOLVED | CLOSED  
**Priority:** LOW | MEDIUM | HIGH | CRITICAL  
**Discovered:** YYYY-MM-DD  
**Phase:** Phase X - [Name]  

### Description
[Brief description of the issue]

### Root Cause
[Technical explanation of why this happens]

### Impact
[What functionality is affected]

### Reproduction Steps
1. [Step 1]
2. [Step 2]
3. [Expected vs Actual]

### Solutions Implemented
[Solutions that have been created]

### Recommended Actions
[What should be done to resolve this]

### Workarounds
[Temporary solutions]

### Related Files
[List of relevant files]

### References
[Links to documentation]
```

---

**Note:** This document tracks known issues and their solutions. Update this file when new issues are discovered or existing issues are resolved.

