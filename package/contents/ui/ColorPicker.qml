import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts

Item {
    id: root

    property string selectedColor: ""
    property color fallbackColor: "#a05bff"
    readonly property bool hasCustomColor: /^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(selectedColor)

    implicitHeight: pickerRow.implicitHeight
    implicitWidth: pickerRow.implicitWidth

    RowLayout {
        id: pickerRow
        anchors.fill: parent
        spacing: 6

        QQC2.Button {
            id: pickerButton
            Layout.fillWidth: true
            text: root.hasCustomColor ? root.selectedColor.toUpperCase() : "Choose color…"
            onClicked: {
                colorDialog.selectedColor = root.hasCustomColor ? root.selectedColor : root.fallbackColor
                colorDialog.open()
            }
            contentItem: RowLayout {
                Rectangle {
                    Layout.preferredWidth: 18
                    Layout.preferredHeight: 18
                    radius: 3
                    color: root.hasCustomColor ? root.selectedColor : root.fallbackColor
                    border.color: "#808080"
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    text: pickerButton.text
                    elide: Text.ElideRight
                }
            }
        }

        QQC2.Button {
            text: "Theme"
            enabled: root.hasCustomColor
            onClicked: root.selectedColor = ""
        }
    }

    ColorDialog {
        id: colorDialog
        title: "Choose fan color"
        onAccepted: root.selectedColor = selectedColor.toString()
    }
}
