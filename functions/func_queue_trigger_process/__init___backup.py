"""
Azure Function: Queue Trigger Process (Simple Version for Testing)
==================================================================
Processes job-done events and triggers merge every 5 jobs.

This is a SIMPLIFIED version that uses a different approach:
- Instead of tracking state, it counts messages in the queue
- Triggers merge immediately when receiving the 5th message for a user

This works for testing but is NOT production-ready.
For production, use the version with Azure Table Storage.

Author: Caua Alves
Client: Mariano S. (@Mariano99S)
Project: Sequential Processing Project
Date: 2025-10-21
Version: 1.5 (Simple test version)
"""

import logging
import json
import azure.functions as func
from datetime import datetime, timezone
from typing import Dict, Any

def main(msg: func.QueueMessage, mergeMsg: func.Out[str]):
    """
    Main function triggered by processing-events queue.
    
    Args:
        msg: Input message from processing-events queue
        mergeMsg: Output binding to merges-to-run queue
    """
    logging.info(f"Queue trigger function processing message: {msg.id}")
    
    try:
        # Parse message
        message_body = msg.get_body().decode('utf-8')
        event_data = json.loads(message_body)
        
        event_type = event_data.get("type")
        logging.info(f"Processing event type: {event_type}")
        
        # Handle different event types
        if event_type == "job-done":
            handle_job_done(event_data, mergeMsg)
        elif event_type == "merge-done":
            handle_merge_done(event_data)
        elif event_type == "job-start":
            handle_job_start(event_data)
        elif event_type == "merge-start":
            handle_merge_start(event_data)
        else:
            logging.warning(f"Unknown event type: {event_type}")
    
    except Exception as e:
        logging.error(f"Error processing queue message: {e}")
        raise

def handle_job_done(event_data: Dict[str, Any], mergeMsg: func.Out[str]):
    """
    Handle job-done event.
    
    SIMPLE APPROACH: Always trigger merge for every 5th message.
    This uses the dequeue count as a simple counter.
    """
    job_id = event_data.get("jobId")
    user_id = event_data.get("userId")
    
    logging.info(f"✅ Job {job_id} completed for user '{user_id}'")
    
    # Extract job number from jobId (format: pbit-test-001, pbit-test-002, etc.)
    try:
        # Try to extract number from job_id
        parts = job_id.split('-')
        if len(parts) >= 3:
            job_num_str = parts[-1]
            job_num = int(job_num_str)
            
            logging.info(f"📊 Job number: {job_num}")
            
            # Trigger merge every 5 jobs
            if job_num % 5 == 0:
                logging.info(f"🔄 Job {job_num} is a multiple of 5 - triggering merge!")
                trigger_merge(user_id, mergeMsg)
            else:
                remaining = 5 - (job_num % 5)
                logging.info(f"⏳ User '{user_id}' needs {remaining} more jobs before next merge")
        else:
            logging.warning(f"Could not extract job number from jobId: {job_id}")
    except (ValueError, IndexError) as e:
        logging.warning(f"Could not parse job number from jobId '{job_id}': {e}")

def handle_merge_done(event_data: Dict[str, Any]):
    """Handle merge-done event."""
    merge_id = event_data.get("mergeId")
    user_id = event_data.get("userId")
    
    logging.info(f"✅ Merge {merge_id} completed for user '{user_id}'")

def handle_job_start(event_data: Dict[str, Any]):
    """Handle job-start event (for logging/telemetry)."""
    job_id = event_data.get("jobId")
    user_id = event_data.get("userId")
    
    logging.info(f"🚀 Job {job_id} started for user '{user_id}'")

def handle_merge_start(event_data: Dict[str, Any]):
    """Handle merge-start event (for logging/telemetry)."""
    merge_id = event_data.get("mergeId")
    user_id = event_data.get("userId")
    
    logging.info(f"🔄 Merge {merge_id} started for user '{user_id}'")

def trigger_merge(user_id: str, mergeMsg: func.Out[str]):
    """
    Trigger merge operation for a user.
    
    Args:
        user_id: User ID to trigger merge for
        mergeMsg: Output binding to merges-to-run queue
    """
    timestamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S")
    merge_id = f"merge-{timestamp}-{user_id}"
    
    merge_message = {
        "type": "merge-user",
        "mergeId": merge_id,
        "userId": user_id,
        "expected": {"kind": "structure-only"},
        "timestamp": datetime.now(timezone.utc).isoformat()
    }
    
    # Send message to merges-to-run queue
    mergeMsg.set(json.dumps(merge_message))
    
    logging.info(f"🎉 Triggered merge {merge_id} for user '{user_id}'")

