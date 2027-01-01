"""Makes the police radio's voices in godot/radio:
    python3 godot/tools/radio/build.py path/to/models [words | --new]
With --new, only lines that are not in godot/radio yet are spoken, and the others are kept as they are.
With some words, only the lines that have them are spoken, into the models folder, to try them out.

The voices are Kokoro's (github.com/hexgrad/kokoro, Apache 2.0). Nobody was recorded, and no real force's radio
was used. The folder has to hold kokoro-v1.0.onnx and voices-v1.0.bin, from the "model-files-v1.0" release of
github.com/thewh1teagle/kokoro-onnx. Lines that have been spoken are kept there, so that only new ones take time.
Needs kokoro-onnx, numpy, scipy, and ffmpeg with libspeex and libvorbis."""

import hashlib
import json
import math
import multiprocessing
import pathlib
import subprocess
import sys
import zlib

import numpy as np
import scipy.signal

import accent
import lines

GODOT = pathlib.Path(__file__).resolve().parents[2]
FOLDER = GODOT / "radio"
RATE = 22050  # of the finished clips
LINE = 8000  # what a police radio carries
LOUDNESS = 0.13  # root mean square of the parts with speech in them

speaker = None


def street_names():
    """The streets a car can drive along, and how many metres of each there are."""
    lengths = {}
    for road in json.loads((GODOT / "assets/street.json").read_text())["roads"]:
        if road["name"] and road["cars"] != "none" and road["class"] != "service":
            points = road["points"]
            lengths[road["name"]] = lengths.get(road["name"], 0) + sum(math.dist(a[:2], b[:2]) for a, b in zip(points, points[1:]))
    return lengths


def talks_of(story):
    return [story["who"], *story["more"], story["caught"], story["escaped"]]


def talks_of_case(case):
    return [case["call"], case["aboard"], case["there"]]


def everything():
    """All that is ever said, as {(who, words)}, and the streets as {who: {street: words}}."""
    said = [line for talk in lines.CHATTER for line in talk]
    said += [line for talks in lines.EVENTS.values() for talk in talks for line in talk]
    told = [line for story in lines.STORIES for talk in talks_of(story) for line in talk]
    told += [line for case in lines.CASES for talk in talks_of_case(case) for line in talk]
    too_long = [words for _, words in told if len(words) > lines.LONGEST]
    assert not too_long, too_long
    said += told
    streets = {who: {} for who in lines.SPOTTED}
    for name, length in sorted(street_names().items()):
        for who, ways in lines.SPOTTED.items():
            if length >= lines.SHORTEST[who]:
                way = ways[zlib.crc32(name.encode()) % len(ways)]
                streets[who][name] = way.format(name.replace("Saint ", "St "))
                said.append((who, streets[who][name]))
    return list(dict.fromkeys(said)), streets


def start_speaker(models):
    global speaker
    import kokoro_onnx
    import onnxruntime
    options = onnxruntime.SessionOptions()
    options.intra_op_num_threads = 1  # several speak at once instead
    session = onnxruntime.InferenceSession(str(models / "kokoro-v1.0.onnx"), options, providers=["CPUExecutionProvider"])
    speaker = kokoro_onnx.Kokoro.from_session(session, str(models / "voices-v1.0.bin")), models


def speak(line):
    """Says one line in a clean voice, or finds it from last time. Gives the sound, 24,000 samples a second."""
    kokoro, models = speaker
    who, words = line
    person = lines.PEOPLE[who]
    sounds = accent.bristol(words, kokoro.tokenizer.phonemize, person["broad"])
    key = hashlib.sha1(json.dumps([sounds, person["voice"], person["speed"], person["pitch"]]).encode()).hexdigest()
    kept = models / "spoken" / f"{key}.npy"
    if not kept.exists():
        voice = sum(share * kokoro.get_voice_style(name) for name, share in person["voice"].items())
        sound, _ = kokoro.create(sounds, voice=voice, speed=person["speed"] / person["pitch"], is_phonemes=True)
        sound = scipy.signal.resample_poly(np.squeeze(sound), 100, round(100 * person["pitch"]))
        kept.parent.mkdir(exist_ok=True)
        np.save(kept, sound.astype(np.float32))
    return np.load(kept)


def ffmpeg(sound, rate, *options):
    return subprocess.run(["ffmpeg", "-v", "error", "-f", "f32le", "-ar", str(rate), "-ac", "1", "-i", "-", *options, "-"],
                          input=sound.astype("<f4").tobytes(), stdout=subprocess.PIPE, check=True).stdout


def level(sound):
    """Brings the speech to one loudness, evening out loud and quiet words as a radio does."""
    power = scipy.signal.fftconvolve(sound**2, np.hanning(int(0.12 * RATE)) / (0.06 * RATE), mode="same")
    loud = np.sqrt(np.maximum(power, 1e-9))
    talking = loud > 0.15 * loud.max()
    sound = sound * (np.maximum(loud, 0.15 * loud.max()) / np.sqrt(np.mean(loud[talking] ** 2))) ** -0.5
    return sound * LOUDNESS / np.sqrt(np.mean(sound[talking] ** 2))


def rotor(length):
    """A helicopter heard from inside: a rush of air that beats as each blade goes by."""
    t = np.arange(length) / LINE
    rush = np.random.default_rng(99).normal(size=length)  # the same every time
    return scipy.signal.lfilter([1], [1, -0.7], rush) * (0.35 + np.maximum(0, np.sin(math.tau * 21 * t)) ** 3)


