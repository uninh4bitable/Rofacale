# Login SDDM `lilith-mugen` Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace `material-you` with an SDDM theme in the rice's raster language whose ASCII wallpaper is drawn live by a shader, coloured by the shell's active theme, and install it with one pkexec, backup and rollback.

**Architecture:** The shell's theme export (`apply-app-theme.py`) writes palette, settings and ASCII data (levels, glyph atlas, fallback PNG) into `/var/lib/lilith-mugen-greeter/`, a directory owned by the user and readable by `sddm`. The theme (`greeter/lilith-mugen/`, Qt 6 QML) reads that directory through a `theme.conf.user` symlink and fixed file URLs, draws the field with `ascii.frag`, and animates with uniforms and QML animations. `scripts/greeter/greeter.sh` installs, cleans up material-you, and rolls back.

**Tech Stack:** SDDM 0.21 (`sddm-greeter-qt6`), Qt 6.12 QtQuick + ShaderEffect (`qsb`), Python 3 + ImageMagick (existing exporter), bash, qmltestrunner, Python unittest, the headless Lilith sandbox.

**Spec:** `docs/superpowers/specs/2026-12-20-sddm-greeter-design.md`

## Global Constraints

- Theme id `lilith-mugen`. Installed paths: `/usr/share/sddm/themes/lilith-mugen/`, `/var/lib/lilith-mugen-greeter/`, `/etc/sddm.conf.d/10-lilith-mugen.conf`, `/usr/share/icons/Skyrim-by-ru5tyshark-cursors/`.
- Header text `LILITH  /  MUGEN`. Status copy, uppercase English: `PASSWORD  [ENTER]`, `VERIFYING…`, `ACCESS DENIED`, `ACCESS GRANTED`, `CAPS LOCK`.
- Fonts: bundled `fonts/GallantRasterTerm.ttf`, loaded with `FontLoader`, fallback `monospace`. Square corners, 1 px rules (`Style.rule`), no glow/blur/bloom/scanlines/CRT.
- Every duration × `motionScale`. `reduceMotion` or `motionScale == 0`: end states at once and no loops. No uniform updates or frames at rest except the cursor blink (530 ms) and the clock.
- Defaults (`theme.conf` and `GreeterPalette`): Crimson Red from `scripts/greeter/palettes.py crimson`; `clock24=true`, `clockSeconds=false`, `reduceMotion=false`, `motionScale=1.0`; ASCII geometry 1920×1080, cell 5×10, grid 384×108, `ramp=12`, `gamma=0.35`, `cellGround=0.2`.
- Nothing in `theme.conf.user` is a path. The theme reads only `levels.png`, `glyphs.png` and `raster.png` from its data dir.
- Never run `systemctl restart sddm`, log out, or restart Lilith. Previews run in `scripts/lilith/sandbox.sh` only.
- Never stage or commit files that carry another session's uncommitted changes (`git status` before each commit). The pre-commit hook rejects files that are only partly staged. Do not edit `Makefile`, `packages/packages.tsv`, `docs/DECISIONS.md`, `docs/INSTALLATION.md` or `PROGRESS.md` beyond appending lines that the user's Stage 04 commit will carry (Task 9 says which).
- Tracked files contain no personal path, user name, hostname or UID (`scripts/validate.sh` privacy scan).

## Review Focus

1. The greeter starts before any export (fresh install, export crashed): it must show the default palette and a plain or static field, and logging in must still work. Pinned by `test_missing_data_dir` (Task 3) and `test_defaults_when_config_empty` (Task 2).
2. Typing during the intro: the first keystroke must land in the password and end the intro. Pinned by `test_typing_during_intro` (Task 6).
3. Paper Dark Royalty (accent and ink `#000000` on maroon): digits, padlock and the ASCII must stay legible, with no black-on-black. Pinned by `test_conf_dark_royalty` (Task 1) and the sandbox capture (Task 8).
4. Enter pressed again while verifying, or a second `loginFailed` during the glitch: no stuck state, and the password is cleared once. Pinned by `test_resubmit_while_verifying` and `test_double_failure` (Task 5).
5. A screen of another size than the export's output: the field covers it without gaps and the grid fits. Pinned by `test_cover_geometry` (Task 3).

---

### Task 1: Greeter data from the theme export

**Files:**
- Modify: `config/quickshell/mugen-shell/scripts/apply-app-theme.py` (ASCII helpers at L988–1108, `main()` at L1159)
- Modify: `config/quickshell/mugen-shell/components/managers/AppThemeExport.qml` (payload), `config/quickshell/mugen-shell/windows/Bar.qml:272` (pass settings)
- Create: `scripts/greeter/palettes.py`, `tests/greeter/test_export.py`

