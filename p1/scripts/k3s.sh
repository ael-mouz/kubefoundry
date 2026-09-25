#!/usr/bin/env bash
set -Eeuo pipefail
export PATH="/usr/local/bin:$PATH"
role=${1:?Expected server or agent}
server_ip=${2:?Expected server IP}
node_ip=${3:?Expected node IP}
token=${4:?Expected cluster token}
[[ "$role" == server || "$role" == agent ]]
trap 'echo "K3s setup failed at line $LINENO" >&2; journalctl -u k3s -u k3s-agent --no-pager -n 40 >&2 || true' ERR

ip -4 -o addr show dev eth1 | awk '{print $4}' | grep -Fxq "$node_ip/24"
ifconfig eth1
for module in overlay br_netfilter vxlan; do modprobe "$module"; done
printf 'overlay\nbr_netfilter\nvxlan\n' > /etc/modules-load.d/k3s.conf
cat > /etc/sysctl.d/90-k3s.conf <<'EOF'
net.ipv4.ip_forward = 1
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
EOF
sysctl --system >/dev/null
swapoff -a
sed -i '/^[^#].*[[:space:]]swap[[:space:]]/s/^/#/' /etc/fstab

peer_ip=192.168.56.110
[[ "$role" == server ]] && peer_ip=192.168.56.111
systemctl enable --now firewalld
firewall_rule() {
    local zone=$1 query=$2 add=$3 value=$4
    if ! firewall-cmd --permanent --zone="$zone" "$query=$value" >/dev/null; then
        firewall-cmd --permanent --zone="$zone" "$add=$value" >/dev/null
    fi
    if ! firewall-cmd --zone="$zone" "$query=$value" >/dev/null; then
        firewall-cmd --zone="$zone" "$add=$value" >/dev/null
    fi
}
firewall_rule public --query-service --add-service ssh
for port in 8472/udp 10250/tcp; do
    firewall_rule public --query-rich-rule --add-rich-rule \
        "rule family=ipv4 source address=$peer_ip/32 port port=${port%/*} protocol=${port#*/} accept"
done
if [[ "$role" == server ]]; then
    firewall_rule public --query-rich-rule --add-rich-rule \
        "rule family=ipv4 source address=$peer_ip/32 port port=6443 protocol=tcp accept"
fi
firewall_rule trusted --query-source --add-source 10.42.0.0/16
firewall_rule trusted --query-source --add-source 10.43.0.0/16

wait_for() {
    local description=$1
    shift
    for ((attempt=0; attempt<120; attempt++)); do
        if "$@"; then return 0; fi
        sleep 3
    done
    echo "Timed out waiting for $description" >&2
    return 1
}
if [[ "$role" == agent ]]; then
    wait_for 'server port 6443' timeout 2 bash -c "exec 3<>/dev/tcp/$server_ip/6443"
fi

install -d -m 0755 /etc/rancher/k3s
previous_config=$(sha256sum /etc/rancher/k3s/config.yaml /etc/rancher/k3s/token 2>/dev/null || true)
umask 077
printf '%s\n' "$token" > /etc/rancher/k3s/token
install -m 0644 /tmp/iot-k3s.yaml /etc/rancher/k3s/config.yaml

service=k3s
[[ "$role" == agent ]] && service=k3s-agent
if [[ ! -x /usr/local/bin/k3s ]] ||
   ! /usr/local/bin/k3s --version | head -n 1 | grep -Fq 'k3s version v1.36.4+k3s1' ||
   ! systemctl cat "$service" >/dev/null 2>&1; then
    installer=$(mktemp)
    trap 'rm -f "$installer"' EXIT
    curl -fsSL --retry 3 --connect-timeout 10 --max-time 120 \
        https://get.k3s.io -o "$installer"
    INSTALL_K3S_VERSION=v1.36.4+k3s1 INSTALL_K3S_EXEC="$role" \
        INSTALL_K3S_SKIP_START=true sh "$installer"
fi
# The unit contains no secret; systemd warns when its file is mode 0600.
chmod 0644 "/etc/systemd/system/$service.service"
systemctl daemon-reload
current_config=$(sha256sum /etc/rancher/k3s/config.yaml /etc/rancher/k3s/token)
if [[ "$previous_config" != "$current_config" ]]; then
    systemctl restart --no-block "$service"
else
    systemctl start --no-block "$service"
fi
wait_for "$service service" systemctl is-active --quiet "$service"
if [[ "$role" == server ]]; then
    wait_for 'server node registration' kubectl --request-timeout=5s get node ael-mouzs
    kubectl wait --for=condition=Ready node/ael-mouzs --timeout=360s
    kubectl get nodes -o wide
fi
