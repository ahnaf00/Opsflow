#!/usr/bin/env bash
# D5-04.2 Timed PROD rebuild drill: worst-case RTO and RPO, when the PROD instance and its disk are lost.
# Runs on the LAPTOP (Git Bash) in the repo folder, from the office network, with AWS profile personal and
# terraform/terraform.tfvars (owner, admin_cidrs) filled in:
#   bash scripts/resilience/rebuild-drill.sh --check            # only check access, change nothing (run this first)
#   bash scripts/resilience/rebuild-drill.sh                    # the drill; release tag read from PROD
#   IMAGE_TAG=1.0.0-34de97b bash scripts/resilience/rebuild-drill.sh
# Results go to docs/rebuild-drill-result.md (commit it) and the full log to rebuild-drill-<time>.log.
#
# PROD is only read, never changed. A second node (terraform/drill.tf, Name nexora-ahnaf-prod-drill) is built
# by the same Terraform and rebuilt with the runbook steps: node preparation, MySQL, restore of the newest S3
# backup, deploy of the release from ECR. The clock runs from "disaster declared" until /health/ready answers
# 200 on the new node. The node is then destroyed, also when a step fails (KEEP=1 keeps it; destroy by hand:
#   terraform -chdir=terraform destroy -target=aws_instance.drill -var drill_node=true).
#
# Not timed, because the drill leaves PROD's Elastic IP on PROD: moving the EIP (a real rebuild uses
# terraform apply -replace=aws_instance.node, which keeps it), the Jenkins known_hosts reset (runbook 7)
# and Prometheus scraping again. The drill node gets no hourly backup timer (SKIP_BACKUP_TIMER=1), so it never
# writes to the backup bucket. Cost: one c7i-flex.large for about 30 min, a few cents; add it to the cost record.
set -euo pipefail
cd "$(dirname "$0")/../.."
SSH_KEY="${SSH_KEY:-$HOME/.ssh/opsflow-practice}"
TF="terraform -chdir=terraform"
STAMP=$(date -u +%Y%m%dT%H%M%SZ)
LOG="./rebuild-drill-${STAMP}.log"          # *.log is git-ignored; keep it with the record
KH=$(mktemp)                                 # the drill node's host key, thrown away afterwards
exec > >(tee -a "$LOG") 2>&1

MARKS=()
mark() { MARKS+=("$(date +%s)|$1"); echo; echo "== $(date -u +%H:%M:%S) UTC  $1"; }
ssh_to() { local h=$1; shift; ssh -i "$SSH_KEY" -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=no \
             -o UserKnownHostsFile="$KH" "ubuntu@$h" "$@"; }
prod()  { ssh -i "$SSH_KEY" -o BatchMode=yes -o ConnectTimeout=5 "ubuntu@$PROD_HOST" "$@"; }
drill() { ssh_to "$DRILL_IP" "$@"; }
COUNT_SQL='SELECT COUNT(*) FROM opsflow.products; SELECT COUNT(*) FROM opsflow.orders;
  SELECT COUNT(*) FROM opsflow.order_items; SELECT COALESCE(MAX(id),0) FROM opsflow.orders'
count_cmd="kubectl -n opsflow-prod exec mysql-0 -c mysql -- sh -c 'MYSQL_PWD=\"\$MYSQL_ROOT_PASSWORD\" mysql -uroot -N -B -e \"$COUNT_SQL\"' | paste -sd' '"

CREATED=0
cleanup() {
  rc=$?
  rm -f "$KH"
  if [ "$CREATED" = 1 ] && [ "${KEEP:-0}" != 1 ]; then
    echo; echo "== $(date -u +%H:%M:%S) UTC  destroying the drill node (not part of the RTO)"
    $TF destroy -input=false -auto-approve -var drill_node=true -target=aws_instance.drill \
      || echo "DESTROY FAILED: run  terraform -chdir=terraform destroy -target=aws_instance.drill -var drill_node=true"
  elif [ "$CREATED" = 1 ]; then
    echo "KEEP=1: drill node $DRILL_IP still running and costing money. Destroy it with:"
    echo "  terraform -chdir=terraform destroy -target=aws_instance.drill -var drill_node=true"
  fi
  echo "Log: $LOG"
  exit $rc
}
trap cleanup EXIT

