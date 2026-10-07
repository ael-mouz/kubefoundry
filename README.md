# Inception-of-Things

[Part 3: K3d and Argo CD](p3/README.md)

[Bonus: local GitLab and GitOps](bonus/README.md)

[Architecture diagrams and explanation guide](docs/architecture.md)

[Detailed architecture atlas](docs/architecture-atlas.md) ·
[Repository threat model](Inception-of-Things-threat-model.md) ·
[Editable FigJam diagram board](https://www.figma.com/board/lS3xINfq22Ek4Bf0nimknI)

## Part 1

Two VirtualBox VMs, created and provisioned by Vagrant from the official CentOS
Stream 10 x86_64 box:

| Vagrant name / Linux hostname | eth1 address | Kubernetes node | Role |
| --- | --- | --- | --- |
| ael-mouzS | 192.168.56.110/24 | ael-mouzs | server / control-plane |
| ael-mouzSW | 192.168.56.111/24 | ael-mouzsw | agent |

The supplied 2021 correction sheet explicitly checks CentOS and `ifconfig eth1`.
The newer subject permits a distribution of your choice and predictable network
names; this implementation deliberately meets the stricter supplied sheet.
CentOS Stream 10 is the current CentOS distribution; it is not the discontinued
CentOS Linux product. The subject also requires a VM-based project host, and the
correction sheet mentions the 42 VM. Testing on this Windows host does not verify
that separate defense-environment requirement.

### Start

Install Vagrant and VirtualBox, with hardware virtualization enabled and a CPU
that exposes x86-64-v3 to the guest. Internet access is required for the box,
CentOS packages, K3s, and container images. From a clean checkout:

```powershell
cd p1
vagrant up
```

Vagrant replaces the image's insecure SSH key with a per-machine key. No manual
SSH installation steps are needed. The server gets 2 CPUs / 2048 MB for current
K3s requirements; the agent gets 1 CPU / 1024 MB.

### How provisioning works

- The official box imported as `OtherLinux_64`, with no effective
  paravirtualization provider. On the tested Windows/Hyper-V host its kernel
  stopped before userspace. Explicit `RedHat_64` and `kvm` guest settings let it
  boot. `kvm` here means VirtualBox's Linux paravirtualization interface, not a
  replacement for VirtualBox. No increased boot timeout or Windows security
  changes are needed.
- The inherited shared folder is disabled. Vagrant uploads the scripts over
  SSH, so host rsync and VirtualBox Guest Additions are unnecessary. Their
  Vagrant check is disabled because this lab does not use them.
- `scripts/prepare.sh` installs net-tools, the kernel and matching extra
  modules, container SELinux policy, and firewalld. It sets `net.ifnames=0
  biosdevname=0`, updates NetworkManager profiles, and lets Vagrant reboot.
  Adapter 1 becomes eth0 (NAT/SSH/downloads); adapter 2 becomes eth1 (private
  cluster network). Vagrant's network auto-configuration is disabled because
  this script owns the persistent profile through the interface rename. It
  disables the unused Extras repository so its unreachable mirror cannot
  delay later package operations. It also removes the unused serial console
  and disables kdump, which cannot arm on the 1 GB worker.
- `scripts/k3s.sh` runs in `server` or `agent` mode. It checks the exact eth1
  address, loads overlay/bridge/VXLAN modules, enables forwarding, and disables
  swap. Kubernetes gets lowercase resource names; Linux hostnames keep S/SW.
- SELinux stays enforcing. The upstream installer installs the K3s SELinux policy.
  Firewalld stays active: the peer gets UDP 8472 and TCP 10250, and the worker gets
  TCP 6443 on the server. The default pod/service ranges are trusted as described
  by K3s. SSH remains allowed.
- `confs/server.yaml` and `confs/agent.yaml` keep each node's K3s settings
  separate. Unused Traefik, ServiceLB, metrics-server and local-storage addons
  are disabled for this networking exercise.
- Both nodes use K3s `v1.36.4+k3s1`. Keep their versions aligned when
  deliberately upgrading.
- `/etc/rancher/k3s/config.yaml` is readable; its separate token
  file is root-only. The server's admin
  kubeconfig is root:vagrant, mode 0640, so ordinary `vagrant ssh` sessions can
  run kubectl without making the credentials world-readable. The shared token
  in the Vagrantfile is intentionally a local-lab token.
- `vagrant provision` preserves cluster data and node identity. It reboots each
  VM for OS preparation; expect brief downtime. The K3s stage restarts the
  service only when its configuration changes. It skips reinstalling an already
  matching K3s binary. Vagrant copies the YAML before running the K3s stage.

The box URL ends in `latest`, but a previously downloaded direct-URL box is cached
locally as version 0. Recreating VMs reuses that cached box; updating the base
image requires deliberately refreshing the cached box as well.

### Verification in order

The first command below deletes both lab VMs and their cluster data. Use it for a
clean rebuild; skip it when checking the existing running cluster.

```powershell
cd C:\Users\SPARROW\Desktop\Inception-of-Things\p1
vagrant destroy -f
vagrant validate
vagrant up
vagrant status
vagrant ssh ael-mouzS -c "cat /etc/centos-release"
vagrant ssh ael-mouzSW -c "cat /etc/centos-release"
vagrant ssh ael-mouzS -c "hostname"
vagrant ssh ael-mouzSW -c "hostname"
vagrant ssh ael-mouzS -c "ifconfig eth1"
vagrant ssh ael-mouzSW -c "ifconfig eth1"
vagrant ssh ael-mouzS -c "systemctl is-active k3s"
vagrant ssh ael-mouzSW -c "systemctl is-active k3s-agent"
vagrant ssh ael-mouzS -c "kubectl wait --for=condition=Ready node/ael-mouzs node/ael-mouzsw --timeout=360s"
vagrant ssh ael-mouzS -c "kubectl get nodes -o wide"
```

Expect exactly two Ready nodes with the addresses in the table. The server's
ROLES column includes control-plane. The agent can show `<none>`: an agent does
not automatically receive a worker role label, and this matches the subject's
example. EXTERNAL-IP `<none>` is normal for these private VMs.

### Diagnostics

Run in p1:

```powershell
vagrant status
vagrant ssh-config
vagrant ssh ael-mouzS -c "sudo journalctl -u k3s -b --no-pager -n 100"
vagrant ssh ael-mouzSW -c "sudo journalctl -u k3s-agent -b --no-pager -n 100"
vagrant ssh ael-mouzS -c "kubectl get pods -A -o wide"
vagrant ssh ael-mouzS -c "kubectl describe node ael-mouzsw"
vagrant ssh ael-mouzS -c "ping -c 3 192.168.56.111"
vagrant ssh ael-mouzSW -c "ping -c 3 192.168.56.110"
vagrant ssh ael-mouzS -c "ip -br addr; cat /proc/cmdline; getenforce; sudo firewall-cmd --list-all"
vagrant ssh ael-mouzSW -c "sudo journalctl -u NetworkManager -b --no-pager -n 50"
VBoxManage showvminfo ael-mouzS
VBoxManage controlvm ael-mouzS screenshotpng server-console.png
```

If SSH cannot connect, inspect the VirtualBox console before changing K3s.
If the SSH banner says `Not allowed at this time` immediately after boot,
OpenSSH may have temporarily penalized Vagrant's NAT gateway after a boot probe
exceeded LoginGraceTime. The observed penalty lasted 90 seconds. Allow it to
expire before retrying; authentication protections have not been disabled.
The VM logs are normally under `%USERPROFILE%\VirtualBox VMs\<name>\Logs`.
A guest CPU lacking x86-64-v3 is a different failure from the observed early
kernel stall; a longer SSH timeout cannot repair missing CPU features.

The tested K3s service journals have no warning entries after provisioning.
The CentOS/VirtualBox boot journal can still report virtual CPU clock,
microcode, and kernel-driver warnings; the project does not suppress those
upstream diagnostics.

References: [CentOS Stream 10 release notes](https://www.centos.org/centos10/),
[K3s requirements](https://docs.k3s.io/installation/requirements),
[K3s SELinux support](https://docs.k3s.io/advanced#selinux-support).

## Part 2

Part 2 uses the installed official CentOS Stream 10 box. It creates one VM,
`ael-mouzS`, with `eth1` at `192.168.56.110/24`, and runs a K3s server.
The VM is named `p2-ael-mouzS` in VirtualBox so it can coexist with a stopped
Part 1 VM. Stop Part 1 before starting Part 2 because both use `.110`.

```powershell
cd C:\Users\SPARROW\Desktop\Inception-of-Things\p2
vagrant validate
vagrant up
vagrant ssh ael-mouzS -c "cat /etc/centos-release; hostname; ifconfig eth1"
vagrant ssh ael-mouzS -c "kubectl get nodes -o wide"
vagrant ssh ael-mouzS -c "kubectl get deployments,pods,services,ingress -n kube-system -l project=iot-p2"
curl.exe --noproxy "*" -H "Host: app1.com" http://192.168.56.110/
curl.exe --noproxy "*" -H "Host: app2.com" http://192.168.56.110/
curl.exe --noproxy "*" -H "Host: unknown.example" http://192.168.56.110/
curl.exe --noproxy "*" http://192.168.56.110/
```

`app1.com` serves app1 (one replica), `app2.com` serves app2 (three replicas),
and any other Host header, including the bare IP, serves app3 (one replica).
The response includes the pod name. To use the names in a browser, add local
DNS/hosts entries pointing to `192.168.56.110`; the curl commands need none.

### Layout

- `Vagrantfile` creates the VM and runs the provisioners in order. It uses the
  same CentOS guest settings as Part 1 to avoid the observed early kernel stall.
  The Guest Additions check is disabled because this lab does not use them.
- `scripts/prepare.sh` installs the matching kernel modules, configures
  NetworkManager for the real `eth1` name, disables the unused Extras
  repository, removes the unavailable serial console, disables unused kdump,
  and reboots the VM.
- `confs/k3s.yaml` holds the K3s server settings and disables unused
  metrics-server and local-storage addons. `scripts/k3s.sh` checks the IP,
  prepares the kernel/firewall, and installs K3s with SELinux enforcing.
  The VM has 3 GB RAM for K3s, Traefik, and the five app pods.
- `confs/pages.yaml` holds each app's page; `confs/app1.yaml`,
  `confs/app2.yaml`, and `confs/app3.yaml` hold their Deployments and Services.
  `confs/ingress.yaml` routes by HTTP Host header. These resources live in
  `kube-system` to match the supplied correction sheet's inspection command.
- `scripts/apps.sh` applies the manifests and verifies deployment readiness
  and all three HTTP routes. `vagrant provision` reapplies everything without
  deleting cluster data. After editing the page ConfigMap, restart the apps
  with `kubectl -n kube-system rollout restart deployment/app1 deployment/app2 deployment/app3`.

For a clean rebuild, run `vagrant destroy -f` then `vagrant up` in `p2`.
This deletes the Part 2 VM and cluster data. To return to Part 1, halt the
Part 2 VM before starting the Part 1 server.

For failures, inspect `vagrant status`, `vagrant ssh-config`,
`vagrant ssh ael-mouzS -c "sudo journalctl -u k3s -b --no-pager -n 80"`,
and `vagrant ssh ael-mouzS -c "kubectl get pods -n kube-system -o wide"`.
K3s itself has no warning entries in the tested boot journal; the same
CentOS/VirtualBox kernel notices described under Part 1 may remain.
