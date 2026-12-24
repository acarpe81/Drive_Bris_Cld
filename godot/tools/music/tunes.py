"""The game's music, written for it. Bristol gave the world trip hop, so that is what plays on a quiet patrol,
with dub and late-night jazz. The chases have drum and bass, and police-show funk."""

import numpy as np

import synth as s
from synth import Song, pitch

ROOM = s.room(1.1, 6000, 0.008)
HALL = s.room(2.8, 3200, 0.03, 6)
PLATE = s.room(1.7, 7000, 0.015, 7)
SPRING = s.spring()


def mix(song, parts, loudness, squeeze=-17):
    """Adds the tracks up. Each part is (sound, how loud in LUFS while it plays)."""
    whole = np.zeros((2, song.count), np.float32)
    for sound, loud in parts:
        whole += s.set_level(sound, loud)
    whole = s.high(whole, 28)
    # Below 110 Hz both sides are the same, which keeps the bass solid.
    middle = whole.mean(0)
    side = s.high((whole[0] - whole[1]) / 2, 110)
    whole = np.stack([middle + side, middle - side])
    whole = s.squash(whole, squeeze, 2.2, 0.02, 0.18)
    whole = s.drive(s.set_level(whole, -15), 1.25)
    return s.limit(s.set_level(whole, loudness))


def keys(song, name, bar, chord, hits, hard=0.6, strum=0.012):
    """An electric piano chord at each (sixteenth, length)."""
    for step, length in hits:
        for i, note in enumerate(chord.split()):
            sound = s.rhodes(pitch(note), length * song.step, hard * s.chance.uniform(0.85, 1.05))
            song.put(name, sound, song.at(bar, step) + i * strum, 1, -0.25 + 0.17 * i)


def bass(song, name, notes, make=s.upright, loud=1.0):
    for start, length, note, hard in notes:
        song.put(name, make(pitch(note), length, hard), start, loud, 0, 0.003)


def guitar(song, name, notes, bright=0.75):
    """A twanging electric guitar, picked near the bridge."""
    for start, length, note, hard in notes:
        sound = s.string(pitch(note), max(length, 0.5) + 0.9, bright, 0.9972, 0.11)
        song.put(name, s.bell(sound, 2600, 5) * hard, start, 1, 0.1)


def sung(song, notes, voice, **more):
    return s.tune(sorted(notes), song.count / s.RATE, voice, **more)[: song.count]


def swell(seconds, top=9000):
    """Rushing noise that rises into a new section."""
    t = s.clock(seconds)
    sound = np.stack([s.noise(len(t)), s.noise(len(t))])
    return s.fade_out(s.moving(sound, 300 + top * (t / seconds) ** 2.2, 1.6, "band") * (t / seconds) ** 1.8, 0.03).astype(np.float32)


DUSTY = {
    "kick": (lambda h: s.kick(h, 54), 1.0, 0),
    "snare": (lambda h: s.snare(h, 178), 0.85, 0.05),
    "hat": (s.hat, 0.3, 0.3),
    "open": (lambda h: s.hat(h, True), 0.26, 0.3),
    "ride": (s.ride, 0.26, -0.35),
    "rim": (s.rim, 0.5, -0.15),
    "shaker": (s.shaker, 0.24, -0.4),
    "crash": (lambda h: s.cymbal() * h, 0.4, -0.3),
}


