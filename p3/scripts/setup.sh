#!/usr/bin/env bash
set -Eeuo pipefail
trap 'echo "Part 3 setup failed at line $LINENO" >&2' ERR
[[ $EUID == 0 ]] || { echo 'Run with sudo.' >&2; exit 1; }
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$root/confs/versions.conf"
source "$root/scripts/kube.sh"
export PATH="/usr/local/bin:$PATH"
export KUBECONFIG=/root/.kube/iot-p3.yaml
[[ $# == 0 ]] || { echo 'Usage: sudo bash p3/scripts/setup.sh' >&2; exit 1; }
docker info >/dev/null
if ! k3d cluster list -o json | jq -e '.[] | select(.name == "iot-p3")' >/dev/null; then
    k3d cluster create --config "$root/confs/cluster.yaml" --wait --timeout 180s
fi
install -d -m 0700 /root/.kube
k3d kubeconfig get iot-p3 > "$KUBECONFIG"
chmod 0600 "$KUBECONFIG"
deadline=$((SECONDS + 180))
until kubectl get --raw=/readyz --request-timeout=5s >/dev/null 2>&1; do
    (( SECONDS < deadline )) || { echo 'Kubernetes API did not become ready.' >&2; exit 1; }
    sleep 3
done
kubectl wait --for=condition=Ready node --all --timeout=180s
apply_manifest -f "$root/confs/argocd-namespace.yaml" -f "$root/confs/dev-namespace.yaml"
apply_manifest -n argocd \
    -f "https://raw.githubusercontent.com/argoproj/argo-cd/$ARGOCD_VERSION/manifests/install.yaml"
kubectl -n argocd patch service argocd-server --type merge --patch-file "$root/confs/argocd-service.yaml"
kubectl -n argocd wait --for=condition=Available deployment --all --timeout=600s
kubectl -n argocd rollout status statefulset/argocd-application-controller --timeout=600s
apply_manifest -f "$root/confs/project.yaml"
repo_url=$(kubectl -n argocd get appproject iot-p3 -o jsonpath='{.spec.sourceRepos[0]}')
revision=$(GIT_TERMINAL_PROMPT=0 git ls-remote --exit-code "$repo_url" refs/heads/main | awk '{print $1}')
apply_manifest -f "$root/confs/application.yaml"
bash "$root/scripts/verify.sh" current "$revision"
echo 'Argo CD: https://localhost:8080 (user: admin)'
echo 'Retrieve password locally: sudo KUBECONFIG=/root/.kube/iot-p3.yaml /usr/local/bin/kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d; echo'
echo 'App: http://localhost:8888'
