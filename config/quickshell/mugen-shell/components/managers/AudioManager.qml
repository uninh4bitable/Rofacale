import QtQuick
import Quickshell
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

    // A single shell child owns both directions of the PipeWire-Pulse connection.
    // It sends a complete snapshot on connect and only when the visible state changes.
    property Process backend: Process {
        command: ["mugen-audio", String(Quickshell.processId)]
        running: !audioManager.retry.running
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                try {
                    audioManager._applyState(JSON.parse(line))
                } catch (e) {
                    console.warn("AudioManager: invalid snapshot:", e)
                }
            }
        }
        // FailedToStart emits runningChanged alone on this runtime. A first
        // install may deliver the binary after QML has already loaded.
        onRunningChanged: {
            if (running) return
            audioManager.isAvailable = false
            audioManager.micAvailable = false
            audioManager.retry.restart()
        }
    }

    property Timer retry: Timer { interval: 2000 }

    function send(request) {
        if (backend.running) backend.write(JSON.stringify(request) + "\n")
    }

    function refresh() { send("refresh") }
    function updateVolume() { refresh() }
    function updateMuteStatus() { refresh() }
    function updateMicVolume() { refresh() }
    function updateMicMuteStatus() { refresh() }
    function updateHeadphoneStatus() { refresh() }
    function updateDevices() { refresh() }
    function setVolume(value, limit = 100) {
        send({ volume: Math.max(0, Math.min(limit, Math.round(value))) })
    }
    function setMicVolume(value) {
        send({ mic_volume: Math.max(0, Math.min(100, Math.round(value))) })
    }
    function toggleMute() { send("toggle_mute") }
    function toggleMicMute() { send("toggle_mic_mute") }
    function unmute() { send({ mute: false }) }
    function unmuteMic() { send({ mic_mute: false }) }
    function setDefaultSink(name) { send({ sink: name }) }
    function setDefaultSource(name) { send({ source: name }) }

    function _deviceList(list, defaultName, skipMonitors) {
        let out = []
        for (const d of list) {
            if (skipMonitors && d.name.endsWith(".monitor")) continue
            out.push({ name: d.name, description: d.description || "", isDefault: d.name === defaultName })
        }
        return out
    }

    function _applyState(state) {
        const sinkList = state.sinks
        const sourceList = state.sources
        const sinkName = state.sink
        const sourceName = state.source
        const sink = sinkList.find(d => d.name === sinkName)
        const source = sourceList.find(d => d.name === sourceName)

        if (sink && sink.volume !== null) volume = sink.volume
        if (sink) isMuted = sink.mute
        isAvailable = !!sink && sink.volume !== null
        if (source && source.volume !== null) micVolume = source.volume
        if (source) micMuted = source.mute
        micAvailable = !!source && source.volume !== null

        // The old query matched these words in the sink's name as well as its active port.
        const port = sink ? ("name:" + sinkName + " active port: " + (sink.active_port || "")).toLowerCase() : ""
        isHeadphone = ["headphone", "headset", "earphone", "earbud", "ear-piece"].some(w => port.includes(w))
        headphoneReady = true

        defaultSinkName = sinkName
        defaultSourceName = sourceName
        // Device menus are Repeater models: an identical list must not rebuild their delegates.
        const nextSinks = _deviceList(sinkList, sinkName, false)
        if (JSON.stringify(nextSinks) !== JSON.stringify(sinks)) sinks = nextSinks
        const nextSources = _deviceList(sourceList, sourceName, true)
        if (JSON.stringify(nextSources) !== JSON.stringify(sources)) sources = nextSources
    }
}