def harbour_fog():
    """Trip hop: a worn record of a spy film, played in the rain."""
    song = Song(80, 52, swing=0.2, loose=0.006)
    chords = ["Eb3 G3 Bb3 D4", "Eb3 G3 Ab3 C4", "F3 Ab3 C4 Eb4", "F3 B3 Eb4"]
    low_line = [
        "0:C2:5:9 7:C2:1:5 8:Eb2:2:7 10:C2:3:8 14:G1:2:6",
        "0:F1:5:9 6:F1:1:5 7:Ab1:1:6 8:C2:4:8 14:Eb2:2:7",
        "0:Db2:5:9 6:Db2:1:5 10:Ab1:3:8 14:F1:2:6",
        "0:G1:6:9 8:G1:1:6 10:B1:2:7 12:D2:2:8 14:B1:2:6",
    ]
    twang = [
        "2:G4:2 4:C5:2 6:D5:2 8:Eb5:7:9",
        "2:D5:2 4:C5:2 6:Ab4:9",
        "2:F4:2 4:Ab4:2 6:C5:2 8:F5:6:9 14:Eb5:2",
        "0:D5:4 4:B4:4 8:G4:8",
    ]
    ghost = [
        "0:G4:10 10:Ab4:2_ 12:G4:4_",
        "0:C5:12 12:Bb4:4_",
        "0:Ab4:8_ 8:F5:8:9",
        "0:Eb5:6_ 6:D5:6_ 12:B4:4_",
    ]
    lead = []
    for bar in range(52):
        turn = bar % 4
        quiet = bar < 4 or 28 <= bar < 32 or bar >= 48
        keys(song, "keys", bar, chords[turn], [(0, 9), (10, 5)] if turn % 2 == 0 else [(0, 14)], 0.45 if quiet else 0.62)
        if not quiet:
            bass(song, "bass", song.line(bar, low_line[turn]))
            last = bar % 8 == 7
            song.beat("drums", bar, {
                "kick": "9......5..8....." if turn % 2 == 0 else "9.....6...83....",
                "snare": "....9..2.2..9..3" if not last else "....9..2.2.39.57",
                "hat": "7.5.7.5.7.5.74.5" if bar < 20 or bar >= 32 else "7.5.7.5.7.5.7.5.",
                "open": "..............6." if turn == 3 else "." * 16,
            }, DUSTY)
            if bar >= 20:
                song.beat("drums", bar, {"ride": "7...5.4.7...5.4."}, DUSTY)
        elif 30 <= bar < 32 or bar >= 48:
            song.beat("drums", bar, {"rim": "....7.......7..." , "kick": "8.........6....."}, DUSTY)
        if bar in (4, 20, 32):
            song.beat("drums", bar, {"crash": "7..............."}, DUSTY)
        if 2 <= bar < 4 or 12 <= bar < 20 or 32 <= bar < 40 or bar >= 48:
            guitar(song, "guitar", song.line(bar, twang[turn]))
        if 44 <= bar < 48 and turn % 2:
            guitar(song, "guitar", song.line(bar, twang[turn]))
        if 20 <= bar < 28 or 40 <= bar < 48:
            lead += song.line(bar, ghost[turn], 1)
        if 20 <= bar < 32 or bar >= 36:
            song.put("strings", s.bowed([["C5", "Eb5", "G5"], ["C5", "Eb5", "Ab5"], ["Db5", "F5", "Ab5"], ["D5", "F5", "B5"]][turn], song.bar), song.at(bar))
    lead = s.pan(sung(song, lead, "theremin", glide=0.13, vibrato=0.011, attack=0.12, release=0.3), -0.12)
    drums = s.sampled(s.squash(s.drive(song.track("drums"), 1.6), -16, 4, 0.02, 0.09), 24000)
    drums = drums + 0.16 * s.reverb(drums, ROOM)
    piano = s.warble(s.tremolo(s.chorus(song.track("keys")), 80 / 60 * 2, 0.45, True), 0.0011)
    twanging = s.tremolo(song.track("guitar"), 80 / 60 * 4, 0.55)
    twanging = twanging + 0.5 * s.reverb(twanging, SPRING) + 0.3 * s.delay(twanging, song.step * 3, 0.45, 5)
    lead = lead + 0.5 * s.reverb(lead, HALL) + 0.35 * s.delay(lead, song.step * 6, 0.4, 4)
    strings = s.warble(song.track("strings"), 0.0014)
    return mix(song, [
        (drums, -18.5),
        (s.low(song.track("bass"), 2400), -19.5),
        (s.low(piano, 3400) + 0.2 * s.reverb(piano, HALL), -23),
        (s.high(twanging, 180), -23),
        (lead, -24),
        (strings + 0.4 * s.reverb(strings, HALL), -28),
        (s.crackle(song.count), -45),
    ], -16)


