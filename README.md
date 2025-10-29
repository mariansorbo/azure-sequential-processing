# Azure Sequential Processing System

> **Version:** 1.0.0
> **Status:** 75% Complete (Testing Phase)
> **Client:** Mariano S. (@Mariano99S)
> **Value:** $150 USD
> **Last Updated:** 2025-10-22

---

## 📋 Quick Links

### For Users
- **[User Guide](./docs/USER-GUIDE.md)** - How to use the system
- **[Troubleshooting Guide](./docs/TROUBLESHOOTING.md)** - Common issues and solutions

### For Developers
- **[Deployment Guide](./docs/DEPLOYMENT-GUIDE.md)** - Complete deployment instructions
- **[Azure Setup Instructions](./docs/AZURE-SETUP-INSTRUCTIONS.md)** - Azure resource setup
- **[Architecture Overview](./PROJETO-AZURE-SEQUENTIAL-CONTEXTO-COMPLETO.md)** - Detailed architecture (PT-BR)

### Project Status
- **[Project Status](./PROJECT-STATUS.md)** - Current development progress (75%)
- **[Known Issues](./KNOWN-ISSUES.md)** - Current known issues and workarounds
- **[Test Results](./PHASE-5-TEST-RESULTS.md)** - Phase 5 testing results

---

## 🎯 Overview

The **Azure Sequential Processing System** is an event-driven architecture designed to process Power BI Template (.pbit) files sequentially, extract metadata using PowerShell scripts, and consolidate results into merged Excel files.

### Key Capabilities

- ✅ **Automated Processing** - Upload .pbit files and get results automatically
- ✅ **Sequential Execution** - One job at a time, no concurrency issues
- ✅ **User Isolation** - Each user has separate directories and processing
- ✅ **Retry Logic** - Automatic retry with exponential backoff (5 attempts)
- ✅ **Error Handling** - Comprehensive error tracking and logging
- ✅ **Merge Operations** - Automatic consolidation every 5 jobs

---

## 🏗️ Architecture Overview

```
User uploads .pbit
       ↓
┌──────────────────────────────────────────────────────────┐
│  Azure Blob Storage (pbits-in/{userId}/)                 │
└──────────────────────────────────────────────────────────┘
       ↓ (Blob Trigger)
┌──────────────────────────────────────────────────────────┐
│  func_blob_trigger_upload (Azure Function)               │
│  → Creates job message in pbits-to-process queue         │
└──────────────────────────────────────────────────────────┘
       ↓
┌──────────────────────────────────────────────────────────┐
│  VM Runner (Sequential Processing)                       │
│  1. Polls pbits-to-process queue                         │
│  2. Downloads .pbit file                                 │
│  3. Executes MASTER-DMV-EXTRACTION.PS1                   │
│  4. Uploads Excel to results-structure/{userId}/         │
│  5. Sends job-done to processing-events queue            │
└──────────────────────────────────────────────────────────┘
       ↓
┌──────────────────────────────────────────────────────────┐
│  func_queue_trigger_process (Azure Function)             │
│  → Tracks user progress                                  │
│  → Triggers merge when all files processed               │
└──────────────────────────────────────────────────────────┘
       ↓
┌──────────────────────────────────────────────────────────┐
│  VM Runner (Merge Operation)                             │
│  1. Downloads all Excel files for user                   │
│  2. Executes merge_excel.py                              │
│  3. Uploads master_structure.xlsx to results-unified/    │
└──────────────────────────────────────────────────────────┘
       ↓
User downloads unified Excel file
```

---

## 📦 Components

### Azure Infrastructure

| Component | Name | Purpose |
|-----------|------|---------|
| Resource Group | `procesadora_group` | Container for all resources |
| Storage Account | `procesadorastorage` | Blob and Queue storage |
| Function App | `procesadora-functions` | Serverless functions |

### Storage Containers (5)

| Container | Purpose |
|-----------|---------|
| `pbits-in` | User-uploaded .pbit files (organized by userId) |
| `results-structure` | Individual Excel outputs from DMV extraction |
| `results-unified` | Merged master Excel files per user |
| `logs` | Execution logs for all operations |
| `error-handling` | Artifacts from failed jobs (for manual review) |

### Storage Queues (4)

| Queue | Purpose | Producer | Consumer |
|-------|---------|----------|----------|
| `pbits-to-process` | Jobs to process | func_blob_trigger_upload | VM Runner |
| `processing-events` | Success notifications | VM Runner | func_queue_trigger_process |
| `manual-review` | Failed jobs | VM Runner | Human operator |
| `merges-to-run` | Merge operations | func_queue_trigger_process | VM Runner |

### Azure Functions (2)

**1. func_blob_trigger_upload**
- **Trigger:** Blob upload to `pbits-in/{userId}/*.pbit`
- **Action:** Creates job message in `pbits-to-process` queue
- **Language:** Python 3.9

**2. func_queue_trigger_process**
- **Trigger:** Messages in `processing-events` queue
- **Action:** Tracks user state, triggers merge when ready
- **Language:** Python 3.9

### VM Runner

**Main Script:** `runner.py`
- Polls queues (priority: merges-to-run > pbits-to-process)
- Processes jobs sequentially (one at a time)
- Implements retry policy (5 attempts with exponential backoff)
- Sends events to appropriate queues

**Merge Script:** `merge_excel.py`
- Consolidates multiple Excel files into one
- Adds "Source" column to track origin
- Maintains all 5 sheets (TMSCHEMA_*)

