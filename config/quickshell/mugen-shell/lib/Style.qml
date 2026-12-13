pragma Singleton
import QtQuick
import Quickshell

// Visual language of the running session (docs/LILITH.md, D15). Glass is Mugen's own look and
// stays the Hyprland default; raster is the Lilith look (opaque square panels, thin red rules,
// the Gallant Raster Term bitmap face). MUGEN_STYLE=raster|glass overrides the choice.
QtObject {
    id: root

    readonly property string requested: String(Quickshell.env("MUGEN_STYLE") || "")
    readonly property bool raster: requested === "raster" || (requested !== "glass" && Lilith.active)

    readonly property string rasterFont: "Gallant Raster Term"
    readonly property string font: raster ? rasterFont : "M PLUS 2"
    readonly property string codeFont: raster ? rasterFont : "M PLUS 1 Code"

    // Gallant is drawn on a 12x22 cell (unitsPerEm 22): 22 px and its multiples land every stem
    // on a pixel; smaller sizes are still legible but soft, as in the reference terminal.
    readonly property int rasterCell: 22
    // Running text in menus: the size foot draws Gallant at in this session (13 pt, 17 px at
    // 96 dpi). The full cell made a tray menu of a dozen rows tower over the bar.
    readonly property int rasterText: 17

    // Corner radius: raster corners are square.
    function radius(px) { return raster ? 0 : px }
    // Rule width: raster panels carry a 1 px frame where glass relies on blur and shading.
    readonly property int rule: 1
}
