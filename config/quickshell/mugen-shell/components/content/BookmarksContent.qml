pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import "../../lib" as Theme

// Canvas bookmarks menu, opened from the bar's coordinate field (Lilith only). Nine slots of
// camera positions on the one canvas: travel, save the current view (new or over a slot),
// rename, delete, or go back to the canvas origin. Slot numbers appear only here; Super+N,
// Super+Shift+N and Super+Ctrl+N do the same from the keyboard. All writes go through
// lilithctl (Theme.CanvasBookmarks), and the rows follow its file.
Item {
    id: root

    required property var modeManager
    required property var theme

    readonly property var marks: Theme.CanvasBookmarks
    readonly property int cell: Math.round(Theme.Style.rasterCell * 0.75)
    readonly property int rowHeight: modeManager.scale(26)
    readonly property int pad: modeManager.scale(12)

    readonly property var requiredBarSize: ({
        height: root.pad * 2 + root.rowHeight * 11 + modeManager.scale(10) + modeManager.normalBarSize.bottomMargin,
        leftMargin: modeManager.sideMargin(690),
        rightMargin: modeManager.sideMargin(690),
        topMargin: modeManager.normalBarSize.topMargin,
        bottomMargin: modeManager.normalBarSize.bottomMargin
    })

    Component.onCompleted: modeManager.registerMode("bookmarks", root)

    readonly property bool open: modeManager.isMode("bookmarks")
    // Slot whose name is being edited, 0 when none.
    property int editing: 0
    onOpenChanged: if (!open) root.editing = 0

    function fmt(v) { return String(Math.round(v)) }
    function zoomText(z) { return "z" + Number(z).toFixed(2) }
    function travel(slot) {
        if (root.marks.go(slot)) root.modeManager.closeAllModes()
    }
    function saveHere(slot) {
        root.marks.save(slot)
    }
    function startRename(slot) {
        root.editing = slot
    }
    function commitRename(slot, text) {
        root.editing = 0
        root.marks.rename(slot, text.trim())
        root.focusReleased()
    }

    // The bar's key handler holds focus while a panel is open and offers keys here: digits travel,
    // Home or 0 go to the origin. A name being typed has the focus itself; when it ends the bar
    // takes the keys back (focusReleased), so Escape still closes the menu.
    signal focusReleased()
    function handleKey(event) {
        if (root.editing !== 0) return false
        const n = event.key - Qt.Key_1 + 1
        if (n >= 1 && n <= 9 && !(event.modifiers & Qt.ShiftModifier)) {
            root.travel(n)
            return true
        }
        if (event.key === Qt.Key_0 || event.key === Qt.Key_Home) {
            Theme.Lilith.home()
            root.modeManager.closeAllModes()
            return true
        }
        return false
    }

    // Panels fill the bar's whole layer; the visible face is inset by the size margins.
    Column {
        id: column
        x: root.requiredBarSize.leftMargin + root.pad
        y: root.requiredBarSize.topMargin + root.pad
        width: root.width - root.requiredBarSize.leftMargin - root.requiredBarSize.rightMargin - 2 * root.pad
        spacing: 0

        // Header: where the camera is now.
        Item {
            width: column.width
            height: root.rowHeight
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "canvas marks"
                font.family: Theme.Style.rasterFont
                font.pixelSize: root.cell
                renderType: Text.NativeRendering
                color: root.theme.textSecondary
            }
            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: "[x" + root.fmt(Theme.Lilith.cameraX) + " y" + root.fmt(Theme.Lilith.cameraY) + "] " + root.zoomText(Theme.Lilith.zoom)
                font.family: Theme.Style.rasterFont
                font.pixelSize: root.cell
                renderType: Text.NativeRendering
                color: root.theme.accent
            }
        }

        Rectangle {
            width: column.width
            height: Theme.Style.rule
            color: root.theme.textFaint
            opacity: 0.6
        }

        Repeater {
            model: 9
            delegate: Item {
                id: row
                required property int index
                readonly property int slot: index + 1
                readonly property var mark: root.marks.slots[index]
                readonly property bool filled: mark !== null
                readonly property bool editingThis: root.editing === slot
                width: column.width
                height: root.rowHeight

                HoverHandler { id: rowHover }

                Rectangle {
                    anchors.fill: parent
                    color: root.theme.accent
                    opacity: rowHover.hovered && row.filled && !row.editingThis ? 0.14 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.Motion.fast } }
                }

                // Travel on a click anywhere outside the action labels.
                MouseArea {
                    anchors.fill: parent
                    enabled: row.filled && !row.editingThis
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.travel(row.slot)
                }

                Text {
                    id: slotLabel
                    x: root.modeManager.scale(4)
                    width: root.cell
                    anchors.verticalCenter: parent.verticalCenter
                    text: String(row.slot)
                    font.family: Theme.Style.rasterFont
                    font.pixelSize: root.cell
                    renderType: Text.NativeRendering
                    color: row.filled ? root.theme.accent : root.theme.textFaint
                }

                Text {
                    id: nameLabel
                    visible: !row.editingThis
                    anchors.left: slotLabel.right
                    anchors.leftMargin: root.cell
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.modeManager.scale(150)
                    elide: Text.ElideRight
                    text: !row.filled ? "empty" : row.mark.name !== "" ? row.mark.name : "mark " + row.slot
                    font.family: Theme.Style.rasterFont
                    font.pixelSize: root.cell
                    renderType: Text.NativeRendering
                    color: row.filled ? root.theme.textPrimary : root.theme.textFaint
                }

                TextInput {
                    id: nameInput
                    visible: row.editingThis
                    anchors.left: slotLabel.right
                    anchors.leftMargin: root.cell
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.modeManager.scale(150)
                    maximumLength: 32
                    clip: true
                    font.family: Theme.Style.rasterFont
                    font.pixelSize: root.cell
                    renderType: Text.NativeRendering
                    color: root.theme.textPrimary
                    selectionColor: root.theme.accent
                    selectedTextColor: root.theme.surfaceInsetCard
                    cursorDelegate: Rectangle {
                        width: Math.max(1, Math.round(root.cell / 2))
                        color: root.theme.accent
                    }
                    onVisibleChanged: if (visible) {
                        text = row.filled ? row.mark.name : ""
                        selectAll()
                        forceActiveFocus()
                    }
                    onAccepted: root.commitRename(row.slot, text)
                    Keys.onEscapePressed: event => {
                        root.editing = 0
                        root.focusReleased()
                        event.accepted = true
                    }
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.bottom
                        height: Theme.Style.rule
                        color: root.theme.accent
                    }
                }

                // Shares the right of the row with the actions: hovering swaps one for the other
                // (the header still shows where the view is), so neither is drawn over the other.
                Text {
                    anchors.left: nameLabel.right
                    anchors.leftMargin: root.cell
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: row.filled
                    opacity: actions.enabled ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: Theme.Motion.fast } }
                    elide: Text.ElideRight
                    text: row.filled ? "[x" + root.fmt(row.mark.x) + " y" + root.fmt(row.mark.y) + "] " + root.zoomText(row.mark.zoom) : ""
                    font.family: Theme.Style.rasterFont
                    font.pixelSize: root.cell
                    renderType: Text.NativeRendering
                    color: root.theme.textSecondary
                }

                // Actions: save the current view here (overwrites, keeping the name), rename, delete.
                Row {
                    id: actions
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Math.round(root.cell / 2)
                    // Invisible actions must not take clicks meant for travel.
                    enabled: rowHover.hovered || row.editingThis
                    opacity: enabled ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.Motion.fast } }

                    RasterAction {
                        label: row.filled ? "save" : "save here"
                        onActivated: root.saveHere(row.slot)
                    }
                    RasterAction {
                        visible: row.filled
                        label: row.editingThis ? "ok" : "name"
                        onActivated: row.editingThis ? root.commitRename(row.slot, nameInput.text) : root.startRename(row.slot)
                    }
                    RasterAction {
                        visible: row.filled
                        label: "del"
                        onActivated: root.marks.remove(row.slot)
                    }
                }
            }
        }

        Rectangle {
            width: column.width
            height: Theme.Style.rule
            color: root.theme.textFaint
            opacity: 0.6
        }

        Item {
            width: column.width
            height: root.rowHeight + root.modeManager.scale(10)
            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: root.cell
                RasterAction {
                    label: "origin"
                    onActivated: {
                        Theme.Lilith.home()
                        root.modeManager.closeAllModes()
                    }
                }
            }
            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: "super+n go  +shift save  +ctrl del"
                font.family: Theme.Style.rasterFont
                font.pixelSize: root.cell
                renderType: Text.NativeRendering
                color: root.theme.textFaint
            }
        }
    }

    // A bracketed text button in the raster face: "[save]".
    component RasterAction: AbstractButton {
        id: actionButton
        property string label: ""
        signal activated()
        hoverEnabled: true
        // A click must leave the keys with the bar: Escape closes, digits travel.
        focusPolicy: Qt.NoFocus
        padding: 0
        implicitWidth: actionText.implicitWidth
        implicitHeight: actionText.implicitHeight
        onClicked: actionButton.activated()
        contentItem: Text {
            id: actionText
            text: "[" + actionButton.label + "]"
            font.family: Theme.Style.rasterFont
            font.pixelSize: root.cell
            renderType: Text.NativeRendering
            color: actionButton.hovered ? root.theme.accent : root.theme.textSecondary
        }
    }
}
