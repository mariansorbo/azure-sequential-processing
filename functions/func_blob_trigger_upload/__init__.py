"""
Azure Function: Blob Trigger Upload
====================================
Detects new .pbit file uploads to the pbits-in container and creates processing jobs.

Trigger: Blob upload to pbits-in/{userId}/*.pbit
Output: Message to pbits-to-process queue

This function:
1. Detects when a .pbit file is uploaded to pbits-in/{userId}/
2. Extracts userId from the blob path
3. Generates a unique jobId
4. Creates a JSON message in the pbits-to-process queue
5. Logs the upload event

Author: Caua Alves
Client: Mariano S. (@Mariano99S)
Project: Sequential Processing Project
Date: 2025-10-21
"""

import logging
import json
import azure.functions as func
from datetime import datetime, timezone
from pathlib import Path

def main(myblob: func.InputStream, msg: func.Out[str]):
    """
    Main function triggered by blob upload.
    
    Args:
        myblob: Input blob stream from pbits-in container
        msg: Output binding to pbits-to-process queue
    """
    logging.info(f"Blob trigger function processing blob: {myblob.name}")
    logging.info(f"Blob size: {myblob.length} bytes")
    
    try:
        # Parse blob path: pbits-in/{userId}/{fileName}
        blob_path = Path(myblob.name)
        
        # Extract components
        # blob_path.parts = ('pbits-in', 'userId', 'fileName.pbit')
        if len(blob_path.parts) < 3:
            logging.error(f"Invalid blob path structure: {myblob.name}")
            logging.error("Expected format: pbits-in/{{userId}}/{{fileName}}.pbit")
            return
        
        container_name = blob_path.parts[0]
        user_id = blob_path.parts[1]
        file_name = blob_path.parts[2]
        
        # Validate container
        if container_name != "pbits-in":
            logging.error(f"Unexpected container: {container_name}")
            return
        
        # Validate file extension
        if not file_name.lower().endswith('.pbit'):
            logging.warning(f"Non-.pbit file uploaded: {file_name}")
            # We could choose to ignore non-.pbit files
            # For now, we'll process it anyway
        
        # Generate unique jobId
        timestamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S")
        job_id = f"pbit-{timestamp}-{user_id[:8]}"
        
        # Get blob URL
        blob_url = myblob.uri
        
        # Create job message
        job_message = {
            "type": "process-pbit",
            "jobId": job_id,
            "userId": user_id,
            "blobUrl": blob_url,
            "fileName": file_name,
            "timestamp": datetime.now(timezone.utc).isoformat()
        }
        
        # Send message to queue
        msg.set(json.dumps(job_message))
        
        logging.info(f"Created job {job_id} for user '{user_id}', file '{file_name}'")
        logging.info(f"Job message sent to pbits-to-process queue")
        
    except Exception as e:
        logging.error(f"Error processing blob upload: {e}")
        raise

