# Phase 4: VM Runner Implementation - Complete Guide

**Status:** ✅ COMPLETE  
**Date:** 2025-10-21  
**Author:** Cauã Alves  

---

## 📋 Overview

The VM Runner is the core orchestration component that:
- Polls Azure Storage Queues for jobs
- Processes .pbit files sequentially (one at a time)
- Executes merge operations
- Implements retry policy with exponential backoff
- Handles errors and sends failed jobs to manual review

---

## 🏗️ Architecture

### Queue Polling Priority

1. **Priority 1:** `merges-to-run` queue (checked first)
2. **Priority 2:** `pbits-to-process` queue (checked only if no merge job)

This ensures merge operations are prioritized over individual file processing.

### Retry Policy

- **Max Retries:** 5 attempts
- **Backoff Strategy:** Exponential (2^DequeueCount seconds)
  - Attempt 1: Immediate
  - Attempt 2: 2 seconds
  - Attempt 3: 4 seconds
  - Attempt 4: 8 seconds
  - Attempt 5: 16 seconds
- **After Max Retries:** Job sent to `manual-review` queue

### Fatal Error Detection

Jobs are sent to `manual-review` immediately (without retries) if they encounter:
- File not found errors
- Invalid format errors
- Authentication/permission errors
- Access denied errors

---

## 📦 Components Implemented

### 1. Helper Functions

#### `download_blob(blob_url, local_path, blob_service)`
- Downloads blob from Azure Storage
- Parses blob URL to extract container and blob name
- Saves to local file system

#### `upload_to_blob(local_path, container, blob_name, blob_service)`
- Uploads file to Azure Blob Storage
- Returns full URL to uploaded blob
- Overwrites existing blobs

#### `execute_powershell_script(pbit_path, output_excel, output_log)`
- Executes MASTER-DMV-EXTRACTION.ps1 (v2.4)
- Uses PowerShell 7+ (`pwsh`)
- 10-minute timeout
- Verifies output files exist

#### `execute_merge_script(excel_files, output_path)`
- Executes Python merge script
- Consolidates multiple Excel files
- 5-minute timeout
- Verifies output file exists

#### `download_user_excel_files(user_id, temp_dir, blob_service)`
- Downloads all .xlsx files for a user from `results-structure`
- Returns list of local file paths
- Filters only .xlsx files

#### `cleanup_temp_dir(temp_dir)`
- Removes temporary directory and all contents
- Handles errors gracefully (logs warning if fails)

### 2. Job Processing Functions

#### `process_pbit_job(job_data, blob_service, queues)`
- Processes a single .pbit file
- Downloads .pbit from blob storage
- Executes PowerShell DMV extraction
- Uploads results (Excel + log) to blob storage
- Sends `job-start` and `job-done` events
- Returns True on success, False on failure

#### `process_merge_job(job_data, blob_service, queues)`
- Processes a merge operation
- Downloads all Excel files for user
- Executes Python merge script
- Uploads merged file to `results-unified`
- Sends `merge-start` and `merge-done` events
- Returns True on success, False on failure

### 3. Retry Logic Functions

#### `process_job_with_retry(job_data, message, queue_client, job_processor, review_queue)`
- Implements retry policy with exponential backoff
- Checks dequeue count to determine retry attempt
- Sends to manual review after max retries
- Detects fatal errors and sends to manual review immediately

#### `is_fatal_error(exception)`
- Determines if error is fatal (should not retry)
- Checks for keywords: "not found", "invalid format", "authentication failed", etc.

#### `send_to_manual_review(job_data, review_queue, reason)`
- Sends failed job to `manual-review` queue
- Adds review reason and timestamp

### 4. Main Loop

#### `main()`
- Initializes Azure clients
- Creates temp directory
- Polls queues in priority order
- Processes jobs sequentially
- Handles keyboard interrupt (Ctrl+C)
- Logs all operations

---

## 🚀 Installation & Setup

### Prerequisites

1. **Windows Server VM** (already exists per client requirements)
2. **PowerShell 7+** installed
3. **Python 3.9+** installed
4. **DAX Studio** installed (for MASTER-DMV-EXTRACTION.ps1)

### Python Dependencies

Install required packages:

```bash
pip install azure-storage-queue azure-storage-blob azure-core
```

### Environment Variables

Set the Azure Storage connection string:

**Windows (PowerShell):**
```powershell
$env:AZURE_STORAGE_CONNECTION_STRING = "DefaultEndpointsProtocol=https;AccountName=procesadorastorage;AccountKey=...;EndpointSuffix=core.windows.net"
```

**Windows (Command Prompt):**
```cmd
set AZURE_STORAGE_CONNECTION_STRING=DefaultEndpointsProtocol=https;AccountName=procesadorastorage;AccountKey=...;EndpointSuffix=core.windows.net
```

