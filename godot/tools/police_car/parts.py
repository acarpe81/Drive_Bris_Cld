"""What is bolted to the police car: wheels, light bar, lamps, plates, seats and the officer."""
import numpy as np

import mesh
import shape
from body import on_nose, on_side, on_tail, on_top
from mesh import Patch, ball, block, creased, join, lathe, outline, prism, sweep, tube

FACE_BACK = np.array([[-1, 0, 0], [0, 1, 0], [0, 0, -1.0]])
FACE_AHEAD = np.array([[1, 0, 0], [0, 1, 0], [0, 0, 1.0]])


# --- Wheels ----------------------------------------------------------------------------------------
def _arm(points, angle):
    """An outline given as (along the spoke, across it), turned to its place on the wheel."""
    c, s = np.cos(angle), np.sin(angle)
    return [(a * c - b * s, a * s + b * c) for a, b in points]


def _blade(area, face, depth, rim=0.0025):
    """A bright cut face at x = `face(r)` with dark sides reaching `depth` further in."""
    tri = mesh.shapely.constrained_delaunay_triangles(area.segmentize(0.012))
    xy, f = [], []
    for t in tri.geoms:
        c = mesh.shapely.get_coordinates(t)[:3]
        k = len(xy)
        xy += c.tolist()
        f.append((k, k + 1, k + 2))
    xy = np.array(xy)
    r = np.hypot(*xy.T)
    front = Patch(np.c_[face(r), xy], f)
    if front.n[0, 0] < 0:
        front = Patch(front.v, front.f[:, ::-1])
    loop = np.array(area.segmentize(0.012).exterior.coords)
    x = face(np.hypot(*loop.T))
    top, low = np.c_[x, loop], np.c_[x - depth, loop + (loop - np.array(area.centroid.coords)) * 0.06]
    v, g = [], []
    for i in range(len(loop) - 1):
        k = len(v)
        v += [top[i], top[i + 1], low[i + 1], low[i]]
        g += [(k, k + 1, k + 2), (k, k + 2, k + 3)]
    side = Patch(v, g)
    middle = np.array(area.centroid.coords)[0]
    if ((side.v[:, 1:] - middle) * side.n[:, 1:]).sum() < 0:
        side = side.reversed()
    return front, creased(side, 40)


