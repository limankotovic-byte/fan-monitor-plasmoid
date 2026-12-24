#!/bin/sh
set -eu

if [ "$(id -u)" -ne 0 ]; then
    echo "Run with sudo: sudo $0" >&2
    exit 1
fi

for command_name in cat dirname id install modprobe; do
    if ! command -v "$command_name" >/dev/null 2>&1; then
        echo "Missing required command: $command_name" >&2
        exit 1
    fi
done
if [ ! -x /usr/bin/python3 ]; then
    echo "Missing required interpreter: /usr/bin/python3" >&2
    exit 1
fi

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$script_dir/../tools/init-helpers.sh"
init_system=$(detect_init_system)
if [ "$init_system" = unknown ]; then
    echo "Unsupported init system (expected systemd, OpenRC, or runit)." >&2
    exit 1
fi
parameter=/sys/module/ec_sys/parameters/write_support
interface=/sys/kernel/debug/ec/ec0/io
if [ ! -r "$parameter" ]; then
    echo "ec_sys is not loaded; attempting the safe read-only load (write_support=0)." >&2
    if ! modprobe ec_sys write_support=0; then
        echo "Could not load ec_sys. Check kernel support and run: sudo modprobe ec_sys write_support=0" >&2
        exit 1
    fi
    if [ ! -r "$parameter" ]; then
        echo "write_support is still unavailable at $parameter after loading ec_sys." >&2
        echo "Check that the running kernel provides ec_sys; the reader will not enable EC writes." >&2
        exit 1
    fi
fi
write_support=$(cat "$parameter")
if [ "$write_support" != N ]; then
    echo "Refusing setup: ec_sys write_support must be N (found '$write_support')." >&2
    echo "Do not enable EC writes for this read-only monitor." >&2
    exit 1
fi
if [ ! -r "$interface" ]; then
    echo "EC interface is missing or unreadable by root: $interface" >&2
    echo "Check debugfs: mount | grep ' on /sys/kernel/debug '. If needed: sudo mount -t debugfs debugfs /sys/kernel/debug" >&2
    echo "Then verify that /sys/kernel/debug/ec/ec0/io exists. No registers will be written." >&2
    exit 1
fi
if ! /usr/bin/python3 - "$interface" <<'PY'
import sys
try:
    with open(sys.argv[1], 'rb') as stream:
        data = stream.read(256)
except OSError as exc:
    raise SystemExit(f'Cannot read EC interface: {exc}')
if len(data) != 256:
    raise SystemExit(f'EC interface returned {len(data)} bytes; expected 256')
PY
then
    echo "Refusing setup: EC interface validation failed." >&2
    exit 1
fi

install -D -o root -g root -m 0755 "$script_dir/acer_nitro_ec_publisher.py" \
    /usr/libexec/acer-nitro-fan-monitor/ec-publisher.py
install -D -o root -g root -m 0644 "$script_dir/acer-nitro-ec-reader.modules" \
    /etc/modules-load.d/acer-nitro-ec-reader.conf
install -D -o root -g root -m 0644 "$script_dir/acer-nitro-ec-reader.modprobe" \
    /etc/modprobe.d/acer-nitro-ec-reader.conf

case "$init_system" in
    systemd)
        install -D -o root -g root -m 0644 "$script_dir/acer-nitro-ec-reader.service" \
            /etc/systemd/system/acer-nitro-ec-reader.service
        systemctl daemon-reload
        systemctl enable acer-nitro-ec-reader.service
        if systemctl is-active --quiet acer-nitro-ec-reader.service; then
            systemctl restart acer-nitro-ec-reader.service
        else
            systemctl start acer-nitro-ec-reader.service
        fi
        if ! systemctl is-active --quiet acer-nitro-ec-reader.service; then
            echo "EC reader did not stay active. Recent service log:" >&2
            systemctl --no-pager -n 30 status acer-nitro-ec-reader.service >&2 || true
            exit 1
        fi
        systemctl --no-pager --full status acer-nitro-ec-reader.service
        ;;
    openrc)
        install -D -o root -g root -m 0755 "$script_dir/openrc/acer-nitro-ec-reader" \
            /etc/init.d/acer-nitro-ec-reader
        rc-update add acer-nitro-ec-reader default
        if rc-service acer-nitro-ec-reader status >/dev/null 2>&1; then
            rc-service acer-nitro-ec-reader restart
        else
            rc-service acer-nitro-ec-reader start
        fi
        rc-service acer-nitro-ec-reader status
        ;;
    runit)
        sv_dir=$(runit_service_dir) || {
            echo "Could not locate runit service directory (/var/service, /etc/runit/runsvdir/default, or /etc/service)." >&2
            exit 1
        }
        install -D -o root -g root -m 0755 "$script_dir/runit/acer-nitro-ec-reader/run" \
            /etc/sv/acer-nitro-ec-reader/run
        ln -sfn /etc/sv/acer-nitro-ec-reader "$sv_dir/acer-nitro-ec-reader"
        wait_runit_supervise "$sv_dir/acer-nitro-ec-reader" || {
            echo "runsv did not start supervising $sv_dir/acer-nitro-ec-reader." >&2
            exit 1
        }
        if sv status "$sv_dir/acer-nitro-ec-reader" 2>/dev/null | grep -q '^run:'; then
            sv restart "$sv_dir/acer-nitro-ec-reader"
        else
            sv start "$sv_dir/acer-nitro-ec-reader"
        fi
        sv status "$sv_dir/acer-nitro-ec-reader"
        ;;
esac
