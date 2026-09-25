# Inception-of-Things: architecture and explanation guide

These diagrams describe the repository as implemented. Part 1 and Part 2 are
separate labs. **Run only one part at a time:** both use `192.168.56.110` on
the VirtualBox host-only network. All VMs use the cached CentOS Stream 10 box.

## Shared foundation

| Layer | What it does | Where to look |
| --- | --- | --- |
| Windows host | Runs Vagrant and VirtualBox; sends verification commands | `p1/` or `p2/` |
| VirtualBox adapter 1, `eth0` | NAT: SSH forwarding and outbound downloads | Each `Vagrantfile` |
| VirtualBox adapter 2, `eth1` | Host-only `192.168.56.0/24` lab network | Each `Vagrantfile`, `scripts/prepare.sh` |
| CentOS Stream 10 | Guest OS; NetworkManager owns the persistent `eth1` IP | `scripts/prepare.sh` |
| K3s | Kubernetes server or agent | `confs/*.yaml`, `scripts/k3s.sh` |

`ael-mouzS` and `ael-mouzSW` are Linux hostnames. Kubernetes resource names
are lowercase: `ael-mouzs` and `ael-mouzsw`.

```mermaid
flowchart LR
    P1["Part 1<br/>server .110 + agent .111"]
    P2["Part 2<br/>one server .110 + three apps"]
    NET["VirtualBox host-only network<br/>192.168.56.0/24"]
    P1 -->|"halt before switching"| P2
    P1 --- NET
    P2 --- NET
```

## Part 1: two-node K3s cluster

### Network topology

```mermaid
flowchart LR
    H["Windows host<br/>Vagrant + VirtualBox"]
    I["Internet<br/>package and K3s downloads"]
    subgraph V["VirtualBox host-only network: 192.168.56.0/24"]
        S["ael-mouzS<br/>eth0 NAT / eth1 192.168.56.110<br/>K3s server + API"]
        W["ael-mouzSW<br/>eth0 NAT / eth1 192.168.56.111<br/>K3s agent"]
    end
    H -->|"Vagrant SSH via NAT forwarding"| S
    H -->|"Vagrant SSH via NAT forwarding"| W
    S -->|"outbound NAT"| I
    W -->|"outbound NAT"| I
    W -->|"join and API: TCP 6443"| S
    S <-->|"Flannel VXLAN: UDP 8472<br/>kubelet: TCP 10250"| W
```

The firewall keeps SSH available. Each node accepts VXLAN and kubelet traffic
only from its peer; the server accepts the agent's API traffic on TCP 6443.
Pod and service ranges (`10.42.0.0/16` and `10.43.0.0/16`) are trusted for
cluster networking. SELinux remains enforcing. Part 1 does not run the unused
Traefik, ServiceLB, metrics-server, or local-storage addons.

### Provisioning flow

```mermaid
sequenceDiagram
    participant V as Vagrant on Windows
    participant S as ael-mouzS / K3s server
    participant W as ael-mouzSW / K3s agent
    V->>S: Create VM (2 CPU, 2 GB)
    V->>S: prepare.sh 192.168.56.110
    S->>S: Install kernel modules; configure eth1; reboot
    V->>S: Upload confs/server.yaml
    V->>S: k3s.sh server + shared lab token
    S->>S: Write root-only token; start K3s; wait Ready
    V->>W: Create VM (1 CPU, 1 GB)
    V->>W: prepare.sh 192.168.56.111
    W->>W: Install kernel modules; configure eth1; reboot
    V->>W: Upload confs/agent.yaml
    V->>W: k3s.sh agent + same token
    W->>S: Connect to https://192.168.56.110:6443
    S-->>V: kubectl reports two Ready nodes
```

The configuration path is deliberately short:

```mermaid
flowchart LR
    VF["p1/Vagrantfile<br/>VM names, IPs, roles, lab token"]
    PREP["p1/scripts/prepare.sh<br/>OS, eth1, reboot"]
    CFG["p1/confs/server.yaml<br/>p1/confs/agent.yaml"]
    K3S["p1/scripts/k3s.sh<br/>firewall, token, install, readiness"]
    GCFG["/etc/rancher/k3s/config.yaml"]
    TOKEN["/etc/rancher/k3s/token<br/>root-only"]
    VF --> PREP --> CFG --> K3S
    CFG --> GCFG
    VF -->|"same token to both nodes"| TOKEN
    K3S --> TOKEN
```