def wheel(radius=shape.WHEEL, width=0.235):
    """The right-hand wheel, x outwards from its middle. Returns (turning parts, still parts)."""
    turning, still = {}, {}
    add = lambda name, *p: turning.setdefault(name, []).extend(p)
    w = width / 2
    rim = 0.262
    tyre = [(rim - 0.004, w - 0.020), (rim + 0.006, w - 0.008), (rim + 0.014, w - 0.004), (rim + 0.035, w + 0.006), (rim + 0.055, w + 0.009), (rim + 0.075, w + 0.005), (radius - 0.022, w - 0.006), (radius - 0.010, w - 0.015), (radius - 0.0035, w - 0.028)]
    add("tyre", lathe(mesh.smooth_line(tyre, 2), 72), lathe(mesh.smooth_line([(r, -x) for r, x in tyre], 2)[::-1], 72))
    # Tread: ribs with deep grooves between them, cut across at the shoulders.
    edge = w - 0.028
    ribs = []
    for a, b in ((-edge, -0.062), (-0.052, -0.018), (-0.009, 0.009), (0.018, 0.052), (0.062, edge)):
        bow = lambda x: radius - 0.0035 * (x / edge) ** 2
        ribs += [(radius - 0.011, a), (bow(a) - 0.001, a + 0.0005), (bow((a + b) / 2), (a + b) / 2), (bow(b) - 0.001, b - 0.0005), (radius - 0.011, b)]
    add("tyre", creased(lathe(ribs, 96), 30))
    for i in range(72):
        t = i * 2 * np.pi / 72
        for side in (-1, 1):
            x = np.linspace(0.066, edge + 0.016, 5)
            line = np.stack([side * x, *(np.array([np.cos(t + (x - 0.066) * 1.2 * side), np.sin(t + (x - 0.066) * 1.2 * side)]) * (radius - 0.0005 - 0.0035 * (x / edge) ** 2 - np.maximum(x - edge, 0) * 0.55))], 1)
            add("groove", mesh.ribbon(line, np.c_[np.zeros(5), line[:, 1:] / radius], 0.0035, 0.0006))
    # Raised rings on the tyre wall.
    for r, x in ((rim + 0.022, w + 0.0025), (radius - 0.034, w + 0.0015)):
        add("tyre", lathe([(r - 0.0015, x - 0.001), (r, x + 0.0015), (r + 0.0015, x - 0.001)], 72))
    # Rim: a bright outer ring, a dark barrel behind.
    add("alloy", creased(lathe([(rim - 0.010, w - 0.013), (rim - 0.008, w - 0.009), (rim - 0.001, w - 0.008), (rim + 0.001, w - 0.012)], 72), 30))
    add("pocket", lathe([(rim - 0.018, -w + 0.02), (rim - 0.026, -0.02), (rim - 0.030, w - 0.045), (rim - 0.010, w - 0.013)], 72))

    face = lambda r: w - 0.030 + 0.020 * np.clip((r - 0.05) / 0.20, 0, 1) ** 1.6
    dark = lambda r: face(r) - 0.009
    for i in range(5):
        t = i * 2 * np.pi / 5 + np.pi / 2
        far = rim - 0.008
        long = outline(_arm([(0.048, -0.006), (0.085, -0.014), (0.125, -0.018), (far, -0.034), (far + 0.002, -0.001), (0.125, 0.008), (0.085, 0.002), (0.048, 0.006)], t))
        short = outline(_arm([(0.118, 0.026), (0.165, 0.030), (far, 0.034), (far - 0.004, 0.062), (0.165, 0.043)], t))
        back = outline(_arm([(0.030, -0.034), (0.075, -0.024), (0.125, -0.024), (far + 0.004, -0.040), (far, 0.070), (0.165, 0.049), (0.115, 0.036), (0.075, 0.036), (0.030, 0.040)], t))
        for area in (long, short):
            front, side = _blade(area, face, 0.012)
            add("alloy", front)
            add("pocket", side)
        add("pocket", *_blade(back, dark, 0.030))
        nut = _arm([(0.054, 0.0)], t + 0.55)[0]
        add("pocket", creased(lathe([(0.0, w - 0.010), (0.007, w - 0.011), (0.0095, w - 0.016), (0.0095, w - 0.040)], 6).moved([0, *nut]), 30))
    add("pocket", creased(lathe([(0.030, w - 0.027), (0.066, w - 0.034), (0.074, w - 0.060)], 40), 40))
    add("gloss", creased(lathe([(0.0, w - 0.013), (0.024, w - 0.014), (0.0275, w - 0.018), (0.0275, w - 0.036)], 32), 40))
    add("alloy", lathe([(0.0205, w - 0.0135), (0.0225, w - 0.0115), (0.0245, w - 0.0140)], 32))

    # The brake stays still while the wheel turns.
    keep = lambda name, *p: still.setdefault(name, []).extend(p)
    keep("disc", creased(lathe([(0.075, 0.034), (0.085, 0.026), (0.170, 0.026), (0.170, 0.002), (0.085, 0.002)], 64), 30))
    keep("caliper", creased(lathe([(0.112, 0.052), (0.170, 0.054), (0.186, 0.040), (0.186, -0.02), (0.112, -0.02)], 48), 30))
    p = still["caliper"][0]
    a = np.arctan2(p.v[:, 2], p.v[:, 1])
    centre = a[p.f[:, 0]]
    near = np.abs(np.angle(np.exp(1j * (centre + np.pi / 2 - 0.15)))) < 0.52
    still["caliper"] = [Patch(p.v, p.f[near], p.n).tidy()]
    keep("dark", lathe([(0.0, -0.045), (rim - 0.03, -0.045)], 32))
    return turning, still


