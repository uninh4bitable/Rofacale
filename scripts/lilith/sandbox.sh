#!/usr/bin/env bash
# Headless Lilith for development and screenshots, isolated from the running desktop:
# private XDG_RUNTIME_DIR (Wayland socket, shell IPC file), private D-Bus session bus
# (notifications, tray) and private config/cache/state copies. Nothing it starts can
# reach the live session; audio is shared (PipeWire sockets are linked in) so the
# visualiser has data.
#
#   scripts/lilith/sandbox.sh start [--shell DIR]  compositor (+ Mugen Shell from DIR)
#   scripts/lilith/sandbox.sh env                  print the client environment (eval it)
#   scripts/lilith/sandbox.sh run CMD...           run a client inside the sandbox
#   scripts/lilith/sandbox.sh shot FILE            screenshot of the headless output
#   scripts/lilith/sandbox.sh stop
#
# SANDBOX (default $XDG_CACHE_HOME/lilith-sandbox) holds everything. The headless output
# is 1920x1080 like the laptop panel (monrules in compositor/lilith/config.h); SANDBOX_OUTPUTS=2
# adds a second one to its right.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PREFIX="${LILITH_PREFIX:-$HOME/.local/opt/lilith}"
SANDBOX="${SANDBOX:-${XDG_CACHE_HOME:-$HOME/.cache}/lilith-sandbox}"
REAL_RUNTIME="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
REAL_DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
ENV_FILE="$SANDBOX/env"

