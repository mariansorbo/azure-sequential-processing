"""
Deploy updated function to Azure via Kudu API.
"""

import requests
import base64
import os
import json

# Configuration
FUNCTION_APP_NAME = "procesadora-functions"
RESOURCE_GROUP = "procesadora_group"

# Get publishing credentials
print("🔑 Getting publishing credentials...")
result = os.popen(f'az functionapp deployment list-publishing-credentials --name {FUNCTION_APP_NAME} --resource-group {RESOURCE_GROUP} -o json').read()
creds = json.loads(result)

username = creds['publishingUserName']
password = creds['publishingPassword']

# Create basic auth header
auth_string = f"{username}:{password}"
auth_bytes = auth_string.encode('ascii')
base64_bytes = base64.b64encode(auth_bytes)
base64_string = base64_bytes.decode('ascii')

headers = {
    'Authorization': f'Basic {base64_string}',
    'Content-Type': 'text/plain'
}

# Kudu API URL
kudu_url = f"https://{FUNCTION_APP_NAME}.scm.azurewebsites.net"

print(f"📡 Kudu URL: {kudu_url}")

# Read the updated __init__.py file
print("📄 Reading updated __init__.py...")
with open('../functions/func_queue_trigger_process/__init__.py', 'r', encoding='utf-8') as f:
    updated_code = f.read()

# Upload via Kudu VFS API
upload_url = f"{kudu_url}/api/vfs/site/wwwroot/func_queue_trigger_process/__init__.py"

print(f"📤 Uploading to: {upload_url}")

response = requests.put(
    upload_url,
    headers=headers,
    data=updated_code.encode('utf-8')
)

if response.status_code in [200, 201, 204]:
    print("✅ Successfully uploaded __init__.py!")
else:
    print(f"❌ Upload failed: {response.status_code}")
    print(f"Response: {response.text}")
    exit(1)

# Upload requirements.txt
print("📄 Reading updated requirements.txt...")
with open('../functions/requirements.txt', 'r', encoding='utf-8') as f:
    requirements = f.read()

upload_url = f"{kudu_url}/api/vfs/site/wwwroot/requirements.txt"

print(f"📤 Uploading requirements.txt to: {upload_url}")

response = requests.put(
    upload_url,
    headers=headers,
    data=requirements.encode('utf-8')
)

if response.status_code in [200, 201, 204]:
    print("✅ Successfully uploaded requirements.txt!")
else:
    print(f"❌ Upload failed: {response.status_code}")
    print(f"Response: {response.text}")
    exit(1)

# Restart function app
print("🔄 Restarting function app...")
os.system(f'az functionapp restart --name {FUNCTION_APP_NAME} --resource-group {RESOURCE_GROUP}')

print("✅ Deployment complete!")
print("⏳ Wait 30-60 seconds for the function app to restart and install dependencies.")

