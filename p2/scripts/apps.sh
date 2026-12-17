#!/usr/bin/env bash
set -euo pipefail
export PATH="/usr/local/bin:$PATH"
ip=$1

# Vagrant can reconnect before K3s and Traefik are ready.
check_route() {
    curl -fs --retry 90 --retry-all-errors --retry-delay 2 --max-time 5 \
        -H "Host: $1" "http://$ip/" | grep -F "Hello from $2." >/dev/null
}

# Test both named hosts and the two fallback cases.
check_route app1.com app1
check_route app2.com app2
check_route unknown.example app3
check_route "$ip" app3

# A single HTTP response cannot confirm all three app2 replicas.
kubectl rollout status deployment --timeout=360s
