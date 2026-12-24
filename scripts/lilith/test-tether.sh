#!/usr/bin/env bash
# Tethers between real windows (docs/TETHERS.md): bound and cut, drawn, hauled, followed, together into
# the black hole, and what they cost when nothing moves. Headless 1920x1080, two outputs.
#   scripts/lilith/test-tether.sh PREFIX [OUT_DIR]
set -euo pipefail
PREFIX=$(realpath "${1:?prefix with bin/lilith}")
cd "$(dirname "$0")/../.."
out=${2:-$(mktemp -d "${TMPDIR:-/tmp}/lilith-tether.XXXXXXXX")}
mkdir -p "$out"
export SANDBOX="$out/sbx" LILITH_PREFIX="$PREFIX" XDG_STATE_HOME="$out/state" SANDBOX_OUTPUTS=2 VINPUT_EXTENT=3840x1080
export LILITH_PALETTE="$out/palette" # else a session hands down its own
tc=$(env -u CARGO_TARGET_DIR scripts/lilith/test-clients.sh)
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
at() { of "$1" '"\(.x),\(.y)"'; }
focus() { ctl state | jq -r '[.clients[] | select(.focused) | .app_id] | join(" ")'; }
bonds() { ctl tether | jq '.tethers | length'; }
limb() { ctl debug | grep "^tether limbs" | tr " " "\n" | sed -n "s/^$1=//p"; }
still() { for _ in {1..200}; do [[ $(limb awake) == 0 ]] && return; sleep 0.03; done; echo "FAIL it never comes to rest"; failed=1; }
gone() { for _ in {1..100}; do [[ $(limb limbs) == 0 ]] && break; sleep 0.03; done; limb limbs; }
put() { ctl chronos propose "$@" > /dev/null; ctl chronos confirm > /dev/null; sleep 0.45; }
quiet() { # until no window moves
  local was='' now same=0
  for _ in {1..80}; do
    now=$(ctl state | jq -c '[.clients[] | .x, .y]')
    if [[ $now == "$was" ]]; then ((++same == 4)) && return; else same=0; fi
    was=$now; sleep 0.05
  done
  echo "FAIL the windows never rest"; failed=1
}
gap() { ctl state | jq --arg a "$1" --arg b "$2" '[.clients[] | select(.app_id == ($a, $b))] | sort_by(.x) | .[1].x - .[0].x - .[0].width | round'; }
open() { # open NAME COMMAND...
  local n=$1 before; shift
  before=$(ctl state | jq '.clients | length')
  "$box" run "$@" > "$out/$n.log" 2>&1 & pid[$n]=$!
  for _ in {1..100}; do (($(ctl state | jq '.clients | length') > before)) && break; sleep 0.03; done
}

vin "move 960 1000"
open a foot -a a -e sleep 600; open b foot -a b -e sleep 600
put "$(id a)" 100 200 500 400 "$(id b)" 1100 300 500 400
ctl focus a

# Out of one window, and into another.
vin "key super+a"
is "it comes out of the window with the focus" "$(limb limbs) $(limb reach) $(bonds)" "1 1 0"
vin "key escape"
is "Escape takes it back" "$(limb reach) $(gone) $(bonds)" "0 0 0"
sleep 0.1; is "and what it needed" "$(limb programs)" "0"
vin "key super+a" "wait 150" "move 1300 500" "wait 100" "click"
is "a click shows it the other window" "$(bonds) $(limb reach)" "1 0"
is "both know" "$(of a .tethers) $(of b .tethers)" "1 1"
still; steps=$(limb steps) frames=$(limb frames); sleep 1
is "at rest it is not worked out, nor drawn" "$(($(limb steps) - steps)) $(($(limb frames) - frames))" "0 0"
ctl focus b; sleep 0.1; one=$(limb held); ctl focus a; sleep 0.1
is "whichever window is raised, the fingers stay on it" "$one $(limb held)" "1 1"
"$box" shot "$out/rest.png"
# On a light wall it is lit from above as well: what is red gets darker downwards.
printf '%s = %s\n' background '#070707ff' foreground '#c6c6c6ff' muted '#7a7a7aff' accent '#ebebebff' > "$LILITH_PALETTE"
ctl reload-colors > /dev/null; ctl realwall on ring inverted > /dev/null; sleep 0.4
"$box" shot "$out/day.png"
is "by day its light is above and its dark below" "$(magick "$out/day.png" -crop 60x700+820+300 +repage -depth 8 txt:- | sed -n 's/^[0-9]*,\([0-9]*\): (\([0-9]*\),\([0-9]*\),.*/\1 \2 \3/p' |
  awk '$2 > 1.5 * $3 + 4 { n[$1]++; sum[$1] += $2; if (!top) top = $1; end = $1 } END { mid = (top + end) / 2; for (y in n) { k = y < mid; c[k] += n[y]; s[k] += sum[y] }
    print (c[1] > 200 && s[1] / c[1] > 1.3 * s[0] / c[0]) }')" "1"