# --- Lights ----------------------------------------------------------------------------------------
def light_bar(middle):
    """A slim bar on feet that clamp to the roof rails, with a row of LED blocks each side."""
    y, s = 1.742, -0.335
    wide, deep = 1.235, 0.285
    corner = [(-wide / 2, -0.075), (-wide / 2 + 0.03, -deep / 2 + 0.02), (-wide / 2 + 0.12, -deep / 2), (wide / 2 - 0.12, -deep / 2), (wide / 2 - 0.03, -deep / 2 + 0.02), (wide / 2, -0.075), (wide / 2, 0.075), (wide / 2 - 0.03, deep / 2 - 0.02), (wide / 2 - 0.12, deep / 2), (-wide / 2 + 0.12, deep / 2), (-wide / 2 + 0.03, deep / 2 - 0.02), (-wide / 2, 0.075)]
    area = outline(corner, 0.03)
    lie = np.array([[1, 0, 0], [0, 0, 1], [0, 1, 0.0]])
    slab = lambda grow, thick, up: creased(prism(area.buffer(grow), thick, lie, (0, y + up, s)), 30)
    middle("trim", slab(-0.004, 0.012, -0.030), slab(-0.030, 0.012, -0.040))
    middle("alloy", slab(0.001, 0.004, -0.0225))
    middle("clear", slab(0.0, 0.044, 0.002))
    middle("clear_top", slab(-0.003, 0.006, 0.027))
    middle("bowl", slab(-0.035, 0.004, -0.018))
    for x in (0, -0.31, 0.31):  # ribs that join the covers
        middle("trim", block((0.008, 0.052, deep + 0.004), (x, y + 0.003, s), 0.002))
    for side, lamp in ((-1, "lamp_left"), (1, "lamp_right")):
        for i in range(5):
            x = side * (0.062 + i * 0.100)
            for face in (-1, 1):
                middle("led_case", block((0.090, 0.034, 0.022), (x, y, s + face * 0.108), 0.003))
                for k in range(6):
                    middle(lamp, ball((0.0105, 0.022, 0.008), (x + (k - 2.5) * 0.0135, y, s + face * 0.1205), detail=(8, 10)))
        turn = side * (wide / 2 - 0.040)
        for d in (-0.05, 0.05):
            middle("led_case", block((0.022, 0.034, 0.085), (turn, y, s + d), 0.003))
            for k in range(5):
                middle(lamp, ball((0.008, 0.022, 0.0105), (turn + side * 0.0125, y, s + d + (k - 2) * 0.0145), detail=(8, 10)))
        # Foot and clamp.
        foot = side * 0.590
        rail = on_top(0.602, s)[1] + 0.03
        middle("trim", block((0.045, 0.012, 0.075), (foot, y - 0.050, s), 0.004), block((0.030, y - 0.05 - rail + 0.02, 0.055), (foot + side * 0.004, (y - 0.05 + rail) / 2, s), 0.005), block((0.050, 0.014, 0.070), (side * 0.602, rail - 0.006, s), 0.005))


def _bar(add, case="led_case"):
    """Makes a function that adds a row of LEDs in a case."""

    def bar(name, at, out, size, along=(1, 0, 0), lens=3, stand=0.004):
        out = np.array(out, float) / np.linalg.norm(out)
        along = np.array(along, float)
        along -= out * (along @ out)
        along /= np.linalg.norm(along)
        up = np.cross(out, along)
        turn = lambda p: Patch(p.v @ np.array([along, up, out]) + at, p.f if np.linalg.det(np.array([along, up, out])) > 0 else p.f[:, ::-1], p.n @ np.array([along, up, out]))
        w, h = size
        add("trim", turn(block((w + 0.010, h + 0.010, 0.012), (0, 0, stand), 0.004)))
        add(case, turn(block((w, h, 0.004), (0, 0, stand + 0.0065), 0.0015)))
        for k in range(lens):
            add(name, turn(ball((w / lens * 0.78, h * 0.72, 0.007), ((k - (lens - 1) / 2) * w / lens, 0, stand + 0.0085), detail=(8, 12))))

    return bar


