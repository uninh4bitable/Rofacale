# Task template (copy to local/agent-runs/<ID>.md; keep it short)

ID: <short-kebab-id>
Objective: <one concrete outcome>
Base: <commit sha> on <branch>; worktree: <path or "main, read-only">
Relevant files: <paths, at most ~10; the delegate finds the rest via graph/qmlmap>
Constraints: follow AGENTS.md; <task-specific limits, e.g. keep Motion tokens, no new deps>
Writable: <exact files or globs; "none" for read-only>
Acceptance: <observable criteria, e.g. "Tray menu closes on second click; no binding-loop warning">
Tests: <commands that must pass, e.g. make validate>
Delivery: <format, e.g. "findings as P0–P3 with file:line" or "changes left uncommitted in the worktree + summary">
