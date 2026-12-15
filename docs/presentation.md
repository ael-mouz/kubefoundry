# Presentation outline

This repository copy provides the talk track for the editable slide deck.
Use the [demo guide](demo.md) for commands and the part runbooks for setup.

## 1. From VMs to GitOps

Introduce Inception-of-Things as a CentOS Kubernetes learning project.
Use the real [Part 2 screenshot](assets/part2-preview.png) as the opening visual.
Explain the progression from machines to routing to Git-driven application delivery.

## 2. Three labs build Kubernetes fundamentals

Show four stages: K3s nodes, HTTP routing, GitOps delivery and local GitLab.
Explain that they are independent environments. Parts 1 and 2 share an IP;
Part 3 has its own VM without Vagrant.

## 3. Part 1: a server and an agent

Draw the Vagrant-created server `.110` and agent `.111` on the private eth1
network. Explain the control plane, agent registration and passwordless SSH.
Use the two Ready nodes as the observable result.

## 4. Part 2: the host header chooses the app

Draw the three paths: `app1.com` → app1 → 1 pod; `app2.com` → app2 → 3 pods;
unmatched host/direct IP → app3 → 1 pod. Each route passes through a Service.
Show the rendered page and explain where its template and assets come from.

## 5. A Git commit becomes the desired state

Draw GitHub → Argo CD in `argocd` → Deployment in `dev` → Service on 8888.
Explain the tag edit, commit, push, reconciliation and rolling update in that
order. Verify both the Git revision and the actual HTTP version.

## 6. The bonus changes the Git source

Draw local GitLab and its PostgreSQL, Redis, Gitaly and S3 dependencies in
`gitlab`. Argo reads the project over internal Kubernetes DNS. The same
`playground` Application now follows GitLab. Browser forwarding and Argo's
internal connection are separate paths.

## 7. Checks connect configuration to behavior

Explain the evidence for each layer: Ready nodes, 1/3/1 replicas, correct
HTTP routes, exact source revision, Synced/Healthy application and versioned
JSON. The cleanup review checked the existing v1 sources; perform the actual
v2 commit and push during the live demonstration.

## 8. A 12-minute demonstration

Present the prepared-environment sequence in the demo guide. Installation,
image pulls and slow reconciliation can extend the session. Keep passwords
off screen and preserve GitLab data between rehearsals.

## Showcase name

Suggested portfolio name: **KubeFoundry — From VMs to GitOps**.
Keep **Inception-of-Things** as the official 42 project title. The suggestion
does not rename repositories, remotes or the Git sources tracked by Argo.
