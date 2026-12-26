# PROGRESS

Bootstrap log. Machine-specific findings live in `local/NOTES.md` (gitignored).

## Phase II — multi-agent infrastructure (2026-12-09): done; local commits only
Shared rules/skills for Claude Code and Codex, delegation both ways, permission + commit gates,
measured tool selection. Overview `docs/ai/README.md`, evidence `docs/ai/TOOLS.md`,
numbers `docs/ai/BENCHMARK.md`. Open items needing the user: see "Next steps" 3–5.

## Active work
<!-- One block per unfinished task, written by its coordinator (skill agent-handoff). -->

### The eye flows, the GPU serves the desktop first (D97): installed 2026-12-26, in use from the next login

`native/real-wall` (`life.rs`, `eye.rs`) and Lilith patch 0110 in both repositories; the wrapper is in `modules/desktop.nix` and `pkgs/birthday-config.nix` of lilith-nixos.
Passed: the crate's tests, `test-abyss.sh`, `test-real-wall.sh`, the VM test `desktop`. Open: whether i915 grants the priority, and the hole on the
panel at 144 Hz with nothing else running: before this it missed 57 to 274 frames a use on a busy machine.

### No window comes out of nowhere (D96), and NixOS: installed 2026-12-25, in use from the next start

The laptop runs NixOS from `~/Projects/lilith-nixos`; its `src/` is a copy of this repository, so a change goes into both. Lilith patch 0078 is in both. What only this machine has is in `hosts/pc/local/` there, which git ignores.
Install with `sudo nixos-rebuild boot --flake path:$HOME/Projects/lilith-nixos#pc`; generation 2 is the build without 0078. A candidate for the sandbox:
`nix build path:$HOME/Projects/lilith-nixos#lilith`, then `LILITH_PREFIX=<its path> scripts/lilith/sandbox.sh start`. There is no cargo, gcc or make outside of `nix-shell`.

Checked headless, old build against new: 6 windows of 1800 x 1000 opened and closed together, 12 of 24 transitions missing before, none now; a GTK dialog with a parent, none before,
both now. Thunar, SONE, Nuvio, Zen, Discord, File Roller and pavucontrol open and close with it. Not run: the test suites (their clients need cargo). The film the user sent shows
no missing transition, so whether these two causes are all of it is open: ask which window it was if it happens again.

Open, seen on the way:
- Windows that open or close in full screen have no transition (`windowfx_main`, `windowfx_step`).
- A birth is laid out anew at every step while the canvas zooms (`windowfx_step`, six times in 0.13 s in one test), at some 10 ms for a large window.
- lilith-nixos: at the first login `systemd-tmpfiles-setup` (user) failed with "Operation not permitted" on the four `C` lines of `modules/dotfiles.nix`; the copies were complete.
- SONE and Ghostty log what is missing: `update-desktop-database`, a secrets service, the portal's Inhibit.

### Nothing that nobody uses, windows that wait for their monitor, only Ghostty (D92 to D95): installed 2026-12-25, in use from the next login

Lilith patches 0074 to 0077 (no bar, no tags, no modes that nothing chooses, `src/label.h`, `src/away.h`), the shell without the choice of a terminal, the test
window `tests/lilith/clients/pane`. All suites pass on the same sources, the key ones under ASan, and nine still pictures are equal in every pixel to the build before.
Install Lilith and the shell together: a shell from before D93 does not notice full screen under the new Lilith. **Super+D stays as it is, reserved for Discord Phoenix**
(D73): do not remove the special window. Not tested: real cables, and suspend. Until the next login Super+Shift+V and Super+Shift+F do nothing, as the running Lilith still
calls foot. Way back: `scripts/lilith/build.sh rollback` as long as nobody has built since, or `local/birthday/before-lean/` (compositor, shell, `lilithctl`, settings).

### Lilith and Birthday from the inside (D89 to D91): installed 2026-12-25, in use from the next login

Lilith patches 0068 to 0073, less work for the processor in `native/black-hole` (`gl.rs`, `tide.rs`), dead code out of `lib/`, `native/spatial` and
`screen-recorder.py`. All suites pass on the build that is installed, also `test-lifetimes.sh`, which is new. Not tested: a real monitor that is pulled out, and
suspend. The two questions it left open are answered in D92 and D94. Way back: `scripts/lilith/build.sh rollback` as long as nobody has built since, or `local/birthday/before-audit/` (the build with D88).

### A window is born with physics of its own (D85): installed 2026-12-25, in use from the next login

