#!/usr/bin/env bash
# Window physics in the headless 1920x1080 sandbox: drag shoves, spawn evictions, the
# exclusions and a throw from 0030. A fresh sandbox per scenario.
#   scripts/lilith/test-physics.sh PREFIX [SCENARIO...]
# With no SCENARIO, all of them run, then spawn, twice, burst and close again with animations
# on. "region" is not in that list: it needs a build with spawninteractive = 1.
# Clients: plock and vinput from tests/lilith/clients (test-clients.sh); quickshell for a
# shell window.
set -euo pipefail
export LILITH_PREFIX="${1:?prefix with bin/lilith}"
shift
tc=$("$(dirname "$0")/test-clients.sh")
sandbox="$(dirname "$0")/sandbox.sh"
out=$(mktemp -d "${TMPDIR:-/tmp}/lilith-physics.XXXXXXXX")
export WLR_RENDERER="${WLR_RENDERER:-pixman}" QT_QUICK_BACKEND=software
pids=()
gpid=
cleanup() {
  local p
  for p in "${pids[@]}" $gpid; do kill "$p" 2> /dev/null || true; done
  wait 2> /dev/null || true
  pids=()
  gpid=
  "$sandbox" stop
}
trap cleanup EXIT
ctl() { "$sandbox" run lilithctl "$@"; }
# "x y w h" per window, oldest first.
geoms() {
  ctl debug | awk '/^client/ {
    for (i = 1; i <= NF; i++) if ($i ~ /^geom=/) { g = $i; s = $(i + 1) }
    sub("geom=", "", g); split(g, a, ","); split(s, b, "x"); l[n++] = a[1] " " a[2] " " b[1] " " b[2]
  } END { for (i = n - 1; i >= 0; i--) print l[i] }'
}
# "x" or "x y" of window N (0 = oldest).
at() { geoms | awk -v n="$1" -v f="${2:-1}" 'NR == n + 1 { print (f == 2 ? $1 " " $2 : $1) }'; }
clock() { ctl debug | awk '/^mon/ { for (i = 1; i <= NF; i++) if (sub("^inertia=", "", $i)) print $i }'; }
win() { # win [X Y W H]: one plock window, placed or centred
  local n
  n=$(geoms | wc -l)
  [[ -n "${1:-}" ]] && ctl place "$@"
  "$sandbox" run "$tc/plock/target/release/plock" none win 60 > /dev/null 2>&1 &
  pids+=($!)
  for _ in {1..80}; do (($(geoms | wc -l) > n)) && return; sleep 0.025; done
  fail "window $n did not map"
}
# A gesture runs in the background: destroying its virtual devices would end the grab.
gesture() { "$sandbox" run "$tc/vinput/target/release/vinput" "$@" & gpid=$!; }
finish() { wait "$gpid"; gpid=; }
rest() {
  for _ in {1..160}; do [[ "$(clock | sort -u)" == 0 ]] && return; sleep 0.05; done
  fail "inertia clock never returned to zero"
}
fail() { echo "FAIL $scenario: $*" >&2; geoms >&2; exit 1; }
check() { local why=$1; shift; "$@" || fail "$why"; }
# No two windows overlap, except the pairs given as "i-j".
apart() {
  geoms | awk -v allow=" $* " '{ x[NR-1] = $1; y[NR-1] = $2; w[NR-1] = $3; h[NR-1] = $4; n = NR }
    END { for (i = 0; i < n; i++) for (j = i + 1; j < n; j++)
      if (x[i] < x[j] + w[j] && x[j] < x[i] + w[i] && y[i] < y[j] + h[j] && y[j] < y[i] + h[i] \
          && index(allow, " " i "-" j " ") == 0) { print "overlap " i "-" j; bad = 1 }
      exit bad }' >&2
}
is() { [[ "$1" == "$2" ]] || { echo "  got '$1', want '$2'" >&2; return 1; }; }
ge() { (($1 >= $2)) || { echo "  got $1, want >= $2" >&2; return 1; }; }
within() { (($1 >= $2 && $1 <= $3)) || { echo "  got $1, want $2..$3" >&2; return 1; }; }
start() {
  export SANDBOX="$out/$scenario"
  local outputs=1
  [[ $scenario == monitors ]] && outputs=2
  # vinput's absolute positions are scaled from this extent onto the whole layout.
  export VINPUT_EXTENT="$((1920 * outputs))x1080"
  SANDBOX_OUTPUTS=$outputs "$sandbox" start > /dev/null
  ctl animations "${1:-off}" > /dev/null
  "$sandbox" run "$tc/vinput/target/release/vinput" "move 30 30"
}

