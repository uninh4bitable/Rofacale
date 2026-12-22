#!/usr/bin/env bash
# A private compositor in its own PID, network and mount namespaces:
#   box.sh SCRIPT [ARG...]
# SCRIPT is sourced once Lilith runs, with the helpers below. It never sees the
# live session. PARASITE_* variables choose binaries, renderer and theme.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
d=$repo/local/parasite
prefix=${LILITH_PREFIX:-$HOME/.local/opt/lilith}
qs=${MUGEN_TEST_QS:-$HOME/.local/opt/mugen-quickshell/current/bin/quickshell}
[[ -x $qs ]] || qs=$(command -v quickshell)
script=$(realpath "$1")
shift
umask 077
mkdir -p "$d/out"
out=$(mktemp -d "$d/out/$(basename "$script" .sh)-${1:-run}.XXXXXX")
gpu=()
for node in /dev/dri/renderD*; do
  # Intel only: the discrete GPU stays asleep.
  if [[ $(cat "/sys/class/drm/${node##*/}/device/vendor") == 0x8086 ]]; then gpu=(--dev-bind "$node" "$node"); fi
done
exec bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev "${gpu[@]}" \
  --tmpfs /tmp --tmpfs /run --bind "$out" /tmp/results --chdir "$repo" \
  --ro-bind "${PARASITE_LILITH:-$d/build/lilith}" /tmp/opt/bin/lilith --ro-bind "$script" /tmp/inner.sh \
  --clearenv --setenv PATH "${qs%/*}:$prefix/bin:$repo/native/target/release:/usr/bin" \
  --setenv HOME /tmp/home --setenv XDG_RUNTIME_DIR /tmp/runtime --setenv LANG C.UTF-8 \
  --setenv SANDBOX /tmp/sbx --setenv LILITH_PREFIX /tmp/opt --setenv GSETTINGS_BACKEND keyfile \
  --setenv WLR_RENDERER "${PARASITE_RENDERER:-gles2}" --setenv QT_QUICK_BACKEND software --setenv QT_QPA_PLATFORM wayland \
  --setenv XCURSOR_THEME Mugen-Parasite --setenv XCURSOR_SIZE "${PARASITE_SIZE:-24}" \
  --setenv PARASITE_MODE "${PARASITE_MODE:-loop}" --setenv PARASITE_WRITER "${PARASITE_WRITER:-mugen-parasite}" \
  --setenv SANDBOX_OUTPUTS "${PARASITE_OUTPUTS:-1}" --setenv VINPUT_EXTENT "${PARASITE_EXTENT:-1920x1080}" \
  --setenv __EGL_VENDOR_LIBRARY_FILENAMES /usr/share/glvnd/egl_vendor.d/50_mesa.json \
  bash -s -- "$@" <<'INNER'
set -euo pipefail
mkdir -m700 "$HOME" "$XDG_RUNTIME_DIR"
sb=$PWD/scripts/lilith/sandbox.sh
clients=$PWD/tests/lilith/clients
res=/tmp/results
icons=$SANDBOX/data/icons
export XCURSOR_PATH="$icons:/usr/share/icons"
roles=$PWD/local/parasite/palettes/rofacale.json
"$PARASITE_WRITER" render "$icons" "$roles" "$PARASITE_MODE"
run() { "$sb" run "$@"; }
vin() { run "$clients/vinput/target/release/vinput" "$@"; }
debug() { run lilithctl debug; }
# field NAME: a value of the debug output.
field() { debug | grep -oE "(^| )$1=[^ ]*" | head -1 | cut -d= -f2; }
fail() { echo "FAIL: $*" >&2; debug >&2 || true; exit 1; }
want() { # want FIELD VALUE CONTEXT: waits up to a second
  local got i
  for i in {1..10}; do
    got=$(field "$1")
    [[ $got != "$2" ]] || return 0
    sleep 0.1
  done
  fail "$3: $1=$got, expected $2"
}
planes() { run local/parasite/planeshot "$1" "$2" "$res/$3.raw" ${4:-}; }
sprites() { python3 -I tests/parasite/pack.py shots "$res/$1.raw" "$icons/Mugen-Parasite/lilith"; }
trap 'cp "$SANDBOX"/*.log "$res"/ 2>/dev/null || true; "$sb" stop >/dev/null 2>&1 || true' EXIT
[[ -n ${NO_START:-} ]] || grep -q '^# start: manual' /tmp/inner.sh || "$sb" start >/dev/null
# shellcheck source=/dev/null
source /tmp/inner.sh "$@"
INNER
