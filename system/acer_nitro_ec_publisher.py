#!/usr/bin/python3
"""Publish verified Acer Nitro EC fan RPM as read-only runtime JSON."""

import json
import os
import signal
import tempfile
import time

EC_PATH = "/sys/kernel/debug/ec/ec0/io"
WRITE_SUPPORT_PATH = "/sys/module/ec_sys/parameters/write_support"
OUTPUT_PATH = "/run/acer-nitro-fan-monitor/rpm.json"
INTERVAL_SECONDS = 2
stopping = False


def decode(data):
    if len(data) != 256:
        raise ValueError("EC interface did not return 256 bytes")
    if data[0x13:0x15] == b"\xff\xff" or data[0x15:0x17] == b"\xff\xff":
        raise ValueError("EC returned invalid fan bytes")
    return {
        "CPU fan (Acer EC)": (data[0x14] << 8) | data[0x13],
        "GPU fan (Acer EC)": (data[0x16] << 8) | data[0x15],
    }


def check_write_protection(path=WRITE_SUPPORT_PATH):
    with open(path, encoding="ascii") as parameter:
        value = parameter.read().strip().lower()
    if value not in ("n", "0", "false"):
        raise RuntimeError(f"EC write_support must be disabled (found {value!r})")


def read_fans(path=EC_PATH):
    with open(path, "rb") as ec:
        return decode(ec.read(256))


def publish(fans, error=None, output=OUTPUT_PATH):
    payload = {"fans": fans, "timestamp": time.time(), "error": error}
    directory = os.path.dirname(output)
    os.makedirs(directory, mode=0o755, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix=".rpm-", dir=directory, text=True)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            json.dump(payload, stream, separators=(",", ":"))
            stream.flush()
            os.fsync(stream.fileno())
        os.chmod(temporary, 0o644)
        os.replace(temporary, output)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


def stop(_signum, _frame):
    global stopping
    stopping = True


def main():
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    check_write_protection()
    while not stopping:
        try:
            publish(read_fans())
        except (OSError, ValueError, RuntimeError) as exc:
            publish({}, str(exc))
        time.sleep(INTERVAL_SECONDS)


if __name__ == "__main__":
    main()
