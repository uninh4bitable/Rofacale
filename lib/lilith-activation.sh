# Sourced only by deploy.sh. Complete releases are kept side by side.
# Every change exchanges a staged entry with its live name. The displaced entry itself
# becomes the backup, including the exact symlink (even when its target was relative).
set -euo pipefail
umask 077
versions="$DF_CONFIG/.birthday-versions"
shell_src="$DF_REPO/config/birthday/shell"
units="$DF_CONFIG/systemd/user"
declare -A live=(
  [shell]="$DF_CONFIG/birthday/shell"
  [startup]="$DF_CONFIG/lilith/startup.sh"
  [settings]="$DF_CONFIG/birthday/settings.json"
)
unit_files=(birthday.service birthday-session.target birthday-idle.service birthday-display.service
  birthday-reminders.service birthday-reminders.timer)
for unit in "${unit_files[@]}"; do live[$unit]="$units/$unit"; done
# The shell is last: until it is in place, a login still finds the one it had.
entries=(startup settings "${unit_files[@]}" shell)

for path in "$DF_STATE_FILE" "$versions/.check" "${live[startup]}" "${live[settings]}"; do
  df_safe_target "$path" "$path" || df_die "unsafe path: $(df_pretty "$path")"
done
for key in "${!live[@]}"; do
  [[ "$key" != startup && "$key" != settings ]] || continue
  parent=$(dirname -- "${live[$key]}")
  df_safe_target "$parent/.check" "$parent/.check" || df_die "unsafe directory: $(df_pretty "$parent")"
done
previous=''
if [[ -L "${live[shell]}" || -e "${live[shell]}" ]]; then
  [[ -d "${live[shell]}" ]] && df_under_home "${live[shell]}" || df_die "invalid shell root"
  previous=$(realpath -e -- "${live[shell]}")
  [[ "$versions/" != "$previous/"* ]] || df_die "shell root contains the release directory"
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

# Keep normal deploy/sync's three-way baseline for just the entries managed here.
owned() {
  local key
  [[ "$1" != "${live[shell]}/"* && "$1" != "${live[startup]}" ]] || return 0
  for key in "${unit_files[@]}"; do [[ "$1" != "${live[$key]}" ]] || return 0; done
  return 1
}
replace_base() {
  local path hash
  [[ $(df_hash "$DF_STATE_FILE") == "$baseline" ]] || df_die "deployment state changed concurrently"
  for path in "${!DF_BASE[@]}"; do
    if owned "$path"; then df_state_set "$path" absent; fi
  done
  while IFS=$'\t' read -r hash path; do
    owned "$path" || df_die "wrong deployment root"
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
    [[ "$key" =~ ^[a-z.-]+$ && -n "${live[$key]:-}" ]] || df_die "invalid backup"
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
[[ -f "$settings" ]] || settings="$DF_LOCAL/config/birthday/settings.json"
[[ -f "$settings" ]] || settings="$DF_REPO/config/birthday/settings.json"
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
for unit in "${unit_files[@]}"; do
  install -m644 "$DF_REPO/config/systemd/user/$unit" "$scratch/$unit"
done
[[ -d "$shell_src" && ! -L "$shell_src" ]] || df_die "invalid shell source"
df_list_dir "$shell_src" '' > "$scratch/files"
while IFS= read -r -d '' rel; do
  df_check_rel "$rel" && [[ ! -L "$shell_src/$rel" ]] || df_die "unsafe shell source"
done < "$scratch/files"
mkdir "$scratch/release"
tar -C "$shell_src" --null -T "$scratch/files" -cf - | tar -C "$scratch/release" -xpf -
[[ -x "$scratch/release/scripts/shell.sh" ]] || df_die "missing scripts/shell.sh"
while IFS= read -r -d '' rel; do
  hash=$(df_hash "$scratch/release/$rel")
  printf '%s\t%s\n' "$hash" "${live[shell]}/$rel"
done < "$scratch/files" > "$scratch/base.after"
printf '%s\t%s\n' "$(df_hash "$scratch/startup")" "${live[startup]}" >> "$scratch/base.after"
for unit in "${unit_files[@]}"; do
  printf '%s\t%s\n' "$(df_hash "$scratch/$unit")" "${live[$unit]}" >> "$scratch/base.after"
done
# A repeat install must not produce a new backup for an unchanged release.
settled=1
[[ -L "${live[shell]}" && "$previous" == "$versions/"*/shell ]] || settled=0
for key in "${entries[@]}"; do
  [[ "$key" == shell || "${initial[$key]}" == "$(identity "$scratch/$key")" ]] || settled=0
done
if ((settled)) && diff -qr --no-dereference "$scratch/release" "$previous" >/dev/null &&
    diff -q <(find "$scratch/release" -type f -executable -printf '%P\0' | sort -z) \
            <(find "$previous" -type f -executable -printf '%P\0' | sort -z) >/dev/null; then
  df_info "Birthday release already active"
  exit 0
fi
df_info "switch $(df_pretty "${live[shell]}") to a clean shell and update Lilith startup"
df_info "drop retired settings and install the user units"
df_info "live services stay untouched"
# Without these the next session would not lock when idle or before sleep.
bin_dir=${XDG_BIN_HOME:-$HOME/.local/bin}
for tool in birthday-shell birthday-idle birthday-display birthday-audio birthday-caffeine birthdayctl; do
  [[ -x "$bin_dir/$tool" ]] || {
    ((APPLY)) || { df_warn "missing $(df_pretty "$bin_dir/$tool"), needs make native-install APPLY=1 first"; continue; }
    df_die "missing $(df_pretty "$bin_dir/$tool"), run make native-install APPLY=1 first"
  }
done
((APPLY)) || { df_info "dry run, no changes"; exit 0; }

mkdir -p -- "$versions"
version=$(mktemp -d "$versions/$(date +%Y%m%dT%H%M%S)-XXXXXX")
mkdir "$version/swap"
cp -a -- "$scratch/release" "$version/shell"
ln -s "$version/shell" "$scratch/shell"
for key in "${entries[@]}"; do
  [[ ! -e "$scratch/$key" && ! -L "$scratch/$key" ]] || cp -a -- "$scratch/$key" "$version/swap/"
done
cp -- "$scratch/base.after" "$version/"
for path in "${!DF_BASE[@]}"; do
  if owned "$path"; then printf '%s\t%s\n' "${DF_BASE[$path]}" "$path"; fi
done > "$version/base.before"
if [[ -n "$previous" && -L "${live[shell]}" ]]; then
  # Restoring the link normally suffices. Keep an independent copy of the old
  # checkout too, in case it is later updated or removed.
  cp -a -- "$previous/." "$version/previous-tree"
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
