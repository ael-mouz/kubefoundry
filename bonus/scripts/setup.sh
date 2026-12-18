#!/usr/bin/env bash
set -euo pipefail

# Reuse the Part 3 cluster.
cd "$(dirname "$0")/../confs"
export PATH="/usr/local/bin:$PATH"
export KUBECONFIG=/root/.kube/iot-p3.yaml

# GitLab creates its database on the first boot.
kubectl apply -f namespace.yaml
kubectl -n gitlab apply -f gitlab/
kubectl -n gitlab rollout status deployment/gitlab --timeout=30m
