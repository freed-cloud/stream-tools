"""Tests voor Kliplab/app/beeld.py (kijken wat er op de webcam gebeurt).

Gebruik:  python tests/test_beeld.py
Alleen het rekenwerk, met nagemaakte gezichten: geen echte beelden en geen gezichtsherkenner nodig (wel numpy).
Een gezicht is hier (midden x, midden y, breedte, hoogte), 5 beeldjes per seconde, webcam 640 breed.
"""
import importlib.util
import json
import os
import subprocess
import sys
import unittest

HIER = os.path.dirname(os.path.abspath(__file__))
PAD = os.path.join(os.path.dirname(HIER), "Kliplab", "app", "beeld.py")
spec = importlib.util.spec_from_file_location("beeld", PAD)
beeld = importlib.util.module_from_spec(spec)
spec.loader.exec_module(beeld)
import numpy as np  # noqa: E402

LINKS, RECHTS = (180, 150, 90, 110), (440, 150, 85, 105)


def stil(n):
    return [[LINKS, RECHTS] for _ in range(n)], [1.0] * n


def zoen(n=100, van=50):
    """Naar elkaar toe leunen (5 beeldjes), 8 beeldjes tegen elkaar (de herkenner ziet er nog maar een), en terug."""
    gez, bew = stil(n)
    for i in range(5):
        x = RECHTS[0] - 38 * (i + 1)
        gez[van + i] = [LINKS, (x, 150, 85, 105)]
        gez[van + 13 + i] = [LINKS, (RECHTS[0] - 38 * (5 - i), 150, 85, 105)]
    for i in range(8):
        gez[van + 5 + i] = [LINKS]
    return gez, bew


class Samen(unittest.TestCase):
    def test_twee_mensen_die_gewoon_zitten(self):
        self.assertEqual(beeld.zoek_momenten(*stil(100)), [])

    def test_naar_elkaar_toe_ook_als_een_gezicht_verdwijnt(self):
        m = beeld.zoek_momenten(*zoen())
        self.assertEqual([x["soort"] for x in m], ["samen"])
        self.assertLessEqual(m[0]["van"], 55)
        self.assertGreaterEqual(m[0]["tot"], 60)

    def test_iemand_loopt_weg_is_niet_samen(self):
        gez, bew = stil(100)
        for i in range(50, 100):
            gez[i] = [LINKS]
        self.assertEqual(beeld.zoek_momenten(gez, bew), [])

    def test_altijd_dicht_bij_elkaar_is_geen_moment(self):
        gez = [[LINKS, (285, 150, 85, 105)] for _ in range(100)]
        self.assertEqual(beeld.zoek_momenten(gez, [1.0] * 100), [])

    def test_beide_hoofden_passen_in_de_uitsnede(self):
        gez, _ = stil(10)
        r = beeld.richting(gez, "samen")
        links, rechts = (r["x"] - r["breedte"] / 2) * 640, (r["x"] + r["breedte"] / 2) * 640
        self.assertLessEqual(links, LINKS[0] - LINKS[2] / 2)
        self.assertGreaterEqual(rechts, RECHTS[0] + RECHTS[2] / 2)


class Reactie(unittest.TestCase):
    def beweging(self, hoogte):
        gez, bew = stil(100)
        for i in range(50, 56):
            bew[i] = hoogte
        return gez, bew

    def test_bewegen_met_geluid_erbij(self):
        gez, bew = self.beweging(7.0)
        self.assertEqual([m["soort"] for m in beeld.zoek_momenten(gez, bew, levendig=[(48, 58)])], ["reactie"])

    def test_iets_pakken_zonder_geluid_telt_niet(self):
        self.assertEqual(beeld.zoek_momenten(*self.beweging(7.0)), [])

    def test_groot_gebaar_telt_ook_zonder_geluid(self):
        self.assertEqual(len(beeld.zoek_momenten(*self.beweging(20.0))), 1)

    def test_bij_het_hoogtepunt_ligt_de_lat_lager(self):
        gez, bew = self.beweging(4.0)
        self.assertEqual(beeld.zoek_momenten(gez, bew), [])
        self.assertEqual(len(beeld.zoek_momenten(gez, bew, piek=52)), 1)

    def test_niemand_achter_de_webcam(self):
        self.assertEqual(beeld.zoek_momenten([[] for _ in range(100)], [20.0] * 100, piek=50), [])

    def test_niet_te_vaak_en_nooit_over_elkaar(self):
        gez, bew = stil(300)
        for b in range(10, 290, 20):
            for i in range(b, b + 5):
                bew[i] = 25.0
        m = beeld.zoek_momenten(gez, bew)
        self.assertTrue(1 <= len(m) <= 3)
        for a, b in zip(m, m[1:]):
            self.assertGreaterEqual(b["van"] - a["tot"], 7)
        for x in m:
            self.assertTrue(9 <= x["tot"] - x["van"] <= 26, x)


