pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Canvas bookmarks: nine saved camera positions on Lilith's one canvas (docs/LILITH.md).
// lilithctl is the only writer of the file (atomic, validated) and announces each write through
// the compositor ({"event":"bookmarks"}); this side re-reads the file then, so Super+Shift+N from
// the keyboard and the bar's menu always show the same slots.
// Travel also goes through lilithctl: it reads the file as written this instant (never a cache a
// reload behind) and falls back to the focused output when the saved one is gone.
QtObject {
    id: root

    readonly property bool active: Lilith.active
    readonly property string path: {
        let xdg = Quickshell.env("XDG_STATE_HOME")
        if (!xdg || xdg === "") xdg = Quickshell.env("HOME") + "/.local/state"
        return xdg + "/lilith/bookmarks.json"
    }

    // Index 0..8 for slots 1..9; null where the slot is empty.
    property var slots: [null, null, null, null, null, null, null, null, null]
    readonly property int count: slots.filter(m => m !== null).length

    // A slot was saved, from the keyboard or the menu (the bar flashes it).
    signal saved(int slot)

    function mark(slot) {
        return slot >= 1 && slot <= 9 ? root.slots[slot - 1] : null
    }

    // The same schema lilithctl accepts (native/lilithctl/src/bookmarks.rs): typed, no coercion,
    // so an entry it would skip is skipped here too and the two never disagree about a slot.
    function _valid(m) {
        const num = v => typeof v === "number" && Number.isFinite(v)
        const dim = v => Number.isInteger(v) && v > 0
        return m !== null && typeof m === "object" && !Array.isArray(m)
            && Number.isInteger(m.slot) && m.slot >= 1 && m.slot <= 9
            && num(m.x) && num(m.y) && num(m.zoom) && m.zoom > 0
            && typeof m.name === "string" && typeof m.saved === "string"
            && typeof m.output === "string" && m.output !== "" && !/[\r\n\0]/.test(m.output)
            && dim(m.width) && dim(m.height)
    }

    function _parse(text) {
        const next = [null, null, null, null, null, null, null, null, null]
        let doc = null
        try {
            doc = JSON.parse(text)
        } catch (e) {
            return next
        }
        if (!doc || doc.version !== 1 || !Array.isArray(doc.marks)) return next
        for (const m of doc.marks) {
            if (!root._valid(m)) continue
            next[m.slot - 1] = {
                slot: m.slot, name: m.name, x: m.x, y: m.y, zoom: m.zoom,
                output: m.output, saved: m.saved
            }
        }
        return next
    }

    // Slots saved since the last read: announced once the file shows them, not before.
    property var _pendingSaved: []
    function _load(text) {
        root.slots = root._parse(text)
        const pending = root._pendingSaved
        root._pendingSaved = []
        for (const slot of pending)
            if (root.mark(slot)) root.saved(slot)
    }

    function _ctl(args) {
        Quickshell.execDetached(["lilithctl", "mark"].concat(args))
    }

    function go(slot) {
        if (!root.mark(slot)) return false
        root._ctl(["go", String(slot)])
        return true
    }
    function save(slot, name) {
        root._ctl(name !== undefined && name !== "" ? ["save", String(slot), name] : ["save", String(slot)])
    }
    function remove(slot) { root._ctl(["delete", String(slot)]) }
    function rename(slot, name) { root._ctl(["rename", String(slot), name]) }
    // First free slot, or 0 when all nine are taken.
    function firstFree() {
        for (let i = 0; i < 9; i++)
            if (!root.slots[i]) return i + 1
        return 0
    }

    property Connections _relay: Connections {
        target: Lilith
        function onBookmarksChanged(action, slot) {
            if (action === "save" && slot >= 1 && slot <= 9 && root._pendingSaved.indexOf(slot) < 0)
                root._pendingSaved = root._pendingSaved.concat([slot])
            root.file.reload()
        }
        // Events sent while the socket was down are lost; the file is not.
        function onConnectedChanged() {
            if (Lilith.connected) root.file.reload()
        }
    }

    property FileView file: FileView {
        path: root.active ? root.path : ""
        printErrors: false
        onLoaded: root._load(text())
        // A missing file is the normal state before the first save; an emptied one clears the slots.
        onLoadFailed: root._load("")
    }
}
