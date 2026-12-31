#!/usr/bin/env python3
"""Kliplab - kijkt naar het beeld van een clip: wat gebeurt er op de webcam, en hoe druk is het spel?

Gebruik:
  python -E -P beeld.py clip.mp4 --cam X,Y,B,H --start S --eind E [--piek P] [--levendig A-B,A-B]
                  [--ffmpeg pad] [--model gezicht.onnx]
  python -E -P beeld.py clip.mp4 --kaart [--staand] --start S --eind E [--ffmpeg pad]

Wat het doet (alles op deze pc, zonder internet en zonder Claude):
  1. Zoekt 5 keer per seconde de gezichten op de webcam (YuNet, een klein model dat naast dit bestand staat).
  2. Vindt de momenten waarop de webcam het echte beeld is:
       - samen    : twee hoofden komen naar elkaar toe (een zoen, een knuffel, samen op het scherm kijken);
       - reactie  : iemand beweegt ineens veel terwijl er gelachen of geroepen wordt, of maakt een heel groot gebaar;
       - dichtbij : iemand komt met zijn gezicht naar de camera.
     Hij weet dus niet dat het een zoen is; hij ziet dat jullie dicht bij elkaar komen.
  3. Meet hoe druk het spelbeeld is, en in welk deel van de clip er niets te zien is (stilstand, of
     nacht in het spel en dus bijna zwart). maak-staand.ps1 kiest met dit alles de opmaak van de clip.

Met --kaart meet hij alleen in welk deel van de clip de landkaart van Arma Reforger groot in beeld is.

De cam-maten gelden voor een beeld van 1920x1080. Uitvoer: JSON op stdout, tijden in seconden vanaf het begin van
het bestand, plekken op de webcam van 0 (links) tot 1 (rechts). Er wordt niets weggeschreven.
"""
import argparse
import json
import math
import os
import subprocess

FPS = 5
BREED = 640                 # zo breed kijkt de gezichtzoeker naar de webcam
MAX_GAT = 2                 # zoveel beeldjes mag een moment even wegvallen


# ----------------------------------------------------------------------------- beeld lezen
def lees_beeld(ffmpeg, pad, start, duur, filt, breed, hoog, kanalen):
    import numpy as np
    cmd = [ffmpeg, "-v", "error", "-ss", "%.3f" % max(0.0, start), "-i", pad, "-t", "%.3f" % max(0.4, duur), "-an",
           "-vf", "fps=%d,scale=1920:1080,%s,scale=%d:%d" % (FPS, filt, breed, hoog),
           "-pix_fmt", "rgb24" if kanalen == 3 else "gray", "-f", "rawvideo", "-"]
    raw = subprocess.run(cmd, check=True, capture_output=True, timeout=600).stdout
    n = len(raw) // (breed * hoog * kanalen)
    b = np.frombuffer(raw[:n * breed * hoog * kanalen], dtype=np.uint8)
    return b.reshape((n, hoog, breed, 3) if kanalen == 3 else (n, hoog, breed))


def beweging(grijs):
    """Verandering per beeldje. Eerst elk beeldje op dezelfde lichtsterkte en hetzelfde contrast: een flits van het
    scherm of een camera die zijn belichting aanpast is geen beweging."""
    import numpy as np
    if len(grijs) < 2:
        return []
    g = grijs.astype(np.float32)
    g = (g - g.mean((1, 2), keepdims=True)) / (g.std((1, 2), keepdims=True) + 4.0) * 40.0
    d = np.abs(np.diff(g, axis=0)).mean((1, 2))
    return [float(d[0])] + [float(v) for v in d]


def stilstand(grijs):
    """In welk deel van de clip staat het spel stil (0 tot 1)? Vergelijkt beelden die een seconde uit elkaar liggen:
    verandert er hooguit 6% van het beeld, dan is er voor de kijker niets te zien."""
    if len(grijs) <= FPS:
        return 0.0
    return round(float(stille_beelden(grijs).mean()), 2)


def stille_beelden(grijs):
    """Per beeldje: verandert er een seconde later (bijna) niets? De laatste seconde heeft geen vergelijking."""
    import numpy as np
    g = grijs.astype(np.int16)
    return (np.abs(g[FPS:] - g[:-FPS]) > 12).mean(axis=(1, 2)) <= 0.06


