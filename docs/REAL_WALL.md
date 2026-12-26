# Real Wall

A background that answers the hand, made of ASCII characters in the colours of the theme: a ring or a
planet with rings among pixel stars, which turn when the canvas is dragged, or an eye that watches the
pointer. Lilith draws it; no video, no extra process.
Settings ▸ Wallpaper ▸ Real Wall (Super+comma), off by default (D47).

| Part | Where | Job |
|---|---|---|
| Scene | `native/real-wall/src/{scene,glyphs,stars}.rs` | Traces the ring or the planet, lights it, picks a character per 6×9 px cell; places the stars |
| Eye | `native/real-wall/src/{eye,life}.rs` | The eyeball, its lids and the skin; what it does: looks, blinks, feels |
| Motion | `native/real-wall/src/motion.rs` | Camera pixels in, orientation and scale out; decides when it is at rest |
| Colour | `native/real-wall/src/ink.rs` | Ground, shade and light out of the palette |
| Changes | `native/real-wall/src/{wall,plan}.rs` | Remembers what each output buffer shows and lists the characters and stars to replace |
| Paint | `native/real-wall/src/gl.rs` | Draws that list with GLES2, one point per character or star |
| Render hook | `compositor/wlroots/patches/0002` | A *painter*: a scene node drawn by the compositor inside the render pass |
| C interface | `native/real-wall/src/ffi.rs`, `include/real_wall.h` | A static library linked into Lilith |
| Compositor | `src/realwall.h` in patch 0045 | Scene node, damage, pauses, `realwall` request |
| Settings | `native/birthday-shell/src/{set,desk}.rs` | The four settings; keeps Lilith to them |

## How it behaves

- Both axes follow the camera's real displacement, whatever moved it: drag, keyboard, `camera-goto`.
  The pointer alone moves nothing but the eye. The object stays in the centre of the screen.
- A faster gesture pushes harder. On release it keeps about 0.2 s of inertia, takes a new
  direction at any time and stops where it is. It never swings back.
- Zoom changes its size gently (zoom^0.35) and moves two layers of stars at different depths.
- **Keep spinning** turns it by itself, about 35 images per second. It is the only periodic
  timer, and it stops with everything below.

### The eye

- The pattern of the iris, its blood, the dark ring and the skin come from the reference video. The
  stare comes from a painting: the whole iris bare in the white, a heavy black line over it, a pit
  under it, and a cheek folded by a grin that is not seen.
- The pupil is a hole: nothing is ever printed in it. Light and blood run down the iris in a spiral
  and fall in. It opens for a pointer that comes near, reaches for it and swallows it.
- **The pointer is felt**: the surface gives way under it and shines at its edge, and a trail of
  blood stays and heals in 1.3 s. Fast, it makes the eye blink, squint and rage for a moment.
- It looks at the pointer on every screen at once, a little past it and back, like a muscle. Pushing
  the canvas carries the gaze along, then it returns. Zoom changes its size.
- The lids follow the gaze, close in anger, and pull the folds of the skin with them. The skin farther
  away does not move. There are no stars.
- **It commands the black hole** that keeps windows ([ABYSS.md](ABYSS.md)): the pupil is one too. It opens and tears in two, narrows to a slit that points
  at the smaller one while that works, and opens for it again to merge with it, closes and shudders. For the choice among the stored windows the pupil is that hole.
  Where it cannot do what a key asks for, it twitches.
- It says something, in Wingdings as small as the characters and in the ink of their place, to be
  read without being seen: THE DARK LOOKS BACK, around the pupil and slowly into it, one word lit
  in blood with each heartbeat; COME CLOSER in the red patch on the right, LET ME IN on the cheek.
  The symbols are those of the cursor (PARASITE.md) and two more. A character is one byte and
  166 of its values are taken.
- The setting is called **Keep breathing** here: the heart beats, the blood falls, it blinks now and
  then, glances aside, and after 6 s without the pointer it stares ahead. Off, it only answers, and
  comes to rest within 3 s: no frame and no timer.
