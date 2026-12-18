#!/usr/bin/env bash
# Installer for Arch Linux (and derivatives with the official repos).
# Safe to re-run: every step checks what is already there. Run as your normal user;
# sudo is requested only for pacman and system services, each after a preview.
set -euo pipefail
REPO=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
source "$REPO/lib/dotfiles.sh"
source "$REPO/lib/hw.sh"
source "$REPO/upstream.env"

usage() {
  cat << 'EOF'
Usage: ./install.sh [options]

  --dry-run          print every step and command, change nothing
  --dotfiles-only    only deploy configuration files (no packages, drivers, services)
  --no-drivers       never touch GPU drivers / microcode
  --no-aur           skip AUR packages (they are listed as pending instead)
  --with LIST        add optional package groups, comma-separated:
                     apps, gaming, shell-extras, files, input-method, dev  (or "all")
  -c, --component N  deploy only this component (repeatable)
  --yes              answer yes to routine prompts (privileged steps still ask)
  -h, --help         this help

Steps: preflight -> hardware -> packages -> upstream -> drivers -> dotfiles -> services -> checks
EOF
}

DRY=0 DOTONLY=0 NODRV=0 NOAUR=0 YES=0
WITH=() COMPONENTS=()
while (($#)); do
  case "$1" in
    --dry-run) DRY=1 ;;
    --dotfiles-only) DOTONLY=1 ;;
    --no-drivers) NODRV=1 ;;
    --no-aur) NOAUR=1 ;;
    --with) IFS=, read -ra add <<< "${2:-}"; WITH+=("${add[@]}"); shift ;;
    --with=*) IFS=, read -ra add <<< "${1#*=}"; WITH+=("${add[@]}") ;;
    -c | --component) COMPONENTS+=("${2:?}"); shift ;;
    --yes) YES=1 ;;
    -h | --help) usage; exit 0 ;;
    *) usage >&2; df_die "unknown argument: $1" ;;
  esac
  shift
done
[[ " ${WITH[*]} " == *" all "* ]] && WITH=(apps gaming shell-extras files input-method dev)

DONE=() PENDING=() SKIPPED=()
note_done() { DONE+=("$*"); }
note_pending() { PENDING+=("$*"); }
note_skip() { SKIPPED+=("$*"); }
LOG_STEPS="$DF_STATE/install.log"
step() { df_info "[$1] $2"; ((DRY)) || { mkdir -p "$DF_STATE"; printf '%s\t%s\t%s\n' "$(date -Is)" "$1" "$2" >> "$LOG_STEPS"; }; }

# yes/no prompt. Routine prompts honour --yes; privileged ones always need a human at a TTY.
ask() { # kind(routine|privileged) question
  local kind=$1 q=$2 a
  if ((DRY)); then df_say "  [dry-run] would ask: $q"; return 1; fi
  [[ "$kind" == routine ]] && ((YES)) && return 0
  if [[ ! -t 0 ]]; then df_warn "no terminal to confirm: $q (skipped)"; return 1; fi
  read -r -p "$q [y/N] " a
  [[ "$a" =~ ^[Yy]([Ee][Ss])?$ ]]
}
show_cmd() { printf '  $'; printf ' %q' "$@"; printf '\n'; }
run() { show_cmd "$@"; ((DRY)) || "$@"; }
run_root() { # privileged: preview, confirm, then sudo
  local why=$1; shift
  show_cmd sudo "$@"
  if ask privileged "Run this as root ($why)?"; then sudo "$@"; return $?; fi
  note_pending "root: $why -> sudo $*"
  return 1
}

# ------------------------------------------------------------- 1 preflight
step 1 preflight
[[ $EUID -ne 0 ]] || df_die "run as your normal user, not root (makepkg refuses root; sudo is used per step)"
[[ -r /etc/os-release ]] || df_die "/etc/os-release missing: not an Arch-based system"
os_id=$(. /etc/os-release; echo "${ID:-} ${ID_LIKE:-}")
[[ " $os_id " == *" arch "* ]] || df_die "unsupported distribution ($os_id): Arch Linux or an Arch derivative is required"
command -v pacman > /dev/null || df_die "pacman not found"
((BASH_VERSINFO[0] >= 5)) || df_die "bash >= 5 required"
for c in git sha256sum realpath find awk sed; do command -v "$c" > /dev/null || df_die "missing command: $c"; done
df_say "  system: $os_id, user ok, HOME=$(df_pretty "$HOME")"

