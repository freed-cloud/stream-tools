"""Tests voor Kliplab/app/webcam.py (de webcam vinden bij elke streamoverlay).

Gebruik:  python tests/test_webcam.py
Met nagemaakte beelden en gezichten: het gezichtsmodel zelf is hier niet nodig.
"""
import json
import os
import subprocess
import sys
import unittest

import numpy as np

HIER = os.path.dirname(os.path.abspath(__file__))
PAD = os.path.join(os.path.dirname(HIER), "Kliplab", "app", "webcam.py")
sys.path.insert(0, os.path.dirname(PAD))
import webcam  # noqa: E402


def stream(cam=None, kleur=None, stil=False, n=8):
    """n beelden: elk beeld een ander spelbeeld (blokken), met op `cam` steeds dezelfde kamer waarin iemand beweegt."""
    rng = np.random.default_rng(7)
    uit = []
    kamer = np.repeat(np.repeat(rng.integers(90, 110, (9, 16, 3)), 40, 0), 40, 1).astype(np.uint8)
    for i in range(n):
        b = np.repeat(np.repeat(rng.integers(0, 255, (27, 48, 3)), 40, 0), 40, 1).astype(np.uint8)
        b = np.roll(b, (int(rng.integers(0, 40)), int(rng.integers(0, 40))), (0, 1)).copy()
        if cam:
            x, y, w, h = cam
            b[y:y + h, x:x + w] = kamer[:h, :w] if h <= 360 and w <= 640 else 100
            s = 0 if stil else 12 * (i % 3)
            b[y + h // 3:y + 2 * h // 3, x + w // 3 + s:x + w // 2 + s] = 200      # het gezicht
            if kleur:
                b[y:y + 6, x:x + w] = b[y + h - 6:y + h, x:x + w] = kleur
                b[y:y + h, x:x + 6] = b[y:y + h, x + w - 6:x + w] = kleur
        uit.append(b)
    return uit


def gezicht(cam, n=8):
    x, y, w, h = cam
    return [[(x + w * 0.42 + 12 * (i % 3), y + h * 0.5, w * 0.16, h * 0.33, 0.9)] for i in range(n)]


class Vinden(unittest.TestCase):
    def klopt(self, cam, gevonden, speling=12):
        self.assertIsNotNone(gevonden)
        for a, b in zip(cam, gevonden):
            self.assertLessEqual(abs(a - b), speling, (cam, gevonden))
        self.assertEqual((gevonden[2] % 2, gevonden[3] % 2), (0, 0))

    def test_elke_kleur_en_plek(self):
        for cam, kleur in (((1258, 608, 640, 354), (90, 10, 60)), ((40, 60, 480, 270), (0, 200, 0)), ((700, 700, 420, 236), None)):
            gevonden, bron = webcam.zoek(stream(cam, kleur), gezicht(cam))
            self.klopt(cam, gevonden)
            self.assertEqual(bron, "gezicht")

    def test_strak_in_de_hoek(self):
        cam = (1440, 810, 480, 270)
        self.klopt(cam, webcam.zoek(stream(cam), gezicht(cam))[0])

    def test_plaatje_in_een_menu_is_geen_webcam(self):
        cam = (1258, 608, 640, 354)
        self.assertEqual(webcam.zoek(stream(cam, stil=True), gezicht(cam)), (None, ""))

    def test_iemand_die_bijna_stilzit(self):
        cam = (1258, 608, 640, 354)
        rij = stream(cam, (200, 60, 150), stil=True)
        for i, b in enumerate(rij):                     # alleen het licht verandert een beetje
            x, y, w, h = cam
            b[y + 8:y + h - 8, x + 8:x + w - 8] += 2 * (i % 2)
        self.klopt(cam, webcam.zoek(rij, gezicht(cam))[0])

    def test_personage_dat_rondloopt_telt_niet(self):
        gez = [[(200 + 200 * i, 500, 60, 80, 0.9)] for i in range(8)]
        self.assertEqual(webcam.zoek(stream(), gez), (None, ""))

    def test_zonder_rand_geen_webcam(self):
        gez = [[(960, 500, 60, 80, 0.9)] for _ in range(8)]
        self.assertEqual(webcam.zoek(stream(), gez), (None, ""))

    def test_plek_van_een_andere_clip(self):
        cam = [1258, 608, 640, 354]
        niemand = [[] for _ in range(8)]
        self.assertEqual(webcam.zoek(stream(cam, (90, 10, 60)), niemand, cam), (cam, "hint"))
        self.assertEqual(webcam.zoek(stream(), niemand, cam), (None, ""))      # daar staat nu geen webcam

    def test_startscherm_staat_stil(self):
        # Een vast plaatje met een paar knipperende sterretjes en een tellertje: stil.
        rng = np.random.default_rng(3)
        vast = np.repeat(np.repeat(rng.integers(0, 90, (27, 48, 3)), 40, 0), 40, 1).astype(np.uint8)
        rij = []
        for i in range(8):
            b = vast.copy()
            for y, x in rng.integers(0, 1000, (12, 2)):
                b[y:y + 12, x:x + 12] = 255
            b[900:960, 1500:1500 + 20 * i] = 200
            rij.append(b)
        self.assertEqual(webcam.stilstand(rij), 1.0)

    def test_spelbeeld_staat_niet_stil(self):
        self.assertEqual(webcam.stilstand(stream()), 0.0)
        self.assertEqual(webcam.stilstand(stream()[:4] + stream()[3:4] * 4), 0.57)   # 3 van de 7 overgangen bewegen
        self.assertEqual(webcam.stilstand([]), 0.0)

    def test_mislukt_netjes(self):
        r = subprocess.run([sys.executable, PAD, "bestaat-niet.mp4", "--duur", "5"], capture_output=True, text=True)
        self.assertIsNone(json.loads(r.stdout)["cam"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
