"""The ambulance's markings, drawn as one picture: each side, the front, the back and the top seen square on, and the
panels on the tail lift. They follow photographs of South Western Ambulance Service's own Sprinters.
The picture's alpha is 1 on reflective vinyl and 0 on bare yellow paint.
"""
import numpy as np
import skia

import van
from livery import _paint, _path, text
from mesh import Patch

WIDE, HIGH = 8192, 4096
SCALE = 660.0  # pixels for each metre
PAINT = (0xF0, 0xDC, 0x34)
LIME, GREEN, ORANGE, BARE, WHITE, BLACK = 0xFFDDEC14, 0xFF088C70, 0xFFFB4A1E, 0x00F0DC34, 0xFFE8EAEA, 0xFF08090A
RED, NHS_BLUE, STAR_BLUE = 0xFFC01A18, 0xFF005EB8, 0xFF1E86D8
NUMBER = "0021"  # invented, as is the plate, whose letters are never issued
PLATE = "WX17 QIA"
# Each view's left edge and top in the picture, and how much of the van it shows, in metres.
LONG, TALL, ACROSS = 6.20, 2.90, 2.30
VIEWS = {"right": (0, 0), "left": (4096, 0), "front": (0, 1920), "back": (1530, 1920), "top": (3060, 1920)}
# Flat panels: how wide and high, the left edge and top in the picture, and pixels for each metre.
PANELS = {"lift": (0.94, 1.66, 7170, 1920, 660), "flap": (0.75, 0.605, 7170, 3030, 660), "guard": (1.95, 0.18, 3060, 3450, 660),
          "plate_front": (0.52, 0.111, 4400, 3450, 1600), "plate_rear": (0.52, 0.111, 5260, 3450, 1600), "number": (0.27, 0.085, 6120, 3450, 1600),
          "maker": (0.20, 0.075, 6580, 3450, 1600)}


def place(p):
    """Cuts a patch up by the way it faces and finds each part's share of the picture."""
    way = np.cross(p.v[p.f[:, 1]] - p.v[p.f[:, 0]], p.v[p.f[:, 2]] - p.v[p.f[:, 0]])
    mean = p.n[p.f].mean(1)
    way = np.where((way * mean).sum(1, keepdims=True) < 0, -way, way)
    way /= np.maximum(np.linalg.norm(way, axis=1, keepdims=True), 1e-12)
    at = p.v[p.f].mean(1)
    level = np.where((at[:, 1] > 1.6) & (at[:, 2] > 0.70), 0.97, 0.72)  # the black band over the windscreen is one with the front
    pick = np.where(np.abs(way[:, 0]) > 0.62, np.where(way[:, 0] > 0, 0, 1), np.where(way[:, 1] > level, 4, np.where(way[:, 2] > 0, 2, 3)))
    made = []
    for i, name in enumerate(VIEWS):
        if not (pick == i).any():
            continue
        q = Patch(p.v, p.f[pick == i], p.n).tidy()
        x, y, s = q.v.T
        # Laid out as you see them, standing in front of each. The top is seen with the van's front to the left.
        a, b = {"right": (LONG / 2 + s, TALL - y), "left": (LONG / 2 - s, TALL - y), "front": (ACROSS / 2 - x, TALL - y),
                "back": (ACROSS / 2 + x, TALL - y), "top": (LONG / 2 - s, ACROSS / 2 + x)}[name]
        left, up = VIEWS[name]
        q.uv = np.stack([(left + np.clip(a, 0.002, None) * SCALE) / WIDE, (up + np.clip(b, 0.002, None) * SCALE) / HIGH], 1)
        made.append(q)
    return made


def panel(name, at, way=-1, tilt=0.0):
    """One of the flat panels as a sheet, with its middle at a place, facing back (-1) or ahead (1)."""
    w, h, left, up, scale = PANELS[name]
    corners = np.array([(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)])
    v = np.array([[-way * a, b * np.cos(tilt), -b * np.sin(tilt)] for a, b in corners]) + at
    p = Patch(v, [(0, 1, 2), (0, 2, 3)])
    p = p if p.n[0, 2] * way > 0 else p.reversed()
    p.uv = np.stack([(left + (corners[:, 0] + w / 2) * scale) / WIDE, (up + (h / 2 - corners[:, 1]) * scale) / HIGH], 1)
    return p


