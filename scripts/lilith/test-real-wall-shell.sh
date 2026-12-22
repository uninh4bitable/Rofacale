#!/usr/bin/env bash
# Real Wall from the shell's side: the setting reaches Lilith, the picture wallpaper's picker and
# services go away, the palette stays, and everything comes back when it is switched off.
# Runs in its own PID and network namespaces (wallp-restore.sh stops mpvpaper by name).
# scripts/lilith/test-real-wall-shell.sh PREFIX [OUT_DIR]
set -euo pipefail
cd "$(dirname "$0")/../.."
prefix=$(realpath "${1:?prefix with bin/lilith}")
out=${2:-$(mktemp -d "${TMPDIR:-/tmp}/lilith-realwall-shell.XXXXXXXX")}
mkdir -p "$out"
real=$(realpath "$HOME/.local/opt/lilith")
exec bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev \
  --tmpfs /run --tmpfs /tmp --bind "$out" /mnt --ro-bind "$prefix" /tmp/prefix --chdir "$PWD" \
  --clearenv --setenv PATH "/tmp/prefix/bin:$PWD/native/target/release:$real/bin:/usr/bin" \
  --setenv HOME /tmp/home --setenv XDG_RUNTIME_DIR /tmp/runtime --setenv LANG C.UTF-8 \
  --setenv SANDBOX /tmp/sbx --setenv LILITH_PREFIX /tmp/prefix --setenv LD_LIBRARY_PATH /tmp/prefix/lib \
  --setenv WLR_RENDERER pixman --setenv QT_QUICK_BACKEND software \
  bash -s <<'INNER'
set -euo pipefail
sb="$PWD/scripts/lilith/sandbox.sh"
shell="$PWD/config/quickshell/mugen-shell"
mkdir -m700 "$HOME" "$XDG_RUNTIME_DIR"
conf="$SANDBOX/config/mugen-shell/settings.json"
wallp="$SANDBOX/cache/mugen-shell/wallp"
pictures="$SANDBOX/data/mugen-shell/wallpapers"
mkdir -p "${conf%/*}" "$wallp" "$pictures"
magick -size 1920x1080 xc:'#804020' "$pictures/one.png"
magick -size 1920x1080 xc:'#208040' "$pictures/two.png"
echo "$pictures/one.png" > "$wallp/current_wallpaper_path.txt"
jq '.wallpaper.ascii = false' "$shell/settings.default.json" > "$conf"
failed=0
ctl() { "$sb" run lilithctl "$@"; }
ipc() { "$sb" run qs -p "$shell" ipc call "$@" 2>&1; }
wall() { ctl state | jq -r '.realwall | "\(.on) \(.object) \(.spin)"'; }
set_wall() { jq "$1" "$conf" > "$conf.new" && mv "$conf.new" "$conf"; }
until_is() { # until_is WANT COMMAND...
  local want=$1 i
  shift
  for ((i = 0; i < 60; i++)); do [[ "$("$@")" == "$want" ]] && return 0; sleep 0.1; done
  return 1
}
check() {
  local name=$1
  shift
  if "$@"; then echo "  ok   $name"; else echo "  FAIL $name" >&2; failed=1; fi
}
palette_sum() { { cat "$SANDBOX/config/lilith/palette" "$wallp/shell-palette" 2> /dev/null || true; } | sha256sum; }
corner() { "$sb" shot /tmp/shot.png; magick /tmp/shot.png -format '%[hex:p{40,1000}]' info:; }
trap '"$sb" stop; cp "$SANDBOX/shell.log" "$SANDBOX/settings.log" "$SANDBOX/lilith.log" /mnt/ 2> /dev/null || true' EXIT

"$sb" start --shell "$shell" > /dev/null
"$sb" run "$shell/scripts/wallp-restore.sh" # as startup.sh does at login
echo "== off, the default"
check "Lilith shows no Real Wall" until_is "false ring false" wall
check "the wallpaper service answers" until_is "$pictures/one.png" ipc wallpaper current
sleep 2
check "the picture shows" until_is 804020 corner
check "its picker opens" test "$(ipc panel open wallpaper)" = wallpaper
palette=$(palette_sum)

