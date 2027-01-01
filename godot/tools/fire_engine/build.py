"""Makes the fire engine: res://fire_engine/engine.glb and markings.png. See the README for what it needs.

  python3 godot/tools/fire_engine/build.py
"""
import importlib.util
import os
import sys

import numpy as np
import pyfqmr
import shapely

HERE = os.path.dirname(os.path.abspath(__file__))
POLICE = os.path.join(HERE, "../police_car")
sys.path[:0] = [HERE, POLICE]
OUT = os.path.normpath(os.path.join(HERE, "../../fire_engine"))

import markings
import mesh
import officer
import parts
import plan
import skin
from mesh import Patch, ball, block, creased, join, lathe, outline, prism, tube
from plan import AXLES, BODY, CAB, HALF, LOCKERS, TRACK, WHEEL

# The police car's build has the writer of models and the shading of hollows.
spec = importlib.util.spec_from_file_location("police_build", os.path.join(POLICE, "build.py"))
police = importlib.util.module_from_spec(spec)
spec.loader.exec_module(police)

police.LOOKS.update({
    "body": ([0.38, 0.010, 0.008], 0.26, 0.0), "plain": ([0.38, 0.010, 0.008], 0.26, 0.0), "white": ([0.62, 0.63, 0.63], 0.35, 0.0),
    "shutter": ([0.46, 0.475, 0.49], 0.45, 0.35), "tread": ([0.30, 0.31, 0.32], 0.45, 0.8), "steel": ([0.36, 0.37, 0.38], 0.40, 0.7),
    "rim": ([0.55, 0.56, 0.57], 0.38, 0.4), "hose": ([0.45, 0.06, 0.03], 0.7, 0.0), "helmet": ([0.62, 0.50, 0.02], 0.25, 0.0),
    "uniform": ([0.115, 0.075, 0.032], 0.92, 0.0), "vest": ([0.115, 0.075, 0.032], 0.92, 0.0), "glass": ([0.012, 0.016, 0.017], 0.03, 0.0, 0.50),
    "panel": ([0.030, 0.031, 0.033], 0.55, 0.0), "hivis": ([0.62, 0.66, 0.02], 0.45, 0.0), "hub": ([0.30, 0.018, 0.014], 0.45, 0.0), "adblue": ([0.01, 0.10, 0.32], 0.5, 0.0),
    "amber": ([0.45, 0.16, 0.01], 0.1, 0.0), "wood": ([0.30, 0.31, 0.32], 0.5, 0.6),
})
RIGHT, LEFT = 1, -1
FLIP = np.array([-1, 1, 1])
made = {}


def add(name, *patches):
    made.setdefault({"stop": "brake", "clear_top": "clear", "paint_plain": "plain"}.get(name, name), []).extend(patches)


def both(name, *patches):
    """On the right, and its mirror image on the left. Lamps on the two sides flash in turn."""
    for p in patches:
        p.f = p.f[(np.abs(p.v[p.f][:, :, 0]) > 0.003).any(1)]  # nothing stands on the line where the halves meet
        turns = name in police.TAKE_TURNS
        add(name + "_1" if turns else name, p)
        add(name + "_0" if turns else name, p.mirrored())


def painted(sheet, area, place):
    p = sheet.panel(area)
    p.uv = place(p.flat)
    both("body", p)


# --- The cab ---------------------------------------------------------------------------------------
def within(area, by):
    """An outline made smaller by some metres, but not where it was cut at the middle of the front."""
    end = CAB.end
    whole = shapely.union(area, shapely.transform(area, lambda p: np.c_[2 * end - p[:, 0], p[:, 1]])) if area.bounds[2] > end - 1e-6 else area
    return whole.buffer(-by).intersection(shapely.box(0, 0, end, 4))


def opening(sheet, area, deep, glass="glass", border=0.035):
    """A window: a black rubber border, set-back glass."""
    both("trim", sheet.panel(area.difference(within(area, border)), 0.002), sheet.edge(within(area, border), deep))
    both(glass, sheet.panel(within(area, border - 0.004), -deep))


def joint(sheet, area, width=0.012):
    both("seam", sheet.panel(within(area, -width / 2).difference(within(area, width / 2)), 0.0012))


def nose(points, radius=0.0):
    """An outline on the front, given as (metres from the middle along the skin, y). The right half."""
    return outline([(CAB.end - t, y) for t, y in points], radius).intersection(shapely.box(0, 0, CAB.end, 4))


def mesh_grille(area, wide=0.074, tall=0.038, bar=0.008):
    """Honeycomb, as on the lorry's grilles."""
    a, b, c, d = area.bounds
    holes = []
    for row in range(int((d - b) / (tall * 0.75)) + 2):
        for x in np.arange(a - wide, c + wide, wide):
            at = np.array([x + (row % 2) * wide / 2, b + row * tall * 0.75])
            w, h = wide / 2 - bar / 2, tall / 2 - bar / 2
            holes.append(shapely.Polygon(at + [(w, h / 2), (0, h), (-w, h / 2), (-w, -h / 2), (0, -h), (w, -h / 2)]))
    return area.difference(shapely.union_all(holes))


def sheet_of(rows):
    """A surface through rows of places, seen from the side its first quarter turns to."""
    m = len(rows[0])
    f = [q for j in range(len(rows) - 1) for i in range(m - 1) for a in [j * m + i] for q in ((a, a + 1, a + m), (a + 1, a + m + 1, a + m))]
    return Patch(np.concatenate(rows), f)


