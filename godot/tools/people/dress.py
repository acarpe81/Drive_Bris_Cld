"""Clothes, hair, shoes and bags, made to fit a Body."""
import math

import numpy as np

from body import BAG, BONES, BOTTOM, EYE, HAIR, HAT, PHONE, SHIRT, SHOE, SKIN, TOP, Piece, ball, bound_to, fuse, join, noise, step, weights_from

UP = np.array([0, 0, 1.0])


def share(piece_or_body, *bones):
    return piece_or_body.w[:, [BONES.index(b) for b in bones]].sum(1)


def tube(points, radii, part, bone_source, columns=10):
    """A closed sausage through some points. `radii` holds [sideways, up] for each."""
    points = [np.array(p, float) for p in points]
    v, f = [], []
    for i, p in enumerate(points):
        way = points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]
        way /= np.linalg.norm(way)
        side = np.cross(way, UP)
        side = side / np.linalg.norm(side) if np.linalg.norm(side) > 0.05 else np.array([1.0, 0, 0])
        top = np.cross(side, way)
        for c in range(columns):
            a = math.tau * c / columns
            v.append(p + side * math.cos(a) * radii[i][0] + top * math.sin(a) * radii[i][1])
    for i in range(len(points) - 1):
        for c in range(columns):
            d = (c + 1) % columns
            f.append([i * columns + c, i * columns + d, (i + 1) * columns + d, (i + 1) * columns + c])
    v = np.array(v)
    w = bound_to(v, bone_source) if isinstance(bone_source, str) else weights_from(bone_source, v)
    return Piece(v, f, w, part)


def ring(centre, wide, deep, thick, high, source, part=TOP, tilt=0.0, gap=0.0, columns=28):
    """A closed band round the neck, waist or head, open by `gap` radians at the front."""
    points, radii = [], []
    n = columns
    for i in range(n + 1):
        a = math.pi / 2 + gap / 2 + (math.tau - gap) * i / n
        points.append([centre[0] + wide * math.cos(a), centre[1] + deep * math.sin(a), centre[2] + tilt * math.sin(a)])
        radii.append([thick, high])
    v, f = [], []
    for i, p in enumerate(points):
        a = math.pi / 2 + gap / 2 + (math.tau - gap) * i / n
        out = np.array([math.cos(a), math.sin(a), 0])
        for c in range(8):
            b = math.tau * c / 8
            v.append(np.array(p) + out * math.cos(b) * thick + UP * math.sin(b) * high)
    for i in range(n):
        for c in range(8):
            d = (c + 1) % 8
            f.append([i * 8 + c, i * 8 + d, (i + 1) * 8 + d, (i + 1) * 8 + c])
    v = np.array(v)
    return Piece(v, f, weights_from(source, v), part)


def trousers(body, ease=0.012, knee=0.082, cuff=0.078, hem=0.045, under=None):
    h = body.heads
    waist = h['spine_01'][2] + 0.02
    legs = body.piece('helper-tights')
    legs.cut([0, 0, waist], [0, 0, 1])
    legs.cut([0, 0, hem], [0, 0, -1])
    crotch = h['thigh_l'][2] - 0.07
    # Slim at the hips, where a coat goes over them.
    legs.swell(-0.002 + (ease + 0.002) * step(crotch, crotch - 0.15, legs.v[:, 2]))
    for side in 'lr':
        mine = (legs.v[:, 0] < 0) == (side == 'l')
        z = legs.v[:, 2]
        hip, bend, ankle = h[f'thigh_{side}'], h[f'calf_{side}'], h[f'foot_{side}']
        upper = np.clip((hip[2] - z) / (hip[2] - bend[2]), 0, 1)[:, None]
        lower = np.clip((bend[2] - z) / (bend[2] - ankle[2]), 0, 1)[:, None]
        axis = hip + (bend - hip) * upper + (ankle - bend) * lower
        out = legs.v - axis
        out[:, 2] = 0
        r = np.linalg.norm(out, axis=1)
        want = np.where(z > bend[2], knee + (0.10 - knee) * (1 - upper[:, 0]), knee + (cuff - knee) * lower[:, 0])
        low = step(crotch, crotch - 0.12, z) * mine
        legs.v += out / np.maximum(r, 1e-6)[:, None] * (np.maximum(want - r, 0) * low)[:, None]
    if under:
        # Nothing that a long coat hides, so that it cannot poke through when they walk.
        legs.cut([0, 0, under], [0, 0, 1])
    done = fuse([legs], 0.011, 5, BOTTOM)
    z = done.v[:, 2]
    knee_z, ankle_z = h['calf_l'][2], h['foot_l'][2]
    # Cloth stacks up over the shoe and creases behind the knee.
    stack = step(ankle_z + 0.2, ankle_z, z) * 0.005 + np.exp(-((z - knee_z) / 0.07) ** 2) * 0.0025 + 0.0012
    done.swell(stack * np.sin(z * 80 + noise(done.v * 9, 3) * 3.2 + done.v[:, 0] * 14))
    return done


def leggings(body, hem=0.05, under=None):
    return trousers(body, 0.004, 0.0, 0.0, hem, under)