**Interfaces:**
- Produces (Python, `apply-app-theme.py`):
  - `GREETER_DIR = os.environ.get("MUGEN_GREETER_DIR") or "/var/lib/lilith-mugen-greeter"`
  - `ascii_geometry(size: tuple[int, int]) -> tuple[int, int, int, int]` → `(cw, ch, cols, rows)`, the formulas now inline in `raster_wallpaper`.
  - `glyph_strip(cw: int, ch: int) -> bytes | None`: raw Gallant ink, `len(ASCII_RAMP)*cw` × `ch`, row-major 8-bit. `ascii_tiles` is rebuilt on it.
  - `cell_levels(src: str, size: tuple[int, int]) -> bytes | None`: the `lum` raster (cols×rows).
  - `raster_wallpaper(src, r, size, out=None)`: unchanged output; `out` overrides the path (the key file is `out + ".key"`).
  - `greeter_source(r: dict) -> str | None`: the still, or `CACHE/mugen-shell/wallp/video-first.png` for a video.
  - `greeter_conf(r: dict, prefs: dict, size: tuple[int, int]) -> str`: INI text, `[General]` keys `version=1, ground, face, raised, deep, muted, secondary, text, accent, highlight, urgent, border, borderFocus, onAccent, ink, paper, light, cols, rows, cellWidth, cellHeight, outputWidth, outputHeight, ramp, gamma, cellGround, clock24, clockSeconds, reduceMotion, motionScale`. Colours are `#rrggbb`. `onAccent` defaults to `background`, `ink` to `accent`. Booleans are `true`/`false`.
  - `write_greeter(r: dict, prefs: dict | None = None) -> str | None`: `None` when `GREETER_DIR` is missing or not writable. It writes atomically `theme.conf.user`, `levels.png` (cols×rows gray), `glyphs.png` (12·cw × ch gray) and `raster.png`. `levels.png`/`glyphs.png` are keyed by `levels.key` (`src`, mtime, size, ASCII constants). `raster.png` is copied from `wallp/raster.png` when that file's key equals the greeter's, and otherwise rendered with `raster_wallpaper(..., out=)`.
  - CLI `apply-app-theme.py --greeter`: `write_greeter` from the cached `app-theme.json`, exit 0 or 1. `--greeter-from FILE` (previews and tests): the same, with the raster set (and an optional `greeter` object) read from the JSON FILE instead of the cache.
  - The payload gains `greeter: {clock24, clockSeconds, reduceMotion, motionScale}`. `prefs` comes from `t.get("greeter")`, else from `settings.json` (`clock.show24Hour`, `clock.showSeconds`, `animations.reduceMotion`, `animations.durationMultiplier`), else the defaults.
- Produces (`scripts/greeter/palettes.py`): `raster_set(theme_id: str) -> dict`, the export's raster set for `crimson`, `rofacale`, `green`, `paper-coffee`, `paper-dark-royalty` and the other catalog ids, mirroring `Colors.qml` (`rasterTone` = HSL(hue, min(1, s·chroma), l)). CLI: `palettes.py <id>` prints JSON.

- [ ] **Step 1: Write the failing tests** in `tests/greeter/test_export.py` (unittest). Load the hyphenated module with `importlib.util.spec_from_file_location` after setting `XDG_CACHE_HOME`, `XDG_CONFIG_HOME` and `MUGEN_GREETER_DIR` to temp dirs.

```python
def test_geometry_1080p(self):        assertEqual(m.ascii_geometry((1920, 1080)), (5, 10, 384, 108))
def test_palettes_crimson_matches_design(self):   # DESIGN_SYSTEM ▸ Palette
    s = palettes.raster_set("crimson")
    assertEqual([s[k][:7] for k in ("background","surface","deep","muted","foreground","accent")],
                ["#0b0303","#1e0909","#591215","#9b272b","#e03b41","#fb373e"])
def test_conf_rofacale(self):   c = parse(m.greeter_conf(palettes.raster_set("rofacale"), {}, (1920,1080)))
    # ground #060001, accent #8c001a, borderFocus #a8001f, onAccent #060001, paper false, light false,
    # cols 384, rows 108, clock24 true, motionScale 1.0
def test_conf_paper_coffee(self):   # ink #5b4b3c, paper true, light true, cellGround 0
def test_conf_dark_royalty(self):   # ink #000000, accent #000000, text #ead4d2, paper true, light false
def test_prefs_from_payload(self):  # {"clock24": False, "motionScale": 0} -> clock24 false, motionScale 0.0
def test_missing_dir_writes_nothing(self):  # MUGEN_GREETER_DIR=<absent> -> None, nothing created
def test_write_files(self):   # magick-made 640x360 gradient still, size (1920,1080) ->
    # levels.png 384x108, glyphs.png 60x10, raster.png 1920x1080, theme.conf.user parses
def test_formula_matches_raster(self):  # compose_reference(levels, glyphs, conf) vs raster.png:
    # >= 99.9 % of pixels within 2/255 per channel (dark: crimson; paper: paper-coffee)
def test_video_uses_first_frame(self):  # wallpaper "x.mp4" + wallp/video-first.png -> that path
def test_unchanged_inputs_keep_files(self):  # second write_greeter: levels.png mtime unchanged
```

`compose_reference` lives in the test. It is the shader formula from Task 3, in Python.

