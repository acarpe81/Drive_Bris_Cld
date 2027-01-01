"""How the officer gets out of the police car, and how the two of them move in the arrest.

Everything here is measured from the middle of a car, on the ground: x to its right, y ahead and z up. Both people
move on one clock, so that hands stay on what they hold. EVENTS says when things happen that the game has to act
on (scripts/arrest.gd), in seconds from the start of the arrest.
"""
import math

import numpy as np

from move import FPS, X, Z, lean, turn

LENGTH = 14.0
EVENTS = {'hit': 0.75, 'smash': 1.45, 'baton_away': 1.95, 'unlock': 2.60, 'door_open': 3.30, 'grab': 4.05, 'land': 5.55, 'cuff_1': 8.35, 'cuff_2': 9.45, 'up': 10.0}
OUT_EVENTS = {'door': 0.25, 'door_open': 0.95, 'away': 2.3}

WINDOW = np.array([0.80, 0.22, 1.17]) # where the baton lands
LATCH = np.array([0.80, -0.14, 0.99]) # the back corner of the door, at the bottom of its window
HINGE = np.array([0.86, 0.90])
DOWN = np.array([0.55, -0.835, 0]) # the way his head points on the ground
BESIDE = np.array([0.835, 0.55, 0]) # away from the car, across him
LYING = np.array([1.42, -0.86, 0.125]) # his hips on the ground
STANDS = np.array([1.62, -1.02, 0])


def ease(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)


def facing(degrees):
    a = math.radians(degrees)
    return np.array([-math.sin(a), math.cos(a), 0])


def upright(head, front):
    """The turn that points somebody's head and front in two directions."""
    z = np.array(head, float) / np.linalg.norm(head)
    y = np.array(front, float) - z * (z @ np.array(front, float))
    y /= np.linalg.norm(y)
    return np.stack([np.cross(y, z), y, z], 1)


def between_turns(a, b, t):
    rel = a.T @ b
    angle = math.acos(np.clip((np.trace(rel) - 1) / 2, -1, 1))
    axis = np.array([rel[2, 1] - rel[1, 2], rel[0, 2] - rel[2, 0], rel[1, 0] - rel[0, 1]])
    if np.linalg.norm(axis) < 1e-9:
        return a
    return a @ turn(axis / np.linalg.norm(axis), math.degrees(angle) * t)


class Track:
    """Values at some moments, and what lies between them. A value may be a function of the bones."""

    def __init__(self, *keys):
        self.keys = sorted(keys, key=lambda k: k[0])

    def __call__(self, t):
        keys = self.keys
        if t <= keys[0][0]:
            return self._plain(keys[0][1])
        for (a, p), (b, q) in zip(keys, keys[1:]):
            if t <= b:
                u = ease((t - a) / (b - a))
                if callable(p) or callable(q):
                    return lambda g, place, p=p, q=q: self._now(p, g, place) * (1 - u) + self._now(q, g, place) * u
                p, q = np.asarray(p, float), np.asarray(q, float)
                return between_turns(p, q, u) if p.shape == (3, 3) else p * (1 - u) + q * u
        return self._plain(keys[-1][1])

    @staticmethod
    def _plain(v):
        return v if callable(v) else np.asarray(v, float)

    @staticmethod
    def _now(v, g, place):
        return v(g, place) if callable(v) else np.asarray(v, float)


def on(bone, x, y, z):
    """A place that moves with one of the person's own bones."""
    return lambda g, place: place(bone) + g[bone] @ np.array([x, y, z], float)


class Steps:
    """Feet for somebody whose body moves along `path`: one foot at a time goes where the body will be."""

    BEAT = 0.30

    def __init__(self, path, turned, length, wide=0.11, ankle=0.08):
        self.moves = {'l': [], 'r': []}
        self.wide, self.ankle = wide, ankle
        now = {s: self._place(path(0), float(turned(0)), s) for s in 'lr'}
        self.first = dict(now)
        side = 'r'
        t = 0.0
        while t < length:
            ahead = min(t + self.BEAT * 1.5, length)
            for s in (side, 'l' if side == 'r' else 'r'):
                goal = self._place(path(ahead), float(turned(ahead)), s)
                if np.linalg.norm(goal[:2] - now[s][:2]) > 0.07 or abs(goal[2] - now[s][2]) > 14:
                    self.moves[s].append((t, now[s], goal))
                    now[s] = goal
                    side = 'l' if s == 'r' else 'r'
                    t += self.BEAT
                    break
            else:
                t += 1 / FPS

    def _place(self, at, turned, s):
        a = math.radians(turned)
        right = np.array([math.cos(a), math.sin(a)]) * (self.wide if s == 'r' else -self.wide)
        return np.array([at[0] + right[0], at[1] + right[1], turned])

    def __call__(self, t, s):
        """Where the ankle is, how the foot tips, and where it points."""
        at, tip, high = self.first[s], 0.0, 0.0
        for start, a, b in self.moves[s]:
            if t >= start:
                u = min((t - start) / self.BEAT, 1)
                at = a * (1 - ease(u)) + b * ease(u)
                far = min(np.linalg.norm(b[:2] - a[:2]), 0.6)
                high = math.sin(math.pi * u) * (0.045 + 0.12 * far)
                tip = -math.sin(math.pi * u) * 24 * min(far / 0.3, 1)
        return np.array([at[0], at[1], self.ankle + high]), tip, at[2]


