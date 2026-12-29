#!/usr/bin/env python3
"""Tests van zoek_momenten.py met nagemaakt geluid (geen echte stream, geen spraakmodel nodig)."""
import io, json, os, sys, types, unittest
from contextlib import redirect_stdout
import numpy as np

# Het spraakfilter van faster-whisper is hier niet nodig: de test zegt zelf waar er gepraat wordt.
nep = types.ModuleType("faster_whisper"); nep_vad = types.ModuleType("faster_whisper.vad")
nep_vad.VadOptions = object; nep_vad.get_speech_timestamps = lambda *a, **k: []
sys.modules.setdefault("faster_whisper", nep); sys.modules.setdefault("faster_whisper.vad", nep_vad)
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Kliplab", "app"))
import zoek_momenten as z

SR = z.SR


def stem(seconden, toon, hard):
    """Een stemachtig geluid: grondtoon met boventonen."""
    t = np.arange(int(seconden * SR)) / SR
    return (hard * sum(np.sin(2 * np.pi * toon * k * t) / k for k in (1, 2, 3))).astype(np.float32)


def stream(stukken, minuten=10):
    """Gewoon praten (lage stem, 3 s praten en 5 s stil) met daartussen de opgegeven harde stukken."""
    x = np.zeros(minuten * 60 * SR, dtype=np.float32)
    sp = np.zeros(minuten * 60 * 10, dtype=np.float32)
    for s in range(0, minuten * 60 - 8, 8):
        x[s * SR:(s + 3) * SR] = stem(3, 140, 0.01); sp[s * 10:(s + 3) * 10] = 1
    for begin, duur, toon, hard in stukken:
        x[begin * SR:(begin + duur) * SR] = stem(duur, toon, hard); sp[begin * 10:(begin + duur) * 10] = 1
    return x, sp


def zoek(x, sp, top=10):
    z.lees_geluid = lambda pad: x
    z.spraak_masker = lambda g, n: sp[: n * 10].copy()
    uit = io.StringIO()
    oud = sys.argv
    sys.argv = ["zoek_momenten.py", "nep.m4a", "--top", str(top)]
    try:
        with redirect_stdout(uit):
            z.main()
    finally:
        sys.argv = oud
    return json.loads(uit.getvalue())


def raakt(momenten, begin, eind):
    return [g for g in momenten if g["start"] < eind and g["start"] + g["duur"] > begin]


class Momenten(unittest.TestCase):
    def test_lange_harde_reactie_met_lage_stem(self):
        # 20 seconden hard schreeuwen met een lage stem (130 Hz): geen hoge stem en geen ha-ha-ritme.
        x, sp = stream([(300, 20, 130, 0.4)])
        r = zoek(x, sp)
        hit = raakt(r["momenten"], 300, 320)
        self.assertTrue(hit, "de lange harde reactie is niet gekozen: %s" % r["momenten"])
        self.assertEqual(hit[0]["soort"], "lachen of gillen")

    def test_hoge_gil_blijft_gevonden(self):
        # Een korte hoge gil (400 Hz) naast een lange lage reactie: allebei komen aan bod.
        x, sp = stream([(120, 4, 400, 0.4), (400, 20, 130, 0.4)])
        r = zoek(x, sp)
        self.assertTrue(raakt(r["momenten"], 120, 124), "de hoge gil is weg: %s" % r["momenten"])
        self.assertTrue(raakt(r["momenten"], 400, 420), "de lange lage reactie is niet gekozen")

    def test_gewoon_praten_is_geen_reactie(self):
        x, sp = stream([])
        r = zoek(x, sp)
        self.assertFalse([g for g in r["momenten"] if g["soort"] == "lachen of gillen"])

    def test_geen_dubbele_clip_van_hetzelfde_moment(self):
        # Hoog en hard tegelijk: beide zoekers vinden het, er komt toch maar een clip van.
        x, sp = stream([(300, 20, 400, 0.4)])
        r = zoek(x, sp)
        self.assertEqual(len(raakt(r["momenten"], 290, 330)), 1)


if __name__ == "__main__":
    unittest.main()
