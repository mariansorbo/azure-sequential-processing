#!/bin/bash
# Azure Functions Deployment Script
# This script deploys both Azure Functions to the procesadora-functions Function App
set -e

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

# Configuration
RG="procesadora_group"
FA="procesadora-functions"
SA="procesadorastorage"

echo -e "${YELLOW}🚀 Starting Azure Functions Deployment...${NC}"
echo ""

# Step 1: Get Storage Account Connection String
echo -e "${YELLOW}📝 Step 1: Getting Storage Account connection string...${NC}"
CONN=$(az storage account show-connection-string \
    --name "$SA" \
    --resource-group "$RG" \
    --query connectionString \
    -o tsv)

if [ -z "$CONN" ]; then
    echo -e "${RED}❌ Failed to get connection string${NC}"
    exit 1
fi
echo -e "${GREEN}✓ Connection string retrieved${NC}"

# Step 2: Configure Function App Settings
echo -e "${YELLOW}📝 Step 2: Configuring Function App settings...${NC}"
az functionapp config appsettings set \
    --name "$FA" \
    --resource-group "$RG" \
    --settings \
        "AzureWebJobsStorage=$CONN" \
        "CONTAINER_PBITS_IN=pbits-in" \
        "CONTAINER_RESULTS_STRUCTURE=results-structure" \
        "CONTAINER_RESULTS_UNIFIED=results-unified" \
        "CONTAINER_LOGS=logs" \
        "CONTAINER_ERROR_HANDLING=error-handling" \
        "QUEUE_PBITS_TO_PROCESS=pbits-to-process" \
        "QUEUE_PROCESSING_EVENTS=processing-events" \
        "QUEUE_MANUAL_REVIEW=manual-review" \
        "QUEUE_MERGES_TO_RUN=merges-to-run" \
    --output none

echo -e "${GREEN}✓ Function App settings configured${NC}"

# Step 3: Create deployment package
echo -e "${YELLOW}📝 Step 3: Creating deployment package...${NC}"

# Create temporary directory
TEMP_DIR=$(mktemp -d)
echo "Using temp directory: $TEMP_DIR"

# Create functions directory structure
mkdir -p "$TEMP_DIR/func_blob_trigger_upload"
mkdir -p "$TEMP_DIR/func_queue_trigger_process"

# Copy func_blob_trigger_upload
cat > "$TEMP_DIR/func_blob_trigger_upload/__init__.py" << 'EOF'
import logging
import json
import azure.functions as func
from datetime import datetime

def main(myblob: func.InputStream, msg: func.Out[str]):
    """
    Triggered when a .pbit file is uploaded to pbits-in/{userId}/{fileName}
    Creates a job message and sends it to pbits-to-process queue
    """
    logging.info(f"Blob trigger function processed blob: {myblob.name}")
    
    try:
        # Extract userId and fileName from blob path
        # Expected format: pbits-in/{userId}/{fileName}
        blob_path = myblob.name
        parts = blob_path.split('/')
        
        if len(parts) < 3:
            logging.error(f"Invalid blob path format: {blob_path}")
            return
        
        user_id = parts[1]
        file_name = parts[2]
        
        # Generate unique job ID
        timestamp = datetime.utcnow().strftime('%Y%m%d-%H%M%S')
        job_id = f"pbit-{timestamp}-{user_id}"
        
        # Create job message
        job_message = {
            "type": "process-pbit",
            "jobId": job_id,
            "userId": user_id,
            "blobUrl": myblob.uri,
            "fileName": file_name,
            "timestamp": datetime.utcnow().isoformat() + "Z"
        }
        
        # Send message to queue
        msg.set(json.dumps(job_message))
        
        logging.info(f"✅ Job created: {job_id} for user {user_id}, file {file_name}")
        logging.info(f"Message sent to pbits-to-process queue")
        
    except Exception as e:
        logging.error(f"❌ Error processing blob: {str(e)}")
        raise
EOF

cat > "$TEMP_DIR/func_blob_trigger_upload/function.json" << 'EOF'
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
      "name": "msg",
      "type": "queue",
      "direction": "out",
      "queueName": "pbits-to-process",
      "connection": "AzureWebJobsStorage"
    }
  ]
}
EOF

# Copy func_queue_trigger_process
cat > "$TEMP_DIR/func_queue_trigger_process/__init__.py" << 'EOF'
import logging
import json
import azure.functions as func
from typing import Dict, Any

# In-memory state for MVP (should be replaced with Azure Table Storage in production)
user_state = {}

