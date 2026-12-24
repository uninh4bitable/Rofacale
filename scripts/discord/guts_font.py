#!/usr/bin/env python3
"""The guts around the terminal (config/ghostty/guts.glsl, flesh.glsl), still, as the font "Birthday Guts".

    guts_font.py FLESH.glsl OUT.ttf > guts.txt        (see build.sh)

Discord can load no picture and its shaders never rest, but a theme may put text beside its elements. So the
flesh is text: every ink of it is a row of letters, each of them as large as a stretch of the outline. The theme
gives the inks (apply-app-theme.py: write_discord), so this is run once, not once a theme.
Two halves, since a window has any size: one holds on to the left and the bottom, the other to the top and the right.
"""
import math, re, struct, sys

CW, CH, PAD = 6, 9, 54
W, H = 2700, 1485                 # more than any window; what does not fit is cut off
STEP, G, INSET, TURN, TAU = 0.033, 17.0, 29.0, 44.0, 6.2831853
SIZE = 100                        # of the font, in dots
M32 = 0xFFFFFFFF
U = 16                            # units in a dot: a letter that fills only a part of a dot is a darker one
LONG = 270                        # a letter is that much of the outline, in dots
# An ink each: the shades of it are how much of a dot is filled, so that a tissue is one row of letters.
LAYERS = ("flesh", "rot", "vein", "wet")
KIND = ("flesh", "flesh", "rot", "vein")
HUE = {"flesh": 16 + 8, "rot": 16 + 24 + 8, "vein": 16 + 36 + 8, "wet": 16 + 10}   # which ink of grid.rs


def hash_(a, b):
    h = ((a & M32) * 0x9E3779B1 ^ (b & M32) * 0x85EBCA77) & M32
    h ^= h >> 15; h = h * 0x2C1B3C6D & M32
    return h ^ h >> 13

