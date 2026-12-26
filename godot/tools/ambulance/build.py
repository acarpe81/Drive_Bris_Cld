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
from van import on_nose, on_side, on_tail, on_top

_file = importlib.util.spec_from_file_location("police_build", os.path.join(HERE, "../police_car/build.py"))
police = importlib.util.module_from_spec(_file)
_file.loader.exec_module(police)

YELLOW = [0.80, 0.64, 0.028]
police.LOOKS.update({
    "body": (YELLOW, 0.30, 0.0), "plain": (YELLOW, 0.32, 0.0), "steel": ([0.42, 0.43, 0.44], 0.38, 0.6),
    "uniform": ([0.010, 0.040, 0.022], 0.9, 0.0), "vest": ([0.012, 0.046, 0.026], 0.85, 0.0),
    "lining": ([0.72, 0.74, 0.74], 0.45, 0.0), "floor": ([0.10, 0.12, 0.13], 0.6, 0.0), "cupboard": ([0.50, 0.55, 0.56], 0.4, 0.0),
    "tube_light": ([0.9, 0.95, 1.0], 0.3, 0.0, 1, [0.90, 0.96, 1.0], 2.2), "ramp": ([0.36, 0.37, 0.38], 0.42, 0.85),
    "mattress": ([0.018, 0.020, 0.024], 0.6, 0.0), "blanket": ([0.055, 0.21, 0.12], 0.95, 0.0), "pillow": ([0.72, 0.74, 0.75], 0.9, 0.0), "frame": ([0.62, 0.50, 0.03], 0.35, 0.3), "rubber": ([0.02, 0.02, 0.02], 0.8, 0.0),
})


def lamps(middle, both):
    """Light bars over the cab and over the back doors, lamps along the sides, on the grille and beside the plate.
    `both(name, patch)` puts one on each side, and the two sides take turns."""
    for s, wide, face in ((0.80, 1.46, 1), (-2.70, 1.30, -1)):
        y = on_top(0, s)[1] + 0.075
        area = outline([(-wide / 2, -0.11), (-wide / 2 + 0.05, -0.15), (wide / 2 - 0.05, -0.15), (wide / 2, -0.11), (wide / 2, 0.11), (wide / 2 - 0.05, 0.15), (-wide / 2 + 0.05, 0.15), (-wide / 2, 0.11)], 0.03)
        lie = np.array([[1, 0, 0], [0, 0, 1], [0, 1, 0.0]])
        slab = lambda grow, thick, up: mesh.creased(prism(area.buffer(grow), thick, lie, (0, y + up, s)), 30)
        middle("trim", slab(-0.01, 0.050, -0.055))
        middle("clear", slab(0.0, 0.070, 0.006))
        middle("clear", slab(-0.006, 0.008, 0.045))
        for x in (-0.24, 0.24):
            middle("trim", block((0.010, 0.082, 0.304), (x, y + 0.008, s), 0.003))
        for side, lamp in ((-1, "lamp_left"), (1, "lamp_right")):
            for i in range(4):
                x = side * (0.30 + i * 0.112)
                if abs(x) > wide / 2 - 0.05:
                    continue
                for out in (-1, 1):
                    middle("led_case", block((0.100, 0.052, 0.026), (x, y + 0.004, s + out * 0.112), 0.004))
                    for k in range(6):
                        middle(lamp, ball((0.0115, 0.036, 0.010), (x + (k - 2.5) * 0.0150, y + 0.004, s + out * 0.127), detail=(8, 10)))
            for d in (-0.05, 0.05):
                x = side * (wide / 2 - 0.045)
                middle("led_case", block((0.026, 0.052, 0.090), (x, y + 0.004, s + d), 0.004))
                for k in range(5):
                    middle(lamp, ball((0.010, 0.036, 0.0115), (x + side * 0.015, y + 0.004, s + d + (k - 2) * 0.0155), detail=(8, 10)))
    bar = parts._bar(both)
    out = lambda at: van.shape.normals(at[None])[0]
    for y in (0.905, 0.830):
        bar("strobe" if y > 0.87 else "head", on_nose(0.36, y) + [0, 0, 0.004], (0, 0.05, 1), (0.150, 0.026), lens=6)
    for s, y in ((1.15, 2.265), (-0.80, 2.265), (-2.45, 2.265)):
        at = on_side(s, y)
        bar("strobe", at, out(at), (0.200, 0.045), along=(0, 0, 1), lens=6)
    at = on_side(2.12, 0.880)
    bar("strobe", at, out(at), (0.090, 0.030), along=(0, 0, 1), lens=4)
    for x, y, name in ((0.755, 2.265, "strobe"), (0.560, 0.545, "red")):
        at = on_tail(x, y)
        bar(name, at, out(at), (0.170, 0.040), lens=6)
    # Lamps that light up the ground beside it.
    for s in (0.20, -1.60):
        at = on_side(s, 2.255)
        middle("trim", block((0.030, 0.060, 0.230), at + [0.008, 0, 0], 0.008), block((0.030, 0.060, 0.230), (at + [0.008, 0, 0]) * [-1, 1, 1], 0.008))


