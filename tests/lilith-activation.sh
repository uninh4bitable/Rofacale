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
old="$HOME/mugen-shell/shell"
root="$cfg/quickshell/mugen-shell"
user="$cfg/systemd/user"
enabled="$user/default.target.wants/mugen-ai.service"
settings="$cfg/mugen-shell/settings.json"
versions="$cfg/.mugen-versions"
stage="$tmp/repo"
mkdir -p "$stage/lib" "$stage/config/quickshell/mugen-shell" "$stage/config/lilith" \
  "$old" "$cfg/quickshell" "$cfg/mugen-shell" "$cfg/lilith" "$cfg/mugen-ai" \
  "$user/default.target.wants" "$user/timers.target.wants" "$tmp/bin"
cp "$repo/deploy.sh" "$stage/"
cp "$repo"/lib/{dotfiles,lilith-activation}.sh "$stage/lib/"
cp "$repo/config/lilith/startup.sh" "$stage/config/lilith/"
cp "$repo/config/quickshell/mugen-shell/shell.qml" "$stage/config/quickshell/mugen-shell/"
printf 'mugen-shell\tconfig/quickshell/mugen-shell\t@CONFIG/quickshell/mugen-shell\tmanaged\troot-link\n' > "$stage/manifest.tsv"
printf '#!/bin/bash\ntouch "$HOME/attempted-ipc"\nexit 1\n' > "$tmp/bin/systemctl"
chmod +x "$tmp/bin/systemctl"
export PATH="$tmp/bin:$PATH"
deploy() { "$stage/deploy.sh" "$@"; }
activate() { deploy --activate-lilith "$@"; }
ln -s ../../mugen-shell/shell "$root"
ln -s /usr/lib/systemd/user/mugen-ai.service "$enabled"
ln -s /usr/lib/systemd/user/mugen-event-notifier.timer "$user/timers.target.wants/mugen-event-notifier.timer"
echo keep > "$old/old-panel.qml"
echo local > "$old/shell.qml"
echo startup > "$cfg/lilith/startup.sh"
echo keep > "$cfg/mugen-ai/.env"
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
[[ ! -e "$versions" && -L "$enabled" ]]
cmp "$settings" "$tmp/original"
activate --apply >> "$tmp/log"
[[ $(readlink "$user/mugen-ai.service") == /dev/null && ! -L "$enabled" ]]
[[ -L "$user/timers.target.wants/mugen-event-notifier.timer" ]]
[[ -L "$root" && ! -e "$root/old-panel.qml" && -f "$old/old-panel.qml" ]]
cmp "$root/shell.qml" "$stage/config/quickshell/mugen-shell/shell.qml"
cmp "$cfg/lilith/startup.sh" "$stage/config/lilith/startup.sh"
id=$(basename "$(dirname "$(readlink "$root")")")
cmp "$versions/$id/previous-tree/shell.qml" "$old/shell.qml"
cmp "$versions/$id/swap/settings" "$tmp/original"
[[ $(stat -c %a "$versions/$id") == 700 && $(stat -c %a "$settings") == 600 ]]
jq -e '. == {bar:{autoHide:true},lockScreen:{showEvents:true},clock:{showSeconds:false},
  wallpaper:{fit:"fit",speed:2},custom:{extra:1}}' "$settings" >/dev/null
grep -q IN_SYNC <<< "$(deploy -c mugen-shell)"
activate --apply >> "$tmp/log"
[[ $(readlink "$root") == "$versions/$id/shell" ]]
deploy --restore-lilith "$id" >> "$tmp/log"
[[ ! -L "$enabled" ]]
echo '{"after":true}' > "$settings"
deploy --restore-lilith "$id" --apply >> "$tmp/log"
[[ $(readlink "$root") == ../../mugen-shell/shell && -L "$enabled" && ! -L "$user/mugen-ai.service" ]]
cmp "$tmp/original" "$settings"
grep -q after "$versions/$id/swap/settings"
grep -qx startup "$cfg/lilith/startup.sh"
grep -qx keep "$cfg/mugen-ai/.env"
if grep -q private-canary "$tmp/log"; then exit 1; fi
[[ ! -e "$HOME/attempted-ipc" ]]

# Invalid input, untrusted links and a local service override must all fail before writing.
echo invalid > "$settings"
if activate --apply 2>/dev/null; then exit 1; fi
rm "$settings"
ln -s "$tmp/original" "$settings"
if activate --apply >/dev/null 2>&1; then exit 1; fi
rm "$settings"
cp "$tmp/original" "$settings"
echo custom > "$user/mugen-ai.service"
if activate --apply 2>/dev/null; then exit 1; fi
grep -qx custom "$user/mugen-ai.service"
[[ -L "$enabled" && -f "$root/old-panel.qml" ]]
cmp "$tmp/original" "$settings"
echo "PASS Lilith activation, idempotence, rollback and private settings"
