#!/usr/bin/env python3
"""Kliplab - herkennen dat er iets geroepen wordt ("NEE!", "wat?!"). Gebruikt door zoek_momenten.py en viraal.py."""
import re
import unicodedata

# Een uitroep telt pas echt als hij ook hard klinkt: "nee" en "wat" vallen in elk gesprek, een geschreeuwde "NEE!" niet.
ROEP_ALTIJD = {"omg", "wow", "help", "jezus", "jezusmina", "fuck", "shit", "godver", "godverdomme", "kut", "holy", "wtf", "oei", "aah", "aaah"}
ROEP_HARD = {"nee", "neee", "neeee", "no", "nooo", "wat", "what", "hoezo", "waarom", "stop", "wacht", "ren", "rennen", "weg", "kijk",
             "dood", "serieus", "echt", "yes", "ja", "jaaa", "schiet", "hou", "hoe", "huh", "he", "hey", "nooit", "kom", "oh", "ooh"}


def _vorm(w):
    w = "".join(c for c in unicodedata.normalize("NFD", (w or "").lower()) if c.isalpha())
    return re.sub(r"(.)\1{3,}", r"\1\1\1", w)


def roep_kracht(woorden, hard):
    """Hoe sterk wordt er geroepen? Geeft (0 tot 1, de uitroepen). woorden: (tekst, tijd, zekerheid).
    hard(tijd): klinkt het daar hard? Hetzelfde woord telt hoogstens 2 keer: Whisper blijft bij lawaai soms hangen in
    "Ja. Ja. Ja. Ja."."""
    som, gezien, uit = 0.0, {}, []
    for tekst, tijd, zeker in woorden:
        v = _vorm(tekst)
        if zeker < 0.5 or v not in ROEP_ALTIJD and v not in ROEP_HARD:
            continue
        luid = bool(hard(tijd))
        punt = 1.0 if luid else 0.5 if v in ROEP_ALTIJD else 0.3 if tekst.strip()[-1:] == "!" else 0.0
        if not punt or gezien.get(v, 0) >= 2:
            continue
        gezien[v] = gezien.get(v, 0) + 1
        som += punt
        if v not in uit:
            uit.append(v)
    return min(1.0, som / 3.0), uit
