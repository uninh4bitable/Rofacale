import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../../../lib" as Theme

SettingRow {
    id: row

    required property real value
    required property real from
    required property real to
    property real step: 1
    property string suffix: ""
    property string zeroLabel: ""
    signal changed(real next)

    Slider {
        id: slider
        Layout.preferredWidth: 176
        Layout.minimumWidth: 98
        implicitHeight: 30
        from: row.from
        to: row.to
        value: row.value
        stepSize: row.step
        snapMode: Slider.SnapAlways
        Accessible.name: row.label
        // Drag locally. Commit once on release, including keyboard releases.
        onPressedChanged: if (!pressed && value !== row.value) row.changed(value)
        onMoved: if (!pressed && value !== row.value) row.changed(value)
        background: Rectangle {
            x: slider.leftPadding
            y: Math.round((slider.height - height) / 2)
            width: slider.availableWidth
            height: 4
            color: row.theme.rasterDeep
            Rectangle {
                width: slider.visualPosition * parent.width
                height: parent.height
                color: row.theme.rasterAccent
            }
        }
        handle: Rectangle {
            x: slider.leftPadding + Math.round(slider.visualPosition * (slider.availableWidth - width))
            y: Math.round((slider.height - height) / 2)
            implicitWidth: 12
            implicitHeight: 20
            color: row.theme.rasterAccent
            border.width: slider.visualFocus ? 3 : 0
            border.color: row.theme.rasterOnAccent
        }
    }
    Text {
        Layout.preferredWidth: 66
        horizontalAlignment: Text.AlignRight
        text: slider.value === 0 && row.zeroLabel.length ? row.zeroLabel
            : Number(slider.value.toFixed(2)) + row.suffix
        color: row.theme.rasterAccent
        font.family: Theme.Style.font
        font.pixelSize: Theme.Style.rasterText
    }
}
