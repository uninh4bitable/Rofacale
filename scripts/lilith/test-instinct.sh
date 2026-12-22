#!/usr/bin/env bash
# Instinct on real windows: silent when off, rules, learning, accepting, muting and undoing.
# Headless 1920x1080. Clients from tests/lilith/clients (test-clients.sh).
#   scripts/lilith/test-instinct.sh PREFIX [OUT_DIR]
set -euo pipefail
PREFIX=$(realpath "${1:?prefix with bin/lilith}")
cd "$(dirname "$0")/../.."
out=${2:-$(mktemp -d "${TMPDIR:-/tmp}/lilith-instinct.XXXXXXXX")}
mkdir -p "$out"
export SANDBOX="$out/sbx" LILITH_PREFIX="$PREFIX" XDG_STATE_HOME="$out/state"
tc=$(scripts/lilith/test-clients.sh)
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
offer() { ctl instinct | jq -c '.offer | if . then [.app, .side, .beside, .hits, .of] else null end'; }
habits() { ctl instinct | jq -c '.habits'; }
waitoffer() { for _ in {1..60}; do [[ $(offer) != null ]] && return; sleep 0.05; done; }
drag() { # drag X Y X2 Y2, by hand and let go at rest
  vin "move $1 $2" "mods 64" "down" "move $3 $4" "wait 150" "up" "mods 0"; sleep 0.4
}

kept=$SANDBOX/state/lilith/instinct
ctl animations off
vin "move 5 5"
open kitty foot -a kitty -e sleep 600; open zen foot -a zen -e sleep 600
k=$(id kitty) z=$(id zen)
place() { ctl chronos propose "$k" 100 100 400 300 "$z" 1200 600 400 300; ctl chronos confirm; }
place

# Off: drags teach nothing, a new window gets nothing, no file.
drag 1300 700 612 200; place
is "off, it learns nothing" "$(ctl instinct | jq -c '[.on, .learn, .habits]')" "[false,false,[]]"
kill "${pid[zen]}"; sleep 0.2; open zen foot -a zen -e sleep 600; z=$(id zen); sleep 0.8
is "nor offers" "$(offer)" null
is "nor writes" "$([[ -e $kept ]] && echo file || echo none)" none

# A rule: outline and reason for a new window, which stays where it is until accepted.
ctl instinct on; ctl instinct rule zen kitty right
place
kill "${pid[zen]}"; sleep 0.2; open zen foot -a zen -e sleep 600; z=$(id zen); before=$(at "$z")
waitoffer
is "a rule is offered" "$(offer)" '["zen","right","kitty",0,0]'
"$box" shot "$out/offer.png"
is "nothing moved" "$(at "$z" "$k")" "$before 100,100"
steps=$(ctl chronos | jq .undo)
vin "key super+alt+y"; sleep 0.1
is "accepted, it is beside kitty in one step" "$(at "$z" "$k") $(ctl chronos | jq .undo)" "512,100 100,100 $((steps + 1))"
is "and the offer is gone" "$(offer)" null
ctl chronos undo
is "one undo brings it back" "$(at "$z")" "$before"
is "accepting taught nothing" "$(habits)" "[]"

# Dismissed or muted.
again() { kill "${pid[zen]}"; sleep 0.2; open zen foot -a zen -e sleep 600; z=$(id zen); }
again; waitoffer; vin "key super+alt+n"
is "a dismissed offer is gone" "$(offer)" null
again; waitoffer
is "but made again for the next window" "$(offer)" '["zen","right","kitty",0,0]'
vin "key super+alt+m"; again; sleep 0.8
is "a muted one is not" "$(offer) $(ctl instinct | jq -c .muted)" 'null [["zen","kitty"]]'
ctl instinct unmute zen kitty
again; waitoffer
drag 150 150 200 180
is "moving a window withdraws it" "$(offer)" null
ctl instinct unrule zen kitty

# Learning: five drops beside kitty, each by hand. Undone ones and requests do not count.
ctl instinct learn on
for _ in {1..5}; do place; drag 1300 700 612 200; done
is "five drops were counted" "$(habits)" '[["zen","kitty","rrrrr"]]'
place
is "a request is not" "$(habits)" '[["zen","kitty","rrrrr"]]'
drag 1300 700 612 200; ctl chronos undo
is "nor an undone drop" "$(habits)" '[["zen","kitty","rrrrr"]]'
again; waitoffer
is "the habit is offered with its count" "$(offer)" '["zen","right","kitty",5,5]'
"$box" shot "$out/habit.png"
is "the file has programs and sides only" "$(tr '\n' ';' < "$kept")" "on;learn;need 5 80;habit zen kitty rrrrr;"
ctl instinct forget
is "forgotten" "$(habits) $(grep -c habit "$kept" || true)" "[] 0"
ctl instinct learn off; ctl instinct off
sum=$(sha256sum < "$kept"); place; drag 1300 700 612 200
is "off again, the file rests" "$(sha256sum < "$kept")" "$sum"
exit "$failed"
