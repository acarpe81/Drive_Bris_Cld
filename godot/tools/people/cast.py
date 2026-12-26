"""Who walks about: bodies, clothes and the colours each may wear."""
from body import thin
from dress import (air_set, backpack, baton, branch, beanie, chest_radio, coat, duty_belt, fire_helmet, flat_cap, handcuffs, head_and_hands, leggings, long_hair,
                   peaked_cap, phone, scarf, shoes, short_hair, shoulder_bag, tied_hair, trousers)

PALE, OLIVE, BROWN, DARK = [0.37, 0.225, 0.165], [0.28, 0.17, 0.112], [0.145, 0.078, 0.048], [0.080, 0.043, 0.028]
GREY = [0.27, 0.265, 0.255]
HAIR = [[0.020, 0.012, 0.008], [0.055, 0.030, 0.016], [0.11, 0.062, 0.030], [0.24, 0.155, 0.075]]
BLACK = [[0.008, 0.007, 0.007]]
DENIM = [[0.030, 0.045, 0.085], [0.018, 0.025, 0.045], [0.075, 0.10, 0.145], [0.012, 0.012, 0.014], [0.05, 0.05, 0.055]]
SMART = [[0.015, 0.016, 0.020], [0.05, 0.05, 0.055], [0.10, 0.082, 0.058], [0.03, 0.032, 0.045]]
PLAIN = [[0.012, 0.014, 0.018], [0.022, 0.030, 0.052], [0.045, 0.052, 0.030], [0.06, 0.062, 0.066], [0.060, 0.046, 0.030], [0.060, 0.013, 0.014], [0.016, 0.018, 0.021]]
BRIGHT = PLAIN + [[0.20, 0.115, 0.022], [0.022, 0.060, 0.080], [0.17, 0.17, 0.165], [0.11, 0.035, 0.050]]
WOOL = [[0.014, 0.014, 0.017], [0.045, 0.045, 0.049], [0.125, 0.085, 0.050], [0.017, 0.023, 0.040], [0.045, 0.014, 0.018]]
HATS = [[0.02, 0.02, 0.024], [0.08, 0.016, 0.015], [0.04, 0.044, 0.026], [0.14, 0.09, 0.022], [0.09, 0.09, 0.095], [0.02, 0.05, 0.10]]


def mix(kind, age, race, weight='average', muscle='average', old=0.0):
    """MakeHuman's shapes, by share. `old` goes from 0, a young adult, to 1."""
    out = {}
    for years, share in (('young', 1 - old), ('old', old)):
        if share:
            out[f'macrodetails/{race}-{kind}-{years}'] = share
            out[f'macrodetails/universal-{kind}-{years}-{muscle}muscle-{weight}weight'] = share
    return out


def person(name, kind, height, race='caucasian', weight='average', muscle='average', old=0.0, legs='trousers', top=None, long=0,
           hair=None, hat=None, neck=False, bag=None, boot=False, beard=0.0, skin=(PALE,), hairs=HAIR, tops=PLAIN, bottoms=DENIM,
           cloth=0, zip=True, walk=None, job=None):
    return locals()


# cloth: 0 smooth and a little shiny when wet, 1 wool, 2 cotton
CAST = [
    person('student', 'male', 1.78, long=0.74, top={'collar': 'hood'}, hair='short', bag='pack', beard=0.25, skin=(PALE, OLIVE), tops=PLAIN),
    person('hoodie', 'male', 1.75, old=0.1, top={'ease': 0.02, 'sleeve': 0.016, 'collar': 'hood up'}, beard=0.5, skin=(PALE, OLIVE), tops=PLAIN, cloth=2, zip=False),
    person('office', 'male', 1.83, old=0.35, long=0.56, top={'ease': 0.018, 'collar': 'stand', 'flare': 0.01}, neck=True, hair='short', skin=(PALE, OLIVE), tops=WOOL, bottoms=SMART, cloth=1, zip=False),
    person('grandad', 'male', 1.71, old=0.95, top={'ease': 0.022}, hat='cap', hair='thin', hairs=[GREY], skin=(PALE,), tops=PLAIN, bottoms=SMART,
           walk={'seconds': 1.2, 'speed': 0.98, 'swing': 0.7, 'bent': (9, 0, 6)}),
    person('big', 'male', 1.80, weight='max', old=0.4, top={'ease': 0.014, 'sleeve': 0.014}, hat='beanie', beard=1.0, skin=(PALE, OLIVE), tops=PLAIN,
           walk={'seconds': 1.14, 'speed': 1.2, 'wide': 0.115, 'sway': 1.5}),
    person('puffer', 'male', 1.81, race='african', top={'ease': 0.03, 'sleeve': 0.028, 'puffer': True}, hair='crop', hairs=BLACK, beard=0.2, skin=(DARK, BROWN), tops=BRIGHT),
    person('scarf', 'female', 1.67, legs='leggings', top={'ease': 0.028, 'sleeve': 0.026, 'puffer': True}, neck=True, hair='long', bag='shoulder', boot=True, skin=(PALE, OLIVE), tops=BRIGHT,
           bottoms=DENIM, walk={'wide': 0.06, 'sway': 1.4, 'seconds': 1.02}),
    person('bobble', 'female', 1.64, legs='leggings', long=0.47, top={'ease': 0.018, 'flare': 0.04}, hat='bobble', hair='tail', skin=(PALE,), tops=WOOL, bottoms=SMART, cloth=1,
           walk={'wide': 0.06, 'sway': 1.3, 'seconds': 1.02}),
    person('trench', 'female', 1.72, old=0.3, legs='leggings', long=0.52, top={'ease': 0.017, 'flare': 0.03}, hair='bun', bag='shoulder', boot=True, skin=(PALE, OLIVE), tops=WOOL, bottoms=SMART, zip=False, cloth=1,
           walk={'wide': 0.055, 'sway': 1.4, 'speed': 1.45}),
    person('gran', 'female', 1.60, old=0.9, weight='average', long=0.60, top={'ease': 0.022, 'flare': 0.02}, hair='short', hairs=[GREY, [0.19, 0.185, 0.18]], bag='shoulder', skin=(PALE,), tops=WOOL + PLAIN, bottoms=SMART, cloth=1,
           walk={'seconds': 1.12, 'speed': 0.95, 'swing': 0.7, 'bent': (7, 0, 5)}),
    person('parka', 'female', 1.68, race='african', long=0.72, top={'collar': 'hood', 'ease': 0.024, 'flare': 0.02}, hair='bun', hairs=BLACK, skin=(BROWN, DARK), tops=BRIGHT,
           walk={'wide': 0.065, 'sway': 1.3}),
    person('hooded', 'female', 1.61, race='asian', long=0.66, top={'collar': 'hood up', 'ease': 0.022, 'flare': 0.02}, bag='pack', skin=(PALE, OLIVE), hairs=BLACK, tops=BRIGHT,
           walk={'wide': 0.065, 'sway': 1.2}),
]

