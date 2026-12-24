import QtQuick
import QtTest
import "../../greeter/lilith-mugen"
import "../../greeter/lilith-mugen/components"

// The login itself, through stand-ins for SDDM's context objects: the password, users,
// sessions, the power column, caps lock. Run with the other greeter tests (tst_palette.qml).
TestCase {
    id: test
    name: "GreeterLogin"
    when: windowShown
    visible: true
    width: 1280
    height: 720

    // sddm: login() and the power calls are logged; the signals are SDDM's.
    QtObject {
        id: proxy

        property var calls: []
        property bool canSuspend: true
        property bool canReboot: true
        property bool canPowerOff: true
        property string hostName: "box"

        signal loginFailed()
        signal loginSucceeded()
        signal informationMessage(string message)

        function login(user, password, session) {
            calls = calls.concat([["login", user, password, session]])
        }
        function powerOff() { calls = calls.concat([["powerOff"]]) }
        function reboot() { calls = calls.concat([["reboot"]]) }
        function suspend() { calls = calls.concat([["suspend"]]) }
        function count(name) { return calls.filter(c => c[0] === name).length }
    }

    ListModel {
        id: twoUsers

        property int lastIndex: 1
        property string lastUser: "bob"

        ListElement { name: "alice" }
        ListElement { name: "bob" }
    }

    ListModel {
        id: oneUser

        property int lastIndex: -1
        property string lastUser: "carol"

        ListElement { name: "carol" }
    }

    ListModel {
        id: sessionList

        property int lastIndex: 0

        ListElement { name: "Lilith Birthday" }
        ListElement { name: "Shell" }
    }

    QtObject {
        id: keys

        property bool capsLock: false
        property bool numLock: false
        property int currentLayout: 0
        property var layouts: [{ shortName: "us", longName: "English (US)" },
            { shortName: "es", longName: "Spanish" }]
    }

    Component {
        id: greeterComponent

        Greeter {
            width: 1280
            height: 720
            hostName: "box"
        }
    }

    function config(map) {
        return { stringValue: key => (key in map ? String(map[key]) : "") }
    }

    function make(users, extra) {
        proxy.calls = []
        proxy.canSuspend = true
        proxy.canReboot = true
        proxy.canPowerOff = true
        keys.capsLock = false
        keys.currentLayout = 0
        const props = Object.assign({ proxy: proxy, users: users || twoUsers, sessions: sessionList,
            kbd: keys, cfg: config({ reduceMotion: "true" }) }, extra || {})
        const g = createTemporaryObject(greeterComponent, test, props)
        verify(g)
        tryVerify(() => g.passwordFocused, 2000, "the password has the focus")
        return g
    }

    function type(text) {
        for (const ch of text)
            keyClick(ch)
    }

    function test_submit_calls_login() {
        const g = make()
        compare(g.userName, "bob")
        type("pw")
        compare(g.passwordLength, 2)
        keyClick(Qt.Key_Return)
        compare(proxy.calls, [["login", "bob", "pw", 0]])
        compare(g.login.status, "verifying")
    }

    function test_failure_clears_and_returns() {
        const g = make()
        type("pw")
        keyClick(Qt.Key_Return)
        proxy.loginFailed()
        compare(g.login.status, "denied")
        compare(g.passwordLength, 0)
        compare(findChild(g, "terminal").statusText, "ACCESS DENIED")
        wait(1000)
        compare(g.login.status, "denied")
        tryCompare(g.login, "status", "idle", 1000)
    }

    function test_resubmit_while_verifying() {
        const g = make()
        type("pw")
        keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Return)
        compare(proxy.count("login"), 1)
    }

    function test_double_failure() {
        const g = make()
        const failed = []
        g.login.failed.connect(() => failed.push(1))
        type("pw")
        keyClick(Qt.Key_Return)
        proxy.loginFailed()
        wait(50)
        proxy.loginFailed()
        compare(g.login.status, "denied")
        compare(g.passwordLength, 0)
        compare(failed.length, 1)
        tryCompare(g.login, "status", "idle", 2000)
    }

    function test_success() {
        const g = make()
        type("pw")
        keyClick(Qt.Key_Return)
        proxy.loginSucceeded()
        compare(g.login.status, "granted")
        compare(findChild(g, "terminal").statusText, "ACCESS GRANTED")
    }

    function test_info_message() {
        const g = make()
        proxy.informationMessage("Password expired")
        compare(g.login.notice, "Password expired")
        compare(findChild(g, "terminal").statusText, "Password expired")
    }

    function test_users_cycle() {
        let g = make()
        keyClick(Qt.Key_Down)
        compare(g.userName, "alice")
        keyClick(Qt.Key_Up)
        compare(g.userName, "bob")
        // One greeter per window, as under SDDM: a new one cannot take the focus from a live one.
        g.destroy()
        wait(0)
        g = make(oneUser)
        compare(g.userName, "carol")
        keyClick(Qt.Key_Down)
        compare(g.userName, "carol")
    }

    function test_user_typed_by_hand() {
        const g = make()
        keyClick(Qt.Key_Tab)
        verify(g.editingUser)
        keyClick(Qt.Key_A, Qt.ControlModifier)
        type("dave")
        keyClick(Qt.Key_Tab)
        verify(g.passwordFocused)
        type("pw")
        keyClick(Qt.Key_Return)
        compare(proxy.calls, [["login", "dave", "pw", 0]])
    }

    function test_sessions_and_layouts() {
        const g = make()
        compare(g.sessionIndex, 0)
        keyClick(Qt.Key_F10)
        compare(g.sessionIndex, 1)
        compare(findChild(g, "strip").sessionName, "Shell")
        g.cycleLayout()
        compare(keys.currentLayout, 1)
        compare(findChild(g, "strip").layoutName, "es")
    }

    function test_escape_clears() {
        const g = make()
        type("abc")
        keyClick(Qt.Key_Escape)
        compare(g.passwordLength, 0)
    }

    function test_power_hold() {
        let g = make()
        const off = findChild(g, "power-off")
        verify(off && off.visible)
        tryVerify(() => off.y > 0, 1000, "the tiles are in their places")
        mousePress(off, off.width / 2, off.height / 2)
        tryVerify(() => off.fill > 0.1, 300)
        mouseRelease(off, off.width / 2, off.height / 2)
        wait(100)
        compare(proxy.count("powerOff"), 0)
        mousePress(off, off.width / 2, off.height / 2)
        tryVerify(() => proxy.count("powerOff") === 1, 1500)
        mouseRelease(off, off.width / 2, off.height / 2)
        g.destroy()
        wait(0)
        g = make(twoUsers, {})
        proxy.canPowerOff = false
        verify(!findChild(g, "power-off").visible)
    }

    // SDDM allows no power action (a policy, or --test-mode): no empty column is drawn.
    function test_power_column_hidden_without_actions() {
        const g = make()
        const column = findChild(g, "power")
        verify(column && column.visible)
        proxy.canSuspend = false
        proxy.canReboot = false
        verify(column.visible, "one action left")
        proxy.canPowerOff = false
        verify(!column.visible)
        proxy.canReboot = true
        verify(column.visible)
    }

    function test_function_keys() {
        const g = make()
        keyClick(Qt.Key_F9)
        compare(keys.currentLayout, 1)
        keyPress(Qt.Key_F3)
        wait(300)
        keyRelease(Qt.Key_F3)
        wait(100)
        compare(proxy.count("powerOff"), 0)
        keyPress(Qt.Key_F3)
        tryVerify(() => proxy.count("powerOff") === 1, 1500)
        keyRelease(Qt.Key_F3)
        compare(g.passwordLength, 0)
    }

    function test_secondary_screen_shows_no_login() {
        const g = createTemporaryObject(greeterComponent, test, { proxy: proxy, users: twoUsers,
            sessions: sessionList, kbd: keys, cfg: config({}), primary: false })
        verify(!findChild(g, "terminal").visible)
        verify(!findChild(g, "strip").visible)
        verify(!g.passwordFocused)
    }

    Component {
        id: boardComponent

        Board {}
    }

    function test_board() {
        const board = createTemporaryObject(boardComponent, test, { screenWidth: 1920, screenHeight: 1080 })
        verify(Math.abs(board.x * 2 + board.width - 1920) <= 1)
        verify(Math.abs(board.y * 2 + board.height - 1080) <= 1)
        verify(board.height < 1080 / 3)
        const [clock, terminal, power] = board.columns
        compare(clock.width, terminal.width)
        verify(Math.abs(power.width * 2 - clock.width) <= 1)
        verify(terminal.x > clock.width && power.x > terminal.x + terminal.width)
        // Turned upright, all of it still fits.
        board.screenWidth = 1080
        board.screenHeight = 1920
        verify(board.width <= 1080 * 0.92)
    }

    // Held on after it was done, it is not done twice.
    function test_power_is_done_once() {
        const g = make()
        const off = findChild(g, "power-off")
        tryVerify(() => off.y > 0, 1000, "the tiles are in their places")
        mousePress(off, off.width / 2, off.height / 2)
        tryVerify(() => proxy.count("powerOff") === 1, 1500)
        wait(1300)
        compare(proxy.count("powerOff"), 1)
        mouseRelease(off, off.width / 2, off.height / 2)
        tryCompare(off, "fill", 0)
    }

    function test_caps() {
        const g = make()
        keys.capsLock = true
        verify(findChild(g, "strip").capsShown)
        compare(findChild(g, "terminal").statusText, "CAPS LOCK")
        keys.capsLock = false
        compare(findChild(g, "terminal").statusText, "PASSWORD  [ENTER]")
    }
}
