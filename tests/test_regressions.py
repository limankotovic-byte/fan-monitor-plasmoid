import json
import re
import unittest
from pathlib import Path
import xml.etree.ElementTree as ET
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "package/contents/code"))
sys.path.insert(0, str(ROOT / "system"))
sys.path.insert(0, str(ROOT / "advanced"))
from sensor_backends import SensorUnavailable, decode_fan_rpm, read_acer_ec, read_hwmon
from sensor_manager import collect
from sensor_manager import read_published_ec
from acer_nitro_ec_publisher import decode as decode_published_ec
from acer_nitro_ec_publisher import check_write_protection, publish
from fan_control_service import apply_smart, set_mode, set_speed
MAIN = (ROOT / "package/contents/ui/main.qml").read_text(encoding="utf-8")
CONFIG = (ROOT / "package/contents/config/main.xml").read_text(encoding="utf-8")
META = json.loads((ROOT / "package/metadata.json").read_text(encoding="utf-8"))
SERVICE = (ROOT / "system/acer-nitro-ec-reader.service").read_text(encoding="utf-8")
SERVICE_INSTALLER = (ROOT / "system/install-readonly-ec-reader.sh").read_text(encoding="utf-8")
SERVICE_REMOVER = (ROOT / "system/remove-readonly-ec-reader.sh").read_text(encoding="utf-8")

FAN_RE = re.compile(r"^(.+?):\s*(\d+)\s*RPM\b", re.I)
TEMP_RE = re.compile(r"^(.+?):\s*\+?(-?\d+(?:\.\d+)?)\s*°C\b", re.I)


def parse_fixture(text):
    fan_readings, temp_readings = [], []
    current_chip = ""

    for raw in text.splitlines():
        line = raw.strip()
        if not line:
            current_chip = ""
            continue
        if ":" not in line:
            current_chip = line
            continue

        m = FAN_RE.match(line)
        if m:
            fan_readings.append((m.group(1).strip(), int(m.group(2)), current_chip))

        m = TEMP_RE.match(line)
        if m:
            temp_readings.append((m.group(1).strip(), float(m.group(2)), current_chip))

    def materialize(readings):
        counts = {}
        for label, _, _ in readings:
            counts[label] = counts.get(label, 0) + 1

        result = {}
        for label, value, chip in readings:
            key = f"{chip} / {label}" if counts[label] > 1 and chip else label
            base = key
            suffix = 2
            while key in result:
                key = f"{base} #{suffix}"
                suffix += 1
            result[key] = value
        return result

    return materialize(fan_readings), materialize(temp_readings)


class SensorParserRegressionTests(unittest.TestCase):
    def test_acer_hwmon_fan_channels_map_to_cpu_and_gpu(self):
        with tempfile.TemporaryDirectory() as directory:
            chip = Path(directory) / "hwmon0"
            chip.mkdir()
            (chip / "name").write_text("acer_nitro_ec\n", encoding="ascii")
            (chip / "fan1_input").write_text("2068\n", encoding="ascii")
            (chip / "fan2_input").write_text("2307\n", encoding="ascii")
            fans, _ = read_hwmon(directory)
        self.assertEqual(fans, {
            "CPU fan (Acer EC hwmon)": 2068,
            "GPU fan (Acer EC hwmon)": 2307,
        })

    def test_lm_sensors_threshold_suffix_is_accepted(self):
        sample = """coretemp-isa-0000
Adapter: ISA adapter
Package id 0:  +65.0°C  (high = +100.0°C, crit = +100.0°C)
Core 0:        +55.0°C  (high = +100.0°C, crit = +100.0°C)
cpu_fan:       2387 RPM
Fan 1:         1200 RPM
"""
        fans, temps = parse_fixture(sample)
        self.assertEqual(fans, {"cpu_fan": 2387, "Fan 1": 1200})
        self.assertEqual(temps, {"Package id 0": 65.0, "Core 0": 55.0})

    def test_negative_temperature_is_accepted(self):
        _, temps = parse_fixture("temp1: -3.5°C")
        self.assertEqual(temps["temp1"], -3.5)

    def test_duplicate_sensor_labels_from_different_chips_are_preserved(self):
        sample = """nct6798-isa-0290
Adapter: ISA adapter
fan1: 1200 RPM

asus-isa-000a
Adapter: ISA adapter
fan1: 2400 RPM
"""
        fans, _ = parse_fixture(sample)
        self.assertEqual(
            fans,
            {
                "nct6798-isa-0290 / fan1": 1200,
                "asus-isa-000a / fan1": 2400,
            },
        )

    def test_failed_sensor_update_clears_stale_live_state(self):
        self.assertIn('root.parseSensorResult(data.stdout || "")', MAIN)
        self.assertIn('lastError = errors || (hasData ? ""', MAIN)
        self.assertIn('lastError = message || "No sensor data received"', MAIN)
        self.assertIn("fanData = ({})", MAIN)
        self.assertIn("tempData = ({})", MAIN)
        self.assertIn("hasData = false", MAIN)

    def test_qml_contains_the_regression_fixed_patterns(self):
        self.assertIn(r'line.match(/^(.+?):\s*(\d+)\s*RPM\b/i)', MAIN)
        self.assertIn(r'line.match(/^(.+?):\s*\+?(-?\d+(?:\.\d+)?)\s*°C\b/i)', MAIN)


