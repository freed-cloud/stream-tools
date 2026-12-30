#!/usr/bin/env python3
"""Kliplab - zoekt waar de webcam in beeld staat, bij elke indeling van je stream.

Gebruik:
  python -E -P webcam.py clip.mp4 --duur D [--hint X,Y,B,H] [--ffmpeg pad] [--model gezicht.onnx]

Hoe het werkt (alles op deze pc):
  1. Pakt beelden verspreid over de clip en zoekt daar gezichten in. Een gezicht dat steeds op dezelfde plek zit,
     hoort bij de webcam. Gezichten in het spel zitten telkens ergens anders.
  2. Zoekt om dat gezicht heen de rand van de webcam: rechte lijnen die in (bijna) elk beeld op dezelfde plek staan,
     terwijl het spel eromheen verandert. De kleur en de vorm van het kader maken niet uit.
  --hint is de plek uit een andere clip van dezelfde stream. Staan de randen daar ook in deze clip, dan geldt die,
  ook als er even niemand in beeld is.

Uitvoer: JSON op stdout: {"cam": [x, y, breed, hoog] of null, "bron": "gezicht" of "hint"}. De maten gelden voor een
beeld van 1920x1080. Er wordt niets weggeschreven.
Zonder webcam komen erbij: "niemand" (true: er zit ook nergens een gezicht op een vaste plek) en "stil" (0 tot 1:
in welk deel van de clip het beeld stilstaat). Allebei hoog = het start- of pauzescherm van de stream.
"""
import argparse
import json
import os
import subprocess
import sys

BEELDEN = 12                # zoveel beelden uit de clip
W, H = 960, 540             # hierop zoeken we de randen (de helft van 1920x1080)
VERHOUDING = (1.0, 2.6)     # breedte gedeeld door hoogte van een webcam
MIN_RAND = 0.70             # zoveel van elke zijde moet een vaste lijn zijn
STIL_PUNT = 12              # zoveel moet een punt veranderen (0-255) om mee te tellen als beweging
STIL_DEEL = 0.06            # verandert er minder dan dit deel van het beeld, dan staat het stil (sterretjes mogen knipperen)


def lees_beelden(ffmpeg, pad, duur, aantal=BEELDEN):
    import numpy as np
    uit = []
    for i in range(aantal):
        t = duur * (i + 0.5) / aantal
        r = subprocess.run([ffmpeg, "-v", "error", "-ss", "%.3f" % t, "-i", pad, "-frames:v", "1", "-an",
                            "-vf", "scale=1920:1080", "-pix_fmt", "rgb24", "-f", "rawvideo", "-"],
                           capture_output=True, timeout=120)
        if len(r.stdout) == 1920 * 1080 * 3:
            uit.append(np.frombuffer(r.stdout, dtype=np.uint8).reshape(1080, 1920, 3))
    return uit


def gezichten_in(beeld, zoeker):
    """Gezichten in een heel beeld (x, y, breed, hoog in 1920x1080). Kijkt in overlappende stukken op ware grootte
    (een kleine webcam geeft anders te kleine gezichten) en een keer in het hele beeld (een heel grote webcam)."""
    import numpy as np
    ruw = [(3 * g[0], 3 * g[1], 3 * g[2], 3 * g[3], g[4]) for g in zoeker.zoek(np.ascontiguousarray(beeld[::3, ::3]))]
    for y in (0, 440):
        for x in (0, 427, 853, 1280):
            stuk = np.ascontiguousarray(beeld[y:y + 640, x:x + 640])
            ruw += [(x + g[0], y + g[1], g[2], g[3], g[4]) for g in zoeker.zoek(stuk)]
    uit = []
    for g in sorted(ruw, key=lambda t: -t[4]):
        if g[3] >= 24 and all(abs(g[0] - o[0]) > 0.5 * o[2] or abs(g[1] - o[1]) > 0.5 * o[3] for o in uit):
            uit.append(g)
    return uit


