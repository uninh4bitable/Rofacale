#!/usr/bin/env bash
# Morphosis on real windows: cards appear and go with the zoom, and a click on one is not the client's.
# Headless 1920x1080. Clients from tests/lilith/clients (test-clients.sh).
#   scripts/lilith/test-morphosis.sh PREFIX [OUT_DIR]
set -euo pipefail
PREFIX=$(realpath "${1:?prefix with bin/lilith}")
cd "$(dirname "$0")/../.."
out=${2:-$(mktemp -d "${TMPDIR:-/tmp}/lilith-morphosis.XXXXXXXX")}
mkdir -p "$out"
export SANDBOX="$out/sbx" LILITH_PREFIX="$PREFIX" XDG_STATE_HOME="$out/state"
tc=$(scripts/lilith/test-clients.sh)
cargo build --quiet --release --offline --locked --manifest-path native/Cargo.toml -p lilithctl
lilithctl=$PWD/native/target/release/lilithctl
box=$PWD/scripts/lilith/sandbox.sh
pids=()
cleanup() {
  for p in "${pids[@]}"; do kill "$p" 2> /dev/null || true; done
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
camera() { ctl camera | jq -r '"\(.x) \(.y) \(.zoom)"'; }
shot() { sleep 0.15; "$box" shot "$out/$1.png"; }
differ() { magick compare -metric AE "$out/$1.png" "$out/$2.png" null: 2>&1 | awk '{print ($1 > 0) ? "yes" : "no"}' || true; }
pointer() { grep -ci 'motion\|enter\|button' "$out/plock.log" || true; }

ctl animations off
vin "move 5 5"
"$box" run "$tc/plock/target/release/plock" none win 600 > "$out/plock.log" 2>&1 & pids+=($!)
for _ in {1..100}; do (($(ctl state | jq '.clients | length') == 1)) && break; sleep 0.03; done
for w in a b; do
  "$box" run foot -a org.test.$w sh -c 'yes text | head -40; sleep 600' > /dev/null 2>&1 & pids+=($!)
done
for _ in {1..100}; do (($(ctl state | jq '.clients | length') == 3)) && break; sleep 0.03; done
id() { ctl state | jq -r --arg a "$1" '.clients[] | select(.app_id==$a) | .id'; }
a=$(id org.test.a) b=$(id org.test.b) p=$(id plock)
ctl chronos propose "$p" 100 100 800 600 "$a" 1000 100 700 500 "$b" 1000 700 700 500; ctl chronos confirm
sleep 0.2

# Off by default, and off again leaves no trace.
ctl camera-goto 0 0 0.4; shot off
is "off by default" "$(ctl morphosis | jq .on)" false
ctl morphosis on; shot cards
is "at zoom 0.4 cards replace the windows" "$(differ off cards)" yes
ctl morphosis off; shot off2
is "switched off, the plain zoom is as before" "$(differ off off2)" no
ctl camera-goto 0 0 1; shot near; ctl morphosis on; shot near2
is "at zoom 1 nothing differs" "$(differ near near2)" no

# In and out around the thresholds: the same zoom always looks the same from the same side.
ctl camera-goto 0 0 0.52; shot half
for _ in 1 2 3 4 5; do for z in 0.4 0.43 0.45 0.47 0.52; do ctl camera-goto 0 0 "$z"; done; done
shot half2
is "swinging around the thresholds ends the same" "$(differ half half2)" no
ctl camera-goto 0 0 1; shot near3
is "and the windows are whole again" "$(differ near near3)" no

# The pointer over a card reaches no client; a click brings the window up and is swallowed.
ctl camera-goto 0 0 0.4
before=$(pointer)
vin "move 780 500" "move 790 510" "scroll 15"; sleep 0.1
is "the client under the card got nothing" "$(pointer)" "$before"
vin "click"; sleep 0.1
is "nor the click" "$(grep -c button "$out/plock.log" || true)" 0
is "the click brought its window up" "$(camera)" "-460 -140 1"
vin "move 960 540" "move 970 545" "click"; sleep 0.1
is "the next click is the client's" "$(grep -c button "$out/plock.log" || true)" 2

# Super+drag still moves the window behind a card.
ctl camera-goto 0 0 0.4
vin "move 780 500" "mods 64" "down" "rel 40 0 10 8" "up" "mods 0"; sleep 0.8
is "a card can be dragged" "$(ctl chronos windows | jq --argjson p "$p" '.[] | select(.id == $p) | .x >= 200')" true
ctl chronos undo

# Fullscreen, folding and closing from a card.
ctl focus org.test.a; ctl camera-goto 0 0 0.4; ctl fullscreen; shot full
ctl morphosis off; shot full2
is "a window in fullscreen is itself" "$(differ full full2)" no
ctl fullscreen; ctl morphosis on; ctl camera-goto 0 0 0.4; shot lone
ctl nexus link "$a" "$b"; shot joined
is "a group is joined by a line" "$(differ lone joined)" yes
ctl nexus fold 1; shot folded; ctl nexus unfold 1; shot joined2
is "folding and unfolding returns to the same" "$(differ joined joined2)" no
ctl nexus unlink "$b"; shot lone2
is "parted, the line is gone" "$(differ lone lone2)" no
kill "${pids[2]}"; sleep 0.2
is "closing a card leaves the others" "$(ctl state | jq '.clients | length')" 2
ctl morphosis off
exit "$failed"
