import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: settingsManager

    readonly property string configDir: {
        let xdg = Quickshell.env("XDG_CONFIG_HOME")
        if (!xdg || xdg === "") xdg = Quickshell.env("HOME") + "/.config"
        return xdg + "/mugen-shell"
    }

    // Read-only template shipped with the project; never written to.
    property string defaultSettingsFile: Quickshell.shellDir + "/settings.default.json"
    property string userSettingsFile: configDir + "/settings.json"

    // 0 = disabled, otherwise the idle timeout (ms) before a mode auto-closes.
    property int autoCloseTimerInterval: 5000
    property string animationSpeed: "normal"  // "slow" | "normal" | "fast" | "instant"
    property real animationDurationMultiplier: 1.0
    property string notificationSound: "None"  // filename in Paths.soundsDir, or "None"
    property bool notificationsEnabled: true  // DnD = !notificationsEnabled
    property int notificationPopupTimeout: 5000  // ms, 0 = never auto-close
    property bool notificationSuppressOnFullscreen: false
    property string launcherTerminal: "kitty"  // command used to launch Terminal=true apps
    property bool launcherTypeToSearch: true
    property bool recorderSystemAudio: true
    property bool recorderMicrophone: false
    property string timerSound: "None"  // filename in Paths.timerSoundsDir, or "None"
    property int volumeStep: 2
    property int volumeMax: 100
    property string wallpaperPauseWhen: "fullscreen"
    property var wallpaperPauseApps: []
    property real wallpaperSpeed: 1
    property bool wallpaperSound: false
    property int wallpaperVolume: 50
    property string wallpaperFit: "fill"
    property bool wallpaperAscii: true  // draw the wallpaper as characters; false = the picture itself
    property bool wallpaperTint: false  // picture in the theme's colours; ASCII always is
    property bool realWallEnabled: false  // reactive ASCII object instead of the wallpaper (Lilith only)
    property string realWallObject: "ring"  // "ring" | "planet" | "eye"
    property bool realWallSpin: false  // turns by itself; false = only when the canvas moves
    property bool realWallInverted: false  // black on the theme's colour; Paper: its ink on white
    property int lockTimerMinutes: 10  // screen-lock idle timeout
    property int idleSuspendMinutes: 30  // suspend timeout, 0 = disabled
    property int idleDpmsMinutes: 0  // screen-off timeout, 0 = disabled
    property bool lockShowEvents: true
    property string dateFormat: "ddd M/d"  // Qt date tokens
    property bool clockShow24Hour: true
    property bool clockShowSeconds: false
    property int calendarWeekStart: 0  // 0 = Sunday, 1 = Monday
    property bool reduceMotion: false  // silences looping ambient animation, separate from animationSpeed
    property bool barAutoHide: false
    // Settings ▸ Appearance ▸ Theme: "auto" (from the wallpaper) or a Colors.themeCatalog id.
    // Colors.qml reads it straight from settings.json in every shell process.
    property string themeChoice: "auto"

    property string displayMonitor: ""  // Quickshell screen name; "" = first screen

    // Reassigning a live PanelWindow.screen crashes Quickshell, so windows bind this latched copy.
    property string initialDisplayMonitor: ""
    property bool _displayMonitorLatched: false
    // Suppress save while applying values that just came in from disk.
    property bool _applyingExternal: false

    // saveSettings merges over this, so keys this build doesn't model survive our save.
    property var _rawSettings: ({})

    // A replace-semantics save against an empty _rawSettings would wipe the file, so gate it on the load.
    property bool _settingsLoaded: false

    signal settingsChanged()

    Component.onCompleted: {
        Motion.settings = settingsManager
    }
    // A hot reload destroys this manager while the old Motion singleton still points at it; its two
    // settings bindings then re-evaluated in a torn-down context and warned. Let go while it is valid.
    Component.onDestruction: {
        if (Motion.settings === settingsManager) Motion.settings = null
    }

    function _isPlainObject(v) {
        return v !== null && typeof v === "object" && !Array.isArray(v)
    }

    function _deepMerge(base, override) {
        let out = _isPlainObject(base) ? JSON.parse(JSON.stringify(base)) : {}
        for (let k in override) {
            if (!override.hasOwnProperty(k)) continue
            if (_isPlainObject(override[k]) && _isPlainObject(out[k])) {
                out[k] = _deepMerge(out[k], override[k])
            } else if (_isPlainObject(override[k])) {
                out[k] = JSON.parse(JSON.stringify(override[k]))
            } else {
                out[k] = override[k]
            }
        }
        return out
    }

    function saveSettings() {
        if (_applyingExternal) return
        if (!_settingsLoaded) return

        const merged = _deepMerge(_rawSettings, _modeled())
        const json = JSON.stringify(merged, null, 2)
        if (json === pendingWrite || (!saveSettingsProcess.running && json === lastRead)) return
        _rawSettings = merged
        if (saveSettingsProcess.running) {
            pendingWrite = json
            return
        }
        writeSettings(json)
    }

    property string pendingWrite: ""
    property string lastRead: ""

    function writeSettings(json) {
        saveSettingsProcess.command = JsonStore.atomicWriteArgv(configDir, userSettingsFile, json)
        saveSettingsProcess.running = true
    }

    function resetToDefault() {
        // Same atomic tmp + rename as saveSettings — cp truncates in place.
        resetProcess.command = [
            "bash", "-c",
            "umask 077 && mkdir -p \"$1\" && tmp=\"$3.$$.tmp\" && cp \"$2\" \"$tmp\" && mv \"$tmp\" \"$3\"",
            "bash", configDir, defaultSettingsFile, userSettingsFile
        ]
        resetProcess.running = true
    }

    // volume-key.sh applies the same clamp and fallback, so the keys and the panel agree on a hand-edited value.
    function _volumeStepOf(v) {
        return (typeof v === "number" && isFinite(v)) ? Math.max(1, Math.min(10, Math.round(v))) : 2
    }

    function _volumeMaxOf(v) {
        return (typeof v === "number" && isFinite(v)) ? Math.max(100, Math.min(150, Math.round(v))) : 100
    }

    // Domains in apply order, rows in assignment order: listeners see the changes in exactly this sequence.
    readonly property var _schema: [
        { key: "autoCloseTimer", after: o => settingsManager._applyLegacyAutoClose(o), rows: [
            { prop: "autoCloseTimerInterval", key: "interval" }] },
        { key: "animations", rows: [
            { prop: "animationSpeed", key: "speed" },
            { prop: "animationDurationMultiplier", key: "durationMultiplier" },
            { prop: "reduceMotion", key: "reduceMotion" }] },
        { key: "notification", rows: [
            { prop: "notificationSound", key: "sound" },
            { prop: "notificationsEnabled", key: "enabled" },
            { prop: "notificationSuppressOnFullscreen", key: "suppressOnFullscreen" },
            { prop: "notificationPopupTimeout", key: "popupTimeout" }] },
        { key: "launcher", rows: [
            { prop: "launcherTerminal", key: "terminal" },
            { prop: "launcherTypeToSearch", key: "typeToSearch" }] },
        { key: "screenRecorder", rows: [
            { prop: "recorderSystemAudio", key: "systemAudio", read: v => !!v },
            { prop: "recorderMicrophone", key: "microphone", read: v => !!v }] },
        { key: "timer", rows: [
            { prop: "timerSound", key: "sound" }] },
        { key: "volume", rows: [
            { prop: "volumeStep", key: "step", read: v => settingsManager._volumeStepOf(v) },
            { prop: "volumeMax", key: "max", read: v => settingsManager._volumeMaxOf(v) }] },
        { key: "wallpaper", plainObject: true, rows: [
            { prop: "wallpaperPauseWhen", key: "pauseWhen", read: v => WallpaperRules.enumOf(v, WallpaperRules.pauseWhenValues, "fullscreen") },
            { prop: "wallpaperPauseApps", key: "pauseApps", read: v => WallpaperRules.pauseAppsOf(v) },
            { prop: "wallpaperSpeed", key: "speed", read: v => WallpaperRules.speedOf(v) },
            { prop: "wallpaperSound", key: "sound", read: v => WallpaperRules.boolOf(v, false) },
            { prop: "wallpaperVolume", key: "volume", read: v => WallpaperRules.volumeOf(v) },
            { prop: "wallpaperFit", key: "fit", read: v => WallpaperRules.enumOf(v, WallpaperRules.fitValues, "fill") },
            { prop: "wallpaperAscii", key: "ascii", read: v => WallpaperRules.boolOf(v, true) },
            { prop: "wallpaperTint", key: "tint", read: v => WallpaperRules.boolOf(v, false) }] },
        { key: "realWall", plainObject: true, rows: [
            { prop: "realWallEnabled", key: "enabled", read: v => WallpaperRules.boolOf(v, false) },
            { prop: "realWallObject", key: "object", read: v => WallpaperRules.enumOf(v, ["ring", "planet", "eye"], "ring") },
            { prop: "realWallSpin", key: "spin", read: v => WallpaperRules.boolOf(v, false) },
            { prop: "realWallInverted", key: "inverted", read: v => WallpaperRules.boolOf(v, false) }] },
        { key: "lockTimer", rows: [
            { prop: "lockTimerMinutes", key: "minutes" }] },
        { key: "idle", rows: [
            { prop: "idleSuspendMinutes", key: "suspendMinutes" },
            { prop: "idleDpmsMinutes", key: "dpmsMinutes" }] },
        { key: "lockScreen", rows: [
            { prop: "lockShowEvents", key: "showEvents" }] },
        { key: "date", rows: [
            { prop: "dateFormat", key: "format" }] },
        { key: "clock", rows: [
            { prop: "clockShow24Hour", key: "show24Hour" },
            { prop: "clockShowSeconds", key: "showSeconds" }] },
        { key: "calendar", rows: [
            { prop: "calendarWeekStart", key: "weekStart" }] },
        { key: "bar", rows: [
            { prop: "barAutoHide", key: "autoHide", read: v => !!v }] },
        { key: "display", rows: [
            { prop: "displayMonitor", key: "monitor" }] },
        { key: "appearance", rows: [
            { prop: "themeChoice", key: "theme", read: v => typeof v === "string" && v ? v : "auto" }] },
    ]

    function _modeled() {
        const result = {}
        for (const domain of _schema) {
            const values = {}
            for (const row of domain.rows)
                values[row.key] = settingsManager[row.prop]
            result[domain.key] = values
        }
        return result
    }

    // Legacy key: enabled=false meant interval 0.
    function _applyLegacyAutoClose(o) {
        if (o.enabled === false) {
            autoCloseTimerInterval = 0
            delete o.enabled
        }
    }

    function _applyRows(obj, rows) {
        for (const r of rows) {
            const v = obj[r.key]
            if (v === undefined) continue
            const current = settingsManager[r.prop]
            const next = r.read ? r.read(v, current) : v
            // A var property emits on every new array, even an equal one, and every save reloads every process.
            if (typeof current === "object" && current !== null && JSON.stringify(next) === JSON.stringify(current)) continue
            settingsManager[r.prop] = next
        }
    }

    function applySettingsFromJson(jsonString) {
        try {
            let settings = JSON.parse(jsonString)

            if (!_isPlainObject(settings)) throw new Error("Invalid settings object")
            _rawSettings = settings
            lastRead = jsonString
            _applyingExternal = true

            for (const d of _schema) {
                try {
                    const obj = settings[d.key]
                    if (d.plainObject ? _isPlainObject(obj) : obj) {
                        _applyRows(obj, d.rows)
                        if (d.after) d.after(obj)
                    }
                } catch (e) {
                    console.error("Failed to apply settings." + d.key + ":", e)
                }
            }

            updateAnimationMultiplier()

            _settingsLoaded = true

            if (!_displayMonitorLatched) {
                initialDisplayMonitor = displayMonitor
                _displayMonitorLatched = true
            }

            _applyingExternal = false

            settingsChanged()
        } catch (e) {
            _applyingExternal = false
            // Keep the unreadable file recoverable until an explicit reset.
            _settingsLoaded = false
            console.error("Failed to parse settings JSON:", e)
            // Listeners seed from the first emit, and the defaults are what is in effect now.
            settingsChanged()
        }
    }

    function updateAnimationMultiplier() {
        switch (animationSpeed) {
            case "slow":
                animationDurationMultiplier = 1.5
                break
            case "normal":
                animationDurationMultiplier = 1.0
                break
            case "fast":
                animationDurationMultiplier = 0.6
                break
            case "instant":
                animationDurationMultiplier = 0.0
                break
            default:
                animationDurationMultiplier = 1.0
        }
    }

    // Observe atomic replacements directly. Never seed over an unreadable or malformed file.
    property FileView settingsWatcher: FileView {
        path: settingsManager.userSettingsFile
        watchChanges: true
        printErrors: false
        onFileChanged: if (!settingsManager.saveSettingsProcess.running) reload()
        onLoaded: {
            if (settingsManager.saveSettingsProcess.running) return
            const json = text()
            if (json !== settingsManager.lastRead || !settingsManager._settingsLoaded)
                settingsManager.applySettingsFromJson(json)
        }
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound && !settingsManager._settingsLoaded)
                settingsManager.defaults.path = settingsManager.defaultSettingsFile
        }
    }

    property FileView defaults: FileView {
        onLoaded: {
            settingsManager.applySettingsFromJson(text())
            settingsManager.lastRead = ""
            settingsManager.saveSettings()
        }
    }

    property Process saveSettingsProcess: Process {
        onExited: code => {
            if (code !== 0) console.warn("Settings write failed", code)
            if (settingsManager.pendingWrite) {
                const next = settingsManager.pendingWrite
                settingsManager.pendingWrite = ""
                settingsManager.writeSettings(next)
            } else {
                settingsManager.settingsWatcher.reload()
            }
        }
    }

    property Process resetProcess: Process {
        onExited: code => {
            if (code === 0) settingsManager.settingsWatcher.reload()
        }
    }
}