# ---- Preflight: everything the drill needs, checked before anything is created ---------------------------
PF_FAIL=0
pf() { if [ "$2" = ok ]; then printf '  OK    %s\n' "$1"; else printf '  FAIL  %s: %s\n' "$1" "$2"; PF_FAIL=1; fi; }
echo "== Preflight $(date -u +%H:%M:%S) UTC"
for t in terraform aws ssh curl tar; do pf "tool $t" "$(command -v $t >/dev/null && echo ok || echo 'not installed')"; done
pf "terraform/terraform.tfvars" "$([ -f terraform/terraform.tfvars ] && echo ok || echo 'missing: copy terraform.tfvars.example and fill in owner, admin_cidrs')"
pf "AWS profile personal" "$(aws sts get-caller-identity --profile personal --query Arn --output text >/dev/null 2>&1 && echo ok || echo 'aws configure --profile personal (region ap-southeast-2)')"
MYIP=$(curl -s --max-time 5 https://checkip.amazonaws.com | tr -d '\r\n' || true)
pf "office network ($MYIP)" "$(grep -q "\"$MYIP/32\"" terraform/terraform.tfvars && echo ok || echo 'not in admin_cidrs: run scripts/practice/up.sh')"
pf "SSH key $SSH_KEY" "$([ -f "$SSH_KEY" ] && echo ok || echo 'missing: your key from terraform/ssh-public-keys/')"
[ "$PF_FAIL" = 0 ] || { echo "Preflight failed: fix the FAIL lines above. Nothing was created."; exit 1; }
$TF init -input=false >/dev/null || { echo "terraform init failed (state bucket access?)"; exit 1; }
PROD_HOST=$($TF output -raw node_public_ip)
pf "SSH to PROD $PROD_HOST" "$(prod true 2>/dev/null && echo ok || echo 'ssh failed: is your public key on the node?')"
[ "$PF_FAIL" = 0 ] || { echo "Preflight failed. Nothing was created."; exit 1; }
if [ "${1:-}" = --check ]; then echo "Preflight passed. Run again without --check for the drill."; exit 0; fi

