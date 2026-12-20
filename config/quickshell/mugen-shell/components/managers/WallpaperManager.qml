import QtQuick
import Quickshell
import Quickshell.Io
import "../../lib" as Theme

QtObject {
    id: wallpaperManager

    readonly property string cacheDir: Theme.Paths.cacheDir
    readonly property string dataDir: Theme.Paths.dataDir

    property string wallpaperDir: dataDir + "/wallpapers"
    property string thumbDir: cacheDir + "/wallpaper-thumbs"
    property string currentWallpaperFile: cacheDir + "/wallp/current_wallpaper_path.txt"

    property var wallpapers: []
    property string currentWallpaperPath: ""
    property bool isLoading: false

    property bool isInitialized: false

    // Raised by the picker so files dropped in while it is open show up without a reopen.
    property bool pickerOpen: false

    readonly property bool currentWallpaperExists:
        currentWallpaperPath.length > 0 && (wallpapers || []).indexOf(currentWallpaperPath) !== -1

    // Video path -> generation counter, which rides in the URL so Qt reloads a regenerated file.
    property var thumbTokens: ({})

    // path -> { h, c, l }; the thumb script measures it, so an unmeasured file simply has no entry.
    property var colors: ({})

    function applyColor(path, h, c, l) {
        let hue = parseInt(h)
        let chroma = parseFloat(c)
        let lightness = parseFloat(l)
        let prev = colors[path]
        if (prev && prev.h === hue && prev.c === chroma && prev.l === lightness)
            return

        let next = Object.assign({}, colors)
        next[path] = { "h": hue, "c": chroma, "l": lightness }
        colors = next
    }

    property Process mkdirProcess: Process {
        running: false
        command: []

        // Chained after the mkdir so a first run enumerates the folder it just created.
        onExited: () => {
            wallpaperManager.loadWallpapers()
        }
    }

    function loadWallpapers() {
        refreshWallpapers()
    }

    function refreshWallpapers() {
        if (!wallpaperProcess.running)
            wallpaperProcess.running = true
    }

    function setWallpaper(path) {
        // Detached: the script runs for seconds and a hot-reload would SIGTERM a tracked Process.
        Quickshell.execDetached(Theme.Paths.externalArgv([
            "bash",
            Quickshell.shellDir + "/scripts/change-wallpaper.sh",
            path
        ]))
    }

    function isVideoFile(path) {
        let lower = path.toLowerCase()
        return lower.endsWith('.mp4') || lower.endsWith('.webm') ||
               lower.endsWith('.mkv') || lower.endsWith('.gif')
    }

    // sync-wallpaper-thumbs.sh names the file the same way, so change both together.
    function thumbnailPathFor(path) {
        let rel = path.startsWith(wallpaperDir + "/") ? path.slice(wallpaperDir.length) : path
        return thumbDir + "/" + rel.replace(/%/g, "%25").replace(/\//g, "%2F") + ".png"
    }

    // A video has nothing to show until its thumbnail renders; an image can stand in for itself.
    function thumbnailSource(path) {
        let token = thumbTokens[path]
        if (token === undefined)
            return isVideoFile(path) ? "" : Theme.Paths.fileUrl(path)

        let url = Theme.Paths.fileUrl(thumbnailPathFor(path))
        return token > 0 ? url + "#" + token : url
    }

    function applyThumbState(state, videoPath) {
        let prev = thumbTokens[videoPath]
        if (state === "ok" && prev !== undefined)
            return

        let next = Object.assign({}, thumbTokens)
        next[videoPath] = (state === "new" && prev !== undefined) ? prev + 1 : 0
        thumbTokens = next
    }

    function pruneThumbTokens() {
        let list = wallpapers || []
        let next = {}
        let changed = false

        for (let key in thumbTokens) {
            if (list.indexOf(key) !== -1)
                next[key] = thumbTokens[key]
            else
                changed = true
        }

        if (changed)
            thumbTokens = next

        let nextColors = {}
        let colorsChanged = false

        for (let key in colors) {
            if (list.indexOf(key) !== -1)
                nextColors[key] = colors[key]
            else
                colorsChanged = true
        }

        if (colorsChanged)
            colors = nextColors
    }

    // The listing (paths and modification times) that the last thumbnail sync was started for.
    // Reset when the picker opens, so each opening checks the thumbnail cache once.
    property string _syncedListing: ""

    function syncThumbnails(listing) {
        if (thumbSyncProcess.running)
            return

        _syncedListing = listing
        thumbSyncProcess.command = [
            "bash",
            Quickshell.shellDir + "/scripts/sync-wallpaper-thumbs.sh",
            thumbDir,
            wallpaperDir
        ].concat(wallpapers || [])
        thumbSyncProcess.running = true
    }

    function sameList(a, b) {
        if (!a || !b || a.length !== b.length)
            return false
        for (let i = 0; i < a.length; i++) {
            if (a[i] !== b[i])
                return false
        }
        return true
    }

    property Process thumbSyncProcess: Process {
        command: []
        running: false

        stdout: SplitParser {
            onRead: data => {
                let parts = data.trim().split('\t')
                if (parts.length < 2)
                    return

                // A path may itself contain tabs, so the colour columns are taken from the end.
                let state = parts.shift()
                let color = parts.length >= 4 ? parts.splice(-3, 3) : null
                let path = parts.join('\t')

                wallpaperManager.applyThumbState(state, path)
                if (color)
                    wallpaperManager.applyColor(path, color[0], color[1], color[2])
            }
        }

        onExited: () => {
            wallpaperManager.pruneThumbTokens()
        }
    }

    property Process wallpaperProcess: Process {
        // The sentinel stands in for find's exit status, which onStreamFinished cannot see.
        // Each line is "<mtime> <path>", sorted on the path as before; the mtime lets the open
        // picker skip the thumbnail pass when nothing changed (-L: the target's time, as -nt uses).
        command: [
            "bash", "-c",
            "set -o pipefail; find -L \"$1\" -maxdepth 2 -type f \\( " +
            "-iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o " +
            "-iname '*.webp' -o -iname '*.mp4' -o -iname '*.webm' -o " +
            "-iname '*.mkv' -o -iname '*.gif' \\) -printf '%T@ %p\\n' | sort -k2 && echo __END__",
            "_", wallpaperManager.wallpaperDir
        ]
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                wallpaperManager.isLoading = false

                let lines = this.text.split("\n")
                if (lines.indexOf("__END__") === -1)
                    return

                let entries = lines.filter(l => l.length > 0 && l !== "__END__")
                let found = entries.map(l => l.slice(l.indexOf(" ") + 1))
                let listing = entries.join("\n")
                let changed = !wallpaperManager.sameList(found, wallpaperManager.wallpapers)
                if (changed)
                    wallpaperManager.wallpapers = found

                // A file replaced in place keeps its path but not its mtime, so the open picker
                // still catches it on the next poll; an unchanged folder costs no thumbnail pass.
                if (changed || (wallpaperManager.pickerOpen && listing !== wallpaperManager._syncedListing))
                    wallpaperManager.syncThumbnails(listing)
            }
        }
    }

    // Listing and thumbnail work belongs to the open picker.
    onPickerOpenChanged: if (pickerOpen) {
        _syncedListing = ""
        refreshWallpapers()
    }
    property Timer refreshTimer: Timer {
        interval: 2000
        running: wallpaperManager.pickerOpen
        repeat: true
        onTriggered: wallpaperManager.refreshWallpapers()
    }

    property FileView currentWallpaperWatcher: FileView {
        path: wallpaperManager.currentWallpaperFile
        watchChanges: true
        printErrors: false

        onFileChanged: reload()
        onLoaded: wallpaperManager.currentWallpaperPath = text().trim()
    }

    readonly property real neutralChroma: 0.10
    readonly property real darkLightness: 0.12

    // Hue is meaningless below these thresholds, so those files sort after the hue run instead of into it.
    function colorRank(path) {
        let c = colors[path]
        if (!c) return 3
        if (c.l < darkLightness) return 2
        if (c.c < neutralChroma) return 1
        return 0
    }

    readonly property var orderedWallpapers: {
        let list = (wallpapers || []).slice()
        let self = wallpaperManager
        list.sort((a, b) => {
            let ra = self.colorRank(a)
            let rb = self.colorRank(b)
            if (ra !== rb) return ra - rb
            if (ra === 0 && self.colors[a].h !== self.colors[b].h)
                return self.colors[a].h - self.colors[b].h
            return self.displayName(a).localeCompare(self.displayName(b))
        })
        return list
    }

    function displayName(path) {
        let name = path.split('/').pop()
        name = name.replace(/\.(mp4|webm|mkv|gif|png|jpe?g|webp)$/i, "")
        name = name.replace(/[-_.]?(moewalls[-_]com|1920x1080|4k[-_]live|hd[-_]live)/gi, "")
        name = name.replace(/[-_]wall$/i, "")
        return name.replace(/[-_]+/g, " ").trim()
    }

    property string searchQuery: ""

    readonly property var visibleWallpapers: {
        let query = searchQuery.trim().toLowerCase()
        if (query.length === 0)
            return orderedWallpapers
        let self = wallpaperManager
        return orderedWallpapers.filter(p => self.displayName(p).toLowerCase().indexOf(query) !== -1)
    }

    Component.onCompleted: {
        isLoading = true

        mkdirProcess.command = ["mkdir", "-p", thumbDir, wallpaperDir]
        mkdirProcess.running = true

        isInitialized = true
    }
}