def cab():
    side = CAB.side
    round_ = lambda points, radius: outline(np.array(side(points).exterior.coords)[:-1], radius)
    windows = [round_(plan.FRONT_WINDOW, 0.05), round_(plan.MIDDLE_WINDOW, 0.05), round_(plan.REAR_WINDOW, 0.05)]
    screen = nose(plan.SCREEN, 0.06)
    panel = nose(plan.PANEL, 0.02).difference(screen)
    grille, corner, lamp = nose(plan.GRILLE, 0.02), nose(plan.CORNER, 0.045), nose(plan.LAMP, 0.02)
    arch = shapely.Point(float(CAB.at_side(AXLES[0])), WHEEL).buffer(plan.ARCH, quad_segs=24)
    u = CAB.end
    whole = shapely.box(0, plan.CAB_FLOOR, u, CAB.high)
    painted(CAB, whole.difference(shapely.union_all([*windows, screen, panel, grille, arch])), markings.cab_place)
    # The roof rises over the crew's part of the cab, and is rounded off behind it.
    lid = CAB.lid(CAB.high)
    up = np.clip((lid.v[:, 1] - CAB.high) / 0.07, 0, 1)
    lid.v[:, 1] += up * 0.10 * (1 - plan.ease(1.5, 3.4, lid.v[:, 2])) * plan.ease(0.60, 0.80, lid.v[:, 2])
    both("plain", Patch(lid.v, lid.f))
    for area in windows:
        opening(CAB, area, 0.016, border=0.028)
    opening(CAB, screen, 0.014, border=0.035)
    under = round_(plan.UNDER_WINDOWS, 0.015).union(windows[1].buffer(0.02).intersection(shapely.box(0, 1.6, u, 1.86)))
    for area in (under, round_(plan.UNDER_MIRROR, 0.03)):
        area = area.difference(shapely.union_all(windows))
        both("trim", CAB.panel(area, 0.004))
    for points in (plan.FRONT_DOOR, plan.REAR_DOOR):
        joint(CAB, round_(points, 0.05).difference(arch.buffer(0.03)))
    joint(CAB, side([(2.65, 0.94), (2.65, 2.66), (2.13, 2.66), (2.08, 0.94)]))
    for s in (2.76, 1.20):  # handles, in dark cups
        area = round_([(s - 0.08, 1.275), (s + 0.08, 1.275), (s + 0.085, 1.475), (s - 0.075, 1.475)], 0.035)
        both("trim", CAB.panel(area, 0.010), CAB.edge(area, 0.010, 0.010))
        both("gloss", block((0.03, 0.14, 0.035), CAB.place(CAB.at_side(s), 1.375) + [0.018, 0, 0], 0.012))
    # A lamp for the ground and a camera over the narrow window.
    at = CAB.place(CAB.at_side(2.36), 2.60)
    both("trim", block((0.06, 0.045, 0.26), at + [0.02, 0, 0], 0.012), ball((0.08, 0.08, 0.10), at + [0.01, 0.10, 0]))
    both("clear", block((0.04, 0.012, 0.22), at + [0.03, -0.024, 0], 0.004))
    # The front. A dark panel under the windscreen, the grille and the white corners.
    both("panel", CAB.panel(panel, 0.003))
    both("dark", CAB.panel(grille, -0.05))
    both("trim", CAB.edge(grille, 0.05), CAB.panel(grille.difference(within(grille, 0.022)), 0.002))
    both("panel", CAB.panel(mesh_grille(grille.intersection(shapely.box(0, 0.94, u, 1.170))), -0.004))
    both("gloss", CAB.panel(grille.intersection(shapely.box(0, 1.168, u, 1.232)), 0.003))
    joint(CAB, within(grille, -0.008), 0.014)
    both("white", CAB.panel(corner, 0.030), CAB.edge(corner, 0.030, 0.030))
    both("trim", block((0.02, 0.16, 0.05), CAB.place(u - 1.22, 1.17, 0.034), 0.008))
    # The bumper: white round the lamps and under the plate, black between and below.
    bumper, middle, chin = nose(plan.BUMPER, 0.012).difference(lamp), nose(plan.MIDDLE, 0.0), nose(plan.CHIN, 0.0)
    both("white", CAB.panel(bumper, 0.055), CAB.edge(bumper, 0.06, 0.055))
    hole = nose([(0.31, 0.545), (-0.1, 0.545), (-0.1, 0.74), (0.34, 0.74)], 0.015)
    both("trim", CAB.panel(middle.difference(hole), 0.02), CAB.edge(hole, 0.06, 0.02), CAB.panel(mesh_grille(hole), 0.004))
    both("dark", CAB.panel(hole, -0.04))
    both("trim", CAB.panel(chin, 0.045), CAB.edge(chin, 0.05, 0.045))
    add("dark", block((2.0, 0.75, 0.10), (0, 0.85, 3.86), 0.02))
    add("trim", block((1.42, 0.05, 0.16), (0, 0.855, 3.99), 0.018), block((1.30, 0.03, 0.10), (0, 0.765, 3.99), 0.01))
    both("panel", block((0.24, 0.17, 0.05), (0.47, 0.645, 4.015), 0.015))
    both("red", block((0.10, 0.006, 0.03), (0.47, 0.882, 4.02), 0.002))
    # Lamps: slanted, with a large beam and a small one, a line of daytime light and a turn signal.
    both("rim", CAB.panel(lamp, -0.02), CAB.edge(lamp, 0.075, 0.055))
    for t, y, radius, name in ((0.955, 0.690, 0.080, "beam"), (0.862, 0.560, 0.055, "projector")):
        at, n = CAB.place(u - t, y, 0.0), CAB.normal(u - t, y)
        both("chrome", _dish(at, n, radius))
        both(name, _dish(at + n * 0.014, n, radius * 0.72))
    line = nose([(1.060, 0.780), (0.86, 0.770), (0.865, 0.755), (1.045, 0.763), (0.957, 0.522), (0.972, 0.524)])
    both("drl", CAB.panel(line, 0.02))
    both("amber", CAB.panel(nose([(0.955, 0.530), (0.925, 0.525), (0.950, 0.595), (0.98, 0.60)]), 0.01))
    both("lens", CAB.panel(lamp, 0.052))
    at, n = CAB.place(u - 1.03, 0.415, 0.046), CAB.normal(u - 1.03, 0.415)
    both("trim", _dish(at + n * 0.002, n, 0.062))
    both("chrome", _dish(at + n * 0.006, n, 0.046))
    both("lens", _dish(at + n * 0.010, n, 0.040))
    # The dark mudguard, and the two steps ahead of it.
    guard = outline(np.array(side(plan.MUDGUARD).exterior.coords)[:-1], 0.03).difference(arch)
    both("panel", CAB.panel(guard, 0.055), CAB.edge(guard, 0.075, 0.055))
    steps = shapely.box(float(CAB.at_side(3.18)), 0.30, u - 1.36, 0.925).difference(arch.buffer(0.01))
    both("trim", CAB.panel(steps, 0.0))
    for y, out in ((0.86, 0.030), (0.62, 0.045), (0.34, 0.06)):
        both("panel", block((0.12, 0.06, 0.40), (1.19 + out - 0.06, y, 3.47), 0.018))
        for k in range(5):
            both("trim", block((0.09, 0.006, 0.05), (1.19 + out - 0.055, y + 0.031, 3.33 + k * 0.07), 0.002))
    both("amber", block((0.03, 0.06, 0.045), (1.225, 0.86, 1.98), 0.01))
    # Under the crew's doors: open steps of metal, then the tank on the right and the battery on the left.
    both("dark", block((0.10, 0.60, 1.40), (0.88, 0.62, 1.34), 0.01))
    for y in (0.90, 0.66, 0.38):
        both("tread", block((0.26, 0.035, 0.60), (1.05, y, 1.72), 0.006))
    for s in (1.41, 2.02):
        both("steel", block((0.26, 0.56, 0.02), (1.05, 0.63, s), 0.004))
    add("steel", block((0.32, 0.56, 0.68), (1.04, 0.62, 1.02), 0.05))
    for y in (0.79, 0.46):
        for k in range(6):
            add("trim", block((0.006, 0.035, 0.018), (1.200, y, 0.80 + k * 0.088), 0.002))
    add("trim", block((0.32, 0.58, 0.42), (-1.04, 0.62, 1.16), 0.02), block((0.30, 0.55, 0.24), (-1.02, 0.60, 0.80), 0.05))
    add("adblue", lathe([(0.0, 0.03), (0.045, 0.028), (0.05, 0.0)], 20).turned([[-1, 0, 0], [0, 1, 0], [0, 0, 1]]).reversed().moved([-1.17, 0.78, 0.80]))
    # Mirrors, two on each arm, and a small one that looks down the front.
    for y, tall, wide in ((2.42, 0.25, 0.20), (2.06, 0.40, 0.21)):
        both("trim", block((wide, tall, 0.12), (1.345, y, 3.70), 0.045))
        both("mirror", block((wide - 0.045, tall - 0.06, 0.004), (1.345, y, 3.638), 0.001))
    both("trim", tube(mesh.smooth_line([[1.10, 2.62, 3.50], [1.25, 2.63, 3.60], [1.345, 2.60, 3.70], [1.345, 2.30, 3.70], [1.345, 1.84, 3.70], [1.28, 1.76, 3.64], [1.15, 1.75, 3.52]], 2), 0.016, sides=8))
    add("trim", tube([[-0.62, 2.68, 3.80], [-0.60, 2.60, 3.93], [-0.60, 2.54, 3.95]], 0.012, sides=6), block((0.24, 0.13, 0.07), (-0.60, 2.50, 3.95), 0.03))
    # Wipers.
    for x in (-0.62, 0.18):
        far = x + 0.56
        spot = lambda x, y, lift: CAB.place(CAB.at_front(abs(x)), y, lift) * [np.sign(x), 1, 1]
        add("trim", tube([spot(x, 1.76, 0.02), spot(x + 0.03, 1.80, 0.035), spot(far, 1.86, 0.018)], 0.010, (0, 0, 1), sides=6), tube([spot(x + 0.10, 1.835, 0.012), spot(far + 0.10, 1.90, 0.008)], 0.007, (0, 0, 1), sides=6))
    # The visor over the windscreen, which droops round the corners.
    t = np.linspace(0, 1.36, 28)
    fade = 1 - plan.ease(0.92, 1.36, t)
    rows = []
    for y, out in ((2.862, -0.16), (2.858, -0.02), (2.825, 0.09), (2.755, 0.180), (2.675, 0.235), (2.650, 0.232), (2.655, 0.16), (2.672, 0.07), (2.675, 0.0)):
        rows.append(CAB.place(u - t, np.full(len(t), y) - 0.05 * (1 - fade), out * (0.20 + 0.80 * fade)))
        rows[-1][0, 0] = 0
    visor = sheet_of(rows)
    top = visor.n[len(t) * 2 + 3]
    both("gloss", visor if top[1] > 0 else visor.reversed())


