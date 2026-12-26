"""The fire engine's markings, drawn as one picture. The upper part has the sides of the cab and of the body unrolled, as
in skin.py, and the lower part the lettering. Alpha is 1 on vinyl and 0 on bare red paint."""
import os
import sys

import numpy as np
import skia

sys.path.insert(1, os.path.join(os.path.dirname(os.path.abspath(__file__)), "../police_car"))
import livery
from livery import YELLOW, _paint, _path, text
from plan import BODY, CAB, MARKED

WIDE, HIGH = 8192, 4096
SCALE = 740.0
TOP = 3.0  # metres up, at the upper edge of the picture
CAB_FROM, BODY_FROM = 1.15, 0.0  # where each part of the picture begins along the skin
CAB_AT = int((BODY.end - 1.1) * SCALE)  # and in pixels
RED, WHITE, SILVER = 0xFFC4160F, 0xFFECEEEE, 0xFFA9ADB0
DECALS = {  # size in metres, and place in pixels
    "fire": (1.18, 0.19, (40, 2280)), "service": (3.9, 0.30, (1200, 2280)), "door": (0.62, 0.50, (40, 2700)),
    "back": (1.5, 0.22, (1400, 2700)), "plate_front": (0.52, 0.111, (3000, 2700)), "plate_rear": (0.52, 0.111, (3000, 2900)), "sign": (0.62, 0.15, (3700, 2700)),
}
DECAL_SCALE = 860.0


def cab_place(flat):
    return np.stack([(CAB_AT + (flat[:, 0] - CAB_FROM) * SCALE) / WIDE, (TOP - flat[:, 1]) * SCALE / HIGH], 1)


def body_place(flat):
    return np.stack([(flat[:, 0] - BODY_FROM) * SCALE / WIDE, (TOP - flat[:, 1]) * SCALE / HIGH], 1)


def _box(c, a, b, low, high, colour):
    c.drawRect(skia.Rect.MakeLTRB(min(a, b), low, max(a, b), high), _paint(colour))


def _squares(c, skin, ahead, behind, low, high, size=0.62, rows=2, start=0):
    """Yellow squares on the red paint."""
    count = int(round((ahead - behind) / size))
    tall = (high - low) / rows
    for i in range(count):
        a, b = ahead + (behind - ahead) * i / count, ahead + (behind - ahead) * (i + 1) / count
        for row in range(rows):
            _box(c, skin.at_side(a), skin.at_side(b), low + row * tall, low + (row + 1) * tall, YELLOW if (i + row + start) % 2 == 0 else RED)


def _cab(c):
    low, high = MARKED[0] - 0.28, MARKED[0] + 0.24
    _squares(c, CAB, 3.56, 0.80, low - 0.02, high - 0.06, size=0.55)
    # Round the corner to the lamps: yellow.
    _box(c, CAB.at_side(3.56), CAB.end - 0.80, low - 0.02, high - 0.06, YELLOW)
    # A white line under the windows.
    _box(c, CAB.at_side(0.78), CAB.at_side(3.56), high - 0.045, high - 0.015, WHITE)
    _box(c, CAB.at_side(0.78), CAB.at_side(3.50), 2.56, 2.60, WHITE)


def _body(c):
    side = BODY.at_side
    _squares(c, BODY, 0.66, -3.86, *MARKED, size=0.62, start=1)
    _box(c, side(-3.86), side(0.66), 2.40, 2.435, YELLOW)
    _box(c, side(-3.86), side(0.66), 2.79, 2.825, YELLOW)
    # The back: stripes that climb towards the middle.
    edge = float(side(-3.88))
    c.save()
    c.clipRect(skia.Rect.MakeLTRB(-0.1, 0.4, edge, 2.40), skia.ClipOp.kIntersect, True)
    c.drawPaint(_paint(YELLOW))
    for i in range(-8, 14):
        a = i * 0.36
        c.drawPath(_path([(a, 2.6), (a + 0.18, 2.6), (a + 0.18 + 2.0, 0.6 - 0.2), (a + 2.0, 0.6 - 0.2)]), _paint(RED))
    c.restore()


