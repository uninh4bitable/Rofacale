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
lilithctl animations on
sleep 0.6
stats
for ((batch=1; batch<=${2:-10}; batch++)); do
  for ((i=0; i<100; i++)); do
    "$tc/plock/target/release/plock" none win 0 >> "$out/log" 2>&1
    sleep 0.012
  done
  echo "after $((batch * 100))"
  sleep 0.65
  stats
  lilithctl state | jq -e '.clients == []' >/dev/null
  if grep -q '^windowfx ' <<<"$(lilithctl debug)"; then
    grep -q '^windowfx open=0 close=0 nodes=0 buffers=0$' <<<"$(lilithctl debug)"
  fi
done
sleep 3
echo "idle"
stats
