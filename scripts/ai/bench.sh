#!/usr/bin/env bash
# Agent-efficiency benchmark. Default: deterministic, local, no model calls (bytes; o200k tokens if
# `uv` can provide tiktoken). --live: adds headless Claude runs of T1/T2 (Sonnet, read-only, costs a
# few cents) and appends them to local/ai-bench/results.tsv. Bytes are never presented as tokens.
set -euo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$REPO"
M=config/quickshell/birthday
# T1 and T2 are questions about the QML shell, which D58 replaced: this runs on a checkout before it.
[[ -x scripts/dev/qmlmap.py ]] || { echo "needs a checkout from before D58; results: docs/ai/BENCHMARK.md" >&2; exit 2; }
QTLINT=${XDG_DATA_HOME:-$HOME/.local/share}/agent-tools/src/agent-skills/skills/qt-qml-review/references/lint-scripts/qt_qml_lint.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
LIVE=0; [[ "${1:-}" == --live ]] && LIVE=1

# Token counts: o200k_base via tiktoken (exact for GPT-4o-family models, an estimate for Claude).
TOK=0
if command -v uv > /dev/null && uv run -q --no-project --with tiktoken python -c 'import tiktoken; tiktoken.get_encoding("o200k_base")' > /dev/null 2>&1; then TOK=1; fi
count() {  # file -> "bytes[/tokens]"
  local b; b=$(wc -c < "$1")
  if ((TOK)); then
    printf '%s B / %s tok' "$b" "$(uv run -q --no-project --with tiktoken python -c 'import sys,tiktoken; print(len(tiktoken.get_encoding("o200k_base").encode(open(sys.argv[1],errors="replace").read(), disallowed_special=())))' "$1")"
  else printf '%s B' "$b"; fi
}
row() { printf '  %-44s %s\n' "$1" "$(count "$2")"; }
ms() { local s; s=$(date +%s%N); "$@" > /dev/null 2>&1 || true; echo $((($(date +%s%N) - s) / 1000000)); }

echo "T1 locate a QML component and its API (TrayMenu)"
scripts/dev/qmlmap.py show TrayMenu > "$T/t1.qmlmap" 2>&1
rg -n 'TrayMenu' config > "$T/t1.rg" || true
cat "$M/components/ui/TrayMenu.qml" > "$T/t1.read"
row "qmlmap show (API + edges)" "$T/t1.qmlmap"
row "rg -n TrayMenu (text hits)" "$T/t1.rg"
row "read the whole file" "$T/t1.read"

echo "T2 who uses a singleton (JsonStore), and which members"
scripts/dev/qmlmap.py usedby JsonStore -d 1 > "$T/t2.qmlmap" 2>&1
rg -n '\bJsonStore\.' "$M" -g '*.qml' > "$T/t2.rg" || true
row "qmlmap usedby -d 1" "$T/t2.qmlmap"
row "rg -n 'JsonStore\\.'" "$T/t2.rg"
truth=$(rg -l '\bJsonStore\.[A-Za-z_]' "$M" -g '*.qml' | grep -v '/lib/JsonStore.qml' | sed "s|^$M/||" | sort)
got=$(grep -oE '[^ ]+\.qml' "$T/t2.qmlmap" | sort -u)
printf '  %-44s %s/%s files\n' "qmlmap recall vs rg ground truth" "$(comm -12 <(echo "$truth") <(echo "$got") | grep -c . || true)" "$(echo "$truth" | grep -c .)"

echo "T4 large outputs (raw vs condensed)"
if [[ -f "$QTLINT" ]]; then
  mapfile -t F < <(git ls-files -- "$M/*.qml")
  python3 -I "$QTLINT" "${F[@]}" > "$T/lint.raw" 2>&1 || true
  python3 -I "$QTLINT" --summary "${F[@]}" > "$T/lint.sum" 2>&1 || true
  rtk log "$T/lint.raw" > "$T/lint.rtk" 2>&1 || true
  row "QML lint, raw" "$T/lint.raw"
  row "QML lint, linter --summary (lossless groups)" "$T/lint.sum"
  row "QML lint, rtk log (lossy: misreads lint)" "$T/lint.rtk"
else echo "  (Qt lint skill not installed: make ai-skills-install)"; fi
if command -v journalctl > /dev/null; then
  journalctl --user -b --no-pager -n 4000 > "$T/j.raw" 2>/dev/null || true
  rtk log "$T/j.raw" > "$T/j.rtk" 2>&1 || true
  row "user journal 4000 lines, raw" "$T/j.raw"
  row "user journal, rtk log (dedup + counts)" "$T/j.rtk"
fi

echo "T5 recover a past decision (D6)"
graphify section "D6 — Local AST graph only; QML via a side index (2026-12-09)" > "$T/t5.sec" 2>&1 || true
row "graphify section D6" "$T/t5.sec"
row "read docs/DECISIONS.md whole" docs/DECISIONS.md

echo "T6 validate an isolated change"
printf '  %-44s %s ms\n' "make validate-fast" "$(ms make -s validate-fast)"

((LIVE)) || exit 0
echo "live: headless Claude (sonnet, read-only)"
out=local/ai-bench; mkdir -p "$out"
tools='Read,Grep,Glob,Bash(scripts/dev/qmlmap.py:*),Bash(rtk scripts/dev/qmlmap.py:*),Bash(graphify query:*),Bash(graphify def:*),Bash(graphify section:*)'
declare -A P=(
  [T1]='Where is the Birthday tray context-menu component (TrayMenu) defined, and what public API does it expose (properties, signals, functions)? Read-only task. Answer: first line the relative path, then three lines "properties: ...", "signals: ...", "functions: ...".'
  [T2]='Which QML files use the JsonStore singleton, and which of its members does each use? Read-only task. Answer: one line per file, "relative/path.qml: member,member". No other text.'
)
for t in T1 T2; do
  claude -p "${P[$t]}" --model sonnet --output-format json --max-turns 25 --no-session-persistence \
    --permission-mode dontAsk --allowedTools "$tools" --disallowedTools 'Bash(*--output*),Bash(*--pre*),Bash(*rtk run*),Bash(*rtk bypass*)' \
    --settings '{"enabledPlugins":{"codex@openai-codex":false}}' > "$T/$t.json" 2>/dev/null || true
  line=$(jq -r --arg t "$t" --arg d "$(date -Is)" --arg c "$(git rev-parse --short HEAD)" \
    '[$d, $c, $t, .num_turns, (.usage | .input_tokens + .cache_creation_input_tokens + .cache_read_input_tokens), .usage.output_tokens, (.total_cost_usd*10000|round/10000), (.duration_ms/1000)] | @tsv' "$T/$t.json")
  [[ -f "$out/results.tsv" ]] || printf 'date\tcommit\ttask\tturns\tprompt_tok\tout_tok\tcost_usd\tsecs\n' > "$out/results.tsv"
  echo "$line" >> "$out/results.tsv"
  echo "  $line"
  if [[ $t == T2 ]]; then
    hit=$(jq -r .result "$T/$t.json" | grep -oE '[A-Za-z/_.-]+\.qml' | sed "s|^.*birthday/||" | sort -u | comm -12 - <(echo "$truth") | grep -c . || true)
    echo "  T2 correctness: $hit/$(echo "$truth" | grep -c .) files"
  fi
done