def crest(c, x, y, r):
    """The badge of the ambulance services: a crown over a green wreath, round a wheel with a snake on a staff."""
    c.save()
    c.translate(x, y)
    c.scale(r, r)
    leaf, dark = 0xFF1F6B3A, 0xFF12401F
    for i in range(44):
        a = np.radians(28 + i * (304 / 43))
        for reach, lean in ((0.80, 0.5), (0.92, -0.5)):
            c.save()
            c.translate(np.sin(a) * reach, np.cos(a) * reach)
            c.rotate(-np.degrees(a) + (70 if a > np.pi else -70) + lean * 40)
            c.drawOval(skia.Rect.MakeLTRB(-0.045, -0.10, 0.045, 0.10), _paint(leaf if i % 2 else dark))
            c.restore()
    c.drawCircle(0, 0, 0.72, _paint(0xFFC9A13A))
    c.drawCircle(0, 0, 0.69, _paint(0xFFEDEFEF))
    c.drawCircle(0, 0, 0.66, _paint(0xFF1F6B3A))
    f = skia.Font(skia.Typeface("Liberation Sans", skia.FontStyle.Bold()), 15)
    for words, start, way in (("SOUTH WESTERN", -1.35, 1), ("AMBULANCE SERVICE", 1.45, -1)):
        for i, w in enumerate(words):
            a = start + (i / (len(words) - 1)) * 2 * abs(start) * way
            c.save()
            c.rotate(-np.degrees(a) if way > 0 else -np.degrees(a) + 0)
            c.translate(0, 0.515 if way > 0 else -0.625)
            c.scale(0.0098, -0.0098)
            c.drawString(w, -f.measureText(w) / 2, 0, f, _paint(0xFFF2F2F2))
            c.restore()
    c.drawCircle(0, 0, 0.46, _paint(0xFFC9A13A))
    c.drawCircle(0, 0, 0.43, _paint(0xFFF2F3F3))
    for i in range(4):
        a = i * np.pi / 4
        c.drawLine(np.sin(a) * 0.43, np.cos(a) * 0.43, -np.sin(a) * 0.43, -np.cos(a) * 0.43, _paint(0xFFC9A13A, 0.035))
    c.drawLine(0, -0.36, 0, 0.36, _paint(0xFF3A2E12, 0.045))
    c.drawPath(_path([(0.12 * np.sin(t * 9.4) * (1 - 0.4 * t), -0.30 + 0.6 * t) for t in np.linspace(0, 1, 50)], False), _paint(0xFF3A2E12, 0.05))
    # The crown, edged in dark brown so that it stands out from the yellow.
    gold, brown = 0xFFB98A20, 0xFF4A3208
    crown = _path([(-0.36, 1.00), (0.36, 1.00), (0.50, 1.34), (0.42, 1.50), (0.22, 1.56), (0.0, 1.46), (-0.22, 1.56), (-0.42, 1.50), (-0.50, 1.34)])
    c.drawPath(crown, _paint(gold)); c.drawPath(crown, _paint(brown, 0.05))
    for side in (-1, 1):
        c.drawPath(_path([(side * 0.07, 1.14), (side * 0.28, 1.14), (side * 0.38, 1.34), (side * 0.32, 1.44), (side * 0.20, 1.47), (side * 0.07, 1.40)]), _paint(0xFF9C1D26))
    c.drawRect(skia.Rect.MakeLTRB(-0.36, 0.94, 0.36, 1.06), _paint(gold)); c.drawRect(skia.Rect.MakeLTRB(-0.36, 0.94, 0.36, 1.06), _paint(brown, 0.04))
    c.drawCircle(0, 1.58, 0.075, _paint(gold)); c.drawCircle(0, 1.58, 0.075, _paint(brown, 0.03))
    c.drawRect(skia.Rect.MakeLTRB(-0.03, 1.64, 0.03, 1.84), _paint(brown)); c.drawRect(skia.Rect.MakeLTRB(-0.09, 1.71, 0.09, 1.77), _paint(brown))
    c.restore()


