#!/usr/bin/env bash
# Chronos on real windows: propose, preview, confirm, cancel, undo and redo, through the control
# socket and the keys. Headless 1920x1080. Clients from tests/lilith/clients (test-clients.sh).
#   scripts/lilith/test-chronos.sh PREFIX [OUT_DIR]
set -euo pipefail
PREFIX=$(realpath "${1:?prefix with bin/lilith}")
cd "$(dirname "$0")/../.."
out=${2:-$(mktemp -d "${TMPDIR:-/tmp}/lilith-chronos.XXXXXXXX")}
mkdir -p "$out"
export SANDBOX="$out/sbx" LILITH_PREFIX="$PREFIX"
tc=$(scripts/lilith/test-clients.sh)
box=$PWD/scripts/lilith/sandbox.sh
pids=()
cleanup() {
  for p in "${pids[@]}"; do kill "$p" 2> /dev/null || true; done
  "$box" stop > /dev/null 2>&1 || true
}
trap cleanup EXIT
"$box" start > /dev/null
run() { "$box" run "$@"; }
ctl() { run lilithctl "$@"; }
ch() { ctl chronos "$@"; }
vin() { run "$tc/vinput/target/release/vinput" "wait 20" "$@"; }
[[ $(run printenv LILITH_SOCKET) == "$SANDBOX"/* ]] || { echo "not in the sandbox" >&2; exit 1; }
failed=0
is() { # is NAME GOT WANTED
  if [[ $2 == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1: got '$2', wanted '$3'"; failed=1; fi
}
# Every window as ID:X,Y,WxH, in a fixed order.
layout() { ch windows | jq -r 'sort_by(.id) | map("\(.id):\(.x),\(.y),\(.width)x\(.height)") | join(" ")'; }
ids() { ch windows | jq -r 'map(.id) | sort | .[]'; }
info() { ch | jq -r "$1"; }
settled() { # until nothing is in flight
  for _ in {1..100}; do [[ $(info .busy) == false ]] && return; sleep 0.05; done
  echo "FAIL still busy"; failed=1
}
camera() { ctl camera | jq -r '"\(.x*10|round) \(.y*10|round) \(.zoom*100|round)"'; }
window() { # window APP_ID
  local n; n=$(ch windows | jq length)
  "$box" run foot -a "$1" -e sleep 600 > /dev/null 2>&1 & pids+=("$!")
  for _ in {1..100}; do (($(ch windows | jq length) > n)) && return; sleep 0.03; done
  echo "FAIL $1 did not open"; exit 1
}

ctl animations off
vin "move 5 5"
is "nothing to undo" "$(ch undo 2>&1 || true)" "lilithctl: none"
window a; window b; window c
settled
read -r a b c <<< "$(ids | tr '\n' ' ')"
ch propose "$a" -1500 -300 500 401 "$b" 0 0 640 480 "$c" 900 -301 333 777 > /dev/null
before=$(layout)
is "a proposal moves nothing" "$(info .proposal) $before" "3 $(layout)"
is "no outline unasked" "$(info .preview)" false
"$box" shot "$out/plain.png"
ch preview > /dev/null; sleep 0.2; "$box" shot "$out/preview.png"
differ=$(magick compare -metric AE "$out/plain.png" "$out/preview.png" null: 2>&1 | awk '{print ($1 > 0)}' || true)
is "the preview is on screen" "$differ" 1
is "the preview moves nothing" "$(layout)" "$before"
ch cancel > /dev/null; sleep 0.2; "$box" shot "$out/cancelled.png"
is "cancel leaves the same picture" "$(magick compare -metric AE "$out/plain.png" "$out/cancelled.png" null: 2>&1 | awk '{print $1}' || true)" 0
depth=$(info .undo)
ch propose "$a" -1500 -300 500 401 "$b" 0 0 640 480 "$c" 900 -301 333 777 > /dev/null
ch confirm > /dev/null
start=$(layout)
is "confirm places them" "$start" "$a:-1500,-300,500x401 $b:0,0,640x480 $c:900,-301,333x777"
is "as one operation" "$(info .undo)" $((depth + 1))
ch undo > /dev/null; is "undo" "$(layout)" "$before"
ch redo > /dev/null; is "redo" "$(layout)" "$start"

# A drag by hand, with and without the canvas moved and zoomed in between.
ctl camera-goto 0 0 1 > /dev/null
vin "move 300 200" "mods 64" "down" "rel 40 25 10 4" "up" "mods 0"; settled
moved=$(layout)
is "a drag moved a window" "$([[ $moved != "$start" ]] && echo yes)" yes
depth=$(info .undo)
vin "key super+ctrl+z"
is "Super+Ctrl+Z" "$(layout) $(info .undo)" "$start $((depth - 1))"
vin "key super+ctrl+shift+z"
is "Super+Ctrl+Shift+Z" "$(layout) $(info .undo)" "$moved $depth"
ctl camera-goto 4321 -765.4 0.6 > /dev/null
ch undo > /dev/null
is "undo from elsewhere on the canvas" "$(layout)" "$start"
is "shows where it happened" "$(camera)" "0 0 100"
ctl camera-goto 200 100 0.7 > /dev/null; ch redo > /dev/null
is "a camera that shows the change stays" "$(camera)" "2000 1000 70"
ch undo > /dev/null

# A shoved chain comes back whole, also when undone in mid-flight.
ctl animations on
ch propose "$a" -900 0 300 300 "$b" -550 0 300 300 "$c" -200 0 300 300 > /dev/null; ch confirm > /dev/null
ctl camera-goto -1100 -100 1 > /dev/null; sleep 0.7
row=$(layout); depth=$(info .undo)
px=350 py=250 # the middle of the first
vin "move $px $py" "mods 64" "down" "rel 700 0 25 8" "up" "mods 0"
settled
is "a push is one operation" "$(info .undo)" $((depth + 1))
is "the push moved all three" "$(jq -n --arg x "$row" --arg y "$(layout)" '[$x|split(" ")] == [$y|split(" ")] | not')" true
ch undo > /dev/null; is "undo of a push" "$(layout)" "$row"
vin "move $px $py" "mods 64" "down" "rel 700 0 25 8" "up" "mods 0"
ch undo > /dev/null; is "undo in mid-flight" "$(layout)" "$row"
sleep 0.4; is "and nothing glides on" "$(layout)" "$row"
ctl animations off

# Fullscreen is not part of the history: the place on the canvas underneath is.
ch propose "$b" 10 20 700 500 > /dev/null; ch confirm > /dev/null
ctl focus foot > /dev/null 2>&1 || true
ctl focus b > /dev/null; ctl fullscreen > /dev/null; sleep 0.3
ch undo > /dev/null
is "still fullscreen" "$(ctl state | jq -r '.clients[] | select(.app_id=="b") | "\(.fullscreen) \(.width)x\(.height)"')" "true 1920x1080"
ctl fullscreen > /dev/null; sleep 0.2
is "undo under fullscreen" "$(layout)" "$row"

# Points: alternative layouts of the same windows.
ch point save row > /dev/null
ch propose "$a" 0 -900 400 400 "$c" 700 900 444 333 > /dev/null; ch confirm > /dev/null
ch point save cross > /dev/null; cross=$(layout)
ch point propose row > /dev/null; ch confirm > /dev/null; is "point" "$(layout)" "$row"
ch point propose cross > /dev/null; ch confirm > /dev/null; is "the other point" "$(layout)" "$cross"
ch undo > /dev/null; is "a point is undone like a move" "$(layout)" "$row"

# A client that answers no configure must not hold up or bend the history.
slow=${pids[0]}
kill -STOP "$slow"
ch propose "$a" 5 6 901 702 > /dev/null; ch confirm > /dev/null
is "a stopped client is placed" "$(layout | cut -d' ' -f1)" "$a:5,6,901x702"
ch undo > /dev/null; is "and put back" "$(layout)" "$row"
kill -CONT "$slow"

# Closing in between: the survivors are restored, the slot's next owner is left alone.
ch propose "$a" 1 1 300 300 "$b" 2 2 300 300 "$c" 3 3 300 300 > /dev/null; ch confirm > /dev/null
kill "${pids[1]}"; for _ in {1..60}; do (($(ch windows | jq length) == 2)) && break; sleep 0.03; done
window d; settled
d=$(ids | grep -vx -e "$a" -e "$c")
is "the slot is used again, the ID is not" "$((d & 65535)) $((d == b))" "$((b & 65535)) 0"
there=$(ch windows | jq -c --argjson d "$d" '.[] | select(.id==$d) | [.x,.y,.width,.height]')
for ((i = $(info .undo); i > 0; i--)); do
  ch undo > /dev/null
  [[ $(layout) == *"$a:-900,0,300x300"*"$c:-200,0,300x300"* ]] && break
done
is "the survivors are back" "$(layout | tr ' ' '\n' | grep -v "^$d:" | tr '\n' ' ')" "$a:-900,0,300x300 $c:-200,0,300x300 "
is "the new window was not touched" "$(ch windows | jq -c --argjson d "$d" '.[] | select(.id==$d) | [.x,.y,.width,.height]')" "$there"

# Bounds, after more operations than are kept.
t0=$(date +%s%N)
for ((i = 0; i < 100; i++)); do
  printf 'chronos propose %d %d %d 300 300\nchronos confirm\n' "$a" $((i * 7 - 300)) $((i * -3))
done > "$out/moves"
while read -r line; do ctl $line > /dev/null; done < "$out/moves"
echo "     100 confirmed moves in $((($(date +%s%N) - t0) / 1000000)) ms, processes included"
is "at most 64 are kept" "$(info '"\(.undo) \(.redo) \(.bytes < 2097152)"')" "64 0 true"
for i in {1..64}; do ch undo > /dev/null; done
is "back to the oldest kept" "$(layout | tr ' ' '\n' | grep "^$a:")" "$a:$((35 * 7 - 300)),$((35 * -3)),300x300"
is "bad requests change nothing" "$(ch propose "$a" 1 2 3 2>&1 || true) $(ch windows | jq length)" \
  "lilithctl: chronos [windows|undo|redo|propose ID X Y W H ...|preview [off]|confirm|cancel|point save|propose|delete NAME] 3"
exit "$failed"
