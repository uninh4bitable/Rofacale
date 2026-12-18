#!/usr/bin/env bash
# Run the exact solver from the patch series with a synthetic clock, without a display.
# The header is rebuilt from every patch that touches it, in series order.
#   scripts/lilith/test-inertia.sh                        unit tests
#   scripts/lilith/test-inertia.sh bursts RUNS            random bursts: seeds left overlapping
#   scripts/lilith/test-inertia.sh trace SEED fast|slow   one of them, window by window
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/lilith-inertia.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
found=0
while IFS= read -r -d '' patch; do
  grep -q '^+++ b/src/inertia.h$' "$patch" || continue
  git -C "$tmp" apply --include=src/inertia.h "$patch"
  found=1
done < <(find "$repo/compositor/lilith/patches" -name '*.patch' -print0 | sort -z)
((found)) || { echo "no patch builds src/inertia.h" >&2; exit 1; }
"${CC:-cc}" -std=c11 -O2 -Wall -Wextra -Werror -pedantic -I"$tmp/src" \
  "$repo/tests/lilith/inertia.c" -lm -o "$tmp/inertia"
"$tmp/inertia" "$@"
