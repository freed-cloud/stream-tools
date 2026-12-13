# Kliplab - welke game is dit? Herkent de game van een clip aan het beeld.
#
# Kliplab leert van clips waarvan de game al bekend is (hashtag in de tekst, of eerder herkend en bevestigd)
# en vergelijkt daar elke onbekende clip mee: kleuren en verdeling van het beeld, op een paar momenten in
# de clip. Alles op deze pc, zonder internet. Een stream is meestal een game: twijfelt Kliplab bij een
# clip, dan telt mee wat de andere clips van dezelfde stream zijn.
#
# Gebruik:  python game_herkennen.py opdracht.json uitvoer.json
#   opdracht.json: {"ffmpeg": "...", "cache": "...", "clips": [{"id": "...", "pad": "...", "game": "GTA 6" of "",
#                   "groep": "2026-11-19 16-47-23"}]}
#   uitvoer.json:  {"games": {...aantal voorbeelden per game...}, "clips": {"<id>": {"game": "...",
#                   "zeker": 0.0-1.0, "bron": "beeld" | "stream" | "", "reden": "..."}}}
#   Met --test: geen uitvoer per onbekende clip, maar hoe goed de bekende clips herkend worden
#   (elke clip zonder zijn eigen stream, waar dat kan).
import json
import os
import subprocess
import sys

import numpy as np

BREED, HOOG = 48, 64          # verkleind beeld per moment (staand 9:16, onderste 2/3)
MOMENTEN = 10                 # zoveel momenten per clip
K = 7                         # zoveel dichtstbijzijnde voorbeelden per moment
ZEKER = 0.75                  # vanaf hier is de herkenning zeker genoeg om de game te zetten
MIN_VOORBEELDEN = 5           # zoveel bekende clips per game nodig voordat Kliplab die game herkent


