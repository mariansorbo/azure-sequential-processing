#!/bin/bash

# Deploy Updated Function (v2 with Azure Table Storage)
# =====================================================
# This script deploys the updated func_queue_trigger_process with Azure Table Storage support
#
# Prerequisites:
# - Azure CLI installed and logged in
# - Contributor access to procesadora_group resource group
#
# Author: Caua Alves
# Date: 2025-10-23

set -e  # Exit on error

# Configuration
RESOURCE_GROUP="procesadora_group"
FUNCTION_APP="procesadora-functions"
LOCATION="eastus"

echo "========================================="
echo "Deploy Updated Function (v2)"
echo "========================================="
echo ""

# Step 1: Navigate to functions directory
echo "Step 1: Navigating to functions directory..."
cd "$(dirname "$0")/../functions"
pwd

# Step 2: Create deployment package
echo ""
echo "Step 2: Creating deployment package..."
rm -f functions-v2.zip
zip -r functions-v2.zip . -x "*.git*" -x "__pycache__/*" -x "*.pyc"
echo "✅ Created functions-v2.zip"

# Step 3: Deploy to Azure
echo ""
echo "Step 3: Deploying to Azure Function App..."
az functionapp deployment source config-zip \
    --resource-group "$RESOURCE_GROUP" \
    --name "$FUNCTION_APP" \
    --src functions-v2.zip

echo ""
echo "✅ Deployment complete!"

# Step 4: Verify deployment
echo ""
echo "Step 4: Verifying deployment..."
az functionapp function show \
    --resource-group "$RESOURCE_GROUP" \
    --name "$FUNCTION_APP" \
    --function-name func_queue_trigger_process

echo ""
echo "========================================="
echo "✅ DEPLOYMENT SUCCESSFUL!"
echo "========================================="
echo ""
echo "Next steps:"
echo "1. Verify the function is enabled in Azure Portal"
echo "2. Check that PROCESADORA_TABLE environment variable is set"
echo "3. Test with sample .pbit files"
echo ""

