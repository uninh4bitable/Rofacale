import QtQuick
import QtTest
import "../../greeter/lilith-mugen/components"

// The login theme's palette and motion, read from SDDM's theme config.
// Run: QML_XHR_ALLOW_FILE_READ=1 QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
//      /usr/lib/qt6/bin/qmltestrunner -input tests/greeter
TestCase {
    id: test
    name: "GreeterPalette"

    readonly property var colourKeys: ["ground", "face", "raised", "deep", "muted", "secondary",
        "text", "accent", "highlight", "urgent", "border", "borderFocus", "onAccent", "ink"]
    property string confText: ""

    GreeterPalette { id: palette }
    GreeterMotion { id: motion }

    // SDDM's config object answers stringValue(key), with "" for a missing key.
    function config(map) {
        return { stringValue: key => (key in map ? String(map[key]) : "") }
    }

    function init() {
        palette.cfg = config({})
        motion.cfg = config({})
    }

    function test_defaults_when_config_empty() {
        for (const key of colourKeys)
            verify(Qt.colorEqual(palette[key === "onAccent" ? "textOnAccent" : key],
                                 palette.defaults[key]), key)
        verify(Qt.colorEqual(palette.ground, "#0b0303"))
        compare(palette.cols, 384)
        compare(palette.rows, 108)
        compare(palette.cellWidth, 5)
        compare(palette.cellHeight, 10)
        compare(palette.rampCount, 12)
        compare(palette.paper, false)
        compare(palette.clock24, true)
        compare(palette.clockSeconds, false)
        compare(palette.themeId, "crimson")
    }

    function test_null_config() {
        palette.cfg = null
        verify(Qt.colorEqual(palette.accent, "#fb373e"))
        compare(palette.outputWidth, 1920)
    }

    function test_values_from_config() {
        palette.cfg = config({ ground: "#060001", paper: "true", light: "true", cellGround: "0",
            cols: "341", clock24: "false", theme: "paper-coffee" })
        verify(Qt.colorEqual(palette.ground, "#060001"))
        compare(palette.paper, true)
        compare(palette.light, true)
        compare(palette.cellGround, 0)
        compare(palette.cols, 341)
        compare(palette.clock24, false)
        compare(palette.themeId, "paper-coffee")
    }

    function test_invalid_values_fall_back() {
        palette.cfg = config({ accent: "red; x", cols: "99999", rows: "-4", gamma: "abc",
            cellGround: "7", deep: "#11223344", theme: "../x" })
        verify(Qt.colorEqual(palette.accent, "#fb373e"))
        compare(palette.cols, 2048)
        compare(palette.rows, 1)
        fuzzyCompare(palette.gamma, 0.35, 1e-9)
        compare(palette.cellGround, 1)
        // #rrggbbaa keeps its colour: QML alone would read it as #aarrggbb.
        verify(Qt.colorEqual(palette.deep, "#112233"))
        compare(palette.themeId, "crimson")
    }

    function test_theme_conf_matches_defaults() {
        const xhr = new XMLHttpRequest()
        xhr.onreadystatechange = () => {
            if (xhr.readyState === XMLHttpRequest.DONE)
                test.confText = xhr.responseText
        }
        xhr.open("GET", Qt.resolvedUrl("../../greeter/lilith-mugen/theme.conf"))
        xhr.send()
        tryVerify(() => test.confText.length > 0, 2000, "theme.conf is readable")
        const conf = {}
        let section = ""
        for (let line of test.confText.split("\n")) {
            line = line.trim()
            if (!line || line[0] === ";" || line[0] === "#")
                continue
            if (line[0] === "[") {
                section = line
                continue
            }
            const eq = line.indexOf("=")
            if (section === "[General]")
                conf[line.slice(0, eq).trim()] = line.slice(eq + 1).trim()
        }
        compare(Object.keys(conf).sort().join(" "), Object.keys(palette.defaults).sort().join(" "))
        for (const key in conf)
            compare(conf[key], palette.defaults[key], key)
    }

    function test_motion() {
        compare(motion.standard, 300)
        compare(motion.dur(1000), 1000)
        verify(!motion.reduced)
        motion.cfg = config({ motionScale: "2" })
        compare(motion.fast, 400)
        motion.cfg = config({ motionScale: "9" })
        compare(motion.speed, 3)
        motion.cfg = config({ motionScale: "0" })
        verify(motion.reduced)
        compare(motion.slow, 0)
        motion.cfg = config({ reduceMotion: "true" })
        verify(motion.reduced)
        compare(motion.dur(600), 0)
    }
}
