#!/usr/bin/env bash
# D5-03.3 Restore a MySQL backup into a CONTROLLED TARGET and verify it (DR-5). Runs ON THE PROD NODE:
#   sudo bash scripts/prod/mysql-restore-verify.sh                       # newest backup (opsflow/latest.json)
#   sudo KEY=opsflow/2026/11/27/opsflow-...sql.gz bash scripts/prod/mysql-restore-verify.sh
#   sudo MARKER_ORDER_CODE=ORD-... bash scripts/prod/mysql-restore-verify.sh   # also prove a known order is back
#
# The target is a throwaway mysql:8.4 pod in its own namespace (opsflow-restore-test) on emptyDir storage.
# PROD (namespace opsflow-prod) is only read from S3's copy, never touched. The namespace is deleted at
# the end (KEEP=1 keeps it for inspection). Prints PASS/FAIL per check and the measured restore time.
set -euo pipefail
NS="${NS:-opsflow-restore-test}"
REGION="${AWS_REGION:-ap-southeast-2}"
BUCKET="${BACKUP_BUCKET:-opsflow-ahnaf-backup-1130}"
export KUBECONFIG="${KUBECONFIG:-/etc/rancher/k3s/k3s.yaml}"
TMP=$(mktemp -d)

cleanup() {
  rm -rf "$TMP"
  if [ "${KEEP:-0}" != 1 ]; then kubectl delete ns "$NS" --wait=false >/dev/null 2>&1 || true; fi
}
trap cleanup EXIT

if [ -n "${MARKER_ORDER_CODE:-}" ] && ! [[ "$MARKER_ORDER_CODE" =~ ^[A-Za-z0-9-]+$ ]]; then
  echo "MARKER_ORDER_CODE may only contain letters, digits and '-'" >&2; exit 2
fi

T0=$(date +%s)
if [ -z "${KEY:-}" ]; then
  aws s3 cp "s3://${BUCKET}/opsflow/latest.json" "$TMP/latest.json" --region "$REGION" --only-show-errors
  KEY=$(jq -r .key "$TMP/latest.json")
fi
MANIFEST_KEY="${KEY%.sql.gz}.manifest.json"
echo "Backup:  s3://${BUCKET}/${KEY}"
aws s3 cp "s3://${BUCKET}/${KEY}" "$TMP/dump.sql.gz" --region "$REGION" --only-show-errors
aws s3 cp "s3://${BUCKET}/${MANIFEST_KEY}" "$TMP/manifest.json" --region "$REGION" --only-show-errors

FAIL=0
check() { if [ "$2" = ok ]; then echo "PASS  $1"; else echo "FAIL  $1  ($2)"; FAIL=1; fi; }

SHA=$(sha256sum "$TMP/dump.sql.gz" | cut -d' ' -f1)
check "sha256 matches manifest" "$([ "$SHA" = "$(jq -r .sha256 "$TMP/manifest.json")" ] && echo ok || echo "got $SHA")"

echo "Target:  namespace $NS, throwaway mysql:8.4 pod (emptyDir)"
kubectl delete ns "$NS" --ignore-not-found --wait=true >/dev/null
kubectl create ns "$NS" >/dev/null
kubectl label ns "$NS" team=ahnaf purpose=restore-test >/dev/null
kubectl -n "$NS" create secret generic restore-root --from-literal=password="$(openssl rand -hex 16)" >/dev/null
kubectl apply -f - >/dev/null <<YAML
apiVersion: v1
kind: Pod
metadata:
  name: mysql-restore
  namespace: ${NS}
  labels: { app: opsflow-mysql-restore, team: ahnaf, env: restore-test }
spec:
  restartPolicy: Never
  containers:
    - name: mysql
      image: mysql:8.4
      imagePullPolicy: IfNotPresent
      env:
        - name: MYSQL_ROOT_PASSWORD
          valueFrom: { secretKeyRef: { name: restore-root, key: password } }
      resources:
        requests: { cpu: 100m, memory: 256Mi }
        limits: { cpu: 500m, memory: 768Mi }
      readinessProbe:
        exec: { command: ["mysqladmin", "ping", "-h", "127.0.0.1"] }
        periodSeconds: 5
      volumeMounts:
        - { name: data, mountPath: /var/lib/mysql }
  volumes:
    - name: data
      emptyDir: { sizeLimit: 2Gi }
YAML
kubectl -n "$NS" wait --for=condition=Ready pod/mysql-restore --timeout=300s >/dev/null

in_target() { kubectl -n "$NS" exec -i mysql-restore -c mysql -- sh -c "$1"; }

T1=$(date +%s)
gzip -dc "$TMP/dump.sql.gz" | in_target 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql -uroot'
LOAD_SECONDS=$(( $(date +%s) - T1 ))

COUNT_SQL="SELECT JSON_OBJECT(
  'products',     (SELECT COUNT(*) FROM opsflow.products),
  'orders',       (SELECT COUNT(*) FROM opsflow.orders),
  'order_items',  (SELECT COUNT(*) FROM opsflow.order_items),
  'order_events', (SELECT COUNT(*) FROM opsflow.order_events),
  'max_order_id', (SELECT COALESCE(MAX(id),0) FROM opsflow.orders))"
RESTORED=$(in_target "MYSQL_PWD=\"\$MYSQL_ROOT_PASSWORD\" mysql -uroot -N -B -e \"$COUNT_SQL\"")

# Exact match when the dump saw no writes; otherwise each count must lie between before and after.
for k in products orders order_items order_events max_order_id; do
  got=$(jq -r ".$k" <<<"$RESTORED")
  lo=$(jq -r ".counts_before.$k" "$TMP/manifest.json")
  hi=$(jq -r ".counts_after.$k" "$TMP/manifest.json")
  if [ "$lo" -gt "$hi" ]; then t=$lo; lo=$hi; hi=$t; fi
  check "$(printf '%-13s restored=%s backup=%s' "$k" "$got" "$hi")" \
    "$([ "$got" -ge "$lo" ] && [ "$got" -le "$hi" ] && echo ok || echo "expected $lo..$hi")"
done

if [ -n "${MARKER_ORDER_CODE:-}" ]; then
  n=$(in_target "MYSQL_PWD=\"\$MYSQL_ROOT_PASSWORD\" mysql -uroot -N -B -e \
    \"SELECT COUNT(*) FROM opsflow.orders WHERE order_code='${MARKER_ORDER_CODE}'\"")
  check "marker order ${MARKER_ORDER_CODE} present" "$([ "$n" = 1 ] && echo ok || echo "found $n")"
fi

echo
echo "Backup taken (UTC):   $(jq -r .created_utc "$TMP/manifest.json")"
echo "Load time:            ${LOAD_SECONDS}s"
echo "Total restore time:   $(( $(date +%s) - T0 ))s (download + new MySQL + load + checks)"
if [ "$FAIL" = 0 ]; then echo "RESULT: PASS"; else echo "RESULT: FAIL"; exit 1; fi
