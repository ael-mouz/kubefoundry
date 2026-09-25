# Inception-of-Things threat model

## Executive summary

This is a temporary CentOS Stream 10/Vagrant/K3s coursework lab, reachable only
from the operator's Windows host over a VirtualBox host-only network and holding
no production data or credentials (confirmed by the operator). The main risks
are accidental reuse of the lab's committed cluster token in a shared setting,
unverified downloads during provisioning, and exposure of Part 2's unauthenticated
HTTP endpoint if the network boundary changes. Current priorities are **low to
medium** because the confirmed environment has one trusted operator and no
internet-facing listener.

## Scope and assumptions

- In scope: `p1/Vagrantfile`, `p1/scripts/`, `p1/confs/`, `p2/Vagrantfile`,
  `p2/scripts/`, and `p2/confs/`. Runtime covers the two-node Part 1 cluster
  and single-node Part 2 web lab; Vagrant provisioning is a separate operator
  activity. The repository shows no CI pipeline, database, user accounts, or
  production deployment.
- Confirmed usage: temporary lab; only the operator's Windows host can reach
  the host-only segment; no real user data or production credentials.
- Assumed: the Windows host and the local repository checkout are trusted; the
  official CentOS box source and package/download endpoints are not controlled
  by a malicious party; the user does not forward port 80 or 6443 to an
  external network. These assumptions drive the low ratings.
- Open questions if the deployment changes: Will other devices reach the
  VirtualBox network? Will the token or kubeconfig be reused? Will the app be
  exposed through a public interface or populated with sensitive data?

## System model

### Primary components

Vagrant creates VirtualBox CentOS guests and runs Bash provisioners
(`p1/Vagrantfile`, `p2/Vagrantfile`). Part 1 runs one K3s server and one agent;
their YAML declares `eth1` node IPs and a server API at `.110:6443`
(`p1/confs/server.yaml`, `p1/confs/agent.yaml`). Part 2 runs a K3s server with
Traefik and ServiceLB, plus three Nginx Deployments, Services, a ConfigMap, and
an Ingress in `kube-system` (`p2/confs/*.yaml`). The Nginx apps return static
text and pod names; no persistence or user authentication is implemented.

### Data flows and trust boundaries

1. **Operator host → guest provisioning:** Vagrant supplies shell scripts,
   YAML, VM settings, and (in Part 1) the shared cluster token over Vagrant SSH.
   The operator controls these inputs; the guest provisioners run with elevated
   privileges. Vagrant replaces the base box's insecure SSH key
   (`p1/Vagrantfile`, `p2/Vagrantfile`, `p1/scripts/k3s.sh`).
2. **Guest → internet during setup:** CentOS packages and the K3s installer
   are downloaded over package manager channels or HTTPS. `curl -fsSL` is used
   for the installer; this repository does not pin a digest for that script
   (`p1/scripts/prepare.sh`, `p1/scripts/k3s.sh`, `p2/scripts/k3s.sh`).
3. **Part 1 agent → K3s server:** The agent connects to the server API over
   HTTPS on TCP 6443 with the shared token. Firewalld limits the incoming API
   port to the agent's host-only IP; SELinux remains enforcing. The token file
   is mode 0600, but the lab token also appears in `p1/Vagrantfile`
   (`p1/confs/agent.yaml`, `p1/scripts/k3s.sh`).
4. **Part 1 node ↔ node:** Flannel VXLAN uses UDP 8472 and kubelet uses TCP
   10250 between the two peer IPs. Firewalld allows those ports only from the
   peer, while pod and service ranges are trusted locally
   (`p1/scripts/k3s.sh`).
5. **Windows HTTP client → Part 2 apps:** HTTP on TCP 80 crosses into the VM
   through ServiceLB and Traefik. The `Host` header is the routing input;
   no authentication, TLS, or rate limiting is configured. Ingress selects
   app1/app2 by exact host and app3 by a hostless fallback
   (`p2/confs/ingress.yaml`, `p2/scripts/k3s.sh`).

#### Diagram

