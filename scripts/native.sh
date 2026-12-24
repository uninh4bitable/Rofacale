#!/usr/bin/env bash
# Build, check and install the native (Rust) Birthday components under native/.
#   scripts/native.sh check     fmt --check, clippy -D warnings, unit tests
#   scripts/native.sh build     release build (Cargo.lock pinned)
#   scripts/native.sh install [NAME...]
#                               build, then install changed binaries (all, or only NAME) into
#                               ~/.local/bin and restart their user units if running; the old
#                               binary is kept as <name>.prev for rollback
#   scripts/native.sh rollback  put <name>.prev back and restart
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MANIFEST="$REPO/native/Cargo.toml"
BIN_DIR="${XDG_BIN_HOME:-$HOME/.local/bin}"
# binary  user unit restarted after an update
BINARIES=("birthday-shell:birthday.service" "birthday-display:birthday-display.service" "lilithctl:" "birthday-idle:birthday-idle.service" "birthday-caffeine:" "birthday-audio:" "birthdayctl:" "birthday-parasite:")

need_cargo() {
  command -v cargo > /dev/null || { echo "cargo not found (pacman -S rust)" >&2; exit 1; }
}

restart_unit() {
  local unit=$1
  [[ -z "$unit" || -n "${DOTFILES_TEST:-}" || -n "${BIRTHDAY_NO_RESTART:-}" ]] && return 0
  if systemctl --user is-active --quiet "$unit" 2> /dev/null; then
    systemctl --user restart "$unit" && echo "  restarted $unit"
  fi
}

case "${1:-}" in
  check)
    need_cargo
    cargo fmt --manifest-path "$MANIFEST" --all --check
    cargo clippy --manifest-path "$MANIFEST" --locked --all-targets --quiet -- -D warnings
    cargo test --manifest-path "$MANIFEST" --locked --quiet
    ;;
  build)
    need_cargo
    cargo build --manifest-path "$MANIFEST" --locked --release --quiet
    ;;
  install)
    need_cargo
    cargo build --manifest-path "$MANIFEST" --locked --release --quiet
    mkdir -p "$BIN_DIR"
    for entry in "${BINARIES[@]}"; do
      name=${entry%%:*} unit=${entry#*:}
      [[ $# -eq 1 || " ${*:2} " == *" $name "* ]] || continue
      src="$REPO/native/target/release/$name" dst="$BIN_DIR/$name"
      if cmp -s "$src" "$dst"; then
        echo "  $name unchanged"
        continue
      fi
      [[ -f "$dst" ]] && cp -p "$dst" "$dst.prev"
      # Same filesystem, then rename: a running unit keeps its old inode until restarted.
      tmp=$(mktemp "$dst.XXXXXX")
      install -m 0755 "$src" "$tmp"
      mv -f "$tmp" "$dst"
      echo "  installed $dst"
      restart_unit "$unit"
    done
    ;;
  rollback)
    for entry in "${BINARIES[@]}"; do
      name=${entry%%:*} unit=${entry#*:}
      dst="$BIN_DIR/$name"
      [[ -f "$dst.prev" ]] || { echo "  no previous $name"; continue; }
      mv -f "$dst.prev" "$dst"
      echo "  restored previous $name"
      restart_unit "$unit"
    done
    ;;
  *)
    echo "usage: $0 check|build|install [NAME...]|rollback" >&2
    exit 2
    ;;
esac