def rod(a, b, radius, sides=8, up=(0, 1, 0)):
    """A tube with rings near its ends too: they are hidden in what holds it, and would darken all of it."""
    a, b = np.array(a, float), np.array(b, float)
    near = min(0.09 / np.linalg.norm(b - a), 0.3)
    return tube([a + (b - a) * t for t in (0, near, 0.5, 1 - near, 1)], radius, up, sides=sides)


def _dish(at, out, radius):
    p = lathe([(0.0, 0.012), (radius * 0.6, 0.008), (radius, 0.0)], 28)
    out = out / np.linalg.norm(out)
    a = np.cross([0, 1, 0], out)
    a /= np.linalg.norm(a)
    m = np.stack([out, np.cross(out, a), a], 1)
    p = Patch(p.v @ m.T + at, p.f, p.n @ m.T)
    return Patch(p.v, p.f if np.linalg.det(m) > 0 else p.f[:, ::-1], p.n)


def inside():
    """What can be seen through the windows."""
    add("inside", block((2.20, 0.05, 2.9), (0, 0.95, 2.20), 0.01), block((2.20, 1.62, 0.05), (0, 1.80, 0.72), 0.01))
    add("inside", block((2.20, 0.42, 0.42), (0, 1.22, 3.40), 0.08), block((0.46, 0.18, 0.26), (0.52, 1.48, 3.28), 0.05), block((0.5, 0.36, 0.7), (0, 1.15, 2.75), 0.05))
    add("screen", block((0.26, 0.17, 0.012), (0.08, 1.47, 3.19), 0.005, tilt=0.2), block((0.28, 0.09, 0.008), (0.52, 1.52, 3.142), 0.004, tilt=0.15))
    both("hivis", tube([[1.04, 1.86, 2.02], [1.02, 2.12, 2.00], [1.02, 2.34, 1.90]], 0.016, (1, 0, 0), sides=8), tube([[1.04, 1.86, 3.34], [1.02, 2.20, 3.30]], 0.016, (1, 0, 0), sides=8))  # rails to climb in by
    for x in (-0.60, 0.52):
        add("cloth", block((0.52, 0.16, 0.50), (x, 1.24, 2.62), 0.06), block((0.48, 0.72, 0.14), (x, 1.62, 2.34), 0.06, tilt=-0.16), block((0.27, 0.19, 0.10), (x, 2.05, 2.27), 0.045))
    for x in (-0.75, -0.25, 0.25, 0.75):
        add("cloth", block((0.44, 0.14, 0.46), (x, 1.22, 1.24), 0.05), block((0.42, 0.80, 0.14), (x, 1.66, 0.98), 0.05))
    lean = 0.75
    turn = np.array([[1, 0, 0], [0, np.cos(lean), np.sin(lean)], [0, -np.sin(lean), np.cos(lean)]])
    t = np.arange(36) * 2 * np.pi / 36
    at = np.array([0.52, 1.50, 3.06])
    add("inside", tube(np.c_[np.cos(t) * 0.215, np.sin(t) * 0.215, 0 * t], 0.016, (0, 0, 1), closed=True, sides=8).turned(turn).moved(at), block((0.40, 0.04, 0.02), (0, 0, 0), 0.008).turned(turn).moved(at), ball((0.14, 0.14, 0.05)).turned(turn).moved(at))
    # The crew, in fire kit and helmets.
    officer.WHO = "puffer"
    for seat in ((0.52, 1.30, 2.55), (-0.60, 1.30, 2.55), (-0.75, 1.28, 1.20), (0.75, 1.28, 1.20)):
        heads = []

        def sat(name, p):
            if name == "hair":
                return
            if name == "skin":
                heads.append(p.v[p.v[:, 1] > seat[1] + 0.60])
            add(name, thinned(p, 0.35))

        # He leaves out what is below 0.62 m, so he sits down low and is lifted up afterwards.
        officer.sit(lambda name, p: sat(name, p.moved(np.array(seat) - [0, 0.76, 0])), (0, 0.76, 0))
        head = np.concatenate(heads)
        top = head[head[:, 1] > head[:, 1].max() - 0.22]
        centre = (top.max(0) + top.min(0)) / 2
        add("helmet", ball((0.245, 0.20, 0.285), centre + [0, 0.075, -0.005], detail=(14, 24)), ball((0.28, 0.035, 0.36), centre + [0, 0.035, 0.0], detail=(8, 24)))


