"""Read-only sensor backends for Acer Nitro Fan Monitor."""

import glob
import os
import re
import subprocess

EC_PATH = "/sys/kernel/debug/ec/ec0/io"


class SensorUnavailable(Exception):
    """Raised when a sensor backend cannot provide a reading."""


def read_text(path):
    with open(path, encoding="ascii") as stream:
        return stream.read().strip()


def decode_fan_rpm(data, low_offset, high_offset):
    """Decode the verified Acer EC layout (low byte at low_offset)."""
    if len(data) < 256:
        raise ValueError("EC data must contain 256 bytes")
    low, high = data[low_offset], data[high_offset]
    if low == 0xFF and high == 0xFF:
        raise ValueError("invalid EC fan reading")
    return (high << 8) | low


def read_acer_ec(path=EC_PATH):
    """Read only the four verified EC fan bytes; never write to the EC."""
    try:
        with open(path, "rb") as ec:
            data = ec.read(256)
    except OSError as exc:
        raise SensorUnavailable(f"Acer EC unavailable: {exc.strerror or exc}") from exc
    try:
        cpu = decode_fan_rpm(data, 0x13, 0x14)
        gpu = decode_fan_rpm(data, 0x15, 0x16)
    except ValueError as exc:
        raise SensorUnavailable(str(exc)) from exc
    return {"CPU fan (Acer EC)": cpu, "GPU fan (Acer EC)": gpu}


def read_hwmon(root="/sys/class/hwmon"):
    fans, temps = {}, {}
    for directory in sorted(glob.glob(os.path.join(root, "hwmon*"))):
        try:
            chip = read_text(os.path.join(directory, "name"))
        except OSError:
            chip = os.path.basename(directory)
        for path in glob.glob(os.path.join(directory, "fan*_input")):
            try:
                value = int(read_text(path))
                if 0 <= value <= 100000:
                    channel = os.path.basename(path)[:-6]
                    # The verified acer_nitro_ec hwmon driver maps channel 1
                    # to the EC CPU registers (0x13/0x14) and channel 2 to the
                    # GPU registers (0x15/0x16). Keep generic chips unlabeled.
                    if chip == "acer_nitro_ec" and channel == "fan1":
                        label = "CPU fan (Acer EC hwmon)"
                    elif chip == "acer_nitro_ec" and channel == "fan2":
                        label = "GPU fan (Acer EC hwmon)"
                    else:
                        label = f"{chip} / {channel}"
                    fans[label] = value
            except (OSError, ValueError):
                continue
        for path in glob.glob(os.path.join(directory, "temp*_input")):
            try:
                milli = int(read_text(path))
                if -100000 <= milli <= 200000:
                    temps[f"{chip} / {os.path.basename(path)[:-6]}"] = milli / 1000
            except (OSError, ValueError):
                continue
    return fans, temps


def read_lm_sensors():
    fans, temps = {}, {}
    try:
        result = subprocess.run(["sensors"], check=True, capture_output=True,
                                text=True, timeout=4)
    except (OSError, subprocess.SubprocessError) as exc:
        raise SensorUnavailable(f"lm-sensors unavailable: {exc}") from exc
    chip = ""
    for line in result.stdout.splitlines():
        stripped = line.strip()
        if not stripped:
            chip = ""
            continue
        if ":" not in stripped:
            chip = stripped
            continue
        fan = re.match(r"^(.+?):\s*(\d+)\s*RPM\b", stripped, re.I)
        temp = re.match(r"^(.+?):\s*\+?(-?\d+(?:\.\d+)?)\s*°C\b", stripped, re.I)
        if fan:
            fans[f"{chip} / {fan.group(1).strip()}"] = int(fan.group(2))
        if temp:
            temps[f"{chip} / {temp.group(1).strip()}"] = float(temp.group(2))
    return fans, temps
