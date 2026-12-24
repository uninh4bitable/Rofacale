#!/usr/bin/env bash
# What a commit says of a hidden cursor (wlroots patch 0011), without a display.
#   scripts/lilith/test-cursor-plane.sh [WLROOTS]   its source tree, built, as build.sh leaves it
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
src=${1:-${LILITH_SRC:-$HOME/.local/src/lilith-stack}/wlroots}
[[ -f "$src/build/include/config.h" ]] || { echo "no built wlroots in $src (scripts/lilith/build.sh wlroots)" >&2; exit 1; }
tmp=$(mktemp -d "${TMPDIR:-/tmp}/lilith-cursor-plane.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
# shellcheck disable=SC2046
"${CC:-cc}" -std=c11 -O1 -DWLR_USE_UNSTABLE -DWLR_PRIVATE= -D_POSIX_C_SOURCE=200809L -I"$src" -I"$src/include" \
  -I"$src/build/include" "$repo/tests/lilith/cursor-plane.c" $(pkg-config --cflags libdrm wayland-server) \
  $(pkg-config --cflags --libs pixman-1) -o "$tmp/cursor-plane"
"$tmp/cursor-plane"
