#!/usr/bin/env python3
"""Kliplab - een clip klaarmaken om viraal te gaan (versie 1).

Gebruik:
  python -E -P viraal.py clip.mp4 --start S --eind E [--moment A,B] [--sterk] [--ondertitels]
                         [--model large-v3] [--taal nl] [--prompt "..."] [--namen "Anne;Tadek"] [--verbeter "fout=goed;..."] [--max 60] [--min 10] [--ffmpeg pad]

Wat het doet (alles op deze pc):
  1. Zoekt in het geluid het hoogtepunt: lachen, gillen, hard roepen (zelfde kenmerken als zoek_momenten.py).
  2. Kiest het stuk dat in de staande clip komt ("sterke start", met --sterk):
       - komt het hoogtepunt snel: de clip begint ongeveer 3 seconden ervoor;
       - komt het pas laat: eerst 2 seconden van het hoogtepunt (teaser), daarna het verhaal;
       - loopt het gesprek voor of na het moment gewoon door, dan gaat dat mee (de aanleiding en de reactie). Is
         het daarna stil, dan blijft de clip kort. Zo wordt een clip alleen langer als het moment dat nodig heeft;
       - nooit langer dan --max seconden, nooit korter dan --min seconden.
       - het begin en het eind volgen het onderwerp van het gesprek (onderwerp.py), als dat er vlakbij ligt.
     Met ondertitels begint en eindigt de clip niet midden in een zin, en krijgt een vraag aan het eind zijn antwoord.
  3. Schrijft uit wat er gezegd wordt, met de tijd van elk woord (met --ondertitels, via faster-whisper).
     Bekende verzinsels van Whisper bij stilte of muziek worden weggelaten en scheldwoorden worden afgeplakt. Namen uit --namen
     krijgen de goede schrijfwijze, en zinnen die niet goed te verstaan waren blijven weg.

Uitvoer: JSON op stdout, met tijden in seconden vanaf het begin van het bestand.
Alleen het videobestand wordt gelezen (via ffmpeg); er wordt niets weggeschreven.
"""
import argparse
import json
import os
import re
import subprocess
import sys
import unicodedata

SR = 16000
N, H = 512, 320           # venster 32 ms, stap 20 ms (50 per seconde)
PER_SEC = 10              # de planning werkt in stapjes van 0,1 s

# Zinnen die Whisper verzint bij stilte, muziek of gelach (vooral in het Nederlands).
VERZINSELS = (
    "amara.org", "ondertiteling", "ondertiteld door", "ondertitels door", "bedankt voor het kijken",
    "bedankt voor het luisteren", "dank je wel voor het kijken", "tv gelderland", "abonneer",
    "like en subscribe", "www.", ".com", "copyright", "muziek speelt", "[muziek]", "(muziek)", "zang en muziek",
)
# Woorden die niet in een gezinsvriendelijke ondertitel horen (worden k*** in plaats van weggelaten,
# zodat de ondertitel gelijk blijft lopen met wat je hoort). Ook samenstellingen die ermee beginnen.
# (Niet als begin: "hoer" en "flikker", anders worden ook "hoera" en "flikkeren" afgeplakt.)
SCHELD_BEGIN = ("kanker", "kut", "tering", "tyfus", "fuck", "godverdom", "klootzak", "mongool",
                "faggot", "nigger", "nigga", "nikker", "retard", "spleetog", "spleetoog")
# Deze komen ook midden in een woord voor ("motherfucking", "gefuckt", "bullshit").
SCHELD_MIDDEN = ("fuck", "shit", "kanker", "godverdom")
SCHELD_HEEL = {"godver", "kk", "kkr", "shit", "lul", "kolere", "pleuris", "fck", "wtf", "hoer", "hoeren",
               "flikker", "flikkers", "bitch", "bitches", "asshole", "assholes", "cunt", "cunts",
               "whore", "whores", "fag", "fags", "tranny", "trannys", "neger", "negers", "kaffer", "kaffers"}


