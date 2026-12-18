#!/usr/bin/env bash
set -euo pipefail

# Load the pinned tool versions and download URLs.
cd "$(dirname "$0")/../confs"
source versions.conf
export PATH="/usr/local/bin:$PATH"

# Rocky Linux packages and the official Docker repository
dnf install -y dnf-plugins-core git-core jq make container-selinux
command -v curl >/dev/null || dnf install -y curl
if ! rpm -q docker-ce >/dev/null 2>&1; then
    dnf config-manager --add-repo "$DOCKER_REPO"
    dnf --setopt=install_weak_deps=False install -y docker-ce docker-ce-cli containerd.io
fi

# Load the bridge module now and on each boot. Docker manages forwarding.
install -m 644 modules.conf /etc/modules-load.d/iot-p3.conf
/usr/lib/systemd/systemd-modules-load /etc/modules-load.d/iot-p3.conf
systemctl enable --now docker

# Verify downloads in a temporary directory before installing them.
download=$(mktemp -d)
trap 'rm -rf -- "$download"' EXIT
cd "$download"
fetch() { curl -fsSLO --retry 3 "$1"; }

# K3d publishes a single checksum list for all platforms.
if ! k3d version 2>/dev/null | grep -Fxq "k3d version $K3D_VERSION"; then
    fetch "$K3D_RELEASE/k3d-linux-amd64"
    fetch "$K3D_RELEASE/checksums.txt"
    awk '/k3d-linux-amd64$/ {print $1 "  k3d-linux-amd64"}' checksums.txt | sha256sum -c -
    install -m 755 k3d-linux-amd64 /usr/local/bin/k3d
fi

# kubectl publishes a separate checksum for each binary.
current=$(kubectl version --client -o json 2>/dev/null | jq -r .clientVersion.gitVersion) || current=""
if [[ "$current" != "$KUBECTL_VERSION" ]]; then
    fetch "$KUBECTL_RELEASE/kubectl"
    fetch "$KUBECTL_RELEASE/kubectl.sha256"
    echo "$(cat kubectl.sha256)  kubectl" | sha256sum -c -
    install -m 755 kubectl /usr/local/bin/kubectl
fi
