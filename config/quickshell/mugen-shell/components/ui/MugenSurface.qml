import QtQuick
import "../../lib" as Theme

Rectangle {
    required property var theme
    property color baseColor: theme.rasterFace
    property color borderColor: theme.surfaceBorder
    property bool showBorder: true

    color: baseColor
    border.width: showBorder ? Theme.Style.rule : 0
    border.color: borderColor

    Behavior on color { ColorAnimation { duration: Theme.Motion.gentle; easing.type: Theme.Motion.easeMove } }
    Behavior on borderColor { ColorAnimation { duration: Theme.Motion.gentle; easing.type: Theme.Motion.easeMove } }
}
