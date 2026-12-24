"""Read Birthday Parasite's sprite pack and the captures of tests/parasite/planeshot.c.

pack.py check VIEW          structure, hotspots, motion, contrast and flicker
pack.py shots RAW VIEW      name the sprite in every captured cursor plane
"""
import struct
import sys

N = 24


class Pack:
    def __init__(self, view):
        raw = open(view + "/pack", "rb").read()
        assert raw[:4] == b"MPK5"
        count, order, sprites = struct.unpack_from("<3I", raw, 4)
        base = 16 + 40 * count + 2 * order
        assert len(raw) == base + 288 * sprites
        table = struct.unpack_from("<%dH" % order, raw, 16 + 40 * count)
        self.sprites = [[p for b in raw[base + 288 * k : base + 288 * (k + 1)] for p in (b & 15, b >> 4)] for k in range(sprites)]
        self.shapes = {}
        for i in range(count):
            name, hx, hy, frames, first = struct.unpack_from("<28sBBHI", raw, 16 + 40 * i)
            self.shapes[name.rstrip(b"\0").decode()] = (hx, hy, table[first : first + frames])
        inks = open(view + "/inks", "rb").read()
        assert inks[:4] == b"MPI5" and len(inks) == 44
        self.moves = inks[4] & 1
        self.ink = struct.unpack("<9I", inks[8:])


def shots(path):
    raw, i = open(path, "rb").read(), 0
    while i < len(raw):
        w, h, hx, hy = struct.unpack_from("<4i", raw, i)
        yield w, h, hx, hy, struct.unpack_from("<%dI" % (w * h), raw, i + 16)
        i += 16 + 4 * w * h


def luma(argb):
    def lin(v):
        v /= 255
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4

    return 0.2126 * lin(argb >> 16 & 255) + 0.7152 * lin(argb >> 8 & 255) + 0.0722 * lin(argb & 255)


def contrast(a, b):
    a, b = sorted((luma(a), luma(b)))
    return (b + 0.05) / (a + 0.05)


def check(pack):
    assert len(pack.shapes) == 39
    assert pack.ink[0] == 0 and len(set(pack.ink)) == 9
    assert all(c >> 24 == 255 for c in pack.ink[1:]), "translucent ink"
    # A dark skin and a light edge: one of them separates from any backdrop.
    worst = min(max(contrast(c, bg) for c in pack.ink[1:]) for bg in [0xFF000000 | v * 0x10101 for v in range(0, 256, 5)])
    assert worst > 3, worst  # what WCAG asks of graphics
    for name, (hx, hy, order) in pack.shapes.items():
        frames = [pack.sprites[k] for k in order]
        for f in frames:
            assert all(f[i] <= 1 for i in range(N * N) if i % N in (0, N - 1) or i // N in (0, N - 1)), (name, "clipped")
        still = {f[hy * N + hx] for f in frames}
        # Precise tools never lose the pixel that clicks.
        if name not in ("grab", "grabbing", "wait", "move", "help", "zoom-in", "zoom-out"):
            assert len(still) == 1 or 0 not in still, (name, "hotspot", still)
        parts = [0, 0, 0]
        ghosts = 0
        for k, f in enumerate(frames):
            nxt, far = frames[(k + 1) % len(frames)], frames[(k + 2) % len(frames)]
            for i in range(N * N):
                parts[i // N // 8] += f[i] != nxt[i]
                ghosts += f[i] == far[i] != nxt[i]
        each = [p / len(frames) for p in parts]
        assert min(each) > 0.15, (name, "a dead region", each)
        flicker = ghosts / len(frames)
        assert flicker < 14, (name, "flicker", flicker)
        print("%-14s %3d frames %3d sprites  hot %2d,%-2d  px/frame %4.1f %4.1f %4.1f  flicker %.1f" % (name, len(order), len(set(order)), hx, hy, *each, flicker))
    print("contrast at least %.1f:1 on any grey, %d sprites" % (worst, len(pack.sprites)))


def names(pack, path):
    index = {tuple(s): k for k, s in enumerate(pack.sprites)}
    inverse = {c: k for k, c in enumerate(pack.ink)}
    owner = {}
    for name, (_, _, order) in pack.shapes.items():
        for frame, k in enumerate(order):
            owner.setdefault(k, (name, frame))
    seen = set()
    for w, h, hx, hy, px in shots(path):
        assert w == h and w % N == 0, (w, h)
        k = w // N
        if k % 2 == 0 and hx == hy == w // 2 + k // 4:
            print("metamorphosis hot", hx, hy, "scale", k // 2, "cells", sum(map(bool, px)) // (k * k // 4))
            continue
        cells = [inverse.get(px[(y * k) * w + x * k], 99) for y in range(N) for x in range(N)]
        for y in range(w):
            for x in range(w):
                assert px[y * w + x] == px[y // k * k * w + x // k * k], "blurred cell"
        who = owner.get(index.get(tuple(cells)), ("alien", -1))
        seen.add(who[1])
        print(who[0], who[1], "hot", hx, hy, "scale", k)
    print("distinct", len(seen))


if __name__ == "__main__":
    if sys.argv[1] == "check":
        check(Pack(sys.argv[2]))
    else:
        names(Pack(sys.argv[3]), sys.argv[2])
