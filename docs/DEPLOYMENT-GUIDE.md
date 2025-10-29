# Azure Sequential Processing - Deployment Guide

> **Project:** Sequential Processing Project  
> **Client:** Mariano S. (@Mariano99S)  
> **Resource Group:** procesadora_group  
> **Location:** East US  
> **Date:** 2025-10-21

---

## 📋 Table of Contents

1. [Prerequisites](#prerequisites)
2. [Azure Infrastructure Setup](#azure-infrastructure-setup)
3. [Storage Account Configuration](#storage-account-configuration)
4. [Azure Functions Deployment](#azure-functions-deployment)
5. [VM Runner Setup](#vm-runner-setup)
6. [Testing](#testing)
7. [Troubleshooting](#troubleshooting)

---

## 🔧 Prerequisites

### Required Access
- ✅ Azure Portal access to `procesadora_group` resource group
- ✅ Contributor role permissions
- ✅ Subscription: Azure subscription 1

### Required Tools
- Azure Portal (web-based - no local tools needed for initial setup)
- PowerShell 7+ (for VM Runner)
- Python 3.9+ (for VM Runner and merge script)

---

## 🏗️ Azure Infrastructure Setup

### Step 1: Create Storage Account

1. Navigate to Azure Portal: https://portal.azure.com
2. Go to Resource Group: `procesadora_group`
3. Click **"+ Create"** → Search for **"Storage Account"**
4. Configure:
   - **Storage account name:** `procesadorastorage` (must be globally unique)
   - **Region:** East US
   - **Performance:** Standard
   - **Redundancy:** LRS (Locally Redundant Storage)
   - **Resource group:** procesadora_group
5. Click **"Review + Create"** → **"Create"**
6. Wait for deployment to complete

### Step 2: Create Blob Containers

1. Navigate to the Storage Account: `procesadorastorage`
2. Go to **"Containers"** in the left menu
3. Create the following 5 containers (click **"+ Container"** for each):

   | Container Name | Public Access Level |
   |----------------|---------------------|
   | `pbits-in` | Private |
   | `results-structure` | Private |
   | `results-unified` | Private |
   | `logs` | Private |
   | `error-handling` | Private |

### Step 3: Create Storage Queues

1. In the Storage Account, go to **"Queues"** in the left menu
2. Create the following 4 queues (click **"+ Queue"** for each):

   | Queue Name | Purpose |
   |------------|---------|
   | `pbits-to-process` | Jobs for VM to process |
   | `processing-events` | Success notifications from VM |
   | `manual-review` | Failed jobs requiring human intervention |
   | `merges-to-run` | Merge operations to execute |

### Step 4: Get Connection String

1. In the Storage Account, go to **"Access keys"** in the left menu
2. Click **"Show keys"**
3. Copy **"Connection string"** from key1
4. **IMPORTANT:** Share this with the client (Mariano) to configure in:
   - Azure Functions App Settings
   - VM Runner environment variables

---

## ⚙️ Azure Functions Deployment

### Option 1: Deploy via Azure Portal (Recommended for MVP)

#### Create Function App

1. In `procesadora_group`, click **"+ Create"** → Search for **"Function App"**
2. Configure:
   - **Function App name:** `procesadora-functions`
   - **Runtime stack:** Python
   - **Version:** 3.9
   - **Region:** East US
   - **Operating System:** Linux
   - **Plan type:** Consumption (Serverless)
   - **Storage account:** procesadorastorage
3. Click **"Review + Create"** → **"Create"**

#### Configure Application Settings

1. Navigate to Function App: `procesadora-functions`
2. Go to **"Configuration"** → **"Application settings"**
3. Add the following setting:
   - **Name:** `AzureWebJobsStorage`
   - **Value:** [Connection string from Step 4 above]
4. Click **"Save"**

#### Deploy Functions

1. Go to **"Functions"** in the left menu
2. Click **"+ Create"**
3. For **func_blob_trigger_upload**:
   - Template: Blob trigger
   - Name: `func_blob_trigger_upload`
   - Path: `pbits-in/{userId}/{fileName}`
4. For **func_queue_trigger_process**:
   - Template: Queue trigger
   - Name: `func_queue_trigger_process`
   - Queue name: `processing-events`

5. Upload code:
   - Copy code from `functions/func_blob_trigger_upload/__init__.py`
   - Copy code from `functions/func_queue_trigger_process/__init__.py`

### Option 2: Deploy via VS Code (Alternative)

1. Install Azure Functions extension in VS Code
2. Open `functions` folder
3. Right-click → **"Deploy to Function App"**
4. Select `procesadora-functions`

---

## 💻 VM Runner Setup

### Prerequisites on VM

The VM should already have:
- ✅ Windows Server
- ✅ PowerShell 7+
- ✅ DAX Studio installed
- ✅ Analysis Services client libraries

### Install Python Dependencies

```powershell
# Install Python 3.9+ if not already installed
# Download from: https://www.python.org/downloads/

# Navigate to vm-runner directory
cd C:\path\to\Azure-Sequential-Processing-Project\vm-runner

# Install dependencies
pip install -r requirements.txt
```

### Configure Environment Variables

Create a `.env` file or set system environment variables:

```powershell
# Set Azure Storage connection string
$env:AZURE_STORAGE_CONNECTION_STRING = "DefaultEndpointsProtocol=https;AccountName=procesadorastorage;AccountKey=...;EndpointSuffix=core.windows.net"
```

**IMPORTANT:** The client (Mariano) should configure this with the actual connection string.

### Test VM Runner

```powershell
# Test merge script
python merge_excel.py test_file1.xlsx test_file2.xlsx -o test_output.xlsx

# Run VM Runner (will start polling queues)
python runner.py
```

---

## 🧪 Testing

### Test 1: Upload a .pbit File

1. Navigate to Storage Account → Containers → `pbits-in`
2. Create a folder: `testuser`
3. Upload a test .pbit file to `pbits-in/testuser/test.pbit`
4. Check:
   - ✅ Message appears in `pbits-to-process` queue
   - ✅ Function logs show blob trigger fired

### Test 2: Manual Queue Message

1. Navigate to Storage Account → Queues → `pbits-to-process`
2. Click **"Add message"**
3. Paste test message:
```json
{
  "type": "process-pbit",
  "jobId": "pbit-20251021-001",
  "userId": "testuser",
  "blobUrl": "https://procesadorastorage.blob.core.windows.net/pbits-in/testuser/test.pbit",
  "fileName": "test.pbit",
  "timestamp": "2025-10-21T12:00:00Z"
}
```
4. Check VM Runner logs for processing

### Test 3: End-to-End Flow

1. Upload multiple .pbit files for same user
2. Verify each creates a job in queue
3. Verify VM processes each sequentially
4. Verify results appear in `results-structure` container
5. Verify merge is triggered
6. Verify unified file appears in `results-unified` container

---

## 🔍 Troubleshooting

### Issue: Function not triggering

**Solution:**
- Check Application Settings has correct `AzureWebJobsStorage`
- Verify blob path matches trigger pattern: `pbits-in/{userId}/{fileName}`
- Check Function logs in Azure Portal

### Issue: VM Runner can't connect to Azure

**Solution:**
- Verify `AZURE_STORAGE_CONNECTION_STRING` environment variable is set
- Test connection string with Azure Storage Explorer
- Check firewall rules on VM

### Issue: PowerShell script fails

**Solution:**
- Verify DAX Studio is installed
- Check Analysis Services client libraries
- Review PowerShell execution policy: `Set-ExecutionPolicy RemoteSigned`
- Check script logs in temp directory

### Issue: Merge fails

**Solution:**
- Verify all input Excel files have expected sheets
- Check pandas and openpyxl are installed
- Review merge script logs

---

## 📞 Support

For issues or questions:
- Check Azure Portal logs
- Review VM Runner logs in temp directory
- Contact: Caua Alves (cauaalvesbalbino@gmail.com)

---

## 📝 Resource Names Summary

| Resource Type | Name | Purpose |
|---------------|------|---------|
| Resource Group | `procesadora_group` | Container for all resources |
| Storage Account | `procesadorastorage` | Blob and Queue storage |
| Function App | `procesadora-functions` | Serverless functions |
| Container | `pbits-in` | Input .pbit files |
| Container | `results-structure` | Individual Excel outputs |
| Container | `results-unified` | Merged Excel files |
| Container | `logs` | Execution logs |
| Container | `error-handling` | Error artifacts |
| Queue | `pbits-to-process` | Processing jobs |
| Queue | `processing-events` | Success events |
| Queue | `manual-review` | Failed jobs |
| Queue | `merges-to-run` | Merge operations |

---

*Last updated: 2025-10-21*  
*Version: 1.0*

