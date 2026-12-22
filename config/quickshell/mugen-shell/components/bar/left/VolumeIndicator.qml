import QtQuick
import "../../common" as Common

Common.PixelButton {
    required property var audioManager

    readonly property bool silent: audioManager.isMuted || audioManager.volume === 0
    Accessible.name: qsTr("Volume")
    Accessible.description: silent ? qsTr("Muted") : qsTr("%1%").arg(Math.round(audioManager.volume))
    onClicked: modeManager.switchMode("volume")

    sprite: silent ? [
        "....#......",
        "...##......",
        "..###......",
        "#####.#...#",
        "#####..#.#.",
        "#####...#..",
        "#####..#.#.",
        "#####.#...#",
        "..###......",
        "...##......",
        "....#......"
    ] : audioManager.isHeadphone ? [
        "...#####...",
        ".##.....##.",
        ".#.......#.",
        "#.........#",
        "#.........#",
        "###.....###",
        "####...####",
        "####...####",
        "####...####",
        ".###...###.",
        "..##...##.."
    ] : audioManager.volume < 50 ? [
        ".....#.....",
        "....##.....",
        "...###.....",
        ".#####.#...",
        ".#####..#..",
        ".#####..#..",
        ".#####..#..",
        ".#####.#...",
        "...###.....",
        "....##.....",
        ".....#....."
    ] : [
        "....#......",
        "...##...#..",
        "..###....#.",
        "#####.#...#",
        "#####..#..#",
        "#####..#..#",
        "#####..#..#",
        "#####.#...#",
        "..###....#.",
        "...##...#..",
        "....#......"
    ]
}
