# Azure Infrastructure Setup Instructions

> **For:** Mariano S.  
> **Project:** Sequential Processing Project  
> **Resource Group:** procesadora_group  
> **Date:** 2025-10-21

---

## 📋 Overview

This document provides step-by-step instructions for creating the Azure infrastructure needed for the Sequential Processing Project.

**Estimated time:** 15-20 minutes

---

## 🎯 Resources to Create

### Summary

| Resource Type | Quantity | Names |
|---------------|----------|-------|
| Storage Account | 1 | `procesadorastorage` (or similar) |
| Blob Containers | 5 | pbits-in, results-structure, results-unified, logs, error-handling |
| Storage Queues | 4 | pbits-to-process, processing-events, manual-review, merges-to-run |
| Function App | 1 | `procesadora-functions` (or similar) |

---

## 📝 Step-by-Step Instructions

### Step 1: Create Storage Account

1. **Navigate to Azure Portal**
   - Go to: https://portal.azure.com
   - Sign in with your Azure account

2. **Open Resource Group**
   - Click on "Resource groups" in the left menu
   - Click on `procesadora_group`

3. **Create Storage Account**
   - Click **"+ Create"** at the top
   - Search for **"Storage account"**
   - Click **"Create"**

4. **Configure Storage Account**
   - **Subscription:** Azure subscription 1
   - **Resource group:** procesadora_group
   - **Storage account name:** `procesadorastorage` (must be globally unique, lowercase, no special characters)
     - If taken, try: `procesadorastorage2`, `procesadorastorage01`, etc.
   - **Region:** East US
   - **Performance:** Standard
   - **Redundancy:** Locally-redundant storage (LRS)

5. **Review and Create**
   - Click **"Review + create"**
   - Click **"Create"**
   - Wait for deployment to complete (1-2 minutes)
   - Click **"Go to resource"**

---

### Step 2: Create Blob Containers

1. **Navigate to Containers**
   - In the Storage Account, click **"Containers"** in the left menu (under "Data storage")

2. **Create Container 1: pbits-in**
   - Click **"+ Container"**
   - **Name:** `pbits-in`
   - **Public access level:** Private (no anonymous access)
   - Click **"Create"**

3. **Create Container 2: results-structure**
   - Click **"+ Container"**
   - **Name:** `results-structure`
   - **Public access level:** Private
   - Click **"Create"**

4. **Create Container 3: results-unified**
   - Click **"+ Container"**
   - **Name:** `results-unified`
   - **Public access level:** Private
   - Click **"Create"**

5. **Create Container 4: logs**
   - Click **"+ Container"**
   - **Name:** `logs`
   - **Public access level:** Private
   - Click **"Create"**

6. **Create Container 5: error-handling**
   - Click **"+ Container"**
   - **Name:** `error-handling`
   - **Public access level:** Private
   - Click **"Create"**

**✅ Verify:** You should now see 5 containers in the list.

---

### Step 3: Create Storage Queues

1. **Navigate to Queues**
   - In the Storage Account, click **"Queues"** in the left menu (under "Data storage")

2. **Create Queue 1: pbits-to-process**
   - Click **"+ Queue"**
   - **Name:** `pbits-to-process`
   - Click **"OK"**

3. **Create Queue 2: processing-events**
   - Click **"+ Queue"**
   - **Name:** `processing-events`
   - Click **"OK"**

4. **Create Queue 3: manual-review**
   - Click **"+ Queue"**
   - **Name:** `manual-review`
   - Click **"OK"**

5. **Create Queue 4: merges-to-run**
   - Click **"+ Queue"**
   - **Name:** `merges-to-run`
   - Click **"OK"**

**✅ Verify:** You should now see 4 queues in the list.

---

### Step 4: Get Connection String

1. **Navigate to Access Keys**
   - In the Storage Account, click **"Access keys"** in the left menu (under "Security + networking")

2. **Show Keys**
   - Click **"Show keys"** at the top

3. **Copy Connection String**
   - Under **key1**, find **"Connection string"**
   - Click the **copy icon** next to it
   - Save this connection string securely (you'll need it for configuration)

**Example format:**
```
DefaultEndpointsProtocol=https;AccountName=procesadorastorage;AccountKey=XXXXX...;EndpointSuffix=core.windows.net
```

---

### Step 5: Create Function App

1. **Navigate to Resource Group**
   - Go back to `procesadora_group`

2. **Create Function App**
   - Click **"+ Create"**
   - Search for **"Function App"**
   - Click **"Create"**

3. **Configure Function App - Basics**
   - **Subscription:** Azure subscription 1
   - **Resource group:** procesadora_group
   - **Function App name:** `procesadora-functions` (must be globally unique)
     - If taken, try: `procesadora-functions2`, `procesadora-func`, etc.
   - **Publish:** Code
   - **Runtime stack:** Python
   - **Version:** 3.9
   - **Region:** East US

4. **Configure Function App - Hosting**
   - **Storage account:** Select `procesadorastorage` (the one you just created)
   - **Operating System:** Linux
   - **Plan type:** Consumption (Serverless)

5. **Review and Create**
   - Click **"Review + create"**
   - Click **"Create"**
   - Wait for deployment to complete (2-3 minutes)

---

### Step 6: Configure Function App

1. **Navigate to Function App**
   - Click **"Go to resource"** after deployment completes

2. **Configure Application Settings**
   - Click **"Configuration"** in the left menu (under "Settings")
   - Click **"Application settings"** tab
   - Verify that **"AzureWebJobsStorage"** exists
     - It should be automatically set to the storage account connection string
     - If not, click **"+ New application setting"**:
       - **Name:** `AzureWebJobsStorage`
       - **Value:** [Paste the connection string from Step 4]
   - Click **"Save"** at the top
   - Click **"Continue"** when prompted

---

## ✅ Verification Checklist

After completing all steps, verify:

- [ ] Storage Account created: `procesadorastorage` (or your chosen name)
- [ ] 5 Containers created:
  - [ ] pbits-in
  - [ ] results-structure
  - [ ] results-unified
  - [ ] logs
  - [ ] error-handling
- [ ] 4 Queues created:
  - [ ] pbits-to-process
  - [ ] processing-events
  - [ ] manual-review
  - [ ] merges-to-run
- [ ] Connection string copied and saved
- [ ] Function App created: `procesadora-functions` (or your chosen name)
- [ ] Function App configured with AzureWebJobsStorage

---

## 📤 Share with Developer

Please share the following information:

1. **Storage Account Name:** `_______________`
2. **Function App Name:** `_______________`
3. **Connection String:** (via secure channel - not in plain text messages)

You can share the connection string by:
- Setting it directly in the Function App configuration (already done in Step 6)
- Setting it as an environment variable on the VM
- Sharing it via encrypted message or secure file

---

## 🔜 Next Steps

After infrastructure is created:

1. **Developer will:**
   - Deploy Azure Functions code
   - Configure VM Runner
   - Test the complete flow

2. **You will:**
   - Monitor the first test runs
   - Verify results in containers
   - Provide feedback

---

## 📞 Questions?

If you encounter any issues during setup:
- Take a screenshot of the error
- Note the step number where it occurred
- Contact: Caua Alves (cauaalvesbalbino@gmail.com)

---

## 📊 Cost Estimate

**Monthly costs (estimated):**
- Storage Account: ~$5-10 USD (depends on usage)
- Function App (Consumption): ~$0-5 USD (first 1M executions free)
- **Total:** ~$5-15 USD/month

**Note:** Actual costs depend on:
- Number of .pbit files processed
- Size of files
- Frequency of processing

---

*Created: 2025-10-21*  
*Version: 1.0*

