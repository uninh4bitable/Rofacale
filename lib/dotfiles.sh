#!/usr/bin/env bash
# Shared library for deploy.sh, sync.sh, rollback.sh, doctor.sh and install.sh.
# Sourced, never executed. Requires bash >= 5, coreutils, findutils.
#
# Model: every managed file has three versions —
#   R  the file in this repo        L  the installed (live) file
#   B  the hash recorded at the last deploy/sync (state.tsv)
# and is classified from those three hashes (see df_classify).

# ---------------------------------------------------------------- setup
DF_REPO=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
DF_MANIFEST="${DF_MANIFEST:-$DF_REPO/manifest.tsv}"
DF_LOCAL="$DF_REPO/local"

: "${HOME:?HOME must be set}"
[[ "$HOME" == /* && "$HOME" != / ]] || { echo "dotfiles: HOME must be an absolute path other than /" >&2; exit 1; }

# XDG roots: honoured only when absolute, otherwise the spec says to ignore them.
df_xdg() { local v=$1 def=$2; if [[ "$v" == /* ]]; then printf '%s' "$v"; else printf '%s' "$def"; fi; }
DF_CONFIG=$(df_xdg "${XDG_CONFIG_HOME:-}" "$HOME/.config")
DF_DATA=$(df_xdg "${XDG_DATA_HOME:-}" "$HOME/.local/share")
DF_STATE_ROOT=$(df_xdg "${XDG_STATE_HOME:-}" "$HOME/.local/state")
DF_CACHE=$(df_xdg "${XDG_CACHE_HOME:-}" "$HOME/.cache")
DF_STATE="$DF_STATE_ROOT/dotfiles"
DF_STATE_FILE="$DF_STATE/state.tsv"
DF_BACKUPS="$DF_STATE/backups"
DF_HOME_REAL=$(realpath -m -- "$HOME")

# Names never deployed nor imported, whatever the manifest says.
DF_GLOBAL_EXCLUDES=('__pycache__' '*.pyc' '*.pyo' '*.qmlc' '*.jsc' '.qmlls.ini' '*~' '*.swp' '*.bak' '*.orig' '*.rej' '.dotfiles-tmp.*')

# ---------------------------------------------------------------- output
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  DF_C_R=$'\e[31m' DF_C_G=$'\e[32m' DF_C_Y=$'\e[33m' DF_C_B=$'\e[34m' DF_C_D=$'\e[2m' DF_C_0=$'\e[0m'
else
  DF_C_R='' DF_C_G='' DF_C_Y='' DF_C_B='' DF_C_D='' DF_C_0=''
fi
df_say()  { printf '%s\n' "$*"; }
df_info() { printf '%s==>%s %s\n' "$DF_C_B" "$DF_C_0" "$*"; }
df_warn() { printf '%swarn:%s %s\n' "$DF_C_Y" "$DF_C_0" "$*" >&2; }
df_err()  { printf '%serror:%s %s\n' "$DF_C_R" "$DF_C_0" "$*" >&2; }
df_die()  { df_err "$*"; exit 1; }
# Paths shown to humans: $HOME abbreviated, so logs never carry the user name.
df_pretty() { local p=$1; [[ "$p" == "$HOME"/* ]] && p="~/${p#"$HOME"/}"; printf '%s' "$p"; }

# ---------------------------------------------------------------- paths
# Reject anything that could escape: "..", empty segments, control chars, tabs.
df_check_rel() {
  local p=$1
  [[ -n "$p" && "$p" != /* ]] || return 1
  [[ "$p" != *$'\t'* && "$p" != *$'\n'* && "$p" != *$'\r'* ]] || return 1
  case "/$p/" in */../*|*/./*|*//*) return 1 ;; esac
  return 0
}

# "@CONFIG/kitty/kitty.conf" -> absolute path. Fails on unknown roots or unsafe tails.
df_expand_target() {
  local t=$1 root tail
  case "$t" in
    @CONFIG/*) root=$DF_CONFIG ;;
    @DATA/*)   root=$DF_DATA ;;
    @STATE/*)  root=$DF_STATE_ROOT ;;
    @CACHE/*)  root=$DF_CACHE ;;
    @HOME/*)   root=$HOME ;;
    *) return 1 ;;
  esac
  tail=${t#@*/}
  df_check_rel "$tail" || return 1
  printf '%s/%s' "$root" "$tail"
}

