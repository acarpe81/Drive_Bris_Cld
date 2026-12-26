"""Triangle patches: cutting, thickening and simple solids. Points are (x, y, s) as in shape.py."""
import numpy as np
import shapely
from scipy.spatial import cKDTree
from skimage.measure import marching_cubes

import shape


class Patch:
    """Points, triangles, normals and, where a part has a picture, picture places."""

    def __init__(self, v, f, n=None, uv=None):
        self.v = np.asarray(v, float).reshape(-1, 3)
        self.f = np.asarray(f, int).reshape(-1, 3)
        self.n = flat_normals(self.v, self.f) if n is None else np.asarray(n, float)
        self.uv = uv

    def tidy(self):
        used, back = np.unique(self.f, return_inverse=True)
        return Patch(self.v[used], back.reshape(-1, 3), self.n[used], None if self.uv is None else self.uv[used])

    def mirrored(self):
        flip = np.array([-1, 1, 1])
        return Patch(self.v * flip, self.f[:, ::-1], self.n * flip, self.uv)

    def moved(self, by):
        return Patch(self.v + by, self.f, self.n, self.uv)

    def turned(self, matrix):
        m = np.asarray(matrix, float)
        n = self.n @ np.linalg.inv(m)
        f = self.f if np.linalg.det(m) > 0 else self.f[:, ::-1]
        return Patch(self.v @ m.T, f, n / np.linalg.norm(n, axis=1, keepdims=True), self.uv)

    def pushed(self, out):
        """Moved along its normals; `out` may differ from point to point."""
        return Patch(self.v + self.n * np.reshape(out, (-1, 1)), self.f, self.n, self.uv)

    def reversed(self):
        return Patch(self.v, self.f[:, ::-1], -self.n, self.uv)


def flat_normals(v, f):
    """Smooth normals from the triangles."""
    c = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    n = np.zeros_like(v)
    for k in range(3):
        np.add.at(n, f[:, k], c)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


def faceted(p):
    """Gives every triangle its own flat shade."""
    v = p.v[p.f].reshape(-1, 3)
    f = np.arange(len(v)).reshape(-1, 3)
    return Patch(v, f, None, None if p.uv is None else p.uv[p.f].reshape(-1, 2))


def creased(p, degrees=35):
    """Smooth, but with hard edges where the surface turns by more than some degrees."""
    c = np.cross(p.v[p.f[:, 1]] - p.v[p.f[:, 0]], p.v[p.f[:, 2]] - p.v[p.f[:, 0]])
    unit = c / np.maximum(np.linalg.norm(c, axis=1, keepdims=True), 1e-12)
    _, same = np.unique(np.round(p.v, 5), axis=0, return_inverse=True)
    corners = same.reshape(-1)[p.f]
    touching = [[] for _ in range(corners.max() + 1)]
    for t, tri in enumerate(corners):
        for k in tri:
            touching[k].append(t)
    n = np.empty((len(p.f) * 3, 3))
    limit = np.cos(np.radians(degrees))
    for t, tri in enumerate(corners):
        for j, k in enumerate(tri):
            near = np.array(touching[k])
            total = c[near[unit[near] @ unit[t] > limit]].sum(0)
            n[t * 3 + j] = total / max(np.linalg.norm(total), 1e-12)
    v = p.v[p.f].reshape(-1, 3)
    return Patch(v, np.arange(len(v)).reshape(-1, 3), n, None if p.uv is None else p.uv[p.f].reshape(-1, 2))


def join(parts):
    parts = [p for p in parts if len(p.f)]
    start = np.cumsum([0] + [len(p.v) for p in parts])
    uv = None if any(p.uv is None for p in parts) else np.concatenate([p.uv for p in parts])
    return Patch(np.concatenate([p.v for p in parts]), np.concatenate([p.f + s for p, s in zip(parts, start)]), np.concatenate([p.n for p in parts]), uv)


