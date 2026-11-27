#!/usr/bin/env bash
# D5-04.1 Resilience tests on PROD: measure RTO and RPO for one failure at a time.
# Runs on the LAPTOP (Git Bash) or in the DEV VM, from the office network (PROD accepts 119.148.18.62/32 only):
#   bash scripts/resilience/rto-test.sh pod-kill     # delete one of the two backend pods
#   bash scripts/resilience/rto-test.sh db-restart   # delete mysql-0; the StatefulSet recreates it on the same volume
#   bash scripts/resilience/rto-test.sh reboot       # reboot the PROD node (what the CloudWatch reboot alarm does)
# Env: PROD_HOST (default: terraform output node_public_ip) · SSH_KEY (default ~/.ssh/nexora-sirius-prod)
#      INTERVAL seconds between probes (default 1) · TIMEOUT seconds to wait for recovery (default 900)
#
# How it measures, from the user's side:
# - A prober calls http://PROD_HOST:30080/health/ready every INTERVAL s (frontend NodePort -> backend -> MySQL)
#   and logs "epoch_ms http_code". Only HTTP 200 counts as up, so a backend without its database is down.
# - RTO     = failure injected -> first 200 after the last failed probe (0 s if no probe failed).
# - Outage  = first failed probe -> recovered.
# - RPO     = data lost: row counts and the highest order id before the failure and after recovery.
# Announce it in the team chat before running (A-18). Prints a row for docs/resilience-test-record.md.
# The probe log (resilience-<scenario>-<time>.log, git-ignored) is the evidence; keep it with the record.

set -euo pipefail
SCENARIO="${1:?usage: rto-test.sh pod-kill|db-restart|reboot}"
case "$SCENARIO" in pod-kill|db-restart|reboot) ;; *) echo "unknown scenario: $SCENARIO" >&2; exit 2 ;; esac
cd "$(dirname "$0")/../.."

PROD_HOST="${PROD_HOST:-$(terraform -chdir=terraform output -raw node_public_ip)}"
SSH_KEY="${SSH_KEY:-$HOME/.ssh/nexora-sirius-prod}"
INTERVAL="${INTERVAL:-1}"
TIMEOUT="${TIMEOUT:-900}"
URL="http://${PROD_HOST}:30080/health/ready"
STAMP=$(date -u +%Y%m%dT%H%M%SZ)
LOG="./resilience-${SCENARIO}-${STAMP}.log"

now_ms() { date +%s%3N; }
hms()    { date -u -d "@$(( $1 / 1000 ))" +%H:%M:%S; }
secs()   { awk -v a="$1" -v b="$2" 'BEGIN { printf "%.1f", (a - b) / 1000 }'; }
node()   { ssh -i "$SSH_KEY" -o BatchMode=yes -o ConnectTimeout=5 "ubuntu@$PROD_HOST" "$@"; }

# "products orders order_items max_order_id" from PROD MySQL (password read inside the pod, never printed)
counts() {
  node 'sudo bash -s' <<'REMOTE'
k3s kubectl -n opsflow-prod exec mysql-0 -c mysql -- sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot -N -B -e "
  SELECT COUNT(*) FROM opsflow.products; SELECT COUNT(*) FROM opsflow.orders;
  SELECT COUNT(*) FROM opsflow.order_items; SELECT COALESCE(MAX(id),0) FROM opsflow.orders"' | paste -sd' '
REMOTE
}

# Probes since the failure: "total failed trailing_ok first_fail_ms last_fail_ms recovered_ms"
stats() {
  awk -v t0="$INJECT" '$1 >= t0 {
      n++
      if ($2 == "200") { trail++; if (lf && !rec) rec = $1 }
      else             { f++; trail = 0; lf = $1; rec = 0; if (!ff) ff = $1 }
    } END { printf "%d %d %d %d %d %d\n", n, f, trail, ff, lf, rec }' "$LOG"
}

echo "== Scenario $SCENARIO on PROD $PROD_HOST, probe $URL every ${INTERVAL}s, log $LOG"
code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$URL" || true)
[ "$code" = 200 ] || { echo "PROD is not ready before the test (HTTP $code): not starting" >&2; exit 1; }
BEFORE=$(counts)
echo "Before:  products orders order_items max_order_id = $BEFORE"

( while :; do
    c=$(curl -s -o /dev/null -w '%{http_code}' --max-time 2 "$URL" || true)
    echo "$(now_ms) ${c:-000}" >> "$LOG"
    sleep "$INTERVAL"
  done ) &
PROBER=$!
trap 'kill "$PROBER" 2>/dev/null || true' EXIT
sleep 5    # a few good probes before the failure

