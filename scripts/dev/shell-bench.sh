#!/usr/bin/env bash
# Resource sample of the running Mugen Shell processes over a time window, for before/after
# comparisons. Read-only: it never touches the shell, only /proc.
#
#   scripts/dev/shell-bench.sh [-d SECONDS] [-l LABEL] [-c] [-- COMMAND...]
#
#   -d  window length (default 60)        -l  label printed on every row
#   -c  also poll child processes every 50 ms and list the ones seen (adds sampler load)
#   COMMAND runs at the start of the window (a scenario driver); the window still lasts -d.
#
# Per process: CPU % of one core, context switches per second over all threads (a proxy for
# wakeups), threads, RSS / PSS at the end, and — from the i915 fdinfo, per DRM client — GPU
# render-engine busy % and GPU memory. Children reaped by the process are reported as child CPU.
# Limits: GPU numbers exist only for i915 clients; nvidia clients show "-".
set -euo pipefail

dur=60 label=- poll_children=0
while getopts 'd:l:c' opt; do
  case "$opt" in
    d) dur=$OPTARG ;;
    l) label=$OPTARG ;;
    c) poll_children=1 ;;
    *) exit 2 ;;
  esac
done
shift $((OPTIND - 1))
[[ "${1:-}" == -- ]] && shift

hz=$(getconf CLK_TCK)

# Processes: every quickshell instance, the display daemon, and Hyprland for context.
mapfile -t pids < <({ pgrep -x quickshell; pgrep -x mugen-display; pgrep -x Hyprland; } 2> /dev/null | sort -un)
((${#pids[@]})) || { echo "no shell processes" >&2; exit 1; }

name_of() {
  local cmd
  cmd=$(tr '\0' ' ' < "/proc/$1/cmdline" 2> /dev/null) || return 1
  case "$cmd" in
    *"-c mugen-shell"*) echo shell ;;
    *-p*/*.qml*) basename -- "$(grep -oE '[^ ]+\.qml' <<< "$cmd")" .qml ;;
    *) cat "/proc/$1/comm" ;;
  esac
}

cpu_ticks() { awk '{print $14 + $15, $16 + $17}' "/proc/$1/stat" 2> /dev/null || echo "0 0"; }

ctx_switches() {
  local s=0 v
  for t in /proc/"$1"/task/*/status; do
    v=$(awk '/^voluntary_ctxt_switches/ {a=$2} /^nonvoluntary_ctxt_switches/ {b=$2} END {print a + b}' "$t" 2> /dev/null) || continue
    s=$((s + ${v:-0}))
  done
  echo "$s"
}

# Sum of render-engine ns and GPU memory (KiB) over the distinct i915 clients of a process.
gpu_stat() {
  local fd
  for fd in /proc/"$1"/fdinfo/*; do
    grep -q '^drm-driver:[[:space:]]*i915' "$fd" 2> /dev/null && cat "$fd"
  done | awk '
    /^drm-client-id:/ { id = $2 }
    /^drm-engine-render:/ { if (!(id in ns)) ns[id] = $2 }
    /^drm-total-system0:/ { if (!(id in mem)) mem[id] = $2 }
    END { n = 0; m = 0; c = 0; for (k in ns) { n += ns[k]; c++ } for (k in mem) m += mem[k]
          if (c) printf "%d %d\n", n, m; else print "- -" }'
}

declare -A c0 cc0 x0 g0
for p in "${pids[@]}"; do
  read -r c cc < <(cpu_ticks "$p"); c0[$p]=$c cc0[$p]=$cc
  x0[$p]=$(ctx_switches "$p")
  read -r g _ < <(gpu_stat "$p"); g0[$p]=$g
done
last_pid0=$(awk '{print $5}' /proc/loadavg)
t0=$(date +%s%N)

declare -A seen=()
if (($#)); then "$@" > /dev/null 2>&1 & fi
end=$((t0 + dur * 1000000000))
if ((poll_children)); then
  shell=$(systemctl --user show -p MainPID --value mugen-shell 2> /dev/null || true)
  while (($(date +%s%N) < end)); do
    for p in "${pids[@]}"; do
      while read -r -d ' ' k; do
        [[ -n "${seen[$k]:-}" ]] && continue
        # A short-lived child can exit between the listing and this read.
        cmd=$({ tr '\0' ' ' < /proc/"$k"/cmdline; } 2> /dev/null | cut -c1-90) || continue
        [[ -n "$cmd" ]] && seen[$k]="$(name_of "$p" 2> /dev/null || echo '?') <- $cmd"
      done < <(cat /proc/"$p"/task/*/children 2> /dev/null)
    done
    sleep 0.05
  done
  : "$shell"
else
  sleep "$dur"
fi
wait 2> /dev/null || true
t1=$(date +%s%N)
secs=$(awk -v a="$t0" -v b="$t1" 'BEGIN {printf "%.3f", (b - a) / 1e9}')
forks=$(($(awk '{print $5}' /proc/loadavg) - last_pid0))

printf '# label=%s window=%ss system-wide-new-pids=%s\n' "$label" "$secs" "$forks"
printf '%-14s %7s %9s %8s %8s %4s %9s %9s %8s %9s\n' process pid cpu% child_cpu% ctxsw/s thr rss_MiB pss_MiB gpu% gpumem_MiB
for p in "${pids[@]}"; do
  [[ -d /proc/$p ]] || continue
  read -r c cc < <(cpu_ticks "$p")
  x=$(ctx_switches "$p")
  read -r g gm < <(gpu_stat "$p")
  read -r rss pss < <(awk '/^Rss:/ {r=$2} /^Pss:/ {p=$2} END {print r, p}' "/proc/$p/smaps_rollup")
  thr=$(awk '/^Threads:/ {print $2}' "/proc/$p/status")
  awk -v n="$(name_of "$p")" -v p="$p" -v c="$((c - c0[$p]))" -v cc="$((cc - cc0[$p]))" -v hz="$hz" \
      -v x="$((x - x0[$p]))" -v thr="$thr" -v rss="$rss" -v pss="$pss" -v s="$secs" \
      -v g="$g" -v g0="${g0[$p]}" -v gm="$gm" 'BEGIN {
    gp = (g == "-" || g0 == "-") ? "-" : sprintf("%.3f", (g - g0) / (s * 1e9) * 100)
    gmm = (gm == "-") ? "-" : sprintf("%.1f", gm / 1024)
    printf "%-14s %7s %9.3f %8.3f %8.1f %4d %9.1f %9.1f %8s %9s\n", n, p, c / hz / s * 100,
      cc / hz / s * 100, x / s, thr, rss / 1024, pss / 1024, gp, gmm }'
done
if ((poll_children)); then
  echo "# children seen: ${#seen[@]}"
  for k in "${!seen[@]}"; do printf '  %s\n' "${seen[$k]}"; done | sort | uniq -c | sort -rn
fi
