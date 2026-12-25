"""The police markings, drawn as one picture, and where each part of the bodywork finds its share.

The upper half of the picture is the side of the car unrolled, from the middle of the tail round to the
middle of the nose; both sides use it. The lower half holds the bonnet and roof from above, then lettering.
Its alpha is 1 on reflective vinyl and 0 on bare paint. The force named here is invented.
"""
import numpy as np
import skia

import body
import mesh
import shape
from mesh import Patch, cut
from shape import AXLE, NOSE_FROM, TAIL_FROM, WHEEL

WIDE, HIGH = 8192, 4096
YELLOW, BLUE, RED, WHITE, BLACK = 0xFFDFE812, 0xFF0B37A6, 0xFFC91E17, 0x00E2E4E5, 0xFF08090A
INK = 0xFFE2E4E5

_t = np.linspace(0, np.pi / 2, 600)
_arc = lambda a, b: np.concatenate([[0], np.cumsum(np.hypot(np.diff(a * np.sin(_t)), np.diff(b * np.cos(_t))))])
_NOSE, _TAIL = _arc(0.51, 0.945), _arc(0.555, 0.945)
FRONT, BACK = NOSE_FROM + _NOSE[-1], TAIL_FROM - _TAIL[-1]  # the middle of the nose and of the tail
SIDE_SCALE = WIDE / (FRONT - BACK)
TOP_SCALE = 2048 / 1.9
LETTERS = 4800  # where the lettering starts, in pixels


def around(x, s):
    """Distance round the car, equal to s along the sides."""
    x = np.abs(x)
    nose = NOSE_FROM + np.interp(np.arctan2((s - NOSE_FROM) / 0.51, x / 0.945), _t, _NOSE)
    tail = TAIL_FROM - np.interp(np.arctan2((TAIL_FROM - s) / 0.555, x / 0.945), _t, _TAIL)
    return np.where(s > NOSE_FROM, nose, np.where(s < TAIL_FROM, tail, s))


def side_place(v):
    return np.stack([(around(v[:, 0], v[:, 2]) - BACK) * SIDE_SCALE / WIDE, (1.72 - v[:, 1]) * SIDE_SCALE / HIGH], 1)


def top_place(v):
    return np.stack([(v[:, 2] + 2.05) * TOP_SCALE / WIDE, 0.5 + (0.95 - v[:, 0]) * TOP_SCALE / HIGH], 1)


def _paint(colour, width=None):
    p = skia.Paint(AntiAlias=True, Color=colour)
    p.setBlendMode(skia.BlendMode.kSrc if colour >> 24 == 0 else skia.BlendMode.kSrcOver)
    if width:
        p.setStyle(skia.Paint.kStroke_Style)
        p.setStrokeWidth(width)
        p.setStrokeJoin(skia.Paint.kRound_Join)
        p.setStrokeCap(skia.Paint.kRound_Cap)
    return p


def _path(points, close=True):
    p = skia.Path()
    p.addPoly([skia.Point(float(a), float(b)) for a, b in points], close)
    return p


def _font(size, name="Liberation Sans", bold=True):
    f = skia.Font(skia.Typeface(name, skia.FontStyle.Bold() if bold else skia.FontStyle.Normal()), 100)
    f.setSubpixel(True)
    f.setEdging(skia.Font.Edging.kAntiAlias)
    return f


def text(c, words, x, y, height, colour, stretch=1.0, gap=0.0, name="Liberation Sans"):
    """Capitals of a height, centred on (x, y), with up along +y of the canvas."""
    f = _font(height, name)
    k = height / 72
    wide = [f.measureText(w) + gap for w in words]
    c.save()
    c.translate(x, y)
    c.scale(k * stretch, -k)
    at = -(sum(wide) - gap) / 2
    for w, step_ in zip(words, wide):
        c.drawString(w, at, 36, f, _paint(colour))
        at += step_
    c.restore()