def cab(middle):
    """The police car's seats, dashboard and driver, moved to where a van has them, and a wall behind them."""
    by = np.array([0.05, 0.33, 1.42])

    def moved(name, *found):
        for p in found:
            q = p.moved(by * [np.sign(round(p.v[:, 0].mean(), 2)), 1, 1])
            if q.v[:, 2].min() > 0.80 and np.ptp(q.v[:, 2]) < 1.4:
                middle(name, q)

    parts.cabin(moved)
    officer.sit(moved)
    middle("inside", block((1.88, 1.90, 0.03), (0, 1.45, 0.80), 0.005), block((1.84, 0.03, 1.30), (0, 0.80, 1.46), 0.005), block((1.62, 0.02, 0.50), (0, 2.18, 1.06), 0.005))


def turned_out(p, degrees):
    """The right-hand back door swung open on its hinges."""
    a = np.radians(degrees)
    hinge = np.array([0.885, 0, -2.915])
    m = np.array([[np.cos(a), 0, -np.sin(a)], [0, 1, 0], [np.sin(a), 0, np.cos(a)]])
    return Patch(p.v - hinge, p.f, p.n, p.uv).turned(m).moved(hinge)


def inner_side(door):
    """What shows of an open door from inside the van: its lining and its edges."""
    leaf = join([Patch(p.v, p.f, p.n) for name in ("body", "gloss") for p in door[name]])
    back = leaf.moved([0, 0, 0.045]).reversed()
    edge = mesh.walls(leaf, np.tile([0, 0, 0.045], (len(leaf.v), 1)))
    return {"lining": [back], "trim": [edge]}


def back_room(middle):
    """The part for the patient, seen through the open doors, and the ramp up to it."""
    low, high, wide, front, back = van.FLOOR, 2.36, 0.87, 0.78, -2.86
    middle("floor", block((wide * 2, 0.04, front - back), (0, low - 0.02, (front + back) / 2), 0.004))
    face = lambda a, b, c, d, way: _quad([a, b, c, d], way)
    for x in (-wide, wide):
        middle("lining", face((x, low, back), (x, low, front), (x * 0.94, high, front), (x * 0.94, high, back), (-x, 0, 0)))
    middle("lining", face((-wide, low, front), (wide, low, front), (wide, high, front), (-wide, high, front), (0, 0, -1)))
    middle("lining", face((-wide, high, back), (wide, high, back), (wide, high, front), (-wide, high, front), (0, -1, 0)))
    for x in (-0.42, 0.42):
        middle("tube_light", block((0.10, 0.02, 2.7), (x, high - 0.012, -1.05), 0.006))
    # Cupboards along one side and a seat on the other, clear of the stretcher in the middle.
    for i in range(3):
        s = -0.10 - i * 0.78
        middle("cupboard", block((0.30, 0.46, 0.74), (0.68, high - 0.34, s), 0.015))
        middle("trim", block((0.012, 0.02, 0.22), (0.525, high - 0.50, s), 0.004))
    middle("cupboard", block((0.26, 0.90, 1.30), (0.72, low + 0.45, 0.05), 0.015))
    middle("cloth", block((0.42, 0.12, 0.46), (-0.62, low + 0.48, -0.55), 0.05), block((0.12, 0.62, 0.44), (-0.78, low + 0.82, -0.55), 0.05), block((0.30, 0.42, 0.30), (-0.64, low + 0.21, -0.55), 0.03))
    middle("screen", block((0.02, 0.22, 0.30), (0.56, low + 1.12, -0.10), 0.008))
    middle("red", block((0.16, 0.36, 0.20), (-0.76, low + 0.30, -2.45), 0.03))
    # The ramp.
    foot, top = np.array([0, 0.03, -4.45]), np.array([0, low, -2.90])
    way = top - foot
    lean = np.arctan2(way[1], way[2])
    middle("ramp", block((0.86, 0.035, np.linalg.norm(way)), (foot + top) / 2, 0.006, tilt=lean))
    for x in (-0.44, 0.44):
        middle("frame", block((0.03, 0.08, np.linalg.norm(way)), (foot + top) / 2 + [x, 0.03, 0], 0.008, tilt=lean))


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
    """The parts that never change, those of the shut back doors, those that show when they are open, then the
    wheel's. Each is {material: patch}."""
    half, whole, door = van.build(grid)
    car, shut, opened = {}, {}, {}
    into = lambda kit: lambda name, *p: kit.setdefault(police.SAME.get(name, name), []).extend(p)

    def both(name, p):
        turns = name in police.TAKE_TURNS
        into(car)(name + "_1" if turns else name, p)
        into(car)(name + "_0" if turns else name, p.mirrored())

    middle = into(car)
    half["body"] = [police.thin(p, 0.22) for p in half["body"]]
    door["body"] = [police.thin(p, 0.10) for p in door["body"]]
    for found in (half, door):
        for name in ("trim", "glass", "privacy", "gloss"):
            found[name] = [police.thin(p, 0.14) if len(p.f) > 2500 and np.abs(van.solid(*p.v.T)).max() < 0.01 else p for p in found.get(name, [])]
    for name, found in half.items():
        for p in found:
            middle(name, p, p.mirrored())
    for name, found in whole.items():
        middle(name, *found)
    # The bodywork round the cab, seen from inside through the windows.
    for p in half["body"] + half["gloss"]:
        at = p.v[p.f].mean(1)
        near = Patch(p.v, p.f[(at[:, 2] > 0.8) & (at[:, 1] > 1.25)], p.n).tidy()
        if len(near.f):
            middle("inside", near.pushed(-0.03).reversed(), near.pushed(-0.03).reversed().mirrored())
    lamps(middle, both)
    cab(middle)
    for name, found in door.items():
        for p in found:
            into(shut)(name, p, p.mirrored())
    for name, found in {**door, **{k: v + door.get(k, []) for k, v in inner_side(door).items()}}.items():
        for p in found:
            for q in (p, p.mirrored()):
                if name == "body":
                    q = join(marks.place(q))
                right = q.v[:, 0].mean() > 0
                into(opened)(name, turned_out(q, 97) if right else turned_out(q.mirrored(), 97).mirrored())
    back_room(into(opened))
    for kit in (car, shut):
        kit["body"] = [q for p in kit["body"] for q in marks.place(p)]

    parts.PLATES = ends = ((1, on_nose(0.0, 0.485) + [0, 0, 0.012]), (-1, on_tail(0.30, 0.445) * [0, 1, 1] + [0, 0.185, -0.006]))
    parts.plates(lambda name, p: (middle if name.endswith("front") else into(shut))("letters", police._plate(p, name)), "plate")
    for end, at in ends:
        (middle if end > 0 else into(shut))("trim", block((0.545, 0.132, 0.026), at + [0, 0, -0.006 * end], 0.008))
    keep = lambda kit: {name: police.tidy(join([Patch(p.v, p.f, p.n, p.uv if name in ("body", "letters") else None) for p in found])) for name, found in kit.items()}
    turning, still = ({k: police.tidy(join(v)) for k, v in d.items()} for d in van.wheel())
    return keep(car), keep(shut), keep(opened), turning, still


