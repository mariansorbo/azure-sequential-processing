#!/bin/bash

###############################################################################
# Azure Function Deployment Fix Script
# 
# Purpose: Remove WEBSITE_RUN_FROM_PACKAGE setting and deploy updated function
# Author: Caua Alves
# Date: 2025-10-21
###############################################################################

set -e

echo "=========================================="
echo "Azure Function Deployment Fix"
echo "=========================================="
echo ""

RESOURCE_GROUP="procesadora_group"
FUNCTION_APP_NAME="procesadora-functions"

echo "🔧 Step 1: Removing WEBSITE_RUN_FROM_PACKAGE setting..."
az functionapp config appsettings delete \
  --name "$FUNCTION_APP_NAME" \
  --resource-group "$RESOURCE_GROUP" \
  --setting-names WEBSITE_RUN_FROM_PACKAGE

echo "✅ Setting removed"
echo ""

echo "🔧 Step 2: Setting deployment mode to local..."
az functionapp config appsettings set \
  --name "$FUNCTION_APP_NAME" \
  --resource-group "$RESOURCE_GROUP" \
  --settings SCM_DO_BUILD_DURING_DEPLOYMENT=true

echo "✅ Deployment mode configured"
echo ""

echo "🔄 Step 3: Restarting Function App..."
az functionapp restart \
  --name "$FUNCTION_APP_NAME" \
  --resource-group "$RESOURCE_GROUP"

echo "✅ Function App restarted"
echo ""

echo "⏳ Waiting 10 seconds for restart to complete..."
sleep 10
echo ""

echo "=========================================="
echo "✅ Configuration fixed!"
echo "=========================================="
echo ""
echo "Now run the deployment script again:"
echo "  ./deploy-function.sh"
echo ""

