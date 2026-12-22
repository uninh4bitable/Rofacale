#!/usr/bin/env bash
# Defects found by the R17 audit (patches 0056 and wlroots 0010): a slow IPC subscriber, outlines after an
# offer, an offer after a push, locking under a drag, absolute motion and sending under a pointer lock, a
# group with a member in fullscreen and what shows through a window at zoom. A build with AddressSanitizer also proves the first two.
# Headless 1920x1080. Clients from tests/lilith/clients (test-clients.sh).
#   scripts/lilith/test-audit.sh PREFIX [OUT_DIR]
set -euo pipefail
PREFIX=$(realpath "${1:?prefix with bin/lilith}")
cd "$(dirname "$0")/../.."
out=${2:-$(mktemp -d "${TMPDIR:-/tmp}/lilith-audit.XXXXXXXX")}
mkdir -p "$out"
export SANDBOX="$out/sbx" LILITH_PREFIX="$PREFIX" XDG_STATE_HOME="$out/state"
tc=$(scripts/lilith/test-clients.sh)
cargo build --quiet --release --offline --locked --manifest-path native/Cargo.toml -p lilithctl
lilithctl=$PWD/native/target/release/lilithctl
box=$PWD/scripts/lilith/sandbox.sh
declare -A pid=()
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
alive() { if ctl state > /dev/null 2>&1; then echo yes; else echo no; fi; }
id() { ctl state | jq -r --arg a "$1" '.clients[] | select(.app_id==$a) | .id'; }
at() { ctl chronos windows | jq -r --argjson i "$1" '.[] | select(.id==$i) | "\(.x),\(.y)"'; }
where() { ctl debug | sed -n "s/^client $1 .*geom=\([-0-9,]*\) .*/\1/p"; } # also while locked
put() { ctl chronos propose "$@" > /dev/null; ctl chronos confirm > /dev/null; }
open() { # open NAME COMMAND...
  local n=$1 before; shift
  before=$(ctl state | jq '.clients | length')
  "$box" run "$@" > "$out/$n.log" 2>&1 & pid[$n]=$!
  for _ in {1..100}; do (($(ctl state | jq '.clients | length') > before)) && break; sleep 0.03; done
}
shut() { kill "${pid[$1]}" 2> /dev/null || true; wait "${pid[$1]}" 2> /dev/null || true; unset "pid[$1]"; sleep 0.2; }
pixel() { magick "$1" -format "%[hex:p{$2,$3}]" info: | cut -c1-6; }