def crest(c, x, y, r):
    """A star, crown and ring in the manner of British forces, but of no real one."""
    c.save()
    c.translate(x, y)
    c.scale(r, r)
    rays = []
    for i in range(64):
        a = i * np.pi / 32
        reach = (1.0 if i % 8 == 0 else 0.90 if i % 8 == 4 else 0.82 - 0.05 * (i % 2)) if i % 2 == 0 else 0.68
        rays.append((np.sin(a) * reach, np.cos(a) * reach))
    c.drawPath(_path(rays), _paint(0xFFB9BEC4))
    for i in range(32):
        a = i * np.pi / 16
        c.drawLine(np.sin(a) * 0.5, np.cos(a) * 0.5, np.sin(a) * 0.78, np.cos(a) * 0.78, _paint(0xFF5C636B, 0.018))
    c.drawPath(_path(rays), _paint(0xFF3C4148, 0.02))
    c.drawCircle(0, 0, 0.56, _paint(0xFF10204E))
    c.drawCircle(0, 0, 0.56, _paint(0xFFE6E8EA, 0.03))
    c.drawCircle(0, 0, 0.33, _paint(0xFFE6E8EA))
    f = skia.Font(skia.Typeface("Liberation Sans", skia.FontStyle.Bold()), 15)
    for words, start, way in (("HARBOURSIDE", -0.78, 1), ("CONSTABULARY", 0.80, -1)):
        for i, w in enumerate(words):
            a = start + (i / (len(words) - 1)) * 1.56 * (1 if way > 0 else -1)
            c.save()
            c.rotate(-np.degrees(a))
            c.translate(0, 0.395 if way > 0 else -0.495)
            c.scale(0.0095, -0.0095)
            c.drawString(w, -f.measureText(w) / 2, 0, f, _paint(0xFFE6E8EA))
            c.restore()
    # The middle: a small ship on two waves.
    c.drawPath(_path([(-0.20, -0.06), (0.20, -0.06), (0.13, -0.15), (-0.13, -0.15)]), _paint(0xFF10204E))
    c.drawPath(_path([(0.0, 0.22), (0.0, -0.03), (0.15, -0.03)]), _paint(0xFFB01B1B))
    c.drawPath(_path([(-0.02, 0.18), (-0.02, -0.03), (-0.13, -0.03)]), _paint(0xFF10204E))
    for k in (-0.19, -0.24):
        c.drawPath(_path([(t, k + 0.012 * np.sin(t * 40)) for t in np.linspace(-0.2, 0.2, 40)], False), _paint(0xFF1C4FA8, 0.02))
    # Crown.
    c.drawPath(_path([(-0.24, 0.94), (0.24, 0.94), (0.31, 1.20), (0.16, 1.12), (0.0, 1.27), (-0.16, 1.12), (-0.31, 1.20)]), _paint(0xFFC39A2C))
    c.drawPath(_path([(-0.24, 0.90), (0.24, 0.90), (0.24, 0.98), (-0.24, 0.98)]), _paint(0xFF9C1D26))
    for px, py in ((-0.31, 1.21), (0.0, 1.29), (0.31, 1.21)):
        c.drawCircle(px, py, 0.045, _paint(0xFFE9D9A0))
    c.restore()


