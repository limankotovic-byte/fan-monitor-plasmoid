# Acer Nitro Fan Monitor Plasmoid

A KDE Plasma 6 widget for monitoring CPU and GPU temperatures and fan RPM on Acer Nitro laptops. The widget keeps the original fan animation and three themes, and adds Acer Nitro red, NVIDIA green, graphite dark, and silver light themes. It also provides compact panel display, configurable thresholds, and 2/5/8 hour RPM graphs. When enabled, each selected fan icon spins independently in proportion to that fan's measured RPM. It does not simulate sensor readings.

The main target is Acer Nitro AN515-44. Other Acer models are not assumed to share its verified EC map.

## Fan thresholds, colors, and animation

The Warning and Critical RPM values in the widget settings also control the visual fan status. Below Warning, each fan uses its configured individual icon and text colors (or the theme's CPU/GPU colors). At Warning, its icon, RPM text, and graph points switch to the theme's warning color; at Critical they switch to the critical color. The graph draws dashed horizontal guides at both threshold values. The same thresholds set three deliberately slow animation speeds: normal below Warning, warning from Warning up to Critical, and critical at or above Critical. Each fan is evaluated independently, so changing one fan's RPM does not affect the other's color or rotation speed.

## Sensor sources and safety

The sensor manager combines these read-only sources:

1. **Acer EC RPM** — CPU fan low/high bytes at `0x13`/`0x14`, GPU fan low/high bytes at `0x15`/`0x16`. RPM is `(high << 8) | low`. These offsets are the verified AN515-44 mapping used by this project.
2. **Linux hwmon** — reads existing `fan*_input` and `temp*_input` files. It never reads or writes `pwm*` controls.
3. **lm-sensors** — provides available temperatures and any standard fan RPM sensors.

When hwmon reports the verified `acer_nitro_ec` chip, `fan1_input` is identified as the CPU fan and `fan2_input` as the GPU fan using that driver's AN515-44 source mapping. If these hwmon RPM readings are available, a denial from the separate debugfs interface is treated as an unused fallback, not shown as a sensor error.

A fan card shows `--- RPM` when its fan source is unavailable. The status badge can still say `Connected` when temperatures are available; this means at least one sensor source returned data, not that both fan RPM sensors are connected.

The plasmoid runs as the desktop user. If that user cannot read the EC debugfs node, an optional small root service can publish just the two verified RPM values. That service opens the EC file read-only, writes no EC registers, and publishes only RPM JSON in `/run`. It checks that `ec_sys` has `write_support=N` before running. It creates no sudoers rule and does not run Plasma as root. The service is optional; the widget remains usable for temperatures without it.

Never enable `write_support`, run Plasma as root, or change fan curves or BIOS settings for this widget.

## Requirements

| Feature | Requirements |
| --- | --- |
| Widget | KDE Plasma 6, `kpackagetool6`, Python 3 |
| Temperature fallback | `lm-sensors` and the `sensors` command (optional if hwmon already provides temperatures) |
| EC reader service | systemd, `/usr/bin/python3`, loaded `ec_sys` module, debugfs EC node at `/sys/kernel/debug/ec/ec0/io` |
| Package build | Python 3 standard library only; no `zip` command required |

The service installer verifies that the EC node can be read by root and returns exactly 256 bytes. It refuses to install unless `/sys/module/ec_sys/parameters/write_support` contains `N`.

## Install the widget

Clone the official fork on the supported branch, then enter the checkout:

```sh
git clone --branch acer-nitro https://github.com/sexol123/acer-nitro-fan-monitor-plasmoid.git
cd acer-nitro-fan-monitor-plasmoid
```

Install for the current user:

```sh
kpackagetool6 -t Plasma/Applet -i package
```

Or install the included archive:

```sh
kpackagetool6 -t Plasma/Applet -i acer-nitro-fan-monitor-2.0.0.plasmoid
```

Add **Acer Nitro Fan Monitor Plasmoid** from Plasma’s widget browser. When replacing an existing version, upgrade it with:

```sh
kpackagetool6 -t Plasma/Applet -u acer-nitro-fan-monitor-2.0.0.plasmoid
```

Plasma can keep an already loaded QML instance after an upgrade. Restart the shell or remove and add the widget again to load the updated files. From a terminal, `plasmashell --replace` restarts the shell; the panel may briefly disappear while it reloads.

## Enable real Acer EC fan RPM

If the expanded widget shows `Acer EC unavailable: Permission denied`, install the optional reader from the repository root:

```sh
sudo ./system/install-readonly-ec-reader.sh
```

The installer checks dependencies and EC access, verifies `write_support=N`, validates the 256-byte interface, installs a root-owned reader and a hardened systemd unit, configures `ec_sys` for loading at boot with `write_support=0`, and starts or restarts the service. It does not add a sudoers rule. The service reads the EC every two seconds and atomically publishes only the CPU and GPU RPM values. The service installer is in the repository checkout and is not included inside the `.plasmoid` archive.

After installation, the current widget should update on its next poll. If it does not, click **Refresh** or restart/re-add the widget.

### Verify service and readings

```sh
systemctl is-active acer-nitro-ec-reader.service
systemctl status acer-nitro-ec-reader.service
cat /sys/module/ec_sys/parameters/write_support
cat /run/acer-nitro-fan-monitor/rpm.json
journalctl -u acer-nitro-ec-reader.service -n 30 --no-pager
```

Expected service output resembles:

```json
{"fans":{"CPU fan (Acer EC)":2860,"GPU fan (Acer EC)":3751},"timestamp":1797886983.97,"error":null}
```

The RPM JSON contains no raw EC dump. Its runtime directory is recreated by systemd and the file is world-readable because it contains only the two fan RPM values needed by the unprivileged widget.

### Remove the optional service

From the checkout:

```sh
sudo ./system/remove-readonly-ec-reader.sh
```

This disables and removes the service, reader, and its `ec_sys` boot-load entry. It intentionally does not unload `ec_sys`, since another program may use the module; the module remains loaded until reboot. Remove the widget separately:

```sh
kpackagetool6 -t Plasma/Applet -r com.sexol123.acernitrofanmonitor
```

If the original widget is still installed, its different plugin ID is `com.liman.fanmonitor`.

## Select and read fans

Open the widget to see separate **CPU fan** and **GPU fan** cards. Use the **Fans** selector to show both fans, CPU only, or GPU only. Each selected fan has its own moving icon and independent graph. The icon rotates through three slow RPM ranges so CPU and GPU activity is easy to distinguish. Each graph history bucket keeps that fan's peak RPM during the minute.

The **Appearance** section is first in widget settings. New instances use the **Acer Nitro (Red)** theme, show a space between compact RPM values, and place the GPU icon to the right of its RPM. The compact separator can be changed or disabled with **Hide separator**. CPU and GPU icon placement is configurable independently. Use the four color pickers to choose independent icon and RPM text colors; select **Theme** to restore the current theme color for any one of them. Settings fields have compact width limits to keep the form manageable. Existing saved preferences are kept when upgrading.

## Troubleshooting

| Symptom | Meaning and next check |
| --- | --- |
| `Connected`, but one or both cards show `--- RPM` | A temperature source is working, but fan RPM is not. Check `systemctl is-active acer-nitro-ec-reader.service` and inspect the JSON file above. |
| `write_support` check fails | The installer deliberately refuses to continue unless the kernel reports `N`. Do not change it to `Y`; investigate the kernel/module configuration instead. |
| `EC interface is missing or unreadable by root` | Check that `ec_sys` is loaded and that `/sys/kernel/debug/ec/ec0/io` exists. The installer will not create or guess an EC map. |
| Service exits with `203/EXEC` or “No such file” | Rerun the current `sudo ./system/install-readonly-ec-reader.sh` from the checkout. It copies the helper and unit, reloads systemd, and restarts the service. |
| Service is active but JSON has an error | Read `journalctl -u acer-nitro-ec-reader.service -n 30 --no-pager`. The service does not hide EC read or byte-validation failures. |
| JSON is absent or stale | Confirm the service is active. The widget accepts service readings no older than 10 seconds. |
| `kpackagetool6` prints `KPackageStructure ... does not match` for other IDs | Those warnings refer to other installed packages. Check for the final `Successfully installed` or `Successfully upgraded` line for this widget. |

## Build and test

Build or refresh the `.plasmoid` archive using the standard library:

```sh
python3 tools/build_plasmoid.py
```

Run the test suite and validate metadata:

```sh
python3 -m unittest discover -s tests -p 'test_*.py' -v
python3 -m json.tool package/metadata.json >/dev/null
```

The tests cover EC byte order, malformed readings, service output freshness, permission failures, service-path consistency, selectable CPU/GPU cards, theme and separator defaults, color-picker wiring, compact settings widths, and graph/UI regressions. Installation and upgrade can be checked without changing the user’s Plasma setup by setting `XDG_DATA_HOME` to a temporary directory.

To inspect sensor-manager output as the desktop user:

```sh
python3 package/contents/code/sensor_manager.py
```

## Driver investigation

The [OrnelasD-Rogers `acer-nitro-ec` driver](https://github.com/OrnelasD-Rogers/acer-nitro-ec) lists AN515-44 and exposes read-only `fan1_input` and `fan2_input`, but it also exposes writable `pwm1`, `pwm2`, and fan-mode controls. This project does not install or rely on it. The optional service uses the verified EC offsets directly and exposes no fan controls.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
