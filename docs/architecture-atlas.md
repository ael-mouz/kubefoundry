# Architecture atlas: Inception-of-Things Parts 1 and 2

This is the presentation version of the architecture. Each view answers a
different question: **where it runs**, **how it is built**, **how a request is
routed**, and **which file controls which behavior**. The diagrams describe the
current repository, not an idealized Kubernetes deployment. Both parts use
CentOS Stream 10 and VirtualBox. Stop one part before starting the other:
both claim `192.168.56.110`.

## Reading key

| Visual convention | Meaning |
| --- | --- |
| Blue | Windows host or Vagrant control plane |
| Purple | CentOS VM and K3s infrastructure |
| Green | Kubernetes application objects |
| Orange | Network boundary or exposed entry point |
| Solid arrow | Runtime traffic or an ordered provisioning step |
| Dashed arrow | Configuration, dependency, or a logical relationship |

## View 1 — Part 1 physical and cluster topology

```mermaid
flowchart LR
  classDef host fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
  classDef node fill:#ede9fe,stroke:#7c3aed,color:#2e1065,stroke-width:2px
  classDef process fill:#f5f3ff,stroke:#8b5cf6,color:#2e1065
  classDef boundary fill:#fff7ed,stroke:#ea580c,color:#7c2d12,stroke-width:2px
  classDef data fill:#dcfce7,stroke:#16a34a,color:#14532d

  subgraph HOST["Windows workstation — operator boundary"]
    direction TB
    OP["Operator<br/>vagrant up / ssh / kubectl"]:::host
    VB["Vagrant + VirtualBox"]:::host
    OP --> VB
  end
  subgraph PRIVATE["VirtualBox host-only segment · 192.168.56.0/24"]
    direction LR
    subgraph SERVER["VM ael-mouzS · CentOS Stream 10 · 2 CPU / 2 GiB"]
      direction TB
      SNET["eth0 NAT<br/>eth1 192.168.56.110/24"]:::boundary
      SFW["firewalld + SELinux enforcing"]:::process
      SAPI["K3s server<br/>API TCP 6443"]:::node
      SFL["Flannel VXLAN<br/>pod CIDR 10.42.0.0/16"]:::data
      SNET --> SFW --> SAPI
      SAPI --> SFL
    end
    subgraph AGENT["VM ael-mouzSW · CentOS Stream 10 · 1 CPU / 1 GiB"]
      direction TB
      WNET["eth0 NAT<br/>eth1 192.168.56.111/24"]:::boundary
      WFW["firewalld + SELinux enforcing"]:::process
      WK3S["K3s agent<br/>node ael-mouzsw"]:::node
      WFL["Flannel VXLAN"]:::data
      WNET --> WFW --> WK3S
      WK3S --> WFL
    end
  end
  VB -->|"Vagrant SSH via NAT forwarding"| SNET
  VB -->|"Vagrant SSH via NAT forwarding"| WNET
  WK3S -->|"join and control · TCP 6443"| SAPI
  SFL <-->|"encapsulated pod traffic · UDP 8472"| WFL
  SFW <-->|"kubelet · TCP 10250"| WFW
```

**What to say:** Vagrant creates two isolated VirtualBox guests. `eth0` is the
NAT adapter for SSH and downloads; `eth1` carries the stable cluster addresses.
The agent joins the server at `192.168.56.110:6443`. Flannel overlays the pod
network across the two hosts with VXLAN. The K3s server is a control-plane
node; the agent is a workload node. There is **no Part 1 application Ingress**:
Traefik, ServiceLB, metrics-server, and local-storage are disabled.

**Do not confuse these addresses:** `192.168.56.110/111` are VM addresses;
`10.42.0.0/16` is the K3s pod CIDR; `10.43.0.0/16` is the service CIDR. The
last two are internal cluster ranges, not additional VirtualBox adapters.

| Traffic | Source → destination | Purpose | Repository evidence |
| --- | --- | --- | --- |
| SSH | Vagrant → each VM, NAT forwarding | Provisioning and inspection | `p1/Vagrantfile` |
| TCP 6443 | Agent `.111` → server `.110` | Agent registration and Kubernetes API | `p1/confs/agent.yaml`, `p1/scripts/k3s.sh` |
| UDP 8472 | Server ↔ agent | Flannel VXLAN pod traffic | `p1/scripts/k3s.sh` |
| TCP 10250 | Server ↔ agent | Kubelet traffic | `p1/scripts/k3s.sh` |

## View 2 — Part 1 provisioning sequence and configuration ownership

