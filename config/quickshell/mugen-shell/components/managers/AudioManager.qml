import QtQuick
import Quickshell.Io

QtObject {
    id: audioManager

    property int volume: 0
    property bool isMuted: false
    property bool isAvailable: false
    property bool isHeadphone: false
    property bool headphoneReady: false

    property int micVolume: 0
    property bool micMuted: false
    property bool micAvailable: false

    property var sinks: []
    property var sources: []
    property string defaultSinkName: ""
    property string defaultSourceName: ""
    // pactl translates its labels and yes/no, and every parser here matches the English text.
    readonly property var cLocaleEnv: ({ "LC_ALL": "C" })

    // One snapshot of the server replaces eight pipelines per event (about 37 processes and nine
    // pactl connections, ~43 ms of CPU; now four processes, ~8 ms). pactl's JSON lists are one line
    // each with no trailing newline, so the separators are printed here.
    property Process stateProcess: Process {
        running: false
        environment: audioManager.cLocaleEnv
        command: ["bash", "-c", "pactl -f json info && echo && pactl -f json list sinks && echo && pactl -f json list sources && echo"]

        property string outputData: ""

        stdout: SplitParser {
            onRead: data => stateProcess.outputData += data + "\n"
        }

        onExited: (exitCode, exitStatus) => {
            const docs = stateProcess.outputData.split("\n").filter(l => l.length > 0)
            stateProcess.outputData = ""
            let parsed = null
            if (exitCode === 0 && docs.length === 3) {
                try {
                    parsed = docs.map(d => JSON.parse(d))
                } catch (e) {
                    console.warn("AudioManager: unreadable pactl state:", e)
                }
            }
            audioManager._applyState(parsed)
            if (audioManager._refreshPending) {
                audioManager._refreshPending = false
                audioManager.refresh()
            }
        }
    }

    // A change during a snapshot may be missing from it, so it earns exactly one more.
    property bool _refreshPending: false

    function refresh() {
        if (stateProcess.running) {
            _refreshPending = true
            return
        }
        stateProcess.running = true
    }

    // Kept for callers of the per-property refreshers; all read the same snapshot now.
    function updateVolume() { refresh() }
    function updateMuteStatus() { refresh() }
    function updateMicVolume() { refresh() }
    function updateMicMuteStatus() { refresh() }
    function updateHeadphoneStatus() { refresh() }
    function updateDevices() { refresh() }

    // First channel, as `get-sink-volume | grep -oP '\\d+%' | head -1` read it.
    function _firstPercent(volume) {
        if (!volume) return NaN
        const channels = Object.keys(volume)
        if (channels.length === 0) return NaN
        return parseInt(volume[channels[0]].value_percent)
    }

    function _deviceList(list, defaultName, skipMonitors) {
        let out = []
        for (const d of list) {
            if (skipMonitors && d.name.endsWith(".monitor")) continue
            out.push({ name: d.name, description: d.description || "", isDefault: d.name === defaultName })
        }
        return out
    }

    // Same results, per property, as the separate queries had; a failed snapshot fails each query.
    function _applyState(state) {
        const info = state ? state[0] : null
        const sinkList = state && Array.isArray(state[1]) ? state[1] : []
        const sourceList = state && Array.isArray(state[2]) ? state[2] : []
        const sinkName = info ? (info.default_sink_name || "") : ""
        const sourceName = info ? (info.default_source_name || "") : ""
        const sink = sinkList.find(d => d.name === sinkName)
        const source = sourceList.find(d => d.name === sourceName)

        if (sink) {
            const pct = _firstPercent(sink.volume)
            if (!isNaN(pct)) {
                volume = pct
                isAvailable = true
            }
            isMuted = sink.mute === true
        } else {
            isAvailable = false
        }

        if (source) {
            const pct = _firstPercent(source.volume)
            if (!isNaN(pct)) {
                micVolume = pct
                micAvailable = true
            }
            micMuted = source.mute === true
        } else {
            micAvailable = false
        }

        // The old query matched these words in the sink's name as well as its active port.
        const port = sink ? ("name:" + sinkName + " active port: " + (sink.active_port || "")).toLowerCase() : ""
        isHeadphone = ["headphone", "headset", "earphone", "earbud", "ear-piece"].some(w => port.includes(w))
        headphoneReady = true

        if (!info) return
        defaultSinkName = sinkName
        defaultSourceName = sourceName
        // Device menus are Repeater models: an identical list must not rebuild their delegates.
        const nextSinks = _deviceList(sinkList, sinkName, false)
        if (JSON.stringify(nextSinks) !== JSON.stringify(sinks)) sinks = nextSinks
        const nextSources = _deviceList(sourceList, sourceName, true)
        if (JSON.stringify(nextSources) !== JSON.stringify(sources)) sources = nextSources
    }

    property Process setVolumeProcess: Process {
        running: false
        command: []

        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                Qt.callLater(() => {
                    audioManager.updateVolume()
                })
            }
        }
    }

    property Process toggleMuteProcess: Process {
        running: false
        command: ["pactl", "set-sink-mute", "@DEFAULT_SINK@", "toggle"]

        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                Qt.callLater(() => {
                    audioManager.updateMuteStatus()
                })
            }
        }
    }

    property Process unmuteProcess: Process {
        running: false
        command: ["pactl", "set-sink-mute", "@DEFAULT_SINK@", "0"]
    }

    function setVolume(newVolume, limit = 100) {
        let clampedVolume = Math.max(0, Math.min(limit, Math.round(newVolume)))

        setVolumeProcess.command = ["pactl", "set-sink-volume", "@DEFAULT_SINK@", clampedVolume + "%"]
        setVolumeProcess.running = true
    }

    function toggleMute() {
        toggleMuteProcess.running = true
    }

    function unmute() {
        unmuteProcess.running = true
    }

    property Process setMicVolumeProcess: Process {
        running: false
        command: []

        onExited: (exitCode) => {
            if (exitCode === 0) {
                Qt.callLater(() => audioManager.updateMicVolume())
            }
        }
    }

    property Process toggleMicMuteProcess: Process {
        running: false
        command: ["pactl", "set-source-mute", "@DEFAULT_SOURCE@", "toggle"]

        onExited: (exitCode) => {
            if (exitCode === 0) {
                Qt.callLater(() => audioManager.updateMicMuteStatus())
            }
        }
    }

    property Process unmuteMicProcess: Process {
        running: false
        command: ["pactl", "set-source-mute", "@DEFAULT_SOURCE@", "0"]
    }

    function setMicVolume(newVolume) {
        let clampedVolume = Math.max(0, Math.min(100, Math.round(newVolume)))
        setMicVolumeProcess.command = ["pactl", "set-source-volume", "@DEFAULT_SOURCE@", clampedVolume + "%"]
        setMicVolumeProcess.running = true
    }

    function toggleMicMute() {
        toggleMicMuteProcess.running = true
    }

    function unmuteMic() {
        unmuteMicProcess.running = true
    }

    property Process setDefaultSinkProcess: Process {
        running: false
        command: []

        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                Qt.callLater(audioManager.refresh)
            }
        }
    }

    property Process setDefaultSourceProcess: Process {
        running: false
        command: []

        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                Qt.callLater(audioManager.refresh)
            }
        }
    }

    function setDefaultSink(sinkName) {
        setDefaultSinkProcess.command = ["pactl", "set-default-sink", sinkName]
        setDefaultSinkProcess.running = true
    }

    function setDefaultSource(sourceName) {
        setDefaultSourceProcess.command = ["pactl", "set-default-source", sourceName]
        setDefaultSourceProcess.running = true
    }

    // `pactl subscribe` dies with the PipeWire daemon, and nothing else refreshes the audio state.
    property bool monitorWasOffline: false
    property Timer monitorRestartTimer: Timer {
        interval: 2000
    }

    readonly property var refreshingFacilities: ["sink", "source", "server", "card"]

    property Process pulseEventMonitor: Process {
        command: ["pactl", "subscribe"]
        // A failed connection ends long before this debounce. A silent reconnect
        // needs one probe even if the device list itself hasn't changed.
        onStarted: if (audioManager.monitorWasOffline) audioManager.audioDebounceTimer.restart()
        running: !audioManager.monitorRestartTimer.running
        environment: audioManager.cLocaleEnv

        stdout: SplitParser {
            onRead: data => {
                const facility = data.match(/^Event '[^']*' on ([a-z-]+)/)
                if (facility && audioManager.refreshingFacilities.includes(facility[1])) {
                    audioDebounceTimer.restart()
                }
            }
        }

        // The stream ends when the process does, so this is where a dead monitor shows up.
        stderr: StdioCollector {
            onStreamFinished: {
                audioManager.isAvailable = false
                audioManager.micAvailable = false
                audioManager.monitorWasOffline = true
                audioManager.audioDebounceTimer.stop()
                audioManager.monitorRestartTimer.restart()
            }
        }
    }

    property Timer audioDebounceTimer: Timer {
        interval: 100
        repeat: false
        onTriggered: audioManager.refresh()
    }

    Component.onCompleted: refresh()

    Component.onDestruction: {
        if (pulseEventMonitor.running) {
            pulseEventMonitor.running = false
        }
    }
}