def assemble(mover, length, tracks, steps=None, rate=FPS):
    """The poses for Mover.solve(), from tracks for each part of the body."""
    h = mover.h
    poses = []
    for i in range(round(length * rate) + 1):
        t = i / rate
        now = {name: track(t) for name, track in tracks.items()}
        pose = {'hips': now['hips'] - h['pelvis'], 'pelvis': now['pelvis'], 'spine': tuple(now['spine']), 'head': tuple(now['head']), 'shrug': float(now.get('shrug', 0))}
        for s, sign in (('l', -1), ('r', 1)):
            pose[f'arm_{s}'] = (0, 8, 14, 20)
            pose[f'reach_{s}'] = (now[f'hand_{s}'], now[f'elbow_{s}'])
            given = now.get(f'foot_{s}')
            planted = steps(t, s) if steps else None
            share = float(now.get(f'kneel_{s}', 1 if planted is None else 0))
            if planted is None:
                at, tip, way = given[:3], given[3], given[4]
            elif share > 0:
                at, tip, way = planted[0] * (1 - share) + given[:3] * share, planted[1] * (1 - share) + given[3] * share, planted[2] * (1 - share) + given[4] * share
                at = at + [0, 0, 0.05 * math.sin(math.pi * share)]
            else:
                at, tip, way = planted
            pose[f'foot_{s}'] = (at, tip, 8 - sign * way)
            pose[f'toes_{s}'] = max(-tip, 0) * 0.8
            knee = facing(way - sign * 9) + [0, 0, 0.05]
            if f'knee_{s}' in now:
                bent = float(now.get(f'kneel_{s}', 1))
                knee = knee * (1 - bent) + now[f'knee_{s}'] * bent
            pose[f'knee_{s}'] = knee
        poses.append(pose)
    return poses


def moved(poses, mover, at, degrees):
    """The same movement measured from a place on the ground, facing a way there."""
    back = turn(Z, -degrees)
    at = np.array([at[0], at[1], 0.0])
    out = []
    for pose in poses:
        turns, root = mover.solve(pose)
        out.append(({bone: back @ g for bone, g in turns.items()}, back @ (root - at)))
    return out


# --- The suspect ----------------------------------------------------------------------------------

