# Part 1: K3s server and agent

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
