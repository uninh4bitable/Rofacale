#!/usr/bin/env python3
"""The alphabet of the shell: letters of five dots by seven on a cell of six by nine.

Everything the shell prints comes from here, its flesh too: the letters, and the hidden symbols of
the cursor (native/mugen-parasite/src/gaster.rs) at U+E000 + the letter. The font is for the
programs that cannot take the dots themselves.

    scripts/dev/code-font.py OUT.ttf native/birthday-shell/src/letters.rs
"""
import re
import sys
from pathlib import Path
from struct import pack, unpack

ROOT = Path(__file__).resolve().parents[2]
PIXEL = 10
EM, ADVANCE, ASCENT, DESCENT, GAP = 9 * PIXEL, 6 * PIXEL, 7 * PIXEL, -2 * PIXEL, 0

# The five by seven letters of character displays, from space to tilde: one byte to a column, the
# lowest bit on top.
ASCII = bytes.fromhex(
    "0000000000 00005F0000 0007000700 147F147F14 242A7F2A12 2313086462 3649562050 0008070300"
    "001C224100 0041221C00 2A1C7F1C2A 08083E0808 0080703000 0808080808 0000606000 2010080402"
    "3E5149453E 00427F4000 7249494946 2141494D33 1814127F10 2745454539 3C4A494931 4121110907"
    "3649494936 464949291E 0000140000 0040340000 0008142241 1414141414 0041221408 0201590906"
    "3E415D594E 7C1211127C 7F49494936 3E41414122 7F4141413E 7F49494941 7F09090901 3E41415173"
    "7F0808087F 00417F4100 2040413F01 7F08142241 7F40404040 7F021C027F 7F0408107F 3E4141413E"
    "7F09090906 3E4151215E 7F09192946 2649494932 03017F0103 3F4040403F 1F2040201F 3F4038403F"
    "6314081463 0304780403 6159494D43 007F414141 0204081020 004141417F 0402010204 4040404040"
    "0003070800 2054547840 7F28444438 3844444428 384444287F 3854545418 00087E0902 18A4A49C78"
    "7F08040478 00447D4000 2040403D00 7F10284400 00417F4000 7C04780478 7C08040478 3844444438"
    "FC18242418 18242418FC 7C08040408 4854545424 04043F4424 3C4040207C 1C2040201C 3C4030403C"
    "4428102844 4C9090907C 4464544C44 0008364100 0000770000 0041360800 0201020402")

MARKS = {"\u0301": ["...#.", "..#.."], "\u0300": [".#...", "..#.."], "\u0302": ["..#..", ".#.#."],
         "\u0308": [".#.#.", "....."], "\u0303": [".##.#", "....."], "\u030a": ["..#..", "....."]}
MORE = {
    "\u00a1": "..#.. ..... ..#.. ..#.. ..#.. ..#.. ..#..", "\u00bf": "..#.. ..... ..#.. .#... #.... #...# .###.",
    "\u00b0": ".##.. #..#. .##.. ..... ..... ..... .....", "\u00b7": "..... ..... ..... ..#.. ..... ..... .....",
    "\u2022": "..... ..... .###. .###. .###. ..... .....", "\u2026": "..... ..... ..... ..... ..... ..... #.#.#",
    "\u2013": "..... ..... ..... ####. ..... ..... .....", "\u2014": "..... ..... ..... ##### ..... ..... .....",
    "\u2018": "..#.. .#... ..... ..... ..... ..... .....", "\u2019": "..#.. ..#.. .#... ..... ..... ..... .....",
    "\u201c": ".#.#. #.#.. ..... ..... ..... ..... .....", "\u201d": ".#.#. .#.#. #.#.. ..... ..... ..... .....",
    "\u00ab": "..... ..#.# .#.#. #.#.. .#.#. ..#.# .....", "\u00bb": "..... #.#.. .#.#. ..#.# .#.#. #.#.. .....",
    "\u2190": "..... ..#.. .#... ##### .#... ..#.. .....", "\u2192": "..... ..#.. ...#. ##### ...#. ..#.. .....",
    "\u2191": "..#.. .###. #.#.# ..#.. ..#.. ..#.. .....", "\u2193": "..... ..#.. ..#.. ..#.. #.#.# .###. ..#..",
    "\u20ac": "..##. .#... ####. .#... ####. .#... ..##.", "\u00df": ".##.. #..#. #..#. #.#.. #..#. #..#. #.#..",
}