def suspect(mover):
    """Sits at the wheel, is dragged out on to his front, handcuffed, and stood up."""
    seat = np.array([0.36, 0.10, 0.45])
    sat = lean(-24, 0, 0)
    prone = upright(DOWN, (0, 0, -1))
    e = EVENTS
    lie = e['land']
    near, far = BESIDE, -BESIDE # his left side is the one away from the car
    turned = -146.6 # facing the way he lay
    way = facing(turned)
    kneel = LYING + DOWN * 0.10
    small = on('pelvis', 0.03, -0.17, 0.10) # the small of the back
    cuffed_r, cuffed_l = on('pelvis', 0.045, -0.165, 0.10), on('pelvis', -0.045, -0.175, 0.12)
    wheel_r, wheel_l = np.array([0.53, 0.50, 0.86]), np.array([0.19, 0.50, 0.86])
    knees = LYING - DOWN * 0.36
    feet = LYING - DOWN * 0.79
    tracks = {
        'hips': Track((0, seat), (e['hit'], seat), (e['hit'] + 0.15, seat + [-0.03, 0, 0.01]), (e['smash'], seat), (e['smash'] + 0.18, seat + [-0.07, 0.02, 0.0]), (e['grab'], seat + [-0.04, 0, 0]),
                      (e['grab'] + 0.22, seat + [0.02, 0, 0.02]), (4.75, (0.78, 0.02, 0.50)), (5.15, (1.10, -0.34, 0.46)), (lie, LYING), (lie + 0.12, LYING + [0, 0, 0.02]), (lie + 0.26, LYING),
                      (e['up'], LYING), (e['up'] + 0.8, kneel - DOWN * 0.30 + [0, 0, 0.36]), (e['up'] + 1.15, kneel - DOWN * 0.28 + [0, 0, 0.42]), (e['up'] + 2.1, STANDS + [0, 0, mover.stand - 0.03]),
                      (e['up'] + 2.5, STANDS + [0, 0, mover.stand - 0.012])),
        'pelvis': Track((0, sat), (e['smash'], sat), (e['smash'] + 0.2, lean(-24, -9, 0)), (e['grab'], lean(-24, -7, 0)), (4.75, upright((0.62, -0.35, 0.62), (-0.1, 0.9, 0.35))), (5.15, upright((0.72, -0.62, 0.30), (0.45, 0.62, -0.45))),
                        (lie, prone), (e['up'], prone), (e['up'] + 0.8, upright(DOWN * 0.75 + [0, 0, 0.65], DOWN * 0.65 - [0, 0, 0.75])), (e['up'] + 1.15, upright(DOWN * 0.35 + [0, 0, 1], DOWN - [0, 0, 0.35])),
                        (e['up'] + 2.1, lean(12, 0, turned + 360)), (e['up'] + 2.6, lean(4, 0, turned + 360))),
        'spine': Track((0, (14, 0, 0)), (e['hit'], (14, 0, 0)), (e['hit'] + 0.12, (18, -8, -8)), (e['smash'], (16, -5, -14)), (e['smash'] + 0.18, (32, -26, 10)), (2.6, (26, -20, 4)), (e['grab'], (20, -16, -10)), (e['grab'] + 0.25, (18, 4, -14)),
                       (4.75, (14, 14, -8)), (5.15, (4, 6, 0)), (lie, (-6, 0, 0)), (lie + 0.15, (-10, 0, 0)), (lie + 0.4, (-3, 0, 0)), (e['up'], (-3, 0, 0)), (e['up'] + 0.8, (10, 0, 0)), (e['up'] + 2.1, (16, 0, 0)), (LENGTH, (12, 0, 3))),
        'head': Track((0, (4, 0, 0)), (0.35, (4, 0, -40)), (e['hit'], (2, 0, -62)), (e['hit'] + 0.12, (8, -8, -50)), (e['smash'], (4, 0, -62)), (e['smash'] + 0.18, (30, -14, 34)), (2.2, (26, -8, 20)), (2.9, (10, 0, -48)), (e['grab'], (10, 0, -52)),
                      (4.75, (10, 10, -20)), (5.15, (-16, 0, 10)), (lie, (-20, 0, 40)), (lie + 0.25, (-4, 0, 66)), (e['cuff_1'], (-2, 0, 60)), (e['up'], (-2, 0, 60)), (e['up'] + 0.8, (0, 0, 10)), (e['up'] + 2.1, (24, 0, 0)), (LENGTH - 1.2, (20, 0, 10)), (LENGTH, (22, 0, -14))),
        'shrug': Track((0, 0), (e['smash'], 0), (e['smash'] + 0.15, 12), (e['grab'], 6), (lie, 4), (e['cuff_1'], 0), (LENGTH, 0)),
        'hand_r': Track((0, wheel_r), (e['smash'], wheel_r), (e['smash'] + 0.16, on('head', 0.13, 0.15, 0.03)), (2.7, on('head', 0.13, 0.17, -0.02)), (e['grab'], on('spine_03', 0.27, 0.22, -0.02)), (e['grab'] + 0.3, (0.76, 0.05, 0.98)), (4.75, (1.22, -0.12, 0.72)),
                        (5.15, (1.62, -0.62, 0.42)), (lie, LYING + DOWN * 0.62 + far * 0.36 + [0, 0, -0.07]), (6.9, LYING + DOWN * 0.60 + far * 0.36 + [0, 0, -0.07]), (8.7, LYING + DOWN * 0.58 + far * 0.36 + [0, 0, -0.07]), (9.0, on('pelvis', 0.36, -0.02, 0.22)),
                        (e['cuff_2'] - 0.12, cuffed_r), (LENGTH, cuffed_r)),
        'hand_l': Track((0, wheel_l), (e['smash'], wheel_l), (e['smash'] + 0.2, on('head', -0.02, 0.19, 0.05)), (2.7, on('head', -0.05, 0.20, 0.0)), (e['grab'], on('spine_03', -0.16, 0.30, 0.02)), (e['grab'] + 0.35, wheel_l + [0.04, 0, 0]), (4.55, (0.42, 0.40, 0.84)), (5.0, (1.0, 0.0, 0.60)),
                        (lie, LYING + DOWN * 0.66 + near * 0.34 + [0, 0, -0.07]), (7.3, LYING + DOWN * 0.62 + near * 0.36 + [0, 0, -0.07]), (7.75, on('pelvis', -0.34, -0.06, 0.20)), (e['cuff_1'] - 0.15, small), (e['cuff_2'] - 0.12, cuffed_l), (LENGTH, cuffed_l)),
        'elbow_r': Track((0, (0.6, -0.3, -1)), (e['grab'], (0.8, 0, -0.8)), (4.75, (0.3, -0.4, -1)), (lie, (1, -0.25, -0.3)), (8.7, (1, -0.25, -0.3)), (9.0, (1, -0.5, 0.2)), (e['cuff_2'], (1, -0.55, 0)), (LENGTH, (1, -0.6, 0))),
        'elbow_l': Track((0, (-0.6, -0.3, -1)), (lie, (-1, -0.25, -0.3)), (7.3, (-1, -0.25, -0.3)), (7.75, (-1, -0.5, 0.2)), (e['cuff_1'], (-1, -0.55, 0)), (LENGTH, (-1, -0.6, 0))),
        'foot_r': Track((0, (0.46, 0.88, 0.32, 18, -4)), (e['grab'] + 0.2, (0.46, 0.88, 0.32, 18, -4)), (4.75, (0.66, 0.62, 0.36, -8, -30)), (5.15, (0.84, 0.26, 0.40, -38, -80)), (lie, (*(feet + far * 0.10 + [0, 0, 0.01]), -60, turned)), (e['up'], (*(feet + far * 0.10 + [0, 0, 0.01]), -60, turned)),
                        (e['up'] + 0.8, (*(knees - DOWN * 0.24 + far * 0.10 + [0, 0, 0.0]), -58, turned)), (e['up'] + 1.15, (*(knees - DOWN * 0.24 + far * 0.10 + [0, 0, 0.0]), -55, turned)), (e['up'] + 1.75, (*(STANDS + far * 0.12 + way * 0.04 + [0, 0, mover.ankle]), 0, turned)), (LENGTH, (*(STANDS + far * 0.12 + way * 0.04 + [0, 0, mover.ankle]), 0, turned))),
        'foot_l': Track((0, (0.27, 0.90, 0.32, 18, 4)), (e['grab'] + 0.2, (0.27, 0.90, 0.32, 18, 4)), (4.75, (0.42, 0.72, 0.36, -4, -20)), (5.15, (0.74, 0.40, 0.46, -30, -70)), (lie, (*(feet + near * 0.11 + [0, 0, 0.01]), -60, turned)), (e['up'], (*(feet + near * 0.11 + [0, 0, 0.01]), -60, turned)),
                        (e['up'] + 0.8, (*(knees - DOWN * 0.24 + near * 0.10 + [0, 0, 0.0]), -58, turned)), (e['up'] + 1.4, (*(knees - DOWN * 0.24 + near * 0.10 + [0, 0, 0.0]), -50, turned)), (e['up'] + 2.05, (*(STANDS + near * 0.12 - way * 0.05 + [0, 0, mover.ankle]), 0, turned)), (LENGTH, (*(STANDS + near * 0.12 - way * 0.05 + [0, 0, mover.ankle]), 0, turned))),
        'knee_r': Track((0, (0.10, 0.35, 1)), (4.75, (0.4, 0.5, 0.8)), (5.15, (0.7, 0.3, 0.1)), (lie, far * 0.35 + DOWN * 0.15 - [0, 0, 1]), (e['up'], far * 0.35 + DOWN * 0.15 - [0, 0, 1]), (e['up'] + 0.8, DOWN - [0, 0, 0.6]), (e['up'] + 1.15, DOWN - [0, 0, 0.5]), (e['up'] + 1.75, DOWN + [0, 0, 0.15]), (LENGTH, DOWN)),
        'knee_l': Track((0, (-0.10, 0.35, 1)), (4.75, (0.1, 0.5, 0.9)), (5.15, (0.6, 0.4, 0.4)), (lie, near * 0.3 + DOWN * 0.15 - [0, 0, 1]), (e['up'], near * 0.3 + DOWN * 0.15 - [0, 0, 1]), (e['up'] + 0.8, DOWN - [0, 0, 0.6]), (e['up'] + 1.4, DOWN - [0, 0, 0.5]), (e['up'] + 2.05, DOWN + [0, 0, 0.15]), (LENGTH, DOWN)),
    }
    return assemble(mover, LENGTH, tracks)


