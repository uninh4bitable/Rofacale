//@ pragma UseQApplication
//@ pragma Env QSG_DISTANCEFIELD_ANTIALIASING=gray

import QtQuick
import Quickshell
import Quickshell.Io
import "./lib" as Theme
import "./components/content" as Content

ShellRoot {
    id: root

    Theme.SettingsManager { id: preferences }
    Theme.Colors { id: themeColors }

    FloatingWindow {
        visible: true
        // Compositor close must end this process so the next toggle opens a fresh window.
        onVisibleChanged: if (!visible) Qt.quit()
        title: "Mugen Settings"
        color: themeColors.rasterGround
        implicitWidth: 816
        implicitHeight: 468
        minimumSize: Qt.size(660, 396)

        Content.SettingsFloatingContent {
            id: content
            anchors.fill: parent
            theme: themeColors
            settingsManager: preferences
            initialCategory: Quickshell.env("MUGEN_SETTINGS_CATEGORY") || ""
        }
    }

    IpcHandler {
        target: "settings"
        function openCategory(category: string) { content.openCategory(category) }
    }
}
