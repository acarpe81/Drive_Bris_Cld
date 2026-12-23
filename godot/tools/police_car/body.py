"""Cuts the solid from shape.py into panels, glass, lamps and grille, and adds what sits in them."""
import numpy as np

import mesh
import shape
from mesh import Patch, block, cut, edges, inside, join, outline, ribbon, smooth_line, sweep, tube, walls
from shape import ARCH_FRONT, ARCH_REAR, AXLE, WHEEL, solid, step


def _search(at, near, far):
    """The place between `near` (outside the car) and `far` (inside) where the surface is."""
    for _ in range(4):  # looks closer each time
        t = np.linspace(near, far, 300)
        first = max(1, int(np.argmax(solid(*np.broadcast_arrays(*at(t))) < 0)))
        near, far = t[first - 1], t[first]
    return np.array([float(c) for c in at(far)])


def on_nose(x, y):
    return _search(lambda s: (x, y, s), 2.5, 1.3)


def on_tail(x, y):
    return _search(lambda s: (x, y, s), -2.6, -1.3)


def on_side(s, y):
    return _search(lambda x: (x, y, s), 1.1, 0.1)


def on_top(x, s):
    return _search(lambda y: (x, y, s), 1.8, 0.7)


PLACE = {"nose": on_nose, "tail": on_tail, "side": on_side, "top": on_top}


def points(*places):
    return np.array([PLACE[kind](a, b) for kind, a, b in places])


# Seen from the front corner of the car, and from the rear corner.
corner_front = lambda v: v[:, 0] - v[:, 2]
corner_rear = lambda v: v[:, 0] + v[:, 2]

# --- Outlines, taken by eye from photographs of the real car --------------------------------------
WINDOWS = [(0.775, 1.115), (0.20, 1.146), (-0.37, 1.170), (-0.90, 1.205), (-1.28, 1.243), (-1.68, 1.302), (-1.785, 1.340), (-1.800, 1.385), (-1.760, 1.462), (-1.68, 1.520), (-1.55, 1.549), (-1.13, 1.573), (-0.70, 1.580), (-0.36, 1.576), (-0.12, 1.556), (0.10, 1.486), (0.42, 1.322), (0.68, 1.168)]
PANES = [
    [(1.0, 1.0), (1.0, 1.7), (-0.405, 1.7), (-0.312, 1.0)],
    [(-0.520, 1.7), (-0.455, 1.0), (-1.135, 1.0), (-1.080, 1.7)],
    [(-1.155, 1.7), (-1.345, 1.0), (-2.0, 1.0), (-2.0, 1.7)],
]
WINDSCREEN = [(-0.10, 1.02), (0.30, 1.000), (0.55, 0.890), (0.745, 0.690), (0.700, 0.545), (0.622, 0.330), (0.575, 0.190), (0.30, 0.262), (-0.10, 0.292)]
BONNET = [(-0.1, 1.045), (0.30, 1.025), (0.56, 0.930), (0.775, 0.765), (0.815, 0.90), (0.822, 1.20), (0.806, 1.50), (0.772, 1.78), (0.715, 1.98), (0.62, 2.10), (0.50, 2.20), (0.48, 2.40), (-0.1, 2.40)]
ROOF = [(-0.1, 0.262), (0.30, 0.232), (0.545, 0.165), (0.572, 0.02), (0.578, -0.60), (0.572, -1.20), (0.555, -1.70), (0.548, -1.86), (-0.1, -1.86)]
REAR_GLASS = [(-0.1, 1.176), (0.55, 1.178), (0.655, 1.196), (0.672, 1.215), (0.640, 1.310), (0.575, 1.475), (0.560, 1.60), (-0.1, 1.60)]
GRILLE = [(-0.1, 0.893), (0.25, 0.890), (0.470, 0.880), (0.484, 0.850), (0.478, 0.745), (0.447, 0.662), (0.405, 0.628), (0.22, 0.605), (-0.1, 0.602)]
INTAKE = [(-0.1, 0.500), (0.330, 0.500), (0.475, 0.372), (0.468, 0.345), (0.40, 0.338), (-0.1, 0.338)]
VENT = [(0.712, 0.672), (0.812, 0.668), (0.850, 0.560), (0.842, 0.430), (0.708, 0.432), (0.662, 0.540)]
FOG = [(0.60, 0.322), (0.78, 0.330), (0.76, 0.300), (0.62, 0.297)]


