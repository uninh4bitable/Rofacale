#!/usr/bin/env bash
# The black hole on real windows (docs/ABYSS.md): in, out, back again, one of many, and what it costs
# when nothing moves. Headless 1920x1080, two outputs. Clients from tests/lilith/clients.
#   scripts/lilith/test-abyss.sh PREFIX [OUT_DIR]
set -euo pipefail
PREFIX=$(realpath "${1:?prefix with bin/lilith}")
cd "$(dirname "$0")/../.."
out=${2:-$(mktemp -d "${TMPDIR:-/tmp}/lilith-abyss.XXXXXXXX")}
mkdir -p "$out"
export SANDBOX="$out/sbx" LILITH_PREFIX="$PREFIX" XDG_STATE_HOME="$out/state" SANDBOX_OUTPUTS=2 VINPUT_EXTENT=3840x1080
tc=$(scripts/lilith/test-clients.sh); pane="$tc/pane/target/release/pane"
cargo build --quiet --release --offline --locked --manifest-path native/Cargo.toml -p lilithctl
lilithctl=${CARGO_TARGET_DIR:-$PWD/native/target}/release/lilithctl
box=$PWD/scripts/lilith/sandbox.sh
declare -A pid
cleanup() {
  for p in "${pid[@]}"; do kill "$p" 2> /dev/null || true; done
  "$box" stop > /dev/null 2>&1 || true
}
trap cleanup EXIT
"$box" start > /dev/null
ctl() { "$box" run "$lilithctl" "$@"; }
say() { ctl "$@" 2>&1 || true; }
vin() { "$box" run "$tc/vinput/target/release/vinput" "wait 20" "$@"; }
[[ $("$box" run printenv LILITH_SOCKET) == "$SANDBOX"/* ]] || { echo "not in the sandbox" >&2; exit 1; }
failed=0
is() { # is NAME GOT WANTED
  if [[ $2 == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1: got '$2', wanted '$3'"; failed=1; fi
}
of() { ctl state | jq -r --arg a "$1" ".clients[] | select(.app_id==\$a) | $2"; }
id() { of "$1" .id; }
at() { of "$1" '"\(.x),\(.y) \(.width)x\(.height)"'; }
focus() { ctl state | jq -r '[.clients[] | select(.focused) | .app_id] | join(" ")'; }
stored() { ctl abyss | jq -r '[.places[] | select(.windows != []) | "\(.place):\([.windows[].app_id] | sort | join("+"))"] | join(" ")'; }
# Which output has the pointer depends on the order in which they appear: over both of them.
hole() { ctl debug | sed -n "s/^abyss .*\b$1=\([^ ]*\).*/\1/p" | sort -n | tail -1; }
node() { ctl debug | sed -n "s/^client $1 .* node=\([^ ]*\) .*/\1/p"; }
rest() { for _ in {1..330}; do [[ $(hole out) == 0 ]] && return; sleep 0.03; done; echo "FAIL the hole stays"; failed=1; }
# Whether the hole works there, but for the small round on which the eye leads it and what it swings too far: across X Y.
# It turns there as whatever is thrown, and does not stay: where it is, and that it is there, come from one answer.
across() {
  local x="" y=""
  for _ in {1..900}; do
    IFS=, read -r x y <<< "$(ctl debug | sed -n 's/^abyss .* out=1 .* at=\([^ ]*\) away=\(1.00\|0.9[6-9]\) .*/\1/p')"
    [[ $x ]] && break
  done
  [[ $x ]] || { echo nowhere; return; }
  ((x - $1 < 80 && $1 - x < 80 && y - $2 < 80 && $2 - y < 80)) && echo there || echo "$x,$y"
}
open() { # open NAME COMMAND...
  local n=$1 before; shift
  before=$(ctl state | jq '.clients | length')
  "$box" run "$@" > "$out/$n.log" 2>&1 & pid[$n]=$!
  for _ in {1..100}; do (($(ctl state | jq '.clients | length') > before)) && break; sleep 0.03; done
}

vin "move 300 1000"
ctl realwall on eye > /dev/null
open a "$pane" a; open b "$pane" b
ctl chronos propose "$(id a)" 100 100 600 400 "$(id b)" 900 300 600 400; ctl chronos confirm; sleep 0.4
ctl focus a

# In, and out again, to the pointer.
vin "move 760 800"; here="460,600 600x400"; ctl focus a
vin "key super+shift+1"
is "the key stores the window at once" "$(stored) $(of a .abyss) $(focus)" "1:a 1 b"
is "the hole is out for it" "$(hole out)" "1"
ctl animations 0.3
rest
is "nothing is left of it on the canvas" "$(node a)" "0"
frames=$(hole frames); sleep 1
is "a stored window costs no frame" "$(hole frames)" "$frames"
vin "key super+1"
is "the key gives it back at once, with the focus" "$(stored)$(of a .abyss) $(focus)" "0 a"
is "hidden until its picture has landed" "$(node a)" "0"
rest
is "around the pointer" "$(at a) $(node a)" "$here 1"
vin "key super+1"; rest
is "the same key takes back what came from there" "$(stored)" "1:a"
vin "key super+1" "key super+1" "key super+1"; rest
is "and turns it around in flight" "$(stored) $(at a)" " $here"
vin "key super+2"
is "nothing in there: nothing happens" "$(stored)$(hole out)" "0"

vin "key super+shift+1"; rest; vin "move 1900 1070" "key super+1"; rest
is "all of it in view" "$(at a)" "1320,680 600x400"
ctl animations 3
vin "move 1600 800" "key super+shift+1"
is "the hole opens across from the pointer" "$(across 320 280)" "there"; rest
vin "move 300 300" "key super+1"
is "also when it gives back" "$(across 1620 780)" "there"; rest
is "which goes to the pointer all the same" "$(at a)" "0,100 600x400"

# The eye brings it forth out of its pupil, and has it back in there.
track() { # X,Y AWAY BACK of every moment, until it is gone
  local line
  while line=$(ctl debug | sed -n 's/^abyss .* out=1 .* at=\([^ ]*\) away=\([^ ]*\) .* back=\([^ ]*\) .*/\1 \2 \3/p') && [[ $line ]]; do
    echo "${line/,/ }"
    sleep 0.005
  done
}
home() { awk -v far="$1" '{ x = $1 - 960; y = $2 - 540; print (x * x + y * y < far * far) }'; }
ctl animations 4
vin "move 1600 800" "key super+shift+1"; track > "$out/track"
is "it wells up in the pupil" "$(head -1 "$out/track" | home 300) $(awk 'NR == 1 { print ($3 < 0.35 && $4 == 0) }' "$out/track")" "1 1"
is "is thrown out of the eye" "$(awk '$3 == 1 && $4 == 0' "$out/track" | tail -1 | home 500)" "0"
is "goes round the pupil as it comes home" "$(awk '$4 > 0.5 { side = $1 > 960; n += seen && side != was; was = side; seen = 1 } END { print (n >= 2) }' "$out/track")" "1"
is "and swallowed by the pupil again" "$(tail -1 "$out/track" | home 60) $(tail -1 "$out/track" | awk '{ print ($3 < 0.35 && $4 > 0.8) }')" "1 1"
vin "move 300 300" "key super+1"; rest
ctl animations 3
vin "move 900 540" "key super+shift+1"
is "never at the pointer, however near the middle that is" "$(across 0 0 | awk -F, '{ print ($1 > 1290) }')" "1"; rest
ctl animations 0.3; vin "move 1900 1070" "key super+1"; rest
ctl abyss send 1 "$(id a)"; ctl abyss send 2 "$(id b)"; rest
vin "move 760 800" "key super+1" "wait 60" "key super+2"; rest
is "and one that lies there keeps an edge" "$(at a) $(at b)" "$here 492,632 600x400"
ctl focus a

# The place is one in the view, not on the canvas.
vin "key super+shift+1"; rest
ctl camera-goto 5000 3000 1; sleep 0.4
vin "key super+1"; rest
is "it comes to where one looks" "$(at a)" "$here"
ctl focus b; sleep 0.4
ctl camera-goto 0 0 1; sleep 0.4
ctl chronos propose "$(id a)" 100 100 600 400; ctl chronos confirm; sleep 0.4

# One that is out of view, near or far, comes in over the edge of the output. In silence it would be gone, and nobody knew where to.
unseen() { # X Y of the camera: what the hole has to do
  ctl focus a; ctl camera-goto "$1" "$2" 1; sleep 0.4
  ctl animations 1; vin "key super+shift+1"
  echo "$(stored) $(hole out) $(hole falls)"; ctl animations 0.3; rest
  ctl camera-goto 0 0 1; sleep 0.4; vin "key super+1"; rest
}
is "one that is out of view is taken before everybody's eyes" "$(unseen 1500 0)" "1:a 1 1"
is "and from however far away" "$(unseen -9000 7000)" "1:a 1 1"
ctl camera-goto 5000 3000 1; sleep 0.4; ctl animations 1
vin "key super+1"; is "also when the same key takes it back" "$(stored) $(hole out) $(hole falls)" "1:a 1 1"
ctl animations 0.3; rest; ctl camera-goto 0 0 1; sleep 0.4; vin "key super+1"; rest
ctl chronos propose "$(id a)" 100 100 600 400; ctl chronos confirm; sleep 0.4

# One of many.
ctl abyss send 3 "$(id a)"; ctl abyss send 4 "$(id b)"; rest
is "every place keeps its own" "$(stored) $(focus)" "3:a 4:b "
ctl abyss bring "$(id b)"; rest
is "one comes by its id" "$(stored) $(focus)" "3:a b"
ctl abyss send 3 "$(id b)"; rest
ctl focus a; rest
is "whoever asks for a stored window gets it" "$(stored) $(focus)" "3:b a"
ctl abyss send 5 "$(id a)"; rest
vin "move 960 1070" "key super+0"; sleep 0.5
is "all of them circle the eye" "$(hole orbit) $(ctl abyss | jq .orbit)" "1 true"
across 0 0 > /dev/null
is "whose pupil is the hole" "$(ctl debug | sed -n 's/^abyss .* out=1 .* at=\([0-9]*\),\([0-9]*\) .*/\1 \2/p' | home 60) $(hole own)" "1 1.00"
vin "key super+shift+0"; rest
is "Shift does not matter to that" "$(stored)" "3:b 5:a"
vin "key super+shift+0"; sleep 0.5
is "neither way" "$(hole orbit)" "1"
"$box" shot "$out/orbit.png"
vin "key b"; rest
is "a letter brings one" "$(stored) $(focus)" "3:b a"
vin "key super+0"; sleep 0.4
vin "key right" "key return"; rest
is "so do an arrow and Return" "$(stored) $(focus)" " b"
ctl abyss send 5 "$(id a)"; rest
vin "key super+0"; sleep 0.4; vin "key escape"; rest
is "Escape leaves them" "$(stored)" "5:a"
ctl animations 1; vin "key super+0"; sleep 1; vin "move 1060 900" "wait 60" "click"; rest; ctl animations 0.3
is "a click brings the one that is hit" "$(stored) $(focus)" " a"
ctl abyss send 5 "$(id a)"; ctl abyss send 6 "$(id b)"; rest
vin "key super+0"; sleep 0.4; vin "key 6"; rest
is "a digit gives back that place" "$(stored)" "5:a"
vin "key super+5"; rest

# What belongs together.
ctl nexus link "$(id a)" "$(id b)" > /dev/null
apart() { ctl state | jq -c '[(.clients[] | select(.app_id == ("a", "b")) | .x, .y)] | [.[2] - .[0], .[3] - .[1]]'; }
both=$(apart)
vin "key super+shift+7"; rest
is "a group goes in as one" "$(stored)" "7:a+b"
vin "key super+7"; rest
is "and comes out as it was" "$(stored) $(apart)" " $both"
vin "key super+7" "wait 900" "move 960 1000" "key super+7"; rest
is "all of it in view, and the keyboard under the pointer" "$(apart) $(ctl state | jq '[.clients[] | select(.app_id == ("a", "b")) | .y >= 0 and .y + .height <= 1080] | all') $(
  ctl state | jq '.clients[] | select(.focused) | .y <= 1000 and .y + .height > 1000')" "$both true true"
ctl nexus dissolve "$(of a .group)" > /dev/null

# Fullscreen, and a program that ends in there.
ctl focus a; ctl fullscreen; sleep 0.2
vin "key super+shift+8"; rest
is "a fullscreen window leaves the canvas free" "$(stored) $(focus)" "8:a b"
vin "key super+8"; rest
is "and returns to the whole output" "$(at a) $(of a .fullscreen_presented)" "0,0 1920x1080 true"
ctl fullscreen; sleep 0.2
open x "$pane" x
vin "key super+shift+8"; rest; kill "${pid[x]}"; wait "${pid[x]}" 2> /dev/null || true; sleep 0.2
is "a program that ends in there is gone" "$(stored)$(id x)" ""
open x "$pane" x
vin "key super+shift+8"; rest; vin "key super+8"; kill "${pid[x]}"; wait "${pid[x]}" 2> /dev/null || true; rest
is "also on its way out" "$(stored)$(id x)" ""
"$box" run env WAYLAND_DISPLAY= "$tc/xpick/target/release/xpick" win xwin 500 300 600 > "$out/xpick.log" 2>&1 & pid[xpick]=$!
for _ in {1..100}; do [[ $(ctl state | jq '[.clients[] | select(.x11)] | length') != 0 ]] && break; sleep 0.05; done
x=$(ctl state | jq -r '.clients[] | select(.x11) | .id')
vin "move 960 540"; ctl abyss send 2 "$x"; rest; ctl abyss call 2; rest
is "an X11 window goes and comes too" "$(ctl state | jq -c '.clients[] | select(.x11) | [.x,.y,.width,.height]')" "[706,386,508,308]"
kill "${pid[xpick]}"; sleep 0.2

# No room, and none to be found.
for i in 1 2 3 4 5 6 7; do open "n$i" "$pane" "n$i"; ctl abyss send 9 "$(id "n$i")"; done
ctl abyss send 9 "$(id a)"
is "a place holds eight" "$(say abyss send 9 "$(id b)") $(ctl abyss | jq .stored)" "lilithctl: full 8"
is "bad requests are refused" "$(say abyss send 0) $(say abyss call x) $(say abyss bring nobody) $(say abyss dance)" \
  "lilithctl: place 1..9 lilithctl: place 1..9 lilithctl: none lilithctl: send N [ID] | call N | bring ID|APP_ID | orbit"
rest
vin "key super+9"; rest
is "all of them come, none on top of another" "$(stored)$(ctl state | jq '[.clients[] | "\(.x),\(.y)"] | length == (unique | length)')" "true"

# To another output, without the eye, without animations, while the output goes off.
ctl abyss send 9 "$(id a)"; rest; was=$(of b .output)
vin "move 2500 500" "key super+9"; rest
is "it comes to the output in use" "$(of a '.output == "HEADLESS-1" or .output == "HEADLESS-2"') $([[ $(of a .output) != "$was" ]] && echo another)" "true another"
vin "move 960 540"
ctl realwall off > /dev/null
ctl chronos propose "$(id b)" 900 300 600 400; ctl chronos confirm; sleep 0.4
ctl abyss send 1 "$(id b)"; is "a hole out of nothing" "$(hole out)" "1"; rest
ctl animations off
ctl abyss call 1; is "at once without animations" "$(hole out) $(node b)" "0 1"
ctl abyss send 1 "$(id b)"
vin "key super+0"; sleep 0.3; is "one can still choose" "$(hole orbit)" "1"; vin "key a"; sleep 0.2
is "and gets it" "$(stored)$(hole out) $(node b)" "0 1"
ctl animations on; ctl animations 0.3
ctl abyss send 1 "$(id b)"; rest; ctl abyss call 1; ctl dpms off; sleep 0.2
is "nothing is lost with an output that goes off" "$(hole out) $(node b)" "0 1"
ctl dpms on; sleep 0.2

# What it leaves behind.
rss() { awk '/^VmRSS/ {print $2}' "/proc/$(pgrep -o -x -s "$(cat "$SANDBOX/pid")" lilith)/status"; } # Of this sandbox: others may run.
rounds() { for ((r = 0; r < $1; r++)); do ctl abyss send 1 "$(id b)"; rest; ctl abyss call 1; rest; done; sleep 0.3; }
# The heap and Mesa take some 8 MB once, somewhere in the first twenty rounds. What leaks grows in every block.
rounds 3; first=$(rss); last=$first; least=999999
for _ in 1 2 3; do rounds 5; now=$(rss); ((now - last < least)) && least=$((now - last)); last=$now; done
is "no memory is left behind ($first to $last KiB, at least $least in five rounds)" "$((least < 400 && last - first < 12000))" "1"
frames=$(hole frames); sleep 1; is "nor anything that runs" "$(hole frames)" "$frames"

echo "output in $out"
exit $failed