def _torso(body, ease, hem, sleeve=0.03):
    """Trunk and sleeves, loosened, with flat cuffs and hem."""
    h = body.heads
    shell = body.piece('helper-tights')
    trunk = lambda p: abs(p[0]) < 0.30
    shell.cut([0, 0, hem], [0, 0, -1], trunk)
    # What is left of the legs hangs loose below the hem.
    good = (shell.v[:, 2] > hem - 1e-4) | (np.abs(shell.v[:, 0]) >= 0.30)
    keep = [f for f in shell.f if all(good[i] for i in f)]
    ids = sorted({i for f in keep for i in f})
    at = {i: n for n, i in enumerate(ids)}
    shell = Piece(shell.v[ids], [[at[i] for i in f] for f in keep], shell.w[ids])
    for side in 'lr':
        wrist, elbow = h[f'hand_{side}'], h[f'lowerarm_{side}']
        way = (wrist - elbow) / np.linalg.norm(wrist - elbow)
        shell.cut(wrist + way * 0.012, way)
    arms = share(shell, 'lowerarm_l', 'lowerarm_r', 'hand_l', 'hand_r') + 0.6 * share(shell, 'upperarm_l', 'upperarm_r')
    flat = shell.v.copy()
    shell.smooth(14, 0.5, np.clip(1 - arms * 1.5, 0, 1), hold_rim=False)
    # Smoothing may only bridge hollows, never sink into the body.
    normals = shell.normals()
    sunk = np.minimum(((shell.v - flat) * normals).sum(1), 0)
    shell.v -= normals * sunk[:, None]
    shell.swell(ease * (1 - np.clip(arms, 0, 1)) + sleeve * np.clip(arms, 0, 1))
    return shell


def neck_ring(body, grow, thick, high, lift=0.0, gap=0.0, tilt=-0.02, part=TOP, back=0.0):
    a, b = body.heads['neck_01'], body.heads['head']
    centre = a * 0.55 + b * 0.45 + np.array([0, -0.004 - back, lift])
    return ring(centre, 0.062 + grow, 0.066 + grow, thick, high, body_top(body), part, tilt, gap)


def body_top(body):
    return body.piece('helper-tights', body.v[:, 2] > body.heads['spine_02'][2])


def folds(done, body, size=1.0):
    """Creases round the elbows and waist, and soft unevenness everywhere."""
    h = body.heads
    amount = np.full(len(done.v), 0.0022)
    phase = done.v[:, 2] * 60
    for side in 'lr':
        elbow, wrist = h[f'lowerarm_{side}'], h[f'hand_{side}']
        way = (wrist - elbow) / np.linalg.norm(wrist - elbow)
        along = (done.v - elbow) @ way
        sleeve = share(done, f'lowerarm_{side}', f'upperarm_{side}')
        amount += sleeve * (np.exp(-(along / 0.07) ** 2) * 0.005 + np.exp(-((along - 0.24) / 0.06) ** 2) * 0.004)
        phase = np.where(sleeve > 0.5, along * 100, phase)
    done.swell(size * amount * np.sin(phase + noise(done.v * 8, 5) * 3.5))
    return done


def quilt(done, body, step_size=0.075, depth=0.011):
    """Rows of padding, for a puffer jacket."""
    h = body.heads
    phase = done.v[:, 2] / step_size
    for side in 'lr':
        shoulder, wrist = h[f'upperarm_{side}'], h[f'hand_{side}']
        way = (wrist - shoulder) / np.linalg.norm(wrist - shoulder)
        sleeve = share(done, f'lowerarm_{side}', f'upperarm_{side}', f'hand_{side}')
        phase = np.where(sleeve > 0.55, ((done.v - shoulder) @ way) / step_size + 0.3, phase)
    row = np.abs(np.sin(phase * math.pi)) ** 0.55
    done.swell(depth * (row - 0.35))
    done.c = done.c * (0.45 + 0.55 * step(0.05, 0.5, row))[:, None]
    return done


def skirt_piece(body, hem, ease, flare=0.0):
    piece = body.piece('helper-skirt')
    piece.cut([0, 0, hem], [0, 0, -1])
    top = piece.v[:, 2].max()
    middle = np.array([0, body.heads['pelvis'][1], 0])
    out = (piece.v - middle) * [1, 1, 0]
    out /= np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-6)
    piece.v += out * (ease + flare * (top - piece.v[:, 2]) / (top - hem))[:, None]
    # Swings with both legs a little, so that it does not split between them.
    legs = ['thigh_l', 'thigh_r', 'calf_l', 'calf_r']
    x = piece.v[:, 0]
    left = step(0.10, -0.10, x)
    low = step(top - 0.04, top - 0.36, piece.v[:, 2])
    w = np.zeros_like(piece.w)
    w[:, BONES.index('pelvis')] = 1 - low * 0.9
    w[:, BONES.index('thigh_l')] = low * 0.9 * left
    w[:, BONES.index('thigh_r')] = low * 0.9 * (1 - left)
    piece.w = w
    return piece


