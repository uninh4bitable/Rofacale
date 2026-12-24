# Agent benchmark (2026-12-09)

> T1 and T2 are about the QML shell and `qmlmap.py`, both gone since D58: `scripts/ai/bench.sh` needs a checkout from before.

Reproduce: `make ai-benchmark` (deterministic) · `make ai-benchmark LIVE=1` (+ headless Claude T1/T2)
· `make ai-context-check LIVE=1` (exact start-of-session tokens). n = 1 per configuration.

## Exactness
- **Exact**: model-reported usage (Claude `-p --output-format json`, Codex `exec --json`), turns,
  wall time, correctness against an `rg` ground truth.
- **Estimate**: o200k_base token counts for tool outputs (exact for GPT-4o-family tokenizers, not for
  Claude); Claude `total_cost_usd` is an API-price estimate, not what the subscription bills.
- **Not observable**: subscription limit consumption (neither CLI exposes it), Claude's
  per-session tokenizer for tool outputs offline. Bytes are never reported as tokens.

## L0 — instructions at session start (exact; repo minus empty dir)
| | Claude (Haiku tokenizer) | Codex |
|---|---|---|
| before (Phase I files, clean tree; repo minus empty dir under `~`) | 2,408 | 1,096 |
| after, uncommitted (24 changed files inflate the git-status block) | 3,042 | 1,128 |
| after, committed (same method as "before") | 2,306 | n/a (Codex out of quota) |
| **same path, same tree state: Phase I files vs Phase II files** (24,229 vs 24,060 total) | **−169** | **+32** (repo − empty dir; Codex has no git-status block) |
The decisive row is the same-path swap (real repo path, clean tree, Phase I `AGENTS.md`/`CLAUDE.md`
restored and the new skills/settings removed, then put back): Phase II carries two more skills, the
RTK rule Codex was missing and the delegation rules in fewer tokens. "Repo minus empty dir"
differences also include per-path effects (git status, `~/CLAUDE.md` when outside `~`), so they are
only comparable when taken the same way. Project `.claude/settings.json` adds no prompt tokens
(measured ±30).
Instruction bytes: AGENTS.md 4,072 → 3,247, CLAUDE.md 825 → 528 (−23 %); two repo skill
descriptions add ~860 B. Global (every Claude session, empty dir): 20,775 → 23,261 with the Qt docs MCP
(2,069) + claude-code-setup (136) + Qt skills (~280) → MCP replaced by a script, plugin disabled.
`~/CLAUDE.md` (outside the repo) costs a further 615 tokens in every session under `$HOME`.

## Tasks
| # | Task | Method | Result |
|---|---|---|---|
| T1 | locate a QML component + API | `qmlmap show` 368 tok vs whole file 4,390 tok | −92 %, API complete |
| T2 | singleton dependants | `qmlmap usedby` 74 tok, recall 7/7; `rg` 224 tok; Serena (qmlls) 1/11 on `Motion.dur` | qmlmap kept |
| T3 | animation anomaly | not measured: no reproducible anomaly fixture without running a second shell on the live desktop | — |
| T4 | large output | lint 98,720 → linter `--summary` 19,656 (lossless) / `rtk log` 170 (lossy, misreads lint); journal 165,786 → `rtk log` 607; Headroom 17,636 / opaque hash | RTK for logs, linter summary for lint |
| T5 | past decision | `graphify section` 125 tok vs whole DECISIONS.md 590 | section lookup |
| T6 | validate a change | `make validate-fast` 8.3 s | — |
| T7 | delegation | Claude→Codex (plugin task): 12 s, correct (11 files, 16 calls). Codex→Claude (`ask-claude.sh` from `codex exec`, workspace-write + network): 17 s, 7/7 correct; Claude 2 turns, 2.5 s; Codex 59,261 input tok (52,352 cached) | both directions work |
| T8 | independent review | Codex `/codex:review`: failed (ChatGPT usage limit, 59 s). Fallback `ask-claude.sh --model opus` with diff + criteria only: cycle 1 24 turns, 412 s, $1.98 → 12 findings (2 P1, 5 P2, 5 P3), all real; cycle 2 24 turns, 272 s, $1.21 → 9 fixed, 2 partial + 1 new P2 (same cause), closed by removing the permissions | review found what self-checks and `validate` missed |

## Live headless Claude (Sonnet, read-only; prompt tokens include cache reads)
| Configuration | T1 turns / prompt tok / $ / s | T2 turns / prompt tok / $ / s | T2 correct |
|---|---|---|---|
| baseline (Phase I AGENTS.md) | 2 / 51,789 / 0.074 / 4.3 | 2 / 51,821 / 0.065 / 3.4 | 7/7 |
| new AGENTS.md, `rg` listed first | 5 / 143,060 / 0.091 / 9.4 | 3 / 82,755 / 0.074 / 4.4 | 7/7 |
| QML lookup first again | 4 / 109,186 / 0.087 / 6.5 | 3 / 80,477 / 0.071 / 3.9 | 7/7 |
| final (committed, explicit empty API sections) | 5 / 115,966 / 0.110 / 5.5 | 3 / 79,968 / 0.071 / 4.1 | 7/7 |
Lesson: lookup order in L0 drives tool choice; with `rg` first the model skipped `qmlmap`. The
remaining extra turn was the model re-checking "no signals" in source because `qmlmap show` omitted
empty sections; it now prints them explicitly. The final T1 still took 5 turns: the model now
verifies the index against the source before answering, which AGENTS.md asks for ("indexes are
not truth"). That costs ≈ $0.03 and 1 s per lookup against the trust-the-index baseline, and
buys correctness; with n = 1 the turn counts also carry run-to-run variance.

Other measured runs: automation recommender (claude-code-setup) 4 turns, 24 s, $0.13; delegated
read-only task after permission tightening 2–3 turns, $0.05–0.07, 3–4 s, 7/7 correct.

## Overhead of the selected stack
Nothing resident is added by this repo (Serena removed). Measured RSS of what Codex itself keeps:
the plugin broker + `codex app-server` (~231 MB + node) from the first `/codex:*` call until the
Claude session ends (plugin SessionEnd hook), and Codex 0.175's own managed `app-server` daemon
(~409 MB, `--managed-daemon`, parent init). Close sessions that used Codex before gaming.
Hooks: unchanged count (RTK + Graphify per agent, Codex plugin lifecycle + optional stop gate).
Pre-commit: `validate --fast` ≈ 8 s per commit. Disk: Qt skills checkout + task-observer checkout
under `~/.local/share/agent-tools`.
