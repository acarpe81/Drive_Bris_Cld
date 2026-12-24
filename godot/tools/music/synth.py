"""Instruments, effects and mixing for the game's music. Every sound is worked out here from sums, so there are
no samples or recordings to license. Sounds are numpy arrays of 32-bit floats: one row, or two for stereo."""

import numpy as np
from scipy import signal

RATE = 44100
chance = np.random.default_rng(1)

NAMES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def pitch(note):
    """The frequency of a note such as "F#2"."""
    number = NAMES[note[0]] + 12 * (int(note[-1]) + 1) + note.count("#") - note[1:].count("b")
    return 440 * 2 ** ((number - 69) / 12)


def clock(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def noise(count):
    return chance.standard_normal(count).astype(np.float32) * 0.33


def peak(sound, to=1.0):
    return (sound * (to / np.max(np.abs(sound)))).astype(np.float32)


def fade_out(sound, seconds=0.01):
    count = min(int(seconds * RATE), sound.shape[-1])
    sound[..., -count:] *= np.linspace(1, 0, count)
    return sound


# Filters


def low(sound, cutoff, order=2):
    return signal.sosfilt(signal.butter(order, cutoff, "low", fs=RATE, output="sos"), sound).astype(np.float32)


def high(sound, cutoff, order=2):
    return signal.sosfilt(signal.butter(order, cutoff, "high", fs=RATE, output="sos"), sound).astype(np.float32)


def band(sound, bottom, top, order=1):
    return signal.sosfilt(signal.butter(order, [bottom, top], "band", fs=RATE, output="sos"), sound).astype(np.float32)


def biquad(kind, cutoff, sharp, gain=0.0):
    """Robert Bristow-Johnson's filter recipes."""
    w = 2 * np.pi * min(cutoff, RATE * 0.45) / RATE
    c, alpha = np.cos(w), np.sin(w) / (2 * sharp)
    a = 10 ** (gain / 40)
    if kind == "low":
        top, bottom = [(1 - c) / 2, 1 - c, (1 - c) / 2], [1 + alpha, -2 * c, 1 - alpha]
    elif kind == "band":
        top, bottom = [alpha, 0, -alpha], [1 + alpha, -2 * c, 1 - alpha]
    elif kind == "notch":
        top, bottom = [1, -2 * c, 1], [1 + alpha, -2 * c, 1 - alpha]
    else:  # bell
        top, bottom = [1 + alpha * a, -2 * c, 1 - alpha * a], [1 + alpha / a, -2 * c, 1 - alpha / a]
    return np.array(top) / bottom[0], np.array(bottom) / bottom[0]


def bell(sound, middle, gain, sharp=0.8):
    return signal.lfilter(*biquad("bell", middle, sharp, gain), sound).astype(np.float32)


STEP = 64  # samples between changes of a moving filter


def moving(sound, cutoffs, sharp=0.9, kind="low"):
    """A filter whose cutoff changes. `cutoffs` has a value for each sample, or for each STEP samples."""
    if sound.ndim == 2:
        return np.stack([moving(side, cutoffs, sharp, kind) for side in sound])
    if len(cutoffs) == len(sound):
        cutoffs = cutoffs[::STEP]
    made = np.empty_like(sound, dtype=np.float32)
    state = np.zeros(2)
    for i in range(0, len(sound), STEP):
        top, bottom = biquad(kind, float(cutoffs[min(i // STEP, len(cutoffs) - 1)]), sharp)
        made[i : i + STEP], state = signal.lfilter(top, bottom, sound[i : i + STEP], zi=state)
    return made


# Drums: struck skins and metal, each hit a little different


def rings(t, parts):
    """Struck modes: frequency, loudness, and how quickly each dies away."""
    sound = np.zeros(len(t), np.float32)
    for frequency, loud, decay in parts:
        sound += loud * np.sin(2 * np.pi * frequency * t + chance.uniform(0, 0.4)) * np.exp(-t * decay)
    return sound


def kick(hard=1.0, deep=52, seconds=0.42):
    t = clock(seconds)
    sweep = deep * t + (95 * (1 - np.exp(-t * 34)) / 34) + (240 * (1 - np.exp(-t * 190)) / 190)
    skin = np.sin(2 * np.pi * sweep) * np.exp(-t * 8.5) * np.minimum(1, t * 900)
    beater = band(noise(len(t)), 1400, 5200) * np.exp(-t * 170) * 1.1 * hard
    return fade_out(peak(np.tanh(1.7 * (skin + beater + 0.12 * rings(t, [(172, 1, 26), (291, 0.5, 34)])))), 0.05) * hard


def snare(hard=1.0, tuned=192, seconds=0.32):
    t = clock(seconds)
    bend = 1 + 0.12 * np.exp(-t * 60)
    skin = np.zeros(len(t))
    for ratio, loud, decay in [(1, 1, 21), (1.59, 0.62, 27), (2.14, 0.35, 34), (2.65, 0.25, 42), (3.6, 0.12, 50)]:
        skin += loud * np.sin(2 * np.pi * np.cumsum(tuned * ratio * bend) / RATE) * np.exp(-t * decay)
    source = noise(len(t))
    wires = (band(source, 1500, 7500) * np.exp(-t * 17) + 0.6 * high(source, 5000) * np.exp(-t * 28)) * np.minimum(1, t * 500)
    crack = band(noise(len(t)), 900, 9000) * np.exp(-t * 240)
    sound = 0.62 * skin * (0.6 + 0.4 * hard) + (0.5 + 1.7 * hard) * wires + 2.0 * hard**1.5 * crack
    return fade_out(peak(np.tanh(1.5 * sound)), 0.05) * hard


def rim(hard=1.0):
    t = clock(0.12)
    sound = rings(t, [(478, 0.7, 60), (1690, 1, 95), (2740, 0.5, 130)]) + 0.8 * band(noise(len(t)), 2000, 8000) * np.exp(-t * 260)
    return fade_out(peak(sound)) * hard


METAL = np.array([3.17, 4.42, 5.01, 6.23, 7.16, 8.83, 9.54, 11.3, 12.7, 14.1]) * 1000


def hat(hard=1.0, opened=False):
    t = clock(0.42 if opened else 0.09)
    decay = 9 if opened else 62 - 20 * hard
    metal = sum(np.sin(2 * np.pi * f * chance.uniform(0.985, 1.015) * t + chance.uniform(0, 6)) for f in METAL) / 5
    sound = (0.45 * metal + 1.3 * high(noise(len(t)), 7000)) * np.exp(-t * decay) + 0.7 * high(noise(len(t)), 4000) * np.exp(-t * 300)
    return fade_out(peak(low(sound, 9000 + 7000 * hard))) * hard


RIDE = [(f, chance.uniform(0.2, 1) * (f / 3000) ** -0.35, chance.uniform(2.2, 5.5) + f / 3500) for f in np.geomspace(420, 13000, 46) * chance.uniform(0.96, 1.04, 46)]


def ride(hard=1.0):
    t = clock(0.9)
    wash = rings(t, RIDE)
    tip = rings(t, [(3300, 1, 38), (5170, 0.8, 45), (7900, 0.6, 60)]) + 1.2 * high(noise(len(t)), 5000) * np.exp(-t * 180)
    return fade_out(peak(0.35 * wash + tip * hard), 0.2) * hard


def cymbal(seconds=2.6):
    t = clock(seconds)
    sound = 1.6 * high(noise(len(t)), 3500) * np.exp(-t * 2.6) + 0.22 * rings(t, [(f * 1.21, l, d * 0.5) for f, l, d in RIDE])
    return fade_out(peak(sound * np.minimum(1, t * 400)), 0.3)


def shaker(hard=1.0):
    t = clock(0.11)
    return fade_out(peak(band(noise(len(t)), 4500, 11000) * np.sin(np.pi * np.minimum(1, t / 0.085)) ** 2)) * hard


def conga(hard=1.0, tuned=210):
    t = clock(0.3)
    bend = np.cumsum(tuned * (1 + 0.1 * np.exp(-t * 45))) / RATE
    skin = np.sin(2 * np.pi * bend) * np.exp(-t * 15) + 0.35 * np.sin(2 * np.pi * bend * 1.63) * np.exp(-t * 30)
    return fade_out(peak(skin + 1.1 * band(noise(len(t)), 700, 4500) * np.exp(-t * 150) * hard), 0.05) * hard


# Pitched instruments


def string(frequency, seconds, bright=0.5, sustain=0.996, plucked_at=0.18):
    """A plucked string (Karplus and Strong): a burst of noise going round a loop that dulls it a little each time."""
    period = RATE / frequency - 0.5
    whole = int(period)
    part = period - whole
    burst = np.zeros(int(seconds * RATE), np.float32)
    count = whole + 1
    pluck = low(noise(count * 3), 900 + 9000 * bright)[count : count * 2]
    pluck -= pluck.mean()
    burst[:count] = pluck
    bite = max(1, int(count * plucked_at))  # plucking near the bridge takes out some overtones
    burst[bite : bite + count] -= 0.9 * pluck
    loop = np.zeros(whole + 3)
    loop[0] = 1
    # The average of two neighbours, moved by part of a sample to be in tune.
    loop[whole] -= sustain * 0.5 * (1 - part)
    loop[whole + 1] -= sustain * 0.5
    loop[whole + 2] -= sustain * 0.5 * part
    return fade_out(peak(signal.lfilter([1], loop, burst)), 0.03)


def upright(frequency, seconds, hard=1.0):
    """A double bass, plucked: the string, its round body, and the finger."""
    sound = string(frequency, seconds + 0.08, 0.1 + 0.12 * hard, 0.9965, 0.24)
    t = np.arange(len(sound)) / RATE
    body = np.sin(2 * np.pi * frequency * t * (1 + 0.004 * np.exp(-t * 9))) * np.exp(-t * 2.4) * np.minimum(1, t * 160)
    finger = band(noise(len(t)), 500, 2200) * np.exp(-t * 90)
    sound = low(0.55 * sound, 1500) + 0.75 * body + 0.35 * hard * finger
    sound *= np.clip((seconds + 0.06 - t) / 0.06, 0, 1)
    return fade_out(peak(np.tanh(1.3 * sound))) * hard


def rhodes(frequency, seconds, hard=0.7):
    """An electric piano: a tine and a tone bar, by frequency modulation. Harder playing makes it bark."""
    t = clock(seconds + 0.25)
    dull = np.clip(1.25 - frequency / 1400, 0.35, 1.2)
    bark = 1.5 * hard * dull * np.exp(-t * 3.2) + 0.22 * dull
    tone = np.sin(2 * np.pi * frequency * t + bark * np.sin(2 * np.pi * frequency * 1.0007 * t))
    tine = np.sin(2 * np.pi * frequency * 2 * t + 0.5 * np.exp(-t * 11) * hard * np.sin(2 * np.pi * frequency * 14.02 * t))
    shape = np.exp(-t * (0.75 + frequency / 700)) * np.minimum(1, t * 350) * np.clip((seconds + 0.22 - t) / 0.22, 0, 1)
    return fade_out((tone + 0.22 * tine * np.exp(-t * 5)) * shape * hard).astype(np.float32) * 0.6


TABLE = 2048
_tables = {}


def saw(turns, frequency):
    """A sawtooth with no overtones too high to hold. `turns` counts whole waves."""
    count = max(1, int(17000 / frequency))
    count = min(count, 2 ** int(np.log2(count)) * 3 // 2 if count >= 2 ** int(np.log2(count)) * 1.5 else 2 ** int(np.log2(count)))
    if count not in _tables:
        x = np.arange(TABLE + 1) / TABLE
        _tables[count] = sum(np.sin(2 * np.pi * n * x) / n for n in range(1, count + 1)).astype(np.float32) * 0.55
    place = np.mod(turns, 1) * TABLE
    whole = place.astype(np.int32)
    table = _tables[count]
    return table[whole] + (table[whole + 1] - table[whole]) * (place - whole).astype(np.float32)


def saws(frequency, seconds, voices=5, spread=0.007):
    """Several sawtooths slightly out of tune, spread from left to right."""
    t = clock(seconds)
    made = np.zeros((2, len(t)), np.float32)
    for i in range(voices):
        place = 2 * i / (voices - 1) - 1 if voices > 1 else 0
        wave = saw(frequency * (1 + spread * place * chance.uniform(0.8, 1.2)) * t + chance.random(), frequency)
        angle = (place * 0.8 + 1) * np.pi / 4
        made += np.stack([wave * np.cos(angle), wave * np.sin(angle)])
    return made / np.sqrt(voices)


def bowed(notes, seconds, swell=0.6, cutoff=1900):
    """Strings playing a chord, as an old tape keyboard would."""
    t = clock(seconds + 0.7)
    made = np.zeros((2, len(t)), np.float32)
    for note in notes:
        frequency = pitch(note)
        for side in range(2):
            for _ in range(3):
                drift = np.cumsum(1 + 0.0035 * np.sin(2 * np.pi * chance.uniform(4.6, 6) * t + chance.uniform(0, 6)) + chance.uniform(-0.004, 0.004)) / RATE
                made[side] += saw(frequency * drift + chance.random(), frequency)
    made = high(low(bell(made, 1100, 3), cutoff), 160)
    shape = np.minimum(1, t / swell) ** 1.3 * np.clip((seconds + 0.6 - t) / 0.6, 0, 1)
    return made * shape.astype(np.float32) / (3 * np.sqrt(len(notes)))


def stab(notes, seconds=0.35, start=4200, end=500, voices=5, attack=0.004):
    """A short chord whose brightness falls away: brass, or a rave stab."""
    made = sum(saws(pitch(note), seconds + 0.15, voices) for note in notes) / np.sqrt(len(notes))
    t = np.arange(made.shape[1]) / RATE
    made = moving(made, end + (start - end) * np.exp(-t * 3.2 / seconds) * np.minimum(1, (t + 0.002) / max(attack, 0.002)), 1.1)
    return fade_out(np.tanh(1.4 * made * np.minimum(1, t / attack) * np.clip((seconds + 0.1 - t) / 0.1, 0, 1))).astype(np.float32)


# Overtones, loudest first note, for instruments that hold a tune
VOICES = {
    "theremin": [1, 0.16, 0.07, 0.02],
    "melodica": [0.8, 0.5, 0.75, 0.32, 0.42, 0.16, 0.22, 0.1, 0.12, 0.06, 0.06],
    "sub": [1, 0.14, 0.06],
    "trumpet": None,  # shaped by the mute instead
}


def tune(notes, seconds, voice, glide=0.05, vibrato=0.006, attack=0.03, release=0.09, breath=0.0):
    """One instrument playing a line. `notes` are (start, length, note, loudness) with times in seconds.
    Notes that touch are joined by a slide."""
    count = round(seconds * RATE)
    t = np.arange(count) / RATE
    level = np.zeros(count, np.float32)
    height = np.full(count, np.log2(pitch(notes[0][2])))
    depth = np.zeros(count, np.float32)
    for start, length, note, loud in notes:
        a, b = int(start * RATE), min(count, int((start + length) * RATE))
        level[a:b] = loud
        height[a:] = np.log2(pitch(note))
        depth[a:b] = np.clip((t[a:b] - start - 0.18) / 0.35, 0, 1)

    def smooth(line, time, first):
        keep = np.exp(-1 / (time * RATE))
        return signal.lfilter([1 - keep], [1, -keep], line, zi=[first * keep])[0]

    height = smooth(height, glide / 2.5, height[0])
    rise, fall = smooth(level, attack / 2.5, 0.0), smooth(level, release / 2.5, 0.0)
    level = np.where(level > fall, rise, np.maximum(fall, np.minimum(rise, level)))
    level = smooth(level, 0.004, 0.0)
    depth = smooth(depth, 0.05, 0.0)
    wander = smooth(chance.standard_normal(count), 0.3, 0.0)
    frequency = 2**height * (1 + vibrato * depth * np.sin(2 * np.pi * 5.3 * t + 2 * wander) + 0.06 * vibrato * wander)
    turns = np.cumsum(frequency) / RATE
    sound = np.zeros(count, np.float32)
    parts = VOICES[voice]
    if voice == "trumpet":  # with a mute: thin below, buzzing near 1.7 and 3.4 kHz
        middle = np.median(frequency)
        parts = []
        for n in range(1, 18):
            f = n * middle
            parts.append((0.3 + 1.5 * np.exp(-(((f - 1750) / 700) ** 2)) + 0.5 * np.exp(-(((f - 3500) / 800) ** 2))) / n**0.55)
    for n, loud in enumerate(parts, 1):
        # Played louder, the upper overtones grow the most.
        sound += loud * np.sin(2 * np.pi * n * turns) * np.maximum(level, 1e-4) ** (1 + 0.12 * (n - 1))
    if breath:
        sound += breath * level * band(noise(count), 900, 5000)
    return peak(sound)


# Effects


def pan(sound, place):
    """One row to two. `place` runs from -1, left, to 1, right."""
    angle = (place + 1) * np.pi / 4
    return np.stack([sound * np.cos(angle), sound * np.sin(angle)]).astype(np.float32) * 1.19


def room(seconds, bright=5000, wait=0.012, seed=5):
    """The echo of a room, as a stereo sound to give to `reverb`. High pitches die away sooner."""
    dice = np.random.default_rng(seed)
    t = clock(seconds * 1.2)
    made = np.zeros((2, len(t)), np.float32)
    edges = [120, 350, 900, 2200, 5000, 11000]
    for bottom, top in zip(edges, edges[1:]):
        middle = np.sqrt(bottom * top)
        life = seconds * (1.05 if middle < 900 else (900 / middle) ** 0.35)
        loud = 1 if middle < bright else (bright / middle) ** 1.5
        source = dice.standard_normal((2, len(t))).astype(np.float32)
        made += loud * band(source, bottom, top, 2) * np.exp(-6.9 * t / life).astype(np.float32)
    gap = int(wait * RATE)
    made = np.concatenate([np.zeros((2, gap), np.float32), made * np.minimum(1, t / 0.006).astype(np.float32)], 1)
    return made / np.sqrt(np.sum(made**2) / 2)


def spring():
    """The boingy echo inside a guitar amplifier: a pulse whose pitches arrive at different times."""
    made = np.zeros((2, int(2.2 * RATE)), np.float32)
    for side, gap in enumerate([0.041, 0.047]):
        pulse = np.zeros(made.shape[1])
        pulse[0] = 1
        whole = np.zeros(made.shape[1])
        for echo in range(1, 26):
            for _ in range(14):
                pulse = signal.lfilter([0.62, 1], [1, 0.62], pulse)
            start = int(gap * echo * RATE)
            whole[start:] += pulse[: len(whole) - start] * 0.8**echo * (-1) ** echo
        made[side] = band(whole, 180, 3800, 2)
    return made / np.sqrt(np.sum(made**2) / 2)


def reverb(sound, echo):
    if sound.ndim == 1:
        sound = np.stack([sound, sound])
    return np.stack([signal.oaconvolve(sound[i], echo[i])[: sound.shape[1]] for i in range(2)]).astype(np.float32)


def delay(sound, seconds, again=0.5, times=8, bottom=250, top=2800, bounce=True):
    """A tape echo: each repeat is duller, and they go from side to side. Gives only the repeats."""
    if sound.ndim == 1:
        sound = np.stack([sound, sound])
    made = np.zeros_like(sound)
    repeat = sound.copy()
    gap = int(seconds * RATE)
    if bounce:
        repeat = np.stack([repeat.mean(0) * 1.2, repeat.mean(0) * 0.35])
    for _ in range(times):
        repeat = np.concatenate([np.zeros((2, gap), np.float32), repeat[:, :-gap]], 1)
        repeat = np.tanh(high(low(repeat, top, 1), bottom, 1)) * again
        made += repeat
        if bounce:
            repeat = repeat[::-1]
    return made


def chorus(sound, depth=0.0022, speed=0.6, mix=0.5):
    count = sound.shape[1]
    t = np.arange(count)
    made = np.empty_like(sound)
    for side in range(2):
        back = (0.012 + depth * np.sin(2 * np.pi * speed * t / RATE + side * np.pi / 2)) * RATE
        made[side] = np.interp(t - back, t, sound[side])
    return sound * (1 - mix / 2) + made * mix


def tremolo(sound, speed, depth=0.4, sides=False):
    wave = np.sin(2 * np.pi * speed * np.arange(sound.shape[1]) / RATE).astype(np.float32)
    if sides:
        return sound * np.stack([1 - depth / 2 + depth / 2 * wave, 1 - depth / 2 - depth / 2 * wave])
    return sound * (1 - depth / 2 + depth / 2 * wave)


def warble(sound, depth=0.0009):
    """The slow drift in speed of a worn record or tape."""
    t = np.arange(sound.shape[1])
    back = depth * RATE * (np.sin(2 * np.pi * 0.55 * t / RATE) + 0.35 * np.sin(2 * np.pi * 3.1 * t / RATE) + 1.4)
    return np.stack([np.interp(t - back, t, side) for side in sound]).astype(np.float32)


def sampled(sound, rate=26000, bits=12):
    """What an early sampler does to drums: fewer steps in time and in loudness."""
    count = sound.shape[1]
    held = (np.floor(np.arange(count) * rate / RATE) * RATE / rate).astype(np.int64)
    sound = low(sound, rate * 0.42, 4)[:, np.minimum(held, count - 1)]
    return low(np.round(sound * 2 ** (bits - 1)) / 2 ** (bits - 1), rate * 0.46, 2)


def drive(sound, much):
    return (np.tanh(sound * much) / np.tanh(much)).astype(np.float32)


def level_of(sound):
    """Loudness in LUFS (ITU-R BS.1770), leaving out the quiet parts."""
    sound = sound if sound.ndim == 2 else np.stack([sound, sound])
    # The standard's two filters, worked out again for this sample rate.
    k, q = np.tan(np.pi * 1681.97 / RATE), 0.7071752
    v, vb = 10 ** (3.99984 / 20), 10 ** (3.99984 / 20 * 0.4996668)
    a0 = 1 + k / q + k * k
    heard = signal.lfilter(np.array([v + vb * k / q + k * k, 2 * (k * k - v), v - vb * k / q + k * k]) / a0, [1, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0], sound)
    k, q = np.tan(np.pi * 38.1355 / RATE), 0.5003270
    a0 = 1 + k / q + k * k
    heard = signal.lfilter([1, -2, 1], [1, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0], heard)
    block, hop = int(0.4 * RATE), int(0.1 * RATE)
    total = np.cumsum(np.pad(np.sum(heard**2, 0, dtype=np.float64), (1, 0)))
    if len(total) <= block:
        return -0.691 + 10 * np.log10(total[-1] / (len(total) - 1) + 1e-12)
    starts = np.arange(0, len(total) - block, hop)
    power = (total[starts + block] - total[starts]) / block + 1e-12
    power = power[power > 10**-6.9309]
    if not len(power):
        return -70.0
    power = power[power > np.mean(power) / 10]
    return -0.691 + 10 * np.log10(np.mean(power))


def set_level(sound, loudness):
    return sound * np.float32(10 ** ((loudness - level_of(sound)) / 20))


def squash(sound, threshold, ratio=3.0, attack=0.012, release=0.14):
    """A compressor: turns down what is louder than the threshold, in decibels."""
    hop = 64
    count = sound.shape[1] // hop + 1
    loud = np.pad(np.max(np.abs(sound), 0), (0, count * hop - sound.shape[1])).reshape(count, hop)
    loud = 20 * np.log10(np.sqrt(np.mean(loud**2, 1)) + 1e-6)
    over = np.maximum(0, loud - threshold) * (1 - 1 / ratio)
    fast, slow = np.exp(-hop / (attack * RATE)), np.exp(-hop / (release * RATE))
    now, turned = 0.0, np.empty(count)
    for i, wanted in enumerate(over):
        keep = fast if wanted > now else slow
        now = keep * now + (1 - keep) * wanted
        turned[i] = now
    gain = np.interp(np.arange(sound.shape[1]), np.arange(count) * hop, 10 ** (-turned / 20))
    return sound * gain.astype(np.float32)


def limit(sound, most=0.89):
    """Holds down peaks, looking 3 ms ahead so that they are not clipped."""
    from scipy.ndimage import minimum_filter1d, uniform_filter1d

    gain = np.minimum(1, most / np.maximum(np.max(np.abs(sound), 0), 1e-6))
    ahead = int(0.003 * RATE)
    gain = minimum_filter1d(gain, ahead * 2 + 1)
    return (sound * uniform_filter1d(gain, ahead)).astype(np.float32)


def crackle(count, often=9):
    """A worn record: hiss, a little rumble, and ticks of dust."""
    made = np.zeros((2, count), np.float32)
    for side in range(2):
        ticks = np.zeros(count, np.float32)
        where = chance.integers(0, count, int(often * count / RATE))
        ticks[where] = chance.standard_normal(len(where)) * chance.random(len(where)) ** 3
        made[side] = 5 * band(ticks, 900, 7000) + 0.012 * high(noise(count), 2500)
    return made


# Putting a tune together


class Song:
    """Time in bars and sixteenths, and a set of named tracks to put sounds on."""

    def __init__(self, bpm, bars, swing=0.0, tail=4.0, loose=0.004):
        self.step = 60 / bpm / 4
        self.bar = self.step * 16
        self.swing = swing
        self.loose = loose
        self.count = int((bars * self.bar + tail) * RATE)
        self.tracks = {}
        self.kicks = []
        self.hits = {}

    def at(self, bar, step=0.0):
        """When a sixteenth falls. With swing, every other one is late."""
        whole = int(step)
        late = self.swing * self.step * (1 - abs((step % 2) - 1))
        return bar * self.bar + step * self.step + (late if whole % 2 or step % 1 else 0)

    def track(self, name):
        if name not in self.tracks:
            self.tracks[name] = np.zeros((2, self.count), np.float32)
        return self.tracks[name]

    def put(self, name, sound, when, loud=1.0, place=0.0, loose=None):
        loose = self.loose if loose is None else loose
        start = max(0, int((when + chance.normal(0, loose)) * RATE))
        if sound.ndim == 1:
            sound = pan(sound, place)
        end = min(self.count, start + sound.shape[1])
        if end > start:
            self.track(name)[:, start:end] += sound[:, : end - start] * np.float32(loud)

    def beat(self, name, bar, hits, kit):
        """One bar of drums. `hits` has a line of 16 for each drum: "." is a rest, 1 to 9 how hard to play."""
        for drum, line in hits.items():
            make, loud, place = kit[drum]
            for step, mark in enumerate(line.replace(" ", "")):
                if mark != ".":
                    hard = np.clip(int(mark) / 9 * chance.uniform(0.92, 1.06), 0.05, 1)
                    # Four versions of each hit are enough for no two in a row to be the same.
                    key = (name, drum, round(hard * 10), int(chance.integers(4)))
                    if key not in self.hits:
                        self.hits[key] = make(max(1, key[2]) / 10)
                    self.put(name, self.hits[key], self.at(bar, step), loud, place)
                    if drum == "kick":
                        self.kicks.append(self.at(bar, step))

    def line(self, first, text, gap=0.94):
        """Turns "0:D2:3 4:F2:2" (sixteenth, note, length, and perhaps loudness 1 to 9) into notes for `tune`."""
        notes = []
        for word in text.split():
            step, note, length, *loud = word.split(":")
            start = self.at(first, float(step))
            joined = length.endswith("_")  # slides into the next
            length = float(length.rstrip("_"))
            notes.append((start, length * self.step * (1 if joined else gap), note, int(loud[0]) / 9 if loud else 0.8))
        return notes

    def pump(self, sound, times, depth=0.5, back=0.16):
        """Ducks a track each time the kick lands, so that both are heard."""
        gain = np.ones(self.count, np.float32)
        t = clock(back * 2.5)
        dip = (1 - depth * np.exp(-t / (back / 2)) * np.minimum(1, t / 0.004)).astype(np.float32)
        for when in times:
            start = int(when * RATE)
            end = min(self.count, start + len(dip))
            if end > start:
                gain[start:end] = np.minimum(gain[start:end], dip[: end - start])
        return sound * gain
