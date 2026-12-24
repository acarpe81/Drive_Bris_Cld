"""Turns English into the sounds of a Bristol voice, written the way Kokoro reads them.

espeak-ng knows a southern English accent and an American one, but not a West Country one. The biggest difference
is that Bristol sounds the r in "park" and "harbour", as America does, so the r's are found in the American
version and put into the southern one, which has the right vowels."""

import difflib
import re

# Names that are not said as they are written, or that espeak gets wrong.
SAID = {
    "Berkeley": "Barkley", "Canynge": "Canning", "Tyndalls": "Tindles", "Tyndall": "Tindle", "Vyvyan": "Vivian",
    "Cotham": "Cottum", "Rownham": "Rounum", "Durdham": "Durdum", "Sydenham": "Sidnum", "Gaol": "Jail",
    "Dighton": "Dyton", "Wolseley": "Woolsley", "Hopechapel": "Hope Chapel", "Whiteladies": "White Ladies",
    "Clanage": "Clannidge", "Cliftonwood": "Clifton Wood", "Ivywell": "Ivy Well", "Harbourway": "Harbour Way",
    "Mead": "Meed", "Sion": "Syon", "Prewett": "Prooit", "Clevedon": "Cleevdon", "Luccombe": "Luckum",
    "Belvoir": "Beaver", "Worrall": "Worrel", "Iddesleigh": "Idzly", "ANPR": "A N P R", "CCTV": "C C T V", "MOT": "M O T",
}
CONSONANTS = set("bdfhjklmnprstvwzðŋɡɹɾʃʒθxʔ")
# What espeak writes, and what Kokoro was taught.
SPELLINGS = [("tʃ", "ʧ"), ("dʒ", "ʤ"), ("eɪ", "A"), ("aɪ", "I"), ("aʊ", "W"), ("ɔɪ", "Y"), ("əʊ", "Q"), ("oʊ", "Q"),
             ("eə", "ɛː"), ("iə", "ɪə"), ("ɐ", "ə"), ("ɾ", "t"), ("r", "ɹ"),
             ("sˈAnt ", "sənt "), ("ˈɒlmə", "ˈalmə"), ("sˈɪɒn", "sˈIən"), ("ˈɛlʤɪn", "ˈɛlɡɪn")]
STRESS = "ˈˌ"


def _skeleton(sounds):
    """The consonants and the gaps between words, which the two accents share, and where each is."""
    return [(i, "t" if c == "ɾ" else c) for i, c in enumerate(sounds) if c in CONSONANTS or c == " "]


def _sound_the_r(southern, american):
    """Puts the r's that only the American version has into the southern one."""
    american = re.sub("ɚɹ?", "əɹ", american)
    ours, theirs = _skeleton(southern), _skeleton(american)
    match = difflib.SequenceMatcher(None, [c for _, c in ours], [c for _, c in theirs], autojunk=False)
    places = []
    for kind, a1, _, b1, b2 in match.get_opcodes():
        if kind == "insert" and any(c == "ɹ" for _, c in theirs[b1:b2]):
            # It goes after the vowel that follows the last shared consonant.
            start = ours[a1 - 1][0] + 1 if a1 else 0
            end = ours[a1][0] if a1 < len(ours) else len(southern)
            vowel = re.match(rf"[{STRESS}]?[^{STRESS}.,?!;:]*", southern[start:end])
            places.append(start + vowel.end())
    for place in reversed(places):
        southern = southern[:place] + "ɹ" + southern[place:]
    return re.sub(r"ɜː(?!ɹ)", "ɜːɹ", southern)


def bristol(text, phonemize, broad=False):
    """`phonemize` takes a text and an espeak voice. A broad accent also drops some t's and g's, and has the
    "Bristol l", which turns "area" into "areal"."""
    for name, said in SAID.items():
        text = re.sub(rf"\b{name}\b", said, text)
    text = re.sub(r"\bSt\.? (?=[A-Z])", "Saint ", text)
    sounds = _sound_the_r(phonemize(text, "en-gb"), phonemize(text, "en-us"))
    if broad:
        sounds = re.sub(r"ɪŋ\b", "ɪn", sounds)
        sounds = re.sub(r"(?<=[aɛɪɒʊʌ])t(?=[\s.,?!]|$)", "ʔ", sounds)
        if re.search(r"\b(area|Victoria|idea)\b", text):
            sounds = re.sub(r"(ɹi|diː?)əɹ?(?=[\s.,?!]|$)", r"\1əl", sounds)
    for old, new in SPELLINGS:
        sounds = sounds.replace(old, new)
    return sounds
