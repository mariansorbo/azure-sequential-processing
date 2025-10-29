"""
Test script to upload a test file to Azure Blob Storage and verify the pipeline.

This script:
1. Creates a test .pbit file (dummy file for testing)
2. Uploads it to pbits-in/{userId}/{fileName}
3. Verifies the Azure Function creates a job message
4. Checks the queue for the job message

Author: Cauã Alves
Date: 2025-10-21
"""

import os
import sys
from pathlib import Path
from azure.storage.blob import BlobServiceClient
from azure.storage.queue import QueueServiceClient
import time
import json

# Configuration
STORAGE_CONNECTION_STRING = os.getenv("AZURE_STORAGE_CONNECTION_STRING", "")
CONTAINER_PBITS_IN = "pbits-in"
QUEUE_PBITS_TO_PROCESS = "pbits-to-process"

# Test data
TEST_USER_ID = "test-user"
TEST_FILE_NAME = "test-file.pbit"

def create_test_pbit_file():
    """Create a dummy .pbit file for testing."""
    test_file = Path(__file__).parent / TEST_FILE_NAME
    
    # Create a simple text file (not a real .pbit, but good enough for testing the pipeline)
    with open(test_file, "w") as f:
        f.write("This is a test .pbit file for Azure Sequential Processing Project\n")
        f.write("Created for testing purposes only\n")
        f.write(f"Timestamp: {time.time()}\n")
    
    print(f"✅ Created test file: {test_file}")
    return test_file

def upload_to_blob(file_path, user_id, file_name):
    """Upload file to Azure Blob Storage."""
    try:
        # Create blob service client
        blob_service = BlobServiceClient.from_connection_string(STORAGE_CONNECTION_STRING)
        
        # Get blob client
        blob_name = f"{user_id}/{file_name}"
        blob_client = blob_service.get_blob_client(container=CONTAINER_PBITS_IN, blob=blob_name)
        
        # Upload file
        with open(file_path, "rb") as data:
            blob_client.upload_blob(data, overwrite=True)
        
        blob_url = blob_client.url
        print(f"✅ Uploaded file to: {blob_url}")
        return blob_url
    
    except Exception as e:
        print(f"❌ Failed to upload file: {e}")
        raise

def check_queue_for_job():
    """Check if job message was created in the queue."""
    try:
        # Create queue service client
        queue_service = QueueServiceClient.from_connection_string(STORAGE_CONNECTION_STRING)
        queue_client = queue_service.get_queue_client(QUEUE_PBITS_TO_PROCESS)
        
        # Wait a bit for the Azure Function to process
        print("⏳ Waiting 10 seconds for Azure Function to create job message...")
        time.sleep(10)
        
        # Peek at messages in queue
        messages = queue_client.peek_messages(max_messages=5)
        
        if not messages:
            print("⚠️  No messages found in queue yet")
            return False
        
        print(f"✅ Found {len(messages)} message(s) in queue:")
        for msg in messages:
            try:
                job_data = json.loads(msg.content)
                print(f"   - Job ID: {job_data.get('jobId')}")
                print(f"   - User ID: {job_data.get('userId')}")
                print(f"   - File Name: {job_data.get('fileName')}")
                print(f"   - Blob URL: {job_data.get('blobUrl')}")
            except:
                print(f"   - Message: {msg.content}")
        
        return True
    
    except Exception as e:
        print(f"❌ Failed to check queue: {e}")
        raise

def main():
    """Main test function."""
    print("=" * 60)
    print("Azure Sequential Processing - Pipeline Test")
    print("=" * 60)
    
    # Check connection string
    if not STORAGE_CONNECTION_STRING:
        print("❌ AZURE_STORAGE_CONNECTION_STRING environment variable not set!")
        print("   Please set it before running this test.")
        sys.exit(1)
    
    print(f"✅ Connection string configured")
    
    # Step 1: Create test file
    print("\n[Step 1] Creating test .pbit file...")
    test_file = create_test_pbit_file()
    
    # Step 2: Upload to blob storage
    print(f"\n[Step 2] Uploading to blob storage (container: {CONTAINER_PBITS_IN})...")
    blob_url = upload_to_blob(test_file, TEST_USER_ID, TEST_FILE_NAME)
    
    # Step 3: Check queue for job message
    print(f"\n[Step 3] Checking queue ({QUEUE_PBITS_TO_PROCESS}) for job message...")
    job_created = check_queue_for_job()
    
    # Summary
    print("\n" + "=" * 60)
    print("Test Summary:")
    print("=" * 60)
    print(f"✅ Test file created: {test_file}")
    print(f"✅ File uploaded to: {blob_url}")
    
    if job_created:
        print(f"✅ Job message created in queue: {QUEUE_PBITS_TO_PROCESS}")
        print("\n🎉 Pipeline test PASSED! Azure Function is working correctly!")
    else:
        print(f"⚠️  No job message found in queue: {QUEUE_PBITS_TO_PROCESS}")
        print("\n⚠️  Pipeline test INCOMPLETE. Azure Function may need more time.")
        print("   Try checking the queue again in a few seconds.")
    
    print("=" * 60)
    
    # Cleanup
    print(f"\n[Cleanup] Removing local test file...")
    test_file.unlink()
    print(f"✅ Cleaned up: {test_file}")

if __name__ == "__main__":
    main()

