"""
Test Single Message
===================
Sends a single job-done message with job number 5 to trigger merge immediately.
"""

import os
import json
import time
from azure.storage.queue import QueueServiceClient

# Get connection string
STORAGE_CONNECTION_STRING = os.environ.get("AZURE_STORAGE_CONNECTION_STRING")

if not STORAGE_CONNECTION_STRING:
    print("❌ AZURE_STORAGE_CONNECTION_STRING environment variable not set!")
    exit(1)

# Configuration
QUEUE_PROCESSING_EVENTS = "processing-events"
QUEUE_MERGES_TO_RUN = "merges-to-run"
TEST_USER_ID = "test-user"

print("=" * 60)
print("Single Message Test - Job #5")
print("=" * 60)
print()

# Create queue service client
queue_service = QueueServiceClient.from_connection_string(STORAGE_CONNECTION_STRING)

# Send a single message with job number 5
print(f"📤 Sending job-done event with job number 5...")
print()

event_data = {
    "type": "job-done",
    "jobId": f"pbit-test-005",  # Job number 5 - should trigger merge!
    "userId": TEST_USER_ID,
    "structureUrl": f"https://procesadorastorage.blob.core.windows.net/results-structure/{TEST_USER_ID}/structure_test_005.xlsx",
    "logUrl": f"https://procesadorastorage.blob.core.windows.net/logs/{TEST_USER_ID}/log_test_005.txt",
    "durationSec": 120,
    "timestamp": "2025-10-22T00:00:00Z"
}

print(f"Job ID: {event_data['jobId']}")
print(f"User ID: {event_data['userId']}")
print()

# Send message
queue_client = queue_service.get_queue_client(QUEUE_PROCESSING_EVENTS)
message = json.dumps(event_data)
queue_client.send_message(message)

print(f"✅ Message sent to {QUEUE_PROCESSING_EVENTS}")
print()

# Wait for processing
print(f"⏳ Waiting 20 seconds for Azure Function to process...")
time.sleep(20)
print()

# Check merges-to-run queue
print(f"🔍 Checking {QUEUE_MERGES_TO_RUN} queue...")
merge_queue_client = queue_service.get_queue_client(QUEUE_MERGES_TO_RUN)

# Get queue properties
props = merge_queue_client.get_queue_properties()
count = props.approximate_message_count

if count > 0:
    print(f"✅ Found {count} message(s) in {QUEUE_MERGES_TO_RUN} queue!")
    print()
    
    # Peek at the message
    messages = merge_queue_client.receive_messages(max_messages=1)
    for message in messages:
        merge_data = json.loads(message.content)
        print(f"Merge Message:")
        print(json.dumps(merge_data, indent=2))
        print()
        print(f"✅ TEST PASSED! Merge was triggered correctly!")
else:
    print(f"⚠️  No messages in {QUEUE_MERGES_TO_RUN} queue")
    print()
    print(f"❌ TEST FAILED! Merge was NOT triggered.")
    print()
    print(f"Possible reasons:")
    print(f"  1. Function is not running the updated code")
    print(f"  2. Function has an error (check logs)")
    print(f"  3. Job ID format not recognized")

print()
print("=" * 60)

