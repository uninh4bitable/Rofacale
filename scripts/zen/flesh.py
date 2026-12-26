#!/usr/bin/env python3
"""The guts around the terminal (config/ghostty/guts.glsl, flesh.glsl), for the window of Zen. Run by build.sh.

    flesh.py FLESH.glsl OUTDIR [SCALE]

Zen can run no shader, but it moves a picture on the GPU for nothing. So the same guts are computed once, as FRAMES
moments of one heave, and printed in the same 6x9 letters:

    side.png   the left wall and the right wall of the window, a frame beside the other
    ends.png   the top and the bottom, a frame under the other
    knot.png   the whole ring at its first moment, a border image
    corners.png, torn.png   of the same ring only the corners, which do not move, and what hangs into the page

The pictures have a palette, and the numbers in it are those of the inks (grid.rs), so a theme is nothing but another
palette: apply-app-theme.py (write_zen) writes those bytes anew and nothing else.
"""
import math, os, re, struct, sys, zlib
from multiprocessing import Pool

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "discord"))
import guts_font as guts                                                        # noqa: E402
from guts_font import CH, CW, TAU, clamp, fract, hash_, lit, mix, roll, shine, smooth   # noqa: E402

FRAMES = 24
HEAVE = 2.6                       # seconds of the life of the guts that a heave takes
SIDE, END = 48, 54                # how wide a wall is, how high the top: whole letters of both
PIECE, KNOT = 648, 54             # a wall repeats after that many pixels; the corners, in whole letters
SMALL = 1.5                       # how much thinner than in the terminal, whose margin would eat the page
INSET, TURN = 19.0, 30.0          # where the ring lies and how round it turns
WIDE, HIGH = 2 * KNOT + 2 * PIECE, 2 * KNOT + PIECE
ROUND = 6 * PIECE * SMALL         # heap() repeats after this; layer() divides it into equal rooms
CLEAR = 0
WALL = 33                         # --wall of rules.css: here the page begins


def outline(x, y):
    """Where a point lies along the ring and across it, in pixels, and which way is out."""
    qx, qy = x - WIDE / 2, y - HIGH / 2
    bx, by = WIDE / 2 - INSET, HIGH / 2 - INSET
    fx, fy = bx - TURN, by - TURN
    ax, ay = abs(qx), abs(qy)
    sx, sy = -1.0 if qx < 0 else 1.0, -1.0 if qy < 0 else 1.0
    quarter = fx + TURN * TAU / 4 + fy
    if ax > fx and ay > fy:
        dx, dy = ax - fx, ay - fy
        d = math.hypot(dx, dy)
        v, u = d - TURN, fx + (TAU / 4 - math.atan2(dy, dx)) * TURN
        nx, ny = dx / max(d, 0.01) * sx, dy / max(d, 0.01) * sy
    elif ay - by > ax - bx: v, u, nx, ny = ay - by, ax, 0.0, sy
    else: v, u, nx, ny = ax - bx, fx + TURN * TAU / 4 + fy - ay, sx, 0.0
    s = (u if sy < 0 else 2 * quarter - u) if sx > 0 else (2 * quarter + u if sy > 0 else 4 * quarter - u)
    return s, v, nx, ny


def heap(x, y, T):
    s, v, nx, ny = outline(x, y)
    return guts.heap(s * SMALL, v * SMALL, PIECE * SMALL, T), s, v, nx, ny


def cell(cx, cy, T):
    """(number of the letter's ink, of the ground's, letter) of a cell of the ring, or None. cell() of guts_font.py, thinner."""
    x, y = (cx + 0.5) * CW, (cy + 0.5) * CH
    h, s, v, nx, ny = heap(x, y, T)
    G = guts.G
    if h[0] <= 0:
        if v > 0: return None
        a = s / PIECE * TAU
        torn = G / SMALL * (1.75 + 0.35 * math.sin(a * 5 + T * 0.4) + 0.25 * math.sin(a * 13 - T * 0.6) + 0.35 * roll(cx * 3, cy))
        thin = 1.0 + v / torn
        if thin <= 0: return None
        place = hash_(cx + 512, cy + 512)
        return lit(0, 0.05 + 0.26 * thin, place), place & 255, False
    ax, ay = -ny, nx
    up = heap(x - CW, y - CH, T)[0][0]
    dim = (0.5 + 0.5 * smooth(0.0, G * 3, h[0])) * (0.55 if up > h[0] + G * 0.7 else 1.0)
    fx, fy = ax * h[1] + nx * h[2], ay * h[1] + ny * h[2]
    wx, wy = ax * h[3] + nx * h[4], ay * h[3] + ny * h[4]
    id_ = h[8]
    run = h[5] - T * (9.0 + 3.0 * (id_ % 4)) * (1.0 if id_ % 2 == 0 else -1.0)
    coarse = smooth(6.0, 26.0, h[6]); bulge = fract(run / (h[6] * 1.5 + 10.0)) * 2 - 1
    lean = bulge ** 3 * mix(0.55, 0.95, coarse); flat = math.sqrt(max(1 - fx * fx - fy * fy, 0.0))
    n = (fx + wx * lean, fy + wy * lean, flat + 0.001); m = math.sqrt(sum(c * c for c in n))
    light = shine(n[0] / m, n[1] / m, n[2] / m, coarse) * dim
    side = fx * -wy + fy * wx; own = id_ * 1.7
    vein, slow = 0.55 * math.sin(run * 0.043 + own), math.sin(run * 0.019 + own * 2.3)
    near = min(abs(side - vein), abs(side - vein - 0.8 * max(slow, 0.0)))
    kind = h[7]
    if near < 0.16 * coarse: kind = 3; light *= 0.92
    elif slow + (vein + 0.4) * side > 1.02: kind = (1, 0, 1, 2)[kind]; light *= 1.08
    place = hash_(id_ * 64 + (math.floor(run / 7.0 / SMALL) & 63), int(max(side * 3.4 + 4.0, 0.0)))
    bare = h[1] ** 2 + h[2] ** 2 > 0.62 and heap(x + nx * CW, y + ny * CH, T)[0][0] <= 0
    return lit(kind, light, place), place & 255, bare


