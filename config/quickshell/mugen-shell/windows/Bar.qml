import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.SystemTray
import "../components/ui" as UI
import "../components/common" as Common
import "../components/content" as Content
import "../components/managers" as Managers
import "../components/bar" as BarComponents
import "../lib" as Theme

PanelWindow {
    id: barWindow

    // From shell.qml: Caffeine's state, kept across hot reloads.
    property QtObject caffeineState: null

    // SettingsManager lives inside this window, so the monitor choice can only resolve here.
    function screenByName(name) {
        if (!name || name === "") return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
        for (let i = 0; i < Quickshell.screens.length; i++) {
            if (Quickshell.screens[i].name === name) return Quickshell.screens[i]
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    }
    screen: screenByName(settingsManager.initialDisplayMonitor)

    // Lilith: one thin strip at the bottom centre of an infinite canvas, as wide as its content
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    // Overlay so panels ride above fullscreen apps; with none open the bar hides entirely.
    WlrLayershell.namespace: "quickshell"
    WlrLayershell.layer: WlrLayer.Overlay

    // The bar's output by name, not through barWindow.screen: hiding the window for a fullscreen
    // app re-notifies `screen` synchronously, which re-entered fullscreenActive (binding loop).
    readonly property string outputName: {
        const s = screenByName(settingsManager.initialDisplayMonitor)
        return s ? s.name : ""
    }
    // Under Lilith: a fullscreen window shown on this output's active tags.
    readonly property bool fullscreenActive: {
        if (!Theme.Lilith.active || barWindow.outputName === "") return false
        const out = Theme.Lilith.outputNamed(barWindow.outputName)
        if (!out) return false
        for (const c of Theme.Lilith.clients)
            if (c.fullscreen && c.fullscreen_presented !== false && c.output === out.name && (c.tags & out.active)) return true
        return false
    }
    readonly property bool fullscreenHidden: fullscreenActive && modeManager.isMode("normal")

    readonly property bool lockHidden: lockHide.lockHidden

    readonly property bool barHidden: fullscreenHidden || lockHidden || autoHide.hidden

    // First touch of this singleton starts the StatusNotifier watcher, and apps need it while the Tray icon is hidden.
    readonly property var trayService: SystemTray

    BarComponents.AutoHide {
        id: autoHide
        enabled: settingsManager.barAutoHide
        held: !modeManager.isMode("normal") || trayExtension.visible
        stripHovered: revealStripHover.hovered
        barHovered: barBodyHover.hovered
        suspended: barWindow.fullscreenHidden || barWindow.lockHidden
    }

    implicitHeight: modeManager.normalBarSize.height
    // Not lock-aware: dropping the zone reflows tiled windows, which session_lock_xray makes visible.
    exclusiveZone: (fullscreenHidden || settingsManager.barAutoHide) ? 0 : modeManager.normalBarSize.height
    // The lock path fades to zero instead of unmapping: an unmapped layer has no exclusive zone.
    visible: !fullscreenHidden
    // Quickshell never re-creates a layer surface the compositor closed because its output went away.
    onScreenChanged: Qt.callLater(barWindow.restoreClosedSurface)
    function restoreClosedSurface() {
        if (barWindow.visible || barWindow.fullscreenHidden || !Quickshell.screens.some(s => s === barWindow.screen && s.name !== "")) return
        barWindow.visible = false
        barWindow.visible = Qt.binding(() => !barWindow.fullscreenHidden)
    }
    readonly property bool trayWantsKeys: trayExtension.opened && trayExtension.available && visible
    focusable: modeManager.wantsKeyboard || trayWantsKeys
    color: "transparent"

    Item {
        id: escKeyHandler
        anchors.fill: parent
        focus: false

        Keys.onPressed: (event) => {
            if (modeManager.isMode("normal")) {
                event.accepted = false
                return
            }

            if (event.key === Qt.Key_Escape) {
                modeManager.closeAllModes()
                event.accepted = true
                return
            }

            modeManager.bump()

            // Music and brightness never take focus, and the launcher takes it only when focusTimer fires.
            if (modeManager.isMode("launcher") && barPanels.launcherItem
                    && (barPanels.launcherItem as Content.AppLauncherContent).forwardKeyToSearch(event)) {
                event.accepted = true
                return
            }

            if (modeManager.isMode("bookmarks") && barPanels.bookmarksItem
                    && barPanels.bookmarksItem.handleKey(event)) {
                event.accepted = true
                return
            }

            if (modeManager.isMode("music") && musicPlayerManager) {
                if (event.key === Qt.Key_Space) {
                    musicPlayerManager.playPause()
                    event.accepted = true
                    return
                }
                if (event.key === Qt.Key_Left) {
                    musicPlayerManager.previous()
                    event.accepted = true
                    return
                }
                if (event.key === Qt.Key_Right) {
                    musicPlayerManager.next()
                    event.accepted = true
                    return
                }
            }

            if (modeManager.isMode("brightness") && brightnessManager) {
                let step = (event.modifiers & Qt.ShiftModifier) ? 10 : 2
                if (event.key === Qt.Key_Up || event.key === Qt.Key_Right) {
                    brightnessManager.bump(step)
                    event.accepted = true
                    return
                }
                if (event.key === Qt.Key_Down || event.key === Qt.Key_Left) {
                    brightnessManager.bump(-step)
                    event.accepted = true
                    return
                }
            }

            event.accepted = false
        }
    }

    Connections {
        target: modeManager
        function onCurrentModeChanged() {
            // Every open, not just IPC: a click focuses the surface but leaves QML focus elsewhere, so Escape dies.
            if (modeManager.wantsKeyboard) {
                // PanelWindow has no requestActivate(); focusable + keyboard focus give focus, then push inward.
                Qt.callLater(() => {
                    escKeyHandler.forceActiveFocus()
                })
            }
        }
    }

    Connections {
        target: barPanels.bookmarksItem
        ignoreUnknownSignals: true
        function onFocusReleased() { escKeyHandler.forceActiveFocus() }
    }

    property alias notificationManager: notificationManager

    readonly property bool autoCloseEligible: !modeManager.isMode("normal")
        && !modeManager.isMode("notification-popup")
        && settingsManager.autoCloseTimerInterval > 0
        && (!modeManager.isMode("wifi") || (barPanels.wifiItem && !barPanels.wifiItem.hasDraft))
        && !panelPointer.active

    Timer {
        id: autoCloseTimer
        interval: settingsManager.autoCloseTimerInterval > 0 ? settingsManager.autoCloseTimerInterval : 60000
        repeat: false
        running: barWindow.autoCloseEligible
        onTriggered: {
            if (!modeManager.isMode("normal")) modeManager.closeAllModes()
        }
    }

    Connections {
        target: modeManager
        function onInteraction() {
            if (barWindow.autoCloseEligible) autoCloseTimer.restart()
        }
    }

    // Input follows the animated body, not the stepped window, so the gap left while shrinking
    // stays click-through instead of swallowing presses meant for the app underneath.
    mask: Region {
        id: inputMask
        // Downward (glass) the menu hangs from the bar's lower edge; upward (canvas) it is the same
        // shape mirrored about the bar's centre line, rising from the upper edge.
        readonly property bool up: trayExtension.upward
        readonly property real trayTop: up ? trayExtension.y : trayExtension.y + trayExtension.contour.barHeight
        readonly property real collarBottom: up ? trayTop - trayExtension.contour.collar : trayTop + trayExtension.contour.collar
        // The canvas layer spans the output but only the strip itself takes input, so the canvas
        // beside it stays draggable and clickable.
        item: autoHide.hidden ? revealStrip : surfaceHit
        // A still pointer on the strip would get a Leave while the body slides in under it, and the bar would hide again.
        Region { item: autoHide.enabled ? revealStrip : null }
        Region {
            // Only the collar reaches into the shoulders. Keep the desktop beside the rows clickable.
            x: Math.floor(trayExtension.x + trayExtension.contour.hitLeft)
            y: Math.floor(Math.min(inputMask.trayTop, inputMask.collarBottom))
            width: barWindow.trayWantsKeys ? Math.ceil(trayExtension.x + trayExtension.contour.hitRight) - x : 0
            height: barWindow.trayWantsKeys ? Math.ceil(Math.max(inputMask.trayTop, inputMask.collarBottom)) - y : 0
        }
        Region {
            readonly property real farEdge: inputMask.up ? inputMask.trayTop - trayExtension.contour.hitBottom
                                                         : inputMask.trayTop + trayExtension.contour.hitBottom
            x: Math.floor(trayExtension.x + trayExtension.contour.bodyHitLeft)
            y: Math.floor(Math.min(inputMask.collarBottom, farEdge))
            width: barWindow.trayWantsKeys ? Math.ceil(trayExtension.x + trayExtension.contour.bodyHitRight) - x : 0
            height: barWindow.trayWantsKeys ? Math.ceil(Math.max(inputMask.collarBottom, farEdge)) - y : 0
            topLeftRadius: inputMask.up ? Math.round(trayExtension.contour.toe) : 0
            topRightRadius: topLeftRadius
            bottomLeftRadius: inputMask.up ? 0 : Math.round(trayExtension.contour.toe)
            bottomRightRadius: bottomLeftRadius
        }
    }

    Item {
        id: revealStrip
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        // Canvas: only under the strip, so the bottom edge beside it still drags the canvas.
        anchors.leftMargin: modeManager.normalBarSize.leftMargin
        anchors.rightMargin: modeManager.normalBarSize.rightMargin
        height: autoHide.stripHeight
        visible: autoHide.enabled

        HoverHandler { id: revealStripHover }
    }

    // Canvas: anchored at the bottom, so room for the menu is counted from the bar up, never
    // from trayExtension.y, which itself moves as the window grows.
    readonly property int targetHeight: Math.max(modeManager.currentBarSize.height,
        !trayExtension.visible ? 0
        : Math.ceil(modeManager.normalBarSize.height + trayExtension.maxMenuHeight))
    onTargetHeightChanged: if (targetHeight > implicitHeight) implicitHeight = targetHeight

    // The screen, not the window: hidden over a fullscreen app the window is 0 wide, and panels opened from there would lay out at scale 0.
    Theme.ModeManager {
        id: modeManager
        screenWidth: barWindow.screen ? barWindow.screen.width : barWindow.width
        settingsManager: settingsManager
        wallpaperPicker: !realWall.enabled
        compactContentWidth: canvasSection.implicitWidth + 2 * contentRow.sidePadding
    }

    Theme.Colors {
        id: theme
    }

    readonly property var themeRef: theme

    Theme.Typography { id: typo }

    // Thunar, GTK menus and folder icons follow this palette.
    Managers.AppThemeExport {
        theme: theme
        fontFamily: typo.fontFamily
        wallpaperPath: barWindow.wallpaperManager?.currentWallpaperPath ?? ""
        realWall: realWall.enabled
        wallpaperLook: settingsManager.wallpaperAscii ? "ascii"
            : settingsManager.wallpaperTint ? "tint" : "original"
        greeterSettings: ({
            clock24: settingsManager.clockShow24Hour,
            clockSeconds: settingsManager.clockShowSeconds,
            reduceMotion: settingsManager.reduceMotion,
            motionScale: settingsManager.animationDurationMultiplier
        })
    }

    Theme.IconProvider { id: icons }

    Theme.SettingsManager { id: settingsManager }

    Theme.TimerManager { id: timerManager }

    BarComponents.TimerAlertSound {
        timerManagerRef: timerManager
        modeManagerRef: modeManager
        settingsManagerRef: settingsManager
    }

    Managers.AudioManager { id: audioManager }

    Managers.BrightnessManager { id: brightnessManager }

    Managers.MusicPlayerManager {
        id: musicPlayerManager
        positionWanted: modeManager.isMode("music")
    }

    Theme.IpcRouter {
        audioManager: audioManager
        musicPlayerManager: musicPlayerManager
        modeManager: modeManager
        brightnessManager: brightnessManager
        wallpaperManager: barWindow.wallpaperManager
        notificationManager: notificationManager
        timerManager: timerManager
        settingsManager: settingsManager
    }

    BarComponents.LockHide {
        id: lockHide
        modeManagerRef: modeManager
    }

    // On contentItem, so surface.opacity and its Behavior stay untouched.
    Binding {
        target: barWindow.contentItem
        property: "opacity"
        value: lockHide.lockOpacity
    }

    IdleMonitor {
        id: ambientIdle
        timeout: 90
        respectInhibitors: false
    }

    Binding {
        target: Theme.Motion
        property: "ambientPaused"
        value: ambientIdle.isIdle || barWindow.barHidden
    }

    IpcHandler {
        target: "bar"

        function rect(): string {
            if (!barWindow.screen)
                return JSON.stringify({ hidden: true })
            const screenName = barWindow.screen.name
            // An auto-hiding bar may be gone by unlock, so the lock fades on this monitor rather than morphing out of the bar.
            if (barWindow.barHidden || autoHide.enabled)
                return JSON.stringify({ hidden: true, screen: screenName })

            const w = Math.round(surface.width)
            const h = Math.round(surface.height)
            if (w <= 0 || h <= 0) return JSON.stringify({ hidden: true })

            const n = modeManager.normalBarSize
            const nw = Math.round(barWindow.width - n.leftMargin - n.rightMargin)
            const nh = Math.round(n.height - n.topMargin - n.bottomMargin)
            const y = barWindow.screen.height - barWindow.height + surface.mapToItem(null, 0, 0).y
            const exitY = barWindow.screen.height - n.height + n.topMargin
            return JSON.stringify({
                screen: screenName,
                x: Math.round(surface.x), y: Math.round(y),
                w: w, h: h,
                opacity: Number(surface.opacity.toFixed(2)),
                surfaceColor: String(surface.baseColor),
                surfaceBorder: surface.showBorder,
                exitX: Math.round(n.leftMargin), exitY: Math.round(exitY),
                exitW: nw, exitH: nh
            })
        }

        function hide(pid: int): string {
            lockHide.hide(pid)
            return "ok"
        }

        // Not `show`: IpcHandler resolves that against QObject and answers with its handler listing.
        function restore(): string {
            lockHide.showAfterLock()
            return "ok"
        }
    }

    Managers.RealWallManager {
        id: realWall
        settingsManager: settingsManager
    }

    // The picture wallpaper's services: gone while Real Wall is on. An open picker closes first.
    LazyLoader {
        id: wallpaperLoader
        active: realWall.pictures || barPanels.wallpaperPickerLoaded
        Managers.WallpaperManager {}
    }
    readonly property var wallpaperManager: wallpaperLoader.item

    LazyLoader {
        active: realWall.pictures
        Managers.WallpaperPlayback {
            settingsManager: realWall.settingsManager
            // Lilith has no foreign-toplevel protocol; its socket state carries the same two facts.
            toplevels: videoPath ? Theme.Lilith.clients.map(c => ({ fullscreen: c.fullscreen === true && c.fullscreen_presented !== false, appId: c.app_id })) : []
            readonly property string current: barWindow.wallpaperManager?.currentWallpaperPath ?? ""
            videoPath: barWindow.wallpaperManager?.isVideoFile(current) ? current : ""
        }
    }

    Managers.IdleInhibitorManager {
        id: idleInhibitorManager
        store: barWindow.caffeineState
    }




    Managers.BatteryManager { id: batteryManager }

    Managers.ClipboardManager { id: clipboardManager }

    Managers.ScreenshotManager { id: screenshotManager }

    Managers.ScreenRecorderManager {
        id: screenRecorderManager
        settingsManager: settingsManager
        notificationManager: notificationManager
        monitorName: barWindow.screen ? barWindow.screen.name : ""
        monitorWidth: barWindow.screen ? barWindow.screen.width : 0
        monitorHeight: barWindow.screen ? barWindow.screen.height : 0
        // Bound here, not in the panels: a panel's own Binding dies with its Loader and leaves these set.
        clockWanted: modeManager.isMode("screen-recorder")
        thumbsWanted: modeManager.isMode("recordings")
    }

    Managers.CavaManager {
        id: cavaManager

        available: audioManager.isAvailable
        isActive: modeManager.isMode("volume")
            || modeManager.isMode("music")
    }

    Managers.CavaManager {
        id: micCavaManager
        source: "mic"
        available: audioManager.micAvailable
    }

    Managers.NotificationManager {
        id: notificationManager
        settingsManager: settingsManager
        holdOrdinary: barWindow.fullscreenActive && settingsManager.notificationSuppressOnFullscreen
    }

    UI.TrayMenu {
        id: trayExtension
        z: -1
        x: surface.x
        y: barBody.y + surface.y
        Keys.onPressed: event => { event.accepted = trayExtension.handleKey(event) }
        onOpenedChanged: {
            if (opened) Qt.callLater(() => {
                if (barWindow.trayWantsKeys) trayExtension.forceActiveFocus(Qt.PopupFocusReason)
            })
        }
        barSurface: surface
        theme: barWindow.themeRef
        modeManager: modeManager
        available: modeManager.isMode("normal") && !barWindow.lockHidden && !barWindow.fullscreenHidden
        upward: true
        maxMenuHeight: !barWindow.screen ? 0
            : Math.max(0, Math.min(barWindow.screen.height * 0.70,
                barWindow.screen.height - modeManager.normalBarSize.height))
    }

    // Observe presses passively inside the layer.
    // so another bar widget receives the same press that dismisses the menu.
    Item {
        anchors.fill: parent
        z: 12
        PointHandler {
            enabled: barWindow.trayWantsKeys
            acceptedButtons: Qt.AllButtons
            onActiveChanged: {
                if (!active) return
                const p = point.scenePosition
                const tray = trayExtension.owner ? trayExtension.owner.tray : null
                if ((!tray || !tray.containsIconAt(p.x, p.y)) && !trayExtension.containsScenePoint(p.x, p.y))
                    trayExtension.dismiss()
            }
        }
    }

    // The window is the layer-shell surface, and resizing it costs a frame, so the visible
    // geometry animates here while the window only steps.
    Item {
        id: barBody
        anchors.left: parent.left
        anchors.right: parent.right
        // Canvas: pinned to the bottom edge, so a panel grows upward from the strip; auto-hide
        // slides it down instead of up.
        anchors.bottom: parent.bottom
        height: modeManager.currentBarSize.height
        transform: Translate {
            y: autoHide.hidden ? modeManager.normalBarSize.height : 0
            Behavior on y {
                NumberAnimation {
                    duration: Theme.Motion.standard
                    easing.type: Theme.Motion.easeOut
                }
            }
        }

        Behavior on height {
            NumberAnimation {
                duration: Theme.Motion.sweep
                easing.type: Easing.OutExpo
            }
        }


        HoverHandler { id: barBodyHover }

        // Qt re-delivers a resting pointer's position every frame while anything animates, so only real motion counts.
        HoverHandler {
            id: panelHover
            enabled: !modeManager.isMode("normal")
            property point lastScene: Qt.point(-1, -1)
            onPointChanged: {
                const p = panelHover.point.scenePosition
                if (p.x === panelHover.lastScene.x && p.y === panelHover.lastScene.y) return
                panelHover.lastScene = p
                modeManager.bump()
            }
        }

        Keys.onShortcutOverride: (event) => {
            modeManager.bump()
            event.accepted = false
        }

        // Topmost and passive, so it sees the presses, drags and wheels that the panel's own items accept.
        Item {
            anchors.fill: parent
            z: 10

            PointHandler {
                id: panelPointer
                enabled: !modeManager.isMode("normal")
                acceptedButtons: Qt.AllButtons
                onPointChanged: modeManager.bump()
            }

            WheelHandler {
                target: null
                blocking: false
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                enabled: !modeManager.isMode("normal")
                onWheel: modeManager.bump()
            }

            WheelHandler {
                target: null
                blocking: false
                orientation: Qt.Horizontal
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                enabled: !modeManager.isMode("normal")
                onWheel: modeManager.bump()
            }
        }

        // The strip's input area. Not the surface itself: that hides while the tray menu draws
        // the bar, and the pointer would then leave the layer and close the menu.
        Item {
            id: surfaceHit
            anchors.fill: surface
        }

        UI.MugenSurface {
            id: surface
            visible: !trayExtension.visible

            anchors.fill: parent
            anchors.topMargin: modeManager.currentBarSize.topMargin
            anchors.bottomMargin: modeManager.currentBarSize.bottomMargin
            // The canvas strip changes width with its text (the camera field). Growing waits for
            // nothing, or the eased edge would clip the clock for a few frames; shrinking eases.
            // Panel morphs (any other mode) ease both ways as before.
            readonly property bool stepGrow: modeManager.isMode("normal")
            property real leftEased: modeManager.currentBarSize.leftMargin
            property real rightEased: modeManager.currentBarSize.rightMargin
            anchors.leftMargin: stepGrow ? Math.min(leftEased, modeManager.currentBarSize.leftMargin) : leftEased
            anchors.rightMargin: stepGrow ? Math.min(rightEased, modeManager.currentBarSize.rightMargin) : rightEased

            z: 0
            baseColor: theme.configuredFace
            theme: theme
            borderColor: theme.rasterDeep
            border.width: stepGrow ? 2 : Theme.Style.rule

            // Pixel brackets mark the ends of the closed strip only.
            Repeater {
                model: surface.stepGrow ? 4 : 0
                delegate: Common.PixelGlyph {
                    required property int index
                    x: index === 1 || index === 2 ? surface.width - width : 0
                    y: index >= 2 ? surface.height - height : 0
                    rotation: index * 90
                    color: surface.theme.rasterSecondary
                    rows: ["#####", "#....", "#.#..", "#....", "#...."]
                }
            }

            Behavior on anchors.bottomMargin {
                NumberAnimation {
                    duration: Theme.Motion.sweep
                    easing.type: Easing.OutExpo
                }
            }

            Behavior on leftEased {
                NumberAnimation {
                    duration: Theme.Motion.sweep
                    easing.type: Easing.OutExpo
                }
            }

            Behavior on rightEased {
                NumberAnimation {
                    duration: Theme.Motion.sweep
                    easing.type: Easing.OutExpo
                }
            }

        }

        Item {
            id: contentClipContainer
            // The clip follows the rendered background on every frame of a mode switch.
            anchors.fill: surface
            clip: true
            z: 1

        RowLayout {
            id: contentRow
            // Canvas: half a character cell of air at each end, nothing else (the width is the content's).
            readonly property int sidePadding: Math.round(modeManager.compactText / 2)
            anchors.fill: parent
            anchors.leftMargin: sidePadding
            anchors.rightMargin: sidePadding
            spacing: 20

            property bool isFirstShow: true

            opacity: 0
            // Never bind visible here — it severs the binding and leaves the bar permanently empty.
            enabled: modeManager.isMode("normal")

            states: [
                State {
                    name: "visible"
                    when: modeManager.isMode("normal")
                    PropertyChanges { target: contentRow; opacity: 1.0 }
                }
            ]

            transitions: [
                Transition {
                    from: "visible"
                    to: ""
                    SequentialAnimation {
                        NumberAnimation {
                            property: "opacity"
                            duration: Theme.Motion.dur(70)
                            easing.type: Easing.OutCubic
                        }
                    }
                },
                Transition {
                    from: ""
                    to: "visible"
                    SequentialAnimation {
                        PauseAnimation {
                            duration: contentRow.isFirstShow ? 0 : Theme.Motion.gentle
                        }
                        NumberAnimation {
                            property: "opacity"
                            duration: contentRow.isFirstShow ? 0 : Theme.Motion.gentle
                            easing.type: Easing.InOutCubic
                        }
                        ScriptAction {
                            script: {
                                if (contentRow.isFirstShow) {
                                    contentRow.isFirstShow = false
                                }
                            }
                        }
                    }
                }
            ]

            BarComponents.BarSection {
                id: canvasSection
                trayMenu: trayExtension
                // Centred, so while the strip eases to a new width the items stay where they are.
                Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
                theme: theme
                typo: typo
                sampling: contentRow.enabled && !barWindow.barHidden
                shown: !barWindow.barHidden
                modeManager: modeManager
                settingsManager: settingsManager
                audioManager: audioManager
                timerManager: timerManager
                notificationManager: notificationManager
                batteryManager: batteryManager
                idleInhibitorManager: idleInhibitorManager
                screenRecorderManager: screenRecorderManager
            }

        }

            BarComponents.BarPanels {
                id: barPanels
                // The loader still works in bar coordinates while exits follow the shrinking face.
                x: -contentClipContainer.x
                y: -contentClipContainer.y
                width: barBody.width
                height: barBody.height
                z: 2
                audioManagerRef: audioManager
                brightnessManagerRef: brightnessManager
                cavaManagerRef: cavaManager
                clipboardManagerRef: clipboardManager
                iconsRef: icons
                micCavaManagerRef: micCavaManager
                modeManagerRef: modeManager
                musicPlayerManagerRef: musicPlayerManager
                notificationManagerRef: notificationManager
                screenshotManagerRef: screenshotManager
                screenRecorderManagerRef: screenRecorderManager
                settingsManagerRef: settingsManager
                themeRef: theme
                timerManagerRef: timerManager
                typoRef: typo
                wallpaperManagerRef: barWindow.wallpaperManager
            }

        }

        Content.NotificationPopupContent {
            id: notificationPopupContent
            anchors.fill: parent
            z: 3
            enabled: notificationPopupContent.modeManager.isMode("notification-popup")
            modeManager: modeManager
            notificationManager: notificationManager
            settingsManager: settingsManager
            fullscreenActive: barWindow.fullscreenActive
            theme: theme
            icons: icons
        }
    }
}
