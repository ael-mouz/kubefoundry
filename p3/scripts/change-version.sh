#!/usr/bin/env bash
set -Eeuo pipefail
[[ $# == 2 && ( $2 == v1 || $2 == v2 ) ]] || {
    echo 'Usage: change-version.sh /path/to/GitOps-working-copy v1|v2' >&2; exit 1;
}
repo=$(git -C "$1" rev-parse --show-toplevel)
[[ $(git -C "$repo" branch --show-current) == main ]] || { echo 'Check out main first.' >&2; exit 1; }
[[ -z $(git -C "$repo" status --porcelain) ]] || { echo 'Commit or stash existing changes first.' >&2; exit 1; }
manifest=p3/confs/app/deployment.yaml
grep -Eq 'image: wil42/playground:v[12]$' "$repo/$manifest" || { echo 'Playground manifest not found.' >&2; exit 1; }
sed -i -E "s#image: wil42/playground:v[12]#image: wil42/playground:$2#" "$repo/$manifest"
if git -C "$repo" diff --quiet; then
    echo "Already committed at $2."
else
    git -C "$repo" add -- "$manifest"
    git -C "$repo" commit -m "Deploy playground $2"
fi
git -C "$repo" push origin main
echo "Pushed $2 at $(git -C "$repo" rev-parse HEAD). Wait for Argo CD, then run verify.sh with this SHA."
