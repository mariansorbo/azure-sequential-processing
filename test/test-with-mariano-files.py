"""
Test Script: Upload Mariano's Sample Files
==========================================
This script uploads the sample .pbit files provided by Mariano to test the complete workflow.

Files to upload:
- Ejemplo 1.pbit
- Ejemplo 2.pbit

Author: Caua Alves
Date: 2025-10-23
"""

import os
import sys
from datetime import datetime
from azure.storage.blob import BlobServiceClient
from azure.storage.queue import QueueServiceClient

# Configuration
STORAGE_ACCOUNT_NAME = "procesadorastorage"
STORAGE_CONNECTION_STRING = os.environ.get("AZURE_STORAGE_CONNECTION_STRING")

# Container and queue names
PBITS_IN_CONTAINER = "pbits-in"
PBITS_TO_PROCESS_QUEUE = "pbits-to-process"

# Test user
TEST_USER_ID = "mariano-test"

# Sample files (relative to workspace root)
SAMPLE_FILES = [
    "Ejemplo 1.pbit",
    "Ejemplo 2.pbit"
]

def upload_file_to_blob(blob_service_client, file_path, user_id):
    """
    Upload a .pbit file to blob storage.
    
    Args:
        blob_service_client: Azure Blob Service Client
        file_path: Path to the .pbit file
        user_id: User ID for partitioning
    """
    # Get file name
    file_name = os.path.basename(file_path)
    
    # Create blob path: pbits-in/{userId}/{fileName}
    blob_name = f"{user_id}/{file_name}"
    
    print(f"\n📤 Uploading {file_name}...")
    print(f"   Blob path: {blob_name}")
    
    # Get blob client
    blob_client = blob_service_client.get_blob_client(
        container=PBITS_IN_CONTAINER,
        blob=blob_name
    )
    
    # Upload file
    with open(file_path, "rb") as data:
        blob_client.upload_blob(data, overwrite=True)
    
    print(f"   ✅ Uploaded successfully!")
    print(f"   URL: {blob_client.url}")
    
    return blob_name

def check_queue_messages(queue_service_client, queue_name):
    """
    Check messages in a queue.
    
    Args:
        queue_service_client: Azure Queue Service Client
        queue_name: Name of the queue
    """
    queue_client = queue_service_client.get_queue_client(queue_name)
    
    # Get queue properties
    properties = queue_client.get_queue_properties()
    message_count = properties.approximate_message_count
    
    print(f"\n📊 Queue: {queue_name}")
    print(f"   Messages: {message_count}")
    
    # Peek at messages (without removing them)
    if message_count > 0:
        messages = queue_client.peek_messages(max_messages=5)
        for i, msg in enumerate(messages, 1):
            print(f"   Message {i}: {msg.content[:100]}...")
    
    return message_count

def main():
    """Main test function."""
    print("=" * 60)
    print("Test: Upload Mariano's Sample Files")
    print("=" * 60)
    
    # Check if connection string is set
    if not STORAGE_CONNECTION_STRING:
        print("\n❌ ERROR: AZURE_STORAGE_CONNECTION_STRING environment variable not set!")
        print("\nPlease set it using:")
        print('$env:AZURE_STORAGE_CONNECTION_STRING="<connection-string>"')
        sys.exit(1)
    
    # Create clients
    print("\n🔧 Creating Azure clients...")
    blob_service_client = BlobServiceClient.from_connection_string(STORAGE_CONNECTION_STRING)
    queue_service_client = QueueServiceClient.from_connection_string(STORAGE_CONNECTION_STRING)
    print("   ✅ Clients created")
    
    # Check if files exist
    print("\n📁 Checking sample files...")
    workspace_root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    
    for file_name in SAMPLE_FILES:
        file_path = os.path.join(workspace_root, file_name)
        if os.path.exists(file_path):
            print(f"   ✅ Found: {file_name}")
        else:
            print(f"   ❌ Not found: {file_name}")
            print(f"      Expected path: {file_path}")
            sys.exit(1)
    
    # Upload files
    print("\n" + "=" * 60)
    print("Uploading Files")
    print("=" * 60)
    
    uploaded_blobs = []
    for file_name in SAMPLE_FILES:
        file_path = os.path.join(workspace_root, file_name)
        blob_name = upload_file_to_blob(blob_service_client, file_path, TEST_USER_ID)
        uploaded_blobs.append(blob_name)
    
    # Wait a moment for blob trigger to process
    print("\n⏳ Waiting 5 seconds for blob trigger to process...")
    import time
    time.sleep(5)
    
    # Check queue
    print("\n" + "=" * 60)
    print("Checking Queue Status")
    print("=" * 60)
    
    message_count = check_queue_messages(queue_service_client, PBITS_TO_PROCESS_QUEUE)
    
    # Summary
    print("\n" + "=" * 60)
    print("Test Summary")
    print("=" * 60)
    print(f"\n✅ Uploaded {len(uploaded_blobs)} files:")
    for blob_name in uploaded_blobs:
        print(f"   - {blob_name}")
    
    print(f"\n📊 Queue '{PBITS_TO_PROCESS_QUEUE}' has {message_count} messages")
    
    if message_count >= len(SAMPLE_FILES):
        print("\n✅ SUCCESS: Blob trigger is working! Job messages were created.")
    else:
        print("\n⚠️  WARNING: Expected at least {len(SAMPLE_FILES)} messages, but found {message_count}")
        print("   The blob trigger might not be working correctly.")
    
    print("\n" + "=" * 60)
    print("Next Steps")
    print("=" * 60)
    print("\n1. Check Azure Function logs:")
    print("   az functionapp log tail --resource-group procesadora_group --name procesadora-functions")
    print("\n2. Check blob container:")
    print(f"   https://portal.azure.com → procesadorastorage → {PBITS_IN_CONTAINER}")
    print("\n3. Check queue:")
    print(f"   https://portal.azure.com → procesadorastorage → {PBITS_TO_PROCESS_QUEUE}")
    print("\n4. Monitor processing-events queue for job-done events")
    print("\n5. After 5 jobs, check merges-to-run queue for merge messages")
    print("")

if __name__ == "__main__":
    main()

