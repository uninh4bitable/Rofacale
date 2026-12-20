import QtQuick
import "../../lib" as Theme

Rectangle {
    id: root
    required property Theme.Colors theme

    color: theme.rasterFace
    border.width: Theme.Style.rule
    border.color: theme.rasterDeep
}
