pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell

ColumnLayout {
    id: section
    required property var theme
    required property var settingsManager
    signal picked(string name)
    Layout.fillWidth: true

    SettingRow {
        theme: section.theme
        label: "Bar monitor"
        detail: "Applies after the shell restarts"
        SettingButton {
            theme: section.theme
            text: "Restart shell"
            onClicked: Quickshell.execDetached(["systemctl", "--user", "restart", "mugen-shell.service"])
        }
    }
    SettingButton {
        Layout.fillWidth: true
        theme: section.theme
        leftAligned: true
        text: "Automatic (first monitor)"
        selected: !section.settingsManager.displayMonitor
        onClicked: section.picked("")
    }
    Repeater {
        model: Quickshell.screens
        delegate: SettingButton {
            required property var modelData
            Layout.fillWidth: true
            visible: !!modelData.name
            theme: section.theme
            leftAligned: true
            text: modelData.name + (modelData.model ? " / " + modelData.model : "")
            selected: section.settingsManager.displayMonitor === modelData.name
            onClicked: section.picked(modelData.name)
        }
    }
}
