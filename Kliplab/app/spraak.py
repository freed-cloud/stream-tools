#!/usr/bin/env python3
"""Kliplab - spraakcommando tijdens de stream: zeg "Kliplab, clip dat" en de laatste 30 seconden worden een clip.

Gebruik (start de clip-hulp zelf, zie spraak.ps1):
  python -E -P spraak.py --lib <map> --model <map> --map <Hulp\\Spraak> --instellingen <instellingen.json> --obs <config.json>
  python -E -P spraak.py --lib <map> --model <map> --test geluid.wav      (alleen kijken wat er herkend wordt)

Hoe het werkt:
  1. De microfoons die in OBS staan worden beluisterd, alleen als OBS streamt of opneemt. Alles gebeurt op deze pc:
     er gaat geen geluid naar internet en er wordt geen geluid bewaard.
  2. Een heel klein spraakmodel (6 MB) schrijft klanken uit ("k l i p l a p"), geen woorden. Dit programma vergelijkt
     die klanken met "Kliplab, clip dat". Een b die als p klinkt of een andere a is goed, een heel ander woord niet.
  3. Gehoord? Dan bewaart OBS zijn replaybuffer en komt er een opdracht (JSON) in de map. De clip-hulp knipt daarmee.
"""
import argparse, base64, hashlib, io, json, math, os, queue, re, socket, struct, sys, time, wave

SR = 16000
COMMANDO = "kliplapklipdat"      # "Kliplab, clip dat" in klanken (zie klank)
EERSTE, TWEEDE = COMMANDO[:7], COMMANDO[7:]
# Grenzen, gemeten op ingesproken zinnen en op echte streamclips (tests/test_spraak.py bewaakt het rekenwerk).
GRENS, GRENS_EERSTE, GRENS_TWEEDE = 0.30, 0.36, 0.32
BIJNA, BIJNA_TWEEDE = 0.36, 0.45                  # leek erop: alleen in het logboek, om later van te leren
HERHAAL = 12.0                   # twee keer iets dat erop leek binnen zoveel seconden: je herhaalde het, dus toch een clip
RUST = 8.0                       # seconden na een commando waarin een tweede niet telt
OPNIEUW = 25.0                   # valt OBS weg bij het bewaren, dan zoveel seconden lang opnieuw proberen
CLIP = 30                        # zo lang is een clip (zelfde als in spraak.ps1)

# ----------------------------------------------------------------------------- klanken vergelijken
# Het model kent Engelse klanken. Nederlandse klanken komen op de dichtstbijzijnde Engelse terecht; daarom gaan ze
# eerst naar een paar groepen, en kost een klank die erop lijkt minder dan een heel andere.
_KLINKER = {"IH": "i", "IY": "i", "EH": "e", "EY": "e", "AE": "a", "AA": "a", "AH": "a", "AO": "a", "AW": "a", "AY": "a",
            "OW": "o", "OY": "o", "UH": "u", "UW": "u", "ER": "u"}
_MEDE = {"DH": "D", "TH": "T", "HH": "h", "NG": "N", "SH": "S", "ZH": "S", "CH": "C", "JH": "J"}
_LIJKT = {"kg": .15, "pb": .15, "td": .15, "tD": .3, "dD": .2, "tT": .3, "dT": .4, "tC": .4, "dJ": .4, "kC": .5,
          "ie": .35, "ea": .4, "ao": .3, "au": .4, "eu": .5, "ou": .3, "iu": .5,
          "lr": .6, "lw": .4, "lu": .5, "lo": .6, "bv": .4, "pv": .5, "pf": .5, "bm": .5, "pm": .6, "bw": .5,
          "dn": .5, "dl": .6, "kt": .6, "pt": .6, "pk": .6, "gd": .6, "bd": .6, "gb": .6, "ts": .6, "gy": .6, "kh": .6}
_KOST = {}
for _p, _c in _LIJKT.items():
    _KOST[_p[0], _p[1]] = _KOST[_p[1], _p[0]] = _c
EXTRA, MIST = 0.6, 0.75          # een klank te veel, een klank te weinig


