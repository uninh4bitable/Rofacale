import QtQuick
import QtQuick.Shapes

// One filled path per sprite. Join horizontal runs so even adjacent pixels
// share an edge, and only rebuild geometry when the sprite changes.
Shape {
    id: glyph

    required property list<string> rows
    required property color color
    property int dot: 2

    implicitWidth: rows.length ? rows[0].length * dot : 0
    implicitHeight: rows.length * dot
    Accessible.ignored: true

    ShapePath {
        strokeColor: "transparent"
        fillColor: glyph.color
        PathSvg {
            path: {
                const d = glyph.dot
                let commands = ""
                for (let y = 0; y < glyph.rows.length; ++y) {
                    const row = glyph.rows[y]
                    for (let x = 0; x < row.length;) {
                        const start = x++
                        if (row[start] !== "#") continue
                        while (row[x] === "#") ++x
                        commands += "M" + start * d + " " + y * d + "H" + x * d
                            + "v" + d + "H" + start * d + "Z"
                    }
                }
                return commands
            }
        }
    }
}
