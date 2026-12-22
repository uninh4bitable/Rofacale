#!/usr/bin/env bash
# A window at a zoom other than 1 repaints only what its client changed, and nothing stale stays
# on screen: after many small updates the picture must equal the one of a full repaint.
#   scripts/lilith/test-zoom-damage.sh PREFIX [OUTDIR]
set -euo pipefail
PREFIX=$(realpath "${1:?prefix with bin/lilith}")
OUT=${2:-$(mktemp -d "${TMPDIR:-/tmp}/lilith-zoom-damage.XXXXXX")}
REPO=$(cd "$(dirname "$0")/../.." && pwd)
mkdir -p "$OUT"
export SANDBOX="$OUT/sbx" LILITH_PREFIX="$PREFIX"
cd "$REPO"
R() { scripts/lilith/sandbox.sh run "$@"; }
trap 'scripts/lilith/sandbox.sh stop > /dev/null 2>&1 || true' EXIT
scripts/lilith/sandbox.sh start > /dev/null
[[ "$(R printenv LILITH_SOCKET)" == "$SANDBOX"/* ]] || { echo "not in the sandbox" >&2; exit 1; }
# Coloured characters at places from a fixed seed, then still.
cat > "$OUT/draw.sh" <<'D'
RANDOM=7; printf '\033[?25l'
while [[ ! -e $1.go ]]; do sleep 0.05; done
for ((i = 0; i < 250; i++)); do
  printf '\033[%d;%dH\033[3%d;4%dm%x' $((RANDOM % 24 + 1)) $((RANDOM % 80 + 1)) $((RANDOM % 8)) $((RANDOM % 8)) $((RANDOM % 16)); sleep 0.004
done
touch "$1.done"; sleep 600
D
failed=0
for zoom in 0.37 0.6 0.8 1 1.3 2.1; do
  rm -f "$OUT"/draw.go "$OUT"/draw.done
  R foot bash "$OUT/draw.sh" "$OUT/draw" > /dev/null 2>&1 &
  client=$!
  sleep 0.9
  R lilithctl camera-goto 13.4 -7.7 "$zoom" > /dev/null
  sleep 1.3
  touch "$OUT/draw.go"
  for _ in $(seq 80); do [[ -e $OUT/draw.done ]] && break; sleep 0.1; done
  sleep 0.4
  scripts/lilith/sandbox.sh shot "$OUT/partial-$zoom.png"
  # Away and back: every pixel is drawn again. GPU rounding may differ by one level of 255.
  R lilithctl camera-goto 9000 9000 "$zoom" > /dev/null; sleep 1.2
  R lilithctl camera-goto 13.4 -7.7 "$zoom" > /dev/null; sleep 1.2
  scripts/lilith/sandbox.sh shot "$OUT/full-$zoom.png"
  differ=$(magick compare -fuzz 0.5% -metric AE "$OUT/partial-$zoom.png" "$OUT/full-$zoom.png" null: 2>&1 | awk '{print $1}' || true)
  if [[ $differ == 0 ]]; then echo "PASS zoom $zoom"; else echo "FAIL zoom $zoom: $differ pixels"; failed=1; fi
  kill "$client" 2> /dev/null || true
  sleep 0.6
done
exit "$failed"
