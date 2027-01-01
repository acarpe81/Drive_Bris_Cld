"""The bodywork of the ambulance: a Mercedes Sprinter 519 cab (as sold from 2013 to 2018) in front of a WAS box body,
the kind that South Western Ambulance Service runs.

Points are (x, y, s) as in ../police_car/shape.py: out to the right, up, and ahead of the middle of the vehicle. The
sizes were measured from photographs, whose cameras were worked out from the wheels and the corners of the box. They
agree with the published ones: 3.665 m between the axles, and a box 3.6 m long, 2.2 m wide and 2.9 m high.
"""
import numpy as np
import shapely

import mesh
import shape
from mesh import Patch, ball, block, creased, cut, edges, inside, outline, ribbon, sweep, tube, walls
from shape import curve, smax, step

FRONT, REAR = 2.12, -1.545  # the axles
WHEEL = 0.357
ARCH = 0.45
FLOOR = 0.78  # of the part for the patient
WIDE = 1.114  # half the box
BOX_FRONT, BOX_BACK = 0.626, -3.04
TOP, LOW = 2.86, 0.33
SEAM = -0.163  # where the two back doors meet
DOORWAY = (-0.927, 0.930, 0.800, 2.665)  # left, right, bottom and top of the opening at the back

# The cab.
NOSE_FROM = 2.22  # where the sides begin to curve round to the front
_SIDES = curve([(0.18, 0.86), (0.30, 0.930), (0.55, 0.966), (0.95, 0.980), (1.25, 0.980), (1.47, 0.970), (1.80, 0.940), (2.15, 0.903), (2.42, 0.868), (2.56, 0.800), (2.66, 0.725), (2.80, 0.64)], 0.03)
_NOSE = curve([(0.20, 2.93), (0.27, 3.03), (0.36, 3.095), (0.50, 3.122), (0.64, 3.125), (0.72, 3.105), (0.90, 3.085), (1.06, 3.055), (1.16, 2.990), (1.35, 2.86)], 0.015)
_BONNET = curve([(1.70, 1.56), (2.17, 1.530), (2.30, 1.512), (2.445, 1.470), (2.595, 1.388), (2.83, 1.238), (2.96, 1.150), (3.04, 1.075), (3.20, 0.85)], 0.03)
_ROOF = curve([(0.30, 2.705), (0.62, 2.705), (0.86, 2.670), (1.02, 2.580), (1.30, 2.410), (1.565, 2.250), (1.67, 2.170), (2.06, 1.830), (2.445, 1.490), (2.90, 1.08), (3.40, 0.60)], 0.04)
BOW = 0.32  # how much further back the windscreen is at its sides: metres for each square metre


def half_width(y, s):
    w = _SIDES(y)
    r = np.hypot(s - FRONT, y - WHEEL)
    w = w + 0.022 * (1 - step(0.505, 0.560, r)) * (1 - step(0.92, 1.02, y))
    # The crease that climbs from the front wing into the door.
    line = 0.985 + 0.10 * (s - 0.9)
    return w - 0.010 * step(line - 0.05, line, y) * (1 - step(line + 0.012, line + 0.09, y)) * step(0.80, 1.0, s) * (1 - step(1.55, 1.85, s))


def cab(x, y, s):
    x = np.abs(x)
    w = half_width(y, s)
    a, p = _NOSE(y) - NOSE_FROM, 3.2 - 0.45 * step(0.70, 0.88, y)
    t = np.maximum(s - NOSE_FROM, 0) / a
    around = np.where(s > NOSE_FROM, w * ((t**p + (np.maximum(x, 0) / w) ** p) ** (1 / p) - 1), x - w)
    # Two folds along the bonnet, with the middle standing a little higher.
    bonnet = _BONNET(s) - 0.055 * np.clip(x / 0.9, 0, 1) ** 2.2 - 0.010 * step(0.36, 0.46, x + 0.16 * (s - 2.4))
    top = _ROOF(s + BOW * x * x * step(1.00, 1.50, s)) - 0.030 * (x / 0.8) ** 2
    k = np.abs(bonnet - top)
    top = np.maximum(bonnet, top) + np.maximum(0.03 - k, 0) ** 2 / 0.12
    body = smax(around, y - top, 0.07 + 0.09 * (1 - step(0.9, 1.6, s)))
    return smax(body, 0.27 + 0.05 * (1 - step(1.5, 1.7, s)) - y, 0.03)


def box(x, y, s):
    x = np.abs(x)
    side = smax(smax(x - WIDE, s - BOX_FRONT, 0.09), BOX_BACK - s, 0.035)
    under = np.maximum(LOW, LOW + 0.262 * (-2.03 - s))  # the skirt climbs behind the wheel
    return smax(smax(side, y - TOP, 0.045), under - y, 0.012)


