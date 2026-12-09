# CLAUDE.md

@AGENTS.md

## Claude Code only
- Global hooks: `graphify hook-guard` nudges toward the graph; `rtk hook claude` rewrites Bash.
  In auto mode a rewritten command may come back for re-review: re-issue it verbatim, alone.
- Codex: `/codex:review`, `/codex:adversarial-review`, `/codex:rescue` (skill `agent-handoff`).
  Qt API questions: `scripts/ai/qt-docs.sh search "<q>" 6.12`. No subagents for routine lookups.
- `graphify` skill only for an LLM rebuild the user asked for. Scratch files → session scratchpad.
