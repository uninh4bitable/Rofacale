#!/usr/bin/env bash
# Read-only health check of the installed desktop and of this dev environment.
# Never repairs anything. Usage: ./doctor.sh [--quick]
#   --quick  skip the privacy scan
set -uo pipefail
REPO=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
source "$REPO/lib/dotfiles.sh"
source "$REPO/lib/hw.sh"
QUICK=0; [[ "${1:-}" == --quick ]] && QUICK=1
cd "$REPO" || exit 1

FAILS=0 WARNS=0
ok() { printf '%sOK  %s %-11s %s\n' "$DF_C_G" "$DF_C_0" "$1" "$2"; }
wn() { printf '%sWARN%s %-11s %s\n' "$DF_C_Y" "$DF_C_0" "$1" "$2"; WARNS=$((WARNS + 1)); }
bd() { printf '%sFAIL%s %-11s %s\n' "$DF_C_R" "$DF_C_0" "$1" "$2"; FAILS=$((FAILS + 1)); }
info() { printf '%sINFO%s %-11s %s\n' "$DF_C_D" "$DF_C_0" "$1" "$2"; }

# ---- packages
missing_req=() missing_opt=()
while IFS=$'\t' read -r p src grp _; do
  [[ -z "$p" || "$p" == \#* || "$src" == git ]] && continue
  pacman -T "$p" > /dev/null 2>&1 && continue
  if [[ "$grp" == required ]]; then missing_req+=("$p"); else missing_opt+=("$p(${grp#optional:})"); fi
done < packages/packages.tsv
((${#missing_req[@]})) && bd packages "missing required: ${missing_req[*]}" || ok packages "all required packages present"
((${#missing_opt[@]})) && info packages "optional not installed: ${missing_opt[*]}"
[[ -d "$HOME/.oh-my-zsh" ]] || wn zsh "~/.oh-my-zsh missing (.zshrc sources it)"

# ---- deployment drift
plan=$("$REPO/deploy.sh" --dry-run 2>&1); rc=$?
summary=$(grep -o 'plan: .*' <<< "$plan" | sed 's/\x1b\[[0-9;]*m//g')
if ((rc == 2)); then bd deploy "${summary} — run ./deploy.sh --diff"
elif grep -qE 'UPDATE=|CREATE=' <<< "$summary"; then wn deploy "repo has undeployed changes: ${summary#plan: }"
elif grep -q 'LIVE_CHANGED=' <<< "$summary"; then wn deploy "installed files edited in place: ${summary#plan: } (./sync.sh)"
elif ((rc == 0)); then ok deploy "${summary#plan: }"
else bd deploy "planning failed: $(tail -1 <<< "$plan")"; fi
[[ -f "$DF_STATE_FILE" ]] || info deploy "no sync state yet ($(df_pretty "$DF_STATE_FILE")); first deploy will create it"

# ---- links and permissions of installed files
qs="$DF_CONFIG/quickshell/mugen-shell"
if [[ -L "$qs" && ! -e "$qs" ]]; then bd quickshell "$(df_pretty "$qs") is a dangling symlink"
elif [[ -L "$qs" ]]; then info quickshell "$(df_pretty "$qs") -> $(df_pretty "$(realpath "$qs")") (deploy writes through it)"
elif [[ -d "$qs" ]]; then ok quickshell "config directory present"
else bd quickshell "$(df_pretty "$qs") missing"; fi
broken=$(find "$DF_CONFIG/lilith" "$DF_CONFIG/systemd/user" "$DF_CONFIG/kitty" -xtype l 2> /dev/null | head -3)
[[ -z "$broken" ]] && ok symlinks "no broken links in lilith/systemd/kitty" || bd symlinks "broken: $broken"
nonexec=0
if [[ -d "$qs/scripts" ]]; then
  while IFS= read -r -d '' f; do
    rel=${f#"$REPO/config/quickshell/mugen-shell/"}
    [[ -x "$f" && -f "$qs/$rel" && ! -x "$qs/$rel" ]] && nonexec=$((nonexec + 1))
  done < <(find "$REPO/config/quickshell/mugen-shell/scripts" -type f -print0)
fi
((nonexec)) && bd perms "$nonexec installed script(s) lost their exec bit" || ok perms "installed scripts keep exec bits"

# ---- runtime: Lilith, Quickshell, Qt
prefix="${LILITH_PREFIX:-$HOME/.local/opt/lilith}"
[[ -x "$prefix/bin/lilith" ]] && ok lilith "compositor installed" || bd lilith "missing compositor (scripts/lilith/build.sh all)"
[[ -x "$HOME/.local/bin/lilithctl" ]] || bd lilith "missing lilithctl (make native-install APPLY=1)"
bin_dir=${XDG_BIN_HOME:-$HOME/.local/bin}
if grep -qs '"mugen-audio"' "$qs/components/managers/AudioManager.qml"; then
  [[ -x "$bin_dir/mugen-audio" ]] || bd audio "missing mugen-audio (make native-install APPLY=1)"
fi
if grep -qs '"mugen-caffeine",' "$qs/components/managers/IdleInhibitorManager.qml"; then
  [[ -x "$bin_dir/mugen-caffeine" ]] || wn caffeine "missing mugen-caffeine, using Qt fallback"
fi
[[ -x "$HOME/.local/bin/mugen-idle" ]] || bd idle "mugen-idle missing, check lock and suspend before use"
if command -v quickshell > /dev/null; then
  qv=$(quickshell --version 2> /dev/null | awk '{print $2; exit}')
  qtv=$(pacman -Q qt6-declarative 2> /dev/null | awk '{print $2}')
  [[ -f /usr/lib/qt6/qml/Mugen/Audio/qmldir ]] && ok quickshell "quickshell $qv, qt6-declarative $qtv, Mugen.Audio module present" \
    || bd quickshell "Mugen.Audio QML module missing (mugen-audio package)"
  pgrep -x quickshell > /dev/null || pgrep -f 'quickshell -c mugen-shell' > /dev/null || info quickshell "not running in this session"
else bd quickshell "not installed"; fi
ai_state=$(systemctl --user is-enabled mugen-ai.service 2>/dev/null || true)
case "$ai_state" in
  enabled*|linked*) wn services "mugen-ai.service still starts at login (./deploy.sh --activate-lilith)" ;;
esac
systemctl --user is-active --quiet mugen-ai.service 2>/dev/null && wn services "mugen-ai.service is still running"
if [[ -n ${LILITH_SOCKET:-} ]] && ! systemctl --user is-active --quiet mugen-idle.service; then
  wn idle "mugen-idle.service is inactive, check the lock and sleep hooks"
fi
for u in mugen-shell.service mugen-event-notifier.timer mugen-display.service; do
  st=$(systemctl --user is-enabled "$u" 2> /dev/null || true)
  case "$st" in enabled | static | linked) ;; *) wn services "$u is ${st:-unknown}" ;; esac
done
systemctl is-active power-profiles-daemon > /dev/null 2>&1 || wn services "power-profiles-daemon inactive (Power Profiles panel)"
if [[ -x "$HOME/.local/bin/mugen-display" ]]; then
  ctm=$("$HOME/.local/bin/mugen-display" status 2> /dev/null | grep -o '"ctm":"[a-z]*"' | cut -d'"' -f4 || true)
  case "$ctm" in
    active) ok display "mugen-display: hardware colour transform active" ;;
    "") info display "mugen-display not running in this session" ;;
    *) wn display "mugen-display: hardware colour transform $ctm (mugen-display retry)" ;;
  esac
else bd display "mugen-display not installed (make native-install APPLY=1)"; fi

# ---- drivers / kernel
HW=$(hw_report)
hw() { sed -n "s/^$1=//p" <<< "$HW"; }
info hardware "$(hw form_factor), gpu=$(hw gpu_topology), cpu=$(hw cpu_vendor), kernel=$(hw kernel)"
if [[ "$(hw gpu_nvidia)" != 0 ]]; then
  case "$(hw nvidia_action)" in
    keep) ok nvidia "module $(hw nvidia_loaded) matches userspace ($(hw nvidia_family), open modules supported)" ;;
    review) bd nvidia "module $(hw nvidia_loaded) vs userspace $(hw nvidia_userspace): reboot pending or broken install" ;;
    *) wn nvidia "no NVIDIA driver in use (recommended: $(hw nvidia_module_pkg))" ;;
  esac
  dkms_out=$(command -v dkms > /dev/null && dkms status 2> /dev/null | grep nvidia || true)
  if [[ -n "$dkms_out" ]]; then
    grep -qF -- "$(uname -r)" <<< "$dkms_out" && ok dkms "nvidia built for $(uname -r)" || bd dkms "nvidia DKMS module not built for running kernel $(uname -r)"
    kern_pkg=$(pacman -Qqo "/usr/lib/modules/$(uname -r)/vmlinuz" 2> /dev/null)
    [[ -n "$kern_pkg" ]] && { pacman -Qq "$kern_pkg-headers" > /dev/null 2>&1 && ok headers "$kern_pkg-headers installed" || bd headers "$kern_pkg-headers missing (DKMS cannot rebuild)"; }
  fi
  if grep -qs '^LIBVA_DRIVER_NAME=nvidia' "$DF_CONFIG/lilith/session.local" && [[ ! -e /usr/lib/dri/nvidia_drv_video.so ]]; then
    wn vaapi "LIBVA_DRIVER_NAME=nvidia but nvidia_drv_video.so is absent (package libva-nvidia-driver): VA-API decode falls back or fails"
  fi
