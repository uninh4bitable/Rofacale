#!/usr/bin/env bash
# A session where Xwayland cannot start: Wayland clients work and the compositor exits cleanly
# (patch 0055; before it, every such exit was a segmentation fault).
#   scripts/lilith/test-no-xwayland.sh [PREFIX]
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PREFIX=$(realpath "${1:-$HOME/.local/opt/lilith}")
life="$("$REPO/scripts/lilith/test-clients.sh")/life/target/release/life"
T=$(mktemp -d "${TMPDIR:-/tmp}/lilith-noxwayland.XXXXXXXX")
export SANDBOX="$T/sbx" LILITH_PREFIX="$T"
trap '"$REPO/scripts/lilith/sandbox.sh" stop' EXIT
fail() { echo "FAIL $*"; tail -n 5 "$SANDBOX/lilith.log"; exit 1; }

# wlroots refuses a socket directory that others can write to and that has no sticky bit, and then
# there is no Xwayland. sandbox.sh starts PREFIX/bin/lilith: this one puts such a directory in place
# and keeps the exit status. The trap leaves TERM at its default in the child.
mkdir "$T/bin" "$T/x11"
chmod 0777 "$T/x11"
for b in "$PREFIX"/bin/*; do [[ ${b##*/} == lilith ]] || ln -s "$b" "$T/bin/"; done
printf '#!/bin/bash\ntrap : TERM\n"%s/bin/lilith" "$@"\necho $? > "%s/status"\n' "$PREFIX" "$T" > "$T/inner"
printf '#!/bin/bash\nexec bwrap --dev-bind / / --bind "%s/x11" /tmp/.X11-unix "%s/inner" "$@"\n' "$T" "$T" > "$T/bin/lilith"
chmod +x "$T/inner" "$T/bin/lilith"

"$REPO/scripts/lilith/sandbox.sh" start
grep -q '^DISPLAY=$' "$SANDBOX/env" || fail "Xwayland is there"
"$REPO/scripts/lilith/sandbox.sh" run timeout 10 "$life" a map || fail "a Wayland client does not run"
echo "ok   a Wayland client runs without Xwayland"

"$REPO/scripts/lilith/sandbox.sh" stop
for _ in $(seq 50); do [[ -s $T/status ]] && break; sleep 0.1; done
[[ $(cat "$T/status" 2> /dev/null) == 0 ]] || fail "exit status $(cat "$T/status" 2> /dev/null || echo none)"
echo "ok   the compositor exits with status 0"
