#!/usr/bin/env bash
# Build the headless test clients (tests/lilith/clients) from their locked dependencies,
# without network. Prints the directory that holds them; a binary is DIR/NAME/target/release/NAME.
#   georeplay  synthetic xdg scene, camera, pointer and keyboard focus checks
#   idleprobe ext-idle-notify listener: does the compositor consider the seat idle (Caffeine)
#   life     toplevel that hides, maps again, holds an inhibitor or a decoration; switches outputs, locks the session
#   mprisd   controllable MPRIS player for the private session bus
#   pane     window that takes any size and closes when asked; attention, small updates, activation tokens
#   plock    Wayland window: pointer lock/confine, latency and tearing probes
#   popkeep  xdg popup whose surface outlives its role
#   vinput   virtual pointer and keyboard: moves, clicks, held modifiers, relative steps
#   xgrab    X11 window under Xwayland: EWMH fullscreen, override-redirect, pointer grabs
#   xpick    X11 window that prints which X events reach it; X stacking and root positions
set -euo pipefail
unset CARGO_TARGET_DIR
dir="$(cd "$(dirname "$0")/../../tests/lilith/clients" && pwd)"
for c in georeplay idleprobe life mprisd pane plock popkeep vinput xgrab xpick; do
  cargo build --quiet --release --offline --locked --manifest-path "$dir/$c/Cargo.toml" >&2
done
echo "$dir"
