import QtQuick
import Quickshell.Io

QtObject {
    id: batteryManager

    property bool present: false
    property int percentage: 0
    // "Charging", "Discharging", "Full", "Not charging", "Unknown"
    property string state: "Unknown"
    readonly property bool isCharging: state === "Charging" || state === "Full"

    readonly property var warnThresholds: [20, 10, 5]
    // The threshold already warned at, so a 10s poll does not repeat it. 0 re-arms.
    property int warnedAt: 0

    function _applyWarnings() {
        if (!present || isCharging) {
            warnedAt = 0
            return
        }
        if (warnedAt > 0 && percentage > warnedAt) warnedAt = 0
        let hit = 0
        for (const t of warnThresholds) if (percentage <= t) hit = t
        if (hit === 0 || (warnedAt !== 0 && hit >= warnedAt)) return
        warnedAt = hit
        if (warnProcess.running) return
        warnProcess.command = [
            "notify-send", "-a", "mugen-shell",
            "-u", hit <= 5 ? "critical" : "normal",
            hit <= 5 ? "Battery critically low" : "Battery low",
            percentage + "% remaining"
        ]
        warnProcess.running = true
    }

    // The battery's sysfs directory. bash finds it at start and again only after a read fails
    // (battery removed). Each 10 s poll reads its uevent file, which holds the charge and the state
    // together, on a pool thread: an ACPI battery read takes 6-9 ms (measured). The bar's CPU and
    // RAM meters keep that pool in use every 2 s, so this costs no thread and starts no process.
    property string path: ""
    // Set after a failed read: detection then runs at once (so a removed battery shows as absent at
    // that poll, as before) but the next read waits for the next poll, so a battery without a
    // capacity file cannot loop detect/read.
    property bool redetectOnly: false

    function refresh() {
        if (detectProcess.running) return
        if (path === "") detectProcess.running = true
        else readFile.reload()
    }

    property Timer pollTimer: Timer {
        interval: 10000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: batteryManager.refresh()
    }

    property Process detectProcess: Process {
        command: ["bash", "-c", "for d in /sys/class/power_supply/BAT*; do [ -d \"$d\" ] && echo \"$d\" && exit 0; done; echo ''"]
        running: false
        property string output: ""

        stdout: SplitParser {
            onRead: data => { detectProcess.output += data }
        }

        onExited: () => {
            const path = detectProcess.output.trim()
            detectProcess.output = ""
            const skipRead = batteryManager.redetectOnly
            batteryManager.redetectOnly = false
            if (path.length === 0) {
                batteryManager.present = false
                batteryManager.warnedAt = 0
                return
            }
            batteryManager.present = true
            if (!skipRead) batteryManager.path = path
        }
    }

    property FileView readFile: FileView {
        // Setting the path reads the file.
        path: batteryManager.path === "" ? "" : batteryManager.path + "/uevent"
        printErrors: false
        onLoaded: {
            const data = text()
            const pct = /^POWER_SUPPLY_CAPACITY=(\d+)$/m.exec(data)
            const state = /^POWER_SUPPLY_STATUS=(.+)$/m.exec(data)
            if (!pct || !state) {
                batteryManager._lost()
                return
            }
            batteryManager.percentage = parseInt(pct[1])
            batteryManager.state = state[1].trim()
            batteryManager._applyWarnings()
        }
        onLoadFailed: if (batteryManager.path !== "") batteryManager._lost()
    }

    // Gone or unreadable: look for the battery again now, as every poll once did.
    function _lost() {
        path = ""
        redetectOnly = true
        detectProcess.running = true
    }

    property Process warnProcess: Process {
        command: []
        running: false
    }
}
