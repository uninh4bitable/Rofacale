# Maintenance entry points. `make` alone prints help; nothing here installs packages.
# Targets that write installed files need APPLY=1 (deploy, sync, rollback).
SHELL := /usr/bin/env bash
.DEFAULT_GOAL := help
C ?=
COMP := $(if $(C),--component $(C),)
ID ?= last
Q ?=

.PHONY: help status doctor validate validate-fast test diff deploy-check deploy sync-check sync \
        rollback rollback-list components hw qml-index qml shaders native native-install native-rollback \
        graph graph-update graph-status hooks \
        ai-status ai-doctor ai-tools ai-context-check ai-benchmark ai-skills-install ai-skills-remove ai-observe

help: ## this help
	@awk 'BEGIN{FS=":.*## "} /^[a-z-]+:.*## /{printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)
	@echo "  Variables: C=<component>  ID=<backup id|last>  Q=<QML name>  APPLY=1  LIVE=1"

status: ## git status + deployment drift summary (read-only)
	@git status --short --branch | head -20
	@./deploy.sh --dry-run $(COMP) | tail -n 3

doctor: ## health check of the installed desktop and dev tools (read-only)
	@./doctor.sh

validate: ## all static checks: syntax, qmllint, shaders, privacy
	@scripts/validate.sh

validate-fast: ## quick static checks (no qmllint/shaders)
	@scripts/validate.sh --fast

test: ## deploy/sync/rollback/installer tests in a throw-away HOME
	@tests/run.sh
	@tests/lilith-activation.sh
	@QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software /usr/lib/qt6/bin/qmltestrunner -input tests/lock
	@QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software /usr/lib/qt6/bin/qmltestrunner -input tests/bar

diff: ## unified diff of pending deploy changes (read-only)
	@./deploy.sh --dry-run --diff $(COMP)

deploy-check: ## deploy plan (read-only)
	@./deploy.sh --dry-run $(COMP)

deploy: ## deploy changed files (needs APPLY=1)
	@if [ "$(APPLY)" = 1 ]; then ./deploy.sh --apply $(COMP); else ./deploy.sh --dry-run $(COMP); echo "(dry run: add APPLY=1 to write)"; fi

sync-check: ## files edited in the installed copy (read-only)
	@./sync.sh --dry-run $(COMP)

sync: ## import installed edits into the repo (needs APPLY=1)
	@if [ "$(APPLY)" = 1 ]; then ./sync.sh --apply $(COMP); else ./sync.sh --dry-run $(COMP); echo "(dry run: add APPLY=1 to write)"; fi

rollback-list: ## list backups
	@./rollback.sh --list

rollback: ## restore backup ID (default last; needs APPLY=1)
	@if [ "$(APPLY)" = 1 ]; then ./rollback.sh --restore $(ID) --apply; else ./rollback.sh --restore $(ID); echo "(dry run: add APPLY=1 to restore)"; fi

components: ## list manifest components
	@awk -F'\t' '!/^#/ && NF>=5 {n[$$1]++} END{for (c in n) printf "  %-22s %d entr%s\n", c, n[c], (n[c]>1?"ies":"y")}' manifest.tsv | sort

hw: ## hardware detection report + proposed driver packages (read-only)
	@bash -c 'source lib/hw.sh; r=$$(hw_report); echo "$$r"; echo "proposed:"; hw_driver_packages "$$r" | sed "s/^/  /"'

qml-index: ## regenerate docs/generated/qml-index.md + qml-graph.json
	@scripts/dev/qmlmap.py build

qml: ## show one QML component: make qml Q=TrayMenu
	@scripts/dev/qmlmap.py show "$(Q)"

shaders: ## recompile changed .frag -> .frag.qsb (qt6-shadertools)
	@find config/quickshell/mugen-shell -name '*.frag' -print0 | while IFS= read -r -d '' f; do \
	  /usr/lib/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o "$$f.qsb.new" "$$f" >/dev/null || { rm -f "$$f.qsb.new"; echo "FAILED $$f"; exit 1; }; \
	  if cmp -s "$$f.qsb.new" "$$f.qsb"; then rm -f "$$f.qsb.new"; else mv -f "$$f.qsb.new" "$$f.qsb"; echo "rebuilt $$f.qsb"; fi; done

native: ## Rust components: fmt, clippy, tests, release build
	@scripts/native.sh check && scripts/native.sh build

