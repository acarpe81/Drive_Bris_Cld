"""Bodies: shapes from MakeHuman's free (CC0) base figure, dressed in clothes cut from the same figure.

Everything is in metres with z up. People face +y here, which is -z in Godot, and their left is -x.
"""
import json
import math

import bpy # before bmesh, which it brings with it
import bmesh
import numpy as np
from scipy.spatial import cKDTree as KDTree

# What each part of a person is, for the shader (shaders/person.gdshader).
SKIN, TOP, BOTTOM, HAIR, SHOE, HAT, BAG, PHONE, EYE, SHIRT = range(10)
PARTS = 16

BONES = ['pelvis', 'spine_01', 'spine_02', 'spine_03', 'neck_01', 'head',
         'clavicle_l', 'upperarm_l', 'lowerarm_l', 'hand_l', 'clavicle_r', 'upperarm_r', 'lowerarm_r', 'hand_r',
         'thigh_l', 'calf_l', 'foot_l', 'ball_l', 'thigh_r', 'calf_r', 'foot_r', 'ball_r']


def to_metres(v):
    """MakeHuman: decimetres, y up, facing +z."""
    v = np.asarray(v, float)
    return np.stack([-v[..., 0], v[..., 2], v[..., 1]], -1) * 0.1


def step(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(p, seed=0):
    """Smooth bumps between -1 and 1."""
    out = np.zeros(len(p))
    rng = np.random.default_rng(seed)
    for _ in range(7):
        d = rng.normal(size=3)
        out += np.sin(p @ d + rng.random() * 6.28)
    return out / 4


class Source:
    """The MakeHuman files that are used, from a copy of its data folder and the rigs of MPFB."""

    def __init__(self, data, rigs):
        self.data = data
        self.verts, self.faces, self.groups = [], [], {}
        group = ''
        for line in open(f'{data}/3dobjs/base.obj'):
            bits = line.split()
            if not bits:
                continue
            if bits[0] == 'v':
                self.verts.append([float(x) for x in bits[1:4]])
            elif bits[0] == 'g':
                group = bits[1]
            elif bits[0] == 'f':
                self.groups.setdefault(group, []).append([int(b.split('/')[0]) - 1 for b in bits[1:]])
        self.verts = np.array(self.verts)
        self.rig = json.load(open(f'{rigs}/rig.game_engine.json'))
        self.rig = self.rig.get('bones', self.rig)
        weights = json.load(open(f'{rigs}/weights.game_engine.json'))['weights']
        self.fingers = [b for b in self.rig if b[:-2].rstrip('_0123') in ('thumb', 'index', 'middle', 'ring', 'pinky')]
        self.all_bones = BONES + self.fingers
        self.weights = np.zeros((len(self.verts), len(self.all_bones)))
        for bone, pairs in weights.items():
            if bone in self.all_bones:
                for i, w in pairs:
                    self.weights[i, self.all_bones.index(bone)] = w
        self.weights /= np.maximum(self.weights.sum(1, keepdims=True), 1e-9)

    def shape(self, mix):
        verts = self.verts.copy()
        for name, amount in mix.items():
            for line in open(f'{self.data}/targets/{name}.target'):
                if line[0] == '#' or not line.strip():
                    continue
                i, x, y, z = line.split()
                verts[int(i)] += np.array([float(x), float(y), float(z)]) * amount
        return verts


class Body:
    """One person's figure: vertices in metres standing on the ground, joints and weights."""

    def __init__(self, source, mix, height):
        self.source = source
        verts = to_metres(source.shape(mix))
        ground = verts[self._ids('joint-ground')].mean(0)
        verts -= ground
        body = self._ids('body')
        self.scale = height / verts[body, 2].max()
        self.v = verts * self.scale
        self.w = source.weights.copy()
        self.heads, self.tails = {}, {}
        for bone in source.all_bones:
            for end, store in (('head', self.heads), ('tail', self.tails)):
                store[bone] = self.v[self._ids(source.rig[bone][end]['cube_name'])].mean(0)
        self._curl_fingers()
        self.w = self._merge_fingers(self.w)

    def _ids(self, group):
        return sorted({i for f in self.source.groups[group] for i in f})

    def _curl_fingers(self):
        """Relaxes the hands, which are flat with the fingers spread in the original."""
        names = self.source.all_bones
        for side in 'lr':
            wrist = self.heads[f'hand_{side}']
            along = self.heads[f'middle_01_{side}'] - wrist
            along /= np.linalg.norm(along)
            across = self.heads[f'index_01_{side}'] - self.heads[f'pinky_01_{side}']
            across /= np.linalg.norm(across)
            for finger, turns in (('index', (24, 30, 18)), ('middle', (28, 36, 22)), ('ring', (32, 40, 24)), ('pinky', (34, 42, 24)), ('thumb', (6, 14, 10))):
                for joint in (3, 2, 1):
                    bone = f'{finger}_0{joint}_{side}'
                    chain = [names.index(f'{finger}_0{j}_{side}') for j in range(joint, 4)]
                    at = self.heads[bone]
                    angle = math.radians(turns[joint - 1]) * (1 if side == 'r' else -1)
                    c, s = math.cos(angle), math.sin(angle)
                    share = self.w[:, chain].sum(1)[:, None]
                    rel = self.v - at
                    turned = rel * c + np.cross(across, rel) * s + (rel @ across)[:, None] * across * (1 - c)
                    self.v += (turned - rel) * share

    def _merge_fingers(self, w):
        names = self.source.all_bones
        out = w[:, :len(BONES)].copy()
        for side in 'lr':
            out[:, BONES.index(f'hand_{side}')] += w[:, [i for i, n in enumerate(names) if i >= len(BONES) and n.endswith('_' + side)]].sum(1)
        return out

    def piece(self, group, keep=None):
        """A Piece made of the faces of a group whose corners all pass keep(vertex positions)."""
        faces = self.source.groups[group]
        if keep is not None:
            good = keep(self.v) if callable(keep) else keep
            faces = [f for f in faces if all(good[i] for i in f)]
        ids = sorted({i for f in faces for i in f})
        place = {i: n for n, i in enumerate(ids)}
        return Piece(self.v[ids].copy(), [[place[i] for i in f] for f in faces], self.w[ids].copy())


class Piece:
    """A bit of mesh with weights, a part number and a colour for each vertex."""

    def __init__(self, v, f, w, part=SKIN, colour=None):
        self.v, self.f, self.w, self.part = np.asarray(v, float), f, w, part
        self.c = np.ones((len(self.v), 3)) if colour is None else colour

    def edges(self):
        pairs = {(min(a, b), max(a, b)) for f in self.f for a, b in zip(f, f[1:] + f[:1])}
        return np.array(sorted(pairs))

    def rim(self):
        """Vertices on an open edge."""
        count = {}
        for f in self.f:
            for a, b in zip(f, f[1:] + f[:1]):
                key = (min(a, b), max(a, b))
                count[key] = count.get(key, 0) + 1
        return sorted({i for key, n in count.items() if n == 1 for i in key})

    def normals(self):
        n = np.zeros_like(self.v)
        for f in self.f:
            p = self.v[f]
            normal = np.cross(p[2 % len(f)] - p[0], p[-1] - p[1]) if len(f) > 3 else np.cross(p[1] - p[0], p[2] - p[0])
            n[f] += normal
        return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)

    def smooth(self, times, amount=0.5, where=None, hold_rim=True):
        edges = self.edges()
        count = np.bincount(edges.ravel(), minlength=len(self.v))[:, None]
        share = np.full((len(self.v), 1), amount) if where is None else (amount * where)[:, None]
        if hold_rim:
            share[self.rim()] = 0
        for _ in range(times):
            total = np.zeros_like(self.v)
            np.add.at(total, edges[:, 0], self.v[edges[:, 1]])
            np.add.at(total, edges[:, 1], self.v[edges[:, 0]])
            self.v += (total / np.maximum(count, 1) - self.v) * share
        return self

    def swell(self, amount):
        self.v += self.normals() * np.broadcast_to(np.asarray(amount, float).reshape(-1, 1) if np.ndim(amount) else amount, (len(self.v), 1))
        return self

    def _through_blender(self, change):
        bm = bmesh.new()
        layer = bm.verts.layers.deform.verify()
        colour = bm.verts.layers.float_vector.new('c')
        for p, w, c in zip(self.v, self.w, self.c):
            vert = bm.verts.new(p)
            vert[colour] = c
            for i in np.nonzero(w > 1e-4)[0]:
                vert[layer][int(i)] = float(w[i])
        bm.verts.ensure_lookup_table()
        for f in self.f:
            try:
                bm.faces.new([bm.verts[i] for i in f])
            except ValueError:
                pass
        change(bm)
        bm.verts.index_update()
        self.v = np.array([v.co[:] for v in bm.verts])
        self.c = np.array([v[colour][:] for v in bm.verts])
        self.w = np.zeros((len(self.v), len(BONES)))
        for n, vert in enumerate(bm.verts):
            for i, w in vert[layer].items():
                self.w[n, i] = w
        self.w /= np.maximum(self.w.sum(1, keepdims=True), 1e-9)
        self.f = [[v.index for v in f.verts] for f in bm.faces]
        bm.free()
        return self

    def cut(self, at, out, only=None):
        """Cuts along a plane and drops the side that `out` points to, where only(position) is true."""
        def change(bm):
            faces = [f for f in bm.faces if only is None or only(f.calc_center_median())]
            geom = faces + list({e for f in faces for e in f.edges}) + list({v for f in faces for v in f.verts})
            bmesh.ops.bisect_plane(bm, geom=geom, plane_co=at, plane_no=out, clear_outer=True, dist=1e-5)
        return self._through_blender(change)