def use(solid):
    """The other modules of the police car's tools cut and smooth whatever solid is in use."""
    shape.solid = solid


use(cab)

# The windscreen is laid out by x, and by s with the bow taken out. The black band above it is painted.
WINDSCREEN = [(-0.1, 2.430), (0.895, 2.430), (0.925, 2.385), (0.825, 1.710), (0.785, 1.675), (-0.1, 1.675)]
CAB_WINDOW = [(1.920, 1.430), (1.40, 1.450), (0.930, 1.490), (0.930, 2.080), (0.965, 2.120), (1.330, 2.120), (1.400, 2.080), (1.930, 1.535)]


# The distance round the front of the cab, as `around` gives it.
_t = np.linspace(0, np.pi / 2, 400)
_ring = np.stack([0.97 * np.sin(_t) ** (2 / 2.9), 0.89 * np.cos(_t) ** (2 / 2.9)], 1)
_long = np.r_[0, np.cumsum(np.linalg.norm(np.diff(_ring, axis=0), axis=1))]
_turn = np.arctan2(_ring[:, 0], _ring[:, 1])


def around(v):
    """Metres round the front of the cab from its middle."""
    ahead = v[:, 2] - NOSE_FROM
    return np.where(ahead > 0, np.interp(np.arctan2(v[:, 0], np.maximum(ahead, 1e-6)), _turn, _long), _long[-1] - ahead)


def _round(*places):
    """Outlines given as x, s and height, as `around` and the height."""
    return [(float(around(np.array([[x, 0, s]]))[0]) if x >= 0 else x, y) for x, s, y in places]


HEADLAMP = _round((0.545, 3.02, 0.835), (0.565, 3.01, 1.045), (0.640, 2.98, 1.070), (0.800, 2.89, 1.105), (0.960, 2.60, 1.175), (0.968, 2.60, 1.110), (0.955, 2.76, 0.905), (0.880, 2.83, 0.815), (0.700, 2.95, 0.792))
BUMPER = [(-0.1, 0.0), (-0.1, 0.700), (0.20, 0.705), (0.42, 0.740)] + _round((0.530, 3.03, 0.785), (0.700, 2.95, 0.785), (0.885, 2.83, 0.808), (0.960, 2.74, 0.890), (0.970, 2.37, 0.775), (0.970, 2.00, 0.77), (0.970, 2.00, 0.0))
GRILLE = [(-0.1, 0.742), (0.20, 0.748), (0.400, 0.775), (0.480, 0.830), (0.545, 0.985), (0.555, 1.040), (0.520, 1.060), (-0.1, 1.068)]
INTAKE = [(-0.1, 0.670), (0.38, 0.668), (0.45, 0.640), (0.42, 0.575), (-0.1, 0.570)]
FOG = _round((0.755, 2.92, 0.675), (0.920, 2.78, 0.690), (0.935, 2.74, 0.650), (0.915, 2.79, 0.545), (0.755, 2.92, 0.540))
# On the box: s and y on the sides, x and y at the back.
WINDOWS = {-1: [[(0.425, 1.695), (0.425, 2.620), (-0.720, 2.620), (-0.720, 1.795), (0.200, 1.795), (0.090, 1.695)], [(-0.945, 1.795), (-0.945, 2.620), (-2.020, 2.620), (-2.020, 1.795)]],
           1: [[(-1.770, 1.785), (-1.770, 2.635), (-0.975, 2.635), (-0.975, 1.785)]]}
BACK_WINDOW = [(-0.879, 1.680), (-0.590, 1.680), (-0.410, 1.780), (-0.238, 1.780), (-0.238, 2.620), (-0.879, 2.620)]

def _find(at, near, far):
    for _ in range(4):
        t = np.linspace(near, far, 300)
        first = max(1, int(np.argmax(shape.solid(*np.broadcast_arrays(*at(t))) < 0)))
        near, far = t[first - 1], t[first]
    return np.array([float(c) for c in at(far)])


on_nose = lambda x, y: _find(lambda s: (x, y, s), 3.3, 1.3)
on_side = lambda s, y: _find(lambda x: (x, y, s), 1.3, 0.1)
on_top = lambda x, s: _find(lambda y: (x, y, s), 3.0, 0.7)
on_back = lambda x, y: np.array([x, y, BOX_BACK])


def on_front(u, y):
    """The place on the cab at so many metres round from the middle of its nose."""
    if u > _long[-1]:
        return on_side(NOSE_FROM - (u - _long[-1]), y)
    a = np.interp(u, _long, _turn)
    return _find(lambda t: (np.sin(a) * t, y, NOSE_FROM + np.cos(a) * t), 1.4, 0.2)