def docks_dub():
    """Dub: a great deal of bass, a melodica, and an echo with a mind of its own."""
    song = Song(72, 46, swing=0.22, loose=0.004, tail=6)
    minor, fourth = "G3 Bb3 D4", "G3 C4 Eb4"
    turns = [minor, minor, fourth, minor]
    low_line = [
        "0:G1:3:9 3:G1:1:6 6:Bb1:2:8 8:D2:3:9 12:C2:2:8 14:Bb1:2:7",
        "0:G1:5:9 6:F1:2:8 8:G1:6:9",
        "0:C2:3:9 3:C2:1:6 6:Eb2:2:8 8:G2:3:9 12:F2:2:8 14:Eb2:2:7",
        "0:G1:5:9 6:F1:2:8 8:G1:5:9 14:F1:2:7",
    ]
    call = ["4:D5:2 6:G5:2 8:F5:2 10:D5:4", "4:Bb4:2 6:C5:2 8:D5:7", "4:Eb5:2 6:G5:2 8:F5:2 10:Eb5:2 12:D5:2 14:C5:2", "0:D5:8"]
    reply = ["0:G5:6 6:A5:2 8:Bb5:5 14:A5:2", "0:G5:4 4:F5:2 6:D5:7", "2:C5:2 4:Eb5:2 6:G5:5 12:F5:2 14:Eb5:2", "0:D5:3 4:C5:2 6:Bb4:2 8:G4:8"]
    lead, under = [], []
    for bar in range(46):
        turn = bar % 4
        full = 4 <= bar < 20 or 24 <= bar < 42
        gone = bar in (11, 19, 33)  # the drums drop out and leave the echo
        if bar >= 2 and not 20 <= bar < 22:
            under += song.line(bar, low_line[turn], 0.9)
        skank = [(2, 0.9), (6, 0.9), (10, 0.9), (14, 0.9)] if not 20 <= bar < 24 else [(6, 0.9)]
        for step, length in skank:
            chop = s.stab(turns[turn].split(), length * song.step, 2600, 900, 3)
            song.put("skank", s.high(chop, 260), song.at(bar, step), 1 if step % 4 == 2 else 0.8)
        if (turn == 3 and bar % 8 != 3) or bar in (0, 20, 22, 42, 44):
            song.put("thrown", s.high(s.stab(turns[turn].split(), song.step, 3000, 900, 3), 260), song.at(bar, 14 if turn == 3 else 2))
        keys(song, "bubble", bar, turns[turn].replace("3", "4"), [(3, 0.8), (7, 0.8), (11, 0.8), (15, 0.8)], 0.5, 0)
        if full and not gone:
            song.beat("drums", bar, {
                "kick": "9.......9....." + ("5." if turn % 2 else ".."),
                "snare": "........8......." if turn != 3 else "........8..3..5.",
                "rim": "...5..6.......4.",
                "hat": "6.75.6.76.75.6.7",
                "open": "." * 14 + ("6." if turn == 1 else ".."),
                "shaker": "5383538353835383",
            }, DUSTY)
        elif bar >= 2:
            song.beat("drums", bar, {"hat": "5..5..5.5..5..5.", "rim": "........8......."}, DUSTY)
        if gone or bar in (3, 23, 41, 45):
            for step in ([8, 14] if gone else [12, 14, 15]):
                song.put("thrown", s.snare(0.8, 205) * 0.8, song.at(bar, step))
        if 8 <= bar < 16:
            lead += song.line(bar, call[turn] if bar < 12 else reply[turn])
        if 28 <= bar < 36 or 38 <= bar < 42:
            lead += song.line(bar, reply[turn] if bar < 32 or bar >= 38 else call[turn])
    lead = s.pan(sung(song, lead, "melodica", glide=0.012, vibrato=0.005, attack=0.035, release=0.08, breath=0.5), 0.15)
    lead = s.low(lead, 4200)
    lead = lead + 0.55 * s.delay(lead, song.step * 3, 0.55, 7) + 0.25 * s.reverb(lead, SPRING)
    thrown = song.track("thrown")
    thrown = 0.5 * thrown + s.delay(thrown, song.step * 3, 0.72, 14, 300, 2200)
    drums = s.squash(s.drive(song.track("drums"), 1.4), -17, 3, 0.02, 0.12)
    drums = drums + 0.14 * s.reverb(drums, SPRING)
    sub = sung(song, under, "sub", glide=0.03, vibrato=0, attack=0.015, release=0.05)
    sub = s.drive(np.stack([sub, sub]), 1.5)
    skank = song.track("skank")
    return mix(song, [
        (drums, -19),
        (song.pump(sub, song.kicks, 0.35), -18.5),
        (skank + 0.25 * s.delay(skank, song.step * 3, 0.4, 4) + 0.2 * s.reverb(skank, SPRING), -23.5),
        (s.low(song.track("bubble"), 1600), -28),
        (thrown + 0.4 * s.reverb(thrown, HALL), -26),
        (lead, -22.5),
        (s.crackle(song.count, 4), -50),
    ], -16)


