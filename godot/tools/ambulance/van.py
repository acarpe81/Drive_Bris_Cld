"""The bodywork of the ambulance: one smooth solid, cut into panels, glass and lamps.

Points are (x, y, s) as in ../police_car/shape.py: out from the middle, up, and ahead of the point midway between
the axles. The sizes are those of the large panel vans that British ambulances are made from: 5.9 m long,
2.02 m wide, 2.6 m high and 3.66 m between the axles. It is no particular make.
"""
import numpy as np

import mesh
import shape
from mesh import Patch, ball, block, creased, cut, edges, inside, outline, ribbon, sweep, tube, walls
from shape import curve, smax, step

AXLE = 1.83
WHEEL = 0.345
ARCH = 0.405
NOSE_FROM = 2.05  # where the sides begin to curve round to the front
FLOOR = 0.66  # of the part for the patient

_SIDES = curve([(0.18, 0.93), (0.30, 0.975), (0.42, 0.995), (0.80, 1.008), (1.15, 1.008), (1.30, 0.998), (1.90, 0.958), (2.30, 0.930), (2.70, 0.900)], 0.03)
_NOSE = curve([(0.20, 2.80), (0.28, 2.88), (0.36, 2.935), (0.52, 2.950), (0.64, 2.945), (0.71, 2.905), (1.00, 2.870), (1.10, 2.830), (1.30, 2.700)], 0.015)
_TAIL = curve([(0.20, -2.80), (0.30, -2.89), (0.40, -2.930), (0.55, -2.940), (1.20, -2.930), (2.20, -2.885), (2.70, -2.850)], 0.02)
_BONNET = curve([(1.70, 1.40), (2.10, 1.345), (2.40, 1.270), (2.62, 1.185), (2.77, 1.090), (2.86, 0.985), (3.00, 0.75)], 0.03)
_ROOF = curve([(-3.20, 2.470), (-2.95, 2.530), (-2.60, 2.575), (-1.50, 2.600), (0.70, 2.600), (0.95, 2.570), (1.18, 2.450), (1.42, 2.210), (2.22, 1.320), (2.60, 0.90), (3.20, 0.20)], 0.05)


def half_width(y, s):
    w = _SIDES(y) - 0.035 * step(1.1, 2.3, s)
    r = np.hypot(np.abs(s) - AXLE, y - WHEEL)
    w = w + 0.014 * (1 - step(0.465, 0.515, r)) * (1 - step(0.85, 1.0, y))
    # A long hollow between two creases, which keeps the flat sides from looking like card.
    along = step(-2.75, -2.60, s) * (1 - step(1.95, 2.15, s))
    return w - 0.007 * along * step(1.245, 1.262, y) * (1 - step(1.330, 1.350, y))


def ground_plan(x, y, s):
    w = half_width(y, s)
    out = x - w
    across = np.maximum(x, 0) / w
    a, p = _NOSE(y) - NOSE_FROM, 2.5
    t = np.maximum(s - NOSE_FROM, 0) / a
    out = np.where(s > NOSE_FROM, w * ((t**p + across**p) ** (1 / p) - 1), out)
    a, p = 0.17, 2.6
    begin = _TAIL(y) + a
    t = np.maximum(begin - s, 0) / a
    # Flat across the doors, and round only at the corners.
    corner = np.maximum(x - (w - a), 0) / a
    back = a * ((t**p + corner**p) ** (1 / p) - 1)
    return np.where(s < begin, back, out)


def solid(x, y, s):
    x = np.abs(x)
    bonnet = _BONNET(s) - 0.05 * np.clip(x / 0.9, 0, 1) ** 2.5
    roof = _ROOF(s + 0.26 * x * x * step(0.7, 1.3, s)) - 0.035 * (x / 0.9) ** 2
    top = np.maximum(bonnet, roof)
    top = top + np.maximum(0.04 - np.abs(bonnet - roof), 0) ** 2 / 0.16
    body = smax(ground_plan(x, y, s), y - top, 0.09 + 0.06 * (1 - step(1.0, 1.6, s)))
    return smax(body, 0.30 + 0.06 * step(2.4, 2.9, np.abs(s)) - y, 0.035)


