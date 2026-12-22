#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHELL_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
THUMB_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/mugen-shell/wallp"
mkdir -p "$THUMB_DIR"
source "$SCRIPT_DIR/wallpaper-opts.sh"

DEBUG_LOG="$THUMB_DIR/debug.log"
DEBUG_LOG_MAX_BYTES=1048576

# The log is the only trace a detached run leaves, so it is rotated rather than switched off.
if [[ -f "$DEBUG_LOG" ]] && (( $(wc -c < "$DEBUG_LOG") > DEBUG_LOG_MAX_BYTES )); then
  mv -f "$DEBUG_LOG" "$DEBUG_LOG.1" 2>/dev/null || true
fi

debug_log() {
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$DEBUG_LOG"
}

debug_log "========== NEW EXECUTION =========="
debug_log "Called with: $*"
debug_log "PWD: $PWD"
debug_log "USER: ${USER:-unknown}"
debug_log "WAYLAND_DISPLAY: ${WAYLAND_DISPLAY:-not set}"
debug_log "XDG_RUNTIME_DIR: ${XDG_RUNTIME_DIR:-not set}"
debug_log "PATH: $PATH"

# The shell fires this detached and never sees the exit code, so a rejection must announce itself.
notify_failure() {
  command -v notify-send >/dev/null 2>&1 && notify-send -a mugen-shell "Wallpaper" "$1" >/dev/null 2>&1 || true
}

CURRENT_WALLPAPER_FILE="$THUMB_DIR/current_wallpaper_path.txt"

record_current_wallpaper() {
  local tmp="$CURRENT_WALLPAPER_FILE.$$.tmp"
  printf '%s\n' "$1" > "$tmp" || { rm -f "$tmp"; return 1; }
  mv -f "$tmp" "$CURRENT_WALLPAPER_FILE"
  [[ "${PALETTE_DONE:-}" == 1 ]] && return 0
  python3 "$SCRIPT_DIR/wallpaper-palette.py" "${2:-$1}" "$THUMB_DIR/shell-palette" || debug_log "Palette detection failed"
}

# Crimson detection for a still runs beside matugen and is published as soon as matugen is done, so
# the shell gets the new accent and the palette together: a red wallpaper no longer cross-fades to
# matugen's accent first and then, 0.4 s later, to crimson.
PALETTE_JOB='' PALETTE_TMP=''
palette_start() {
  PALETTE_TMP="$THUMB_DIR/shell-palette.$$.next"
  rm -f "$PALETTE_TMP"
  python3 "$SCRIPT_DIR/wallpaper-palette.py" "$1" "$PALETTE_TMP" &
  PALETTE_JOB=$!
}
palette_publish() {
  [[ -n "$PALETTE_JOB" ]] || return 0
  if wait "$PALETTE_JOB" && [[ -s "$PALETTE_TMP" ]]; then
    # Same rule as wallpaper-palette.py: rewrite only on a change, so the shell's watch stays quiet.
    if cmp -s "$PALETTE_TMP" "$THUMB_DIR/shell-palette"; then rm -f "$PALETTE_TMP"
    else mv -f "$PALETTE_TMP" "$THUMB_DIR/shell-palette"; fi
    PALETTE_DONE=1
  else
    rm -f "$PALETTE_TMP"
    debug_log "Palette detection failed"
  fi
  PALETTE_JOB=''
}

absolute_path() {
  printf '%s' "$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
}

# A named theme (Settings > Appearance > Theme, settings.json appearance.theme) does not follow the
# wallpaper: its palette work (matugen, red detection) is skipped. Choosing Automatic again runs
# `--refresh-palette`, which regenerates the palette of the wallpaper in place.
manual_theme() {
  local settings="${XDG_CONFIG_HOME:-$HOME/.config}/mugen-shell/settings.json"
  [[ -f "$settings" ]] || return 1
  python3 -I -c 'import json, sys
theme = (json.load(open(sys.argv[1])).get("appearance") or {}).get("theme") or "auto"
sys.exit(0 if theme != "auto" else 1)' "$settings" 2>/dev/null
}

REFRESH_PALETTE=0
if [[ "${1:-}" == "--refresh-palette" ]]; then
  REFRESH_PALETTE=1
else
  WALLPAPER="${1:-}"
  [[ -z "$WALLPAPER" ]] && { echo "Usage: $0 <wallpaper-path> | --refresh-palette" >&2; exit 1; }
  [[ ! -f "$WALLPAPER" ]] && {
    echo "File not found: $WALLPAPER" >&2
    notify_failure "File not found: ${WALLPAPER##*/}"
    exit 1
  }
  if real_wall_on; then
    echo "Real Wall is on; turn it off in Settings to use wallpapers" >&2
    notify_failure "Real Wall is on. Turn it off in Settings to use wallpapers."
    exit 1
  fi
  WALLPAPER_ABS="$(absolute_path "$WALLPAPER")"
