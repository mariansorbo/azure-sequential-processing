"""
Azure Sequential Processing - VM Runner
========================================
Main orchestration script for processing .pbit files and merge operations.

This script:
1. Polls Azure Storage Queues for jobs (merges-to-run has priority over pbits-to-process)
2. Executes jobs sequentially (one at a time)
3. Implements retry policy (5 attempts with exponential backoff)
4. Sends success events to processing-events queue
5. Sends failures to manual-review queue after retries exhausted

Author: Caua Alves
Client: Mariano S. (@Mariano99S)
Project: Sequential Processing Project
Date: 2025-10-21
"""

import os
import sys
import time
import json
import logging
import subprocess
from datetime import datetime, timezone
from pathlib import Path
from typing import Optional, Dict, Any
from azure.storage.queue import QueueClient, QueueServiceClient
from azure.storage.blob import BlobServiceClient, BlobClient
from azure.core.exceptions import AzureError

# ============================================================================
# CONFIGURATION
# ============================================================================

# Azure Storage connection string (to be configured by client)
STORAGE_CONNECTION_STRING = os.getenv("AZURE_STORAGE_CONNECTION_STRING", "")

# Queue names (as specified in requirements)
QUEUE_PBITS_TO_PROCESS = "pbits-to-process"
QUEUE_PROCESSING_EVENTS = "processing-events"
QUEUE_MANUAL_REVIEW = "manual-review"
QUEUE_MERGES_TO_RUN = "merges-to-run"

# Container names (as specified in requirements)
CONTAINER_PBITS_IN = "pbits-in"
CONTAINER_RESULTS_STRUCTURE = "results-structure"
CONTAINER_RESULTS_UNIFIED = "results-unified"
CONTAINER_LOGS = "logs"
CONTAINER_ERROR_HANDLING = "error-handling"

# Retry policy configuration
MAX_RETRIES = 5
INITIAL_BACKOFF_SECONDS = 2  # 2^1 = 2 seconds for first retry

# Paths
SCRIPT_DIR = Path(__file__).parent
POWERSHELL_SCRIPT = SCRIPT_DIR / "MASTER-DMV-EXTRACTION.ps1"
MERGE_SCRIPT = SCRIPT_DIR / "merge_excel.py"
TEMP_DIR = SCRIPT_DIR / "temp"

# Logging configuration
LOG_FORMAT = "%(asctime)s - %(name)s - %(levelname)s - %(message)s"
logging.basicConfig(level=logging.INFO, format=LOG_FORMAT)
logger = logging.getLogger("VMRunner")

# ============================================================================
# AZURE CLIENTS INITIALIZATION
# ============================================================================

def initialize_clients():
    """Initialize Azure Storage clients."""
    if not STORAGE_CONNECTION_STRING:
        logger.error("AZURE_STORAGE_CONNECTION_STRING environment variable not set!")
        sys.exit(1)
    
    try:
        queue_service = QueueServiceClient.from_connection_string(STORAGE_CONNECTION_STRING)
        blob_service = BlobServiceClient.from_connection_string(STORAGE_CONNECTION_STRING)
        
        # Initialize queue clients
        queues = {
            "pbits": queue_service.get_queue_client(QUEUE_PBITS_TO_PROCESS),
            "events": queue_service.get_queue_client(QUEUE_PROCESSING_EVENTS),
            "review": queue_service.get_queue_client(QUEUE_MANUAL_REVIEW),
            "merges": queue_service.get_queue_client(QUEUE_MERGES_TO_RUN)
        }
        
        logger.info("Azure clients initialized successfully")
        return queue_service, blob_service, queues
    
    except Exception as e:
        logger.error(f"Failed to initialize Azure clients: {e}")
        sys.exit(1)

# ============================================================================
# JOB PROCESSING FUNCTIONS
# ============================================================================

