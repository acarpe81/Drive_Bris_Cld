"""The ambulance's markings, drawn as one picture: each side, the front, the back and the roof, seen square on.

The colours and squares follow the usual British pattern. The service named here is invented, with a crest of its own.
The picture's alpha is 1 on reflective vinyl and 0 on bare yellow paint.
"""
import numpy as np
import skia

import livery
import van
from livery import _paint, _path, text
from mesh import Patch

WIDE, HIGH = 8192, 4096
SCALE = 690.0  # pixels for each metre
PAINT = (0xF2, 0xD4, 0x2C)
YELLOW, GREEN, RED, BARE, WHITE, BLACK = 0xFFE3EA14, 0xFF04713B, 0xFFC91E17, 0x00F2D42C, 0xFFE8EAEA, 0xFF08090A
SERVICE = "HARBOURSIDE AMBULANCE SERVICE"
# Each view's left edge and top in the picture, and the place on the van that is drawn there.
LONG, TALL, ACROSS = 5.96, 2.72, 2.10
VIEWS = {"right": (0, 0), "left": (4100, 0), "front": (0, 1900), "back": (1480, 1900), "top": (2960, 1900)}


def place(p):
    """Cuts a patch up by the way it faces and finds each part's share of the picture."""
    way = np.cross(p.v[p.f[:, 1]] - p.v[p.f[:, 0]], p.v[p.f[:, 2]] - p.v[p.f[:, 0]])
    mean = p.n[p.f].mean(1)
    way = np.where((way * mean).sum(1, keepdims=True) < 0, -way, way)
    way /= np.maximum(np.linalg.norm(way, axis=1, keepdims=True), 1e-12)
    pick = np.where(np.abs(way[:, 0]) > 0.62, np.where(way[:, 0] > 0, 0, 1), np.where(way[:, 1] > 0.72, 4, np.where(way[:, 2] > 0, 2, 3)))
    made = []
    for i, name in enumerate(VIEWS):
        if not (pick == i).any():
            continue
        q = Patch(p.v, p.f[pick == i], p.n).tidy()
        x, y, s = q.v.T
        # Laid out as you see them, standing in front of each. The roof is seen with the van's front to the left.
        a, b = {"right": (LONG / 2 + s, TALL - y), "left": (LONG / 2 - s, TALL - y), "front": (ACROSS / 2 - x, TALL - y),
                "back": (ACROSS / 2 + x, TALL - y), "top": (LONG / 2 - s, ACROSS / 2 + x)}[name]
        left, up = VIEWS[name]
        q.uv = np.stack([(left + a * SCALE) / WIDE, (up + b * SCALE) / HIGH], 1)
        made.append(q)
    return made


def crest(c, x, y, r):
    """A plain ring with a cross and a small ship, like no real service's."""
    c.save()
    c.translate(x, y)
    c.scale(r, r)
    c.drawCircle(0, 0, 1.0, _paint(WHITE))
    c.drawCircle(0, 0, 0.95, _paint(GREEN))
    c.drawCircle(0, 0, 0.66, _paint(WHITE))
    for w, h in ((0.17, 0.50), (0.50, 0.17)):
        c.drawRect(skia.Rect.MakeLTRB(-w, -h, w, h), _paint(GREEN))
    f = skia.Font(skia.Typeface("Liberation Sans", skia.FontStyle.Bold()), 15)
    for words, start, way in (("HARBOURSIDE", -0.92, 1), ("AMBULANCE", 0.72, -1)):
        for i, w in enumerate(words):
            a = start + (i / (len(words) - 1)) * 2 * abs(start) * (1 if way > 0 else -1)
            c.save()
            c.rotate(-np.degrees(a))
            c.translate(0, 0.72 if way > 0 else -0.90)
            c.scale(0.016, -0.016)
            c.drawString(w, -f.measureText(w) / 2, 0, f, _paint(WHITE))
            c.restore()
    c.restore()


def _view(c, name, wide, high):
    """Gets the canvas ready to draw in metres: across from the middle of the van, and up from the road."""
    left, up = VIEWS[name]
    c.save()
    c.translate(left, up)
    c.clipRect(skia.Rect.MakeWH(wide * SCALE, high * SCALE))
    c.scale(SCALE, -SCALE)
    c.translate(wide / 2, -high)


def _squares(c, low, high, size, columns, first=0):
    half = (high - low) / 2
    for row in range(2):
        for i in range(-columns, columns):
            c.drawRect(skia.Rect.MakeLTRB(i * size, low + row * half, (i + 1) * size, low + (row + 1) * half), _paint(GREEN if (i + row + first) % 2 == 0 else YELLOW))


