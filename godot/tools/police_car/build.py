"""Makes the police car: res://police_car/car.glb and markings.png. See the README for what it needs.

  python3 godot/tools/police_car/build.py [grid in metres, 0.010 if left out]
"""
import json
import os
import struct
import sys

import numpy as np
import pyfqmr
import trimesh

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
OUT = os.path.normpath(os.path.join(HERE, "../../police_car"))

import body
import livery
import mesh
import officer
import parts
import shape
from mesh import Patch

# Colour, roughness, metalness; then alpha and how brightly it shines, where those matter.
LOOKS = {
    "body": ([0.50, 0.515, 0.53], 0.28, 0.0), "letters": ([1, 1, 1], 0.32, 0.0), "plain": ([0.50, 0.515, 0.53], 0.28, 0.0),
    "glass": ([0.012, 0.016, 0.017], 0.03, 0.0, 0.42), "privacy": ([0.006, 0.007, 0.008], 0.03, 0.0, 0.90), "lens": ([0.55, 0.58, 0.60], 0.03, 0.0, 0.10),
    "clear": ([0.16, 0.19, 0.24], 0.05, 0.0, 0.22), "gloss": ([0.006, 0.006, 0.007], 0.10, 0.0), "trim": ([0.018, 0.018, 0.019], 0.62, 0.0),
    "dark": ([0.004, 0.004, 0.004], 0.95, 0.0), "chrome": ([0.70, 0.71, 0.73], 0.09, 1.0), "bowl": ([0.014, 0.014, 0.016], 0.25, 0.2),
    "grille": ([0.010, 0.010, 0.011], 0.18, 0.0), "projector": ([0.45, 0.47, 0.50], 0.06, 0.7), "seam": ([0.003, 0.003, 0.003], 0.9, 0.0),
    "shade": ([0.01, 0.01, 0.015], 0.5, 0.0, 0.35), "rail": ([0.010, 0.010, 0.011], 0.2, 0.0), "mirror": ([0.75, 0.78, 0.80], 0.02, 1.0), "tyre": ([0.013, 0.013, 0.0135], 0.82, 0.0),
    "groove": ([0.002, 0.002, 0.002], 1.0, 0.0), "alloy": ([0.62, 0.63, 0.65], 0.22, 1.0), "pocket": ([0.030, 0.031, 0.034], 0.35, 0.5),
    "disc": ([0.33, 0.32, 0.31], 0.32, 1.0), "caliper": ([0.20, 0.20, 0.21], 0.45, 0.7), "led_case": ([0.10, 0.105, 0.115], 0.35, 0.4),
    "inside": ([0.018, 0.018, 0.020], 0.75, 0.0), "cloth": ([0.022, 0.023, 0.026], 0.92, 0.0), "red": ([0.16, 0.003, 0.003], 0.05, 0.0),
    "uniform": ([0.010, 0.011, 0.014], 0.9, 0.0), "vest": ([0.55, 0.65, 0.03], 0.75, 0.0), "skin": ([0.42, 0.23, 0.16], 0.55, 0.0), "hair": ([0.03, 0.018, 0.010], 0.7, 0.0),
    # Things that shine. The game turns the flashing ones and the brake lights on and off.
    "drl": ([0.80, 0.82, 0.85], 0.25, 0.0, 1, [0.90, 0.95, 1.0], 1.8), "beam": ([0.8, 0.85, 0.9], 0.05, 0.0, 1, [0.86, 0.93, 1.0], 3.0),
    "tail": ([0.35, 0.006, 0.005], 0.08, 0.0, 1, [1.0, 0.035, 0.015], 1.6), "screen": ([0.01, 0.02, 0.03], 0.15, 0.0, 1, [0.12, 0.30, 0.55], 0.35),
    "brake": ([0.22, 0.004, 0.004], 0.06, 0.0, 1, [1.0, 0.045, 0.02], 1.0), "strobe": ([0.30, 0.36, 0.45], 0.1, 0.0, 1, [0.03, 0.13, 1.0], 1.0),
    "lamp": ([0.30, 0.36, 0.45], 0.1, 0.0, 1, [0.03, 0.13, 1.0], 1.0), "red_lamp": ([0.40, 0.10, 0.10], 0.1, 0.0, 1, [1.0, 0.03, 0.015], 1.0),
    "head": ([0.55, 0.58, 0.60], 0.1, 0.0, 1, [0.92, 0.96, 1.0], 1.0),
    # On the unmarked car: dark until they flash, and the main beams and tail lamps look like ordinary ones.
    "covert": ([0.012, 0.014, 0.018], 0.15, 0.0, 1, [0.03, 0.13, 1.0], 1.0), "visor": ([0.012, 0.014, 0.018], 0.15, 0.0, 1, [0.03, 0.13, 1.0], 1.0),
    "rear": ([0.020, 0.010, 0.010], 0.15, 0.0, 1, [1.0, 0.03, 0.015], 1.0), "cluster": ([0.16, 0.003, 0.003], 0.05, 0.0, 1, [1.0, 0.03, 0.015], 1.0),
    "main": ([0.45, 0.47, 0.50], 0.06, 0.7, 1, [0.92, 0.96, 1.0], 1.0), "sign": ([0.030, 0.012, 0.010], 0.4, 0.0, 1, [1.0, 0.07, 0.02], 1.0),
}
TAKE_TURNS = ("strobe", "red", "head", "covert", "visor", "rear", "cluster", "main")  # the two sides, that is
SAME = {"stop": "brake", "clear_top": "clear", "paint_plain": "plain", "fold": "plain"}