def klank(teken):
    """'IH1' -> 'i', 'DH' -> 'D', 'K' -> 'k'. Onbekend: '?'."""
    t = re.sub(r"\d", "", teken).strip().upper()
    if t in _KLINKER:
        return _KLINKER[t]
    return _MEDE.get(t) or (t.lower() if len(t) == 1 and "A" <= t <= "Z" else "?")


def kosten(doel, gehoord):
    """Hoe ver ligt `doel` van het best passende stuk van `gehoord`? Geeft (kosten per klank, begin, eind)."""
    n = len(doel)
    vorig = [i * MIST for i in range(n + 1)]
    begin = [0] * (n + 1)
    beste = (vorig[n], 0, 0)
    for j, c in enumerate(gehoord, 1):
        nu, nb = [0.0], [j]
        for i in range(1, n + 1):
            gelijk = 0.0 if doel[i - 1] == c else _KOST.get((doel[i - 1], c), 1.0)
            k, b = min((vorig[i - 1] + gelijk, begin[i - 1]), (vorig[i] + EXTRA, begin[i]), (nu[i - 1] + MIST, nb[i - 1]))
            nu.append(k)
            nb.append(b)
        vorig, begin = nu, nb
        if vorig[n] < beste[0]:
            beste = (vorig[n], begin[n], j)
    return beste[0] / n, beste[1], beste[2]


def beoordeel(klanken):
    """Zit "Kliplab, clip dat" in deze klanken? Geeft (raak, score, begin, eind); score 1.0 = lijkt er niet op. Beide helften moeten kloppen: anders
    zou "met Kliplab maak je..." ook een clip maken."""
    score, b, e = kosten(COMMANDO, klanken)
    stuk = klanken[b:e]
    tweede = kosten(TWEEDE, stuk[3:])[0]
    if score > BIJNA or tweede > BIJNA_TWEEDE:
        return False, 1.0, b, e
    raak = score <= GRENS and tweede <= GRENS_TWEEDE and kosten(EERSTE, stuk)[0] <= GRENS_EERSTE
    return raak, score, b, e


# ----------------------------------------------------------------------------- luisteren
def maak_herkenner(model):
    import sherpa_onnx
    # De klanken van het commando krijgen een klein duwtje, zodat het model ze ook door spelgeluid heen hoort.
    duw = os.path.join(model, "commando.txt")
    with open(duw, "w", encoding="ascii") as f:
        for a in ("K L IH1 P L AH1 P", "K L IH1 P L AA1 P", "G L IH1 P L AH1 P", "G L IH1 P L AA1 P"):
            for b in ("P T AH1 T", "P T AA1 T", "P D AH1 T", "P D AA1 T", "B D AH1 T"):
                f.write(a + " K L IH1 " + b + "\n")
    d = lambda soort, einde: os.path.join(model, "%s-epoch-13-avg-2-chunk-16-left-64%s.onnx" % (soort, einde))
    return sherpa_onnx.OnlineRecognizer.from_transducer(
        tokens=os.path.join(model, "tokens.txt"), encoder=d("encoder", ".int8"), decoder=d("decoder", ""),
        joiner=d("joiner", ".int8"), num_threads=1, decoding_method="modified_beam_search", max_active_paths=6,
        hotwords_file=duw, hotwords_score=1.0, modeling_unit="cjkchar")


