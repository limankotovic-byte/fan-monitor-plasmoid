#!/bin/sh
set -eu

if [ "$(id -u)" -ne 0 ]; then
    echo "Run with sudo: sudo $0" >&2
    exit 1
fi

systemctl disable --now acer-nitro-ec-reader.service || true
rm -f /etc/systemd/system/acer-nitro-ec-reader.service
rm -f /usr/libexec/acer-nitro-fan-monitor/ec-publisher.py
rmdir /usr/libexec/acer-nitro-fan-monitor 2>/dev/null || true
rm -rf /run/acer-nitro-fan-monitor
systemctl daemon-reload
