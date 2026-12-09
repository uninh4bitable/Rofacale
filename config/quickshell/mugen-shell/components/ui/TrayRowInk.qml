import QtQuick
import "../../lib" as Theme

Rectangle {
    id: highlight
    required property Item targetRow
    readonly property bool activeRow: !!targetRow && targetRow.enabled
    z: 0 // ListView delegates paint at z = 1.
    color: "#800e28"
    opacity: activeRow ? targetRow.opacity : 0
    visible: opacity > 0

    // Keep the last position while fading out over a gap or disabled row.
    Binding {
        target: highlight
        property: "y"
        value: highlight.targetRow ? highlight.targetRow.y : 0
        when: highlight.activeRow
        restoreMode: Binding.RestoreNone
    }
    Behavior on y {
        enabled: highlight.visible && !Theme.Motion.reduced
        SmoothedAnimation { duration: Theme.Motion.dur(210); velocity: -1 }
    }
    Behavior on opacity {
        NumberAnimation { duration: Theme.Motion.reduced ? 0 : Theme.Motion.dur(120) }
    }
}
