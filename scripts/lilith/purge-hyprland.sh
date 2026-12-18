#!/usr/bin/env bash
# Removes Hyprland from this machine once LitMugen (Lilith + Mugen Shell) is the working session.
# Every phase is a dry run unless --apply, and keeps what it removes in a backup outside the
# active paths, so each one can be undone.
#
#   scripts/lilith/purge-hyprland.sh user [--apply]
#       As the user, no root. Moves Hyprland-only configs, units and caches, and the matugen
#       hook that runs `hyprctl reload`, to $XDG_STATE_HOME/litmugen-migration/<id>/user, and
#       drops the repo-deployed Hyprland files from the deploy state.
#   sudo scripts/lilith/purge-hyprland.sh system [--apply] PACKAGE
#       PACKAGE is the Hyprland-free mugen-shell built with install.sh's filter (pkgrel 1.1).
#       Saves package files, install reasons, session entries and the lock's PAM file to
#       /var/backups/litmugen-migration/<id>, installs PACKAGE (it keeps the PAM file and the
#       shell's units and drops the Hyprland session), pins every package the desktop declares
#       or loads, then removes Hyprland, its portal, awww and hyprshade with the dependencies
#       nothing else needs. Refuses when the removal would reach a pinned package.
#   scripts/lilith/purge-hyprland.sh rollback-user DIR [--apply]
#   sudo scripts/lilith/purge-hyprland.sh rollback-system DIR [--apply]
#
# hypridle and hyprpolkitagent stay: they are compositor-agnostic (ext-idle-notify, polkit) and
# the session uses them. Run from LitMugen or a TTY, never from a Hyprland session.
set -euo pipefail

REPO=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
APPLY=0
die() { printf 'purge-hyprland: %s\n' "$*" >&2; exit 1; }
say() { printf '%s\n' "$*"; }
act() { # act DESCRIPTION CMD...: runs CMD only with --apply
  local what=$1; shift
  if ((APPLY)); then say "  - $what"; "$@"; else say "  [dry-run] $what"; fi
}
no_hyprland_running() {
  if pgrep -x Hyprland > /dev/null || pgrep -f '^[^ ]*/Hyprland( |$)' > /dev/null; then
    die "a Hyprland session is running; log in to LitMugen (or a TTY) first"
  fi
}
where() { if ((APPLY)); then echo "$1"; else echo "(backup dir created with --apply)"; fi; }