def coat(body, ease=0.022, sleeve=0.02, collar='stand', long=None, puffer=False, flare=0.0):
    """A jacket, or with `long` a coat that reaches down to that height."""
    h = body.heads
    hips = h['thigh_l'][2] - 0.035
    parts = [_torso(body, ease, hips, sleeve)]
    if long:
        parts.append(skirt_piece(body, long, ease + 0.004, flare))
    if collar == 'stand':
        parts.append(neck_ring(body, 0.012, 0.012, 0.036, -0.006, 0.5))
    elif collar == 'hood':
        parts += hood_down(body)
    elif collar == 'hood up':
        parts += hood_up(body)
    elif collar == 'round':
        parts.append(neck_ring(body, 0.004, 0.012, 0.014, -0.03))
    done = fuse(parts, 0.011, 5 if not puffer else 3)
    return quilt(done, body) if puffer else folds(done, body)


def hood_down(body):
    a = body.heads['neck_01']
    lump = ball(a + np.array([0, -0.085, -0.015]), [0.115, 0.05, 0.075], TOP, 'spine_03', 10, 16)
    lump.v[:, 2] -= 0.35 * np.abs(lump.v[:, 0]) - 0.02
    collar = neck_ring(body, 0.022, 0.02, 0.03, -0.012, 0.9, -0.03)
    return [lump, collar]


def _head_shell(body, keep, out):
    """Part of the scalp, moved outwards."""
    head = body.piece('body', body.w[:, BONES.index('head')] > 0.5)
    centre = head_centre(body)
    rel = head.v - centre
    good = keep(rel)
    faces = [f for f in head.f if all(good[i] for i in f)]
    ids = sorted({i for f in faces for i in f})
    at = {i: n for n, i in enumerate(ids)}
    piece = Piece(head.v[ids], [[at[i] for i in f] for f in faces], head.w[ids])
    # Ears and brows are smoothed away before it grows.
    was = np.linalg.norm(piece.v - centre, axis=1, keepdims=True)
    piece.smooth(8, 0.5, hold_rim=False)
    rel = piece.v - centre
    now = np.linalg.norm(rel, axis=1, keepdims=True)
    piece.v += rel / now * np.clip(was - now, 0, 0.012)
    rel = piece.v - centre
    piece.v += rel / np.linalg.norm(rel, axis=1, keepdims=True) * np.reshape(out(rel) if callable(out) else np.full(len(rel), out), (-1, 1))
    # Close it through the middle of the head, as fuse() needs solid shapes.
    sides = {}
    for f in piece.f:
        for a, b in zip(f, f[1:] + f[:1]):
            sides[(a, b)] = 1
    rim = [(a, b) for a, b in sides if (b, a) not in sides]
    piece.v = np.vstack([piece.v, centre - [0, 0, 0.03]])
    piece.w = np.vstack([piece.w, bound_to([0], 'head')])
    piece.c = np.ones((len(piece.v), 3))
    piece.f = piece.f + [[b, a, len(piece.v) - 1] for a, b in rim]
    return piece


def head_centre(body):
    eye = (eye_centre(body, 'l') + eye_centre(body, 'r')) / 2
    return np.array([0, body.heads['head'][1] + 0.01, eye[2] + 0.02])


def eye_centre(body, side):
    return body.v[body._ids(f'helper-{side}-eye')].mean(0)


def _scalp(rel, long=True):
    """Whether hair grows here: above a line that dips from the forehead to the nape, over the ears if long."""
    y, z = rel[:, 1], rel[:, 2]
    if not long:
        return z > np.interp(y, [-0.10, -0.05, -0.03, 0.0, 0.03, 0.045, 0.06, 0.12], [-0.085, -0.07, -0.015, 0.0, -0.005, 0.02, 0.05, 0.054])
    front = np.interp(y, [-0.10, -0.03, 0.0, 0.035, 0.06, 0.12], [-0.105, -0.075, -0.03, -0.01, 0.048, 0.052])
    return z > front


def _solid_scalp(body, out, long=True):
    """The scalp grown outwards and closed off inside the head."""
    return _head_shell(body, lambda r: _scalp(r, long), out)


def short_hair(body, thick=0.012, top=0.012, seed=1):
    out = lambda r: thick * step(-0.05, 0.06, r[:, 2]) + 0.005 + top * step(0.03, 0.10, r[:, 2]) * (1 + 0.4 * noise(r * 40, seed))
    hair = fuse([_solid_scalp(body, out, False)], 0.006, 2, HAIR)
    return tousle(hair, body, seed)


def tousle(hair, body, seed, size=0.0025, reach=70):
    rel = hair.v - head_centre(body)
    lock = np.arctan2(rel[:, 0], rel[:, 1] + 0.04)
    strand = np.sin(lock * 26 + noise(rel * 22, seed) * 4)
    hair.swell(size * strand)
    hair.c = hair.c * (0.72 + 0.28 * strand)[:, None]
    return hair


def long_hair(body, seed=2, length=0.24, thick=0.017):
    shell = _solid_scalp(body, thick)
    a = head_centre(body)
    neck = body.heads['neck_01']
    curtain = []
    for x, y, wide in ((-0.066, -0.035, 0.026), (0.066, -0.035, 0.026), (-0.035, -0.082, 0.034), (0.035, -0.082, 0.034), (0, -0.09, 0.034)):
        end = np.array([x * 1.35, min(y, -0.05) - 0.085, a[2] - length - 0.02 * abs(x) / 0.06])
        points = [a + [x * 0.9, y * 0.9, 0.03], a + [x * 1.1, y, -0.06], a * [0, 1, 0] + [x * 1.25, y - 0.035, a[2] - 0.14], end]
        curtain.append(tube(points, [[wide, 0.02], [wide, 0.022], [wide * 1.1, 0.022], [wide * 0.8, 0.012]], HAIR, 'head'))
    for piece in curtain:
        low = step(a[2] - 0.10, a[2] - length, piece.v[:, 2])[:, None]
        piece.w = piece.w * (1 - low) + bound_to(piece.v, 'spine_03') * low
    hair = fuse([shell] + curtain, 0.008, 4, HAIR)
    return tousle(hair, body, seed, 0.0035)


