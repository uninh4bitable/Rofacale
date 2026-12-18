# Sourced only by deploy.sh. Keep complete releases outside Quickshell's watched tree.
# Every change exchanges a staged entry with its live name. The displaced entry itself
# becomes the backup, including the exact symlink (even when its target was relative).
set -euo pipefail
umask 077
versions="$DF_CONFIG/.mugen-versions"
shell_src="$DF_REPO/config/quickshell/mugen-shell"
declare -A live=(
  [shell]="$DF_CONFIG/quickshell/mugen-shell"
  [startup]="$DF_CONFIG/lilith/startup.sh"
  [settings]="$DF_CONFIG/mugen-shell/settings.json"
  [mask]="$DF_CONFIG/systemd/user/mugen-ai.service"
  [enabled]="$DF_CONFIG/systemd/user/default.target.wants/mugen-ai.service"
)
entries=(mask enabled startup settings shell)
for path in "$DF_STATE_FILE" "$versions/.check" "${live[startup]}" "${live[settings]}"; do
  df_safe_target "$path" "$path" || df_die "unsafe path: $(df_pretty "$path")"
done
for key in shell mask enabled; do
  parent=$(dirname -- "${live[$key]}")
  df_safe_target "$parent/.check" "$parent/.check" || df_die "unsafe directory: $(df_pretty "$parent")"
done
if [[ -L "${live[shell]}" || -e "${live[shell]}" ]]; then
  [[ -d "${live[shell]}" ]] && df_under_home "${live[shell]}" || df_die "invalid shell root"
  previous=$(realpath -e -- "${live[shell]}")
  [[ "$versions/" != "$previous/"* ]] || df_die "shell root contains the release directory"
fi
if [[ -e "${live[mask]}" || -L "${live[mask]}" ]]; then
  [[ -L "${live[mask]}" && $(readlink -- "${live[mask]}") == /dev/null ]] ||
    df_die "local mugen-ai.service override present, leaving it alone"
fi
if [[ -e "${live[enabled]}" || -L "${live[enabled]}" ]]; then
  [[ -L "${live[enabled]}" && $(realpath -m -- "${live[enabled]}") == /usr/lib/systemd/user/mugen-ai.service ]] ||
    df_die "unexpected local mugen-ai.service enablement, leaving it alone"
fi
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
# Detect edits made while the candidate and its backup are being prepared.
baseline=$(df_hash "$DF_STATE_FILE")
df_state_load

# Compare links without dereferencing them. A displaced directory is never copied
# over a live one, and a later restore retains all changes under the release ID.
identity() {
  if [[ -L "$1" ]]; then readlink -z -- "$1" | sha256sum | cut -d' ' -f1
  elif [[ -d "$1" ]]; then echo directory
  else df_hash "$1"; fi
}
exchange_entry() {
  local target=${live[$1]} slot="$version/swap/$1"
  if [[ ! -e "$target" && ! -L "$target" ]]; then
    mkdir -p -- "$(dirname -- "$target")"
    mv --no-copy -T -- "$slot" "$target"
  elif [[ ! -e "$slot" && ! -L "$slot" ]]; then
    mv --no-copy -T -- "$target" "$slot"
  else
    mv --no-copy --exchange -T -- "$target" "$slot"
  fi
}

# Keep normal deploy/sync's three-way baseline for just the two managed entries.
replace_base() {
  local path hash
  [[ $(df_hash "$DF_STATE_FILE") == "$baseline" ]] || df_die "deployment state changed concurrently"
  for path in "${!DF_BASE[@]}"; do
    if [[ "$path" == "${live[shell]}/"* || "$path" == "${live[startup]}" ]]; then
      df_state_set "$path" absent
    fi
  done
  while IFS=$'\t' read -r hash path; do
    [[ "$path" == "${live[shell]}/"* || "$path" == "${live[startup]}" ]] || df_die "wrong deployment root"
    df_state_set "$path" "$hash"
  done < "$1"
  df_state_save
}

if [[ "$LILITH_MODE" == restore ]]; then
  [[ "$LILITH_ID" =~ ^[0-9]+T[0-9]+-[[:alnum:]]{6}$ ]] || df_die "invalid release ID"
  version="$versions/$LILITH_ID"
  df_safe_target "$version/swap/.check" "$version/swap/.check" || df_die "unsafe backup directory"
  [[ -f "$version/plan" && ! -L "$version/plan" && -f "$version/base.before" &&
     ! -L "$version/base.before" && ! -e "$version/restored" && ! -L "$version/restored" ]] || df_die "unknown or already restored release"
  # Preflight every entry before restoring any. The swap contents identify which
  # renames completed even after a power loss between a rename and the next line.
  restore=()
  while read -r key before after; do
    case "$key" in shell|startup|settings|mask|enabled) ;; *) df_die "invalid backup" ;; esac
    slot=$(identity "$version/swap/$key")
    current=$(identity "${live[$key]}")
    if [[ "$current" == "$before" && ( "$slot" == "$after" ||
          ( "$slot" != "$before" && ( "$key" == startup || "$key" == settings ) ) ) ]]; then
      continue
    fi
    [[ "$slot" == "$before" ]] || df_die "missing or altered backup: $key"
    if [[ "$current" != "$after" ]]; then
      [[ "$key" == settings || "$key" == startup ]] || df_die "changed since activation: $key"
      df_warn "post-activation $key will be saved in $(df_pretty "$version/swap/$key")"
    fi
    restore+=("$key")
    df_info "restore $(df_pretty "${live[$key]}")"
  done < "$version/plan"
  ((APPLY)) || { df_info "dry run, no changes"; exit 0; }
  for key in "${restore[@]}"; do exchange_entry "$key"; done
  replace_base "$version/base.before"
  touch "$version/restored"
  df_info "restored $LILITH_ID, no live services changed"
  exit 0
