#!/usr/bin/env bash
# Wormholes on real windows: visiting, going, sending a window or a group, and undoing it.
# Headless 1920x1080. Clients from tests/lilith/clients (test-clients.sh).
#   scripts/lilith/test-wormholes.sh PREFIX [OUT_DIR]
set -euo pipefail
PREFIX=$(realpath "${1:?prefix with bin/lilith}")
cd "$(dirname "$0")/../.."
out=${2:-$(mktemp -d "${TMPDIR:-/tmp}/lilith-wormholes.XXXXXXXX")}
mkdir -p "$out"
export SANDBOX="$out/sbx" LILITH_PREFIX="$PREFIX" XDG_STATE_HOME="$out/state"
tc=$(scripts/lilith/test-clients.sh); pane="$tc/pane/target/release/pane"
cargo build --quiet --release --offline --locked --manifest-path native/Cargo.toml -p lilithctl
lilithctl=$PWD/native/target/release/lilithctl
box=$PWD/scripts/lilith/sandbox.sh
declare -A pid
cleanup() {
  for p in "${pid[@]}"; do kill "$p" 2> /dev/null || true; done
  "$box" stop > /dev/null 2>&1 || true
}
trap cleanup EXIT
"$box" start > /dev/null
ctl() { "$box" run "$lilithctl" "$@"; }
vin() { "$box" run "$tc/vinput/target/release/vinput" "wait 20" "$@"; }
[[ $("$box" run printenv LILITH_SOCKET) == "$SANDBOX"/* ]] || { echo "not in the sandbox" >&2; exit 1; }
failed=0
is() { # is NAME GOT WANTED
  if [[ $2 == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1: got '$2', wanted '$3'"; failed=1; fi
}
id() { ctl state | jq -r --arg a "$1" '.clients[] | select(.app_id==$a) | .id'; }
at() { ctl chronos windows | jq -r --args '[.[] | {(.id|tostring): "\(.x),\(.y)"}] | add as $w | [$ARGS.positional[] | $w[.]] | join(" ")' "$@"; }
camera() { ctl camera | jq -r '"\(.x) \(.y) \(.zoom)"'; }
open() { # open NAME COMMAND...
  local n=$1 before; shift
  before=$(ctl state | jq '.clients | length')
  "$box" run "$@" > "$out/$n.log" 2>&1 & pid[$n]=$!
  for _ in {1..100}; do (($(ctl state | jq '.clients | length') > before)) && break; sleep 0.03; done
}

ctl animations off
vin "move 5 5"
open a "$pane" a; open b "$pane" b
open plock "$tc/plock/target/release/plock" none win 600
a=$(id a) b=$(id b) p=$(id plock)
ctl chronos propose "$a" 100 100 300 300 "$b" 450 700 300 300 "$p" 5000 3000 800 600; ctl chronos confirm

# Two ends, by key at the pointer.
ctl camera-goto 0 0 1
vin "move 1500 300" "key super+alt+w"
is "one end is no wormhole" "$(ctl wormhole | jq -c '[.half, (.wormholes | length)]')" "[true,0]"
ctl camera-goto 4400 2700 1
vin "move 960 200" "key super+alt+w"
is "the second end joins the first" "$(ctl wormhole | jq -c '[.half, .wormholes[0].ends]')" "[false,[[1500,300],[5360,2900]]]"
ctl camera-goto 0 0 1; sleep 0.1; "$box" shot "$out/marker.png"

# Holding looks there, letting go returns. The window there gets nothing.
home=$(camera) who=$(ctl debug | sed -n 's/^kbfocus=window:\([^ ]*\) .*/\1/p') steps=$(ctl chronos | jq .undo)
grep -vc configure "$out/plock.log" > "$out/lines" || true
vin "move 1500 300" "down" "wait 600" "up" & hold=$!; sleep 0.4
is "holding shows the other end" "$(camera)" "4400 2360 1"
wait $hold; sleep 0.1
is "letting go returns" "$(camera) $(ctl debug | sed -n 's/^kbfocus=window:\([^ ]*\) .*/\1/p') $(ctl chronos | jq .undo)" "$home $who $steps"
is "the window there got nothing" "$(grep -vc configure "$out/plock.log" || true)" "$(cat "$out/lines")"
vin "click"; sleep 0.1
is "a click goes there" "$(camera)" "4400 2360 1"
vin "move 960 540" "click"; sleep 0.1
is "and one on the marker there comes back" "$(camera)" "540 -240 1"

# Dropping a window on the marker sends it; one undo brings back window and view.
ctl camera-goto 0 0 1
vin "move 250 150" "mods 64" "down" "move 1500 300" "wait 60" "up" "mods 0"; sleep 0.2
is "the window is at the other end, beside what was there" "$(at "$a" | awk -F, '{print ($1 > 4000 && $2 > 2000)}') $(at "$p") $(at "$b")" "1 5000,3000 450,700"
is "with the view" "$(camera)" "4400 2360 1"
"$box" shot "$out/sent.png"
is "in one step" "$(ctl chronos | jq .undo)" $((steps + 1))
ctl chronos undo; sleep 0.1
is "one undo brings both back" "$(at "$a") $(camera)" "100,100 0 0 1"

# A group goes whole.
ctl nexus link "$a" "$b"
vin "move 250 150" "mods 64" "down" "move 1500 300" "wait 60" "up" "mods 0"; sleep 0.2
is "a group stays as it was" "$(ctl chronos windows | jq -c --argjson a "$a" --argjson b "$b" 'map({(.id|tostring): .}) | add | [.["\($b)"].x - .["\($a)"].x, .["\($b)"].y - .["\($a)"].y, .["\($a)"].x > 4000]')" "[350,600,true]"
ctl chronos undo; ctl nexus dissolve 1
is "and comes back" "$(at "$a" "$b")" "100,100 450,700"

# A hundred trips by request, then all undone that the history holds.
for _ in {1..50}; do ctl wormhole send 1 1 "$a"; ctl wormhole send 1 0 "$a"; done
back=$(at "$a"); ctl wormhole send 1 1 "$a"; ctl chronos undo
is "after a hundred trips an undo is exact" "$(at "$a" "$b" "$p")" "$back 450,700 5000,3000"

# Closed, nothing leads there any more.
vin "move 250 900" "wait 20"
ctl wormhole close 1
is "a closed wormhole takes no window" "$(ctl wormhole send 1 1 "$a" 2>&1 || true)" "lilithctl: none"
kill "${pid[a]}"; sleep 0.2
vin "move 5 5" "key super+alt+w"; ctl wormhole cancel
is "half a one can be dropped" "$(ctl wormhole)" '{"version":1,"half":false,"wormholes":[]}'
exit "$failed"
