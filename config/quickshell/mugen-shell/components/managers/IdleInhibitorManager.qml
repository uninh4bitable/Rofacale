import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../../lib" as Theme

// The bar unmaps in fullscreen. A separate, input-empty surface below clients
// keeps its Wayland lifetime independent of bar visibility and panel changes.
PanelWindow {
    id: anchor

    visible: store ? store.enabled : _ownEnabled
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

    readonly property bool isInhibited: inhibitor.enabled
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
        if (_live && stateFile.path) stateFile.setText((isInhibited ? "on " : "off ") + Quickshell.processId + "\n")
    }
    onIsInhibitedChanged: _publish()
    Component.onCompleted: _publish()
    Component.onDestruction: _live = false

    IpcHandler {
        target: "caffeine"
        function toggle(): void { anchor.toggle() }
        function active(): bool { return anchor.isInhibited }
    }
}
