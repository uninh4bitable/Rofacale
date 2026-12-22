import QtQuick
import "../../common" as Common

Common.PixelButton {
    required property var recorder
    readonly property bool recording: recorder.state === "recording"
    readonly property bool paused: recorder.state === "paused"
    readonly property bool busy: recorder.state === "starting" || recorder.state === "finalizing"

    lit: recording || paused || busy
    ink: recording ? theme.rasterUrgent : theme.textPrimary
    Accessible.name: qsTr("Screen recorder")
    Accessible.description: recorder.state
    onClicked: modeManager.switchMode("screen-recorder")

    sprite: paused ? [
        ".###...###.",
        ".###...###.",
        ".###...###.",
        ".###...###.",
        ".###...###.",
        ".###...###.",
        ".###...###.",
        ".###...###.",
        ".###...###."
    ] : busy ? [
        ".#########.",
        "..#.....#..",
        "..#######..",
        "...#####...",
        "....###....",
        ".....#.....",
        "....#.#....",
        "...#...#...",
        "..#..#..#..",
        "..#.###.#..",
        ".#########."
    ] : recording ? [
        "...#####...",
        "..#######..",
        ".#########.",
        "###########",
        "###########",
        "###########",
        "###########",
        "###########",
        ".#########.",
        "..#######..",
        "...#####..."
    ] : [
        "...#####...",
        "..#.....#..",
        ".#.......#.",
        "#...###...#",
        "#..#####..#",
        "#..#####..#",
        "#..#####..#",
        "#...###...#",
        ".#.......#.",
        "..#.....#..",
        "...#####..."
    ]
}
