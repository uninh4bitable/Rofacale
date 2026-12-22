# Two outputs, the second at 2x: whole cells on both, one clock.
vin "move 500 500"; want cycle 1 "first output"
planes 2 60 one 1; sprites one | grep -m1 'default .* hot 1 1 scale 1'
vin "move 2800 500"; sleep 0.3
planes 2 60 double 2; sprites double | grep -m1 'default .* hot [23] [23] scale 2'
run env WAYLAND_DEBUG=client grim -c -g '2785,485 60x60' "$res/two.png" 2>"$res/outputs.trace"
grep -qE 'wl_output.*scale\(2\)' "$res/outputs.trace" || fail "no 2x output"
[[ $(identify -format '%wx%h' "$res/two.png") == 120x120 ]] || fail "size"
magick "$res/two.png" -alpha off -depth 8 rgb:"$res/two.rgb"
python3 -I - "$res/two.rgb" <<'PY'
import sys
raw = open(sys.argv[1], "rb").read()
px = [raw[i : i + 3] for i in range(0, len(raw), 3)]
odd = lambda sx, sy: sum(px[(y + sy) * 120 + x + sx] != px[(y + sy) * 120 + x + sx + 1] for y in range(0, 118, 2) for x in range(0, 118, 2))
best = min(odd(a, b) for a in (0, 1) for b in (0, 1))
print("mixed cells at 2x:", best)
assert best == 0
PY
a=$(field drawn); sleep 2; b=$(field drawn)
((b - a >= 45 && b - a <= 50)) || fail "two clocks: $((b - a))"
for i in {1..12}; do vin "move 1915 500" "rel 12 0 3 4" "rel -12 0 3 4"; done
[[ $(debug | grep -c 'commit_failures=0') == 2 ]] || fail "commits"
echo "outputs OK"