# ------------------------------------------------------------------ user phase
user_phase() {
  ((EUID != 0)) || die "run the user phase as your user, not root"
  no_hyprland_running
  local cfg="${XDG_CONFIG_HOME:-$HOME/.config}" cache="${XDG_CACHE_HOME:-$HOME/.cache}"
  local data="${XDG_DATA_HOME:-$HOME/.local/share}" state="${XDG_STATE_HOME:-$HOME/.local/state}"
  local dir
  dir="$state/litmugen-migration/$(date +%Y%m%dT%H%M%S)/user"
  local dstate="$state/dotfiles/state.tsv"
  local -a moves=()
  local f
  # Hyprland's own configs. hypridle.conf stays: hypridle reads it from this directory.
  if [[ -d "$cfg/hypr" ]]; then
    while IFS= read -r -d '' f; do
      [[ "${f##*/}" == hypridle.conf ]] || moves+=("$f")
    done < <(find "$cfg/hypr" -mindepth 1 -maxdepth 1 -print0)
  fi
  for f in "$cfg/systemd/user/hyprshade.service" "$cfg/systemd/user/hyprshade.timer" \
    "$cfg/systemd/user/timers.target.wants/hyprshade.timer" \
    "$cfg/matugen/templates/hyprland-colors.lua" \
    "$cache/hyprland" "$data/hyprland" "$state/hyprland" "$cache/awww" "$cache/swww"; do
    [[ -e "$f" || -L "$f" ]] && moves+=("$f")
  done
  local hook=0
  grep -q '^\[templates\.hyprland\]' "$cfg/matugen/config.toml" 2> /dev/null && hook=1

  say "user phase -> $(where "$dir")"
  ((${#moves[@]} || hook)) || { say "  nothing left to remove"; return 0; }
  if ((APPLY)); then
    umask 077
    mkdir -p -- "$dir"
    : > "$dir/moves.tsv"
  fi
  for f in "${moves[@]}"; do
    [[ "$f" == "$HOME/"* ]] || die "unexpected path outside HOME: $f"
    local rel=${f#"$HOME/"}
    act "move ~/$rel" bash -c 'mkdir -p -- "$(dirname -- "$2")" && mv -T -- "$1" "$2" && printf "%s\t%s\n" "$1" "$2" >> "$3"' \
      _ "$f" "$dir/home/$rel" "$dir/moves.tsv"
  done
  if ((hook)); then
    act "drop [templates.hyprland] (hyprctl reload hook) from matugen/config.toml" bash -c '
      cp -p -- "$1" "$2/matugen-config.toml"
      awk "/^\\[templates\\.hyprland\\]/{skip=1; next} /^\\[/{skip=0} !skip" "$1" > "$1.tmp" && mv -- "$1.tmp" "$1"' \
      _ "$cfg/matugen/config.toml" "$dir"
  fi
  # The deploy state still lists the repo's former Hyprland files; forget them so deploy and
  # sync do not report them as missing.
  # hypridle.conf is not repo-deployed from here on (it is a seed), so every hypr/ entry goes.
  local pat=$'\t'"$cfg/(hypr/|systemd/user/hyprshade\\.)"
  if [[ -f "$dstate" ]] && grep -qE -- "$pat" "$dstate"; then
    act "drop Hyprland entries from the deploy state" bash -c '
      cp -p -- "$1" "$2/state.tsv"
      grep -E -- "$3" "$1" > "$2/state-dropped.tsv" || true
      grep -vE -- "$3" "$1" > "$1.tmp" && mv -- "$1.tmp" "$1"' \
      _ "$dstate" "$dir" "$pat"
  fi
  act "systemd --user daemon-reload" systemctl --user daemon-reload
  ((APPLY)) && say "undo: $0 rollback-user $dir --apply"
  return 0
}

rollback_user() {
  local dir=${1:?rollback-user needs the backup directory}
  ((EUID != 0)) || die "run as your user"
  [[ -f "$dir/moves.tsv" ]] || die "no moves.tsv in $dir"
  local from to
  while IFS=$'\t' read -r from to; do
    [[ -e "$from" || -L "$from" ]] && { say "  kept (exists again): $from"; continue; }
    act "restore $from" bash -c 'mkdir -p -- "$(dirname -- "$1")" && mv -T -- "$2" "$1"' _ "$from" "$to"
  done < "$dir/moves.tsv"
  local cfg="${XDG_CONFIG_HOME:-$HOME/.config}" state="${XDG_STATE_HOME:-$HOME/.local/state}"
  [[ -f "$dir/matugen-config.toml" ]] &&
    act "restore matugen/config.toml" cp -p -- "$dir/matugen-config.toml" "$cfg/matugen/config.toml"
  [[ -s "$dir/state-dropped.tsv" ]] &&
    act "re-add the deploy state entries" bash -c 'cat -- "$1" >> "$2"' _ "$dir/state-dropped.tsv" "$state/dotfiles/state.tsv"
  act "systemd --user daemon-reload" systemctl --user daemon-reload
}

# ---------------------------------------------------------------- system phase
TARGETS=(hyprland xdg-desktop-portal-hyprland awww hyprshade)
# Needed whatever packages.tsv says: Xwayland is exec'd by Lilith (no link to see), the
# protocols rebuild Lilith, and the rest is the session's login, audio and portal stack.
PINNED=(xorg-xwayland wayland-protocols seatd xcb-util-errors sddm quickshell hypridle
  hyprpolkitagent mugen-ai mugen-audio pipewire wireplumber xdg-desktop-portal
  xdg-desktop-portal-gtk xdg-desktop-portal-wlr flatpak gpu-screen-recorder)

pinned_set() { # every installed package the desktop declares or the user-prefix binaries load
  local user=$1 home
  home=$(getent passwd "$user" | cut -d: -f6)
  {
    printf '%s\n' "${PINNED[@]}"
    awk -F'\t' '!/^#/ && NF>=3 && ($2=="repo" || $2=="aur" || $2=="upstream") {print $1}' "$REPO/packages/packages.tsv"
    # ldd runs as the user: it must never load user-owned binaries as root.
    runuser -u "$user" -- bash -c '
      find "$1/.local/opt/lilith" "$1/.local/bin" -type f \( -perm -u+x -o -name "*.so*" \) -print0 2> /dev/null |
        xargs -0 -r file 2> /dev/null | grep ELF | cut -d: -f1 |
        while IFS= read -r f; do LD_LIBRARY_PATH="$1/.local/opt/lilith/lib" ldd "$f" 2> /dev/null; done |
        awk "/=>/ && \$3 ~ /^\\// {print \$3}" | grep -v "^$1/" | sort -u' _ "$home" |
      xargs -r pacman -Qqo 2> /dev/null
  } | sort -u | while IFS= read -r p; do pacman -Qq "$p" > /dev/null 2>&1 && echo "$p"; done
}

check_package() {
  local pkg=$1 info
  [[ -f "$pkg" ]] || die "package not found: $pkg"
  info=$(bsdtar -xOf "$pkg" .PKGINFO) || die "unreadable package: $pkg"
  grep -qx 'pkgname = mugen-shell' <<< "$info" || die "not a mugen-shell package: $pkg"
  ! grep -qE '^depend = (hyprland|awww|xdg-desktop-portal-hyprland)' <<< "$info" ||
    die "package still depends on Hyprland: build it with install.sh's filter"
  local files; files=$(bsdtar -tf "$pkg")
  grep -qx 'etc/pam.d/mugen-lock' <<< "$files" || die "package lacks the lock's PAM file"
  grep -qx 'usr/lib/systemd/user/mugen-shell.service' <<< "$files" || die "package lacks mugen-shell.service"
}

system_phase() {
  local pkg=${1:?system needs the Hyprland-free mugen-shell package}
  ((EUID == 0)) || die "run the system phase with sudo or pkexec"
  local user=${SUDO_USER:-}
  [[ -n "$user" || -z "${PKEXEC_UID:-}" ]] || user=$(getent passwd "$PKEXEC_UID" | cut -d: -f1)
  [[ -n "$user" && "$user" != root ]] || die "run through sudo or pkexec from your user account"
  no_hyprland_running
  [[ -f /usr/share/wayland-sessions/lilith-mugen.desktop && -x /usr/local/bin/lilith-mugen-session ]] ||
    die "the LitMugen session entry is missing; nothing would be left to log in to"
  local home; home=$(getent passwd "$user" | cut -d: -f6)
  [[ -x "$home/.local/opt/lilith/bin/lilith" ]] || die "Lilith is not installed for $user"
  check_package "$pkg"

  local -a present=() pins=() promote=() cascade=() hit=()
  local p
  for p in "${TARGETS[@]}"; do pacman -Qq "$p" > /dev/null 2>&1 && present+=("$p"); done
  mapfile -t pins < <(pinned_set "$user")
  local need
  for need in xorg-xwayland quickshell hypridle hyprpolkitagent pipewire xdg-desktop-portal-wlr; do
    grep -qx -- "$need" <<< "$(printf '%s\n' "${pins[@]}")" || die "protected list incomplete (no $need); nothing changed"
  done
  for p in "${pins[@]}"; do
    [[ "$(LC_ALL=C pacman -Qi "$p" | sed -n 's/^Install Reason *: //p')" == "Installed as a dependency"* ]] && promote+=("$p")
  done
  local dir
  dir="/var/backups/litmugen-migration/$(date +%Y%m%dT%H%M%S)"
  say "system phase for $user -> $(where "$dir")"
  say "  remove: ${present[*]:-(nothing installed)}"
  say "  pinned: ${#pins[@]} packages; marked explicit first: ${promote[*]:-none}"

  if ((APPLY)); then
    umask 077
    mkdir -p -- "$dir/pkgs" "$dir/sessions"
    pacman -Q > "$dir/packages.before"
    pacman -Qqe > "$dir/explicit.before"
    printf '%s\n' "${promote[@]}" > "$dir/promoted.txt"
    cp -p /usr/share/wayland-sessions/*.desktop "$dir/sessions/"
    cp -p /etc/pam.d/mugen-lock "$dir/mugen-lock.pam"
  fi
  act "install $(basename -- "$pkg") (keeps the PAM file and units, drops the Hyprland session)" \
    bash -c 'v=$(pacman -Q mugen-shell | cut -d" " -f2)
      cp -p /var/cache/pacman/pkg/mugen-shell-"$v"-*.pkg.tar.zst "$2/pkgs/" 2> /dev/null ||
        cp -p "$3/mugen-shell-$v-any.pkg.tar.zst" "$2/pkgs/" 2> /dev/null ||
        echo "    (old mugen-shell $v not saved: rebuild it from upstream to roll back)"
      pacman -U --noconfirm "$1"' \
    _ "$pkg" "$dir" "$home/.local/state/litmugen-migration/rollback-pkgs"
  ((${#promote[@]})) && act "mark explicit: ${promote[*]}" pacman -D --asexplicit "${promote[@]}"
  ((${#present[@]})) || { say "  Hyprland packages already gone"; return 0; }

  if ((APPLY)); then
    local plan
    plan=$(pacman -Rsp --print-format '%n' "${present[@]}") || die "pacman cannot plan the removal; packages left as they are"
    mapfile -t cascade <<< "$plan"
    local pinlist; pinlist=$(printf '%s\n' "${pins[@]}")
    for p in "${cascade[@]}"; do grep -qx -- "$p" <<< "$pinlist" && hit+=("$p"); done
    ((${#hit[@]} == 0)) || die "removal would take pinned packages (${hit[*]}); nothing removed"
    say "  cascade: ${cascade[*]}"
    for p in "${cascade[@]}"; do
      cp -p /var/cache/pacman/pkg/"$p"-"$(pacman -Q "$p" | cut -d' ' -f2)"-*.pkg.tar.zst "$dir/pkgs/" 2> /dev/null ||
        echo "$p" >> "$dir/not-cached.txt"
    done
    printf '%s\n' "${cascade[@]}" > "$dir/removed.txt"
    pacman -Rs --noconfirm "${present[@]}"
  else
    say "  [dry-run] then: pacman -Rs ${present[*]} (refused if the cascade reaches a pinned package)"
  fi

  if ((APPLY)); then
    local s ok=1
    for s in /usr/share/wayland-sessions/*.desktop; do
      [[ "${s##*/}" == lilith-mugen.desktop ]] && continue
      pacman -Qqo "$s" > /dev/null 2>&1 && { say "  still owned: $s"; ok=0; continue; }
      mv -- "$s" "$dir/sessions/unowned-${s##*/}" && say "  moved unowned session $s"
    done
    cmp -s /etc/pam.d/mugen-lock "$dir/mugen-lock.pam" || { say "  WARNING: /etc/pam.d/mugen-lock changed"; ok=0; }
    for p in xorg-xwayland hypridle hyprpolkitagent xdg-desktop-portal-wlr quickshell; do
      pacman -Qq "$p" > /dev/null 2>&1 || { say "  WARNING: $p missing"; ok=0; }
    done
    ((ok)) && say "  verified: LitMugen is the only session; PAM, Xwayland, idle, polkit and portals intact"
    say "undo: sudo $0 rollback-system $dir --apply"
  fi
}

rollback_system() {
  local dir=${1:?rollback-system needs the backup directory}
  ((EUID == 0)) || die "run with sudo"
  [[ -f "$dir/packages.before" ]] || die "not a system backup: $dir"
  [[ ! -s "$dir/not-cached.txt" ]] || say "  not cached, pacman -S them: $(tr '\n' ' ' < "$dir/not-cached.txt")"
  compgen -G "$dir/pkgs/*.pkg.tar.zst" > /dev/null &&
    act "reinstall the saved packages" bash -c 'pacman -U --noconfirm "$1"/pkgs/*.pkg.tar.zst' _ "$dir"
  [[ -s "$dir/removed.txt" ]] &&
    act "restore dependency install reasons" bash -c 'grep -vxFf "$1/explicit.before" "$1/removed.txt" | xargs -r pacman -D --asdeps' _ "$dir"
  [[ -s "$dir/promoted.txt" ]] && act "restore promoted packages to dependencies" bash -c 'xargs -r pacman -D --asdeps < "$1/promoted.txt"' _ "$dir"
  local s
  for s in "$dir"/sessions/*.desktop; do
    local name=${s##*/}; name=${name#unowned-}
    [[ -e "/usr/share/wayland-sessions/$name" ]] || act "restore session $name" install -m644 "$s" "/usr/share/wayland-sessions/$name"
  done
}

cmd=${1:-}; shift || true
args=()
for a in "$@"; do
  case "$a" in
    --apply) APPLY=1 ;;
    *) args+=("$a") ;;
  esac
done
case "$cmd" in
  user) user_phase ;;
  system) system_phase "${args[@]}" ;;
  rollback-user) rollback_user "${args[@]}" ;;
  rollback-system) rollback_system "${args[@]}" ;;
  *) sed -n '2,22p' "$0" >&2; exit 2 ;;
esac