- It has five inks instead of one: a nearly white one, the light of the theme for the blood, two
  mixtures, and a dark one for the skin. Inverted, the dark parts are what is printed.
- The ball and the skin at rest are two pictures made once (about 30 ms, on choosing it). A frame looks
  up the characters between the lids; the skin near them is laid again only when they move, and the
  light on the iris only when it has fallen a step. On a fast screen it draws every other refresh. While it only
  breathes it asks for its own time (`rw_pace`): about 30 steps a second, 72 at 144 Hz when something hurts, and never more than 72.
  The light falls in eighths of a step, so it flows (D97).
- **It shares frames** (patch 0058): a step at least three quarters due goes along with a frame that is drawn for
  something else, such as the bar; else the timer waits once for a quarter of the pace more. `shared=` in `lilithctl debug`.

## Colour

Lilith reads the palette again on every theme change (`reload-colors`), and Real Wall takes its inks there: nothing to
poll. The shell writes it in the moment it changes itself (`desk::colours`) and prints with the same inks (D68). The ground is black under every
theme unless the colours are inverted. The light is the role that shines most on black: the text or the accent of a dark set, the
paper of a light one (Coffee, Royal, Soft Earth). The shade is halfway from there to the muted
role. Colours darker than white print thin strokes heavier, or the shaded side would vanish; White
looks like the reference. A change is one repaint in place: the object keeps its orientation and,
if it was moving, its motion.

**Inverted colors** makes that light the ground and prints the object and the stars in black. A
theme whose light would glare over a whole screen names its own ground: `wall` in
`~/.config/lilith/palette`, sent by the shell (`desk.rs`). Rofacale does, `#520000`. Colours are exact, 8 bits per channel. A new tone is a change of the shell
alone, without building Lilith or logging in again. The
Paper sets print in their own ink on white instead: the text colour, or in Dark Royalty the maroon
that is its ground. Lilith tells Paper by its ground, which is a colour and not a tinted black
(luminance above 0.03), so a new Paper set needs nothing here. The characters are mixed with their
ground once, when the ink changes; drawing a frame is the same work either way.

## What a moving frame costs

Most of the screen does not change from one frame to the next, so most of it is not drawn. An output
has two or three buffers. For each one the wall remembers the characters and the places of the stars
it holds. A frame compares them with what it should show and replaces only what differs: a star is
one point over the ground and one in its new place, a character is one point. Nothing is uploaded but
those points, 8 bytes each. A character changes only when its light has moved half a level past the
border, or cells between two levels would flicker; at rest the last frame is exact.

Where something translucent lies over the wall (a window with alpha, a software cursor) that region is
damaged and drawn whole, because what is above it has to be blended again. What an opaque window
covers is not drawn. The pixman renderer has no painter and shows the plain ground.

## Adding a shape

A shape is a function in `scene.rs` that fills a grid with a `Tone` per character (0 is empty), a
variant of `Object`, its `reach()` and its entry in `RADIUS`. Motion, stars, colours, pauses and
painting do not know which shape it is. `bead()` draws a lit ball into a depth buffer, so anything
swept along a curve is a list of beads. The C interface, `realwall.h` and `set.rs`
hold the list of names; Lilith sends it in its state, so the settings know what the running one has.
Keep a trace under 0.1 ms: it runs in every frame.

## When it costs nothing

At rest there are no steps, frame requests or timers: Lilith keeps the last image. It also stops
completely, and gives back its working memory, while it cannot be seen or should not run: a
window or fullscreen covers it, Game Mode (`lilithctl animations off`), the screen is locked or
off. It resumes from the same orientation, without a jump. Fullscreen keeps direct scanout.
`lilithctl debug` shows it (`steps`, `paints`, `frames`, `ticks` must not grow at rest).

## What it switches off

While it is on, mpvpaper is stopped and Lilith drops the picture. Super+W opens the page of settings instead of the picker.
`birthday-shell wall FILE` refuses with a message. The palette stays as it was, and theme changes still work.
The login screen keeps the last picture.