```mermaid
flowchart LR
  subgraph Host["Trusted Windows host"]
    Operator["Operator and repository"]
    Client["HTTP client"]
  end
  subgraph Lab["VirtualBox host only network"]
    subgraph P1["Part 1 cluster"]
      Server["K3s server"]
      Agent["K3s agent"]
    end
    subgraph P2["Part 2 VM"]
      Edge["ServiceLB and Traefik"]
      Apps["Ingress and Nginx apps"]
    end
  end
  Internet["Package and K3s sources"]
  Operator -->|SSH provisioning| Server
  Operator -->|SSH provisioning| Agent
  Operator -->|SSH provisioning| Edge
  Agent -->|HTTPS API| Server
  Server -->|VXLAN and kubelet| Agent
  Client -->|HTTP| Edge
  Edge -->|Host routing| Apps
  Server -->|downloads| Internet
  Edge -->|downloads| Internet
```

Part 1 and Part 2 are alternatives, not simultaneously active at `.110`.

## Assets and security objectives

| Asset | Why it matters | Objective |
| --- | --- | --- |
| Part 1 join token and K3s admin kubeconfig | Permit joining or controlling the local cluster | Confidentiality and integrity |
| VM and cluster configuration | Determines nodes, firewall, routes, and privileges | Integrity |
| Windows host and VirtualBox boundary | Limits access to the local lab | Isolation and integrity |
| K3s and Nginx availability | Required for a successful demonstration | Availability |
| Downloaded installer and container images | Become executable or deployed content | Integrity |

## Attacker model

### Capabilities

A realistic local attacker would need access to the Windows host, repository,
or host-only network, or control over a downloaded dependency. An HTTP client
on the host can choose arbitrary `Host` headers and send repeated requests to
Part 2. A collaborator with repository access can read the lab join token.

### Non-capabilities

Under the confirmed setup, an internet user cannot directly reach the
host-only addresses. There are no user accounts, uploaded files, private data,
or application write endpoints to target. A raw `Host` header does not grant
Kubernetes API access; it only selects one of three static response apps.

## Entry points and attack surfaces

| Surface | How reached | Boundary | Notes | Evidence |
| --- | --- | --- | --- | --- |
| Vagrant shell/file provisioners | Operator runs `vagrant up` or `vagrant provision` | Host → privileged guest | Repo content becomes guest commands | `p1/Vagrantfile`, `p2/Vagrantfile` |
| K3s installer and packages | Guest downloads during setup | Internet → guest | Installer version pinned; script digest not pinned | `p1/scripts/k3s.sh`, `p2/scripts/k3s.sh`, `p1/scripts/prepare.sh` |
| K3s API TCP 6443 | Part 1 agent on `.111` | Agent → server | Token authentication; peer-IP firewall rule | `p1/confs/agent.yaml`, `p1/scripts/k3s.sh` |
| VXLAN and kubelet | Part 1 peer VM | Node ↔ node | Peer-IP rules | `p1/scripts/k3s.sh` |
| HTTP TCP 80 / `Host` header | Windows client | Host → Part 2 VM | No TLS/auth/rate limit; static responses | `p2/confs/ingress.yaml`, `p2/scripts/k3s.sh` |
| Kubeconfig | `vagrant` group inside guest | Guest user → cluster admin | Mode 0640 by design | `p1/confs/server.yaml`, `p2/confs/k3s.yaml` |

## Top abuse paths

1. **Reuse the lab token in a shared cluster:** a collaborator reads the token
   from `p1/Vagrantfile`, then joins or impersonates a node if the API becomes
   reachable. Impact: cluster integrity. This requires a deployment change.
2. **Change trusted provisioning content:** a local actor edits a Bash script
   or manifest before `vagrant provision`; Vagrant executes or applies it with
   guest privileges. Impact: guest/cluster compromise. This requires local
   write access or a malicious upstream checkout.
3. **Compromise a downloaded installer or image:** a dependency source serves
   altered content during rebuild; the guest executes the installer or runs
   the container. Impact: guest or application integrity. HTTPS and version
   pins reduce, but do not eliminate, this risk.
4. **Overload the demo HTTP service:** a local client sends repeated requests
   through port 80; Traefik or the small VM becomes unavailable. Impact: failed
   demonstration. This is limited to parties able to reach the host-only link.
5. **Expand the host-only boundary accidentally:** port forwarding, bridged
   networking, or reused manifests exposes HTTP without TLS/auth and may expose
   API access. Impact: wider denial of service or cluster takeover if token
   access accompanies it. The current Vagrantfiles do not configure this.

