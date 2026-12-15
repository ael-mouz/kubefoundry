# Inception-of-Things

### From virtual machines to GitOps

A hands-on Kubernetes lab built on CentOS: provision a two-node K3s cluster,
route requests to three applications, then deliver an application from Git
with Argo CD. The bonus brings the Git repository into the lab with local GitLab.

Built for the 42/1337 Inception-of-Things subject, with separate configuration
and provisioning scripts and a demonstration path for each part.

[Demo guide](docs/demo.md) · [Presentation outline](docs/presentation.md)

![Part 2: the rendered Hello Kubernetes page showing app3 and its pod and node](docs/assets/part2-preview.png)

## What the project demonstrates

| Stage | Environment | Result | Runbook |
| --- | --- | --- | --- |
| Part 1 | Two Vagrant/CentOS VMs | K3s server and agent, both Ready | [Start Part 1](p1/README.md) |
| Part 2 | One Vagrant/CentOS VM | Host-based Ingress, three apps, three replicas for app2 | [Start Part 2](p2/README.md) |
| Part 3 | CentOS VM, Docker and K3d | Argo CD delivers `wil42/playground` from public GitHub | [Start Part 3](p3/README.md) |
| Bonus | The Part 3 VM | Local GitLab in `gitlab`, driving the same Application | [Start the bonus](bonus/README.md) |

Parts 1 and 2 are separate labs and share `192.168.56.110`; run one at a time.
Part 3 uses a separate Linux VM without Vagrant.

## The delivery flow

```mermaid
flowchart LR
    developer["Developer changes the image tag"] --> repository["Commit and push to Git"]
    repository --> argo["Argo CD in argocd"]
    argo --> deployment["Deployment in dev"]
    deployment --> service["Service on localhost:8888"]
    gitlab["Bonus: local GitLab replaces GitHub"] -.-> repository
```

Argo CD compares the committed manifests with the cluster and reconciles the
application automatically. The demonstration changes the image from `v1` to
`v2`, then checks the Git revision, application health and HTTP response.
Existing Docker Hub images supply the application; this project demonstrates
continuous delivery without adding an image-build pipeline.

The public GitOps source is
[ael-mouz-iot-gitops](https://github.com/ael-mouz/ael-mouz-iot-gitops).
This repository contains the infrastructure and setup instructions. Commit
application version changes to the GitOps repository tracked by Argo.

## Before running

Use the required 42 VM for evaluation. Internet access is needed for packages,
container images and GitHub. CentOS Stream 10 guests require an x86-64-v3 CPU.

| Lab | CPU and memory | Disk |
| --- | --- | --- |
| Part 1 | Server: 2 CPUs / 2 GiB; agent: 1 CPU / 1 GiB | Vagrant-managed |
| Part 2 | 2 CPUs / 3 GiB | Vagrant-managed |
| Part 3 | 4 CPUs / 6 GiB | 30 GiB |
| Part 3 + bonus | 4 CPUs / 10 GiB | 50 GiB; 20 GiB free before installation |

The CentOS preparation keeps SELinux and the firewall enabled, configures
`eth1`, and installs matching kernel modules. These steps support the required
network checks and belong to the implementation.

## Find your way around

```text
p1/     Vagrant machines, K3s configuration and provisioning scripts
p2/     Vagrant server, individual app manifests, Ingress and page template
p3/     Prerequisite installation, K3d, Argo CD and playground manifests
bonus/  GitLab Helm values, local dependency manifests and source switch
docs/   Demo guide, presentation outline and a real application screenshot
```

Each part keeps declarative settings in `confs/` and executable steps in
`scripts/`. The runbooks explain the commands and expected observations.

## Verification and scope

The cleanup review checked Part 2's three routes, 1/3/1 replicas and rendered
page assets. Part 3 and the bonus were checked against their existing `v1`
commits, including Argo's exact revision, Synced/Healthy state and HTTP response.
The local GitLab login and API reported version 19.6.4.

The [demo guide](docs/demo.md) covers the live commit-and-push version change;
that push was not repeated during the cleanup review. Final evaluation remains
a separate demonstration in the required environment.

This is a temporary, host-accessed learning lab. Argo and application ports
bind to loopback; remote browser access uses SSH forwarding. GitLab uses local
HTTP through that tunnel. Keep credentials private and preserve its PVCs between
demonstrations. Upstream chart advisories remain visible in setup output.