def outlines():
    """Lamps wrap round the corners, so they are outlined as seen from there."""
    f = lambda *p: np.c_[corner_front(q := points(*p)), q[:, 1]]
    r = lambda *p: np.c_[corner_rear(q := points(*p)), q[:, 1]]
    made = {}
    made["lamp"] = f(("nose", 0.492, 0.835), ("nose", 0.500, 0.868), ("nose", 0.62, 0.893), ("nose", 0.74, 0.920), ("side", 1.93, 0.944), ("side", 1.845, 0.956), ("side", 1.868, 0.915), ("side", 1.915, 0.855), ("side", 1.965, 0.812), ("nose", 0.78, 0.790), ("nose", 0.67, 0.782), ("nose", 0.58, 0.790))
    # The white light: an arm from the grille to a cross-piece at the outer end.
    made["arm"] = f(("nose", 0.490, 0.843), ("nose", 0.490, 0.862), ("nose", 0.66, 0.882), ("nose", 0.86, 0.896), ("nose", 0.86, 0.868), ("nose", 0.66, 0.860))
    made["head"] = f(("nose", 0.826, 0.934), ("side", 1.905, 0.950), ("side", 1.895, 0.930), ("side", 1.935, 0.875), ("side", 1.975, 0.815), ("nose", 0.866, 0.806), ("nose", 0.862, 0.850), ("nose", 0.842, 0.895))
    made["tail"] = r(("tail", 0.572, 1.500), ("tail", 0.622, 1.500), ("tail", 0.678, 1.400), ("tail", 0.735, 1.300), ("side", -2.160, 1.215), ("side", -2.120, 1.120), ("side", -2.045, 0.945), ("side", -2.16, 0.930), ("tail", 0.70, 0.926), ("tail", 0.52, 0.932), ("tail", 0.350, 0.948), ("tail", 0.345, 0.956), ("tail", 0.42, 0.985), ("tail", 0.60, 1.004), ("tail", 0.690, 1.010), ("tail", 0.718, 1.040), ("tail", 0.722, 1.110), ("tail", 0.700, 1.185), ("tail", 0.660, 1.290), ("tail", 0.618, 1.390))
    made["glow"] = r(("tail", 0.590, 1.485), ("tail", 0.608, 1.485), ("tail", 0.665, 1.380), ("tail", 0.720, 1.280), ("tail", 0.768, 1.180), ("tail", 0.785, 1.090), ("side", -2.14, 1.040), ("side", -2.14, 1.018), ("tail", 0.768, 1.052), ("tail", 0.745, 1.100), ("tail", 0.733, 1.180), ("tail", 0.688, 1.290), ("tail", 0.638, 1.390))
    made["low"] = r(("tail", 0.40, 0.962), ("tail", 0.43, 0.976), ("tail", 0.62, 0.990), ("tail", 0.78, 0.992), ("side", -2.11, 0.988), ("side", -2.085, 0.958), ("tail", 0.78, 0.948), ("tail", 0.62, 0.948), ("tail", 0.50, 0.954))
    made["reflector"] = r(("tail", 0.47, 0.613), ("tail", 0.62, 0.616), ("tail", 0.80, 0.622), ("side", -2.17, 0.628), ("tail", 0.80, 0.597), ("tail", 0.62, 0.589), ("tail", 0.52, 0.592))
    soften = lambda p: smooth_line(mesh.resample(p, 0.028, closed=True), 2, closed=True)
    return {name: soften(p) for name, p in made.items()}


def lamp_edge(name, gap=0.02):
    """Points on the body along the edge of a lamp."""
    ahead = -1 if name in ("lamp", "arm", "head") else 1
    found = []
    for m, y in mesh.resample(np.array(outline(outlines()[name], 0.002).exterior.coords), gap):
        x = np.linspace(1.1, 0.1, 1500)
        s = (x - m) if ahead < 0 else (m - x)
        first = np.argmax(solid(x, np.full_like(x, y), s) < 0)
        found.append((x[first], y, s[first]))
    return np.array(found)


