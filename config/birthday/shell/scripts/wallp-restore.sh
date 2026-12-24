#!/usr/bin/env bash
# Shows the background the settings ask for: Real Wall, or the current wallpaper. Run at login
# (startup.sh) and by the shell when Real Wall is switched (native/birthday-shell/src/desk.rs).
set -euo pipefail

WALLP_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/birthday/wallp"
mkdir -p "$WALLP_DIR"
CURRENT_WALLPAPER_FILE="$WALLP_DIR/current_wallpaper_path.txt"
source "$(dirname "${BASH_SOURCE[0]}")/wallpaper-opts.sh"

is_video() { case "${1,,}" in *.mp4|*.webm|*.mkv|*.gif) return 0;; *) return 1;; esac; }

# A service restart kills the shell's whole cgroup, so the daemons get a scope of their own.
spawn_daemon() {
  setsid nohup systemd-run --user --scope --quiet -- "$@" >/dev/null 2>&1 &
}

stop_video() {
  # Substring pkill: Nix wraps this daemon and truncates comm, so -x misses.
  pkill mpvpaper >/dev/null 2>&1 || true
  # Spawning before the old process is gone races its socket unlink and flashes black.
  for _ in {1..10}; do
    pgrep mpvpaper >/dev/null 2>&1 || break
    sleep 0.1
  done
}

REAL_WALL=0
if real_wall_on; then
  REAL_WALL=1
  stop_video
else
  # Last, so Lilith goes straight from Real Wall to a picture it has been told about.
  trap 'lilithctl realwall off >/dev/null 2>&1 || true' EXIT
fi

[[ -f "$CURRENT_WALLPAPER_FILE" ]] || exit 0

TARGET="$(cat "$CURRENT_WALLPAPER_FILE" 2>/dev/null | tr -d '\n')"
[[ -n "${TARGET:-}" && -e "$TARGET" ]] || exit 0

if (( ! REAL_WALL )); then
  stop_video
  if is_video "$TARGET"; then
    lilithctl wallpaper none >/dev/null 2>&1 || true
    start_video "$TARGET"
  else
    lilith_show_still "$TARGET"
  fi
fi

[[ -f "$WALLP_DIR/shell-palette" ]] && exit 0
palette_image="$TARGET"
if is_video "$TARGET" && [[ -s "$WALLP_DIR/current_wallpaper_thumb.png" ]]; then
  palette_image="$WALLP_DIR/current_wallpaper_thumb.png"
fi
python3 "$(dirname "$0")/wallpaper-palette.py" "$palette_image" "$WALLP_DIR/shell-palette"
