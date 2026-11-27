set -uo pipefail

NS=opsflow-dev
DEPLOY=opsflow-backend
ALERT=OpsflowBackendDown
PROD_ALERT=ProdBackendDown
PROM=http://127.0.0.1:30090
AM=http://127.0.0.1:30093
DEV_NODE=opsflow-dev
DEV_API=https://127.0.0.1:6443
cd "$(dirname "$0")/../.."
PROD_IP="${PROD_IP:-$(grep -oE '[0-9]+(\.[0-9]+){3}:30080' k8s/monitoring/prometheus.yml | head -1 | cut -d: -f1)}"

utc()   { date -u +%H:%M:%S; }
local_t(){ TZ=Asia/Dhaka date +%H:%M:%S; }
events=()
mark()  { events+=("$(printf '%-44s %s UTC   %s (+06)' "$1" "$(utc)" "$(local_t)")"); echo "  [$(utc) UTC] $1"; }
fail()  { echo "  FAIL  $*"; exit 1; }

alert_state() {
  curl -fsS "$PROM/api/v1/alerts" \
    | jq -r --arg a "${1:-$ALERT}" '[.data.alerts[] | select(.labels.alertname==$a) | .state] | first // "none"'
}
prod_ready() { curl -fsS --max-time 10 -o /dev/null "http://$PROD_IP:30080/health/ready"; }
prod_seen_down=false
watch_prod() {
  prod_ready || prod_seen_down=true
  [ "$(alert_state "$PROD_ALERT")" = "none" ] || prod_seen_down=true
}
am_active() {
  curl -fsS "$AM/api/v2/alerts?active=true" | jq --arg a "$ALERT" '[.[] | select(.labels.alertname==$a)] | length'
}
emails_sent() {
  curl -fsS "$AM/metrics" \
    | awk '/^alertmanager_notifications_total\{.*integration="email"/ {s+=$NF} END {print s+0}'
}
emails_failed() {
  curl -fsS "$AM/metrics" \
    | awk '/^alertmanager_notifications_failed_total\{.*integration="email"/ {s+=$NF} END {print s+0}'
}
wait_for() {
  local what="$1" cond="$2" timeout="$3" t=0
  until eval "$cond"; do
    [ "$t" -ge "$timeout" ] && fail "timed out after ${timeout}s waiting for: $what"
    watch_prod
    sleep 5; t=$((t + 5))
  done
}

echo "== Pre-checks ($(utc) UTC)"
command -v jq >/dev/null || fail "jq not installed"
api="$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')"
nodes="$(kubectl get nodes -o jsonpath='{.items[*].metadata.name}')"
[ "$api" = "$DEV_API" ] || fail "kubectl points to $api, not the DEV cluster $DEV_API: stopping"
[ "$nodes" = "$DEV_NODE" ] || fail "cluster nodes are '$nodes', not '$DEV_NODE': this is not DEV, stopping"
kubectl get ns opsflow-prod >/dev/null 2>&1 && fail "namespace opsflow-prod exists in this cluster: this is not DEV, stopping"
kubectl get ns "$NS" >/dev/null 2>&1 || fail "namespace $NS not found: run this in the DEV VM"
echo "  kubectl -> $api, node $nodes (DEV). PROD is only read over HTTP: http://$PROD_IP:30080"
prod_ready || fail "PROD backend not ready before the test (http://$PROD_IP:30080/health/ready): not starting"
[ "$(alert_state "$PROD_ALERT")" = "none" ] || fail "$PROD_ALERT is already active: not starting"
curl -fsS "$PROM/-/ready" >/dev/null || fail "Prometheus not ready at $PROM"
curl -fsS "$AM/-/ready" >/dev/null || fail "Alertmanager not ready at $AM"
kubectl -n monitoring get secret alertmanager-smtp >/dev/null 2>&1 || fail "secret alertmanager-smtp missing: run scripts/monitoring/deploy.sh"
REPLICAS="$(kubectl -n "$NS" get deploy "$DEPLOY" -o jsonpath='{.spec.replicas}')" || fail "deployment $NS/$DEPLOY not found"
[ "${REPLICAS:-0}" -ge 1 ] || fail "$DEPLOY already has 0 replicas; scale it up first"
[ "$(alert_state)" = "none" ] || fail "$ALERT is already pending/firing; fix the backend first"
sent0="$(emails_sent)"; failed0="$(emails_failed)"
echo "  $NS/$DEPLOY replicas: $REPLICAS   e-mails sent so far: $sent0"

