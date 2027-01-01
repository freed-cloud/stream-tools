#!/usr/bin/env python3
"""Zoekt de leukste momenten in een stream (versie 3).

Gebruik: python3 -I zoek_momenten.py geluid.m4a [--zwart naam.zwart.txt] [--hud naam.hud.mp4] [--top 10]

Vier soorten momenten:
  1. "lachen of gillen"       : hoge, luide stemmen en het snelle ha-ha-ha-ritme (uit het geluid)
  2. "dood met reactie"       : het spelbeeld wordt zwart en er wordt hard op gereageerd (zwart.txt + geluid)
  3. "praten met anderen"     : het spel laat links in beeld zien dat een andere speler praat, en er
                                wordt tegelijk veel gepraat (hud.mp4 + geluid)
  4. "druk gesprek met elkaar": veel en hard praten, twee stemmen, zonder andere spelers
Elke clip begint bij een adempauze kort voor het moment en eindigt kort erna.
Met --luister schrijft het de kandidaten ook uit: wordt er iets geroepen ("NEE!", "wat?!"), dan schuift dat moment op.
Uitvoer: JSON op stdout.
Leest alleen bestanden via ffmpeg/ffprobe en rekent met numpy en faster_whisper.vad.
"""
import argparse, importlib.util, json, os, subprocess, time
import numpy as np
from faster_whisper.vad import VadOptions, get_speech_timestamps

SR = 16000
N, H = 512, 320          # venster 32 ms, stap 20 ms (50 per seconde)


def lees_geluid(pad):
    cmd = ["ffmpeg", "-v", "error", "-i", pad, "-vn", "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"]
    return np.frombuffer(subprocess.run(cmd, check=True, capture_output=True).stdout, dtype=np.float32)


