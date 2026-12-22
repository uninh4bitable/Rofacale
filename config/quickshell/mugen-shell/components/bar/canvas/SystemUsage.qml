pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import "../../common" as Common
import "../../../lib" as Theme

Row {
    id: root

    required property var theme
    required property bool sampling
    readonly property bool active: visible && sampling
    spacing: 10
    Layout.alignment: Qt.AlignVCenter

    // procfs doesn't emit change notifications. Read both files asynchronously
    // and discard the CPU baseline across hidden intervals.
    UsageCounters { id: counters }

    FileView {
        id: cpu
        path: root.active ? "/proc/stat" : ""
        printErrors: false
        onLoaded: counters.readCpu(text())
        onLoadFailed: counters.readCpu("")
    }

    FileView {
        id: ram
        path: root.active ? "/proc/meminfo" : ""
        printErrors: false
        onLoaded: counters.readRam(text())
        onLoadFailed: counters.readRam("")
    }

    onActiveChanged: {
        if (!active) {
            counters.readCpu("")
            counters.readRam("")
        }
    }

    Timer {
        interval: 2000
        repeat: true
        running: root.active
        onTriggered: {
            cpu.reload()
            ram.reload()
        }
    }

    component Meter: Row {
        id: meter
        required property string label
        required property list<string> letters
        required property int percent

        spacing: 4
        Accessible.role: Accessible.StaticText
        Accessible.name: label + " " + value.text

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Common.PixelGlyph {
                rows: meter.letters
                color: root.theme.rasterSecondary
            }
            Row {
                spacing: 2
                Repeater {
                    model: 7
                    Rectangle {
                        required property int index
                        width: 2
                        height: 4
                        color: index < Math.round(meter.percent * 7 / 100) ? root.theme.textPrimary : root.theme.rasterDeep
                    }
                }
            }
        }

        Text {
            id: value
            text: meter.percent < 0 ? "--%" : meter.percent + "%"
            font.family: Theme.Style.rasterFont
            font.pixelSize: Theme.Style.rasterCell
            font.kerning: false
            renderType: Text.NativeRendering
            color: root.theme.textPrimary
            width: Math.ceil(reserve.advanceWidth)
            horizontalAlignment: Text.AlignHCenter
            TextMetrics {
                id: reserve
                font: value.font
                text: "100%"
            }
        }
    }

    Meter {
        percent: counters.cpuPercent
        label: "CPU"
        letters: [
            ".###.###..#.#",
            "#....#..#.#.#",
            "#....###..#.#",
            "#....#....#.#",
            ".###.#....###"
        ]
    }

    Meter {
        percent: counters.ramPercent
        label: "RAM"
        letters: [
            "##...#..#...#",
            "#.#.#.#.##.##",
            "##..###.#.#.#",
            "#.#.#.#.#...#",
            "#.#.#.#.#...#"
        ]
    }
}
