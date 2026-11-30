#!/usr/bin/env bash
# D5-03.2 Back up the PROD MySQL database off the instance (DR-5). Runs ON THE PROD NODE as root,
# hourly from the systemd timer installed by scripts/prod/prepare-node.sh, or by hand:
#   sudo systemctl start opsflow-mysql-backup      (logs: journalctl -u opsflow-mysql-backup)
#
# - mysqldump --single-transaction: a consistent InnoDB snapshot without locking the app out.
# - The root password is read inside the pod from its own environment: never on the node's command line.
# - The dump is gzipped and uploaded to S3 with the instance role (no keys on the node), with a
#   manifest (row counts, highest order id, sha256) that scripts/prod/mysql-restore-verify.sh checks.
# - opsflow/latest.json points at the newest backup.
set -euo pipefail
NS="${NS:-opsflow-prod}"
POD="${POD:-mysql-0}"
REGION="${AWS_REGION:-ap-southeast-2}"
BUCKET="${BACKUP_BUCKET:-opsflow-ahnaf-backup-1130}"
export KUBECONFIG="${KUBECONFIG:-/etc/rancher/k3s/k3s.yaml}"

TS=$(date -u +%Y%m%dT%H%M%SZ)
KEY="opsflow/$(date -u +%Y/%m/%d)/opsflow-${TS}.sql.gz"
MANIFEST_KEY="${KEY%.sql.gz}.manifest.json"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

in_pod() { kubectl -n "$NS" exec -i "$POD" -c mysql -- sh -c "$1"; }

# Row counts as JSON, e.g. {"products":20,"orders":31,...,"max_order_id":31}
COUNT_SQL="SELECT JSON_OBJECT(
  'products',     (SELECT COUNT(*) FROM opsflow.products),
  'orders',       (SELECT COUNT(*) FROM opsflow.orders),
  'order_items',  (SELECT COUNT(*) FROM opsflow.order_items),
  'order_events', (SELECT COUNT(*) FROM opsflow.order_events),
  'max_order_id', (SELECT COALESCE(MAX(id),0) FROM opsflow.orders))"
counts() { in_pod "MYSQL_PWD=\"\$MYSQL_ROOT_PASSWORD\" mysql -uroot -N -B -e \"$COUNT_SQL\""; }

BEFORE=$(counts)
START=$(date +%s)
in_pod 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysqldump -uroot --single-transaction --routines --triggers \
  --events --set-gtid-purged=OFF --no-tablespaces --databases opsflow' | gzip -9 > "$TMP/dump.sql.gz"
DUMP_SECONDS=$(( $(date +%s) - START ))
AFTER=$(counts)

# A dump that stopped half-way has no "Dump completed" trailer.
gzip -dc "$TMP/dump.sql.gz" | tail -n 1 | grep -q '^-- Dump completed' \
  || { echo "FAIL: dump is incomplete, nothing uploaded" >&2; exit 1; }

# Counts are taken just before and after the dump. If they differ, the app wrote during the dump and the
# restore check compares against a range instead of exact numbers.
CONSISTENT=$([ "$BEFORE" = "$AFTER" ] && echo true || echo false)
jq -n --arg key "$KEY" --arg ts "$TS" --arg host "$(hostname)" \
  --arg sha "$(sha256sum "$TMP/dump.sql.gz" | cut -d' ' -f1)" \
  --argjson bytes "$(stat -c %s "$TMP/dump.sql.gz")" --argjson secs "$DUMP_SECONDS" \
  --argjson before "$BEFORE" --argjson after "$AFTER" --argjson consistent "$CONSISTENT" \
  '{key:$key, created_utc:$ts, node:$host, database:"opsflow", sha256:$sha, bytes:$bytes,
    dump_seconds:$secs, counts_consistent:$consistent, counts_before:$before, counts_after:$after}' \
  > "$TMP/manifest.json"

aws s3 cp "$TMP/dump.sql.gz" "s3://${BUCKET}/${KEY}" --region "$REGION" --only-show-errors
aws s3 cp "$TMP/manifest.json" "s3://${BUCKET}/${MANIFEST_KEY}" --region "$REGION" --only-show-errors \
  --content-type application/json
jq -n --arg key "$KEY" --arg manifest "$MANIFEST_KEY" '{key:$key, manifest:$manifest}' \
  | aws s3 cp - "s3://${BUCKET}/opsflow/latest.json" --region "$REGION" --only-show-errors \
      --content-type application/json

echo "Backup OK: s3://${BUCKET}/${KEY} ($(stat -c %s "$TMP/dump.sql.gz") bytes, ${DUMP_SECONDS}s, counts ${AFTER})"
