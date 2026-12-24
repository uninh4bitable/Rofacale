#!/usr/bin/env bash
# Destructive fixtures and virtual input live only in a disposable Lilith session.
set -euo pipefail
cd "$(dirname "$0")/../.."
prefix="${LILITH_PREFIX:-$HOME/.local/opt/lilith}"
input="$PWD/tests/lilith/clients/vinput/target/release/vinput"
[[ -x $input && -x $prefix/bin/lilith ]]
[[ $# == 0 && -x native/target/release/birthday-shell ]]
idle_test=$(cargo test --manifest-path native/Cargo.toml -p birthday-idle --locked --no-run --message-format=json |
  jq -r 'select(.profile.test == true and .target.name == "birthday-idle") | .executable')
[[ -x $idle_test ]]
exec bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev \
  --tmpfs /tmp --tmpfs /run --chdir "$PWD" --clearenv \
  --setenv PATH "$prefix/bin:$PWD/native/target/release:/usr/bin" \
  --setenv HOME /tmp/home --setenv XDG_RUNTIME_DIR /tmp/runtime --setenv LANG C.UTF-8 \
  --setenv SANDBOX /tmp/sbx --setenv LILITH_PREFIX "$prefix" \
  --setenv WLR_RENDERER pixman bash -s -- "$input" "$idle_test" <<'INNER'
set -euo pipefail
input=$1
sb="$PWD/scripts/lilith/sandbox.sh"
mkdir -m700 "$HOME" "$XDG_RUNTIME_DIR" /tmp/bin
mkdir -p "$SANDBOX/config/birthday"
shell="$SANDBOX/config/birthday/shell"
cp -a config/birthday/shell "$shell"
settings="$SANDBOX/config/birthday/settings.json"
cp "$shell/settings.default.json" "$settings"
lockdir="$SANDBOX/run/birthday"
trap 'if (( $? )); then tail -n 30 "$SANDBOX/shell.log" "$lockdir/lock.log" /tmp/idle.log || true; fi; "$sb" stop' EXIT
trap 'echo "test-metabolism failed at line $LINENO" >&2' ERR
"$sb" start --shell "$shell"
[[ $("$sb" run printenv LILITH_SOCKET) == "$SANDBOX/run/"* ]]
ipc() { "$sb" run "$shell/scripts/shell.sh" call "$@"; }
keys() { "$sb" run "$input" "$@"; }
wait_unlock() {
  for ((i=0;i<60;i++)); do
    if [[ ! -e $lockdir/lock.secure ]]; then return; fi
    sleep .1
  done
  return 1
}
theme() {
  jq --arg name "$1" '.appearance.theme=$name' "$settings" > "$settings.new"
  mv "$settings.new" "$settings"
}
sleep 2
"$sb" run notify-send -a Birthday 'Stage' 'Lifecycle'
sleep .5
[[ $(ipc panel current) == notification-popup ]]
ipc panel close
ipc timer start 120
ipc caffeine toggle
sleep .2
[[ $(ipc caffeine active) == true ]]
for mode in timer launcher clipboard screenshot-gallery recordings notification wifi bluetooth \
            music volume brightness wallpaper screenshot-menu screen-recorder bookmarks power-profile display; do
  echo "panel $mode"
  [[ $(ipc panel open "$mode") == "$mode" ]]
  sleep .4
  ipc panel close
  if [[ $mode == launcher ]]; then theme crimson; fi
  sleep .06
  [[ $(ipc panel open "$mode") == "$mode" ]]
  sleep .2
  ipc panel close
  sleep .35
done
"$sb" run "$shell/scripts/birthday-ipc.sh" launcher-query term
sleep .5
[[ $(ipc panel current) == launcher ]]
keys 'key d' 'key escape' 'wait 300' 'key escape' 'wait 400'
[[ $(ipc panel current) != launcher ]]
# There is no sound server in here, and birthday-audio says so. Nothing else may be said.
if grep -v '^Error: PAErr' "$SANDBOX/shell.log"; then exit 1; fi
read -r state left <<< "$(ipc timer get)"
[[ $state == running ]] && ((left > 0 && left < 120))
ipc timer pause; [[ $(ipc timer get) == paused* ]]
ipc timer resume; [[ $(ipc timer get) == running* ]]
ipc timer cancel; [[ $(ipc timer get) == idle* ]]
# Opening their panel has read the first one.
[[ $(ipc notification unread) == 0 ]]
"$sb" run notify-send -a Birthday 'Stage' 'Unread'
sleep .3
[[ $(ipc notification unread) == 1 ]]
ipc notification clear_all
[[ $(ipc notification unread) == 0 ]]
[[ $(ipc caffeine active) == true ]]
ipc caffeine toggle
[[ $(ipc recorder status) == idle* ]]
for mode in settings calendar clock; do
  "$sb" run "$shell/scripts/toggle-$mode.sh"
  sleep .2
  [[ $(ipc panel current) == "$mode" ]]
  "$sb" run "$shell/scripts/toggle-$mode.sh"
  sleep .4
  [[ $(ipc panel current) == normal ]]
done
echo 'panels OK'

# This copy of the shell asks a service of its own. Never submit to the host's.
cat >"$shell/pam/unlock" <<'PAM'
auth [success=1 default=ignore] pam_exec.so expose_authtok quiet /tmp/bin/check-input
auth requisite pam_deny.so
auth required pam_permit.so
account required pam_permit.so
PAM
cat >/tmp/bin/check-input <<'CHECK'
#!/bin/bash
read -r -d '' value || true
echo attempt >>/tmp/auth
if [[ -e /tmp/delay ]]; then sleep .8; fi
[[ $value == d ]]
CHECK
cat >/tmp/bin/systemctl <<'POWER'
#!/bin/bash
[[ $1 == suspend && -f $XDG_RUNTIME_DIR/birthday/lock.secure ]] || exit 1
echo suspend >>/tmp/power
POWER
printf '%s\n' '#!/bin/bash' 'cat /tmp/sleeping' >/tmp/bin/busctl
cat >/tmp/bin/systemd-run <<'SCOPE'
#!/bin/bash
[[ $1 == --user && $2 == --scope && $3 == --quiet && $4 == --collect && $5 == -- ]] || exit 1
shift 5
exec "$@"
SCOPE
chmod +x /tmp/bin/*
export PATH="/tmp/bin:$PATH"
lock() { "$sb" run env PATH="$PATH" "$shell/scripts/birthday-lock.sh" "$@"; }
# Manual lock and prepare-for-sleep must still secure the session with Caffeine on.
ipc caffeine toggle
sleep .3
[[ $(ipc caffeine active) == true ]]
echo 'b true' >/tmp/sleeping
lock --suspend
lock --instant
sleep .4
[[ $(cat /tmp/power) == suspend && -f $lockdir/lock.secure ]]
"$sb" run "$PWD/tests/lilith/clients/idleprobe/target/release/idleprobe" 500 >/tmp/probe &
probe=$!
sleep 1.2
kill "$probe"
wait "$probe" || true
grep -q '^ready ' /tmp/probe
! grep -q '^idled ' /tmp/probe || exit 1
keys 'key d' 'wait 200'
if lock --suspend; then exit 1; fi
keys 'key return' 'wait 500'
[[ ! -e /tmp/auth && -f $lockdir/lock.secure ]]
theme paper-coffee
echo 'b false' >/tmp/sleeping
keys 'key f' 'key return' 'wait 1600'
[[ $(cat /tmp/auth) == attempt && -f $lockdir/lock.secure ]]
# A prepare-for-sleep event supersedes even a pending successful authentication.
touch /tmp/delay
keys 'key d' 'key return' 'wait 150'
[[ $(wc -l </tmp/auth) == 2 ]]
if lock --suspend; then exit 1; fi
lock --instant
sleep 1.3
[[ -f $lockdir/lock.secure ]]
keys 'key d' 'key return' 'wait 600'
wait_unlock
[[ $(wc -l </tmp/auth) == 3 && ! -e $lockdir/lock.secure ]]
[[ $(cat /tmp/power) == suspend ]]

# A private mock of logind checks the lifetime of the actual delay FD. The
# test build maps one minute to one second without a production override.
printf '%s\n' '#!/bin/bash' 'echo "$1" >>/tmp/output-actions' >"$shell/scripts/dpms.sh"
"$sb" run env PATH="$PATH" \
  bash -c 'export DBUS_SYSTEM_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS; exec "$1" --ignored --exact fixture::disposable_desktop --nocapture' \
  idle "$2" >/tmp/idle.log 2>&1 &
idle_pid=$!
for ((i=0;i<70;i++)); do
  [[ ! -e /tmp/rearmed ]] || break
  sleep .1
done
[[ -f /tmp/rearmed && -e $lockdir/lock.secure ]]
keys 'key d' 'key return' 'wait 600'
wait_unlock
[[ ! -e $lockdir/lock.secure ]]
echo 'logind delay OK'
[[ $(ipc caffeine active) == true ]]
pgrep -x birthday-caffei >/dev/null  # the kernel keeps 15 letters of a name
sleep .3
jq '.lockTimer.minutes=2 | .idle.suspendMinutes=6 | .idle.dpmsMinutes=1' "$settings" >"$settings.new"
mv "$settings.new" "$settings"
sleep 3
[[ ! -e $lockdir/lock.secure && $(cat /tmp/output-actions) == on ]]
ipc caffeine toggle
sleep 3.5
[[ -e $lockdir/lock.secure && $(wc -l </tmp/power) == 1 ]]
[[ $(tail -1 /tmp/output-actions) == off ]]
sleep 4
[[ -f $lockdir/lock.secure && $(wc -l </tmp/power) == 2 ]]
# Changing timers while the screen is off must not lose the resume action.
jq '.idle.dpmsMinutes=0' "$settings" >"$settings.new"
mv "$settings.new" "$settings"
sleep .5
[[ $(tail -1 /tmp/output-actions) == on ]]
kill "$idle_pid"
wait "$idle_pid" || true
keys 'key d' 'key return' 'wait 600'
wait_unlock
[[ ! -e $lockdir/lock.secure ]]
echo 'idle listeners OK'
# A lock screen that dies is started again, and the session never opens.
lock
[[ -e $lockdir/lock.secure ]]
old=$(pgrep -f 'birthday-shell lock$')
kill -9 "$old"
for ((i=0;i<40;i++)); do
  new=$(pgrep -f 'birthday-shell lock$' || true)
  [[ -n $new && $new != "$old" && -e $lockdir/lock.secure ]] && break
  sleep .1
done
[[ -n $new && $new != "$old" && -e $lockdir/lock.secure ]]
[[ $(pgrep -fc 'birthday-shell guard$') == 1 ]]
# Whoever asks twice, at once, gets one lock and one that watches it.
lock & lock --instant & wait %+ && wait %-
[[ $(pgrep -fc 'birthday-shell guard$') == 1 && $(pgrep -fc 'birthday-shell lock$') == 1 ]]
sleep .4
keys 'key d' 'key return' 'wait 600'
wait_unlock
! pgrep -f 'birthday-shell (guard|lock)$' >/dev/null || exit 1
echo 'guard OK'
# One which fails before it is shut cannot ask for a sleep.
cp "$shell/scripts/shell.sh" /tmp/shell.sh
sed -i '2i [[ ${1:-} != lock ]] || exit 1' "$shell/scripts/shell.sh"
if lock --suspend; then exit 1; fi
if lock; then exit 1; fi
[[ $(wc -l </tmp/power) == 2 && ! -e $lockdir/lock.secure ]]
cp /tmp/shell.sh "$shell/scripts/shell.sh"
echo 'lock OK'
INNER