def _side(c, name):
    sign = 1 if name == "right" else -1  # the front is towards +x on the right-hand side's picture
    _view(c, name, LONG, TALL)
    _squares(c, 0.655, 1.245, 0.60, 6, 0 if sign > 0 else 1)
    c.drawRect(skia.Rect.MakeLTRB(-3, 0.40, 3, 0.545), _paint(YELLOW))
    c.drawRect(skia.Rect.MakeLTRB(-3, 2.225, 3, 2.30), _paint(GREEN))
    # Bare paint round the front corners, where this picture meets the one of the front, and round the wheels.
    c.drawRect(skia.Rect.MakeLTRB(2.4, 0, 3, 1.3) if sign > 0 else skia.Rect.MakeLTRB(-3, 0, -2.4, 1.3), _paint(BARE))
    for s in (-van.AXLE, van.AXLE):
        c.drawCircle(s, van.WHEEL, van.ARCH + 0.03, _paint(BARE))
    text(c, "AMBULANCE", sign * -1.62, 1.90, 0.225, GREEN, stretch=0.86, gap=7)
    text(c, SERVICE, sign * -1.62, 1.635, 0.062, GREEN, gap=3)
    text(c, "In an emergency call 999", sign * -1.62, 1.46, 0.060, GREEN, gap=1)
    crest(c, sign * 1.505, 0.950, 0.19)
    text(c, "HA21", sign * 0.33, 2.115, 0.075, GREEN, gap=3)
    c.restore()


def draw(file):
    surface = skia.Surface.MakeRaster(skia.ImageInfo.Make(WIDE, HIGH, skia.kRGBA_8888_ColorType, skia.kPremul_AlphaType))
    c = surface.getCanvas()
    c.clear(0)
    _side(c, "right")
    _side(c, "left")

    # The front: the word is back to front, to be read in the mirror of the car ahead.
    _view(c, "front", ACROSS, TALL)
    c.save()
    c.scale(-1, 1)
    text(c, "AMBULANCE", 0, 2.315, 0.120, GREEN, stretch=1.0, gap=8)
    c.restore()
    _squares(c, 0.585, 0.715, 0.13, 5)
    c.restore()

    # The back: red and yellow stripes that climb towards the middle.
    _view(c, "back", ACROSS, TALL)
    c.save()
    c.clipRect(skia.Rect.MakeLTRB(-1.05, 0.40, 1.05, 2.12))
    c.drawPaint(_paint(YELLOW))
    for i in range(-16, 14):
        a = i * 0.32
        for way in (-1, 1):
            c.save()
            c.clipRect(skia.Rect.MakeLTRB(0, 0, 1.1, 3) if way > 0 else skia.Rect.MakeLTRB(-1.1, 0, 0, 3))
            c.drawPath(_path([(way * a, 3.0), (way * (a + 0.16), 3.0), (way * (a + 0.16 + 3.0), 0.0), (way * (a + 3.0), 0.0)]), _paint(RED))
            c.restore()
    c.restore()
    c.drawRect(skia.Rect.MakeLTRB(-1.1, 2.12, 1.1, 2.72), _paint(BARE))
    text(c, "AMBULANCE", 0, 2.225, 0.125, GREEN, stretch=0.95, gap=8)
    c.drawRect(skia.Rect.MakeLTRB(-0.62, 1.265, 0.62, 1.365), _paint(YELLOW))
    text(c, SERVICE, 0, 1.315, 0.050, GREEN, gap=3)
    c.restore()

    # The roof, with a call sign for the helicopter.
    left, up = VIEWS["top"]
    c.save()
    c.translate(left, up)
    c.clipRect(skia.Rect.MakeWH(LONG * SCALE, ACROSS * SCALE))
    c.scale(SCALE, SCALE)
    c.translate(LONG / 2, ACROSS / 2)
    c.concat(skia.Matrix.MakeAll(0, 1, 0, 1, 0, 0, 0, 0, 1))  # read from behind
    c.scale(1, -1)
    text(c, "HA21", 0, -1.92, 0.30, BLACK, stretch=0.92, gap=5)
    c.translate(0, 2.42)
    c.scale(1, -1)
    text(c, "AMBULANCE", 0, 0, 0.170, GREEN, stretch=0.80, gap=8)  # back to front again, on the bonnet
    c.restore()

    # Number plates, from the police car's drawing board.
    livery.DECALS = PLATES
    for name, (w, h, (x, y)) in PLATES.items():
        c.save()
        c.translate(x, y)
        c.clipRect(skia.Rect.MakeWH(w * livery.DECAL_SCALE, h * livery.DECAL_SCALE))
        c.scale(livery.DECAL_SCALE, -livery.DECAL_SCALE)
        c.translate(w / 2, -h / 2)
        c.drawPaint(_paint(0xFFE4E4DE if name.endswith("front") else 0xFFE8B400))
        text(c, "WX75 HAS", 0, 0.002, 0.079, 0xFF0A0A0A, stretch=0.72, gap=14)
        text(c, "HARBOURSIDE MOTOR WORKS", 0, -0.048, 0.006, 0xFF1A1A1A, gap=2)
        c.restore()
    from PIL import Image

    a = surface.toarray(colorType=skia.kRGBA_8888_ColorType).astype(np.float32)
    alpha = a[..., 3:] / 255
    rgb = a[..., :3] * alpha + np.array(PAINT, np.float32) * (1 - alpha)  # so that edges blend into the paint
    Image.fromarray(np.concatenate([rgb, a[..., 3:]], 2).round().astype(np.uint8), "RGBA").save(file)


PLATES = {"plate_front": (0.52, 0.111, (2960, 3500)), "plate_rear": (0.52, 0.111, (3860, 3500))}
