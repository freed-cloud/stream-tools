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
import types
import unittest
from unittest import mock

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


def gepraat(n, *stukken):
    return [1.0 if any(a <= k < b for a, b in stukken) else 0.0 for k in range(n)]


def zinpraat(van, tot, tekst=("dat", "ging", "helemaal", "mis", "jongen."), stap=0.4):
    """Zinnen van `van` tot `tot` seconden, zonder pauze ertussen."""
    uit, t, i = [], van, 0
    while t + stap <= tot + 1e-6:
        uit.append({"w": tekst[i % len(tekst)], "s": round(t, 2), "e": round(t + stap - 0.05, 2), "p": 0.9})
        t += stap; i += 1
    return uit


class Verhaal(unittest.TestCase):
    """Een clip wordt alleen langer als het moment dat nodig heeft."""

    def test_stil_eromheen_blijft_kort(self):
        p = viraal.kies_stuk(piek(900, 400, 430), gepraat(900, (395, 440)))
        self.assertLessEqual(viraal._lengte(p), 160, p)

    def test_gesprek_eromheen_gaat_mee(self):
        # Aanleiding vanaf 27 s, moment op 40 s, daarna nog reactie tot 49 s; ervoor en erna stil.
        sp = gepraat(900, (270, 320), (328, 395), (400, 440), (450, 490))
        p = viraal.kies_stuk(piek(900, 400, 430), sp)
        self.assertEqual(p["start"], 268)
        self.assertEqual(p["eind"], 494)
        self.assertEqual(p["keuze"], "teaser")
        self.assertTrue(200 <= viraal._lengte(p) <= 350, p)

    def test_los_gepraat_rekt_niet_eindeloos(self):
        sp = gepraat(1200, *[(a, a + 36) for a in range(0, 1200, 40)])   # onafgebroken gepraat
        p = viraal.kies_stuk(piek(1200, 600, 630), sp)
        self.assertGreaterEqual(p["start"], p["begin_moment"] - viraal.AANLOOP - 2)
        self.assertLessEqual(p["eind"], 630 + viraal.NASLEEP + 4)
        self.assertLessEqual(viraal._lengte(p), 350)

    def test_moment_zonder_echte_piek_volgt_het_moment(self):
        # De zoeker vond een zwakke lach op 20-25 s; eromheen zit 12 s ruimte waarin niets gezegd wordt.
        p = viraal.kies_stuk([0.05] * 400, gepraat(400, (190, 262)), moment=(200, 250))
        self.assertEqual(p["keuze"], "rustig")
        self.assertLessEqual(viraal._lengte(p), 160, p)
        self.assertTrue(p["start"] <= 190 and p["eind"] >= 262, p)
        # Een gesprek van 30 s midden in een bron van 55 s: de clip is dat gesprek, niet een ander stuk.
        q = viraal.kies_stuk([0.05] * 550, [1.0] * 550, moment=(130, 430))
        self.assertTrue(abs(q["start"] - 130) <= 30 and abs(q["eind"] - 430) <= 50, q)

    def test_reeks_lachbuien_mag_lang_maar_niet_over_de_grens(self):
        sp = gepraat(1500, *[(a, a + 36) for a in range(0, 1500, 40)])
        it = [0.0] * 1500
        for m in range(300, 1300, 80):
            it = [max(a, b) for a, b in zip(it, piek(1500, m, m + 30, 0.8))]
        it[620] = 1.2
        for grens in (350, 580):
            p = viraal.kies_stuk(it, sp, maxf=grens)
            self.assertLessEqual(viraal._lengte(p), grens, p)
            self.assertGreaterEqual(viraal._lengte(p), grens - 30, p)
            self.assertTrue(p["start"] < p["piek"] < p["eind"], p)
            self.assertLessEqual(p["begin_moment"] - p["start"], viraal.AANLOOP_MAX + 2, p)

    def test_zinnen_heel_en_antwoord_mee(self):
        w = zinpraat(10.0, 20.0) + [{"w": x, "s": 20.5 + i * .4, "e": 20.8 + i * .4, "p": .9} for i, x in
                                 enumerate(["wat", "was", "dat?"])] + zinpraat(22.5, 26.5)[:5]
        plan = {"start": 110, "eind": 212, "teaser": None, "piek": 150, "keuze": "direct"}
        p = viraal.op_zinnen(plan, w, 580, 600)
        self.assertEqual(p["start"], 98)                     # begin van de zin (10,0 s)
        self.assertGreater(p["eind"], 244)                   # het antwoord zit erin
        self.assertEqual(viraal.op_zinnen(plan, w, 102, 600), plan)   # geen ruimte: niets veranderen

    def test_goed_gesprek_wordt_langer_zwak_niet(self):
        goed = ["waarom", "schiet", "jij", "mij", "neer?", "nee", "serieus", "jouw", "schuld", "helemaal!"]
        w = zinpraat(0, 90, goed)
        laag = ([1.0] * 20 + [0.0] * 20) * 23
        hoog = ([0.0] * 20 + [1.0] * 20) * 23
        plan = {"start": 0, "eind": 350, "teaser": None, "piek": None, "keuze": "rustig"}
        p = viraal.verleng_gesprek(plan, w, laag, hoog, 580, 900)
        self.assertTrue(450 <= p["eind"] <= 580, p)
        self.assertEqual(viraal.verleng_gesprek(plan, zinpraat(0, 90, ["en", "de", "ja", "dus", "ik."]), [], [], 580, 900), plan)
        half = zinpraat(0, 35, goed) + zinpraat(35.2, 90, ["en", "de", "ja", "dus", "ik."])   # zakt in na 35 s
        self.assertLessEqual(viraal.verleng_gesprek(plan, half, laag, hoog, 580, 900)["eind"], 350)

    def test_zonder_sterke_start_niet_boven_de_grens(self):
        p = viraal.kies_stuk([0.0] * 900, [0.0] * 900, moment=(500, 520), sterk=False, maxf=580)
        self.assertEqual(p["eind"] - p["start"], 580)
        self.assertTrue(p["start"] <= 500 and p["eind"] >= 520)

    def test_langere_clip_en_nakijken_samen(self):
        # Wat er in de extra aanloop gezegd wordt telt mee voor "eerst zelf nakijken", en alles gaat naar de privélijst.
        # (De woorden worden daarvoor eerder uitgeschreven; onafgeplakt, want de ondertitels plakken scheldwoorden af.)
        an = {"interesse": piek(900, 400, 430), "sp": gepraat(900, (270, 320), (328, 395), (400, 440), (450, 490))}
        an.update({k: [0.0] * 900 for k in ("lach", "luid", "rust", "laag", "hoog")}, spraakbron="test")
        zin = ["ik", "weet", "waar", "je", "woont", "klootzak."]
        w = [{"w": t, "s": 27.2 + i * .6, "e": 27.6 + i * .6, "p": .9} for i, t in enumerate(zin)]
        w += zinpraat(33, 49)
        with tempfile.TemporaryDirectory() as m:
            pad = os.path.join(m, "woorden.json")
            with open(pad, "w", encoding="utf-8") as f:
                json.dump(w, f)
            arg = ["viraal.py", "clip.mp4", "--sterk", "--ondertitels", "--max", "58"]
            with mock.patch.object(viraal, "lees_geluid", return_value=[0] * (viraal.SR * 90)), \
                    mock.patch.object(viraal, "analyseer", return_value=an), mock.patch.object(sys, "argv", arg), \
                    mock.patch.dict(os.environ, {"KLIPLAB_TEST_WOORDEN": pad}), mock.patch("builtins.print") as druk:
                viraal.main()
        u = json.loads(druk.call_args[0][0])
        self.assertNotIn("ondertitel_fout", u)
        self.assertLess(u["start"], 28.0)                    # de aanleiding zit in de clip
        self.assertEqual(u["nakijken"], ["bedreiging"])
        self.assertIn("klootzak.", [g["w"] for g in u["gezegd"]])
        self.assertNotIn("klootzak.", [g["w"] for g in u["woorden"]])