def star(c, x, y, r):
    """The star of life: six blue arms edged in white, and the snake on its staff."""
    c.save()
    c.translate(x, y)
    c.scale(r, r)
    for grow, colour in ((0.07, WHITE), (0.0, STAR_BLUE)):
        for i in range(3):
            c.save()
            c.rotate(i * 60)
            c.drawRect(skia.Rect.MakeLTRB(-0.27 - grow, -1 - grow, 0.27 + grow, 1 + grow), _paint(colour))
            c.restore()
    c.drawLine(0, -0.80, 0, 0.80, _paint(WHITE, 0.07))
    c.drawPath(_path([(0.20 * np.sin(t * 11) * (1 - 0.45 * t), 0.62 - 1.2 * t) for t in np.linspace(0, 1, 60)], False), _paint(WHITE, 0.08))
    c.restore()


def nhs(c, x, y, high):
    """The NHS logo, 2.5 times as wide as it is high."""
    c.drawRect(skia.Rect.MakeLTRB(x - high * 1.25, y - high / 2, x + high * 1.25, y + high / 2), _paint(NHS_BLUE))
    c.save()
    c.translate(x, y)
    c.concat(skia.Matrix.MakeAll(1, 0.20, 0, 0, 1, 0, 0, 0, 1))
    text(c, "NHS", 0, 0, high * 0.74, WHITE, stretch=1.10, gap=-1)
    c.restore()


def words(c, line, x, y, high, colour, to=None, bold=True):
    """Text that begins at x, or that fills the room up to `to`."""
    f = skia.Font(skia.Typeface("Liberation Sans", skia.FontStyle.Bold() if bold else skia.FontStyle.Normal()), 72)
    k = high / 52
    long = f.measureText(line) * k
    c.save()
    c.translate(x, y - high / 2)
    c.scale(k * ((to - x) / long if to is not None else 1), -k)
    c.drawString(line, 0, 0, f, _paint(colour))
    c.restore()


def _view(c, name, wide, high):
    """Gets the canvas ready to draw in metres: across from the middle of the van, and up from the road."""
    left, up = VIEWS[name]
    c.save()
    c.translate(left, up)
    c.clipRect(skia.Rect.MakeWH(wide * SCALE, high * SCALE))
    c.scale(SCALE, -SCALE)
    c.translate(wide / 2, -high)


def _notice(c, x, y, w, h, lines, back=0xFFE8B920, ink=RED):
    c.drawRect(skia.Rect.MakeLTRB(x - w / 2, y - h / 2, x + w / 2, y + h / 2), _paint(back))
    for i, line in enumerate(lines):
        words(c, line, x - w * 0.45, y + h * (0.5 - (i + 0.5) / len(lines)), h / len(lines) * 0.55, ink, x + w * 0.45)


def _tag(c, x, y, w):
    """The name plate of the maker of the body."""
    c.drawRoundRect(skia.Rect.MakeLTRB(x - w / 2, y - w * 0.19, x + w / 2, y + w * 0.19), w * 0.06, w * 0.06, _paint(0xFF6E7274))
    text(c, "WAS", x, y, w * 0.24, 0xFF16181A, stretch=1.25)