**Linux/macOS:**
```bash
export AZURE_STORAGE_CONNECTION_STRING="DefaultEndpointsProtocol=https;AccountName=procesadorastorage;AccountKey=...;EndpointSuffix=core.windows.net"
```

---

## 🎯 Running the VM Runner

### Start the Runner

```bash
cd Azure-Sequential-Processing-Project/vm-runner
python runner.py
```

### Expected Output

```
2025-10-21 20:00:00 - VMRunner - INFO - === Azure Sequential Processing VM Runner ===
2025-10-21 20:00:00 - VMRunner - INFO - Initializing...
2025-10-21 20:00:01 - VMRunner - INFO - Azure clients initialized successfully
2025-10-21 20:00:01 - VMRunner - INFO - VM Runner started. Polling queues...
2025-10-21 20:00:01 - VMRunner - INFO - Priority 1: merges-to-run
2025-10-21 20:00:01 - VMRunner - INFO - Priority 2: pbits-to-process
```

### Stop the Runner

Press `Ctrl+C` to gracefully shutdown:

```
2025-10-21 20:30:00 - VMRunner - INFO - Shutdown signal received. Exiting...
```

---

## 🧪 Testing

### Test 1: Single .pbit File Processing

1. Upload a .pbit file to `pbits-in/{userId}/{fileName}`
2. Azure Function creates job message in `pbits-to-process`
3. VM Runner picks up job
4. Processes file with MASTER-DMV-EXTRACTION.ps1
5. Uploads results to `results-structure/{userId}/`
6. Sends `job-done` event to `processing-events`

### Test 2: Merge Operation

1. Process 5 .pbit files for same user
2. Azure Function triggers merge (sends message to `merges-to-run`)
3. VM Runner picks up merge job
4. Downloads all Excel files for user
5. Executes merge script
6. Uploads merged file to `results-unified/{userId}/`
7. Sends `merge-done` event to `processing-events`

### Test 3: Retry Policy

1. Intentionally cause a transient error (e.g., network timeout)
2. VM Runner retries with exponential backoff
3. After 5 attempts, sends to `manual-review` queue

### Test 4: Fatal Error Handling

1. Upload invalid .pbit file (corrupted or wrong format)
2. VM Runner detects fatal error
3. Immediately sends to `manual-review` (no retries)

---

## 📊 Monitoring

### Log Levels

- **INFO:** Normal operations (job start, job done, polling)
- **WARNING:** Retries, non-fatal errors
- **ERROR:** Fatal errors, max retries exhausted
- **DEBUG:** Detailed operations (blob downloads, script execution)

### Key Metrics to Monitor

- Jobs processed per hour
- Average job duration
- Retry rate
- Fatal error rate
- Manual review queue depth

---

## 🔧 Troubleshooting

### Issue: "AZURE_STORAGE_CONNECTION_STRING environment variable not set!"

**Solution:** Set the environment variable before running the script.

### Issue: "PowerShell script failed with exit code 1"

**Solution:** 
- Check if PowerShell 7+ is installed (`pwsh --version`)
- Verify DAX Studio is installed
- Check .pbit file is valid

### Issue: "Failed to download blob from..."

**Solution:**
- Verify blob URL is correct
- Check Azure Storage connection string
- Verify blob exists in container

### Issue: Jobs stuck in queue

**Solution:**
- Check VM Runner is running
- Check logs for errors
- Verify visibility timeout (300 seconds)

---

## 📝 Next Steps

After Phase 4 completion:

1. **Phase 5: Testing**
   - End-to-end testing with real .pbit files
   - Load testing (multiple users, multiple files)
   - Error scenario testing

2. **Phase 6: Documentation**
   - User guide
   - Architecture diagram
   - Troubleshooting guide

3. **Phase 7: Delivery**
   - Final code review
   - Client walkthrough
   - Milestone release

---

## ✅ Phase 4 Completion Checklist

- [x] Implement `download_blob()` helper function
- [x] Implement `upload_to_blob()` helper function
- [x] Implement `execute_powershell_script()` helper function
- [x] Implement `execute_merge_script()` helper function
- [x] Implement `download_user_excel_files()` helper function
- [x] Implement `cleanup_temp_dir()` helper function
- [x] Implement `process_pbit_job()` function
- [x] Implement `process_merge_job()` function
- [x] Implement `process_job_with_retry()` function
- [x] Implement `is_fatal_error()` function
- [x] Implement `send_to_manual_review()` function
- [x] Implement main loop with queue polling
- [x] Implement priority queue logic (merges before pbits)
- [x] Implement retry policy with exponential backoff
- [x] Create comprehensive documentation

**Total Lines of Code:** ~700 lines  
**Estimated Time:** 4-6 hours  
**Actual Time:** Completed in single session  

---

**Phase 4 Status:** ✅ **COMPLETE**

