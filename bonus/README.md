# Local GitLab

Complete [Part 3](../p3/README.md) first on a Rocky Linux 10 x86-64 VM sized for both
services (4 CPUs, 10 GiB RAM, 50 GiB disk). Keep the K3d cluster running.

## Make shortcuts

From the project root, run `make bonus-up`. Keep `make bonus-forward` running
in another terminal unless a GitLab port-forward already exists. For a new
project, create the blank public repository described below, run `make bonus-clone`
once and use `make bonus-seed` to push v1. The clone lives at `~/iot-gitlab-gitops`
inside the VM. Skip seeding for an existing repository.

Run `make bonus-connect` to switch Argo to GitLab, then `make bonus-defense`.
The `bonus-publish-v2` and `bonus-publish-v1` targets commit, push and verify
the selected version. Use `make p3-up` to return to GitHub.

## Deploy

From the project root in the VM, run `sudo bash bonus/scripts/setup.sh`.
The official [GitLab CE container](https://docs.gitlab.com/install/docker/installation/)
bundles PostgreSQL, Redis and Gitaly. The subject requires the latest release.
A pod restart can pull a newer release. Back up before upgrades
and follow GitLab's supported upgrade path.

In `confs/gitlab/`, edit `deployment.yaml` for the image and GitLab settings,
`service.yaml` for cluster access and `storage.yaml` for persistent storage.
K3s local storage survives pod replacement. Deleting the cluster can destroy
the data. This setup is for a fresh cluster and does not migrate Helm data.

## Open GitLab

After setup, run this in a host terminal and leave it open. Replace
`USER@VM_ADDRESS` with your SSH destination. After a reboot, rerun setup first.

```sh
ssh -t -L 8090:127.0.0.1:8090 USER@VM_ADDRESS 'sudo KUBECONFIG=/root/.kube/iot-p3.yaml /usr/local/bin/kubectl -n gitlab port-forward service/gitlab 8090:8090'
```

Open [GitLab](http://gitlab.localhost:8090) and sign in as `root`. On first
setup, retrieve the initial password privately in the VM and change it.

```sh
sudo KUBECONFIG=/root/.kube/iot-p3.yaml /usr/local/bin/kubectl -n gitlab exec deployment/gitlab -- grep '^Password:' /etc/gitlab/initial_root_password
```

## Create and use a repository

In GitLab, create a **blank public project** in the `root` namespace named
`ael-mouz-iot-config`. Do not initialize it with a README. Public visibility
allows Argo to read it without storing root credentials.

The following block is for that new, empty project. For an existing project,
clone it and use its existing `main` branch instead of initializing it again.
From the project root in another VM terminal:

```sh
git clone http://gitlab.localhost:8090/root/ael-mouz-iot-config.git ../iot-gitlab-gitops
git -C ../iot-gitlab-gitops config user.name ael-mouz
git -C ../iot-gitlab-gitops config user.email ael-mouz@users.noreply.github.com
git -C ../iot-gitlab-gitops switch -c main
mkdir -p ../iot-gitlab-gitops/p3/confs/app
cp p3/confs/app/*.yaml ../iot-gitlab-gitops/p3/confs/app/
git -C ../iot-gitlab-gitops add p3/confs/app
git -C ../iot-gitlab-gitops commit -m 'Deploy playground v1'
git -C ../iot-gitlab-gitops push -u origin main
```

Use the root credentials when Git prompts. Show the committed files in the UI.

## Switch Argo CD to GitLab

For an existing installation, skip project creation. Run from the project root
with the local clone on the same commit as GitLab main.

```sh
sudo KUBECONFIG=/root/.kube/iot-p3.yaml /usr/local/bin/kubectl apply --server-side \
  --field-manager=iot-bootstrap -f bonus/confs/argocd/project.yaml -f bonus/confs/argocd/application.yaml
sudo bash p3/scripts/verify.sh current "$(git -C ../iot-gitlab-gitops rev-parse HEAD)"
```

Argo uses Kubernetes DNS to reach GitLab directly; the browser port-forward
is only for access from the VM/host. Show the local GitLab URL in Argo.

Repeat the Part 3 tag edit, commit, and push using `../iot-gitlab-gitops` instead of
`../iot-gitops`. Verify v2 with its exact SHA, then restore v1 with another commit.
To return to the mandatory GitHub source, rerun `p3/scripts/setup.sh`.
