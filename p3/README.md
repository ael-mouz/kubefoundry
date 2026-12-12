# Part 3: K3d and Argo CD

Use a CentOS Stream 10 x86-64 VM, without Vagrant. Allow 4 CPUs, 6 GiB RAM,
and 30 GiB disk. For the bonus, use 10 GiB RAM and 50 GiB disk instead.
Run the following commands from the project root inside that VM.

## Install and start

```sh
sudo bash p3/scripts/install.sh
sudo bash p3/scripts/setup.sh
```

The installer installs Docker, K3d, kubectl, and their dependencies. Downloaded
K3d and kubectl binaries are checksum-verified. If it requests a reboot after
installing kernel modules, reboot and rerun it.

Setup creates one K3d server, namespaces `argocd` and `dev`, Argo CD, and the
playground Application. Its public GitHub source is:

https://github.com/ael-mouz/ael-mouz-iot-gitops

The repository name contains the team login. Argo watches `main` and
`p3/confs/app`, with automatic synchronization. The AppProject restricts it to
this repository and Deployments/Services in `dev`.

## Inspect and open the UI

Use this kubeconfig in the current VM terminal:

```sh
export KUBECONFIG=/root/.kube/iot-p3.yaml
sudo KUBECONFIG="$KUBECONFIG" kubectl get nodes
sudo KUBECONFIG="$KUBECONFIG" kubectl get ns
sudo KUBECONFIG="$KUBECONFIG" kubectl get pods -n dev
sudo KUBECONFIG="$KUBECONFIG" kubectl -n argocd get application playground
```

Open `https://localhost:8080` in the VM browser. Accept the lab's self-signed
certificate. The username is `admin`; retrieve its password privately:

```sh
sudo KUBECONFIG="$KUBECONFIG" kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 -d
echo
```

When using a browser on your host, keep an SSH tunnel to the VM open:

```sh
ssh -L 8080:127.0.0.1:8080 -L 8888:127.0.0.1:8888 USER@VM_ADDRESS
```

## Demonstrate v1 to v2

Clone the public configuration repository inside the VM. Configure Git's
identity in this working copy; use your GitHub credentials when pushing.

```sh
git clone https://github.com/ael-mouz/ael-mouz-iot-gitops.git ../iot-gitops
git -C ../iot-gitops config user.name ael-mouz
git -C ../iot-gitops config user.email ael-mouz@users.noreply.github.com
curl http://localhost:8888/
sed -i 's#image: wil42/playground:v1#image: wil42/playground:v2#' ../iot-gitops/p3/confs/app/deployment.yaml
git -C ../iot-gitops add p3/confs/app/deployment.yaml
git -C ../iot-gitops commit -m 'Deploy playground v2'
git -C ../iot-gitops push origin main
sudo bash p3/scripts/verify.sh v2 "$(git -C ../iot-gitops rev-parse HEAD)"
```

Show the image tag in GitHub, the tracked source and Synced/Healthy state in
Argo, and the response `{"status":"ok", "message":"v2"}` on port 8888.
Argo may take a few minutes to detect a push. Git is the source of the change;
do not replace this demonstration with `kubectl set image`.

Restore v1 by changing the tag back, committing, pushing, and running
`verify.sh v1` with that commit SHA.

## Files

| File | Purpose |
| --- | --- |
| `confs/versions.conf` | Reproducible tool versions |
| `confs/cluster.yaml` | One K3d server and loopback port mappings |
| `confs/argocd-namespace.yaml` | Argo's namespace |
| `confs/dev-namespace.yaml` | Application namespace |
| `confs/argocd-service.yaml` | Expose Argo through the mapped NodePort |
| `confs/project.yaml` | Restrict the app's repository and destination |
| `confs/application.yaml` | Git source, path, and automatic sync |
| `confs/app/` | Playground Deployment and Service on port 8888 |
| `scripts/install.sh` | Install prerequisites |
| `scripts/setup.sh` | Create/reuse the cluster and configure Argo |
| `scripts/kube.sh` | Strict server-side apply with a bounded client memory scope |
| `scripts/verify.sh` | Wait for Healthy/Synced, expected Git SHA, and JSON version |

The memory scope protects the CentOS VM during bootstrap; it does not limit
Kubernetes workloads. Readiness probes and resource limits keep the app stable.