fi
if [[ $REFRESH_PALETTE -eq 0 ]] && manual_theme; then
  debug_log "Manual theme: palette generation skipped"
  PALETTE_DONE=1
  NO_PALETTE=1
fi

THUMB_FILE="$THUMB_DIR/current_wallpaper_thumb.png"
LOCK="$THUMB_DIR/.wallp.lock"
exec 9>"$LOCK"
if ! flock -n 9; then
  echo "Already running" >&2
  notify_failure "Another wallpaper change is still running"
  exit 1
fi
cleanup() {
  debug_log "Cleanup: releasing lock"
  # An abort between palette_start and palette_publish must not leave the detection's file behind.
  if [[ -n "$PALETTE_JOB" ]]; then wait "$PALETTE_JOB" 2>/dev/null || true; fi
  [[ -n "$PALETTE_TMP" ]] && rm -f "$PALETTE_TMP"
  exec 9>&-
  find "$THUMB_DIR" -name 'wprev.*.png' -mmin +5 -delete 2>/dev/null || true
  debug_log "========== EXECUTION COMPLETED =========="
}
trap cleanup EXIT

# Nix wraps these in scripts, so comm becomes ".mpvpaper-wrapped" and pgrep -x misses them.

is_image() {
  case "${1,,}" in
    *.png|*.jpg|*.jpeg|*.webp) return 0 ;;
    *) return 1 ;;
  esac
}

is_video() {
  case "${1,,}" in
    *.mp4|*.webm|*.mkv|*.gif) return 0 ;;
    *) return 1 ;;
  esac
}

if [[ $REFRESH_PALETTE -eq 0 ]] && ! is_image "$WALLPAPER_ABS" && ! is_video "$WALLPAPER_ABS"; then
  echo "Unsupported file format: $WALLPAPER_ABS" >&2
  notify_failure "Unsupported file format: ${WALLPAPER_ABS##*/}"
  exit 1
fi

run_matugen() {
  local args=(matugen image "$1" --mode dark)
  # matugen >= 4 aborts headless when several source colors qualify
  if matugen image --help 2>/dev/null | grep -q -- '--prefer'; then
    args+=(--prefer saturation)
  fi
  "${args[@]}" 2>&1 || return
  # config.toml is reverted at every login, so a user's own templates live beside it.
  local user_config="${XDG_CONFIG_HOME:-$HOME/.config}/matugen/user.toml"
  if [[ -f "$user_config" ]]; then
    "${args[@]}" --config "$user_config" 2>&1 || true
  fi
}

if [[ $REFRESH_PALETTE -eq 1 ]]; then
  current="$(tr -d '\n' < "$CURRENT_WALLPAPER_FILE" 2>/dev/null || true)"
  source_image="$current"
  # A video's palette comes from its frame strip (current_wallpaper_thumb.png), as on a switch.
  is_video "$current" && source_image="$THUMB_FILE"
  [[ -n "$current" && -s "$source_image" ]] || { debug_log "Refresh: no wallpaper image"; exit 0; }
  debug_log "Refreshing palette from $source_image"
  palette_start "$source_image"
  if command -v matugen >/dev/null 2>&1; then
    run_matugen "$source_image" >> "$DEBUG_LOG" 2>&1 || debug_log "matugen: FAILED"
  fi
  palette_publish
  exit 0
fi

# A service restart kills the shell's whole cgroup, so the daemons get a scope of their own.
spawn_daemon() {
  setsid nohup systemd-run --user --scope --quiet -- "$@" 9>&- &
}

show_bridge_frame() {
  lilith_show_still "$1" || debug_log "Bridge frame unavailable"
}

mpv_ipc_send() {
  local payload="$1"
  if command -v socat >/dev/null 2>&1; then
    printf '%s\n' "$payload" | socat - UNIX-CONNECT:"$MPV_SOCKET" 2>/dev/null
  elif command -v nc >/dev/null 2>&1; then
    printf '%s\n' "$payload" | nc -U "$MPV_SOCKET" 2>/dev/null
  else
    return 1
  fi
}

