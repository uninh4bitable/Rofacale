pragma Singleton
import QtQuick
import Quickshell

QtObject {
    readonly property string dataHome: {
        let xdg = Quickshell.env("XDG_DATA_HOME")
        if (!xdg || xdg === "") xdg = Quickshell.env("HOME") + "/.local/share"
        return xdg
    }
    readonly property string dataDir: dataHome + "/mugen-shell"
    readonly property string cacheDir: {
        let xdg = Quickshell.env("XDG_CACHE_HOME")
        if (!xdg || xdg === "") xdg = Quickshell.env("HOME") + "/.cache"
        return xdg + "/mugen-shell"
    }
    readonly property string stateDir: {
        let xdg = Quickshell.env("XDG_STATE_HOME")
        if (!xdg || xdg === "") xdg = Quickshell.env("HOME") + "/.local/state"
        return xdg + "/mugen-shell"
    }
    readonly property string soundsDir: dataDir + "/sounds"
    readonly property string timerSoundsDir: dataDir + "/timer-sounds"

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || ""

    // An opt-in allocator policy for the bar must not follow applications it opens.
    function externalArgv(argv) {
        if (Quickshell.env("MUGEN_SCOPED_ALLOCATOR") !== "1") return argv
        // Pass argv positionally. Even after --, env would treat a filename with '=' as an assignment.
        return ["/usr/bin/bash", "-c", 'unset MALLOC_CONF MUGEN_SCOPED_ALLOCATOR; exec -- "$@"',
                "mugen-external"].concat(argv)
    }

    function fileUrl(path) {
        return "file://" + path.split("/").map(encodeURIComponent).join("/")
    }
}
