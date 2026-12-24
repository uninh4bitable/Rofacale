"""Build local/parasite/preview/index.html from the real pack and the real engine.

preview.py ICON_ROOT PALETTE.json [VIEW]     VIEW: lilith/ of an older theme, to compare
"""
import base64
import json
import pathlib
import re
import struct
import subprocess
import sys

repo = pathlib.Path(__file__).resolve().parents[2]
root, palette = pathlib.Path(sys.argv[1]), sys.argv[2]
work = repo / "local/parasite"
b64 = lambda raw: base64.b64encode(raw).decode()


def inks(path):
    subprocess.run([repo / "native/target/release/birthday-parasite", "render", root, path, "loop"], check=True)
    raw = (root / "Birthday-Parasite/lilith/inks").read_bytes()
    return ["#%06x" % (c & 0xFFFFFF) for c in struct.unpack("<9I", raw[8:])]


STEPS = int(re.search(r"#define FLESH_STEPS (\d+)", (repo / "compositor/lilith/patches/0044-birthday-parasite.patch").read_text())[1]) - 1


def film(hold, names):
    raw = subprocess.run([work / "flesh", root / "Birthday-Parasite/lilith/pack", "film", str(hold), *names], check=True, capture_output=True).stdout
    return b64(bytes(raw[i] | raw[i + 1] << 4 for i in range(0, len(raw), 2)))


def old(view):
    view = pathlib.Path(view)
    raw = (view / "inks").read_bytes()
    return {"pack": b64((view / "pack").read_bytes()), "inks": ["#%06x" % (c & 0xFFFFFF) for c in struct.unpack("<9I", raw[8:])]}


others = {"rofacale": "rofacale", "paper-coffee": "paper-coffee", "cyan": "cyan", "purple": "purple", "lime": "lime"}
walk = ["default", "pointer", "text", "grab", "grabbing", "move", "nwse-resize", "crosshair", "wait", "not-allowed", "zoom-in", "help", "default"]
pack_inks = inks(palette)
data = {
    "steps": STEPS,
    "pack": b64((root / "Birthday-Parasite/lilith/pack").read_bytes()),
    "inks": pack_inks,
    "others": {k: inks(work / "palettes" / (v + ".json")) for k, v in others.items()},
    "walk": {"names": walk, "hold": 22, "raw": film(22, walk)},
    "drag": {"names": ["default", "grab", "grabbing", "default"], "hold": 30, "raw": film(30, ["default", "grab", "grabbing", "default"])},
    "old": old(sys.argv[3]) if len(sys.argv) > 3 else None,
}
out = work / "preview"
out.mkdir(exist_ok=True)
page = (repo / "tests/parasite/preview.html").read_text().replace("/*DATA*/null", json.dumps(data))
(out / "index.html").write_text(page)
print(out / "index.html", len(page) // 1024, "KiB")
