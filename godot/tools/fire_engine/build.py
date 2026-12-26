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
from plan import AXLES, BODY, CAB, HALF, LOCKERS, PUMP, TRACK, WHEEL

# The police car's build has the writer of models and the shading of hollows.
spec = importlib.util.spec_from_file_location("police_build", os.path.join(POLICE, "build.py"))
police = importlib.util.module_from_spec(spec)
spec.loader.exec_module(police)

police.LOOKS.update({
    "body": ([0.38, 0.010, 0.008], 0.26, 0.0), "plain": ([0.38, 0.010, 0.008], 0.26, 0.0), "white": ([0.62, 0.63, 0.63], 0.35, 0.0),
    "shutter": ([0.42, 0.43, 0.445], 0.42, 0.75), "tread": ([0.30, 0.31, 0.32], 0.45, 0.8), "steel": ([0.36, 0.37, 0.38], 0.40, 0.7),
    "rim": ([0.55, 0.56, 0.57], 0.38, 0.4), "hose": ([0.45, 0.06, 0.03], 0.7, 0.0), "helmet": ([0.62, 0.50, 0.02], 0.25, 0.0),
    "uniform": ([0.115, 0.075, 0.032], 0.92, 0.0), "vest": ([0.115, 0.075, 0.032], 0.92, 0.0), "glass": ([0.012, 0.016, 0.017], 0.03, 0.0, 0.50),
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
        turns = name in police.TAKE_TURNS
        add(name + "_1" if turns else name, p)
        add(name + "_0" if turns else name, p.mirrored())


def painted(sheet, area, place):
    p = sheet.panel(area)
    p.uv = place(p.flat)
    both("body", p)


# --- The cab ---------------------------------------------------------------------------------------
def opening(sheet, area, deep, glass="glass", border=0.035):
    """A window: a black rubber border, set-back glass."""
    both("trim", sheet.panel(area.difference(area.buffer(-border)), 0.002), sheet.edge(area.buffer(-border), deep))
    both(glass, sheet.panel(area.buffer(-border + 0.004), -deep))


def joint(sheet, area, width=0.012):
    both("seam", sheet.panel(area.exterior.buffer(width / 2), 0.0012))


def cab():
    side, nose = CAB.side, CAB.nose
    front_window = outline(np.array(side(plan.FRONT_WINDOW).exterior.coords)[:-1], 0.05)
    rear_window = outline(np.array(side(plan.REAR_WINDOW).exterior.coords)[:-1], 0.05)
    # The windscreen goes a little way round the corner.
    u = CAB.end
    screen = outline([(u - 1.09, 1.50), (u - 1.09, 2.38), (u + 0.3, 2.42), (u + 0.3, 1.42), (u - 0.8, 1.42)], 0.07).intersection(shapely.box(0, 0, u, 4))
    grille = outline([(u - 0.80, 0.86), (u - 0.74, 1.30), (u + 0.3, 1.30), (u + 0.3, 0.86)], 0.04).intersection(shapely.box(0, 0, u, 4))
    lamp = outline([(u - 1.16, 0.56), (u - 1.16, 0.77), (u - 0.70, 0.77), (u - 0.70, 0.56)], 0.04)
    arch = shapely.Point(float(CAB.at_side(AXLES[0])), WHEEL).buffer(plan.ARCH, quad_segs=24)
    whole = shapely.box(0, CAB.low, u, CAB.high)
    bumper = shapely.box(u - 1.40, 0, u, 0.83).difference(arch)
    skinned = whole.difference(shapely.union_all([front_window, rear_window, screen, grille, arch, bumper]))
    painted(CAB, skinned, markings.cab_place)
    lid = CAB.lid(CAB.high)
    both("plain", lid)
    both("white", CAB.panel(bumper.intersection(whole).difference(lamp), 0.012), CAB.edge(bumper.intersection(whole), 0.012, 0.012))
    for area in (front_window, rear_window):
        opening(CAB, area, 0.022)
    opening(CAB, screen, 0.016, border=0.045)
    for points in (plan.FRONT_DOOR, plan.REAR_DOOR):
        area = outline(np.array(side(points).exterior.coords)[:-1], 0.05).difference(arch.buffer(0.03))
        joint(CAB, area)
    for s, y in ((2.36, 1.30), (1.06, 1.30)):  # handles
        at = CAB.place(CAB.at_side(s), y)
        both("trim", block((0.03, 0.045, 0.17), at + [0.012, 0, 0.04], 0.012))
    for s in (2.16, 0.86):  # grab rails beside the doors
        line = np.array([CAB.place(CAB.at_side(s), y, l) for y, l in ((1.18, 0.0), (1.20, 0.05), (1.7, 0.055), (2.18, 0.05), (2.20, 0.0))])
        both("rail", tube(mesh.smooth_line(line, 2), 0.013, (1, 0, 0), sides=8))
    # The grille: black, with bars across, and a dark panel under the windscreen.
    both("gloss", CAB.panel(grille, -0.03), CAB.edge(grille, 0.03))
    for y in np.arange(0.92, 1.28, 0.062):
        both("trim", CAB.panel(grille.intersection(shapely.box(0, y, u, y + 0.030)), -0.004), )
    joint(CAB, grille.buffer(0.01), 0.02)
    # Lamps in the bumper: two round beams, an amber turn signal and a strip of daytime light.
    both("bowl", CAB.panel(lamp, -0.045), CAB.edge(lamp, 0.057, 0.012))
    for k, x in enumerate((0.82, 0.975)):
        at = CAB.place(CAB.at_front(x), 0.665, -0.03)
        n = CAB.normal(CAB.at_front(x), 0.665)
        both("chrome", _dish(at, n, 0.070))
        both("beam" if k == 0 else "clear", _dish(at + n * 0.012, n, 0.050))
    both("amber", CAB.panel(shapely.box(u - 1.14, 0.60, u - 1.075, 0.73), -0.02))
    both("drl", CAB.panel(shapely.box(u - 1.06, 0.735, u - 0.73, 0.75), -0.01))
    both("clear", CAB.panel(lamp, 0.004))
    # Below the bumper, and the steps to the doors.
    add("trim", block((2.30, 0.20, 0.20), (0, 0.42, 3.62), 0.04))
    both("tread", block((0.26, 0.03, 0.62), (1.06, 0.36, 3.30), 0.008), block((0.30, 0.03, 0.72), (1.05, 0.46, 1.36), 0.008))
    both("trim", block((0.24, 0.30, 0.76), (1.03, 0.60, 1.36), 0.02))
    # Mirrors on arms.
    for y, tall in ((2.02, 0.40), (1.70, 0.20)):
        both("trim", block((0.21, tall, 0.10), (1.45, y, 3.62), 0.04))
        both("mirror", block((0.165, tall - 0.05, 0.004), (1.45, y, 3.568), 0.001))
    for y in (2.14, 1.66):
        both("trim", tube([[1.17, y, 3.44], [1.28, y, 3.55], [1.42, y, 3.62]], 0.014, sides=8))
    # Wipers.
    for x in (-0.55, 0.35):
        low, high = CAB.place(CAB.at_front(abs(x)), 1.43, 0.02) * [np.sign(x), 1, 1], CAB.place(CAB.at_front(abs(x + 0.42)), 1.92, 0.0) * [np.sign(x + 0.42), 1, 1]
        add("trim", tube([low, high], 0.009, (0, 0, 1), sides=6))
    # The visor over the windscreen.
    visor = shapely.box(u - 1.0, 2.425, u, 2.47)
    both("trim", CAB.panel(visor, 0.07), CAB.edge(visor, 0.07, 0.07))


def _dish(at, out, radius):
    p = lathe([(0.0, 0.012), (radius * 0.6, 0.008), (radius, 0.0)], 28)
    out = out / np.linalg.norm(out)
    a = np.cross([0, 1, 0], out)
    a /= np.linalg.norm(a)
    m = np.stack([out, np.cross(out, a), a], 1)
    p = Patch(p.v @ m.T + at, p.f, p.n @ m.T)
    return p if (np.cross(p.v[p.f[0, 1]] - p.v[p.f[0, 0]], p.v[p.f[0, 2]] - p.v[p.f[0, 0]]) @ out) >= 0 and p.n[0] @ out > 0 else Patch(p.v, p.f[:, ::-1], mesh.flat_normals(p.v, p.f[:, ::-1]))


def inside():
    """What can be seen through the windows."""
    add("inside", block((2.20, 0.05, 2.9), (0, 0.98, 2.25), 0.01), block((2.24, 1.50, 0.05), (0, 1.75, 0.86), 0.01))
    add("inside", block((2.20, 0.42, 0.42), (0, 1.22, 3.40), 0.08), block((0.46, 0.18, 0.26), (0.52, 1.48, 3.28), 0.05), block((0.5, 0.36, 0.7), (0, 1.15, 2.75), 0.05))
    add("screen", block((0.26, 0.17, 0.012), (0.08, 1.47, 3.19), 0.005, tilt=0.2), block((0.28, 0.09, 0.008), (0.52, 1.52, 3.142), 0.004, tilt=0.15))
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
def shutter(area, marked=True):
    """Slats, each a little rounded. Those that carry the squares are `body`, which has the picture."""
    left, low, right, high = area.bounds
    tall = 0.046
    count = int(round((high - low) / tall))
    us = np.linspace(left, right, max(2, int((right - left) / 0.28) + 2))
    rows = {"body": [], "shutter": []}
    for i in range(count):
        a, b = low + (high - low) * i / count, low + (high - low) * (i + 1) / count
        v, f, flat = [], [], []
        for y, d in ((a + 0.001, -0.036), (a + 0.006, -0.027), ((a + b) / 2, -0.024), (b - 0.006, -0.027), (b - 0.001, -0.036)):
            v.append(BODY.place(us, np.full(len(us), y)) + BODY.normal(us, np.full(len(us), y)) * d)
            flat.append(np.c_[us, np.full(len(us), y)])
        m = len(us)
        for j in range(4):
            for k in range(m - 1):
                p, q, r, s = j * m + k, j * m + k + 1, (j + 1) * m + k, (j + 1) * m + k + 1
                f += [(p, q, r), (q, s, r)]
        p = Patch(np.concatenate(v), f)
        if (p.n * BODY.normal(np.full(len(p.v), (left + right) / 2), p.v[:, 1])).sum() < 0:
            p = Patch(p.v, p.f[:, ::-1])
        middle = (a + b) / 2
        on = marked and plan.MARKED[0] < middle < plan.MARKED[1]
        if on:
            p.uv = markings.body_place(np.concatenate(flat))
        rows["body" if on else "shutter"].append(p)
    for name, some in rows.items():
        if some:
            both(name, join(some))
    both("steel", BODY.edge(area, 0.04))


def body():
    side = BODY.side
    end = BODY.end
    whole = shapely.box(0, BODY.low, end, BODY.high)
    arch = shapely.Point(float(BODY.at_side(AXLES[1])), WHEEL).buffer(plan.ARCH + 0.02, quad_segs=24)
    lockers = [side([(a, low), (b, low), (b, high), (a, high)]) for a, b, low, high in LOCKERS]
    pump = shapely.box(0, PUMP[1], PUMP[0], PUMP[2])
    painted(BODY, whole.difference(shapely.union_all([arch, pump, *lockers])), markings.body_place)
    both("plain", BODY.lid(BODY.high, wall=0.04))
    for area in lockers:
        shutter(area)
        left, low, right, _ = area.bounds
        both("steel", BODY.panel(area.buffer(0.022, join_style="mitre").difference(area), 0.004))
        both("trim", BODY.panel(shapely.box((left + right) / 2 - 0.09, low + 0.03, (left + right) / 2 + 0.09, low + 0.055), -0.012))
    shutter(pump, marked=False)
    both("steel", BODY.panel(pump.buffer(0.022, join_style="mitre").difference(pump).intersection(whole), 0.004))
    # Mudguard lips.
    t = np.linspace(-0.18, np.pi + 0.18, 30)
    for sheet, z in ((CAB, AXLES[0]), (BODY, AXLES[1])):
        line = np.array([sheet.place(sheet.at_side(z + np.cos(a) * plan.ARCH), max(WHEEL + np.sin(a) * plan.ARCH, 0.40), 0.0) for a in t])
        both("trim", tube(line, 0.022, (1, 0, 0), sides=8, flat=1.4))
        hood = np.array([[0.62, WHEEL + np.sin(a) * plan.ARCH, z + np.cos(a) * plan.ARCH] for a in t])
        v = np.concatenate([line - [0.01, 0, 0], hood])
        n = len(t)
        f = [q for i in range(n - 1) for q in ((i, i + 1, n + i), (i + 1, n + i + 1, n + i))]
        p = Patch(v, f)
        middle = np.array([0.9, WHEEL, z])
        both("dark", p if ((middle - p.v) * p.n).sum() > 0 else p.reversed())
    # Tail lamps: red, amber and red again in a black case on each side, with a lamp that flashes blue over them.
    for y, name, tall in ((0.78, "tail", 0.10), (0.90, "brake", 0.10), (1.02, "amber", 0.08)):
        both(name, block((0.12, tall, 0.03), (1.10, y, -HALF - 0.022), 0.012))
    both("trim", block((0.16, 0.37, 0.03), (1.10, 0.895, -HALF - 0.008), 0.012))
    bar = parts._bar(both)
    bar("strobe", (1.08, 2.62, -HALF), (0, 0, -1), (0.20, 0.07), lens=6)
    bar("red", (1.06, 1.30, -HALF), (0, 0, -1), (0.12, 0.05), lens=4)
    for s in (0.50, -3.72):  # along the top edge, either side of the words
        bar("strobe", BODY.place(BODY.at_side(s), 2.615), (1, 0, 0), (0.19, 0.055), along=(0, 0, 1), lens=6)
    for s in (-3.6, -2.7, -0.7, 0.0, 0.5):
        both("amber", block((0.012, 0.03, 0.09), (1.245, 0.575, s), 0.004))
    for x, name in ((0.60, "strobe"), (0.34, "head")):
        at = CAB.place(CAB.at_front(x), 1.08, 0.004)
        bar(name, at, (0, 0, 1), (0.17, 0.055), lens=6)
    bar("strobe", CAB.place(CAB.at_side(3.40), 0.90), (1, 0, 0), (0.14, 0.04), along=(0, 0, 1), lens=5)
    # A step and a towing eye at the back, and what is underneath.
    add("tread", block((2.3, 0.05, 0.26), (0, 0.50, -HALF - 0.05), 0.01))
    add("dark", block((0.95, 0.30, 7.2), (0, 0.62, -0.05), 0.03), block((2.2, 0.25, 1.2), (0, 0.75, -0.1), 0.03), block((2.36, 1.9, 0.20), (0, 1.85, 0.72), 0.01))
    for z in AXLES:
        add("dark", tube([[-0.9, WHEEL, z], [0.9, WHEEL, z]], 0.09, sides=12), ball((0.42, 0.38, 0.42), (0, WHEEL, z)))
    both("trim", block((0.42, 0.40, 0.95), (0.95, 0.62, 0.02), 0.05))
    both("trim", block((0.05, 0.55, 0.36), (1.02, 0.50, -2.42), 0.01))  # mud flaps


def roof():
    """Ladders on a gantry, lockers and a rail along each side."""
    top = BODY.high + 0.04
    add("tread", skin.flat(shapely.box(-1.12, -3.75, 1.12, 0.55), top + 0.004))
    both("steel", tube([[1.13, top + 0.10, 0.5], [1.13, top + 0.10, -3.7]], 0.02, sides=8))
    for s in np.arange(-3.6, 0.6, 0.82):
        both("steel", tube([[1.13, top, s], [1.13, top + 0.10, s]], 0.014, (0, 0, 1), sides=6))
    ladder(0.50, top + 0.26, -3.98, 1.65, 0.62, 3)
    ladder(-0.58, top + 0.20, -3.90, 0.20, 0.46, 2)
    for s in (-3.3, 0.2):
        add("steel", block((2.1, 0.06, 0.08), (0, top + 0.16, s), 0.01))
        add("steel", block((0.06, 0.16, 0.08), (0.14, top + 0.08, s), 0.01), block((0.06, 0.16, 0.08), (-0.9, top + 0.08, s), 0.01), block((0.06, 0.16, 0.08), (0.9, top + 0.08, s), 0.01))
    add("shutter", block((0.40, 0.24, 1.9), (-0.10, top + 0.12, -1.5), 0.02))
    # The beam that brings the big ladder down at the back.
    for x in (0.14, 0.86):
        add("steel", tube([[x, top + 0.1, -3.45], [x, top + 0.02, -3.97], [x, top - 0.10, -4.00]], 0.022, sides=8))


def ladder(x, y, back, front, wide, sections):
    for k in range(sections):
        w = wide / 2 - 0.045 * k
        h = y + 0.075 * k
        ends = back + 0.10 * k, front - 0.12 * k
        for sign in (-1, 1):
            add("wood", block((0.030, 0.068, ends[1] - ends[0]), (x + sign * w, h, (ends[0] + ends[1]) / 2), 0.008))
        for s in np.arange(ends[0] + 0.2, ends[1] - 0.1, 0.30):
            add("wood", tube([[x - w, h, s], [x + w, h, s]], 0.013, sides=6))


# --- Lamps, letters and wheels ---------------------------------------------------------------------
def light_bar():
    """The police car's bar, made larger, on the cab, and one lamp at each corner of the back."""
    kit = {}
    parts.light_bar(lambda name, *p: kit.setdefault(name, []).extend(p))
    for name, some in kit.items():
        for p in some:
            if name == "trim" and p.v[:, 1].max() < 1.708:
                continue  # its feet are for roof rails
            q = Patch((p.v - [0, 1.742, -0.335]) * [1.60, 1.9, 1.35], p.f, p.n)
            add(name, q.moved([0, CAB.high + 0.17, 3.05]))
    add("trim", block((1.5, 0.05, 0.22), (0, CAB.high + 0.085, 3.05), 0.01))
    for side, lamp in ((-1, "lamp_left"), (1, "lamp_right")):
        at = np.array([side * 1.02, BODY.high + 0.13, -3.72])
        dome = lathe([(0.0, 0.17), (0.05, 0.165), (0.085, 0.13), (0.092, 0.0)], 28).turned([[0, 0, 1], [1, 0, 0], [0, 1, 0]]).moved(at - [0, 0.06, 0])
        add("clear", dome)
        add("trim", block((0.21, 0.05, 0.21), at - [0, 0.075, 0], 0.02))
        for k in range(8):
            a = k * np.pi / 4
            add(lamp, ball((0.03, 0.09, 0.03), at + [np.cos(a) * 0.045, 0.02, np.sin(a) * 0.045], detail=(8, 8)))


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
        lay("service", on_side(BODY, -1.60, 2.612, side))
        lay("door", on_side(CAB, 1.52, 1.10, side), 0.003)
    lay("fire", on_front(2.590))
    flat = lambda y, s, end: lambda a, up: (np.c_[a * -end, y + up, np.full(len(a), s)], np.tile([0.0, 0, end], (len(a), 1)))
    lay("back", flat(2.62, -HALF - 0.001, -1))
    lay("sign", flat(0.86, -HALF - 0.001, -1))
    for name, y, s, end in (("plate_front", 0.60, 3.862, 1), ("plate_rear", 0.62, -HALF - 0.022, -1)):
        add("trim", block((0.54, 0.13, 0.02), (0, y, s - 0.012 * end), 0.006))
        lay(name, flat(y, s, end))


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
        face = [(0.0, 0.055), (0.085, 0.055), (0.105, 0.045), (0.112, -0.035), (0.150, -0.040), (0.195, -0.040), (0.225, -0.050), (0.262, -0.055)]
        nuts, at = 0.170, -0.040
    else:
        face = [(0.0, 0.135), (0.060, 0.133), (0.085, 0.118), (0.095, 0.085), (0.150, 0.080), (0.195, 0.078), (0.225, 0.060), (0.262, 0.015)]
        nuts, at = 0.170, 0.079
    disc = creased(lathe(face, 48), 25)
    put("rim", disc if (disc.n[:, 0].sum() > 0) else disc.reversed())
    for i in range(10):
        a = i * 2 * np.pi / 10
        nut = creased(lathe([(0.0, 0.030), (0.012, 0.029), (0.016, 0.022), (0.016, 0.0)], 6), 30)
        put("chrome", nut.moved([at, np.cos(a) * nuts, np.sin(a) * nuts]))
        hole = lathe([(0.0, 0.0), (0.020, 0.0)], 14)
        hole = hole if hole.n[0, 0] > 0 else hole.reversed()
        b = a + np.pi / 10
        put("dark", hole.moved([at - (0.012 if back else 0.010), np.cos(b) * 0.228, np.sin(b) * 0.228]).moved([0.006, 0, 0]))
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