class Shadow:
    """Where another person's bones are at each moment, for hands that hold on to them."""

    def __init__(self, mover, poses):
        self.mover = mover
        self.frames = [mover.solve(p) for p in poses]
        self.places = [joints(mover, g, root) for g, root in self.frames]

    def hold(self, bone, offset):
        """A track's value for the moment that `now` says."""
        return lambda g, place: self.places[self.i][bone] + self.frames[self.i][0][bone] @ np.array(offset, float)


def joints(mover, g, root):
    from move import PARENT
    at = {'pelvis': root}
    for bone, parent in PARENT.items():
        at[bone] = at[parent] + g[parent] @ (mover.h[bone] - mover.h[parent])
    return at


# --- The officer ----------------------------------------------------------------------------------

STANCE = ((1.46, 0.24), 90.0) # where he stands, and which way he faces, when the arrest begins


def door_edge(degrees, height):
    """The back edge of the open door, where a hand would push it."""
    a = math.radians(degrees)
    back = np.array([0.0, -1.12])
    c, s = math.cos(a), math.sin(a)
    return np.array([HINGE[0] + back[0] * c - back[1] * s, HINGE[1] + back[0] * s + back[1] * c, height])


def officer(mover, him):
    e = EVENTS
    lie = e['land']
    tall = mover.stand
    kneeling = LYING + DOWN * 0.16 + BESIDE * 0.60
    side = STANDS + BESIDE * 0.50 - facing(-146.6) * 0.10
    path = Track((0, (1.46, 0.24, tall - 0.03)), (e['smash'] + 0.25, (1.40, 0.22, tall - 0.04)), (2.25, (1.24, 0.16, tall - 0.12)), (e['unlock'], (1.24, 0.12, tall - 0.12)), (e['door_open'], (1.52, -0.52, tall - 0.04)), (e['grab'] - 0.1, (1.30, -0.36, tall - 0.20)),
                 (e['grab'] + 0.25, (1.34, -0.40, tall - 0.18)), (4.85, (1.86, -0.86, tall - 0.20)), (lie, (2.12, -1.12, tall - 0.30)), (lie + 0.5, (2.16, -1.00, tall - 0.12)), (6.55, (*kneeling[:2], tall - 0.22)), (7.0, (*kneeling[:2], 0.47)),
                 (e['up'] - 0.1, (*kneeling[:2], 0.47)), (e['up'] + 0.75, (*(kneeling + DOWN * 0.10)[:2], tall - 0.22)), (e['up'] + 2.0, (*side[:2], tall - 0.03)), (LENGTH, (*side[:2], tall - 0.02)))
    turned = Track((0, 90), (e['smash'] + 0.3, 92), (e['unlock'], 88), (e['door_open'], 62), (e['grab'], 58), (4.85, 52), (lie, 58), (lie + 0.5, 92), (6.55, 123), (e['up'], 123), (e['up'] + 0.9, 160), (e['up'] + 2.0, 213), (LENGTH, 213))
    bow = Track((0, 6), (e['hit'] - 0.3, -2), (e['hit'], 14), (e['smash'] - 0.32, -4), (e['smash'], 18), (e['smash'] + 0.35, 8), (2.25, 26), (e['unlock'], 28), (e['door_open'], 8), (e['grab'] - 0.1, 44), (e['grab'] + 0.2, 42), (4.85, 34), (lie, 50), (lie + 0.5, 24), (6.55, 30),
                (7.0, 24), (e['up'] - 0.1, 24), (e['up'] + 0.7, 32), (e['up'] + 2.0, 4), (LENGTH, 3))
    steps = Steps(path, turned, LENGTH, ankle=mover.ankle)
    twist = Track((0, 0), (e['hit'] - 0.3, -26), (e['hit'], 20), (e['smash'] - 0.32, -30), (e['smash'], 24), (e['smash'] + 0.4, 0), (2.25, 10), (e['door_open'], -8), (e['grab'], 0), (LENGTH, 0))
    raised_1, raised_2 = on('spine_03', 0.36, 0.0, 0.42), on('spine_03', 0.36, -0.08, 0.48)
    belt_r, belt_l = on('pelvis', 0.22, 0.05, 0.06), on('pelvis', -0.27, 0.10, -0.02)
    hold = him.hold
    knee_side = -1 # the right knee goes down
    down = LYING - DOWN * 0.10 + BESIDE * 0.98
    flat = LYING + DOWN * 0.48 + BESIDE * 0.46
    tracks = {
        'hips': path,
        'pelvis': lambda t: lean(0.55 * float(bow(t)), 0, float(turned(t))),
        'spine': lambda t: np.array([0.75 * float(bow(t)), 0, float(twist(t))]),
        'head': Track((0, (0, 0, 0)), (e['smash'], (-4, 0, -8)), (2.25, (-14, 0, 0)), (e['door_open'], (4, 0, 0)), (e['grab'], (-22, 0, 0)), (4.85, (-14, 0, 0)), (lie, (-20, 0, 0)), (6.55, (-4, 0, 10)), (7.0, (6, 0, -6)), (e['cuff_1'], (12, 0, -8)), (e['up'] - 0.2, (12, 0, -4)),
                      (e['up'] + 0.6, (0, 0, 0)), (e['up'] + 2.0, (4, 0, -26)), (LENGTH - 1.0, (0, 0, -34)), (LENGTH, (0, 0, 10))),
        # He strikes with the right hand; the baton reaches the glass when the wrist is this far short of it.
        'hand_r': Track((0, on('spine_03', 0.24, 0.24, -0.06)), (e['hit'] - 0.28, raised_1), (e['hit'], WINDOW + [0.40, -0.06, 0.12]), (e['hit'] + 0.12, WINDOW + [0.44, -0.08, 0.14]), (e['smash'] - 0.30, raised_2), (e['smash'], WINDOW + [0.33, -0.04, 0.08]), (e['smash'] + 0.14, WINDOW + [0.30, -0.10, 0.02]),
                        (e['baton_away'], belt_r), (2.35, belt_r), (e['unlock'], belt_r), (e['door_open'], on('pelvis', 0.24, 0.20, 0.14)), (e['grab'] - 0.35, on('spine_03', 0.20, 0.34, -0.08)), (e['grab'], hold('spine_03', (0.10, 0.06, 0.10))), (lie, hold('spine_03', (0.10, -0.13, 0.06))),
                        (lie + 0.35, hold('spine_03', (0.08, -0.16, 0.06))), (6.55, hold('spine_03', (-0.02, -0.20, 0.02))), (7.15, hold('lowerarm_l', (-0.02, -0.05, 0.03))), (7.45, hold('hand_l', (0, -0.05, 0.05))), (e['cuff_1'] + 0.1, hold('hand_l', (0, -0.08, 0.04))), (e['cuff_1'] + 0.35, hold('pelvis', (-0.06, -0.25, 0.14))),
                        (e['cuff_2'], hold('pelvis', (0.0, -0.25, 0.13))), (e['up'] - 0.2, hold('pelvis', (-0.05, -0.25, 0.16))), (e['up'] + 0.3, hold('upperarm_l', (-0.06, -0.03, -0.10))), (LENGTH, hold('upperarm_l', (-0.055, -0.02, -0.17)))),
        'hand_l': Track((0, on('spine_03', -0.20, 0.33, -0.05)), (e['smash'] - 0.1, on('spine_03', -0.22, 0.30, -0.04)), (e['baton_away'], on('spine_03', -0.18, 0.36, -0.05)), (2.30, (0.90, 0.10, 1.10)), (e['unlock'], (0.72, 0.16, 0.86)), (e['unlock'] + 0.10, LATCH + [0.05, 0.04, 0.05]),
                        (e['unlock'] + 0.40, door_edge(28, 0.98) + [0.03, -0.05, 0]), (e['door_open'], door_edge(58, 0.98) + [-0.02, -0.08, 0]), (e['grab'] - 0.35, on('spine_03', -0.18, 0.36, -0.10)), (e['grab'], hold('upperarm_r', (0.05, 0.02, -0.12))), (5.15, hold('upperarm_r', (0.05, -0.02, -0.12))), (lie, hold('upperarm_l', (0.0, -0.08, -0.03))),
                        (6.55, hold('spine_03', (0.0, -0.18, 0.10))), (7.3, hold('spine_03', (0.02, -0.17, 0.10))), (8.55, hold('spine_03', (0.02, -0.17, 0.08))), (8.80, hold('lowerarm_r', (0.02, -0.06, 0.02))), (9.02, hold('hand_r', (0, -0.06, 0.05))), (e['cuff_2'], hold('pelvis', (0.09, -0.25, 0.12))),
                        (e['up'] - 0.2, hold('pelvis', (0.09, -0.24, 0.12))), (e['up'] + 0.3, hold('spine_03', (-0.08, -0.16, 0.10))), (e['up'] + 1.6, hold('spine_03', (-0.13, -0.10, 0.12))), (e['up'] + 2.4, on('spine_03', -0.20, 0.12, -0.30)), (LENGTH - 0.9, on('spine_03', -0.14, 0.17, 0.02)), (LENGTH, on('spine_03', -0.13, 0.16, 0.05))),
        'elbow_r': Track((0, (0.7, -0.6, -0.8)), (e['smash'], (1, -0.3, -0.4)), (e['baton_away'], (0.6, -1, -0.3)), (e['grab'], (0.8, -0.2, -0.8)), (LENGTH, (0.7, -0.5, -0.8))),
        'elbow_l': Track((0, (-0.7, -0.4, -0.9)), (2.3, (-0.8, -0.2, -0.5)), (e['unlock'], (-0.9, 0.1, 0.4)), (e['door_open'], (-0.8, -0.3, -0.7)), (LENGTH, (-0.7, -0.4, -0.9))),
        'kneel_r': Track((0, 0), (6.55, 0), (7.0, 1), (e['up'] - 0.1, 1), (e['up'] + 0.5, 0), (LENGTH, 0)),
        'kneel_l': Track((0, 0), (6.55, 0), (6.95, 1), (e['up'] + 0.1, 1), (e['up'] + 0.6, 0), (LENGTH, 0)),
        'foot_r': Track((0, (*(down + [0, 0, 0.132 - down[2]]), -58, 123))),
        'foot_l': Track((0, (*(flat + [0, 0, mover.ankle - flat[2]]), 0, 128))),
        'knee_r': Track((0, -BESIDE * 0.9 - [0, 0, 0.8])),
        'knee_l': Track((0, -BESIDE * 0.7 + DOWN * 0.35 + [0, 0, 0.8])),
    }
    poses = []
    length = round(LENGTH * FPS)
    # Hands that hold him need to know the moment.
    for i, pose in enumerate(assemble(mover, LENGTH, tracks, steps)):
        for s in 'lr':
            want, bend = pose[f'reach_{s}']
            if callable(want):
                pose[f'reach_{s}'] = (lambda g, place, want=want, i=i: (setattr(him, 'i', min(i, len(him.places) - 1)), want(g, place))[1], bend)
        poses.append(pose)
    return poses


