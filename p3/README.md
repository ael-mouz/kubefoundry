# GitOps delivery

Part 3 and the bonus share one standalone VM without Vagrant. If your VM
already has the project, skip to [Make shortcuts](#make-shortcuts).

## Create the VM manually

### 1. Create the machine in VirtualBox

Stop Parts 1 and 2 first. Download the [Rocky Linux 10 x86-64 Minimal ISO](https://rockylinux.org/download).
The supplied playground images require AMD64. On Apple Silicon, use an
emulated x86-64 VM or connect to a teammate's x86-64 machine over SSH.

In VirtualBox, select **New**, enter `p3-ael-mouz`, select the ISO and
choose **Skip Unattended Installation** if offered. Choose the bonus sizing
now if you plan to run GitLab later.

| Setting | Part 3 | Part 3 with GitLab |
|---|---|---|
| CPUs | 4 | 4 |
| Memory | 6144 MB | 10240 MB |
| New dynamically allocated VDI | 30 GB | 50 GB |
| Adapter 1 | NAT | NAT |

Under **Settings → Network → Adapter 1 → Advanced → Port Forwarding**, add
one [NAT forwarding rule](https://docs.oracle.com/en/virtualization/virtualbox/7.2/user/networkingdetails.html).
Leave the guest IP empty. Pick a different host port if 22303 is already in use.

| Name | Protocol | Host IP | Host port | Guest IP | Guest port |
|---|---|---|---|---|---|
| SSH | TCP | 127.0.0.1 | 22303 | | 22 |

### 2. Install Rocky Linux

Start the VM. Select **Minimal Install**, enable networking, choose the new
virtual disk with automatic partitioning and create an administrator account.
The examples use `iot`. Set a password, complete installation, eject the ISO
and reboot. Log in at the VM console and run these commands.

```sh
sudo dnf install -y make openssh-server
sudo systemctl enable --now sshd
sudo modinfo br_netfilter
```

If the module is missing, run `sudo dnf install -y kernel kernel-modules-extra`,
reboot and check again. The Part 3 installer handles Docker, K3d and kubectl.

### 3. Copy the project and start Part 3

From the **host**, open a terminal at the repository root. Replace `iot`
with your Linux username and use the host port chosen above. Copy the
project Makefile and both lab directories, leaving host SSH settings behind.

```sh
ssh -p 22303 iot@127.0.0.1 "mkdir -p Inception-of-Things"
scp -P 22303 -r Makefile p3 bonus iot@127.0.0.1:Inception-of-Things/
ssh -p 22303 iot@127.0.0.1
```

In the **SSH session**, install the tools, deploy the cluster and verify it.

```sh
cd ~/Inception-of-Things
make p3-install
make p3-up
make p3-defense
```

Expect a Ready node, a Synced and Healthy application, and a JSON response
on port 8888. To open the UI from the host, leave this command running in
a **second host terminal**.

```sh
ssh -N -p 22303 -L 8080:127.0.0.1:8080 -L 8888:127.0.0.1:8888 iot@127.0.0.1
```

Open [Argo CD](https://127.0.0.1:8080) and [playground](http://127.0.0.1:8888).
For future host-side Make commands, see [standalone VM access](../README.md#standalone-vm-access).

## Make shortcuts

From the repository root use `make p3-install`, `make p3-up` and `make p3-defense`.
The first command installs dependencies, the second selects GitHub and the
third inspects the live cluster. Run `make p3-argo-password` privately only.
Use `make p3-clone` once to create `~/iot-gitops` inside the VM.
Then `make p3-publish-v2` and `make p3-publish-v1` each commit, push and verify
one change. These shortcuts replace the manual commands below.

## Install and start

```sh
sudo bash p3/scripts/install.sh
sudo bash p3/scripts/setup.sh
```

The installer installs Docker, K3d, kubectl, and their dependencies. Downloaded
K3d and kubectl binaries are checksum-verified.

Setup creates one K3d server, namespaces `argocd` and `dev`, Argo CD, and the
playground Application. Its public GitHub source is:

[ael-mouz-iot-gitops](https://github.com/ael-mouz/ael-mouz-iot-gitops)

The repository name contains the team login. Argo watches `main` and
`p3/confs/app`, with automatic synchronization. The AppProject restricts it to
this repository and Deployments/Services in `dev`.

## Inspect and open the UI

Use this kubeconfig in the current VM terminal:

```sh
export KUBECONFIG=/root/.kube/iot-p3.yaml
sudo KUBECONFIG="$KUBECONFIG" /usr/local/bin/kubectl get nodes
sudo KUBECONFIG="$KUBECONFIG" /usr/local/bin/kubectl get ns
sudo KUBECONFIG="$KUBECONFIG" /usr/local/bin/kubectl get pods -n dev
sudo KUBECONFIG="$KUBECONFIG" /usr/local/bin/kubectl -n argocd get application playground
```

Open `https://localhost:8080` in the VM browser. Accept the lab's self-signed
certificate. The username is `admin`; retrieve its password privately:

```sh
sudo KUBECONFIG="$KUBECONFIG" /usr/local/bin/kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 -d
echo
```

When using a browser on your host, keep an SSH tunnel to the VM open:

```sh
ssh -L 8080:127.0.0.1:8080 -L 8888:127.0.0.1:8888 USER@VM_ADDRESS
```

## Release v2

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

Check the image tag in GitHub, the tracked source and Synced/Healthy state in
Argo, and the response `{"status":"ok", "message":"v2"}` on port 8888.
The verification script checks the commit, waits for a healthy rollout and requires
three consecutive matching HTTP responses. Argo can take a few minutes to detect a push. Commit image changes in Git so
Argo can reconcile the declared version.

Restore v1 by changing the tag back, committing, pushing, and running
`verify.sh v1` with that commit SHA.

## Configuration

- `confs/cluster.yaml` maps the local ports and keeps K3s local storage for GitLab.
- `confs/namespaces.yaml` creates `argocd` and `dev`.
- `confs/argocd/` contains the UI Service patch, repository permissions and Application.
- `confs/app/` contains the Deployment and Service tracked by Argo CD.
- `confs/versions.conf` pins tool releases and their official download URLs.
- `confs/modules.conf` loads `br_netfilter` on the VM before K3d starts. [Docker enables IP forwarding](https://docs.docker.com/engine/network/packet-filtering-firewalls/) with the default firewall backend.
