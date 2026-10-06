#!/usr/bin/env bash
set -Eeuo pipefail
# Fixed replicas do not need the upstream chart's unconditional HPAs.
# Drop them before Helm applies/stores the manifest; no metrics-server is needed.
awk '
function emit() {
    if (document !~ /\nkind: HorizontalPodAutoscaler\n/) printf "%s", document
}
/^---[[:space:]]*$/ { emit(); document="---\n"; next }
{ document=document $0 "\n" }
END { emit() }
'
