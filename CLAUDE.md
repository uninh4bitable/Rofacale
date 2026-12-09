# CLAUDE.md

@AGENTS.md

## Claude Code specifics
- Graphify hooks are global (`~/.claude/settings.json`: `graphify hook-guard`, `rtk hook claude`);
  they nudge toward the graph before Grep/Read. For QML, the nudge points at `docs/generated/qml-index.md`
  sections — use `make qml Q=…` or `graphify section` instead of reading the whole index.
- Shell output is condensed by RTK. Trust it; re-run as `rtk bypass <cmd>` only when output is
  empty/garbled or a debug needs the full text.
- Use the `graphify` skill only to rebuild with semantic (LLM) extraction, and only when asked:
  the default `make graph` / `make graph-update` is local AST and free.
- Do not spawn subagents for routine lookups; the graph + `qmlmap.py` answer most "where is X".
- Scratch files go to the session scratchpad, never into this repo.
