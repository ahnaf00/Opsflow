#!/usr/bin/env bash
# Base packages for the DEV VM. Safe to run more than once.
set -euo pipefail
. /vagrant/provisioning/retry.sh

retry $APT update -y
retry $APT install -y curl ca-certificates git jq unzip

# Kubernetes needs swap off
swapoff -a
sed -i '/\sswap\s/s/^/#/' /etc/fstab

echo "bootstrap: done"