PLACE = {"nose": on_nose, "side": on_side, "top": on_top, "back": on_back, "front": on_front}


def _line(places, gap=0.03, soft=3):
    p = np.array([PLACE[kind](a, b) for kind, a, b in places])
    return shape.settle(mesh.resample(p, gap), soft)


CAB_SEAMS = [
    [("side", 0.80, 0.34), ("side", 0.80, 1.30), ("side", 0.80, 2.14), ("side", 0.87, 2.195), ("side", 1.35, 2.180), ("side", 1.475, 2.095), ("side", 2.020, 1.535), ("side", 2.055, 1.42), ("side", 1.99, 1.20), ("side", 1.87, 1.02), ("side", 1.68, 0.80), ("side", 1.60, 0.34)],
    [("nose", 0.0, 1.090), ("nose", 0.52, 1.075), ("front", 0.62, 1.040)],
    [("side", 2.59, 1.195), ("side", 2.40, 1.325), ("side", 2.21, 1.445)],
]


def _on(p, value, side):
    return cut(p, np.maximum(value, side))


def _panels(p, thin):
    """Thins a patch of the box. Its flat parts get one normal each, or long thin triangles smear the light."""
    made = []
    flat = np.zeros(len(p.f), bool)
    for way in ((1, 0, 0), (0, 0, 1), (0, 0, -1), (0, 1, 0)):
        pick = (p.n[p.f] @ np.array(way, float) > 0.99995).all(1)
        if pick.any():
            q = thin(Patch(p.v, p.f[pick], p.n).tidy(), 0.06)
            made.append(Patch(q.v, q.f, np.tile(np.array(way, float), (len(q.v), 1))))
            flat |= pick
    if (~flat).any():
        made.append(thin(Patch(p.v, p.f[~flat], p.n).tidy(), 0.35))
    return made


def _strip(a, b):
    k = len(a)
    i = np.arange(k - 1)
    p = Patch(np.concatenate([a, b]), np.concatenate([np.stack([i, i + 1, i + k], 1), np.stack([i + 1, i + k + 1, i + k], 1)]))
    middle = p.v.mean(0)
    return p if ((p.v[p.f[:, 0]] - middle)[:, 1:] * p.n[p.f[:, 0]][:, 1:]).sum() < 0 else p.reversed()


def _seam(to, line, wide=0.008, lit=True):
    n = shape.normals(line)
    to("seam", ribbon(line, n, wide, 0.0007))
    if not lit:
        return
    shift = np.cross(np.gradient(line, axis=0), n)
    shift /= np.maximum(np.linalg.norm(shift, axis=1, keepdims=True), 1e-9)
    for side in (-1, 1):
        q = ribbon(line + shift * side * (wide / 2 + 0.0015), n, 0.003, 0.0007)
        q.n = q.n - np.repeat(shift, 2, 0) * side * 0.8
        q.n /= np.linalg.norm(q.n, axis=1, keepdims=True)
        to("plain", q)


def _arch(p, axle, add):
    """Cuts a wheel arch out of a patch, and gives it an edge and a dark inside."""
    away = np.hypot(p.v[:, 2] - axle, p.v[:, 1] - WHEEL)
    _, p = cut(p, np.maximum(away - ARCH, 0.55 - p.v[:, 0]))
    rim = (np.hypot(p.v[:, 2] - axle, p.v[:, 1] - WHEEL) < ARCH + 0.004) & (p.v[:, 0] > 0.65)
    for chain in edges(p):
        line = [i for i in chain if rim[i]]
        if len(line) > 40:
            add("trim", _strip(p.v[line], p.v[line] + [-0.05, 0, 0]))
    t = np.linspace(-0.10, np.pi + 0.10, 40)
    arc = np.stack([np.zeros(40), WHEEL + np.sin(t) * (ARCH + 0.012), axle + np.cos(t) * (ARCH + 0.012)], 1)
    add("dark", _strip(arc + [0.96, 0, 0], arc + [0.40, 0, 0]), block((0.02, 0.73, 0.92), (0.40, 0.675, axle), 0.005))
    return p


def _pane(p, area, a, b, side, rim=0.030, deep=0.004):
    whole, rest = _on(p, inside(area, a(p.v), b(p.v)), side(p))
    glass, frame = cut(whole, inside(area.buffer(-rim), a(whole.v), b(whole.v)))
    return glass.pushed(-deep), frame.pushed(-0.002), rest


s_, x_, y_ = (lambda v: v[:, 2]), (lambda v: v[:, 0]), (lambda v: v[:, 1])
beside = lambda p: 0.55 - p.v[:, 0]


_both = lambda p: (p, p.reversed())


