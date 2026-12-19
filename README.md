# Inception of Things

Four labs take a Kubernetes application from a local K3s cluster to GitOps
with Argo CD. Run the labs in order. Commands below start at the repository root.

For the defense, use a host VM as required by the subject. Enable nested
virtualization before running VirtualBox inside that VM. Parts 1 and 2 use
Vagrant. Part 3 and the bonus share a standalone Linux VM.

| Lab | Environment | What to verify |
| --- | --- | --- |
| [Part 1](p1/README.md) | Two Rocky Linux 10 VMs | Server and worker both report Ready |
| [Part 2](p2/README.md) | One Rocky Linux 10 VM | Host routing, fallback page and three app2 replicas |
| [Part 3](p3/README.md) | Separate Rocky Linux 10 VM without Vagrant | Argo CD deploys v1 and v2 from GitHub |
| [Bonus](bonus/README.md) | Same K3d cluster as Part 3 | Argo CD deploys both versions from local GitLab |

## System architecture

[![Inception of Things architecture showing the K3s VMs, HTTP routing and GitOps with GitHub or GitLab](docs/architecture.png)](docs/architecture.png)

[Full-size PNG](docs/architecture.png) · [Editable draw.io diagram](docs/architecture.drawio)

## Make commands for the defense

Run `make` at the repository root for the menu. Use GNU Make on the host and
install it inside Rocky Linux with `sudo dnf install -y make` before using the
GitOps targets. The manual steps remain available in each lab guide.

| Lab | Start or select | Show live evidence | Finish |
|---|---|---|---|
| P1 | `make p1-up` | `make p1-defense` | `make p1-halt` |
| P2 | `make p2-up` | `make p2-defense` | `make p2-halt` |
| P3 | `make p3-install` once, then `make p3-up` | `make p3-defense` | Keep K3d running |
| Bonus | `make bonus-up`, then `make bonus-connect` | `make bonus-defense` | `make p3-up` restores GitHub |

Run one lab at a time. The defense targets inspect the current deployment.
They do not push code, switch repositories or print credentials. For all
commands use `make p1-help`, `make p2-help`, `make p3-help` or `make bonus-help`.

### Standalone VM access

First time here? [Create the Part 3 VM in VirtualBox](p3/README.md#create-the-vm-manually).

Part 3 and the bonus run without Vagrant. Put the project inside the Linux VM
and run Make there, or run it over SSH by creating an ignored `local.mk` on
the host. Adjust the destination and directory for your VM.

```make
VM = user@vm-address
VM_DIR = Inception-of-Things
# Optional for a forwarded SSH port and a specific key
# VM_FLAGS = -p 2222 -i /path/to/key
```

`make vm` opens SSH. `make tunnel` forwards the three web ports. Leave it open.
For GitLab also keep `make bonus-forward` open in another terminal. Use existing
tunnels if already connected. The remote commands use the VM's copy of the
project, so update that copy after editing the files on the host.

### GitOps release demonstration

For GitHub run `make p3-clone` once. For GitLab create the empty project in
the [bonus guide](bonus/README.md), run `make bonus-clone`, then `make bonus-seed`
before the first connection. Skip cloning if the dedicated clone already exists.
Skip seeding if the project already contains commits.

**Publishing changes the remote repository.** With the matching source active,
run `make p3-publish-v2` and `make p3-publish-v1` for GitHub. Use
`make bonus-publish-v2` and `make bonus-publish-v1` for GitLab. Each command
requires a clean, up-to-date main branch and Git write access in the VM.
It verifies the deployed commit and HTTP response. Only run password targets
in a private terminal.

## Parts 1 and 2

Install native Vagrant and VirtualBox 7.2 on a compatible host. Both Vagrantfiles
select the official Rocky Linux 10 box for x86-64 (v3) or ARM64. Use native
Vagrant on Apple Silicon. A virtualized host needs nested virtualization.
Keep both directories together because Part 2 uses the scripts in `p1/scripts/`.

```sh
cd p1
vagrant up
vagrant ssh ael-mouzS -c "kubectl get nodes -o wide"
vagrant halt

cd ../p2
vagrant up
vagrant ssh ael-mouzS -c "kubectl get deployments,services,ingress"
```

Only run one part at a time. Both servers use `192.168.56.110` and the worker
uses `192.168.56.111`. Part 1 generates its join token in the ignored `p1/.vagrant/` directory.

| Request to 192.168.56.110 | Response |
| --- | --- |
| Host app1.com | Hello from app1. |
| Host app2.com | Hello from app2. |
| Other host or direct IP | Hello from app3. |

## Part 3 and bonus

Use an x86-64 VM because both `wil42/playground` tags are AMD64-only.
On Apple Silicon, use an emulated x86-64 VM or SSH into a shared x86-64 lab.
Allocate 4 CPUs, 6 GiB RAM and 30 GiB disk, or 10 GiB RAM and 50 GiB disk
if you plan to run GitLab.

```sh
sudo bash p3/scripts/install.sh
sudo bash p3/scripts/setup.sh
```

Open [Argo CD](https://localhost:8080) and [the application](http://localhost:8888)
inside the VM. Follow the [Part 3 guide](p3/README.md) to change the image
in Git and verify the deployed commit before starting the bonus.

```sh
sudo bash bonus/scripts/setup.sh
```

Follow the [GitLab guide](bonus/README.md) to open the UI, push the manifests
and switch Argo CD to the local repository. Preserve the K3d cluster and its
storage between runs. Deleting the cluster can erase your GitLab repositories.

## Layout

Each part keeps configuration in `confs/` and executable steps in `scripts/`.
Part 2 groups each Deployment and Service by app. Part 3 separates the
GitOps source in `confs/app/` from Argo CD configuration in `confs/argocd/`.
The bonus separates GitLab resources in `confs/gitlab/` from its Argo CD source.
