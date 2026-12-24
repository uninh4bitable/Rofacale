# PROGRESS

Bootstrap log. Machine-specific findings live in `local/NOTES.md` (gitignored).

## Status (2026-12-09): phases 1–10 done; local commits only, nothing published

| Phase | State | Output |
|---|---|---|
| 1 Discovery | done | live layout, ownership of each file, tool versions → `local/NOTES.md` |
| 2 Workspace | done | shell tree (449 files) + user configs copied with modes; originals untouched |
| 3 Sanitization | done | `.zshrc` home path generalised; host block → `configs/local.lua`; settings location verified empty |
| 4 Architecture | done | `manifest.tsv`, `packages/packages.tsv`, `upstream.env`, `lib/` |
| 5 Deployment | done | `deploy.sh` `sync.sh` `rollback.sh` `uninstall.sh`, state/backups under `$XDG_STATE_HOME/dotfiles` |
| 6 Installer | done | `install.sh`, `lib/hw.sh`, `scripts/hw/gen-hypr-local.sh`, `doctor.sh` |
| 7 AI context | done | `AGENTS.md`, `CLAUDE.md`, Graphify AST graph, post-commit hook |
| 8 Validation | done | `make validate` 0 fail; `make test` 16 scenarios pass |
| 9 Docs & Git | done | `README`, `docs/`, `LICENSE`, `THIRD_PARTY_NOTICES`; repo-local git identity, logical local commits |
| 10 First deploy | done | `hypr`, `hypr-local`, `zsh` applied on this machine (backup `20261209T145433-2651-deploy`); all components IN_SYNC |

## Phase II — multi-agent infrastructure (2026-12-09): done; local commits only
Shared rules/skills for Claude Code and Codex, delegation both ways, permission + commit gates,
measured tool selection. Overview `docs/ai/README.md`, evidence `docs/ai/TOOLS.md`,
numbers `docs/ai/BENCHMARK.md`. Open items needing the user: see "Next steps" 3–5.

## Active work
<!-- One block per unfinished task, written by its coordinator (skill agent-handoff). -->

### The shell prints with the inks of the wall (D68): installed 2026-12-23, uncommitted

