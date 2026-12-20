#!/usr/bin/env bash
# Cold and warm GPU memory of one shell tree, reproducibly: BOOTS fresh starts on the Intel render
# node in a disposable Lilith. Each records the shell's DRM resident memory 30 s after start (cold,
# no panel ever shown), then after panel-warmup.sh and 30 s more (warm). Same tree, same history:
# the spread inside each column is the noise; the cold→warm step is cache, not code.
#
#   scripts/lilith/test-drm-warmup.sh [SHELL_DIR] [BOOTS]
#
# Prints one line per boot and the ranges. Never touches the desktop or the discrete GPU.
set -euo pipefail
cd "$(dirname "$0")/../.."
shell=$(realpath "${1:-config/quickshell/mugen-shell}")
boots=${2:-3}
[[ $boots =~ ^[1-9]$ ]] || { echo "BOOTS must be 1-9" >&2; exit 2; }
prefix="${LILITH_PREFIX:-$HOME/.local/opt/lilith}"
binary=${MUGEN_TEST_QS:-$HOME/.local/opt/mugen-quickshell/current/bin/quickshell}
[[ -x $binary ]] || binary=/usr/bin/quickshell
node=""
for device in /dev/dri/renderD*; do
  [[ -c $device && $(cat "/sys/class/drm/${device##*/}/device/vendor" 2> /dev/null) == 0x8086 ]] && { node=$device; break; }
done
[[ -n $node ]] || { echo "no Intel render node" >&2; exit 1; }
one_boot() {
  nice -n 12 bwrap --unshare-all --die-with-parent --ro-bind / / --proc /proc --dev /dev --dev-bind "$node" "$node" \
    --tmpfs /tmp --tmpfs /run --chdir "$PWD" --clearenv \
    --setenv PATH "$prefix/bin:/usr/bin" --setenv HOME /tmp/home --setenv XDG_RUNTIME_DIR /tmp/runtime \
    --setenv LANG C.UTF-8 --setenv SANDBOX /tmp/sbx --setenv LILITH_PREFIX "$prefix" \
    --setenv WLR_RENDERER gles2 --setenv QSG_RHI_BACKEND opengl \
    --ro-bind "$binary" /usr/bin/quickshell --ro-bind "$shell" /tmp/shell bash -s <<'INNER'
set -euo pipefail
shell=/tmp/shell sb="$PWD/scripts/lilith/sandbox.sh"
mkdir -m700 "$HOME" "$XDG_RUNTIME_DIR"
mkdir -p "$SANDBOX/config/mugen-shell"
jq '.autoCloseTimer.interval = 0' "$shell/settings.default.json" > "$SANDBOX/config/mugen-shell/settings.json"
trap '"$sb" stop' EXIT
"$sb" start --shell "$shell" > /dev/null
for _ in $(seq 150); do [[ $("$sb" run qs -p "$shell" ipc call panel current 2> /dev/null | tail -n1) == normal ]] && break; sleep 0.1; done
resident() { # the shell's DRM resident memory in KiB, each client once
  local qs f
  qs=$(pgrep -xo quickshell)
  for f in /proc/"$qs"/fdinfo/*; do
    awk '/^drm-client-id:/ { c = $2 } /^drm-resident-system0:/ { v = $2; if ($3 == "MiB") v *= 1024; print c, v }' "$f" 2> /dev/null
  done | sort -u | awk '{ s += $2 } END { print s + 0 }'
}
sleep 30
cold=$(resident)
"$sb" run "$PWD/scripts/lilith/panel-warmup.sh" "$shell" 2 > /dev/null
sleep 30
echo "$cold $(resident)"
INNER
}
echo "shell DRM resident, KiB ($boots fresh starts, Intel node)"
all=()
for ((b = 1; b <= boots; b++)); do
  read -r cold warm < <(one_boot)
  echo "boot $b: cold $cold  warm $warm  step $((warm - cold))"
  all+=("$cold $warm")
done
printf '%s\n' "${all[@]}" | awk '
  NR == 1 { cmin = cmax = $1; wmin = wmax = $2 }
  { if ($1 < cmin) cmin = $1; if ($1 > cmax) cmax = $1; if ($2 < wmin) wmin = $2; if ($2 > wmax) wmax = $2 }
  END { printf "cold %d-%d (spread %d) · warm %d-%d (spread %d)\n", cmin, cmax, cmax - cmin, wmin, wmax, wmax - wmin }'