def look_of(name):
    """`strobe_0` looks like `strobe`, and `red_1` is a flashing red lamp."""
    first = name.rsplit("_", 1)[0] if name[-2:] in ("_0", "_1") or name.startswith("lamp_") else name
    return LOOKS["red_lamp" if first == "red" and name != "red" else first]


def thin(p, share):
    """Fewer triangles, put back on the exact surface so that reflections stay smooth."""
    job = pyfqmr.Simplify()
    job.setMesh(p.v, p.f)
    job.simplify_mesh(target_count=int(len(p.f) * share), aggressiveness=4, preserve_border=True, verbose=False)
    v, f, _ = job.getMesh()
    on_edge = np.zeros(len(v), bool)
    q = Patch(v, f, np.zeros_like(v))
    for chain in mesh.edges(q):
        on_edge[chain] = True
    v = np.where(on_edge[:, None], v, shape.settle(v, 2))
    return Patch(v, f, shape.normals(v))


def gather(grid):
    """What both cars share, what only the marked one has and what only the unmarked one has, then what turns
    with a wheel and what stays still in it. Each is {material: patch}."""
    half, whole = body.build(grid)
    middle = lambda name, *p: whole.setdefault(name, []).extend(p)
    parts.plate_holders(middle)
    parts.cabin(middle)
    officer.sit(middle)
    marked, unmarked = {}, {}
    into = lambda kit: lambda name, *p: kit.setdefault(SAME.get(name, name), []).extend(p)

    def both_sides(kit):
        def add(name, p):
            turns = name in TAKE_TURNS
            into(kit)(name + "_1" if turns else name, p)
            into(kit)(name + "_0" if turns else name, p.mirrored())

        return add

    parts.light_bar(into(marked))
    parts.roof_kit(into(marked))
    parts.corner_lamps(both_sides(marked))
    parts.hidden_lamps(both_sides(unmarked), half["red"][0])
    parts.matrix_sign(into(unmarked))
    for kit, plate in ((marked, "plate"), (unmarked, "quiet_plate")):
        parts.plates(lambda name, p: into(kit)("letters", _plate(p, name)), plate)

    paint = [thin(p, 0.34) for p in half.pop("paint_side")]
    above = [thin(p, 0.35) for p in half.pop("paint_top")]
    for name in ("trim", "glass", "privacy", "gloss"):
        half[name] = [thin(p, 0.14) if len(p.f) > 2500 and np.abs(shape.solid(*p.v.T)).max() < 0.01 else p for p in half[name]]
    both = [p for p in paint + [q.mirrored() for q in paint]]
    lettered = []
    for sign in (1, -1):
        lettered.append(livery.decal(both, "crest", (0.243, 0.735), sign))
        lettered.append(livery.decal(both, "code", (-1.905, 1.180), sign))
    lettered.append(livery.decal(both, "police", (0, 1.090), 0))
    lettered.append(livery.decal(both, "fuel", (-1.745, 1.040), 1))
    pillar = half.pop("pillar")
    parts_ = {}
    add = lambda name, p: parts_.setdefault(SAME.get(name, name), []).append(p)
    for p in paint:
        p.uv = livery.side_place(p.v)
        add("body", p)
        add("body", p.mirrored())
    for p in above:
        for q in (p, p.mirrored()):
            q.uv = livery.top_place(q.v)
            if q.v[:, 2].mean() > 0.3:
                add("body", q)
            else:  # the light bar darkens the roof under it, so each car has its own
                into(marked)("body", q)
                into(unmarked)("body", q)
    for p in pillar:  # yellow strips between the windows, on black
        strips = mesh.shapely.union_all([mesh.outline([(b, 1.0), (c, 1.7), (c - w, 1.7), (b - w, 1.0)]) for b, c, w in ((-0.322, -0.416, 0.048), (-0.397, -0.463, 0.046), (-1.180, -1.092, 0.052))])
        area = mesh.outline(body.WINDOWS, 0.012).buffer(-0.013).intersection(strips)
        on, off = mesh.cut(p, mesh.inside(area, p.v[:, 2], p.v[:, 1]), on_body=False)
        on.uv = np.tile([(0.55 - livery.BACK) * livery.SIDE_SCALE / livery.WIDE, (1.72 - 0.90) * livery.SIDE_SCALE / livery.HIGH], (len(on.v), 1))
        off.uv = None
        for q in (on, on.mirrored()):
            into(marked)("body", q)
            into(unmarked)("gloss", q)
        add("gloss", off)
        add("gloss", off.mirrored())
    for p in lettered:
        into(marked)("letters", p)
    for name, patches in half.items():
        for p in patches:
            add(name, p)
            add(name, p.mirrored())
    for name, patches in whole.items():
        for p in patches:
            add(name, p)
    joined = lambda d: {name: mesh.join([Patch(p.v, p.f, p.n, p.uv if name in ("body", "letters") else None) for p in patches]) for name, patches in d.items()}
    turning, still = ({k: mesh.join(v) for k, v in d.items()} for d in parts.wheel())
    return joined(parts_), joined(marked), joined(unmarked), turning, still


