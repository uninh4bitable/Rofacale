import QtQuick

// layer.effect that redraws an item (an app icon) in the raster palette; see raster-icon.frag.
// Only set it with `layer.enabled: Theme.Style.raster`: glass keeps icons in full colour.
// `theme` is the shell's Colors instance (not a singleton), passed down like everywhere else.
ShaderEffect {
    required property var theme
    property color deep: theme.rasterDeep
    property color mid: theme.rasterSecondary
    property color accent: theme.rasterAccent
    property real levels: 4
    fragmentShader: Qt.resolvedUrl("../../assets/shaders/raster-icon.frag.qsb")
}
