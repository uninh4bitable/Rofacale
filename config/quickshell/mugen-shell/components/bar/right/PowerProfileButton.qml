import QtQuick
import Quickshell.Services.UPower
import "../../common" as Common

Common.PixelButton {
    required property var batteryManager
    readonly property bool performance: PowerProfiles.profile === PowerProfile.Performance
    readonly property bool saver: PowerProfiles.profile === PowerProfile.PowerSaver

    visible: batteryManager.present
    Accessible.name: qsTr("Power profile")
    Accessible.description: performance ? qsTr("Performance") : saver ? qsTr("Power saver") : qsTr("Balanced")
    onClicked: modeManager.switchMode("power-profile")

    sprite: performance ? [
        "......###..",
        ".....###...",
        "....###....",
        "...####....",
        "..########.",
        ".########..",
        "....####...",
        "....###....",
        "...###.....",
        "...##......",
        "..#........"
    ] : saver ? [
        ".........#.",
        "......####.",
        "...#######.",
        "..######.#.",
        ".######.##.",
        ".#####.###.",
        ".####.####.",
        ".###.####..",
        "..#.###....",
        ".##........",
        "#.........."
    ] : [
        "...#####...",
        "..#..####..",
        ".#...#####.",
        "#....######",
        "#....######",
        "#....######",
        "#....######",
        "#....######",
        ".#...#####.",
        "..#..####..",
        "...#####..."
    ]
}