stop_mpvpaper() {
  if [[ -S "$MPV_SOCKET" ]]; then
    mpv_ipc_send '{"command":["quit"]}' >/dev/null 2>&1 || true
    sleep 0.2
  fi

  if pgrep mpvpaper >/dev/null 2>&1; then
    pkill mpvpaper 2>/dev/null || true
    for _ in {1..10}; do
      pgrep mpvpaper >/dev/null 2>&1 || break
      sleep 0.1
    done
  fi

  if pgrep mpvpaper >/dev/null 2>&1; then
    pkill -9 mpvpaper 2>/dev/null || true
  fi

  [[ -S "$MPV_SOCKET" ]] && rm -f "$MPV_SOCKET" || true
}

freeze_and_shot_current_frame() {
  [[ -S "$MPV_SOCKET" ]] || return 1

  mpv_ipc_send '{"command":["set_property","pause",true]}' >/dev/null 2>&1 || true

  local out
  out="$(mktemp "$THUMB_DIR/wprev.XXXXXX.png")"
  mpv_ipc_send "{\"command\":[\"screenshot-to-file\",\"${out}\",\"video\"]}" >/dev/null 2>&1 || true

  for _ in {1..40}; do
    [[ -s "$out" ]] && { printf '%s' "$out"; return 0; }
    sleep 0.01
  done

  return 1
}