# Joints between panels: lines on the body, 0 to 1 for how wide.
SEAMS = [
    [("side", 0.760, 1.108), ("side", 0.800, 1.05), ("side", 0.822, 0.98), ("side", 0.836, 0.86), ("side", 0.838, 0.72), ("side", 0.828, 0.56), ("side", 0.806, 0.43), ("side", 0.785, 0.335)],
    [("side", -0.383, 1.165), ("side", -0.340, 1.08), ("side", -0.307, 0.99), ("side", -0.283, 0.80), ("side", -0.264, 0.62), ("side", -0.258, 0.45), ("side", -0.260, 0.335)],
    [("side", -1.262, 1.236), ("side", -1.300, 1.19), ("side", -1.324, 1.12), ("side", -1.332, 1.02), ("side", -1.322, 0.90), ("side", -1.290, 0.80), ("side", -1.215, 0.725), ("side", -1.120, 0.665), ("side", -1.055, 0.60), ("side", -1.010, 0.50), ("side", -0.985, 0.42), ("side", -0.965, 0.335)],
    [("side", 0.785, 0.335), ("side", 0.40, 0.333), ("side", -0.26, 0.332), ("side", -0.965, 0.335)],
    [("side", 1.866, 0.915), ("side", 1.790, 0.866), ("side", 1.700, 0.838), ("side", 1.665, 0.845)],
    [("side", -2.06, 0.935), ("side", -2.055, 0.86), ("side", -2.03, 0.78), ("side", -1.985, 0.725), ("side", -1.90, 0.688), ("side", -1.838, 0.672)],
    [("tail", 0.712, 0.925), ("tail", 0.715, 0.82), ("tail", 0.700, 0.725), ("tail", 0.660, 0.690), ("tail", 0.55, 0.684), ("tail", 0.30, 0.682), ("tail", 0.0, 0.682)],
    [("tail", 0.728, 1.045), ("tail", 0.700, 1.0)],
]


def _line(places, gap=0.012):
    p = smooth_line(points(*places), 3)
    p = mesh.resample(p, gap)
    return shape.settle(p, 4)


def _on(patch, value, side):
    """Cuts by an outline, only on one side of the car."""
    return cut(patch, np.maximum(value, side))


