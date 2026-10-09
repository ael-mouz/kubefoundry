# Part 3: explanation panel and presentation notes

Board: https://www.figma.com/board/lS3xINfq22Ek4Bf0nimknI

These notes accompany the five editable Part 3 diagrams already added to the
board. The separate on-board explanation panel could not be written because
the Figma Starter MCP limit was reached. This is its prepared content.

## 01. Architecture: explain the layers

Windows is the operator workstation. The coursework environment is a CentOS
Stream 10 Linux VM. Part 3 has no Vagrantfile. Docker runs inside CentOS, and
K3d creates a K3s server as a Docker container. The cluster is named `iot-p3`,
with one server and zero agents. K3s supplies Kubernetes; K3d manages its
containerized nodes.

Two namespaces separate responsibilities. `argocd` contains Argo CD's server,
repository server, application controller, ApplicationSet controller, Redis,
Dex, and notifications controller. `dev` contains the playground Deployment,
its pod, and its Service. Namespaces are resource scopes; both share one node.

Argo CD fetches YAML from GitHub and applies it through the Kubernetes API.
The kubelet pulls `wil42/playground:v1` or `:v2` from Docker Hub and starts the
container. GitHub stores deployment intent; Docker Hub stores container images.
This exercise is continuous delivery using existing images. It does not build
images or implement a CI testing pipeline.

## 02. Bootstrap: explain script responsibilities

Run `sudo bash p3/scripts/install.sh` inside CentOS. It installs Docker and
tools, enables Docker, prepares kernel networking, and checks the downloaded
K3d and kubectl binary checksums. Version pins are in `confs/versions.conf`.

Run `sudo bash p3/scripts/setup.sh` after the public repository exists. Setup
creates or reuses the cluster, waits for its node, creates both namespaces,
installs pinned Argo CD, exposes its HTTPS Service, waits for its workloads,
then creates the project and Application. `--infrastructure-only` prepares
the cluster without registering the public Git source.

`confs/project.yaml` restricts the project's source to HTTPS GitHub URLs and
its destination to the local cluster's `dev` namespace. Allowed application
resource kinds are Deployments and Services. This project restriction does
not reduce Argo CD's installation-wide controller permissions.

## 03. GitOps: explain the v1-to-v2 flow

The Application tracks branch `main`, path `p3/confs/app`, in the configured
public repository. Change the Deployment image from `v1` to `v2`, commit, and
push. Argo CD periodically checks Git, detects the new desired state, and
automatically syncs it. Kubernetes creates a new ReplicaSet and pod, waits for
readiness, then retires the old pod. The new HTTP response identifies `v2`.

`Synced` means live resource configuration matches Git. `Healthy` means the
managed workload is healthy. The verifier also checks the application's JSON
response, because configuration sync alone does not prove working traffic.

`selfHeal: true` restores managed configuration changed directly in the
cluster. `prune: true` removes tracked resources deleted from Git. To roll
back for the demonstration, commit and push the image change back to `v1`.
Changing the live image with kubectl bypasses the required Git demonstration.

## 04. Configuration: explain what Argo watches

The installation scripts and bootstrap YAML create the environment. Argo CD
watches only `p3/confs/app/deployment.yaml` and `service.yaml` for this
Application. Editing `cluster.yaml` in Git does not automatically reconfigure
K3d. The Deployment owns the image, replica count, resources, and readiness.
The Service selects `app=playground` and exposes NodePort `30888`.

## 05. Access: explain every port

Windows app request: `localhost:8888` → SSH forward → CentOS loopback `8888`
→ Docker published port → K3s NodePort `30888` → Service port `8888` → ready
pod target port `8888`.

Windows Argo UI request: `https://localhost:8080` → SSH forward → CentOS
loopback `8080` → Docker published port → NodePort `30443` → Argo Service
HTTPS port `443` → Argo server target port `8080`.

The Kubernetes API is exposed on CentOS loopback `6550`; it is separate from
both browser ports. Admin kubeconfig is `/root/.kube/iot-p3.yaml`. Retrieve the
initial Argo admin password locally with the command in `p3/README.md`.
Credentials are not part of the diagrams or public manifests.

## Demonstration status and evaluator script

Validated: CentOS installation and repeat setup, Ready cluster and Argo
workloads, and automatic local Git deployment `v1 → v2 → v1` with correct JSON
responses. Windows SSH forwarding also passed. SELinux remains enforcing.
Earlier startup and rollout tests recorded transient readiness warnings; a
ten-second readiness delay was added. Those events have not been erased.

Validated on 2026-11-09: the public repository
`https://github.com/ael-mouz/ael-mouz-iot-gitops` deployed v1, then the pushed
v2 commit, then a pushed v1 restore. Argo CD reached Synced/Healthy and the
HTTP responses matched; revision-aware verification checked the pushed SHAs.
Normal bootstrap now targets this public GitHub URL and project `iot-p3`.
The bonus switches the same Application to a local GitLab repository. See
`bonus/README.md` for that environment and its access and demonstration scripts.
On 2026-11-24 both source modes were rechecked, including GitLab 19.6.1
deployment of pushed v2 and v1 restore commits at their exact revisions.

Present in this order: show the VM and Docker containers; show the Ready
Kubernetes node and namespaces; open Argo CD and its tracked source; show
`v1`; commit and push `v2`; wait for Synced/Healthy; curl `v2`; explain the
Service path and the difference between desired state and live state.
