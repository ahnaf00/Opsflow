#!/usr/bin/env bash
# D5-03.2 Create the MySQL backup bucket ONCE (DR-5, AWS Usage Guidelines: S3 for off-instance backups).
# Made with the CLI, NOT by Terraform: the timed rebuild (D5-04.2) destroys the Terraform stack, and the
# backups must survive it. Every step is safe to re-run.
#
# Run on your workstation (Git Bash), never on the node or in Jenkins:
#   bash scripts/aws/bootstrap-backup-bucket.sh <owner>     e.g. bash scripts/aws/bootstrap-backup-bucket.sh ahnaf.anan
#
# Clean-up (Guidelines 11.2): download the backups you keep, delete every object version, then the bucket.
set -euo pipefail

OWNER="${1:?usage: bootstrap-backup-bucket.sh <owner>   e.g. ahnaf.anan}"
BUCKET="opsflow-ahnaf-backup-1130"   # must match var.backup_bucket in terraform/variables.tf
REGION="ap-southeast-2"
PROFILE="${AWS_PROFILE:-personal}"
RETENTION_DAYS=7                     # DR-5: a backup is kept 7 days, then S3 expires it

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
  "TagSet=[{Key=Team,Value=ahnaf},{Key=Project,Value=nexora-opsflow},{Key=Environment,Value=prod},{Key=Owner,Value=${OWNER}},{Key=ManagedBy,Value=cli},{Key=Purpose,Value=mysql-backup},{Key=Name,Value=${BUCKET}}]"

echo "Blocking all public access"
awsc s3api put-public-access-block --bucket "$BUCKET" --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

echo "Enabling versioning (an overwritten or deleted backup can be recovered)"
awsc s3api put-bucket-versioning --bucket "$BUCKET" --versioning-configuration Status=Enabled

echo "Enabling default encryption (SSE-S3)"
awsc s3api put-bucket-encryption --bucket "$BUCKET" --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"},"BucketKeyEnabled":true}]}'

echo "Lifecycle: expire backups after ${RETENTION_DAYS} days, old versions after 1 day"
awsc s3api put-bucket-lifecycle-configuration --bucket "$BUCKET" --lifecycle-configuration "{
  \"Rules\": [{
    \"ID\": \"expire-mysql-backups\",
    \"Status\": \"Enabled\",
    \"Filter\": {\"Prefix\": \"opsflow/\"},
    \"Expiration\": {\"Days\": ${RETENTION_DAYS}},
    \"NoncurrentVersionExpiration\": {\"NoncurrentDays\": 1},
    \"AbortIncompleteMultipartUpload\": {\"DaysAfterInitiation\": 1}
  }]
}" >/dev/null

echo
echo "Result (paste into the D5-03.2 ticket):"
echo "  versioning: $(awsc s3api get-bucket-versioning --bucket "$BUCKET" --query Status --output text)"
echo "  encryption: $(awsc s3api get-bucket-encryption --bucket "$BUCKET" \
  --query 'ServerSideEncryptionConfiguration.Rules[0].ApplyServerSideEncryptionByDefault.SSEAlgorithm' --output text)"
echo "  public access blocked: $(awsc s3api get-public-access-block --bucket "$BUCKET" \
  --query 'PublicAccessBlockConfiguration.BlockPublicPolicy' --output text)"
echo "  lifecycle: $(awsc s3api get-bucket-lifecycle-configuration --bucket "$BUCKET" \
  --query 'Rules[0].[ID,Status,Expiration.Days]' --output text)"
echo "  tags: $(awsc s3api get-bucket-tagging --bucket "$BUCKET" --query 'TagSet[].[Key,Value]' --output text | tr -d '\r' | tr '\t\n' '= ')"
