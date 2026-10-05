#!/usr/bin/env bash
set -Eeuo pipefail
trap 'echo "Tool installation failed at line $LINENO" >&2' ERR
[[ $EUID == 0 ]] || { echo 'Run with sudo.' >&2; exit 1; }
source /etc/os-release
[[ "$ID" == centos && "$VERSION_ID" == 10 ]] || {
    echo 'This installer targets CentOS Stream 10.' >&2; exit 1;
}
[[ $(uname -m) == x86_64 ]] || { echo 'This lab uses x86-64 binaries.' >&2; exit 1; }
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$root/confs/versions.conf"
export PATH="/usr/local/bin:$PATH"

# Use the official CentOS endpoint: a geographically selected mirror stalled
# on this host. These overrides apply only to these DNF calls.
dnf_options=(--setopt=timeout=30 --setopt=minrate=1000
    --setopt=baseos.metalink= --setopt=appstream.metalink=
    --setopt=baseos.baseurl=https://mirror.stream.centos.org/10-stream/BaseOS/x86_64/os/
    --setopt=appstream.baseurl=https://mirror.stream.centos.org/10-stream/AppStream/x86_64/os/)
dnf "${dnf_options[@]}" install -y dnf-plugins-core curl git-core jq openssl container-selinux
if ! rpm -q docker-ce >/dev/null 2>&1; then
    dnf config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo
    dnf "${dnf_options[@]}" --setopt=install_weak_deps=False install -y docker-ce docker-ce-cli containerd.io
fi
for module in overlay br_netfilter; do
    if ! modprobe "$module"; then
        dnf "${dnf_options[@]}" install -y kernel kernel-modules-extra
        echo 'Matching kernel modules were installed. Reboot this VM and rerun install.sh.' >&2
        exit 1
    fi
done
printf 'overlay\nbr_netfilter\n' > /etc/modules-load.d/iot-p3.conf
printf 'net.ipv4.ip_forward = 1\n' > /etc/sysctl.d/90-iot-p3.conf
sysctl -p /etc/sysctl.d/90-iot-p3.conf >/dev/null
systemctl enable --now docker
docker info >/dev/null

download=$(mktemp -d)
trap 'rm -rf -- "$download"' EXIT
fetch() { curl -fsSL --retry 3 --connect-timeout 15 --max-time 300 "$1" -o "$2"; }
if ! command -v k3d >/dev/null || ! k3d version | grep -Fq "$K3D_VERSION"; then
    base="https://github.com/k3d-io/k3d/releases/download/$K3D_VERSION"
    fetch "$base/k3d-linux-amd64" "$download/k3d-linux-amd64"
    fetch "$base/checksums.txt" "$download/checksums.txt"
    # Upstream lists the binary as _dist/k3d-linux-amd64.
    (cd "$download"; awk '$2 ~ /(^|\/)k3d-linux-amd64$/ {print $1 "  k3d-linux-amd64"}' checksums.txt | sha256sum -c -)
    install -m 0755 "$download/k3d-linux-amd64" /usr/local/bin/k3d
fi
if ! command -v kubectl >/dev/null ||
   [[ $(kubectl version --client -o json | jq -r .clientVersion.gitVersion) != "$KUBECTL_VERSION" ]]; then
    base="https://dl.k8s.io/release/$KUBECTL_VERSION/bin/linux/amd64"
    fetch "$base/kubectl" "$download/kubectl"
    fetch "$base/kubectl.sha256" "$download/kubectl.sha256"
    (cd "$download"; printf '%s  kubectl\n' "$(cat kubectl.sha256)" | sha256sum -c -)
    install -m 0755 "$download/kubectl" /usr/local/bin/kubectl
fi
docker --version
k3d version
kubectl version --client
echo 'Tools installed. Run sudo bash p3/scripts/setup.sh next.'
