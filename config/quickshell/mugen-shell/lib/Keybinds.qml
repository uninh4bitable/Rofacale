pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: keybinds

    // Hyprland: written by system/hypr/configs/keybinds.lua on every (re)load. Lilith compiles its
    // keys in (compositor/lilith/config/config_keys.h); this list mirrors that file.
    readonly property string exportFile: Lilith.active
        ? Quickshell.shellDir + "/assets/keybinds/lilith.json"
        : Paths.stateDir + "/keybinds.json"

    property var rows: []

    function _parse() {
        try {
            const parsed = JSON.parse(String(watcher.text()))
            rows = Array.isArray(parsed) ? parsed : []
        } catch (e) {
            console.warn("Keybinds: failed to parse", exportFile, e)
        }
    }

    property FileView watcher: FileView {
        path: keybinds.exportFile
        watchChanges: true
        printErrors: false

        onFileChanged: keybinds.watcher.reload()
        onLoaded: keybinds._parse()
        onLoadFailed: keybinds.rows = []
    }
}
