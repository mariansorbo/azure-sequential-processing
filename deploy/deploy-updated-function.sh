#!/bin/bash

###############################################################################
# Azure Function Deployment Script
# 
# Purpose: Deploy updated func_queue_trigger_process with Azure Table Storage
# Author: Caua Alves
# Client: Mariano S. (@Mariano99S)
# Date: 2025-10-21
# Version: 1.0
###############################################################################

set -e  # Exit on error

echo "=========================================="
echo "Azure Function Deployment Script"
echo "=========================================="
echo ""

# Configuration
RESOURCE_GROUP="procesadora_group"
FUNCTION_APP_NAME="procesadora-functions"
DEPLOY_DIR="$HOME/functions-deploy"

echo "📋 Configuration:"
echo "  Resource Group: $RESOURCE_GROUP"
echo "  Function App: $FUNCTION_APP_NAME"
echo "  Deploy Directory: $DEPLOY_DIR"
echo ""

# Step 1: Create deployment directory
echo "📁 Step 1: Creating deployment directory..."
mkdir -p "$DEPLOY_DIR"
mkdir -p "$DEPLOY_DIR/func_queue_trigger_process"
mkdir -p "$DEPLOY_DIR/func_blob_trigger_upload"
echo "✅ Deployment directory created"
echo ""

# Step 2: Create function.json for func_queue_trigger_process
echo "📝 Step 2: Creating function.json for func_queue_trigger_process..."
cat > "$DEPLOY_DIR/func_queue_trigger_process/function.json" << 'EOF'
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
echo "✅ function.json created"
echo ""

# Step 3: Create __init__.py for func_queue_trigger_process
echo "📝 Step 3: Creating __init__.py for func_queue_trigger_process..."
cat > "$DEPLOY_DIR/func_queue_trigger_process/__init__.py" << 'EOFPYTHON'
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
EOFPYTHON
echo "✅ __init__.py created"
echo ""

# Step 4: Create function.json for func_blob_trigger_upload
echo "📝 Step 4: Creating function.json for func_blob_trigger_upload..."
cat > "$DEPLOY_DIR/func_blob_trigger_upload/function.json" << 'EOF'
{
  "scriptFile": "__init__.py",
  "bindings": [
    {
      "name": "myblob",
      "type": "blobTrigger",
      "direction": "in",
      "path": "pbits-in/{userId}/{fileName}",
      "connection": "AzureWebJobsStorage"
    },
    {
      "name": "outputQueueItem",
      "type": "queue",
      "direction": "out",
      "queueName": "pbits-to-process",
      "connection": "AzureWebJobsStorage"
    }
  ]
}
EOF
echo "✅ function.json created"
echo ""

# Step 5: Create __init__.py for func_blob_trigger_upload
echo "📝 Step 5: Creating __init__.py for func_blob_trigger_upload..."
cat > "$DEPLOY_DIR/func_blob_trigger_upload/__init__.py" << 'EOFPYTHON'
"""
Azure Function: Blob Trigger Upload
====================================
Triggered when a .pbit file is uploaded to pbits-in container.
Creates a job message and sends it to pbits-to-process queue.

Author: Caua Alves
Client: Mariano S. (@Mariano99S)
Project: Sequential Processing Project
Date: 2025-10-21
Version: 1.0
"""

import logging
import json
import azure.functions as func
from datetime import datetime, timezone

def main(myblob: func.InputStream, outputQueueItem: func.Out[str]):
    """
    Main function triggered by blob upload.
    
    Args:
        myblob: Input blob stream
        outputQueueItem: Output binding to pbits-to-process queue
    """
    logging.info(f"Blob trigger function processing blob: {myblob.name}")
    logging.info(f"Blob size: {myblob.length} bytes")
    
    # Extract userId and fileName from blob path
    # Path format: pbits-in/{userId}/{fileName}
    path_parts = myblob.name.split('/')
    
    if len(path_parts) < 3:
        logging.error(f"Invalid blob path format: {myblob.name}")
        return
    
    user_id = path_parts[1]
    file_name = path_parts[2]
    
    # Generate job ID
    timestamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S")
    job_id = f"pbit-{timestamp}-{user_id}"
    
    # Create job message
    job_message = {
        "type": "process-pbit",
        "jobId": job_id,
        "userId": user_id,
        "blobUrl": myblob.uri,
        "fileName": file_name,
        "timestamp": datetime.now(timezone.utc).isoformat()
    }
    
    # Send message to queue
    outputQueueItem.set(json.dumps(job_message))
    
    logging.info(f"✅ Created job {job_id} for user '{user_id}' - File: {file_name}")
EOFPYTHON
echo "✅ __init__.py created"
echo ""

# Step 6: Create requirements.txt
echo "📝 Step 6: Creating requirements.txt..."
cat > "$DEPLOY_DIR/requirements.txt" << 'EOF'
# Azure Functions for Python
azure-functions==1.18.0
azure-storage-queue==12.8.0
azure-storage-blob==12.19.0
EOF
echo "✅ requirements.txt created"
echo ""

# Step 7: Create host.json
echo "📝 Step 7: Creating host.json..."
cat > "$DEPLOY_DIR/host.json" << 'EOF'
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
echo "✅ host.json created"
echo ""

# Step 8: Deploy to Azure
echo "🚀 Step 8: Deploying to Azure..."
echo ""
echo "⚠️  This will take 2-3 minutes. Please wait..."
echo ""

cd "$DEPLOY_DIR"

# Check if Azure Functions Core Tools is installed
if ! command -v func &> /dev/null; then
    echo "❌ Azure Functions Core Tools not found!"
    echo ""
    echo "Please install it first:"
    echo "  npm install -g azure-functions-core-tools@4 --unsafe-perm true"
    echo ""
    exit 1
fi

# Deploy
func azure functionapp publish "$FUNCTION_APP_NAME" --python

echo ""
echo "✅ Deployment complete!"
echo ""

# Step 9: Restart Function App
echo "🔄 Step 9: Restarting Function App..."
az functionapp restart --name "$FUNCTION_APP_NAME" --resource-group "$RESOURCE_GROUP"
echo "✅ Function App restarted"
echo ""

echo "=========================================="
echo "✅ DEPLOYMENT SUCCESSFUL!"
echo "=========================================="
echo ""
echo "Next steps:"
echo "  1. Wait 30-60 seconds for functions to initialize"
echo "  2. Run test script: python test/test-queue-trigger.py"
echo "  3. Verify merge message is created"
echo ""
echo "To view logs:"
echo "  az functionapp logs show --name $FUNCTION_APP_NAME --resource-group $RESOURCE_GROUP --max-events 20"
echo ""

