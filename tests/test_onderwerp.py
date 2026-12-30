"""Tests van onderwerp.py: herkent Kliplab waar een onderwerp begint en waar het klaar is?  python tests/test_onderwerp.py"""
import os
import random
import sys
import unittest

HIER = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HIER, "..", "Kliplab", "app"))
import onderwerp as ow  # noqa: E402

with open(os.path.join(HIER, "gesprekken.txt"), encoding="utf-8") as f:
    STUKKEN = [[r.strip() for r in s.strip().split("\n") if r.strip() and not r.startswith("#")] for s in f.read().split("---")]


def met_tijd(regels, stil):
    uit, t = [], 0.0
    for r, g in zip(regels, stil):
        t += g
        d = 0.3 * len(r.split())
        uit.append((r, t, t + d))
        t += d
    return uit


class Onderwerp(unittest.TestCase):
    def setUp(self):
        self.k = ow.laad()

    def test_woordkennis(self):
        w = lambda t: self.k.zin(t)[0]                                              # noqa: E731
        self.assertEqual(self.k.lijkt(w("stoel"), w("stoelen")), 1.0)
        self.assertGreater(self.k.lijkt(w("pizza"), w("pasta")), self.k.lijkt(w("pizza"), w("helikopter")) + 0.2)
        self.assertGreater(self.k.lijkt(w("wapen"), w("munitie")), self.k.lijkt(w("wapen"), w("keuken")) + 0.2)

    def test_begin_en_einde_van_het_onderwerp(self):
        """Drie gesprekken achter elkaar: waar loopt het middelste van tot? Hoogstens een zin ernaast telt als goed."""
        r = random.Random(11)
        begin = eind = 0
        for _ in range(150):
            q = r.sample(STUKKEN, 3)
            a, b = len(q[0]), len(q[0]) + len(q[1]) - 1
            stil = [r.choice([.4, .8, 1.5, 2.5]) if i in (a, b + 1) else r.choice([.2, .3, .4, .6, 1.2, 2]) for i in range(sum(map(len, q)))]
            kern = a + len(q[1]) // 2
            s, e = ow.stuk(ow.grenzen(self.k, met_tijd(q[0] + q[1] + q[2], stil)), kern, kern)
            begin += abs(s - a) <= 1
            eind += abs(e - b) <= 1
        print("   onderwerp: begin %d%% en eind %d%% goed (hoogstens een zin ernaast)" % (begin / 1.5, eind / 1.5))
        self.assertGreater(begin, 95)
        self.assertGreater(eind, 115)

    def test_conclusie_en_waarover(self):
        self.assertTrue(ow.is_slot("Dus nu moeten wij twaalf stoelen kopen."))
        self.assertFalse(ow.is_slot("Waar is de hond?"))
        z = met_tijd(["De hond heeft de pizza op.", "De hele pizza?", "Ja, die hond is te dik."], [0, .3, .3])
        self.assertEqual(sorted(ow.woorden_over(self.k, z)), ["hond", "pizza"])

    def test_zonder_bestand_werkt_het_zoals_vroeger(self):
        self.assertIsNone(ow.laad(os.path.join(HIER, "bestaat-niet.npz")))


if __name__ == "__main__":
    unittest.main()