def thinned(p, share):
    job = pyfqmr.Simplify()
    job.setMesh(p.v, p.f)
    job.simplify_mesh(target_count=int(len(p.f) * share), aggressiveness=5, preserve_border=True, verbose=False)
    v, f, _ = job.getMesh()
    return Patch(v, f)


# --- The body --------------------------------------------------------------------------------------
def shutter(area):
    """Slats, each a little rounded, and the yellow bar at the bottom that opens them."""
    left, low, right, high = area.bounds
    count = int(round((high - low) / 0.040))
    us = np.linspace(left, right, max(2, int((right - left) / 0.28) + 2))
    for i in range(count):
        a, b = low + (high - low) * i / count, low + (high - low) * (i + 1) / count
        rows = [BODY.place(us, np.full(len(us), y)) + BODY.normal(us, np.full(len(us), y)) * d for y, d in ((a + 0.0005, -0.031), (a + 0.004, -0.0272), ((a + b) / 2, -0.026), (b - 0.004, -0.0272), (b - 0.0005, -0.031))]
        p = sheet_of(rows)
        both("shutter", p if (p.n * BODY.normal(np.full(len(p.v), (left + right) / 2), p.v[:, 1])).sum() > 0 else p.reversed())
    both("dark", BODY.panel(area, -0.040))
    both("steel", BODY.edge(area, 0.04))
    line = lambda u, y, lift: BODY.place(u, y, lift)
    both("hivis", rod(line(left + 0.05, low + 0.075, 0.004), line(right - 0.05, low + 0.075, 0.004), 0.014))
    both("trim", BODY.panel(shapely.box(left, low, right, low + 0.045), -0.012))
    for k in (0.12, 0.5, 0.88):
        both("trim", block((0.05, 0.06, 0.045), line(left + (right - left) * k, low + 0.075, -0.004), 0.012))


