"""Controleert of events/event-overlay.html de clips van Kliplab niet stoort.

Nodig: python, numpy, playwright (met chromium) en ffmpeg.   Draaien: python events/test_event_overlay.py
Per event:
 1. rechtsonder (de webcam) blijft leeg;
 2. Kliplab vindt de webcam nog precies zo (dezelfde regels als KliplabCam in maak-staand.ps1), ook zonder webcam
    mag de versiering niet voor een webcam worden aangezien;
 3. een stilstaand beeld (menu) wordt nog als stilstaand herkend (freezedetect, zelfde instelling als Kliplab).
"""
import pathlib, subprocess, sys
import numpy as np
from playwright.sync_api import sync_playwright

HIER = pathlib.Path(__file__).resolve().parent
# naam, tijd op de pc, moet stilstaand beeld herkend blijven? (rond middernacht is er bewust veel beweging)
MOMENTEN = [
    ("kerst", "2026-12-25T21:00:00", True),
    ("nieuwjaar, dagen", "2026-12-29T21:00:00", True),
    ("nieuwjaar, uren", "2026-12-31T21:00:00", True),
    ("nieuwjaar, feest", "2027-01-01T00:01:00", False),
    ("geen event", "2027-01-10T21:00:00", True),
]
CAM = (1258, 608, 658, 354)


def png_naar_rgba(data):
    r = subprocess.run(["ffmpeg", "-v", "error", "-i", "pipe:0", "-f", "rawvideo", "-pix_fmt", "rgba", "pipe:1"], input=data, capture_output=True, check=True)
    return np.frombuffer(r.stdout, np.uint8).reshape(1080, 1920, 4)


def zoek_webcam(beeld):
    """Zelfde regels als KliplabCam.Zoek: oranje kader in het gebied x 960-1920, y 360-1080, op halve grootte."""
    b = beeld[360:1080, 960:1920].reshape(360, 2, 480, 2, 3).mean((1, 3))
    o = (b[..., 0] > 190) & (b[..., 1] > 50) & (b[..., 1] < 140) & (b[..., 2] < 90)
    rijen = np.where(o.sum(1) >= 100)[0]
    if not len(rijen):
        return None
    top = rijen[0]
    span = min(70, 360 - top - 1)
    if span < 30:
        return None
    kol = np.where(o[top:top + span].sum(0) >= span * 6 // 10)[0]
    if not len(kol) or kol[-1] - kol[0] < 100:
        return None
    l, r = kol[0], kol[-1]
    onder = [y for y in range(top + 30, 360) if o[y, l:r + 1].sum() >= (r - l) * 6 // 10]
    return (l, top, r, onder[0]) if onder else None


def achtergrond(met_cam):
    y, x = np.mgrid[0:1080, 0:1920]
    a = np.stack([60 + x // 24, 70 + y // 14, 110 - y // 20], -1).astype(np.uint8)
    if met_cam:
        cx, cy, w, h = CAM
        a[cy:cy + h, cx:cx + w] = (232, 85, 28)
        a[cy + 10:cy + h - 10, cx + 10:cx + w - 10] = (90, 70, 60)
    return a


def leg_op(bg, laag):
    al = laag[..., 3:].astype(np.float32) / 255
    return (bg * (1 - al) + laag[..., :3] * al).astype(np.uint8)


def main():
    fouten = 0
    bg, leeg = achtergrond(True), achtergrond(False)
    goed = zoek_webcam(bg)
    assert goed and zoek_webcam(leeg) is None, "het testbeeld zelf klopt niet"
    with sync_playwright() as p:
        br = p.chromium.launch()
        for naam, dag, stil in MOMENTEN:
            pg = br.new_page(viewport={"width": 1920, "height": 1080})
            js = []
            pg.on("pageerror", lambda e: js.append(str(e)))
            pg.goto((HIER / "event-overlay.html").as_uri() + "?stil&dag=" + dag)
            pg.evaluate("document.fonts.load('600 30px Unbounded')")
            pg.evaluate("for(let i=0;i<300;i++)__stap(i*33.3)")
            ff = subprocess.Popen(["ffmpeg", "-hide_banner", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "1920x1080", "-r", "10", "-i", "pipe:0",
                                   "-vf", "crop=1180:1080:70:0,scale=320:-2,freezedetect=n=0.003:d=2", "-f", "null", "-"], stdin=subprocess.PIPE, stderr=subprocess.PIPE)
            hoek = cam = vals = 0
            for f in range(60):
                pg.evaluate("f=>{for(let i=0;i<3;i++)__stap(9990+(f*3+i)*33.3)}", f)
                laag = png_naar_rgba(pg.screenshot(omit_background=True))
                hoek = max(hoek, int(laag[590:, 1240:, 3].max()))
                if f % 6 == 0:
                    cam += zoek_webcam(leg_op(bg, laag)) != goed
                    vals += zoek_webcam(leg_op(leeg, laag)) is not None
                ff.stdin.write(leg_op(leeg, laag).tobytes())
            ff.stdin.close()
            uit = ff.stderr.read().decode()
            ff.wait()
            gezien = "freeze_start" in uit
            ok = not js and hoek <= 8 and not cam and not vals and (gezien or not stil)
            fouten += not ok
            print(("GOED " if ok else "FOUT "), naam, "| rechtsonder:", hoek, "| webcam gemist:", cam, "| vals alarm:", vals, "| stilstaand beeld herkend:", gezien, "|", js or "geen scriptfouten")
            pg.close()
        br.close()
    sys.exit(1 if fouten else 0)


if __name__ == "__main__":
    main()
