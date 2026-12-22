import QtQuick
import Quickshell
import "../../lib" as Theme

// Keeps Lilith's Real Wall (docs/REAL_WALL.md) in step with the settings, and says whether the
// picture wallpaper is in use: its picker, services and tasks only exist while `pictures` is true.
QtObject {
    id: root

    required property var settingsManager

    // An unreadable settings file counts as read: its defaults are in effect.
    property bool settingsRead: settingsManager._settingsLoaded
    property Connections settingsWatch: Connections {
        target: root.settingsManager
        function onSettingsChanged() { root.settingsRead = true }
    }

    // Until both sides have answered, neither background is assumed.
    readonly property bool known: settingsRead && (!Theme.Lilith.active || Theme.Lilith.stateKnown)
    readonly property bool enabled: known && settingsManager.realWallEnabled && Theme.Lilith.realWallSupported
    readonly property bool pictures: known && !enabled

    // A Lilith from before the chosen object shows the ring until the next login.
    readonly property string object: Theme.Lilith.realWallObjects.split(" ").includes(settingsManager.realWallObject)
        ? settingsManager.realWallObject : "ring"

    readonly property string request: !known || !Theme.Lilith.realWallSupported ? ""
        : enabled ? "realwall on " + object + (settingsManager.realWallSpin ? " spin" : " reactive")
            + (!Theme.Lilith.realWallInvertible ? "" : settingsManager.realWallInverted ? " inverted" : " normal")
        : "realwall off"

    // What Lilith shows counts too: a switch back while the script is still at work would be lost.
    readonly property string shown: Theme.Lilith.realWall

    onRequestChanged: Qt.callLater(apply)
    onShownChanged: Qt.callLater(apply)

    function apply() {
        if (request === "" || request === shown)
            return
        // Switching backgrounds is the login script's job: it stops a video, brings the picture
        // back and reads the same settings. Between two looks of Real Wall a line is enough.
        if (enabled && shown !== "realwall off")
            Theme.Lilith.send(request)
        else
            Quickshell.execDetached(Theme.Paths.externalArgv(["bash", Quickshell.shellDir + "/scripts/wallp-restore.sh"]))
    }
}