def body():
    side = BODY.side
    # The lower edge rises behind the wheels.
    whole = shapely.box(0, BODY.low, BODY.end, BODY.high).difference(shapely.union_all([side([*plan.SKIRT, (0.55, 0), (-HALF, 0)]), shapely.box(-1, 0, float(BODY.at_side(-HALF + 0.05)) + 0.01, plan.SKIRT[0][1])]))
    house = outline(np.array(side(plan.WHEEL_HOUSE).exterior.coords)[:-1], 0.05)
    lockers = [side([(a, low), (b, low), (b, high), (a, high)]) for a, b, low, high in LOCKERS]
    half, floor, long = plan.SLOT
    slot = shapely.box(0, floor, half, 4)
    painted(BODY, whole.difference(shapely.union_all([house, slot, *lockers])), markings.body_place)
    both("plain", BODY.lid(BODY.high, wall=0.04, without=shapely.box(-1, -HALF - 1, half, -HALF + long)))
    for area in lockers:
        shutter(area)
        both("trim", BODY.panel(area.buffer(0.012, join_style="mitre").difference(area), 0.003))
    # Mudguards of plain metal inside the wheel houses.
    for sheet, area, z in ((CAB, None, AXLES[0]), (BODY, house, AXLES[1])):
        if area is None:
            t = np.linspace(-0.18, np.pi + 0.18, 30)
            line = np.array([sheet.place(sheet.at_side(z + np.cos(a) * plan.ARCH), max(WHEEL + np.sin(a) * plan.ARCH, 0.40)) for a in t])
        else:
            line = np.array([sheet.place(sheet.at_side(s), max(y, 0.41)) for s, y in plan.WHEEL_HOUSE])
        hood = line * [0, 1, 1] + [0.62, 0, 0]
        p = sheet_of([line - [0.005, 0, 0], hood])
        both("dark", p if ((np.array([0.9, WHEEL, z]) - p.v) * p.n).sum() > 0 else p.reversed())
        both("dark", block((0.02, 0.75, 1.2), (0.64, 0.72, z), 0.005))
    # The long opening that the big ladder comes down through.
    for x in (-half, half):
        wall = shapely.Polygon([(-HALF + 0.004, floor), (-HALF + 0.004, BODY.high + 0.035), (-HALF + long, BODY.high + 0.035), (-HALF + long, BODY.high + 0.01)])
        add("steel", prism(wall, 0.012, [[0, 0, 1], [0, 1, 0], [1, 0, 0]], (x, 0, 0)))
    a, b = np.array([floor, -HALF + 0.004]), np.array([BODY.high + 0.02, -HALF + long])
    ramp = Patch([(-half, *a), (half, *a), (half, *b), (-half, *b)], [(0, 1, 2), (0, 2, 3)])
    add("steel", ramp if ramp.n[0, 1] > 0 else ramp.reversed())
    # The back: two doors to the pump in pale frames, lamps, and yellow rails to climb by.
    back = -HALF
    wide, low, high = plan.REAR_DOORS
    door = shapely.box(0.014, low, wide, high)
    both("steel", BODY.panel(door.difference(door.buffer(-0.026, join_style="mitre")), 0.006))
    both("seam", BODY.panel(shapely.box(0, low, 0.014, high), 0.002), BODY.panel(shapely.box(0, low - 0.014, wide + 0.014, high + 0.014).difference(shapely.box(0, low, wide, high)), 0.002))
    for y in (low + 0.16, high - 0.20):
        both("steel", block((0.17, 0.065, 0.02), (wide + 0.02, y, back - 0.012), 0.006))
    add("steel", block((0.10, 0.12, 0.02), (0.13, 1.28, back - 0.012), 0.02))
    add("trim", block((0.05, 0.05, 0.02), (0.13, 1.28, back - 0.022), 0.012))
    for y in (1.10, 1.98, 2.52):
        both("steel", block((0.18, 0.04, 0.10), (0.93, y, back - 0.045), 0.006))
    both("hivis", rod([0.93, 1.06, back - 0.085], [0.93, 2.66, back - 0.085], 0.022, 10, (0, 0, 1)))
    both("steel", block((0.155, 0.42, 0.03), (1.125, 0.835, back - 0.010), 0.015))
    for y, name, tall in ((0.955, "tail", 0.13), (0.830, "brake", 0.10), (0.705, "amber", 0.12)):
        both(name, block((0.105, tall, 0.03), (1.125, y, back - 0.022), 0.010))
    bar = parts._bar(both)
    # Blue lamps low down over the plate and high up in the corners, with red ones beside them.
    bar("strobe", (0.885, 1.005, back), (0, 0, -1), (0.15, 0.045), lens=5)
    for y, name in ((2.36, "strobe"), (2.29, "red")):
        bar(name, (1.12, y, back), (0, 0, -1), (0.12, 0.035), lens=4)
    both("trim", block((0.24, 0.055, 0.07), (0.92, 2.60, back - 0.02), 0.012))
    both("clear", block((0.21, 0.012, 0.05), (0.92, 2.570, back - 0.025), 0.003))
    for s in (-0.34, -3.42):  # in the yellow band, either side of the words
        at = BODY.place(BODY.at_side(s), 2.468)
        both("trim", block((0.05, 0.085, 0.34), at + [0.006, 0, 0], 0.02))
        bar("strobe", at + [0.030, -0.004, 0], (1, 0, 0), (0.27, 0.042), along=(0, 0, 1), lens=8)
    for s, y in ((0.505, 1.38), (-1.11, 1.38), (-2.68, 1.10)):
        both("amber", block((0.012, 0.09, 0.03), (1.255, y, s), 0.004))
    # On the front: in the grille, beside it and on the white corners.
    bar("strobe", CAB.place(CAB.at_front(0.54), 1.075, 0.004), (0, 0, 1), (0.13, 0.045), lens=5)
    bar("strobe", CAB.place(CAB.at_front(0.785), 0.985, 0.0), (0, 0, 1), (0.13, 0.045), lens=5)
    at, n = CAB.place(CAB.end - 1.22, 1.17, 0.040), CAB.normal(CAB.end - 1.22, 1.17)
    bar("strobe", at, n, (0.12, 0.026), along=(0, 1, 0), lens=5)
    # What is underneath.
    add("dark", block((0.95, 0.30, 7.2), (0, 0.62, -0.10), 0.03), block((2.2, 0.25, 1.2), (0, 0.75, -0.1), 0.03), block((2.30, 1.5, 0.10), (0, 1.55, 0.60), 0.01), block((2.2, 0.06, 2.2), (0, 0.86, 1.5), 0.01), block((2.3, 0.04, 1.6), (0, 0.62, -3.15), 0.01))
    add("trim", block((1.9, 0.10, 0.08), (0, 0.49, -3.86), 0.02))
    for z in AXLES:
        add("dark", tube([[-0.9, WHEEL, z], [0.9, WHEEL, z]], 0.09, sides=12), ball((0.42, 0.38, 0.42), (0, WHEEL, z)))
    both("trim", block((0.42, 0.03, 0.05), (1.0, 0.50, -2.42), 0.01), block((0.42, 0.40, 0.02), (1.0, 0.32, -2.42), 0.005))  # mud flaps


