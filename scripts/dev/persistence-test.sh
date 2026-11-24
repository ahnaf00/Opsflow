#!/usr/bin/env bash
# D2-03.3 Persistence test: create an order, delete the MySQL pod, confirm the order survives.
# Run inside the DEV VM (needs kubectl, curl, jq). Prints before/after evidence for Redmine.
set -euo pipefail
NS="${NS:-opsflow-dev}"
BASE="${BASE:-http://127.0.0.1:30080}"

echo "== BEFORE: create an order through the frontend =="
RESP=$(curl -sf -X POST "$BASE/api/orders" -H 'Content-Type: application/json' \
  -d '{"customerName":"Persistence Test","customerEmail":"persist@example.test","items":[{"productId":3,"quantity":1}]}')
echo "$RESP"
CODE=$(echo "$RESP" | jq -r .orderCode)
ID=$(echo "$RESP" | jq -r .id)
echo "order $CODE (id $ID) created"
echo "-- present before restart:"
# GET /api/orders/:id returns {"order": {...}, "items": [...], ...}
curl -sf "$BASE/api/orders/$ID" | jq '.order | {id, orderCode, customerName, status}'

echo; echo "== Delete the MySQL pod =="
kubectl -n "$NS" get pod mysql-0 -o wide
kubectl -n "$NS" get pvc
OLD_UID=$(kubectl -n "$NS" get pod mysql-0 -o jsonpath='{.metadata.uid}')
kubectl -n "$NS" delete pod mysql-0
echo "waiting for the StatefulSet to recreate it ..."
# "kubectl wait" fails at once if the new pod does not exist yet, so first wait for a
# mysql-0 with a different UID to appear.
for i in $(seq 1 60); do
  NEW_UID=$(kubectl -n "$NS" get pod mysql-0 -o jsonpath='{.metadata.uid}' 2>/dev/null || true)
  [ -n "$NEW_UID" ] && [ "$NEW_UID" != "$OLD_UID" ] && break
  sleep 2
done
kubectl -n "$NS" wait --for=condition=Ready pod/mysql-0 --timeout=300s
kubectl -n "$NS" get pod mysql-0 -o wide

echo; echo "== AFTER: is the order still there? =="
for i in $(seq 1 20); do curl -sf "$BASE/health/ready" >/dev/null && break; sleep 3; done
curl -sf "$BASE/health/ready"; echo
FOUND=$(curl -sf "$BASE/api/orders/$ID" | jq -r .order.orderCode)
curl -sf "$BASE/api/orders/$ID" | jq '.order | {id, orderCode, customerName, status}'
if [ "$FOUND" = "$CODE" ]; then echo "PASS: order $CODE survived the MySQL pod restart"; else echo "FAIL: order missing"; exit 1; fi
