pragma ComponentBehavior: Bound

import QtQuick
import "../../lib" as Theme
import "../ui" as UI
import "../common" as Common

Item {
    id: root

    required property Theme.Colors themeRef
    readonly property string faceFontFamily: Theme.Style.font

    property string screenName: ""
    property bool uiVisible: false
    property bool entryStarted: false
    property bool entryMorph: false
    property string entryScreen: ""
    property int morphDuration: 900

    property real sourceX: 0
    property real sourceY: 0
    property real sourceWidth: 0
    property real sourceHeight: 0
    property real sourceOpacity: 0.85
    property color sourceColor: "transparent"
    property bool sourceBorder: true

    property real exitX: 0
    property real exitY: 0
    property real exitWidth: 0
    property real exitHeight: 0

    property real faceOpacity: 0.65
    property real dimStrength: 0.30

    property string timeText: ""
    property date today: new Date()

    property int calendarWeekStart: 0
    property var calendarEvents: []
    property bool showEvents: true

    property string iconsBase: ""
    property string texturesBase: ""
    property var cavaManager

    property bool mediaIsPlaying: false
    property string mediaTitle: ""
    property string mediaArtist: ""
    property string mediaArtUrl: ""
    property real mediaPosition: 0
    property real mediaDuration: 0

    signal previousRequested
    signal playPauseRequested
    signal nextRequested
    signal powerActionRequested(int action)

    property int passwordLength: 0
    property bool awaitingPassword: false
    property string faultText: ""
    property string noticeText: ""
    property bool authenticating: false
    property bool unlocking: false
    property int unlockGrace: 0
    property bool reduceMotion: false

    readonly property bool morphing:
        entryMorph && screenName !== "" && screenName === entryScreen

    // Match the normal bar margin across screen widths.
    readonly property real faceMargin: Theme.Metrics.scaleTo(6, width)
    readonly property real faceX: faceMargin
    readonly property real faceY: faceMargin
    readonly property real faceW: width - faceMargin * 2
    readonly property real faceH: height - faceMargin * 2

    property bool exiting: false

    readonly property real startX: exiting ? exitX : (morphing ? sourceX : faceX)
    readonly property real startY: exiting ? exitY : (morphing ? sourceY : faceY)
    readonly property real startW: exiting ? exitWidth : (morphing ? sourceWidth : faceW)
    readonly property real startH: exiting ? exitHeight : (morphing ? sourceHeight : faceH)
    readonly property real startOpacity: morphing ? sourceOpacity : faceOpacity

    property real morphProgress: 0
    property real dimProgress: 0.5
    property real contentFade: 0
    property real groupFade: 0
    property real faceEnterScale: 1
    property real exitFade: 1

    readonly property real liveX: startX + (faceX - startX) * morphProgress
    readonly property real liveW: startW + (faceW - startW) * morphProgress
    readonly property real liveY: startY + (faceY - startY) * morphProgress
    readonly property real liveH: startH + (faceH - startH) * morphProgress
    readonly property real cx: liveX + (liveW - faceW) / 2
    readonly property real cy: liveY + (liveH - faceH) / 2

    // Pinned while leaving: the face collapses faster than the content fades.
    readonly property real contentX: exiting ? faceX : cx
    readonly property real contentY: exiting ? faceY : cy

    // Staggered starts, shared finish, so the sweep costs no extra time.
    readonly property real revealStagger: 0.26

    function columnReveal(col) {
        const start = col * revealStagger
        const span = 1 - revealStagger * (colUnits.length - 1)
        return Math.max(0, Math.min(1, (contentFade - start) / span))
    }

    // One square unit per row; the power column is exactly that square.
    readonly property var colUnits: [2, 2, 2, 1]
    readonly property int rowCount: 4

    readonly property int unitCount: {
        let units = 0
        for (const u of colUnits) units += u
        return units
    }

    // Sized by height; a portrait or square face shrinks the whole grid to fit its width.
    readonly property real naturalCellH:
        faceH * (1 - 0.172 * 2 - 0.012 * (rowCount - 1)) / rowCount
    readonly property real fitScale: Math.min(1, faceW * 0.92
        / (naturalCellH * unitCount + faceH * 0.012 * (colUnits.length - 1)))

    readonly property real cellH: naturalCellH * fitScale
    readonly property real gutterY: faceH * 0.012 * fitScale
    // A narrow face collapses the width-derived gap, so a fitted grid spaces columns like rows.
    readonly property real gutterX: fitScale < 1 ? gutterY : faceW * 0.007

    readonly property real gridW: cellH * unitCount + gutterX * (colUnits.length - 1)
    readonly property real gridPadX: (faceW - gridW) / 2
    readonly property real gridPadY: (faceH - cellH * rowCount - gutterY * (rowCount - 1)) / 2

    readonly property int levelsBarCount: 12
    readonly property real levelsBarWidth: Math.max(2, Math.min(
        cellH * 0.055,
        colSpan(1, 1) * 0.8 / (levelsBarCount + (levelsBarCount - 1) * 0.75)))

    function colLeft(c) {
        let x = gridPadX
        for (let i = 0; i < c; i++) x += colUnits[i] * cellH + gutterX
        return x
    }

    function colSpan(c, span) {
        let units = 0
        for (let i = c; i < c + span; i++) units += colUnits[i]
        return units * cellH + gutterX * (span - 1)
    }

    function rowTop(r) {
        return gridPadY + r * (cellH + gutterY)
    }

    function rowSpan(span) {
        return cellH * span + gutterY * (span - 1)
    }


    readonly property color clockColor: themeRef.textPrimary
    readonly property color subtleColor: themeRef.textSecondary
    readonly property color accentColor: themeRef.accent

    function bump() {
        if (reduceMotion || !uiVisible) return
        glowOrb.bump()
        hourSand.bump()
    }

    function reject() {
        terminal.reject()
    }

    function skipEntry() {
        morphProgress = 1
        dimProgress = 1
        contentFade = 1
        groupFade = 1
        faceEnterScale = 1
    }

    onEntryStartedChanged: {
        if (!entryStarted) return
        if (morphing) morphEntry.start()
        else scaleEntry.start()
    }

    function startExit() {
        if (morphing) {
            // Flag before the animation: the morph is settled, so nothing jumps.
            exiting = true
            morphExit.start()
        } else {
            scaleExit.start()
        }
    }

    // Held so the unlock reads on the terminal before the geometry moves.
    onUnlockingChanged: {
        if (!unlocking) return
        morphEntry.stop()
        scaleEntry.stop()
        // startExit swaps the geometry assuming the entry finished, so settle it first.
        skipEntry()
        if (unlockGrace > 0) exitDelay.restart()
        else startExit()
    }

    Timer {
        id: exitDelay
        interval: root.unlockGrace
        onTriggered: root.startExit()
    }

    Rectangle {
        anchors.fill: parent
        color: root.themeRef.rasterGround
        opacity: (root.uiVisible ? root.dimStrength : 1) * root.dimProgress
    }

    Item {
        id: faceGroup
        anchors.fill: parent
        visible: root.uiVisible
        transformOrigin: Item.Center
        scale: root.faceEnterScale
        opacity: root.morphing ? 1 : root.groupFade

        UI.MugenSurface {
            x: root.liveX
            y: root.liveY
            width: root.liveW
            height: root.liveH

            baseColor: root.morphProgress < 1 && root.sourceColor.a > 0 ? root.sourceColor : root.themeRef.rasterGround
            showBorder: root.sourceBorder
            // The face carries none of the bar's modules, so unlocking cross-fades.
            opacity: (root.startOpacity
                + (root.faceOpacity - root.startOpacity) * root.morphProgress) * root.exitFade

            theme: root.themeRef
        }

        // Elements leave the face at different times; one fade cannot cover both.
        Item {
            id: faceClip
            x: root.liveX
            y: root.liveY
            width: root.liveW
            height: root.liveH
            clip: true
            opacity: root.contentFade

            // Cancels the clip's offset so children stay in surface coordinates.
            Item {
                x: -faceClip.x
                y: -faceClip.y
                width: root.width
                height: root.height

                LockBox {
                    theme: root.themeRef
                    x: root.contentX + root.colLeft(0)
                    y: root.contentY + root.rowTop(0)
                    width: root.colSpan(0, 1)
                    height: root.rowSpan(2)
                    opacity: root.columnReveal(0)

                    // Raster: tty-clock block digits over an ISO date, as in the reference.
                    Column {
                        id: rasterClock
                        anchors.centerIn: parent
                        spacing: Math.round(digits.cell * 0.8)

                        readonly property string digitsText: root.timeText.replace(/[^0-9:]/g, "")
                        readonly property int cellsWide: {
                            let n = 0
                            for (const ch of digitsText) n += (ch === ":" ? 1 : 3) + 1
                            return Math.max(1, n - 1)
                        }

                        Common.RasterDigits {
                            id: digits
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: rasterClock.digitsText
                            cell: Math.max(3, Math.floor(Math.min(
                                parent.parent.width * 0.84 / (rasterClock.cellsWide * aspect),
                                parent.parent.height * 0.5 / 5)))
                            color: root.accentColor
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatDate(root.today, "yyyy-MM-dd") + (root.timeText.match(/ [AP]M/i)?.[0] ?? "")
                            color: root.clockColor
                            font.family: Theme.Style.font
                            font.pixelSize: Theme.Style.rasterCell * 0.75
                        }
                    }
                }

                LockBox {
                    theme: root.themeRef
                    x: root.contentX + root.colLeft(0)
                    y: root.contentY + root.rowTop(2)
                    width: root.colSpan(0, 1)
                    height: root.rowSpan(2)
                    opacity: root.columnReveal(0)

                    LockCalendarMonth {
                        anchors.fill: parent
                        fontFamily: root.faceFontFamily
                        tint: root.clockColor
                        faintTint: root.subtleColor
                        accent: root.accentColor
                        today: root.today
                        weekStart: root.calendarWeekStart
                        events: root.calendarEvents
                        showEvents: root.showEvents
                    }
                }

                LockTerminal {
                    id: terminal
                    theme: root.themeRef
                    x: root.contentX + root.colLeft(1)
                    y: root.contentY + root.rowTop(0)
                    width: root.colSpan(1, 1)
                    height: root.rowSpan(2)
                    opacity: root.columnReveal(1)
                    armed: root.awaitingPassword
                    fault: root.faultText
                    notice: root.noticeText
                    passwordLength: root.passwordLength
                    authenticating: root.authenticating
                    unlocking: root.unlocking
                }

                LockBox {
                    theme: root.themeRef
                    x: root.contentX + root.colLeft(2)
                    y: root.contentY + root.rowTop(0)
                    width: root.colSpan(2, 1)
                    height: root.rowSpan(1)
                    opacity: root.columnReveal(2)

                    LockMoonPhase {
                        anchors.fill: parent
                        fontFamily: root.faceFontFamily
                        textureSource: root.texturesBase === ""
                            ? "" : root.texturesBase + "/moon-nearside.png"
                        tint: root.clockColor
                        faintTint: root.subtleColor
                        accent: root.accentColor
                        today: root.today
                        running: root.uiVisible && !root.reduceMotion
                    }
                }

                LockBox {
                    theme: root.themeRef
                    x: root.contentX + root.colLeft(2)
                    y: root.contentY + root.rowTop(1)
                    width: root.colSpan(2, 1)
                    height: root.rowSpan(1)
                    opacity: root.columnReveal(2)

                    LockGlowOrb {
                        id: glowOrb
                        anchors.fill: parent
                        fontFamily: root.faceFontFamily
                        tint: root.clockColor
                        faintTint: root.subtleColor
                        accent: root.accentColor
                        glow: root.themeRef.glowPrimary
                        subTone: root.themeRef.glowSecondary
                        today: root.today
                        running: root.uiVisible && !root.reduceMotion
                    }
                }

                LockMediaBlock {
                    face: root.themeRef.rasterFace
                    x: root.contentX + root.colLeft(1)
                    y: root.contentY + root.rowTop(2)
                    width: root.colSpan(1, 2)
                    height: root.rowSpan(1)
                    opacity: root.columnReveal(1)

                    fontFamily: root.faceFontFamily
                    tint: root.clockColor
                    faintTint: root.subtleColor
                    iconsBase: root.iconsBase
                    accent: root.accentColor
                    isPlaying: root.mediaIsPlaying
                    title: root.mediaTitle
                    artist: root.mediaArtist
                    artUrl: root.mediaArtUrl
                    position: root.mediaPosition
                    duration: root.mediaDuration

                    onPreviousRequested: root.previousRequested()
                    onPlayPauseRequested: root.playPauseRequested()
                    onNextRequested: root.nextRequested()
                }

                LockBox {
                    theme: root.themeRef
                    x: root.contentX + root.colLeft(1)
                    y: root.contentY + root.rowTop(3)
                    width: root.colSpan(1, 1)
                    height: root.rowSpan(1)
                    opacity: root.columnReveal(1)

                    Common.BarVisualizer {
                        anchors.centerIn: parent
                        cavaManager: root.cavaManager
                        barCount: root.levelsBarCount
                        barIndices: [12, 10, 8, 6, 4, 2, 1, 3, 5, 7, 9, 11]
                        maxHeightMultipliers: [0.5, 0.7, 0.85, 1.0, 0.9, 0.75,
                                               0.75, 0.9, 1.0, 0.85, 0.7, 0.5]
                        barWidth: root.levelsBarWidth
                        barSpacing: root.levelsBarWidth * 0.75
                        minBarHeight: Math.round(root.cellH * 0.08)
                        maxBarHeight: Math.round(root.cellH * 0.5)
                        barColor: root.accentColor
                        baseColor: root.accentColor

                        Behavior on barColor {
                            ColorAnimation {
                                duration: Theme.Motion.slow
                                easing.type: Easing.InOutCubic
                            }
                        }
                    }
                }

                LockBox {
                    theme: root.themeRef
                    x: root.contentX + root.colLeft(2)
                    y: root.contentY + root.rowTop(3)
                    width: root.colSpan(2, 1)
                    height: root.rowSpan(1)
                    opacity: root.columnReveal(2)

                    LockHourSand {
                        id: hourSand
                        anchors.fill: parent
                        fontFamily: root.faceFontFamily
                        tint: root.clockColor
                        faintTint: root.subtleColor
                        accent: root.accentColor
                        glowSecondary: root.themeRef.glowSecondary
                        glowTertiary: root.themeRef.glowTertiary
                        running: root.uiVisible && !root.reduceMotion
                    }
                }

                Repeater {
                    model: [
                        { row: 0, icon: "/power-shutdown.svg", label: "SHUT DOWN", act: 0 },
                        { row: 1, icon: "/moon.svg", label: "SLEEP", act: 1 },
                        { row: 2, icon: "/reboot.svg", label: "RESTART", act: 2 },
                        { row: 3, icon: "/logout.svg", label: "LOG OUT", act: 3 }
                    ]

                    LockBox {
                        theme: root.themeRef
                        id: powerBox
                        required property var modelData

                        x: root.contentX + root.colLeft(3)
                        y: root.contentY + root.rowTop(modelData.row)
                        width: root.colSpan(3, 1)
                        height: root.rowSpan(1)
                        opacity: root.columnReveal(3)

                        LockPowerButton {
                            anchors.fill: parent
                            fontFamily: root.faceFontFamily
                            tint: root.clockColor
                            fillColor: root.accentColor
                            unit: Math.round(root.cellH * 0.18)
                            source: root.iconsBase + powerBox.modelData.icon
                            label: powerBox.modelData.label
                            onActivated: root.powerActionRequested(powerBox.modelData.act)
                        }
                    }
                }

            }
        }
    }

    ParallelAnimation {
        id: morphEntry

        NumberAnimation {
            target: root; property: "morphProgress"; to: 1
            duration: root.morphDuration; easing.type: Easing.OutExpo
        }
        NumberAnimation {
            target: root; property: "dimProgress"; to: 1
            duration: Math.round(root.morphDuration * 0.8)
            easing.type: Easing.OutCubic
        }
        SequentialAnimation {
            PauseAnimation { duration: Math.round(root.morphDuration * 0.42) }
            NumberAnimation {
                target: root; property: "contentFade"; to: 1
                duration: Math.round(root.morphDuration * 0.8)
                easing.type: Easing.OutCubic
            }
        }
    }

    ParallelAnimation {
        id: scaleEntry

        NumberAnimation {
            target: root; property: "groupFade"; to: 1
            duration: Math.round(root.morphDuration * 0.45)
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root; property: "faceEnterScale"; from: 0.94; to: 1
            duration: Math.round(root.morphDuration * 0.45)
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root; property: "dimProgress"; to: 1
            duration: Math.round(root.morphDuration * 0.45)
            easing.type: Easing.OutCubic
        }
        SequentialAnimation {
            PauseAnimation { duration: Math.round(root.morphDuration * 0.1) }
            NumberAnimation {
                target: root; property: "contentFade"; to: 1
                duration: Math.round(root.morphDuration * 0.8)
                easing.type: Easing.OutCubic
            }
        }
        // The geometry bindings read it even when this path does not morph.
        NumberAnimation { target: root; property: "morphProgress"; to: 1; duration: 0 }
    }

    ParallelAnimation {
        id: morphExit

        NumberAnimation {
            target: root; property: "dimProgress"; to: 0
            duration: Math.round(root.morphDuration * 0.8)
            easing.type: Easing.InCubic
        }

        NumberAnimation {
            target: root; property: "morphProgress"; to: 0
            duration: root.morphDuration; easing.type: Easing.OutExpo
        }
        NumberAnimation {
            target: root; property: "contentFade"; to: 0
            duration: Math.round(root.morphDuration * 0.3)
            easing.type: Easing.OutCubic
        }
        SequentialAnimation {
            // OutExpo has all but landed here, so the face is already on the bar.
            PauseAnimation { duration: Math.round(root.morphDuration * 0.75) }
            NumberAnimation {
                target: root; property: "exitFade"; to: 0
                duration: Math.round(root.morphDuration * 0.25)
                easing.type: Easing.OutCubic
            }
        }
    }

    ParallelAnimation {
        id: scaleExit

        NumberAnimation {
            target: root; property: "dimProgress"; to: 0
            duration: Math.round(root.morphDuration * 0.8)
            easing.type: Easing.InCubic
        }

        NumberAnimation {
            target: root; property: "groupFade"; to: 0
            duration: Math.round(root.morphDuration * 0.45)
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root; property: "faceEnterScale"; to: 0.94
            duration: Math.round(root.morphDuration * 0.45)
            easing.type: Easing.OutCubic
        }
        SequentialAnimation {
            PauseAnimation { duration: Math.round(root.morphDuration * 0.15) }
            NumberAnimation {
                target: root; property: "contentFade"; to: 0
                duration: Math.round(root.morphDuration * 0.3)
                easing.type: Easing.OutCubic
            }
        }
    }
}
