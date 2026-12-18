// QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software /usr/lib/qt6/bin/qmltestrunner -input tests/lock
import QtQuick
import QtTest
import "../../config/quickshell/mugen-shell/components/lock" as Lock

Item {
    id: surface
    width: 320
    height: 200

    // No Quickshell, PAM, media service or password storage.
    QtObject {
        id: mock
        property int count: 0
        property int submits: 0

        function typeCharacter(text) { count += text.length }
        function clearPassword() { count = 0 }
        function eraseCharacter() { count = Math.max(0, count - 1) }
        function submit() { submits += 1 }
    }

    Lock.LockInput { id: input; controller: mock }
    Item { id: other }
    Window { id: inactiveSurface; width: 32; height: 32 }

    TestCase {
        name: "LockInput"
        when: windowShown

        function cleanup() {
            input.forceActiveFocus()
            mock.count = 0
            mock.submits = 0
        }

        function test_wake() {
            tryCompare(input, "activeFocus", true)
            inactiveSurface.show()
            inactiveSurface.requestActivate()
            tryCompare(inactiveSurface, "active", true)
            other.forceActiveFocus()
            verify(inactiveSurface.active)
            inactiveSurface.hide()
            surface.Window.window.requestActivate()
            tryCompare(surface.Window.window, "active", true)
            // A wake key can precede a deferred focus callback.
            keyClick(Qt.Key_X)
            compare(mock.count, 1)
            keyClick(Qt.Key_Return)
            compare(mock.submits, 1)
        }

        function test_focusLoss() {
            tryCompare(input, "activeFocus", true)
            other.forceActiveFocus()
            tryCompare(input, "activeFocus", true)
            keyClick(Qt.Key_X)
            keyClick(Qt.Key_Y)
            keyClick(Qt.Key_Backspace)
            compare(mock.count, 1)
            keyClick(Qt.Key_Escape)
            compare(mock.count, 0)
        }
    }
}
