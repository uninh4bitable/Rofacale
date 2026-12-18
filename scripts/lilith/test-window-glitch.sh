#!/usr/bin/env bash
# Exercise the actual scene on an isolated output. Only local probe windows.
set -euo pipefail
dir=$(cd "$(dirname "$0")" && pwd)
tc=$("$dir/test-clients.sh")
sb="$dir/sandbox.sh"
out=$(mktemp -d "${TMPDIR:-/tmp}/lilith-glitch.XXXXXXXX")
export SANDBOX="$out/sbx" LILITH_PREFIX="${1:?candidate prefix}"
export LILITH_PALETTE="$out/palette"
printf 'accent = #24ff54\nurgent = #ff1010\n' > "$LILITH_PALETTE"
echo "Glitch logs in $out"
pids=()
cleanup() {
  for pid in "${pids[@]}"; do kill "$pid" 2>/dev/null || true; done
  "$sb" stop
}
trap cleanup EXIT
"$sb" start
run() { "$sb" run "$@"; }
ctl() { run lilithctl "$@"; }
[[ $(run printenv LILITH_SOCKET) == "$SANDBOX"/* ]]
fail() { echo "FAIL $*" >&2; ctl debug >&2; exit 1; }
expect() {
  for _ in {1..40}; do
    grep -Eq "$1" <<<"$(ctl debug)" && return
    sleep 0.02
  done
  fail "$1"
}
quiet() { expect '^windowfx open=0 close=0 nodes=0 buffers=0$'; }
win() {
  "$sb" run "$tc/plock/target/release/plock" none win 60 >"$out/p$1" 2>&1 &
  pids+=("$!")
}
ctl animations on
win 1
expect '^windowfx open=1 close=0 .*buffers=([5-9][0-9]|1[0-9][0-9])$'
"$sb" shot "$out/open.png"
quiet
"$sb" shot "$out/steady.png"
printf 'accent = #e52aff\nurgent = #ff1010\n' > "$LILITH_PALETTE"
ctl reload-colors
kill "${pids[0]}"
expect '^windowfx open=0 close=1 .*buffers=[1-9][0-9]+'
sleep 0.14
"$sb" shot "$out/close.png"
quiet
# Inspect the interior of the solid blue test window, excluding its frame.
# Neither probe accent occurs in the client. The urgent colour is unrelated.
pixels() {
  magick "$out/$1.png" -crop 560x400+680+340 +repage -fx "$2 ? 1 : 0" -format '%[fx:round(mean*w*h)]' info:
}
green='g-r>0.3 && g-b>0.15'
violet='b-g>0.25 && r-g>0.22'
(( $(pixels open "$green") > 500 && $(pixels close "$violet") > 500 )) || fail "fragment accent"
(( $(pixels steady "$green") == 0 && $(pixels close "$green") == 0 )) || fail "stale tint"
echo "ok content fragmentation, clean reveal, palette reload during window lifetime"
win 2
win 3
expect '^windowfx open=2'
kill "${pids[1]}"
expect '^windowfx open=1 close=1'
ctl animations off
grep -q '^windowfx open=0 close=0 nodes=0 buffers=0$' <<<"$(ctl debug)" || fail "Game Mode"
win 4
expect '^client plock .*opening=0'
quiet
kill "${pids[2]}" "${pids[3]}"
sleep 0.06
quiet
echo "ok concurrent transitions, interruption, Game Mode"
run xprop -root _NET_SUPPORTED >/dev/null
ctl camera-goto -810 230 0.55
ctl animations on
"$sb" run "$tc/xpick/target/release/xpick" win probe 800 600 45 3060c0 0 >"$out/probe" 2>&1 &
pids+=("$!")
expect '^windowfx open=1'
run "$tc/vinput/target/release/vinput" 'move 943 540' 'wait 30' 'move 960 540' click
quiet
grep -Eq 'probe press 1 (399|400|401),(299|300|301)' "$out/probe" || fail "X11 click at zoom"
kill "${pids[4]}"
expect '^windowfx open=0 close=1'
ctl camera-goto 250 110 0.75
quiet
sleep 1
seqno() { ctl debug | sed -n 's/.*commit_seq=\([0-9]*\).*/\1/p'; }
a=$(seqno)
sleep 1
b=$(seqno)
echo "ok X11 click, camera, idle commits $((b - a))"
((b - a < 5)) || fail "idle redraw"
# The underlying test client uses the existing collision exemption to
# stay put. A closing fragment must shield the press, then give the
# stationary pointer back when the last fragment disappears.
ctl animations off
ctl camera-goto 0 0 1
run "$tc/vinput/target/release/vinput" 'move 960 540'
PLOCK_APP_ID=org.quickshell win 6
expect '^client org.quickshell '
sleep 0.08
win 7
expect '^client plock '
sleep 0.08
grep -q ' LEAVE' "$out/p6" || fail "underlying probe lacks focus history"
ctl animations on
kill "${pids[-1]}"
expect '^windowfx open=0 close=1 '
run "$tc/vinput/target/release/vinput" down "wait 320" up
quiet
sleep 0.08
if grep -q ' button ' "$out/p6"; then fail "click through closing window"; fi
[[ $(grep -c ' enter ' "$out/p6") -ge 2 ]] || fail "stationary pointer after close"
ctl animations off
kill "${pids[-2]}"
echo "ok closing shield and stationary focus"
