#!/bin/sh
# Installs/updates the fan-control service files and (re)starts the service once.
# Run as root (via sudo) from the desktop account.
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
desktop_user=${SUDO_USER:-}
sock=/run/acer-nitro-fan-monitor/control.sock

if [ "$(id -u)" -ne 0 ]; then
    echo "Run with sudo: sudo $0" >&2
    exit 1
fi
if [ -z "$desktop_user" ] || [ "$desktop_user" = root ] || ! id "$desktop_user" >/dev/null 2>&1; then
    echo "Run via sudo from the desktop account so the control group can be assigned." >&2
    exit 1
fi

getent group acer-nitro-control >/dev/null 2>&1 || groupadd --system acer-nitro-control
usermod -aG acer-nitro-control "$desktop_user"

install -d -o root -g root -m 0755 /usr/libexec/acer-nitro-fan-monitor
install -o root -g root -m 0755 "$script_dir/fan_control_service.py" \
    /usr/libexec/acer-nitro-fan-monitor/fan_control_service.py
install -o root -g root -m 0755 "$script_dir/fan_control_client.py" \
    /usr/libexec/acer-nitro-fan-monitor/fan_control_client.py
install -D -o root -g root -m 0644 "$script_dir/acer-nitro-fan-control.service" \
    /etc/systemd/system/acer-nitro-fan-control.service

systemctl daemon-reload
systemctl enable acer-nitro-fan-control.service

wait_socket() {
    i=0
    while [ "$i" -lt 10 ]; do
        [ -S "$sock" ] && return 0
        sleep 0.5
        i=$((i + 1))
    done
    return 1
}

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
if ! python3 /usr/libexec/acer-nitro-fan-monitor/fan_control_client.py | grep -q '"ok": *true'; then
    echo "Control service is running but did not answer a status request." >&2
    echo "Check: journalctl -u acer-nitro-fan-control.service -n 40" >&2
    exit 1
fi
echo "Fan control service is ready."
