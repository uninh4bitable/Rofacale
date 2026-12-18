import QtQuick
import QtQuick.Controls.Basic
import "../../../lib" as Theme

Button {
    id: button

    required property var theme
    property bool selected: false
    property bool leftAligned: false
    property bool flatIdle: false
    property bool warning: false
    readonly property color ink: warning ? theme.rasterUrgent : theme.rasterAccent
    readonly property bool filled: down || selected

    padding: 5
    horizontalPadding: 10
    hoverEnabled: true
    font.family: Theme.Style.font
    font.pixelSize: Theme.Style.rasterText
    contentItem: Text {
        text: button.text
        textFormat: Text.PlainText
        font: button.font
        color: button.filled ? button.theme.rasterOnAccent
            : button.hovered || button.warning || button.visualFocus ? button.ink : button.theme.rasterText
        horizontalAlignment: button.leftAligned ? Text.AlignLeft : Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    background: Rectangle {
        implicitHeight: 30
        color: button.filled ? button.ink : button.hovered ? button.theme.rasterFaceRaised
            : button.flatIdle ? "transparent" : button.theme.rasterFace
        border.width: button.visualFocus ? 2 : button.flatIdle ? 0 : 1
        border.color: button.visualFocus || button.hovered ? button.ink : button.theme.rasterDeep
    }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    Keys.onReturnPressed: button.click()
    Keys.onEnterPressed: button.click()
}
