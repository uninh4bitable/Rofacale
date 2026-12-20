import QtQuick
import "components"

// The login screen. Everything it shows comes from its properties, so it runs the same under
// SDDM (Main.qml) and in the tests and the preview harness.
Item {
    id: root

    property var proxy: null
    property var users: null
    property var sessions: null
    property var kbd: null
    property var cfg: null
    property bool primary: true
    property url dataDir
    property string hostName

    readonly property GreeterPalette theme: GreeterPalette { cfg: root.cfg }
    readonly property GreeterMotion motion: GreeterMotion { cfg: root.cfg }

    Rectangle {
        anchors.fill: parent
        color: root.theme.ground
    }
}
