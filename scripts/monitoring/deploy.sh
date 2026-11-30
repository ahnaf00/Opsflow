#!/usr/bin/env bash
set -euo pipefail
NS=monitoring
cd "$(dirname "$0")/../.."

kubectl apply -f k8s/monitoring/namespace.yaml

if ! kubectl -n "$NS" get secret grafana-admin >/dev/null 2>&1; then
  pw="$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 20)"
  kubectl -n "$NS" create secret generic grafana-admin \
    --from-literal=admin-user=admin --from-literal=admin-password="$pw"
  kubectl -n "$NS" label secret grafana-admin team=ahnaf env=dev
  echo "secret grafana-admin created in $NS"
fi

if ! kubectl -n "$NS" get secret alertmanager-smtp >/dev/null 2>&1; then
  if [ -n "${SMTP_PASSWORD:-}" ]; then
    smtp_pw="$SMTP_PASSWORD"
  elif [ -r "${SMTP_PASSWORD_FILE:-/etc/opsflow/smtp-password}" ]; then
    smtp_pw="$(cat "${SMTP_PASSWORD_FILE:-/etc/opsflow/smtp-password}")"
  elif [ -t 0 ]; then
    read -rsp "SMTP password for alert emails (Mailtrap: SMTP password): " smtp_pw; echo
  else
    smtp_pw="not-set"   # vagrant up has no terminal: alerts still show in Alertmanager, only e-mails fail
    echo "WARN: no SMTP password, alert e-mails will not be sent"
  fi
  kubectl -n "$NS" create secret generic alertmanager-smtp --from-file=password=<(printf %s "$smtp_pw")
  kubectl -n "$NS" label secret alertmanager-smtp team=ahnaf env=dev
  unset smtp_pw
  echo "secret alertmanager-smtp created in $NS"
fi

# The PROD address is not in Git: it changes with every terraform apply (scripts/practice/sync.sh writes it here).
PROD_HOST="${PROD_HOST:-$(cat /etc/opsflow/prod-host 2>/dev/null || echo 127.0.0.1)}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cp -r k8s/monitoring/. "$work/"
sed -i "s/PROD_HOST/$PROD_HOST/g" "$work/prometheus.yml" "$work/alert-rules.yml"
kubectl apply -k "$work"
echo "Prometheus scrapes PROD at $PROD_HOST"

for d in prometheus grafana kube-state-metrics alertmanager; do
  kubectl -n "$NS" rollout status deployment/"$d" --timeout=180s
done
kubectl -n "$NS" rollout status daemonset/node-exporter --timeout=120s

used="$(kubectl -n "$NS" get deploy -o jsonpath='{..configMap.name}')"
for cm in $(kubectl -n "$NS" get cm -l team=ahnaf -o name); do
  name="${cm#configmap/}"
  case " $used " in *" $name "*) ;; *) kubectl -n "$NS" delete "$cm" ;; esac
done

kubectl -n "$NS" get pods,svc
echo "--- scrape targets"
curl -fsS http://127.0.0.1:30090/-/ready >/dev/null && sleep 35
curl -fsS http://127.0.0.1:30090/api/v1/targets \
  | jq -r '.data.activeTargets[] | "\(.labels.job)\t\(.labels.env)\t\(.health)\t\(.scrapeUrl)"'
echo "Prometheus http://192.168.56.10:30090   Grafana http://192.168.56.10:30300"
