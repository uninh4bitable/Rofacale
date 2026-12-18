import QtQuick
import QtQuick.Layouts
import "../../common" as Common
import "../../../lib" as Theme

Common.IconButton {
    id: eye
    required property var theme
    required property var idleInhibitorManager
    required modeManager

    readonly property bool awake: idleInhibitorManager.isInhibited
    Layout.alignment: Qt.AlignVCenter
    Accessible.role: Accessible.CheckBox
    Accessible.name: qsTr("Keep awake")
    Accessible.checked: awake
    Accessible.onPressAction: idleInhibitorManager.toggle()
    rig: Common.EyeRig { variant: eye.awake ? "open" : "closed" }
    normalOpacity: awake ? 1 : 0.78
    iconColor: awake ? theme.accent : theme.textPrimary
    opacityDuration: Theme.Motion.micro
    Behavior on iconColor {
        ColorAnimation { duration: Theme.Motion.reduced ? 0 : Theme.Motion.micro }
    }
    onClicked: idleInhibitorManager.toggle()
    onAwakeChanged: if (!Theme.Motion.reduced) blink.restart()
    SequentialAnimation {
        id: blink
        NumberAnimation { target: eye; property: "scale"; to: 0.84; duration: Theme.Motion.dur(55) }
        NumberAnimation { target: eye; property: "scale"; to: 1; duration: Theme.Motion.dur(105); easing.type: Theme.Motion.easeOut }
    }
}
