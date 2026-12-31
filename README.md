# Kliplab

**Van stream naar clips, op je eigen pc.** Kliplab haalt na elke stream zelf de leukste momenten uit je opname, maakt er staande clips van en zet ze op YouTube Shorts, Instagram Reels en TikTok.

![Kliplab](Kliplab/app/Kliplab-logo.png)

## Zo werkt het in het kort

![Zo werkt Kliplab: streamen, momenten zoeken, clip maken, viraal-score, wachtrij en posten, en Kliplab leert van je kijkcijfers](docs/img/hoe-het-werkt.png)

## Zo ziet een clip eruit

![Opbouw van een Kliplab-clip: webcam boven, hooktekst op de naad, game eronder met ondertitels per woord en een voortgangsbalk, plus de drie clipstijlen Reactie, Chaos en Filmisch](docs/img/clip-opbouw.png)

## Wat Kliplab voor je doet

| | |
| --- | --- |
| **Momenten vinden** | Na je stream luistert Kliplab je opname door en kiest de leukste momenten. Dat gebeurt op je eigen pc: je opnames gaan nergens heen. |
| **Clippen met je stem** | Optioneel: zeg tijdens je stream "Kliplab, clip dat" en de laatste 30 seconden worden een clip. Met de replaybuffer van OBS aan meteen, anders na de stream. Werkt op je eigen pc, zonder Claude. |
| **Staande clips maken** | 9:16-clips in drie opmaken (webcam boven en game onder, het hele streambeeld, of de webcam groot), gekozen per moment, met een zoom op je webcam bij een grote reactie, een sterke start, een clipbait-hooktekst, ondertitels die woord voor woord meelopen met de kernwoorden groot en in kleur, en drie clipstijlen (Reactie, Chaos, Filmisch) met zoom, slow motion en eigen geluidseffecten. Dode stukken (lang stil terwijl ook het beeld stilstaat) knipt Kliplab eruit, zoals een clipper doet. Kliplab kiest de stijl per game en leert welke werkt. |
| **Viraal-score** | Elke clip krijgt een score van 0 tot 100. De beste clips gaan op je beste tijd online, zwakke clips blijven staan tot jij ze kiest. Clips met vooral praten krijgen een eigen cijfer voor het gesprek, met een korte conclusie erbij. |
| **Automatisch posten** | Een wachtrij zet op vaste tijden de volgende clip op YouTube en Instagram, ook als Kliplab dicht is. TikTok gaat met één klik. |
| **Eerst testen** | Met Instagram gekoppeld gaat een nieuwe clip eerst alleen daarheen. Na 3 dagen gaan de clips die het beter doen dan je andere Reels ook naar YouTube en TikTok. Uit te zetten. |
| **Meerdere kanalen** | Post voor meer dan één kanaal, elk met eigen koppelingen, map, wachtrij en posttijden. Ook video's van buiten Kliplab (bijvoorbeeld uit HeyGen) gaan mee. |
| **Wat ga je posten?** | Per kanaal drie vragen (onderwerp, bron, doel). Kliplab past de YouTube-categorie, labels, regels, volgorde, stappen en kleur daarop aan, en leert per soort wat werkt. |
| **Live-check** | Eén knop op het Overzicht controleert voor je live gaat of OBS, je geluid, je internet en je titel en labels op Twitch in orde zijn. |
| **Cijfers** | Zie per clip hoeveel kijkers bleven kijken, en welke games en posttijden het best werken. Met Instagram gekoppeld trekt Kliplab een conclusie: pak je views, en lopen gesprekken beter of slechter dan actie? |
| **Privélijst** | Vul bij Instellingen namen, woorden en onderwerpen in die niet online mogen. Kliplab vergelijkt wat er in elke clip gezegd wordt, de titel en de hooktekst ermee, en zet zo'n clip bij *Te keuren* in plaats van hem te posten. |
| **Keuren op je telefoon** | Optioneel: bekijk nieuwe clips in de Kliplab-app op je telefoon en kies Goed, Afkeuren, Hook wisselen, Effecten minder of Opnieuw maken. Je pc doet de rest, en Kliplab leert van je keuzes. |
| **Zeg wat er beter kan** | Typ bij het keuren (op je pc of telefoon) kort wat anders moet, zoals "te lang, ondertitels groter". Kliplab laat zien wat hij begreep en past nieuwe clips erop aan. Werkt zonder Claude. |
| **Verhaal als je gaat streamen** | Optioneel: op het tijdstip dat jij kiest (standaard een uur voor je starttijd) zet Kliplab een verhaal op Instagram (zonder link, die kan een app daar niet plaatsen). Ga je live, dan krijg je een tweede verhaal op je telefoon om zelf te delen met de linksticker. Met een eigen foto of een beeld uit je sterkste clip. |
| **Meldingen** | Optioneel een seintje op je telefoon bij elke post en als er iets misgaat. |