`theme.rs`, `desk.rs`, `body.rs` (`cut`), `apply-app-theme.py` (no longer writes Lilith's palette: install both together).
Way back: `local/birthday/birthday-shell.before-wall`, `before-wall.tgz` (sources and script).
A sandbox needs `LILITH_PALETTE=$SANDBOX/config/lilith/palette`, or its wall has the colours of the session it runs in.

### The bar crawls, and every theme is a state of its meat (D66, D67): installed 2026-12-23, uncommitted

`body.rs`, `swarm.rs`, `theme.rs`, `grid.rs`. Way back: `local/birthday/birthday-shell.before-crawl`, `before-crawl.tgz` (sources);
for the colours alone `birthday-shell.before-states`, `before-states.tgz`.
Asked for next, not begun: things of space, black holes above all, that act on what is around them. The whole rice is
cosmic horror (Saya no Uta, the Crimson of Terraria): as real as physics allows, at next to no cost.

### The bar has weight (D64): installed 2026-12-23, uncommitted

`body.rs`, `swarm.rs`, `main.rs` (`pace`). Way back: `local/birthday/birthday-shell.before-motion`, `before-motion.tgz` (sources).

### The bar at a third of its cost, Mugen Shell removed (D63): installed 2026-12-23, uncommitted

`native/birthday-shell` (`body`, `grid`, `sheet`, `main`) is live; Lilith patch 0058 from the next login.
Way back: `local/birthday/birthday-shell.before-lean`, `before-lean.tgz` (sources), `before-mugen-removal.tgz` (scripts).

`scripts/lilith/test-audit.sh` fails in "the clear half shows what is below", also with the build before 0058: the window
below has moved by some 36 px between the two pictures it compares. The test, not the compositor; not repaired.

`~/.local/state/litmugen-migration` is deleted too, by the user's wish: `purge-hyprland.sh rollback-user` has nothing left to restore.

### The bar is made of guts, and hides as a rat king (D61, D62): installed 2026-12-23, uncommitted

`native/birthday-shell/src`: `body.rs` and `swarm.rs`, the letters cut into the flesh, settings that act. Lilith patch 0057.
Way back: `local/birthday/birthday-shell.before-ratking` (the program), `before-ratking.tgz` (the tree) and
`removed-2026-12-23.tgz` (Legcord theme, font, old script). To look at a change without a desktop, the test `film` writes raw
1200x600 frames at 60 a second:
`FILM=out.rgb SCRIPT="0.5 98x12 clench;1.7 close;2.5 hide;4 show" LONG=5 THEME=rofacale cargo test --release film`
(manners: `unfold climb boil clench`). Restarting `birthday.service` turns caffeine off: check it before and after.

From the next login: the compositor that knows `animations SCALE`; until then the speed drives only the shell.

Not tried: a real recording by the new shell. Panel, unit and recorder were run in a sandbox whose monitor the recorder
does not know, so it stopped where it would have begun to film.

### Birthday without Quickshell (D58, D59): installed 2026-12-23, uncommitted

`native/birthday-shell` runs as release `20261223T010321-DfGDd5`; Quickshell and the packages of Mugen Shell are
uninstalled. The older releases are deleted, so there is no `--restore-lilith` from here. Backups of the tree:
`local/birthday/before-path.tgz`, `before-native.tgz` (just before the QML went), `before-rename.tgz`, `before-step1.tgz`.

From the next login: the compositor with the number pad keys and the new paths, and the last link in
`~/.config/quickshell` goes. `build.sh rollback` would bring back a compositor whose shell keys lead nowhere.

Not tried yet: the lock with the real password, a real suspend, a real recording.

Checks: `scripts/lilith/test-metabolism.sh` (panels, lock, sleep, idle), `test-caffeine.sh`,
`test-real-wall-shell.sh`, `test-audit.sh`, `test-fullscreen-navigation.sh`, `test-spawn-region.sh`,
`test-pointer-routing.sh`, `test-window-glitch.sh`, `test-physics.sh PREFIX shell`, `test-sentinel.sh panels`,
`make validate`, `make test`.

Left: `native/sentinel-night` compares trees by the hash of Quickshell and cannot judge this shell. Not deployed:
`foot` and `kitty` (comments only).

### Night variant R17 (installed 2026-12-22, compositor active from the next Lilith login, uncommitted)

Lilith patches 0046–0054 (0050, 0051 and 0054, Gravity, Morphosis and Instinct, removed again: D56), wlroots patches 0003–0009, `native/spatial` and `native/lilith-parts`: exact
pointer geometry, one scene update per camera step, Chronos, Nexus, Wormholes
(docs/CHRONOS, NEXUS, WORMHOLES). Shell: the
clock stops while covered, the battery is read without `cat`, the new keys are in the shortcut list.
19 compositor suites, `make validate` and `make test` pass on the installed build. Report:
`local/sentinel/night/AMANECER.md`.

Way back: `local/sentinel/pre-r17-20261222T091142/restore`, then log in again. `build.sh rollback` restores
`lilith` and its wlroots as a pair since the audit. Shell: `./rollback.sh` with the deploy backup of 09:19.

Target at rest: 800 MB, set by the user on 2026-12-22. Cold Cortex capture of that morning
(`local/sentinel/stage04-20261222T123356Z.Fvm2iWHQ`): 1241 MiB. All process memory (anonymous + shared)
is 309 MiB of it; the rest, about 930 MiB, is kernel, drivers and accounting reserve, above the target by
itself. How much of that can be lowered is not known yet. R17 does not lower RAM.

Audit of 2026-12-22 (Claude, and Codex on its own: `local/sentinel/audit-20261222/`): lilith patches 0055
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
the plan not done: destination preview and cancelling in Wormholes, Mugen actions and visit history in
Nexus, camera steps in Chronos, several outputs and fractional scale in the replays.

### Real Wall (live since 2026-12-21)

ASCII ring or planet that turns with the canvas, or an eye that follows the pointer, instead of the
wallpaper, in the theme's colours or inverted. Patch 0045, `native/real-wall`, settings in Super+comma. Uncommitted. Design, tests and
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

### Mugen Parasite 8 (installed 2026-12-21, live; migration/lilith)

A wave of near black in the theme colour through body and characters, Wingdings in light grey,
tentacles on the crosshair, viscous metamorphoses, sprites that reload in a running session. Patch
0044 and `native/mugen-parasite`. Uncommitted. Design, limits and measurements:
[MUGEN_PARASITE.md](docs/MUGEN_PARASITE.md), D45.

Open, on the real 144 Hz panel: CPU at rest with Sentinel, Game Mode with a real game, direct
scanout and a drag between applications (`lilithctl debug`: `late`, `cursor_commits` rising,
`commit_failures` steady). Way back: `restore.sh` in `local/parasite/v7-backup` or `v6-backup`
(live), in `v5-backup` or `v4-backup` (next login), or `scripts/parasite.sh rollback` for the
cursor from before (Adwaita: the Skyrim theme is gone, D46).

The fix for the X server's cross and the restart on entering X11 windows is in the installed Lilith
and starts with the next login. Steam reads its cursor theme when it starts.

### Cortex → Eclipse (Stage 04 deployed locally, migration/lilith, 2026-12-20)

Stage 04 was deployed over `1707049` with both Rust clients and a confirmed
three-manager reload. The same shell kept Caffeine on. A subsequent login
started off. The deployed manager and binary hashes still match. The clean
Stage 04 reference and publication remain pending.
See [the delivery and handoff](docs/ECLIPSE.md) and D43. Private evidence and the
reproducible Stage 03.5 export are indexed in `local/sentinel/STAGE04.md`.
The three managers now use a single-pixel inhibitor with Qt fallback, a shell-owned
libpulse client and Quickshell MPRIS. The two Rust binaries must precede the QML.
Keep the Stage 03.5 reload transaction and the existing lock and idle services.

On the next fresh graphical login, use `make sentinel-cortex HISTORY=cold`
with clock seconds and Caffeine on via IPC, no panels opened. Check physical
devices, personal players, lock and resume separately. For rollback use the
Cortex backup ID recorded in the private index. A later greeter deployment
has its own backup. The Stage 05 and Stage 07 notes are
inputs only. Neither stage has started.

#### Stage 03 and 03.5 reference

Stage 02 (D38–D40, [delivery](docs/PULSE.md)) is deployed and has a clean reference
(2026-12-20, ignored host index `local/sentinel/STAGE02.md`). Stage 03 (D41) changes
four shell sources and adds `mugen-sentinel pulse` plus `scripts/lilith/test-pulse.sh`.
It passed its functional checks in private Lilith sessions and on the desktop. It was
deployed on 2026-12-20 and its clean `make sentinel-pulse` capture was accepted the same
day ([result](docs/CORTEX.md#result-2026-12-20-accepted); host index `local/sentinel/STAGE03.md`).
Still open: physical checks with a headset or Bluetooth, real MPRIS players and a
recording.

Stage 03.5 (Deployment Hardening, D42) was deployed to the live session on 2026-12-20 (backup
`20261220T113620-1424790-deploy`). It fixes four Stage 03 findings:
- deploys and rollbacks now end with one explicit reload of the whole set;
- Caffeine survives hot reloads;
- Sentinel records Caffeine per sample;
- the Motion warnings on reload are gone.

It also adds cold and warm GPU-memory protocols. The sandbox tests `test-deploy-reload.sh`,
`test-caffeine.sh` and `test-drm-warmup.sh` pass.

The upgrade from the Stage 03 shell failed live. That shell cannot be held, and it loaded the new
`shell.qml` before the new `Bar.qml` existed. It was recovered by hand: one forced load of the
complete set, Caffeine back on, then `shell hold` / `shell reload` to generation 2, with no
errors. The engine now handles a shell without reload control as follows:
- it writes the root `shell.qml` last, after the old shell has finished loading the rest;
- it makes the old shell notice that final replace with a directory event (Quickshell can miss
  the last file replaced by rename);
- it reports a failed upgrade load, instead of "no shell";
- it keeps Caffeine on, whether the upgrade succeeds or fails.

See [DEPLOYMENT.md](docs/DEPLOYMENT.md#quickshell-one-reload-of-the-complete-set). That last
change was deployed the same day (backup `20261220T125350-2763880-deploy`):
- one confirmed reload, generation 2 → 3, with Caffeine kept;
- IPC, the runtime file and Sentinel all read "on";
- no QML errors;
- installation and repository fully in sync.

Stage 03.5 is closed. [Original Cortex inputs](docs/CORTEX.md#handoff-for-stage-04-cortex).

### Lilith migration (branch `migration/lilith`, worktree `../dotfiles-lilith`), 2026-12-11
Built, configured and tested in the headless sandbox; deployed 2026-12-12 (backup
`20261212T000022-156994-deploy`), not merged, nothing published. Guide `docs/LILITH.md`;
decisions D15–D17; Hyprland keeps its glass look (checked live after the deploy).
- Done: Lilith + wlroots 0.19/fcft/foot in `~/.local/opt/lilith` (11 patches), `lilithctl`,
  session scripts, raster style across the shell, one palette (shell, Lilith, foot, cava,
  GTK/Qt, ASCII wallpaper incl. video shader), gamma Night Light, sandbox + bench tools.
- Done with the user's approval (2026-12-12): deploy of `lilith`, `foot`, `mugen-shell`;
  `make native-install APPLY=1` (lilithctl, mugen-display); SDDM entry
  `/usr/share/wayland-sessions/lilith-mugen.desktop`; package `xdg-desktop-portal-wlr`.
- 2026-12-12 first real logins: the SDDM entry failed (quoted Exec split by SDDM's `exec $@`;
  now `/usr/local/bin/lilith-mugen-session`, installed), then the session started but new
  windows waited hidden for a drawn region and looked frozen (patch 0005, `spawninteractive = 0`;
  rebuilt and installed). Session log: `~/.local/state/lilith/session.log`.
- Second real session: after zoom + resizing Zen, Zen looked frozen. Logged with `lilithctl
  debug`: Lilith was fine (all configures acked, no animation stuck), but the drag had sized
  Zen to 186x214, under its 500x495 minimum. Reproduced in the sandbox; patch 0008 clamps
  resizes to the client minimum. Needs a Lilith re-login to load the new binary.
- Third/fourth real sessions: terminals "froze" after wallpaper changes (twice rebooted). Cause:
  the keyboard stayed on the bar after its panel closed (patch 0009, confirmed in the sandbox
  with and without the fix via `lilithctl debug` kbfocus). Open foot windows now also follow
  the palette live (OSC sequences). Needs a Lilith re-login.
- Fifth real session crashed (11:15, SIGSEGV in popup_zoom_commit, Zen and Xwayland followed).
  Use-after-free of a destroyed xdg popup at zoom != 1; patch 0010, reproduced and verified
  in the sandbox. Needs a Lilith re-login.
- 2026-12-12 afternoon ("do everything pending"), all committed and deployed:
  real bench (session CPU 14.9 % vs Hyprland 40.5 %, docs/LILITH.md "Measuring"); idle chain
  checked in the sandbox (lock + DPMS); gamma Night Light confirmed on eDP-1; bar binding loop
  on fullscreen fixed; wallpaper warning math (patch 0011); Mesa-only EGL while HDMI is empty
  (the dGPU was held by Lilith and every EGL app); big-JPEG raster render 526 -> 241 MiB;
  Super+Escape also saves shell memory; app icons in the raster palette.
- Done 2026-12-12 13:51 (user ran the root step, rebooted): NVIDIA RTD3 enabled, dGPU
  `suspended` with nothing holding it, 0 W; Lilith with patches 0001-0011 and Mesa-only EGL loaded.
  Installed system files: /etc/modprobe.d/nvidia-rtd3.conf, /etc/X11/xorg.conf.d/20-igpu-only.conf.
- Not done, by decision: wallpaper picker previews stay in colour (the colour of the next
  wallpaper decides the next palette; tinting it with the current hue would hide that).
  Still open: more ASCII elements in panels; i915 "Atomic commit failed: busy" (sporadic,
  maybe PSR; testing i915.enable_psr=0 is a kernel parameter, needs approval).
- State at handoff (2026-12-12, after a reboot at 12:48): installed binary has patches
  0001–0011; the previous one is `~/.local/opt/lilith/bin/lilith.prev`. Hyprland stays the
  recovery session in SDDM. Branch has 23 local commits over `main`, not merged.
- Debug kit for the next report of "frozen"/"crash":
  - Ask the user to press Super+Escape first: `~/.local/state/lilith/debug-*.txt/png`
    (`lilithctl debug`: per-window geom/min/acked/opening, `kbfocus=`, `exclusive=`).
  - `~/.local/state/lilith/session.log` (+ `.old` = previous run); crashes:
    `coredumpctl list`, then `addr2line -fe <binary> <offset>` on the frame offsets.
  - Sandbox: `SANDBOX=<dir> scripts/lilith/sandbox.sh start --shell config/quickshell/mugen-shell`,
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
- Shell memory: the 1.5-1.7 GB "peak" was the service cgroup (helpers + cache + GPU buffers);
  quickshell stays ~360 MiB and did not grow in the sandbox. Not reproduced; the next
  Super+Escape dump shows the split if it recurs.

### Canvas shell (branch `migration/lilith`), 2026-12-12 evening — in progress, not deployed
Goal: Mugen Shell native to one infinite canvas, VXWM-style bar (D18, docs/LILITH.md "One canvas").
Split: Astra (Codex `gpt-6.3-astra`, high) owns `compositor/lilith/**` + `native/lilithctl/**`;
Claude owns QML, docs, integration, tests. Nothing installed live; sandbox binary is
`~/.local/opt/lilith/bin/lilith.canvas` (`LILITH_BIN=lilith.canvas`), live `lilith` untouched.
- Contracts: patch 0012 camera (`camera`, `camera-goto X Y Z [OUT]`, event
  `{"event":"camera",output,x,y,zoom,moving}` ≤30/s + exact trailing; state outputs carry
  `cam_x/cam_y`; translation in canvas offset, zoom_pan centre-anchored so zoom 1 ⇒ pan 0).
  0013 virtual input devices set seat caps (sandbox clicks). 0014 `bookmarks-changed ACTION N`
  → `{"event":"bookmarks",action,slot}`. `TAGCOUNT 1`, Super+1-9 go / +Shift save / +Ctrl delete
  via `lilithctl mark …`; file `$XDG_STATE_HOME/lilith/bookmarks.json` (v1, atomic, lilithctl only).
- QML: `windows/Bar.qml` `canvasBar` (bottom, content width, mask `surfaceHit`, grow instantly /
  shrink eased, no workspaces); `ModeManager.compact*`; `BarSection side:"canvas"` +
  `BarLayoutRules.canvasOrder`; `components/bar/canvas/Canvas{Coords,Clock}.qml`;
  `content/BookmarksContent.qml` (mode `bookmarks`); `lib/CanvasBookmarks.qml`; `Lilith.qml`
  camera + bookmarks signal; TrayMenu `upward` (mirrored shape, pages flipped back); settings
  hide blur/workspaces/bar geometry/icon editor/glass opacity on Lilith; Keyboard list from
  `assets/keybinds/lilith.json`; neutral raster ramp from `wallpaper-palette.py` colourfulness.
- Verified in sandbox (virtual pointer `~/.local/src/lilith-stack/test-clients/vinput`): bar
  geometry, hover/click, click-through beside strip, panels/notifications grow upward, camera
  indicator live during goto, mark save/go/list/missing (exit 3), neutral and crimson palettes.
- 0015 refreshes the pointer when a layer moves/resizes under it (tray menu stayed open after
  that). Verified by clicks: tray menu upward (raster font), bookmark menu travel/save/save
  here/delete/origin, `[mark N saved]` after reload, `[no mark N]`, lock rect in monitor coords.
  Astra review (9 findings, P1×5 P2×4) all fixed: strict schema = lilithctl's, travel via
  `lilithctl mark go` (fresh file, output fallback), saved() after reload, reload on reconnect,
  actions NoFocus, `bookmarks` mode only on Lilith, cameraMoving reset per output, canvas
  reveal strip only under the strip, lock IPC y/exitY.
- Bench (sandbox, 30 s, same driver; JSON in `docs/reports/lilith/bench-canvas-sandbox-*`):
  session CPU idle 5.28→0.42 %, panels 12.3→11.35 %, pan/zoom 2.64→1.19 %, theme 5.47→4.91 %,
  bookmarks 5.41 % (new). Live wallpaper cannot run in the sandbox (mpvpaper needs the user
  bus): measure in the real session after deploy.
- Not tested: rename by typing (no virtual keyboard in the kit), Escape after a click, real
  144 Hz frame pacing, multi-monitor.
- DEPLOYED 2026-12-12 15:43 with the user's OK: shell (backup `20261212T154243-119269-deploy`),
  lilithctl + mugen-display (`make native-install`), lilith 4acbf28+15 (`lilith.prev` kept).
  Live shell did NOT switch: a hot reload fired mid-copy (qmldir before CanvasBookmarks.qml),
  failed, and Quickshell stopped picking up changes; the old generation keeps running. Takes
  effect at the next Lilith login (new compositor + new shell together, by design). Pending
  after login: check the bar live, Super+1-9 marks, live-wallpaper bench, 144 Hz pacing.
  Rollback: `scripts/lilith/build.sh rollback`, `make native-rollback APPLY=1`,
  `make rollback ID=20261212T154243-119269-deploy APPLY=1` (shell), then re-login.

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
Mugen Game Mode (only `lilithctl animations`), Feral GameMode, driver 620.85, Mesa, sniper.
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

### LitMugen: shell optimization + Hyprland removal (Astra → Claude, 2026-12-14) — done 2026-12-15, uncommitted
Astra (Codex) removed the obsolete shell features, fixed lock focus, restored Caffeine and compacted
Settings; Claude resumed after the usage limit, removed Hyprland from the repo (D34) and installed the
gamma-only `mugen-display`. Details and numbers: `MUGEN_SHELL_OPTIMIZATION_HANDOFF.md`,
`HYPRLAND_PURGE_HANDOFF.md`. Uncommitted. Pending, in order (user): `./deploy.sh --activate-lilith
--apply` + re-login; `scripts/lilith/purge-hyprland.sh user --apply`; `sudo
scripts/lilith/purge-hyprland.sh system --apply build/litmugen-packages/mugen-shell-0.1.0-1.1-any.pkg.tar.zst`;
then the checks listed in the purge handoff.
Activation applied 2026-12-14 23:37 (release `20261214T233747-vGVETR`), effective next login.
Login verified 23:48; user phase 23:51; system phase 2026-12-15 00:03 via pkexec: Hyprland removed,
LitMugen the only SDDM session (`HYPRLAND_PURGE_HANDOFF.md`). Migration complete; uncommitted.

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

## Shell repair + performance audit (2026-12-10): deployed, uncommitted

Done, deployed and verified live; full write-up, numbers and rollback in
`docs/reports/2026-12-10-shell-repair.md`, rules in `docs/DECISIONS.md` D13 (theme defaults vs
settings) and D14 (measured, no-compromise performance work). Symbiote liquid follows the theme;
crimson no longer overrides settings; greyscale text AA pinned in every entry file; brightness is
read on kernel uevents and the battery with one `cat` per poll (42 → 6 process launches/min);
crimson detection runs beside matugen (no double accent cross-fade). User state restored
(wallpaper `772768.png`, dark, `settings.json`/`display.json` identical to the checkpoint).
Checkpoint: git ref `refs/checkpoints/20261210T030307`, `~/.local/state/dotfiles/checkpoints/20261210T030307/`.

Follow-up, deployed: no bar outline on any theme (Settings switch removed).
Bar layer shrink at rest + Hyprland layer geometry animation off (−13 points compositor GPU in A/B):
dropped. Deployed twice, reverted twice; the second time the user's recording showed the bar squashed
into an ~8 px strip for a frame at each shrink, a layer-shell resize race QML cannot avoid (report).
Live is grow-only with default layer animations; the repo matches except a comment in
`windows/Bar.qml` (next deploy carries it).
Open: (1) only a Quickshell or Hyprland change could make a layer shrink clean; not pursued.
(2) Ambient motion still costs ~18–21 % shell CPU, mostly the fixed price of a 144 Hz frame; only
fewer frames would cut it (rejected). Blob shaders add ~2.4 % (combining them: not worth it).
(3) Nothing is committed; commit in logical pieces when the user asks.

## Native display engine + Night Light (2026-12-10): deployed, uncommitted

Done and verified live: `mugen-display` (Rust, `native/`) drives `hyprland-ctm-control-v1`; unit
enabled in the graphical session; hyprshade timer disabled and its autostart removed (files kept,
rollback in `docs/INSTALLATION.md`). Bar button, panel and previews deployed and checked in the
running shell (grim captures). Root cause, design and rationale: `docs/DECISIONS.md` D12; usage:
`docs/FEATURES.md`. Deploy now writes `qmldir` first (`lib/dotfiles.sh`), after a mid-deploy hot
reload registered a new singleton as a plain type (Qt keeps that per URL across reloads).

Not verified live (needs the user): suspend/resume and a real compositor restart (logic: realtime
timer with cancel-on-set, BOOTTIME jump re-commit, unit restart on failure); the NVIDIA output
path; direct scanout (off in this config, `render:direct_scanout = 0`).
Orphan: the installed `lib/DisplayEngine.qml` (pre-rename) is unused; `./deploy.sh --prune` would
remove it together with the older tray experiments.