def build(h=0.012):
    """Returns {material: [patches]} for the right half, which is mirrored, and for whole-width parts."""
    half, whole = {}, {}
    add = lambda name, *p: half.setdefault(name, []).extend(p)
    middle = lambda name, *p: whole.setdefault(name, []).extend(p)
    shapes = outlines()
    p = mesh.body_mesh(h)

    # Wheel arches, each with a thick lip and a dark lining.
    for front in (1, -1):
        radius = ARCH_FRONT if front > 0 else ARCH_REAR
        gone = np.maximum(np.hypot(p.v[:, 2] - front * AXLE, p.v[:, 1] - WHEEL) - radius, 0.55 - p.v[:, 0])
        _, p = cut(p, gone)
        rim = np.hypot(p.v[:, 2] - front * AXLE, p.v[:, 1] - WHEEL) < radius + 0.004
        rim &= p.v[:, 0] > 0.6
        for chain in edges(p):
            line = [i for i in chain if rim[i]]
            if len(line) > 40:
                e = p.v[line]
                add("trim", _strip(e, e + [-0.045, 0, 0]))
        t = np.linspace(-0.16, np.pi + 0.16, 40)
        arc = np.stack([np.zeros(40), WHEEL + np.sin(t) * (radius + 0.012), front * AXLE + np.cos(t) * (radius + 0.012)], 1)
        add("dark", _strip(arc + [0.90, 0, 0], arc + [0.46, 0, 0]), _disc(arc + [0.46, 0, 0], (0.46, WHEEL, front * AXLE)))

    # Side windows: panes set in gloss black, with a bright strip round them all.
    area = outline(WINDOWS, 0.012)
    windows, p = _on(p, inside(area, p.v[:, 2], p.v[:, 1]), 0.35 - p.v[:, 0])
    frame = windows
    hole = area.buffer(-0.021)
    for pane in PANES:
        glass_area = outline(hole.intersection(outline(pane)).exterior.coords[:-1], 0.022)
        glass, frame = cut(frame, inside(glass_area, frame.v[:, 2], frame.v[:, 1]))
        add("glass" if pane is PANES[0] else "privacy", glass.pushed(-0.006))
        add("gloss", walls(glass, -0.03 * glass.n))
    add("pillar", frame.pushed(-0.003))
    edge = mesh.resample(np.array(area.exterior.coords)[:-1], 0.015, closed=True)
    edge = shape.settle(np.array([on_side(s, y) for s, y in edge]), 2)
    add("chrome", sweep(edge, [(-0.007, -0.004), (0.007, -0.004), (0.006, 0.004), (-0.006, 0.004)], shape.normals(edge), closed=True))

    # Windscreen, with the black band printed round its edge, and the wiper well below it.
    top = p.n[:, 1]
    screen, p = _on(p, inside(outline(WINDSCREEN, 0.05), p.v[:, 0], p.v[:, 2]), np.maximum(0.25 - top, -p.v[:, 2]))
    area = outline(WINDSCREEN, 0.05)
    clear = area.buffer(-0.034).union(outline([(-0.1, 0.5), (0.3, 0.5), (0.3, 0.9), (-0.1, 0.9)]))
    clear = clear.difference(outline([(-0.2, 1.1), (0.9, 1.1), (0.9, 0.655), (0.72, 0.662), (0.53, 0.842), (0.30, 0.945), (-0.2, 0.965)]))
    clear = clear.difference(outline([(-0.2, 0.2), (0.115, 0.2), (0.10, 0.385), (0.07, 0.415), (-0.2, 0.415)], 0.02))
    glass, band = cut(screen, inside(clear, screen.v[:, 0], screen.v[:, 2]))
    add("glass", glass.pushed(-0.002))
    add("gloss", band.pushed(-0.002))

    # Back window.
    area = outline(REAR_GLASS, 0.02)
    back = np.maximum(p.v[:, 2] + 1.75, 0.02 - np.abs(p.n[:, 2]))
    rear, p = _on(p, inside(area, p.v[:, 0], p.v[:, 1]), np.maximum(back, np.where(p.n[:, 2] < 0, -1, 1) * 0.5))
    lip, rear = cut(rear, np.maximum(1.50 - rear.v[:, 1], rear.v[:, 2] + 1.962 - 0.10 * rear.v[:, 0] ** 2))
    add("paint_side", lip)
    glass, band = cut(rear, inside(area.buffer(-0.038), rear.v[:, 0], rear.v[:, 1]))
    add("privacy", glass.pushed(-0.004))
    add("gloss", band.pushed(-0.003))

    # Headlamps: a clear cover over a black bowl.
    front = lambda: 1.70 - p.v[:, 2]
    lamp, p = _on(p, inside(outline(shapes["lamp"], 0.012), corner_front(p.v), p.v[:, 1]), front())
    add("lens", lamp.pushed(-0.002))
    add("gloss", walls(lamp, -0.055 * lamp.n))
    bowl = lamp.pushed(-0.055)
    add("bowl", bowl)
    arm = outline(shapes["arm"], 0.004).union(outline(shapes["head"], 0.012))
    strip, _ = cut(lamp, inside(arm, corner_front(lamp.v), lamp.v[:, 1]))
    add("drl", strip.pushed(-0.014))
    add("bowl", walls(strip.pushed(-0.014), -0.035 * strip.n))
    for x, y, size, name in ((0.62, 0.822, 0.024, "beam"), (0.71, 0.824, 0.024, "beam"), (0.665, 0.902, 0.013, "projector"), (0.725, 0.910, 0.013, "projector")):
        at = on_nose(x, y)
        out = shape.normals(at[None])[0] * [0.45, 0.2, 1]
        out /= np.linalg.norm(out)
        add(name, mesh.ball([size * 1.9] * 3, at - out * 0.046))
        hoop = _hoop(at - out * 0.040, out, size * 1.12)
        add("chrome", tube(hoop, 0.0035, out, closed=True, sides=6))
        add("bowl", tube(hoop, 0.010, out, closed=True, sides=6).moved(-out * 0.009))

    # Grille: upright bars behind a bright frame.
    area = outline(GRILLE, 0.03)
    grille, p = _on(p, inside(area, p.v[:, 0], p.v[:, 1]), front())
    add("gloss", walls(grille, np.tile([0, 0, -0.07], (len(grille.v), 1)), skip=grille.v[:, 0] < 0.002))
    add("dark", grille.moved([0, 0, -0.065]))
    edge = np.array(area.exterior.coords)[:-1]
    edge = mesh.resample(edge, 0.012, closed=True)
    start = np.argmin(np.where(edge[:, 1] > 0.75, edge[:, 0], 9))
    edge = np.roll(edge, -start, 0)
    keep = edge[:, 0] >= 0
    edge = edge[keep]
    line = shape.settle(np.array([on_nose(x, y) for x, y in edge]), 2)
    if line[0, 1] < line[-1, 1]:
        line = line[::-1]
    line[0, 0] = line[-1, 0] = 0
    fat = 0.0095 + 0.006 * (1 - step(0.62, 0.70, line[:, 1]))
    add("chrome", _band(line, shape.normals(line), fat))
    for i in range(16):
        x = 0.0155 + i * 0.031
        ys = [y for y in np.arange(0.58, 0.91, 0.002) if inside(area, np.array([x]), np.array([y]))[0] < -0.006]
        if len(ys) < 20:
            continue
        bar = np.array([on_nose(x, y) for y in np.linspace(ys[0], ys[-1], 14)])
        add("grille", sweep(bar, [(-0.0075, -0.040), (0.0075, -0.040), (0.0075, -0.017), (0.0035, -0.011), (-0.0035, -0.011), (-0.0075, -0.017)], (0, 0, 1)))
        add("chrome", tube(bar[:2] + [0, 0.004, -0.0095], 0.0042, (0, 0, 1), sides=5))
    # The slanting bar and its round badge, left plain.
    bar = np.array([on_nose(abs(x), 0.752 + 0.272 * x) * [np.sign(x) or 1, 1, 1] for x in np.linspace(-0.40, 0.40, 26)])
    middle("chrome", sweep(bar, [(-0.008, -0.010), (0.008, -0.010), (0.007, 0.003), (-0.007, 0.003)], (0, 0, 1)))
    at = on_nose(0, 0.752)
    middle("chrome", _badge(at, 0.066, 0.052))
    middle("gloss", _badge(at + [0, 0, -0.004], 0.054, 0.0))

    # Lower intake, side vents and the small lamps under them.
    area = outline(INTAKE, 0.015)
    intake, p = _on(p, inside(area, p.v[:, 0], p.v[:, 1]), front())
    add("gloss", walls(intake, np.tile([0, 0, -0.08], (len(intake.v), 1)), skip=intake.v[:, 0] < 0.002))
    add("dark", intake.moved([0, 0, -0.075]))
    for y in (0.368, 0.400, 0.432, 0.464):
        xs = [x for x in np.arange(0, 0.5, 0.004) if inside(area, np.array([x]), np.array([y]))[0] < -0.004]
        slat = np.array([on_nose(x, y) for x in np.linspace(0, xs[-1], 12)])
        add("grille", sweep(slat, [(-0.006, -0.050), (0.006, -0.050), (0.006, -0.018), (-0.006, -0.018)], (0, 0, 1)))
    vent_area = outline(VENT, 0.018)
    vent, p = _on(p, inside(vent_area, p.v[:, 0], p.v[:, 1]), front())
    into = np.array([-0.25, 0, -1]) * 0.05
    add("gloss", walls(vent, np.tile(into, (len(vent.v), 1))))
    add("dark", vent.moved(into))
    for y in np.arange(0.453, 0.665, 0.026):
        xs = [x for x in np.arange(0.6, 0.86, 0.003) if inside(vent_area, np.array([x]), np.array([y]))[0] < -0.004]
        if abs(y - 0.557) > 0.014 and len(xs) > 6:
            slat = np.array([on_nose(x, y) for x in np.linspace(xs[0], xs[-1], 9)])
            add("grille", sweep(slat, [(-0.004, -0.035), (0.004, -0.035), (0.004, -0.010), (-0.004, -0.010)], shape.normals(slat)))
    blade = np.array([on_nose(x, 0.566 - 0.10 * (0.82 - x)) for x in np.linspace(0.580, 0.836, 16)])
    add("chrome", sweep(blade, [(-0.010, -0.010), (0.010, -0.010), (0.009, 0.006), (-0.007, 0.006)], shape.normals(blade)))
    fog, p = _on(p, inside(outline(FOG, 0.006), p.v[:, 0], p.v[:, 1]), front())
    add("projector", fog.pushed(-0.006))

    # Tail lamps: a red cover with brighter light guides under it.
    back = lambda: p.v[:, 2] + 1.80
    lamp, p = _on(p, inside(outline(shapes["tail"], 0.003), corner_rear(p.v), p.v[:, 1]), back())
    add("gloss", walls(lamp, -0.02 * lamp.n))
    guide = outline(shapes["glow"], 0.002)
    low = outline(shapes["low"], 0.006)
    seen = corner_rear(lamp.v)
    d = inside(guide, seen, lamp.v[:, 1])
    glow, rest = cut(lamp, d)
    add("tail", glow.pushed(0.0015))
    d = inside(low, corner_rear(rest.v), rest.v[:, 1])
    stop, rest = cut(rest, d)
    add("brake", stop.pushed(0.0005))
    add("red", rest.pushed(0.001))
    split = np.array([on_tail(x, 1.004) for x in (0.735, 0.76, 0.785, 0.81)] + [on_side(s, 1.004) for s in (-2.14, -2.115, -2.09, -2.07)])
    add("chrome", ribbon(split, shape.normals(split), 0.008, 0.002))
    reflector, p = _on(p, inside(outline(shapes["reflector"], 0.005), corner_rear(p.v), p.v[:, 1]), back())
    add("red", reflector.pushed(-0.002))

    # Dark lower edge all round, and the floor.
    edge = 0.292 + 0.028 * step(1.7, 2.2, p.v[:, 2]) * 0 + 0.055 * step(1.95, 2.3, -p.v[:, 2])
    under, p = cut(p, p.v[:, 1] - edge)
    add("trim", under)

    # Bonnet and roof are painted from above, and everything else from the side.
    up = np.maximum(0.3 - p.n[:, 1], 0.5 - p.v[:, 2])
    hood, p = _on(p, inside(outline(BONNET, 0.02), p.v[:, 0], p.v[:, 2]), up)
    up = np.maximum(0.6 - p.n[:, 1], 1.45 - p.v[:, 1])
    top, p = _on(p, inside(outline(ROOF, 0.01), p.v[:, 0], p.v[:, 2]), up)
    add("paint_top", hood, top)
    add("paint_side", p)

    # Joints between the panels.
    lines = [_line(places) for places in SEAMS]
    rim = mesh.resample(smooth_line([(0.785, 0.775), *BONNET[4:11]], 2), 0.012)
    lines.append(shape.settle(np.array([on_top(x, s) for x, s in rim]), 2))
    x = np.linspace(0.0, 0.478, 40)
    lines.append(shape.settle(np.array([on_nose(a, 0.916 - 0.012 * (a / 0.48) ** 4) for a in x]), 2))
    for line in lines:
        n = shape.normals(line)
        add("seam", ribbon(line, n, 0.0055, 0.0007))
        # A thin bright edge beside each joint, where the metal folds in and catches the sky.
        shift = np.cross(np.gradient(line, axis=0), n)
        shift /= np.maximum(np.linalg.norm(shift, axis=1, keepdims=True), 1e-9)
        for side in (-1, 1):
            q = ribbon(line + shift * side * 0.0038, n, 0.0022, 0.0006)
            q.n = _unit(q.n - np.repeat(shift, 2, 0) * side * 0.8)
            add("fold", q)

    # Handles, mirrors, rails, spoiler lamp, wipers and aerial.
    for s, y in ((-0.100, 0.992), (-1.105, 1.028)):
        at = on_side(s, y)
        grip = np.array([on_side(s + d, y + 0.004 * np.cos(d * 9)) for d in np.linspace(-0.118, 0.118, 15)])
        out = 0.008 + 0.020 * np.sqrt(np.clip(1 - (np.linspace(-1, 1, 15)) ** 4, 0, 1))
        add("paint_plain", _bar(grip, shape.normals(grip), out, 0.0155))
        cup = mesh.outline([(s - 0.075, y - 0.035), (s + 0.075, y - 0.035), (s + 0.075, y + 0.032), (s - 0.075, y + 0.032)], 0.03)
        spot, _ = _on(p, inside(cup, p.v[:, 2], p.v[:, 1]), 0.5 - p.v[:, 0])
        add("shade", spot.pushed(0.0009))
    _mirror(add)
    rail = np.array([on_top(0.602, s) for s in np.linspace(0.02, -1.80, 44)])
    lift = 0.026 * step(0.02, -0.12, rail[:, 2]) * step(-1.80, -1.62, rail[:, 2])
    rail[:, 1] += lift - 0.004
    add("rail", sweep(rail, [(-0.014, -0.022), (0.014, -0.022), (0.013, 0.008), (0.007, 0.014), (-0.007, 0.014), (-0.013, 0.008)], (0, 1, 0)))
    x = np.linspace(-0.235, 0.235, 25)
    stop = np.array([[a, 1.571 - 0.028 * (a / 0.6) ** 2, -2.004 + 0.10 * a * a] for a in x])
    middle("stop", sweep(stop, [(-0.007, -0.01), (0.007, -0.01), (0.006, 0.004), (-0.006, 0.004)], (0, 0, -1)))
    middle("gloss", sweep(stop * [1.18, 1, 1] + [0, 0, 0.001], [(-0.012, -0.01), (0.012, -0.01), (0.011, 0.002), (-0.011, 0.002)], (0, 0, -1)))
    _wipers(middle)
    fin = np.array([[0, on_top(0, s)[1] - 0.004, s] for s in np.linspace(-1.52, -1.70, 14)])
    t = np.linspace(0, 1, 14)
    middle("paint_plain", mesh.creased(_fin(fin, 0.052 * np.sqrt(np.clip(t * 1.15, 0, 1)) * (1 - 0.35 * step(0.85, 1, t)), 0.030 * np.sqrt(np.clip(np.sin(np.pi * (t * 0.9 + 0.08)), 0, 1))), 50))
    return half, whole


