# Agent infrastructure (Claude Code + Codex)

Small, shared, measured. Nothing here is needed to install the dotfiles; it only serves the agents
that develop them. Tool choices and evidence: [TOOLS.md](TOOLS.md). Numbers: [BENCHMARK.md](BENCHMARK.md).

## Knowledge levels (what loads when)
| Level | Content | Loaded |
|---|---|---|
| L0 | `AGENTS.md` (shared), `CLAUDE.md` (imports it + 3 Claude lines), skill names/descriptions | every session |
| L1 | `make qml`, `qmlmap.py`, `graphify query/def/callers/section`, `PROGRESS.md` active work | per task, on demand |
| L2 | skills `mugen-dev`, `agent-handoff`, `qt-qml`, `qt-qml-review`; `docs/*.md`; `scripts/ai/qt-docs.sh` | when the task matches |
| L3 | `docs/DECISIONS.md`, git history, `local/agent-runs/*.json` (delegation results) | when asked "why/when" |
| L4 | source, full logs, lint output, profiles | last, only the needed lines |
One canonical graph (`graphify-out/`, local AST) serves both agents; it is refreshed by the
post-commit hook, not after each edit. Code is the source of truth over every index.

## Shared pieces and where each agent finds them
| Piece | Claude Code | Codex |
|---|---|---|
| rules | `CLAUDE.md` → `@AGENTS.md` | `AGENTS.md` (Codex does not expand `@` imports) |
| repo skills | `.claude/skills/<n>` → symlink to `.agents/skills/<n>` | `.agents/skills/<n>` |
| Qt skills (pinned) | `~/.claude/skills/<n>` → `~/.agents/skills/<n>` | `~/.agents/skills/<n>` (listed as `qt-development-skills:<n>`) |
| RTK | `rtk hook claude` (PreToolUse Bash) | `rtk hook codex` (PreToolUse Bash) |
| Graphify | `graphify hook-guard` (search/read/compact) | `graphify hook-check` (Bash) |
| Qt docs | `scripts/ai/qt-docs.sh` | same |
| delegation | official plugin `/codex:*` → Codex | `scripts/ai/ask-claude.sh` → Claude |
| permissions | `.claude/settings.json`: deny huge generated reads and session-killing commands; ask for deploy/sync/rollback `--apply`, push, `sudo`, edits to installed copies | Codex sandbox (workspace-write; network and outside writes need approval) |
| commit gate | `.git/hooks/pre-commit` → `validate --fast` (any committer; `make hooks`) | same |

## Daily use
```bash
cd ~/Projects/dotfiles && claude        # or: codex
make ai-status                          # versions, review gate, graph freshness, skills, worktrees
make ai-doctor                          # hooks, imports, skill links, stray processes
```
- A complex change: ask either agent; it classifies the task (skill `agent-handoff`: tiers 0–3),
  implements with `mugen-dev`, validates, and requests an independent review for tier 2–3.
- Review from Claude: `/codex:review --base <ref>` (or `/codex:adversarial-review`).
  Delegate from Claude: `/codex:rescue <task>`. From Codex: `scripts/ai/ask-claude.sh <task.md>`
  (Codex asks to run it outside the sandbox, or run Codex with workspace-write + network access).
- Stop-time review gate (`/codex:setup --enable-review-gate`): every Claude turn end runs a Codex
  review. Turn it on for a tier-3 session only, then `--disable-review-gate`.
- Skill-improvement session (opt-in): `make ai-observe` starts Claude with the official
  `task-observer` skill and its log pinned to `~/.local/state/agent-observations/dotfiles`.
  Proposals are staged for approval; nothing changes a skill until you accept it.
- Resume after a break or compaction: `PROGRESS.md` → `## Active work`, then `git log`.

## Maintenance
`make ai-tools` (pins vs installed) · `make ai-context-check [LIVE=1]` · `make ai-benchmark [LIVE=1]`
· `make ai-skills-install|ai-skills-remove` · inventory in `packages/ai-tools.tsv`.

## Known conflicts and limits
- RTK rewrite + auto-mode permission classifier: a rewritten Bash command is sent back once for
  review (one extra round trip). Writing the `rtk …` form yourself avoids it for listed commands.
- `rtk read` blocks files over ~450 lines and `rtk log` misclassifies linter output; do not enable
  RTK for the Read tool (`rtk init -g` suggests it) and use the linter's own `--summary`.
- The interactive `ls` alias (`eza … --icons`) takes the next path as the `--icons` value in eza
  0.23, so `ls <path>` fails in Claude's shell (Codex's login shell has no alias). Use `find`/`rtk ls`;
  the user-side fix is `--icons=auto` in the alias.
- `~/.codex/AGENTS.md` (written by `rtk init --codex`) holds only `@~/.codex/RTK.md`, which Codex
  reads as literal text; the RTK rule is therefore repeated in the repo `AGENTS.md`.
- `~/CLAUDE.md` (Graphify integration for a home-wide graph) adds ~615 tokens to every Claude
  session under `$HOME`; it is outside this repo and left as is.
- Codex skill lists include app plugins (pages, sites, work-pets…) unrelated to this repo.
- Memory while gaming: a Claude session that used `/codex:*` keeps the plugin broker + Codex
  app-server (~231 MB + node) until it ends; Codex 0.175 also runs its own managed app-server daemon
  (~409 MB). Neither is started by this repo's scripts.
- An out-of-quota Codex retries silently in `codex exec`; every scripted Codex call here is bounded
  with `timeout`, and the stop-review gate would block every Claude turn end (keep it off).

## Rollback
Repo: `git revert` the agent-infrastructure commits. User level:
`make ai-skills-remove` · `claude plugin uninstall claude-code-setup@claude-plugins-official` ·
`rm -rf ~/.local/share/agent-tools ~/.local/state/agent-observations` · `/codex:setup --disable-review-gate`.
Serena, Headroom, claude-mem, Context Mode, Context7 and Superpowers left nothing installed.