def donkere_beelden(grijs):
    """Per beeldje: is het bijna helemaal zwart (nacht in het spel)? Hooguit 10% van het beeld is dan nog te zien. Een
    zaklamp of een paar letters maken het beeld niet stil, maar op een telefoon zie je er niets van. Gemeten op 44
    klare clips (31 december): nacht zonder zicht 0,82 tot 0,95 van de clip, gewone clips hooguit 0,26."""
    return (grijs > 48).mean(axis=(1, 2)) <= 0.10


def niets_te_zien(grijs):
    """(donker, leeg): het deel van de clip dat bijna zwart is, en het deel dat bijna zwart is of stilstaat (0 tot 1)."""
    if len(grijs) <= FPS:
        return 0.0, 0.0
    donker = donkere_beelden(grijs)
    leeg = donker[:-FPS] | stille_beelden(grijs)
    return round(float(donker.mean()), 2), round(float(leeg.mean()), 2)


# ----------------------------------------------------------------------------- landkaart
KAART_BREED = 960


def lijnen(grijs):
    """Per kolom en per rij: welk deel is donkerder dan het beeld er vlak naast (3 beeldpunten aan beide kanten)? Een
    rasterlijn loopt van rand tot rand, een boom of een geweer niet."""
    import numpy as np
    g = grijs.astype(np.int16)
    m = g[3:-3, 3:-3]
    staand = (g[3:-3, :-6] - m > 4) & (g[3:-3, 6:] - m > 4)
    liggend = (g[:-6, 3:-3] - m > 4) & (g[6:, 3:-3] - m > 4)
    return staand.mean(axis=0), liggend.mean(axis=1)


def is_kaart(beeld):
    """Staat de landkaart groot in beeld (1 kleurenbeeld)? De kaart heeft een raster van dunne donkere lijnen op een licht,
    flets vlak. De tekstlezer mist de kaart als er weinig of heel kleine plaatsnamen op staan. Nagekeken op 63 klare
    clips (31 december), een beeld per seconde: het spel zelf werd nooit voor kaart aangezien, ook GTA en Fall Guys
    niet. Een kaart onder een groot donker menu of tijdens snel schuiven mist hij soms."""
    import numpy as np
    a = beeld.astype(np.int16)
    hoog, laag = a.max(axis=2), a.min(axis=2)
    if (hoog > 85).mean() < 0.5:
        return False                                    # nacht, of een donker menu over de kaart
    rood, groen, blauw = a[..., 0], a[..., 1], a[..., 2]
    flets = (hoog > 85) & (hoog - laag < 0.35 * hoog) & (groen >= rood - 6) & (groen >= blauw - 4)
    if flets.mean() < 0.3:
        return False
    staand, liggend = lijnen(a.mean(axis=2))
    return bool(np.sort(staand)[-6] >= 0.40 and np.sort(liggend)[-6] >= 0.35)


def kaart_deel(ffmpeg, pad, start, duur, staand=False):
    """In welk deel van de clip is de landkaart te zien (0 tot 1)? Een beeld per seconde. Van een opname het spel zonder
    de webcam rechts; van een klare staande clip het midden, waar het spel staat."""
    import numpy as np
    filt = "scale=1080:1920,crop=1080:810:0:550" if staand else "scale=1920:1080,crop=1180:1080:70:0"
    hoog = 720 if staand else 878
    cmd = [ffmpeg, "-v", "error", "-nostdin", "-ss", "%.3f" % max(0.0, start), "-i", pad, "-t", "%.3f" % duur, "-an",
           "-vf", "%s,fps=1:round=down,scale=%d:%d" % (filt, KAART_BREED, hoog), "-pix_fmt", "rgb24", "-f", "rawvideo", "-"]
    maat, n, kaart = KAART_BREED * hoog * 3, 0, 0
    p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    try:                                                # een voor een: alle beelden tegelijk is honderden MB
        while True:
            ruw = p.stdout.read(maat)
            if len(ruw) < maat:
                break
            n += 1
            kaart += is_kaart(np.frombuffer(ruw, dtype=np.uint8).reshape(hoog, KAART_BREED, 3))
    finally:
        p.stdout.close()
        code = p.wait()
    if not n:
        raise RuntimeError("geen beeld gelezen (ffmpeg gaf %d)" % code)
    return round(kaart / n, 2)


