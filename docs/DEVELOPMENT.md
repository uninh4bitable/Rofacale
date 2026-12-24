# Development workflow

```bash
cd ~/Projects/dotfiles && claude     # or: codex
```

Both agents read `AGENTS.md` (Claude through `CLAUDE.md`). The loop:

1. **Locate** — Graphify for rust/bash/python/lua/json/css; the module table in `ARCHITECTURE.md` for the shell.
2. **Edit** only the files involved, in the repo.
3. **Validate** — `make validate-fast` (seconds) or `make validate` (adds the native checks and
   those of the login theme).
4. **Preview** — `make diff C=<component>`.
5. **Apply** — `./deploy.sh --apply -c <component>` (only when asked; backup + minimal reload).
6. **Refresh the index** — `make graph-update` (also done by the post-commit hook, `make hooks`).
7. **Commit** — small, logical commits.

If something was changed directly in the installed copy: `./sync.sh` (preview), then
`./sync.sh --apply`, review `git diff`, commit.

## Graphify (0.9.x, local AST, no LLM)

| Command | Use |
|---|---|
| `make graph` | full rebuild (`graphify update . --force`), seconds |
| `make graph-update` | incremental: re-extracts only changed files |
| `make graph-status` | nodes/edges, build time, files changed since |
| `graphify query "<question>" --budget 800` | files/symbols relevant to a question |
| `graphify def NAME` / `callers NAME` / `outline FILE` | precise `file:line` lookups |
| `graphify section "<heading>"` | text of one Markdown section |
| `graphify explain "X"` / `path "A" "B"` | neighbours / shortest relation |

What is indexed: code files Graphify supports (rust, bash, python, lua, json, css) and Markdown
headings (structural, no LLM). `.graphifyignore` excludes media, fonts, `.qsb`, `local/`,
fixtures and `graphify-out/`. `graphify-out/` is gitignored: it holds absolute paths and is
rebuilt locally in seconds.

Not indexed: the QML of the login theme, `.frag`, `.conf`/`.ini`.

Semantic (LLM) extraction exists (`graphify extract`, `/graphify`), but it needs an API key or the
assistant skill and costs tokens; it is not required for this repo and is never run by hooks.

## RTK

RTK hooks (global, installed per user) condense command output for Claude Code and Codex.
It complements Graphify (output size vs. navigation). `rtk gain` shows measured savings,
`rtk discover` lists missed opportunities, `rtk bypass <cmd>` prints unfiltered output.
Savings depend on usage; quote only numbers from `rtk gain`.

## Measuring the shell

`scripts/dev/shell-bench.sh [-d SECONDS] [-l LABEL] [-c] [-- COMMAND]` samples the shell, its lock
screen, `birthday-display` and Lilith from `/proc` over a window: CPU % (own and reaped children),
context switches/s, threads, RSS/PSS and, for i915 clients, GPU render-engine busy % and GPU memory.
Read-only; `-c` also lists child processes seen (50 ms sampler: very short children are missed, child
CPU is exact). The shell itself has no GPU client. `perf` cannot attach here (`perf_event_paranoid` 2,
Yama ptrace 1). The numbers of the QML shell: `docs/reports/2026-12-10-shell-repair.md`.

## Tests

`make test` runs its scenarios against a copy of the repo with a temporary `HOME`:
install, idempotency, update, per-component deploy, conflicts, adopt, private files, backups,
rollback, reverse sync, injected copy failure, paths with spaces, escape attempts, hardware
fixtures, missing optional tools, incremental Graphify update, uninstall. Hardware fixtures exercise the
decision logic only; they are not a hardware validation.

## Conventions

- Shell scripts: bash ≥ 5, `set -euo pipefail`, quoted expansions, NUL-separated loops, 2 spaces.
- Rust: `cargo fmt`, clippy without warnings; comments say why. The look: `DESIGN_SYSTEM.md`.
- Commits: imperative subject, one concern per commit.
