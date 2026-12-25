#!/usr/bin/env bash
# Real compositor and protocol clients, with a private PATH. Never invoke the desktop chat apps.
set -euo pipefail
dir=$(cd "$(dirname "$0")" && pwd)
tc=$("$dir/test-clients.sh")
out=$(mktemp -d "${TMPDIR:-/tmp}/lilith-specialfx.XXXXXXXX")
echo "Special logs in $out"
export SANDBOX="$out/sbx" LILITH_PREFIX="$out" LILITH_SPECIAL=overlay SPECIAL_LOG="$out" TC="$tc" MOCK="${2:-wayland}"
mkdir "$out/bin"
ln -s "$(realpath -e "${1:?candidate prefix}/bin/lilith")" "$out/bin/lilith"
cat >"$out/bin/overlay" <<'MOCK'
#!/bin/bash
set -eu
echo "$$" >>"$SPECIAL_LOG/launch"
sleep 0.24
if [[ $MOCK == x11 ]]; then
  exec "$TC/xpick/target/release/xpick" win overlay 800 600 90 30c060 0 100,100,120,80 >>"$SPECIAL_LOG/app" 2>&1
fi
export PLOCK_APP_ID=overlay
exec "$TC/plock/target/release/plock" none win 90 >>"$SPECIAL_LOG/app" 2>&1
MOCK
# shellcheck disable=SC2016 # The child records an unexpected launch.
printf '#!/bin/bash\necho unexpected >>"$SPECIAL_LOG/duplicate"\n' >"$out/bin/duplicate"
chmod +x "$out/bin/"{overlay,duplicate}
sb="$dir/sandbox.sh"
pids=()
cleanup() {
  for pid in "${pids[@]}"; do kill "$pid" 2>/dev/null || true; done
  "$sb" stop
}
trap cleanup EXIT
"$sb" start
run() { "$sb" run "$@"; }
[[ $(run printenv LILITH_SOCKET) == "$SANDBOX"/* ]]
[[ $(run which overlay) == "$out/bin/overlay" ]]
ctl() { run lilithctl "$@"; }
keys() { run "$tc/vinput/target/release/vinput" "wait 10" "$@"; }
fail() { echo "FAIL $*" >&2; ctl state >&2; ctl debug >&2; exit 1; }
check() { ctl state | jq -e "$1" >/dev/null; }
await() {
  for _ in {1..60}; do
    "$@" && return
    sleep 0.035
  done
  fail "$@"
}
shown() { check '.special_visible and .special.focused'; }
hidden() { check '(.special_visible == false) and (.special.focused == false)'; }
fx() { ctl debug | sed -n 's/^windowfx open=\([0-9]*\) close=\([0-9]*\) characters=\([0-9]*\).*/\1 \2 \3/p'; }
sawfx() { # sawfx open|close: poll until that effect is live
  for _ in {1..80}; do
    read -r o c n <<<"$(fx)"
    [[ $1 == open && ${o:-0} -gt 0 || $1 == close && ${c:-0} -gt 0 ]] && return 0
    sleep 0.01
  done
  return 1
}
idle() { for _ in {1..80}; do read -r o c n <<<"$(fx)"; [[ ${o:-1}$c${n:-1} == 000 ]] && return 0; sleep 0.03; done; return 1; }
settled() { idle && grep -q 'special .*effect=0' <<<"$(ctl debug)"; }
ctl animations on
keys 'move 960 540'
keys 'key super+d'
sawfx open || fail "no open effect"
await shown
await settled
echo "ok open effect"
keys 'key super+d'
sawfx close || fail "no close effect"
check '.special_visible' || fail "hidden before the close effect ended"
await hidden
await settled
echo "ok close effect"
keys 'key super+d'
await shown
await settled
pid=$(head -1 "$out/launch")
kill -0 "$pid" 2>/dev/null || fail "client restarted"
[[ $(wc -l <"$out/launch") == 1 ]] || fail "relaunch"
echo "ok client kept alive"
for n in 1 2 3 4 5 6 7 8 9 10 11; do keys 'key super+d' 'wait 40'; done
await settled
# eleven toggles from shown end hidden
await hidden
keys 'key super+d' 'wait 120' 'key super+d' 'wait 60' 'key super+d' 'wait 200' 'key super+d'
await settled
shown || hidden || fail "inconsistent"
kill -0 "$pid" 2>/dev/null || fail "client lost in rapid toggles"
[[ $(wc -l <"$out/launch") == 1 ]] || fail "relaunch after rapid toggles"
echo "ok rapid toggles"
ctl animations off
keys 'key super+d'
await shown
keys 'key super+d'
await hidden
await settled
echo "ok no residual effect (open=0 close=0 characters=0)"
