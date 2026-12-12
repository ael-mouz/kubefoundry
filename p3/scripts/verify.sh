#!/usr/bin/env bash
set -Eeuo pipefail
trap 'echo "Part 3 verification failed at line $LINENO" >&2' ERR
[[ $EUID == 0 ]] || { echo 'Run with sudo.' >&2; exit 1; }
export PATH="/usr/local/bin:$PATH"
export KUBECONFIG=/root/.kube/iot-p3.yaml
expected=${1:-current}
application=playground
expected_revision=${2:-}
[[ $# -le 2 ]] || { echo 'Usage: verify.sh [v1|v2|current] [commit-SHA]' >&2; exit 1; }
[[ -z $expected_revision || $expected_revision =~ ^[0-9a-f]{40}$ ]] || {
    echo 'Expected revision must be a full commit SHA.' >&2; exit 1;
}
[[ "$expected" == v1 || "$expected" == v2 || "$expected" == current ]] || {
    echo 'Usage: sudo bash verify.sh [v1|v2|current]' >&2; exit 1;
}
kubectl get ns argocd dev
for ((attempt=0; attempt<180; attempt++)); do
    status=$(kubectl -n argocd get application "$application" -o json)
    version=$expected
    if [[ "$expected" == current ]]; then
        image=$(kubectl -n dev get deployment playground -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null || true)
        version=${image##*:}
        [[ "$version" == v1 || "$version" == v2 ]] || { sleep 3; continue; }
    fi
    if jq -e --arg revision "$expected_revision" \
        '.status.sync.status == "Synced" and .status.health.status == "Healthy" and
         ($revision == "" or .status.sync.revision == $revision)' \
        <<< "$status" >/dev/null &&
       curl -fsS --connect-timeout 2 --max-time 5 http://127.0.0.1:8888/ 2>/dev/null |
        jq -e --arg version "$version" '.status == "ok" and .message == $version' >/dev/null; then
        kubectl -n dev get pods -o wide
        kubectl -n dev get deployment playground -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'
        kubectl -n argocd get application "$application"
        jq -r '.status.sync.revision' <<< "$status"
        curl -fsS --connect-timeout 2 --max-time 5 http://127.0.0.1:8888/
        echo
        echo "Verified: Argo CD Synced/Healthy and HTTP response $version."
        exit 0
    fi
    sleep 3
done
kubectl -n argocd get application "$application" -o yaml >&2
kubectl -n dev get pods >&2
echo "Timed out waiting for GitOps deployment $expected." >&2
exit 1