Switching it off runs `birthday-shell wall`, as at login: the last picture or video returns. The settings win: a `lilithctl realwall` typed by hand goes
back to them while the shell runs. A Lilith without patch 0045 shows the wallpaper as always.

    lilithctl realwall on|off|ring|planet|eye|reactive|spin|normal|inverted...   # several at once: `realwall on planet spin`

Settings: `realWall.enabled`, `realWall.object` (`ring`, `planet`, `eye`), `realWall.spin`,
`realWall.inverted`.

## Tests

    scripts/lilith/test-real-wall.sh PREFIX [OUT_DIR]         # compositor: motion, rest, pauses, restoration
    scripts/lilith/test-real-wall-shell.sh PREFIX [OUT_DIR]   # settings, services, palette, login
    scripts/lilith/bench-real-wall.sh PREFIX static|ring|planet|eye OUT_DIR [SECONDS]   # Sentinel
    cargo test -p real-wall                                   # in native/

## Measurements (2026-12-21)

### Moving, before and after the painter

Sentinel, headless sandbox on the Intel GPU, 1080p at 60 Hz, on battery, NVIDIA suspended, inverted
colours, one 12 s run each. *Before* uploaded textures and blended two star layers over the screen;
the tables further down are of that version. The number of frames is the same.

| Navigation | Static | Ring, before | Ring, now | Planet, before | Planet, now |
|---|---:|---:|---:|---:|---:|
| Lilith CPU % | 0.75 | 2.08 | 1.25 | 2.75 | 1.58 |
| Lilith GPU render % | 0.34 | 6.57 | 1.00 | 7.29 | 1.00 |
| Lilith PSS MiB | 74.7 | 52.0 | 52.7 | 50.2 | 50.4 |
| Lilith DRM MiB, peak | 66.8 | 70.8 | 58.8 | 62.7 | 58.8 |

- **Per frame** (GPU held at 300 MHz, median of several drags): GPU 2.2 ms to 0.25 ms for the planet, 2.0 to
  0.25 for the ring. CPU of the whole compositor 527-584 µs to 321 and 543-556 to 330; the same
  drags without Real Wall take 100-114.
- **It still costs more than a picture**, which does not move when the canvas does.
- **Rest**: CPU and GPU 0.00 % and no frames, like the picture.
- **Fullscreen**: no steps. 1651 µs of CPU per frame of a test client against 1667 before and 1630
  with the picture, four interleaved runs each: no difference beyond their spread (1543-1833).
- **Correctness**: after every drag each buffer of the output is identical, pixel by pixel, to a
  complete repaint: at scale 1, 1.5 and 2, rotated, flipped, on two outputs, around an opaque window
  and through a translucent one.
- Not measured on the real panel yet.

### The eye

Sentinel, the same sandbox at 1080p and 60 Hz, on battery, normal colours, 14 s per phase; two runs for
the picture and the eye, one for the others. The CPU was slower than for the table above (the picture
reads twice as much too): compare within this one only.

| | Static | Ring | Planet | Eye |
|---|---:|---:|---:|---:|
| Rest, Lilith CPU % | 0.00-0.14 | 0.00 | 0.00 | 0.00-0.07 |
| Rest, GPU render % | 0.00-0.01 | 0.00 | 0.00 | 0.00-0.01 |
| Navigation, CPU % | 1.57 | 2.71 | 2.50 | 2.50-2.64 |
| Navigation, GPU % | 0.48-0.51 | 1.08 | 1.13 | 1.32-1.40 |
| Only the pointer, CPU % | 0.57 | like static | like static | 2.43 |
| Only the pointer, GPU % | 0.01 | like static | like static | 1.26 |
| Lilith PSS MiB | 65.1 | 42.6 | 42.5 | 43.1-43.3 |

- *Only the pointer* sweeps it across the whole screen without a pause, the most the eye can be asked
  for. The ring and the planet ignore it, so they were not measured there. The eye drew no frame at rest.
- **Tracing** takes about 36 µs per frame for each of the three, and listing the changes 30 to 50. The
  ring took 60 before its loop was changed together with the eye's.
