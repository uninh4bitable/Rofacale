#!/usr/bin/env bash
# Stage 03 (Pulse): what one shell tree does while nothing needs it, in a disposable Lilith
# session with its own PipeWire, session bus and test MPRIS player. Never touches the desktop.
#
#   scripts/lilith/test-pulse.sh SHELL_DIR SCENARIO [SECONDS]
#
#   idle       nothing open
#   timer      a countdown running in the bar
#   expiry     five 2 s countdowns: time from start to the alert, seen through IPC
#   wallpaper  picker open on 18 images; then an in-place edit and a new file must get thumbnails
#   audio      the default sink's volume changes every 3 s; then device, mic and server-loss checks
#   music      music panel open on a playing test player; then seek, silent jump, rate and pause checks
#   cycles     every inline panel opened and closed three times, then Caffeine on and off three
#              times: threads and descriptors of shell and compositor after each round
#
# Prints a private result directory with pulse.json (mugen-sentinel pulse on the shell) and
# checks.log. MUGEN_TEST_INTEL=1 renders on the Intel node like the desktop; default pixman.
# The shell runs with its default settings except the panel auto-close, which is disabled.
set -euo pipefail
cd "$(dirname "$0")/../.."
[[ $# -ge 2 ]] || { sed -n '2,18p' "$0" >&2; exit 2; }
shell=$(realpath "$1")
scenario=$2
seconds=${3:-60}
case "$scenario" in
  idle|timer|expiry|wallpaper|audio|music|cycles) ;;
  *) echo "unknown scenario $scenario" >&2; exit 2 ;;
esac
[[ $seconds =~ ^[1-9][0-9]*$ && $seconds -ge 10 && $seconds -le 3600 ]]
[[ -f $shell/shell.qml && -f $shell/settings.default.json ]]
prefix="${LILITH_PREFIX:-$HOME/.local/opt/lilith}"
sentinel="$PWD/native/target/release/mugen-sentinel"
mprisd="$PWD/tests/lilith/clients/mprisd/target/release/mprisd"
[[ -x $sentinel && -x $prefix/bin/lilith ]]
[[ $scenario != music || -x $mprisd ]]
binary=${MUGEN_TEST_QS:-$HOME/.local/opt/mugen-quickshell/current/bin/quickshell}
[[ -x $binary ]] || binary=/usr/bin/quickshell
graphics=(--setenv WLR_RENDERER pixman --setenv QT_QUICK_BACKEND software)
if [[ ${MUGEN_TEST_INTEL:-0} == 1 ]]; then
  node=""
  for device in /dev/dri/renderD*; do
    [[ -c $device && $(cat "/sys/class/drm/${device##*/}/device/vendor") == 0x8086 ]] || continue
    node=$device
    break
  done
  [[ -n $node ]] || { echo "Intel render node unavailable" >&2; exit 1; }
  graphics=(--dev-bind "$node" "$node" --setenv WLR_RENDERER gles2 --setenv QSG_RHI_BACKEND opengl)
fi
umask 077
mkdir -p local/sentinel
out=$(mktemp -d "$PWD/local/sentinel/pulse-$scenario.XXXXXXXX")
echo "Pulse results in $out"
exec nice -n 12 bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev \
  --tmpfs /tmp --tmpfs /run --bind "$out" /tmp/results --chdir "$PWD" --clearenv \
  --setenv PATH "$prefix/bin:$PWD/native/target/release:/usr/bin" \
  --setenv HOME /tmp/home --setenv XDG_RUNTIME_DIR /tmp/runtime --setenv LANG C.UTF-8 \
  --setenv SANDBOX /tmp/sbx --setenv LILITH_PREFIX "$prefix" \
  --ro-bind "$binary" /usr/bin/quickshell "${graphics[@]}" \
  bash -s -- "$scenario" "$seconds" "$shell" "$sentinel" "$mprisd" <<'INNER'
set -euo pipefail
scenario=$1 seconds=$2 shell=$3 sentinel=$4 mprisd=$5
sb="$PWD/scripts/lilith/sandbox.sh"
res=/tmp/results
mkdir -m700 "$HOME" "$XDG_RUNTIME_DIR"
mkdir -p "$SANDBOX/config/mugen-shell" "$SANDBOX/run"
chmod 700 "$SANDBOX/run"
jq '.autoCloseTimer.interval = 0' "$shell/settings.default.json" > "$SANDBOX/config/mugen-shell/settings.json"
failed=0
log() { printf '%s\n' "$*" | tee -a "$res/checks.log"; }
check() { # check NAME CONDITION-RESULT DETAIL
  if [[ $2 == 0 ]]; then log "PASS $1 $3"; else log "FAIL $1 $3"; failed=1; fi
}
now() { date +%s.%N; }
walls="$SANDBOX/data/mugen-shell/wallpapers"
if [[ $scenario == wallpaper ]]; then
  mkdir -p "$walls"
  for i in $(seq 1 18); do
    ffmpeg -v error -f lavfi -i "color=c=0x$(printf '%02x%02x%02x' $((i * 13)) $((255 - i * 9)) $((i * 7))):s=640x360" \
      -frames:v 1 "$walls/w$(printf '%02d' "$i").png"
  done
