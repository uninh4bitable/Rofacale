import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../../lib" as Theme

// "[x-45 y8]": the canvas camera of the bar's output (Lilith patch 0012), rounded to whole canvas
// pixels; bookmarks keep the exact value. It updates from the compositor's coalesced camera
// events, never by polling. A click opens the bookmark menu.
AbstractButton {
    id: root

    required property var theme
    required property var modeManager

    readonly property int cell: modeManager.compactText
    readonly property string coords: "[x" + Math.round(Theme.Lilith.cameraX) + " y" + Math.round(Theme.Lilith.cameraY) + "]"

    // A short note in place of the numbers after a bookmark is saved or a key hits an empty slot.
    property string note: ""
    function flash(text) {
        root.note = text
        noteTimer.restart()
    }
    Timer {
        id: noteTimer
        interval: 1400
        onTriggered: root.note = ""
    }
    Connections {
        target: Theme.CanvasBookmarks
        function onSaved(slot) { root.flash("[mark " + slot + " saved]") }
    }
    Connections {
        target: root.modeManager
        function onBookmarkMissing(slot) { root.flash("[no mark " + slot + "]") }
    }

    readonly property bool open: modeManager.isMode("bookmarks")

    hoverEnabled: true
    padding: 0
    Layout.alignment: Qt.AlignVCenter
    Accessible.name: "Canvas position " + root.coords + ", bookmarks"

    // While the camera moves the field only grows, so a pan through x9 -> x10 -> x9 never makes
    // the row beside it jitter; once the camera rests it fits its text again (one eased resize).
    readonly property real textWidth: Math.ceil(label.implicitWidth)
    property real heldWidth: 0
    onTextWidthChanged: root.heldWidth = Theme.Lilith.cameraMoving ? Math.max(root.heldWidth, root.textWidth) : root.textWidth
    Connections {
        target: Theme.Lilith
        function onCameraMovingChanged() {
            if (!Theme.Lilith.cameraMoving) root.heldWidth = root.textWidth
        }
    }
    implicitWidth: Math.max(root.heldWidth, root.textWidth)
    implicitHeight: label.implicitHeight

    contentItem: Text {
        id: label
        text: root.note !== "" ? root.note : root.coords
        horizontalAlignment: Text.AlignLeft
        verticalAlignment: Text.AlignVCenter
        font.family: Theme.Style.rasterFont
        font.pixelSize: root.cell
        font.kerning: false
        renderType: Text.NativeRendering
        color: root.note !== "" || root.open || root.hovered ? root.theme.accent : root.theme.textPrimary

        Behavior on color {
            ColorAnimation { duration: Theme.Motion.fast }
        }
    }

    onClicked: modeManager.switchMode("bookmarks")
}
