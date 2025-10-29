#!/bin/bash

################################################################################
# Azure Sequential Processing Project - Resource Creation Script
# 
# This script creates all necessary Azure resources for the project:
# - Storage Account
# - 5 Blob Containers
# - 4 Storage Queues
# - Function App
#
# Usage: Run this script in Azure Cloud Shell (bash mode)
#        https://shell.azure.com
#
# Author: Cauã (for Mariano S.)
# Date: 2025-10-21
################################################################################

set -e  # Exit on any error

# Color codes for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration Variables
RESOURCE_GROUP="procesadora_group"
LOCATION="eastus"
STORAGE_ACCOUNT_NAME="procesadorastorage"
FUNCTION_APP_NAME="procesadora-functions"
APP_SERVICE_PLAN_NAME="ASP-procesadoragroup-8273"  # Existing plan

# Container names
CONTAINER_PBITS_IN="pbits-in"
CONTAINER_RESULTS_STRUCTURE="results-structure"
CONTAINER_RESULTS_UNIFIED="results-unified"
CONTAINER_LOGS="logs"
CONTAINER_ERROR_HANDLING="error-handling"

# Queue names
QUEUE_PBITS_TO_PROCESS="pbits-to-process"
QUEUE_PROCESSING_EVENTS="processing-events"
QUEUE_MANUAL_REVIEW="manual-review"
QUEUE_MERGES_TO_RUN="merges-to-run"

################################################################################
# Helper Functions
################################################################################

print_header() {
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}========================================${NC}"
}

print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
}

print_info() {
    echo -e "${YELLOW}ℹ $1${NC}"
}

################################################################################
# Main Script
################################################################################

print_header "Azure Sequential Processing - Resource Creation"

# Step 1: Verify Resource Group exists
print_info "Verifying resource group '$RESOURCE_GROUP' exists..."
if az group show --name "$RESOURCE_GROUP" &> /dev/null; then
    print_success "Resource group '$RESOURCE_GROUP' found"
else
    print_error "Resource group '$RESOURCE_GROUP' not found!"
    exit 1
fi

# Step 2: Check if Storage Account name is available
print_info "Checking if storage account name '$STORAGE_ACCOUNT_NAME' is available..."
NAME_AVAILABLE=$(az storage account check-name --name "$STORAGE_ACCOUNT_NAME" --query "nameAvailable" -o tsv)

if [ "$NAME_AVAILABLE" == "false" ]; then
    print_info "Name '$STORAGE_ACCOUNT_NAME' is not available. Trying with timestamp suffix..."
    TIMESTAMP=$(date +%Y%m%d)
    STORAGE_ACCOUNT_NAME="procesadorastorage${TIMESTAMP}"
    
    NAME_AVAILABLE=$(az storage account check-name --name "$STORAGE_ACCOUNT_NAME" --query "nameAvailable" -o tsv)
    
    if [ "$NAME_AVAILABLE" == "false" ]; then
        print_error "Storage account name '$STORAGE_ACCOUNT_NAME' is also not available!"
        print_info "Please choose a different name and update the script."
        exit 1
    fi
fi

print_success "Storage account name '$STORAGE_ACCOUNT_NAME' is available"

# Step 3: Create Storage Account
print_header "Creating Storage Account"
print_info "Creating storage account '$STORAGE_ACCOUNT_NAME' in '$LOCATION'..."

az storage account create \
    --name "$STORAGE_ACCOUNT_NAME" \
    --resource-group "$RESOURCE_GROUP" \
    --location "$LOCATION" \
    --sku Standard_LRS \
    --kind StorageV2 \
    --access-tier Hot \
    --allow-blob-public-access false \
    --min-tls-version TLS1_2 \
    --tags "Project=Sequential-Processing" "Environment=Production" "ManagedBy=Caua"

print_success "Storage account '$STORAGE_ACCOUNT_NAME' created successfully"

# Get storage account connection string
print_info "Retrieving storage account connection string..."
STORAGE_CONNECTION_STRING=$(az storage account show-connection-string \
    --name "$STORAGE_ACCOUNT_NAME" \
    --resource-group "$RESOURCE_GROUP" \
    --query "connectionString" -o tsv)

print_success "Connection string retrieved"

# Step 4: Create Blob Containers
print_header "Creating Blob Containers"

CONTAINERS=("$CONTAINER_PBITS_IN" "$CONTAINER_RESULTS_STRUCTURE" "$CONTAINER_RESULTS_UNIFIED" "$CONTAINER_LOGS" "$CONTAINER_ERROR_HANDLING")

for CONTAINER in "${CONTAINERS[@]}"; do
    print_info "Creating container '$CONTAINER'..."
    az storage container create \
        --name "$CONTAINER" \
        --connection-string "$STORAGE_CONNECTION_STRING" \
        --public-access off
    print_success "Container '$CONTAINER' created"
done

# Step 5: Create Storage Queues
print_header "Creating Storage Queues"

QUEUES=("$QUEUE_PBITS_TO_PROCESS" "$QUEUE_PROCESSING_EVENTS" "$QUEUE_MANUAL_REVIEW" "$QUEUE_MERGES_TO_RUN")

