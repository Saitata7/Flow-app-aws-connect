#!/bin/bash

echo "🔧 AWS CLI Configuration Helper"
echo "================================"
echo ""
echo "You need to provide your AWS credentials:"
echo "1. AWS Access Key ID"
echo "2. AWS Secret Access Key"
echo "3. Default region (e.g., us-east-1)"
echo "4. Default output format (json)"
echo ""
echo "You can find these in your AWS Console:"
echo "- Go to AWS Console → Your username → Security credentials"
echo "- Create access key if you don't have one"
echo ""
echo "Press Enter when you have your credentials ready..."
read

echo "Now let's configure AWS CLI:"
aws configure
