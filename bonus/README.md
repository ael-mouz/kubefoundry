# Bonus: local GitLab and the same GitOps workflow

Run inside the Part 3 **CentOS Stream 10 VM**, without Vagrant. Allow 4 CPUs,
10 GiB RAM, and 50 GiB disk (20 GiB free before installation). Keep Part 1 and
Part 2 stopped while using this larger lab. The scripts do not modify those VMs.

GitLab Community Edition runs as Kubernetes workloads in namespace `gitlab`,
installed using the official GitLab Helm chart. GitLab 19.6.1 / chart 10.6.1
was the latest stable release in the official index when checked on 2026-11-24.
The installer checks the current chart index and stops for a reviewed upgrade
if a newer stable release is available. Helm and local-path storage are pinned
in `confs/versions.conf`.

## Run

First finish the GitHub demonstration in Part 3. From the main project root:

```bash
sudo bash p3/scripts/install.sh
sudo bash p3/scripts/setup.sh
sudo bash bonus/scripts/install.sh
sudo bash bonus/scripts/setup.sh
sudo bash bonus/scripts/publish.sh
sudo bash bonus/scripts/verify.sh v1
```

Allow 30–45 minutes for the first cold run while images download and GitLab
initializes its database. It leaves failed resources in place for diagnosis.
Rerunning preserves generated passwords, persistent volumes, the Helm release,
and an existing local repository. Installation is for this small coursework
lab; its resource sizing and single replicas are not a production design.

Webservice upgrades use `Recreate` to avoid running two Rails servers at once
on this small VM; a short GitLab UI outage during an upgrade is expected.
Readiness and liveness delays allow Rails and Sidekiq to start before probes.
The access service waits for the Kubernetes API and web pod before forwarding.
`access.sh` bounds its HTTP readiness checks and allows ten minutes for a cold
start; `change-version.sh` calls it before committing or pushing.

## Files and resources

| File | Purpose |
| --- | --- |
| `confs/versions.conf` | Tested Helm, GitLab chart/app, and storage versions |
| `confs/journald.conf` | Retain bounded diagnostic logs across VM reboots |
| `confs/gitlab-values.yaml` | Official chart values, one replica, local HTTP, resources, external dependency connections |
| `confs/dependencies.yaml` | PostgreSQL, Redis, and SeaweedFS S3 Services and StatefulSets in `gitlab` |
| `confs/create-project.rb` | Create the public local project through GitLab's own service layer |
| `confs/project.yaml` | Permit only the local GitLab repository and Deployments/Services in `dev` |
| `confs/application.yaml` | Point the existing playground Application at local GitLab |
| `scripts/install.sh` | Install prerequisites and Helm, and verify the latest GitLab chart |
| `scripts/setup.sh` | Create storage, secrets, dependencies, and GitLab Helm release |
| `scripts/render.sh` | Omit the chart's unused autoscalers for fixed one-pod replicas |
| `scripts/access.sh` | Install a restarting, loopback-only GitLab port-forward service |
| `scripts/publish.sh` | Create project, commit/push the app manifests, switch Argo source, verify |
| `scripts/change-version.sh` | Commit/push v1 or v2 to local GitLab and verify its exact SHA |
| `scripts/verify.sh` | Check GitLab readiness, local source, and app health/version |

The current official chart expects external PostgreSQL, Redis, and object
storage. Here "external" means separate from the Helm release: all three still
run locally in `gitlab`. Gitaly stores Git repositories; PostgreSQL stores
metadata; Redis supplies queues/cache; SeaweedFS S3 stores uploads and artifacts.

Setup and publishing reuse `p3/scripts/kube.sh`: server-side apply with strict
field validation, and a 1 GiB memory scope for each bootstrap kubectl process.
The scope protects the VM; it does not limit Kubernetes or GitLab workloads.
The Helm client also runs in a separate 2 GiB memory scope. Helm 3.22.1 is
pinned for the tested executable post-renderer interface.
SeaweedFS `mini` mode creates the configured buckets on startup and preserves them.
PersistentVolumeClaims use the local-path provisioner. Deleting their PVCs,
the Docker node, or the K3d cluster can destroy data. Keep the lab cluster for
repeat demonstrations.

Credentials are generated in Kubernetes Secrets, never committed. The
publisher uses the existing initial root password through a temporary Git
askpass program; it does not print it or embed it in remote URLs. Root is used
only to bootstrap this disposable lab. If you change that password, use a
current Git credential or token for subsequent pushes rather than relying on
the initial-password Secret.

## Access

On CentOS: `http://gitlab.localhost:8090`, username `root`.

Retrieve the initial password privately:

```bash
sudo KUBECONFIG=/root/.kube/iot-p3.yaml /usr/local/bin/kubectl -n gitlab get secret \
  gitlab-gitlab-initial-root-password -o jsonpath='{.data.password}' | base64 -d
echo
```

On Windows, add an SSH forward alongside the Part 3 forwards:

```powershell
ssh -L 8080:127.0.0.1:8080 -L 8888:127.0.0.1:8888 -L 8090:127.0.0.1:8090 USER@VM_ADDRESS
```

