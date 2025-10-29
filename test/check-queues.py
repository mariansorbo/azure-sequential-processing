"""
Check Queue Status
==================
Checks the status of all queues in the system.
"""

import os
from azure.storage.queue import QueueServiceClient

# Get connection string
STORAGE_CONNECTION_STRING = os.environ.get("AZURE_STORAGE_CONNECTION_STRING")

if not STORAGE_CONNECTION_STRING:
    print("❌ AZURE_STORAGE_CONNECTION_STRING environment variable not set!")
    exit(1)

# Queue names
QUEUES = [
    "pbits-to-process",
    "processing-events",
    "merges-to-run",
    "manual-review"
]

print("=" * 60)
print("Queue Status Check")
print("=" * 60)
print()

# Create queue service client
queue_service = QueueServiceClient.from_connection_string(STORAGE_CONNECTION_STRING)

# Check each queue
for queue_name in QUEUES:
    try:
        queue_client = queue_service.get_queue_client(queue_name)
        props = queue_client.get_queue_properties()
        count = props.approximate_message_count
        
        if count > 0:
            print(f"📬 {queue_name}: {count} messages")
        else:
            print(f"📭 {queue_name}: 0 messages (empty)")
    except Exception as e:
        print(f"❌ {queue_name}: Error - {e}")

print()
print("=" * 60)

