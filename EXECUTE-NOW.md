# 🚀 EXECUTE NOW - Azure Resource Creation

## ⚡ Quick Action Required

You need to execute the deployment script in Azure Cloud Shell to create all Azure resources.

---

## 📋 What You Need to Do (5 minutes)

### Option 1: Copy-Paste Method (RECOMMENDED - Fastest)

1. **Azure Cloud Shell is already open** in your browser at: https://shell.azure.com
   - If not, click here: [Open Azure Cloud Shell](https://shell.azure.com)
   - Select **Bash** when prompted

2. **Copy the entire script below** and paste it into Cloud Shell:

```bash
#!/bin/bash
# Azure Sequential Processing - Quick Deploy Script
# This creates all resources in one command

set -e

# Configuration
RG="procesadora_group"
LOC="eastus"
SA="procesadorastorage"
FA="procesadora-functions"

# Colors
G='\033[0;32m'; Y='\033[1;33m'; NC='\033[0m'

echo -e "${Y}🚀 Starting Azure resource creation...${NC}"

# Check storage account name availability
echo -e "${Y}Checking storage account name...${NC}"
if ! az storage account check-name --name "$SA" --query "nameAvailable" -o tsv | grep -q "true"; then
    SA="procesadorastorage$(date +%Y%m%d)"
    echo -e "${Y}Using name: $SA${NC}"
fi

# Create Storage Account
echo -e "${Y}Creating Storage Account...${NC}"
az storage account create \
    --name "$SA" \
    --resource-group "$RG" \
    --location "$LOC" \
    --sku Standard_LRS \
    --kind StorageV2 \
    --allow-blob-public-access false \
    --tags "Project=Sequential-Processing" "ManagedBy=Caua"

echo -e "${G}✓ Storage Account created${NC}"

# Get connection string
CONN=$(az storage account show-connection-string --name "$SA" --resource-group "$RG" --query "connectionString" -o tsv)

# Create Containers
echo -e "${Y}Creating Blob Containers...${NC}"
for c in pbits-in results-structure results-unified logs error-handling; do
    az storage container create --name "$c" --connection-string "$CONN" --public-access off
    echo -e "${G}✓ Container: $c${NC}"
done

# Create Queues
echo -e "${Y}Creating Storage Queues...${NC}"
for q in pbits-to-process processing-events manual-review merges-to-run; do
    az storage queue create --name "$q" --connection-string "$CONN"
    echo -e "${G}✓ Queue: $q${NC}"
done

# Create Function App
echo -e "${Y}Creating Function App...${NC}"
if az appservice plan show --name "ASP-procesadoragroup-8273" --resource-group "$RG" &>/dev/null; then
    az functionapp create \
        --name "$FA" \
        --resource-group "$RG" \
        --plan "ASP-procesadoragroup-8273" \
        --storage-account "$SA" \
        --runtime python \
        --runtime-version 3.9 \
        --functions-version 4 \
        --os-type Linux
else
    az functionapp create \
        --name "$FA" \
        --resource-group "$RG" \
        --storage-account "$SA" \
        --consumption-plan-location "$LOC" \
        --runtime python \
        --runtime-version 3.9 \
        --functions-version 4 \
        --os-type Linux
fi

echo -e "${G}✓ Function App created${NC}"

# Configure Function App
echo -e "${Y}Configuring Function App...${NC}"
az functionapp config appsettings set \
    --name "$FA" \
    --resource-group "$RG" \
    --settings \
        "STORAGE_CONNECTION_STRING=$CONN" \
        "CONTAINER_PBITS_IN=pbits-in" \
        "CONTAINER_RESULTS_STRUCTURE=results-structure" \
        "CONTAINER_RESULTS_UNIFIED=results-unified" \
        "CONTAINER_LOGS=logs" \
        "CONTAINER_ERROR_HANDLING=error-handling" \
        "QUEUE_PBITS_TO_PROCESS=pbits-to-process" \
        "QUEUE_PROCESSING_EVENTS=processing-events" \
        "QUEUE_MANUAL_REVIEW=manual-review" \
        "QUEUE_MERGES_TO_RUN=merges-to-run" \
    --output none

echo -e "${G}✓ Function App configured${NC}"

# Summary
echo ""
echo -e "${G}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${G}✅ ALL RESOURCES CREATED SUCCESSFULLY!${NC}"
echo -e "${G}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo -e "${Y}📦 Resources Created:${NC}"
echo "  • Storage Account: $SA"
echo "  • Function App: $FA"
echo "  • Containers: 5"
echo "  • Queues: 4"
echo ""
echo -e "${Y}🔑 Connection String (SAVE THIS):${NC}"
echo "$CONN"
echo ""
echo -e "${G}✓ Setup complete! Ready for deployment.${NC}"
echo ""
```

3. **Press Enter** to execute

4. **Wait 2-3 minutes** for completion

5. **Copy the Connection String** that appears at the end (starts with `DefaultEndpointsProtocol=https...`)

6. **Save it securely** - You'll need it for deployment

---

### Option 2: Upload Script Method (Alternative)

If copy-paste doesn't work:

1. In Azure Cloud Shell, click the **Upload** button (📁 icon)
2. Upload: `Azure-Sequential-Processing-Project/scripts/create-azure-resources.sh`
3. Run:
   ```bash
   chmod +x create-azure-resources.sh
   ./create-azure-resources.sh
   ```

---

## ✅ What Happens Next

After the script completes successfully:

1. **All Azure resources will be created:**
   - ✅ Storage Account with 5 containers
   - ✅ 4 Storage Queues
   - ✅ Function App configured and ready

2. **You'll receive a connection string** - Save it!

3. **Next steps:**
   - Deploy Azure Functions code
   - Configure VM Runner
   - Test the pipeline

---

## 🔍 Verification

After execution, verify in Azure Portal:

1. Go to: https://portal.azure.com
2. Navigate to: **Resource Groups** → **procesadora_group**
3. Check for:
   - Storage account (procesadorastorage*)
   - Function App (procesadora-functions)

---

## 🆘 Troubleshooting

### "Storage account name not available"
✅ Script automatically adds timestamp suffix

### "Permission denied"
❌ Verify you have Contributor access to `procesadora_group`

### "Resource group not found"
❌ Run: `az account show` to verify correct subscription

---

## 📊 Expected Output

```
🚀 Starting Azure resource creation...
Checking storage account name...
Creating Storage Account...
✓ Storage Account created
Creating Blob Containers...
✓ Container: pbits-in
✓ Container: results-structure
✓ Container: results-unified
✓ Container: logs
✓ Container: error-handling
Creating Storage Queues...
✓ Queue: pbits-to-process
✓ Queue: processing-events
✓ Queue: manual-review
✓ Queue: merges-to-run
Creating Function App...
✓ Function App created
Configuring Function App...
✓ Function App configured

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
✅ ALL RESOURCES CREATED SUCCESSFULLY!
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

📦 Resources Created:
  • Storage Account: procesadorastorage
  • Function App: procesadora-functions
  • Containers: 5
  • Queues: 4

🔑 Connection String (SAVE THIS):
DefaultEndpointsProtocol=https;AccountName=procesadorastorage;AccountKey=...

✓ Setup complete! Ready for deployment.
```

---

## ⏱️ Time Required

- **Script execution:** 2-3 minutes
- **Total time:** 5 minutes (including verification)

---

## 📞 After Completion

Once done, I will:
1. ✅ Send confirmation message to client on Freelancer.com
2. ✅ Update PROJECT-STATUS.md
3. ✅ Proceed to Phase 3 (Azure Functions Deployment)

---

**Ready? Let's do this! 🚀**

Open Azure Cloud Shell now: https://shell.azure.com

