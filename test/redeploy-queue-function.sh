#!/bin/bash
set -e

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

# Configuration
RG="procesadora_group"
FA="procesadora-functions"

echo -e "${YELLOW}🔄 Redeploying func_queue_trigger_process with Azure Table Storage support...${NC}"

# Navigate to functions directory
cd ~/Azure-Sequential-Processing-Project/functions

# Deploy only the queue trigger function
echo -e "${YELLOW}📦 Deploying func_queue_trigger_process...${NC}"
func azure functionapp publish "$FA" --python

echo -e "${GREEN}✅ Redeploy complete!${NC}"
echo -e "${GREEN}The function now uses Azure Table Storage to persist state between invocations.${NC}"
echo -e "${GREEN}Merge will be triggered every 5 completed jobs.${NC}"