class Beweging(unittest.TestCase):
    def test_ander_licht_is_geen_beweging(self):
        rij = np.tile(np.linspace(40, 90, 64), (36, 1))
        film = np.stack([np.clip(rij * f, 0, 255) for f in (1.0, 1.0, 1.5, 1.5, 1.0)]).astype(np.uint8)
        self.assertLess(max(beeld.beweging(film)), 3.0)

    def test_iets_dat_schuift_wel(self):
        film = np.zeros((5, 36, 64), np.uint8)
        for i in range(5):
            film[i, 8:28, 5 + 8 * i:25 + 8 * i] = 220
        self.assertGreater(max(beeld.beweging(film)), 5.0)


class Stilstand(unittest.TestCase):
    def test_stil_spel(self):
        film = np.full((60, 72, 96), 80, np.uint8)
        film[::2, 5:9, 5:9] = 200                       # een lampje knippert
        self.assertEqual(beeld.stilstand(film), 1.0)

    def test_actie_en_half_stil(self):
        ruis = np.random.default_rng(1).integers(0, 255, (55, 72, 96)).astype(np.uint8)
        self.assertEqual(beeld.stilstand(ruis), 0.0)
        half = np.concatenate([ruis[:27], np.repeat(ruis[27:28], 28, 0)])
        self.assertTrue(0.4 < beeld.stilstand(half) < 0.6)
        self.assertEqual(beeld.stilstand(ruis[:4]), 0.0)


class Donker(unittest.TestCase):
    """Nacht in Arma (clip van 30 december, moment 05): een bewegende zaklamp en wat letters op een zwart beeld."""

    def nacht(self, n=60):
        film = np.random.default_rng(2).integers(0, 30, (n, 72, 96)).astype(np.uint8)
        for i in range(n):
            x = 10 + (i * 7) % 60
            film[i, 30:36, x:x + 20] = 90               # de zaklamp
        return film

    def test_nacht_is_donker_ook_als_er_iets_beweegt(self):
        film = self.nacht()
        self.assertLess(beeld.stilstand(film), 0.7)     # de oude meting zag hier niets aan
        self.assertEqual(beeld.niets_te_zien(film), (1.0, 1.0))

    def test_schemering_is_niet_donker(self):
        film = np.random.default_rng(3).integers(0, 100, (60, 72, 96)).astype(np.uint8)
        self.assertEqual(beeld.niets_te_zien(film), (0.0, 0.0))

    def test_deels_donker_en_deels_stil_telt_samen(self):
        kaart = np.full((25, 72, 96), 150, np.uint8)    # even stil op de kaart kijken
        donker, leeg = beeld.niets_te_zien(np.concatenate([self.nacht(35), kaart]))
        self.assertTrue(0.5 < donker < 0.65)
        self.assertGreater(leeg, 0.85)

    def test_te_kort(self):
        self.assertEqual(beeld.niets_te_zien(self.nacht(4)), (0.0, 0.0))


class Kaart(unittest.TestCase):
    """De landkaart van Arma Reforger: dunne donkere rasterlijnen op een licht, flets vlak."""

    def vlak(self, kleur=(180, 190, 160)):
        ruis = np.random.default_rng(4).integers(-3, 4, (720, 960, 1))
        return np.clip(np.array(kleur) + ruis, 0, 255).astype(np.uint8)

    def raster(self, beeldje, stap=80):
        b = beeldje.copy()
        for i in range(40, 960, stap):
            b[:, i:i + 2] = b[:, i:i + 2] * 0.7
        for i in range(40, 720, stap):
            b[i:i + 2] = b[i:i + 2] * 0.7
        return b

    def test_kaart_met_raster(self):
        self.assertTrue(beeld.is_kaart(self.raster(self.vlak())))

    def test_kaart_met_webcam_eroverheen(self):
        b = self.raster(self.vlak())
        b[380:680, 640:] = np.random.default_rng(5).integers(0, 255, (300, 320, 3))
        self.assertTrue(beeld.is_kaart(b))

    def test_mist_zonder_raster_is_geen_kaart(self):
        self.assertFalse(beeld.is_kaart(self.vlak()))

    def test_raster_in_het_donker_of_in_felle_kleur_is_geen_kaart(self):
        self.assertFalse(beeld.is_kaart(self.raster(self.vlak((40, 42, 38)))))
        self.assertFalse(beeld.is_kaart(self.raster(self.vlak((230, 60, 40)))))

    def test_alleen_staande_lijnen_is_geen_kaart(self):
        b = self.vlak()
        for i in range(40, 960, 60):                    # een hek of een gevel
            b[:, i:i + 2] = b[:, i:i + 2] * 0.6
        self.assertFalse(beeld.is_kaart(b))


class Hulpjes(unittest.TestCase):
    def test_dubbel_gevonden_gezicht_telt_een_keer(self):
        # midden x, midden y, breed, hoog, zekerheid
        n = len(beeld.ontdubbel([(180, 150, 90, 110, 0.9), (184, 152, 92, 108, 0.8), (440, 150, 85, 105, 0.9)]))
        self.assertEqual(n, 2)

    def test_mislukt_netjes(self):
        """Zonder bruikbare video: een foutmelding in JSON en geen crash (de clip krijgt dan de gewone opmaak)."""
        r = subprocess.run([sys.executable, PAD, "bestaat-niet.mp4", "--cam", "1258,608,658,354", "--eind", "5"],
                           capture_output=True, text=True)
        self.assertIn("fout", json.loads(r.stdout))


if __name__ == "__main__":
    unittest.main(verbosity=2)
