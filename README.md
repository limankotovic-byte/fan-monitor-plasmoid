# Acer Nitro Fan Monitor Plasmoid

A Plasma 6 widget based on the original Fan Monitor UI. It retains the themes, animated fan icon, settings, and RPM history graph, and reads actual sensor data through small read-only Linux backends.

## Sensors and safety

- **Acer EC:** reads only the 256-byte `/sys/kernel/debug/ec/ec0/io` interface. Verified fan byte mapping is CPU low/high `0x13`/`0x14` and GPU low/high `0x15`/`0x16`; RPM is `(high << 8) | low`. The plasmoid never writes to the EC.
- **Linux hwmon:** reads `fan*_input` and `temp*_input` files when a driver exposes them. It does not read or write PWM controls.
- **lm-sensors:** supplies temperatures and any standard fan RPM values available from the `sensors` command.

Unavailable sources are omitted and shown as an error in the expanded widget. No simulated measurements are used. Standard installations often restrict the debugfs EC file to root, in which case EC RPM remains unavailable to the desktop user. Do not run Plasma as root or grant broad sudo access. Configure a narrowly scoped, read-only access mechanism only if you understand the security implications; otherwise use a kernel hwmon driver that exposes read-only fan inputs.

### Optional read-only EC reader service

For systems where only root can read the EC interface, this checkout includes a small system service. It reads the 256-byte EC file as root, extracts only the verified CPU/GPU RPM registers, and publishes only those two values under `/run/acer-nitro-fan-monitor/rpm.json`. The service checks that the kernel's `ec_sys` `write_support` parameter is `N` before starting. The plasmoid remains unprivileged and reads the RPM-only output. Installing the service requires one administrator command; it does not add a sudoers rule or enable EC writes.

```sh
sudo ./system/install-readonly-ec-reader.sh
kpackagetool6 -t Plasma/Applet -u acer-nitro-fan-monitor-2.0.0.plasmoid
```

Then restart Plasma or remove and re-add the widget so its QML reloads. Remove the helper service with:

```sh
sudo ./system/remove-readonly-ec-reader.sh
```

Check the helper and readings with:

```sh
systemctl status acer-nitro-ec-reader.service
cat /run/acer-nitro-fan-monitor/rpm.json
journalctl -u acer-nitro-ec-reader.service -n 30 --no-pager
```

The installer refuses to proceed unless the EC node is readable by root, returns 256 bytes, and `write_support` is confirmed disabled. It installs a root-owned reader under `/usr/libexec` and a hardened systemd unit. The provided Acer hwmon driver lists AN515-44 and read-only fan inputs, but also exports writable PWM and fan-mode controls; this widget does not install or rely on it.

The maintained community `acer-nitro-ec` driver source lists AN515-44 support and exposes `fan1_input`/`fan2_input`, but the reviewed implementation also provides writable PWM and fan-mode controls. This widget does not install or rely on that module. Driver/kernel compatibility and write-capable controls are outside this project's scope. The standard hwmon backend will automatically use fan inputs if another installed driver exposes them.

Temperatures can come from hwmon or `lm-sensors`; the known setup reports CPU and GPU temperatures but does not expose standard fan RPM. Kernel detected during development: `7.3.9-pikaos` (runtime machine; other kernels may differ).

## Install

Requirements: KDE Plasma 6, Python 3, and optionally `lm-sensors`.

From a checkout, install for the current user:

```sh
kpackagetool6 -t Plasma/Applet -i package
```

Upgrade an existing installation with the same plugin ID:

```sh
kpackagetool6 -t Plasma/Applet -u package
```

Then add **Acer Nitro Fan Monitor Plasmoid** from the Plasma widget browser. To build the distributable archive:

```sh
zip -r acer-nitro-fan-monitor-2.0.0.plasmoid package
```

Install the archive with:

```sh
kpackagetool6 -t Plasma/Applet -i acer-nitro-fan-monitor-2.0.0.plasmoid
```

Remove it with:

```sh
kpackagetool6 -t Plasma/Applet -r com.sexol123.acernitrofanmonitor
```

If replacing the original Fan Monitor, remove `com.liman.fanmonitor` separately after installing this new plugin ID.

## Development and validation

Run the test suite:

```sh
python3 -m unittest discover -s tests -p 'test_*.py' -v
```

Validate metadata and install/upgrade locally:

```sh
python3 -m json.tool package/metadata.json >/dev/null
kpackagetool6 -t Plasma/Applet -i package
kpackagetool6 -t Plasma/Applet -u package
```

Hardware readings can be checked as the desktop user by running the bundled manager:

```sh
python3 package/contents/code/sensor_manager.py
```

The JSON response reports the data source and any access errors. A working `.plasmoid` package does not imply EC access; that depends on the running kernel's permissions and available driver interfaces.

## Preserved widget features

Three visual themes, configurable thresholds and polling, optional animation, compact panel RPM display, and 2/5/8 hour RPM history remain available. The expanded widget shows separate CPU and GPU RPM cards, with a selector for both fans or either fan individually. History uses actual observed RPM readings only.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