def join(pieces):
    v, f, w, c, part = [], [], [], [], []
    start = 0
    for p in pieces:
        v.append(p.v)
        w.append(p.w)
        c.append(p.c)
        f += [[i + start for i in face] for face in p.f]
        part += [p.part] * len(p.v)
        start += len(p.v)
    out = Piece(np.concatenate(v), f, np.concatenate(w), 0, np.concatenate(c))
    out.parts = np.array(part)
    return out


def bound_to(v, bone):
    w = np.zeros((len(v), len(BONES)))
    w[:, BONES.index(bone)] = 1
    return w


def ball(centre, size, part, bone, rows=8, columns=12, power=1.0):
    """A squashed ball, or with a smaller power a rounded box."""
    v, f = [], []
    for r in range(rows + 1):
        a = math.pi * r / rows
        for c in range(columns):
            b = math.tau * c / columns
            p = np.array([math.sin(a) * math.cos(b), math.sin(a) * math.sin(b), math.cos(a)])
            v.append(np.sign(p) * np.abs(p) ** power)
    for r in range(rows):
        for c in range(columns):
            d = (c + 1) % columns
            f.append([r * columns + c, (r + 1) * columns + c, (r + 1) * columns + d, r * columns + d])
    v = np.array(v) * np.array(size) + np.array(centre)
    return Piece(v, f, bound_to(v, bone), part)


