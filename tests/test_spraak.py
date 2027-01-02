#!/usr/bin/env python3
"""Tests van spraak.py (spraakcommando "Kliplab, clip dat"): klanken vergelijken, OBS (nagemaakt) en de opdrachten.
Zonder microfoon en zonder spraakmodel; het echte model wordt in de Tests-workflow op Windows geprobeerd."""
import base64, hashlib, json, os, socket, struct, sys, tempfile, threading, time, types, unittest
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Kliplab", "app"))
import spraak as S

# Wat het model echt schreef bij ingesproken zinnen (7 stemmen) en bij echte streamclips.
WEL = ["gliplapklibdat", "klipaklipdat", "kliplapkliptat", "gliplapkliptat", "libklapklipdat", "klipalkliptat"]
NIET = ["kliplapisendloikpogam", "kliplapmakdaklipsfanjastrim", "klibdalt", "wiDdatklipa", "goletlakita", "pipalDat",
        "tiklakdet", "kobalput", "kekalikled", "dpabliNbat", "kaliklaniklas", "kliplapwatfinjeidafan", ""]


def zet(pad, wat):
    with open(pad, "w", encoding="utf-8") as f: json.dump(wat, f)


def lees(pad):
    with open(pad, encoding="utf-8") as f: return json.load(f)


class Klanken(unittest.TestCase):
    def test_klank(self):
        self.assertEqual("".join(S.klank(t) for t in "K L IH1 P L AH1 P DH AE1 T".split()), "kliplapDat")
        self.assertEqual(S.klank("\u01d0"), "?")

    def test_wel(self):
        for k in WEL:
            self.assertTrue(S.beoordeel(k)[0], (k, S.beoordeel(k)))
            r = S.beoordeel("wiDorat" + k)
            self.assertTrue(r[0] and 5 <= r[2] <= 8, (k, r))      # het commando begint na het gewone praten

    def test_niet(self):
        for k in NIET:
            self.assertFalse(S.beoordeel(k)[0], (k, S.beoordeel(k)))


class NepHerkenner:
    """Geeft de klanken uit een lijst [(tijd, teken)] terug zodra het geluid zo ver is."""
    def __init__(self, lijst): self.lijst, self.stromen = lijst, 0
    def create_stream(self):
        self.stromen += 1
        h = self
        class St:
            n = 0; nul = None
            def accept_waveform(s, sr, x): s.n += len(x)
        st = St(); st.begin = getattr(self, "klok", 0.0)
        return st
    def is_ready(self, s): return False
    def _w(self, s): return [(t - s.begin + .2, k) for t, k in self.lijst if s.begin <= t and t - s.begin + .2 <= s.n / S.SR]
    def tokens(self, s): return [k for _, k in self._w(s)]
    def timestamps(self, s): return [t for t, _ in self._w(s)]


def zeg(begin, tekst="K L IH1 P L AH1 P K L IH1 P D AH1 T"):
    return [(begin + i * .08, k) for i, k in enumerate(tekst.split())]


class Luisteren(unittest.TestCase):
    def voer(self, lijst, seconden):
        import numpy as np
        h = NepHerkenner(lijst); o = S.Oor(h); uit = []
        for i in range(int(seconden * 10)):
            h.klok = i / 10 + .1
            uit += [(round(i / 10 + .1, 1),) + r for r in o.voer(np.full(1600, .1, np.float32))]
        return uit, h

    def test_een_keer(self):
        uit, _ = self.voer(zeg(3.0) + zeg(20.0), 30)
        self.assertEqual([u[1] for u in uit], [True, True])
        self.assertAlmostEqual(uit[0][3], 3.0, delta=.05)
        self.assertLess(uit[0][0], 5.0)

    def test_herhaald(self):
        half = "K L IH1 P L AH1 P K L IH1 P"               # net niet goed genoeg
        self.assertFalse(S.beoordeel("".join(S.klank(t) for t in half.split()))[0])
        uit, _ = self.voer(zeg(3.0, half) + zeg(8.0, half), 14)
        self.assertEqual([u[1] for u in uit], [False, True])
        self.assertAlmostEqual(uit[1][3], 3.0, delta=.05)          # de clip eindigt voor de eerste keer
        uit, _ = self.voer(zeg(3.0, half) + zeg(30.0, half), 36)
        self.assertEqual([u[1] for u in uit], [False, False])

    def test_geheugen(self):
        _, h = self.voer([], 130)
        self.assertGreaterEqual(h.stromen, 5)                      # begint in stiltes steeds opnieuw


