"""The sheet metal of a box on wheels, unrolled. A place on it is (u, y): metres round the outside from the middle of
the back to the middle of the front, and metres up. Only the right half is described; the left is its mirror image.
Points in space are (x, y, s) as in tools/police_car: right, up and ahead."""
import numpy as np
import shapely

import mesh
from mesh import Patch


class Skin:
    def __init__(self, wide, back, front, low, high, round_front, round_back, lean=lambda y: 0 * y, narrow=lambda y: 0 * y):
        self.wide, self.back, self.front, self.low, self.high = wide, back, front, low, high
        self.lean, self.narrow = lean, narrow
        self.rf, self.rb = round_front, round_back
        t = np.linspace(0, np.pi / 2, 13)
        line = [(0, back)]
        line += [(wide - round_back + round_back * np.sin(a), back + round_back - round_back * np.cos(a)) for a in t]
        line += [(wide - round_front + round_front * np.cos(a), front - round_front + round_front * np.sin(a)) for a in t]
        line += [(0, front)]
        self.line = np.array(line)
        self.far = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(self.line, axis=0), axis=1))])
        self.end = self.far[-1]  # the middle of the front
        self.side_from, self.side_to = self.far[13], self.far[14]

    def at_side(self, s):
        """Where along the outside a place on the straight side is, s metres ahead."""
        return self.side_from + (np.asarray(s, float) - (self.back + self.rb))

    def at_front(self, x):
        return self.end - np.asarray(x, float)

    def _flat(self, u, y):
        x, s = np.interp(u, self.far, self.line[:, 0]), np.interp(u, self.far, self.line[:, 1])
        ahead = np.clip((s - (self.front - 1.0)) / 1.0, 0, 1)
        return np.stack([x * (1 - self.narrow(y) / self.wide), y, s - self.lean(y) * ahead], -1)

    def place(self, u, y, lift=0.0):
        u, y = np.asarray(u, float), np.asarray(y, float)
        return self._flat(u, y) + self.normal(u, y) * np.reshape(lift, (-1, 1) if np.ndim(lift) else ())

    def normal(self, u, y):
        e = 0.006
        du = self._flat(np.clip(u + e, 0, self.end), y) - self._flat(np.clip(u - e, 0, self.end), y)
        dy = self._flat(u, y + e) - self._flat(u, y - e)
        n = np.cross(dy, du)
        return n / np.linalg.norm(n, axis=-1, keepdims=True)

    def breaks(self, gap=0.14):
        """Lines to cut every panel along: close together on the corners, and enough elsewhere for dents."""
        u = [self.far]
        for a, b in zip(self.far, self.far[1:]):
            if b - a > gap:
                u.append(np.linspace(a, b, int(np.ceil((b - a) / gap)) + 1))
        return np.unique(np.concatenate(u)), np.arange(self.low - 0.24, self.high + 0.5, 0.12)

    def panel(self, area, lift=0.0):
        """Part of the skin, from its outline in (u, y)."""
        us, ys = self.breaks()
        v, f = [], []
        box = area.bounds
        shapely.prepare(area)
        for a, b in zip(us, us[1:]):
            if b <= box[0] or a >= box[2]:
                continue
            for c, d in zip(ys, ys[1:]):
                if d <= box[1] or c >= box[3]:
                    continue
                bit = shapely.intersection(area, shapely.box(a, c, b, d))
                for part in getattr(bit, "geoms", [bit]):
                    if part.geom_type != "Polygon" or part.area < 1e-9:
                        continue
                    for tri in shapely.constrained_delaunay_triangles(part).geoms:
                        k = len(v)
                        v += shapely.get_coordinates(tri)[:3].tolist()
                        f.append((k, k + 1, k + 2))
        if not f:
            return Patch(np.zeros((0, 3)), np.zeros((0, 3)))
        return self.lay(np.array(v), f, lift)

    def lay(self, flat, f, lift=0.0):
        p = Patch(self.place(flat[:, 0], flat[:, 1], lift), f, self.normal(flat[:, 0], flat[:, 1]))
        p.flat = flat
        a, b, c = (p.v[p.f[:, k]] for k in range(3))
        turned = np.einsum("ij,ij->i", np.cross(b - a, c - a), p.n[p.f[:, 0]]) < 0
        p.f[turned] = p.f[turned][:, ::-1]
        return p

    def edge(self, area, deep, lift=0.0):
        """The sides of a hole in the skin, or of something that stands out from it if `deep` is below 0."""
        parts = []
        for ring in [area.exterior, *area.interiors]:
            c = shapely.get_coordinates(ring.segmentize(0.12))
            top, low = self.place(c[:, 0], c[:, 1], lift), self.place(c[:, 0], c[:, 1], lift - deep)
            v, f = [], []
            middle = shapely.get_coordinates(area.centroid)[0]
            for i in range(len(c) - 1):
                k = len(v)
                v += [top[i], top[i + 1], low[i + 1], low[i]]
                f += [(k, k + 1, k + 2), (k, k + 2, k + 3)]
            p = Patch(np.array(v), f)
            inward = self.place(*middle) - p.v
            if ((p.n * inward).sum() > 0) != (deep > 0):
                p = p.reversed()
            parts.append(p)
        return mesh.join(parts)

    def side(self, points):
        """An outline given as (s, y) on the straight side."""
        return shapely.Polygon([(float(self.at_side(s)), y) for s, y in points])

    def nose(self, points):
        """An outline given as (x, y) on the front."""
        return shapely.Polygon([(float(self.at_front(x)), y) for x, y in points])

    def tail(self, points):
        return shapely.Polygon(points)

    def lid(self, y, wall=0.07, without=None):
        """The roof, with its edge rounded over by `wall` metres and an opening `without` it, in (x, s). The right half."""
        us = self.breaks()[0]
        rows, normals = [], []
        for a in np.linspace(0, np.pi / 2, 5):
            n = self.normal(us, np.full(len(us), y))
            n[:, 1] = 0
            n /= np.linalg.norm(n, axis=1, keepdims=True)
            rows.append(self.place(us, np.full(len(us), y)) - n * wall * (1 - np.cos(a)) + [0, wall * np.sin(a), 0])
            normals.append(n * np.cos(a) + [0, np.sin(a), 0])
        rows[-1][:, 0] = np.maximum(rows[-1][:, 0], 0)
        for r in rows:
            r[[0, -1], 0] = 0
        m = len(us)
        v, n = np.concatenate(rows), np.concatenate(normals)
        f = []
        for i in range(4):
            for j in range(m - 1):
                a, b, c, d = i * m + j, i * m + j + 1, (i + 1) * m + j, (i + 1) * m + j + 1
                f += [(a, b, c), (b, d, c)]
        side = Patch(v, f, n)
        a, b, c = (side.v[side.f[:, k]] for k in range(3))
        turned = np.einsum("ij,ij->i", np.cross(b - a, c - a), side.n[side.f[:, 0]]) < 0
        side.f[turned] = side.f[turned][:, ::-1]
        # The top in squares, so that it can dent.
        ring = rows[-1][:, [0, 2]]
        area = shapely.Polygon(ring).buffer(0)
        if without:
            at = side.v[side.f].mean(1)
            side.f = side.f[~shapely.contains_xy(without.buffer(0.1, join_style="mitre", cap_style="flat").intersection(shapely.box(-1, -9, without.bounds[2], 9)), at[:, 0], at[:, 2])]
            area = area.difference(without)
        top = flat(area, y + wall)
        return mesh.join([side, top])


def flat(area, y, gap=0.25, up=1):
    """A level sheet, from its outline in (x, s)."""
    v, f = [], []
    x0, s0, x1, s1 = area.bounds
    for a in np.arange(x0, x1, gap):
        for b in np.arange(s0, s1, gap):
            bit = area.intersection(shapely.box(a, b, a + gap, b + gap))
            for part in getattr(bit, "geoms", [bit]):
                if part.geom_type != "Polygon" or part.area < 1e-9:
                    continue
                for tri in shapely.constrained_delaunay_triangles(part).geoms:
                    c = shapely.get_coordinates(tri)[:3]
                    k = len(v)
                    v += [(p[0], y, p[1]) for p in c]
                    f.append((k, k + 1, k + 2))
    p = Patch(np.array(v), f)
    n = np.zeros_like(p.v)
    n[:, 1] = up
    wrong = np.cross(p.v[p.f[:, 1]] - p.v[p.f[:, 0]], p.v[p.f[:, 2]] - p.v[p.f[:, 0]])[:, 1] * up < 0
    p.f[wrong] = p.f[wrong][:, ::-1]
    return Patch(p.v, p.f, n)