run() {
  scenario=$1
  start "${2:-off}"
  case "$scenario" in
    drag) # a fast push through a row, held: the hand stays on the pointer, the row is shoved
      win 60 290 270 260; win 480 290 270 260; win 790 290 270 260
      gesture "move 170 420" "mods 64" "wait 20" "down" "rel 300 0 30 8" "wait 800" "up" "mods 0"
      sleep 0.75
      check "held window left the pointer" is "$(at 0 2)" "360 290"
      check "row overlaps while held" apart
      check "middle window not shoved" ge "$(at 1)" 630
      finish; rest
      check "row overlaps at rest" apart
      check "shoved window did not glide on" ge "$(at 1)" 700 ;;
    zoom) # the same push at half zoom, with half the pointer travel
      win 60 290 270 260; win 480 290 270 260
      ctl camera-goto 0 0 0.5 > /dev/null; sleep 0.2
      gesture "move 565 480" "mods 64" "wait 20" "down" "rel 150 0 30 8" "wait 800" "up" "mods 0"
      sleep 0.75
      check "held window left the pointer at zoom 0.5" is "$(at 0 2)" "360 290"
      check "overlap while held" apart
      finish; rest
      check "overlap at rest" apart
      check "zoom changed the shove" within "$(at 1)" 880 940 ;;
    slow) # a slow push moves the neighbour by the push and barely more
      win 60 290 270 260; win 340 290 270 260
      gesture "move 170 420" "mods 64" "wait 20" "down" "rel 60 0 60 16" "wait 1500" "up" "mods 0"
      sleep 1.8
      check "slow push" within "$(at 1)" 390 410
      finish; rest
      check "slow push glided away" within "$(at 1)" 390 410 ;;
    magnet) # through the magnet zone into a push: the hand never steps back, nothing overlaps
      win 60 290 270 260; win 400 290 270 260
      gesture "move 170 420" "mods 64" "wait 20" "down" "rel 120 0 60 16" "rel 0 30 15 16" "wait 300" "up" "mods 0"
      while kill -0 "$gpid" 2> /dev/null; do geoms | awk 'NR <= 2 { printf "%s ", $1 } END { print "" }'; done > "$out/samples"
      finish
      # shellcheck disable=SC2016 # an awk program
      check "hand stepped back or overlapped while shoving" awk 'NF == 2 { if (n++ && $1 < p) bad = 1; if ($2 < $1 + 270) bad = 1; p = $1 }
        END { exit bad || n < 20 }' "$out/samples"
      rest
      check "hand left the pointer" is "$(at 0 2)" "180 320" ;;
    over) # Super+Ctrl moves over the others without pushing
      win 60 290 270 260; win 480 290 270 260
      gesture "move 170 420" "mods 68" "wait 20" "down" "rel 300 0 30 8" "wait 800" "up" "mods 0"
      sleep 0.75
      check "Super+Ctrl pushed" is "$(at 1 2)" "480 290"
      check "held window left the pointer" is "$(at 0 2)" "360 290"
      finish; rest ;;
    thin) # one 500 px event across a 12 px window: carried, not tunnelled
      win 60 290 270 260; win 400 380 12 60
      gesture "move 170 420" "mods 64" "wait 20" "down" "wait 20" "rel 500 0 1" "wait 800" "up" "mods 0"
      sleep 0.6
      check "thin window tunnelled" is "$(at 1 2)" "830 380"
      finish; rest ;;
    throw) # 0030: a flick that only collides after release
      win 60 290 270 260; win 480 290 270 260; win 790 290 270 260
      "$sandbox" run "$tc/vinput/target/release/vinput" "move 170 420" "mods 64" "wait 20" "down" "rel 90 0 6" "up" "mods 0"
      rest
      check "throw did not carry the row" ge "$(at 2)" 860
      check "throw overlaps" apart ;;
    spawn) # an identical window opens over one: it stays, the old one glides out of it
      win
      local first
      first=$(at 0 2)
      win
      : > "$out/track"
      for _ in 1 2 3 4 5 6; do sleep 0.05; at 0 2 >> "$out/track"; done
      rest
      check "new window moved" is "$(at 1 2)" "$first"
      check "evicted window overlaps" apart
      # shellcheck disable=SC2016 # an awk program
      check "eviction jumped instead of gliding" awk '{ y[NR] = $2 } END { for (i = 2; i <= NR; i++) if (y[i] <= y[i-1]) exit 1; exit NR < 6 }' "$out/track"
      check "eviction distance" is "$(at 0 2)" "556 844" ;;
    partial) # a new window over the left of one: it leaves right and pushes its neighbour
      win 600 300 300 200; win 905 300 200 200
      win 400 250 260 300
      rest
      check "partial eviction" is "$(at 0 2) $(at 1 2) $(at 2 2)" "660 300 960 300 400 250" ;;
    multi) # a new window over three at once
      win 300 200 400 300; win 750 350 300 300; win 350 600 300 200; win 1060 360 200 200
      win 560 300 500 350
      rest
      check "new window moved" is "$(at 4 2)" "560 300"
      check "overlap after a multiple eviction" apart ;;
    twice) # two windows open at the same place in quick succession
      win 700 300 400 300
      win 650 280 420 320; win 650 280 420 320
      rest
      check "overlap after two quick spawns" apart
      check "second window moved" is "$(at 2 2)" "650 280" ;;
    burst) # seven centred windows opened 150 ms apart, as a quick run of Super+Return does
      for _ in {1..7}; do
        "$sandbox" run "$tc/plock/target/release/plock" none win 60 > /dev/null 2>&1 &
        pids+=($!)
        sleep 0.15
      done
      for _ in {1..120}; do (($(geoms | wc -l) >= 7)) && break; sleep 0.05; done
      rest
      geoms > "$out/burst.geoms"
      check "overlap after a burst of new windows" apart ;;
    close) # the window leaving closes halfway: the scene settles and the rest is untouched
      win 556 600 808 608
      win 1500 60 300 120
      win 556 236 808 608
      sleep 0.2
      [[ "$(clock)" == 1 ]] || fail "eviction was not running when the window closed"
      kill "${pids[0]}"
      for _ in {1..40}; do (($(geoms | wc -l) == 2)) && break; sleep 0.05; done
      rest
      check "a window still mapped after its client exited" is "$(geoms | wc -l)" 2
      check "unrelated window moved" is "$(at 0 2)" "1500 60"
      check "new window moved" is "$(at 1 2)" "556 236"
      win
      rest
      check "overlap after a spawn following the close" apart ;;
    region) # needs a build with spawninteractive = 1: nothing moves while the region is
      # drawn; the window then keeps the region and pushes what it covers. A plain click
      # (too small a region) shows the window where it mapped, and it pushes too.
      win 556 236 808 608
      "$sandbox" run "$tc/plock/target/release/plock" none win 60 > /dev/null 2>&1 &
      pids+=($!)
      for _ in {1..80}; do (($(geoms | wc -l) == 2)) && break; sleep 0.025; done
      sleep 0.3
      check "moved while the region was not drawn yet" is "$(at 0 2) $(clock)" "556 236 0"
      "$sandbox" run "$tc/vinput/target/release/vinput" "move 700 300" "down" "rel 400 300 25 8" "up"
      rest
      check "the window did not keep its region" is "$(geoms | sed -n 2p)" "700 300 400 300"
      check "overlap after a drawn region" apart
      "$sandbox" run "$tc/plock/target/release/plock" none win 60 > /dev/null 2>&1 &
      pids+=($!)
      for _ in {1..80}; do (($(geoms | wc -l) == 3)) && break; sleep 0.025; done
      sleep 0.3
      "$sandbox" run "$tc/vinput/target/release/vinput" "move 960 540" "click"
      rest
      check "overlap after a click instead of a region" apart ;;
    monitors) # two outputs side by side, each with its own canvas and inertia clock
      "$sandbox" run "$tc/vinput/target/release/vinput" "move 2800 500"
      for _ in {1..7}; do
        "$sandbox" run "$tc/plock/target/release/plock" none win 60 > /dev/null 2>&1 &
        pids+=($!)
        sleep 0.15
      done
      for _ in {1..120}; do (($(geoms | wc -l) >= 7)) && break; sleep 0.05; done
      rest
      check "overlap after a burst on the second output" apart
      check "the newest window left the second output's centre" is "$(at 6 2)" "2476 236"
      local second
      second=$(geoms | tr '\n' ' ')
      "$sandbox" run "$tc/vinput/target/release/vinput" "move 500 500"
      win 60 290 270 260; win 480 290 270 260
      gesture "move 170 420" "mods 64" "wait 20" "down" "rel 300 0 30 8" "wait 800" "up" "mods 0"
      sleep 0.75
      check "held window left the pointer on the first output" is "$(at 7 2)" "360 290"
      check "the first output's neighbour was not shoved" ge "$(at 8)" 630
      finish; rest
      check "the second output's windows moved" is "$(geoms | head -7 | tr '\n' ' ')" "$second" ;;
    stale) # Super+click on a fullscreen window starts no grab: afterwards that window
      # must still be pushed like any other, not held as a fixed obstacle
      win 556 236 808 608
      "$sandbox" run "$tc/vinput/target/release/vinput" "move 960 540" "mods 64" "wait 20" "down" "rel 40 0 4 8" "wait 300" "up" "mods 0"
      rest
      local was
      was=$(at 0 2)
      ctl fullscreen > /dev/null
      sleep 0.3
      "$sandbox" run "$tc/vinput/target/release/vinput" "move 960 540" "mods 64" "wait 20" "click" "mods 0"
      ctl fullscreen > /dev/null
      sleep 0.3
      check "fullscreen was not left" is "$(at 0 2)" "$was"
      win 556 236 808 608
      rest
      check "overlap with the window Super+clicked in fullscreen" apart ;;
    quiet) # stacked on purpose, then camera moves and a focus click: nothing moves
      win 60 290 270 260; win 480 290 270 260
      "$sandbox" run "$tc/vinput/target/release/vinput" "move 170 420" "mods 68" "wait 20" "down" "rel 300 0 30 8" "wait 150" "up" "mods 0"
      rest
      local before
      before=$(geoms | tr '\n' ' ')
      ctl zoomfit > /dev/null; sleep 0.8; ctl home > /dev/null; sleep 0.9
      "$sandbox" run "$tc/vinput/target/release/vinput" "move 500 400" "click" "wait 200"
      rest
      check "a camera move or focus change pushed" is "$(geoms | tr '\n' ' ')" "$before" ;;
    shell) # a shell window opens over a window without moving it, and the hand passes over it
      cat > "$out/shell.qml" << 'EOF'
import Quickshell
import QtQuick
FloatingWindow { implicitWidth: 400; implicitHeight: 300; color: "#203040" }
EOF
      win 760 340 400 400
      "$sandbox" run quickshell -p "$out/shell.qml" > "$out/qs.log" 2>&1 &
      pids+=($!)
      for _ in {1..120}; do (($(geoms | wc -l) >= 2)) && break; sleep 0.05; done
      sleep 0.3; rest
      check "shell window pushed a window" is "$(at 0 2)" "760 340"
      local shellwin
      shellwin=$(at 1 2)
      gesture "move 1100 700" "mods 64" "wait 20" "down" "rel -200 0 40 8" "wait 300" "up" "mods 0"
      finish; rest
      check "the hand pushed the shell window" is "$(at 1 2)" "$shellwin" ;;
    *) fail "unknown scenario" ;;
  esac
  cleanup
  echo "PASS $scenario"
}

echo "Physics test output in $out"
all=(drag zoom slow magnet over thin throw spawn partial multi twice burst close stale quiet shell)
for s in "${@:-${all[@]}}"; do run "$s"; done
# The open animation makes the new window a body while its copy animates.
if (($# == 0)); then
  for s in spawn twice burst close; do run "$s" on; done
fi
