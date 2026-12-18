import QtQuick
import Quickshell

QtObject {
    id: iconProvider

    property bool useVolumeIcons: true
    property bool useMusicIcons: true

    readonly property string basePath: Quickshell.shellDir + "/assets/icons"

    readonly property string captureRegionSvg: basePath + "/capture-region.svg"
    readonly property string captureWindowSvg: basePath + "/capture-window.svg"
    readonly property string captureScreenSvg: basePath + "/capture-screen.svg"
    readonly property string captureGallerySvg: basePath + "/capture-gallery.svg"

    readonly property string volumeMutedSvg: basePath + "/volume-mute.svg"
    readonly property string volumeDownSvg: basePath + "/volume-down.svg"
    readonly property string volumeUpSvg: basePath + "/volume-up.svg"
    readonly property string headphonesSvg: basePath + "/headphones.svg"

    readonly property string musicSvg: basePath + "/music.svg"
    readonly property string playSvg: basePath + "/play.svg"
    readonly property string pauseSvg: basePath + "/pause.svg"
    readonly property string trackPreviousSvg: basePath + "/track-previous.svg"
    readonly property string trackNextSvg: basePath + "/track-next.svg"

    readonly property string notificationSvg: basePath + "/notification.svg"
    readonly property string notificationOffSvg: basePath + "/notification-off.svg"

    readonly property string wifiSvg: basePath + "/wifi.svg"
    readonly property string wifiOffSvg: basePath + "/wifi-off.svg"

    readonly property string bluetoothSvg: basePath + "/bluetooth.svg"
    readonly property string bluetoothSlashSvg: basePath + "/bluetooth-slash.svg"
    readonly property string bluetoothSearchingSvg: basePath + "/bluetooth-searching.svg"
    readonly property string bluetoothConnectedSvg: basePath + "/bluetooth-connected.svg"
    readonly property string airplaneSvg: basePath + "/airplane.svg"
    readonly property string batterySvg: basePath + "/battery.svg"

    readonly property string wallpaperSvg: basePath + "/wallpaper.svg"

    readonly property string clipboardSvg: basePath + "/clipboard.svg"
    readonly property string copySvg: basePath + "/copy.svg"
    readonly property string refreshSvg: basePath + "/refresh-outline.svg"

    readonly property string trashSvg: basePath + "/trash.svg"
    readonly property string plusSvg: basePath + "/plus.svg"
    readonly property string sidebarSvg: basePath + "/sidebar.svg"

    readonly property string appLauncherSvg: basePath + "/app-launcher.svg"
    readonly property string searchSvg: basePath + "/search.svg"
    readonly property string settingsSvg: basePath + "/settings.svg"
    readonly property string wrenchSvg: basePath + "/wrench.svg"
    readonly property string arrowDownwardSvg: basePath + "/arrow-downward-fill.svg"
    readonly property string chevronDownSvg: basePath + "/chevron-down.svg"
    readonly property string refreshOutlineSvg: basePath + "/refresh-outline.svg"

    readonly property var iconData: QtObject {
        property var lock: ({ type: "svg", value: basePath + "/lock.svg" })
        property var search: ({ type: "svg", value: searchSvg })
        property var clipboard: ({ type: "svg", value: clipboardSvg })
        property var eyeOpen: ({ type: "svg", value: basePath + "/eye-open.svg" })
        property var eyeClosed: ({ type: "svg", value: basePath + "/eye-closed.svg" })
    }

    function getVolumeIcon(volume, isMuted, isHeadphone) {
        if (isHeadphone && useVolumeIcons) {
            return { type: "svg", value: headphonesSvg, variant: "headphones" }
        } else if (isHeadphone && !useVolumeIcons) {
            return { type: "text", value: "🎧" }
        }

        if (useVolumeIcons) {
            if (volume === 0 || isMuted) {
                return { type: "svg", value: volumeMutedSvg, variant: "muted" }
            } else if (volume < 50) {
                return { type: "svg", value: volumeDownSvg, variant: "down" }
            } else {
                return { type: "svg", value: volumeUpSvg, variant: "up" }
            }
        } else {
            if (volume === 0 || isMuted) {
                return { type: "text", value: "🔇" }
            } else if (volume < 50) {
                return { type: "text", value: "🔉" }
            } else {
                return { type: "text", value: "🔊" }
            }
        }
    }

    function getPlayPauseIcon(isPlaying) {
        if (useMusicIcons) {
            return { type: "svg", value: isPlaying ? pauseSvg : playSvg }
        } else {
            return { type: "text", value: isPlaying ? "⏸" : "▶" }
        }
    }

    function getPreviousIcon() {
        return useMusicIcons
            ? { type: "svg", value: trackPreviousSvg }
            : { type: "text", value: "⏮" }
    }

    function getNextIcon() {
        return useMusicIcons
            ? { type: "svg", value: trackNextSvg }
            : { type: "text", value: "⏭" }
    }

    function getBluetoothIcon(isPowered, isScanning, hasConnectedDevices) {
        if (!isPowered) {
            return { type: "svg", value: bluetoothSlashSvg }
        } else if (isScanning) {
            return { type: "svg", value: bluetoothSearchingSvg }
        } else if (hasConnectedDevices) {
            return { type: "svg", value: bluetoothConnectedSvg }
        } else {
            return { type: "svg", value: bluetoothSvg }
        }
    }

}
