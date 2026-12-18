import QtQuick
import QtQuick.Layouts
import "../../../lib" as Theme

RowLayout {
    id: row

    required property var theme
    required property string label
    property string detail: ""

    Layout.fillWidth: true
    spacing: 8
    implicitHeight: Math.max(36, labels.implicitHeight + 6)

    ColumnLayout {
        id: labels
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: 1
        Text {
            Layout.fillWidth: true
            text: row.label
            textFormat: Text.PlainText
            font.family: Theme.Style.font
            font.pixelSize: Theme.Style.rasterText
            color: row.theme.rasterAccent
            wrapMode: Text.WordWrap
        }
        Text {
            Layout.fillWidth: true
            visible: row.detail.length > 0
            text: row.detail
            textFormat: Text.PlainText
            font.family: Theme.Style.font
            font.pixelSize: Theme.Style.rasterText - 2
            color: row.theme.rasterText
            wrapMode: Text.Wrap
        }
    }
}
