#!/usr/bin/env bash
# Build the Lilith session stack into a user prefix, without root (docs/LILITH.md).
#   scripts/lilith/build.sh deps      wlroots 0.19 + compositor/wlroots/patches, tllist, fcft, foot
#                                     (pinned in upstream.env)
#   scripts/lilith/build.sh wlroots   only wlroots, when its patches change; then lilith
#   scripts/lilith/build.sh lilith    upstream lilith + compositor/lilith/patches + our config
#   scripts/lilith/build.sh fonts     Gallant Raster Term (BSD-2) into ~/.local/share/fonts
#   scripts/lilith/build.sh all       deps, lilith and fonts
#   scripts/lilith/build.sh rollback  put the previous lilith back, with the wlroots it was built for
# The prefix is private to this session: binaries carry an rpath to it, nothing touches /usr.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PREFIX="${LILITH_PREFIX:-$HOME/.local/opt/lilith}"
SRC="${LILITH_SRC:-$HOME/.local/src/lilith-stack}"
JOBS="${JOBS:-$(nproc)}"
# shellcheck source=../../upstream.env
source "$REPO/upstream.env"

export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig:$PREFIX/share/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
# Release builds tuned for the build host only through -O2; -march=native would tie the
# binaries to this CPU, which is fine here but not worth surprising a second machine.
export CFLAGS="${CFLAGS:--O2 -pipe}"
export LDFLAGS="-Wl,-rpath,$PREFIX/lib${LDFLAGS:+ $LDFLAGS}"

# lilith and this library are kept and restored as a pair.
WLR_LIB="$PREFIX/lib/libwlroots-0.19.so"

log() { printf '\033[1;31m::\033[0m %s\n' "$*"; }

# fetch <name> <url> <ref>: shallow checkout of a tag or commit into $SRC/<name>.
fetch() {
  local name=$1 url=$2 ref=$3 dir="$SRC/$1"
  if [[ ! -d "$dir/.git" ]]; then
    mkdir -p "$SRC"
    git init -q "$dir"
    git -C "$dir" remote add origin "$url"
  fi
  if [[ "$(git -C "$dir" rev-parse -q --verify 'HEAD^{commit}' 2> /dev/null)" != "$(git -C "$dir" rev-parse -q --verify "$ref^{commit}" 2> /dev/null || echo none)" ]]; then
    git -C "$dir" fetch -q --depth 1 origin "$ref" 2> /dev/null \
      || git -C "$dir" fetch -q --depth 1 origin "refs/tags/$ref:refs/tags/$ref"
    git -C "$dir" checkout -q --detach FETCH_HEAD 2> /dev/null || git -C "$dir" checkout -q --detach "$ref"
  fi
}

