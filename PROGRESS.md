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
| 7 AI context | done | `AGENTS.md`, `CLAUDE.md`, Graphify AST graph, QML index (`make qml-index`), post-commit hook |
| 8 Validation | done | `make validate` 0 fail; `make test` 16 scenarios pass |
| 9 Docs & Git | done | `README`, `docs/`, `LICENSE`, `THIRD_PARTY_NOTICES`; repo-local git identity, logical local commits |
| 10 First deploy | done | `hypr`, `hypr-local`, `zsh` applied on this machine (backup `20261209T145433-2651-deploy`); all components IN_SYNC |

## Phase II — multi-agent infrastructure (2026-12-09): done; local commits only
Shared rules/skills for Claude Code and Codex, delegation both ways, permission + commit gates,
measured tool selection. Overview `docs/ai/README.md`, evidence `docs/ai/TOOLS.md`,
numbers `docs/ai/BENCHMARK.md`. Open items needing the user: see "Next steps" 3–5.

## Active work
<!-- One block per unfinished task, written by its coordinator (skill agent-handoff). None open. -->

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
