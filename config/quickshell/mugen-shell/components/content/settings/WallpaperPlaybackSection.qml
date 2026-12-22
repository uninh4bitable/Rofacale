pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell

ColumnLayout {
    id: page

    required property var theme
    required property var settingsManager
    signal changed(string key, var value)
    spacing: 7

    SettingRow {
        theme: page.theme
        label: "Wallpaper"
        detail: "The palette follows the wallpaper"
        SettingButton {
            theme: page.theme
            text: "Choose wallpaper"
            onClicked: Quickshell.execDetached(["bash", Quickshell.shellDir + "/scripts/mugen-shell-ipc.sh", "open", "wallpaper"])
        }
    }
    SettingToggle {
        theme: page.theme
        label: "ASCII effect"
        detail: "Draws the wallpaper as characters (pixelated look)"
        value: page.settingsManager.wallpaperAscii
        onChanged: next => page.changed("wallpaperAscii", next)
    }
    SettingToggle {
        theme: page.theme
        label: "Match theme colours"
        detail: page.settingsManager.wallpaperAscii ? "Needs ASCII effect off"
            : "Recolours the picture with the theme, in full quality"
        enabled: !page.settingsManager.wallpaperAscii
        opacity: enabled ? 1 : 0.55
        value: page.settingsManager.wallpaperTint
        onChanged: next => page.changed("wallpaperTint", next)
    }
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: page.theme.rasterDeep }
    SettingChoices {
        theme: page.theme
        label: "Video fit"
        choices: [{ label: "Fill", value: "fill" }, { label: "Fit", value: "fit" },
            { label: "Stretch", value: "stretch" }]
        value: page.settingsManager.wallpaperFit
        onChanged: next => page.changed("wallpaperFit", next)
    }
    SettingSlider {
        theme: page.theme
        label: "Playback speed"
        from: 0.25
        to: 2
        step: 0.25
        suffix: "x"
        value: page.settingsManager.wallpaperSpeed
        onChanged: next => page.changed("wallpaperSpeed", next)
    }
    SettingToggle {
        theme: page.theme
        label: "Video sound"
        value: page.settingsManager.wallpaperSound
        onChanged: next => page.changed("wallpaperSound", next)
    }
    SettingSlider {
        theme: page.theme
        label: "Video volume"
        from: 0
        to: 100
        enabled: page.settingsManager.wallpaperSound
        opacity: enabled ? 1 : 0.55
        suffix: "%"
        value: page.settingsManager.wallpaperVolume
        onChanged: next => page.changed("wallpaperVolume", next)
    }
    SettingToggle {
        theme: page.theme
        label: "Pause in fullscreen"
        value: page.settingsManager.wallpaperPauseWhen === "fullscreen"
        onChanged: next => page.changed("wallpaperPauseWhen", next ? "fullscreen" : "never")
    }
    SettingRow {
        theme: page.theme
        label: "Pause for apps"
        detail: "Pause while any selected app is open"
        SettingButton {
            id: apps
            theme: page.theme
            checkable: true
            selected: checked
            text: checked ? "Hide apps" : "Select apps (" + page.settingsManager.wallpaperPauseApps.length + ")"
        }
    }
    Loader {
        Layout.fillWidth: true
        active: apps.checked
        asynchronous: true
        sourceComponent: WallpaperPauseAppsSection {
            theme: page.theme
            saved: page.settingsManager.wallpaperPauseApps
            onPicked: ids => page.changed("wallpaperPauseApps", ids)
        }
    }
}
