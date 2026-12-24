#!/usr/bin/env bash
# Every check of Birthday Parasite against private compositors, in parallel.
#   tests/parasite/build.sh mixed && tests/parasite/run.sh
set -uo pipefail
cd "$(dirname "$0")/../.."
d=$PWD/local/parasite
log=$d/log
box=tests/parasite/box.sh
mkdir -p "$log"
rm -f "$log"/*.log
start() { # NAME COMMAND...
  local name=$1
  shift
  { nice -n 15 timeout 170 "$@"; echo "exit $?"; } >"$log/$name.log" 2>&1 &
}
art() {
  local tmp
  tmp=$(mktemp -d)
  native/target/release/birthday-parasite render "$tmp" "$d/palettes/rofacale.json" loop &&
    python3 -I tests/parasite/pack.py check "$tmp/Birthday-Parasite/lilith" &&
    "$d/flesh" "$tmp/Birthday-Parasite/lilith/pack" check
  local code=$?
  rm -rf "$tmp"
  return $code
}
export d
export -f art
start idle "$box" tests/parasite/idle.sh
start art bash -c art
start install tests/parasite/install.sh
start motion "$box" tests/parasite/motion.sh gles2
wait -n
PARASITE_RENDERER=pixman start pixman "$box" tests/parasite/motion.sh pixman
for client in swap qt gtk xwayland grips lock; do
  # Three compositors at once at most, the idle one aside.
  while (($(jobs -rp | wc -l) > 3)); do wait -n; done
  start "$client" "$box" tests/parasite/clients.sh "$client"
done
while (($(jobs -rp | wc -l) > 2)); do wait -n; done
start shell "$box" tests/parasite/shell.sh
if [[ -x $d/build/lilith-mixed ]]; then
  PARASITE_LILITH=$d/build/lilith-mixed PARASITE_OUTPUTS=2 PARASITE_EXTENT=3840x1080 \
    start outputs "$box" tests/parasite/outputs.sh
fi
wait
failed=0
for f in "$log"/*.log; do
  if [[ $(tail -1 "$f") == 'exit 0' ]]; then
    printf 'ok    %-9s %s\n' "$(basename "$f" .log)" "$(tail -2 "$f" | head -1)"
  else
    printf 'FAIL  %s\n' "$f"
    failed=1
  fi
done
exit $failed
