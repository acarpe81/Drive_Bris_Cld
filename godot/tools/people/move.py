"""Ways of moving: walking, running, standing about, falling over and getting up.

A pose says where the hips, feet and hands should be. solve() works out the bones, so feet that are on the
ground stay exactly where they are put. All of it is calculated: no recorded movement is used.
"""
import math

import numpy as np

from body import BONES

PARENT = {'spine_01': 'pelvis', 'spine_02': 'spine_01', 'spine_03': 'spine_02', 'neck_01': 'spine_03', 'head': 'neck_01'}
for s in 'lr':
    PARENT |= {f'clavicle_{s}': 'spine_03', f'upperarm_{s}': f'clavicle_{s}', f'lowerarm_{s}': f'upperarm_{s}', f'hand_{s}': f'lowerarm_{s}',
               f'thigh_{s}': 'pelvis', f'calf_{s}': f'thigh_{s}', f'foot_{s}': f'calf_{s}', f'ball_{s}': f'foot_{s}'}
FPS = 30


def turn(axis, degrees):
    x, y, z = axis
    a = math.radians(degrees)
    c, s = math.cos(a), math.sin(a)
    k = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]], float)
    return np.eye(3) + s * k + (1 - c) * k @ k


X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)


def lean(forward=0.0, side=0.0, twist=0.0):
    """Tips forward, tips to the person's right and turns to their left, in degrees."""
    return turn(Z, twist) @ turn(X, -forward) @ turn(Y, side)


def frame(along, front):
    along = along / np.linalg.norm(along)
    side = np.cross(along, front)
    side /= np.linalg.norm(side)
    return np.stack([along, side, np.cross(along, side)], 1)


def between(a, b):
    """The smallest turn that takes direction a to b."""
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    axis = np.cross(a, b)
    s = np.linalg.norm(axis)
    if s < 1e-8:
        return np.eye(3)
    return turn(axis / s, math.degrees(math.atan2(s, a @ b)))


def smooth(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)


