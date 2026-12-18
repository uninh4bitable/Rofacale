import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// The bar unmaps in fullscreen. A separate, input-empty surface below clients
// keeps its Wayland lifetime independent of bar visibility and panel changes.
PanelWindow {
    id: anchor

    visible: false
    implicitWidth: 1
    implicitHeight: 1
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    focusable: false
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "mugen-caffeine"

    readonly property bool isInhibited: inhibitor.enabled
    function toggle() { visible = !visible }

    IdleInhibitor {
        id: inhibitor
        window: anchor
        enabled: anchor.visible && !!anchor.contentItem.Window.window
            && anchor.contentItem.Window.window.visible
    }

    IpcHandler {
        target: "caffeine"
        function toggle(): void { anchor.toggle() }
        function active(): bool { return anchor.isInhibited }
    }
}