class CompactUiRegressionTests(unittest.TestCase):
    def test_acer_nitro_theme_is_additive(self):
        self.assertIn('"Acer Nitro (Red)"', (ROOT / "package/contents/ui/ConfigGeneral.qml").read_text())
        self.assertIn('themeIndex === 3 ? "#291416" : "#2a1b3d"', MAIN)
        self.assertIn('themeIndex === 3 ? "#ff343b" : "#00e8ff"', MAIN)

    def test_nvidia_theme_is_additive(self):
        config = (ROOT / "package/contents/ui/ConfigGeneral.qml").read_text()
        self.assertIn('"NVIDIA (Green)"', config)
        self.assertIn('themeIndex === 4 ? "#76b900"', MAIN)

    def test_dark_and_light_themes_have_distinct_contrast_palettes(self):
        config = (ROOT / "package/contents/ui/ConfigGeneral.qml").read_text()
        self.assertIn('"Dark (Graphite)"', config)
        self.assertIn('"Light (Silver)"', config)
        self.assertIn('themeIndex === 5 ? "#20252b"', MAIN)
        self.assertIn('themeIndex === 6 ? "#f3f6f9"', MAIN)

    def test_theme_change_repaints_compact_panel_canvases(self):
        self.assertIn("compactFanCanvas.requestPaint()", MAIN)
        self.assertIn("compactView.repaintFanIcons()", MAIN)

    def test_main_dropdowns_use_widget_theme_colors(self):
        self.assertGreaterEqual(MAIN.count("popup.background: Rectangle"), 2)
        self.assertGreaterEqual(MAIN.count("border.color: root.controlBorder"), 4)

    def test_graph_style_is_independent_and_smooth_area_variant_is_available(self):
        config = (ROOT / "package/contents/ui/ConfigGeneral.qml").read_text(encoding="utf-8")
        self.assertIn('name="graphStyle" type="int"', CONFIG)
        self.assertIn('<default>1</default>', CONFIG[CONFIG.index('name="graphStyle"'):])
        self.assertIn('cfg_graphStyle: graphStyleComboBox.currentIndex', config)
        self.assertIn('"Line with points", "Smooth line with area fill", "KDE Minimal (no grid)", "KDE System Monitor"', config)
        self.assertIn('if (graphStyle === 1 && segment.length > 1)', MAIN)
        self.assertIn('ctx.bezierCurveTo(', MAIN)
        self.assertIn('ctx.globalAlpha = 0.18', MAIN)
        self.assertIn('if (graphStyle === 0 || graphStyle === 1)', MAIN)
        self.assertIn('} else if (systemGraph)', MAIN)
        self.assertIn('(graphStyle === 3 ? Qt.rgba(colorBgEnd.r', MAIN)
        self.assertIn('ctx.strokeRect(0.5, 0.5', MAIN)
        self.assertIn('} else if (systemGraph && segment.length > 1)', MAIN)
        self.assertIn('ctx.createLinearGradient(0, 0, 0, height)', MAIN)
        self.assertIn('graphYAxisSteps: systemGraph ? 4 : kYAxisSteps', MAIN)
        self.assertIn('visible: !root.systemGraph', MAIN)
        self.assertIn('if (showGraphThresholds)', MAIN)
        self.assertIn('name="showGraphThresholds" type="bool"', CONFIG)
        self.assertIn('cfg_showGraphThresholds: graphThresholdsCheckBox.checked', config)
        self.assertIn('function onGraphStyleChanged()', MAIN)

    def test_refresh_icon_and_graph_grid_follow_selected_theme(self):
        self.assertIn('text: "↻"', MAIN)
        self.assertIn("color: root.colorAccentCyan", MAIN)
        self.assertIn("background: Rectangle", MAIN)
        self.assertIn("colorAccentPurple.b, 0.36)", MAIN)

    def test_sensor_status_is_aligned_under_connected_badge(self):
        badge_pos = MAIN.index('text: hasData ? "Connected" : "No Data"')
        status_row_pos = MAIN.rindex('RowLayout {', badge_pos, MAIN.index('"Reading from " + sensorSources'))
        controls_pos = MAIN.index("// CONTROLS", badge_pos)
        self.assertGreater(status_row_pos, badge_pos)
        self.assertLess(status_row_pos, controls_pos)
        status_row = MAIN[status_row_pos:controls_pos]
        self.assertIn('"Reading from " + sensorSources', status_row)
        self.assertIn("horizontalAlignment: Text.AlignLeft", status_row)

    def test_cpu_gpu_plot_labels_keep_original_left_alignment(self):
        graph_start = MAIN.index("// MAIN CHART AREA")
        graph_end = MAIN.index("// TIMERS", graph_start)
        self.assertNotIn("Layout.leftMargin: 12", MAIN[graph_start:graph_end])

    def test_cpu_gpu_plot_labels_have_vertical_gap_before_graph(self):
        self.assertIn("Layout.bottomMargin: 8", MAIN)

    def test_compact_logo_and_stripe_follow_theme_palette(self):
        compact_start = MAIN.index("compactRepresentation: Item")
        full_start = MAIN.index("// FULL REPRESENTATION", compact_start)
        compact = MAIN[compact_start:full_start]
        self.assertNotIn("compactMouseArea", compact)
        self.assertNotIn("anchors.bottom: parent.bottom", compact)
        self.assertIn("function onColorAccentCyanChanged()", MAIN)
        self.assertIn("function onColorAccentPurpleChanged()", MAIN)
        self.assertIn("function onColorAccentPinkChanged()", MAIN)

    def test_fan_icon_animation_tracks_measured_rpm(self):
        self.assertIn("readonly property int kAnimationFpsInterval: 33", MAIN)
        self.assertIn("property int warningThreshold:", MAIN)
        self.assertIn("property int criticalThreshold:", MAIN)
        self.assertIn("rpm < warningThreshold ? 0.35", MAIN)
        self.assertIn("rpm < criticalThreshold ? 0.65 : 1.0", MAIN)
        self.assertIn("? 0.35", MAIN)
        self.assertIn("? 0.65 : 1.0", MAIN)
        self.assertEqual(MAIN.count("getIconRotationStep(parent.currentRpm)"), 2)
        self.assertNotIn("kFanRevolutionsPerIconTurn", MAIN)

    def test_selected_fan_icons_animate_from_independent_rpm_values(self):
        self.assertIn("id: compactFanRepeater", MAIN)
        self.assertIn("id: cardFanCanvas", MAIN)
        self.assertEqual(MAIN.count("property real currentRpm: root.getFanRpmForRole(modelData)"), 2)
        self.assertEqual(MAIN.count("getIconRotationStep(parent.currentRpm)"), 2)

    def test_cpu_gpu_fan_and_text_colors_are_independently_configurable(self):
        for key in ("cpuFanIconColor", "gpuFanIconColor", "cpuFanTextColor", "gpuFanTextColor"):
            self.assertIn(f'name="{key}" type="string"', CONFIG)
        self.assertIn("root.getFanIconColor(modelData)", MAIN)
        self.assertIn("root.getFanTextColor(modelData)", MAIN)
        self.assertIn("function getFanIconColor(role)", MAIN)
        self.assertIn("function getFanTextColor(role)", MAIN)
        self.assertIn("function getFanThresholdColor(rpm)", MAIN)
        self.assertIn("if (rpm >= criticalThreshold) return colorCritical", MAIN)
        self.assertIn("if (rpm >= warningThreshold) return colorWarning", MAIN)
        self.assertIn('return role === "CPU" ? colorAccentCyan : colorAccentPink', MAIN)
        picker = (ROOT / "package/contents/ui/ColorPicker.qml").read_text(encoding="utf-8")
        self.assertIn("import QtQuick.Dialogs", picker)
        self.assertIn("ColorDialog", picker)
        self.assertIn('onClicked: root.selectedColor = ""', picker)

    def test_compact_fan_groups_obey_separator_and_per_fan_icon_side(self):
        compact = re.search(
            r"compactRepresentation: Item \{(.*?)// ==========================================\n    // FULL REPRESENTATION",
            MAIN,
            re.S,
        )
        self.assertIsNotNone(compact)
        block = compact.group(1)
        self.assertIn('text: root.fanSeparator', block)
        self.assertIn('root.isFanIconOnLeft(modelData) ? Qt.LeftToRight : Qt.RightToLeft', block)
        self.assertIn('root.getFanRpmForRole(modelData)', block)
        self.assertIn('property alias cfg_fanSeparator: fanSeparatorField.text', (ROOT / "package/contents/ui/ConfigGeneral.qml").read_text())
        self.assertIn('name="cpuFanIconSide" type="int"', CONFIG)
        self.assertIn('name="gpuFanIconSide" type="int"', CONFIG)


