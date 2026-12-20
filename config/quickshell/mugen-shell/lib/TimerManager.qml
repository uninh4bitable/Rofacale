import QtQuick
import Quickshell.Io

QtObject {
    id: timerManager

    property string stateFile: Paths.stateDir + "/timer.json"

    property bool running: false
    property bool paused: false
    property int durationSec: 0
    property real endTime: 0
    property int pausedRemainingSec: 0
    // Drives the bar's looping completion sound and timer panel auto-open.
    property bool alerting: false

    // tick only runs while the timer does, so every function changing the countdown must refresh this first.
    property real now: Date.now()

    readonly property int remainingSec: {
        if (!running) return durationSec
        if (paused) return pausedRemainingSec
        return Math.max(0, Math.ceil((endTime - now) / 1000))
    }

    property bool _applyingExternal: false

    signal completed()

    function start(seconds) {
        if (seconds <= 0) return
        now = Date.now()
        alerting = false
        durationSec = seconds
        endTime = now + seconds * 1000
        running = true
        paused = false
        pausedRemainingSec = 0
        save()
    }

    function dismissAlert() {
        if (!alerting) return
        alerting = false
        durationSec = 0
        save()
    }

    function pause() {
        if (!running || paused) return
        now = Date.now()
        pausedRemainingSec = remainingSec
        paused = true
        save()
    }

    function resume() {
        if (!running || !paused) return
        now = Date.now()
        endTime = now + pausedRemainingSec * 1000
        paused = false
        pausedRemainingSec = 0
        save()
    }

    function cancel() {
        running = false
        paused = false
        endTime = 0
        durationSec = 0
        pausedRemainingSec = 0
        alerting = false
        save()
    }

    function save() {
        if (_applyingExternal) return

        let payload = {
            "running": running,
            "paused": paused,
            "durationSec": durationSec,
            "endTime": endTime,
            "pausedRemainingSec": pausedRemainingSec,
            "alerting": alerting
        }
        let json = JSON.stringify(payload, null, 2)
        // Same atomic tmp + rename as SettingsManager: a FileView watcher can read mid-truncate.
        saveProcess.command =
            JsonStore.atomicWriteArgv(Paths.stateDir, stateFile, json)
        saveProcess.running = true
    }

    function loadState() {
        readProcess.command = ["cat", stateFile]
        readProcess.running = true
    }

    function applyFromJson(jsonString) {
        try {
            let s = JSON.parse(jsonString)
            _applyingExternal = true
            now = Date.now()

            if (s.durationSec !== undefined) durationSec = s.durationSec
            if (s.endTime !== undefined) endTime = s.endTime
            if (s.pausedRemainingSec !== undefined) pausedRemainingSec = s.pausedRemainingSec
            if (s.paused !== undefined) paused = s.paused
            if (s.running !== undefined) running = s.running
            if (s.alerting !== undefined) alerting = s.alerting

            if (running && !paused && endTime > 0 && endTime <= now) {
                running = false
                paused = false
                endTime = 0
                pausedRemainingSec = 0
                alerting = true
                _applyingExternal = false
                completed()
                save()
                return
            }

            _applyingExternal = false
        } catch (e) {
            _applyingExternal = false
            console.error("Failed to parse timer state:", e)
        }
    }

    // Every consumer shows whole seconds, so the tick lands just after remainingSec changes (and just
    // after endTime) instead of polling five times a second: one GUI-thread wake per displayed second,
    // and expiry within tickSlackMs of endTime rather than up to a whole 200 ms poll late. The slack
    // covers a coarse timer firing slightly early; an early wake only re-arms for the remainder.
    readonly property int tickSlackMs: 10

    // restart() stops and starts the timer, which emits runningChanged and would re-enter.
    property bool _rearming: false

    function _rearm() {
        if (_rearming || !tick || !tick.running) return
        _rearming = true
        const left = endTime - Date.now()
        const toBoundary = left > 0 ? (left % 1000 || 1000) : 0
        tick.interval = toBoundary + tickSlackMs
        tick.restart()
        _rearming = false
    }

    onEndTimeChanged: _rearm()

    property Timer tick: Timer {
        interval: 1000
        running: timerManager.running && !timerManager.paused
        repeat: true
        onRunningChanged: timerManager._rearm()
        onTriggered: {
            timerManager.now = Date.now()
            if (timerManager.running && !timerManager.paused && timerManager.remainingSec === 0) {
                timerManager.running = false
                timerManager.paused = false
                timerManager.endTime = 0
                timerManager.pausedRemainingSec = 0
                timerManager.alerting = true
                timerManager.save()
                timerManager.completed()
                return
            }
            timerManager._rearm()
        }
    }

    property FileView stateWatcher: FileView {
        path: timerManager.stateFile
        watchChanges: true
        preload: false
        printErrors: false

        onFileChanged: {
            timerManager.loadState()
        }
    }

    property Process readProcess: Process {
        command: []
        running: false
        property string output: ""

        stdout: SplitParser {
            onRead: data => { readProcess.output += data }
        }

        onExited: (exitCode) => {
            if (exitCode === 0 && readProcess.output.trim().length > 0) {
                applyFromJson(readProcess.output)
            }
            readProcess.output = ""
        }
    }

    property Process saveProcess: Process {
        command: []
        running: false
        stdout: SplitParser { onRead: data => {} }
        stderr: SplitParser { onRead: data => {} }
    }

    Component.onCompleted: loadState()
}
