#!/bin/bash

# Voice Habit Assistant Deployment Script
# This script deploys the Voice Habit Assistant using AWS SAM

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
STACK_NAME=${STACK_NAME:-"voice-habit-assistant"}
REGION=${AWS_REGION:-${AWS_DEFAULT_REGION:-"us-east-1"}}
S3_BUCKET=${S3_BUCKET:-"voice-habit-assistant-deployments-${STACK_NAME}"}
GCP_API_BASE_URL=${GCP_API_BASE_URL:-""}
USER_ID=${USER_ID:-""}
GCP_API_KEY=${GCP_API_KEY:-""}

echo -e "${BLUE}🚀 Voice Habit Assistant Deployment Script${NC}"
echo "================================================"

# Check if AWS CLI is installed
if ! command -v aws &> /dev/null; then
    echo -e "${RED}❌ AWS CLI is not installed. Please install it first.${NC}"
    exit 1
fi

# Check if SAM CLI is installed
if ! command -v sam &> /dev/null; then
    echo -e "${RED}❌ AWS SAM CLI is not installed. Please install it first.${NC}"
    echo "Install with: pip install aws-sam-cli"
    exit 1
fi

# Check AWS credentials
echo -e "${YELLOW}🔍 Checking AWS credentials...${NC}"
if ! aws sts get-caller-identity &> /dev/null; then
    echo -e "${RED}❌ AWS credentials not configured. Please run 'aws configure' first.${NC}"
    exit 1
fi

echo -e "${GREEN}✅ AWS credentials configured${NC}"

# Create S3 bucket for deployments if it doesn't exist
echo -e "${YELLOW}🪣 Creating S3 bucket for deployments...${NC}"
if ! aws s3 ls "s3://$S3_BUCKET" 2>/dev/null; then
    aws s3 mb "s3://$S3_BUCKET" --region "$REGION"
    echo -e "${GREEN}✅ Created S3 bucket: $S3_BUCKET${NC}"
else
    echo -e "${GREEN}✅ S3 bucket already exists: $S3_BUCKET${NC}"
fi

# Build the application
echo -e "${YELLOW}🔨 Building the application...${NC}"
sam build
echo -e "${GREEN}✅ Build completed${NC}"

# Deploy the application
echo -e "${YELLOW}🚀 Deploying the application...${NC}"
echo -e "${BLUE}This will prompt you for GCP API configuration.${NC}"

# Validate required parameters
if [ -z "$GCP_API_BASE_URL" ] || [ -z "$USER_ID" ]; then
    echo -e "${RED}❌ Missing required parameters!${NC}"
    echo "Please set the following environment variables:"
    echo "  GCP_API_BASE_URL - Your GCP Flow API base URL"
    echo "  USER_ID - User ID for habit tracking"
    echo "  FIREBASE_PROJECT_ID - Firebase Project ID (required)"
    echo "  FIREBASE_PRIVATE_KEY - Firebase Private Key (required)"
    echo "  FIREBASE_CLIENT_EMAIL - Firebase Client Email (required)"
    echo ""
    echo "Optional:"
    echo "  GCP_API_KEY - GCP API key (optional if using Firebase JWT)"
    echo "  USER_NAME - User name for personalization (default: 'there')"
    echo ""
    echo "You can set them in a .env file or export them before running this script"
    exit 1
fi

# Build parameter overrides
PARAM_OVERRIDES="GCPApiBaseUrl=$GCP_API_BASE_URL UserId=$USER_ID"
PARAM_OVERRIDES="$PARAM_OVERRIDES FirebaseProjectId=${FIREBASE_PROJECT_ID}"
PARAM_OVERRIDES="$PARAM_OVERRIDES FirebasePrivateKey=\"${FIREBASE_PRIVATE_KEY}\""
PARAM_OVERRIDES="$PARAM_OVERRIDES FirebaseClientEmail=${FIREBASE_CLIENT_EMAIL}"

if [ -n "$GCP_API_KEY" ]; then
    PARAM_OVERRIDES="$PARAM_OVERRIDES GCPApiKey=$GCP_API_KEY"
else
    PARAM_OVERRIDES="$PARAM_OVERRIDES GCPApiKey=\"\""
fi

if [ -n "$USER_NAME" ]; then
    PARAM_OVERRIDES="$PARAM_OVERRIDES UserName=$USER_NAME"
fi

sam deploy \
    --stack-name "$STACK_NAME" \
    --s3-bucket "$S3_BUCKET" \
    --region "$REGION" \
    --capabilities CAPABILITY_IAM \
    --parameter-overrides $PARAM_OVERRIDES \
    --confirm-changeset

echo -e "${GREEN}✅ Deployment completed successfully!${NC}"

# Get stack outputs
echo -e "${YELLOW}📋 Getting deployment outputs...${NC}"
aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --region "$REGION" \
    --query 'Stacks[0].Outputs' \
    --output table

echo ""
echo -e "${GREEN}🎉 Voice Habit Assistant deployed successfully!${NC}"
echo ""
echo -e "${BLUE}Next steps:${NC}"
echo "1. Go to Amazon Connect console and claim a phone number"
echo "2. Import the contact flow from connect-flow.json"
echo "3. Update the Lambda function ARN in the contact flow"
echo "4. Test the voice assistant by calling the phone number"
echo ""
echo -e "${YELLOW}📞 To test:${NC}"
echo "Call your Connect phone number and try saying:"
echo "- 'Mark meditation as done'"
echo "- 'What's my streak for journaling'"
echo "- 'Add a new habit - read books daily'"
echo "- 'List my habits'"
