# AGENTS.md — rules for coding agents (Claude Code, Codex, others)

Arch Linux + Hyprland (Lua config) + Mugen Shell (Quickshell/QML) dotfiles. This repo is the
**dev copy**; the installed files are separate and only change through `./deploy.sh --apply`.
Machine-specific notes, if present: `local/NOTES.md` (gitignored, never publish).

## Map
| Path | What |
|---|---|
| `config/quickshell/mugen-shell/` | the shell (upstream Mugen Shell + local changes, see `docs/UPSTREAM.md`) |
| `config/hypr/configs/{user,keybind}-overrides.lua` | the only Hyprland files we own; the rest of `~/.config/hypr` is shipped by the `mugen-shell` package and rewritten at every login |
| `manifest.tsv` | repo path → install path, policy (managed/seed/generated), reload, flags |
| `packages/packages.tsv` | dependencies by component (repo/aur/upstream/git, required/optional) |
| `lib/dotfiles.sh`, `lib/hw.sh` | deploy engine (paths, safety, state, backups) / hardware detection |
| `local/` | gitignored per-machine overlays (e.g. `local/config/hypr/configs/local.lua`) |
| `docs/` | `ARCHITECTURE` `DEVELOPMENT` `DEPLOYMENT` `DESIGN_SYSTEM` `HARDWARE` `DECISIONS` … read on demand |

## Finding code (cheapest first)
1. `graphify query "<question>" --budget 800` · `graphify def|callers|outline <X>` for sh/py/lua/json.
2. QML has no Graphify extractor: `make qml Q=<Name>` (API + uses/used-by), `scripts/dev/qmlmap.py usedby <Name> -d 2`,
   or `graphify section "components/…/<File>.qml"` (sections of `docs/generated/qml-index.md`).
3. Then `rg` on the few files named, then read only the needed lines.
Never load `graphify-out/graph.json` or all of `GRAPH_REPORT.md`/`qml-index.md` into context.
The graph is an index, not truth: confirm in the source before editing.

## Changing things
- Touch only files the task needs. No drive-by refactors, reformatting or renames.
- Keep the visual language: read `docs/DESIGN_SYSTEM.md` before any UI work; reuse `lib/Motion.qml`
  durations/easings and `lib/Colors.qml` tokens; honour `Motion.reduced` / Game Mode.
- New file under `config/` or `home/` → add it to `manifest.tsv` (validate fails otherwise).
- New dependency → `packages/packages.tsv` (verify the name with `pacman -Si` / AUR).
- Shader edit (`*.frag`) → `make shaders` (the `.qsb` must match; validate checks byte equality).
- Host-specific values (monitors, GPU env, device names) never go in shared files: use
  `configs/local.lua` (generated, `scripts/hw/gen-hypr-local.sh`) or `local/`.
- Do not edit `~/.config/...` or `~/mugen-shell/...` directly. Exception: an explicit user request;
  then run `./sync.sh` afterwards so the repo catches up.

## Validate → deploy
```bash
make validate-fast        # seconds; make validate for qmllint + shaders + Hyprland --verify-config
make diff C=<component>   # what would change in the installed copy
./deploy.sh --apply -c <component>   # only when the user asked to apply; backs up first
```
Reload is automatic and minimal (Hyprland: verify then `hyprctl reload`; Quickshell hot-reloads;
user units: daemon-reload). Never restart Hyprland, log out, reboot, or kill `mugen-screenrec`
(a recording in progress). Anything needing that: stop and ask.
After a task: `make graph-update` (AST only, seconds). Update docs only when a decision or a
convention changed (`docs/DECISIONS.md` for decisions).

## Safety
- No secrets, tokens, personal paths (`/home/<user>`), hostnames, MACs, UUIDs, locations, emails in
  tracked files. `scripts/validate.sh` scans; never weaken the scanner to pass.
- No `sudo`, package installs, driver/kernel/bootloader changes, `git push`, remote creation or
  publishing without explicit approval in the current conversation.
- Git: small logical commits on request only; never `reset --hard`, `clean -fdx`, force-push,
  or rewrite history. Don't change global git config.

## Style
Bash: `set -euo pipefail`, quote everything, NUL-safe loops, 2-space indent. QML/Lua: 4 spaces,
match the surrounding file. Comments explain *why*. Replies: short; no long recaps of routine work.