class GraphRegressionTests(unittest.TestCase):
    def test_history_is_independent_of_selected_viewport(self):
        self.assertIn("readonly property int kMaxHistoryHours: 8", MAIN)
        self.assertIn("readonly property int kMaxHistoryPoints: 30000", MAIN)
        self.assertIn("let cutoff = now - (kMaxHistoryHours * 3600 * 1000)", MAIN)

    def test_range_switch_does_not_clear_history(self):
        block = re.search(r"onCurrentIndexChanged:\s*\{(.*?)\n\s*\}", MAIN, re.S)
        self.assertIsNotNone(block)
        self.assertNotIn("fanHistory = []", block.group(1))
        self.assertNotIn("clearAndResetHistory", MAIN)

    def test_short_time_ranges_and_legacy_hour_settings_are_supported(self):
        self.assertIn('{ "value": 15, "text": "15 minutes" }', MAIN)
        self.assertIn('{ "value": 1, "text": "60 seconds" }', MAIN)
        self.assertIn('{ "value": 5, "text": "5 minutes" }', MAIN)
        self.assertIn('{ "value": 10, "text": "10 minutes" }', MAIN)
        self.assertIn('{ "value": 30, "text": "30 minutes" }', MAIN)
        self.assertIn('{ "value": 60, "text": "1 hour" }', MAIN)
        self.assertIn('plasmoid.configuration.timeRangeUnitVersion < 1', MAIN)
        self.assertIn('plasmoid.configuration.timeRangeUnitVersion = 1', MAIN)
        self.assertIn('let rangeMs = timeRange * 60 * 1000', MAIN)

    def test_chart_clock_is_reactive(self):
        self.assertIn("property real chartNow: Date.now()", MAIN)
        self.assertIn("let now = chartNow", MAIN)
        self.assertIn("let d = new Date(chartNow)", MAIN)
        self.assertIn("chartNow = Date.now()", MAIN)

    def test_canvas_clears_before_short_history_return(self):
        plot_pos = MAIN.index('id: plotCanvas')
        clear_pos = MAIN.index('ctx.clearRect(0, 0, width, height)', plot_pos)
        draw_pos = MAIN.index('for (let i = 0; i < fanHistory.length; i++)', plot_pos)
        self.assertLess(clear_pos, draw_pos)

    def test_graph_history_tracks_cpu_and_gpu_independently(self):
        self.assertIn('cpu: getFanRpmForRole("CPU")', MAIN)
        self.assertIn('gpu: getFanRpmForRole("GPU")', MAIN)
        self.assertIn('id: fanPlotRepeater', MAIN)
        self.assertIn('model: root.getSelectedFanRoles()', MAIN)
        self.assertIn('let seriesColor = root.getFanBaseIconColor(modelData)', MAIN)
        self.assertIn('root.getFanDisplayColorForRpm(modelData, point.rpm)', MAIN)
        self.assertIn('ctx.setLineDash([4, 3])', MAIN)
        self.assertIn('threshold === warningThreshold ? colorWarning : colorCritical', MAIN)
        self.assertIn('color: root.getFanTextColor(modelData)', MAIN)
        self.assertNotIn('text: "Fan Speed Graph"', MAIN)
        self.assertIn('return rpm < 0 ? "--- RPM" : rpm + " RPM"', MAIN)

    def test_graph_history_adds_one_point_for_each_sensor_response_only(self):
        history = MAIN[MAIN.index("function addFanSample(forceNewPoint)"):MAIN.index("function updateSensorData()")]
        self.assertIn("fanHistory.push(sample)", history)
        self.assertNotIn("kHistoryBucketMs", MAIN)
        chart_timer = MAIN[MAIN.index("/** Periodic chart refresh timer"):MAIN.index("// CORE LOGIC")]
        self.assertNotIn("addFanSample", chart_timer)

    def test_panel_and_graph_readouts_obey_fan_selection(self):
        self.assertIn('if (fanDisplayMode === 1) return ["CPU"]', MAIN)
        self.assertIn('if (fanDisplayMode === 2) return ["GPU"]', MAIN)
        self.assertIn('model: root.getSelectedFanRoles()', MAIN)
        self.assertIn('Math.max(fanDisplayMode === 0 ? 165 : 95, compactFanRow.implicitWidth + 8)', MAIN)


