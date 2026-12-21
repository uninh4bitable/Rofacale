import QtQuick
import QtTest
import "../../greeter/lilith-mugen/components"

// The login's raster pieces: boxes that draw themselves, typed text, block digits, the clock.
TestCase {
    id: test
    name: "GreeterBlocks"
    when: windowShown
    // TestCase is hidden by default; the pieces here only animate while visible.
    visible: true
    width: 600
    height: 400

    GreeterPalette { id: tones }
    GreeterMotion { id: pace }

    Component {
        id: typedComponent
        TypedText {
            motion: pace
            color: "white"
            font.pixelSize: 16
        }
    }
    Component {
        id: digitsComponent
        RasterDigits {
            motion: pace
            cell: 10
        }
    }
    Component {
        id: clockComponent
        ClockBox {
            theme: tones
            motion: pace
            width: 300
            height: 200
        }
    }
    Component {
        id: boxComponent
        RasterBox {
            theme: tones
            motion: pace
            width: 200
            height: 100
        }
    }

    function config(map) {
        return { stringValue: key => (key in map ? String(map[key]) : "") }
    }

    function init() {
        tones.cfg = config({})
        pace.cfg = config({})
    }

    function test_typed_text_types_and_erases() {
        const t = createTemporaryObject(typedComponent, test)
        const seen = []
        t.shownChanged.connect(() => seen.push(t.shown))
        t.text = "AB"
        tryCompare(t, "shown", 2)
        seen.length = 0
        t.text = "C"
        tryVerify(() => t.shown === 1 && seen.indexOf(0) >= 0, 2000)
        // Erased back to nothing before the new text types.
        compare(seen[seen.length - 1], 1)
        verify(seen.lastIndexOf(1) > seen.indexOf(0))
        compare(t.visibleText, "C")
    }

    function test_typed_text_instant() {
        const t = createTemporaryObject(typedComponent, test, { animated: false })
        t.text = "ACCESS DENIED"
        compare(t.shown, 13)
        compare(t.visibleText, "ACCESS DENIED")
    }

    function test_typed_text_reduced_motion() {
        pace.cfg = config({ reduceMotion: "true" })
        const t = createTemporaryObject(typedComponent, test, { cursor: true })
        t.text = "VERIFYING"
        compare(t.shown, 9)
        compare(t.blinking, false)
    }

    // A centred line must not jump when its text changes: the old text keeps its width while it
    // erases, and the width moves to the new text only once nothing is shown.
    function test_typed_text_keeps_its_width_while_erasing() {
        const t = createTemporaryObject(typedComponent, test)
        t.text = "PASSWORD  [ENTER]"
        tryCompare(t, "shown", 17)
        const wide = t.implicitWidth
        t.text = "VERIFYING"
        compare(t.visibleText, "PASSWORD  [ENTER]")
        compare(t.implicitWidth, wide)
        tryCompare(t, "visibleText", "VERIFYING")
        verify(t.implicitWidth < wide)
        const narrow = t.implicitWidth
        t.text = "ACCESS GRANTED"
        compare(t.implicitWidth, narrow)
        tryCompare(t, "visibleText", "ACCESS GRANTED")
        verify(t.implicitWidth > narrow)
    }

    function test_cursor_blinks_only_at_rest() {
        const t = createTemporaryObject(typedComponent, test, { cursor: true })
        t.text = "PASSWORD"
        verify(!t.blinking)
        tryCompare(t, "shown", 8)
        verify(t.blinking)
    }

    function test_digits_cells() {
        const d = createTemporaryObject(digitsComponent, test, { text: "12:34" })
        compare(d.cells.length, 38)
        d.animated = false
        d.text = "88:88"
        compare(d.cells.length, 13 * 4 + 2)
    }

    function test_digits_light_after_old_cells_go() {
        const d = createTemporaryObject(digitsComponent, test, { text: "11", animated: true })
        tryCompare(d, "litCount", 10)
        d.text = "17"
        // The 1's cells that stay are lit; the 7's new cells come on a little later.
        verify(d.litCount < d.cells.length)
        tryCompare(d, "litCount", d.cells.length, 1000)
    }

    // The clock changes a digit every second: its squares stay, only their light changes.
    function test_digits_keep_their_squares() {
        const d = createTemporaryObject(digitsComponent, test, { text: "12:34", animated: false })
        const squares = findChild(d, "squares")
        const first = squares.itemAt(0)
        d.text = "12:35"
        compare(squares.itemAt(0), first)
        compare(d.litCount, d.cells.length)
    }

    function test_clock_formats() {
        const c = createTemporaryObject(clockComponent, test)
        compare(c.timeText(new Date(2026, 11, 20, 9, 5, 7)), "09:05")
        tones.cfg = config({ clock24: "false", clockSeconds: "true" })
        compare(c.timeText(new Date(2026, 11, 20, 21, 5, 7)), "9:05:07")
        compare(c.timeText(new Date(2026, 11, 20, 0, 1, 2)), "12:01:02")
        c.now = new Date(2026, 11, 20, 21, 5, 7)
        compare(c.suffix, " PM")
        compare(c.dateText, "2026-12-20 PM")
        tones.cfg = config({})
        compare(c.suffix, "")
        compare(c.dateText, "2026-12-20")
    }

    function test_box_reveal() {
        const b = createTemporaryObject(boxComponent, test, { reveal: 0.5 })
        compare(b.rules, [1, 1, 0.5, 0])
        compare(b.fill, 0)
        compare(b.drawn, false)
        b.reveal = 0.9
        compare(b.rules, [1, 1, 1, 1])
        compare(b.fill, 0.5)
        b.reveal = 1
        verify(b.drawn)
    }

    function test_box_draw_reduced() {
        pace.cfg = config({ reduceMotion: "true" })
        const b = createTemporaryObject(boxComponent, test, { reveal: 0 })
        b.draw(300)
        verify(b.drawn)
    }

    function test_box_finish_draw() {
        const b = createTemporaryObject(boxComponent, test)
        b.draw(400)
        verify(!b.drawn)
        b.finishDraw()
        verify(b.drawn)
        wait(1200)
        compare(b.reveal, 1)
    }

    function test_clock_lights_when_drawn() {
        const c = createTemporaryObject(clockComponent, test)
        const digits = findChild(c, "digits")
        c.draw(0)
        c.finishDraw()
        verify(digits.litCount < digits.cells.length)
        tryCompare(digits, "litCount", digits.cells.length, 2000)
    }

    function test_box_draws_in() {
        const b = createTemporaryObject(boxComponent, test, { reveal: 0 })
        b.draw(0)
        verify(!b.drawn)
        tryVerify(() => b.drawn, 2000)
    }
}