def _side(c, name):
    sign = 1 if name == "right" else -1  # the front is towards +x in the right-hand side's picture
    _view(c, name, LONG, TALL)
    bar = lambda a, b, low, high, colour: c.drawRect(skia.Rect.MakeLTRB(min(sign * a, sign * b), low, max(sign * a, sign * b), high), _paint(colour))
    shape = lambda points, colour: c.drawPath(_path([(sign * s, y) for s, y in points]), _paint(colour))
    # The box: two rows of squares.
    low, middle, high = 0.58, 1.00, 1.42
    bar(-3.0, 0.70, low, high, LIME)
    for a, b in ((-0.51, 0.31), (-2.15, -1.33)):
        bar(a, b, middle, high, GREEN)
    for a, b in ((0.31, 0.70), (-1.33, -0.51), (-2.98, -2.15)):
        bar(a, b, low, middle, GREEN)
    # The cab, whose squares line up with those of the box.
    c.save()
    c.clipRect(skia.Rect.MakeLTRB(0.64, 0, 4, 3) if sign > 0 else skia.Rect.MakeLTRB(-4, 0, -0.64, 3))
    bar(0.6, 3.2, 0.3, 3, BARE)
    shape([(0.60, 0.785), (0.60, 1.400), (2.02, 1.375), (2.30, 1.290), (2.62, 1.150), (3.00, 0.75), (1.70, 0.785)], LIME)
    bar(1.10, 1.82, 0.99, 1.385, GREEN); bar(1.84, 1.94, 0.95, 1.355, GREEN)
    bar(0.60, 1.09, 0.785, 0.975, GREEN)
    shape([(1.05, 1.100), (1.05, 1.050), (1.74, 0.985)], BARE)
    for a, b, colour in ((0.555, 0.735, BARE), (0.575, 0.665, GREEN)):
        ring = [(van.FRONT + r * np.cos(t), van.WHEEL + r * np.sin(t)) for r, way in ((a, 1), (b, -1)) for t in np.radians(np.linspace(48, 106, 30))[::way]]
        shape(ring, colour)
    shape([(2.36, 1.030), (2.58, 1.005), (2.85, 0.900), (2.85, 0.780), (2.55, 0.770), (2.47, 0.890)], GREEN)
    c.restore()
    # Bare paint along the edges of the doors and lockers, and round the wheel.
    c.drawCircle(sign * van.REAR, van.WHEEL, van.ARCH + 0.05, _paint(BARE))
    for line in van.SEAMS[sign]:
        c.drawPath(_path([(sign * s, y) for s, y in line]), _paint(BARE, 0.030))
    c.drawPath(_path([(sign * s, y) for s, y in ((-3.03, 0.4), (-3.03, 2.9))], False), _paint(BARE, 0.10))
    if sign > 0:
        words(c, "EMERGENCY", -2.360, 2.735, 0.100, GREEN, -1.570); words(c, "AMBULANCE", -0.940, 2.735, 0.100, GREEN, -0.160)
        at, y = -1.780, 1.700
        crest(c, -2.410, 2.200, 0.118)
        star(c, -0.260, 2.230, 0.150)
        _tag(c, 0.330, 0.470, 0.110)
    else:
        words(c, "EMERGENCY AMBULANCE", 0.870, 2.745, 0.100, GREEN, 2.180)
        at, y = 0.560, 1.725
        star(c, 2.560, 2.290, 0.150)
        crest(c, 2.560, 1.860, 0.118)
        _notice(c, -0.300, 1.640, 0.200, 0.075, ["PATIENT ASSESSMENT IN PROGRESS", "PLEASE KNOCK AND WAIT"], 0xFFEDE04A, BLACK)
        _notice(c, 0.020, 1.560, 0.200, 0.110, ["USE BOTH", "HANDLES TO OPEN", "& CLOSE DOOR"])
        _notice(c, 0.310, 1.560, 0.200, 0.110, ["WARNING", "FINGER TRAP"])
        _notice(c, -0.330, 1.505, 0.130, 0.040, ["PULL HANDLE", "TO OPEN"], WHITE)
        words(c, "CAUTION AUTOMATIC STEP", -0.150, 0.400, 0.034, RED, 0.420)
        for i, line in enumerate(("South Western Ambulance Service NHS Foundation Trust", "Abbey Court, Eagle Way", "Exeter")):
            words(c, line, -0.330, 0.735 - i * 0.026, 0.013, BLACK, bold=False)
        _tag(c, -0.320, 0.620, 0.100)
    words(c, "South Western Ambulance Service", at, y, 0.068, BLACK, at + 1.270)
    nhs(c, at + 1.375, y + 0.004, 0.068)
    words(c, "NHS Foundation Trust", at + 0.800, y - 0.100, 0.046, NHS_BLUE, at + 1.270, bold=False)
    c.restore()


def _stripes(c, left, right, low, high, apex, start=0.0, high_=0.44):
    """Orange and yellow stripes that climb towards the line x = apex."""
    c.save()
    c.clipRect(skia.Rect.MakeLTRB(left, low, right, high))
    c.drawPaint(_paint(LIME))
    for i in range(-14, 14):
        y = start + i * high_
        for way in (-1, 1):
            c.save()
            c.clipRect(skia.Rect.MakeLTRB(apex, 0, 4, 4) if way > 0 else skia.Rect.MakeLTRB(-4, 0, apex, 4))
            c.drawPath(_path([(apex, y), (apex, y + high_ / 2), (apex + way * 3, y + high_ / 2 - 3), (apex + way * 3, y - 3)]), _paint(ORANGE))
            c.restore()
    c.restore()


