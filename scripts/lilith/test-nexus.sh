#!/usr/bin/env bash
# Nexus on real windows: groups that move, fold and follow as one, and visits that reach no client.
# Headless 1920x1080. Clients from tests/lilith/clients (test-clients.sh).
#   scripts/lilith/test-nexus.sh PREFIX [OUT_DIR]
set -euo pipefail
PREFIX=$(realpath "${1:?prefix with bin/lilith}")
cd "$(dirname "$0")/../.."
out=${2:-$(mktemp -d "${TMPDIR:-/tmp}/lilith-nexus.XXXXXXXX")}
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
at() { ctl chronos windows | jq -r --argjson i "$1" '.[] | select(.id==$i) | "\(.x),\(.y)"'; }
nx() { ctl nexus "$@"; }
groups() { nx | jq -c '.groups | map([.id, .folded, (.windows|length)])'; }
visible() { ctl debug | awk '$1=="client" && $6=="visible=1" {print $2}' | sort | tr '\n' ' '; }
focused() { ctl debug | sed -n 's/^kbfocus=window:\([^ ]*\) .*/\1/p'; }
camera() { ctl camera | jq -r '"\(.x) \(.y) \(.zoom)"'; }
put() { ctl chronos propose "$@" > /dev/null; ctl chronos confirm > /dev/null; }
open() { # open NAME COMMAND...
  local n=$1 before; shift
  before=$(ctl state | jq '.clients | length')
  "$box" run "$@" > "$out/$n.log" 2>&1 & pid[$n]=$!
  for _ in {1..100}; do (($(ctl state | jq '.clients | length') > before)) && break; sleep 0.03; done
}

ctl animations off
vin "move 5 5"
for w in a b c; do open $w foot -a $w -e sleep 600; done
open plock "$tc/plock/target/release/plock" none win 600
a=$(id a) b=$(id b) c=$(id c) p=$(id plock)
put "$a" 100 100 300 300 "$b" 450 120 300 301 "$c" 1000 100 301 300 "$p" 100 3000 800 600
ctl camera-goto 0 0 1

# The key joins the focused window with the one focused before it.
ctl focus a; ctl focus b; vin "key super+alt+g"
is "Super+Alt+G links a pair" "$(groups)" "[[1,false,2]]"
steps=$(ctl chronos | jq .undo)
vin "move 200 200" "mods 64" "down" "rel 60 40 6 8" "up" "mods 0"
is "dragging one moves both alike" "$(at "$a") $(at "$b")" "160,140 510,160"
is "as one step" "$(ctl chronos | jq .undo)" $((steps + 1))
ctl chronos undo
is "undone together" "$(at "$a") $(at "$b")" "100,100 450,120"

# The group pushes others as one body and is not pushed apart.
ctl animations on
vin "move 200 200" "mods 64" "down" "rel 400 0 20 8" "up" "mods 0"; sleep 1.2
is "a pushing group stays rigid" "$(at "$a") $(at "$b")" "500,100 850,120"
is "and what it met moved" "$(($(at "$c" | cut -d, -f1) >= 1150))" 1
ctl chronos undo
is "the push is undone with the group" "$(at "$a") $(at "$b") $(at "$c")" "100,100 450,120 1000,100"
vin "move 1100 200" "mods 64" "down" "rel -300 0 20 8" "up" "mods 0"; sleep 1
is "nothing pushes a member away" "$(at "$a") $(at "$b")" "100,100 450,120"
ctl chronos undo; ctl animations off

# Folding: one symbol, windows alive and out of the way of focus.
"$box" shot "$out/open.png"
ctl focus a; nx fold 1; sleep 0.2
"$box" shot "$out/folded.png"
is "folded" "$(groups) $(visible)" "[[1,true,2]] c plock "
is "their programs live on" "$(kill -0 "${pid[a]}" "${pid[b]}" && echo yes)" yes
is "the keyboard went to a visible window" "$([[ $(focused) != a && $(focused) != b ]] && echo yes)" yes
for _ in 1 2 3; do vin "key super+tab"; done
is "Super+Tab never lands on a hidden one" "$([[ $(focused) != a && $(focused) != b ]] && echo yes)" yes
ctl camera-goto 0 0 1
vin "move 250 250" "mods 64" "down" "rel 200 90 10 8" "up" "mods 0"
is "Super and drag on the symbol moves the group" "$(at "$a") $(at "$b") $(groups)" "300,190 650,210 [[1,true,2]]"
ctl chronos undo
vin "move 250 250" "click"
is "a click on the symbol unfolds" "$(groups) $(visible) $(focused)" "[[1,false,2]] a b c plock  a"
sleep 0.2; vin "move 5 5"; ctl focus a; ctl camera-goto 0 0 1; sleep 0.2
nx fold 1; ctl focus b
is "asking for a hidden window unfolds" "$(groups) $(focused)" "[[1,false,2]] b"
vin "key super+alt+f"; is "Super+Alt+F folds" "$(groups)" "[[1,true,2]]"
vin "key super+alt+f"; is "and unfolds" "$(groups)" "[[1,false,2]]"

