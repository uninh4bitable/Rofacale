#!/usr/bin/env bash
# Stages 03 and 04: what one shell tree does in a disposable Lilith
# session with its own PipeWire, session bus and test MPRIS player. Never touches the desktop.
#
#   scripts/lilith/test-pulse.sh SHELL_DIR SCENARIO [SECONDS]
#
#   idle       nothing open
#   timer      a countdown running in the bar
#   expiry     five 2 s countdowns: time from start to the alert, seen through IPC
#   wallpaper  picker open on 18 images; then an in-place edit and a new file must get thumbnails
#   audio      the default sink's volume changes every 3 s; then device, mic and server-loss checks
#   music-events  alternate next/previous on a closed panel every 3 s
#   music      music panel open on a playing test player; then seek, silent jump, rate and pause checks
#   integration  private audio hotplug, controls, crash, track, player and seek probes
#   resources  cold and warm samples with Caffeine off and on, then off again
#   cycles     every inline panel opened and closed three times, then Caffeine on and off three
#              times: threads and descriptors of shell and compositor after each round
#
# Prints a private result directory with pulse.json (mugen-sentinel pulse on the shell) and
# checks.log. MUGEN_TEST_INTEL=1 renders on the Intel node like the desktop; default pixman.
# MUGEN_TEST_ALLOCATOR=1 mirrors the Stage 02 bar-only policy with a jemalloc build.
# The shell runs with its default settings except the panel auto-close, which is disabled.
set -euo pipefail
cd "$(dirname "$0")/../.."
[[ $# -ge 2 ]] || { sed -n '2,18p' "$0" >&2; exit 2; }
shell=$(realpath "$1")
scenario=$2
seconds=${3:-60}
case "$scenario" in
  idle|timer|expiry|wallpaper|audio|music|music-events|cycles|resources|integration) ;;
  *) echo "unknown scenario $scenario" >&2; exit 2 ;;
esac
[[ $seconds =~ ^[1-9][0-9]*$ && $seconds -ge 10 && $seconds -le 3600 ]]
[[ -f $shell/shell.qml && -f $shell/settings.default.json ]]
prefix="${LILITH_PREFIX:-$HOME/.local/opt/lilith}"
sentinel="$PWD/native/target/release/mugen-sentinel"
mprisd="$PWD/tests/lilith/clients/mprisd/target/release/mprisd"
[[ -x $sentinel && -x $prefix/bin/lilith ]]
[[ ( $scenario != music* && $scenario != integration ) || -x $mprisd ]]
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
  bash -s -- "$scenario" "$seconds" "$shell" "$sentinel" "$mprisd" "${MUGEN_TEST_ALLOCATOR:-0}" <<'INNER'
set -euo pipefail
scenario=$1 seconds=$2 shell=$3 sentinel=$4 mprisd=$5 scoped=$6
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

if [[ $scenario == integration ]]; then
  # Test-only access to panel controls. No extra IPC surface in installed files.
  cp -a "$shell" /tmp/mugen-shell
  shell=/tmp/mugen-shell
  cat >/tmp/probes <<'QML'
    IpcHandler {
        target: "probe"
        function devices(): string {
            return JSON.stringify({ sinks: audioManager.sinks, sources: audioManager.sources,
                headphones: audioManager.isHeadphone, muted: audioManager.isMuted,
                micMuted: audioManager.micMuted })
        }
        function defaults(sink: string, source: string): void {
            audioManager.setDefaultSink(sink)
            audioManager.setDefaultSource(source)
        }
        function twice(): void {
            audioManager.toggleMute()
            audioManager.toggleMute()
            audioManager.toggleMicMute()
            audioManager.toggleMicMute()
        }
        function seek(seconds: int): void { musicPlayerManager.seek(seconds) }
        function choose(name: string): void { musicPlayerManager.switchToPlayer(name) }
        function players(): string { return JSON.stringify(musicPlayerManager.availablePlayers) }
    }
