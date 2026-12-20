import QtQuick
import Quickshell
import Quickshell.Io
import "../../lib" as Theme

QtObject {
    id: screenshotManager

    property string picturesDir: ""
    readonly property string screenshotDir: picturesDir ? picturesDir + "/mugen-screenshots" : ""

    property bool directoryReady: false
    signal refreshRequested()

    property Process resolveDirProcess: Process {
        command: ["bash", Quickshell.shellDir + "/scripts/pictures-dir.sh"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                screenshotManager.picturesDir = text.trim() || Quickshell.env("HOME") + "/Pictures"
            }
        }
        onExited: if (screenshotManager.screenshotDir) screenshotManager.ensureDirProcess.running = true
    }

    property Process ensureDirProcess: Process {
        command: ["mkdir", "-p", screenshotManager.screenshotDir]
        running: false
        onExited: screenshotManager.directoryReady = true
    }

    property Process openScreenshotProcess: Process {
        command: []
        running: false
    }

    property Process captureProcess: Process {
        command: []
        running: false
    }

    // Owned here, not by the menu: closing the menu destroys its loader mid-call.
    function capture(mode) {
        if (captureProcess.running) return
        captureProcess.command = [Quickshell.shellDir + "/scripts/take-screenshot.sh", mode]
        captureProcess.running = true
    }

    function openScreenshot(filePath) {
        if (!filePath) return
        openScreenshotProcess.command = Theme.Paths.externalArgv(["imv", filePath])
        openScreenshotProcess.running = true
    }

    property Process deleteScreenshotProcess: Process {
        command: []
        running: false

        onExited: {
            screenshotManager.refreshRequested()
        }
    }

    function deleteScreenshot(filePath) {
        if (!filePath || deleteScreenshotProcess.running) {
            return
        }
        deleteScreenshotProcess.command = ["rm", "-f", filePath]
        deleteScreenshotProcess.running = true
    }

    property Process copyScreenshotProcess: Process {
        command: []
        running: false
    }

    function copyScreenshot(filePath) {
        if (!filePath || copyScreenshotProcess.running) {
            return
        }
        copyScreenshotProcess.command = ["bash", "-c", "wl-copy < \"$1\"", "bash", filePath]
        copyScreenshotProcess.running = true
    }
}
