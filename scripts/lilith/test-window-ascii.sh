#!/usr/bin/env bash
# The characters a window is made of while it opens and closes, on a bare GPU: test-window-ascii.sh TREE
set -euo pipefail
dir=$(cd "$(dirname "$0")" && pwd)
cd "${1:?patched Lilith tree}"
out=$(mktemp -d)
trap 'rm -f "$out/ascii"; rmdir "$out"' EXIT
# The GPU of the session. Opening a sleeping NVIDIA would wake it.
for node in /dev/dri/renderD*; do
  [[ $(< "/sys/class/drm/${node##*/}/device/vendor") == 0x10de ]] || break
done
# shellcheck disable=SC2046
cc -O2 -Wall -Wextra -I. "$dir/../../tests/lilith/window-ascii.c" $(pkg-config --cflags --libs egl glesv2 gbm) -lm -o "$out/ascii"
"$out/ascii" "$node"
