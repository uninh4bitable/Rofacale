import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../../lib" as Theme

// The bar unmaps in fullscreen. Keep the old bottom layer as a fallback for
// missing binaries, unsupported protocols and failure of the native client.
PanelWindow {
    id: anchor

    readonly property bool requested: store ? store.enabled : _ownEnabled
    property bool fallback: false
    property bool ready: false
    visible: requested && fallback
    onRequestedChanged: {
        if (!requested) {
            ready = false
            fallback = false
            Qt.callLater(_publish)
        }
    }

    Process {
        command: ["mugen-caffeine", String(Quickshell.processId)]
        running: anchor.requested && !anchor.fallback
        stdout: SplitParser {
            onRead: data => {
                if (data === "ready" && anchor.requested && !anchor.fallback) anchor.ready = true
            }
        }
        onExited: {
            anchor.ready = false
            if (anchor.requested) anchor.fallback = true
        }
    }

    // FailedToStart does not emit exited in Quickshell. Also cover a stalled handshake.
    Timer {
        interval: 1000
        running: anchor.requested && !anchor.ready && !anchor.fallback
        onTriggered: anchor.fallback = true
    }
    implicitWidth: 1
    implicitHeight: 1
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    focusable: false
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "mugen-caffeine"

    // shell.qml's PersistentProperties: kept across hot reloads (deploys, edits) of this process
    // only. A restarted shell or a new session starts with Caffeine off, so locking never depends on
    // state left by another process.
    property QtObject store: null
    // Without a store (this file loaded next to an older shell.qml, as a shell that cannot be held
    // does part way through an upgrade) Caffeine still works, without surviving reloads.
    property bool _ownEnabled: false

    readonly property bool isInhibited: (requested && ready) || inhibitor.enabled
    function toggle() {
        if (store) store.enabled = !store.enabled
        else _ownEnabled = !_ownEnabled
    }

    IdleInhibitor {
        id: inhibitor
        window: anchor
        enabled: anchor.visible && !!anchor.contentItem.Window.window
            && anchor.contentItem.Window.window.visible
    }

    // "on|off PID" for Sentinel (docs/SENTINEL.md), written when the inhibitor changes and when this
    // generation loads. The PID tells a reader whether the file belongs to the running shell.
    FileView {
        id: stateFile
        path: Theme.Paths.runtimeDir ? Theme.Paths.runtimeDir + "/mugen-caffeine" : ""
        blockLoading: false
        printErrors: false
    }
    // A generation being torn down by a reload must not overwrite what its successor wrote.
    property bool _live: true
    function _publish() {
        // PersistentProperties restores the request after component construction.
        // Do not publish the new generation's temporary defaults during that handoff.
        if (requested && !isInhibited) return
        if (_live && stateFile.path) stateFile.setText((isInhibited ? "on " : "off ") + Quickshell.processId + "\n")
    }
    onIsInhibitedChanged: _publish()
    Component.onCompleted: Qt.callLater(_publish)
    Component.onDestruction: _live = false

    IpcHandler {
        target: "caffeine"
        function toggle(): void { anchor.toggle() }
        // Reload control must see the retained intent even during the first roundtrip.
        function active(): bool { return anchor.requested }
    }
}
