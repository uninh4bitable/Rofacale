import QtQuick
import QtQuick.Window

// The login theme with stand-ins for SDDM, for scripts/greeter/preview.sh: it plays a fixed script
// (intro, rest, typing, a failed and a granted login), saves a frame at each step and counts the
// frames drawn in 3 s at rest, then quits.
//   qml Preview.qml -- <theme-dir> <data-dir> <out-dir>
// <theme-dir> is the theme as installed (with fonts/), <data-dir> what the shell's export writes
// (theme.conf.user, levels.png, glyphs.png, raster.png). Reading needs QML_XHR_ALLOW_FILE_READ=1,
// writing frames.txt QML_XHR_ALLOW_FILE_WRITE=1.
Window {
    id: win

    readonly property var args: {
        const a = Qt.application.arguments
        const i = a.indexOf("--")
        return i >= 0 ? a.slice(i + 1) : []
    }
    readonly property string themeDir: args.length > 0 ? args[0] : ""
    readonly property string dataDir: args.length > 1 ? args[1] : ""
    readonly property string outDir: args.length > 2 ? args[2] : ""
    readonly property var greeter: loader.item
    property var conf: null
    property bool counting: false
    property int frames: 0
    property real start: 0
    property int next: 0

    // ms after the greeter appears, a frame to save, an action before it. The frames at rest are
    // counted before anything is typed: after a granted login the screen is empty.
    readonly property var script: [
        [200, "intro-0200", ""], [600, "intro-0600", ""], [1000, "intro-1000", ""],
        [2000, "rest", "mask"], [2500, "", "count"], [5500, "", "stop-count"],
        [6000, "", "type"], [6040, "", "type"], [6080, "", "type"], [6200, "typing", ""],
        [6600, "", "fail"], [6700, "error-0100", ""],
        [7600, "", "type"], [7640, "", "type"], [7680, "", "type"],
        [8000, "", "grant"], [8120, "granted", ""], [8800, "", "quit"]
    ]

    width: 1920
    height: 1080
    visible: true
    flags: Qt.FramelessWindowHint
    color: "black"

    onFrameSwapped: if (counting) frames++

    QtObject {
        id: mockProxy

        property bool canSuspend: true
        property bool canReboot: true
        property bool canPowerOff: true

        signal loginFailed()
        signal loginSucceeded()
        signal informationMessage(string message)

        function login(user, password, session) {
            console.info("preview: login", user, session)
        }
    }

    ListModel {
        id: mockUsers

        property int lastIndex: 0
        property string lastUser: "user"

        ListElement { name: "user" }
    }

    ListModel {
        id: mockSessions

        property int lastIndex: 0

        ListElement { name: "Lilith Birthday" }
    }

    QtObject {
        id: mockKbd

        property bool capsLock: false
        property int currentLayout: 0
        property var layouts: [{ shortName: "us" }]
    }

    // The theme's Greeter.qml from <theme-dir>, loaded once the settings are read. A fixed size:
    // the frames must line up with raster.png whatever the compositor does with the window.
    Loader {
        id: loader
    }

    Timer {
        interval: 10
        repeat: true
        running: loader.status === Loader.Ready
        onTriggered: {
            const g = win.greeter
            if (win.start === 0)
                win.start = Date.now()
            const now = Date.now() - win.start
            while (win.next < win.script.length && now >= win.script[win.next][0]) {
                const [, name, act] = win.script[win.next++]
                win.act(g, act)
                if (name)
                    g.grabToImage(r => r.saveToFile(win.outDir + "/" + name + ".png"))
                if (name || act)
                    console.info("preview:", now, name || act, "phase", g.phase, "status", g.login.status)
            }
        }
    }

    // Gives up when the script stalls.
    Timer {
        interval: 20000
        running: true
        onTriggered: {
            console.warn("preview: timed out")
            Qt.exit(1)
        }
    }

    function act(g, what) {
        if (what === "type") {
            const entry = g.children.find(c => c.objectName === "password")
            entry.text = entry.text + "x"
        } else if (what === "fail") {
            g.login.submit()
            mockProxy.loginFailed()
        } else if (what === "grant") {
            g.login.submit()
            mockProxy.loginSucceeded()
        } else if (what === "mask") {
            // What covers the field at rest (the boxes and the strip), for the comparison with
            // raster.png outside them; 2 px of margin for the rules.
            const board = g.children.find(c => Array.from(c.children).some(k => k.objectName === "terminal"))
            const items = Array.from(board.children).filter(k => k.visible && !k.objectName.startsWith("cyber"))
            items.push(g.children.find(c => c.objectName === "strip"))
            for (const k of items) {
                const r = k.mapToItem(g, 0, 0, k.width, k.height)
                console.info("preview: mask", Math.floor(r.x) - 2, Math.floor(r.y) - 2,
                             Math.ceil(r.width) + 4, Math.ceil(r.height) + 4)
            }
        } else if (what === "count") {
            win.frames = 0
            win.counting = true
        } else if (what === "stop-count") {
            win.counting = false
            console.info("preview: frames", win.frames)
        } else if (what === "quit") {
            const xhr = new XMLHttpRequest()
            xhr.onreadystatechange = () => {
                if (xhr.readyState === XMLHttpRequest.DONE)
                    Qt.quit()
            }
            xhr.open("PUT", "file://" + win.outDir + "/frames.txt")
            xhr.send(win.frames + "\n")
        }
    }

    Component.onCompleted: {
        if (!themeDir || !dataDir || !outDir) {
            console.warn("usage: qml Preview.qml -- <theme-dir> <data-dir> <out-dir>")
            Qt.exit(2)
            return
        }
        const xhr = new XMLHttpRequest()
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            const map = {}
            for (const line of xhr.responseText.split("\n")) {
                const eq = line.indexOf("=")
                if (eq > 0 && line[0] !== ";" && line[0] !== "[")
                    map[line.slice(0, eq)] = line.slice(eq + 1)
            }
            if (Object.keys(map).length === 0)
                console.warn("preview: no settings in", dataDir, "(the fallback palette)")
            win.conf = map
            loader.setSource("file://" + themeDir + "/Greeter.qml", {
                width: 1920, height: 1080, proxy: mockProxy, users: mockUsers,
                sessions: mockSessions, kbd: mockKbd, hostName: "lilith",
                dataDir: "file://" + dataDir + "/", cfg: { stringValue: key => map[key] ?? "" }
            })
        }
        xhr.open("GET", "file://" + dataDir + "/theme.conf.user")
        xhr.send()
    }
}