Then open `http://gitlab.localhost:8090` (or `http://localhost:8090`). The
HTTP endpoint is for this host-only lab and its SSH tunnel. GitLab and database
Services have no public load balancer or ingress. The Argo repo server reads
the local public repository through Kubernetes DNS:

`http://gitlab-webservice-default.gitlab.svc.cluster.local:8181/root/ael-mouz-iot-config.git`

Public here means anonymous read access **inside the lab**, not publishing
the GitLab server to the internet. Git pushes require authentication.

## Demonstrate v1 to v2 and restore

```bash
sudo bash bonus/scripts/change-version.sh v2
curl http://localhost:8888/
sudo bash bonus/scripts/change-version.sh v1
```

The working copy is `/root/.local/share/iot-bonus/gitops`. Only the image tag
changes. The script commits and pushes to local GitLab, requests an Argo
comparison, and requires Synced/Healthy **at the pushed SHA** plus the correct
JSON. It never changes a live Deployment directly.

The same Argo Application is reused so GitHub and GitLab do not compete for
the same Deployment. To return to the mandatory GitHub source:

```bash
sudo bash p3/scripts/setup.sh
sudo bash p3/scripts/verify.sh v1
```

To demonstrate creating another repository, use GitLab's New project page,
create a blank project, clone its HTTP URL on CentOS, add a file, commit, and
push with your GitLab credentials. The seeded project is a real GitLab
project and uses that same Git transport.

## Verified demonstration — 2026-11-24

GitLab 19.6.1 / chart 10.6.1 was upgraded in place to Helm revision 7 after a
private PostgreSQL dump and Git mirror backup. The pre-upgrade check found
zero unfinished batched migrations. The existing database, repository, Redis,
and object-storage PVCs remained bound; the new migration Job completed.
The chart/application version mapping is published in the
[official chart table](https://docs.gitlab.com/charts/installation/version_mappings/).

The public GitHub Part 3 source was rechecked at
`7ac7ee394e212235daacb845497b2e2d1335a453`, then the same Application was
switched back to local GitLab. These local commits each reached
Synced/Healthy at the exact SHA and returned the expected JSON:

| Desired state | Local GitLab revision | Result |
| --- | --- | --- |
| v1 before change | `a684c1178643dc376b12e7cdbee907b909967bb6` | Synced, Healthy, JSON v1 |
| v2 commit and push | `87e8acb8c7fd3c9df660be1af90e15456068c29e` | Synced, Healthy, JSON v2 |
| v1 restore commit and push | `70013cecdf3b9b4d3a36b0ca1cc09535d27b98b7` | Synced, Healthy, JSON v1 |

GitLab browser-form login and its authenticated user/version APIs passed for
19.6.1. Argo admin login and its Application API also passed. All GitLab and
Argo workloads were Ready with zero restarts at the final check; the completed
migration pod is expected. The final demonstration leaves GitLab as the
source and the playground on v1. All 12 shell scripts passed Bash syntax checks.

The official chart still prints three advisories: TLS is disabled for this
loopback/SSH lab, Helm 4 is recommended while the tested post-renderer uses
Helm 3, and PostgreSQL 17 is the minimum (this lab runs 17.6). These are retained
in Helm output. Startup and upgrade events are retained too; a healthy final
state does not mean that historical logs contain no warnings.

Project commit dates were reconstructed within 2026-10-03 through 2026-10-09
at the user's request. Implementation and live validation happened in November;
the dates above describe the actual validation.

## Diagnose

```bash
sudo KUBECONFIG=/root/.kube/iot-p3.yaml /usr/local/bin/helm -n gitlab status gitlab
sudo KUBECONFIG=/root/.kube/iot-p3.yaml /usr/local/bin/kubectl -n gitlab get pods,jobs,pvc
sudo KUBECONFIG=/root/.kube/iot-p3.yaml /usr/local/bin/kubectl -n gitlab get events --sort-by=.lastTimestamp
sudo journalctl -u iot-gitlab-forward --no-pager -n 30
```

For Pending pods, inspect CPU/memory requests and PVC binding. For failed
migrations, inspect the migration Job logs and PostgreSQL readiness. For an
Argo ComparisonError, check the project URL and the webservice endpoints.
Do not clear events or suppress logs to make a failed run look clean.

If a VM stops during an upgrade and Helm reports another operation in
progress, inspect `helm -n gitlab history gitlab`. After ensuring no Helm
operation is still running, use `helm -n gitlab rollback gitlab REVISION
--wait --timeout 10m` with the last **deployed** revision, then rerun setup.
Do not delete database or repository PVCs to clear a Helm operation lock.

References: [official chart](https://docs.gitlab.com/charts/),
[chart resource sizing](https://docs.gitlab.com/charts/charts/gitlab/webservice/),
[storage](https://docs.gitlab.com/charts/installation/storage/),
[SeaweedFS mini](https://github.com/seaweedfs/seaweedfs/wiki/Quick-Start-with-weed-mini).
