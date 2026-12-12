# Shell repair and performance audit — 2026-12-10

Scope: Mugen Shell (`config/quickshell/mugen-shell/`), Arch + Hyprland 0.57.2, Quickshell 0.3.2,
Qt 6.12.1, Intel iGPU (i915) rendering at 144 Hz. Every number below is from this machine and is
**exact** (read from `/proc`, i915 fdinfo, Qt scene-graph timing or frame captures) unless marked
*estimate*. Decisions that came out of this work: `DECISIONS.md` D13, D14.

## 1. Symbiote liquid stayed crimson on every theme

**Root cause.** `assets/shaders/symbiote.frag` (power-profile and Night Light selectors) defined its
palette as `const vec3` crimson values and had no colour input, so no theme could reach it. Two
neighbours had the same fault: the power-profile focus ring (`#DC143C`) and the Night Light
saturation slider's middle stop (a fixed pink).

**Fix.** The shader takes eight `tone*` uniforms (core, deep, body, intense, highlight, shadow, ink,
specular tint). `SymbioteSelector.qml` derives them from `baseColor` (`theme.glowPrimary`, which
already cross-fades on theme changes): each crimson reference tone is moved by the hue and saturation
offset between `baseColor` and `#DC143C`, keeping the tone's luma. Grey themes get grey tones.
Geometry, motion and timing are untouched. The focus ring uses `theme.accent`; the slider stop is the
accent washed out (crimson gives the old pink).

**Verification.**
- Crimson reproduces the old palette: computed error 3e-13 in 8-bit units. Screenshots of both
  panels after a shell restart against the originals: 0 pixels differ beyond 1 % fuzz (about 20
  differ by 1 LSB), PSNR 55.8 dB (power profile) and 53.6 dB (display); repeat-capture noise 0 px.
- Green (`#a1d39a`) and teal (`#81d5ce`) wallpapers give green and teal liquids; a theme change
  during the emerge animation transitions smoothly (frame sequence captured).
- Checked at rest and during the emerge animation, including a theme change in the middle of it.

## 2. Settings had no effect under Crimson

**Root cause** (reproduced with a runtime A/B that flipped only `wallp/shell-palette`):
- `lib/Colors.qml`: with `crimsonWallpaper`, `configuredFace` was the crimson face even with a custom
  bar surface; `surfaceBaseDark/Light` were the crimson face regardless of glass opacity and light
  mode; the crimson surface/text tokens ignored light/dark mode. The bar face read `#ad070608` under
  crimson and the user's configured `#7e000000` under the wallpaper palette.
- `ui/MugenSurface.qml`: `matte` forced border 0 and painted a fixed-colour `MatteSurface`.
- `windows/Bar.qml`: module backdrops were dropped when matte; separately, the bar border setting was
  dead on every palette (`showBorder: false`).
- `common/ModuleBackdrop.qml`: crimson pinned the mesh colours, so all five module-background
  palettes looked identical (Settings preview screenshot).
- `settings/SettingsFrame.qml`: a fixed crimson matte over the frame.

**Fix.** A palette supplies defaults; settings decide (D13). Crimson keeps its face at the default
glass opacity (`crimsonFaceAlpha`: 0.82 → 0.68, 0 → 0, 1 → 1), gets a neutral-warm light face, uses
the light token set in light mode, yields to a custom bar surface, and keeps the chosen
module-background palette (`paletteMesh`). The accent and backdrop base gradient stay crimson.

Follow-up the same day (user request, screen recording): making the dead bar-border setting work
brought back an outline that disappeared whenever the tray opened, because the tray menu grows out of
the bar's shape without one. The bar now never draws an outline on any palette (`showBorder: false`,
also seen by the lock-screen morph through `bar rect`), and the Settings "Border" switch, which would
do nothing, is gone (`BarSurfaceSection.qml`; the `border` key stays in the schema).

**Verification** (`qs ipc call bar rect`, screenshots): crimson defaults `#ad070608` (identical to
before); glass 0.40 → `#55070608`, 1.0 → `#070608`, 0 → `#00070608`; custom green `#b31b4d19` with
border on both palettes (before the follow-up below removed the outline); custom opacity 0.9 → `#e6000000`; light mode crimson
`#a680787a` vs non-crimson `#a6807a94`; module backdrops harmony/vivid/off differ under crimson; the
Settings window shows five distinct previews. Persistence: at the end of the session, after a
reboot, eight shell restarts and seven wallpaper switches, the user's custom bar surface (opacity
0.495) is still what the bar shows on crimson (`#7e000000`). The user's
`settings.json` and Night Light `display.json` are byte-identical to the session-start checkpoint.