native-install: ## build and install native binaries into ~/.local/bin (needs APPLY=1)
	@if [ "$(APPLY)" = 1 ]; then scripts/native.sh install; else scripts/native.sh build; echo "(built only: add APPLY=1 to install)"; fi

native-rollback: ## put the previous native binaries back (needs APPLY=1)
	@if [ "$(APPLY)" = 1 ]; then scripts/native.sh rollback; else echo "(dry run: add APPLY=1 to roll back)"; fi

graph: qml-index ## (re)build the Graphify index from scratch (local AST, no LLM)
	@GRAPHIFY_FORCE=1 graphify update . --force

graph-update: qml-index ## incremental Graphify update (changed files only, cached AST)
	@graphify update .

graph-status: ## graph size and files changed since the last build
	@if [ -f graphify-out/graph.json ]; then \
	  jq -r '"nodes: \(.nodes|length)  edges: \((.links // .edges)|length)"' graphify-out/graph.json; \
	  echo "built: $$(date -r graphify-out/graph.json '+%F %T')"; \
	  n=$$(git ls-files -z -co --exclude-standard | xargs -0 -I{} find {} -newer graphify-out/graph.json 2>/dev/null | grep -vcE '\.(png|svg|jpg|qsb|otf|ttf)$$'); \
	  echo "changed since: $$n file(s)$$( [ "$$n" -gt 0 ] && echo ' -> make graph-update')"; \
	else echo "no graph: make graph"; fi

hooks: ## install local git hooks: pre-commit (validate --fast), post-commit (QML index + graph refresh)
	@for h in pre-commit post-commit; do install -m 755 scripts/dev/git-hooks/$$h .git/hooks/$$h && echo "installed .git/hooks/$$h"; done

# ---- agent tooling (optional; docs/ai/). Read-only unless noted.
ai-status: ## agents: versions, plugins, review gate, graph, skills, worktrees
	@scripts/ai/ai.sh status

ai-doctor: ## agents: hook/import/skill checks, stray processes
	@scripts/ai/ai.sh doctor

ai-tools: ## agents: inventory (packages/ai-tools.tsv) vs installed versions
	@scripts/ai/ai.sh tools

ai-context-check: ## agents: start-of-session instruction size (LIVE=1: exact tokens, 4 tiny model calls)
	@scripts/ai/ai.sh context $(if $(filter 1,$(LIVE)),--live,)

ai-benchmark: ## agents: navigation/output benchmarks (LIVE=1: + headless Claude tasks, costs cents)
	@scripts/ai/bench.sh $(if $(filter 1,$(LIVE)),--live,)

ai-skills-install: ## agents: link pinned external skills (Qt) for Claude and Codex (writes ~/.agents, ~/.claude)
	@scripts/ai/ai.sh skills-install

ai-skills-remove: ## agents: remove those skill links
	@scripts/ai/ai.sh skills-remove

ai-observe: ## agents: start a Claude session with the opt-in task-observer skill
	@scripts/ai/ai.sh observe

.PHONY: sentinel-night
sentinel-night: ## inspect, replay or report private night variants (ACTION=status|replay|report)
	@cargo run --offline --locked --quiet --manifest-path native/Cargo.toml -p sentinel-night -- "$${ACTION:-status}" $(if $(filter 1,$(JSON)),--json)

