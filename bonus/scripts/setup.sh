#!/usr/bin/env bash
set -Eeuo pipefail
trap 'echo "Bonus setup failed at line $LINENO. Inspect kubectl -n gitlab get pods,jobs,pvc." >&2' ERR
[[ $EUID == 0 ]] || { echo 'Run with sudo.' >&2; exit 1; }
(( $(awk '/MemTotal/ {print $2}' /proc/meminfo) >= 9500000 )) || {
    echo 'Give this CentOS VM at least 10 GiB RAM before setting up GitLab.' >&2; exit 1;
}
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$root/confs/versions.conf"
source "$root/../p3/scripts/kube.sh"
export PATH="/usr/local/bin:$PATH"
export KUBECONFIG=/root/.kube/iot-p3.yaml
[[ -r $KUBECONFIG ]] || { echo 'Run Part 3 setup first.' >&2; exit 1; }
deadline=$((SECONDS + 180))
until kubectl get --raw=/readyz --request-timeout=5s >/dev/null 2>&1; do
    (( SECONDS < deadline )) || { echo 'Kubernetes API did not become ready.' >&2; exit 1; }
    sleep 3
done
kubectl wait --for=condition=Ready node --all --timeout=180s
kubectl get nodes
apply_manifest -f "$root/confs/namespace.yaml"
apply_manifest -f "https://raw.githubusercontent.com/rancher/local-path-provisioner/$LOCAL_PATH_VERSION/deploy/local-path-storage.yaml"
kubectl -n local-path-storage rollout status deployment/local-path-provisioner --timeout=180s
umask 077
temporary=$(mktemp -d)
trap 'rm -rf -- "$temporary"' EXIT
if ! kubectl -n gitlab get secret gitlab-lab-dependencies >/dev/null 2>&1; then
    for name in postgres redis object; do
        printf '%s' "$(openssl rand -hex 24)" > "$temporary/$name-password"
    done
    kubectl -n gitlab create secret generic gitlab-lab-dependencies \
        --from-file="postgres-password=$temporary/postgres-password" \
        --from-file="redis-password=$temporary/redis-password" \
        --from-file="object-password=$temporary/object-password"
fi
object_password=$(kubectl -n gitlab get secret gitlab-lab-dependencies -o jsonpath='{.data.object-password}' | base64 -d)
[[ -n $object_password ]] || { echo 'Object-storage password is missing from the existing lab Secret.' >&2; exit 1; }
cat > "$temporary/connection" <<EOF
provider: AWS
region: us-east-1
aws_access_key_id: gitlab
aws_secret_access_key: $object_password
endpoint: http://object-storage.gitlab.svc.cluster.local:8333
path_style: true
aws_signature_version: 4
EOF
cat > "$temporary/s3cfg" <<EOF
[default]
access_key = gitlab
secret_key = $object_password
host_base = object-storage.gitlab.svc.cluster.local:8333
host_bucket = object-storage.gitlab.svc.cluster.local:8333
use_https = False
bucket_location = us-east-1
EOF
kubectl -n gitlab create secret generic gitlab-object-storage \
    --from-file="$temporary/connection" --from-file="$temporary/s3cfg" \
    --dry-run=client -o yaml | apply_manifest -f -
unset object_password
apply_manifest -f "$root/confs/postgresql" -f "$root/confs/redis" -f "$root/confs/object-storage"
for dependency in postgresql redis object-storage; do
    kubectl -n gitlab rollout status "statefulset/$dependency" --timeout=600s
done
systemd-run --scope --quiet --property=MemoryMax=2G \
    /usr/bin/env GOMEMLIMIT=768MiB /usr/local/bin/helm \
    upgrade --install gitlab gitlab/gitlab --namespace gitlab \
    --version "$GITLAB_CHART_VERSION" \
    --values "$root/confs/gitlab-values.yaml" --values "$root/confs/gitlab-workloads.yaml" \
    --post-renderer /usr/bin/bash --post-renderer-args "$root/scripts/render.sh" \
    --wait --wait-for-jobs --timeout 60m
echo 'GitLab is ready. Follow bonus/README.md to open the UI and create the GitOps repository.'
