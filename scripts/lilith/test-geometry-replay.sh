#!/usr/bin/env bash
# Usage: scripts/lilith/test-geometry-replay.sh PREFIX [SEED] [CASES]
set -euo pipefail
dir=$(cd "$(dirname "$0")" && pwd -P)
repo=$(cd "$dir/../.." && pwd -P)
client="$repo/tests/lilith/clients/georeplay"
sandbox="$dir/sandbox.sh"
prefix=$(realpath -e "${1:?private prefix with bin/lilith}")
seed=${2:-20261222}
cases=${3:-1000}
[[ -x "$prefix/bin/lilith" && "$seed" =~ ^[0-9]+$ && "$cases" =~ ^[1-9][0-9]*$ && $# -le 3 ]] || exit 1
cargo build --release --offline --locked --quiet --manifest-path "$client/Cargo.toml" --target-dir "$client/target"
binary="$client/target/release/georeplay"
ctl="$prefix/bin/lilithctl"
[[ -x "$ctl" ]] || ctl="$repo/native/target/release/lilithctl"
[[ -x "$ctl" ]] || { echo "build lilithctl first" >&2; exit 1; }

# sandbox.sh normally copies desktop settings and links audio. Give it an
# empty home and runtime so even its setup only sees synthetic data.
base=$(realpath -e "${TMPDIR:-/tmp}")
SANDBOX=$(mktemp -d "$base/g.XXXXXX")
export SANDBOX LILITH_PREFIX="$prefix" LILITH_BIN=lilith SANDBOX_OUTPUTS=1
export HOME="$SANDBOX" XDG_RUNTIME_DIR="$SANDBOX" XDG_DATA_HOME="$SANDBOX/data-empty"
unset WAYLAND_DEBUG DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET LILITH_SOCKET DBUS_SESSION_BUS_ADDRESS
cleanup() {
  "$sandbox" stop
  rm -rf -- "$SANDBOX"
}
trap cleanup EXIT
if (( ${#SANDBOX} + 28 >= 108 )); then
  echo 'TMPDIR too long for Wayland sockets' >&2
  exit 1
fi
printf 'seed=%s cases=%s\n' "$seed" "$cases"
sha256sum "$prefix/bin/lilith" "$ctl" "$binary"
"$sandbox" start
socket=$("$sandbox" run printenv LILITH_SOCKET)
[[ -S "$socket" && $(realpath -e "$socket") == "$SANDBOX"/run/* ]] || exit 1
"$sandbox" run "$ctl" animations off
"$sandbox" run timeout 55s "$binary" "$seed" "$cases"