def _cab(h, thin):
    use(cab)
    half, whole = {}, {}
    add = lambda name, *p: half.setdefault(name, []).extend(p)
    middle = lambda name, *p: whole.setdefault(name, []).extend(p)
    p = mesh.body_mesh(h, 1.06, 2.80, BOX_FRONT - 0.03, 3.22)
    p = _arch(p, FRONT, add)
    glass, rim, p = _pane(p, outline(CAB_WINDOW, 0.035), s_, y_, beside, 0.026)
    add("glass", glass); add("gloss", rim)
    over = lambda p: 1.36 - p.v[:, 1]
    glass, rim, p = _pane(p, outline(WINDSCREEN, 0.03), x_, lambda v: v[:, 2] + BOW * v[:, 0] ** 2, over, 0.030)
    add("glass", glass); add("gloss", rim)

    front = lambda p: 1.75 - p.v[:, 2]
    lamp, p = _on(p, inside(outline(HEADLAMP, 0.025), around(p.v), p.v[:, 1]), front(p))
    add("lens", lamp.pushed(-0.002)); add("gloss", *_both(walls(lamp, -0.07 * lamp.n))); add("shell_lamp", lamp.pushed(-0.060))
    for x, s, y, size in ((0.800, 2.89, 0.940, 0.066), (0.620, 2.99, 0.905, 0.042), (0.925, 2.72, 1.030, 0.044)):
        at = on_front(around(np.array([[x, y, s]]))[0], y)
        out = shape.normals(at[None])[0] * [0.5, 0.2, 1]
        out /= np.linalg.norm(out)
        add("beam" if size > 0.05 else "projector", ball([size * 1.6] * 3, at - out * 0.064))
        add("chrome", tube(_hoop(at - out * 0.036, out, size * 1.1), 0.006, out, closed=True, sides=6))
    drl = np.array([on_front(u, y) for u, y in _round((0.575, 3.01, 0.828), (0.690, 2.95, 0.815), (0.860, 2.84, 0.835), (0.930, 2.77, 0.895))])
    out = shape.normals(drl)
    add("drl", tube(shape.settle(mesh.resample(drl, 0.03), 3) - out.mean(0) * 0.016, 0.010, (0, 1, 0), sides=6))

    grille, p = _on(p, inside(outline(GRILLE, 0.03), p.v[:, 0], p.v[:, 1]), front(p))
    area = outline(GRILLE, 0.03)
    add("trim", *_both(walls(grille, np.tile([0, 0, -0.07], (len(grille.v), 1)), skip=grille.v[:, 0] < 0.002)))
    add("dark", grille.moved([0, 0, -0.065]))
    for y, high in ((1.010, 0.016), (0.925, 0.018), (0.838, 0.018)):  # three broad bars, full of small holes
        xs = [x for x in np.arange(0, 0.7, 0.004) if inside(area, np.array([x]), np.array([y]))[0] < -0.006]
        slat = np.array([on_nose(x, y) for x in np.linspace(0, xs[-1], 14)])
        add("trim", sweep(slat, [(-high - 0.012, -0.045), (high, -0.045), (high, -0.016), (-high, -0.002), (-high - 0.012, -0.010)], (0, 0, 1)))
        for x in np.arange(0.15, xs[-1] - 0.02, 0.021):
            add("dark", ball((0.011, 0.011, 0.004), on_nose(x, y - 0.002) + [0, 0, -0.009], detail=(6, 8)))
    # The star.
    at = on_nose(0, 0.925) + [0, 0, 0.018]
    middle("trim", mesh.lathe([(0.0, 0.004), (0.098, 0.0), (0.104, -0.022)], 40).turned(TO_FRONT).moved(at - [0, 0, 0.006]))
    middle("chrome", tube(_hoop(at, np.array([0, 0, 1.0]), 0.098, 48), 0.0085, (0, 0, 1), closed=True, sides=8))
    for i in range(3):
        a = np.pi / 2 + i * 2 * np.pi / 3
        out, over_ = np.array([np.cos(a), np.sin(a), 0]), np.array([-np.sin(a), np.cos(a), 0])
        v = np.array([at + over_ * 0.017, at + out * 0.094, at - over_ * 0.017, at + [0, 0, 0.014]])
        middle("chrome", mesh.faceted(Patch(v, [(0, 3, 1), (1, 3, 2)]) if np.cross(v[3] - v[0], v[1] - v[0])[2] > 0 else Patch(v, [(0, 1, 3), (1, 2, 3)])))

    bumper, p = _on(p, inside(outline(BUMPER), around(p.v), p.v[:, 1]), front(p) - 0.12)
    for places, deep, name in ((INTAKE, 0.05, "trim"), (FOG, 0.035, "trim")):
        use_x = places is INTAKE
        area = outline(places, 0.02)
        hole, bumper = _on(bumper, inside(area, bumper.v[:, 0] if use_x else around(bumper.v), bumper.v[:, 1]), front(bumper))
        add("trim", *_both(walls(hole, -deep * hole.n, skip=hole.v[:, 0] < 0.002)))
        add("dark", hole.pushed(-deep + 0.004))
    at = on_front(around(np.array([[0.855, 0, 2.85]]))[0], 0.612)
    out = shape.normals(at[None])[0] * [0.6, 0.0, 1]
    out /= np.linalg.norm(out)
    add("projector", ball((0.105, 0.085, 0.05), at - out * 0.035)); add("lens", ball((0.115, 0.092, 0.03), at - out * 0.018))
    add("bumper", *([thin(bumper, 0.25)]))
    under, p = cut(p, p.v[:, 1] - 0.315)
    add("trim", under)
    # The dark strip low along the doors.
    strip, p = _on(p, inside(outline([(BOX_FRONT, 0.578), (1.66, 0.578), (1.71, 0.785), (BOX_FRONT, 0.785)]), p.v[:, 2], p.v[:, 1]), beside(p))
    add("bumper", thin(strip.pushed(0.004), 0.25), walls(strip.pushed(0.004), -0.01 * strip.n))
    add("body", thin(p, 0.24))
    for places in CAB_SEAMS:
        _seam(add, _line(places))

    line = _line([("side", 1.52, 1.460), ("side", 1.40, 2.08)], 0.05)
    add("trim", sweep(line, [(-0.013, -0.004), (0.013, -0.004), (0.013, 0.006), (-0.013, 0.006)], shape.normals(line)))
    add("trim", block((0.030, 0.034, 0.190), on_side(0.945, 1.265) + [0.016, 0, 0], 0.012))
    # White reflective strips down the pillars beside the windscreen, and the plastic behind the mirror.
    line = []
    for bare in np.linspace(1.73, 2.40, 16):
        x = np.interp(bare, (1.710, 2.385), (0.825, 0.925))
        at = _find(lambda y: (x, y, bare - BOW * x * x), 3.0, 1.0)
        for _ in range(5):  # out and down over the pillar
            n = shape.normals(at[None])[0]
            way = np.array([-n[1], n[0], 0])
            at = shape.settle((at + way / np.linalg.norm(way) * np.sign(way[0]) * 0.0085)[None])[0]
        line.append(at)
    line = np.array(line)
    add("white", ribbon(line, shape.normals(line), 0.042, 0.0015))
    _mirror(add)
    for x0, x1 in ((0.70, 0.06), (-0.04, -0.66)):
        line = np.array([on_top(abs(x), 2.395 - BOW * x * x - 0.05 * t) * [np.sign(x) or 1, 1, 1] + [0, 0.012, 0] for t, x in zip(np.linspace(0, 1, 12), np.linspace(x0, x1, 12))])
        middle("trim", sweep(line, [(-0.008, -0.008), (0.008, -0.008), (0.003, 0.010), (-0.003, 0.010)], (0, 1, 0.8)))
    # The vents in the bonnet.
    for x in np.arange(0.33, 0.70, 0.019):
        a, b = on_top(x + 0.030, 2.482 - BOW * (x + 0.03) ** 2), on_top(x, 2.560 - BOW * x * x)
        add("dark", ribbon(np.array([a, b]), shape.normals(np.array([a, b])), 0.012, 0.0015))
    # The siren's loudspeaker, low on the driver's side.
    at = on_nose(0.690, 0.610) + [0, 0, 0.030]
    middle("bumper", block((0.200, 0.215, 0.110), at + [0, 0, -0.022], 0.03))
    middle("dark", mesh.lathe([(0.0, 0.0), (0.076, 0.0), (0.080, -0.01)], 32).turned(TO_FRONT).moved(at + [0, 0, 0.037]))
    for r in (0.020, 0.045, 0.072):
        middle("trim", tube(_hoop(at + [0, 0, 0.040], np.array([0, 0, 1.0]), r, 32), 0.005, (0, 0, 1), closed=True, sides=6))
    # Mud flaps behind the front wheels.
    add("trim", block((0.24, 0.34, 0.012), (0.85, 0.36, FRONT - 0.485), 0.004))
    return half, whole


