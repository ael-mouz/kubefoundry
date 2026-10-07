#!/usr/bin/env bash
set -Eeuo pipefail
[[ $EUID == 0 ]] || { echo 'Run with sudo.' >&2; exit 1; }
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$root/confs/versions.conf"
export PATH="/usr/local/bin:$PATH"
export KUBECONFIG=/root/.kube/iot-p3.yaml
kubectl -n gitlab get pods,pvc
kubectl -n gitlab wait --for=condition=Available deployment --all --timeout=180s
for workload in postgresql redis object-storage gitlab-gitaly; do
    kubectl -n gitlab rollout status "statefulset/$workload" --timeout=180s
done
kubectl -n gitlab get deployment gitlab-webservice-default -o json | jq -e \
    --arg tag ":v$GITLAB_VERSION" \
    '.spec.template.spec.containers[] | select(.name == "webservice") | .image | endswith($tag)' >/dev/null
curl -fsS 'http://127.0.0.1:8090/-/readiness?all=1' | jq -e '.status == "ok"'
kubectl -n argocd get application playground -o json | jq -e \
    '.spec.project == "iot-bonus" and (.spec.source.repoURL | startswith("http://gitlab-webservice-default.gitlab.svc.cluster.local:8181/"))' >/dev/null
bash "$root/../p3/scripts/verify.sh" "${1:-current}" "${2:-}"
echo "Verified local GitLab source; expected GitLab release $GITLAB_VERSION."