fi

# The desktop always has an audio server; without one the shell's monitor would retry every 2 s.
audio_env=(env XDG_RUNTIME_DIR="$SANDBOX/run" PIPEWIRE_RUNTIME_DIR="$SANDBOX/run")
start_pulse() { "${audio_env[@]}" setsid pipewire-pulse > /tmp/pp.log 2>&1 & echo $! > /tmp/pp.pid; }
"${audio_env[@]}" setsid dbus-run-session -- bash -c 'pipewire & sleep 0.5; wireplumber & wait' > /tmp/pw.log 2>&1 &
sleep 0.5
start_pulse
pa() { "${audio_env[@]}" pactl "$@"; }
for _ in $(seq 50); do pa info > /dev/null 2>&1 && break; sleep 0.1; done
# Native nodes, so they outlive a pipewire-pulse restart as hardware devices do.
node() {
  "${audio_env[@]}" pw-cli create-node adapter "{ factory.name=support.null-audio-sink node.name=$1
    node.description=$1 media.class=$2 object.linger=true audio.position=[ FL FR ] }" > /dev/null
}
node pulseA Audio/Sink
node pulseB Audio/Sink
node pulseMic Audio/Source/Virtual
for _ in $(seq 50); do [[ $(pa list short sinks | grep -c pulse) == 2 ]] && break; sleep 0.1; done
pa set-default-sink pulseA
pa set-default-source pulseMic

trap 'exec 7>&- 2> /dev/null || true; "$sb" stop; pkill -s 0 -x pipewire-pulse 2> /dev/null || true' EXIT
"$sb" start --shell "$shell" > /dev/null
[[ $("$sb" run printenv LILITH_SOCKET) == "$SANDBOX/run/"* ]]
ipc() { "$sb" run qs -p "$shell" ipc call "$@"; }
if [[ $scenario == music ]]; then
  mkfifo /tmp/mpris.in
  exec 7<> /tmp/mpris.in
  "$sb" run "$mprisd" < /tmp/mpris.in > /tmp/mpris.out 2> /tmp/mpris.err &
fi
for _ in $(seq 100); do ipc panel current > /dev/null 2>&1 && break; sleep 0.1; done
sleep 6
qs=$(pgrep -xo quickshell)
lilith=$(pgrep -xo lilith)
log "shell $shell"
log "pid quickshell=$qs lilith=$lilith renderer=${WLR_RENDERER:-} qt=${QT_QUICK_BACKEND:-${QSG_RHI_BACKEND:-}}"
mpris() { # mpris COMMAND; for stats prints "position_reads N player_reads N playhead_s S"
  local before
  before=$(wc -l < /tmp/mpris.out)
  printf '%s\n' "$*" >&7
  [[ $1 == stats ]] || return 0
  for _ in $(seq 50); do (( $(wc -l < /tmp/mpris.out) > before )) && break; sleep 0.02; done
  tail -n1 /tmp/mpris.out
}
position_error() { # |shown - playhead| at one instant
  local shown head
  shown=$(ipc music now_playing | jq -r '.position')
  head=$(mpris stats | awk '{print $NF}')
  awk -v a="$shown" -v b="$head" 'BEGIN { d = a - b; if (d < 0) d = -d; printf "%.3f", d }'
}
snapshot() { # thread and descriptor summary of shell and compositor
  local tag=$1
  "$sentinel" pulse "$qs" --seconds 1 --interval-ms 50 > "$res/$tag-shell.json"
  "$sentinel" pulse "$lilith" --seconds 1 --interval-ms 50 > "$res/$tag-lilith.json"
  ls /proc/"$qs"/task | while read -r t; do cat "/proc/$qs/task/$t/comm"; done | sort | uniq -c > "$res/$tag-threads.txt"
  log "$tag shell threads=$(jq .threads_end "$res/$tag-shell.json") fds=$(jq '[.fds_end[]] | add' "$res/$tag-shell.json") lilith fds=$(jq '[.fds_end[]] | add' "$res/$tag-lilith.json") $(jq -c .fds_end "$res/$tag-lilith.json")"
}