INJECT=$(now_ms)
case "$SCENARIO" in
  pod-kill)
    VICTIM=$(node "sudo k3s kubectl -n opsflow-prod get pods -l app=opsflow-backend -o jsonpath='{.items[0].metadata.name}'")
    echo "== $(hms "$INJECT") UTC  failure: delete backend pod $VICTIM"
    node "sudo k3s kubectl -n opsflow-prod delete pod $VICTIM --wait=false" >/dev/null
    # Replaced = two Ready backend pods again, neither of them the deleted one
    until [ "$(node "sudo k3s kubectl -n opsflow-prod get pods -l app=opsflow-backend \
             -o jsonpath='{range .items[*]}{.metadata.name}={.status.containerStatuses[0].ready}{\"\\n\"}{end}'" \
             | grep -v "^$VICTIM=" | grep -c '=true$')" -ge 2 ]; do
      [ $(( ($(now_ms) - INJECT) / 1000 )) -lt "$TIMEOUT" ] || { echo "TIMEOUT waiting for the new pod" >&2; exit 1; }
      sleep 2
    done
    echo "== $(hms "$(now_ms)") UTC  replacement pod Ready ($(secs "$(now_ms)" "$INJECT") s)"
    ;;
  db-restart)
    echo "== $(hms "$INJECT") UTC  failure: delete pod mysql-0"
    node 'sudo k3s kubectl -n opsflow-prod delete pod mysql-0 --wait=true' >/dev/null
    until node 'sudo k3s kubectl -n opsflow-prod wait --for=condition=Ready pod/mysql-0 --timeout=5s' >/dev/null 2>&1; do
      [ $(( ($(now_ms) - INJECT) / 1000 )) -lt "$TIMEOUT" ] || { echo "TIMEOUT waiting for mysql-0" >&2; exit 1; }
      sleep 2
    done
    echo "== $(hms "$(now_ms)") UTC  mysql-0 Ready again ($(secs "$(now_ms)" "$INJECT") s)"
    ;;
  reboot)
    BOOT_BEFORE=$(node 'uptime -s')
    echo "== $(hms "$INJECT") UTC  failure: reboot the node (booted $BOOT_BEFORE)"
    node 'sudo systemctl reboot' >/dev/null 2>&1 || true
    ;;
esac

# Recovered = 10 good probes in a row after the failure. A reboot must have caused at least one failed probe.
while :; do
  read -r N F TRAIL FF LF REC < <(stats)
  if [ "$TRAIL" -ge 10 ] && { [ "$F" -gt 0 ] || [ "$SCENARIO" != reboot ]; }; then break; fi
  [ $(( ($(now_ms) - INJECT) / 1000 )) -lt "$TIMEOUT" ] || { echo "TIMEOUT: not recovered after ${TIMEOUT}s" >&2; exit 1; }
  sleep 2
done
kill "$PROBER" 2>/dev/null || true

if [ "$SCENARIO" = reboot ]; then
  until BOOT_AFTER=$(node 'uptime -s' 2>/dev/null); do sleep 3; done
  [ "$BOOT_AFTER" != "$BOOT_BEFORE" ] || { echo "The node did not reboot (boot time unchanged)" >&2; exit 1; }
  echo "Node booted again at $BOOT_AFTER"
fi
until AFTER=$(counts 2>/dev/null) && [ -n "$AFTER" ]; do sleep 3; done
RESTARTS=$(node "sudo k3s kubectl -n opsflow-prod get pods -o jsonpath='{range .items[*]}{.metadata.name}={.status.containerStatuses[0].restartCount} {end}'")

if [ "$F" -gt 0 ]; then
  RTO=$(secs "$REC" "$INJECT"); OUTAGE=$(secs "$REC" "$FF"); FIRST_FAIL=$(hms "$FF"); RECOVERED=$(hms "$REC")
else
  RTO=0; OUTAGE=0; FIRST_FAIL="none"; RECOVERED="no outage"
fi

# Data lost = any count or the highest order id lower after the failure than before it
read -r BP BO BI BM <<<"$BEFORE"; read -r AP AO AI AM <<<"$AFTER"
if [ "$AP" -ge "$BP" ] && [ "$AO" -ge "$BO" ] && [ "$AI" -ge "$BI" ] && [ "$AM" -ge "$BM" ]; then
  LOST="none (RPO 0)"
else
  LOST="orders $((BO - AO)), order_items $((BI - AI)), products $((BP - AP))"
fi

echo
echo "After:   products orders order_items max_order_id = $AFTER"
echo "Restarts: $RESTARTS"
echo "Probes:  $N after the failure, $F failed (log $LOG)"
echo "RTO:     ${RTO} s   (failure $(hms "$INJECT") -> recovered $RECOVERED UTC)"
echo "Outage:  ${OUTAGE} s   (first failed probe $FIRST_FAIL)"
echo "RPO:     data lost: $LOST"
echo
echo "Row for docs/resilience-test-record.md:"
echo "| $(date -u +'%d %b') | $SCENARIO | $(hms "$INJECT") | $FIRST_FAIL | $RECOVERED | **${RTO} s** | ${OUTAGE} s | $F of $N | $BEFORE -> $AFTER | $LOST |"
