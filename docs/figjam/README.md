# FigJam source diagrams

These Mermaid files are the FigJam-ready counterparts to the detailed
[architecture atlas](../architecture-atlas.md). They use the smaller syntax
supported by Figma's editable diagram generator: no HTML labels, no sequence
notes, and short node/edge text. Keep the atlas as the explanation and these
files as the editable diagram source.

[Open the editable FigJam board](https://www.figma.com/board/lS3xINfq22Ek4Bf0nimknI).
Parts 1 and 2 have six diagrams. Part 3 adds five more in this same board.

| File | Presentation question |
| --- | --- |
| `01-part1-topology.mmd` | Which VMs, adapters, and cluster ports exist? |
| `02-part1-provisioning.mmd` | In what order does the two-node cluster appear? |
| `03-part2-routing.mmd` | Where does an HTTP request go? |
| `04-part2-request.mmd` | Which runtime component handles each step? |
| `05-config-map.mmd` | Which repository file creates each behavior? |
| `06-trust-boundaries.mmd` | Where do credentials and unauthenticated traffic cross boundaries? |
| `07-part3-architecture.mmd` | How do CentOS, Docker, K3d, Argo CD, GitHub, and the application connect? |
| `08-part3-bootstrap.mmd` | What does installation and setup do, in order? |
| `09-part3-gitops.mmd` | How does a Git push cause the v2 rollout? |
| `10-part3-config.mmd` | Which bootstrap and application files own each resource? |
| `11-part3-access.mmd` | How do Windows requests reach the app and Argo UI? |

Part 3 presentation notes are in [part3-explanation.md](part3-explanation.md).
The five Part 3 diagrams were added successfully. The Figma Starter MCP call
limit prevented adding the separate explanation panel and checking its final
layout; the browser is not signed in for editing. The notes are preserved here
for that panel. Diagrams describe the intended public GitHub setup. Its
source is now published at `ael-mouz/ael-mouz-iot-gitops`; its v1-to-v2 and
v1-restore GitHub-backed demonstrations passed on 2026-11-09. The architecture
source has the updated name; the older Figma board labels may still show the
original planned repository name.

Source of truth: `p1/Vagrantfile`, `p1/scripts/`, `p1/confs/`,
`p2/Vagrantfile`, `p2/scripts/`, `p2/confs/`, `p3/scripts/`, `p3/confs/`,
and `bonus/`. The security assumptions are
recorded in the [threat model](../../Inception-of-Things-threat-model.md).
