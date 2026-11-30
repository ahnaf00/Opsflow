#!/usr/bin/env bash
# D4-01 / D4-02 Deploy OpsFlow to PROD (namespace opsflow-prod) with an image tag that is already in ECR.
# Runs ON THE PROD NODE, from the copied repo folder:  cd ~/opsflow && bash scripts/prod/deploy.sh <image-tag>
# Called by hand for the first deploy (D4-01) and by the Jenkins promotion stage over SSH (D4-02).
# Deploys backend + frontend only (images from ECR). MySQL must already be running (scripts/prod/bootstrap-node.sh, run from the laptop after terraform apply).
set -euo pipefail
TAG="${1:?usage: deploy.sh <image-tag>  e.g. 1.0.0-26f6edc}"
NS=opsflow-prod
REGION="${AWS_REGION:-ap-southeast-2}"
export KUBECONFIG="${KUBECONFIG:-/home/ubuntu/.kube/config}"
cd "$(dirname "$0")/../.."

ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
REGISTRY="$ACCOUNT.dkr.ecr.$REGION.amazonaws.com"

# Public IP of this node (the Elastic IP), from instance metadata v2
IMDS_TOKEN=$(curl -fsS -X PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
PUBLIC_IP=$(curl -fsS -H "X-aws-ec2-metadata-token: $IMDS_TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4)

# MySQL is not deployed here: refuse to deploy if it is not there and ready
kubectl -n "$NS" get secret mysql-credentials >/dev/null 2>&1 \
  || { echo "ERROR: secret mysql-credentials missing in $NS. Run scripts/prod/bootstrap-node.sh from the laptop first."; exit 1; }
kubectl -n "$NS" rollout status statefulset/mysql --timeout=60s \
  || { echo "ERROR: statefulset/mysql not ready in $NS. Run scripts/prod/bootstrap-node.sh from the laptop first."; exit 1; }

kubectl apply -f k8s/prod/namespace.yaml
NS="$NS" AWS_REGION="$REGION" bash scripts/prod/ecr-pull-secret.sh

kubectl kustomize k8s/prod \
  | sed -e "s|ECR_REGISTRY|$REGISTRY|g" -e "s|:IMAGE_TAG|:$TAG|g" -e "s|PUBLIC_IP|$PUBLIC_IP|g" \
  | kubectl apply -f -

kubectl -n "$NS" rollout status deployment/opsflow-backend --timeout=300s
kubectl -n "$NS" rollout status deployment/opsflow-frontend --timeout=180s

echo "--- pods and the exact image digests they run (compare with ecr-push.txt)"
kubectl -n "$NS" get pods -o custom-columns='POD:.metadata.name,READY:.status.containerStatuses[0].ready,IMAGE_ID:.status.containerStatuses[0].imageID'
kubectl -n "$NS" get svc,pvc
echo "--- checks through the NodePort"
curl -fsS http://127.0.0.1:30080/health/ready; echo
curl -fsS http://127.0.0.1:30080/api/version; echo
echo "OpsFlow PROD: http://$PUBLIC_IP:30080 (office network only)"