# The two in the arrest (arrest.py) and the one with the fire hose, who are never among the people on the pavements.
SCENE = [
    person('officer', 'male', 1.82, muscle='average', old=0.2, top={'ease': 0.030, 'sleeve': 0.012, 'collar': 'round'}, hat='police', hair='crop', boot=True, job='officer',
           skin=([0.36, 0.215, 0.155],), hairs=[HAIR[1]], tops=[[0.010, 0.011, 0.014]], bottoms=[[0.009, 0.0095, 0.011]], cloth=2, zip=False),
    person('suspect', 'male', 1.76, top={'ease': 0.022, 'sleeve': 0.020, 'collar': 'hood'}, hair='short', beard=0.55, job='suspect',
           skin=(PALE,), hairs=[HAIR[0]], tops=[[0.115, 0.115, 0.122]], bottoms=[[0.016, 0.017, 0.021]], cloth=2, zip=False),
    person('firefighter', 'male', 1.80, top={'ease': 0.032, 'sleeve': 0.024, 'collar': 'stand', 'flare': 0.01}, hat='fire', bag='air', boot=True, job='firefighter',
           skin=([0.33, 0.20, 0.145],), hairs=[HAIR[0]], tops=[[0.185, 0.125, 0.055]], bottoms=[[0.175, 0.118, 0.052]], cloth=2, zip=False),
]


def dress(body, who):
    """All the pieces that one person is made of, each with its share of triangles."""
    legs = {'trousers': trousers, 'leggings': leggings}[who['legs']]
    upper = coat(body, long=who['long'] or None, **who['top'])
    face, hands, *eyes = head_and_hands(body, who['beard'])
    lower = legs(body, under=who['long'] + 0.09 if who['long'] else None)
    held = {'officer': baton, 'suspect': handcuffs, 'firefighter': branch}.get(who['job'], phone)
    out = [(face, 3000), (hands, 1000), *[(e, 80) for e in eyes], (upper, 2700), (lower, 1500), (held(body), 800)]
    out += [(s, 260) for s in shoes(body, boot=who['boot'])]
    hair = {
        'short': lambda: short_hair(body), 'crop': lambda: short_hair(body, 0.003, 0.002), 'thin': lambda: short_hair(body, 0.004, 0.0),
        'long': lambda: long_hair(body), 'tail': lambda: tied_hair(body, bun=False), 'bun': lambda: tied_hair(body),
    }
    if who['hair']:
        out.append((hair[who['hair']](), 1300))
    hats = {'cap': lambda: flat_cap(body), 'beanie': lambda: beanie(body), 'bobble': lambda: beanie(body, True)}
    if who['hat'] == 'police':
        cap, peak = peaked_cap(body)
        out += [(cap, 1100), (peak, 200)]
    elif who['hat'] == 'fire':
        helmet, visor = fire_helmet(body)
        out += [(helmet, 1400), (visor, 80)]
    elif who['hat']:
        out.append((hats[who['hat']](), 700))
    if who['job'] == 'officer':
        out += [(duty_belt(body, lower), 900), (chest_radio(body, upper), 200)]
    if who['neck']:
        out.append((scarf(body), 700))
    if who['bag'] == 'pack':
        bag, *straps = backpack(body, upper)
        out += [(bag, 500), *[(s, 200) for s in straps]]
    elif who['bag'] == 'air':
        out += [(p, 260) for p in air_set(body, upper)]
    elif who['bag'] == 'shoulder':
        bag, strap = shoulder_bag(body, upper)
        out += [(bag, 300), (strap, 160)]
    return [thin(p, n) for p, n in out], out
