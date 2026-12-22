#!/usr/bin/env bash
# Exercise the deferred launcher without a desktop, a build or a real capture.
set -euo pipefail
cd "$(dirname "$0")/../.."
umask 077
fixture=$(mktemp -d)
trap 'rm -rf -- "$fixture"' EXIT
make -n sentinel-cortex > "$fixture/launch"
cd "$fixture"
export HOME=$fixture/home
shell=$HOME/.config/quickshell/mugen-shell
mkdir -p "$shell"/{components/managers,components/bar,scripts,lib} \
  "$HOME/.config/mugen-shell" "$HOME/.local/opt/lilith/bin" native/target/release
touch "$shell"/{shell,lock-shell,components/bar/BarPanels,lib/TimerManager}.qml \
  "$shell"/components/managers/{Audio,MusicPlayer,Wallpaper,IdleInhibitor}Manager.qml \
  "$HOME/.local/opt/lilith/bin/lilith"
echo '{}' > "$HOME/.config/mugen-shell/settings.json"
cat > "$shell/scripts/qs-ipc.sh" <<'IPC'
#!/bin/bash
echo "$FAKE_STATE"
IPC
cat > native/target/release/mugen-sentinel <<'STUB'
#!/bin/bash
[[ $1 == --help ]]
STUB
chmod 700 "$shell/scripts/qs-ipc.sh" native/target/release/mugen-sentinel
cat > mocks <<'MOCKS'
pgrep() {
  if [[ $1 == -x ]]; then [[ $DRIVER == yes ]]; return; fi
  [[ ${!#} != "$MISSING" ]] || return 1
  echo "$$"
}
systemctl() { echo "$$"; }
nohup() {
  [[ $1 == setsid && $4 == stage04 ]]
  grep -qx "panel history $HISTORY" "$5/install.txt"
  grep -q "^caffeine $EXPECTED " "$5/install.txt"
  echo "$4" > launched
}
MOCKS
probe() {
  export HISTORY=$1 FAKE_STATE=$2 MISSING=$3 DRIVER=$4 EXPECTED=off
  if [[ $2 == true ]]; then EXPECTED=on; fi
  local rc=0
  bash -c 'source mocks; source launch' >out 2>&1 || rc=$?
  [[ $rc == "$5" ]] || { cat out; echo "FAIL $* rc=$rc"; exit 1; }
  if ((rc == 0)); then
    grep -qx stage04 launched
    mv launched "ok-$HISTORY"
  else
    [[ ! -e launched ]]
  fi
  echo "PASS $*"
}
probe invalid true none no 2
probe unrecorded true none no 2
probe cold true none yes 1
probe warm unknown none no 1
probe cold true mugen-audio no 1
probe cold true mugen-caffeine no 1
probe cold false mugen-caffeine no 0
probe warm true none no 0