def roof():
    """The big ladder on its slope, two small ones on a frame, and the mast that lights the scene."""
    top = BODY.high + 0.04
    half, _, long = plan.SLOT
    add("tread", skin.flat(shapely.box(-1.12, -3.92, 1.12, 0.50).difference(shapely.box(-half, -9, half, -HALF + long)), top + 0.004))
    foot, head = plan.REST
    ladder(0.0, foot, head, 0.76, 3)
    for x in (-0.42, 0.42):  # wheels at its foot, and the bar between its props
        add("trim", creased(lathe([(0.0, 0.03), (0.085, 0.03), (0.11, 0.018), (0.11, -0.018), (0.085, -0.03), (0.0, -0.03)], 24), 30).moved([x * 1.38, foot[1] + 0.05, foot[0] - 0.10]))
    add("hivis", rod([-0.66, foot[1] + 0.05, foot[0] - 0.12], [0.86, foot[1] + 0.05, foot[0] - 0.12], 0.032, 10))
    add("trim", ball((0.09, 0.10, 0.10), (0.88, foot[1] + 0.05, foot[0] - 0.12)), ball((0.08, 0.09, 0.09), (-0.67, foot[1] + 0.05, foot[0] - 0.12)))
    add("amber", block((0.12, 0.05, 0.16), (0.0, head[1] + 0.10, head[0] - 0.25), 0.015))
    # The frame.
    for s in (-3.55, -1.45):
        add("steel", rod([-1.08, top + 0.20, s], [1.08, top + 0.20, s], 0.024))
        both("steel", block((0.05, 0.22, 0.08), (1.04, top + 0.10, s), 0.008))
        both("trim", block((0.08, 0.07, 0.10), (0.92, top + 0.24, s), 0.01))
    ladder(0.74, (-3.98, top + 0.30), (-0.95, top + 0.30), 0.44, 3)
    ladder(-0.80, (-3.92, top + 0.28), (-1.65, top + 0.28), 0.36, 2)
    add("hivis", rod([1.02, top + 0.31, -3.95], [1.02, top + 0.31, -1.25], 0.020))
    add("steel", tube(mesh.smooth_line([[-1.0, top + 0.26, -1.55], [-1.0, top + 0.52, -1.62], [-1.0, top + 0.54, -1.95], [-1.0, top + 0.34, -2.1]], 2), 0.016, (1, 0, 0), sides=8))
    # The mast, folded down behind the cab on the left.
    add("white", tube([[-0.92, top + 0.24, 0.48], [-0.92, top + 0.24, -0.20]], 0.065, sides=16), block((0.26, 0.24, 0.30), (-0.92, top + 0.22, -0.34), 0.05), block((0.40, 0.16, 0.95), (-0.90, top + 0.08, 0.0), 0.02))
    add("red", lathe([(0.0, 0.05), (0.07, 0.04), (0.095, 0.0)], 24).turned([[0, 0, -1], [0, 1, 0], [1, 0, 0]]).moved([-0.92, top + 0.22, -0.49]))


