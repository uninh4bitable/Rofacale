import QtQuick
import "../../lib" as Theme

// Block digits on a 3x5 grid, the way tty-clock draws them in the reference session: each lit
// cell is one square, so the clock stays crisp at any size. Only digits, ':' and ' ' are drawn;
// other characters leave a blank cell. Rebuilt only when `text` changes.
Item {
    id: root

    property string text: "00:00"
    // Height of one cell in pixels; the whole glyph is 3 cells wide and 5 tall.
    property real cell: 12
    // Width / height of a cell. tty-clock paints a cell with terminal characters, which are
    // taller than wide, and so do the reference clocks.
    property real aspect: 0.65
    readonly property real cellWidth: Math.max(1, Math.round(cell * aspect))
    // Space left between lit cells. tty-clock, and the reference clock, draw solid segments.
    property real gap: 0
    property color color: "#fb373b"
    // Space between glyphs; a separator column is one cell wide.
    property real spacing: cellWidth

    // Rows top to bottom, three bits each (left to right).
    readonly property var glyphs: ({
        "0": [7, 5, 5, 5, 7], "1": [2, 2, 2, 2, 2], "2": [7, 1, 7, 4, 7], "3": [7, 1, 7, 1, 7],
        "4": [5, 5, 7, 1, 1], "5": [7, 4, 7, 1, 7], "6": [7, 4, 7, 5, 7], "7": [7, 1, 1, 1, 1],
        "8": [7, 5, 7, 5, 7], "9": [7, 5, 7, 1, 7]
    })

    // One entry per lit cell: {x, y} in pixels.
    readonly property var cells: {
        const out = []
        let x = 0
        for (let i = 0; i < root.text.length; i++) {
            const ch = root.text.charAt(i)
            if (ch === ":") {
                out.push({ x: x, y: root.cell }, { x: x, y: root.cell * 3 })
                x += root.cellWidth + root.spacing
                continue
            }
            const rows = root.glyphs[ch]
            if (rows) {
                for (let r = 0; r < 5; r++)
                    for (let c = 0; c < 3; c++)
                        if (rows[r] & (4 >> c)) out.push({ x: x + c * root.cellWidth, y: r * root.cell })
            }
            x += 3 * root.cellWidth + root.spacing
        }
        return out
    }
    readonly property real contentWidth: {
        let w = 0
        for (let i = 0; i < root.text.length; i++)
            w += (root.text.charAt(i) === ":" ? root.cellWidth : 3 * root.cellWidth) + root.spacing
        return Math.max(0, w - root.spacing)
    }

    implicitWidth: contentWidth
    implicitHeight: 5 * cell

    Repeater {
        model: root.cells
        Rectangle {
            required property var modelData
            x: modelData.x
            y: modelData.y
            width: root.cellWidth - root.gap
            height: root.cell - root.gap
            color: root.color
            antialiasing: false
        }
    }
}
