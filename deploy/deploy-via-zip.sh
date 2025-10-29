#!/bin/bash

###############################################################################
# Azure Function ZIP Deployment Script
# 
# Purpose: Deploy updated function using ZIP deployment method
# Author: Caua Alves
# Date: 2025-10-21
###############################################################################

set -e

echo "=========================================="
echo "Azure Function ZIP Deployment"
echo "=========================================="
echo ""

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

Author: Caua Alves
Date: 2025-10-21
Version: 1.5 (Simple test version)
"""

import logging
import json
import azure.functions as func
from datetime import datetime, timezone
from typing import Dict, Any

def main(msg: func.QueueMessage, mergeMsg: func.Out[str]):
    """Main function triggered by processing-events queue."""
    logging.info(f"Queue trigger function processing message: {msg.id}")
    
    try:
        message_body = msg.get_body().decode('utf-8')
        event_data = json.loads(message_body)
        event_type = event_data.get("type")
        logging.info(f"Processing event type: {event_type}")
        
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
    """Handle job-done event."""
    job_id = event_data.get("jobId")
    user_id = event_data.get("userId")
    logging.info(f"✅ Job {job_id} completed for user '{user_id}'")
    
    try:
        parts = job_id.split('-')
        if len(parts) >= 3:
            job_num_str = parts[-1]
            job_num = int(job_num_str)
            logging.info(f"📊 Job number: {job_num}")
            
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
    """Handle job-start event."""
    job_id = event_data.get("jobId")
    user_id = event_data.get("userId")
    logging.info(f"🚀 Job {job_id} started for user '{user_id}'")

def handle_merge_start(event_data: Dict[str, Any]):
    """Handle merge-start event."""
    merge_id = event_data.get("mergeId")
    user_id = event_data.get("userId")
    logging.info(f"🔄 Merge {merge_id} started for user '{user_id}'")

def trigger_merge(user_id: str, mergeMsg: func.Out[str]):
    """Trigger merge operation for a user."""
    timestamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S")
    merge_id = f"merge-{timestamp}-{user_id}"
    
    merge_message = {
        "type": "merge-user",
        "mergeId": merge_id,
        "userId": user_id,
        "expected": {"kind": "structure-only"},
        "timestamp": datetime.now(timezone.utc).isoformat()
    }
    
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

Author: Caua Alves
Date: 2025-10-21
"""

import logging
import json
import azure.functions as func
from datetime import datetime, timezone

def main(myblob: func.InputStream, outputQueueItem: func.Out[str]):
    """Main function triggered by blob upload."""
    logging.info(f"Blob trigger function processing blob: {myblob.name}")
    logging.info(f"Blob size: {myblob.length} bytes")
    
    path_parts = myblob.name.split('/')
    if len(path_parts) < 3:
        logging.error(f"Invalid blob path format: {myblob.name}")
        return
    
    user_id = path_parts[1]
    file_name = path_parts[2]
    timestamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S")
    job_id = f"pbit-{timestamp}-{user_id}"
    
    job_message = {
        "type": "process-pbit",
        "jobId": job_id,
        "userId": user_id,
        "blobUrl": myblob.uri,
        "fileName": file_name,
        "timestamp": datetime.now(timezone.utc).isoformat()
    }
    
    outputQueueItem.set(json.dumps(job_message))
    logging.info(f"✅ Created job {job_id} for user '{user_id}' - File: {file_name}")
EOFPYTHON
echo "✅ __init__.py created"
echo ""

# Step 6: Create requirements.txt
echo "📝 Step 6: Creating requirements.txt..."
cat > "$DEPLOY_DIR/requirements.txt" << 'EOF'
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

# Step 8: Create ZIP file
echo "📦 Step 8: Creating ZIP file..."
cd "$DEPLOY_DIR"
zip -r functions.zip . -x "*.git*" -x "*.vscode*"
echo "✅ ZIP file created"
echo ""

# Step 9: Deploy ZIP to Azure
echo "🚀 Step 9: Deploying ZIP to Azure..."
echo ""
echo "⚠️  This will take 1-2 minutes. Please wait..."
echo ""

az functionapp deployment source config-zip \
  --resource-group "$RESOURCE_GROUP" \
  --name "$FUNCTION_APP_NAME" \
  --src "$DEPLOY_DIR/functions.zip"

echo ""
echo "✅ Deployment complete!"
echo ""

# Step 10: Restart Function App
echo "🔄 Step 10: Restarting Function App..."
az functionapp restart \
  --name "$FUNCTION_APP_NAME" \
  --resource-group "$RESOURCE_GROUP"
echo "✅ Function App restarted"
echo ""

echo "=========================================="
echo "✅ DEPLOYMENT SUCCESSFUL!"
echo "=========================================="
echo ""
echo "Next steps:"
echo "  1. Wait 30-60 seconds for functions to initialize"
echo "  2. Run test script to verify"
echo ""
echo "To view logs:"
echo "  az functionapp logs show --name $FUNCTION_APP_NAME --resource-group $RESOURCE_GROUP --max-events 20"
echo ""