def ladder(x, foot, head, wide, sections):
    """Sections that lie in one another, from the place of its foot to that of its head, both (s, y)."""
    slope = (head[1] - foot[1]) / (head[0] - foot[0])
    kit = []
    for k in range(sections):
        w = wide / 2 - 0.045 * k
        h = 0.072 * k
        ends = foot[0] + 0.10 * k, head[0] - 0.14 * k
        for sign in (-1, 1):
            rail = block((0.030, 0.066, ends[1] - ends[0]), (x + sign * w, h, (ends[0] + ends[1]) / 2), 0.008)
            kit.append(rail)
        for s in np.arange(ends[0] + 0.2, ends[1] - 0.1, 0.30):
            kit.append(rod([x - w, h, s], [x + w, h, s], 0.014, 6))
    for p in kit:
        add("wood", Patch(p.v + np.c_[0 * p.v[:, 0], foot[1] + (p.v[:, 2] - foot[0]) * slope, 0 * p.v[:, 0]], p.f, p.n))


# --- Lamps, letters and wheels ---------------------------------------------------------------------
def light_bar():
    """The police car's bar, made larger, behind the visor. Its middle is black."""
    kit = {}
    at = np.array([0, CAB.high + 0.235, 3.36])
    parts.light_bar(lambda name, *p: kit.setdefault(name, []).extend(p))
    for name, some in kit.items():
        for p in some:
            if name == "trim" and p.v[:, 1].max() < 1.708:
                continue  # its feet are for roof rails
            q = Patch((p.v - [0, 1.742, -0.335]) * [1.58, 1.55, 1.12], p.f, p.n)
            add(name, q.moved(at))
    add("trim", block((0.36, 0.080, 0.325), at, 0.012), block((1.5, 0.03, 0.20), at - [0, 0.065, 0], 0.01))
    both("trim", block((0.06, 0.13, 0.16), at + [0.76, -0.11, 0], 0.01))


def letters():
    def lay(name, spot, lift=0.0025, steps=0.12):
        """`spot(across, up)` gives the place on the skin and its normal, for a place on the lettering as it is read."""
        w, h, _ = markings.DECALS[name]
        n, m = max(2, int(w / steps) + 1), max(2, int(h / steps) + 1)
        x, y = np.meshgrid(np.linspace(-w / 2, w / 2, n), np.linspace(-h / 2, h / 2, m))
        x, y = x.ravel(), y.ravel()
        v, out = spot(x, y)
        f = [q for j in range(m - 1) for i in range(n - 1) for a in [j * n + i] for q in ((a, a + 1, a + n), (a + 1, a + n + 1, a + n))]
        p = Patch(v + out * lift, f, out, markings.decal_place(name, x, y))
        if (np.cross(p.v[1] - p.v[0], p.v[n] - p.v[0]) @ out[0]) < 0:
            p.f = p.f[:, ::-1]
        add("letters", p)

    def on_side(sheet, s, y, side):
        def spot(a, up):
            u = sheet.at_side(s + side * a)
            return sheet.place(u, y + up) * [side, 1, 1], sheet.normal(u, y + up) * [side, 1, 1]
        return spot

    def on_front(y, lift=0.0):
        def spot(a, up):
            u = CAB.at_front(np.abs(a))
            turn = np.c_[-np.sign(a) + (a == 0), np.ones(len(a)), np.ones(len(a))]
            return CAB.place(u, y + up) * turn + [0, 0, lift], CAB.normal(u, y + up) * turn
        return spot

    for side in (RIGHT, LEFT):
        lay("service", on_side(BODY, -1.86, 2.465, side))
        lay("door", on_side(CAB, 3.12 if side < 0 else 3.16, 1.27, side), 0.003)
        lay("station", on_side(CAB, 0.86, 1.70, side), 0.003)
        lay("web", on_side(CAB, 1.72, 1.32, side), 0.003)

    def across(middle, y, lift=0.0):
        """On one half of the front, left or right of the middle as it is read."""
        def spot(a, up):
            x = -(middle + a)  # who reads it looks the other way
            u, turn = CAB.at_front(np.abs(x)), np.where(x < 0, -1.0, 1.0)[:, None] * [1, 0, 0] + [0, 1, 1]
            return CAB.place(u, y + up) * turn + [0, 0, lift], CAB.normal(u, y + up) * turn
        return spot

    lay("badge", across(0, 1.560), 0.007)
    lay("fire", across(-0.70, 1.585), 0.006)
    lay("fire_back", across(0.70, 1.585), 0.006)
    lay("maker", across(-0.47, 1.200), 0.005)
    lay("builder", across(0.46, 1.200), 0.005)
    flat = lambda x, y, s, end: lambda a, up: (np.c_[(x + a) * -end, y + up, np.full(len(a), s)], np.tile([0.0, 0, end], (len(a), 1)))
    add("trim", block((0.36, 0.07, 0.008), (-0.83, 0.72, -HALF - 0.003), 0.003))
    lay("tag", flat(-0.83, 0.72, -HALF - 0.0065, -1))
    for name, x, y, s, end, size in (("plate_front", 0, 0.392, 4.066, 1, (0.54, 0.13)), ("plate_rear", 0.885, 0.85, -HALF - 0.012, -1, (0.30, 0.22))):
        add("trim", block((*size, 0.014), (x * -end, y, s - 0.009 * end), 0.004))
        lay(name, flat(x, y, s, end))