def fuse(pieces, size=0.011, rounds=4, part=TOP):
    """Closes every piece, melts them into one skin and smooths it, the way cloth hangs over things."""
    whole = join(pieces)
    mesh = bpy.data.meshes.new('fuse')
    mesh.from_pydata(whole.v.tolist(), [], whole.f)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(mesh)
    bm.free()
    thing = bpy.data.objects.new('fuse', mesh)
    bpy.context.collection.objects.link(thing)
    change = thing.modifiers.new('remesh', 'REMESH')
    change.mode = 'VOXEL'
    change.voxel_size = size
    done = thing.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    v = np.array([p.co[:] for p in done.vertices])
    f = [list(p.vertices) for p in done.polygons]
    bpy.data.objects.remove(thing)
    out = Piece(v, f, weights_from(whole, v), part)
    return out.smooth(rounds, 0.5)


def weights_from(source, v, near=6):
    tree = KDTree(source.v)
    distance, index = tree.query(v, k=near)
    share = 1 / np.maximum(distance, 1e-4) ** 2
    w = (source.w[index] * share[..., None]).sum(1)
    return w / w.sum(1, keepdims=True)


def thin(piece, triangles):
    """Leaves out vertices until about this many triangles are left."""
    was = sum(len(f) - 2 for f in piece.f)
    if was <= triangles:
        return piece
    mesh = bpy.data.meshes.new('thin')
    mesh.from_pydata(piece.v.tolist(), [], piece.f)
    thing = bpy.data.objects.new('thin', mesh)
    bpy.context.collection.objects.link(thing)
    change = thing.modifiers.new('thin', 'DECIMATE')
    change.ratio = triangles / was
    done = thing.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    v = np.array([p.co[:] for p in done.vertices])
    f = [list(p.vertices) for p in done.polygons]
    bpy.data.objects.remove(thing)
    out = Piece(v, f, weights_from(piece, v, 3), piece.part)
    distance, index = KDTree(piece.v).query(v, k=3)
    share = 1 / np.maximum(distance, 1e-5)
    out.c = (piece.c[index] * share[..., None]).sum(1) / share.sum(1, keepdims=True)
    return out