def vaste_plekken(gez, deel=0.35):
    """Plekken waar in minstens `deel` van de beelden een gezicht zit: (x, y, breed, hoog, hoe vaak). `gez` is per
    beeld een lijst gezichten. Een streamer beweegt, dus binnen anderhalf gezicht telt als dezelfde plek."""
    uit, alles = [], [(i, g) for i, rij in enumerate(gez) for g in rij]
    for _, g in alles:
        bij = [(i, o) for i, o in alles if abs(o[0] - g[0]) <= 1.5 * g[2] and abs(o[1] - g[1]) <= 1.0 * g[3]
               and 0.5 <= o[3] / g[3] <= 2.0]
        n = len({i for i, _ in bij})
        if n < max(2, deel * len(gez)):
            continue
        m = [sorted(o[k] for _, o in bij)[len(bij) // 2] for k in range(4)]
        uit.append((m[0], m[1], m[2], m[3], n))
    schoon = []
    # Vaak en groot eerst: op de webcam is een gezicht bijna altijd groter dan in een menu of bij een personage.
    for p in sorted(uit, key=lambda p: -p[4] * p[3]):
        if all(abs(p[0] - o[0]) > o[2] or abs(p[1] - o[1]) > o[3] for o in schoon):
            schoon.append(p)
    return schoon


LEEFT = 4.0                 # zoveel verandert het beeld rond iemand die gewoon beweegt
LEEFT_STIL = 0.8            # en rond iemand die bijna stilzit (gemeten 1,1 tot 3,1; een plaatje blijft bij 0)


def leeft(beelden, plek, grens=LEEFT):
    """Verandert het beeld rond dit gezicht? Een echt mens zit nooit doodstil; een plaatje in een menu van het spel wel."""
    import numpy as np
    x, y, b, h = plek[:4]
    x0, x1, y0, y1 = max(0, int(x - b)), int(x + b) + 1, max(0, int(y - h)), int(y + h) + 1
    s = [f[y0:y1:2, x0:x1:2].astype(np.int16) for f in beelden]
    v = sorted(float(np.abs(a - c).mean()) for a, c in zip(s, s[1:]))
    return bool(v) and v[len(v) // 2] >= grens


def stilstand(beelden):
    """In welk deel van de clip staat het beeld stil (0 tot 1)? Vergelijkt steeds twee opeenvolgende beelden, sterk
    verkleind: knipperende lampjes of een teller op een startscherm maken dan niet uit."""
    import numpy as np
    k = [b[:1080, :1920].reshape(36, 30, 64, 30, 3).mean(axis=(1, 3, 4)) for b in beelden]
    v = [float((np.abs(a - c) > STIL_PUNT).mean()) for a, c in zip(k, k[1:])]
    return round(sum(1 for x in v if x <= STIL_DEEL) / len(v), 2) if v else 0.0


def vaste_lijnen(beelden):
    """Per punt (op halve grootte): in welk deel van de beelden loopt hier een rechtopstaande / liggende rand?"""
    import numpy as np
    staand, liggend = np.zeros((H, W), np.float32), np.zeros((H, W), np.float32)
    for b in beelden:
        g = b[::2, ::2].astype(np.int16).max(axis=2) if b.shape[0] == 1080 else b.astype(np.int16)
        k = b[::2, ::2].astype(np.int16) if b.shape[0] == 1080 else None
        for doel, as_ in ((staand, 1), (liggend, 0)):
            # Verschil over 2 punten, op de kleur die het meest verschilt: ook een rand met gelijke helderheid telt.
            d = np.abs(np.diff(k, axis=as_)).max(axis=2) if k is not None else np.abs(np.diff(g, axis=as_))
            if as_ == 1:
                doel[:, 1:] += d >= 18
            else:
                doel[1:, :] += d >= 18
    n = max(1, len(beelden))
    # Een punt links of rechts (boven of onder) ernaast telt mee: verkleinen schuift een lijn soms een punt op.
    s, l = staand / n, liggend / n
    s[:, 1:-1] = np.maximum(s[:, 1:-1], np.maximum(s[:, :-2], s[:, 2:]))
    l[1:-1, :] = np.maximum(l[1:-1, :], np.maximum(l[:-2, :], l[2:, :]))
    return s >= 0.6, l >= 0.6


class Randen:
    """Hoeveel van een zijde is een vaste lijn? Met opgetelde tabellen, zodat duizenden kaders snel te meten zijn.
    De rand van het scherm telt ook als zijde: een webcam staat vaak strak in een hoek."""

    def __init__(self, staand, liggend):
        import numpy as np
        self.s = np.vstack([np.zeros((1, W), np.int32), np.cumsum(staand, axis=0, dtype=np.int32)])
        self.l = np.hstack([np.zeros((H, 1), np.int32), np.cumsum(liggend, axis=1, dtype=np.int32)])

    def zij(self, x, y0, y1):
        if x <= 1 or x >= W - 2:
            return 0.8
        return float(self.s[y1, x] - self.s[y0, x]) / max(1, y1 - y0)

    def vlak(self, y, x0, x1):
        if y <= 1 or y >= H - 2:
            return 0.8
        return float(self.l[y, x1] - self.l[y, x0]) / max(1, x1 - x0)

    def kader(self, x0, y0, x1, y1):
        """De vier zijden van een kader, zonder de hoeken (die zijn vaak rond of versierd)."""
        hx, hy = int(0.08 * (x1 - x0)), int(0.08 * (y1 - y0))
        return (self.zij(x0, y0 + hy, y1 - hy), self.zij(x1, y0 + hy, y1 - hy),
                self.vlak(y0, x0 + hx, x1 - hx), self.vlak(y1, x0 + hx, x1 - hx))


def _toppen(rij, hoeveel=14):
    """De sterkste lijnen (plek, sterkte), minstens 3 punten uit elkaar."""
    uit = []
    for v, p in sorted(rij, reverse=True):
        if v < 0.45 or len(uit) >= hoeveel:
            break
        if all(abs(p - q) >= 3 for q in uit):
            uit.append(p)
    return uit


def kader_om(randen, plek, anderen=()):
    """Het beste kader om een vast gezicht: (x, y, breed, hoog) in 1920x1080, of None. `anderen` zijn de andere vaste
    gezichten: een kader waar die ook in zitten (samen achter de webcam) krijgt voorrang boven een lijn ertussen."""
    gx, gy, gb, gh = [v / 2.0 for v in plek[:4]]
    l0, r0, b0, o0 = int(gx - gb * 0.6), int(gx + gb * 0.6), int(gy - gh * 0.6), int(gy + gh * 0.6)
    if l0 < 0 or b0 < 0 or r0 >= W or o0 >= H or gb < 4:
        l0, b0, r0, o0 = max(1, l0), max(1, b0), min(W - 2, r0), min(H - 2, o0)
    ver = int(9 * gh)                                   # verder dan 9 gezichten weg zoeken we de rand niet
    links = _toppen([(randen.zij(x, b0, o0), x) for x in range(max(2, l0 - ver), l0)]) + ([0] if l0 - ver <= 0 else [])
    rechts = _toppen([(randen.zij(x, b0, o0), x) for x in range(r0 + 1, min(W - 2, r0 + ver))]) + ([W - 1] if r0 + ver >= W else [])
    boven = _toppen([(randen.vlak(y, l0, r0), y) for y in range(max(2, b0 - ver), b0)]) + ([0] if b0 - ver <= 0 else [])
    onder = _toppen([(randen.vlak(y, l0, r0), y) for y in range(o0 + 1, min(H - 2, o0 + ver))]) + ([H - 1] if o0 + ver >= H else [])
    beste, punt = None, 0.0
    for x0 in links:
        for x1 in rechts:
            b = x1 - x0
            if b < 70 or b > 0.7 * W:
                continue
            for y0 in boven:
                for y1 in onder:
                    h = y1 - y0
                    if h < 45 or not VERHOUDING[0] <= b / float(h) <= VERHOUDING[1] or not 1.3 * gh <= h <= 8 * gh:
                        continue
                    z = randen.kader(x0, y0, x1, y1)
                    # Een zijde mag deels wegvallen (sieranden, een zelfde kleur in het spel), maar niet twee.
                    laag = sorted(z)
                    if laag[0] < 0.45 or laag[1] < MIN_RAND:
                        continue
                    schermrand = sum(1 for v in (x0 <= 1, y0 <= 1, x1 >= W - 2, y1 >= H - 2) if v)
                    if schermrand > 2:
                        continue
                    p = sum(z) + laag[0] - 0.4 * abs(b / float(h) - 16 / 9.0)
                    p += 0.3 * sum(1 for o in anderen if x0 < o[0] / 2 < x1 and y0 < o[1] / 2 < y1)
                    if p > punt:
                        beste, punt = (x0, y0, x1, y1), p
    if not beste:
        return None
    x0, y0, x1, y1 = [2 * v for v in beste]
    return netjes(x0, y0, x1 - x0 + (2 if x1 >= 1918 else 0), y1 - y0 + (2 if y1 >= 1078 else 0))


def netjes(x, y, b, h):
    """Even maten (dat wil ffmpeg) en binnen het beeld."""
    x, y = max(0, int(x)), max(0, int(y))
    b, h = min(1920 - x, int(b)), min(1080 - y, int(h))
    return [x, y, b - b % 2, h - h % 2]


def zoek(beelden, gez, hint=None):
    """Geeft (cam, bron). `gez` is per beeld een lijst gezichten in 1920x1080."""
    randen = Randen(*vaste_lijnen(beelden))
    if hint:
        x, y, b, h = [v / 2.0 for v in hint]
        beste = max(min(randen.kader(int(x) + dx, int(y) + dy, min(W - 1, int(x + b) + dx), min(H - 1, int(y + h) + dy)))
                    for dx in (-1, 0, 1) for dy in (-1, 0, 1))
        if beste >= 0.45:
            return list(hint), "hint"
    # Eerst iemand die beweegt. Vinden we die niet, dan iemand die bijna stilzit (samen praten, op de kaart kijken).
    for grens in (LEEFT, LEEFT_STIL):
        plekken = [p for p in vaste_plekken(gez) if leeft(beelden, p, grens)]
        for plek in plekken:
            kader = kader_om(randen, plek, [p for p in plekken if p is not plek])
            if kader:
                return kader, "gezicht"
    return None, ""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("--duur", type=float, default=0.0)
    ap.add_argument("--hint", default="")
    ap.add_argument("--ffmpeg", default="ffmpeg")
    ap.add_argument("--model", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "gezicht.onnx"))
    a = ap.parse_args()
    try:
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        from beeld import Gezichten
        beelden = lees_beelden(a.ffmpeg, a.video, max(1.0, a.duur))
        if len(beelden) < 4:
            print(json.dumps({"cam": None, "fout": "te weinig beelden"})); return
        zoeker = Gezichten(a.model)
        hint = [int(v) for v in a.hint.split(",")] if a.hint else None
        gez = [gezichten_in(b, zoeker) for b in beelden]
        cam, bron = zoek(beelden, gez, hint)
        uit = {"cam": cam, "bron": bron}
        if not cam:
            uit["niemand"] = not vaste_plekken(gez)     # ook iemand die doodstil zit is iemand
            uit["stil"] = stilstand(beelden)
        print(json.dumps(uit))
    except Exception as e:
        print(json.dumps({"cam": None, "fout": ("%s: %s" % (type(e).__name__, e))[:300]}))


if __name__ == "__main__":
    main()
