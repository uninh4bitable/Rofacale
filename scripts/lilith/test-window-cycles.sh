#!/usr/bin/env bash
# Repeated real xdg map/commit/disconnect. The zero-lifetime client exits
# immediately after its first round trip to exercise interrupted opens.
set -euo pipefail
dir=$(cd "$(dirname "$0")" && pwd)
tc=$("$dir/test-clients.sh")
sb="$dir/sandbox.sh"
out=$(mktemp -d "${TMPDIR:-/tmp}/lilith-cycles.XXXXXXXX")
export SANDBOX="$out/sbx" LILITH_PREFIX="${1:?candidate prefix}"
echo "Cycle logs in $out"
trap '"$sb" stop' EXIT
"$sb" start
environment=$("$sb" env)
eval "$environment"
[[ $LILITH_SOCKET == "$SANDBOX"/* ]]
pid=$(pgrep -s "$(cat "$SANDBOX/pid")" -x lilith)
stats() {
  awk '{print "ticks",$14+$15,"rss_pages",$24}' "/proc/$pid/stat"
  echo "fds $(find "/proc/$pid/fd" -maxdepth 1 -type l | wc -l)"
  lilithctl debug | grep -E '^(windowfx|mon )'
  # Duplicated render fds can report the same counters. Compare the
  # largest individual client over time without double-counting memory.
  awk '/^drm-(resident-|memory-|engine-render:)/ && $2 > m[$1] {
      m[$1]=$2; units[$1]=$3
    } END {for(k in m) if(m[k]) print "max-client",k,m[k],units[k]}' \
    "/proc/$pid"/fdinfo/* 2>/dev/null || true
}
# What the driver holds for the compositor, in MB. Only Intel's says.
held() {
  cat "/proc/$pid"/fdinfo/* 2>/dev/null | awk '/^drm-total-system0:/ && $2 > m {m=$2} END {print int(m / 1024)}'
}
lilithctl animations on
sleep 1
stats
before=$(held)
for ((batch=1; batch<=${2:-10}; batch++)); do
  for ((i=0; i<100; i++)); do
    "$tc/plock/target/release/plock" none win 0 >> "$out/log" 2>&1
    sleep 0.012
  done
  echo "after $((batch * 100))"
  # As long as the last of them takes, and a little more.
  for _ in {1..60}; do
    grep -q '^windowfx open=0 close=0 ' <<<"$(lilithctl debug)" && break
    sleep 0.05
  done
  sleep 0.2
  stats
  lilithctl state | jq -e '.clients == []' >/dev/null
  if grep -q '^windowfx ' <<<"$(lilithctl debug)"; then
    grep -q '^windowfx open=0 close=0 nodes=0 buffers=0 ' <<<"$(lilithctl debug)"
  fi
done
# Two sweeps after the last window (windowfx_sweep), and nothing of the effect is left in the caches
# of the driver either. The output itself takes some 20 MB with its first frames.
sleep 5
echo "idle"
stats
after=$(held)
echo "GPU memory: $before MB before the first window, $after MB after the last"
((after - before < 48)) || { echo "FAIL GPU memory kept" >&2; exit 1; }
echo "ok nothing kept"
