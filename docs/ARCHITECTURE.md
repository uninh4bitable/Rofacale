# Architecture

## Layers

```
┌───────────────────────────── this repo (dev copy, git) ─────────────────────────────┐
│ config/  home/        what gets installed (mapped by manifest.tsv)                   │
│ manifest.tsv          repo path → target, policy, reload, flags                      │
│ packages/packages.tsv dependencies by component                                      │
│ lib/  *.sh            deploy engine, hardware detection, tools                       │
│ native/               Rust components (mugen-display), built by scripts/native.sh    │
│ local/ (gitignored)   per-machine overlays and notes                                 │
└──────────────┬──────────────────────────────────────────────▲───────────────────────┘
      deploy.sh │ (changed files only, backups, 3-way check)    │ sync.sh (privacy-scanned)
               ▼                                               │
┌────────────── installed copy ($XDG_CONFIG_HOME, $HOME) ───────┴──────────────────────┐
│ ~/.config/quickshell/mugen-shell   the shell Quickshell runs                         │
│ ~/.config/hypr/configs/*-overrides.lua, local.lua   our Hyprland layer               │
│ ~/.config/{kitty,cava,fastfetch,gtk-*,qt6ct,systemd/user}, ~/.zshrc                  │
│ ~/.local/bin/mugen-display   native display engine (make native-install)             │
└──────────────────────────────────────────────────────────────────────────────────────┘
┌────────────── provided by packages (not managed here) ───────────────────────────────┐
│ mugen-shell (upstream, built from the pinned commit): session wrapper, PAM, units,   │
│   /usr/share/mugen-shell/hypr base config, re-synced into ~/.config/hypr every login │
│ mugen-audio (Mugen.Audio QML module), mugen-ai (backend), Hyprland, Quickshell, …    │
└──────────────────────────────────────────────────────────────────────────────────────┘
```

## Hyprland config ownership

`/usr/share/mugen-shell/hypr` is copied into `~/.config/hypr` by `mugen-shell-sync` at every
login, so edits to `hyprland.lua`, `configs/keybinds.lua`, `configs/windowrules.lua`,
`configs/mugen-shell.lua` would be lost. `hyprland.lua` loads, in order: `colors.lua`
(matugen), `configs/mugen-shell.lua`, `configs/blur.lua` (shell settings), windowrules,
keybinds (which loads `keybind-overrides.lua`), and last `configs/user-overrides.lua`.

This repo owns only the override layer:

| File | Policy | Content |
|---|---|---|
| `configs/user-overrides.lua` | managed | window rules, opacity, blur edge rule, Game Mode preset, glass rules, autostart, cursor (if installed); loads `local.lua` first |
| `configs/keybind-overrides.lua` | managed | app keybinds (Legcord/TIDAL scratchpads, browser) |
| `configs/local.lua` | generated | GPU environment + monitors of *this* machine (`scripts/hw/gen-hypr-local.sh`) |
| `hyprshade.toml` | managed | legacy night-light schedule; read once by `mugen-display` to migrate (D12) |

## The shell tree

`config/quickshell/mugen-shell` is a full copy of upstream `shell/` plus local changes
(`docs/UPSTREAM.md`). It is vendored whole because Quickshell runs the directory as one
config; an overlay over upstream would need a merge step on every machine. Main areas:

| Dir | Role |
|---|---|
| `shell.qml` | entry point; other entry points: `lock-shell.qml`, `settings-shell.qml`, `yura-shell.qml`, `calendar-shell.qml` |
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
| `$XDG_CONFIG_HOME/mugen-shell/settings.json` | user settings (bar layout, glass, blur, …) | seed copy, private |
| `$XDG_CACHE_HOME/mugen-shell/` | palette, weather, art cache | no |
| `$XDG_STATE_HOME/mugen-shell/` | launcher/notification history, theme mode | no |
| `$XDG_DATA_HOME/mugen-shell/wallpapers/` | wallpapers | no (user-supplied) |
| `$XDG_CONFIG_HOME/mugen-ai/` | AI backend config and `.env` keys | no (private) |
| `$XDG_RUNTIME_DIR/mugen-game-mode` | Game Mode flag read by Hyprland and `Motion.qml` | runtime |
| `$XDG_CONFIG_HOME/mugen-shell/display.json` | Night Light and profile settings, written only by `mugen-display` | no |
| `$XDG_RUNTIME_DIR/mugen-display/` | engine socket `ipc.sock` (0600), single-instance lock, generated profile shaders | runtime |

## Display engine

`mugen-display` is one single-threaded Rust process (no async runtime) sleeping in `poll(2)` on
the Wayland connection, its socket, a realtime timerfd (scheduled switches; cancelled on clock
jumps and resume), a monotonic timerfd (fades, debounced saves), inotify (`/etc/localtime`, the
Game Mode flag) and Hyprland's event socket while a shader is active. It binds
`hyprland_ctm_control_manager_v1`, sends only finite non-negative matrices, and backs off when
another client already owns the controller (`blocked`). Clients speak newline-delimited JSON over
`$XDG_RUNTIME_DIR/mugen-display/ipc.sock`; every state change is pushed, nothing polls. The unit is
`PartOf=graphical-session.target`; settings are restored by the engine itself, without the shell.

## Deploy engine

See `DEPLOYMENT.md`. In short: each managed file is classified from three hashes
(repo, installed, last-synced base); only `CREATE`/`UPDATE` are written, atomically, after a
backup; conflicts are never resolved silently.

## AI context

- `AGENTS.md` (shared rules) + `CLAUDE.md` (imports it, adds Claude specifics).
- Graphify indexes the repo locally (AST: bash, python, lua, json, css; Markdown headings).
- QML is covered by `scripts/dev/qmlmap.py` → `docs/generated/` (Graphify has no QML extractor).
- RTK condenses shell output (global hooks). See `DEVELOPMENT.md`.
