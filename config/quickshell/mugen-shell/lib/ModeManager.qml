import QtQuick
import Quickshell.Io

QtObject {
    id: manager
    
    property string currentMode: "normal"
    property var modes: ({})
    property var settingsManager

    property real screenWidth: 1920
    readonly property real baseWidth: Metrics.baseWidth
    readonly property bool scaleFloored: screenWidth / baseWidth < Metrics.minScale
    readonly property real scaleFactor: scaleFloored ? Metrics.minScale : screenWidth / baseWidth

    function scale(value) {
        return Math.round(value * scaleFactor)
    }

    // Once the scale is floored, scale(m) no longer centres a design-width panel, so derive the margin from the panel width.
    function sideMargin(value) {
        if (!scaleFloored)
            return scale(value)
        return Math.max(0, Math.round((screenWidth - scale(baseWidth - 2 * value)) / 2))
    }

    readonly property int designBarHeight: 60

    property real compactContentWidth: 0
    readonly property int compactHeight: 36
    readonly property int compactGap: 4
    // Bar text in the raster face: one Gallant cell (22 px) lands every stem on a pixel.
    readonly property int compactText: Style.rasterCell
    // Icons designed at 24 on a 60 bar come out in a 20 px box, a 16 px glyph: the cap height
    // of the bar's text.
    readonly property int compactDesignHeight: 50

    readonly property real barScaleFactor: scaleFactor * compactDesignHeight / designBarHeight

    function barScale(value) {
        return Math.round(value * barScaleFactor)
    }

    readonly property int compactSide: Math.max(0, Math.round((screenWidth - compactContentWidth) / 2))

    readonly property var normalBarSize: ({
        "height": scale(compactHeight + compactGap),
        "leftMargin": compactSide,
        "rightMargin": compactSide,
        "topMargin": 0,
        "bottomMargin": scale(compactGap)
    })
    
    property var currentBarSize: {
        if (currentMode === "normal") {
            return normalBarSize
        }
        
        var mode = modes[currentMode]
        if (mode && mode.requiredBarSize) {
            return mode.requiredBarSize
        }
        
        return normalBarSize
    }
    
    readonly property var currentModeInstance: currentMode === "normal" ? null : (modes[currentMode] || null)

    function registerMode(modeName, moduleInstance) {
        if (!modeName || !moduleInstance) {
            return
        }
        
        var newModes = Object.assign({}, modes)
        newModes[modeName] = moduleInstance
        modes = newModes
    }
    
    // Real Wall takes the wallpaper's place, and its picker with it (Bar.qml).
    property bool wallpaperPicker: true
    onWallpaperPickerChanged: if (!wallpaperPicker && isMode("wallpaper")) closeAllModes()

    function switchMode(newMode) {
        if (knownModes.indexOf(newMode) < 0) {
            console.warn("mode: refusing unknown mode " + newMode)
            return
        }
        if (newMode === "wallpaper" && !wallpaperPicker) return
        currentMode = newMode === currentMode ? "normal" : newMode
        interaction()
    }
    
    function closeAllModes() {
        currentMode = "normal"
    }
    
    function isMode(modeName) {
        return currentMode === modeName
    }

    // A notification popup is not a panel: the keyboard stays with the app under it.
    readonly property bool wantsKeyboard: currentMode !== "normal" && currentMode !== "notification-popup"

    // Bar.qml restarts the central autoCloseTimer when this fires.
    signal interaction()

    // Seed or extend app search from desktop keyboard input.
    signal launcherQueryRequested(string text, bool append)

    // Super+N on an empty canvas bookmark slot (lilithctl mark go failed); the bar flashes it.
    signal bookmarkMissing(int slot)

    function bump() {
        interaction()
    }
    
    readonly property var knownModes: [
        "normal", "bookmarks", "bluetooth", "brightness", "clipboard", "display", "launcher", "music",
        "notification", "notification-popup", "power-profile", "screenshot-gallery",
        "screenshot-menu", "screen-recorder", "recordings",
        "timer", "volume", "wallpaper", "wifi"
    ]

    function listModes() {
        return knownModes
    }
    
    // XDG_RUNTIME_DIR only: a fixed name under shared /tmp is another local user's to claim.
    property string ipcFile: Paths.runtimeDir === "" ? "" : Paths.runtimeDir + "/mugen-shell-ipc"
    // scripts/mugen-shell-ipc.sh appends here; that is how keybinds reach this manager.
    property FileView ipcWatcher: FileView {
        path: manager.ipcFile
        watchChanges: true
        printErrors: false

        onFileChanged: ipcWatcher.reload()

        // reload() is asynchronous: text() right after it still returns the previous contents.
        onLoaded: {
            const queued = String(ipcWatcher.text()).trim()
            if (queued === "") return
            // Cleared before dispatching so the resulting write finds nothing left to replay.
            ipcWatcher.setText("")
            for (const line of queued.split("\n")) {
                const command = line.trim()
                if (command) manager.handleIpcCommand(command)
            }
        }
    }

    function handleIpcCommand(command) {
        let parts = command.trim().split(" ")
        let cmd = parts[0]
        if (!cmd || cmd.length === 0) return

        function safeSwitch(modeName) {
            if (!modeName || modeName.length === 0) return
            if (modeName === "normal") {
                closeAllModes()
                return
            }
            switchMode(modeName)
        }

        // Non-toggling, unlike safeSwitch, so repeated volume-key presses don't close the panel.
        function safeOpen(modeName) {
            if (!modeName || modeName.length === 0) return
            if (modeName === "normal") {
                closeAllModes()
                return
            }
            if (isMode(modeName)) { bump(); return }
            switchMode(modeName)
        }

        switch(cmd) {
            case "launcher-query": {
                if (parts.length < 2 || (settingsManager && !settingsManager.launcherTypeToSearch)) break
                const wasOpen = isMode("launcher")
                safeOpen("launcher")
                launcherQueryRequested(parts.slice(1).join(" "), wasOpen)
                break
            }
            case "open":
                if (parts.length > 1) safeOpen(parts[1])
                break
            case "switch":
            case "toggle":
                if (parts.length > 1) safeSwitch(parts[1])
                break
            case "close":
                closeAllModes()
                break
            case "bookmark-missing": {
                const slot = parseInt(parts[1], 10)
                if (slot >= 1 && slot <= 9) bookmarkMissing(slot)
                break
            }
            default:
                safeSwitch(cmd)
                break
        }
    }
    
    Component.onDestruction: {
        Qt.createQmlObject(`
            import QtQuick
            import Quickshell.Io
            Process {
                command: ["rm", "-f", ${JSON.stringify(manager.ipcFile)}]
                running: true
            }
        `, manager)
    }
    
}
