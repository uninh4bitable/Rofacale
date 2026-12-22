import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: palette

    readonly property string cacheDir: {
        let xdg = Quickshell.env("XDG_CACHE_HOME")
        if (!xdg || xdg === "") xdg = Quickshell.env("HOME") + "/.cache"
        return xdg + "/mugen-shell"
    }

    property string colorsJsonFile: cacheDir + "/colors.json"
    // FileView caches the bytes. A wallpaper change needs one parse for this palette.
    property FileView colorsSeed: FileView {
        path: palette.colorsJsonFile
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }
    readonly property color _rasterSeed: {
        try {
            return Qt.color(JSON.parse(colorsSeed.text()).colors.primary.hex)
        } catch (error) {
            return "#a68cd9"
        }
    }

    // ---- Theme engine: one effective palette for every shell process ----
    // Settings ▸ Appearance ▸ Theme writes the choice to settings.json (appearance.theme); each
    // process reads it here, so the bar, Settings, the lock screen and the app export
    // (AppThemeExport → Lilith, foot, kitty, GTK, cava, Equibop) always agree.
    // "auto" follows the wallpaper (matugen + wallpaper-palette.py); a named theme ignores it.
    // Fixed hue themes are presets of the same ramp Automatic draws from the wallpaper (rasterTone):
    // a hue, a chroma (as wallpaper saturation gives it) and a neutral lift (as a grey wallpaper
    // gives it; blue to pink take some so their text reads). Gray and White: no chroma, two lifts.
    readonly property var themeCatalog: [
        { id: "auto", name: "Automatic" },
        { id: "crimson", name: "Crimson Red" },
        { id: "rofacale", name: "Rofacale" },
        { id: "orange", name: "Orange", hue: 0.075, chroma: 1, neutral: 0 },
        { id: "yellow", name: "Yellow", hue: 0.14, chroma: 1, neutral: 0 },
        { id: "lime", name: "Lime", hue: 0.24, chroma: 0.9, neutral: 0 },
        { id: "green", name: "Green", hue: 0.36, chroma: 0.85, neutral: 0 },
        { id: "teal", name: "Teal", hue: 0.46, chroma: 0.85, neutral: 0 },
        { id: "cyan", name: "Cyan", hue: 0.52, chroma: 1, neutral: 0 },
        { id: "blue", name: "Blue", hue: 0.6, chroma: 1, neutral: 0.15 },
        { id: "purple", name: "Purple", hue: 0.75, chroma: 0.85, neutral: 0.3 },
        { id: "magenta", name: "Magenta", hue: 0.83, chroma: 0.85, neutral: 0.1 },
        { id: "pink", name: "Pink", hue: 0.93, chroma: 0.9, neutral: 0.12 },
        { id: "gray", name: "Gray", hue: 0, chroma: 0, neutral: 0.45 },
        { id: "white", name: "White", hue: 0, chroma: 0, neutral: 1 },
        // Paper: printed-paper sets with every role fixed by hand (paperSets below).
        { id: "paper-coffee", name: "Coffee", collection: "Paper" },
        { id: "paper-royal", name: "Royal", collection: "Paper" },
        { id: "paper-soft-earth", name: "Soft Earth", collection: "Paper" },
        { id: "paper-dark-royalty", name: "Dark Royalty", collection: "Paper" }
    ]
    readonly property string configDir: {
        let xdg = Quickshell.env("XDG_CONFIG_HOME")
        if (!xdg || xdg === "") xdg = Quickshell.env("HOME") + "/.config"
        return xdg + "/mugen-shell"
    }
    property FileView settingsFile: FileView {
        path: palette.configDir + "/settings.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }
    readonly property string themeChoice: {
        try {
            const id = JSON.parse(settingsFile.text()).appearance.theme
            if (themeCatalog.some(t => t.id === id)) return id
        } catch (error) {
        }
        return "auto"
    }
    // wallpaper-palette.py marks red-dominated art; in Automatic it gets Rofacale.
    readonly property bool wallpaperRed: wallpaperPalette.text().trim().split(" ")[0] === "crimson"
    readonly property string activeTheme: themeChoice !== "auto" ? themeChoice
        : wallpaperRed ? "rofacale" : "auto"
    readonly property bool rofacale: activeTheme === "rofacale"
    // A crimson-family palette (Crimson Red or Rofacale) is in force. The name predates the
    // selector; its readers only ask "is the crimson look on".
    readonly property bool crimsonWallpaper: activeTheme === "crimson" || rofacale
    readonly property bool paper: activeTheme.indexOf("paper-") === 0
    // Themes that draw every panel in their own inks; the others keep the shell's default night
    // tones (calendar sky, blue scan chips). Crimson Red and Rofacale since D35, Paper too.
    readonly property bool inkTheme: crimsonWallpaper || paper
    // The active fixed hue theme (a catalog entry with a hue), or null.
    readonly property var preset: themeCatalog.find(t => t.id === activeTheme && t.hue !== undefined) || null

    // The wallpaper's own palette, as Automatic paints it (also the Automatic preview).
    readonly property real autoHue: _rasterSeed.hslHue < 0 ? 0.994 : _rasterSeed.hslHue
    // Matugen always proposes a coloured primary, even for a grey photo, so how colourful the
    // wallpaper really is comes from wallpaper-palette.py (mean saturation of its lit pixels).
    // 0 = as colourful as matugen's hue says; 1 = a grey wallpaper: no tint, and text and accent
    // lift toward light grey so they still part from each other and from the face (the VXWM
    // captures). A file without the figure (older cache) changes nothing.
    readonly property real wallpaperColourfulness: {
        const m = /colourfulness=([0-9.]+)/.exec(wallpaperPalette.text())
        return m ? Number(m[1]) : -1
    }
    readonly property real autoNeutral: wallpaperColourfulness < 0 ? 0
        : 1 - Math.max(0, Math.min(1, (wallpaperColourfulness - 0.04) * 2.5))
    readonly property real autoChroma: Math.max(0.3, Math.min(1, _rasterSeed.hslSaturation * 1.6)) * (1 - autoNeutral)

    // Crimson Red: the original red theme, the hue ramp below at 0.994 with full chroma.
    // Rofacale: the aggressive Black Crimson set (rofacale* tokens), hue 0.969 for derived tones.
    readonly property real rasterHue: rofacale ? 0.969 : crimsonWallpaper ? 0.994 : preset ? preset.hue : autoHue
    readonly property real rasterNeutral: crimsonWallpaper ? 0 : preset ? preset.neutral : autoNeutral
    readonly property real rasterChroma: crimsonWallpaper ? 1 : preset ? preset.chroma : autoChroma

    // Rofacale: fully saturated blood reds at hue ~349-352 deg on near-black grounds.
    readonly property color rofacaleGround: "#060001"     // root background
    readonly property color rofacaleFace: "#120102"       // main surface, terminal ground
    readonly property color rofacaleRaised: "#1a0104"     // secondary surface
    readonly property color rofacaleDeep: "#58000f"       // muted crimson: selection, inactive rules
    readonly property color rofacaleActive: "#8c001a"     // active accent: fills, glow, chips
    readonly property color rofacaleBorder: "#a8001f"     // strong border: focused windows, panel rules
    readonly property color rofacaleHover: "#c80025"      // aggressive highlight: hover, cursor, URLs
    readonly property color rofacaleUrgent: "#ff1a38"
    readonly property color rofacaleWall: "#520000"       // Real Wall's ground with inverted colours
    // Text is saturated blood red (no white mixed in); lightness only as far as legibility needs.
    readonly property color rofacaleText: "#e80c2c"       // 4.4:1 on the face
    readonly property color rofacaleSecondary: "#c40c2a"  // 3.3:1
    readonly property color rofacaleMuted: "#b00a25"      // 2.9:1, faint labels
    // Terminal bright red (status lines, spinners): crimson, bluer than the text, so the two part.
    readonly property color rofacaleTermRed: "#c4003c"
    // The symbiote's own ramp on Rofacale (core, deep, body, intense, highlight, shadow, ink,
    // specular tint), in place of the generic one SymbioteSelector turns from its design reds,
    // which keeps their luminance and so would come out brighter than this theme. null elsewhere.
    // Paper: the ramp from the set's own roles (the raster selector fills with `intense` and
    // inks with `ink`).
    readonly property var symbioteTones: rofacale
        ? ["#320009", "#58000f", "#7a0016", "#c80025", "#dc0a29", "#120102", "#060001", "#e8243f"]
        : paper && fixedSet ? [fixedSet.deep, fixedSet.deep, fixedSet.accent, fixedSet.accent,
            fixedSet.highlight, fixedSet.deep, fixedSet.onAccent, fixedSet.raised]
        : null
    // ---- Fixed sets: themes whose every role is set by hand ----
    // Roles: ground (root background), face (surfaces), raised (hover face), deep (rules,
    // selection, chip borders), text / secondary / muted (three text levels), accent (fills,
    // labels, glow), highlight (hover ink), border (focused window, panel rule), inactive
    // (unfocused window border), onAccent (ink on an accent fill), urgent, and light: the set's
    // own polarity (dark ink on a light ground), which the export and the terminals follow.
    readonly property var rofacaleSet: ({
        ground: rofacaleGround, face: rofacaleFace, raised: rofacaleRaised, deep: rofacaleDeep,
        text: rofacaleText, secondary: rofacaleSecondary, muted: rofacaleMuted,
        accent: rofacaleActive, highlight: rofacaleHover, border: rofacaleBorder,
        inactive: rofacaleFace, onAccent: rofacaleGround, urgent: rofacaleUrgent, light: false
    })
    // Paper anchors come from the reference images; the other roles are filled in their hue.
    // ink: the ASCII wallpaper's glyphs print in it on the bare ground (no cell tint).
    // Every window in the references wears a dark rule, so the unfocused one is only a step lighter.
    readonly property var paperSets: ({
        // Cream paper, dark coffee ink.
        "paper-coffee": {
            ground: "#f6efe6", face: "#f6efe6", raised: "#ede3d6", deep: "#d6cabc",
            text: "#5b4b3c", secondary: "#6e5d4c", muted: "#8a7967",
            accent: "#5b4b3c", highlight: "#7a6552", border: "#5b4b3c", inactive: "#8a7967",
            onAccent: "#f6efe6", urgent: "#a33a2a", light: true, ink: "#5b4b3c"
        },
        // White paper, maroon ink.
        "paper-royal": {
            ground: "#ffffff", face: "#ffffff", raised: "#f7eceb", deep: "#ead4d2",
            text: "#772a29", secondary: "#8e4442", muted: "#a66a67",
            accent: "#772a29", highlight: "#963a38", border: "#772a29", inactive: "#a66a67",
            onAccent: "#ffffff", urgent: "#c8102e", light: true, ink: "#772a29"
        },
        // Warm white paper, sage. The sage itself (#8caa9d, 2.3:1) is the focused border; text
        // and labels take darker sages so they read.
        "paper-soft-earth": {
            ground: "#fdf4f3", face: "#fdf4f3", raised: "#eef0ea", deep: "#d8e5dd",
            text: "#3f6355", secondary: "#557a6a", muted: "#6f8f81",
            accent: "#6f9183", highlight: "#5a7c6e", border: "#8caa9d", inactive: "#a3bcb1",
            onAccent: "#fdf4f3", urgent: "#b5473a", light: true, ink: "#3f6355"
        },
        // Inverted: maroon ground, black ink. Black text on #772a29 is under 2:1, so running text
        // is pale rose; labels, fills and borders stay black.
        "paper-dark-royalty": {
            ground: "#772a29", face: "#772a29", raised: "#642322", deep: "#501b1b",
            text: "#ead4d2", secondary: "#d4afab", muted: "#bb8985",
            accent: "#000000", highlight: "#2a0e0e", border: "#000000", inactive: "#2a0e0e",
            onAccent: "#ead4d2", urgent: "#f4c46a", light: false, ink: "#000000"
        }
    })
    readonly property var fixedSet: rofacale ? rofacaleSet : paper ? paperSets[activeTheme] || null : null
    readonly property bool lightTheme: !!fixedSet && fixedSet.light
    // kitty's static config holds the Crimson Red colours; a theme with its own set overrides them
    // through ~/.config/kitty/mugen-theme.conf (apply-app-theme.py). null = the static set.
    // A fixed hue theme gives kitty its own ground, text, cursor and selection from the same ramp;
    // the ANSI hues (red errors, green, blue…) keep their meaning.
    // Paper: the set's roles. On a light set "black" (color0) is the ink and "white" (color7/15)
    // the secondary ink, so programs that print in black or white still read on the paper.
    readonly property var kittyColors: paper && fixedSet ? {
        background: fixedSet.face, foreground: fixedSet.text, cursor: fixedSet.border,
        cursor_text_color: fixedSet.onAccent, selection_foreground: fixedSet.onAccent,
        selection_background: fixedSet.accent, url_color: fixedSet.highlight,
        color0: fixedSet.light ? fixedSet.text : fixedSet.accent, color8: fixedSet.muted,
        color7: fixedSet.secondary, color15: fixedSet.text
    } : preset ? {
        background: hexOf(rasterFace), foreground: hexOf(rasterText), cursor: hexOf(rasterAccent),
        cursor_text_color: hexOf(rasterFace), selection_foreground: hexOf(rasterText),
        selection_background: hexOf(rasterDeep), url_color: hexOf(rasterAccent),
        color0: hexOf(rasterGround), color8: hexOf(rasterDeep),
        color7: hexOf(rasterSecondary), color15: hexOf(rasterText)
    } : rofacale ? {
        background: "#120102", foreground: "#e80c2c", cursor: "#c80025", cursor_text_color: "#060001",
        selection_foreground: "#c80025", selection_background: "#320009", url_color: "#c80025",
        color0: "#060001", color8: "#320009", color1: "#8c001a", color9: "#c4003c",
        color7: "#c40c2a", color15: "#e80c2c"
    } : null

    function hexOf(c) {
        const h = v => ("0" + Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16)).slice(-2)
        return "#" + h(c.r) + h(c.g) + h(c.b)
    }
    function rampTone(hue, chroma, s, l, a) {
        return Qt.hsla(hue, Math.min(1, s * chroma), l, a === undefined ? 1 : a)
    }
    function rasterTone(s, l, a) {
        return rampTone(rasterHue, rasterChroma, s, l, a)
    }
    // Swatches for the theme selector: ground, face, deep, accent, text.
    function themePreview(id) {
        const set = paperSets[id]
        if (set)
            return [set.ground, set.face, set.deep, set.border, set.text]
        if (id === "rofacale" || (id === "auto" && wallpaperRed))
            return [rofacaleGround, rofacaleFace, rofacaleDeep, rofacaleActive, rofacaleText]
        const crimson = id === "crimson"
        const p = themeCatalog.find(t => t.id === id && t.hue !== undefined)
        const h = crimson ? 0.994 : p ? p.hue : autoHue
        const c = crimson ? 1 : p ? p.chroma : autoChroma
        const n = crimson ? 0 : p ? p.neutral : autoNeutral
        return [rampTone(h, c, 0.57, 0.027), rampTone(h, c, 0.55, 0.075), rampTone(h, c, 0.66, 0.21),
            rampTone(h, c, 0.96, 0.60 + 0.32 * n), rampTone(h, c, 0.73, 0.555 + 0.22 * n)]
    }
    readonly property color rasterGround: fixedSet ? fixedSet.ground : rasterTone(0.57, 0.027)
    readonly property color rasterFace: fixedSet ? fixedSet.face : rasterTone(0.55, 0.075)
    readonly property color rasterFaceRaised: fixedSet ? fixedSet.raised : rasterTone(0.60, 0.12)
    readonly property color rasterDeep: fixedSet ? fixedSet.deep : rasterTone(0.66, 0.21)
    readonly property color rasterMuted: fixedSet ? fixedSet.muted : rasterTone(0.60, 0.38 + 0.10 * rasterNeutral)
    readonly property color rasterSecondary: fixedSet ? fixedSet.secondary : rasterTone(0.66, 0.47 + 0.16 * rasterNeutral)
    readonly property color rasterText: fixedSet ? fixedSet.text : rasterTone(0.73, 0.555 + 0.22 * rasterNeutral)
    readonly property color rasterAccent: fixedSet ? fixedSet.accent : rasterTone(0.96, 0.60 + 0.32 * rasterNeutral)
    // Hover / highlight and the focused rule: their own tones in a fixed set, the accent itself
    // on every other theme.
    readonly property color rasterHighlight: fixedSet ? fixedSet.highlight : rasterAccent
    readonly property color rasterBorderFocus: fixedSet ? fixedSet.border : rasterAccent
    // Unfocused window border, and the ink on an accent fill (selected button, selection).
    readonly property color rasterBorderInactive: fixedSet ? fixedSet.inactive : rasterFace
    readonly property color rasterOnAccent: fixedSet ? fixedSet.onAccent : rasterGround
    // Urgency stays red-orange on every hue, so it still reads as a warning on a green raster;
    // a fixed set brings its own.
    readonly property color rasterUrgent: fixedSet ? fixedSet.urgent : Qt.hsla(0.012, 1.0, 0.68, 1)

    function toggleFace(on, hover) {
        return Qt.alpha(on ? (hover ? rasterHighlight : rasterAccent) : rasterMuted, hover ? 0.4 : 0.3)
    }

    function toggleInk(on, hover) {
        return Qt.alpha(on ? (hover ? rasterHighlight : rasterAccent) : rasterMuted, hover ? 1.0 : 0.9)
    }

    property FileView wallpaperPalette: FileView {
        path: palette.cacheDir + "/wallp/shell-palette"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }
    readonly property color crimsonBase: rofacale ? Qt.rgba(0x0a / 255, 0x00 / 255, 0x01 / 255, 0.68)
        : Qt.rgba(7 / 255, 6 / 255, 8 / 255, 0.68)
    // The installed canvas strip uses an opaque black face and a wallpaper-coloured rule; Paper
    // keeps its paper under it.
    readonly property color configuredFace: paper ? rasterGround : "black"
    readonly property color darkSurfaceBorder: Qt.rgba(0.70, 0.65, 0.90, 0.3)
    readonly property color darkSurfaceInsetSubtle: Qt.rgba(0, 0, 0, 0.25)
    readonly property color darkTextPrimary: Qt.rgba(0.92, 0.92, 0.96, 0.90)
    readonly property color darkTextSecondary: Qt.rgba(0.72, 0.72, 0.82, 0.90)
    readonly property color danger: rasterUrgent
    readonly property color popupFace: rasterFace
    property color surfaceBorder: rasterBorderFocus
    property color surfaceGlass: rasterFaceRaised
    property color textPrimary: rasterText
    property color textPrimaryBright: Qt.rgba(
        Math.min(1, textPrimary.r * 1.05), Math.min(1, textPrimary.g * 1.05),
        Math.min(1, textPrimary.b * 1.05), textPrimary.a)
    property color textSecondary: rasterSecondary
    property color textFaint: rasterMuted
    property color chipInactiveBg: fixedSet ? fixedSet.face : rasterTone(0.60, 0.10)
    property color chipInactiveBorder: rasterDeep
    property color surfaceInsetSubtle: rasterGround
    property color surfaceInsetCard: rasterGround
    property color surfaceInsetCardHover: rasterFaceRaised

    // Animate each hue only once. The fills share the same hue at different alpha levels.
    property color accent: Qt.alpha(rasterAccent, 0.85)
    readonly property color glowPrimary: accent
    property color glowSecondary: Qt.alpha(rasterText, 0.85)
    property color glowTertiary: Qt.alpha(rasterMuted, 0.85)
    readonly property color chipActiveBg: Qt.alpha(accent, 0.25)
    readonly property color chipActiveBorder: Qt.alpha(accent, 0.40)

    Behavior on accent { ColorAnimation { duration: Motion.dur(3000); easing.type: Motion.easeMove } }
    Behavior on glowSecondary { ColorAnimation { duration: Motion.dur(3000); easing.type: Motion.easeMove } }
    Behavior on glowTertiary { ColorAnimation { duration: Motion.dur(3000); easing.type: Motion.easeMove } }
    Behavior on surfaceBorder { ColorAnimation { duration: Motion.gentle; easing.type: Easing.InOutCubic } }
    Behavior on surfaceGlass { ColorAnimation { duration: Motion.gentle; easing.type: Easing.InOutCubic } }
    Behavior on textPrimary { ColorAnimation { duration: Motion.gentle; easing.type: Easing.InOutCubic } }
    Behavior on textSecondary { ColorAnimation { duration: Motion.gentle; easing.type: Easing.InOutCubic } }
    Behavior on textFaint { ColorAnimation { duration: Motion.gentle; easing.type: Easing.InOutCubic } }
    Behavior on chipInactiveBg { ColorAnimation { duration: Motion.gentle; easing.type: Easing.InOutCubic } }
    Behavior on chipInactiveBorder { ColorAnimation { duration: Motion.gentle; easing.type: Easing.InOutCubic } }
    Behavior on surfaceInsetSubtle { ColorAnimation { duration: Motion.gentle; easing.type: Easing.InOutCubic } }
    Behavior on surfaceInsetCard { ColorAnimation { duration: Motion.gentle; easing.type: Easing.InOutCubic } }
    Behavior on surfaceInsetCardHover { ColorAnimation { duration: Motion.gentle; easing.type: Easing.InOutCubic } }
}
