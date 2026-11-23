#!/usr/bin/env bash
# Install single-node K3s, give the vagrant user kubectl access, wait for node Ready.
set -euo pipefail

NODE_IP="${NODE_IP:-192.168.56.10}"
K3S_VERSION="${K3S_VERSION:-v1.31.4+k3s1}"   # pinned so every rebuild is identical

if ! command -v k3s >/dev/null 2>&1; then
  curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="$K3S_VERSION" sh -s - \
    --node-ip "$NODE_IP" \
    --tls-san "$NODE_IP" \
    --write-kubeconfig-mode 600
fi

# kubeconfig for the vagrant user (stays inside the VM, never committed)
install -d -o vagrant -g vagrant /home/vagrant/.kube
install -m 600 -o vagrant -g vagrant /etc/rancher/k3s/k3s.yaml /home/vagrant/.kube/config

# K3s runs as a systemd service: it starts again after a reboot
systemctl enable k3s

k3s kubectl wait --for=condition=Ready node --all --timeout=180s
k3s kubectl get nodes -o wide
echo "k3s: node Ready"
