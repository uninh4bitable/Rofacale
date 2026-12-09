#!/usr/bin/env bash
# Agent tooling maintenance (Claude Code + Codex). Read-only unless the subcommand says otherwise.
#   status          versions, plugins, review gate, graph, skills, worktrees
#   doctor          integration checks (hooks, imports, skills, stray processes/dirs)
#   tools           inventory (packages/ai-tools.tsv) vs installed versions
#   context [--live]  start-of-session instruction size; --live measures exact tokens (4 tiny model calls)
#   bench [--live]  deterministic navigation/output benchmarks; --live adds headless Claude tasks (costs)
#   skills-install | skills-remove   pinned external skills (Qt) -> ~/.agents/skills + ~/.claude/skills (writes)
#   observe         start Claude with the opt-in task-observer plugin for this repo
set -euo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$REPO"
DATA=${XDG_DATA_HOME:-$HOME/.local/share}/agent-tools
STATE=${XDG_STATE_HOME:-$HOME/.local/state}/agent-observations/dotfiles
INV=packages/ai-tools.tsv
CODEX_PLUGIN_GLOB="$HOME/.claude/plugins/cache/openai-codex/codex"
# Headless Claude runs must not trigger the Codex stop-review gate or open sessions in history.
NOGATE='{"enabledPlugins":{"codex@openai-codex":false}}'

ok() { printf '  \033[32mok\033[0m   %s\n' "$*"; }
warn() { printf '  \033[33mwarn\033[0m %s\n' "$*"; WARN=$((WARN + 1)); }
info() { printf '  %s\n' "$*"; }
WARN=0

ver() { command -v "$1" > /dev/null && { "$@" 2>/dev/null | head -1; } || echo "missing"; }
companion() { local d; d=$(find "$CODEX_PLUGIN_GLOB" -maxdepth 1 -mindepth 1 -type d 2>/dev/null | sort -V | tail -1); [[ -n "$d" ]] && echo "$d/scripts/codex-companion.mjs"; }

skill_dirs() {  # agent-visible skill roots
  printf '%s\n' "$REPO/.agents/skills" "$REPO/.claude/skills" "$HOME/.agents/skills" "$HOME/.claude/skills"
}

