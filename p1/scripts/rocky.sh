#!/usr/bin/env bash
set -euo pipefail

# Rocky Linux on Windows has no serial device when UART is disabled.
if grep -q '^0: uart:unknown' /proc/tty/driver/serial; then
    grubby --update-kernel=ALL --remove-args="console=ttyS0,115200n8 elevator=noop"
    systemctl stop serial-getty@ttyS0.service
fi

# Container runtime policy for SELinux
dnf install -y container-selinux

# Apply the node's firewall zone and trust the internal pod and service networks.
install -m 644 /tmp/iot-zone.xml /etc/firewalld/zones/iot.xml
firewall-cmd --permanent --zone=trusted --add-source=10.42.0.0/16 --add-source=10.43.0.0/16
firewall-cmd --reload