def park_street_rain():
    """Late-night jazz over a lazy beat: electric piano, double bass and a muted trumpet."""
    song = Song(88, 52, swing=0.3, loose=0.007)
    chords = ["F3 A3 Bb3 D4", "E3 A3 Bb3 D4", "E3 G3 A3 C4", "F3 A3 C4 E4", "F3 A3 Bb3 D4", "C#3 G3 C4 F4", "F3 A3 C4 E4", "F#3 C4 Eb4 A4"]
    low_line = [
        "0:G1:6:9 7:G1:1:5 8:Bb1:3:8 12:D2:3:7",
        "0:C2:6:9 7:C2:1:5 8:G1:3:8 12:E1:3:7",
        "0:F1:6:9 8:A1:3:8 12:C2:2:7 14:E2:2:6",
        "0:D2:6:9 7:D2:1:5 8:A1:4:8 12:F1:3:7",
        "0:G1:6:9 7:G1:1:5 8:Bb1:3:8 12:B1:3:7",
        "0:A1:6:9 8:C#2:3:8 12:G1:3:7",
        "0:D2:6:9 7:D2:1:5 8:C2:3:8 12:A1:3:7",
        "0:D2:4:9 6:C2:2:7 8:A1:3:8 12:F#1:3:7",
    ]
    horn = [
        "4:D5:3 7:F5:1 8:A5:5:9 14:G5:2", "0:E5:6 8:D5:2 10:C5:2 12:A4:4", "4:C5:2 6:E5:2 8:G5:7:9", "0:F5:3 3:E5:1 4:C5:2 6:A4:8",
        "4:Bb4:2 6:D5:2 8:F5:2 10:A5:4:9 14:G5:2", "0:F5:3 3:E5:1 4:C#5:5 10:Bb4:2 12:A4:2 14:G4:2", "0:A4:3_ 3:D5:10:7", "",
    ]
    second = [
        "2:A5:6:9 8:G5:2 10:F5:2 12:D5:4", "2:E5:2 4:G5:3 8:A5:7", "0:G5:3 3:E5:1 4:C5:6 12:D5:2 14:E5:2", "0:F5:9",
        "2:G5:2 4:A5:2 6:Bb5:6:9 12:A5:2 14:F5:2", "0:F5:4 4:G5:2 6:F5:2 8:E5:7", "0:D5:4 6:C5:2 8:A4:7", "",
    ]
    fill = ["", "10:G4:1 11:Bb4:1 12:D5:2 14:E5:2", "", "12:E5:1 13:C5:1 14:A4:2", "", "", "8:A4:2 10:C5:1 11:D5:1 12:F5:4", "4:A4:1 5:C5:1 6:Eb5:2 8:F#5:2 10:Eb5:2 12:C5:4"]
    lead = []
    for bar in range(52):
        turn = (bar - 4) % 8
        quiet = bar < 4 or bar >= 50
        shape = [(0, 6), (7, 6)] if turn % 2 == 0 else [(0, 3), (6, 8)]
        keys(song, "keys", bar, chords[turn], shape, 0.5 if quiet else 0.6, 0.016)
        for start, length, note, hard in song.line(bar, fill[turn]) if fill[turn] and not (12 <= bar < 28 and turn < 7) else []:
            song.put("keys", s.rhodes(pitch(note), length, 0.75 * hard), start, 0.9, 0.3)
        if not quiet:
            bass(song, "bass", song.line(bar, low_line[turn]))
        if not quiet and not 28 <= bar < 32:
            song.beat("drums", bar, {
                "kick": "9..4..7...8....." if turn % 2 == 0 else "9.....7..58.....",
                "snare": "....9..2....9.2." if turn != 7 else "....9..2.3.59.46",
                "hat": "6.4.6.4.6.4.6.4.",
                "shaker": "3.5.3.5.3.5.3.5.",
            }, DUSTY)
        if bar >= 12:
            song.beat("drums", bar, {"ride": "7...7.5.7...7.5." if not 28 <= bar < 32 else "6...6.4.6...6.4."}, DUSTY)
        if bar in (4, 12, 32):
            song.beat("drums", bar, {"crash": "5..............."}, DUSTY)
        if 12 <= bar < 28 or 36 <= bar < 52:
            words = (horn if bar < 20 or 36 <= bar < 44 else second)[turn]
            lead += song.line(bar, words) if words else []
    lead = s.pan(sung(song, lead, "trumpet", glide=0.02, vibrato=0.006, attack=0.025, release=0.07, breath=0.35), -0.15)
    lead = lead + 0.4 * s.reverb(lead, PLATE) + 0.2 * s.delay(lead, song.step * 4, 0.35, 3)
    drums = s.sampled(s.squash(s.drive(song.track("drums"), 1.4), -17, 3.5, 0.02, 0.1), 28000)
    drums = drums + 0.12 * s.reverb(drums, ROOM)
    piano = s.warble(s.tremolo(s.chorus(song.track("keys")), 4.4, 0.35, True), 0.0008)
    return mix(song, [
        (drums, -19.5),
        (s.low(song.track("bass"), 2600), -20),
        (s.low(piano, 4200) + 0.18 * s.reverb(piano, HALL), -21.5),
        (lead, -23.5),
        (s.crackle(song.count, 12), -44),
    ], -16)


def tight(bright, up=1.0):
    """A quicker, brighter kit for the chases. `up` plays it faster and higher, as a sampler does."""
    def faster(sound):
        count = int(len(sound) / up)
        return np.interp(np.arange(count) * up, np.arange(len(sound)), sound).astype(np.float32)

    return {
        "kick": (lambda h: faster(s.kick(h, 50, 0.32)), 1.0, 0),
        "snare": (lambda h: faster(s.snare(h, 200, 0.28)), 0.95, 0),
        "hat": (lambda h: s.hat(h), 0.3 * bright, 0.3),
        "open": (lambda h: s.hat(h, True), 0.26 * bright, 0.25),
        "ride": (lambda h: faster(s.ride(h)), 0.32 * bright, -0.3),
        "shaker": (s.shaker, 0.26 * bright, -0.45),
        "crash": (lambda h: s.cymbal() * h, 0.5, -0.2),
        "conga": (lambda h: s.conga(h, 215), 0.45, 0.45),
        "tumba": (lambda h: s.conga(h, 150), 0.5, -0.45),
    }