def cut(p, value, on_body=True):
    """Splits a patch where `value`, one number for each point, changes sign. Returns (below 0, above 0)."""
    value = np.where(np.abs(value) < 1e-7, 1e-7, value)
    inside = value < 0
    f = p.f
    count = inside[f].sum(1)
    new, where = [], {}

    def between(a, b):
        key = (min(a, b), max(a, b))
        if key not in where:
            where[key] = len(p.v) + len(new)
            t = value[a] / (value[a] - value[b])
            new.append((a, b, t))
        return where[key]

    kept, rest = [f[count == 3]], [f[count == 0]]
    for few, goes, others in ((1, [], []), (2, [], [])):
        for tri in f[count == few]:
            flags = inside[tri] if few == 1 else ~inside[tri]
            k = int(np.argmax(flags))
            a, b, c = tri[k], tri[(k + 1) % 3], tri[(k + 2) % 3]
            ab, ac = between(a, b), between(a, c)
            goes.append((a, ab, ac))
            others += [(ab, b, c), (ab, c, ac)]
        if few == 1:
            kept.append(np.reshape(goes, (-1, 3)).astype(int)); rest.append(np.reshape(others, (-1, 3)).astype(int))
        else:
            rest.append(np.reshape(goes, (-1, 3)).astype(int)); kept.append(np.reshape(others, (-1, 3)).astype(int))
    v, n, uv = p.v, p.n, p.uv
    if new:
        a, b, t = np.array([m[0] for m in new]), np.array([m[1] for m in new]), np.array([m[2] for m in new])[:, None]
        fresh = p.v[a] * (1 - t) + p.v[b] * t
        turn = p.n[a] * (1 - t) + p.n[b] * t
        if on_body:
            fresh = shape.settle(fresh, 2)
            turn = shape.normals(fresh)
        v = np.concatenate([v, fresh])
        n = np.concatenate([n, turn / np.linalg.norm(turn, axis=1, keepdims=True)])
        if uv is not None:
            uv = np.concatenate([uv, p.uv[a] * (1 - t) + p.uv[b] * t])
    return tuple(Patch(v, np.concatenate(part), n, uv).tidy() for part in (kept, rest))


def outline(points, radius=0.0):
    """A shape with rounded corners, ready for `inside`."""
    area = shapely.Polygon(points)
    if radius:
        area = area.buffer(-radius, quad_segs=12).buffer(2 * radius, quad_segs=12).buffer(-radius, quad_segs=12)
    return area


def inside(area, a, b):
    """Distance from the edge of an outline: below 0 inside."""
    shapely.prepare(area)
    points = shapely.points(a, b)
    d = shapely.distance(area.boundary, points)
    return np.where(shapely.contains(area, points), -d, d)


def edges(p):
    """The open edges of a patch, as chains of point numbers in order."""
    e = np.concatenate([p.f[:, [0, 1]], p.f[:, [1, 2]], p.f[:, [2, 0]]])
    pairs = set(map(tuple, e.tolist()))
    after = {}
    for a, b in pairs:
        if (b, a) not in pairs:
            after.setdefault(a, []).append(b)
    chains = []
    while after:
        ends = {b for bs in after.values() for b in bs}
        start = next((a for a in after if a not in ends), next(iter(after)))
        chain = [start]
        while chain[-1] in after:
            nexts = after[chain[-1]]
            b = nexts.pop()
            if not nexts:
                del after[chain[-1]]
            chain.append(b)
            if b == start:
                break
        chains.append(chain)
    return chains


def walls(p, move, skip=None):
    """Strips from the open edges of a patch to the same edges moved: the thickness of a panel.
    `skip` is true for edge points that need none, such as those on the middle line."""
    v, f = [], []
    for chain in edges(p):
        for a, b in zip(chain, chain[1:]):
            if skip is not None and skip[a] and skip[b]:
                continue
            k = len(v)
            v += [p.v[a], p.v[b], p.v[b] + move[b], p.v[a] + move[a]]
            f += [(k + 1, k, k + 3), (k + 1, k + 3, k + 2)]
    q = Patch(np.reshape(v, (-1, 3)), np.reshape(f, (-1, 3)))
    # Smooth along the strip.
    _, same = np.unique(np.round(q.v, 5), axis=0, return_inverse=True)
    same = same.reshape(-1)
    n = np.zeros((same.max() + 1 if len(same) else 0, 3))
    np.add.at(n, same, q.n)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    return Patch(q.v, q.f, n[same]) if len(same) else q


def body_mesh(h, wide=1.02, high=1.72, tail=-2.5, nose=2.4):
    """The right half of the body, on a grid of `h` metres that reaches this far."""
    x, y, s = np.arange(-0.035, wide, h), np.arange(0.2, high, h), np.arange(tail, nose, h)
    ys = np.meshgrid(y, s, indexing="ij")
    grid = np.stack([shape.solid(np.full_like(ys[0], a), *ys).astype(np.float32) for a in x])
    v, f, _, _ = marching_cubes(grid, 0)
    v = shape.settle(v * h + [x[0], y[0], s[0]])
    keep = np.linalg.norm(np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]), axis=1) > 1e-9
    p = Patch(v, f[keep], shape.normals(v))
    return cut(p, -p.v[:, 0], on_body=False)[0]


def resample(points, gap, closed=False):
    points = np.asarray(points, float)
    if closed:
        points = np.concatenate([points, points[:1]])
    far = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))])
    count = max(2, int(np.ceil(far[-1] / gap)) + 1)
    at = np.linspace(0, far[-1], count)
    line = np.stack([np.interp(at, far, points[:, k]) for k in range(points.shape[1])], 1)
    return line[:-1] if closed else line