QML
  sed -i '/^    id: barWindow/r /tmp/probes' "$shell/windows/Bar.qml"
  # Simulate QML arriving before the native tools, without touching the build.
  sed -i 's|"mugen-audio"|"/tmp/bin/mugen-audio"|' "$shell/components/managers/AudioManager.qml"
fi

if [[ $scoped == 1 ]]; then
  policy=$(sed -n 's/^Environment="MALLOC_CONF=\([a-z0-9_,:]*\)"$/\1/p' docs/examples/60-mugen-metabolism.conf)
  [[ -n $policy ]]
  mkdir /tmp/runtime-bin
  printf '%s\n' '#!/bin/bash' "[[ \$1 != -p ]] || export MALLOC_CONF=$policy MUGEN_SCOPED_ALLOCATOR=1" \
    'exec /usr/bin/quickshell "$@"' >/tmp/runtime-bin/quickshell
  chmod +x /tmp/runtime-bin/quickshell
  export PATH="/tmp/runtime-bin:$PATH"
fi
trap 'exec 7>&- 2> /dev/null || true; "$sb" stop; pkill -s 0 -x pipewire-pulse 2> /dev/null || true' EXIT
"$sb" start --shell "$shell" > /dev/null
[[ $("$sb" run printenv LILITH_SOCKET) == "$SANDBOX/run/"* ]]
ipc() { "$sb" run qs -p "$shell" ipc call "$@"; }
if [[ $scenario == music* || $scenario == integration ]]; then
  mkfifo /tmp/mpris.in
  exec 7<> /tmp/mpris.in
  "$sb" run "$mprisd" < /tmp/mpris.in > /tmp/mpris.out 2> /tmp/mpris.err &
  player_pid=$!
fi
for _ in $(seq 100); do ipc panel current > /dev/null 2>&1 && break; sleep 0.1; done
sleep 6
qs=$(pgrep -xo quickshell)
lilith=$(pgrep -xo lilith)
log "shell $shell"
if [[ $scoped == 1 ]]; then
  grep -zqxF "MALLOC_CONF=$policy" "/proc/$qs/environ"
  grep -q 'libjemalloc' "/proc/$qs/maps"
  log "scoped allocator $policy"
fi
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
    ;;
esac

