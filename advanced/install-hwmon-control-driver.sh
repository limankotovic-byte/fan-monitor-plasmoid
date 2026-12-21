#!/bin/sh
set -eu

if [ "$(id -u)" -ne 0 ]; then
    echo "Run with sudo: sudo $0" >&2
    exit 1
fi

for command_name in cat dkms install modprobe depmod uname systemctl groupadd usermod getent grep id dirname; do
    if ! command -v "$command_name" >/dev/null 2>&1; then
        echo "Missing required command: $command_name" >&2
        exit 1
    fi
done

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
driver_dir=$script_dir/driver
kernel=$(uname -r)
kernel_build=/lib/modules/$kernel/build
package=acer-nitro-ec-control
version=1.0.0
source_dir=/usr/src/$package-$version

for source_file in acer-nitro-ec-control.c Makefile dkms.conf; do
    if [ ! -r "$driver_dir/$source_file" ]; then
        echo "Bundled driver source is missing: $driver_dir/$source_file" >&2
        echo "Run this installer from a complete project checkout or source archive." >&2
        exit 1
    fi
done

if [ ! -e "$kernel_build/Makefile" ]; then
    echo "Kernel headers are missing: $kernel_build" >&2
    echo "Install headers matching the running kernel ($kernel), then retry." >&2
    exit 1
fi
if systemctl is-active --quiet acer-nitro-ec-reader.service 2>/dev/null; then
    echo "The EC reader service is active. Select the installer switch or remove it first." >&2
    exit 1
fi
if [ -d /sys/module/acer_nitro_ec_control ]; then
    echo "The advanced driver is already loaded." >&2
    exit 1
fi

install -d -o root -g root -m 0755 "$source_dir"
install -o root -g root -m 0644 "$driver_dir/acer-nitro-ec-control.c" "$source_dir/"
install -o root -g root -m 0644 "$driver_dir/Makefile" "$source_dir/"
install -o root -g root -m 0644 "$driver_dir/dkms.conf" "$source_dir/"

if dkms status -m "$package" -v "$version" 2>/dev/null | grep -q .; then
    dkms remove -m "$package" -v "$version" --all
fi
dkms add -m "$package" -v "$version"
dkms build -m "$package" -v "$version" -k "$kernel"
dkms install -m "$package" -v "$version" -k "$kernel"

install -D -o root -g root -m 0644 /dev/null \
    /etc/modules-load.d/acer-nitro-ec-control.conf
printf '%s\n' acer-nitro-ec-control > /etc/modules-load.d/acer-nitro-ec-control.conf
modprobe acer-nitro-ec-control

found=false
for name_file in /sys/class/hwmon/hwmon*/name; do
    [ -r "$name_file" ] || continue
    if [ "$(cat "$name_file")" = acer_nitro_ec ]; then
        hwmon_dir=${name_file%/name}
        [ -r "$hwmon_dir/fan1_input" ] && [ -r "$hwmon_dir/fan2_input" ] \
            && [ -r "$hwmon_dir/temp1_input" ] && [ -r "$hwmon_dir/temp2_input" ] \
            && [ -w "$hwmon_dir/pwm1" ] && [ -w "$hwmon_dir/pwm2" ] \
            && [ -w "$hwmon_dir/pwm1_enable" ] && [ -w "$hwmon_dir/pwm2_enable" ] || {
            echo "Driver loaded but fan, temperature, or control files are unavailable." >&2
            exit 1
        }
        printf 'Acer hwmon is ready: CPU %s RPM, GPU %s RPM\n' \
            "$(cat "$hwmon_dir/fan1_input")" "$(cat "$hwmon_dir/fan2_input")"
        found=true
        break
    fi
done

if [ "$found" != true ]; then
    echo "Driver loaded, but acer_nitro_ec hwmon was not found." >&2
    echo "Check dmesg and Secure Boot status; the driver supports AN515-44 only." >&2
    exit 1
fi

desktop_user=${SUDO_USER:-}
if [ -z "$desktop_user" ] || [ "$desktop_user" = root ] || ! id "$desktop_user" >/dev/null 2>&1; then
    echo "Run via sudo from the desktop account so the control group can be assigned." >&2
    exit 1
fi
if ! getent group acer-nitro-control >/dev/null 2>&1; then
    groupadd --system acer-nitro-control
fi
usermod -aG acer-nitro-control "$desktop_user"
install -d -o root -g root -m 0755 /usr/libexec/acer-nitro-fan-monitor
install -o root -g root -m 0755 "$script_dir/fan_control_service.py" \
    /usr/libexec/acer-nitro-fan-monitor/fan_control_service.py
install -o root -g root -m 0755 "$script_dir/fan_control_client.py" \
    /usr/libexec/acer-nitro-fan-monitor/fan_control_client.py
install -D -o root -g root -m 0644 "$script_dir/acer-nitro-fan-control.service" \
    /etc/systemd/system/acer-nitro-fan-control.service
systemctl daemon-reload
systemctl enable --now acer-nitro-fan-control.service
if ! systemctl is-active --quiet acer-nitro-fan-control.service; then
    systemctl --no-pager -n 40 status acer-nitro-fan-control.service >&2 || true
    exit 1
fi
echo "Added $desktop_user to acer-nitro-control; log out and back in to enable widget controls."