def moment(k):
    """Every cell of the ring at one moment of the heave. It clenches as it crawls, or it would only be a belt."""
    t = k / (FRAMES - 1)
    guts.G = 17.0 * (1.0 + 0.16 * math.sin(t * math.pi))
    T = 40.0 + HEAVE * t
    made = {}
    for cy in range(HIGH // CH):
        for cx in range(WIDE // CW):
            x, y = cx * CW, cy * CH
            if min(x, WIDE - CW - x) >= max(SIDE, KNOT) and min(y, HIGH - CH - y) >= END: continue
            if KNOT + PIECE <= x < WIDE - KNOT and k: continue     # the second piece only keeps the corners in step
            c = cell(cx, cy, T)
            if c: made[cx, cy] = c
    return made


def paint(px, wide, x, y, c, rows):
    ink, place, bare = c
    for j, row in enumerate(rows(ink % 12, place)):
        for i, on in enumerate(row):
            v = 16 + ink if on else CLEAR if bare else 64 + ink
            if v: px[(y + j) * wide + x + i] = v


def png(path, wide, high, px, inks):
    def part(tag, d): return struct.pack(">I", len(d)) + tag + d + struct.pack(">I", zlib.crc32(tag + d))
    raw = b"".join(b"\0" + bytes(px[y * wide:(y + 1) * wide]) for y in range(high))
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + part(b"IHDR", struct.pack(">IIBBBBB", wide, high, 8, 3, 0, 0, 0))
                + part(b"PLTE", b"".join(struct.pack(">I", c)[1:] for c in inks)) + part(b"tRNS", b"\0")
                + part(b"IDAT", zlib.compress(raw, 9)) + part(b"IEND", b""))


def main(src, out):
    text = open(src).read()
    inks = [int(v, 16) for v in re.findall(r"0x([0-9a-fA-F]+)u", re.search(r"INK\[\d+\] = (.*)", text)[1])]
    rows = guts.letters(text)
    with Pool() as pool: moments = pool.map(moment, range(FRAMES), 1)
    side_w, ends_h = 2 * SIDE * FRAMES, 2 * END * FRAMES
    side, ends = bytearray(side_w * PIECE), bytearray(PIECE * ends_h)
    for k, cells in enumerate(moments):
        for (cx, cy), c in cells.items():
            x, y = cx * CW, cy * CH
            if KNOT <= y < KNOT + PIECE:
                if x < SIDE: paint(side, side_w, k * SIDE + x, y - KNOT, c, rows)
                elif x >= WIDE - SIDE: paint(side, side_w, (FRAMES + k) * SIDE + x - WIDE + SIDE, y - KNOT, c, rows)
            if KNOT <= x < KNOT + PIECE:
                if y < END: paint(ends, PIECE, x - KNOT, k * END + y, c, rows)
                elif y >= HIGH - END: paint(ends, PIECE, x - KNOT, (FRAMES + k) * END + y - HIGH + END, c, rows)
    png(os.path.join(out, "side.png"), side_w, PIECE, side, inks)
    png(os.path.join(out, "ends.png"), PIECE, ends_h, ends, inks)
    for name, piece, wanted in (
            ("knot.png", PIECE, lambda x, y: True),
            ("corners.png", 18, lambda x, y: min(x, WIDE - CW - x) < KNOT and min(y, HIGH - CH - y) < KNOT),
            ("torn.png", PIECE, lambda x, y: min(x, WIDE - CW - x) + CW > WALL and min(y, HIGH - CH - y) + CH > WALL)):
        size = 2 * KNOT + piece
        px = bytearray(size * size)
        for (cx, cy), c in moments[0].items():
            x, y = cx * CW, cy * CH
            if not wanted(x, y) or KNOT + PIECE <= x < WIDE - KNOT: continue
            if x >= WIDE - KNOT: x -= WIDE - size
            if y >= HIGH - KNOT: y -= HIGH - size
            paint(px, size, x, y, c, rows)
        png(os.path.join(out, name), size, size, px, inks)


if __name__ == "__main__":
    main(*sys.argv[1:3])