```mermaid
sequenceDiagram
  autonumber
  actor Operator
  participant V as Vagrant / VirtualBox
  participant S as Server VM .110
  participant A as Agent VM .111
  participant K as Kubernetes API
  Operator->>V: Run vagrant up in p1
  V->>S: Create CentOS VM, NICs, CPU/RAM
  V->>S: prepare.sh(.110)
  S->>S: Install packages; rename NICs; set eth1; reboot
  V->>S: Upload server.yaml to /tmp
  V->>S: k3s.sh(server, token)
  S->>S: Set sysctl, swap, firewall; install K3s
  S->>K: Start API; register ael-mouzs
  K-->>V: Server node Ready
  V->>A: Create CentOS VM, NICs, CPU/RAM
  V->>A: prepare.sh(.111)
  A->>A: Install packages; rename NICs; set eth1; reboot
  V->>A: Upload agent.yaml to /tmp
  V->>A: k3s.sh(agent, same token)
  A->>S: Check TCP 6443; join server
  A->>K: Register ael-mouzsw
  K-->>Operator: kubectl shows two Ready nodes
```

The server is provisioned before the agent so the API exists when the agent
joins. The `Vagrantfile` owns VM shape, IPs, role, and the shared **local-lab**
token. `prepare.sh` owns CentOS/kernel/NetworkManager preparation. The two YAML
files own K3s node configuration; `k3s.sh` installs the relevant YAML at
`/etc/rancher/k3s/config.yaml`, writes the token to a separate root-only file,
and waits for readiness. The token is intentionally present in the Vagrantfile
for this local exercise; it must be changed before any shared environment.

## View 3 — Part 2 runtime and request routing

```mermaid
flowchart LR
  classDef client fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
  classDef edge fill:#fff7ed,stroke:#ea580c,color:#7c2d12,stroke-width:2px
  classDef infra fill:#ede9fe,stroke:#7c3aed,color:#2e1065,stroke-width:2px
  classDef app fill:#dcfce7,stroke:#16a34a,color:#14532d,stroke-width:2px

  C["Windows client<br/>curl or browser"]:::client
  subgraph VM["Single CentOS VM · 192.168.56.110 · K3s server · 2 CPU / 3 GiB"]
    direction LR
    LB["ServiceLB<br/>host port 80"]:::edge
    TR["Traefik<br/>Ingress controller"]:::infra
    I["Ingress apps<br/>kube-system"]:::infra
    S1["Service app1<br/>ClusterIP:80"]:::app
    S2["Service app2<br/>ClusterIP:80"]:::app
    S3["Service app3<br/>ClusterIP:80"]:::app
    P1["Deployment app1<br/>1 ready Nginx pod"]:::app
    P2["Deployment app2<br/>3 ready Nginx pods"]:::app
    P3["Deployment app3<br/>1 ready Nginx pod"]:::app
    CM["ConfigMap app-pages<br/>app1.conf / app2.conf / app3.conf"]:::app
  end
  C -->|"HTTP TCP 80 · Host header"| LB --> TR --> I
  I -->|"Host app1.com"| S1 --> P1
  I -->|"Host app2.com"| S2 --> P2
  I -->|"other Host or bare IP"| S3 --> P3
  CM -.->|"read-only Nginx configuration"| P1
  CM -.->|"read-only Nginx configuration"| P2
  CM -.->|"read-only Nginx configuration"| P3
```

**What to say:** The client connects to the VM's host-only address on port 80.
K3s ServiceLB gets traffic to Traefik. Traefik evaluates the `Ingress apps`
rules: exact `Host: app1.com` and `Host: app2.com` select their Services; the
hostless rule sends any unmatched host to app3. Each Service selects pods by
the `app` label. Three app2 replicas mean three **possible backends**, not
three responses to one request. The ConfigMap supplies each pod's Nginx
response text. Browser names require a local hosts/DNS entry; `curl -H` can
demonstrate routing directly against the IP.

| Object | Part 2 configuration | Why it exists |
| --- | --- | --- |
| K3s server | `p2/confs/k3s.yaml` | Node identity, eth1 IP, Traefik and ServiceLB enabled |
| ConfigMap | `p2/confs/pages.yaml` | Three separate Nginx response definitions |
| Deployments + Services | `p2/confs/app1.yaml`, `app2.yaml`, `app3.yaml` | One, three, one replicas; internal stable Service names |
| Ingress | `p2/confs/ingress.yaml` | Two named hosts plus hostless fallback |
| Namespace and label | `kube-system`, `project=iot-p2` | Match correction-sheet inspection and isolate lab queries |

