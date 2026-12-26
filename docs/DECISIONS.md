# Decisions

Short records; newest last. Add one when a choice would otherwise be re-litigated.

### D1, D2, D13, D15, D38, D39, D41, D42 — Withdrawn (2026-12-23)
They were about the shell before D58, which ran in another program and was written by others. None of it is left (D69).

### D3 — Copies, not symlinks, between repo and installed files (2026-12-09)
Experiments in the repo must not hit the running desktop. Deploy copies changed files with a
3-way check, backups and rollback. A symlink that was there before
is respected via the `root-link` manifest option.

### D4 — Host values split into `configs/local.lua` (2026-12-09)
GPU environment and monitor modes were in the shared override file. They moved to a generated,
never-overwritten `local.lua`; the author's exact values live in gitignored `local/`.
Hybrid laptops get the NVIDIA lines commented out by default.

### D5 — TSV manifest, bash engine, no extra runtime (2026-12-09)
TSV is greppable by agents and parseable without yq/jq. The engine depends only on coreutils,
findutils, awk and sed (tested with a minimal PATH).

### D6 — Local AST graph only (2026-12-09)
Semantic extraction needs paid API calls. The graph is built locally (`graphify update`), and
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
Serena, Headroom, claude-mem and Context Mode were evaluated against Graphify + RTK and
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

### D12 — Native components are Rust; Night Light is a protocol client, not a shader (2026-12-10)
Every new native client, backend, daemon or system utility is written in Rust (workspace
`native/`, built by `scripts/native.sh`, installed to `~/.local/bin`). No new C++, Python, Go or
shell-script backends. The first of them, `birthday-display`, holds the colours of the screen in the protocol client and the
display hardware, so nothing that reloads can drop them, and no fullscreen shader runs for Night Light.

### D14 — Performance work is measured and must not cost quality (2026-12-10)
An optimisation ships only with before/after numbers from the same scenario
(`scripts/dev/shell-bench.sh`, `birthday-sentinel`, frame capture) and only if nothing visible changes:
no lower frame rate, blur, shadow, shader or animation quality, no slower reaction. When a change
trades one resource for another, the trade is measured and written down; a frame-level visual
regression rejects it. Native
helpers stay Rust (D12, mandatory for every new native backend, daemon, client or utility); an
existing script backend is ported to Rust only where profiling shows a meaningful cost.

### D16 — The shell's palette is the session's palette (2026-12-11)
The shell is the single source of colour. Its theme export
(`desk.rs` → `apply-app-theme.py`) writes the same tones to Lilith (runtime palette
file + `lilithctl reload-colors`, patch 0001), to foot (`colors.ini`), to cava, to the wallpaper
(ASCII art as on the reference, rendered once per wallpaper and palette and shown on Lilith's
canvas so it keeps zoom/pan parallax; videos get the same rows from a GPU shader in mpv whose
parameters change over IPC) and, as before, to GTK and Qt. Nothing restarts the compositor.
Matugen stays the wallpaper analyser; the rice's pywal compiled into the binary is not used.

### D17 — Lilith is controlled through one socket, extended by small patches (2026-12-11)
The shell needs state (tags, focus, fullscreen) and commands (focus, place, dpms, palette,
wallpaper, animations). Lilith only prints status to its start-up command's stdin, so patch
0001 adds a line-based control socket with a coalesced JSON state stream; `lilithctl` (Rust) is
the CLI, `host.rs` the shell side. Compositor changes are kept to that socket, three bug
fixes (monitor-rule modes, separate natural scrolling, a NULL mode in the zoom animation) and one
option (new windows open centred instead of waiting hidden for a drawn region, 2026-12-12), as
patches against a pinned commit.
The GPU policy is the session script's: render on the iGPU, add the dGPU only while a display
is wired to it, so on the internal panel the NVIDIA GPU can runtime-suspend.

### D18 — One canvas instead of tags; the bar is a strip (2026-12-12)
Under Lilith the desktop is one infinite canvas. Tags stay an internal detail (`TAGCOUNT 1`); the
shell shows no workspaces. Patch 0012 gives the compositor a camera (canvas point under the output
centre, in canvas pixels, plus zoom): `camera`, `camera-goto` (pan and zoom animated together with
Lilith's own curves, interruptible) and a coalesced `camera` event (≤ 30/s while moving, one
exact trailing event at rest). The nine saved cameras of Super+1…9 are gone (D74). The bar follows
VXWM's: one strip at the bottom centre, as wide as its content, raster text, the camera as `[x y]`;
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
When `camera-goto` crosses fullscreen on the selected output,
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

### D34 — Lilith is the only session (2026-12-14)
A second compositor cost an extra code path in every script, a second Night Light backend and a package set
nobody starts. No compatibility layer. `birthday-display` keeps only wlr-gamma-control (saturation, contrast and gamma
are kept but not drawn: Lilith has no colour-matrix protocol, and adding one would touch the
presentation path, which is frozen). hyprpolkitagent stays: it speaks polkit and works under any compositor.

### D35 — One theme engine; manual themes in settings.json (2026-12-15)

The theme choice (Automatic, Crimson Red, Rofacale) is one key, `appearance.theme`, in the
existing `settings.json`, and `theme.rs` derives the single effective palette from it and the
wallpaper. A named theme leaves the palette of the wallpaper alone; Automatic works it out again once on return. Crimson Red is the pre-2026-12-15 red theme restored from the first deploy
backup of that day; Rofacale is the Black Crimson set made the same day, and Automatic keeps it
for red wallpapers. kitty stays a static config with the Crimson Red colours plus one
generated include for themes that bring their own kitty set.
Fixed hue themes are catalog presets (hue, chroma, lift) fed to the same ramp the
wallpaper drives, not a second generator.
Paper (2026-12-17) are fixed sets like Rofacale plus one role, `ink`, for the wallpaper: the
same ASCII rendering, glyphs printed in the ink on bare paper. Inverting the luminance and keeping
the faint cell ground (the first attempt) left flat tinted blocks; a duotone/dither print (the
second) lost the raster look, so both were dropped.

### D36 — Names: Rofacale and Birthday (2026-12-18)

