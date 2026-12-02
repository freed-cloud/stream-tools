"""Tests voor Kliplab/app/viraal.py (sterke start, ondertitels, kenmerken voor de viraal-score).

Gebruik:  python tests/test_viraal.py
De planning en de ondertitel-hulpjes werken zonder extra onderdelen. De test met echt geluid
draait alleen als numpy en ffmpeg er zijn (anders wordt hij overgeslagen).
"""
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HIER = os.path.dirname(os.path.abspath(__file__))
PAD = os.path.join(os.path.dirname(HIER), "Kliplab", "app", "viraal.py")
spec = importlib.util.spec_from_file_location("viraal", PAD)
viraal = importlib.util.module_from_spec(spec)
spec.loader.exec_module(viraal)

try:
    import numpy as np  # noqa: F401
    HEEFT_NUMPY = True
except ImportError:
    HEEFT_NUMPY = False
FFMPEG = shutil.which("ffmpeg")


def bult(n, van, tot, waarde=1.0):
    return [waarde if van <= k < tot else 0.0 for k in range(n)]


def piek(n, van, tot, waarde=1.0, basis=0.0):
    """Een driehoekje: oplopend tot het midden, dan weer af (zoals een afgevlakte lach)."""
    m = (van + tot) / 2.0
    return [max(basis, waarde * (1 - abs(k - m) / ((tot - van) / 2.0))) if van <= k < tot else basis for k in range(n)]


class Planning(unittest.TestCase):
    def test_laat_hoogtepunt_geeft_teaser(self):
        it = piek(600, 300, 330)
        p = viraal.kies_stuk(it, [0.0] * 600)
        self.assertEqual(p["keuze"], "teaser")
        self.assertEqual(p["piek"], 315)
        self.assertEqual(p["teaser"], (307, 327))           # 0,8 s voor tot 1,2 s na het hoogtepunt
        self.assertEqual(p["start"], p["begin_moment"] - 80)  # 8 s context voor het moment
        self.assertGreaterEqual(p["eind"], 330)             # het moment zit er helemaal in
        lengte = (p["teaser"][1] - p["teaser"][0]) + p["eind"] - p["start"]
        self.assertTrue(100 <= lengte <= 350, lengte)

    def test_vroeg_hoogtepunt_begint_direct(self):
        p = viraal.kies_stuk(bult(600, 40, 70), [0.0] * 600)
        self.assertEqual(p["keuze"], "direct")
        self.assertIsNone(p["teaser"])
        self.assertEqual(p["start"], 10)                    # 3 s voor het moment
        self.assertEqual(p["eind"] - p["start"], 100)       # aangevuld tot de minimale lengte (10 s)

    def test_nooit_langer_dan_max(self):
        it = [max(a, b) for a, b in zip(bult(900, 100, 600, 0.5), piek(900, 290, 311))]
        p = viraal.kies_stuk(it, [0.0] * 900, maxf=350)
        lengte = ((p["teaser"][1] - p["teaser"][0]) if p["teaser"] else 0) + p["eind"] - p["start"]
        self.assertEqual(lengte, 350)
        self.assertEqual(p["start"], p["begin_moment"] - 30)  # het levendige stuk begint na 3 s
        self.assertTrue(p["start"] < p["piek"] < p["eind"], p)
        # Moet de aanloop zo kort dat het stuk vlak voor het hoogtepunt begint: dan geen teaser.
        it2 = [max(a, b) for a, b in zip(bult(900, 100, 600, 0.5), piek(900, 110, 131))]
        q = viraal.kies_stuk(it2, [0.0] * 900, maxf=350)
        self.assertEqual(q["piek"], 120)
        self.assertIsNone(q["teaser"])
        self.assertLessEqual(q["eind"] - q["start"], 350)

    def test_start_bij_pauze(self):
        it = bult(600, 300, 330)
        sp = [1.0] * 600
        for k in range(205, 212):                           # pauze in het praten rond 21 s
            sp[k] = 0.0
        p = viraal.kies_stuk(it, sp)
        self.assertEqual(p["start"], 210)                   # vlak voordat er weer gepraat wordt

    def test_hint_van_momentenzoeker(self):
        it = bult(600, 100, 120, 0.6) + []
        it = [max(a, b) for a, b in zip(it, bult(600, 400, 420, 1.0))]
        p = viraal.kies_stuk(it, [0.0] * 600, moment=(95, 130))
        self.assertTrue(100 <= p["piek"] < 120, p)          # het moment van de zoeker, niet het hardere stuk later

    def test_zonder_hoogtepunt(self):
        it = [0.05] * 500
        sp = [0.0] * 30 + [1.0] * 470
        p = viraal.kies_stuk(it, sp, maxf=350)
        self.assertEqual(p["keuze"], "rustig")
        self.assertLessEqual(p["eind"] - p["start"], 350)
        kort = viraal.kies_stuk([0.05] * 200, [0.0] * 40 + [1.0] * 160)
        self.assertEqual(kort["start"], 37)                 # stilte aan het begin eraf

    def test_uit_zonder_sterke_start(self):
        p = viraal.kies_stuk(bult(600, 300, 330), [0.0] * 600, sterk=False)
        self.assertEqual((p["start"], p["eind"], p["teaser"]), (0, 600, None))

    def test_kenmerken(self):
        it = bult(600, 300, 330)
        it[315] = 1.2                                       # het hoogtepunt in het midden
        an = {"interesse": it, "sp": [1.0] * 600, "lach": it}
        p = viraal.kies_stuk(it, an["sp"])
        k = viraal.kenmerken_voor_score(an, p)
        self.assertGreaterEqual(k["hook"], 1.0)             # teaser = hoogtepunt meteen in beeld
        self.assertEqual(k["piek"], 1.2)
        self.assertAlmostEqual(k["duur"], ((p["teaser"][1] - p["teaser"][0]) + p["eind"] - p["start"]) / 10, 1)