def letters():
    """Nine rows of five for every character, as the bits of each row from the left."""
    from unicodedata import normalize

    found = {}
    for i in range(95):
        columns = ASCII[5 * i:5 * i + 5]
        found[chr(32 + i)] = [sum((columns[x] >> y & 1) << 4 - x for x in range(5)) for y in range(8)]
    bits = lambda row: int(row.replace("#", "1").replace(".", "0"), 2)
    for code in range(0xC0, 0x100):
        base, *mark = normalize("NFD", chr(code))
        if not mark:
            continue
        rows = found[base]
        if mark[0] == "\u0327":  # cedilla
            found[chr(code)] = rows[:7] + [4]
        elif mark[0] in MARKS:
            # A capital gives up two of its rows for the mark.
            low = [rows[0], rows[1], rows[3], rows[4], rows[6]] if base.isupper() else rows[2:7]
            if base == "i":
                low = found["l"][2:7]
            found[chr(code)] = [bits(r) for r in MARKS[mark[0]]] + low + rows[7:]
    return found | {c: [bits(r) for r in rows.split()] for c, rows in MORE.items()}


def symbols():
    source = (ROOT / "native/mugen-parasite/src/gaster.rs").read_text()
    rows = lambda text: [int(n) for n in re.findall(r"\d+", text)]
    hands = [rows(m) for m in re.findall(r"^    \[([\d, ]+)\],$", source, re.M)]
    found = {m[0]: rows(m[1]) for m in re.findall(r"b'(\w)' => \[([\d, ]+)\]", source)}
    for letter, hand in zip("GFHE", hands):
        found[letter] = hand
    # Those that the cursor has no words for.
    found |= {
        "J": [27, 27, 0, 17, 14],  # smile
        "Q": [4, 14, 31, 4, 14],  # aeroplane
        "S": [4, 14, 31, 31, 14],  # drop
        "T": [21, 4, 27, 4, 21],  # snowflake
        "X": [27, 14, 4, 14, 27],  # maltese cross
        "Z": [14, 24, 26, 24, 14],  # star and crescent
        "0": [31, 17, 17, 17, 31], "1": [31, 21, 23, 17, 31], "2": [28, 23, 17, 17, 31],
        "3": [31, 17, 21, 17, 31], "4": [31, 10, 4, 10, 31], "5": [31, 14, 4, 14, 31],
        "6": [14, 17, 21, 17, 14], "7": [31, 21, 31, 21, 31], "8": [4, 10, 21, 10, 4],
        "9": [14, 21, 31, 21, 14],
    }
    return found


def outline(rows):
    """One rectangle for every run of dots, clockwise: x0, y0, x1, y1."""
    boxes = []
    for y, bits in enumerate(rows):
        for run in re.finditer("1+", f"{bits:05b}"):
            top = ASCENT - y * PIXEL
            boxes.append((run.start() * PIXEL, top - PIXEL, run.end() * PIXEL, top))
    return boxes


def glyph(boxes):
    if not boxes:
        return b""
    corners = [p for x0, y0, x1, y1 in boxes for p in ((x0, y0), (x0, y1), (x1, y1), (x1, y0))]
    xs, ys = zip(*corners)
    deltas = lambda v: b"".join(pack(">h", b - a) for a, b in zip((0, *v), v))
    data = pack(">5h", len(boxes), min(xs), min(ys), max(xs), max(ys))
    data += b"".join(pack(">H", 4 * i + 3) for i in range(len(boxes))) + pack(">H", 0)
    data += b"\1" * len(corners) + deltas(xs) + deltas(ys)
    return data + b"\0" * (-len(data) % 4)


