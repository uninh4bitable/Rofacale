import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../../../lib" as Theme

// The canvas bar's clock: one line of raster text, as in the reference, instead of the glass
// bar's two-row clock and date. The date shows on hover; a click opens the timer, like the
// glass clock. SystemClock ticks only at the precision shown.
AbstractButton {
    id: root

    required property var theme
    required property var modeManager
    property var settingsManager
    // False while a fullscreen app, the lock or auto-hide covers the bar. Turning back on reads
    // the time at once, before the first frame the bar draws again.
    property bool shown: true

    readonly property bool seconds: settingsManager ? settingsManager.clockShowSeconds : false
    readonly property bool h24: settingsManager ? settingsManager.clockShow24Hour : true

    SystemClock {
        id: clock
        enabled: root.shown
        precision: root.seconds ? SystemClock.Seconds : SystemClock.Minutes
    }

    hoverEnabled: true
    padding: 0
    Layout.alignment: Qt.AlignVCenter
    Accessible.name: "Clock " + label.text

    TextMetrics {
        id: reserve
        font: label.font
        text: Theme.Format.clockTime(new Date(2000, 0, 1, 20, 0, 0), root.h24, root.seconds)
    }
    // The date shows in the same box on hover, so the box fits the longer of the two.
    TextMetrics {
        id: reserveDate
        font: label.font
        text: Qt.formatDate(new Date(2000, 11, 27), root.settingsManager ? root.settingsManager.dateFormat : "ddd M/d")
    }
    implicitWidth: Math.max(Math.ceil(reserve.advanceWidth), Math.ceil(reserveDate.advanceWidth), Math.ceil(label.implicitWidth))
    implicitHeight: label.implicitHeight

    contentItem: Text {
        id: label
        text: root.hovered
            ? Qt.formatDate(clock.date, root.settingsManager ? root.settingsManager.dateFormat : "ddd M/d")
            : Theme.Format.clockTime(clock.date, root.h24, root.seconds)
        horizontalAlignment: Text.AlignRight
        verticalAlignment: Text.AlignVCenter
        font.family: Theme.Style.rasterFont
        font.pixelSize: root.modeManager.compactText
        font.kerning: false
        renderType: Text.NativeRendering
        color: root.hovered ? root.theme.accent : root.theme.textPrimary

        Behavior on color {
            ColorAnimation { duration: Theme.Motion.fast }
        }
    }

    onClicked: modeManager.switchMode("timer")
}
