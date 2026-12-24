# Architecture

## Layers

```
┌───────────────────────────── this repo (dev copy, git) ─────────────────────────────┐
│ config/  home/        what gets installed (mapped by manifest.tsv)                   │
│ manifest.tsv          repo path → target, policy, reload, flags                      │
│ packages/packages.tsv dependencies by component                                      │
│ lib/  *.sh            deploy engine, hardware detection, tools                       │
│ native/               Rust tools (lilithctl, birthdayctl, birthday-*), audio module  │
│ local/ (gitignored)   per-machine overlays and notes                                 │
└──────────────┬──────────────────────────────────────────────▲───────────────────────┘
      deploy.sh │ (changed files only, backups, 3-way check)    │ sync.sh (privacy-scanned)
               ▼                                               │
┌────────────── installed copy ($XDG_CONFIG_HOME, $HOME) ───────┴──────────────────────┐
│ ~/.config/birthday/shell   the scripts and defaults of the shell                     │
│ ~/.config/lilith/{session,startup}.sh   the Rofacale session (Lilith compositor)     │
│ ~/.config/{kitty,cava,fastfetch,gtk-*,qt6ct,systemd/user}, ~/.zshrc                  │
│ ~/.local/bin/{lilithctl,birthdayctl,birthday-*}                                      │
│ ~/.local/opt/lilith                                                                  │
└──────────────────────────────────────────────────────────────────────────────────────┘
┌────────────── provided by packages (not managed here) ───────────────────────────────┐
│ matugen, hyprpolkitagent, xdg-desktop-portal-wlr, system PAM files                   │
└──────────────────────────────────────────────────────────────────────────────────────┘
```

## Session and compositor

Rofacale is the only graphical session (D34). SDDM's `lilith-mugen.desktop` runs
`/usr/local/bin/lilith-mugen-session` → `~/.config/lilith/session.sh` (environment, GPU selection,
`session.local` host values) → `lilith -s startup.sh` (systemd user environment, shell, birthday-idle,
polkit agent, autostart). The compositor is upstream Lilith plus `compositor/lilith/patches`, built
into `~/.local/opt/lilith` (`docs/LILITH.md`). The shell and scripts talk to it through
`lilithctl` and the `LILITH_SOCKET` state stream; nothing reads or writes a Hyprland config.

### Lock and sleep

`birthday-idle` is one process that follows Wayland's idle notifications (and so honours caffeine), ScreenSaver cookies,
logind's idle blocks and the settings `lockTimer.minutes`, `idle.suspendMinutes` and `idle.dpmsMinutes` (10, 30 and 0; 0
is never for the last two). It asks for the lock with `scripts/birthday-lock.sh`, which is `birthday-shell secure`:

- `secure` starts a guard in a scope of its own (`birthday-shell guard`), unless there is one, and returns once the compositor has
  confirmed the lock. The guard starts `birthday-shell lock` and starts it again if it dies without an unlock.
- `--instant` is for the moment before a sleep that is coming: logind's delay is held until the lock is confirmed, and what had been
  typed is cleared. `--suspend` locks and then asks for the sleep; the lock refuses while somebody is typing.
