#!/usr/bin/env bash
# Stages 03.5 and 04: Caffeine as the compositor sees it, against what the shell and Sentinel report, in a
# disposable Lilith session. Never touches the desktop.
#
#   scripts/lilith/test-caffeine.sh
#
# Each check starts a fresh idleprobe (ext-idle-notify, 1 s): with an effective inhibitor the
# compositor never reports it idle. Phases: off; on, also under a full-screen window; the helper
# killed (off, and it is said); on; off; on, then a process restart (starts off).
# Sentinel samples the whole run every 500 ms; its per-sample state must follow the phases.
# Prints a private result directory with checks.log and run.json. Exit 0 only if every check passes.
set -euo pipefail
cd "$(dirname "$0")/../.."
prefix="${LILITH_PREFIX:-$HOME/.local/opt/lilith}"
sentinel="$PWD/native/target/release/birthday-sentinel"
probe="$PWD/tests/lilith/clients/idleprobe/target/release/idleprobe"
shell="$PWD/config/birthday/shell"
[[ -x native/target/release/birthday-shell && -x native/target/release/birthday-caffeine && -x $sentinel && -x $probe && -x $prefix/bin/lilith ]] || {
  echo "build first: make native; scripts/lilith/test-clients.sh" >&2
  exit 2
}
umask 077
mkdir -p local/sentinel
out=$(mktemp -d "$PWD/local/sentinel/caffeine.XXXXXXXX")
echo "Caffeine results in $out"
exec nice -n 12 bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev \
  --tmpfs /tmp --tmpfs /run --bind "$out" /tmp/results --chdir "$PWD" --clearenv \
  --setenv PATH "$prefix/bin:$PWD/native/target/release:/usr/bin" --setenv HOME /tmp/home --setenv XDG_RUNTIME_DIR /tmp/runtime \
  --setenv LANG C.UTF-8 --setenv SANDBOX /tmp/sbx --setenv LILITH_PREFIX "$prefix" \
  --setenv WLR_RENDERER pixman \
  bash -s -- "$shell" "$sentinel" "$probe" <<'INNER'
set -euo pipefail
shell=$1 sentinel=$2 probe=$3
sb="$PWD/scripts/lilith/sandbox.sh"
res=/tmp/results
mkdir -m700 "$HOME" "$XDG_RUNTIME_DIR"
mkdir -p "$SANDBOX/config/birthday"
jq '.bar.autoHide = true' "$shell/settings.default.json" > "$SANDBOX/config/birthday/settings.json"
clients=$PWD/tests/lilith/clients
mkdir /tmp/bin
export PATH="/tmp/bin:$PATH"
printf '#!/bin/bash\nexec env PLOCK_APP_ID=overlay "%s" none win 90\n' "$clients/plock/target/release/plock" > /tmp/bin/overlay
chmod +x /tmp/bin/overlay
export LILITH_SPECIAL=overlay
trap '"$sb" stop' EXIT
"$sb" start --shell "$shell" > /dev/null
ipc() { "$sb" run "$shell/scripts/shell.sh" call "$@" 2> /dev/null | tail -n1; }
for _ in $(seq 100); do [[ $(ipc shell status) == ready ]] && break; sleep 0.1; done
sleep 1
failed=0
t0=$(date +%s.%N)
now() { awk -v a="$(date +%s.%N)" -v b="$t0" 'BEGIN { printf "%.2f", a - b }'; }
log() { printf '%s\n' "$*" | tee -a "$res/checks.log"; }
check() { if [[ $2 == 0 ]]; then log "PASS $1 $3"; else log "FAIL $1 $3"; failed=1; fi; }
phases=()
phase() { phases+=("$(now) $1"); log "phase $1 at $(now)s"; }
# Effective state: does the compositor report a fresh 1 s notification idle within 2.2 s?
effective() {
  "$sb" run "$probe" 1000 > /tmp/probe.out 2>&1 &
  local p=$!
  sleep 2.2
  if ! kill "$p" 2> /dev/null || ! grep -q '^ready ' /tmp/probe.out; then
    echo failed
    return
  fi
  wait "$p" 2> /dev/null || true
  if grep -q '^idled' /tmp/probe.out; then echo off; else echo on; fi
}
shell_pid() { pgrep -xo birthday-shell; }
published() { cat "$SANDBOX/run/birthday-caffeine" 2> /dev/null || echo missing; }
expect() { # expect NAME on|off
  local want=$1 eff ipc_state file pid
  eff=$(effective)
  case $(ipc caffeine active) in true) ipc_state=on ;; false) ipc_state=off ;; *) ipc_state=unknown ;; esac
  file=$(published)
  pid=$(shell_pid)
  check "$2-effective" "$([[ $eff == "$want" ]]; echo $?)" "compositor=$eff want=$want"
  check "$2-ipc" "$([[ $ipc_state == "$want" ]]; echo $?)" "ipc=$ipc_state"
  check "$2-published" "$([[ $file == "$want $pid" ]]; echo $?)" "file='$file' shell pid=$pid"
}