# True when $1 (absolute) is inside $HOME once symlinks are resolved.
df_under_home() {
  local real
  real=$(realpath -m -- "$1") || return 1
  [[ "$real" == "$DF_HOME_REAL"/* ]]
}

# Validate a target before writing. $1 target, $2 entry root (target of the
# manifest line), $3 "1" when the entry root itself may be a symlink.
# Prints the reason and returns 1 when unsafe.
df_safe_target() {
  local target=$1 root=$2 rootlink=${3:-0} rootreal p
  df_under_home "$target" || { echo "resolves outside \$HOME"; return 1; }
  if [[ -L "$root" ]]; then
    [[ "$rootlink" == 1 ]] || { echo "entry root is an unexpected symlink"; return 1; }
    [[ -d "$root" ]] || { echo "entry root is a dangling symlink"; return 1; }
  fi
  rootreal=$(realpath -m -- "$root")
  df_under_home "$rootreal" || { echo "entry root resolves outside \$HOME"; return 1; }
  if [[ "$target" != "$root" ]]; then
    # Every component between root and target must be a real directory, not a link.
    p=$target
    while :; do
      p=$(dirname -- "$p")
      [[ "$p" == "$root" || "$p" == / ]] && break
      [[ -L "$p" ]] && { echo "path component is a symlink: $(df_pretty "$p")"; return 1; }
    done
    [[ "$(realpath -m -- "$target")" == "$rootreal"/* ]] || { echo "escapes its entry root"; return 1; }
  else
    # Parent directories of a single-file entry must not be links either (up to HOME).
    p=$target
    while :; do
      p=$(dirname -- "$p")
      [[ "$p" == "$HOME" || "$p" == / ]] && break
      [[ -L "$p" ]] && { echo "path component is a symlink: $(df_pretty "$p")"; return 1; }
    done
  fi
  if [[ -L "$target" ]]; then echo "target is a symlink"; return 1; fi
  if [[ -e "$target" && ! -f "$target" ]]; then echo "target exists and is not a regular file"; return 1; fi
  return 0
}

# ---------------------------------------------------------------- hashing
# "<sha256>:<x|->" — the exec bit is part of the identity; "absent" for no file.
df_hash() {
  local f=$1 h x=-
  [[ -f "$f" && ! -L "$f" ]] || { printf 'absent'; return 0; }
  h=$(sha256sum -- "$f") || return 1
  [[ -x "$f" ]] && x=x
  printf '%s:%s' "${h%% *}" "$x"
}

# ---------------------------------------------------------------- state
declare -gA DF_BASE=()
df_state_load() {
  DF_BASE=()
  [[ -f "$DF_STATE_FILE" ]] || return 0
  local h t
  while IFS=$'\t' read -r h t; do
    [[ -n "$h" && -n "$t" ]] && DF_BASE["$t"]=$h
  done < "$DF_STATE_FILE"
}
# Atomic rewrite of the whole state file from DF_BASE.
df_state_save() {
  mkdir -p -- "$DF_STATE"
  local tmp t
  tmp=$(mktemp "$DF_STATE/.state.XXXXXX")
  for t in "${!DF_BASE[@]}"; do printf '%s\t%s\n' "${DF_BASE[$t]}" "$t"; done | sort -k2 > "$tmp"
  mv -f -- "$tmp" "$DF_STATE_FILE"
}
df_state_set() { if [[ "$2" == absent ]]; then unset 'DF_BASE[$1]'; else DF_BASE["$1"]=$2; fi; }

# ---------------------------------------------------------------- manifest
# Fills DF_ROWS with "component\tsource\ttarget\tpolicy\toptions" lines, validated.
# Optional args: component names to keep.
declare -ga DF_ROWS=()
df_manifest_load() {
  DF_ROWS=()
  local -A want=() seen=()
  local c n=0 line comp src tgt pol opt extra abs
  for c in "$@"; do want["$c"]=1; done
  [[ -f "$DF_MANIFEST" ]] || df_die "manifest not found: $DF_MANIFEST"
  while IFS= read -r line || [[ -n "$line" ]]; do
    n=$((n + 1))
    [[ -z "${line//[[:space:]]/}" || "$line" == \#* ]] && continue
    IFS=$'\t' read -r comp src tgt pol opt extra <<< "$line"
    [[ -z "${extra:-}" ]] || df_die "manifest:$n: too many columns"
    [[ -n "$comp" && -n "$src" && -n "$tgt" && -n "$pol" && -n "$opt" ]] || df_die "manifest:$n: expected 5 TAB-separated columns"
    [[ "$comp" =~ ^[a-z0-9][a-z0-9-]*$ ]] || df_die "manifest:$n: bad component name '$comp'"
    df_check_rel "$src" || df_die "manifest:$n: unsafe source '$src'"
    abs=$(df_expand_target "$tgt") || df_die "manifest:$n: unsafe or unknown target '$tgt'"
    # Lexical check here (XDG_* may point anywhere); symlinks are resolved per file by df_safe_target.
    [[ "$abs" == "$HOME"/* ]] || df_die "manifest:$n: target is outside \$HOME (check XDG_* variables)"
    case "$pol" in managed|seed|generated) ;; *) df_die "manifest:$n: unknown policy '$pol'" ;; esac
    if [[ "$pol" != generated && ! -e "$DF_REPO/$src" ]]; then df_die "manifest:$n: source missing: $src"; fi
    seen["$comp"]=1
    if (( ${#want[@]} == 0 )) || [[ -n "${want[$comp]:-}" ]]; then
      DF_ROWS+=("$comp"$'\t'"$src"$'\t'"$abs"$'\t'"$pol"$'\t'"$opt")
    fi
  done < "$DF_MANIFEST"
  for c in "$@"; do [[ -n "${seen[$c]:-}" ]] || df_die "unknown component '$c' (see: make components)"; done
  return 0
}
df_components() { awk -F'\t' '!/^#/ && NF>=5 {print $1}' "$DF_MANIFEST" | awk '!s[$0]++'; }

# Read one option value: df_opt "<options>" key -> value ("1" for bare flags).
df_opt() {
  local o IFS=,
  for o in $1; do
    [[ "$o" == "$2" ]] && { printf 1; return 0; }
    [[ "$o" == "$2="* ]] && { printf '%s' "${o#*=}"; return 0; }
  done
  return 1
}

df_excluded() {
  local name=$1 extra=$2 g
  for g in "${DF_GLOBAL_EXCLUDES[@]}"; do [[ "$name" == $g ]] && return 0; done
  if [[ -n "$extra" ]]; then
    local IFS=';'
    for g in $extra; do [[ "$name" == $g ]] && return 0; done
  fi
  return 1
}

# Lists relative file paths (NUL-separated) under directory $1, honouring excludes in $2.
# qmldir files come first: a running Quickshell hot-reloads on .qml writes but does not watch
# qmldir, so a new singleton has to be registered before the files that trigger the reload land.
df_list_dir() {
  local dir=$1 extra=$2 f rel skip seg
  [[ -d "$dir" ]] || return 0
  while IFS= read -r -d '' f; do
    rel=${f#"$dir"/}
    skip=0
    local IFS=/
    for seg in $rel; do df_excluded "$seg" "$extra" && { skip=1; break; }; done
    unset IFS
    (( skip )) || printf '%s\0' "$rel"
  done < <(
    find "$dir" -mindepth 1 \( -type f -o -type l \) -name qmldir -print0 | sort -z
    find "$dir" -mindepth 1 \( -type f -o -type l \) ! -name qmldir -print0 | sort -z
  )
}

# ---------------------------------------------------------------- classification
# df_classify R L B -> status
#   IN_SYNC        L == R
#   CREATE         L absent, never deployed
#   UPDATE         repo changed, live untouched since last sync (L == B)
#   LIVE_CHANGED   live changed, repo untouched (R == B)          -> sync.sh imports it
#   LIVE_DELETED   live removed after a deploy, repo unchanged
#   CONFLICT       both changed, or no common base and they differ
df_classify() {
  local r=$1 l=$2 b=${3:-}
  if [[ "$l" == "$r" ]]; then echo IN_SYNC; return; fi
  if [[ "$l" == absent ]]; then
    if [[ -z "$b" ]]; then echo CREATE
    elif [[ "$r" == "$b" ]]; then echo LIVE_DELETED
    else echo CONFLICT; fi
    return
  fi
  if [[ -z "$b" ]]; then echo CONFLICT; return; fi
  if [[ "$l" == "$b" ]]; then echo UPDATE; return; fi
  if [[ "$r" == "$b" ]]; then echo LIVE_CHANGED; return; fi
  echo CONFLICT
}

# ---------------------------------------------------------------- writes
# Atomic copy of $1 to $2 with the source's exec bit. Test hook: DF_FAIL_AFTER=N
# makes the N+1-th write fail after its temp file exists, to prove nothing half-written lands.
DF_WRITES=0
df_atomic_copy() {
  local src=$1 dst=$2 dir tmp mode=644
  dir=$(dirname -- "$dst")
  mkdir -p -- "$dir"
  [[ -x "$src" ]] && mode=755
  tmp=$(mktemp "$dir/.dotfiles-tmp.XXXXXX") || return 1
  if ! cp -- "$src" "$tmp" || ! chmod "$mode" -- "$tmp"; then rm -f -- "$tmp"; return 1; fi
  if [[ -n "${DF_FAIL_AFTER:-}" ]] && (( DF_WRITES >= DF_FAIL_AFTER )); then
    rm -f -- "$tmp"; df_err "simulated failure (DF_FAIL_AFTER=$DF_FAIL_AFTER)"; return 1
  fi
  mv -f -- "$tmp" "$dst" || { rm -f -- "$tmp"; return 1; }
  DF_WRITES=$((DF_WRITES + 1))
}

# ---------------------------------------------------------------- backups
# One directory per operation: meta, index.tsv (n, before, after, target), files/<n>.
DF_BK=''
DF_BK_N=0
df_backup_begin() {
  local op=$1; shift
  mkdir -p -- "$DF_BACKUPS"
  chmod 700 -- "$DF_STATE" 2> /dev/null || true
  DF_BK="$DF_BACKUPS/$(date +%Y%m%dT%H%M%S)-$$-$op"
  mkdir -p -- "$DF_BK/files"
  {
    printf 'op=%s\n' "$op"
    printf 'date=%s\n' "$(date -Is)"
    printf 'repo_commit=%s\n' "$(git -C "$DF_REPO" rev-parse --short HEAD 2> /dev/null || echo none)"
    printf 'args=%s\n' "$*"
  } > "$DF_BK/meta"
  : > "$DF_BK/index.tsv"
  DF_BK_N=0
}
# Records the pre-image of $1 before it is written. Returns the entry number in DF_BK_LAST.
df_backup_add() {
  local target=$1 before
  before=$(df_hash "$target")
  DF_BK_N=$((DF_BK_N + 1))
  if [[ "$before" != absent ]]; then cp -p -- "$target" "$DF_BK/files/$DF_BK_N"; fi
  printf '%s\t%s\t%s\t%s\n' "$DF_BK_N" "$before" pending "$target" >> "$DF_BK/index.tsv"
  DF_BK_LAST=$DF_BK_N
}
# After the write: record the post-image hash so rollback can tell whether
# someone touched the file since.
df_backup_done() {
  local n=$1 after=$2 tmp
  tmp=$(mktemp "$DF_BK/.index.XXXXXX")
  awk -F'\t' -v OFS='\t' -v n="$n" -v a="$after" '$1==n {$3=a} {print}' "$DF_BK/index.tsv" > "$tmp"
  mv -f -- "$tmp" "$DF_BK/index.tsv"
}
df_backup_end() {
  [[ -n "$DF_BK" ]] || return 0
  if (( DF_BK_N == 0 )); then rm -rf -- "$DF_BK"; DF_BK=''; return 0; fi
  printf 'complete=1\n' >> "$DF_BK/meta"
}

# ---------------------------------------------------------------- privacy scan
# Flags content that must never enter the repo. Prints "file:line:rule" without the
# matched value. Returns 1 when anything was found.
df_privacy_scan() {
  local f rc=0 user
  user=$(id -un 2> /dev/null || true)
  for f in "$@"; do
    [[ -f "$f" ]] || continue
    grep -Iq . "$f" 2> /dev/null || continue   # binary: skipped here, checked by name
    if awk -v home="$HOME" -v user="$user" '
      function hit(rule) { printf "%s:%d:%s\n", FILENAME, FNR, rule; bad = 1 }
      /-----BEGIN [A-Z ]*PRIVATE KEY-----/                         { hit("private-key") }
      /(sk-ant-|sk-proj-)[A-Za-z0-9_-]{16,}/                        { hit("anthropic/openai-key") }
      /gh[pousr]_[A-Za-z0-9]{30,}/                                  { hit("github-token") }
      /AKIA[0-9A-Z]{16}/                                            { hit("aws-key") }
      /AIza[0-9A-Za-z_-]{35}/                                       { hit("google-api-key") }
      /xox[abposr]-[A-Za-z0-9-]{10,}/                               { hit("slack-token") }
      /[Bb]earer [A-Za-z0-9._-]{20,}/                               { hit("bearer-token") }
      /(api[_-]?key|secret|passw(or)?d|token)["'"'"' ]*[:=][ "'"'"']*[A-Za-z0-9\/+_.-]{16,}/ { hit("credential-assignment") }
      /([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}/                          { hit("mac-address") }
      home != "" && index($0, home "/") > 0                         { hit("absolute-home-path") }
      user != "" && length(user) > 2 && $0 ~ ("/home/" user "([/\"'"'"' ]|$)") { hit("user-home-path") }
      END { exit bad ? 1 : 0 }' "$f"; then :; else rc=1; fi
  done
  return $rc
}

# Names that are private by definition, whatever their content.
df_private_name() {
  case "${1##*/}" in
    .env|.env.*|*.pem|*.key|id_rsa*|id_ed25519*|*.kdbx|*history*|*.sqlite|*.sqlite3|*.db|cookies*|auth.json|credentials*|*.keyring|secrets*) return 0 ;;
  esac
  return 1
}

