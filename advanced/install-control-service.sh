#!/bin/sh
# Installs/updates the fan-control service files and (re)starts the service once.
# Run as root (via sudo) from the desktop account.
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$script_dir/../tools/init-helpers.sh"
init_system=$(detect_init_system)
sock=/run/acer-nitro-fan-monitor/control.sock

if [ "$(id -u)" -ne 0 ]; then
    echo "Run with sudo or doas: sudo $0" >&2
    exit 1
fi
if [ "$init_system" = unknown ]; then
    echo "Unsupported init system (expected systemd, OpenRC, or runit)." >&2
    exit 1
fi
desktop_user=$(resolve_desktop_user) || {
    echo "Run via sudo or doas from the desktop account so the control group can be assigned." >&2
    exit 1
}

ensure_control_group "$desktop_user"

install -d -o root -g root -m 0755 /usr/libexec/acer-nitro-fan-monitor
install -o root -g root -m 0755 "$script_dir/fan_control_service.py" \
    /usr/libexec/acer-nitro-fan-monitor/fan_control_service.py
install -o root -g root -m 0755 "$script_dir/fan_control_client.py" \
    /usr/libexec/acer-nitro-fan-monitor/fan_control_client.py

wait_socket() {
    i=0
    while [ "$i" -lt 6 ]; do
        [ -S "$sock" ] && return 0
        sleep 1
        i=$((i + 1))
    done
    return 1
}

case "$init_system" in
    systemd)
        install -D -o root -g root -m 0644 "$script_dir/acer-nitro-fan-control.service" \
            /etc/systemd/system/acer-nitro-fan-control.service
        systemctl daemon-reload
        systemctl enable acer-nitro-fan-control.service

        # A single clean restart; if the socket is not visible afterwards (stale
        # runtime directory after rapid restarts), stop fully and start again.
        systemctl restart acer-nitro-fan-control.service
        if ! wait_socket; then
            systemctl stop acer-nitro-fan-control.service
            sleep 1
            systemctl start acer-nitro-fan-control.service
            if ! wait_socket; then
                systemctl --no-pager -n 40 status acer-nitro-fan-control.service >&2 || true
                echo "Control socket $sock did not appear." >&2
                exit 1
            fi
        fi
        ;;
    openrc)
        install -D -o root -g root -m 0755 "$script_dir/openrc/acer-nitro-fan-control" \
            /etc/init.d/acer-nitro-fan-control
        rc-update add acer-nitro-fan-control default
        if rc-service acer-nitro-fan-control status >/dev/null 2>&1; then
            rc-service acer-nitro-fan-control restart
        else
            rc-service acer-nitro-fan-control start
        fi
        if ! wait_socket; then
            rc-service acer-nitro-fan-control status >&2 || true
            echo "Control socket $sock did not appear." >&2
            exit 1
        fi
        ;;
    runit)
        sv_dir=$(runit_service_dir) || {
            echo "Could not locate runit service directory (/var/service, /etc/runit/runsvdir/default, or /etc/service)." >&2
            exit 1
        }
        install -D -o root -g root -m 0755 "$script_dir/runit/acer-nitro-fan-control/run" \
            /etc/sv/acer-nitro-fan-control/run
        ln -sfn /etc/sv/acer-nitro-fan-control "$sv_dir/acer-nitro-fan-control"
        wait_runit_supervise "$sv_dir/acer-nitro-fan-control" || {
            echo "runsv did not start supervising $sv_dir/acer-nitro-fan-control." >&2
            exit 1
        }
        if sv status "$sv_dir/acer-nitro-fan-control" 2>/dev/null | grep -q '^run:'; then
            sv restart "$sv_dir/acer-nitro-fan-control"
        else
            sv start "$sv_dir/acer-nitro-fan-control"
        fi
        if ! wait_socket; then
            sv status "$sv_dir/acer-nitro-fan-control" >&2 || true
            echo "Control socket $sock did not appear." >&2
            exit 1
        fi
        ;;
esac

if ! python3 /usr/libexec/acer-nitro-fan-monitor/fan_control_client.py | grep -q '"ok": *true'; then
    echo "Control service is running but did not answer a status request." >&2
    case "$init_system" in
        systemd) echo "Check: journalctl -u acer-nitro-fan-control.service -n 40" >&2 ;;
        openrc) echo "Check: rc-service acer-nitro-fan-control status" >&2 ;;
        runit) echo "Check: sv status acer-nitro-fan-control" >&2 ;;
    esac
    exit 1
fi
echo "Fan control service is ready."
