"""Kliplab: waar gaat een gesprek over, waar begint dat onderwerp en waar is het klaar?

Zonder Claude en zonder internet. Werkt met drie dingen samen:
 - betekenis: passen de woorden voor en na een zinsovergang bij elkaar? (taal-nl.npz: 40.000 Nederlandse woorden)
 - taal: "o ja, trouwens" begint iets nieuws, "want", "dus" of een antwoord op een vraag gaat door
 - stilte: hoe langer het stil is, hoe eerder er iets nieuws begint.
Gebruikt door viraal.py. Tests: tests/test_onderwerp.py (gesprekken in tests/gesprekken.txt)."""
import os
import re

import numpy as np

STOP = set("""de het een en of ik jij je hij zij ze we wij jullie u me mij mijn jouw jou ons onze hun hen haar zijn hem is was ben bent waren wordt
worden werd heb hebt heeft hebben had hadden dat die dit deze wat wie waar hoe waarom wanneer welke als dan maar want dus ook nog al niet geen wel
ja nee nou oké ok oh o ah hé hey zo er hier daar in op aan van voor met naar bij uit over door om te tot af toch even gewoon echt eigenlijk eens joh
hoor zeg heel erg veel meer zou zal zullen kan kun kunnen moet moeten mag wil willen ga gaat gaan doe doet doen gedaan kom komt komen gaf laat
iets niks niets iemand alles alle allemaal weer eerst straks nu toen omdat zei zegt zeggen weet weten goed gewoonweg z'n m'n d'r 't 'n één twee drie
echter hele helemaal bijna net pas samen terug mee weg eraf erin eruit zelf misschien denk dacht geloof volgens mij vind""".split())
VERVOLG = re.compile(r"^(?:ja|nee|jawel|maar|want|dus|en|omdat|dat|die|wat\?|welke|hoezo|waarom|toen|o ja\?|echt|precies|daarom|dan|nou\?|wacht)\b", re.I)
NIEUW = re.compile(r"^(?:o ja|trouwens|moet je horen|weet je|heb je|heb ik|heb jij|zullen we|hoe laat|mijn|er (?:is|loopt|zit|staat|komt)|kijk|"
                   r"welkom|hoi|hallo|wie heeft|we moeten|ik heb)\b|\btrouwens\b", re.I)
SPRONG = re.compile(r"^(?:oké|goed|zo|nou|kijk|pas op|hé|sst+|wacht)\b", re.I)
SLOT = re.compile(r"^(?:dus|daarom|en dat allemaal|uiteindelijk|nou ja|kortom|zie je)\b|"
                  r"\b(?:ooit|voor altijd|gewoon de|had (?:ik )?(?:het )?toch gezegd|zei ik toch)\b", re.I)
# Twee werelden waar een stream tussen wisselt: wat er in het spel gebeurt en wat er thuis speelt.
SPEL = """schieten wapen vijand munitie granaat soldaat missie kogels zombie draak zwaard level basis helikopter tank race
bewaker opdracht dood kist helm""".split()
THUIS = """moeder vader kind keuken eten slapen werk school buren kapper vakantie winkel bed huis koken zus feest dokter geld
verhuizen""".split()

# Hoe zwaar elk signaal telt voor "hier begint iets nieuws". Berekend uit de gesprekken in tests/gesprekken.txt. Op gesprekken
# die niet meetelden bij het berekenen zat het einde in 86% van de keren hoogstens een zin ernaast (alleen op stilte: 39%).
GEWICHT = {'c3': -4.79,
 'c5': -1.68,
 'cos': 0.89,
 'domein': 3.88,
 'nieuw': 1.78,
 'spring': 2.02,
 'verv': -1.34,
 'vraag': -2.36,
 'slot': 2.25,
 'kort': -1.31,
 'c52': -2.41,
 'c25': -2.03,
 'vraagnieuw': 1.25}
BASIS = 1.7
STILTE = 0.9              # per seconde stilte meer dan 0,8 s (telt tot 4 s)


def kaal(w):
    return re.sub(r"[^\w']", "", w.lower())


class Kennis:
    def __init__(self, pad):
        with np.load(pad) as f:
            z = {k: f[k] for k in f.files}
        self.ix = {w: i for i, w in enumerate(z["woorden"].tobytes().decode("utf-8").split("\n"))}
        b = z["beeld"].astype("f4")
        self.b = b / (np.linalg.norm(b, axis=1, keepdims=True) + 1e-9)
        self.g = z["gewicht"].astype("f4") / 255
        a, b = [np.mean([self.b[self.ix[w]] for w in l if w in self.ix], 0) for l in (SPEL, THUIS)]
        self.as_ = a / np.linalg.norm(a) - b / np.linalg.norm(b)

    def zin(self, tekst):
        uit = []
        for w in tekst.split():
            v = kaal(w)
            if len(v) < 3 or v in STOP:
                continue
            i = self.ix.get(v, -1)
            if i < 0:                               # samenstelling: het laatste deel zegt het meest (rookgranaat)
                for k in range(3, len(v) - 3):
                    if v[k:] in self.ix and v[k:] not in STOP:
                        i = self.ix[v[k:]]
                        break
            uit.append((v, i, float(self.g[i]) if i >= 0 else 0.9))
        return uit

    def lijkt(self, a, b):
        """Hetzelfde woord (ook stoel en stoelen): 1. Anders hoe dicht de betekenis bij elkaar ligt."""
        kort = min(len(a[0]), len(b[0]))
        stam = max(4, kort - 2)
        if a[0] == b[0] or (kort >= 4 and a[0][:stam] == b[0][:stam]):
            return 1.0
        if a[1] < 0 or b[1] < 0:
            return 0.0
        return max(0.0, float(self.b[a[1]] @ self.b[b[1]]))


