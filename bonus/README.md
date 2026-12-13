# Bonus: local GitLab

Use the same CentOS/K3d VM as Part 3, with 4 CPUs, 10 GiB RAM, 50 GiB disk,
and at least 20 GiB free before installation. Finish the mandatory GitHub
version-change demonstration first.
Repeat installation requires 10 GiB free when the existing release is present.

## Install

From the project root inside the VM:

```sh
sudo bash bonus/scripts/install.sh
sudo bash bonus/scripts/setup.sh
```

The official GitLab Helm chart installs Community Edition in namespace
`gitlab`. The pin is GitLab 19.6.4 / chart 10.6.5, the latest stable entry in
[the official chart index](https://charts.gitlab.io/index.yaml) on 2026-12-16.
The installer checks the current stable version and stops if the pin needs
review. Allow time for large image downloads and database initialization.

GitLab needs PostgreSQL, Redis, repository storage (Gitaly), and S3 object
storage (SeaweedFS). They all run locally in `gitlab`. Persistent volumes
preserve their data, and generated passwords stay in Kubernetes Secrets.
Runner, registry, monitoring, ingress, and certificate management are disabled.

## Open GitLab

In one VM terminal, keep this command running:

```sh
sudo KUBECONFIG=/root/.kube/iot-p3.yaml kubectl -n gitlab port-forward \
  --address=127.0.0.1 service/gitlab-webservice-default 8090:8181
```

Open `http://gitlab.localhost:8090`, username `root`. In another terminal,
retrieve the initial password privately:

```sh
sudo KUBECONFIG=/root/.kube/iot-p3.yaml kubectl -n gitlab get secret \
  gitlab-gitlab-initial-root-password -o jsonpath='{.data.password}' | base64 -d
echo
```

For a host browser, add `-L 8090:127.0.0.1:8090` to the Part 3 SSH tunnel.
HTTP remains on VM loopback and inside that tunnel.

## Create and use a repository

In GitLab, create a **blank public project** in the `root` namespace named
`ael-mouz-iot-config`. Do not initialize it with a README. Public visibility
allows Argo to read it without storing root credentials.

The following block is for that new, empty project. For an existing project,
clone it and use its existing `main` branch instead of initializing it again.
From the project root in another VM terminal:

```sh
git clone http://127.0.0.1:8090/root/ael-mouz-iot-config.git ../iot-gitlab-gitops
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

Switch the same Argo Application to this local repository:

```sh
sudo KUBECONFIG=/root/.kube/iot-p3.yaml kubectl apply --server-side \
  --field-manager=iot-bootstrap -f bonus/confs/project.yaml -f bonus/confs/application.yaml
sudo bash p3/scripts/verify.sh v1 "$(git -C ../iot-gitlab-gitops rev-parse HEAD)"
```

Argo uses Kubernetes DNS to reach GitLab directly; the browser port-forward
is only for access from the VM/host. Show the local GitLab URL in Argo.

Repeat the Part 3 tag edit, commit, and push using `../iot-gitlab-gitops` instead of
`../iot-gitops`. Verify v2 with its exact SHA, then restore v1 with another commit.
To return to the mandatory GitHub source, rerun `p3/scripts/setup.sh`.

## Files

| File | Purpose |
| --- | --- |
| `confs/versions.conf` | Helm, GitLab chart/application, and storage pins |
| `confs/namespace.yaml` | Dedicated `gitlab` namespace |
| `confs/gitlab-values.yaml` | Local HTTP, dependency connections, disabled extra components |
| `confs/gitlab-workloads.yaml` | Replicas, probes, resources, and persistence |
| `confs/postgresql/` | Separate Service and StatefulSet for the database |
| `confs/redis/` | Separate Service and StatefulSet for the cache/queues |
| `confs/object-storage/` | Separate Service and StatefulSet for SeaweedFS S3 |
| `confs/project.yaml` | Permit the local repository in `dev` |
| `confs/application.yaml` | Switch playground's source to local GitLab |
| `scripts/install.sh` | Install Helm and check the latest stable GitLab pin |
| `scripts/setup.sh` | Configure storage, Secrets, dependencies, and the chart |
| `scripts/render.sh` | Omit unused chart autoscalers for fixed single replicas |

Helm 3 is pinned for the executable post-renderer interface. Chart advisories
about HTTP, Helm 4, and PostgreSQL 17 remain visible; PostgreSQL 17 is supplied.
Use `kubectl -n gitlab get pods,pvc` with the root kubeconfig to inspect readiness.
A completed migration Job is expected. Do not delete PVCs or the K3d cluster
when rerunning the demonstration.
