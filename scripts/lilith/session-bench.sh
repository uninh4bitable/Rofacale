#!/usr/bin/env bash
# Whole-session resource sample, run inside the session being measured (Hyprland or Lilith)
# with the same apps open, for the comparison in docs/LILITH.md. Read-only: /proc and /sys,
# plus nvidia-smi only while the NVIDIA GPU is already awake (querying it would wake it).
#
#   scripts/lilith/session-bench.sh [-d SECONDS] [-l LABEL] [-o FILE.json] [-r PID]
#
# -r limits the sample to PID and its descendants, e.g. the headless sandbox's compositor
# (scripts/lilith/sandbox.sh) while the real desktop keeps running beside it. A process tree,
# not a session id: quickshell starts a session of its own.
#
# Session processes: the compositor, Xwayland, every quickshell, and the desktop daemons
# (mugen-display, mugen-ai, awww, mpvpaper, idle and polkit agents, portals). Per process:
# CPU % of one core over the window and RSS/PSS at the end. System: CPU busy %, memory in
# use, Intel GPU idle residency (RC6, higher is better), NVIDIA runtime state and power,
# battery drain when discharging.
set -euo pipefail

dur=60 label=- out="" root=""
while getopts 'd:l:o:r:' opt; do
  case "$opt" in
    d) dur=$OPTARG ;;
    l) label=$OPTARG ;;
    o) out=$OPTARG ;;
    r) root=$OPTARG ;;
    *) exit 2 ;;
  esac
done

hz=$(getconf CLK_TCK)
names='^(Hyprland|lilith|Xwayland|quickshell|qs|mugen-display|mugen-ai|awww-daemon|swww-daemon|mpvpaper|hypridle|swayidle|hyprpolkitagent|polkit-gnome-au|xdg-desktop-por|cliphist|wl-paste)$'

