# Decisions

Short records; newest last. Add one when a choice would otherwise be re-litigated.

### D1 — Vendor the whole shell tree, pin upstream for packages (2026-12-09)
Quickshell runs one directory, and ~80 of ~450 files carry local changes. An overlay on top of
upstream would need a merge step on every install. The tree is vendored under MIT with
provenance in `docs/UPSTREAM.md`; the upstream commit is pinned in `upstream.env` and used to
build the `mugen-shell`/`mugen-ai`/`mugen-audio` packages (session wrapper, PAM, units, QML
plugin) rather than re-implementing them.

### D2 — Own only the Hyprland override layer (2026-12-09)
`mugen-shell-sync` rewrites the shipped Hyprland files at every login, so managing them would be
futile. The repo manages `user-overrides.lua`, `keybind-overrides.lua`, `hyprshade.toml` (read once by
`mugen-display` to migrate the schedule, D12), and generates `local.lua`.

### D3 — Copies, not symlinks, between repo and installed files (2026-12-09)
Experiments in the repo must not hit the running desktop. Deploy copies changed files with a
3-way check, backups and rollback. The one pre-existing symlink (Quickshell config → a checkout)
is respected via the `root-link` manifest option.

### D4 — Host values split into `configs/local.lua` (2026-12-09)
GPU environment and monitor modes were in the shared override file. They moved to a generated,
never-overwritten `local.lua`; the author's exact values live in gitignored `local/`.
Hybrid laptops get the NVIDIA lines commented out by default.

### D5 — TSV manifest, bash engine, no extra runtime (2026-12-09)
TSV is greppable by agents and parseable without yq/jq. The engine depends only on coreutils,
findutils, awk and sed (tested with a minimal PATH).

### D6 — Local AST graph only; QML via a side index (2026-12-09)
Graphify 0.9.129 has no QML extractor and semantic extraction needs paid API calls. The graph
is built locally (`graphify update`), QML relations come from `scripts/dev/qmlmap.py`, and
`graphify-out/` is not committed (absolute paths, cheap to rebuild).

### D7 — Drivers: propose, never replace (2026-12-09)
A working driver (module version = userspace version) is kept even if it is not the one the
table would choose (e.g. nvidia-all builds). Legacy NVIDIA branches and microcode are reported,
not automated.

### D8 — Shared agent layer: AGENTS.md + `.agents/skills`, symlinked for Claude (2026-12-09)
Codex reads `AGENTS.md` and `.agents/skills`; Claude imports `AGENTS.md` and reads `.claude/skills`.
One copy of each skill lives in `.agents/skills`; `.claude/skills/<n>` are relative symlinks (the
only symlinks `validate.sh` accepts). Codex does not expand `@file` imports, so shared rules (incl.
the RTK note) live in `AGENTS.md` itself.

### D9 — Measured stack: no semantic LSP, no proxy, no captured memory (2026-12-09)
Serena, Headroom, claude-mem and Context Mode were evaluated against Graphify + qmlmap + RTK and
rejected on evidence (docs/ai/TOOLS.md). A tool joins only with a measured gain on this repo.

### D10 — Context budget: MCP servers off by default, scripts on demand (2026-12-09)
A registered MCP server's instructions cost every session (Qt docs MCP: 2,069 tokens). Lookups
that are occasional use a script (`scripts/ai/qt-docs.sh`); advisory plugins stay disabled
until needed.

### D11 — Review gate per risk, delegates never delegate (2026-12-09)
The Codex stop-time review gate reviews every Claude turn (and blocks the stop when Codex is
unavailable), so it is enabled only for tier-3 sessions. Enforced in code: `ask-claude.sh` refuses
to run as a delegate (`AI_DELEGATE_DEPTH`), allows read-only command forms (`make` only exact, no
generic runners), accepts `--write` only in a linked worktree and never lets a delegate commit; headless Claude runs disable the Codex plugin, so the longest
possible chain is Claude → Codex → Claude. The Claude → Codex direction (`/codex:rescue`) is bound by
instruction only: the coordinator runs write tasks from a worktree session. At most three review
cycles run before a task is marked blocked.

