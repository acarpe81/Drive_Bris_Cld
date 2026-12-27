"""Makes the ambulance: res://ambulance/car.glb, its markings.png and stretcher.glb. See the README for what it needs.

  python3 godot/tools/ambulance/build.py [grid in metres, 0.012 if left out]
"""
import importlib.util
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "../police_car")]
OUT = os.path.normpath(os.path.join(HERE, "../../ambulance"))

import livery
import mesh
import officer
import parts
import van  # gives the tools its own solid to cut
import marks
from mesh import Patch, ball, block, join, prism, outline, tube
from van import on_nose

_file = importlib.util.spec_from_file_location("police_build", os.path.join(HERE, "../police_car/build.py"))
police = importlib.util.module_from_spec(_file)
_file.loader.exec_module(police)

YELLOW = [0.79, 0.71, 0.034]
police.LOOKS.update({
    "body": (YELLOW, 0.30, 0.0), "plain": (YELLOW, 0.32, 0.0), "steel": ([0.26, 0.265, 0.275], 0.42, 0.55), "white": ([0.72, 0.74, 0.76], 0.35, 0.0),
    "bumper": ([0.022, 0.023, 0.025], 0.55, 0.0), "shell_lamp": ([0.46, 0.48, 0.50], 0.20, 0.80), "amber": ([0.62, 0.17, 0.010], 0.12, 0.0),
    "blue_glass": ([0.004, 0.045, 0.36], 0.06, 0.0, 0.62), "bulb": ([0.55, 0.57, 0.58], 0.10, 0.1), "safety": ([0.80, 0.62, 0.015], 0.40, 0.0),
    "handrail": ([0.76, 0.33, 0.015], 0.40, 0.0), "red_strip": ([0.4, 0.02, 0.02], 0.3, 0.0, 1, [1.0, 0.06, 0.05], 1.4), "teal": ([0.008, 0.125, 0.165], 0.55, 0.0),
    "slate": ([0.070, 0.074, 0.084], 0.6, 0.0), "blue_case": ([0.010, 0.050, 0.28], 0.45, 0.0), "orange_case": ([0.66, 0.085, 0.012], 0.5, 0.0), "bottle": ([0.72, 0.74, 0.75], 0.3, 0.0),
    "uniform": ([0.010, 0.040, 0.022], 0.9, 0.0), "vest": ([0.012, 0.046, 0.026], 0.85, 0.0),
    "lining": ([0.74, 0.76, 0.77], 0.45, 0.0), "floor": ([0.075, 0.105, 0.140], 0.6, 0.0), "cupboard": ([0.70, 0.72, 0.73], 0.4, 0.0),
    "tube_light": ([0.9, 0.95, 1.0], 0.3, 0.0, 1, [0.90, 0.96, 1.0], 2.2), "ramp": ([0.36, 0.37, 0.38], 0.42, 0.85),
    "mattress": ([0.008, 0.070, 0.095], 0.6, 0.0), "blanket": ([0.055, 0.21, 0.12], 0.95, 0.0), "pillow": ([0.72, 0.74, 0.75], 0.9, 0.0), "frame": ([0.020, 0.021, 0.023], 0.45, 0.3), "rubber": ([0.02, 0.02, 0.02], 0.8, 0.0),
})
police.CLEAR += ("blue_glass",)