def _plate(p, name):
    w, h, (x, y) = livery.DECALS[name]
    p.uv = p.uv * [w * livery.DECAL_SCALE / livery.WIDE, h * livery.DECAL_SCALE / livery.HIGH] + [x / livery.WIDE, y / livery.HIGH]
    return p


CLEAR = ("glass", "privacy", "lens", "clear", "shade")


def openness(car, extra, rays=40, reach=0.45, only=None):
    """How much light finds its way to each point, 0 to 1, so that hollows are dark. `only` are the parts to do."""
    hidden = [p for k, p in car.items() if k not in CLEAR and k != "letters"] + extra
    scene = trimesh.Trimesh(np.concatenate([p.v for p in hidden]), np.concatenate([p.f + n for p, n in zip(hidden, np.cumsum([0] + [len(q.v) for q in hidden]))]), process=False)
    rng = np.random.default_rng(3)
    ways = rng.normal(size=(rays, 3))
    ways /= np.linalg.norm(ways, axis=1, keepdims=True)
    made = {}
    for name, p in (only or car).items():
        if name in CLEAR:
            made[name] = np.ones(len(p.v))
            continue
        shut = np.zeros(len(p.v))
        for way in ways:
            go = p.n * 1.03 + way
            go /= np.linalg.norm(go, axis=1, keepdims=True)
            start = p.v + p.n * 0.004
            where, ray, _ = scene.ray.intersects_location(start, go, multiple_hits=False)
            far = np.linalg.norm(where - start[ray], axis=1)
            np.add.at(shut, ray, np.clip(1 - far / reach, 0, 1) ** 0.5)
        made[name] = 1 - shut / rays
    return made