# ---- Before the clock starts: what PROD looks like at the moment of the "disaster" ------------------------
if [ -z "${IMAGE_TAG:-}" ]; then
  IMG=$(prod "sudo k3s kubectl -n opsflow-prod get deploy opsflow-backend -o jsonpath='{.spec.template.spec.containers[0].image}'")
  IMAGE_TAG=${IMG##*:}
fi
PROD_COUNTS=$(prod "export KUBECONFIG=\$HOME/.kube/config; $count_cmd")
echo "PROD $PROD_HOST: release $IMAGE_TAG, products orders order_items max_order_id = $PROD_COUNTS"

# ---- The clock starts ---------------------------------------------------------------------------------------
mark "T0 disaster declared: PROD node lost, rebuild starts"
T0=$(date +%s)

mark "1 Terraform: new node from the same configuration"
$TF plan -input=false -var drill_node=true -target=aws_instance.drill -out=drill.tfplan | tee terraform/drill-plan.txt
grep -q 'Plan: 1 to add, 0 to change, 0 to destroy' terraform/drill-plan.txt \
  || { echo "The plan does more than add the drill node: stopping, nothing applied" >&2; rm -f terraform/drill-plan.txt; exit 1; }
rm -f terraform/drill-plan.txt
CREATED=1
$TF apply -input=false drill.tfplan
rm -f terraform/drill.tfplan
DRILL_IP=$($TF output -raw drill_public_ip)
echo "Drill node: $DRILL_IP"

mark "2 First boot: SSH, cloud-init, K3s Ready"
until drill true 2>/dev/null; do sleep 5; done
drill 'cloud-init status --wait >/dev/null || true; sudo k3s kubectl get nodes --no-headers' | grep -q ' Ready' \
  || { echo "K3s node not Ready after first boot" >&2; exit 1; }

mark "3 Copy manifests and scripts (as the Jenkins Deploy PROD stage does)"
tar czf - k8s/prod scripts/prod scripts/dev/create-secrets.sh database \
  | drill 'rm -rf ~/opsflow && mkdir -p ~/opsflow && tar xzf - -C ~/opsflow'

mark "4 Prepare the node (prepare-node.sh: ECR pull secret timer, CloudWatch agent)"
drill 'cd ~/opsflow && sudo SKIP_BACKUP_TIMER=1 bash scripts/prod/prepare-node.sh' >/dev/null

mark "5 MySQL: namespace, new credentials, StatefulSet"
drill 'bash -s' <<'REMOTE'
set -euo pipefail
export KUBECONFIG=$HOME/.kube/config
cd ~/opsflow
kubectl apply -f k8s/prod/namespace.yaml
NS=opsflow-prod bash scripts/dev/create-secrets.sh
kubectl apply -f k8s/prod/mysql.yaml
for i in $(seq 1 120); do
  kubectl -n opsflow-prod wait --for=condition=Ready pod/mysql-0 --timeout=5s >/dev/null 2>&1 && break
  sleep 5
done
kubectl -n opsflow-prod wait --for=condition=Ready pod/mysql-0 --timeout=5s
REMOTE

mark "6 Restore the newest S3 backup into mysql-0"
OUT=$(drill 'bash -s' <<'REMOTE'
set -euo pipefail
export KUBECONFIG=$HOME/.kube/config
B=opsflow-ahnaf-backup-1130; R=ap-southeast-2; T=$(mktemp -d)
aws s3 cp "s3://$B/opsflow/latest.json" "$T/latest.json" --region $R --only-show-errors
KEY=$(jq -r .key "$T/latest.json")
aws s3 cp "s3://$B/$KEY" "$T/dump.sql.gz" --region $R --only-show-errors
aws s3 cp "s3://$B/${KEY%.sql.gz}.manifest.json" "$T/manifest.json" --region $R --only-show-errors
[ "$(sha256sum "$T/dump.sql.gz" | cut -d' ' -f1)" = "$(jq -r .sha256 "$T/manifest.json")" ] \
  || { echo "sha256 of the backup does not match its manifest" >&2; exit 1; }
gzip -dc "$T/dump.sql.gz" | kubectl -n opsflow-prod exec -i mysql-0 -c mysql -- sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql -uroot'
echo "BACKUP_KEY=$KEY"
echo "BACKUP_CREATED=$(jq -r .created_utc "$T/manifest.json")"
echo "BACKUP_COUNTS=$(jq -r '[.counts_after.products, .counts_after.orders, .counts_after.order_items, .counts_after.max_order_id] | map(tostring) | join(" ")' "$T/manifest.json")"
rm -rf "$T"
REMOTE
)
echo "$OUT"
BACKUP_KEY=$(sed -n 's/^BACKUP_KEY=//p' <<<"$OUT")
BACKUP_CREATED=$(sed -n 's/^BACKUP_CREATED=//p' <<<"$OUT")
BACKUP_COUNTS=$(sed -n 's/^BACKUP_COUNTS=//p' <<<"$OUT")

mark "7 Deploy release $IMAGE_TAG from ECR (scripts/prod/deploy.sh)"
drill "cd ~/opsflow && bash scripts/prod/deploy.sh '$IMAGE_TAG'"

mark "8 Wait for http://$DRILL_IP:30080/health/ready = 200 from the laptop"
until [ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 3 "http://$DRILL_IP:30080/health/ready" || true)" = 200 ]; do
  [ $(( $(date +%s) - T0 )) -lt 3600 ] || { echo "TIMEOUT: not ready 60 min after T0" >&2; exit 1; }
  sleep 2
done
mark "T1 service ready on the rebuilt node"
T1=$(date +%s)
VERSION=$(curl -s --max-time 3 "http://$DRILL_IP:30080/api/version" || true)
DRILL_COUNTS=$(drill "export KUBECONFIG=\$HOME/.kube/config; $count_cmd")

# ---- Results ------------------------------------------------------------------------------------------------
B_EPOCH=$(date -u -d "$(sed -E 's/^(....)(..)(..)T(..)(..)(..)Z$/\1-\2-\3 \4:\5:\6/' <<<"$BACKUP_CREATED") UTC" +%s)
read -r PP PO PI PM <<<"$PROD_COUNTS"; read -r DP DO DI DM <<<"$DRILL_COUNTS"

echo
echo "================ Rebuild drill result ================"
echo "Stages (s):"
prev=""
for m in "${MARKS[@]}"; do
  t=${m%%|*}; name=${m#*|}
  [ -n "$prev" ] && printf '  %-75s %5d\n' "$pname" $(( t - prev ))
  prev=$t; pname=$name
done
echo "Release:        $IMAGE_TAG -> $VERSION"
echo "Backup used:    $BACKUP_KEY (taken $BACKUP_CREATED)"
echo "Counts:         PROD at T0 $PROD_COUNTS · backup $BACKUP_COUNTS · rebuilt $DRILL_COUNTS"
echo "RTO:            $(( T1 - T0 )) s  ($(( (T1 - T0) / 60 )) min $(( (T1 - T0) % 60 )) s), T0 $(date -u -d "@$T0" +%H:%M:%S) -> T1 $(date -u -d "@$T1" +%H:%M:%S) UTC"
echo "RPO (this run): $(( T0 - B_EPOCH )) s of data since the backup; orders lost $(( PO - DO )), order_items lost $(( PI - DI ))"
echo "RPO (worst):    up to 1 h + 2 min timer jitter + dump time (hourly timer, DR-5)"

# ---- Results file, ready to commit and copy into docs/resilience-test-record.md section 5 ------------------
RESULT=docs/rebuild-drill-result.md
RTO_S=$(( T1 - T0 ))
{
  echo "# Rebuild drill result (D5-04.2)"
  echo
  echo "Run $(date -u +'%a %d %b %Y') by $(git config user.name 2>/dev/null || echo '________') with \`scripts/resilience/rebuild-drill.sh\` · log \`$LOG\`"
  echo
  echo "| Stage | Seconds |"
  echo "|---|---|"
  prev=""
  for m in "${MARKS[@]}"; do
    t=${m%%|*}; name=${m#*|}
    [ -n "$prev" ] && echo "| $pname | $(( t - prev )) |"
    prev=$t; pname=$name
  done
  echo "| **Total: RTO, instance lost** | **$RTO_S s ($(( RTO_S / 60 )) min $(( RTO_S % 60 )) s)** |"
  echo
  echo "| Item | Value |"
  echo "|---|---|"
  echo "| T0 (disaster declared) → T1 (ready), UTC | $(date -u -d "@$T0" +%H:%M:%S) → $(date -u -d "@$T1" +%H:%M:%S) |"
  echo "| Release deployed | \`$IMAGE_TAG\`, /api/version: \`$VERSION\` |"
  echo "| Backup used, time taken | \`$BACKUP_KEY\`, $BACKUP_CREATED |"
  echo "| Counts (products orders order_items max id): PROD at T0 · backup · rebuilt | $PROD_COUNTS · $BACKUP_COUNTS · $DRILL_COUNTS |"
  echo "| Data lost in this run | $(( T0 - B_EPOCH )) s since the backup; orders $(( PO - DO )), order_items $(( PI - DI )) |"
  echo "| Drill node destroyed (UTC) | see the end of the log |"
} > "$RESULT"
echo "Results written to $RESULT"
