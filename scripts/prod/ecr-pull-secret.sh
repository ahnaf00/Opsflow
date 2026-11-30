#!/usr/bin/env bash
# D4-01.4 Refresh the ECR image pull secret in the PROD namespace. Runs ON THE PROD NODE.
# AWS access comes from the instance role (nexora-ahnaf-ec2): no keys on the node.
# The ECR login token lasts 12 hours, so this runs before every deploy and every 6 h
# from a systemd timer (scripts/prod/prepare-node.sh).
set -euo pipefail
NS="${NS:-opsflow-prod}"
REGION="${AWS_REGION:-ap-southeast-2}"
export KUBECONFIG="${KUBECONFIG:-/home/ubuntu/.kube/config}"

ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
REGISTRY="$ACCOUNT.dkr.ecr.$REGION.amazonaws.com"

kubectl get ns "$NS" >/dev/null 2>&1 || kubectl create ns "$NS"
kubectl -n "$NS" create secret docker-registry ecr-pull \
  --docker-server="$REGISTRY" --docker-username=AWS \
  --docker-password="$(aws ecr get-login-password --region "$REGION")" \
  --dry-run=client -o yaml | kubectl apply -f - >/dev/null
# Every pod in the namespace uses the default ServiceAccount, so they all get the secret.
kubectl -n "$NS" patch serviceaccount default \
  -p '{"imagePullSecrets":[{"name":"ecr-pull"}]}' >/dev/null
echo "ecr-pull refreshed for $REGISTRY in $NS at $(date -Is)"
