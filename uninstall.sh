#!/bin/bash
set -e

source config.env

echo "Removing AWS Resources..."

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


# Deleting EC2 Instance
echo "EC2 instances with name: $INSTANCE_NAME"

INSTANCES=$(aws ec2 describe-instances \
    --filters "Name=tag:Name,Values=$INSTANCE_NAME" "Name=instance-state-name,Values=running"\
    --region $AWS_REGION \
    --query "Reservations[*].Instances[*].InstanceId" \
    --output text)

if [ -n "$INSTANCES" ]; then
    echo "Terminating EC2: $INSTANCES"
    aws ec2 terminate-instances --instance-ids $INSTANCES --region $AWS_REGION
    
    echo "Waiting for EC2 to terminate..."
    aws ec2 wait instance-terminated --instance-ids $INSTANCES --region $AWS_REGION
    echo "EC2 terminated."
else
    echo "No EC2 instances found."
fi


# Deleting Security Group
if aws ec2 describe-security-groups --group-names $SECURITY_GROUP_NAME --region $AWS_REGION &>/dev/null; then
    SG_ID=$(aws ec2 describe-security-groups \
        --group-names $SECURITY_GROUP_NAME \
        --region $AWS_REGION \
        --query "SecurityGroups[0].GroupId" \
        --output text)
    
    aws ec2 delete-security-group --group-id $SG_ID --region $AWS_REGION
    echo "Security group deleted: $SECURITY_GROUP_NAME"
else
    echo "Security group not found."
fi


# Deleting Key-Pair
if aws ec2 describe-key-pairs --key-name $KEY_PAIR_NAME --region $AWS_REGION &>/dev/null; then
    aws ec2 delete-key-pair --key-name $KEY_PAIR_NAME --region $AWS_REGION
    echo "Key pair deleted from AWS."
fi

if [ -f "${KEY_PAIR_NAME}.pem" ]; then
    rm -f ${KEY_PAIR_NAME}.pem
    echo "Local key file deleted."
fi


# Deleting S3 Bucket
echo "Checking S3 buckets with name starting: $BUCKET_NAME_PREFIX"

BUCKETS=$(aws s3api list-buckets \
    --query "Buckets[?starts_with(Name, '${BUCKET_NAME_PREFIX}')].Name" \
    --output text)

if [ -n "$BUCKETS" ]; then
    for bucket in $BUCKETS; do
        echo "Deleting bucket: $bucket"
        aws s3 rb s3://$bucket --force
    done
else
    echo "No matching S3 buckets found."
fi


echo "."
echo "**** Cleaned All Resources ****"
echo "EC2 terminated"
echo "Security group removed"
echo "Key pair removed"
echo "S3 buckets removed"