fi

# ---- dev environment: graphify, rtk, agents
if command -v graphify > /dev/null; then
  gv=$(graphify --version 2> /dev/null | awk '{print $2}')
  if [[ -f graphify-out/graph.json ]]; then
    newer=$(git ls-files -z 2> /dev/null | xargs -0 -I{} find {} -newer graphify-out/graph.json -print 2> /dev/null | grep -vE '\.(png|svg|jpg|qsb|otf|ttf)$' | wc -l)
    ((newer)) && wn graphify "$gv; $newer tracked file(s) changed since the graph was built (make graph-update)" || ok graphify "$gv; graph up to date"
  else wn graphify "$gv; no graph yet (make graph)"; fi
else wn graphify "not installed (uv tool install graphifyy)"; fi
command -v rtk > /dev/null && ok rtk "$(rtk --version 2> /dev/null)" || info rtk "not installed (optional)"
for a in claude codex; do command -v "$a" > /dev/null && ok agent "$a available" || info agent "$a not installed"; done
[[ -f AGENTS.md && -f CLAUDE.md ]] && ok agent-docs "AGENTS.md + CLAUDE.md present" || bd agent-docs "AGENTS.md or CLAUDE.md missing"
grep -qs 'graphify hook-guard' "$HOME/.claude/settings.json" && info hooks "Claude Code: graphify hook-guard (global)"
grep -qs 'rtk hook claude' "$HOME/.claude/settings.json" && info hooks "Claude Code: rtk hook (global)"
grep -qs 'rtk hook codex' "$HOME/.codex/hooks.json" && info hooks "Codex: rtk hook (global)"

# ---- repo hygiene
if ((!QUICK)); then
  mapfile -d '' FILES < <(git ls-files -z -co --exclude-standard 2> /dev/null)
  hits=$(df_privacy_scan "${FILES[@]}" 2> /dev/null | grep -vE '^(lib/dotfiles\.sh|tests/)' | wc -l)
  ((hits)) && bd privacy "$hits possible private value(s) in publishable files (scripts/validate.sh shows where)" || ok privacy "publishable files clean"
fi
if [[ -d "$DF_BACKUPS" ]]; then
  nb=$(find "$DF_BACKUPS" -mindepth 1 -maxdepth 1 -type d | wc -l)
  inc=$(grep -L '^complete=1' "$DF_BACKUPS"/*/meta 2> /dev/null | wc -l)
  sz=$(du -sh "$DF_BACKUPS" 2> /dev/null | cut -f1)
  ((inc)) && wn backups "$nb backup(s), $sz, $inc incomplete (interrupted operation: ./rollback.sh --list)" || ok backups "$nb backup(s), $sz"
else info backups "none yet"; fi

echo "---"
printf 'doctor: %d fail, %d warn\n' "$FAILS" "$WARNS"
((FAILS == 0))
