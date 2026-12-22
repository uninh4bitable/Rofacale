import QtQuick
import QtQuick.Layouts
import "../ui" as UI
import "./left" as Left
import "./right" as Right
import "./canvas" as Canvas

RowLayout {
    id: root

    required property UI.TrayMenu trayMenu
    required property var theme
    required property var typo
    required property bool sampling
    required property bool shown
    required property var modeManager
    required property var settingsManager
    required property var audioManager
    required property var timerManager
    required property var notificationManager
    required property var batteryManager
    required property var idleInhibitorManager
    required property var screenRecorderManager

    spacing: Math.round(root.modeManager.compactText / 2)

    Canvas.CanvasCoords {
        theme: root.theme
        modeManager: root.modeManager
    }

    Canvas.BarDivider { color: root.theme.rasterMuted }

    Canvas.SystemUsage {
        theme: root.theme
        sampling: root.sampling
    }

    Canvas.BarDivider { color: root.theme.rasterMuted }

    Left.VolumeIndicator {
        theme: root.theme
        modeManager: root.modeManager
        audioManager: root.audioManager
    }

    Right.IdleInhibitorToggle {
        theme: root.theme
        modeManager: root.modeManager
        idleInhibitorManager: root.idleInhibitorManager
    }

    Right.NightLightButton {
        theme: root.theme
        modeManager: root.modeManager
    }

    Right.GameModeButton {
        theme: root.theme
        modeManager: root.modeManager
    }

    Right.PowerProfileButton {
        theme: root.theme
        modeManager: root.modeManager
        batteryManager: root.batteryManager
    }

    Right.NotificationIcon {
        theme: root.theme
        modeManager: root.modeManager
        notificationManager: root.notificationManager
    }

    Left.ScreenRecordButton {
        theme: root.theme
        modeManager: root.modeManager
        recorder: root.screenRecorderManager
    }

    UI.Tray {
        opensTowardRight: false
        modeManager: root.modeManager
        theme: root.theme
        trayMenu: root.trayMenu
    }

    Left.TimerPill {
        theme: root.theme
        typo: root.typo
        modeManager: root.modeManager
        timerManager: root.timerManager
    }

    Canvas.BarDivider { color: root.theme.rasterMuted }

    Canvas.CanvasClock {
        theme: root.theme
        modeManager: root.modeManager
        settingsManager: root.settingsManager
        shown: root.shown
    }
}
