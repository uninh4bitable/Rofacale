pragma ComponentBehavior: Bound
import QtQuick

SettingRow {
    id: row
    required property var value
    required property var choices
    signal changed(var next)

    Row {
        spacing: 4
        Repeater {
            model: row.choices
            delegate: SettingButton {
                required property var modelData
                theme: row.theme
                selected: modelData.value === row.value
                text: modelData.label
                onClicked: row.changed(modelData.value)
            }
        }
    }
}