# ---------------------------------------------------------------- Quickshell reload control
# deploy.sh and rollback.sh write a set of files. A running Quickshell reloads on the first changed
# file and misses files written while that load runs, so the shell could run a mix of revisions.
# Its "shell" IPC target (shell.qml) holds file watching while the set is written, then loads the
# whole set with one reload confirmed by the generation counter. docs/DEPLOYMENT.md.
declare -gA DF_QS_HELD=() DF_QS_CAFFEINE=() DF_QS_LEGACY=() DF_QS_EVENTS=()
DF_QS_WAIT_S=${DF_QS_WAIT_S:-20}

df_qs_live() { [[ -n "${LILITH_SOCKET:-}" && -z "${DOTFILES_TEST:-}" ]]; }

# The Quickshell config root (the directory holding shell.qml) above an installed file, if any.
df_qs_root_of() {
  local d=${1%/*}
  while [[ "$d" == "$DF_CONFIG"/* ]]; do
    [[ -f "$d/shell.qml" ]] && { printf '%s' "$d"; return 0; }
    d=${d%/*}
  done
  return 1
}

# The Quickshell binary the installed shell at ROOT runs with (its own scripts/qs-runtime.sh).
df_qs_runner() {
  # shellcheck source=/dev/null # the installed shell's own runner choice
  (source "$1/scripts/qs-runtime.sh" > /dev/null 2>&1 && printf '%s' "$runner")
}

# df_qs_call ROOT TARGET FUNCTION [ARGS...]: one IPC call to the instance running ROOT; prints the
# reply (its last line: Qt may print a locale notice first). 3 = no instance runs ROOT (or no way
# to reach one); 1 = no answer from that target (an older shell without it).
df_qs_call() {
  local root=$1 runner out
  shift
  runner=$(df_qs_runner "$root") || return 3
  out=$(timeout 5 "$runner" -p "$root" ipc call "$@" 2> /dev/null) || return 3
  out=${out##*$'\n'}
  [[ -n "$out" && "$out" != "Target not found." && "$out" != "Function not found." ]] || return 1
  printf '%s' "$out"
}

# Field of the shell's reload status ({generation, error, watching, pid}), or failure.
df_qs_status() { df_qs_call "$1" shell status | jq -er ".$2" 2> /dev/null; }

# df_qs_hold ROOT...: stop each running shell from reloading while files are written. A shell
# that runs but has no "shell" target (older than Stage 03.5) cannot be held: it is marked legacy
# and gets its root shell.qml last, once it has finished loading the rest (df_qs_before_write).
df_qs_hold() {
  local root g c rc
  for root; do
    c=$(df_qs_call "$root" caffeine active) && DF_QS_CAFFEINE[$root]=$c
    rc=0
    g=$(df_qs_call "$root" shell hold) || rc=$?
    if ((rc == 0)) && [[ "$g" =~ ^[0-9]+$ ]]; then
      DF_QS_HELD[$root]=$g
    elif ((rc == 1)); then
      DF_QS_LEGACY[$root]=1
    fi
  done
}

# df_qs_load_event ROOT: "COUNT LAST" from the running shell's own log: how many load events it
# has logged and the last one (reloading, loaded, failed; empty if none). Fails without an instance.
df_qs_load_event() {
  local runner
  runner=$(df_qs_runner "$1") || return 1
  timeout 5 "$runner" -p "$1" log 2> /dev/null | sed 's/\x1b\[[0-9;]*m//g' | awk '
    /Reloading configuration/ { e = "reloading"; n++ }
    /Configuration Loaded/ { e = "loaded"; n++ }
    /Failed to load configuration/ { e = "failed"; n++ }
    END { if (NR == 0) exit 1; print n + 0, e }'
}

# The messages of the shell's last failed load (the lines after "Failed to load configuration").
df_qs_load_error() {
  local runner
  runner=$(df_qs_runner "$1") || return 1
  timeout 5 "$runner" -p "$1" log 2> /dev/null | sed 's/\x1b\[[0-9;]*m//g' | awk '
    /Failed to load configuration/ { out = ""; take = 1; next }
    /Reloading configuration|Configuration Loaded/ { take = 0 }
    take { out = out $0 "\n" }
    END { printf "%s", out }'
}

# df_qs_nudge ROOT: a directory event in ROOT for a shell without reload control. Quickshell notes a
# watched file replaced by rename as deleted and checks it only on the next directory change, and
# the rename's own directory event can reach it first (src/core/generation.cpp, onFileChanged and
# onDirectoryChanged). The last file written can then go unnoticed: Stage 03's stale Bar.qml. A
# temporary file created and removed in ROOT, as every atomic write does, makes it look again; it
# reloads only if a file's content differs from what it loaded.
df_qs_nudge() {
  local t
  t=$(mktemp "$1/.dotfiles-tmp.XXXXXX" 2> /dev/null) && rm -f -- "$t"
  return 0
}

# df_qs_before_write TARGET: if TARGET is the root shell.qml of a legacy shell, first let that shell
# finish the load the earlier writes started, so this last write starts a load of the complete set.
# A write that lands during a load is missed, and a load that sees the new shell.qml before the
# files it needs fails: both happened on the first upgrade from Stage 03.
df_qs_before_write() {
  local root a b i
  [[ "${1##*/}" == shell.qml ]] && root=$(df_qs_root_of "$1") && [[ "$1" == "$root/shell.qml" ]] || return 0
  [[ -n "${DF_QS_LEGACY[$root]:-}" ]] || return 0
  DF_QS_EVENTS[$root]=0
  sleep 1 # Quickshell picks the earlier writes up after a short delay
  for ((i = 0; i < DF_QS_WAIT_S * 2; i++)); do
    a=$(df_qs_load_event "$root") || return 0
    sleep 0.5
    b=$(df_qs_load_event "$root") || return 0
    # Load events logged before the final write; df_qs_reload only judges the ones after it.
    DF_QS_EVENTS[$root]=${b%% *}
    [[ "$a" == "$b" && "$b" != *reloading ]] && return 0
  done
  df_warn "the shell at $(df_pretty "$root") was still loading after ${DF_QS_WAIT_S}s; writing shell.qml anyway"
}

