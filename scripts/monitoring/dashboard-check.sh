#!/usr/bin/env bash
# D5-01.1 (#658231) Prometheus targets, labelled metrics and the DEV vs PROD dashboard.
# Runs IN THE DEV VM, from the repo folder (/vagrant), on the office network (PROD allows only the office /32):
#   vagrant ssh -c "bash /vagrant/scripts/monitoring/dashboard-check.sh"
# Options:
#   --deploy       run scripts/monitoring/deploy.sh first (applies k8s/monitoring incl. the dashboard)
#   --no-traffic   do not send test requests to DEV and PROD
#   --requests N   test requests per environment (default 100)
# Needs: PROD released with k8s/prod/kube-state-metrics.yaml, and terraform applied with 30081 in monitoring_ports.
set -uo pipefail
cd "$(dirname "$0")/../.."

PROM=http://127.0.0.1:30090
GRAFANA=http://127.0.0.1:30300
DEV_APP=http://127.0.0.1:30080
DASH_FILE=k8s/monitoring/dashboards/opsflow-dev-vs-prod.json
DASH_UID=ahnaf-opsflow
OFFICE_IP="${OFFICE_IP:-$(cat /etc/opsflow/admin-ip 2>/dev/null || true)}"   # the /32 PROD accepts
EXPECTED_JOBS="prometheus opsflow-backend kubernetes-apiservers kubernetes-nodes kubernetes-cadvisor kube-state-metrics node-exporter prod-node prod-backend prod-kube-state-metrics"
PROD_IP="${PROD_IP:-$(cat /etc/opsflow/prod-host 2>/dev/null || true)}"   # written by scripts/practice/sync.sh

DEPLOY=false; TRAFFIC=true; REQUESTS=100
while [ $# -gt 0 ]; do
  case "$1" in
    --deploy) DEPLOY=true ;;
    --no-traffic) TRAFFIC=false ;;
    --requests) REQUESTS="${2:?--requests needs a number}"; shift ;;
    *) echo "unknown option: $1"; exit 2 ;;
  esac
  shift
done

passed=0; failed=0; warned=0
ok()   { echo "  PASS  $*"; passed=$((passed + 1)); }
bad()  { echo "  FAIL  $*"; failed=$((failed + 1)); }
warn() { echo "  WARN  $*"; warned=$((warned + 1)); }
check(){ if eval "$2"; then ok "$1"; else bad "$1"; [ -n "${3:-}" ] && echo "        hint: $3"; fi; }
step() { echo; echo "== $* ($(date -u +%H:%M:%SZ))"; }
q()      { curl -fsS "$PROM/api/v1/query" --data-urlencode "query=$1"; }
by_env() { q "$1" | jq -r '.data.result[] | "\(.metric.env // "-")\t\(.value[1])"' | sort; }
envs()   { q "$1" | jq -r '[.data.result[].metric.env] | unique | join(",")'; }

step "0. Pre-checks"
for bin in kubectl curl jq; do
  check "$bin installed" "command -v $bin >/dev/null"
done
check "PROD IP found in /etc/opsflow/prod-host ($PROD_IP)" "[ -n \"$PROD_IP\" ]"
egress="$(curl -fsS --max-time 10 https://checkip.amazonaws.com 2>/dev/null | tr -d '[:space:]')"
if [ "$egress" = "$OFFICE_IP" ]; then
  ok "egress IP is the office /32 ($egress)"
else
  warn "egress IP is '${egress:-unknown}', not $OFFICE_IP: the PROD targets will be down from this network"
fi

if $DEPLOY; then
  step "1. Deploy monitoring (scripts/monitoring/deploy.sh)"
  bash scripts/monitoring/deploy.sh || { echo "deploy.sh failed"; exit 1; }
else
  step "1. Deploy skipped (use --deploy to apply k8s/monitoring first)"
fi

step "2. PROD exporters reachable from this VM"
check "PROD node-exporter :9100"        "curl -fsS --max-time 10 http://$PROD_IP:9100/metrics >/dev/null" \
  "security group 9100 from the office /32 (terraform), node-exporter in opsflow-prod"
check "PROD backend :30080/metrics"     "curl -fsS --max-time 10 http://$PROD_IP:30080/metrics >/dev/null" \
  "PROD release done, security group 30080 from the office /32"
check "PROD kube-state-metrics :30081"  "curl -fsS --max-time 10 http://$PROD_IP:30081/metrics | grep -c kube_pod_container_status_restarts_total >/dev/null" \
  "monitoring_ports must include 30081 (terraform apply), and k8s/prod/kube-state-metrics.yaml must be applied on PROD"

step "3. Prometheus scrape targets"
targets="$(curl -fsS "$PROM/api/v1/targets")" || { bad "Prometheus API at $PROM not reachable"; targets='{"data":{"activeTargets":[]}}'; }
echo "$targets" | jq -r '.data.activeTargets[] | "        \(.labels.job)\t\(.labels.env)\t\(.health)\t\(.scrapeUrl)"' | sort
for job in $EXPECTED_JOBS; do
  check "job $job up" "[ \"\$(echo \"\$targets\" | jq -r --arg j $job '[.data.activeTargets[] | select(.labels.job==\$j and .health==\"up\")] | length')\" -ge 1 ]"
