#!/usr/bin/env bash
# Source from root-run setup scripts. Keep bootstrap apply clients bounded;
# the Kubernetes daemon and workloads are not put in this scope.
apply_manifest() {
    systemd-run --scope --quiet --property=MemoryMax=1G \
        /usr/bin/env GOMEMLIMIT=512MiB /usr/local/bin/kubectl apply \
        --server-side --field-manager=iot-bootstrap --force-conflicts \
        --validate=strict "$@"
}