- [ ] **Step 2: Run, expect FAIL** — `python3 -I -m unittest discover -s tests/greeter -p 'test_*.py' -v` → errors such as `AttributeError: ascii_geometry`.

- [ ] **Step 3: Implement** the interfaces above. Refactor `raster_wallpaper` onto `ascii_geometry`/`cell_levels`/`glyph_strip` without changing its output bytes. Call `print(write_greeter(t["raster"], t.get("greeter")) or "greeter: not installed")` in `main()` after `write_wallpaper`. Add the `--greeter` branch. In `AppThemeExport.qml` add `property var greeterSettings: ({})` and `greeter: greeterSettings` to the payload. In `Bar.qml` pass `greeterSettings: ({ clock24: settingsManager.clockShow24Hour, clockSeconds: settingsManager.clockShowSeconds, reduceMotion: settingsManager.reduceMotion, motionScale: settingsManager.animationDurationMultiplier })`.

- [ ] **Step 4: Run, expect PASS** (same command), and check that the desktop rendering is unchanged: `md5sum` of `raster_wallpaper(<current wallpaper>, <cached raster set>, (1920,1080), out=<tmp>)` equals the cached `wallp/raster.png` when the keys match.

- [ ] **Step 5: Commit** — `git add` the five files, then `git commit -m "feat(greeter): export palette and ASCII data for the login screen"`.

### Task 2: Theme skeleton, palette and motion

**Files:**
- Create: `greeter/lilith-mugen/metadata.desktop` (`[SddmGreeterTheme]`, `Name=Lilith Mugen`, `MainScript=Main.qml`, `ConfigFile=theme.conf`, `QtVersion=6`, `Type=sddm-theme`, `License=MIT`)
- Create: `greeter/lilith-mugen/theme.conf` (every key of Task 1 with the Global defaults)
- Create: `greeter/lilith-mugen/Main.qml`, `greeter/lilith-mugen/Greeter.qml` (ground only for now)
- Create: `greeter/lilith-mugen/components/GreeterPalette.qml`, `greeter/lilith-mugen/components/GreeterMotion.qml`
- Test: `tests/greeter/tst_palette.qml`

**Interfaces:**
- `GreeterPalette` (QtObject): `property var cfg`. Readonly `color` properties: `ground face raised deep muted secondary text accent highlight urgent border borderFocus onAccent ink`. Readonly `bool paper light clock24 clockSeconds`. Readonly `int cols rows cellWidth cellHeight outputWidth outputHeight rampCount`. Readonly `real gamma cellGround`. `readonly property var defaults` (key → string). `function colour(key: string): color` validates `^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$` and falls back to `defaults`. Ints and reals are clamped: cols 1–2048, rows 1–1024, cell 1–64, ramp 2–32, gamma 0.05–4, cellGround 0–1.
- `GreeterMotion` (QtObject): `property var cfg`. Readonly `real speed` (motionScale clamped to 0–3) and `bool reduced` (reduceMotion or speed 0). `function dur(ms: int): int`. Readonly `int micro fast standard gentle slow` (150/200/300/400/600 × speed). `easeOut` = OutCubic, `easeMove` = InOutCubic, `easeArrive` = OutExpo.
- `Greeter` (Item): `property var proxy, users, sessions, kbd, cfg`, `property bool primary: true`, `property url dataDir`, `property string hostName`, `readonly property GreeterPalette palette`, `readonly property GreeterMotion motion`.
- `Main.qml`: `Greeter { anchors.fill: parent; proxy: sddm; users: userModel; sessions: sessionModel; kbd: keyboard; cfg: config; primary: primaryScreen; hostName: sddm.hostName; dataDir: "file:///var/lib/lilith-mugen-greeter/" }`.

- [ ] **Step 1: Write the failing tests** (`tst_palette.qml`, mock `cfg` with `stringValue/intValue/realValue/boolValue` over a JS map):
  - `test_defaults_when_config_empty`: every colour equals `defaults`, and `ground == "#0b0303"`.
  - `test_invalid_values_fall_back`: `accent: "red; x"` → default, `cols: "99999"` → 2048.
  - `test_theme_conf_matches_defaults`: parse `greeter/lilith-mugen/theme.conf` (read with `XMLHttpRequest`; run with `QML_XHR_ALLOW_FILE_READ=1`) and compare it key by key with `defaults`.
  - `test_motion`: `motionScale "2"` → `fast == 400`; `"0"` → `reduced`; `reduceMotion "true"` → `reduced`.
- [ ] **Step 2: Run, expect FAIL** — `QML_XHR_ALLOW_FILE_READ=1 QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software /usr/lib/qt6/bin/qmltestrunner -input tests/greeter` → "GreeterPalette is not a type".
- [ ] **Step 3: Implement** the files above. Palette defaults are the output of `scripts/greeter/palettes.py crimson`, plus urgent `#ff685c`.
- [ ] **Step 4: Run, expect PASS.**
- [ ] **Step 5: Commit** — `feat(greeter): theme skeleton, palette and motion from SDDM config`.

