#!/usr/bin/env bash
# Synthetic workloads only. A nested PID namespace also isolates theme-export signals.
set -euo pipefail
cd "$(dirname "$0")/../.."
sentinel="$PWD/native/target/release/mugen-sentinel"
sb="$PWD/scripts/lilith/sandbox.sh"
shell="$PWD/config/quickshell/mugen-shell"
prefix="${LILITH_PREFIX:-$HOME/.local/opt/lilith}"
scenario=${1:-panels}
case "$scenario" in
  warm-idle|cold-idle|panels|panzoom|theme|fullscreen|soak) ;;
  *) echo "unknown scenario" >&2; exit 2 ;;
esac
duration=${2:-15}
[[ $duration =~ ^[1-9][0-9]*$ && $duration -ge 6 && $duration -le 86400 ]]
if [[ $scenario == fullscreen && $duration -gt 120 ]]; then
  echo "Use short presentation traces. Use soak for long captures." >&2
  exit 2
fi
[[ -x $sentinel && -x $prefix/bin/lilith ]]
plock="$PWD/tests/lilith/clients/plock/target/release/plock"
[[ $scenario != fullscreen || -x $plock ]]
umask 077
mkdir -p local/sentinel
out=$(mktemp -d "$PWD/local/sentinel/$scenario.XXXXXXXX")
echo "Synthetic results in $out"
# Only the result directory is writable on the host. No real sockets, GPU nodes,
# audio links or HOME. The shell's exported themes live in throwaway storage.
exec nice -n 12 bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev \
  --tmpfs /tmp --tmpfs /run --bind "$out" /tmp/results --chdir "$PWD" \
  --clearenv --setenv PATH "$prefix/bin:$PWD/native/target/release:/usr/bin" \
  --setenv HOME /tmp/home --setenv XDG_RUNTIME_DIR /tmp/runtime --setenv LANG C.UTF-8 \
  --setenv SANDBOX /tmp/sbx --setenv LILITH_PREFIX "$prefix" \
  --setenv WLR_RENDERER pixman --setenv QT_QUICK_BACKEND software \
  bash -s -- "$scenario" "$duration" "$sb" "$shell" "$sentinel" "$plock" "${REVISION:-worktree}" <<'INNER'
set -euo pipefail
scenario=$1 duration=$2 sb=$3 shell=$4 sentinel=$5 plock=$6 revision=$7
mkdir -m700 "$HOME" "$XDG_RUNTIME_DIR"
mkdir -p "$SANDBOX/config/mugen-shell"
cp "$shell/settings.default.json" "$SANDBOX/config/mugen-shell/settings.json"
trap '"$sb" stop' EXIT
"$sb" start --shell "$shell"
[[ $("$sb" run printenv LILITH_SOCKET) == "$SANDBOX/run/"* ]]
# The private PID namespace reaps the detached compositor and also contains the drivers.
root=1
panel() { "$sb" run qs -p "$shell" ipc call panel "$@"; }
if [[ $scenario != cold-idle ]]; then sleep 6; fi
if [[ $scenario == panels || $scenario == soak ]]; then panel current; fi
"$sentinel" bench /tmp/results/run.json --profile sandbox --sandbox-root "$root" \
  --seconds "$duration" --interval-ms "$(( duration > 18000 ? 5000 : 1000 ))" --scenario "$scenario" --revision "$revision" \
  --conditions "pixman-software-headless-default-v2" &
capture=$!
sleep 1
case "$scenario" in
  panels|soak)
    for ((i=0;i<(duration-2)/2;i++)); do
      kill -0 "$capture" 2>/dev/null || break
      [[ $(panel open timer) == timer ]]
      sleep 0.8
      panel close
      sleep 1
    done ;;
  panzoom)
    for ((i=0;i<(duration-2)/2;i++)); do
      "$sb" run lilithctl camera-goto 1234 -567 0.6
      sleep 0.9
      "$sb" run lilithctl camera-goto 0 0 1
      sleep 0.9
    done ;;
  fullscreen)
    "$sb" run env PLOCK_LAT=25 PLOCK_TRACE=1 "$plock" none fs "$((duration-2))" > /tmp/results/plock.log
    "$sentinel" frames /tmp/results/plock.log > /tmp/results/frames.json ;;
  theme)
    file="$SANDBOX/config/mugen-shell/settings.json"
    for ((i=0;i<(duration-2)/4;i++)); do
      for theme in orange crimson; do
        jq --arg theme "$theme" '.appearance.theme=$theme' "$file" > "$file.new"
        mv "$file.new" "$file"
        sleep 1.9
      done
    done ;;
esac
wait "$capture"
"$sentinel" report /tmp/results/run.json > /tmp/results/report.md
grep -q '^mugen.pss_mib ' /tmp/results/report.md
grep -q '^lilith.pss_mib ' /tmp/results/report.md
INNER
