import QtQuick
import "../../common" as Common

Common.PixelButton {
    required property var idleInhibitorManager

    lit: idleInhibitorManager.isInhibited
    Accessible.role: Accessible.CheckBox
    Accessible.name: qsTr("Keep awake")
    Accessible.checked: lit
    onClicked: idleInhibitorManager.toggle()

    sprite: lit ? [
        "...#####...",
        "..#.....#..",
        ".#..###..#.",
        "#...#.#...#",
        ".#..###..#.",
        "..#.....#..",
        "...#####..."
    ] : [
        ".#.......#.",
        "..#.....#..",
        "...#####...",
        "..#..#..#..",
        ".#...#...#."
    ]
}
