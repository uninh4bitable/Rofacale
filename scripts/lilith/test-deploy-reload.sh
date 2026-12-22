#!/usr/bin/env bash
# Stage 03.5: does a deploy leave the running shell on one complete revision? Real deploy.sh and
# rollback.sh against a shell running in a disposable Lilith; never touches the desktop.
#
#   scripts/lilith/test-deploy-reload.sh [--engine REPO] [--from REPO [--upgrade-broken]]
#
# Six installed QML files in four directories each carry an IPC probe naming the revision; a
# deploy passes only when every probe answers the new revision after exactly one reload. Cases:
# four rounds (one with Caffeine on), two deploys back to back, a deploy with no changes, a set
# that fails to load (then rollback), and a write that fails half way (then rollback and redeploy).
# --engine runs another checkout's deploy engine and shell (e.g. an export of an older commit) to
# reproduce what it did. --from installs and starts that checkout's shell first, so round 1 is the
# upgrade from that shell (including one without reload control); --upgrade-broken first deploys a set that fails to
# load onto that shell, then the fix (shell.qml already new, so not rewritten). Prints a private
# result directory with checks.log, shell.log and every deploy's output.
set -euo pipefail
cd "$(dirname "$0")/../.."
engine=$PWD from=$PWD broken_first=0
while (($#)); do
  case $1 in
    --engine) engine=$(realpath "${2:?REPO}"); shift ;;
    --from) from=$(realpath "${2:?REPO}"); shift ;;
    --upgrade-broken) broken_first=1 ;;
    *) echo "usage: $0 [--engine REPO] [--from REPO [--upgrade-broken]]" >&2; exit 2 ;;
  esac
  shift
done
prefix="${LILITH_PREFIX:-$HOME/.local/opt/lilith}"
binary=${MUGEN_TEST_QS:-$HOME/.local/opt/mugen-quickshell/current/bin/quickshell}
[[ -x $binary ]] || binary=/usr/bin/quickshell
[[ -x $prefix/bin/lilith && -x $engine/deploy.sh ]]
umask 077
mkdir -p local/sentinel
out=$(mktemp -d "$PWD/local/sentinel/deploy-reload.XXXXXXXX")
echo "Deploy results in $out (engine $engine, first install $from)"
exec nice -n 12 bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev \
  --tmpfs /tmp --tmpfs /run --bind "$out" /tmp/results --chdir "$PWD" --clearenv \
  --setenv PATH "$prefix/bin:/usr/bin" --setenv HOME /tmp/home --setenv XDG_RUNTIME_DIR /tmp/runtime \
  --setenv LANG C.UTF-8 --setenv SANDBOX /tmp/home/sbx --setenv LILITH_PREFIX "$prefix" \
  --setenv WLR_RENDERER pixman --setenv QT_QUICK_BACKEND software \
  --ro-bind "$binary" /usr/bin/quickshell --ro-bind "$engine" /tmp/engine \
  --ro-bind "$from" /tmp/from bash -s -- /tmp/engine /tmp/from "$([[ $from != "$engine" ]] && echo 1 || echo 0)" "$broken_first" <<'INNER'
set -euo pipefail
engine=$1 from=$2 upgrade=$3 broken_first=$4
sb="$PWD/scripts/lilith/sandbox.sh"
res=/tmp/results
mkdir -m700 "$HOME" "$XDG_RUNTIME_DIR"
copy() { # copy CHECKOUT DIR: the deployable part of a checkout
  mkdir -p "$2"
  (cd "$1" && tar --exclude=./.git --exclude=./graphify-out --exclude=./local --exclude=./build \
    --exclude=./native/target --exclude='./tests/lilith/clients/*/target' --exclude=./tests/.tmp -cf - .) | tar -C "$2" -xf -
}
repo=/tmp/repo
copy "$engine" "$repo"
copy "$from" /tmp/first
src="$repo/config/quickshell/mugen-shell"
mkdir -p "$SANDBOX/config/mugen-shell"
jq '.autoCloseTimer.interval = 0' "$src/settings.default.json" > "$SANDBOX/config/mugen-shell/settings.json"
failed=0
log() { printf '%s\n' "$*" | tee -a "$res/checks.log"; }
check() { if [[ $2 == 0 ]]; then log "PASS $1 $3"; else log "FAIL $1 $3"; failed=1; fi; }
trap '"$sb" stop' EXIT
"$sb" start > /dev/null
"$sb" run /tmp/first/deploy.sh --apply -c mugen-shell > "$res/deploy.0.out" 2>&1
n=0
deploy() {
  local rc=0
  "$sb" run "$repo/deploy.sh" --apply -c mugen-shell > /tmp/deploy.out 2>&1 || rc=$?
  n=$((n + 1)); cp /tmp/deploy.out "$res/deploy.$n.out"
  return "$rc"
}
rollback() {
  local rc=0
  "$sb" run "$repo/rollback.sh" --restore last --apply > /tmp/rollback.out 2>&1 || rc=$?
  n=$((n + 1)); cp /tmp/rollback.out "$res/rollback.$n.out"
  return "$rc"
}
root="$SANDBOX/config/quickshell/mugen-shell"
"$sb" run quickshell -p "$root" > /dev/null 2>&1 &
ipc() { "$sb" run qs -p "$root" ipc call "$@" 2> /dev/null | tail -n1; }
for _ in $(seq 150); do [[ $(ipc panel current) == normal ]] && break; sleep 0.1; done
sleep 4
files=(components/managers/AudioManager.qml components/managers/MusicPlayerManager.qml
  components/managers/WallpaperManager.qml lib/IpcRouter.qml lib/TimerManager.qml windows/Bar.qml)
