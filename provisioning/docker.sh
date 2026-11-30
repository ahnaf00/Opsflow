#!/usr/bin/env bash
# Docker engine + BuildKit (buildx) for Jenkins image builds. Safe to re-run.

set -euo pipefail
. /vagrant/provisioning/retry.sh
retry $APT install -y docker.io docker-buildx
systemctl enable --now docker
usermod -aG docker vagrant
docker buildx version
echo "docker: done"
