pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "./settings" as Settings
import "../managers" as Managers
import "../../lib" as Theme

Settings.SettingsFrame {
    id: root

    required property var settingsManager

    function save(key, value) {
        if (settingsManager[key] === value) return
        settingsManager[key] = value
        if (key === "animationSpeed") settingsManager.updateAnimationMultiplier()
        settingsManager.saveSettings()
    }

    // A named theme skips the palette work on wallpaper changes (change-wallpaper.sh), so going back
    // to Automatic regenerates the current wallpaper's palette once; Colors.qml then follows it.
    function selectTheme(next) {
        const wasManual = settingsManager.themeChoice !== "auto"
        save("themeChoice", next)
        if (next === "auto" && wasManual)
            Quickshell.execDetached(["bash", Quickshell.shellDir + "/scripts/change-wallpaper.sh", "--refresh-palette"])
    }

    pages: [
        { id: "appearance", title: "Appearance", page: appearance,
          topics: "Theme, colours, Automatic, Crimson Red, Rofacale, orange, yellow, lime, green, teal, cyan, blue, purple, magenta, pink, gray, white, paper, coffee, royal, soft earth, dark royalty, animation speed, reduce motion, auto-hide bar, close panels, clock, seconds, 24-hour, date format, calendar week" },
        { id: "wallpaper", title: "Wallpaper", page: wallpaper,
          topics: "Real Wall, ring, planet, spinning, picker, ASCII effect, pixelated, match theme colours, tint, video speed, fit, sound, volume, pause for apps, fullscreen" },
        { id: "sound", title: "Sound", page: sound,
          topics: "Volume step and limit, notifications, timer sound, do not disturb, fullscreen, popup timeout" },
        { id: "connectivity", title: "Wi-Fi", page: wifi, heavy: true,
          topics: "WiFi, connectivity, known networks, auto-join, airplane mode" },
        { id: "bluetooth", title: "Bluetooth", page: bluetooth, heavy: true,
          topics: "Devices, pair, scan, connect, forget" },
        { id: "timer", title: "Idle & Lock", page: idle,
          topics: "Lock screen, calendar events, screen off, sleep, suspend, timers" },
        { id: "system", title: "System", page: system,
          topics: "Launcher, terminal command, display, bar monitor" },
        { id: "keybinds", title: "Keyboard", page: keyboard,
          topics: "Shortcuts, keybinds, windows, canvas, media keys, panels" }
    ]

    Component {
        id: appearance
        ColumnLayout {
            spacing: 7
            Settings.ThemeSection {
                theme: root.theme
                value: root.settingsManager.themeChoice
                onChanged: next => root.selectTheme(next)
            }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: root.theme.rasterDeep }
            Settings.SettingChoices {
                theme: root.theme
                label: "Animation speed"
                value: root.settingsManager.animationSpeed
                choices: [{ label: "Slow", value: "slow" }, { label: "Normal", value: "normal" },
                    { label: "Fast", value: "fast" }, { label: "Instant", value: "instant" }]
                onChanged: next => root.save("animationSpeed", next)
            }
            Settings.SettingToggle {
                theme: root.theme
                label: "Reduce motion"
                value: root.settingsManager.reduceMotion
                onChanged: next => root.save("reduceMotion", next)
            }
            Settings.SettingToggle {
                theme: root.theme
                label: "Auto-hide bar"
                value: root.settingsManager.barAutoHide
                onChanged: next => root.save("barAutoHide", next)
            }
            Settings.SettingSlider {
                theme: root.theme
                label: "Close panels after"
                from: 0
                to: 30
                suffix: "s"
                zeroLabel: "Off"
                value: root.settingsManager.autoCloseTimerInterval / 1000
                onChanged: next => root.save("autoCloseTimerInterval", next * 1000)
            }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: root.theme.rasterDeep }
            Settings.SettingToggle {
                theme: root.theme
                label: "24-hour clock"
                value: root.settingsManager.clockShow24Hour
                onChanged: next => root.save("clockShow24Hour", next)
            }
            Settings.SettingToggle {
                theme: root.theme
                label: "Show seconds"
                value: root.settingsManager.clockShowSeconds
                onChanged: next => root.save("clockShowSeconds", next)
            }
            Settings.SettingRow {
                theme: root.theme
                label: "Date format"
                detail: "Preview  " + Qt.formatDate(new Date(), format.text || "ddd M/d")
                Settings.SettingField {
                    id: format
                    theme: root.theme
                    Layout.preferredWidth: 200
                    Accessible.name: "Date format"
                    text: root.settingsManager.dateFormat
                    onEditingFinished: {
                        if (!text.trim()) text = "ddd M/d"
                        root.save("dateFormat", text)
                    }
                }
            }
            Settings.SettingChoices {
                theme: root.theme
                label: "Week starts on"
                choices: [{ label: "Sunday", value: 0 }, { label: "Monday", value: 1 }]
                value: root.settingsManager.calendarWeekStart
                onChanged: next => root.save("calendarWeekStart", next)
            }
        }
    }

    Component {
        id: wallpaper
        ColumnLayout {
            spacing: 7
            Settings.RealWallSection {
                theme: root.theme
                settingsManager: root.settingsManager
                onChanged: (key, value) => root.save(key, value)
            }
            Loader {
                Layout.fillWidth: true
                active: !(root.settingsManager.realWallEnabled && Theme.Lilith.realWallSupported)
                visible: active
                sourceComponent: Settings.WallpaperPlaybackSection {
                    theme: root.theme
                    settingsManager: root.settingsManager
                    onChanged: (key, value) => root.save(key, value)
                }
            }
        }
    }

    Component {
        id: sound
        ColumnLayout {
            spacing: 7
            Settings.SettingSlider {
                theme: root.theme
                label: "Volume step"
                from: 1
                to: 10
                suffix: "%"
                value: root.settingsManager.volumeStep
                onChanged: next => root.save("volumeStep", next)
            }
            Settings.SettingSlider {
                theme: root.theme
                label: "Volume limit"
                from: 100
                to: 150
                step: 5
                suffix: "%"
                value: root.settingsManager.volumeMax
                onChanged: next => root.save("volumeMax", next)
            }
            Settings.SoundSection {
                theme: root.theme
                label: "Notification sound"
                currentSound: root.settingsManager.notificationSound
                folderPath: Theme.Paths.soundsDir
                onApplySound: name => root.save("notificationSound", name)
            }
            Settings.SoundSection {
                theme: root.theme
                label: "Timer sound"
                currentSound: root.settingsManager.timerSound
                folderPath: Theme.Paths.timerSoundsDir
                onApplySound: name => root.save("timerSound", name)
            }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: root.theme.rasterDeep }
            Settings.SettingToggle {
                theme: root.theme
                label: "Do not disturb"
                value: !root.settingsManager.notificationsEnabled
                onChanged: next => root.save("notificationsEnabled", !next)
            }
            Settings.SettingToggle {
                theme: root.theme
                label: "Hide notifications in fullscreen"
                value: root.settingsManager.notificationSuppressOnFullscreen
                onChanged: next => root.save("notificationSuppressOnFullscreen", next)
            }
            Settings.SettingSlider {
                theme: root.theme
                label: "Notification timeout"
                from: 0
                to: 30
                suffix: "s"
                zeroLabel: "Never"
                value: root.settingsManager.notificationPopupTimeout / 1000
                onChanged: next => root.save("notificationPopupTimeout", next * 1000)
            }
        }
    }

    Component {
        id: wifi
        Column {
            spacing: 6
            Managers.WiFiManager { id: radio }
            Managers.AirplaneManager { id: airplane; active: false }
            Process {
                command: ["sh", "-c", "for d in /sys/class/power_supply/BAT*; do [ -d \"$d\" ] && exit 0; done; exit 1"]
                running: true
                onExited: code => airplane.active = code === 0
            }
            Settings.SettingToggle {
                width: parent.width
                visible: airplane.active
                enabled: !airplane.airplaneToggleProcess.running
                theme: root.theme
                label: "Airplane mode"
                detail: "Turns off Wi-Fi and Bluetooth"
                value: airplane.isEnabled
                onChanged: airplane.toggle()
            }
            Settings.WifiSection { theme: root.theme; wifiManager: radio }
            Settings.KnownNetworksSection { theme: root.theme; wifiManager: radio }
        }
    }

    Component {
        id: bluetooth
        Settings.BluetoothSection {
            theme: root.theme
            bluetoothManager: Managers.BluetoothManager {}
        }
    }

    Component {
        id: idle
        ColumnLayout {
            spacing: 7
            Settings.SettingSlider {
                theme: root.theme
                label: "Lock screen after"
                from: 1
                to: 30
                suffix: "m"
                value: root.settingsManager.lockTimerMinutes
                onChanged: next => root.save("lockTimerMinutes", next)
            }
            Settings.SettingSlider {
                theme: root.theme
                label: "Turn screen off after"
                from: 0
                to: 60
                suffix: "m"
                zeroLabel: "Off"
                value: root.settingsManager.idleDpmsMinutes
                onChanged: next => root.save("idleDpmsMinutes", next)
            }
            Settings.SettingSlider {
                theme: root.theme
                label: "Sleep after"
                from: 0
                to: 120
                suffix: "m"
                zeroLabel: "Off"
                value: root.settingsManager.idleSuspendMinutes
                onChanged: next => root.save("idleSuspendMinutes", next)
            }
            Settings.SettingToggle {
                theme: root.theme
                label: "Show calendar events on lock screen"
                value: root.settingsManager.lockShowEvents
                onChanged: next => root.save("lockShowEvents", next)
            }
        }
    }

    Component {
        id: system
        ColumnLayout {
            spacing: 7
            Settings.SettingRow {
                theme: root.theme
                label: "Terminal command"
                detail: "Used by the app launcher"
                Settings.SettingField {
                    theme: root.theme
                    Layout.preferredWidth: 200
                    Accessible.name: "Terminal command"
                    text: root.settingsManager.launcherTerminal
                    onEditingFinished: {
                        if (!text.trim()) text = "foot"
                        root.save("launcherTerminal", text)
                    }
                }
            }
            Settings.DisplayMonitorSection {
                theme: root.theme
                settingsManager: root.settingsManager
                onPicked: name => root.save("displayMonitor", name)
            }
        }
    }

    Component {
        id: keyboard
        Settings.KeybindsSection {
            theme: root.theme
            settingsManager: root.settingsManager
            height: root.height - 84
        }
    }
}