def _unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-9)


def _strip(a, b):
    k = len(a)
    v = np.concatenate([a, b])
    i = np.arange(k - 1)
    f = np.concatenate([np.stack([i, i + 1, i + k], 1), np.stack([i + 1, i + k + 1, i + k], 1)])
    p = Patch(v, f)
    middle = v.mean(0)
    # Faces the wheel.
    return p if ((v[f[:, 0]] - middle)[:, 1:] * p.n[f[:, 0]][:, 1:]).sum() < 0 else p.reversed()


def _disc(line, centre):
    v = np.concatenate([line, [centre]])
    i = np.arange(len(line) - 1)
    p = Patch(v, np.stack([i, i + 1, np.full(len(i), len(line))], 1))
    return p if p.n[0, 0] > 0 else p.reversed()


def _hoop(at, out, radius, count=28):
    a = np.cross(out, [0, 1, 0])
    a /= np.linalg.norm(a)
    b = np.cross(a, out)
    t = np.arange(count) * 2 * np.pi / count
    return at + radius * (np.cos(t)[:, None] * a + np.sin(t)[:, None] * b)


def _band(line, normal, half_width):
    """A bright moulding whose width changes along it."""
    ahead = _unit(np.gradient(line, axis=0))
    side = np.cross(ahead, normal)
    w = half_width[:, None]
    profile = [(-1, -0.012), (-1, 0.003), (-0.6, 0.0075), (0.6, 0.0075), (1, 0.003), (1, -0.012)]
    v = np.stack([line + side * w * a + normal * o for a, o in profile], 1)
    k = len(profile)
    f = []
    for i in range(len(line) - 1):
        for j in range(k):
            a, b, c, d = i * k + j, i * k + (j + 1) % k, (i + 1) * k + j, (i + 1) * k + (j + 1) % k
            f += [(a, b, c), (b, d, c)]
    return mesh.creased(mesh.outward(Patch(v.reshape(-1, 3), f)), 40)


