# AGENTS.md — shared rules for coding agents (Claude Code, Codex)

Rofacale (Beta): Arch dotfiles with Rofacale, a fork of Lilith (patched dwl compositor) and the
only graphical session (no Hyprland), and Birthday, a shell based on Mugen Shell (Quickshell/QML).
Code, paths and packages keep the upstream names (`lilith`, `mugen-shell`) for now (D36).
This repo is the **dev copy**;
installed files change only through `./deploy.sh --apply`. Private host notes: `local/NOTES.md`.
Shell vs upstream (what changed and why): `docs/UPSTREAM.md`; local features: `docs/FEATURES.md`.

## Map
`config/quickshell/mugen-shell/` shell (upstream + local changes, `docs/UPSTREAM.md`) ·
`compositor/lilith/` patches + `config_*.h` · `config/lilith/` session · `native/` Rust tools
(`lilithctl`, `mugen-display`) · `manifest.tsv` repo → install map ·
`packages/packages.tsv` deps · `lib/` deploy engine · `local/` gitignored host overlays ·
`greeter/` SDDM login theme (`scripts/greeter/`, `docs/GREETER.md`) ·
`docs/` on demand (`docs/ai/` = agent workflow, tools, benchmarks).

## Find before reading (cheapest first)
1. QML component/singleton: `make qml Q=<Name>` (API, uses/used-by), `scripts/dev/qmlmap.py usedby <Name> -d 2`.
2. sh/py/lua/json: `graphify def|callers|outline <X>`; broad questions: `graphify query "<q>" --budget 800`.
3. Then `rg` on the files named, and read only the needed lines.
Never load `graphify-out/graph.json`, all of `GRAPH_REPORT.md` or `docs/generated/qml-index.md`.
Indexes are not truth: confirm in the source before editing.

## Change
- Touch only what the task needs; no drive-by refactors, renames or reformatting.
- Shell/QML/Lilith work: use skill `mugen-dev`. Keep the visual language (`docs/DESIGN_SYSTEM.md`,
  `lib/Motion.qml`, `lib/Colors.qml`); honour `Motion.reduced` / Game Mode.
- New file under `config/` or `home/` → `manifest.tsv`. New dependency → `packages/packages.tsv`.
- New native client, daemon, backend or system utility → Rust in `native/` (D12); never C++, Python,
  Go or shell. `make native` checks and builds; `make native-install APPLY=1` installs.
  `*.frag` edit → `make shaders`. Host values → `~/.config/lilith/session.local` or `local/`, never shared files.
- Do not edit `~/.config/…` or `~/mugen-shell/…` unless asked (then `./sync.sh`).

## Validate → deploy
`make validate-fast` (seconds) · `make validate` (qmllint, shaders, native) ·
`make diff C=<component>` · `./deploy.sh --apply -c <component>` only when the user asked.
Never restart Lilith, log out, reboot, kill `mugen-screenrec`, or start a second shell/preview on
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
