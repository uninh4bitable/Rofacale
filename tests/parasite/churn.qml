import QtQuick
// Asks for another cursor every 60 ms: every metamorphosis gets interrupted.
Window {
    id: root
    width: 700; height: 700; visible: true; color: "navy"
    readonly property var shapes: [Qt.ArrowCursor, Qt.PointingHandCursor, Qt.IBeamCursor, Qt.OpenHandCursor, Qt.ClosedHandCursor, Qt.WaitCursor, Qt.CrossCursor, Qt.ForbiddenCursor, Qt.SizeAllCursor, Qt.SizeVerCursor, Qt.SplitHCursor, Qt.WhatsThisCursor, Qt.BusyCursor, Qt.BlankCursor]
    property int at: 0
    MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: root.shapes[root.at] }
    Timer { interval: 60; repeat: true; running: true; onTriggered: root.at = (root.at + 1) % root.shapes.length }
}
