#!/usr/bin/env bash
# Install single-node K3s, give the vagrant user kubectl access, wait for node Ready.
set -euo pipefail
. /vagrant/provisioning/retry.sh

NODE_IP="${NODE_IP:-192.168.56.10}"
K3S_VERSION="${K3S_VERSION:-v1.31.4+k3s1}"

if ! command -v k3s >/dev/null 2>&1; then
  retry curl -fsSL --connect-timeout 20 https://get.k3s.io -o /tmp/k3s-install.sh
  export INSTALL_K3S_VERSION="$K3S_VERSION"
  retry sh /tmp/k3s-install.sh \
    --node-ip "$NODE_IP" \
    --tls-san "$NODE_IP" \
    --write-kubeconfig-mode 600
fi

# kubeconfig for the vagrant user (stays inside the VM, never committed)
install -d -o vagrant -g vagrant /home/vagrant/.kube
install -m 600 -o vagrant -g vagrant /etc/rancher/k3s/k3s.yaml /home/vagrant/.kube/config
grep -q '^KUBECONFIG=' /etc/environment || echo 'KUBECONFIG=/home/vagrant/.kube/config' >> /etc/environment

systemctl enable k3s

# Wait for the node to register, then for Ready
for i in $(seq 1 60); do
  [ "$(k3s kubectl get nodes --no-headers 2>/dev/null | wc -l)" -gt 0 ] && break
  sleep 3
done
k3s kubectl wait --for=condition=Ready node --all --timeout=180s
k3s kubectl get nodes -o wide
echo "k3s: node Ready"