# The other modules of the police car's tools cut and smooth whatever solid this is.
shape.solid = solid

WINDSCREEN = [(-0.1, 2.165), (0.40, 2.125), (0.76, 2.020), (0.850, 1.940), (0.800, 1.330), (0.730, 1.285), (0.40, 1.375), (-0.1, 1.415)]
CAB_WINDOW = [(1.93, 1.385), (1.45, 1.385), (1.02, 1.385), (1.00, 1.41), (1.00, 1.97), (1.03, 2.01), (1.33, 2.01), (1.62, 1.71), (1.92, 1.42)]
SIDE_WINDOW = [(0.02, 1.53), (0.70, 1.53), (0.70, 2.00), (0.02, 2.00)]
BACK_WINDOW = [(0.115, 1.40), (0.750, 1.40), (0.735, 2.06), (0.115, 2.06)]
BACK_DOOR = [(0.0, 0.50), (0.865, 0.50), (0.835, 2.36), (0.0, 2.36)]
HEADLAMP = [(0.560, 0.800), (0.590, 0.965), (0.720, 1.060), (0.890, 1.130), (0.925, 1.080), (0.925, 0.900), (0.885, 0.800), (0.740, 0.765)]
GRILLE = [(-0.1, 0.985), (0.500, 0.975), (0.535, 0.930), (0.505, 0.790), (0.470, 0.765), (-0.1, 0.760)]
INTAKE = [(-0.1, 0.570), (0.570, 0.570), (0.640, 0.530), (0.620, 0.420), (0.560, 0.395), (-0.1, 0.395)]
FOG = [(0.720, 0.545), (0.865, 0.540), (0.850, 0.440), (0.735, 0.440)]
TAILLAMP = [(0.872, 0.800), (0.980, 0.800), (0.980, 1.330), (0.872, 1.330)]


def _find(at, near, far):
    for _ in range(4):
        t = np.linspace(near, far, 300)
        first = max(1, int(np.argmax(solid(*np.broadcast_arrays(*at(t))) < 0)))
        near, far = t[first - 1], t[first]
    return np.array([float(c) for c in at(far)])


on_nose = lambda x, y: _find(lambda s: (x, y, s), 3.1, 1.3)
on_tail = lambda x, y: _find(lambda s: (x, y, s), -3.1, -1.8)
on_side = lambda s, y: _find(lambda x: (x, y, s), 1.2, 0.1)
on_top = lambda x, s: _find(lambda y: (x, y, s), 2.8, 0.7)
PLACE = {"nose": on_nose, "tail": on_tail, "side": on_side, "top": on_top}


def _line(places, gap=0.03):
    p = np.array([PLACE[kind](a, b) for kind, a, b in places])
    return shape.settle(mesh.resample(p, gap), 3)


SEAMS = [
    [("side", 2.06, 0.62), ("side", 2.07, 1.00), ("side", 2.04, 1.36), ("side", 1.72, 1.70), ("side", 1.38, 2.075), ("side", 0.955, 2.075), ("side", 0.955, 1.30), ("side", 0.955, 0.40), ("side", 1.36, 0.40)],
    [("side", 0.86, 0.40), ("side", 0.86, 2.22), ("side", -0.46, 2.22), ("side", -0.46, 0.40), ("side", 0.86, 0.40)],
    [("nose", 0.0, 1.035), ("nose", 0.45, 1.030), ("nose", 0.60, 1.045), ("nose", 0.76, 1.110), ("nose", 0.88, 1.175)],
    [("nose", 0.0, 0.725), ("nose", 0.50, 0.725), ("nose", 0.80, 0.728), ("nose", 0.93, 0.735), ("side", 2.26, 0.735)],
]