def draw(file):
    surface = skia.Surface.MakeRaster(skia.ImageInfo.Make(WIDE, HIGH, skia.kRGBA_8888_ColorType, skia.kPremul_AlphaType))
    c = surface.getCanvas()
    c.clear(0)
    _side(c, "right")
    _side(c, "left")

    # The front: the black band over the windscreen. On the box behind it, the squares go on round the corner.
    _view(c, "front", ACROSS, TALL)
    band = _path([(-0.845, 2.05), (0.845, 2.05), (0.835, 2.20), (0.815, 2.42), (0.780, 2.53), (0.700, 2.575), (-0.700, 2.575), (-0.780, 2.53), (-0.815, 2.42), (-0.835, 2.20)])
    c.drawPath(band, _paint(BLACK))
    text(c, "AMBULANCE", 0, 2.405, 0.105, 0xFFF4F5F5, stretch=1.38, gap=3)
    text(c, NUMBER, -0.510, 2.245, 0.060, GREEN, stretch=1.5, gap=4)
    _tag(c, 0, 2.245, 0.150)
    for side in (-1, 1):
        c.drawRect(skia.Rect.MakeLTRB(min(side * 0.96, side * 1.15), 1.00, max(side * 0.96, side * 1.15), 1.42), _paint(LIME))
        c.drawRect(skia.Rect.MakeLTRB(min(side * 0.96, side * 1.15), 0.58, max(side * 0.96, side * 1.15), 1.00), _paint(GREEN))
    c.restore()

    # The back: the posts on both sides of the doors, and the doors themselves.
    _view(c, "back", ACROSS, TALL)
    for left, right in ((-1.095, -0.955), (0.955, 1.095)):
        _stripes(c, left, right, 1.535, 2.665, 0, 0.42)
        _stripes(c, left, right, 0.655, 0.905, 0, 0.42)
    _stripes(c, -0.847, -0.231, 0.825, 1.665, van.SEAM, 0.19)
    _stripes(c, -0.100, 0.880, 0.850, 2.610, van.SEAM, 0.19)
    c.drawRect(skia.Rect.MakeLTRB(-0.905, 1.655, -0.215, 2.65), _paint(BARE))
    c.drawPath(_path([(-0.215, 1.60), (-0.215, 1.80), (-0.40, 1.80), (-0.59, 1.655), (-0.847, 1.655), (-0.847, 1.60)]), _paint(LIME))
    c.save()
    c.clipPath(_path([(-0.231, 1.60), (-0.231, 1.765), (-0.405, 1.765), (-0.575, 1.665), (-0.847, 1.665), (-0.847, 1.60)]))
    _stripes(c, -0.847, -0.231, 1.55, 1.80, van.SEAM, 0.19)
    c.restore()
    _notice(c, -0.590, 1.635, 0.360, 0.052, ["PATIENT ASSESSMENT IN PROGRESS", "PLEASE KNOCK AND WAIT"], 0xFFEDE04A, BLACK)
    _notice(c, -0.363, 1.508, 0.150, 0.040, ["PULL HANDLE", "TO OPEN"], WHITE)
    words(c, "www.swast.nhs.uk", -0.740, 0.862, 0.026, BLACK, -0.430)
    nhs(c, 1.022, 2.545, 0.046)
    c.restore()

    # From above: the words on the bonnet are back to front, to be read in the mirror of the car ahead.
    left, up = VIEWS["top"]
    c.save()
    c.translate(left, up)
    c.clipRect(skia.Rect.MakeWH(LONG * SCALE, ACROSS * SCALE))
    c.scale(SCALE, SCALE)
    c.translate(LONG / 2, ACROSS / 2)
    c.concat(skia.Matrix.MakeAll(0, 1, 0, 1, 0, 0, 0, 0, 1))
    c.save()
    c.translate(0, -2.830)
    text(c, "AMBULANCE", 0, 0, 0.105, GREEN, stretch=1.28, gap=5)
    c.restore()
    star(c, 0, -2.605, 0.110)
    c.restore()

    def begin(name, colour):
        w, h, x, y, scale = PANELS[name]
        c.save()
        c.translate(x, y)
        c.clipRect(skia.Rect.MakeWH(w * scale, h * scale))
        c.scale(scale, -scale)
        c.translate(w / 2, -h / 2)
        if colour is not None:
            c.drawPaint(_paint(colour))
        return w, h

    # The stowed lift: planks edged in metal, with stripes on each.
    metal = 0xFF9A9C9C
    w, h = begin("lift", metal)
    edges = [0.83, 0.665, 0.42, 0.18, -0.005, -0.190, -0.390, -0.580, -0.710, -0.83]
    for a, b in zip(edges, edges[1:]):
        _stripes(c, -w / 2 + 0.012, w / 2 - 0.012, b + 0.008, a - 0.008, -0.355, 0.09)
    c.drawRect(skia.Rect.MakeLTRB(-w / 2 + 0.012, 0.690, w / 2 - 0.012, 0.810), _paint(LIME))
    text(c, "AMBULANCE", 0, 0.750, 0.088, RED, stretch=1.10, gap=3)
    c.restore()
    w, h = begin("flap", metal)
    _stripes(c, -w / 2 + 0.014, w / 2 - 0.014, -h / 2 + 0.014, h / 2 - 0.014, -1.0, 0.10)
    c.drawRect(skia.Rect.MakeLTRB(-w / 2, 0.232, w / 2, 0.246), _paint(metal))
    c.drawRect(skia.Rect.MakeLTRB(-0.260, 0.060, 0.260, 0.160), _paint(LIME))
    text(c, "KEEP CLEAR", 0, 0.110, 0.056, RED, stretch=1.08, gap=3)
    c.drawPath(_path([(0.020, -0.050), (0.090, -0.120), (0.020, -0.190), (-0.050, -0.120)]), _paint(0xFF12814A))
    c.drawPath(_path([(-0.015, -0.135), (0.050, -0.100), (0.056, -0.110), (-0.010, -0.146)]), _paint(BLACK))
    _notice(c, 0.035, -0.255, 0.290, 0.060, ["KEEP CLEAR 3.5m", "FOR PLATFORM OPERATION"], 0xFFE8A020, 0xFF3A1A08)
    c.drawRect(skia.Rect.MakeLTRB(0.230, -0.278, 0.355, -0.236), _paint(RED)); text(c, "WAS", 0.292, -0.257, 0.026, WHITE, stretch=1.25)
    c.restore()
    w, h = begin("guard", 0xFF111213)
    for i in range(12):
        for way in (-1, 1):
            x = way * (0.30 + i * 0.060)
            c.drawPath(_path([(x, -h / 2), (x + 0.026, -h / 2), (x + 0.026 - way * -0.09, h / 2), (x - way * -0.09, h / 2)]), _paint(0xFFC9CBCB if i < 10 else 0xFF111213))
    text(c, "WAS", 0, 0, 0.085, 0xFF55595B, stretch=1.35, gap=2)
    c.restore()
    for name in ("plate_front", "plate_rear"):
        begin(name, 0xFFE4E4DE if name.endswith("front") else 0xFFE8B400)
        text(c, PLATE, 0, 0.002, 0.079, 0xFF0A0A0A, stretch=0.72, gap=14)
        c.restore()
    begin("number", BLACK)
    text(c, NUMBER, 0, 0, 0.078, GREEN, stretch=1.05, gap=4)
    c.restore()
    begin("maker", BLACK)
    _tag(c, 0, 0, 0.19)
    c.restore()

    from PIL import Image

    a = surface.toarray(colorType=skia.kRGBA_8888_ColorType).astype(np.float32)
    alpha = a[..., 3:] / 255
    rgb = a[..., :3] * alpha + np.array(PAINT, np.float32) * (1 - alpha)  # so that edges blend into the paint
    Image.fromarray(np.concatenate([rgb, a[..., 3:]], 2).round().astype(np.uint8), "RGBA").save(file)