The YAML is copied to `/tmp/iot-k3s.yaml` before the script installs it as
`/etc/rancher/k3s/config.yaml`. The token is kept in a separate mode-0600 file.
The server's kubeconfig is mode 0640 and readable by the `vagrant` group.

## Part 2: one-node K3s and HTTP routing

### Network and Kubernetes objects

```mermaid
flowchart LR
    B["Browser or curl on Windows<br/>192.168.56.110:80"]
    subgraph VM["ael-mouzS · CentOS Stream 10<br/>eth0 NAT · eth1 192.168.56.110"]
        LB["K3s ServiceLB<br/>exposes port 80"]
        T["Traefik<br/>Ingress controller"]
        ING["Ingress apps<br/>Host rules"]
        S1["Service app1<br/>ClusterIP:80"]
        S2["Service app2<br/>ClusterIP:80"]
        S3["Service app3<br/>ClusterIP:80"]
        P1["Deployment app1<br/>1 Nginx pod"]
        P2["Deployment app2<br/>3 Nginx pods"]
        P3["Deployment app3<br/>1 Nginx pod"]
    end
    B --> LB --> T --> ING
    ING -->|"Host: app1.com"| S1 --> P1
    ING -->|"Host: app2.com"| S2 --> P2
    ING -->|"any other Host"| S3 --> P3
```

The three applications, Services, ConfigMap, and Ingress live in `kube-system`
and use the `project=iot-p2` label. The Services are internal `ClusterIP`
objects. Traefik and K3s ServiceLB provide the path from the host-only IP to
the selected Service. Part 2 keeps those two addons and disables unused
metrics-server and local-storage.

### Host-header decision

```mermaid
flowchart TD
    REQ["HTTP request to 192.168.56.110:80"] --> HOST{"Host header?"}
    HOST -->|"app1.com"| A1["app1 Service → 1 pod"]
    HOST -->|"app2.com"| A2["app2 Service → 3 pods"]
    HOST -->|"anything else / bare IP"| A3["app3 Service → 1 pod"]
    A1 --> RES["Response: app name + responding pod name"]
    A2 --> RES
    A3 --> RES
```

DNS is not part of the Kubernetes routing decision. A browser needs local DNS
or hosts entries for `app1.com` and `app2.com`; the `curl -H "Host: ..."`
commands below send the header directly to the VM's IP.

### Provisioning and file map

```mermaid
flowchart LR
    VF["p2/Vagrantfile<br/>one VM, 2 CPU, 3 GB"]
    PREP["scripts/prepare.sh<br/>CentOS, eth1, reboot"]
    C["confs/k3s.yaml<br/>node/IP/addons"]
    K["scripts/k3s.sh<br/>firewall + K3s Ready"]
    M["confs/pages.yaml<br/>ConfigMap: Nginx replies"]
    D["confs/app1.yaml<br/>confs/app2.yaml<br/>confs/app3.yaml<br/>Deployments + Services"]
    I["confs/ingress.yaml<br/>Host routing"]
    A["scripts/apps.sh<br/>apply, rollouts, HTTP checks"]
    VF --> PREP --> C --> K --> M --> D --> I --> A
```

Vagrant uploads each YAML file to `/tmp/iot-*.yaml`. `k3s.sh` installs the
server config. `apps.sh` applies the ConfigMap first, then the applications,
then Ingress; it waits for all Deployments and Traefik before checking routes.

## A five-minute demonstration

1. In `p1`, run `vagrant up`, then `vagrant ssh ael-mouzS -c "kubectl get nodes -o wide"`.
   Explain the two `eth1` addresses, the server/agent roles, and the agent's
   connection to TCP 6443. Show `ifconfig eth1` on each VM.
2. Run `vagrant halt` in `p1`. The shared `.110` address is now free.
3. In `p2`, run `vagrant up`, then
   `vagrant ssh ael-mouzS -c "kubectl -n kube-system get deployments app1 app2 app3"`.
   Show the Ready counts `1/1`, `3/3`, and `1/1`.
4. Run these from Windows to prove the Host rules and fallback:

   ```powershell
   curl.exe --noproxy "*" -H "Host: app1.com" http://192.168.56.110/
   curl.exe --noproxy "*" -H "Host: app2.com" http://192.168.56.110/
   curl.exe --noproxy "*" -H "Host: unknown.example" http://192.168.56.110/
   curl.exe --noproxy "*" http://192.168.56.110/
   ```

5. Explain the chain: **Host header → Ingress rule → Service → ready pod**.
   The `Pod:` line in each response identifies which replica answered.

The [README](../README.md) has full setup, verification, and diagnostic commands.
