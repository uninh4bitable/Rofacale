pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../../../lib" as Theme

Rectangle {
    id: section

    required property var theme
    required property var wifiManager

    property string expandedSsid: ""
    property string connectingSsid: ""
    property string password: ""

    readonly property bool powered: wifiManager ? wifiManager.isPowered : false
    readonly property var networks: {
        if (!wifiManager) return []
        return wifiManager.availableNetworks.slice().sort((a, b) =>
            (isCurrent(b.ssid) - isCurrent(a.ssid)) || (b.signal - a.signal))
    }
    readonly property string status: {
        if (!powered) return "Off"
        return wifiManager.isConnected ? "Connected to " + wifiManager.currentSsid : "Not connected"
    }

    width: parent ? parent.width : 420
    implicitHeight: body.implicitHeight + 24
    color: theme.rasterFace
    border.color: theme.rasterDeep

    function isCurrent(ssid) {
        return !!wifiManager && wifiManager.isConnected && wifiManager.currentSsid === ssid
    }

    Component.onCompleted: Qt.callLater(() => {
        if (section.wifiManager && !section.wifiManager.hasRefreshed) section.wifiManager.fullRefresh()
    })

    Connections {
        target: section.wifiManager

        function onIsConnectingChanged() {
            if (section.wifiManager.isConnecting) return
            if (section.wifiManager.connectionError !== "") {
                if (section.connectingSsid !== "") section.expandedSsid = section.connectingSsid
            } else {
                section.connectingSsid = ""
                section.expandedSsid = ""
            }
        }
    }

    Theme.IconProvider { id: icons }

    Component {
        id: networkRow

        Item {
            id: item

            required property var modelData

            readonly property var profile: section.wifiManager
                ? section.wifiManager.savedNetworks.find(p => p.ssid === modelData.ssid) : undefined
            readonly property bool isSaved: !!profile
            readonly property bool connected: section.isCurrent(modelData.ssid)
            readonly property bool expanded: section.expandedSsid === modelData.ssid && !connected && modelData.secured
            readonly property bool connectingThis: section.wifiManager.isConnecting
                && section.connectingSsid === modelData.ssid
            readonly property bool showsError: section.wifiManager.connectionError !== ""
                && section.connectingSsid === modelData.ssid
            readonly property bool failed: showsError && !connected
            property bool reveal: false
            onExpandedChanged: if (!expanded) reveal = false

            width: ListView.view.width
            height: column.implicitHeight

            function join() {
                if (passwordInput.text.length === 0 || section.wifiManager.isConnecting) return
                section.connectingSsid = modelData.ssid
                section.wifiManager.connectToNetwork(modelData.ssid, passwordInput.text)
                section.password = ""
            }

            ColumnLayout {
                id: column
                width: parent.width
                spacing: 0

                ConnectivityRow {
                    Layout.fillWidth: true
                    theme: section.theme
                    icon: icons.wifiSvg
                    active: item.connected
                    hasError: item.failed
                    title: item.modelData.ssid
                    detail: {
                        if (item.failed) return section.wifiManager.connectionError
                        const kind = item.connected ? "Connected" : item.isSaved ? "Saved"
                            : item.modelData.secured ? "Secured" : "Open"
                        return kind + " · " + item.modelData.signal + "%"
                    }

                    SettingButton {
                        theme: section.theme
                        text: item.connected ? "Disconnect"
                            : item.connectingThis ? "Connecting…"
                            : item.expanded ? "Cancel" : "Connect"
                        enabled: item.connected
                            ? !section.wifiManager.isModifyingConnection
                            : !section.wifiManager.isConnecting
                        opacity: enabled ? 1 : 0.45
                        onClicked: {
                            if (item.connected) {
                                section.wifiManager.disconnectWifi()
                            } else if (item.expanded) {
                                section.password = ""
                                section.expandedSsid = ""
                            } else if (item.isSaved) {
                                section.connectingSsid = item.modelData.ssid
                                section.wifiManager.connectSavedNetwork(item.profile)
                            } else if (item.modelData.secured) {
                                section.password = ""
                                section.expandedSsid = item.modelData.ssid
                            } else {
                                section.connectingSsid = item.modelData.ssid
                                section.wifiManager.connectToNetwork(item.modelData.ssid, "")
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 10
                    Layout.rightMargin: 6
                    Layout.topMargin: 2
                    Layout.bottomMargin: 6
                    visible: item.expanded
                    spacing: 6

                    SettingField {
                        id: passwordInput
                        Layout.fillWidth: true
                        theme: section.theme
                        placeholderText: "Password"
                        echoMode: item.reveal ? TextInput.Normal : TextInput.Password
                        text: item.expanded ? section.password : ""
                        onTextEdited: section.password = text
                        onAccepted: item.join()
                    }

                    SettingButton {
                        theme: section.theme
                        text: item.reveal ? "Hide" : "Show"
                        onClicked: {
                            item.reveal = !item.reveal
                        }
                    }

                    SettingButton {
                        theme: section.theme
                        text: item.connectingThis ? "Joining…" : "Join"
                        enabled: passwordInput.text.length > 0 && !section.wifiManager.isConnecting
                        opacity: enabled ? 1 : 0.45
                        onClicked: item.join()
                    }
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
            label: "Wi-Fi"
            detail: section.status
            value: section.powered
            enabled: !section.wifiManager.isTogglingPower
            onChanged: section.wifiManager.togglePower()
        }

        ConnectivityList {
            Layout.fillWidth: true
            visible: section.powered
            theme: section.theme
            model: section.powered ? section.networks : []
            rowDelegate: networkRow
            maxHeight: 180
            placeholder: section.wifiManager && section.wifiManager.isRefreshing
                ? "Searching for networks…" : "No networks found"
        }

        RowLayout {
            Layout.fillWidth: true
            visible: section.powered
            spacing: 12

            Text {
                Layout.fillWidth: true
                text: section.networks.length === 1 ? "1 network nearby" : section.networks.length + " networks nearby"
                color: section.theme.rasterText
                font.pixelSize: Theme.Style.rasterText - 2
                font.family: Theme.Style.font
                wrapMode: Text.WordWrap
            }

            SettingButton {
                theme: section.theme
                text: section.wifiManager && section.wifiManager.isRefreshing ? "Scanning…" : "Scan"
                enabled: section.wifiManager ? !section.wifiManager.isRefreshing : false
                opacity: enabled ? 1 : 0.45
                onClicked: {
                    section.wifiManager.fullRefresh()
                }
            }
        }

        Text {
            Layout.fillWidth: true
            visible: section.powered && text !== ""
            text: section.wifiManager ? section.wifiManager.actionError : ""
            textFormat: Text.PlainText
            color: section.theme.rasterUrgent
            font.pixelSize: Theme.Style.rasterText - 2
            font.family: Theme.Style.font
            wrapMode: Text.WordWrap
        }
    }
}