# Watch again without reloading (a failed write: the shell keeps running the previous files).
df_qs_release() {
  local root
  for root in "${!DF_QS_HELD[@]}"; do df_qs_call "$root" shell release > /dev/null || true; done
  DF_QS_HELD=()
}

# Caffeine survives a reload; an older shell's did not, so put back what the user had.
df_qs_restore_caffeine() {
  local was=${DF_QS_CAFFEINE[$1]:-} now
  if [[ "$was" == true ]] && now=$(df_qs_call "$1" caffeine active) && [[ "$now" == false ]]; then
    # toggle() returns nothing, which df_qs_call reports as no answer: check the result instead.
    df_qs_call "$1" caffeine toggle > /dev/null || true
    if [[ $(df_qs_call "$1" caffeine active) == true ]]; then
      df_info "Caffeine restored after the reload"
    else
      df_warn "Caffeine was on before this run and is off now: turn it on from the bar"
    fi
  fi
  return 0
}

# df_qs_reload ROOT: load the written set with one reload and confirm it. 0 = new generation
# running; 1 = the shell kept its previous generation (error printed); 2 = no reload control.
df_qs_reload() {
  local root=$1 before='' g='' err='' i rc ev=''
  if [[ -n "${DF_QS_HELD[$root]:-}" ]]; then
    before=${DF_QS_HELD[$root]}
  elif [[ -z "${DF_QS_LEGACY[$root]:-}" ]]; then
    # Nothing ran this config when the run started: it loads the files when it starts.
    return 2
  else
    # A legacy shell has no reload control until it loads a shell.qml that has it. When this run
    # wrote that file last, after the rest had loaded (df_qs_before_write), the load it started
    # saw the complete set. Otherwise the new shell.qml was already on disk and a load that began
    # part way through can answer too, so the set is loaded once more below.
    for ((i = 0; i < DF_QS_WAIT_S * 5; i++)); do
      ((i % 10 == 0)) && df_qs_nudge "$root"
      before=$(df_qs_call "$root" shell status | jq -er .generation 2> /dev/null) && break
      before=''
      rc=0
      df_qs_call "$root" shell status > /dev/null || rc=$?
      ((rc == 3)) && { df_err "the shell at $(df_pretty "$root") stopped during the deploy"; return 1; }
      # A failed load keeps the old generation running, and only another change to its files
      # makes it load again: report it now instead of waiting.
      ev=$(df_qs_load_event "$root") || ev=''
      if [[ -n "${DF_QS_EVENTS[$root]:-}" && "$ev" == *failed ]] && ((${ev%% *} > DF_QS_EVENTS[$root])); then
        df_err "Quickshell kept the previous files running; the new set failed to load:"
        df_qs_load_error "$root" | sed 's/^ *//; s/^/    /' >&2
        # The shell may run a partial load from before the failure; do not let it lock on the user.
        df_qs_restore_caffeine "$root"
        return 1
      fi
      sleep 0.2
    done
    if [[ -z "$before" ]]; then
      df_err "the shell at $(df_pretty "$root") has no reload control and did not load the new set within ${DF_QS_WAIT_S}s"
      df_qs_restore_caffeine "$root"
      return 1
    fi
    if [[ -n "${DF_QS_EVENTS[$root]:-}" ]]; then
      df_info "Quickshell loaded the full set after its upgrade to reload control (generation $before, $(df_pretty "$root"))"
      df_qs_restore_caffeine "$root"
      return 0
    fi
  fi
  df_qs_call "$root" shell reload > /dev/null || return 2
  unset 'DF_QS_HELD[$root]'
  for ((i = 0; i < DF_QS_WAIT_S * 5; i++)); do
    sleep 0.2
    g=$(df_qs_status "$root" generation) || continue
    if ((g > before)); then
      df_info "Quickshell reloaded the full set (generation $g, $(df_pretty "$root"))"
      df_qs_restore_caffeine "$root"
      return 0
    fi
    err=$(df_qs_status "$root" error) && [[ -n "$err" ]] && {
      df_err "Quickshell kept the previous files running; the new set failed to load:"
      printf '%s\n' "$err" | sed 's/^/    /' >&2
      df_qs_restore_caffeine "$root"
      return 1
    }
  done
  df_err "Quickshell did not confirm a reload within ${DF_QS_WAIT_S}s ($(df_pretty "$root"))"
  return 1
}

# df_qs_order FIELD ITEM...: order plan items (TAB-separated, target in FIELD) as qmldir files,
# the rest in plan order, then each Quickshell root's shell.qml. Held shells load the set in one go
# whatever the order; a legacy shell must see its root shell.qml last (df_qs_before_write).
df_qs_order() {
  local field=$1 it target root f first=() root_qml=() rest=()
  shift
  for it; do
    # Fields up to the target are never empty, so TAB as whitespace keeps the positions.
    IFS=$'\t' read -r -a f <<< "$it"
    target=${f[field - 1]}
    case "$target" in
      */qmldir) first+=("$it") ;;
      */shell.qml)
        root=$(df_qs_root_of "$target") || root=''
        if [[ "$target" == "$root/shell.qml" ]]; then root_qml+=("$it"); else rest+=("$it"); fi ;;
      *) rest+=("$it") ;;
    esac
  done
  for it in "${first[@]}" "${rest[@]}" "${root_qml[@]}"; do printf '%s\0' "$it"; done
}
