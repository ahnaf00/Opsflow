#!/usr/bin/env bash
# D4-04 Deploy the team monitoring platform (k8s/monitoring) to the DEV VM.
# Run inside the VM:  cd /vagrant && bash scripts/monitoring/deploy.sh
# Safe to re-run. The Grafana admin Secret is created with a random password only if missing;
# nothing secret is written to disk or printed. Read the password with:
#   kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d; echo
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

kubectl apply -k k8s/monitoring

for d in prometheus grafana kube-state-metrics; do
  kubectl -n "$NS" rollout status deployment/"$d" --timeout=180s
done
kubectl -n "$NS" rollout status daemonset/node-exporter --timeout=120s

# old generated ConfigMaps (previous hash suffixes) that nothing mounts any more
used="$(kubectl -n "$NS" get deploy -o jsonpath='{..configMap.name}')"
for cm in $(kubectl -n "$NS" get cm -l team=sirius -o name); do
  name="${cm#configmap/}"
  case " $used " in *" $name "*) ;; *) kubectl -n "$NS" delete "$cm" ;; esac
done

kubectl -n "$NS" get pods,svc
echo "--- scrape targets"
curl -fsS http://127.0.0.1:30090/-/ready >/dev/null && sleep 35   # one scrape interval
curl -fsS http://127.0.0.1:30090/api/v1/targets \
  | jq -r '.data.activeTargets[] | "\(.labels.job)\t\(.labels.env)\t\(.health)\t\(.scrapeUrl)"'
echo "Prometheus http://192.168.56.10:30090   Grafana http://192.168.56.10:30300"
