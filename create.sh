#!/bin/bash
set -e

source config.env

echo "Creating AWS Resources..."

# Checking AWS CLI is installed
if ! command -v aws &> /dev/null; then
    echo "Install AWS CLI."
    exit 1
fi

# Checking AWS credentials
if ! aws sts get-caller-identity --region $AWS_REGION &> /dev/null; then
    echo "AWS credentials not configured. please configure them"
    exit 1
fi

# KEY PAIR creation
if ! aws ec2 describe-key-pairs --key-name $KEY_PAIR_NAME --region $AWS_REGION &> /dev/null; then
    aws ec2 create-key-pair \
    --key-name $KEY_PAIR_NAME \
    --query "KeyMaterial" \
    --output text \
    --region $AWS_REGION > ${KEY_PAIR_NAME}.pem
    
    chmod 400 ${KEY_PAIR_NAME}.pem
    echo "Key pair created: ${KEY_PAIR_NAME}.pem"
else
    echo "Keypair is already exists: $KEY_PAIR_NAME"
fi

# SECURITY GROUP creation
VPC_ID=$(aws ec2 describe-vpcs \
    --filters "Name=isDefault,Values=true" \
    --region $AWS_REGION \
    --query "Vpcs[0].VpcId" \
    --output text)

if ! aws ec2 describe-security-groups --group-names $SECURITY_GROUP_NAME --region $AWS_REGION &> /dev/null; then
    SG_ID=$(aws ec2 create-security-group \
        --group-name $SECURITY_GROUP_NAME \
        --description "Demo Security Group" \
        --vpc-id $VPC_ID \
        --region $AWS_REGION \
        --query 'GroupId' \
        --output text)
    
    aws ec2 authorize-security-group-ingress \
    --group-id $SG_ID \
    --protocol tcp \
    --port 22 \
    --cidr 0.0.0.0/0 \
    --region $AWS_REGION
    
    echo "Security group created: $SECURITY_GROUP_NAME ($SG_ID)"
else
    SG_ID=$(aws ec2 describe-security-groups \
        --group-names $SECURITY_GROUP_NAME \
        --region $AWS_REGION \
        --query "SecurityGroups[0].GroupId" \
        --output text)
    
    echo "Using existing security group: $SECURITY_GROUP_NAME ($SG_ID)"
fi

# EC2 INSTANCE
EXISTING_INSTANCE=$(aws ec2 describe-instances \
    --filters "Name=tag:Name,Values=$INSTANCE_NAME" "Name=instance-state-name,Values=running,pending" \
    --region $AWS_REGION \
    --query "Reservations[*].Instances[*].InstanceId" \
    --output text)

if [ -z "$EXISTING_INSTANCE" ]; then
    INSTANCE_ID=$(aws ec2 run-instances \
        --image-id $AMI_ID \
        --count 1 \
        --instance-type $INSTANCE_TYPE \
        --key-name $KEY_PAIR_NAME \
        --security-group-ids $SG_ID \
        --region $AWS_REGION \
        --query "Instances[0].InstanceId" \
    --output text)
    
    aws ec2 create-tags \
    --resources $INSTANCE_ID \
    --tags Key=Name,Value=$INSTANCE_NAME \
    --region $AWS_REGION
    
    echo "EC2 Instance Created: $INSTANCE_ID"
else
    INSTANCE_ID=$EXISTING_INSTANCE
    echo "EC2 Instance already present: $INSTANCE_ID"
fi

# S3 BUCKET creation
RAND=$(date +%s)
BUCKETNAME="${BUCKET_NAME_PREFIX}-${RAND}"

aws s3api create-bucket \
--bucket $BUCKETNAME \
--region $AWS_REGION

echo "S3 bucket created: $BUCKETNAME"

# INSTANCE PUBLIC IP
PUBLIC_IP=$(aws ec2 describe-instances \
    --instance-ids $INSTANCE_ID \
    --region $AWS_REGION \
    --query "Reservations[0].Instances[0].PublicIpAddress" \
    --output text)

echo "."
echo "****** Resources Created Successfully ******"
echo "EC2 Instance ID : $INSTANCE_ID"
echo "Ec2 Public IP : $PUBLIC_IP"
echo "Key Pair : $KEY_PAIR_NAME.pem"
echo "Security Group : $SECURITY_GROUP_NAME"
echo "S3 Bucket : $BUCKETNAME"


