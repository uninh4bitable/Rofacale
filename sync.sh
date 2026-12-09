#!/usr/bin/env bash
# Import changes made directly in the installed files back into this repo.
# Read-only unless --apply is given. See docs/DEPLOYMENT.md.
set -euo pipefail
source "$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")/lib/dotfiles.sh"

usage() {
  cat << 'EOF'
Usage: sync.sh [--dry-run | --apply] [options]

  --dry-run            show what would be imported (default)
  --apply              copy LIVE_CHANGED files into the repo (repo copy backed up first)
  -c, --component NAME limit to a component (repeatable)
  --new                also import files that exist only in installed directories
  --force              on CONFLICT, take the installed version (repo copy backed up)
  --allow-flagged      import files the privacy scan flagged (review them first!)
  --diff               show a unified diff (repo -> installed) for each change
  -v, --verbose        list unchanged files too
  -h, --help           this help

Never imports: entries marked private, seed/generated files (machine-owned),
files with private names (.env, keys, histories, databases).
EOF
}

APPLY=0 NEW=0 FORCE=0 ALLOW=0 DIFF=0 VERBOSE=0
COMPONENTS=()
while (($#)); do
  case "$1" in
    --dry-run) APPLY=0 ;;
    --apply) APPLY=1 ;;
    -c | --component) [[ $# -ge 2 ]] || df_die "$1 needs a value"; COMPONENTS+=("$2"); shift ;;
    --component=*) COMPONENTS+=("${1#*=}") ;;
    --new) NEW=1 ;;
    --force) FORCE=1 ;;
    --allow-flagged) ALLOW=1 ;;
    --diff) DIFF=1 ;;
    -v | --verbose) VERBOSE=1 ;;
    -h | --help) usage; exit 0 ;;
    *) usage >&2; df_die "unknown argument: $1" ;;
  esac
  shift
done

df_manifest_load "${COMPONENTS[@]}"
df_state_load

PLAN=() # status \t component \t live \t repo-file
add() { PLAN+=("$1"$'\t'"$2"$'\t'"$3"$'\t'"$4"); }

check_file() { # comp live repofile root rootlink
  local comp=$1 live=$2 repof=$3 root=$4 rootlink=$5 why r l st
  if ! why=$(df_safe_target "$live" "$root" "$rootlink"); then add "UNSAFE($why)" "$comp" "$live" "$repof"; return; fi
  r=$(df_hash "$repof"); l=$(df_hash "$live")
  st=$(df_classify "$r" "$l" "${DF_BASE[$live]:-}")
  if [[ "$st" == CREATE ]]; then st=NOT_INSTALLED; fi
  if [[ "$st" =~ ^(LIVE_CHANGED|CONFLICT)$ ]]; then
    if df_private_name "$live"; then st=PRIVATE_NAME
    elif ! df_privacy_scan "$live" > /dev/null; then st="FLAGGED_$st"; fi
  fi
  add "$st" "$comp" "$live" "$repof"
}

for row in "${DF_ROWS[@]}"; do
  IFS=$'\t' read -r comp src abs pol opt <<< "$row"
  rootlink=$(df_opt "$opt" root-link || echo 0)
  excl=$(df_opt "$opt" exclude || true)
  if [[ "$pol" != managed ]] || df_opt "$opt" private > /dev/null; then
    if [[ -f "$abs" && -f "$DF_REPO/$src" ]] && ! cmp -s "$abs" "$DF_REPO/$src"; then
      add MACHINE_OWNED "$comp" "$abs" "$DF_REPO/$src"
    fi
    continue
  fi
  if [[ -d "$DF_REPO/$src" ]]; then
    declare -A inrepo=()
    while IFS= read -r -d '' rel; do
      inrepo["$rel"]=1
      check_file "$comp" "$abs/$rel" "$DF_REPO/$src/$rel" "$abs" "$rootlink"
    done < <(df_list_dir "$DF_REPO/$src" "$excl")
    if [[ -d "$abs" ]]; then
      while IFS= read -r -d '' rel; do
        [[ -n "${inrepo[$rel]:-}" ]] && continue
        live="$abs/$rel"
        if df_private_name "$live"; then add PRIVATE_NAME "$comp" "$live" "$DF_REPO/$src/$rel"
        elif ! df_privacy_scan "$live" > /dev/null; then add FLAGGED_NEW_LIVE "$comp" "$live" "$DF_REPO/$src/$rel"
        else add NEW_LIVE "$comp" "$live" "$DF_REPO/$src/$rel"; fi
      done < <(df_list_dir "$abs" "$excl")
    fi
    unset inrepo
  else
    check_file "$comp" "$abs" "$DF_REPO/$src" "$abs" "$rootlink"
  fi
