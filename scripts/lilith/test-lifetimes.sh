#!/usr/bin/env bash
# What outlives what: a window hidden or killed with its idle inhibitor or decoration, and outputs that are
# switched off, or pulled out (tests/lilith/unplug.c), and come back. Each case has its own headless session. On a build with -fsanitize=address (wlroots too,
# or the reads inside it go unseen) a report ends the compositor, and the case fails.
#   scripts/lilith/test-lifetimes.sh PREFIX [OUT_DIR]
set -euo pipefail
PREFIX=$(realpath "${1:?prefix with bin/lilith}")
cd "$(dirname "$0")/../.."
out=${2:-$(mktemp -d "${TMPDIR:-/tmp}/lilith-lifetimes.XXXXXXXX")}
mkdir -p "$out"
# The path of a socket has 107 characters at most: the sandboxes get short names, wherever OUT_DIR is.
boxes=$(mktemp -d "${TMPDIR:-/tmp}/life.XXXX")
trap 'rm -rf "$boxes"' EXIT
export LILITH_PREFIX="$PREFIX"
tc=$(scripts/lilith/test-clients.sh)
life=$tc/life/target/release/life
# shellcheck disable=SC2046 # a list of flags
cc -shared -fPIC -O1 -o "$boxes/unplug.so" tests/lilith/unplug.c \
  $(PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig:$HOME/.local/opt/lilith/lib/pkgconfig" pkg-config --cflags wlroots-0.19 wayland-server pixman-1)
asan=$(ldd "$PREFIX/bin/lilith" | sed -n 's/.*=> \(.*libasan[^ ]*\).*/\1/p')
box=$PWD/scripts/lilith/sandbox.sh

one() { # one CASE N: runs in a subshell of its own, prints its results
  local c=$1 n=$2 kids=() a b
  export SANDBOX="$boxes/$n" XDG_STATE_HOME="$out/$c/state" LILITH_PALETTE="$out/$c/palette"
  export SANDBOX_OUTPUTS=1
  [[ $c == two-* ]] && export SANDBOX_OUTPUTS=2
  mkdir -p "$out/$c"
  if [[ $c == pulled* ]]; then
    export LILITH_PREFIX="$boxes/$n.p"
    mkdir -p "$LILITH_PREFIX/bin"
    ln -s "$PREFIX/lib" "$PREFIX/share" "$LILITH_PREFIX/"
    mkfifo "$boxes/$n.f"
    printf '#!/bin/sh\nexport LD_PRELOAD="%s" UNPLUG_FIFO="%s"\nexec "%s" "$@"\n' "$asan $boxes/unplug.so" "$boxes/$n.f" "$PREFIX/bin/lilith" \
      > "$LILITH_PREFIX/bin/lilith"
    chmod +x "$LILITH_PREFIX/bin/lilith"
  fi
  # shellcheck disable=SC2329 # called by the trap
  cleanup() {
    for k in "${kids[@]}"; do kill "$k" 2> /dev/null || true; done
    "$box" stop > /dev/null 2>&1 || true
  }
  trap cleanup EXIT
  run() { timeout 20 "$box" run "$@"; }
  ctl() { run lilithctl "$@"; }
  vin() { # its positions are those of the whole layout
    VINPUT_EXTENT=$(ctl state | jq -r '.outputs | "\(map(.x + .width) | max)x\(map(.y + .height) | max)"') \
      run "$tc/vinput/target/release/vinput" "wait 20" "$@"
  }
  is() { if [[ $2 == "$3" ]]; then echo "ok   $c: $1"; else echo "FAIL $c: $1: got '$2', wanted '$3'"; fi; }
  there() { is "the compositor is there" "$(ctl state > /dev/null 2>&1 && echo yes || echo no)" yes; }
  output() { run "$life" output output "$@" > /dev/null; sleep 0.2; }
  cable() { echo "$*" > "$boxes/$n.f"; sleep 0.4; } # cable unplug NAME, cable plug NAME WIDTH HEIGHT
  at() { ctl state | jq -r '[.clients[] | "\(.app_id) \(.x),\(.y)"] | sort | join("  ")'; }
  # NAME OUTPUT X,Y from the corner of the output
  lie() { ctl state | jq -r '(.outputs | map({(.name): .}) | add) as $o | [.clients[] | "\(.app_id) \(.output) \(.x - $o[.output].x),\(.y - $o[.output].y)"] | sort[]'; }
  middle() { ctl state | jq -r --arg a "$1" '.clients[] | select(.app_id == $a) | "\(.x + .width / 2 | floor) \(.y + .height / 2 | floor)"'; }
  still() { local a b=; until a=$(lie); [[ $a == "$b" ]]; do b=$a; sleep 0.15; done; } # nothing glides any more
  # Who is in front where a and b overlap: it gets the focus from the pointer.
  touch_both() {
    local x y
    read -r x y < <(ctl state | jq -r '.clients[] | select(.app_id == "b") | "\(.x + 40) \(.y + 40)"')
    vin "move $x $y" "rel 2 2 1" "wait 60"
    ctl state | jq -r '.clients[] | select(.focused).app_id'
  }
  open() { # open NAME X Y
    ctl place "$2" "$3" 400 300 > /dev/null
    "$box" run "$life" "$1" map hold > "$out/$c/$1.log" 2>&1 & kids+=($!)
    for _ in {1..100}; do ctl state | jq -e --arg a "$1" 'any(.clients[]; .app_id == $a)' > /dev/null && break; sleep 0.03; done
    sleep 0.1
  }
  "$box" start > /dev/null
  [[ $("$box" run printenv LILITH_SOCKET) == "$SANDBOX"/* ]] || { echo "FAIL $c: not in the sandbox"; exit 1; }
  ctl animations off > /dev/null
  case $c in
    hidden-inhibitor)
      run "$life" v map inhibit wait 200 null wait 200 map wait 100 > /dev/null || true
      there
      "$box" run "$life" v map inhibit wait 200 null hold > /dev/null 2>&1 & kids+=($!)
      sleep 0.8
      timeout 2 "$box" run "$tc/idleprobe/target/release/idleprobe" 500 > "$out/$c/idle.log" || true
      is "a hidden window does not keep the session awake" "$(grep -c '^idled' "$out/$c/idle.log" || true)" 1 ;;
    live-inhibitor)
      "$box" run "$life" v map inhibit hold > /dev/null 2>&1 & kids+=($!)
      sleep 0.8
      timeout 2 "$box" run "$tc/idleprobe/target/release/idleprobe" 500 > "$out/$c/idle.log" || true
      is "a window in view does" "$(grep -c '^idled' "$out/$c/idle.log" || true)" 0 ;;
    decoration)
      run "$life" v role deco map wait 100 undeco wait 100 null wait 100 map wait 100 > /dev/null || true
      there
      # A client that dies takes the window before its decoration.
      run "$life" v role deco map wait 100 > /dev/null || true
      run "$life" w map wait 100 > /dev/null || true
      there ;;
    no-output)
      open a 500 300
      output HEADLESS-1 off
      vin "key super+period" "key super+left" "key super+tab" "key super+a" "key super+f" \
        "move 600 400" "click" "scroll 15" "mods 64" "down" "rel 50 50 5" "up" "mods 0" || true
      there ;;
    one-off)
      open a 500 300; open left -3000 300; open right 6000 300
      ctl focus a > /dev/null; ctl camera-goto 0 0 1 > /dev/null; a=$(at)
      output HEADLESS-1 off; output HEADLESS-1 on
      is "the only output goes and comes back: every window is where it was" "$(at)" "$a"
      is "and the focus too" "$(ctl state | jq -r '.clients[] | select(.focused).app_id')" a ;;
    two-right)
      open a 500 300; open left -3000 300; open right 3000 300; a=$(at)
      output HEADLESS-1 off
      is "the output on the right goes: nothing on the left one moves" "$(at)" "$a" ;;
    two-stay)
      vin "key super+period"
      open a 2100 300; open left 100 300; open right 6000 300
      a=$(ctl state | jq -r '(.outputs[] | select(.name == "HEADLESS-1").x) as $o | [.clients[] | "\(.app_id) \(.x - $o)"] | sort | join("  ")')
      output HEADLESS-2 off
      b=$(ctl state | jq -r '(.outputs[] | select(.name == "HEADLESS-1").x) as $o | [.clients[] | "\(.app_id) \(.x - $o)"] | sort | join("  ")')
      is "the output on the left goes: the other one keeps its canvas" "$b" "$a" ;;
    two-off)
      open a 500 300; open far 5000 300; open b 1000 400; still
      vin "move $(middle a)" "mods 68" "wait 20" "down" "rel 300 0 30 8" "wait 150" "up" "mods 0" # Super+Ctrl: over b
      still
      ctl focus a > /dev/null
      o=$(ctl state | jq -r '.clients[0].output'); a=$(lie); t=$(touch_both)
      output "$o" off
      is "its windows lie on the one that stays as they lay on it" "$(lie | sed 's/HEADLESS-[12]/O/g')" "$(sed 's/HEADLESS-[12]/O/g' <<< "$a")"
      is "all of them on that one" "$(ctl state | jq -r --arg o "$o" 'any(.clients[]; .output == $o)')" false
      is "the focus stays" "$(ctl state | jq -r '.clients[] | select(.focused).app_id')" a
      is "and so does which one is in front" "$(touch_both)" "$t"
      ctl focus b > /dev/null
      output "$o" on
      is "they go back with it" "$(lie)" "$a"
      is "and the focus with them" "$(ctl state | jq -r '.clients[] | select(.focused).app_id')" b ;;
    two-moved)
      open a 500 300; open b 1000 300; still
      o=$(ctl state | jq -r '.clients[0].output'); b=$(lie | grep '^b ')
      output "$o" off
      vin "move $(middle a)" "mods 64" "wait 20" "down" "rel 200 150 30 8" "wait 150" "up" "mods 0"
      still
      a=$(lie | grep '^a ')
      output "$o" on
      is "what a hand has moved meanwhile stays where it is" "$(lie | grep '^a ')" "$a"
      is "the others go back" "$(lie | grep '^b ')" "$b" ;;
    two-bound)
      open a 500 300; open b 1000 300; open c 1000 650; still
      o=$(ctl state | jq -r '.clients[0].output'); b=$(lie | grep '^c ')
      ctl nexus link $(ctl state | jq -r '[.clients[] | select(.app_id != "c").id] | join(" ")') > /dev/null
      output "$o" off
      open guest 600 650; still
      ctl nexus link $(ctl state | jq -r '[.clients[] | select(.app_id == "a" or .app_id == "guest").id] | join(" ")') > /dev/null
      a=$(lie | grep -v '^c ')
      output "$o" on
      is "a group that a window of the other output joined stays together" "$(lie | grep -v '^c ')" "$a"
      is "the one beside it goes back" "$(lie | grep '^c ')" "$b" ;;
    pulled)
      open a 500 300; open left -3000 300; open right 6000 300
      ctl focus a > /dev/null; ctl camera-goto 0 0 1 > /dev/null; a=$(at)
      cable unplug HEADLESS-1
      vin "key super+period" "key super+left" "key super+a" "move 600 400" "click" "mods 64" "down" "rel 50 50 5" "up" "mods 0" || true
      cable plug HEADLESS-1 1920 1080
      is "the only monitor is pulled out and put back: every window is where it was" "$(at)" "$a"
      is "and the focus too" "$(ctl state | jq -r '.clients[] | select(.focused).app_id')" a ;;
    pulled-other)
      open a 500 300; open far 4500 300
      ctl focus far > /dev/null; ctl camera-goto 4000 0 1 > /dev/null; a=$(at)
      cable unplug HEADLESS-1; cable plug DP-9 1920 1080
      is "another monitor comes instead: it shows what the first one showed" "$(at)" "$a" ;;
    pulled-locked)
      open a 500 300; a=$(at)
      "$box" run "$life" lock lock wait 2200 unlock wait 100 > "$out/$c/lock" 2>&1 & kids+=($!)
      sleep 0.6
      cable unplug HEADLESS-1; cable plug HEADLESS-1 1920 1080
      wait "${kids[-1]}" || true
      is "the session was locked, and is open again" "$(tr '\n' ' ' < "$out/$c/lock")" "locked true done "
      is "pulled out while locked: the window is where it was" "$(at)" "$a" ;;
  esac
}
cases=(hidden-inhibitor live-inhibitor decoration no-output one-off two-right two-stay two-off two-moved two-bound pulled pulled-other pulled-locked)
for i in "${!cases[@]}"; do (one "${cases[i]}" "$i") > "$out/${cases[i]}.log" 2>&1 & done
wait || true
failed=0
for c in "${cases[@]}"; do
  grep -E '^(ok|FAIL) ' "$out/$c.log" || { echo "FAIL $c: no result, see $out/$c.log"; failed=1; }
  if grep -q '^FAIL' "$out/$c.log"; then failed=1; fi
done
exit "$failed"