done
check "no target down" "[ \"\$(echo \"\$targets\" | jq '[.data.activeTargets[] | select(.health!=\"up\")] | length')\" -eq 0 ]"
check "every target has team=ahnaf and env" \
  "[ \"\$(echo \"\$targets\" | jq '[.data.activeTargets[] | select(.labels.team!=\"ahnaf\" or .labels.env==null)] | length')\" -eq 0 ]"

step "4. Labelled metrics for DEV and PROD"
restarts='sum by (env) (kube_pod_container_status_restarts_total{namespace=~"opsflow-(dev|prod)"})'
echo "        container restarts since pod start, by env:"
by_env "$restarts" | sed 's/^/          /'
check "pod restarts reported for dev and prod" "[ \"\$(envs '$restarts')\" = 'dev,prod' ]"
check "available replicas reported for dev and prod" \
  "[ \"\$(envs 'kube_deployment_status_replicas_available{namespace=~\"opsflow-(dev|prod)\"}')\" = 'dev,prod' ]"
check "node memory reported for dev and prod" "[ \"\$(envs 'node_memory_MemAvailable_bytes')\" = 'dev,prod' ]"
check "app request counter reported for dev and prod" "[ \"\$(envs 'opsflow_http_requests_total{team=\"ahnaf\"}')\" = 'dev,prod' ]"
check "PROD pods carry label_team=ahnaf, label_env=prod" \
  "[ \"\$(q 'kube_pod_labels{namespace=\"opsflow-prod\",label_team=\"ahnaf\",label_env=\"prod\"}' | jq '.data.result | length')\" -ge 1 ]"

if $TRAFFIC; then
  step "5. Test traffic: $REQUESTS requests to /api/products in DEV and in PROD"
  t_start="$(date -u +%H:%M:%SZ)"
  dev_ok=0; prod_ok=0
  for _ in $(seq 1 "$REQUESTS"); do
    curl -fsS --max-time 5 "$DEV_APP/api/products" >/dev/null 2>&1 && dev_ok=$((dev_ok + 1))
    curl -fsS --max-time 5 "http://$PROD_IP:30080/api/products" >/dev/null 2>&1 && prod_ok=$((prod_ok + 1))
  done
  t_end="$(date -u +%H:%M:%SZ)"
  echo "        $t_start - $t_end  DEV $dev_ok/$REQUESTS ok, PROD $prod_ok/$REQUESTS ok"
  check "all DEV requests answered"  "[ $dev_ok -eq $REQUESTS ]"
  check "all PROD requests answered" "[ $prod_ok -eq $REQUESTS ]"
  echo "  ... waiting 35s for the next scrape"; sleep 35
  echo "        request rate (req/s over 5m), by env:"
  by_env 'sum by (env) (rate(opsflow_http_requests_total[5m]))' | sed 's/^/          /'
else
  step "5. Test traffic skipped (--no-traffic)"
fi

step "6. Dashboard provisioned from git"
gpw="$(kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d)"
dash="$(curl -fsS -u "admin:$gpw" "$GRAFANA/api/dashboards/uid/$DASH_UID" 2>/dev/null || echo '{}')"
unset gpw
want_title="$(jq -r '.title' "$DASH_FILE")"
check "dashboard uid $DASH_UID exists" "echo \"\$dash\" | jq -e '.dashboard.uid' >/dev/null" \
  "run with --deploy, or check the grafana-dashboards ConfigMap and the Grafana pod log"
check "title is '$want_title'" "[ \"\$(echo \"\$dash\" | jq -r '.dashboard.title')\" = \"\$want_title\" ]"
check "provisioned (not created by hand)" "echo \"\$dash\" | jq -e '.meta.provisioned == true' >/dev/null"
check "in folder 'Nexora OpsFlow'" "[ \"\$(echo \"\$dash\" | jq -r '.meta.folderTitle')\" = 'Nexora OpsFlow' ]"
check "panels match $DASH_FILE" \
  "[ \"\$(echo \"\$dash\" | jq -c '[.dashboard.panels[].title]')\" = \"\$(jq -c '[.panels[].title]' \"\$DASH_FILE\")\" ]" \
  "Grafana reloads the file every 60s; re-run deploy.sh if the ConfigMap is old"

step "7. Every panel query returns data"
while IFS=$'\t' read -r title expr; do
  n="$(q "$expr" | jq '.data.result | length' 2>/dev/null || echo 0)"
  if [ "${n:-0}" -ge 1 ]; then ok "$title ($n series)"; else warn "$title returns no data yet"; fi
done < <(jq -r '.panels[] | select(.targets) | .title as $t | .targets[] | "\($t)\t\(.expr)"' "$DASH_FILE")

echo
echo "== Result: $passed passed, $failed failed, $warned warnings  ($(date -u +%Y-%m-%dT%H:%M:%SZ))"
echo "   Dashboard  http://192.168.56.10:30300/d/$DASH_UID"
echo "   Targets    http://192.168.56.10:30090/targets"
[ "$failed" -eq 0 ]