class PackageSanityTests(unittest.TestCase):
    def test_requested_visual_defaults(self):
        entries = {entry.attrib["name"]: entry.findtext("{*}default")
                   for entry in ET.parse(ROOT / "package/contents/config/main.xml").findall(".//{*}entry")}
        self.assertEqual(entries["themeIndex"], "3")
        self.assertEqual(entries["fanSeparator"], "\u00a0")
        self.assertEqual(entries["hideFanSeparator"], "false")
        self.assertEqual(entries["gpuFanIconSide"], "1")
        self.assertIn('plasmoid.configuration.themeIndex : 3', MAIN)
        self.assertIn('plasmoid.configuration.fanSeparator.length > 0', MAIN)
        self.assertIn(r'plasmoid.configuration.fanSeparator : "\u00a0"', MAIN)
        self.assertIn('property alias cfg_hideFanSeparator: hideFanSeparatorCheckBox.checked',
                      (ROOT / "package/contents/ui/ConfigGeneral.qml").read_text(encoding="utf-8"))
        self.assertIn('plasmoid.configuration.gpuFanIconSide : 1', MAIN)

    def test_appearance_section_is_first(self):
        config_ui = (ROOT / "package/contents/ui/ConfigGeneral.qml").read_text(encoding="utf-8")
        self.assertLess(config_ui.index('label: "Appearance"'), config_ui.index('label: "General Settings"'))

    def test_settings_fields_have_compact_width_limits(self):
        config_ui = (ROOT / "package/contents/ui/ConfigGeneral.qml").read_text(encoding="utf-8")
        self.assertIn("Layout.maximumWidth: 250", config_ui)
        self.assertIn("Layout.maximumWidth: 145", config_ui)
        self.assertIn("Layout.maximumWidth: 130", config_ui)
        self.assertIn("Layout.maximumWidth: 230", config_ui)

    def test_metadata_version(self):
        self.assertEqual(META["KPlugin"]["Version"], "2.5.0")
        self.assertEqual(META["KPlugin"]["Id"], "com.sexol123.acernitrofanmonitor")

    def test_config_xml_is_well_formed(self):
        ET.fromstring(CONFIG)

    def test_removed_notifications_setting_stays_removed(self):
        self.assertNotIn("enableNotifications", CONFIG)
        self.assertNotIn("enableNotifications", MAIN)