def smooth_line(points, times=3, closed=False):
    """Rounds the corners of a line by cutting them off."""
    p = np.asarray(points, float)
    for _ in range(times):
        q = np.roll(p, -1, 0) if closed else p[1:]
        r = p if closed else p[:-1]
        inner = np.stack([r * 0.75 + q * 0.25, r * 0.25 + q * 0.75], 1).reshape(-1, p.shape[1])
        p = inner if closed else np.concatenate([p[:1], inner, p[-1:]])
    return p


def sweep(line, profile, up, closed=False, caps=True):
    """Carries a cross-section along a line. `profile` is (across, out) points; `up` gives out at each point."""
    line, up = np.asarray(line, float), np.broadcast_to(np.asarray(up, float), np.shape(line)).copy()
    ahead = np.roll(line, -1, 0) - np.roll(line, 1, 0) if closed else np.gradient(line, axis=0)
    ahead /= np.maximum(np.linalg.norm(ahead, axis=1, keepdims=True), 1e-9)
    up -= ahead * (up * ahead).sum(1, keepdims=True)
    up /= np.maximum(np.linalg.norm(up, axis=1, keepdims=True), 1e-9)
    across = np.cross(ahead, up)
    profile = np.asarray(profile, float)
    m, k = len(line), len(profile)
    v = line[:, None] + across[:, None] * profile[None, :, :1] + up[:, None] * profile[None, :, 1:]
    f = []
    for i in range(m if closed else m - 1):
        for j in range(k):
            a, b, c, d = i * k + j, i * k + (j + 1) % k, ((i + 1) % m) * k + j, ((i + 1) % m) * k + (j + 1) % k
            f += [(a, b, c), (b, d, c)]
    if caps and not closed:
        for j in range(1, k - 1):
            f += [(0, j + 1, j), ((m - 1) * k, (m - 1) * k + j, (m - 1) * k + j + 1)]
    return outward(Patch(v.reshape(-1, 3), f))


def outward(p):
    """Turns a closed solid the right way out."""
    a, b, c = p.v[p.f[:, 0]], p.v[p.f[:, 1]], p.v[p.f[:, 2]]
    volume = np.einsum("ij,ij->", a, np.cross(b, c))
    # These coordinates are left-handed once they reach the game, and `write` turns the triangles over there.
    return p if volume > 0 else Patch(p.v, p.f[:, ::-1], -p.n, p.uv)


def ring(radius, sides=8, flat=1.0):
    t = np.arange(sides) * 2 * np.pi / sides
    return np.stack([np.cos(t) * radius, np.sin(t) * radius * flat], 1)


def tube(line, radius, up=(0, 1, 0), closed=False, sides=8, flat=1.0):
    return sweep(line, ring(radius, sides, flat), up, closed)


def ribbon(line, normal, width, lift):
    """A flat strip lying on the body."""
    line, normal = np.asarray(line, float), np.asarray(normal, float)
    ahead = np.gradient(line, axis=0)
    side = np.cross(ahead, normal)
    side *= width / 2 / np.maximum(np.linalg.norm(side, axis=1, keepdims=True), 1e-9)
    v = np.stack([line - side, line + side], 1).reshape(-1, 3) + np.repeat(normal, 2, 0) * lift
    i = np.arange(len(line) - 1) * 2
    f = np.concatenate([np.stack([i, i + 1, i + 2], 1), np.stack([i + 1, i + 3, i + 2], 1)])
    p = Patch(v, f, np.repeat(normal, 2, 0))
    c = np.cross(v[f[0, 1]] - v[f[0, 0]], v[f[0, 2]] - v[f[0, 0]])
    return p if c @ normal[0] > 0 else Patch(v, f[:, ::-1], p.n)


