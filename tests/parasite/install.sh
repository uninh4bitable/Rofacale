#!/usr/bin/env bash
# Installation, hot refresh and undo without a session or a settings bus.
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache" XDG_DATA_HOME="$tmp/data" \
  XDG_STATE_HOME="$tmp/state" GSETTINGS_BACKEND=keyfile XDG_RUNTIME_DIR="$tmp" \
  DBUS_SESSION_BUS_ADDRESS="unix:path=$tmp/no-bus" PATH="$tmp/bin:$PWD/native/target/release:/usr/bin"
unset LILITH_SOCKET DISPLAY WAYLAND_DISPLAY
mkdir -p "$tmp"/{bin,cache/birthday,config/lilith,data/icons/default}
echo -e '#!/bin/sh\necho "$1" >> "$HOME/requests"' > "$tmp/bin/lilithctl"
chmod +x "$tmp/bin/lilithctl"
echo -e '#!/bin/sh\necho "$XCURSOR_THEME $XCURSOR_SIZE" > "$HOME/environment"' > "$tmp/bin/lilith"
chmod +x "$tmp/bin/lilith"
export LILITH_PREFIX=$tmp
cp local/parasite/palettes/rofacale.json "$tmp/cache/birthday/app-theme.json"
echo 'XCURSOR_THEME=Original XCURSOR_SIZE=32' > "$tmp/config/lilith/session.local"
default=$tmp/data/icons/default/index.theme
echo 'user data' > "$default"
schema=org.gnome.desktop.interface
gsettings set "$schema" cursor-theme Original
gsettings set "$schema" cursor-size 32
scripts/parasite.sh enable
bash config/lilith/session.sh
grep -qx 'Birthday-Parasite 24' "$tmp/environment"
export XCURSOR_THEME=Birthday-Parasite XCURSOR_SIZE=24
for motion in run pause pause run; do
  birthday-parasite sync "$motion" "$(cat local/parasite/palettes/rofacale.json)"
done
[[ $(wc -l < "$tmp/requests") == 2 ]]
birthday-parasite sync run "$(cat local/parasite/palettes/paper-coffee.json)"
[[ $(gsettings get "$schema" cursor-theme) == "'Birthday-Parasite-B'" ]]
grep -qx 'reload-cursor' "$tmp/requests"
scripts/parasite.sh rollback
grep -qx 'user data' "$default"
[[ $(gsettings get "$schema" cursor-theme) == "'Original'" && $(gsettings get "$schema" cursor-size) == 32 ]]
bash config/lilith/session.sh
grep -qx 'Original 32' "$tmp/environment"
birthday-parasite sync pause '{}'
[[ $(wc -l < "$tmp/requests") == 3 ]]
rm "$default"
scripts/parasite.sh enable still 24
scripts/parasite.sh rollback
[[ ! -e $default ]]

# Upgrade under a session that shows another version at another size.
store=$tmp/data/icons/.birthday-parasite
link=$tmp/data/icons/Birthday-Parasite
scripts/parasite.sh enable loop 24
new=$(readlink "$link")
for mode in loop still; do cp -a "$tmp/data/icons/${new/loop/$mode}" "$store/set-v4-$mode-abc" 2>/dev/null || cp -a "$tmp/data/icons/$new" "$store/set-v4-$mode-abc"; done
ln -sfn .birthday-parasite/set-v4-loop-abc "$link"
echo 'loop 40' | tee "$tmp/config/lilith/parasite" > "$tmp/state/birthday-parasite/selected"
echo 40 > "$tmp/state/birthday-parasite/size"
gsettings set "$schema" cursor-size 40
scripts/parasite.sh enable loop 24
[[ $(readlink "$link") == *set-v4-loop-abc && $(gsettings get "$schema" cursor-size) == 40 ]]
export XCURSOR_SIZE=40
birthday-parasite sync pause "$(cat local/parasite/palettes/cyan.json)"
[[ $(readlink "$link") == *set-v4-still-abc ]]
birthday-parasite sync run "$(cat local/parasite/palettes/cyan.json)"
[[ $(readlink "$link") == *set-v4-loop-abc ]]
unset XCURSOR_SIZE XCURSOR_THEME
bash config/lilith/session.sh
grep -qx 'Birthday-Parasite 24' "$tmp/environment"
[[ $(readlink "$link") == *set-v9-loop-* && ! -L $store/next && -d $store/set-v4-loop-abc ]]
export XCURSOR_THEME=Birthday-Parasite XCURSOR_SIZE=24
birthday-parasite sync run "$(cat local/parasite/palettes/cyan.json)"
[[ $(gsettings get "$schema" cursor-size) == 24 && ! -e $store/reload ]]
scripts/parasite.sh rollback
[[ $(gsettings get "$schema" cursor-size) == 32 && ! -e $tmp/config/lilith/parasite ]]
echo 'install, upgrade and rollback OK'