def tied_hair(body, seed=3, high=0.02, bun=True):
    shell = _solid_scalp(body, 0.008)
    a = head_centre(body)
    if bun:
        extra = ball(a + np.array([0, -0.118, high]), [0.036, 0.034, 0.036], HAIR, 'head')
    else:
        extra = tube([a + [0, -0.095, high], a + [0, -0.135, high - 0.005], a + [0, -0.150, high - 0.08], a + [0, -0.135, high - 0.2]], [[0.014, 0.014], [0.024, 0.022], [0.026, 0.022], [0.008, 0.008]], HAIR, 'head')
    return tousle(fuse([shell, extra], 0.007, 3, HAIR), body, seed, 0.0018)


def beanie(body, bobble=False):
    keep = lambda r: r[:, 2] > np.interp(r[:, 1], [-0.1, -0.02, 0.1], [-0.045, -0.02, 0.028])
    shell = _head_shell(body, keep, lambda r: 0.013 + 0.018 * step(0.05, 0.12, r[:, 2]))
    parts = [shell]
    if bobble:
        parts.append(ball(head_centre(body) + np.array([0, -0.02, shell.v[:, 2].max() - head_centre(body)[2] + 0.022]), [0.033] * 3, HAT, 'head'))
    hat = fuse(parts, 0.008, 6, HAT)
    rel = hat.v - head_centre(body)
    lower = rel[:, 2] - np.interp(rel[:, 1], [-0.1, -0.02, 0.1], [-0.045, -0.02, 0.028])
    hat.swell(0.004 * step(0.05, 0.042, lower))
    hat.c = hat.c * (1 - 0.35 * np.exp(-((lower - 0.047) / 0.006) ** 2))[:, None]
    return hat


def flat_cap(body):
    keep = lambda r: r[:, 2] > np.interp(r[:, 1], [-0.1, 0.0, 0.1], [0.0, 0.03, 0.045])
    shell = _head_shell(body, keep, lambda r: 0.012 + 0.012 * step(0.0, 0.08, np.abs(r[:, 1])))
    a = head_centre(body)
    top = shell.v[:, 2].max()
    crown = ball([0, a[1] + 0.012, top - 0.030], [0.100, 0.132, 0.034], HAT, 'head')
    # Higher at the back, falling to the peak.
    crown.v[:, 2] -= 0.20 * (crown.v[:, 1] - a[1])
    peak = ball([0, a[1] + 0.112, top - 0.068], [0.070, 0.050, 0.009], HAT, 'head')
    return fuse([shell, crown, peak], 0.008, 3, HAT)


def peaked_cap(body):
    """A police cap: a wide flat top, a band that the shader draws chequers on, and a shiny peak."""
    a = head_centre(body)
    line = 0.052 # where the band starts, above the middle of the head
    shell = _head_shell(body, lambda r: r[:, 2] > line - 0.012, 0.007)
    top = a[2] + 0.108
    band = ball([0, a[1] + 0.002, a[2] + line + 0.020], [0.088, 0.108, 0.026], HAT, 'head', 8, 28, 0.42)
    crown = ball([0, a[1] + 0.008, top], [0.122, 0.138, 0.021], HAT, 'head', 8, 28, 0.8)
    crown.v[:, 2] += 0.16 * (crown.v[:, 1] - a[1]) # it stands up at the front
    cap = fuse([shell, band, crown], 0.0065, 3, HAT)
    v, f = [], []
    across = 14
    for row, (out, down) in enumerate(((0.0, 0.0), (0.028, 0.008), (0.050, 0.022), (0.056, 0.030))):
        for lift in (0.0025, -0.0025):
            for i in range(across + 1):
                t = -1 + 2 * i / across
                angle = t * 1.05
                far = out * math.sqrt(max(0, 1 - t * t))
                v.append([math.sin(angle) * (0.086 + far), a[1] + 0.002 + math.cos(angle) * (0.106 + far), a[2] + line + 0.001 - down * (1 - t * t) - 0.012 * t * t + lift])
    wide = across + 1
    for row in range(3):
        for i in range(across):
            one, two = row * 2 * wide + i, (row + 1) * 2 * wide + i
            f += [[one, one + 1, two + 1, two], [one + wide, two + wide, two + wide + 1, one + wide + 1]]
    for i in range(across): # the thin front edge
        one = 6 * wide + i
        f.append([one, one + 1, one + wide + 1, one + wide])
    v = np.array(v)
    peak = Piece(v, f, bound_to(v, 'head'), SHOE) # as shiny as the shoes
    return cap, peak