def lees_beelden(ffmpeg, pad):
    """Een paar momenten uit de clip, als kleine rgb-beeldjes (aantal x HOOG x BREED x 3, uint8)."""
    duur = 0.0
    try:
        p = subprocess.run([ffmpeg, "-hide_banner", "-i", pad], capture_output=True, text=True,
                           errors="replace", timeout=60)
        for regel in p.stderr.splitlines():
            regel = regel.strip()
            if regel.startswith("Duration:"):
                h, m, s = regel.split(",")[0].split()[1].split(":")
                duur = int(h) * 3600 + int(m) * 60 + float(s)
                break
    except Exception:
        return None
    if duur <= 1:
        return None
    # Niet de eerste 3 seconden (hooktekst) en niet het einde.
    begin, eind = min(3.0, duur * 0.2), duur * 0.95
    stap = max(0.5, (eind - begin) / MOMENTEN)
    filt = ("fps=1/{:.3f},crop=iw:ih*2/3:0:ih/3,scale={}:{}:flags=area".format(stap, BREED, HOOG))
    try:
        p = subprocess.run([ffmpeg, "-hide_banner", "-loglevel", "error", "-ss", "{:.2f}".format(begin), "-i", pad,
                            "-an", "-vf", filt, "-frames:v", str(MOMENTEN), "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
                           capture_output=True, timeout=180)
    except Exception:
        return None
    n = len(p.stdout) // (BREED * HOOG * 3)
    if p.returncode != 0 or n == 0:
        return None
    return np.frombuffer(p.stdout[: n * BREED * HOOG * 3], dtype=np.uint8).reshape(n, HOOG, BREED, 3)


def kenmerken(beelden):
    """Per moment: kleurverdeling (HSV) en een grof kleurenraster, samen een vector."""
    uit = []
    for b in beelden:
        x = b.astype(np.float32) / 255.0
        r, g, bl = x[..., 0], x[..., 1], x[..., 2]
        mx, mn = x.max(axis=2), x.min(axis=2)
        d = mx - mn + 1e-6
        h = np.where(mx == r, ((g - bl) / d) % 6, np.where(mx == g, (bl - r) / d + 2, (r - g) / d + 4)) / 6.0
        s = np.where(mx > 0, (mx - mn) / (mx + 1e-6), 0)
        v = mx
        hi = np.clip((h * 12).astype(int), 0, 11)
        si = np.clip((s * 4).astype(int), 0, 3)
        vi = np.clip((v * 4).astype(int), 0, 3)
        hist = np.bincount((hi * 16 + si * 4 + vi).ravel(), minlength=192).astype(np.float32)
        hist = np.sqrt(hist / hist.sum())                      # Hellinger: afstand tussen verdelingen
        raster = x.reshape(4, HOOG // 4, 3, BREED // 3, 3).mean(axis=(1, 3)).ravel()
        rand = np.abs(np.diff(v, axis=0)).mean() + np.abs(np.diff(v, axis=1)).mean()
        uit.append(np.concatenate([hist, raster * 0.5, [rand * 2.0]]))
    return np.array(uit, dtype=np.float32)


def laad_cache(pad):
    try:
        with open(pad, "r", encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return {}


def kenmerken_van(clip, ffmpeg, cache):
    try:
        st = os.stat(clip["pad"])
    except OSError:
        return None
    sleutel = "{}|{}|{}".format(clip["pad"], st.st_size, int(st.st_mtime))
    if sleutel in cache:
        return np.array(cache[sleutel], dtype=np.float32)
    b = lees_beelden(ffmpeg, clip["pad"])
    if b is None:
        return None
    k = kenmerken(b)
    cache[sleutel] = k.round(4).tolist()
    return k


def stemmen(k, ref_k, ref_game, ref_clip, ref_groep, zonder_clip, zonder_groep, games):
    """Stemmen per game voor de momenten in k. Voorbeelden uit dezelfde clip (en evt. stream) tellen niet mee."""
    mag = (ref_clip != zonder_clip)
    if zonder_groep is not None:
        mag &= (ref_groep != zonder_groep)
    if mag.sum() < K:
        return None, None
    rk, rg = ref_k[mag], ref_game[mag]
    totaal = np.zeros(len(games), dtype=np.float64)
    dichtst = []
    for f in k:
        d = np.sqrt(((rk - f) ** 2).sum(axis=1))
        idx = np.argpartition(d, K)[:K]
        dichtst.append(float(d[idx].min()))
        for i in idx:
            totaal[rg[i]] += 1.0 / (d[i] + 0.05)
    return totaal / totaal.sum(), float(np.median(dichtst))


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    test = "--test" in sys.argv
    with open(args[0], "r", encoding="utf-8-sig") as f:
        opdracht = json.load(f)
    ffmpeg = opdracht.get("ffmpeg") or "ffmpeg"
    cache_pad = opdracht.get("cache") or ""
    cache = laad_cache(cache_pad) if cache_pad else {}
    clips = opdracht.get("clips") or []

    # Kenmerken van alle clips (bekend en onbekend).
    per_clip = {}
    for c in clips:
        k = kenmerken_van(c, ffmpeg, cache)
        if k is not None and len(k):
            per_clip[c["id"]] = k
    if cache_pad:
        try:
            tmp = cache_pad + ".bezig"
            with open(tmp, "w", encoding="utf-8") as f:
                json.dump(cache, f)
            os.replace(tmp, cache_pad)
        except Exception:
            pass

    # Voorbeelden: bekende clips, per game.
    tel = {}
    for c in clips:
        if c.get("game") and c["id"] in per_clip:
            tel[c["game"]] = tel.get(c["game"], 0) + 1
    games = sorted(g for g, n in tel.items() if n >= MIN_VOORBEELDEN)
    uit = {"games": tel, "clips": {}}
    if len(games) < 1:
        uit["fout"] = "te weinig clips met een bekende game om van te leren"
        schrijf(args[1], uit)
        return
    ref_k, ref_game, ref_clip, ref_groep = [], [], [], []
    for c in clips:
        if c.get("game") in games and c["id"] in per_clip:
            for f in per_clip[c["id"]]:
                ref_k.append(f); ref_game.append(games.index(c["game"])); ref_clip.append(c["id"]); ref_groep.append(c.get("groep", ""))
    ref_k = np.array(ref_k, dtype=np.float32); ref_game = np.array(ref_game)
    ref_clip = np.array(ref_clip, dtype=object); ref_groep = np.array(ref_groep, dtype=object)

    # Hoe ver liggen momenten van dezelfde game normaal van elkaar? Verder weg = waarschijnlijk een andere game.
    normaal = []
    for c in clips:
        if c.get("game") in games and c["id"] in per_clip:
            p, d = stemmen(per_clip[c["id"]], ref_k, ref_game, ref_clip, ref_groep, c["id"], None, games)
            if d is not None:
                normaal.append(d)
    grens = float(np.percentile(normaal, 95)) * 1.6 if normaal else 1e9

    def oordeel(c, zonder_groep):
        k = per_clip.get(c["id"])
        if k is None:
            return {"game": "", "zeker": 0.0, "bron": "", "reden": "beeld niet te lezen"}
        p, d = stemmen(k, ref_k, ref_game, ref_clip, ref_groep, c["id"], zonder_groep, games)
        if p is None:
            return {"game": "", "zeker": 0.0, "bron": "", "reden": "te weinig voorbeelden"}
        i = int(np.argmax(p))
        if len(games) == 1:
            # Maar een game om mee te vergelijken: alleen zeker als het beeld er echt op lijkt.
            z = 1.0 if d <= grens / 1.6 else 0.0
            return {"game": games[0], "zeker": z, "bron": "beeld", "reden": "", "afstand": round(d, 3)}
        r = {"game": games[i], "zeker": round(float(p[i]), 3), "bron": "beeld", "reden": "", "afstand": round(d, 3)}
        if d > grens:
            r.update(zeker=0.0, reden="lijkt op geen van de bekende games (nieuwe game?)")
        return r

    if test:
        uit["test"] = {"grens": round(grens, 3)}
        for soort, zonder_stream in (("zonder_eigen_clip", False), ("zonder_eigen_stream", True)):
            goed = fout = twijfel = overgeslagen = 0
            fouten = []
            for c in clips:
                if c.get("game") not in games or c["id"] not in per_clip:
                    continue
                r = oordeel(c, c.get("groep", "") if zonder_stream else None)
                if r["reden"] == "te weinig voorbeelden":
                    overgeslagen += 1
                elif r["zeker"] < ZEKER:
                    twijfel += 1
                elif r["game"] == c["game"]:
                    goed += 1
                else:
                    fout += 1
                    fouten.append({"id": c["id"], "echt": c["game"], "herkend": r["game"], "zeker": r["zeker"]})
            uit["test"][soort] = {"goed": goed, "fout": fout, "twijfel": twijfel, "overgeslagen": overgeslagen, "fouten": fouten[:30]}
        schrijf(args[1], uit)
        return

    onbekend = [c for c in clips if not c.get("game")]
    for c in onbekend:
        uit["clips"][c["id"]] = oordeel(c, None)
    # Twijfel bij een clip? Kijk naar de andere clips van dezelfde stream.
    groepen = {}
    for c in onbekend:
        r = uit["clips"][c["id"]]
        if r["zeker"] >= ZEKER:
            groepen.setdefault(c.get("groep", ""), []).append(r["game"])
    for c in clips:
        if c.get("game") and c.get("groep"):
            groepen.setdefault(c["groep"], []).append(c["game"])
    for c in onbekend:
        r = uit["clips"][c["id"]]
        if r["zeker"] >= ZEKER or not r["bron"] or "nieuwe game" in r["reden"]:
            continue
        stemmen_groep = groepen.get(c.get("groep", ""), [])
        if len(stemmen_groep) >= 3:
            beste = max(set(stemmen_groep), key=stemmen_groep.count)
            deel = stemmen_groep.count(beste) / len(stemmen_groep)
            if deel >= 0.8 and (beste == r["game"] or r["zeker"] < 0.5):
                r.update(game=beste, zeker=round(deel, 3), bron="stream")
    schrijf(args[1], uit)


def schrijf(pad, data):
    tmp = pad + ".bezig"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
    os.replace(tmp, pad)


if __name__ == "__main__":
    main()
