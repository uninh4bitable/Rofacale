# Architecture

## Layers

```
┌───────────────────────────── this repo (dev copy, git) ─────────────────────────────┐
│ config/  home/        what gets installed (mapped by manifest.tsv)                   │
│ manifest.tsv          repo path → target, policy, reload, flags                      │
│ packages/packages.tsv dependencies by component                                      │
│ lib/  *.sh            deploy engine, hardware detection, tools                       │
│ native/               Rust tools (lilithctl, mugen-idle, mugen-display, Sentinel)    │
│ local/ (gitignored)   per-machine overlays and notes                                 │
└──────────────┬──────────────────────────────────────────────▲───────────────────────┘
      deploy.sh │ (changed files only, backups, 3-way check)    │ sync.sh (privacy-scanned)
               ▼                                               │
┌────────────── installed copy ($XDG_CONFIG_HOME, $HOME) ───────┴──────────────────────┐
│ ~/.config/quickshell/mugen-shell   the shell Quickshell runs                         │
│ ~/.config/lilith/{session,startup}.sh   the LitMugen session (Lilith compositor)     │
│ ~/.config/{kitty,cava,fastfetch,gtk-*,qt6ct,systemd/user}, ~/.zshrc                  │
│ ~/.local/bin/{lilithctl,mugen-display,mugen-idle}, ~/.local/opt/lilith               │
└──────────────────────────────────────────────────────────────────────────────────────┘
┌────────────── provided by packages (not managed here) ───────────────────────────────┐
│ mugen-shell (upstream at the pinned commit, Hyprland parts filtered out): lock PAM,  │
│   user units, CLI, palette templates · mugen-audio (Mugen.Audio QML module),         │
│   mugen-ai (backend) · Quickshell, hyprpolkitagent, xdg-desktop-portal-wlr           │
└──────────────────────────────────────────────────────────────────────────────────────┘
```

## Session and compositor

LitMugen is the only graphical session (D34). SDDM's `lilith-mugen.desktop` runs
`/usr/local/bin/lilith-mugen-session` → `~/.config/lilith/session.sh` (environment, GPU selection,
`session.local` host values) → `lilith -s startup.sh` (systemd user environment, shell, mugen-idle,
polkit agent, autostart). The compositor is upstream Lilith plus `compositor/lilith/patches`, built
into `~/.local/opt/lilith` (`docs/LILITH.md`). The shell and scripts talk to it through
`lilithctl` and the `LILITH_SOCKET` state stream; nothing reads or writes a Hyprland config.
The Rust idle client uses the shell settings, Wayland idle notifications and logind.
See [lock and sleep ownership](PULSE.md#lock-first).

## The shell tree

`config/quickshell/mugen-shell` is a full copy of upstream `shell/` plus local changes
(`docs/UPSTREAM.md`). It is vendored whole because Quickshell runs the directory as one
config; an overlay over upstream would need a merge step on every machine. Main areas:

| Dir | Role |
|---|---|
| `shell.qml` | entry point; other entry points: `lock-shell.qml`, `settings-shell.qml`, `calendar-shell.qml` |
| `lib/` | singletons and shared logic: `Colors` (palette), `Motion` (durations/easing, Game Mode), `Typography`, `SettingsManager`, `ModeManager`, `Paths`, `IpcRouter` |
| `windows/` | top-level windows (`Bar.qml`, …) |
| `components/bar/` | bar sections and buttons (`left/`, `right/`, `BarSection`, `BarPanels`) |
| `components/content/` | panel contents (power profiles, recorder, galleries, settings, wifi, …) |
| `components/managers/` | stateful services (notifications, wallpaper, recorder, cava, app theme export) |
| `components/ui/`, `components/common/` | reusable visuals (surfaces, tray menu, blobs, glow text/icons) |
| `scripts/` | helpers the QML runs (bash/python) |
| `assets/` | icons, shaders (`*.frag` + compiled `*.frag.qsb`), fonts, branding |

Component relations: `make qml Q=<Name>` or `docs/generated/qml-index.md` (generated).

## Data the shell keeps outside the tree

| Path | What | In repo? |
|---|---|---|
| `$XDG_CONFIG_HOME/mugen-shell/settings.json` | user settings (bar layout, animation speed, idle, …) | seed copy, private |
| `$XDG_CACHE_HOME/mugen-shell/` | palette, art cache | no |
| `$XDG_STATE_HOME/mugen-shell/` | launcher/notification history, theme mode | no |
| `$XDG_DATA_HOME/mugen-shell/wallpapers/` | wallpapers | no (user-supplied) |
| `$XDG_CONFIG_HOME/mugen-ai/` | AI backend config and `.env` keys | no (private) |
| `$XDG_RUNTIME_DIR/mugen-game-mode` | Game Mode flag read by `mugen-display` and `Motion.qml` | runtime |
| `$XDG_CONFIG_HOME/mugen-shell/display.json` | Night Light and profile settings, written only by `mugen-display` | no |
| `$XDG_RUNTIME_DIR/mugen-display/` | engine socket `ipc.sock` (0600), single-instance lock | runtime |

## Display engine

`mugen-display` is one single-threaded Rust process (no async runtime) sleeping in `poll(2)` on
the Wayland connection, its socket, a realtime timerfd (scheduled switches; cancelled on clock
jumps and resume), a monotonic timerfd (fades, debounced saves), inotify (`/etc/localtime`, the
Game Mode flag). It binds `zwlr_gamma_control_manager_v1` per output, writes warmth and brightness
into the gamma ramps, and backs off when another client already owns an output's ramps
(`blocked`); saturation, contrast and gamma are shown in the settings preview only. Clients speak newline-delimited JSON over
`$XDG_RUNTIME_DIR/mugen-display/ipc.sock`; every state change is pushed, nothing polls. The unit is
`PartOf=graphical-session.target`; settings are restored by the engine itself, without the shell.

## Deploy engine

See `DEPLOYMENT.md`. In short: each managed file is classified from three hashes
(repo, installed, last-synced base); only `CREATE`/`UPDATE` are written, atomically, after a
backup; conflicts are never resolved silently.

## Measurement and tests

`native/sentinel` (`mugen-sentinel`) samples the running session from `/proc`, sysfs and
DRM: memory, CPU, GPU power state, and with `pulse` the helpers a process starts and
its thread wake-ups. It never installs a unit or monitor. Private captures and reports
stay under ignored `local/sentinel/`. Headless scenarios run in a disposable Lilith
under `bwrap` (`scripts/lilith/sandbox.sh`, `test-sentinel.sh`, `test-metabolism.sh`,
`test-pulse.sh`) with small Rust clients in `tests/lilith/clients/` (`plock` frame
pacing, `mprisd` test MPRIS player, input and X11 probes). Stage hand-offs:
[Metabolism](METABOLISM.md) → [Pulse](PULSE.md) → [Cortex](CORTEX.md).

## AI context

- `AGENTS.md` (shared rules) + `CLAUDE.md` (imports it, adds Claude specifics).
- Graphify indexes the repo locally (AST: bash, python, lua, json, css; Markdown headings).
- QML is covered by `scripts/dev/qmlmap.py` → `docs/generated/` (Graphify has no QML extractor).
- RTK condenses shell output (global hooks). See `DEVELOPMENT.md`.