def _crest(c, x, y, r):
    """A star with a ring, in the manner of British brigades, but of no real one."""
    c.save()
    c.translate(x, y)
    c.scale(r, r)
    points = []
    for i in range(16):
        a = i * np.pi / 8
        far = 1.0 if i % 2 == 0 else 0.62
        points.append((np.sin(a) * far, np.cos(a) * far))
    c.drawPath(_path(points), _paint(0xFFD9DCDF))
    c.drawPath(_path(points), _paint(0xFF33373C, 0.03))
    c.drawCircle(0, 0, 0.55, _paint(0xFF8F1410))
    c.drawCircle(0, 0, 0.55, _paint(0xFFE8E9EA, 0.05))
    c.drawPath(_path([(-0.26, -0.08), (0.26, -0.08), (0.17, -0.22), (-0.17, -0.22)]), _paint(0xFFF0F0F0))
    # A flame over the ship.
    c.drawPath(_path([(0, 0.38), (0.13, 0.17), (0.15, 0.04), (0.08, -0.05), (-0.08, -0.05), (-0.15, 0.04), (-0.10, 0.16), (-0.05, 0.12)]), _paint(0xFFF0B51F))
    for k in (-0.28, -0.35):
        c.drawPath(_path([(t, k + 0.02 * np.sin(t * 30)) for t in np.linspace(-0.26, 0.26, 40)], False), _paint(0xFFF0F0F0, 0.028))
    c.restore()


def _decal(c, name):
    if name == "fire":
        text(c, "FIRE", 0, 0, 0.165, WHITE, stretch=1.45, gap=20)
    elif name == "service":
        text(c, "HARBOURSIDE FIRE & RESCUE", 0, 0, 0.180, WHITE, stretch=0.86, gap=7)
    elif name == "door":
        c.drawRRect(skia.RRect.MakeRectXY(skia.Rect.MakeLTRB(-0.30, -0.245, 0.30, 0.245), 0.05, 0.05), _paint(0xFFB01410))
        _crest(c, 0, 0.06, 0.17)
        text(c, "HARBOURSIDE", 0, -0.165, 0.040, WHITE, gap=5)
        text(c, "FIRE & RESCUE", 0, -0.222, 0.033, WHITE, gap=5)
    elif name == "back":
        text(c, "FIRE & RESCUE", 0, 0, 0.125, WHITE, stretch=0.88, gap=8)
    elif name == "sign":
        c.drawPaint(_paint(0xFF101010))
        text(c, "KEEP BACK 50 m", 0, 0, 0.050, 0xFFF2F2F2, stretch=0.88, gap=3)
    else:
        c.drawPaint(_paint(0xFFE4E4DE if name.endswith("front") else 0xFFE8B400))
        text(c, "WX75 QIF", 0, 0.002, 0.079, 0xFF0A0A0A, stretch=0.72, gap=14)


def draw(file):
    surface = skia.Surface.MakeRaster(skia.ImageInfo.Make(WIDE, HIGH, skia.kRGBA_8888_ColorType, skia.kPremul_AlphaType))
    c = surface.getCanvas()
    c.clear(0)
    for part, left, right, start in ((_body, 0, CAB_AT - 8, BODY_FROM), (_cab, CAB_AT, WIDE, CAB_FROM)):
        c.save()
        c.clipRect(skia.Rect.MakeLTRB(left, 0, right, 2240))
        c.translate(left, 0)
        c.scale(SCALE, -SCALE)
        c.translate(-start, -TOP)
        part(c)
        c.restore()
    for name, (w, h, (x, y)) in DECALS.items():
        c.save()
        c.translate(x, y)
        c.clipRect(skia.Rect.MakeWH(w * DECAL_SCALE, h * DECAL_SCALE))
        c.scale(DECAL_SCALE, -DECAL_SCALE)
        c.translate(w / 2, -h / 2)
        _decal(c, name)
        c.restore()
    from PIL import Image

    a = surface.toarray(colorType=skia.kRGBA_8888_ColorType).astype(np.float32)
    alpha = a[..., 3:] / 255
    bare = np.array([0xB0, 0x14, 0x10], np.float32)
    rgb = a[..., :3] * alpha + bare * (1 - alpha)  # so that edges blend into the paint
    Image.fromarray(np.concatenate([rgb, a[..., 3:]], 2).round().astype(np.uint8), "RGBA").save(file, optimize=True)


def decal_place(name, across, up):
    """Where in the picture a place on some lettering is, from its middle, as it is read."""
    w, h, (px, py) = DECALS[name]
    return np.stack([(px + (across + w / 2) * DECAL_SCALE) / WIDE, (py + (h / 2 - up) * DECAL_SCALE) / HIGH], 1)
