#!/usr/bin/env bash
# Run after building the patched source directory so protocol headers exist.
set -euo pipefail
dir=$(cd "$(dirname "$0")" && pwd)
cd "${1:?built Lilith tree}"
out=$(mktemp -d)
trap 'rm -f "$out/plane"; rmdir "$out"' EXIT
ulimit -c 0
# shellcheck disable=SC2046
cc -I. -DWLR_USE_UNSTABLE -D_POSIX_C_SOURCE=200809L -DVERSION='"test"' -DXWAYLAND \
  -O2 -ffunction-sections -fdata-sections -Wl,--gc-sections "$dir/../../tests/lilith/window-plane.c" \
  $(pkg-config --cflags --libs wlroots-0.19 wayland-server xkbcommon libinput libdrm fcft pixman-1 xcb xcb-icccm xcb-xfixes) \
  -Wl,-rpath,"$(pkg-config --variable=libdir wlroots-0.19)" -lm -o "$out/plane"
"$out/plane"