echo "== on"
set_wall '.realWall.enabled = true'
check "the setting reaches Lilith" until_is "true ring false" wall
check "the open picker closes" until_is normal ipc panel current
check "and does not open again" test "$(ipc panel open wallpaper)" != wallpaper
check "the wallpaper service is gone" grep -q '^error: Real Wall' <(ipc wallpaper list)
check "a script cannot change the wallpaper" bash -c '! "$0" run "$1/scripts/change-wallpaper.sh" "$2" 2> /dev/null' "$sb" "$shell" "$pictures/two.png"
check "black behind it" until_is 000000 corner
"$sb" run env MUGEN_SETTINGS_CATEGORY=wallpaper qs -p "$shell/settings-shell.qml" > "$SANDBOX/settings.log" 2>&1 &
sleep 3
"$sb" shot /mnt/on.png
set_wall '.realWall.object = "eye"'
check "the eye follows" until_is "true eye false" wall
set_wall '.realWall.object = "planet" | .realWall.spin = true'
check "object and spin follow" until_is "true planet true" wall
set_wall '.realWall.spin = false'
check "reactive again" until_is "true planet false" wall
sleep 1.5
check "the palette is untouched" test "$palette" = "$(palette_sum)"
check "no wallpaper process is left" test -z "$(pgrep -f 'mpvpaper|sync-wallpaper-thumbs|wallp-restore' || true)"
set_wall '.appearance.theme = "crimson"'
sleep 2.5
check "a theme change leaves it on" test "$(wall)" = "true planet false"
inverted() { ctl state | jq -r .realwall.inverted; }
set_wall '.realWall.inverted = true'
check "inverted follows" until_is true inverted
sleep 0.3
crimson=$(corner)
check "on the theme's own light" grep -qiE "^(foreground|accent) *= *#?$crimson" "$SANDBOX/config/lilith/palette"
check "which is a red" test "${crimson:0:1}" = F
set_wall '.appearance.theme = "paper-coffee"'
check "on white in Paper" until_is FFFFFF corner
set_wall '.appearance.theme = "rofacale"'
check "on Rofacale's own dark red" until_is 520000 corner
set_wall '.appearance.theme = "crimson"'
check "and back" until_is "$crimson" corner

ctl realwall off > /dev/null
check "Lilith is kept to the setting" until_is "true planet false" wall
set_wall '.realWall.enabled = false'
sleep 0.4
set_wall '.realWall.enabled = true'
sleep 3
"$sb" shot /mnt/settings.png
pkill -f settings-shell.qml || true
check "a quick off and on ends on" test "$(wall)" = "true planet false"

echo "== off again"
set_wall '.realWall.enabled = false'
check "the setting reaches Lilith" until_is "false planet false" wall
check "the picture is back" until_is 804020 corner
check "the wallpaper service answers" until_is "$pictures/one.png" ipc wallpaper current
check "the picker opens" test "$(ipc panel open wallpaper)" = wallpaper

cp "$conf" /tmp/settings.good
echo '{' > "$conf"
sleep 1.5
check "a broken settings file does not take the wallpapers away" until_is "$pictures/one.png" ipc wallpaper current
cp /tmp/settings.good "$conf.new" && mv "$conf.new" "$conf"
sleep 1

echo "== login with it on"
set_wall '.realWall.enabled = true | .realWall.object = "eye"'
until_is "true eye false" wall || true
check "still inverted" test "$(inverted)" = true
"$sb" stop > /dev/null
until_is "" pgrep -x lilith || true # it unlinks its sockets on the way out
"$sb" start > /dev/null
"$sb" run "$shell/scripts/wallp-restore.sh"
check "the login script turns it on" test "$(wall)" = "true eye false"
check "with no picture loaded, inverted" test "$(corner)" = "$crimson"

echo "== log"
if grep -E "RealWall|wallpaperManager|WallpaperContent|Bar.qml.*(Error|undefined|null)|binding loop" "$SANDBOX/shell.log"; then failed=1; fi
((failed == 0)) && echo "PASS real wall shell"
exit "$failed"
INNER
