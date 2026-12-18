#!/usr/bin/env bash
set -euo pipefail
export PATH="/usr/local/bin:$PATH"
export KUBECONFIG=/root/.kube/iot-p3.yaml

# Wait for the requested Git revision before checking the rollout.
app=application/playground
if [[ -n ${2:-} ]]; then
    kubectl -n argocd wait "$app" --for=jsonpath='{.status.sync.revision}'="$2" --timeout=9m
fi
kubectl -n argocd wait "$app" --timeout=9m \
    --for=jsonpath='{.status.sync.status}'=Synced \
    --for=jsonpath='{.status.health.status}'=Healthy
kubectl -n dev rollout status deployment/playground --timeout=5m

# Compare the live response with the requested tag or the deployed image.
version=${1:-current}
if [[ $version == current ]]; then
    image=$(kubectl -n dev get deployment playground -o jsonpath='{.spec.template.spec.containers[0].image}')
    version=${image##*:}
fi

# A rolling update can briefly serve the previous pod after Kubernetes reports Ready.
matches=0
for attempt in {1..30}; do
    if curl -fs --max-time 5 http://127.0.0.1:8888/ |
        jq -e --arg version "$version" '.status == "ok" and .message == $version' >/dev/null; then
        matches=$((matches + 1))
        if [[ $matches == 3 ]]; then exit 0; fi
    else
        matches=0
    fi
    sleep 2
done
echo "Port 8888 did not serve $version" >&2
exit 1
