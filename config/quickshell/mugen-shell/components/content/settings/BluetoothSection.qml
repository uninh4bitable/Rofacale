pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../../../lib" as Theme

Rectangle {
    id: section

    required property var theme
    required property var bluetoothManager

    readonly property bool powered: bluetoothManager ? bluetoothManager.isPowered : false
    readonly property var paired: bluetoothManager
        ? bluetoothManager.pairedDevices.slice().sort((a, b) => (!!b.connected) - (!!a.connected)) : []
    readonly property var nearby: bluetoothManager
        ? bluetoothManager.availableDevices.filter(d => !d.paired) : []
    readonly property string status: {
        if (!powered) return "Off"
        const names = paired.filter(d => d.connected).map(d => d.name || d.address)
        return names.length > 0 ? "Connected to " + names.join(", ") : "On"
    }

    width: parent ? parent.width : 420
    implicitHeight: body.implicitHeight + 24
    color: theme.rasterFace
    border.color: theme.rasterDeep

    Theme.IconProvider { id: icons }

    Component {
        id: pairedRow

        ConnectivityRow {
            id: row

            required property var modelData

            property bool armed: false
            readonly property bool failed: section.bluetoothManager.connectionAddress === modelData.address
                && section.bluetoothManager.connectionError !== ""
            readonly property bool connectingThis: section.bluetoothManager.isConnecting
                && section.bluetoothManager.pendingConnectAddress === modelData.address
            readonly property bool removingThis: section.bluetoothManager.isRemovingDevice
                && section.bluetoothManager.removingAddress === modelData.address

            width: ListView.view.width
            theme: section.theme
            icon: modelData.connected ? icons.bluetoothConnectedSvg : icons.bluetoothSvg
            active: !!modelData.connected
            hasError: failed
            title: modelData.name || modelData.address
            detail: failed ? section.bluetoothManager.connectionError
                : modelData.connected ? "Connected" : "Paired"

            Timer {
                id: disarmTimer
                interval: 5000
                onTriggered: row.armed = false
            }

            SettingButton {
                theme: section.theme
                text: row.connectingThis
                    ? (section.bluetoothManager.pendingDisconnect ? "Disconnecting…" : "Connecting…")
                    : row.modelData.connected ? "Disconnect" : "Connect"
                enabled: !section.bluetoothManager.isConnecting || !!row.modelData.connected
                opacity: enabled ? 1 : 0.45
                onClicked: {
                    section.bluetoothManager.toggleDeviceConnection(
                        row.modelData.address, row.modelData.name || row.modelData.address, row.modelData.connected)
                }
            }

            SettingButton {
                theme: section.theme
                text: row.removingThis ? "Removing…" : row.armed ? "Confirm" : "Forget"
                warning: row.armed
                enabled: !section.bluetoothManager.isRemovingDevice
                opacity: enabled ? 1 : 0.45
                onClicked: {
                    if (!row.armed) {
                        row.armed = true
                        disarmTimer.restart()
                    } else {
                        row.armed = false
                        disarmTimer.stop()
                        section.bluetoothManager.forgetDevice(row.modelData.address)
                    }
                }
            }
        }
    }

    Component {
        id: nearbyRow

        ConnectivityRow {
            id: row

            required property var modelData

            readonly property bool failed: section.bluetoothManager.pairingAddress === modelData.address
                && section.bluetoothManager.pairingError !== ""
            readonly property bool pairingThis: section.bluetoothManager.isPairing
                && section.bluetoothManager.pairingAddress === modelData.address

            width: ListView.view.width
            theme: section.theme
            icon: icons.bluetoothSvg
            hasError: failed
            title: modelData.name || modelData.address
            detail: failed ? section.bluetoothManager.pairingError
                : modelData.rssi < 0 ? "Signal " + modelData.rssi + " dBm" : "Nearby"

            SettingButton {
                theme: section.theme
                text: row.pairingThis ? "Pairing…" : "Pair"
                enabled: !section.bluetoothManager.isPairing
                opacity: enabled ? 1 : 0.45
                onClicked: {
                    section.bluetoothManager.pairDevice(row.modelData.address, row.modelData.name || row.modelData.address)
                }
            }
        }
    }

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        spacing: 10

        SettingToggle {
            theme: section.theme
            label: "Bluetooth"
            detail: section.status
            value: section.powered
            enabled: !section.bluetoothManager.isTogglingPower
            onChanged: section.bluetoothManager.togglePower()
        }

        Text {
            Layout.leftMargin: 2
            visible: section.powered
            font.family: Theme.Style.font
            font.pixelSize: Theme.Style.rasterText
            color: section.theme.rasterAccent
            text: "My devices"
        }

        ConnectivityList {
            Layout.fillWidth: true
            visible: section.powered
            theme: section.theme
            model: section.powered ? section.paired : []
            rowDelegate: pairedRow
            placeholder: "No paired devices"
        }

        Text {
            Layout.leftMargin: 2
            Layout.topMargin: 4
            visible: section.powered
            font.family: Theme.Style.font
            font.pixelSize: Theme.Style.rasterText
            color: section.theme.rasterAccent
            text: "Nearby"
        }

        ConnectivityList {
            Layout.fillWidth: true
            visible: section.powered
            theme: section.theme
            model: section.powered ? section.nearby : []
            rowDelegate: nearbyRow
            placeholder: section.bluetoothManager && section.bluetoothManager.isScanning
                ? "Searching for devices…" : "Scan to find devices"
        }

        RowLayout {
            Layout.fillWidth: true
            visible: section.powered
            spacing: 12

            Text {
                Layout.fillWidth: true
                text: "Put a device in pairing mode, then scan."
                color: section.theme.rasterText
                font.pixelSize: Theme.Style.rasterText - 2
                font.family: Theme.Style.font
                wrapMode: Text.WordWrap
            }

            SettingButton {
                theme: section.theme
                text: section.bluetoothManager && section.bluetoothManager.isScanning ? "Scanning…" : "Scan"
                enabled: section.bluetoothManager ? !section.bluetoothManager.isScanning : false
                opacity: enabled ? 1 : 0.45
                onClicked: {
                    section.bluetoothManager.startScan()
                }
            }
        }

        Text {
            Layout.fillWidth: true
            visible: section.powered && text !== ""
            text: section.bluetoothManager ? section.bluetoothManager.removeError : ""
            color: section.theme.rasterUrgent
            font.pixelSize: Theme.Style.rasterText - 2
            font.family: Theme.Style.font
            wrapMode: Text.WordWrap
        }
    }
}
