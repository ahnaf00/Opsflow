#!/usr/bin/env bash
# Base packages for the DEV VM. Safe to run more than once.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

apt-get update -y
apt-get install -y curl ca-certificates git jq unzip

# Kubernetes needs swap off
swapoff -a
sed -i '/\sswap\s/s/^/#/' /etc/fstab

echo "bootstrap: done"
