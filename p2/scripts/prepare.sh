#!/usr/bin/env bash
set -Eeuo pipefail
trap 'echo "OS preparation failed at line $LINENO" >&2' ERR

# EL10 needs extra modules; Vagrant reboots into the matching kernel afterward.
# None of these packages uses Extras; its mirror is not needed by K3s either.
dnf config-manager --set-disabled extras-common
dnf install -y kernel kernel-modules-extra \
    net-tools curl container-selinux firewalld
grubby --update-kernel=ALL --args="net.ifnames=0 biosdevname=0"
grubby --update-kernel=ALL --remove-args="console=ttyS0,115200n8"
systemctl disable --now kdump.service
grubby --update-kernel=ALL --remove-args="crashkernel"
restorecon -RF /etc/NetworkManager/system-connections

for pair in enp0s3:eth0 enp0s8:eth1; do
    old=${pair%:*}
    new=${pair#*:}
    device=$old
    [[ -e /sys/class/net/$new ]] && device=$new
    connection=$(nmcli -g GENERAL.CON-UUID device show "$device")
    if [[ -n "$connection" && "$connection" != -- ]]; then
        nmcli connection modify uuid "$connection" connection.interface-name "$new"
    elif [[ "$new" == eth1 ]]; then
        nmcli connection add type ethernet ifname eth1 con-name iot-private
        connection=$(nmcli -g connection.uuid connection show iot-private)
    else
        echo "Missing NAT connection on $device" >&2
        exit 1
    fi
    if [[ "$new" == eth1 ]]; then
        nmcli connection modify uuid "$connection" \
            ipv4.method manual ipv4.addresses 192.168.56.110/24 \
            ipv4.gateway '' ipv4.never-default yes ipv6.method disabled \
            connection.autoconnect yes connection.zone public
    fi
done
