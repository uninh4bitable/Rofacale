import QtQuick

Item {
    required property var controller

    anchors.fill: parent
    focus: true

    Keys.onPressed: event => {
        event.accepted = true
        switch (event.key) {
        case Qt.Key_Return:
        case Qt.Key_Enter:
            controller.submit()
            return
        case Qt.Key_Backspace:
            if (event.modifiers & Qt.ControlModifier) controller.clearPassword()
            else controller.eraseCharacter()
            return
        case Qt.Key_Escape:
            controller.clearPassword()
            return
        }
        if (event.modifiers & Qt.ControlModifier) {
            if (event.key === Qt.Key_U || event.key === Qt.Key_W)
                controller.clearPassword()
            return
        }
        if (event.text.length > 0 && event.text.charCodeAt(0) >= 0x20
            && event.text.charCodeAt(0) !== 0x7f)
            controller.typeCharacter(event.text)
    }

    // A lock window can be reused on wake. Keep its local focus even while
    // inactive so the first key can arrive before the next event-loop turn.
    // forceActiveFocus only changes the Qt item, never the active window.
    onFocusChanged: if (!focus && visible) forceActiveFocus()
    Window.onActiveChanged: if (Window.active && !activeFocus) forceActiveFocus()
    Component.onCompleted: forceActiveFocus()
}
