# Quick Start Guide - Azure Resource Creation

## 🚀 Overview

This guide will help you create all necessary Azure resources for the Sequential Processing Project in **less than 5 minutes** using Azure Cloud Shell.

---

## 📋 Prerequisites

- ✅ Azure account with Contributor access to `procesadora_group` resource group
- ✅ Internet browser (Chrome, Edge, Firefox, Safari)
- ✅ That's it! No local installations needed.

---

## 🎯 Step-by-Step Instructions

### Step 1: Open Azure Cloud Shell

1. Go to **https://shell.azure.com** in your browser
2. Sign in with your Azure account
3. When prompted, select **Bash** (not PowerShell)
4. Wait for the Cloud Shell to initialize (~30 seconds)

**Screenshot reference:** You should see a black terminal with `username@Azure:~$` prompt

---

### Step 2: Upload the Script

1. In the Cloud Shell toolbar, click the **Upload/Download files** button (📁 icon)
2. Select **Upload**
3. Navigate to: `Azure-Sequential-Processing-Project/scripts/create-azure-resources.sh`
4. Click **Open** to upload

**Alternative method (copy-paste):**
```bash
# Create the script file
cat > create-azure-resources.sh << 'EOF'
# [Paste the entire content of create-azure-resources.sh here]
EOF
```

---

### Step 3: Make the Script Executable

```bash
chmod +x create-azure-resources.sh
```

**Expected output:** No output means success ✓

---

### Step 4: Run the Script

```bash
./create-azure-resources.sh
```

**What happens:**
- The script will create all resources automatically
- You'll see colored progress messages
- Total execution time: ~2-3 minutes

**Expected output:**
```
========================================
Azure Sequential Processing - Resource Creation
========================================
ℹ Verifying resource group 'procesadora_group' exists...
✓ Resource group 'procesadora_group' found
ℹ Checking if storage account name 'procesadorastorage' is available...
✓ Storage account name 'procesadorastorage' is available
========================================
Creating Storage Account
========================================
...
✓ Setup complete!
```

---

### Step 5: Save the Connection String

At the end of the script execution, you'll see:

```
Connection String (save this securely):
DefaultEndpointsProtocol=https;AccountName=procesadorastorage;AccountKey=...
```

**IMPORTANT:** 
1. Copy this entire connection string
2. Save it in a secure location (password manager, encrypted file, etc.)
3. You'll need it for:
   - VM Runner configuration
   - Azure Functions deployment
   - Testing

---

## 📊 What Gets Created

### Storage Account
- **Name:** `procesadorastorage` (or `procesadorastorageYYYYMMDD` if name taken)
- **Type:** StorageV2 (General Purpose v2)
- **Performance:** Standard
- **Redundancy:** LRS (Locally Redundant Storage)
- **Location:** East US
- **Cost:** ~$5-10/month (depending on usage)

### Blob Containers (5)
1. **pbits-in** - Uploaded .pbit files
2. **results-structure** - Individual extraction results
3. **results-unified** - Merged Excel files
4. **logs** - Processing logs
5. **error-handling** - Failed jobs

### Storage Queues (4)
1. **pbits-to-process** - Jobs waiting to be processed
2. **processing-events** - Job completion notifications
3. **manual-review** - Failed jobs needing attention
4. **merges-to-run** - Merge operations queue

### Function App
- **Name:** `procesadora-functions`
- **Runtime:** Python 3.9
- **Plan:** Consumption (serverless) or existing App Service Plan
- **Location:** East US
- **Cost:** ~$0-5/month (pay-per-execution)

---

## ✅ Verification

After the script completes, verify resources in Azure Portal:

1. Go to **https://portal.azure.com**
2. Navigate to **Resource Groups** → **procesadora_group**
3. You should see:
   - ✓ Storage account (procesadorastorage*)
   - ✓ Function App (procesadora-functions)
   - ✓ App Service Plan (if new one was created)

4. Click on the **Storage Account** → **Containers**
   - Verify 5 containers exist

5. Click on the **Storage Account** → **Queues**
   - Verify 4 queues exist

---

## 🔧 Troubleshooting

### Issue: "Storage account name not available"

**Solution:** The script automatically tries with a timestamp suffix. If still fails:
1. Edit the script
2. Change line: `STORAGE_ACCOUNT_NAME="procesadorastorage"`
3. To: `STORAGE_ACCOUNT_NAME="procesadorastorage2025"` (or any unique suffix)
4. Run again

---

### Issue: "Resource group not found"

**Solution:** 
1. Verify you're logged into the correct Azure account
2. Run: `az account show` to see current subscription
3. Run: `az group list --output table` to see available resource groups
4. If needed, switch subscription: `az account set --subscription "SUBSCRIPTION_ID"`

---

### Issue: "Permission denied"

**Solution:**
1. Verify you have **Contributor** role on `procesadora_group`
2. Contact the subscription owner to grant access
3. Required permissions:
   - Microsoft.Storage/storageAccounts/write
   - Microsoft.Web/sites/write

---

### Issue: "Function App creation failed"

**Solution:**
1. Check if name `procesadora-functions` is already taken globally
2. Edit script and change `FUNCTION_APP_NAME` to something unique
3. Example: `FUNCTION_APP_NAME="procesadora-functions-2025"`

---

## 📝 Next Steps

After successful resource creation:

1. ✅ **Deploy Azure Functions**
   - See: `docs/DEPLOYMENT-GUIDE.md`
   - Upload function code to Function App

2. ✅ **Configure VM Runner**
   - Copy connection string to VM
   - Update `runner.py` configuration
   - Install Python dependencies

3. ✅ **Test the Pipeline**
   - Upload a test .pbit file
   - Monitor queue messages
   - Verify Excel output

---

## 🆘 Need Help?

If you encounter any issues:

1. Check the **Troubleshooting** section above
2. Review Azure Portal for error messages
3. Check Cloud Shell output for specific error details
4. Contact support with:
   - Error message
   - Screenshot of Cloud Shell output
   - Resource group name

---

## 📞 Support

- **Project Documentation:** `Azure-Sequential-Processing-Project/README.md`
- **Architecture Details:** `Azure-Sequential-Processing-Project/docs/ARCHITECTURE.md`
- **Deployment Guide:** `Azure-Sequential-Processing-Project/docs/DEPLOYMENT-GUIDE.md`

---

## ⏱️ Estimated Time

- **Total time:** 5-10 minutes
- **Script execution:** 2-3 minutes
- **Verification:** 2-3 minutes
- **Documentation:** 1-2 minutes

---

**Last Updated:** 2025-10-21  
**Version:** 1.0  
**Author:** Cauã (for Mariano S.)