# Excluded: a fullscreen window neither joins nor lets its group fold.
ctl focus c; ctl fullscreen; sleep 0.2
is "a fullscreen window cannot join" "$(nx link "$a" "$c" 2>&1 || true)" "lilithctl: bad window"
ctl fullscreen; ctl focus b; ctl fullscreen; sleep 0.2
is "nor its group fold" "$(nx fold 1 2>&1 || true)" "lilithctl: bad window"
ctl fullscreen; sleep 0.2

# Its leader may close, folded or not.
nx link "$a" "$c"; is "a third joins" "$(groups)" "[[1,false,3]]"
nx fold 1; kill "${pid[a]}"; for _ in {1..60}; do [[ -z $(id a) ]] && break; sleep 0.03; done
is "the leader closed, the others stay folded" "$(groups) $(visible)" "[[1,true,2]] plock "
kill "${pid[b]}"; for _ in {1..60}; do [[ -z $(id b) ]] && break; sleep 0.03; done
is "the last one is shown again" "$(groups) $(visible)" "[] c plock "

# A reader that starts late or again gets everything, then only what changes.
open d foot -a d -e sleep 600; d=$(id d)
"$box" run timeout 1.5 "$lilithctl" subscribe > "$out/events" & sub=$!
sleep 0.3; nx link "$c" "$d"; nx name 2 trabajo; nx fold 2; nx dissolve 2; wait $sub || true
is "each change is told once" "$(grep -c '"event":"nexus"' "$out/events")" 4
is "in order" "$(grep '"event":"nexus"' "$out/events" | jq -r .revision | sort -cn && echo yes)" yes

# Visits. plock prints every pointer event it gets; it is at the place visited.
ctl camera-goto -460 2700 1; ctl mark save 1 "Lejos"
ctl camera-goto 12.25 -7.5 0.8; ctl focus c; ctl camera-goto 12.25 -7.5 0.8; sleep 0.2
vin "move 960 600"; sleep 0.1
home=$(camera) steps=$(ctl chronos | jq .undo) who=$(focused)
grep -c . "$out/plock.log" > "$out/lines" || true
vin "hold super+alt+1 500" & hold=$!; sleep 0.3
is "while the key is down the place shows" "$(ctl camera | jq -r '"\(.x) \(.y) \(.zoom)"')" "-460 2700 1"
is "and the keyboard stays" "$(focused)" "$who"
wait $hold; sleep 0.1
is "the key up goes back" "$(camera) $(focused)" "$home $who"
for i in {1..100}; do
  printf 'visit -460 2700 1\n'; printf 'visit back\n'
done | while read -r line; do ctl $line; done
is "a hundred visits leave no trace" "$(camera) $(focused) $(ctl chronos | jq .undo)" "$home $who $steps"
ctl visit -460 2700 1; vin "move 900 500" "move 1000 600" "scroll 20" "click right"
is "a right click goes back" "$(camera) $(focused)" "$home $who"
sleep 0.2
is "the window visited got nothing" "$(grep -c . "$out/plock.log" || true)" "$(cat "$out/lines")"
ctl visit -460 2700 1; vin "move 960 540" "click"
is "a left click stays" "$(camera) $(focused)" "-460 2700 1 plock"
is "and is not passed on" "$(grep -ci 'button\|press' "$out/plock.log" || true)" 0
is "a late request of a released key is refused" "$(ctl visit-held 0 0 1 2>&1 || true)" "lilithctl: released"
ctl visit 0 0 1; vin "key super+alt+u"
is "any other key ends the visit first" "$(camera)" "-460 2700 1"
ctl visit 0 0 1; kill "${pid[plock]}"; for _ in {1..60}; do [[ -z $(id plock) ]] && break; sleep 0.03; done; ctl visit back
is "the focused window closed meanwhile: another has the keyboard" "$([[ -n $(focused) && $(focused) != plock ]] && echo yes)" yes

# On two outputs the group goes to the other one whole, folded too.
"$box" stop > /dev/null
export VINPUT_EXTENT=3840x1080
SANDBOX_OUTPUTS=2 "$box" start > /dev/null
ctl animations off
vin "move 5 5"
open a foot -a a -e sleep 600; open b foot -a b -e sleep 600
a=$(id a) b=$(id b)
put "$a" 100 100 300 300 "$b" 450 120 300 301
apart() { ctl chronos windows | jq -r --argjson a "$a" --argjson b "$b" 'map({key:"\(.id)",value:.}) | from_entries | .["\($a)"] as $p | .["\($b)"] as $q | "\($q.x-$p.x),\($q.y-$p.y) \($p.output==$q.output)"'; }
outputs() { ctl state | jq -r '[.clients[] | .output] | unique | join(" ")'; }
nx link "$a" "$b"; ctl focus b
first=$(outputs)
vin "key super+shift+period"; sleep 0.1
is "the whole group changed output" "$([[ $(outputs) != "$first" && $(outputs) != *" "* ]] && echo yes)" yes
is "with its members as far apart as before" "$(apart)" "350,20 true"
nx fold 1; nx unfold 1; ctl focus a
vin "key super+shift+period"; sleep 0.1
is "and came back" "$(outputs) $(apart)" "$first 350,20 true"
ctl chronos undo; is "undo sends it over again" "$([[ $(outputs) != "$first" ]] && apart)" "350,20 true"
exit "$failed"
