#!/usr/bin/env bash
# Run the exact solver from the patch series with a synthetic clock, without a display.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/lilith-inertia.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
patch="$repo/compositor/lilith/patches/0030-inertia-transfer-momentum-between-canvas-windows.patch"
git -C "$tmp" apply --include=src/inertia.h "$patch"
"${CC:-cc}" -std=c11 -O2 -Wall -Wextra -Werror -pedantic -I"$tmp/src" \
  "$repo/tests/lilith/inertia.c" -lm -o "$tmp/inertia"
"$tmp/inertia"
