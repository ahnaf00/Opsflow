#!/usr/bin/env bash
# D3-03.1 Create the Terraform state bucket ONCE (AWS Usage Guidelines 6.1).
# The bucket cannot be created by the configuration whose state it stores, so it is made here with the CLI
# and documented in the runbook. Every step is safe to re-run.
#
# Run on your workstation (Git Bash), never in the VM or Jenkins:
#   bash scripts/aws/bootstrap-tfstate.sh <owner>        e.g. bash scripts/aws/bootstrap-tfstate.sh ahnaf.anan
#
# Clean-up (Guidelines 11.2): this bucket is emptied and deleted LAST, after terraform destroy.
set -euo pipefail

OWNER="${1:?usage: bootstrap-tfstate.sh <owner>   e.g. ahnaf.anan}"
BUCKET="opsflow-ahnaf-tfstate-1130"   # must match terraform/backend.tf
REGION="ap-southeast-2"
PROFILE="${AWS_PROFILE:-personal}"

awsc() { aws --profile "$PROFILE" --region "$REGION" "$@"; }

echo "Profile $PROFILE, region $REGION, identity:"
awsc sts get-caller-identity --query Arn --output text

if awsc s3api head-bucket --bucket "$BUCKET" >/dev/null 2>&1; then
  echo "Bucket $BUCKET already exists and is ours: re-applying its settings."
else
  echo "Creating bucket $BUCKET"
  awsc s3api create-bucket --bucket "$BUCKET" \
    --create-bucket-configuration LocationConstraint="$REGION" >/dev/null
  awsc s3api wait bucket-exists --bucket "$BUCKET"
fi

echo "Tagging (Guidelines 5.2)"
awsc s3api put-bucket-tagging --bucket "$BUCKET" --tagging \
  "TagSet=[{Key=Team,Value=ahnaf},{Key=Project,Value=nexora-opsflow},{Key=Environment,Value=prod},{Key=Owner,Value=${OWNER}},{Key=ManagedBy,Value=terraform},{Key=Name,Value=${BUCKET}}]"

echo "Blocking all public access"
awsc s3api put-public-access-block --bucket "$BUCKET" --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

echo "Enabling versioning (recover an older state if one is damaged)"
awsc s3api put-bucket-versioning --bucket "$BUCKET" --versioning-configuration Status=Enabled

echo "Enabling default encryption (SSE-S3)"
awsc s3api put-bucket-encryption --bucket "$BUCKET" --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"},"BucketKeyEnabled":true}]}'

echo
echo "Result (paste into the D3-03.1 ticket):"
echo "  versioning: $(awsc s3api get-bucket-versioning --bucket "$BUCKET" --query Status --output text)"
echo "  encryption: $(awsc s3api get-bucket-encryption --bucket "$BUCKET" \
  --query 'ServerSideEncryptionConfiguration.Rules[0].ApplyServerSideEncryptionByDefault.SSEAlgorithm' --output text)"
echo "  public access blocked: $(awsc s3api get-public-access-block --bucket "$BUCKET" \
  --query 'PublicAccessBlockConfiguration.BlockPublicPolicy' --output text)"
echo "  tags: $(awsc s3api get-bucket-tagging --bucket "$BUCKET" --query 'TagSet[].[Key,Value]' --output text | tr '\t\n' '= ')"
