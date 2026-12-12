import QtQuick
import "../../../lib" as Theme
import "../../common" as Common

Item {
    id: ghost

    property var app: null
    property var iconResolver
    property var theme
    property var typo

    width: 88
    height: 98
    rotation: -3
    scale: 1.06
    transformOrigin: Item.Center

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 10
        radius: Theme.Style.radius(15)
        color: Qt.rgba(0, 0, 0, 0.45)
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.Style.radius(15)
        color: Qt.rgba(1, 1, 1, 0.12)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.18)

        Column {
            anchors.centerIn: parent
            spacing: 8

            Image {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 40
                height: 40
                fillMode: Image.PreserveAspectFit
                smooth: true
                sourceSize: Qt.size(96, 96)
                // Raster style: app icons are ink of the palette's hue (components/common/RasterTint.qml).
                layer.enabled: Theme.Style.raster && !!ghost.theme
                layer.effect: Common.RasterTint { theme: ghost.theme }
                source: {
                    if (!ghost.app || !ghost.app.icon) return ""
                    let paths = ghost.iconResolver.resolveIconPath(ghost.app.icon)
                    return paths && paths.length > 0 ? "file://" + paths[0] : ""
                }
            }

            Text {
                width: 76
                text: ghost.app ? ghost.app.name : ""
                textFormat: Text.PlainText
                color: ghost.theme ? ghost.theme.textPrimary : Qt.rgba(0.92, 0.92, 0.96, 0.90)
                font.pixelSize: ghost.typo ? ghost.typo.sizeSmall : 11
                font.family: ghost.typo ? ghost.typo.fontFamily : Theme.Style.font
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
        }
    }
}