ctl realwall off > /dev/null; sleep 0.2
ctl focus a; vin "key super+a" "wait 60"; ctl focus b; vin "key super+a"
is "the same two once more: it lets go" "$(bonds) $(gone)" "0 0"
ctl focus a; vin "key super+a" "wait 60" "key super+a"
is "twice on one window: nothing" "$(bonds) $(limb reach)" "0 0"
is "bad requests are refused" "$(say tether link 1 2) $(say tether dance) $(say tether haul)" \
  "lilithctl: bad window lilithctl: tether [reach|link ID ID|cut ID|haul [WINDOW]|follow [WINDOW]] lilithctl: none"

# It pulls.
put "$(id a)" 700 200 400 300 "$(id b)" 1300 200 400 300
ctl tether link "$(id a)" "$(id b)" > /dev/null; still
vin "move 900 300" "mods 64" "wait 20" "down" "rel -120 0 12 10" "wait 200" "up" "mods 0"
is "loose, it moves nothing" "$(at b)" "1300,200"
vin "move 780 300" "mods 64" "wait 20" "down" "rel -500 0 25 10" "wait 700" "up" "mods 0"; sleep 0.4
is "drawn, it brings the other along, and not against it" "$(($(of b .x) < 1000)) $((($(gap a b)) > 20 && $(gap a b) < 300))" "1 1"
still; steps=$(limb steps); sleep 0.6; is "and rests again" "$(($(limb steps) - steps))" "0"

# It hauls.
put "$(id a)" 200 300 500 400 "$(id b)" 6000 2500 500 400
ctl focus a; vin "key super+shift+a"; sleep 0.85
is "from far out of view to beside it" "$(gap a b) $(of b '.y >= 0 and .y + .height <= 1080') $(at a) $(focus)" "56 true 200,300 a"
"$box" shot "$out/hauled.png"
vin "key super+shift+a"; sleep 0.85
is "and back to where it was" "$(at b)" "6000,2500"
open c foot -a c -e sleep 600
put "$(id a)" 100 300 500 400 "$(id b)" 1350 300 500 400 "$(id c)" 760 320 400 300
ctl focus a; vin "key super+shift+a"; quiet
is "what is in the way makes room" "$(gap a b) $(ctl state | jq '[.clients[] | {l: .x, t: .y, r: (.x + .width), d: (.y + .height)}] | . as $w | [range(3) as $i | range($i + 1; 3) as $k | $w[$i] as $a | $w[$k] as $b | select($a.l < $b.r and $b.l < $a.r and $a.t < $b.d and $b.t < $a.d)] | length')" "56 0"
"$box" shot "$out/crowd.png"
vin "key super+shift+a"; sleep 0.85

# The view goes along it.
put "$(id a)" 200 300 500 400 "$(id b)" 5000 300 500 400
ctl focus a; vin "key super+ctrl+a"; sleep 0.8
is "to the other window, which has the focus" "$(focus) $(of b '(.x + .width / 2) as $x | $x > 900 and $x < 1020')" "b true"
vin "key super+ctrl+a"; sleep 0.8
is "and back" "$(focus)" "a"
ctl camera-goto 0 0 1; sleep 0.4