def corner_lamps(add):
    """Smaller flashing lamps on the grille, wings, plate and tail. `add(name, patch)` puts each on both
    sides; the two sides take turns."""
    bar = _bar(add)
    # Two upright bars behind the grille on each side, as on the real car.
    for x, name in ((0.400, "strobe"), (0.310, "head")):
        at = on_nose(x, 0.765) + [0, 0, -0.004]
        bar(name, at, (0, 0.02, 1), (0.105, 0.017), along=(0, 1, 0), lens=6)
    bar("strobe", on_nose(0.290, 0.536) + [0, 0, 0.022], (0.25, 0, 1), (0.085, 0.017), along=(0, 1, 0), lens=5)
    at = on_side(1.905, 0.705)  # on the corner of the bumper, to be seen at junctions
    bar("strobe", at, shape.normals(at[None])[0], (0.045, 0.026), along=(0, 0, 1))
    at = on_side(-2.03, 0.590)
    bar("strobe", at, shape.normals(at[None])[0], (0.075, 0.024), along=(0, 0, 1), lens=4)
    for x, name in ((0.355, "strobe"), (0.455, "red")):
        at = on_tail(x, 0.742)
        bar(name, at, (0, 0, -1), (0.082, 0.022), lens=4)
    for x, name in ((0.44, "strobe"), (0.30, "red")):  # inside, at the top of the back window
        at = on_tail(x, 1.440)
        n = shape.normals(at[None])[0]
        bar(name, at - n * 0.040, n, (0.115, 0.022), lens=6)


def hidden_lamps(add, tail):
    """The unmarked car's lamps, all behind something: the grille, the vents, the windows and the lamps that
    every car has. `tail` is the red cover of a tail lamp. `add` is as for `corner_lamps`."""
    bar = _bar(add, case="trim")
    ahead = (0, 0.02, 1)
    for y in (0.805, 0.700):  # between the upright bars, which are 31 mm apart
        bar("covert", on_nose(0.279, y) + [0, 0, -0.032], ahead, (0.217, 0.036), lens=7)
    bar("covert", on_nose(0.300, 0.416) + [0, 0, -0.045], ahead, (0.150, 0.022), lens=6)
    bar("covert", on_nose(0.765, 0.622) + [-0.010, 0, -0.030], (0.55, 0, 1), (0.085, 0.022), lens=4)  # in the vent, for junctions
    # Inside the windscreen, along the lower edge of the black band at its top, which falls towards the sides.
    bar("visor", np.array([0.360, 1.480, 0.225]), ahead, (0.340, 0.034), along=(1, -0.15, 0), lens=12)
    at = on_side(-1.480, 1.478)  # inside the last side window
    n = shape.normals(at[None])[0]
    bar("covert", at - n * 0.030, n, (0.170, 0.030), along=(0, 0, 1), lens=7)
    for x, name in ((0.430, "visor"), (0.215, "rear")):  # inside, at the top of the back window
        at = on_tail(x, 1.440)
        n = shape.normals(at[None])[0]
        bar(name, at - n * 0.030, n, (0.190, 0.038), lens=8)
    bar("covert", on_tail(0.318, 0.845) + [0, 0, 0.002], (0, 0, -1), (0.020, 0.090), lens=1)  # beside the number plate
    add("cluster", tail.pushed(0.0008))
    for x, y in ((0.665, 0.902), (0.725, 0.910)):  # the main beams, over the ones that stay dark
        at = on_nose(x, y)
        out = shape.normals(at[None])[0] * [0.45, 0.2, 1]
        out /= np.linalg.norm(out)
        add("main", ball([0.0252] * 3, at - out * 0.0455))