def samenhang(k, A, B):
    """Hoe goed passen de woorden van twee stukken bij elkaar (0-1)? None = te weinig woorden om dat te zeggen."""
    if not A or not B:
        return None

    def kant(X, Y):
        return sum(max(k.lijkt(x, y) for y in Y) * x[2] for x in X) / max(1e-6, sum(x[2] for x in X))

    return (kant(A, B) + kant(B, A)) / 2


def _richting(k, W):
    """De betekenis van een stuk tekst als een pijl. None = geen bekende woorden."""
    W = [w for w in W if w[1] >= 0]
    if not W:
        return None
    v = sum(k.b[w[1]] * w[2] for w in W)
    return v / (np.linalg.norm(v) + 1e-9)


def _wereld(k, W):
    """Hoger = gaat over het spel, lager = gaat over thuis."""
    W = [w for w in W if w[1] >= 0]
    return sum(float(k.b[w[1]] @ k.as_) * w[2] for w in W) / (sum(w[2] for w in W) + 0.5) if W else 0.0


def grenzen(k, Z):
    """Z = [(tekst, van, tot)] in seconden. Per overgang hoe sterk er iets nieuws begint (0 = kan allebei)."""
    W, uit, n = [k.zin(z[0]) for z in Z], [], len(Z)

    def stukje(a, b):
        return [w for x in W[max(0, a):b] for w in x]

    def past(voor, na):
        c = samenhang(k, stukje(i - voor + 1, i + 1), stukje(i + 1, i + 1 + na))
        return 0.4 if c is None else c

    for i in range(n - 1):
        vorige, volgende = Z[i][0].strip(), Z[i + 1][0].strip()
        lang = len(volgende.split()) > 3
        a, b = stukje(i - 3, i + 1), stukje(i + 1, i + 5)
        ra, rb = _richting(k, a), _richting(k, b)
        f = {"c3": past(3, 3), "c5": past(5, 5), "c52": past(5, 2), "c25": past(2, 5),
             "cos": float(ra @ rb) if ra is not None and rb is not None else 0.3,
             "domein": abs(_wereld(k, a) - _wereld(k, b)),
             "nieuw": bool(NIEUW.search(volgende)), "spring": bool(SPRONG.search(volgende)), "verv": bool(VERVOLG.search(volgende)),
             "vraag": vorige.endswith("?"), "slot": bool(SLOT.search(vorige)), "kort": not lang,
             "vraagnieuw": i + 1 < n - 1 and volgende.endswith("?") and lang}
        stil = min(4.0, max(0.0, Z[i + 1][1] - Z[i][2]))
        uit.append(BASIS + sum(GEWICHT[x] * f[x] for x in GEWICHT) + STILTE * (stil - 0.8))
    return uit


def _log_kans(x):
    return -float(np.log1p(np.exp(-x)))


def stuk(g, a, b):
    """g = grenzen, zin a tot en met b is de kern. Geeft (eerste zin, laatste zin) van het onderwerp: aan elke kant de
    overgang die het best past, als het daarvoor nog hetzelfde onderwerp was."""
    uit = []
    for rij in (g[:a][::-1], g[b:]):
        som, beste, waar = 0.0, -1e9, 0
        for i, x in enumerate(list(rij) + [1.0]):          # de rand van het stuk telt als een mogelijke grens
            if som + _log_kans(x) > beste:
                beste, waar = som + _log_kans(x), i
            som += _log_kans(-x)
        uit.append(waar)
    return a - uit[0], b + uit[1]


def is_slot(tekst):
    """Klinkt deze zin als een conclusie ("dus nu moeten wij...", "dat is het raarste wat ik ooit...")?"""
    return bool(SLOT.search(tekst.strip()))


def woorden_over(k, Z, hoeveel=2):
    """Waar gaat het over? Alleen woorden die minstens twee keer vallen (ook als meervoud), de meest zeggende eerst."""
    alle = [w for z in Z for w in k.zin(z[0]) if w[1] >= 0 and len(w[0]) >= 4]
    uit = []
    for w in alle:
        n = sum(1 for x in alle if x[0][:max(4, len(x[0]) - 2)] == w[0][:max(4, len(x[0]) - 2)] or x[0] == w[0])
        if n >= 2 and not any(u[1][:4] == w[0][:4] for u in uit):
            uit.append((n * w[2], w[0]))
    return [w for _, w in sorted(uit, key=lambda x: -x[0])[:hoeveel]]


_kennis = {}


def laad(pad=None):
    """De woordkennis, of None als het bestand er niet is (dan werkt Kliplab zoals vroeger)."""
    pad = pad or os.path.join(os.path.dirname(os.path.abspath(__file__)), "taal-nl.npz")
    if pad not in _kennis:
        try:
            _kennis[pad] = Kennis(pad)
        except (OSError, KeyError, ValueError):
            _kennis[pad] = None
    return _kennis[pad]
