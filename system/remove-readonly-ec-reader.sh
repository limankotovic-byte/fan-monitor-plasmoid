#!/bin/sh
set -eu

if [ "$(id -u)" -ne 0 ]; then
    echo "Run with sudo: sudo $0" >&2
    exit 1
fi
if ! command -v systemctl >/dev/null 2>&1; then
    echo "Missing required command: systemctl" >&2
    exit 1
fi

systemctl disable --now acer-nitro-ec-reader.service || true
rm -f /etc/systemd/system/acer-nitro-ec-reader.service
rm -f /etc/modules-load.d/acer-nitro-ec-reader.conf
rm -f /etc/modprobe.d/acer-nitro-ec-reader.conf
rm -f /usr/libexec/acer-nitro-fan-monitor/ec-publisher.py
rmdir /usr/libexec/acer-nitro-fan-monitor 2>/dev/null || true
# The runtime dir is shared with the fan control service; remove only the reader output.
rm -f /run/acer-nitro-fan-monitor/rpm.json
systemctl daemon-reload
systemctl reset-failed acer-nitro-ec-reader.service || true
# Do not unload ec_sys: another process may be using the kernel module.
echo "Removed the Acer Nitro EC reader service. ec_sys remains loaded until reboot."
