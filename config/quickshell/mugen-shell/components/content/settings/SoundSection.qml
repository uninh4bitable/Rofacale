pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Io

ColumnLayout {
    id: section
    required property var theme
    required property string label
    required property string currentSound
    required property string folderPath
    signal applySound(string name)

    Layout.fillWidth: true

    SettingRow {
        theme: section.theme
        label: section.label
        SettingButton {
            id: choose
            Layout.preferredWidth: 240
            theme: section.theme
            text: section.currentSound + (checked ? "  -" : "  +")
            checkable: true
            selected: checked
            onClicked: if (checked) listing.running = true
        }
    }
    Process {
        id: listing
        // NUL separators preserve filenames verbatim. Only scan the expanded chooser.
        command: ["bash", "-c", "mkdir -p -- \"$1\" && cd -- \"$1\" || exit; shopt -s nullglob nocaseglob; for f in *.{wav,ogg,mp3,oga,flac}; do [[ -f $f ]] && printf '%s\\0' \"$f\"; done", "bash", section.folderPath]
        property var files: ["None"]
        stdout: StdioCollector {
            onStreamFinished: listing.files = ["None"].concat(text.split("\0").filter(Boolean).sort())
        }
    }
    Process { id: preview }
    Process {
        id: openFolder
        command: ["xdg-open", section.folderPath]
    }
    ListView {
        id: files
        visible: choose.checked
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(count, 4) * 32
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        model: visible ? listing.files : []
        delegate: SettingButton {
            required property string modelData
            width: files.width
            height: 32
            theme: section.theme
            flatIdle: true
            leftAligned: true
            selected: section.currentSound === modelData
            text: modelData
            onClicked: {
                section.applySound(modelData)
                preview.running = false
                if (modelData !== "None") {
                    preview.command = ["paplay", section.folderPath + "/" + modelData]
                    preview.running = true
                }
                choose.checked = false
            }
        }
    }
    SettingButton {
        visible: choose.checked
        theme: section.theme
        text: "Open folder"
        onClicked: openFolder.running = true
    }
}
