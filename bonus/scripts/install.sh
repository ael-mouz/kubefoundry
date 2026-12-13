#!/usr/bin/env bash
set -Eeuo pipefail
[[ $EUID == 0 ]] || { echo 'Run with sudo.' >&2; exit 1; }
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$root/confs/versions.conf"
export PATH="/usr/local/bin:$PATH"
bash "$root/../p3/scripts/install.sh"
(( $(awk '/MemTotal/ {print $2}' /proc/meminfo) >= 9500000 )) || {
    echo 'Give this CentOS VM at least 10 GiB RAM before installing the bonus.' >&2; exit 1;
}
minimum_free_gib=20
if [[ -r /root/.kube/iot-p3.yaml ]] && command -v helm >/dev/null &&
   KUBECONFIG=/root/.kube/iot-p3.yaml helm -n gitlab status gitlab >/dev/null 2>&1; then
    minimum_free_gib=10
fi
(( $(df --output=avail -k / | tail -1) >= minimum_free_gib * 1048576 )) || {
    echo "At least $minimum_free_gib GiB free disk space is required before installing/updating GitLab." >&2; exit 1;
}
if ! command -v helm >/dev/null || [[ $(helm version --short) != "$HELM_VERSION"* ]]; then
    download=$(mktemp -d)
    trap 'rm -rf -- "$download"' EXIT
    archive="helm-$HELM_VERSION-linux-amd64.tar.gz"
    curl -fsSL --retry 3 "https://get.helm.sh/$archive" -o "$download/$archive"
    curl -fsSL --retry 3 "https://get.helm.sh/$archive.sha256sum" -o "$download/checksum"
    (cd "$download"; sha256sum -c checksum)
    tar -xzf "$download/$archive" -C "$download"
    install -m 0755 "$download/linux-amd64/helm" /usr/local/bin/helm
fi
helm repo add gitlab https://charts.gitlab.io/ --force-update
helm repo update gitlab
latest=$(helm search repo gitlab/gitlab --versions -o json | jq -r '[.[] | select(.name == "gitlab/gitlab")][0].version')
[[ $latest == "$GITLAB_CHART_VERSION" ]] || {
    echo "A newer stable GitLab chart is available: $latest. Review versions.conf and values before upgrading." >&2
    exit 1
}
echo "Helm ready. Latest stable GitLab chart: $GITLAB_CHART_VERSION (GitLab $GITLAB_VERSION)."