def duty_belt(body, trouser_piece):
    """Pouches, a radio and a holder for the baton, on a belt."""
    h = body.heads
    z = h['spine_01'][2] - 0.035
    near = trouser_piece.v[np.abs(trouser_piece.v[:, 2] - z) < 0.03]
    middle = (near[:, 1].max() + near[:, 1].min()) / 2
    wide, deep = np.abs(near[:, 0]).max() + 0.012, (near[:, 1].max() - near[:, 1].min()) / 2 + 0.012
    parts = [ring([0, middle, z], wide, deep, 0.008, 0.026, bound_source(body, 'pelvis'), BAG)]
    for angle, size in ((25, [0.030, 0.018, 0.045]), (-15, [0.026, 0.018, 0.040]), (150, [0.034, 0.022, 0.050]), (195, [0.034, 0.022, 0.045]), (70, [0.028, 0.020, 0.055])):
        a = math.radians(angle)
        at = [math.cos(a) * (wide + 0.016), middle + math.sin(a) * (deep + 0.016), z - 0.010]
        pouch = ball([0, 0, 0], size, BAG, 'pelvis', 8, 12, 0.5)
        turned = pouch.v.copy()
        c, s = math.cos(a - math.pi / 2), math.sin(a - math.pi / 2)
        turned[:, 0], turned[:, 1] = pouch.v[:, 0] * c - pouch.v[:, 1] * s, pouch.v[:, 0] * s + pouch.v[:, 1] * c
        pouch.v = turned + at
        parts.append(pouch)
    return fuse(parts, 0.0075, 1, BAG)


def bound_source(body, bone):
    """Something for weights_from() that is all one bone."""
    v = body.v[::50]
    return Piece(v, [], bound_to(v, bone))


def chest_radio(body, coat_piece):
    """A radio clipped to the left of the chest, with its aerial."""
    z = body.heads['spine_03'][2] + 0.03
    near = coat_piece.v[(np.abs(coat_piece.v[:, 0] + 0.085) < 0.03) & (np.abs(coat_piece.v[:, 2] - z) < 0.04)]
    y = near[:, 1].max()
    box = ball([-0.085, y + 0.012, z], [0.028, 0.016, 0.052], BAG, 'spine_03', 8, 12, 0.45)
    aerial = tube([[-0.103, y + 0.014, z + 0.04], [-0.105, y + 0.012, z + 0.115]], [[0.0055, 0.0055]] * 2, BAG, 'spine_03', 6)
    return join_one([box, aerial])


def join_one(pieces):
    whole = join(pieces)
    return Piece(whole.v, whole.f, whole.w, pieces[0].part, whole.c)


def _hand(body, side):
    """The middle of the closed hand, the way to the knuckles, and the way to the thumb's side."""
    wrist, knuckle = body.heads[f'hand_{side}'], body.heads[f'middle_01_{side}']
    way = (knuckle - wrist) / np.linalg.norm(knuckle - wrist)
    across = body.heads[f'index_01_{side}'] - body.heads[f'pinky_01_{side}']
    across /= np.linalg.norm(across)
    palm = np.cross(way, across)
    if palm @ (body.heads[f'middle_03_{side}'] - knuckle) < 0:
        palm = -palm
    return knuckle + palm * 0.030, way, across


def baton(body):
    """Drawn out to its full length, in the right hand. It counts as a PHONE, which the shader can hide."""
    at, way, across = _hand(body, 'r')
    line = [at - across * 0.10, at + across * 0.10, at + across * 0.105, at + across * 0.27, at + across * 0.275, at + across * 0.42, at + across * 0.43, at + across * 0.45]
    size = [0.0155, 0.0155, 0.0105, 0.0105, 0.008, 0.008, 0.012, 0.010]
    out = tube(line, [[s, s] for s in size], PHONE, 'hand_r', 8)
    out.c[:] = 0.1
    return out


BRANCH_TIP = 0.30 # metres from the fist to the end of the nozzle


def branch(body):
    """The nozzle of a fire hose, held by a pistol grip in the right hand, with the start of the hose behind it. It points
    the way the forearm does, and counts as a PHONE, which the shader can hide."""
    at, way, across = _hand(body, 'r')
    over = at + across * 0.075
    grip = tube([at - across * 0.055, at + across * 0.06], [[0.017, 0.021]] * 2, PHONE, 'hand_r', 8)
    line = [(-0.16, 0.036), (-0.05, 0.036), (-0.045, 0.027), (0.06, 0.027), (0.065, 0.036), (0.16, 0.036), (0.165, 0.030), (0.21, 0.030), (0.215, 0.041), (0.285, 0.041), (0.30, 0.034)]
    barrel = tube([over + way * a for a, _ in line], [[r, r] for _, r in line], PHONE, 'hand_r', 12)
    # Black, with bright metal at the couplings.
    along = (barrel.v - over) @ way
    barrel.c[:] = np.where(((along > 0.062) & (along < 0.162))[:, None], 1.0, 0.12)
    grip.c[:] = 0.12
    return join_one([barrel, grip])


def branch_end(body):
    at, way, across = _hand(body, 'r')
    return at + across * 0.075 + way * BRANCH_TIP


