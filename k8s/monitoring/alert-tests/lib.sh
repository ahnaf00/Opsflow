#!/usr/bin/env bash
# Shared helpers for the alert tests in scripts/monitoring/alert-tests/. Sourced by every NN-*.sh script.
# Run the tests INSIDE the DEV VM (vagrant ssh), after the new alert-rules.yml is deployed
# (bash scripts/monitoring/deploy.sh). Every run is logged to ~/alert-tests/<test>-<time>.log
#
# Two kinds of test:
#   live  (DEV)  : the script really breaks something in opsflow-dev, waits for Prometheus to fire the alert,
#                  restores DEV and waits for the alert to resolve. DEV is put back as it was, even on Ctrl+C.
#   unit  (PROD) : PROD is never touched. promtool (inside the running Prometheus pod) evaluates the DEPLOYED
#                  rule file against made-up PROD data and checks the alert fires, with the exact labels and text.
set -uo pipefail

PROD_IP="${PROD_HOST:-$(cat /etc/opsflow/prod-host 2>/dev/null || echo 127.0.0.1)}"   # written by scripts/practice/sync.sh
PROM="${PROM:-http://127.0.0.1:30090}"
export KUBECONFIG="${KUBECONFIG:-/etc/rancher/k3s/k3s.yaml}"
TEST_NAME="$(basename "$0" .sh)"
mkdir -p "$HOME/alert-tests"
LOG="$HOME/alert-tests/$TEST_NAME-$(date -u +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$LOG") 2>&1

now()  { date -u +%T; }
step() { echo; echo "=== $* ($(now) UTC)"; }

need() {
  for c in kubectl curl jq; do command -v "$c" >/dev/null || { echo "ERROR: $c is missing"; exit 2; }; done
  curl -fsS "$PROM/-/ready" >/dev/null || { echo "ERROR: Prometheus not reachable at $PROM"; exit 2; }
}

# alert_state <alertname> [namespace-or-env]  ->  inactive | pending | firing
alert_state() {
  curl -fsS "$PROM/api/v1/alerts" | jq -r --arg n "$1" --arg f "${2:-}" '
    [.data.alerts[] | select(.labels.alertname == $n)
                    | select($f == "" or .labels.namespace == $f or .labels.env == $f) | .state]
    | if length == 0 then "inactive" elif any(. == "firing") then "firing" else "pending" end'
}

# rule_exists <alertname>: stop early if the new rules are not deployed yet
rule_exists() {
  curl -fsS "$PROM/api/v1/rules?type=alert" | jq -e --arg n "$1" '[.data.groups[].rules[] | select(.name == $n)] | length > 0' >/dev/null \
    || { echo "ERROR: rule $1 is not loaded in Prometheus. Deploy alert-rules.yml first (bash scripts/monitoring/deploy.sh)."; exit 2; }
}

# wait_state <alertname> <state> <timeout-seconds> [namespace-or-env]
wait_state() {
  local name=$1 want=$2 timeout=$3 filter=${4:-} start s
  start=$(date +%s)
  echo "waiting up to ${timeout}s for $name to be '$want'..."
  while :; do
    s=$(alert_state "$name" "$filter")
    printf '  %s +%3ss  %s\n' "$(now)" "$(( $(date +%s) - start ))" "$s"
    [ "$s" = "$want" ] && { echo "OK: $name is $want after $(( $(date +%s) - start ))s"; return 0; }
    [ $(( $(date +%s) - start )) -ge "$timeout" ] && { echo "TIMEOUT: $name still '$s' after ${timeout}s"; return 1; }
    sleep 10
  done
}

# unit_test <alertname> <test-yaml-file>: runs promtool inside the Prometheus pod against the deployed rules
unit_test() {
  local name=$1 file=$2 dir=/prometheus/alert-unit-tests rc
  rule_exists "$name"
  step "Unit test for $name (promtool, deployed rules, made-up PROD data; PROD is not touched)"
  kubectl -n monitoring exec -i deploy/prometheus -- sh -c "mkdir -p $dir && cat > $dir/$TEST_NAME.yml" < <(sed "s/PROD_HOST/$PROD_IP/g" "$file")
  kubectl -n monitoring exec deploy/prometheus -- promtool test rules "$dir/$TEST_NAME.yml"; rc=$?
  kubectl -n monitoring exec deploy/prometheus -- rm -f "$dir/$TEST_NAME.yml" >/dev/null 2>&1 || true
  echo
  if [ $rc -eq 0 ]; then echo "RESULT: PASS  $name fires as designed (and not when healthy)"; else echo "RESULT: FAIL  $name (see promtool output above)"; fi
  echo "Log: $LOG"
  return $rc
}

result() {   # result <alertname> <fired:0/1> <resolved:0/1>
  echo
  if [ "$2" = 0 ] && [ "$3" = 0 ]; then echo "RESULT: PASS  $1 fired and resolved"
  elif [ "$2" = 0 ]; then echo "RESULT: PARTIAL  $1 fired; not yet resolved when the script stopped waiting"
  else echo "RESULT: FAIL  $1 did not fire in time"; fi
  echo "Check the Mailtrap inbox for the FIRING and RESOLVED emails. Log: $LOG"
}
