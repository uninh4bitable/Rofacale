#!/usr/bin/env bash
# Build the headless test clients (tests/lilith/clients) from their locked dependencies,
# without network. Prints the directory that holds them; a binary is DIR/NAME/target/release/NAME.
#   idleprobe ext-idle-notify listener: does the compositor consider the seat idle (Caffeine)
#   plock    Wayland window: pointer lock/confine, latency and tearing probes
#   popkeep  xdg popup whose surface outlives its role
#   vinput   virtual pointer and keyboard: moves, clicks, held modifiers, relative steps
#   xgrab    X11 window under Xwayland: EWMH fullscreen, override-redirect, pointer grabs
#   xpick    X11 window that prints which X events reach it; X stacking and root positions
set -euo pipefail
dir="$(cd "$(dirname "$0")/../../tests/lilith/clients" && pwd)"
for c in idleprobe plock popkeep vinput xgrab xpick; do
  cargo build --quiet --release --offline --locked --manifest-path "$dir/$c/Cargo.toml" >&2
done
echo "$dir"