Found while verifying, also fixed: after a restart, text was sometimes subpixel-antialiased (colour
fringes) because Qt picked the AA mode from whether the desktop portal answered at process start
(pre-existing; reproduced on a fresh pre-change process). Every entry file now pins greyscale with
`//@ pragma Env QSG_DISTANCEFIELD_ANTIALIASING=gray`.

## 3. Performance

### Method and limits

`scripts/dev/shell-bench.sh` (new) for CPU, child CPU, context switches, threads, RSS/PSS and i915
GPU per process; `QSG_RENDER_TIMING=1` and `QSG_VISUALIZE=changes` on test instances for frames;
`wf-recorder` lossless captures at 144 fps for frame-level visual checks; headless Quickshell
configurations (no windows) to measure single components in isolation.

Limits: `perf` cannot open events (`perf_event_paranoid` 2, Yama ptrace 1), so there is no
per-function profile. GPU numbers cover the i915 render engine only. The machine rebooted at 20:00
mid-session, after which the desktop was in active use, so pre- and post-reboot numbers are not
compared directly; each change below was compared under matching conditions (same minute, same time
after a restart, or in isolation).

### Where the shell spends resources (baseline)

| Scenario | Shell CPU | Child CPU | ctxsw/s | PSS | GPU (shell) | Notes |
|---|---|---|---|---|---|---|
| Idle, 60 s | 1.38 % | 0.63 % | 93.2 | 176.5 MiB | 0.15 %, 27.7 MiB | before the reboot |
| True idle (100 s no input), 120 s | 1.33 % | 0.34 % | 93.8 | 162.2 MiB | 0.14 %, 27.5 MiB | before the reboot |
| Ambient running, bar layer 57 px, 40 s | 16.7 % | 0.23 % | 2632 | 205.3 MiB | 1.55 %, 38.1 MiB | Hyprland GPU 25.1 % |
| Ambient running, bar layer 496 px, 40 s | 19.2 % | 0.25 % | 2641 | 221.4 MiB | 1.82 %, 59.0 MiB | Hyprland GPU 49.2 % |

