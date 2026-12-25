# Birthday Parasite

The cursor of Rofacale: one symbiote on a 24×24 pixel grid that is always
moving and turns into every other shape. Version 9, opt-in.

| Part | Where | Job |
|---|---|---|
| Generator | `native/birthday-parasite/` | Grows the 39 shapes, writes the pack, the palettes and the static Xcursors |
| Engine | `src/cursor_flesh.h` in patch 0044 | Reads sprites, computes a metamorphosis. Plain C without wlroots |
| Clock and routes | `src/cursor_theme.h` in patch 0044 | When to draw, who asked for which cursor, grabs, Game Mode |
| Colours | `native/birthday-shell/src/desk.rs` | Sends the final raster roles to `birthday-parasite sync` |
| Selection | `scripts/parasite.sh`, `config/lilith/session.sh` | Enable, upgrade, roll back, publish at login |

## The creature

Everything is drawn on the 24 px grid from the start. No image is scaled, no
pixel is translucent and there are eight inks. A `Body` is a set of tapered
limbs whose field decides the flesh. The inside is graded with dithering. A wave
runs through the whole animal, skin, wall and whips: the colour of the theme sinks
through five steps until it is almost black, never black, and rises again. Nothing
gleams white. Thin limbs stop one step short, or they would seem cut on a dark
wallpaper, and some part of the body is always bright. A black keyline surrounds
the edge, so the shape holds on any grey (3.3:1 at worst, WCAG asks 3:1 of
graphics).

The black lumen speaks Wingdings, like W. D. Gaster. `src/gaster.rs` holds the
symbol that font shows for each letter on a 5×5 grid, in light grey. The wave
passes through them too, but only as deep as they can still be read. Every
shape spells a word per loop: BIRTH in the default cursor, LINK, GRAB, HOLD,
HELP, COPY, MOVE, MENU, NO. The spinner is the pointing hand, turning. Where
only 3×3 pixels fit there are smaller dingbats. Badges that carry a meaning
(`?`, plus, arrow) keep it.

The crosshair has a gland at the end of each arm. One-pixel nerves creep out of
it, feel around and are swallowed again, never all four arms at once. The centre
stays free and exact.

One pulse per loop drives all parts with different delays: the mantle fills,
contracts and throws its whips back along the axis of the stinger, a wave runs
from the tip through the spine, gaps open between whips and close again. A pixel
must hold for three frames before it can change back, which removes flicker
without slowing the motion. The default loop lasts five seconds, 120 different
frames. The hotspot pixel is pinned. It never moves within a shape.

## Metamorphosis

No pair of shapes has stored frames. There are 1482 pairs, and an interrupted
one can start anywhere. The engine works in a 48×48 room whose centre is the
hotspot:

1. The start is what the screen shows, finished or half way.
2. Both crowds of cells are halved along their longer side until every cell has
   a partner (a k-d split with a counting sort). Neighbours stay together.
3. Each cell is a drop of thick fluid. It clings, lets go, is drawn into the core
   and stirred there, swings past its place and comes back. Drops near the hotspot
   leave and arrive first.
4. Drops are splatted into a density field. Where it is high enough there is flesh,
   so limbs neck, merge and pinch off by themselves. A weight per drop keeps one
   pixel limbs whole. The ends of the old limbs hang on by a string of slime.
5. Skin, wall and lumen are shaded from the depth in that field while a black fold
   runs from the point to the ends. The landing wobbles like jelly.

It draws nine frames and rests on the tenth, 417 ms after the request, at the same
24 fps. The new form can be read after about 250 ms, and the 19×19 cells around
the point are final from there on. The first frame is drawn in the same call that
receives the request, with the new hotspot, so the function never waits for the
drawing. Memory is static. Preparing one costs about 22 µs and each frame 17 µs.

## Drawing without the GPU

wlroots uploads a texture and runs a render pass for every cursor image, and
every cursor change or pointer motion makes Lilith compose a whole frame. Both
are gone in the common case:

- wlroots receives one picture of each new form. The following frames are
  written by the CPU into four linear buffers of the cursor plane, mapped once
  per output. There is no texture, no render pass and no GPU wakeup.
- `cursor_commit()` submits the frame already on screen again when nothing but
  the cursor changed. This also makes plain pointer motion cheaper.

Rotated outputs, planes without linear ARGB, drivers that refuse the mapping,
software cursors and screen capture keep the wlroots path. Direct scanout is not
touched. Repeated sprites are not presented twice.

## When the clock stops

One timer at 24 fps on absolute deadlines, independent of the pointer rate. It
does not run at all when:

- `lilithctl animations off`, which is what `scripts/game-mode.sh` of the shell
  sends. The transition is dropped and frame 0 stays. `animations on` resumes.
- the published palette says `still` (reduced motion, animation speed zero or
  the `still` profile);
- the client hides the cursor or shows its own image;
- the pointer is locked, the output sleeps or is off, the session is inactive;
- the focused content asks for tearing;
- nobody has touched an input device for 90 seconds.

## Who chooses the cursor

| Route | Result |
|---|---|
| `cursor-shape-v1` (Qt 6, GTK 4, Chromium, Firefox, Ghostty) | Named shape, animated |
| `wl_pointer.set_cursor` with an image of this theme (GTK 3, XWayland, older toolkits) | Recognised by its drawing, in any palette, and its hotspot. Animated |
| `wl_pointer.set_cursor` with any other image | The client's own artwork, untouched |
| `wl_pointer.set_cursor` with no surface | Hidden, clock stopped |
| Lilith moves a window | `grabbing`, then whatever the client had asked for |
| Wayland drag and drop | `grabbing`, `copy` over a target that takes a copy |

