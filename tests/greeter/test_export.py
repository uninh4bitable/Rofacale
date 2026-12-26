"""Login-screen data from the theme export (apply-app-theme.py: write_greeter and its helpers).

Run: python3 -I -m unittest discover -s tests/greeter -p 'test_*.py' -v
Needs ImageMagick (`magick`); the glyph atlas uses whatever font fc-match gives for Gallant.
"""

import importlib.util
import json
import os
import shutil
import subprocess
import tempfile
import time
import unittest
import unittest.mock
import zlib
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SCRIPT = REPO / "config" / "birthday" / "shell" / "scripts" / "apply-app-theme.py"
PALETTES = REPO / "scripts" / "greeter" / "palettes.py"

# The module reads its directories at import: point them at a throwaway tree first.
TMP = Path(tempfile.mkdtemp(prefix="greeter-export-"))
for _var, _sub in (("XDG_CACHE_HOME", "cache"), ("XDG_CONFIG_HOME", "config"),
                   ("XDG_DATA_HOME", "data")):
    os.environ[_var] = str(TMP / _sub)
os.environ["BIRTHDAY_GREETER_DIR"] = str(TMP / "greeter")
# A test never talks to the running compositor.
os.environ.pop("XDG_CURRENT_DESKTOP", None)
os.environ.pop("LILITH_SOCKET", None)


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


m = load("apply_app_theme", SCRIPT)
m.output_size = lambda: (1920, 1080)


def palettes():
    return load("greeter_palettes", PALETTES)


def tearDownModule():
    shutil.rmtree(TMP, ignore_errors=True)


def parse(text):
    """theme.conf.user as QSettings reads it: [General] keys, values trimmed, quotes dropped."""
    out, section = {}, None
    for line in text.splitlines():
        line = line.strip()
        if not line or line[0] in ";#":
            continue
        if line.startswith("["):
            section = line.strip("[]")
            continue
        key, _, value = line.partition("=")
        if section == "General":
            out[key.strip()] = value.strip().strip('"')
    return out


def magick(*args, data=None):
    return subprocess.run(["magick", *map(str, args)], input=data, check=True,
                          capture_output=True).stdout


def dims(path):
    return tuple(int(v) for v in magick("identify", "-format", "%w %h", path).split())


def gray(path):
    return magick(path, "-depth", "8", "gray:-")


def still(name="still.png"):
    """A 640x360 picture with every brightness in it."""
    path = TMP / "src" / name
    path.parent.mkdir(parents=True, exist_ok=True)
    if not path.exists():
        magick("-size", "640x360", "radial-gradient:white-black", "(", "-size", "640x360",
               "gradient:black-white", "-rotate", "90", "-resize", "640x360!", ")",
               "-compose", "multiply", "-composite", path)
    return path


