#!/usr/bin/env bash
# Real compositor and protocol clients, with a private PATH. Never invoke the desktop chat apps.
set -euo pipefail
dir=$(cd "$(dirname "$0")" && pwd)
tc=$("$dir/test-clients.sh")
out=$(mktemp -d "${TMPDIR:-/tmp}/lilith-special.XXXXXXXX")
echo "Special logs in $out"
export SANDBOX="$out/sbx" LILITH_PREFIX="$out" LILITH_SPECIAL=overlay SPECIAL_LOG="$out" TC="$tc" MOCK="${2:-wayland}"
mkdir "$out/bin"
ln -s "$(realpath -e "${1:?candidate prefix}/bin/lilith")" "$out/bin/lilith"
cat >"$out/bin/overlay" <<'MOCK'
#!/bin/bash
set -eu
echo "$$" >>"$SPECIAL_LOG/launch"
sleep 0.24
if [[ $MOCK == x11 ]]; then
  exec "$TC/xpick/target/release/xpick" win overlay 800 600 90 30c060 0 100,100,120,80 >>"$SPECIAL_LOG/app" 2>&1
fi
export PLOCK_APP_ID=overlay
exec "$TC/plock/target/release/plock" none win 90 >>"$SPECIAL_LOG/app" 2>&1
MOCK
# shellcheck disable=SC2016 # The child records an unexpected launch.
printf '#!/bin/bash\necho unexpected >>"$SPECIAL_LOG/duplicate"\n' >"$out/bin/duplicate"
chmod +x "$out/bin/"{overlay,duplicate}
sb="$dir/sandbox.sh"
pids=()
cleanup() {
  for pid in "${pids[@]}"; do kill "$pid" 2>/dev/null || true; done
  "$sb" stop
}
trap cleanup EXIT
"$sb" start
run() { "$sb" run "$@"; }
[[ $(run printenv LILITH_SOCKET) == "$SANDBOX"/* ]]
[[ $(run which overlay) == "$out/bin/overlay" ]]
ctl() { run lilithctl "$@"; }
keys() { run "$tc/vinput/target/release/vinput" "wait 10" "$@"; }
fail() { echo "FAIL $*" >&2; ctl state >&2; ctl debug >&2; exit 1; }
check() { ctl state | jq -e "$1" >/dev/null; }
await() {
  for _ in {1..60}; do
    "$@" && return
    sleep 0.035
  done
  fail "$@"
}
shown() { check '.special_visible and .special.focused and .special.tags == 0 and all(.clients[]; .app_id != "overlay")'; }
hidden() { check '(.special_visible == false) and (.special.focused == false)'; }
game() { check 'any(.clients[]; .app_id=="plock" and .fullscreen and .fullscreen_presented and .width==1920 and .height==1080)'; }
ctl animations off
keys 'move 960 540'
"$sb" run "$tc/plock/target/release/plock" lock fs 100 > "$out/game" 2>&1 &
pids+=("$!")
await grep -q ' locked' "$out/game"
keys 'key super+d' 'key super+d' 'key super+d'
await shown
await game
await grep -q UNLOCKED "$out/game"
[[ $(wc -l <"$out/launch") == 1 && ! -e "$out/duplicate" ]] || fail duplicate
echo "ok launch, fullscreen, unlock"
sleep 0.4
keys 'move 860 440' 'wait 60' click 'move 10 10' click
if [[ $MOCK == x11 ]]; then
  await grep -q 'overlay press 1 300,200' "$out/app"
  keys 'move 700 380' 'wait 60' click
  await grep -q 'overlay.menu press 1 40,40' "$out/app"
else
  await grep -q 'motion 300.0,200.0' "$out/app"
  await grep -q 'button 272 .*Pressed' "$out/app"
fi
if grep -qE ' button | rel ' "$out/game"; then fail leak; fi
keys 'key super+d'
await hidden
await game
await check '.clients[0].focused'
await test "$(grep -c ' locked' "$out/game")" -ge 2
keys 'rel 10 0 2'
await grep -q ' rel ' "$out/game"
echo "ok input, lock restored"
keys 'key super+d'
await shown
keys 'key super+ctrl+d'
await check '(.special == null) and any(.clients[]; .app_id=="overlay" and .focused and .tags==1)'
keys 'key super+d'
await shown
await game
keys 'key super+d'
await hidden
if sed -n '/fullscreen=true/,$p' "$out/game" | grep -E 'configure' | grep -v '1920x1080 fullscreen=true'; then fail fullscreen; fi
echo "ok transfer, recall and protocol"

kill "${pids[0]}"
wait "${pids[0]}" || true
pids=()
await check '.clients == []'
ctl camera-goto 1340 -430 0.5
keys 'key super+ctrl+d' # It is hidden: nothing to send.
await check '.clients == [] and (.special_visible | not)'
"$sb" run "$tc/xpick/target/release/xpick" win below 900 700 90 3060c0 0 >"$out/below" 2>&1 &
pids+=("$!")
await check 'any(.clients[]; .app_id == "below" and .focused)'
keys 'move 948 540' 'wait 50' 'move 960 540' 'wait 50' click
await grep -q 'below press 1 450,350' "$out/below"
box() { ctl state | jq -c "$1 | [.x,.y,.width,.height]"; }
under=$(box '.clients[] | select(.app_id=="below")')
keys 'key super+d'
await shown
[[ $(box .special) == '[556,236,808,608]' ]] || fail "camera moved overlay"
keys 'move 860 440' 'wait 40' click
if [[ $MOCK == x11 ]]; then
  [[ $(grep -c 'overlay press 1 300,200' "$out/app") -ge 2 ]] || fail "zoomed click"
fi
keys 'move 960 540' 'mods 64' down 'move 1040 580' 'wait 150' up 'mods 0'
[[ $(box .special) == '[636,276,808,608]' ]] || fail "zoomed move"
keys 'mods 64' 'down right' 'wait 50' 'move 1536 976' 'wait 70' 'up right' 'mods 0'
await check '.special.width == 900 and .special.height == 700'
[[ $(box '.clients[] | select(.app_id=="below")') == "$under" ]] || fail collision
keys 'move 1000 540' 'mods 64' down 'rel -120 -60 6' up 'mods 0'
sleep 0.24
check '.special.x < 516 and .special.y < 216' || fail glide
keys 'key super+d'
await hidden
saved=$(box .special)
keys 'key super+d'
await shown
[[ $(box .special) == "$saved" ]] || fail "saved geometry"
keys 'key super+ctrl+d'
await check '.special == null'
[[ $(box '.clients[] | select(.app_id=="overlay")') == "$saved" ]] || fail "world projection"
keys 'key super+d'
await shown
[[ $(box .special) == "$saved" ]] || fail "return projection"
echo "ok zoom, real X picking below, drag, resize, glide, projection"

keys 'move 600 400' down 'key super+d' 'wait 500' up &
holding=$!
sleep 0.22
shown || fail "broken implicit grab"
wait "$holding"
await hidden
ctl animations on
keys 'key super+d' 'key super+d' 'key super+d'
await shown
sleep 0.25
keys 'key super+d' 'key super+d' 'key super+d'
await hidden
sleep 0.25
grep -q 'special .*effect=0 glide=0' <<<"$(ctl debug)"  || fail "residual animation"
keys 'key super+d'
await shown
kill -KILL "$(head -1 "$out/launch")"
await check '.special == null and .clients[0].focused'
keys 'key super+d' 'key super+d'
await hidden
[[ $(wc -l <"$out/launch") == 2 ]] || fail "relaunch"
keys 'key super+d'
await shown
ctl animations off
grep -q 'special .*effect=0 glide=0' <<<"$(ctl debug)"  || fail "animations off"
echo "ok grabs, cancellation, crash, relaunch hidden, animations off"

if [[ $MOCK == x11 ]]; then
  keys 'key super+d'
  await hidden
  "$sb" run "$tc/xgrab/target/release/xgrab" ewmh none 40 >"$out/xgame" 2>&1 &
  pids+=("$!")
  await check 'any(.clients[]; .x11 and .fullscreen_presented)'
  keys 'move 960 540' 'key super+d' 'wait 100' click
  await shown
  grep -q _NET_WM_STATE_FULLSCREEN <<<"$(run xprop -name xgrab _NET_WM_STATE)" || fail "EWMH"
  grep -q 'overlay press 1 400,300' "$out/app"  || fail "stationary X pointer"
  keys 'key super+d'
  await hidden
  await check 'any(.clients[]; .focused and .x11 and .fullscreen_presented)'
  echo "ok X11 fullscreen, stationary click and return"
fi