## Wat je nodig hebt
- Windows 10 of 11
- OBS Studio, dat je streams opneemt
- Internet tijdens het installeren (Kliplab downloadt eenmalig ffmpeg en de momenten-zoeker, samen ongeveer 300 MB, en voor ondertitels nog ongeveer 3 GB)
- Een YouTube-kanaal. Instagram (professioneel account) en TikTok zijn optioneel.

## Installeren
1. Download `Kliplab-Setup-x.y.z.exe` bij de [nieuwste Kliplab-versie](https://github.com/freed-cloud/stream-tools/releases) en dubbelklik.
2. Windows meldt misschien "Onbekende uitgever". Klik op *Meer informatie* en dan *Toch uitvoeren*.
3. Kliplab opent met de pagina **Aan de slag**. Loop de stappen een keer door:
   - je kanaal en mappen
   - onderdelen installeren (gaat vanzelf)
   - Kliplab met Windows laten starten
   - YouTube koppelen, en eventueel Instagram en TikTok
   - automatisch posten aanzetten

Daarna hoef je niets meer te doen: streamen, en Kliplab doet de rest. Je clips staan in *Video's\Kliplab*.

Er zijn geen beheerdersrechten nodig. Een nieuwe versie installeer je over de oude heen; je instellingen en koppelingen blijven staan. Kliplab kijkt bij de start en daarna elke 6 uur of er een nieuwe versie is. Staat het venster niet open, dan werkt Kliplab zichzelf bij: nooit terwijl je live bent, er een opname loopt, OBS open staat of er gepost of een clip gemaakt wordt. Uitzetten kan bij Instellingen > Deze pc. Staat het venster open, dan staat de nieuwe versie bovenin; klik erop om bij te werken. Zelf zoeken kan bij Instellingen > Onderhoud > Nieuwe versie zoeken.

## Privacy en veiligheid

![Wat blijft op je pc en wat gaat online: opnames, spraakherkenning, clips maken, sleutels, chatberichten en de originele clips blijven op je pc; geposte clips, kijkcijfers, inloggen, voorvertoningen om te keuren en voor TikTok te kiezen, meldingen en updates gaan online; Claude is optioneel](docs/img/wat-blijft-waar.png)

- Je opnames en clips blijven op je eigen pc. De clips die je post gaan naar YouTube, Instagram of TikTok. Met keuren aan gaat er ook een voorvertoning naar de Kliplab-server (zie hieronder).
- Zet je *Clips keuren op je telefoon* aan, dan gaat van elke clip die klaarstaat een kleine voorvertoning (540 pixels breed) met titel en tekst naar de Kliplab-server, en ook wat je zelf bij het keuren typt. Staat de clip op YouTube, dan haalt Kliplab die weer weg. Is TikTok ook gekoppeld, dan staan je 10 best bekeken Reels die nog niet op TikTok staan er op dezelfde manier, tot ze op TikTok staan. Zet je keuren uit, dan haalt Kliplab alle voorvertoningen van de server.
- Reageer je op je Twitch-chat, dan kan dat bericht met de naam van de kijker in de clip komen, en dus ook online. Kliplab leest de chat daarvoor mee als je live bent, zonder in te loggen. De berichten blijven op je pc en gaan na 30 dagen weg. Uitzetten kan bij Viraal > Clip-recept.
- Zet je het *Spraakcommando* aan, dan luistert Kliplab mee met de microfoons die in OBS staan, alleen als je streamt of opneemt. Dat gebeurt op je eigen pc; het geluid wordt niet bewaard of verstuurd. Het staat uit tot je het aanzet.
- Je privélijst en de uitgeschreven tekst van je clips blijven op je pc. Staat keuren op je telefoon aan, dan gaat bij zo'n clip alleen de melding mee dat je eerst moet luisteren, niet het woord of het onderwerp. Dat geldt ook voor een uitspraak die je eerst zelf moet horen.
- Zet je *Verhaal op Instagram* aan, dan gaat het verhaal vooraf naar Instagram. Het verhaal bij live gaan gaat als plaatje via ntfy.sh naar je telefoon en is daar 3 uur op te halen voor wie het adres van de melding kent. Staan meldingen uit, dan blijft het plaatje op je pc.
- Inlogsleutels worden versleuteld opgeslagen en zijn alleen leesbaar voor je eigen Windows-account.
- Kliplab vraagt alleen de rechten die nodig zijn: uploaden en je eigen cijfers lezen. Het kan niets verwijderen.
- Claude is optioneel. Vul je zelf een Claude-sleutel in, dan gaan per clip een paar beelden en wat er gezegd wordt naar Claude, en de reacties van kijkers als je die zelf invult (zonder namen en links). Wat je invult bij *Voor wie zijn je clips?* en *Woorden waarop je kijkers zoeken* gaat dan ook mee. Claude bedenkt hookteksten en kraakt ze daarna af als kritische kijker. Zonder sleutel werkt Kliplab ook.

Meer details in [SECURITY.md](SECURITY.md).

## Licentie
De code is openbaar om te bekijken, maar niet vrij te gebruiken, kopiëren of verkopen. Zie [LICENSE](LICENSE).

---

## Hoe het is gebouwd

Kliplab begon met twee echte problemen op onze eigen stream:
- Een Windows-update veranderde ongemerkt de headset, en de stream had ruim 7 uur geen geluid. Dat werd de **Live-check**.
- Clips posten kostte elke dag veel klikken en ging soms mis: verkeerd kanaal, dubbel, verkeerde volgorde. Dat werd de **wachtrij met automatisch posten**.

Daarna groeide het uit tot één app die het hele traject van opname tot post doet.

```mermaid
flowchart LR
    A[OBS-opname] --> B[Clip-hulp<br/>geluid en beeld lezen]
    B --> C[Momenten-zoeker<br/>faster-whisper, lokaal]
    C --> D[Knippen en staand maken<br/>ffmpeg, hook, ondertitels]
    D --> E[Viraal-score]
    E --> F{Wachtrij}
    F -- Windows-taak, vaste tijden --> Y[YouTube Shorts]
    F --> I[Instagram Reels]
    F -- met een klik --> T[TikTok]
    Y -- cijfers --> E
```

| Onderdeel | Techniek |
| --- | --- |
| Venster | WinForms vanuit Windows PowerShell 5.1 (zit standaard in Windows) |
| Momenten zoeken, ondertitels | Python met faster-whisper, alles op de eigen pc |
| Video | ffmpeg: knippen, 9:16 maken, tekst en ondertitels inbranden |
| Inloggen | OAuth 2.0 met PKCE en state-controle, lokale redirect op 127.0.0.1 |
| Posten | YouTube Data API v3 (hervatbare upload), Instagram Graph API, TikTok Content Posting API |
| Sleutels bewaren | Windows DPAPI, alleen leesbaar voor het eigen Windows-account |
| Automatisch posten | Windows Taakplanner als gewone gebruiker, geen beheerdersrechten |
| Installer | Inno Setup en een eigen `Kliplab.exe` (C#), gebouwd door GitHub Actions |

**Veiligheidsnetten bij het posten**
- *Juiste kanaal:* gaat een upload naar een ander kanaal, dan telt hij niet als gepost en stopt het automatisch posten.
- *Nooit dubbel:* de status wordt vlak voor elke upload opnieuw gelezen, en een slot zorgt dat venster en taak nooit tegelijk uploaden.
- *Veilig opslaan:* eerst naar een tijdelijk bestand, dan in één keer vervangen. Is het statusbestand toch kapot, dan stopt Kliplab in plaats van alles opnieuw te posten.
- *Fouten zijn zichtbaar:* in het logboek, in het venster en als melding op de telefoon. Lukt een clip of opname niet, dan gaat de rest door en probeert Kliplab het later opnieuw.

**Testen.** De tests bootsen de echte mappen na, met echte bestandsnamen en teksten. Ze controleren onder andere de volgorde van de wachtrij, dat er nooit dubbel gepost wordt (ook niet als venster en taak tegelijk werken), het gedrag bij een verkeerd kanaal of een kapot statusbestand, en de videobewerking met echte video's. Ze draaien bij elke wijziging automatisch op Windows en Linux.

Gebouwd in november en december 2026 samen met Claude (Anthropic). Ik heb het probleem bepaald, de keuzes gemaakt en alles op de eigen stream-pc getest; de code is mede door AI geschreven en door aparte AI-reviewers nagekeken.

## Over de maker
Ik ben Freddy den Haan uit Venlo. Ik zoek een plek in IT-support of AI consulting, met als doel AI Consultant worden. Kliplab laat zien hoe ik werk: een echt probleem zien, uitzoeken waar AI en automatisering tijd besparen, het bouwen en het goed testen. Contact: [freddydenhaan.com](https://freddydenhaan.com/).

---

## Voor ontwikkelaars

| Map | Inhoud |
| --- | --- |
| `Kliplab/app` | Het programma: venster (`Stream-app.ps1`), posten (`ClipPoster.ps1`), Live-check (`StreamCheck.ps1`), clip-hulp en de Python-onderdelen |
| `Kliplab/installer`, `Kliplab/launcher` | Installer (Inno Setup) en `Kliplab.exe` |
| `server` | Kliplab-server (Cloudflare Worker): accounts, koppelen zonder eigen developer-apps en de telefoonapp. Zie [server/README.md](server/README.md) |
| `tests` | Tests met nagebootste mappen en echte bestandsnamen |
| `docs/img` | Uitlegplaatjes voor deze README; de bron van een plaatje staat in `docs/img/bron` |

Tests draaien bij elke wijziging via GitHub Actions op Windows PowerShell 5.1, PowerShell 7 en Linux. Zelf draaien:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\Run-Tests.ps1
cd server; npm test
```

Een nieuwe versie maken: verhoog `Kliplab/versie.txt` en `$KliplabVersie` in `Stream-app.ps1`, en zet een tag `kliplab-vX.Y.Z`.
