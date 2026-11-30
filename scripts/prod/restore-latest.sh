#!/usr/bin/env bash
# Put the newest S3 backup into a NEW PROD database. Runs ON THE PROD NODE (called by bootstrap-node.sh).
# A marker on the same disk as the database makes sure this happens once: a running database is never overwritten.
#   bash scripts/prod/restore-latest.sh restore|seed
set -euo pipefail
MODE="${1:?usage: restore-latest.sh restore|seed}"
NS="${NS:-opsflow-prod}"
REGION="${AWS_REGION:-ap-southeast-2}"
BUCKET="${BACKUP_BUCKET:-opsflow-ahnaf-backup-1130}"
MARKER=/var/lib/opsflow/db-ready
export KUBECONFIG="${KUBECONFIG:-/home/ubuntu/.kube/config}"

if sudo test -f "$MARKER"; then
  echo "database already set up ($(sudo cat "$MARKER")), left as is"
  exit 0
fi

if [ "$MODE" = restore ]; then
  T=$(mktemp -d)
  trap 'rm -rf "$T"' EXIT
  aws s3 cp "s3://$BUCKET/opsflow/latest.json" "$T/latest.json" --region "$REGION" --only-show-errors
  KEY=$(jq -r .key "$T/latest.json")
  aws s3 cp "s3://$BUCKET/$KEY" "$T/dump.sql.gz" --region "$REGION" --only-show-errors
  aws s3 cp "s3://$BUCKET/$(jq -r .manifest "$T/latest.json")" "$T/manifest.json" --region "$REGION" --only-show-errors
  [ "$(sha256sum "$T/dump.sql.gz" | cut -d' ' -f1)" = "$(jq -r .sha256 "$T/manifest.json")" ] \
    || { echo "ERROR: sha256 of the backup does not match its manifest" >&2; exit 1; }
  gzip -dc "$T/dump.sql.gz" | kubectl -n "$NS" exec -i mysql-0 -c mysql -- \
    sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql -uroot'
  note="restored $KEY"
else
  note="first start, schema and seed data"
fi
sudo install -d -m 755 /var/lib/opsflow
echo "$note at $(date -Is)" | sudo tee "$MARKER"