# These turn what a lathe makes about x to look ahead, back or up.
TO_FRONT = np.array([[0, 0, -1], [0, 1, 0], [1, 0, 0.0]])
TO_BACK = np.array([[0, 0, 1], [0, 1, 0], [-1, 0, 0.0]])
UPWARDS = np.array([[0, -1, 0], [1, 0, 0], [0, 0, 1.0]])


def _hoop(at, out, radius, count=28):
    a = np.cross(out, [0, 1, 0])
    a /= np.linalg.norm(a)
    b = np.cross(a, out)
    t = np.arange(count) * 2 * np.pi / count
    return at + radius * (np.cos(t)[:, None] * a + np.sin(t)[:, None] * b)


def _box(h, thin):
    """The box, whose two sides differ. Returns its fixed parts, then the left and right back doors."""
    use(box)
    made, doors = {}, {-1: {}, 1: {}}
    leaves = []
    blank = mesh.body_mesh(h, 1.16, 2.92, BOX_BACK - 0.06, BOX_FRONT + 0.06)
    for sign in (1, -1):
        add = lambda name, *p: made.setdefault(name, []).extend(p if sign > 0 else [q.mirrored() for q in p])
        p = _arch(Patch(blank.v, blank.f, blank.n), REAR, add)
        # The back doorway.
        left, right, low, high = DOORWAY
        reach = right if sign > 0 else -left
        back = lambda p: p.v[:, 2] - BOX_BACK - 0.02
        leaf, p = _on(p, inside(outline([(-0.1, low), (reach, low), (reach, high), (-0.1, high)]), p.v[:, 0], p.v[:, 1]), back(p))
        leaves.append(leaf if sign > 0 else leaf.mirrored())
        for places in WINDOWS[sign]:
            glass, rim, p = _pane(p, outline(places, 0.02), s_, y_, lambda p: 1.0 - p.v[:, 0], 0.022, 0.006)
            add("privacy", glass); add("gloss", rim)
        add("body", *_panels(p, thin))
        # The rounded lip over the wheel.
        t = np.linspace(-0.02, np.pi + 0.02, 40)
        r = ARCH + 0.045
        lip = np.stack([np.full(40, WIDE), WHEEL + np.sin(t) * r, REAR + np.cos(t) * r], 1)
        add("plain", sweep(lip, [(-0.046, -0.01), (0.046, -0.01), (0.046, 0.004), (0.030, 0.018), (-0.030, 0.022), (-0.046, 0.014)], (1, 0, 0)))
        for places in SEAMS[sign]:
            _seam(add, np.array([on_side(s, y) for s, y in mesh.resample(np.c_[np.array(places, float), np.zeros(len(places))], 0.06)[:, :2]]), 0.006)
        # A gutter along the edge of the roof.
        add("plain", block((0.022, 0.030, BOX_FRONT - BOX_BACK - 0.36), (WIDE - 0.002, TOP - 0.052, (BOX_FRONT + BOX_BACK) / 2 + 0.16), 0.008))
        _fittings(add, sign)
    # The doors are one flat sheet, parted where they meet.
    sheet = mesh.join([Patch(p.v, p.f, p.n) for p in leaves])
    for side, value in ((-1, sheet.v[:, 0] - SEAM), (1, SEAM - sheet.v[:, 0])):
        to = doors[side]
        leaf, _ = cut(sheet, value, on_body=False)
        if side < 0:
            glass, rim, leaf = _pane(leaf, outline(BACK_WINDOW, 0.02), x_, y_, lambda p: np.full(len(p.v), -1.0), 0.016, 0.006)
            to["privacy"], to["gloss"] = [glass], [rim]
        to["body"] = _panels(leaf, thin)
        a, b = (DOORWAY[0], SEAM) if side < 0 else (SEAM, DOORWAY[1])
        frame = np.array([(a, DOORWAY[2], BOX_BACK), (b, DOORWAY[2], BOX_BACK), (b, DOORWAY[3], BOX_BACK), (a, DOORWAY[3], BOX_BACK), (a, DOORWAY[2], BOX_BACK)], float)
        _seam(lambda name, *p: to.setdefault(name, []).extend(p), mesh.resample(frame, 0.08), 0.012, False)
    to = doors[-1]
    put = lambda name, *p: to.setdefault(name, []).extend(p)
    put("trim", block((0.168, 0.170, 0.012), (-0.363, 1.395, BOX_BACK - 0.003), 0.02))
    put("dark", block((0.105, 0.120, 0.004), (-0.363, 1.395, BOX_BACK - 0.009), 0.01)); put("gloss", block((0.036, 0.105, 0.012), (-0.372, 1.395, BOX_BACK - 0.012), 0.006))
    for y in (1.650, 0.870):  # rubber stops
        put("rubber", mesh.lathe([(0.0, 0.055), (0.030, 0.052), (0.038, 0.040), (0.040, 0.0)], 24).turned(TO_BACK).moved((-0.272, y, BOX_BACK)))
    for side, x in ((-1, -1.0), (1, 1.0)):  # hinges
        for y in (2.477, 0.940):
            made.setdefault("plain", []).append(block((0.250, 0.068, 0.020), (x, y, BOX_BACK - 0.006), 0.006))
            for d in (-0.018, 0.018):
                made.setdefault("dark", []).append(ball((0.020, 0.020, 0.010), (x - side * 0.105, y + d, BOX_BACK - 0.016), detail=(8, 10)))
    use(cab)
    return made, doors


