#!/usr/bin/env bash
# A new window opens where the pointer is: around it, all of it in view, at every zoom, also over another
# window, which makes room. What names a place gets that place.
# scripts/lilith/test-spawn-pointer.sh PREFIX
set -euo pipefail
export LILITH_PREFIX="${1:?prefix with bin/lilith}"
dir=$(cd "$(dirname "$0")" && pwd)
tc=$("$dir/test-clients.sh")
sb="$dir/sandbox.sh"
out=$(mktemp -d "${TMPDIR:-/tmp}/lilith-pointer.XXXXXXXX")
export SANDBOX="$out/sbx"
pids=()
trap 'kill "${pids[@]}" 2>/dev/null || true; "$sb" stop' EXIT
ctl() { "$sb" run lilithctl "$@"; }
move() { "$sb" run "$tc/vinput/target/release/vinput" "wait 10" "$@"; }
fail() { echo "FAIL $*" >&2; ctl debug >&2; exit 1; }
open() {
  PLOCK_APP_ID="$1" "$sb" run "$tc/plock/target/release/plock" none win 20 >"$out/$1" &
  pids+=($!)
  for _ in {1..60}; do
    ctl state | jq -e --arg a "$1" 'any(.clients[]; .app_id == $a)' >/dev/null && return
    sleep 0.05
  done
  fail "$1 did not open"
}
shut() {
  kill "${pids[@]}" 2>/dev/null || true
  wait "${pids[@]}" 2>/dev/null || true
  pids=()
  for _ in {1..60}; do
    ctl state | jq -e '.clients == []' >/dev/null && return
    sleep 0.05
  done
  fail "a window is left"
}
# What is seen of the window: WIDTHxHEIGHT+X+Y.
seen() {
  sleep 0.15
  "$sb" shot "$out/shot.png"
  magick "$out/shot.png" -fuzz 1% -fill white +opaque '#204060' -trim -format '%wx%h%O' info:
}
at() {
  local box
  box=$(seen)
  [[ "$box" == "$2" ]] || fail "$1: expected $2, got $box"
}

echo "Pointer test output in $out"
"$sb" start
[[ $("$sb" run printenv LILITH_SOCKET) == "$SANDBOX"/* ]]
ctl animations off
move 'move 1200 640'
open one
at 'around the pointer' 800x600+800+340
shut
# In a corner it is as near to the pointer as it gets with all of it in view, so the pointer is in it.
move 'move 3 2'
open one
at 'in the first corner' 800x600+4+4
shut
move 'move 1917 1078'
open one
at 'in the last corner' 800x600+1116+476
shut
# On the canvas it is the same place, wherever the camera is.
ctl camera-goto 700 -400 0.5
sleep 0.1
move 'move 500 300'
open one
at 'at half the size, elsewhere' 400x300+300+150
shut
ctl camera-goto 0 0 1
sleep 0.1
# Over another window: the new one stays where the pointer is, and has the focus when that moves on.
move 'move 960 540'
open one
move 'move 760 440'
open two
for _ in {1..80}; do
  grep -q 'inertia=1' <<<"$(ctl debug)" || break
  sleep 0.05
done
ctl state >"$out/state"
jq -e '(.clients[] | select(.app_id == "one")) as $a | (.clients[] | select(.app_id == "two")) as $b
  | ($b.x + $b.width / 2 - 760 | fabs) <= 1 and ($b.y + $b.height / 2 - 440 | fabs) <= 1
  and ($a.x >= $b.x + $b.width or $a.x + $a.width <= $b.x or $a.y >= $b.y + $b.height or $a.y + $a.height <= $b.y)' \
  "$out/state" >/dev/null || fail 'the other one makes room'
move 'move 764 444'
ctl state | jq -e '.clients[] | select(.app_id == "two") | .focused' >/dev/null || fail 'focus'
shut
# A place that somebody asked for comes first.
ctl place 100 120 640 480
open one
ctl state | jq -e '.clients[0] | [.x, .y, .width, .height] == [100, 120, 640, 480]' >/dev/null || fail 'an asked place'
shut
echo 'ok new windows open where the pointer is'