- **Rendering.** With ambient motion on (until 90 s without input), the bar renders about 133 frames/s:
  frame p50 6 ms, almost all swap; render p50 0 ms; worst frame 51 ms when the power-profile panel
  opens. At true idle: 4.9 frames/s, exactly one 2-frame burst per second plus the minute pulse. The
  source is the clock (`clock.showSeconds` is on in the user's settings); `QSG_VISUALIZE=changes`
  shows no other item changing. Nothing renders that is not on screen.
- **Bar layer size.** Panels draw inside the bar window, which only grows (Bar.qml). After the first
  tall panel the layer stays 1920×496, and every ambient frame then costs Hyprland twice the GPU.
- **Child processes** (true idle, 120 s census): `brightnessctl` every 2 s; battery `bash` glob plus
  `bash`/`cat` every 10 s; `systemctl is-active` for hypridle; `nmcli` on NetworkManager signals
  (about 36 ms CPU per burst); wallpaper `find` every 30 s. Per run: brightnessctl 4.0 ms, battery
  detect 2.3 ms + read 3.0 ms.
- **Threads** at true idle: main 13.3 wakeups/s, Wayland 13.4 + 7.0/s, render 4.9/s, GPU driver 2.2/s.
- **Memory**: PSS 166 MiB = 128 MiB anonymous (JS heap, scene graph) + 38 MiB file-backed.

### Kept: brightness and battery without polling processes

`BrightnessManager` ran `brightnessctl -m` every 2 s; `BatteryManager` ran a bash glob and a
bash-wrapped `cat` every 10 s. Now:
- Brightness runs `brightnessctl -m` once (device, max and the startup value), then reads the value
  only when the kernel reports a backlight `change` uevent (`udevadm monitor --kernel
  --subsystem-match=backlight`, child of the shell; event delivered in 2.8 ms). Reads wait for 100 ms
  without triggers and for any running set, so a burst of key presses never shows an intermediate
  value (tested: same sequence as the old code). The percent uses brightnessctl's single-precision
  rounding (`Math.fround`), so values read back identically (tested at 50.5 % → 51). If `udevadm`
  is missing or exits, the old 2 s poll takes over (tested by killing it).
- Battery detects once (and again right after a failed read, as every old poll did) and polls with
  one direct `cat`. A battery without a `capacity` file costs the same two processes per 10 s as
  before, never a loop. Values, states, thresholds and warnings are unchanged.

Isolated (headless Quickshell running only the two managers, 60 s each):

| | Before (HEAD) | After |
|---|---|---|
| CPU, own + children | 0.017 % + 0.067 % | 0.017 % + below 10 ms tick resolution |
| Context switches | 2.40/s | 0.40/s |
| Process launches | 42/min | 6/min |
| Threads / PSS | 8 / 71.3 MiB | 8 / 71.2 MiB, plus `udevadm` 1.2 MiB PSS |

Live shell, 75 s after a restart: threads 15 / pooled 0 / PSS 205.1 and 197.4 MiB before; 15 / 0 /
205.0 and 204.8 MiB after (run-to-run noise about ±4 MiB). Brightness changes made outside the shell
now show in about 0.1 s instead of up to 2 s.

Trade-off, stated plainly: +1.2 MiB PSS (a separate `udevadm` process) for 36 fewer process launches
of a ~300 MiB process per minute and 83 % fewer manager wakeups. Lifetime: like the shell's other resident helpers (`dbus-monitor`, `pactl subscribe`), the monitor
is stopped with the service's cgroup; a shell killed outside systemd leaves it orphaned only until
the next backlight event, when the write to its closed pipe ends it (tested).

### Kept: theme switch without a second cross-fade

`change-wallpaper.sh` ran the crimson detection (`wallpaper-palette.py`, 0.2–0.6 s) only after
matugen and `awww`. On a red wallpaper the shell first cross-faded to matugen's accent, then 0.8 s
later to crimson. Detection now runs beside matugen and is published when matugen finishes (same
change-only rewrite; temp file cleaned on any exit).

| ms after `wallpaper set` | Before (3 runs) | After (3 runs) |
|---|---|---|
| Palette published, red wallpaper | 1211–1351 | 254–265 |
| Palette published, non-red wallpaper | 612–732 | 165–185 |
| Gap after colors.json, red | 759–792 | 19–44 |
| Gap after colors.json, non-red | 317–412 | 4–14 |

colors.json itself also arrived sooner after the reboot (150–245 ms vs 284–592 ms); that part is
the environment, not this change.

### Rejected (each measured; none shipped)

1. **Shrinking the bar layer after panels close** (first attempt). A capture showed the bar squashed
   at each shrink, so it was reverted. The follow-up below found the cause (Hyprland's layer geometry
   animation, not only the buffer); a second attempt was also reverted (see there).
2. **Reading sysfs with `FileView`.** First implementation. With `preload: false`, `reload()` never
   reads (measured), which left the live shell showing brightness 0 for about 2.5 min (20:06:34 –
   20:09:05) until fixed. Even when fixed, each periodic `FileView` keeps a Quickshell reader thread
   alive (+7 MiB PSS for two, live A/B), and a blocking `FileView` still uses that thread. Replaced by
   the design above.
3. **Synchronous battery reads.** ACPI battery attributes take 6–8.6 ms per read, more than a
   144 Hz frame (6.9 ms); on the GUI thread they would drop frames.
4. **Lower ambient frame rate, earlier ambient pause, clock glow layer off between pulses** — all
   change what is on screen (the clock comment records that toggling the layer pops).
5. **QIcon theme lookup for notification icons.** The probing costs only when a notification
   arrives, and the lookup could pick a different icon.
6. **Rust ports of script backends.** No backend showed a meaningful cost (largest: Wi-Fi refresh,
   about 36 ms per NetworkManager burst). D12 still makes Rust mandatory for new native components.

### Follow-up (same day): what ambient motion costs, and the bar layer

Asked to go further under the same rule (looks the same or better), each candidate was measured
first. Test copies of the installed tree ran in place of the live shell, 40 s windows, ambient on.

| Variant (layer 57 px) | Shell CPU | Render thread | GUI thread |
|---|---|---|---|
| Live bar, ambient running | 18.2–21.6 % | 9.9 % | 4.8 % |
| All blob shaders hidden | 15.7 % | — | — |
| Ambient paused, one 1 px item animating | 16.0 % | 9.4 % | 2.4 % |
| Ambient paused, nothing animating | 0.75 % | — | — |
| Minimal Quickshell panel, one 1 px item animating | 8.2 % | 5.2 % | 2.2 % |

The blob shaders are not the lever: a single animating pixel costs the bar almost as much as all of
them (16.0 % vs 15.7 %). Most of the cost is the price of presenting a frame 144 times a second, which
only fewer frames would cut (rejected, it changes the motion). The blobs add about 2.4 % on the GUI
thread (per-blob clocks and uniform updates); combining them would save at most that, so it was not done.

**The bar layer.** A still-bar capture (ambient paused, so any pixel change is an artifact) showed
that every grow of the layer squashed the whole bar vertically and eased it back over about 0.7 s:
Hyprland animates a layer's position and size (`layersIn`/`layersOut`, inheriting the global
animation) and draws the current buffer into the moving box. The 2-frame squash seen on shrink
earlier had the same cause. Users met this once per session, at the first panel or tray menu.
With those two leaves disabled, grows to 300 and 807 px and the shrink to 57 px changed no pixel of
the bar beyond a 1/255 flicker in a 2×3 px icon spot (idle shell, ambient paused),
and the startup fade-in is unchanged frame for frame: it runs on `fadeLayersIn`, which stays on, as
does `fadeLayersOut` for the fullscreen hide. (`no_anim` on the layer was also clean on resize but
dropped that fade, so it was not used.)

