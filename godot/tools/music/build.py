"""Makes the music in godot/music: python3 godot/tools/music/build.py [names]
Needs numpy, scipy, and ffmpeg with libvorbis."""

import json
import multiprocessing
import pathlib
import subprocess
import sys
import zlib

import numpy as np

import synth
import tunes

FOLDER = pathlib.Path(__file__).resolve().parents[2] / "music"
TUNES = ["harbour_fog", "docks_dub", "park_street_rain", "portway_pursuit", "blues_and_twos", "arrested", "escaped"]


def make(name):
    """Saves one tune. Gives where it goes back to, in seconds, or None if it plays once."""
    synth.chance = np.random.default_rng(zlib.crc32(name.encode()))  # the same every time
    made = getattr(tunes, name)()
    made, back = made if isinstance(made, tuple) else (made, None)
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(synth.RATE), "-ac", "2", "-i", "-",
         "-c:a", "libvorbis", "-q:a", "5", "-bitexact", "-map_metadata", "-1", str(FOLDER / f"{name}.ogg")],
        input=made.T.astype("<f4").tobytes(), check=True)
    print(f"{name}: {made.shape[1] / synth.RATE:.1f} s, {synth.level_of(made):.1f} LUFS, highest {np.abs(made).max():.2f}", flush=True)
    return back


def main():
    FOLDER.mkdir(exist_ok=True)
    book = FOLDER / "loops.json"
    loops = json.loads(book.read_text()) if book.exists() else {}
    names = sys.argv[1:] or TUNES
    with multiprocessing.Pool(4) as pool:
        for name, back in zip(names, pool.imap(make, names)):
            if back is not None:
                loops[name] = round(back, 5)
    book.write_text(json.dumps(loops, indent="\t") + "\n")


if __name__ == "__main__":
    main()
