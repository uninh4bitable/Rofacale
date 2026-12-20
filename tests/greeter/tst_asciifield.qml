import QtQuick
import QtTest
import "../../greeter/lilith-mugen/components"

// The ASCII field's geometry and its fallbacks. qmltestrunner runs on the software backend, which
// has no shaders: the field must still pick the picture, or the plain ground, and stay idle.
TestCase {
    id: test
    name: "AsciiField"
    when: windowShown
    // TestCase is hidden by default; the pieces here only animate while visible.
    visible: true
    width: 400
    height: 300

    GreeterPalette { id: palette }
    GreeterMotion { id: motion }

    Component {
        id: fieldComponent
        AsciiField {
            width: 400
            height: 300
        }
    }

    SignalSpy { id: printedSpy; signalName: "printed" }

    function config(map) {
        return { stringValue: key => (key in map ? String(map[key]) : "") }
    }

    function fixture(name) {
        return Qt.resolvedUrl("fixtures/" + name + "/")
    }

    function make(dataDir) {
        const field = createTemporaryObject(fieldComponent, test,
            { theme: palette, motion: motion, dataDir: dataDir })
        verify(field)
        printedSpy.clear()
        printedSpy.target = field
        return field
    }

    function init() {
        palette.cfg = config({})
        motion.cfg = config({})
    }

    function test_cover_geometry() {
        const field = make(fixture("absent"))
        let g = field.coverGeometry(1920, 1080)
        compare([g.cellW, g.cellH, g.originX, g.originY], [5, 10, 0, 0])
        g = field.coverGeometry(2560, 1440)
        fuzzyCompare(g.cellW, 6.667, 0.001)
        fuzzyCompare(g.cellH, 13.333, 0.001)
        compare([g.originX, g.originY], [0, 0])
        g = field.coverGeometry(1280, 1024)
        fuzzyCompare(g.cellH, 9.481, 0.001)
        verify(g.originX < 0)
        fuzzyCompare(g.originX, (1280 - 1920 * 1024 / 1080) / 2, 0.001)
        compare(g.originY, 0)
    }

    function test_missing_data_dir() {
        const field = make(fixture("absent"))
        compare(field.mode, "plain")
        field.startPrint()
        field.finishPrint()
        compare(field.busy, false)
        compare(printedSpy.count, 1)
    }

    function test_image_fallback() {
        const field = make(fixture("image-only"))
        tryCompare(field, "mode", "image")
        field.startPrint()
        compare(printedSpy.count, 1)
        compare(field.busy, false)
    }

    function test_reduced_skips_print() {
        motion.cfg = config({ reduceMotion: "true" })
        const field = make(fixture("image-only"))
        field.startPrint()
        compare(printedSpy.count, 1)
        compare(field.printing, false)
        compare(field.busy, false)
    }

    function test_grid_files_checked() {
        palette.cfg = config({ cols: "8", rows: "4", cellWidth: "2", cellHeight: "3" })
        let field = make(fixture("tiny"))
        verify(field.gridReady)
        // No shader on this backend, no picture in the fixture: the plain ground.
        compare(field.mode, "plain")
        palette.cfg = config({ cols: "9", rows: "4", cellWidth: "2", cellHeight: "3" })
        field = make(fixture("tiny"))
        verify(!field.gridReady)
    }

    function test_idle_without_shader() {
        // Ripples and tears only run on the live field: without it nothing keeps frames coming.
        const field = make(fixture("image-only"))
        tryCompare(field, "mode", "image")
        field.ripple(10, 10)
        field.tear(Qt.rect(0, 0, 100, 40))
        compare(field.busy, false)
    }
}