def block(size, at=(0, 0, 0), radius=0.01, power=None, tilt=0.0, detail=5):
    """A box with rounded edges. `tilt` leans it back, in radians."""
    size = np.asarray(size, float) / 2
    radius = min(radius, size.min() * 0.999)
    t = (np.arange(detail) + 0.0) / (detail - 1) * np.pi / 2
    sides = []
    # A sphere pulled apart into a box.
    lat = np.concatenate([t - np.pi / 2, t])
    lon = np.concatenate([t + q * np.pi / 2 for q in range(4)])
    v, n = [], []
    for i, a in enumerate(lat):
        for j, b in enumerate(lon):
            d = np.array([np.cos(a) * np.cos(b), np.sin(a), np.cos(a) * np.sin(b)])
            quarter = j // detail
            corner = np.array([1 if quarter in (0, 3) else -1, 1 if i >= detail else -1, 1 if quarter in (0, 1) else -1])
            v.append(corner * (size - radius) + d * radius)
            n.append(d)
    m, k = len(lat), len(lon)
    f = []
    for i in range(m - 1):
        for j in range(k):
            a, b, c, d = i * k + j, i * k + (j + 1) % k, (i + 1) * k + j, (i + 1) * k + (j + 1) % k
            f += [(a, c, b), (b, c, d)]
    for row, order in ((0, 1), (m - 1, -1)):
        ringing = [row * k + j for j in range(k)]
        for j in range(1, k - 1):
            f.append((ringing[0], ringing[j], ringing[j + 1])[::order])
    v, n = np.array(v), np.array(n)
    if tilt:
        c, s_ = np.cos(tilt), np.sin(tilt)
        m3 = np.array([[1, 0, 0], [0, c, s_], [0, -s_, c]])
        v, n = v @ m3.T, n @ m3.T
    return outward(Patch(v + at, f, n))


def lathe(profile, sides=64, axis_x=0.0):
    """Spins (radius, x) points round the x axis."""
    profile = np.asarray(profile, float)
    t = np.arange(sides) * 2 * np.pi / sides
    v = np.stack([np.broadcast_to(profile[:, 1], (sides, len(profile))) + axis_x, np.outer(np.cos(t), profile[:, 0]), np.outer(np.sin(t), profile[:, 0])], 2)
    k = len(profile)
    f = []
    for i in range(sides):
        for j in range(k - 1):
            a, b, c, d = i * k + j, i * k + j + 1, ((i + 1) % sides) * k + j, ((i + 1) % sides) * k + j + 1
            f += [(a, b, c), (b, d, c)]
    return Patch(v.reshape(-1, 3), f)


def ball(size, at=(0, 0, 0), power=(1.0, 1.0), detail=(20, 32)):
    """An egg or a rounded brick: `power` below 1 makes it boxier, up and down and round the middle."""
    a = np.linspace(-np.pi / 2, np.pi / 2, detail[0])
    b = np.arange(detail[1]) * 2 * np.pi / detail[1]
    bend = lambda t, e: np.sign(t) * np.abs(t) ** e
    A, B = np.meshgrid(a, b, indexing="ij")
    v = np.stack([bend(np.cos(A), power[0]) * bend(np.cos(B), power[1]), bend(np.sin(A), power[0]), bend(np.cos(A), power[0]) * bend(np.sin(B), power[1])], 2)
    v = v.reshape(-1, 3) * np.asarray(size, float) / 2 + at
    k = detail[1]
    f = []
    for i in range(detail[0] - 1):
        for j in range(k):
            p, q, r, t = i * k + j, i * k + (j + 1) % k, (i + 1) * k + j, (i + 1) * k + (j + 1) % k
            if i > 0: f.append((p, r, q))
            if i < detail[0] - 2: f.append((q, r, t))
    return outward(Patch(v, f))


def prism(area, depth, matrix, at):
    """A flat outline given thickness. `matrix` rows are where its across, up and thickness go."""
    tri = shapely.constrained_delaunay_triangles(area)
    pts, f = [], []
    for t in tri.geoms:
        c = shapely.get_coordinates(t)[:3]
        k = len(pts)
        pts += c.tolist()
        f.append((k, k + 1, k + 2))
    pts = np.array(pts)
    m = np.asarray(matrix, float)
    front = Patch(np.c_[pts, np.full(len(pts), depth / 2)] @ m + at, f)
    back = Patch(np.c_[pts, np.full(len(pts), -depth / 2)] @ m + at, f)
    out = m[2]
    fix = lambda p, d: p if (np.cross(p.v[p.f[0, 1]] - p.v[p.f[0, 0]], p.v[p.f[0, 2]] - p.v[p.f[0, 0]]) @ d) > 0 else p.reversed()
    front, back = fix(front, out), fix(back, -out)
    front.n[:], back.n[:] = out / np.linalg.norm(out), -out / np.linalg.norm(out)
    v, g = [], []
    for loop in [area.exterior, *area.interiors]:
        c = shapely.get_coordinates(loop)
        if (loop is area.exterior) != shapely.is_ccw(loop):
            c = c[::-1]
        for a, b in zip(c, c[1:]):
            k = len(v)
            v += [(*a, -depth / 2), (*b, -depth / 2), (*b, depth / 2), (*a, depth / 2)]
            g += [(k, k + 1, k + 2), (k, k + 2, k + 3)]
    side = Patch(np.array(v) @ m + at, g if np.linalg.det(m) > 0 else np.array(g)[:, ::-1])
    return join([front, back, side])
