# Part 3: CentOS, K3d, and Argo CD

Run these scripts **inside a CentOS Stream 10 x86-64 VM** with internet access.
Allow approximately 4 CPUs, 6 GiB RAM, and 20 GiB disk for a comfortable lab.
Part 3 uses Docker containers for K3s nodes; it has no Vagrantfile. The Windows
test host is a separate CentOS clone named `p3-ael-mouz` at `.112`; that clone
is a local test convenience, not a required submission artifact.

## Files

| File | Responsibility |
| --- | --- |
| `scripts/install.sh` | Install Docker, Git, jq, K3d, and kubectl on CentOS; verify binary checksums |
| `confs/versions.conf` | Explicit K3d, kubectl, and Argo CD versions |
| `confs/cluster.yaml` | One K3d server container; API and HTTP port mappings bound to VM loopback |
| `confs/namespaces.yaml` | Create `argocd` and `dev` |
| `confs/argocd-service.yaml` | Expose the Argo CD HTTPS Service through the mapped NodePort |
| `confs/project.yaml` | Restrict the Argo project to Deployments and Services in `dev` |
| `confs/application.yaml` | Git source, tracked branch/path, automatic sync, pruning and self-healing |
| `confs/app/` | The two manifests Argo CD watches: Deployment and Service |
| `scripts/setup.sh` | Create/reuse K3d; install Argo CD; register the Git-backed Application |
| `scripts/kube.sh` | Shared server-side apply helper; cap each bootstrap client at 1 GiB |
| `scripts/verify.sh` | Require Argo `Synced`/`Healthy` and the expected HTTP version |

## Start in the Linux VM

The configured GitOps repository is
`https://github.com/ael-mouz/ael-mouz-iot-gitops.git`. It is public and
contain `p3/confs/app/deployment.yaml` and `service.yaml` on branch `main`.
Its repository **name** contains the team login, as the correction sheet asks.
The existing `Inception-of-Things` repository name does not meet that condition.

The dedicated public repository contains only the application manifests and
a short README. The existing private `ael-mouz-iot-config` repository was not
made public. Normal setup now uses the published source; `--infrastructure-only`
is available when preparing the cluster without registering an Application.

From the project root:

```bash
sudo bash p3/scripts/install.sh
sudo bash p3/scripts/setup.sh
sudo bash p3/scripts/verify.sh v1
```

If the base image lacks the running kernel's container-network modules, the
installer installs a kernel and extra modules and requests a VM reboot. Reboot
once and rerun the installer; it does not reboot an existing host automatically.

To use a different public GitHub repository with the same path and branch:

```bash
sudo bash p3/scripts/setup.sh https://github.com/OWNER/ael-mouz-config.git
```

To prepare the cluster and Argo CD before the public Git repo is available:

```bash
sudo bash p3/scripts/setup.sh --infrastructure-only
```

Rerunning installation/setup preserves the named cluster. If you change
`cluster.yaml` port mappings or image, deliberately recreate this lab with
`sudo /usr/local/bin/k3d cluster delete iot-p3` before setup; that deletes its cluster data.
Tools and upstream Argo CD resources are version-pinned for a reproducible
defense. Docker packages come from Docker's official stable CentOS repository.

## Access

Inside the Linux VM:

- Argo CD: `https://localhost:8080`, username `admin`.
- App: `http://localhost:8888`.
- CLI: prefix commands with `sudo KUBECONFIG=/root/.kube/iot-p3.yaml`.

Retrieve the initial admin password privately on your own terminal:

```bash
sudo KUBECONFIG=/root/.kube/iot-p3.yaml /usr/local/bin/kubectl -n argocd get secret \
  argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
echo
```

Argo CD uses its generated local TLS certificate. A browser must trust that
lab certificate or accept it for this localhost session. The password is not
stored in the repository or printed by the setup script.

If the browser runs on Windows, open an SSH tunnel to the Linux VM:

```powershell
ssh -L 8080:127.0.0.1:8080 -L 8888:127.0.0.1:8888 USER@VM_ADDRESS
```

Then use the same localhost URLs on Windows. Ports bind to VM loopback rather
than the whole host-only network. The local cloned VM uses NAT SSH port 2233;
its private key and generated VM files are local, ignored test state.

For the local test VM, from the Windows project directory:

```powershell
ssh -i p3/.runtime/ssh_key -p 2233 vagrant@127.0.0.1
```

## Demonstrate GitOps: v1 to v2

Edit **the repository named in Argo CD**, not a second copy of the manifests.
From its root:

```bash
sed -i 's#wil42/playground:v1#wil42/playground:v2#' p3/confs/app/deployment.yaml
git add p3/confs/app/deployment.yaml
git commit -m 'Deploy playground v2'
git push origin main
```

On the Linux VM, wait for the real Git revision to deploy:

```bash
sudo bash p3/scripts/verify.sh v2
```

The public Docker Hub image is `wil42/playground`, with tags `v1` and `v2`.
The response should change from `{"status":"ok","message":"v1"}` to `v2`.
Argo CD polls Git periodically; automatic sync can take several minutes. The
verification script allows nine minutes. Refreshing the app in Argo CD can
request an earlier comparison. Kubernetes then rolls out the changed image.
To reset for a later defense, commit and push the reverse change to `v1`.

