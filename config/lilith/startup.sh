#!/usr/bin/env bash
# Run by Lilith (-s) once WAYLAND_DISPLAY and LILITH_SOCKET exist. Starts what the Hyprland session
# starts (the hyprland.start hook of mugen-shell.lua), minus what Lilith has no use for: no blur
# boot, no portal-hyprland. Its stdin is the compositor's status pipe; the shell uses the socket.
set -uo pipefail

cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
shell="$cfg/quickshell/mugen-shell"

# Lilith kills this script when it exits: that is the moment to end the session's units.
# LILITH_SOCKET and the Mesa-only EGL list (session.sh) are dropped from the user manager so a
# later Hyprland session never sees them.
cleanup() {
  systemctl --user stop graphical-session.target
  systemctl --user unset-environment LILITH_SOCKET __EGL_VENDOR_LIBRARY_FILENAMES
  exit 0
}
trap cleanup TERM INT HUP

# The user manager outlives sessions: drop the previous Hyprland session's address first.
systemctl --user unset-environment HYPRLAND_INSTANCE_SIGNATURE HYPRLAND_CMD HYPR_CONFIG_LUA
dbus-update-activation-environment --systemd WAYLAND_DISPLAY DISPLAY XDG_CURRENT_DESKTOP \
  XDG_SESSION_TYPE XDG_SESSION_DESKTOP LILITH_SOCKET LILITH_PALETTE PATH TERMINFO_DIRS \
  QT_QPA_PLATFORM QT_QPA_PLATFORMTHEME GDK_BACKEND MOZ_ENABLE_WAYLAND ELECTRON_OZONE_PLATFORM_HINT
# Services (polkit agent, portals) must follow the compositor's EGL choice, or they wake the dGPU.
if [[ -n "${__EGL_VENDOR_LIBRARY_FILENAMES:-}" ]]; then
  dbus-update-activation-environment --systemd __EGL_VENDOR_LIBRARY_FILENAMES
else
  systemctl --user unset-environment __EGL_VENDOR_LIBRARY_FILENAMES
fi

# Same order as the Hyprland hook: a bar stuck at its start limit is reset, then the session
# target pulls graphical-session.target (which refuses a manual start) and its units.
systemctl --user reset-failed mugen-shell.service
systemctl --user try-restart mugen-shell.service
systemctl --user start mugen-shell-session.target
systemctl --user is-enabled --quiet mugen-shell.service && systemctl --user start mugen-shell.service

(sleep 1; exec "$shell/scripts/wallp-restore.sh") &
"$shell/scripts/yura-window.sh" >/dev/null 2>&1 &
[[ -x "$cfg/hypr/scripts/hypridle-auto-start.sh" ]] && "$cfg/hypr/scripts/hypridle-auto-start.sh" &
wl-paste --type text --watch cliphist store &
wl-paste --type image --watch cliphist store &
systemctl --user start hyprpolkitagent
command -v fcitx5 >/dev/null && fcitx5 -d --replace >/dev/null 2>&1
command -v thunar >/dev/null && thunar --daemon >/dev/null 2>&1 &

# Drain the status pipe until the compositor goes away (EOF), then clean up.
cat >/dev/null
cleanup
