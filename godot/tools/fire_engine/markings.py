"""The fire engine's markings, drawn as one picture. The upper part has the sides of the cab and of the body unrolled, as
in skin.py, and the lower part the lettering. Alpha is 1 on vinyl and 0 on bare red paint.
It follows photographs of WU21 LYC, the engine of Temple fire station in Bristol."""
import os
import sys

import numpy as np
import skia

sys.path.insert(1, os.path.join(os.path.dirname(os.path.abspath(__file__)), "../police_car"))
import livery
from livery import YELLOW, _paint, _path, text
from plan import BAND, BODY, CAB, FRONT_BAND, HALF, LOCKERS, SKIRT, STRIPE

WIDE, HIGH = 8192, 4096
SCALE = 740.0
TOP = 3.0  # metres up, at the upper edge of the picture
CAB_FROM, BODY_FROM = 1.15, 0.0  # where each part of the picture begins along the skin
CAB_AT = int((BODY.end - 1.1) * SCALE)  # and in pixels
RED, WHITE, SILVER, ORANGE = 0xFFB8130E, 0xFFECEEEE, 0xFFC9CCCE, 0xFFFF5518
BLUE, BLACK, PANEL = 0xFF14407E, 0xFF0A0A0B, 0xFF2D2E30
DECALS = {  # size in metres, and place in pixels
    "service": (2.52, 0.13, (40, 2290)), "fire": (0.36, 0.17, (2260, 2290)), "fire_back": (0.36, 0.17, (2620, 2290)), "badge": (1.0, 0.26, (2980, 2290)),
    "maker": (0.30, 0.050, (3900, 2290)), "builder": (0.34, 0.050, (3900, 2360)), "door": (0.86, 0.29, (40, 2560)), "station": (0.30, 0.15, (840, 2560)),
    "web": (0.56, 0.15, (1160, 2560)), "tag": (0.34, 0.055, (1700, 2560)), "plate_front": (0.52, 0.111, (2100, 2600)), "plate_rear": (0.285, 0.203, (2640, 2600)),
}
DECAL_SCALE = 860.0


def cab_place(flat):
    return np.stack([(CAB_AT + (flat[:, 0] - CAB_FROM) * SCALE) / WIDE, (TOP - flat[:, 1]) * SCALE / HIGH], 1)


def body_place(flat):
    return np.stack([(flat[:, 0] - BODY_FROM) * SCALE / WIDE, (TOP - flat[:, 1]) * SCALE / HIGH], 1)


def _box(c, a, b, low, high, colour):
    c.drawRect(skia.Rect.MakeLTRB(min(a, b), low, max(a, b), high), _paint(colour))


def _cab(c):
    # The stripe along the doors, with an orange edge above and below, and the wider one over the nose.
    low, high = STRIPE
    side = CAB.at_side
    c.save()
    c.clipRect(skia.Rect.MakeLTRB(0, 0, float(side(3.62)), 3), skia.ClipOp.kIntersect, True)
    _box(c, 0, CAB.end, low - 0.034, high + 0.034, ORANGE)
    _box(c, 0, CAB.end, low, high, YELLOW)
    c.restore()
    low, high = FRONT_BAND
    edge = CAB.end - 0.862
    top = [(CAB.end + 0.05, high - 0.012), (CAB.end - 0.45, high - 0.010), (CAB.end - 0.70, high), (edge, high + 0.035)]
    c.drawPath(_path([(CAB.end + 0.05, low - 0.004), *[(x, y + 0.012) for x, y in top], (edge, low - 0.004)]), _paint(ORANGE))
    c.drawPath(_path([(CAB.end + 0.05, low), *top, (edge, low)]), _paint(YELLOW))


def _body(c):
    side = BODY.at_side
    edge = float(side(-HALF + 0.05))
    # Orange round the body and between the lockers.
    low, high = BAND
    front = float(side(0.55))
    first, short, last = LOCKERS
    for a, b, bottom in ((0.55, first[0], 0.40), (first[1], short[0], 0.40), (short[1], last[0], 0.95), (last[1], -HALF + 0.05, 0.5)):
        a, b = float(side(a)), float(side(b))
        middle, half = (a + b) / 2, min(abs(a - b) / 2 - 0.012, 0.035)
        _box(c, middle - half, middle + half, bottom, low, ORANGE)
    c.drawPath(_path([(float(side(s)), y + up) for up, line in ((0, SKIRT), (0.045, SKIRT[::-1])) for s, y in line]), _paint(ORANGE))
    _box(c, edge, front, low - 0.022, high + 0.022, ORANGE)
    _box(c, edge, front, low, high, YELLOW)
    # The back: stripes that climb towards the middle, and red corners at the top for the lamps.
    c.save()
    c.clipRect(skia.Rect.MakeLTRB(-0.1, 0.4, edge - 0.045, 2.56), skia.ClipOp.kIntersect, True)
    c.drawPaint(_paint(YELLOW))
    for i in range(-9, 15):
        a = i * 0.40 + 0.05
        c.drawPath(_path([(a, 2.6), (a + 0.20, 2.6), (a + 0.20 + 2.35, 0.25), (a + 2.35, 0.25)]), _paint(RED))
    _box(c, 0.80, 1.25, 2.26, 2.6, RED)
    _box(c, 0.82, 0.99, 2.42, 2.54, YELLOW)
    c.restore()