def _side(c):
    """x is the distance round the car and y the height."""
    line = lambda pts, width: c.drawPath(_path(pts, False), _paint(WHITE, width))
    rows = [(0.752, 1.75), (0.428, 0.752)]
    columns = [FRONT + 0.1, 1.452, 0.841, 0.243, -0.362, -0.961, -1.582, BACK - 0.1]
    for row, (low, high) in enumerate(rows):
        for i, (a, b) in enumerate(zip(columns, columns[1:])):
            c.drawRect(skia.Rect.MakeLTRB(b, low, a, high), _paint(YELLOW if (i + row) % 2 == 0 else BLUE))
    # Above the windows: yellow over the doors and down the back pillar, bare paint up the windscreen.
    c.drawPath(_path([(-1.75, 1.30), (-0.4, 1.35), (0.05, 1.40), (0.05, 1.75), (-1.75, 1.75)]), _paint(YELLOW))
    c.drawPath(_path([(-1.83, 1.75), (-1.83, 1.532), (BACK, 1.532), (BACK, 1.75)]), _paint(WHITE))
    c.drawPath(_path([(0.05, 1.30), (0.05, 1.75), (1.4, 1.75), (1.4, 1.15), (0.80, 1.115), (0.76, 1.118)]), _paint(WHITE))
    # The front: yellow round to the grille, blue only on the corner.
    corner = around(*body.on_nose(0.80, 0.55)[[0, 2]])
    c.drawRect(skia.Rect.MakeLTRB(corner, 0.428, FRONT + 0.1, 0.752), _paint(YELLOW))
    c.drawRect(skia.Rect.MakeLTRB(1.3, 0.2, FRONT + 0.1, 0.428), _paint(WHITE))
    grille = around(*body.on_nose(0.36, 0.55)[[0, 2]])
    c.drawPath(_path([(grille, 0.60), (FRONT + 0.1, 0.60), (FRONT + 0.1, 0.2), (grille - 0.15, 0.2), (grille - 0.17, 0.40)]), _paint(WHITE))
    c.drawPath(_path([(corner - 0.05, 0.712), (FRONT, 0.712)], False), _paint(WHITE, 0.012))
    line([(corner - 0.02, 0.555), (FRONT - 0.30, 0.525)], 0.034)
    # The tail: red and yellow stripes that climb towards the middle.
    edge = around(*body.on_tail(0.80, 0.80)[[0, 2]])
    c.save()
    c.clipRect(skia.Rect.MakeLTRB(BACK - 0.1, 0.475, edge, 1.165), skia.ClipOp.kIntersect, True)
    c.drawPaint(_paint(YELLOW))
    for i in range(-3, 14):
        a = BACK + i * 0.27 - 0.42
        c.drawPath(_path([(a, 1.30), (a + 0.135, 1.30), (a + 0.135 + 0.95, 0.35), (a + 0.95, 0.35)]), _paint(RED))
    c.restore()
    c.drawRect(skia.Rect.MakeLTRB(BACK - 0.1, 0.2, edge + 0.25, 0.475), _paint(WHITE))
    c.drawPath(_path([(BACK - 0.1, 0.955), (BACK + 0.305, 0.955), (BACK + 0.335, 0.93), (BACK + 0.335, 0.765), (BACK + 0.30, 0.74), (BACK - 0.1, 0.74)]), _paint(WHITE))
    c.drawRect(skia.Rect.MakeLTRB(BACK - 0.1, 1.012, BACK + 0.375, 1.17), _paint(YELLOW))
    line([(BACK - 0.1, 0.688), (edge, 0.688)], 0.030)
    # Paint left showing beside joints and lamps, where vinyl is trimmed.
    on = lambda p: np.stack([around(p[:, 0], p[:, 2]), p[:, 1]], 1)
    for places in body.SEAMS:
        line(on(body._line(places, 0.03)), 0.012)
    rim = mesh.resample(mesh.smooth_line([(0.785, 0.775), *body.BONNET[4:11]], 2), 0.03)
    line(on(np.array([body.on_top(x, s) for x, s in rim])), 0.020)
    area = mesh.outline(body.WINDOWS, 0.012)
    line(np.array(area.buffer(0.004).exterior.coords), 0.034)
    for name, width in (("lamp", 0.014), ("tail", 0.012), ("reflector", 0.014)):
        pts = body.lamp_edge(name)
        line(on(pts), width)
    for shape_, width in ((body.GRILLE, 0.034), (body.INTAKE, 0.024), (body.VENT, 0.022)):
        e = mesh.resample(np.array(mesh.outline(shape_, 0.015).exterior.coords), 0.03)
        line(on(np.array([body.on_nose(x, y) for x, y in e if x >= 0])), width)
    for end, lip in ((1, shape.ARCH_FRONT), (-1, shape.ARCH_REAR)):
        c.drawCircle(end * AXLE, WHEEL, lip + 0.012, _paint(WHITE))
    c.drawRect(skia.Rect.MakeLTRB(-1.2, 0.2, 1.2, 0.428), _paint(WHITE))


def _top(c):
    """x is how far ahead and y how far to the right."""
    line = lambda pts, width: c.drawPath(_path(pts, False), _paint(WHITE, width))
    c.drawPath(_path([(1.62, -0.95), (1.50, -0.5), (1.47, 0), (1.50, 0.5), (1.62, 0.95), (2.5, 0.95), (2.5, -0.95)]), _paint(YELLOW))
    edge = np.array(mesh.smooth_line(body.BONNET[3:11], 2))[:, ::-1]
    for side in (-1, 1):
        line(edge * [1, side], 0.020)
    line([(2.292, -0.55), (2.292, 0.55)], 0.022)
    c.save()  # read from in front: up the bonnet is towards -x here, and across it towards -y
    c.concat(skia.Matrix.MakeAll(0, -1, 1.93, -1, 0, 0, 0, 0, 1))
    text(c, "POLICE", 0, 0, 0.150, BLUE, stretch=1.02, gap=6)
    c.restore()
    c.save()
    c.concat(skia.Matrix.MakeAll(0, -1, 1.345, -1, 0, 0, 0, 0, 1))
    crest(c, 0, -0.01, 0.115)
    c.restore()
    c.save()  # read from behind, and from the air
    c.concat(skia.Matrix.MakeAll(0, 1, -0.86, 1, 0, 0, 0, 0, 1))
    text(c, "HB47", 0, 0, 0.330, BLACK, stretch=0.92, gap=5)
    c.restore()