Lilith patch 0066 (`asc_birth`, `asc_gulp`, `asc_lumps` in `src/window_ascii.h`; the eye flinches in `windowfx_tell`), `openduration` 1.25, and the cramps
of `BIRTH` in the shell's `body.rs`. Seen in the sandbox only so far. Way back: `scripts/lilith/build.sh rollback` as long as nobody has built since,
or `local/birthday/before-quickening/` (compositor and shell).

### A limb of flesh binds two windows (D79): installed 2026-12-24, in use from the next login

Lilith patch 0064 (`src/tether.h`, `glide_tug` and `glide_haul` in `inertia.h`), `native/limb`, `native/spatial/src/tether.rs`, docs/TETHERS.md.
The user likes it on the panel in normal mode. With inverted colours on a light ground it was redone on the same day (`tether_dye`), and that is
seen in the sandbox only so far (`test-tether.sh`). Way back: `scripts/lilith/build.sh rollback` as long as nobody has built since, or
`local/birthday/before-tether/` (the compositor with D80).

### The guts are alive, and nothing gets away from them (D80): installed 2026-12-24, in use from the next login

Lilith patch 0065 (`asc_writhe`, `asc_drip`, `asc_place`, and `asc_day` for light grounds, in `src/window_ascii.h`). On light grounds the bar
and the terminal wear the same raw meat (D82; way back `local/birthday/before-meat/`). Repairs the guts that tore off the bar when the canvas moved
after a close. Seen in the sandbox only so far. Way back: `scripts/lilith/build.sh rollback` as long as nobody has built since, or
`local/birthday/before-flesh/` (the compositor with D78).

### Windows open where the pointer is, and the flesh feels (D77): installed 2026-12-24

Lilith patch 0062 (`asc_stir`, `windowfx_warm`, `spawncentred`), `spawnatcursor`, and in the shell `Body::expect`, `Body::senses`, `App::summon`.
Seen in the sandbox only so far. Open: how strongly the pointer stirs it, and the belly of the bar, on the panel.
Way back: `scripts/lilith/build.sh rollback`, or `local/birthday/before-pointer/` (compositor and shell); either shell works with either compositor.

### A black hole keeps windows (D76, D78, D81, D83, D84, D88): installed 2026-12-25, in use from the next login

Seen on the panel: D76 (the mechanic stays), D78 (the physics stays, its look did not), D81 (letters for the hole and its place across from the pointer
stay), D83 (windows stay pixels, with Super+0 the pupil is the hole) and D84 (the pupil is a second black hole, they tear apart and merge: perfect, but too long).
D86 (all of it in a third of the time) was seen in a film and rejected: rushed and forced, only the merger had been too long. D88 has the pace of D84 again,
a merger of 1.4 instead of 2.5 s, and new motion: the window peels off the desk and winds up, the hole floats, leans and swings, and a
sinew ties it to the pupil. Lilith patch 0061 (`src/abyss.h`), `native/black-hole` (`tide.rs`, `hole.rs`, `pair.rs`), `native/real-wall/src/life.rs`.
Tested in the sandbox only (`test-abyss.sh`, also under ASan): open is how D88 looks on the panel. When something should be longer or shorter: the
constants at the top of `hole.rs` and `pair.rs`; shorten by less way or fewer turns, never by speed.
docs/ABYSS.md. Way back: `local/birthday/before-living/` (with D86), `local/birthday/before-quickening/` (the build with D84, and D87), `local/birthday/before-merger/` (with D83),
`local/birthday/before-summon/` (with D81), `local/birthday/before-print/` (before D81), `local/birthday/before-torn/` (before D78), or
`local/birthday/before-abyss/` (without the hole, and from before D72).

### Canvas bookmarks removed (D74): installed 2026-12-24, the compositor in use from the next login

Until then Super+1…9 still reach the old compositor and do nothing. `local/birthday/before-abyss/lilith.before-D72` is the build before D72, whose
number keys do nothing either: `lilithctl mark` is gone.

### Equibop removed (D73): 2026-12-24

Lilith patch 0060, in use from the next login. Open: the native Discord client that takes its place, and `LILITH_SPECIAL` for it.

### The bar bears the windows and eats them (D72): installed 2026-12-24, in use from the next login

Lilith patch 0059 (`window_ascii.h`, `window_glitch.h`), `config_animation.h`, and in the shell `Body::labour` (`body.rs`), `App::labour`,
`host.rs`. The fourth version, seen only in the sandbox so far. The third, with the black hole, was seen on the panel and liked. Way back:
`local/birthday/before-hole/lilith.hole` (the third) or `local/birthday/before-abyss/lilith.before-D72` (the bands from before D72); either shell works
with either compositor.

### One name: `birthday` (D69, D70): installed 2026-12-23, in use since the login after it