def _bar(line, normal, out, half_height):
    """A door handle: a rounded bar standing off the door."""
    k = 12
    t = np.arange(k) * 2 * np.pi / k
    up = _unit(np.cross(_unit(np.gradient(line, axis=0)), normal))
    ends = np.sqrt(np.clip(1 - np.linspace(-1, 1, len(line)) ** 8, 0.02, 1))[:, None]
    v = np.stack([line + normal * (out[:, None] + 0.008 * np.sin(a) * ends) + up * half_height * np.cos(a) * ends for a in t], 1)
    f = []
    for i in range(len(line) - 1):
        for j in range(k):
            a, b, c, d = i * k + j, i * k + (j + 1) % k, (i + 1) * k + j, (i + 1) * k + (j + 1) % k
            f += [(a, b, c), (b, d, c)]
    for j in range(1, k - 1):
        f += [(0, j + 1, j), ((len(line) - 1) * k, (len(line) - 1) * k + j, (len(line) - 1) * k + j + 1)]
    return mesh.outward(Patch(v.reshape(-1, 3), f))


def _badge(at, radius, hole):
    t = np.linspace(0, np.pi, 7)
    if hole:
        middle, thick = (radius + hole) / 2, (radius - hole) / 2
        line = _hoop(at + [0, 0, 0.004], np.array([0, 0, 1.0]), middle, 48)
        return tube(line, thick, (0, 0, 1), closed=True, sides=8, flat=0.9)
    rim = _hoop(at + [0, 0, 0.006], np.array([0, 0, 1.0]), radius, 40)
    v = np.concatenate([rim, [at + [0, 0, 0.009]]])
    i = np.arange(40)
    p = Patch(v, np.stack([i, (i + 1) % 40, np.full(40, 40)], 1))
    return p if p.n[-1, 2] > 0 else p.reversed()


