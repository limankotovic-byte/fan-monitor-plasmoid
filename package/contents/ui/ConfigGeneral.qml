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
    property alias cfg_fanDisplayMode: fanDisplayCombo.currentIndex
    property alias cfg_fanSeparator: fanSeparatorField.text
    property alias cfg_cpuFanIconSide: cpuFanIconSideCombo.currentIndex
    property alias cfg_gpuFanIconSide: gpuFanIconSideCombo.currentIndex
    property alias cfg_cpuFanIconColor: cpuFanIconColorField.text
    property alias cfg_gpuFanIconColor: gpuFanIconColorField.text
    property alias cfg_cpuFanTextColor: cpuFanTextColorField.text
    property alias cfg_gpuFanTextColor: gpuFanTextColorField.text
    property alias cfg_fanSpeedUnit: fanSpeedUnitField.text
    property alias cfg_warningThreshold: warningThresholdSpinBox.value
    property alias cfg_criticalThreshold: criticalThresholdSpinBox.value
    property alias cfg_themeIndex: themeComboBox.currentIndex
    property alias cfg_enableAnimation: enableAnimationCheckBox.checked
    property alias cfg_temperatureWarning: temperatureWarningSpinBox.value
    property alias cfg_temperatureCritical: temperatureCriticalSpinBox.value

    Kirigami.FormLayout {
        anchors.fill: parent

        // General Settings
        Kirigami.Separator {
            Kirigami.FormData.label: "General Settings"
            Kirigami.FormData.isSection: true
        }

        QQC2.SpinBox {
            id: updateIntervalSpinBox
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
            id: showFanSpeedCheckBox
            Kirigami.FormData.label: "Show Fan Speeds:"
            checked: true
        }

        QQC2.ComboBox {
            id: fanDisplayCombo
            Kirigami.FormData.label: "Fans to Display:"
            model: ["Both fans", "CPU fan", "GPU fan"]
            currentIndex: cfg_fanDisplayMode
        }

        QQC2.TextField {
            id: fanSeparatorField
            Kirigami.FormData.label: "Separator between RPMs:"
            text: " / "
            placeholderText: "Leave empty for no separator"
            maximumLength: 8
        }

        QQC2.ComboBox {
            id: cpuFanIconSideCombo
            Kirigami.FormData.label: "CPU icon side of RPM:"
            model: ["Left of RPM", "Right of RPM"]
            currentIndex: cfg_cpuFanIconSide
        }

        QQC2.ComboBox {
            id: gpuFanIconSideCombo
            Kirigami.FormData.label: "GPU icon side of RPM:"
            model: ["Left of RPM", "Right of RPM"]
            currentIndex: cfg_gpuFanIconSide
        }

        Kirigami.Separator {
            Kirigami.FormData.label: "Fan Colors"
            Kirigami.FormData.isSection: true
        }

        QQC2.TextField {
            id: cpuFanIconColorField
            Kirigami.FormData.label: "CPU fan icon color:"
            placeholderText: "#RRGGBB (blank uses theme)"
            maximumLength: 7
        }

        QQC2.TextField {
            id: cpuFanTextColorField
            Kirigami.FormData.label: "CPU RPM text color:"
            placeholderText: "#RRGGBB (blank uses theme)"
            maximumLength: 7
        }

        QQC2.TextField {
            id: gpuFanIconColorField
            Kirigami.FormData.label: "GPU fan icon color:"
            placeholderText: "#RRGGBB (blank uses theme)"
            maximumLength: 7
        }

        QQC2.TextField {
            id: gpuFanTextColorField
            Kirigami.FormData.label: "GPU RPM text color:"
            placeholderText: "#RRGGBB (blank uses theme)"
            maximumLength: 7
        }

        QQC2.Label {
            text: "Use a six-digit hex color such as #76B900. Leave blank to use the selected theme."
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
            id: warningThresholdSpinBox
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
            id: criticalThresholdSpinBox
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
            id: temperatureWarningSpinBox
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
            id: temperatureCriticalSpinBox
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

        // Appearance
        Kirigami.Separator {
            Kirigami.FormData.label: "Appearance"
            Kirigami.FormData.isSection: true
        }

        QQC2.ComboBox {
            id: themeComboBox
            Kirigami.FormData.label: "Widget Theme:"
            model: ["Utterly Sweet (Solid)", "Clean Window (Transparent)", "Utterly Sweet (Translucent)", "Acer Nitro (Red)", "NVIDIA (Green)", "Dark (Graphite)", "Light (Silver)"]
        }

        QQC2.CheckBox {
            id: enableAnimationCheckBox
            Kirigami.FormData.label: "Fan Animation:"
            text: "Enabled"
            checked: false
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
            text: "2.0.0"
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