Way back: `local/birthday/before-names/` (`home.tgz`, `system.tgz`, `lilith` with its wlroots), and `before-own.tgz`,
`birthday-shell.before-own` for the shell before D69.

### Frames refused with EBUSY (D71): fixed, in use since 2026-12-24

wlroots patch 0011. On the panel: none in the first 12112 frames (2 min 43 s); the session before had 30 after two minutes.
Way back: `scripts/lilith/build.sh rollback`, or `local/birthday/before-cursor-plane/`.

### The shell prints with the inks of the wall (D68): installed 2026-12-23

`theme.rs`, `desk.rs`, `body.rs` (`cut`), `apply-app-theme.py` (no longer writes Lilith's palette: install both together).
Way back: `local/birthday/birthday-shell.before-wall`, `before-wall.tgz` (sources and script).
A sandbox needs `LILITH_PALETTE=$SANDBOX/config/lilith/palette`, or its wall has the colours of the session it runs in.

### The bar crawls, and every theme is a state of its meat (D66, D67): installed 2026-12-23

`body.rs`, `swarm.rs`, `theme.rs`, `grid.rs`. Way back: `local/birthday/birthday-shell.before-crawl`, `before-crawl.tgz` (sources);
for the colours alone `birthday-shell.before-states`, `before-states.tgz`.
Asked for next, not begun: things of space, black holes above all, that act on what is around them. The whole rice is
cosmic horror (Saya no Uta, the Crimson of Terraria): as real as physics allows, at next to no cost.

### The bar has weight (D64): installed 2026-12-23

`body.rs`, `swarm.rs`, `main.rs` (`pace`). Way back: `local/birthday/birthday-shell.before-motion`, `before-motion.tgz` (sources).

### The bar at a third of its cost (D63): installed 2026-12-23

`native/birthday-shell` (`body`, `grid`, `sheet`, `main`) is live; Lilith patch 0058 from the next login.
Way back: `local/birthday/birthday-shell.before-lean`, `before-lean.tgz` (sources).

`scripts/lilith/test-audit.sh` fails in "the clear half shows what is below", also with the build before 0058: the window
below has moved by some 36 px between the two pictures it compares. The test, not the compositor; not repaired.

### The bar is made of guts, and hides as a rat king (D61, D62): installed 2026-12-23

`native/birthday-shell/src`: `body.rs` and `swarm.rs`, the letters cut into the flesh, settings that act. Lilith patch 0057.
Way back: `local/birthday/birthday-shell.before-ratking` (the program), `before-ratking.tgz` (the tree) and
`removed-2026-12-23.tgz` (Legcord theme, font, old script). To look at a change without a desktop, the test `film` writes raw
1200x600 frames at 60 a second:
`FILM=out.rgb SCRIPT="0.5 98x12 clench;1.7 close;2.5 hide;4 show" LONG=5 THEME=rofacale cargo test --release film`
(manners: `unfold climb boil clench`). Restarting `birthday.service` turns caffeine off: check it before and after.

From the next login: the compositor that knows `animations SCALE`; until then the speed drives only the shell.

Not tried: a real recording by the new shell. Panel, unit and recorder were run in a sandbox whose monitor the recorder
does not know, so it stopped where it would have begun to film.

### Birthday, one native program (D58, D59): installed 2026-12-23

The older releases are deleted, so there is no `--restore-lilith` from here. `build.sh rollback` would bring back a
compositor whose shell keys lead nowhere.

Not tried yet: the lock with the real password, a real suspend, a real recording.

Checks: `scripts/lilith/test-metabolism.sh` (panels, lock, sleep, idle), `test-caffeine.sh`,
`test-real-wall-shell.sh`, `test-audit.sh`, `test-fullscreen-navigation.sh`, `test-spawn-region.sh`,
`test-pointer-routing.sh`, `test-window-glitch.sh`, `test-physics.sh PREFIX shell`, `test-sentinel.sh panels`,
`make validate`, `make test`.

### Night variant R17 (installed 2026-12-22, compositor active from the next Lilith login)

Lilith patches 0046–0054 (0050, 0051 and 0054, Gravity, Morphosis and Instinct, removed again: D56), wlroots patches 0003–0009, `native/spatial` and `native/lilith-parts`: exact
pointer geometry, one scene update per camera step, Chronos, Nexus, Wormholes
(docs/CHRONOS, NEXUS, WORMHOLES). Shell: the
clock stops while covered, the battery is read without `cat`, the new keys are in the shortcut list.
19 compositor suites, `make validate` and `make test` pass on the installed build. Report:
`local/sentinel/night/AMANECER.md`.

No way back from here: the copies from before Birthday were deleted on 2026-12-24 at the user's request, with the builds +37 to +41 that
the handoffs name (`build/spawn-sone-0042` stays). Their reports and patches: `local/sentinel/texts-before-birthday.tgz`.

Target at rest: 800 MB, set by the user on 2026-12-22. Cold Cortex capture of that morning
(`local/sentinel/stage04-20261222T123356Z.Fvm2iWHQ`): 1241 MiB. All process memory (anonymous + shared)
is 309 MiB of it; the rest, about 930 MiB, is kernel, drivers and accounting reserve, above the target by
itself. How much of that can be lowered is not known yet. R17 does not lower RAM.
These figures are `MemTotal - MemAvailable`. htop leaves the cache out and shows less: 1.02 GiB on 2026-12-24, two minutes after a login, with Claude open.

Audit of 2026-12-22 (Claude, and Codex on its own: in that archive): lilith patches 0055
(clean exit without Xwayland) and 0056 (thirteen defects with 0055 and the build script, among them a
keyboard that a drag or an open menu kept behind the lock screen) with wlroots 0010 (opaque region at zoom), D55.
**Installed 2026-12-22 at the user's request, active from the next Lilith login**, not certified on the panel.
The tested pair from `local/sentinel/night/staged56/prefix`; back to R17: `local/sentinel/pre-r18-20261222T143905/restore`, then
log in again. 21 suites, no crash; `test-audit.sh` fails on R17 in every
part and also passes under AddressSanitizer.

First cold capture of the corrected build, 2026-12-22 16:59 (`local/sentinel/certify-20261222T165901.Djs5`): RAM 1199 MiB
(Cortex 1242), shell PSS 104.7 (111.8), Lilith CPU 1.00 % (1.25), GPU 0.72 % (2.65), RC6 98.3 % (96.1). One capture per
side; the GPU drop is not explained (in the bench the optimizations do not touch the eye, a pointer resting on it costs
up to 2x). Panel: 144 Hz, 0 rejected commits, 0 skipped frames in fullscreen. Comparison of stages: cancelled by the user (optional, `certify resume`).

Physical certification: `local/sentinel/certify`, one command after a login (cold capture, the real panel,
every stage against its neighbour in the bench, report). Refuses while claude or codex runs.

Known and open: tablets (inherited: listeners used twice, a device read after it is freed; no tablet here
to test with); X11 windows further than 32767 px from the origin; a crack of one pixel between touching
windows at some zooms; about 3 rejected atomic commits per second while the pointer moves, before R17 too;
Real Wall's eye with movement on keeps the GPU awake at rest (1.25 % CPU, 2.7 % GPU, RC6 96 %). Parts of
the plan not done: destination preview and cancelling in Wormholes, shell actions and visit history in
Nexus, camera steps in Chronos, several outputs and fractional scale in the replays.

### Real Wall (live since 2026-12-21)

ASCII ring or planet that turns with the canvas, or an eye that follows the pointer, instead of the
wallpaper, in the theme's colours or inverted. Patch 0045, `native/real-wall`, settings in Super+comma. Design, tests and
measurements: [REAL_WALL.md](docs/REAL_WALL.md), D47. Checked on the real panel
(`local/sentinel/realwall-live-20261221T191230`): pacing at 144 Hz, direct scanout, NVIDIA
suspended, rest; theme and inverted colours seen live. The user found Rofacale's inverted ground too
bright and chose `#520000`; live, measured on the panel.

Moving it now costs 1.0 % of the GPU instead of 7 in the sandbox: wlroots patch 0002 (a painter for
scene nodes) and `gl.rs` replace only what changed. Rebuild with `build.sh wlroots`, then `lilith`.

The eye is installed since 22:05 of the same day, with its five shell files (`RealWallSection`,
`RealWallManager`, `Lilith`, `SettingsManager`, `wallpaper-opts.sh`). A deploy from a staged copy made
before that puts the old ones back: make the copy again first.

The eye got its own face on 2026-12-22 (the iris of the video, the stare and the folded cheek of a
painting the user sent) and then a life: lids that blink, a pupil that is a hole, a surface that feels
the pointer, small Wingdings that say something (REAL_WALL.md). Rejected on the way: slanted
lids, cracks, big symbols, a point of light in the pupil. The user likes the surroundings of the eye as
they are, and wants its look for other things too; the shell's own look is to be redone. Installed,
seen after the next login. Before it: `local/realwall/before-life/`, and the eye as in the video in
`local/realwall/before-gaster/`.

Open: a measurement of the painter and the eye on the real panel after the next login. Way back:
`local/realwall/before-eye/` (without the eye), `local/realwall/before-gpu/`, `local/realwall/before/` and REAL_WALL.md.

### Birthday Parasite 8 (installed 2026-12-21, live; migration/lilith)

A wave of near black in the theme colour through body and characters, Wingdings in light grey,
tentacles on the crosshair, viscous metamorphoses, sprites that reload in a running session. Patch
0044 and `native/birthday-parasite`. Design, limits and measurements:
[PARASITE.md](docs/PARASITE.md), D45.

Open, on the real 144 Hz panel: CPU at rest with Sentinel, Game Mode with a real game, direct
scanout and a drag between applications (`lilithctl debug`: `late`, `cursor_commits` rising,
`commit_failures` steady). Way back: `restore.sh` in `local/parasite/v7-backup` or `v6-backup`
(live), in `v5-backup` or `v4-backup` (next login), or `scripts/parasite.sh rollback` for the
cursor from before (Adwaita: the Skyrim theme is gone, D46).

The fix for the X server's cross and the restart on entering X11 windows is in the installed Lilith
and starts with the next login. Steam reads its cursor theme when it starts.

### Lilith: what helps when something freezes or crashes (2026-12-12)
- Debug kit for the next report of "frozen"/"crash":
  - Ask the user to press Super+Escape first: `~/.local/state/lilith/debug-*.txt/png`
    (`lilithctl debug`: per-window geom/min/acked/opening, `kbfocus=`, `exclusive=`).
  - `~/.local/state/lilith/session.log` (+ `.old` = previous run); crashes:
    `coredumpctl list`, then `addr2line -fe <binary> <offset>` on the frame offsets.
  - Sandbox: `SANDBOX=<dir> scripts/lilith/sandbox.sh start --shell config/birthday/shell`,
    `run`, `shot`, `stop`; `LILITH_BIN=<name>` picks another binary in `~/.local/opt/lilith/bin`.
  - Patch workflow: clone `~/.local/src/lilith-stack/lilith-upstream`, checkout `4acbf28`,
    `git am compositor/lilith/patches/*.patch`, edit, commit, `git format-patch --zero-commit`
    back into the patches dir, then `scripts/lilith/build.sh lilith` (installs, keeps `.prev`).
  - Durable test client: `~/.local/src/lilith-stack/test-clients/popkeep` (Rust; destroys a
    popup role while keeping its surface; crashed pre-0010 builds when zoomed). The virtual
    input tool used earlier lived in /tmp and is gone; rebuild if needed (virtual pointer +
    keyboard protocols from `~/.local/src/lilith-stack/wlroots/protocol/`).
- Lessons from real sessions: every "freeze" so far was a compositor state bug (hidden
  spawn region, resize below min size, keyboard kept by a layer surface), never a hung app;
  check `lilithctl debug` before blaming the client.

### Fullscreen fix (patch 0016), 2026-12-12 — installed, active from the next Lilith login
Report: red line on the top/left edges in fullscreen, cursor escaping games at the edges.
- Border: fullscreen sized the 8 border rects with `MAX(1, …)`, leaving 1 px rects at 0,0
  (and nodes above the client that blocked scan-out). Now 0x0 while fullscreen.
- Escape: `motionnotify` called `cursorconstrain()` for every constraint on every motion, so
  with two constraints alive the game's lock was dropped and re-sent per event and absolute
  motion leaked. Now one constraint at a time: the pointer-focus surface's, only while its
  client also has keyboard focus (`constraintrefresh` on seat focus changes + on create).
- Sandbox (`plock` / `vinput` in `~/.local/src/lilith-stack/test-clients`), installed vs fixed:
  border pixels accent → none at zoom 0.6; two constrained clients: lock thrash ×19 with 18
  absolute motions → one stable lock, 0 motions; keyboard focus away from a locked game: lock
  kept → released and re-taken; fullscreen exit restores geometry and camera (both builds).
- Not verified: real DRM scan-out (headless sandbox), XWayland pointer grabs (no X test
  client), a real game. Known, out of scope: confine region of a *windowed* client is in
  canvas coordinates, wrong when zoom ≠ 1 or panned.
- Installed with the user's OK (`lilith.prev` = 4acbf28+15). Pending after login: check in a
  real game (Sober) and XWayland. Rollback: `scripts/lilith/build.sh rollback`, then re-login.

### lilith-gaming — fullscreen and gaming (patches 0017–0027), 2026-12-12 — 0027 installed, active from the next Lilith login
(owner: claude; Astra wrote 0017–0019 and reviewed the series three times.) Committed on this branch.
- Input lag on the iGPU: the installed build re-commits a frame on every flip, so a flip is
  always pending and each game frame waits one extra refresh (+6.9 ms at 144 Hz). Sandbox,
  40 fps fullscreen client, commit→present: installed 8.1 ms mean / p90 14.4 → 1.15 / 1.5.
  0017 submits only when the scene changed (idle: 2 commits in 2 s).
- Live log: ~500 `Atomic commit failed: EBUSY` a minute in normal use (browser, video), each a
  dropped frame. Root cause in i915 unproven (needs drm.debug, root). 0023 retries after 1 ms,
  then one refresh, then waits for damage.
- 0018 scan-out report and native fullscreen geometry; 0019 wp_tearing_control (async flips only
  while the client is scanned out directly); 0020 windowed confine/warp through the camera.
- X11: 0021/0024/0026 fullscreen requested before map survives (wlroots 0.19 rewrites
  _NET_WM_STATE at MapNotify; read on map_request over a threaded, 50 ms-bounded, XFixes-
  TERMINATE connection); override-redirect grabs confine; lazy Xwayland still exits.
- 0022/0025: Super+Tab from a fullscreen game (Plasma-like: fullscreen sits above only while it
  is focustop; D19), nothing constrained or hit-tested below the lock screen, OR geometry follows
  set_geometry, popup-correct confine, retry/tearing backoff, Wayland-only build compiles.
- Shell (deployed 2026-12-12 21:00, hot-reloaded clean): critical notifications pass fullscreen
  suppression; sound follows.
- Tests: `scripts/lilith/test-fullscreen.sh PREFIX` T1–T12 all pass (headless; clients kill by
  pid only). Clients: plock (`PLOCK_LAT`, `PLOCK_TEAR`), vinput (`key super+tab`), xgrab.
- Live (0017–0026): iGPU input lag gone (user, Roblox); EBUSY ~123 in 15 min, all retried.
  NVIDIA (PRIME) games judder when the camera moves: sampled live, CS2 and TotK were scanned out
  directly the whole time (no failures, no tearing, ~105 commits/s). 0027 composites buffers
  another GPU exported (dmabuf `exp_name` ≠ the output swapchain's) and keeps direct scan-out
  for the display GPU's own; `lilithctl scanout native|on|off` switches at runtime (D19).
  Sandbox: NVIDIA vkcube foreign=1 composited, Intel foreign=0, pacing 16.2 ms, T1–T12 pass.
- 0027 live: judder unchanged, also with all scan-out off (`WLR_SCENE_DISABLE_DIRECT_SCANOUT=1`
  in the host-only `~/.config/lilith/session.local`; removed again 2026-12-12). Live
  loop never stalled (>5 ms). `__NV_DISABLE_EXPLICIT_SYNC=1` made mouse look fluid (user), with
  a residual unevenness. Cause: wlroots applies explicit-sync commits on submission (D20); every
  NVIDIA commit arrives submitted, unsignalled. Fix: `compositor/wlroots/patches/0001` (sandbox:
  heavy NVIDIA client gets a new frame on 223–243 of 240 refreshes vs 176–213; T1–T12 pass).
- Verified live 2026-12-12 (user, 30+ min on the dGPU): mouse look fluid without the env var;
  rare, near-imperceptible hitches left (likely 62–80 fps held 2 or 3 refreshes at a fixed
  144 Hz). Not verified: async flips on i915. VRR not applicable (panel EDID:
  fixed 144/60 Hz). 0026, 0027 and the wlroots patch are tested, not reviewed.
- Installed with the user's OK: Lilith 4acbf28+27 (`lilith.prev` = +26; `build.sh rollback`)
  and the patched wlroots (previous one kept as `lib/libwlroots-0.19.so.prev`; rollback: copy it
  back). Live since the 22:54 login; the scan-out diagnostic is gone from the next login.
  Handoff:
  `local/handoff/lilith-nvidia-judder.md` (gitignored, this host).

### Canvas capture, projection and window physics (patches 0028–0033), 2026-12-13 — 0033 installed, active from the next Lilith login
(owner: claude; Astra wrote 0030 and the collision handoff; 0028–0029 predate it.) Committed on
this branch.
- 0028: monitors offer ext-image-copy-capture (portal-wlr 0.8.4 froze after one frame on legacy
  screencopy). 0029: surface trees are projected before rendering and picking (D21).
- 0030: thrown windows exchange momentum (D22). 0031: a Super-dragged window shoves the windows
  in its way and Super+Ctrl+drag passes over them; a new window pushes the ones it opens over
  out of its way, once, on its first placement (D23). Dialogs with a parent and shell windows
  never collide.
- Tests: `scripts/lilith/test-inertia.sh` (solver, also under ASan/UBSan),
  `scripts/lilith/test-physics.sh PREFIX` (16 sandbox scenarios, 4 more with animations;
  `monitors` and `region` on demand), `test-canvas.sh` and `test-fullscreen.sh`. Test clients
  are versioned in `tests/lilith/clients` (vinput gained `mods MASK` and `rel DX DY STEPS MS`).
- Installed with the user's OK 2026-12-13 17:46: Lilith 4acbf28+31 (+29 kept as
  `lilith.prev.pre-shove.*`); live from the 17:57 login.
- 2026-12-13 18:00, live: opening terminals quickly left two pairs stacked (user recording).
  Cause: a window still leaving overlaps the next one to leave the same way, and an
  overlapping pair never touches in a sweep. 0032 carries it; `burst` (sandbox) and the solver
  test reproduce it on +31 and pass on +32, whose quick runs end as slow ones do.
- Installed with the user's OK 2026-12-13 18:14: Lilith 4acbf28+32 (`lilith.prev` = +31, +30
  kept as `lilith.prev.pre-carry.*`; `build.sh rollback`). All four suites pass on it.