# ----------------------------------------------------------------------------- geluid
def lees_geluid(ffmpeg, pad, start, duur, spoor=0):
    import numpy as np
    cmd = [ffmpeg, "-v", "error", "-ss", "%.3f" % max(0.0, start), "-i", pad, "-t", "%.3f" % max(0.1, duur),
           "-map", "0:a:%d" % spoor, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"]
    return np.frombuffer(subprocess.run(cmd, check=True, capture_output=True).stdout, dtype=np.float32)


def kenmerken(x):
    """Per stap van 20 ms: hardheid van het stemgebied, hoe 'stemachtig' het klinkt, en de toonhoogte.
    (Zelfde berekening als in zoek_momenten.py.)"""
    import numpy as np
    nf = max(0, (len(x) - N) // H)
    win = np.hanning(N).astype(np.float32)
    f = np.fft.rfftfreq(N, 1 / SR)
    band = (f >= 300) & (f < 3400)
    db = np.empty(nf, np.float32); harm = np.empty(nf, np.float32); f0 = np.empty(nf, np.float32)
    idx = np.arange(N)[None, :]
    for a in range(0, nf, 20000):
        e = min(nf, a + 20000)
        fr = x[(np.arange(a, e) * H)[:, None] + idx] * win
        p = np.abs(np.fft.rfft(fr, axis=1)) ** 2
        db[a:e] = 10 * np.log10(p[:, band].mean(1) + 1e-12)
        r = np.fft.irfft(p, axis=1)
        seg = r[:, 32:161]                       # toonhoogte tussen 100 en 500 Hz
        harm[a:e] = seg.max(1) / (r[:, 0] + 1e-12)
        f0[a:e] = SR / (seg.argmax(1) + 32)
    return db, harm, f0


def lach_treinen(hv):
    """Het 'ha-ha-ha'-ritme: 3 of meer korte, hoge stemstootjes vlak na elkaar. (Zelfde als zoek_momenten.py.)"""
    import numpy as np
    trein = np.zeros(len(hv), dtype=np.float32)
    d = np.diff(np.concatenate(([0], hv.astype(np.int8), [0])))
    begin = np.flatnonzero(d == 1); eind = np.flatnonzero(d == -1)
    kort = (eind - begin >= 2) & (eind - begin <= 15)
    begin, eind = begin[kort], eind[kort]
    i = 0
    while i < len(begin):
        j = i
        while j + 1 < len(begin) and 6 <= begin[j + 1] - begin[j] <= 22:
            j += 1
        if j - i >= 2:
            trein[begin[i]:eind[j]] = 1.0
        i = j + 1
    return trein


def spraak(x, m, db5):
    """Per 0,1 s: wordt er gepraat? Met de spraakherkenner van faster-whisper (Silero), anders op hardheid."""
    import numpy as np
    try:
        from faster_whisper.vad import VadOptions, get_speech_timestamps
        sp = np.zeros(m, dtype=np.float32)
        opties = VadOptions(threshold=0.5, min_speech_duration_ms=200, min_silence_duration_ms=300, speech_pad_ms=100)
        for seg in get_speech_timestamps(x, opties, sampling_rate=SR):
            sp[seg["start"] * PER_SEC // SR:seg["end"] * PER_SEC // SR + 1] = 1.0
        return sp[:m], "vad"
    except Exception:
        # Geen spraakherkenner: alles wat duidelijk harder is dan het zachtste kwart telt als stem.
        if not len(db5):
            return np.zeros(m, dtype=np.float32), "hardheid"
        drempel = float(np.percentile(db5, 25)) + 6.0
        return (db5 > drempel).astype(np.float32)[:m], "hardheid"


def glad(sig, w):
    """Voortschrijdend gemiddelde over w stapjes (zelfde lengte als het signaal)."""
    import numpy as np
    if w <= 1 or len(sig) == 0:
        return np.asarray(sig, dtype=np.float32)
    return np.convolve(sig, np.ones(w, dtype=np.float32) / w, mode="same")


def analyseer(x):
    """Geeft per 0,1 s: interesse (lachen + hard, afgevlakt over 1 s), lachen, hard en spraak."""
    import numpy as np
    m = int(len(x) * PER_SEC // SR)
    db, harm, f0 = kenmerken(x)
    m = min(m, len(db) // 5)
    if m <= 0:
        return {"interesse": [], "lach": [], "luid": [], "sp": [], "spraakbron": "geen"}
    db, harm, f0 = db[:m * 5], harm[:m * 5], f0[:m * 5]
    db5 = db.reshape(m, 5).mean(1)
    sp, bron = spraak(x, m, db5)
    sp_f = np.repeat(sp, 5) > 0.5
    stem = db[sp_f & (harm > 0.45)]
    # Gewone praathardheid in deze clip: het rustigere deel van het praten (30e percentiel).
    basis = float(np.percentile(stem, 30)) if len(stem) >= 150 else float(np.median(db))
    hv = (harm > 0.55) & (f0 > 280) & (db > basis + 8)             # hoge, luide stem
    trein = lach_treinen(hv)
    hv1 = hv.reshape(m, 5).mean(1)
    tr1 = trein.reshape(m, 5).max(1)
    lach = hv1 + 1.5 * tr1
    luid = ((db > basis + 12) & (harm > 0.45)).reshape(m, 5).mean(1)
    interesse = glad(lach + 0.7 * luid, PER_SEC)
    # Rustig: er wordt niet gepraat en het is duidelijk zachter dan gewoon praten (dus ook geen harde actie
    # in het spel). Zulke stukken mag de clip overslaan, zoals een clipper de dode lucht eruit knipt.
    rust = ((sp < 0.5) & (db5 < basis - 6.0)).astype(np.float32)
    # Lage en hoge stem (zelfde grenzen als zoek_momenten.py): zo ziet het gesprek-cijfer of er twee mensen praten.
    stem2 = sp_f & (harm > 0.5)
    laag = (stem2 & (f0 < 165)).reshape(m, 5).mean(1)
    hoog = (stem2 & (f0 > 185)).reshape(m, 5).mean(1)
    return {"laag": [float(v) for v in laag], "hoog": [float(v) for v in hoog],
            "interesse": [float(v) for v in interesse], "lach": [float(v) for v in glad(lach, PER_SEC)],
            "luid": [float(v) for v in luid], "sp": [float(v) for v in sp], "rust": [float(v) for v in rust],
            "spraakbron": bron}


# ----------------------------------------------------------------------------- planning (pure Python)
def _pauzes(sp, minimaal=3):
    """Pauzes in het praten: lijst van (begin, eind) in stapjes, minstens `minimaal` stapjes lang."""
    uit, i, n = [], 0, len(sp)
    while i < n:
        if sp[i] < 0.5:
            j = i
            while j < n and sp[j] < 0.5:
                j += 1
            if j - i >= minimaal:
                uit.append((i, j))
            i = j
        else:
            i += 1
    return uit


def _start_bij_pauze(sp, doel, lo, hi):
    """Begin vlak voordat er weer gepraat wordt, zo dicht mogelijk bij `doel` (tussen lo en hi)."""
    kand = [e for b, e in _pauzes(sp) if lo <= e <= hi]
    if not kand:
        return max(0, doel)
    return max(0, min(kand, key=lambda e: abs(e - doel)) - 2)


def _eind_bij_pauze(sp, doel, lo, hi, n):
    """Stop kort nadat er een pauze begint, zo dicht mogelijk bij `doel` (tussen lo en hi)."""
    kand = [b for b, e in _pauzes(sp) if lo <= b <= hi]
    if not kand:
        return min(n, doel)
    return min(n, min(kand, key=lambda b: abs(b - doel)) + 4)


# Hoe ver de clip meegroeit met het verhaal (in stapjes van 0,1 s).
GAT_PRAAT = 20        # tot 2 s stil: hetzelfde gesprek loopt nog door
GAT_REACTIE = 30      # tot 3 s stil als er daarna weer gelachen of geroepen wordt
AANLOOP = 150         # hoogstens 15 s praten voor het moment (de aanleiding)
AANLOOP_MAX = 200     # ook met eerdere lachjes erin: het hoogtepunt komt binnen 20 s, anders haken kijkers af
NASLEEP = 100         # hoogstens 10 s praten na het laatste lachen of roepen (de reactie)
RUSTIG_MAX = 350      # een clip zonder hoogtepunt blijft 35 s, tenzij het gesprek goed is (verleng_gesprek)


def _praatblokken(sp, van, tot):
    """Stukken waarin gepraat wordt (begin, eind); een pauze van 0,3 s of meer knipt."""
    uit, k = [], van
    for b, e in _pauzes(sp[van:tot]) + [(tot - van, tot - van)]:
        if van + b > k:
            uit.append((k, van + b))
        k = van + e
    return uit


def verhaal_na(interesse, sp, eind, anker, drempel, nasleep=NASLEEP):
    """Het nieuwe eind: zolang het gesprek na het moment doorloopt. Elke nieuwe lach of uitroep telt als een nieuw
    moment, zodat de clip op een reactie eindigt en niet halverwege los gepraat."""
    n = len(sp)
    nieuw = pos = eind
    for b, e in _praatblokken(sp, min(eind, n), n):
        levendig = max(interesse[b:e]) >= drempel
        if b - pos > (GAT_REACTIE if levendig else GAT_PRAAT) or b - anker > nasleep:
            break
        if levendig:
            anker = max(k for k in range(b, e) if interesse[k] >= drempel)
        if e - anker > nasleep:
            break
        pos = e
        nieuw = min(n, e + 4)
    return nieuw


def verhaal_voor(interesse, sp, start, anker, drempel):
    """Het nieuwe begin: de aanleiding, zolang er zonder lange stilte naar het moment toe gepraat wordt."""
    nieuw = pos = start
    grens = anker - AANLOOP_MAX
    for b, e in reversed(_praatblokken(sp, 0, start)):
        levendig = max(interesse[b:e]) >= drempel
        if pos - e > (GAT_REACTIE if levendig else GAT_PRAAT) or anker - e > AANLOOP:
            break
        if levendig:
            anker = min(k for k in range(b, e) if interesse[k] >= drempel)
        if anker - b > AANLOOP or b < grens:
            break
        pos = b
        nieuw = max(0, b - 2)
    return nieuw


def kies_stuk(interesse, sp, moment=None, sterk=True, maxf=600, minf=100, aanloop=0, nasleep=NASLEEP, voor=0, na=0,
              opening=""):
    """Kiest welk stuk in de clip komt. Alles in stapjes van 0,1 s, vanaf het begin van het geanalyseerde stuk.

    Geeft: start, eind, teaser (begin, eind) of None, piek (stapje) of None, begin_moment, soort_keuze.
    Wat de streamer bij het keuren typte: aanloop = hoogstens zoveel voor het moment (0 = gewoon), nasleep = hoogstens
    zoveel praten erna, voor en na = zoveel extra aan het begin en het eind.
    opening: "hoogtepunt" = eerst een stukje van het hoogtepunt, "direct" = beginnen vlak voor het moment, zonder
    stukje vooraf. "" = zoals het het best uitkomt.
    """
    n = len(interesse)
    leeg = {"start": 0, "eind": n, "teaser": None, "piek": None, "begin_moment": None, "keuze": "heel"}
    if n == 0:
        return leeg
    if not sterk:
        if n > maxf:                            # hele clip te lang: het stuk rond het moment (of het begin)
            m0 = int(moment[0]) if moment else 0
            s = max(0, min(n - maxf, m0 - maxf // 3))
            leeg.update(start=s, eind=s + maxf)
        return leeg
    # 1. Het hoogtepunt (bij een AI-clip in de buurt van het moment dat de momenten-zoeker vond).
    lo, hi = 0, n
    if moment:
        lo, hi = max(0, int(moment[0]) - 20), min(n, int(moment[1]) + 20)
        if hi - lo < 10:
            lo, hi = 0, n
    p = max(range(lo, hi), key=lambda k: interesse[k])
    pv = interesse[p]
    gesorteerd = sorted(interesse)
    mediaan = gesorteerd[n // 2]
    if pv < 0.25 or pv < mediaan + 0.15:
        return _zonder_hoogtepunt(interesse, sp, min(maxf, RUSTIG_MAX), minf, moment)

    # 2. Begin en eind van het moment: zolang het levendig blijft (gaatjes tot 1 s mogen).
    drempel = max(0.12, 0.35 * pv)
    o, gat = p, 0
    while o > 0:
        if interesse[o - 1] >= drempel:
            o -= 1; gat = 0
        elif gat < 10:
            o -= 1; gat += 1
        else:
            break
    o += gat
    r, gat = p, 0
    while r < n - 1:
        if interesse[r + 1] >= drempel * 0.8:
            r += 1; gat = 0
        elif gat < 15:
            r += 1; gat += 1
        else:
            break
    r -= gat

    # 3. Eind: kort na het moment, bij een pauze; minstens 3 s na het hoogtepunt.
    eind = min(n, r + 15)
    eind = _eind_bij_pauze(sp, eind, eind - 5, min(n, eind + 20), n)
    eind = max(eind, min(n, p + 30))
    eind = verhaal_na(interesse, sp, eind, r, drempel, nasleep)
    eind = min(n, eind + na)

    # 4. Start: het moment moet in de eerste seconden beginnen.
    teaser = None
    if opening == "direct":
        start = max(0, o - 12)
        start = _start_bij_pauze(sp, start, max(0, o - 20), max(0, o - 4))
        keuze = "direct"
    elif o <= 60 and opening == "hoogtepunt":
        start = _start_bij_pauze(sp, max(0, o - 50), max(0, o - 60), max(0, o - 35))   # genoeg verhaal na het stukje vooraf
        keuze = "direct"
    elif o <= 60:
        start = max(0, o - 30)
        start = _start_bij_pauze(sp, start, max(0, o - 50), max(0, o - 10))
        keuze = "direct"
    else:
        teaser = (max(0, p - 8), min(n, p + 12))
        start = max(0, o - 80)
        start = _start_bij_pauze(sp, start, max(0, o - 100), max(0, o - 50))
        start = verhaal_voor(interesse, sp, start, o, drempel)
        keuze = "teaser"
    if opening == "hoogtepunt":
        teaser, keuze = (max(0, p - 8), min(n, p + 12)), "teaser"
    if aanloop:
        start = max(start, o - aanloop)
    start = max(0, start - voor)

    # 5. Lengte bewaken.
    def tlen():
        return (teaser[1] - teaser[0]) if teaser else 0

    nodig = eind - (maxf - tlen())              # zo laat moet de start minstens zijn
    if nodig > start:
        # Eerst de aanloop korter (maar liefst minstens 3 s voor het moment), dan pas het eind.
        start = min(nodig, max(start, o - 30))
        if tlen() + (eind - start) > maxf:
            eind = max(min(n, p + 20), start + (maxf - tlen()))
    tekort = minf - (tlen() + (eind - start))
    if tekort > 0:
        eind = min(n, eind + tekort)
        tekort = minf - (tlen() + (eind - start))
        if tekort > 0:
            start = max(0, start - tekort)
    # Een teaser heeft geen zin als het verhaal toch al vlak voor het hoogtepunt begint.
    if teaser and p - start <= (30 if opening == "hoogtepunt" else 50):
        teaser = None
        keuze = "direct"
    return {"start": start, "eind": eind, "teaser": teaser, "piek": p, "begin_moment": o, "keuze": keuze,
            "kracht": round(pv - mediaan, 3)}


def _zonder_hoogtepunt(interesse, sp, maxf, minf, moment=None):
    """Geen duidelijk hoogtepunt (bijvoorbeeld een rustig gesprek): stilte aan het begin eraf,
    en is de clip te lang, dan het levendigste stuk. Weten we waar het moment zit (van de momenten-zoeker), dan
    het stuk daaromheen: de ruimte die de zoeker eromheen liet, telt alleen mee als het gesprek doorloopt."""
    n = len(interesse)
    if moment and 0 <= moment[0] < moment[1] and moment[0] < n:
        m0, m1 = int(moment[0]), min(n, int(moment[1]))
        if m1 - m0 >= 200:                      # een gesprek van een halve minuut: dat is zelf de clip
            start = _start_bij_pauze(sp, m0, max(0, m0 - 30), m0 + 20)
            eind = _eind_bij_pauze(sp, m1, m1 - 20, m1 + 50, n)
        else:
            start = _start_bij_pauze(sp, max(0, m0 - 80), max(0, m0 - 100), max(0, m0 - 50))
            start = verhaal_voor(interesse, sp, start, m0, 0.25)
            eind = _eind_bij_pauze(sp, min(n, m1 + 15), m1 + 10, m1 + 35, n)
            eind = verhaal_na(interesse, sp, eind, m1, 0.25)
        if eind - start > maxf:                 # eerst de aanloop korter, dan pas het eind
            start = max(start, min(eind - maxf, max(start, m0 - 30)))
            eind = min(eind, start + maxf)
        if eind - start < minf:
            eind = min(n, start + minf)
            start = max(0, eind - minf)
        return {"start": start, "eind": eind, "teaser": None, "piek": None, "begin_moment": m0, "keuze": "rustig"}
    eerste = next((k for k in range(n) if sp[k] >= 0.5 or interesse[k] > 0.05), 0)
    start = max(0, eerste - 3)
    if n - start <= maxf:
        return {"start": start, "eind": n, "teaser": None, "piek": None, "begin_moment": None, "keuze": "rustig"}
    som = [0.0]
    for k in range(n):
        som.append(som[-1] + interesse[k] + 0.5 * sp[k])
    beste = max(range(0, n - maxf + 1), key=lambda s: som[s + maxf] - som[s])
    s = _start_bij_pauze(sp, beste, max(0, beste - 20), beste + 20)
    e = min(n, s + maxf)
    e = _eind_bij_pauze(sp, e, e - 30, e, n)
    if e - s < minf:
        e = min(n, s + minf)
    return {"start": s, "eind": e, "teaser": None, "piek": None, "begin_moment": None, "keuze": "rustig"}


def pas_aan(interesse, sp, basis, piek, voor=0, na=0, doel=0, kant="vrij", door=0, maxf=600, minf=80):
    """Het stuk van de vorige versie aanpassen aan wat de streamer typte. Alles in stapjes van 0,1 s.

    basis = (begin, eind) van de vorige versie. voor en na: zoveel erbij aan het begin en het eind (negatief = eraf).
    doel: zo lang moet het stuk daarna zijn (0 = maakt niet uit). kant: waar de rest bij komt, "na" (het moment ging
    nog door), "voor" (de aanleiding mist) of "vrij" (waar het meeste gebeurt). door: loopt het gesprek op het eind nog
    door, dan mag er nog zoveel bij, tot een pauze. Geeft (begin, eind)."""
    n = len(interesse)
    s, e = max(0, min(n, int(basis[0]))), max(0, min(n, int(basis[1])))
    anker = piek if piek is not None and s <= piek < e else None
    if voor:
        s2 = max(0, min(e - minf, s - voor))
        s = max(0, min(e - minf, _start_bij_pauze(sp, s2, s2 - 8, s2 + 8)))
    if na:
        e2 = min(n, max(s + minf, e + na))
        e = min(n, max(s + minf, _eind_bij_pauze(sp, e2, e2 - 8, e2 + 8, n)))
    erbij = (doel - (e - s)) if doel else 0
    if erbij > 0:
        k_na = min(erbij, n - e)
        k_voor = min(erbij, s)
        if kant == "na":
            b = k_na
        elif kant == "voor":
            b = erbij - k_voor
        else:
            # Waar gebeurt het meest? Bij gelijk spel erna: het moment ging meestal nog door.
            som = [0.0]
            for k in range(n):
                som.append(som[-1] + interesse[k] + 0.3 * sp[k])
            keus = range(max(0, erbij - k_voor), k_na + 1)
            b = max(keus, key=lambda x: som[e + x] - som[e] + som[s] - som[s - (erbij - x)] + 0.02 * x) if len(keus) else k_na
        b = max(0, min(b, n - e))
        a = min(s, erbij - b)
        b = min(n - e, erbij - a)                   # te weinig ervoor: dan de rest erna
        if a:
            s = max(0, _start_bij_pauze(sp, s - a, s - a - 15, s - a + 5))
        if b:
            e = min(n, _eind_bij_pauze(sp, e + b, e + b - 5, e + b + 20, n))
        if door and b:
            e2 = verhaal_na(interesse, sp, e, e, 0.25, door)
            e = min(e2, e + door)
    elif erbij < 0:
        # Korter: het levendigste stuk van die lengte, met het hoogtepunt erin.
        lang = max(minf, doel)
        som = [0.0]
        for k in range(n):
            som.append(som[-1] + interesse[k] + 0.3 * sp[k])
        lo, hi = s, max(s, e - lang)
        if anker is not None:
            lo, hi = max(lo, min(hi, anker + 25 - lang)), min(hi, max(lo, anker - 10))
        hi = max(lo, hi)
        s2 = max(range(lo, hi + 1), key=lambda x: som[min(n, x + lang)] - som[x])
        s3 = _start_bij_pauze(sp, s2, max(s, s2 - 10), s2 + 10)
        if anker is None or s3 <= anker:
            s2 = s3
        e = min(e, _eind_bij_pauze(sp, s2 + lang, s2 + lang - 10, s2 + lang + 5, n))
        s = s2
    if e - s > maxf:
        if kant == "na" and na >= 0:
            s = e - maxf                            # het eind is waar het om gaat
            if anker is not None and s > anker - 20:
                s = max(0, anker - 20)
        e = min(e, s + maxf)
    return s, e


def _lengte(plan):
    t = plan["teaser"]
    return (t[1] - t[0] if t else 0) + plan["eind"] - plan["start"]


def welke_opening(plan):
    """Hoe begint de clip echt? Dit komt in info.json, zodat Kliplab later van de goede opening leert."""
    if plan["teaser"]:
        return "hoogtepunt"
    if plan["piek"] is not None and plan["begin_moment"] is not None and plan["begin_moment"] - plan["start"] <= 35:
        return "direct"
    return ""


def op_zinnen(plan, woorden, maxf, n, terug=40):
    """Schuift begin en eind naar de grens van een zin, en neemt na een vraag het antwoord mee. Alleen kleine
    stukjes (begin tot 4 s of terug, eind tot 5 s, een antwoord tot 8 s), en nooit langer dan maxf."""
    zin = [(z, int(z[0]["s"] * PER_SEC), int(z[-1]["e"] * PER_SEC + 0.999)) for z in zinnen(woorden)]
    uit = dict(plan)
    # Eerst het eind: de clou en de reactie gaan voor de aanloop.
    for i, (z, a, b) in enumerate(zin):
        if a < uit["eind"] - 2 and b > uit["eind"] and b - uit["eind"] <= 50:
            nieuw = dict(uit, eind=min(n, b + 4))
            if _lengte(nieuw) <= maxf:
                uit = nieuw
    klaar = [i for i, (z, a, b) in enumerate(zin) if a >= uit["start"] and b <= uit["eind"]]
    if klaar and klaar[-1] + 1 < len(zin):
        z, a, b = zin[klaar[-1]]
        _, a2, b2 = zin[klaar[-1] + 1]
        if is_vraag(z) and a2 - b <= 20 and b2 - a2 <= 80 and b2 > uit["eind"]:
            nieuw = dict(uit, eind=min(n, b2 + 4))
            if _lengte(nieuw) <= maxf:
                uit = nieuw
    for i, (z, a, b) in enumerate(zin):
        if a < uit["start"] - 1 and b > uit["start"] + 2:
            nieuw = dict(uit, start=max(0, a - 2))
            if uit["start"] - a <= terug and _lengte(nieuw) <= maxf:
                uit = nieuw
            break
    return uit


def verleng_gesprek(plan, woorden, laag, hoog, maxf, n):
    """Een clip zonder lach of gil wordt langer dan 35 s als het gesprek goed is (cijfer 6 of hoger) en het
    vervolg dat ook draagt: steeds een stuk van minstens 8 s, tot het gesprek inzakt of stilvalt."""
    def cijfer(a, b):
        return gesprek_cijfer(woorden, laag, hoog, a / PER_SEC, b / PER_SEC)["cijfer"]

    uit = dict(plan)
    if plan["keuze"] != "rustig" or (cijfer(plan["start"], plan["eind"]) or 0) < 6:
        return uit
    zin = [(int(z[0]["s"] * PER_SEC), int(z[-1]["e"] * PER_SEC + 0.999)) for z in zinnen(woorden)]
    stuk, pos = uit["eind"], uit["eind"]
    for a, b in zin:
        if b <= pos:
            continue
        eind = min(n, b + 4)
        if a - pos > GAT_PRAAT or eind - uit["start"] > maxf:
            break
        pos = b
        if eind - stuk < 80:
            continue
        if (cijfer(stuk, eind) or 0) < 5:
            break
        uit["eind"] = stuk = eind
    return uit


# ----------------------------------------------------------------------------- het onderwerp van het gesprek
def onderwerp_kennis():
    """(onderwerp.py, de woordkennis), of (None, None) als dat er niet is: dan werkt alles zoals zonder onderwerpen.
    Via het pad, want Kliplab start Python zonder de programmamap in het zoekpad (-P)."""
    try:
        import importlib.util
        spec = importlib.util.spec_from_file_location(
            "kliplab_onderwerp", os.path.join(os.path.dirname(os.path.abspath(__file__)), "onderwerp.py"))
        ow = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(ow)
        k = ow.laad()
        return (ow, k) if k else (None, None)
    except Exception:
        return None, None


def roep_cijfer(ruw, interesse, plan):
    """Hoe sterk wordt er in het gekozen stuk geroepen (0 tot 1, uitroepen.py)? Zo leert Kliplab of dat views oplevert."""
    try:
        import importlib.util
        spec = importlib.util.spec_from_file_location(
            "kliplab_uitroepen", os.path.join(os.path.dirname(os.path.abspath(__file__)), "uitroepen.py"))
        u = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(u)
    except Exception:
        return None
    s, e = plan["start"] / PER_SEC, plan["eind"] / PER_SEC

    def hard(t):
        i = int(t * PER_SEC)
        return max(interesse[max(0, i - 2):i + 6] or [0.0]) >= 0.25
    return round(u.roep_kracht([w for w in ruw if s <= w[1] <= e], hard)[0], 2)


def zinnen_met_tijd(woorden):
    return [(" ".join(w["w"] for w in z), z[0]["s"], z[-1]["e"]) for z in zinnen(woorden)]


def zet_stuk(plan, s, e, n, maxf):
    """Hetzelfde plan met een ander begin en eind. Komt het hoogtepunt pas na 5 s, dan eerst een teaser."""
    p = dict(plan, start=s, eind=e)
    pk = p["piek"]
    if pk is None or not s <= pk < e:
        p.update(piek=None, teaser=None, keuze="rustig")
    elif pk - s > 50:
        p.update(teaser=(max(0, pk - 8), min(n, pk + 12)), keuze="teaser")
    else:
        p.update(teaser=None, keuze="direct")
    if _lengte(p) > maxf:
        p.update(teaser=None, keuze="direct" if p["piek"] is not None else "rustig")
    return p


def heel_onderwerp(ow, k, woorden, kern, kant, maxf, n):
    """Van waar tot waar gaat het gesprek rond de kern (begin, eind in stapjes) over hetzelfde? Eerst het eind (de
    conclusie en de reactie), dan met wat er over is het begin. Alleen hele zinnen, samen hoogstens maxf.
    Geeft None (er wordt niets gezegd) of start, eind, af (het eind van het onderwerp zit erin) en over (woorden)."""
    Z = zinnen_met_tijd(woorden)
    t0, t1 = kern[0] / PER_SEC, kern[1] / PER_SEC
    raak = [i for i, z in enumerate(Z) if min(z[2], t1) - max(z[1], t0) > 0.3 * min(z[2] - z[1], t1 - t0)]
    if not raak:
        return None
    a, b = raak[0], raak[-1]
    va, vb = ow.stuk(ow.grenzen(k, Z), a, b)
    s, e = kern
    ib, ia = b, a
    if kant != "voor":
        for i in range(b, vb + 1):
            e2 = min(n, int(Z[i][2] * PER_SEC + 0.999) + 4)
            if i + 1 < len(Z):
                e2 = min(e2, max(int(Z[i][2] * PER_SEC + 0.999), int(Z[i + 1][1] * PER_SEC) - 1))
            if max(e, e2) - s > maxf:
                break
            e, ib = max(e, e2), i
    if kant != "na":
        for i in range(a, va - 1, -1):
            s2 = max(0, int(Z[i][1] * PER_SEC) - 2)
            if e - min(s, s2) > maxf:
                break
            s, ia = min(s, s2), i
    return {"start": s, "eind": e, "af": ib >= vb, "begin_af": ia <= va, "over": ow.woorden_over(k, Z[ia:ib + 1])}


def rond_af(ow, k, plan, woorden, interesse, maxf, eind_mag=120, begin_mag=80):
    """Een nieuwe clip laten stoppen waar het onderwerp klaar is: hoogstens 12 s erbij aan het eind en 8 s aan het begin,
    en alleen als het onderwerp daarmee ook echt af is. Begint er na het moment duidelijk iets anders, dan gaat dat eraf."""
    n = len(interesse)
    Z = zinnen_met_tijd(woorden)
    if len(Z) < 3:
        return plan
    g = ow.grenzen(k, Z)
    # Een nieuw onderwerp aan het eind: alleen bij een heel duidelijke grens (in de proef klopte die in 95%), en niet als er
    # daarna nog gelachen of geroepen wordt.
    for i in range(len(Z) - 1):
        t, volgende = int(Z[i][2] * PER_SEC + 0.999), int(Z[i + 1][1] * PER_SEC)
        if g[i] < 3 or volgende >= plan["eind"] or t + 4 - plan["start"] < 100:
            continue
        if plan["piek"] is not None and volgende <= plan["piek"] + 15:
            continue
        if max(interesse[volgende:plan["eind"]] or [0.0]) < 0.25:
            return zet_stuk(plan, plan["start"], min(volgende, t + 4), n, maxf)
    r = heel_onderwerp(ow, k, woorden, (plan["start"], plan["eind"]), "vrij", 10 ** 9, n)
    if not r:
        return plan
    s, e = plan["start"], plan["eind"]
    if eind_mag and 0 < r["eind"] - e <= eind_mag and _lengte(dict(plan, eind=r["eind"])) <= maxf:
        e = r["eind"]
    # Begint de clip al vlak voor het hoogtepunt, dan blijft dat zo: de eerste seconden zijn het belangrijkst.
    if begin_mag and plan["keuze"] != "direct" and 0 < s - r["start"] <= begin_mag and _lengte(dict(plan, start=r["start"], eind=e)) <= maxf:
        s = r["start"]
    return plan if (s, e) == (plan["start"], plan["eind"]) else zet_stuk(plan, s, e, n, maxf)


def stuk_cijfer(an, woorden, s, e):
    """Hoe goed is dit stuk als clip (0 tot 1)? Hoeveel er te beleven valt, het begin, het eind en het gesprek."""
    it = an["interesse"]
    druk = sum(1 for v in it[s:e] if v >= 0.25) / max(1, e - s)
    c = gesprek_cijfer(woorden, an["laag"], an["hoog"], s / PER_SEC, e / PER_SEC, max(it[max(s, e - 40):e] or [0.0]) >= 0.25)
    begin = min(1.0, max(it[s:s + 30] or [0.0]) / 0.5)
    eind = min(1.0, max(it[max(s, e - 40):e] or [0.0]) / 0.5)
    if "pakkend begin" in c["goed"]:
        begin = max(begin, 0.7)
    if "sterk einde" in c["goed"]:
        eind = max(eind, 0.7)
    return 0.4 * min(1.0, druk / 0.4) + 0.2 * begin + 0.2 * eind + 0.2 * (c["cijfer"] if c["cijfer"] is not None else 4) / 10.0


def denk_na(an, woorden, oud, maxf, minf=100, ow=None, k=None, winst=0.05):
    """De streamer vond de clip niets, zonder te zeggen waarom. Kliplab vergelijkt het stuk van de vorige versie met andere
    keuzes: saai begin eraf, staart eraf, het onderwerp afmaken, of een beter stuk vlakbij (tot 20 s ervoor of erna).
    Alleen iets dat duidelijk beter scoort wint. Geeft (begin, eind, redenen); redenen is leeg als het stuk al het beste was."""
    it, sp = an["interesse"], an["sp"]
    n = len(it)
    s0, e0 = max(0, int(oud[0])), min(n, int(oud[1]))
    basis = [(s0, e0, [])]
    if ow:
        r = heel_onderwerp(ow, k, woorden, (s0, e0), "vrij", maxf, n)
        if r and r["af"] and (s0 - r["start"]) + (r["eind"] - e0) >= 20:
            basis.append((r["start"], r["eind"], ["af"]))
    lang = e0 - s0
    zin = [(int(z[1] * PER_SEC), int(z[2] * PER_SEC + 0.999)) for z in zinnen_met_tijd(woorden)]
    # Beginnen bij een zin of vlak voor een lach, eindigen na een zin of vlak na een lach.
    levend = levendige_stukken(it)
    begin = {max(s0, a - 2) for a, _ in zin} | {max(s0, _start_bij_pauze(sp, max(0, a - 20), max(0, a - 40), max(0, a - 5))) for a, _ in levend}
    eind = {min(n, b + 4) for _, b in zin} | {_eind_bij_pauze(sp, min(n, b + 10), b + 5, min(n, b + 25), n) for _, b in levend}
    keus = list(basis)
    for s, e, red in basis:
        # (Een halve zin aan het begin of eind telt niet: de kandidaten liggen op zinsgrenzen.)
        kort = [(s, None)] + [(x, "begin") for x in begin if s + 15 <= x <= s + 0.6 * lang]
        eraf = [(e, None)] + [(x, "staart") for x in eind if e - 0.5 * lang <= x <= e - 15]
        for x, rx in kort:
            for y, ry in eraf:
                if (rx or ry) and y - x >= minf:
                    keus.append((x, y, red + (["begin:%d" % round((x - s) / PER_SEC)] if rx else []) +
                                 (["staart:%d" % round((e - y) / PER_SEC)] if ry else [])))
    beste = max(range(max(0, s0 - 200), min(n, e0 + 200)), key=lambda x: it[x], default=None)
    if beste is not None and not s0 <= beste < e0 and it[beste] >= 0.25:
        p = kies_stuk(it, sp, (beste - 10, beste + 10), True, maxf, minf)
        keus.append((p["start"], p["eind"], ["ander"]))
    basiscijfer = stuk_cijfer(an, woorden, s0, e0)
    # Bij bijna gelijk: de kleinste verandering.
    top = max(keus, key=lambda c: stuk_cijfer(an, woorden, c[0], c[1]) - 0.02 * len(c[2]))
    if stuk_cijfer(an, woorden, top[0], top[1]) < basiscijfer + winst:
        return s0, e0, []
    return top


def levendige_stukken(interesse, drempel=0.25, gat=10):
    """Stukken (begin, eind in stapjes van 0,1 s) waarin gelachen, gegild of geroepen wordt. beeld.py gebruikt ze:
    beweging op de webcam met geluid erbij is een reactie, zonder geluid meestal niet."""
    uit = []
    for k, v in enumerate(interesse):
        if v >= drempel:
            if uit and k - uit[-1][1] <= gat:
                uit[-1][1] = k + 1
            else:
                uit.append([k, k + 1])
    return [(a, b) for a, b in uit]


def dode_stukken(rust, interesse, start, eind, piek=None, minimaal=15, rand=4):
    """Stukken (begin, eind in stapjes van 0,1 s) die uit het verhaal geknipt mogen worden: minstens 1,5 s
    stil en niets te beleven. Van elke stilte blijft aan beide kanten 0,4 s staan (de pauze voelt dan nog
    gewoon). De stilte vlak voor het hoogtepunt blijft heel: die spanning hoort bij de grap."""
    uit = []
    n = min(len(rust), len(interesse), eind)
    k = max(0, start)
    while k < n:
        if rust[k] >= 0.5 and interesse[k] < 0.08:
            j = k
            while j < n and rust[j] >= 0.5 and interesse[j] < 0.08:
                j += 1
            a, b = k + rand, j - rand
            if j - k >= minimaal and b - a >= 5 and a >= start + 10 and b <= eind - 10:
                if piek is None or b <= piek - 20 or a >= piek + 15:
                    uit.append((a, b))
            k = j
        else:
            k += 1
    return uit


def beeld_beweging(ffmpeg, pad, start, duur):
    """Hoeveel het beeld verandert in een stuk (gemiddeld verschil tussen kleine grijze beeldjes, 5 per
    seconde; 0 = stilstaand beeld, boven de 5 = actie). None als het niet te meten is."""
    import numpy as np
    try:
        cmd = [ffmpeg, "-v", "error", "-ss", "%.3f" % max(0.0, start), "-i", pad, "-t", "%.3f" % max(0.4, duur),
               "-an", "-vf", "fps=5,scale=64:36,format=gray", "-f", "rawvideo", "-"]
        raw = subprocess.run(cmd, check=True, capture_output=True, timeout=120).stdout
        n = len(raw) // (64 * 36)
        if n < 2:
            return None
        b = np.frombuffer(raw[:n * 64 * 36], dtype=np.uint8).reshape(n, 36, 64).astype(np.int16)
        return float(np.abs(np.diff(b, axis=0)).mean())
    except Exception:
        return None


def alleen_stil_beeld(stukken, meet, grens=2.0):
    """Houdt alleen de stiltes over waarin ook het beeld (bijna) stilstaat. Een achtervolging of een
    schietpartij zonder praten is geen dode lucht. `meet(begin, eind)` geeft de beweging (None = onbekend)."""
    uit = []
    for a, b in stukken:
        m = meet(a, b)
        if m is not None and m < grens:
            uit.append((a, b))
    return uit


def kenmerken_voor_score(a, plan):
    """Getallen voor de viraal-score, over het stuk dat echt in de clip komt."""
    it, sp, lach = a["interesse"], a["sp"], a["lach"]
    s, e = plan["start"], max(plan["start"] + 1, plan["eind"])
    if plan["teaser"]:
        b0, b1 = plan["teaser"]
        begin = it[b0:b1]
    else:
        begin = it[s:s + 30]
    stuk = it[s:e] or [0.0]
    return {
        "hook": round(sum(begin) / max(1, len(begin)), 3),
        "piek": round(max(stuk + (begin or [0.0])), 3),
        "lach": round(max(lach[s:e] or [0.0]), 3),
        "spraak": round(sum(sp[s:e]) / max(1, e - s), 3),
        "duur": round(((plan["teaser"][1] - plan["teaser"][0]) if plan["teaser"] else 0) / PER_SEC + (e - s) / PER_SEC, 1),
    }


# ----------------------------------------------------------------------------- gesprek
# Een clip zonder lach of gil kan toch een goed gesprek zijn. Dit cijfer (0 tot 10) kijkt naar wat er gezegd
# wordt en hoe: inhoud, vraag en antwoord, tegenspraak, twee stemmen, een sterk begin en een sterk einde.
# Het zijn regels, geen begrip: of een grap echt leuk is weet alleen Claude (met een sleutel) of de streamer zelf.
VULWOORDEN = {"uh", "uhm", "eh", "ehm", "hm", "hmm", "mm", "ah", "oh", "o", "ja", "ok", "oke", "oké", "nou", "dus", "zo",
              "en", "maar", "of", "de", "het", "een", "is", "ik", "je", "jij", "we", "wij", "hij", "ze", "die", "dat", "dit",
              "er", "in", "op", "te", "van", "met", "om", "aan", "ook", "wel", "nog", "al", "toch", "even", "gewoon", "he",
              "hè", "hé", "ben", "bent", "heb", "hebt", "heeft", "was", "niet", "als", "dan", "voor", "naar", "bij"}
VRAAGWOORDEN = {"wat", "waarom", "hoe", "wie", "waar", "wanneer", "welke", "hoezo", "waarvoor"}
TEGENSPRAAK = {"nee", "neee", "nietes", "welles", "hoezo", "nooit", "onzin", "echt", "serieus", "waarom", "stop", "liegen",
               "lieg", "beloofd", "schuld", "fout", "jouw", "zei", "zeg", "luister", "wacht"}
STERK = {"help", "dood", "wow", "omg", "boem", "nooit", "kapot", "rennen", "schiet", "schieten", "nee", "stop", "wacht",
         "gek", "serieus", "geheim", "bang", "ruzie", "betrapt", "vergeten", "raad"}


def _vorm(w):
    return re.sub(r"[^\w*]", "", w.lower())


def zinnen(woorden):
    """Woorden naar zinnen: een zin stopt bij . ! ?, bij een pauze van 0,8 s of als iemand anders gaat praten."""
    uit, nu = [], []
    for w in woorden:
        if nu and (w["s"] - nu[-1]["e"] >= 0.8 or w.get("wie") != nu[-1].get("wie")):
            uit.append(nu); nu = []
        nu.append(w)
        if re.search(r"[.!?\u2026]$", w["w"]):
            uit.append(nu); nu = []
    if nu:
        uit.append(nu)
    return uit


def beurten(laag, hoog):
    """Hoe vaak wisselt een lage en een hoge stem elkaar af (elke beurt minstens 0,4 s)?"""
    reeks = []
    for l, h in zip(laag, hoog):
        k = "l" if l > max(h, 0.3) else "h" if h > max(l, 0.3) else None
        if k is None:
            continue
        if reeks and reeks[-1][0] == k:
            reeks[-1][1] += 1
        else:
            reeks.append([k, 1])
    lang = [k for k, n in reeks if n >= 4]
    return sum(1 for a, b in zip(lang, lang[1:]) if a != b)


def is_vraag(z):
    return z[-1]["w"].endswith("?") or (len(z) >= 3 and _vorm(z[0]["w"]) in VRAAGWOORDEN)


def gesprek_cijfer(woorden, laag=(), hoog=(), start=0.0, eind=None, reactie_eind=False):
    """Cijfer 0-10 voor het gesprek tussen start en eind (seconden), met wat goed is en wat mist.
    cijfer None = niet te beoordelen (te weinig verstaan)."""
    eind = eind if eind is not None else (woorden[-1]["e"] if woorden else 0.0)
    ws = [w for w in woorden if start - 0.05 <= w["s"] < eind]
    if len(ws) < 12 or sum(w.get("p", 1.0) for w in ws) / len(ws) < 0.55:
        return {"cijfer": None, "goed": [], "mist": ["niet goed genoeg te verstaan"]}
    duur = max(1.0, eind - start)
    zin = zinnen(ws)
    vormen = [_vorm(w["w"]) for w in ws]
    inhoud = {v for v in vormen if len(v) > 2 and v not in VULWOORDEN}
    goed, mist, punten = [], [], 0.0

    def tel(deel, gewicht, naam, zonder=""):
        nonlocal punten
        deel = max(0.0, min(1.0, deel))
        punten += deel * gewicht
        if deel >= 0.6:
            goed.append(naam)
        elif deel < 0.3 and zonder:
            mist.append(zonder)

    # Inhoud: genoeg eigen woorden en vlot gepraat (ongeveer 1 eigen woord per seconde is vol).
    tel(len(inhoud) / duur, 2.0, "er wordt echt iets verteld", "weinig inhoud")
    # Vraag en antwoord: een vraag waar binnen 3 seconden iemand op reageert.
    va = sum(1 for a, b in zip(zin, zin[1:]) if is_vraag(a) and b[0]["s"] - a[-1]["e"] <= 3.0)
    tel(va / 2.0, 2.0, "vraag en antwoord", "geen vraag met antwoord")
    # Tegenspraak of verbazing.
    tel(sum(1 for v in vormen if v in TEGENSPRAAK) / 4.0, 1.5, "tegenspraak of verbazing", "geen botsing of verrassing")
    # Twee stemmen die elkaar afwisselen.
    a0, a1 = int(start * PER_SEC), int(eind * PER_SEC)
    tel(beurten(list(laag)[a0:a1], list(hoog)[a0:a1]) / 4.0, 1.5, "jullie wisselen elkaar af", "vooral een stem")

    def pakkend(z):
        return is_vraag(z) or z[-1]["w"].endswith("!") or any(_vorm(w["w"]) in STERK for w in z)

    # Begin: in de eerste 3 seconden een vraag, uitroep of sterk woord. Direct praten telt half.
    vroeg = [z for z in zin if z[0]["s"] - start <= 3.0]
    tel(1.0 if any(pakkend(z) for z in vroeg) else 0.5 if ws[0]["s"] - start <= 1.0 else 0.0, 1.5,
        "pakkend begin", "traag begin")
    # Einde: de laatste zin is een vraag, uitroep of sterk woord, of er wordt aan het eind op gereageerd.
    tel(1.0 if reactie_eind or pakkend(zin[-1]) else 0.0, 1.5, "sterk einde", "geen clou aan het eind")
    return {"cijfer": int(round(punten)), "goed": goed, "mist": mist}


# ----------------------------------------------------------------------------- ondertitels
def is_verzinsel(tekst):
    t = tekst.strip().lower()
    return (not t) or any(v in t for v in VERZINSELS)


def plak_af(woord):
    """Scheldwoord? Dan de eerste letter met sterretjes (de leestekens blijven staan)."""
    m = re.match(r"^(\W*)(.*?)(\W*)$", woord, re.UNICODE)
    voor, kern, na = m.group(1), m.group(2), m.group(3)
    k = kern.lower()
    if k in SCHELD_HEEL or any(k.startswith(b) for b in SCHELD_BEGIN) or any(b in k for b in SCHELD_MIDDEN):
        return voor + kern[:1] + "*" * max(2, len(kern) - 1) + na
    return woord


# Uitspraken die je zelf moet horen voordat een clip online mag: discriminatie, bedreiging, misbruik en
# privegegevens. "Homo" en "gay" tellen alleen als scheldwoord ("ultra homo", "homo dingen"), niet als iemand het
# gewoon over zichzelf of een ander heeft. Dit is een vangnet op losse woorden, geen oordeel: Kliplab gooit niets weg en zegt alleen
# "nakijken". Bedreiging telt alleen tegen "je" of "jou"; "ik schiet hem neer" gaat in een game over het spel.
_GROEP = (r"(?:marokk?aa?n\w*|mocro'?s?|tur(?:k|ken|kse?)|jo(?:o?d|den|odse?)|moslims?|islamiet\w*|buitenlanders?|"
          r"allochton\w*|asielzoekers?|zwart(?:e|en|jes?)|chine(?:es|zen)|pol(?:en|akken?)|pool|surinam\w*|"
          r"antillia\w*|zigeuners?|homo'?s?|flikkers?|lesbo'?s?|transgenders?|trannys?)")
_NARE = r"(?:kanker|kut|tering|tyfus|kk|vieze?|vuile?|smerige?|stomme?|rot|fucking)"
NAKIJKEN = (
    ("discriminatie", re.compile(
        r"\b(?:nikkers?|neger(?:s|tjes?)?|nigg(?:er|a|ah|uh)s?|zandnegers?|spleeto(?:og|gen)|roetmop\w*|"
        r"kaffers?|makak\w*|faggot\w*|fags?|retards?|heil hitler|sieg heil|hitlergroet)\b"
        r"|\b" + _NARE + r"[ -]?" + _GROEP + r"\b"
        r"|\b(?:ultra|super|mega|zo|so|wat een|stelletje|(?:je|jij) bent een?) (?:homo'?s?|gay)\b"
        r"|\bhomo[ -]?(?:ding\w*|gedoe|gedrag|gay|streken)\b"
        r"|\b(?:alle|die|weg met(?: de)?) " + _GROEP + r" (?:moeten|zijn allemaal|horen|dood|weg|vergas\w*)\b"
        r"|\bjoden? (?:aan het |aan 't )?(?:gas|vergas\w*)\b")),
    ("bedreiging", re.compile(
        r"\bik (?:ga |zal |kom |wil |moet )?(?:je|jou|jullie) (?:\w+ ){0,2}?"
        r"(?:dood\w*|vermoord\w*|afmaken|neersteken|neerschieten|kapot ?maken|verkrachten|opblazen)\b"
        r"|\bik (?:maak|steek|schiet|sla) (?:je|jou|jullie) (?:\w+ )?(?:dood|neer|kapot|af)\b"
        r"|\bik weet waar (?:je|jij|jullie) (?:woont|woon|wonen|slaapt)\b"
        r"|\bi(?:'ll| will|'m gonna| am going to) (?:fucking )?(?:kill|stab|shoot|rape) (?:you|your)\b"
        r"|\b(?:bomaanslag|aanslag plegen)\b")),
    ("misbruik", re.compile(
        r"\b(?:pedo\w*|kinderporno|verkracht\w*|aanrand\w*|child porn|minderjarige? (?:meisjes?|jongens?))\b")),
    ("privegegevens", re.compile(
        r"\b(?:mijn|ons|onze|je|jouw|zijn|haar) (?:adres|wachtwoord|pincode|telefoonnummer|bsn) is\b"
        r"|\b06[ -]?\d(?:[ -]?\d){7}\b|\b\d{4} ?[a-z]{2}\b(?= (?:venlo|blerick|tegelen))")),
)


def nakijken(tekst):
    """Welke soorten uitspraken moet iemand zelf nakijken? Lijst met soorten, leeg = niets gevonden.
    De tekst is wat er echt gezegd is, dus van voor het afplakken van scheldwoorden."""
    t = re.sub(r"[^\w' -]+", " ", (tekst or "").lower())
    t = re.sub(r"\s+", " ", t)
    return [soort for soort, patroon in NAKIJKEN if patroon.search(t)]


# Ophogen als NAKIJKEN verandert: dan worden clips die al klaarstaan opnieuw nagekeken (prive-controle.ps1).
NAKIJK_VERSIE = 1


# Wat er echt gezegd is, met de tijd: voor nakijken() en de privélijst. Gaat nooit naar buiten, ook niet naar info.json.
ECHT_GEZEGD = []

# De modellen voor de ondertitels, het beste eerst. Op echte clips (27 december) verstond large-v3 Nederlands met
# spelgeluid erdoor beter dan de snellere turbo ("aan het brengen" in plaats van "aanbrengen", en een plaatsnaam in
# plaats van een onzinwoord). Lukt een model niet, dan het volgende.
GROOT_MODEL = "large-v3"
SNEL_GROOT_MODEL = "large-v3-turbo"
KLEIN_MODEL = "small"
GELADEN = {}
MODELLEN = (GROOT_MODEL, SNEL_GROOT_MODEL, KLEIN_MODEL)


def schrijf_uit(x, model, taal, prompt):
    """Woorden met tijden (in seconden vanaf het begin van x). prompt: namen en woorden die kunnen vallen.
    Als hotwords, niet als initial_prompt: die laatste telt alleen voor de eerste 30 seconden."""
    from faster_whisper import WhisperModel
    wm = GELADEN.get(model)
    if wm is None:
        GELADEN.clear()                                 # nooit twee grote modellen tegelijk in het geheugen
        wm = GELADEN[model] = WhisperModel(model, device="cpu", compute_type="int8", cpu_threads=max(2, (os.cpu_count() or 4) // 2))
    segmenten, _ = wm.transcribe(x, language=taal or None, word_timestamps=True, vad_filter=True,
                                 vad_parameters={"min_silence_duration_ms": 300},
                                 hotwords=prompt or None, condition_on_previous_text=False, beam_size=5)
    return woorden_uit(segmenten)


def schrijf_uit_veilig(x, model, taal, prompt, uitschrijven=None):
    """Zoals schrijf_uit, maar lukt een model niet (ophalen mislukt, te weinig geheugen), dan het volgende kleinere.
    Geeft (woorden, het model dat gebruikt is)."""
    uitschrijven = uitschrijven or schrijf_uit
    rest = MODELLEN[MODELLEN.index(model) + 1:] if model in MODELLEN else (KLEIN_MODEL,)
    for m in (model,) + tuple(rest):
        try:
            return uitschrijven(x, m, taal, prompt), m
        except Exception as e:
            fout = e
    raise fout


# ----------------------------------------------------------------------------- een spoor per microfoon
# Neemt OBS elke microfoon op een eigen spoor op (obs-sporen.ps1), dan luistert Kliplab per persoon, zonder spelgeluid.
def lees_sporen(tekst):
    """"3|1=Sam|2=Lisa" wordt (3, [(1, "Sam"), (2, "Lisa")]): 3 geluidssporen, op spoor 1 zit Sam. Fout = (0, [])."""
    delen = [d for d in (tekst or "").split("|") if d.strip()]
    try:
        aantal, uit = int(delen[0]), []
        for d in delen[1:]:
            nr, _, naam = d.partition("=")
            if not 0 < int(nr) < aantal:
                return 0, []
            uit.append((int(nr), naam.strip()))
        return (aantal, uit) if uit else (0, [])
    except (ValueError, IndexError):
        return 0, []


def tel_sporen(ffmpeg, pad):
    r = subprocess.run([ffmpeg, "-hide_banner", "-i", pad], capture_output=True)
    return len(re.findall(rb"Stream #0:\d+.*?: Audio:", r.stderr))


def zonder_overspraak(sporen):
    """Zitten jullie naast elkaar, dan hoort jouw microfoon de ander ook, maar zachter. Elk spoor wordt stil waar een
    ander spoor duidelijk harder is, gemeten tegen hoe hard er op dat spoor gewoonlijk gepraat wordt."""
    import numpy as np
    blok = SR // PER_SEC
    n = min(len(x) for x in sporen) // blok
    if n < 1 or len(sporen) < 2:
        return list(sporen)
    db = np.array([10 * np.log10((x[:n * blok].reshape(n, blok) ** 2).mean(1) + 1e-10) for x in sporen])
    db = np.array([np.convolve(np.pad(d, 1, mode="edge"), np.ones(3) / 3, mode="valid") for d in db])
    top = np.percentile(db, 95, axis=1, keepdims=True)
    # Een spoor waar bijna niets op staat krijgt geen extra gewicht: dan zou ruis harder lijken dan praten.
    rel = db - np.maximum(top, top.max() - 20)
    uit = []
    for i, x in enumerate(sporen):
        ander = np.delete(rel, i, axis=0).max(0)
        houd = (rel[i] >= ander - 6).astype(float)
        houd = np.convolve(np.pad(houd, 2, mode="edge"), np.ones(5), mode="valid") > 0    # 0,2 s ruimte aan beide kanten
        y = np.array(x[:n * blok], dtype=np.float32)
        y[np.repeat(~houd, blok)] = 0.0
        uit.append(y)
    return uit


def voeg_samen(per_stem, rest):
    """Een lijst woorden van alle stemmen, op volgorde. per_stem: [(nummer, woorden)]; rest: wat er in het hele geluid
    gezegd wordt (andere spelers, vrienden op Discord). Daarvan blijven alleen de zinnen waar niemand van jullie praat.
    Ondertitels staan een voor een in beeld: praten er twee tegelijk, dan wint de langste zin."""
    alle = []
    for wie, woorden in per_stem:
        alle += [[dict(w, wie=wie) for w in z] for z in zinnen(woorden)]
    bezet = [(w["s"] - 0.3, w["e"] + 0.3) for z in alle for w in z]
    for z in zinnen(rest):
        dubbel = sum(1 for w in z if any(b < w["e"] and w["s"] < e for b, e in bezet))
        if dubbel <= 0.3 * len(z):
            alle.append([dict(w) for w in z])
    houd = []
    for z in sorted(alle, key=lambda z: (-(z[-1]["e"] - z[0]["s"]), z[0]["s"])):
        s, e = z[0]["s"], z[-1]["e"]
        dekt = sum(max(0.0, min(e, h[-1]["e"]) - max(s, h[0]["s"])) for h in houd)
        if dekt <= 0.5 * max(0.05, e - s):
            houd.append(z)
    uit, tot = [], 0.0
    for z in sorted(houd, key=lambda z: z[0]["s"]):
        for w in z:
            if w["e"] <= tot:
                continue                                # valt helemaal onder de vorige zin
            w["s"] = round(max(w["s"], tot), 2)
            tot = w["e"]
            uit.append(w)
    return uit


# ----------------------------------------------------------------------------- tweede mening
TWIJFEL = 0.75            # is het model hier minder zeker van, dan luistert een tweede model mee
LIJKT = 0.55


def twijfelt(woorden):
    return any(_zeker(z) < TWIJFEL for z in zinnen(woorden))


def _zeker(z):
    # Lange woorden wegen zwaarder: "de" en "het" zijn makkelijk, het woord waar het om gaat niet.
    gewicht = [max(1, len(_kaal(w["w"]))) for w in z]
    return sum(g * w.get("p", 1.0) for g, w in zip(gewicht, z)) / sum(gewicht)


def tweede_mening(woorden, ander):
    """Zinnen waar het eerste model aan twijfelt blijven alleen als het tweede model daar ongeveer hetzelfde hoort."""
    from difflib import SequenceMatcher
    uit = []
    for z in zinnen(woorden):
        if _zeker(z) < TWIJFEL:
            s, e = z[0]["s"] - 0.4, z[-1]["e"] + 0.4
            a = "".join(_kaal(w["w"]) for w in z)
            b = "".join(_kaal(w["w"]) for w in ander if w["e"] > s and w["s"] < e)
            if SequenceMatcher(None, a, b, autojunk=False).ratio() < LIJKT:
                z = [dict(w, p=min(w.get("p", 1.0), 0.3)) for w in z]      # zekere_zinnen laat hem dan weg
        uit += z
    return uit


def hoor_alles(x, sporen, a, uitschrijven=None):
    """Alles uitschrijven: het hele geluid, en elke microfoon apart als die er is. Geeft (woorden, het gebruikte model).
    Elk woord houdt in "r" wat er echt gezegd is (niet afgeplakt); main haalt dat eraf."""
    def hoor(y, model):
        w, m = schrijf_uit_veilig(y, model, a.taal, a.prompt, uitschrijven)
        return [dict(v, r=t) for v, (s, t) in zip(w, list(ECHT_GEZEGD))], m
    bronnen = [(nr, y) for (nr, naam), y in sporen] + [(0, x)]
    gehoord, model, gezegd = [], a.model, []
    for nr, y in bronnen:
        w, model = hoor(y, model)                       # lukte het grote model niet, dan meteen het kleinere
        gehoord.append(w)
        gezegd += [(v["s"], v["r"]) for v in w]
    if model == GROOT_MODEL:
        try:
            for i, (nr, y) in enumerate(bronnen):
                if twijfelt(gehoord[i]):
                    gehoord[i] = tweede_mening(gehoord[i], hoor(y, SNEL_GROOT_MODEL)[0])
        except Exception:
            pass                                        # geen tweede mening: dan telt de eerste
    ECHT_GEZEGD[:] = sorted(gezegd)
    if not sporen:
        return gehoord[0], model
    return voeg_samen([(nr, w) for (nr, y), w in zip(bronnen[:-1], gehoord)], gehoord[-1]), model


class HeelWoord:
    def __init__(self, w):
        self.word, self.start, self.end, self.probability = w.word or "", w.start, w.end, w.probability


def hele_woorden(woorden):
    """Whisper knipt een woord soms in stukken: " knock" en "-out". Alleen een stuk met een spatie ervoor is een nieuw
    woord. Zonder dit stond er "knock -out" in de ondertitels en in de titel van de clip."""
    uit = []
    for w in woorden:
        t = w.word or ""
        vorige = uit[-1] if uit else None
        # Alleen bij talen met spaties tussen de woorden, en niet na het einde van een zin ("Nee.Ja"), wel bij "3.5".
        los = (not t.strip() or vorige is None or t[0].isspace() or vorige.word[-1:].isspace() or ord(t[0]) >= 0x250
               or not vorige.word.strip() or (vorige.word[-1] in ".!?\u2026" and not t[0].isdigit()))
        if los:
            uit.append(HeelWoord(w))
            continue
        a, b = len(vorige.word.strip()), len(t.strip())
        vorige.probability = (vorige.probability * a + w.probability * b) / (a + b)
        vorige.word += t
        vorige.end = w.end
    return uit


def woorden_uit(segmenten):
    woorden = []
    del ECHT_GEZEGD[:]
    for seg in segmenten:
        if is_verzinsel(getattr(seg, "text", "")):
            continue
        if getattr(seg, "no_speech_prob", 0.0) > 0.8 and getattr(seg, "avg_logprob", 0.0) < -1.0:
            continue
        for w in hele_woorden(getattr(seg, "words", None) or []):
            t = (w.word or "").strip()
            if not t or w.probability < 0.15:
                continue
            ECHT_GEZEGD.append((float(w.start), t))
            woorden.append({"w": plak_af(t), "s": round(float(w.start), 2), "e": round(float(w.end), 2),
                            "p": round(float(w.probability), 2)})
    return woorden


# ----------------------------------------------------------------------------- namen en zekerheid
def _kaal(tekst):
    t = unicodedata.normalize("NFD", (tekst or "").lower())
    return "".join(c for c in t if c.isalnum())


def _klank(tekst):
    """Hoe een naam ongeveer klinkt: "Tadik", "Tadek" en "Taddeck" geven hetzelfde. De eerste klinker telt mee,
    de klinkers daarna niet (die zijn in het Nederlands vaak onduidelijk)."""
    t = _kaal(tekst)
    for a, b in (("sch", "sg"), ("ch", "g"), ("ph", "f"), ("th", "t"), ("ck", "k"), ("qu", "kw"), ("x", "ks"),
                 ("c", "k"), ("q", "k"), ("z", "s"), ("v", "f"), ("ij", "y"), ("ei", "y"), ("ie", "i"), ("oe", "u"),
                 ("ou", "au"), ("dt", "t")):
        t = t.replace(a, b)
    t = re.sub(r"h$", "", t)
    t = re.sub(r"d$", "t", re.sub(r"(.)\1+", r"\1", t))
    uit, klinker = "", False
    for c in t:
        if c in "aeiouy":
            uit += "-" if klinker else c
            klinker = True
        else:
            uit += c
    return re.sub(r"-+", "-", uit).rstrip("-")


def lees_verbeter(tekst):
    """"Tarek=dadelijk;nick zo=Nixo" wordt [(["tarek"], "dadelijk"), (["nick", "zo"], "Nixo")]."""
    uit = []
    for deel in (tekst or "").split(";"):
        fout, is_, goed = deel.partition("=")
        fout = [_kaal(w) for w in fout.split() if _kaal(w)]
        if is_ and fout and goed.strip():
            uit.append((fout, goed.strip()))
    return uit


def _om(eerste, laatste, nieuw):
    """Het nieuwe woord met de leestekens die ervoor en erachter stonden."""
    return re.match(r"^\W*", eerste).group(0) + nieuw + re.search(r"\W*$", laatste).group(0)


def verbeter_namen(woorden, namen, verbeter):
    """Schrijft namen zoals de streamer ze zelf invulde.
    verbeter: altijd vervangen. namen: een woord dat net zo klinkt als een naam uit de lijst en zelf met een hoofdletter
    staat, krijgt de goede schrijfwijze. Aan het begin van een zin heeft elk woord een hoofdletter: daar alleen als
    het spraakmodel zelf twijfelde."""
    uit, i = [], 0
    vormen = [_kaal(w["w"]) for w in woorden]
    while i < len(woorden):
        for fout, goed in verbeter:
            n = len(fout)
            if vormen[i:i + n] == fout:
                stuk = woorden[i:i + n]
                uit.append(dict(stuk[0], w=_om(stuk[0]["w"], stuk[-1]["w"], goed), e=stuk[-1]["e"]))
                i += n
                break
        else:
            uit.append(dict(woorden[i]))
            i += 1
    goed = {_kaal(n): n for n in namen}
    klank = {}
    for n in namen:
        if len(_kaal(n)) >= 4 and " " not in n:
            klank.setdefault(_klank(n), n)
    for i, w in enumerate(uit):
        v = _kaal(w["w"])
        if not re.sub(r"^\W+", "", w["w"])[:1].isupper():
            continue                                    # klein geschreven: een gewoon woord ("roos"), geen naam
        naam = goed.get(v)
        if not naam and len(v) >= 4:
            begin = i == 0 or uit[i - 1]["w"].rstrip()[-1:] in ".!?\u2026"
            if not begin or w.get("p", 1.0) < 0.5:
                naam = klank.get(_klank(v))
        if naam:
            w["w"] = _om(w["w"], w["w"], naam)
    return uit


# Zinnen waar het spraakmodel zelf aan twijfelt, komen niet in beeld: liever even geen tekst dan een foute zin.
ZEKER_ZIN = 0.45


def zekere_zinnen(woorden):
    """Laat de zinnen weg die niet goed te verstaan waren. Geeft (woorden, aantal weggelaten zinnen)."""
    uit, weg = [], 0
    for z in zinnen(woorden):
        z = [w for w in z if _kaal(w["w"])]             # een los streepje is geen ondertitel
        if not z:
            continue
        if _zeker(z) < ZEKER_ZIN:
            weg += 1
        else:
            uit.extend(z)
    return uit, weg


def schrijf_uit_of_test(x, a, sporen=()):
    """De woorden met tijden en het gebruikte model. Vult ook ECHT_GEZEGD."""
    test = os.environ.get("KLIPLAB_TEST_WOORDEN")       # alleen voor de tests: woorden uit een bestand
    if not test:
        return hoor_alles(x, sporen, a)
    with open(test, encoding="utf-8") as f:
        ruw = json.load(f)
    ECHT_GEZEGD[:] = [(float(w["s"]), w["w"]) for w in ruw]
    return [dict(w, w=plak_af(w["w"]), r=w["w"]) for w in ruw if not is_verzinsel(w["w"])], None


def luister(x, a, sporen=()):
    """Alleen uitschrijven wat er in een klare clip gezegd wordt."""
    if len(x) < SR:
        return {"gezegd": []}
    try:
        schrijf_uit_of_test(x, a, sporen)
    except Exception as e:
        return {"fout": ("%s: %s" % (type(e).__name__, e))[:300]}
    return {"gezegd": [{"s": round(s, 2), "w": t} for s, t in ECHT_GEZEGD]}


# ----------------------------------------------------------------------------- start
def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("--start", type=float, default=0.0)
    ap.add_argument("--eind", type=float, default=0.0)
    ap.add_argument("--moment", default="")            # "begin,eind" in seconden vanaf het begin van het bestand
    ap.add_argument("--sterk", action="store_true")
    ap.add_argument("--ondertitels", action="store_true")
    ap.add_argument("--luister", action="store_true")   # alleen uitschrijven wat er gezegd wordt (privélijst)
    ap.add_argument("--nakijken", action="store_true")  # video = een tekstbestand: zit er een uitspraak in om na te kijken?
    ap.add_argument("--model", default=GROOT_MODEL)
    ap.add_argument("--sporen", default="")             # "3|1=Sam|2=Lisa": een spoor per microfoon (lees_sporen)
    ap.add_argument("--taal", default="nl")
    ap.add_argument("--prompt", default="")
    ap.add_argument("--namen", default="")              # "Anne;Tadek": zo moeten deze namen geschreven worden
    ap.add_argument("--verbeter", default="")           # "Tarek=dadelijk;nick zo=Nixo": altijd vervangen
    ap.add_argument("--max", dest="maximum", type=float, default=60.0)
    ap.add_argument("--min", dest="minimum", type=float, default=10.0)
    # Wensen van de streamer (seconden), zie kies_stuk en opmerking.ps1.
    ap.add_argument("--aanloop", type=float, default=0.0)
    ap.add_argument("--nasleep", type=float, default=NASLEEP / 10)
    ap.add_argument("--voor", type=float, default=0.0)
    ap.add_argument("--na", type=float, default=0.0)
    # Opnieuw maken met een opmerking: het stuk van de vorige versie ("begin,eind") en wat eraan verandert (pas_aan).
    ap.add_argument("--vorig", default="")
    ap.add_argument("--erbij-voor", dest="erbij_voor", type=float, default=0.0)
    ap.add_argument("--erbij-na", dest="erbij_na", type=float, default=0.0)
    ap.add_argument("--doel", type=float, default=0.0)
    ap.add_argument("--kant", choices=["na", "voor", "vrij"], default="vrij")
    ap.add_argument("--door", type=float, default=0.0)
    ap.add_argument("--piek", default="")               # "tijd,kracht" van het hoogtepunt in de vorige versie
    ap.add_argument("--verhaal", action="store_true")   # langer: zo lang als het onderwerp van het gesprek duurt
    ap.add_argument("--denk", action="store_true")      # "saai filmpje": zelf bedenken welk stuk beter is
    ap.add_argument("--precies", action="store_true")   # doel is de lengte zonder de dode stukken die eruit gaan
    ap.add_argument("--opening", default="", choices=["", "hoogtepunt", "direct"])
    ap.add_argument("--ffmpeg", default="ffmpeg")
    a = ap.parse_args()

    if a.nakijken:
        try:
            with open(a.video, encoding="utf-8-sig") as f:
                print(json.dumps({"nakijken": nakijken(f.read())}))
        except Exception as e:
            print(json.dumps({"fout": "tekst lezen mislukt: %s" % type(e).__name__}))
        return

    S = max(0.0, a.start)
    duur = a.eind - S if a.eind > S else 0.0
    try:
        x = lees_geluid(a.ffmpeg, a.video, S, duur if duur > 0 else 36000.0)
    except Exception as e:
        stil = getattr(e, "stderr", None) or b""
        if a.luister and (b"does not contain any stream" in stil or b"matches no streams" in stil):
            print(json.dumps({"gezegd": []})); return       # video zonder geluid: er wordt niets gezegd
        print(json.dumps({"fout": "geluid lezen mislukt: %s" % str(e)[:200]})); return
    sporen = []
    if (a.ondertitels or a.luister) and a.sporen:
        try:
            aantal, wie = lees_sporen(a.sporen)
            if wie and tel_sporen(a.ffmpeg, a.video) == aantal:       # een oudere opname heeft de sporen niet
                y = [lees_geluid(a.ffmpeg, a.video, S, duur if duur > 0 else 36000.0, nr) for nr, naam in wie]
                if all(len(v) >= SR for v in y):
                    sporen = list(zip(wie, zonder_overspraak(y)))
        except Exception:
            sporen = []                                 # dan zoals zonder sporen
    if a.luister:
        print(json.dumps(luister(x, a, sporen))); return
    if len(x) < SR:
        print(json.dumps({"fout": "te kort of geen geluid", "seconden": round(len(x) / SR, 1)})); return

    an = analyseer(x)
    hint = None
    if a.moment:
        try:
            m0, m1 = [float(v) for v in a.moment.split(",")[:2]]
            hint = ((m0 - S) * PER_SEC, (m1 - S) * PER_SEC)
        except ValueError:
            hint = None
    plan = kies_stuk(an["interesse"], an["sp"], hint, a.sterk, int(a.maximum * PER_SEC), int(a.minimum * PER_SEC),
                     int(a.aanloop * PER_SEC), int(a.nasleep * PER_SEC), int(a.voor * PER_SEC), int(a.na * PER_SEC), a.opening)
    vorig = None
    if a.vorig:
        try:
            v0, v1 = [float(v) for v in a.vorig.split(",")[:2]]
            vorig = ((v0 - S) * PER_SEC, (v1 - S) * PER_SEC)
        except ValueError:
            vorig = None

    def dood_in(p):
        d = dode_stukken(an["rust"], an["interesse"], p["start"], p["eind"], p["piek"])
        return alleen_stil_beeld(d, lambda b0, b1: beeld_beweging(a.ffmpeg, a.video, S + b0 / PER_SEC, (b1 - b0) / PER_SEC))

    if vorig:
        try:                                            # hetzelfde hoogtepunt als in de vorige versie
            t, kr = [float(v) for v in a.piek.split(",")[:2]]
            if 0 <= (t - S) * PER_SEC < len(an["sp"]):
                plan = dict(plan, piek=int(round((t - S) * PER_SEC)), kracht=kr)
        except ValueError:
            pass

        def maak(doel):
            s, e = pas_aan(an["interesse"], an["sp"], vorig, plan["piek"], int(a.erbij_voor * PER_SEC), int(a.erbij_na * PER_SEC),
                           int(doel * PER_SEC), a.kant, int(a.door * PER_SEC), int(a.maximum * PER_SEC))
            return zet_stuk(plan, s, e, len(an["sp"]), int(a.maximum * PER_SEC))
        plan = maak(a.doel)
        if a.precies and a.doel:
            weg = sum(b1 - b0 for b0, b1 in dood_in(plan)) / PER_SEC - (2.0 if plan["teaser"] else 0.0)
            if abs(weg) >= 1:
                plan = maak(max(8.0, a.doel + weg))
    woorden, extra, ruw = [], {}, []
    if a.ondertitels or (vorig and (a.verhaal or a.denk)):
        try:
            woorden, model = schrijf_uit_of_test(x, a, sporen)
            if model:
                extra["ondertitel_model"] = model
            ruw = [(w.pop("r", w["w"]), w["s"], w.get("p", 1.0)) for w in woorden]
            if sporen:
                extra["stemmen"] = [{"nr": nr, "naam": naam, "woorden": sum(1 for w in woorden if w.get("wie") == nr)}
                                    for (nr, naam), y in sporen]
            woorden = verbeter_namen(woorden, [n.strip() for n in a.namen.split(";") if n.strip()],
                                     lees_verbeter(a.verbeter))
        except Exception as e:
            extra["ondertitel_fout"] = ("%s: %s" % (type(e).__name__, e))[:300]
    n, maxf = len(an["interesse"]), int(a.maximum * PER_SEC)
    ow, kennis = onderwerp_kennis() if woorden else (None, None)
    if vorig and a.denk:
        s, e, redenen = denk_na(an, woorden, vorig, maxf, ow=ow, k=kennis)
        if "ander" in redenen:
            it = an["interesse"]
            p = max(range(s, e), key=lambda x: it[x])
            plan = dict(plan, piek=p, kracht=round(it[p] - sorted(it)[n // 2], 3))
        plan = zet_stuk(plan, s, e, n, maxf)
        extra["denk"] = {"redenen": redenen}
    elif vorig and a.verhaal and ow:
        v = [max(0, min(n, int(t))) for t in vorig]
        r = heel_onderwerp(ow, kennis, woorden, v, a.kant, maxf, n)
        # Loopt het onderwerp nauwelijks door, dan geldt de gewone stap langer: je vroeg erom.
        if r and (r["eind"] - r["start"]) - (v[1] - v[0]) >= 40:
            plan = zet_stuk(plan, r["start"], r["eind"], n, maxf)
            extra["verhaal"] = {"af": r["af"] and (r["begin_af"] or a.kant == "na"), "over": r["over"]}
    if woorden and a.sterk and vorig:
        plan = op_zinnen(plan, woorden, maxf, n)
    elif woorden and a.sterk:
        plan = verleng_gesprek(plan, woorden, an["laag"], an["hoog"], maxf, n)
        if ow:
            # Vroeg je om korter, sneller beginnen of eerder stoppen, dan komt er aan die kant niets bij.
            plan = rond_af(ow, kennis, plan, woorden, an["interesse"], maxf, 0 if a.nasleep < NASLEEP / 10 else 120, 0 if a.aanloop else 80)
        plan = op_zinnen(plan, woorden, maxf, n, 15 if a.opening == "direct" else 40)
    dood = dood_in(plan)
    uit = {
        "versie": 1,
        "start": round(S + plan["start"] / PER_SEC, 2),
        "eind": round(S + plan["eind"] / PER_SEC, 2),
        "teaser": [round(S + t / PER_SEC, 2) for t in plan["teaser"]] if plan["teaser"] else None,
        "piek": round(S + plan["piek"] / PER_SEC, 2) if plan["piek"] is not None else None,
        "keuze": plan["keuze"],
        "opening": welke_opening(plan),
        # Hoe veel het hoogtepunt boven de rest van de clip uitsteekt (lachen/hard ten opzichte van gewoon).
        # maak-staand gebruikt dit om alleen bij een echte clou slow motion of een freeze te doen.
        "piekkracht": plan.get("kracht") if plan["piek"] is not None else None,
        "kenmerken": kenmerken_voor_score(an, plan),
        "spraakbron": an["spraakbron"],
        "stiltes": [[round(S + b0 / PER_SEC, 2), round(S + b1 / PER_SEC, 2)] for b0, b1 in dood],
        "levendig": [[round(S + b0 / PER_SEC, 2), round(S + b1 / PER_SEC, 2)] for b0, b1 in levendige_stukken(an["interesse"])],
        "woorden": [],
    }
    uit.update(extra)
    if ruw:
        roep = roep_cijfer(ruw, an["interesse"], plan)
        if roep is not None:
            uit["kenmerken"]["roep"] = roep
    if a.ondertitels and "ondertitel_fout" not in extra:
        try:
            p0, p1 = plan["start"], plan["eind"]
            staart = an["interesse"][max(p0, p1 - 40):p1]
            uit["gesprek"] = gesprek_cijfer(woorden, an["laag"], an["hoog"], p0 / PER_SEC, p1 / PER_SEC,
                                            bool(staart) and max(staart) >= 0.25)
            # Alles wat er gezegd is, voor de privélijst. maak-staand bewaart het alleen op deze pc (prive-controle.ps1).
            uit["gezegd"] = [{"s": round(S + s, 2), "w": t} for s, t in ECHT_GEZEGD]
            uit["nakijken"] = nakijken(" ".join(t for s, t in ECHT_GEZEGD if p0 / PER_SEC - 1 <= s <= p1 / PER_SEC + 1))
            zeker, uit["onzeker"] = zekere_zinnen(woorden)
            uit["woorden"] = [dict(w, s=round(S + w["s"], 2), e=round(S + w["e"], 2)) for w in zeker]
        except Exception as e:
            uit["ondertitel_fout"] = ("%s: %s" % (type(e).__name__, e))[:300]
    print(json.dumps(uit))


if __name__ == "__main__":
    main()