declare -A inside=()
if [[ -n "$root" ]]; then
  # Breadth-first over the parent links; ps gives them in one consistent snapshot.
  declare -A kids=()
  while read -r pid ppid; do kids[$ppid]+=" $pid"; done < <(ps -eo pid=,ppid=)
  queue=("$root")
  while ((${#queue[@]})); do
    cur=${queue[0]} queue=("${queue[@]:1}")
    inside[$cur]=1
    for k in ${kids[$cur]:-}; do queue+=("$k"); done
  done
fi

mapfile -t pids < <(for p in /proc/[0-9]*; do
  c=$(cat "$p/comm" 2> /dev/null) || continue
  [[ "$c" =~ $names ]] || continue
  [[ -z "$root" || -n "${inside[${p#/proc/}]:-}" ]] || continue
  echo "${p#/proc/}"
done)
((${#pids[@]})) || { echo "no session processes found" >&2; exit 1; }

cpu_ticks() { awk '{print $14 + $15}' "/proc/$1/stat" 2> /dev/null || echo 0; }
sys_ticks() { awk '/^cpu /{idle=$5+$6; tot=0; for (i=2;i<=NF;i++) tot+=$i; print tot, idle}' /proc/stat; }

intel_card=""
for c in /sys/class/drm/card[0-9]; do
  [[ "$(cat "$c/device/vendor" 2> /dev/null)" == 0x8086 ]] && intel_card=$c
done
nvidia_dev=""
for c in /sys/class/drm/card[0-9]; do
  [[ "$(cat "$c/device/vendor" 2> /dev/null)" == 0x10de ]] && nvidia_dev=$(realpath "$c/device")
done
rc6() { [[ -n "$intel_card" ]] && cat "$intel_card/gt/gt0/rc6_residency_ms" 2> /dev/null || echo 0; }
nv_state() { [[ -n "$nvidia_dev" ]] && cat "$nvidia_dev/power/runtime_status" 2> /dev/null || echo none; }
bat() { cat /sys/class/power_supply/BAT*/"$1" 2> /dev/null | head -1; }

declare -A t0
for p in "${pids[@]}"; do t0[$p]=$(cpu_ticks "$p"); done
read -r s_tot0 s_idle0 < <(sys_ticks)
rc0=$(rc6)
nv_awake=0 nv_samples=0 nv_power=0 bat_samples=0 bat_power=0
start=$(date +%s.%N)

for ((i = 0; i < dur; i++)); do
  sleep 1
  nv_samples=$((nv_samples + 1))
  if [[ "$(nv_state)" == active ]]; then
    nv_awake=$((nv_awake + 1))
    w=$(nvidia-smi --query-gpu=power.draw --format=csv,noheader,nounits 2> /dev/null | head -1 | tr -dc '0-9.')
    [[ -n "$w" ]] && nv_power=$(awk -v a="$nv_power" -v b="$w" 'BEGIN{print a+b}')
  fi
  if [[ "$(bat status)" == Discharging ]]; then
    uw=$(bat power_now)
    [[ -n "$uw" ]] && { bat_samples=$((bat_samples + 1)); bat_power=$(awk -v a="$bat_power" -v b="$uw" 'BEGIN{print a+b/1e6}'); }
  fi
done

elapsed=$(awk -v s="$start" -v e="$(date +%s.%N)" 'BEGIN{print e-s}')
read -r s_tot1 s_idle1 < <(sys_ticks)
rc1=$(rc6)
compositor=""
for p in "${pids[@]}"; do
  c=$(cat "/proc/$p/comm" 2> /dev/null) || continue
  [[ "$c" == Hyprland || "$c" == lilith ]] && compositor=$c
done

rows="" tot_cpu=0 tot_rss=0 tot_pss=0
for p in "${pids[@]}"; do
  [[ -r "/proc/$p/stat" ]] || continue
  c=$(cat "/proc/$p/comm")
  cmd=$(tr '\0' ' ' < "/proc/$p/cmdline" | cut -c1-80)
  # Named by config (-c NAME), entry file (x.qml) or config directory (-p DIR, as the sandbox runs it).
  [[ "$c" == quickshell || "$c" == qs ]] &&
    c="quickshell:$(sed -nE 's/.*-c ([^ ]+).*/\1/p; t; s/.*\/([^ /]+)\.qml.*/\1/p; t; s/.*-p ([^ ]+).*/\1/p' <<< "$cmd" | sed 's/.*\///' | head -1)"
  cpu=$(awk -v a="${t0[$p]}" -v b="$(cpu_ticks "$p")" -v hz="$hz" -v t="$elapsed" 'BEGIN{printf "%.2f", (b-a)/hz/t*100}')
  read -r rss pss < <(awk '/^Rss:/{r=$2} /^Pss:/{p=$2} END{print r+0, p+0}' "/proc/$p/smaps_rollup" 2> /dev/null || echo "0 0")
  rows+="$(printf '%s\t%s\t%s\t%s\n' "$c" "$cpu" "$((rss / 1024))" "$((pss / 1024))")"$'\n'
  tot_cpu=$(awk -v a="$tot_cpu" -v b="$cpu" 'BEGIN{print a+b}')
  tot_rss=$((tot_rss + rss / 1024)) tot_pss=$((tot_pss + pss / 1024))
done

sys_busy=$(awk -v t0="$s_tot0" -v i0="$s_idle0" -v t1="$s_tot1" -v i1="$s_idle1" 'BEGIN{printf "%.2f", (1-(i1-i0)/(t1-t0))*100}')
mem_used=$(awk '/^MemTotal:/{t=$2} /^MemAvailable:/{a=$2} END{print int((t-a)/1024)}' /proc/meminfo)
rc6_pct=$(awk -v a="$rc0" -v b="$rc1" -v t="$elapsed" 'BEGIN{printf "%.1f", (b-a)/(t*10)}')
nv_awake_pct=$(awk -v a="$nv_awake" -v n="$nv_samples" 'BEGIN{printf "%.0f", n ? a/n*100 : 0}')
nv_w=$(awk -v p="$nv_power" -v a="$nv_awake" -v n="$nv_samples" 'BEGIN{printf "%.2f", n ? p/n : 0}')
bat_w=$(awk -v p="$bat_power" -v n="$bat_samples" 'BEGIN{printf "%.2f", n ? p/n : 0}')

printf '%-34s %8s %8s %8s\n' "process ($label, ${compositor:-?}, ${dur}s)" "CPU%" "RSS MiB" "PSS MiB"
printf '%s' "$rows" | sort -t$'\t' -k2 -rn | awk -F'\t' '{printf "%-34s %8s %8s %8s\n", $1, $2, $3, $4}'
printf '%-34s %8s %8s %8s\n' "session total" "$tot_cpu" "$tot_rss" "$tot_pss"
echo "system: CPU busy ${sys_busy}% | memory used ${mem_used} MiB | Intel GPU idle (RC6) ${rc6_pct}% | NVIDIA awake ${nv_awake_pct}% of samples, avg ${nv_w} W | battery $( [[ $bat_samples -gt 0 ]] && echo "${bat_w} W" || echo "on AC")"

if [[ -n "$out" ]]; then
  printf '%s' "$rows" | jq -R -s --arg label "$label" --arg comp "${compositor:-}" --argjson dur "$dur" \
    --argjson busy "$sys_busy" --argjson mem "$mem_used" --argjson rc6 "$rc6_pct" \
    --argjson nvawake "$nv_awake_pct" --argjson nvw "$nv_w" --argjson batw "$bat_w" \
    --argjson tcpu "$tot_cpu" --argjson trss "$tot_rss" --argjson tpss "$tot_pss" '
    {label: $label, compositor: $comp, seconds: $dur, date: (now | todate),
     processes: [split("\n")[] | select(length > 0) | split("\t") |
       {name: .[0], cpu_pct: (.[1] | tonumber), rss_mib: (.[2] | tonumber), pss_mib: (.[3] | tonumber)}],
     session: {cpu_pct: $tcpu, rss_mib: $trss, pss_mib: $tpss},
     system: {cpu_busy_pct: $busy, mem_used_mib: $mem, intel_rc6_pct: $rc6,
              nvidia_awake_pct: $nvawake, nvidia_w: $nvw, battery_w: $batw}}' > "$out"
  echo "saved $out"
fi
