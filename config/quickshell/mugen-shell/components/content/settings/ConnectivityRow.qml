import QtQuick
import QtQuick.Layouts
import "../../ui" as UI
import "../../../lib" as Theme

Rectangle {
    id: row

    required property var theme
    property string icon: ""
    property bool active: false
    property bool hasError: false
    property string title: ""
    property string detail: ""
    default property alias trailing: trailingRow.data

    implicitHeight: 44
    color: rowHover.hovered ? row.theme.rasterFaceRaised : "transparent"

    HoverHandler { id: rowHover }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 6
        spacing: 10

        UI.SvgIcon {
            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            source: row.icon
            color: row.active
                ? row.theme.rasterAccent
                : row.theme.rasterText
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 0

            Text {
                Layout.fillWidth: true
                text: row.title
                textFormat: Text.PlainText
                color: row.theme.rasterAccent
                font.pixelSize: Theme.Style.rasterText
                font.family: Theme.Style.font
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                text: row.detail
                textFormat: Text.PlainText
                color: row.hasError
                    ? row.theme.rasterUrgent
                    : row.active
                        ? row.theme.rasterAccent
                        : row.theme.rasterText
                font.pixelSize: Theme.Style.rasterText - 2
                font.family: Theme.Style.font
                elide: Text.ElideRight
            }
        }

        RowLayout {
            id: trailingRow
            spacing: 6
        }
    }
}