# A chase's tune starts with a few bars that play once, then goes round for as long as the chase lasts.
LEAD_IN = 2
OVERLAP = 4  # bars of the round played again at the end, so that echoes carry over the join


def portway_pursuit():
    """Drum and bass: chopped breaks, a double bass riff, and a growling bass under it."""
    body = 64
    song = Song(174, LEAD_IN + body + OVERLAP, swing=0.06, loose=0.002)
    kit = tight(1.0, 1.12)
    riff = [
        "0:F2:2:9 3:F2:1:7 6:Ab2:2:8 8:Bb2:1:7 10:C3:3:9 14:Eb2:2:7", "0:F2:2:9 3:F2:1:7 6:Eb2:2:8 10:C2:3:9 14:Eb2:2:7",
        "0:F2:2:9 3:F2:1:7 6:Ab2:2:8 8:Bb2:1:7 10:C3:3:9 14:Eb3:2:8", "0:Db3:3:9 4:C3:2:8 7:Ab2:2:8 10:Bb2:2:8 12:G2:3:9",
    ]
    growl = ["0:F1:14 14:Ab1:2", "0:F1:10 10:Eb1:6_", "0:Db2:12 12:C2:4", "0:Ab1:8_ 8:G1:8"]
    theme = ["0:C5:6 6:Ab4:5 12:Bb4:4", "0:C5:12 12:Eb5:4", "0:Db5:6 6:C5:5 12:Ab4:4", "0:Bb4:8 8:G4:8", "0:C5:6 6:Ab4:5 12:Bb4:4", "0:C5:8 8:F5:8:9", "0:Eb5:6 6:Db5:5 12:C5:4", "0:Bb4:6 6:C5:10"]
    chords = [["Ab3", "C4", "Eb4", "G4"], ["Ab3", "C4", "Eb4", "G4"], ["F3", "Ab3", "C4", "Eb4"], ["F3", "Ab3", "Bb3", "D4"]]
    growls, lead = [], []
    for real in range(LEAD_IN + body + OVERLAP):
        bar = (real - LEAD_IN) % body if real >= LEAD_IN else -LEAD_IN + real
        turn = bar % 4
        thin = bar < 0 or 32 <= bar < 40
        if thin:
            song.beat("break", real, {"snare": "....7..3.3..7..3" if bar != 39 else "7.7.7.7.77779999", "ride": "7.6.7.6.7.6.7.6.", "shaker": "5353535353535353"}, kit)
            if bar == -1:
                song.beat("break", real, {"snare": "........5.6.7799"}, kit)
        else:
            song.beat("break", real, {
                "kick": ["9.........8.....", "9..6......8.....", "9.........8..5..", "9.8.......8....."][turn],
                "snare": ["....9..3.3..9..3", "....9..3.3.39.3.", "....9..3.3..9..3", "....9..3.4..9.54" if bar % 8 != 7 else "....9..69..69696"][turn],
                "hat": "6.6.6.6.6.6.6.6." if bar < 16 else "." * 16,
                "ride": "." * 16 if bar < 16 else "7.5.7.5.7.5.7.5.",
                "shaker": "3535353535353535",
                "open": "..............7." if turn == 1 else "." * 16,
            }, kit)
        if bar in (0, 16, 40, 56):
            song.beat("break", real, {"crash": "8..............."}, kit)
        if 0 <= bar < 32 or bar >= 40:
            if bar < 16 or bar >= 40:
                bass(song, "riff", song.line(real, riff[turn]))
            if bar >= 16 or bar % 8 >= 6:
                growls += song.line(real, growl[turn], 1)
        if (bar >= 0 and turn == 0) or (bar % 8 == 6):
            for step in (3, 6) if turn == 0 else (10,):
                song.put("stab", s.stab(chords[turn], 0.16, 5200, 700), song.at(real, step), 1)
        if bar < 0 or 16 <= bar < 40 or bar >= 48:
            song.put("strings", s.bowed([["F5", "C6"], ["F5", "C6"], ["F5", "Db6"], ["G5", "C6"]][turn], song.bar, 0.3, 4200), song.at(real))
        if 24 <= bar < 32 or bar >= 40:
            lead += song.line(real, theme[bar % 8])
        if bar in (-2, 14, 38):
            song.put("rise", swell(song.bar * 2), song.at(real), 1)
    drums = song.track("break")
    drums = s.squash(s.drive(drums, 1.9), -15, 4, 0.008, 0.07)
    drums = s.sampled(drums, 32000) + 0.35 * s.high(drums, 5000) + 0.08 * s.reverb(drums, ROOM)
    # The growl: three saws a little apart, through a notch and a low filter that wander.
    line = sung(song, growls, "sub", glide=0.07, vibrato=0, attack=0.006, release=0.03)
    t = np.arange(song.count) / s.RATE
    level, height = np.zeros(song.count, np.float32), np.zeros(song.count)
    for start, length, note, hard in growls:
        a, b = int(start * s.RATE), int((start + length) * s.RATE)
        level[a:b] = hard
        height[a:] = np.log2(pitch(note))
    keep = np.exp(-1 / (0.02 * s.RATE))
    height[height == 0] = height[height > 0][0]
    height = s.signal.lfilter([1 - keep], [1, -keep], height, zi=[height[0] * keep])[0]
    level = s.low(level, 40, 1)
    turns = np.cumsum(2 ** (height + 1)) / s.RATE
    growl_sound = np.stack([sum(s.saw(turns * k + p, 110) for k, p in side) for side in ([(1, 0), (1.011, 0.3), (0.988, 0.6)], [(1, 0.1), (1.007, 0.8), (0.991, 0.45)])]) * level
    wave = np.sin(2 * np.pi * t / (song.bar * 2) - 1.2) * 0.5 + 0.5
    growl_sound = s.moving(s.drive(growl_sound, 1.6), 380 + 900 * (1 - wave) ** 1.5, 2.0, "notch")
    growl_sound = s.moving(growl_sound, 320 + 1900 * wave**2, 1.3)
    growl_sound = s.high(s.drive(growl_sound, 1.8), 110)
    under = np.stack([line, line])
    # The riff has its own low notes, an octave up, so give it some weight as well.
    walking = s.bell(s.drive(s.low(song.track("riff"), 3200), 1.8), 900, 3)
    stabs = song.track("stab")
    stabs = stabs + 0.55 * s.delay(stabs, song.step * 3, 0.55, 7, 300, 4000) + 0.25 * s.reverb(stabs, PLATE)
    lead = sung(song, lead, "trumpet", glide=0.02, vibrato=0.007, attack=0.02, release=0.08)
    lead = np.stack([lead, lead])
    lead = lead + 0.4 * s.delay(lead, song.step * 6, 0.4, 4) + 0.35 * s.reverb(lead, HALL)
    strings = song.track("strings")
    whole = mix(song, [
        (drums, -17),
        (song.pump(under, song.kicks, 0.5, 0.09), -20.5),
        (song.pump(growl_sound, song.kicks, 0.4, 0.09), -22.5),
        (song.pump(walking, song.kicks, 0.3, 0.08), -19.5),
        (stabs, -24.5),
        (lead, -25),
        (strings + 0.4 * s.reverb(strings, HALL), -28),
        (song.track("rise"), -27),
    ], -14, -16)
    return round_and_round(song, whole, body)


