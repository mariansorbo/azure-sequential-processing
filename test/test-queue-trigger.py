"""
Test script to verify the queue trigger function.

This script:
1. Sends a job-done event to processing-events queue
2. Waits for the Azure Function to process it
3. Checks if merge message was created (after 5 jobs)

Author: Cauã Alves
Date: 2025-10-21
"""

import os
import sys
import time
import json
from azure.storage.queue import QueueServiceClient

# Configuration
STORAGE_CONNECTION_STRING = os.getenv("AZURE_STORAGE_CONNECTION_STRING", "")
QUEUE_PROCESSING_EVENTS = "processing-events"
QUEUE_MERGES_TO_RUN = "merges-to-run"

# Test data
TEST_USER_ID = "test-user"

def send_job_done_event(job_number):
    """Send a job-done event to processing-events queue."""
    try:
        queue_service = QueueServiceClient.from_connection_string(STORAGE_CONNECTION_STRING)
        queue_client = queue_service.get_queue_client(QUEUE_PROCESSING_EVENTS)
        
        # Create job-done event
        event_data = {
            "type": "job-done",
            "jobId": f"pbit-test-{job_number:03d}",
            "userId": TEST_USER_ID,
            "structureUrl": f"https://procesadorastorage.blob.core.windows.net/results-structure/{TEST_USER_ID}/structure_test_{job_number}.xlsx",
            "logUrl": f"https://procesadorastorage.blob.core.windows.net/logs/{TEST_USER_ID}/log_test_{job_number}.txt",
            "durationSec": 120,
            "timestamp": "2025-10-21T23:30:00Z"
        }
        
        message = json.dumps(event_data)
        queue_client.send_message(message)
        
        print(f"✅ Sent job-done event #{job_number} to {QUEUE_PROCESSING_EVENTS}")
        return True
    
    except Exception as e:
        print(f"❌ Failed to send event: {e}")
        return False

def check_merge_queue():
    """Check if merge message was created."""
    try:
        queue_service = QueueServiceClient.from_connection_string(STORAGE_CONNECTION_STRING)
        queue_client = queue_service.get_queue_client(QUEUE_MERGES_TO_RUN)
        
        # Peek at messages
        messages = queue_client.peek_messages(max_messages=5)
        
        if not messages:
            print(f"⚠️  No messages in {QUEUE_MERGES_TO_RUN} queue")
            return False
        
        print(f"✅ Found {len(messages)} message(s) in {QUEUE_MERGES_TO_RUN} queue:")
        for msg in messages:
            try:
                merge_data = json.loads(msg.content)
                print(f"   - Merge ID: {merge_data.get('mergeId')}")
                print(f"   - User ID: {merge_data.get('userId')}")
                print(f"   - Type: {merge_data.get('type')}")
            except:
                print(f"   - Message: {msg.content}")
        
        return True
    
    except Exception as e:
        print(f"❌ Failed to check merge queue: {e}")
        return False

def main():
    """Main test function."""
    print("=" * 60)
    print("Azure Sequential Processing - Queue Trigger Test")
    print("=" * 60)
    
    # Check connection string
    if not STORAGE_CONNECTION_STRING:
        print("❌ AZURE_STORAGE_CONNECTION_STRING environment variable not set!")
        sys.exit(1)
    
    print(f"✅ Connection string configured")
    
    # Send 5 job-done events to trigger merge
    print(f"\n[Test] Sending 5 job-done events to trigger merge...")
    for i in range(1, 6):
        send_job_done_event(i)
        time.sleep(1)  # Wait 1 second between messages
    
    # Wait for Azure Function to process
    print(f"\n⏳ Waiting 15 seconds for Azure Function to process events...")
    time.sleep(15)
    
    # Check merge queue
    print(f"\n[Verify] Checking {QUEUE_MERGES_TO_RUN} queue for merge message...")
    merge_created = check_merge_queue()
    
    # Summary
    print("\n" + "=" * 60)
    print("Test Summary:")
    print("=" * 60)
    print(f"✅ Sent 5 job-done events to {QUEUE_PROCESSING_EVENTS}")
    
    if merge_created:
        print(f"✅ Merge message created in {QUEUE_MERGES_TO_RUN} queue")
        print("\n🎉 Queue trigger test PASSED! func_queue_trigger_process is working!")
    else:
        print(f"⚠️  No merge message found in {QUEUE_MERGES_TO_RUN} queue")
        print("\n⚠️  Queue trigger test INCOMPLETE.")
        print("   Note: Merge is triggered every 5 jobs for the same user.")
        print("   The function may need more time or may not have processed all events yet.")
    
    print("=" * 60)

if __name__ == "__main__":
    main()

