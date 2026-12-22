import QtQuick
import "../../common" as Common

Common.PixelButton {
    required property var notificationManager
    readonly property bool muted: !notificationManager.notificationsEnabled

    lit: notificationManager.unreadCount > 0
    Accessible.name: qsTr("Notifications")
    Accessible.description: muted ? qsTr("Disabled") : qsTr("%1 unread").arg(notificationManager.unreadCount)
    onClicked: modeManager.switchMode("notification")

    sprite: muted ? [
        ".....#....#",
        "...#####.#.",
        "..#.....#..",
        "..#....#...",
        "..#...#.#..",
        "..#..#..#..",
        "..#.#...#..",
        ".#.#.....#.",
        "..#########",
        ".#.........",
        "#...###...."
    ] : lit ? [
        ".....#.....",
        "...#####...",
        "..#######..",
        "..#######..",
        "..#######..",
        "..#######..",
        "..#######..",
        ".#########.",
        "###########",
        "...........",
        "....###...."
    ] : [
        ".....#.....",
        "...#####...",
        "..#.....#..",
        "..#.....#..",
        "..#.....#..",
        "..#.....#..",
        "..#.....#..",
        ".#.......#.",
        "###########",
        "...........",
        "....###...."
    ]
}
