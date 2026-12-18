pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../../../lib" as Theme

// Settings ▸ Appearance ▸ Theme. Automatic follows the wallpaper; a named theme stays until it is
// changed here. Each tile shows its theme's ground, face, deep, accent and text as flat swatches
// (Colors.themePreview), so there are no images to make or load.
ColumnLayout {
    id: section

    required property var theme
    required property string value
    signal changed(string next)

    Layout.fillWidth: true
    spacing: 6

    SettingRow {
        theme: section.theme
        label: "Theme"
        detail: section.value === "auto" ? "Colours follow the wallpaper"
            : "Fixed: a wallpaper change keeps this theme"
    }

    // A compact grid: the catalog has a dozen and more themes. Collections (Paper) follow, each
    // under its own heading.
    GridLayout {
        Layout.fillWidth: true
        columns: 4
        columnSpacing: 6
        rowSpacing: 6
        Repeater {
            model: section.theme.themeCatalog.filter(t => !t.collection)
            delegate: Tile {}
        }
    }

    Text {
        Layout.topMargin: 4
        text: "Paper"
        textFormat: Text.PlainText
        font.family: Theme.Style.font
        font.pixelSize: Theme.Style.rasterText
        color: section.theme.rasterSecondary
    }

    GridLayout {
        Layout.fillWidth: true
        columns: 4
        columnSpacing: 6
        rowSpacing: 6
        Repeater {
            model: section.theme.themeCatalog.filter(t => t.collection === "Paper")
            delegate: Tile {}
        }
    }

    component Tile: Button {
        id: tile

        required property var modelData
        readonly property bool selected: modelData.id === section.value
        readonly property color ink: section.theme.rasterAccent
        readonly property var swatches: section.theme.themePreview(modelData.id)

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        padding: 6
        hoverEnabled: true
        font.family: Theme.Style.font
        font.pixelSize: Theme.Style.rasterText
        Accessible.name: modelData.name + (selected ? ", selected" : "")

        contentItem: ColumnLayout {
            spacing: 4
            Text {
                Layout.fillWidth: true
                text: (tile.selected ? "> " : "  ") + tile.modelData.name
                textFormat: Text.PlainText
                font: tile.font
                color: tile.selected || tile.hovered || tile.visualFocus ? tile.ink
                    : section.theme.rasterText
                elide: Text.ElideRight
            }
            // One rule round the strip, so the near-black grounds still read as swatches.
            Rectangle {
                implicitWidth: strip.implicitWidth + 2 * Theme.Style.rule
                implicitHeight: 10
                color: "transparent"
                border.width: Theme.Style.rule
                border.color: section.theme.rasterDeep
                Row {
                    id: strip
                    x: Theme.Style.rule
                    y: Theme.Style.rule
                    Repeater {
                        model: tile.swatches
                        delegate: Rectangle {
                            required property color modelData
                            width: 16
                            height: 8
                            color: modelData
                        }
                    }
                }
            }
        }
        background: Rectangle {
            color: tile.hovered ? section.theme.rasterFaceRaised : section.theme.rasterFace
            border.width: tile.selected || tile.visualFocus ? 2 : Theme.Style.rule
            border.color: tile.selected || tile.visualFocus || tile.hovered ? tile.ink
                : section.theme.rasterDeep
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        Keys.onReturnPressed: tile.click()
        Keys.onEnterPressed: tile.click()
        onClicked: if (!tile.selected) section.changed(tile.modelData.id)
    }
}
