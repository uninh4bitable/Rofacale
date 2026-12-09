---
name: agent-handoff
description: Multi-agent protocol between Claude Code and Codex in this repo — when to delegate or ask for an independent review, how to write a bounded task, worktree isolation, review findings (P0–P3), and the session handoff record in PROGRESS.md. Use when about to delegate work to the other agent, request or perform a review, run two agents in parallel, or resume/hand over unfinished work.
---

# Agent handoff

Either agent may coordinate a task. The coordinator owns integration, the final diff and the
handoff record. **A delegate never delegates again**; it reports back.

## 1. Classify before spending a second model
| Tier | Examples | Who |
|---|---|---|
| 0 mechanical | search, format, syntax check, data gathering | local tools/scripts only |
| 1 local | small isolated change | one agent implements + validates; no review |
| 2 complex | multi-component QML state, animations, services, concurrency, performance | one implements; the other reviews when it adds independent value |
| 3 critical | deploy/rollback, command execution, privacy, filesystem ops, power, capture/recording, process control | independent review + tests + evidence, always |
Effort: low/medium for tier 0–1 helpers; high/xhigh only for tier 2–3 reasoning.

## 2. Delegate a bounded task
Write the task with `references/task.md` (ID, objective, files, base commit, constraints,
acceptance, tests, writable files, delivery format). Send paths and commands, not file contents or
the conversation. The delegate reads AGENTS.md and the indexes itself.

| Coordinator → delegate | How |
|---|---|
| Claude → Codex (investigate/fix) | `/codex:rescue <task>` (`--background`, `--effort`, `--model`); results `/codex:status`, `/codex:result` |
| Claude → Codex (review) | `/codex:review --base <ref>` or `/codex:adversarial-review <focus>` |
| Codex → Claude | `scripts/ai/ask-claude.sh [--write] [--model opus] <task.md>` (needs approval to leave the sandbox: it calls the Claude API) |
`ask-claude.sh` enforces depth, read-only command forms and worktree-only writes. `/codex:rescue`
does not: put "you are a delegate, do not delegate" in the task and run `--write` tasks from a
worktree session. The plugin's stop-time review gate reviews **every** Claude turn end and blocks the
stop if Codex is unavailable: enable it only for a tier-3 session, then `--disable-review-gate`.
If Codex is out of quota, the fallback independent review is `ask-claude.sh --model opus` with a
review task (fresh context, diff + criteria only).

## 3. Parallel writers → worktrees
```bash
git worktree add ../dotfiles-wt/<ID> -b ai/<ID> <base>   # one per writing agent
git worktree list; git worktree remove ../dotfiles-wt/<ID> # after integration
```
Never two agents writing the same file. Shared coordination files (PROGRESS.md) have one writer:
the coordinator. Before integrating: `git status`, check for concurrent commits on the base, read the
diff, run the task's tests, then merge/cherry-pick without discarding user changes
(no `reset --hard`, no force). Remove worktrees once merged.

## 4. Review
The reviewer gets the diff range, the acceptance criteria and the relevant paths — not the
conversation. Findings, each with file:line, cause, impact, evidence:
**P0** critical (breakage, data loss, privacy/security) · **P1** real defect · **P2** justified
improvement · **P3** minor suggestion. No taste-only findings.
One review, then one re-check after fixes. Stop at 3 cycles: if a P0/P1 remains, mark the task
blocked in PROGRESS.md with the evidence instead of looping.

## 5. Handoff record (resume without rediscovery)
Unfinished or cross-session work → one block under `## Active work` in PROGRESS.md, written by the
coordinator, replaced (not appended) on update, deleted when merged:
```
### <ID> — <objective>            (owner: claude|codex, base: <commit>, branch/worktree: …)
State: in-progress|blocked|review · Decisions: … · Files: … · Tests: <cmd> → <result>
Blockers: … · Next: <one concrete action>
```
Facts derivable from git (diffs, commit list) are not copied. Durable decisions → docs/DECISIONS.md.