class Glb:
    """Just enough of the glTF format."""

    def __init__(self):
        self.bytes = bytearray()
        self.doc = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [], "meshes": [], "materials": [], "accessors": [], "bufferViews": [], "extensionsUsed": ["KHR_materials_emissive_strength"]}
        self.known = {}

    def put(self, a, kind, target, **more):
        a = np.ascontiguousarray(a)
        while len(self.bytes) % 4:
            self.bytes.append(0)
        self.doc["bufferViews"].append({"buffer": 0, "byteOffset": len(self.bytes), "byteLength": a.nbytes, "target": target})
        self.bytes += a.tobytes()
        code = {"float32": 5126, "uint32": 5125, "uint8": 5121}[a.dtype.name]
        self.doc["accessors"].append({"bufferView": len(self.doc["bufferViews"]) - 1, "componentType": code, "count": len(a), "type": kind, **more})
        return len(self.doc["accessors"]) - 1

    def material(self, name):
        if name not in self.known:
            look = look_of(name)
            colour, rough, metal, alpha, glow, power = look + (1, None, 0)[len(look) - 3 :]
            m = {"name": name, "pbrMetallicRoughness": {"baseColorFactor": [*colour, alpha], "roughnessFactor": rough, "metallicFactor": metal}}
            if alpha < 1:
                m["alphaMode"] = "BLEND"
            if glow:
                m["emissiveFactor"] = glow
                m["extensions"] = {"KHR_materials_emissive_strength": {"emissiveStrength": power}}
            self.known[name] = len(self.doc["materials"])
            self.doc["materials"].append(m)
        return self.known[name]

    def node(self, name, children=(), **more):
        self.doc["nodes"].append({"name": name, **({"children": list(children)} if children else {}), **more})
        return len(self.doc["nodes"]) - 1

    def model(self, name, p, light, material=None):
        """In the game -Z is ahead, so s changes sign and the triangles turn over."""
        flip = np.array([1, 1, -1])
        v = (p.v * flip).astype(np.float32)
        a = {"POSITION": self.put(v, "VEC3", 34962, min=v.min(0).tolist(), max=v.max(0).tolist()), "NORMAL": self.put((p.n * flip).astype(np.float32), "VEC3", 34962)}
        shade = np.clip(light * 255, 0, 255).astype(np.uint8)
        a["COLOR_0"] = self.put(np.stack([shade] * 3 + [np.full_like(shade, 255)], 1), "VEC4", 34962, normalized=True)
        if p.uv is not None:
            a["TEXCOORD_0"] = self.put(p.uv.astype(np.float32), "VEC2", 34962)
        f = self.put(p.f[:, ::-1].astype(np.uint32).reshape(-1), "SCALAR", 34963)
        self.doc["meshes"].append({"name": name, "primitives": [{"attributes": a, "indices": f, "material": self.material(material or name)}]})
        return len(self.doc["meshes"]) - 1

    def write(self, file):
        while len(self.bytes) % 4:
            self.bytes.append(0)
        self.doc["buffers"] = [{"byteLength": len(self.bytes)}]
        head = json.dumps(self.doc, separators=(",", ":")).encode()
        head += b" " * (-len(head) % 4)
        with open(file, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(head) + len(self.bytes)))
            f.write(struct.pack("<II", len(head), 0x4E4F534A) + head)
            f.write(struct.pack("<II", len(self.bytes), 0x004E4942) + self.bytes)


def tidy(p):
    """Joins points that are the same in every way."""
    uv = np.zeros((len(p.v), 2)) if p.uv is None else p.uv
    _, first, back = np.unique(np.round(np.c_[p.v * 1e5, p.n * 200, uv * 1e5]).astype(np.int64), axis=0, return_index=True, return_inverse=True)
    f = back.reshape(-1)[p.f]
    f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]
    return Patch(p.v[first], f, p.n[first], None if p.uv is None else p.uv[first])


def main():
    os.makedirs(OUT, exist_ok=True)
    livery.draw(os.path.join(OUT, "markings.png"))
    car, marked, unmarked, turning, still = ({k: tidy(p) for k, p in d.items()} for d in gather(float(sys.argv[1]) if len(sys.argv) > 1 else 0.010))
    wheels = [(x * 0.815, z) for z in (shape.AXLE, -shape.AXLE) for x in (-1, 1)]
    solid = [p.moved([x, shape.WHEEL, z]) for p in (turning["tyre"], turning["pocket"]) for x, z in wheels]
    light = openness(car, solid)
    shared = solid + [p for k, p in car.items() if k not in CLEAR]
    everything = {**{"t " + k: p for k, p in turning.items()}, **{"s " + k: p for k, p in still.items()}}
    wheel_light = openness(everything, [], reach=0.2)

    glb = Glb()
    glb.node("Model")
    shell = [glb.node(name, mesh=glb.model(name, p, light[name])) for name, p in sorted(car.items())]
    for kit, parts_ in (("Marked", marked), ("Unmarked", unmarked)):  # the game keeps one of them
        light = openness(parts_, shared, only=parts_)
        shell.append(glb.node(kit, [glb.node(f"{kit}_{name}", mesh=glb.model(f"{kit}_{name}", p, light[name], name)) for name, p in sorted(parts_.items())]))
    children = [glb.node("Body", shell)]
    models = {}
    for sign in (1, -1):
        for kind, d in (("t ", turning), ("s ", still)):
            for name, p in d.items():
                q = p if sign > 0 else p.mirrored()
                models[sign, kind, name] = glb.model(name, q, wheel_light[kind + name])
    for i, (x, z) in enumerate(wheels):
        sign = 1 if x > 0 else -1
        tyre = glb.node("Tyre%d" % i, [glb.node(k, mesh=models[sign, "t ", k]) for k in turning])
        rest = [glb.node(k, mesh=models[sign, "s ", k]) for k in still]
        children.append(glb.node("Hub%d" % i, [tyre, *rest], translation=[x, shape.WHEEL, -z]))
    glb.doc["nodes"][0]["children"] = children
    glb.write(os.path.join(OUT, "car.glb"))
    count = sum(len(p.f) for p in [*car.values(), *marked.values()]) + 4 * sum(len(p.f) for p in everything.values())
    print(f"{count} triangles in the marked car, {len(glb.bytes) / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
