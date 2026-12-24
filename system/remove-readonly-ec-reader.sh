#!/bin/sh
set -eu

if [ "$(id -u)" -ne 0 ]; then
    echo "Run with sudo: sudo $0" >&2
    exit 1
fi

if [ -d /run/systemd/system ] && command -v systemctl >/dev/null 2>&1; then
    systemctl disable --now acer-nitro-ec-reader.service || true
    rm -f /etc/systemd/system/acer-nitro-ec-reader.service
    systemctl daemon-reload
    systemctl reset-failed acer-nitro-ec-reader.service || true
else
    rm -f /etc/systemd/system/acer-nitro-ec-reader.service
fi

if [ -e /etc/init.d/acer-nitro-ec-reader ]; then
    if command -v rc-service >/dev/null 2>&1; then
        rc-service acer-nitro-ec-reader stop || true
    fi
    if command -v rc-update >/dev/null 2>&1; then
        rc-update del acer-nitro-ec-reader default || true
    fi
    rm -f /etc/init.d/acer-nitro-ec-reader
fi

for dir in /var/service /etc/runit/runsvdir/default /etc/service; do
    if [ -L "$dir/acer-nitro-ec-reader" ] || [ -e "$dir/acer-nitro-ec-reader" ]; then
        if command -v sv >/dev/null 2>&1; then
            sv down "$dir/acer-nitro-ec-reader" 2>/dev/null || true
        fi
        rm -f "$dir/acer-nitro-ec-reader"
    fi
done
rm -rf /etc/sv/acer-nitro-ec-reader

rm -f /etc/modules-load.d/acer-nitro-ec-reader.conf
rm -f /etc/modprobe.d/acer-nitro-ec-reader.conf
rm -f /usr/libexec/acer-nitro-fan-monitor/ec-publisher.py
rmdir /usr/libexec/acer-nitro-fan-monitor 2>/dev/null || true
# The runtime dir is shared with the fan control service; remove only the reader output.
rm -f /run/acer-nitro-fan-monitor/rpm.json
# Do not unload ec_sys: another process may be using the kernel module.
echo "Removed the Acer Nitro EC reader service. ec_sys remains loaded until reboot."
