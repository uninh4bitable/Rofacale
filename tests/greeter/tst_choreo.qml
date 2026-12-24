import QtQuick
import QtTest
import "../../greeter/lilith-mugen"

// The intro, the error glitch and the exit. qmltestrunner runs on the software backend, so the
// glitch plays its fallback flicker with the shader's timing.
TestCase {
    id: test
    name: "GreeterChoreography"
    when: windowShown
    visible: true
    width: 1280
    height: 720

    QtObject {
        id: proxy

        property var calls: []
        property bool canSuspend: true
        property bool canReboot: true
        property bool canPowerOff: true

        signal loginFailed()
        signal loginSucceeded()
        signal informationMessage(string message)

        function login(user, password, session) {
            calls = calls.concat([["login", user, password, session]])
        }
    }

    ListModel {
        id: userList

        property int lastIndex: 0
        property string lastUser: "alice"

        ListElement { name: "alice" }
    }

    ListModel {
        id: sessionList

        property int lastIndex: 0

        ListElement { name: "Lilith Birthday" }
    }

    QtObject {
        id: keys

        property bool capsLock: false
        property int currentLayout: 0
        property var layouts: []
    }

    Component {
        id: greeterComponent

        Greeter {
            width: 1280
            height: 720
        }
    }

    function config(map) {
        return { stringValue: key => (key in map ? String(map[key]) : "") }
    }

    function make(map) {
        proxy.calls = []
        const g = createTemporaryObject(greeterComponent, test, { proxy: proxy, users: userList,
            sessions: sessionList, kbd: keys, cfg: config(map || {}) })
        verify(g)
        tryVerify(() => g.passwordFocused, 2000, "the password has the focus")
        return g
    }

    function submit(g) {
        keyClick("p")
        keyClick("w")
        keyClick(Qt.Key_Return)
        compare(g.login.status, "verifying")
    }

    function test_intro_plays() {
        const g = make()
        compare(g.phase, "intro")
        const terminal = findChild(g, "terminal")
        verify(!terminal.drawn)
        tryCompare(g, "phase", "ready", 3000)
        verify(terminal.drawn)
        verify(findChild(g, "strip").visible)
    }

    function test_typing_during_intro() {
        const g = make()
        compare(g.phase, "intro")
        keyClick(Qt.Key_A)
        compare(g.passwordLength, 1)
        compare(g.phase, "ready")
        verify(findChild(g, "terminal").drawn)
    }

    function test_click_skips_intro() {
        const g = make()
        mouseClick(g, 10, 10)
        compare(g.phase, "ready")
        verify(g.passwordFocused)
    }

    function test_reduced_motion_is_static() {
        const g = make({ reduceMotion: "true" })
        compare(g.phase, "ready")
        verify(findChild(g, "terminal").drawn)
        submit(g)
        proxy.loginFailed()
        verify(!findChild(g, "cyber").running)
        proxy.loginSucceeded()
        verify(!findChild(g, "cyber-close").running)
        verify(findChild(g, "cyber-close").closed)
    }

    function test_failure_plays_error_once() {
        const g = make()
        g.skipIntro()
        const cyber = findChild(g, "cyber")
        const done = []
        cyber.finished.connect(kind => done.push(kind))
        submit(g)
        proxy.loginFailed()
        verify(cyber.running)
        tryVerify(() => !cyber.running, 1000)
        compare(done, ["error"])
        verify(!cyber.closed)
    }

    function test_success_leaves() {
        const g = make()
        g.skipIntro()
        submit(g)
        proxy.loginSucceeded()
        compare(g.phase, "leaving")
        const close = findChild(g, "cyber-close")
        verify(close.running)
        tryVerify(() => close.closed, 1000)
        verify(!close.running)
    }
}