The project is published as Rofacale (Beta). The compositor, a fork of Lilith, is called
Rofacale; the shell is called Birthday. Binaries, paths and units of the compositor keep the upstream name `lilith`, because
the live session, the deploy manifest and the rollback history depend on them. The Rofacale
colour theme (D35) keeps its name.

### D37 — Passive session accounting

[Sentinel](SENTINEL.md) is an on-demand Rust workspace tool. Keep it out of the
installed session. Global RAM uses MemTotal minus MemAvailable. Process PSS,
kernel categories and DRM clients are overlapping diagnostics. Keep raw measurements
private, isolate active scenarios and compare matched, repeated observations.
The experimental end target is independent of the regression policy.

### D40 — Wayland idle and logind delay ownership

`birthday-idle`, one Rust event loop, holds a logind delay inhibitor until the Wayland lock is secure,
re-arms on resume and follows the shell settings via inotify. The locker lives outside of the idle unit, so
restarting one leaves the other alone. The preparation for sleep and the request to sleep are independent: only a session
whose lock the compositor has confirmed asks for sleep. See [Lock and sleep](ARCHITECTURE.md#lock-and-sleep).

### D43 — Caffeine and sound are helpers the shell owns

The bar unmaps in fullscreen, and an inhibitor counts only on a mapped surface. So a single-pixel bottom layer of
`birthday-caffeine`, a short-lived Rust client, holds it, and goes with the shell. Lock and sleep policy stay in
`birthday-idle`. `birthday-audio` keeps one event-driven libpulse connection, only while the volume is open.
Do not activate UPower in a session where it would otherwise be absent. No new unit runs at login.

### D44 — The login is an SDDM theme fed by the shell's export

SDDM runs its greeter as the `sddm` user, which cannot read the home, and the shell has no root.
So the theme (`greeter/birthday`, Qt 6) reads fixed files from `/var/lib/birthday-greeter/`,
a directory the user owns. `apply-app-theme.py` rewrites them on every export: the palette, the
clock and motion settings, and the ASCII data (brightness per cell, the glyph atlas, the finished
picture). A shader draws the ASCII live from that data, so the intro can print it and a failed login
can tear it, and at rest it costs no frames. The still picture is the fallback. A static picture
under QML masks was simpler but leaves the ASCII a photo. `scripts/greeter/greeter.sh` installs it
in one pkexec prompt. Root gets what it installs as a stream made by the user. It backs up
material-you and then removes it, together with the three Qt5 packages only it used. `rollback`
brings both back. See [GREETER.md](GREETER.md).

### D45 — Lilith draws Birthday Parasite itself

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
[PARASITE.md](PARASITE.md) for the design, limits and measurements.

### D46 — Birthday Parasite is the only cursor (2026-12-21)
Steam showed the archived Skyrim theme: under X11, GTK and Chromium take the cursor from
`settings.ini`, not from `XCURSOR_THEME`. Every place that names a theme now names
Birthday-Parasite: the session, GTK 3/4, gsettings, `environment.d`, the user's and the system's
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

### D57 — The shell is Birthday, on its own (2026-12-22)
The user did not want to go on carrying somebody else's shell. What came of it is D58 and, for the last pieces, D69.
- **The PAM file is part of the shell** (`pam/unlock`), so the lock cannot be left without one by a
  package that goes away; `/etc/pam.d/swaylock` is the second choice.
- **The name** is `birthday` in paths, units, programs, variables and windows.

### D58 — The shell is one native program, nothing but characters (2026-12-23)
The user asked for a shell in which nothing has to do with an eye, without icons,
everything code and ASCII, rotten flesh, as cheap as possible, without a toolkit if that helps.

- **Why no toolkit.** Qt, a QML engine and a scene graph cost 111 MiB at rest to show one line of text.
  `native/birthday-shell` shows it with about 2 MiB, no GPU client and no wake-ups but the clock's. Nothing in
  the new look needs a toolkit: a cell is four bytes, and a frame paints the cells that differ.
- **The crates** are the ones the workspace already had plus libxkbcommon, libdbus and libpam, which
  the compositor, the session and the login bring anyway.
- **The lock is a process of its own**, and PAM another. The compositor keeps the session locked if either
  falls over; only a verdict of PAM opens it. A service that is missing refuses to lock rather than
  lock for good.
- **Keys on the number pad.** `/ * - .` with Super were asked for; `/ - .` of the main row already had an
  action, and on the pad the four stand together and are free.

### D59 — One place for the shell (2026-12-23)
The scripts of the shell live in `config/birthday/shell`, installed as `~/.config/birthday/shell` (a link to the release).
`birthday-shell`, `birthday-idle` and the compositor's keys have that path compiled in. Shell windows have the app ID
`birthday`, the bar the layer name `birthday-bar`. A compositor built before this has no shell keys.

### D60 — The bar and its panels are one body (2026-12-23), redone by D61
The user liked the native shell but not that a panel was a window that appeared over the bar. The bar has to deform, like a symbiote, near 3D, in characters, and cheap.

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
  panel: it is swallowed. The test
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
- Releases live in `~/.config/.birthday-versions`; one from before D58 cannot be restored.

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

### D69 — Every line of the shell is ours (2026-12-23)
The user asked for everything of the shell this one took the place of to go, since Birthday is their own work. The program was, but
some fifteen small files around it were still copies or close to it: the zsh file, the palette templates, scripts for the
wallpaper, the lock, screenshots and the volume keys, the units, the schema of the calendar, two boxes of the login. To delete the
credit and keep the code would have been untrue and against its licence, so the code was written anew first.
- **Scripts became parts of the program** (D12). `birthday-shell wall FILE` shows a picture or a film and works out its colours, `wall`
  alone does so again at login; `shot` and `volume` are what the keys start; `secure` locks. The scripts that a running compositor
  has compiled into its keys stay, as three lines each.
- **A guard for the lock** (`guard.rs`). A process of its own starts the lock again when it dies. Who guards is a record lock on one byte of a file, whether
  the lock is confirmed is one on the next: the kernel lets go of both when a process ends, so there is no PID that could be stale or belong to another.
- **matugen is read, not configured.** Its answer comes as JSON on standard output; there are no templates to install.
- **PAM.** `pam/unlock` is `auth` and `account` of Arch's `system-auth`, rule for rule; the file says what is left out and why.
- **The calendar** makes a table without the columns of a synchronisation that never was. An older file is used as it is.
- **The tools that compared versions of the old shell are gone** with its measurements; `birthday-sentinel reference` measures this one.
- The last names went a little later (D70).

### D70 — One name (2026-12-23)
The login theme and session are `birthday`, the cursor is `Birthday-Parasite`; the name they had before belonged to a shell that is gone.
- The compositor knows its living cursor by the name of the theme (patch 0044), so the three change together, at a login: the
  compositor, `session.sh` and the generated theme. A session that is open keeps the old theme until it ends.
- The default shape spells BIRTH now. Its sprites are version 9.
- SDDM remembers the last session by its file. The new entry comes first by name, so a stale memory selects it anyway.

### D71 — A hidden cursor is said once (2026-12-23)
The kernel refused frames with EBUSY since the first day on this panel. `drm_atomic_helper_setup_commit()` ties a plane without a CRTC to a commit
that has no page-flip; i915 completes it from the worker, after the event of the frame. wlroots disabled the hidden cursor in every commit, so a
prompt next one met it still busy.
- **At the source.** wlroots patch 0011 leaves a plane that is off out of the commit. A modeset still says it, for another DRM master may have
  been there. Waiting a little before each frame would have hidden it too, at the price of latency for every frame.
- Measured with kprobes over 18378 frames with the pointer shown: 395 came before the worker had ended, none was refused.
- On the panel: none refused in 12112 frames, where the session before had 30 in less time.
- The retry after 1 ms (D19) stays for what else may refuse a frame.

### D72 — The bar bears the windows and eats them (2026-12-24)
The user asked for windows that gather from code out of every side and are lost in space when closed, in the horror of the rest,
with nothing left behind. The first version covered the window with small letters of our own and drew tendons with them. It was refused:
pictures that pretend to be ASCII, and no program to be seen breaking. The second broke the program into real letters and was liked, but
for its eyes, which looked stamped, and its pieces, which only slid. The third had a black hole draw them out as soft bodies. That was
loved, but it still stood a little still, and black holes are what the way to other places is going to be: one thing must not mean two.
So what brings windows and takes them had to be another horror, and one of this house. The user's own idea: the bar does it, with its
guts. This is the fourth.
- **One body.** The guts come out of the bar, are printed as the bar is, and the bar cramps with them. Nothing new was put on the screen:
  what was always there turns out to be able to do this. Compositor and shell share no code for it, only the recipe and one event.
- **It pulls by the mouth, not to a point.** Each gut has a share of the pieces and drags them along when it is hauled in. The mouths
  are torn and work; round ones looked like eyes.
- **Nothing waits.** The beat of a heart goes through the window from the first frame. The pieces hold on to each other by sinews that
  snap, and muscles run through them, so nothing hovers until it is its turn.
- **Soft bodies, not curves.** Pieces and guts are masses and springs. Stretching, whipping and wobbling come out of the same sum, and
  the strain in it decides where a piece comes apart. Computed once and kept as textures: a transition can run backwards from anywhere.
- **Worms, not dust.** Characters that fly alone are noise. A line of text that crawls is alive, and can still be read.
- **No eyes.** What is not simulated looks like a stamp next to what is.
- **The program breaks, the text is under it.** A few large pieces keep the pixels of the program until late in their flight. Characters
  show where they part, not over them.
- **Real letters.** They are rasterised by fcft from the terminal's font at its size, upright, on whole pixels and on the grid of the
  terminal. The GPU compares each cell of the window's picture with the 94 letters once, so a terminal comes apart into its own text.
- **One node instead of 256.** Cutting buffers into bands could not leave the window. The painter (wlroots 0002) runs our GL
  inside the frame, and every motion is a function of how far the window is gone. Closing early goes on from that same number.
- **Nothing is kept but the letters** (15 KB, as if compiled in). The second version claimed that too and was wrong: Mesa held on to
  the freed textures, some 15 MB after a few windows and over 50 after many at once. `windowfx_sweep` makes it let go, twice and then
  never again until the next window. Measured in the sandbox: 40 MB at rest after six windows, against 37 with no animations at all. Keeping the programs would save 12 ms per window and hold memory all day
  for it. They are made for each transition, before its clock starts. At rest no frame and no tick.
- **The picture is ours.** wlroots composes the window once into a buffer, which is copied into a texture. The buffers of a closed client go at once.
- **The ends are exact.** The first and the last frame are the window to the pixel, so nothing jumps when the real one takes over.
- Longer than the bands (1.00 and 1.30 s against 0.32 and 0.37): a break and a fall cannot be read in less. Keyboard focus
  does not wait for it.
- Measured on the Intel GPU: 1.8 ms a frame for a terminal, 3.9 ms for a window of the whole screen (at worst 2.5 and 6.6).

### D73 — Equibop is gone (2026-12-24)
The user had it removed whole: a web client in Electron costs too much for a chat. What follows it is a native client, not chosen yet.
- **Everything of it went**: the package, its data and session, its terminal theme with the export of colours, the key in the help.
- **The window above the canvas stays, without a program.** The layer of D28 is ours and any client can live in it. Its name was compiled in;
  patch 0060 reads `LILITH_SPECIAL="APPID [COMMAND]"` instead, so the next one is a line in `session.sh` and no build. Until then Super+D does nothing.
  **It is reserved for Discord Phoenix** (the user, 2026-12-25): the special window, its keys and the patches stay, also while no program is set.
- Patches 0037, 0040 and 0043 and the older entries here still say the old name: they are the history that 0060 stands on.

### D74 — No saved cameras (2026-12-24)
The user had the bookmarks of D18 removed whole: Super+1…9 with Shift, Ctrl and Alt, `lilithctl mark`, the panel, the event and the file.
- **They leave the series, not a patch on top.** 0014 was theirs alone and is deleted; 0012, 0034, 0037, 0043, 0045, 0049, 0053 and 0056 were
  written anew without them, so nothing of it is compiled and then undone.
- **What others stand on stays.** The camera feeds the bar and Real Wall, `camera-goto` moves the view for tools and tests, and a visit is how a
  wormhole is looked through (D53). Holding a key for a visit went, for only the bookmarks did it.
- Super+Shift+1 still sends the window of `LILITH_SPECIAL` to the canvas (D28). It had only shared the key. The other numbers are free.

### D75 — The terminal is Ghostty, and flesh grows in it (2026-12-24)
The user wanted another look than foot and kitty. Alacritty with our font and palette is foot to the eye; Rio's filters are
not documented to get the palette or the cursor. Ghostty gives a shader both, so the flesh of the shell goes on in the terminal.
- **Super+Return and the launcher open it.** foot stays for the visualizer, the system info, and as the light one.
- **Measured in the sandbox**, five windows: 128 MiB PSS and 247 MiB of graphics memory, against 22 and 0 for foot. That is the price.
- **It is the flesh of Birthday, not something like it.** The first shader was a thin frame of noise with characters strewn on it, and the user
  threw it out as cheap. Now `guts.glsl` is `body.rs` around a window: guts that lie over each other, fold, bulge and throw shadows, with the
  letters, the shades and the inks of the shell. The words lie on the ground of a panel, in its inks, and nothing ever covers them.
- **Two passes, for the price.** A cell of 6x9 pixels was worked out 54 times. The first pass does it once, in a corner of the picture with a
  pixel for every cell, and leaves the answer in the alpha, which nobody uses. With 30 lines a second that is 9 % of the Intel GPU instead of 25,
  and 5 without any flesh; at rest 0.5 against 0.3.
- **It lives on frames, not on seconds** (`iFrame`, `custom-shader-animation = false`): it creeps while the terminal draws. Animated all the
  time it was 23 %. On a clock it would jump to another shape after a pause.
- **The inks are written into a copy of the shader** (`worn.glsl`). Ghostty hands a shader the palette, but 96 tissue colours do not fit in it
  without taking them from the programs. The 16 colours are the shades of the four tissues that can just be read on the ground.
- **No border around it** (`borderless[]`, patch 0063): a straight line around a ragged edge made a box of it. Focus shows in the flesh, which dims.
- **54 pixels of margin**: a window of 800 has 76 columns instead of 86. A thinner one had no room for guts that lie over each other.
- **One process for the windows of Super+Return**: a crash takes them all. `ghostty -e` (the launcher) starts its own.
- **The export signals only who listens**: SIGUSR2 ends a Ghostty that has no handler yet, so `write_ghostty` reads `SigCgt` first.

### D76 — A black hole keeps windows (2026-12-24)
The user wanted the number keys back for something of use: windows put away and brought back without ever changing the workspace, by a
black hole as real as can be, which the eye makes out of its pupil. See [ABYSS.md](ABYSS.md).
- **Places, not workspaces.** A stored window leaves the canvas and there is no way to go after it. So nothing has to be drawn, restored or
  switched, and tags stay unused. It is the `folded` of Nexus without a symbol: one more condition in `VISIBLEON`.
- **The same key puts them away again.** Calling a place that is empty takes back what came from it, so one key shows and hides a set of
  programs. Without that every set would have to be stored window by window after each look.
- **Super+0 instead of a second set of keys** for one window out of many: the stored ones are seen, not remembered. Letters pick, since
  a digit there means a place.
- **The key acts, the hole shows.** State and focus change at once; the flight is a picture. A press in the middle turns it around, because a
  fall is a recording that also runs backwards (as in D72).
- **Physics instead of keyframes**: a table of light paths and a net of masses, both computed when needed. It costs 10 ms a window once,
  and no effect had to be drawn by hand.
- **A veil over the output, not over the window**: a hole bends what is around it, so it reads the frame below and draws it anew.
- **The eye is told, it does not know**: `rw_feel` gets the place of the hole and how hard it works. With another wall the hole does without.
- **24 windows, 8 to a place.** Each keeps its last buffer, some 8 MB for a whole screen, which is what makes it come at once.
- Super+Shift+1 is taken from the program above the canvas, which goes down with Super+Ctrl+D now (D28, D74). The digit of a key counts under
  Shift whatever the layout has above it.

### D77 — Windows open where the pointer is, and the flesh feels (2026-12-24)
The user wanted every new window where the pointer is, and flesh that is alive and aware of the system, without a price.
- **Around the pointer, all of it in view.** Focus follows the pointer here: a window in the middle lost the keyboard with the next move of the
  mouse. Dialogs stay in the middle, where they belong to their window. A place that somebody asked for comes first.
- **Recorded and live physics side by side.** Ropes, pieces and bonds stay computed ahead (D72): a frame looks them up. Only what depends on
  the hand is simulated live, as one coarse sheet that everything lies in. So one mechanism moves pieces, worms and guts alike, for 0.025 ms.
- **The programs are made before they are needed.** They were 18 of the 29 ms for which an opening window stopped the compositor. Now it is 8 to
  13 ms, and 16 instead of 27 for a closing one. Keeping them for good would have been simpler, but nothing may stay after the animation.
- **The bar carries what was started.** An answer at once to a key whose program takes seconds, and no spinner. 6 s at most: many programs never open a
  window.
- **Pulse and bloat from counters that are read anyway**, at the pace at which the bar draws anyway. It wakes nothing up.

### D78 — The black hole is a creature of the eye, not its pupil (2026-12-24)
The user saw D76 on the panel and liked the mechanic, but found the hole generic, disliked that the pupil was the hole, and wanted windows to
come out where the pointer is.
- **Real physics that nobody shows**, instead of effects on top of the picture that everybody knows. A hole that spins has a flat shadow and
  tears its disc into rings in planes of their own. That is strange enough to be horror, and true. The flat disc went.
- **Flesh in the place of gas.** The light around it stays exact; what glows in it is sinew with a pulse, of one kind with the bar (D72).
- **The eye keeps its pupil.** A pupil that leaves reads as an eye that lost something. Now it bears the hole, throws it, points at it with a slit
  and closes on it: cause and effect can be seen. The gaze moves first and the hole follows, and it never stands before the iris.
- **It evaporates out there.** Going back into the eye made the two one again.
- **To the pointer, by the rule of D77**, and all in view before anything else. What was stored together still keeps its order; the places in the view
  that D76 kept were lost on whoever looks at the pointer.
- The choice of Super+0 circles the eye instead of the hole, which would otherwise have to stand before the pupil.

### D79 — A limb of flesh binds two windows (2026-12-24)
The user asked for a mechanic of flesh and entrails that is useful, has the physics the desktop has already, and belongs to one organism.
- **A leash, because nothing here was one.** Groups (D55) are rigid, wormholes are doors, the black hole is a store. What was missing is a bond
  between windows that stay free: one is brought along, fetched and put back with one key, or found by its flesh.
- **No second physics.** The tether only changes speeds before a step of the solver of D22. So mass, friction, shoves and what is held in the
  hand count for it without a line of their own.
- **A muscle, not a spring.** The first one pulled without slowing down: the window that came shoved the other one 100 px away. A heavy one gets
  more time, as it brakes late; the test of the solver found that.
- **Below the windows**, only its fingers on them. Over them it covered what one reads. While it reaches or hauls it is on top, to be seen.
- **It is printed like the guts** (D80), with the same letters, shades and tissues and as thick as they are. At 13 px it was a string of
  letters; at 21 it is flesh.
- **At rest it does not exist for the CPU or the GPU.** Its skin creeps on only in frames that somebody else asked for.
- **On a light ground it has a dye of its own** (`tether_dye`). With inverted colours the user found it did not look like a tentacle, except in
  Rofacale, whose ground is dark. The guts turn their shades around on such a ground, so its light came from below and its edge ran into the
  wall. Now it is raw meat lit from above, with a dark outline and a shadow that darkens the wall. On a dark ground the dye is unchanged.

### D80 — The guts are simulated live, and nothing gets away from them (2026-12-24)
The user liked D77 on the panel, asked for flesh with real physics, disliked letters that crawled off uneaten, and showed a fault: close a
window, the focus goes to one far away, the canvas glides there, and the guts tore off the bar.
- **The guts are no longer recorded.** A recording can only be moved as a whole, so it went with the canvas. The window is still recorded:
  its ends have to be exact, and a frame that looks up is cheap. The guts have no exact end to keep, so they can be free.
- **Roots in the bar, prey hauled in.** With only the roots held, a long glide pulled the guts flat along the edge after a window that had left
  the screen. What they have hold of now stays with them.
- **Depth instead of an order of drawing.** Guts that cross, lie on each other and push each other aside read as a heap of flesh; layers do not.
- **Every letter ends in a mouth**, also those that used to burrow into the wall (D72).
- **Little slime.** Many threads, drawn tight, looked like twigs. Few that sag and drip look wet.
- **By day it is meat too.** On light grounds the guts were a print, with bare ground where the light falls, and looked like plaster. The user
  disliked the same on the tethers (D79) and asked for the correction here. Flesh is lit from above on any ground. The bar and the terminal
  followed with D82.
- **The price** is 0.2 ms of CPU for each frame of a transition; how long a window holds up the compositor did not change (D77).

### D81 — The black hole is printed, and opens across from the pointer (2026-12-24)
The user saw D78 on the panel: the physics is right, but it "looks like art, like a cartoon", its colours are not those of the system, and it
opened on top of the pointer. They asked for pure ASCII, and for the hole at the opposite of the pointer.
- **The matter of the eye, not a likeness of it.** Smooth light over a desk of letters is a sticker, whatever is drawn in it. Now it has the same grid, the
  same fifteen letters and the same five inks, from the same code (`native/real-wall`), so another theme or another ramp changes both.
- **Weighed for a letter instead of a pixel.** The physics stays as it was. Only what is asked of it is coarser, which is also what makes a larger
  hole cost no more than the small one did.
- **What is bent is reprinted.** Moving the pixels of the wall would cut its letters. Each place gets the letter that is as bright as what is seen there.
- **A window falls as its own letters.** The tide used to draw its picture out, and a picture that is drawn out is a smear. The letters stay
  upright and whole, and where the window is drawn out they repeat.
- **A blade and a crescent, not a ring.** In few letters a pale ring around a dark middle reads as a second eye. Seen more from the side the
  disc crosses the shadow, and only what comes towards us is pale.
- **The dragging counts in radii of the hole.** It used to be a share of the way, which was right beside the hole. From across the screen it threw parts
  of the window past it: 24 % of a small one never got in. Now it falls off with the cube of the distance, as Lense and Thirring have it, and a
  fall from beside the hole is the same as before.
- **Across from the pointer**, for both ways. Beside the window, as in D76 and D78, was always near the hand and in the way. The flight is longer, and that is
  what one gets to see.

### D82 — The bar and the terminal are raw meat by day too (2026-12-24)
On light grounds the flesh of Birthday was a print like the wall: ink in the folds, bare ground where the light falls. Raw guts (D80) came out of a bar
of plaster. The user wanted them to be one body.
- **One dye for all of it.** `lay_by_day` in `theme.rs` mixes the 96 inks of the flesh as `asc_day` does in the compositor. The terminal (D75) takes its inks
  from there. The ground decides, not the theme: a paper theme on the black real wall stays as at night.
- **No shade is turned around any more**, neither in `flesh.rs` nor in `flesh.glsl`. That was right for a print, and lit the meat from below.
- **Words that lie on flesh are light there** (`on_meat`), since the flesh is dark now. In the terminal they lie on the paper instead: a program
  picks its own colours, so a shader cannot turn a word light safely.
- **The rim gets its own dark.** At night its last letters have nothing under them. By day that is a dotted line.
- **Drips are the dark of the muscle**: what is wet cannot be seen on white.
- A test holds every light ground to it: words on flesh at least 4.5 : 1, tissue dark enough for the colours of the terminal, drips that can be seen.

### D83 — The eye brings the black hole forth and swallows it, and windows stay windows (2026-12-24)
The user saw D81 on the panel. Liked: letters for the hole, its place across from the pointer. Not: a window that turns into letters ("gross"), the
blur that was left where the hole went out, a hole that comes from and goes to nothing, and all of it "really static and unrealistic". They asked for a hole in
three dimensions, for the eye to summon and absorb it, and for the pupil itself to be the hole with Super+0. This replaces the fall as letters and the
evaporation of D78 and D81.
- **Two matters.** ASCII is what the wall and its creatures are made of. A window is a foreign body, and it is worth looking at how it is taken because it can still
  be read. So the hole and the bent wall are printed, and windows are pixels to the last thread, also those that only stand near it.
- **No flash.** The light of evaporation was a disc of one shade over the letters, which is what the "blur" was. A hole that is swallowed needs no other end.
- **A disc with a body.** Three flat rings had no depth in letters. Light and shade on lumps, a near side that hides the far one, and a warp that
  precesses do, and following the rays through it costs 1 ms, as it is done for each letter and not for each pixel.
- **Seen from 83°.** From 73° the near side fills half of the shadow in few letters, and there is no black left in a black hole. As a band it reads at once.
- **A spring, no timeline.** It can be called out again in the middle of its way home, and it overshoots, leans and drags its disc behind it, which no recorded
  curve does.
- **What falls in is drawn over the disc**, not under it: the end of a window is what one wants to see. Only the shadow hides it.
- **Work is spread, not hidden.** Programs are made at login and kept, ways are computed while the hole comes out. Before, a key held up a frame by 28 ms and 12
  more for each window.
- **Super+X is the terminal** now, and Super+Return is free. Ghostty has lost Ctrl+Enter and Ctrl+Shift+Enter, which threw it into fullscreen by accident:
  that is Super+F for every window.

### D84 — The pupil is the other black hole: two of them, that tear and merge (2026-12-24)
The user liked D83, but the return looked "like he enters in the eye". They asked for a black hole that is absorbed by another black hole, with the physics of that, and for a
better summoning.
- **The pupil has to be a hole for it to be one.** A hole that shrinks into a hole in the wall goes behind something. Two that bend each
  other's light, share a shadow and ring afterwards cannot be read in any other way.
- **What everybody knows from the simulations is the neck and the ringing**, so these have time: a plunge of half a turn, and 0.7 s to ring. The circling before that
  is nearly two turns in about a second; more was waiting.
- **Shadows join in one formula.** The distance to each is shortened by the pull of the other, by the same share on the line between them. So the shadow, its
  ring and the bent wall come from one number, and there is no moment at which one picture replaces another.
- **A curve instead of forces.** An orbit that is integrated misses the pupil from some places. The distance is given as a function of the angle, after the known solutions;
  the test follows it from four corners, and calls it back at any moment.
- **The waves move the wall, and draw nothing.** Rings of light on it would be a drawing. The letters stay the same ones, a little beside their places.
- **The summoning is the same with time reversed**, but quicker: half a turn instead of two, as somebody waits for it. A window comes 0.1 s later than with D83; the focus
  is there at once, as before.
- **A second hole costs 0.5 ms**: 4.4 to 4.7 ms a frame on average, 3.9 to 4.2 with D83 on the same bench. A ray only pays for it near it, and where
  nothing but a wave passes nothing is weighed. It lasts 1.6 s longer.

### D85 — A window is born, not un-eaten (2026-12-25)
The user called closing perfect, and opening coarse and without life. They then asked for real physics and a living system in both, at no cost.
- **It was closing played backwards**, and physics has a direction. Backwards nothing pushes and nothing has weight, what should swing afterwards does so
  before, and it all stops dead at the end. No timing or curve repairs that, so a birth is simulated forwards.
- **Only the motion is new.** It is written into the same table that the shaders read by how much of the window is missing. The look, the guts, the
  damage and the cost stay: 10 ms to prepare a window of 700 x 500 instead of 9.4, 0.2 ms of CPU and 1 to 2 ms of GPU a frame.
- **Pieces come one after the other, out of a throat.** That is what makes it a birth and not a cloud that gathers. No letters wait in the air for them any more.
- **1.25 s instead of 1, but whole sooner**: it can be read after about 0.65 s instead of 0.8. The rest is the window settling. The keyboard is its own
  from the start, as before.
- **Closing keeps its motion.** What it got is what both share: lumps with weight, mouths that feel what they bite, an eye that flinches.
- **An interrupted birth goes back down the throat it came from**, since the table is read the other way then.

### D86 — Nothing waits: the black hole in a third of the time (2026-12-25)
*Rejected by the user the same night, on a film of it: "too rushed and forced". Superseded by D88. What stays: windows that are out of view, and that the pupil
swings and gets a kick.*

The user called D84 perfect, but too long: "we need practical things". The sketch was to stay, and to become better. And a window that was out of view was
stored without any hole.
- **Overlap, not haste.** Everything took its turn: tear, fly, stop, take, linger, let go, circle, ring. A window hardly moves in the first third of its
  fall, so that belongs into the flight of the hole; and nothing of it is left to see in the last quarter, so the hole can go. 1.5 to 1.6 s instead of 4.2 to 4.4, and
  a window after 0.65 s instead of 1.6 to 1.8. The falls themselves are twice as fast, and it goes round 1.15 times instead of 1.8 after the catch.
- **It is the overlap that looks alive.** What is near the hole goes with it: the window is flung out while the two still tear apart, and its last threads
  trail behind the hole on its way home. For that the hole must not drag what still stands, which it did with a large window from the first frame on.
- **Both swing, and the one that is left gets a kick**, as two masses do. Less than is due: the pupil cannot leave the iris.
- **No step is longer than the radius of the shadow**, at 144 pictures a second. So a fast hole is still one that moves; a test holds it to that.
- **A window lands below the hole.** It was drawn straight on its way, and bent by the hole from the moment it had landed. Now that the hole is back at that time,
  one would see that. The first and last three tenths of the way belong to the desk.
- **Out of view is no reason for silence.** The hole was only made when one of the windows could be seen. Such a one now starts where the line to it leaves
  the output. From its true place it would fall for a while where nobody sees it, or miss the hole.
- **About the same cost a picture**, 3.3 to 4.0 ms against 3.1 to 3.7 on the same bench, for a third of the pictures.

### D87 — Arrows start at what one sees (2026-12-25)
After closing every window in view, Super+arrow did nothing: the focus had gone to the window used before, somewhere off the screen, and the search started there
and left it out. Lilith patch 0067.
- **The camera still stays when a window closes.** Following the focus at once would take the view away from somebody who closes a window to see what is under it.
- **Without the focus in view, the middle of the view is the start**, and the window with the focus can be gone to like any other.
- **An edge that shows is the next window.** An arrow to its side goes to it, not past it. The other ways start from it, as before.
- **Nothing on that side, nothing happens**, as everywhere else: an arrow never goes the other way.

### D88 — The hole is alive: its pace back, only the merger shorter (2026-12-25)
Of D84 only the merger had been too long; D86 made all of it faster and was rejected. Asked for: all the motion anew, "more realistic, 3D and fluid, like a living system".
- **Shorter by less, not by faster.** The merger goes round once instead of twice, 1.4 s instead of 2.5. Everything else has the pace of D84 again. 3.6 s in all to
  take a window, 3.3 to give one back, against 4.4 and 4.2.
- **A skin, not a sheet that flies.** Before, all of a window set off at once. Now its knots stick to the desk until they are torn off, so the near edge peels and the
  rest lies still until the tear comes to it. That one rule makes most of the difference.
- **Action and reaction.** The hole was a stage prop that nothing could move. It leans to what it pulls, tips, recoils and swings back, on one spring in space.
- **Depth.** The hole floats before the desk and the eye of the beholder is nearer (0.6 widths instead of 0.92). What is lifted has a shadow and a raw back.
- **A sinew between the pupil and the hole** shows who holds whom, and gives the eye something to do on both ways.
- **Large windows are not swung round.** A fullscreen one whirled about the hole like a flag while that was on its way home. The winding falls with the square of the size,
  friction rises, and the hole only goes when all that is left is within 17 r_s (`Fall::has`), not at a share of the window.
- **The river model near the hole** (Hamilton and Lisle) instead of a drag that somebody tuned. With the river alone nothing ever fell in: gravity has to stay.
- **It brakes in time.** Slower springs with the same start went 43 % too far. How late it reacts now falls towards its place (`BRAKE`): 5 to 6 %, held by a test.
- **The same cost**: 2.4 ms a picture against 2.3 to 2.5 on the same bench, at most 5 to 7, and a fifth fewer pictures.

### D89 — The same pictures in half the time (2026-12-25)
Asked for: everything as fast as it can be, without bugs, and nothing that one can see may change. For the windows that open and close that is Lilith patches 0068 to 0070.
- **Half the wait before a window**: 3.1 ms instead of 7.0 for one of 700 x 500, 7.0 instead of 13.3 for the whole screen (median of 60, on the thread that also moves
  the pointer). What the guts take in a frame is a third less. The threads of a net are worked out side by side, and what cannot matter is not worked out at all.
- **The same means the same bits.** Sums keep their order, as floats round differently in another one. Held to it by a hash over the layout of 300 windows and over the
  motion of 90 transitions, and by 11 films of 780 pictures in all, equal in every byte. On the bench and on the Intel GPU, not on pictures of the running compositor.
- **Two bugs, in a patch of their own**, since they do change pixels. A client that took another size while it was being born had its guts back in the bar at once
  (`asc_carry`; a test holds it). And a few pixels at the edges of the pieces were left to chance by the shader, so that not even two films of one build were equal. The films
  above have that repaired on both sides, or there would be nothing to compare.
- **The shell stays as it is.** 0.09 ms a frame, 0.08 % of one processor over two hours, and nothing in it that nobody calls.
- **The last window leaves nothing behind.** GPU memory never grew without end, but 10 to 17 MB stayed after a few windows. Mesa puts small textures together in
  blocks and only looks which are empty when it needs another, so the sweep after the last window now asks for some (`windowfx_stock`). At rest it is 68 MB instead of 78 to 85, and
  62 with the animations off. 0.4 ms, once, when everything is over.

### D90 — A window outlives its output (2026-12-25)
Asked for: bugs and dead code out of the compositor, nothing that one can see changed. Lilith patches 0071 and 0072.
- **Three ways to lose the session are gone**: a hidden window that had kept the session awake, a decoration taken away before its window was shown again,
  Super+. without an output. Found with ASan in wlroots as well: in the compositor alone the reads inside the library go unseen.
- **With no output left, windows keep their place in the view**, and the focus stays on the same one. Before, one monitor that slept or was unplugged piled up all
  of them at 760,390. That can be seen, and is a bug. The place counts from the middle of what was in view, not from the canvas, so that another monitor shows the same.
- **An output takes only its own windows along** when it goes. While another one stays they still land in the middle of that one: open, for the user to decide. (Decided: D94.)
- **A monitor that is pulled out is not one that is switched off**: its output is destroyed. No client can ask for that, so the test preloads
  `tests/lilith/unplug.c` into a headless Lilith. Real cables and a real suspend are not tested.
- **The pipe of the status text stays, the text goes.** Nobody read it, but its end is the end of the session.
- **No frame is cheaper.** Hover, drag and pan take the same instructions as before, within 3 %. Only a change of title is, by 6 to 7 %.
- **Lilith's own bar stays**, though Birthday draws the one in use: `lilithctl bar` still reaches it. (Gone since D92.)

### D91 — What was measured and left alone (2026-12-25)
Asked for: the whole of Lilith and Birthday as fast and as clean as it can be, with every picture as it was. What was worth it is in D89 and D90. The rest:
- **The hole costs the processor less**: 26 to 29 % fewer instructions to paint it, about 30 % fewer to move it. A uniform is looked up by name once, not in every
  picture, numbers that are always as many lie in arrays, and what has fallen in is not pulled at any more. The raw pictures of six scenes are equal.
- **Count instructions, not time.** With several builds running, the time of one frame varies by 60 %, its instructions by about 5.
- **A desk that rests costs nothing**: 0 ticks in 20 s, the compositor and the daemons of Birthday together. A frame of drag or pan is mostly the driver.
- **A framebuffer kept for the tethers** gained nothing that could be measured, so there is none.
- **Two reports stay under ASan**: 124 KB that Mesa and EGL take once, and 64 bytes of Xwayland, once per session. Neither grows. ASan also holds back what was
  freed, so a check of the memory of the process needs `ASAN_OPTIONS=quarantine_size_mb=1` or it fails for nothing (`test-tether.sh`).

### D92 — Lilith's own bar is gone (2026-12-25)
Asked for: "remove it completely, and any other hidden mechanics that are useless". Lilith patches 0074 and 0076; the other half of what nobody used is in D93.
- **The bar was off, had no key, and still cost**: its fonts were loaded at every start, its hooks ran at every change of focus or title. What was left of it
  in use, the letters of a folded group, of the wormholes and of the abyss, is a file of its own now (`label.h`) and loads its font when the first is drawn. They are
  the same pixels.
- **Gone from Lilith with it**: interactive spawn and the styles of the region that no setting chose, the rules by app id (the list was empty), the tablet's
  second table of buttons, the ways to fit a wallpaper that the shell never asks for, and the control words `bar`, `focus-title`, `center`, `scanout` and `quit`. Super+O
  still centres and Ctrl+Alt+Backspace still ends the session.
- **Gone from Birthday**: what a script could ask and none did (title of the window in use, brightness, "do not disturb", start and stop of the recorder), and the typing of text in
  the settings, whose only line was the choice of terminal (D95).
- **What stays though it looks unused**: the special window of Super+D (D73), and `lilithctl place`, which the tests stand on.

### D93 — One canvas, and no tags behind it (2026-12-25)
Since D18 there was one tag, and code for thirty-two. It is all gone, patch 0075: a canvas belongs to its output, so what asked "same output and same tag" asks one thing. The
state on the socket has no `tags`, `active`, `occupied` or `tagcount` any more. The shell read two of them to know whether a full-screen window is in front: a shell from before this patch
with a Lilith from after it does not notice full screen. Install both. The other way round works.
**The second engine of the transitions went too**, the scaled copies that the characters replaced in D72. With the bar and the modes Lilith is some 3,100 lines shorter.

### D94 — Windows wait for their monitor (2026-12-25)
Asked for: "if it is useful, do what has to be done", about the windows of a monitor that is pulled out while another one stays. Patch 0077, `away.h`.
- **They used to pile up** in the middle of the one that stays, each on top of the last. Now they lie around the middle of its view as they lay on their own, in the same order from
  bottom to top, and whoever had the focus keeps it.
- **They go home**: when an output of that name returns, each goes back to its place on that canvas, and the focus with it.
- **Unless someone put it elsewhere**: dragged, placed, taken through a wormhole or out of the abyss, joined to a window of another output. Then it belongs where it is. What hangs
  together, a group or two bound windows, goes together or not at all.
- **They push nothing aside** where they are guests, or the others would have to be put back as well. So they may cover windows that were there.
- Tested by switching outputs off and by destroying them (`test-lifetimes.sh`: two-off, two-moved, two-bound), not with real cables.

### D95 — No terminal but Ghostty (2026-12-25)
Asked for by the user. kitty is uninstalled, foot is not built any more, and the settings, colours and packages of both are out of the repository.
- **Super+Shift+V and Super+Shift+F** (cava, fastfetch) open in Ghostty, so they have its flesh around them. The launcher runs programs for the terminal in Ghostty, without
  asking `xdg-terminal-exec`; there is no setting for it.
- **The tests opened foot** because it is quick to start. They have a small window of their own now, `tests/lilith/clients/pane`: it closes when asked, takes any size, asks for attention,
  paints small pieces and hands on activation tokens.

### D96 — No window comes out of nowhere (2026-12-25)
The user saw windows that now and then opened or closed without their transition. Lilith patch 0078.
- **The limit was too low.** 70,000 characters are three windows of nearly the whole screen, so the next one was skipped while those were on their way. Six opened and closed
  together: 12 of 24 transitions were missing, now none. The limit is 250,000, about ten such windows. Measured headless at 60 Hz on the Intel GPU, windows of 1800 x 1000 that
  close together: one 58 frames a second, four 55, six 50, nine 48.
- **Dialogs are windows.** One with a parent never had a transition, and X11 dialogs neither. They are small, so they cost little.
- **Still without one:** menus and tooltips, which have to be there at once, and windows that open or close in full screen.

### D97 — The eye flows, and the GPU serves the desktop first (2026-12-25)
The user saw the eye lose fluency and the black hole stutter, "as if it were tearing", which it had not done before. The eye must not go to 144 pictures a second.
- **Nothing in the code had made the hole slower.** The first build of the day and the last cost the same. On the panel there are 6.9 ms for a frame at 144 Hz; the hole takes
  2.5 to 3 ms of the GPU, and while the test compositors of other sessions used up to 57 % of it, 4 to 5.7 where it tears and merges, with peaks of 8 to 9.
- **Lilith waited in line with every program.** wlroots asks for a context of high priority, which i915 only gives to CAP_SYS_NICE. NixOS starts Lilith with it now
  (`security.wrappers`, patch 0110); it is given back as soon as the renderer is there, and no child gets it. Not on Arch. What it brings on the panel is not measured yet.
- **On the panel, before this, it ran at 65 to 129 pictures a second** instead of 144, in six uses by the user, all while tests kept the machine busy (the last three beside
  a virtual machine). Others had 13 to 30 % of the GPU then and Lilith's own frames took 2.6 to 5.7 ms, so priority may not be all of it. A quiet machine is not measured.
- **The light on the iris ticked** five times a second at rest. It falls in eighths of a step now (`PARTS`), at the same speed.
- **At rest about 30 steps a second instead of 15**, in anger 72 instead of 30 (`PACE`), 72 at most as before. 33 ms is half the pace of the bar, so the two still share
  their frames (`test-real-wall-shell.sh`): 34 compositions a second at rest instead of 22, headless at 60 Hz. At 27 ms they did not, and it was 42.

### D98 — Zen has the flesh of the terminal (2026-12-26)
Asked for by the user: a theme that belongs to the desktop, with fluid motion and next to no cost.
- **The flesh is pictures, not a shader.** `scripts/zen/flesh.py` runs the simulation of the terminal once and keeps 24 frames. While it moves, the GPU only slides them by whole
  frames; at rest the animation is halted. It breathes while the sidebar is out, the address is open or the chosen tab loads, and 1.4 s longer.
- **A theme writes a few bytes.** The colour numbers of the pictures are the numbers of the inks, so `write_zen` replaces the palette in the files. Zen reads them when it starts.
- **Every rule is `!important`** (`build.py` adds it): a userChrome.css loses against Zen's own rules without it.
- **Installed by a script**: the name of the profile is different on every machine, so `manifest.tsv` only brings a copy to `~/.local/share/birthday/zen`. `install.sh` stops at a
  userChrome.css, userContent.css or user.js of someone else.
- **Cost**, against Zen without it, headless at 60 Hz: at rest 0 % of CPU and GPU, as before; with the sidebar out and breathing 7 % of one core and 6 % of the GPU instead of 1 and 0;
  while a page scrolls 5 % of the GPU instead of 3, CPU no higher; 10 MB more memory. Single runs, scrolling two. Not measured at 144 Hz on the panel.
