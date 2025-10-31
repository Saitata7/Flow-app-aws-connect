#!/bin/bash

# Voice Habit Assistant - Complete Deployment Script
# This script will deploy everything automatically

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Load environment variables from .env if available
if [ -f .env ]; then
  export $(cat .env | grep -v '^#' | xargs)
fi

# Configuration - can be overridden via environment variables
LAMBDA_FUNCTION_NAME=${LAMBDA_FUNCTION_NAME:-"flow_tracker"}
REGION=${AWS_REGION:-${AWS_DEFAULT_REGION:-"us-east-1"}}
GCP_API_BASE_URL=${GCP_API_BASE_URL:-""}
USER_ID=${USER_ID:-""}
GCP_API_KEY=${GCP_API_KEY:-""}

echo -e "${BLUE}🚀 Voice Habit Assistant - Complete Deployment${NC}"
echo "================================================"

# Validate required parameters
if [ -z "$GCP_API_BASE_URL" ] || [ -z "$USER_ID" ]; then
    echo -e "${RED}❌ Missing required parameters!${NC}"
    echo "Please set the following environment variables:"
    echo "  GCP_API_BASE_URL - Your GCP Flow API base URL"
    echo "  USER_ID - User ID for habit tracking"
    echo ""
    echo "You can set them in a .env file or export them before running this script"
    exit 1
fi

# Check if AWS CLI is configured
echo -e "${YELLOW}🔍 Checking AWS CLI configuration...${NC}"
if ! aws sts get-caller-identity &> /dev/null; then
    echo -e "${RED}❌ AWS CLI not configured. Please run: ./configure-aws.sh${NC}"
    exit 1
fi

echo -e "${GREEN}✅ AWS CLI configured${NC}"

# Get AWS account info
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
echo -e "${BLUE}📋 AWS Account ID: ${ACCOUNT_ID}${NC}"

# Check if Lambda function exists
echo -e "${YELLOW}🔍 Checking Lambda function...${NC}"
if aws lambda get-function --function-name $LAMBDA_FUNCTION_NAME --region $REGION &> /dev/null; then
    echo -e "${GREEN}✅ Lambda function exists: ${LAMBDA_FUNCTION_NAME}${NC}"
else
    echo -e "${RED}❌ Lambda function not found: ${LAMBDA_FUNCTION_NAME}${NC}"
    echo "Please create the Lambda function first in AWS Console"
    exit 1
fi

# Update Lambda function code
echo -e "${YELLOW}📦 Updating Lambda function code...${NC}"
aws lambda update-function-code \
    --function-name $LAMBDA_FUNCTION_NAME \
    --zip-file fileb://lambda-deployment.zip \
    --region $REGION

echo -e "${GREEN}✅ Lambda function code updated${NC}"

# Update Lambda function configuration
echo -e "${YELLOW}⚙️ Updating Lambda function configuration...${NC}"
aws lambda update-function-configuration \
    --function-name $LAMBDA_FUNCTION_NAME \
    --environment Variables="{
        \"GCP_API_BASE_URL\":\"${GCP_API_BASE_URL}\",
        \"USER_ID\":\"${USER_ID}\",
        \"GCP_API_KEY\":\"your-actual-api-key-here\"
    }" \
    --region $REGION

echo -e "${GREEN}✅ Lambda function configuration updated${NC}"

# Add permission for Amazon Connect
echo -e "${YELLOW}🔐 Adding Amazon Connect permission...${NC}"
aws lambda add-permission \
    --function-name $LAMBDA_FUNCTION_NAME \
    --statement-id connect-invoke-$(date +%s) \
    --action lambda:InvokeFunction \
    --principal connect.amazonaws.com \
    --region $REGION \
    2>/dev/null || echo "Permission already exists"

echo -e "${GREEN}✅ Amazon Connect permission added${NC}"