revise() { # revise REV [broken]: every probe file in the repo copy names REV
  local k=0 f
  for f in "${files[@]}"; do
    k=$((k + 1))
    python3 -I - "$src/$f" "$k" "$1" <<'PY'
import re, sys
p, k, v = sys.argv[1:4]
s = open(p).read()
s = re.sub(r"\n    property IpcHandler _deployProbe\d+: IpcHandler \{[^\n]*\}\n", "\n", s)
s = s.replace("\nbroken {{{\n", "")
i = s.rstrip().rfind("}")
s = s[:i] + f'    property IpcHandler _deployProbe{k}: IpcHandler {{ target: "probe{k}"; function v(): string {{ return "{v}" }} }}\n' + s[i:]
open(p, "w").write(s)
PY
  done
  [[ ${2:-} == broken ]] && printf '\nbroken {{{\n' >> "$src/windows/Bar.qml"
  return 0
}
probes() { local k out=""; for k in 1 2 3 4 5 6; do out+="$(ipc "probe$k" v) "; done; echo "${out% }"; }
all_are() { [[ $(probes) == "$1 $1 $1 $1 $1 $1" ]]; }
loads() { "$sb" run qs -p "$root" log 2> /dev/null | grep -c 'Configuration Loaded'; }
warnings() { "$sb" run qs -p "$root" log 2> /dev/null | sed 's/\x1b\[[0-9;]*m//g' | grep -c 'WARN scene' || true; }
settle() { sleep 1.5; }
snapshot() { # threads, descriptors and children of the shell
  local pid
  pid=$(pgrep -xo quickshell)
  echo "$(ls /proc/"$pid"/task | wc -l) $(ls /proc/"$pid"/fd | wc -l) $(cat /proc/"$pid"/task/*/children | wc -w)"
}
before=$(snapshot)
log "start threads fds children: $before"

field() { jq -r ".$1" <<< "$(ipc shell status)" 2> /dev/null || echo none; }
legacy=0
if [[ $upgrade == 1 && $(field generation) == none ]]; then legacy=1; fi
ipc caffeine toggle > /dev/null  # on through round 1, the upgrade when there is one
sleep 0.5
if [[ $upgrade == 1 && $broken_first == 1 ]]; then
  # The new set fails to load on the shell without reload control: the deploy must say so (not
  # "no shell"). The shell keeps running (its own files or a load of the earlier writes) with
  # Caffeine still on.
  revise r0 broken; rc=0; deploy || rc=$?; settle
  check upgrade-broken-reported "$([[ $rc == 3 ]] && grep -q 'failed to load' "$res/deploy.$n.out"; echo $?)" "deploy exit $rc"
  check upgrade-broken-shell-alive "$([[ $(ipc shell status) == 'Target not found.' && $(ipc panel current) == normal && $(ipc caffeine active) == true ]]; echo $?)" \
    "shell target: $(ipc shell status) caffeine=$(ipc caffeine active)"
