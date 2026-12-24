#!/usr/bin/env bash
# No package installs or systemd IPC. Deliberately test a checkout with spaces.
set -euo pipefail
repo=$(cd "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
trap 'echo "activation test failed at line $LINENO" >&2' ERR
export HOME="$tmp/temporary home"
unset XDG_CONFIG_HOME XDG_STATE_HOME XDG_CACHE_HOME XDG_DATA_HOME DF_MANIFEST
cfg="$HOME/.config"
# A shell from a checkout, before the first release.
old="$HOME/checkout/shell"
root="$cfg/birthday/shell"
user="$cfg/systemd/user"
settings="$cfg/birthday/settings.json"
versions="$cfg/.birthday-versions"
stage="$tmp/repo"
mkdir -p "$stage/lib" "$stage/config/birthday/shell" "$stage/config/lilith" "$stage/config/systemd" \
  "$old" "$cfg/birthday" "$cfg/lilith" "$user/birthday.service.d" "$HOME/.local/bin" "$tmp/bin"
cp "$repo/deploy.sh" "$stage/"
cp "$repo"/lib/{dotfiles,lilith-activation}.sh "$stage/lib/"
cp "$repo/config/lilith/startup.sh" "$stage/config/lilith/"
cp -r "$repo/config/birthday/shell/scripts" "$stage/config/birthday/shell/"
cp -r "$repo/config/systemd/user" "$stage/config/systemd/"
printf 'birthday\tconfig/birthday/shell\t@CONFIG/birthday/shell\tmanaged\troot-link\n' > "$stage/manifest.tsv"
printf 'birthday\tconfig/systemd/user/%s\t@CONFIG/systemd/user/%s\tmanaged\treload=none\n' \
  birthday.service{,} birthday-idle.service{,} >> "$stage/manifest.tsv"
printf '#!/bin/bash\ntouch "$HOME/attempted-ipc"\nexit 1\n' > "$tmp/bin/systemctl"
chmod +x "$tmp/bin/systemctl"
export PATH="$tmp/bin:$PATH"
deploy() { "$stage/deploy.sh" "$@"; }
activate() { deploy --activate-lilith "$@"; }
ln -s ../../checkout/shell "$root"
echo old-idle > "$user/birthday-idle.service"
printf '[Service]\nNice=5\n' > "$user/birthday.service.d/mine.conf"
echo keep > "$old/old-panel"
echo local > "$old/shell"
echo startup > "$cfg/lilith/startup.sh"
cat > "$tmp/original" <<'JSON'
{
  "weather":{"location":"private-canary"}, "ai":{}, "glass":{}, "blur":{}, "yura":{},
  "bar":{"height":57,"autoHide":true,"surface":{}}, "barLayout":{"items":[]},
  "lockScreen":{"showLocation":true,"showEvents":true}, "clock":{"showSeconds":false},
  "wallpaper":{"fit":"fit","transition":"wipe","speed":2}, "custom":{"extra":1}
}
JSON
cp "$tmp/original" "$settings"
activate > "$tmp/log"
[[ ! -e "$versions" ]]
cmp "$settings" "$tmp/original"
# Never leave a session without its locker.
if activate --apply > /dev/null 2>&1; then exit 1; fi
[[ ! -e "$versions" ]]
for tool in birthday-{shell,idle,display,audio,caffeine} birthdayctl; do
  printf '#!/bin/sh\n' > "$HOME/.local/bin/$tool"
  chmod +x "$HOME/.local/bin/$tool"
done
activate --apply >> "$tmp/log"
cmp "$user/birthday-idle.service" "$stage/config/systemd/user/birthday-idle.service"
[[ -f "$user/birthday.service" ]]
# The user's own drop-ins stay.
grep -qx 'Nice=5' "$user/birthday.service.d/mine.conf"
[[ -L "$root" && ! -e "$root/old-panel" && -f "$old/old-panel" ]]
cmp "$root/scripts/shell.sh" "$stage/config/birthday/shell/scripts/shell.sh"
cmp "$cfg/lilith/startup.sh" "$stage/config/lilith/startup.sh"
id=$(basename "$(dirname "$(readlink "$root")")")
cmp "$versions/$id/previous-tree/shell" "$old/shell"
cmp "$versions/$id/swap/settings" "$tmp/original"
[[ $(stat -c %a "$versions/$id") == 700 && $(stat -c %a "$settings") == 600 ]]
jq -e '. == {bar:{autoHide:true},lockScreen:{showEvents:true},clock:{showSeconds:false},
  wallpaper:{fit:"fit",speed:2},custom:{extra:1}}' "$settings" >/dev/null
grep -q IN_SYNC <<< "$(deploy -c birthday)"
activate --apply >> "$tmp/log"
[[ $(readlink "$root") == "$versions/$id/shell" ]]
deploy --restore-lilith "$id" >> "$tmp/log"
[[ $(readlink "$root") == "$versions/$id/shell" ]]
echo '{"after":true}' > "$settings"
deploy --restore-lilith "$id" --apply >> "$tmp/log"
[[ $(readlink "$root") == ../../checkout/shell && ! -e "$user/birthday.service" ]]
grep -qx old-idle "$user/birthday-idle.service"
cmp "$tmp/original" "$settings"
grep -q after "$versions/$id/swap/settings"
grep -qx startup "$cfg/lilith/startup.sh"
if grep -q private-canary "$tmp/log"; then exit 1; fi
[[ ! -e "$HOME/attempted-ipc" ]]

# Invalid input and untrusted links must fail before writing.
echo invalid > "$settings"
if activate --apply 2>/dev/null; then exit 1; fi
rm "$settings"
ln -s "$tmp/original" "$settings"
if activate --apply >/dev/null 2>&1; then exit 1; fi
rm "$settings"
cp "$tmp/original" "$settings"
[[ -f "$root/old-panel" ]]

# One release over another: both stay, and the first comes back.
activate --apply >> "$tmp/log"
first=$(readlink "$root")
echo '# newer' >> "$stage/config/birthday/shell/scripts/shell.sh"
activate --apply >> "$tmp/log"
second=$(readlink "$root")
[[ "$first" != "$second" ]]
tail -n1 "$root/scripts/shell.sh" | grep -qx '# newer'
deploy --restore-lilith "$(basename "$(dirname "$second")")" --apply >> "$tmp/log"
[[ $(readlink "$root") == "$first" ]]

echo "PASS Birthday activation, idempotence, rollback and private settings"