- Verified live with +32 (user, 2026-12-13): quick runs of terminals no longer stack; games
  play perfectly. Sandbox `close`: a window closing while it leaves settles cleanly.
- Independent review of 0031–0032 (Claude subagent, 2026-12-13): no crash, NaN or memory
  fault (fuzzed 100k shoves, 50k evictions). Two faults confirmed and fixed by 0033: a fast
  window behind, or a speed from an impact, could still slip through a window leaving ahead
  (solver model: 46 of 3000 random bursts overlapped, now 3, see D23); and Super+click on a
  fullscreen window left it in `grabc`, a fixed body after the next drag (sandbox `stale` fails
  on +32, passes on +33). Left open: a zoom or pan within 100 ms before a push may inflate the
  push speed (suspected, not reproduced; release throws share it).
- 0033 (series 0001–0033 through `build.sh`, scratch prefix): solver tests with 9/9 mutations
  caught, the 20 physics runs, `monitors`, `region` (×3), canvas and fullscreen all pass.
- Installed with the user's OK 2026-12-13 19:51: Lilith 4acbf28+33 (`lilith.prev` = +32, +31
  kept as `lilith.prev.pre-order.*`, +30 as `lilith.prev.pre-carry.*`; `build.sh rollback`).
  All suites pass on the installed binary; the running session keeps +32 until it restarts.
