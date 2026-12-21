#!/bin/sh
set -eu

if [ "$(id -u)" -ne 0 ]; then
    echo "Run with sudo: sudo $0" >&2
    exit 1
fi
package=acer-nitro-ec-control
version=1.0.0
source_dir=/usr/src/$package-$version
if [ ! -d /sys/module/acer_nitro_ec_control ] \
    && [ ! -e "$source_dir" ] && ! command -v dkms >/dev/null 2>&1; then
    echo "Advanced hwmon control driver is not installed."
    exit 0
fi
for command_name in dkms modprobe depmod systemctl rm; do
    if ! command -v "$command_name" >/dev/null 2>&1; then
        echo "Missing required command: $command_name" >&2
        exit 1
    fi
done

systemctl disable --now acer-nitro-fan-control.service 2>/dev/null || true
rm -f /etc/systemd/system/acer-nitro-fan-control.service
rm -f /etc/modules-load.d/acer-nitro-ec-control.conf
rm -f /usr/libexec/acer-nitro-fan-monitor/fan_control_service.py
rm -f /usr/libexec/acer-nitro-fan-monitor/fan_control_client.py
if [ -d /sys/module/acer_nitro_ec_control ]; then
    if ! modprobe -r acer-nitro-ec-control; then
        echo "Driver is in use; close sensor readers and retry removal." >&2
        exit 1
    fi
fi
if dkms status -m "$package" -v "$version" 2>/dev/null | grep -q .; then
    dkms remove -m "$package" -v "$version" --all
fi
rm -rf "$source_dir"
systemctl daemon-reload
depmod -a
echo "Removed the Acer Nitro hwmon control driver and service."
