"""Fetches the photographed surfaces and the evening sky from Poly Haven (polyhaven.com, all CC0) into godot/photos:

    pip install numpy pillow
    python3 godot/tools/photos/fetch.py [folder to keep the downloads in]

The results are kept in the repository, so this only needs running again after a change to SURFACES or SKY.
Each surface becomes name_colour.webp, name_detail.webp (the bump across and up, then how rough it is) and an entry in
photos.json: how many metres it covers, and what to multiply its colour by.
"""
import json
import sys
import tempfile
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image

# name in the game: (name at Poly Haven, metres across, brightness it should have on average, pixels)
SURFACES = {
    "brick": ("medieval_red_brick", 2.0, 0.125, 2048),
    "ashlar": ("sandstone_blocks_08", 3.0, 0.29, 2048),
    "render": ("painted_plaster_wall", 2.0, 0.44, 1024),
    "oldbrick": ("castle_brick_07", 2.5, 0.10, 2048),
    "concrete": ("concrete_wall_008", 2.7, 0.22, 1024),
    "pennant": ("stone_brick_wall_001", 2.5, 0.15, 2048),
    "slate": ("grey_roof_tiles_02", 1.5, 0.075, 1024),
    "asphalt": ("asphalt_04", 4.0, 0.058, 2048),
    "paving": ("concrete_pavement", 1.8, 0.165, 2048),
    "flags": ("stone_pavers", 2.0, 0.12, 2048),
    "setts": ("cobblestone_floor_08", 2.0, 0.12, 2048),
    "grass": ("leafy_grass", 2.0, 0.055, 2048),
    "bark": ("bark_platanus", 1.5, 0.075, 1024),
    "leaves": ("forest_leaves_03", 2.3, 0.045, 1024),
}
SKY = "belfast_sunset_puresky"
SKY_WHITE = 2.0  # what white means in sky.jpg, as a multiple of the sky's average brightness; stored as a square root

OUT = Path(__file__).resolve().parents[2] / "photos"


def get(url, to=None):
    if to and to.exists():
        return to
    request = urllib.request.Request(url, headers={"User-Agent": "texture-fetch"})
    data = urllib.request.urlopen(request, timeout=300).read()
    if not to:
        return json.loads(data)
    to.write_bytes(data)
    return to


def linear(v):
    return np.where(v <= 0.04045, v / 12.92, ((v + 0.055) / 1.055) ** 2.4)


def surface(name, cache):
    source, metres, wanted, pixels = SURFACES[name]
    files = get(f"https://api.polyhaven.com/files/{source}")

    def picture(kind, size):
        path = get(files[kind]["2k"]["jpg"]["url"], cache / f"{source}_{kind}.jpg")
        return Image.open(path).convert("RGB").resize((size, size), Image.LANCZOS)

    colour = picture("Diffuse", pixels)
    # The corners between stones and bricks are shaded a little in the picture itself.
    if "AO" in files:
        shade = 0.45 + 0.55 * np.asarray(picture("AO", pixels), np.float32) / 255
        colour = Image.fromarray((np.asarray(colour) * shade).astype(np.uint8))
    colour.save(OUT / f"{name}_colour.webp", quality=86, method=6)
    detail = np.asarray(picture("nor_gl", 1024)).copy()
    detail[..., 2] = np.asarray(picture("Rough", 1024))[..., 0]
    Image.fromarray(detail).save(OUT / f"{name}_detail.webp", quality=90, method=6)
    small = linear(np.asarray(colour.resize((128, 128), Image.BOX), np.float32) / 255).mean((0, 1))
    return {"metres": metres, "gain": round(float(wanted / (small @ [0.2126, 0.7152, 0.0722])), 3)}


def read_hdr(path):
    data = path.read_bytes()
    start = data.index(b"\n\n") + 2
    end = data.index(b"\n", start)
    _, height, _, width = data[start:end].split()
    width, height, at = int(width), int(height), end + 1
    rows = np.empty((height, 4, width), np.uint8)
    for y in range(height):
        at += 4  # says how long the row is
        for channel in range(4):
            x = 0
            while x < width:
                n = data[at]
                if n > 128:
                    rows[y, channel, x : x + n - 128] = data[at + 1]
                    x, at = x + n - 128, at + 2
                else:
                    rows[y, channel, x : x + n] = np.frombuffer(data, np.uint8, n, at + 1)
                    x, at = x + n, at + 1 + n
    return rows[:, :3].transpose(0, 2, 1) * np.exp2(rows[:, 3, :, None].astype(np.float32) - 136)


def sky(cache):
    url = get(f"https://api.polyhaven.com/files/{SKY}")["hdri"]["4k"]["hdr"]["url"]
    light = read_hdr(get(url, cache / f"{SKY}.hdr"))
    light = light[: light.shape[0] // 2]  # the part above the horizon
    bright = light @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    up = np.cos(np.linspace(0, np.pi / 2, len(light)))[::-1]
    average = float((bright.mean(1) * up).sum() / up.sum())
    print("sky: average", average, "most", float(bright.max() / average), "brightest column", int(bright[-200:].mean(0).argmax()))
    kept = np.sqrt(np.clip(light / average / SKY_WHITE, 0, 1))
    Image.fromarray((kept * 255 + np.random.default_rng(1).random(kept.shape)).clip(0, 255).astype(np.uint8)).save(OUT / "sky.jpg", quality=94, subsampling=0)
    return {"white": SKY_WHITE}


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    cache = Path(sys.argv[1] if len(sys.argv) > 1 else tempfile.mkdtemp())
    cache.mkdir(exist_ok=True)
    with ThreadPoolExecutor(4) as pool:
        entries = dict(zip(SURFACES, pool.map(lambda name: surface(name, cache), SURFACES)))
    entries["sky"] = sky(cache)
    (OUT / "photos.json").write_text(json.dumps(entries, indent=1) + "\n")
