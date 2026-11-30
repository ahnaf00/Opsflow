#!/usr/bin/env bash
# Make a new PROD node ready for the pipeline. Runs on the LAPTOP (Git Bash), after terraform apply:
#   bash scripts/prod/bootstrap-node.sh
# Waits for first boot, prepares the node, starts MySQL, restores the newest S3 backup if there is one,
# then starts the hourly backup. Backend and frontend come from the pipeline. Safe to re-run.
set -euo pipefail
cd "$(dirname "$0")/../.."
SSH_KEY="${SSH_KEY:-$HOME/.ssh/opsflow-practice}"
BUCKET="${BACKUP_BUCKET:-opsflow-ahnaf-backup-1130}"
REGION="${AWS_REGION:-ap-southeast-2}"
PROFILE="${AWS_PROFILE:-personal}"
IP="$(terraform -chdir=terraform output -raw node_public_ip | tr -d '\r')"
[[ "$IP" =~ ^[0-9]+(\.[0-9]+){3}$ ]] || { echo "ERROR: no node_public_ip output. Run terraform apply first." >&2; exit 1; }
[ -f "$SSH_KEY" ] || { echo "ERROR: $SSH_KEY missing. Run scripts/practice/init.sh first." >&2; exit 1; }

node() { ssh -i "$SSH_KEY" -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=10 \
           -o StrictHostKeyChecking=accept-new "ubuntu@$IP" "$@"; }

echo "== 1 Wait for SSH on $IP"
ssh-keygen -R "$IP" >/dev/null 2>&1 || true      # a rebuilt node has a new host key
ok=0
for _ in $(seq 1 60); do node true 2>/dev/null && { ok=1; break; }; sleep 5; done
[ "$ok" = 1 ] || { echo "ERROR: no SSH after 5 min. Is admin_cidrs your current IP?" >&2; node true; exit 1; }

echo "== 2 Wait for first boot (K3s)"
node 'bash -s' <<'R'
cloud-init status --wait >/dev/null 2>&1 || true
grep -q 'first boot finished' /var/log/opsflow-user-data.log \
  || { echo "ERROR: first boot failed:"; tail -20 /var/log/opsflow-user-data.log; exit 1; }
KUBECONFIG=$HOME/.kube/config kubectl wait --for=condition=Ready node --all --timeout=180s
R

echo "== 3 Send manifests and scripts"
tar czf - k8s/prod scripts/prod scripts/dev/create-secrets.sh scripts/dev/create-initdb-configmap.sh \
          scripts/dev/persistence-test.sh database \
  | node 'rm -rf ~/opsflow && mkdir -p ~/opsflow && tar xzf - -C ~/opsflow && find ~/opsflow -type f -exec sed -i "s/\r$//" {} +'

echo "== 4 Prepare the node (pull secret timer, CloudWatch agent), no backup timer yet"
node 'bash -s' <<'R'
set -euo pipefail
cd ~/opsflow
for n in 1 2 3; do
  sudo SKIP_BACKUP_TIMER=1 bash scripts/prod/prepare-node.sh </dev/null && exit 0
  echo "retry $n"; sleep 20
done
exit 1
R

echo "== 5 MySQL"
node 'bash -s' <<'R'
set -euo pipefail
export KUBECONFIG=$HOME/.kube/config NS=opsflow-prod
cd ~/opsflow
kubectl apply -f k8s/prod/namespace.yaml
bash scripts/dev/create-secrets.sh </dev/null
bash scripts/dev/create-initdb-configmap.sh </dev/null
kubectl apply -f k8s/prod/mysql.yaml
kubectl -n "$NS" rollout status statefulset/mysql --timeout=600s
R

echo "== 6 Data"
awsc() { aws --profile "$PROFILE" --region "$REGION" "$@"; }
has() { # 0 = object exists, 1 = it does not; any other error stops the script
  local err
  err="$(awsc s3api head-object --bucket "$BUCKET" --key "$1" 2>&1 >/dev/null)" && return 0
  grep -q 404 <<<"$err" && return 1
  echo "ERROR: cannot read s3://$BUCKET/$1: $err" >&2; exit 1
}
mode=seed
if has opsflow/latest.json; then
  key="$(awsc s3 cp "s3://$BUCKET/opsflow/latest.json" - | tr -d '\r' | sed -n 's/.*"key": *"\([^"]*\)".*/\1/p')"
  if [ -n "$key" ] && has "$key"; then mode=restore; else echo "WARN: newest backup has expired, starting with seed data"; fi
fi
node "cd ~/opsflow && bash scripts/prod/restore-latest.sh $mode"

echo "== 7 Hourly backup timer"
node 'cd ~/opsflow && sudo bash scripts/prod/prepare-node.sh' >/dev/null

echo
echo "PROD node ready: $IP. Next: scripts/practice/sync.sh, then Build Now in Jenkins and approve with a v1.0.x tag."