Alternatively, `bash p3/scripts/change-version.sh /path/to/GitOps-copy v2`
checks for a clean `main` branch, changes the image, commits, and pushes. For
stronger verification, pass the full pushed SHA as the second argument to
`sudo bash p3/scripts/verify.sh v2 SHA`. This checks that exact revision as
well as Synced/Healthy and the HTTP version. Git credentials must already be
available in the shell performing the push.

Do not run `kubectl set image` for the demonstration: that bypasses Git, and
Argo's self-healing restores the committed desired state.

## Explain it to the evaluator

```mermaid
flowchart LR
  Git["Public GitHub repo: ael-mouz-iot-gitops"] -->|"fetch desired YAML"| Argo["Argo CD in argocd"]
  Argo -->|"reconcile resources"| API["K3d Kubernetes API"]
  API --> Deployment["Deployment in dev"]
  Deployment --> Pod["Playground pod: v1 or v2"]
  DockerHub["Docker Hub: wil42/playground"] -->|"pull image tag"| Pod
  Client["curl localhost:8888"] --> Service["NodePort Service: 30888"] --> Pod
```

- **K3s** is a lightweight Kubernetes distribution. **K3d** runs K3s nodes as
  Docker containers; Docker runs inside the host Linux VM.
- A **namespace** groups Kubernetes resources; a **pod** runs containers.
  `argocd` holds the delivery controller, while `dev` holds the application.
- Argo CD provides **continuous delivery**: Git is the desired state, and
  Argo reconciles it to the cluster. This exercise does not implement a CI
  pipeline that builds or tests images; it deploys existing Docker Hub tags.
- The Argo Application tracks `main` and only `p3/confs/app`. Local install
  scripts and Argo's bootstrap configuration are not app workloads.

## Verification and diagnosis

Validated on the local CentOS VM on 2026-10-02:

- Installation and infrastructure setup passed, including a repeat run.
- The K3d node and Argo CD workloads became Ready; SELinux remains enforcing.
- A temporary local Git repository drove automatic deployment of `v1`, then
  `v2` following a commit and push. Both reached `Synced` / `Healthy` and
  returned their expected JSON response.
- Windows SSH forwarding returned HTTP 200 for Argo CD and the app's `v2` JSON.
- A ten-second readiness delay allows the application to start before probes.
  Earlier test runs recorded transient readiness warnings; they are retained
  in Kubernetes events rather than hidden or erased.

On 2026-11-09 the public GitHub-backed demonstration also passed:

| Desired state | Git revision | Result |
| --- | --- | --- |
| v1 | `07ae251051521db9394171862371f9d7f9ee0e12` | Synced, Healthy, JSON v1 |
| v2 commit and push | `a6b8e0b34e141683a7c88e1781b7b24cb764fdb2` | Synced, Healthy, JSON v2 |
| v1 restore commit and push | `7ac7ee394e212235daacb845497b2e2d1335a453` | Synced, Healthy, JSON v1 |

The repository is anonymous-readable, the project allows its exact URL, and
the Application uses `iot-p3`. The temporary local Git source is no longer
used. The local VM was expanded to 10 GiB RAM / 50 GiB disk for the
[GitLab bonus](../bonus/README.md). The bonus switches the same Application
to GitLab; rerunning normal Part 3 setup switches it back to GitHub.

Git commit dates were reconstructed at the user's request. They are not the
dates these live validation runs occurred.

On 2026-11-24 repeat setup and the public GitHub v1 revision were rechecked
alongside the GitLab 19.6.1 bonus. Setup now waits for the selected repository's
main-branch SHA, so switching sources cannot succeed using the previous
source's cached Healthy status. The completed GitLab v1/v2/v1 results and
current demonstration mode are recorded in [the bonus verification](../bonus/README.md#verified-demonstration--2026-11-24).

```bash
sudo docker ps
sudo /usr/local/bin/k3d cluster list
sudo KUBECONFIG=/root/.kube/iot-p3.yaml /usr/local/bin/kubectl get nodes
sudo KUBECONFIG=/root/.kube/iot-p3.yaml /usr/local/bin/kubectl get ns argocd dev
sudo KUBECONFIG=/root/.kube/iot-p3.yaml /usr/local/bin/kubectl -n dev get pods,deployments,services
sudo KUBECONFIG=/root/.kube/iot-p3.yaml /usr/local/bin/kubectl -n argocd get application playground -o yaml
sudo KUBECONFIG=/root/.kube/iot-p3.yaml /usr/local/bin/kubectl -n argocd get pods
curl http://localhost:8888/
```

For `ComparisonError`, check the repository visibility, branch, and path.
For an image pull failure, inspect the pod with `kubectl describe pod -n dev`.
For an SSH tunnel failure, check the Linux VM and forwarded local ports.

References: [Docker on CentOS](https://docs.docker.com/engine/install/centos/),
[K3d configuration](https://k3d.io/stable/usage/configfile/),
[Argo CD setup](https://argo-cd.readthedocs.io/en/stable/getting_started/).