def _mirror(add):
    """Door mirror: painted shell, black foot, silvered glass and an indicator."""
    x, y, s = 0.985, 1.175, 0.560
    shell = mesh.ball([0.235, 0.165, 0.135], (x, y, s), power=(0.62, 0.66), detail=(28, 44))
    v = shell.v - [x, y, s]
    v[:, 1] *= 1 + 0.35 * v[:, 0]  # taller at the outside
    v[:, 1] += 0.03 * v[:, 0]
    v[:, 2] -= 0.22 * v[:, 0]  # swept back
    shell = Patch(v + [x, y, s], shell.f)
    back, front = cut(shell, shell.v[:, 2] - (s - 0.045 - 0.22 * (shell.v[:, 0] - x)), on_body=False)
    low, front = cut(front, front.v[:, 1] - (y - 0.052), on_body=False)
    add("paint_plain", front)
    add("trim", low, walls(front, np.tile([0, 0, 0.0], (len(front.v), 1))))
    flat = back.v.copy()
    flat[:, 2] = s - 0.040 - 0.22 * (flat[:, 0] - x)
    add("mirror", Patch(flat, back.f, np.tile(_unit(np.array([[-0.22, 0, -1.0]])), (len(flat), 1))))
    foot = np.array([[0.875, 1.085, 0.590], [0.905, 1.098, 0.585], [0.940, 1.115, 0.575], [0.965, 1.130, 0.565]])
    add("trim", sweep(foot, [(-0.045, -0.018), (0.045, -0.018), (0.040, 0.018), (-0.040, 0.018)], (0, 1, 0)))
    line = np.array([[x - 0.02 + d, y - 0.030, 0] for d in np.linspace(0, 0.118, 12)])
    for q in line:
        near = front.v[np.argmin(np.abs(front.v[:, 0] - q[0]) + np.abs(front.v[:, 1] - q[1]) * 2 - front.v[:, 2] * 0.5)]
        q[2] = near[2]
    add("projector", tube(line, 0.0055, (0, 1, 0), sides=6))