# The outlines of doors and lockers on the sides of the box.
SEAMS = {
    -1: [[(0.500, 0.460), (0.500, 2.700), (-0.780, 2.700), (-0.780, 0.460), (0.500, 0.460)], [(-2.180, 0.700), (-2.180, 2.640), (-2.945, 2.640), (-2.945, 0.700), (-2.180, 0.700)]],
    1: [[(-1.000, 0.400), (-1.000, 0.780), (0.400, 0.780), (0.400, 0.400), (-1.000, 0.400)]],
}


def _latch(add, s, y, high=0.215):
    """A flush black handle in the side of the box."""
    add("trim", block((0.012, high, 0.155), (WIDE + 0.002, y, s), 0.02))
    add("dark", block((0.004, high * 0.68, 0.090), (WIDE + 0.008, y, s), 0.008)); add("gloss", block((0.012, high * 0.60, 0.030), (WIDE + 0.010, y, s - 0.006), 0.006))
    add("gloss", mesh.lathe([(0.0, 0.006), (0.017, 0.004), (0.020, 0.0)], 20).moved((WIDE, y - 0.175, s - 0.01)))


def _fittings(add, sign):
    marker = lambda s, y: add("amber", block((0.020, 0.040, 0.105), (WIDE + 0.004, y, s), 0.012))
    if sign < 0:
        _latch(add, 0.310, 1.370)
        _latch(add, -2.735, 1.370, 0.240)
        add("trim", block((0.014, 0.170, 0.070), (WIDE + 0.003, 1.330, -0.655), 0.014))
        # The runner of the sliding door.
        add("trim", block((0.055, 0.180, 1.560), (WIDE + 0.024, 1.565, -1.360), 0.022), block((0.020, 0.030, 1.50), (WIDE + 0.050, 1.500, -1.360), 0.006))
        for y in (2.30, 1.62, 0.90):
            add("plain", block((0.022, 0.060, 0.085), (WIDE + 0.008, y, -2.150), 0.006))
        marker(0.555, 0.680); marker(-2.555, 0.625)
        # The step that slides out under the door.
        add("trim", block((0.24, 0.035, 0.80), (1.03, 0.245, -0.33), 0.008))
        for s in np.arange(-0.62, 0.0, 0.17):
            add("safety", block((0.012, 0.022, 0.095), (1.152, 0.245, s), 0.003))
    else:
        marker(0.520, 0.680); marker(-2.540, 0.680)
        add("trim", block((0.016, 0.225, 0.325), (WIDE + 0.004, 1.215, -0.730), 0.012))  # where the mains lead goes in
        add("white", block((0.008, 0.160, 0.180), (WIDE + 0.012, 1.215, -0.730), 0.006)); add("amber", block((0.008, 0.110, 0.045), (WIDE + 0.015, 1.215, -0.835), 0.008))
        add("trim", block((0.014, 0.090, 0.100), (WIDE + 0.004, 1.560, -1.870), 0.01)); add("alloy", block((0.030, 0.060, 0.060), (WIDE + 0.012, 1.555, -1.900), 0.01))
        for s in (-0.93, -0.30, 0.34):  # catches of the locker
            add("trim", block((0.020, 0.060, 0.035), (WIDE + 0.006, 0.425, s), 0.006))
        for s in (-0.90, 0.33):
            add("gloss", mesh.lathe([(0.0, 0.006), (0.020, 0.004), (0.024, 0.0)], 20).moved((WIDE, 0.700, s)))


