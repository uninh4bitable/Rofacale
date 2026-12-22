import QtQuick
import Quickshell.Io
import Quickshell.Services.Mpris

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
    readonly property string prefix: "org.mpris.MediaPlayer2."
    readonly property var players: Mpris.players.values.filter(p =>
        p.dbusName.startsWith(prefix) && !ignoredPlayers.some(i => p.dbusName.includes(i)))
    readonly property var availablePlayers: players.map(p => p.dbusName.slice(prefix.length))
    readonly property MprisPlayer player: players.find(p => p.dbusName === prefix + activePlayer) ?? null

    property string title: ""
    property string artist: ""
    property string album: ""
    property string artUrl: ""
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
    readonly property string status: player ? MprisPlaybackState.toString(player.playbackState) : "Stopped"
    property bool isPlaying: status === "Playing"
    property bool isAvailable: availablePlayers.length > 0
    property real position: 0
    readonly property real duration: player && player.lengthSupported ? player.length : 0
    property bool seekingSuspended: false
    property bool positionWanted: true

    // Players become ready independently. Pick by priority over the initial batch,
    // then keep a surviving selection even when a higher-priority service joins.
    property Timer initialBatch: Timer { interval: 200 }
    onAvailablePlayersChanged: {
        if (availablePlayers.length === 0) {
            initialBatch.stop()
            activePlayer = ""
        } else if (!availablePlayers.includes(activePlayer) || initialBatch.running) {
            if (!activePlayer) initialBatch.start()
            selectBestPlayer(availablePlayers)
        }
    }

    function selectBestPlayer(names) {
        for (const priority of playerPriority) {
            const name = names.find(n => n.includes(priority))
            if (name) {
                activePlayer = name
                return
            }
        }
        activePlayer = names[0] || ""
    }

    function switchToPlayer(name) {
        if (availablePlayers.includes(name)) {
            initialBatch.stop()
            activePlayer = name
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

    function updateMetadata() {
        if (!player) {
            title = artist = album = _artTrackKey = ""
            wantArt("")
            return
        }
        const newTitle = player.trackTitle.trim()
        const newArtist = player.trackArtist.trim()
        const newAlbum = player.trackAlbum.trim()
        let newArtUrl = player.trackArtUrl.trim()
        const newUrl = String(player.metadata["xesam:url"] || "").trim()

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

        title = newTitle
        artist = newArtist
        album = newAlbum
        wantArt(newArtUrl)
        if (trackChanged && newArtUrl === firefoxArtSource) refetchFirefoxArt()
    }

    // Some players omit capability flags but still accept the commands.
    property Process legacyControl: Process {}
    function control(action) {
        if (player) legacyControl.exec(["playerctl", "-p", activePlayer, action])
    }
    function playPause() {
        if (player && player.canTogglePlaying) player.togglePlaying()
        else control("play-pause")
    }
    function next() {
        if (player && player.canGoNext) player.next()
        else control("next")
    }
    function previous() {
        if (player && player.canGoPrevious) player.previous()
        else control("previous")
    }

    // Quickshell owns discovery, PropertiesChanged and Seeked on its session bus.
    // Its position getter extrapolates from the last event, even after a silent
    // discontinuity. Keep Pulse's visible-only correction window for that case.
    property Connections events: Connections {
        target: musicManager.player
        function onMetadataChanged() { Qt.callLater(musicManager.updateMetadata) }
        function onPositionChanged() { musicManager.fromPlayer() }
        function onRateChanged() {
            musicManager.generation++
            musicManager.correctPosition()
        }
        function onTrackChanged() {
            musicManager.generation++
            musicManager.sampledAt = 0
        }
        function onPlaybackStateChanged() { musicManager.fromPlayer() }
    }

    onPlayerChanged: {
        _artTrackKey = ""
        Qt.callLater(updateMetadata)
        fromPlayer()
        if (positionWanted && player) correctPosition()
    }

    property real base: 0
    property real sampledAt: 0
    property int generation: 0
    property int correctionGeneration: 0
    property bool steady: true
    readonly property real rate: player && isFinite(player.rate) ? player.rate : 1

    function estimate(now) {
        if (!sampledAt) return 0
        const value = base + rate * (now - sampledAt) / 1000
        return Math.max(0, duration > 0 ? Math.min(duration, value) : value)
    }

    function accept(seconds, stable) {
        generation++
        base = position = seconds
        sampledAt = Date.now()
        steady = stable
    }

    function fromPlayer() {
        if (!seekingSuspended) accept(player ? player.position : 0, true)
    }

    function seek(seconds) {
        if (!player) return
        const clamped = Math.max(0, Math.min(duration > 0 ? duration : seconds, seconds))
        if (player.canSeek && player.positionSupported) player.position = clamped
        else legacyControl.exec(["playerctl", "-p", activePlayer, "position", String(clamped)])
        // With no readable Position a rejected request cannot be corrected.
        // Let an actual Seeked signal confirm the move in that case.
        if (player.positionSupported) accept(clamped, true)
    }

    function correctPosition() {
        if (!player || !player.positionSupported || !positionWanted || seekingSuspended || correction.running) return
        correctionGeneration = generation
        correction.command = ["dbus-send", "--session", "--print-reply=literal", "--reply-timeout=900",
                              "--dest=" + player.dbusName, "/org/mpris/MediaPlayer2",
                              "org.freedesktop.DBus.Properties.Get", "string:org.mpris.MediaPlayer2.Player",
                              "string:Position"]
        correction.running = true
    }

    property Process correction: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                // Ignore a reply superseded by a seek, rate, track or player change.
                if (musicManager.correctionGeneration !== musicManager.generation || !musicManager.positionWanted
                    || musicManager.seekingSuspended || !musicManager.player) return
                const m = this.text.match(/int64\s+(\d+)/)
                if (!m) {
                    musicManager.steady = false
                    return
                }
                const now = Date.now()
                const value = Number(m[1]) / 1e6
                const tolerance = Math.max(0.05, 0.05 * (now - musicManager.sampledAt) / 1000)
                musicManager.accept(value, Math.abs(value - musicManager.estimate(now)) <= tolerance)
            }
        }
    }

    onPositionWantedChanged: {
        generation++
        if (positionWanted) correctPosition()
    }

    property Timer positionTimer: Timer {
        interval: 1000
        repeat: true
        running: musicManager.isPlaying && musicManager.positionWanted
                 && !!musicManager.player && musicManager.player.positionSupported
        onTriggered: {
            if (musicManager.seekingSuspended) return
            const now = Date.now()
            musicManager.position = musicManager.estimate(now)
            if (!musicManager.steady || now - musicManager.sampledAt >= 4900)
                musicManager.correctPosition()
        }
    }
}