def roll(a, b): return (hash_(int(a) + 7, int(b) + 3) >> 8) / 16777216.0
def mix(a, b, k): return a + (b - a) * k
def fract(x): return x - math.floor(x)
def clamp(x, a, b): return max(a, min(b, x))
def smooth(a, b, x):
    t = clamp((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def piece(h, px, py, a, b, ta, tb, kind, id_):
    dx, dy = b[0] - a[0], b[1] - a[1]
    n = max(math.hypot(dx, dy), 0.01)
    wx, wy = dx / n, dy / n
    t = clamp((px - a[0]) * wx + (py - a[1]) * wy, 0.0, n)
    k = t / n
    r = max(mix(a[3], b[3], k), 3.2)
    ox, oy = px - a[0] - wx * t, py - a[1] - wy * t
    z = r * r - ox * ox - oy * oy
    if z <= 0: return h
    high = mix(a[2], b[2], k) + math.sqrt(z)
    if high <= h[0]: return h
    return (high, ox / r, oy / r, wx, wy, mix(ta, tb, k) * 1.3, r, kind, id_)


def layer(h, px, py, round_, T, which, room, fold, look, cover, crawl, kinds):
    n = max(3.0, math.floor(round_ / room + 0.5))
    room = round_ / n
    s = px - crawl * T
    i = math.floor(s / room)
    own = int(i % n)
    id_ = which * 32 + own % 32
    a0, a1, a2, a3 = (roll(id_, k) for k in (1, 2, 3, 4))
    kind = kinds[(own + int(a3 * 1.99)) % 4]
    hh = room * cover * 0.5 * mix(0.9, 1.1, a1)
    sway, r = look[0] * mix(0.75, 1.25, a0), look[1] * mix(0.85, 1.15, a2) * G
    way = 1.0 if crawl > 0 else -1.0
    fold *= mix(0.82, 1.2, a1)
    at = s - (i + 0.5) * room
    back = min(fold * 0.16, G)
    dt = 11.0
    first = math.floor((at - back - r) / dt)
    bolus = (fract(T * 0.13 + a0) * 1.5 - 0.75) * 2.0 * hh
    last, tl = None, 0.0
    for k in range(int(math.ceil(2.0 * (back + r) / dt)) + 2):
        t = clamp((first + k) * dt, -hh, hh)
        a = t / fold * TAU + a2 * TAU + T * 1.5 * way
        end = math.sqrt(clamp((hh - abs(t)) / r, 0.0, 1.0))
        full = 1.0 + 0.45 * math.exp(-((t - bolus) / (r * 1.7)) ** 2)
        now = (t - math.sin(2 * a) * back, G * (sway * math.sin(a) + 0.16 * math.sin(a * 0.37 - T * 0.9)),
               G * (look[2] + 0.55 * math.sin(a * 0.5 + a0 * 19.0)) + 1.0, r * (0.25 + 0.75 * end) * full)
        if last and t > tl: h = piece(h, at, py, last, now, tl, t, kind, id_)
        last, tl = now, t
    return h


def outline(x, y):
    qx, qy = x - W / 2, y - H / 2
    bx, by = W / 2 - INSET, H / 2 - INSET
    fx, fy = max(bx - TURN, 1.0), max(by - TURN, 1.0)
    ax, ay = abs(qx), abs(qy)
    sx, sy = -1.0 if qx < 0 else 1.0, -1.0 if qy < 0 else 1.0
    turn = TURN * TAU / 4
    quarter = fx + turn + fy
    if ax > fx and ay > fy:
        dx, dy = ax - fx, ay - fy
        d = math.hypot(dx, dy)
        v, u = d - TURN, fx + (TAU / 4 - math.atan2(dy, dx)) * TURN
        nx, ny = dx / max(d, 0.01) * sx, dy / max(d, 0.01) * sy
    elif ay - by > ax - bx: v, u, nx, ny = ay - by, ax, 0.0, sy
    else: v, u, nx, ny = ax - bx, fx + turn + fy - ay, sx, 0.0
    if sx > 0: s = u if sy < 0 else 2 * quarter - u
    else: s = 2 * quarter + u if sy > 0 else 4 * quarter - u
    return s, v, nx, ny, 4 * quarter


def heap(px, py, round_, T):
    h = (0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0, 0)
    w = TAU / round_
    py -= 4.0 * math.sin(px * w * 9 + T * 0.35) + 3.0 * math.sin(px * w * 17 - T * 0.5)
    if abs(py) > 3.2 * G: return h
    bed = 0.16 * math.sin(px * w * 8 + T * 0.2) * G
    z = G * G * 1.04 - (py - bed) ** 2
    if z > 0:
        room = round_ / max(3.0, math.floor(round_ / 420.0))
        own = int(math.floor(((px - T * 7.0) % round_) / room))
        h = (1.0 + math.sqrt(z), 0.0, (py - bed) / (G * 1.02), 1.0, 0.0, px - T * 7.0, G * 1.02, 3 if own % 2 == 0 else 0, 1 + own)
    h = layer(h, px, py, round_, T, 1, 330.0, 132.0, (0.66, 0.88, 1.0), 1.04, 19.0, (0, 1, 0, 0))
    h = layer(h, px, py, round_, T, 2, 390.0, 146.0, (0.76, 0.80, 1.6), 0.88, -23.0, (0, 1, 0, 2))
    h = layer(h, px, py, round_, T, 3, 280.0, 100.0, (0.98, 0.36, 2.4), 0.62, 31.0, (1, 3, 1, 2))
    many = math.floor(round_ / 95.0)
    room = round_ / many
    i = math.floor(px / room)
    for k in (-1, 0, 1):
        c = int((i + k) % many)
        life = mix(4.0, 11.0, roll(c, 21)); age = T / life + roll(c, 22)
        turn = int(math.floor(age)) % 512; age = fract(age) * life
        grown, pop = smooth(0.0, 0.75 * life, age), smooth(life - 0.12, life, age)
        r = mix(0.35, 0.85, roll(c, turn + 40)) * G * grown * (1 + 0.5 * pop) * (1 - pop)
        if r < 2.5: continue
        at = ((i + k + roll(c, turn + 90)) * room, mix(-0.9, 0.6, roll(c, turn + 140)) * G, G * 2.0, r)
        h = piece(h, px, py, at, (at[0] + 0.01,) + at[1:], 0.0, 0.0, 2 if roll(c, turn) < 0.45 else 1, 160 + c % 64)
    return h


def lit(kind, light, place):
    grain = ((place >> 16 & 255) / 255.0 - 0.5) * 0.05
    return kind * 12 + int(clamp((light + grain) * 12.0, 0.0, 11.0))


def shine(x, y, z, coarse):
    a = max(-0.38 * x - 0.70 * y + 0.60 * z, 0.0); wet = max(-0.22 * x - 0.44 * y + 0.87 * z, 0.0)
    return mix(0.13, 0.10, coarse) + 0.62 * a + mix(0.26 * wet ** 8, 0.50 * wet ** 30, coarse)


def cell(cx, cy, T=40.0):
    """(ink, place, bare) of the cell, or None."""
    x, y = (cx + 0.5) * CW, (cy + 0.5) * CH
    s, v, nx, ny, round_ = outline(x, y)
    ax, ay = -ny, nx
    h = heap(s, v, round_, T)
    if h[0] <= 0:
        if v > 0: return None
        a = s / round_ * TAU
        torn = G * (1.75 + 0.35 * math.sin(a * 11 + T * 0.2) + 0.25 * math.sin(a * 29 - T * 0.3) + 0.35 * roll(cx * 3, cy))
        thin = 1.0 + v / torn
        if thin <= 0: return None
        place = hash_(cx + 512, cy + 512)
        return lit(0, 0.05 + 0.26 * thin, place), place & 255, False
    s2, v2, _, _, r2 = outline(x - CW, y - CH)
    up = heap(s2, v2, r2, T)[0]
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
    place = hash_(id_ * 64 + (math.floor(run / 7.0) & 63), int(max(side * 3.4 + 4.0, 0.0)))
    bare = False
    if h[1] ** 2 + h[2] ** 2 > 0.62:
        s3, v3, _, _, r3 = outline(x + nx * CW, y + ny * CH)
        bare = heap(s3, v3, r3, T)[0] <= 0
    return lit(kind, light, place), place & 255, bare


def letters(src):
    """The letters of the shell, out of flesh.glsl: (dots of a shade and a place)."""
    dots = [(int(a), int(b)) for a, b in re.findall(r"uvec2\((\d+)u, (\d+)u\)", re.search(r"DOTS\[72\] = (.*)", src)[1])]
    signs = [int(v) for v in re.search(r"SIGNS\[74\] = int\[74\]\((.*?)\)", src)[1].split(",")]
    sets = [(int(a), int(b)) for a, b in re.findall(r"ivec2\((\d+), (\d+)\)", re.search(r"SETS\[12\] = (.*)", src)[1])]
    assert len(dots) == 72 and len(signs) == 74 and len(sets) == 12
    def rows(shade, place):
        g = dots[signs[sets[shade][0] + place % sets[shade][1]]]
        return [[g[(y * 6 + x) // 27] >> (26 - (y * 6 + x) % 27) & 1 for x in range(CW)] for y in range(CH)]
    return rows


def shades(ink):
    """How much of the ink of its layer every letter and every ground takes: (letter, ground) by kind and shade."""
    rgb = lambda c: (c >> 16 & 255, c >> 8 & 255, c & 255)
    def part(c, hue):
        c, hue = rgb(c), rgb(hue)
        return clamp(sum(x * y for x, y in zip(c, hue)) / max(sum(y * y for y in hue), 1), 0.0, 1.0)
    hue = {name: ink[HUE[name]] for name in LAYERS}
    # Discord draws thin letters darker than they are, and what is dark brighter: measured.
    return {k: (min(1.12 * part(ink[16 + k], hue["wet" if k % 12 >= 9 else KIND[k // 12]]), 1.0), 0.76 * part(ink[64 + k], hue[KIND[k // 12]]))
            for k in range(48)}


def runs(cells, rows, name, part):
    """What a layer draws: (x, y, dots, parts of a dot), a row of equal dots each."""
    out = {}
    for (cx, cy), (ink, place, bare) in cells.items():
        letter, ground = part[ink]
        mine, wet = KIND[ink // 12] == name, ink % 12 >= 9
        if not (mine or wet and name == "wet"): continue
        under = 0 if bare or not mine else max(round(ground * U), 0)
        over = max(round(letter * U), 1) if wet == (name == "wet") else None   # None: the ground goes on under it
        for y, row in enumerate(rows(ink % 12, place)):
            line = out.setdefault(cy * CH + y, {})
            for x, on in enumerate(row):
                v = (under if over is None else over) if on else under
                if v: line[cx * CW + x] = v
    made = []
    for y, line in sorted(out.items()):
        for x, v in sorted(line.items()):
            if made and made[-1][1] == y and made[-1][3] == v and made[-1][0] + made[-1][2] == x and x % LONG: made[-1][2] += 1
            else: made.append([x, y, 1, v])
    return made


def glyph(rects):
    """Rectangles as the outline of a letter; y goes up."""
    if not rects: return b"", (0, 0, 0, 0)
    ends, flags, xs, ys, px, py, n = [], bytearray(), bytearray(), bytearray(), 0, 0, 0
    def move(d, short, same, buf):
        if d == 0: return same
        if -255 <= d <= 255: buf.append(abs(d)); return short | (same if d > 0 else 0)
        buf.extend(struct.pack(">h", d)); return 0
    for x, y, w, h in rects:
        for qx, qy in ((x, y), (x, y + h), (x + w, y + h), (x + w, y)):
            flags.append(1 | move(qx - px, 2, 16, xs) | move(qy - py, 4, 32, ys)); px, py = qx, qy
        n += 4; ends.append(n - 1)
    box = (min(r[0] for r in rects), min(r[1] for r in rects), max(r[0] + r[2] for r in rects), max(r[1] + r[3] for r in rects))
    assert n < 65535 and len(ends) < 32767
    return struct.pack(">hhhhh", len(ends), *box) + struct.pack(">%dH" % len(ends), *ends) + b"\0\0" + bytes(flags + xs + ys), box


FIRST = 0x100000                  # private, and in the plane that nobody uses: no text ever asks this font for a letter


def font(path, glyphs_, first=FIRST, family="Birthday Guts"):
    be = struct.pack
    glyphs = [([], 0), ([(0, 0, 1, 1)], 1)] + [(g, a * U) for a, g in glyphs_]     # .notdef, m
    em = SIZE * U
    n = len(glyphs); glyf, loca, boxes_, pts, cons = b"", [], [], 0, 0
    for rects, _ in glyphs:
        d, box = glyph(rects); loca.append(len(glyf)); glyf += d + b"\0" * (-len(d) % 4); boxes_.append(box)
        pts, cons = max(pts, 4 * len(rects)), max(cons, len(rects))
    loca.append(len(glyf))
    x0, y0 = min(b[0] for b in boxes_), min(b[1] for b in boxes_); x1, y1 = max(b[2] for b in boxes_), max(b[3] for b in boxes_)
    # Whoever loads a font looks for an m in it.
    m = be(">HHHHHHH", 4, 32, 0, 4, 4, 1, 0) + be(">HH", ord("m"), 0xFFFF) + be(">H", 0) + be(">HH", ord("m"), 0xFFFF)
    m += be(">HH", (1 - ord("m")) & 0xFFFF, 1) + be(">HH", 0, 0)
    all_ = be(">HHIII", 12, 0, 40, 0, 2) + be(">III", ord("m"), ord("m"), 1) + be(">III", first, first + n - 3, 2)
    cmap = be(">HHHHIHHI", 0, 2, 3, 1, 20, 3, 10, 20 + len(m)) + m + all_
    names, recs, blob = {1: family, 2: "Regular", 3: family, 4: family, 6: family.replace(" ", "")}, b"", b""
    for k, v in sorted(names.items()):
        e = v.encode("utf-16-be"); recs += be(">HHHHHH", 3, 1, 0x409, k, len(e), len(blob)); blob += e
    os2 = be(">HhHHH", 4, 1, 400, 5, 0) + be(">10h", 65, 60, 0, 7, 65, 60, 0, 35, 5, 25) + be(">h", 0) + bytes(10)
    os2 += be(">IIII", 1, 0, 0, 0) + b"BDAY" + be(">HHH", 0x40, ord("m"), 0xFFFF) + be(">hhhHH", em, 0, 0, em, 0)
    os2 += be(">II", 1, 0) + be(">hhHHH", 50, 70, 0, 32, 1)
    t = {b"OS/2": os2, b"cmap": cmap, b"glyf": glyf,
         b"head": be(">IIIIHHqqhhhhHHhhh", 0x10000, 0x10000, 0, 0x5F0F3CF5, 3, em, 0, 0, x0, y0, x1, y1, 0, 8, 2, 1, 0),
         b"hhea": be(">IhhhHhhhhhhhhhhhH", 0x10000, em, 0, 0, max(a for _, a in glyphs), x0, 0, x1, 1, 0, 0, 0, 0, 0, 0, 0, n),
         b"hmtx": b"".join(be(">Hh", a, b[0]) for (_, a), b in zip(glyphs, boxes_)), b"loca": be(">%dI" % (n + 1), *loca),
         b"maxp": be(">IHHHHHHHHHHHHHH", 0x10000, n, pts, cons, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0),
         b"name": be(">HHH", 0, len(names), 6 + len(recs)) + recs + blob, b"post": be(">IIhhIIIII", 0x30000, 0, 0, 0, 0, 0, 0, 0, 0)}
    k = len(t); p = 1
    while p * 2 <= k: p *= 2
    total = lambda d: sum(struct.unpack(">%dI" % ((len(d) + 3) // 4), d + b"\0" * (-len(d) % 4))) & M32
    at, dirs, body, head_at = 12 + 16 * k, b"", b"", 0
    for tag, d in sorted(t.items()):
        if tag == b"head": head_at = at + len(body)
        dirs += be(">4sIII", tag, total(d), at + len(body), len(d)); body += d + b"\0" * (-len(d) % 4)
    out = bytearray(be(">IHHHH", 0x10000, k, p * 16, p.bit_length() - 1, k * 16 - p * 16) + dirs + body)
    out[head_at + 8:head_at + 12] = be(">I", (0xB1B0AFBA - total(bytes(out))) & M32)
    open(path, "wb").write(out)


def halves():
    """The cells of both halves; each strip runs on past the end of any window."""
    low, high = {}, {}
    deep = PAD + 24                                    # nothing reaches farther into the opening
    for cy in range(H // CH):
        for cx in range(W // CW):
            x, y = (cx + 0.5) * CW, (cy + 0.5) * CH
            l, r, t, b = x, W - x, y, H - y
            if min(l, r, t, b) > deep: continue
            half = low if min(l, b) < min(t, r) else high
            c = cell(cx, cy)
            if c: half[cx, cy] = c
    return low, high


def tiles(cells, rows, part, low):
    """The letters of one half: for every layer [(advance, rectangles in units)]."""
    made = {}
    for name in LAYERS:
        by = {}
        for x, y, n, v in runs(cells, rows, name, part): by.setdefault((x // LONG, y // LONG), []).append((x, y, n, v))
        row, pen = [], 0
        # Along the long side they follow each other; up the short one they all stand on the same place.
        for key in sorted(by):
            if key[0] * LONG > pen:
                if row: row[-1][0] += key[0] * LONG - pen
                else: row.append([key[0] * LONG, []])
                pen = key[0] * LONG
            up = (H - 1) if low else SIZE - 1
            row.append([0, [((x - pen) * U, (up - y) * U, n * U, v) for x, y, n, v in by[key]]])
        made[name] = row
    return made


if __name__ == "__main__":
    src = open(sys.argv[1]).read(); rows = letters(src)
    ink = [int(v, 16) for v in re.findall(r"0x([0-9a-fA-F]+)u", re.search(r"INK\[\d+\] = (.*)", src)[1])]
    part = shades(ink); low, high = halves(); made = []
    for side, cells in (("low", low), ("high", high)):
        for name, row in tiles(cells, rows, part, side == "low").items():
            first = len(made); made += row
            print(side, name, "".join(chr(FIRST + k) for k in range(first, len(made))))
    font(sys.argv[2], made)
    print(len(made), "letters", sum(len(r) for _, r in made), "parts", file=sys.stderr)