# Create Amazon Connect instance
echo -e "${YELLOW}📞 Creating Amazon Connect instance...${NC}"
CONNECT_INSTANCE_ID=$(aws connect create-instance \
    --identity-management-type CONNECT_MANAGED \
    --instance-alias voice-habit-assistant-$(date +%s) \
    --inbound-calls-enabled \
    --region $REGION \
    --query InstanceId \
    --output text 2>/dev/null || echo "Instance may already exist")

if [ "$CONNECT_INSTANCE_ID" != "Instance may already exist" ]; then
    echo -e "${GREEN}✅ Amazon Connect instance created: ${CONNECT_INSTANCE_ID}${NC}"
else
    echo -e "${YELLOW}⚠️ Amazon Connect instance may already exist${NC}"
    # Try to get existing instance
    CONNECT_INSTANCE_ID=$(aws connect list-instances --region $REGION --query 'InstanceSummaryList[0].Id' --output text)
    echo -e "${BLUE}📋 Using existing instance: ${CONNECT_INSTANCE_ID}${NC}"
fi

# Create contact flow
echo -e "${YELLOW}📋 Creating contact flow...${NC}"
LAMBDA_ARN="arn:aws:lambda:${REGION}:${ACCOUNT_ID}:function:${LAMBDA_FUNCTION_NAME}"

# Update the contact flow JSON with the correct Lambda ARN
sed "s/\${LambdaFunctionArn}/${LAMBDA_ARN}/g" connect-flow.json > connect-flow-updated.json

aws connect create-contact-flow \
    --instance-id $CONNECT_INSTANCE_ID \
    --name VoiceHabitAssistant \
    --type CONTACT_FLOW \
    --content file://connect-flow-updated.json \
    --region $REGION \
    2>/dev/null || echo "Contact flow may already exist"

echo -e "${GREEN}✅ Contact flow created${NC}"

# Claim phone number
echo -e "${YELLOW}📱 Claiming phone number...${NC}"
PHONE_NUMBER=$(aws connect claim-phone-number \
    --instance-id $CONNECT_INSTANCE_ID \
    --phone-number-country-code US \
    --region $REGION \
    --query PhoneNumberId \
    --output text 2>/dev/null || echo "No phone number claimed")

if [ "$PHONE_NUMBER" != "No phone number claimed" ]; then
    echo -e "${GREEN}✅ Phone number claimed: ${PHONE_NUMBER}${NC}"
    
    # Get contact flow ID
    CONTACT_FLOW_ID=$(aws connect list-contact-flows \
        --instance-id $CONNECT_INSTANCE_ID \
        --region $REGION \
        --query 'ContactFlowSummaryList[?Name==`VoiceHabitAssistant`].Id' \
        --output text)
    
    # Associate phone number with contact flow
    aws connect update-phone-number \
        --phone-number-id $PHONE_NUMBER \
        --target-arn "arn:aws:connect:${REGION}:${ACCOUNT_ID}:instance/${CONNECT_INSTANCE_ID}/contact-flow/${CONTACT_FLOW_ID}" \
        --region $REGION
    
    echo -e "${GREEN}✅ Phone number associated with contact flow${NC}"
else
    echo -e "${YELLOW}⚠️ No phone number claimed. You may need to claim one manually.${NC}"
fi

echo ""
echo -e "${GREEN}🎉 Deployment completed successfully!${NC}"
echo ""
echo -e "${BLUE}📋 Summary:${NC}"
echo "Lambda Function: ${LAMBDA_FUNCTION_NAME}"
echo "Lambda ARN: ${LAMBDA_ARN}"
echo "Connect Instance: ${CONNECT_INSTANCE_ID}"
echo "Phone Number: ${PHONE_NUMBER}"
echo ""
echo -e "${YELLOW}📞 Next steps:${NC}"
echo "1. Get your GCP API key from your console"
echo "2. Update the GCP_API_KEY environment variable in Lambda"
echo "3. Test by calling your Connect phone number"
echo ""
echo -e "${BLUE}🎤 Test voice commands:${NC}"
echo "- 'Mark meditation as done'"
echo "- 'What's my streak for journaling?'"
echo "- 'Add a new habit - reading'"
echo "- 'List my habits'"