def wheel(back):
    """A steel wheel for the right-hand side, x outwards. The back ones are pairs, dished inwards."""
    turning = {}
    put = lambda name, *p: turning.setdefault(name, []).extend(p)
    r = WHEEL
    for x in ((0.0, -0.33) if back else (0.0,)):
        w = 0.135
        side = [(0.292, w - 0.03), (0.300, w - 0.008), (0.34, w + 0.008), (0.40, w + 0.006), (r - 0.025, w - 0.012), (r - 0.006, w - 0.028)]
        put("tyre", lathe(mesh.smooth_line(side, 2), 56, x), lathe(mesh.smooth_line([(a, -b) for a, b in side], 2)[::-1], 56, x))
        ribs = []
        for a, b in ((-0.107, -0.064), (-0.054, -0.020), (-0.012, 0.012), (0.020, 0.054), (0.064, 0.107)):
            ribs += [(r - 0.018, a), (r - 0.001, a + 0.001), (r, (a + b) / 2), (r - 0.001, b - 0.001), (r - 0.018, b)]
        put("tyre", creased(lathe(ribs, 56, x), 30), lathe([(r - 0.018, 0.107), (r - 0.018, -0.107)], 56, x))
        put("rim", creased(lathe([(0.300, w - 0.030), (0.302, w - 0.014), (0.290, w - 0.010), (0.282, w - 0.020), (0.268, 0.02), (0.262, -0.05)], 48, x), 30))
        put("pocket", lathe([(0.262, -0.05), (0.262, -0.12)], 32, x))
    if back:
        face = [(0.110, -0.040), (0.150, -0.042), (0.195, -0.042), (0.225, -0.050), (0.262, -0.055)]
        hub = [(0.0, 0.075), (0.070, 0.073), (0.088, 0.060), (0.095, 0.020), (0.118, 0.012), (0.122, -0.040)]
        nuts, at = 0.170, -0.042
    else:
        face = [(0.095, 0.085), (0.105, 0.098), (0.190, 0.098), (0.205, 0.092), (0.222, 0.060), (0.262, 0.015)]
        hub = [(0.0, 0.135), (0.060, 0.133), (0.078, 0.120), (0.084, 0.085), (0.098, 0.080)]
        nuts, at = 0.160, 0.098
    for name, line in (("rim", face), ("hub", hub)):
        disc = creased(lathe(line, 48), 25)
        put(name, disc if (disc.n[:, 0].sum() > 0) else disc.reversed())
    for i in range(10):
        a = i * 2 * np.pi / 10
        nut = creased(lathe([(0.0, 0.030), (0.012, 0.029), (0.016, 0.022), (0.016, 0.0)], 6), 30)
        put("chrome", nut.moved([at, np.cos(a) * nuts, np.sin(a) * nuts]))
        hole = lathe([(0.0, 0.0), (0.020, 0.0)], 14)
        hole = hole if hole.n[0, 0] > 0 else hole.reversed()
        b = a + np.pi / 10
        put("dark", hole.moved([(-0.048 if back else 0.052), np.cos(b) * 0.230, np.sin(b) * 0.230]))
    return {k: police.tidy(join(v)) for k, v in turning.items()}


def main():
    os.makedirs(OUT, exist_ok=True)
    markings.draw(os.path.join(OUT, "markings.png"))
    for part in (cab, inside, body, roof, light_bar, letters):
        part()
    car = {}
    for name, some in made.items():
        some = [p for p in some if len(p.f)]
        car[name] = police.tidy(join([Patch(p.v, p.f, p.n, p.uv if name in ("body", "letters") else None) for p in some]))
    wheels = [(side * TRACK, z, z == AXLES[1]) for z in AXLES for side in (-1, 1)]
    kinds = {back: wheel(back) for back in (False, True)}
    solid = [kinds[back]["tyre"].moved([x, WHEEL, z]) for x, z, back in wheels]
    light = police.openness(car, solid, rays=32, reach=0.5)
    glb = police.Glb()
    glb.node("Model")
    children = [glb.node("Body", [glb.node(name, mesh=glb.model(name, p, light[name])) for name, p in sorted(car.items())])]
    models = {}
    for back, turning in kinds.items():
        shade = police.openness(turning, [], reach=0.2)
        for side in (1, -1):
            for name, p in turning.items():
                models[back, side, name] = glb.model(name, p if side > 0 else p.mirrored(), shade[name])
    for i, (x, z, back) in enumerate(wheels):
        tyre = glb.node("Tyre%d" % i, [glb.node(name, mesh=models[back, 1 if x > 0 else -1, name]) for name in kinds[back]])
        children.append(glb.node("Hub%d" % i, [tyre], translation=[x, WHEEL, -z]))
    glb.doc["nodes"][0]["children"] = children
    glb.write(os.path.join(OUT, "engine.glb"))
    for name, p in sorted(car.items(), key=lambda c: -len(c[1].f))[:12]:
        print(name, len(p.f))
    print(sum(len(p.f) for p in car.values()) + 2 * sum(len(p.f) for d in kinds.values() for p in d.values()), "triangles,", len(glb.bytes) // 1000, "KB")


if __name__ == "__main__":
    main()
