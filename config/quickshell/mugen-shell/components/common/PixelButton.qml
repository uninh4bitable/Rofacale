import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

AbstractButton {
    id: button

    required property var theme
    required property var modeManager
    required property list<string> sprite
    property bool lit: false
    property color ink: theme.textPrimary
    readonly property bool highlighted: hovered || visualFocus

    implicitWidth: Math.max(24, modeManager.barScale(24))
    implicitHeight: implicitWidth
    Layout.alignment: Qt.AlignVCenter
    padding: 0
    hoverEnabled: true
    activeFocusOnTab: true

    background: Rectangle {
        color: button.down ? button.theme.rasterHighlight
            : button.highlighted ? button.theme.rasterDeep : "transparent"
    }

    contentItem: Item {
        PixelGlyph {
            anchors.centerIn: parent
            rows: button.sprite
            dot: Math.floor(button.implicitWidth / 11)
            color: button.down ? button.theme.rasterOnAccent : button.ink
            opacity: button.lit || button.highlighted || button.down ? 1 : 0.8
        }
    }

    HoverHandler { cursorShape: Qt.PointingHandCursor }
}
