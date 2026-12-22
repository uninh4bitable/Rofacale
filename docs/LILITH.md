# Lilith session

Lilith (https://github.com/ohto121/lilith) is a dwl-based Wayland compositor with an infinite
canvas: zoom, pan with inertia, snapping, floating windows and its own animations. This repo runs
Mugen Shell on it in the raster look of the reference rice (ceapeapea/lilith-dotfiles). Together
they are LitMugen, the only graphical session: Hyprland is no longer used or installed (D34). Why it
is built this way: `docs/DECISIONS.md` D15–D17, D34.

## Pieces

| Piece | Where | Notes |
|---|---|---|
| Compositor | `compositor/lilith/` → `~/.local/opt/lilith/bin/lilith` | upstream at the commit in `upstream.env` + the patch series + our `config.h` |
| Patches | `compositor/lilith/patches/*.patch` | control socket and state stream; runtime palette and wallpaper; monitor-rule modes; separate natural scrolling; focus by title; runtime animation switch; new windows open centred; zoom on outputs without a fixed mode; `debug` dump of window internals; resizes respect the window's minimum size; the keyboard returns to the window when a panel closes; popups at zoom no longer crash; canvas camera (query, animated goto, events) for bookmarks; virtual input devices advertise seat capabilities; bookmark changes broadcast to subscribers; the pointer is refreshed when a layer moves or resizes under it |
| Stack | `scripts/lilith/build.sh deps` | wlroots 0.19, fcft, foot in the same prefix (rpath, nothing in `/usr`) |
| Control CLI | `native/lilithctl` (Rust) | `lilithctl state`, `focus`, `place`, `dpms`, `wallpaper`, `realwall`, `animations`, `camera`, `mark`… (`lilithctl --help`) |
| Session | `config/lilith/session.sh`, `startup.sh` | environment, GPU selection, systemd user units, autostart |
| Shell | same `config/quickshell/mugen-shell` | `lib/Lilith.qml` (socket), `lib/Style.qml` (raster/glass) |
| Terminal | `config/foot/foot.ini` + `colors.ini` | Gallant Raster Term 13, colours written by the shell |
| Portals | `config/xdg-desktop-portal/lilith-portals.conf` | gtk, wlr for screenshots/screencast |
| Night Light | `native/mugen-display` | wlr-gamma-control (warmth and brightness) |

## Build and install (no root)

```bash
scripts/lilith/build.sh all          # deps + lilith + Gallant font, into ~/.local/opt/lilith
make native && make native-install APPLY=1   # lilithctl, mugen-idle and mugen-display
./deploy.sh --apply -c lilith -c foot -c mugen-shell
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
sudo install -m755 compositor/lilith/lilith-mugen-session /usr/local/bin/
sudo install -m644 compositor/lilith/lilith-mugen.desktop /usr/share/wayland-sessions/
```

The entry's `Exec` must stay a plain path: SDDM runs it through an unquoted `exec $@`, so a
`sh -c '…'` line is split into literal words and the session dies at once (back to the
greeter). Each start is logged to `~/.local/state/lilith/session.log` (the previous one in
`session.log.old`); look there first when the session does not come up.

and pick "Lilith (Mugen)" at the login screen. The shell, notifications, idle, clipboard,
polkit, input method and wallpaper start from `startup.sh`; the shared systemd user units
(`mugen-shell`, `mugen-display`, `mugen-idle`) are started for this session and stopped with it.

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
holding the dGPU (SDDM's Xorg included), 0 W (`bench-lilith-real-dgpu-off.json`; it was 4.2-4.7 W). Plugging a monitor in needs a new Lilith
login (the DRM device list is chosen at start).

## Removing Hyprland

`scripts/lilith/purge-hyprland.sh` (dry run unless `--apply`; run from LitMugen or a TTY):

1. `scripts/lilith/purge-hyprland.sh user --apply` moves Hyprland-only configs, units, caches and
   matugen's `hyprctl reload` hook to `~/.local/state/litmugen-migration/<id>/user`. `hypridle.conf`
   is left alone for users migrating their timers to [Mugen Idle](PULSE.md#lock-first).
2. Build the filtered packages (as above, `install.sh` step 4, or `build_lilith_packages`), then
   `sudo scripts/lilith/purge-hyprland.sh system --apply <mugen-shell-0.1.0-1.2-any.pkg.tar.zst>`.
   It backs up to `/var/backups/litmugen-migration/<id>`, installs the package (PAM file and units
   kept, Hyprland session dropped), marks every package the desktop declares or the user-prefix
   binaries load as explicit, and removes `hyprland xdg-desktop-portal-hyprland awww hyprshade` with
   their orphaned dependencies. It refuses if that would reach a pinned package (Xwayland, seatd…).

The system phase also runs under `pkexec` (polkit password dialog) instead of `sudo`. Each phase prints its `rollback-user` / `rollback-system` command. The session uses hyprpolkitagent for polkit and mugen-idle for idle timers.

## Keys (Super = mod)

| Keys | Action |
|---|---|
| Super+Return | foot |
| Right drag on empty canvas | Spawn Region for Super+Q, Super+Return, Super+N or Super+Z. Escape cancels |
| Super+R, Super+Space | launcher |
| Super+D | launch, recall or toggle Equibop above the canvas |
| Super+Shift+1 | send selected special Equibop to the canvas, otherwise save bookmark 1 |
| Super+W | wallpaper picker; nothing while Real Wall is on |
| Super+M / U / V / T / Y / S / I / E / P | music, volume, clipboard, notifications, AI, screenshots, WiFi, Bluetooth, power |
| Super+C, Super+, | calendar, settings |
| Super+Shift+D / V / F | desk clock, audio visualizer (cava), system info (fastfetch) |
| Super+G | Game Mode (also turns Lilith's animations off) |
| Super+Backspace, Super+F | close, fullscreen |
| Super+Tab, Super+O | next window (centred), centre on focused window |
| Super+hjkl / arrows | focus by direction |
| Super+=/-, scroll on empty canvas | zoom |
| Super+Shift+Z, Super+Home | zoom to fit all windows, canvas home |
| drag on empty canvas, Super+Shift+arrows | pan (with inertia) |
| Super+drag a window, Super+Ctrl+drag | move it, pushing what is in its way (D23); move it over the others |
| Super+1…9 / Super+Shift+1…9 / Super+Ctrl+1…9 | go to / save / delete canvas bookmark N |
| Print, Shift+Print, Ctrl+Print | screen, region, screenshot menu |
| Super+Ctrl+Z, Super+Ctrl+Shift+Z | undo and redo the last window move ([CHRONOS.md](CHRONOS.md)) |
| Super+Alt+G / U / F, hold Super+Alt+1…9 | group, ungroup, fold windows; look at a bookmark while held ([NEXUS.md](NEXUS.md)) |
| Super+Alt+W | one end of a wormhole at the pointer, then the other ([WORMHOLES.md](WORMHOLES.md)) |
| Super+Alt+Y / N / M | accept, dismiss or mute an offer of [Instinct](INSTINCT.md) (off by default) |
| `lilithctl gravity on` | outlines of where windows will go while dragging ([GRAVITY.md](GRAVITY.md)) |
| `lilithctl morphosis on` | cards instead of unreadable windows when zoomed out ([MORPHOSIS.md](MORPHOSIS.md)) |
| Super+Escape | save `lilithctl debug` + state + a screenshot to `~/.local/state/lilith/debug-*` |

### Equibop

Super+D starts or toggles Equibop on the active output. The real window stays mapped when
hidden. Super+drag moves it and Super+right drag resizes it in viewport pixels. While the
overlay owns input, clicks outside it do not pass through to the game. Finish a drag before
switching. A game that keeps an explicit X server grab must release it before another X
window can receive clicks.

Super+Shift+1 sends the selected Equibop window to the canvas. Otherwise it saves bookmark 1.
Super+D brings it back. Super+Z focuses or starts SONE. With a Spawn Region, it
opens SONE inside the selection or moves the existing window there (0042).

Patch 0037 reports the window in `lilithctl state` under `special` with `special_visible`.
Only canvas windows belong to `clients`. `lilithctl debug` shows pending toggles, effects
and glide activity. Super+D plays the same Cyberpsychosis open and close effect as any
window (0043), driven by `windowglitch`, `openduration` and `closeduration`; the client is
only hidden while the snapshot plays and is never unmapped. Game Mode already uses
`lilithctl animations off`.

### Cursor

Patch 0044 draws Mugen Parasite (D45): `cursor_flesh.h` holds the sprites and the
metamorphosis, `cursor_theme.h` the 24 fps clock, the client requests and the grabs.
`cursor_commit()` in `rendermon` submits the frame on screen again when only the cursor
moved or changed, whatever the theme. `lilithctl reload-cursor` takes a new palette, and new
sprites when the published pack is another file.
`lilithctl debug` reports the shape, `cycle` (the clock), `drawn`, `late` and
`cursor_commits`. See [MUGEN_PARASITE.md](MUGEN_PARASITE.md).

### Real Wall

Patch 0045 links `native/real-wall` and shows it instead of the wallpaper (D47). It draws through
the painter that `compositor/wlroots/patches/0002` adds, so wlroots is built before Lilith. See
[REAL_WALL.md](REAL_WALL.md).

### Window reconstruction and disintegration

Patch 0041 keeps the window plane fixed. Its 21 irregular rows split the actual buffers
and borders on shared boundaries. Individual samples slip across columns or scanlines.
Opening uses an initial tear and two staggered corrections. Closing counter-shears the
content, scatters it along both axes and cuts it away from alternating edges. Only thin
echoes stretch. The canvas camera still controls zoom. The 256-node limit from 0039 applies.
On opening, a click on a band within the window settles it first and uses the real surface.
Closing fragments absorb clicks until they disappear. Popups, transient dialogs, fullscreen
and the special layer skip this effect. All added colour comes from the current `accent`
slot, including after `lilithctl reload-colors`. The client's own colours stay intact.

Edit `compositor/lilith/config/config_animation.h` and rebuild Lilith to change the defaults.

| Setting | Default | Effect |
|---|---|---|
| `windowglitch` | 1 | Set to 0 to disable main window effects |
| `openduration` | 0.320 | Reconstruction time in seconds |
| `closeduration` | 0.370 | Disintegration time in seconds |
| `windowglitchintensity` | 1.0 | Displacement, cropping and accent strength from 0 to 1.6 |

Game Mode stops both effects immediately through `lilithctl animations off`. Switching back
on enables future transitions. `lilithctl debug` reports the current animation and scene
node counts under `windowfx`. They should all return to zero after the last transition.

### Placement

Patch 0040 restores the native rectangle on demand. Press a launcher, keep Super held
and right-drag on empty canvas. Releasing the button launches once. Without a gesture,
releasing Super launches normally. You can draw first and then press a launcher.
A short click opens nothing. Escape cancels the selection. The outline includes borders.
Client size constraints can adjust the result. A region stays in world coordinates across
camera moves. In `config_keys.h`, use `spawnapp` for direct launches and `raiseapp` with
`RAISE` for applications that reuse a window by app ID.

Unrelated clients keep normal centred placement (`spawninteractive = 0`). A launcher
that delegates to another process must pass its activation token or startup ID when
the new window belongs to a different process session. The ticket expires after 30 s.
The IPC `place` command still targets the next window. Normal collision rules apply.

## One canvas, bookmarks and the bar

Ordinary windows live on one canvas (D18). Lilith's tags remain inside the compositor (`TAGCOUNT 1`)
and nothing shows them; Super+arrows, pan, zoom, snapping, inertia and zoom-to-fit are unchanged.

- **Camera.** The camera of an output is the canvas point under its centre, in canvas pixels
  (x right, y down; Super+Home is `[x0 y0]`), plus the zoom. `lilithctl camera` prints it;
  `lilithctl camera-goto X Y ZOOM` flies there with Lilith's own pan and zoom curves (instant
  with animations off, e.g. Game Mode). Subscribers of the socket get
  `{"event":"camera","output","x","y","zoom","moving"}` at most ~30 times a second while it
  moves and one exact event when it stops.
- **Bookmarks.** Nine slots in `${XDG_STATE_HOME:-~/.local/state}/lilith/bookmarks.json`
  (`{"version":1,"marks":[{slot,name,x,y,zoom,output,width,height,saved}]}`), written only by
  `lilithctl mark save|delete|rename` (atomic; a corrupt file is moved to `bookmarks.json.bad`),
  each write announced as `{"event":"bookmarks","action","slot"}`. `mark go N` uses the saved
  output when it still exists, else the focused one; an empty slot changes nothing and the bar
  shows `[no mark N]`. Saving over a slot keeps its name unless a new one is given. A bookmark
  is a camera position. Closed apps stay closed. With patch 0034, travelling to or from
  fullscreen on the selected output picks the window under the destination centre in focus
  order. A game left behind stays natively fullscreen with its scene hidden. Arrows and
  Super+Tab can bring it back (D24).
- **Bar.** A centred strip at the bottom fits its content (36 px at 1x, Gallant 22 px).
  It shows the camera coordinates, CPU and RAM, volume, keep awake, Night Light, Game Mode,
  power profile when a battery is present, notifications, recorder, tray, active timer and clock
  (date on hover). The two meters sample every two seconds while the strip is visible. CPU
  shows aggregate busy time between samples, with `--%` until the second reading. RAM shows
  the share of physical memory in use based on Linux's `MemAvailable`.
  The layer spans the output but only the strip takes input. Clicking `[x y]` opens the bookmark menu: travel, save here (overwrite), rename,
  delete, origin. Panels and the tray menu grow upward from the strip. Wallpaper, screenshots,
  music and brightness have no permanent button (Super+W / S / M, brightness keys).
  Settings hides what has no effect here: blur, workspaces, bar size/radius/margins, the
  icon layout editor and the glass opacity.

## Colour

One palette for everything (D16). On a wallpaper change matugen gives the hue; the shell builds
the raster ramp from it and exports it: Lilith's borders and bar (`~/.config/lilith/palette`,
reloaded live), foot (`~/.config/foot/colors.ini`, new windows), cava (`~/.config/cava/raster.conf`,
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
- **Night Light**: on Lilith `mugen-display` uses wlr-gamma-control ramps, below the palette:
  it warms the whole output and never rewrites theme colours, so it cannot fight them.
- An explicit bar surface colour in Settings still wins (D13), drawn opaque in raster (D15).

## Wallpapers

The reference wallpaper is ASCII art: rows of characters whose ink follows the picture. Both
kinds of wallpaper get that look in raster, about 104 text rows on any output.

- Stills: shown by Lilith itself (stb_image, GPU texture, zoom/pan parallax). In raster they are
  rendered once per wallpaper, palette and output size into `~/.cache/mugen-shell/wallp/raster.png`
  (Gallant glyphs, ImageMagick + Python, about 0.3–0.4 s on 1080p; cached after that).
  `MUGEN_STYLE=glass` shows them untouched.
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

`scripts/lilith/session-bench.sh -d 60 -l NAME -o docs/reports/lilith/bench-NAME.json` inside the
session, idle, with the same apps open. `docs/reports/lilith/bench-hyprland-baseline.json` is the
Hyprland reference; run the same command once in Lilith and compare the "session total" rows.
`-r PID` limits the sample to one process tree (the headless sandbox).

Samples so far (60 s idle each; CPU is % of one core, memory in MiB; files in `docs/reports/lilith/`):

| Sample | Shell CPU / RSS / PSS | Compositor CPU / RSS / PSS | Session total CPU / RSS / PSS |
|---|---|---|---|
| Hyprland, live desktop, glass (`bench-hyprland-baseline.json`) | 26.16 / 359 / 251 | 14.14 / 219 / 130 | 40.54 / 1119 / 605 |
| Lilith, live desktop, raster (`bench-lilith-real.json`) | 8.77 / 352 / 254 | 6.10 / 151 / 73 | 14.92 / 976 / 535 |
| Lilith, headless sandbox, raster (`bench-lilith-headless-raster.json`) | 5.89 / 289 / 176 | 1.73 / 124 / 55 | 7.62 / 413 / 231 |
| Lilith, headless sandbox, glass (`bench-lilith-headless-glass.json`) | 10.46 / 296 / 182 | 1.91 / 98 / 29 | 12.37 / 394 / 211 |

- Comparable: the two sandbox rows (same compositor, wallpaper and conditions; only the style
  differs). The raster style costs the shell 44 % less CPU than glass at idle (5.89 vs 10.46 %),
  with the same memory within 7 MiB. One run each.
- Live against live (2026-12-12, both 60 s idle on AC, still wallpaper, same session processes):
  Lilith takes 63 % less session CPU than Hyprland (14.92 vs 40.54 % of a core): the compositor
  6.10 vs 14.14 %, the shell 8.77 vs 26.16 % (no blur passes). Whole-system CPU busy 2.4 vs
  16.5 %; Intel GPU idle residency (RC6) 54.7 vs 3.6 %, so the iGPU sleeps half the time instead
  of almost never. Session PSS 535 vs 605 MiB. One run each; the open apps were not identical
  (system memory differs), but the rows only count session processes. The NVIDIA GPU was awake
  in both (4.2-4.5 W); see "NVIDIA power".
- Not comparable: the sandbox rows against the live ones (one headless output, no apps, no
  Xwayland, no real scan-out).

## Development sandbox

`scripts/lilith/sandbox.sh start --shell config/quickshell/mugen-shell` runs a headless Lilith with
its own `XDG_CONFIG_HOME`, `XDG_CACHE_HOME`, `XDG_DATA_HOME` and D-Bus, beside the live desktop;
`run CMD…`, `shot FILE.png`, `stop`. Nothing it does reaches the real configuration.
`SANDBOX_OUTPUTS=2` adds a second 1920x1080 output to the right of the first.

Regression suites (`PREFIX` holds the `bin/lilith` under test): `test-inertia.sh`,
`test-physics.sh PREFIX [SCENARIO…]`, `test-canvas.sh PREFIX`, `test-fullscreen.sh PREFIX`,
`test-pointer-routing.sh PREFIX` (which X11 window receives each press and where, with tooltips,
X drags and edge fits; D25, D26). Run `test-window-glitch.sh PREFIX` for a live palette
reload, overlapping transitions, cancellation and input tests. `test-window-cycles.sh PREFIX 20`
exercises 2,000 short-lived Wayland clients and reports idle and driver counters.
Use `test-window-plane.sh BUILD_TREE` on a built Lilith tree with the same `PKG_CONFIG_PATH`.
Run `test-spawn-region.sh PREFIX` for both gesture orders, reprojection, unrelated maps,
size limits and real Wayland and X11 input. Set `REGION_EXPIRY_TEST=1` to repeat 1,000
draws and wait for expiry after a failed launch.
Their Wayland and X11 test clients live in `tests/lilith/clients` (Rust, locked dependencies)
and `scripts/lilith/test-clients.sh` builds them offline on first use.

## Known limits

- No blur, by design and because Lilith has none; the glass opacity slider does not apply in raster.
- No foreign-toplevel protocol: the shell's window list comes from Lilith's socket instead.
- Night Light on Lilith is gamma-based: temperature and brightness work; saturation (a CTM
  feature) does not.
- Lilith's own bar is off; Super+B shows it as a fallback if the shell is down.
- foot reads `colors.ini` only at start; open windows are re-tinted live with OSC 4/10/11/12/17/19
  sequences (as pywal does). A program that resets the palette (OSC 104/110/111) gets the
  colours foot started with.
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
  through `mugen-display`). The historical sandbox test used hypridle for locking
  and DPMS. Stage 02 replaces the idle client with [Mugen Idle](PULSE.md#lock-first).
- Fixed (2026-12-12): binding loop on the bar's `lilithFullscreen` when a window went fullscreen
  (hiding the bar re-notified `screen`); it now reads the output by name.
- Shell memory (2026-12-12): systemd's "memory peak" of `mugen-shell.service` reached 1.5-1.7 GB
  in two sessions. It counts the whole cgroup (quickshell, page cache, GPU buffers and every
  helper it starts), not quickshell alone, which stays near 360 MiB (`VmHWM`) and did not grow
  over 8 wallpaper changes, zoom and the picker in the sandbox. The largest helper was the raster
  wallpaper render of a big still (8K JPEG: 526 MiB in ImageMagick); a JPEG over twice the output
  is now decoded at that size (241 MiB, same cells within 1/255). The exact 1.7 GB spike was not
  reproduced; Super+Escape now also saves the shell's cgroup memory and the largest processes.
- Seen on the real panel: occasional `Atomic commit failed: Device or resource busy` from the i915
  driver (a burst of ~90 in one minute, else a few per minute); each is one dropped frame.
  Not tied to Night Light commits; cause not found yet.
