#!/usr/bin/env bash
# Destructive fixtures and virtual input live only in a disposable Lilith session.
set -euo pipefail
cd "$(dirname "$0")/../.."
prefix="${LILITH_PREFIX:-$HOME/.local/opt/lilith}"
input="$PWD/tests/lilith/clients/vinput/target/release/vinput"
[[ -x $input && -x $prefix/bin/lilith ]]
[[ $# == 0 || ( $# == 1 && $1 == --allocator ) ]]
idle_test=$(cargo test --manifest-path native/Cargo.toml -p mugen-idle --locked --no-run --message-format=json |
  jq -r 'select(.profile.test == true and .target.name == "mugen-idle") | .executable')
[[ -x $idle_test ]]
# Use the same executable for the bar, child windows, lock and test clients.
binary=${MUGEN_TEST_QS:-$HOME/.local/opt/mugen-quickshell/current/bin/quickshell}
if [[ ! -x $binary && -z ${MUGEN_TEST_QS:-} ]]; then binary=/usr/bin/quickshell; fi
[[ -x $binary ]]
graphics=(--setenv WLR_RENDERER pixman --setenv QT_QUICK_BACKEND software)
if [[ ${MUGEN_TEST_INTEL:-0} == 1 ]]; then
  node=""
  for device in /dev/dri/renderD*; do
    [[ -c $device && $(cat "/sys/class/drm/${device##*/}/device/vendor") == 0x8086 ]] || continue
    node=$device
    break
  done
  [[ -n $node ]] || { echo "Intel render node unavailable" >&2; exit 1; }
  graphics=(--dev-bind "$node" "$node" --setenv WLR_RENDERER gles2 --setenv QSG_RHI_BACKEND opengl)
fi
exec bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev \
  --tmpfs /tmp --tmpfs /run --chdir "$PWD" --clearenv \
  --setenv PATH "$prefix/bin:$PWD/native/target/release:/usr/bin" \
  --setenv HOME /tmp/home --setenv XDG_RUNTIME_DIR /tmp/runtime --setenv LANG C.UTF-8 \
  --setenv SANDBOX /tmp/sbx --setenv LILITH_PREFIX "$prefix" \
  --ro-bind "$binary" /usr/bin/quickshell "${graphics[@]}" \
  bash -s -- "$input" "${1:-}" "$idle_test" <<'INNER'
set -euo pipefail
input=$1
sb="$PWD/scripts/lilith/sandbox.sh"
mkdir -m700 "$HOME" "$XDG_RUNTIME_DIR" /tmp/bin /tmp/pam
mkdir -p "$SANDBOX/config"/{quickshell,mugen-shell}
shell="$SANDBOX/config/quickshell/mugen-shell"
cp -a config/quickshell/mugen-shell "$shell"
# Verify both lookup paths. Exercise the private one on every lock and dialog.
private="$HOME/.local/opt/mugen-quickshell/current/bin/quickshell"
( source "$shell/scripts/qs-runtime.sh"; [[ $runner == qs ]] )
mkdir -p "${private%/*}"
ln -s /usr/bin/quickshell "$private"
( source "$shell/scripts/qs-runtime.sh"; [[ $runner == "$private" ]] )
settings="$SANDBOX/config/mugen-shell/settings.json"
cp "$shell/settings.default.json" "$settings"
lockdir="$SANDBOX/run/mugen-shell"
if [[ $2 == --allocator ]]; then
  # Mirror the sample drop-in for the bar, without changing the host user manager.
  policy=$(sed -n 's/^Environment="MALLOC_CONF=\([a-z0-9_,:]*\)"$/\1/p' docs/examples/60-mugen-metabolism.conf)
  [[ -n $policy ]]
  printf '%s\n' '#!/bin/bash' "[[ \$2 != */mugen-shell ]] || export MALLOC_CONF=$policy MUGEN_SCOPED_ALLOCATOR=1" \
    'exec /usr/bin/quickshell "$@"' >/tmp/bin/quickshell
  chmod +x /tmp/bin/quickshell
  export PATH="/tmp/bin:$PATH"
fi
trap 'if (( $? )); then tail -n 30 "$SANDBOX/shell.log" "$lockdir/lock.log" /tmp/idle.log || true; fi; "$sb" stop' EXIT
trap 'echo "test-metabolism failed at line $LINENO" >&2' ERR
"$sb" start --shell "$shell"
[[ $("$sb" run printenv LILITH_SOCKET) == "$SANDBOX/run/"* ]]
ipc() { "$sb" run qs -p "$shell" ipc call "$@"; }
keys() { "$sb" run "$input" "$@"; }
wait_unlock() {
  for ((i=0;i<60;i++)); do
    if [[ ! -e $lockdir/lock.secure && ! -e $lockdir/lock.pid ]]; then return; fi
    sleep .1
  done
  return 1
}
theme() {
  jq --arg name "$1" '.appearance.theme=$name' "$settings" > "$settings.new"
  mv "$settings.new" "$settings"
}
sleep 2
/usr/bin/quickshell --version -vv 2>/dev/null | grep '^Qt:'
if [[ ${WLR_RENDERER:-} == gles2 ]]; then
  grep -q '/dev/dri/renderD' <(readlink /proc/"$(pgrep -xo quickshell)"/fd/*) || exit 1
fi
if [[ $2 == --allocator ]]; then
  tr '\0' '\n' <"/proc/$(pgrep -xo quickshell)/environ" | grep -Fx "MALLOC_CONF=$policy"
  printf '%s\n' '#!/bin/bash' '[[ -z ${MALLOC_CONF+x} && -z ${MUGEN_SCOPED_ALLOCATOR+x} ]] && touch /tmp/clean-child' >/tmp/child
  chmod +x /tmp/child
  mv /tmp/child /tmp/child=fixture
  ipc app launch /tmp/child=fixture
  sleep .2
  [[ -f /tmp/clean-child ]]
fi
"$sb" run notify-send -a Mugen -i "$shell/assets/icons/app-launcher.svg" 'Stage' 'Lifecycle'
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
"$sb" run "$shell/scripts/mugen-shell-ipc.sh" launcher-query term
sleep .5
[[ $(ipc panel current) == launcher ]]
keys 'key d' 'key escape' 'wait 300' 'key escape' 'wait 400'
[[ $(ipc panel current) != launcher ]]
if grep -E 'TypeError|ReferenceError|Binding loop|Cannot assign|is not a function|is not a type|Cannot read property' "$SANDBOX/shell.log"; then exit 1; fi
ipc timer get | jq -e '.running and (.remaining_sec > 0 and .remaining_sec < 120)'
[[ $(ipc timer pause) == paused && $(ipc timer resume) == resumed && $(ipc timer cancel) == cancelled ]]
[[ $(ipc notification clear_all) -ge 1 ]]
[[ $(ipc caffeine active) == true ]]
ipc caffeine toggle
ipc recorder status | jq -e '.recordings == 0'
for mode in settings calendar; do
  [[ $(ipc panel open "$mode") == "$mode" ]]
  sleep .9
  pgrep -f "/$mode-shell\.qml" >/dev/null
  "$sb" run "$shell/scripts/toggle-$mode.sh"
  sleep .25
  if pgrep -f "/$mode-shell\.qml" >/dev/null; then exit 1; fi
done
echo 'panels OK'

# Only this copy can resolve the synthetic PAM service. Never submit to the host.
sed -i '/^        id: pam$/a\        configDirectory: "/tmp/pam"' "$shell/lock-shell.qml"
grep -q 'configDirectory: "/tmp/pam"' "$shell/lock-shell.qml"
cat >/tmp/pam/metabolism-test <<'PAM'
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
[[ $1 == suspend && -f $XDG_RUNTIME_DIR/mugen-shell/lock.secure ]] || exit 1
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
lock() { "$sb" run env PATH="$PATH" MUGEN_LOCK_PAM_SERVICE=metabolism-test "$shell/scripts/mugen-lock.sh" "$@"; }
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
[[ $(wc -l </tmp/auth) == 3 && ! -e $lockdir/lock.secure && ! -e $lockdir/lock.pid ]]
[[ $(cat /tmp/power) == suspend ]]

# A private mock of logind checks the lifetime of the actual delay FD. The
# test build maps one minute to one second without a production override.
printf '%s\n' '#!/bin/bash' 'echo "$1" >>/tmp/output-actions' >"$shell/scripts/dpms.sh"
"$sb" run env PATH="$PATH" MUGEN_LOCK_PAM_SERVICE=metabolism-test \
  bash -c 'export DBUS_SYSTEM_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS; exec "$1" --ignored --exact fixture::disposable_desktop --nocapture' \
  idle "$3" >/tmp/idle.log 2>&1 &
idle_pid=$!
for ((i=0;i<70;i++)); do
  [[ ! -e /tmp/rearmed ]] || break
  sleep .1
done
[[ -f /tmp/rearmed && -e $lockdir/lock.secure ]]
keys 'key d' 'key return' 'wait 600'
wait_unlock
[[ ! -e $lockdir/lock.secure && ! -e $lockdir/lock.pid ]]
echo 'logind delay OK'
[[ $(ipc caffeine active) == true ]]
pgrep -x mugen-caffeine >/dev/null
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
[[ ! -e $lockdir/lock.secure && ! -e $lockdir/lock.pid ]]
echo 'idle listeners OK'
# A fresh process which fails before secure cannot request sleep.
printf '%s\n' 'invalid lock fixture' >"$shell/lock-shell.qml"
if lock --suspend; then exit 1; fi
[[ $(wc -l </tmp/power) == 2 ]]
echo 'lock OK'
INNER
