#!/usr/bin/env bash
# D2-02.3 Import images built by Jenkins (Docker in the DEV VM) into K3s (containerd).
# Run inside the VM. Usage: scripts/dev/load-images.sh <image-tag>
set -euo pipefail
TAG="${1:?usage: load-images.sh <image-tag>  e.g. 1.0.0-a1b2c3d}"

for img in opsflow-backend opsflow-frontend; do
  docker image inspect "$img:$TAG" >/dev/null   # fails clearly if Jenkins did not build it
  echo "importing $img:$TAG into k3s ..."
  docker save "$img:$TAG" | sudo k3s ctr images import -
done
sudo k3s ctr images ls | grep -E "opsflow-(backend|frontend):$TAG"