def lamps(middle, both):
    """The blue corners and bars at the front and back of the roof, the lamps along the sides, on the grille and on the
    wings, and the round ones at the back. `both(name, patch)` puts one on each side, and the two sides take turns."""
    lamp_of = {-1: "lamp_left", 1: "lamp_right"}
    ahead = np.array([[1, 0, 0], [0, 1, 0], [0, 0, 1.0]])
    front, back = van.BOX_FRONT, van.BOX_BACK

    def leds(name, at, columns, rows, gap, way):
        """A block of small lamps that faces ahead (1) or back (-1)."""
        middle("led_case", block((columns * gap + 0.012, rows * gap + 0.012, 0.016), at, 0.004))
        for i in range(columns):
            for j in range(rows):
                middle(name, ball((gap * 0.66, gap * 0.66, 0.010), np.array(at) + [(i - (columns - 1) / 2) * gap, (j - (rows - 1) / 2) * gap, way * 0.010], detail=(6, 8)))

    # Over the cab: a deep blue panel at each corner, and a bar between them.
    for side in (-1, 1):
        panel = [(side * x, y) for x, y in ((0.868, 2.285), (1.100, 2.285), (1.100, 2.850), (0.735, 2.850))]
        middle("trim", mesh.creased(prism(outline(panel, 0.012).buffer(0.010), 0.035, ahead, (0, 0, front + 0.012)), 30))
        middle("blue_glass", mesh.creased(prism(outline(panel, 0.02).buffer(-0.012), 0.060, ahead, (0, 0, front + 0.056)), 30))
        leds(lamp_of[side], (side * 0.945, 2.590, front + 0.050), 2, 8, 0.036, 1)
        for x in (0.200, 0.500):
            leds(lamp_of[side], (side * x, 2.780, front + 0.075), 6, 2, 0.032, 1)
    bar = [(-0.722, 2.848), (0.722, 2.848), (0.665, 2.700), (-0.665, 2.700)]
    middle("trim", mesh.creased(prism(outline(bar).buffer(0.010), 0.050, ahead, (0, 0, front + 0.020)), 30))
    middle("blue_glass", mesh.creased(prism(outline(bar, 0.01).buffer(-0.010), 0.085, ahead, (0, 0, front + 0.082)), 30))

    # Over the back doors: a thin blue strip with a deep corner at each end, and a row of round lamps under it.
    middle("plain", block((1.92, 0.175, 0.060), (0, 2.772, back - 0.020), 0.02))
    middle("trim", block((1.66, 0.040, 0.150), (0, 2.876, back + 0.010), 0.008)); middle("blue_glass", block((1.68, 0.040, 0.150), (0, 2.912, back + 0.004), 0.016))
    for side in (-1, 1):
        corner = outline([(side * x, y) for x, y in ((1.150, 2.712), (0.965, 2.712), (0.835, 2.920), (1.085, 2.930), (1.150, 2.885))], 0.022)
        middle("trim", mesh.creased(prism(outline([(side * x, y) for x, y in ((1.156, 2.672), (0.955, 2.672), (0.800, 2.905), (1.130, 2.905), (1.156, 2.75))], 0.02), 0.330, ahead, (0, 0, back + 0.118)), 30))
        middle("blue_glass", mesh.creased(prism(corner, 0.350, ahead, (0, 0, back + 0.114)), 30))
        leds(lamp_of[side], (side * 1.040, 2.815, back - 0.050), 4, 4, 0.034, -1)
        for s in (back + 0.06, back + 0.20):
            middle("led_case", block((0.012, 0.13, 0.11), (side * 1.132, 2.815, s), 0.004))
            for i in range(3):
                for j in range(3):
                    middle(lamp_of[side], ball((0.010, 0.022, 0.022), (side * 1.142, 2.815 + (j - 1) * 0.036, s + (i - 1) * 0.034), detail=(6, 8)))

    def round_lamp(name, x, y, r, s):
        middle("trim", mesh.lathe([(r * 0.7, 0.020), (r + 0.004, 0.016), (r + 0.008, 0.0)], 28).turned(van.TO_BACK).moved((x, y, s)))
        lens = mesh.lathe([(0.0, 0.032), (r * 0.6, 0.030), (r * 0.92, 0.022), (r, 0.008)], 28).turned(van.TO_BACK).moved((x, y, s))
        middle(name, lens)

    for side in (-1, 1):
        flashing = "red_1" if side > 0 else "red_0"
        for x, name in ((0.878, flashing), (0.746, "amber"), (0.613, "red")):
            round_lamp(name, side * x, 2.782, 0.049, back - 0.050)
        middle("trim", block((0.172, 0.105, 0.040), (side * 0.205, 2.785, back - 0.062), 0.012))
        for i in range(8):
            middle("projector", ball((0.030, 0.034, 0.012), (side * 0.205 + (i % 4 - 1.5) * 0.037, 2.785 + (i // 4 - 0.5) * 0.045, back - 0.082), detail=(6, 10)))
        middle("plain", block((0.110, 0.120, 0.020), (side * 0.405, 2.782, back - 0.052), 0.012), block((0.170, 0.545, 0.050), (side * 1.030, 1.258, back - 0.012), 0.022))
        for y, name in ((1.456, "brake"), (1.326, "amber"), (1.195, "bulb"), (1.060, "tail")):
            round_lamp(name, side * 1.035, y, 0.047, back - 0.034)
        round_lamp("red", side * 1.030, 0.655, 0.034, back - 0.004)
    middle("white", block((0.090, 0.055, 0.090), (0.050, 2.800, back - 0.095), 0.012)); middle("trim", ball((0.05, 0.05, 0.05), (-0.03, 2.785, back - 0.080)))

    # Along the sides. Each side of the box has its own.
    side_lamp = parts._bar(lambda name, p: middle(name, p))
    for side, places in ((1, ((0.080, 2.735, 0.115, 0.105, "strobe_1"), (-1.300, 2.760, 0.200, 0.055, "projector"), (-2.670, 2.725, 0.100, 0.105, "strobe_0"))),
                         (-1, ((0.260, 2.768, 0.185, 0.050, "projector"), (-0.100, 2.768, 0.085, 0.045, "strobe_0"), (-2.400, 2.780, 0.200, 0.055, "projector"), (-2.765, 2.745, 0.150, 0.105, "strobe_1")))):
        for s, y, wide, high, name in places:
            middle("trim", block((0.030, high + 0.030, wide + 0.030), (side * (van.WIDE + 0.008), y, s), 0.012))
            for i in range(4):
                for j in range(1 if high < 0.08 else 3):
                    middle(name, ball((0.012, high * (0.72 if high < 0.08 else 0.26), wide * 0.20), (side * (van.WIDE + 0.025), y + (0 if high < 0.08 else (j - 1) * high * 0.31), s + (i - 1.5) * wide * 0.24), detail=(6, 8)))
        middle("white" if side < 0 else "trim", ball((0.05, 0.075, 0.075), (side * (van.WIDE + 0.004), 2.715, (0.540 if side < 0 else -2.870)), detail=(12, 16)))
    bar = parts._bar(both)
    out = lambda at: van.shape.normals(at[None])[0]
    van.use(van.cab)
    bar("strobe", on_nose(0.440, 0.970) + [0, 0, 0.006], (0, 0.05, 1), (0.125, 0.032), lens=5)
    at = van.on_side(2.610, 0.930)
    bar("strobe", at, out(at), (0.100, 0.040), along=(0, 0, 1), lens=4)
    bar("head", van.on_front(van.around(np.array([[0.800, 0, 2.89]]))[0], 0.940) - [0.02, 0, 0.058], (0.3, 0, 1), (0.080, 0.050), lens=2)
    # A lamp on each shoulder of the cab's roof.
    at = van.on_side(0.970, 2.415)
    both("alloy", block((0.030, 0.120, 0.150), at, 0.012)); both("projector", block((0.014, 0.085, 0.110), at + [0.014, 0, 0], 0.01))


def roof(middle):
    """A white dome, the air conditioning and the aerials."""
    middle("white", mesh.lathe([(0.0, 0.075), (0.075, 0.068), (0.095, 0.040), (0.100, 0.0)], 32).turned(van.UPWARDS).moved((0.10, van.TOP, 0.10)))
    middle("trim", block((0.90, 0.060, 0.42), (0, van.TOP + 0.030, -0.45), 0.02), block((0.55, 0.050, 0.55), (0, van.TOP + 0.020, -2.05), 0.02))
    for x, long in ((0.32, 0.36), (-0.32, 0.26)):
        at = np.array([x, van.TOP, -1.75])
        middle("trim", tube(np.array([at + [0, t * long, -0.35 * long * t * t] for t in np.linspace(0, 1, 8)]), 0.004, (0, 0, 1), sides=6), ball((0.06, 0.05, 0.06), at))


def behind(middle):
    """What is under the back doors: the frame, the step and the guard."""
    back = van.BOX_BACK
    middle("trim", block((1.036, 0.170, 0.014), (0.411, 0.690, back - 0.002), 0.004), block((1.98, 0.235, 0.05), (0, 0.480, back + 0.05), 0.01), block((0.90, 0.20, 2.2), (0, 0.42, -1.9), 0.02))
    middle("trim", block((0.830, 0.062, 0.250), (-0.580, 0.372, back - 0.105), 0.022)); middle("ramp", block((0.780, 0.010, 0.210), (-0.580, 0.403, back - 0.105), 0.004))
    middle("trim", block((1.96, 0.186, 0.022), (0, 0.235, back + 0.085), 0.004))
    middle("letters", marks.panel("guard", (0, 0.235, back + 0.0735)))
    for x in (-0.62, -0.38):
        middle("trim", block((0.04, 0.05, 0.30), (x, 0.34, back + 0.02), 0.008))
    for x in (0.045, 0.565, 0.865):
        middle("bumper", block((0.070, 0.500, 0.050), (x, 0.545, back - 0.030), 0.008))


def stowed(middle):
    """The tail lift, folded up against the right-hand door."""
    back = van.BOX_BACK
    for x in (-0.100, 0.895):
        middle("plain", block((0.072, 1.780, 0.105), (x, 1.665, back - 0.075), 0.010))
        for y in np.arange(0.88, 2.50, 0.20):
            middle("trim", ball((0.018, 0.018, 0.010), (x, y, back - 0.128), detail=(6, 10)))
    middle("alloy", block((0.945, 1.670, 0.050), (0.3975, 1.655, back - 0.075), 0.006), block((0.960, 0.100, 0.060), (0.3975, 2.540, back - 0.075), 0.008), block((1.080, 0.066, 0.110), (0.396, 0.745, back - 0.075), 0.008))
    middle("letters", marks.panel("lift", (0.3975, 1.655, back - 0.1010)))
    middle("trim", block((1.090, 0.026, 0.140), (0.3975, 2.610, back - 0.075), 0.008))
    for x in (-0.03, 0.40, 0.85):
        middle("dark", block((0.10, 0.024, 0.020), (x, 2.622, back - 0.148), 0.006))
    lean = 0.055
    middle("alloy", block((0.762, 0.617, 0.036), (0.4735, 1.157, back - 0.150), 0.006, tilt=-lean))
    middle("letters", marks.panel("flap", (0.4735, 1.157, back - 0.1690), tilt=-lean))
    middle("trim", tube(np.array([[0.10, 0.640, back - 0.10], [0.80, 0.640, back - 0.10]]), 0.024, (0, 1, 0), sides=10), tube(np.array([[0.05, 0.775, back - 0.15], [0.26, 0.775, back - 0.15]]), 0.034, (0, 1, 0), sides=12), block((0.68, 0.034, 0.05), (0.47, 0.828, back - 0.15), 0.006))
    for x in (0.25, 0.73):
        middle("trim", block((0.036, 0.200, 0.060), (x, 0.715, back - 0.115), 0.008))


def cab(middle):
    """The police car's seats, dashboard and driver, moved to where a van has them, and a wall behind them."""
    by = np.array([0.05, 0.40, 1.36])

    def moved(name, *found):
        for p in found:
            q = p.moved(by * [np.sign(round(p.v[:, 0].mean(), 2)), 1, 1])
            if q.v[:, 2].min() > 0.66 and np.ptp(q.v[:, 2]) < 1.4:
                middle(name, q)

    parts.cabin(moved)
    officer.sit(moved)
    middle("inside", mesh.creased(prism(outline([(side * (float(van._SIDES(y)) - 0.012), y) for side, ys in ((1, np.linspace(0.55, 2.5, 14)), (-1, np.linspace(2.5, 0.55, 14))) for y in ys]), 0.03, np.eye(3), (0, 0, 0.66)), 30), block((1.78, 0.03, 1.30), (0, 0.84, 1.32), 0.005), block((1.40, 0.02, 0.50), (0, 2.26, 0.94), 0.005))


HINGE = {-1: van.DOORWAY[0], 1: van.DOORWAY[1]}


def turned_out(p, degrees, side):
    """A back door swung open on its hinges."""
    if side < 0:
        return turned_out(p.mirrored(), degrees, 0).mirrored()
    a = np.radians(degrees)
    hinge = np.array([HINGE[1] if side else -HINGE[-1], 0, van.BOX_BACK - 0.010])
    m = np.array([[np.cos(a), 0, -np.sin(a)], [0, 1, 0], [np.sin(a), 0, np.cos(a)]])
    return Patch(p.v - hinge, p.f, p.n, p.uv).turned(m).moved(hinge)


def inner_side(door, side):
    """What shows of an open door from inside the van: its lining and edges, a handle and a red warning lamp."""
    leaf = join([Patch(p.v, p.f, p.n) for name in ("body", "gloss", "privacy") for p in door.get(name, [])])
    a, b = (van.DOORWAY[0], van.SEAM) if side < 0 else (van.SEAM, van.DOORWAY[1])
    low, high = van.DOORWAY[2:]
    middle, s = (a + b) / 2, van.BOX_BACK
    found = {"trim": [mesh.walls(leaf, np.tile([0, 0, 0.055], (len(leaf.v), 1)))]}
    found["plain"] = [block((b - a, high - low, 0.012), (middle, (low + high) / 2, s + 0.052), 0.003)]
    found["lining"] = [block((b - a - 0.09, high - low - 0.09, 0.012), (middle, (low + high) / 2, s + 0.060), 0.004)]
    free = b - 0.13 if side < 0 else a + 0.13  # near the edge that swings
    found["red_strip"] = [block((0.022, 0.62, 0.014), (free, 1.35, s + 0.070), 0.005)]
    found["safety"] = [tube(np.array([[middle - 0.14, 1.75, s + 0.105], [middle + 0.14, 1.75, s + 0.105]]), 0.014, (0, 1, 0), sides=8)] + [block((0.026, 0.05, 0.05), (middle + d, 1.75, s + 0.085), 0.008) for d in (-0.14, 0.14)]
    found["dark"] = [block((b - a) * np.array([0.5, 0, 0]) + [0, 0.06, 0.012], (middle, low + 0.13, s + 0.068), 0.004)]
    if side < 0:
        found["gloss"] = [block((0.56, 0.75, 0.006), (middle, 2.21, s + 0.068), 0.02)]
    return found


def back_room(middle):
    """The part for the patient, seen through the open doors."""
    low, high, wide, front, back = van.FLOOR, 2.74, 1.03, 0.50, van.BOX_BACK + 0.02
    long, mid = front - back, (front + back) / 2
    middle("floor", block((wide * 2, 0.04, long), (0, low - 0.02, mid), 0.004))
    face = lambda a, b, c, d, way: _quad([a, b, c, d], way)
    for x in (-wide, wide):
        middle("lining", face((x, low, back), (x, low, front), (x, high, front), (x, high, back), (-x, 0, 0)))
    middle("lining", face((-wide, low, front), (wide, low, front), (wide, high, front), (-wide, high, front), (0, 0, -1)))
    middle("lining", face((-wide, high, back), (wide, high, back), (wide, high, front), (-wide, high, front), (0, -1, 0)))
    for x in (-0.965, 0.965):  # the frame of the doorway
        middle("lining", block((0.09, high - low, 0.05), (x, (high + low) / 2, back + 0.03), 0.004))
    middle("lining", block((wide * 2, 0.09, 0.05), (0, high - 0.03, back + 0.03), 0.004))
    for s in (-2.45, -1.65, -0.85, -0.05):  # square lamps in the ceiling
        middle("tube_light", block((0.52, 0.02, 0.46), (0, high - 0.010, s), 0.01))
    middle("safety", tube(np.array([[-0.42, high - 0.09, -2.7], [-0.42, high - 0.09, 0.2]]), 0.016, (1, 0, 0), sides=8))
    for x in (-0.36, 0.0, 0.36):  # tracks for the stretcher
        middle("alloy", block((0.030, 0.008, 2.6), (x, low + 0.003, -1.45), 0.003))
    # Tall cupboards on the driver's side, with teal edges and catches.
    teal = lambda size, at: middle("teal", block(size, at, 0.004))
    for i, s in enumerate((-2.63, -1.83)):
        middle("cupboard", block((0.44, 0.92, 0.76), (0.80, 2.27, s), 0.012), block((0.44, 0.80, 0.76), (0.80, 1.40, s), 0.012))
        middle("slate", block((0.445, 0.22, 0.77), (0.80, low + 0.11, s), 0.008))
        teal((0.45, 0.028, 0.77), (0.80, 1.815, s)); teal((0.45, 0.022, 0.77), (0.80, 2.735 if i else 2.30, s))
        middle("dark", block((0.006, 0.78, 0.008), (0.578, 1.40, s), 0.002), block((0.006, 0.88, 0.008), (0.578, 2.27, s), 0.002))
        for d in (-0.05, 0.05):
            teal((0.014, 0.085, 0.045), (0.575, 1.42, s + d)); teal((0.014, 0.085, 0.045), (0.575, 2.15, s + d))
    middle("cupboard", block((0.40, 0.55, 1.30), (0.82, 2.44, -0.70), 0.012), block((0.46, 0.85, 1.30), (0.79, low + 0.425, -0.70), 0.012))
    teal((0.47, 0.026, 1.31), (0.79, low + 0.862, -0.70)); teal((0.41, 0.022, 1.31), (0.82, 2.165, -0.70))
    # What hangs on the walls: a screen, the heart monitor on its bracket, bags and a red box.
    middle("trim", block((0.05, 0.26, 0.24), (0.98, 1.98, -0.85), 0.015), block((0.30, 0.34, 0.05), (0.20, 1.95, front - 0.03), 0.015))
    middle("screen", block((0.24, 0.25, 0.012), (0.20, 1.96, front - 0.062), 0.006))
    middle("cloth", block((0.52, 0.34, 0.16), (-0.22, 1.42, front - 0.10), 0.05)); middle("blue_case", block((0.22, 0.31, 0.12), (-0.22, 1.42, front - 0.20), 0.03)); middle("screen", block((0.15, 0.17, 0.012), (-0.22, 1.47, front - 0.265), 0.006))
    middle("orange_case", block((0.36, 0.19, 0.18), (0.36, low + 0.99, -0.20), 0.025)); middle("dark", mesh.lathe([(0.0, 0.0), (0.055, -0.004), (0.060, -0.012)], 20).turned(van.TO_BACK).moved((0.30, low + 0.99, -0.296)))
    middle("lining", block((0.60, 1.62, 0.03), (-0.62, low + 0.81, front - 0.02), 0.01)); teal((0.62, 0.028, 0.034), (-0.62, low + 1.70, front - 0.03))
    # A seat against the near side, folded up, and gas bottles.
    middle("teal", block((0.14, 0.44, 0.46), (-0.90, low + 0.62, -1.75), 0.05), block((0.13, 0.62, 0.44), (-0.93, low + 1.18, -1.75), 0.05), block((0.10, 0.18, 0.28), (-0.93, low + 1.62, -1.75), 0.04))
    middle("bottle", mesh.lathe([(0.0, 0.26), (0.03, 0.25), (0.075, 0.18), (0.08, -0.26), (0.0, -0.27)], 24).turned(van.UPWARDS).moved((-0.86, low + 0.30, -2.55)))


LIFT = (-0.33, 0.73)  # the sides of the platform when it is down
LIFT_FROM, LIFT_TO = van.BOX_BACK - 0.09, van.BOX_BACK - 1.84
LIFT_TOP = 0.06


def lift():
    """The lowered platform, which the game raises, with its rail."""
    made = {}
    middle = lambda name, *p: made.setdefault(name, []).extend(p)
    left, right = LIFT
    x, long, s = (left + right) / 2, LIFT_FROM - LIFT_TO, (LIFT_FROM + LIFT_TO) / 2
    middle("ramp", block((right - left - 0.06, 0.036, long), (x, LIFT_TOP - 0.018, s), 0.004))
    for d in np.arange(LIFT_TO + 0.08, LIFT_FROM, 0.085):
        middle("steel", block((right - left - 0.09, 0.003, 0.010), (x, LIFT_TOP + 0.001, d), 0.001))
    for side in LIFT:
        middle("safety", block((0.045, 0.115, long), (side, LIFT_TOP + 0.012, s), 0.008))
        middle("red", block((0.049, 0.030, long * 0.86), (side, LIFT_TOP + 0.014, s), 0.004))
    middle("alloy", block((right - left, 0.022, 0.24), (x, 0.030, LIFT_TO - 0.105), 0.004, tilt=0.17), block((right - left, 0.030, 0.10), (x, LIFT_TOP - 0.006, LIFT_FROM + 0.03), 0.004))
    foot = np.array([[left, LIFT_TOP, LIFT_FROM - 0.10], [left, 0.96, LIFT_FROM - 0.10], [left, 1.00, LIFT_FROM - 0.16], [left, 0.94, LIFT_FROM - 0.92], [left, 0.86, LIFT_FROM - 0.98], [left, 0.62, LIFT_FROM - 0.98], [left, 0.55, LIFT_FROM - 0.90], [left, 0.58, LIFT_FROM - 0.28], [left, 0.50, LIFT_FROM - 0.22], [left, LIFT_TOP, LIFT_FROM - 0.22]])
    middle("handrail", tube(mesh.smooth_line(mesh.resample(foot, 0.03), 4), 0.024, (1, 0, 0), sides=10))
    for a in (0.10, 0.62):
        middle("bumper", block((0.060, 0.050, 0.30), (a, LIFT_TOP - 0.030, LIFT_FROM + 0.05), 0.008))
    return {name: police.tidy(join([Patch(p.v, p.f, p.n) for p in found])) for name, found in made.items()}


def _quad(points, way):
    p = Patch(points, [(0, 1, 2), (0, 2, 3)])
    return p if p.n[0] @ np.array(way, float) > 0 else p.reversed()


def stretcher():
    """A trolley, 1.95 m long, with the head end at the back (-s) and its wheels on the ground."""
    made = {}
    add = lambda name, *p: made.setdefault(name, []).extend(p)
    top = 0.80
    for x in (-0.27, 0.27):
        add("frame", tube(np.array([[x, top - 0.05, -0.95], [x, top - 0.05, 0.95]]), 0.018, (1, 0, 0), sides=8))
        add("frame", tube(np.array([[x * 0.9, top - 0.05, 0.62], [x * 0.9, 0.17, -0.62]]), 0.015, (1, 0, 0), sides=8), tube(np.array([[x * 0.9, top - 0.05, -0.62], [x * 0.9, 0.17, 0.62]]), 0.015, (1, 0, 0), sides=8))
        add("frame", tube(np.array([[x, 0.17, -0.70], [x, 0.17, 0.70]]), 0.015, (1, 0, 0), sides=8))
        add("steel", tube(np.array([[x * 1.12, top + 0.02, -0.30], [x * 1.12, top + 0.20, -0.26], [x * 1.12, top + 0.20, 0.34], [x * 1.12, top + 0.02, 0.38]]), 0.010, (1, 0, 0), sides=6))
        for s in (-0.70, 0.70):
            add("rubber", mesh.lathe([(0.0, 0.020), (0.070, 0.020), (0.078, 0.012), (0.078, -0.012), (0.070, -0.020), (0.0, -0.020)], 24).moved([x, 0.08, s]))
            add("steel", block((0.05, 0.10, 0.03), (x, 0.13, s), 0.008))
    for s in (-0.95, 0.95):
        add("frame", tube(np.array([[-0.27, top - 0.05, s], [0.27, top - 0.05, s]]), 0.018, (0, 1, 0), sides=8))
        add("rubber", tube(np.array([[-0.20, top + 0.02, s * 1.09], [0.20, top + 0.02, s * 1.09]]), 0.016, (0, 1, 0), sides=8))
        for x in (-0.2, 0.2):
            add("steel", tube(np.array([[x, top - 0.05, s], [x, top + 0.02, s * 1.09]]), 0.012, (1, 0, 0), sides=6))
    add("mattress", block((0.54, 0.09, 1.86), (0, top, 0), 0.035))
    add("pillow", block((0.40, 0.09, 0.28), (0, top + 0.075, -0.78), 0.04))
    # The blanket lies over the patient's legs, whom the game puts under it.
    s = np.linspace(-0.28, 0.93, 26)
    x = np.linspace(-1, 1, 25)
    v = np.array([[a * 0.30, top + 0.055 + (0.175 + 0.02 * np.cos(b * 7)) * np.sqrt(max(0, 1 - abs(a) ** 3.2)) * (1 - 0.45 * np.clip((b - 0.1) / 0.8, 0, 1)) - 0.10 * (abs(a) > 0.95), b] for b in s for a in x])
    k = len(x)
    f = [t for i in range(len(s) - 1) for j in range(k - 1) for t in ((i * k + j, i * k + j + 1, (i + 1) * k + j), (i * k + j + 1, (i + 1) * k + j + 1, (i + 1) * k + j))]
    p = Patch(v, f)
    add("blanket", p if p.n[k * 12 + 12, 1] > 0 else p.reversed())
    for b in (0.02, 0.55):
        add("rubber", block((0.60, 0.008, 0.05), (0, top + 0.055 + 0.185 * (1 - 0.45 * np.clip((b - 0.1) / 0.8, 0, 1)), b), 0.003))
    return {name: police.tidy(join([Patch(p.v, p.f, p.n) for p in found])) for name, found in made.items()}


def gather(grid):
    """The parts that never change, those of the shut back doors, those that show when they are open, the lift, and
    then the wheels. Each is {material: patch}."""
    half, whole, box, doors = van.build(grid, police.thin)
    car, shut, opened = {}, {}, {}
    into = lambda kit: lambda name, *p: kit.setdefault(police.SAME.get(name, name), []).extend(p)

    def both(name, p):
        turns = name in police.TAKE_TURNS
        into(car)(name + "_1" if turns else name, p)
        into(car)(name + "_0" if turns else name, p.mirrored())

    middle = into(car)
    for name in ("trim", "glass", "gloss"):
        half[name] = [police.thin(p, 0.14) if len(p.f) > 2500 and np.abs(van.cab(*p.v.T)).max() < 0.01 else p for p in half[name]]
    for name, found in half.items():
        for p in found:
            middle(name, p, p.mirrored())
    for found in (whole, box):
        for name, patches in found.items():
            middle(name, *patches)
    # The bodywork round the cab, seen from inside through the windows.
    for p in half["body"] + half["gloss"]:
        at = p.v[p.f].mean(1)
        near = Patch(p.v, p.f[(at[:, 2] > 0.68) & (at[:, 1] > 1.30)], p.n).tidy()
        if len(near.f):
            middle("inside", near.pushed(-0.03).reversed(), near.pushed(-0.03).reversed().mirrored())
    lamps(middle, both)
    roof(middle)
    behind(middle)
    cab(middle)
    back = van.BOX_BACK
    for side, door in doors.items():
        found = dict(door)
        found["body"] = [q for p in door["body"] for q in marks.place(p)]
        if side < 0:
            found["letters"] = [marks.panel("number", (-0.735, 2.560, back - 0.0015)), marks.panel("maker", (-0.755, 1.750, back - 0.0015))]
        for name, patches in found.items():
            into(shut)(name, *patches)
            into(opened)(name, *[turned_out(p, 100, side) for p in patches])
        for name, patches in inner_side(door, side).items():
            into(opened)(name, *[turned_out(p, 100, side) for p in patches])
    stowed(into(shut))
    back_room(into(opened))
    car["body"] = [q for p in car["body"] for q in marks.place(p)]
    at = on_nose(0.0, 0.485)
    middle("letters", marks.panel("plate_front", at + [0, 0, 0.022], 1), marks.panel("plate_rear", (-0.500, 0.494, back - 0.0145)))
    middle("trim", block((0.545, 0.132, 0.034), at + [0, 0, 0.004], 0.008), block((0.560, 0.134, 0.026), (-0.500, 0.494, back + 0.0), 0.008))
    keep = lambda kit: {name: police.tidy(join([Patch(p.v, p.f, p.n, p.uv if name in ("body", "letters") else None) for p in found])) for name, found in kit.items()}
    wheels = [[{k: police.tidy(join(v)) for k, v in d.items()} for d in van.wheel(rear)] for rear in (False, True)]
    return keep(car), keep(shut), keep(opened), lift(), wheels


def shaded(car, extra, only=None):
    """How much light gets to each point. Large flat things have only a few points, at their corners, where it would be
    dark, so they get less of it."""
    light = police.openness(car, extra, only=only)
    for name in light:
        least = {"letters": 1.0, "shell_lamp": 0.75, "lining": 0.65, "cupboard": 0.65, "teal": 0.6, "slate": 0.6, "floor": 0.6, "ramp": 0.6}.get(name, 0.0)
        light[name] = least + (1 - least) * light[name]
    for name in ("body", "privacy", "rubber_edge"):  # the box's flat sides
        if name in light:
            flat = np.abs((only or car)[name].n).max(axis=1) > 0.99995
            light[name][flat] = 1.0
    return light


def main():
    os.makedirs(OUT, exist_ok=True)
    marks.draw(os.path.join(OUT, "markings.png"))
    car, shut, opened, platform, wheels = gather(float(sys.argv[1]) if len(sys.argv) > 1 else 0.012)
    places = [(x * out, z, kind) for z, out, kind in ((van.FRONT, 0.855, 0), (van.REAR, 0.895, 1)) for x in (-1, 1)]
    tyres = [(wheels[kind][0]["tyre"] if x > 0 else wheels[kind][0]["tyre"].mirrored()).moved([x, van.WHEEL, z]) for x, z, kind in places]
    doors = [p for k, p in shut.items() if k not in police.CLEAR]
    light = shaded(car, tyres + doors)
    around = tyres + [p for k, p in car.items() if k not in police.CLEAR]

    glb = police.Glb()
    glb.node("Model")
    shell = [glb.node(name, mesh=glb.model(name, p, light[name])) for name, p in sorted(car.items())]
    for kit, found in (("DoorsShut", shut), ("DoorsOpen", opened), ("Lift", platform)):  # the game shows the first, or the others
        light = shaded(found, around if kit != "Lift" else [], only=found)
        shell.append(glb.node(kit, [glb.node(f"{kit}_{name}", mesh=glb.model(f"{kit}_{name}", p, light[name], name)) for name, p in sorted(found.items())]))
    children = [glb.node("Body", shell)]
    count = sum(len(p.f) for p in [*car.values(), *shut.values()])
    for i, (x, z, kind) in enumerate(places):
        parts_ = {**{"t " + k: p for k, p in wheels[kind][0].items()}, **{"s " + k: p for k, p in wheels[kind][1].items()}}
        light = police.openness(parts_, [], reach=0.2)
        made = {k: glb.node(k[2:], mesh=glb.model(k[2:], p if x > 0 else p.mirrored(), light[k])) for k, p in parts_.items()}
        count += sum(len(p.f) for p in parts_.values())
        tyre = glb.node("Tyre%d" % i, [n for k, n in made.items() if k[0] == "t"])
        children.append(glb.node("Hub%d" % i, [tyre, *[n for k, n in made.items() if k[0] == "s"]], translation=[x, van.WHEEL, -z]))
    glb.doc["nodes"][0]["children"] = children
    glb.write(os.path.join(OUT, "car.glb"))
    print(f"{count} triangles in the ambulance, {len(glb.bytes) / 1e6:.1f} MB")

    bed = police.Glb()
    bed.node("Stretcher")
    found = stretcher()
    light = police.openness(found, [])
    bed.doc["nodes"][0]["children"] = [bed.node(name, mesh=bed.model(name, p, light[name])) for name, p in found.items()]
    bed.write(os.path.join(OUT, "stretcher.glb"))


if __name__ == "__main__":
    main()
