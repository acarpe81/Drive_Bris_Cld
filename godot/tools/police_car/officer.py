"""The officer at the wheel: one of the game's own people (people/*.glb), sat down and put in uniform."""
import json
import os
import struct

import numpy as np

from mesh import Patch, cut

WHO = "puffer"
KINDS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
CODES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}


class Figure:
    def __init__(self, file):
        raw = open(file, "rb").read()
        size = struct.unpack("<I", raw[12:16])[0]
        self.doc = json.loads(raw[20 : 20 + size])
        self.data = raw[28 + size :]
        nodes = self.doc["nodes"]
        mesh = next(n for n in nodes if n.get("name") == "Level0" and "mesh" in n)
        prim = self.doc["meshes"][mesh["mesh"]]["primitives"][0]
        a = {k: self.read(i) for k, i in prim["attributes"].items()}
        self.v, self.n = a["POSITION"].astype(float), a["NORMAL"].astype(float)
        self.f = self.read(prim["indices"]).reshape(-1, 3).astype(int)
        self.part = (a["TEXCOORD_1"][:, 1] * 16).astype(int)
        skin = self.doc["skins"][mesh["skin"]]
        self.names = [nodes[j]["name"] for j in skin["joints"]]
        back = self.read(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
        self.at = np.linalg.inv(back)[:, :3, 3]  # where each joint is at rest
        w = a["WEIGHTS_0"].astype(float)
        w /= w.sum(1, keepdims=True)
        self.w = np.zeros((len(self.v), len(self.names)))
        np.add.at(self.w, (np.arange(len(self.v))[:, None], a["JOINTS_0"].astype(int)), w)
        up = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}
        self.parent = [skin["joints"].index(up[j]) if up.get(j) in skin["joints"] else -1 for j in skin["joints"]]

    def read(self, index):
        a = self.doc["accessors"][index]
        view = self.doc["bufferViews"][a["bufferView"]]
        kind, wide = CODES[a["componentType"]], KINDS[a["type"]]
        start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        gap = view.get("byteStride", np.dtype(kind).itemsize * wide)
        rows = np.frombuffer(self.data, np.uint8, a["count"] * gap - (gap - np.dtype(kind).itemsize * wide), start)
        rows = np.stack([rows[i : i + np.dtype(kind).itemsize * wide] for i in range(0, a["count"] * gap, gap)]) if gap != np.dtype(kind).itemsize * wide else rows.reshape(a["count"], -1)
        return np.ascontiguousarray(rows).view(kind).reshape(a["count"], wide)


def _onto(a, b):
    """The turn that takes one direction to another."""
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    v, c = np.cross(a, b), a @ b
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / (1 + c)


def sit(add, seat=(0.37, 0.76, -0.215)):
    """`add(material, patch)`. Facing ahead is +s in these coordinates, and x is to the right."""
    who = Figure(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../people", WHO + ".glb"))
    names = who.names
    at = who.at
    # Which way the figure faces at rest: from ankle to toe.
    toe = at[names.index("ball_l")] - at[names.index("foot_l")]
    face = np.sign(toe[2])
    right = np.sign(at[names.index("hand_r")][0])
    ways = {"spine_01": (0, 1, -0.24), "spine_02": (0, 1, -0.20), "spine_03": (0, 1, -0.12), "neck_01": (0, 1, 0.02)}
    for s, x in (("_r", 1), ("_l", -1)):
        ways["thigh" + s] = (x * 0.16, 0.10, 1)
        ways["calf" + s] = (x * 0.02, -1, 0.42)
        ways["foot" + s] = (x * 0.05, -0.25, 1)
        ways["upperarm" + s] = (x * 0.12, -0.72, 0.66)
        ways["lowerarm" + s] = (-x * 0.22, 0.34, 0.90)
        ways["hand" + s] = (-x * 0.30, 0.28, 0.90)
    tips = {"spine_01": "spine_02", "spine_02": "spine_03", "spine_03": "neck_01", "neck_01": "head"}
    for s in ("_r", "_l"):
        tips.update({"thigh" + s: "calf" + s, "calf" + s: "foot" + s, "foot" + s: "ball" + s, "upperarm" + s: "lowerarm" + s, "lowerarm" + s: "hand" + s})
    turn, place = [None] * len(names), [None] * len(names)
    for i, name in enumerate(names):  # parents come first
        up = who.parent[i]
        base = np.eye(3) if up < 0 else turn[up]
        place[i] = np.array([0, 0, 0.0]) if up < 0 else place[up] + turn[up] @ (at[i] - at[up])
        if name in ways:
            x, y, z = ways[name]
            want = np.array([x * right, y, z * face])
            if name in tips:
                rest = at[names.index(tips[name])] - at[i]
            else:
                rest = at[i] - at[up]
            turn[i] = _onto(base @ rest, want) @ base
        elif name == "head":
            turn[i] = np.eye(3)
        else:
            turn[i] = base
    v, n = np.zeros_like(who.v), np.zeros_like(who.n)
    for i in range(len(names)):
        w = who.w[:, i : i + 1]
        v += w * ((who.v - at[i]) @ turn[i].T + place[i])
        n += w * (who.n @ turn[i].T)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    flip = np.array([right, 1, face])
    v, n = v * flip + seat, n * flip
    f = who.f if right * face > 0 else who.f[:, ::-1]
    # Hidden below the dashboard and seat, so left out.
    f = f[v[f][:, :, 1].max(1) > 0.62]
    kinds = np.array(["skin", "uniform", "uniform", "hair", *["uniform"] * 8])[who.part]
    first = kinds[f[:, 0]]
    for kind in np.unique(first):
        p = Patch(v, f[first == kind], n)
        if kind != "uniform":
            add(str(kind), p.tidy())
            continue
        # The vest covers what moves with the spine, with its edge evened out.
        chest = who.w[:, [names.index(k) for k in ("spine_01", "spine_02", "spine_03")]].sum(1)
        _, same = np.unique(np.round(who.v * 1e4).astype(int), axis=0, return_inverse=True)
        same = same.reshape(-1)
        total = lambda at, value: np.bincount(at, value, same.max() + 1)
        smooth = total(same, chest) / np.maximum(total(same, np.ones(len(same))), 1)
        ends = same[p.f]
        for _ in range(12):
            more = sum(total(ends[:, i], smooth[ends[:, j]]) for i in range(3) for j in range(3) if i != j)
            count = 2 * total(ends.reshape(-1), np.ones(ends.size))
            smooth = np.where(count > 0, 0.5 * smooth + 0.5 * more / np.maximum(count, 1), smooth)
        vest, rest = cut(p, 0.55 - smooth[same], on_body=False)
        add("vest", vest)
        add("uniform", rest)
