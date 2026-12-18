#!/usr/bin/env bash
# Headless regression. Pass a private prefix and optionally "x11" for the Xwayland run.
set -euo pipefail
export LILITH_PREFIX="${1:?prefix with bin/lilith}"
dir=$(cd "$(dirname "$0")" && pwd)
tc=$("$dir/test-clients.sh")
sandbox="$dir/sandbox.sh"
out=$(mktemp -d "${TMPDIR:-/tmp}/lilith-navigation.XXXXXXXX")
export SANDBOX="$out/sbx"
echo "Navigation logs in $out"
pids=()
cleanup() {
  local p
  for p in "${pids[@]}"; do kill "$p" 2>/dev/null || true; done
  wait || true
  "$sandbox" stop
}
trap cleanup EXIT
run() { "$sandbox" run "$@"; }
ctl() { run lilithctl "$@"; }
keys() { run "$tc/vinput/target/release/vinput" "wait 10" "$@"; }
fail() { echo "FAIL $*" >&2; ctl debug >&2; exit 1; }
await() {
  for _ in {1..50}; do
    "$@" && return
    sleep 0.03
  done
  fail "$@"
}
focus() { grep -q "^kbfocus=window:$1 " <<<"$(ctl debug)"; }
camera() {
  ctl camera | jq -e --argjson x "$1" --argjson y "$2" --argjson z "${3:-1}" '
    .x == $x and .y == $y and .zoom == $z' >/dev/null
}
game() {
  ctl state | jq -e --argjson shown "$1" '
    .clients[] | select(.app_id == "plock" and .fullscreen) |
    .fullscreen and .width == 1920 and .height == 1080 and
    .focused == $shown and .fullscreen_presented == $shown' >/dev/null
}
terminal() {
  ctl camera-goto "$2" "$3" 1
  # shellcheck disable=SC2016 # The child reads the keystroke inside the terminal.
  "$sandbox" run foot -a "$1" -e bash -c '
    read -r -n 1 key && echo "$key" > "$1"
    exec sleep 120
  ' _ "$out/$1.key" >"$out/$1" 2>&1 &
  pids+=("$!")
  await focus "$1"
}
"$sandbox" start
[[ $(run printenv LILITH_SOCKET) == "$SANDBOX"/* ]]
ctl animations off
keys "move 960 540"
terminal west -1600 0
ctl camera-goto -1600 0 0.75
ctl mark save 1
terminal north 0 -1600
terminal south 0 1600
terminal east 1600 0
ctl mark save 3
ctl camera-goto 0 0 1
ctl mark save 2
# A window underneath the game must not inherit a pressed-button grab mid-switch.
"$sandbox" run "$tc/plock/target/release/plock" none win 120 >"$out/under" 2>&1 &
under=$!
under_index=${#pids[@]}
pids+=("$under")
await grep -q ' enter' "$out/under"
"$sandbox" run "$tc/plock/target/release/plock" lock fs 120 >"$out/game" 2>&1 &
pids+=("$!")
await grep -q ' locked' "$out/game"
keys "down" "key super+left" "wait 60" "rel 40 0 4" "up"
await focus west
await camera -1600 0
if grep -q ' rel ' "$out/under"; then fail "stale implicit grab under game"; fi
kill "$under"
wait "$under" || true
unset "pids[$under_index]"
game false || fail "fullscreen changed, or game still presented"
await grep -q ' UNLOCKED' "$out/game"
keys "key f" "rel 60 0 3"
await test -s "$out/west.key"
grep -qx f "$out/west.key" || fail "typing in focused terminal"
if grep -q ' rel ' "$out/game"; then fail "hidden game received motion"; fi
# A held button must not let the old window keep relative motion on return.
keys "down" "key super+right" "rel 60 0 3" "up"
await focus plock
await camera 0 0
await grep -q ' rel ' "$out/game"
game true || fail "game did not return"
for pair in 'up north down' 'down south up' 'right east left'; do
  read -r go target back <<<"$pair"
  keys "key super+$go"
  await focus "$target"
  keys "key super+$go" # No further target.
  focus "$target" || fail "empty direction"
  keys "key super+$back"
  await focus plock
  game true || fail "lost game on $back"
done
echo "PASS arrows, absent target, lock and relative motion"
keys "key super+1"
await focus west
await camera -1600 0 0.75
keys "key super+2"
await focus plock
keys "key super+3"
await focus east
ctl fullscreen
keys "key super+left"
await focus plock
ctl state | jq -e '[.clients[] | select(.fullscreen)] | length == 2' >/dev/null || fail "two games"
keys "key super+3"
await focus east
keys "key super+2"
await focus plock
terminal extra 3200 0
game false || fail "opening a window cancelled fullscreen"
keys "key super+left"
await focus east
ctl animations on
keys "key super+left" "key super+left" "key super+right" "key super+right" "key super+left"
await focus plock
await camera 0 0
game true || fail "rapid navigation"
echo "PASS marks 1/2/3, multiple fullscreen clients, map and rapid reversal"
keys "key super+left"
await focus west
kill "${pids[0]}"
wait "${pids[0]}" || true
unset 'pids[0]'
await focus plock
keys "key super+1" # The bookmark survives the terminal.
await camera -1600 0 0.75
game false || fail "closed target caught focus"
keys "key super+right"
await focus plock
await camera 0 0 0.75
await grep -q 'fullscreen=true activated=false' "$out/game"
awk '
  $2 == "configure" && /fullscreen=true/ { seen=1 }
  seen && $2 == "configure" && ($3 != "1920x1080" || !/fullscreen=true/) { exit 1 }
  $2 == "locked" { locks++ }
  $2 == "UNLOCKED" { unlocks++ }
  END { if (!seen || unlocks < 4 || locks != unlocks + 1) exit 1 }
' "$out/game" || fail "unexpected xdg configure or pointer lock history"
echo "PASS close mid-pan, empty canvas, continuous native fullscreen"
if [[ ${2:-} == x11 ]]; then
  ctl animations off
  ctl camera-goto -1600 0 1
  run xprop -root _NET_SUPPORTED >/dev/null
  "$sandbox" run "$tc/xgrab/target/release/xgrab" ewmh confine 40 >"$out/x11" 2>&1 &
  pids+=("$!")
  await grep -q grabbed "$out/x11"
  xstate() { grep -q _NET_WM_STATE_FULLSCREEN <<<"$(run xprop -name xgrab _NET_WM_STATE)"; }
  await xstate
  keys "key super+right"
  await focus plock
  xstate || fail "lost X11 fullscreen"
  keys "key super+left"
  xfocus() { ctl activewindow | jq -e '.x11 and .fullscreen and .width == 1920 and .height == 1080' >/dev/null; }
  await xfocus
  xstate || fail "lost X11 fullscreen on return"
  echo "PASS Xwayland EWMH fullscreen"
fi
