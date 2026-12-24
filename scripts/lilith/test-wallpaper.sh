#!/usr/bin/env bash
# `birthday-shell wall` and `shot`: pictures, films (a real mpv behind a mpvpaper without a window),
# their colours, and what must be refused. Everything lives in namespaces of its own.
# scripts/lilith/test-wallpaper.sh [PREFIX]
set -euo pipefail
cd "$(dirname "$0")/../.."
prefix=$(realpath "${1:-$HOME/.local/opt/lilith}")
exec bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev \
  --tmpfs /run --tmpfs /tmp --chdir "$PWD" --clearenv \
  --setenv PATH "/tmp/bin:$prefix/bin:$PWD/native/target/release:/usr/bin" \
  --setenv HOME /tmp/home --setenv XDG_RUNTIME_DIR /tmp/runtime --setenv LANG C.UTF-8 \
  --setenv SANDBOX /tmp/sbx --setenv LILITH_PREFIX "$prefix" --setenv WLR_RENDERER pixman \
  bash -s <<'INNER'
set -euo pipefail
# Nothing below may ever run outside of the sandbox: it ends programs by name.
[[ $HOME == /tmp/home && $SANDBOX == /tmp/sbx ]]
mkdir -m700 "$HOME" "$XDG_RUNTIME_DIR" /tmp/bin
sb="$PWD/scripts/lilith/sandbox.sh"
shell="$PWD/config/birthday/shell"
conf="$SANDBOX/config/birthday/settings.json"
cache="$SANDBOX/cache/birthday"
mkdir -p "${conf%/*}" /tmp/w
cat > /tmp/bin/systemd-run <<'STUB'
#!/bin/bash
[[ "$1 $2 $3 $4" == "--user --scope --quiet --" ]] || exit 1
shift 4
exec "$@"
STUB
cat > /tmp/bin/mpvpaper <<'STUB'
#!/bin/bash
[[ $1 == -p && $2 == -o && $4 == '*' ]] || exit 1
args=()
for o in $3; do args+=("--$o"); done
exec mpv "${args[@]}" --vo=null "$5"
STUB
printf '#!/bin/bash\necho "${@: -1}" >> /tmp/said\n' > /tmp/bin/notify-send
printf '#!/bin/bash\necho "100,120 300x200"\n' > /tmp/bin/slurp
chmod +x /tmp/bin/*
magick -size 1280x720 xc:'#c01020' /tmp/w/red.png
magick -size 1280x720 xc:'#2060a0' "/tmp/w/it's blue.png"
ffmpeg -nostdin -v error -f lavfi -i \
  "color=c=black:s=640x360:d=0.4[a];color=c=0x20a040:s=640x360:d=3.6[b];[a][b]concat" \
  -pix_fmt yuv420p /tmp/w/green.mp4
echo no > /tmp/w/notes.txt
jq '.wallpaper.ascii = false' "$shell/settings.default.json" > "$conf"
failed=0
check() {
  local name=$1
  shift
  if "$@"; then echo "  ok   $name"; else echo "  FAIL $name" >&2; failed=1; fi
}
not() { ! "$@"; }
wall() { "$sb" run "$shell/scripts/shell.sh" wall "$@" 2> /dev/null; }
corner() {
  "$sb" shot /tmp/shot.png
  magick /tmp/shot.png -crop 1x1+40+40 -depth 8 -format '%[hex:u.p{0,0}]' info:
}
now() { cat "$cache/wallp/current_wallpaper_path.txt"; }
hue() { jq -r .colors.primary.hex "$cache/colors.json"; }
films() { pgrep -xc mpv || true; }
set_real() { jq ".realWall.enabled = $1" "$conf" > "$conf.new" && mv "$conf.new" "$conf"; }
"$sb" start > /dev/null

echo "== pictures"
check "a picture" wall /tmp/w/red.png
check "shows" test "$(corner)" = C01020
check "is the one" test "$(now)" = /tmp/w/red.png
check "is red" grep -qx crimson "$cache/wallp/shell-palette"
red=$(hue)
check "a name with a quote and a space" wall "/tmp/w/it's blue.png"
check "shows as well" test "$(corner)" = 2060A0
check "is not red" grep -q '^wallpaper colourfulness=' "$cache/wallp/shell-palette"
blue=$(hue)
check "has other colours" test "$blue" != "$red"

echo "== refused"
check "what is not there" not wall /tmp/w/none.png
check "what is no picture" not wall /tmp/w/notes.txt
check "and it is said" grep -q 'neither a picture nor a film' /tmp/said
exec 8> "$cache/wallp/lock"
flock 8
check "two at once" not wall /tmp/w/red.png
flock -u 8
check "nothing has changed" test "$(now)" = "/tmp/w/it's blue.png"

echo "== films"
check "a film" wall /tmp/w/green.mp4
check "plays" test "$(films)" = 1
check "is the one" test "$(now)" = /tmp/w/green.mp4
check "takes its colours from more than the black it begins with" test "$(hue)" != "$blue"
check "its first picture is kept for the login" test -s "$cache/wallp/video-first.png"
sleep 1
check "the next picture" wall /tmp/w/red.png
check "ends it" test "$(films)" = 0
for f in mpvpaper.sock last.png shell-palette.next; do
  check "leaves no $f" test ! -e "$cache/wallp/$f"
done
wall /tmp/w/green.mp4
sleep 1
check "a film after a film" wall /tmp/w/green.mp4
check "is only one" test "$(films)" = 1

echo "== again, as at login"
wall
check "the film" test "$(films)" = 1
wall /tmp/w/red.png
"$sb" run lilithctl wallpaper none > /dev/null
wall
check "the picture" test "$(corner)" = C01020
set_real true
wall
check "Real Wall instead" test "$("$sb" run lilithctl state | jq .realwall.on)" = true
check "refuses a picture" not wall "/tmp/w/it's blue.png"
set_real false
wall
check "and gives it back" test "$(corner)" = C01020

echo "== screenshots"
echo 'XDG_PICTURES_DIR="$HOME/Fotos"' > "$SANDBOX/config/user-dirs.dirs"
one=$("$sb" run "$shell/scripts/take-screenshot.sh" screen)
two=$("$sb" run "$shell/scripts/take-screenshot.sh")
check "land in the folder of the user" test "${one%/*}" = "$HOME/Fotos/birthday-screenshots" -a -s "$one"
check "the region is as big as it was drawn" test "$(magick identify -format '%wx%h' "$two" < /dev/null)" = 300x200
"$sb" run timeout 5 wl-paste --type image/png > /tmp/pasted.png || true
check "the last one is in the clipboard" cmp -s "$two" /tmp/pasted.png
check "no window, no picture" not "$sb" run "$shell/scripts/take-screenshot.sh" window 2> /dev/null
"$sb" stop > /dev/null
((failed == 0)) && echo "PASS wallpaper"
exit "$failed"
INNER
