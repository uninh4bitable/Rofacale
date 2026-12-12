pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Bridge to the Lilith compositor's control socket (compositor/lilith patch 0001, docs/LILITH.md).
// One connection carries both directions: it subscribes to the JSON state stream and sends
// commands, whose "ok"/"err" replies are ignored. Inactive (and silent) outside a Lilith session.
QtObject {
    id: root

    readonly property string socketPath: Quickshell.env("LILITH_SOCKET") || ""
    // The systemd user manager outlives sessions, so LILITH_SOCKET alone can be stale in a later
    // Hyprland session; XDG_CURRENT_DESKTOP is re-imported by every session.
    readonly property bool active: socketPath !== ""
        && String(Quickshell.env("XDG_CURRENT_DESKTOP") || "").indexOf("Lilith") >= 0
    readonly property bool connected: sock.connected

    property int tagCount: 9
    // Tag bitmasks of the focused output; bit n is tag n + 1.
    property int activeTags: 1
    property int occupiedTags: 0
    property int urgentTags: 0
    property real zoom: 1
    property bool locked: false
    property var outputs: []
    property var clients: []
    property var focusedClient: null
    readonly property int activeTag: root._lowestBit(root.activeTags) + 1

    signal stateUpdated()

    function _lowestBit(mask) {
        for (let i = 0; i < 32; i++)
            if (mask & (1 << i)) return i
        return 0
    }

    function hasTag(mask, tag) {
        return (mask & (1 << (tag - 1))) !== 0
    }

    function send(line) {
        if (!sock.connected) return false
        sock.write(line + "\n")
        sock.flush()
        return true
    }

    function view(tag) { return root.send("view " + tag) }
    function moveToTag(tag) { return root.send("tag " + tag) }
    function focusApp(appId) { return root.send("focus " + appId) }
    function quit() { return root.send("quit") }
    function setWallpaper(path) { return root.send("wallpaper " + (path && path.length > 0 ? path : "none")) }
    function reloadColors() { return root.send("reload-colors") }
    // Geometry (layout pixels) for the next window to map, so it skips the spawn-region drag.
    function place(x, y, w, h) { return root.send("place " + Math.round(x) + " " + Math.round(y) + " " + Math.round(w) + " " + Math.round(h)) }

    function outputNamed(name) {
        for (const o of root.outputs)
            if (o.name === name) return o
        return null
    }

    function _apply(state) {
        const outs = Array.isArray(state.outputs) ? state.outputs : []
        let focused = outs.length > 0 ? outs[0] : null
        for (const o of outs)
            if (o.focused) focused = o
        root.tagCount = state.tagcount || 9
        root.locked = !!state.locked
        root.outputs = outs
        root.clients = Array.isArray(state.clients) ? state.clients : []
        let fc = null
        for (const c of root.clients)
            if (c.focused) fc = c
        root.focusedClient = fc
        if (focused) {
            root.activeTags = focused.active
            root.occupiedTags = focused.occupied
            root.urgentTags = focused.urgent
            root.zoom = focused.zoom
        }
        root.stateUpdated()
    }

    property Socket sock: Socket {
        path: root.socketPath
        connected: root.active
        parser: SplitParser {
            onRead: line => {
                if (line.length === 0 || line.charAt(0) !== "{") return
                try {
                    const msg = JSON.parse(line)
                    if (msg.event === "state") root._apply(msg)
                } catch (e) {
                }
            }
        }
        onConnectionStateChanged: {
            if (connected) {
                write("subscribe\n")
                flush()
            } else if (root.active) {
                reconnect.restart()
            }
        }
    }

    // The compositor outlives the shell, so a lost connection means a restart in progress.
    property Timer reconnect: Timer {
        interval: 1000
        onTriggered: if (root.active && !root.sock.connected) root.sock.connected = true
    }
}