- Sandbox checks, 2026-12-13 (not physical hardware):
  - Two outputs (`SANDBOX_OUTPUTS=2`, scenario `monitors`): a burst on the second output ends
    apart, centred on that output; a drag on the first does not touch the second's windows.
    Seen, older than the physics (same on +30): a window dragged onto the other output only
    moves to it on release, so it pushes nothing there, and is then centred on it
    (`CENTER_NEW_WINDOWS` in `setmon`).
  - `spawninteractive = 1` (scenario `region`, needs a build with it): nothing moves while the
    region is drawn; the window keeps the region and pushes what it covers; a plain click
    places it where it mapped and pushes too.
  - Continuous portal capture (0028): see docs/LILITH.md, known limits. Still worth one live
    check with a real receiver (browser or OBS).
- Not verified on hardware: a second physical monitor; +33 live (next login). Old backups
  removed 2026-12-13. Handoff:
  `local/handoff/lilith-window-physics.md` (gitignored, this host).

### Lilith fullscreen navigation (0034, Codex, migration/lilith)
Staged for the next login, not installed. See `FULLSCREEN_NAVIGATION_HANDOFF.md` for D24,
the isolated Wayland results, the Xwayland and hardware checks still open, and rollback to +33.

### Lilith X11 pointer routing (0035–0036) and cursor theme (Claude, migration/lilith)
2026-12-14: +38 installed (`build/window-glitch-0038/switch activate`, includes 0036 = D26) and
the cursor applied (D27: `scripts/cursor-theme.sh`, `deploy.sh --apply -c lilith`); both load at
the next Lilith login, the open session still runs +35. The +36 package keeps only evidence. See
`POINTER_ROUTING_HANDOFF.md` for results, protocol limits, open real-desktop checks, rollback.