class AcerEcBackendTests(unittest.TestCase):
    def test_advanced_hwmon_driver_is_anchored_to_an515_44_register_map(self):
        driver = (ROOT / "advanced/driver/acer-nitro-ec-control.c").read_text(encoding="utf-8")
        self.assertIn('low_reg = channel == 0 ? 0x13 : 0x15', driver)
        self.assertIn('high_reg = channel == 0 ? 0x14 : 0x16', driver)
        self.assertIn('cpu_mode_reg = 0x22', driver)
        self.assertIn('cpu_speed_reg = 0x37', driver)
        self.assertIn('gpu_mode_reg = 0x21', driver)
        self.assertIn('gpu_speed_reg = 0x3a', driver)
        self.assertIn('strstr(model, "AN515-44")', driver)
        self.assertIn('HWMON_CHANNEL_INFO(fan, HWMON_F_INPUT, HWMON_F_INPUT)', driver)
        self.assertIn('HWMON_CHANNEL_INFO(pwm', driver)
        self.assertIn('return ec_write(reg, raw)', driver)

    def test_provider_installer_has_explicit_service_and_driver_choices(self):
        installer = (ROOT / "install.sh").read_text(encoding="utf-8")
        self.assertIn("--service", installer)
        self.assertIn("--advanced-driver", installer)
        self.assertIn("attempting the read-only EC service as a fallback", installer)
        self.assertIn("Both providers failed", installer)
        self.assertIn("Advanced driver is already loaded. Refreshing the control service files", installer)
        self.assertIn("Advanced driver is loaded but its control service is not active", installer)

    def test_provider_switch_validates_before_stopping_the_current_provider(self):
        installer = (ROOT / "install.sh").read_text(encoding="utf-8")
        service_install = installer.index('"$script_dir/system/install-readonly-ec-reader.sh"')
        advanced_remove = installer.index('"$script_dir/advanced/remove-hwmon-control-driver.sh"', service_install)
        self.assertLess(service_install, advanced_remove)

        advanced = (ROOT / "advanced/install-hwmon-control-driver.sh").read_text(encoding="utf-8")
        dkms_install = advanced.index('dkms install -m "$package"')
        stop_reader = advanced.index('"$script_dir/../system/remove-readonly-ec-reader.sh"')
        module_load = advanced.index('modprobe acer-nitro-ec-control')
        self.assertLess(dkms_install, stop_reader)
        self.assertLess(stop_reader, module_load)

    def test_installers_report_recovery_steps_for_common_failures(self):
        advanced = (ROOT / "advanced/install-hwmon-control-driver.sh").read_text(encoding="utf-8")
        readonly = (ROOT / "system/install-readonly-ec-reader.sh").read_text(encoding="utf-8")
        self.assertIn("Unsupported laptop model", advanced)
        self.assertIn("matching kernel headers", advanced)
        self.assertIn("retrying once with GCC", advanced)
        self.assertIn("Secure Boot is enabled", advanced)
        self.assertIn("attempting the safe read-only load (write_support=0)", readonly)
        self.assertIn("mount -t debugfs", readonly)

    def test_advanced_installer_uses_driver_source_bundled_in_project(self):
        installer = (ROOT / "advanced/install-hwmon-control-driver.sh").read_text()
        self.assertIn('driver_dir=$script_dir/driver', installer)
        self.assertIn('install -o root -g root -m 0644 "$driver_dir/acer-nitro-ec-control.c"', installer)
        self.assertIn("complete project checkout or source archive", installer)

    def test_manual_fan_sliders_support_independent_wheel_adjustment(self):
        self.assertIn('adjustManualFanSpeed("cpu", event.angleDelta.y > 0 ? 1 : -1)', MAIN)
        self.assertIn('adjustManualFanSpeed("gpu", event.angleDelta.y > 0 ? 1 : -1)', MAIN)
        self.assertIn('current + direction * 5', MAIN)
        self.assertIn('fanControlMode !== "manual"', MAIN)
        driver_installer = (ROOT / "advanced/install-hwmon-control-driver.sh").read_text(encoding="utf-8")
        self.assertIn('/lib/modules/$kernel/build', driver_installer)
        self.assertIn('dkms build', driver_installer)
        self.assertIn('pwm1', driver_installer)

    def test_advanced_modes_and_speed_range_use_fake_hwmon(self):
        with tempfile.TemporaryDirectory() as directory:
            hwmon = Path(directory)
            for name, value in {
                "pwm1_enable": "2", "pwm2_enable": "2", "pwm1": "51", "pwm2": "51",
                "temp1_input": "75000", "temp2_input": "82000", "temp3_input": "75000",
            }.items():
                (hwmon / name).write_text(value, encoding="ascii")
            set_mode(hwmon, "manual")
            self.assertEqual((hwmon / "pwm1_enable").read_text(), "1")
            self.assertEqual((hwmon / "pwm2_enable").read_text(), "1")
            set_speed(hwmon, "cpu", 65)
            self.assertEqual(int((hwmon / "pwm1").read_text()), round(65 * 255 / 100))
            apply_smart(hwmon)
            self.assertEqual((hwmon / "pwm1_enable").read_text(), "1")
            self.assertEqual((hwmon / "pwm2_enable").read_text(), "0")
            self.assertGreaterEqual(int((hwmon / "pwm1").read_text()), round(20 * 255 / 100))
            with self.assertRaises(ValueError):
                set_speed(hwmon, "cpu", 19)
            with self.assertRaises(ValueError):
                set_speed(hwmon, "gpu", 60)

    def test_smart_mode_returns_to_factory_when_temperature_is_invalid(self):
        with tempfile.TemporaryDirectory() as directory:
            hwmon = Path(directory)
            for name, value in {
                "pwm1_enable": "1", "pwm2_enable": "1",
                "temp1_input": "255000", "temp2_input": "invalid",
            }.items():
                (hwmon / name).write_text(value, encoding="ascii")
            apply_smart(hwmon)
            self.assertEqual((hwmon / "pwm1_enable").read_text(), "2")
            self.assertEqual((hwmon / "pwm2_enable").read_text(), "2")

    def test_plasmoid_exposes_only_the_requested_advanced_controls(self):
        self.assertIn('text: "Manual Fan Speed Control"', MAIN)
        for label in ('"Factory (Quiet)"', '"Smart Autofan"', '"TURBO (100%)"'):
            self.assertIn(label, MAIN)
        self.assertIn('from: 20', MAIN)
        self.assertIn('to: 100', MAIN)
        self.assertIn('getTemperatureColor(', MAIN)
        self.assertIn('root.getFanBaseIconColor("CPU")', MAIN)
        self.assertIn('root.getFanBaseIconColor("GPU")', MAIN)
        self.assertIn('Qt.resolvedUrl("../code/sensor_manager.py")', MAIN)

    def test_verified_low_then_high_byte_order(self):
        data = bytearray(256)
        data[0x13], data[0x14] = 0x2C, 0x0B
        data[0x15], data[0x16] = 0xA7, 0x0E
        self.assertEqual(decode_fan_rpm(data, 0x13, 0x14), 2860)
        self.assertEqual(decode_fan_rpm(data, 0x15, 0x16), 3751)

    def test_short_or_invalid_ec_data_is_rejected(self):
        with self.assertRaises(ValueError):
            decode_fan_rpm(b"too short", 0x13, 0x14)
        data = bytearray(256)
        data[0x13] = data[0x14] = 0xFF
        with self.assertRaises(ValueError):
            decode_fan_rpm(data, 0x13, 0x14)

    def test_ec_permission_failure_is_reported(self):
        with self.assertRaises(SensorUnavailable):
            read_acer_ec("/path/that/does/not/exist")

    def test_sensor_manager_keeps_available_temperatures_without_ec(self):
        result = collect(
            ec_service_reader=lambda: ({}, ""),
            ec_reader=lambda: (_ for _ in ()).throw(SensorUnavailable("denied")),
            hwmon_reader=lambda: ({}, {"k10temp / temp1": 56.0}),
            sensors_reader=lambda: ({}, {}),
        )
        self.assertEqual(result["fans"], {})
        self.assertEqual(result["temperatures"], {"k10temp / temp1": 56.0})
        self.assertIn("denied", result["errors"][0])

    def test_verified_acer_hwmon_fans_suppress_debugfs_permission_error(self):
        result = collect(
            ec_service_reader=lambda: ({}, ""),
            ec_reader=lambda: (_ for _ in ()).throw(
                SensorUnavailable("Acer EC unavailable: Permission denied")),
            hwmon_reader=lambda: ({
                "CPU fan (Acer EC hwmon)": 2068,
                "GPU fan (Acer EC hwmon)": 2307,
            }, {}),
            sensors_reader=lambda: ({}, {}),
        )
        self.assertEqual(result["fans"]["CPU fan (Acer EC hwmon)"], 2068)
        self.assertEqual(result["fans"]["GPU fan (Acer EC hwmon)"], 2307)
        self.assertEqual(result["errors"], [])

    def test_no_simulated_rpm_is_used(self):
        self.assertNotIn("useSimulatedData", MAIN)
        self.assertNotIn("simulationCounter", MAIN)

    def test_sensor_helper_path_is_resolved_relative_to_the_widget(self):
        self.assertIn('Qt.resolvedUrl("../code/sensor_manager.py")', MAIN)
        self.assertNotIn("plasmoid.file(", MAIN)

    def test_read_only_publisher_decodes_verified_ec_bytes(self):
        data = bytearray(256)
        data[0x13], data[0x14] = 0x2C, 0x0B
        data[0x15], data[0x16] = 0xA7, 0x0E
        self.assertEqual(decode_published_ec(data), {
            "CPU fan (Acer EC)": 2860,
            "GPU fan (Acer EC)": 3751,
        })

    def test_publisher_requires_ec_write_support_to_be_disabled(self):
        with tempfile.TemporaryDirectory() as directory:
            parameter = Path(directory) / "write_support"
            parameter.write_text("N\n", encoding="ascii")
            check_write_protection(str(parameter))
            parameter.write_text("Y\n", encoding="ascii")
            with self.assertRaises(RuntimeError):
                check_write_protection(str(parameter))

    def test_published_rpm_must_be_fresh_and_valid(self):
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "rpm.json"
            publish({"CPU fan (Acer EC)": 2870, "GPU fan (Acer EC)": 3210}, output=str(output))
            fans, error = read_published_ec(str(output), now=__import__("time").time())
            self.assertEqual(fans["CPU fan (Acer EC)"], 2870)
            self.assertEqual(error, "")
            fans, error = read_published_ec(str(output), now=__import__("time").time() + 20)
            self.assertEqual(fans, {})
            self.assertIn("stale", error)

    def test_sensor_manager_prefers_published_ec_fans(self):
        result = collect(
            ec_service_reader=lambda: ({"CPU fan (Acer EC)": 2860, "GPU fan (Acer EC)": 3751}, ""),
            ec_reader=lambda: (_ for _ in ()).throw(AssertionError("direct EC should not run")),
            hwmon_reader=lambda: ({}, {}),
            sensors_reader=lambda: ({}, {}),
        )
        self.assertEqual(result["fans"]["CPU fan (Acer EC)"], 2860)
        self.assertIn("Acer EC (read-only service)", result["sources"])

    def test_service_exec_path_matches_installer_destination(self):
        self.assertIn("/usr/libexec/acer-nitro-fan-monitor/ec-publisher.py", SERVICE)
        self.assertIn("/usr/libexec/acer-nitro-fan-monitor/ec-publisher.py", SERVICE_INSTALLER)
        self.assertIn("systemctl restart acer-nitro-ec-reader.service", SERVICE_INSTALLER)

    def test_service_boot_config_keeps_ec_writes_disabled(self):
        self.assertEqual((ROOT / "system/acer-nitro-ec-reader.modprobe").read_text().strip(),
                         "options ec_sys write_support=0")
        self.assertIn("acer-nitro-ec-reader.modules", SERVICE_INSTALLER)
        self.assertIn("acer-nitro-ec-reader.modprobe", SERVICE_INSTALLER)
        self.assertIn("acer-nitro-ec-reader.conf", SERVICE_REMOVER)

    def test_cpu_and_gpu_fans_have_separate_selectable_readouts(self):
        self.assertIn('model: fanDisplayMode === 0 ? ["CPU", "GPU"]', MAIN)
        self.assertIn('model: ["Both fans", "CPU fan", "GPU fan"]', MAIN)
        self.assertIn('getFanRpmForRole(modelData)', MAIN)
        self.assertIn('name="fanDisplayMode"', CONFIG)