restore() {
  if [ "$(kubectl -n "$NS" get deploy "$DEPLOY" -o jsonpath='{.spec.replicas}')" != "$REPLICAS" ]; then
    echo "  restoring $DEPLOY to $REPLICAS replicas"
    kubectl -n "$NS" scale deploy/"$DEPLOY" --replicas="$REPLICAS" >/dev/null
  fi
}
trap restore EXIT
trap 'echo; echo "  interrupted"; exit 130' INT TERM

echo
echo "== The DEV backend goes down in 5 seconds (Ctrl+C to cancel)"
sleep 5

echo "== Test ($(utc) UTC)"
kubectl -n "$NS" scale deploy/"$DEPLOY" --replicas=0 >/dev/null
mark "backend scaled to 0 (outage starts)"
kubectl -n "$NS" wait --for=delete pod -l app="$DEPLOY" --timeout=120s >/dev/null 2>&1
mark "last backend pod gone"

wait_for "alert pending"  '[ "$(alert_state)" != "none" ]' 180
mark "$ALERT pending in Prometheus"
wait_for "alert firing"   '[ "$(alert_state)" = "firing" ]' 180
mark "$ALERT firing in Prometheus"
wait_for "alert in Alertmanager" '[ "$(am_active)" -ge 1 ]' 120
mark "$ALERT received by Alertmanager"
wait_for "firing e-mail sent" '[ "$(emails_sent)" -gt "$sent0" ]' 180
mark "firing e-mail sent (check Mailtrap)"
sent1="$(emails_sent)"

kubectl -n "$NS" scale deploy/"$DEPLOY" --replicas="$REPLICAS" >/dev/null
mark "backend scaled back to $REPLICAS"
kubectl -n "$NS" rollout status deploy/"$DEPLOY" --timeout=180s >/dev/null || fail "backend did not become ready"
mark "backend ready (outage ends)"

wait_for "alert cleared in Prometheus" '[ "$(alert_state)" = "none" ]' 180
mark "$ALERT resolved in Prometheus"
wait_for "alert cleared in Alertmanager" '[ "$(am_active)" -eq 0 ]' 360
mark "$ALERT resolved in Alertmanager"
wait_for "resolved e-mail sent" '[ "$(emails_sent)" -gt "$sent1" ]' 420
mark "resolved e-mail sent (check Mailtrap)"

failed1="$(emails_failed)"
echo
echo "== Timeline: $ALERT, $NS/$DEPLOY ($(date -u +%Y-%m-%d))"
printf '%s\n' "${events[@]}"
echo
echo "   e-mails sent during the test: $(( $(emails_sent) - sent0 ))   failed: $(( failed1 - failed0 ))"
watch_prod
if $prod_seen_down; then
  echo "   PROD: NOT OK, /health/ready failed or $PROD_ALERT was active during the test"
else
  echo "   PROD: up for the whole test (/health/ready 200 at every check, $PROD_ALERT never active)"
fi
kubectl -n "$NS" get deploy "$DEPLOY"
$prod_seen_down && fail "PROD was not healthy during the test"
[ "$(( failed1 - failed0 ))" -eq 0 ] || fail "Alertmanager reported failed e-mails: kubectl -n monitoring logs deploy/alertmanager"
echo "== PASS"