# Sentinel inventories include the shell's children, Lilith and the private audio server.
bench() {
  local profile=warm-idle
  if [[ $1 == cold-* ]]; then profile=cold-idle; fi
  "$sentinel" bench "$res/$1.json" --profile sandbox --sandbox-root 1 --seconds "$2" --interval-ms 1000 \
    --scenario "$profile" --revision shell-tree --conditions "pulse-$scenario-$1-$WLR_RENDERER-scoped$scoped" > "$res/$1.md"
}
if [[ $scenario == integration ]]; then
  trap 'echo "integration failed at $LINENO" >&2; tail -15 "$SANDBOX/shell.log" >&2' ERR
  devices() { ipc probe devices | jq -e "$1" >/dev/null; }
  music() { ipc music now_playing | jq -e "$1" >/dev/null; }
  await() {
    for _ in {1..50}; do if "$@"; then return; fi; sleep .08; done
    log "FAIL timeout $*"
    return 1
  }
  [[ $(ipc audio get_mic_volume) == error* ]]
  mkdir -p /tmp/bin
  ln -s "$PWD/native/target/release/mugen-audio" /tmp/bin/mugen-audio
  await devices '(.sinks | length) == 2 and (.sources | length) == 1'
  log "PASS late audio binary"
  node bluez_output.headset Audio/Sink
  node otherMic Audio/Source/Virtual
  await devices '(.sinks | length) == 3 and (.sources | length) == 2'
  ipc probe defaults bluez_output.headset otherMic
  await devices '.headphones and any(.sinks[]; .isDefault and .name=="bluez_output.headset") and any(.sources[]; .isDefault and .name=="otherMic")'
  [[ $(pa get-default-sink) == bluez_output.headset && $(pa get-default-source) == otherMic ]]
  pa set-sink-volume @DEFAULT_SINK@ 122% 80%
  pa set-sink-mute @DEFAULT_SINK@ 1
  pa set-source-mute @DEFAULT_SOURCE@ 1
  await devices '.muted and .micMuted'
  [[ $(ipc audio get_volume) == 122 ]]
  ipc audio toggle_mute
  ipc audio toggle_mic_mute
  await devices '(.muted or .micMuted) | not'
  [[ $(pa get-sink-mute @DEFAULT_SINK@) == *no && $(pa get-source-mute @DEFAULT_SOURCE@) == *no ]]
  ipc probe twice
  sleep .5
  [[ $(pa get-sink-mute @DEFAULT_SINK@) == *no && $(pa get-source-mute @DEFAULT_SOURCE@) == *no ]]
  [[ $(ipc audio set_mic_volume 54) == 54 ]]
  for v in {1..15}; do pa set-sink-volume @DEFAULT_SINK@ "$v%"; done
  sleep .6
  [[ $(ipc audio get_mic_volume) == 54 && $(ipc audio get_volume) == 15 ]]
  for name in bluez_output.headset otherMic; do
    id=$("${audio_env[@]}" pw-dump | jq -r --arg n "$name" '.[] | select(.info.props["node.name"]==$n) | .id')
    [[ $id =~ ^[0-9]+$ ]]
    "${audio_env[@]}" pw-cli destroy "$id"
  done
  await devices '(.sinks | length) == 2 and (.sources | length) == 1 and (.headphones | not)'
  log "PASS hotplug, monitor filtering, defaults, headphones, channel order, mute, mic, burst"
  pid=$(pgrep -P "$qs" -x mugen-audio)
  kill -KILL "$pid"
  sleep .3
  [[ $(ipc audio get_mic_volume) == error* ]]
  sleep 2.5
  [[ $(pgrep -P "$qs" -xc mugen-audio) == 1 && $(ipc audio get_mic_volume) != error* ]]
  log "PASS audio client crash and reconnect"
  await music '.available and .player=="pulsetest" and .title=="Pulse test" and .artist=="Sandbox" and .duration==600'
  ipc panel open music
  ipc music toggle
  await music '.status=="Paused"'
  ipc probe seek 135
  sleep .4
  music '.position==135'
  [[ $(mpris stats | awk '{print int($NF)}') == 135 ]]
  ipc music next
  await music '.title=="Track 2" and .position==0'
  ipc music previous
  await music '.title=="Pulse test"'
  ipc music toggle
  await music '.status=="Playing"'
  mpris notify-rate 1.5
  sleep 2.5
  err=$(position_error)
  awk -v e="$err" 'BEGIN {exit !(e < 1.7)}'
  log "PASS metadata, controls, paused seek, track and declared rate"
  ipc panel close
  sleep .5
  a=$(mpris stats | awk '{print $2 + $4}')
  sleep 5.5
  b=$(mpris stats | awk '{print $2 + $4}')
  [[ $a == "$b" ]]
  "$sb" run env MPRIS_TEST_NAME=kdeconnect.stub "$mprisd" </dev/null >/dev/null &
  "$sb" run env MPRIS_TEST_NAME=spotify.instance2 "$mprisd" </dev/null >/dev/null &
  second=$!
  sleep .7
  ipc probe players | jq -e 'sort == ["pulsetest", "spotify.instance2"]'
  music '.player=="pulsetest"'
  ipc probe choose spotify.instance2
  await music '.player=="spotify.instance2"'
  kill "$second"
  await music '.player=="pulsetest"'
  kill "$player_pid"
  await music '.available==false'
  "$sb" run env MPRIS_TEST_NO_POSITION=1 "$mprisd" </dev/null >/dev/null &
  await music '.player=="pulsetest" and .title=="Pulse test"'
  ipc panel open music
  ipc probe seek 135
  sleep 2.5
  music '.status=="Playing" and .position==0'
  log "PASS rejected seek without Position, no hidden polling, ignored player, sticky selection, player loss and return"
