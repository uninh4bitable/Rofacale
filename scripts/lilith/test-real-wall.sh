#!/usr/bin/env bash
# Real Wall in the headless sandbox: what moves it, what stops it, and what it costs at rest.
# The counters come from `lilithctl debug`; a rest means none of them changes.
# scripts/lilith/test-real-wall.sh PREFIX [OUT_DIR]   (screenshots stay in OUT_DIR)
set -euo pipefail
export LILITH_PREFIX="${1:?prefix with bin/lilith}"
tc=$("$(dirname "$0")/test-clients.sh")
sandbox="$(dirname "$0")/sandbox.sh"
out=${2:-$(mktemp -d "${TMPDIR:-/tmp}/lilith-realwall.XXXXXXXX")}
mkdir -p "$out"
export SANDBOX="$out/sbx"
export LILITH_PALETTE="$SANDBOX/config/lilith/palette" # not the one of the session we run in
pids=()
stop_clients() {
  if ((${#pids[@]})); then kill "${pids[@]}" 2> /dev/null || true; wait "${pids[@]}" 2> /dev/null || true; fi
  pids=()
}
trap 'stop_clients; "$sandbox" stop' EXIT
failed=0
ctl() { "$sandbox" run lilithctl "$@"; }
input() { "$sandbox" run "$tc/vinput/target/release/vinput" "wait 10" "$@"; }
window() { "$sandbox" run "$tc/plock/target/release/plock" none "$@" > /dev/null 2>&1 & pids+=("$!"); sleep 0.3; still; }
# Until no window is opening or closing: the wall is in view through them.
still() {
  for _ in {1..100}; do
    grep -q '^windowfx open=0 close=0 ' <(ctl debug) && return
    sleep 0.05
  done
}
line() { ctl debug | grep '^realwall '; }
field() { line | grep -o " $1=[^ ]*" | cut -d= -f2; }
counters() { line | grep -o 'steps=.*'; }
commits() { ctl debug | grep '^mon ' | grep -o 'commit_seq=[0-9]*' | cut -d= -f2; }
shot() { "$sandbox" shot "$out/$1.png"; }
hash_of() { magick "$out/$1.png" -crop 960x960+480+60 +repage rgb:- | sha256sum | cut -c1-16; }
check() { # check NAME CONDITION...
  local name=$1
  shift
  if "$@"; then echo "  ok   $name"; else echo "  FAIL $name: $(line)" >&2; failed=1; fi
}
# Nothing of ours runs for two seconds, and the output is not committed either.
quiet() {
  local a b c d
  a=$(counters); c=$(commits)
  sleep 2
  b=$(counters); d=$(commits)
  [[ "$a" == "$b" && "$c" == "$d" && $(field due) == 0 && $(field timer) == 0 ]]
}
same() { [[ "$(hash_of "$1")" == "$(hash_of "$2")" ]]; }
differ() { ! same "$@"; }
moved() { (($(field steps) > $1)); }

echo "Real Wall test output in $out"
"$sandbox" start > /dev/null
[[ $("$sandbox" run printenv LILITH_SOCKET) == "$SANDBOX"/* ]]
magick -size 640x360 xc:'#804020' "$out/image.png"
ctl wallpaper "$out/image.png" > /dev/null
sleep 0.3; shot image

echo "== activation and rest"
ctl realwall on ring > /dev/null
sleep 0.3
check "rest schedules nothing" quiet
shot ring
check "the state object reports it" grep -q '"realwall":{"on":true,"object":"ring","spin":false,"inverted":false,"objects":\["ring","planet","eye"\]}' <(ctl state)
check "bad words are refused" bash -c '! "$0" run lilithctl realwall off nonsense 2> /dev/null' "$sandbox"
check "and change nothing" test "$(field object)" = ring

echo "== pointer"
input "move 300 300" "rel 900 400 60 8"
shot pointer
check "moving the pointer animates nothing" test "$(field steps)" = 0
check "and leaves the picture alone" same ring pointer

echo "== drag, inertia, rest"
input "move 700 500" "down" "rel 240 0 30 8" "wait 60" "up"
check "it moves" moved 10
sleep 2.5
shot drag
check "the object turned" differ ring drag
check "it came to rest" quiet
shot drag2
check "and stays where it stopped" same drag drag2

echo "== theme"
mkdir -p "${LILITH_PALETTE%/*}"
theme() { # theme TEXT ACCENT MUTED GROUND
  printf 'foreground = %s\naccent = %s\nmuted = %s\nbackground = %s\n' "$@" > "$LILITH_PALETTE"
  ctl reload-colors > /dev/null
  sleep 0.3
}
hue() { magick "$out/$1.png" -crop 960x960+480+60 +repage -format "%[fx:$2]" info:; }
theme '#47d45e' '#46ec60' '#2f923f' '#030703'; shot green
check "it takes the theme's colour" test "$(hue green 'mean.g>2*mean.r && mean.g>2*mean.b && mean.g>0.01')" = 1
check "and is at rest again" quiet
a=$(counters); theme '#47d45e' '#46ec60' '#2f923f' '#030703'
check "the same colours paint nothing" test "$a" = "$(counters)"
theme '#5b4b3c' '#5b4b3c' '#8a7967' '#f6efe6'; shot paper
check "a light theme stays on black, in its paper" test "$(hue paper 'mean.r>mean.b && maxima.g>0.85 && maxima.b>0.8 && mean.r<0.4')" = 1
input "move 700 500" "down" "rel 240 0 60 8" "up" &
sleep 0.25; theme '#e80c2c' '#8c001a' '#b00a25' '#060001'; wait $!
sleep 2.5; shot red
check "a change on the move keeps moving, in red" test "$(hue red 'mean.r>3*mean.g && mean.r>0.01')" = 1
check "and comes to rest" quiet
theme '#47d45e' '#46ec60' '#2f923f' '#030703'; shot green2
check "it had gone on turning" differ green green2
check "and is green once more" test "$(hue green2 'mean.g>2*mean.r')" = 1
input "move 700 500" "down" "rel 40 0 10 8" "up"; sleep 2.5; shot before
theme '#e80c2c' '#8c001a' '#b00a25' '#060001'; shot between
theme '#47d45e' '#46ec60' '#2f923f' '#030703'; shot after
check "colours do not turn it" same before after
check "though they did change" differ before between

echo "== inverted"
at() { magick "$out/$1.png" -format "%[hex:p{$2}]" info:; }
ctl realwall inverted > /dev/null; sleep 0.3; shot negative
check "the theme's light is the ground" test "$(hue negative 'maxima.g>0.9 && minima.g<0.05 && mean.g>2*mean.b')" = 1
check "around the object's characters too" test "$(magick "$out/negative.png" -crop 960x960+480+60 +repage -format %c histogram:info: | sort -rn | grep -om1 '#[0-9A-F]*')" = "#$(at negative 2,540)"
check "the change moved nothing" test "$(field steps)" = 0
check "and rests" quiet
theme '#5b4b3c' '#5b4b3c' '#8a7967' '#f6efe6'; shot paper
check "Paper prints on white" test "$(at paper 2,540)" = FFFFFF
check "in its own ink, not black" test "$(hue paper 'minima.r>0.3 && minima.r>minima.b')" = 1
theme '#ead4d2' '#000000' '#bb8985' '#772a29'; shot paper
check "so does its dark set" test "$(at paper 2,540) $(hue paper 'minima.r>0.4 && minima.g<0.25')" = "FFFFFF 1"
theme '#e80c2c' '#8c001a' '#b00a25' $'#060001\nwall = #610000'; shot own
check "a theme's own ground wins over its text" test "$(at own 2,540) $(hue own 'minima.r<0.05 && maxima.r<0.4')" = "610000 1"
theme '#47d45e' '#46ec60' '#2f923f' '#030703'; shot again
check "and goes with the theme" same negative again
ctl realwall normal > /dev/null; sleep 0.3; shot after
check "normal again, exactly as before" same before after
rm "$LILITH_PALETTE"
ctl reload-colors > /dev/null

echo "== keyboard"
n=$(field steps)
input "key super+shift+down"
sleep 0.1
check "a step of the canvas pushes it" moved "$n"
sleep 2
shot keyboard
check "on the other axis too" differ drag keyboard
check "and it rests" quiet

echo "== zoom"
ctl zoom -0.5 > /dev/null
sleep 2.5
shot zoom
check "the object shrinks" differ keyboard zoom
check "and rests" quiet
ctl zoomreset > /dev/null
sleep 2.5
shot unzoom
check "zooming back restores it exactly" same keyboard unzoom

echo "== planet"
ctl realwall planet > /dev/null
sleep 0.3; shot planet
check "the other object shows" differ unzoom planet
check "and rests" quiet

echo "== eye"
# Beside the ball: a pointer on it leaves the blood elsewhere than it was.
input "move 960 40"
ctl realwall eye > /dev/null
sleep 0.3; shot eye-ahead
check "the eye shows" differ planet eye-ahead
check "and rests, looking at the pointer already" quiet
input "move 200 40"; sleep 1.5; shot eye-aside
check "it follows the pointer" differ eye-ahead eye-aside
check "and rests on it" quiet
input "move 960 40"; sleep 1.5; shot eye-back
check "looking back shows the same as before" same eye-ahead eye-back
n=$(field steps)
input "move 700 40" "down" "rel 200 0 20 8" "up" "move 960 40"; sleep 2
check "a push on the canvas moves it" moved "$n"
shot eye-pushed
check "and it comes back" same eye-ahead eye-pushed
input "move 700 560" "rel 400 0 20 8"; shot eye-hurt; sleep 3; shot eye-calm
check "it feels the pointer pass over it" differ eye-hurt eye-calm
check "and calms down until nothing runs" quiet
n=$(field steps)
ctl realwall spin > /dev/null; sleep 1
check "by itself it breathes" moved "$n"
rate=$(field steps); sleep 2; rate=$((($(field steps) - rate) / 2))
echo "       breathing: $rate steps/s"
check "slower than the free spin unless it blinks" test "$rate" -ge 8 -a "$rate" -le 90
ctl realwall reactive > /dev/null; sleep 3
check "at rest" quiet

echo "== Super+W"
check "opens nothing while on" test "$(input "key super+w" 2>&1; ctl debug | grep -c '^client ' || true)" = 0

echo "== under windows"
# What moved is replaced piece by piece in each buffer of the output. Afterwards all of them must
# show what painting everything at once gives, also around a window and through a translucent one.
terminal() { # terminal X Y W H ALPHA
  ctl place "$1" "$2" "$3" "$4" > /dev/null
  "$sandbox" run foot -o cursor.blink=no -o colors-dark.alpha="$5" sleep 60 > /dev/null 2>&1 & pids+=("$!")
  sleep 0.8
}
terminal 300 180 500 420 1.0
terminal 900 420 640 380 0.5
for object in planet ring eye; do
  ctl realwall "$object" > /dev/null
  input "move 960 60" "down" "rel 260 90 40 7" "rel -300 -60 40 7" "up"
  sleep 2
  check "$object: moved and at rest" quiet
  for i in 1 2 3; do shot "$object-buffer$i"; done
  ctl realwall inverted > /dev/null; ctl realwall normal > /dev/null; sleep 0.3
  shot "$object-whole"
  for i in 1 2 3; do
    check "$object: buffer $i is complete" cmp -s <(magick "$out/$object-buffer$i.png" rgb:-) <(magick "$out/$object-whole.png" rgb:-)
  done
done
ctl realwall planet > /dev/null
stop_clients; sleep 0.5

echo "== covered by a window"
ctl camera-goto 0 0 1 > /dev/null; sleep 2
ctl place 0 0 1920 1080 > /dev/null
window win 60
check "an unseen object is paused" test "$(field paused)" = 1
n=$(field steps)
ctl camera-goto 60 40 1 > /dev/null; sleep 1.2; ctl camera-goto 0 0 1 > /dev/null; sleep 1.2
check "moving the canvas under the window costs nothing" test "$(field steps)" = "$n"
ctl realwall eye > /dev/null; sleep 0.3
n=$(field steps)
input "move 300 300" "move 1500 800"; sleep 0.5
check "nor does the pointer over a hidden eye" test "$(field steps)" = "$n"
ctl realwall planet > /dev/null
stop_clients; sleep 0.2; still; sleep 0.3
check "shows again unpaused" test "$(field paused)" = 0
check "at rest" quiet

echo "== fullscreen"
shot before-fs
n=$(field steps)
ctl realwall spin > /dev/null; sleep 0.5
check "free spin runs" moved "$n"
window fs 60
sleep 0.5
check "paused" test "$(field paused)" = 1
a=$(counters); sleep 2; b=$(counters)
check "no updates, timers or frame requests" test "$a" = "$b"
check "direct scanout" grep -q 'direct_scanout=1' <(ctl debug)
stop_clients; sleep 0.5
n=$(field steps); sleep 0.5
check "spins on afterwards" moved "$n"

echo "== Game Mode"
ctl animations off > /dev/null; sleep 0.3
check "nothing runs" quiet
shot game1; sleep 0.5; shot game2
check "the picture holds" same game1 game2
input "move 700 500" "down" "rel 200 0 20 8" "up"
sleep 1.5
check "dragging the canvas does not wake it" test "$(field due)$(field timer)" = 00
ctl animations on > /dev/null; sleep 0.5
n=$(field steps); sleep 0.5
check "spins on afterwards" moved "$n"

echo "== output off"
ctl dpms off > /dev/null; sleep 0.3
a=$(counters); sleep 1.5; b=$(counters)
check "nothing runs" test "$a" = "$b"
ctl dpms on > /dev/null; sleep 0.5
n=$(field steps); sleep 0.5
check "spins on afterwards" moved "$n"
rate=$(field steps); sleep 2; rate=$((($(field steps) - rate) / 2))
echo "       free spin: $rate steps/s"
check "at a fixed cadence" test "$rate" -ge 25 -a "$rate" -le 40
ctl realwall reactive > /dev/null; sleep 0.3
check "reactive again: rest" quiet

echo "== restoration"
magick -size 640x360 xc:'#208040' "$out/image2.png"
ctl wallpaper "$out/image2.png" > /dev/null
sleep 0.2
check "a new image waits while on" test "$(field object)" = planet
ctl realwall off > /dev/null
sleep 0.3; shot restored
check "the last image is back" test "$(magick "$out/restored.png" -format '%[hex:p{10,10}]' info:)" = 208040
check "and nothing of ours is left" test -z "$(line || true)"
ctl wallpaper "$out/image.png" > /dev/null
sleep 0.3; shot image-again
check "wallpapers work as before" same image image-again
grep -i "error\|assert\|panic" "$SANDBOX/lilith.log" | grep -v 'Birthday Parasite: no sprites' && failed=1
((failed == 0)) && echo "PASS real wall"
exit "$failed"