grab_current_video_frame_via_ipc() {
  [[ -S "$MPV_SOCKET" ]] || return 1
  command -v ffmpeg >/dev/null 2>&1 || return 1

  local json path curtime tries=0 out

  json="$(mpv_ipc_send '{"command":["get_property","path"]}')" || true
  path="$(printf '%s' "$json" | sed -n 's/.*"data"\s*:\s*"\([^"]\+\)".*/\1/p')" || true
  [[ -n "${path:-}" && -f "$path" ]] || return 1

  while :; do
    json="$(mpv_ipc_send '{"command":["get_property","time-pos"]}')" || true
    curtime="$(printf '%s' "$json" | sed -n 's/.*"data"\s*:\s*\([0-9]\+\(\.[0-9]\+\)\?\).*/\1/p')" || true
    [[ -n "${curtime:-}" ]] && break
    ((tries++>=2)) && curtime=0 && break
    sleep 0.02
  done

  out="$(mktemp "$THUMB_DIR/wprev.XXXXXX.png")"
  ffmpeg -nostdin -y -v error -i "$path" -ss "$curtime" \
    -frames:v 1 -update 1 \
    "$out" >/dev/null 2>&1 || return 1

  [[ -s "$out" ]] || return 1
  printf '%s' "$out"
}

# Hold the last video frame on the canvas until the new wallpaper is ready.
if pgrep mpvpaper >/dev/null 2>&1; then
  echo "Capturing current video frame for smooth transition..."

  prev_png="$(freeze_and_shot_current_frame 2>/dev/null || true)"
  [[ -z "${prev_png:-}" ]] && prev_png="$(grab_current_video_frame_via_ipc 2>/dev/null || true)"

  if [[ -n "${prev_png:-}" && -s "$prev_png" ]]; then
    show_bridge_frame "$prev_png"
    rm -f "$prev_png"
  fi

  stop_mpvpaper
fi

if is_image "$WALLPAPER_ABS"; then
  echo "Setting image wallpaper: $WALLPAPER_ABS"
  debug_log "Setting image wallpaper: $WALLPAPER_ABS"

  [[ -z "${NO_PALETTE:-}" ]] && palette_start "$WALLPAPER_ABS"
  if [[ -z "${NO_PALETTE:-}" ]] && command -v matugen >/dev/null 2>&1; then
    echo "Generating color palette with matugen..."
    debug_log "Running matugen..."
    if matugen_output=$(run_matugen "$WALLPAPER_ABS"); then
      echo "$matugen_output" >> "$DEBUG_LOG"
      echo "Color palette generated successfully"
      debug_log "matugen: success"
    else
      matugen_rc=$?
      echo "$matugen_output" >> "$DEBUG_LOG"
      echo "matugen failed with exit code $matugen_rc"
      debug_log "matugen: FAILED"
    fi
  fi
  palette_publish

  if ! lilith_show_still "$WALLPAPER_ABS"; then
    notify_failure "Could not set ${WALLPAPER_ABS##*/} as the wallpaper"
    exit 1
  fi

  record_current_wallpaper "$WALLPAPER_ABS"
  echo "Image wallpaper set successfully"
  debug_log "Image wallpaper set successfully"

elif is_video "$WALLPAPER_ABS"; then
  # The palette of a video comes from five frames spread over its length, side by side: the first
  # frame alone is often a fade-in or a title card. Input seeking lands on keyframes, so this
  # decodes five frames, not the video. The thumb is only ever read as a palette source.
  representative_frames() {
    local video=$1 out=$2 dur i t chains="" labels=""
    local -a inputs=()
    dur=$(ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "$video" 2>/dev/null) || return 1
    [[ "$dur" =~ ^[0-9]+(\.[0-9]+)?$ ]] || return 1
    for i in 0 1 2 3 4; do
      t=$(awk -v d="$dur" -v i="$i" 'BEGIN { printf "%.3f", d * (0.1 + 0.2 * i) }')
      inputs+=(-ss "$t" -i "$video")
      chains+="[$i:v]scale=384:216:force_original_aspect_ratio=decrease,pad=384:216:(ow-iw)/2:(oh-ih)/2,setsar=1[f$i];"
      labels+="[f$i]"
    done
    ffmpeg -nostdin -y -v error "${inputs[@]}" -filter_complex "${chains}${labels}hstack=inputs=5" \
      -frames:v 1 -compression_level 1 -update 1 "$out" >/dev/null 2>&1
  }

  echo "Setting video wallpaper: $WALLPAPER_ABS"
  debug_log "Setting video wallpaper: $WALLPAPER_ABS"

  FIRST_FRAME="$THUMB_DIR/video-first.png"
  rm -f "$FIRST_FRAME" "$THUMB_FILE"
  if command -v ffmpeg >/dev/null 2>&1; then
    # In parallel with the first frame below, which takes as long, so the switch is not delayed.
    representative_frames "$WALLPAPER_ABS" "$THUMB_DIR/palette-frames.png" &
    frames_job=$!
    ffmpeg -nostdin -y -v error -i "$WALLPAPER_ABS" -filter_complex \
      "[0:v]split=2[t][f];[t]scale=1920:1080:force_original_aspect_ratio=decrease,pad=1920:1080:(ow-iw)/2:(oh-ih)/2:color=0x00000000[thumb];[f]null[first]" \
      -map '[thumb]' -frames:v 1 -compression_level 1 -update 1 "$THUMB_FILE" \
      -map '[first]' -frames:v 1 -compression_level 1 -update 1 "$FIRST_FRAME" >/dev/null 2>&1 || rm -f "$FIRST_FRAME" "$THUMB_FILE"
    if wait "$frames_job" && [[ -f "$THUMB_FILE" ]]; then
      mv -f "$THUMB_DIR/palette-frames.png" "$THUMB_FILE"
    else
      rm -f "$THUMB_DIR/palette-frames.png"
    fi
  fi

  if [[ -z "${NO_PALETTE:-}" ]] && command -v matugen >/dev/null 2>&1 && [[ -f "$THUMB_FILE" ]]; then
    echo "Generating color palette with matugen..."
    debug_log "Running matugen..."
    if matugen_output=$(run_matugen "$THUMB_FILE"); then
      echo "$matugen_output" >> "$DEBUG_LOG"
      echo "Color palette generated successfully"
      debug_log "matugen: success"
    else
      matugen_rc=$?
      echo "$matugen_output" >> "$DEBUG_LOG"
      echo "matugen failed with exit code $matugen_rc"
      debug_log "matugen: FAILED"
    fi
  fi

  if [[ -s "$FIRST_FRAME" ]]; then
    show_bridge_frame "$FIRST_FRAME"
  elif [[ -f "$THUMB_FILE" ]]; then
    show_bridge_frame "$THUMB_FILE"
  else
    if command -v ffmpeg >/dev/null 2>&1; then
      placeholder="$THUMB_DIR/video-placeholder.png"
      ffmpeg -nostdin -v error -f lavfi -i color=c=#222222:s=1920x1080 -frames:v 1 -y "$placeholder" >/dev/null 2>&1 || true
      [[ -f "$placeholder" ]] && show_bridge_frame "$placeholder"
    fi
  fi

  echo "Starting mpvpaper..."
  debug_log "Starting mpvpaper with: $WALLPAPER_ABS"
  start_video "$WALLPAPER_ABS" >"$THUMB_DIR/mpvpaper.log" 2>&1

  for i in {1..20}; do
    if pgrep mpvpaper >/dev/null 2>&1; then
      record_current_wallpaper "$WALLPAPER_ABS" "$THUMB_FILE"
      echo "Video wallpaper is playing"
      debug_log "mpvpaper: started successfully"
      exit 0
    fi
    sleep 0.1
  done

  echo "mpvpaper failed to start, check $THUMB_DIR/mpvpaper.log" >&2
  debug_log "mpvpaper: FAILED to start"
  cat "$THUMB_DIR/mpvpaper.log" >> "$DEBUG_LOG" 2>/dev/null || true
  notify_failure "Could not start the video wallpaper"
  exit 1
fi
