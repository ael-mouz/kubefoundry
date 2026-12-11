# Inception-of-Things

CentOS Stream 10, Vagrant, K3s, K3d, Argo CD, and the local GitLab bonus.
Run the evaluation inside the required 42 virtual machine. Internet access is
needed for packages, images, and GitHub. The CentOS guests require x86-64-v3.

| Part | Required result | Configuration |
| --- | --- | --- |
| 1 | Two Vagrant VMs, one K3s server and one agent | `p1/` |
| 2 | One Vagrant VM, three apps and host-based Ingress | `p2/` |
| 3 | K3d and automatic delivery from public GitHub | [p3/README.md](p3/README.md) |
| Bonus | Local GitLab and the same delivery workflow | [bonus/README.md](bonus/README.md) |

Part 1 and Part 2 share `192.168.56.110`; run them separately.
CentOS compatibility settings keep SELinux and the firewall enabled, configure
`eth1`, and install matching kernel modules. Do not remove these preparation
steps: the evaluation checks `ifconfig eth1`.

## Part 1

Install Vagrant and VirtualBox in the evaluation environment. The Vagrantfile
uses the official CentOS image URL and provisions everything automatically.

```sh
cd p1
vagrant up
vagrant ssh ael-mouzS
```

Inside the server:

```sh
hostname
ifconfig eth1
kubectl get nodes -o wide
exit
```

Then inspect the worker:

```sh
vagrant ssh ael-mouzSW
hostname
ifconfig eth1
sudo systemctl is-active k3s-agent
exit
```

| Hostname | eth1 | Role | Resources |
| --- | --- | --- | --- |
| `ael-mouzS` | `192.168.56.110` | K3s server | 2 CPUs, 2048 MB |
| `ael-mouzSW` | `192.168.56.111` | K3s agent | 1 CPU, 1024 MB |

Both Kubernetes nodes must be Ready in the same cluster. Kubernetes node names
are lowercase; the machine hostnames retain the required `S` and `SW` suffixes.
The shared token is for this temporary lab only.

`Vagrantfile` defines the machines. `scripts/prepare.sh` prepares CentOS and the
network before reboot. `scripts/k3s.sh` installs the server or agent using its
matching file in `confs/`.

Stop Part 1 before Part 2:

```sh
vagrant halt
cd ../p2
```

## Part 2

```sh
vagrant up
vagrant ssh ael-mouzS
hostname
ifconfig eth1
kubectl get nodes -o wide
kubectl get all
kubectl get ingress
```

This VM is `ael-mouzS`, with `eth1=192.168.56.110`, 2 CPUs, and 3072 MB RAM.
The three apps are in the default namespace. App 2 has three replicas;
apps 1 and 3 have one each.

```sh
curl -H 'Host: app1.com' http://192.168.56.110/
curl -H 'Host: app2.com' http://192.168.56.110/
curl -H 'Host: unknown.example' http://192.168.56.110/
curl http://192.168.56.110/
```

The first two requests select apps 1 and 2. An unmatched host or direct IP
selects app 3. The response includes the app name and pod hostname.

`confs/k3s.yaml` configures the server. Each folder in `confs/apps/` has a
separate Deployment and Service.
`confs/ingress.yaml` connects hostnames to those Services.

The pages follow the subject's dark Hello Kubernetes example. The maintained
[Hello Kubernetes image](https://github.com/paulbouwer/hello-kubernetes) supplies
the logo, local font, and template renderer. `confs/site/index.html` contains
the layout, and `css/main.css` contains the styling. Each Deployment supplies its
own message and real pod/node metadata. `scripts/apps.sh` creates the shared
page ConfigMap and checks replicas and all three routes.

Open `http://192.168.56.110/` to view the rendered page. Live Server only shows
the raw template: its placeholders, logo, and font are supplied by the container.

To reapply configuration, run `vagrant provision` from `p2/`. After editing
HTML/CSS, reload the mounted files by running inside the VM:

```sh
kubectl rollout restart deployment/app1 deployment/app2 deployment/app3
```

## Explain during the defense

- **Vagrant** creates VMs, configures networking, and runs provisioners.
- **K3s** is a Kubernetes distribution. The server manages cluster state;
  the agent runs workloads assigned by the server.
- **K3d** runs K3s nodes as Docker containers inside the Linux VM.
- A **namespace** groups resources. A **pod** runs one or more containers.
- A **Deployment** maintains replicas. A **Service** routes to matching pods.
  An **Ingress** routes HTTP requests by hostname/path to Services.
- **CI** builds and tests changes. **Argo CD** performs continuous delivery:
  it reads Git and reconciles Kubernetes to the committed configuration.
  This project deploys existing Docker Hub images; it does not need a build pipeline.
