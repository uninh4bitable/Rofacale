#!/usr/bin/env bash
# Gravity on real windows: what the outlines show is what a drop does, in one step of Chronos.
# Headless 1920x1080. Clients from tests/lilith/clients (test-clients.sh).
#   scripts/lilith/test-gravity.sh PREFIX [OUT_DIR]
set -euo pipefail
PREFIX=$(realpath "${1:?prefix with bin/lilith}")
cd "$(dirname "$0")/../.."
out=${2:-$(mktemp -d "${TMPDIR:-/tmp}/lilith-gravity.XXXXXXXX")}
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
plan() { ctl gravity | jq -c '[.conflict, (.plan | map([.id, .x, .y]))]'; }
places() { ctl chronos windows | jq -c --argjson p "$(plan)" '[$p[0], ([.[] | select(.id as $i | $p[1] | any(.[0] == $i)) | [.id, .x, .y]] | sort)]'; }
put() { ctl chronos propose "$@" > /dev/null; ctl chronos confirm > /dev/null; }
open() { # open NAME COMMAND...
  local n=$1 before; shift
  before=$(ctl state | jq '.clients | length')
  "$box" run "$@" > "$out/$n.log" 2>&1 & pid[$n]=$!
  for _ in {1..100}; do (($(ctl state | jq '.clients | length') > before)) && break; sleep 0.03; done
}

ctl animations off
vin "move 5 5"
for w in a b c d; do open $w foot -a $w -e sleep 600; done
a=$(id a) b=$(id b) c=$(id c) d=$(id d)
row() { put "$a" 100 100 300 300 "$b" 412 100 300 300 "$c" 724 100 300 300 "$d" 1036 100 300 300; ctl camera-goto 0 0 1; }
home="100,100 412,100 724,100 1036,100"
row
is "off by default" "$(ctl gravity | jq .on)" false
ctl gravity on

# While held nothing else moves. The drop does what the plan said, and is one step.
steps=$(ctl chronos | jq .undo)
vin "move 200 200" "mods 64" "down" "rel 150 0 15 8" "wait 1500" "up" "mods 0" & drag=$!
sleep 0.9
"$box" shot "$out/held.png"
shown=$(plan)
is "held: only the dragged one moved" "$(at "$a" "$b" "$c" "$d")" "250,100 412,100 724,100 1036,100"
is "a plan for the three in the way" "$shown" "[false,[[$b,562,100],[$c,874,100],[$d,1186,100]]]"
wait $drag; sleep 0.1
"$box" shot "$out/dropped.png"
is "dropped: exactly as shown" "$(at "$a" "$b" "$c" "$d")" "250,100 562,100 874,100 1186,100"
is "one step" "$(ctl chronos | jq .undo)" $((steps + 1))
is "the plan is gone" "$(plan)" "[false,[]]"
ctl chronos undo
is "one undo brings the chain back" "$(at "$a" "$b" "$c" "$d")" "$home"

# Diagonal and fast, with animations: the windows end where they belong, without a throw.
ctl animations on
vin "move 200 200" "mods 64" "down" "rel 260 120 2 4" "up" "mods 0"; sleep 0.6
one=$(at "$a" "$b" "$c" "$d")
is "a fast drop is not thrown" "$(at "$a")" "360,220"
ctl chronos undo; sleep 0.3
vin "move 200 200" "mods 64" "down" "rel 260 120 2 4" "up" "mods 0"; sleep 0.6
is "the same drop, the same result" "$(at "$a" "$b" "$c" "$d")" "$one"
ctl chronos undo; ctl animations off; sleep 0.2; ctl camera-goto 0 0 1
is "undone" "$(at "$a" "$b" "$c" "$d")" "$home"

# Anchors, and no way out.
ctl gravity anchor "$c"
vin "move 200 200" "mods 64" "down" "rel 150 0 15 8" "up" "mods 0"; sleep 0.1
is "an anchored window stays" "$(at "$c" "$d")" "724,100 1036,100"
is "and the pushed one goes round" "$([[ $(at "$b") != 412,100 ]] && echo yes)" yes
ctl chronos undo
ctl gravity anchor "$b"
vin "move 200 200" "mods 64" "down" "rel 150 0 15 8" "wait 700" "up" "mods 0" & drag=$!; sleep 0.6
is "dropped on an anchor there is no plan" "$(plan)" "[true,[]]"
"$box" shot "$out/conflict.png"
wait $drag; sleep 0.1
is "then nothing but the dragged one moves" "$(at "$a" "$b" "$c" "$d")" "250,100 412,100 724,100 1036,100"
ctl chronos undo; ctl gravity free "$b"; ctl gravity free "$c"

# A group is one body, pushed and pushing.
ctl nexus link "$b" "$d"
vin "move 200 200" "mods 64" "down" "rel 150 0 15 8" "up" "mods 0"; sleep 0.1
is "pushed, its members keep their distance" "$(ctl chronos windows | jq -c --argjson b "$b" --argjson d "$d" 'map({(.id|tostring): .}) | add | [.["\($d)"].x - .["\($b)"].x, .["\($d)"].y - .["\($b)"].y]')" "[624,0]"
ctl chronos undo
is "and return together" "$(at "$a" "$b" "$c" "$d")" "$home"
ctl nexus dissolve "$(ctl nexus | jq '.groups[0].id')"

# Super+Ctrl+drag never pushes, as before.
vin "move 200 200" "mods 68" "down" "rel 150 0 15 8" "up" "mods 0"; sleep 0.2
is "Super+Ctrl+drag moves one only" "$(at "$b" "$c" "$d")" "412,100 724,100 1036,100"
ctl chronos undo

# A window closing during the drag leaves the plan; the held one closing ends it.
open e foot -a e -e sleep 600; e=$(id e)
row; put "$e" 1348 100 300 300
vin "move 200 200" "mods 64" "down" "rel 150 0 15 8" "wait 1200" "up" "mods 0" & drag=$!; sleep 0.6
kill "${pid[e]}"; sleep 0.3
is "a closed window is out of the plan" "$(plan)" "$shown"
wait $drag; sleep 0.1
is "and the drop holds" "$(at "$a" "$b" "$c" "$d")" "250,100 562,100 874,100 1186,100"
ctl chronos undo
vin "move 1100 200" "mods 64" "down" "rel -150 0 15 8" "wait 900" "up" "mods 0" & drag=$!; sleep 0.6
kill "${pid[d]}"; sleep 0.2
is "the held one closed: no plan is left" "$(plan)" "[false,[]]"
wait $drag; sleep 0.1
is "and nobody moved" "$(at "$a" "$b" "$c")" "100,100 412,100 724,100"

# A new window takes its place and the others make room, never overlapping it.
ctl camera-goto 0 0 1
open f foot -a f -e sleep 600; f=$(id f); sleep 0.2
is "around a new window nothing overlaps" "$(ctl chronos windows | jq --argjson f "$f" '(.[] | select(.id == $f)) as $n | [.[] | select(.id != $f and .x < $n.x + $n.width and $n.x < .x + .width and .y < $n.y + $n.height and $n.y < .y + .height)] | length')" 0
ctl gravity off
is "off again: no plan" "$(ctl gravity | jq -c '[.on, .plan]')" "[false,[]]"
exit "$failed"
