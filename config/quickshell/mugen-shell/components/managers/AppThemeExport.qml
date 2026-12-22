import QtQuick
import Quickshell
import Quickshell.Io
import "../../lib" as Theme

// Export final palette values once. Animated colours would rebuild this JSON on each frame.
Item {
    id: root

    required property var theme
    property string fontFamily: Theme.Style.font

    function hex(c, alpha) {
        const a = alpha === undefined ? c.a : alpha
        const h = v => ("0" + Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16)).slice(-2)
        return "#" + h(c.r) + h(c.g) + h(c.b) + h(a)
    }

    readonly property bool crimson: theme.crimsonWallpaper
    readonly property bool rofacale: theme.rofacale
    readonly property bool paper: theme.paper
    required property string wallpaperPath
    // Real Wall shows instead: the export leaves the picture alone, and only it.
    property bool realWall: false
    // "ascii", "tint" or "original" (apply-app-theme.py wallpaper_look).
    property string wallpaperLook: "ascii"
    // The login theme's clock and motion settings (apply-app-theme.py write_greeter).
    property var greeterSettings: ({})
    readonly property var rasterSet: ({
        background: hex(theme.rasterGround),
        surface: hex(theme.rasterFace),
        raised: hex(theme.rasterFaceRaised),
        deep: hex(theme.rasterDeep),
        muted: hex(theme.rasterMuted),
        secondary: hex(theme.rasterSecondary),
        foreground: hex(theme.rasterText),
        accent: hex(theme.rasterAccent),
        highlight: hex(theme.rasterHighlight),
        urgent: hex(theme.rasterUrgent),
        border: hex(theme.rasterBorderInactive),
        border_focus: hex(theme.rasterBorderFocus),
        // foot's bright tones are the set's hues lifted toward white; Rofacale keeps them dark.
        // A light set (Paper) takes them darker still, so they read on the paper.
        brightScale: rofacale ? 0.52 : theme.lightTheme ? 0.5 : 1,
        // Only a light set sends it: foot then inks with its own text, not the paper colour.
        light: theme.lightTheme ? true : undefined,
        // Paper only (absent elsewhere, so no other theme's export changes): the ASCII wallpaper
        // prints its glyphs in `ink` on the paper, and terminal selections are the accent fill.
        ink: paper ? theme.fixedSet?.ink : undefined,
        onAccent: paper ? hex(theme.rasterOnAccent) : undefined,
        // The terminal's bright red; absent (the urgent tone lifted) on every theme but Rofacale.
        brightRed: rofacale ? hex(theme.rofacaleTermRed) : undefined,
        // Real Wall's inverted ground, for a theme whose text would glare over a whole screen.
        wall: rofacale ? hex(theme.rofacaleWall) : undefined,
        // Absent for ASCII, the default look.
        look: wallpaperLook === "ascii" ? undefined : wallpaperLook,
        wallpaper: wallpaperPath,
        realWall: realWall ? true : undefined
    })

    readonly property string payload: JSON.stringify({
        raster: rasterSet,
        mode: theme.lightTheme ? "light" : "dark",
        crimson: crimson,
        font: fontFamily,
        face: hex(theme.configuredFace),
        border: hex(crimson || paper ? theme.rasterBorderFocus : Qt.rgba(0.35, 0.35, 0.40, 0.40)),
        text: rasterSet.foreground,
        textSecondary: rasterSet.secondary,
        textFaint: rasterSet.muted,
        accent: rasterSet.accent,
        chipBg: hex(paper ? theme.rasterFaceRaised : theme.rasterTone(0.60, 0.10)),
        chipBorder: rasterSet.deep,
        chipActiveBg: hex(theme.rasterAccent, 0.25),
        chipActiveBorder: hex(theme.rasterAccent, 0.40),
        popupFace: hex(paper ? theme.rasterFace : rofacale ? Qt.alpha(theme.rofacaleFace, 0.68) : crimson ? Qt.color("#ae160b10")
            : Qt.hsla(theme.rasterHue, theme.rasterAccent.hslSaturation * 0.55, 0.12, 0.92)),
        popupText: hex(paper ? theme.rasterText : rofacale ? theme.rofacaleText : crimson ? Qt.color("#fff5f5") : theme.darkTextPrimary),
        // kitty overrides of its static (Crimson Red) colours; null = none.
        kitty: theme.kittyColors,
        greeter: Object.assign({ theme: theme.activeTheme }, greeterSettings)
    })

    // Keep cursor changes independent of the expensive wallpaper/app export.
    // The bar can reload while a colour is animating. Use only final raster roles.
    readonly property bool parasite: Quickshell.env("XCURSOR_THEME") === "Mugen-Parasite"
    // Lilith itself stops the clock in Game Mode and while nobody is there.
    readonly property string cursorMotion: !Theme.Motion.reduced && Theme.Motion.speed > 0 ? "run" : "pause"
    readonly property string cursorRoles: !parasite ? "" : JSON.stringify({
        background: rasterSet.background, foreground: rasterSet.foreground,
        deep: rasterSet.deep, accent: rasterSet.accent, highlight: rasterSet.highlight
    })
    onCursorMotionChanged: if (parasite) cursorSettle.restart()
    onCursorRolesChanged: if (parasite) cursorSettle.restart()

    Timer {
        id: cursorSettle
        interval: Theme.Motion.micro
        onTriggered: {
            if (!root.parasite || !root.cursorRoles || cursorWriter.running)
                return
            cursorWriter.command = ["mugen-parasite", "sync", root.cursorMotion, root.cursorRoles]
            cursorWriter.running = true
        }
    }

    Process {
        id: cursorWriter
        onExited: code => {
            if (code !== 0)
                console.warn("Mugen Parasite exited", code)
            if (command[2] !== root.cursorMotion || command[3] !== root.cursorRoles)
                cursorSettle.restart()
        }
    }

    property string written: ""
    property bool pending: false

    onPayloadChanged: settle.restart()
    Component.onCompleted: settle.restart()

    Timer {
        id: settle
        interval: 700
        onTriggered: root.apply()
    }

    function apply() {
        if (root.payload === root.written)
            return
        if (writer.running) {
            root.pending = true
            return
        }
        root.written = root.payload
        writer.command = ["python3", Quickshell.shellDir + "/scripts/apply-app-theme.py", root.payload]
        writer.running = true
    }

    Process {
        id: writer
        stderr: StdioCollector { id: errors }
        onExited: code => {
            if (code !== 0)
                console.warn("AppThemeExport: apply-app-theme.py exited", code, errors.text)
            if (root.pending) {
                root.pending = false
                root.apply()
            }
        }
    }
}
