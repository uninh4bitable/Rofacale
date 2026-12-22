pragma ComponentBehavior: Bound

import QtQuick
import "../content" as Content
import "../../lib" as Theme

Item {
    id: root

    required property var audioManagerRef
    required property var brightnessManagerRef
    required property var cavaManagerRef
    required property var clipboardManagerRef
    required property var iconsRef
    required property var micCavaManagerRef
    required property var modeManagerRef
    required property var musicPlayerManagerRef
    required property var notificationManagerRef
    required property var screenshotManagerRef
    required property var screenRecorderManagerRef
    required property var settingsManagerRef
    required property var themeRef
    required property var timerManagerRef
    required property var typoRef
    required property var wallpaperManagerRef

    readonly property var launcherItem: appLauncherLoader.page
    readonly property var wifiItem: wifiLoader.page
    readonly property var bookmarksItem: bookmarksPanel.item
    readonly property bool wallpaperPickerLoaded: wallpaperPanel.active

    // Keep compiled components available for the first frame and for synchronous
    // launcher-query IPC. Only the current page and unfinished exits own objects.
    component Panel: Loader {
        required property string mode

        readonly property bool open: root.modeManagerRef.isMode(mode)
        readonly property var page: status === Loader.Ready ? item : null
        readonly property bool needed: open || !!page?.keepAlive

        anchors.fill: parent
        active: false
        enabled: open
        z: open ? 2 : 1

        // Unwind the last opacity or process signal before destroying its sender.
        // A reopen in the same event loop turn keeps the original instance.
        function release() {
            if (!needed) active = false
        }

        onNeededChanged: {
            if (needed) active = true
            else Qt.callLater(release)
        }
    }

    Loader {
        id: bookmarksPanel
        anchors.fill: parent
        z: 2
        readonly property bool open: root.modeManagerRef.isMode("bookmarks")
        enabled: open
        opacity: open ? 1 : 0
        active: Theme.Lilith.active && (open || opacity > 0)
        scale: Theme.Motion.reduced ? 1 : 0.96 + 0.04 * opacity
        Behavior on opacity {
            NumberAnimation {
                duration: Theme.Motion.reduced ? 0 : bookmarksPanel.open ? Theme.Motion.gentle : Theme.Motion.micro
                easing.type: Theme.Motion.easeMove
            }
        }
        sourceComponent: Content.BookmarksContent {
            modeManager: root.modeManagerRef
            theme: root.themeRef
        }
    }

    Panel {
        mode: "timer"
        sourceComponent: Content.TimerContent {
            modeManager: root.modeManagerRef
            theme: root.themeRef
            timerManager: root.timerManagerRef
        }
    }

    Panel {
        mode: "music"
        sourceComponent: Content.MusicPlayerContent {
            modeManager: root.modeManagerRef
            theme: root.themeRef
            musicManager: root.musicPlayerManagerRef
            cavaManager: root.cavaManagerRef
            icons: root.iconsRef
        }
    }

    Panel {
        id: appLauncherLoader
        mode: "launcher"
        sourceComponent: Content.AppLauncherContent {
            modeManager: root.modeManagerRef
            theme: root.themeRef
            icons: root.iconsRef
            typo: root.typoRef
            settingsManager: root.settingsManagerRef
        }
    }

    Panel {
        mode: "volume"
        sourceComponent: Content.VolumeContent {
            modeManager: root.modeManagerRef
            theme: root.themeRef
            audioManager: root.audioManagerRef
            cavaManager: root.cavaManagerRef
            micCavaManager: root.micCavaManagerRef
            musicPlayerManager: root.musicPlayerManagerRef
            settingsManager: root.settingsManagerRef
            typo: root.typoRef
        }
    }

    Loader {
        anchors.fill: parent
        z: 2
        id: profilePanel
        readonly property bool open: root.modeManagerRef.isMode("power-profile")
        enabled: open
        opacity: open ? 1 : 0
        active: open || opacity > 0
        scale: Theme.Motion.reduced ? 1 : 0.96 + 0.04 * opacity
        Behavior on opacity {
            NumberAnimation {
                duration: Theme.Motion.reduced ? 0 : profilePanel.open ? Theme.Motion.gentle : Theme.Motion.micro
                easing.type: Theme.Motion.easeMove
            }
        }
        sourceComponent: Content.PowerProfileContent {
            modeManager: root.modeManagerRef
            theme: root.themeRef
        }
    }

    Loader {
        anchors.fill: parent
        z: 2
        id: displayPanel
        readonly property bool open: root.modeManagerRef.isMode("display")
        enabled: open
        opacity: open ? 1 : 0
        active: open || opacity > 0
        scale: Theme.Motion.reduced ? 1 : 0.96 + 0.04 * opacity
        Behavior on opacity {
            NumberAnimation {
                duration: Theme.Motion.reduced ? 0 : displayPanel.open ? Theme.Motion.gentle : Theme.Motion.micro
                easing.type: Theme.Motion.easeMove
            }
        }
        sourceComponent: Content.DisplayContent {
            modeManager: root.modeManagerRef
            theme: root.themeRef
        }
    }

    Panel {
        mode: "brightness"
        sourceComponent: Content.BrightnessContent {
            modeManager: root.modeManagerRef
            theme: root.themeRef
            brightnessManager: root.brightnessManagerRef
            typo: root.typoRef
        }
    }

    Panel {
        mode: "notification"
        sourceComponent: Content.NotificationContent {
            modeManager: root.modeManagerRef
            theme: root.themeRef
            notificationManager: root.notificationManagerRef
            icons: root.iconsRef
            settingsManager: root.settingsManagerRef
        }
    }

    Panel {
        id: wifiLoader
        mode: "wifi"
        sourceComponent: Content.WiFiContent {
            modeManager: root.modeManagerRef
            theme: root.themeRef
            icons: root.iconsRef
        }
    }

    Panel {
        mode: "bluetooth"
        sourceComponent: Content.BluetoothContent {
            modeManager: root.modeManagerRef
            theme: root.themeRef
            icons: root.iconsRef
        }
    }

    Panel {
        id: wallpaperPanel
        mode: "wallpaper"
        sourceComponent: Content.WallpaperContent {
            modeManager: root.modeManagerRef
            theme: root.themeRef
            wallpaperManager: root.wallpaperManagerRef
            icons: root.iconsRef
        }
    }

    Panel {
        mode: "screenshot-gallery"
        sourceComponent: Content.ScreenshotGalleryContent {
            modeManager: root.modeManagerRef
            theme: root.themeRef
            screenshotManager: root.screenshotManagerRef
        }
    }

    Panel {
        mode: "screenshot-menu"
        sourceComponent: Content.ScreenshotMenuContent {
            modeManager: root.modeManagerRef
            theme: root.themeRef
            screenshotManager: root.screenshotManagerRef
            icons: root.iconsRef
        }
    }

    Panel {
        mode: "screen-recorder"
        sourceComponent: Content.ScreenRecorderContent {
            modeManager: root.modeManagerRef
            theme: root.themeRef
            recorder: root.screenRecorderManagerRef
        }
    }

    Panel {
        mode: "recordings"
        sourceComponent: Content.RecordingGalleryContent {
            modeManager: root.modeManagerRef
            theme: root.themeRef
            recorder: root.screenRecorderManagerRef
        }
    }

    Panel {
        mode: "clipboard"
        sourceComponent: Content.ClipboardContent {
            modeManager: root.modeManagerRef
            theme: root.themeRef
            clipboardManager: root.clipboardManagerRef
            icons: root.iconsRef
        }
    }
}
