# AGENTS.md — shared rules for coding agents (Claude Code, Codex)

Rofacale (Beta): Arch dotfiles with Rofacale, a fork of Lilith (patched dwl compositor) and the
only graphical session (no Hyprland), and Birthday, a desktop shell written in Rust that is nothing but
characters (D58). It began as Mugen Shell.
The compositor keeps the name `lilith` in code and paths (D36); the shell is `birthday` everywhere (D57).
This repo is the **dev copy**;
installed files change only through `./deploy.sh --apply`. Private host notes: `local/NOTES.md`.
Where the shell comes from: `docs/UPSTREAM.md`; features: `docs/FEATURES.md`.

## Map
`native/birthday-shell/` shell, `config/birthday/shell/` its scripts and defaults (origin: `docs/UPSTREAM.md`) ·
`compositor/lilith/` patches + `config_*.h` · `config/lilith/` session · `native/` Rust
(also `lilithctl`, `birthday-display`) · `manifest.tsv` repo → install map ·
`packages/packages.tsv` deps · `lib/` deploy engine · `local/` gitignored host overlays ·
`greeter/` SDDM login theme (`scripts/greeter/`, `docs/GREETER.md`) ·
`docs/` on demand (`docs/ai/` = agent workflow, tools, benchmarks).

## Find before reading (cheapest first)
1. The shell: the module table in `docs/ARCHITECTURE.md`.
2. rs/sh/py/lua/json: `graphify def|callers|outline <X>`; broad questions: `graphify query "<q>" --budget 800`.
3. Then `rg` on the files named, and read only the needed lines.
Never load `graphify-out/graph.json` or all of `GRAPH_REPORT.md`.
Indexes are not truth: confirm in the source before editing.

## Change
- Touch only what the task needs; no drive-by refactors, renames or reformatting.
- Shell/Lilith work: use skill `mugen-dev`. Keep the visual language (`docs/DESIGN_SYSTEM.md`);
  honour reduced motion / Game Mode (`App::motion`).
- New file under `config/` or `home/` → `manifest.tsv`. New dependency → `packages/packages.tsv`.
- New native client, daemon, backend or system utility → Rust in `native/` (D12); never C++, Python,
  Go or shell. `make native` checks and builds; `make native-install APPLY=1` installs.
  Greeter `*.frag` edit → `scripts/greeter/greeter.sh shaders`. Host values → `~/.config/lilith/session.local` or `local/`, never shared files.
- Do not edit `~/.config/…` unless asked (then `./sync.sh`).

## Validate → deploy
`make validate-fast` (seconds) · `make validate` (native, login theme) ·
`make diff C=<component>` · `./deploy.sh --apply -c <component>` only when the user asked.
Never restart Lilith, log out, reboot, kill `birthday-screenrec`, or start a second shell/preview on
the live desktop: ask. After integrating: `make graph-update`. Decisions → `docs/DECISIONS.md`;
unfinished work → `PROGRESS.md` (skill `agent-handoff`).

## Agents
- Shell output is condensed by RTK; trust it. If unusable, re-run as `rtk bypass <cmd>`.
  Never feed `rtk …` output into another program (pipes, `$(…)`).
- Delegation, reviews, parallel worktrees: skill `agent-handoff`. A delegate never delegates again.
- Project facts go in the repo (docs, PROGRESS.md), not in agent memories.

## Safety
- No secrets, tokens, personal paths (`/home/<user>`), hostnames, MACs, UUIDs, locations, emails in
  tracked files. `scripts/validate.sh` scans; never weaken the scanner to pass.
- No `sudo`, package installs, driver/kernel/bootloader changes, `git push`, remote creation or
  publishing without explicit approval in the current conversation.
- Git: small logical commits on request only; never `reset --hard`, `clean -fdx`, force-push,
  or rewrite history. Don't change global git config.

Style: Bash `set -euo pipefail`, quote everything, NUL-safe loops, 2-space indent; QML/Lua 4 spaces,
match the file. Comments explain *why*. Replies short; no recaps of routine work.
