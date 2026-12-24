#!/bin/sh
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
archive=$script_dir/acer-nitro-fan-monitor-2.5.0.plasmoid
provider=${1:-}

if [ "$(id -u)" -eq 0 ]; then
    echo "Run this script as your desktop user, without sudo." >&2
    exit 1
fi
if [ ! -f "$archive" ] || { command -v python3 >/dev/null 2>&1 && [ -f "$script_dir/tools/build_plasmoid.py" ] && [ -n "$(find "$script_dir/package" -type f -newer "$archive" 2>/dev/null | head -n 1)" ]; }; then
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
    IFS= read -r choice || choice=""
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

if command -v sudo >/dev/null 2>&1; then
    root_cmd=sudo
elif command -v doas >/dev/null 2>&1; then
    root_cmd=doas
else
    echo "Missing sudo/doas. Root is needed only for the selected sensor provider." >&2
    exit 1
fi

run_as_root() {
    "$root_cmd" "$@"
}

. "$script_dir/tools/init-helpers.sh"
init_system=$(detect_init_system)

# Supported service managers: systemd, OpenRC, and runit.
# On other init systems (s6, dinit, sysvinit) install only the widget and print manual steps.
if [ "$init_system" = unknown ]; then
    echo "Unsupported init system detected (expected systemd, OpenRC, or runit)." >&2
    echo "Installing only the widget. Start the background service manually with your init system:" >&2
    echo "  read-only RPM : python3 system/acer_nitro_ec_publisher.py   (as root)" >&2
    echo "  fan control   : python3 advanced/fan_control_service.py     (as root, after loading acer-nitro-ec-control)" >&2
    echo "  copy advanced/fan_control_*.py to /usr/libexec/acer-nitro-fan-monitor/ first." >&2
    provider=manual
fi

case "$provider" in
    manual) ;;
    service)
        if ! run_as_root "$script_dir/system/install-readonly-ec-reader.sh"; then
            echo "Read-only provider setup failed. The widget package was not changed." >&2
            echo "Check EC/debugfs access and write_support=N, then retry with --service." >&2
            exit 1
        fi
        if ! run_as_root "$script_dir/advanced/remove-hwmon-control-driver.sh"; then
            echo "Read-only service is running, but the advanced provider could not be removed." >&2
            echo "Both may be active; check for duplicate readings, then run the advanced removal script and rerun --service." >&2
            exit 1
        fi
        ;;
    advanced-driver)
        if run_as_root test -d /sys/module/acer_nitro_ec_control; then
            if run_as_root sh -c '. "$1" && service_is_active acer-nitro-fan-control' sh "$script_dir/tools/init-helpers.sh"; then
                echo "Advanced driver is already loaded. Refreshing the control service files."
                if ! run_as_root "$script_dir/advanced/install-control-service.sh"; then
                    echo "Control service update failed; see messages above." >&2
                    exit 1
                fi
                if ! run_as_root "$script_dir/system/remove-readonly-ec-reader.sh"; then
                    echo "Advanced provider remains active, but the old reader could not be removed." >&2
                    echo "Both providers may publish duplicate readings. Remove the reader, then rerun this script." >&2
                    exit 1
                fi
            else
                echo "Advanced driver is loaded but its control service is not active; starting it."
                if ! run_as_root "$script_dir/advanced/install-control-service.sh"; then
                    echo "Control service could not be started; see messages above." >&2
                    exit 1
                fi
                if ! run_as_root "$script_dir/system/remove-readonly-ec-reader.sh"; then
                    echo "Old reader could not be removed; duplicate readings are possible." >&2
                fi
            fi
        elif ! run_as_root "$script_dir/advanced/install-hwmon-control-driver.sh"; then
            echo "Advanced driver setup failed; attempting the read-only EC service as a fallback." >&2
            run_as_root "$script_dir/advanced/remove-hwmon-control-driver.sh" || true
            if run_as_root "$script_dir/system/install-readonly-ec-reader.sh"; then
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
if [ "$provider" = advanced-driver ] && ! id -nG | tr ' ' '\n' | grep -qx acer-nitro-control; then
    echo "NOTE: log out and back in once so your session joins the acer-nitro-control group; until then fan controls stay unavailable."
fi
printf 'Restart Plasma now to load the new version? [y/N]: '
answer=n
if [ -t 0 ]; then IFS= read -r answer || answer=n; fi
case "$answer" in
    y|Y|yes|YES|д|Д|да|Да)
        "$script_dir/restart-plasma.sh" || echo "Restart failed; run $script_dir/restart-plasma.sh manually." >&2
        ;;
    *)
        echo "Skipped. Restart later with: $script_dir/restart-plasma.sh"
        ;;
esac