# --- Out of the police car ------------------------------------------------------------------------

BY_CAR = ((1.52, -0.42), -52.0) # where he stands once he is out, and which way he faces
OUT_LENGTH = 2.3


def get_out(mover):
    """From the driver's seat of the police car to standing beside it."""
    seat = np.array([0.37, 0.215 - 0.43, 0.80])
    tall = mover.stand
    end = np.array([*BY_CAR[0], tall - 0.02])
    sill = np.array([1.22, 0.12, mover.ankle])
    a = BY_CAR[1]
    right = np.array([math.cos(math.radians(a)), math.sin(math.radians(a)), 0])
    here = np.array([*BY_CAR[0], mover.ankle])
    tracks = {
        'hips': Track((0, seat), (0.35, seat + [0.05, 0, 0]), (0.95, seat + [0.30, 0.02, 0.0]), (1.45, (1.08, -0.12, 0.74)), (1.95, end - [0.05, -0.05, 0.05]), (OUT_LENGTH, end)),
        'pelvis': Track((0, lean(-14, 0, 0)), (0.35, lean(-10, 0, -12)), (0.95, lean(8, 0, -58)), (1.45, lean(24, 0, -70)), (1.95, lean(6, 0, a)), (OUT_LENGTH, lean(2, 0, a))),
        'spine': Track((0, (10, 0, 0)), (0.35, (12, 0, -14)), (0.95, (34, 0, -8)), (1.45, (36, 0, 0)), (1.95, (6, 0, 0)), (OUT_LENGTH, (4, 0, 0))),
        'head': Track((0, (0, 0, 0)), (0.3, (0, 0, -40)), (0.95, (6, 0, -10)), (1.45, (-16, 0, 0)), (1.95, (0, 0, 8)), (OUT_LENGTH, (0, 0, 0))),
        'hand_r': Track((0, (0.52, 0.30, 0.98)), (0.22, (0.78, 0.18, 0.96)), (0.45, (0.92, 0.10, 0.98)), (0.95, (1.40, 0.02, 1.02)), (1.45, (1.52, 0.02, 1.02)), (1.85, on('pelvis', 0.24, 0.12, 0.04)), (OUT_LENGTH, on('pelvis', 0.27, 0.06, -0.04))),
        'hand_l': Track((0, (0.20, 0.30, 0.98)), (0.6, (0.24, 0.26, 1.0)), (1.0, (0.62, 0.36, 1.02)), (1.45, (0.74, 0.12, 1.10)), (1.9, on('pelvis', -0.25, 0.10, 0.02)), (OUT_LENGTH, on('pelvis', -0.27, 0.05, -0.04))),
        'elbow_r': Track((0, (0.6, -0.4, -0.9)), (OUT_LENGTH, (0.5, -0.9, -0.4))),
        'elbow_l': Track((0, (-0.6, -0.4, -0.9)), (OUT_LENGTH, (-0.5, -0.9, -0.4))),
        'foot_r': Track((0, (0.48, 0.52, 0.42, 10, -4)), (0.40, (0.52, 0.48, 0.44, 8, -14)), (0.68, (0.92, 0.24, 0.50, 4, -46)), (0.95, (*sill, 0, -62)), (1.55, (*sill, 0, -62)), (1.9, (*(here + right * 0.11), 0, a)), (OUT_LENGTH, (*(here + right * 0.11), 0, a))),
        'foot_l': Track((0, (0.28, 0.52, 0.42, 10, 4)), (0.9, (0.36, 0.46, 0.46, 6, -20)), (1.2, (0.92, 0.16, 0.48, -6, -50)), (1.48, (1.26, -0.24, mover.ankle, 0, -58)), (1.8, (1.26, -0.24, mover.ankle, 0, -58)), (2.1, (*(here - right * 0.11), 0, a)), (OUT_LENGTH, (*(here - right * 0.11), 0, a))),
        'knee_r': Track((0, (0.12, 0.6, 1)), (0.68, (0.7, 0.5, 0.8)), (0.95, (1, 0.5, 0.5)), (OUT_LENGTH, facing(a) + right * 0.1)),
        'knee_l': Track((0, (-0.12, 0.6, 1)), (1.2, (0.6, 0.6, 0.6)), (1.48, (1, 0.5, 0.3)), (OUT_LENGTH, facing(a) - right * 0.1)),
    }
    return assemble(mover, OUT_LENGTH, tracks)