def blues_and_twos():
    """The theme of a police programme that was never made: wah-wah, congas and brass."""
    body = 48
    song = Song(126, LEAD_IN + body + OVERLAP, swing=0.1, loose=0.003)
    kit = tight(0.95)
    # Sections of eight bars: the groove, the groove with brass, up a fourth, congas alone, and back again.
    riff = [
        "0:E1:2:9 3:E1:1:7 4:E2:1:8 6:D2:1:7 7:E2:1:8 10:G1:2:8 12:A1:1:8 13:Bb1:1:7 14:B1:2:8",
        "0:E1:2:9 3:E1:1:7 4:E2:1:8 6:D2:1:7 7:E2:1:8 10:D2:1:8 11:B1:1:7 12:A1:1:8 14:G1:2:8",
    ]
    fourth = [
        "0:A1:2:9 3:A1:1:7 4:A2:1:8 6:G2:1:7 7:A2:1:8 10:C2:2:8 12:D2:1:8 13:Eb2:1:7 14:E2:2:8",
        "0:A1:2:9 3:A1:1:7 4:A2:1:8 6:G2:1:7 7:A2:1:8 10:G2:1:8 11:E2:1:7 12:D2:1:8 14:C2:2:8",
    ]
    turnround = ["0:C2:3:9 4:C2:2:8 8:C2:2:9 11:G1:2:8 14:C2:2:8", "0:B1:3:9 4:B1:2:8 8:B1:1:9 10:A1:1:8 12:F#1:2:8 14:D#2:2:8"]
    brass = [
        "0:E4:1.5:9 3:G4:1:8 6:A4:1:8 7:Bb4:1:8 8:B4:4:9 14:D5:1.5:8", "0:E5:6:9 8:D5:1:8 10:B4:1.5:8 12:A4:1:8 14:G4:1.5:8",
        "0:E4:1.5:9 3:G4:1:8 6:A4:1:8 7:Bb4:1:8 8:B4:4:9 14:D5:1.5:8", "0:G5:3:9 4:F#5:2:8 6:E5:7:9",
    ]
    funk = {"Em": ["D4", "G4", "B4"], "Am": ["C4", "G4", "E4"], "C": ["C4", "E4", "Bb4"], "B": ["D#4", "A4", "D5"]}
    horns = {"Em": ["E3", "B3", "D4", "F#4", "G4"], "Am": ["A3", "C4", "E4", "G4", "B4"], "C": ["C3", "Bb3", "E4", "G4", "D5"], "B": ["B2", "A3", "D#4", "G4", "D5"]}
    made = {}
    opened = []  # when the wah pedal is pressed, and how hard
    for real in range(LEAD_IN + body + OVERLAP):
        bar = (real - LEAD_IN) % body if real >= LEAD_IN else real - LEAD_IN
        part = bar // 8 if bar >= 0 else -1  # 0 groove, 1 brass, 2 up a fourth, 3 congas, 4 brass, 5 up and turn
        turn = bar % 2
        name = "Em"
        if part in (2, 5):
            name = "Am" if bar % 8 < 4 else "Em" if bar % 8 < 6 else ["C", "B"][turn]
        words = {"Em": riff[turn], "Am": fourth[turn], "C": turnround[0], "B": turnround[1]}[name]
        if part != -1 and not (part == 3 and bar % 8 < 4):
            for start, length, note, hard in song.line(real, words, 0.85):
                sound = s.string(pitch(note), length + 0.05, 0.42, 0.9985, 0.2)
                t = np.arange(len(sound)) / s.RATE
                sound = (0.6 * sound + 0.7 * np.sin(2 * np.pi * pitch(note) * t) * np.exp(-t * 3)) * np.clip((length - t) / 0.03, 0, 1)
                song.put("bass", s.fade_out(sound.astype(np.float32)) * hard, start)
        if part in (-1, 3):
            song.beat("drums", real, {"hat": "7363736373637363", "kick": "9...9...9...9...", "snare": "." * 16 if bar % 8 < 7 or part == 3 and bar % 8 != 7 else "....7..77.7.7799"}, kit)
        else:
            song.beat("drums", real, {
                "kick": ["9..5..7...8..5..", "9..5..7..58....."][turn],
                "snare": ["....9..3.3..9..3", "....9..3.3..9.3." if bar % 8 != 7 else "....9..3.6.69.79"][turn],
                "hat": "7363736373637.63",
                "open": "." * 13 + "7..",
            }, kit)
        song.beat("congas", real, {"conga": ["..5..7..6...77..", "..5..7..6..5..77"][turn], "tumba": ["7.........8.....", "7......5..8....."][turn], "shaker": "5363536353635363"}, kit)
        if bar in (0, 8, 16, 32, 40):
            song.beat("drums", real, {"crash": "8..............."}, kit)
        # The wah guitar: chords between dead strings.
        for step, mark in enumerate(["8.xx7x.x8.x7x.7x", "8.xx7x.x8.x7.x77"][turn]):
            if mark == ".":
                continue
            when = song.at(real, step)
            for i, note in enumerate(funk[name]):
                key = (note, mark == "x", int(s.chance.integers(3)))
                if key not in made:
                    made[key] = s.string(pitch(note), 0.05 if mark == "x" else 0.2, 0.95, 0.9 if mark == "x" else 0.992, 0.09)
                song.put("wah", made[key] * (0.35 if mark == "x" else 0.8), when + i * 0.003, 1, 0, 0)
            opened.append((when, 0.35 if mark == "x" else 1.0))
        if part in (1, 4):
            for start, length, note, hard in song.line(real, brass[bar % 4], 0.9):
                octave = note[:-1] + str(int(note[-1]) - 1)
                song.put("brass", s.stab([note, octave], length, 4600, 1300, 4, 0.018) * hard, start)
        if part in (0, 2, 5) and turn == 1:
            for step in (6, 7) if bar % 4 == 1 else (10, 14):
                song.put("brass", s.stab(horns[name], 0.12, 4800, 1500, 3, 0.012) * 0.8, song.at(real, step))
        if bar == -1 or bar % 16 == 15:
            long = s.stab(horns["B" if part == 5 else "Em"], song.bar * 0.95, 3000, 3000, 3, 0.02)
            t = np.arange(long.shape[1]) / s.RATE
            song.put("brass", long * np.clip(0.25 + t / song.bar, 0, 1).astype(np.float32) * 1.1, song.at(real))
        if part in (2, 3, 5):
            high = {"Em": ["E5", "B5"], "Am": ["E5", "C6"], "C": ["E5", "C6"], "B": ["D#5", "B5"]}[name]
            song.put("strings", s.bowed(high, song.bar, 0.25, 4200), song.at(real))
    # The pedal opens on each chord and closes after it.
    count = song.count // s.STEP + 1
    pedal = np.zeros(count)
    t = np.arange(count) * s.STEP / s.RATE
    for when, hard in opened:
        a = int(when * s.RATE / s.STEP)
        shape = hard * np.minimum(1, (t[: min(300, count - a)] + 0.002) / 0.028) * np.exp(-t[: min(300, count - a)] / 0.11)
        pedal[a : a + len(shape)] = np.maximum(pedal[a : a + len(shape)], shape)
    guitar_sound = s.drive(song.track("wah"), 1.5)
    guitar_sound = s.moving(guitar_sound, 480 + 1900 * pedal, 3.2, "band") + 0.12 * guitar_sound
    guitar_sound = s.pan(s.drive(guitar_sound, 1.5).mean(0), -0.35)
    drums = s.squash(s.drive(song.track("drums"), 1.7), -16, 4, 0.012, 0.09)
    drums = s.sampled(drums, 32000) + 0.3 * s.high(drums, 6000) + 0.12 * s.reverb(drums, ROOM)
    horn_section = song.track("brass")
    congas, strings = song.track("congas"), song.track("strings")
    whole = mix(song, [
        (drums, -17.5),
        (song.pump(s.drive(s.low(song.track("bass"), 2800), 1.7), song.kicks, 0.3, 0.1), -18.5),
        (guitar_sound + 0.1 * s.reverb(guitar_sound, ROOM), -23),
        (congas + 0.2 * s.reverb(congas, ROOM), -25.5),
        (s.high(horn_section, 150) + 0.3 * s.reverb(horn_section, PLATE), -21.5),
        (strings + 0.4 * s.reverb(strings, HALL), -27),
    ], -14, -16)
    return round_and_round(song, whole, body)


