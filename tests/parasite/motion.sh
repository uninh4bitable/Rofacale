# The clock, the plane, Game Mode and input tracking, without any client.
vin "move 800 520"
want cycle 1 "after input"
a=$(field drawn); t=$(date +%s%N)
sleep 4
b=$(field drawn); t=$((($(date +%s%N) - t) / 1000000))
rate=$(((b - a) * 10000 / t))
echo "animation $((rate / 10)).$((rate % 10)) fps, $(debug | grep -o 'late=.*') of $((b - a))"
((rate >= 232 && rate <= 248)) || fail "rate"
if [[ $WLR_RENDERER == gles2 ]]; then
  planes 10 50 live
  sprites live | tee "$res/live.txt" | tail -1
  ! grep alien "$res/live.txt" || fail "a frame that is not ours"
  (($(sed -n 's/distinct //p' "$res/live.txt") >= 8)) || fail "frozen plane"
else
  # Software cursors: wlroots composes them, the image must still change.
  run grim -c -g '790,510 40x40' "$res/a.png"; sleep 0.5; run grim -c -g '790,510 40x40' "$res/b.png"
  ! cmp -s "$res/a.png" "$res/b.png" || fail "frozen software cursor"
fi
# Game Mode's own switch.
run lilithctl animations off
[[ $(field cycle) == 0 ]] || fail "Game Mode left the clock running"
sleep 0.2; a=$(debug | grep -oE 'drawn=[0-9]+|commit_seq=[0-9]+'); sleep 2; b=$(debug | grep -oE 'drawn=[0-9]+|commit_seq=[0-9]+')
[[ $a == "$b" ]] || fail "work in Game Mode: $a then $b"
drawn=$(field drawn)
vin "rel 60 20 30 7"
[[ $(field drawn) == "$drawn" && $(field cycle) == 0 ]] || fail "input redrew the still cursor"
if [[ $WLR_RENDERER == gles2 ]]; then planes 1 0 game; sprites game | grep 'default 0 hot 1 1'; fi
run lilithctl animations on
want cycle 1 "after Game Mode"
for i in {1..40}; do run lilithctl animations off; run lilithctl animations on; done
want cycle 1 "after rapid toggles"
debug | grep -q 'commit_failures=0' || fail "commits"
run lilithctl reload-cursor
want cycle 1 "after a palette reload"
if [[ $WLR_RENDERER == gles2 ]]; then
  # Other sprites under the same name replace the mapped ones, no login needed.
  python3 -I - "$(readlink -f "$icons/Birthday-Parasite/lilith/pack")" <<'PY'
import os, struct, sys
raw = bytearray(open(sys.argv[1], "rb").read())
count, order = struct.unpack_from("<2I", raw, 4)
swap = {5: 6, 6: 5}
for i in range(16 + 40 * count + 2 * order, len(raw)):
    raw[i] = swap.get(raw[i] & 15, raw[i] & 15) | swap.get(raw[i] >> 4, raw[i] >> 4) << 4
open(sys.argv[1] + ".new", "wb").write(raw)
os.replace(sys.argv[1] + ".new", sys.argv[1])
PY
  for i in 1 2 3; do run lilithctl reload-cursor; done
  want cycle 1 "after new sprites"
  planes 10 50 swapped
  sprites swapped >"$res/swapped.txt"
  ! grep alien "$res/swapped.txt" || fail "old sprites after a reload"
fi
echo "motion OK ($WLR_RENDERER)"
