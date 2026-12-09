# Decisions

Short records; newest last. Add one when a choice would otherwise be re-litigated.

### D1 — Vendor the whole shell tree, pin upstream for packages (2026-12-09)
Quickshell runs one directory, and ~80 of ~450 files carry local changes. An overlay on top of
upstream would need a merge step on every install. The tree is vendored under MIT with
provenance in `docs/UPSTREAM.md`; the upstream commit is pinned in `upstream.env` and used to
build the `mugen-shell`/`mugen-ai`/`mugen-audio` packages (session wrapper, PAM, units, QML
plugin) rather than re-implementing them.

### D2 — Own only the Hyprland override layer (2026-12-09)
`mugen-shell-sync` rewrites the shipped Hyprland files at every login, so managing them would be
futile. The repo manages `user-overrides.lua`, `keybind-overrides.lua`, `hyprshade.toml`, and
generates `local.lua`.

### D3 — Copies, not symlinks, between repo and installed files (2026-12-09)
Experiments in the repo must not hit the running desktop. Deploy copies changed files with a
3-way check, backups and rollback. The one pre-existing symlink (Quickshell config → a checkout)
is respected via the `root-link` manifest option.

### D4 — Host values split into `configs/local.lua` (2026-12-09)
GPU environment and monitor modes were in the shared override file. They moved to a generated,
never-overwritten `local.lua`; the author's exact values live in gitignored `local/`.
Hybrid laptops get the NVIDIA lines commented out by default.

### D5 — TSV manifest, bash engine, no extra runtime (2026-12-09)
TSV is greppable by agents and parseable without yq/jq. The engine depends only on coreutils,
findutils, awk and sed (tested with a minimal PATH).

### D6 — Local AST graph only; QML via a side index (2026-12-09)
Graphify 0.9.129 has no QML extractor and semantic extraction needs paid API calls. The graph
is built locally (`graphify update`), QML relations come from `scripts/dev/qmlmap.py`, and
`graphify-out/` is not committed (absolute paths, cheap to rebuild).

### D7 — Drivers: propose, never replace (2026-12-09)
A working driver (module version = userspace version) is kept even if it is not the one the
table would choose (e.g. nvidia-all builds). Legacy NVIDIA branches and microcode are reported,
not automated.

### D8 — Shared agent layer: AGENTS.md + `.agents/skills`, symlinked for Claude (2026-12-09)
Codex reads `AGENTS.md` and `.agents/skills`; Claude imports `AGENTS.md` and reads `.claude/skills`.
One copy of each skill lives in `.agents/skills`; `.claude/skills/<n>` are relative symlinks (the
only symlinks `validate.sh` accepts). Codex does not expand `@file` imports, so shared rules (incl.
the RTK note) live in `AGENTS.md` itself.

### D9 — Measured stack: no semantic LSP, no proxy, no captured memory (2026-12-09)
Serena, Headroom, claude-mem and Context Mode were evaluated against Graphify + qmlmap + RTK and
rejected on evidence (docs/ai/TOOLS.md). A tool joins only with a measured gain on this repo.

### D10 — Context budget: MCP servers off by default, scripts on demand (2026-12-09)
A registered MCP server's instructions cost every session (Qt docs MCP: 2,069 tokens). Lookups
that are occasional use a script (`scripts/ai/qt-docs.sh`); advisory plugins stay disabled
until needed.

### D11 — Review gate per risk, delegates never delegate (2026-12-09)
The Codex stop-time review gate reviews every Claude turn (and blocks the stop when Codex is
unavailable), so it is enabled only for tier-3 sessions. Enforced in code: `ask-claude.sh` refuses
to run as a delegate (`AI_DELEGATE_DEPTH`), allows read-only command forms (`make` only exact, no
generic runners), accepts `--write` only in a linked worktree and never lets a delegate commit; headless Claude runs disable the Codex plugin, so the longest
possible chain is Claude → Codex → Claude. The Claude → Codex direction (`/codex:rescue`) is bound by
instruction only: the coordinator runs write tasks from a worktree session. At most three review
cycles run before a task is marked blocked.