def _crest(c, x, y, r):
    """A star with a ring, after the badge that British brigades share. The device in the ring is a simple flame, not
    the brigade's own."""
    c.save()
    c.translate(x, y)
    c.scale(r, r)
    points = []
    for i in range(16):
        a = i * np.pi / 8
        far = 1.0 if i % 2 == 0 else 0.60
        points.append((np.sin(a) * far, np.cos(a) * far))
    c.drawPath(_path(points), _paint(0xFFE9EBEC))
    for i in range(16):
        c.drawPath(_path([(0, 0), points[i]], False), _paint(0xFFB9BDC0, 0.022))
    c.drawCircle(0, 0, 0.50, _paint(0xFF24282C))
    c.drawCircle(0, 0, 0.43, _paint(0xFFE9EBEC))
    c.drawPath(_path([(0, 0.36), (0.15, 0.12), (0.20, -0.06), (0.10, -0.28), (-0.10, -0.28), (-0.20, -0.06), (-0.12, 0.14), (-0.05, 0.06)]), _paint(0xFF24282C))
    c.restore()


def _slanted(c, words, x, y, height, colour, stretch, gap):
    c.save()
    c.translate(x, y)
    c.skew(0.22, 0)
    text(c, words, 0, 0, height, colour, stretch=stretch, gap=gap)
    c.restore()


def _decal(c, name):
    if name in ("fire", "fire_back"):
        c.drawPaint(_paint(PANEL))
        if name == "fire_back":  # to be read in a mirror
            c.scale(-1, 1)
        text(c, "FIRE", 0, 0, 0.125, SILVER, stretch=0.86, gap=6)
    elif name == "service":
        c.drawPaint(_paint(YELLOW))
        text(c, "AVON FIRE & RESCUE SERVICE", 0, 0, 0.098, BLUE, stretch=1.13, gap=4)
    elif name == "badge":
        c.drawPaint(_paint(PANEL))
        c.drawPath(_path([(-0.485, -0.125), (-0.43, -0.125), (0.485, 0.125), (0.43, 0.125)]), _paint(SILVER))
        c.drawCircle(0, 0, 0.088, _paint(PANEL))
        c.drawCircle(0, 0, 0.071, _paint(SILVER, 0.021))
        _box(c, -0.083, 0.083, -0.019, 0.019, 0xFF24282C)
        text(c, "VOLVO", 0, 0, 0.024, SILVER, stretch=1.05, gap=8)
    elif name == "maker":
        c.drawPaint(_paint(BLACK))
        text(c, "VOLVO", 0, 0, 0.034, SILVER, stretch=1.45, gap=14, name="Liberation Serif")
    elif name in ("builder", "tag"):
        c.drawPaint(_paint(BLACK))
        at = -0.045 if name == "builder" else 0
        _slanted(c, "Emergency", at - 0.035, 0, 0.026, WHITE, 0.86, 0)
        _slanted(c, "one", at + 0.092, 0, 0.026, 0xFFE0281C, 0.95, 0)
        if name == "builder":
            text(c, "FL", 0.135, 0, 0.034, SILVER, gap=5)
    elif name == "door":
        # The tag has a cut-off lower corner.
        tag = [(-0.24, 0.080), (0.420, 0.080), (0.395, -0.080), (-0.24, -0.080)]
        c.drawPath(_path(tag), _paint(0xFF9C100C))
        c.drawPath(_path(tag), _paint(WHITE, 0.007))
        _slanted(c, "AVON", 0.000, 0.028, 0.056, WHITE, 1.25, 6)
        _slanted(c, "FIRE & RESCUE", 0.112, -0.040, 0.036, WHITE, 1.16, 4)
        _crest(c, -0.285, 0, 0.140)
    elif name == "station":
        text(c, "Station 09", 0, 0.030, 0.036, WHITE, gap=3)
        text(c, "Temple", 0, -0.034, 0.036, WHITE, gap=3)
    elif name == "web":
        text(c, "Follow us @AvonFireRescue", 0, 0.032, 0.030, WHITE, stretch=0.92, gap=1)
        text(c, "www.avonfire.gov.uk", 0, -0.036, 0.030, WHITE, stretch=0.92, gap=1)
    elif name == "plate_front":
        c.drawPaint(_paint(0xFFE4E4DE))
        text(c, "WU21 LYC", 0, 0.002, 0.079, BLACK, stretch=0.72, gap=14)
    else:
        c.drawPaint(_paint(0xFFE8B400))
        text(c, "WU21", 0, 0.047, 0.074, BLACK, stretch=0.72, gap=14)
        text(c, "LYC", 0, -0.047, 0.074, BLACK, stretch=0.72, gap=14)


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