def sitting(mover, seconds=4.0):
    """The suspect at the wheel, before anything happens: the first moment of the arrest, breathing."""
    first = suspect(mover)[0]
    out = []
    n = round(seconds * FPS / 2)
    for i in range(n):
        a = math.tau * i / n
        pose = dict(first)
        pose['spine'] = tuple(np.array(first['spine']) + [1.2 * math.sin(a), 0, 0])
        pose['head'] = (4, 0, 6 * math.sin(a + 1))
        out.append(pose)
    return out


# --- The calm one ---------------------------------------------------------------------------------
# The driver has pulled over of his own accord. The officer knocks on the window, he gets out with his hands in
# sight, turns round beside the back door, and is handcuffed standing.

CALM_LENGTH = 12.6
CALM_EVENTS = {'knock_1': 0.70, 'knock_2': 0.98, 'knock_3': 1.26, 'unlock': 2.45, 'door_open': 3.35, 'out': 5.35, 'cuff_1': 8.45, 'cuff_2': 9.45}
CALM_STANCE = STANCE
WAITS = np.array([1.36, -1.02]) # where he stands to be handcuffed, facing the car


def calm_suspect(mover):
    e = CALM_EVENTS
    seat = np.array([0.36, 0.10, 0.45])
    sat = lean(-24, 0, 0)
    tall = mover.stand
    wheel_r, wheel_l = np.array([0.53, 0.50, 0.86]), np.array([0.19, 0.50, 0.86])
    cuffed_r, cuffed_l = on('pelvis', 0.045, -0.165, 0.10), on('pelvis', -0.045, -0.175, 0.12)
    outside = np.array([1.30, -0.34, tall - 0.03])
    o = e['out']
    path = Track((0, seat), (e['unlock'], seat), (e['door_open'], seat + [0.06, 0, 0.02]), (3.85, (0.66, 0.05, 0.50)), (4.35, (0.98, -0.06, 0.62)), (4.85, (1.20, -0.22, tall - 0.16)), (o, outside),
                 (o + 0.35, outside), (o + 1.65, (*WAITS, tall - 0.02)), (CALM_LENGTH, (*WAITS, tall - 0.02)))
    turned = Track((0, 0), (e['door_open'], -8), (3.85, -48), (4.35, -66), (4.85, -72), (o, -84), (o + 0.35, -96), (o + 1.0, -176), (o + 1.75, -270), (CALM_LENGTH, -270))
    bow = Track((0, -24), (e['door_open'], -18), (3.85, 4), (4.35, 26), (4.85, 20), (o, 3), (CALM_LENGTH, 1))
    steps = Steps(lambda t: path(max(t, o)), lambda t: turned(max(t, o)), CALM_LENGTH, ankle=mover.ankle)
    a = math.radians(-84)
    right = np.array([math.cos(a), math.sin(a), 0])
    here = np.array([outside[0], outside[1], mover.ankle])
    up_r, up_l = on('spine_03', 0.36, 0.20, 0.20), on('spine_03', -0.36, 0.20, 0.22)
    tracks = {
        'hips': path,
        'pelvis': lambda t: sat if t < e['unlock'] else lean(float(bow(t)), 0, float(turned(t))),
        'spine': Track((0, (14, 0, 0)), (e['unlock'], (14, 0, 0)), (3.85, (26, 0, -10)), (4.35, (34, 0, -4)), (4.85, (20, 0, 0)), (o, (3, 0, 0)), (e['cuff_1'] - 0.6, (3, 0, 0)), (e['cuff_1'], (7, 0, -3)), (e['cuff_2'], (7, 0, 3)), (CALM_LENGTH, (5, 0, 0))),
        'head': Track((0, (4, 0, 0)), (0.5, (4, 0, 0)), (0.95, (2, 0, -58)), (1.9, (2, 0, -62)), (e['unlock'], (10, 0, -40)), (e['door_open'], (4, 0, -30)), (4.35, (-10, 0, 0)), (o, (0, 0, -18)), (o + 0.35, (0, 0, -20)), (o + 1.7, (4, 0, 0)),
                      (e['cuff_1'] - 0.3, (6, 0, 28)), (e['cuff_1'] + 0.5, (18, 0, 4)), (e['cuff_2'] + 0.6, (22, 0, 0)), (CALM_LENGTH - 1.3, (20, 0, 0)), (CALM_LENGTH - 0.5, (6, 0, 34)), (CALM_LENGTH, (6, 0, 34))),
        'shrug': Track((0, 0), (1.9, 0), (2.15, 9), (2.4, 0), (o - 0.3, 0), (o, 5), (o + 1.6, 3), (e['cuff_1'], 0), (CALM_LENGTH, 0)),
        'hand_r': Track((0, wheel_r), (1.9, wheel_r), (e['unlock'] - 0.1, (0.74, 0.30, 0.84)), (e['unlock'] + 0.15, (0.80, 0.32, 0.84)), (e['door_open'], (1.16, 0.44, 0.90)), (3.85, (1.24, 0.40, 0.98)), (4.5, (1.42, 0.20, 1.00)), (o, up_r), (o + 1.75, up_r),
                        (o + 2.1, on('pelvis', 0.36, 0.02, 0.16)), (e['cuff_1'] - 0.5, on('pelvis', 0.30, -0.10, 0.10)), (e['cuff_1'] + 0.3, on('pelvis', 0.24, -0.14, 0.09)), (e['cuff_2'] - 0.15, cuffed_r), (CALM_LENGTH, cuffed_r)),
        'hand_l': Track((0, wheel_l), (e['door_open'], wheel_l), (3.85, (0.34, 0.36, 0.80)), (4.35, (0.74, 0.22, 0.86)), (4.8, on('spine_03', -0.24, 0.26, -0.04)), (o + 0.05, up_l), (o + 1.75, up_l), (o + 2.1, on('pelvis', -0.36, 0.0, 0.18)),
                        (e['cuff_1'] - 0.35, on('pelvis', -0.12, -0.17, 0.11)), (e['cuff_1'], cuffed_l), (CALM_LENGTH, cuffed_l)),
        'elbow_r': Track((0, (0.6, -0.3, -1)), (4.5, (0.7, -0.5, -0.8)), (o, (0.9, -0.2, -1)), (o + 1.75, (0.9, -0.2, -1)), (o + 2.1, (1, -0.5, -0.1)), (CALM_LENGTH, (1, -0.6, 0))),
        'elbow_l': Track((0, (-0.6, -0.3, -1)), (4.5, (-0.7, -0.5, -0.8)), (o, (-0.9, -0.2, -1)), (o + 1.75, (-0.9, -0.2, -1)), (o + 2.1, (-1, -0.5, -0.1)), (CALM_LENGTH, (-1, -0.6, 0))),
        'kneel_r': Track((0, 1), (o - 0.05, 1), (o, 0), (CALM_LENGTH, 0)),
        'kneel_l': Track((0, 1), (o - 0.05, 1), (o, 0), (CALM_LENGTH, 0)),
        'foot_r': Track((0, (0.46, 0.88, 0.32, 18, -4)), (e['door_open'], (0.46, 0.88, 0.32, 18, -4)), (3.65, (0.84, 0.46, 0.34, 4, -40)), (3.95, (1.16, 0.10, mover.ankle, 0, -70)), (4.9, (1.16, 0.10, mover.ankle, 0, -70)), (o - 0.15, (*(here + right * 0.11), 0, -84)), (CALM_LENGTH, (*(here + right * 0.11), 0, -84))),
        'foot_l': Track((0, (0.27, 0.90, 0.32, 18, 4)), (3.7, (0.30, 0.86, 0.34, 10, -10)), (4.15, (0.78, 0.42, 0.38, 0, -50)), (4.55, (1.28, 0.02, mover.ankle, 0, -76)), (o - 0.15, (*(here - right * 0.11), 0, -84)), (CALM_LENGTH, (*(here - right * 0.11), 0, -84))),
        'knee_r': Track((0, (0.10, 0.35, 1)), (3.65, (0.6, 0.4, 0.8)), (4.2, (1, 0.2, 0.5)), (CALM_LENGTH, (1, 0.1, 0.2))),
        'knee_l': Track((0, (-0.10, 0.35, 1)), (4.15, (0.6, 0.5, 0.8)), (4.6, (1, 0.3, 0.4)), (CALM_LENGTH, (1, 0.1, 0.2))),
    }
    return assemble(mover, CALM_LENGTH, tracks, steps)