class NepObs(threading.Thread):
    """Een OBS-WebSocket (protocol 5) met wachtwoord."""
    def __init__(self, antwoorden, wachtwoord="geheim"):
        super().__init__(daemon=True)
        self.a, self.w, self.gevraagd, self.nu = antwoorden, wachtwoord, [], None
        self.s = socket.socket(); self.s.bind(("127.0.0.1", 0)); self.s.listen(5); self.poort = self.s.getsockname()[1]
        self.start()

    def run(self):
        while True:
            try: c, _ = self.s.accept()
            except OSError: return
            self.nu = c
            try: self.praat(c)
            except (OSError, ConnectionError): pass
            c.close()

    def dicht(self):
        """OBS gaat dicht: niemand kan meer verbinden, en de verbinding die er was valt weg."""
        for s in (self.s, self.nu):
            try: s.shutdown(socket.SHUT_RDWR)
            except (OSError, AttributeError): pass
            if s: s.close()

    def lees(self, c):
        def n(k):
            b = b""
            while len(b) < k:
                d = c.recv(k - len(b))
                if not d: raise ConnectionError()
                b += d
            return b
        h = n(2); l = h[1] & 127
        if l == 126: l = struct.unpack("!H", n(2))[0]
        m = n(4); d = bytes(x ^ m[i % 4] for i, x in enumerate(n(l)))
        return h[0] & 15, d

    def stuur(self, c, o, knip=False):
        d = json.dumps(o).encode()
        k = bytes([0x81, len(d)]) if len(d) < 126 else struct.pack("!BBH", 0x81, 126, len(d))
        if knip:                                                    # in losse stukjes, met een ping ertussen
            c.sendall(b"\x89\x02hi"); c.sendall((k + d)[:3]); time.sleep(.05); c.sendall((k + d)[3:])
        else: c.sendall(k + d)

    def praat(self, c):
        b = b""
        while b"\r\n\r\n" not in b: b += c.recv(4096)
        c.sendall(b"HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\n\r\n")
        self.stuur(c, {"op": 0, "d": {"authentication": {"salt": "zout", "challenge": "vraag"}}})
        _, d = self.lees(c); d = json.loads(d)
        g = base64.b64encode(hashlib.sha256((self.w + "zout").encode()).digest()).decode()
        if d["d"].get("authentication") != base64.b64encode(hashlib.sha256((g + "vraag").encode()).digest()).decode():
            c.sendall(b"\x88\x02\x0f\xa9"); return
        self.stuur(c, {"op": 2, "d": {}})
        while True:
            op, d = self.lees(c)
            if op != 1: continue
            d = json.loads(d)["d"]; t = d["requestType"]; self.gevraagd.append(t)
            r = self.a.get(t)
            if callable(r): r = r(d.get("requestData"))
            self.stuur(c, {"op": 7, "d": {"requestId": d["requestId"], "requestStatus": {"result": r is not None}, "responseData": r}}, True)
            if t == "SaveReplayBuffer" and r is not None:
                self.stuur(c, {"op": 5, "d": {"eventType": "ReplayBufferSaved", "eventData": {"savedReplayPath": "D:/x/Replay 1.mp4"}}})