def main():
    os.makedirs(OUT, exist_ok=True)
    marks.draw(os.path.join(OUT, "markings.png"))
    car, shut, opened, turning, still = gather(float(sys.argv[1]) if len(sys.argv) > 1 else 0.012)
    wheels = [(x * 0.87, z) for z in (van.AXLE, -van.AXLE) for x in (-1, 1)]
    tyres = [turning["tyre"].moved([x, van.WHEEL, z]) for x, z in wheels]
    doors = [p for k, p in shut.items() if k not in police.CLEAR]
    light = police.openness(car, tyres + doors)
    around = tyres + [p for k, p in car.items() if k not in police.CLEAR]
    everything = {**{"t " + k: p for k, p in turning.items()}, **{"s " + k: p for k, p in still.items()}}
    wheel_light = police.openness(everything, [], reach=0.2)

    glb = police.Glb()
    glb.node("Model")
    shell = [glb.node(name, mesh=glb.model(name, p, light[name])) for name, p in sorted(car.items())]
    for kit, found in (("DoorsShut", shut), ("DoorsOpen", opened)):  # the game shows one of them
        light = police.openness(found, around, only=found)
        shell.append(glb.node(kit, [glb.node(f"{kit}_{name}", mesh=glb.model(f"{kit}_{name}", p, light[name], name)) for name, p in sorted(found.items())]))
    children = [glb.node("Body", shell)]
    models = {}
    for sign in (1, -1):
        for kind, d in (("t ", turning), ("s ", still)):
            for name, p in d.items():
                models[sign, kind, name] = glb.model(name, p if sign > 0 else p.mirrored(), wheel_light[kind + name])
    for i, (x, z) in enumerate(wheels):
        sign = 1 if x > 0 else -1
        tyre = glb.node("Tyre%d" % i, [glb.node(k, mesh=models[sign, "t ", k]) for k in turning])
        rest = [glb.node(k, mesh=models[sign, "s ", k]) for k in still]
        children.append(glb.node("Hub%d" % i, [tyre, *rest], translation=[x, van.WHEEL, -z]))
    glb.doc["nodes"][0]["children"] = children
    glb.write(os.path.join(OUT, "car.glb"))
    count = sum(len(p.f) for p in [*car.values(), *shut.values()]) + 4 * sum(len(p.f) for p in everything.values())
    print(f"{count} triangles in the ambulance, {len(glb.bytes) / 1e6:.1f} MB")

    bed = police.Glb()
    bed.node("Stretcher")
    found = stretcher()
    light = police.openness(found, [])
    bed.doc["nodes"][0]["children"] = [bed.node(name, mesh=bed.model(name, p, light[name])) for name, p in found.items()]
    bed.write(os.path.join(OUT, "stretcher.glb"))


if __name__ == "__main__":
    main()
