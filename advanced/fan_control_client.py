#!/usr/bin/env python3
"""Send one validated fan-control request to the privileged local service."""

import json
import socket
import sys

SOCKET_PATH = "/run/acer-nitro-fan-monitor/control.sock"


def main(argv):
    if len(argv) == 1:
        request = {"action": "status"}
    elif len(argv) == 3 and argv[1] == "mode":
        request = {"action": "mode", "mode": argv[2]}
    elif len(argv) == 4 and argv[1] == "speed":
        try:
            percent = int(argv[3])
        except ValueError:
            print(json.dumps({"ok": False, "error": "speed must be an integer"}))
            return 0
        request = {"action": "speed", "fan": argv[2], "percent": percent}
    else:
        print(json.dumps({"ok": False, "error": "usage: control-client.py [mode factory|smart|turbo|manual | speed cpu|gpu PERCENT]"}))
        return 0

    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as client:
            client.settimeout(3.0)
            client.connect(SOCKET_PATH)
            client.sendall(json.dumps(request).encode("utf-8"))
            client.shutdown(socket.SHUT_WR)
            response = client.recv(4096)
        print(response.decode("utf-8").strip())
    except OSError as exc:
        print(json.dumps({"ok": False, "error": f"Fan control service unavailable: {exc}"}))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
