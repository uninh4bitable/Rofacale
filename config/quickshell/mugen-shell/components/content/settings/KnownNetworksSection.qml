pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../../../lib" as Theme

Rectangle {
    id: section

    required property var theme
    required property var wifiManager

    readonly property bool isExpanded: header.checked

    readonly property var saved: wifiManager ? wifiManager.savedNetworks : []
    readonly property int expandedHeight: 64 + contentColumn.implicitHeight + 16

    width: parent ? parent.width : 420
    height: isExpanded ? expandedHeight : 64
    color: theme.rasterFace
    border.color: theme.rasterDeep
    clip: true

    function summary() {
        if (saved.length === 0) return "None"
        return saved.length === 1 ? "1 network" : saved.length + " networks"
    }

    Theme.IconProvider { id: icons }

    Component {
        id: savedRow

        ConnectivityRow {
            id: row

            required property var modelData

            property bool armed: false
            readonly property bool busy: section.wifiManager.isModifyingConnection
            readonly property bool connected: section.wifiManager.isConnected
                && section.wifiManager.currentSsid === modelData.ssid

            width: ListView.view.width
            theme: section.theme
            icon: icons.wifiSvg
            active: connected
            title: modelData.ssid || modelData.name
            detail: connected ? "Connected"
                : modelData.autoConnect ? "Joins automatically" : "Joins only when you pick it"

            Timer {
                id: disarmTimer
                interval: 5000
                onTriggered: row.armed = false
            }

            Text {
                text: "Auto-join"
                color: section.theme.rasterText
                font.pixelSize: Theme.Style.rasterText - 2
                font.family: Theme.Style.font
                opacity: 0.8
            }

            SettingButton {
                theme: section.theme
                selected: row.modelData.autoConnect
                text: selected ? "ON" : "OFF"
                Layout.preferredWidth: 66
                enabled: !row.busy
                onClicked: {
                    section.wifiManager.setNetworkAutoConnect(row.modelData, !selected)
                }
            }

            SettingButton {
                theme: section.theme
                text: row.armed ? "Confirm" : "Forget"
                warning: row.armed
                enabled: !row.busy
                onClicked: {
                    if (!row.armed) {
                        row.armed = true
                        disarmTimer.restart()
                    } else {
                        row.armed = false
                        disarmTimer.stop()
                        section.wifiManager.forgetNetwork(row.modelData)
                    }
                }
            }
        }
    }

    SettingButton {
        id: header
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
        height: 40
        theme: section.theme
        text: "Known networks  /  " + section.summary() + (checked ? "   -" : "   +")
        leftAligned: true
        checkable: true
        selected: checked
    }

    ColumnLayout {
        id: contentColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 12
        spacing: 10
        visible: section.isExpanded

        ConnectivityList {
            Layout.fillWidth: true
            theme: section.theme
            model: section.isExpanded ? section.saved : []
            rowDelegate: savedRow
            maxHeight: 180
            placeholder: "No saved networks"
        }

        Text {
            Layout.fillWidth: true
            visible: text !== ""
            text: section.wifiManager ? section.wifiManager.actionError : ""
            textFormat: Text.PlainText
            color: section.theme.rasterUrgent
            font.pixelSize: Theme.Style.rasterText - 2
            font.family: Theme.Style.font
            wrapMode: Text.WordWrap
        }
    }
}