# Intel render node: the sandbox never wakes the discrete GPU.
render_node() {
  local n
  for n in /dev/dri/renderD*; do
    [[ "$(cat "/sys/class/drm/${n##*/}/device/vendor" 2> /dev/null)" == 0x8086 ]] && { echo "$n"; return; }
  done
  echo /dev/dri/renderD128
}

start() {
  local shell_dir=""
  if [[ "${1:-}" == --shell ]]; then
    shell_dir=$(realpath "$2")
  fi
  [[ -f "$SANDBOX/pid" ]] && kill -0 "$(cat "$SANDBOX/pid")" 2> /dev/null && { echo "sandbox already running" >&2; exit 1; }
  mkdir -p "$SANDBOX"/{run,config,cache,state,data}
  chmod 700 "$SANDBOX/run"
  rm -f "$SANDBOX/run/"wayland-* "$SANDBOX/run/"lilith.* "$ENV_FILE"
  local s
  for s in pipewire-0 pipewire-0-manager pulse; do
    [[ -e "$REAL_RUNTIME/$s" && ! -e "$SANDBOX/run/$s" ]] && ln -s "$REAL_RUNTIME/$s" "$SANDBOX/run/$s"
  done
  # A copy of the real settings, so the shell starts as the user has it configured.
  if [[ -d "$HOME/.config/mugen-shell" && ! -d "$SANDBOX/config/mugen-shell" ]]; then
    cp -a "$HOME/.config/mugen-shell" "$SANDBOX/config/"
  fi
  # Private data dir: the shell's theme export writes GTK and icon themes there. Fonts and
  # desktop entries are only read, so they are linked from the real one.
  mkdir -p "$SANDBOX/data"
  for s in fonts applications; do
    [[ -e "$REAL_DATA/$s" && ! -e "$SANDBOX/data/$s" ]] && ln -s "$REAL_DATA/$s" "$SANDBOX/data/$s"
  done
  # The wallpaper's palette, so the shell is themed as it would be in the session.
  if [[ -f "$HOME/.cache/mugen-shell/colors.json" && ! -f "$SANDBOX/cache/mugen-shell/colors.json" ]]; then
    mkdir -p "$SANDBOX/cache/mugen-shell/wallp"
    cp "$HOME/.cache/mugen-shell/colors.json" "$SANDBOX/cache/mugen-shell/"
    cp "$HOME/.cache/mugen-shell/wallp/shell-palette" "$HOME/.cache/mugen-shell/wallp/current_wallpaper_path.txt" \
      "$SANDBOX/cache/mugen-shell/wallp/" 2>/dev/null || true
  fi
  # matugen writes the shell's colors.json through a template; the sandbox gets that template
  # only, aimed at its own cache (the real config also reloads Hyprland and rewrites app themes).
  local tpl="$HOME/.config/matugen/templates/quickshell-colors.json"
  if [[ -f "$tpl" && ! -f "$SANDBOX/config/matugen/config.toml" ]]; then
    mkdir -p "$SANDBOX/config/matugen"
    printf '[config]\n\n[templates.quickshell-json]\ninput_path = %s\noutput_path = %s\n' \
      "'$tpl'" "'$SANDBOX/cache/mugen-shell/colors.json'" > "$SANDBOX/config/matugen/config.toml"
  fi
  # foot takes includes only as absolute or ~/ paths, so the sandbox's copy of foot.ini points at
  # the sandbox's colours instead of the real ones.
  if [[ ! -f "$SANDBOX/config/foot/foot.ini" ]]; then
    mkdir -p "$SANDBOX/config/foot"
    sed "s|^include=~/.config/foot/colors.ini|include=$SANDBOX/config/foot/colors.ini|" \
      "$REPO/config/foot/foot.ini" > "$SANDBOX/config/foot/foot.ini"
    [[ -f "$SANDBOX/config/foot/colors.ini" ]] || cp "$REPO/config/foot/colors.ini" "$SANDBOX/config/foot/"
  fi
  local startup="$SANDBOX/startup.sh"
  cat > "$startup" << EOF
#!/usr/bin/env bash
{ echo "WAYLAND_DISPLAY=\$WAYLAND_DISPLAY"; echo "LILITH_SOCKET=\$LILITH_SOCKET"; echo "DBUS_SESSION_BUS_ADDRESS=\$DBUS_SESSION_BUS_ADDRESS"; echo "DISPLAY=\${DISPLAY:-}"; } > "$ENV_FILE"
${shell_dir:+exec quickshell -p "$shell_dir" > "$SANDBOX/shell.log" 2>&1}
exec cat > /dev/null
EOF
  chmod +x "$startup"
  (
    export XDG_RUNTIME_DIR="$SANDBOX/run" XDG_CONFIG_HOME="$SANDBOX/config" \
      XDG_CACHE_HOME="$SANDBOX/cache" XDG_STATE_HOME="$SANDBOX/state" XDG_DATA_HOME="$SANDBOX/data" \
      XDG_CURRENT_DESKTOP=Lilith XDG_SESSION_TYPE=wayland \
      WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS="${SANDBOX_OUTPUTS:-1}" WLR_LIBINPUT_NO_DEVICES=1 \
      WLR_RENDER_DRM_DEVICE="$(render_node)" \
      PATH="$PREFIX/bin:$REPO/native/target/release:$PATH"
    unset WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE LILITH_SOCKET
    setsid dbus-run-session -- "$PREFIX/bin/${LILITH_BIN:-lilith}" ${LILITH_DEBUG:+-d} -s "$startup" > "$SANDBOX/lilith.log" 2>&1 &
    echo $! > "$SANDBOX/pid"
  )
  local i
  for i in $(seq 50); do
    [[ -s "$ENV_FILE" ]] && break
    sleep 0.1
  done
  [[ -s "$ENV_FILE" ]] || { echo "lilith did not start; see $SANDBOX/lilith.log" >&2; tail -20 "$SANDBOX/lilith.log" >&2; exit 1; }
  echo "sandbox up: $(grep WAYLAND_DISPLAY "$ENV_FILE")"
}

client_env() {
  [[ -s "$ENV_FILE" ]] || { echo "sandbox not running" >&2; exit 1; }
  echo "export XDG_RUNTIME_DIR='$SANDBOX/run' XDG_CONFIG_HOME='$SANDBOX/config' XDG_CACHE_HOME='$SANDBOX/cache' XDG_STATE_HOME='$SANDBOX/state' XDG_DATA_HOME='$SANDBOX/data' XDG_CURRENT_DESKTOP=Lilith"
  sed 's/^/export /' "$ENV_FILE"
  echo "export PATH='$PREFIX/bin:$REPO/native/target/release:'\"\$PATH\""
  # DISPLAY comes from the env file: the sandbox's own Xwayland, or empty (never the desktop's).
  echo "unset HYPRLAND_INSTANCE_SIGNATURE"
}

case "${1:-}" in
  start) shift; start "$@" ;;
  env) client_env ;;
  run)
    shift
    # client_env fails inside $(...), which eval would swallow: the command would then run
    # against the real desktop.
    env=$(client_env) || exit 1
    eval "$env"
    exec "$@"
    ;;
  shot)
    env=$(client_env) || exit 1
    eval "$env"
    grim "${2:?file}"
    ;;
  stop)
    if [[ -f "$SANDBOX/pid" ]]; then
      pkill -TERM -s "$(cat "$SANDBOX/pid")" 2> /dev/null || kill "$(cat "$SANDBOX/pid")" 2> /dev/null || true
      rm -f "$SANDBOX/pid" "$ENV_FILE"
    fi
    ;;
  *)
    sed -n '2,15p' "$0" >&2
    exit 2
    ;;
esac