### Spawn Region and Cyberpsychosis V3 (Codex, 4d959ec, migration/lilith, 2026-12-14)
Installed Lilith is +41 with RustCord and V3. Candidate +42 fixes Super+Z with Spawn Region
in `build/spawn-sone-0042`. D31 and D32 cover the native selection and the visual changes.
See `SPAWN_REGION_HANDOFF.md` and `WINDOW_GLITCH_ANIMATION_HANDOFF.md` for the launch
contract and regression tests. Use the +42 switch for activation and rollback to +41. The live installation and
session are unchanged. Next check the selected binary on real hardware after login.

### Games lost the dGPU at random boots (Claude, 2026-12-14) — fixed, verified after reboot
Boot check 19:01 passed: all five nodes made by udev at 19:01:54 (boot coldplug, before login),
correct minors; power/control `auto`, dGPU `suspended`; a sandbox enumerates the GTX 1650.
Root cause: since `20-igpu-only.conf` (2026-12-12 13:50) nothing creates `/dev/nvidia0`,
`nvidiactl`, `nvidia-modeset` at boot (Arch's 60-nvidia.rules skips because nvidia_uvm, loaded in
the initramfs, already made `/dev/nvidia-uvm`). Steam Runtime and Flatpak sandboxes cannot create
them: started first, CS2/Sober saw only the iGPU (CS2 ~5 fps, desktop stutter, i915 GPU hang ->
`VK_ERROR_DEVICE_LOST`), or without `nvidia-modeset` got `VK_ERROR_UNKNOWN` creating a swapchain.
Evidence: CS2 cores 4844 (Intel device, kernel `GPU HANG in cs2[4844]`) and 7099/7904; Steam
`vkEnumeratePhysicalDevices failed` in exactly the boots where it saw no NVIDIA; Sober logs pick
Intel in the same boots; reproduced with bwrap hiding the nodes. Not the cause: Lilith patches,
the Game Mode of the shell (only `lilithctl animations`), Feral GameMode, driver 620.85, Mesa, sniper.
Fix: `compositor/lilith/system/61-nvidia-device-nodes.rules`, installed in `/etc/udev/rules.d/`
(identical, `udevadm test` runs `nvidia-modprobe -c0 -u -m` on the nvidia_drm event).
First version failed at the 18:30 boot (CS2 on Intel, i915 hang again): with `-u`,
nvidia-modprobe applies the `-c` minors to the UVM nodes instead of the GPU ones, so `-c0 -u -m`
never made nvidia0/nvidiactl (a hand test of `-c 255 -u` even re-made nvidia-uvm as 235:255;
restored with `nvidia-modprobe -u -c 0`). Now three calls: `-c 0 -c 255`, `-m`, `-u -c 0`
(each checked by hand). 80-nvidia-runtime-pm.rules also matched
only `bind`, which the boot coldplug never replays (driver bound in the initramfs): now `add|bind`.
Validated through udevd 2026-12-14 18:47 (nodes deleted, `udevadm trigger --action=add` on the
module and the PCI device): nvidia0/nvidiactl/nvidia-modeset re-made with correct minors,
power/control `auto`, dGPU suspended within 1 s, a bwrap sandbox enumerates the GTX 1650.
Pending only the next boot: `ls /dev/nvidia0 /dev/nvidiactl /dev/nvidia-modeset`, power/control `auto`,
CS2 logs `Vulkan Physical Device: NVIDIA`. Rollback: delete the rule files.
Feral GameMode with CS2 works: the host-side launcher registers (governor set and restored); the
`gamemodeauto: dlopen failed` lines come from the game inside the container and cost nothing with
this `gamemode.ini` (renice 0, no GPU options; SCHED_ISO unsupported by the kernel).
Also: dGPU `power/control` read `on` (official packages ship no runtime-PM rule), so RTD3 never
suspended it (~4.5 W idle). `compositor/lilith/system/80-nvidia-runtime-pm.rules` (NVIDIA README
rules); tested live with a hand-written `auto`: suspended, woke for a Steam Runtime Vulkan client,
suspended again ~25 s later, Lilith 143-144 fps throughout. Install to `/etc/udev/rules.d/`; same
reboot check: `cat /sys/bus/pci/devices/0000:01:00.0/power/{control,runtime_status}`.

## Next steps

1. Optional packages installed 2026-12-09 (libva-nvidia-driver, shellcheck, gitleaks); validate runs both linters, doctor clean.
2. Publishing (later session): install `github-cli`, `gh auth login`, run gitleaks over the history,
   review `git ls-files`, create the remote and push. Commit email is public once pushed.
3. User decision: `~/.codex/AGENTS.md` is `@~/.codex/RTK.md` only (rtk-owned); Codex reads it as
   literal text. Inline the RTK text there, or keep relying on the repo `AGENTS.md` copy.
4. User decision: `~/CLAUDE.md` (home-wide Graphify block, ~615 tokens/session under `$HOME`).
5. Optional: `ls` alias → `eza … --icons=auto` so `ls <path>` works in agent shells.
6. Pre-existing (Phase I), low risk now that no allow rule reaches it: `Makefile` passes `C=`/`Q=`
   unquoted into recipes (`COMP := --component $(C)`); quote them in a later change.
7. Codex hit the ChatGPT usage limit on 2026-12-09 (resets 2026-12-14): until then Claude-side
   reviews use `scripts/ai/ask-claude.sh --model opus`; the stop-review gate is off.