@unittest.skipUnless(HEEFT_NUMPY, "numpy ontbreekt")
class Zoeker(unittest.TestCase):
    def test_ruimte_om_een_moment(self):
        pad = os.path.join(os.path.dirname(PAD), "zoek_momenten.py")
        s = importlib.util.spec_from_file_location("zoek_momenten", pad)
        z = importlib.util.module_from_spec(s)
        # Alleen het rekenwerk: de spraakherkenner is hier niet nodig (en op de testmachines niet geinstalleerd).
        nep = types.ModuleType("faster_whisper"); nep.vad = types.ModuleType("faster_whisper.vad")
        nep.vad.VadOptions = nep.vad.get_speech_timestamps = None
        with mock.patch.dict(sys.modules, {"faster_whisper": nep, "faster_whisper.vad": nep.vad}):
            s.loader.exec_module(z)
        g = [{"start": 5.0, "duur": 20.0, "moment_begin": 15.0, "moment_eind": 20.0},
             {"start": 40.0, "duur": 20.0, "moment_begin": 50.0, "moment_eind": 55.0},
             {"start": 300.0, "duur": 25.0, "moment_begin": 310.0, "moment_eind": 320.0}]
        # Voorkeur uit de cijfers: meer van wat werkt, maar elke soort blijft meedoen. Zonder voorkeur verandert er niets.
        q = {"lachen of gillen": 3, "dood met reactie": 3, "praten met anderen": 2, "druk gesprek met elkaar": 2}
        self.assertEqual(z.met_voorkeur(q, list(q), z.lees_voorkeur("")), (q, list(q)))
        self.assertEqual(z.lees_voorkeur("lachen of gillen=1.40,onzin,praten met anderen=x"), {"lachen of gillen": 1.4})
        nq, nv = z.met_voorkeur(q, list(q), z.lees_voorkeur("lachen of gillen=1.40,praten met anderen=0.70"))
        self.assertEqual((nq["lachen of gillen"], nq["praten met anderen"], nq["dood met reactie"]), (4, 1, 3))
        self.assertEqual((nv[0], nv[-1]), ("lachen of gillen", "praten met anderen"))
        z.verruim(g, 12, 12, 330)
        self.assertEqual([(x["start"], x["duur"]) for x in g], [(0.0, 37.0), (28.0, 44.0), (288.0, 42.0)])
        h = [{"start": 5.0, "duur": 20.0, "moment_begin": 15.0, "moment_eind": 20.0},
             {"start": 27.0, "duur": 20.0, "moment_begin": 30.0, "moment_eind": 40.0}]
        z.verruim(h, 12, 12, 100)                            # niet over het moment van de andere clip heen
        self.assertEqual([(x["start"], x["duur"]) for x in h], [(0.0, 29.0), (21.0, 38.0)])


