import QtQuick
import QtQuick.Controls.Basic
import "../../../lib" as Theme

TextField {
    id: field

    required property var theme

    font.family: Theme.Style.font
    font.pixelSize: Theme.Style.rasterText
    color: theme.rasterAccent
    selectedTextColor: theme.rasterOnAccent
    selectionColor: theme.rasterAccent
    placeholderTextColor: theme.rasterText
    horizontalAlignment: TextInput.AlignLeft
    verticalAlignment: TextInput.AlignVCenter
    leftPadding: 8
    rightPadding: 8
    selectByMouse: true
    background: Rectangle {
        implicitHeight: 30
        color: field.theme.rasterGround
        border.width: 1
        border.color: field.activeFocus ? field.theme.rasterAccent : field.theme.rasterMuted
    }
}
