# Cluster provisioning

Install Vagrant and VirtualBox. Stop Part 2 first because it uses the same server IP.
Vagrant selects the official Rocky Linux 10 box for x86-64 or ARM64.

For a full demonstration from the host, run `make defense` in `p1/`.
Use `make server` or `make worker` for interactive SSH.

```sh
cd p1
vagrant up
vagrant ssh ael-mouzS
```

Inside the server:

```sh
hostname
ip -br addr
kubectl get nodes -o wide
exit
```

Then inspect the worker:

```sh
vagrant ssh ael-mouzSW
hostname
ip -br addr
sudo systemctl is-active k3s-agent
exit
```

| Hostname | Private IP | Role | Resources |
| --- | --- | --- | --- |
| `ael-mouzS` | `192.168.56.110` | K3s server | 2 CPUs, 2048 MB |
| `ael-mouzSW` | `192.168.56.111` | K3s agent | 2 CPUs, 1024 MB |

Both Kubernetes nodes must be Ready in the same cluster. Kubernetes node names
are lowercase; the machine hostnames retain the required `S` and `SW` suffixes.
Vagrant generates the join token once in the ignored `.vagrant/join-token` file.
Keep it with the VM state. Deleting it while the cluster exists can prevent startup.

Each node reads its private IP from `confs/k3s/server.yaml` or `confs/k3s/agent.yaml`.
The matching [firewalld zone](https://firewalld.org/documentation/man-pages/firewalld.zone.html) in `confs/firewall/` limits cluster ports to the peer.
`scripts/rocky.sh` prepares Rocky Linux and firewalld. Then `scripts/k3s.sh`
selects the private interface for Flannel and installs the requested role. Vagrant stops K3s containers
before halting or reloading either VM.

Stop Part 1 before Part 2:

```sh
vagrant halt
cd ../p2
```
