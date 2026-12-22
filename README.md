# Acer Nitro Fan Monitor Plasmoid

A KDE Plasma 6 widget for monitoring CPU/GPU temperatures and fan RPM on Acer Nitro laptops. It keeps the original animation and three themes, with Acer Nitro red, NVIDIA green, graphite dark, and silver light palettes, configurable fan colors, independent graph series, and 2/5/8 hour history. The optional advanced AN515-44 provider adds Factory, Smart Autofan, Turbo, and independent bounded manual CPU/GPU speeds. Sensor values are measured, never simulated.

The main target is Acer Nitro AN515-44. Other Acer models are not assumed to share its verified EC map.

## Fan thresholds, colors, and animation

The Warning and Critical RPM values in the widget settings also control the visual fan status. Below Warning, each fan uses its configured individual icon and text colors (or the theme's CPU/GPU colors). At Warning, its icon, RPM text, and graph points switch to the theme's warning color; at Critical they switch to the critical color. The graph draws dashed horizontal guides at both threshold values. The same thresholds set three deliberately slow animation speeds: normal below Warning, warning from Warning up to Critical, and critical at or above Critical. Each fan is evaluated independently, so changing one fan's RPM does not affect the other's color or rotation speed.

## Sensor sources and safety

The sensor manager combines these read-only reading sources:

1. **Acer EC RPM** — CPU fan low/high bytes at `0x13`/`0x14`, GPU fan low/high bytes at `0x15`/`0x16`. RPM is `(high << 8) | low`. These offsets are the verified AN515-44 mapping used by this project.
2. **Linux hwmon** — reads existing `fan*_input` and `temp*_input` files. It never reads or writes `pwm*` controls.
3. **lm-sensors** — provides available temperatures and any standard fan RPM sensors.

When hwmon reports the verified `acer_nitro_ec` chip, `fan1_input` is identified as the CPU fan and `fan2_input` as the GPU fan using that driver's AN515-44 source mapping. If these hwmon RPM readings are available, a denial from the separate debugfs interface is treated as an unused fallback, not shown as a sensor error.

A fan card shows `--- RPM` when its fan source is unavailable. The status badge can still say `Connected` when temperatures are available; this means at least one sensor source returned data, not that both fan RPM sensors are connected.

The plasmoid itself runs as the desktop user. The standard provider is a small root service that publishes just the two verified RPM values. It opens the EC file read-only, writes no EC registers, and publishes only RPM JSON in `/run`. It checks that `ec_sys` has `write_support=N` before running. It creates no sudoers rule and does not run Plasma as root. The service provider is optional; the widget remains usable for temperatures without it.

Never enable `write_support` or run Plasma as root. The advanced provider offers explicit fan modes and bounded manual speed controls through a separate system service described below.

## Requirements

| Feature | Requirements |
| --- | --- |
| Widget | KDE Plasma 6, `kpackagetool6`, Python 3 |
| Temperature fallback | `lm-sensors` and the `sensors` command (optional if hwmon already provides temperatures) |
| EC reader service | systemd, `/usr/bin/python3`, loaded `ec_sys` module, debugfs EC node at `/sys/kernel/debug/ec/ec0/io` |
| Advanced controls | systemd, DKMS, matching headers at `/lib/modules/$(uname -r)/build`, LLVM/Clang for LLVM-built kernels; Secure Boot may require local module signing |
| Package build | Python 3 standard library only; no `zip` command required |

The service installer verifies that the EC node can be read by root and returns exactly 256 bytes. It refuses to install unless `/sys/module/ec_sys/parameters/write_support` contains `N`.

Graph rendering is independently selectable under **Appearance → Graph Style**. **Line with points** keeps the original graph. **Smooth line with area fill** adds a smooth curve and translucent fill like the supplied second reference. Both styles retain the selected widget theme, per-fan colors, thresholds, axes, time range and history.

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
kpackagetool6 -t Plasma/Applet -i acer-nitro-fan-monitor-2.2.0.plasmoid
```

The provider-selection installer can install/upgrade the widget and set up one sensor provider in one step. Run it as your desktop user, without `sudo`:

```sh
./install.sh
```

Choose the read-only EC reader service or the advanced hwmon driver and control service. The script uses `sudo` only for installing/removing system components. You can also choose non-interactively:

```sh
./install.sh --service
./install.sh --advanced-driver
```

Provider switching checks the live state first. It keeps an existing provider running while the selected backend is validated; for advanced mode, the read-only reader is stopped only after DKMS builds and installs successfully. If the requested backend is already active, the script reuses it and cleans up the other provider. If a switch cannot complete, it reports whether one or both providers may still be active.

Add **Acer Nitro Fan Monitor Plasmoid** from Plasma’s widget browser. When replacing an existing version, upgrade it with:

```sh
kpackagetool6 -t Plasma/Applet -u acer-nitro-fan-monitor-2.2.0.plasmoid
```

Plasma can keep an already loaded QML instance after an upgrade. Restart the shell or remove and add the widget again to load the updated files. From a terminal, `plasmashell --replace` restarts the shell; the panel may briefly disappear while it reloads.

## Provider 1: read-only EC reader service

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
| `ec_sys` is not loaded | The read-only installer tries `modprobe ec_sys write_support=0`. If it fails, check whether your kernel provides `ec_sys`; never change `write_support` to `Y`. |
| EC path is missing although `ec_sys` loaded | Check `mount | grep ' on /sys/kernel/debug '`. If debugfs is not mounted, run `sudo mount -t debugfs debugfs /sys/kernel/debug`, then verify `/sys/kernel/debug/ec/ec0/io`. |
| Service exits with `203/EXEC` or “No such file” | Rerun the current `sudo ./system/install-readonly-ec-reader.sh` from the checkout. It copies the helper and unit, reloads systemd, and restarts the service. |
| Service is active but JSON has an error | Read `journalctl -u acer-nitro-ec-reader.service -n 30 --no-pager`. The service does not hide EC read or byte-validation failures. |
| JSON is absent or stale | Confirm the service is active. The widget accepts service readings no older than 10 seconds. |
| `kpackagetool6` prints `KPackageStructure ... does not match` for other IDs | Those warnings refer to other installed packages. Check for the final `Successfully installed` or `Successfully upgraded` line for this widget. |

### Provider installer fallbacks

`./install.sh --advanced-driver` builds and installs the AN515-44 DKMS module while the current reader can keep running. Once the build succeeds, it switches services and loads the module. If advanced setup fails, the script cleans partial advanced files and tries to start the read-only EC service. If that fallback works, RPM monitoring stays available, while temperature/mode/manual controls remain unavailable. If both providers fail, the plasmoid package is left unchanged and the output names both sets of checks. Choose `./install.sh --service` to request only the read-only provider.

Provider state combinations are handled as follows:

| State before install | `--service` | `--advanced-driver` |
| --- | --- | --- |
| Neither provider active | Validate and start the read-only service. | Validate/build/start advanced; if it fails, try the read-only fallback. |
| Read-only service active | Revalidate/restart it; no gap in RPM readings. | Keep it running through DKMS build, then stop it only when the advanced module is ready. On failure, restart/retain read-only mode. |
| Advanced driver and control service active | Start/verify the reader, then remove advanced. If removal fails, report that both may be active. | Keep advanced active and remove any leftover read-only service. |
| Advanced module loaded but control service inactive | Start/verify read-only first, then attempt advanced removal; report both if module removal is blocked. | Stop without removing anything and ask for service diagnosis or explicit driver removal. |
| Requested provider prerequisites fail | Keep the current provider and do not update the widget package. | Keep/restore read-only mode where possible; otherwise explain that both providers failed. |

For advanced-driver failures:

- **Missing driver source:** run from the complete project checkout or source archive; the `.plasmoid` does not contain kernel driver files.
- **Missing DKMS or matching headers:** install DKMS and headers for the exact `uname -r`, then rerun the installer. It checks `/lib/modules/$(uname -r)/build` before copying/building the module.
- **Unsupported or unreadable DMI model:** the driver refuses to load unless `/sys/class/dmi/id/product_name` identifies `AN515-44`. Do not bypass this guard or try the module on another model.
- **Compiler/build failure:** inspect `/var/lib/dkms/acer-nitro-ec-control/1.0.0/build/make.log`. The installer uses LLVM for LLVM-built kernels and retries with GCC once when LLVM compilation fails and GCC is installed.
- **Module load failure:** inspect `sudo dmesg | tail -n 80`. If `mokutil --sb-state` says Secure Boot is enabled, sign/enroll the local module through the distribution's module-signing process or use the read-only provider.
- **Module already loaded:** close readers and run `sudo ./advanced/remove-hwmon-control-driver.sh`, then retry. The installer will not replace a live EC module.
- **Control service fails:** inspect `sudo systemctl status acer-nitro-fan-control.service` and `sudo journalctl -u acer-nitro-fan-control.service -n 60 --no-pager`. The provider-selection script falls back to the read-only reader where possible.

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

The tests cover EC byte order, malformed readings, service output freshness, permission failures, service-path consistency, advanced mode and speed validation, Smart Autofan fallback on invalid temperature data, selectable CPU/GPU cards, theme and separator defaults, color-picker wiring, compact settings widths, and graph/UI regressions. Installation and upgrade can be checked without changing the user’s Plasma setup by setting `XDG_DATA_HOME` to a temporary directory.

To inspect sensor-manager output as the desktop user:

```sh
python3 package/contents/code/sensor_manager.py
```

## Provider 2: advanced fan control and temperature

The [Totsamuychel `acer-nitro-control`](https://github.com/Totsamuychel/acer-nitro-control) project documents Factory/Auto (`pwm*_enable=2`), Turbo (`0`), Manual (`1`) and 20–100% sliders. Its [driver source](https://github.com/Totsamuychel/acer-nitro-control/blob/main/driver/acer-nitro-ec.c) has an AN515-44 map for the RPM, mode, speed, and temperature registers. This branch implements only the requested temperature/mode/manual-fan UI and does not include that project's RAM, process, GPU-load, launcher, or desktop application features.

The kernel driver source is shipped in this repository at `advanced/driver/acer-nitro-ec-control.c`. The installer copies it into `/usr/src/acer-nitro-ec-control-1.0.0/`, then DKMS compiles and installs the module for the running kernel. It does not fetch or install a third-party driver at runtime. Run the installer from a complete Git checkout or source archive; the `.plasmoid` alone does not include system driver sources. The shipped module is an AN515-44-only adaptation of the upstream hwmon interface. Its PWM and mode files are root-writable, but the widget never writes sysfs directly. A separate root-owned service accepts only fixed mode names (`factory`, `smart`, `turbo`, `manual`) and CPU/GPU speed percentages from 20–100. The client can write no register addresses or arbitrary values. The EC mapping used for these additional controls is from the cited upstream driver source; fan RPM offsets remain the already verified `0x13`–`0x16` mapping.

**Factory (Quiet)** returns both fans to the firmware auto curve. **TURBO** selects the driver's full-speed mode. **Manual** enables independent CPU/GPU sliders, clamped to 20–100%; scrolling over either slider changes that fan by 5 percentage points. **Smart Autofan** follows the source project's 72°C warning and 82°C turbo thresholds: under 72°C it returns that fan to firmware auto, between 72°C and 82°C it uses a linear manual speed from 20% to 100%, and at/above 82°C it selects Turbo. If a temperature read fails, that fan returns to firmware auto. Smart mode is managed by the root service and stops when Factory/Turbo/Manual is selected.

The temperature panel shows CPU, GPU and EC system channels where available. In the cited AN515-44 map the system channel and CPU channel both use `0xB0`; the system reading can therefore duplicate the CPU reading and is labelled **Motherboard (EC)** only to match the supplied UI reference. Temperature colors and mode accents follow the selected widget theme.

Choose it with `./install.sh --advanced-driver`, or install/remove it directly:

```sh
sudo ./advanced/install-hwmon-control-driver.sh
sudo ./advanced/remove-hwmon-control-driver.sh
```

The installer uses DKMS and builds for the currently running kernel. It needs matching kernel headers and the compiler toolchain used by that kernel. This PikaOS kernel (`7.3.9-pikaos`) is LLVM-built, so the included Makefile defaults to LLVM/Clang. DKMS attempts to rebuild the module for later kernel updates. Secure Boot can reject an unsigned module; if that happens, use your distribution's local module-signing setup or choose the reader-service provider. The installer adds the desktop user to the dedicated `acer-nitro-control` group. Log out and back in after first install so Plasma can access the restricted control socket. The source adaptation is attributed and pinned to upstream commit `df8a1397c90c595a8bb8096693a98fdd617aac4b`.

Verify the advanced provider and its interface:

```sh
grep -l '^acer_nitro_ec$' /sys/class/hwmon/hwmon*/name
for name in /sys/class/hwmon/hwmon*/name; do
    [ "$(cat "$name")" = acer_nitro_ec ] || continue
    hwmon=${name%/name}
    cat "$hwmon/fan1_input" "$hwmon/fan2_input"
    find "$hwmon" -maxdepth 1 -name 'pwm*' -print
done
```

The final command should list `pwm1`, `pwm2`, and their `_enable` files. They are used only by the validating root control service. Remove the advanced provider with the command above to unload the module and remove the control service. The module is automatically loaded on boot through `modules-load.d`; DKMS is responsible for rebuilding it after supported kernel updates.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
