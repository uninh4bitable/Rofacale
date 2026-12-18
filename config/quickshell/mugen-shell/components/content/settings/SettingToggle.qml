import QtQuick
import QtQuick.Layouts

SettingRow {
    id: toggle
    required property bool value
    signal changed(bool next)

    SettingButton {
        Layout.preferredWidth: 66
        theme: toggle.theme
        selected: toggle.value
        text: toggle.value ? "ON" : "OFF"
        Accessible.name: toggle.label
        Accessible.role: Accessible.CheckBox
        Accessible.checked: toggle.value
        onClicked: toggle.changed(!toggle.value)
    }
}