**Deployed twice, reverted twice.** `windows/Bar.qml` shrank the layer back once the bar was at rest: normal mode, tray menu gone,
`barBody` settled at its target height. Until then it only grows, so no close animation is clipped
(frame sheets of a volume panel open/close, old vs new, match). Ten open/close cycles each, render-loop
timings:

| Window (10 cycles) | Old: intervals ≥ 12 ms / worst | New |
|---|---|---|
| First 400 ms of open | 28 / 34 ms | 18 / 15 ms |
| First 600 ms of close | 23 / 20 ms | 13 / 20 ms |
| 0.6–1.5 s after close (the shrink) | 5 | 3 |

Measured gain, interleaved old/new/old/new after a volume panel closed, ambient running: Hyprland GPU
71.8 / 71.6 % with the layer left at 370 px vs 57.7 / 59.1 % back at 57 px (about −13 points), shell
CPU −0.9 points. The tray reserves up to 807 px while a menu is open, so the gain after tray use is larger.
These numbers include a Legcord renderer (software-rendered, 45 % CPU) loading the compositor during the session; only
the interleaved deltas are meaningful.

**Why it was reverted.** Every check above drove panels over IPC. With the user's real mouse, a
click on a bar button opened the panel and it closed again about 0.35 s later, before its content
faded in (user's screen recording, 22:59). Both changes were rolled back at once
(`rollback.sh`, then `hyprctl reload`); the live shell is grow-only again with Hyprland's default
layer animations. A traced build then ran with the user's real mouse (WAYLAND_DEBUG pointer and
layer events plus a `console.trace()` on every mode change): every press and release reached the
bar, each first click opened the panel, and each close came from the user's next click landing on
the open panel (`NotificationContent.qml:286`), the normal toggle. That run asked for a second click,
so it cannot rule out a self-close; the panels did stay open for about 1 s until that click, against
~0.35 s in the user's recording. Frame captures of the notification panel opening in the session-start shell, the
current grow-only shell and the shrinking one show the same sequence: the bar drops, fades within
2–3 frames, and the empty glass shape morphs for ~0.6 s before the content fades in. Open item: a
single-click check by the user (click once, wait). With the user's go-ahead both changes were
redeployed at 23:22.