def round_and_round(song, whole, body):
    """Cuts a chase's tune so that its end runs straight on into the bar it goes back to. The bars after
    the round are the round's first ones again, so the join is made where the echoes are the same on both sides."""
    back = song.at(LEAD_IN + OVERLAP - 1)
    a, b = int(back * s.RATE), int((back + body * song.bar) * s.RATE)
    fade = int(0.012 * s.RATE)
    mixed = np.linspace(0, 1, fade, dtype=np.float32)
    whole = whole[:, :b].copy()
    whole[:, b - fade :] = whole[:, b - fade :] * (1 - mixed) + whole[:, a - fade : a] * mixed
    return whole, a / s.RATE


def arrested():
    """A few seconds of triumph."""
    song = Song(120, 1, loose=0.001, tail=2.6)
    kit = tight(0.9)
    song.beat("drums", 0, {"snare": "6.77..9.........", "kick": "9.....9.........", "crash": "......9........."}, kit)
    for step, length, chord in [(0, 0.13, ["Bb3", "D4", "F4", "A4"]), (3, 0.13, ["C4", "E4", "G4", "Bb4"]), (6, 1.5, ["F3", "C4", "E4", "G4", "A4", "D5"])]:
        song.put("brass", s.stab(chord, length, 4600, 900 if length > 1 else 1600, 4, 0.012), song.at(0, step))
    keys(song, "keys", 0, "A3 D4 G4 C5 E5", [(6, 14)], 0.8, 0.03)
    bass(song, "bass", song.line(0, "0:Bb1:2:9 3:C2:2:9 6:F1:14:9"))
    brass, piano = song.track("brass"), s.chorus(song.track("keys"))
    return s.fade_out(mix(song, [
        (s.drive(song.track("drums"), 1.5), -18), (brass + 0.35 * s.reverb(brass, PLATE), -18),
        (piano + 0.2 * s.reverb(piano, HALL), -22), (song.track("bass"), -19),
    ], -15), 0.6)


def escaped():
    """A few seconds of having to explain this to the sergeant."""
    song = Song(84, 1, loose=0.003, tail=3.0)
    bass(song, "bass", song.line(0, "0:F2:2.6:9 3:E2:2.6:8 6:Eb2:2.6:8 9:D2:9:9"))
    keys(song, "keys", 0, "F3 B3 E4 Ab4", [(9, 13)], 0.7, 0.05)
    guitar(song, "guitar", song.line(0, "9:D3:9:9"))
    song.beat("drums", 0, {"rim": "7..7..7.........", "kick": ".........9......", "ride": ".........7......"}, DUSTY)
    plucked = s.tremolo(song.track("guitar"), 5.6, 0.6)
    piano = s.tremolo(s.chorus(song.track("keys")), 5.6, 0.5, True)
    return s.fade_out(mix(song, [
        (song.track("bass"), -18), (piano + 0.3 * s.reverb(piano, HALL), -21),
        (plucked + 0.6 * s.reverb(plucked, SPRING), -22), (song.track("drums"), -22),
    ], -17), 0.8)