class Obs(unittest.TestCase):
    def test_wachtwoord(self):
        n = NepObs({"GetRecordStatus": {"outputActive": True}})
        o = S.Obs(n.poort, "geheim"); self.assertTrue(o.vraag("GetRecordStatus")["outputActive"]); self.assertIsNone(o.vraag("Bestaatniet")); o.dicht()
        with self.assertRaises(S.ObsFout): S.Obs(n.poort, "fout")

    def test_opdracht(self):
        with tempfile.TemporaryDirectory() as m:
            n = NepObs({"GetRecordStatus": {"outputActive": True, "outputDuration": 600000}, "GetReplayBufferStatus": {"outputActive": True}, "SaveReplayBuffer": {}})
            o = S.Obs(n.poort, "geheim"); t = time.time()
            r = S.bewaar_clip(o, m, t - 2, t - .5)
            self.assertEqual(r["replay"], "D:/x/Replay 1.mp4"); self.assertAlmostEqual(r["opname_sec"], 598, delta=.5); self.assertAlmostEqual(r["replay_bewaard"], t, delta=1)
            f = os.listdir(m); self.assertEqual(len(f), 1); self.assertRegex(f[0], r"^opdracht \d{4}-\d\d-\d\d \d\d-\d\d-\d\d\.json$")
            n = NepObs({"GetRecordStatus": {"outputActive": False}, "GetReplayBufferStatus": None})
            self.assertIsNone(S.bewaar_clip(S.Obs(n.poort, "geheim"), m, t, t)); self.assertEqual(len(os.listdir(m)), 1)

    def test_microfoons(self):
        inst = {"Mic": "{a}", "Mic 2": "{b}", "Dubbel": "{a}", "Weg": "{z}", "Std": "default"}
        n = NepObs({"GetInputList": {"inputs": [{"inputName": k} for k in inst]},
                    "GetInputSettings": lambda d: {"inputSettings": {"device_id": inst[d["inputName"]]}},
                    "GetInputPropertiesListPropertyItems": {"propertyItems": [{"itemName": "Microfoon (Arctis)", "itemValue": "{a}"}, {"itemName": "Microfoon (USB)", "itemValue": "{b}"}]}})
        self.assertEqual(S.obs_microfoons(S.Obs(n.poort, "geheim")), ["Microfoon (Arctis)", "Microfoon (USB)", ""])
        api = [{"name": "MME"}, {"name": "Windows WASAPI"}]
        app = [{"name": "Microfoon (Arctis)", "hostapi": 0, "max_input_channels": 1}, {"name": "Microfoon (Arctis)", "hostapi": 1, "max_input_channels": 0},
               {"name": "Microfoon (Arctis)", "hostapi": 1, "max_input_channels": 1}]
        self.assertEqual(S.kies_apparaat(app, api, "Microfoon (Arctis)"), 2); self.assertIsNone(S.kies_apparaat(app, api, "")); self.assertIsNone(S.kies_apparaat(app, api, "Iets anders"))


class Lus:
    """Draait luister() in het klein: nagemaakte OBS en microfoon, en een klok die 10 keer zo snel loopt."""
    def __init__(self, antwoorden, lijst):
        self.n = NepObs(antwoorden); self.open, self.uit, self.piep = [], [], []
        self.h = NepHerkenner(lijst)

    def __enter__(self):
        import numpy as np
        zelf = self
        class Stroom:
            def __init__(s, callback, **k): s.cb, s.active = callback, True; zelf.open.append(s)
            def start(s): threading.Thread(target=s.loop, daemon=True).start()
            def loop(s):
                while s.active: s.cb(np.full((1600, 1), .1, np.float32), 1600, None, None); time.sleep(.02)   # 5 keer zo snel
            def close(s): s.active = False
        sd = types.ModuleType("sounddevice"); sd.InputStream = Stroom; sd._terminate = sd._initialize = lambda: None
        sd.query_devices = sd.query_hostapis = lambda *a: []
        self.oud = sys.modules.get("sounddevice"), S.maak_herkenner, S.geluidje
        sys.modules["sounddevice"] = sd; S.maak_herkenner = lambda m: self.h; S.geluidje = self.piep.append
        slaap = time.sleep; self.mono = monotoon = time.monotonic; t0 = monotoon()
        S.time = types.SimpleNamespace(**{k: getattr(time, k) for k in ("time", "strftime", "localtime")}, sleep=lambda s: slaap(min(s, .05)), monotonic=lambda: t0 + (monotoon() - t0) * 10)
        self.tmp = tempfile.TemporaryDirectory(); m = self.tmp.name
        self.cfg, self.map = os.path.join(m, "i.json"), os.path.join(m, "Spraak"); obs = os.path.join(m, "obs.json")
        zet(self.cfg, {"SpraakClip": True}); zet(obs, {"server_enabled": True, "server_port": self.n.poort, "auth_required": True, "server_password": "geheim"})
        a = types.SimpleNamespace(map=self.map, instellingen=self.cfg, obs=obs, model="")
        self.d = threading.Thread(target=lambda: self.uit.append(S.bewaakt(a)), daemon=True); self.d.start()
        return self

    def __exit__(self, *x):
        zet(self.cfg, {"SpraakClip": False}); self.d.join(15)
        S.time = time; sd, S.maak_herkenner, S.geluidje = self.oud
        if sd: sys.modules["sounddevice"] = sd
        else: del sys.modules["sounddevice"]
        self.n.dicht(); self.tmp.cleanup()

    def st(self): return lees(os.path.join(self.map, "status.json"))
    def opdrachten(self): return [f for f in os.listdir(self.map) if f.startswith("opdracht")]
    def wacht(self, f, s=15):
        e = self.mono() + s
        while self.mono() < e:
            try:
                if f(): return True
            except (OSError, ValueError): pass
            time.sleep(.05)
        return False


