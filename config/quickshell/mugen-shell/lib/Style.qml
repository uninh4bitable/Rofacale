pragma Singleton
import QtQuick

QtObject {
    readonly property bool raster: true
    readonly property string rasterFont: "Gallant Raster Term"
    readonly property string font: rasterFont
    readonly property string codeFont: rasterFont

    // Gallant is drawn on a 12x22 cell (unitsPerEm 22): 22 px and its multiples land every stem
    // on a pixel; smaller sizes are still legible but soft, as in the reference terminal.
    readonly property int rasterCell: 22
    // Running text in menus: the size foot draws Gallant at in this session (13 pt, 17 px at
    // 96 dpi). The full cell made a tray menu of a dozen rows tower over the bar.
    readonly property int rasterText: 17

    // Corner radius: raster corners are square.
    function radius(px) { return 0 }
    readonly property int rule: 1
}