done

declare -A COUNT=()
for it in "${PLAN[@]}"; do
  IFS=$'\t' read -r st comp live repof <<< "$it"
  key=${st%%"("*}
  COUNT[$key]=$(( ${COUNT[$key]:-0} + 1 ))
  [[ "$st" =~ ^(IN_SYNC|UPDATE|NOT_INSTALLED)$ ]] && ((!VERBOSE)) && continue
  case "$st" in
    LIVE_CHANGED | NEW_LIVE) c=$DF_C_G ;;
    CONFLICT | FLAGGED_* | PRIVATE_NAME | UNSAFE*) c=$DF_C_R ;;
    *) c=$DF_C_D ;;
  esac
  printf '%s%-22s%s %-20s %s\n' "$c" "$st" "$DF_C_0" "$comp" "$(df_pretty "$live")"
  if [[ "$st" == FLAGGED_* ]]; then
    df_privacy_scan "$live" | sed -E "s|^.*:([0-9]+):|    line \1: |" || true
  fi
  if ((DIFF)) && [[ -f "$live" ]] && [[ "$st" =~ ^(LIVE_CHANGED|CONFLICT|NEW_LIVE|MACHINE_OWNED)$ ]]; then
    diff -u --label repo --label installed -- "$([[ -f "$repof" ]] && echo "$repof" || echo /dev/null)" "$live" | sed 's/^/    /' || true
  fi
done
summary=''
for st in "${!COUNT[@]}"; do summary+="$st=${COUNT[$st]} "; done
df_info "sync plan: ${summary:-nothing to import}"
[[ -n "${COUNT[UPDATE]:-}" ]] && df_say "${DF_C_D}UPDATE = repo is newer; that is deploy.sh's job.${DF_C_0}"
[[ -n "${COUNT[MACHINE_OWNED]:-}" ]] && df_say "${DF_C_D}MACHINE_OWNED = seed/private file differs from the repo default; never imported automatically.${DF_C_0}"

if ((!APPLY)); then
  df_say "${DF_C_D}dry run — nothing written. Re-run with --apply to import.${DF_C_0}"
  exit 0
fi

df_backup_begin sync "${COMPONENTS[*]:-all}"
imported=0
for it in "${PLAN[@]}"; do
  IFS=$'\t' read -r st comp live repof <<< "$it"
  case "$st" in
    LIVE_CHANGED) ;;
    NEW_LIVE) ((NEW)) || continue ;;
    CONFLICT) ((FORCE)) || continue ;;
    FLAGGED_LIVE_CHANGED) ((ALLOW)) || continue ;;
    FLAGGED_CONFLICT) ((ALLOW && FORCE)) || continue ;;
    FLAGGED_NEW_LIVE) ((ALLOW && NEW)) || continue ;;
    *) continue ;;
  esac
  df_check_rel "${repof#"$DF_REPO"/}" || df_die "unsafe repo path: $repof"
  df_backup_add "$repof"
  df_atomic_copy "$live" "$repof" || { df_backup_end; df_die "import failed at $(df_pretty "$live")"; }
  h=$(df_hash "$repof")
  df_backup_done "$DF_BK_LAST" "$h"
  df_state_set "$live" "$h"
  imported=$((imported + 1))
done
df_backup_end
df_state_save
df_info "imported $imported file(s)${DF_BK:+; repo backup: $(basename -- "$DF_BK")}"
((imported)) && df_say "next: review with 'git diff', then 'make validate' and 'make graph-update'"
exit 0
