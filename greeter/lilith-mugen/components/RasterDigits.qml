pragma ComponentBehavior: Bound

import QtQuick

// Block digits on a 3x5 grid, as tty-clock draws them: a copy of the shell's
// components/common/RasterDigits.qml (same glyphs, cell and aspect), with cell transitions. When
// the text changes, cells that go dark leave at once and the new ones light 60-120 ms later in
// a scattered order; lightUp() lights every cell that way. Only digits and ':' are drawn.
Item {
    id: root

    property GreeterMotion motion: null
    property string text: "00:00"
    // Height of one cell in pixels; a glyph is 3 cells wide and 5 tall.
    property real cell: 12
    // Width / height of a cell: terminal characters are taller than wide.
    property real aspect: 0.65
    readonly property real cellWidth: Math.max(1, Math.round(cell * aspect))
    property real gap: 0
    property color color: "#fb373b"
    property bool animated: true

    // Rows top to bottom, three bits each (left to right).
    readonly property var glyphs: ({
        "0": [7, 5, 5, 5, 7], "1": [2, 2, 2, 2, 2], "2": [7, 1, 7, 4, 7], "3": [7, 1, 7, 1, 7],
        "4": [5, 5, 7, 1, 1], "5": [7, 4, 7, 1, 7], "6": [7, 4, 7, 5, 7], "7": [7, 1, 1, 1, 1],
        "8": [7, 5, 7, 5, 7], "9": [7, 5, 7, 1, 7]
    })

    // One entry per lit cell: column and row in cells (a separator column is one cell wide).
    readonly property var cells: run.cells
    readonly property int litCount: run.lit
    readonly property real contentWidth: {
        let w = 0
        for (let i = 0; i < text.length; i++)
            w += (text.charAt(i) === ":" ? 1 : 3) + 1
        return Math.max(0, w - 1) * cellWidth
    }

    implicitWidth: contentWidth
    implicitHeight: 5 * cell

    function layout(t: string): var {
        const out = []
        let gx = 0
        for (let i = 0; i < t.length; i++) {
            const ch = t.charAt(i)
            if (ch === ":") {
                out.push({ gx: gx, r: 1, key: gx + "," + 1 }, { gx: gx, r: 3, key: gx + "," + 3 })
                gx += 2
                continue
            }
            const rows = glyphs[ch]
            if (rows) {
                for (let r = 0; r < 5; r++) {
                    for (let c = 0; c < 3; c++) {
                        if (rows[r] & (4 >> c))
                            out.push({ gx: gx + c, r: r, key: (gx + c) + "," + r })
                    }
                }
            }
            gx += 4
        }
        return out
    }

    function rebuild(spread: int) {
        run.spread = spread
        run.before = Object.assign({}, run.litKeys)
        run.litKeys = {}
        run.lit = 0
        run.cells = layout(text)
    }

    function lightUp() {
        run.litKeys = {}
        rebuild(300)
    }

    onTextChanged: rebuild(60)
    Component.onCompleted: rebuild(60)

    QtObject {
        id: run

        property var cells: []
        property var before: ({})
        property var litKeys: ({})
        property int lit: 0
        property int spread: 60
    }

    Repeater {
        model: run.cells

        Rectangle {
            id: square

            required property var modelData
            property bool lit: false

            function light() {
                lit = true
                run.litKeys[modelData.key] = true
                run.lit += 1
            }

            x: modelData.gx * root.cellWidth
            y: modelData.r * root.cell
            width: root.cellWidth - root.gap
            height: root.cell - root.gap
            color: root.color
            antialiasing: false
            visible: lit

            Timer {
                id: wait

                onTriggered: square.light()
            }

            Component.onCompleted: {
                if (!root.animated || !root.motion || root.motion.reduced || run.before[modelData.key]) {
                    light()
                    return
                }
                let h = 7
                for (const ch of modelData.key)
                    h = (h * 31 + ch.charCodeAt(0)) % 997
                wait.interval = Math.max(1, root.motion.dur(60 + Math.round(h / 997 * run.spread)))
                wait.start()
            }
        }
    }
}
