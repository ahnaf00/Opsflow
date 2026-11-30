#!/usr/bin/env bash
# PROD down: last backup to S3, then terraform destroy (asks first). The two buckets stay (state, backups).
#   SKIP_BACKUP=1 bash scripts/practice/down.sh     when the node is broken or has no database
set -euo pipefail
. "$(dirname "$0")/common.sh"
need aws terraform vagrant ssh; check_login; check_init
tf init -input=false -reconfigure >/dev/null
ip="$(prod_ip)"
if [ -z "$ip" ]; then
  echo "No PROD node in the state: no backup to take."
elif [ "${SKIP_BACKUP:-0}" = 1 ]; then
  echo "SKIP_BACKUP=1: no final backup"
else
  echo "Final backup"
  ssh -i "$SSH_KEY" -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=15 -o StrictHostKeyChecking=accept-new "ubuntu@$ip" \
    'sudo systemctl start opsflow-mysql-backup.service' || die "backup failed, nothing destroyed (SKIP_BACKUP=1 to go on without it)"
fi
tf destroy
bash scripts/practice/sync.sh
echo "Still tagged Team=ahnaf (the two buckets are expected; AWS can list deleted things for a while):"
awsc resourcegroupstaggingapi get-resources --tag-filters Key=Team,Values=ahnaf \
  --query 'ResourceTagMappingList[].ResourceARN' --output text | tr '\t' '\n' | sed -E 's/:[0-9]{12}:/:***:/' || true
