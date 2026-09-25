#!/usr/bin/env bash
set -Eeuo pipefail
export PATH="/usr/local/bin:$PATH"
trap 'echo "K3s setup failed at line $LINENO" >&2; journalctl -u k3s --no-pager -n 40 >&2 || true' ERR

ip -4 -o addr show dev eth1 | awk '{print $4}' | grep -Fxq '192.168.56.110/24'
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
firewall_rule public --query-rich-rule --add-rich-rule 'rule family=ipv4 source address=192.168.56.0/24 port port=80 protocol=tcp accept'
firewall_rule trusted --query-source --add-source 10.42.0.0/16
firewall_rule trusted --query-source --add-source 10.43.0.0/16

install -d -m 0755 /etc/rancher/k3s
previous_config=$(sha256sum /etc/rancher/k3s/config.yaml 2>/dev/null || true)
install -m 0644 /tmp/iot-k3s.yaml /etc/rancher/k3s/config.yaml

if [[ ! -x /usr/local/bin/k3s ]] ||
   ! /usr/local/bin/k3s --version | head -n 1 | grep -Fq 'k3s version v1.36.4+k3s1' ||
   ! systemctl cat k3s >/dev/null 2>&1; then
    installer=$(mktemp)
    trap 'rm -f "$installer"' EXIT
    curl -fsSL --retry 3 --connect-timeout 10 --max-time 120 \
        https://get.k3s.io -o "$installer"
    INSTALL_K3S_VERSION=v1.36.4+k3s1 INSTALL_K3S_EXEC=server \
        INSTALL_K3S_SKIP_START=true sh "$installer"
fi
chmod 0644 /etc/systemd/system/k3s.service
systemctl daemon-reload
if [[ "$previous_config" != "$(sha256sum /etc/rancher/k3s/config.yaml)" ]]; then
    systemctl restart --no-block k3s
else
    systemctl start --no-block k3s
fi

for ((attempt=0; attempt<120; attempt++)); do
    if kubectl --request-timeout=5s get node ael-mouzs >/dev/null 2>&1; then break; fi
    sleep 3
done
kubectl wait --for=condition=Ready node/ael-mouzs --timeout=360s
kubectl get nodes -o wide