def spraak_masker(x, n):
    """Per 0,1 s: wordt er gepraat? (Silero VAD, in blokken van 20 minuten)"""
    sp = np.zeros(n * 10, dtype=np.float32)
    opties = VadOptions(threshold=0.5, min_speech_duration_ms=200, min_silence_duration_ms=300, speech_pad_ms=100)
    blok = 20 * 60 * SR
    for b in range(0, len(x), blok):
        for seg in get_speech_timestamps(x[b:b + blok], opties, sampling_rate=SR):
            sp[(b + seg["start"]) * 10 // SR:(b + seg["end"]) * 10 // SR + 1] = 1.0
    return sp


def kenmerken(x):
    """Per stap van 20 ms: hardheid van het stemgebied, hoe 'stemachtig' het klinkt, en de toonhoogte."""
    nf = (len(x) - N) // H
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
    """Het 'ha-ha-ha'-ritme: 3 of meer korte, hoge stemstootjes vlak na elkaar."""
    trein = np.zeros(len(hv), dtype=np.float32)
    d = np.diff(np.concatenate(([0], hv.astype(np.int8), [0])))
    begin = np.flatnonzero(d == 1); eind = np.flatnonzero(d == -1)
    kort = (eind - begin >= 2) & (eind - begin <= 15)          # 40 tot 300 ms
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


def pauzes(sp, minimaal):
    d = np.diff(np.concatenate(([1], (sp > 0.5).astype(np.int8), [1])))
    begin = np.flatnonzero(d == -1); eind = np.flatnonzero(d == 1)
    return [(int(b), int(e)) for b, e in zip(begin, eind) if e - b >= minimaal]


def lees_zwart(pad):
    """Regels 'start;eind' in seconden. Geeft een lijst van (start, eind)."""
    uit = []
    try:
        for regel in open(pad, encoding="ascii", errors="ignore"):
            regel = regel.strip()
            if not regel or regel.startswith("#"): continue
            a, b = regel.split(";")[:2]
            uit.append((float(a), float(b)))
    except (OSError, ValueError):
        return []
    return uit


GOLF = [
    "............................",
    "............................",
    "............................",
    ".................##.........",
    "........##.......##.........",
    "........##.......##.........",
    "........##....##.##.........",
    "......#.##....##.##.##......",
    ".....##.##....##.##.##......",
    ".....##.##.##.##.##.##......",
    "...#.##.##.##.##.##.##.#....",
    "...#.##.##.##.##.##.##.##...",
    "..##.##.##.##.##.##.##.##...",
    "..##.##.##.##.##.##.##.##...",
    "..##.##.##.##.##.##.##.##...",
    "..##.##.##.##.##.##.##.##...",
    "...#.##.##.##.##.##.##.##...",
    ".....##.##.##.##.##.##.#....",
    ".....##.##.##.##.##.##......",
    ".....##.##....##.##.##......",
    "........##....##.##.##......",
    "........##....##.##.........",
    "........##.......##.........",
    ".........#.......##.........",
    "............................",
    "............................"]
MEGAFOON = [
    "........................",
    "........................",
    "........................",
    "................####....",
    "..............######....",
    ".....#......#######.....",
    "...#######..########.#..",
    "...#######..########..#.",
    "...#######..########.##.",
    "...#######..########..#.",
    "..########..########.#..",
    "..########..########....",
    "....####....#######.....",
    ".....##........####.....",
    ".....##..........##.....",
    ".....##.................",
    ".....###................",
    "........................"]


def _sjabloon(regels):
    t = np.array([[1.0 if c == "#" else 0.0 for c in r] for r in regels], dtype=np.float32)
    return (t - t.mean()) / t.std()


def lees_hud(pad):
    """Leest het strookje beeld (480x108, grijs) en zegt per beeld of links het praat-icoon van een
    andere speler te zien is: het golfje (radio) of de megafoon (dichtbij praten)."""
    try:
        tijden = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v", "-show_entries", "frame=pts_time",
                                 "-of", "csv=p=0", pad], check=True, capture_output=True, text=True).stdout.split()
        t = np.array([float(s.strip(",")) for s in tijden])
        ruw = subprocess.run(["ffmpeg", "-v", "error", "-i", pad, "-fps_mode", "passthrough", "-f", "rawvideo",
                              "-pix_fmt", "gray", "-"], check=True, capture_output=True).stdout
        fr = np.frombuffer(ruw, np.uint8).reshape(-1, 108, 480).astype(np.float32)
    except Exception:
        return None, None
    k = min(len(t), len(fr)); t, fr = t[:k], fr[:k]
    if k < 20: return None, None
    beste = np.zeros(k, dtype=np.float32)
    for regels, x0 in ((GOLF, 10), (MEGAFOON, 11)):
        tz = _sjabloon(regels); h, w = tz.shape
        for y in range(0, 108 - h + 1):
            for x in range(x0 - 2, x0 + 3):
                p = fr[:, y:y + h, x:x + w]
                c = ((p - p.mean((1, 2), keepdims=True)) * tz).mean((1, 2)) / np.maximum(p.std((1, 2)), 4.0)
                beste = np.maximum(beste, c)
    orde = np.argsort(t)
    return t[orde], (beste > 0.6)[orde]


def verruim(gekozen, voor, na, einde):
    """Ruimte voor en na elk gekozen moment (seconden), zonder het moment van een andere clip mee te nemen.
    `gekozen` staat op volgorde van start; `einde` is de lengte van de opname."""
    kernen = [(g["moment_begin"], g["moment_eind"]) for g in gekozen]
    for i, g in enumerate(gekozen):
        s, e = g["start"], g["start"] + g["duur"]
        laagste = max([0.0] + [k1 + 1.0 for k0, k1 in kernen[:i]])
        hoogste = min([float(einde)] + [k0 - 1.0 for k0, k1 in kernen[i + 1:]])
        s2 = min(s, max(s - voor, laagste))
        e2 = max(e, min(e + na, hoogste))
        g["start"], g["duur"] = round(s2, 1), round(e2 - s2, 1)
    return gekozen


def lees_voorkeur(tekst):
    """'soort=1.20,soort=0.80' naar {soort: getal}, tussen 0,5 en 2. Onleesbare stukken tellen niet mee."""
    uit = {}
    for deel in (tekst or "").split(","):
        naam, is_, getal = deel.partition("=")
        try:
            uit[naam.strip()] = max(0.5, min(2.0, float(getal)))
        except ValueError:
            pass
    return uit