DOTS = {"P": "11110 10001 10001 11110 10000 10000 10000", "O": "01110 10001 10001 10001 10001 10001 01110", "L": "10000 10000 10000 10000 10000 10000 11111",
        "I": "01110 00100 00100 00100 00100 00100 01110", "C": "01110 10001 10000 10000 10000 10001 01110", "E": "11111 10000 10000 11110 10000 10000 11111"}


def matrix_sign(middle, words="POLICE", gap=0.0135):
    """A row of letters in red LEDs inside the back window, read from behind."""
    at = on_tail(0, 1.330) + [0, -0.062, 0.030]
    middle("trim", block((len(words) * 6 * gap + 0.03, 9 * gap, 0.030), at, 0.005))
    v, f = [], []
    for i, letter in enumerate(words):
        for row, bits in enumerate(DOTS[letter].split()):
            for column, on in enumerate(bits):
                if on == "1":
                    x, y = (i * 6 + column - (len(words) * 6 - 2) / 2) * gap, (3 - row) * gap
                    k = len(v)
                    v += [at + [x + a * gap * 0.40, y + b * gap * 0.40, -0.0158] for a, b in ((-1, -1), (-1, 1), (1, 1), (1, -1))]
                    f += [(k, k + 1, k + 2), (k, k + 2, k + 3)]
    p = Patch(v, f)
    middle("sign", p if p.n[0, 2] < 0 else p.reversed())


PLATES = ((1, on_nose(0.2, 0.536) + [-0.2, 0, 0.010]), (-1, on_tail(0.2, 0.845) + [-0.2, 0, -0.006]))


def plates(middle, name):
    """The number plates, as `name`_front and `name`_rear."""
    for end, at in PLATES:
        z = at[2] + 0.0085 * end
        # Pictures are laid out left to right as you read them, facing the plate.
        w, h = 0.260, 0.0555
        v = [(-w * end, -h), (w * end, -h), (w * end, h), (-w * end, h)]
        v = np.array([(-x, at[1] + y, z) for x, y in v])
        f = np.array([(0, 1, 2), (0, 2, 3)])
        p = Patch(v, f, None, np.array([(0, 1), (1, 1), (1, 0), (0, 0)], float))
        if p.n[0, 2] * end < 0:
            p = Patch(v, f[:, ::-1], None, p.uv)
        middle(name + ("_front" if end > 0 else "_rear"), p)


def plate_holders(middle):
    for end, at in PLATES:
        middle("trim", block((0.545, 0.132, 0.026), at + [0, 0, -0.006 * end], 0.008))
    for x in (-0.12, 0.12):
        middle("bowl", block((0.05, 0.012, 0.02), on_tail(0.12, 0.945) * [np.sign(x), 1, 1] + [0, -0.006, 0.002], 0.003))


def roof_kit(middle):
    """Aerials for the radio and the tracker."""
    y = on_top(0.2, -1.0)[1]
    middle("trim", lathe([(0.0, 0.028), (0.020, 0.026), (0.036, 0.012), (0.040, -0.004)], 28).turned([[0, 0, 1], [1, 0, 0], [0, 1, 0]]).moved([0.22, y, -0.98]))
    line = np.array([[0.22, y + 0.02 + t * 0.36, -0.98 - 0.16 * t * t] for t in np.linspace(0, 1, 10)])
    middle("trim", tube(line, 0.0024, (0, 0, 1), sides=6))
    y = on_top(0.24, -1.25)[1]
    middle("paint_plain", lathe([(0.0, 0.020), (0.045, 0.018), (0.058, 0.010), (0.062, -0.006)], 32).turned([[0, 0, 1], [1, 0, 0], [0, 1, 0]]).moved([-0.24, y, -1.25]))


