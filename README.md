# KubeFoundry

**Kubernetes infrastructure, from virtual machines to GitOps.**

Provision CentOS clusters, route HTTP traffic with Kubernetes Ingress, and
reconcile application releases from Git using Argo CD. KubeFoundry brings
Vagrant, K3s, K3d and self-hosted GitLab into a reproducible local environment.

[Architecture](#architecture) · [Getting started](#getting-started) · [GitOps workflow](#gitops-workflow) · [Operations](#operations)

## Capabilities

- **Automated provisioning** — Vagrant creates CentOS VMs and configures K3s
  server and agent nodes through versioned scripts and configuration.
- **HTTP routing** — Traefik routes hostname-based requests to three Services,
  with a default route and independently managed application replicas.
- **Git-driven releases** — Argo CD watches application manifests and reconciles
  a Deployment and Service in a dedicated namespace.
- **Self-hosted Git** — GitLab CE runs inside Kubernetes with persistent local
  dependencies and can replace GitHub as the application's source.
- **Observable verification** — readiness, source revision and HTTP response
  checks connect the declared configuration to the running application.

## Architecture

KubeFoundry contains three independent environments. The first two use Vagrant;
GitOps and GitLab run together in a separate CentOS VM without Vagrant.

| Environment | Runtime | Purpose | Runbook |
| --- | --- | --- | --- |
| Cluster provisioning | Two CentOS VMs, K3s server and agent | Node registration and private networking | [p1](p1/README.md) |
| Application routing | One CentOS VM, K3s and Traefik | Three applications behind Ingress | [p2](p2/README.md) |
| GitOps delivery | CentOS VM, Docker, K3d and Argo CD | Reconcile application manifests from GitHub | [p3](p3/README.md) |
| Self-hosted Git | GitLab CE in the GitOps cluster | Deliver the same application from local GitLab | [bonus](bonus/README.md) |

### Cluster provisioning

```mermaid
flowchart LR
    vagrant["Vagrant provisioning"] --> server["K3s server / ael-mouzS"]
    vagrant --> agent["K3s agent / ael-mouzSW"]
    subgraph privateNetwork["Private eth1 network"]
        server --- serverAddress["192.168.56.110"]
        agent --- agentAddress["192.168.56.111"]
        agent -->|"Registers with API"| server
    end
```

The server manages cluster state and the Kubernetes API. The agent joins the
same cluster using a shared local token. CentOS preparation configures `eth1`,
loads the required kernel modules and keeps SELinux and the firewall enabled.

### Application routing

```mermaid
flowchart LR
    client["HTTP client"] --> ingress["Traefik Ingress / 192.168.56.110"]
    ingress -->|"Host: app1.com"| serviceOne["app1 Service"]
    ingress -->|"Host: app2.com"| serviceTwo["app2 Service"]
    ingress -->|"Unmatched host or direct IP"| serviceThree["app3 Service"]
    serviceOne --> podOne["app1 / 1 pod"]
    serviceTwo --> podTwo["app2 / 3 pods"]
    serviceThree --> podThree["app3 / 1 pod"]
```

Each application has its own Deployment and Service in the `default` namespace.
The shared HTML/CSS template displays the application message and the actual
pod and node metadata. The container supplies its template renderer, logo and
local font.

![Running application showing its message, pod and node](docs/assets/part2-preview.png)

### GitOps delivery

```mermaid
flowchart LR
    developer["Developer"] -->|"Commit and push image tag"| github["GitHub configuration repository"]
    github -->|"Read desired state"| argo["Argo CD / argocd namespace"]
    gitlab["Local GitLab repository"] -.->|"Alternative source"| argo
    subgraph k3dCluster["K3d cluster inside the CentOS VM"]
        argo -->|"Reconcile manifests"| deployment["playground Deployment / dev namespace"]
        deployment --> pods["Ready application pods"]
        service["playground Service"] -->|"Route requests"| pods
    end
    client["HTTP client / localhost:8888"] --> service
```

Argo tracks `main` and `p3/confs/app` in the public
[ael-mouz-iot-gitops](https://github.com/ael-mouz/ael-mouz-iot-gitops) repository.
Automatic synchronization enables pruning and self-healing. An AppProject
restricts the source repository and the application's destination resources.

This repository owns infrastructure provisioning. The separate configuration
repository owns the application version that Argo deploys. GitLab replaces the
source of the existing `playground` Application; only one source is active at
a time.

### Self-hosted GitLab

```mermaid
flowchart TB
    browser["Browser / SSH tunnel / port 8090"] --> web["GitLab webservice"]
    argoClient["Argo CD repository access"] -->|"Internal Kubernetes DNS / port 8181"| web
    subgraph gitlabNamespace["gitlab namespace"]
        web --> postgres["PostgreSQL / database"]
        web --> redis["Redis / cache and queues"]
        web --> gitaly["Gitaly / Git repositories"]
        web --> objectStorage["SeaweedFS / S3 object storage"]
        sidekiq["Sidekiq / background jobs"] --> postgres
        sidekiq --> redis
        sidekiq --> gitaly
        sidekiq --> objectStorage
    end
```

The official Helm chart installs GitLab Community Edition as Kubernetes
workloads. PostgreSQL, Redis and SeaweedFS use separate local manifests;
Gitaly is managed by the chart. Persistent volumes retain repository and
application data. Runner, registry, monitoring, ingress and certificate
management are disabled for this local deployment.

## Getting started

### Requirements

Use an x86-64 Linux VM with hardware virtualization available for the Vagrant
profiles. Install Vagrant and VirtualBox before starting those profiles.
CentOS Stream 10 guests require an x86-64-v3 CPU. Internet access is needed
for packages, container images and GitHub.

| Environment | CPU and memory | Disk |
| --- | --- | --- |
| Two-node cluster | Server: 2 CPUs / 2 GiB; agent: 1 CPU / 1 GiB | Vagrant-managed |
| Ingress applications | 2 CPUs / 3 GiB | Vagrant-managed |
| GitOps delivery | 4 CPUs / 6 GiB | 30 GiB |
| GitOps with GitLab | 4 CPUs / 10 GiB | 50 GiB; 20 GiB free before installation |

The Vagrant profiles share `192.168.56.110`. Halt one before starting the other.
Keep the GitOps environment in its own CentOS VM.

### Clone

```sh
git clone https://github.com/ael-mouz/kubefoundry.git
cd kubefoundry
```

### Provision a two-node cluster

```sh
cd p1
vagrant up
vagrant ssh ael-mouzS -c 'kubectl get nodes -o wide'
```

Expected: the server and agent are both `Ready`. See the
[cluster runbook](p1/README.md) for hostnames, network checks and provisioning details.

### Run the Ingress applications

Halt the two-node profile before switching:

```sh
# From p1/
vagrant halt
cd ../p2
vagrant up
curl -H 'Host: app1.com' http://192.168.56.110/
curl -H 'Host: app2.com' http://192.168.56.110/
curl http://192.168.56.110/
```

The responses identify app1, app2 and app3 respectively. Open
`http://192.168.56.110/` for the rendered page. To browse `app1.com` and
`app2.com`, map those names to the VM address in your local hosts file.
See the [routing runbook](p2/README.md) for configuration updates.

### Bootstrap GitOps

Run from the repository root **inside the separate CentOS VM**:

```sh
sudo bash p3/scripts/install.sh
sudo bash p3/scripts/setup.sh
sudo bash p3/scripts/verify.sh
```

The installer provides Docker, K3d and kubectl. Setup creates the cluster,
`argocd` and `dev` namespaces, Argo CD and the `playground` Application.
The [GitOps runbook](p3/README.md) covers credentials, UI access and the complete
version-change commands.

### Add local GitLab

In the same GitOps VM, after allocating the larger resource budget:

```sh
sudo bash bonus/scripts/install.sh
sudo bash bonus/scripts/setup.sh
```

Follow the [GitLab runbook](bonus/README.md) to open the UI, create a repository,
push application manifests and switch Argo's source. The installer checks the
pinned GitLab release against the current stable chart entry before proceeding.

## GitOps workflow

1. Clone the configuration repository tracked by Argo.
2. Change `wil42/playground:v1` to `wil42/playground:v2` in
   `p3/confs/app/deployment.yaml` in that working copy.
3. Commit and push to `main` in the configuration repository.
4. Wait for Argo to reconcile the commit and Kubernetes to roll out the image.
5. Verify the exact commit and the HTTP response from the GitOps VM:

```sh
# Replace COMMIT_SHA with the full SHA pushed to the tracked repository.
sudo bash p3/scripts/verify.sh v2 COMMIT_SHA
curl http://localhost:8888/
```

Expected response:

```json
{"status":"ok","message":"v2"}
```

Restore `v1` through a new commit and push, then verify that revision. The same
workflow applies to GitLab after changing the Application source. Argo performs
continuous delivery using existing container images; image builds are outside
this repository's scope.

## Operations

### Access

| Endpoint | Address in the VM | Access |
| --- | --- | --- |
| Ingress applications | `http://192.168.56.110/` | Private VM network |
| Argo CD | `https://localhost:8080` | Loopback; self-signed lab certificate |
| Playground | `http://localhost:8888/` | Loopback |
| GitLab | `http://gitlab.localhost:8090` | Loopback port-forward |

For a browser outside the GitOps VM, use the SSH forwarding commands in the
runbooks. Argo reaches GitLab over Kubernetes DNS; it does not depend on the
browser's port-forward. Retrieve generated passwords privately from Kubernetes
Secrets and keep them out of commits and shared terminal output.

### Verify behavior

| Component | Check | Expected result |
| --- | --- | --- |
| Nodes | `kubectl get nodes -o wide` | Nodes Ready with the configured addresses |
| Routing | `kubectl get all` and requests with each Host header | 1/3/1 replicas and the correct app responses |
| Ingress | `kubectl get ingress` | app1/app2 host rules and app3 fallback |
| GitOps | `sudo bash p3/scripts/verify.sh v2 COMMIT_SHA` | Exact revision, Synced/Healthy and JSON v2 |
| GitLab | Pods and PVCs in `gitlab` using the GitOps kubeconfig | Ready workloads and bound persistent volumes |

Run each check in its corresponding VM. GitOps administration uses
`/root/.kube/iot-p3.yaml`; the runbooks include the full kubectl commands.

### Reconfigure and troubleshoot

Use `vagrant provision` inside the appropriate Vagrant profile to reapply its
configuration. After updating the routing profile's HTML/CSS, restart the
Deployments as described in its runbook so the mounted files reload.

| Symptom | Inspect |
| --- | --- |
| VM address conflict | Ensure the other Vagrant profile is halted |
| Wrong HTTP application | Host header, Ingress backend and Service selectors |
| Raw template placeholders in Live Server | Use the deployed VM endpoint; rendering and bundled assets live in the container |
| Pushed version is not deployed | Application source, tracked branch, revision, sync status and rollout |
| UI is unreachable | SSH tunnel, mapped ports and GitLab port-forward |
| GitLab is initializing | Pod events, migration Jobs and PVC status |

Preserve GitLab PVCs between runs. Deleting the K3d cluster or its volumes
removes local GitLab data. Setup retains upstream diagnostics and chart
advisories so configuration issues remain visible.

## Repository layout

```text
p1/
  Vagrantfile          Two-node CentOS cluster
  confs/               Server and agent settings
  scripts/             OS preparation and K3s provisioning
p2/
  Vagrantfile          Single-node routing environment
  confs/apps/          Separate Deployment and Service per application
  confs/site/          Shared HTML and CSS
  confs/ingress.yaml   HTTP routing rules
  scripts/             Provisioning and application checks
p3/
  confs/               K3d, namespaces, Argo and application manifests
  scripts/             Installation, bootstrap and verification
bonus/
  confs/               GitLab Helm values and local dependency resources
  scripts/             Prerequisites, deployment and chart rendering
docs/assets/           Application screenshot
```

Configuration lives in `confs/`; executable steps live in `scripts/`.
Tool and chart versions are pinned in configuration for deliberate upgrades.
Existing `p1`, `p2`, `p3` and `bonus` paths remain stable for provisioning and
GitOps manifest references.

## Scope and attribution

KubeFoundry is a local infrastructure reference implementation, designed for
host-only access and temporary workloads. GitLab uses local HTTP, the cluster
uses single-instance services, and the project does not provide high
availability or production backup automation.

Originally developed from the 42/1337 **Inception-of-Things** specification.
The application page uses [Hello Kubernetes](https://github.com/paulbouwer/hello-kubernetes)
and GitOps releases use the `wil42/playground` image.