# ------------------------------------------------------------- 2 hardware
step 2 hardware
HW=$(hw_report)
sed 's/^/  /' <<< "$HW"
((DRY)) || { mkdir -p "$DF_STATE"; printf '%s\n' "$HW" > "$DF_STATE/hardware.env"; }
hw() { sed -n "s/^$1=//p" <<< "$HW"; }

# ------------------------------------------------------------- 3 packages
want_group() { local g=$1 w; [[ "$g" == required ]] && return 0; for w in "${WITH[@]}"; do [[ "$g" == "optional:$w" ]] && return 0; done; return 1; }
pkgs_of() { # source -> wanted package names
  awk -F'\t' -v s="$1" '!/^#/ && NF>=3 && $2==s {print $1"\t"$3}' "$REPO/packages/packages.tsv" |
    while IFS=$'\t' read -r p g; do want_group "$g" && echo "$p"; done
}
missing_of() { local p; for p in "$@"; do pacman -T "$p" > /dev/null 2>&1 || echo "$p"; done; }

# The upstream split package pulls in Hyprland, its portal and config writer, and a login
# wrapper that enables the AI server. Keep its PAM file, data and user units only.
build_lilith_packages() (
  cd "$src/arch/mugen-shell" || return 1
  git diff --quiet HEAD -- ../.. || df_die "upstream checkout has local changes"
  [[ $(sha256sum < PKGBUILD | cut -d' ' -f1) == 328c75557c4df45bcbb3130849a490739cc3037b703ca65c113d2878cc7d0ca4 ]] ||
    df_die "upstream PKGBUILD changed, review the Lilith dependency filter"
  recipe=$(mktemp PKGBUILD.lilith.XXXXXX) || return 1
  trap 'rm -f -- "$recipe"' EXIT
  sed -e "s/'hyprland>=0.56' //; s/ 'awww'//; /'xdg-desktop-portal-hyprland'/d; /'hyprland: hyprctl/d" \
      -e '/install .*system\/bin\/mugen-shell-session/d' \
      -e '/install .*system\/bin\/mugen-shell-sync/d' \
      -e 's/for d in hypr matugen cava kitty fastfetch/for d in matugen cava kitty fastfetch/' \
      -e 's/^pkgrel=1$/pkgrel=1.1/' \
      -e '/install .*system\/wayland-sessions\/mugen-shell.desktop/,+1d' \
      PKGBUILD > "$recipe" || return 1
  diff -u PKGBUILD "$recipe" || [[ $? == 1 ]] || return 1
  run env PKGDEST="$dest" makepkg -p "$recipe" -f --needed
)

if ((DOTONLY)); then
  note_skip "packages, upstream build, drivers, services (--dotfiles-only)"