def over_the_air(sound, in_helicopter=False):
    """What is left of a voice after a police radio: a narrow band, squeezed by a speech codec and played by a small
    speaker. The real one (TETRA) uses a codec of the same family as Speex, at about the same rate."""
    sound = scipy.signal.resample_poly(np.pad(sound, 1200), 1, 3)
    sound = scipy.signal.sosfilt(scipy.signal.butter(3, [280, 3300], "bandpass", fs=LINE, output="sos"), sound)
    sound *= 0.5 / np.abs(sound).max()
    if in_helicopter:
        behind = rotor(len(sound))
        sound = sound + behind * 0.012 / np.sqrt(np.mean(behind**2))
    coded = ffmpeg(sound, LINE, "-c:a", "libspeex", "-b:a", "5950", "-f", "ogg")
    plain = subprocess.run(["ffmpeg", "-v", "error", "-i", "-", "-f", "f32le", "-ar", str(RATE), "-ac", "1", "-"],
                           input=coded, stdout=subprocess.PIPE, check=True).stdout
    sound = np.frombuffer(plain, "<f4").astype(float)
    peak = scipy.signal.iirpeak(1900, 1.1, fs=RATE)  # a small speaker is loudest here
    sound = sound + 0.7 * scipy.signal.lfilter(*peak, sound)
    sound = level(scipy.signal.sosfilt(scipy.signal.butter(4, 3500, fs=RATE, output="sos"), sound))
    sound = np.tanh(sound * 1.6) / 1.6
    heard = np.flatnonzero(np.abs(sound) > 0.015)
    sound = sound[max(0, heard[0] - 400):heard[-1] + 900]
    edge = np.minimum(1, np.arange(len(sound)) / 200)
    return sound * edge * edge[::-1]


def make(line):
    sound = over_the_air(speak(line), lines.PEOPLE[line[0]].get("rotor", False))
    return ffmpeg(sound, RATE, "-c:a", "libvorbis", "-q:a", "3", "-bitexact", "-map_metadata", "-1", "-f", "ogg"), len(sound) / RATE


def tones(*parts):
    """The radio's own beeps, as (hertz, seconds). Zero hertz is a gap."""
    made = []
    for pitch, seconds in parts:
        t = np.arange(int(seconds * RATE)) / RATE
        edge = np.minimum(1, np.minimum(t, t[::-1]) / 0.004)
        made.append(0.16 * edge * np.sin(math.tau * pitch * t))
    sound = np.concatenate(made)
    return ffmpeg(sound, RATE, "-c:a", "libvorbis", "-q:a", "3", "-bitexact", "-map_metadata", "-1", "-f", "ogg"), len(sound) / RATE


def kept_clips():
    """The clips there are already, as {(who, words): (data, seconds)}."""
    book = json.loads((FOLDER / "radio.json").read_text())
    bank = (FOLDER / "voices.bin").read_bytes()
    return {(who, words): (bank[at:at + size], seconds) for who, words, at, size, seconds in book["clips"] if who}


def main():
    models = pathlib.Path(sys.argv[1]).resolve()
    said, streets = everything()
    wanted = " ".join(sys.argv[2:])
    before = {}
    if wanted == "--new":
        wanted = ""
        before = kept_clips()
    to_say = [line for line in said if line not in before]
    if wanted:
        said = to_say = [line for line in said if wanted in line[1]]
    with multiprocessing.Pool(4, start_speaker, [models]) as pool:
        clips = []
        for i, clip in enumerate(pool.imap(make, to_say, chunksize=4)):
            clips.append(clip)
            if i % 50 == 49:
                print(f"{i + 1} of {len(to_say)}", flush=True)
    if wanted:
        for (who, words), (data, seconds) in zip(said, clips):
            name = "".join(c for c in words if c.isalnum() or c == " ")[:60]
            (models / f"{who} {name}.ogg").write_bytes(data)
            print(f"{seconds:.1f} s  {who}: {words}")
        return
    spoken = before | dict(zip(to_say, clips))
    clips = [spoken[line] for line in said]
    # All the clips go into one file, one after another. The book says where each is and what is said in it.
    said += [("", "open"), ("", "close")]
    clips += [tones((1050, 0.05), (0, 0.02), (1400, 0.05)), tones((900, 0.06))]
    book = {"names": {who: person["name"] for who, person in lines.PEOPLE.items()}, "clips": [], "streets": {}}
    number = {line: i for i, line in enumerate(said)}
    bank = bytearray()
    for (who, words), (data, seconds) in zip(said, clips):
        book["clips"].append([who, words, len(bank), len(data), round(seconds, 2)])
        bank += data
    book["chatter"] = [[number[line] for line in talk] for talk in lines.CHATTER]
    book["events"] = {name: [[number[line] for line in talk] for talk in talks] for name, talks in lines.EVENTS.items()}
    book["stories"] = [{"who": [number[line] for line in story["who"]],
                        "more": [[number[line] for line in talk] for talk in story["more"]],
                        "caught": [number[line] for line in story["caught"]],
                        "escaped": [number[line] for line in story["escaped"]]} for story in lines.STORIES]
    book["cases"] = [{**case, **{part: [number[line] for line in case[part]] for part in ("call", "aboard", "there")}} for case in lines.CASES]
    book["streets"] = {who: {name: number[who, words] for name, words in named.items()} for who, named in streets.items()}
    book["open"], book["close"] = number["", "open"], number["", "close"]
    FOLDER.mkdir(exist_ok=True)
    (FOLDER / "voices.bin").write_bytes(bank)
    (FOLDER / "radio.json").write_text(json.dumps(book, ensure_ascii=False, separators=(",", ":")) + "\n")
    print(f"{len(clips)} clips, {sum(seconds for _, seconds in clips) / 60:.1f} minutes, {len(bank) / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
