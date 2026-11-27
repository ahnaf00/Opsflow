#!/usr/bin/env bash
# Hands-on practice on DEV (handbook 3 / 12.4): roll back a bad release, optionally back up and restore MySQL.
# Run INSIDE the DEV VM:   bash practice-rollback-restore.sh "Safayet Ullah Neyam"            (rollback only)
#                          bash practice-rollback-restore.sh "Safayet Ullah Neyam" --restore  (rollback + restore)
# Everything is logged to ~/practice-<date>-<time>.log and a Redmine-ready summary is printed at the end.
# DEV only. DEV ends in the same state it started in. Do not commit the log or the SQL dump.
set -uo pipefail
WHO="${1:?usage: practice-rollback-restore.sh \"Your Name\" [--restore]}"
DO_RESTORE="${2:-}"
NS=opsflow-dev
DEPLOY=opsflow-backend
export KUBECONFIG="${KUBECONFIG:-/etc/rancher/k3s/k3s.yaml}"
STAMP=$(date -u +%Y%m%d-%H%M%S)
LOG="$HOME/practice-$STAMP.log"
exec > >(tee -a "$LOG") 2>&1

now()  { date -u +%T; }
secs() { date -u +%s; }
step() { echo; echo "=== $* ($(now) UTC)"; }

echo "Hands-on practice on DEV, $(date -u +%F) (UTC), $WHO"

# ---------------- Part A: roll back a bad release ----------------
step "A0 current (good) release"
CONTAINER=$(kubectl -n $NS get deploy $DEPLOY -o jsonpath='{.spec.template.spec.containers[0].name}')
GOOD_IMAGE=$(kubectl -n $NS get deploy $DEPLOY -o jsonpath='{.spec.template.spec.containers[0].image}')
echo "container=$CONTAINER image=$GOOD_IMAGE"
kubectl -n $NS rollout history deploy/$DEPLOY

step "A1 bad release: image $DEPLOY:bad-release (does not exist)"
T_BAD=$(now)
kubectl -n $NS set image deploy/$DEPLOY "$CONTAINER=$DEPLOY:bad-release"

step "A2 new pod fails, old pod keeps serving"
BAD_STATUS=""
for i in $(seq 1 12); do
  BAD_STATUS=$(kubectl -n $NS get pods -l app=$DEPLOY \
    -o jsonpath='{range .items[*]}{.status.containerStatuses[0].state.waiting.reason}{"\n"}{end}' | grep -v '^$' | head -n1)
  [ -n "$BAD_STATUS" ] && [ "$BAD_STATUS" != "ContainerCreating" ] && break
  sleep 5
done
kubectl -n $NS get pods -l app=$DEPLOY
HEALTH=$(curl -s http://127.0.0.1:30080/health/ready)
echo "/health/ready: $HEALTH"

step "A3 rollout undo"
T_UNDO=$(now); S_UNDO=$(secs)
kubectl -n $NS rollout undo deploy/$DEPLOY
kubectl -n $NS rollout status deploy/$DEPLOY --timeout=180s
T_DONE=$(now); S_DONE=$(secs)
RB_SECS=$((S_DONE - S_UNDO))

step "A4 check: image back to the good release, pods ready"
AFTER_IMAGE=$(kubectl -n $NS get deploy $DEPLOY -o jsonpath='{.spec.template.spec.containers[0].image}')
kubectl -n $NS get pods -l app=$DEPLOY
curl -s http://127.0.0.1:30080/api/version; echo
if [ "$AFTER_IMAGE" = "$GOOD_IMAGE" ]; then RB_RESULT="image back to $AFTER_IMAGE"; else RB_RESULT="WARNING image is $AFTER_IMAGE, expected $GOOD_IMAGE"; fi
echo "$RB_RESULT"

# ---------------- Part B: back up and restore MySQL (optional) ----------------
if [ "$DO_RESTORE" = "--restore" ]; then
  P='mysql -N -uroot -p"$MYSQL_ROOT_PASSWORD" opsflow'
  counts() {
    kubectl -n $NS exec mysql-0 -- sh -c "$P -e 'select count(*) from products; select count(*) from orders; select count(*) from order_items'" 2>/dev/null | tr '\n' ' '
  }
  DUMP="$HOME/opsflow-dev-backup-$STAMP.sql"

  step "B1 counts before (products orders order_items)"
  BEFORE=$(counts); echo "$BEFORE"

  step "B2 backup"
  T_BACKUP=$(now)
  kubectl -n $NS exec mysql-0 -- sh -c 'mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" --single-transaction opsflow' 2>/dev/null > "$DUMP"
  BYTES=$(stat -c %s "$DUMP"); echo "$DUMP $BYTES bytes"

  step "B3 simulate data loss"
  kubectl -n $NS exec mysql-0 -- sh -c "$P -e 'delete from order_items; delete from orders'" 2>/dev/null
  LOST=$(kubectl -n $NS exec mysql-0 -- sh -c "$P -e 'select count(*) from orders'" 2>/dev/null); echo "orders=$LOST"

  step "B4 restore"
  T_RS=$(now); S_RS=$(secs)
  kubectl -n $NS exec -i mysql-0 -- sh -c "$P" < "$DUMP" 2>/dev/null
  T_RE=$(now); S_RE=$(secs)

  step "B5 counts after (must equal B1)"
  AFTER=$(counts); echo "$AFTER"
  if [ "$AFTER" = "$BEFORE" ]; then RS_RESULT="matches before"; else RS_RESULT="WARNING does not match before"; fi
  echo "$RS_RESULT"
  curl -s http://127.0.0.1:30080/api/orders | head -c 300; echo
fi

# ---------------- Summary for Redmine ----------------
echo
echo "================ Redmine note ================"
echo "Hands-on practice on DEV, $(date -u +%F) (UTC), $WHO"
echo "Rollback"
echo "- $T_BAD bad release: image $DEPLOY:bad-release -> new pod ${BAD_STATUS:-not started}"
echo "- Old pod kept serving: /health/ready $HEALTH"
echo "- $T_UNDO rollout undo -> $T_DONE rolled out (${RB_SECS} s), $RB_RESULT"
if [ "$DO_RESTORE" = "--restore" ]; then
  set -- $BEFORE; B_P=$1 B_O=$2 B_I=$3
  set -- $AFTER;  A_P=${1:-?} A_O=${2:-?} A_I=${3:-?}
  echo "Backup + restore"
  echo "- $T_BACKUP backup taken, $BYTES bytes. Before: products $B_P, orders $B_O, order_items $B_I"
  echo "- Data loss simulated: orders = $LOST"
  echo "- $T_RS -> $T_RE restore ($((S_RE - S_RS)) s)"
  echo "- After restore: products $A_P, orders $A_O, order_items $A_I ($RS_RESULT)"
fi
echo "Full log: $LOG"