class DodeStukken(unittest.TestCase):
    def test_lange_stilte_wordt_geknipt(self):
        rust = [0.0] * 100 + [1.0] * 40 + [0.0] * 160        # 4 s stil, van 10 tot 14 s
        st = viraal.dode_stukken(rust, [0.0] * 300, 0, 300, piek=250)
        self.assertEqual(st, [(104, 136)])                    # aan beide kanten blijft 0,4 s staan

    def test_korte_pauze_blijft(self):
        rust = [0.0] * 100 + [1.0] * 12 + [0.0] * 188        # 1,2 s: gewone adempauze
        self.assertEqual(viraal.dode_stukken(rust, [0.0] * 300, 0, 300), [])

    def test_stilte_voor_het_hoogtepunt_blijft(self):
        rust = [0.0] * 100 + [1.0] * 40 + [0.0] * 160
        self.assertEqual(viraal.dode_stukken(rust, [0.0] * 300, 0, 300, piek=145), [])   # spanning voor de clou
        self.assertEqual(viraal.dode_stukken(rust, [0.0] * 300, 0, 300, piek=95), [])    # reactie na de clou

    def test_niet_als_er_iets_gebeurt(self):
        rust = [0.0] * 100 + [1.0] * 40 + [0.0] * 160
        it = [0.0] * 300
        it[108:132] = [0.5] * 24                              # er wordt gelachen midden in de stilte
        self.assertEqual(viraal.dode_stukken(rust, it, 0, 300), [])

    def test_niet_aan_begin_en_eind(self):
        rust = [1.0] * 40 + [0.0] * 220 + [1.0] * 40
        self.assertEqual(viraal.dode_stukken(rust, [0.0] * 300, 0, 300), [])
        self.assertEqual(viraal.dode_stukken([0.0] * 100 + [1.0] * 40 + [0.0] * 160, [0.0] * 300, 110, 300), [])

    def test_alleen_als_het_beeld_ook_stilstaat(self):
        meet = {(10, 20): 0.4, (30, 40): 12.0, (50, 60): None}
        st = viraal.alleen_stil_beeld([(10, 20), (30, 40), (50, 60)], lambda a, b: meet[(a, b)])
        self.assertEqual(st, [(10, 20)])                      # actie zonder praten, of onbekend: niet knippen

    def test_beweging_meten(self):
        import shutil, tempfile
        ff = shutil.which("ffmpeg")
        if not ff:
            self.skipTest("geen ffmpeg")
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "t.mp4")
            subprocess.run([ff, "-v", "error", "-y", "-f", "lavfi", "-i", "color=c=gray:s=320x180:d=3:r=30", "-f", "lavfi",
                            "-i", "testsrc2=s=320x180:d=3:r=30", "-filter_complex", "[0:v][1:v]concat=n=2:v=1[v]",
                            "-map", "[v]", "-c:v", "libx264", "-preset", "ultrafast", p], check=True)
            stil = viraal.beeld_beweging(ff, p, 0.5, 2.0)
            druk = viraal.beeld_beweging(ff, p, 3.5, 2.0)
            self.assertLess(stil, 0.5)
            self.assertGreater(druk, stil + 0.5)
            self.assertIsNone(viraal.beeld_beweging(ff, os.path.join(d, "bestaat-niet.mp4"), 0, 2))

    def test_analyse_geeft_rust(self):
        import numpy as np
        t = np.arange(viraal.SR * 12) / viraal.SR
        x = (0.3 * np.sin(2 * np.pi * 220 * t) * (np.sin(2 * np.pi * 4 * t) > 0)).astype(np.float32)
        x[viraal.SR * 4:viraal.SR * 8] = 0.0                  # 4 s helemaal stil
        an = viraal.analyseer(x)
        self.assertEqual(len(an["rust"]), len(an["interesse"]))
        self.assertGreater(sum(an["rust"][45:75]), 25)


def praat(*regels, tempo=0.3, pauze=0.4, p=0.9):
    """Zinnen naar woorden met tijden, zoals Whisper ze geeft."""
    uit, t = [], 0.2
    for r in regels:
        for w in r.split():
            uit.append({"w": w, "s": round(t, 2), "e": round(t + tempo - 0.05, 2), "p": p}); t += tempo
        t += pauze
    return uit