def _on(p, value, side):
    return cut(p, np.maximum(value, side))


def _strip(a, b):
    k = len(a)
    i = np.arange(k - 1)
    p = Patch(np.concatenate([a, b]), np.concatenate([np.stack([i, i + 1, i + k], 1), np.stack([i + 1, i + k + 1, i + k], 1)]))
    middle = p.v.mean(0)
    return p if ((p.v[p.f[:, 0]] - middle)[:, 1:] * p.n[p.f[:, 0]][:, 1:]).sum() < 0 else p.reversed()


def build(h):
    """{material: [patches]} for the right half, which is mirrored; for parts that go right across; and for the
    right-hand back door."""
    half, whole, door = {}, {}, {}
    add = lambda name, *p: half.setdefault(name, []).extend(p)
    middle = lambda name, *p: whole.setdefault(name, []).extend(p)
    shut = lambda name, *p: door.setdefault(name, []).extend(p)
    p = mesh.body_mesh(h, 1.10, 2.70, -3.05, 3.05)

    for front in (1, -1):
        gone = np.maximum(np.hypot(p.v[:, 2] - front * AXLE, p.v[:, 1] - WHEEL) - ARCH, 0.60 - p.v[:, 0])
        _, p = cut(p, gone)
        rim = (np.hypot(p.v[:, 2] - front * AXLE, p.v[:, 1] - WHEEL) < ARCH + 0.004) & (p.v[:, 0] > 0.65)
        for chain in edges(p):
            line = [i for i in chain if rim[i]]
            if len(line) > 40:
                add("trim", _strip(p.v[line], p.v[line] + [-0.05, 0, 0]))
        t = np.linspace(-0.16, np.pi + 0.16, 40)
        arc = np.stack([np.zeros(40), WHEEL + np.sin(t) * (ARCH + 0.012), front * AXLE + np.cos(t) * (ARCH + 0.012)], 1)
        add("dark", _strip(arc + [0.96, 0, 0], arc + [0.50, 0, 0]))
        add("dark", block((0.02, 0.86, 0.86), (0.50, 0.55, front * AXLE), 0.005))

    # Windows, each a pane with a black rim.
    def pane(p, area, a, b, side, name, rim=0.030, deep=0.004):
        whole_, rest = _on(p, inside(area, a(p.v), b(p.v)), side(p))
        glass, frame = cut(whole_, inside(area.buffer(-rim), a(whole_.v), b(whole_.v)))
        return glass.pushed(-deep), frame.pushed(-0.002), rest

    s_, x_, y_ = (lambda v: v[:, 2]), (lambda v: v[:, 0]), (lambda v: v[:, 1])
    beside = lambda p: 0.55 - p.v[:, 0]
    glass, rim, p = pane(p, outline(CAB_WINDOW, 0.03), s_, y_, beside, "glass")
    add("glass", glass); add("gloss", rim)
    glass, rim, p = pane(p, outline(SIDE_WINDOW, 0.05), s_, y_, beside, "privacy")
    add("privacy", glass); add("gloss", rim)
    glass, rim, p = pane(p, outline(WINDSCREEN, 0.05), x_, s_, lambda p: np.maximum(0.25 - p.n[:, 1], 1.20 - p.v[:, 2]), "glass", 0.045)
    add("glass", glass); add("gloss", rim)

    # Headlamps, grille and the openings in the bumper.
    front = lambda p: 2.1 - p.v[:, 2]
    lamp, p = _on(p, inside(outline(HEADLAMP, 0.03), p.v[:, 0], p.v[:, 1]), front(p))
    add("lens", lamp.pushed(-0.002)); add("gloss", walls(lamp, -0.07 * lamp.n)); add("bowl", lamp.pushed(-0.065))
    for x, y, size in ((0.665, 0.880, 0.050), (0.800, 0.915, 0.040)):
        at = on_nose(x, y)
        out = shape.normals(at[None])[0] * [0.4, 0.2, 1]
        out /= np.linalg.norm(out)
        add("beam", ball([size * 1.7] * 3, at - out * 0.062))
        hoop = _hoop(at - out * 0.040, out, size * 1.12)
        add("chrome", tube(hoop, 0.005, out, closed=True, sides=6))
    drl = np.array([on_nose(x, y) for x, y in ((0.585, 0.830), (0.612, 0.950), (0.715, 1.030), (0.875, 1.095))])
    add("drl", tube(shape.settle(mesh.resample(drl, 0.03), 3) - [0, 0, 0.022], 0.008, (0, 0, 1), sides=6))
    for places, deep, rows, name in ((GRILLE, 0.06, np.arange(0.800, 0.96, 0.036), "grille"), (INTAKE, 0.08, np.arange(0.425, 0.56, 0.040), "trim")):
        area = outline(places, 0.02)
        hole, p = _on(p, inside(area, p.v[:, 0], p.v[:, 1]), front(p))
        add("trim", walls(hole, np.tile([0, 0, -deep], (len(hole.v), 1)), skip=hole.v[:, 0] < 0.002))
        add("dark", hole.moved([0, 0, -deep + 0.005]))
        for y in rows:
            xs = [x for x in np.arange(0, 0.7, 0.004) if inside(area, np.array([x]), np.array([y]))[0] < -0.004]
            slat = np.array([on_nose(x, y) for x in np.linspace(0, xs[-1], 12)])
            add(name, sweep(slat, [(-0.009, -0.05), (0.009, -0.05), (0.009, -0.010), (-0.009, -0.010)], (0, 0, 1)))
    fog, p = _on(p, inside(outline(FOG, 0.015), p.v[:, 0], p.v[:, 1]), front(p))
    add("projector", fog.pushed(-0.012)); add("trim", walls(fog, -0.02 * fog.n))

    # The back doors with their windows, and the lamps beside them.
    back = lambda p: p.v[:, 2] + 2.70
    leaf, p = _on(p, inside(outline(BACK_DOOR), p.v[:, 0], p.v[:, 1]), back(p))
    glass, rim, leaf = pane(leaf, outline(BACK_WINDOW, 0.05), x_, y_, back, "privacy")
    shut("privacy", glass); shut("gloss", rim); shut("body", leaf)
    lamp, p = _on(p, inside(outline(TAILLAMP, 0.012), p.v[:, 0], p.v[:, 1]), back(p))
    add("gloss", walls(lamp, -0.02 * lamp.n))
    for name, low, high in (("clear", 0.0, 0.905), ("brake", 0.905, 1.045), ("tail", 1.045, 1.185), ("red", 1.185, 2.0)):
        piece, _ = cut(lamp, np.maximum(low - lamp.v[:, 1], lamp.v[:, 1] - high))
        add(name, piece.pushed(0.002))

    under, p = cut(p, p.v[:, 1] - 0.385)
    add("trim", under)
    add("body", p)

    def seam(to, line):
        n = shape.normals(line)
        to("seam", ribbon(line, n, 0.008, 0.0007))
        shift = np.cross(np.gradient(line, axis=0), n)
        shift /= np.maximum(np.linalg.norm(shift, axis=1, keepdims=True), 1e-9)
        for side in (-1, 1):
            q = ribbon(line + shift * side * 0.0055, n, 0.003, 0.0007)
            q.n = q.n - np.repeat(shift, 2, 0) * side * 0.8
            q.n /= np.linalg.norm(q.n, axis=1, keepdims=True)
            to("plain", q)

    for places in SEAMS:
        seam(add, _line(places))
    seam(add, _line([("tail", 0.004, 0.50), ("tail", 0.865, 0.50), ("tail", 0.850, 1.40), ("tail", 0.835, 2.36), ("tail", 0.004, 2.36)]))
    seam(shut, _line([("tail", 0.004, 0.50), ("tail", 0.004, 1.40), ("tail", 0.004, 2.36)]))
    for y in (0.72, 1.32, 2.16):  # hinges
        at = on_tail(0.875, y)
        add("trim", block((0.075, 0.055, 0.022), at + [-0.012, 0, -0.004], 0.006))
    at = on_tail(0.075, 1.02)
    shut("trim", block((0.055, 0.22, 0.030), at + [0, 0, -0.008], 0.008))

    # The runner of the sliding door, the strip along the side, handles, mirrors, wipers and the back step.
    line = _line([("side", -0.50, 1.297), ("side", -2.35, 1.297)], 0.1)
    add("trim", sweep(line, [(-0.012, -0.01), (0.012, -0.01), (0.012, 0.010), (-0.012, 0.010)], shape.normals(line)))
    for a, b in ((1.33, -1.33), (-2.33, -2.72)):
        line = _line([("side", a, 0.600), ("side", b, 0.600)], 0.08)
        add("trim", sweep(line, [(-0.055, -0.006), (0.055, -0.006), (0.045, 0.016), (-0.045, 0.016)], shape.normals(line)))
    for s in (1.10, 0.74):
        at = on_side(s, 1.165)
        add("trim", block((0.030, 0.045, 0.190), at + [0.010, 0, 0], 0.012))
    _mirror(add)
    for x0, x1 in ((0.74, 0.10), (-0.02, -0.66)):
        line = np.array([on_top(abs(x), 2.12 - 0.26 * x * x - 0.05 * t) * [np.sign(x) or 1, 1, 1] + [0, 0.010, 0] for t, x in zip(np.linspace(0, 1, 12), np.linspace(x0, x1, 12))])
        middle("trim", sweep(line, [(-0.008, -0.008), (0.008, -0.008), (0.003, 0.010), (-0.003, 0.010)], (0, 1, 0.6)))
    middle("trim", block((1.72, 0.055, 0.20), (0, 0.430, -2.985), 0.02))
    middle("alloy", block((1.55, 0.006, 0.15), (0, 0.458, -2.985), 0.002))
    for x in (-0.55, 0.55):
        middle("trim", block((0.05, 0.05, 0.25), (x, 0.40, -2.88), 0.01))
    # Air conditioning and a vent on the roof, and aerials.
    y = on_top(0, -1.0)[1]
    middle("plain", block((0.92, 0.150, 0.98), (0, y + 0.055, -0.95), 0.06))
    middle("trim", block((0.60, 0.012, 0.42), (0, y + 0.132, -0.95), 0.005))
    middle("plain", block((0.40, 0.09, 0.40), (0, on_top(0, -2.1)[1] + 0.03, -2.1), 0.035))
    for x, long in ((0.30, 0.42), (-0.30, 0.30)):
        at = on_top(0.30, 0.25) * [np.sign(x), 1, 1]
        middle("trim", tube(np.array([at + [0, t * long, -0.35 * long * t * t] for t in np.linspace(0, 1, 8)]), 0.004, (0, 0, 1), sides=6), ball((0.06, 0.05, 0.06), at))
    return half, whole, door