### Task 3: The live ASCII field

**Files:**
- Create: `greeter/lilith-mugen/shaders/ascii.frag` (+ `ascii.frag.qsb` via `scripts/greeter/greeter.sh shaders`, Task 7. Until then run `/usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o <f>.qsb <f>`)
- Create: `greeter/lilith-mugen/components/AsciiField.qml`
- Test: `tests/greeter/tst_asciifield.qml`

**Interfaces:**
- `AsciiField` (Item): `required property GreeterPalette palette`, `required property GreeterMotion motion`, `property url dataDir`. Readonly `string mode` (`"shader"` | `"image"` | `"plain"`), readonly `bool busy`, readonly `bool printing`, `signal printed()`. Functions: `startPrint()`, `finishPrint()`, `ripple(x: real, y: real)` (up to 4 live, the oldest is replaced), `tear(band: rect)`, `unprint()`. `function coverGeometry(w: real, h: real): var` returns `{cellW, cellH, originX, originY}`.
- Uniform block `buf`: `qt_Matrix, qt_Opacity, vec2 viewSize, vec2 grid, vec2 cellPx, vec2 origin, float rampCount, float gamma, float cellGround, float paper, vec4 ground, vec4 deep, vec4 accent, vec4 inkColor, float printT, float printDur, float time, vec4 ripple0..ripple3 (x, y, birth, strength), float tearAmt, vec4 tearBand, float unprintT`. Samplers: `levels` (binding 1) and `glyphs` (binding 2), from hidden `Image`s with `smooth: false`, `mipmap: false`, `cache: false`.

