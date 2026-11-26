#!/usr/bin/env bash
# D4-04.2 / D4-04.4 Verify the team monitoring platform in the DEV VM.
# Run inside the VM:
#   cd /vagrant && bash scripts/monitoring/verify.sh          # quick checks, changes nothing
#   cd /vagrant && bash scripts/monitoring/verify.sh --full   # + failure detection and restart tests
# Exit code 0 = all checks passed. Nothing secret is printed.
set -uo pipefail
cd "$(dirname "$0")/../.."

PROM=http://127.0.0.1:30090
APP=http://127.0.0.1:30080
GRAFANA=http://127.0.0.1:30300
EXPECTED_JOBS="prometheus opsflow-backend kubernetes-apiservers kubernetes-nodes kubernetes-cadvisor kube-state-metrics node-exporter"
FULL=false; [ "${1:-}" = "--full" ] && FULL=true

passed=0; failed=0
ok()   { echo "  PASS  $*"; passed=$((passed + 1)); }
bad()  { echo "  FAIL  $*"; failed=$((failed + 1)); }
check(){ if eval "$2"; then ok "$1"; else bad "$1"; fi; }
step() { echo; echo "== $* ($(date -u +%H:%M:%SZ))"; }

q()     { curl -fsS "$PROM/api/v1/query" --data-urlencode "query=$1" ${2:+--data-urlencode "time=$2"}; }
val()   { q "$1" "${2:-}" | jq -r '.data.result[0].value[1] // "0"' | cut -d. -f1; }
count() { q "$1" | jq -r '.data.result | length'; }
wait_scrape() { echo "  ... waiting ${1:-35}s for the next scrape"; sleep "${1:-35}"; }
prom_ready()  { for _ in $(seq 1 60); do curl -fsS "$PROM/-/ready" >/dev/null 2>&1 && return 0; sleep 2; done; return 1; }

# ---------------------------------------------------------------------------------------------
step "1. Pods running"
check "monitoring pods Ready"  "kubectl -n monitoring  wait --for=condition=Ready pod --all --timeout=60s >/dev/null"
check "opsflow-dev pods Ready" "kubectl -n opsflow-dev wait --for=condition=Ready pod --all --timeout=60s >/dev/null"

step "2. Scrape targets up, with team/env labels"
targets="$(curl -fsS "$PROM/api/v1/targets")"
echo "$targets" | jq -r '.data.activeTargets[] | "        \(.labels.job)\t\(.labels.env)\t\(.labels.team)\t\(.health)\t\(.lastError)"'
for job in $EXPECTED_JOBS; do
  check "job $job is up" "[ \"\$(echo \"\$targets\" | jq -r --arg j $job '[.data.activeTargets[] | select(.labels.job==\$j and .health==\"up\")] | length')\" -ge 1 ]"
done
check "no target down" "[ \"\$(echo \"\$targets\" | jq '[.data.activeTargets[] | select(.health!=\"up\")] | length')\" -eq 0 ]"
check "every target has team=sirius and env" "[ \"\$(echo \"\$targets\" | jq '[.data.activeTargets[] | select(.labels.team!=\"sirius\" or .labels.env==null)] | length')\" -eq 0 ]"

step "3. App metrics follow real traffic"
before="$(val 'sum(opsflow_http_requests_total{env="dev",route="/api/products"})')"
for _ in $(seq 1 50); do curl -fsS "$APP/api/products" >/dev/null; done
wait_scrape
after="$(val 'sum(opsflow_http_requests_total{env="dev",route="/api/products"})')"
echo "        /api/products requests: before=$before after=$after"
check "request counter went up by >= 50" "[ $((after - before)) -ge 50 ]"
check "app metrics carry team=sirius,env=dev" "[ \"\$(count 'opsflow_http_requests_total{team=\"sirius\",env=\"dev\"}')\" -ge 1 ]"

step "4. Workload metrics with team/env labels"
check "both DEV deployments have >= 1 available replica" \
  "[ \"\$(count 'kube_deployment_status_replicas_available{namespace=\"opsflow-dev\"} >= 1')\" -ge 2 ]"
check "MySQL StatefulSet ready" "[ \"\$(val 'kube_statefulset_status_replicas_ready{namespace=\"opsflow-dev\"}')\" -ge 1 ]"
check "pods exported with label_team/label_env" \
  "[ \"\$(count 'kube_pod_labels{namespace=\"opsflow-dev\",label_team=\"sirius\",label_env=\"dev\"}')\" -ge 3 ]"
check "node metrics present (node-exporter)" "[ \"\$(count 'node_memory_MemAvailable_bytes{env=\"dev\"}')\" -ge 1 ]"

step "5. Grafana up and connected to Prometheus"
check "Grafana healthy" "curl -fsS $GRAFANA/api/health | jq -e '.database==\"ok\"' >/dev/null"
gpw="$(kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d)"
check "Grafana data source Prometheus works" \
  "curl -fsS -u \"admin:\$gpw\" $GRAFANA/api/datasources/uid/prometheus/health | jq -e '.status==\"OK\"' >/dev/null"
unset gpw

step "6. Repo matches the cluster (deploy.sh is safe to re-run)"
check "kubectl diff -k k8s/monitoring shows no change" "kubectl diff -k k8s/monitoring >/dev/null"

# ---------------------------------------------------------------------------------------------
if $FULL; then
  step "7. Prometheus sees the backend go away and come back"
  trap 'kubectl -n opsflow-dev scale deploy/opsflow-backend --replicas=1 >/dev/null' EXIT   # always restore
  replicas="$(kubectl -n opsflow-dev get deploy opsflow-backend -o jsonpath='{.spec.replicas}')"
  kubectl -n opsflow-dev scale deploy/opsflow-backend --replicas=0 >/dev/null
  kubectl -n opsflow-dev wait --for=delete pod -l app=opsflow-backend --timeout=120s >/dev/null 2>&1
  wait_scrape 45
  check "backend target gone while scaled to 0" "[ \"\$(count 'up{job=\"opsflow-backend\"} == 1')\" -eq 0 ]"
  check "available replicas reported as 0" "[ \"\$(val 'kube_deployment_status_replicas_available{deployment=\"opsflow-backend\"}')\" -eq 0 ]"
  kubectl -n opsflow-dev scale deploy/opsflow-backend --replicas="$replicas" >/dev/null
  kubectl -n opsflow-dev rollout status deploy/opsflow-backend --timeout=180s >/dev/null
  trap - EXIT
  wait_scrape 45
  check "backend target up again" "[ \"\$(count 'up{job=\"opsflow-backend\"} == 1')\" -ge 1 ]"

  step "8. Prometheus keeps its data across a pod restart (PVC)"
  t0="$(date +%s)"   # same fixed window before and after, so the result must be identical
  samples_before="$(val 'count_over_time(up{job="prometheus"}[1h])' "$t0")"
  kubectl -n monitoring rollout restart deploy/prometheus >/dev/null
  kubectl -n monitoring rollout status deploy/prometheus --timeout=180s >/dev/null
  check "Prometheus ready after restart" "prom_ready"
  samples_after="$(val 'count_over_time(up{job="prometheus"}[1h])' "$t0")"
  echo "        samples of up{job=prometheus} in the hour before the restart: before=$samples_before after=$samples_after"
  check "history from before the restart still there" "[ $samples_before -gt 2 ] && [ $samples_after -eq $samples_before ]"
fi

# ---------------------------------------------------------------------------------------------
echo
echo "== Result: $passed passed, $failed failed  ($(date -u +%Y-%m-%dT%H:%M:%SZ), full=$FULL)"
[ "$failed" -eq 0 ]
