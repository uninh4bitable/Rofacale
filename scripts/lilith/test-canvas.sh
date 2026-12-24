#!/usr/bin/env bash
# Headless 1920x1080. Test clients from tests/lilith/clients (built by test-clients.sh).
# scripts/lilith/test-canvas.sh PREFIX
set -euo pipefail
export LILITH_PREFIX="${1:?prefix with bin/lilith}"
tc=$("$(dirname "$0")/test-clients.sh")
sandbox="$(dirname "$0")/sandbox.sh"
out=$(mktemp -d "${TMPDIR:-/tmp}/lilith-canvas.XXXXXXXX")
export SANDBOX="$out/sbx"
pid=
stop_client() {
  if [[ -n "$pid" ]]; then
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    pid=
  fi
}
cleanup() {
  stop_client
  "$sandbox" stop
}
trap cleanup EXIT
ctl() { "$sandbox" run lilithctl "$@"; }
move() { "$sandbox" run "$tc/vinput/target/release/vinput" "wait 10" "$@"; }
expect_pointer() {
  local last
  for _ in {1..40}; do
    last=$(awk '$2 == "enter" || $2 == "motion" || $2 == "LEAVE" {v=$NF} END {print v}' "$out/plock")
    [[ "$last" == "$1" ]] && return
    sleep 0.025
  done
  echo "expected $1, got $last" >&2
  exit 1
}
expect_pixels() {
  local box
  "$sandbox" shot "$out/shot.png"
  box=$(magick "$out/shot.png" -fill white +opaque "#$1" -trim -format '%wx%h%O' info:)
  [[ "$box" == "$2" ]] || { echo "expected $2, got $box" >&2; exit 1; }
}

echo "Canvas test output in $out"
"$sandbox" start
[[ $("$sandbox" run printenv LILITH_SOCKET) == "$SANDBOX"/* ]]
ctl animations off
# Windows open where the pointer is: here that is the middle.
move "move 960 540"
"$sandbox" run "$tc/plock/target/release/plock" none win 20 > "$out/plock" &
pid=$!
sleep 0.5
ctl camera-goto 0 0 0.5
sleep 0.1
expect_pixels 204060 400x300+760+390
# One event per check. An extra motion would hide a one-event lag.
move "move 960 540"
expect_pointer 400.0,300.0
move "move 1010 590"
expect_pointer 500.0,400.0
# Keep the same virtual device until release. Destroying it ends the grab.
move "down" "move 1210 590" "up"
expect_pointer LEAVE
grep -q ' motion 900.0,400.0$' "$out/plock"
move "move 1010 590"
expect_pointer 500.0,400.0
move "move 1160 590"
expect_pointer LEAVE
move "move 1300 590"
expect_pointer LEAVE
# Stationary pointer while the window moves underneath it.
move "move 675 495"
ctl camera-goto 180 -120 0.75
expect_pointer 200.0,120.0
ctl camera-goto -360 220 0.3
expect_pointer LEAVE
move "move 1068 474"
expect_pointer 400.0,300.0
ctl camera-goto 0 0 1
expect_pointer 508.0,234.0
stop_client
echo "PASS pointer, implicit grab, border, background and camera changes"

ctl place -724 1036 808 608
"$sandbox" run env PLOCK_TEAR=1 "$tc/plock/target/release/plock" none win 10 > "$out/plock" &
pid=$!
sleep 0.5
grep -q 'geom=-724,1036 808x608' < <(ctl debug)
ctl camera-goto -1280 800 0.5
move "move 960 540"
expect_pointer 400.0,300.0
move "move 1300 540"
expect_pointer LEAVE
stop_client
ctl camera-goto 0 0 1
echo "PASS negative geometry with continuous redraw"

# popkeep creates a 120x80 popup centred at (50,50) on a 400x300 surface,
# destroys the role before the surface, then keeps the connection alive.
move "move 960 540"
"$sandbox" run "$tc/popkeep/target/release/popkeep" 4 > "$out/popup" &
pid=$!
for _ in {1..80}; do
  grep -q 'popup mapped' "$out/popup" && break
  sleep 0.025
done
grep -q 'popup mapped' "$out/popup"
ctl camera-goto 0 0 0.5
sleep 0.1
expect_pixels e0c040 60x40+855+470
ctl camera-goto -160 80 1
sleep 0.1
expect_pixels e0c040 120x80+910+320
sleep 1.5
grep -q 'popup role destroyed' "$out/popup"
ctl camera-goto 0 0 1
ctl debug > "$out/debug"
echo "PASS popup anchoring and role destruction"