case "$scenario" in
  timer) [[ $(ipc timer start 3600) == started* ]] ;;
  wallpaper) [[ $(ipc panel open wallpaper) == wallpaper ]]; sleep 3 ;;
  music)
    for _ in $(seq 50); do [[ $(ipc music now_playing | jq -r .available) == true ]] && break; sleep 0.2; done
    [[ $(ipc panel open music) == music ]]
    sleep 3
    reads0=$(mpris stats | awk '{print $4}') ;;
esac

if [[ $scenario == expiry || $scenario == cycles ]]; then
  : # functional scenarios below take their own measurements
else
  started=$(now)
  "$sentinel" pulse "$qs" --seconds "$seconds" > "$res/pulse.json" &
  capture=$!
  if [[ $scenario == audio ]]; then
    for ((i = 0; i < seconds / 3; i++)); do
      kill -0 "$capture" 2> /dev/null || break
      pa set-sink-volume pulseA "$((30 + (i % 2) * 10))%"
      sleep 3
    done
  fi
  wait "$capture"
  elapsed=$(awk -v a="$started" -v b="$(now)" 'BEGIN { printf "%.1f", b - a }')
  log "window ${elapsed}s $(jq -c '{cpu_pct, switches_per_min, spawns_per_min, threads_end, spawns: [.spawns[] | "\(.comm)=\(.count)"]}' "$res/pulse.json")"
fi