def met_voorkeur(quotum, volgorde, voorkeur):
    """Hoeveel van elke soort eerst, en in welke volgorde aanvullen. Van elke soort blijft er minstens een over,
    zodat Kliplab blijft meten of dat nog klopt. Zonder voorkeur verandert er niets."""
    if not any(abs(voorkeur.get(s, 1.0) - 1.0) >= 0.05 for s in volgorde):
        return quotum, volgorde
    nieuw = {s: max(1, int(quotum[s] * voorkeur.get(s, 1.0) + 0.5)) for s in volgorde}
    return nieuw, sorted(volgorde, key=lambda s: -voorkeur.get(s, 1.0))


# ----------------------------------------------------------------------------- wat er geroepen wordt
ROEP_VOORSPRONG = 4.0     # hoogstens zoveel plekken schuift een moment op in de lijst van zijn soort
ROEP_MODEL = "large-v3-turbo"


def _roep_kracht():
    """roep_kracht uit uitroepen.py. Via het pad, want Kliplab start Python zonder de programmamap in het zoekpad (-P)."""
    spec = importlib.util.spec_from_file_location(
        "kliplab_uitroepen", os.path.join(os.path.dirname(os.path.abspath(__file__)), "uitroepen.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m.roep_kracht


def op_uitroepen(lijst):
    """Momenten waarin geroepen wordt schuiven op. Zonder uitroepen blijft de volgorde precies gelijk."""
    plek = sorted(range(len(lijst)), key=lambda i: (i - ROEP_VOORSPRONG * lijst[i].get("roep", 0.0), i))
    return [lijst[i] for i in plek]


def _whisper(taal):
    from faster_whisper import WhisperModel
    wm = WhisperModel(ROEP_MODEL, device="cpu", compute_type="int8", cpu_threads=max(2, (os.cpu_count() or 4) // 2))

    def hoor(stuk):
        segmenten, _ = wm.transcribe(stuk, language=taal or None, word_timestamps=True, vad_filter=True,
                                     condition_on_previous_text=False, beam_size=1)
        return [(w.word or "", float(w.start), float(w.probability)) for s in segmenten for w in (s.words or [])]
    return hoor


def luister_naar(lijsten, x, hard, hoor, tijd_max, klok=time.monotonic):
    """Schrijft de kandidaten uit en zet er "roep" en "uitroepen" bij. De hoogste plekken van elke soort eerst, tot de
    tijd op is. Is de tijd op, dan doet dat stuk van de lijst niet mee en blijft het achter de rest staan. Geeft het aantal."""
    roep_kracht, begin, n = _roep_kracht(), klok(), 0
    for plek in range(max([len(l) for l in lijsten.values()] or [0])):
        for lijst in lijsten.values():
            if plek >= len(lijst):
                continue
            if klok() - begin > tijd_max:
                return n
            g = lijst[plek]
            # Rond het moment: 3 s ervoor tot 5 s erna. Lange momenten: hoogstens 30 s.
            van = max(0.0, g["moment_begin"] - 3)
            tot = min(len(x) / SR, g["moment_eind"] + 5, van + 30)
            woorden = hoor(x[int(van * SR):int(tot * SR)])
            g["roep"], g["uitroepen"] = roep_kracht(woorden, lambda t: hard(van + t))
            g["roep"] = round(g["roep"], 2)
            n += 1
    return n


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("geluid")
    ap.add_argument("--zwart", default=None)
    ap.add_argument("--hud", default=None)
    ap.add_argument("--top", type=int, default=10)
    ap.add_argument("--luister", action="store_true")   # uitschrijven wat er geroepen wordt en dat laten meewegen
    ap.add_argument("--taal", default="nl")
    ap.add_argument("--luister-max", dest="luister_max", type=float, default=900.0)     # hoogstens zoveel seconden
    ap.add_argument("--voorkeur", default="")   # "lachen of gillen=1.30,...": wat bij deze streamer meer of minder oplevert
    ap.add_argument("--aanloop", type=float, default=10.0)     # seconden voor het moment
    ap.add_argument("--min", dest="minimum", type=float, default=12.0)
    ap.add_argument("--max", dest="maximum", type=float, default=60.0)
    # Na het kiezen krijgt elk moment ruimte eromheen, zodat de staande clip langer kan worden als het verhaal dat
    # nodig heeft. Welk stuk er echt in komt, kiest viraal.py.
    ap.add_argument("--ruimte-voor", dest="ruimte_voor", type=float, default=12.0)
    ap.add_argument("--ruimte-na", dest="ruimte_na", type=float, default=12.0)
    a = ap.parse_args()

    x = lees_geluid(a.geluid)
    n = len(x) // SR
    if n < 60:
        print(json.dumps({"fout": "geluid te kort", "seconden": n})); return
    x = x[: n * SR]
    sp = spraak_masker(x, n)
    totaal_spraak = float(sp.mean())
    if sp.sum() < 200:
        print(json.dumps({"fout": "bijna geen stemmen gevonden", "spraak_procent": round(100 * totaal_spraak, 1), "seconden": n})); return

    db, harm, f0 = kenmerken(x)
    m = min(len(db) // 5, len(sp))                # aantal stappen van 0,1 s
    db, harm, f0, sp = db[:m * 5], harm[:m * 5], f0[:m * 5], sp[:m]
    sp_f = np.repeat(sp, 5) > 0.5
    basis = float(np.median(db[sp_f]))            # gewone praathardheid

    hv = (harm > 0.55) & (f0 > 280) & (db > basis + 8)             # hoge, luide stem
    trein = lach_treinen(hv)
    hv1 = hv.reshape(m, 5).mean(1)
    tr1 = trein.reshape(m, 5).max(1)
    lach = hv1 + 1.5 * tr1
    luid = ((db > basis + 12) & (harm > 0.45)).reshape(m, 5).mean(1)
    stem = sp_f & (harm > 0.5)
    laag = (stem & (f0 < 165)).reshape(m, 5).mean(1)               # lage stem
    hoog = (stem & (f0 > 185)).reshape(m, 5).mean(1)               # hoge stem

    def venster(sig, w):
        return np.convolve(sig, np.ones(w, dtype=np.float32), mode="valid") / w

    gaten_start = pauzes(sp, 4)
    gaten_eind = pauzes(sp, 6)
    actief = np.convolve(lach, np.ones(10, dtype=np.float32) / 10, mode="same") > 0.08
    levendig = np.convolve(luid + hv1, np.ones(10, dtype=np.float32) / 10, mode="same") > 0.05

    # Andere spelers praten (uit het beeld), per 0,1 s
    ander = np.zeros(m, dtype=np.float32)
    hud_ok = False
    if a.hud:
        ht, haan = lees_hud(a.hud)
        if ht is not None:
            hud_ok = True
            pos = np.clip(np.searchsorted(ht, np.arange(m) / 10.0, side="right") - 1, 0, len(ht) - 1)
            ander = haan[pos].astype(np.float32)
    zwart = lees_zwart(a.zwart) if a.zwart else []

    def begin_bij_pauze(k0, aanloop):
        doel = k0 - int(aanloop * 10)
        kand = [e for b, e in gaten_start if k0 - int(aanloop * 10) - 80 <= e <= k0 - int(aanloop * 10) + 50 and e <= k0 - 30]
        return max(0, (min(kand, key=lambda e: abs(e - doel)) - 3) if kand else doel)

    def eind_na_levendig(k1, rek=350):
        j = k1
        while j - k1 < rek:
            na = np.flatnonzero(levendig[j + 1:j + 31])
            if not len(na): break
            j = j + 1 + int(na[-1])
        j = min(j, k1 + rek, m - 1)
        kand = [b for b, e in gaten_eind if j + 3 <= b <= j + 40]
        return min(m, (kand[0] + 8) if kand else j + 15)

    def maak(start, eind, k0, k1, soort, score):
        if eind - start < a.minimum * 10:
            eind = min(m, start + int(a.minimum * 10))
        if eind - start > a.maximum * 10:         # te lang: aanloop inkorten tot 4 s voor het moment, daarna het eind
            start = min(max(start, eind - int(a.maximum * 10)), max(0, k0 - 40))
            eind = min(eind, start + int(a.maximum * 10))
        return {"start": round(start / 10, 1), "duur": round((eind - start) / 10, 1),
                "moment_begin": round(k0 / 10, 1), "moment_eind": round(k1 / 10, 1),
                "soort": soort, "score": round(float(score), 3),
                "spraak_procent": int(round(100 * float(sp[start:eind].mean()))),
                "harde_seconden": int(round(float(hv1[start:eind].sum() + luid[start:eind].sum()) / 10)),
                "andere_spelers_procent": int(round(100 * float(ander[start:eind].mean())))}

    def pieken(sig, afstand, minimaal, hoeveel):
        werk = sig.copy(); uit = []
        while len(uit) < hoeveel:
            i = int(werk.argmax())
            if werk[i] < minimaal: break
            uit.append((i, float(werk[i])))
            werk[max(0, i - afstand): i + afstand] = 0
        return uit

    lijsten = {}

    # 1. Lachen of gillen
    w = 100
    v_lach = venster(lach, w); v_sp10 = venster(sp, w)
    v = v_lach.copy(); v[v_sp10 < 0.15] = 0
    kand = []
    for i, s in pieken(v, 1200, 0.03, 12):
        k0, k1 = i, min(m - 1, i + w)
        binnen = np.flatnonzero(actief[k0:k1])
        if len(binnen):
            k0, k1 = k0 + int(binnen[0]), k0 + int(binnen[-1])
            while k1 - k0 < 250:
                na = np.flatnonzero(actief[k1 + 1:k1 + 31])
                if not len(na): break
                k1 = k1 + 1 + int(na[-1])
            while k1 - k0 < 250:
                voor = np.flatnonzero(actief[max(0, k0 - 30):k0])
                if not len(voor): break
                k0 = max(0, k0 - 30) + int(voor[0])
        kand.append(maak(begin_bij_pauze(k0, a.aanloop), eind_na_levendig(k1), k0, k1, "lachen of gillen", s))

    # 1b. Lang en hard reageren, ook met een lage stem. Het ha-ha-ritme hierboven let op hoge stemmen en op
    # korte uitschieters; wie 20 seconden lang hard schreeuwt of lacht met een lage stem viel daardoor weg.
    # Om en om met de lijst hierboven, zodat beide manieren van reageren aan bod komen.
    w = 200
    v = venster(luid, w); v[venster(sp, w) < 0.15] = 0
    top = kand[0]["score"] if kand else 0.0
    lang = []
    pk = pieken(v, 1200, 0.05, 6)
    for i, s in pk:
        k0, k1 = i, min(m - 1, i + w)
        binnen = np.flatnonzero(luid[k0:k1] > 0)
        if len(binnen):
            k0, k1 = k0 + int(binnen[0]), k0 + int(binnen[-1])
        # De score op dezelfde schaal als hierboven: de hardste lange reactie telt even zwaar als de beste lach.
        sc = s / pk[0][1] * top if top > 0 else s
        lang.append(maak(begin_bij_pauze(k0, a.aanloop), eind_na_levendig(k1), k0, k1, "lachen of gillen", sc))
    samen = []
    for j in range(max(len(kand), len(lang))):
        for lijst in (kand, lang):
            if j >= len(lijst): continue
            g = lijst[j]
            if not any(g["start"] < h["start"] + h["duur"] and h["start"] < g["start"] + g["duur"] for h in samen):
                samen.append(g)
    lijsten["lachen of gillen"] = samen

    # 2. Dood met reactie: zwart beeld + harde reactie eromheen
    kand = []
    vorige = -9999
    for zs, ze in zwart:
        if zs - vorige < 45: vorige = zs; continue        # zwart vlak na zwart hoort bij dezelfde dood
        vorige = zs
        d = int((zs - 2.0) * 10)                           # zwart.txt is op ongeveer 4 s nauwkeurig
        if d < 300 or d > m - 150: continue
        reactie = float((luid[d - 60:d + 80] + hv1[d - 60:d + 80] + 1.5 * tr1[d - 60:d + 80]).mean())
        if reactie < 0.10 or float(sp[d - 60:d + 80].mean()) < 0.25: continue
        start = begin_bij_pauze(d, 13.0)
        eind = max(eind_na_levendig(d + 30, rek=120), int(zs * 10) + 40)
        kand.append(maak(start, eind, d, d + 30, "dood met reactie", reactie))
    kand.sort(key=lambda g: -g["score"])
    lijsten["dood met reactie"] = kand

    # 3 en 4. Gesprekken: vensters van 30 s
    w = 300
    v_sp = venster(sp, w); v_luid = venster(luid, w); v_ander = venster(ander, w)
    v_laag = venster(laag, w); v_hoog = venster(hoog, w)

    def gesprek(sig, soort, hoeveel):
        uit = []
        for i, s in pieken(sig, 1500, 1e-6, hoeveel):
            k0, k1 = i, min(m - 1, i + w)
            kb = [e for b, e in gaten_start if k0 - 60 <= e <= k0 + 40]
            start = max(0, (min(kb, key=lambda e: abs(e - k0)) - 3) if kb else k0)
            ke = [b for b, e in gaten_eind if k1 - 30 <= b <= k1 + 80]
            eind = min(m, (ke[0] + 8) if ke else k1 + 10)
            uit.append(maak(start, eind, k0, k1, soort, s))
        return uit

    if hud_ok:
        s3 = v_ander * v_sp * (1 + 2 * v_luid)
        s3[(v_ander < 0.5) | (v_sp < 0.45)] = 0
        lijsten["praten met anderen"] = gesprek(s3, "praten met anderen", 8)
    else:
        lijsten["praten met anderen"] = []
    tweestem = np.clip(2 * np.minimum(v_laag, v_hoog) / (v_laag + v_hoog + 1e-6), 0, 1)   # 1 = beide stemmen evenveel
    s4 = v_sp * (1 + 2 * v_luid) * (0.4 + 0.6 * tweestem)
    s4[(v_sp < 0.6) | (v_ander > 0.2)] = 0
    lijsten["druk gesprek met elkaar"] = gesprek(s4, "druk gesprek met elkaar", 8)

    # Wat er geroepen wordt telt mee. Lukt het luisteren niet (model niet te downloaden, te weinig geheugen), dan kiest
    # Kliplab zoals eerst, op het geluid alleen.
    geluisterd, luister_fout = 0, ""
    if a.luister and any(lijsten.values()):
        def hard(t):
            i = int(t * 10)
            return float((luid + hv1)[max(0, i - 2):i + 6].max(initial=0.0)) >= 0.4
        try:
            geluisterd = luister_naar(lijsten, x, hard, _whisper(a.taal), a.luister_max)
            lijsten = {s: op_uitroepen(l) for s, l in lijsten.items()}
        except Exception as e:
            luister_fout = ("%s: %s" % (type(e).__name__, e))[:200]
            for l in lijsten.values():
                for g in l:
                    g.pop("roep", None); g.pop("uitroepen", None)

    # Verdelen: eerst van elke soort een paar, daarna aanvullen. Clips mogen elkaar niet overlappen.
    gekozen = []

    def past(g):
        for h in gekozen:
            if g["start"] < h["start"] + h["duur"] + 20 and h["start"] < g["start"] + g["duur"] + 20:
                return False
        return True

    quotum = {"lachen of gillen": 3, "dood met reactie": 3, "praten met anderen": 2, "druk gesprek met elkaar": 2}
    volgorde = ["lachen of gillen", "dood met reactie", "praten met anderen", "druk gesprek met elkaar"]
    quotum, volgorde = met_voorkeur(quotum, volgorde, lees_voorkeur(a.voorkeur))
    wijzer = {s: 0 for s in volgorde}

    def neem(soort):
        while wijzer[soort] < len(lijsten[soort]):
            g = lijsten[soort][wijzer[soort]]; wijzer[soort] += 1
            if past(g):
                gekozen.append(g); return True
        return False

    for soort in volgorde:
        for _ in range(quotum[soort]):
            if len(gekozen) >= a.top or not neem(soort): break
    bezig = True
    while len(gekozen) < a.top and bezig:
        bezig = False
        for soort in volgorde:
            if len(gekozen) < a.top and neem(soort): bezig = True

    gekozen.sort(key=lambda g: g["start"])
    verruim(gekozen, a.ruimte_voor, a.ruimte_na, n)
    print(json.dumps({"seconden": n, "spraak_procent": round(100 * totaal_spraak, 1),
                      "zwart_beeld_keer": len(zwart), "beeld_gebruikt": bool(hud_ok),
                      "andere_spelers_procent": round(100 * float(ander.mean()), 1),
                      "geluisterd": geluisterd, "luister_fout": luister_fout,
                      "gevonden": {s: len(lijsten[s]) for s in volgorde},
                      "momenten": gekozen}, indent=1))


if __name__ == "__main__":
    main()
