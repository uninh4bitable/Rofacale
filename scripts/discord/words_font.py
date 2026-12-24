#!/usr/bin/env python3
"""The font of the terminal as Discord needs it, as the font "Birthday Words". Run by build.sh.

    words_font.py GallantRasterTerm.ttf OUT.ttf

The terminal sets it at 13 pt, 17.3 pixels, in cells of 9. Discord sets nearly all words at 16 pixels and a theme cannot
change that, so here the same letters are larger in their square, and a cell is 9 pixels at 16.
"""
import struct, sys

SIZE, CELL = 16, 9          # of Discord, in pixels
TERMINAL = 13 * 96 / 72     # of config.ghostty, in pixels
NAME = "Birthday Words"


def main(src, out):
    b = open(src, "rb").read(); t = {}
    for i in range(struct.unpack(">H", b[4:6])[0]):
        tag, _, at, n = struct.unpack(">4sIII", b[12 + 16 * i:28 + 16 * i]); t[tag] = bytearray(b[at:at + n])
    was = struct.unpack(">H", t[b"head"][18:20])[0]; em = round(was * SIZE / TERMINAL)
    t[b"head"][18:20] = struct.pack(">H", em); t[b"head"][8:12] = bytes(4)
    many = struct.unpack(">H", t[b"hhea"][34:36])[0]; wide = struct.unpack(">H", t[b"hmtx"][:2])[0]; cell = round(em * CELL / SIZE)
    for i in range(many):
        adv, lsb = struct.unpack(">Hh", t[b"hmtx"][4 * i:4 * i + 4])
        t[b"hmtx"][4 * i:4 * i + 4] = struct.pack(">Hh", round(adv * cell / wide), lsb)
    t[b"hhea"][10:12] = struct.pack(">H", max(struct.unpack(">H", t[b"hmtx"][4 * i:4 * i + 2])[0] for i in range(many)))
    t[b"OS/2"][2:4] = struct.pack(">h", cell)
    names = {1: NAME, 2: "Regular", 3: NAME + " 1", 4: NAME, 5: "Version 1.0", 6: NAME.replace(" ", "") + "-Regular"}
    text, rows = b"", b""
    for k, v in names.items():
        v = v.encode("utf-16-be"); rows += struct.pack(">6H", 3, 1, 0x409, k, len(v), len(text)); text += v
    t[b"name"] = bytearray(struct.pack(">3H", 0, len(names), 6 + len(rows)) + rows + text)

    def total(d): d = bytes(d) + bytes(-len(d) % 4); return sum(struct.unpack(">%dI" % (len(d) // 4), d)) & 0xffffffff
    head, body, at = b"", b"", 12 + 16 * len(t)
    for tag in sorted(t):
        head += struct.pack(">4sIII", tag, total(t[tag]), at + len(body), len(t[tag])); body += bytes(t[tag]) + bytes(-len(t[tag]) % 4)
    made = bytearray(b[:12] + head + body)
    spot = made.index(b"head", 12); where = struct.unpack(">I", made[spot + 8:spot + 12])[0]
    made[where + 8:where + 12] = struct.pack(">I", (0xB1B0AFBA - total(made)) & 0xffffffff)
    open(out, "wb").write(made); print("em %d, cell %d" % (em, cell), file=sys.stderr)


if __name__ == "__main__":
    main(*sys.argv[1:])
