import QtQuick

// The lock's grid (LockSurface.qml), compacted: square units sized by the face height with the
// lock's bar margin, cell and gutters (the unit is sized for four rows, as in the lock), but only
// the greeter's columns, two rows tall and centred, so the ASCII field stays in view.
QtObject {
    property real width
    property real height
    property var colUnits: [2, 2, 1]
    property int rows: 2
    readonly property int rowCount: 4

    readonly property real margin: Math.round(6 * Math.max(width, 1920 * 0.85) / 1920)
    readonly property real faceW: width - margin * 2
    readonly property real faceH: height - margin * 2
    readonly property int unitCount: colUnits.reduce((sum, u) => sum + u, 0)
    readonly property real naturalCellH: faceH * (1 - 0.172 * 2 - 0.012 * (rowCount - 1)) / rowCount
    readonly property real fitScale: Math.min(1, faceW * 0.92
        / (naturalCellH * unitCount + faceH * 0.012 * (colUnits.length - 1)))
    readonly property real cellH: naturalCellH * fitScale
    readonly property real gutterY: faceH * 0.012 * fitScale
    // A narrow face collapses the width-derived gap, so a fitted grid spaces columns like rows.
    readonly property real gutterX: fitScale < 1 ? gutterY : faceW * 0.007
    readonly property real gridW: cellH * unitCount + gutterX * (colUnits.length - 1)
    readonly property real gridH: cellH * rows + gutterY * (rows - 1)
    readonly property real left: margin + (faceW - gridW) / 2
    readonly property real top: margin + (faceH - gridH) / 2

    function colLeft(c: int): real {
        let x = left
        for (let i = 0; i < c; i++)
            x += colUnits[i] * cellH + gutterX
        return x
    }

    function colSpan(c: int, span: int): real {
        let units = 0
        for (let i = c; i < c + span; i++)
            units += colUnits[i]
        return units * cellH + gutterX * (span - 1)
    }

    function rowTop(r: int): real {
        return top + r * (cellH + gutterY)
    }

    function rowSpan(span: int): real {
        return cellH * span + gutterY * (span - 1)
    }
}