def _hoop(at, out, radius, count=28):
    a = np.cross(out, [0, 1, 0])
    a /= np.linalg.norm(a)
    b = np.cross(a, out)
    t = np.arange(count) * 2 * np.pi / count
    return at + radius * (np.cos(t)[:, None] * a + np.sin(t)[:, None] * b)


def _mirror(add):
    """A tall mirror on two arms, in black plastic."""
    x, y, s = 1.175, 1.60, 1.86
    shell = ball([0.250, 0.430, 0.150], (0, 0, 0), power=(0.55, 0.60), detail=(24, 36))
    v = shell.v.copy()
    v[:, 2] -= 0.20 * v[:, 0]
    back, front = cut(Patch(v + [x, y, s], shell.f), v[:, 2] + 0.035 + 0.20 * v[:, 0], on_body=False)
    add("trim", front)
    flat = back.v.copy()
    flat[:, 2] = s - 0.032 - 0.20 * (flat[:, 0] - x)
    n = np.array([-0.20, 0, -1.0])
    add("mirror", Patch(flat, back.f, np.tile(n / np.linalg.norm(n), (len(flat), 1))))
    for up in (-0.10, 0.10):
        near = on_side(1.86, 1.42) if up < 0 else on_side(1.66, 1.68)
        add("trim", tube(np.array([near - [0.01, 0, 0], [x - 0.07, y + up, s + 0.01]]), 0.022, (0, 1, 0), sides=8))


