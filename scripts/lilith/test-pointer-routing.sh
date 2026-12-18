#!/usr/bin/env bash
# Pointer routing to X11 windows under rootless Xwayland: asserts which X window receives each
# press and where, from the X events the windows themselves get (xpick), not from the cursor.
# Headless 1920x1080. Clients from tests/lilith/clients (test-clients.sh).
#   scripts/lilith/test-pointer-routing.sh PREFIX
# Exit status 1 if any case failed. Every case runs, so an old build shows each failure.
set -euo pipefail
export LILITH_PREFIX="${1:?prefix with bin/lilith}"
tc=$("$(dirname "$0")/test-clients.sh")
sandbox="$(dirname "$0")/sandbox.sh"
out=$(mktemp -d "${TMPDIR:-/tmp}/lilith-pointer.XXXXXXXX")
export SANDBOX="$out/sbx"
pids=()
cleanup() {
  local p
  for p in "${pids[@]}"; do kill "$p" 2>/dev/null || true; done
  "$sandbox" stop
}
trap cleanup EXIT
ctl() { "$sandbox" run lilithctl "$@"; }
vin() { "$sandbox" run "$tc/vinput/target/release/vinput" "wait 10" "$@"; }
xpick() { "$sandbox" run "$tc/xpick/target/release/xpick" "$@"; }
failed=0
declare -A seen
declare -A color=([xa]=3060c0 [xb]=c06030 [xc]=30c060 [xd]=c0c030 [xe]=8030c0 [xf]=30c0c0
  [xg]=c03080)