# ----------------------------------------------------------------------------- gezichten
class Gezichten:
    """YuNet via onnxruntime (dat al meekomt met faster-whisper)."""

    def __init__(self, model):
        import onnxruntime as ort
        o = ort.SessionOptions()
        o.intra_op_num_threads = max(1, (os.cpu_count() or 4) // 2)
        o.log_severity_level = 3
        self.s = ort.InferenceSession(model, o, providers=["CPUExecutionProvider"])
        self.uit = [x.name for x in self.s.get_outputs()]

    def zoek(self, beeld, drempel=0.6):
        import numpy as np
        h, b = beeld.shape[:2]
        x = np.zeros((640, 640, 3), dtype=np.float32)
        x[:min(h, 640), :min(b, 640)] = beeld[:640, :640]
        r = dict(zip(self.uit, self.s.run(None, {self.s.get_inputs()[0].name: x[:, :, ::-1].transpose(2, 0, 1)[None]})))
        ruw = []
        for stap in (8, 16, 32):
            n = 640 // stap
            zeker = np.sqrt(np.clip(r["cls_%d" % stap][0, :, 0], 0, 1) * np.clip(r["obj_%d" % stap][0, :, 0], 0, 1))
            for i in np.flatnonzero(zeker >= drempel):
                rij, kol = divmod(int(i), n)
                q = r["bbox_%d" % stap][0, i]
                ruw.append((float((kol + q[0]) * stap), float((rij + q[1]) * stap), float(math.exp(q[2]) * stap),
                            float(math.exp(q[3]) * stap), float(zeker[i])))
        return ontdubbel(ruw)


def ontdubbel(ruw):
    """Gezichten (midden x, midden y, breed, hoog, zekerheid): van dubbele alleen de zekerste. Twee middens binnen
    een half gezicht van elkaar zijn hetzelfde gezicht (een kopje of een hand voor de mond geeft soms een tweede)."""
    over = []
    for g in sorted(ruw, key=lambda t: -t[4]):
        if all(math.hypot(g[0] - o[0], g[1] - o[1]) > 0.5 * max(g[3], o[3]) for o in over):
            over.append(g)
    return over


def afstand(a, b):
    """Afstand tussen twee gezichten, in gezichten (1 = de hoofden raken elkaar ongeveer)."""
    return math.hypot(a[0] - b[0], a[1] - b[1]) / max(1.0, (a[3] + b[3]) / 2)


# ----------------------------------------------------------------------------- momenten (pure Python)
def mediaan(rij, leeg=0.0):
    r = sorted(rij)
    return r[len(r) // 2] if r else leeg


def glad(rij, w=3):
    h = w // 2
    return [sum(rij[max(0, i - h):i + h + 1]) / len(rij[max(0, i - h):i + h + 1]) for i in range(len(rij))]


def reeksen(aan, gat=MAX_GAT):
    """Stukken (begin, eind) waarin `aan` waar is; kleine gaatjes tellen mee."""
    uit = []
    for i, v in enumerate(aan):
        if not v:
            continue
        if uit and i - uit[-1][1] <= gat:
            uit[-1][1] = i + 1
        else:
            uit.append([i, i + 1])
    return [(a, b) for a, b in uit]


def samen_reeks(gez):
    """Per beeldje: komen twee hoofden nu bij elkaar? Vergeleken met hoe jullie in deze clip gewoon zitten, want
    door het perspectief lijkt iemand op de achtergrond soms de hele tijd dichtbij."""
    af = []
    for g in gez:
        paren = [(afstand(a, b), min(a[3], b[3]) / max(a[3], b[3])) for i, a in enumerate(g) for b in g[i + 1:]]
        af.append(min(paren) if paren else None)
    ver = [a[0] for a in af if a]
    # Zitten jullie bijna nooit samen in beeld, dan is 'gewoon' ver weg.
    gewoon = mediaan(ver) if len(ver) >= max(5, 0.2 * len(gez)) else 3.0
    uit, vast = [False] * len(gez), 0
    for i, a in enumerate(af):
        if a:
            dicht = a[0] <= 1.15 and a[0] <= 0.65 * gewoon and a[1] >= 0.4
            # Bijna tegen elkaar: verdwijnt er zo een gezicht (bij een zoen zie je er vaak nog maar een), dan zijn
            # ze nog steeds samen.
            vast = int(2.5 * FPS) if (dicht or (a[0] <= 1.35 and a[0] <= 0.65 * gewoon and a[1] >= 0.4)) else 0
            uit[i] = dicht
        elif vast > 0:
            uit[i] = True
            vast -= 1
    # Alleen een los laatste stukje zonder gezichten telt niet als bewijs: er moet een echt 'dicht bij elkaar' in zitten.
    goed = [False] * len(gez)
    for a, b in reeksen(uit):
        if sum(1 for i in range(a, b) if af[i] and uit[i]) >= 2 or (b - a >= 3 and a > 0 and af[a - 1]):
            for i in range(a, b):
                goed[i] = True
    return goed


def hoofdgezicht(g):
    return max(g, key=lambda t: t[3]) if g else None


def zoek_momenten(gez, bew, piek=None, levendig=(), breed=BREED):
    """Geeft de webcam-momenten: lijst van dicts met van, tot (beeldjes), soort, kracht (0-1) en x (0-1).
    piek = het hoogtepunt in het geluid, levendig = stukken (begin, eind) waarin gelachen of geroepen wordt."""
    n = min(len(gez), len(bew))
    if n < 5 or sum(1 for g in gez[:n] if g) < 0.3 * n:
        return []                                       # (bijna) niemand achter de webcam
    gez, m = gez[:n], glad(bew[:n])
    basis = mediaan(m)
    kand = []
    for a, b in reeksen(samen_reeks(gez)):
        if b - a >= 2:
            kand.append((3.0, a, b, "samen", 1.0))
    # Bewegen: veel meer dan gewoon in deze clip. Met lachen of roepen erbij is het een reactie. Zonder geluid is het
    # meestal iets pakken of een slok nemen: dan moet het echt een groot gebaar zijn.
    hoor = [any(v - 4 <= i < t + 4 for v, t in levendig) for i in range(n)]
    sterk = [max(5.0, 3.5 * basis) if h else max(8.5, 5.0 * basis) for h in hoor]
    for a, b in reeksen([m[i] >= sterk[i] for i in range(n)]):
        if b - a >= 2:
            kand.append((1.0, a, b, "reactie", min(1.0, max(m[i] / (2 * sterk[i]) for i in range(a, b)))))
    if piek is not None and 0 <= piek < n:
        lo, hi = max(0, int(piek) - 5), min(n, int(piek) + 10)
        licht = max(3.0, 1.6 * basis)
        for a, b in reeksen([lo <= i < hi and m[i] >= licht for i in range(n)]):
            if b - a >= 2:
                kand.append((2.0, a, b, "reactie", min(1.0, 0.5 + max(m[a:b]) / (4 * licht))))
    hoogtes = [hoofdgezicht(g)[3] if g else 0.0 for g in gez]
    gewoon = mediaan([h for h in hoogtes if h])
    for a, b in reeksen([h >= 1.5 * gewoon for h in hoogtes]):
        if b - a >= 3 and b - a < 0.25 * n:
            kand.append((0.5, a, b, "dichtbij", 0.6))

    uit = []
    for _, a, b, soort, kracht in sorted(kand, key=lambda k: (-k[0], -k[4], k[1])):
        langst = int((5.0 if soort == "samen" else 3.5) * FPS)
        if b - a > langst - 5:
            top = max(range(a, b), key=lambda i: m[i]) if soort != "samen" else a + (langst - 5) // 2
            a = max(a, min(b - (langst - 5), top - (langst - 5) // 2)); b = a + langst - 5
        a, b = max(0, a - 2), min(n, b + 3)             # iets ervoor, iets erna
        while b - a < 9 and (a > 0 or b < n):           # minstens 1,8 s: korter is een flits
            b = min(n, b + 1)
            if b - a < 9:
                a = max(0, a - 1)
        if soort == "dichtbij" and any(u["soort"] == "dichtbij" for u in uit):
            continue                                    # naar het scherm leunen: een keer is genoeg
        # Minstens 1,5 s ertussen (anders springt het beeld heen en weer), en niet te vaak (hoogstens 1 per 7 seconden, 3 per clip).
        if len(uit) >= min(3, max(1, round(n / FPS / 7.0))) or any(a < u["tot"] + 7 and b > u["van"] - 7 for u in uit):
            continue
        uit.append(dict({"van": a, "tot": b, "soort": soort, "kracht": round(kracht, 2)}, **richting(gez[a:b], soort, breed)))
    return sorted(uit, key=lambda u: u["van"])


def richting(gez, soort, breed=BREED):
    """Waar moet de webcam heen kijken? x = midden, breedte = hoeveel er in beeld moet (allebei 0-1 van de webcam)."""
    links, rechts = [], []
    for g in gez:
        if not g:
            continue
        kies = g if (soort in ("samen", "allen") and len(g) > 1) else [hoofdgezicht(g)]
        links.append(min(k[0] - 1.2 * k[2] for k in kies))
        rechts.append(max(k[0] + 1.2 * k[2] for k in kies))
    if not links:
        return {"x": 0.5, "breedte": 1.0}
    if soort == "allen":                        # de hele clip lang: ook wie een stuk opzij gaat, blijft in beeld
        links, rechts = sorted(links)[len(links) // 10], sorted(rechts)[-1 - len(rechts) // 10]
        links, rechts = max(0, links), min(breed, rechts)
    else:
        links, rechts = mediaan(links), mediaan(rechts)
    return {"x": round(min(1.0, max(0.0, (links + rechts) / 2 / breed)), 3),
            "breedte": round(min(1.0, max(0.1, (rechts - links) / breed)), 3)}


def overzicht(gez, bew, spel):
    """Getallen over de hele clip, voor het kiezen van de opmaak."""
    n = max(1, len(gez))
    twee = sum(1 for g in gez if len(g) >= 2) / n
    r = richting(gez, "allen" if twee >= 0.5 else "een")
    return {"gezicht": round(sum(1 for g in gez if g) / n, 2), "mensen": 2 if twee >= 0.5 else 1 if any(gez) else 0,
            "webcam": round(mediaan(bew), 1), "spel": round(sum(spel) / max(1, len(spel)), 1),
            "x": r["x"], "breedte": r["breedte"]}


# ----------------------------------------------------------------------------- start
def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("--cam", default="")
    ap.add_argument("--start", type=float, default=0.0)
    ap.add_argument("--eind", type=float, default=0.0)
    ap.add_argument("--piek", type=float, default=-1.0)
    ap.add_argument("--levendig", default="")           # stukken waarin gelachen of geroepen wordt (viraal.py)
    ap.add_argument("--ffmpeg", default="ffmpeg")
    ap.add_argument("--model", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "gezicht.onnx"))
    ap.add_argument("--kaart", action="store_true")     # alleen meten hoeveel landkaart er in beeld is
    ap.add_argument("--staand", action="store_true")    # bij --kaart: een klare staande clip in plaats van een opname
    a = ap.parse_args()
    S, duur = max(0.0, a.start), a.eind - max(0.0, a.start)
    if duur < 1:
        print(json.dumps({"fout": "te kort"})); return
    if a.kaart:
        try:
            print(json.dumps({"kaart": kaart_deel(a.ffmpeg, a.video, S, duur, a.staand)}))
        except Exception as e:
            print(json.dumps({"fout": ("%s: %s" % (type(e).__name__, e))[:300]}))
        return
    uit = {"versie": 1, "momenten": []}
    try:
        if a.cam:
            x, y, b, h = [int(v) for v in a.cam.split(",")]
            rand = max(8, int(round(h * 0.06)))        # het gekleurde kader om de webcam telt niet mee
            x, y, b, h = x + rand, y + rand, b - 2 * rand, h - 2 * rand
            hoog = min(640, int(round(BREED * h / b / 2)) * 2)
            film = lees_beeld(a.ffmpeg, a.video, S, duur, "crop=%d:%d:%d:%d" % (b, h, x, y), BREED, hoog, 3)
            zoeker = Gezichten(a.model)
            gez = [zoeker.zoek(f) for f in film]
            bew = beweging(film[:, 2::4, 2::4].mean(axis=3))
            links = x - rand                            # het spel: alles links van de webcam
        else:
            gez, bew, links = [], [], 1920
        spelbeeld = lees_beeld(a.ffmpeg, a.video, S, duur, "crop=%d:1080:0:0" % max(640, links), 96, 72, 1)
        spel = beweging(spelbeeld)
        piek = (a.piek - S) * FPS if a.piek >= S else None
        levendig = [[(float(v) - S) * FPS for v in d.split("-")] for d in a.levendig.split(",") if d]
        for m in zoek_momenten(gez, bew, piek, levendig):
            m["van"], m["tot"] = round(S + m["van"] / FPS, 2), round(S + m["tot"] / FPS, 2)
            uit["momenten"].append(m)
        uit["clip"] = overzicht(gez, bew, spel)
        uit["clip"]["stil"] = stilstand(spelbeeld)
        uit["clip"]["donker"], uit["clip"]["leeg"] = niets_te_zien(spelbeeld)
    except Exception as e:
        uit = {"fout": ("%s: %s" % (type(e).__name__, e))[:300]}
    print(json.dumps(uit))


if __name__ == "__main__":
    main()