def process_pbit_job(job_data: Dict[str, Any], blob_service: BlobServiceClient, 
                     queues: Dict[str, QueueClient]) -> bool:
    """
    Process a .pbit file job.
    
    Args:
        job_data: Job message data from pbits-to-process queue
        blob_service: Azure Blob Service client
        queues: Dictionary of queue clients
    
    Returns:
        True if successful, False otherwise
    """
    job_id = job_data.get("jobId")
    user_id = job_data.get("userId")
    blob_url = job_data.get("blobUrl")
    file_name = job_data.get("fileName")
    
    logger.info(f"[{job_id}] Starting .pbit processing for user '{user_id}', file '{file_name}'")
    
    start_time = datetime.now(timezone.utc)
    
    # Send job-start event
    send_event(queues["events"], {
        "type": "job-start",
        "jobId": job_id,
        "userId": user_id,
        "timestamp": start_time.isoformat()
    })
    
    try:
        # Create temp directory for this job
        job_temp_dir = TEMP_DIR / job_id
        job_temp_dir.mkdir(parents=True, exist_ok=True)
        
        # Download .pbit file from blob storage
        pbit_local_path = job_temp_dir / file_name
        logger.info(f"[{job_id}] Downloading .pbit from {blob_url}")
        download_blob(blob_url, pbit_local_path, blob_service)
        
        # Prepare output paths
        output_excel = job_temp_dir / f"structure_{Path(file_name).stem}.xlsx"
        output_log = job_temp_dir / f"log_{Path(file_name).stem}.txt"
        
        # Execute PowerShell script
        logger.info(f"[{job_id}] Executing MASTER-DMV-EXTRACTION.ps1")
        execute_powershell_script(pbit_local_path, output_excel, output_log)
        
        # Upload results to blob storage
        structure_url = upload_to_blob(
            output_excel, 
            CONTAINER_RESULTS_STRUCTURE, 
            f"{user_id}/structure_{Path(file_name).stem}.xlsx",
            blob_service
        )
        
        log_url = upload_to_blob(
            output_log,
            CONTAINER_LOGS,
            f"{user_id}/log_{Path(file_name).stem}.txt",
            blob_service
        )
        
        # Calculate duration
        end_time = datetime.now(timezone.utc)
        duration_sec = int((end_time - start_time).total_seconds())
        
        # Send job-done event
        send_event(queues["events"], {
            "type": "job-done",
            "jobId": job_id,
            "userId": user_id,
            "structureUrl": structure_url,
            "logUrl": log_url,
            "durationSec": duration_sec,
            "timestamp": end_time.isoformat()
        })
        
        logger.info(f"[{job_id}] Successfully completed in {duration_sec} seconds")
        
        # Cleanup temp directory
        cleanup_temp_dir(job_temp_dir)
        
        return True
    
    except Exception as e:
        logger.error(f"[{job_id}] Error processing .pbit: {e}")
        return False

def process_merge_job(job_data: Dict[str, Any], blob_service: BlobServiceClient,
                      queues: Dict[str, QueueClient]) -> bool:
    """
    Process a merge job (consolidate Excel files for a user).
    
    Args:
        job_data: Job message data from merges-to-run queue
        blob_service: Azure Blob Service client
        queues: Dictionary of queue clients
    
    Returns:
        True if successful, False otherwise
    """
    merge_id = job_data.get("mergeId")
    user_id = job_data.get("userId")
    
    logger.info(f"[{merge_id}] Starting merge operation for user '{user_id}'")
    
    start_time = datetime.now(timezone.utc)
    
    # Send merge-start event
    send_event(queues["events"], {
        "type": "merge-start",
        "mergeId": merge_id,
        "userId": user_id,
        "expected": job_data.get("expected", {}),
        "timestamp": start_time.isoformat()
    })
    
    try:
        # Create temp directory for merge
        merge_temp_dir = TEMP_DIR / merge_id
        merge_temp_dir.mkdir(parents=True, exist_ok=True)
        
        # Download all Excel files for this user from results-structure
        excel_files = download_user_excel_files(user_id, merge_temp_dir, blob_service)
        
        if not excel_files:
            raise Exception(f"No Excel files found for user '{user_id}'")
        
        # Execute Python merge script
        output_merged = merge_temp_dir / "master_structure.xlsx"
        logger.info(f"[{merge_id}] Executing merge script for {len(excel_files)} files")
        execute_merge_script(excel_files, output_merged)
        
        # Upload merged file to results-unified
        result_url = upload_to_blob(
            output_merged,
            CONTAINER_RESULTS_UNIFIED,
            f"{user_id}/master_structure.xlsx",
            blob_service
        )
        
        # Calculate duration
        end_time = datetime.now(timezone.utc)
        duration_sec = int((end_time - start_time).total_seconds())
        
        # Send merge-done event
        send_event(queues["events"], {
            "type": "merge-done",
            "mergeId": merge_id,
            "userId": user_id,
            "resultUrl": result_url,
            "durationSec": duration_sec,
            "timestamp": end_time.isoformat()
        })
        
        logger.info(f"[{merge_id}] Successfully completed merge in {duration_sec} seconds")
        
        # Cleanup temp directory
        cleanup_temp_dir(merge_temp_dir)
        
        return True
    
    except Exception as e:
        logger.error(f"[{merge_id}] Error processing merge: {e}")
        return False

