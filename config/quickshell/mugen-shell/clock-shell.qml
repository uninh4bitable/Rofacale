// Standalone Quickshell entry for the desk clock: a normal window, so on Lilith it lives on the
// canvas (zoom, pan, inertia) like the tty-clock window of the reference session.

//@ pragma UseQApplication
//@ pragma Env QSG_DISTANCEFIELD_ANTIALIASING=gray

import QtQuick
import Quickshell
import "./lib" as Theme
import "./components/common" as Common

ShellRoot {
    id: root

    Theme.SettingsManager { id: settingsManager }
    Theme.Colors {
        id: themeColors
        settings: settingsManager
    }

    property date now: new Date()

    // Wakes once a minute, on the minute.
    Timer {
        id: tick
        running: true
        interval: 60000 - (Date.now() % 60000)
        onTriggered: {
            root.now = new Date()
            interval = 60000 - (Date.now() % 60000)
            restart()
        }
    }

    FloatingWindow {
        id: clockWindow

        visible: true
        onVisibleChanged: if (!visible) Qt.quit()
        title: "Mugen Clock"
        color: Theme.Style.raster ? themeColors.rasterFace : themeColors.popupFace
        implicitWidth: 360
        implicitHeight: 200

        Column {
            anchors.centerIn: parent
            spacing: Math.round(digits.cell * 0.9)

            Common.RasterDigits {
                id: digits
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(root.now, settingsManager.clockShow24Hour ? "HH:mm" : "hh:mm")
                // 17 cells across for HH:MM; keep the cells whole pixels.
                cell: Math.max(4, Math.floor(Math.min(clockWindow.width * 0.8 / (17 * aspect),
                                                      clockWindow.height * 0.5 / 5)))
                color: Theme.Style.raster ? themeColors.rasterAccent : themeColors.accent
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDate(root.now, "yyyy-MM-dd")
                color: themeColors.textPrimary
                font.family: Theme.Style.font
                font.pixelSize: Theme.Style.rasterCell * 0.75
            }
        }
    }
}
