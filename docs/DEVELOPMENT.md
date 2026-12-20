# Development workflow

```bash
cd ~/Projects/dotfiles && claude     # or: codex
```

Both agents read `AGENTS.md` (Claude through `CLAUDE.md`). The loop:

1. **Locate** — Graphify for bash/python/lua/json/css; `make qml Q=Name` for QML.
2. **Edit** only the files involved, in the repo.
3. **Validate** — `make validate-fast` (seconds) or `make validate` (adds qmllint, shader
   recompilation and `Hyprland --verify-config` on a throw-away config tree).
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
| `graphify section "<heading>"` | text of one Markdown section (docs, QML index entries) |
| `graphify explain "X"` / `path "A" "B"` | neighbours / shortest relation |

What is indexed: code files Graphify supports (bash, python, lua, json, css) and Markdown
headings (structural, no LLM). `.graphifyignore` excludes media, fonts, `.qsb`, `local/`,
fixtures and `graphify-out/`. `graphify-out/` is gitignored: it holds absolute paths and is
rebuilt locally in seconds.

Not indexed natively: **QML**, `.frag`, `.conf`/`.ini`. Graphify 0.9.129 has no QML extractor.
Renaming `.qml` files to trick it is not an option. Instead:

- `scripts/dev/qmlmap.py build` (`make qml-index`) parses imports, `qmldir`, `pragma Singleton`,
  properties, signals, functions, instantiated types, script/shader/command string references,
  writing `docs/generated/qml-index.md` (one heading per file → `graphify section` works) and
  `docs/generated/qml-graph.json` (machine-readable).
- Edge provenance: `import` (explicit import resolved to an existing file), `same-dir`
  (QML's implicit directory import), `qmldir`. Script/shader/command entries are regex matches on
  string literals, labelled "text refs". Nothing is inferred from naming alone.
- Limits: dynamic loaders (`Loader { source: someVar }`, `Qt.createComponent(expr)`), JS-built
  command arrays and property-passed objects (e.g. `theme`) are not resolved; confirm in code.

Semantic (LLM) extraction exists (`graphify extract`, `/graphify`), but it needs an API key or the
assistant skill and costs tokens; it is not required for this repo and is never run by hooks.

## RTK

RTK hooks (global, installed per user) condense command output for Claude Code and Codex.
It complements Graphify (output size vs. navigation). `rtk gain` shows measured savings,
`rtk discover` lists missed opportunities, `rtk bypass <cmd>` prints unfiltered output.
Savings depend on usage; quote only numbers from `rtk gain`.

## Measuring the shell

`scripts/dev/shell-bench.sh [-d SECONDS] [-l LABEL] [-c] [-- COMMAND]` samples every Quickshell
process, `mugen-display` and Hyprland from `/proc` over a window: CPU % (own and reaped children),
context switches/s, threads, RSS/PSS and, for i915 clients, GPU render-engine busy % and GPU memory.
Read-only; `-c` also lists child processes seen (50 ms sampler: very short children are missed, child
CPU is exact). Frame timing: run a test instance with `QSG_RENDER_TIMING=1` and
`quickshell --log-times`; repaint sources: `QSG_VISUALIZE=changes`. Both replace the live shell for the
run, so restart `mugen-shell.service` afterwards.

Conditions decide the numbers: ambient motion runs until 90 s without input (`Motion.ambient`), so
compare "active" and "true idle" separately, and remember the bar layer stays grown after the first
tall panel (`windows/Bar.qml`). `perf` cannot attach here (`perf_event_paranoid` 2, Yama ptrace 1).
Method and results: `docs/reports/2026-12-10-shell-repair.md`.

## Tests

`make test` (≈6 min) runs 16 scenarios against a copy of the repo with a temporary `HOME`:
install, idempotency, update, per-component deploy, conflicts, adopt, private files, backups,
rollback, reverse sync, injected copy failure, paths with spaces, escape attempts, hardware
fixtures, missing optional tools, incremental Graphify update, uninstall. Hardware fixtures exercise the
decision logic only; they are not a hardware validation.

## Conventions

- Shell scripts: bash ≥ 5, `set -euo pipefail`, quoted expansions, NUL-separated loops, 2 spaces.
- QML: follow the file you edit (4 spaces); durations/easing from `Motion`, colours from the
  palette passed as `theme` / `Colors`. See `DESIGN_SYSTEM.md`.
- Lua (Hyprland): only in the override files; host values in `local.lua`.
- Commits: imperative subject, one concern per commit.