def fire_helmet(body):
    """A shell that comes down over the ears, with a comb along the top, and the dark visor pushed up at the front."""
    keep = lambda r: r[:, 2] > np.interp(r[:, 1], [-0.1, -0.02, 0.04, 0.1], [-0.075, -0.070, 0.0, 0.046])
    shell = _head_shell(body, keep, lambda r: 0.030 + 0.012 * step(-0.02, 0.10, r[:, 2]))
    a = head_centre(body)
    top = shell.v[:, 2].max()
    comb = tube([[0, a[1] + 0.115, a[2] + 0.075], [0, a[1] + 0.07, top - 0.012], [0, a[1] - 0.01, top + 0.004], [0, a[1] - 0.08, top - 0.022], [0, a[1] - 0.125, a[2] + 0.03]], [[0.020, 0.014]] * 5, HAT, 'head')
    brim = ring([0, a[1] + 0.002, a[2] + 0.022], 0.108, 0.136, 0.008, 0.010, body_top(body), HAT, 0.022)
    brim.w = bound_to(brim.v, 'head')
    hat = fuse([shell, comb, brim], 0.0075, 4, HAT)
    v, f = [], []
    for row, (z, out) in enumerate(((0.050, 0.010), (0.075, 0.013), (0.105, 0.006), (0.120, -0.006))):
        for i in range(13):
            t = (-1 + i / 6) * 1.15
            v.append([math.sin(t) * (0.112 + out), a[1] + 0.004 + math.cos(t) * (0.138 + out), a[2] + z])
    for row in range(3):
        for i in range(12):
            one, two = row * 13 + i, (row + 1) * 13 + i
            f.append([one + 1, one, two, two + 1])
    v = np.array(v)
    return hat, Piece(v, f, bound_to(v, 'head'), SHOE) # as shiny as the shoes


def air_set(body, coat_piece):
    """The cylinder and the back plate of a breathing set."""
    h = body.heads
    middle = (h['spine_02'] + h['neck_01']) / 2
    back = coat_piece.v[(np.abs(coat_piece.v[:, 0]) < 0.08) & (np.abs(coat_piece.v[:, 2] - middle[2]) < 0.12), 1].min()
    z = middle[2] - 0.05
    bottle = tube([[0, back - 0.095, z - 0.27], [0, back - 0.095, z - 0.24], [0, back - 0.095, z + 0.17], [0, back - 0.095, z + 0.21], [0, back - 0.095, z + 0.22]], [[0.030, 0.030], [0.072, 0.072], [0.072, 0.072], [0.045, 0.045], [0.010, 0.010]], BAG, 'spine_03', 16)
    plate = ball([0, back - 0.015, z - 0.02], [0.11, 0.022, 0.25], BAG, 'spine_03', 8, 14, 0.5)
    plate.c[:] = 0.15
    valve = ball([0, back - 0.095, z - 0.29], [0.035, 0.03, 0.03], BAG, 'spine_03', 6, 10, 0.6)
    valve.c[:] = 0.15
    _, *straps = backpack(body, coat_piece)
    for s in straps:
        s.c[:] = 0.12
    return [bottle, plate, valve, *straps]


def handcuffs(body):
    """A ring round each wrist. The game shows them once they are on, and they count as a PHONE too."""
    rings = []
    for side in 'lr':
        elbow, wrist = body.heads[f'lowerarm_{side}'], body.heads[f'hand_{side}']
        way = (wrist - elbow) / np.linalg.norm(wrist - elbow)
        at = wrist - way * 0.012
        a = np.cross(way, UP)
        a /= np.linalg.norm(a)
        b = np.cross(way, a)
        for shift in (-0.006, 0.006):
            points = [at + way * shift + a * math.cos(math.tau * i / 16) * 0.043 + b * math.sin(math.tau * i / 16) * 0.036 for i in range(17)]
            rings.append(tube(points, [[0.0042, 0.0042]] * 17, PHONE, f'lowerarm_{side}', 6))
    out = join_one(rings)
    out.c[:] = 0.7
    return out


def hood_up(body):
    keep = lambda r: ~((r[:, 1] > 0.045) & (r[:, 2] < 0.06)) & (r[:, 2] > -0.13)
    out = lambda r: 0.022 + 0.02 * step(0.0, 0.1, r[:, 1]) + 0.018 * step(0, -0.1, r[:, 1])
    shell = _head_shell(body, keep, out)
    a, n = head_centre(body), body.heads['neck_01']
    # The rim frames the face; the back runs down into the collar.
    rim, radii = [], []
    for i in range(17):
        t = math.radians(-128 + 256 * i / 16)
        rim.append(a + np.array([0.098 * math.sin(t), 0.074 - 0.018 * (1 - math.cos(t)), -0.012 + (0.113 if math.cos(t) > 0 else 0.128) * math.cos(t)]))
        radii.append([0.02, 0.02])
    rim = tube(rim, radii, TOP, 'head')
    back = tube([a + [0, -0.075, -0.02], a + [0, -0.09, -0.10], n + [0, -0.075, -0.02]], [[0.085, 0.04], [0.085, 0.045], [0.12, 0.05]], TOP, 'head')
    low = step(a[2] - 0.05, n[2], back.v[:, 2])[:, None]
    back.w = back.w * (1 - low) + bound_to(back.v, 'spine_03') * low
    collar = neck_ring(body, 0.03, 0.024, 0.045, 0.0, 0.7, -0.03)
    return [shell, rim, back, collar]


