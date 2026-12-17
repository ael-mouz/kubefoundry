#!/usr/bin/env bash
set -euo pipefail
export PATH="/usr/local/bin:$PATH"
role=$1
node_ip=$2

# K3s reads its role settings from config.yaml. Only Part 1 uses a join token.
install -D -m 644 /tmp/iot-k3s.yaml /etc/rancher/k3s/config.yaml
if [[ -f /home/vagrant/.iot-token ]]; then
    install -m 600 /home/vagrant/.iot-token /etc/rancher/k3s/join-token
    rm /home/vagrant/.iot-token
fi

# Use the private NIC for Flannel, regardless of its Linux device name.
private=$(ip -o -4 addr show | awk -v ip="$node_ip/24" '$4 == ip {print $2}')

# The worker uses its kubelet identity for the readiness check.
if [[ "$role" == agent ]]; then
    export INSTALL_K3S_TYPE=exec
    export KUBECONFIG=/var/lib/rancher/k3s/agent/kubelet.kubeconfig
fi

# Use the same pinned release for both roles.
curl -fsSL --retry 3 https://get.k3s.io | INSTALL_K3S_VERSION=v1.36.4+k3s1 \
    sh -s - "$role" --flannel-iface "$private"

# A fresh agent starts before its kubelet credentials exist.
if [[ "$role" == agent ]]; then
    timeout 180 bash -c 'until test -s "$KUBECONFIG"; do sleep 2; done'
fi

# Registration precedes readiness.
node=$(hostname | tr '[:upper:]' '[:lower:]')
kubectl wait --for=create "node/$node" --timeout=180s
kubectl wait --for=condition=Ready "node/$node" --timeout=360s
