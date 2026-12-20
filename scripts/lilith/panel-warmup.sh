#!/usr/bin/env bash
# A fixed panel history for GPU memory comparisons: opens and closes every inline bar panel in one
# order, ROUNDS times (default 2). The shell's graphics caches (glyphs, textures, pipelines) grow
# with what it has shown since it started, so "warm" captures must share this history and "cold"
# ones must have none. Visible on the desktop it runs against: run it only when that is wanted.
#
#   scripts/lilith/panel-warmup.sh SHELL_DIR [ROUNDS]
#   scripts/lilith/sandbox.sh run scripts/lilith/panel-warmup.sh SHELL_DIR   (in the sandbox)
set -euo pipefail
root=${1:?usage: panel-warmup.sh SHELL_DIR [ROUNDS]}
rounds=${2:-2}
[[ $rounds =~ ^[1-9][0-9]?$ ]] || { echo "ROUNDS must be 1-99" >&2; exit 2; }
# Settings and calendar are separate windows started by scripts; they stay out of the sequence.
panels=(launcher volume brightness wifi bluetooth notification timer music clipboard wallpaper
  display bookmarks recordings)
call() { qs -p "$root" ipc call panel "$@" 2> /dev/null | tail -n1; }
[[ $(call current) == normal ]] || { echo "the shell at $root is not idle on its bar" >&2; exit 1; }
for ((r = 1; r <= rounds; r++)); do
  for p in "${panels[@]}"; do
    [[ $(call open "$p") == "$p" ]] || echo "panel $p did not open" >&2
    sleep 0.8
    call close > /dev/null
    sleep 0.6
  done
done
echo "panel history: ${#panels[@]} panels x $rounds"