def scarf(body, seed=4):
    parts = [neck_ring(body, 0.028, 0.026, 0.032, 0.012, 0, -0.02, HAT), neck_ring(body, 0.034, 0.022, 0.026, -0.022, 0, -0.03, HAT)]
    done = fuse(parts, 0.009, 3, HAT)
    a = np.arctan2(done.v[:, 0], done.v[:, 1])
    done.swell(0.004 * np.sin(a * 16 + noise(done.v * 14, seed) * 4 + done.v[:, 2] * 60))
    return done


def shoes(body, sole=0.024, boot=False):
    out = []
    for side in 'lr':
        ankle, foot = body.heads[f'foot_{side}'], body.heads[f'ball_{side}']
        toe = body.tails[f'ball_{side}']
        way = (toe - ankle) * [1, 1, 0]
        long = np.linalg.norm(way)
        way /= long
        heel = ankle - way * 0.052
        heel[2] = 0
        tip = ankle + way * (long + 0.028)
        tip[2] = 0
        at = lambda t, z: heel + (tip - heel) * t + UP * z
        # A row of rounded slices from heel to toe: [place, half width, height].
        slices = [(-0.01, 0.024, 0.058), (0.05, 0.034, 0.082), (0.2, 0.037, 0.095), (0.36, 0.038, 0.090), (0.52, 0.043, 0.070), (0.7, 0.050, 0.056), (0.86, 0.044, 0.046), (0.96, 0.030, 0.036), (1.0, 0.012, 0.026)]
        across = np.cross(way, UP)
        v, f = [], []
        n = 12
        for t, wide, high in slices:
            for c in range(n):
                a = math.tau * c / n
                x, z = math.cos(a), math.sin(a)
                x, z = np.sign(x) * abs(x) ** 0.7, np.sign(z) * abs(z) ** 0.7
                v.append(at(t, high / 2 + z * high / 2) + across * x * wide * (0.85 if z > 0.5 else 1))
        for i in range(len(slices) - 1):
            for c in range(n):
                d = (c + 1) % n
                f.append([i * n + c, i * n + d, (i + 1) * n + d, (i + 1) * n + c])
        v = np.array(v)
        shaft = tube([ankle + UP * (0.16 if boot else 0.035), ankle * [1, 1, 0] + UP * 0.05], [[0.052, 0.060], [0.044, 0.050]], SHOE, f'foot_{side}')
        shoe = fuse([Piece(v, f, bound_to(v, f'foot_{side}'), SHOE), shaft], 0.007, 2, SHOE)
        shoe.v[:, 2] = np.maximum(shoe.v[:, 2], 0)
        forward = (shoe.v - foot) @ way
        bend = step(-0.02, 0.03, forward)[:, None]
        shoe.w = bound_to(v, f'ball_{side}')[:1] * bend + bound_to(v, f'foot_{side}')[:1] * (1 - bend)
        if boot:
            high = step(0.08, 0.16, shoe.v[:, 2])[:, None]
            shoe.w = shoe.w * (1 - high) + bound_to(v, f'calf_{side}')[:1] * high
        shoe.c = shoe.c * np.where(shoe.v[:, 2] < sole, 1.0, 0.55)[:, None]
        out.append(shoe)
    return out


def backpack(body, coat_piece):
    h = body.heads
    middle = (h['spine_02'] + h['neck_01']) / 2
    back = coat_piece.v[(np.abs(coat_piece.v[:, 0]) < 0.08) & (np.abs(coat_piece.v[:, 2] - middle[2]) < 0.12), 1].min()
    bag = ball([0, back - 0.065, middle[2] - 0.03], [0.145, 0.085, 0.215], BAG, 'spine_03', 12, 20, 0.62)
    pocket = ball([0, back - 0.145, middle[2] - 0.10], [0.105, 0.032, 0.10], BAG, 'spine_03', 8, 14, 0.62)
    out = fuse([bag, pocket], 0.012, 2, BAG)
    straps = []
    for side in (-1, 1):
        x = 0.118 * side
        # Follow the front of the coat down from the shoulder.
        points = []
        for z in np.linspace(middle[2] + 0.13, middle[2] - 0.12, 7):
            near = coat_piece.v[(np.abs(coat_piece.v[:, 0] - x) < 0.03) & (np.abs(coat_piece.v[:, 2] - z) < 0.03)]
            points.append([x, near[:, 1].max() + 0.004, z])
        top = coat_piece.v[(np.abs(coat_piece.v[:, 0] - x) < 0.025)]
        top = top[top[:, 2] < h['neck_01'][2] + 0.02]
        high = top[:, 2].max()
        under = coat_piece.v[(np.abs(coat_piece.v[:, 2] - middle[2] + 0.17) < 0.02) & (coat_piece.v[:, 0] * side < 0.24) & (coat_piece.v[:, 0] * side > 0)]
        points = [[x, back - 0.02, middle[2] + 0.12], [x, (back + points[0][1]) / 2, high + 0.006]] + points
        points += [[np.abs(under[:, 0]).max() * side, 0.0, middle[2] - 0.17], [0.12 * side, back - 0.02, middle[2] - 0.2]]
        straps.append(tube(points, [[0.024, 0.009]] * len(points), BAG, coat_piece, 8))
    return [out] + straps


