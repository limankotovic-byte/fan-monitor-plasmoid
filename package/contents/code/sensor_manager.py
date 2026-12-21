"""Merge real sensor sources into a small JSON protocol for the plasmoid."""

import json

from sensor_backends import SensorUnavailable, read_acer_ec, read_hwmon, read_lm_sensors


def collect(ec_reader=read_acer_ec, hwmon_reader=read_hwmon, sensors_reader=read_lm_sensors):
    fans, temperatures, sources, errors = {}, {}, [], []
    try:
        fans.update(ec_reader())
        sources.append("Acer EC")
    except SensorUnavailable as exc:
        errors.append(str(exc))

    try:
        hw_fans, hw_temps = hwmon_reader()
        if hw_fans:
            # A driver-provided Acer EC hwmon source is accepted as real RPM data.
            fans.update(hw_fans)
            sources.append("Linux hwmon fan")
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