def font(found):
    order = sorted(found)
    glyphs = [b"", b""] + [glyph(outline(found[c])) for c in order]
    codes = {32: 1, 0xA0: 1} | {ord(c): i for i, c in enumerate(order, 2)}
    n = len(glyphs)
    offsets = [sum(map(len, glyphs[:i])) for i in range(n + 1)]
    points = max(4 * len(outline(r)) for r in found.values())
    # One segment to a character: small enough, and nothing to get wrong.
    ends = sorted(codes) + [0xFFFF]
    count = len(ends)
    power = 1 << (count.bit_length() - 1)
    shifts = [codes[c] - c & 0xFFFF for c in ends[:-1]] + [1]
    words = lambda values: pack(f">{len(values)}H", *values)
    segments = words([2 * count, 2 * power, power.bit_length() - 1, 2 * (count - power)])
    segments += words(ends) + words([0]) + words(ends) + words(shifts) + words([0] * count)
    names = {1: "Birthday Code", 2: "Regular", 3: "Birthday Code 1", 4: "Birthday Code",
             5: "Version 1.0", 6: "BirthdayCode-Regular"}
    text, records = b"", b""
    for key, value in names.items():
        value = value.encode("utf-16-be")
        records += pack(">6H", 3, 1, 0x409, key, len(value), len(text))
        text += value
    tables = {
        "OS/2": pack(">hHHHH", 4, ADVANCE, 400, 5, 0) + pack(">11h", *[1] * 10, 0) + bytes(10)
        + pack(">4I", 1, 0, 0, 0) + b"NONE" + pack(">3H", 0x40, min(codes), max(codes))
        + pack(">3h2H", ASCENT, DESCENT, GAP, ASCENT, -DESCENT) + pack(">2I", 1, 0)
        + pack(">2h3H", 5 * PIXEL, 7 * PIXEL, 0, 32, 1),
        "cmap": pack(">HHHHI", 0, 1, 3, 1, 12) + pack(">3H", 4, 6 + len(segments), 0) + segments,
        "glyf": b"".join(glyphs),
        "head": pack(">4IHH2q", 0x10000, 0x10000, 0, 0x5F0F3CF5, 3, EM, 0, 0)
        + pack(">4h2H3h", 0, DESCENT, ADVANCE, ASCENT, 0, 8, 2, 1, 0),
        "hhea": pack(">I3hH3h", 0x10000, ASCENT, DESCENT, GAP, ADVANCE, 1, 1, 11) + pack(">8h", 1, *[0] * 7)
        + pack(">H", n),
        "hmtx": pack(">Hh", ADVANCE, 1) * n,
        "loca": pack(f">{n + 1}I", *offsets),
        "maxp": pack(">I14H", 0x10000, n, points, points // 4, 0, 0, 2, *[0] * 8),
        "name": pack(">3H", 0, len(names), 6 + len(records)) + records + text,
        "post": pack(">IiHHI", 0x30000, 0, 0, 0, 1) + bytes(16),
    }
    checksum = lambda data: sum(unpack(f">{(len(data) + 3) // 4}I", data + bytes(-len(data) % 4))) & 0xFFFFFFFF
    power = 1 << (len(tables).bit_length() - 1)
    head = pack(">I4H", 0x10000, len(tables), 16 * power, power.bit_length() - 1, 16 * (len(tables) - power))
    at, body = 12 + 16 * len(tables), b""
    for tag, data in tables.items():
        head += tag.encode() + pack(">3I", checksum(data), at + len(body), len(data))
        body += data + bytes(-len(data) % 4)
    whole = bytearray(head + body)
    where = at + sum(len(d) + -len(d) % 4 for d in list(tables.values())[:3])
    whole[where + 8:where + 12] = pack(">I", 0xB1B0AFBA - checksum(bytes(whole)) & 0xFFFFFFFF)
    return bytes(whole)


ttf, source = map(Path, sys.argv[1:3])
known = letters()
hidden = {chr(0xE000 + ord(c)): [0, *rows] for c, rows in symbols().items()}
ttf.write_bytes(font(known | hidden))
order = [chr(32 + i) for i in range(95)] + sorted(c for c in known if ord(c) > 126) + sorted(hidden)
rows = lambda c: ", ".join(str(b << 1) for b in (known | hidden)[c] + [0] * (9 - len((known | hidden)[c])))
source.write_text("//! Written by scripts/dev/code-font.py: nine rows of six dots, the highest of the six bits at the left.\n"
                  f"pub const EXTRA: [char; {len(order) - 95}] = [{', '.join(f'{chr(39)}\\u{{{ord(c):x}}}{chr(39)}' for c in order[95:])}];\n"
                  f"pub const DOTS: [[u8; 9]; {len(order)}] = [\n" + "".join(f"    [{rows(c)}],\n" for c in order) + "];\n")