def compose_reference(levels_png, glyphs_png, c, size):
    """The ASCII field as ascii.frag draws it at rest, in Python: 8-bit RGB, row-major."""
    cols, rows, cw, ch, n = (int(c[k]) for k in ("cols", "rows", "cellWidth", "cellHeight", "ramp"))
    gamma, cell_ground = float(c["gamma"]), float(c["cellGround"])
    lum, strip = gray(levels_png), gray(glyphs_png)
    assert len(lum) == cols * rows and len(strip) == n * cw * ch

    def rgb(key):
        return [int(c[key][i:i + 2], 16) / 255 for i in (1, 3, 5)]

    def mix(a, b, t):
        return [x + (y - x) * t for x, y in zip(a, b)]

    ground, deep, accent, ink = (rgb(k) for k in ("ground", "deep", "accent", "ink"))
    paper = c["paper"] == "true"
    lut = []
    for g in range(256):
        col = (mix(ground, ink, g / 255) if paper else
               mix(ground, deep, g / 127) if g < 128 else mix(deep, accent, (g - 128) / 127))
        lut.append(bytes(round(x * 255) for x in col))
    tiles = []
    for level in range(n):
        v = ((level + 1) / n) ** gamma
        tiles.append([b"".join(lut[int(v * (cell_ground * 255 + (1 - cell_ground)
                                            * strip[y * n * cw + level * cw + x]))]
                               for x in range(cw)) for y in range(ch)])
    w, h = size
    ox, oy = (w - cols * cw) // 2, (h - rows * ch) // 2
    blank = bytes(round(x * 255) for x in ground)
    out = bytearray()
    for y in range(h):
        cy = (y - oy) // ch
        if y < oy or cy >= rows:
            out += blank * w
            continue
        fy = (y - oy) % ch
        row = lum[cy * cols:(cy + 1) * cols]
        out += blank * ox
        out += b"".join(tiles[min(n - 1, v * n // 256)][fy] for v in row)
        out += blank * (w - ox - cols * cw)
    return bytes(out)


def close_fraction(a, b, tolerance=2):
    """Share of pixels whose every channel is within `tolerance` of the other image's."""
    assert len(a) == len(b)
    near = sum(1 for i in range(0, len(a), 3)
               if abs(a[i] - b[i]) <= tolerance and abs(a[i + 1] - b[i + 1]) <= tolerance
               and abs(a[i + 2] - b[i + 2]) <= tolerance)
    return near / (len(a) // 3)


class GreeterExport(unittest.TestCase):
    def setUp(self):
        self.dir = TMP / "greeter"
        shutil.rmtree(self.dir, ignore_errors=True)
        # The desktop's own rendering (and its key) would be copied: each test starts without it.
        shutil.rmtree(TMP / "cache" / "birthday" / "wallp", ignore_errors=True)
        (TMP / "cache" / "birthday" / "wallp").mkdir(parents=True)
        self.dir.mkdir(parents=True)
        m.GREETER_DIR = str(self.dir)
        m.output_size = lambda: (1920, 1080)

    def raster(self, theme, wallpaper=None):
        r = palettes().raster_set(theme)
        r["wallpaper"] = str(wallpaper or still())
        return r

    def test_wallpaper_looks(self):
        r = self.raster("crimson")
        self.assertEqual(m.wallpaper_look(r), "ascii")
        self.assertTrue(m.video_shaders(r)[0][0].endswith("raster-wallpaper.glsl"))
        self.assertEqual(m.video_shaders({**r, "look": "original"}), ([], ""))
        out = m.still_wallpaper(r["wallpaper"], {**r, "look": "original"}, (1280, 720))
        self.assertEqual(dims(out), (1280, 720))
        tint = {**r, "look": "tint"}
        self.assertTrue(os.path.exists(m.video_shaders(tint)[0][0]))
        self.assertTrue(m.still_wallpaper(r["wallpaper"], tint, (1280, 720)))

    def test_tint_ramp_runs_from_the_ground_up(self):
        for theme in ("crimson", "rofacale", "teal", "yellow", "purple", "white", "paper-coffee", "paper-soft-earth",
                      "paper-dark-royalty"):
            r = self.raster(theme)
            stops = m.tint_stops(r)
            for v, w in zip(stops[0], m.rgba(r["background"])):
                self.assertAlmostEqual(v, w, delta=0.01, msg=theme)
            if r.get("ink"):
                for v, w in zip(stops[-1], m.rgba(r["ink"])):
                    self.assertAlmostEqual(v, w, delta=0.01, msg=theme)
            else:
                # The theme's brightest tone, and nothing paler.
                top = max((m.rgba(r[k])[:3] for k in ("accent", "foreground")), key=m.to_oklab)
                for v, w in zip(stops[-1], top):
                    self.assertAlmostEqual(v, w, delta=0.01, msg=theme)
            light = [m.to_oklab(c)[0] for c in stops]
            self.assertEqual(light, sorted(light, reverse=light[0] > light[-1]), theme)

    def test_geometry_1080p(self):
        self.assertEqual(m.ascii_geometry((1920, 1080)), (5, 10, 384, 108))

    def test_palettes_crimson_matches_design(self):
        # DESIGN_SYSTEM.md ▸ Palette (Crimson Red)
        s = palettes().raster_set("crimson")
        self.assertEqual([s[k][:7] for k in ("background", "surface", "deep", "muted",
                                             "foreground", "accent")],
                         ["#0b0303", "#1e0909", "#591215", "#9b272b", "#e03b41", "#fb373e"])

    def test_conf_rofacale(self):
        c = parse(m.greeter_conf(palettes().raster_set("rofacale"), {}, (1920, 1080)))
        self.assertEqual((c["ground"], c["accent"], c["borderFocus"], c["onAccent"]),
                         ("#060001", "#8c001a", "#a8001f", "#060001"))
        self.assertEqual((c["paper"], c["light"], c["cols"], c["rows"]),
                         ("false", "false", "384", "108"))
        self.assertEqual((c["cellWidth"], c["cellHeight"], c["ramp"]), ("5", "10", "12"))
        self.assertEqual((c["clock24"], float(c["motionScale"]), float(c["cellGround"])),
                         ("true", 1.0, 0.2))

    def test_conf_paper_coffee(self):
        c = parse(m.greeter_conf(palettes().raster_set("paper-coffee"), {}, (1920, 1080)))
        self.assertEqual((c["ink"], c["paper"], c["light"], float(c["cellGround"])),
                         ("#5b4b3c", "true", "true", 0.0))

    def test_conf_dark_royalty(self):
        c = parse(m.greeter_conf(palettes().raster_set("paper-dark-royalty"), {}, (1920, 1080)))
        self.assertEqual((c["ink"], c["accent"], c["text"], c["paper"], c["light"]),
                         ("#000000", "#000000", "#ead4d2", "true", "false"))

    def test_conf_values_are_plain(self):
        # Nothing in the file may be a path, a list (a comma) or a second line.
        c = parse(m.greeter_conf(self.raster("crimson"), {"theme": "x\ny=1"}, (1920, 1080)))
        for key, value in c.items():
            self.assertNotIn("/", value, key)
            self.assertNotIn(",", value, key)
        self.assertNotIn("y", c)
        self.assertEqual(c["theme"], "")

    def test_prefs_from_payload(self):
        c = parse(m.greeter_conf(palettes().raster_set("crimson"),
                                 {"clock24": False, "motionScale": 0, "theme": "crimson"},
                                 (1920, 1080)))
        self.assertEqual((c["clock24"], float(c["motionScale"]), c["theme"]),
                         ("false", 0.0, "crimson"))

    def test_prefs_from_settings_json(self):
        cfg = TMP / "config" / "birthday"
        cfg.mkdir(parents=True, exist_ok=True)
        (cfg / "settings.json").write_text(json.dumps(
            {"clock": {"show24Hour": False, "showSeconds": True},
             "animations": {"speed": "slow", "reduceMotion": True}}))
        try:
            c = parse(m.greeter_conf(palettes().raster_set("crimson"), None, (1920, 1080)))
        finally:
            (cfg / "settings.json").unlink()
        self.assertEqual((c["clock24"], c["clockSeconds"], c["reduceMotion"]),
                         ("false", "true", "true"))
        self.assertEqual(float(c["motionScale"]), 1.8)

    def test_missing_dir_writes_nothing(self):
        m.GREETER_DIR = str(TMP / "absent")
        self.assertIsNone(m.write_greeter(self.raster("crimson")))
        self.assertFalse((TMP / "absent").exists())

    def test_write_files(self):
        self.assertIsNotNone(m.write_greeter(self.raster("crimson")))
        self.assertEqual(dims(self.dir / "levels.png"), (384, 108))
        self.assertEqual(dims(self.dir / "glyphs.png"), (60, 10))
        self.assertEqual(dims(self.dir / "raster.png"), (1920, 1080))
        c = parse((self.dir / "theme.conf.user").read_text())
        self.assertEqual((c["version"], c["outputWidth"], c["outputHeight"]), ("1", "1920", "1080"))
        for name in ("levels.png", "glyphs.png", "raster.png", "theme.conf.user"):
            self.assertEqual((self.dir / name).stat().st_mode & 0o777, 0o644, name)

    def check_formula(self, theme, size):
        m.output_size = lambda: size
        self.assertIsNotNone(m.write_greeter(self.raster(theme)))
        c = parse((self.dir / "theme.conf.user").read_text())
        ref = compose_reference(self.dir / "levels.png", self.dir / "glyphs.png", c, size)
        shown = magick(self.dir / "raster.png", "-depth", "8", "rgb:-")
        self.assertGreaterEqual(close_fraction(ref, shown), 0.999, theme)

    def test_formula_matches_raster_dark(self):
        self.check_formula("crimson", (1920, 1080))

    def test_formula_matches_raster_paper_off_size(self):
        # 1365x770: the grid (341x96 cells of 4x8) is centred with a 1 px and a 2 px margin.
        self.check_formula("paper-coffee", (1365, 770))

    def test_raster_copied_from_desktop_when_keys_match(self):
        r = self.raster("crimson")
        desk = m.raster_wallpaper(r["wallpaper"], r, (1920, 1080))
        self.assertIsNotNone(desk)
        # A marker in place of the desktop's picture, under its valid key: only a copy has it.
        Path(desk).write_bytes(b"desktop rendering")
        m.write_greeter(r)
        self.assertEqual((self.dir / "raster.png").read_bytes(), b"desktop rendering")

    def test_video_uses_first_frame(self):
        video = still().parent / "clip.mp4"
        video.write_bytes(b"not a real video")
        first = TMP / "cache" / "birthday" / "wallp" / "video-first.png"
        first.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(still(), first)
        self.assertEqual(m.greeter_source(self.raster("crimson", video)), str(first))
        first.unlink()
        self.assertIsNone(m.greeter_source(self.raster("crimson", video)))

    def test_unchanged_inputs_keep_files(self):
        r = self.raster("crimson")
        m.write_greeter(r)
        before = {p.name: p.stat().st_mtime_ns for p in self.dir.iterdir()}
        start = time.monotonic()
        m.write_greeter(r)
        elapsed = time.monotonic() - start
        after = {p.name: p.stat().st_mtime_ns for p in self.dir.iterdir()}
        self.assertEqual(before, after)
        self.assertLess(elapsed, 0.05)


class TerminalFlesh(unittest.TestCase):
    """write_ghostty: the inks go into a copy of the shader, and the words can be read on them."""

    def test_wears_the_inks(self):
        base = Path(m.CONFIG) / "ghostty"
        base.mkdir(parents=True, exist_ok=True)
        flesh = (REPO / "config" / "ghostty" / "flesh.glsl").read_text()
        (base / "flesh.glsl").write_text(flesh)
        inks = [0, 0, 0xEFD6DA, 0xED93A0, 0xEA4F66, 0xE80C2C, 0x610512, 0xFF1A38] + [0x202020 + i * 0x010101 for i in range(104)]
        with unittest.mock.patch.object(m, "session_pids", lambda name: set()):
            self.assertTrue(m.write_ghostty(inks))
            self.assertFalse(m.write_ghostty(inks))
        worn = (base / "worn.glsl").read_text()
        differ = [(a, b) for a, b in zip(flesh.splitlines(), worn.splitlines()) if a != b]
        self.assertEqual(len(differ), 1)
        self.assertEqual(differ[0][1].count("0x"), 112)
        colors = (base / "colors.ghostty").read_text()
        self.assertIn("background = 000000", colors)
        self.assertEqual(colors.count("palette = "), 16)
        self.assertIn("custom-shader = worn.glsl", colors)


class DiscordTheme(unittest.TestCase):
    """write_discord: every name in the theme gets an ink, and it never stops the rest of the export."""

    INKS = [0, 0, 0xEFD6DA, 0xED93A0, 0xEA4F66, 0xE80C2C, 0x610512, 0xFF1A38] + [0x202020 + i * 0x010101 for i in range(104)]

    def test_wears_the_inks(self):
        themes = Path(m.DATA) / "discord-phoenix" / "sunbird" / "themes"
        self.assertFalse(m.write_discord(self.INKS))  # no Discord here
        themes.mkdir(parents=True)
        rules = (REPO / "config" / "discord" / "birthday.theme.css.in").read_text()
        (themes / "birthday.theme.css.in").write_text(rules)
        self.assertFalse(m.write_discord([0]))
        self.assertTrue(m.write_discord(self.INKS))
        self.assertFalse(m.write_discord(self.INKS))
        worn = (themes / "birthday.theme.css").read_text()
        self.assertNotIn("$", worn)
        self.assertIn("--text-strong: #efd6da;", worn)
        self.assertEqual(len(worn.splitlines()), len(rules.splitlines()))

    def test_paper_takes_the_dark_shades(self):
        night, paper = m.discord_inks(self.INKS), m.discord_inks([0, 0xF0E8D8] + self.INKS[2:])
        self.assertLess(paper["meat"], night["meat"])
        self.assertLess(paper["wet"], paper["meat"])


class ZenTheme(unittest.TestCase):
    """write_zen: the pictures of config/zen take the inks of a theme, and nothing else in them changes."""

    INKS = [i * 0x010203 for i in range(112)]

    def test_wears_the_inks(self):
        base = Path(m.CONFIG) / "zen" / "a.Default Profile" / "chrome" / "birthday"
        with unittest.mock.patch.object(m, "HOME", str(TMP / "home")):  # never the real ~/.zen
            self.assertFalse(m.write_zen(self.INKS))  # no Zen here
            shutil.copytree(REPO / "config" / "zen" / "birthday", base)
            was = {p.name: p.read_bytes() for p in base.iterdir()}
            self.assertFalse(m.write_zen([0]))
            self.assertTrue(m.write_zen(self.INKS))
            self.assertFalse(m.write_zen(self.INKS))
        pictures = sorted(base.glob("*.png"))
        self.assertEqual(len(pictures), 5)
        for path in pictures:
            old, new = was[path.name], path.read_bytes()
            at = new.index(b"PLTE")
            self.assertEqual(new[at + 4:at + 340], b"".join(c.to_bytes(3, "big") for c in self.INKS))
            self.assertEqual(int.from_bytes(new[at + 340:at + 344], "big"), zlib.crc32(new[at:at + 340]))
            self.assertEqual((new[:at], new[at + 344:]), (old[:at], old[at + 344:]))
        self.assertNotEqual((base / "inks.css").read_bytes(), was["inks.css"])
        self.assertEqual((base / "zen.css").read_bytes(), was["zen.css"])


if __name__ == "__main__":
    unittest.main()