case "$scenario" in
  timer)
    remaining=$(ipc timer get | jq .remaining_sec)
    expected=$(awk -v s="$started" -v n="$(now)" 'BEGIN { printf "%d", 3600 - (n - s) }')
    check timer-remaining "$(( remaining - expected <= 8 && expected - remaining <= 8 ? 0 : 1 ))" "remaining=$remaining expected~$expected (ipc start offset included)"
    ipc timer cancel > /dev/null ;;
  expiry)
    for run in 1 2 3 4 5; do
      ipc timer start 2 > /dev/null
      t0=$(now)
      while [[ $(ipc timer get | jq .alerting) != true ]]; do sleep 0.005; done
      log "expiry run=$run seen_after_s=$(awk -v a="$t0" -v b="$(now)" 'BEGIN { printf "%.3f", b - a }')"
      ipc timer dismiss > /dev/null
      sleep 0.5
    done ;;
  wallpaper)
    thumbs="$SANDBOX/cache/mugen-shell/wallpaper-thumbs"
    check wallpaper-thumbs "$([[ $(find "$thumbs" -name '*.png' | wc -l) -ge 18 ]]; echo $?)" "count=$(find "$thumbs" -name '*.png' | wc -l)"
    sleep 1.1
    ffmpeg -v error -y -f lavfi -i "color=c=white:s=640x360" -frames:v 1 "$walls/w05.png"
    edited=$(stat -c %Y "$walls/w05.png")
    ffmpeg -v error -f lavfi -i "color=c=navy:s=640x360" -frames:v 1 "$walls/w19.png"
    sleep 5
    check wallpaper-new "$([[ -s $thumbs/w19.png.png || -s $thumbs/%2Fw19.png.png ]]; echo $?)" "$(ls "$thumbs" | grep -c w19 || true) file(s)"
    t=$(stat -c %Y "$thumbs/%2Fw05.png.png" 2> /dev/null || stat -c %Y "$thumbs/w05.png.png" 2> /dev/null || echo 0)
    check wallpaper-edited "$((t >= edited ? 0 : 1))" "thumb_mtime=$t source_mtime=$edited"
    check wallpaper-listed "$([[ $(ipc wallpaper list | jq length) == 19 ]]; echo $?)" "listed=$(ipc wallpaper list | jq length)" ;;
  audio)
    sleep 1
    # Event to state: an external volume change until IPC reports it (100 ms debounce included).
    for v in 11 12 13 14 15; do
      pa set-sink-volume pulseA "$v%"
      t0=$(now)
      until [[ $(ipc audio get_volume) == "$v" ]]; do sleep 0.005; done
      log "audio latency volume=$v seen_after_s=$(awk -v a="$t0" -v b="$(now)" 'BEGIN { printf "%.3f", b - a }')"
    done
    check audio-volume "$([[ $(ipc audio get_volume) == "$(pa -f json list sinks | jq -r '.[] | select(.name=="pulseA") | .volume | to_entries[0].value.value_percent | rtrimstr("%")')" ]]; echo $?)" "shell=$(ipc audio get_volume)"
    pa set-default-sink pulseB
    pa set-sink-volume pulseB 37%
    sleep 1
    check audio-default-sink "$([[ $(ipc audio get_volume) == 37 ]]; echo $?)" "shell=$(ipc audio get_volume) after switching to pulseB at 37%"
    pa set-source-volume pulseMic 42%
    sleep 1
    check audio-mic "$([[ $(ipc audio get_mic_volume) == 42 ]]; echo $?)" "shell=$(ipc audio get_mic_volume)"
    [[ $(ipc audio set_volume 64) == 64 ]]
    sleep 1
    check audio-set "$([[ $(pa get-sink-volume @DEFAULT_SINK@ | grep -o '[0-9]*%' | head -1) == 64% && $(ipc audio get_volume) == 64 ]]; echo $?)" "server=$(pa get-sink-volume @DEFAULT_SINK@ | grep -o '[0-9]*%' | head -1)"
    # Server loss and return: the monitor restarts and one probe re-reads everything.
    kill "$(cat /tmp/pp.pid)"
    sleep 1
    check audio-lost "$([[ $(ipc audio get_mic_volume) == error* ]]; echo $?)" "mic=$(ipc audio get_mic_volume)"
    start_pulse
    sleep 4.5
    pa set-sink-volume pulseB 23%
    sleep 1
    check audio-recovered "$([[ $(ipc audio get_volume) == 23 && $(ipc audio get_mic_volume) == 42 ]]; echo $?)" "volume=$(ipc audio get_volume) mic=$(ipc audio get_mic_volume)"
    log "pactl monitors $(pgrep -c -f '^pactl subscribe' || true)" ;;
  music)
    reads1=$(mpris stats | awk '{print $4}')
    log "player property reads=$((reads1 - reads0)) per_min=$(awk -v n="$((reads1 - reads0))" -v s="$seconds" 'BEGIN { printf "%.1f", n * 60 / s }')"
    err=$(position_error); check music-steady "$(awk -v e="$err" 'BEGIN { exit !(e < 1.1) }'; echo $?)" "error_s=$err"
    mpris seek 200; sleep 1.2
    err=$(position_error); check music-seeked "$(awk -v e="$err" 'BEGIN { exit !(e < 1.1) }'; echo $?)" "error_s=$err after Seeked to 200"
    mpris jump 400; sleep 6.5
    err=$(position_error); check music-silent-jump "$(awk -v e="$err" 'BEGIN { exit !(e < 1.1) }'; echo $?)" "error_s=$err 6.5 s after a jump without Seeked"
    # The panel shows a once-a-second value, so at 1.5x any design can be 1.5 s behind just
    # before a tick: the bound is that, plus the time the two IPC reads take.
    mpris rate 1.5; sleep 8
    errs=""; for _ in 1 2 3 4 5 6 7 8; do errs+="$(position_error) "; sleep 0.6; done
    check music-rate "$(awk -v e="$errs" 'BEGIN { n = split(e, v, " "); for (i = 1; i <= n; i++) if (v[i] >= 1.7) exit 1 }'; echo $?)" "errors_s=[$errs] at rate 1.5"
    mpris rate 1; mpris pause; sleep 1.5
    a=$(ipc music now_playing | jq .position); sleep 2; b=$(ipc music now_playing | jq .position)
    check music-paused "$([[ $a == "$b" && $(ipc music now_playing | jq -r .status) == Paused ]]; echo $?)" "position $a -> $b"
    mpris play; sleep 1.5
    err=$(position_error); check music-resumed "$(awk -v e="$err" 'BEGIN { exit !(e < 1.1) }'; echo $?)" "error_s=$err"
    log "player $(mpris stats)" ;;
  cycles)
    snapshot round0
    for round in 1 2 3; do
      for p in launcher music volume brightness bluetooth wifi notification timer clipboard wallpaper \
        screenshot-gallery screen-recorder power-profile display bookmarks; do
        [[ $(ipc panel open "$p") == "$p" ]] || log "note: $p did not open"
        sleep 0.8
        ipc panel close
        sleep 0.4
      done
      sleep 3
      snapshot "round$round"
    done
    # Caffeine maps its own 1x1 layer surface: a window, a render thread and its buffers.
    for round in 1 2 3; do
      ipc caffeine toggle; sleep 2
      [[ $(ipc caffeine active) == true ]] || log "note: caffeine did not engage"
      snapshot "caffeine-on$round"
      ipc caffeine toggle; sleep 2
      snapshot "caffeine-off$round"
    done ;;
esac
log "shell warnings $(grep -ciE 'warn|error' "$SANDBOX/shell.log" || true)"
cp "$SANDBOX/shell.log" "$res/shell.log" 2> /dev/null || true
exit "$failed"
INNER
