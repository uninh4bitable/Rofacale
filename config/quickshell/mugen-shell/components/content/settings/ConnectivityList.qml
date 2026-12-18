import QtQuick
import QtQuick.Layouts
import "../../../lib" as Theme

Rectangle {
    id: well

    required property var theme
    property var model: []
    property Component rowDelegate
    property string placeholder: ""
    property int maxHeight: 180

    readonly property int count: list.count

    Layout.fillWidth: true
    implicitHeight: (list.count === 0 ? 40
        : (maxHeight > 0 ? Math.min(list.contentHeight, maxHeight) : list.contentHeight)) + 8
    color: theme.rasterFace
    border.color: theme.rasterDeep

    ListView {
        id: list
        anchors.fill: parent
        anchors.margins: 4
        spacing: 0
        model: well.model
        delegate: well.rowDelegate
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        clip: true
    }

    Text {
        anchors.centerIn: parent
        visible: list.count === 0
        text: well.placeholder
        color: well.theme.rasterText
        font.pixelSize: Theme.Style.rasterText
        font.family: Theme.Style.font
    }
}