## Threat model table

| Threat ID | Threat source | Prerequisites | Threat action | Impact | Impacted assets | Existing controls (evidence) | Gaps | Recommended mitigations | Detection ideas | Likelihood | Impact severity | Priority |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| TM-001 | Repository reader | Token reused and API reachable | Use committed lab token to join/control cluster | Cluster integrity loss | Token, cluster | Peer-limited 6443 and mode-0600 guest token (`p1/scripts/k3s.sh`) | Token is also in `p1/Vagrantfile` | Keep token lab-only; generate a fresh secret outside version control before sharing or exposing cluster | Watch unexpected nodes with `kubectl get nodes` | Low | High | Medium |
| TM-002 | Local file writer | Ability to alter checkout before provisioning | Insert commands/manifests into privileged flow | Guest compromise | VM and cluster config | Operator starts Vagrant manually (`p1/Vagrantfile`, `p2/Vagrantfile`) | No independent approval/check of local changes | Review `git diff` before reprovisioning; restrict checkout write access | Inspect changed files and Vagrant output | Low | High | Medium |
| TM-003 | Compromised dependency source | Rebuild and altered upstream artifact | Supply malicious K3s script, package, or image | Guest/app compromise | Installer, VM | HTTPS fetch and K3s version pin (`p1/scripts/k3s.sh`, `p2/scripts/k3s.sh`) | Installer script digest and image digest not pinned | For shared environments, pin and verify artifact digests; use trusted package/image sources | Record installed K3s and image digests | Low | High | Medium |
| TM-004 | Local HTTP client | Reach `.110:80` in Part 2 | Flood unauthenticated endpoint | Demonstration outage | Availability | Host-only network and firewalld source range (`p2/Vagrantfile`, `p2/scripts/k3s.sh`) | No HTTP rate limit; small VM | Keep host-only; add rate limiting only if exposure expands | Watch Traefik logs and pod readiness | Low | Low | Low |
| TM-005 | Misconfiguration or future operator | Change network/port exposure | Expose static apps or API beyond host-only lab | Wider attack surface | Boundary, token, availability | Private-network Vagrant config (`p1/Vagrantfile`, `p2/Vagrantfile`) | HTTP has no TLS/auth, lab token reusable | Reassess before bridging or forwarding; add TLS/auth and rotate token for any shared deployment | Check VM adapters and host firewall | Low | High | Medium |

## Criticality calibration

- **Critical:** reachable pre-auth host compromise or cluster takeover with
  real credentials; neither is established in the confirmed lab.
- **High:** likely local cluster takeover or sustained outage of a shared
  environment; current single-user access keeps the modeled cases below high.
- **Medium:** conditional high-impact compromise requiring repo access, a
  dependency compromise, or expanded exposure (TM-001/002/003/005).
- **Low:** local disruption of a disposable demo endpoint (TM-004).

## Focus paths for security review

| Path | Why it matters | Related threats |
| --- | --- | --- |
| `p1/Vagrantfile` | Shared lab token and guest provisioning inputs | TM-001, TM-002, TM-005 |
| `p1/scripts/k3s.sh` | Token file, firewall, and remote installer | TM-001, TM-003, TM-005 |
| `p1/confs/server.yaml` | API address, kubeconfig permissions, addon selection | TM-001, TM-005 |
| `p1/confs/agent.yaml` | Server endpoint and token-file path | TM-001, TM-005 |
| `p2/Vagrantfile` | VM adapter and privileged provisioner order | TM-002, TM-005 |
| `p2/scripts/k3s.sh` | Port 80 rule and remote installer | TM-003, TM-004, TM-005 |
| `p2/confs/ingress.yaml` | Host routing and unauthenticated fallback | TM-004, TM-005 |
| `p2/confs/app1.yaml`, `app2.yaml`, `app3.yaml` | Container images, limits, and readiness | TM-003, TM-004 |

The modeled entry points are provisioning, downloads, cluster API/node traffic,
HTTP, and kubeconfig access. Each network boundary appears in the table or
abuse paths. Ratings reflect the operator's confirmed local, temporary use;
they are not transferable to an internet-facing deployment.