else
  step 3 packages
  mapfile -t repo_missing < <(missing_of $(pkgs_of repo))
  if ((${#repo_missing[@]})); then
    df_say "  missing from official repos (${#repo_missing[@]}): ${repo_missing[*]}"
    df_say "  Arch does not support partial upgrades, so this runs a full system upgrade together with the install."
    if run_root "install ${#repo_missing[@]} official packages with a full upgrade" pacman -Syu --needed "${repo_missing[@]}"; then
      note_done "installed official packages: ${repo_missing[*]}"
    fi
  else
    df_say "  official packages: all present"
  fi

  mapfile -t aur_missing < <(missing_of $(pkgs_of aur))
  if ((${#aur_missing[@]})); then
    helper=''
    for h in paru yay; do command -v "$h" > /dev/null && { helper=$h; break; }; done
    df_say "  missing from the AUR (${#aur_missing[@]}): ${aur_missing[*]}"
    if ((NOAUR)); then note_pending "AUR (--no-aur): ${aur_missing[*]}"
    elif [[ -z "$helper" ]]; then
      note_pending "AUR packages need a helper (paru or yay) or a manual makepkg: ${aur_missing[*]} — see docs/INSTALLATION.md"
    else
      df_say "  $helper shows each PKGBUILD for review; it builds as your user and asks for sudo itself."
      if ask routine "Build and install them with $helper?"; then
        run "$helper" -S --needed "${aur_missing[@]}" && note_done "AUR: ${aur_missing[*]}" || note_pending "AUR install failed: ${aur_missing[*]}"
      else note_pending "AUR: ${aur_missing[*]}"; fi
    fi
  else
    df_say "  AUR packages: all present"
  fi

  if [[ " $(pkgs_of git | tr '\n' ' ') " == *" oh-my-zsh "* && ! -d "$HOME/.oh-my-zsh" ]]; then
    df_say "  Oh My Zsh is cloned with git (its curl|sh installer is not used)."
    if ask routine "Clone Oh My Zsh into ~/.oh-my-zsh?"; then
      run git clone --depth 1 https://github.com/ohmyzsh/ohmyzsh.git "$HOME/.oh-my-zsh" && note_done "cloned Oh My Zsh"
    else note_pending "Oh My Zsh not installed (~/.zshrc expects ~/.oh-my-zsh)"; fi
  fi

  # ----------------------------------------------------------- 4 upstream
  step 4 "upstream Mugen Shell packages"
  if pacman -Qq mugen-shell mugen-ai mugen-audio > /dev/null 2>&1; then
    df_say "  mugen-shell, mugen-ai, mugen-audio already installed (kept; rebuild manually to update)"
  else
    src="$DF_CACHE/dotfiles/upstream/mugen-shell"
    df_say "  builds from $MUGEN_UPSTREAM_URL at ${MUGEN_UPSTREAM_COMMIT:0:12} in $(df_pretty "$src")"
    if ask routine "Clone/build the upstream packages (makepkg as you, then pacman -U)?"; then
      if [[ ! -d "$src/.git" ]]; then run git clone "$MUGEN_UPSTREAM_URL" "$src"; fi
      run git -C "$src" fetch --quiet origin
      run git -C "$src" -c advice.detachedHead=false checkout --quiet "$MUGEN_UPSTREAM_COMMIT"
      ((DRY)) || [[ "$(git -C "$src" rev-parse HEAD)" == "$MUGEN_UPSTREAM_COMMIT" ]] || df_die "upstream checkout is not the pinned commit"
      df_say "  review before building: $(df_pretty "$src/arch/mugen-shell/PKGBUILD")"
      dest=$(mktemp -d)
      if build_lilith_packages; then
        run_root "install the freshly built Mugen Shell packages" pacman -U --needed "$dest"/*.pkg.tar.zst && note_done "installed upstream packages"
      else
        note_pending "upstream makepkg failed (see output above)"
      fi
    else note_pending "upstream packages mugen-shell/mugen-ai/mugen-audio not installed"; fi
  fi

  # ----------------------------------------------------------- 5 drivers
  if ((NODRV)); then note_skip "drivers (--no-drivers)"
  else
    step 5 "graphics drivers"
    mapfile -t drv < <(hw_driver_packages "$HW")
    ucode=''; drv_pkgs=()
    for p in "${drv[@]}"; do if [[ "$p" == ucode:* ]]; then ucode=${p#ucode:}; else drv_pkgs+=("$p"); fi; done
    case "$(hw nvidia_action)" in
      keep) df_say "  NVIDIA: working driver $(hw nvidia_loaded) loaded and matching userspace — left untouched" ;;
      review) note_pending "NVIDIA: kernel module ($(hw nvidia_loaded)) and userspace ($(hw nvidia_userspace)) differ — reboot or repair manually; not changed" ;;
      manual) note_pending "NVIDIA $(hw nvidia_family): needs AUR $(hw nvidia_module_pkg) — see docs/HARDWARE.md; not automated" ;;
    esac
    mapfile -t drv_missing < <(missing_of "${drv_pkgs[@]}")
    if ((${#drv_missing[@]})); then
      df_say "  proposed for this hardware: ${drv_missing[*]}"
      [[ " ${drv_missing[*]} " == *dkms* ]] && df_say "  DKMS builds the module for every installed kernel; headers are included above."
      run_root "install graphics drivers (full upgrade)" pacman -Syu --needed "${drv_missing[@]}" && note_done "drivers: ${drv_missing[*]}"
      [[ " ${drv_missing[*]} " == *nvidia* ]] && note_pending "reboot required for the NVIDIA kernel module"
    else
      df_say "  graphics userspace: all present"
    fi
    if [[ -n "$ucode" ]] && ! pacman -T "$ucode" > /dev/null 2>&1; then
      note_pending "microcode $ucode not installed; install it and add it to your bootloader entry (not automated)"
    fi
  fi
fi

# ------------------------------------------------------------- 6 dotfiles
step 6 dotfiles
dargs=(--no-reload)
manifest=$DF_MANIFEST
release=0
if ((!DOTONLY && !${#COMPONENTS[@]})); then
  # Never write through the old shell symlink before preserving the checkout.
  # Activation owns these three paths and has its own rollback ID.
  release=1
  staging=$(mktemp -d)
  manifest="$staging/manifest.tsv"
  trap 'rm -rf -- "$staging"' EXIT
  awk -F'\t' '$1 !~ /^(mugen-shell|mugen-shell-settings)$/ &&
    $2 != "config/lilith/startup.sh"' "$DF_MANIFEST" > "$manifest"
fi
for c in "${COMPONENTS[@]}"; do dargs+=(--component "$c"); done
deploy_files() { DF_MANIFEST="$manifest" "$REPO/deploy.sh" "${dargs[@]}" "$@"; }
rc=0
deploy_files --dry-run || rc=$?
if ((rc == 2)); then
  df_say "  Existing files above differ from this repo. Replacing them keeps a backup."
  if ask routine "Replace them with the repo versions (backed up first)?"; then
    deploy_files --apply --force && note_done "deployed dotfiles (conflicts backed up)"
  else
    note_pending "conflicts found, review with ./deploy.sh --diff"
  fi
elif ((rc == 0)); then
  if ((DRY)); then df_say "  [dry-run] would run: ./deploy.sh --apply --no-reload"
  elif ask routine "Deploy the files above?"; then deploy_files --apply && note_done "deployed dotfiles"
  else note_pending "dotfiles not deployed"; fi
else
  df_die "deploy planning failed"
fi

if ((release)); then
  if ((DRY)) && ! command -v jq >/dev/null; then
    df_say "  [dry-run] would run ./deploy.sh --activate-lilith after installing jq"
  else
    "$REPO/deploy.sh" --activate-lilith
    if ask routine "Activate this shell, migrate settings and mask the AI server for future logins?"; then
      "$REPO/deploy.sh" --activate-lilith --apply
      note_done "activated Lilith shell"
    else note_pending "activate separately with ./deploy.sh --activate-lilith --apply"; fi
  fi
fi

# ------------------------------------------------------------- 7 services
if ((!DOTONLY)); then
  step 7 services
  if [[ -f "$DF_CONFIG/systemd/user/mugen-display.service" ]] || ((DRY)); then
    if command -v cargo > /dev/null; then
      run env MUGEN_NO_RESTART=1 "$REPO/scripts/native.sh" install && note_done "installed native tools"
    else note_pending "native tools missing: install rust, then run make native-install APPLY=1"; fi
  fi
  if ((release)); then
    # Lilith never invokes the upstream login wrapper. Seed only the colour templates
    # (the manifest seeds hypridle.conf). Existing user templates are machine-owned.
    share=/usr/share/mugen-shell
    for file in "$share/matugen/config.toml" "$share"/matugen/templates/*; do
      [[ -f "$file" && "${file##*/}" != hyprland-colors.lua ]] || continue
      target="$DF_CONFIG/${file#"$share/"}"
      [[ ! -e "$target" && ! -L "$target" ]] || continue
      df_safe_target "$target" "$target" || df_die "unsafe seed location"
      if [[ "$file" == "$share/matugen/config.toml" ]]; then
        # Omit the compositor template and its reload hook.
        if ((DRY)); then df_say "  [dry-run] seed matugen/config.toml"
        else
          sed '/^\[templates.hyprland\]/,/^$/d' "$file" > "$manifest.matugen"
          df_atomic_copy "$manifest.matugen" "$target"
          rm -f -- "$manifest.matugen"
        fi
      else run install -Dm644 "$file" "$target"; fi
    done
    for unit in mugen-shell.service mugen-event-notifier.timer mugen-display.service; do
      if ! systemctl --user is-enabled --quiet "$unit" 2>/dev/null; then
        run systemctl --user enable "$unit" && note_done "enabled $unit" || note_pending "enable $unit"
      fi
    done
  fi
  if pacman -Qq power-profiles-daemon > /dev/null 2>&1 && ! systemctl is-enabled power-profiles-daemon > /dev/null 2>&1; then
    run_root "enable power-profiles-daemon (Power Profiles panel)" systemctl enable power-profiles-daemon && note_done "enabled power-profiles-daemon"
  fi
fi

# ------------------------------------------------------------- 8 checks
step 8 checks
if ((DRY)); then df_say "  [dry-run] would run: ./doctor.sh"; else "$REPO/doctor.sh" --quick || note_pending "doctor reported problems (run ./doctor.sh)"; fi

# ------------------------------------------------------------- summary
df_info "summary"
for d in "${DONE[@]}"; do df_say "  done:    $d"; done
for s in "${SKIPPED[@]}"; do df_say "  skipped: $s"; done
for p in "${PENDING[@]}"; do df_say "  ${DF_C_Y}pending:${DF_C_0} $p"; done
((${#DONE[@]} + ${#SKIPPED[@]} + ${#PENDING[@]})) || df_say "  nothing to do — already installed"
df_say "Build the compositor with scripts/lilith/build.sh all, then use the Lilith session (docs/LILITH.md)."