def nep_antwoorden(stand, **meer):
    def zet_rb(aan):
        def f(d): stand["rb"] = aan; return {}
        return f
    return dict({"GetRecordStatus": lambda d: {"outputActive": stand["rec"], "outputDuration": 90000}, "GetStreamStatus": {"outputActive": False},
                 "GetReplayBufferStatus": lambda d: {"outputActive": stand["rb"]}, "StartReplayBuffer": zet_rb(True), "StopReplayBuffer": zet_rb(False),
                 "SaveReplayBuffer": {}, "GetInputList": {"inputs": []},
                 "GetProfileParameter": lambda d: {"parameterValue": {"Mode": "Simple", "RecRBTime": str(stand.get("sec", 60))}.get(d["parameterName"])}}, **meer)


class Alles(unittest.TestCase):
    """De hele lus: OBS neemt op, de replaybuffer gaat aan, je zegt het commando, en als je stopt met streamen gaat de microfoon dicht."""
    def test_lus(self):
        stand = {"rec": False, "rb": False}
        with Lus(nep_antwoorden(stand), zeg(4.0)) as l:
            self.assertTrue(l.wacht(lambda: l.st()["toestand"] == "wacht")); self.assertFalse(l.open)      # niet live: microfoon dicht
            stand["rec"] = True
            self.assertTrue(l.wacht(lambda: l.st()["toestand"] == "luistert"), l.st()); self.assertTrue(stand["rb"])
            self.assertNotIn("hooguit", l.st()["tekst"])
            self.assertTrue(l.wacht(lambda: l.st()["clips"] == 1), l.st())
            self.assertEqual(len(l.opdrachten()), 1); self.assertEqual(l.piep, [True])
            stand["rec"] = False
            self.assertTrue(l.wacht(lambda: l.st()["toestand"] == "wacht")); self.assertFalse(any(s.active for s in l.open))
            self.assertTrue(l.wacht(lambda: not stand["rb"]), "de replaybuffer die Kliplab aanzette bleef na de stream lopen")
            zet(l.cfg, {"SpraakClip": False})
            l.d.join(10); self.assertEqual(l.uit, [0])

    def test_eigen_replaybuffer_blijft(self):
        stand = {"rec": True, "rb": True}
        with Lus(nep_antwoorden(stand), []) as l:
            self.assertTrue(l.wacht(lambda: l.st()["toestand"] == "luistert"), l.st())
            stand["rec"] = False
            self.assertTrue(l.wacht(lambda: l.st()["toestand"] == "wacht")); time.sleep(.3)
            self.assertNotIn("StopReplayBuffer", l.n.gevraagd)          # die zette de streamer zelf aan

    def test_korte_replaybuffer(self):
        with Lus(nep_antwoorden({"rec": True, "rb": True, "sec": 20}), []) as l:
            self.assertTrue(l.wacht(lambda: l.st()["toestand"] == "luistert"), l.st())
            self.assertRegex(l.st()["tekst"], "hooguit 17 seconden.*replaybuffer")

    def test_obs_valt_weg_bij_het_bewaren(self):
        keer = []
        def bewaar(d):
            keer.append(1); l.h.lijst = []                               # je zegt het maar een keer
            if len(keer) == 1: raise ConnectionError()                  # de verbinding valt precies nu weg
            return {}
        with Lus(nep_antwoorden({"rec": True, "rb": True}, SaveReplayBuffer=bewaar), zeg(4.0)) as l:
            self.assertTrue(l.wacht(lambda: l.st().get("clips") == 1), "het commando was weg")
            self.assertEqual((len(keer), len(l.opdrachten()), l.piep), (2, 1, [True]))

    def test_obs_weg_na_commando(self):
        def bewaar(d): l.h.lijst = []; l.n.dicht(); raise ConnectionError()
        with Lus(nep_antwoorden({"rec": True, "rb": True}, SaveReplayBuffer=bewaar), zeg(4.0)) as l:
            echt = S.OPNIEUW; S.OPNIEUW = 1.0
            try: self.assertTrue(l.wacht(lambda: l.piep == [False]), "geen lage toon: je denkt dat de clip er is")
            finally: S.OPNIEUW = echt
            self.assertEqual(l.opdrachten(), [])

    def test_obs_dicht_is_geen_fout(self):
        with Lus(nep_antwoorden({"rec": True, "rb": True}), []) as l:
            self.assertTrue(l.wacht(lambda: l.st()["toestand"] == "luistert"), l.st())
            l.n.dicht()                                                 # je sluit OBS na de stream
            l.d.join(20); self.assertEqual(l.uit, [0]); self.assertEqual(l.st()["toestand"], "uit"); self.assertFalse(any(s.active for s in l.open))

    def test_onderdelen_kapot_tijdens_luisteren(self):
        """Een kapot spraakmodel leek een fout van OBS: Kliplab bleef stil opnieuw verbinden."""
        def kapot(m): raise ValueError("model")
        with Lus(nep_antwoorden({"rec": False, "rb": True}), []) as l:
            S.maak_herkenner = kapot
            self.assertTrue(l.wacht(lambda: l.st()["toestand"] == "wacht")); l.n.a["GetRecordStatus"] = {"outputActive": True, "outputDuration": 0}
            l.d.join(15); self.assertFalse(l.d.is_alive()); self.assertEqual(l.uit, [5])
            self.assertEqual(l.st()["toestand"], "fout"); self.assertIn("onderdelen", l.st()["tekst"])
            self.assertFalse(any(s.active for s in l.open))


