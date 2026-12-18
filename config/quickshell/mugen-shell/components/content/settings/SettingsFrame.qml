pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../../../lib" as Theme

Rectangle {
    id: frame

    required property var theme
    required property var pages
    property string initialCategory: ""
    property int selected: Math.max(0, indexOfPage(initialCategory))
    readonly property string query: search.text.trim().toLowerCase()
    readonly property var matches: query ? pages.filter(page =>
        (page.title + " " + page.topics).toLowerCase().includes(query)) : []
    property int result: 0

    onQueryChanged: result = 0
    function indexOfPage(category) {
        // The notification controls now share a page with sounds.
        const id = category === "notifications" ? "sound" : category
        return pages.findIndex(page => page.id === id)
    }
    function openCategory(category) {
        const index = indexOfPage(category)
        if (index >= 0) select(index)
    }
    function select(index) {
        frame.forceActiveFocus()
        selected = Math.max(0, Math.min(pages.length - 1, index))
        search.clear()
        body.contentY = 0
    }
    function move(step) {
        if (!query) select(selected + step)
        else result = Math.max(0, Math.min(matches.length - 1, result + step))
    }

    color: theme.rasterGround
    border.color: theme.rasterMuted
    focus: true

    Shortcut {
        sequence: "Ctrl+F"
        onActivated: {
            search.forceActiveFocus()
            search.selectAll()
        }
    }
    Keys.onPressed: event => {
        switch (event.key) {
        case Qt.Key_Escape:
            if (search.text.length) search.clear()
            else if (frame.activeFocus) Qt.quit()
            frame.forceActiveFocus()
            break
        case Qt.Key_Slash: search.forceActiveFocus(); break
        case Qt.Key_Down: move(1); break
        case Qt.Key_Up: move(-1); break
        case Qt.Key_PageDown:
            body.contentY = Math.min(Math.max(0, body.contentHeight - body.height), body.contentY + body.height)
            break
        case Qt.Key_PageUp: body.contentY = Math.max(0, body.contentY - body.height); break
        default: return
        }
        event.accepted = true
    }

    RowLayout {
        id: header
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
        spacing: 10
        Text {
            Layout.preferredWidth: 148
            text: "SETTINGS"
            font.family: Theme.Style.font
            font.pixelSize: Theme.Style.rasterCell
            color: frame.theme.rasterAccent
        }
        Text {
            Layout.fillWidth: true
            text: frame.query ? "Search results" : frame.pages[frame.selected].title
            color: frame.theme.rasterAccent
            font.family: Theme.Style.font
            font.pixelSize: Theme.Style.rasterCell
        }
        SettingField {
            id: search
            Layout.preferredWidth: 238
            theme: frame.theme
            placeholderText: "Search settings    /"
            onAccepted: {
                if (frame.matches.length) frame.openCategory(frame.matches[frame.result].id)
            }
            Keys.onDownPressed: frame.move(1)
            Keys.onUpPressed: frame.move(-1)
        }
        SettingButton {
            theme: frame.theme
            text: "X"
            Accessible.name: "Close settings"
            onClicked: Qt.quit()
        }
    }
    Rectangle {
        id: rule
        anchors { top: header.bottom; topMargin: 11; left: parent.left; right: parent.right }
        height: 1
        color: frame.theme.rasterDeep
    }
    Column {
        id: nav
        anchors { left: parent.left; top: rule.bottom; margins: 12 }
        width: 138
        spacing: 4
        Repeater {
            model: frame.pages
            delegate: SettingButton {
                required property int index
                required property var modelData
                width: nav.width
                height: 34
                theme: frame.theme
                text: modelData.title
                selected: frame.selected === index && !frame.query
                leftAligned: true
                flatIdle: true
                onClicked: frame.select(index)
            }
        }
    }
    Rectangle {
        anchors { left: nav.right; leftMargin: 10; top: rule.bottom; bottom: parent.bottom }
        width: 1
        color: frame.theme.rasterDeep
    }
    Flickable {
        id: body
        anchors { top: rule.bottom; bottom: parent.bottom; left: nav.right; right: parent.right; margins: 12; leftMargin: 20 }
        clip: true
        contentWidth: width
        contentHeight: page.height
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {
            visible: size < 1
            width: 5
            padding: 0
            contentItem: Rectangle { color: frame.theme.rasterMuted }
        }

        // Search only reads page metadata. Typing never starts radio scans or sound discovery.
        Loader {
            id: page
            width: body.width - 10
            sourceComponent: frame.query ? results : frame.pages[frame.selected].page
            asynchronous: !frame.query && frame.pages[frame.selected].heavy === true
            visible: status === Loader.Ready
            onLoaded: body.contentY = 0
        }
    }

    Component {
        id: results
        Column {
            spacing: 4
            Repeater {
                model: frame.matches
                delegate: SettingButton {
                    required property int index
                    required property var modelData
                    width: parent.width
                    height: 34
                    theme: frame.theme
                    leftAligned: true
                    selected: index === frame.result
                    readonly property string hit: modelData.topics.split(", ")
                        .filter(topic => topic.toLowerCase().includes(frame.query)).join(", ")
                    text: modelData.title + "  /  " + (hit || modelData.topics)
                    onClicked: frame.openCategory(modelData.id)
                }
            }
            Text {
                visible: !frame.matches.length
                text: "No matching settings"
                font.family: Theme.Style.font
                font.pixelSize: Theme.Style.rasterText
                color: frame.theme.rasterText
            }
        }
    }
}
