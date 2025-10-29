# User Guide
**Azure Sequential Processing System**  
**Version:** 1.0.0  
**Last Updated:** 2025-10-22  

---

## 📋 Table of Contents

- [Introduction](#introduction)
- [Getting Started](#getting-started)
- [Uploading Files](#uploading-files)
- [Monitoring Progress](#monitoring-progress)
- [Downloading Results](#downloading-results)
- [Understanding Results](#understanding-results)
- [Troubleshooting](#troubleshooting)
- [Best Practices](#best-practices)
- [FAQ](#faq)

---

## 👋 Introduction

Welcome to the **Azure Sequential Processing System**! This system automatically processes your Power BI Template (.pbit) files and extracts metadata into Excel files.

### What This System Does

1. **Accepts** your .pbit files via Azure Blob Storage
2. **Processes** each file sequentially (one at a time)
3. **Extracts** metadata using specialized PowerShell scripts
4. **Generates** individual Excel files with structure information
5. **Consolidates** results into merged Excel files (every 5 files)
6. **Stores** all results in Azure Blob Storage for download

### Key Benefits

- ✅ **Fully Automated** - Upload and forget
- ✅ **Sequential Processing** - No conflicts or race conditions
- ✅ **Error Handling** - Automatic retries and error tracking
- ✅ **User Isolation** - Your files are separate from other users
- ✅ **Consolidated Results** - Merged Excel files for easy analysis

---

## 🚀 Getting Started

### Prerequisites

To use this system, you need:

1. **Azure Storage Account Access**
   - Account name: `procesadorastorage`
   - Connection string or SAS token

2. **User ID**
   - Your unique user identifier (e.g., "gonzalo", "mariano")
   - All your files will be organized under this ID

3. **Tools** (choose one):
   - Azure Storage Explorer (GUI - Recommended for beginners)
   - Azure CLI (Command line)
   - Azure Portal (Web browser)

### First-Time Setup

#### Option 1: Azure Storage Explorer (Recommended)

1. Download and install [Azure Storage Explorer](https://azure.microsoft.com/en-us/features/storage-explorer/)
2. Open Azure Storage Explorer
3. Click "Connect to Azure Storage"
4. Choose "Use a connection string"
5. Paste your connection string
6. Click "Connect"

#### Option 2: Azure CLI

```bash
# Install Azure CLI
# Windows: Download from https://aka.ms/installazurecliwindows
# macOS: brew install azure-cli
# Linux: curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash

# Login to Azure
az login

# Set your connection string (save this for later use)
$env:AZURE_STORAGE_CONNECTION_STRING = "DefaultEndpointsProtocol=https;..."
```

---

## 📤 Uploading Files

### File Requirements

- **Format:** Power BI Template (.pbit)
- **Size:** Up to 100 MB per file
- **Naming:** Any valid filename (avoid special characters)
- **Location:** Must be uploaded to `pbits-in/{your-user-id}/`

### Upload Methods

#### Method 1: Azure Storage Explorer (GUI)

1. Open Azure Storage Explorer
2. Navigate to: `procesadorastorage` → `Blob Containers` → `pbits-in`
3. Create a folder with your user ID (if it doesn't exist)
4. Open your user folder
5. Click "Upload" → "Upload Files"
6. Select your .pbit file(s)
7. Click "Upload"

**Result:** Processing starts automatically within 10 seconds!

---

#### Method 2: Azure CLI (Command Line)

```bash
# Upload a single file
az storage blob upload \
  --account-name procesadorastorage \
  --container-name pbits-in \
  --name your-user-id/my-report.pbit \
  --file "C:\path\to\my-report.pbit"

# Upload multiple files
az storage blob upload-batch \
  --account-name procesadorastorage \
  --destination pbits-in/your-user-id \
  --source "C:\path\to\pbit-files"
```

---

#### Method 3: Azure Portal (Web Browser)

1. Go to [Azure Portal](https://portal.azure.com)
2. Navigate to Storage Account: `procesadorastorage`
3. Click "Containers" → `pbits-in`
4. Click "Upload"
5. Select your .pbit file
6. In "Advanced" section, set "Upload to folder": `your-user-id/`
7. Click "Upload"

---

### What Happens After Upload?

```
1. File uploaded to pbits-in/{user-id}/file.pbit
   ↓
2. Azure Function detects upload (within 10 seconds)
   ↓
3. Job message created in processing queue
   ↓
4. VM Runner picks up job (polls every 10 seconds)
   ↓
5. File downloaded and processed
   ↓
6. Results uploaded to results-structure/{user-id}/
   ↓
7. After 5 files: Merged results created in results-unified/{user-id}/
```

**Total Time:** 2-5 minutes per file (depending on file size)

---

## 📊 Monitoring Progress

### Check Processing Status

#### Method 1: Check Results Container

```bash
# List your results
az storage blob list \
  --account-name procesadorastorage \
  --container-name results-structure \
  --prefix your-user-id/ \
  --output table
```

**If you see your file:** Processing completed successfully! ✅

---

#### Method 2: Check Logs Container

```bash
# List your logs
az storage blob list \
  --account-name procesadorastorage \
  --container-name logs \
  --prefix your-user-id/ \
  --output table
```

**Log files contain:**
- Processing start time
- Processing duration
- Any warnings or errors
- PowerShell script output

---

#### Method 3: Azure Storage Explorer

1. Navigate to `results-structure` container
2. Open your user folder
3. Look for Excel files with timestamp

**File naming pattern:**
```
{original-filename}_structure_{timestamp}.xlsx
```

Example:
```
sales-report_structure_20251022-143022.xlsx
```

---

### Understanding Processing States

| State | Description | What to Do |
|-------|-------------|------------|
| **Uploaded** | File in `pbits-in` | Wait 10-30 seconds |
| **Processing** | File being processed | Wait 2-5 minutes |
| **Completed** | File in `results-structure` | Download results |
| **Error** | File in `error-handling` | Check logs, retry |
| **Manual Review** | Complex case | Contact administrator |

---

## 📥 Downloading Results

### Individual Results

Each processed file generates an Excel file in `results-structure/{user-id}/`

```bash
# Download a specific result
az storage blob download \
  --account-name procesadorastorage \
  --container-name results-structure \
  --name your-user-id/sales-report_structure_20251022-143022.xlsx \
  --file "C:\Downloads\sales-report-result.xlsx"

# Download all your results
az storage blob download-batch \
  --account-name procesadorastorage \
  --source results-structure \
  --pattern "your-user-id/*" \
  --destination "C:\Downloads\results"
```

---

### Merged Results

After every 5 files, a merged Excel file is created in `results-unified/{user-id}/`

```bash
# List merged files
az storage blob list \
  --account-name procesadorastorage \
  --container-name results-unified \
  --prefix your-user-id/ \
  --output table

# Download merged file
az storage blob download \
  --account-name procesadorastorage \
  --container-name results-unified \
  --name your-user-id/merge_20251022-150000.xlsx \
  --file "C:\Downloads\merged-results.xlsx"
```

---

## 📊 Understanding Results

### Individual Result Files

Each Excel file contains multiple sheets:

#### Sheet 1: Tables
- Table names
- Column names and data types
- Relationships
- Calculated columns

#### Sheet 2: Measures
- Measure names
- DAX formulas
- Display folders
- Format strings

#### Sheet 3: Relationships
- From/To tables
- Cardinality
- Cross-filter direction
- Active/Inactive status

#### Sheet 4: Metadata
- File name
- Processing timestamp
- File size
- Number of tables/measures

---

### Merged Result Files

Consolidated Excel file with all your processed files:

#### Sheet 1: All Tables
- Combined list of all tables from all files
- Source file column indicates origin
- Deduplicated entries

#### Sheet 2: All Measures
- Combined list of all measures
- Source file tracking
- DAX formula comparison

#### Sheet 3: Summary
- Total files processed
- Total tables found
- Total measures found
- Processing statistics

---

## 🔧 Troubleshooting

### File Not Processing

**Problem:** Uploaded file but no results after 10 minutes

**Solutions:**

1. **Check file location**
   - Must be in `pbits-in/{your-user-id}/`
   - Not in root of `pbits-in`

2. **Check file format**
   - Must be .pbit extension
   - File must be valid Power BI Template

3. **Check error container**
   ```bash
   az storage blob list \
     --account-name procesadorastorage \
     --container-name error-handling \
     --prefix your-user-id/
   ```

4. **Check logs**
   ```bash
   az storage blob download \
     --account-name procesadorastorage \
     --container-name logs \
     --name your-user-id/latest-log.txt \
     --file log.txt
   ```

---

### Results Look Wrong

**Problem:** Excel file generated but data looks incorrect

**Solutions:**

1. **Verify source file**
   - Open .pbit in Power BI Desktop
   - Check if file opens correctly
   - Verify data model exists

2. **Check log file**
   - Look for warnings or errors
   - Check PowerShell script output

3. **Re-upload file**
   - Delete from `pbits-in`
   - Upload again with different name

---

### Merge Not Created

**Problem:** Processed 5+ files but no merged result

**Known Issue:** This is a documented limitation (see KNOWN-ISSUES.md)

**Workaround:** Contact administrator to trigger manual merge

---

## ✅ Best Practices

### File Naming

```
✅ Good:
- sales-report-2024.pbit
- customer-analysis.pbit
- monthly-dashboard.pbit

❌ Avoid:
- report#1.pbit (special characters)
- my report.pbit (spaces - use hyphens instead)
- very-long-filename-that-exceeds-reasonable-length.pbit
```

---

### Batch Processing

**If uploading many files:**

1. Upload in batches of 5-10 files
2. Wait for batch to complete before uploading more
3. Monitor results container
4. Check logs for any errors

**Why?** Sequential processing means files are processed one at a time. Large batches take longer.

---

### File Organization

**Recommended structure:**

```
pbits-in/
└── your-user-id/
    ├── 2024-10/
    │   ├── sales-oct.pbit
    │   └── inventory-oct.pbit
    └── 2024-11/
        ├── sales-nov.pbit
        └── inventory-nov.pbit
```

**Benefits:**
- Easy to find files
- Clear organization by date
- Easier to track processing

---

## ❓ FAQ

### How long does processing take?

**Typical times:**
- Small file (<10 MB): 2-3 minutes
- Medium file (10-50 MB): 3-5 minutes
- Large file (50-100 MB): 5-10 minutes

---

### Can I upload multiple files at once?

**Yes!** Upload as many as you want. They will be processed sequentially (one at a time).

---

### What happens if processing fails?

The system automatically retries up to 5 times with exponential backoff:
- Attempt 1: Immediate
- Attempt 2: After 2 seconds
- Attempt 3: After 4 seconds
- Attempt 4: After 8 seconds
- Attempt 5: After 16 seconds

If all attempts fail, the file is moved to `error-handling` container.

---

### Can I delete files after upload?

**Yes**, but wait until processing completes:
1. Check `results-structure` for your result
2. Then delete from `pbits-in` if desired

**Note:** Original files are not automatically deleted.

---

### How do I know my user ID?

Your user ID is provided by the system administrator. Common formats:
- First name: "gonzalo", "mariano"
- Email prefix: "john.doe"
- Employee ID: "emp12345"

---

### Can I process the same file twice?

**Yes!** Upload with a different name or to a different subfolder.

---

### Where are my files stored?

All files are stored in Azure Blob Storage:
- **Input:** `pbits-in/{your-user-id}/`
- **Results:** `results-structure/{your-user-id}/`
- **Merged:** `results-unified/{your-user-id}/`
- **Logs:** `logs/{your-user-id}/`
- **Errors:** `error-handling/{your-user-id}/`

---

## 📞 Support

### Need Help?

1. Check [Troubleshooting Guide](TROUBLESHOOTING.md)
2. Review [Known Issues](../KNOWN-ISSUES.md)
3. Contact system administrator

### Reporting Issues

Include:
- Your user ID
- File name
- Upload timestamp
- Error message (if any)
- Screenshot (if applicable)

---

**Version 1.0.0** - 2025-10-22  
**Happy Processing!** 🚀