class Mover:
    def __init__(self, body, pack=0.0):
        self.pack = pack # how far a bag on the back holds them off the ground
        self.h, self.t = body.heads, body.tails
        h = self.h
        self.leg = np.linalg.norm(h['thigh_l'] - h['calf_l']) + np.linalg.norm(h['calf_l'] - h['foot_l'])
        self.stand = h['pelvis'][2]
        self.ankle = h['foot_l'][2]
        self.k = self.leg / 0.86 # bigger people take longer steps

    def solve(self, pose):
        """Returns each bone's turn from its place at rest, and where the hips are."""
        h = self.h
        g = {}
        root = np.array(pose.get('hips', [0, 0, 0]), float) + h['pelvis']
        g['pelvis'] = pose.get('pelvis', np.eye(3))
        bend = pose.get('spine', (0, 0, 0))
        for i, bone in enumerate(('spine_01', 'spine_02', 'spine_03')):
            g[bone] = g[PARENT[bone]] @ lean(*[b / 3 for b in bend])
        nod = pose.get('head', (0, 0, 0))
        g['neck_01'] = g['spine_03'] @ lean(*[b * 0.4 for b in nod])
        g['head'] = g['neck_01'] @ lean(*[b * 0.6 for b in nod])
        at = {'pelvis': root}

        def place(bone):
            if bone not in at:
                parent = PARENT[bone]
                at[bone] = place(parent) + g[parent] @ (h[bone] - h[parent])
            return at[bone]

        for s, sign in (('l', -1), ('r', 1)):
            swing, out, flex, twist = pose[f'arm_{s}']
            g[f'clavicle_{s}'] = g['spine_03'] @ turn(Y, sign * pose.get('shrug', 0))
            rest_up, rest_low = h[f'lowerarm_{s}'] - h[f'upperarm_{s}'], h[f'hand_{s}'] - h[f'lowerarm_{s}']
            # Hanging arms swing forward and out; the elbow bends forward, turned inwards by twist.
            a, b = math.radians(swing), math.radians(out)
            up = np.array([sign * math.sin(b), math.sin(a) * math.cos(b), -math.cos(a) * math.cos(b)])
            fore = turn(X, flex) @ up
            fore = turn(up, -sign * twist) @ fore
            chest = g['spine_03']
            if f'reach_{s}' in pose:
                # The wrist goes to a place, and the elbow bends towards a side of the chest.
                want, bend = pose[f'reach_{s}']
                if callable(want):
                    want = want(g, place)
                up, fore = self._reach(chest.T @ (np.asarray(want, float) - place(f'upperarm_{s}')), np.asarray(bend, float), rest_up, rest_low)
            g[f'upperarm_{s}'] = chest @ between(rest_up, up)
            g[f'lowerarm_{s}'] = chest @ between(rest_low, fore)
            g[f'hand_{s}'] = g[f'lowerarm_{s}'] @ turn(X, pose.get('wrist', 0))

            ankle, pitch, foot_out = pose[f'foot_{s}']
            hip = place(f'thigh_{s}')
            want = np.array(ankle, float)
            l1, l2 = np.linalg.norm(h[f'calf_{s}'] - h[f'thigh_{s}']), np.linalg.norm(h[f'foot_{s}'] - h[f'calf_{s}'])
            way = want - hip
            d = min(np.linalg.norm(way), (l1 + l2) * 0.9995)
            way /= np.linalg.norm(way)
            knee = np.array(pose.get(f'knee_{s}', turn(Z, -sign * foot_out * 0.6) @ np.array([sign * 0.04, 1, 0.0])), float)
            knee = knee - way * (knee @ way)
            knee /= np.linalg.norm(knee)
            c = (l1 * l1 + d * d - l2 * l2) / (2 * l1 * d)
            along = l1 * c
            thigh = way * along + knee * math.sqrt(max(l1 * l1 - along * along, 0))
            shin = way * d - thigh
            forward = np.array([0, 1.0, 0])
            for bone, rest, now in ((f'thigh_{s}', h[f'calf_{s}'] - h[f'thigh_{s}'], thigh), (f'calf_{s}', h[f'foot_{s}'] - h[f'calf_{s}'], shin)):
                g[bone] = frame(now, knee) @ frame(rest, forward).T
            # The foot's own turn, given in the world: below zero is on tiptoe.
            base = pose.get('ground', np.eye(3))
            rest_out = math.degrees(math.atan2(sign * (h[f'ball_{s}'] - h[f'foot_{s}'])[0], (h[f'ball_{s}'] - h[f'foot_{s}'])[1]))
            g[f'foot_{s}'] = base @ turn(Z, -sign * (foot_out - rest_out)) @ turn(X, pitch)
            toes = pose.get(f'toes_{s}', 0)
            g[f'ball_{s}'] = g[f'foot_{s}'] @ turn(X, toes)
        return g, root

    @staticmethod
    def _reach(way, bend, rest_up, rest_low):
        """Which way the two parts of the arm point, for the wrist to end up `way` from the shoulder."""
        l1, l2 = np.linalg.norm(rest_up), np.linalg.norm(rest_low)
        far = np.linalg.norm(way)
        way = way / far
        far = min(max(far, abs(l1 - l2) * 1.05), (l1 + l2) * 0.998)
        bend = bend - way * (bend @ way)
        bend /= np.linalg.norm(bend)
        along = (l1 * l1 + far * far - l2 * l2) / (2 * far)
        up = way * along + bend * math.sqrt(max(l1 * l1 - along * along, 0))
        return up, way * far - up

    def _foot(self, p, stance, stride, tiptoe, strike, lift):
        """Where the ankle is, and how the foot tips, at one moment of a step on a moving belt."""
        h = self.h
        heel, ball = -0.045, (h['ball_l'] - h['foot_l'])[1]
        contact = stride * stance

        def planted(p):
            y = contact * (0.5 - p / stance)
            t = p / stance
            if t < 0.16:
                tip = strike * (1 - smooth(t / 0.16))
            elif t > 0.52:
                tip = -tiptoe * smooth((t - 0.52) / 0.48) ** 1.3
            else:
                tip = 0.0
            pivot = np.array([0, heel if tip > 0 else ball, 0 if tip > 0 else 0.012])
            rel = turn(X, tip) @ (np.array([0, 0, self.ankle]) - pivot)
            return np.array([0, y, 0]) + pivot + rel, tip

        if p < stance:
            at, tip = planted(p)
            return at, tip, -min(tip, 0) * 0.8
        t = (p - stance) / (1 - stance)
        a, tip_a = planted(stance - 1e-6)
        b, tip_b = planted(0)
        # Leave and land at the speed of the ground.
        belt = -stride * (1 - stance)
        u = t
        h00, h10, h01, h11 = 2 * u**3 - 3 * u**2 + 1, u**3 - 2 * u**2 + u, -2 * u**3 + 3 * u**2, u**3 - u**2
        y = h00 * a[1] + h10 * belt + h01 * b[1] + h11 * belt
        z = a[2] + (b[2] - a[2]) * smooth(t) + lift * math.sin(math.pi * t ** 0.75) ** 2
        tip = tip_a + (tip_b - tip_a) * smooth(t * 1.15)
        return np.array([0, y, z]), tip, -min(tip_a, 0) * 0.8 * (1 - smooth(t * 3))

    def walk(self, seconds=1.08, speed=1.35, wide=0.085, sway=1.0, swing=1.0, bent=(0, 0, 0), phone=False):
        """One full cycle. Returns the poses and how fast they travel, in m/s."""
        speed *= self.k
        stride = speed * seconds
        n = round(seconds * FPS)
        poses = []
        for i in range(n):
            p = i / n
            pose = {}
            for s, offset, sign in (('l', 0.0, -1), ('r', 0.5, 1)):
                at, tip, toes = self._foot((p + offset) % 1, 0.62, stride, 52, 20, 0.055)
                pose[f'foot_{s}'] = (at + [sign * wide, self.h['foot_l'][1], 0], tip, 8)
                pose[f'toes_{s}'] = toes
            a = math.tau * p
            # Lowest with both feet down, just after each one lands.
            pose['hips'] = [-0.020 * sway * math.sin(a - 0.4), -0.005, -0.036 * self.k - 0.018 * math.cos(2 * (a - 0.35))]
            pose['pelvis'] = lean(2, 3.0 * sway * math.sin(a - 0.5), -6 * math.cos(a) * -1)
            pose['spine'] = (3 + bent[0], -3.0 * sway * math.sin(a - 0.5), -11 * math.cos(a))
            pose['head'] = (-4 + bent[2], 0, 5 * math.cos(a))
            for s, sign in (('l', -1), ('r', 1)):
                c = math.cos(a - 0.15) * sign # the arm goes with the other leg
                pose[f'arm_{s}'] = (4 + 21 * swing * c, 8, 16 + 9 * swing * (1 + c), 18)
            if phone:
                pose['arm_r'] = (16 + 2 * math.cos(2 * a), 6, 104, 30)
                pose['head'] = (22, 0, 5 * math.cos(a) - 4)
            poses.append(pose)
        return poses, speed

    def run(self, seconds=0.68, speed=4.1):
        speed *= self.k
        stride = speed * seconds
        n = round(seconds * FPS * 1.5)
        poses = []
        for i in range(n):
            p = i / n
            pose = {}
            for s, offset, sign in (('l', 0.0, -1), ('r', 0.5, 1)):
                at, tip, toes = self._foot((p + offset) % 1, 0.34, stride, 55, 6, 0.30)
                pose[f'foot_{s}'] = (at + [sign * 0.055, self.h['foot_l'][1] - 0.06, 0], tip, 4)
                pose[f'toes_{s}'] = toes
            a = math.tau * p
            pose['hips'] = [0, 0.03, -0.075 * self.k - 0.032 * math.cos(2 * (a - 1.05))]
            pose['pelvis'] = lean(9, 3 * math.sin(a - 0.5), 9 * math.cos(a))
            pose['spine'] = (8, -3 * math.sin(a - 0.5), -20 * math.cos(a))
            pose['head'] = (-12, 0, 11 * math.cos(a))
            for s, sign in (('l', -1), ('r', 1)):
                c = math.cos(a - 0.1) * sign
                pose[f'arm_{s}'] = (-2 + 40 * c, 14, 86 + 14 * c, 22)
            poses.append(pose)
        return poses, speed

    def standing(self, hip=0.0, apart=0.095):
        """Weight over one leg."""
        y = self.h['foot_l'][1]
        return {
            'foot_l': ([-apart, y + 0.02, self.ankle], 0, 12), 'foot_r': ([apart, y - 0.02, self.ankle], 0, 12),
            'hips': [0.028 * hip, 0, -0.012 - 0.006 * abs(hip)], 'pelvis': lean(0, -3.0 * hip, 0), 'spine': (3, 3.4 * hip, 0), 'head': (2, 0, 0),
            'arm_l': (2, 8, 14, 20), 'arm_r': (0, 8, 14, 20),
        }

    def idle(self, seconds=8.0, phone=False, pockets=False):
        n = round(seconds * FPS / 2) # slow enough for 15 pictures a second
        poses = []
        for i in range(n):
            a = math.tau * i / n
            hip = math.tanh(2.2 * math.sin(a)) / 0.976
            pose = self.standing(hip)
            breath = math.sin(a * 2)
            pose['spine'] = (3 + 0.8 * breath, 3.4 * hip, 4 * math.sin(a + 1))
            pose['head'] = (2 + 3 * math.sin(2 * a + 0.5), 0, 24 * math.tanh(2 * math.sin(a + 0.8)) + 5 * math.sin(3 * a))
            if pockets:
                pose['arm_l'] = (-8, 21, 40 + breath, 58)
                pose['arm_r'] = (-8, 21, 40 + breath, 58)
            if phone:
                pose['arm_r'] = (18 + breath, 6, 108, 30)
                pose['head'] = (24, 0, -5 + 3 * math.sin(a))
                pose['spine'] = (6, 3.4 * hip, 0)
            poses.append(pose)
        return poses, 0.0

    def _aiming(self, breath=0.0):
        """The arms of somebody who holds a fire hose with both hands, and leans into it."""
        on = lambda bone, *at: (lambda g, place: place(bone) + g[bone] @ np.array(at, float))
        return {
            'reach_r': (on('spine_03', 0.165, 0.250, 0.035 + 0.002 * breath), (0.35, -1, -0.8)),
            'reach_l': (on('spine_03', 0.095, 0.400, 0.055 + 0.002 * breath), (-1, -0.1, -0.7)),
        }

    def hose(self, seconds=4.0):
        """Standing with the feet apart, one ahead of the other."""
        n = round(seconds * FPS / 2)
        y = self.h['foot_l'][1]
        poses = []
        for i in range(n):
            breath = math.sin(math.tau * i / n)
            pose = self.standing(0)
            pose |= {'foot_l': ([-0.13, y + 0.24, self.ankle], 0, 10), 'foot_r': ([0.15, y - 0.24, self.ankle], 0, 34), 'hips': [0, 0.02, -0.062 + 0.002 * breath],
                     'pelvis': lean(5, 0, -10), 'spine': (9 + 0.8 * breath, 0, 6), 'head': (-9, 0, 4)}
            poses.append(pose | self._aiming(breath))
        return poses, 0.0

    def hose_walk(self, **stroll):
        """The same arms over careful steps."""
        poses, speed = self.walk(**stroll)
        for i, pose in enumerate(poses):
            sway = math.cos(math.tau * i / len(poses))
            pose |= {'pelvis': lean(5, 0, -3 * sway), 'spine': (9, 0, 3 * sway), 'head': (-9, 0, 0)} | self._aiming()
        return poses, speed

    # Falling and getting up go through a few set positions.

    def _lying(self):
        """On the back, head away from the way they fell."""
        flat = turn(X, 90)
        low = 0.115 + self.pack
        return {
            'hips': [0, -self.h['pelvis'][1], low - self.stand], 'pelvis': flat, 'spine': (4, 0, 6), 'head': (10, 0, 28), 'ground': flat,
            'foot_l': ([-0.17, self.leg * 0.97, 0.07], -22, 25), 'foot_r': ([0.16, self.leg * 0.80, 0.07], -18, 35),
            'knee_l': [-0.35, 0, 1], 'knee_r': [0.5, 0, 1],
            'arm_l': (-8, 58, 40, 20), 'arm_r': (4, 38, 62, 60),
        }

    def _tumbling(self):
        """Knocked off both feet."""
        back = turn(X, 48)
        return {
            'hips': [0, -0.10, -0.26], 'pelvis': back, 'spine': (22, 0, 14), 'head': (24, 0, 10), 'ground': turn(X, 40),
            'foot_l': ([-0.13, 0.48, 0.42], 0, 10), 'foot_r': ([0.14, 0.62, 0.24], 0, 14),
            'knee_l': [-0.2, 0.6, 1], 'knee_r': [0.3, 0.6, 1],
            'arm_l': (62, 48, 38, 10), 'arm_r': (48, 55, 45, 10),
        }

    def _sitting(self):
        return {
            'hips': [0, -self.h['pelvis'][1] - 0.02, 0.13 - self.stand], 'pelvis': turn(X, 22), 'spine': (26, 0, 0), 'head': (12, 0, 0), 'ground': turn(X, 8),
            'foot_l': ([-0.15, 0.56, 0.075], 0, 16), 'foot_r': ([0.15, 0.50, 0.075], 0, 16),
            'knee_l': [-0.25, 0.3, 1], 'knee_r': [0.25, 0.3, 1],
            'arm_l': (-38, 26, 12, 0), 'arm_r': (-38, 26, 12, 0),
        }

    def _crouching(self):
        y = self.h['foot_l'][1]
        return {
            'hips': [0, 0.0, 0.40 - self.stand], 'pelvis': lean(34, 0, 0), 'spine': (30, 0, 0), 'head': (-16, 0, 0), 'ground': np.eye(3),
            'foot_l': ([-0.13, y + 0.26, self.ankle], 0, 14), 'foot_r': ([0.13, y + 0.08, self.ankle + 0.05], -32, 14),
            'knee_l': [-0.25, 1, 0.3], 'knee_r': [0.25, 1, 0.3],
            'arm_l': (42, 16, 30, 0), 'arm_r': (30, 24, 8, 0),
        }

    def _between(self, a, b, t):
        out = {}
        plain = {'ground': np.eye(3), 'pelvis': np.eye(3), 'knee_l': [-0.05, 1, 0.0], 'knee_r': [0.05, 1, 0.0], 'spine': (0, 0, 0), 'head': (0, 0, 0)}
        for key in set(a) | set(b):
            p, q = a.get(key, plain.get(key)), b.get(key, plain.get(key))
            if key in ('pelvis', 'ground'):
                rel = np.asarray(p).T @ q
                angle = math.degrees(math.acos(np.clip((np.trace(rel) - 1) / 2, -1, 1)))
                axis = np.array([rel[2, 1] - rel[1, 2], rel[0, 2] - rel[2, 0], rel[1, 0] - rel[0, 1]])
                out[key] = p @ turn(axis / np.linalg.norm(axis), angle * t) if np.linalg.norm(axis) > 1e-9 else np.asarray(p)
            elif key.startswith('foot'):
                out[key] = (np.array(p[0]) * (1 - t) + np.array(q[0]) * t, p[1] * (1 - t) + q[1] * t, p[2] * (1 - t) + q[2] * t)
            else:
                out[key] = np.array(p, float) * (1 - t) + np.array(q, float) * t
        return out

    def _through(self, stops):
        poses = []
        for (at, a), (then, b) in zip(stops, stops[1:]):
            n = round((then - at) * FPS)
            poses += [self._between(a, b, smooth(i / n)) for i in range(n)]
        return poses + [stops[-1][1]], 0.0

    def fall(self):
        return self._through([(0, self.standing()), (0.22, self._tumbling()), (0.62, self._lying()), (1.0, self._lying())])

    def get_up(self):
        return self._through([(0, self._lying()), (0.4, self._lying()), (1.3, self._sitting()), (2.1, self._crouching()), (3.0, self.standing())])
