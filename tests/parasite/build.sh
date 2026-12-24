#!/usr/bin/env bash
# Replay the pinned tree and every patch in ignored storage. No fetch or install.
set -euo pipefail
cd "$(dirname "$0")/../.."
source upstream.env
prefix=${LILITH_PREFIX:-$HOME/.local/opt/lilith}
src=${LILITH_SRC:-$HOME/.local/src/lilith-stack}/lilith-upstream
mkdir -p local/parasite
work=$(mktemp -d "$PWD/local/parasite/build.XXXXXXXX")
git -C "$src" archive "$LILITH_COMMIT" | tar -xf - -C "$work"
for patchfile in compositor/lilith/patches/*.patch; do
  patch -s -d "$work" -p1 --forward < "$patchfile"
done
cp compositor/lilith/config.h "$work/config.h"
cp compositor/lilith/config/*.h "$work/config/"
cargo build --release --locked --quiet --manifest-path native/Cargo.toml -p lilith-parts
cp "${CARGO_TARGET_DIR:-native/target}/release/liblilith_parts.a" native/real-wall/include/real_wall.h \
  native/spatial/include/spatial.h "$work/"
PKG_CONFIG_PATH="$prefix/lib/pkgconfig" nice -n 15 make -C "$work" -j2 PREFIX="$prefix" CFLAGS='-O2 -pipe' \
  LDFLAGS="-Wl,-rpath,$prefix/lib" > "$work/build.log" 2>&1 || { tail -30 "$work/build.log"; exit 1; }
mkdir -p local/parasite/build
install -m755 "$work/lilith" local/parasite/build/lilith

# The capture client of box.sh and the engine's own test.
protocols=$(pkg-config --variable=pkgdatadir wayland-protocols)/staging
glue=$PWD/local/parasite/planeshot.d
mkdir -p "$glue"
for spec in source:ext-image-capture-source capture:ext-image-copy-capture top:ext-foreign-toplevel-list; do
  xml=$protocols/${spec#*:}/${spec#*:}-v1.xml
  wayland-scanner client-header "$xml" "$glue/${spec%%:*}.h"
  wayland-scanner private-code "$xml" "$glue/${spec%%:*}.c"
done
cc -O1 -D_GNU_SOURCE -I"$glue" tests/parasite/planeshot.c "$glue"/{source,capture,top}.c -lwayland-client -o local/parasite/planeshot
cc -O2 -Wall -Wextra -Wconversion -I"$work/src" tests/parasite/flesh.c -lm -o local/parasite/flesh

if [[ ${1:-} == mixed ]]; then
  # A 144 Hz panel beside a 2x output, only for tests/parasite/outputs.sh.
  sed -i '/{ "HEADLESS",/c\  { "HEADLESS-1", 1, WL_OUTPUT_TRANSFORM_NORMAL, 0, 0, 1920, 1080, 144.0f, -1, 0 },\n  { "HEADLESS-2", 2, WL_OUTPUT_TRANSFORM_NORMAL, 1920, 0, 3840, 2160, 60.0f, -1, 0 },' "$work/config.h"
  PKG_CONFIG_PATH="$prefix/lib/pkgconfig" nice -n 15 make -C "$work" -j2 PREFIX="$prefix" CFLAGS='-O2 -pipe' \
    LDFLAGS="-Wl,-rpath,$prefix/lib" >> "$work/build.log" 2>&1
  install -m755 "$work/lilith" local/parasite/build/lilith-mixed
fi
