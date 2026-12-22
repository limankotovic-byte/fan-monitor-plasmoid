#!/bin/sh
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
archive=$script_dir/acer-nitro-fan-monitor-2.2.0.plasmoid
provider=${1:-}

if [ "$(id -u)" -eq 0 ]; then
    echo "Run this script as your desktop user, without sudo." >&2
    exit 1
fi
if [ ! -f "$archive" ]; then
    if ! command -v python3 >/dev/null 2>&1; then
        echo "Plasmoid archive and Python 3 are missing; cannot build the package." >&2
        exit 1
    fi
    python3 "$script_dir/tools/build_plasmoid.py"
fi
if ! command -v kpackagetool6 >/dev/null 2>&1; then
    echo "Missing kpackagetool6. Install the Plasma 6 package tools first." >&2
    exit 1
fi

if [ -z "$provider" ]; then
    printf '%s\n' \
        "Choose the Acer Nitro fan RPM provider:" \
        "  1) Read-only EC reader service (no kernel module build)" \
        "  2) Advanced: Acer Nitro hwmon fan controls and temperature (DKMS)"
    printf 'Selection [1/2]: '
    IFS= read -r choice
    case "$choice" in
        1) provider=service ;;
        2) provider=advanced-driver ;;
        *) echo "Choose 1 or 2." >&2; exit 2 ;;
    esac
else
    case "$provider" in
        --service) provider=service ;;
        --advanced-driver) provider=advanced-driver ;;
        *) echo "Usage: $0 [--service|--advanced-driver]" >&2; exit 2 ;;
    esac
fi

if ! command -v sudo >/dev/null 2>&1; then
    echo "Missing sudo. Root is needed only for the selected sensor provider." >&2
    exit 1
fi

case "$provider" in
    service)
        if ! sudo "$script_dir/system/install-readonly-ec-reader.sh"; then
            echo "Read-only provider setup failed. The widget package was not changed." >&2
            echo "Check EC/debugfs access and write_support=N, then retry with --service." >&2
            exit 1
        fi
        if ! sudo "$script_dir/advanced/remove-hwmon-control-driver.sh"; then
            echo "Read-only service is running, but the advanced provider could not be removed." >&2
            echo "Both may be active; check for duplicate readings, then run the advanced removal script and rerun --service." >&2
            exit 1
        fi
        ;;
    advanced-driver)
        if sudo test -d /sys/module/acer_nitro_ec_control; then
            if sudo systemctl is-active --quiet acer-nitro-fan-control.service; then
                echo "Advanced driver and control service are already active. Keeping them in place."
                if ! sudo "$script_dir/system/remove-readonly-ec-reader.sh"; then
                    echo "Advanced provider remains active, but the old reader could not be removed." >&2
                    echo "Both providers may publish duplicate readings. Remove the reader, then rerun this script." >&2
                    exit 1
                fi
            else
                echo "Advanced driver is loaded but its control service is not active." >&2
                echo "Keeping the current state. Inspect the service, or remove the driver before retrying." >&2
                exit 1
            fi
        elif ! sudo "$script_dir/advanced/install-hwmon-control-driver.sh"; then
            echo "Advanced driver setup failed; attempting the read-only EC service as a fallback." >&2
            sudo "$script_dir/advanced/remove-hwmon-control-driver.sh" || true
            if sudo "$script_dir/system/install-readonly-ec-reader.sh"; then
                provider=service
                echo "Fallback succeeded. RPM monitoring is available; manual controls and EC temperatures are unavailable." >&2
            else
                echo "Both providers failed. The widget package was not changed." >&2
                echo "Advanced driver: inspect the error above, matching kernel headers, DKMS, and journalctl/dmesg." >&2
                echo "Read-only service: verify ec_sys, debugfs, and write_support=N." >&2
                exit 1
            fi
        fi
        ;;
esac

if kpackagetool6 -t Plasma/Applet -u "$archive" >/dev/null 2>&1; then
    echo "Updated Acer Nitro Fan Monitor Plasmoid."
else
    kpackagetool6 -t Plasma/Applet -i "$archive"
fi
echo "Sensor provider selected: $provider"
echo "Add or restart Acer Nitro Fan Monitor Plasmoid in Plasma to load the new version."
