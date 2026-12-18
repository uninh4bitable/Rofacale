pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../../../lib" as Theme

ColumnLayout {
    id: shortcutsPage
    required property var theme
    required property var settingsManager

    readonly property var referenceCategories: [
        { id: "launcher", label: "App launcher", sections: [
            { name: "App Launcher", rows: [
                { keys: "Type", desc: "Search apps" },
                { keys: "←→↑↓ / hjkl", desc: "Navigate grid" },
                { keys: "Tab", desc: "Cycle apps" },
                { keys: "Enter", desc: "Launch app" },
                { keys: "Right-click / Menu", desc: "Context menu" }
            ]}
        ]},
        { id: "playback", label: "Playback & volume", sections: [
            { name: "Music Player", rows: [
                { keys: "Space", desc: "Play / Pause" },
                { keys: "←", desc: "Previous track" },
                { keys: "→", desc: "Next track" }
            ]},
            { name: "Volume", rows: [
                { keys: "↑↓", desc: "Adjust ±" + (shortcutsPage.settingsManager ? shortcutsPage.settingsManager.volumeStep : 2) + "%" },
                { keys: "Shift+↑↓", desc: "Adjust ±10%" },
                { keys: "M", desc: "Mute toggle" },
                { keys: "Tab", desc: "Speaker / Mic mode" }
            ]},
            { name: "Brightness", rows: [
                { keys: "↑↓", desc: "Adjust ±2%" },
                { keys: "Shift+↑↓", desc: "Adjust ±10%" }
            ]}
        ]},
        { id: "network", label: "Network", sections: [
            { name: "WiFi", rows: [
                { keys: "↑↓ / jk", desc: "Navigate networks" },
                { keys: "Home / End", desc: "First / Last" },
                { keys: "Enter", desc: "Connect (open) or expand (secured)" },
                { keys: "P", desc: "Power toggle" },
                { keys: "R", desc: "Refresh" }
            ]},
            { name: "Bluetooth", rows: [
                { keys: "↑↓ / jk", desc: "Navigate devices" },
                { keys: "Home / End", desc: "First / Last" },
                { keys: "Enter", desc: "Connect / Pair" },
                { keys: "Tab", desc: "Switch My Devices / Nearby" },
                { keys: "P", desc: "Power toggle" },
                { keys: "R", desc: "Scan" }
            ]}
        ]},
        { id: "panels", label: "Other panels", sections: [
            { name: "Notifications", rows: [
                { keys: "↑↓ / jk", desc: "Navigate notifications" },
                { keys: "Home / End", desc: "First / Last" },
                { keys: "Enter", desc: "Open notification's app + dismiss" },
                { keys: "Delete / Backspace", desc: "Dismiss notification" },
                { keys: "D", desc: "Toggle DnD" },
                { keys: "Ctrl+L", desc: "Clear all" }
            ]},
            { name: "Timer", rows: [
                { keys: "0–9", desc: "Type minutes (or M:SS)" },
                { keys: ":", desc: "Switch to M:SS form" },
                { keys: "Backspace / Delete", desc: "Erase one / all" },
                { keys: "Enter", desc: "Start countdown" },
                { keys: "Click preset", desc: "Start preset duration" },
                { keys: "Space", desc: "Pause / Resume while running" },
                { keys: "C", desc: "Cancel running timer" },
                { keys: "Space / Esc / Enter", desc: "Dismiss alarm when finished" }
            ]},
            { name: "Wallpaper / Screenshot / Clipboard", rows: [
                { keys: "←→↑↓", desc: "Navigate grid / list" },
                { keys: "Tab / Shift+Tab", desc: "Cycle items" },
                { keys: "Home / End", desc: "First / Last" },
                { keys: "Enter", desc: "Apply / Open / Paste" }
            ]}
        ]}
    ]

    readonly property var shortcuts: {
        const labels = { shell: "Shell", window: "Windows", canvas: "Canvas",
            apps: "Apps", media: "Media", system: "System" }
        const rows = Theme.Keybinds.rows.map(entry => ({
            group: labels[entry.cat] || entry.cat, keys: entry.keys, desc: entry.desc
        }))
        for (const category of referenceCategories)
            for (const group of category.sections)
                for (const row of group.rows)
                    rows.push({ group: group.name, keys: row.keys, desc: row.desc })
        return rows
    }

    SettingField {
        id: filter
        Layout.fillWidth: true
        theme: shortcutsPage.theme
        placeholderText: "Find a key or action"
        Keys.onDownPressed: list.incrementCurrentIndex()
        Keys.onUpPressed: list.decrementCurrentIndex()
    }

    ListView {
        id: list
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        readonly property string needle: filter.text.trim().toLowerCase()
        model: needle ? shortcutsPage.shortcuts.filter(entry =>
            (entry.group + " " + entry.keys + " " + entry.desc).toLowerCase().includes(needle))
            : shortcutsPage.shortcuts
        activeFocusOnTab: true
        ScrollBar.vertical: ScrollBar {
            visible: size < 1
            width: 5
            padding: 0
            contentItem: Rectangle { color: shortcutsPage.theme.rasterMuted }
        }
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            width: list.width - 8
            height: columns.implicitHeight + 12
            color: ListView.isCurrentItem ? shortcutsPage.theme.rasterFaceRaised
                : index % 2 ? shortcutsPage.theme.rasterFace : "transparent"
            RowLayout {
                id: columns
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 6 }
                spacing: 10
                Text {
                    Layout.preferredWidth: Math.floor(columns.width * 0.4)
                    text: row.modelData.keys
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: shortcutsPage.theme.rasterAccent
                    font.family: Theme.Style.font
                    font.pixelSize: Theme.Style.rasterText
                }
                Text {
                    Layout.fillWidth: true
                    text: row.modelData.group + " / " + row.modelData.desc
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: shortcutsPage.theme.rasterText
                    font.family: Theme.Style.font
                    font.pixelSize: Theme.Style.rasterText
                }
            }
        }
        Text {
            visible: list.count === 0
            text: "No matching shortcuts"
            color: shortcutsPage.theme.rasterText
            font.family: Theme.Style.font
            font.pixelSize: Theme.Style.rasterText
        }
    }
}
