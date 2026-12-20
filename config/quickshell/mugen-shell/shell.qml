//@ pragma UseQApplication
//@ pragma Env QSG_DISTANCEFIELD_ANTIALIASING=gray
// Greyscale text AA, as the desktop asks (font-antialiasing 'grayscale'). Unset, Qt picks subpixel
// whenever the portal is up when the process starts, so the same text changed look across restarts.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications as NS
import "./windows" as Windows

ShellRoot {
    id: root

    Windows.Bar {
        id: barWindow
        // screen is resolved in Bar.qml: it needs SettingsManager, which lives inside the bar window.
        caffeineState: caffeineStore
    }

    // Caffeine across hot reloads of this process (IdleInhibitorManager). It lives here because
    // windows nested in the bar are outside Quickshell's reload tree: their own persistent state
    // would start empty, and giving such a window a reloadableId crashes the reload.
    PersistentProperties {
        id: caffeineStore
        reloadableId: "caffeine"
        property bool enabled: false
    }

    Connections {
        target: Quickshell

        function onReloadCompleted() {
            Quickshell.inhibitReloadPopup()
        }

        function onReloadFailed(errorString) {
            reloadState.error = errorString
            Quickshell.inhibitReloadPopup()
        }
    }

    // Reload control for deploy.sh and rollback.sh (docs/DEPLOYMENT.md). Quickshell reloads on the
    // first changed file and misses files written while that load runs, so a multi-file deploy could
    // run a mix of old and new files. The tools hold file watching while they write the set, then ask
    // for one reload, and confirm it by the generation. Only Quickshell types here: an older shell
    // that loads this file next to not-yet-written ones must still get a working handler.
    PersistentProperties {
        id: reloadState
        reloadableId: "mugenReloadState"
        // Successful loads of this process; a failed reload keeps the running one and its count.
        property int generation: 0
        property string error: ""
        onLoaded: {
            generation += 1
            error = ""
        }
    }

    Timer {
        id: holdExpiry
        // A tool that dies between hold and reload must not leave watching off; the running files
        // stay loaded, the next change on disk reloads as before.
        interval: 120000
        onTriggered: Quickshell.watchFiles = true
    }

    IpcHandler {
        target: "shell"

        function hold(): string {
            Quickshell.watchFiles = false
            holdExpiry.restart()
            return String(reloadState.generation)
        }

        // Watch again without reloading: what was written while held stays unloaded.
        function release(): void {
            holdExpiry.stop()
            Quickshell.watchFiles = true
        }

        function reload(): string {
            holdExpiry.stop()
            Quickshell.watchFiles = true
            Quickshell.reload(false)
            return String(reloadState.generation)
        }

        function status(): string {
            return JSON.stringify({
                generation: reloadState.generation,
                error: reloadState.error,
                watching: Quickshell.watchFiles,
                pid: Quickshell.processId
            })
        }
    }

    NS.NotificationServer {
        id: notifySrv

        bodySupported: true
        bodyMarkupSupported: false
        bodyHyperlinksSupported: false
        bodyImagesSupported: false
        actionsSupported: true
        actionIconsSupported: false
        imageSupported: true
        persistenceSupported: true
        // The screen recorder's hints; Quickshell drops any hint not listed here.
        extraHints: ["x-mugen-quiet", "x-mugen-open"]
    }

    Connections {
        target: notifySrv

        function onNotification(n) {
            if (!n.summary && !n.body) {
                return
            }
            // Untracked, the object is freed as soon as this returns, taking its actions with it.
            n.tracked = true
            barWindow.notificationManager.addNotification(n)
        }
    }
}
