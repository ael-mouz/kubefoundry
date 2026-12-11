#!/usr/bin/env bash
set -Eeuo pipefail
export PATH="/usr/local/bin:$PATH"
trap 'echo "App deployment failed at line $LINENO" >&2; journalctl -u k3s --no-pager -n 40 >&2 || true' ERR

kubectl -n default create configmap app-pages \
    --from-file=index.html=/tmp/iot-index.html \
    --from-file=main.css=/tmp/iot-main.css \
    --dry-run=client -o yaml | kubectl apply -f -
for app in app1 app2 app3; do
    kubectl apply -f "/tmp/iot-$app-deployment.yaml" -f "/tmp/iot-$app-service.yaml"
done
kubectl apply -f /tmp/iot-ingress.yaml
for app in app1 app2 app3; do
    kubectl -n default rollout status "deployment/$app" --timeout=360s
done
for ((attempt=0; attempt<120; attempt++)); do
    if kubectl -n kube-system --request-timeout=5s get deployment traefik >/dev/null 2>&1; then break; fi
    sleep 3
done
kubectl -n kube-system rollout status deployment/traefik --timeout=360s

check_route() {
    curl -fsS --connect-timeout 2 --max-time 5 -H "Host: $1" \
        http://192.168.56.110/ | grep -Fq "Hello from $2."
}
for ((attempt=0; attempt<120; attempt++)); do
    if check_route app1.com app1 2>/dev/null &&
       check_route app2.com app2 2>/dev/null &&
       check_route unknown.example app3 2>/dev/null; then break; fi
    sleep 3
done
check_route app1.com app1
check_route app2.com app2
check_route unknown.example app3
kubectl get nodes -o wide
kubectl -n default get deployments,pods,services,ingress -l project=iot-p2
