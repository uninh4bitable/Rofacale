#!/usr/bin/env bash
# Real Wall against the picture wallpaper, measured by Sentinel: Lilith and Mugen Shell in a
# headless sandbox on the Intel GPU, in their own PID and network namespaces.
#   scripts/lilith/bench-real-wall.sh PREFIX static|ring|planet|eye OUT_DIR [SECONDS]
# SHELL_DIR: the shell to run (default: this tree's). SETTINGS and WALLPAPER: whose to copy.
# SPIN=true: with "Spin freely", so the rest is not one.
# Compare runs with `mugen-sentinel compare`; the machine should be otherwise idle.
set -euo pipefail
cd "$(dirname "$0")/../.."
prefix=$(realpath "${1:?prefix with bin/lilith}")
wall=${2:?static, ring, planet or eye}
mkdir -p "${3:?output directory}"
out=$(realpath "$3")
seconds=${4:-20}
shell=$(realpath "${SHELL_DIR:-config/quickshell/mugen-shell}")
settings=$(realpath "${SETTINGS:-$shell/settings.default.json}")
real=$(realpath "$HOME/.local/opt/lilith")
gpu=/dev/dri/renderD128
for n in /dev/dri/renderD*; do
  [[ $(cat "/sys/class/drm/${n##*/}/device/vendor") == 0x8086 ]] && gpu=$n
done
exec bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev --dev-bind "$gpu" "$gpu" \
  --tmpfs /run --tmpfs /tmp --bind "$out" /mnt --ro-bind "$prefix" /tmp/prefix --chdir "$PWD" \
  --ro-bind "$shell" /tmp/mugen-shell --ro-bind "$settings" /tmp/settings.json ${WALLPAPER:+--ro-bind "$(realpath "$WALLPAPER")" "/tmp/wallpaper.${WALLPAPER##*.}"} \
  --clearenv --setenv PATH "/tmp/prefix/bin:$PWD/native/target/release:$real/bin:/usr/bin" \
  --setenv HOME /tmp/home --setenv XDG_RUNTIME_DIR /tmp/runtime --setenv LANG C.UTF-8 \
  --setenv SANDBOX /tmp/sbx --setenv LILITH_PREFIX /tmp/prefix --setenv LD_LIBRARY_PATH /tmp/prefix/lib \
  bash -s -- "$wall" "$seconds" "${SPIN:-false}" <<'INNER'
set -euo pipefail
wall=$1 seconds=$2 spin=$3
shell=/tmp/mugen-shell # one path for every shell: Sentinel knows it by this name
sb="$PWD/scripts/lilith/sandbox.sh"
clients="$PWD/tests/lilith/clients"
mkdir -m700 "$HOME" "$XDG_RUNTIME_DIR"
wallp="$SANDBOX/cache/mugen-shell/wallp"
mkdir -p "$SANDBOX/config/mugen-shell" "$wallp" "$SANDBOX/data/mugen-shell/wallpapers"
jq --arg wall "$wall" --arg spin "$spin" '.realWall = {enabled: ($wall != "static"), object: (if $wall == "static" then "ring" else $wall end), spin: ($spin == "true"),
  inverted: (.realWall.inverted == true)}' \
  /tmp/settings.json > "$SANDBOX/config/mugen-shell/settings.json"
picture=$(command ls /tmp/wallpaper.* 2> /dev/null || true)
if [[ -z $picture ]]; then
  picture=/tmp/wallpaper.png
  magick -size 1920x1080 plasma:fractal -seed 1 "$picture"
fi
echo "$picture" > "$wallp/current_wallpaper_path.txt"
trap '"$sb" stop; cp "$SANDBOX/shell.log" "$SANDBOX/lilith.log" /mnt/ 2> /dev/null || true' EXIT
"$sb" start --shell "$shell" > /dev/null
"$sb" run "$shell/scripts/wallp-restore.sh"
sleep 9 # theme export, wallpaper rendering and the shell's own start
bench() { # bench NAME SCENARIO COMMAND...   (Sentinel only knows its own scenarios)
  mugen-sentinel bench "/mnt/$1.json" --profile sandbox --sandbox-root 1 --seconds "$seconds" --interval-ms 1000 \
    --scenario "$2" --revision "$wall" --conditions headless-intel-shell > "/mnt/$1.txt" 2>&1 &
  local capture=$!
  sleep 0.5
  "${@:3}"
  wait "$capture"
  mugen-sentinel report "/mnt/$1.json" > "/mnt/$1.md"
}
# Frames of the output, and Real Wall's own counters, after each phase.
note() { "$sb" run lilithctl debug | awk -v phase="$1" '/^mon /{match($0, /commit_seq=[0-9]+/); seq=substr($0, RSTART+11, RLENGTH-11)}
  /^realwall /{wall=$0; sub(/.*steps=/, "steps=", wall)} END{print phase, "commits=" seq, wall}' >> /mnt/frames.txt; }
drags() {
  local g=("move 960 300" "down") i
  for ((i = 0; i < (seconds - 2) / 2; i++)); do
    if ((i % 2)); then g+=("rel -900 -300 120 7"); else g+=("rel 900 300 120 7"); fi
    ((i % 3 == 2)) && g+=("up" "wait 700" "move 960 300" "down")
  done
  "$sb" run "$clients/vinput/target/release/vinput" "${g[@]}" "up"
}
# The pointer alone, back and forth across the whole output; only the eye minds.
sweeps() {
  local g=("move 200 200") i
  for ((i = 0; i < (seconds - 2) / 2; i++)); do
    if ((i % 2)); then g+=("rel -1500 -600 120 8"); else g+=("rel 1500 600 120 8"); fi
  done
  "$sb" run "$clients/vinput/target/release/vinput" "${g[@]}"
}
"$sb" shot /mnt/screen.png
: > /mnt/frames.txt
note start
bench warm-idle warm-idle true
note rest
bench panzoom panzoom drags
note navigation
bench pointer panzoom sweeps
note pointer
"$sb" run lilithctl camera-goto 0 0 1
sleep 3 # the inertia of the last move
note before-fullscreen
bench fullscreen fullscreen "$sb" run env PLOCK_LAT=25 PLOCK_TRACE=1 "$clients/plock/target/release/plock" none fs "$((seconds - 2))" > /mnt/plock.log
mugen-sentinel frames /mnt/plock.log > /mnt/presented.json
note fullscreen
INNER
