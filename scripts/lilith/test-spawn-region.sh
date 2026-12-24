#!/usr/bin/env bash
# All key commands resolve to private probes. A private foot server tests token forwarding.
set -euo pipefail
dir=$(cd "$(dirname "$0")" && pwd)
tc=$("$dir/test-clients.sh")
out=$(mktemp -d /tmp/lilith-region.XXXXXXXX)
export SANDBOX="$out/sbx" LILITH_PREFIX="$out" REGION_LOG="$out" TC="$tc"
echo "Region logs in $out"
mkdir "$out/bin"
ln -s "$(realpath -e "${1:?candidate prefix}/bin/lilith")" "$out/bin/lilith"
cat >"$out/bin/probe" <<'PROBE'
#!/usr/bin/env bash
set -eu
name=${0##*/}
if [[ $name == ghostty && -S "$REGION_LOG/socket" ]]; then
  exec footclient --server-socket="$REGION_LOG/socket" -a forwarded -o resize-by-cells=no -e sleep 8
fi
echo "$$ $name" >>"$REGION_LOG/launch"
if [[ -f "$REGION_LOG/fail" ]]; then exit 127; fi
if [[ -f "$REGION_LOG/slow" ]]; then sleep 0.55; fi
if [[ $name == thunar ]]; then
  exec "$TC/xpick/target/release/xpick" win fileprobe 800 600 30 3060c0 0 >>"$REGION_LOG/x" 2>&1
fi
if [[ -f "$REGION_LOG/hints" ]]; then export PLOCK_SIZE_HINTS=1; fi
export PLOCK_APP_ID="$name"
exec "$TC/plock/target/release/plock" none win 40 >>"$REGION_LOG/app" 2>&1
PROBE
chmod +x "$out/bin/probe"
for app in zen-browser ghostty thunar sone; do ln -s probe "$out/bin/$app"; done
touch "$out/launch"
sb="$dir/sandbox.sh"
trap '"$sb" stop' EXIT
"$sb" start
run() { "$sb" run "$@"; }
[[ $(run printenv LILITH_SOCKET) == "$SANDBOX"/* ]]
for app in zen-browser ghostty thunar sone; do [[ $(run which "$app") == "$out/bin/$app" ]]; done
ctl() { run lilithctl "$@"; }
input() { run "$tc/vinput/target/release/vinput" "$@"; }
fail() { echo "FAIL $*" >&2; ctl debug >&2; cat "$out/launch" >&2; exit 1; }
check() { ctl state | jq -e "$1" >/dev/null; }
await() {
  for _ in {1..45}; do "$@" && return; sleep 0.035; done
  fail "$@"
}
box() { check "any(.clients[]; .app_id==\"$1\" and [.x,.y,.width,.height]==[$2])"; }
count() { [[ $(wc -l <"$out/launch") == "$1" ]]; }
gone() { check '.clients==[]'; }
endprobe() {
  kill "$(awk 'END{print $1}' "$out/launch")"
  await gone
}
region() { grep -q "^region $1" <<<"$(ctl debug)"; }
emptyregion() { region 'armed=0 drawing=0 ready=0 outline=0 launches=0'; }
ctl animations off
"$sb" run lilithctl subscribe >"$out/events" &
events=$!
trap 'kill "$events" 2>/dev/null || true; "$sb" stop' EXIT
input 'move 160 150' 'click right'
sleep .15
{ count 0 && gone; } || fail "short right click"
input 'move 960 540' 'key super+b'
await check 'any(.clients[]; .app_id=="zen-browser" and .focused)'
input 'move 960 540' 'click right'
await grep -q 'button 273 .*Pressed' "$out/app"
endprobe
count 1 || fail "ordinary launch"
echo "ok short click, ordinary Super+B and application context click"
# The probe ignores a request to close; foot honours it.
run "$HOME/.local/opt/lilith/bin/foot" -a closeme -e sleep 20 >"$out/closeme" 2>&1 &
await check 'any(.clients[]; .app_id=="closeme" and .focused)'
input 'key super+backspace'
sleep .3
check 'any(.clients[]; .app_id=="closeme")' || fail "Super+Backspace still closes"
input 'key super+q'
await gone
count 1 || fail "Super+Q launched something"
echo "ok Super+Q closes, Super+Backspace does not"
input 'keepmods super+b' 'move 130 120' 'down right' 'move 133 123' 'up right' 'mods 0'
input 'move 130 120' 'down right' 'move 650 520' 'key escape' 'up right'
input 'keepmods super+b' 'key escape' 'mods 0'
sleep .15
emptyregion || fail "residual outline"
{ count 1 && gone; } || fail "cancel or tiny"
input 'move 140 120' 'down right' 'move 740 520' 'up right' 'key escape' 'move 960 540' 'key super+return'
await box ghostty 556,236,808,608
endprobe
echo "ok tiny gesture and Escape before, during and after drag"
ctl camera-goto 1280 -720 0.5
for corners in '210 140 870 590' '870 140 210 590' '210 590 870 140' '870 590 210 140'; do
  read -r x y x2 y2 <<< "$corners"
  input 'keepmods super+b' "move $x $y" 'down right' "move $x2 $y2" 'up right' 'mods 0'
  await box zen-browser 210,140,660,450
  endprobe
done
count 6 || fail duplicate
echo "ok all four directions with a translated camera at zoom 0.5"
ctl camera-goto 0 0 1
touch "$out/hints"
input 'move 150 100' 'down right' 'move 250 700' 'up right' 'key super+return'
await box ghostty 150,100,288,488
endprobe
unlink "$out/hints"
input 'move 80 95' 'down right' 'move 530 335' 'up right'
"$sb" shot "$out/selection.png"
region 'armed=0 drawing=0 ready=1 outline=1 launches=0' || fail "no outline"
touch "$out/slow"
input 'key super+b' 'move 960 540'
"$sb" run "$tc/plock/target/release/plock" none win 10 >"$out/other" 2>&1 &
other=$!
await box plock 556,236,808,608
await box zen-browser 80,95,450,240
kill "$other"
endprobe
unlink "$out/slow"
echo "ok size hints and no stealing by an unrelated client"
emptyregion || fail "unconsumed launch"
ctl camera-goto 0 0 1
input 'move 200 100' 'down right' 'move 780 540' 'up right'
ctl camera-goto 0 0 0.5
input 'key super+return'
await box ghostty 580,320,290,220
endprobe
emptyregion || fail "zoom reprojection"
ctl camera-goto 0 0 1
echo "ok region stays in world coordinates after zoom change"
# A running server has a different PID and session. Only the token can match.
if [[ -x "$HOME/.local/opt/lilith/bin/foot" ]] && run which footclient >/dev/null; then
  "$sb" run env WAYLAND_DEBUG=client "$HOME/.local/opt/lilith/bin/foot" --server="$out/socket" >"$out/server" 2>&1 &
  server=$!
  await test -S "$out/socket"
  input 'move 200 100' 'down right' 'move 1000 700' 'up right' 'key super+return'
  await box forwarded 200,100,800,600
  emptyregion || fail "forwarded launch not consumed"
  forwarded=1
  grep -q 'configure(792, 592,' < <(grep -m1 -E 'xdg_toplevel#[0-9]+.configure' "$out/server") || fail "wrong initial size"
  kill "$server"
  wait "$server" || true
  await gone
  echo "ok forwarded activation token and first configure in existing foot server"
fi
# Super+Z used to run the focus-or-start command before the rectangle existed.
input 'keepmods super+z' 'move 110 120' 'down right' 'move 745 565' 'key escape' 'up right' 'mods 0'
sleep .12
{ emptyregion && count 9 && gone; } || fail "SONE launched after cancellation"
input 'keepmods super+z' 'move 425 235' 'down right' 'wait 250' 'move 1505 955' 'up right' 'mods 0'
await box sone 425,235,1080,720
emptyregion || fail "stale SONE region"
count 10 || fail "duplicate SONE"
input 'key super+z'
sleep .12
box sone 425,235,1080,720 || fail "ordinary focus changed geometry"
count 10 || fail "duplicate on focus"
ctl camera-goto 1750 -450 0.5
input 'move 80 90' 'down right' 'move 980 690' 'up right' 'key super+z'
await box sone 80,90,900,600
count 10 || fail "duplicate on placement"
emptyregion || fail "stale ticket on focus"
endprobe
ctl camera-goto 0 0 1
input 'move 190 135' 'down right' 'move 1230 835' 'up right' 'key super+z'
await box sone 190,135,1040,700
endprobe
input 'move 960 540' 'key super+z'
await box sone 556,236,808,608
endprobe
count 12 || fail "ordinary SONE launch"
echo "ok Super+Z both orders, existing instance and conventional launch"
touch "$out/fail"
input 'move 70 75' 'down right' 'move 550 315' 'up right' 'key super+b'
await count 13
sleep .06
unlink "$out/fail"
input 'move 960 540' 'key super+return'
await box ghostty 556,236,808,608
endprobe
run xprop -root _NET_SUPPORTED >/dev/null
input 'move 160 160' 'down right' 'move 700 560' 'up right' 'key super+n'
await box fileprobe 160,160,540,400
input 'move 260 260' 'wait 75' 'click right'
await grep -q 'fileprobe press 3 96,96' "$out/x"
endprobe
echo "ok failed launch, region-first X11 and right click in X11 client"
ctl animations on
input 'keepmods super+b' 'move 350 200' 'down right' 'mods 0' 'move 990 580' 'up right'
await box zen-browser 350,200,640,380
grep -q 'windowfx open=1' <<<"$(ctl debug)" || fail "missing opening"
"$sb" shot "$out/reconstruction.png"
sleep .38
box zen-browser 350,200,640,380 || fail "post animation"
count 16 || fail duplicate
# The shell hears of every program that is called, and of none that was there.
(( $(grep -c '"event":"launch"' "$out/events") == 16 + ${forwarded:-0} )) || fail "announced launches"
echo "ok modifier released during drag, animated placement and single use"
if [[ ${REGION_EXPIRY_TEST:-0} == 1 ]]; then
  endprobe
  sleep .45
  region 'armed=0 drawing=0 ready=0 outline=0 launches=1' || fail "expected only the failed ticket"
  steps=()
  for ((i=0; i<1000; ++i)); do
    steps+=('move 250 120' 'down right' 'move 670 360' 'up right')
  done
  input "${steps[@]}" 'key escape'
  sleep 30
  { emptyregion && count 16; } || fail "expiry"
  echo "ok 1000 redraws and failed token expiry"
fi