elif [[ $scenario == resources ]]; then
  sleep 25
  for history in cold warm; do
    if [[ $history == warm ]]; then
      "$sb" run "$PWD/scripts/lilith/panel-warmup.sh" "$shell" 2 > /dev/null
      sleep 30
    fi
    for state in off on released; do
      if [[ $state != off ]]; then ipc caffeine toggle; sleep 1; fi
      want=false
      if [[ $state == on ]]; then want=true; fi
      [[ $(ipc caffeine active) == "$want" ]]
      bench "$history-$state" 3
      snapshot "$history-$state"
    done
  done
elif [[ $scenario == expiry || $scenario == cycles ]]; then
  : # functional scenarios below take their own measurements
else
  # Keep bench and pulse sequential so the observer never measures a second sampler.
  bench inventory 3
  if [[ $scenario == music* ]]; then reads0=$(mpris stats | awk '{print $2 + $4}'); fi
  resident_cost() {
    # Per-thread runtime (ns) and times scheduled. Exclude ephemeral pactl clients,
    # which the shell's reaped child ticks already cover.
    for pid in $(pgrep -P "$qs" -x 'pactl|mugen-audio|dbus-monitor|udevadm' || true); do
      awk -v name="$(cat "/proc/$pid/comm")" '{ns+=$1; sw+=$3} END{print name, ns, sw}' /proc/"$pid"/task/*/schedstat
    done
  }
  # Account separately for work on the other end of the connections. Keep
  # thread IDs so a retired thread cannot silently subtract CPU from the total.
  server_cost() {
    local pid
    for pid in $(pgrep -x 'pipewire|pipewire-pulse|wireplumber|dbus-daemon|mprisd|lilith'); do
      awk -v name="$(cat "/proc/$pid/comm")" '{print name, FILENAME, $1, $3}' /proc/"$pid"/task/*/schedstat
    done
  }
  server_cost > "$res/server-start"
  resident_cost > "$res/resident-start"
  started=$(now)
  "$sentinel" pulse "$qs" --seconds "$seconds" > "$res/pulse.json" &
  capture=$!
  if [[ $scenario == audio ]]; then
    for ((i = 0; i < seconds / 3; i++)); do
      kill -0 "$capture" 2> /dev/null || break
      pa set-sink-volume pulseA "$((30 + (i % 2) * 10))%"
      sleep 3
    done
  elif [[ $scenario == music-events ]]; then
    for ((i = 0; i < seconds / 3; i++)); do
      if ((i % 2 == 0)); then action=next; title="Track 2"; else action=previous; title="Pulse test"; fi
      ipc music "$action"
      sleep 1
      [[ $(ipc music now_playing | jq -r .title) == "$title" ]] || { log "FAIL $action"; exit 1; }
      sleep 2
    done
    reads1=$(mpris stats | awk '{print $2 + $4}')
    log "PASS track changes=$i property reads=$((reads1 - reads0))"
  fi
  wait "$capture"
  resident_cost > "$res/resident-end"
  server_cost > "$res/server-end"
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
      for _ in {1..80}; do seen=$(ipc audio get_volume); [[ $seen == "$v" ]] && break; sleep 0.005; done
      [[ $seen == "$v" ]] || { log "FAIL volume timeout $v"; exit 1; }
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
    log "audio monitors $(pgrep -P "$qs" -cx 'pactl|mugen-audio' || true)" ;;
  music)
    reads1=$(mpris stats | awk '{print $2 + $4}')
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
    # Compare retained render threads and compositor descriptors over three toggles.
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
if grep -q 'Reloading configuration' "$SANDBOX/shell.log"; then
  log "FAIL shell reloaded during measurement"
  exit 1
fi
exit "$failed"
INNER
