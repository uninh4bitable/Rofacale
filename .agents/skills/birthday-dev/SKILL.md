---
name: birthday-dev
description: Engineering procedure for Birthday, the desktop shell (Rust, native/birthday-shell), and its scripts in this dotfiles repo — feature work, navigation, animation, and performance diagnosis. Use when a task changes or investigates native/birthday-shell/, config/birthday/shell/scripts/ or asks about a panel, the bar, the lock screen, an animation or what the shell costs. Not for deploy-only or docs-only tasks.
---

# Birthday development

One Rust program without toolkit or GPU: a grid of characters in shared memory. Source of truth is
the code; the indexes only tell you where to look.

## 1. Locate (cheapest first, stop when answered)
| Need | Command |
|---|---|
| what a module is for | `head -5 native/birthday-shell/src/<module>.rs`, or the table in docs/ARCHITECTURE.md |
| a symbol, its callers | `graphify def <X>` · `graphify callers <X>` |
| what a key or script can ask | `native/birthday-shell/src/ipc.rs` |
| a setting | `ITEMS` in `set.rs`, `config/birthday/shell/settings.default.json` |
| visual rules | `graphify section "Print"` / `"Words"` / `"Rules for new UI"` (docs/DESIGN_SYSTEM.md) |

The login theme (`greeter/`) is the only QML left: skills `qt-qml` and `qt-qml-review` for that.

## 2. Change
- A panel: a `Mode` in `main.rs`, its size and its text in `panel.rs`, what it does as an `Act` in `ui.rs`.
- Colours come from the inks, times from the constants in `main.rs`; ask `App::motion` before anything moves.
- Nothing blocks the one thread. A command goes through `Host::fetch` (its answer reaches
  `App::done`), a lasting helper through `Host::run`, a D-Bus call through `bus.rs`.
- Secrets never reach an argument, the environment of another program or a log.
- The lock is security: only a verdict of PAM calls `leave`. Read `lock.rs` and `pam.rs` whole first.
- New file under `config/` → `manifest.tsv`. New dependency → `packages/packages.tsv`; new crates need a reason.

## 3. Budget
At rest the bar crawls at 24 frames a second for about 1 % of one core, and 0 ticks when it is covered, tucked,
locked or without motion; about 3 MiB of its own (PSS); a panel open about 3 MiB; the lock about 6 MiB.
A frame of flesh costs under a millisecond. A change that moves one of these needs a reason.

## 4. Look at it
Never start a second shell on the live desktop. `scripts/lilith/sandbox.sh start --shell
config/birthday/shell` runs the release build in a headless Lilith of its own; `run`, `shot` and
`stop` do the rest. The system bus, NetworkManager, Bluetooth, the backlight and the sound in there
are the real ones: list, never act. `test-metabolism.sh` has none of them, so sleep is tested there.

## 5. Validate (all must pass before handing back)
`make validate-fast` → `make validate` (fmt, clippy, tests, the login theme) →
`scripts/lilith/test-metabolism.sh` for panels, lock and idle, `test-caffeine.sh`,
`test-real-wall-shell.sh PREFIX` for the wallpaper → `make diff C=<component>`. Never
`./deploy.sh --apply` unless the user asked. After integration: `make graph-update`.