def shoulder_bag(body, coat_piece, side=1):
    h = body.heads
    hip = h['pelvis'][2] + 0.02
    near = coat_piece.v[np.abs(coat_piece.v[:, 2] - hip) < 0.05]
    near = near[np.abs(near[:, 0]) < 0.30]
    x = np.abs(near[:, 0]).max() * side
    bag = fuse([ball([x + 0.035 * side, -0.02, hip - 0.02], [0.05, 0.15, 0.12], BAG, 'pelvis', 10, 16, 0.6)], 0.012, 2, BAG)
    points = []
    for t in np.linspace(0, 1, 9):
        # Across the chest from the far shoulder to the bag.
        sx = -0.10 * side * (1 - t) + x * 0.98 * t
        z = h['neck_01'][2] - 0.02 + (hip + 0.06 - h['neck_01'][2] + 0.02) * t
        near = coat_piece.v[(np.abs(coat_piece.v[:, 0] - sx) < 0.035) & (np.abs(coat_piece.v[:, 2] - z) < 0.035)]
        y = near[:, 1].max() + 0.004 if len(near) else points[-1][1] - 0.02
        points.append([sx, y, z])
    strap = tube(points, [[0.018, 0.006]] * len(points), BAG, coat_piece, 8)
    return [bag, strap]


def head_and_hands(body, beard=0.0, neck_from=None):
    """Bare skin that shows: face, neck and hands, coloured."""
    w = body.w
    pick = lambda *b: w[:, [BONES.index(x) for x in b]].sum(1)
    low = body.heads['neck_01'][2] - 0.05
    face = body.piece('body', (pick('head', 'neck_01') > 0.25) & (body.v[:, 2] > low))
    hands = body.piece('body', pick('hand_l', 'hand_r') > 0.45)
    c = face.c
    v = face.v
    eyes = [eye_centre(body, s) for s in 'lr']
    mouth = body.v[body._ids('helper-upper-teeth')].mean(0)
    front = v[:, 1] > mouth[1] - 0.01
    lips = np.exp(-((v[:, 0] / 0.025) ** 4) - ((v[:, 2] - mouth[2] + 0.002) / 0.0085) ** 4) * front
    c *= 1 - lips[:, None] * np.array([0.22, 0.52, 0.48])
    for e in eyes:
        side = np.sign(e[0])
        d = v - e
        brow = np.exp(-((d[:, 0] - side * 0.002) / 0.022) ** 4 - ((d[:, 2] - 0.021 + 6 * (d[:, 0] - side * 0.004) ** 2) / 0.0052) ** 2) * (v[:, 1] > e[1] - 0.005)
        c *= 1 - brow[:, None] * np.array([0.90, 0.92, 0.93])
        socket = np.exp(-(d[:, 0] / 0.019) ** 2 - (d[:, 2] / 0.011) ** 2) * (v[:, 1] > e[1])
        c *= 1 - socket[:, None] * np.array([0.42, 0.48, 0.48])
    cheeks = np.exp(-((np.abs(v[:, 0]) - 0.042) / 0.018) ** 2 - ((v[:, 2] - mouth[2] - 0.03) / 0.02) ** 2) * front
    c *= 1 - cheeks[:, None] * np.array([0.0, 0.12, 0.10])
    if beard:
        jaw = step(mouth[2] + 0.018, mouth[2] - 0.006, v[:, 2]) * step(body.heads['head'][2] - 0.045, body.heads['head'][2] - 0.01, v[:, 2]) * step(0.0, 0.03, v[:, 1] - body.heads['head'][1]) * (1 - lips)
        c *= 1 - beard * jaw[:, None] * np.array([0.72, 0.76, 0.78])
    parts = [face, hands]
    for s in 'lr':
        eye = body.piece(f'helper-{s}-eye')
        e = eye_centre(body, s)
        r = np.linalg.norm((eye.v - e)[:, [0, 2]], axis=1)
        ahead = eye.v[:, 1] > e[1]
        eye.part = EYE
        eye.c = np.where((r < 0.0062)[:, None] & ahead[:, None], [[0.05, 0.035, 0.025]], [[0.30, 0.27, 0.25]])
        eye.w = bound_to(eye.v, 'head')
        parts.append(eye)
    return parts


def phone(body):
    """In the right hand; the shader hides it from people who are not using one."""
    wrist, knuckle = body.heads['hand_r'], body.heads['middle_01_r']
    way = (knuckle - wrist) / np.linalg.norm(knuckle - wrist)
    across = body.heads['index_01_r'] - body.heads['pinky_01_r']
    across /= np.linalg.norm(across)
    palm = np.cross(way, across)
    inside = body.heads['middle_03_r'] - knuckle
    if palm @ inside < 0:
        palm = -palm
    at = knuckle + palm * 0.030 + way * 0.01
    v, c = [], []
    for z in (-1, 1):
        for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            v.append(at + across * 0.036 * x + way * 0.075 * y + palm * 0.004 * z)
            c.append([0.02] * 3)
    f = [[0, 3, 2, 1], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]
    # The screen, a hair above the glass, on the side that faces its owner.
    for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        v.append(at + across * 0.034 * x + way * 0.072 * y + palm * 0.0042)
        c.append([1.0] * 3)
    f += [[4, 5, 6, 7], [8, 9, 10, 11]]
    n = np.cross(np.array(v[9]) - v[8], np.array(v[10]) - v[8])
    if n @ palm < 0:
        f = [g[::-1] for g in f]
    return Piece(np.array(v), f, bound_to(v, 'hand_r'), PHONE, np.array(c))