for QUEUE in "${QUEUES[@]}"; do
    print_info "Creating queue '$QUEUE'..."
    az storage queue create \
        --name "$QUEUE" \
        --connection-string "$STORAGE_CONNECTION_STRING"
    print_success "Queue '$QUEUE' created"
done

# Step 6: Create Function App
print_header "Creating Function App"

print_info "Creating Function App '$FUNCTION_APP_NAME'..."

# Check if App Service Plan exists
if az appservice plan show --name "$APP_SERVICE_PLAN_NAME" --resource-group "$RESOURCE_GROUP" &> /dev/null; then
    print_info "Using existing App Service Plan '$APP_SERVICE_PLAN_NAME'"
    
    az functionapp create \
        --name "$FUNCTION_APP_NAME" \
        --resource-group "$RESOURCE_GROUP" \
        --plan "$APP_SERVICE_PLAN_NAME" \
        --storage-account "$STORAGE_ACCOUNT_NAME" \
        --runtime python \
        --runtime-version 3.9 \
        --functions-version 4 \
        --os-type Linux \
        --tags "Project=Sequential-Processing" "Environment=Production" "ManagedBy=Caua"
else
    print_info "App Service Plan not found. Creating new Consumption plan..."
    
    az functionapp create \
        --name "$FUNCTION_APP_NAME" \
        --resource-group "$RESOURCE_GROUP" \
        --storage-account "$STORAGE_ACCOUNT_NAME" \
        --consumption-plan-location "$LOCATION" \
        --runtime python \
        --runtime-version 3.9 \
        --functions-version 4 \
        --os-type Linux \
        --tags "Project=Sequential-Processing" "Environment=Production" "ManagedBy=Caua"
fi

print_success "Function App '$FUNCTION_APP_NAME' created successfully"

# Step 7: Configure Function App Settings
print_header "Configuring Function App Settings"

print_info "Setting application settings..."

az functionapp config appsettings set \
    --name "$FUNCTION_APP_NAME" \
    --resource-group "$RESOURCE_GROUP" \
    --settings \
        "AzureWebJobsStorage=$STORAGE_CONNECTION_STRING" \
        "FUNCTIONS_WORKER_RUNTIME=python" \
        "STORAGE_CONNECTION_STRING=$STORAGE_CONNECTION_STRING" \
        "CONTAINER_PBITS_IN=$CONTAINER_PBITS_IN" \
        "CONTAINER_RESULTS_STRUCTURE=$CONTAINER_RESULTS_STRUCTURE" \
        "CONTAINER_RESULTS_UNIFIED=$CONTAINER_RESULTS_UNIFIED" \
        "CONTAINER_LOGS=$CONTAINER_LOGS" \
        "CONTAINER_ERROR_HANDLING=$CONTAINER_ERROR_HANDLING" \
        "QUEUE_PBITS_TO_PROCESS=$QUEUE_PBITS_TO_PROCESS" \
        "QUEUE_PROCESSING_EVENTS=$QUEUE_PROCESSING_EVENTS" \
        "QUEUE_MANUAL_REVIEW=$QUEUE_MANUAL_REVIEW" \
        "QUEUE_MERGES_TO_RUN=$QUEUE_MERGES_TO_RUN"

print_success "Application settings configured"

# Step 8: Summary
print_header "Resource Creation Summary"

echo ""
echo -e "${GREEN}All resources created successfully!${NC}"
echo ""
echo -e "${BLUE}Resource Details:${NC}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo -e "${YELLOW}Storage Account:${NC}       $STORAGE_ACCOUNT_NAME"
echo -e "${YELLOW}Function App:${NC}          $FUNCTION_APP_NAME"
echo -e "${YELLOW}Resource Group:${NC}        $RESOURCE_GROUP"
echo -e "${YELLOW}Location:${NC}              $LOCATION"
echo ""
echo -e "${BLUE}Blob Containers (5):${NC}"
echo "  • $CONTAINER_PBITS_IN"
echo "  • $CONTAINER_RESULTS_STRUCTURE"
echo "  • $CONTAINER_RESULTS_UNIFIED"
echo "  • $CONTAINER_LOGS"
echo "  • $CONTAINER_ERROR_HANDLING"
echo ""
echo -e "${BLUE}Storage Queues (4):${NC}"
echo "  • $QUEUE_PBITS_TO_PROCESS"
echo "  • $QUEUE_PROCESSING_EVENTS"
echo "  • $QUEUE_MANUAL_REVIEW"
echo "  • $QUEUE_MERGES_TO_RUN"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo -e "${GREEN}Next Steps:${NC}"
echo "  1. Deploy Azure Functions to '$FUNCTION_APP_NAME'"
echo "  2. Configure VM Runner with connection string"
echo "  3. Test the complete pipeline"
echo ""
echo -e "${YELLOW}Connection String (save this securely):${NC}"
echo "$STORAGE_CONNECTION_STRING"
echo ""
echo -e "${GREEN}✓ Setup complete!${NC}"
echo ""

