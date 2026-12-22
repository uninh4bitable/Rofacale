import QtQuick
import "../../common" as Common
import "../../../lib" as Theme

Common.PixelButton {
    id: root

    readonly property var engine: Theme.DisplayBackend
    readonly property bool online: engine.online
    readonly property bool night: online && engine.nightActive
    readonly property bool scheduled: online && engine.mode === "auto"

    lit: night
    Accessible.name: qsTr("Night Light")
    Accessible.description: !online ? qsTr("Display engine offline")
        : (engine.mode === "off" ? qsTr("Off") : night ? qsTr("On, %1 K").arg(Math.round(engine.nightKelvin)) : qsTr("Waiting for the evening"))
        + (scheduled ? qsTr(", automatic") : "")

    sprite: night ? [
        "....##.....",
        "..###...#..",
        ".###...###.",
        ".###....#..",
        "###........",
        "####.......",
        "####.....#.",
        ".####...###",
        ".#########.",
        "..#######..",
        "....###...."
    ] : [
        ".....#.....",
        ".#...#...#.",
        "..#.....#..",
        "....###....",
        "...#...#...",
        "##.#...#.##",
        "...#...#...",
        "....###....",
        "..#.....#..",
        ".#...#...#.",
        ".....#....."
    ]

    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: root.engine.toggle()
    }

    // One notch (120) is 5 %; touchpads send small deltas, so they accumulate to whole notches.
    property real _wheel: 0
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            if (!root.online)
                return
            root._wheel += event.angleDelta.y
            const notches = root._wheel > 0 ? Math.floor(root._wheel / 120) : Math.ceil(root._wheel / 120)
            if (notches === 0)
                return
            root._wheel -= notches * 120
            const v = Math.round(Math.max(0, Math.min(1, root.engine.intensity + 0.05 * notches)) * 100) / 100
            if (v !== root.engine.intensity)
                root.engine.commit({ nightLight: { intensity: v } })
        }
    }

    onClicked: modeManager.switchMode("display")
}
