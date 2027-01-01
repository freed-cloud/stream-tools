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


def zoek(x, sp, top=10, extra=()):
    z.lees_geluid = lambda pad: x
    z.spraak_masker = lambda g, n: sp[: n * 10].copy()
    uit = io.StringIO()
    oud = sys.argv
    sys.argv = ["zoek_momenten.py", "nep.m4a", "--top", str(top)] + list(extra)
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

    def test_geroepen_moment_gaat_voor(self):
        # Vier even harde reacties, plek voor een. In de laatste wordt "NEE! WAT?!" geroepen: die wint, en alleen dan.
        x, sp = stream([(100, 6, 400, 0.5), (240, 6, 400, 0.45), (380, 6, 400, 0.42), (500, 6, 400, 0.4)])
        gewoon = zoek(x, sp, top=1)["momenten"]
        self.assertFalse(raakt(gewoon, 500, 506))
        gehoord = []

        def hoor(stuk):
            gehoord.append(len(stuk) / SR)
            van = int(np.argmax(np.abs(stuk) > 0.5)) / SR
            piek = float(np.abs(stuk).max())
            if abs(piek - self.piek(x, 500)) < 1e-6:
                return [("NEE!", van + 1.0, 0.9), (" wat?!", van + 2.0, 0.9), (" help", van + 3.0, 0.9)]
            return [("lekker", van + 1.0, 0.9)]
        oud, z._whisper = z._whisper, lambda taal: hoor
        try:
            r = zoek(x, sp, top=1, extra=["--luister"])
        finally:
            z._whisper = oud
        self.assertTrue(raakt(r["momenten"], 500, 506), r["momenten"])
        self.assertEqual(r["momenten"][0]["uitroepen"], ["nee", "wat", "help"])
        self.assertTrue(r["geluisterd"] >= 4 and max(gehoord) <= 30.01)

    @staticmethod
    def piek(x, s):
        return float(np.abs(x[(s - 3) * SR:(s + 11) * SR]).max())

    def test_luisteren_lukt_niet_dan_zoals_eerst(self):
        x, sp = stream([(120, 4, 400, 0.4), (400, 20, 130, 0.4)])

        def kapot(taal):
            raise RuntimeError("model niet te downloaden")
        oud, z._whisper = z._whisper, kapot
        try:
            r = zoek(x, sp, extra=["--luister"])
        finally:
            z._whisper = oud
        self.assertEqual(r["momenten"], zoek(x, sp)["momenten"])
        self.assertIn("niet te downloaden", r["luister_fout"])

    def test_stopt_als_de_tijd_op_is(self):
        klok = iter([0, 1, 2, 99, 100, 101])
        m = {"a": [{"moment_begin": 5.0 * i, "moment_eind": 5.0 * i + 2} for i in range(5)]}
        n = z.luister_naar(m, np.zeros(60 * SR, np.float32), lambda t: True, lambda s: [], 10, lambda: next(klok))
        self.assertEqual((n, "roep" in m["a"][1], "roep" in m["a"][2]), (2, True, False))


class Uitroepen(unittest.TestCase):
    def test_zacht_of_onzeker_telt_niet(self):
        k = z._roep_kracht()
        self.assertEqual(k([("nee,", 1, 0.9), ("wat", 2, 0.9)], lambda t: False)[0], 0)      # gewoon gesprek
        self.assertEqual(k([("NEE!", 1, 0.3)], lambda t: True)[0], 0)                         # onzeker verstaan
        self.assertGreater(k([("Neeeeeee!", 1, 0.9)], lambda t: True)[0], 0.3)

    def test_vastgelopen_whisper_telt_niet_mee(self):
        k = z._roep_kracht()
        kracht, woorden = k([("Ja.", i / 5, 0.9) for i in range(90)], lambda t: True)
        self.assertLess(kracht, 0.7)
        self.assertEqual(woorden, ["ja"])


if __name__ == "__main__":
    unittest.main()