# meson_install <name> [meson options...]
# patch_dep <name>: $SRC/<name> with compositor/<name>/patches applied. A later patch may change the
# context of an earlier one, so those already there are found from the last to the first.
patch_dep() {
  local dir="$SRC/$1" i done=0
  local -a series
  mapfile -d '' -t series < <(find "$REPO/compositor/$1/patches" -name '*.patch' -print0 2> /dev/null | sort -z)
  for ((i = ${#series[@]}; i > 0; i--)); do
    if git -C "$dir" apply --reverse --check "${series[i - 1]}" 2> /dev/null; then done=$i; break; fi
  done
  for ((i = done; i < ${#series[@]}; i++)); do git -C "$dir" apply "${series[i]}"; done
}

meson_install() {
  local name=$1
  shift
  local dir="$SRC/$name"
  if [[ ! -f "$dir/build/build.ninja" ]]; then
    meson setup "$dir/build" "$dir" --prefix "$PREFIX" --libdir lib --buildtype release \
      --wrap-mode nodownload "$@" > "$SRC/$name.setup.log"
  else
    meson configure "$dir/build" "$@" > "$SRC/$name.setup.log"
  fi
  ninja -C "$dir/build" -j "$JOBS" > "$SRC/$name.build.log"
  ninja -C "$dir/build" install > "$SRC/$name.install.log"
}

build_wlroots() {
  log "wlroots $WLROOTS_TAG"
  fetch wlroots "$WLROOTS_URL" "$WLROOTS_TAG"
  patch_dep wlroots
  # Our patches change its ABI. Until lilith is rebuilt, the installed one needs the library of now.
  if [[ -x "$PREFIX/bin/lilith" && -f "$WLR_LIB" && ! -f "$WLR_LIB.inuse" ]]; then
    cp -f "$WLR_LIB" "$WLR_LIB.new"
    mv -f "$WLR_LIB.new" "$WLR_LIB.inuse"
  fi
  # DRM + libinput for the real session, headless + wayland for tests; no X11 backend. No -Werror:
  # a newer libinput adds enum values this release does not handle.
  meson_install wlroots -Dwerror=false -Dexamples=false -Dbackends=drm,libinput -Drenderers=gles2,vulkan \
    -Dallocators=gbm -Dxwayland=enabled -Dsession=enabled -Dcolor-management=enabled
}

build_deps() {
  build_wlroots
  log "tllist $TLLIST_TAG"
  fetch tllist "$TLLIST_URL" "$TLLIST_TAG"
  meson_install tllist
  log "fcft $FCFT_TAG"
  fetch fcft "$FCFT_URL" "$FCFT_TAG"
  # utf8proc is not installed: no grapheme/run shaping; the bar and foot need plain glyphs only.
  meson_install fcft -Ddocs=disabled -Dgrapheme-shaping=disabled -Drun-shaping=disabled
  log "foot $FOOT_TAG"
  fetch foot "$FOOT_URL" "$FOOT_TAG"
  # foot exports TERMINFO pointing at its own entry, so no system terminfo is needed.
  meson_install foot -Ddocs=disabled -Dgrapheme-clustering=disabled -Dtests=false \
    -Dthemes=false -Dutmp-backend=none -Dterminfo=enabled \
    -Dcustom-terminfo-install-location=share/foot/terminfo \
    -Dsystemd-units-dir="$PREFIX/lib/systemd/user"
}

build_lilith() {
  log "lilith ${LILITH_COMMIT:0:7} + $(find "$REPO/compositor/lilith/patches" -name '*.patch' | wc -l) patches"
  fetch lilith-upstream "$LILITH_URL" "$LILITH_COMMIT"
  local work="$SRC/lilith-build"
  rm -rf "$work"
  git -C "$SRC/lilith-upstream" worktree prune
  cp -a "$SRC/lilith-upstream" "$work"
  rm -rf "$work/.git"
  local p
  while IFS= read -r -d '' p; do
    patch -d "$work" -p1 --quiet --forward < "$p"
  done < <(find "$REPO/compositor/lilith/patches" -name '*.patch' -print0 | sort -z)
  cp "$REPO/compositor/lilith/config.h" "$work/config.h"
  cp "$REPO/compositor/lilith/config/"*.h "$work/config/"
  # Real Wall (patch 0045) and Chronos (0048) are Rust libraries linked into the compositor as
  # one archive: no extra process, one copy of std.
  local rust="${CARGO_TARGET_DIR:-$REPO/native/target}/release"
  cargo build --release --locked --quiet --manifest-path "$REPO/native/Cargo.toml" -p lilith-parts
  cp "$rust/liblilith_parts.a" "$REPO/native/real-wall/include/real_wall.h" \
    "$REPO/native/black-hole/include/black_hole.h" \
    "$REPO/native/spatial/include/spatial.h" "$REPO/native/limb/include/limb.h" "$work/"
  make -C "$work" -j "$JOBS" PREFIX="$PREFIX" CFLAGS="$CFLAGS" LDFLAGS="$LDFLAGS" > "$SRC/lilith.build.log" 2>&1 \
    || { tail -40 "$SRC/lilith.build.log" >&2; exit 1; }
  mkdir -p "$PREFIX/bin"
  if [[ -x "$PREFIX/bin/lilith" ]] && ! cmp -s "$work/lilith" "$PREFIX/bin/lilith"; then
    # Complete copies, then renames. Stopped anywhere in between, rollback still finds a matching pair.
    if [[ ! -f "$WLR_LIB.inuse" ]]; then
      cp -f "$WLR_LIB" "$WLR_LIB.new"
      mv -f "$WLR_LIB.new" "$WLR_LIB.inuse"
    fi
    cp -f "$PREFIX/bin/lilith" "$PREFIX/bin/lilith.new"
    mv -f "$PREFIX/bin/lilith.new" "$PREFIX/bin/lilith.prev"
    mv -f "$WLR_LIB.inuse" "$WLR_LIB.prev"
  fi
  install -m 755 "$work/lilith" "$PREFIX/bin/lilith.new"
  mv -f "$PREFIX/bin/lilith.new" "$PREFIX/bin/lilith"
  rm -f "$WLR_LIB.inuse"
  log "installed $PREFIX/bin/lilith"
}

# The rice's typeface. Fetched at the pinned commit rather than vendored: one binary less in
# the repo, and its licence travels with it.
install_fonts() {
  log "Gallant Raster Term ${GALLANT_COMMIT:0:7}"
  fetch gallant "$GALLANT_URL" "$GALLANT_COMMIT"
  local dest="${XDG_DATA_HOME:-$HOME/.local/share}/fonts/gallant"
  mkdir -p "$dest"
  install -m 644 "$SRC/gallant/gallant.ttf" "$dest/GallantRasterTerm.ttf"
  install -m 644 "$SRC/gallant/LICENSE" "$dest/LICENSE"
  fc-cache -f "$dest" > /dev/null
  fc-list : family | grep -qx 'Gallant Raster Term' && log "font registered"
}

case "${1:-all}" in
  deps) build_deps ;;
  wlroots) build_wlroots ;;
  lilith) build_lilith ;;
  fonts) install_fonts ;;
  # Not one && chain: errexit is off inside a function that is part of one.
  all)
    build_deps
    build_lilith
    install_fonts
    ;;
  rollback)
    # New files first, then the renames, which no signal may part: a running session keeps the files it
    # has open, but the next one needs both of the same build.
    if [[ -f "$WLR_LIB.inuse" ]]; then
      # wlroots was rebuilt and lilith was not: the installed lilith only misses its library.
      mv -f "$WLR_LIB.inuse" "$WLR_LIB"
      log "restored the wlroots of the installed lilith"
      exit 0
    fi
    [[ -x "$PREFIX/bin/lilith.prev" ]] || { echo "no previous lilith binary" >&2; exit 1; }
    [[ -f "$WLR_LIB.prev" ]] || { echo "no previous wlroots to go with it" >&2; exit 1; }
    cp -f "$WLR_LIB.prev" "$WLR_LIB.new"
    cp -f "$PREFIX/bin/lilith.prev" "$PREFIX/bin/lilith.new"
    sync -f "$PREFIX"
    trap '' INT TERM HUP
    mv -f "$WLR_LIB.new" "$WLR_LIB"
    mv -f "$PREFIX/bin/lilith.new" "$PREFIX/bin/lilith"
    log "restored previous lilith and its wlroots; log in again"
    ;;
  *)
    echo "usage: $0 deps|wlroots|lilith|fonts|all|rollback" >&2
    exit 2
    ;;
esac
