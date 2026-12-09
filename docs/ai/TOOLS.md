# Tool matrix (evaluated 2026-12-09)

Context cost = tokens added to every Claude session start (exact, measured with `make
ai-context-check LIVE=1`-style runs) unless noted. Versions and pins: `packages/ai-tools.tsv`.

| Tool | Source · license | Role | Claude | Codex | Context / compute | Decision |
|---|---|---|---|---|---|---|
| codex-plugin-cc 1.0.6 | openai/codex-plugin-cc | Claude → Codex tasks, reviews, stop gate | native | — (runs Codex) | small; app-server broker on demand | **keep**; gate per tier-3 session only |
| Graphify 0.9.129 | Graphify-Labs (uv tool) | architecture index, sh/py/lua/json | hook-guard | hook-check | 0 at start; local AST, no LLM | **keep** (one graph) |
| RTK 1.3.0 | rtk-ai/rtk | Bash output compression | hook | hook (verified rewrite, exit code kept) | 0 at start; µs–ms | **keep**; not for Read |
| qmlmap.py | repo | QML API / uses / used-by | yes | yes | 0; ~0.1 s | **keep** (7/7 recall on T2) |
| qt-qml, qt-qml-review | TheQtCompanyRnD/agent-skills @6b14b70 · BSD-3 | QML practice; review (Python linter, 274 files in 1.2 s) | user skill | user skill | ≈280 tok (both descriptions) | **keep**; linter in diff scope |
| Qt docs MCP | qt-docs-mcp.qt.io (no auth) | Qt API lookup (6.12 covered) | via script | via script | 2,069 tok/session when registered | **script** `scripts/ai/qt-docs.sh` |
| claude-code-setup 1.0.1 | anthropics/claude-plugins-official | one-off automation advice (read-only) | plugin | — | 136 tok when enabled | **installed, disabled**; run on demand |
| task-observer 3.14.0 @407f624 | rebelytics · CC BY 4.0 | skill-improvement proposals with approval | `--plugin-dir` per session | no (no official support; would shard the log) | core ~40 KB + 7-step start protocol | **opt-in** `make ai-observe` |
| Serena 2.1.0 | oraios/serena · GPL-3 | LSP navigation (qmlls6 6.12.1, lua/bash LS) | MCP | MCP | 4–12 KB schema; LS processes; 53 s first index; 64 MB | **rejected** |
| claude-mem 17.3.2 | thedotmack · Apache-2 | captured session memory | plugin+worker | partial | Bun worker + Chroma; Haiku call per observation | **rejected**, not installed |
| Headroom 0.46.0 | headroomlabs-ai · Apache-2 | request compression proxy / library | proxy | proxy | telemetry on by default | **rejected** after offline test |
| Context Mode 2.0.0-next | mksglu · ELv2 | sandboxed large outputs (FTS) | plugin+hooks | plugin | 9 MCP tools; denies Read >16 KB, cat/tail | **rejected**, not installed |
| qt-qml-profiler | Qt skills | qmlprofiler workflow | — | — | builds + launches the app | **rejected**: needs a QML-debug CMake build; Quickshell has none |
| qt-canvas2d | Qt skills | Qt Canvas Painter (6.12+) | — | — | — | **rejected**: Mugen uses QtQuick `Canvas` |
| Context7 | upstash/context7 | library docs | MCP/CLI | MCP | account/OAuth key | **rejected**: Qt docs script + local qmltypes cover it |
| Superpowers | obra/superpowers | workflow methodology | plugin | plugin | SessionStart injection; mandatory phases | **rejected**: duplicates `agent-handoff`, taxes simple tasks |

## Evidence behind the rejections
- **Serena** (tools interface; the default REPL interface runs arbitrary Python inside the MCP
  server, bypassing both agents' permission and hook layers). qmlls document symbols list methods and
  child objects but no properties or signals; references to the `Motion.dur()` singleton function:
  1 of 11 files (rg: 11 files, 16 calls); references to `TrayMenu.present()`: LSP error; workspace
  symbol search 12 s; qmlls crashed on `RecordRig.qml`. Graphify already covers sh/py/lua.
- **Headroom** (offline library, `HEADROOM_OFFLINE=1`, no proxy). o200k tokens, raw → RTK →
  Headroom: lint 98,720 → 170 → 35 (Headroom keeps only a retrieval hash usable through its
  proxy); journal 165,386 → 601 → 17,636; diff 3,218 → 2,862 → 3,113; QML read 4,390 → (blocked) →
  4,390. Headroom on top of RTK: 0 extra tokens saved on all four. Subscription OAuth through the proxy
  is undocumented; anonymous telemetry beacon on by default.
- **claude-mem**: global hooks on every tool call, an extra model call per observation (default
  Haiku on the subscription), redaction opt-in (off), telemetry on by default, a resident worker.
  Isolation of private data cannot be guaranteed → not activated. History lives in git,
  `docs/DECISIONS.md`, `PROGRESS.md`; Claude's native memory holds only user preferences.
- **Context Mode**: pre-release, source-available license, PreToolUse hooks that deny native reads
  and shell dumps — would stack a third interceptor on Bash next to RTK and Graphify. The large-output
  case is covered by: save raw output to a file, read the domain summary (`--summary`, `rtk log`), `rg`
  into the file for details.
- **claude-code-setup** recommendations adopted: project permission deny/ask list, git pre-commit
  `validate --fast`, `.serena/` ignored. Rejected: per-edit qmllint and Stop-time validate hooks
  (latency on every call/turn), extra QML reviewer subagent and scaffolding skill (covered by Qt
  skills + `mugen-dev`).