class Stuk(unittest.TestCase):
    """Stopt het luisteren door een fout, dan staat de reden klaar voor de clip-hulp."""
    def draai(self, luister):
        echt = S.luister
        with tempfile.TemporaryDirectory() as m:
            S.luister = luister or echt
            try: code = S.bewaakt(types.SimpleNamespace(map=os.path.join(m, "Spraak"), instellingen="", obs="", model=""))
            finally: S.luister = echt
            with open(os.path.join(m, "Spraak", "logboek.txt"), encoding="utf-8") as f: log = f.read()
            return code, lees(os.path.join(m, "Spraak", "status.json")), log

    def test_onverwachte_fout(self):
        def f(a): raise RuntimeError("iets\nraars")
        code, st, log = self.draai(f)
        self.assertEqual((code, st["toestand"]), (4, "fout")); self.assertIn("RuntimeError: iets raars", log); self.assertNotIn("raars", st["tekst"])
        self.assertLess(abs(st["tijd"] - time.time()), 5)

    def test_onderdeel_weg(self):
        oud = sys.modules.get("sounddevice"); sys.modules["sounddevice"] = None        # import geeft dan ImportError
        try: code, st, log = self.draai(None)
        finally:
            if oud: sys.modules["sounddevice"] = oud
            else: del sys.modules["sounddevice"]
        self.assertEqual(code, 5); self.assertIn("onderdelen", st["tekst"]); self.assertIn("sounddevice", log)


if __name__ == "__main__":
    unittest.main()
