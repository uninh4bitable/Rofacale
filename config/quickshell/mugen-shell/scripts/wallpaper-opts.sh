# -p only: WallpaperPlayback owns mpv's pause over IPC; mpvpaper's -a writes the same pause and falls out of step.
MPVPAPER_FLAGS=(-p)
MPV_SOCKET="${XDG_CACHE_HOME:-$HOME/.cache}/mugen-shell/wallp/mpvpaper.sock"

WALLPAPER_SETTINGS="${XDG_CONFIG_HOME:-$HOME/.config}/mugen-shell/settings.json"
_wp_line=$(jq -r '
  def pick($allowed; $d): . as $v | if ($v | type) == "string" and ($allowed | any(. == $v)) then $v else $d end;
  def finite: type == "number" and (isinfinite | not);
  def clampnum($lo; $hi; $d): if finite then ([$lo, ([$hi, .] | min)] | max) else $d end;
  ((.wallpaper | objects) // {}) as $w
  | [ ($w.speed | if finite then (. * 4 | round / 4) else null end | clampnum(0.25; 2; 1)),
      ($w.sound | if type == "boolean" then . else false end),
      ($w.volume | if finite then round else null end | clampnum(0; 100; 50)),
      ($w.fit | pick(["fill", "fit", "stretch"]; "fill")),
      ((.realWall | objects) // {} | .enabled == true),
      ((.realWall | objects) // {} | .object | pick(["ring", "planet", "eye"]; "ring")),
      ((.realWall | objects) // {} | if .spin == true then "spin" else "reactive" end),
      ((.realWall | objects) // {} | if .inverted == true then "inverted" else "normal" end) ]
  | @tsv' "$WALLPAPER_SETTINGS" 2>/dev/null) || _wp_line=""
IFS=$'\t' read -r WP_SPEED WP_SOUND WP_VOLUME WP_FIT RW_ENABLED RW_OBJECT RW_MOTION RW_COLORS <<< "$_wp_line" || true
: "${WP_SPEED:=1}" "${WP_SOUND:=false}" "${WP_VOLUME:=50}" "${WP_FIT:=fill}"
: "${RW_ENABLED:=false}" "${RW_OBJECT:=ring}" "${RW_MOTION:=reactive}" "${RW_COLORS:=normal}"

# Real Wall (docs/REAL_WALL.md) is chosen and this Lilith has it: the request also turns it on.
# One from before the inverted colours or the eye refuses that word, and the whole request with it.
real_wall_on() {
  local object
  [[ $RW_ENABLED == true ]] || return 1
  for object in "$RW_OBJECT" ring; do
    lilithctl realwall on "$object" "$RW_MOTION" "$RW_COLORS" >/dev/null 2>&1 && return 0
    lilithctl realwall on "$object" "$RW_MOTION" >/dev/null 2>&1 && return 0
  done
  return 1
}

_wp_noaudio="no-audio "
if [[ $WP_SOUND == true ]]; then _wp_noaudio=""; fi

case $WP_FIT in
  fit)     _wp_panscan=0.0; _wp_keepaspect=yes ;;
  stretch) _wp_panscan=0.0; _wp_keepaspect=no ;;
  *)       _wp_panscan=1.0; _wp_keepaspect=yes ;;
esac


# vaapi surfaces can't be read back, failing every mpv screenshot; auto-copy lands frames in memory.
MPV_OPTS="no-config ${_wp_noaudio}loop cache=yes profile=low-latency \
vo=gpu-next gpu-context=wayland \
hwdec=vaapi-copy \
keep-open=yes \
input-ipc-server=${MPV_SOCKET} \
screenshot-format=png screenshot-high-bit-depth=no screenshot-png-compression=1 \
speed=${WP_SPEED} volume=${WP_VOLUME} panscan=${_wp_panscan} keepaspect=${_wp_keepaspect}"

_wp_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
lilith_show_still() {
  python3 "$_wp_dir/apply-app-theme.py" --raster-wallpaper "$1" >/dev/null 2>&1 ||
    lilithctl wallpaper "$1" >/dev/null
}

# The shader and its colours, only for a live wallpaper, after palette generation. None: original.
start_video() {
  local shader
  shader="$(python3 "$_wp_dir/apply-app-theme.py" --mpv-shader-opts - 2>/dev/null || true)"
  if [[ -n "$shader" ]]; then
    MPV_OPTS+=" $shader"
  fi
  spawn_daemon mpvpaper "${MPVPAPER_FLAGS[@]}" -o "$MPV_OPTS" '*' "$1"
}