# spawn NAME REPAINT_MS X Y [MENU]: a 600x400 X window placed at layout X,Y; MENU "DX,DY,W,H"
# adds an override-redirect tooltip at that offset from its X position.
spawn() {
  ctl place "$3" "$4" 608 408 > /dev/null
  xpick win "$1" 600 400 900 "${color[$1]}" "$2" ${5:+"$5"} > "$out/$1" 2>&1 &
  pids+=($!)
  for _ in {1..100}; do grep -q mapped "$out/$1" 2> /dev/null && break; sleep 0.05; done
  sleep 0.5
}
# box NAME: drawn content box "W H X Y" from a screenshot (repainting windows step one blue unit).
box() {
  "$sandbox" shot "$out/shot.png"
  magick "$out/shot.png" -fuzz 1% -fill white +opaque "#${color[$1]}" -trim \
    -format '%w %h %X %Y' info:
}
camera() {
  ctl camera | python3 -I -c 'import json,sys; c=json.load(sys.stdin); print(c["x"], c["y"], c["zoom"])'
}
shown() {
  "$sandbox" shot "$out/shot.png"
  magick "$out/shot.png" -fuzz 1% -fill black +opaque "#${color[$1]}" \
    -fill white -opaque "#${color[$1]}" -format '%[fx:round(mean*w*h)]' info:
}
kbfocus() { ctl debug | sed -n 's/^kbfocus=\([^ ]*\).*/\1/p'; }
mark() {
  local f
  for f in "$out"/x?; do seen[$f]=$(wc -l < "$f"); done
}
new_lines() { tail -n +"$((${seen[$out/$1]:-0} + 1))" "$out/$1"; }
ok() { echo "ok   $*"; }
bad() { echo "FAIL $*"; failed=1; }
# press NAME BUTTON LX LY LABEL: since the last mark, NAME got press BUTTON within 2 px of
# LX,LY and no other window got a press.
press() {
  local got='' f n others='' x y
  for _ in {1..40}; do
    got=$(new_lines "$1" | awk -v b="$2" '$3 == "press" && $4 == b {print $5; exit}')
    [[ -n "$got" ]] && break
    sleep 0.025
  done
  for f in "$out"/x?; do
    n=${f##*/}
    if [[ "$n" != "$1" ]] && grep -q ' press ' < <(new_lines "$n"); then others+=" $n"; fi
  done
  if [[ -z "$got" ]]; then
    bad "$5: $1 got no press $2${others:+, went to$others}"
    return
  fi
  IFS=, read -r x y <<< "$got"
  if ((x < $3 - 2 || x > $3 + 2 || y < $4 - 2 || y > $4 + 2)) || [[ -n "$others" ]]; then
    bad "$5: $1 press $2 at $got, expected $3,$4${others:+, also$others}"
  else
    ok "$5: $1 press $2 at $got"
  fi
}
# click NAME BUTTON LX LY LABEL STEP...: mark, run the vinput steps, check the press.
click() {
  local name=$1 b=$2 lx=$3 ly=$4 label=$5
  shift 5
  mark
  vin "$@"
  press "$name" "$b" "$lx" "$ly" "$label"
}

echo "Pointer routing test output in $out"
"$sandbox" start
ctl animations off > /dev/null
vin "move 1900 1060"
# xa and xb are spawned at one layout position with the camera 900 px apart: drawn apart, one
# X origin, so X picks between them by stacking alone. xb repaints like an animating app.
spawn xa 0 100 100
read -r cx cy _ <<< "$(camera)"
ctl camera-goto "$((${cx%.*} - 900))" "${cy%.*}" 1 > /dev/null
sleep 0.3
read -r _ _ ax ay <<< "$(box xa)"
vin "move $((ax + 296)) $((ay + 196))"
sleep 0.2
spawn xb 20 100 100
read -r _ _ bx by <<< "$(box xb)"
echo "X roots after spawn:"
xpick tree

echo "== T1 a window maps elsewhere while the pointer rests on xa"
k=$(kbfocus)
if [[ "$k" == window:xb ]]; then
  ok "T1 keyboard focus stays on the new window"
else
  bad "T1 keyboard focus $k"
fi
click xa 1 296 196 "T1 left" "click left"
k=$(kbfocus)
if [[ "$k" == window:xa ]]; then
  ok "T1 the click focuses xa"
else
  bad "T1 keyboard focus $k after the click"
fi

echo "== T2 left, right and scroll on each, then rapid switching"
click xb 1 296 196 "T2 xb left" "move $((bx + 296)) $((by + 196))" "wait 30" "click left"
click xb 3 296 196 "T2 xb right" "click right"
click xb 5 296 196 "T2 xb scroll" "scroll 15"
click xa 1 296 196 "T2 xa left" "move $((ax + 296)) $((ay + 196))" "wait 30" "click left"
click xa 3 296 196 "T2 xa right" "click right"
click xa 5 296 196 "T2 xa scroll" "scroll 15"
steps=()
for _ in {1..10}; do
  steps+=("move $((bx + 200)) $((by + 100))" "wait 8" "click left" "wait 8"
    "move $((ax + 400)) $((ay + 300))" "wait 8" "click left" "wait 8")
done
mark
vin "${steps[@]}"
sleep 0.3
na=$(new_lines xa | awk '$3 == "press" && $5 == "400,300"' | wc -l)
nb=$(new_lines xb | awk '$3 == "press" && $5 == "200,100"' | wc -l)
all=$(cat <(new_lines xa) <(new_lines xb) | grep -c ' press ' || true)
if ((na == 10 && nb == 10 && all == 20)); then
  ok "T2 rapid: 10/10 on each"
else
  bad "T2 rapid: xa $na/10, xb $nb/10, $all presses in all"
fi

echo "== T3 keyboard focus moved away by lilithctl focus (as Super+D does)"
vin "move $((ax + 296)) $((ay + 196))"
ctl focus xb > /dev/null
sleep 0.2
k=$(kbfocus)
if [[ "$k" == window:xb ]]; then ok "T3 keyboard focus on xb"; else bad "T3 keyboard focus $k"; fi
click xa 1 296 196 "T3 pointer still on xa" "click left"

echo "== T4 the camera brings xb under a still pointer"
read -r cx cy _ <<< "$(camera)"
ctl camera-goto "$((${cx%.*} - (ax - bx)))" "${cy%.*}" 1 > /dev/null
sleep 0.3
read -r _ _ bx2 by2 <<< "$(box xb)"
click xb 1 $((ax + 296 - bx2)) $((ay + 196 - by2)) "T4 camera moved" "click left"
read -r cx cy _ <<< "$(camera)"
ctl camera-goto "$((${cx%.*} + (ax - bx)))" "${cy%.*}" 1 > /dev/null
sleep 0.3

echo "== T5 zoom 0.5 and 0.75, xb committing, pointer resting on xa"
for z in 0.5 0.75; do
  read -r cx cy _ <<< "$(camera)"
  ctl camera-goto "${cx%.*}" "${cy%.*}" "$z" > /dev/null
  sleep 0.3
  read -r _ _ zax zay <<< "$(box xa)"
  read -r _ _ zbx zby <<< "$(box xb)"
  click xa 1 "$(python3 -I -c "print(round(100 / $z))")" "$(python3 -I -c "print(round(60 / $z))")" \
    "T5 zoom $z xa" "move $((zax + 100)) $((zay + 60))" "wait 30" "click left"
  sleep 0.3
  click xa 1 "$(python3 -I -c "print(round(100 / $z))")" "$(python3 -I -c "print(round(60 / $z))")" \
    "T5 zoom $z xa after xb commits" "click left"
  click xb 1 "$(python3 -I -c "print(round(120 / $z))")" "$(python3 -I -c "print(round(80 / $z))")" \
    "T5 zoom $z xb" "move $((zbx + 120)) $((zby + 80))" "wait 30" "click left"
done
read -r cx cy _ <<< "$(camera)"
ctl camera-goto "${cx%.*}" "${cy%.*}" 1 > /dev/null
sleep 0.3
read -r _ _ ax ay <<< "$(box xa)"
read -r _ _ bx by <<< "$(box xb)"

echo "== T6 fullscreen xa while xb commits off screen at zoom 0.5"
vin "move 1900 1060"
read -r cx cy _ <<< "$(camera)"
ctl camera-goto "${cx%.*}" "${cy%.*}" 0.5 > /dev/null
sleep 0.3
read -r _ _ zax _ <<< "$(box xa)"
# Put xa at the left edge: xb, 900 canvas px to its left, is then off screen.
ctl camera-goto "$((${cx%.*} + (zax - 100) * 2))" "${cy%.*}" 0.5 > /dev/null
sleep 0.3
if [[ $(shown xb) == 0 ]]; then ok "T6 xb off screen"; else bad "T6 xb on screen"; fi
ctl focus xa > /dev/null
ctl fullscreen > /dev/null
sleep 0.5
click xa 1 300 300 "T6 fullscreen xa" "move 300 300" "wait 30" "click left"
sleep 0.3
click xa 1 300 300 "T6 fullscreen xa after xb commits" "click left"
ctl fullscreen > /dev/null
sleep 0.5
ctl camera-goto "${cx%.*}" "${cy%.*}" 1 > /dev/null
sleep 0.3
read -r _ _ ax ay <<< "$(box xa)"
click xa 1 40 40 "T6 back on the canvas" "move $((ax + 40)) $((ay + 40))" "wait 30" "click left"
read -r _ _ bx by <<< "$(box xb)"

echo "== T7 partial overlap: Super+Ctrl drags xb over xa"
vin "move $((bx + 300)) $((by + 200))" "mods 68" "down" "wait 20" \
  "move $((ax - 100 + 300)) $((ay + 150 + 200))" "wait 20" "up" "mods 0"
sleep 0.5
read -r _ _ bx by <<< "$(box xb)"
read -r aw ah ax ay <<< "$(box xa)"
echo "  xa ${aw}x$ah+$ax+$ay (bounding box of the visible part), xb +$bx+$by"
click xb 1 150 50 "T7 overlap, xb on top" "move $((bx + 150)) $((by + 50))" "wait 30" "click left"
click xa 1 50 50 "T7 xa outside the overlap" "move $((ax + 50)) $((ay + 50))" "wait 30" "click left"

echo "== T8 closing the window under the pointer"
vin "move $((bx + 150)) $((by + 50))"
ctl focus xb > /dev/null
ctl close > /dev/null
sleep 0.5
if ctl debug > /dev/null; then ok "T8 lilith alive after closing xb"; else bad "T8 lilith gone"; fi
click xa 1 $((bx + 150 - ax)) $((by + 50 - ay)) "T8 xa now under the still pointer" "click left"

echo "== T9 X origin past the X screen's edge (Xwayland clamps the root point)"
vin "move 1900 1060"
read -r cx cy _ <<< "$(camera)"
spawn xc 20 1500 600
ctl camera-goto "$((${cx%.*} + 1000))" "${cy%.*}" 1 > /dev/null
sleep 0.3
read -r _ _ qx qy <<< "$(box xc)"
click xc 1 496 196 "T9 enter at local 496" "move $((qx + 496)) $((qy + 196))" "wait 30" "click left"
click xc 1 591 196 "T9 motion further out" "move $((qx + 590)) $((qy + 196))" "wait 30" \
  "move $((qx + 591)) $((qy + 196))" "wait 30" "click left"
mark
vin "move $((qx + 100)) $((qy + 100))" "move $((qx + 500)) $((qy + 300))" \
  "move $((qx + 300)) $((qy + 50))"
sleep 0.2
n=$(new_lines xc | grep -c configure || true)
if ((n == 0)); then
  ok "T9 no X configure from motion inside a fitted window"
else
  bad "T9 $n X configures from motion"
fi

echo "== T10 stress: 200 camera jumps under a still pointer, a click after every 20th"
pid=$(pgrep -s "$(cat "$SANDBOX/pid")" -x lilith)
ctl camera-goto "${cx%.*}" "${cy%.*}" 1 > /dev/null
sleep 0.3
read -r _ _ ax ay <<< "$(box xa)"
read -r _ _ qx qy <<< "$(box xc)"
vin "move $((ax + 200)) $((ay + 100))"
read -r cx cy _ <<< "$(camera)"
rss0=$(awk '/VmRSS/ {print $2}' "/proc/$pid/status")
cpu0=$(awk '{print $14 + $15}' "/proc/$pid/stat")
conf0=$(cat "$out"/x? | grep -c configure || true)
mark
for i in $(seq 1 200); do
  if ((i % 2)); then
    ctl camera-goto "$((${cx%.*} - (ax - qx)))" "$((${cy%.*} - (ay - qy)))" 1 > /dev/null
  else
    ctl camera-goto "${cx%.*}" "${cy%.*}" 1 > /dev/null
  fi
  ((i % 20 < 2)) && vin "click left"
done
sleep 0.5
rss1=$(awk '/VmRSS/ {print $2}' "/proc/$pid/status")
cpu1=$(awk '{print $14 + $15}' "/proc/$pid/stat")
conf1=$(cat "$out"/x? | grep -c configure || true)
na=$(new_lines xa | awk '$3 == "press" && $5 == "200,100"' | wc -l)
nc=$(new_lines xc | awk '$3 == "press" && $5 == "200,100"' | wc -l)
all=$(cat <(new_lines xa) <(new_lines xc) | grep -c ' press ' || true)
if ((na == 10 && nc == 10 && all == 20)); then
  ok "T10 10/10 presses on each"
else
  bad "T10 xa $na/10, xc $nc/10, $all presses in all"
fi
echo "  lilith RSS ${rss0} -> ${rss1} KiB, CPU $((cpu1 - cpu0)) ticks," \
  "X configures $((conf1 - conf0))"

echo "== T11 idle at zoom 0.5, xc committing every 20 ms, pointer resting on xa: lilith CPU"
ctl camera-goto "${cx%.*}" "${cy%.*}" 0.5 > /dev/null
sleep 0.3
read -r _ _ zax zay <<< "$(box xa)"
vin "move $((zax + 50)) $((zay + 50))"
sleep 0.5
cpu0=$(awk '{print $14 + $15}' "/proc/$pid/stat")
sleep 3
cpu1=$(awk '{print $14 + $15}' "/proc/$pid/stat")
echo "  lilith CPU $((cpu1 - cpu0)) ticks in 3 s"

# drag NAME RX RY OVER LABEL: the last drag line NAME printed within 3 px of root RX,RY since
# the last mark names OVER as the top-level X window there (XDND's drop target).
drag() {
  local got
  got=$(new_lines "$1" | awk -v x="$2" -v y="$3" '$3 == "drag" {
    split($4, r, ","); if (r[1] >= x - 3 && r[1] <= x + 3 && r[2] >= y - 3 && r[2] <= y + 3) o = $6
  } END {print o}')
  if [[ "$got" == "$4" ]]; then ok "$5: over $got"; else bad "$5: over ${got:-nothing}, expected $4"; fi
}
# xroot NAME: X root position "X Y" of NAME's window.
xroot() { xpick tree | awk -v n="class=$1" '$NF == n {split($3, r, ","); print r[1], r[2]; exit}'; }

echo "== T12 another app's tooltip lies, in X, where the window under the pointer is"
# xd and its tooltip, and xe, share one X origin and are drawn 900 px apart, like T1.
ctl camera-goto "$((${cx%.*} + 5000))" "${cy%.*}" 1 > /dev/null
vin "move 1900 1060"
sleep 0.3
spawn xd 0 100 600 "40,40,300,150"
ctl camera-goto "$((${cx%.*} + 4100))" "${cy%.*}" 1 > /dev/null
sleep 0.3
spawn xe 0 100 600
read -r _ _ ex ey <<< "$(box xe)"
read -r _ _ dx dy <<< "$(box xd)"
click xe 1 100 80 "T12 xe, under xd's tooltip in X" "move $((ex + 100)) $((ey + 80))" "wait 30" \
  "click left"
mark
vin "move $((dx + 40 + 50)) $((dy + 40 + 30))" "wait 30" "click left"
sleep 0.3
if grep -q '^ *[0-9.]* xd.menu press 1 50,30 ' < <(new_lines xd); then
  ok "T12 the tooltip still takes its own clicks"
else
  bad "T12 tooltip click: $(new_lines xd | grep ' press ' | head -1)"
fi

echo "== T13 X to X drag: the X window at the source's root point is the one drawn there"
# Super+Ctrl moves xf on the canvas and leaves its X origin behind.
spawn xf 0 800 100
read -r _ _ fx fy <<< "$(box xf)"
vin "move $((fx + 300)) $((fy + 200))" "mods 68" "down" "wait 20" \
  "move $((fx + 700)) $((fy + 200))" "wait 20" "up" "mods 0"
sleep 0.5
read -r _ _ fx fy <<< "$(box xf)"
read -r ox oy <<< "$(xroot xe)"
mark
vin "move $((ex + 300)) $((ey + 200))" "wait 30" "down" "wait 20" \
  "move $((ex + 600)) $((ey + 100))" "wait 20" "move $((fx + 300)) $((fy + 200))" "wait 50" \
  "move $((fx + 301)) $((fy + 200))" "wait 50" "move $((fx + 301)) $((ey - 60))" "wait 50" \
  "move $((fx + 300)) $((ey - 60))" "wait 50" "up"
sleep 0.3
drag xe "$((ox + fx + 301 - ex))" "$((oy + fy + 200 - ey))" xf "T13 drag from xe onto xf"
drag xe "$((ox + fx + 300 - ex))" "$((oy - 60))" root "T13 drag over empty canvas"
# Zoom 0.5 with xf 2600 canvas px right of xe: the root point would pass the X screen's edge.
read -r cx2 cy2 _ <<< "$(camera)"
ctl camera-goto "${cx2%.*}" "${cy2%.*}" 0.5 > /dev/null
sleep 0.3
read -r _ _ fx fy <<< "$(box xf)"
vin "move $((fx + 150)) $((fy + 100))" "mods 68" "down" "wait 20" \
  "move $((fx + 150 + 600)) $((fy + 100))" "wait 20" "up" "mods 0"
sleep 0.5
read -r _ _ ex ey <<< "$(box xe)"
read -r _ _ fx fy <<< "$(box xf)"
mark
vin "move $((ex + 150)) $((ey + 100))" "wait 30" "down" "wait 20" \
  "move $((ex + 450)) $((ey + 50))" "wait 20" "move $((fx + 150)) $((fy + 100))" "wait 50" \
  "move $((fx + 151)) $((fy + 100))" "wait 50" "up"
sleep 0.3
got=$(new_lines xe | awk '$3 == "drag" {o = $6} END {print o}')
if [[ "$got" == xf ]]; then
  ok "T13 zoom 0.5, past the X screen: over xf"
else
  bad "T13 zoom 0.5, past the X screen: over ${got:-nothing}, expected xf"
fi
ctl camera-goto "${cx2%.*}" "${cy2%.*}" 1 > /dev/null
sleep 0.3

echo "== T14 the motion that crosses the X screen's edge is the last before a click"
# Like T9: X origin 1504, drawn at 500, so the root point passes 1919 at local 415.
vin "move 1900 1060"
read -r cx2 cy2 _ <<< "$(camera)"
spawn xg 0 1500 100
ctl camera-goto "$((${cx2%.*} + 1000))" "${cy2%.*}" 1 > /dev/null
sleep 0.3
read -r _ _ gx gy <<< "$(box xg)"
click xg 1 100 196 "T14 enter at local 100" "move $((gx + 100)) $((gy + 196))" "wait 30" \
  "click left"
click xg 1 420 196 "T14 stop 5 px past the edge, then click" "move $((gx + 410)) $((gy + 196))" \
  "wait 30" "move $((gx + 420)) $((gy + 196))" "wait 30" "click left"
steps=()
for i in $(seq 421 599); do steps+=("move $((gx + i)) $((gy + 196))" "wait 1"); done
xw=$(pgrep -s "$(cat "$SANDBOX/pid")" -x Xwayland)
cpu0=$(awk '{print $14 + $15}' "/proc/$pid/stat")
xcpu0=$(awk '{print $14 + $15}' "/proc/$xw/stat")
mark
vin "${steps[@]}" "wait 30" "click left"
sleep 0.3
cpu1=$(awk '{print $14 + $15}' "/proc/$pid/stat")
xcpu1=$(awk '{print $14 + $15}' "/proc/$xw/stat")
press xg 1 599 196 "T14 1 px steps outward to local 599"
echo "  in those 179 steps: X configures of xg $(($(new_lines xg | grep -c configure || true) / 2))," \
  "lilith CPU $((cpu1 - cpu0)) ticks, Xwayland $((xcpu1 - xcpu0))"

((failed == 0)) && echo "all pointer routing cases passed" || echo "pointer routing failures"
exit "$failed"