- **Correctness**: each buffer equals a complete repaint, as above, on the same kinds of output.
- **Alive** (lids, blood, touch), against the still stare before it, one 8 s run each in the same
  sandbox, on mains. Lilith CPU % and GPU render %:

  | | Still stare | Alive |
  |---|---:|---:|
  | Rest | 0.00, 0.01 | 0.00, 0.00 (no frames) |
  | Rest, *Keep breathing* | 0.13, 0.06 | 0.38, 0.63 |
  | Navigation | 1.25, 1.82 | 1.50, 2.07 |
  | Only the pointer | 0.63, 1.50 | 1.25, 1.76 |
  | Navigation, *Keep breathing* | 1.13, 1.83 | 1.75, 2.62 |
  | Lilith PSS MiB | 53.6-53.9 | 53.8-54.6 |

  Drawing one frame takes about 45 µs and listing its changes 55, at 1080p.
- Not measured on the real panel yet.

### The eye

Sentinel, the same sandbox at 1080p and 60 Hz, on battery, normal colours, 14 s per phase; two runs for
the picture and the eye, one for the others. The CPU was slower than for the table above (the picture
reads twice as much too): compare within this one only.

| | Static | Ring | Planet | Eye |
|---|---:|---:|---:|---:|
| Rest, Lilith CPU % | 0.00-0.14 | 0.00 | 0.00 | 0.00-0.07 |
| Rest, GPU render % | 0.00-0.01 | 0.00 | 0.00 | 0.00-0.01 |
| Navigation, CPU % | 1.57 | 2.71 | 2.50 | 2.50-2.64 |
| Navigation, GPU % | 0.48-0.51 | 1.08 | 1.13 | 1.32-1.40 |
| Only the pointer, CPU % | 0.57 | like static | like static | 2.43 |
| Only the pointer, GPU % | 0.01 | like static | like static | 1.26 |
| Lilith PSS MiB | 65.1 | 42.6 | 42.5 | 43.1-43.3 |

- *Only the pointer* sweeps it across the whole screen without a pause, the most the eye can be asked
  for. The ring and the planet ignore it, so they were not measured there. The eye drew no frame at rest.
- **Tracing** takes about 36 µs per frame for each of the three, and listing the changes 30 to 50. The
  ring took 60 before its loop was changed together with the eye's.
- **Correctness**: each buffer equals a complete repaint, as above, on the same kinds of output.
- **Its own face** (stare, folds, hidden symbols) costs about the same as the copy of the video before it, one
  8 s run each: navigation CPU 1.13 % against 1.00, GPU 1.83 against 1.48; only the pointer CPU
  0.63 % against 1.00, GPU 1.49 against 1.30; no frames at rest or in fullscreen.
- Not measured on the real panel yet.

### The first version

Sentinel, Lilith and the shell in a headless sandbox on the Intel GPU, 1080p at 60 Hz, `powersave`,
on battery, NVIDIA suspended. Median of three 15 s runs each, interleaved. Static is the version
installed before, with a picture rendered at 1920×1080.

| | Static, rest | Ring, rest | Static, navigation | Ring, navigation | Static, fullscreen | Ring, fullscreen |
|---|---:|---:|---:|---:|---:|---:|
| Lilith CPU % | 0.07 | 0.00 | 0.73 | 2.20 | 5.27 | 5.33 |
| Lilith GPU render % | 0.018 | 0.017 | 0.36 | 5.59 | 3.46 | 3.39 |
| Lilith PSS MiB | 66.7 | 51.0 | 66.7 | 51.0 | 66.7 | 51.0 |
| Lilith DRM MiB | 58.7 | 58.7 | 58.9 | 64.6 | 76.7 | 78.7 |
| Shell PSS MiB | 175.0 | 172.7 | 173.0 | 172.4 | 159.5 | 167.0 |
| Lilith + shell, PSS + DRM MiB | 315.5 | 299.0 | 319.8 | 309.0 | 322.7 | 316.4 |
| Real Wall's own frames | – | 0 | – | 431 | – | 0 |

