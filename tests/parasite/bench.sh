# One configuration under equal conditions, sourced by box.sh. Virtual output:
# this says nothing about the physical panel.
#   bench.sh LABEL idle|game|track|churn SECONDS
label=$1 kind=$2 secs=$3
pid=$(pgrep -x lilith | head -1)
engine() { # nanoseconds of render engine, once per DRM client
  for f in /proc/"$pid"/fdinfo/*; do awk '/drm-client-id/{id=$2} /drm-engine-render/{ns=$2} END{if(id!="")print id,ns+0}' "$f" 2>/dev/null; done |
    sort -u | awk '{a[$1]=$2} END{for(i in a)s+=a[i]; print s+0}'
}
count() { debug | grep -o "$1=[0-9]*" | head -1 | cut -d= -f2; }
memory() { awk '/^Pss:/{p=$2}/^Private/{u+=$2} END{printf "%.2f %.2f",p/1024,u/1024}' /proc/"$pid"/smaps_rollup; }
snap() {
  echo "$(date +%s%N) $(awk '{print $1}' /proc/"$pid"/schedstat) $(awk '/^voluntary/{print $2}' /proc/"$pid"/status) $(engine)" \
    "$(cat /sys/class/drm/card*/gt/gt0/rc6_residency_ms 2>/dev/null | head -1) $(count commit_seq) $(count drawn)"
}
sleep 1.5
if [[ $kind == game ]]; then run lilithctl animations off; fi
vin "move 800 520"
sleep 2.5
before=$(memory)
if [[ $kind == churn ]]; then
  run qml6 "$PWD/tests/parasite/churn.qml" >"$res/qml.log" 2>&1 & child=$!
  sleep 2; vin "move 960 540" "rel 1 1"; sleep 1; before=$(memory)
fi
if [[ $kind == track ]]; then vin "rel 700 300 $((secs * 125 + 250)) 8" & child=$!; sleep 1; fi
read -r -a a <<<"$(snap)"
birthday-sentinel bench "$res/sentinel.json" --profile sandbox --sandbox-root 1 --seconds "$secs" \
  --interval-ms 1000 --scenario warm-idle --revision "$label" --conditions "headless-$WLR_RENDERER" >/dev/null
read -r -a b <<<"$(snap)"
after=$(memory)
awk -v a="${a[*]}" -v b="${b[*]}" -v m="$before $after" -v n="$label" 'BEGIN{split(a,x);split(b,y);split(m,z);t=(y[1]-x[1])/1e9;c=y[6]-x[6];
  printf "%-14s cpu %.3f%% of a core  wakeups %5.1f/s  gpu %.3f%%  rc6 %.1f%%  commits %5.1f/s  %3.0f us each  drawn %s  pss %s -> %s  uss %s -> %s MiB\n",
  n,(y[2]-x[2])/1e7/t,(y[3]-x[3])/t,(y[4]-x[4])/1e7/t,(y[5]-x[5])/10/t,c/t,c?(y[2]-x[2])/1e3/c:0,(7 in y)?sprintf("%.1f/s",(y[7]-x[7])/t):"-",z[1],z[3],z[2],z[4]}'
birthday-sentinel report "$res/sentinel.json" >"$res/report.md" || true
grep -hE '^\| *lilith\.|^lilith\.' "$res/report.md" | head -12 >"$res/lilith.txt" || true
[[ -z ${child:-} ]] || kill "$child" 2>/dev/null || true
debug | grep -q 'commit_failures=0' || fail "commits"
grep -o 'nvidia/[^=]*=[a-z]*' "$res/report.md" | sort -u | cut -d= -f2 | sed 's/^/               NVIDIA /'
