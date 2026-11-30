#!/usr/bin/env bash
# PROD up, also after a destroy: buckets, terraform apply (asks first), node, newest backup, Jenkins/monitoring.
set -euo pipefail
. "$(dirname "$0")/common.sh"
need aws terraform vagrant ssh tar curl; check_login; check_init

vars=terraform/terraform.tfvars
[ -f "$vars" ] || cp terraform/terraform.tfvars.example "$vars"
my="$(curl -fsS --retry 3 https://checkip.amazonaws.com | tr -d '\r\n')"
[[ "$my" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "could not read your public IP"
sed -i "s|^admin_cidrs.*|admin_cidrs = [\"$my/32\"]|" "$vars"
echo "admin_cidrs set to your current public IP"

awsc s3api head-bucket --bucket "$TFSTATE_BUCKET" >/dev/null 2>&1 || bash scripts/aws/bootstrap-tfstate.sh "$OWNER"
awsc s3api head-bucket --bucket "$BACKUP_BUCKET"  >/dev/null 2>&1 || bash scripts/aws/bootstrap-backup-bucket.sh "$OWNER"

tf init -input=false -reconfigure
tf apply
bash scripts/prod/bootstrap-node.sh
bash scripts/practice/sync.sh