## View 4 — One HTTP transaction, step by step

```mermaid
sequenceDiagram
  autonumber
  actor Client as Windows client
  participant LB as ServiceLB :80
  participant T as Traefik
  participant I as Ingress rules
  participant S as Selected Service
  participant P as Ready Nginx pod
  Client->>LB: GET /, Host: app2.com
  LB->>T: Forward HTTP request
  T->>I: Match host and path prefix /
  I-->>T: app2 Service, port 80
  T->>S: Forward request
  S->>P: Choose one of three ready app2 pods
  P-->>S: Hello from app2 + pod name
  S-->>T: HTTP 200
  T-->>Client: HTTP 200 and response body
  Note over Client,I: app1.com selects app1; every other host selects app3
```

`readinessProbe` on port 80 prevents a not-yet-serving pod from becoming a
ready backend. All three Deployments request `10m` CPU and `16Mi` memory per
pod, with `250m` CPU and `128Mi` memory limits. The response includes the pod
name so you can demonstrate which replica handled each request. Those settings
are in `p2/confs/app*.yaml` and `p2/confs/pages.yaml`.

## View 5 — File-to-runtime traceability

```mermaid
flowchart TB
  classDef source fill:#dbeafe,stroke:#2563eb,color:#172554
  classDef script fill:#ede9fe,stroke:#7c3aed,color:#2e1065
  classDef runtime fill:#dcfce7,stroke:#16a34a,color:#14532d

  subgraph P1["Part 1 · two-node cluster"]
    P1V["p1/Vagrantfile<br/>VM definitions + token"]:::source
    P1PREP["p1/scripts/prepare.sh<br/>CentOS + eth1"]:::script
    P1Y["p1/confs/server.yaml + agent.yaml<br/>K3s identity + network"]:::source
    P1K["p1/scripts/k3s.sh<br/>firewall + install + wait"]:::script
    P1R["Two Ready Kubernetes nodes"]:::runtime
    P1V --> P1PREP --> P1Y --> P1K --> P1R
  end
  subgraph P2["Part 2 · app routing"]
    P2V["p2/Vagrantfile<br/>single VM + upload order"]:::source
    P2PREP["p2/scripts/prepare.sh<br/>CentOS + eth1"]:::script
    P2Y["p2/confs/k3s.yaml<br/>K3s + Traefik + ServiceLB"]:::source
    P2K["p2/scripts/k3s.sh<br/>firewall + install + wait"]:::script
    P2M["p2/confs/pages.yaml + app*.yaml + ingress.yaml<br/>ConfigMap + apps + Host rules"]:::source
    P2A["p2/scripts/apps.sh<br/>apply + rollouts + HTTP checks"]:::script
    P2R["Port 80 → Traefik → app1 / app2 / app3"]:::runtime
    P2V --> P2PREP --> P2Y --> P2K --> P2M --> P2A --> P2R
  end
```

This is a **dependency map**, not a second network diagram. Vagrant uploads
the YAML into `/tmp`, then the scripts install or apply it. Editing a YAML
manifest changes Kubernetes state only after `vagrant provision` or an
equivalent `kubectl apply`; editing a page mounted with `subPath` also needs a
Deployment restart to refresh running pods. The detailed commands are in the
[README](../README.md).

## Trust boundaries and security interpretation

The lab is temporary, reachable only from the operator's own Windows host over
the VirtualBox host-only network, and contains no production data or secrets
(user-confirmed). The relevant boundaries are host → guest provisioning,
agent → K3s server, and Windows HTTP client → Part 2's unauthenticated port 80.
The diagram and prioritized abuse paths are in the
[repository threat model](../Inception-of-Things-threat-model.md). Its findings
are calibrated for a local coursework lab and should be revisited if the VMs
are exposed to teammates, another network, or real credentials.

## Five-minute presentation script

1. Show **View 1**: identify NAT `eth0`, host-only `eth1`, the server and agent,
   then name the three cluster ports. Run `kubectl get nodes -o wide` in Part 1.
2. Show **View 2**: follow Vagrant → OS preparation → K3s server → K3s agent.
   Point to the exact YAML and script that own each step.
3. Halt Part 1 and start Part 2; both use `.110`.
4. Show **Views 3–4**: run the four `curl.exe --noproxy "*"` examples from the
   README. Explain Host matching, fallback, Services, and the `1/3/1` replicas.
5. Show **View 5** to answer “where would I change this behavior?” Finish with
   the [trust-boundary model](../Inception-of-Things-threat-model.md).

The earlier [compact guide](architecture.md) remains a quick-reference view.