fi

# Only remove retired preferences. Keep arbitrary unknown extensions and video fit.
declare -A initial=()
for key in "${entries[@]}"; do initial[$key]=$(identity "${live[$key]}"); done
settings="${live[settings]}"
if [[ ! -f "$settings" && -f "$DF_LOCAL/config/mugen-shell/settings.json" ]]; then
  settings="$DF_LOCAL/config/mugen-shell/settings.json"
fi
[[ -f "$settings" ]] || settings="$DF_REPO/config/mugen-shell/settings.json"
jq -se '
  if length != 1 or (.[0] | type) != "object" then error("expected one settings object") end
  | .[0] | del(.weather, .ai, .yura, .glass, .blur, .barBackground, .barLayout, .workspaces,
    .battery.showPercent, .batteryIndicator.enabled, .lockScreen.showLocation,
    .bar.surface, .bar.height, .bar.radius, .bar.marginH, .bar.marginV,
    .wallpaper.brightness, .wallpaper.saturation, .wallpaper.transition, .wallpaper.transitionSeconds,
    .wallpaper.slideshow, .wallpaper.slideshowOrder, .wallpaper.slideshowMinutes)
  | if .battery == {} then del(.battery) end
  | if .batteryIndicator == {} then del(.batteryIndicator) end
' "$settings" > "$scratch/settings" || df_die "cannot migrate settings, nothing changed"
# Preserve formatting if there was nothing to migrate.
if jq -e --slurpfile new "$scratch/settings" '. == $new[0]' "$settings" >/dev/null; then
  cp -- "$settings" "$scratch/settings"
fi
chmod 600 "$scratch/settings"
install -m755 "$DF_REPO/config/lilith/startup.sh" "$scratch/startup"
ln -s /dev/null "$scratch/mask"
[[ -d "$shell_src" && ! -L "$shell_src" ]] || df_die "invalid shell source"
df_list_dir "$shell_src" '*.qsb.tmp' > "$scratch/files"
while IFS= read -r -d '' rel; do
  df_check_rel "$rel" && [[ ! -L "$shell_src/$rel" ]] || df_die "unsafe shell source"
done < "$scratch/files"
mkdir "$scratch/release"
tar -C "$shell_src" --null -T "$scratch/files" -cf - | tar -C "$scratch/release" -xpf -
[[ -f "$scratch/release/shell.qml" ]] || df_die "missing shell.qml"
while IFS= read -r -d '' rel; do
  hash=$(df_hash "$scratch/release/$rel")
  printf '%s\t%s\n' "$hash" "${live[shell]}/$rel"
done < "$scratch/files" > "$scratch/base.after"
printf '%s\t%s\n' "$(df_hash "$scratch/startup")" "${live[startup]}" >> "$scratch/base.after"
# A repeat install must not produce a new backup for an unchanged release.
if [[ -L "${live[shell]}" && "$previous" == "$versions/"*/shell &&
      "${initial[enabled]}" == absent && "${initial[mask]}" == "$(identity "$scratch/mask")" &&
      "${initial[startup]}" == "$(identity "$scratch/startup")" &&
      "${initial[settings]}" == "$(identity "$scratch/settings")" ]] &&
    diff -qr --no-dereference "$scratch/release" "$previous" >/dev/null &&
    diff -q <(find "$scratch/release" -type f -executable -printf '%P\0' | sort -z) \
            <(find "$previous" -type f -executable -printf '%P\0' | sort -z) >/dev/null; then
  df_info "Lilith release already active"
  exit 0
fi
df_info "switch $(df_pretty "${live[shell]}") to a clean shell and update Lilith startup"
df_info "migrate settings, mask mugen-ai.service and remove its default.target link"
df_info "calendar timer and live services stay untouched"
((APPLY)) || { df_info "dry run, no changes"; exit 0; }

mkdir -p -- "$versions"
version=$(mktemp -d "$versions/$(date +%Y%m%dT%H%M%S)-XXXXXX")
mkdir "$version/swap"
cp -a -- "$scratch/release" "$version/shell"
ln -s "$version/shell" "$scratch/shell"
cp -a -- "$scratch"/{startup,settings,mask,shell} "$version/swap/"
cp -- "$scratch/base.after" "$version/"
for path in "${!DF_BASE[@]}"; do
  if [[ "$path" == "${live[shell]}/"* || "$path" == "${live[startup]}" ]]; then
    printf '%s\t%s\n' "${DF_BASE[$path]}" "$path"
  fi
done > "$version/base.before"
if [[ -L "${live[shell]}" ]]; then
  # Restoring the link normally suffices. Keep an independent copy of the old
  # checkout too, in case it is later updated or removed.
  cp -a -- "${live[shell]}/." "$version/previous-tree"
fi
for key in "${entries[@]}"; do
  before=${initial[$key]}
  after=$(identity "$version/swap/$key")
  [[ "$before" == "$after" ]] || printf '%s %s %s\n' "$key" "$before" "$after"
done > "$version/plan"
for key in "${entries[@]}"; do
  [[ $(identity "${live[$key]}") == "${initial[$key]}" ]] || df_die "concurrent change to $key"
done
df_info "undo with ./deploy.sh --restore-lilith ${version##*/} --apply"
while read -r key before after; do
  [[ $(identity "${live[$key]}") == "$before" ]] || df_die "concurrent change to $key"
  exchange_entry "$key"
done < "$version/plan"
replace_base "$version/base.after"
df_info "activated ${version##*/} for the next login"