# Whoever wants something.
put "$(id a)" 100 200 500 400 "$(id b)" 1100 300 500 400; still
open u foot -a u -o bell.urgent=yes -e sh -c 'sleep 1.2; printf "\a"; sleep 600'
put "$(id u)" 1100 760 400 250; ctl tether link "$(id a)" "$(id u)" > /dev/null; ctl focus a; steps=$(limb steps); sleep 1
is "it says so through it" "$(($(limb steps) > steps))" "1"
ctl focus a; sleep 0.1; is "one window, two of them" "$(of a .tethers) $(limb limbs) $(limb held)" "2 2 2"
kill "${pid[u]}"; wait "${pid[u]}" 2> /dev/null || true; sleep 0.1
is "a window that goes is let go of at once" "$(bonds) $(of a .tethers)" "1 1"

# A group on the other end.
put "$(id b)" 1300 200 300 300 "$(id c)" 1300 510 300 300 "$(id a)" 100 200 400 400
ctl nexus link "$(id b)" "$(id c)" > /dev/null
apart() { ctl state | jq -c '[(.clients[] | select(.app_id == ("b", "c")) | .x, .y)] | [.[2] - .[0], .[3] - .[1]]'; }
both=$(apart)
ctl focus a; vin "key super+shift+a"; quiet
is "a group comes as one" "$(apart) $(($(of b .x) < 800))" "$both 1"
vin "key super+shift+a"; quiet
is "and goes back as one" "$(apart) $(at b)" "$both 1300,200"
vin "move 200 300" "mods 64" "wait 20" "down" "rel 0 500 25 10" "wait 700" "up" "mods 0"; quiet
is "it is pulled as one, too" "$(apart)" "$both"
ctl nexus dissolve "$(of b .group)" > /dev/null

# Into the black hole and out again.
put "$(id a)" 200 200 400 300 "$(id b)" 1000 300 400 300 "$(id c)" 1500 700 300 300
hole() { for _ in {1..150}; do [[ $(ctl debug | sed -n 's/^abyss .*\bout=\([^ ]*\).*/\1/p' | sort -n | tail -1) == 0 ]] && return; sleep 0.03; done; echo "FAIL the hole stays"; failed=1; }
ctl focus a; vin "key super+shift+1" "wait 250"; "$box" shot "$out/abyss.png"; hole
is "what hangs together goes in together" "$(of a .abyss) $(of b .abyss) $(of c .abyss) $(bonds) $(gone)" "1 1 0 1 0"
vin "key super+1"; hole; sleep 0.2
is "and comes out still bound" "$(of a .abyss) $(of b .abyss) $(limb limbs)" "0 0 1"

# Fullscreen, another output, no animations.
ctl focus a; ctl fullscreen; sleep 0.3; is "none over a fullscreen window" "$(limb limbs) $(bonds)" "0 1"
ctl fullscreen; sleep 0.3; is "there again after it" "$(limb limbs)" "1"
ctl animations off; put "$(id a)" 200 300 400 300; sleep 0.1
is "without animations it is simply there" "$(limb limbs) $(limb awake)" "1 0"
ctl focus a; ctl tether haul > /dev/null; sleep 0.8; is "and hauls" "$(gap a b)" "56"
ctl animations on
ctl dpms off; sleep 0.2; ctl dpms on; sleep 0.3; is "an output that goes off keeps it" "$(bonds) $(limb limbs)" "1 1"

# What it leaves behind.
rss() { awk '/^VmRSS/ {print $2}' "/proc/$(pgrep -o -x -s "$(cat "$SANDBOX/pid")" lilith)/status"; } # Of this sandbox: others may run.
ctl tether cut "$(ctl tether | jq '.tethers[0].id')" > /dev/null; gone > /dev/null
rounds() { for ((r = 0; r < $1; r++)); do ctl tether link "$(id a)" "$(id b)" > /dev/null; sleep 0.05; ctl tether cut "$(ctl tether | jq '.tethers[0].id')" > /dev/null; gone > /dev/null; sleep 0.05; done; sleep 0.3; }
rounds 5; first=$(rss); last=$first; least=999999
for _ in 1 2 3; do rounds 5; now=$(rss); ((now - last < least)) && least=$((now - last)); last=$now; done
is "no memory is left behind ($first to $last KiB, at least $least in five rounds)" "$((least < 400 && last - first < 12000))" "1"
steps=$(limb steps); sleep 0.6; is "nor anything that runs" "$(limb limbs) $(limb nodes) $(limb programs) $(($(limb steps) - steps))" "0 0 0 0"

echo "output in $out"
exit $failed
