# Changelog

## [2.2.0] - 2026-12-22

- Added a graph style selector independent from the widget theme.
- Added a smooth per-fan line style with translucent area fill, matching the second supplied graph reference.

## Unreleased

- Provider switching now validates the target before stopping a working provider, handles already-active and partial-install states, and documents the provider combination matrix.

## [2.1.2] - 2026-12-22

- Added explicit installer fallback to the read-only EC service when advanced driver setup fails.
- Added recovery checks for unsupported models, missing build tools/headers, LLVM/GCC build failures, Secure Boot rejection, and unavailable `ec_sys`/debugfs.
- Expanded the README troubleshooting guide with the action to take for each installer failure.

## [2.1.1] - 2026-12-22

- Documented that the advanced kernel driver source ships in the repository and is built/installed through DKMS by the provider installer.
- Added missing-driver-source checks with actionable install guidance.
- Added independent 5% mouse-wheel adjustments to CPU and GPU manual fan sliders.

## [2.1.0] - 2026-12-22

- Added an install-time choice between the read-only RPM reader and an advanced hwmon driver/control service.
- Added AN515-44-only temperatures and Factory, Smart Autofan, Turbo, and bounded manual CPU/GPU fan control based on the referenced acer-nitro-control modes.
- Kept privileged writes behind a root service with a restricted local socket, fixed mode names, and a 20–100% slider range.
- Added provider switching and driver removal scripts with kernel-header, DKMS, running-kernel, and hwmon validation.

### Settings and defaults
- Documented the current Appearance-first settings layout and defaults: Acer Nitro (Red), a space separator, and the GPU icon on the right of its RPM.
- Documented individual color pickers, theme-color reset, the explicit separator toggle, and preserved saved preferences on upgrade.
- Constrained settings control widths and fixed duplicate text in color picker buttons.
- Made the separator space work when older saved configurations contain an empty string; added the Hide separator setting.

## [2.0.0] - 2026-12-21 (compact separator and color controls)

- Made a visible space the compact separator default, including for previously blank configs; added an explicit Hide separator toggle.
- Fixed duplicate text in color picker buttons.

## [2.0.0] - 2026-12-21 (threshold visuals)

### Threshold-driven fan status
- Bound the three independent fan animation speeds to configured Warning and Critical RPM thresholds.
- Applied theme-aware warning and critical colors to fan icons, live RPM labels, and per-sample graph markers, while retaining individual fan colors below Warning.
- Added dashed Warning and Critical reference lines to each visible fan graph and refreshed compact/full views when thresholds change.

## [2.0.0] - 2026-12-21

### Acer Nitro sensors
- Renamed the plasmoid and assigned plugin ID `com.sexol123.acernitrofanmonitor`.
- Added modular Acer EC, Linux hwmon, and lm-sensors backends with JSON output.
- Added real RPM decoding using the verified AN515-44 low-byte/high-byte mapping.
- Removed simulated fan and temperature values from production operation.
- Kept the original themes, animations, settings, and graph while making missing sensor states explicit.
- Added EC decoding, invalid data, permission failure, and sensor-manager tests.
- Documented read-only behavior, driver review, installation, upgrade, and removal.

## [1.3.1] - 2026-09-20

### Sensors & Reliability
- Preserved duplicate sensor labels using their lm-sensors chip name.
- Cleared stale live readings after failed or invalid sensor updates.

## [1.3.0] - 2026-09-18

### UI and history
- Restored the compact RPM gradient and fixed graph history retention, clock updates, and range switching.
- Fixed temperature parsing, sensor labels, update interval units, and boolean settings.

## [2.0.0] - 2026-12-21 (follow-up)

### Fan display and Plasma reload fix
- Resolved the sensor manager path relative to the widget QML file.
- Added separate CPU and GPU RPM cards with a both/CPU/GPU selector.
- Increased the expanded widget layout height to fit both fan readings.

### Read-only EC access option
- Added an optional hardened systemd EC reader that publishes only the two verified RPM values when debugfs is root-only.
- Installer checks that `ec_sys` write support is disabled and validates the 256-byte interface; added a reversible removal script.
- Plasmoid consumes fresh RPM-only service output without running Plasma as root.

## [2.0.0] - 2026-12-21 (fan series follow-up)

- Stored CPU and GPU RPM independently in graph history and draw separate colored graph panels for selected fans.
- Updated graph readout, tooltip, animation, and compact panel RPM display to follow Both / CPU / GPU selection.
- Expanded the compact panel representation when both RPM values are selected.
- Added an Acer Nitro red theme while preserving the three original themes.
- Added a graphite and NVIDIA green theme as another independent appearance option.
- Mapped verified Acer Nitro EC hwmon fan channels to CPU/GPU and suppressed redundant debugfs permission errors when those RPM readings are available.
- Applied the selected theme accent to the refresh icon and increased themed graph grid contrast.
- Added graphite dark and silver light themes with matching controls, panel logo, and graph colors.
- Updated the optional fan animation to run smoothly at about 30 FPS with rotation proportional to measured RPM.
- Added separate CPU and GPU fan icons in the compact and expanded views; each selected fan animates from its own RPM.
- Added a configurable compact RPM separator and independent left/right placement for each fan icon.
- Moved the expanded CPU/GPU fan icons into their matching RPM cards, added separate icon/text color overrides, and slowed rotation into three RPM-based visual modes.