### D12 — Native components are Rust; Night Light is a CTM client, not a shader (2026-12-10)
Every new native client, backend, daemon or system utility is written in Rust (workspace
`native/`, built by `scripts/native.sh`, installed to `~/.local/bin`); QML stays the interface and
the animation layer. No new C++, Python, Go or shell-script backends. The first such component,
`mugen-display`, replaces hyprshade: hyprshade set `decoration.screen_shader` at runtime, and every
`hyprctl reload` (matugen's post-hook on each wallpaper or theme change, Game Mode, blur) cleared
it. The engine drives `hyprland-ctm-control-v1` instead: the colour matrix lives in the protocol
client and the display hardware, so a reload cannot drop it, and no fullscreen shader runs for
Night Light. A screen shader is used only for what a non-negative 3×3 matrix cannot express
(contrast, gamma, saturation above 100 %), and the engine re-applies it on `configreloaded`.
Hyprshade stays an optional legacy package so the migration can be reversed.

### D13 — A theme supplies defaults; settings decide (2026-12-10)
The crimson palette used to pin the bar face, glass opacity, light/dark mode and
the module-background mesh, so on a red wallpaper those settings silently did nothing. Rule: a
palette (crimson or matugen) only provides colours and default faces; anything the user can set in
Settings wins on every palette (`Colors.qml`: `configuredFace`, `crimsonFaceAlpha`, `_crimsonDark`;
`ModuleBackdrop.paletteMesh`). Component-local colour sets follow the theme too: the symbiote liquid
derives its eight tones from `theme.glowPrimary` (`SymbioteSelector.tones`), reproducing crimson
exactly. New UI never hard-codes a palette colour that a theme should supply.

### D14 — Performance work is measured and must not cost quality (2026-12-10)
An optimisation ships only with before/after numbers from the same scenario
(`scripts/dev/shell-bench.sh`, QSG render timing, frame capture) and only if nothing visible changes:
no lower frame rate, blur, shadow, shader or animation quality, no slower reaction. When a change
trades one resource for another, the trade is measured and written down; a frame-level visual
regression rejects it (both bar layer shrink attempts were; report 2026-12-10). Native
helpers stay Rust (D12, mandatory for every new native backend, daemon, client or utility); an
existing script backend is ported to Rust only where profiling shows a meaningful cost.

### D15 — One shell, two looks: glass on Hyprland, raster on Lilith (2026-12-11)
The Lilith session runs the same Mugen Shell tree as Hyprland, not a fork: one deploy, one set of
scripts, `hypridle.conf` and paths shared, and Hyprland stays the recovery session with its own
look. `lib/Style.qml` picks the visual language at run time: raster under Lilith (or with
`MUGEN_STYLE=raster`), glass otherwise. Raster is the reference rice's: opaque square faces framed
by a 1 px accent rule, Gallant Raster Term, block digits, no blur, glow, mesh or liquid. Font
families and corner radii go through Style tokens; colours through `Colors.qml`, whose raster
palette is one wallpaper hue on the lightness ramp measured on the reference. Settings still win
over the palette (D13): an explicit bar surface colour applies; the glass opacity slider does not,
because Lilith draws no blur and a translucent raster face would show the wallpaper raw.

### D16 — The shell's palette is the session's palette (2026-12-11)
In the raster style the shell is the single source of colour. Its theme export
(`AppThemeExport.qml` → `apply-app-theme.py`) writes the same tones to Lilith (runtime palette
file + `lilithctl reload-colors`, patch 0001), to foot (`colors.ini`), to cava, to the wallpaper
(ASCII art as on the reference, rendered once per wallpaper and palette and shown on Lilith's
canvas so it keeps zoom/pan parallax; videos get the same rows from a GPU shader in mpv whose
parameters change over IPC) and, as before, to GTK and Qt. Nothing restarts the compositor.
Matugen stays the wallpaper analyser; the rice's pywal compiled into the binary is not used.

### D17 — Lilith is controlled through one socket, extended by small patches (2026-12-11)
Mugen needs state (tags, focus, fullscreen) and commands (focus, place, dpms, palette,
wallpaper, animations). Lilith only prints status to its start-up command's stdin, so patch
0001 adds a line-based control socket with a coalesced JSON state stream; `lilithctl` (Rust) is
the CLI, `lib/Lilith.qml` the shell side. Compositor changes are kept to that socket, three bug
fixes (monitor-rule modes, separate natural scrolling, a NULL mode in the zoom animation) and one
option (new windows open centred instead of waiting hidden for a drawn region, 2026-12-12), as
patches against a pinned commit.
The GPU policy is the session script's: render on the iGPU, add the dGPU only while a display
is wired to it, so on the internal panel the NVIDIA GPU can runtime-suspend.

### D18 — One canvas: camera bookmarks replace tags; the bar is a strip (2026-12-12)
Under Lilith the desktop is one infinite canvas. Tags stay an internal detail (`TAGCOUNT 1`); the
shell shows no workspaces and Super+1…9 recall camera bookmarks instead of tags (Shift saves,
Ctrl deletes). Patch 0012 gives the compositor a camera (canvas point under the output centre,
in canvas pixels, plus zoom): `camera`, `camera-goto` (pan and zoom animated together with
Lilith's own curves, interruptible) and a coalesced `camera` event (≤ 30/s while moving, one
exact trailing event at rest). Bookmarks are a file owned by `lilithctl` alone (atomic writes,
schema version, corrupt files set aside), announced through the socket so the shell never polls;
the shell travels over the socket directly. A bookmark is a camera, never a window layout:
nothing moves, hides or restores windows. The bar follows VXWM's: one strip at the bottom centre,
as wide as its content, raster text, the camera as `[x y]` (a click opens the bookmark menu);
panels and the tray grow upward from it. Hyprland keeps the glass top bar and its workspaces.

### D19 — Lilith fullscreen for games: present on damage, Plasma-like stacking (2026-12-12)
A frame is submitted only when the scene changed, never re-committed on every flip: a flip that
is always pending makes every game frame wait one more refresh (measured +7 ms). Rejected commits
are retried after 1 ms, then once more after a refresh. Async (tearing) flips are used only when
the client asked through wp_tearing_control and is scanned out directly. Only buffers that the
display GPU exported are scanned out directly: a PRIME buffer from the NVIDIA card is composited
by the Intel GPU, as Hyprland and Plasma do: while it was scanned out, CS2 juddered whenever its
camera moved. `lilithctl scanout on|off|native` overrides this for comparisons. A fullscreen window
covers its monitor only while it is the focused window there: Super+Tab, a notification action or
`lilithctl focus` shows the other window above the game, which stays fullscreen behind it.
Pointer constraints follow keyboard focus, and nothing is constrained while the session is locked.

### D20 — wlroots applies explicit-sync commits once the acquire point signals (2026-12-12)
wlroots 0.19 applies a commit as soon as its acquire point is submitted and leaves the wait to
the GPU. A GPU-bound NVIDIA (PRIME) game then replaced the shown frame with an unfinished one; the
Intel composition waited for it and flips missed refreshes. In play the camera juddered whenever
the mouse turned it, and `__NV_DISABLE_EXPLICIT_SYNC=1` removed most of it. In the sandbox, mpv
loading the NVIDIA card: 176–213 of 240 refreshes showed a new frame, 223–243 with the patch.
`compositor/wlroots/patches/0001` waits for the signal, as KWin, Hyprland and Smithay do;
`scripts/lilith/build.sh deps` applies the patches after fetching the pinned tag.

### D21 — Lilith projects surface trees in the compositor (2026-12-13)
Patch 0029 keeps xdg geometry, subsurfaces and popup offsets in native units. Lilith projects
the clipped buffer edges on camera changes and after wlroots processes each surface commit.
Picking inverts the resulting integer destination before checking the surface input region.
A grab uses the same mapping outside the buffer. X11 menus use the offset from the owner's
X root position, which can differ from its current position on the canvas. Independent
override-redirect windows and fullscreen clients retain native coordinates.
Regression checks are in `scripts/lilith/test-canvas.sh` and `scripts/lilith/test-fullscreen.sh`.

### D22 — Lilith resolves contacts during window inertia (2026-12-13)
Patch 0030 sweeps managed windows in canvas coordinates after a throw. All windows share
the exponential decay clock, so each flight is linear in integrated time. The first contact
transfers normal momentum according to window area. Touching chains settle together and
stationary monitors skip the solver. Existing overlaps, pointer grabs, magnetic resizing
and camera motion retain their own semantics. Non-floating and sticky X11 windows stay
fixed on impact. Run `scripts/lilith/test-inertia.sh` to exercise the solver without a display.

### D23 — Held and new windows push the others through the same solver (2026-12-13)
Patch 0031 extends the 0030 solver rather than adding a second one. A Super-dragged window
is a driven body: each motion event sweeps its path without friction, and what it meets
moves with it, at most at the smoothed velocity a release would measure. Contacts with a
driven body are inelastic, so a push neither bounces nor builds up speed. Super+Ctrl+drag
passes over windows. On its first placement only, a new toplevel keeps its box, and each
window it covers glides out through the side planned on a copy of the scene: the side that
frees it, adds no overlap and sweeps the least area. The plan ignores the camera, so zoom
and position cannot change it; coincident windows leave along the shorter axis. Dialogs
with a parent and shell windows never collide. `scripts/lilith/test-physics.sh` checks both
in the headless sandbox. Patch 0032: a window still leaving is carried by the next one that
leaves the same way. Without that, a quick run of new windows left two in one place, because
an overlapping pair never touches in a sweep. A quick run now ends as a slow one does.
Patch 0033 (after an independent review): that ordering runs on every step, for every
overlapping pair of driven windows moving the same way, so a speed from an impact or a faster
window behind cannot slip through either; the one ahead always gets the speed, so a pair never
passes through itself. A solver model of random bursts went from 46 to 3 in 3000 runs ending
with an overlap. The 3 left are a window that stopped while still overlapping its neighbour
and was then shoved into by a third: catching them would mean pushing windows at rest, which
could move the new window, so they stay.

### D24 — Native fullscreen follows focus on the canvas (2026-12-13)
Patch 0034 changes the stacking part of D19. A background fullscreen scene is disabled
so it cannot take input through gaps between windows. The client stays mapped and fullscreen.
Directional searches use its saved canvas box, already translated by `canvas_translate`.
Bookmarks still store camera coordinates. When crossing fullscreen on the selected output,
the first window in focus order containing the destination centre gets focus. Empty space
releases the game. The shell uses `fullscreen_presented` for the bar and wallpaper.

### D25 — X11 picking follows the window under the pointer (2026-12-13)
Patch 0035 completes D21 for rootless Xwayland. Xwayland adds the surface-local point to the
window's X origin, clamps it to the X screen and picks the X window there by X stacking.
Origins stay where they were last configured, so a window drawn elsewhere could take the click.
When a managed X window gets the pointer by crossing or refresh, Lilith keeps its root point on
the X screen. X windows overlapping it in X move to their canvas offset from it, and it is
raised. Under a fullscreen window they leave the X screen instead. Fullscreen origins,
override-redirect windows and keyboard focus are untouched. Motion moves a window only when its
point leaves the screen. Check: `scripts/lilith/test-pointer-routing.sh`.

### D26 — One X geometry rule for menus, drags and edge fits (2026-12-14)
Patch 0036 closes the three gaps D25 left in the same mechanism. A managed X window moves with
its override-redirect windows, which its client placed at offsets from it and Lilith draws at
those offsets, so another app's menu or tooltip no longer covers the point. While a held button
keeps the pointer on an X window, the X windows at its root point and the one drawn under the
cursor take their canvas offset from it, and that one is raised: an XDND source finds the
window drawn there. A window is moved only as far as the clamp puts the point. Xwayland reads
input before the X requests sent with it, and any other move left the point displaced until the
next motion. A click in the same input batch as the motion that moves a window is still read
with the old origin. Pinned to the screen edge, a window then moves by each motion step until it
fits. Check: T12–T14 of `scripts/lilith/test-pointer-routing.sh`.

### D27 — The cursor theme is completed, not the compositor patched (2026-12-14, replaced by D46)
`hand-of-evil` lacks CSS and legacy names (`default`, `help`, `move`, `nwse-resize` …).
libXcursor and Chromium then take the name from the theme called `default`, which inherits
Adwaita, and wlroots shows no cursor for those cursor-shape names. `scripts/cursor-theme.sh`
links each missing name to the theme's own equivalent and points the user's `default` theme at
it, and sets the gsettings cursor that GTK 3 reads on Wayland. The Lilith session exports
`XCURSOR_THEME`/`XCURSOR_SIZE` only when the theme is installed, as the Hyprland overrides do.
The theme itself is not shipped. Lilith's cursor manager, hardware cursors and the rule that
only the client with pointer focus sets the cursor are unchanged.

### D28 — Equibop stays outside the canvas (2026-12-14)
Patch 0037 reparents the original window and its menus above fullscreen. A separate list
keeps the canvas focus order, geometry and collision set intact. The same glide solver
integrates one body in output pixels. XWayland uses its own root hit test even for hidden
scene nodes, so the window moves off the X screen on hide. A transient ConfigureNotify
observer prevents entering it at its old X origin. An explicit X game grab is never revoked.
Six temporary palette cuts track the border during toggles. They own no input or texture.

### D29 — Temporary slices for window transitions (2026-12-14)
Patch 0038 uses the existing CloseAnim lifecycle in Lilith. Eighteen asymmetric bands
sample the same client texture with distinct source boxes, offsets, height and opacity.
The first sampled frame lets a terminal replace its initial clear buffer. A close can keep
the opening bands after dropping the client and frame listener. The scene owns all buffer
references and releases them on subtree destruction. Unsupported buffers or more than
256 nodes fall back to the live window. No new renderer, FFI, timer or texture cache is needed.
On unmap, the next client regains keyboard focus without covering the disappearing fragments.
The pointer returns after the last fragment, including when Game Mode cancels the effect.

### D30 — Two-axis window fragmentation (2026-12-14)
Patch 0039 partitions the existing 18 rows into 60 uneven regions. Adjacent rows share
some boundaries to form tall columns. Time-based transforms drive each region, including
its border and subsurfaces. Small repeated samples use the same client texture. Their UVs
stay fixed. Clipped, premultiplied masks use the current accent and lighter variants.
Mandatory nodes count against the 256-node limit first. Optional repeats and masks use
the remaining slots. All nodes share the original scene subtree lifetime and input shield.
Game Mode uses the existing early exit and cancellation path. The renderer and Equibop
transition stay unchanged.

### D31 — Native Spawn Region (2026-12-14)

0040 reuses CurSpawnRegion and the dynamic palette. Opted-in key actions hold their
static Arg until Super release or the end of a drag. Each request uses a wlroots
activation token with its existing expiry and matches the new principal surface by
launch session or forwarded token. A pending rectangle cannot capture the next
unrelated map. The optional outline lives outside the input layers below the lock.

### D32 — Flat, multidirectional Cyberpsychosis (2026-12-14)

0041 removes the centre fold and per-piece scaling of the main content. Each scene
buffer stores its original display-space crop. A time-based pose controls displacement,
local UV distortion and edge erasure. Only the camera changes overall magnification.
The existing temporary tree owns every node and retains client buffers until teardown.
The original input shield, current accent, Game Mode cancellation and frame path still
apply. This is internal Lilith C code, with no new renderer or runtime component.

### D33 — Cursor theme: Skyrim by ru5tyshark, 24 px (2026-12-14, replaced by D46)
Replaces hand-of-evil (D27) everywhere the name was set: Lilith session, Hyprland overrides,
GTK 3/4, gsettings, the user's `default` theme and `environment.d`. The theme has 24, 32, 48
and 64 px; 24 is the small size asked for and an exact match, so no scaling. Its archive links
17 names to the author's home; `scripts/cursor-theme.sh` now makes those relative. The old theme
stays installed, so going back is a rename in those places.

### D34 — LitMugen is the only session; Hyprland removed (2026-12-14)
Lilith + Mugen Shell runs everything the Hyprland session did (D15–D17, D27–D32), so keeping
Hyprland only cost an extra code path in every script, a second Night Light backend and a
package set that pulls in a compositor nobody starts. Removed from the repo: `config/hypr`, the
Hyprland reload type, `gen-hypr-local.sh`, the hyprshade units, `lib/Hypr.qml` and every
Hyprland branch; `mugen-display` keeps only wlr-gamma-control (saturation, contrast and gamma
stay in the preview: Lilith has no colour-matrix protocol, and adding one would touch the
presentation path, which is frozen). No compatibility layer. The upstream `mugen-shell`
package is rebuilt without its Hyprland dependency, config data, `mugen-shell-sync` and
session (`pkgrel=1.1`), keeping the lock's PAM file and units. hypridle and hyprpolkitagent
stay: they speak ext-idle-notify and polkit and work under any compositor; hypridle keeps its
own `~/.config/hypr/hypridle.conf`. The machine-level removal is
`scripts/lilith/purge-hyprland.sh` (dry run by default, backups outside active paths, refuses
if the cascade reaches a package the session links or execs: `xorg-xwayland`, `seatd`,
`xcb-util-errors`, `wayland-protocols`). Attributions and history are kept.

### D35 — One theme engine; manual themes in settings.json (2026-12-15)

The theme choice (Automatic, Crimson Red, Rofacale) is one key, `appearance.theme`, in the
existing `settings.json`, and `Colors.qml` derives the single effective palette from it and the
wallpaper facts. Every shell process reads the file through its own `Colors` (inotify watch, no
polling), so no IPC, daemon or second store is needed. A named theme makes `change-wallpaper.sh`
skip matugen and the red detection; Automatic regenerates once on return
(`--refresh-palette`). Crimson Red is the pre-2026-12-15 red theme restored from the first deploy
backup of that day; Rofacale is the Black Crimson set made the same day, and Automatic keeps it
for red wallpapers. kitty stays a static config with the Crimson Red colours plus one
generated include for themes that bring their own kitty set.
Fixed hue themes are catalog presets (hue, chroma, lift) fed to the same `rasterTone` ramp the
wallpaper drives, not a second generator.
Paper (2026-12-17) are fixed sets like Rofacale plus one role, `ink`, for the wallpaper: the
same ASCII rendering, glyphs printed in the ink on bare paper. Inverting the luminance and keeping
the faint cell ground (the first attempt) left flat tinted blocks; a duotone/dither print (the
second) lost the raster look, so both were dropped. The light polarity rides on
`Colors.lightTheme`, not on the removed Dark Mode setting.

### D36 — Names: Rofacale and Birthday (2026-12-18)

The project is published as Rofacale (Beta). The compositor, a fork of Lilith, is called
Rofacale; the shell, based on Mugen Shell, is called Birthday. "LitMugen" is retired. The rename
covers the README, the agent notes and the docs only: binaries, paths, packages, units and the
`lilith`/`mugen-shell` directories keep the upstream names, because the live session, the deploy
manifest and the rollback history depend on them. Renaming them is separate work. The Rofacale
colour theme (D35) keeps its name.

### D37 — Passive session accounting (Stage 01)

[Sentinel](SENTINEL.md) is an on-demand Rust workspace tool. Keep it out of the
installed session. Global RAM uses MemTotal minus MemAvailable. Process PSS,
kernel categories and DRM clients are overlapping diagnostics. Keep raw measurements
private, isolate active scenarios and compare matched, repeated observations.
The experimental end target is independent of the regression policy.

### D38 — Lock ownership and shell lifetimes (Stage 02)

Run the themed terminal in the separate Quickshell session-lock process. The
idle sleep action must reach that process while the compositor reports secure.
Keep the logind preparation hook independent of the request to sleep. See
[the upgrade notes](PULSE.md) for existing user-owned idle configurations.

Use synchronous inline components for IPC and first-frame readiness. Keep pages
until their exit and outstanding writes finish. Leave the bar surface, live event
sources and capture owners in place. Measure allocator policy separately, opt in
per user unit and exclude the sample from the deploy manifest. Hardware acceptance
requires a matched clean desktop and physical presentation checks.

### D39 — Private Quickshell runtime for Mugen

When the packaged release and installed Qt disagree, build the verified
release with matching Qt and the same runtime features. Use a versioned user
prefix, an explicit service override and a shared executable lookup for IPC,
detached windows and session locking. Keep the distribution executable and
desktop search path intact. Recheck the private build after Qt upgrades.
The runtime and allocator overrides are independently reversible. See the
[operator steps](PULSE.md#private-quickshell-build).

### D40 — Wayland idle and logind delay ownership

Replace hypridle in the user session with `mugen-idle`. Its native Rust
event loop holds a logind delay inhibitor until the Wayland lock is secure,
re-arms on resume and consumes the existing shell settings via inotify.
Keep the locker outside the lifetime of the idle unit. D34's compositor
migration stands. The legacy idle dependency is removed from the next
filtered package. See [the lock lifecycle](PULSE.md#lock-first).

### D41 — Event-led shell sources, measured polling kept

Replace a poll with an event only when the event is reliable and the result costs
less in total, helpers included. The countdown re-arms on second boundaries;
audio reads one JSON snapshot per `pactl subscribe` burst; music extrapolates the
playhead and re-reads it only when it drifts, on `Seeked` or on a player change;
wallpaper thumbnails sync only when the listing or a modification time changes.
Battery keeps its 10 s sysfs read: a cold read is an ACPI EC round trip under any
mechanism, and UPower would add a resident system daemon. Never trade a cheap
timer for a resident process, nor lower a refresh rate, precision or animation.
Measure with `mugen-sentinel pulse` on alternating trees. See
[the Stage 03 delivery](CORTEX.md).

### D42 — A deploy ends with one explicit reload of the complete set

Quickshell's file watcher is not a transaction: it reloads on the first content change and can
miss files written during that load. A deploy therefore holds the watcher
(`Quickshell.watchFiles = false`), writes the whole set, asks for `Quickshell.reload(false)` and
waits for a completed load. All of it goes through the shell's own IPC (`shell hold|release|
reload|status`). There is no extra process, no polling in the shell, and no artificial edits to
sources. A failed load keeps the previous generation running and fails the deploy. A hold is
released on any exit and expires by itself after 120 s. A shell older than this control cannot
be held. It gets its root `shell.qml` last, once its own load of the earlier writes has finished;
that file is what brings the control. State that must survive a hot reload
lives in a ShellRoot-level `PersistentProperties`, as Caffeine does now. It does not survive a
process restart or a new session. A `reloadableId` on a window nested in another window
crashed this Quickshell on reload, so do not use one there. See [DEPLOYMENT.md](DEPLOYMENT.md#quickshell-one-reload-of-the-complete-set).

### D43 — Cortex keeps ownership and lifetimes in the shell

The bar unmaps in fullscreen. Give the inhibitor a mapped single-pixel bottom layer
owned by a short-lived Rust client. A confirmed request keeps the Qt anchor hidden.
Retain that anchor for compositor incompatibility or client failure. The request
survives a reload via D42 and expires with the shell. Lock and sleep policy stay in
`mugen-idle`. No new unit runs at login.

Keep one event-driven libpulse connection for device state and commands. This
Quickshell build omits virtual sources and active port names from its PipeWire API.
For players use its existing MPRIS model, plus an occasional direct Position read
while visible because a cached playhead cannot detect an unannounced jump. Do not
activate UPower in a session where it would otherwise be absent. Measurements,
fallbacks and limits are in [Stage 04](ECLIPSE.md).

### D44 — The login is an SDDM theme fed by the shell's export

SDDM runs its greeter as the `sddm` user, which cannot read the home, and the shell has no root.
So the theme (`greeter/lilith-mugen`, Qt 6) reads fixed files from `/var/lib/lilith-mugen-greeter/`,
a directory the user owns. `apply-app-theme.py` rewrites them on every export: the palette, the
clock and motion settings, and the ASCII data (brightness per cell, the glyph atlas, the finished
picture). A shader draws the ASCII live from that data, so the intro can print it and a failed login
can tear it, and at rest it costs no frames. The still picture is the fallback. A static picture
under QML masks was simpler but leaves the ASCII a photo. `scripts/greeter/greeter.sh` installs it
in one pkexec prompt. Root gets what it installs as a stream made by the user. It backs up
material-you and then removes it, together with the three Qt5 packages only it used. `rollback`
brings both back. See [GREETER.md](GREETER.md).

### D45 — Lilith draws Mugen Parasite itself

The cursor is a 24 px creature that never stops moving and turns into every other
shape. An Xcursor theme cannot do that: it holds loops, not transitions, and
wlroots renders each image on the GPU. So the generator writes indexed sprites
once, a palette is 44 bytes, and Lilith computes the metamorphosis and writes the
cursor plane with the CPU. This replaces the settling blade of version 4, whose
idle cost came from that render pass. A metamorphosis is a density field of drops
rather than moving pixels: that is what makes it viscous, at 24 fps and 17 µs a frame.
Client artwork, hidden cursors and pointer constraints keep their owners. Images
that clients load from this same theme are recognised by their drawing. Game Mode
stops the clock inside the compositor. Static Xcursors remain for clients and as
the fallback. Installation is opt-in and reversible. See
[MUGEN_PARASITE.md](MUGEN_PARASITE.md) for the design, limits and measurements.

### D46 — Mugen Parasite is the only cursor (2026-12-21)
Steam showed the archived Skyrim theme: under X11, GTK and Chromium take the cursor from
`settings.ini`, not from `XCURSOR_THEME`. Every place that names a theme now names
Mugen-Parasite: the session, GTK 3/4, gsettings, `environment.d`, the user's and the system's
`default` theme and the login. The Skyrim theme and `scripts/cursor-theme.sh`, which completed
themes like it, are gone. The generated theme has every name they had.

Steam also froze the creature. wlroots writes an image of the same size into the texture it
already has and keeps naming the first buffer as the source, so Lilith judged an X11 program
by the cursor before. Lilith now identifies each image as it arrives (patch 0044) and
remembers the drawings of the last four versions.

### D47 — Real Wall is drawn inside Lilith by a Rust library (2026-12-21)
The background has to turn with the canvas in the same frame and cost nothing at rest. A
Wayland client would be one more process, would see the camera one frame late and would hold a
surface in fullscreen. So `native/real-wall` (Rust) is linked into Lilith and patch 0045 only
hands it camera movement and the visible region. The scene is traced on the CPU at one ray per
character, under 0.1 ms. The first version uploaded the object and two star layers as textures and
blended them over the whole screen: 2 ms of GPU per moving frame. Now wlroots patch 0002 lets a scene
node paint itself inside the render pass, and the library replaces only the characters and stars that
changed in that buffer. The price is a second wlroots patch, which only adds to its ABI. Its colours come from the palette Lilith already
reads, so a theme change needs no message of its own. The shell owns the choice and unloads the
wallpaper's services meanwhile. The eye is the one object that also follows the pointer, as in its
reference video: it draws while the pointer moves and nothing once it has arrived. See
[REAL_WALL.md](REAL_WALL.md).

### D48 — Layout history lives in Lilith, its logic in Rust (2026-12-22)
Only the compositor sees a gesture whole, with the windows it pushed and the moment they rest, so
the history cannot live in the shell. `native/spatial` holds it without knowing about surfaces,
which lets `cargo test` check it against a model; patch 0048 translates. `native/lilith-parts`
joins it with Real Wall in one static archive, because two would each bring a copy of std. Looking
around is not a step: undo would otherwise mostly undo pans. See [CHRONOS.md](CHRONOS.md).

### D49 — A group is a membership, not a container (2026-12-22)
Lilith keeps which windows belong together and moves them by the same step; no offsets are stored,
so nothing can disagree with where the windows are. One group per window rules out cycles. Folding
hides the windows but leaves them mapped and in place. A visit blocks the pointer instead of
replaying anything, because a click that reached the visited window could not be taken back.
See [NEXUS.md](NEXUS.md).

### D50, D51 — Withdrawn (2026-12-22)
Gravity (a planned layout instead of the live push) and Morphosis (cards for unreadable windows), see D56.

### D52 — Scene changes of one step are one update (2026-12-22)
wlroots walks the whole scene for every changed node. A window is some fifteen nodes, so a camera
step cost grew with the square of the windows. wlroots patch 0009 adds hold and release: positions
change at once, visibility and damage are worked out once at the end. Lilith holds the scene for
the animation steps of a frame, a camera step and one window's pieces, never across a commit.

### D53 — A wormhole is a visit and a Chronos step, nothing more (2026-12-22)
Looking through one reuses the visit of Nexus, sending takes the nearest free place and is a
step of Chronos. No live picture of the far end is shown: it would have to be rendered all the
time and could show what the user did not mean to show. See [WORMHOLES.md](WORMHOLES.md).

### D54 — Withdrawn (2026-12-22)
Instinct (a place offered to a new window from rules and habits), see D56.

### D55 — Whoever is being served is freed last (2026-12-22)
A request can end in an event for everybody, the asker included, and a full socket used to free it in the
middle of its own request. The broadcast now only marks it and the reader frees it. In the same spirit
outlines are drawn only from the plan they were made for, and locking the session ends any drag
and any grab of a menu or a drag and drop, whose client went on reading the keyboard. What a
client declares opaque is scaled inwards with its window, never outwards. See `scripts/lilith/test-audit.sh`.

### D56 — Gravity, Morphosis and Instinct are gone (2026-12-22)
The user wanted none of them: the live push stays the one way of making room, zooming out only scales, and
a new window opens where it opens. Lilith patches 0050, 0051 and 0054 were taken out of the series, not
reverted by a later one, so their numbers stay free. What Wormholes needs of it, the shortest step to a
free place, is `native/spatial/src/room.rs`.

### D57 — The shell is Birthday, on its own, and printed like the eye (2026-12-22)
Supersedes D1 and the part of D36 about names. The user wanted neither to start from nothing nor to
go on carrying Mugen Shell, so it was cleaned, cut loose, redrawn and renamed, in that order.

- **On its own.** Nothing is merged from upstream and none of its packages is needed: the audio
  module, the calendar tool, the units, the palette templates, the zsh snippet and the PAM file live
  here (`docs/UPSTREAM.md`). The MIT notice stays.
- **The PAM file is part of the shell** (`pam/unlock`), so the lock cannot be left without one by a
  package that goes away; `/etc/pam.d/swaylock` is the second choice.
- **One exception to D12:** `native/qml-audio` stays C++. A QML type is a C++ class, and a Rust
  bridge would add a framework to save three hundred lines. The shell loads it through a `Loader`,
  so a missing module costs the spectrum and nothing else.
- **The look** is the eye of Real Wall: characters, five inks, 15 steps a second and nothing at rest
  (`docs/DESIGN_SYSTEM.md`). One shader pass per character and one to print, no layers.
- **The name** is `birthday` in paths, units, programs, variables and windows. What other programs
  have saved or compiled in still answers to the old one through a link or a two-line script:
  `~/.config/quickshell/mugen-shell`, `mugen-lock.sh`, `mugen-shell-ipc.sh`, the old config, state,
  cache and data folders. Left with their name on purpose: the cursor `mugen-parasite`,
  `mugen-sentinel`, the greeter and session `lilith-mugen`, the GTK theme `MugenShell`, the theme ids
  and CSS variables of Legcord and Equibop, `~/.config/kitty/mugen-theme.conf`,
  `~/Pictures/mugen-screenshots`, `~/.local/opt/mugen-quickshell` and `.mugen-versions`, which holds
  the way back.
- **The texture atlas of Qt is off** (`QSG_ATLAS_SIZE_LIMIT=1` in every entry): the shaders take
  their pictures out of it, so it was 6 MiB of graphics memory for nothing.

### D58 — The shell is one native program, nothing but characters (2026-12-23)
Supersedes the look and the C++ exception of D57, and everything about reloading Quickshell. The user
rejected the shell printed like the eye: nothing in it may have to do with an eye, no icons outside the
tray, everything code and ASCII, rotten flesh, as cheap as possible, without Quickshell if that helps.

- **Why not Quickshell.** Qt, a QML engine and a scene graph cost 111 MiB at rest to show one line of text.
  `native/birthday-shell` shows it with about 2 MiB, no GPU client and no wake-ups but the clock's. Nothing in
  the new look needs a toolkit: a cell is four bytes, and a frame paints the cells that differ.
- **The crates** are the ones the workspace already had plus libxkbcommon, libdbus and libpam, which
  the compositor, the session and the login bring anyway.
- **The lock is a process of its own**, and PAM another. The compositor keeps the session locked if either
  falls over; only a verdict of PAM opens it. A service that is missing refuses to lock rather than
  lock for good.
- **Keys on the number pad.** `/ * - .` with Super were asked for; `/ - .` of the main row already had an
  action, and on the pad the four stand together and are free.
- **What went:** the icons, the settings window, the sound spectrum, the Runes font, `native/qml-audio`,
  `qmlmap.py`, hot reload and the machinery of the deploy around it, the tests of all that.

### D59 — Nothing on the machine is called Quickshell any more (2026-12-23)
The user asked for the native shell to be installed and every trace of Quickshell to go.

- **Paths.** The shell's scripts live in `config/birthday/shell`, installed as `~/.config/birthday/shell` (a link to
  the release). `birthday-shell`, `birthday-idle` and the compositor's keys have that path compiled in. Shell
  windows have the app ID `birthday`, the bar the layer name `birthday-bar`, matugen writes the template
  `birthday-colors.json`.
- **One link outlives the change.** A compositor that is running keeps its old keys until it ends, so the activation
  leaves `~/.config/quickshell/mugen-shell` as a link. `startup.sh` removes it at the next login and it does
  not come back. A compositor built before this decision has no shell keys after that.
- **The activation still knows the old places**, to move another machine over. It has no part in this one.
- **What went from the machine:** the packages `quickshell`, `mugen-shell`, `mugen-ai` and `mugen-audio`, the private
  Quickshell build, the QML releases, their caches and crash dumps. The QML shell is only in git (`2a39c66`).

### D60 — The bar and its panels are one body (2026-12-23), redone by D61
The user liked the native shell but not that a panel was a window that appeared over the bar: under Quickshell
the bar itself had grown into it. It has to deform again, like a symbiote, near 3D, in characters, and cheap.

- **One surface.** `birthday-bar` is all there is. It takes the size that the body needs in the same commit as
  the first frame of that size, so nothing jumps, and it is as small as the line again when closed. While it is
  open it lies on the overlay layer and may take the keyboard; its input region is the panel, so that
  tentacles are in nobody's way.
- **A shape is a mapping, not a drawing.** Every cell of the screen looks up its place in the flesh at rest,
  through springs that hold the edges, and is lit there. That is what keeps the text of the tissue whole
  while it stretches, and what makes a frame cost about 0.7 ms for the largest panel, on one thread.
- **No GPU.** The look is letters of 6 by 9 pixels; a shader would bring back a GPU client at rest for it.
- **Frames follow the monitor** while it moves, and slow down to 24 and then 12 a second once it is open.

### D61 — The bar is made of guts, and every panel is another shape of them (2026-12-23)
D60 had one surface but still two things: a quiet line, and flesh that was grown for a panel and came out from
behind it. The user saw organs laid over a bar, and one size and one animation for everything.

- **The same guts, always.** `Flesh::grow`, which laid new tissue for each panel, is gone. The body has its guts
  from the start; the bar is the smallest shape of them and a panel a larger one. The line is not kept under a
  panel: it is swallowed, as the bar of the Quickshell shell lost its content when it deformed. The test
  `body::tests::words` holds that no letter of the bar can be read in between, and every letter at rest.
- **Geometry each frame, not a mapping.** A stretched picture of tissue cannot bunch up or part. Tubes with a depth
  buffer over at most 170 by 60 characters cost 0.3 ms for the bar and 0.6 ms for the launcher.
- **The bar moves at 24 frames a second**, as the user asked. That is about 1 % of one core, against none before.
  It rests when it cannot be seen, and in Game Mode.
- **Sizes come from the words.** The fixed frame of 102 pixels a side is gone, and layouts were drawn again:
  music is 650 by 150 pixels where it was 852 by 468.
- **The bar is 63 pixels high** and keeps 59 for itself (36 and 40 before): fewer than seven rows of letters cannot show a gut.
- **`0x43` and `0x52`** are C and R, by the user's wish, with their `%`.
- **A recorder that does not start says so in the bar** (`rec: ENOEXEC`, `rec: EIO`): with a key there is no panel to say it.

### D62 — The letters are cut into the flesh, and the bar leaves as a rat king (2026-12-23)
The user kept D61 and named what was wrong with it: the clock was white, dead gaps between the letters made them look
laid on, tray icons were pictures and the cover of a song was not one, two keys acted instead of opening, and settings did nothing.

- **No holes under words.** A letter of the bar replaces dots of the tissue, not the tissue: it has the colour of
  muscle or gut, a wet upper edge and one pixel of shadow, and the glyph beneath goes on behind it. Only what is new is pale.
- **Tray marks are letters**, the cover is the real picture: the user's choice, against "no pictures" of D58.
- **`Super+.` and `Super+/` open the panel.** `recorder toggle` and `night toggle` mean that now, because the
  compositor has those words compiled in. `recorder start` and `stop` remain for scripts.
- **Auto-hide is a swarm** (`swarm.rs`): the bar tears into eight pieces that crawl down and apart, and they come back
  with scraps and knot themselves together. The strip that stayed visible is gone; a hidden bar draws nothing.
- **A setting that does nothing is not shown.** Each line was pressed and its effect looked at. `animations.speed` reached
  only the login: it now drives the shell, the lock and, with Lilith patch 0057 (`animations SCALE`), the windows and
  the camera. `durationMultiplier`, `typeToSearch` and `launcher.date` had no reader and are gone. A page lists only
  what applies: a drawn wall has no video speed.
- **A busy compositor ended the shell.** `flush` answers `WouldBlock` when the socket is full, and the shell, the lock and
  `birthday-idle` took it for an error. They wait for room now (`main.rs`, `soon`).
- **Removed**: the Legcord theme and its font (not installed), the script with the name from before D57.

### D63 — A frame of the bar costs the compositor more than the bar (2026-12-23)
The user saw `0x43` at 1 % where it had been 0. Measured with the eye behind it, `balanced`, 60 Hz sandbox, in percent of one
core: the bar took 4.3, of which 2.4 were its own and 1.9 the compositor's; now 1.6 (0.9 and 0.7). Hidden, under a fullscreen window,
locked or with reduced motion it was and is 0. `0x43` is the whole machine, rounded: shell, compositor and all else.

- **Fewer frames, not cheaper ones.** Most of what a frame costs the compositor is the same however little changes. At rest the bar
  goes at the 66 ms of the eye instead of 24 a second; 24 come back while the pointer moves over it.
- **One frame for both.** Lilith patch 0058: a step of the wall that is nearly due goes along with a frame that is
  drawn anyway, and waits up to a quarter of its pace for one. `lilithctl debug` counts them (`shared=`).
- **Every second frame of a fast monitor** while it changes shape: 72 a second on 144 Hz. By slots of two
  refreshes; a clock of its own drifted between 10.8 and 13.5 ms.
- **The same picture for a third of the work.** `Stamper` keeps only which piece is on top, eight characters at a time, and
  lights each once; `paint` lays whole lines of a letter; damage is a few rectangles. 263 to 82 us for a frame of the bar.
- **What is left of Mugen Shell is gone**: the checkout, its caches and settings, the links of D57 and the code that moved a
  desktop from it or from Quickshell (`lib/lilith-activation.sh`, 319 to 209 lines). Releases live in `~/.config/.birthday-versions`.
  A release from before cannot be restored. Still called Mugen because they are in use: the cursor, the GTK and icon
  themes, the login session, `~/Pictures/mugen-screenshots`.

### D64 — It has weight (2026-12-23)
The user asked for better animations at the same cost. Looked at frame by frame, closing was the worst: threads in a zigzag, then a
drop in 0.15 s. Opening arrived and stood still while frames went on being drawn.

- **Skin that lags** (`Body::wobble`): a wave along the 64 places of the outline, set off by what starts or stops. Where the
  outline is drawn out the guts get thin, where it is squeezed thick (`Body::full`). Neither runs at rest.
- **Closing is its own manner** (`Manner::Sink`): flesh comes from the rim over the words, then all of it falls, hits what lies there, goes
  to the sides and gathers itself. What covers the words when a panel opens comes from the rim too.
- **Slime and bits are guts**, laid in the same heap and lit alike: necks that thin, tear and are drawn in; bits that fly where it bursts.
- **It ends softly**: 24 frames a second from 0.75 to 1.5 s, where the full rate went on to 0.85 s and fell to 15 at once.
- **Cost**, three openings and closings in a 60 Hz sandbox, in user instructions of the shell: launcher 3010 to 3076 million, music 843 to 862;
  frames 602 to 573 and 575 to 558. At rest the same.

### D65 — The backlight says when it changes (2026-12-23)
The brightness panel read its value only when it opened; the keys change it from outside, so the number and the gauge stood still.
- The shell follows `brightness` in sysfs with the inotify it already has (`light::open`): any writer shows at once, without polling.
- Dragging runs one `brightnessctl` at a time and the last value wins. Before, one per step ran side by side: asked for 31 %, it ended at 37 %.

### D66 — It crawls, and it is meat (2026-12-23)
The user sent two recordings. A panel opened from the hidden bar in 0.3 s, while its eight pieces were still apart; hiding was
eight lumps on legs, which became the bar from one frame to the next. In the grey and blue themes it was not flesh.

- **No pieces.** `Swarm::crawl` moves 128 places of the one outline; `Body::drag` carries the ring there and the guts with it.
  At 0 nothing is moved, so there is no moment to swap one picture for another. Arms, tails, scraps and sinews are gone.
- **As a slug goes**: waves of contraction run through it, it gets as thin as it is long, and tears only where next to nothing is left.
- **A panel waits for the bar** (`GROWS`, `UP`): the outline used to grow to the size of the panel below the edge and came up whole, as towers.
- **Flesh has its own colours** (`theme::palette`), taken from pictures of Saya no Uta and from what rot does: red muscle, pale gut,
  olive rot, livid veins. The theme colours the veins, the letters and the wet light. Before, it coloured everything.
- **No daylight under it** (`Body::inside`): it lies on the edge of the screen.
- **Cost**, in user instructions of `film` with `FILM=none`, before and after: at rest 1367 to 1350 million, hiding and coming back 489 to
  475, two openings and closings 717 to 746 (more is drawn meanwhile), a panel from the hidden bar 205 to 206.
- The test `whole` holds it to that: no place overtakes another, none jumps, all of it is under the edge at the end.

### D67 — Every theme is another state of the same meat (2026-12-23)
D66 gave the flesh fixed colours, with 4 % of the theme in the muscle: it was meat everywhere and no theme could be told from another. The
user asked why the bar does not adapt. Before D66 the theme coloured everything, and grey or blue was no flesh.
- The muscle takes 80 % of the theme, fat 42, rot 40, veins 12; the folds are raw red in all of them. A theme without a colour is paler, a cold
  one brighter, since no colour is as strong as red when it is as dark. Worked out once for a theme: no cost.
- **The outline could be bare.** The three guts that everything lies on crawled at speeds of their own; after some minutes they lay
  together and a piece of the rim was a straight black edge. Older than D66. They crawl as one now; the test `covered` looks at 40 minutes.

### D68 — The shell prints with the inks of the wall (2026-12-23)
The user sent two recordings: with inverted colours the wall was lime or violet and the bar a black block on it; without, under a paper
theme, the wall was black and the bar a white sheet. The shell looked only at the theme, the wall also at `realWall.inverted`.
- `theme::palette` starts from `real_wall::ink::Ink::of`, the function Lilith calls, with the same arguments. The crate is a dependency for
  that one module, so the two cannot drift apart; the shell's own copy of it is gone.
- Whether letters are dark is decided by the ground (`BRIGHT`), not by the theme. On Rofacale's dark red the wall prints in black, but words
  have to shine there. The lock follows, as it has the same palette. The programs do not: they keep the theme as it is.
- **At once.** The wall got its palette 0.7 s later from `apply-app-theme.py`, after GTK, icons and kitty. The shell writes
  `~/.config/lilith/palette` itself now (`desk::colours`); the script no longer does.
- The test `of_the_wall` goes through every theme, with the wall off, on and inverted: the ground is that of the wall, every ink can be read.
