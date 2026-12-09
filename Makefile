# Maintenance entry points. `make` alone prints help; nothing here installs packages.
# Targets that write installed files need APPLY=1 (deploy, sync, rollback).
SHELL := /usr/bin/env bash
.DEFAULT_GOAL := help
C ?=
COMP := $(if $(C),--component $(C),)
ID ?= last
Q ?=

.PHONY: help status doctor validate validate-fast test diff deploy-check deploy sync-check sync \
        rollback rollback-list components hw qml-index qml shaders graph graph-update graph-status hooks

help: ## this help
	@awk 'BEGIN{FS=":.*## "} /^[a-z-]+:.*## /{printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)
	@echo "  Variables: C=<component>  ID=<backup id|last>  Q=<QML name>  APPLY=1"

status: ## git status + deployment drift summary (read-only)
	@git status --short --branch | head -20
	@./deploy.sh --dry-run $(COMP) | tail -n 3

doctor: ## health check of the installed desktop and dev tools (read-only)
	@./doctor.sh

validate: ## all static checks: syntax, qmllint, shaders, Hyprland verify, privacy
	@scripts/validate.sh

validate-fast: ## quick static checks (no qmllint/shaders/Hyprland)
	@scripts/validate.sh --fast

test: ## deploy/sync/rollback/installer tests in a throw-away HOME
	@tests/run.sh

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

hooks: ## install the local post-commit hook (QML index + Graphify AST refresh, no LLM)
	@install -m 755 scripts/dev/git-hooks/post-commit .git/hooks/post-commit && echo "installed .git/hooks/post-commit"