**Why the second deploy was reverted (the real defect).** The user's next recording (23:25, 60 fps)
showed, about 0.85 s after a panel closed, one frame in which the whole bar is squashed into a strip
about 8 px tall at the top of the screen: the old 420 px buffer drawn into the new 57 px box
(57 × 57 / 420 ≈ 8). The squash is the layer-shell size handshake, not an animation: Hyprland applies
a layer's new size on the commit that requests it and scales the current buffer into it until the
client has acked the configure and committed a buffer of the new size (one round trip plus a render,
logged at ~9 ms before the configure alone). An idle shell usually wins that race inside one frame,
which is why the ambient-paused captures above looked clean; with ambient motion the render thread is
busy and it loses, and a 60 fps recording of a 144 Hz screen caught it on 2 of 4 closes. A QML-side
shrink therefore cannot be made clean; it would need the client to commit the new size and a matching
buffer together (Quickshell) or Hyprland to crop instead of scale (compositor). Both changes were
rolled back again at 23:30 (`20261210T233046-673906-rollback`, `20261210T233046-673979-rollback`
undo them); live is the grow-only bar with Hyprland's default layer animations.

**NVIDIA libraries in the shell.** The shell maps 8.5 MiB PSS of NVIDIA EGL libraries but holds no
`/dev/nvidia*` descriptor and renders on the Intel device only; the dGPU is kept awake by Hyprland,
hyprpolkitagent and the Electron GPU processes. Forcing Mesa-only EGL (`__EGL_VENDOR_LIBRARY_FILENAMES`)
changed neither CPU nor GPU and saved at most 2.6 MiB PSS, inside run-to-run noise. Not applied.

**Also rejected this round:** partial damage, so Hyprland would redraw only the bar under a grown
layer (Qt sends partial updates only from the software renderer, which cannot draw the shaders).

`Motion.qml` "Unable to assign [undefined]" warnings appear only while a hot reload tears down the
old settings object (never at a clean start); left as is.

## 4. Changed files

Shell (`config/quickshell/mugen-shell/`): `assets/shaders/symbiote.frag(.qsb)`,
`components/content/settings/BarSurfaceSection.qml` (border switch removed),
`components/content/SymbioteSelector.qml`, `PowerProfileContent.qml`, `DisplayContent.qml`,
`lib/Colors.qml`, `components/ui/MugenSurface.qml`, `windows/Bar.qml`,
`components/common/ModuleBackdrop.qml`, `components/content/settings/ModuleBackgroundSection.qml`,
`components/content/settings/SettingsFrame.qml`, `components/managers/BrightnessManager.qml`,
`components/managers/BatteryManager.qml`, `scripts/change-wallpaper.sh`, and the AA pragma in
`shell.qml`, `settings-shell.qml`, `yura-shell.qml`, `yura-settings-shell.qml`, `calendar-shell.qml`,
`lock-shell.qml`.
Repo: `deploy.sh` (touches the Quickshell root after writing, so dependent files reload together),
`scripts/dev/shell-bench.sh` (new), docs (`DESIGN_SYSTEM`, `FEATURES`, `UPSTREAM`, `DECISIONS`
D13–D14, `TROUBLESHOOTING`, `DEVELOPMENT`, this report).
Dependencies: none new (`udevadm` ships with systemd).

## 5. Regression checks run

`make validate` (qmllint 0 critical, shaders byte-equal, Hyprland verify, privacy, gitleaks),
`make test`, `cargo fmt/clippy/test` for `native/`, shellcheck on changed scripts (no new findings),
headless tests of both managers (startup value, external change, own set, burst, fallback, battery
failure), screenshot comparisons of both symbiote panels, the settings matrix above, and the theme
switch timing. Restored afterwards: wallpaper `772768.png` (crimson), dark mode, `settings.json`
and `display.json` byte-identical to the checkpoint, screen brightness back to its value before each test.

## 6. Rollback

- One deploy: `./rollback.sh --restore <id> --apply`, ids `20261210T062955-143533-deploy` …
  `20261210T212721-562774-deploy` (`./rollback.sh --list`; the two later deploys,
  `20261210T223122-626498-deploy` and `20261210T223129-626617-deploy`, are already rolled back), then
  `systemctl --user restart mugen-shell` (shaders and `Bar.qml` need a restart).
- Everything from this session: the git ref `refs/checkpoints/20261210T030307` holds the repo state
  before it (`git diff refs/checkpoints/20261210T030307 -- config/`), and
  `~/.local/state/dotfiles/checkpoints/20261210T030307/` holds the live tree (`live-shell.tgz`), the
  installed config and state, and the worktree/index diffs.