# Three windows, in a new sandbox if the last part left none alive.
ready() {
  if [[ $(alive) == no ]]; then
    echo "FAIL the compositor died"; failed=1
    for p in "${pid[@]}"; do kill "$p" 2> /dev/null || true; done
    pid=()
    "$box" stop > /dev/null 2>&1 || true
    "$box" start > /dev/null
  fi
  if ((!${#pid[@]})); then
    ctl animations off
    vin "move 5 5"
    for w in a b c; do open $w foot -a $w -e sleep 600; done
    a=$(id a) b=$(id b) c=$(id c)
  fi
  put "$a" 100 100 300 300 "$b" 450 120 300 301 "$c" 1000 100 301 300
  ctl camera-goto 0 0 1
}
ready

# Subscribers that never read and ask for changes on the same connection. Which write finds the socket
# full, the event's or the reply's, depends on what came before, hence several.
"$box" run python3 - "$a" "$b" > "$out/slow.txt" 2>&1 << 'PY' || true
import os, socket, sys
a, b = (w.encode() for w in sys.argv[1:])
for before in range(24):
    s = socket.socket(socket.AF_UNIX)
    s.connect(os.environ["LILITH_SOCKET"])
    s.settimeout(3)
    try:
        s.sendall(b"subscribe\n" + b"nexus\n" * before)
        for _ in range(6000):
            s.sendall(b"nexus link %s %s\nnexus unlink %s\n" % (a, b, b))
    except BrokenPipeError:
        continue
    raise SystemExit("not dropped")
print("all dropped")
PY
is "subscribers that do not read are dropped" "$(tail -n 1 "$out/slow.txt")" "all dropped"
[[ $(alive) == no ]] || ctl nexus | jq -r '.groups[].id' | while read -r g; do ctl nexus dissolve "$g"; done

ready
# Chronos shows two boxes, Instinct one over them, and the first come back.
put "$b" 1500 700 300 301 "$c" 1000 3000 301 300
ctl instinct on; ctl instinct rule zen a above
ctl chronos propose "$a" 100 400 300 300 "$b" 450 500 300 301 > /dev/null; ctl chronos preview > /dev/null
open zen foot -a zen -e sleep 600
for _ in {1..60}; do [[ $(ctl instinct | jq .offer) != null ]] && break; sleep 0.05; done
is "an offer over a preview" "$(ctl instinct | jq -r '.offer.app')" zen
ctl instinct dismiss || true
for z in 0.7 0.5 0.9 1; do ctl camera-goto 0 0 $z || break; sleep 0.1; done
is "the preview comes back at every zoom" "$(alive) $(ctl chronos 2> /dev/null | jq .preview)" "yes true"
[[ $(alive) == no ]] || "$box" shot "$out/preview.png"
[[ $(alive) == no ]] || ctl chronos preview off > /dev/null; ctl chronos cancel > /dev/null || true; shut zen; sleep 0.2

ready
# A new window that has to push another aside gets its offer too, once that is out of the way.
put "$b" 1500 700 300 301
ctl instinct on; ctl instinct rule zen a above
open zen foot -a zen -e sleep 600
for _ in {1..60}; do [[ $(ctl instinct | jq .offer) != null ]] && break; sleep 0.05; done
is "it pushed one aside" "$([[ $(at "$c") == 1000,100 ]] && echo no || echo yes)" yes
is "and is offered its place" "$(ctl instinct | jq -r '.offer.app')" zen
ctl instinct dismiss || true; ctl instinct off; shut zen; sleep 0.2

ready
# The member in fullscreen keeps its place in the group.
ctl nexus link "$a" "$b" > /dev/null
put "$a" 100 100 300 300 "$b" 450 120 300 301
ctl focus b; vin "key super+f"; sleep 0.3
is "a member is in fullscreen" "$(ctl debug | grep '^client b ' | grep -o 'fullscreen=[01]')" fullscreen=1
ctl focus a; sleep 0.2
ctl camera-goto 0 0 1; sleep 0.2
vin "move 200 200" "mods 64" "down" "rel 60 40 6 8" "up" "mods 0"; sleep 0.2
moved=$(at "$a")
ctl focus b; sleep 0.1
if [[ $(ctl debug | grep '^client b ' | grep -o 'fullscreen=[01]') == fullscreen=1 ]]; then vin "key super+f"; sleep 0.3; fi
is "a group moves with a member in fullscreen" "$moved $(at "$b")" "160,140 510,160"
ctl nexus | jq -r '.groups[].id' | while read -r g; do ctl nexus dissolve "$g"; done

# Absolute positions under a pointer lock are steps between them, not from the cursor.
put "$a" 100 3000 300 300 "$b" 450 3000 300 301 "$c" 1000 3000 301 300
open plock env PLOCK_APP_ID=plock "$tc/plock/target/release/plock" lock win 600
p=$(id plock); put "$p" 200 200 800 600; ctl camera-goto 0 0 1; ctl focus plock
vin "move 500 500" "wait 200" "move 600 500" "wait 30" "move 600 500" "wait 30" "move 600 500" "wait 30" "move 610 500" "wait 100"
# The last three steps: 600 -> 600 -> 600 -> 610. The first lock position is wherever the cursor was.
sum=$(awk '$2 == "rel" {split($3, d, ","); print d[1]}' "$out/plock.log" | tail -n 3 | tr '\n' ' ')
is "a repeated position is no motion" "$sum" "0.00 0.00 10.00 "
is "nothing is sent from behind a pointer lock" "$(ctl wormhole send 1 0 "$b" 2>&1 | grep -o busy) $(ctl wormhole '' send 1 0 "$b" 2>&1 | grep -o busy)" "busy busy"
shut plock

# What a window declares opaque ends where it is shown to end, also when its buffer had no alpha before.
put "$a" 100 100 700 500 "$b" 450 3000 300 301 "$c" 1000 3000 301 300
for how in 1 later; do
  open half env PLOCK_HALF=$how PLOCK_APP_ID=half "$tc/plock/target/release/plock" none win 600
  h=$(id half); put "$h" 100 100 800 500; ctl focus half
  if [[ $how == later ]]; then ctl camera-goto 0 0 1; sleep 1.5; "$box" shot "$out/later-1.png"; shut half; break; fi
  for z in 1 0.75 0.5; do ctl camera-goto 0 0 $z; sleep 0.4; "$box" shot "$out/half-$z.png"; done
  shut half
done
for z in 0.5 0.75 1; do ctl camera-goto 0 0 $z; sleep 0.4; "$box" shot "$out/below-$z.png"; done
diffs() { # diffs SHOT ZOOM: in the clear half of the window, away from its edges
  local z=$2 area
  area=$(awk -v z="$z" 'BEGIN {ox = 960 - 960 * z; oy = 540 - 540 * z; printf "%dx%d+%d+%d", 240 * z, 400 * z, ox + 510 * z, oy + 150 * z}')
  magick compare -metric AE -extract "$area" "$out/$1-$z.png" "$out/below-$z.png" null: 2>&1 | awk '{print $1}'
}
for z in 1 0.75 0.5; do is "the clear half shows what is below, zoom $z" "$(diffs half $z)" 0; done
is "also after a buffer without alpha" "$(diffs later 1)" 0

# Locking the session ends the drag that was under way, also with another button down.
locks() { # locks NAME STEP...: the steps begin now, the lock screen comes 3 s later
  "$box" run "$tc/vinput/target/release/vinput" "wait 20" "${@:2}" &
  local steps=$!
  sleep 0.8; before=$(where a)
  "$box" run qs -p "$PWD/config/quickshell/mugen-shell/lock-shell.qml" > "$out/lock-$1.log" 2>&1 & pid[lock]=$!
  wait "$steps"
  is "$1: the session is locked" "$(ctl debug | grep -o 'locked=[01]' | head -1)" locked=1
}
put "$a" 100 100 300 300; ctl camera-goto 0 0 1
locks move "move 200 200" "mods 64" "down" "rel 40 0 4 8" "wait 3500" "rel 300 200 10 8" "wait 200" "up" "mods 0"
is "a drag was under way" "$before" 140,100
is "a locked session moves no window" "$(where a)" "$before"
is "and holds none" "$(ctl debug | grep -o 'cursor_mode=[0-9]*')" cursor_mode=0
for p in "${pid[@]}"; do kill -9 "$p"; wait "$p"; done 2> /dev/null || true; pid=()
"$box" stop > /dev/null 2>&1 || true; "$box" start > /dev/null
ready

# A drag and drop of the client keeps no keyboard behind the lock screen.
open drop env PLOCK_DRAG=1 PLOCK_APP_ID=drop "$tc/plock/target/release/plock" none win 600
d=$(id drop); put "$d" 200 200 800 600; ctl focus drop
vin "move 1500 900" "key d"; sleep 0.2
typed=$(grep -c ' key 32 ' "$out/drop.log" || true)
is "it reads the keyboard" "$((typed > 0))" 1
locks drop "move 500 500" "wait 100" "down" "wait 100" "rel 20 0 4 8" "wait 3500" "up" "wait 200" "key d" "wait 200"
is "the client started a drag" "$(grep -c ' drag$' "$out/drop.log")" 1
is "it reads nothing behind the lock screen" "$(grep -c ' key 32 ' "$out/drop.log")" "$typed"
exit "$failed"