def wheel():
    """The right-hand wheel: a steel one, with holes round a plain cap. Returns (turning parts, still parts)."""
    turning, still = {}, {}
    add = lambda name, *p: turning.setdefault(name, []).extend(p)
    w, rim = 0.1125, 0.215
    side = [(rim - 0.004, w - 0.020), (rim + 0.008, w - 0.006), (rim + 0.030, w + 0.004), (rim + 0.060, w + 0.008), (rim + 0.090, w + 0.004), (WHEEL - 0.022, w - 0.006), (WHEEL - 0.009, w - 0.016), (WHEEL - 0.003, w - 0.030)]
    add("tyre", mesh.lathe(mesh.smooth_line(side, 2), 64), mesh.lathe(mesh.smooth_line([(r, -x) for r, x in side], 2)[::-1], 64))
    edge = w - 0.030
    ribs = []
    for a, b in ((-edge, -0.045), (-0.035, 0.035), (0.045, edge)):
        ribs += [(WHEEL - 0.012, a), (WHEEL - 0.002, a + 0.001), (WHEEL, (a + b) / 2), (WHEEL - 0.002, b - 0.001), (WHEEL - 0.012, b)]
    add("tyre", creased(mesh.lathe(ribs, 72), 30))
    for i in range(60):
        t = i * 2 * np.pi / 60
        for way in (-1, 1):
            x = np.linspace(0.048, edge, 3)
            line = np.stack([way * x, np.cos(t + x * way) * (WHEEL - 0.001), np.sin(t + x * way) * (WHEEL - 0.001)], 1)
            add("groove", ribbon(line, np.c_[np.zeros(3), line[:, 1:] / WHEEL], 0.004, 0.0006))
    face = w - 0.045
    add("steel", creased(mesh.lathe([(0.105, face + 0.022), (0.130, face + 0.006), (0.165, face - 0.004), (0.196, face - 0.020), (0.203, face + 0.004), (rim - 0.006, w - 0.014), (rim + 0.001, w - 0.009), (rim + 0.002, w - 0.014)], 64), 30))
    add("steel", mesh.lathe([(0.0, face + 0.052), (0.048, face + 0.050), (0.060, face + 0.040), (0.064, face + 0.022), (0.106, face + 0.021)], 40))
    for i in range(10):
        t = i * 2 * np.pi / 10
        c, s = np.cos(t), np.sin(t)
        hole = ball((0.010, 0.034, 0.046), (face - 0.001, 0.160 * c, 0.160 * s), detail=(8, 14))
        add("dark", hole)
    for i in range(6):
        t = i * 2 * np.pi / 6 + 0.3
        add("chrome", creased(mesh.lathe([(0.0, face + 0.040), (0.009, face + 0.038), (0.011, face + 0.018)], 6).moved([0, 0.085 * np.cos(t), 0.085 * np.sin(t)]), 30))
    still["disc"] = [creased(mesh.lathe([(0.075, 0.0), (0.14, 0.0), (0.14, -0.03)], 40), 30)]
    still["dark"] = [mesh.lathe([(0.0, -0.045), (rim - 0.01, -0.045)], 32)]
    return turning, still