def _wipers(add):
    for start, end in (((0.62, 0.84), (0.02, 0.925)), ((-0.10, 0.955), (-0.60, 0.78))):
        line = []
        for t in np.linspace(0, 1, 16):
            x, s = np.array(start) * (1 - t) + np.array(end) * t
            q = on_top(abs(x), s - 0.03 * np.sin(np.pi * t))
            line.append([x, q[1] + 0.008, q[2]])
        add("trim", sweep(line, [(-0.007, -0.006), (0.007, -0.006), (0.003, 0.009), (-0.003, 0.009)], (0, 1, 0)))
        arm = np.array([line[7], [line[7][0] * 0.5 + start[0] * 0.5, line[7][1] - 0.004, line[7][2] + 0.03], [start[0], on_top(abs(start[0]), start[1] + 0.035)[1] + 0.012, start[1] + 0.035]])
        add("trim", tube(arm, 0.007, (0, 1, 0), sides=6))
    # The back window's wiper.
    line = np.array([on_tail(abs(x), 1.205 + 0.05 * (x + 0.1)) * [np.sign(x) or 1, 1, 1] for x in np.linspace(-0.06, 0.34, 12)])
    add("trim", sweep(line + [0, 0, -0.008], [(-0.008, -0.008), (0.008, -0.008), (0.004, 0.008), (-0.004, 0.008)], (0, 0.5, -1)))
    add("trim", mesh.ball([0.055, 0.045, 0.045], on_tail(0.06, 1.198) * [-1, 1, 1] + [0, 0, -0.01]))


def _fin(line, high, wide):
    k = 9
    t = np.linspace(0, np.pi, k)
    v = np.stack([line + np.stack([wide * np.cos(a) * (1 - 0.55 * np.sin(a)), high * np.sin(a), 0 * high], 1) for a in t], 1)
    f = []
    for i in range(len(line) - 1):
        for j in range(k - 1):
            a, b, c, d = i * k + j, i * k + j + 1, (i + 1) * k + j, (i + 1) * k + j + 1
            f += [(a, b, c), (b, d, c)]
    for j in range(1, k - 1):
        f.append(((len(line) - 1) * k, (len(line) - 1) * k + j, (len(line) - 1) * k + j + 1))
    p = Patch(v.reshape(-1, 3), f)
    return p if p.n[k * 7 + 4, 1] > 0 else p.reversed()
