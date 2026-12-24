import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: page

    property int cfg_updateInterval: 2000
    property alias cfg_showTemperature: showTemperatureCheckBox.checked
    property alias cfg_showFanSpeed: showFanSpeedCheckBox.checked
    property alias cfg_showFanCards: showFanCardsCheckBox.checked
    property alias cfg_showFanNames: showFanNamesCheckBox.checked
    property alias cfg_showCompactRpm: showCompactRpmCheckBox.checked
    property alias cfg_showGraphFanNames: showGraphFanNamesCheckBox.checked
    property alias cfg_showGraphRpm: showGraphRpmCheckBox.checked
    property alias cfg_fanDisplayMode: fanDisplayCombo.currentIndex
    property alias cfg_fanSeparator: fanSeparatorField.text
    property alias cfg_hideFanSeparator: hideFanSeparatorCheckBox.checked
    property alias cfg_cpuFanIconSide: cpuFanIconSideCombo.currentIndex
    property alias cfg_gpuFanIconSide: gpuFanIconSideCombo.currentIndex
    property alias cfg_cpuFanIconColor: cpuFanIconColorPicker.selectedColor
    property alias cfg_gpuFanIconColor: gpuFanIconColorPicker.selectedColor
    property alias cfg_cpuFanTextColor: cpuFanTextColorPicker.selectedColor
    property alias cfg_gpuFanTextColor: gpuFanTextColorPicker.selectedColor
    property alias cfg_fanSpeedUnit: fanSpeedUnitField.text
    property alias cfg_warningThreshold: warningThresholdSpinBox.value
    property alias cfg_criticalThreshold: criticalThresholdSpinBox.value
    property alias cfg_themeIndex: themeComboBox.currentIndex
    property alias cfg_cornerRoundness: cornerRoundnessSlider.value
    property alias cfg_buttonStyle: buttonStyleComboBox.currentIndex
    property alias cfg_graphStyle: graphStyleComboBox.currentIndex
    property alias cfg_showGraphs: showGraphsCheckBox.checked
    property alias cfg_showGraphThresholds: graphThresholdsCheckBox.checked
    property alias cfg_enableAnimation: enableAnimationCheckBox.checked
    property alias cfg_temperatureWarning: temperatureWarningSpinBox.value
    property alias cfg_temperatureCritical: temperatureCriticalSpinBox.value

    Kirigami.FormLayout {
        anchors.fill: parent

        // Appearance
        Kirigami.Separator {
            Kirigami.FormData.label: "Appearance"
            Kirigami.FormData.isSection: true
        }

        QQC2.ComboBox {
            id: themeComboBox
            Layout.preferredWidth: 250
            Layout.maximumWidth: 250
            Kirigami.FormData.label: "Widget Theme:"
            model: ["Utterly Sweet (Solid)", "Clean Window (Transparent)", "Utterly Sweet (Translucent)", "Acer Nitro (Red)", "NVIDIA (Green)", "Dark (Graphite)", "Light (Silver)", "Plasma System (follows KDE theme)"]
        }

        QQC2.CheckBox {
            id: showGraphFanNamesCheckBox
            Kirigami.FormData.label: "Graph Labels:"
            text: "Show fan names in graphs"
            checked: true
        }

        QQC2.CheckBox {
            id: showGraphRpmCheckBox
            text: "Show RPM in graphs"
            checked: true
        }

        QQC2.CheckBox {
            id: showCompactRpmCheckBox
            Kirigami.FormData.label: "Compact View:"
            text: "Show RPM next to fan icon"
            checked: true
        }

        QQC2.ComboBox {
            id: buttonStyleComboBox
            Layout.preferredWidth: 250
            Layout.maximumWidth: 250
            Kirigami.FormData.label: "Mode Buttons:"
            model: ["Filled (accent colors)", "Outline", "Flat (system look)"]
        }

        RowLayout {
            Kirigami.FormData.label: "Corner Roundness:"
            Layout.preferredWidth: 250
            Layout.maximumWidth: 250
            QQC2.Label { text: "Square" }
            QQC2.Slider {
                id: cornerRoundnessSlider
                Layout.fillWidth: true
                from: 0
                to: 100
                stepSize: 5
                value: 35
            }
            QQC2.Label { text: "Round" }
        }

        QQC2.ComboBox {
            id: graphStyleComboBox
            Layout.preferredWidth: 250
            Layout.maximumWidth: 250
            Kirigami.FormData.label: "Graph Style:"
            model: ["Line with points", "Smooth line with area fill", "KDE Minimal (no grid)", "KDE System Monitor", "Plasma System (flat, theme colors)"]
        }

        QQC2.CheckBox {
            id: showGraphsCheckBox
            Kirigami.FormData.label: "Graph Display:"
            text: "Show fan graphs"
        }

        QQC2.CheckBox {
            id: graphThresholdsCheckBox
            Kirigami.FormData.label: "Threshold Lines:"
            text: "Show warning and critical RPM lines"
        }

        QQC2.CheckBox {
            id: enableAnimationCheckBox
            Kirigami.FormData.label: "Fan Animation:"
            text: "Enabled"
            checked: false
        }

        // General Settings
        Kirigami.Separator {
            Kirigami.FormData.label: "General Settings"
            Kirigami.FormData.isSection: true
        }

        QQC2.SpinBox {
            leftPadding: Kirigami.Units.largeSpacing
            id: updateIntervalSpinBox
            Layout.preferredWidth: 130
            Layout.maximumWidth: 130
            Kirigami.FormData.label: "Update Interval (sec):"
            from: 1
            to: 60
            value: Math.max(1, Math.round(cfg_updateInterval / 1000))
            stepSize: 1

            textFromValue: function(value, locale) {
                return value + " sec"
            }

            valueFromText: function(text, locale) {
                return parseInt(text)
            }

            onValueModified: {
                cfg_updateInterval = value * 1000
            }
        }

        // Display settings
        Kirigami.Separator {
            Kirigami.FormData.label: "Display"
            Kirigami.FormData.isSection: true
        }

        QQC2.CheckBox {
            id: showFanCardsCheckBox
            Kirigami.FormData.label: "Fan Cards:"
            text: "Show CPU/GPU fan cards at the top"
            checked: true
        }

        QQC2.CheckBox {
            id: showFanSpeedCheckBox
            Kirigami.FormData.label: "Show Fan Speeds (popup):"
            checked: true
        }

        QQC2.CheckBox {
            id: showFanNamesCheckBox
            Kirigami.FormData.label: "Show Fan Names (popup):"
            checked: true
        }

        QQC2.ComboBox {
            id: fanDisplayCombo
            Layout.preferredWidth: 150
            Layout.maximumWidth: 150
            Kirigami.FormData.label: "Fans to Display:"
            model: ["Both fans", "CPU fan", "GPU fan"]
            currentIndex: cfg_fanDisplayMode
        }

        QQC2.TextField {
            id: fanSeparatorField
            Layout.preferredWidth: 90
            Layout.maximumWidth: 90
            Kirigami.FormData.label: "Separator between RPMs:"
            text: "\u00a0"
            placeholderText: "Space (default)"
            maximumLength: 8
        }

        QQC2.CheckBox {
            id: hideFanSeparatorCheckBox
            Kirigami.FormData.label: "Compact separator:"
            text: "Hide separator"
            checked: false
        }

        QQC2.ComboBox {
            id: cpuFanIconSideCombo
            Layout.preferredWidth: 145
            Layout.maximumWidth: 145
            Kirigami.FormData.label: "CPU icon side of RPM:"
            model: ["Left of RPM", "Right of RPM"]
            currentIndex: cfg_cpuFanIconSide
        }

        QQC2.ComboBox {
            id: gpuFanIconSideCombo
            Layout.preferredWidth: 145
            Layout.maximumWidth: 145
            Kirigami.FormData.label: "GPU icon side of RPM:"
            model: ["Left of RPM", "Right of RPM"]
            currentIndex: cfg_gpuFanIconSide
        }

        Kirigami.Separator {
            Kirigami.FormData.label: "Fan Colors"
            Kirigami.FormData.isSection: true
        }

        ColorPicker {
            id: cpuFanIconColorPicker
            Layout.preferredWidth: 230
            Layout.maximumWidth: 230
            Kirigami.FormData.label: "CPU fan icon color:"
            fallbackColor: "#00e8ff"
        }

        ColorPicker {
            id: cpuFanTextColorPicker
            Layout.preferredWidth: 230
            Layout.maximumWidth: 230
            Kirigami.FormData.label: "CPU RPM text color:"
            fallbackColor: "#00e8ff"
        }

        ColorPicker {
            id: gpuFanIconColorPicker
            Layout.preferredWidth: 230
            Layout.maximumWidth: 230
            Kirigami.FormData.label: "GPU fan icon color:"
            fallbackColor: "#ff75da"
        }

        ColorPicker {
            id: gpuFanTextColorPicker
            Layout.preferredWidth: 230
            Layout.maximumWidth: 230
            Kirigami.FormData.label: "GPU RPM text color:"
            fallbackColor: "#ff75da"
        }

        QQC2.Label {
            text: "Choose any color with the picker, or select Theme to use the current theme's color."
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            color: Kirigami.Theme.disabledTextColor
        }

        QQC2.CheckBox {
            id: showTemperatureCheckBox
            Kirigami.FormData.label: "Show Temperatures:"
            checked: true
        }

        QQC2.TextField {
            id: fanSpeedUnitField
            Layout.preferredWidth: 90
            Layout.maximumWidth: 90
            Kirigami.FormData.label: "Fan Speed Unit:"
            text: "RPM"
            placeholderText: "RPM"
        }

        // Fan Thresholds
        Kirigami.Separator {
            Kirigami.FormData.label: "Fan Thresholds"
            Kirigami.FormData.isSection: true
        }

        QQC2.SpinBox {
            leftPadding: Kirigami.Units.largeSpacing
            id: warningThresholdSpinBox
            Layout.preferredWidth: 130
            Layout.maximumWidth: 130
            Kirigami.FormData.label: "Warning Threshold (RPM):"
            from: 500
            to: 10000
            value: 3000
            stepSize: 100

            textFromValue: function(value, locale) {
                return value + " RPM"
            }

            valueFromText: function(text, locale) {
                return parseInt(text)
            }
        }

        QQC2.SpinBox {
            leftPadding: Kirigami.Units.largeSpacing
            id: criticalThresholdSpinBox
            Layout.preferredWidth: 130
            Layout.maximumWidth: 130
            Kirigami.FormData.label: "Critical Threshold (RPM):"
            from: 1000
            to: 15000
            value: 4000
            stepSize: 100

            textFromValue: function(value, locale) {
                return value + " RPM"
            }

            valueFromText: function(text, locale) {
                return parseInt(text)
            }
        }

        // Temperature Thresholds
        Kirigami.Separator {
            Kirigami.FormData.label: "Temperature Thresholds"
            Kirigami.FormData.isSection: true
        }

        QQC2.SpinBox {
            leftPadding: Kirigami.Units.largeSpacing
            id: temperatureWarningSpinBox
            Layout.preferredWidth: 130
            Layout.maximumWidth: 130
            Kirigami.FormData.label: "Warning Threshold (°C):"
            from: 40
            to: 100
            value: 70
            stepSize: 5

            textFromValue: function(value, locale) {
                return value + "°C"
            }

            valueFromText: function(text, locale) {
                return parseInt(text)
            }
        }

        QQC2.SpinBox {
            leftPadding: Kirigami.Units.largeSpacing
            id: temperatureCriticalSpinBox
            Layout.preferredWidth: 130
            Layout.maximumWidth: 130
            Kirigami.FormData.label: "Critical Threshold (°C):"
            from: 50
            to: 120
            value: 80
            stepSize: 5

            textFromValue: function(value, locale) {
                return value + "°C"
            }

            valueFromText: function(text, locale) {
                return parseInt(text)
            }
        }

        QQC2.Label {
            text: "Animation and fan colors use these thresholds: normal < " + warningThresholdSpinBox.value + " RPM; warning < " + criticalThresholdSpinBox.value + " RPM; critical ≥ " + criticalThresholdSpinBox.value + " RPM."
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            color: Kirigami.Theme.disabledTextColor
        }

        // Information
        Kirigami.Separator {
            Kirigami.FormData.label: "Information"
            Kirigami.FormData.isSection: true
        }

        QQC2.Label {
            Kirigami.FormData.label: "Version:"
            text: "2.5.0"
        }

        QQC2.Label {
            Kirigami.FormData.label: "Author:"
            text: "sexol123"
        }

        QQC2.Label {
            text: "Read-only Acer EC fan RPM is used when accessible. Linux hwmon and lm-sensors provide available fan and temperature readings. No simulated values are shown."
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            color: Kirigami.Theme.disabledTextColor
        }
    }
}