def calm_officer(mover, him):
    e = CALM_EVENTS
    tall = mover.stand
    hold = him.hold
    back = np.array([2.18, -0.80])
    behind = np.array([WAITS[0] + 0.56, WAITS[1] - 0.02])
    beside = np.array([WAITS[0] + 0.50, WAITS[1] - 0.34])
    path = Track((0, (1.46, 0.24, tall - 0.03)), (1.45, (1.46, 0.24, tall - 0.03)), (2.5, (*back, tall - 0.03)), (e['out'] + 1.5, (*back, tall - 0.02)), (e['out'] + 2.3, (*behind, tall - 0.05)), (e['cuff_2'] + 0.4, (*behind, tall - 0.05)),
                 (e['cuff_2'] + 1.3, (*beside, tall - 0.02)), (CALM_LENGTH, (*beside, tall - 0.02)))
    turned = Track((0, 90), (1.45, 90), (2.5, 62), (e['out'], 62), (e['out'] + 1.5, 84), (e['out'] + 2.3, 90), (e['cuff_2'] + 0.4, 90), (e['cuff_2'] + 1.3, 74), (CALM_LENGTH, 70))
    steps = Steps(path, turned, CALM_LENGTH, ankle=mover.ankle)
    bow = Track((0, 6), (0.4, 12), (1.45, 10), (2.3, 2), (e['cuff_1'] - 0.8, 4), (e['cuff_1'] - 0.2, 14), (e['cuff_2'] + 0.2, 15), (e['cuff_2'] + 1.2, 2), (CALM_LENGTH, 2))
    rest_r, rest_l = on('pelvis', 0.27, 0.06, -0.04), on('pelvis', -0.27, 0.06, -0.04)
    belt_l = on('pelvis', -0.24, 0.12, 0.04)
    knock = WINDOW + [0.13, -0.02, 0.06]
    lifted = WINDOW + [0.24, -0.03, 0.08]
    tracks = {
        'hips': path,
        'pelvis': lambda t: lean(0.55 * float(bow(t)), 0, float(turned(t))),
        'spine': lambda t: np.array([0.75 * float(bow(t)), 0, 0]),
        'head': Track((0, (6, 0, 0)), (1.4, (8, 0, 0)), (2.5, (4, 0, 8)), (4.3, (6, 0, 4)), (e['out'], (0, 0, 0)), (e['cuff_1'] - 0.5, (6, 0, 0)), (e['cuff_1'], (22, 0, 0)), (e['cuff_2'] + 0.2, (22, 0, 0)), (e['cuff_2'] + 1.1, (0, 0, 8)), (CALM_LENGTH, (0, 0, 14))),
        'hand_r': Track((0, rest_r), (0.52, lifted), (e['knock_1'], knock), (0.84, lifted), (e['knock_2'], knock), (1.12, lifted), (e['knock_3'], knock), (1.42, lifted), (2.1, rest_r), (3.2, rest_r), (3.6, on('spine_03', 0.20, 0.40, -0.10)), (4.1, on('spine_03', 0.26, 0.38, -0.12)),
                        (4.7, rest_r), (e['out'] + 0.5, rest_r), (e['out'] + 0.85, on('spine_03', 0.16, 0.42, -0.02)), (e['out'] + 1.5, on('spine_03', 0.10, 0.42, -0.02)), (e['cuff_1'] - 0.8, on('pelvis', 0.20, 0.16, 0.08)), (e['cuff_1'], hold('hand_l', (0.02, -0.06, 0.05))), (e['cuff_1'] + 0.3, hold('pelvis', (-0.02, -0.24, 0.14))),
                        (e['cuff_2'] - 0.35, hold('hand_r', (0.02, -0.07, 0.05))), (e['cuff_2'], hold('pelvis', (0.03, -0.25, 0.13))), (e['cuff_2'] + 0.5, on('pelvis', 0.24, 0.18, 0.10)), (e['cuff_2'] + 1.4, on('spine_03', 0.14, 0.17, 0.02)), (CALM_LENGTH, on('spine_03', 0.13, 0.16, 0.05))),
        'hand_l': Track((0, belt_l), (e['cuff_1'] - 1.1, belt_l), (e['cuff_1'] - 0.45, hold('lowerarm_l', (-0.02, -0.05, -0.10))), (e['cuff_1'] + 0.35, hold('lowerarm_l', (-0.02, -0.05, -0.12))), (e['cuff_2'] + 0.3, hold('lowerarm_l', (-0.02, -0.05, -0.08))), (e['cuff_2'] + 1.2, hold('upperarm_l', (-0.05, -0.04, -0.16))), (CALM_LENGTH, hold('upperarm_l', (-0.05, -0.04, -0.17)))),
        'elbow_r': Track((0, (0.7, -0.6, -0.8)), (0.6, (0.6, -0.3, -1)), (CALM_LENGTH, (0.7, -0.5, -0.8))),
        'elbow_l': Track((0, (-0.7, -0.5, -0.8))),
    }
    poses = []
    for i, pose in enumerate(assemble(mover, CALM_LENGTH, tracks, steps)):
        for s in 'lr':
            want, bend = pose[f'reach_{s}']
            if callable(want):
                pose[f'reach_{s}'] = (lambda g, place, want=want, i=i: (setattr(him, 'i', min(i, len(him.places) - 1)), want(g, place))[1], bend)
        poses.append(pose)
    return poses
