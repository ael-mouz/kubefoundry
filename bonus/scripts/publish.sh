#!/usr/bin/env bash
set -Eeuo pipefail
[[ $EUID == 0 ]] || { echo 'Run with sudo.' >&2; exit 1; }
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$root/../p3/scripts/kube.sh"
export PATH="/usr/local/bin:$PATH"
export KUBECONFIG=/root/.kube/iot-p3.yaml
export GIT_TERMINAL_PROMPT=0
repo=/root/.local/share/iot-bonus/gitops
curl -fsS --max-time 10 http://127.0.0.1:8090/-/readiness >/dev/null || {
    echo 'Run bonus setup and access.sh before publishing.' >&2; exit 1;
}
if ! curl -fsS --max-time 10 http://127.0.0.1:8090/api/v4/projects/root%2Fael-mouz-iot-config >/dev/null 2>&1; then
    kubectl -n gitlab exec -i deployment/gitlab-toolbox -c toolbox -- gitlab-rails runner - < "$root/confs/create-project.rb"
fi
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
mkdir -p "$repo/p3/confs/app"
if [[ ! -d $repo/.git ]]; then
    git -C "$repo" init -b main
    git -C "$repo" config user.name ael-mouz
    git -C "$repo" config user.email ael-mouz@users.noreply.github.com
    git -C "$repo" remote add origin http://127.0.0.1:8090/root/ael-mouz-iot-config.git
    cp "$root/../p3/confs/app/"*.yaml "$repo/p3/confs/app/"
    git -C "$repo" add p3/confs/app
    git -C "$repo" commit -m 'Deploy playground v1 from local GitLab'
fi
git -C "$repo" push -u origin main
apply_manifest -f "$root/confs/project.yaml"
# Reuse the existing Application so two controllers never own the same Deployment.
apply_manifest -f "$root/confs/application.yaml"
kubectl -n argocd annotate application playground argocd.argoproj.io/refresh=hard --overwrite
revision=$(git -C "$repo" rev-parse HEAD)
bash "$root/scripts/verify.sh" current "$revision"
echo "Local GitOps working copy: $repo"
