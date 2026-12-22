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
    // The systemd user manager outlives sessions, so LILITH_SOCKET alone can be stale after a
    // logout (a TTY login, say); XDG_CURRENT_DESKTOP is re-imported by every session.
    readonly property bool active: socketPath !== ""
        && String(Quickshell.env("XDG_CURRENT_DESKTOP") || "").indexOf("Lilith") >= 0
    readonly property bool connected: sock.connected

    property int tagCount: 9
    // Tag bitmasks of the focused output; bit n is tag n + 1.
    property int activeTags: 1
    property int occupiedTags: 0
    property int urgentTags: 0
    property real zoom: 1
    // Canvas camera of the focused output: the canvas point at the centre of its view, in canvas
    // pixels (patch 0012). Fed by the state stream and by the coalesced "camera" events.
    property string cameraOutput: ""
    property real cameraX: 0
    property real cameraY: 0
    property bool cameraMoving: false
    property bool locked: false
    // A state object has arrived. Real Wall as the request that would set it; "" = a Lilith without it.
    property bool stateKnown: false
    property string realWall: ""
    readonly property bool realWallSupported: realWall !== ""
    property bool realWallInvertible: false  // a Lilith from before the option refuses its words
    property string realWallObjects: ""  // the ones this Lilith has, with spaces between
    property var outputs: []
    property var clients: []
    property var focusedClient: null
    readonly property int activeTag: root._lowestBit(root.activeTags) + 1

    signal stateUpdated()
    // lilithctl wrote the canvas bookmark file (it replaces the file atomically, which a file
    // watch cannot follow, so the compositor relays the change to every subscriber).
    signal bookmarksChanged(string action, int slot)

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
    function home() { return root.send("home") }
    // Animated camera move (pan and zoom together); the compositor clamps the zoom.
    function cameraGoto(x, y, zoom, output) {
        if (!isFinite(x) || !isFinite(y) || !isFinite(zoom) || zoom <= 0) return false
        return root.send("camera-goto " + x + " " + y + " " + zoom + (output ? " " + output : ""))
    }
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
        const wall = state.realwall
        root.realWall = !wall ? "" : !wall.on ? "realwall off"
            : "realwall on " + wall.object + (wall.spin ? " spin" : " reactive")
                + (wall.inverted === undefined ? "" : wall.inverted ? " inverted" : " normal")
        root.realWallInvertible = !!wall && wall.inverted !== undefined
        root.realWallObjects = wall ? (wall.objects || ["ring", "planet"]).join(" ") : ""
        root.stateKnown = true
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
            // Another output's motion is not this one's: a flight elsewhere must not hold the flag.
            if ((focused.name || "") !== root.cameraOutput) root.cameraMoving = false
            root.cameraOutput = focused.name || ""
            if (typeof focused.cam_x === "number" && typeof focused.cam_y === "number")
                root._setCamera(focused.cam_x, focused.cam_y, focused.zoom, root.cameraMoving)
        }
        root.stateUpdated()
    }

    function _setCamera(x, y, zoom, moving) {
        if (isFinite(x)) root.cameraX = x
        if (isFinite(y)) root.cameraY = y
        if (isFinite(zoom) && zoom > 0) root.zoom = zoom
        root.cameraMoving = moving
    }

    function _applyCamera(msg) {
        // Only the focused output's camera is shown; another output's motion is not ours.
        if (root.cameraOutput !== "" && msg.output !== root.cameraOutput) return
        root._setCamera(Number(msg.x), Number(msg.y), Number(msg.zoom), msg.moving === true)
    }

    property Socket sock: Socket {
        path: root.socketPath
        connected: root.active
        parser: SplitParser {
            onRead: line => {
                if (line.length === 0 || line.charAt(0) !== "{") return
                try {
                    const msg = JSON.parse(line)
                    if (msg.event === "camera") root._applyCamera(msg)
                    else if (msg.event === "bookmarks") root.bookmarksChanged(String(msg.action || ""), Number(msg.slot) || 0)
                    else if (msg.event === "state") root._apply(msg)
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
