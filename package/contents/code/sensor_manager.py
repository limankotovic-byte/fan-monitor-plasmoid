"""Merge real sensor sources into a small JSON protocol for the plasmoid."""

import json
import math
import os
import time

from sensor_backends import SensorUnavailable, read_acer_ec, read_hwmon, read_lm_sensors

EC_SERVICE_PATH = "/run/acer-nitro-fan-monitor/rpm.json"
EC_SERVICE_MAX_AGE = 10


def read_published_ec(path=EC_SERVICE_PATH, now=None):
    """Read fresh RPM-only output from the optional root EC publisher."""
    if not os.path.exists(path):
        return {}, ""
    try:
        with open(path, encoding="utf-8") as stream:
            payload = json.load(stream)
        timestamp = float(payload["timestamp"])
        age = (time.time() if now is None else now) - timestamp
        if not math.isfinite(age) or age < -5 or age > EC_SERVICE_MAX_AGE:
            return {}, "Acer EC reader data is stale"
        if payload.get("error"):
            return {}, "Acer EC reader: " + str(payload["error"])
        fans = payload.get("fans", {})
        if not isinstance(fans, dict) or not fans:
            return {}, "Acer EC reader returned no fan data"
        for value in fans.values():
            if not isinstance(value, int) or not 0 <= value <= 65535:
                raise ValueError("invalid fan RPM in EC reader data")
        return fans, ""
    except (OSError, ValueError, KeyError, TypeError) as exc:
        return {}, "Invalid Acer EC reader data: " + str(exc)


def collect(ec_service_reader=read_published_ec, ec_reader=read_acer_ec,
            hwmon_reader=read_hwmon, sensors_reader=read_lm_sensors):
    fans, temperatures, sources, errors = {}, {}, [], []
    try:
        service_fans, service_error = ec_service_reader()
    except (OSError, ValueError, TypeError) as exc:
        service_fans, service_error = {}, "Acer EC reader unavailable: " + str(exc)
    try:
        if service_fans:
            fans.update(service_fans)
            sources.append("Acer EC (read-only service)")
        else:
            fans.update(ec_reader())
            sources.append("Acer EC")
        if service_error:
            errors.append(service_error)
    except SensorUnavailable as exc:
        errors.append(str(exc))

    try:
        hw_fans, hw_temps = hwmon_reader()
        if hw_fans:
            # A driver-provided Acer EC hwmon source is accepted as real RPM data.
            fans.update(hw_fans)
            sources.append("Linux hwmon fan")
            if any(name in hw_fans for name in (
                    "CPU fan (Acer EC hwmon)", "GPU fan (Acer EC hwmon)")):
                # Direct debugfs access is expected to be denied for the Plasma
                # user. The verified Acer EC hwmon driver already supplied the
                # real RPM channels, so that fallback denial is not an error.
                errors = [error for error in errors
                          if not error.startswith("Acer EC")]
        temperatures.update(hw_temps)
    except (OSError, ValueError) as exc:
        errors.append(f"Linux hwmon unavailable: {exc}")

    if not temperatures or not fans:
        try:
            cli_fans, cli_temps = sensors_reader()
            for key, value in cli_fans.items():
                fans.setdefault(key, value)
            for key, value in cli_temps.items():
                temperatures.setdefault(key, value)
            if cli_fans or cli_temps:
                sources.append("lm-sensors")
        except SensorUnavailable as exc:
            errors.append(str(exc))

    return {"fans": fans, "temperatures": temperatures,
            "sources": list(dict.fromkeys(sources)), "errors": errors}


if __name__ == "__main__":
    try:
        print(json.dumps(collect(), separators=(",", ":")))
    except Exception as exc:  # Never let a sensor issue take down Plasma.
        print(json.dumps({"fans": {}, "temperatures": {}, "sources": [],
                          "errors": [str(exc)]}, separators=(",", ":")))
