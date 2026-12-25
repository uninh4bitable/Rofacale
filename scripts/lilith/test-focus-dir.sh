#!/usr/bin/env bash
# Super+arrows when the window with the focus is not in view: the last window in view was closed, or the
# camera was moved away. The way starts at the middle of the view. Headless 1920x1080, real key events.
#   scripts/lilith/test-focus-dir.sh PREFIX [OUT_DIR]
set -euo pipefail
PREFIX=$(realpath "${1:?prefix with bin/lilith}")
cd "$(dirname "$0")/../.."
out=${2:-$(mktemp -d "${TMPDIR:-/tmp}/lilith-focus-dir.XXXXXXXX")}
mkdir -p "$out"
export SANDBOX="$out/sbx" LILITH_PREFIX="$PREFIX" XDG_STATE_HOME="$out/state"
export LILITH_PALETTE="$out/palette" # else a session hands down its own
tc=$(scripts/lilith/test-clients.sh)
box=$PWD/scripts/lilith/sandbox.sh
declare -A pid
cleanup() {
  for p in "${pid[@]}"; do kill "$p" 2> /dev/null || true; done
  "$box" stop > /dev/null 2>&1 || true
}
trap cleanup EXIT
"$box" start > /dev/null
ctl() { "$box" run lilithctl "$@"; }
vin() { "$box" run "$tc/vinput/target/release/vinput" "wait 20" "$@"; }
[[ $("$box" run printenv LILITH_SOCKET) == "$SANDBOX"/* ]] || { echo "not in the sandbox" >&2; exit 1; }
failed=0
is() { # is NAME GOT WANTED
  if [[ $2 == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1: got '$2', wanted '$3'"; failed=1; fi
}
of() { ctl state | jq -r --arg a "$1" ".clients[] | select(.app_id==\$a) | $2"; }
focus() { ctl state | jq -r '[.clients[] | select(.focused) | .app_id] | join(" ")'; }
# The window with the focus, and whether it is in the middle of the screen.
seen() { ctl state | jq -r '[.clients[] | select(.focused)
  | "\(.app_id) \(if ((.x + .width / 2 - 960) | fabs) < 2 and ((.y + .height / 2 - 540) | fabs) < 2
                  then "centred" else "at \(.x),\(.y)" end)"] | join(" ")'; }
count() { ctl state | jq '.clients | length'; }
open() { # open NAME X Y
  local before; before=$(count)
  ctl place "$2" "$3" 600 400 > /dev/null
  "$box" run "$tc/pane/target/release/pane" "$1" > "$out/$1.log" 2>&1 & pid[$1]=$!
  for _ in {1..100}; do (($(count) > before)) && break; sleep 0.03; done
  sleep 0.1
}
shut() { # the window with the focus, as Super+Q does
  local before; before=$(count)
  vin "key super+q"
  for _ in {1..100}; do (($(count) < before)) && break; sleep 0.03; done
  sleep 0.1
}
fresh() { # nothing open, camera at home
  while (($(count) > 0)); do shut; done
  ctl camera-goto 0 0 1 > /dev/null
}

ctl animations off > /dev/null
vin "move 960 1070"

# One window is left, far to the right. It has the focus since the other one closed, unseen.
open far 3000 340; open near 660 340
is "the window in view has the focus" "$(focus)" "near"
shut
vin "key super+right"
is "the only window left, to the right" "$(seen)" "far centred"
fresh

# In every direction, and only there.
for way in "left -2400 340 right" "up 660 -1800 down" "down 660 2400 up"; do
  read -r key x y back <<< "$way"
  open far "$x" "$y"; open near 660 340; shut
  before=$(of far '"\(.x),\(.y)"')
  vin "key super+$back"
  is "nothing lies $back: the view stays" "$(of far '"\(.x),\(.y)"')" "$before"
  vin "key super+$key"
  is "the only window left, $key" "$(seen)" "far centred"
  fresh
done

# The way starts at what one sees, not at the window that got the focus unseen.
open left -2400 340; open right 3000 340; open near 660 340; shut
vin "key super+left"
is "to the left, past the one that has the focus" "$(seen)" "left centred"
vin "key super+right"
is "and to the right from there" "$(seen)" "right centred"
fresh
open right 3000 340; open further 5400 340; open near 660 340; shut
vin "key super+right"
is "the nearest one comes first" "$(seen)" "right centred"
fresh

# Its edge shows at the right: an arrow goes to it, not past it, and the other way it starts there.
open further 5400 340; open left -200 340; open edge 1800 340; open near 660 340; shut
vin "key super+right"
is "the one whose edge is in view" "$(seen)" "edge centred"
vin "key super+right"
is "and then the one behind it" "$(seen)" "further centred"
fresh
open left -200 340; open edge 1800 340; open near 660 340; shut
vin "key super+left"
is "away from the edge" "$(seen)" "left centred"
fresh

# Zoomed out more is in view, and the focus is where one sees it.
open further 3400 340; open right 1900 340; open near 660 340
ctl camera-goto 0 0 0.5 > /dev/null; shut
vin "key super+right"
is "in view when zoomed out: on to the next" "$(focus)" "further"
fresh

# With the window in view all is as before, also while the camera is still on its way.
ctl animations on > /dev/null
open c 5400 340; open b 3000 340; open a 660 340
vin "key super+right" "key super+right"
sleep 0.8
is "two quick steps go two windows on" "$(seen)" "c centred"
vin "key super+left"
sleep 0.8
is "and one back" "$(seen)" "b centred"
exit "$failed"
