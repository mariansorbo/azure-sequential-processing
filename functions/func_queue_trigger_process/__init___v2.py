"""
Azure Function: Queue Trigger Process (v2 - With Azure Table Storage)
======================================================================
Processes job-done events and manages user state to trigger merge operations.

Trigger: Messages in processing-events queue
Output: Messages to merges-to-run queue (when appropriate)

This function:
1. Receives job-done events from the VM Runner
2. Maintains state per user using Azure Table Storage
3. Triggers merge operation every 5 completed jobs
4. Prevents duplicate merge operations

Author: Caua Alves
Client: Mariano S. (@Mariano99S)
Project: Sequential Processing Project
Date: 2025-10-21
Version: 2.0 (with Azure Table Storage)
"""

import logging
import json
import os
import azure.functions as func
from datetime import datetime, timezone
from typing import Dict, Any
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
        logging.info(f"Created table '{TABLE_NAME}'")
    except Exception:
        pass  # Table already exists
    
    return table_client

def get_user_state(table_client, user_id: str) -> Dict[str, Any]:
    """
    Get user state from Azure Table Storage.
    
    Args:
        table_client: Azure Table client
        user_id: User ID
    
    Returns:
        User state dictionary
    """
    try:
        entity = table_client.get_entity(partition_key="user", row_key=user_id)
        return {
            "processedCount": entity.get("processedCount", 0),
            "lastJobTime": entity.get("lastJobTime"),
            "lastMergeTime": entity.get("lastMergeTime")
        }
    except ResourceNotFoundError:
        # User doesn't exist yet, return default state
        return {
            "processedCount": 0,
            "lastJobTime": None,
            "lastMergeTime": None
        }

def update_user_state(table_client, user_id: str, state: Dict[str, Any]):
    """
    Update user state in Azure Table Storage.
    
    Args:
        table_client: Azure Table client
        user_id: User ID
        state: User state dictionary
    """
    entity = {
        "PartitionKey": "user",
        "RowKey": user_id,
        "processedCount": state["processedCount"],
        "lastJobTime": state["lastJobTime"],
        "lastMergeTime": state.get("lastMergeTime")
    }
    
    table_client.upsert_entity(entity)
    logging.info(f"Updated state for user '{user_id}': {state}")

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
    
    Updates user state and checks if merge should be triggered.
    """
    job_id = event_data.get("jobId")
    user_id = event_data.get("userId")
    
    logging.info(f"✅ Job {job_id} completed for user '{user_id}'")
    
    # Get table client
    table_client = get_table_client()
    
    # Get current user state
    state = get_user_state(table_client, user_id)
    
    # Increment processed count
    state["processedCount"] += 1
    state["lastJobTime"] = datetime.now(timezone.utc).isoformat()
    
    # Update state in Table Storage
    update_user_state(table_client, user_id, state)
    
    processed = state["processedCount"]
    logging.info(f"📊 User '{user_id}' has {processed} processed .pbit files")
    
    # Check if we should trigger merge (every 5 jobs)
    if processed % 5 == 0:
        logging.info(f"🔄 Triggering merge for user '{user_id}' (reached {processed} jobs)")
        trigger_merge(user_id, mergeMsg, table_client)
    else:
        logging.info(f"⏳ User '{user_id}' needs {5 - (processed % 5)} more jobs before next merge")

def handle_merge_done(event_data: Dict[str, Any]):
    """Handle merge-done event."""
    merge_id = event_data.get("mergeId")
    user_id = event_data.get("userId")
    
    logging.info(f"✅ Merge {merge_id} completed for user '{user_id}'")
    
    # Get table client
    table_client = get_table_client()
    
    # Get current user state
    state = get_user_state(table_client, user_id)
    
    # Update last merge time
    state["lastMergeTime"] = datetime.now(timezone.utc).isoformat()
    
    # Update state in Table Storage
    update_user_state(table_client, user_id, state)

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

def trigger_merge(user_id: str, mergeMsg: func.Out[str], table_client):
    """
    Trigger merge operation for a user.
    
    Args:
        user_id: User ID to trigger merge for
        mergeMsg: Output binding to merges-to-run queue
        table_client: Azure Table client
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

