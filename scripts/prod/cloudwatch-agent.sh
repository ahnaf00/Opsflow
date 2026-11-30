#!/usr/bin/env bash
# D4-03.1 Install and configure the Amazon CloudWatch agent on the PROD node. Run ON THE NODE:
#   sudo bash scripts/prod/cloudwatch-agent.sh
# Also called by scripts/prod/prepare-node.sh, so a rebuilt node (Day 5) gets it with the same one command.
#
# - One log source only (AWS Usage Guidelines 8.1): the OpsFlow backend container log in opsflow-prod,
#   shipped to /nexora/ahnaf/backend. The log group and its 3-day retention are owned by Terraform
#   (terraform/cloudwatch.tf); the agent only creates its stream and writes events.
# - No metrics section: basic EC2 metrics are free; agent metrics would be paid custom metrics.
# - AWS access comes from the instance role nexora-ahnaf-ec2 (-m ec2). No keys on the node.
# Safe to re-run: skips the install when the pinned version is present, always rewrites the config.
set -euo pipefail

VERSION="1.300075.0b2061"
SHA256="7b22430a255ebdeae68398f83b1e36d10194c5dc8824526c0d4f26ce3b6ea696"
REGION="${AWS_REGION:-ap-southeast-2}"
LOG_GROUP="${LOG_GROUP:-/nexora/ahnaf/backend}"
NS="${NS:-opsflow-prod}"

CWA_DIR=/opt/aws/amazon-cloudwatch-agent
CONFIG="$CWA_DIR/etc/opsflow-backend-logs.json"

[ "$(id -u)" -eq 0 ] || { echo "ERROR: run with sudo"; exit 1; }

# ---- 1. Install the pinned agent version (checksum checked) -----------------------------------------------
installed="$(cat "$CWA_DIR/bin/CWAGENT_VERSION" 2>/dev/null || true)"
if [ "$installed" != "$VERSION" ]; then
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  curl -fsSL --retry 5 --retry-all-errors -o "$tmp/amazon-cloudwatch-agent.deb" \
    "https://amazoncloudwatch-agent-${REGION}.s3.${REGION}.amazonaws.com/ubuntu/amd64/${VERSION}/amazon-cloudwatch-agent.deb"
  echo "${SHA256}  $tmp/amazon-cloudwatch-agent.deb" | sha256sum -c -
  dpkg -i -E "$tmp/amazon-cloudwatch-agent.deb"
fi

# ---- 2. Config: backend container log files only ----------------------------------------------------------
# Kubelet writes each container's stdout to /var/log/pods/<ns>_<pod>_<uid>/<container>/0.log (real files;
# /var/log/containers only holds symlinks to them). Rotated files are 0.log.<date>[.gz], so *.log only
# matches the live file. Each line is "<time> stdout|stderr F <backend JSON line>".
cat > "$CONFIG" <<JSON
{
  "agent": {
    "region": "${REGION}",
    "run_as_user": "root",
    "logfile": "${CWA_DIR}/logs/amazon-cloudwatch-agent.log"
  },
  "logs": {
    "logs_collected": {
      "files": {
        "collect_list": [
          {
            "file_path": "/var/log/pods/${NS}_opsflow-backend-*/backend/*.log",
            "log_group_name": "${LOG_GROUP}",
            "log_stream_name": "{instance_id}",
            "timezone": "UTC"
          }
        ]
      }
    }
  }
}
JSON

# ---- 3. Load the config, start the agent, start it on every boot -----------------------------------------
"$CWA_DIR/bin/amazon-cloudwatch-agent-ctl" -a fetch-config -m ec2 -s -c "file:$CONFIG"
systemctl enable amazon-cloudwatch-agent >/dev/null

# ---- 4. Show the result ----------------------------------------------------------------------------------
"$CWA_DIR/bin/amazon-cloudwatch-agent-ctl" -a status -m ec2
echo "Backend log files matched now:"
ls -1 /var/log/pods/${NS}_opsflow-backend-*/backend/*.log 2>/dev/null || echo "  (none yet: is the backend running in $NS?)"
echo "Check from the laptop: aws logs tail ${LOG_GROUP} --since 10m --profile personal"
