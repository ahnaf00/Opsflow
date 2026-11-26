#!/usr/bin/env bash
set -euo pipefail
NS=monitoring
cd "$(dirname "$0")/../.."

kubectl apply -f k8s/monitoring/namespace.yaml

if ! kubectl -n "$NS" get secret grafana-admin >/dev/null 2>&1; then
  pw="$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 20)"
  kubectl -n "$NS" create secret generic grafana-admin \
    --from-literal=admin-user=admin --from-literal=admin-password="$pw"
  kubectl -n "$NS" label secret grafana-admin team=sirius env=dev
  echo "secret grafana-admin created in $NS"
fi

if ! kubectl -n "$NS" get secret alertmanager-smtp >/dev/null 2>&1; then
  read -rsp "SMTP password for alert emails (Mailtrap: SMTP password): " smtp_pw; echo
  kubectl -n "$NS" create secret generic alertmanager-smtp --from-file=password=<(printf %s "$smtp_pw")
  kubectl -n "$NS" label secret alertmanager-smtp team=sirius env=dev
  unset smtp_pw
  echo "secret alertmanager-smtp created in $NS"
fi

kubectl apply -k k8s/monitoring

for d in prometheus grafana kube-state-metrics alertmanager; do
  kubectl -n "$NS" rollout status deployment/"$d" --timeout=180s
done
kubectl -n "$NS" rollout status daemonset/node-exporter --timeout=120s

used="$(kubectl -n "$NS" get deploy -o jsonpath='{..configMap.name}')"
for cm in $(kubectl -n "$NS" get cm -l team=sirius -o name); do
  name="${cm#configmap/}"
  case " $used " in *" $name "*) ;; *) kubectl -n "$NS" delete "$cm" ;; esac
done

kubectl -n "$NS" get pods,svc
echo "--- scrape targets"
curl -fsS http://127.0.0.1:30090/-/ready >/dev/null && sleep 35
curl -fsS http://127.0.0.1:30090/api/v1/targets \
  | jq -r '.data.activeTargets[] | "\(.labels.job)\t\(.labels.env)\t\(.health)\t\(.scrapeUrl)"'
echo "Prometheus http://192.168.56.10:30090   Grafana http://192.168.56.10:30300"
