# Kliplab

**Van stream naar clips, op je eigen pc.** Kliplab haalt na elke stream zelf de leukste momenten uit je opname, maakt er staande clips van en zet ze op YouTube Shorts, Instagram Reels en TikTok.

![Kliplab](Kliplab/app/Kliplab-logo.png)

## Wat Kliplab voor je doet

| | |
| --- | --- |
| **Momenten vinden** | Na je stream luistert Kliplab je opname door en kiest de leukste momenten. Dat gebeurt op je eigen pc: je opnames gaan nergens heen. |
| **Staande clips maken** | 9:16-clips met je webcam boven en de game onder, een sterke start, een hooktekst en ondertitels die woord voor woord meelopen. |
| **Viraal-score** | Elke clip krijgt een score van 0 tot 100. De beste clips gaan op je beste tijd online, zwakke clips blijven staan tot jij ze kiest. |
| **Automatisch posten** | Een wachtrij zet op vaste tijden de volgende clip op YouTube en Instagram, ook als Kliplab dicht is. TikTok gaat met één klik. |
| **Live-check** | Eén knop controleert voor je live gaat of OBS, je geluid en je internet in orde zijn. |
| **Cijfers** | Zie per clip hoeveel kijkers bleven kijken, en welke games en posttijden het best werken. |
| **Meldingen** | Optioneel een seintje op je telefoon bij elke post en als er iets misgaat. |

## Wat je nodig hebt
- Windows 10 of 11
- OBS Studio, dat je streams opneemt
- Internet tijdens het installeren (Kliplab downloadt eenmalig ffmpeg en de momenten-zoeker, samen ongeveer 300 MB, en voor ondertitels nog ongeveer 0,5 GB)
- Een YouTube-kanaal. Instagram (professioneel account) en TikTok zijn optioneel.

## Installeren
1. Download `Kliplab-Setup-x.y.z.exe` bij de [nieuwste versie](https://github.com/freed-cloud/stream-tools/releases/latest) en dubbelklik.
2. Windows meldt misschien "Onbekende uitgever". Klik op *Meer informatie* en dan *Toch uitvoeren*.
3. Kliplab opent met de pagina **Aan de slag**. Loop de stappen een keer door:
   - je kanaal en mappen
   - onderdelen installeren (gaat vanzelf)
   - Kliplab met Windows laten starten
   - YouTube koppelen, en eventueel Instagram en TikTok
   - automatisch posten aanzetten

Daarna hoef je niets meer te doen: streamen, en Kliplab doet de rest. Je clips staan in *Video's\Kliplab*.

Er zijn geen beheerdersrechten nodig. Een nieuwe versie installeer je over de oude heen; je instellingen en koppelingen blijven staan.

## Privacy en veiligheid
- Je opnames en clips blijven op je eigen pc. Alleen de clips die je post gaan naar YouTube, Instagram of TikTok.
- Inlogsleutels worden versleuteld opgeslagen en zijn alleen leesbaar voor je eigen Windows-account.
- Kliplab vraagt alleen de rechten die nodig zijn: uploaden en je eigen cijfers lezen. Het kan niets verwijderen.

Meer details in [SECURITY.md](SECURITY.md).

---

## Voor ontwikkelaars

| Map | Inhoud |
| --- | --- |
| `Kliplab/app` | Het programma: PowerShell (venster en posten) en Python (momenten zoeken, viraal-score) |
| `Kliplab/installer`, `Kliplab/launcher` | Installer (Inno Setup) en `Kliplab.exe` |
| `ClipPoster`, `StreamCheck` | Posten en Live-check; worden bij het bouwen in `app` gezet |
| `tests` | Tests met nagebootste mappen en echte bestandsnamen |

Tests draaien bij elke wijziging via GitHub Actions op Windows PowerShell 5.1, PowerShell 7 en Linux. Zelf draaien:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\Run-Tests.ps1
```

Een nieuwe versie maken: verhoog `Kliplab/versie.txt` en `$KliplabVersie` in `Stream-app.ps1`, en zet een tag `kliplab-vX.Y.Z`.