class Ondertitels(unittest.TestCase):
    def test_scheldwoorden(self):
        self.assertEqual(viraal.plak_af("kut!"), "k**!")
        self.assertEqual(viraal.plak_af("Kankerzooi,"), "K*********,")
        self.assertEqual(viraal.plak_af("hoera!"), "hoera!")
        self.assertEqual(viraal.plak_af("flikkeren"), "flikkeren")
        self.assertEqual(viraal.plak_af("auto"), "auto")
        self.assertEqual(viraal.plak_af("shit"), "s***")

    def test_verzinsels(self):
        self.assertTrue(viraal.is_verzinsel(" Ondertiteling door de Amara.org gemeenschap"))
        self.assertTrue(viraal.is_verzinsel("Bedankt voor het kijken!"))
        self.assertFalse(viraal.is_verzinsel("Kijk uit, daar komt hij!"))

    def test_woorden_uit_segmenten(self):
        class W:
            def __init__(self, w, s, e, p):
                self.word, self.start, self.end, self.probability = w, s, e, p

        class Seg:
            def __init__(self, text, words, nsp=0.1, lp=-0.3):
                self.text, self.words, self.no_speech_prob, self.avg_logprob = text, words, nsp, lp

        segs = [Seg(" Nee joh, kut!", [W(" Nee", 0.0, 0.3, 0.9), W(" joh,", 0.3, 0.5, 0.9), W(" kut!", 0.5, 0.8, 0.8)]),
                Seg(" Ondertiteling door de Amara.org gemeenschap", [W(" Ondertiteling", 5, 6, 0.9)]),
                Seg(" eh", [W(" eh", 7.0, 7.2, 0.05)])]
        w = viraal.woorden_uit(segs)
        self.assertEqual([x["w"] for x in w], ["Nee", "joh,", "k**!"])
        self.assertEqual(w[2]["s"], 0.5)


@unittest.skipUnless(HEEFT_NUMPY and FFMPEG, "numpy of ffmpeg ontbreekt")
class EchtGeluid(unittest.TestCase):
    """Een nagemaakte clip: rustig geluid, en na 12 s een 'lach' (korte hoge stootjes)."""

    @classmethod
    def setUpClass(cls):
        import numpy as np
        cls.map = tempfile.mkdtemp(prefix="kliplab-viraal-")
        sr = 16000
        t = np.arange(int(30 * sr)) / sr
        rng = np.random.default_rng(1)
        geluid = 0.01 * rng.standard_normal(len(t))
        toon = sum(np.sin(2 * np.pi * 400 * k * t) / k for k in (1, 2, 3))
        aan = ((t >= 12) & (t < 15)) & (((t * 1000).astype(int) % 200) < 100)    # 100 ms aan, 100 ms uit
        geluid = geluid + 0.5 * toon * aan
        cls.video = os.path.join(cls.map, "Replay 2026-12-01 20-00-00 moment 01.mp4")
        subprocess.run([FFMPEG, "-v", "error", "-y", "-f", "lavfi", "-i", "testsrc=size=640x360:rate=25",
                        "-f", "f32le", "-ar", str(sr), "-ac", "1", "-i", "-", "-t", "30", "-shortest",
                        "-c:v", "libx264", "-preset", "ultrafast", "-c:a", "aac", cls.video],
                       input=geluid.astype(np.float32).tobytes(), check=True)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.map, ignore_errors=True)

    def draai(self, *extra, env=None):
        r = subprocess.run([sys.executable, PAD, self.video, "--start", "0", "--eind", "30", "--ffmpeg", FFMPEG] + list(extra),
                           capture_output=True, text=True, env=env)
        self.assertEqual(r.returncode, 0, r.stderr)
        return json.loads(r.stdout)

    def test_hoogtepunt_gevonden(self):
        j = self.draai("--sterk")
        self.assertIsNotNone(j["piek"], j)
        self.assertTrue(11.5 <= j["piek"] <= 15.5, j)
        self.assertEqual(j["keuze"], "teaser", j)
        self.assertTrue(j["start"] < 12 < j["eind"], j)
        self.assertGreater(j["kenmerken"]["hook"], 0.3, j)
        self.assertTrue(10 <= j["kenmerken"]["duur"] <= 35, j)

    def test_zonder_sterke_start_heel(self):
        j = self.draai()
        self.assertEqual((j["start"], j["teaser"]), (0.0, None))
        self.assertGreaterEqual(j["eind"], 29.8)

    def test_ondertitels_uit_testbestand(self):
        woorden = os.path.join(self.map, "woorden.json")
        with open(woorden, "w", encoding="utf-8") as f:
            json.dump([{"w": "Nee!", "s": 12.1, "e": 12.4, "p": 0.9}, {"w": "shit", "s": 12.5, "e": 12.8, "p": 0.9}], f)
        env = dict(os.environ, KLIPLAB_TEST_WOORDEN=woorden)
        j = self.draai("--sterk", "--ondertitels", env=env)
        self.assertEqual([w["w"] for w in j["woorden"]], ["Nee!", "s***"])
        self.assertEqual(j["woorden"][0]["s"], 12.1)

    def test_ondertitels_zonder_model_geeft_nette_fout(self):
        # Zonder internet of zonder faster-whisper: geen crash, wel een melding.
        env = dict(os.environ, HF_HUB_OFFLINE="1")
        j = self.draai("--ondertitels", "--model", "bestaat-niet-xyz", env=env)
        self.assertIn("ondertitel_fout", j)
        self.assertEqual(j["woorden"], [])


if __name__ == "__main__":
    unittest.main(verbosity=2)