class Oor:
    """Luistert naar een microfoon. voer(geluid) geeft [(raak, score, begin, eind, klanken)], tijden in seconden vanaf
    het begin van het geluid."""
    STAART = 26                  # zoveel klanken terugkijken
    NIEUW_NA = 20.0              # na zoveel seconden bij de eerstvolgende stilte opnieuw beginnen (geheugen blijft klein)

    def __init__(self, herkenner):
        self.h = herkenner
        self.gehad = 0           # voorbeelden (samples) tot nu toe
        self.piek = 0.0
        self.negeer_tot = -1.0
        self.bijna_van = self.bijna_tot = -1.0
        self._nieuw()

    def _nieuw(self):
        self.s = self.h.create_stream()
        self.s.accept_waveform(SR, [0.0] * (SR // 5))
        self.start = self.gehad / SR - 0.2

    def voer(self, geluid):
        import numpy as np
        x = np.asarray(geluid, dtype=np.float32)
        if not len(x):
            return []
        # Zachte microfoon: harder maken, zodat het model hem net zo hoort als een gewone.
        self.piek = max(float(np.abs(x).max()), self.piek * (0.9 ** (len(x) / SR)))
        if self.piek > 0:
            x = x * min(12.0, 0.6 / max(self.piek, 1e-4))
        self.gehad += len(x)
        self.s.accept_waveform(SR, x)
        uit = []
        while self.h.is_ready(self.s):
            self.h.decode_stream(self.s)
        nu = self.gehad / SR
        tekens = [t.strip() for t in self.h.tokens(self.s)][-self.STAART:]
        tijden = [self.start + t for t in self.h.timestamps(self.s)][-self.STAART:]
        laatste = tijden[-1] if tijden else self.start
        if len(tekens) >= 9 and laatste > max(self.negeer_tot, nu - 2.0):
            k = "".join(klank(t) for t in tekens)
            raak, score, b, e = beoordeel(k)
            if e > b and tijden[b] > self.negeer_tot:
                # Even wachten: "dat" kan nog komen, en het model kan zijn laatste klank nog verbeteren.
                klaar = nu - tijden[e - 1] >= 0.35
                if raak and klaar:
                    uit.append((True, score, tijden[b], tijden[e - 1], k[b:e]))
                    self.negeer_tot = tijden[e - 1]
                elif not raak and score <= BIJNA and nu - tijden[e - 1] >= 1.2 and tijden[b] > self.bijna_tot:
                    # Nog een keer iets dat erop leek, vlak na de vorige: je herhaalde het omdat er niets gebeurde.
                    weer = self.bijna_tot >= 0 and tijden[b] - self.bijna_tot <= HERHAAL
                    uit.append((weer, score, self.bijna_van if weer else tijden[b], tijden[e - 1], k[b:e]))
                    self.bijna_van, self.bijna_tot = tijden[b], tijden[e - 1]
                    if weer:
                        self.negeer_tot, self.bijna_tot = tijden[e - 1], -1.0
        oud = nu - self.start
        if (oud > self.NIEUW_NA and nu - laatste > 1.5) or oud > 120:
            self._nieuw()
        return uit


# ----------------------------------------------------------------------------- OBS (WebSocket, protocol 5)
class ObsFout(Exception):
    pass


class Obs:
    """Kleine OBS-koppeling, alleen met wat bij Python zelf zit. Verbindt alleen met deze pc."""

    def __init__(self, poort, wachtwoord, wacht=5.0):
        self.buf = b""
        self.gebeurd = []
        self.nr = 0
        self.sok = socket.create_connection(("127.0.0.1", poort), timeout=wacht)
        try:
            self._handdruk(poort)
            hallo = self._lees(wacht)
            d = {"rpcVersion": 1, "eventSubscriptions": 64}      # 64 = uitvoer (replaybuffer bewaard)
            a = (hallo or {}).get("d", {}).get("authentication")
            if a:
                geheim = base64.b64encode(hashlib.sha256((wachtwoord + a["salt"]).encode()).digest()).decode()
                d["authentication"] = base64.b64encode(hashlib.sha256((geheim + a["challenge"]).encode()).digest()).decode()
            self._stuur({"op": 1, "d": d})
            r = self._lees(wacht)
            if not r or r.get("op") != 2:
                raise ObsFout("OBS weigert de verbinding (wachtwoord)")
        except BaseException:
            self.dicht()
            raise

    def _handdruk(self, poort):
        sleutel = base64.b64encode(os.urandom(16)).decode()
        self.sok.sendall(("GET / HTTP/1.1\r\nHost: 127.0.0.1:%d\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                          "Sec-WebSocket-Key: %s\r\nSec-WebSocket-Version: 13\r\n\r\n" % (poort, sleutel)).encode())
        while b"\r\n\r\n" not in self.buf:
            b = self.sok.recv(4096)
            if not b or len(self.buf) > 65536:
                raise ObsFout("geen antwoord van OBS")
            self.buf += b
        kop, self.buf = self.buf.split(b"\r\n\r\n", 1)
        if b" 101 " not in kop.split(b"\r\n")[0] + b" ":
            raise ObsFout("dit is geen OBS-WebSocket")

    def _frame(self, op, data):
        masker = os.urandom(4)
        n = len(data)
        kop = bytes([0x80 | op]) + (bytes([0x80 | n]) if n < 126 else struct.pack("!BH", 0xFE, n) if n < 65536 else struct.pack("!BQ", 0xFF, n))
        self.sok.sendall(kop + masker + bytes(b ^ masker[i % 4] for i, b in enumerate(data)))

    def _stuur(self, obj):
        self._frame(1, json.dumps(obj).encode())

    def _haal(self, n, tot):
        while len(self.buf) < n:
            over = tot - time.monotonic()
            if over <= 0:
                raise socket.timeout()
            self.sok.settimeout(over)
            b = self.sok.recv(65536)
            if not b:
                raise ObsFout("OBS is gestopt")
            self.buf += b

    def _lees(self, wacht):
        """Het volgende bericht, of None als er binnen `wacht` seconden niets komt."""
        tot = time.monotonic() + wacht
        heel = b""
        while True:
            try:
                self._haal(2, tot)
                n, p = self.buf[1] & 127, 2
                if n == 126:
                    self._haal(4, tot); n, p = struct.unpack("!H", self.buf[2:4])[0], 4
                elif n == 127:
                    self._haal(10, tot); n, p = struct.unpack("!Q", self.buf[2:10])[0], 10
                if n > 32 << 20:
                    raise ObsFout("te groot bericht")
                self._haal(p + n, tot)
            except (socket.timeout, TimeoutError):
                return None          # wat al binnen is blijft in de buffer staan
            b0, data = self.buf[0], self.buf[p:p + n]
            self.buf = self.buf[p + n:]
            op = b0 & 15
            if op == 8:
                raise ObsFout("OBS heeft de verbinding gesloten (klopt het wachtwoord?)")
            if op == 9:
                self._frame(10, data); continue
            if op in (0, 1, 2):
                heel += data
                if b0 & 0x80:
                    return json.loads(heel.decode("utf-8", "replace"))

    def vraag(self, soort, data=None, wacht=5.0):
        """Het antwoord (dict), of None als OBS nee zegt."""
        self.nr += 1
        mijn = str(self.nr)
        d = {"requestType": soort, "requestId": mijn}
        if data:
            d["requestData"] = data
        self._stuur({"op": 6, "d": d})
        tot = time.monotonic() + wacht
        while time.monotonic() < tot:
            r = self._lees(max(0.05, tot - time.monotonic()))
            if r and r.get("op") == 5:
                self.gebeurd = self.gebeurd[-50:] + [r["d"]]
            elif r and r.get("op") == 7 and r["d"].get("requestId") == mijn:
                return (r["d"].get("responseData") or {}) if r["d"]["requestStatus"]["result"] else None
        raise ObsFout("OBS antwoordt niet")

    def wacht_op(self, naam, wacht):
        tot = time.monotonic() + wacht
        while True:
            for g in self.gebeurd:
                if g.get("eventType") == naam:
                    self.gebeurd = []
                    return g.get("eventData") or {}
            over = tot - time.monotonic()
            if over <= 0:
                return None
            r = self._lees(over)
            if r and r.get("op") == 5:
                self.gebeurd.append(r["d"])

    def dicht(self):
        try:
            self.sok.close()
        except OSError:
            pass


def obs_instellingen(pad):
    """(aan, poort, wachtwoord) uit het bestand van OBS zelf."""
    try:
        with open(pad, encoding="utf-8-sig") as f:
            j = json.load(f)
        return bool(j.get("server_enabled")), int(j.get("server_port") or 4455), str(j.get("server_password") or "") if j.get("auth_required", True) else ""
    except (OSError, ValueError, TypeError, AttributeError):
        return False, 4455, ""


def obs_microfoons(obs):
    """Namen van de microfoons in OBS ('' = de standaardmicrofoon van Windows), hoogstens 3, zonder dubbele."""
    uit = []
    r = obs.vraag("GetInputList", {"inputKind": "wasapi_input_capture"}) or {}
    for i in r.get("inputs", []):
        inst = (obs.vraag("GetInputSettings", {"inputName": i["inputName"]}) or {}).get("inputSettings", {})
        ident = inst.get("device_id") or "default"
        naam = ""
        if ident != "default":
            lijst = (obs.vraag("GetInputPropertiesListPropertyItems", {"inputName": i["inputName"], "propertyName": "device_id"}) or {}).get("propertyItems", [])
            naam = next((str(p.get("itemName") or "") for p in lijst if p.get("itemValue") == ident), None)
            if not naam:
                continue             # staat in OBS, maar zit nu niet aan de pc
        if naam not in uit:
            uit.append(naam)
    return uit[:3]


# ----------------------------------------------------------------------------- microfoons
def kies_apparaat(apparaten, systemen, naam):
    """Het nummer van de microfoon `naam` (zoals OBS hem noemt) in de lijst van sounddevice. '' of niet gevonden: None."""
    if not naam:
        return None
    was = next((n for n, s in enumerate(systemen) if "WASAPI" in s["name"]), None)
    mics = [(i, d) for i, d in enumerate(apparaten) if d["max_input_channels"] > 0]
    for i, d in mics:
        if d["hostapi"] == was and d["name"].strip().lower() == naam.strip().lower():
            return i
    for i, d in mics:                # oudere systemen korten de naam in tot 31 tekens
        if len(d["name"].strip()) >= 20 and naam.strip().lower().startswith(d["name"].strip().lower()):
            return i
    return None


class Microfoon:
    def __init__(self, sd, naam, herkenner):
        self.naam = naam
        self.rij = queue.Queue(maxsize=100)          # 10 seconden; loopt de pc vast, dan valt het oudste weg
        nr = kies_apparaat(sd.query_devices(), sd.query_hostapis(), naam)
        if naam and nr is None:
            raise ObsFout("microfoon niet gevonden: " + naam)
        extra = None
        if nr is not None and "WASAPI" in sd.query_hostapis(sd.query_devices(nr)["hostapi"])["name"]:
            extra = sd.WasapiSettings(auto_convert=True)
        self.oor = Oor(herkenner)
        self.stroom = sd.InputStream(samplerate=SR, blocksize=SR // 10, device=nr, channels=1, dtype="float32",
                                     extra_settings=extra, callback=self._binnen)
        self.stroom.start()
        self.laatst = time.monotonic()

    def _binnen(self, data, n, tijd, status):
        self.laatst = time.monotonic()
        try:
            self.rij.put_nowait((time.time(), data[:, 0].copy()))
        except queue.Full:
            pass

    def leeft(self):
        return self.stroom.active and time.monotonic() - self.laatst < 5

    def dicht(self):
        try:
            self.stroom.close()
        except Exception:
            pass


def geluidje(goed):
    """Twee zachte tonen omhoog = gelukt, een lage toon = niet gelukt."""
    try:
        import winsound
    except ImportError:
        return
    ruw = bytearray()
    for hz, s in (((880, .09), (1320, .14)) if goed else ((260, .3),)):
        n = int(22050 * s)
        for i in range(n):
            ruw += struct.pack("<h", int(4200 * math.sin(2 * math.pi * hz * i / 22050) * min(1.0, i / 200, (n - i) / 900)))
    b = io.BytesIO()
    with wave.open(b, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(22050); w.writeframes(bytes(ruw))
    try:
        winsound.PlaySound(b.getvalue(), winsound.SND_MEMORY)
    except RuntimeError:
        pass


# ----------------------------------------------------------------------------- opdrachten en status
def schrijf_json(pad, wat):
    with open(pad + ".bezig", "w", encoding="utf-8") as f:
        json.dump(wat, f, ensure_ascii=False)
    for _ in range(20):
        try:
            os.replace(pad + ".bezig", pad)
            return
        except PermissionError:      # de clip-hulp leest hem net
            time.sleep(0.05)


def bewaar_clip(obs, map_, begin, eind):
    """OBS de replaybuffer laten bewaren en de opdracht voor de clip-hulp klaarzetten. begin/eind = wanneer je het
    commando zei (tijd van de pc). Geeft de opdracht, of None als er niets te knippen valt."""
    nu = time.time()
    op = obs.vraag("GetRecordStatus") or {}
    rb = obs.vraag("GetReplayBufferStatus") or {}
    opname = None
    if op.get("outputActive"):
        opname = round(max(0.0, float(op.get("outputDuration") or 0) / 1000 - (nu - begin)), 2)
    replay, bewaard = "", 0.0
    if rb.get("outputActive"):
        obs.gebeurd = []
        bewaard = time.time()
        if obs.vraag("SaveReplayBuffer") is not None:
            replay = str((obs.wacht_op("ReplayBufferSaved", 20.0) or {}).get("savedReplayPath") or "")
    if not replay and opname is None:
        return None
    o = {"versie": 1, "begin": round(begin, 2), "eind": round(eind, 2), "opname_sec": opname, "replay": replay,
         "replay_bewaard": round(bewaard, 2)}
    naam = time.strftime("%Y-%m-%d %H-%M-%S", time.localtime(begin))
    schrijf_json(os.path.join(map_, "opdracht " + naam + ".json"), o)
    return o


def buffer_seconden(obs):
    """Hoeveel seconden bewaart de replaybuffer van OBS? 0 = niet te zien."""
    def lees(cat, naam):
        r = obs.vraag("GetProfileParameter", {"parameterCategory": cat, "parameterName": naam}) or {}
        return str(r.get("parameterValue") or r.get("defaultParameterValue") or "")
    try:
        return int(lees("AdvOut" if lees("Output", "Mode") == "Advanced" else "SimpleOutput", "RecRBTime"))
    except ValueError:
        return 0


def nog_aan(pad):
    """Staat het vinkje nog aan? Onleesbaar (wordt net bewaard): ja."""
    try:
        with open(pad, encoding="utf-8-sig") as f:
            return bool(json.load(f).get("SpraakClip"))
    except (OSError, ValueError, AttributeError):
        return True


class OnderdelenFout(Exception):
    """De opgehaalde onderdelen werken niet (kapot, weggehaald door een virusscanner, of Python is bijgewerkt)."""


def bewaakt(a):
    """luister(), maar stopt het door een fout, dan staat de reden in status.json en in het logboek. Anders startte de
    clip-hulp het steeds opnieuw zonder dat iemand zag dat het spraakcommando niet werkte."""
    try:
        return luister(a)
    except OnderdelenFout as e:
        code, tekst, echt = 5, "De onderdelen voor het spraakcommando werken niet.", e.__cause__ or e
    except Exception as e:
        code, tekst, echt = 4, "Het luisteren stopte door een fout.", e
    reden = ("%s: %s" % (type(echt).__name__, echt)).replace("\n", " ")[:300]
    try:
        os.makedirs(a.map, exist_ok=True)
        with open(os.path.join(a.map, "logboek.txt"), "a", encoding="utf-8") as f:
            f.write(time.strftime("%Y-%m-%d %H:%M:%S  ") + tekst + " " + reden + "\n")
        schrijf_json(os.path.join(a.map, "status.json"), {"clips": 0, "laatste": "", "tijd": round(time.time()), "toestand": "fout", "tekst": tekst})
    except OSError:
        pass
    return code


def luister(a):
    try:
        import sounddevice as sd
    except Exception as e:           # ook OSError: het geluidsonderdeel (PortAudio) ontbreekt
        raise OnderdelenFout() from e
    os.makedirs(a.map, exist_ok=True)
    slot = open(os.path.join(a.map, "bezig.slot"), "a+")
    try:                             # hoogstens een tegelijk
        import msvcrt
        slot.seek(0)
        msvcrt.locking(slot.fileno(), msvcrt.LK_NBLCK, 1)
    except ImportError:
        pass
    except OSError:
        return 0
    stand = {"clips": 0, "laatste": ""}

    def status(toestand, tekst):
        schrijf_json(os.path.join(a.map, "status.json"), dict(stand, tijd=round(time.time()), toestand=toestand, tekst=tekst))

    def log(tekst):
        pad = os.path.join(a.map, "logboek.txt")
        try:
            if os.path.exists(pad) and os.path.getsize(pad) > 200000:
                os.replace(pad, pad + ".oud")
            with open(pad, "a", encoding="utf-8") as f:
                f.write(time.strftime("%Y-%m-%d %H:%M:%S  ") + tekst + "\n")
        except OSError:
            pass

    aan, poort, wachtwoord = obs_instellingen(a.obs)
    if not aan:
        status("fout", "De WebSocket-server van OBS staat uit. Sluit OBS en klik op OBS opnieuw koppelen.")
        return 2
    obs, herkenner, mics = None, None, []
    weg = time.monotonic()           # sinds wanneer OBS niet te bereiken is
    kijk = vinkje = 0.0
    laatste_clip = 0.0
    open_ = None                     # een commando waarvan de clip nog bewaard moet worden
    verbonden = False                # is er al verbinding met OBS geweest?
    zelf_buffer = False              # zette Kliplab de replaybuffer aan, dan zet Kliplab hem ook weer uit

    def mislukt():
        geluidje(False)
        log("Commando gehoord, maar OBS viel weg. Geen clip.")

    def buffer_uit():
        nonlocal zelf_buffer
        if zelf_buffer:
            zelf_buffer = False
            obs.vraag("StopReplayBuffer")
    try:
        while True:
            nu = time.monotonic()
            if nu >= vinkje:         # niet vaker: Kliplab moet het bestand ook kunnen bewaren
                vinkje = nu + 2
                if not nog_aan(a.instellingen):
                    break
            if open_ and time.time() - open_[1] > OPNIEUW:
                open_ = None
                mislukt()
            if obs is None:
                try:
                    obs = Obs(poort, wachtwoord)
                    kijk, verbonden = 0.0, True
                except (OSError, ObsFout, ValueError, KeyError) as e:
                    for m in mics:   # zonder OBS weet Kliplab niet of je nog streamt: niet luisteren
                        m.dicht()
                    mics = []
                    dicht = verbonden and isinstance(e, ConnectionRefusedError)      # je hebt OBS gewoon gesloten
                    if nu - weg > 60:
                        if open_:
                            open_ = None
                            mislukt()
                        status("uit", "") if dicht else status("fout", "Geen verbinding met OBS: %s." % e)
                        return 0 if dicht else 3
                    if verbonden:
                        status("wacht", "Geen verbinding met OBS. Kliplab probeert het opnieuw.")
                    time.sleep(5)
                    continue
            weg = nu
            try:
                if nu >= kijk:
                    kijk = nu + 10
                    opname = (obs.vraag("GetRecordStatus") or {}).get("outputActive")
                    live = (obs.vraag("GetStreamStatus") or {}).get("outputActive")
                    if not opname and not live:
                        for m in mics:
                            m.dicht()
                        mics = []
                        if not open_:
                            buffer_uit()
                        status("wacht", "Wacht tot je streamt of opneemt.")
                    else:
                        rb = obs.vraag("GetReplayBufferStatus")
                        if rb is not None and not rb.get("outputActive"):
                            zelf_buffer = obs.vraag("StartReplayBuffer") is not None
                            rb = obs.vraag("GetReplayBufferStatus")
                        buffer = bool(rb and rb.get("outputActive"))
                        for m in [m for m in mics if not m.leeft()]:
                            m.dicht(); mics.remove(m)
                        fout = ""
                        wil = obs_microfoons(obs) or [""]
                        if not mics or sorted(m.naam for m in mics) != sorted(wil):
                            if herkenner is None:
                                try:
                                    herkenner = maak_herkenner(a.model)
                                except Exception as e:      # anders leek het op een fout van OBS, en bleef het zo
                                    raise OnderdelenFout() from e
                            for m in [m for m in mics if m.naam not in wil]:
                                m.dicht(); mics.remove(m)
                            if not mics:     # PortAudio ziet een net ingestoken microfoon pas na opnieuw beginnen
                                sd._terminate(); sd._initialize()
                            for naam in wil:
                                if naam not in [m.naam for m in mics]:
                                    try:
                                        mics.append(Microfoon(sd, naam, herkenner))
                                        log("Luistert naar " + (naam or "de standaardmicrofoon"))
                                    except Exception as e:
                                        fout = str(e)[:150]
                        if not mics:
                            status("fout", "De microfoon gaat niet open: %s" % fout)
                        elif buffer:
                            lang = buffer_seconden(obs)
                            kort = 0 < lang < CLIP + 3       # het commando zelf (ongeveer 3 seconden) valt eraf
                            status("luistert", "Luistert. Zeg: Kliplab, clip dat." + (
                                " Je clip wordt hooguit %d seconden: zet in OBS de replaybuffer op 40 seconden (Instellingen > Uitvoer)." % max(0, lang - 3) if kort else ""))
                        elif opname:
                            status("luistert", "Luistert. De clip komt na de stream, want de replaybuffer staat uit in OBS.")
                        else:
                            status("fout", "Zet in OBS de replaybuffer aan of neem je stream op, anders is er niets om te knippen.")
                raak = None
                for m in mics:
                    while True:
                        try:
                            t, x = m.rij.get_nowait()
                        except queue.Empty:
                            break
                        for goed, score, b, e, k in m.oor.voer(x):
                            if goed:
                                eind_geluid = m.oor.gehad / SR
                                raak = raak or (t - (eind_geluid - b), t - (eind_geluid - e), score, k)
                            else:
                                log("Leek erop, maar niet genoeg: %s (%.2f)" % (k, score))
                if raak and raak[0] > laatste_clip + RUST:
                    laatste_clip = raak[1]
                    open_ = raak
                if open_:                # valt OBS hier weg, dan blijft het commando staan tot er weer verbinding is
                    o = bewaar_clip(obs, a.map, open_[0], open_[1])
                    raak, open_ = open_, None
                    geluidje(o is not None)
                    if o:
                        stand["clips"] += 1
                        stand["laatste"] = time.strftime("%H:%M")
                    log("Commando gehoord (%.2f, %s): %s" % (raak[2], raak[3], "niets om te knippen" if o is None else "replay bewaard" if o["replay"] else "komt uit de opname"))
                    kijk = 0.0
            except (OSError, ObsFout, ValueError, KeyError) as e:
                log("OBS: %s" % e)
                obs.dicht()
                obs = None
                weg = time.monotonic()
                continue
            time.sleep(0.1)
        if obs:
            try:
                buffer_uit()
            except (OSError, ObsFout, ValueError, KeyError):
                pass
        status("uit", "")
        return 0
    finally:
        for m in mics:
            m.dicht()
        if obs:
            obs.dicht()
        slot.close()


def test_bestand(a):
    import numpy as np
    with wave.open(a.test, "rb") as w:
        if w.getframerate() != SR or w.getnchannels() != 1 or w.getsampwidth() != 2:
            raise SystemExit("alleen wav, 16 kHz, mono, 16 bit")
        x = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(np.float32) / 32768
    oor = Oor(maak_herkenner(a.model))
    x = np.concatenate([x, np.zeros(2 * SR, np.float32)])
    uit = []
    for i in range(0, len(x), SR // 10):
        uit += [{"raak": r, "score": round(s, 3), "begin": round(b, 2), "eind": round(e, 2), "klanken": k}
                for r, s, b, e, k in oor.voer(x[i:i + SR // 10])]
    print(json.dumps(uit))
    return 0


MODEL_BESTANDEN = ("tokens.txt", "encoder-epoch-13-avg-2-chunk-16-left-64.int8.onnx", "decoder-epoch-13-avg-2-chunk-16-left-64.onnx",
                   "joiner-epoch-13-avg-2-chunk-16-left-64.int8.onnx")


def pak_uit(archief, doel):
    """Alleen de vier bestanden die nodig zijn uit de download halen."""
    import shutil, tarfile
    os.makedirs(doel, exist_ok=True)
    with tarfile.open(archief, "r:bz2") as t:
        for lid in t:
            naam = lid.name.rsplit("/", 1)[-1]
            if lid.isfile() and naam in MODEL_BESTANDEN:
                with t.extractfile(lid) as bron, open(os.path.join(doel, naam), "wb") as uit:
                    shutil.copyfileobj(bron, uit)
    return 0 if all(os.path.isfile(os.path.join(doel, n)) for n in MODEL_BESTANDEN) else 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--lib", default="")
    ap.add_argument("--model", default="")
    ap.add_argument("--map", default="")
    ap.add_argument("--instellingen", default="")
    ap.add_argument("--obs", default="")
    ap.add_argument("--test", default="")
    ap.add_argument("--uitpakken", default="")
    a = ap.parse_args()
    if a.uitpakken:
        return pak_uit(a.uitpakken, a.model)
    if a.lib:
        sys.path.insert(0, a.lib)
    return test_bestand(a) if a.test else bewaakt(a)


if __name__ == "__main__":
    sys.exit(main())