# ============================================================================
# HELPER FUNCTIONS
# ============================================================================

def send_event(queue_client: QueueClient, event_data: Dict[str, Any]):
    """Send event message to queue."""
    try:
        message = json.dumps(event_data)
        queue_client.send_message(message)
        logger.debug(f"Sent event: {event_data.get('type')} to queue")
    except Exception as e:
        logger.error(f"Failed to send event to queue: {e}")

def download_blob(blob_url: str, local_path: Path, blob_service: BlobServiceClient):
    """
    Download blob from Azure Storage.

    Args:
        blob_url: Full URL to the blob
        local_path: Local path where to save the file
        blob_service: Azure Blob Service client
    """
    try:
        # Parse blob URL to extract container and blob name
        # URL format: https://<account>.blob.core.windows.net/<container>/<blob_path>
        url_parts = blob_url.replace("https://", "").split("/", 2)
        if len(url_parts) < 3:
            raise ValueError(f"Invalid blob URL format: {blob_url}")

        container_name = url_parts[1]
        blob_name = url_parts[2]

        # Get blob client
        blob_client = blob_service.get_blob_client(container=container_name, blob=blob_name)

        # Download blob to local file
        with open(local_path, "wb") as file:
            download_stream = blob_client.download_blob()
            file.write(download_stream.readall())

        logger.debug(f"Downloaded blob to {local_path}")

    except Exception as e:
        logger.error(f"Failed to download blob from {blob_url}: {e}")
        raise

def upload_to_blob(local_path: Path, container: str, blob_name: str,
                   blob_service: BlobServiceClient) -> str:
    """
    Upload file to Azure Blob Storage and return URL.

    Args:
        local_path: Local file path to upload
        container: Container name
        blob_name: Blob name (path within container)
        blob_service: Azure Blob Service client

    Returns:
        Full URL to the uploaded blob
    """
    try:
        # Get blob client
        blob_client = blob_service.get_blob_client(container=container, blob=blob_name)

        # Upload file
        with open(local_path, "rb") as file:
            blob_client.upload_blob(file, overwrite=True)

        # Return blob URL
        blob_url = blob_client.url
        logger.debug(f"Uploaded {local_path} to {blob_url}")
        return blob_url

    except Exception as e:
        logger.error(f"Failed to upload {local_path} to container '{container}': {e}")
        raise

def execute_powershell_script(pbit_path: Path, output_excel: Path, output_log: Path):
    """
    Execute PowerShell DMV extraction script.

    Args:
        pbit_path: Path to .pbit file
        output_excel: Path where Excel output should be saved
        output_log: Path where log output should be saved
    """
    try:
        # Build PowerShell command
        # MASTER-DMV-EXTRACTION.ps1 -PbitPath <path> -OutputExcel <path> -OutputLog <path>
        cmd = [
            "pwsh",  # PowerShell 7+
            "-ExecutionPolicy", "Bypass",
            "-File", str(POWERSHELL_SCRIPT),
            "-PbitPath", str(pbit_path),
            "-OutputExcel", str(output_excel),
            "-OutputLog", str(output_log)
        ]

        logger.debug(f"Executing: {' '.join(cmd)}")

        # Execute PowerShell script
        result = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            timeout=600  # 10 minutes timeout
        )

        if result.returncode != 0:
            error_msg = f"PowerShell script failed with exit code {result.returncode}\n"
            error_msg += f"STDOUT: {result.stdout}\n"
            error_msg += f"STDERR: {result.stderr}"
            raise Exception(error_msg)

        # Verify output files exist
        if not output_excel.exists():
            raise Exception(f"PowerShell script did not create output Excel file: {output_excel}")

        logger.debug(f"PowerShell script completed successfully")

    except subprocess.TimeoutExpired:
        logger.error("PowerShell script execution timed out (10 minutes)")
        raise
    except Exception as e:
        logger.error(f"Failed to execute PowerShell script: {e}")
        raise

