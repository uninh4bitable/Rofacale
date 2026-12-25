#!/usr/bin/env bash
# Fullscreen and pointer-constraint regression checks, in a headless sandbox only.
#   scripts/lilith/test-fullscreen.sh PREFIX [OUTDIR]
# PREFIX holds the lilith binary under test in bin/ (other dirs may be symlinks to the installed
# prefix). Clients: pane, plock, vinput and xgrab (X11) from tests/lilith/clients (test-clients.sh).
set -euo pipefail
PREFIX=${1:?prefix with bin/lilith}
OUT=${2:-${TMPDIR:-/tmp}/lilith-fullscreen-tests}
REPO=$(cd "$(dirname "$0")/../.." && pwd)
TC=$("$REPO/scripts/lilith/test-clients.sh")
V="$TC/vinput/target/release/vinput"
P="$TC/plock/target/release/plock"
W="$TC/pane/target/release/pane"
X="$TC/xgrab/target/release/xgrab"
export SANDBOX="$OUT/sbx" LILITH_PREFIX="$PREFIX"
cd "$REPO"
mkdir -p "$OUT"

R() { scripts/lilith/sandbox.sh run "$@"; }   # refuses when the sandbox is down
# Clients run on the host: stop only the ones started here, by pid, never by name (a pattern
# would match the user's own programs too).
PIDS=()
bg() { scripts/lilith/sandbox.sh run "$@" & PIDS+=("$!"); }
px() { magick "$1" -format "%[hex:p{$2}]" info:; }
mon() { R lilithctl debug | grep '^mon ' | grep -o "$1=[^ ]*" | cut -d= -f2; }
client() { R lilithctl debug | grep "^client $1 " | grep -o 'fullscreen=[01]\|geom=[^ ]* [^ ]*' | tr '\n' ' '; }
states() { grep -E 'locked|UNLOCKED|confined|UNCONFINED|enter|LEAVE|tearing' "$1" | awk '{print $2}' | tr '\n' ' '; }
count() { grep -c " $2 " "$1" || true; }
reset() { if ((${#PIDS[@]})); then kill "${PIDS[@]}" 2> /dev/null || true; fi; PIDS=(); sleep 0.8; }

scripts/lilith/sandbox.sh stop > /dev/null 2>&1 || true
rm -rf "$SANDBOX"
scripts/lilith/sandbox.sh start --shell config/birthday/shell > /dev/null
sleep 8
[[ "$(R sh -c 'echo "$LILITH_SOCKET"')" == "$SANDBOX"/* ]] || { echo "not in the sandbox" >&2; exit 1; }

echo "== T1 fullscreen at camera 1234,-567 zoom 0.6: no border, scanned out"
R lilithctl camera-goto 1234 -567 0.6 > /dev/null; sleep 1.5
bg "$P" none fs 6 > "$OUT/t1.txt" 2>&1; sleep 2
scripts/lilith/sandbox.sh shot "$OUT/t1.png"
echo "  corners $(px "$OUT/t1.png" 0,0) $(px "$OUT/t1.png" 1919,0) $(px "$OUT/t1.png" 0,1079) $(px "$OUT/t1.png" 1919,1079) centre $(px "$OUT/t1.png" 960,540) (client 204060)"
echo "  $(client plock) direct_scanout=$(mon direct_scanout)"
reset

echo "== T2 one lock"
R "$V" "move 960 540"
bg "$P" lock fs 6 > "$OUT/t2.txt" 2>&1; sleep 1.5
R "$V" "rel 3000 0 30" "rel 0 2000 20"; sleep 5
echo "  $(states "$OUT/t2.txt") rel=$(count "$OUT/t2.txt" rel) motion=$(count "$OUT/t2.txt" motion)"
reset

echo "== T3 two constrained clients: confine (window) then lock (fullscreen)"
R "$V" "move 300 300"
bg "$P" confine win 12 > "$OUT/t3a.txt" 2>&1; sleep 1.5
R "$V" "move 960 540"
bg "$P" lock fs 9 > "$OUT/t3b.txt" 2>&1; sleep 2
R "$V" "rel 400 0 10" "rel 0 300 10"; sleep 8.5
echo "  window: $(states "$OUT/t3a.txt")"
echo "  game:   $(states "$OUT/t3b.txt") rel=$(count "$OUT/t3b.txt" rel) motion=$(count "$OUT/t3b.txt" motion)"
reset

echo "== T4 keyboard focus away and back with a locked fullscreen game"
bg "$W" pane > /dev/null 2>&1; sleep 1.5
R "$V" "move 960 540"
bg "$P" lock fs 10 > "$OUT/t4.txt" 2>&1; sleep 1.5
R "$V" "rel 50 0 5"; sleep 0.5
R lilithctl focus pane > /dev/null; sleep 0.5
R "$V" "rel 50 0 5"; sleep 0.5
R lilithctl focus plock > /dev/null; sleep 0.5
R "$V" "rel 50 0 5"; sleep 6
echo "  $(states "$OUT/t4.txt")"
reset

echo "== T5 leaving fullscreen restores geometry, camera and composition"
R lilithctl camera-goto 300 200 0.75 > /dev/null; sleep 1.5
bg "$W" pane > /dev/null 2>&1; sleep 1.5
before=$(client pane); camb=$(R lilithctl camera | cut -d, -f2-4)
R lilithctl fullscreen > /dev/null; sleep 1
during=$(client pane)
R lilithctl fullscreen > /dev/null; sleep 1
echo "  before $before cam $camb"
echo "  during $during"
echo "  after  $(client pane) cam $(R lilithctl camera | cut -d, -f2-4) direct_scanout=$(mon direct_scanout)"
reset

echo "== T6 idle pacing: commits in 2 s with nothing changing"
sleep 1; a=$(mon commit_seq); sleep 2; b=$(mon commit_seq)
echo "  commits=$((b - a)) failures=$(mon commit_failures)"

echo "== T7 game asking for async presentation (headless cannot tear: expect fallback, no stall)"
R "$V" "move 960 540"
PLOCK_TEAR=1 bg "$P" none fs 4 > "$OUT/t7.txt" 2>&1; sleep 1.5
a=$(mon commit_seq); sleep 1; b=$(mon commit_seq)
echo "  $(states "$OUT/t7.txt") frames/s=$((b - a)) direct_scanout=$(mon direct_scanout) tearing=$(mon tearing) failures=$(mon commit_failures)"
reset


# Xwayland starts lazily with the first X client; a window created while the xwm is still
# starting can lose its initial state. A real session has Xwayland up long before a game.
R xprop -root _NET_SUPPORTED > /dev/null 2>&1 || true
sleep 1

echo "== T8 X11 window asking for fullscreen before mapping, camera zoom 0.6"
R lilithctl camera-goto 1234 -567 0.6 > /dev/null; sleep 1
bg "$X" ewmh none 4 > "$OUT/t8.txt" 2>&1; sleep 2.5
echo "  $(R lilithctl debug | grep '^client ' | grep -o 'fullscreen=[01]\|geom=[^ ]* [^ ]*' | tr '\n' ' ')"
reset
R lilithctl camera-goto 0 0 1 > /dev/null; sleep 1

echo "== T9 X11 grab confined to a static override-redirect window (one pointer device throughout)"
bg "$V" "move 400 300" "wait 2500" "rel 3000 0 60" "wait 150" "rel 0 3000 60" "wait 1500" > /dev/null 2>&1
sleep 0.5
bg "$X" override-win confine 6 > "$OUT/t9.txt" 2>&1; sleep 6
echo "  grabbed=$(grep -c grabbed "$OUT/t9.txt") leave=$(grep -c LEAVE "$OUT/t9.txt" || true) last $(grep ' motion ' "$OUT/t9.txt" | tail -1 | awk '{print $2, $3}') (window 800x600)"
reset

echo "== T10 commit->present latency of a fullscreen game below the refresh rate (40 fps)"
R env PLOCK_LAT=25 "$P" none fs 6 2>&1 | grep latency | sed 's/^/  /'

frac() { magick "$1" -fill white -fuzz 2% +opaque '#204060' -fill black -opaque '#204060' -negate -format '%[fx:mean]' info:; }

echo "== T11 Super+Tab away from a locked fullscreen game and back"
bg "$W" pane > /dev/null 2>&1; sleep 1.5
R "$V" "move 960 540"
bg "$P" lock fs 10 > "$OUT/t11.txt" 2>&1; sleep 1.5
R "$V" "rel 40 0 4" "key super+tab" "wait 600"
scripts/lilith/sandbox.sh shot "$OUT/t11-away.png"
away=$(frac "$OUT/t11-away.png")
R "$V" "key super+tab" "wait 800" "move 960 540" "rel 40 0 4" "wait 300"
scripts/lilith/sandbox.sh shot "$OUT/t11-back.png"
echo "  game covers: away=$away back=$(frac "$OUT/t11-back.png") $(client plock)"
sleep 7
echo "  $(states "$OUT/t11.txt") rel=$(count "$OUT/t11.txt" rel)"
reset

echo "== T12 session lock while an X11 grab confines the pointer"
bg "$V" "move 400 300" "wait 6000" "rel 3000 0 60" "wait 200" > /dev/null 2>&1
sleep 0.5
bg "$X" override-win confine 10 > "$OUT/t12.txt" 2>&1; sleep 1.5
bg "$PWD/config/birthday/shell/scripts/shell.sh" lock > "$OUT/t12-lock.txt" 2>&1; sleep 7
echo "  $(R lilithctl debug | grep -o 'locked=[01]' | head -1) leave=$(grep -c LEAVE "$OUT/t12.txt" || true) motion after lock=$(awk '$2 == "motion" && $1 > 2' "$OUT/t12.txt" | wc -l)"
reset

scripts/lilith/sandbox.sh stop > /dev/null 2>&1 || true