def build(h, thin):
    """The right half of the cab, which is mirrored; what goes right across; the box; and its two back doors."""
    return (*_cab(h, thin), *_box(h, thin))


def _mirror(add):
    """A tall mirror on two arms, in black plastic, with the amber lamp below it."""
    x, y, s = 1.265, 1.560, 1.640
    shell = ball([0.215, 0.370, 0.140], (0, 0, 0), power=(0.50, 0.55), detail=(24, 36))
    v = shell.v.copy()
    v[:, 2] -= 0.18 * v[:, 0]
    back, front = cut(Patch(v + [x, y, s], shell.f), v[:, 2] + 0.035 + 0.18 * v[:, 0], on_body=False)
    add("trim", front)
    flat = back.v.copy()
    flat[:, 2] = s - 0.032 - 0.18 * (flat[:, 0] - x)
    n = np.array([-0.18, 0, -1.0])
    add("mirror", Patch(flat, back.f, np.tile(n / np.linalg.norm(n), (len(flat), 1))))
    for up in (-0.145, -0.055):
        add("trim", tube(np.array([on_side(1.93, 1.49 + up) - [0.03, 0, 0], [x - 0.12, y + up, s + 0.10], [x - 0.06, y + up, s + 0.02]]), 0.022, (0, 1, 0), sides=8))
    corner = [(2.045, 1.400), (1.840, 1.415), (1.790, 1.640), (1.830, 1.680), (2.010, 1.500)]
    line = np.array([on_side(a, b) for a, b in corner])
    n = shape.normals(line)
    add("trim", mesh.prism(shapely.Polygon([(a, b) for a, b in corner]), 0.03, np.array([[0, 0, 1], [0, 1, 0], [1, 0, 0.0]]), (line[:, 0].mean(), 0, 0)))
    at = on_side(2.130, 1.120)
    add("trim", block((0.075, 0.062, 0.150), at + [0.020, 0, 0], 0.012)); add("amber", block((0.060, 0.056, 0.070), at + [0.034, 0, 0.055], 0.012))