def main(msg: func.QueueMessage, mergeMsg: func.Out[str]):
    """
    Triggered by messages in processing-events queue
    Tracks user processing state and triggers merges when appropriate
    """
    logging.info(f"Queue trigger function processed message: {msg.id}")
    
    try:
        # Parse message
        message_body = msg.get_body().decode('utf-8')
        event_data = json.loads(message_body)
        
        event_type = event_data.get("type")
        
        if event_type == "job-done":
            handle_job_done(event_data, mergeMsg)
        elif event_type == "job-failed":
            handle_job_failed(event_data)
        else:
            logging.warning(f"Unknown event type: {event_type}")
            
    except Exception as e:
        logging.error(f"❌ Error processing queue message: {str(e)}")
        raise

def handle_job_done(event_data: Dict[str, Any], mergeMsg: func.Out[str]):
    """Handle job completion event"""
    user_id = event_data.get("userId")
    job_id = event_data.get("jobId")
    
    logging.info(f"✅ Job completed: {job_id} for user {user_id}")
    
    # Update user state
    if user_id not in user_state:
        user_state[user_id] = {
            "processed_count": 0,
            "last_processed": None,
            "pending_files": []
        }
    
    user_state[user_id]["processed_count"] += 1
    user_state[user_id]["last_processed"] = event_data.get("timestamp")
    
    # Check if merge should be triggered (simplified logic for MVP)
    # In production, this should check if all expected files are processed
    if should_trigger_merge(user_id):
        merge_message = create_merge_message(user_id)
        mergeMsg.set(json.dumps(merge_message))
        logging.info(f"🔄 Merge triggered for user {user_id}")

def handle_job_failed(event_data: Dict[str, Any]):
    """Handle job failure event"""
    user_id = event_data.get("userId")
    job_id = event_data.get("jobId")
    error = event_data.get("error", "Unknown error")
    
    logging.error(f"❌ Job failed: {job_id} for user {user_id}")
    logging.error(f"Error: {error}")
    
    # In production, this should send to manual-review queue

def should_trigger_merge(user_id: str) -> bool:
    """
    Determine if merge should be triggered for user
    Simplified logic for MVP - triggers after every 5 files
    """
    state = user_state.get(user_id, {})
    processed_count = state.get("processed_count", 0)
    
    # Trigger merge every 5 files (configurable)
    return processed_count > 0 and processed_count % 5 == 0

def create_merge_message(user_id: str) -> Dict[str, Any]:
    """Create merge job message"""
    from datetime import datetime
    
    timestamp = datetime.utcnow().strftime('%Y%m%d-%H%M%S')
    merge_id = f"merge-{timestamp}-{user_id}"
    
    return {
        "type": "merge-user",
        "mergeId": merge_id,
        "userId": user_id,
        "expected": {
            "kind": "structure-only"
        },
        "timestamp": datetime.utcnow().isoformat() + "Z"
    }
EOF

cat > "$TEMP_DIR/func_queue_trigger_process/function.json" << 'EOF'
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
cat > "$TEMP_DIR/host.json" << 'EOF'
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

# Copy requirements.txt
cat > "$TEMP_DIR/requirements.txt" << 'EOF'
# Azure Functions for Python
azure-functions==1.18.0
azure-storage-queue==12.8.0
azure-storage-blob==12.19.0
EOF

echo -e "${GREEN}✓ Deployment package created${NC}"

# Step 4: Create ZIP file
echo -e "${YELLOW}📝 Step 4: Creating ZIP archive...${NC}"
cd "$TEMP_DIR"
zip -r functions.zip . > /dev/null 2>&1
echo -e "${GREEN}✓ ZIP archive created${NC}"

# Step 5: Deploy to Function App
echo -e "${YELLOW}📝 Step 5: Deploying to Function App...${NC}"
az functionapp deployment source config-zip \
    --resource-group "$RG" \
    --name "$FA" \
    --src functions.zip \
    --build-remote true

echo -e "${GREEN}✓ Functions deployed successfully${NC}"

# Cleanup
cd -
rm -rf "$TEMP_DIR"

# Summary
echo ""
echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${GREEN}✅ DEPLOYMENT COMPLETE!${NC}"
echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo -e "${YELLOW}📦 Deployed Functions:${NC}"
echo "  • func_blob_trigger_upload (Blob Trigger)"
echo "  • func_queue_trigger_process (Queue Trigger)"
echo ""
echo -e "${YELLOW}🔗 Function App URL:${NC}"
echo "  https://$FA.azurewebsites.net"
echo ""
echo -e "${YELLOW}📊 View logs:${NC}"
echo "  az functionapp logs tail --name $FA --resource-group $RG"
echo ""
echo -e "${GREEN}✓ Ready for testing!${NC}"
echo ""

