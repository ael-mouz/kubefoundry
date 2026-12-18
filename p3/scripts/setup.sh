#!/usr/bin/env bash
set -euo pipefail

# Use a dedicated kubeconfig for this lab and its GitLab bonus.
cd "$(dirname "$0")/../confs"
source versions.conf
export PATH="/usr/local/bin:$PATH"
export KUBECONFIG=/root/.kube/iot-p3.yaml

# Reuse the cluster so an existing GitLab volume stays intact.
if ! k3d cluster list -o json | jq -e '.[] | select(.name == "iot-p3")' >/dev/null; then
    k3d cluster create --config cluster.yaml --wait --timeout 180s
fi
umask 077
mkdir -p /root/.kube
k3d kubeconfig get iot-p3 > "$KUBECONFIG"
kubectl wait --for=condition=Ready node --all --timeout=180s

# Use server-side apply for Argo CD's large resource definitions.
apply() {
    GOMEMLIMIT=512MiB kubectl apply --server-side --field-manager=iot-bootstrap "$@"
}
apply -f namespaces.yaml
apply -n argocd -f "$ARGOCD_MANIFEST"
kubectl -n argocd patch service argocd-server --patch-file argocd/service-patch.yaml
kubectl -n argocd rollout status deployment argocd-repo-server argocd-server --timeout=5m

# Authorize the repository before creating the application.
apply -f argocd/project.yaml -f argocd/application.yaml
repo=$(kubectl -n argocd get application playground -o jsonpath='{.spec.source.repoURL}')
revision=$(git ls-remote --exit-code "$repo" refs/heads/main | cut -f1)
bash ../scripts/verify.sh current "$revision"