class Gesprek(unittest.TestCase):
    GOED = ("Waarom heb jij mijn auto verkocht?", "Nee, serieus, dat was jouw idee gisteren!",
            "Hoezo mijn idee?", "Jij zei letterlijk dat hij lelijk was.", "Wacht, wat kreeg je ervoor?",
            "Twee broodjes kaas en een helikopter!")
    SAAI = ("Ja, en dan is het zo dat we daar", "ook nog even in de auto en dan", "is het gewoon wel zo dat je er bent",
            "en dan ben je er ook wel zo.")

    def test_goed_gesprek(self):
        w = praat(*self.GOED)
        n = int(w[-1]["e"] * 10) + 1
        laag = [1.0 if (k // 15) % 2 else 0.0 for k in range(n)]
        r = viraal.gesprek_cijfer(w, laag, [1.0 - x for x in laag])
        self.assertGreaterEqual(r["cijfer"], 7)
        self.assertIn("vraag en antwoord", r["goed"])

    def test_los_gepraat(self):
        r = viraal.gesprek_cijfer(praat(*self.SAAI))
        self.assertLess(r["cijfer"], 5)
        self.assertIn("geen clou aan het eind", r["mist"])

    def test_slecht_verstaan_of_te_kort(self):
        self.assertIsNone(viraal.gesprek_cijfer(praat(*self.GOED, p=0.3))["cijfer"])
        self.assertIsNone(viraal.gesprek_cijfer(praat("Kom maar mee."))["cijfer"])
        self.assertIsNone(viraal.gesprek_cijfer([])["cijfer"])

    def test_alleen_het_stuk_in_de_clip(self):
        w = praat(*(self.GOED + self.SAAI + self.SAAI))
        knip = w[len(" ".join(self.GOED).split())]["s"]
        self.assertLess(viraal.gesprek_cijfer(w, start=knip)["cijfer"], viraal.gesprek_cijfer(w, eind=knip)["cijfer"])


class Ondertitels(unittest.TestCase):
    def test_scheldwoorden(self):
        self.assertEqual(viraal.plak_af("kut!"), "k**!")
        self.assertEqual(viraal.plak_af("Kankerzooi,"), "K*********,")
        self.assertEqual(viraal.plak_af("hoera!"), "hoera!")
        self.assertEqual(viraal.plak_af("flikkeren"), "flikkeren")
        self.assertEqual(viraal.plak_af("auto"), "auto")
        self.assertEqual(viraal.plak_af("shit"), "s***")
        # Stond op 24 december voluit in de ondertitels van een clip met label Top.
        self.assertEqual(viraal.plak_af("motherfucking"), "m************")
        self.assertEqual(viraal.plak_af("Bullshit!"), "B*******!")
        self.assertEqual(viraal.plak_af("gefuckt"), "g******")
        self.assertEqual(viraal.plak_af("bitch,"), "b****,")
        # Discriminerende woorden ook.
        self.assertEqual(viraal.plak_af("faggot"), "f*****")
        self.assertEqual(viraal.plak_af("Negers!"), "N*****!")
        for gewoon in ("luister", "hoeraatje", "assistent", "Shotgun", "Kijkuit", "negeren", "homo", "fagot"):
            self.assertEqual(viraal.plak_af(gewoon), gewoon)

    def test_nakijken(self):
        for zin, soort in (("Ja die kutmarokkanen weer", "discriminatie"), ("Wat een vieze homo!", "discriminatie"),
                           ("Sieg Heil!", "discriminatie"), ("wat een homo gedoe", "discriminatie"),
                           ("die is super gay", "discriminatie"), ("jij bent een homo!", "discriminatie"),
                           ("that is so gay", "discriminatie"), ("you fag", "discriminatie"),
                           ("ik ga je vermoorden", "bedreiging"),
                           ("Ik weet waar je woont.", "bedreiging"), ("I'm gonna kill you", "bedreiging"),
                           ("die pedo weer", "misbruik"), ("mijn wachtwoord is", "privegegevens"),
                           ("bel 06-12 34 56 78", "privegegevens")):
            self.assertEqual(viraal.nakijken(zin), [soort], zin)

    def test_gewone_spelpraat_is_niet_nakijken(self):
        for zin in ("Ik schiet hem neer!", "Schiet hem dood, schiet hem dood", "Die zwarte auto daar", "kut, ik ben dood",
                    "Hij is Pools en hij is aardig", "Ik maak je blij", "ik ga je helpen", "we vliegen over de Turkse grens",
                    "Er zit een bom onder die auto", "homo's zijn welkom hier", "ik ben homo en trots", "hij is gay en getrouwd", "", "ik pak je zo wel terug"):
            self.assertEqual(viraal.nakijken(zin), [], zin)

    def test_verzinsels(self):
        self.assertTrue(viraal.is_verzinsel(" Ondertiteling door de Amara.org gemeenschap"))
        self.assertTrue(viraal.is_verzinsel("Bedankt voor het kijken!"))
        self.assertTrue(viraal.is_verzinsel("ZANG EN MUZIEK"))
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
        # Een woord in stukken wordt weer heel, en pas daarna afgeplakt. Echt gezien: "knock -out", "B -shooting".
        segs = [Seg("Een knock-out", [W("Een", 0, 0.1, 0.9), W(" knock", 0.2, 0.4, 0.8), W("-out", 0.4, 0.6, 0.6), W(" bull", 0.7, 0.8, 0.9),
                         W("shit!", 0.8, 0.9, 0.9), W(" Nee.", 1.0, 1.1, 0.9), W("Ja", 1.1, 1.2, 0.9), W(" 3.", 1.3, 1.4, 0.9),
                         W("5", 1.4, 1.5, 0.9), W(" -", 1.6, 1.7, 0.9), W(" m", 1.8, 1.9, 0.9), W("'n", 1.9, 2.0, 0.9)]),
                Seg("Nieuw", [W("Nieuw", 3.0, 3.2, 0.9)])]
        w = viraal.woorden_uit(segs)
        self.assertEqual([x["w"] for x in w], ["Een", "knock-out", "b*******!", "Nee.", "Ja", "3.5", "-", "m'n", "Nieuw"])
        self.assertEqual((w[1]["s"], w[1]["e"], w[1]["p"]), (0.2, 0.6, 0.71))
        # Talen zonder spaties tussen de woorden: niets aan elkaar plakken.
        self.assertEqual(len(viraal.woorden_uit([Seg("\u4f60\u597d", [W("\u4f60", 0, 0.1, 0.9), W("\u597d", 0.1, 0.2, 0.9)])])), 2)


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
        self.assertEqual(j["nakijken"], [])
        self.assertEqual(j["woorden"][0]["s"], 12.1)
        with open(woorden, "w", encoding="utf-8") as f:
            json.dump([{"w": "kutmarokkaan", "s": 12.1, "e": 12.4, "p": 0.9}], f)
        j = self.draai("--sterk", "--ondertitels", env=env)
        self.assertEqual(j["nakijken"], ["discriminatie"])
        self.assertEqual(j["woorden"][0]["w"], "k***********")      # het woord zelf gaat niet mee naar buiten

    def test_gezegd_voor_de_privelijst(self):
        # Ook wat in de ondertitels is afgeplakt staat er heel in, met de tijd in de opname.
        woorden = os.path.join(self.map, "gezegd.json")
        with open(woorden, "w", encoding="utf-8") as f:
            json.dump([{"w": "camping", "s": 12.1, "e": 12.4, "p": 0.9}, {"w": "shit", "s": 12.5, "e": 12.8, "p": 0.9}], f)
        env = dict(os.environ, KLIPLAB_TEST_WOORDEN=woorden)
        verwacht = [{"s": 12.1, "w": "camping"}, {"s": 12.5, "w": "shit"}]
        self.assertEqual(self.draai("--sterk", "--ondertitels", env=env)["gezegd"], verwacht)
        self.assertEqual(self.draai("--luister", env=env), {"gezegd": verwacht})
        self.assertNotIn("gezegd", self.draai("--sterk"))       # niet uitgeschreven: niet bekend

    def test_nakijken_van_een_tekstbestand(self):
        # Voor clips die al klaarstaan: wat er gezegd wordt staat al in een bestand op de pc.
        pad = os.path.join(self.map, "gezegd.txt")
        for tekst, verwacht in (("wat een homo gedoe", ["discriminatie"]), ("gewoon een potje", []), ("", [])):
            with open(pad, "w", encoding="utf-8") as f:
                f.write(tekst)
            r = subprocess.run([sys.executable, PAD, pad, "--nakijken"], capture_output=True, text=True)
            self.assertEqual(json.loads(r.stdout), {"nakijken": verwacht})
        r = subprocess.run([sys.executable, PAD, pad + "-weg", "--nakijken"], capture_output=True, text=True)
        self.assertIn("fout", json.loads(r.stdout))

    def test_luisteren_zonder_model_is_niet_stil(self):
        # Lukt het uitschrijven niet, dan mag dat niet lijken op een clip waarin niets gezegd wordt.
        j = self.draai("--luister", "--model", "bestaat-niet-xyz", env=dict(os.environ, HF_HUB_OFFLINE="1"))
        self.assertIn("fout", j)
        self.assertNotIn("gezegd", j)

    def test_luisteren_video_zonder_geluid(self):
        stil = os.path.join(self.map, "zonder-geluid.mp4")
        subprocess.run([FFMPEG, "-y", "-v", "error", "-f", "lavfi", "-i", "color=black:s=64x64:d=2", stil], check=True)
        r = subprocess.run([sys.executable, PAD, stil, "--luister", "--ffmpeg", FFMPEG], capture_output=True, text=True)
        self.assertEqual(json.loads(r.stdout), {"gezegd": []}, r.stderr)

    def test_ondertitels_zonder_model_geeft_nette_fout(self):
        # Zonder internet of zonder faster-whisper: geen crash, wel een melding.
        env = dict(os.environ, HF_HUB_OFFLINE="1")
        j = self.draai("--ondertitels", "--model", "bestaat-niet-xyz", env=env)
        self.assertIn("ondertitel_fout", j)
        self.assertEqual(j["woorden"], [])


class SpraakModel(unittest.TestCase):
    def test_groot_model_is_de_standaard(self):
        self.assertEqual(viraal.GROOT_MODEL, "large-v3")

    def test_lukt_het_grote_model_niet_dan_het_kleine(self):
        gevraagd = []

        def nep(x, model, taal, prompt):
            gevraagd.append(model)
            if model != "small":
                raise RuntimeError("ophalen mislukt")
            return [{"w": "hoi", "s": 0.0, "e": 0.2}]

        woorden, model = viraal.schrijf_uit_veilig("x.wav", "large-v3-turbo", "nl", "", nep)
        self.assertEqual(gevraagd, ["large-v3-turbo", "small"])
        self.assertEqual((model, woorden[0]["w"]), ("small", "hoi"))

    def test_lukt_het_grote_model_dan_geen_tweede_keer(self):
        gevraagd = []

        def nep(x, model, taal, prompt):
            gevraagd.append(model)
            return []

        self.assertEqual(viraal.schrijf_uit_veilig("x.wav", "large-v3-turbo", "nl", "", nep), ([], "large-v3-turbo"))
        self.assertEqual(gevraagd, ["large-v3-turbo"])

    def test_eerst_de_turbo_en_dan_pas_het_kleine(self):
        gevraagd = []

        def nep(x, model, taal, prompt):
            gevraagd.append(model)
            if model == "large-v3":
                raise MemoryError("te weinig geheugen")
            return []

        self.assertEqual(viraal.schrijf_uit_veilig("x.wav", "large-v3", "nl", "", nep)[1], "large-v3-turbo")
        self.assertEqual(gevraagd, ["large-v3", "large-v3-turbo"])

    def test_het_kleine_model_mislukt_ook(self):
        def nep(x, model, taal, prompt):
            raise RuntimeError("stuk")

        with self.assertRaises(RuntimeError):
            viraal.schrijf_uit_veilig("x.wav", "small", "nl", "", nep)


def zin(tekst, p=0.9, t0=0.0):
    return [{"w": w, "s": t0 + i * 0.3, "e": t0 + i * 0.3 + 0.2, "p": p} for i, w in enumerate(tekst.split())]


class NamenInOndertitels(unittest.TestCase):
    def verbeter(self, woorden, namen=(), verbeter=""):
        if isinstance(woorden, str):
            woorden = zin(woorden)
        return " ".join(w["w"] for w in viraal.verbeter_namen(woorden, list(namen), viraal.lees_verbeter(verbeter)))

    def test_naam_die_hetzelfde_klinkt(self):
        self.assertEqual(self.verbeter("Kom, Tadik! Waar is Annah?", ["Tadek", "Anne"]), "Kom, Tadek! Waar is Anne?")

    def test_schrijfwijze_van_de_lijst(self):
        self.assertEqual(self.verbeter("Wij zijn PlayingParentsNL.", ["playingparentsnl"]), "Wij zijn playingparentsnl.")

    def test_gewone_woorden_blijven(self):
        self.assertEqual(self.verbeter("Dadelijk komt de boter en tarwe.", ["Tadek", "Bater", "Tarwo"]),
                         "Dadelijk komt de boter en tarwe.")
        self.assertEqual(self.verbeter("Boten varen weg.", ["Botan"]), "Boten varen weg.")
        self.assertEqual(self.verbeter(zin("Boten varen weg.", 0.3), ["Botan"]), "Botan varen weg.")

    def test_andere_naam_blijft(self):
        self.assertEqual(self.verbeter("Daar is Tarek.", ["Tadek"]), "Daar is Tarek.")

    def test_fout_is_goed(self):
        self.assertEqual(self.verbeter("Hoi tarek, waar is nick zo?", [], "Tarek=Tadek;nick zo=Nixo; =x;y="),
                         "Hoi Tadek, waar is Nixo?")
        w = viraal.verbeter_namen(zin("is nick zo daar"), [], viraal.lees_verbeter("nick zo=Nixo"))
        self.assertEqual((w[1]["s"], w[1]["e"], len(w)), (0.3, 0.8, 3))

    def test_zonder_lijst_verandert_er_niets(self):
        self.assertEqual(self.verbeter("Hoi Tarek. ... Ja!"), "Hoi Tarek. ... Ja!")


class ZekereZinnen(unittest.TestCase):
    def test_slecht_verstane_zin_gaat_eruit(self):
        w = zin("Kijk uit daar!", 0.9) + zin("Ook wel hoe maar.", 0.3, 5) + zin("Rennen!", 0.8, 9)
        uit, weg = viraal.zekere_zinnen(w)
        self.assertEqual((" ".join(x["w"] for x in uit), weg), ("Kijk uit daar! Rennen!", 1))

    def test_een_onzeker_klein_woord_is_geen_reden(self):
        w = zin("Ik ga gewoon rennen.")
        w[0]["p"] = 0.2
        self.assertEqual(viraal.zekere_zinnen(w)[1], 0)

    def test_zonder_zekerheid_blijft_alles(self):
        self.assertEqual(viraal.zekere_zinnen([{"w": "Hoi.", "s": 0, "e": 1}])[1], 0)
        self.assertEqual(viraal.zekere_zinnen([]), ([], 0))

    def test_los_streepje_gaat_weg(self):
        uit, weg = viraal.zekere_zinnen(zin("- Wat doen we daar?"))
        self.assertEqual((uit[0]["w"], weg), ("Wat", 0))


class WensenVanDeStreamer(unittest.TestCase):
    """Wat je bij het keuren typte: sneller beginnen, meer aanloop, eerder of later stoppen."""

    def setUp(self):
        # 60 s: praten van 5 tot 45 s, een lach op 25-27 s.
        self.sp = [50 <= i < 450 and i % 40 < 36 for i in range(600)]
        self.interesse = [1.0 if 250 <= i < 270 else (0.15 if s else 0.0) for i, s in enumerate(self.sp)]

    def kies(self, **k):
        return viraal.kies_stuk(self.interesse, self.sp, (250, 270), True, 580, 100, **k)

    def test_zonder_wens_verandert_er_niets(self):
        self.assertEqual(self.kies(), self.kies(aanloop=0, nasleep=viraal.NASLEEP, voor=0, na=0))

    def test_sneller_beginnen_en_meer_aanloop(self):
        gewoon = self.kies()
        self.assertGreaterEqual(self.kies(aanloop=30)["start"], 250 - 30 - 1)
        self.assertLessEqual(self.kies(aanloop=30)["start"], 250)
        self.assertLess(self.kies(voor=40)["start"], gewoon["start"])

    def test_eerder_en_later_stoppen(self):
        gewoon = self.kies()
        self.assertLess(self.kies(nasleep=10)["eind"], gewoon["eind"])
        self.assertGreater(self.kies(na=40)["eind"], gewoon["eind"])

    def test_de_grenzen_blijven_gelden(self):
        p = viraal.kies_stuk(self.interesse, self.sp, (250, 270), True, 150, 100, voor=40, na=40)
        teaser = p["teaser"][1] - p["teaser"][0] if p["teaser"] else 0
        self.assertLessEqual(p["eind"] - p["start"] + teaser, 150)
        self.assertGreaterEqual(p["start"], 0)
        self.assertLessEqual(p["eind"], 600)


class LevendigeStukken(unittest.TestCase):
    def test_korte_gaten_horen_bij_elkaar(self):
        rij = [0.0] * 60
        for i in (10, 11, 18, 45):
            rij[i] = 0.6
        self.assertEqual(viraal.levendige_stukken(rij), [(10, 19), (45, 46)])
        self.assertEqual(viraal.levendige_stukken([0.1] * 50), [])


class StukAanpassen(unittest.TestCase):
    """Opnieuw maken met een opmerking: het stuk van de vorige versie langer, korter of verschoven (pas_aan)."""
    def setUp(self):
        # 100 s: praten van 10 tot 90 s met pauzes, het hoogtepunt op 40 s, na 60 s wordt er nog gelachen.
        self.sp = [100 <= i < 900 and i % 40 < 34 for i in range(1000)]
        self.interesse = [1.0 if 390 <= i < 410 or 620 <= i < 640 else (0.1 if s else 0.0) for i, s in enumerate(self.sp)]

    def pas(self, **k):
        return viraal.pas_aan(self.interesse, self.sp, (300, 550), 400, **k)

    def test_niets_gevraagd_niets_veranderd(self):
        self.assertEqual(self.pas(), (300, 550))

    def test_langer_gaat_naar_waar_nog_iets_gebeurt(self):
        s, e = self.pas(doel=370)
        self.assertGreaterEqual(e, 640)                         # de lach op 62 s zit erin
        self.assertGreaterEqual(e - s, 355)

    def test_na_en_voor(self):
        s, e = self.pas(doel=350, kant="na")
        self.assertEqual(s, 300)
        self.assertGreaterEqual(e, 640)
        s, e = self.pas(doel=350, kant="voor")
        self.assertEqual(e, 550)
        self.assertLessEqual(s, 215)

    def test_doorlopen_tot_het_gesprek_stopt(self):
        self.assertGreater(self.pas(doel=350, kant="na", door=80)[1], self.pas(doel=350, kant="na")[1])

    def test_seconden_eraf(self):
        s, e = self.pas(voor=-40)
        self.assertTrue(330 <= s <= 350 and e == 550, (s, e))
        s, e = self.pas(na=-50)
        self.assertTrue(s == 300 and 490 <= e <= 512, (s, e))

    def test_korter_houdt_het_hoogtepunt(self):
        s, e = self.pas(doel=150)
        self.assertTrue(s <= 400 < e and 130 <= e - s <= 160, (s, e))

    def test_niet_buiten_de_opname_en_niet_te_lang(self):
        s, e = self.pas(doel=950, maxf=580)
        self.assertLessEqual(e - s, 580)
        self.assertTrue(0 <= s <= 400 < e <= 1000)
        s, e = viraal.pas_aan(self.interesse, self.sp, (900, 1000), None, doel=300, kant="na")
        self.assertTrue(e == 1000 and s <= 705, (s, e))         # erna is er niets meer: dan ervoor


@unittest.skipUnless(HEEFT_NUMPY, "numpy ontbreekt")
class OnderwerpInDeClip(unittest.TestCase):
    """Langer en nieuwe clips volgen het onderwerp van het gesprek; bij "saai filmpje" denkt Kliplab zelf na."""
    REGELS = ["Pak je wapen, de vijand komt eraan.", "Mijn munitie is op.", "Schiet dan met het andere wapen.",
              "De kerstboom is omgevallen.", "Wie heeft de kerstboom omgegooid?", "De kat zat bovenin de boom.",
              "Alle ballen van de kerstboom zijn kapot.", "Moeten we dan een nieuwe kerstboom kopen?", "Ja, een boom zonder kat.",
              "De vijand schiet weer met granaten!", "Ren naar de helikopter!", "De soldaat heeft een zwaar wapen."]

    def setUp(self):
        self.ow, self.k = viraal.onderwerp_kennis()
        self.assertIsNotNone(self.k)
        self.w, self.z, t = [], [], 5.0
        for i, r in enumerate(self.REGELS):
            t += 1.5 if i in (3, 9) else 0.5
            a = t
            for x in r.split():
                self.w.append({"w": x, "s": round(t, 2), "e": round(t + 0.35, 2), "p": 0.9})
                t += 0.4
            self.z.append((int(a * 10), int(t * 10)))
        self.n = int(t * 10) + 50

    def an(self, *lach):
        it = [0.0] * self.n
        for a, b in lach:
            it[a:b] = [0.8] * (b - a)
        sp = gepraat(self.n, *self.z)
        return {"interesse": it, "sp": sp, "laag": [0.0] * self.n, "hoog": [0.0] * self.n}

    def test_heel_onderwerp(self):
        kern = (self.z[5][0], self.z[6][1])
        r = viraal.heel_onderwerp(self.ow, self.k, self.w, kern, "vrij", 600, self.n)
        self.assertIn(r["start"], (self.z[3][0] - 2, self.z[3][0], self.z[4][0] - 2))      # hoogstens een zin ernaast
        self.assertAlmostEqual(r["eind"], self.z[8][1], delta=6)
        self.assertTrue(r["af"])
        self.assertIn("kerstboom", r["over"])
        na = viraal.heel_onderwerp(self.ow, self.k, self.w, kern, "na", 600, self.n)
        self.assertEqual((na["start"], na["eind"]), (kern[0], r["eind"]))
        krap = viraal.heel_onderwerp(self.ow, self.k, self.w, kern, "vrij", kern[1] - kern[0] + 30, self.n)
        self.assertFalse(krap["af"])
        self.assertLessEqual(krap["eind"] - krap["start"], kern[1] - kern[0] + 30)

    def test_nieuwe_clip_stopt_als_het_onderwerp_klaar_is(self):
        an = self.an((self.z[5][0], self.z[5][0] + 10))
        plan = {"start": self.z[4][0], "eind": self.z[7][0], "teaser": None, "piek": self.z[5][0] + 5, "keuze": "direct", "kracht": 0.8}
        p = viraal.rond_af(self.ow, self.k, plan, self.w, an["interesse"], 600)
        self.assertEqual(p["start"], plan["start"])                 # begint al vlak voor het hoogtepunt
        self.assertAlmostEqual(p["eind"], self.z[8][1], delta=6)
        self.assertEqual(viraal.rond_af(self.ow, self.k, plan, self.w, an["interesse"], 600, 0, 0)["eind"], plan["eind"])
        self.assertLessEqual(viraal._lengte(viraal.rond_af(self.ow, self.k, plan, self.w, an["interesse"], 100)), 100)

    def test_saai_begin_gaat_eraf(self):
        an = self.an((self.z[8][0], self.z[9][0]))
        oud = (self.z[1][0], self.z[8][1] + 4)
        s, e, red = viraal.denk_na(an, self.w, oud, 600)
        self.assertGreater(s, oud[0] + 15, red)
        self.assertTrue(any(r.startswith("begin:") for r in red), red)

    def test_niets_beters_dan_blijft_het_stuk(self):
        an = self.an((self.z[3][0], self.z[8][1] + 4))
        oud = (self.z[3][0], self.z[8][1] + 4)
        self.assertEqual(viraal.denk_na(an, self.w, oud, 600), (oud[0], oud[1], []))

    def test_sterker_stuk_vlakbij(self):
        an = self.an((self.z[10][0], self.z[11][1]))
        s, e, red = viraal.denk_na(an, self.w, (self.z[3][0], self.z[8][1]), 600)
        self.assertTrue(s < self.z[11][0] and e > self.z[10][1], (s, e, red))
        self.assertEqual(red, ["ander"])

    def test_zonder_woorden(self):
        an = self.an()
        self.assertEqual(viraal.denk_na(an, [], (50, 200), 600)[2], [])
        self.assertIsNone(viraal.heel_onderwerp(self.ow, self.k, [], (50, 200), "vrij", 600, self.n))


class TestOpening(unittest.TestCase):
    """Drie openingen (leren.ps1): eerst het hoogtepunt, of beginnen vlak voor het moment."""
    def plan(self, a, b, **k):
        return viraal.kies_stuk(bult(600, a, b), [0.0] * 600, **k)

    def test_direct_begint_vlak_voor_het_moment(self):
        for a, b in ((300, 330), (40, 70)):
            p = self.plan(a, b, opening="direct")
            self.assertIsNone(p["teaser"])
            self.assertLessEqual(p["begin_moment"] - p["start"], 20)
            self.assertGreaterEqual(p["eind"] - p["start"], 100)
            self.assertEqual(viraal.welke_opening(p), "direct")

    def test_hoogtepunt_ook_als_het_moment_vroeg_is(self):
        p = self.plan(50, 80, opening="hoogtepunt")
        self.assertIsNotNone(p["teaser"])
        self.assertEqual(viraal.welke_opening(p), "hoogtepunt")
        # Begint het verhaal toch al vlak voor het hoogtepunt, dan zou je hetzelfde twee keer zien.
        q = self.plan(5, 25, opening="hoogtepunt")
        self.assertIsNone(q["teaser"])
        self.assertEqual(viraal.welke_opening(q), "direct")

    def test_zonder_hoogtepunt_geen_opening(self):
        p = viraal.kies_stuk([0.05] * 600, [0.0] * 600, opening="direct")
        self.assertEqual(viraal.welke_opening(p), "")

    def test_zin_schuift_het_begin_bij_direct_maar_weinig(self):
        w = [{"w": "Dit", "s": 26.0, "e": 26.5}, {"w": "duurt", "s": 26.6, "e": 29.0}, {"w": "lang.", "s": 29.1, "e": 30.0}]
        plan = {"start": 288, "eind": 400, "teaser": None, "piek": 310, "begin_moment": 300, "keuze": "direct"}
        self.assertEqual(viraal.op_zinnen(plan, w, 580, 600, 15)["start"], 288)
        self.assertLess(viraal.op_zinnen(plan, w, 580, 600)["start"], 288)


def ww(tekst, s, p=0.95, stap=0.4):
    return [{"w": t, "s": round(s + i * stap, 2), "e": round(s + i * stap + 0.35, 2), "p": p} for i, t in enumerate(tekst.split())]


class Sporen(unittest.TestCase):
    def test_lees_sporen(self):
        self.assertEqual(viraal.lees_sporen("3|1=Sam|2=Lisa"), (3, [(1, "Sam"), (2, "Lisa")]))
        for fout in ("", "3", "2|2=Sam", "x|1=Sam", "3|0=Sam", "3|a=Sam", None):
            self.assertEqual(viraal.lees_sporen(fout), (0, []), fout)

    def test_samenvoegen_op_volgorde_met_wie(self):
        w = viraal.voeg_samen([(1, ww("Waar ga je heen?", 1)), (2, ww("Naar de winkel.", 3))], ww("Waar ga je heen?", 1.05) + ww("Hallo jongens.", 8))
        self.assertEqual(" ".join(v["w"] for v in w), "Waar ga je heen? Naar de winkel. Hallo jongens.")
        self.assertEqual([v.get("wie") for v in w], [1] * 4 + [2] * 3 + [None] * 2)      # Discord blijft, dubbel is weg

    def test_door_elkaar_praten_blijft_leesbaar(self):
        w = viraal.voeg_samen([(1, ww("Ik loop nu gewoon even naar die auto toe.", 1)), (2, ww("Ja ja.", 2))], [])
        self.assertEqual({v["wie"] for v in w}, {1})                                      # de lange zin wint
        w = viraal.voeg_samen([(1, ww("Kijk uit daar links.", 1)), (2, ww("Waar dan precies jongen?", 2.4))], [])
        self.assertEqual(len(w), 8)
        self.assertTrue(all(a["e"] <= b["s"] + 0.001 for a, b in zip(w, w[1:])), w)       # nooit terug in de tijd

    def test_iemand_anders_is_een_nieuwe_zin(self):
        w = [dict(v, wie=1) for v in ww("ga jij", 1)] + [dict(v, wie=2) for v in ww("nee jij", 1.8)]
        self.assertEqual(len(viraal.zinnen(w)), 2)

    def test_tweede_mening(self):
        w = ww("Waar rijdt die tank?", 1, 0.6) + ww("Hij eet een fiets.", 4, 0.6) + ww("Dit is zeker.", 7, 0.95)
        uit = viraal.tweede_mening(w, ww("Waar rijdt die tank", 1.1) + ww("We gaan naar boven", 4) + ww("heel iets anders", 7))
        self.assertEqual(" ".join(v["w"] for v in viraal.zekere_zinnen(uit)[0]), "Waar rijdt die tank? Dit is zeker.")

    def test_zonder_sporen_en_zonder_twijfel_een_keer_luisteren(self):
        keer = []

        def nep(x, model, taal, prompt):
            keer.append(model)
            viraal.ECHT_GEZEGD[:] = [(v["s"], v["w"]) for v in ww("Dit is zeker.", 1)]
            return ww("Dit is zeker.", 1)
        a = types.SimpleNamespace(model="large-v3", taal="nl", prompt="")
        w, m = viraal.hoor_alles([0], [], a, nep)
        self.assertEqual((keer, m, len(w), len(viraal.ECHT_GEZEGD)), (["large-v3"], "large-v3", 3, 3))
        self.assertFalse(any("wie" in v for v in w))


@unittest.skipUnless(HEEFT_NUMPY and FFMPEG, "numpy of ffmpeg ontbreekt")
class SporenGeluid(unittest.TestCase):
    def test_overspraak_gaat_eruit(self):
        sr = viraal.SR
        t = np.arange(4 * sr) / sr
        a = np.where(t < 2, np.sin(2 * np.pi * 300 * t), 0).astype(np.float32)
        b = np.where(t >= 2, 0.3 * np.sin(2 * np.pi * 700 * t), 0).astype(np.float32)     # praat zachter
        x, y = viraal.zonder_overspraak([a + 0.2 * b, b + 0.05 * a])
        self.assertGreater(np.abs(x[sr // 2:sr]).max(), 0.9)
        self.assertEqual(np.abs(x[3 * sr:]).max(), 0)
        self.assertEqual(np.abs(y[:sr]).max(), 0)
        self.assertGreater(np.abs(y[3 * sr:]).max(), 0.25)

    def test_leest_het_goede_spoor(self):
        with tempfile.TemporaryDirectory() as m:
            pad = os.path.join(m, "x.mkv")
            subprocess.run([FFMPEG, "-v", "error", "-f", "lavfi", "-i", "sine=300:d=2", "-f", "lavfi", "-i", "sine=900:d=2",
                            "-map", "0", "-map", "1", pad], check=True)
            self.assertEqual(viraal.tel_sporen(FFMPEG, pad), 2)
            for nr, toon in ((0, 300), (1, 900)):
                x = viraal.lees_geluid(FFMPEG, pad, 0, 1, nr)
                self.assertAlmostEqual(np.abs(np.fft.rfft(x)).argmax() * viraal.SR / len(x), toon, delta=5)


class Roepen(unittest.TestCase):
    def test_roep_cijfer_alleen_in_het_gekozen_stuk(self):
        it = [0.0] * 300
        it[100:130] = [1.0] * 30
        ruw = [("NEE!", 10.5, 0.9), ("wat?!", 11.5, 0.9), ("lekker", 12.0, 0.9)]
        self.assertGreater(viraal.roep_cijfer(ruw, it, {"start": 50, "eind": 200}), 0.5)
        self.assertEqual(viraal.roep_cijfer(ruw, it, {"start": 150, "eind": 300}), 0)      # de uitroep valt buiten de clip
        self.assertEqual(viraal.roep_cijfer(ruw, [0.0] * 300, {"start": 50, "eind": 200}), 0.2)    # niet hard: telt nauwelijks


if __name__ == "__main__":
    unittest.main(verbosity=2)
