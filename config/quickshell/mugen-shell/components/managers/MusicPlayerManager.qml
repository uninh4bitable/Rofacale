import QtQuick
import Quickshell.Io

QtObject {
    id: musicManager

    property var playerPriority: [
        "spotify",
        "spotifyd",
        "mpd",
        "strawberry",
        "rhythmbox",
        "clementine",
        "audacious",
        "vlc",
        "mpv",
        "firefox",
        "chromium",
        "chrome"
    ]

    property var ignoredPlayers: [
        "plasma-browser-integration",
        "kdeconnect"
    ]

    property string activePlayer: ""
    property var availablePlayers: []

    property string title: ""
    property string artist: ""
    property string album: ""
    property string artUrl: ""
    // A control character, since MPRIS titles can contain any printable separator.
    readonly property string metadataSeparator: "\u001e"
    // Any local MPRIS client can publish an artUrl; only web and file art gets loaded.
    readonly property string safeArtUrl: /^(https?:\/\/|file:\/\/|\/)/.test(artUrl) ? artUrl : ""
    property string _artTrackKey: ""
    property bool _artIsFallback: false
    property string _artCachedUrl: ""
    property string _artCachedSource: ""
    // Distinct from _artUnreachable, which is a fetch failure the retry timer keeps re-arming.
    property string _artBroken: ""
    property string _artVideoId: ""
    property string _artWanted: ""
    property real _artTrackSince: 0
    property string status: "Stopped"
    property bool isPlaying: status === "Playing"
    property bool isAvailable: availablePlayers.length > 0
    property real position: 0
    property real duration: 0
    property bool seekingSuspended: false
    property bool positionWanted: true

    property Process listPlayersProcess: Process {
        running: false
        command: ["playerctl", "-l"]

        property string outputData: ""

        stdout: SplitParser {
            onRead: data => listPlayersProcess.outputData += data + "\n"
        }

        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                let output = outputData.trim()
                if (output !== "") {
                    let players = output.split('\n').filter(p => p !== "")
                    players = players.filter(p => {
                        return !musicManager.ignoredPlayers.some(ignored => p.includes(ignored))
                    })
                    musicManager.availablePlayers = players
                    musicManager.selectBestPlayer(players)
                } else {
                    musicManager.availablePlayers = []
                    musicManager.activePlayer = ""
                    musicManager.resetMetadata()
                }
            } else {
                musicManager.availablePlayers = []
                musicManager.activePlayer = ""
                musicManager.resetMetadata()
            }
            outputData = ""
        }
    }

    function selectBestPlayer(availablePlayers) {
        if (availablePlayers.length === 0) {
            activePlayer = ""
            resetMetadata()
            return
        }

        if (activePlayer !== "" && availablePlayers.includes(activePlayer)) {
            return
        }

        for (let i = 0; i < playerPriority.length; i++) {
            let preferred = playerPriority[i]
            for (let j = 0; j < availablePlayers.length; j++) {
                if (availablePlayers[j].includes(preferred)) {
                    activePlayer = availablePlayers[j]
                    updateMetadata()
                    return
                }
            }
        }

        if (availablePlayers.length > 0) {
            activePlayer = availablePlayers[0]
            updateMetadata()
        }
    }

    function reportArtFailure(url) {
        if (url === "" || url !== artUrl) return
        // Refusing only once we are already showing the derivation is what stops the loop.
        if (url === _artCachedUrl && _artIsFallback) return
        // The poller compares against the source url, so a cached copy has to fail as its source.
        let failed = url === _artCachedUrl ? _artCachedSource : url
        let derived = youtubeThumbnail(_artVideoId)
        // With no derivation left, holding the url would keep the previous track's art on screen.
        if (derived === "" || derived === failed) {
            _artBroken = failed
            wantArt("")
            return
        }
        wantArt(derived)
        _artIsFallback = true
    }

    function extractYoutubeId(url) {
        if (!url) return ""
        var match = url.match(/(?:youtube\.com\/(?:watch\?.*v=|embed\/|shorts\/)|youtu\.be\/|music\.youtube\.com\/watch\?.*v=)([\w-]{11})/)
        return match ? match[1] : ""
    }

    // hqdefault is the largest size YouTube generates for every video; maxres/sd 404 on some.
    function youtubeThumbnail(id) {
        return id === "" ? "" : "https://img.youtube.com/vi/" + id + "/hqdefault.jpg"
    }

    // Firefox stages the cover it fetched for the page but never publishes it as mpris:artUrl.
    readonly property string firefoxArtSource: "firefox-mpris"
    readonly property int artStageGraceSeconds: 10

    readonly property string artCacheScript: 'dir="${XDG_CACHE_HOME:-$HOME/.cache}/mugen-shell/art"\n'
        + 'mkdir -p "$dir" || exit 1\n'
        + 'src="$1"\n'
        + 'key="$1"\n'
        + 'if [ "$src" = "firefox-mpris" ]; then\n'
        + '  src=$(ls -t "${XDG_CONFIG_HOME:-$HOME/.config}/mozilla/firefox/firefox-mpris/"* "$HOME/.mozilla/firefox/firefox-mpris/"* 2>/dev/null | head -1)\n'
        + '  [ -n "$src" ] && [ "$(stat -c %Y "$src")" -ge "$2" ] || exit 1\n'
        + '  key="$src:$(stat -c %Y "$src")"\n'
        + '  src="file://$src"\n'
        + 'fi\n'
        + 'f="$dir/$(printf %s "$key" | sha1sum | cut -c1-32)"\n'
        + 'if [ ! -s "$f" ]; then\n'
        + '  part="$f.$$.part"\n'
        + '  curl -sfL --max-time 10 --max-filesize 8388608 -o "$part" "$src" || { rm -f "$part"; exit 1; }\n'
        + '  mugen-ai art trim "$part" 2>/dev/null\n'
        + '  mv -f "$part" "$f" || exit 1\n'
        + '  ls -1t "$dir" | tail -n +129 | (cd "$dir" && xargs -r rm -f)\n'
        + 'fi\n'
        + 'printf %s "$f"\n'

    property string _artFetching: ""
    property string _artUnreachable: ""
    property string _artCacheOutput: ""


    // Publishing the source url would show the untrimmed image until the cached copy lands.
    function wantArt(url) {
        if (url === _artWanted) return
        _artWanted = url
        if (url === "" || url === _artCachedUrl) {
            artUrl = url
            return
        }
        cacheRemoteArt()
    }

    function cacheRemoteArt() {
        if (artCacheProcess.running) return
        // Firefox keeps one MPRIS art file at a time and unlinks it on the next track, so copy it out too.
        if (!_artWanted.startsWith("http://") && !_artWanted.startsWith("https://")
            && !_artWanted.startsWith("file://") && _artWanted !== firefoxArtSource) {
            artUrl = _artWanted
            return
        }
        // A fetch that failed still beats an empty slot, so show the source until a retry lands.
        if (_artWanted === _artUnreachable) {
            artUrl = _artWanted === firefoxArtSource ? "" : _artWanted
            return
        }
        if (_artWanted === _artCachedUrl) return
        _artFetching = _artWanted
        artCacheProcess.command = ["bash", "-c", artCacheScript, "bash", _artWanted,
                                  String(Math.floor(_artTrackSince))]
        artCacheProcess.running = true
    }

    // A fetch right after the switch can still see the previous cover, so a second look follows.
    function refetchFirefoxArt() {
        _artUnreachable = ""
        artRetryTimer.interval = 2000
        cacheRemoteArt()
        artRetryTimer.restart()
    }

    property Process artCacheProcess: Process {
        running: false
        command: []

        stdout: SplitParser {
            onRead: data => musicManager._artCacheOutput += data
        }

        onExited: (exitCode) => {
            let path = musicManager._artCacheOutput.trim()
            let source = musicManager._artFetching
            musicManager._artCacheOutput = ""
            musicManager._artFetching = ""
            const fetched = exitCode === 0 && path !== ""
            if (fetched) {
                musicManager.artRetryTimer.interval = 2000
                if (musicManager._artWanted === source) {
                    musicManager._artCachedSource = source
                    musicManager._artCachedUrl = "file://" + path
                    musicManager.artUrl = musicManager._artCachedUrl
                }
            } else {
                musicManager._artUnreachable = source
                musicManager.artRetryTimer.restart()
            }
            if (!fetched || musicManager._artWanted !== source) {
                Qt.callLater(() => musicManager.cacheRemoteArt())
            }
        }
    }

    property Timer artRetryTimer: Timer {
        interval: 2000
        repeat: false
        onTriggered: {
            musicManager.artRetryTimer.interval = Math.min(60000, musicManager.artRetryTimer.interval * 2)
            musicManager._artUnreachable = ""
            musicManager.cacheRemoteArt()
        }
    }


    property Process metadataProcess: Process {
        running: false
        command: activePlayer !== ""
            ? ["playerctl", "-p", activePlayer, "metadata",
               "--format", ["{{title}}", "{{artist}}", "{{album}}", "{{mpris:artUrl}}", "{{status}}", "{{xesam:url}}", "{{mpris:length}}"].join(musicManager.metadataSeparator)]
            : []

        property string outputData: ""

        stdout: SplitParser {
            onRead: data => metadataProcess.outputData += data
        }

        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0 && outputData.trim() !== "") {
                let parts = outputData.trim().split(musicManager.metadataSeparator)
                if (parts.length >= 5) {
                    let newTitle = parts[0] ? parts[0].trim() : ""
                    let newArtist = parts[1] ? parts[1].trim() : ""
                    let newAlbum = parts[2] ? parts[2].trim() : ""
                    let newArtUrl = parts[3] ? parts[3].trim() : ""
                    let newStatus = parts[4] ? parts[4].trim() : "Stopped"
                    let newUrl = (parts.length >= 6 && parts[5]) ? parts[5].trim() : ""
                    let lengthUs = parseFloat(parts[6])

                    // A YouTube Music playlist reports one url for every track, and reports it bare right after a switch.
                    let trackKey = newTitle + "|" + newArtist
                    let trackChanged = trackKey !== musicManager._artTrackKey
                    if (trackChanged) {
                        // A file staged before the shell started is still this track's, so only stamp later switches.
                        musicManager._artTrackSince = musicManager._artTrackKey === ""
                            ? 0
                            : Date.now() / 1000 - musicManager.artStageGraceSeconds
                        musicManager._artBroken = ""
                        musicManager._artVideoId = ""
                        musicManager._artTrackKey = trackKey
                    }

                    let knownId = musicManager._artVideoId
                    let videoId = musicManager.extractYoutubeId(newUrl) || knownId
                    let idAppeared = videoId !== knownId
                    if (idAppeared) musicManager._artVideoId = videoId

                    if (trackChanged || idAppeared || musicManager._artWanted === "") {
                        // The browser publishes a 60px cover for YouTube Music; the video thumbnail is the same art, larger.
                        let derived = musicManager.youtubeThumbnail(videoId)
                        if (derived !== "" && derived !== musicManager._artBroken) {
                            newArtUrl = derived
                            musicManager._artIsFallback = true
                        } else {
                            musicManager._artIsFallback = newArtUrl === ""
                            // Re-adopting a url that already failed to render would loop it back to empty.
                            if (newArtUrl === musicManager._artBroken) newArtUrl = ""
                            if (newArtUrl === "" && musicManager.activePlayer.includes("firefox")) {
                                newArtUrl = musicManager.firefoxArtSource
                            }
                        }
                    } else {
                        newArtUrl = musicManager._artWanted
                    }

                    // some players only expose xesam:title
                    if (newTitle === "" || newTitle === "Unknown") {
                        if (!altMetadataProcess.running) {
                            Qt.callLater(() => {
                                altMetadataProcess.running = true
                            })
                        }
                    }

                    musicManager.title = newTitle || ""
                    musicManager.artist = newArtist || ""
                    musicManager.album = newAlbum || ""
                    musicManager.wantArt(newArtUrl || "")
                    if (trackChanged && newArtUrl === musicManager.firefoxArtSource) musicManager.refetchFirefoxArt()
                    musicManager.status = newStatus || "Stopped"
                    musicManager.duration = isNaN(lengthUs) ? 0 : lengthUs / 1e6
                } else {
                    if (parts.length > 0) {
                        musicManager.title = parts[0] ? parts[0].trim() : ""
                    }
                    if (parts.length > 1) {
                        musicManager.artist = parts[1] ? parts[1].trim() : ""
                    }
                    if (parts.length > 4) {
                        musicManager.status = parts[4] ? parts[4].trim() : "Stopped"
                    }
                }
            } else {
                musicManager.duration = 0
                if (activePlayer !== "") {
                    Qt.callLater(() => {
                        musicManager.refreshPlayerList()
                    })
                }
            }
            outputData = ""
        }
    }

    property Process controlProcess: Process {
        running: false
        command: []

        onExited: (exitCode, exitStatus) => {
            Qt.callLater(() => {
                musicManager.updateMetadata()
            })
        }
    }

    function playPause() {
        if (activePlayer !== "") {
            controlProcess.command = ["playerctl", "-p", activePlayer, "play-pause"]
            controlProcess.running = true
        }
    }

    function next() {
        if (activePlayer !== "") {
            controlProcess.command = ["playerctl", "-p", activePlayer, "next"]
            controlProcess.running = true
        }
    }

    function previous() {
        if (activePlayer !== "") {
            controlProcess.command = ["playerctl", "-p", activePlayer, "previous"]
            controlProcess.running = true
        }
    }

    function updateMetadata() {
        if (activePlayer !== "" && !metadataProcess.running) {
            Qt.callLater(() => {
                if (activePlayer !== "" && !metadataProcess.running) {
                    metadataProcess.running = true
                }
            })
        }
    }
    
    property Process altMetadataProcess: Process {
        running: false
        command: activePlayer !== ""
            ? ["playerctl", "-p", activePlayer, "metadata", "xesam:title"]
            : []
        
        property string outputData: ""
        
        stdout: SplitParser {
            onRead: data => altMetadataProcess.outputData += data
        }
        
        onExited: (exitCode) => {
            if (exitCode === 0 && outputData.trim() !== "") {
                let altTitle = outputData.trim()
                if (altTitle !== "" && musicManager.title === "") {
                    musicManager.title = altTitle
                }
            }
            outputData = ""
        }
    }

    function refreshPlayerList() {
        if (!listPlayersProcess.running) {
            listPlayersProcess.running = true
        }
    }

    function resetMetadata() {
        title = ""
        artist = ""
        album = ""
        wantArt("")
        status = "Stopped"
    }

    function switchToPlayer(playerName) {
        if (availablePlayers.includes(playerName)) {
            activePlayer = playerName
            updateMetadata()
        }
    }

    property Process dbusMonitor: Process {
        command: [
            "dbus-monitor",
            "--session",
            "type='signal',interface='org.freedesktop.DBus.Properties',member='PropertiesChanged',arg0='org.mpris.MediaPlayer2.Player'",
            // Position is never in PropertiesChanged (MPRIS): a jump the player makes itself arrives here.
            "type='signal',interface='org.mpris.MediaPlayer2.Player',member='Seeked'",
            "type='signal',interface='org.freedesktop.DBus.ObjectManager',member='InterfacesAdded'",
            "type='signal',interface='org.freedesktop.DBus.ObjectManager',member='InterfacesRemoved'",
            "type='signal',sender='org.freedesktop.DBus',interface='org.freedesktop.DBus',member='NameOwnerChanged',arg0namespace='org.mpris.MediaPlayer2'"
        ]
        running: !musicManager.monitorRestartTimer.running

        stdout: SplitParser {
            onRead: data => {
                musicDebounceTimer.restart()
            }
        }

        // The stream ends when the process does, so this is where a dead monitor shows up.
        stderr: StdioCollector {
            onStreamFinished: musicManager.monitorRestartTimer.restart()
        }
    }

    // A bus hiccup would otherwise leave the media state frozen until the shell restarts.
    property Timer monitorRestartTimer: Timer {
        interval: 2000
    }
    
    property Timer musicDebounceTimer: Timer {
        interval: 200
        repeat: false
        onTriggered: {
            if (!listPlayersProcess.running) {
                refreshPlayerList()
            }
            if (activePlayer !== "" && !metadataProcess.running) {
                updateMetadata()
            }
            // Any player event can move the playhead (seek, track change, resume).
            musicManager.resyncPosition()
        }
    }

    Component.onCompleted: {
        refreshPlayerList()
    }

    Component.onDestruction: {
        if (dbusMonitor.running) {
            dbusMonitor.running = false
        }
    }

    // The panel's progress is extrapolated from the last reported position, as MPRIS intends
    // (Position is not signalled; Seeked is). playerctl is asked again when playback starts, on any
    // player event and positionResyncMs after the last answer, instead of every second: each query
    // also woke the player and the bus. A player whose playhead does not follow the extrapolation
    // (another rate, buffering, a coarse Position) is asked every second again, as before, until it
    // does. The drift allowed is relative, so a 1.5x player never passes after a short interval;
    // at 5 s it is 0.25 s, against up to a second for the once-a-second sample it replaces.
    readonly property int positionResyncMs: 5000
    readonly property real positionDrift: 0.05
    property real _positionBase: 0
    property real _positionAt: 0
    property bool _positionSteady: false
    // NaN after an event: the jump is expected, so it does not count against the player.
    property real _positionExpected: NaN
    property real _positionExpectedAfter: 0

    // A switch needs no bus event to make the old player's playhead meaningless.
    onActivePlayerChanged: {
        _positionAt = 0
        _positionSteady = false
    }

    function _extrapolatedPosition() {
        const p = _positionBase + (Date.now() - _positionAt) / 1000
        return duration > 0 ? Math.min(duration, p) : p
    }

    function resyncPosition() {
        if (positionTimer.running) {
            _positionAt = 0
            updatePosition()
        }
    }

    function updatePosition() {
        if (activePlayer === "" || seekingSuspended) return
        if (!positionProcess.running) {
            _positionExpected = _positionAt > 0 ? _extrapolatedPosition() : NaN
            _positionExpectedAfter = _positionAt > 0 ? (Date.now() - _positionAt) / 1000 : 0
            positionProcess.command = ["playerctl", "-p", activePlayer, "position"]
            positionProcess.running = true
        }
    }

    function seek(seconds) {
        if (activePlayer === "") return
        const clamped = Math.max(0, Math.min(duration > 0 ? duration : seconds, seconds))
        seekProcess.command = ["playerctl", "-p", activePlayer, "position", clamped.toString()]
        seekProcess.running = true
        // optimistic local: slider follows cursor instantly
        position = clamped
        _positionBase = clamped
        _positionAt = Date.now()
    }

    property Process positionProcess: Process {
        command: []
        running: false
        property string outputData: ""

        stdout: SplitParser {
            onRead: data => positionProcess.outputData += data
        }

        onExited: () => {
            const pos = parseFloat(positionProcess.outputData)
            positionProcess.outputData = ""
            if (musicManager.seekingSuspended) return
            musicManager.position = isNaN(pos) ? 0 : pos
            musicManager._positionBase = musicManager.position
            // A failed read is retried on the next tick rather than extrapolated from 0.
            musicManager._positionAt = isNaN(pos) ? 0 : Date.now()
            const expected = musicManager._positionExpected
            const allowed = Math.max(0.05, musicManager.positionDrift * musicManager._positionExpectedAfter)
            musicManager._positionSteady = !isNaN(pos) && !isNaN(expected) && Math.abs(pos - expected) <= allowed
        }
    }

    property Process seekProcess: Process {
        command: []
        running: false
    }

    property Timer positionTimer: Timer {
        interval: 1000
        repeat: true
        running: musicManager.isPlaying && musicManager.activePlayer !== "" && musicManager.positionWanted
        triggeredOnStart: true
        // Paused, hidden or another player: the stored base is stale by the next start.
        onRunningChanged: {
            musicManager._positionAt = 0
            musicManager._positionSteady = false
        }
        onTriggered: {
            if (musicManager.activePlayer === "" || musicManager.seekingSuspended) return
            // The margin absorbs tick jitter: the answer lands a few ms after its tick.
            const due = (musicManager._positionSteady ? musicManager.positionResyncMs : musicManager.positionTimer.interval) - 100
            if (musicManager._positionAt === 0 || Date.now() - musicManager._positionAt >= due)
                musicManager.updatePosition()
            else
                musicManager.position = musicManager._extrapolatedPosition()
        }
    }
}