**PowerShell Script:** `MASTER-DMV-EXTRACTION.ps1` (v2.4)
- Extracts metadata from .pbit files
- Generates Excel with 5 sheets
- Proven and tested from previous project

---

## 📁 Project Structure

```
Azure-Sequential-Processing-Project/
├── README.md                          # This file
├── docs/
│   └── DEPLOYMENT-GUIDE.md            # Step-by-step deployment
├── functions/                         # Azure Functions
│   ├── host.json
│   ├── requirements.txt
│   ├── func_blob_trigger_upload/
│   │   ├── __init__.py
│   │   └── function.json
│   └── func_queue_trigger_process/
│       ├── __init__.py
│       └── function.json
└── vm-runner/                         # VM Runner scripts
    ├── runner.py                      # Main orchestrator
    ├── merge_excel.py                 # Excel merge script
    ├── MASTER-DMV-EXTRACTION.ps1      # PowerShell DMV extraction
    └── requirements.txt
```

---

## 🚀 Getting Started

### For Deployment

See **[DEPLOYMENT-GUIDE.md](./docs/DEPLOYMENT-GUIDE.md)** for complete step-by-step instructions.

Quick summary:
1. Create Storage Account in `procesadora_group`
2. Create 5 containers and 4 queues
3. Deploy Azure Functions
4. Setup VM Runner with Python dependencies
5. Configure connection strings
6. Test with sample .pbit file

### For Development

```bash
# Install VM Runner dependencies
cd vm-runner
pip install -r requirements.txt

# Test merge script
python merge_excel.py file1.xlsx file2.xlsx -o output.xlsx

# Run VM Runner (requires Azure connection string)
export AZURE_STORAGE_CONNECTION_STRING="..."
python runner.py
```

---

## ✅ Development Progress

### Phase 1: Initial Setup ✅ COMPLETE
- [x] Project structure created
- [x] MASTER-DMV-EXTRACTION.ps1 copied from previous project
- [x] VM Runner scripts created (runner.py, merge_excel.py)
- [x] Azure Functions created (both triggers)
- [x] Requirements files created
- [x] Deployment guide created

### Phase 2: Azure Infrastructure 🔄 IN PROGRESS
- [ ] Create Storage Account
- [ ] Create 5 containers
- [ ] Create 4 queues
- [ ] Get connection string
- [ ] Share resource names with client

### Phase 3: Azure Functions Deployment
- [ ] Deploy Function App
- [ ] Configure application settings
- [ ] Deploy func_blob_trigger_upload
- [ ] Deploy func_queue_trigger_process
- [ ] Test blob trigger
- [ ] Test queue trigger

### Phase 4: VM Runner Implementation
- [ ] Complete runner.py implementation
- [ ] Implement blob download/upload
- [ ] Implement PowerShell execution
- [ ] Implement retry logic
- [ ] Test with real .pbit files

### Phase 5: Testing
- [ ] Unit tests for merge script
- [ ] Integration tests for VM Runner
- [ ] End-to-end flow testing
- [ ] Error handling tests
- [ ] Retry policy tests

### Phase 6: Documentation
- [ ] Architecture diagram
- [ ] User guide
- [ ] Troubleshooting guide
- [ ] API documentation

### Phase 7: Delivery
- [ ] Final code review
- [ ] Package all deliverables
- [ ] Send to client
- [ ] Demo/walkthrough

---

## 🔧 Key Features

✅ **Event-Driven Architecture** - Automatic processing on file upload
✅ **Sequential Processing** - One job at a time, no concurrency issues
✅ **User Isolation** - Each user has separate directories in all containers
✅ **Retry Policy** - 5 automatic retries with exponential backoff
✅ **Error Handling** - Manual review queue for failed jobs
✅ **State Management** - Tracks progress per user
✅ **Telemetry** - Complete logging of all events
✅ **Fault Tolerance** - Graceful handling of failures

---

## 📊 Timeline

| Phase | Duration | Status |
|-------|----------|--------|
| Phase 1: Setup | Day 1 | ✅ Complete |
| Phase 2: Infrastructure | Days 1-2 | 🔄 In Progress |
| Phase 3: Functions | Days 2-4 | ⏳ Pending |
| Phase 4: VM Runner | Days 4-7 | ⏳ Pending |
| Phase 5: Testing | Days 7-9 | ⏳ Pending |
| Phase 6: Documentation | Days 9-10 | ⏳ Pending |
| Phase 7: Delivery | Day 10 | ⏳ Pending |

**Target Delivery:** October 27-30, 2025

---

## 📞 Contact

**Developer:** Caua Alves
**Email:** cauaalvesbalbino@gmail.com
**Client:** Mariano S. (@Mariano99S)
**Freelancer:** https://www.freelancer.com/messages/thread/372279963

---

## 📚 Related Resources

- [Previous Project - DMV Extraction](../DMV-Extraction-Project/)
- [PowerShell Script v2.4](./vm-runner/MASTER-DMV-EXTRACTION.ps1)
- [Client Specification](./Sequential%20Processing%20Project.docx)
- [Complete Context (PT-BR)](./PROJETO-AZURE-SEQUENTIAL-CONTEXTO-COMPLETO.md)

---

*Last updated: 2025-10-21*
*Version: 1.0*
*Status: IN DEVELOPMENT 🚀*

