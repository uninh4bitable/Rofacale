import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.SystemTray
import "../components/ui" as UI
import "../components/content" as Content
import "../components/managers" as Managers
import "../components/bar" as BarComponents
import "../components/common" as Common
import "../lib" as Theme

PanelWindow {
    id: barWindow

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
    // (docs/LILITH.md "Canvas bar"). Panels grow upward out of it. Hyprland keeps the glass bar.
    readonly property bool canvasBar: Theme.Lilith.active

    anchors.top: !canvasBar
    anchors.bottom: canvasBar
    anchors.left: true
    anchors.right: true

    // Overlay so panels ride above fullscreen apps; with none open the bar hides entirely.
    WlrLayershell.namespace: "quickshell"
    WlrLayershell.layer: WlrLayer.Overlay

    readonly property var hyprMonitor: barWindow.screen && !Theme.Lilith.active
        ? Hyprland.monitorFor(barWindow.screen)
        : null
    // The bar's output by name, not through barWindow.screen: hiding the window for a fullscreen
    // app re-notifies `screen` synchronously, which re-entered lilithFullscreen (binding loop).
    readonly property string outputName: {
        const s = screenByName(settingsManager.initialDisplayMonitor)
        return s ? s.name : ""
    }
    // Under Lilith: a fullscreen window shown on this output's active tags.
    readonly property bool lilithFullscreen: {
        if (!Theme.Lilith.active || barWindow.outputName === "") return false
        const out = Theme.Lilith.outputNamed(barWindow.outputName)
        if (!out) return false
        for (const c of Theme.Lilith.clients)
            if (c.fullscreen && c.output === out.name && (c.tags & out.active)) return true
        return false
    }
    readonly property bool fullscreenActive: Theme.Lilith.active ? lilithFullscreen
        : hyprMonitor && hyprMonitor.activeWorkspace
        ? hyprMonitor.activeWorkspace.hasFullscreen
        : false
    readonly property bool fullscreenHidden: fullscreenActive && modeManager.isMode("normal")

    readonly property bool lockHidden: lockHide.lockHidden

    readonly property bool barHidden: fullscreenHidden || lockHidden || autoHide.hidden

    readonly property bool aiThinking: (barPanels.aiItem ? barPanels.aiItem.streaming : false)
        || yuraMirror.yuraFloatThinking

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

    HyprlandFocusGrab {
        windows: [barWindow]
        // Clicking the bar does not hand the layer surface keyboard focus, so a panel that takes keys needs the grab.
        // A module open at lock time would leave a grab pulling focus toward an unmapped bar.
        // Hyprland only: Lilith has no focus-grab protocol and gives a focusable layer the keyboard.
        active: !Theme.Lilith.active && (modeManager.wantsKeyboard || barWindow.trayWantsKeys) && !barWindow.lockHidden
        onCleared: if (barWindow.trayWantsKeys) trayExtension.dismiss()
    }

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
                // PanelWindow has no requestActivate(); focusable + FocusGrab give focus, then push inward.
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

    // AI only counts down while quiet: no streamed reply, no unsent draft.
    readonly property bool aiQuiet: !yuraMirror.yuraFloatThinking
        && (!barPanels.aiItem
            || (!barPanels.aiItem.streaming && !barPanels.aiItem.hasDraft))
    readonly property bool wifiQuiet: !barPanels.wifiItem || !(barPanels.wifiItem as Content.WiFiContent).hasDraft
    readonly property bool autoCloseEligible: !modeManager.isMode("normal")
        && !modeManager.isMode("notification-popup")
        && settingsManager.autoCloseTimerInterval > 0
        && (!modeManager.isMode("ai") || aiQuiet)
        && (!modeManager.isMode("wifi") || wifiQuiet)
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
        item: autoHide.hidden ? revealStrip : barWindow.canvasBar ? surfaceHit : barBody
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
        anchors.top: barWindow.canvasBar ? undefined : parent.top
        anchors.bottom: barWindow.canvasBar ? parent.bottom : undefined
        anchors.left: parent.left
        anchors.right: parent.right
        // Canvas: only under the strip, so the bottom edge beside it still drags the canvas.
        anchors.leftMargin: barWindow.canvasBar ? modeManager.normalBarSize.leftMargin : 0
        anchors.rightMargin: barWindow.canvasBar ? modeManager.normalBarSize.rightMargin : 0
        height: autoHide.stripHeight
        visible: autoHide.enabled

        HoverHandler { id: revealStripHover }
    }

    // The layer only ever grows. A shrink cannot be made clean from QML: Hyprland applies the new layer size
    // on the commit that requests it and draws the old, taller buffer squashed into it until Qt has acked the
    // configure and drawn at the new size, so the bar shows as a thin strip for a frame or more (seen in a
    // user recording 2026-12-10, even with Hyprland's layer animation off). The cost of staying grown is
    // ~2x compositor GPU under ambient motion; see docs/reports/2026-12-10-shell-repair.md.
    // Canvas: anchored at the bottom, so room for the menu is counted from the bar up, never
    // from trayExtension.y, which itself moves as the window grows.
    readonly property int targetHeight: Math.max(modeManager.currentBarSize.height,
        !trayExtension.visible ? 0
        : barWindow.canvasBar ? Math.ceil(modeManager.normalBarSize.height + trayExtension.maxMenuHeight)
        : Math.ceil(trayExtension.y + surface.height + trayExtension.maxMenuHeight))
    onTargetHeightChanged: if (targetHeight > implicitHeight) implicitHeight = targetHeight

    // The screen, not the window: hidden over a fullscreen app the window is 0 wide, and panels opened from there would lay out at scale 0.
    Theme.ModeManager {
        id: modeManager
        screenWidth: barWindow.screen ? barWindow.screen.width : barWindow.width
        settingsManager: settingsManager
        compact: barWindow.canvasBar
        compactContentWidth: canvasSection.implicitWidth + 2 * contentRow.sidePadding
    }

    readonly property Component defaultModuleBackground: Component {
        Common.ModuleBackdrop {
            id: defaultBackdrop
            readonly property var pal: Theme.ModulePalettes.byId(settingsManager.moduleBackdropPalette)

            theme: barWindow.themeRef
            paletteMesh: true
            satMin: defaultBackdrop.pal.satMin
            satMax: defaultBackdrop.pal.satMax
            hueOffsets: defaultBackdrop.pal.hueOffsets
            strength: defaultBackdrop.pal.strength
            levels: defaultBackdrop.pal.levels
            sourceIndex: defaultBackdrop.pal.sourceIndex
        }
    }

    Theme.Colors {
        id: theme
        settings: settingsManager

        // A module backdrop hides the face entirely, so only judge the colour when none is up.
        windowTint: (crimsonWallpaper || settingsManager.barSurfaceCustom) && !surface.moduleBackground
            ? configuredFace : "transparent"
    }

    readonly property var themeRef: theme

    Theme.Typography { id: typo }

    // Thunar, GTK menus, folder icons and the screen-share picker follow this palette.
    Managers.AppThemeExport {
        theme: theme
        settings: settingsManager
        fontFamily: typo.fontFamily
    }

    Theme.IconProvider { id: icons }

    Theme.SettingsManager { id: settingsManager }

    Theme.AiBackend { id: aiBackend }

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
        fallbackAccent: theme.accent
        followArt: !Theme.Style.raster
        positionWanted: modeManager.isMode("music")
    }

    Theme.IpcRouter {
        audioManager: audioManager
        musicPlayerManager: musicPlayerManager
        modeManager: modeManager
        brightnessManager: brightnessManager
        wallpaperManager: wallpaperManager
        notificationManager: notificationManager
        theme: theme
        timerManager: timerManager
        settingsManager: settingsManager
        weatherManager: weatherManager
    }

    BarComponents.YuraMirror {
        id: yuraMirror
        barHidden: barWindow.barHidden
        modeManagerRef: modeManager
        orbHost: leftSection.orbItem || rightSection.orbItem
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

            // Rectangle clamps radius to half the shorter side, so the raw setting would climb with the card.
            const effective = Math.min(settingsManager.barRadius, Math.min(w, h) / 2)

            const n = modeManager.normalBarSize
            const nw = Math.round(barWindow.width - n.leftMargin - n.rightMargin)
            const nh = Math.round(n.height - n.topMargin - n.bottomMargin)
            const nEffective = Math.min(settingsManager.barRadius,
                                        Math.min(nw, nh) / 2)

            // A top-anchored layer with no margins, so window-local == monitor-local. The canvas
            // bar is bottom-anchored: its layer starts screen height minus layer height down, and
            // the resting strip sits at the bottom of that.
            const y = barWindow.canvasBar
                ? barWindow.screen.height - barWindow.height + surface.mapToItem(null, 0, 0).y
                : surface.y
            const exitY = barWindow.canvasBar
                ? barWindow.screen.height - n.height + n.topMargin
                : n.topMargin
            return JSON.stringify({
                screen: screenName,
                x: Math.round(surface.x), y: Math.round(y),
                w: w, h: h,
                radius: Math.round(effective),
                opacity: Number(surface.opacity.toFixed(2)),
                themeMode: theme.themeMode === "light" ? "light" : "dark",
                surfaceColor: String(surface.baseColor),
                surfaceBorder: surface.showBorder,
                exitX: Math.round(n.leftMargin), exitY: Math.round(exitY),
                exitW: nw, exitH: nh, exitRadius: Math.round(nEffective)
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

    Managers.WallpaperManager {
        id: wallpaperManager
        settingsManager: settingsManager
        slideshowBlocked: wallpaperPlayback.wantPause || barWindow.lockHidden
    }

    Managers.WallpaperPlayback {
        id: wallpaperPlayback
        settingsManager: settingsManager
        // Lilith has no foreign-toplevel protocol; its socket state carries the same two facts.
        toplevels: Theme.Lilith.active
            ? Theme.Lilith.clients.map(c => ({ fullscreen: c.fullscreen === true, appId: c.app_id }))
            : ToplevelManager.toplevels.values
        videoPath: wallpaperManager.isVideoFile(wallpaperManager.currentWallpaperPath) ? wallpaperManager.currentWallpaperPath : ""
    }

    Managers.IdleInhibitorManager { id: idleInhibitorManager }

    Managers.WiFiManager { id: wifiManager }

    Managers.BluetoothManager { id: bluetoothManager }

    Managers.AirplaneManager { id: airplaneManager; active: batteryManager.present }

    Managers.BatteryManager { id: batteryManager }

    Managers.WeatherManager {
        id: weatherManager
        enabled: settingsManager._settingsLoaded && settingsManager.weatherEnabled
        locationOverride: settingsManager.weatherLocation
        unit: settingsManager.weatherUnit
    }

    Managers.ClipboardManager { id: clipboardManager }

    Managers.ScreenshotManager { id: screenshotManager }

    Managers.ScreenRecorderManager {
        id: screenRecorderManager
        settingsManager: settingsManager
        notificationManager: notificationManager
        monitorName: barWindow.screen ? barWindow.screen.name : ""
        // Hyprland's size is in device pixels, which is what gets recorded.
        monitorWidth: barWindow.hyprMonitor ? barWindow.hyprMonitor.width : (barWindow.screen ? barWindow.screen.width : 0)
        monitorHeight: barWindow.hyprMonitor ? barWindow.hyprMonitor.height : (barWindow.screen ? barWindow.screen.height : 0)
        // Bound here, not in the panels: a panel's own Binding dies with its Loader and leaves these set.
        clockWanted: modeManager.isMode("screen-recorder")
        thumbsWanted: modeManager.isMode("recordings")
    }

    Managers.CavaManager {
        id: cavaManager

        // The bar visualiser only draws while playing; the two panels need it while open.
        isActive: musicPlayerManager.isPlaying
            || modeManager.isMode("volume")
            || modeManager.isMode("music")
    }

    Managers.CavaManager { id: micCavaManager; source: "mic" }

    Managers.ImeStatus {
        id: imeStatus
        active: !barWindow.barHidden && !ambientIdle.isIdle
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
        upward: barWindow.canvasBar
        maxMenuHeight: !barWindow.screen ? 0
            : barWindow.canvasBar ? Math.max(0, Math.min(barWindow.screen.height * 0.70,
                barWindow.screen.height - modeManager.normalBarSize.height))
            : Math.max(0, Math.min(barWindow.screen.height * 0.70,
                barWindow.screen.height - y - surface.height))
    }

    // Outside the layer, Hyprland clears the grab. Inside, observe presses passively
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
        anchors.bottom: barWindow.canvasBar ? parent.bottom : undefined
        y: autoHide.hidden ? -modeManager.normalBarSize.height : 0
        height: modeManager.currentBarSize.height
        transform: Translate {
            y: barWindow.canvasBar && autoHide.hidden ? modeManager.normalBarSize.height : 0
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

        Behavior on y {
            NumberAnimation {
                duration: Theme.Motion.standard
                easing.type: Theme.Motion.easeOut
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
            readonly property bool stepGrow: barWindow.canvasBar && modeManager.isMode("normal")
            property real leftEased: modeManager.currentBarSize.leftMargin
            property real rightEased: modeManager.currentBarSize.rightMargin
            anchors.leftMargin: stepGrow ? Math.min(leftEased, modeManager.currentBarSize.leftMargin) : leftEased
            anchors.rightMargin: stepGrow ? Math.min(rightEased, modeManager.currentBarSize.rightMargin) : rightEased

            z: 0
            baseRadius: settingsManager.barRadius
            // No outline on the glass themes: the tray menu grows out of this shape and cannot carry
            // it, so a border vanished whenever the tray opened (user decision 2026-12-10). The
            // raster style is defined by its 1 px frame, and its tray extension is square.
            showBorder: Theme.Style.raster
            baseColor: theme.configuredFace
            // Module backdrops follow their setting in every palette; only Game Mode drops them.
            moduleBackground: Theme.Motion.gameMode ? null : modeManager.currentSurfaceBackground
                ? modeManager.currentSurfaceBackground
                : (modeManager.currentModeInstance && settingsManager.moduleBackdropEnabled
                    ? barWindow.defaultModuleBackground
                    : null)
            moduleContext: modeManager.currentModeInstance
            backdropSpread: settingsManager.moduleBackdropSpread

            theme: theme

            // The canvas strip keeps the frame but drops it to a dark rule: in the VXWM captures the
            // bar is a plain slab, and an accent outline that vanishes under the tray menu jars.
            Binding on borderColor {
                when: barWindow.canvasBar
                value: theme.rasterDeep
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

            opacity: surface.matte || surface.raster ? 1 : barBody.height > modeManager.normalBarSize.height ? 0.95 : 0.85

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.Motion.standard
                    easing.type: Easing.OutCubic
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
            readonly property int sidePadding: barWindow.canvasBar ? Math.round(modeManager.compactText / 2) : 32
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
                side: barWindow.canvasBar ? "canvas" : "none"
                visible: barWindow.canvasBar
                // Centred, so while the strip eases to a new width the items stay where they are.
                Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
                theme: theme
                typo: typo
                icons: icons
                modeManager: modeManager
                settingsManager: settingsManager
                audioManager: audioManager
                musicPlayerManager: musicPlayerManager
                cavaManager: cavaManager
                timerManager: timerManager
                weatherManager: weatherManager
                notificationManager: notificationManager
                wifiManager: wifiManager
                bluetoothManager: bluetoothManager
                airplaneManager: airplaneManager
                batteryManager: batteryManager
                imeStatus: imeStatus
                idleInhibitorManager: idleInhibitorManager
                brightnessManager: brightnessManager
                screenRecorderManager: screenRecorderManager
                aiThinking: barWindow.aiThinking
                aiPanelOpen: yuraMirror.yuraPanelOpen
            }

            BarComponents.BarSection {
                id: leftSection
                trayMenu: trayExtension
                side: barWindow.canvasBar ? "none" : "left"
                visible: !barWindow.canvasBar
                theme: theme
                typo: typo
                icons: icons
                modeManager: modeManager
                settingsManager: settingsManager
                audioManager: audioManager
                musicPlayerManager: musicPlayerManager
                cavaManager: cavaManager
                timerManager: timerManager
                weatherManager: weatherManager
                notificationManager: notificationManager
                wifiManager: wifiManager
                bluetoothManager: bluetoothManager
                airplaneManager: airplaneManager
                batteryManager: batteryManager
                imeStatus: imeStatus
                idleInhibitorManager: idleInhibitorManager
                brightnessManager: brightnessManager
                screenRecorderManager: screenRecorderManager
                aiThinking: barWindow.aiThinking
                aiPanelOpen: yuraMirror.yuraPanelOpen
            }

            Item { Layout.fillWidth: true; visible: !barWindow.canvasBar }

            BarComponents.BarSection {
                id: rightSection
                trayMenu: trayExtension
                side: barWindow.canvasBar ? "none" : "right"
                visible: !barWindow.canvasBar
                theme: theme
                typo: typo
                icons: icons
                modeManager: modeManager
                settingsManager: settingsManager
                audioManager: audioManager
                musicPlayerManager: musicPlayerManager
                cavaManager: cavaManager
                timerManager: timerManager
                weatherManager: weatherManager
                notificationManager: notificationManager
                wifiManager: wifiManager
                bluetoothManager: bluetoothManager
                airplaneManager: airplaneManager
                batteryManager: batteryManager
                imeStatus: imeStatus
                idleInhibitorManager: idleInhibitorManager
                brightnessManager: brightnessManager
                screenRecorderManager: screenRecorderManager
                aiThinking: barWindow.aiThinking
                aiPanelOpen: yuraMirror.yuraPanelOpen
            }
            }
        }

        // One infinite canvas under Lilith: no workspaces to show (its tags are an internal detail).
        Loader {
            id: workspacesLoader
            active: !barWindow.canvasBar
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            z: 1.5
            opacity: contentRow.opacity
            visible: opacity > 0.01
            sourceComponent: UI.Workspaces {
                id: workspaces
                settingsManager: settingsManager
                theme: theme
                activeColor: theme.glowPrimary
                // Workspaces' own default assumes a dark face; the dark value here is the one it ships with.
                emptyColor: theme.onLightSurface ? Qt.rgba(0.20, 0.20, 0.24, 0.95)
                                                : Qt.rgba(0.85, 0.85, 0.85, 0.95)
                hasWindowsColor: Qt.rgba(theme.glowPrimary.r, theme.glowPrimary.g, theme.glowPrimary.b, 0.5)
                modeManager: modeManager
            }
        }

        BarComponents.BarPanels {
            id: barPanels
            anchors.fill: parent
            z: 2
            aiBackendRef: aiBackend
            audioManagerRef: audioManager
            bluetoothManagerRef: bluetoothManager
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
            wallpaperManagerRef: wallpaperManager
            weatherManagerRef: weatherManager
            wifiManagerRef: wifiManager
        }

        Content.NotificationPopupContent {
            id: notificationPopupContent
            anchors.fill: parent
            z: 3
            visible: modeManager.isMode("notification-popup")
            modeManager: modeManager
            notificationManager: notificationManager
            settingsManager: settingsManager
            fullscreenActive: barWindow.fullscreenActive
            theme: theme
            icons: icons
        }
    }
}
