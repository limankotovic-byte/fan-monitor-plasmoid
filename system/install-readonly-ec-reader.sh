#!/bin/sh
set -eu

if [ "$(id -u)" -ne 0 ]; then
    echo "Run with sudo: sudo $0" >&2
    exit 1
fi

parameter=/sys/module/ec_sys/parameters/write_support
interface=/sys/kernel/debug/ec/ec0/io
if [ ! -r "$parameter" ] || [ "$(cat "$parameter")" != N ]; then
    echo "Refusing setup: ec_sys write_support is not confirmed disabled (N)." >&2
    exit 1
fi
if [ ! -r "$interface" ]; then
    echo "EC interface is not readable by root: $interface" >&2
    exit 1
fi
if ! /usr/bin/python3 - "$interface" <<'PY'
import sys
with open(sys.argv[1], 'rb') as stream:
    if len(stream.read(256)) != 256:
        raise SystemExit('EC interface did not return 256 bytes')
PY
then
    echo "Refusing setup: EC interface validation failed." >&2
    exit 1
fi

install -D -o root -g root -m 0755 "$(dirname "$0")/acer_nitro_ec_publisher.py" \
    /usr/libexec/acer-nitro-fan-monitor/ec-publisher.py
install -D -o root -g root -m 0644 "$(dirname "$0")/acer-nitro-ec-reader.service" \
    /etc/systemd/system/acer-nitro-ec-reader.service
systemctl daemon-reload
systemctl enable --now acer-nitro-ec-reader.service
systemctl --no-pager --full status acer-nitro-ec-reader.service