class Round2Tests(unittest.TestCase):
    def test_plasma_system_theme_and_graph(self):
        self.assertIn("themeIndex === 7 ? Kirigami.Theme.backgroundColor", MAIN)
        self.assertIn("graphStyle === 4", MAIN)
        cfg = (ROOT / "package/contents/ui/ConfigGeneral.qml").read_text()
        self.assertIn("Plasma System (follows KDE theme)", cfg)
        self.assertIn("Plasma System (flat, theme colors)", cfg)

    def test_new_display_options_declared_everywhere(self):
        xml = (ROOT / "package/contents/config/main.xml").read_text()
        cfg = (ROOT / "package/contents/ui/ConfigGeneral.qml").read_text()
        for name in ("showCompactRpm", "showGraphFanNames", "showGraphRpm", "showFanCards"):
            self.assertIn(f'name="{name}"', xml)
            self.assertIn(f"cfg_{name}", cfg)
            self.assertIn(name, MAIN)

    def test_installer_keeps_shared_runtime_dir(self):
        script = (ROOT / "system/remove-readonly-ec-reader.sh").read_text()
        self.assertNotIn("rm -rf /run/acer-nitro-fan-monitor", script)

    def test_restart_script_present(self):
        self.assertTrue((ROOT / "restart-plasma.sh").is_file())
        self.assertIn("restart-plasma.sh", (ROOT / "install.sh").read_text())

    def test_openrc_and_runit_services_present_and_wired(self):
        for rel in (
            "tools/init-helpers.sh",
            "system/openrc/acer-nitro-ec-reader",
            "system/runit/acer-nitro-ec-reader/run",
            "advanced/openrc/acer-nitro-fan-control",
            "advanced/runit/acer-nitro-fan-control/run",
        ):
            self.assertTrue((ROOT / rel).is_file(), f"Missing {rel}")
        self.assertIn("openrc)", SERVICE_INSTALLER)
        self.assertIn("runit)", SERVICE_INSTALLER)
        control_installer = (ROOT / "advanced/install-control-service.sh").read_text(encoding="utf-8")
        self.assertIn("openrc)", control_installer)
        self.assertIn("runit)", control_installer)
        publisher = (ROOT / "system/acer_nitro_ec_publisher.py").read_text(encoding="utf-8")
        self.assertIn("os.makedirs(directory", publisher)
        control_service = (ROOT / "advanced/fan_control_service.py").read_text(encoding="utf-8")
        self.assertIn("_apply_control_permissions", control_service)


if __name__ == "__main__":
    unittest.main(verbosity=2)