- **Rest**: no CPU or GPU difference (one CPU tick is 0.07 %; the bar's seconds draw the only
  frames) and about 16 MiB less in Lilith. The shell's difference is within its own spread.
- **Navigation costs more than a picture that cannot move.** A picture exactly as wide as the
  screen has nowhere to pan, so only the bar repaints. Real Wall draws its object and, because the
  stars have depth, the whole screen: about 0.5 ms of CPU and 1.9 ms of GPU per frame.
- **144 Hz** (headless, one 20 s run): 1605 frames during the drags, 1585 with the picture. CPU
  4.4 % against 0.85 %, GPU 14.9 % against 0.45 %, of a 6.9 ms budget per frame.
- **Planet** (one run): like the ring, GPU 6.7 % in navigation.

### On the real panel

The same day, live at 1920×1080 and 144 Hz, `performance` profile, on battery, one run per state in
the same session. Navigation moves the camera over IPC with an 800×600 window redrawing on top;
fullscreen is mpv.

| | Static, rest | Planet, rest | Static, navigation | Planet, navigation | Static, fullscreen | Planet, fullscreen |
|---|---:|---:|---:|---:|---:|---:|
| Lilith CPU % | 1.65 | 1.60 | 13.8 | 21.1 | 0.60 | 0.60 |
| Lilith GPU render % | 3.95 | 4.26 | 23.1 | 39.2 | 0.00 | 0.00 |
| Lilith PSS MiB | 60.4 | 36.4 | 60.4 | 38.1 | 58.2 | 34.5 |
| Real Wall's own frames | – | 0 | – | 1322 | – | 0 |

- **Pacing**: 1682 intervals during navigation, all of 6.94 ms (median, p99 and maximum), with and
  without Real Wall: no frame was missed.
- **Fullscreen**: `direct_scanout=1` in both.
- **NVIDIA**: suspended in every state; its active time did not advance.
- At rest the cursor and the bar's clock draw the frames there are.
- **The shell**: PSS did not change (118.9 and 119.2 MiB). Its video memory read 80 MiB at rest with
  the wallpaper and 103 with the planet, but 97 to 99 in navigation with both: Qt's caches, not
  separated from Real Wall by one run.

The colours came later. Their pixel format costs the same in the sandbox (planet, navigation: CPU
2.1 % against 2.25 %, GPU 6.1 % against 5.9 %) and holds 4 to 6 MiB less video memory.

**Inverted** costs the same as normal. Sandbox, planet, two 8 s runs each, against the version before
it: navigation GPU 4.8 % and 4.9 %, 48 MiB of PSS and 58 of video memory in both, and nothing at
rest. Lilith's CPU time per frame, three runs in one session: 722 µs inverted, 709 normal, 780 the
version before. The near stars are the largest single cost of navigation, 28 % of the GPU time, as
the only layer blended over the whole screen. They stay: they give the sky its depth, and cutting
the layer into small pieces would move the cost to the CPU.

## Way back

- **Only the option**: switch Real Wall off in Settings.
- **The compositor**: `scripts/lilith/build.sh rollback`, then log in again. That is the version
  before the last install, which may have Real Wall too. The one from before Real Wall is
  `local/realwall/before/lilith.installed`; with Real Wall still on in the settings it shows the
  wallpaper. It needs the wlroots of its time (patches 0001–0002), not the one of R17 or later.
  wlroots can stay as it is: its patch 0002 only adds, and older binaries were tested with it. The
  version before the painter, library included, is in `local/realwall/before-gpu/`, and the last one
  without the eye in `local/realwall/before-eye/`. The eye as in the video, its source included, is
  in `local/realwall/before-gaster/`; the still stare with big symbols in `local/realwall/before-life/`.
- **The shell**: `./rollback.sh --list`, then `./rollback.sh --restore ID --apply`.
- **lilithctl**: `mv ~/.local/bin/lilithctl.prev ~/.local/bin/lilithctl` (only its help changed;
  `scripts/native.sh rollback` would take every native tool back).