"$sentinel" bench "$res/run.json" --profile sandbox --sandbox-root 1 --seconds 45 --interval-ms 500 \
  --scenario warm-idle --revision caffeine-test --conditions pixman-software-headless-default-v2 \
  > /dev/null 2>&1 &
capture=$!
bench_t=$(now)
sleep 1
phase off; expect off initial-off
phase on; ipc caffeine toggle > /dev/null; sleep 0.5; expect on toggled-on
# The kernel keeps 15 letters of a name.
native() { pgrep -P "$(shell_pid)" -x birthday-caffei; }
[[ $(native | wc -l) == 1 ]]
"$sb" run "$clients/plock/target/release/plock" none fs 80 > "$res/game.log" 2>&1 &
game=$!
sleep .8
fullscreen() { "$sb" run lilithctl state | jq -e 'any(.clients[]; .fullscreen_presented and .fullscreen and .app_id=="plock")' >/dev/null; }
fullscreen
expect on fullscreen
for shown in true false; do
  "$sb" run "$clients/vinput/target/release/vinput" 'wait 10' 'key super+d' 'wait 600'
  "$sb" run lilithctl state | jq -e --argjson v "$shown" '.special_visible==$v and .special.focused==$v' >/dev/null
  fullscreen
  expect on "special-$shown"
done
kill "$game"
wait "$game" || true
sleep .6
expect on auto-hide
phase off; kill -KILL "$(native)"
sleep .5
expect off client-failure
[[ -z $(native || true) ]]
phase on; ipc caffeine toggle > /dev/null; sleep 0.5; expect on toggled-again
phase off; ipc caffeine toggle > /dev/null; sleep 0.5; expect off toggled-off
phase on; ipc caffeine toggle > /dev/null; sleep 0.5; expect on on-before-restart
old=$(shell_pid)
[[ $(native | wc -l) == 1 ]]
phase restart; kill -KILL "$old"; while kill -0 "$old" 2> /dev/null; do sleep 0.1; done
[[ $(effective) == off && -z $(pgrep -x birthday-caffei || true) ]]
log "PASS client released after shell crash"
"$sb" run "$shell/scripts/shell.sh" > /tmp/shell2.log 2>&1 &
for _ in $(seq 100); do [[ $(ipc shell status) == ready ]] && break; sleep 0.1; done
sleep 1
phase off; expect off after-restart
wait "$capture"
cp "$SANDBOX/shell.log" "$res/shell.log"

# Sentinel: per-sample states against the phases (one sample of slack at each boundary).
check sentinel-run "$([[ -s $res/run.json ]]; echo $?)" "run.json"
jq -r '.samples[] | "\(.at_s) \(.system.shell.caffeine // "absent")"' "$res/run.json" > "$res/samples.txt"
printf '%s\n' "${phases[@]}" > "$res/phases.txt"
mismatch=$(awk -v off="$bench_t" '
  NR == FNR { t[n] = $1 - off; s[n] = $2; n++; next }
  { at = $1; state = $2; want = ""
    for (i = 0; i < n; i++) if (at >= t[i] + 0.6 && (i == n - 1 || at <= t[i + 1] - 0.6)) want = s[i]
    if (want == "restart") want = ""
    if (want != "" && state != want) { bad++; print "  sample " at " s: " state " (phase " want ")" > "/dev/stderr" } }
  END { print bad + 0 }' "$res/phases.txt" "$res/samples.txt")
check sentinel-follows-phases "$([[ $mismatch == 0 ]]; echo $?)" "mismatched samples=$mismatch of $(wc -l < "$res/samples.txt")"
states=$(jq -c '[.runs[0].caffeine[]]' "$res/run.json")
check sentinel-run-states "$([[ $states == '["off","on"]' || $states == '["off","on","unknown"]' ]]; echo $?)" "$states"
check sentinel-warns-change "$(jq -e '.runs[0].warnings | index("caffeine changed")' "$res/run.json" > /dev/null; echo $?)" \
  "$(jq -c .runs[0].warnings "$res/run.json")"
log "result $([[ $failed == 0 ]] && echo PASS || echo FAIL)"
exit "$failed"
INNER