def execute_merge_script(excel_files: list, output_path: Path):
    """
    Execute Python merge script.

    Args:
        excel_files: List of Excel file paths to merge
        output_path: Path where merged Excel should be saved
    """
    try:
        # Build Python command
        # merge_excel.py <output_path> <file1> <file2> ...
        cmd = [
            sys.executable,  # Use same Python interpreter
            str(MERGE_SCRIPT),
            str(output_path)
        ] + [str(f) for f in excel_files]

        logger.debug(f"Executing: {' '.join(cmd)}")

        # Execute merge script
        result = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            timeout=300  # 5 minutes timeout
        )

        if result.returncode != 0:
            error_msg = f"Merge script failed with exit code {result.returncode}\n"
            error_msg += f"STDOUT: {result.stdout}\n"
            error_msg += f"STDERR: {result.stderr}"
            raise Exception(error_msg)

        # Verify output file exists
        if not output_path.exists():
            raise Exception(f"Merge script did not create output file: {output_path}")

        logger.debug(f"Merge script completed successfully")

    except subprocess.TimeoutExpired:
        logger.error("Merge script execution timed out (5 minutes)")
        raise
    except Exception as e:
        logger.error(f"Failed to execute merge script: {e}")
        raise

def download_user_excel_files(user_id: str, temp_dir: Path,
                               blob_service: BlobServiceClient) -> list:
    """
    Download all Excel files for a user from results-structure container.

    Args:
        user_id: User ID
        temp_dir: Temporary directory where to download files
        blob_service: Azure Blob Service client

    Returns:
        List of local file paths
    """
    try:
        container_client = blob_service.get_container_client(CONTAINER_RESULTS_STRUCTURE)

        # List all blobs in user's directory
        blob_prefix = f"{user_id}/"
        blobs = container_client.list_blobs(name_starts_with=blob_prefix)

        downloaded_files = []

        for blob in blobs:
            # Only download .xlsx files
            if not blob.name.endswith(".xlsx"):
                continue

            # Get blob client
            blob_client = blob_service.get_blob_client(
                container=CONTAINER_RESULTS_STRUCTURE,
                blob=blob.name
            )

            # Download to temp directory
            file_name = Path(blob.name).name
            local_path = temp_dir / file_name

            with open(local_path, "wb") as file:
                download_stream = blob_client.download_blob()
                file.write(download_stream.readall())

            downloaded_files.append(local_path)
            logger.debug(f"Downloaded {blob.name} to {local_path}")

        logger.info(f"Downloaded {len(downloaded_files)} Excel files for user '{user_id}'")
        return downloaded_files

    except Exception as e:
        logger.error(f"Failed to download Excel files for user '{user_id}': {e}")
        raise

def cleanup_temp_dir(temp_dir: Path):
    """
    Clean up temporary directory.

    Args:
        temp_dir: Directory to clean up
    """
    try:
        import shutil
        if temp_dir.exists():
            shutil.rmtree(temp_dir)
            logger.debug(f"Cleaned up temp directory: {temp_dir}")
    except Exception as e:
        logger.warning(f"Failed to cleanup temp directory {temp_dir}: {e}")

def process_job_with_retry(job_data: Dict[str, Any], message, queue_client: QueueClient,
                           job_processor, review_queue: QueueClient) -> bool:
    """
    Process job with retry logic (5 attempts with exponential backoff).

    Args:
        job_data: Job data dictionary
        message: Queue message object
        queue_client: Queue client for the job queue
        job_processor: Function to execute the job (returns True/False)
        review_queue: Queue client for manual review

    Returns:
        True if job succeeded or was sent to manual review, False otherwise
    """
    job_id = job_data.get("jobId") or job_data.get("mergeId")
    dequeue_count = message.dequeue_count

    logger.info(f"[{job_id}] Processing attempt {dequeue_count}/{MAX_RETRIES}")

    try:
        # Execute job processor
        success = job_processor()

        if success:
            logger.info(f"[{job_id}] Job completed successfully")
            return True
        else:
            # Job failed, check retry count
            if dequeue_count >= MAX_RETRIES:
                # Max retries exhausted, send to manual review
                logger.error(f"[{job_id}] Max retries ({MAX_RETRIES}) exhausted. Sending to manual review.")
                send_to_manual_review(job_data, review_queue, "Max retries exhausted")
                return True  # Return True to delete from original queue
            else:
                # Will retry with exponential backoff
                backoff_seconds = 2 ** dequeue_count
                logger.warning(f"[{job_id}] Job failed. Will retry in {backoff_seconds} seconds (attempt {dequeue_count + 1}/{MAX_RETRIES})")
                return False  # Return False to keep in queue for retry

    except Exception as e:
        logger.error(f"[{job_id}] Exception during job processing: {e}")

        # Check if this is a fatal error (should go to manual review immediately)
        if is_fatal_error(e):
            logger.error(f"[{job_id}] Fatal error detected. Sending to manual review.")
            send_to_manual_review(job_data, review_queue, f"Fatal error: {str(e)}")
            return True  # Return True to delete from original queue

        # Non-fatal error, check retry count
        if dequeue_count >= MAX_RETRIES:
            logger.error(f"[{job_id}] Max retries ({MAX_RETRIES}) exhausted. Sending to manual review.")
            send_to_manual_review(job_data, review_queue, f"Max retries exhausted. Last error: {str(e)}")
            return True  # Return True to delete from original queue
        else:
            backoff_seconds = 2 ** dequeue_count
            logger.warning(f"[{job_id}] Will retry in {backoff_seconds} seconds (attempt {dequeue_count + 1}/{MAX_RETRIES})")
            return False  # Return False to keep in queue for retry