cmd_status() {
  echo "versions"
  info "claude   $(ver claude --version)"
  info "codex    $(ver codex --version)"
  info "graphify $(ver graphify --version)"
  info "rtk      $(ver rtk --version)"
  echo "claude plugins"
  jq -r '.plugins | keys[]' "$HOME/.claude/plugins/installed_plugins.json" 2>/dev/null | sed 's/^/  /' || info "(none)"
  local c; c=$(companion || true)
  if [[ -n "$c" ]]; then
    node "$c" setup --json 2>/dev/null | jq -r '"  codex ready=\(.ready) auth=\(.auth.loggedIn) review_gate=\(.reviewGateEnabled)"' || true
  fi
  echo "graph"; make -s graph-status | sed 's/^/  /'
  echo "skills (agent-visible)"
  local d
  while IFS= read -r d; do
    [[ -d "$d" ]] || continue
    info "$(printf '%-28s' "${d/#$HOME/\~}") $(find -L "$d" -mindepth 2 -maxdepth 2 -name SKILL.md -printf '%h\n' 2>/dev/null | xargs -r -n1 basename | sort | tr '\n' ' ')"
  done < <(skill_dirs)
  echo "worktrees"; git worktree list | sed 's/^/  /'
}

cmd_doctor() {
  echo "hooks"
  local cs="$HOME/.claude/settings.json" ch="$HOME/.codex/hooks.json"
  jq -e '[.hooks.PreToolUse[]?.hooks[]?.command] | any(test("rtk hook claude"))' "$cs" > /dev/null 2>&1 && ok "claude: rtk rewrite hook" || warn "claude: rtk hook missing"
  jq -e '[.hooks.PreToolUse[]?.hooks[]?.command] | any(test("graphify hook-guard"))' "$cs" > /dev/null 2>&1 && ok "claude: graphify guard hook" || warn "claude: graphify hook missing"
  jq -e '[.hooks.PreToolUse[]?.hooks[]?.command] | any(test("rtk hook codex"))' "$ch" > /dev/null 2>&1 && ok "codex: rtk rewrite hook" || warn "codex: rtk hook missing"
  local n; n=$(jq '[.hooks.PreToolUse[]?.hooks[]?.command | select(test("rtk hook"))] | length' "$cs" 2>/dev/null || echo 0)
  ((n <= 1)) && ok "claude: no duplicate rtk rewriters" || warn "claude: $n rtk rewriters (double rewrite)"
  echo "instructions"
  if grep -qE '^@' "$HOME/.codex/AGENTS.md" 2>/dev/null; then
    warn "\$HOME/.codex/AGENTS.md uses @imports; Codex reads them as literal text (RTK note covered by repo AGENTS.md)"
  else ok "\$HOME/.codex/AGENTS.md has no @imports"; fi
  grep -q '^@AGENTS.md' CLAUDE.md && ok "CLAUDE.md imports AGENTS.md" || warn "CLAUDE.md does not import AGENTS.md"
  echo "skills"
  local l t
  while IFS= read -r -d '' l; do
    t=$(readlink "$l")
    l=${l#"$REPO"/}
    [[ -e "$l" || -e "$REPO/$l" ]] && ok "${l/#$HOME/\~} -> ${t/#$HOME/\~}" || warn "broken link ${l/#$HOME/\~} -> $t"
  done < <(find "$REPO/.claude/skills" "$HOME/.claude/skills" "$HOME/.agents/skills" -maxdepth 1 -type l -print0 2>/dev/null)
  echo "residue"
  local p
  for p in serena headroom claude-mem context-mode; do
    pgrep -f "$p" > /dev/null && warn "process running: $p" || true
  done
  for p in .serena .headroom .claude-mem .context-mode; do [[ -e "$p" ]] && warn "tool data inside repo: $p" || true; done
  ((WARN == 0)) && ok "no stray tool processes or repo data"
  local c; c=$(companion || true)
  if [[ -n "$c" ]] && node "$c" setup --json 2>/dev/null | jq -e '.reviewGateEnabled' > /dev/null; then
    warn "codex stop-review gate is ON: every Claude turn end runs a Codex review (policy: per risky session only)"
  fi
  echo; if ((WARN == 0)); then echo "doctor: clean"; else echo "doctor: $WARN warning(s)"; return 1; fi
}

cmd_tools() {
  printf '%-22s %-9s %-24s %s\n' NAME STATUS PINNED INSTALLED
  local name pin status check _
  while IFS=$'\t' read -r name _ _ _ pin status check _; do
    [[ -z "$name" || "$name" == \#* ]] && continue
    local cur="-"
    [[ -n "$check" && "$check" != "-" ]] && cur=$(bash -c "$check" 2>/dev/null | head -1 || true)
    printf '%-22s %-9s %-24s %s\n' "$name" "$status" "$pin" "${cur:-missing}"
  done < "$INV"
}

bytes() { [[ -f "$1" ]] && wc -c < "$1" || echo 0; }
cmd_context() {
  echo "start-of-session instruction files (bytes; tokens need --live)"
  local f
  for f in AGENTS.md CLAUDE.md "$HOME/CLAUDE.md" "$HOME/.claude/CLAUDE.md" "$HOME/.claude/RTK.md" "$HOME/.codex/AGENTS.md"; do
    info "$(printf '%7s  %s' "$(bytes "$f")" "${f/#$HOME/\~}")"
  done
  echo "skill descriptions loaded at start (bytes of description field)"
  local s d
  while IFS= read -r d; do
    [[ -d "$d" ]] || continue
    for s in "$d"/*/SKILL.md; do
      [[ -f "$s" ]] || continue
      info "$(printf '%7s  %s' "$(awk '/^---$/{n++; next} n==1' "$s" | wc -c)" "${s/#$HOME/\~}")"
    done
  done < <(skill_dirs)
  [[ "${1:-}" == --live ]] || return 0
  echo "exact prompt tokens at session start (Claude: haiku; Codex: default model, low effort)"
  # Empty dir under $HOME so home-level files (~/CLAUDE.md) cancel out, as in the recorded baseline.
  local tmp; tmp=$(mktemp -d "$HOME/.cache/ai-l0.XXXXXX"); trap 'rm -rf "$tmp"' RETURN
  _claude_tokens() { (cd "$1" && timeout 120 claude -p "Reply with exactly: OK" --model haiku --output-format json --max-turns 1 \
      --no-session-persistence --settings "$NOGATE" 2>/dev/null) |
      jq -r '.usage | (.input_tokens + .cache_creation_input_tokens + .cache_read_input_tokens)'; }
  # Codex retries instead of failing when the quota is exhausted: bound it.
  _codex_tokens() { (cd "$1" && timeout 120 codex exec --json --ephemeral --skip-git-repo-check -s read-only \
      -c model_reasoning_effort=low "Reply with exactly: OK" 2>/dev/null) |
      jq -r 'select(.type=="turn.completed") | .usage.input_tokens'; }
  local a b
  _diff() {  # label repo empty
    if [[ "$2" =~ ^[0-9]+$ && "$3" =~ ^[0-9]+$ ]]; then info "$1: repo $2, empty dir $3 -> repo-specific $(($2 - $3)) tokens"
    else warn "$1: no usage returned (not logged in, offline or out of quota)"; fi
  }
  a=$(_claude_tokens "$REPO" || true); b=$(_claude_tokens "$tmp" || true); _diff claude "$a" "$b"
  a=$(_codex_tokens "$REPO" || true); b=$(_codex_tokens "$tmp" || true); _diff codex "$a" "$b"
}

cmd_bench() { exec "$REPO/scripts/ai/bench.sh" "$@"; }

# External skills: name, repo, commit, path inside repo. Codex reads ~/.agents/skills, Claude ~/.claude/skills.
EXT_SKILLS=(
  "qt-qml|https://github.com/TheQtCompanyRnD/agent-skills.git|6b14b70|skills/qt-qml"
  "qt-qml-review|https://github.com/TheQtCompanyRnD/agent-skills.git|6b14b70|skills/qt-qml-review"
)
fetch_pinned() {  # url commit -> prints checkout dir
  local url=$1 commit=$2 dir; dir="$DATA/src/$(basename "$url" .git)"
  # Runs inside $(...), where set -e is off: every step checks its own status.
  if [[ ! -d "$dir/.git" ]]; then git clone -q "$url" "$dir" || return 1; fi
  if ! git -C "$dir" cat-file -e "$commit^{commit}" 2>/dev/null; then
    git -C "$dir" fetch -q --unshallow 2>/dev/null || git -C "$dir" fetch -q || return 1
  fi
  git -C "$dir" -c advice.detachedHead=false checkout -q "$commit" || return 1
  [[ "$(git -C "$dir" rev-parse --short=7 HEAD)" == "${commit:0:7}" ]] || { echo "pin mismatch in $dir" >&2; return 1; }
  echo "$dir"
}
link_skill() {  # target linkpath
  local target=$1 link=$2
  if [[ -L "$link" ]]; then ln -sfn "$target" "$link"
  elif [[ -e "$link" ]]; then warn "exists and is not a link, left alone: ${link/#$HOME/\~}"; return 0
  else ln -s "$target" "$link"; fi
  ok "${link/#$HOME/\~} -> ${target/#$HOME/\~}"
}
cmd_skills_install() {
  mkdir -p "$DATA/src" "$HOME/.agents/skills" "$HOME/.claude/skills"
  local e name url commit sub dir
  for e in "${EXT_SKILLS[@]}"; do
    IFS='|' read -r name url commit sub <<< "$e"
    dir=$(fetch_pinned "$url" "$commit") || { echo "cannot check out pinned commit" >&2; exit 1; }
    link_skill "$dir/$sub" "$HOME/.agents/skills/$name"
    link_skill "$HOME/.agents/skills/$name" "$HOME/.claude/skills/$name"
  done
}
cmd_skills_remove() {
  local e name l
  for e in "${EXT_SKILLS[@]}"; do
    name=${e%%|*}
    for l in "$HOME/.claude/skills/$name" "$HOME/.agents/skills/$name"; do
      [[ -L "$l" ]] && rm -- "$l" && ok "removed ${l/#$HOME/\~}"
    done
  done
  info "checkouts kept in ${DATA/#$HOME/\~}/src (delete by hand if unused)"
}

# task-observer is opt-in: its description self-activates in every session and its core is ~40 KB,
# so it is loaded only for sessions started here. Claude is the single writer of its log.
TO_URL=https://github.com/rebelytics/one-skill-to-rule-them-all.git
TO_COMMIT=407f624
cmd_observe() {
  local dir env block
  dir=$(fetch_pinned "$TO_URL" "$TO_COMMIT") || { echo "cannot check out pinned commit" >&2; exit 1; }
  env="$dir/skills/task-observer/references/environments.md"
  mkdir -p "$STATE"
  # The official activation block, verbatim, with the workspace pin filled in.
  block=$(awk '/^### The activation block/{f=1} f&&/^```text/{c=1; next} c&&/^```/{exit} c' "$env" | sed "s|\[ABSOLUTE PATH\]|$STATE|")
  [[ -n "$block" ]] || { echo "activation block not found in $env" >&2; exit 1; }
  exec claude --plugin-dir "$dir" --append-system-prompt "$block" "$@"
}

case "${1:-status}" in
  status) cmd_status ;;
  doctor) cmd_doctor ;;
  tools) cmd_tools ;;
  context) shift; cmd_context "$@" ;;
  bench) shift; cmd_bench "$@" ;;
  skills-install) cmd_skills_install ;;
  skills-remove) cmd_skills_remove ;;
  observe) shift; cmd_observe "$@" ;;
  *) sed -n '2,10p' "$0"; exit 2 ;;
esac