.PHONY: sentinel-baseline sentinel-metabolism sentinel-pulse sentinel-cortex
sentinel-baseline: ## detach a Stage 01 reference (60 s clean, 3 x 60 s, 20 min soak)
sentinel-metabolism: ## repeat the clean reference after deploying Stage 02
sentinel-cortex: ## Stage 04 reference including pulse, requires HISTORY=cold|warm
sentinel-pulse: ## repeat it after deploying Stage 03, plus 5 min of shell activity (pulse); HISTORY=cold|warm
sentinel-baseline sentinel-metabolism sentinel-pulse sentinel-cortex:
	@set -euo pipefail; umask 077; \
	if pgrep -x codex >&2; then \
	  echo "Codex still running (PIDs above). Capture NOT started. Inspect with ps -C codex -o pid,ppid,etime,comm." >&2; exit 1; \
	else test "$$?" -eq 1 || exit 1; fi; \
	history="$${HISTORY:-unrecorded}"; \
	case $$history in cold|warm|unrecorded) ;; *) echo "HISTORY is cold or warm (docs/SENTINEL.md)" >&2; exit 2 ;; esac; \
	s="$$PWD/native/target/release/mugen-sentinel"; \
	"$$s" --help >/dev/null; \
	mkdir -p local/sentinel; \
	case "$@" in sentinel-cortex) stage=stage04 ;; sentinel-pulse) stage=stage03 ;; sentinel-metabolism) stage=stage02 ;; *) stage=stage01 ;; esac; \
	if [[ $$stage == stage04 && $$history == unrecorded ]]; then echo "Specify HISTORY=cold or HISTORY=warm" >&2; exit 2; fi; \
	d=$$(mktemp -d "$$PWD/local/sentinel/$$stage-$$(date -u +%Y%m%dT%H%M%SZ).XXXXXXXX"); \
	echo "Results: $$d"; \
	{ date -u +%FT%TZ; readlink -f "$$HOME/.config/quickshell/mugen-shell"; \
	  sha256sum "$$s" "$$HOME/.local/opt/lilith/bin/lilith" "$$HOME/.config/mugen-shell/settings.json"; \
	  if [[ $$stage != stage01 ]]; then \
	    sha256sum "$$HOME/.config/quickshell/mugen-shell/"{shell.qml,components/bar/BarPanels.qml,lock-shell.qml}; \
	    systemctl --user show mugen-shell.service -p MainPID -p DropInPaths; \
	    pid=$$(systemctl --user show mugen-shell.service -p MainPID --value); \
	    [[ $$pid =~ ^[1-9][0-9]*$$ ]] && test -r "/proc/$$pid/environ" || exit 1; \
	    readlink "/proc/$$pid/exe"; sha256sum "/proc/$$pid/exe"; \
	    awk -v RS='\0' '/^(MUGEN_SCOPED_ALLOCATOR|MALLOC_CONF)=/' "/proc/$$pid/environ"; \
	    idle=$$(systemctl --user show mugen-idle.service -p MainPID --value); \
	    [[ $$idle =~ ^[1-9][0-9]*$$ ]] || exit 1; \
	    readlink "/proc/$$idle/exe"; sha256sum "/proc/$$idle/exe"; \
	  fi; \
	  if [[ $$stage == stage03 || $$stage == stage04 ]]; then \
	    sha256sum "$$HOME/.config/quickshell/mugen-shell/"{components/managers/{AudioManager,MusicPlayerManager,WallpaperManager}.qml,lib/TimerManager.qml}; \
	    c=$$(timeout 5 "$$HOME/.config/quickshell/mugen-shell/scripts/qs-ipc.sh" caffeine active 2>/dev/null | tail -n1 || true); \
	    case $$c in true) c=on ;; false) c=off ;; *) c=unknown ;; esac; \
	    printf 'caffeine %s (ipc at launch; per sample in the JSON)\n' "$$c"; \
	    if [[ $$stage == stage04 ]]; then \
	      sha256sum "$$HOME/.config/quickshell/mugen-shell/components/managers/IdleInhibitorManager.qml"; \
	      [[ $$c == on || $$c == off ]] || { echo "Unknown Caffeine state" >&2; exit 1; }; \
	      for helper in mugen-audio mugen-caffeine; do \
	        if [[ $$helper == mugen-caffeine && $$c == off ]]; then continue; fi; \
	        child=$$(pgrep -P "$$pid" -x "$$helper") || { echo "Missing $$helper" >&2; exit 1; }; \
	        [[ $$child =~ ^[1-9][0-9]*$$ ]] || exit 1; \
	        readlink "/proc/$$child/exe"; sha256sum "/proc/$$child/exe"; \
	      done; \
	    fi; \
	    printf 'clock.showSeconds %s\n' "$$(jq -r '.clock.showSeconds // false' "$$HOME/.config/mugen-shell/settings.json")"; \
	  fi; \
	  pid=$$(systemctl --user show mugen-shell.service -p MainPID --value); \
	  [[ $$pid =~ ^[1-9][0-9]*$$ ]] && printf 'shell age %s s\n' "$$(ps -o etimes= -p "$$pid" | tr -d ' ')"; \
	  printf 'panel history %s\n' "$$history"; \
	} > "$$d/install.txt"; \
	nohup setsid -f "$$s" "$$stage" "$$d" </dev/null >"$$d/launcher.log" 2>"$$d/sentinel.log"; \
	minutes=25; if [[ $$stage == stage03 || $$stage == stage04 ]]; then minutes=30; fi; \
	echo "Close external apps. Allow $$minutes minutes after closing the last one. See sentinel.log for status."
