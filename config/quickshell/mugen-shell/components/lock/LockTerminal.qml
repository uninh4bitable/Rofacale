pragma ComponentBehavior: Bound

import QtQuick
import "../../lib" as Theme

LockBox {
    id: root

    required property bool armed
    required property bool authenticating
    required property bool unlocking
    required property int passwordLength
    required property string fault
    required property string notice
    readonly property color ink: rejected.running || fault ? theme.rasterUrgent : theme.rasterAccent
    readonly property int pixel: Math.max(1, Math.floor(Math.min(width, height) / 30))

    function reject() {
        rejected.restart()
    }

    // Keep the rejection legible even when the next prompt arrives immediately.
    Timer {
        id: rejected
        interval: 1200
    }

    Rectangle {
        width: parent.width
        height: Math.round(parent.height * 0.13)
        color: root.theme.rasterText

        Text {
            anchors.centerIn: parent
            text: qsTr("LILITH  /  MUGEN")
            color: root.theme.rasterFace
            textFormat: Text.PlainText
            font {
                family: Theme.Style.font
                pixelSize: Math.round(parent.height * 0.52)
                letterSpacing: root.pixel * 0.25
            }
        }
    }

    Item {
        id: glyph
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * 0.24)
        width: 11 * root.pixel
        height: 12 * root.pixel
        Accessible.ignored: true

        // Offset only the shackle on success. The keyhole cuts through to the plate.
        Rectangle {
            width: 7 * root.pixel
            height: 7 * root.pixel
            x: (root.unlocking ? 7 : 2) * root.pixel
            y: root.unlocking ? -root.pixel : 0
            border.width: 2 * root.pixel
            border.color: root.ink
            color: "transparent"
            Behavior on x {
                enabled: !Theme.Motion.reduced
                NumberAnimation { duration: Theme.Motion.fast; easing.type: Theme.Motion.easeOut }
            }
        }

        Rectangle {
            width: parent.width
            height: 7 * root.pixel
            anchors.bottom: parent.bottom
            color: root.ink

            Rectangle {
                anchors.centerIn: parent
                width: root.pixel
                height: 3 * root.pixel
                color: root.theme.rasterFace
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 3 * root.pixel
                    height: 2 * root.pixel
                    color: parent.color
                }
            }
        }
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * 0.68)
        spacing: Math.max(1, Math.floor(root.pixel / 2))
        Repeater {
            model: 14
            Rectangle {
                required property int index
                width: root.pixel
                height: root.pixel
                color: root.unlocking || root.authenticating || index < root.passwordLength
                    ? root.theme.rasterText : root.theme.rasterDeep
            }
        }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: parent.width * 0.94
        height: parent.height * 0.26
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        font.family: Theme.Style.font
        font.pixelSize: Math.round(root.height * 0.063)
        fontSizeMode: Text.Fit
        minimumPixelSize: 8
        elide: Text.ElideRight
        color: root.fault || rejected.running ? root.ink : root.theme.rasterText
        text: root.unlocking ? qsTr("ACCESS GRANTED")
            : root.fault || (root.authenticating ? qsTr("VERIFYING…")
            : rejected.running && !root.passwordLength ? qsTr("ACCESS DENIED")
            : root.notice && !root.passwordLength ? root.notice
            : root.armed ? qsTr("PASSWORD  [ENTER]") : qsTr("WAITING FOR PAM…"))
    }
}
