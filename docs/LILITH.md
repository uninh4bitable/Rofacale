# Lilith session

Lilith (https://github.com/ohto121/lilith) is a dwl-based Wayland compositor with an infinite
canvas: zoom, pan with inertia, snapping, floating windows and its own animations. This repo runs
Mugen Shell on it in the raster look of the reference rice (ceapeapea/lilith-dotfiles), and keeps
Hyprland as the recovery session with the glass look. Why it is built this way: `docs/DECISIONS.md`
D15–D17.

## Pieces

| Piece | Where | Notes |
|---|---|---|
| Compositor | `compositor/lilith/` → `~/.local/opt/lilith/bin/lilith` | upstream at the commit in `upstream.env` + 15 patches + our `config.h` |
| Patches | `compositor/lilith/patches/00{01..15}-*.patch` | control socket and state stream; runtime palette and wallpaper; monitor-rule modes; separate natural scrolling; focus by title; runtime animation switch; new windows open centred; zoom on outputs without a fixed mode; `debug` dump of window internals; resizes respect the window's minimum size; the keyboard returns to the window when a panel closes; popups at zoom no longer crash; canvas camera (query, animated goto, events) for bookmarks; virtual input devices advertise seat capabilities; bookmark changes broadcast to subscribers; the pointer is refreshed when a layer moves or resizes under it |
| Stack | `scripts/lilith/build.sh deps` | wlroots 0.19, fcft, foot in the same prefix (rpath, nothing in `/usr`) |
| Control CLI | `native/lilithctl` (Rust) | `lilithctl state`, `focus`, `place`, `dpms`, `wallpaper`, `animations`, `camera`, `mark`… (`lilithctl --help`) |
| Session | `config/lilith/session.sh`, `startup.sh` | environment, GPU selection, systemd user units, autostart |
| Shell | same `config/quickshell/mugen-shell` | `lib/Lilith.qml` (socket), `lib/Style.qml` (raster/glass) |
| Terminal | `config/foot/foot.ini` + `colors.ini` | Gallant Raster Term 13, colours written by the shell |
| Portals | `config/xdg-desktop-portal/lilith-portals.conf` | gtk, wlr for screenshots/screencast |
| Night Light | `native/mugen-display` | wlr-gamma-control on Lilith (CTM on Hyprland) |

## Build and install (no root)

```bash
scripts/lilith/build.sh all          # deps + lilith + Gallant font, into ~/.local/opt/lilith
make native && make native-install APPLY=1   # lilithctl, mugen-display with gamma support
./deploy.sh --apply -c lilith -c foot -c mugen-shell
```

`scripts/lilith/build.sh rollback` puts the previous compositor binary back. Build dependencies are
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
(`mugen-shell`, `mugen-display`, `mugen-ai`) are started for this session and stopped with it.

## NVIDIA power (optional, needs root)

The panel is on the Intel GPU; the GTX 1650 only drives the HDMI port. While nothing is plugged
there, `session.sh` limits EGL to Mesa (`__EGL_VENDOR_LIBRARY_FILENAMES`), so neither Lilith nor
EGL apps open the NVIDIA driver; Vulkan games, VA-API and `prime-run` (GLX) still use the dGPU,
and an EGL app can with `env -u __EGL_VENDOR_LIBRARY_FILENAMES prime-run app`. Two system pieces
also hold it awake (measured: P8, 4.7 W, while idle) and need root once:

```bash
sudo install -m644 compositor/lilith/system/nvidia-rtd3.conf /etc/modprobe.d/
sudo install -m644 compositor/lilith/system/20-igpu-only.conf /etc/X11/xorg.conf.d/
sudo mkinitcpio -P    # nvidia is in the initramfs; then reboot
```

- `nvidia-rtd3.conf`: runtime D3 is off by default on Turing ("Runtime D3 status: Disabled by
  default" in `/proc/driver/nvidia/gpus/*/power`).
- `20-igpu-only.conf`: SDDM's X server stays up for the whole session and loaded the NVIDIA
  driver as an extra GPU. Also applies under Hyprland. If the login screen stays black:
  Ctrl+Alt+F3, log in, `sudo rm /etc/X11/xorg.conf.d/20-igpu-only.conf`, `sudo systemctl restart sddm`.

Check: `cat /sys/bus/pci/devices/0000:01:00.0/power/runtime_status` reads `suspended` a few
seconds after the session starts with nothing on HDMI. Verified 2026-12-12 after installing both files and
rebooting: "Runtime D3 status: Enabled (fine-grained)", `suspended` in every sample, no process
holding the dGPU (SDDM's Xorg included), 0 W (`bench-lilith-real-dgpu-off.json`; it was 4.2-4.7 W). Plugging a monitor in needs a new Lilith
login (the DRM device list is chosen at start).

## Go back to Hyprland

Nothing was removed: log out of Lilith (power menu, Super+P → log out, or Ctrl+Alt+Backspace) and
pick Hyprland at the login screen, or run `start-hyprland` from a console. The shell detects the
compositor at start-up and comes back in the glass look; scripts take the Hyprland path whenever
`XDG_CURRENT_DESKTOP` is not Lilith, so a stale socket variable cannot misroute them.

## Keys (Super = mod)

| Keys | Action |
|---|---|
| Super+Return / right click on empty canvas | foot |
| Super+R, Super+Space | launcher |
| Super+W / M / U / V / T / Y / S / I / E / P | wallpaper, music, volume, clipboard, notifications, AI, screenshots, WiFi, Bluetooth, power |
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
| Super+Escape | save `lilithctl debug` + state + a screenshot to `~/.local/state/lilith/debug-*` |

Super+D and Super+Z focus Legcord / SONE when open (panning to them), else start them: the canvas
counterpart of Hyprland's special workspaces.

New windows open in the middle of the view at their own size (`spawninteractive = 0`, patch
0005). Upstream Lilith instead keeps every new window hidden, with a crosshair cursor, until a
region is drawn for it on the canvas, which reads as a frozen desktop to anyone not expecting it.
To get that back, set `spawninteractive = 1` in `compositor/lilith/config/config_appearance.h`
and rebuild (`scripts/lilith/build.sh lilith`). A window that opens over others keeps its place
and pushes them out of its way (patch 0031); `inertiaevict 0` in `config_animation.h` turns that off.

## One canvas, bookmarks and the bar

Everything lives on one canvas (D18). Lilith's tags remain inside the compositor (`TAGCOUNT 1`)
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
  is a camera position: windows are never moved, hidden or restored, and closed apps do not
  come back.
- **Bar.** One strip at the bottom centre, as wide as its content (28 px at 1x, Gallant 22 px):
  `[x y]` camera, volume, Night Light, Game Mode, power profile, battery, notifications, screen
  recorder, tray, clock (date on hover). The layer spans the output but only the strip takes
  input. Clicking `[x y]` opens the bookmark menu: travel, save here (overwrite), rename,
  delete, origin. Panels and the tray menu grow upward from the strip. Wallpaper, screenshots,
  music and brightness have no permanent button (Super+W / S / M, brightness keys).
  Settings hides what has no effect here: blur, workspaces, bar size/radius/margins, the
  icon layout editor and the glass opacity.

## Colour

One palette for everything (D16). On a wallpaper change matugen gives the hue; the shell builds
the raster ramp from it and exports it: Lilith's borders and bar (`~/.config/lilith/palette`,
reloaded live), foot (`~/.config/foot/colors.ini`, new windows), cava (`~/.config/cava/raster.conf`,
reloaded live), GTK/Qt (as on Hyprland), and the wallpaper itself, rendered as ASCII art on Lilith's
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
- Videos and GIFs: mpvpaper, unchanged from Hyprland, plus a one-pass GLSL shader
  (`assets/shaders/raster-wallpaper.glsl`) drawing the same ASCII rows with built-in 4x6 glyphs.
  A palette change updates its parameters over mpv's IPC without a restart. Decoding uses VA-API
  on the Intel GPU (`hwdec=vaapi-copy`), so a video wallpaper does not wake the NVIDIA GPU.
- Pause: the shell's WallpaperPlayback pauses mpv while a window is fullscreen (or one of the
  apps chosen in settings is open) and in Game Mode, as on Hyprland; on Lilith it reads the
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
`test-physics.sh PREFIX [SCENARIO…]`, `test-canvas.sh PREFIX`, `test-fullscreen.sh PREFIX`.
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
  through `mugen-display`). Idle chain in the sandbox: hypridle locks (lock.secure) and turns the
  output off via `lilithctl dpms`; it stays off while the shell's idle inhibitor is on.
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
