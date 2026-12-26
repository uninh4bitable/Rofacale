# Lilith session

Lilith (https://github.com/ohto121/lilith) is a dwl-based Wayland compositor with an infinite
canvas: zoom, pan with inertia, snapping, floating windows and its own animations. This repo runs
Birthday on it in the raster look of the reference rice (ceapeapea/lilith-dotfiles). Together
they are Rofacale, the only graphical session: Hyprland is no longer used or installed (D34). Why it
is built this way: `docs/DECISIONS.md` D15–D17, D34.

## Pieces

| Piece | Where | Notes |
|---|---|---|
| Compositor | `compositor/lilith/` → `~/.local/opt/lilith/bin/lilith` | upstream at the commit in `upstream.env` + the patch series + our `config.h` |
| Patches | `compositor/lilith/patches/*.patch` | control socket and state stream; runtime palette and wallpaper; monitor-rule modes; separate natural scrolling; focus by title; runtime animation switch; new windows open centred; zoom on outputs without a fixed mode; `debug` dump of window internals; resizes respect the window's minimum size; the keyboard returns to the window when a panel closes; popups at zoom no longer crash; canvas camera (query, animated goto, events); virtual input devices advertise seat capabilities; the pointer is refreshed when a layer moves or resizes under it |
| Stack | `scripts/lilith/build.sh deps` | wlroots 0.19 and fcft in the same prefix (rpath, nothing in `/usr`) |
| Control CLI | `native/lilithctl` (Rust) | `lilithctl state`, `focus`, `place`, `dpms`, `wallpaper`, `realwall`, `animations`, `camera`… (`lilithctl --help`) |
| Session | `config/lilith/session.sh`, `startup.sh` | environment, GPU selection, systemd user units, autostart |
| Shell | `native/birthday-shell`, `config/birthday/shell` | `host.rs` (socket) |
| Terminal | `config/ghostty/` | Ghostty (D75): Gallant Raster Term 13, the guts of Birthday around the text (`guts.glsl` finds them, `flesh.glsl` prints them), colours and inks written by the shell (`colors.ghostty`, `worn.glsl`) |
| Browser | `config/zen/`, `scripts/zen/` | Theme of Zen (D98): the flesh of the terminal around the page, the sidebar and the address. `scripts/zen/install.sh` puts it into the profile, `scripts/zen/build.sh` builds it anew |
| Portals | `config/xdg-desktop-portal/lilith-portals.conf` | gtk, wlr for screenshots/screencast |
| Night Light | `native/birthday-display` | wlr-gamma-control (warmth and brightness) |

## Build and install (no root)

```bash
scripts/lilith/build.sh all          # deps + lilith + Gallant font, into ~/.local/opt/lilith
make native && make native-install APPLY=1   # lilithctl, birthday-idle and birthday-display
./deploy.sh --apply -c lilith -c ghostty -c birthday
```

`scripts/lilith/build.sh rollback` puts the previous compositor back together with the wlroots it was
built for: patched wlroots changes its ABI, so one without the other crashes. Build dependencies are
in `packages/packages.tsv` (section "Lilith session"); `xdg-desktop-portal-wlr` is needed for
screenshots and screen sharing in other apps.

## Start Lilith

From a text console (Ctrl+Alt+F3, log in):

```bash
~/.config/lilith/session.sh
```

From the display manager: install the session entry and its launcher once (needs root):

```bash
sudo install -m755 compositor/lilith/birthday-session /usr/local/bin/
sudo install -m644 compositor/lilith/birthday.desktop /usr/share/wayland-sessions/
```

The entry's `Exec` must stay a plain path: SDDM runs it through an unquoted `exec $@`, so a
`sh -c '…'` line is split into literal words and the session dies at once (back to the
greeter). Each start is logged to `~/.local/state/lilith/session.log` (the previous one in
`session.log.old`); look there first when the session does not come up.

and pick "Lilith (Birthday)" at the login screen. The shell, notifications, idle, clipboard,
polkit, input method and wallpaper start from `startup.sh`; the shared systemd user units
(`birthday`, `birthday-display`, `birthday-idle`) are started for this session and stopped with it.

## NVIDIA power (optional, needs root)

The panel is on the Intel GPU; the GTX 1650 only drives the HDMI port. While nothing is plugged
there, `session.sh` limits EGL to Mesa (`__EGL_VENDOR_LIBRARY_FILENAMES`), so neither Lilith nor
EGL apps open the NVIDIA driver; Vulkan games, VA-API and `prime-run` (GLX) still use the dGPU,
and an EGL app can with `env -u __EGL_VENDOR_LIBRARY_FILENAMES prime-run app`. Two system pieces
also hold it awake (measured: P8, 4.7 W, while idle) and need root once:

```bash
sudo install -m644 compositor/lilith/system/nvidia-rtd3.conf /etc/modprobe.d/
sudo install -m644 compositor/lilith/system/20-igpu-only.conf /etc/X11/xorg.conf.d/
sudo install -m644 compositor/lilith/system/61-nvidia-device-nodes.rules /etc/udev/rules.d/
sudo install -m644 compositor/lilith/system/80-nvidia-runtime-pm.rules /etc/udev/rules.d/
sudo mkinitcpio -P    # nvidia is in the initramfs; then reboot
```

- `61-nvidia-device-nodes.rules` is required with `20-igpu-only.conf`: without the NVIDIA X
  driver nothing creates `/dev/nvidia0`, `nvidiactl` and `nvidia-modeset` at boot, and Steam
  games and Flatpaks (sandboxed, cannot create them) silently lose the dGPU until some host
  program happens to. Symptom (2026-12-12/13): CS2 on the iGPU at ~5 fps, desktop stutter,
  i915 GPU hang -> `VK_ERROR_DEVICE_LOST`. Check after boot: `ls /dev/nvidia0 /dev/nvidia-modeset`.
- `80-nvidia-runtime-pm.rules`: RTD3 only acts once runtime PM is allowed (`power/control` =
  `auto`); the official packages leave it `on`. Tested 2026-12-14 by writing `auto` by hand:
  suspended at idle, woke for a Vulkan client in the Steam Runtime, suspended again ~25 s after.

- `nvidia-rtd3.conf`: runtime D3 is off by default on Turing ("Runtime D3 status: Disabled by
  default" in `/proc/driver/nvidia/gpus/*/power`).
- `20-igpu-only.conf`: SDDM's X server stays up for the whole session and loaded the NVIDIA
  driver as an extra GPU. If the login screen stays black:
  Ctrl+Alt+F3, log in, `sudo rm /etc/X11/xorg.conf.d/20-igpu-only.conf`, `sudo systemctl restart sddm`.

Check: `cat /sys/bus/pci/devices/0000:01:00.0/power/runtime_status` reads `suspended` a few
seconds after the session starts with nothing on HDMI. Verified 2026-12-12 after installing both files and
rebooting: "Runtime D3 status: Enabled (fine-grained)", `suspended` in every sample, no process
holding the dGPU (SDDM's Xorg included), 0 W (it was 4.2-4.7 W). Plugging a monitor in needs a new Lilith
login (the DRM device list is chosen at start).

## Keys (Super = mod)

| Keys | Action |
|---|---|
| Super+X, Super+B | Ghostty, Zen Browser |
| Right drag on empty canvas | Spawn Region for Super+B, Super+X, Super+N, Super+T or Super+M. Escape cancels |
| Super+R, Super+Space | launcher |
| Super+D | launch, recall or toggle the program of `LILITH_SPECIAL` above the canvas; reserved for Discord Phoenix (D73), nothing until then |
| Super+Ctrl+D | send the selected special window to the canvas |
| Super+W | wallpaper picker; its settings while Real Wall is on |
| Super+M | TIDAL (`tidal-player`), focused or started |
| Super+Z / U / V / Y / S / I / E / P, Super + number pad `-` | music, volume, clipboard, AI, screenshots, WiFi, Bluetooth, power, notifications |
| Super+C, Super+, | calendar, settings |
| Super+Shift+D / V / F | desk clock, audio visualizer (cava), system info (fastfetch) |
| Super+G | Game Mode (also turns Lilith's animations off) |
| Super + number pad / * - . | Night Light, performance mode, notifications, screen recorder |
| Super+Q, Super+F | close, fullscreen |
| Super+Tab, Super+O | next window (centred), centre on focused window |
| Super+hjkl / arrows | focus by direction; from the middle of the view when the window with the focus is not in it (0067) |
| Super+=/-, scroll on empty canvas | zoom |
| Super+Shift+Z, Super+Home | zoom to fit all windows, canvas home |
| drag on empty canvas, Super+Shift+arrows | pan (with inertia) |
| Super+drag a window, Super+Ctrl+drag | move it, pushing what is in its way (D23); move it over the others |
| Print, Shift+Print, Ctrl+Print | screen, region, screenshot menu |
| Super+Ctrl+Z, Super+Ctrl+Shift+Z | undo and redo the last window move ([CHRONOS.md](CHRONOS.md)) |
| Super+Alt+G / U / F | group, ungroup, fold windows ([NEXUS.md](NEXUS.md)) |
| Super+A, Super+Shift+A, Super+Ctrl+A | a limb of flesh binds two windows; it hauls the other one here and back; the view follows it ([TETHERS.md](TETHERS.md)) |
| Super+Alt+W | one end of a wormhole at the pointer, then the other ([WORMHOLES.md](WORMHOLES.md)) |
| Super+Shift+1…9, Super+1…9 | a black hole takes the window away to that place, and gives back what is there, at the pointer ([ABYSS.md](ABYSS.md)) |
| Super+0, Super+Shift+0 | the pupil of the eye becomes that hole, with everything stored around it, to bring one |
| Super+Escape | save `lilithctl debug` + state + a screenshot to `~/.local/state/lilith/debug-*` |

### A window above the canvas

`LILITH_SPECIAL="APPID [COMMAND]"` in the environment of the compositor (`config/lilith/session.sh`) names one program by its
app id or X11 class. None is set since Equibop was removed (D73). Super+D starts or toggles it on the active output. The real window stays mapped when
hidden. Super+drag moves it and Super+right drag resizes it in viewport pixels. While the
overlay owns input, clicks outside it do not pass through to the game. Finish a drag before
switching. A game that keeps an explicit X server grab must release it before another X
window can receive clicks.

Super+Ctrl+D sends the selected special window to the canvas.
Super+D brings it back. Super+M focuses or starts TIDAL, Super+T Telegram. With a Spawn Region, it
opens it inside the selection or moves the existing window there (0042).

Patch 0037 reports the window in `lilithctl state` under `special` with `special_visible`.
Only canvas windows belong to `clients`. `lilithctl debug` shows pending toggles, effects
and glide activity. Super+D plays the same open and close effect as any
window (0043, 0059), driven by `windowglitch`, `openduration` and `closeduration`; the client is
only hidden while the snapshot plays and is never unmapped. Game Mode already uses
`lilithctl animations off`. `lilithctl animations 0.5` makes them all twice as fast (0.01 to 10; the shell sends it
for `animations.speed`).

### Cursor

Patch 0044 draws Birthday Parasite (D45): `cursor_flesh.h` holds the sprites and the
metamorphosis, `cursor_theme.h` the 24 fps clock, the client requests and the grabs.
`cursor_commit()` in `rendermon` submits the frame on screen again when only the cursor
moved or changed, whatever the theme. `lilithctl reload-cursor` takes a new palette, and new
sprites when the published pack is another file.
`lilithctl debug` reports the shape, `cycle` (the clock), `drawn`, `late` and
`cursor_commits`. See [PARASITE.md](PARASITE.md).

### Real Wall

Patch 0045 links `native/real-wall` and shows it instead of the wallpaper (D47). It draws through
the painter that `compositor/wlroots/patches/0002` adds, so wlroots is built before Lilith. See
[REAL_WALL.md](REAL_WALL.md).

### Windows are born out of the bar, and it devours them

Patch 0059 (D72) replaces the bands of 0038 to 0043. A closing window convulses. Guts shoot up out of the bar, get a hold of it, and
it rips into a few large pieces with the program still on them and sinews between them. The pieces are flesh: muscles run through
them, they are drawn out, sucked in, and run down the guts as lumps. In the wounds one sees text writhe. It comes loose line by line
as worms, and every one of them ends in a mouth: none gets away (0065). Rows tear aside throughout.

Opening is a birth with a motion of its own (0066, D85; `asc_birth`). Guts shoot out of the bar with lumps rising in them, and each mouth throws
up its pieces one after the other, crumpled up. They unfold, go too far, are hauled back and sewn together. Then a heart sets in, the window
breathes and hangs in the mouths, and jerks when they let go. A window that is closed before that goes back down the same throats.

The motion of the window is simulated, once per transition and before its clock starts: a net of 6 x 6 masses and springs for each
piece, bonds between the pieces that snap or, at a birth, catch, and where the guts have to be for that (`asc_simulate`, `asc_birth`). The result is small textures of
where every knot is when; a frame looks it up.

The guts themselves are alive (0065, D80; `asc_writhe`, up to 0.2 ms of CPU a frame with all that follows): ropes in depth that pull
themselves to those places with muscles, have weight, keep their volume and so get thin when they are drawn out, and push each other
aside. What they swallow or bear goes through them as a lump that is heavy and wants room, and a mouth feels each piece: it is pulled down, or
kicks back and spills. A depth buffer decides which lies over which. Slime runs off them, stretches between them, snaps and falls (`asc_drip`), and
maggots crawl on them.

They grow out of the bar, and the bar does not move with the canvas. Closing a window often moves the focus, and with it the canvas,
so `asc_place` (and `placed()` in the shaders) says for every place whom it follows: at the bar the bar, far from it the canvas, and
what the guts have got hold of is hauled in wherever the canvas goes. `asc_reach` therefore gives the damage on the output.

The hand is felt as well (0062, D77). Everything lies in a skin over the output (`asc_stir`): 48 x 27 knots
on springs, 0.025 ms a frame. The pointer drags it along, the canvas and a moved window leave it behind, and it is never quite still. The thin
guts turn to the pointer. A window tears open where the pointer is, and a closing one is bitten there first; if the pointer is not
on it, somewhere else. At both ends the skin is flat, so the last frame is the window to the pixel.

Three programs of the GPU draw it, and Mesa takes 18 ms to have them ready, also from its cache. A window would hold up the compositor for that,
and the pointer with it. So all windows share them, and `windowfx_warm` makes them one by one as soon as a window is about to come or go: at a
launch key, at Super+Q, at the first commit of a window. `windowfx_sweep` deletes them with the rest.

The guts come from the middle of the layer surface `birthday-bar`, or of the lower edge on a monitor without one, and pass under it.
They are printed as it is, with its letters, light and colours: `asc_skin` and `asc_dye` follow `skin()` in `body.rs` and `palette()` in
`theme.rs`, so a change there belongs here too, and in `config/ghostty/guts.glsl`, the flesh of the terminal. On a light ground (a light
theme, or an inverted wall) they are not the bar's print but raw meat lit from above (`asc_day`), the same as the tethers. The bar takes part. When a transition starts, subscribers of the socket get
`{"event":"window","output","opens","seconds","size","x"}` (`size`: its share of the screen; `x`: where its middle is, from -1 at the left edge
to 1), and the shell cramps, heaves and gulps along, dragged to that side (`Body::labour`). `{"event":"launch","output"}` says that a program
was started: the bar carries it until its window is there (`Body::expect`). The eye of Real Wall flinches at both, unless it has a black hole out. A hidden bar wells up for both and sinks again.

All other letters are the terminal's, at its size and on its grid, so what comes off a terminal are its own characters.
`windowglitchfont` and `windowglitchgrid` say which font and what margin: keep them as in `config/ghostty/config.ghostty`
(there the padding is in points: 41 is 54 pixels, which `PAD` in both of its shaders says too).

`src/window_ascii.h` owns the look and the motion and needs only GL; `src/window_glitch.h` takes the picture of the window
and gives the transition its node, its clock, its letters and its damage. It is five instanced draw calls through the painter
of `compositor/wlroots/patches/0002`: some 6,000 characters for a terminal, 26,000 for a window of the whole screen. Past
250,000 on their way at once, whatever else opens or closes does so without a transition (D96).

The window under the characters is live: it gets its frame callbacks and its picture is taken again when it draws. The
keyboard is its own from the start. The place of a closing window absorbs clicks for its first 370 ms. A window closed
while it opens is swallowed again from where its pieces are. One that takes another size meanwhile is laid out
anew, and its guts go on from where they are (0069, D89). Dialogs have it too (0078, D96); popups and fullscreen windows skip it.
The colours are those of the palette, also after `lilithctl reload-colors`.

Edit `compositor/lilith/config/config_animation.h` and rebuild Lilith to change the defaults.

| Setting | Default | Effect |
|---|---|---|
| `windowglitch` | 1 | Set to 0 to disable main window effects |
| `openduration` | 1.250 | Seconds until an opening window is still; it can be read after half of that |
| `closeduration` | 1.300 | Seconds until a closed window is gone |
| `windowglitchfont` | Gallant Raster Term, 13 pt | The letters; the size too decides the grid |
| `windowglitchgrid` | 54, 54 | Where the text of a terminal begins inside its border |
| `borderless` | `com.mitchellh.ghostty`, `dev.tgt.Telegram`, `dev.tidal.Player`, `zen-beta` | App ids of windows that draw their own edge and get no border |

Game Mode stops both effects immediately through `lilithctl animations off`. Switching back
on enables future transitions. `lilithctl debug` reports the transitions, their scene nodes and
their characters (`characters`) under `windowfx`, and how many `programs` are ready. All are zero after the last transition,
the programs after the first sweep.
Mesa keeps freed textures for reuse and by itself would hold them until something else goes. So 2.1 and 4.2 seconds after the last
transition `windowfx_sweep` makes it let go. After that nothing runs, and only the 94 letters stay in memory, 15 KB.

### Placement

A new window opens around the pointer, all of it in view, at any zoom (0062, D77; `spawnatcursor` in `config_appearance.h`, 0 for the middle
of the view). In a corner it is as near as it gets. Windows below it make room as before. What has a place of its own keeps it: a drawn region, `lilithctl
place`, dialogs (in the middle), full screen, windows out of the black hole. While a program holds the pointer, as games do, the middle is taken.

Patch 0040 restores the native rectangle on demand. Press a launcher, keep Super held
and right-drag on empty canvas. Releasing the button launches once. Without a gesture,
releasing Super launches normally. You can draw first and then press a launcher.
A short click opens nothing. Escape cancels the selection. The outline includes borders.
Client size constraints can adjust the result. A region stays in world coordinates across
camera moves. In `config_keys.h`, use `spawnapp` for direct launches and `raiseapp` with
`RAISE` for applications that reuse a window by app ID.

Unrelated clients keep their normal placement. A launcher
that delegates to another process must pass its activation token or startup ID when
the new window belongs to a different process session. The ticket expires after 30 s.
The IPC `place` command still targets the next window. Normal collision rules apply.

## One canvas

Ordinary windows live on one canvas for each output (D18). There are no tags (D93).

- **Camera.** The camera of an output is the canvas point under its centre, in canvas pixels
  (x right, y down; Super+Home is `[x0 y0]`), plus the zoom. `lilithctl camera` prints it;
  `lilithctl camera-goto X Y ZOOM` flies there with Lilith's own pan and zoom curves (instant
  with animations off, e.g. Game Mode). Subscribers of the socket get
  `{"event":"camera","output","x","y","zoom","moving"}` at most ~30 times a second while it
  moves and one exact event when it stops.
- **Travelling and fullscreen.** With patch 0034, `camera-goto` to or from
  fullscreen on the selected output picks the window under the destination centre in focus
  order. A game left behind stays natively fullscreen with its scene hidden. Arrows and
  Super+Tab can bring it back (D24).
- **A monitor goes.** Its windows move to one that stays, lie there around the middle of the view as they lay before, and
  the focus stays. When it returns they go back to their places on its canvas. What a hand, a group, a wormhole or an
  undo has put elsewhere meanwhile stays there (D94).

## Colour

One palette for everything (D16). On a wallpaper change matugen gives the hue; the shell builds
the raster ramp from it and exports it: Lilith's borders (`~/.config/lilith/palette`,
reloaded live), Ghostty (`~/.config/ghostty/colors.ghostty` and `worn.glsl`, reread on SIGUSR2), Zen (`chrome/birthday/` in its profile, read when it starts), cava (`~/.config/cava/raster.conf`,
reloaded live), GTK/Qt, and the wallpaper itself, rendered as ASCII art on Lilith's
canvas so it keeps the zoom/pan parallax. Nothing restarts.

How the three settings that used to fight the dynamic palette behave in raster:

- **Crimson Red**: a red wallpaper keeps selecting the crimson palette; raster takes its hue
  (0.994) at full chroma, which is the reference's colour. Any other wallpaper gives its own hue on
  the same lightness ramp.
- **Grey wallpapers** go neutral. Matugen always proposes a coloured primary, so
  `wallpaper-palette.py` also records how colourful the picture really is (mean saturation of
  its lit pixels, `wallpaper colourfulness=0.049` in `wallp/shell-palette`). Below ~0.05 the
  ramp loses its tint and text and accent lift toward light grey, as in the VXWM captures;
  from ~0.44 up the hue is kept in full. A cache without the figure changes nothing.
- **Power profile** (bar button and its panel): drawn from the theme's accent and text colours;
  the selector is a solid block in the accent instead of the liquid, and follows the hue too.
- **Night Light**: on Lilith `birthday-display` uses wlr-gamma-control ramps, below the palette:
  it warms the whole output and never rewrites theme colours, so it cannot fight them.

## Wallpapers

The reference wallpaper is ASCII art: rows of characters whose ink follows the picture. Both
kinds of wallpaper get that look in raster, about 104 text rows on any output.

- Stills: shown by Lilith itself (stb_image, GPU texture, zoom/pan parallax). In raster they are
  rendered once per wallpaper, palette and output size into `~/.cache/birthday/wallp/raster.png`
  (Gallant glyphs, ImageMagick + Python, about 0.3–0.4 s on 1080p; cached after that).
- Videos and GIFs: mpvpaper, plus a one-pass GLSL shader
  (`assets/shaders/raster-wallpaper.glsl`) drawing the same ASCII rows with built-in 4x6 glyphs.
  A palette change updates its parameters over mpv's IPC without a restart. Decoding uses VA-API
  on the Intel GPU (`hwdec=vaapi-copy`), so a video wallpaper does not wake the NVIDIA GPU.
- ASCII off (Settings ▸ Wallpaper): stills are `wallp/picture.png`, resized to the output, and with
  **Match theme colours** recoloured on a smooth ramp of theme tones (OKLab, 16-bit): Paper from
  the paper to its ink, as the ASCII, the others from the ground through their deep and middle tones to the
  brightest of accent and text. Videos play untouched or through `assets/shaders/tint-wallpaper.glsl`, the same ramp.
- Pause: the shell's WallpaperPlayback pauses mpv while a window is fullscreen (or one of the
  apps chosen in settings is open) and in Game Mode; it reads the
  windows from the compositor's socket. mpv presents at the video's own frame rate and draws
  nothing while paused.
- Colour from representative frames: a video's palette comes from five frames spread over its
  length (10 %, 30 % … 90 %), side by side, instead of the first frame alone, which is often a
  fade or a title. The frames are taken in parallel with the bridge frame, so the switch is not
  slower (0.46 s for a 6 s 1080p clip, 0.99 s for a GIF, both under the bridge frame's time).
- A video wallpaper sits on the background layer, below the canvas: it does not follow zoom/pan.

## Measuring

`scripts/lilith/session-bench.sh -d 60 -l NAME -o local/bench-NAME.json` inside the session, idle, with the same apps open: processor and memory of the
shell, the compositor and the whole session. `-r PID` limits the sample to one process tree (the headless sandbox). For more than a look: [Sentinel](SENTINEL.md).

## Development sandbox

`scripts/lilith/sandbox.sh start --shell config/birthday/shell` runs a headless Lilith with
its own `XDG_CONFIG_HOME`, `XDG_CACHE_HOME`, `XDG_DATA_HOME` and D-Bus, beside the live desktop;
`run CMD…`, `shot FILE.png`, `stop`. Nothing it does reaches the real configuration.
`SANDBOX_OUTPUTS=2` adds a second 1920x1080 output to the right of the first.

Regression suites (`PREFIX` holds the `bin/lilith` under test): `test-inertia.sh`,
`test-physics.sh PREFIX [SCENARIO…]`, `test-canvas.sh PREFIX`, `test-focus-dir.sh PREFIX`, `test-fullscreen.sh PREFIX`,
`test-pointer-routing.sh PREFIX` (which X11 window receives each press and where, with tooltips,
X drags and edge fits; D25, D26). Run `test-window-glitch.sh PREFIX` for a live palette
reload, overlapping transitions, cancellation and input tests. `test-window-cycles.sh PREFIX 20`
exercises 2,000 short-lived Wayland clients and reports idle and driver counters.
Use `test-window-ascii.sh TREE` on a patched Lilith tree for the characters alone (exact ends, damage, letters read),
`test-cursor-plane.sh` on the wlroots that `build.sh` left built (neither needs a display).
Run `test-spawn-pointer.sh PREFIX` for where windows open, and `test-spawn-region.sh PREFIX` for both gesture orders, reprojection, unrelated maps,
size limits and real Wayland and X11 input. Set `REGION_EXPIRY_TEST=1` to repeat 1,000
draws and wait for expiry after a failed launch.
`test-lifetimes.sh PREFIX` covers what outlives a window or an output: windows hidden or killed with an inhibitor or a
decoration, and outputs that are switched off or pulled out and come back, also while the session is locked (D90).
Their Wayland and X11 test clients live in `tests/lilith/clients` (Rust, locked dependencies)
and `scripts/lilith/test-clients.sh` builds them offline on first use.

## Known limits

- No blur, by design and because Lilith has none.
- No foreign-toplevel protocol: the shell's window list comes from Lilith's socket instead.
- Night Light on Lilith is gamma-based: temperature and brightness work; saturation (a CTM
  feature) does not.
- A still's characters are in the image, so at deep zoom they scale with it.
- Screen sharing and portal screenshots in other apps need `xdg-desktop-portal-wlr`.
  Patch 0028 enables `ext-image-copy-capture-v1` for monitors. With only legacy screencopy,
  [portal 0.8.4 can freeze after one frame](https://github.com/emersion/xdg-desktop-portal-wlr/pull/399).
  To test, share an animated window on the monitor and check for motion on the receiving end.
  A successful portal session or a static preview alone cannot verify continuous capture.
  Checked 2026-12-13 in the sandbox (GPU renderer, portal-wlr 0.8.4, a private PipeWire and
  WirePlumber with no device monitors): a ScreenCast session on +32 streamed 299 frames in
  about 6 s while a window was dragged; the same build without 0028's two managers streamed
  exactly 1. Under the pixman renderer portal-wlr refuses legacy screencopy outright.
- Fixed (2026-12-12): the compositor crashed (SIGSEGV in `popup_zoom_commit`) when a window's
  menu or tooltip was closed while zoomed in or out: Lilith freed its record of the popup only
  with the popup's surface, which a client (Zen) may keep. Patch 0010; reproduced
  deterministically in the sandbox with a minimal client, fixed binary survives.
- Fixed (2026-12-12): after closing a shell panel (wallpaper picker, launcher…) the keyboard
  stayed on the always-mapped bar, so terminals stopped taking input while the mouse still
  worked in other windows. Lilith only gave the keyboard back when a layer unmapped; patch 0009
  also does it when a layer stops asking for the keyboard.
- Fixed (2026-12-12): Lilith let a drag shrink a window below its declared minimum (at any
  zoom). Zen (minimum 500x495) then drew at its minimum, spilling out of a 186x214 frame, and
  looked frozen. Patch 0008 clamps every resize to the minimum. Super+Escape still saves a
  `lilithctl debug` dump if a window ever stops repainting again.
- Verified on the real panel (2026-12-12): gamma Night Light on eDP-1 (2000 K hold and release
  through `birthday-display`).
- Fixed (2026-12-23): `Atomic commit failed: Device or resource busy`, thousands in a session. With the
  pointer hidden (typing, a film) wlroots disabled the cursor plane again in every commit, and the
  kernel calls such a plane done only 1–220 µs after the event of the frame. Whoever answers that event at once is
  refused: 4 % of our frames come that early. The frame was drawn a second time, not lost. wlroots
  patch 0011, D71; `test-cursor-plane.sh`. One refusal is still possible when the pointer comes back
  one frame after it went.
