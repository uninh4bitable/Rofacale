pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../lib" as Theme

ColumnLayout {
    id: apps
    required property var theme
    required property var saved
    signal picked(var ids)

    // Use the same identifiers as WallpaperPlayback. Lilith publishes clients on its socket.
    readonly property var running: Theme.WallpaperRules.openAppIds(
        Theme.Lilith.clients.map(client => ({ appId: client.app_id })))
    readonly property var available: {
        const entries = DesktopEntries.applications.values
        const ids = Theme.WallpaperRules.pauseAppRowIds(running, saved)
        return ids.map(id => {
            const entry = DesktopEntries.heuristicLookup(id)
            const title = entry && entry.name && entry.name !== id ? entry.name + " / " + id : id
            return { id, title }
        })
    }

    SettingField {
        id: filter
        Layout.fillWidth: true
        theme: apps.theme
        placeholderText: "Filter open and saved apps"
    }
    ListView {
        id: list
        Layout.fillWidth: true
        Layout.preferredHeight: Math.max(34, Math.min(count, 5) * 34)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: filter.text ? apps.available.filter(entry =>
            entry.title.toLowerCase().includes(filter.text.toLowerCase())) : apps.available
        delegate: SettingButton {
            required property var modelData
            width: list.width
            height: 34
            theme: apps.theme
            leftAligned: true
            selected: apps.saved.includes(modelData.id)
            text: (selected ? "[x] " : "[ ] ") + modelData.title
                + (apps.running.includes(modelData.id) ? "" : " (closed)")
            onClicked: apps.picked(selected ? apps.saved.filter(id => id !== modelData.id)
                : apps.saved.concat([modelData.id]))
        }
        Text {
            visible: list.count === 0
            text: filter.text ? "No matching apps" : "Open an app to add it here"
            color: apps.theme.rasterText
            font.family: Theme.Style.font
            font.pixelSize: Theme.Style.rasterText
        }
    }
}
