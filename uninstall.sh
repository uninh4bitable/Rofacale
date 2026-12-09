#!/usr/bin/env bash
# Remove the files this repo deployed. Read-only unless --apply.
# Only files still identical to what was deployed are removed (each one backed up);
# files you edited afterwards are kept and listed. Packages are never removed.
set -euo pipefail
source "$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")/lib/dotfiles.sh"

APPLY=0 COMPONENTS=()
while (($#)); do
  case "$1" in
    --apply) APPLY=1 ;;
    --dry-run) APPLY=0 ;;
    -c | --component) COMPONENTS+=("${2:?}"); shift ;;
    -h | --help) echo "Usage: uninstall.sh [--dry-run|--apply] [-c COMPONENT]..."; exit 0 ;;
    *) df_die "unknown argument: $1" ;;
  esac
  shift
done

df_manifest_load "${COMPONENTS[@]}"
df_state_load
remove=() keep=()
for row in "${DF_ROWS[@]}"; do
  IFS=$'\t' read -r comp src abs pol opt <<< "$row"
  [[ "$pol" == managed ]] || continue
  rootlink=$(df_opt "$opt" root-link || echo 0)
  for t in "${!DF_BASE[@]}"; do
    [[ "$t" == "$abs" || "$t" == "$abs/"* ]] || continue
    why=$(df_safe_target "$t" "$abs" "$rootlink") || { keep+=("$t (unsafe: $why)"); continue; }
    h=$(df_hash "$t")
    if [[ "$h" == absent ]]; then continue
    elif [[ "$h" == "${DF_BASE[$t]}" ]]; then remove+=("$t")
    else keep+=("$t (changed since deploy)"); fi
  done
done
for t in "${remove[@]}"; do printf 'REMOVE  %s\n' "$(df_pretty "$t")"; done
for t in "${keep[@]}"; do printf 'KEEP    %s\n' "$(df_pretty "$t")"; done
df_info "${#remove[@]} to remove, ${#keep[@]} kept. Seed/generated files (settings.json, local.lua) are never removed."
df_say "Files that existed before the first deploy are in its backup: ./rollback.sh --list"
((APPLY)) || { df_say "dry run — re-run with --apply."; exit 0; }
((${#remove[@]})) || exit 0
df_backup_begin uninstall "${COMPONENTS[*]:-all}"
for t in "${remove[@]}"; do
  df_backup_add "$t"
  rm -f -- "$t"
  df_backup_done "$DF_BK_LAST" absent
  df_state_set "$t" absent
done
df_backup_end
df_state_save
df_info "removed ${#remove[@]} file(s); undo: ./rollback.sh --restore $(basename -- "$DF_BK") --apply"
