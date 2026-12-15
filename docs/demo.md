# Demonstration guide

Use this sequence to explain the project to a teammate or evaluator. Budget
about 12 minutes for prepared environments, plus Argo's reconciliation time.
Installation and image downloads happen before the presentation.

## Prepare

- Follow each part's runbook in the required evaluation VM. Keep Part 1 and
  Part 2 separate: their server IP is the same.
- Prepare the Part 3 GitHub source at `v1`. If the bonus source is active,
  rerun `sudo bash p3/scripts/setup.sh` to restore GitHub before demonstrating
  the mandatory part.
- Have Git credentials ready privately, with permission to push to each
  configuration repository. Open Argo and GitLab before screen sharing.
- Use the VM browser or the documented SSH tunnels. Keep the GitLab
  port-forward running. Do not display passwords or delete persistent volumes.

## 1. Introduce the project — 1 minute

“We first provision Kubernetes nodes, then route HTTP traffic, then let Git
control an application's deployed version. The bonus hosts the Git source locally.”

Show the [overview](../README.md) and explain the independent environments.
This repository provisions infrastructure; Argo reads application manifests
from a separate GitOps repository.

## 2. Part 1: prove the cluster — 2 minutes

Follow [Part 1](../p1/README.md). Show `hostname` and `ifconfig eth1` on each VM,
then `kubectl get nodes -o wide` from the server.

Expected: `192.168.56.110` and `.111`, two Ready nodes, server and agent roles.
Explain passwordless Vagrant SSH, the server API and the agent's registration
token. Hostnames retain `S`/`SW`; Kubernetes displays lowercase node names.

## 3. Switch environments — 1 minute

Run `vagrant halt` in `p1/`, then start Part 2 from `p2/`. This transition can
take longer on a cold host; allow additional time for the evaluation.

## 4. Part 2: prove routing and replicas — 2 minutes

Inside the Part 2 VM:

```sh
kubectl get nodes -o wide
kubectl get all
kubectl get ingress
curl -H 'Host: app1.com' http://192.168.56.110/
curl -H 'Host: app2.com' http://192.168.56.110/
curl -H 'Host: unknown.example' http://192.168.56.110/
curl http://192.168.56.110/
```

Expected: apps 1/2/3 have 1/3/1 replicas. The two named hosts select their apps;
unmatched hosts and direct IP select app3. Open the page in a browser to show
the subject-style layout and real pod/node metadata.

Explain the request path: Traefik Ingress → Service → ready pod. The image
supplies the logo, font and template renderer. The repository supplies HTML
and CSS; Live Server cannot render the container's template or bundled assets.

## 5. Part 3: change the version through Git — 3 minutes

In the separate Part 3 VM, inspect the namespaces and Application as shown in
the [Part 3 runbook](../p3/README.md). Confirm its source is public GitHub and
its baseline response on port 8888 is `v1`.

Perform that runbook's `v1` → `v2` edit, commit and push in the GitOps working
copy. Show the pushed image tag and commit SHA. Run `verify.sh v2` with that
exact SHA, then show Argo's source revision, Synced/Healthy state and JSON `v2`.

Explain the sequence: Git records desired state; Argo reconciles manifests;
the Deployment replaces pods; the Service keeps a stable endpoint. Changing
the running image directly with kubectl would bypass this demonstration.

Restore `v1` with another Git commit and push; verify that revision too.
Allow extra time if Argo has not detected the push yet.

## 6. Bonus: use local GitLab — 2 minutes

Follow the [bonus runbook](../bonus/README.md). Show the `gitlab` namespace,
ready pods and bound PVCs, the GitLab UI, and the public project containing
the committed application manifests. Create and populate the project during
evaluation if required; use the existing project when rehearsing.

Apply the bonus AppProject and Application to switch `playground` to GitLab.
Show the internal Kubernetes DNS URL in Argo, then repeat the commit/push
version change using the GitLab working copy and verify its exact SHA.

Explain that the official Helm chart installs GitLab CE as Kubernetes
workloads. PostgreSQL, Redis, Gitaly and local S3 storage support it. The
browser uses a port-forward; Argo reaches GitLab directly inside Kubernetes.
There is one `playground` Application, with one active Git source at a time.
Restore `v1` through Git when finished.

## 7. Close — 1 minute

Recap the three boundaries: Vagrant provisions VMs, Kubernetes runs and routes
workloads, and Argo reconciles Git configuration. The bonus changes where Git
is hosted. This is a temporary coursework lab; final grading depends on the
live evaluation.

## If a check fails

| Observation | Inspect first |
| --- | --- |
| Vagrant networking conflict | Part 1 is halted before starting Part 2 |
| Wrong app in Part 2 | Request Host header, Ingress rules, Service selectors |
| Page has raw placeholders in Live Server | Open the deployed VM endpoint |
| Argo tracks the wrong repository | Application source URL, project and path |
| Commit is pushed but version is unchanged | Tracked branch, revision, sync status and rollout |
| Browser cannot reach Argo/GitLab | SSH tunnel and GitLab port-forward |
| GitLab is starting | Pod events, migrations and PVC status; allow initialization |

Inspect actual errors instead of suppressing them. Do not reset the cluster
or delete PVCs to make the demonstration appear clean.

The [presentation outline](presentation.md) follows this same explanation.
