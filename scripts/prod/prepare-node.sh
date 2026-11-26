#!/usr/bin/env bash
# D4-01.4 One-time preparation of the PROD node. Run ON THE NODE: sudo bash scripts/prod/prepare-node.sh
#  - jq (used by scripts/dev/persistence-test.sh)
#  - a systemd timer that refreshes the ECR pull secret 2 minutes after boot and every 6 hours
#  - the CloudWatch agent shipping the backend log to /nexora/sirius/backend (D4-03.1, cloudwatch-agent.sh)
# Safe to re-run. After a rebuild of the node (Day 5), run it again (runbook).
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
command -v jq >/dev/null 2>&1 || { apt-get update -y && apt-get install -y jq; }
SRC="$(cd "$(dirname "$0")" && pwd)/ecr-pull-secret.sh"
install -m 755 "$SRC" /usr/local/bin/opsflow-ecr-pull-secret

cat > /etc/systemd/system/opsflow-ecr-pull-secret.service <<'UNIT'
[Unit]
Description=Refresh the OpsFlow ECR image pull secret (instance role, 12 h token)
After=k3s.service network-online.target
Wants=network-online.target

[Service]
Type=oneshot
Environment=KUBECONFIG=/etc/rancher/k3s/k3s.yaml
ExecStart=/usr/local/bin/opsflow-ecr-pull-secret
UNIT

cat > /etc/systemd/system/opsflow-ecr-pull-secret.timer <<'UNIT'
[Unit]
Description=Refresh the OpsFlow ECR image pull secret every 6 hours

[Timer]
OnBootSec=2min
OnUnitActiveSec=6h
Persistent=true

[Install]
WantedBy=timers.target
UNIT

systemctl daemon-reload
systemctl enable --now opsflow-ecr-pull-secret.timer
systemctl start opsflow-ecr-pull-secret.service
systemctl --no-pager status opsflow-ecr-pull-secret.service | tail -3
systemctl list-timers opsflow-ecr-pull-secret.timer --no-pager

# D4-03.1 CloudWatch agent (backend log, instance role, no keys)
bash "$(dirname "$SRC")/cloudwatch-agent.sh"