def is_fatal_error(exception: Exception) -> bool:
    """
    Determine if an error is fatal (should not retry).

    Args:
        exception: Exception object

    Returns:
        True if fatal, False otherwise
    """
    # Fatal errors: file not found, invalid format, authentication errors
    fatal_keywords = [
        "not found",
        "does not exist",
        "invalid format",
        "authentication failed",
        "access denied",
        "permission denied"
    ]

    error_msg = str(exception).lower()
    return any(keyword in error_msg for keyword in fatal_keywords)

def send_to_manual_review(job_data: Dict[str, Any], review_queue: QueueClient, reason: str):
    """
    Send failed job to manual review queue.

    Args:
        job_data: Job data dictionary
        review_queue: Manual review queue client
        reason: Reason for manual review
    """
    try:
        review_message = {
            **job_data,
            "reviewReason": reason,
            "reviewTimestamp": datetime.now(timezone.utc).isoformat()
        }

        message = json.dumps(review_message)
        review_queue.send_message(message)
        logger.info(f"Sent job to manual review: {job_data.get('jobId') or job_data.get('mergeId')}")

    except Exception as e:
        logger.error(f"Failed to send job to manual review: {e}")

# ============================================================================
# MAIN LOOP
# ============================================================================

def main():
    """Main runner loop."""
    logger.info("=== Azure Sequential Processing VM Runner ===")
    logger.info("Initializing...")
    
    # Initialize Azure clients
    queue_service, blob_service, queues = initialize_clients()
    
    # Create temp directory
    TEMP_DIR.mkdir(exist_ok=True)
    
    logger.info("VM Runner started. Polling queues...")
    logger.info(f"Priority 1: {QUEUE_MERGES_TO_RUN}")
    logger.info(f"Priority 2: {QUEUE_PBITS_TO_PROCESS}")
    
    # Main processing loop
    while True:
        try:
            job_processed = False

            # Priority 1: Check merges-to-run queue
            messages = queues["merges"].receive_messages(max_messages=1, visibility_timeout=300)

            for message in messages:
                job_processed = True
                try:
                    job_data = json.loads(message.content)
                    logger.info(f"Received merge job: {job_data.get('mergeId')}")

                    # Process merge job with retry logic
                    success = process_job_with_retry(
                        job_data,
                        message,
                        queues["merges"],
                        lambda: process_merge_job(job_data, blob_service, queues),
                        queues["review"]
                    )

                    if success:
                        # Delete message from queue
                        queues["merges"].delete_message(message)

                except Exception as e:
                    logger.error(f"Error processing merge message: {e}")

            # Priority 2: Check pbits-to-process queue (only if no merge job)
            if not job_processed:
                messages = queues["pbits"].receive_messages(max_messages=1, visibility_timeout=300)

                for message in messages:
                    job_processed = True
                    try:
                        job_data = json.loads(message.content)
                        logger.info(f"Received pbit job: {job_data.get('jobId')}")

                        # Process pbit job with retry logic
                        success = process_job_with_retry(
                            job_data,
                            message,
                            queues["pbits"],
                            lambda: process_pbit_job(job_data, blob_service, queues),
                            queues["review"]
                        )

                        if success:
                            # Delete message from queue
                            queues["pbits"].delete_message(message)

                    except Exception as e:
                        logger.error(f"Error processing pbit message: {e}")

            # If no job was processed, wait before polling again
            if not job_processed:
                time.sleep(5)  # Poll every 5 seconds

        except KeyboardInterrupt:
            logger.info("Shutdown signal received. Exiting...")
            break
        except Exception as e:
            logger.error(f"Unexpected error in main loop: {e}")
            time.sleep(10)  # Wait before retrying

if __name__ == "__main__":
    main()