- logind allows a delay, not a veto: a sleep that others ask for happens after its limit
  ([inhibitor locks](https://systemd.io/INHIBITOR_LOCKS/)), locked or not.

## The shell

`native/birthday-shell` is the whole shell, one program (`~/.local/bin/birthday-shell`, unit
`birthday.service`): one thread, one `poll`, no toolkit, no GPU. What it shows is a grid of six-byte
cells; the cells that changed are painted into shared memory and reported to the compositor (D58).

| Module | Role |
|---|---|
| `main` | the one surface, the loop, input, opening and closing |
| `grid`, `letters`, `sheet` | cells and inks, the letters, a surface with two buffers |
| `body` | the one body: the guts that are the bar, and turn into each panel and back (D61) |
| `swarm` | how the bar drags itself away and wells up again (D66) |
| `flesh` | how light becomes a letter, gauges and pictures, and the scene of the lock |
| `ui`, `panel` | words that can be pressed; what each panel says |
| `bar` | the one line at the bottom |
| `host` | the compositor's state stream, processor and memory, watched files, helpers |
| `ipc` | `birthday-shell call TARGET FUNCTION …`, over a socket in the runtime folder |
| `bus`, `tray`, `notes`, `music` | the session bus: status icons and their menus, notifications, players |
| `apps`, `lists`, `days`, `timer`, `capture`, `light`, `sound`, `set` | launcher; clipboard, networks, Bluetooth, files, marks; calendar and clock; countdown; recorder; brightness, colours, power; volume; settings |
| `theme`, `desk` | the palette; its export to the other programs, the cursor and the wallpaper |
| `keys` | the keyboard, with repeat, dead keys and compose |
| `lock`, `pam` | the lock screen, a process of its own; PAM in another, which can be killed |
| `guard` | starts the lock, and again if it dies (D69) |
| `wall` | pictures and films as the wallpaper, and the colours they give (D69) |

`config/birthday/shell` holds what it uses: `scripts/` (bash and python), `pam/unlock`,
`settings.default.json`, the list of keys, the shaders of the wallpaper. The path is the old one on
purpose: the running compositor has it compiled into its keys, and a release is switched as a whole there.
Several scripts are only a name that a key knows, for a mode of the program: `birthday-shell secure`, `shot`, `volume`, `wall`.
Helpers: `birthday-audio` (only with the volume open), `birthday-caffeine`, `birthdayctl` (calendar).

## Data the shell keeps outside the tree

| Path | What | In repo? |
|---|---|---|
| `$XDG_CONFIG_HOME/birthday/settings.json` | user settings (bar layout, animation speed, idle, …) | seed copy, private |
| `$XDG_CACHE_HOME/birthday/` | palette, art cache | no |
| `$XDG_STATE_HOME/birthday/` | launcher/notification history, theme mode | no |
| `$XDG_DATA_HOME/birthday/wallpapers/` | wallpapers | no (user-supplied) |
| `$XDG_DATA_HOME/birthday/calendar.db` | calendar events, through `birthdayctl` | no (private) |
| `$XDG_RUNTIME_DIR/birthday-game-mode` | Game Mode flag read by `birthday-display` and the shell | runtime |
| `$XDG_CONFIG_HOME/birthday/display.json` | Night Light and profile settings, written only by `birthday-display` | no |
| `$XDG_RUNTIME_DIR/birthday-display/` | engine socket `ipc.sock` (0600), single-instance lock | runtime |

## Display engine

`birthday-display` is one single-threaded Rust process (no async runtime) sleeping in `poll(2)` on
the Wayland connection, its socket, a realtime timerfd (scheduled switches; cancelled on clock
jumps and resume), a monotonic timerfd (fades, debounced saves), inotify (`/etc/localtime`, the
Game Mode flag). It binds `zwlr_gamma_control_manager_v1` per output, writes warmth and brightness
into the gamma ramps, and backs off when another client already owns an output's ramps
(`blocked`); saturation, contrast and gamma are shown in the settings preview only. Clients speak newline-delimited JSON over
`$XDG_RUNTIME_DIR/birthday-display/ipc.sock`; every state change is pushed, nothing polls. The unit is
`PartOf=graphical-session.target`; settings are restored by the engine itself, without the shell.

## Deploy engine

See `DEPLOYMENT.md`. In short: each managed file is classified from three hashes
(repo, installed, last-synced base); only `CREATE`/`UPDATE` are written, atomically, after a
backup; conflicts are never resolved silently.

## Measurement and tests

`native/sentinel` (`birthday-sentinel`) samples the running session from `/proc`, sysfs and
DRM: memory, CPU, GPU power state, and with `pulse` the helpers a process starts and
its thread wake-ups. It never installs a unit or monitor. Private captures and reports
stay under ignored `local/sentinel/`. Headless scenarios run in a disposable Lilith
under `bwrap` (`scripts/lilith/sandbox.sh`, `test-sentinel.sh`, `test-metabolism.sh`,
and others) with small Rust clients in `tests/lilith/clients/` (`plock` frame
pacing, `mprisd` test MPRIS player, input and X11 probes).

## AI context

- `AGENTS.md` (shared rules) + `CLAUDE.md` (imports it, adds Claude specifics).
- Graphify indexes the repo locally (AST: rust, bash, python, lua, json, css; Markdown headings).
- RTK condenses shell output (global hooks). See `DEVELOPMENT.md`.
