pragma ComponentBehavior: Bound

import QtQuick

// Sleep, reboot and power off, stacked in one box. A tile fires after a 0.7 s hold (not scaled,
// like the lock's power tiles): the fill rises while it is held and drains on release. Only what
// SDDM allows is shown. F1, F2 and F3 hold the same tiles from the keyboard (Greeter.routeKey).
RasterBox {
    id: box

    property var proxy: null
    readonly property var actions: [
        { id: "sleep", key: "F1", label: qsTr("SLEEP"), call: "suspend", can: "canSuspend", glyph: [
            "....###....", "..##.......", ".##........", ".##........", "###........", "###........",
            "###........", ".##........", ".##........", "..##.......", "....###...."] },
        { id: "reboot", key: "F2", label: qsTr("REBOOT"), call: "reboot", can: "canReboot", glyph: [
            "...####.#..", "..#....###.", ".#.....####", "#..........", "#..........", "#.........#",
            "#.........#", "#.........#", ".#.......#.", "..#.....#..", "...#####..."] },
        { id: "off", key: "F3", label: qsTr("OFF"), call: "powerOff", can: "canPowerOff", glyph: [
            ".....#.....", ".....#.....", "..#..#..#..", ".#...#...#.", "#....#....#", "#....#....#",
            "#.........#", "#.........#", ".#.......#.", "..#.....#..", "...#####..."] }
    ]
    readonly property int shownCount: actions.filter(a => !!proxy && !!proxy[a.can]).length

    signal activated(string action)

    function tile(id: string): PowerTile {
        for (let i = 0; i < tiles.count; ++i) {
            const t = tiles.itemAt(i) as PowerTile
            if (t && t.modelData.id === id)
                return t
        }
        return null
    }

    function beginHold(id: string) {
        const t = tile(id)
        if (t && t.allowed)
            t.beginHold()
    }

    function endHold(id: string) {
        const t = tile(id)
        if (t)
            t.endHold()
    }

    // With no action allowed (a policy, or SDDM's --test-mode) the column would be an empty block.
    visible: shownCount > 0

    component PowerTile: Item {
        id: tile

        required property var modelData
        required property GreeterPalette theme
        property GreeterMotion motion: null
        property string fontFamily
        property var proxy: null
        property real holdProgress: 0
        property real flash: 0
        readonly property bool allowed: !!proxy && !!proxy[modelData.can]
        readonly property bool hot: area.containsMouse || holdProgress > 0
        readonly property int unit: Math.max(1, Math.floor(Math.min(width * 0.4, height * 0.42) / 11))
        // The lock's label size (unit * 0.5 with unit = cellH * 0.18).
        readonly property int labelSize: Math.max(9, Math.round(Math.min(width * 0.09, height * 0.13)))

        signal activated(string action)

        function beginHold() {
            if (confirmAnim.running)
                return
            drainAnim.stop()
            fillAnim.duration = Math.max(1, (1 - holdProgress) * 700)
            fillAnim.start()
        }

        function endHold() {
            if (!fillAnim.running)
                return
            fillAnim.stop()
            drainAnim.start()
        }

        function dur(ms: int): int {
            return motion ? motion.dur(ms) : ms
        }

        objectName: "power-" + modelData.id
        visible: allowed
        Accessible.role: Accessible.Button
        Accessible.name: modelData.label

        Rectangle {
            anchors.fill: parent
            color: tile.theme.face
        }

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: Math.round(parent.height * tile.holdProgress)
            color: tile.theme.accent
            opacity: 0.32 + tile.flash * 0.4
        }

        PixelGlyph {
            id: glyph

            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round((tile.height - height - label.height - tile.unit * 2) / 2)
            rows: tile.modelData.glyph
            pixel: tile.unit
            color: tile.hot ? tile.theme.highlight : tile.theme.text
            Accessible.ignored: true
        }

        Row {
            id: label

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: glyph.bottom
            anchors.topMargin: tile.unit * 2
            spacing: Math.round(tile.unit * 1.5)

            Text {
                text: tile.modelData.key
                color: tile.theme.muted
                textFormat: Text.PlainText
                font.family: tile.fontFamily
                font.pixelSize: tile.labelSize
            }

            Text {
                text: tile.modelData.label
                color: tile.hot ? tile.theme.highlight : tile.theme.text
                textFormat: Text.PlainText
                font.family: tile.fontFamily
                font.pixelSize: tile.labelSize
            }
        }

        MouseArea {
            id: area

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: tile.beginHold()
            onReleased: tile.endHold()
            onCanceled: tile.endHold()
        }

        NumberAnimation {
            id: fillAnim

            target: tile
            property: "holdProgress"
            to: 1
            onFinished: {
                if (tile.holdProgress >= 1)
                    confirmAnim.start()
            }
        }

        NumberAnimation {
            id: drainAnim

            target: tile
            property: "holdProgress"
            to: 0
            duration: tile.dur(280)
            easing.type: Easing.OutCubic
        }

        SequentialAnimation {
            id: confirmAnim

            NumberAnimation {
                target: tile
                property: "flash"
                to: 1
                duration: tile.dur(90)
                easing.type: Easing.OutCubic
            }
            ScriptAction {
                script: {
                    tile.proxy[tile.modelData.call]()
                    tile.activated(tile.modelData.id)
                }
            }
            // Emptied here too: after sleep the tile would otherwise wake up full.
            ParallelAnimation {
                NumberAnimation {
                    target: tile
                    property: "flash"
                    to: 0
                    duration: tile.dur(420)
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    target: tile
                    property: "holdProgress"
                    to: 0
                    duration: tile.dur(520)
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    // The 1 px gaps between the tiles show the rule.
    Rectangle {
        x: 1
        y: 1
        width: box.width - 2
        height: box.height - 2
        color: box.theme.deep
    }

    Column {
        x: 1
        y: 1
        width: box.width - 2
        spacing: 1

        Repeater {
            id: tiles

            model: box.actions

            PowerTile {
                theme: box.theme
                motion: box.motion
                fontFamily: box.fontFamily
                proxy: box.proxy
                width: box.width - 2
                height: Math.floor((box.height - 2 - Math.max(0, box.shownCount - 1)) / Math.max(1, box.shownCount))
                onActivated: action => box.activated(action)
            }
        }
    }
}