The at-rest formula (matches `raster_wallpaper`, pinned by Task 1's `compose_reference`):

```
c = floor((px - origin) / cellPx); outside the grid -> ground
level = min(n-1, floor(lum255 * n / 256));  v = pow((level+1)/n, gamma)
g255  = floor(v * (cellGround*255 + (1-cellGround) * glyphInk255))   // glyph sampled at (level + fx)/n, fy
dark:  g255 < 128 ? mix(ground, deep, g255/127) : mix(deep, accent, (g255-128)/127)
paper: mix(ground, ink, g255/255)
```

Animation in the shader:
- Print: a cell's reveal time is `row*rowStep + col*colStep` (diagonal; the last cell reveals at `printDur`). Before it the cell is ground. For 0–40 ms it is a solid accent head. For the next 120 ms it shows a random level, `hash(cell, floor(time*30))`.
- Ripple: a ring of 3 cells around `speed*age` (1800 px/s, life 0.6 s) lifts the level by up to 3 and scrambles while the ring's strength is > 0.5.
- Tear: rows inside `tearBand` shift by whole cells, `round((hash(row, floor(time*24)) - 0.5) * 2 * 6 * tearAmt)`, and scramble.
- Unprint: cells whose normalized reveal time is < `unprintT` become ground.

`time` advances only through a `FrameAnimation { running: field.busy }`.

- [ ] **Step 1: Write the failing tests** (software backend: ShaderEffect is unavailable, so the fallbacks get exercised):
  - `test_cover_geometry`: on 1920×1080 with a 384×108 grid of 5×10 → `{5, 10, 0, 0}`. On 2560×1440 → cell 6.667×13.333, origin `(0, 0)`. On 1280×1024 → cell height 9.481 and a centred negative `originX`.
  - `test_missing_data_dir`: a `dataDir` that does not exist → `mode == "plain"` and `busy` false after `startPrint()` and `finishPrint()`.
  - `test_image_fallback`: a `dataDir` holding only `raster.png` (fixture written by the test) → `mode == "image"`.
  - `test_reduced_skips_print`: `motion.reduced` → `startPrint()` emits `printed` synchronously and `busy` stays false.
- [ ] **Step 2: Run, expect FAIL** (qmltestrunner command of Task 2).
- [ ] **Step 3: Implement** `ascii.frag` and `AsciiField.qml`. Choose `mode` by priority: the shader when `ShaderEffect.status === ShaderEffect.Compiled` and both images are `Image.Ready`; else `raster.png` when it is `Image.Ready`; else plain `ground`. The image mode fades in over `motion.standard`.
- [ ] **Step 4: Run, expect PASS**, compile the `.qsb`, and check that `qsb --dump` lists the uniform block.
- [ ] **Step 5: Commit** — `feat(greeter): live ASCII field shader with print, ripple, tear and fallbacks`.

### Task 4: Raster building blocks and the clock

**Files:**
- Create: `greeter/lilith-mugen/components/{RasterBox,TypedText,RasterDigits,PixelGlyph,ClockBox}.qml`
- Test: `tests/greeter/tst_blocks.qml`

**Interfaces:**
- `RasterBox` (Rectangle, the `LockBox` look): `required property GreeterPalette palette`, `property GreeterMotion motion`, `property real reveal: 1`, readonly `bool drawn`. For `reveal` 0→0.8 the 1 px rule traces clockwise from the top-left (top, right, bottom, left, each a quarter of the span). For 0.8→1 the face fills from top to bottom in 4 steps. `function draw(delayMs: int)` animates `reveal` to 1 over `motion.slow`.
- `TypedText` (Item): `property string text`, `property color color`, `property alias font`, `property bool animated: true`, `property bool cursor: false`, `property int charMs: 14`, readonly `int shown`. When `text` changes it erases backwards, then types (`charMs` per char, × speed). With `animated` false it shows the text at once. The block cursor is `font.pixelSize*0.55` wide. It blinks every 530 ms only while `cursor && shown === text.length && !motion.reduced`.
- `RasterDigits`: a copy of `config/quickshell/mugen-shell/components/common/RasterDigits.qml` (same glyph table, `cell`, `aspect`, `color`, `contentWidth`), plus `property bool animated`. On a change, cells that go dark switch off at once and new cells light 60–120 ms later in hashed order.
- `PixelGlyph` (Item): `property var rows` (strings of `#`/`.`), `property real pixel`, `property color color`; one `Rectangle` per lit pixel, `antialiasing: false`.
- `ClockBox` (RasterBox): `property date now`. `function timeText(d: date): string` gives `HH:mm` or `h:mm`, with `:ss` when `palette.clockSeconds`. `readonly property string suffix` is ` AM`/` PM` in 12 h mode and empty in 24 h. It shows the date as ISO `yyyy-MM-dd` + suffix in Gallant at 16 px. Its `Timer` ticks at the next second or minute boundary only while visible.
- [ ] **Step 1: Write the failing tests:**
  - `test_typed_text_types_and_erases`: animated, `text "AB"` → `shown` goes 0→2; text `"C"` → `shown` drops to 0, then reaches 1.
  - `test_typed_text_instant`: with `animated: false`, `shown == text.length` immediately.
  - `test_digits_cells`: `"12:34"` → 44 lit cells.
  - `test_clock_formats`: 24 h, no seconds: 09:05:07 → `"09:05"`. 12 h with seconds: 21:05:07 → `"9:05:07"`, suffix `" PM"`.
  - `test_box_reveal`: `reveal 0.5` → the top and right rules are full and the bottom rule is half drawn.
- [ ] **Step 2: Run, expect FAIL.** **Step 3: Implement.** **Step 4: Run, expect PASS.**
- [ ] **Step 5: Commit** — `feat(greeter): raster boxes, typed text, block digits and clock`.

### Task 5: Login, terminal, power and the strip

**Files:**
- Create: `greeter/lilith-mugen/components/{LoginController,TerminalBox,PowerColumn,StatusStrip}.qml`
- Modify: `greeter/lilith-mugen/Greeter.qml` (layout, the hidden password `TextInput`, users/sessions/layouts)
- Test: `tests/greeter/tst_login.qml` (mocks: `proxy` QtObject with `signal loginFailed()`, `signal loginSucceeded()`, `signal informationMessage(string message)`, `can*` bools, a call log; `users`/`sessions` `ListModel` with `name` plus `lastIndex`/`lastUser`; `kbd` with `layouts`, `currentLayout`, `capsLock`)

**Interfaces:**
- `LoginController` (QtObject): `property var proxy`, `property string userName`, `property int sessionIndex`, `property string password`, readonly `string status` (`idle` | `verifying` | `denied` | `granted`), `property string notice`, `signal failed()`, `signal succeeded()`, `function submit()`, `function clear()`. `submit` is ignored unless the status is `idle` or `denied`. `denied` returns to `idle` after 1200 ms (not scaled).
- `Greeter` adds: readonly `var userNames`, `var sessionNames` (`Instantiator` over the models' `name` role), `property int userIndex` (start: `users.lastIndex` when ≥ 0, else the index of `lastUser`, else 0), `property int sessionIndex` (`sessions.lastIndex` when ≥ 0, else 0), `function cycleUser(step)`, `function cycleSession(step)`, `function cycleLayout()`. Keys: Enter submits. Esc clears. Up/Down cycle users when there is more than one. F10 cycles sessions. Tab moves the focus between the password and the user line (an editable name).
- `TerminalBox` (RasterBox): `required property LoginController login`, `property string userName`, `property int passwordLength`, `property bool capsLock`, `property bool editingUser`. Pixel padlock: 11×12 units, shackle offset on `granted` like `LockTerminal`. 14 squares; while `verifying` one lit square runs along the row (600 ms per pass × speed). Status line: `TypedText` with cursor.
- `PowerColumn` (Item): `property var proxy`, `required property GreeterPalette palette`, `property GreeterMotion motion`, `signal activated(string action)`. Buttons `SLEEP` / `REBOOT` / `OFF` are shown only when `canSuspend` / `canReboot` / `canPowerOff` is true. A 700 ms hold (not scaled) calls `proxy.suspend()`, `proxy.reboot()` or `proxy.powerOff()`. The fill rises while held and drains on release.
- `StatusStrip` (Rectangle): `property string sessionName, layoutName, hostName`, `property bool capsLock`, `signal sessionClicked()`, `signal layoutClicked()`. 28 px tall, Gallant 22 px, centred at the bottom with a 6 px margin, as wide as its content. The KB cell is hidden when there are no layouts.
- [ ] **Step 1: Write the failing tests:**
  - `test_submit_calls_login`: last user `"bob"` (index 1), session `lastIndex` 0; type "pw", Enter → the call log shows `login("bob","pw",0)` and the status is `verifying`.
  - `test_failure_clears_and_returns`: `loginFailed` → status `denied`, `password == ""`, then `idle` after 1200 ms.
  - `test_resubmit_while_verifying`: Enter twice → `login` called once.
  - `test_double_failure`: two `loginFailed` emits 50 ms apart → still `denied`, then `idle`, and the password was cleared.
  - `test_success`: `loginSucceeded` → status `granted`.
  - `test_info_message`: `informationMessage("Password expired")` → `notice`.
  - `test_users_cycle`: Down → `userName` is the next name. With one user, Down does nothing.
  - `test_power_hold`: holding OFF 700 ms → `powerOff` called. Releasing at 300 ms → not called. `canPowerOff: false` → OFF hidden.
  - `test_caps`: `kbd.capsLock = true` → the strip shows `CAPS` and the idle status shows `CAPS LOCK`.
- [ ] **Step 2: Run, expect FAIL.** **Step 3: Implement.** The layout uses the lock grid maths (`LockSurface.qml` `naturalCellH`/gutters with `rowCount = 4`): clock 2×2, terminal 2×2, power 1×2, centred, on `primary` only. Secondary screens get the field only. **Step 4: Run, expect PASS.**
- [ ] **Step 5: Commit** — `feat(greeter): terminal login, users, sessions, power and status strip`.

### Task 6: Cyberpsychosis and the choreography

**Files:**
- Create: `greeter/lilith-mugen/shaders/cyberpsychosis.frag` (+ `.qsb`), `greeter/lilith-mugen/components/Cyberpsychosis.qml`
- Modify: `greeter/lilith-mugen/Greeter.qml` (phases)
- Test: `tests/greeter/tst_choreo.qml`

**Interfaces:**
- `Cyberpsychosis` (Item, overlays `target`): `property Item target`, `required property GreeterPalette palette`, `property GreeterMotion motion`, `property real intensity: 1.0`, readonly `bool running`, `function play(kind: string)` with kind `"error"` (0.32 s × speed) or `"close"` (0.37 s × speed), `signal finished(string kind)`. While running it uses `ShaderEffectSource { sourceItem: target; hideSource: true; live: true }`. At rest the overlay is invisible and the source is not hidden. Without shader support, `play` plays the same timing as an opacity flicker.
- Shader: 21 irregular bands (`y_k = (k + 0.4*(hash(k)-0.5))/21`). Per-band shift `A(t) * (hash(k, phase) - 0.5) * 0.16 * width`. The phase steps at t = 0, 0.38 and 0.7 for `error` (a tear and two corrections; `A(t) = (1-t)^1.5`). Sample slips: hashed scanlines move ±1–3 cells. `close` cuts bands from alternating edges, `smoothstep(0.2, 1.0, t + 0.2*hash(k))`. Echoes: 1 px accent lines at the shifted edges, alpha `0.85*A(t)`. Output is premultiplied.
- `Greeter` adds: readonly `string phase` (`intro` | `ready` | `leaving`), `function skipIntro()`.
  - Intro: `field.startPrint()` (1.15 s × speed). The boxes start `draw()` at 350, 440 and 530 ms (the lock's `revealStagger`), and the strip at 620 ms. The texts type once each box is drawn.
  - Any key or click during the intro calls `skipIntro()` first and the key still reaches the password field.
  - Each typed character: `field.ripple(<terminal centre>)`.
  - On `failed`: `cyber.play("error")` on the terminal, then `field.tear(<terminal rect ± 3 rows>)`.
  - On `succeeded`: phase `leaving`, `cyber.play("close")` on the grid and `field.unprint()` (0.35 s).
- [ ] **Step 1: Write the failing tests:**
  - `test_typing_during_intro`: right after creation, `keyClick(Qt.Key_A)` → `passwordLength == 1` and `phase == "ready"`.
  - `test_reduced_motion_is_static`: `reduceMotion true` → `phase == "ready"` at creation, and no animation `running` after a failure.
  - `test_failure_plays_error_once`: with mock shaders off, `loginFailed` → `cyber.running` becomes true, then false within 1 s, and `finished("error")` fires once.
  - `test_success_leaves`: `loginSucceeded` → `phase == "leaving"`.
- [ ] **Step 2: Run, expect FAIL.** **Step 3: Implement.** **Step 4: Run, expect PASS.**
- [ ] **Step 5: Commit** — `feat(greeter): Cyberpsychosis error and exit, intro choreography`.

### Task 7: Installer, cleanup and rollback

**Files:**
- Create: `scripts/greeter/greeter.sh` (mode 755), `greeter/10-lilith-mugen.conf`
- Modify: `tests/run.sh` (new case at the end: `"greeter install/uninstall/rollback in a fake root"`)

**Interfaces (`greeter.sh`):**
- `install | uninstall | rollback [ID|last] | status | shaders`. Root work goes through `pkexec "$0" --root <action> <user> <home> <backup>`, a single prompt per action. `--root` refuses to run unless `PKEXEC_UID` matches `<user>`, or in test mode.
- Env: `GREETER_ROOT` (prefix for every system path, default empty), `GREETER_PACMAN` (default `pacman`), `DOTFILES_TEST=1` (run `--root` directly, no pkexec, skip the `sddm` readability check).
- install, in order:
  1. Preflight as the user: the theme and both `.qsb` files exist and match their `.frag` (recompiled in a temp dir). Font at `${XDG_DATA_HOME:-~/.local/share}/fonts/gallant/GallantRasterTerm.ttf` + `LICENSE` (warn if missing). Cursor at `…/icons/Skyrim-by-ru5tyshark-cursors` (optional). `GREETER_PACMAN -Qq` for the three Qt5 packages; for those installed, `-Rnsp` must list exactly them, otherwise skip the package step.
  2. Root phase:
     - Backup to `$XDG_STATE_HOME/dotfiles/backups/<stamp>-greeter/`: `material-you.tar` (theme dir + conf), `sddm-cache.list`, `packages.txt`, copies of the packages' cache files from `/var/cache/pacman/pkg` when present, and `steps.log`. Chown it to the user.
     - `install -d -m755` the theme dir and copy `greeter/lilith-mugen/` without `fonts/`. Then `install -m644` the font and LICENSE into `fonts/`.
     - Create the data dir with `install -d -o <user> -g <user's group> -m755`. Refuse if the path exists as a symlink.
     - `ln -sfn` the data dir's `theme.conf.user` into the theme dir.
     - Copy the cursor dir resolving symlinks (`cp -rL`) and write the marker file `.lilith-mugen-greeter`.
     - Write `10-lilith-mugen.conf` with `[Theme] Current=lilith-mugen`, plus `CursorTheme=Skyrim-by-ru5tyshark-cursors` and `CursorSize=24` when the cursor was copied.
     - Remove `material-you/`, `10-material-you.conf` and `/var/lib/sddm/.cache`.
     - Run `GREETER_PACMAN -Rns --noconfirm <packages>`.
     - Check readability with `runuser -u sddm -- test -r` on each file.
  3. As the user: `python3 <installed shell>/scripts/apply-app-theme.py --greeter`, falling back to the repo copy. Then `status`.
- uninstall: remove the fixed set only (theme dir, conf, data dir, and the cursor dir if it carries the marker), never paths read from a file.
- rollback: untar `material-you.tar`, reinstall the packages (cached files with `-U`, otherwise `-S --needed`), then `uninstall`.
- `shaders`: compile `greeter/**/*.frag` with the same `qsb` flags as `make shaders`.
- `10-lilith-mugen.conf` (repo copy) is the template with the `[Theme]` lines only, and a comment that the installer adds the cursor lines.

- [ ] **Step 1: Write the failing test case** in `tests/run.sh`. Build a fake root with `material-you/` + conf + `var/lib/sddm/.cache/x`, plus a fake font, LICENSE and cursor dir in `$H`. Stub pacman with a script that logs its arguments and answers `-Qq`/`-Rnsp` with the three names. Then check:
  - after install: the theme files, `fonts/GallantRasterTerm.ttf`, the conf contents, the symlink target, the data dir mode `755`, material-you and its conf gone, the cache gone, the backup tar present, and the stub log containing `-Rns --noconfirm qt5-quickcontrols qt5-quickcontrols2 qt5-graphicaleffects`;
  - a second install succeeds and leaves the same files;
  - uninstall removes the four targets and leaves material-you absent;
  - rollback restores `material-you/Main.qml` and `10-material-you.conf`, and the stub log shows the reinstall.
- [ ] **Step 2: Run, expect FAIL** — `tests/run.sh -k greeter`.
- [ ] **Step 3: Implement** `greeter.sh` (`set -euo pipefail`, 2-space indent, quoted, NUL-safe loops) and the conf.
- [ ] **Step 4: Run, expect PASS** — `tests/run.sh -k greeter`, then `shellcheck -S error scripts/greeter/greeter.sh`.
- [ ] **Step 5: Commit** — `feat(greeter): installer with backup, material-you cleanup and rollback`.

### Task 8: Validation wiring, preview harness and visual check

**Files:**
- Modify: `scripts/validate.sh`: the shader check also covers `greeter/` (stale message `(scripts/greeter/greeter.sh shaders)`), a qmllint pass over `greeter/lilith-mugen` that fails only on critical errors, and the greeter's shader references resolve.
- Modify: `tests/run.sh`: a case `"greeter unit tests"` running `python3 -I -m unittest discover -s tests/greeter` and the qmltestrunner command of Task 2.
- Create: `tests/greeter/harness/Preview.qml`, `scripts/greeter/preview.sh`

**Interfaces:**
- `preview.sh <theme-id> <out-dir> [--wallpaper PATH]`:
  1. `palettes.py <id>` → raster set, with the wallpaper defaulting to the cached `app-theme.json` one.
  2. `MUGEN_GREETER_DIR=<tmp>/data apply-app-theme.py --greeter-from <json>` (Task 1).
  3. Start `scripts/lilith/sandbox.sh start` if it is not running.
  4. `sandbox.sh run qml tests/greeter/harness/Preview.qml -- <tmp>/data <out-dir>`.
- `Preview.qml`: a frameless 1920×1080 window with mocks (`users` = one user `user`, one session, layout `us`), and `cfg` read from `<data>/theme.conf.user` via XHR. It plays a script and saves frames with `grabToImage` as `intro-0200.png`, `intro-0600.png`, `intro-1000.png`, `rest.png` (2.0 s), `typing.png` (three keys at 2.2 s), `error-0100.png` (fail at 2.6 s), `granted.png` (success at 4.0 s, +120 ms). It writes `frames.txt` with the number of `frameSwapped` between 6 s and 9 s at rest, then quits.
- [ ] **Step 1:** Wire `validate.sh` and `tests/run.sh`. Run `scripts/validate.sh` → PASS (shaders, qmllint 0 critical, privacy) and `tests/run.sh -k greeter` → PASS.
- [ ] **Step 2:** `scripts/greeter/preview.sh <id> <scratch>/<id>` for `rofacale`, `crimson`, `green`, `paper-coffee` and `paper-dark-royalty`. Expected per theme:
  - all 7 PNGs exist;
  - outside the grid's rectangle, `rest.png` matches the theme's `raster.png` within 2/255 for ≥ 99.5 % of pixels (`magick compare -metric AE -fuzz 1%`);
  - `frames.txt` ≤ 20.
  Look at every frame. Check that Dark Royalty's digits and padlock read, and that the error frame shows bands and accent echoes.
- [ ] **Step 3:** Run the real greeter: `sandbox.sh run sddm-greeter-qt6 --test-mode --theme <assembled tmp theme>` for 5 s, then `sandbox.sh shot`. The log has no `qml:` errors and the shot shows the grid with the fallback field (no data dir yet).
- [ ] **Step 4: Commit** — `test(greeter): validation, unit tests in make test, sandbox preview harness`.

### Task 9: Documentation

**Files:**
- Create: `docs/GREETER.md` (what it is, the data flow export → `/var/lib` → theme, paths, `greeter.sh` commands, how to update after editing the theme, recovery: Ctrl+Alt+F3, remove `/etc/sddm.conf.d/10-lilith-mugen.conf`, reboot)
- Modify (whole file mine): `docs/FEATURES.md` (Login section), `docs/UPSTREAM.md` (`apply-app-theme.py`, `AppThemeExport.qml`, `Bar.qml` rows), `THIRD_PARTY_NOTICES.md` (Gallant copied into the installed theme, cursor copied to `/usr/share/icons`), `AGENTS.md` (map line `greeter/` + `scripts/greeter/`)
- Modify (append only; these files hold the Stage 04 session's uncommitted changes, so this text is left uncommitted for that commit): `docs/DECISIONS.md` (D44), `packages/packages.tsv` (`sddm	repo	required	greeter	display manager and its Qt 6 greeter`), `docs/INSTALLATION.md` (one step: `scripts/greeter/greeter.sh install`)
- [ ] **Step 1:** Write the docs. `scripts/validate.sh --fast` → privacy PASS.
- [ ] **Step 2: Commit** the whole-file-mine docs plus the spec and plan — `docs(greeter): login screen guide, decision, notices`.

### Task 10: Live deploy, install and verification

- [ ] **Step 1:** `./deploy.sh --dry-run -c mugen-shell` → the plan lists exactly `scripts/apply-app-theme.py`, `components/managers/AppThemeExport.qml` and `windows/Bar.qml`. If it lists anything else, stop and report instead of deploying.
- [ ] **Step 2:** `./deploy.sh --apply -c mugen-shell` → one reload with no QML errors (`deploy.sh` reports it).
- [ ] **Step 3:** `scripts/greeter/greeter.sh install`. The user types the password into the polkit dialog. Expected: the summary lists installed paths and the backup id, and the export wrote 4 files in `/var/lib/lilith-mugen-greeter/`.
- [ ] **Step 4:** Verify:
  - `scripts/greeter/greeter.sh status` is all OK;
  - `pacman -Qk sddm` reports 0 missing;
  - `pacman -Q qt5-quickcontrols qt5-quickcontrols2 qt5-graphicaleffects` shows all three absent;
  - `find /usr/share/sddm /etc/sddm.conf.d -iname '*material*'` is empty;
  - `sandbox.sh run sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/lilith-mugen` shows the live field with the current theme (shot).
- [ ] **Step 5:** `make graph-update`. Final `git status`: only the Stage 04 session's files and the three appended doc files are left uncommitted.
