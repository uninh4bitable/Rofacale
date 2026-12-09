#!/usr/bin/env bash
# Delegate one bounded task to Claude Code (headless) — the Codex-coordinated direction.
# Claude-coordinated work goes the other way through the official codex plugin (/codex:rescue, /codex:review).
#
#   scripts/ai/ask-claude.sh [--write] [--model sonnet|opus] [--max-turns N] [--persist|--resume SESSION] TASK_FILE
#
# TASK_FILE follows .agents/skills/agent-handoff/references/task.md (ID and Objective lines required).
# Read-only by default. --write is allowed only inside a linked git worktree, never the main checkout.
# A delegate never delegates again (AI_DELEGATE_DEPTH). Result JSON: local/agent-runs/<ID>.json
# Sessions are not saved by default (inside the Codex sandbox ~/.claude is read-only); --persist keeps one.
set -euo pipefail
REPO=$(git rev-parse --show-toplevel)
WRITE=0 MODEL=sonnet TURNS=40 RESUME=() PERSIST=(--no-session-persistence)
while (($#)); do
  case $1 in
    --write) WRITE=1 ;;
    --model) MODEL=$2; shift ;;
    --max-turns) TURNS=$2; shift ;;
    --resume) RESUME=(--resume "$2"); PERSIST=(); shift ;;
    --persist) PERSIST=() ;;
    -h|--help) sed -n '2,11p' "$0"; exit 0 ;;
    *) break ;;
  esac
  shift
done
TASK=${1:?task file required}
[[ -f "$TASK" ]] || { echo "no such task file: $TASK" >&2; exit 2; }

if (( ${AI_DELEGATE_DEPTH:-0} >= 1 )); then
  echo "refused: already running as a delegate (AI_DELEGATE_DEPTH=$AI_DELEGATE_DEPTH); report back instead" >&2
  exit 3
fi
id=$(sed -nE 's/^[-* ]*ID:[[:space:]]*([A-Za-z0-9._-]+).*/\1/p' "$TASK" | head -1)
grep -qE '^[-* ]*Objective:' "$TASK" || { echo "task file lacks an Objective: line" >&2; exit 2; }
[[ -n "$id" ]] || { echo "task file lacks an ID: line" >&2; exit 2; }

# Exact read-only forms (also as rewritten by the RTK hook). No generic runners: rtk run/bypass,
# graphify install/extract, rg --pre and sed -i are not reachable; search uses Grep/Glob.
# make only in exact forms: Make variables and extra targets would reach a shell or a deploy.
ro_cmds=("git diff" "git status" "git log" "git show" "scripts/dev/qmlmap.py"
  "graphify query" "graphify def" "graphify callers" "graphify callees" "graphify outline" "graphify section" "graphify explain" "graphify path")
read_tools='Read,Grep,Glob,Bash(make validate-fast),Bash(make -s validate-fast),Bash(rtk make -s validate-fast)'
for c in "${ro_cmds[@]}"; do read_tools+=",Bash($c:*),Bash(rtk $c:*)"; done
# Escape hatches inside otherwise allowed commands.
deny_tools='Bash(*--output*),Bash(*--pre*),Bash(*--no-verify*),Bash(*rtk run*),Bash(*rtk bypass*),Bash(*claude *),Bash(*codex *),Bash(*AI_DELEGATE_DEPTH*)'
tools=$read_tools
if ((WRITE)); then
  # Linked worktrees have a git dir different from the common dir (absolute: works from subdirs).
  if [[ "$(git rev-parse --path-format=absolute --git-dir)" == "$(git rev-parse --path-format=absolute --git-common-dir)" ]]; then
    echo "refused: --write needs a dedicated worktree (git worktree add ../dotfiles-wt/$id -b ai/$id)" >&2
    exit 3
  fi
  # No git add/commit: the coordinator reviews and commits (pre-commit gate, no --no-verify/-n).
  tools="$tools,Edit,Write,Bash(make validate),Bash(make -s validate),Bash(make shaders),Bash(make qml-index)"
fi

out="$REPO/local/agent-runs"; mkdir -p "$out"
prompt="You are a delegate working for another coding agent (the coordinator). Follow AGENTS.md.
Do only this task; do not delegate to any other agent; do not push, deploy or touch installed files.
$( ((WRITE)) && echo "You may edit only the files listed under 'Writable'. Leave changes uncommitted; the coordinator commits." || echo "Read-only: do not modify any file.")
Finish with the delivery format the task asks for, then a line 'STATUS: done|blocked: <reason>'.

$(cat "$TASK")"

AI_DELEGATE_DEPTH=1 claude -p "$prompt" "${RESUME[@]}" "${PERSIST[@]}" --model "$MODEL" --output-format json \
  --max-turns "$TURNS" --permission-mode dontAsk --allowedTools "$tools" --disallowedTools "$deny_tools" \
  --settings '{"enabledPlugins":{"codex@openai-codex":false}}' > "$out/$id.json"
jq -r '.result' "$out/$id.json"
jq -r '"---\nsession=\(.session_id) turns=\(.num_turns) cost_usd=\(.total_cost_usd) secs=\(.duration_ms/1000)"' "$out/$id.json" >&2