def wheel(rear):
    """A right-hand wheel: silver steel with a ring of holes. The back ones are pairs, whose outer rim is a deep dish.
    Returns (turning parts, still parts)."""
    turning, still = {}, {}
    add = lambda name, *p: turning.setdefault(name, []).extend(p)
    w, rim = 0.1025, 0.212
    side = [(rim - 0.004, w - 0.020), (rim + 0.008, w - 0.006), (rim + 0.030, w + 0.004), (rim + 0.060, w + 0.008), (rim + 0.095, w + 0.004), (WHEEL - 0.022, w - 0.006), (WHEEL - 0.009, w - 0.016), (WHEEL - 0.003, w - 0.030)]
    edge = w - 0.030
    ribs = []
    for a, b in ((-edge, -0.045), (-0.035, 0.035), (0.045, edge)):
        ribs += [(WHEEL - 0.012, a), (WHEEL - 0.002, a + 0.001), (WHEEL, (a + b) / 2), (WHEEL - 0.002, b - 0.001), (WHEEL - 0.012, b)]
    for shift in (0, -0.235) if rear else (0,):
        move = [shift, 0, 0]
        add("tyre", mesh.lathe(mesh.smooth_line(side, 2), 64).moved(move), mesh.lathe(mesh.smooth_line([(r, -x) for r, x in side], 2)[::-1], 64).moved(move), creased(mesh.lathe(ribs, 72), 30).moved(move))
        for i in range(60):
            t = i * 2 * np.pi / 60
            for way in (-1, 1):
                x = np.linspace(0.048, edge, 3)
                line = np.stack([way * x + shift, np.cos(t + x * way) * (WHEEL - 0.001), np.sin(t + x * way) * (WHEEL - 0.001)], 1)
                add("groove", ribbon(line, np.c_[np.zeros(3), line[:, 1:] / WHEEL], 0.004, 0.0006))
    face = w - (0.120 if rear else 0.040)
    lip = [(rim - 0.006, w - 0.014), (rim + 0.001, w - 0.009), (rim + 0.002, w - 0.014)]
    if rear:
        lip = [(0.188, face - 0.004), (0.192, w - 0.040)] + lip
    add("steel", creased(mesh.lathe([(0.082, face + 0.012), (0.108, face + 0.012), (0.120, face + 0.004), (0.160, face - 0.006), (0.180, face - 0.014)] + lip, 64), 30))
    for i in range(16):
        t = i * 2 * np.pi / 16
        add("dark", ball((0.010, 0.026, 0.026), (face - 0.002, 0.148 * np.cos(t), 0.148 * np.sin(t)), detail=(8, 12)))
    hub = 0.055 if rear else 0.040
    add("bowl", creased(mesh.lathe([(0.0, face + hub), (0.040, face + hub), (0.048, face + hub - 0.008), (0.052, face + 0.014), (0.084, face + 0.013)], 36), 30))
    for i in range(6):
        t = i * 2 * np.pi / 6 + 0.3
        at = np.array([0, 0.090 * np.cos(t), 0.090 * np.sin(t)])
        add("chrome", creased(mesh.lathe([(0.0, face + 0.036), (0.012, face + 0.034), (0.014, face + 0.012)], 6).moved(at), 30))
        # The yellow pointers that show when a nut has worked loose.
        add("safety", block((0.004, 0.012, 0.040), (0, 0, 0), 0.002).turned(np.array([[1, 0, 0], [0, np.cos(t), np.sin(t)], [0, -np.sin(t), np.cos(t)]])).moved(at + [face + 0.022, 0, 0]))
    still["disc"] = [creased(mesh.lathe([(0.075, face - 0.045), (0.14, face - 0.045), (0.14, face - 0.075)], 40), 30)]
    still["dark"] = [mesh.lathe([(0.0, face - 0.09), (rim - 0.01, face - 0.09)], 32)]
    return turning, still
