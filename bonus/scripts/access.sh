#!/usr/bin/env bash
set -Eeuo pipefail
[[ $EUID == 0 ]] || { echo 'Run with sudo.' >&2; exit 1; }
# Keep access on VM loopback. Windows can use an SSH local forward to 8090.
cat > /etc/systemd/system/iot-gitlab-forward.service <<'EOF'
[Unit]
Description=Loopback-only access to the coursework GitLab webservice
After=docker.service network-online.target
Wants=network-online.target

[Service]
Environment=KUBECONFIG=/root/.kube/iot-p3.yaml
ExecStartPre=/usr/bin/bash -c 'until /usr/local/bin/kubectl get --raw=/readyz --request-timeout=5s >/dev/null 2>&1; do sleep 3; done'
ExecStartPre=/usr/local/bin/kubectl -n gitlab wait --for=condition=Ready pod -l app=webservice --timeout=600s
ExecStart=/usr/local/bin/kubectl -n gitlab port-forward --address=127.0.0.1 service/gitlab-webservice-default 8090:8181
TimeoutStartSec=720
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
chmod 0644 /etc/systemd/system/iot-gitlab-forward.service
systemctl daemon-reload
systemctl enable --now iot-gitlab-forward.service
deadline=$((SECONDS + 600))
while (( SECONDS < deadline )); do
    if curl -fsS --connect-timeout 2 --max-time 5 http://127.0.0.1:8090/-/readiness >/dev/null 2>&1; then
        echo 'GitLab UI: http://gitlab.localhost:8090 (root). Forward localhost:8090 over SSH from Windows.'
        exit 0
    fi
    sleep 2
done
echo 'GitLab forwarding did not become ready. Check journalctl -u iot-gitlab-forward.' >&2
exit 1
