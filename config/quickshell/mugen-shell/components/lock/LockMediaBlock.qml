import QtQuick
import "../common" as Common
import "../../lib" as Theme

Item {
    id: root

    property string fontFamily: Theme.Style.font
    required property color face
    property color tint: "white"
    property color faintTint: Qt.rgba(1, 1, 1, 0.5)
    property string iconsBase: ""
    property color accent: "#a68cd9"

    property bool isPlaying: false
    property string title: ""
    property string artist: ""
    property string artUrl: ""
    // A failed art cache publishes the raw remote URL, and this surface is shown while locked.
    readonly property string localArt:
        /^(file:\/\/|\/)/.test(root.artUrl) ? root.artUrl : ""
    property real position: 0
    property real duration: 0

    signal previousRequested
    signal playPauseRequested
    signal nextRequested

    readonly property real designPx: height / 221

    readonly property real progress: duration > 0
        ? Math.min(1, Math.max(0, position / duration)) : 0

    function clock(seconds) {
        if (!isFinite(seconds) || seconds < 0) return "00:00"
        const whole = Math.floor(seconds)
        return String(Math.floor(whole / 60)).padStart(2, "0")
            + ":" + String(whole % 60).padStart(2, "0")
    }

    Common.CrossfadeArt {
        anchors.fill: parent
        source: root.localArt
        clip: true
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(root.face, root.localArt ? 0.76 : 1)
    }

    // The accent stands in until art arrives; a flat panel reads as unfinished.
    Rectangle {
        anchors.fill: parent
        opacity: root.localArt === "" ? 1 : 0
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0
                color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.20)
            }
            GradientStop {
                position: 1
                color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.04)
            }
        }

        Behavior on opacity {
            NumberAnimation { duration: Theme.Motion.gentle; easing.type: Easing.InOutCubic }
        }
    }

    Rectangle {
        id: art
        width: 181 * root.designPx
        height: width
        color: Qt.rgba(1, 1, 1, 0.08)
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: 24 * root.designPx

        Image {
            anchors.fill: parent
            source: root.localArt
            sourceSize: Qt.size(width, height)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            clip: true
        }
    }

    Item {
        id: details

        anchors.left: art.right
        anchors.leftMargin: 36 * root.designPx
        anchors.right: controls.left
        anchors.rightMargin: 36 * root.designPx
        anchors.verticalCenter: parent.verticalCenter
        height: titleLabel.height + artistLabel.height + timeline.height
            + 9 * root.designPx + 20 * root.designPx

        Text {
            id: titleLabel
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            textFormat: Text.PlainText
            text: root.title || qsTr("NO TRACK")
            color: root.tint
            elide: Text.ElideRight
            font.family: root.fontFamily
            font.weight: Font.Medium
            font.pixelSize: 30 * root.designPx
        }

        Text {
            id: artistLabel
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: titleLabel.bottom
            anchors.topMargin: 9 * root.designPx
            textFormat: Text.PlainText
            text: root.artist
            color: root.faintTint
            elide: Text.ElideRight
            font.family: root.fontFamily
            font.pixelSize: 12 * root.designPx
            font.letterSpacing: 12 * root.designPx * 0.18
        }

        Item {
            id: timeline

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: artistLabel.bottom
            anchors.topMargin: 20 * root.designPx
            height: 12 * root.designPx

            Text {
                id: elapsedLabel
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 36 * root.designPx
                text: root.clock(root.position)
                color: root.tint
                opacity: 0.62
                font.family: root.fontFamily
                font.pixelSize: 10 * root.designPx
            }

            Text {
                id: totalLabel
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 36 * root.designPx
                horizontalAlignment: Text.AlignRight
                text: root.clock(root.duration)
                color: root.faintTint
                font.family: root.fontFamily
                font.pixelSize: 10 * root.designPx
            }

            Rectangle {
                id: track

                anchors.left: elapsedLabel.right
                anchors.leftMargin: 14 * root.designPx
                anchors.right: totalLabel.left
                anchors.rightMargin: 14 * root.designPx
                anchors.verticalCenter: parent.verticalCenter
                height: Math.max(2, 3 * root.designPx)
                color: Qt.rgba(1, 1, 1, 0.15)

                Rectangle {
                    id: played
                    width: parent.width * root.progress
                    height: parent.height
                    color: root.accent

                    Behavior on width {
                        NumberAnimation { duration: Theme.Motion.gentle; easing.type: Easing.OutCubic }
                    }
                }

                Rectangle {
                    x: played.width - width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(2, 3 * root.designPx)
                    height: 12 * root.designPx
                    color: root.tint
                }
            }
        }
    }

    Row {
        id: controls
        anchors.right: parent.right
        anchors.rightMargin: 24 * root.designPx
        anchors.verticalCenter: parent.verticalCenter
        spacing: 26 * root.designPx

        LockMediaButton {
            size: 30 * root.designPx
            tint: root.tint
            source: root.iconsBase + "/track-previous.svg"
            hitPadding: controls.spacing / 2
            anchors.verticalCenter: parent.verticalCenter
            onActivated: root.previousRequested()
        }

        LockMediaButton {
            size: 46 * root.designPx
            tint: root.accent
            source: root.iconsBase + (root.isPlaying ? "/pause.svg" : "/play.svg")
            hitPadding: controls.spacing / 2
            anchors.verticalCenter: parent.verticalCenter
            onActivated: root.playPauseRequested()
        }

        LockMediaButton {
            size: 30 * root.designPx
            tint: root.tint
            source: root.iconsBase + "/track-next.svg"
            hitPadding: controls.spacing / 2
            anchors.verticalCenter: parent.verticalCenter
            onActivated: root.nextRequested()
        }
    }
}
