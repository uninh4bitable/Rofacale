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

    // The idle timers share one configuration file. Serialize writes and keep only
    // the newest value for each timer, even when changing pages during a save.
    property var pending: []
    property var lastTimers: null

    function applyNext() {
        if (writer.running || !pending.length) return
        const next = pending.shift()
        const dir = Quickshell.shellDir + "/scripts/"
        writer.command = next.kind === "lock"
            ? ["bash", dir + "lock-timer.sh", String(next.minutes)]
            : ["bash", dir + "idle-timer.sh", next.kind, String(next.minutes)]
        writer.running = true
    }

    Process {
        id: writer
        onExited: root.applyNext()
    }

    Connections {
        target: preferences
        function onSettingsChanged() {
            const timers = {
                lock: preferences.lockTimerMinutes,
                suspend: preferences.idleSuspendMinutes,
                dpms: preferences.idleDpmsMinutes
            }
            if (root.lastTimers) {
                for (const kind of Object.keys(timers)) {
                    if (timers[kind] === root.lastTimers[kind]) continue
                    root.pending = root.pending.filter(task => task.kind !== kind)
                    root.pending.push({ kind, minutes: timers[kind] })
                }
                root.applyNext()
            }
            root.lastTimers = timers
        }
    }
}