Limits: a drag inside one window (browser tabs, a file manager's own drag before
it becomes a Wayland drag) is only visible when the program sets a grab cursor.
XWayland drags never reach Lilith as drags. A client whose cursor cache predates
a palette change keeps the old colours until it loads the theme again, but
Lilith still recognises and recolours it.

Under X11, GTK and Chromium (Steam included) take the theme from
`gtk-3.0/settings.ini`, so that file names Birthday-Parasite too. Each image is
identified as it arrives: wlroots updates images of one size in place and keeps
naming the first buffer as their source (D46). Such clients name the hotspot
before they commit the image, and some hide the cursor as the pointer enters, so
Lilith waits up to 40 ms for the rest before it lets the creature go. The X root
gets the theme's arrow when Xwayland starts, or its own cross would show there.
`born` in `lilithctl debug` counts forms that had none to grow out of.

## Install, upgrade, roll back

```sh
scripts/native.sh install birthday-parasite
scripts/lilith/build.sh lilith         # the compositor, for the next login
./deploy.sh --apply                    # session.sh and the shell export
scripts/parasite.sh enable             # loop 24; again = upgrade
scripts/parasite.sh rollback           # back to Adwaita or whatever was set before
```

`enable [loop|still] [24|48|72|96]`. Sizes are whole multiples of the grid.
A session that shows another version keeps its files. The new set is staged in
`~/.local/share/icons/.birthday-parasite/next` and `session.sh` publishes it at the
next login with one rename. Sets of other versions are never removed.
`scripts/lilith/build.sh rollback` returns to the previous compositor.

Changing a sprite needs a new `VERSION` in `src/pack.rs`: the pack is generated
once per version. Since version 6 Lilith maps a new pack on `reload-cursor`, so
such a change shows in the running session: install the generator and let the next
`sync` publish it. Drawings of the three versions before stay recognised in
clients that still hold them.

## Checks

```sh
tests/parasite/build.sh mixed && tests/parasite/run.sh
python3 tests/parasite/preview.py ICON_ROOT PALETTE.json [OLDER_THEME/lilith]
```

`run.sh` starts private compositors in their own namespaces and never touches
the live session. It covers the art (motion in each third of every shape,
flicker, contrast, hotspots), all 1482 metamorphoses and their interruptions,
the cursor plane read back through `ext-image-copy-capture` and compared with
the pack, Qt, GTK 3, XWayland, drags, window moves, pointer lock, Game Mode
through the shell's own script, palettes, two outputs at different scales, sleep,
installation, upgrade and rollback.

The preview is one offline page, `local/parasite/preview/index.html`. Its
sprites come from the pack and its metamorphoses from the engine.

## Measurements

2026-12-21, i5-12450H, private compositor on a **headless** 1080p output, GLES2
on the Intel GPU, two rounds of eight seconds in series
(`tests/parasite/bench.sh`, Sentinel and kernel counters). CPU is that of the
whole Lilith process, as a share of one core. Divide by 12 for the machine.

| At rest | CPU | Wakeups/s | GPU render | Images/s | USS |
|---|---:|---:|---:|---:|---:|
| A. Static cursor | 0.002 % | 0.5 | 0 | 0 | 18.2–18.9 MiB |
| B. Version 4, 40 px, 20 fps | 0.38–0.39 % | 40 | 0.24 % | 19.9 | 18.5–18.8 MiB |
| C. Version 5, 24 px, 24 fps | 0.10–0.11 % | 48 | 0 | 24.0 | 18.1–18.6 MiB |
| D. Version 5 in Game Mode | 0.001 % | 0.5 | 0 | 0 | 18.2–18.3 MiB |

| Pointer moving at 125 Hz | CPU | GPU render |
|---|---:|---:|
| A. Static cursor | 0.66 % | 0 |
| B. Version 4 | 1.23 % | 0.24 % |
| C. Version 5 | 0.62 % | 0 |

- No late or lost frames in 96, no failed commits, NVIDIA suspended in all
  eight runs at rest.
- A shape change every 60 ms, each interrupting the last: 0.6–0.8 % of a core and
  no growth of private memory over some 250 changes.
- RC6 followed the rest of the desktop (59–68 % in every configuration), so these
  runs show no difference in it.
- The sprite pack is a shared mapping of 0.8 MiB. The plane buffers take 128 KiB
  per output.

Version 6 against version 5, same day and method, five compositors side by side for
30 seconds:

| | CPU | GPU render | USS |
|---|---:|---:|---:|
| Version 5 at rest | 0.085 % | 0 | 17.9 MiB |
| Version 6 at rest | 0.089 % | 0 | 17.8 MiB |
| Version 6 in Game Mode | 0.000 % | 0 | 17.9 MiB |
| Version 5, a shape change every 60 ms | 0.55 % | 0.18 % | 18.9 MiB |
| Version 6, the same | 0.60 % | 0.18 % | 18.6 MiB |

**On the physical 144 Hz panel** version 5 ran for its first session with `late=0`
after 9111 frames and one failed commit. The cost of a DRM commit at rest,
latency, PSR, a real game and direct scanout are still unmeasured there.
`lilithctl debug` shows `drawn`, `late`, `cursor_commits` and `commit_failures`.