fi
for r in 1 2 3 4; do
  revise "r$r"
  l0=$(loads)
  rc=0; deploy || rc=$?
  settle
  l1=$(loads)
  check "round$r-exit" "$rc" "deploy exit $rc"
  check "round$r-coherent" "$(all_are "r$r"; echo $?)" "probes=[$(probes)]"
  # Upgrading, the old shell reloads on its own at the first write, then the deploy reloads the set.
  if [[ $r == 1 && $legacy == 1 ]]; then
    # The old shell's own load(s) of the first writes, then the load of the complete set; after a
    # broken upgrade shell.qml is not rewritten, so the deploy adds one explicit reload.
    check round1-upgrade-reloads "$([[ $((l1 - l0)) -ge 2 && $((l1 - l0)) -le 3 ]]; echo $?)" "loads +$((l1 - l0))"
    check round1-upgrade-reported "$(grep -qE 'Quickshell (loaded|reloaded) the full set' "$res/deploy.$n.out"; echo $?)" "$(grep -E 'Quickshell|Caffeine' "$res/deploy.$n.out" | tr '\n' ' ')"
    check round1-upgrade-caffeine-restored "$(grep -q 'Caffeine restored after the reload' "$res/deploy.$n.out"; echo $?)" "the old generations dropped it; the deploy put it back"
    check round1-upgrade-no-failed-load "$([[ $broken_first == 1 ]] || ! "$sb" run qs -p "$root" log 2> /dev/null | grep -q 'Failed to load'; echo $?)" "failed loads during a clean upgrade"
    w1=$(warnings)
    log "info upgrade: $w1 warning line(s) from tearing down the old generation"
  else
    check "round$r-one-reload" "$([[ $((l1 - l0)) == 1 ]]; echo $?)" "loads +$((l1 - l0))"
  fi
  [[ $r == 1 ]] && { check round1-caffeine-kept "$([[ $(ipc caffeine active) == true ]]; echo $?)" "active=$(ipc caffeine active)"
    ipc caffeine toggle > /dev/null; }
  # An upgrade can change the helper set. Compare the new generation against
  # itself while still requiring one coherent load from a controllable shell.
  if [[ $r == 1 && $upgrade == 1 ]]; then
    sleep 2
    before=$(snapshot)
    log "post-upgrade threads fds children: $before"
  fi
done

revise r5; deploy; revise r6; rc=0; deploy || rc=$?; settle
check back-to-back "$(all_are r6; echo $?)" "probes=[$(probes)] exit $rc"

l0=$(loads); rc=0; deploy || rc=$?; settle; l1=$(loads)
check no-change "$([[ $rc == 0 && $l1 == "$l0" ]] && grep -q 'nothing to write' /tmp/deploy.out; echo $?)" "exit $rc loads +$((l1 - l0))"

revise r7 broken; l0=$(loads); deploy && rc=0 || rc=$?; settle
check broken-set-reported "$([[ $rc == 3 ]] && grep -q 'kept the previous files' /tmp/deploy.out; echo $?)" "deploy exit $rc"
check broken-set-old-running "$(all_are r6; echo $?)" "probes=[$(probes)] error=$(field error | tr "\n" " " | head -c 60)"
rollback && rc=0 || rc=$?; settle
check broken-rollback "$([[ $rc == 0 ]] && all_are r6 && [[ $(field error) == "" ]]; echo $?)" "exit $rc probes=[$(probes)]"

revise r8
chmod a-w "$root/lib"
g0=$(field generation)
deploy && rc=0 || rc=$?; settle
check partial-write-stopped "$([[ $rc == 1 ]] && grep -q 'deploy stopped after' /tmp/deploy.out; echo $?)" "deploy exit $rc"
check partial-write-old-running "$(all_are r6 && [[ $(field generation) == "$g0" ]]; echo $?)" "probes=[$(probes)] generation $g0 -> $(field generation)"
check partial-write-released "$([[ $(field watching) == true ]]; echo $?)" "watching=$(field watching)"
chmod u+w "$root/lib"
rollback && rc=0 || rc=$?; settle
check partial-rollback "$([[ $rc == 0 ]] && all_are r6; echo $?)" "exit $rc probes=[$(probes)]"
deploy && rc=0 || rc=$?; settle
check partial-redeploy "$([[ $rc == 0 ]] && all_are r8; echo $?)" "exit $rc probes=[$(probes)]"

sleep 32  # pooled Qt threads expire after 30 s
after=$(snapshot)
log "end threads fds children: $after"
read -r t0 f0 c0 <<< "$before"
read -r t1 f1 c1 <<< "$after"
# Nothing may accumulate across fourteen deploys: no more threads or descriptors, same helpers.
check no-growth "$([[ $t1 -le $t0 && $f1 -le $f0 && $c1 == "$c0" ]]; echo $?)" "start [$before] end [$after]"
"$sb" run qs -p "$root" log 2> /dev/null | sed 's/\x1b\[[0-9;]*m//g' > "$res/shell.log"
warns=$(($(grep -c 'WARN scene' "$res/shell.log" || true) - ${w1:-0}))
check no-qml-warnings "$([[ $warns == 0 ]]; echo $?)" "WARN scene lines=$warns$([[ $upgrade == 1 ]] && echo " after the upgrade round")"
log "result $([[ $failed == 0 ]] && echo PASS || echo FAIL)"
exit "$failed"
INNER
