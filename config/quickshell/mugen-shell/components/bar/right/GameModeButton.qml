import QtQuick
import Quickshell
import Quickshell.Io
import "../../common" as Common
import "../../../lib" as Theme

Common.PixelButton {
    lit: Theme.Motion.gameMode
    Accessible.name: qsTr("Game Mode")
    Accessible.checkable: true
    Accessible.checked: lit

    sprite: lit ? [
        "..#######..",
        ".#########.",
        ".##.####.#.",
        "##...######",
        "###.###.###",
        "###########",
        "###.....###",
        "##.......##"
    ] : [
        "..#######..",
        ".#.......#.",
        ".#.#...#.#.",
        "#.###.....#",
        "#..#..#...#",
        "#..#####..#",
        "#.#.....#.#",
        "##.......##"
    ]

    onClicked: if (!toggle.running) toggle.running = true

    Process {
        id: toggle
        command: ["bash", Quickshell.shellDir + "/scripts/game-mode.sh"]
        onExited: Theme.Motion.gameModeFile.reload()
    }
}
