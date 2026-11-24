#!/usr/bin/env bash
# D2-02 Deploy OpsFlow to DEV (namespace opsflow-dev) with a given image tag.
# Run inside the VM from the repo: cd /vagrant && bash scripts/dev/deploy.sh <image-tag>
# Day 3: the Jenkins pipeline calls this same script.
set -euo pipefail
TAG="${1:?usage: deploy.sh <image-tag>  e.g. 1.0.0-a1b2c3d}"
NS=opsflow-dev
cd "$(dirname "$0")/../.."

bash scripts/dev/load-images.sh "$TAG"

kubectl apply -f k8s/dev/namespace.yaml
bash scripts/dev/create-secrets.sh            # random values, only if missing
bash scripts/dev/create-initdb-configmap.sh   # schema + seed, used on first MySQL start

kubectl kustomize k8s/dev | sed "s/:IMAGE_TAG/:${TAG}/g" | kubectl apply -f -

kubectl -n "$NS" rollout status statefulset/mysql --timeout=300s
kubectl -n "$NS" rollout status deployment/opsflow-backend --timeout=300s
kubectl -n "$NS" rollout status deployment/opsflow-frontend --timeout=180s

kubectl -n "$NS" get pods,svc,pvc -o wide
echo "--- checks through the NodePort"
curl -fsS http://127.0.0.1:30080/health/ready; echo
curl -fsS http://127.0.0.1:30080/api/version; echo
echo "OpsFlow DEV: http://192.168.56.10:30080"