# --- Inside ----------------------------------------------------------------------------------------
def cabin(middle, officer=True):
    """Seats, dashboard and wheel, with the driver on the right."""
    middle("inside", block((1.62, 0.04, 2.9), (0, 0.46, -0.55), 0.01), block((1.40, 0.02, 0.72), (0, 0.985, -1.72), 0.005))
    dash = np.array([[x, 1.075 + 0.012 * np.cos(x * 5) - 0.05 * abs(x) ** 3, 0.60 - 0.12 * x * x] for x in np.linspace(-0.74, 0.74, 21)])
    middle("inside", sweep(dash, mesh.smooth_line([(0.22, -0.03), (0.02, 0.0), (-0.17, -0.015), (-0.21, -0.07), (-0.17, -0.22), (-0.12, -0.42), (0.22, -0.42)], 2, closed=True), (0, 1, 0)))
    middle("inside", block((0.30, 0.62, 0.95), (0, 0.56, 0.12), 0.05), block((0.40, 0.10, 0.24), (0.37, 1.085, 0.50), 0.04))
    middle("screen", block((0.165, 0.215, 0.012), (0, 0.985, 0.352), 0.006, tilt=0.12))
    middle("screen", block((0.27, 0.10, 0.008), (0.37, 1.045, 0.375), 0.004, tilt=0.15))
    # Radio, siren box and a camera on the glass.
    middle("inside", block((0.07, 0.13, 0.02), (0.13, 1.13, 0.33), 0.006, tilt=0.2), block((0.10, 0.045, 0.05), (0.0, 1.475, 0.23), 0.012), block((0.23, 0.065, 0.02), (0.0, 1.435, 0.10), 0.02))
    for x in (-0.37, 0.37):
        middle("cloth", block((0.50, 0.16, 0.52), (x, 0.70, -0.08), 0.06, tilt=0.12), block((0.47, 0.62, 0.15), (x, 1.02, -0.40), 0.065, tilt=-0.30), block((0.26, 0.19, 0.10), (x, 1.415, -0.53), 0.045, tilt=-0.20))
        for d in (-0.05, 0.05):
            middle("chrome", block((0.010, 0.12, 0.010), (x + d, 1.315, -0.505), 0.004, tilt=-0.2))
        middle("cloth", block((0.09, 0.50, 0.19), (x + 0.215, 1.00, -0.36), 0.04, tilt=-0.30), block((0.09, 0.50, 0.19), (x - 0.215, 1.00, -0.36), 0.04, tilt=-0.30))
    middle("cloth", block((1.32, 0.16, 0.50), (0, 0.72, -0.98), 0.05), block((1.30, 0.62, 0.15), (0, 1.02, -1.30), 0.06, tilt=-0.32))
    for x in (-0.42, 0, 0.42):
        middle("cloth", block((0.25, 0.16, 0.09), (x, 1.385, -1.42), 0.04, tilt=-0.2))
    # A mesh guard behind the back seat, and kit.
    for x in np.arange(-0.60, 0.61, 0.10):
        middle("inside", block((0.007, 0.50, 0.007), (x, 1.24, -1.52), 0.002, tilt=-0.05))
    for y in np.arange(1.02, 1.50, 0.08):
        middle("inside", block((1.22, 0.006, 0.006), (0, y, -1.52), 0.002))
    middle("inside", block((0.55, 0.22, 0.36), (-0.27, 1.09, -1.78), 0.03), block((0.45, 0.16, 0.34), (0.30, 1.06, -1.80), 0.03))
    # Steering wheel.
    lean = 0.42
    turn = np.array([[1, 0, 0], [0, np.cos(lean), np.sin(lean)], [0, -np.sin(lean), np.cos(lean)]])
    t = np.arange(40) * 2 * np.pi / 40
    hoop = np.c_[np.cos(t) * 0.182, np.sin(t) * 0.178, 0 * t]
    at = np.array([0.37, 1.015, 0.235])
    middle("inside", tube(hoop, 0.0145, (0, 0, 1), closed=True, sides=10).turned(turn).moved(at), ball((0.13, 0.11, 0.06), power=(0.7, 0.7)).turned(turn).moved(at), block((0.34, 0.035, 0.016), (0, 0, 0), 0.007).turned(turn).moved(at), block((0.035, 0.17, 0.016), (0, -0.09, 0), 0.007).turned(turn).moved(at))