# Lettering that must not be mirrored: name, size in metres, and its place in the picture in pixels.
DECALS = {"crest": (0.32, 0.34, (LETTERS, 2060)), "police": (0.72, 0.125, (LETTERS + 540, 2060)), "code": (0.24, 0.07, (LETTERS + 540, 2320)), "plate_front": (0.52, 0.111, (LETTERS + 1800, 2060)), "plate_rear": (0.52, 0.111, (LETTERS + 1800, 2440)), "fuel": (0.17, 0.17, (LETTERS, 2700)),
          "quiet_plate_front": (0.52, 0.111, (LETTERS + 1800, 2820)), "quiet_plate_rear": (0.52, 0.111, (LETTERS + 1800, 3200))}
DECAL_SCALE = 1600


def _decal(c, name):
    if name == "crest":
        crest(c, 0, -0.02, 0.135)
    elif name == "police":
        text(c, "POLICE", 0, 0, 0.098, 0xFFB31412, stretch=1.12, gap=9)
    elif name == "code":
        text(c, "HB47", 0, 0, 0.052, BLACK, gap=3)
    elif name == "fuel":
        box = skia.RRect.MakeRectXY(skia.Rect.MakeLTRB(-0.075, -0.078, 0.075, 0.078), 0.028, 0.028)
        c.drawRRect(box, _paint(INK, 0.013))
        c.drawRRect(box, _paint(0xFF060606, 0.0045))
    else:
        c.drawPaint(_paint(0xFFE4E4DE if name.endswith("front") else 0xFFE8B400))
        text(c, "WR75 IQO" if name.startswith("quiet") else "WX76 QIB", 0, 0.002, 0.079, 0xFF0A0A0A, stretch=0.72, gap=14)
        text(c, "HARBOURSIDE MOTOR WORKS", 0, -0.048, 0.006, 0xFF1A1A1A, gap=2)


def draw(file):
    surface = skia.Surface.MakeRaster(skia.ImageInfo.Make(WIDE, HIGH, skia.kRGBA_8888_ColorType, skia.kPremul_AlphaType))
    c = surface.getCanvas()
    c.clear(0)
    c.save()
    c.clipRect(skia.Rect.MakeLTRB(0, 0, WIDE, 2048))
    c.scale(SIDE_SCALE, -SIDE_SCALE)
    c.translate(-BACK, -1.72)
    _side(c)
    c.restore()
    c.save()
    c.clipRect(skia.Rect.MakeLTRB(0, 2048, LETTERS, HIGH))
    c.translate(0, 2048)
    c.scale(TOP_SCALE, -TOP_SCALE)
    c.translate(2.05, -0.95)
    _top(c)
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
    bare = np.array([0xE2, 0xE4, 0xE5], np.float32)
    rgb = a[..., :3] * alpha + bare * (1 - alpha)  # so that edges blend into the paint
    rgb[2048:, LETTERS:][alpha[2048:, LETTERS:, 0] == 0] = [120, 124, 130]
    Image.fromarray(np.concatenate([rgb, a[..., 3:]], 2).round().astype(np.uint8), "RGBA").save(file)


def decal(patches, name, centre, side, lift=0.0010):
    """The part of some bodywork under a piece of lettering. `side` is 1 or -1, or 0 for the tail."""
    w, h, (px, py) = DECALS[name]
    p = mesh.join([Patch(q.v, q.f, q.n) for q in patches])
    if side == 0:
        across = p.v[:, 0] - centre[0]
        away = p.v[:, 2] + 1.9
    else:
        across = side * (p.v[:, 2] - centre[0])
        away = 0.3 - side * p.v[:, 0]
    up = p.v[:, 1] - centre[1]
    d = np.maximum.reduce([np.abs(across) - w / 2, np.abs(up) - h / 2, away])
    got, _ = cut(p, d, on_body=False)
    across = got.v[:, 0] - centre[0] if side == 0 else side * (got.v[:, 2] - centre[0])
    up = got.v[:, 1] - centre[1]
    got = got.pushed(lift)
    got.uv = np.stack([(px + (across + w / 2) * DECAL_SCALE) / WIDE, (py + (h / 2 - up) * DECAL_SCALE) / HIGH], 1)
    return got
