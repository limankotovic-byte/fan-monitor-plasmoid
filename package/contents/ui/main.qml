import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Effects
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support

PlasmoidItem {
    id: root

    preferredRepresentation: compactRepresentation

    // ==========================================
    // CONSTANTS
    // ==========================================
    readonly property int kMaxRpmScale: 5000          // Y-axis max for chart
    readonly property int kAnimationFpsInterval: 33   // Smooth animation, about 30 FPS
    readonly property int kIdleUpdateInterval: 30000  // Sensor poll interval when panel is closed
    readonly property int kChartRefreshInterval: 30000 // Chart horizontal-slide refresh (ms)
    readonly property int kHistoryBucketMs: 60000     // Store one graph bucket per minute
    readonly property int kMaxHistoryHours: 8         // Keep enough data for the widest graph range
    readonly property int kMaxHistoryPoints: 480      // 8 hours at one point per minute
    readonly property int kYAxisSteps: 5              // Number of Y-axis grid divisions

    // ==========================================
    // CONFIGURATION PROPERTIES
    // ==========================================
    property int updateInterval: plasmoid.configuration.updateInterval || 5000
    property bool showTemperature: plasmoid.configuration.showTemperature !== undefined
                                   ? plasmoid.configuration.showTemperature : true
    property bool showFanSpeed: plasmoid.configuration.showFanSpeed !== undefined
                                ? plasmoid.configuration.showFanSpeed : true
    property int fanDisplayMode: plasmoid.configuration.fanDisplayMode !== undefined
                                 ? plasmoid.configuration.fanDisplayMode : 0
    property string fanSeparator: plasmoid.configuration.fanSeparator !== undefined
                                  && plasmoid.configuration.fanSeparator.length > 0
                                  ? plasmoid.configuration.fanSeparator : "\u00a0"
    property bool hideFanSeparator: plasmoid.configuration.hideFanSeparator === true
    property int cpuFanIconSide: plasmoid.configuration.cpuFanIconSide || 0
    property int gpuFanIconSide: plasmoid.configuration.gpuFanIconSide !== undefined
                                 ? plasmoid.configuration.gpuFanIconSide : 1
    property string cpuFanIconColor: plasmoid.configuration.cpuFanIconColor || ""
    property string gpuFanIconColor: plasmoid.configuration.gpuFanIconColor || ""
    property string cpuFanTextColor: plasmoid.configuration.cpuFanTextColor || ""
    property string gpuFanTextColor: plasmoid.configuration.gpuFanTextColor || ""
    property string fanSpeedUnit: plasmoid.configuration.fanSpeedUnit || "RPM"
    property int warningThreshold: plasmoid.configuration.warningThreshold || 3000
    property int criticalThreshold: plasmoid.configuration.criticalThreshold || 4000
    property int temperatureWarning: plasmoid.configuration.temperatureWarning || 70
    property int temperatureCritical: plasmoid.configuration.temperatureCritical || 80

    // ==========================================
    // STATE PROPERTIES
    // ==========================================
    property var fanData: ({})
    property var tempData: ({})
    property bool hasData: false
    property string lastError: ""
    property string sensorSources: ""

    property var fanHistory: []
    property real _lastHistoryTime: 0
    property real chartNow: Date.now()

    property int timeRange: plasmoid.configuration.timeRange || 2  // in hours
    property int themeIndex: plasmoid.configuration.themeIndex !== undefined ? plasmoid.configuration.themeIndex : 3
    property int graphStyle: plasmoid.configuration.graphStyle !== undefined ? plasmoid.configuration.graphStyle : 0
    property bool enableAnimation: plasmoid.configuration.enableAnimation === true
    property var timeRangeOptions: [
        { "value": 2, "text": "2 hours", "points": 120 },
        { "value": 5, "text": "5 hours", "points": 300 },
        { "value": 8, "text": "8 hours", "points": 480 }
    ]

    // ==========================================
    // THEME COLORS (original palettes plus Acer Nitro Red)
    // ==========================================
    property color colorBgStart: themeIndex === 6 ? "#f3f6f9" : (themeIndex === 5 ? "#20252b" : (themeIndex === 4 ? "#202020" : (themeIndex === 3 ? "#291416" : "#2a1b3d")))
    property color colorBgEnd: themeIndex === 6 ? "#dfe6ed" : (themeIndex === 5 ? "#111519" : (themeIndex === 4 ? "#101210" : (themeIndex === 3 ? "#140a0c" : "#1a0b2e")))
    property color colorAccentPink: themeIndex === 6 ? "#294c70" : (themeIndex === 5 ? "#c6d5e3" : (themeIndex === 4 ? "#a8d84e" : (themeIndex === 3 ? "#ff7043" : "#ff75da")))
    property color colorAccentPurple: themeIndex === 6 ? "#54469a" : (themeIndex === 5 ? "#758ba0" : (themeIndex === 4 ? "#5b8c00" : (themeIndex === 3 ? "#e51b23" : "#a05bff")))
    property color colorAccentCyan: themeIndex === 6 ? "#007da8" : (themeIndex === 5 ? "#55c8f2" : (themeIndex === 4 ? "#76b900" : (themeIndex === 3 ? "#ff343b" : "#00e8ff")))
    property color colorTextMain: themeIndex === 6 ? "#20252b" : "#f4f0f7"
    property color colorWarning: themeIndex === 6 ? "#985600" : (themeIndex === 5 ? "#ffbf47" : "#ffb84d")
    property color colorCritical: themeIndex === 6 ? "#c62828" : (themeIndex === 3 ? "#ff2633" : "#ff4757")
    property color colorTextMuted: themeIndex === 6 ? "#485563" : (themeIndex === 5 ? "#aeb9c4" : (themeIndex === 4 ? "#aaaead" : (themeIndex === 3 ? "#c5aeb0" : "#a89fbb")))

    // ==========================================
    // HELPER FUNCTIONS
    // ==========================================

    function getSelectedFanRoles() {
        if (fanDisplayMode === 1) return ["CPU"]
        if (fanDisplayMode === 2) return ["GPU"]
        return ["CPU", "GPU"]
    }

    function getIconRotationStep(rpm) {
        if (rpm <= 0) return 0
        // Three slow visual stages follow the user-configured fan thresholds.
        let iconTurnsPerSecond = rpm < warningThreshold ? 0.35
                                 : (rpm < criticalThreshold ? 0.65 : 1.0)
        return 360 * iconTurnsPerSecond * kAnimationFpsInterval / 1000
    }

    function getFanThresholdColor(rpm) {
        if (rpm < 0) return ""
        if (rpm >= criticalThreshold) return colorCritical
        if (rpm >= warningThreshold) return colorWarning
        return ""
    }

    function getFanBaseIconColor(role) {
        let override = role === "CPU" ? cpuFanIconColor : gpuFanIconColor
        if (/^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(override)) return override
        return role === "CPU" ? colorAccentCyan : colorAccentPink
    }

    function getFanIconColor(role) {
        return getFanThresholdColor(getFanRpmForRole(role)) || getFanBaseIconColor(role)
    }

    function getFanDisplayColorForRpm(role, rpm) {
        return getFanThresholdColor(rpm) || getFanBaseIconColor(role)
    }

    function getFanTextColor(role) {
        let thresholdColor = getFanThresholdColor(getFanRpmForRole(role))
        if (thresholdColor) return thresholdColor
        let override = role === "CPU" ? cpuFanTextColor : gpuFanTextColor
        if (/^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(override)) return override
        return role === "CPU" ? colorAccentCyan : colorAccentPink
    }

    function getMaxFanSpeed() {
        let max = -1
        for (let role of getSelectedFanRoles()) {
            let rpm = getFanRpmForRole(role)
            if (rpm > max) max = rpm
        }
        return max
    }

    /**
     * Returns the maximum temperature across all detected sensors.
     * @returns {number} Max temperature in °C, or 0 if no temp data.
     */
    function getMaxTemperature() {
        let max = 0
        for (let sensor in tempData) {
            if (tempData[sensor] > max) max = tempData[sensor]
        }
        return max
    }

    function getFanRpmForRole(role) {
        for (let fan in fanData) {
            if (fan.toLowerCase().includes(role.toLowerCase())) return fanData[fan]
        }
        return -1
    }

    function isFanIconOnLeft(role) {
        return (role === "CPU" ? cpuFanIconSide : gpuFanIconSide) === 0
    }

    // ==========================================
    // DYNAMIC ICON
    // ==========================================
    property string currentIcon: {
        if (!hasData) return "computer"
        let maxSpeed = getMaxFanSpeed()
        if (maxSpeed >= criticalThreshold) return "computer-fail"
        if (maxSpeed >= warningThreshold) return "computer-laptop"
        return "computer"
    }

    Plasmoid.icon: currentIcon

    toolTipMainText: "Acer Nitro Fan Monitor"
    toolTipSubText: {
        if (!hasData) return "Loading data..."

        let tooltip = ""
        if (showFanSpeed) {
            for (let role of getSelectedFanRoles()) {
                let rpm = getFanRpmForRole(role)
                if (rpm >= 0) tooltip += `${role} fan: ${rpm} ${fanSpeedUnit}\n`
            }
        }
        if (showTemperature) {
            for (let temp in tempData) tooltip += `${temp}: ${tempData[temp]}°C\n`
        }
        return tooltip.trim()
    }

    // ==========================================
    // COMPACT REPRESENTATION
    // ==========================================
    compactRepresentation: Item {
        id: compactView
        Layout.minimumWidth: Math.max(fanDisplayMode === 0 ? 165 : 95, compactFanRow.implicitWidth + 8)
        Layout.minimumHeight: Kirigami.Units.iconSizes.small
        Layout.preferredWidth: Math.max(fanDisplayMode === 0 ? 165 : 95, compactFanRow.implicitWidth + 8)
        Layout.preferredHeight: Layout.minimumHeight
        Layout.margins: 4

        function repaintFanIcons() {
            for (let i = 0; i < compactFanRepeater.count; i++) {
                let icon = compactFanRepeater.itemAt(i)
                if (icon) icon.fanCanvas.requestPaint()
            }
        }

        Row {
            id: compactFanRow
            anchors.centerIn: parent
            spacing: 0

            Repeater {
                id: compactFanRepeater
                model: root.getSelectedFanRoles()

                delegate: Row {
                    required property string modelData
                    required property int index
                    property alias fanCanvas: compactFanCanvas
                    spacing: 4
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        visible: index > 0 && !root.hideFanSeparator && root.fanSeparator.length > 0
                        text: root.fanSeparator
                        color: root.colorTextMuted
                        font.pixelSize: 13
                        verticalAlignment: Text.AlignVCenter
                    }

                    Row {
                        spacing: 3
                        layoutDirection: root.isFanIconOnLeft(modelData) ? Qt.LeftToRight : Qt.RightToLeft
                        anchors.verticalCenter: parent.verticalCenter

                        Item {
                            width: fanDisplayMode === 0 ? 18 : 22
                            height: width
                            anchors.verticalCenter: parent.verticalCenter
                            property real currentRpm: root.getFanRpmForRole(modelData)

                            Canvas {
                                id: compactFanCanvas
                                anchors.fill: parent
                                renderStrategy: Canvas.Cooperative
                                onPaint: {
                                    let ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    ctx.fillStyle = root.getFanIconColor(modelData).toString()
                                    let cx = width / 2
                                    let cy = height / 2
                                    let r = width / 2
                                    for (let i = 0; i < 5; i++) {
                                        let a1 = i * (Math.PI * 2 / 5)
                                        let a2 = a1 + (Math.PI * 2 / 9)
                                        ctx.beginPath()
                                        ctx.moveTo(cx, cy)
                                        ctx.arc(cx, cy, r, a1, a2)
                                        ctx.lineTo(cx, cy)
                                        ctx.fill()
                                    }
                                    ctx.beginPath()
                                    ctx.arc(cx, cy, r * 0.2, 0, 2 * Math.PI)
                                    ctx.fillStyle = colorBgEnd.toString()
                                    ctx.fill()
                                }
                            }

                            Timer {
                                interval: kAnimationFpsInterval
                                running: enableAnimation && parent.currentRpm > 0 && parent.visible
                                repeat: true
                                onTriggered: {
                                    parent.rotation = (parent.rotation + getIconRotationStep(parent.currentRpm)) % 360
                                }
                            }
                        }

                        Text {
                            text: {
                                let rpm = root.getFanRpmForRole(modelData)
                                return rpm < 0 ? "---" : Math.round(rpm).toString()
                            }
                            color: root.getFanTextColor(modelData)
                            font.pixelSize: 14
                            font.bold: true
                            verticalAlignment: Text.AlignVCenter
                        }
                    }

                    Connections {
                        target: root
                        function onThemeIndexChanged() { compactFanCanvas.requestPaint() }
                        function onColorAccentCyanChanged() { compactFanCanvas.requestPaint() }
                        function onColorAccentPinkChanged() { compactFanCanvas.requestPaint() }
                        function onColorBgEndChanged() { compactFanCanvas.requestPaint() }
                        function onCpuFanIconColorChanged() { compactFanCanvas.requestPaint() }
                        function onGpuFanIconColorChanged() { compactFanCanvas.requestPaint() }
                        function onWarningThresholdChanged() { compactFanCanvas.requestPaint() }
                        function onCriticalThresholdChanged() { compactFanCanvas.requestPaint() }
                    }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.expanded = !root.expanded
            cursorShape: Qt.PointingHandCursor
        }

        Connections {
            target: root
            function onThemeIndexChanged() { compactView.repaintFanIcons() }
            function onColorAccentCyanChanged() { compactView.repaintFanIcons() }
            function onColorAccentPurpleChanged() { compactView.repaintFanIcons() }
            function onColorAccentPinkChanged() { compactView.repaintFanIcons() }
            function onColorBgEndChanged() { compactView.repaintFanIcons() }
            function onCpuFanIconColorChanged() { compactView.repaintFanIcons() }
            function onGpuFanIconColorChanged() { compactView.repaintFanIcons() }
            function onWarningThresholdChanged() { compactView.repaintFanIcons() }
            function onCriticalThresholdChanged() { compactView.repaintFanIcons() }
        }
    }

    // ==========================================
    // FULL REPRESENTATION
    // ==========================================
    fullRepresentation: Item {
        id: fullView
        Layout.minimumWidth: 500
        Layout.minimumHeight: 620
        Layout.preferredWidth: 550
        Layout.preferredHeight: 700

        function requestGraphPaint() {
            for (let i = 0; i < fanPlotRepeater.count; i++) {
                let plot = fanPlotRepeater.itemAt(i)
                if (plot) plot.graphCanvas.requestPaint()
            }
        }

        // Backdrop gradient to match Utterly Sweet
        Rectangle {
            anchors.fill: parent
            radius: 16
            visible: themeIndex !== 1
            gradient: Gradient {
                GradientStop { position: 0.0; color: colorBgStart }
                GradientStop { position: 1.0; color: colorBgEnd }
            }
            border.color: Qt.rgba(colorAccentPink.r, colorAccentPink.g, colorAccentPink.b, 0.3)
            border.width: 1
            opacity: themeIndex === 0 || themeIndex === 3 || themeIndex === 4 || themeIndex === 5 || themeIndex === 6 ? 0.9 : 0.5
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 16

            // HEADER
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Text {
                    text: "Acer Nitro Fan Monitor"
                    font.pixelSize: 20
                    font.bold: true
                    font.family: "Inter, Noto Sans, sans-serif"
                    color: colorAccentPink
                    Layout.fillWidth: true
                }

                ColumnLayout {
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter

                    Rectangle {
                        color: hasData ? Qt.rgba(colorAccentCyan.r, colorAccentCyan.g, colorAccentCyan.b, 0.15)
                                       : Qt.rgba(colorCritical.r, colorCritical.g, colorCritical.b, 0.15)
                        border.color: hasData ? colorAccentCyan : colorCritical
                        border.width: 1
                        radius: 12
                        Layout.alignment: Qt.AlignRight
                        Layout.preferredWidth: statusText.width + 24
                        Layout.preferredHeight: 28

                        Text {
                            id: statusText
                            anchors.centerIn: parent
                            text: hasData ? "Connected" : "No Data"
                            font.pixelSize: 12
                            font.bold: true
                            color: hasData ? colorAccentCyan : colorCritical
                        }
                    }

                }
            }

            RowLayout {
                visible: lastError !== "" || sensorSources !== ""
                Layout.fillWidth: true
                spacing: 0

                Item { Layout.preferredWidth: 34 }

                PlasmaComponents3.Label {
                    text: lastError
                          ? lastError
                          : "Reading from " + sensorSources
                    color: lastError ? colorCritical : colorTextMuted
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignLeft
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
            }

            // CONTROLS
            RowLayout {
                Layout.fillWidth: true

                Text {
                    text: "Range:"
                    font.pixelSize: 13
                    color: colorAccentPurple
                    font.bold: true
                }

                QQC2.ComboBox {
                    id: timeRangeCombo
                    Layout.preferredWidth: 140
                    model: timeRangeOptions.map(option => option.text)
                    background: Rectangle {
                        radius: 5
                        color: root.colorBgEnd
                        border.color: root.colorAccentPurple
                        border.width: 1
                    }
                    contentItem: Text {
                        leftPadding: 8
                        rightPadding: timeRangeCombo.indicator.width + 8
                        text: timeRangeCombo.displayText
                        color: root.colorTextMuted
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }
                    delegate: QQC2.ItemDelegate {
                        width: timeRangeCombo.width
                        text: modelData
                        highlighted: timeRangeCombo.highlightedIndex === index
                        contentItem: Text {
                            text: parent.text
                            color: root.colorTextMuted
                            verticalAlignment: Text.AlignVCenter
                            leftPadding: 8
                        }
                        background: Rectangle {
                            color: parent.highlighted ? root.colorAccentPurple : root.colorBgEnd
                            radius: 3
                        }
                    }
                    popup.background: Rectangle {
                        color: root.colorBgEnd
                        border.color: root.colorAccentPurple
                        radius: 5
                    }

                    currentIndex: {
                        for (let i = 0; i < timeRangeOptions.length; i++) {
                            if (timeRangeOptions[i].value === timeRange) return i
                        }
                        return 0
                    }

                    onCurrentIndexChanged: {
                        if (currentIndex >= 0 && currentIndex < timeRangeOptions.length) {
                            timeRange = timeRangeOptions[currentIndex].value
                            plasmoid.configuration.timeRange = timeRange
                            chartNow = Date.now()
                            fullView.requestGraphPaint()
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                QQC2.Button {
                    id: refreshButton
                    text: "Refresh"
                    implicitHeight: 32
                    leftPadding: 8
                    rightPadding: 8
                    contentItem: RowLayout {
                        spacing: 5
                        Text {
                            text: "↻"
                            color: root.colorAccentCyan
                            font.pixelSize: 18
                            font.bold: true
                            verticalAlignment: Text.AlignVCenter
                        }
                        Text {
                            text: refreshButton.text
                            color: root.colorTextMuted
                            font: refreshButton.font
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                    background: Rectangle {
                        radius: 5
                        color: root.colorBgEnd
                        border.color: root.colorAccentPurple
                        border.width: refreshButton.down ? 2 : 1
                    }
                    onClicked: {
                        chartNow = Date.now()
                        updateSensorData()
                        fullView.requestGraphPaint()
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true

                Text {
                    text: "Fans:"
                    font.pixelSize: 13
                    font.bold: true
                    color: colorAccentPurple
                }

                QQC2.ComboBox {
                    id: fanDisplayCombo
                    Layout.preferredWidth: 140
                    model: ["Both fans", "CPU fan", "GPU fan"]
                    currentIndex: fanDisplayMode
                    background: Rectangle {
                        radius: 5
                        color: root.colorBgEnd
                        border.color: root.colorAccentPurple
                        border.width: 1
                    }
                    contentItem: Text {
                        leftPadding: 8
                        rightPadding: fanDisplayCombo.indicator.width + 8
                        text: fanDisplayCombo.displayText
                        color: root.colorTextMuted
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }
                    delegate: QQC2.ItemDelegate {
                        width: fanDisplayCombo.width
                        text: modelData
                        highlighted: fanDisplayCombo.highlightedIndex === index
                        contentItem: Text {
                            text: parent.text
                            color: root.colorTextMuted
                            verticalAlignment: Text.AlignVCenter
                            leftPadding: 8
                        }
                        background: Rectangle {
                            color: parent.highlighted ? root.colorAccentPurple : root.colorBgEnd
                            radius: 3
                        }
                    }
                    popup.background: Rectangle {
                        color: root.colorBgEnd
                        border.color: root.colorAccentPurple
                        radius: 5
                    }
                    onCurrentIndexChanged: {
                        fanDisplayMode = currentIndex
                        plasmoid.configuration.fanDisplayMode = currentIndex
                    }
                }

                Item { Layout.fillWidth: true }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Repeater {
                    model: fanDisplayMode === 0 ? ["CPU", "GPU"]
                                                 : (fanDisplayMode === 1 ? ["CPU"] : ["GPU"])

                    Rectangle {
                        required property string modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 44
                        radius: 8
                        color: Qt.rgba(colorAccentPurple.r, colorAccentPurple.g, colorAccentPurple.b, 0.12)
                        border.color: Qt.rgba(colorAccentPurple.r, colorAccentPurple.g, colorAccentPurple.b, 0.35)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            Text {
                                text: modelData + " fan"
                                color: root.getFanTextColor(modelData)
                                font.pixelSize: 13
                                Layout.fillWidth: true
                            }
                            RowLayout {
                                spacing: 5
                                layoutDirection: root.isFanIconOnLeft(modelData) ? Qt.LeftToRight : Qt.RightToLeft

                                Item {
                                    Layout.preferredWidth: 18
                                    Layout.preferredHeight: 18
                                    implicitWidth: 18
                                    implicitHeight: 18
                                    property real currentRpm: root.getFanRpmForRole(modelData)

                                    Canvas {
                                        id: cardFanCanvas
                                        anchors.fill: parent
                                        renderStrategy: Canvas.Cooperative
                                        onPaint: {
                                            let ctx = getContext("2d")
                                            ctx.clearRect(0, 0, width, height)
                                            ctx.fillStyle = root.getFanIconColor(modelData).toString()
                                            let cx = width / 2
                                            let cy = height / 2
                                            let r = width / 2
                                            for (let i = 0; i < 5; i++) {
                                                let a1 = i * (Math.PI * 2 / 5)
                                                let a2 = a1 + (Math.PI * 2 / 9)
                                                ctx.beginPath()
                                                ctx.moveTo(cx, cy)
                                                ctx.arc(cx, cy, r, a1, a2)
                                                ctx.lineTo(cx, cy)
                                                ctx.fill()
                                            }
                                            ctx.beginPath()
                                            ctx.arc(cx, cy, r * 0.2, 0, 2 * Math.PI)
                                            ctx.fillStyle = root.colorBgEnd.toString()
                                            ctx.fill()
                                        }
                                    }

                                    Timer {
                                        interval: kAnimationFpsInterval
                                        running: enableAnimation && parent.currentRpm > 0 && parent.visible
                                        repeat: true
                                        onTriggered: {
                                            parent.rotation = (parent.rotation + getIconRotationStep(parent.currentRpm)) % 360
                                        }
                                    }

                                    Connections {
                                        target: root
                                        function onThemeIndexChanged() { cardFanCanvas.requestPaint() }
                                        function onColorAccentCyanChanged() { cardFanCanvas.requestPaint() }
                                        function onColorAccentPinkChanged() { cardFanCanvas.requestPaint() }
                                        function onColorBgEndChanged() { cardFanCanvas.requestPaint() }
                                        function onCpuFanIconColorChanged() { cardFanCanvas.requestPaint() }
                                        function onGpuFanIconColorChanged() { cardFanCanvas.requestPaint() }
                                        function onWarningThresholdChanged() { cardFanCanvas.requestPaint() }
                                        function onCriticalThresholdChanged() { cardFanCanvas.requestPaint() }
                                    }
                                }

                                Text {
                                    text: {
                                        let rpm = root.getFanRpmForRole(modelData)
                                        return rpm < 0 ? "--- RPM" : rpm + " RPM"
                                    }
                                    color: root.getFanTextColor(modelData)
                                    font.pixelSize: 15
                                    font.bold: true
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 92
                radius: 10
                color: Qt.rgba(colorAccentPurple.r, colorAccentPurple.g, colorAccentPurple.b, 0.10)
                border.color: Qt.rgba(colorAccentPurple.r, colorAccentPurple.g, colorAccentPurple.b, 0.32)

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    Repeater {
                        model: ["CPU", "GPU", "Motherboard (EC)"]
                        Rectangle {
                            required property string modelData
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            color: "transparent"

                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 3
                                Text {
                                    text: modelData === "Motherboard (EC)" ? modelData : modelData + " Fan"
                                    color: root.colorTextMuted
                                    font.pixelSize: 11
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                }
                                Text {
                                    text: {
                                        if (modelData === "Motherboard (EC)") return "System temperature"
                                        let rpm = root.getFanRpmForRole(modelData)
                                        return rpm < 0 ? "--- RPM" : rpm + " RPM"
                                    }
                                    color: root.colorTextMuted
                                    font.pixelSize: 9
                                }
                                Item { Layout.fillHeight: true }
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: {
                                            let role = modelData === "Motherboard (EC)" ? "Motherboard" : modelData
                                            let value = root.getFanTemperature(role)
                                            return value < 0 ? "-- °C" : value + " °C"
                                        }
                                        color: root.getTemperatureColor(root.getFanTemperature(modelData === "Motherboard (EC)" ? "Motherboard" : modelData), modelData)
                                        font.pixelSize: 15
                                        font.bold: true
                                    }
                                    QQC2.ProgressBar {
                                        id: temperatureProgress
                                        Layout.fillWidth: true
                                        from: 0
                                        to: 100
                                        value: Math.max(0, Math.min(100, root.getFanTemperature(modelData === "Motherboard (EC)" ? "Motherboard" : modelData)))
                                        background: Rectangle {
                                            implicitHeight: 6
                                            radius: 3
                                            color: Qt.rgba(root.colorTextMuted.r, root.colorTextMuted.g, root.colorTextMuted.b, 0.22)
                                        }
                                        contentItem: Item {
                                            Rectangle {
                                                width: parent.width * temperatureProgress.visualPosition
                                                height: 6
                                                radius: 3
                                                color: root.getTemperatureColor(root.getFanTemperature(modelData === "Motherboard (EC)" ? "Motherboard" : modelData), modelData)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                visible: root.controlProviderAvailable
                Layout.fillWidth: true
                Layout.preferredHeight: manualControlSwitch.checked ? 205 : 122
                radius: 10
                color: Qt.rgba(colorAccentPurple.r, colorAccentPurple.g, colorAccentPurple.b, 0.10)
                border.color: Qt.rgba(colorAccentPurple.r, colorAccentPurple.g, colorAccentPurple.b, 0.32)

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 7

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "Manual Fan Speed Control"
                            color: root.colorTextMain
                            font.pixelSize: 13
                            font.bold: true
                            Layout.fillWidth: true
                        }
                        QQC2.Switch {
                            id: manualControlSwitch
                            checked: root.fanControlMode === "manual"
                            onToggled: root.requestControl("mode", checked ? "manual" : "factory")
                            indicator: Rectangle {
                                implicitWidth: 38
                                implicitHeight: 22
                                x: manualControlSwitch.leftPadding
                                y: parent.height / 2 - height / 2
                                radius: height / 2
                                color: manualControlSwitch.checked ? root.colorAccentPurple : Qt.rgba(root.colorTextMuted.r, root.colorTextMuted.g, root.colorTextMuted.b, 0.35)
                                border.color: root.colorAccentPurple
                                Rectangle {
                                    width: 16
                                    height: 16
                                    radius: 8
                                    y: 3
                                    x: manualControlSwitch.checked ? parent.width - width - 3 : 3
                                    color: root.colorTextMain
                                }
                            }
                        }
                    }
                    Text {
                        visible: !manualControlSwitch.checked
                        text: "Choose a cooling mode below, or enable manual CPU/GPU speeds."
                        color: root.colorTextMuted
                        font.pixelSize: 10
                    }

                    RowLayout {
                        visible: manualControlSwitch.checked
                        Layout.fillWidth: true
                        Text { text: "CPU Fan Speed"; color: root.colorTextMuted; font.pixelSize: 11 }
                        QQC2.Slider {
                            id: cpuSpeedSlider
                            Layout.fillWidth: true
                            from: 20
                            to: 100
                            stepSize: 1
                            value: root.cpuManualPercent
                            onMoved: root.cpuManualPercent = Math.round(value)
                            onPressedChanged: {
                                root.controlInteractionActive = pressed
                                if (!pressed) root.requestControl("speed", "", "cpu", value)
                            }
                            WheelHandler {
                                onWheel: function(event) {
                                    root.adjustManualFanSpeed("cpu", event.angleDelta.y > 0 ? 1 : -1)
                                    event.accepted = true
                                }
                            }
                            background: Rectangle {
                                x: cpuSpeedSlider.leftPadding
                                y: cpuSpeedSlider.topPadding + cpuSpeedSlider.availableHeight / 2 - height / 2
                                width: cpuSpeedSlider.availableWidth
                                height: 4
                                radius: 2
                                color: Qt.rgba(root.colorTextMuted.r, root.colorTextMuted.g, root.colorTextMuted.b, 0.30)
                                Rectangle {
                                    width: cpuSpeedSlider.visualPosition * parent.width
                                    height: parent.height
                                    radius: 2
                                    color: root.getFanBaseIconColor("CPU")
                                }
                            }
                            handle: Rectangle {
                                x: cpuSpeedSlider.leftPadding + cpuSpeedSlider.visualPosition * (cpuSpeedSlider.availableWidth - width)
                                y: cpuSpeedSlider.topPadding + cpuSpeedSlider.availableHeight / 2 - height / 2
                                width: 16
                                height: 16
                                radius: 8
                                color: root.getFanBaseIconColor("CPU")
                            }
                        }
                        Text { text: Math.round(cpuSpeedSlider.value) + "%"; color: root.colorTextMain; font.bold: true; Layout.preferredWidth: 34 }
                    }
                    RowLayout {
                        visible: manualControlSwitch.checked
                        Layout.fillWidth: true
                        Text { text: "GPU Fan Speed"; color: root.colorTextMuted; font.pixelSize: 11 }
                        QQC2.Slider {
                            id: gpuSpeedSlider
                            Layout.fillWidth: true
                            from: 20
                            to: 100
                            stepSize: 1
                            value: root.gpuManualPercent
                            onMoved: root.gpuManualPercent = Math.round(value)
                            onPressedChanged: {
                                root.controlInteractionActive = pressed
                                if (!pressed) root.requestControl("speed", "", "gpu", value)
                            }
                            WheelHandler {
                                onWheel: function(event) {
                                    root.adjustManualFanSpeed("gpu", event.angleDelta.y > 0 ? 1 : -1)
                                    event.accepted = true
                                }
                            }
                            background: Rectangle {
                                x: gpuSpeedSlider.leftPadding
                                y: gpuSpeedSlider.topPadding + gpuSpeedSlider.availableHeight / 2 - height / 2
                                width: gpuSpeedSlider.availableWidth
                                height: 4
                                radius: 2
                                color: Qt.rgba(root.colorTextMuted.r, root.colorTextMuted.g, root.colorTextMuted.b, 0.30)
                                Rectangle {
                                    width: gpuSpeedSlider.visualPosition * parent.width
                                    height: parent.height
                                    radius: 2
                                    color: root.getFanBaseIconColor("GPU")
                                }
                            }
                            handle: Rectangle {
                                x: gpuSpeedSlider.leftPadding + gpuSpeedSlider.visualPosition * (gpuSpeedSlider.availableWidth - width)
                                y: gpuSpeedSlider.topPadding + gpuSpeedSlider.availableHeight / 2 - height / 2
                                width: 16
                                height: 16
                                radius: 8
                                color: root.getFanBaseIconColor("GPU")
                            }
                        }
                        Text { text: Math.round(gpuSpeedSlider.value) + "%"; color: root.colorTextMain; font.bold: true; Layout.preferredWidth: 34 }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 7
                        QQC2.Button {
                            Layout.fillWidth: true
                            enabled: !manualControlSwitch.checked
                            text: "Factory (Quiet)"
                            palette.buttonText: root.colorTextMain
                            background: Rectangle {
                                radius: 6
                                color: root.fanControlMode === "factory" ? root.colorAccentPurple : Qt.rgba(root.colorAccentPurple.r, root.colorAccentPurple.g, root.colorAccentPurple.b, 0.16)
                                border.color: root.colorAccentPurple
                            }
                            onClicked: root.requestControl("mode", "factory")
                        }
                        QQC2.Button {
                            Layout.fillWidth: true
                            enabled: !manualControlSwitch.checked
                            text: "Smart Autofan"
                            palette.buttonText: root.colorTextMain
                            background: Rectangle {
                                radius: 6
                                color: root.fanControlMode === "smart" ? root.colorAccentCyan : Qt.rgba(root.colorAccentCyan.r, root.colorAccentCyan.g, root.colorAccentCyan.b, 0.16)
                                border.color: root.colorAccentCyan
                            }
                            onClicked: root.requestControl("mode", "smart")
                        }
                        QQC2.Button {
                            Layout.fillWidth: true
                            enabled: !manualControlSwitch.checked
                            text: "TURBO (100%)"
                            palette.buttonText: root.colorTextMain
                            background: Rectangle {
                                radius: 6
                                color: root.fanControlMode === "turbo" ? root.colorCritical : Qt.rgba(root.colorCritical.r, root.colorCritical.g, root.colorCritical.b, 0.16)
                                border.color: root.colorCritical
                            }
                            onClicked: root.requestControl("mode", "turbo")
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: "Current Mode: " + (root.fanControlMode === "factory" ? "Factory (Quiet)"
                              : root.fanControlMode === "smart" ? "Smart Autofan"
                              : root.fanControlMode === "turbo" ? "Turbo"
                              : root.fanControlMode === "manual" ? "Manual Control" : "Unknown")
                        color: root.colorTextMuted
                        font.pixelSize: 10
                    }
                }
            }

            Text {
                visible: !root.controlProviderAvailable && root.fanControlError.length > 0
                Layout.fillWidth: true
                text: "Fan controls unavailable. Install the Advanced driver provider and re-login to the desktop session."
                color: root.colorTextMuted
                font.pixelSize: 10
                wrapMode: Text.WordWrap
            }

            // MAIN CHART AREA
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 200
                color: themeIndex === 1 ? "transparent" : Qt.rgba(0, 0, 0, 0.2)
                border.color: Qt.rgba(colorAccentPurple.r, colorAccentPurple.g, colorAccentPurple.b, 0.4)
                border.width: themeIndex === 1 ? 0 : 1
                radius: 12

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 8

                    // One independent chart per selected fan.
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.bottomMargin: 20
                            spacing: 6

                            Repeater {
                                id: fanPlotRepeater
                                model: root.getSelectedFanRoles()

                                delegate: Item {
                                    id: plotItem
                                    required property string modelData
                                    property alias graphCanvas: plotCanvas
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    Layout.minimumHeight: 75

                                    ColumnLayout {
                                        anchors.fill: parent
                                        spacing: 2

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Layout.bottomMargin: 8
                                            Text {
                                                text: modelData + " fan"
                                                color: root.getFanTextColor(modelData)
                                                font.pixelSize: 12
                                                font.bold: true
                                                Layout.fillWidth: true
                                            }
                                            Text {
                                                text: {
                                                    let rpm = getFanRpmForRole(modelData)
                                                    return rpm < 0 ? "--- RPM" : rpm + " RPM"
                                                }
                                                color: root.getFanTextColor(modelData)
                                                font.pixelSize: 12
                                                font.bold: true
                                            }
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            Item {
                                                Layout.preferredWidth: 42
                                                Layout.fillHeight: true
                                                Repeater {
                                                    model: kYAxisSteps + 1
                                                    Text {
                                                        text: kMaxRpmScale - index * (kMaxRpmScale / kYAxisSteps)
                                                        font.pixelSize: 9
                                                        font.bold: true
                                                        y: (parent.height / kYAxisSteps) * index - height / 2
                                                        anchors.right: parent.right
                                                        anchors.rightMargin: 5
                                                        color: {
                                                            let rpm = kMaxRpmScale - index * (kMaxRpmScale / kYAxisSteps)
                                                            if (rpm >= criticalThreshold) return colorCritical
                                                            if (rpm >= warningThreshold) return colorWarning
                                                            return colorAccentCyan
                                                        }
                                                    }
                                                }
                                            }

                                            Canvas {
                                                id: plotCanvas
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                renderStrategy: Canvas.Cooperative
                                                onPaint: {
                                                    let ctx = getContext("2d")
                                                    ctx.clearRect(0, 0, width, height)
                                                    ctx.strokeStyle = Qt.rgba(colorAccentPurple.r, colorAccentPurple.g, colorAccentPurple.b, 0.36)
                                                    ctx.lineWidth = 1
                                                    for (let i = 0; i <= kYAxisSteps; i++) {
                                                        let y = (height / kYAxisSteps) * i
                                                        ctx.beginPath()
                                                        ctx.moveTo(0, y)
                                                        ctx.lineTo(width, y)
                                                        ctx.stroke()
                                                    }
                                                    let timeDivisors = timeRange * 2
                                                    for (let i = 0; i <= timeDivisors; i++) {
                                                        let x = (width / timeDivisors) * i
                                                        ctx.beginPath()
                                                        ctx.moveTo(x, 0)
                                                        ctx.lineTo(x, height)
                                                        ctx.stroke()
                                                    }

                                                    for (let threshold of [warningThreshold, criticalThreshold]) {
                                                        if (threshold <= 0 || threshold >= kMaxRpmScale) continue
                                                        let y = height - (threshold / kMaxRpmScale) * height
                                                        ctx.beginPath()
                                                        ctx.setLineDash([4, 3])
                                                        ctx.strokeStyle = threshold === warningThreshold ? colorWarning : colorCritical
                                                        ctx.lineWidth = 1
                                                        ctx.moveTo(0, y)
                                                        ctx.lineTo(width, y)
                                                        ctx.stroke()
                                                    }
                                                    ctx.setLineDash([])

                                                    let field = modelData === "CPU" ? "cpu" : "gpu"
                                                    let seriesColor = root.getFanBaseIconColor(modelData)
                                                    let now = chartNow
                                                    let rangeMs = timeRange * 3600 * 1000
                                                    let segments = []
                                                    let activeSegment = []
                                                    for (let i = 0; i < fanHistory.length; i++) {
                                                        let point = fanHistory[i]
                                                        let rpm = point[field]
                                                        if (rpm === undefined || rpm === null || rpm < 0) {
                                                            if (activeSegment.length > 0) segments.push(activeSegment)
                                                            activeSegment = []
                                                            continue
                                                        }
                                                        let ageMs = now - point.time
                                                        activeSegment.push({
                                                            x: Math.max(0, Math.min(width, width - (ageMs / rangeMs) * width)),
                                                            y: height - (Math.max(0, Math.min(kMaxRpmScale, rpm)) / kMaxRpmScale) * height,
                                                            rpm: rpm
                                                        })
                                                    }
                                                    if (activeSegment.length > 0) segments.push(activeSegment)

                                                    function traceSegment(points, smooth) {
                                                        ctx.beginPath()
                                                        ctx.moveTo(points[0].x, points[0].y)
                                                        if (smooth && points.length > 2) {
                                                            for (let p = 0; p < points.length - 1; p++) {
                                                                let previous = points[Math.max(0, p - 1)]
                                                                let start = points[p]
                                                                let end = points[p + 1]
                                                                let next = points[Math.min(points.length - 1, p + 2)]
                                                                ctx.bezierCurveTo(
                                                                    start.x + (end.x - previous.x) / 6,
                                                                    start.y + (end.y - previous.y) / 6,
                                                                    end.x - (next.x - start.x) / 6,
                                                                    end.y - (next.y - start.y) / 6,
                                                                    end.x,
                                                                    end.y
                                                                )
                                                            }
                                                        } else {
                                                            for (let p = 1; p < points.length; p++) ctx.lineTo(points[p].x, points[p].y)
                                                        }
                                                    }

                                                    ctx.lineWidth = 2.5
                                                    ctx.lineJoin = "round"
                                                    ctx.strokeStyle = seriesColor
                                                    for (let segment of segments) {
                                                        if (graphStyle === 1 && segment.length > 1) {
                                                            traceSegment(segment, true)
                                                            ctx.lineTo(segment[segment.length - 1].x, height)
                                                            ctx.lineTo(segment[0].x, height)
                                                            ctx.closePath()
                                                            ctx.globalAlpha = 0.18
                                                            ctx.fillStyle = seriesColor.toString()
                                                            ctx.fill()
                                                            ctx.globalAlpha = 1.0
                                                            traceSegment(segment, true)
                                                            ctx.stroke()
                                                        } else {
                                                            traceSegment(segment, false)
                                                            ctx.stroke()
                                                            for (let point of segment) {
                                                                ctx.fillStyle = root.getFanDisplayColorForRpm(modelData, point.rpm).toString()
                                                                ctx.beginPath()
                                                                ctx.arc(point.x, point.y, 2.3, 0, Math.PI * 2)
                                                                ctx.fill()
                                                            }
                                                        }
                                                    }
                                                }

                                                Connections {
                                                    target: root
                                                    function onFanHistoryChanged() { plotCanvas.requestPaint() }
                                                    function onChartNowChanged() { plotCanvas.requestPaint() }
                                                }
                                                Connections {
                                                    target: timeRangeCombo
                                                    function onCurrentIndexChanged() { plotCanvas.requestPaint() }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                        // X-AXIS TIME LABELS
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 20

                            Repeater {
                                model: timeRange + 1
                                Text {
                                    text: {
                                        let d = new Date(chartNow)
                                        d.setHours(d.getHours() - (timeRange - index))
                                        return ("0" + d.getHours()).slice(-2) + ":" + ("0" + d.getMinutes()).slice(-2)
                                    }
                                    font.pixelSize: 11
                                    font.bold: true
                                    color: colorTextMuted
                                    x: {
                                        if (index === 0) return 42
                                        if (index === timeRange) return parent.width - width
                                        return 42 + ((parent.width - 42) / timeRange) * index - width / 2
                                    }
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 0
                                }
                            }
                        }
                    }
                }

        }
        }

        Connections {
            target: root
            function onThemeIndexChanged() {
                fullView.requestGraphPaint()
            }
            function onGraphStyleChanged() { fullView.requestGraphPaint() }
            function onWarningThresholdChanged() { fullView.requestGraphPaint() }
            function onCriticalThresholdChanged() { fullView.requestGraphPaint() }
            function onColorAccentCyanChanged() {
                fullView.requestGraphPaint()
            }
            function onColorAccentPurpleChanged() {
                fullView.requestGraphPaint()
            }
            function onColorAccentPinkChanged() {
                fullView.requestGraphPaint()
            }
            function onCpuFanIconColorChanged() { fullView.requestGraphPaint() }
            function onGpuFanIconColorChanged() { fullView.requestGraphPaint() }
        }

    // ==========================================
    // TIMERS
    // ==========================================

    /** Main sensor update timer. Polls faster when expanded. */
    Timer {
        id: updateTimer
        interval: expanded ? updateInterval : kIdleUpdateInterval
        repeat: true
        running: true
        onTriggered: updateSensorData()
    }

    P5Support.DataSource {
        id: executableDataSource
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            disconnectSource(sourceName)
            root.parseSensorResult(data.stdout || "")
            root.isUpdating = false
        }
    }

    P5Support.DataSource {
        id: controlDataSource
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            disconnectSource(sourceName)
            root.handleControlResult(data.stdout || "")
        }
    }

    Timer {
        interval: 5000
        repeat: true
        running: true
        onTriggered: {
            if (!root.controlRequestPending && !root.controlInteractionActive) root.requestControlStatus()
        }
    }

    /** Periodic chart refresh timer – advances the time window even when RPM is unchanged. */
    Timer {
        interval: kChartRefreshInterval
        repeat: true
        running: expanded
        onTriggered: {
            chartNow = Date.now()
            fullView.requestGraphPaint()

            if (Object.keys(fanData).length > 0) {
                addFanSample(false)
            }
        }
    }

    // ==========================================
    // CORE LOGIC
    // ==========================================

    property bool isUpdating: false
    property bool controlProviderAvailable: false
    property string fanControlMode: "unavailable"
    property string fanControlError: ""
    property int cpuManualPercent: 20
    property int gpuManualPercent: 20

    function adjustManualFanSpeed(fan, direction) {
        if (fanControlMode !== "manual" || (direction !== -1 && direction !== 1)) return
        let current = fan === "cpu" ? cpuManualPercent : gpuManualPercent
        let next = Math.max(20, Math.min(100, current + direction * 5))
        if (next === current) return
        if (fan === "cpu") cpuManualPercent = next
        else if (fan === "gpu") gpuManualPercent = next
        else return
        requestControl("speed", "", fan, next)
    }

    function getFanTemperature(role) {
        let keys = Object.keys(tempData)
        let wanted = role === "CPU" ? ["cpu", "temp1"]
                    : role === "GPU" ? ["gpu", "temp2"] : ["motherboard", "system", "chassis", "temp3"]
        for (let token of wanted) {
            for (let key of keys) {
                if (key.toLowerCase().includes(token)) return Math.round(tempData[key])
            }
        }
        return -1
    }

    function getTemperatureColor(temperature, role) {
        if (temperature < 0) return colorTextMuted
        if (temperature >= temperatureCritical) return colorCritical
        if (temperature >= temperatureWarning) return colorWarning
        let override = role === "CPU" ? cpuFanTextColor : role === "GPU" ? gpuFanTextColor : ""
        if (/^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(override)) return override
        return role === "CPU" ? colorAccentCyan : role === "GPU" ? colorAccentPink : colorAccentPurple
    }

    function requestControlStatus() {
        requestControl("status")
    }

    function requestControl(action, value, fan, percent) {
        if (controlRequestPending) {
            if (action !== "status") queuedControlRequest = ({ action: action, value: value, fan: fan, percent: percent })
            return
        }
        let args = ""
        if (action === "status") args = ""
        else if (action === "mode" && ["factory", "smart", "turbo", "manual"].indexOf(value) >= 0)
            args = "mode " + value
        else if (action === "speed" && (fan === "cpu" || fan === "gpu"))
            args = "speed " + fan + " " + Math.max(20, Math.min(100, Math.round(percent)))
        else return

        controlRequestPending = true
        try {
            let command = "PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 /usr/libexec/acer-nitro-fan-monitor/fan_control_client.py"
            if (args.length > 0) command += " " + args
            controlDataSource.connectSource(command)
        } catch (error) {
            controlRequestPending = false
            fanControlError = error.toString()
        }
    }

    function handleControlResult(output) {
        controlRequestPending = false
        let queued = queuedControlRequest
        queuedControlRequest = null
        try {
            let result = JSON.parse(output)
            if (!result || result.ok !== true) throw new Error(result && result.error ? result.error : "Invalid fan control response")
            controlProviderAvailable = true
            fanControlError = ""
            fanControlMode = result.mode || "unknown"
            if (result.cpu_speed !== null && result.cpu_speed !== undefined) cpuManualPercent = result.cpu_speed
            if (result.gpu_speed !== null && result.gpu_speed !== undefined) gpuManualPercent = result.gpu_speed
            controlStatus = result
        } catch (error) {
            controlProviderAvailable = false
            fanControlError = error.toString()
            controlStatus = ({})
        }
        if (queued) requestControl(queued.action, queued.value, queued.fan, queued.percent)
    }

    property bool controlRequestPending: false
    property bool controlInteractionActive: false
    property var queuedControlRequest: null
    property var controlStatus: ({})

    /** Store separate CPU/GPU peak values in one-minute history buckets. */
    function addFanSample(forceNewPoint) {
        if (typeof forceNewPoint === "undefined") forceNewPoint = false
        let now = Date.now()
        let sample = {
            cpu: getFanRpmForRole("CPU"),
            gpu: getFanRpmForRole("GPU"),
            time: now
        }
        if (sample.cpu < 0 && sample.gpu < 0) return

        // History retention is independent from the selected viewport.
        // This lets users switch from 2h to 5h/8h without losing older samples.
        if (fanHistory.length === 0 || forceNewPoint || (now - _lastHistoryTime) >= kHistoryBucketMs) {
            fanHistory.push(sample)
            _lastHistoryTime = now
        } else {
            let lastIdx = fanHistory.length - 1
            for (let role of ["cpu", "gpu"]) {
                if (sample[role] >= 0 && (fanHistory[lastIdx][role] < 0 || sample[role] > fanHistory[lastIdx][role])) {
                    fanHistory[lastIdx][role] = sample[role]
                }
            }
            fanHistory[lastIdx].time = now
        }

        let cutoff = now - (kMaxHistoryHours * 3600 * 1000)
        while (fanHistory.length > 0 && fanHistory[0].time < cutoff) {
            fanHistory.shift()
        }
        while (fanHistory.length > kMaxHistoryPoints) {
            fanHistory.shift()
        }

        chartNow = now
        fanHistoryChanged()
    }

    /**
     * Triggers the read-only sensor manager.
     */
    function updateSensorData() {
        if (isUpdating) return
        isUpdating = true
        try {
            let scriptUrl = Qt.resolvedUrl("../code/sensor_manager.py")
            let script = decodeURIComponent(String(scriptUrl).replace(/^file:\/\//, ""))
            if (!script) throw new Error("Sensor manager script is missing")
            let quotedScript = "'" + script.replace(/'/g, "'\\''") + "'"
            executableDataSource.connectSource("PYTHONDONTWRITEBYTECODE=1 python3 " + quotedScript)
        } catch (error) {
            clearSensorData("Sensor manager unavailable: " + error.toString())
            isUpdating = false
        }
    }

    function parseSensorResult(output) {
        try {
            let result = JSON.parse(output)
            if (!result || typeof result !== "object") throw new Error("Invalid sensor response")
            fanData = result.fans || ({})
            tempData = result.temperatures || ({})
            sensorSources = (result.sources || []).join(", ")
            hasData = Object.keys(fanData).length > 0 || Object.keys(tempData).length > 0
            let errors = (result.errors || []).join("; ")
            lastError = errors || (hasData ? "" : "No sensor data available")
            if (Object.keys(fanData).length > 0) addFanSample()
        } catch (error) {
            clearSensorData("Invalid sensor response: " + error.toString())
        }
    }

    /**
     * Clears live sensor readings after a failed/invalid update.
     * History is intentionally preserved so a temporary sensor failure
     * does not erase the user's graph.
     * @param {string} message - Human-readable error message.
     */
    function clearSensorData(message) {
        fanData = ({})
        tempData = ({})
        hasData = false
        sensorSources = ""
        lastError = message || "No sensor data received"
    }

    /**
     * Builds a display key that preserves duplicate sensor labels.
     * Unique labels stay short; chip names are added only when needed.
     */
    function buildSensorKey(target, label, chip, labelCount) {
        let key = label
        if (labelCount > 1 && chip) {
            key = chip + " / " + label
        }

        if (target[key] === undefined) return key

        let baseKey = key
        let suffix = 2
        while (target[baseKey + " #" + suffix] !== undefined) {
            suffix++
        }
        return baseKey + " #" + suffix
    }

    /**
     * Parses raw output from the `sensors` CLI command.
     * Extracts fan RPM and temperature values using regex.
     * @param {string} output - Raw text output from `sensors`.
     */
    function parseSensorData(output) {
        // Guard: reject empty or invalid input
        if (!output || typeof output !== "string" || output.trim().length === 0) {
            clearSensorData("No sensor data received")
            return
        }

        try {
            let newFanData = {}
            let newTempData = {}
            let fanReadings = []
            let tempReadings = []
            let currentChip = ""

            let lines = output.split('\n')

            for (let rawLine of lines) {
                let line = rawLine.trim()

                if (line.length === 0) {
                    currentChip = ""
                    continue
                }

                // lm-sensors starts each device block with a chip name, followed by
                // an "Adapter:" line. Sensor value lines themselves contain ':'.
                if (!line.includes(":")) {
                    currentChip = line
                    continue
                }

                // Parse any labelled RPM line. This also handles labels such as "Fan 1".
                let fanMatch = line.match(/^(.+?):\s*(\d+)\s*RPM\b/i)
                if (fanMatch && fanMatch[1] && fanMatch[1].trim().length > 0) {
                    fanReadings.push({
                        label: fanMatch[1].trim(),
                        value: parseInt(fanMatch[2]),
                        chip: currentChip
                    })
                }

                // Parse the first temperature value after a label. lm-sensors commonly
                // appends "(high = ..., crit = ...)" on the same line, which is valid data.
                let tempMatch = line.match(/^(.+?):\s*\+?(-?\d+(?:\.\d+)?)\s*°C\b/i)
                if (tempMatch && tempMatch[1] && tempMatch[1].trim().length > 0) {
                    tempReadings.push({
                        label: tempMatch[1].trim(),
                        value: parseFloat(tempMatch[2]),
                        chip: currentChip
                    })
                }
            }

            // Count labels first so chip names are shown only when two sensors
            // would otherwise overwrite each other (e.g. fan1 on two controllers).
            let fanLabelCounts = {}
            for (let reading of fanReadings) {
                fanLabelCounts[reading.label] = (fanLabelCounts[reading.label] || 0) + 1
            }

            let tempLabelCounts = {}
            for (let reading of tempReadings) {
                tempLabelCounts[reading.label] = (tempLabelCounts[reading.label] || 0) + 1
            }

            for (let reading of fanReadings) {
                let key = buildSensorKey(newFanData, reading.label, reading.chip, fanLabelCounts[reading.label])
                newFanData[key] = reading.value
            }

            for (let reading of tempReadings) {
                let key = buildSensorKey(newTempData, reading.label, reading.chip, tempLabelCounts[reading.label])
                newTempData[key] = reading.value
            }

            fanData = newFanData
            tempData = newTempData
            hasData = Object.keys(newFanData).length > 0 || Object.keys(newTempData).length > 0
            lastError = ""

            if (Object.keys(newFanData).length > 0) addFanSample()
        } catch (error) {
            clearSensorData("Error parsing data: " + error.toString())
        }
    }

    Component.onCompleted: {
        updateSensorData()
    }
}
