#!/usr/bin/env bash
set -Eeuo pipefail
[[ $EUID == 0 ]] || { echo 'Run with sudo.' >&2; exit 1; }
[[ $# == 1 && ( $1 == v1 || $1 == v2 ) ]] || { echo 'Usage: change-version.sh v1|v2' >&2; exit 1; }
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
export PATH="/usr/local/bin:$PATH"
export KUBECONFIG=/root/.kube/iot-p3.yaml
export GIT_TERMINAL_PROMPT=0
bash "$root/scripts/access.sh"
repo=/root/.local/share/iot-bonus/gitops
umask 077
temporary=$(mktemp -d)
trap 'rm -rf -- "$temporary"' EXIT
cat > "$temporary/askpass" <<'EOF'
#!/usr/bin/env bash
case "$1" in
    *Username*) printf '%s\n' root ;;
    *Password*) /usr/local/bin/kubectl -n gitlab get secret gitlab-gitlab-initial-root-password -o jsonpath='{.data.password}' | base64 -d ;;
    *) exit 1 ;;
esac
EOF
chmod 0700 "$temporary/askpass"
export GIT_ASKPASS="$temporary/askpass"
bash "$root/../p3/scripts/change-version.sh" "$repo" "$1"
revision=$(git -C "$repo" rev-parse HEAD)
# A hard refresh requests an immediate comparison. Automated sync still applies Git.
kubectl -n argocd annotate application playground argocd.argoproj.io/refresh=hard --overwrite
bash "$root/scripts/verify.sh" "$1" "$revision"
