# Logboek verbeter-agent

Per run: datum, waar aan gewerkt, wat veranderd en waarom. Wijzigingen aan andere agents (geplande taken) staan hier ook.

## 2026-12-20 (run 23:10)

- Project: Kliplab (stream-tools), branch `claude/verbeter-20261220-23`.
- Probleem: staande clips met een naam die Kliplab niet herkende werden stil overgeslagen, zonder melding.
- Veranderd: zulke clips staan nu bij Overgeslagen met de reden. Tests toegevoegd.
- Niet gedaan: controle op de pc. De mappen `stream-tools` en `Clips voor socials` waren niet aan de sessie gekoppeld en er was geen shell op de pc. Gewerkt in een kopie van de repo in de cloud.
- Agents: deze run geen agent aangepast.

## 2026-12-21 (run 12:26)

- Project: Kliplab, zelfde branch en pull request als de vorige run (verder verbeterd in plaats van een tweede).
- Gevonden: de namen van de echte clips kloppen, dus de vorige verklaring (naam niet herkend) was niet de oorzaak. De telefoon loopt vol bij 80 clips en weigert daarna nieuwe clips.
- Veranderd: telefoon maakt plaats voor nieuwe clips, keuringen blijven bewaard als de clipsmap even weg is, en Kliplab zegt waarom er niets op de telefoon komt en waar de nieuwste clip in de wachtrij staat.
- Agents: deze run geen agent aangepast.

## 2026-12-21 (run 13:11)

- Agent: Wekelijks streamplan. **Voorstel, nog niet doorgevoerd.** Een geplande run mag geen andere geplande taak wijzigen zonder een bericht van Freddy zelf. Het voorstel staat in het bericht van deze run.
  - Kanaalnaam: de opdracht zegt "waarschijnlijk DoubleTrouble"; het kanaal heet playingparentsnl.
  - Affiliate-eisen: Twitch heeft ze in juni 2026 verlaagd (25 volgers, 4 uur, 4 dagen). Veel sites noemen nog de oude eisen.
  - TwitchTracker en SullyGnome: rechtstreeks openen geeft een toestemmingsvraag waar niemand op antwoordt (de run staat dan minuten stil). Eerst zoeken en dan de gevonden link openen werkt wel. De pagina kan een oude kopie zijn, dus datum controleren.
  - Het weekplan ook echt als bericht en melding sturen.
- IT-scout Venlo: alleen gekeken of zijn lijst te openen is. Dat werkt, niets veranderd.
- Kliplab, zelfde pull request als de vorige runs: clip met heel lange tekst komt nu op de telefoon, en de ronde stopt meteen als de server wegvalt.
- Kon niet: andere repo's koppelen (add_repo is er niet in deze sessie) en de mappen op de pc openen (niet gekoppeld).

## 2026-12-21 (run 15:12)

- Project: Kliplab, zelfde branch en pull request.
- Gevonden: sinds 1.23.0 gaan clips met label Zwak niet vanzelf online. Dat zijn 4 van de 9 clips van 20 december. Kliplab zei niet waarom een clip Zwak is.
- Veranderd: de reden staat nu bij Overgeslagen, Viraal, Controle van de wachtrij en in de vraag bij met de hand posten. De score zelf is niet aangepast.
- Agents: deze run geen agent aangepast.
- Kon niet: de andere projecten (privacytool, Factcheckbot, welkom-terug, ict-portfolio, freed-cloud.github.io). Deze geplande taak heeft daar geen toegang toe.

## 2026-12-21 (vraag van Freddy na de run van 15:12)

- Project: Kliplab, branch `claude/verbeter-20261221-17`.
- Gevraagd: gesprekken diep beoordelen, een conclusie erbij, en op Instagram nakijken of dat views oplevert.
- Veranderd: cijfer en conclusie per gesprek, conclusie over Instagram (middelste Reel, uitschieters, gesprekken tegen actie), en de score leert daarvan.
- Gezien op Instagram (alleen gelezen): 62 Reels met samen 16.845 weergaven, middelste 148. 9 Reels boven de 300 halen samen ongeveer de helft. 41 van de 67 berichten hebben dezelfde titel "Weer een moment uit de stream!".

## 2026-12-21 (run 17:12)

- Agent: Socials: weekrapport en groeitips. **Voorstel, niet doorgevoerd.** update_trigger is geweigerd: in een geplande run mag een andere geplande taak alleen gewijzigd worden na een bericht van Freddy zelf.
  - Gevonden: stap 1 leest `Socials dashboard.html` op het bureaublad en stopt als dat niet lukt. Aan de taak is geen map gekoppeld, dus het bestand is dan niet te openen. Wat de run van 20 december precies deed is niet te zien; hij duurde 4,5 minuut en is als geslaagd gemeld.
  - Voorstel stap 1: niet stoppen, maar doorgaan met de cijfers uit Chrome en het onderzoek, en bovenaan het rapport zeggen dat het dashboard niet is bijgewerkt en waarom.
  - Voorstel stap 3 en 5: het dashboard alleen aanpassen als het gelezen is; andere posttijden dan alleen als advies noemen.
  - Voorstel stap 6: cijfers van vorige week niet bekend, dan dat zeggen en alleen de stand van nu noemen.
  - Freddy zelf: de map Desktop koppelen in de instellingen van die taak.
- Kliplab, zelfde branch en pull request (#60): titel en hooktekst beloven geen lachbui meer als er geen lach of gil gehoord is.
- Kon niet: andere projecten koppelen (add_repo ontbreekt) en de mappen op de pc openen (niet gekoppeld in deze sessie).

## 2026-12-21 (run 19:11)

- Project: Kliplab, branch `claude/verbeter-20261221-19`.
- Gevonden: keuzes bij het keuren konden verdwijnen als de clip-hulp net een ronde draaide. Nagebootst in een test: een op de pc afgekeurde clip stond daarna weer op "te keuren" en mocht dus vanzelf online.
- Veranderd: keuzes en vinkjes van tijdens een ronde blijven staan, keuzes van de telefoon worden eerst op de pc bewaard en dan pas afgemeld, en er is een vorige versie van `telefoon.json` als vangnet.
- Agents: deze run geen agent aangepast.
- Kon niet: andere projecten koppelen (een geplande run mag geen repo's toevoegen) en de mappen op de pc openen (niet gekoppeld in deze sessie).

## 2026-12-21 (run 21:11)

- Project: Kliplab (server en telefoonapp), zelfde branch en pull request (#63).
- Gevonden: videolinks verlopen na 6 uur, maar de telefoonapp hield de oude link vast zolang hij open bleef. Nagebootst in een browser: na 7 uur bleef de link verlopen, ook na Vernieuwen. Kan een deel zijn van "de app toont geen filmpjes".
- Veranderd: oude links worden vervangen, een video die niet laadt geeft een melding met Opnieuw laden, en elke versie van een clip heeft een eigen plek in de opslag. Server-README bijgewerkt.
- Agents: deze run geen agent aangepast. De voorstellen voor Wekelijks streamplan (run 13:11) en Socials (run 17:12) wachten nog op Freddy.
- Kon niet: andere projecten koppelen (add_repo ontbreekt) en de mappen op de pc openen (niet gekoppeld in deze sessie).

## 2026-12-21 (run 23:13)

- Agent: Vacature-agent (nog niet eerder door deze agent bekeken). **Voorstel, niet doorgevoerd.** update_trigger is weer geweigerd: in een geplande run mag een andere geplande taak alleen gewijzigd worden na een bericht van Freddy zelf.
  - De runs zelf lopen goed. Voorstel: het lange werkdocument doorzoeken in plaats van helemaal lezen, verouderde feiten in de opdracht bijwerken, en een extra veiligheidsregel (nooit een assessment- of uploadlink openen of invullen).
  - De details staan alleen in het bericht aan Freddy: deze repo is openbaar.
- Kon niet: andere projecten koppelen (add_repo ontbreekt) en de mappen op de pc openen (niet gekoppeld in deze sessie).

## 2026-12-22 (run 10:56)

- Project: Kliplab, zelfde branch en pull request (#63).
- Gevonden: README, SECURITY.md en het privacyplaatje noemden Clips keuren op je telefoon niet. De README zei "alleen de clips die je post gaan naar YouTube, Instagram of TikTok", maar met keuren aan gaat er van elke klare clip een voorvertoning met titel en tekst naar de Kliplab-server. Ook gevonden: keuren uitzetten laat die voorvertoningen op de server staan (op de takenlijst gezet, niet opgelost).
- Veranderd: README (functie, privacy, map `server`, `npm test`), SECURITY.md en een nieuw plaatje met de regel Clips keuren. De bron van het plaatje staat nu in de repo.
- Agents: deze run geen agent aangepast. De voorstellen voor Wekelijks streamplan, Socials en de Vacature-agent wachten nog op Freddy.
- Kon niet: andere projecten koppelen (een geplande run mag geen repo's toevoegen), de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld) en PowerShell-tests draaien (geen PowerShell in deze omgeving).

## 2026-12-22 (run 13:12)

- Project: Kliplab, zelfde branch en pull request (#63). Volgens de beurt was een ander project aan de beurt, maar daar heeft deze geplande taak geen toegang toe.
- Gevonden: keuren uitzetten liet tot 80 voorvertoningen op de server staan. De telefoon toonde die clips nog, en de knoppen deden niets meer.
- Veranderd: staat keuren uit, dan haalt de clip-hulp een keer de keuzes op die nog wachten en daarna de clips van de server. De keuringen blijven op de pc. Weer aanzetten stuurt de clips opnieuw, met hun keuze. README en de tekst bij het uitvinken zeggen dit.
- Agents: deze run geen agent aangepast. De voorstellen voor Wekelijks streamplan, Socials en de Vacature-agent wachten nog op Freddy.
- Kon niet: PowerShell in deze omgeving installeren (geweigerd), dus alleen getest via de GitHub-tests. De mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld).

## 2026-12-22 (run 15:12)

- Agent: IT-scout Venlo. **Voorstel, niet doorgevoerd.** update_trigger is geweigerd: in een geplande run mag een andere geplande taak alleen gewijzigd worden na een bericht van Freddy zelf.
  - Gecontroleerd: de lijst opent goed (49 bedrijven, 10 tot en met 19 december, de laatste 5 op 19 december). Stap 1 met `topic.sheets` werkt.
  - Gevonden: de opdracht zegt "wissel elke dag van sector en plaats", maar de taak draait nu een keer per week (zaterdag 18:45). Voorstel: elke run de sectoren en plaatsen kiezen die het minst in de lijst staan.
  - Gevonden: de samenvatting gaat alleen via SendUserMessage en er staat geen pushmelding aan. Freddy merkt een run dus niet op zijn telefoon. Voorstel: ook een PushNotification met het aantal bedrijven en de beste kans, en een melding als de run mislukt.
  - Gevonden: de keuzelijst in kolom H (Nieuw, Interessant, Benaderd, Klant, Niet geschikt) loopt tot rij 50. Nieuwe rijen krijgen dan alleen tekst. Voorstel: niets aanpassen, wel melden. Freddy kan de keuzelijst in de Sheet zelf doortrekken.
  - Ook voorgesteld: dubbelen ook op website-domein vergelijken, WebFetch alleen voor links uit zoekresultaten (anders blijft de run hangen op een toestemmingsvraag), nieuwe rijen teruglezen, en stoppen met een melding als de lijst niet opent.
  - Veiligheidsregels (geen contact, niets versturen, geen persoonsgegevens, bestaande rijen niet wijzigen) blijven ongewijzigd.
- Kliplab: deze run niet aangeraakt (agent was aan de beurt).
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld aan deze sessie).

## 2026-12-22 (run 17:11)

- Project: Kliplab, zelfde branch en pull request (#63). De andere projecten waren aan de beurt, maar daar heeft deze geplande taak geen toegang toe.
- Gevonden: het plaatje "Zo werkt Kliplab" in de README zei "De beste gaan eerst" en "zwakke clips wachten tot jij kiest". Sinds 1.24.0 gaat per game de nieuwste stream eerst, en zwakke clips gaan niet vanzelf online. De README zei ook nog "Alleen de clips die je post gaan naar YouTube", direct boven de regel over voorvertoningen op de server.
- Veranderd: plaatje opnieuw gemaakt met de juiste tekst bij stap 4 en 5 (bron nu in `docs/img/bron/hoe-het-werkt.html`), README-regel aangepast, takenlijst bijgewerkt (keuze nieuwste eerst staat afgevinkt).
- Agents: deze run geen agent aangepast. De voorstellen voor Wekelijks streamplan, Socials, de Vacature-agent en IT-scout Venlo wachten nog op Freddy.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld aan deze sessie), dus de geïnstalleerde versie en instellingen niet nagekeken.

## 2026-12-22 (run 19:11)

- Project: Kliplab, zelfde branch en pull request (#63). De andere projecten waren aan de beurt, maar daar heeft deze geplande taak geen toegang toe.
- Gevonden: het plaatje "Zo ziet een Kliplab-clip eruit" in de README zei bij Chaos "zoom met een schok en 1 seconde slow motion". In `maak-staand.ps1` glijden zooms (geen schok) en komt slow motion alleen zonder webcam. Bij "Game eronder" stond "korte zooms op het hoogtepunt", maar met webcam zoomt de webcam in en niet het spel.
- Veranderd: plaatje opnieuw gemaakt in dezelfde opmaak, met de juiste tekst bij Game eronder, Chaos en Filmisch (geen zoom, tot 45 seconden). Bron staat nu in `docs/img/bron/clip-opbouw.html`.
- Agents: deze run geen agent aangepast. De voorstellen voor Wekelijks streamplan, Socials, de Vacature-agent en IT-scout Venlo wachten nog op Freddy.
- Kon niet: de mappen op de pc openen. Ze staan in de opdracht, maar waren niet gekoppeld aan deze sessie. Daardoor ook de geïnstalleerde versie en de nieuwste clips niet nagekeken.

## 2026-12-22 (run 21:11)

- Project: Kliplab, zelfde branch en pull request (#63).
- Gevonden: drie gevallen waarin een clip nog zonder enige melding buiten de wachtrij bleef: een `- tekst.txt` zonder video ernaast (maken mislukt of video verplaatst), een video met een net andere naam (`- staand (1).mp4`), en een lege video van 0 bytes (uploaden mislukte dan elke keer, pas na 3 keer zichtbaar).
- Veranderd: alle drie staan nu bij Controle van de wachtrij of bij Overgeslagen, met wat Freddy kan doen. Een lege video gaat ook niet meer naar de telefoon.
- Agents: deze run geen agent aangepast.
- Kon niet: de mappen op de pc openen (niet gekoppeld in deze sessie, dus niet nagekeken of zulke bestanden er echt staan) en andere projecten koppelen (add_repo ontbreekt).

## 2026-12-23 (run 19:41)

- Project: privacytool (Vergeet Mij), voor het eerst. Branch `claude/verbeter-20261223-19` in die repo. De andere repo's zijn nu wel te bereiken en te pushen.
- Gevonden: de scanstatus werd in de browser bewaard onder de hele zoeklink, met naam, e-mailadres en telefoonnummer erin, terwijl SECURITY.md zei van niet. Ook fouten in de scan, de termijn van een maand en de weergave op de telefoon.
- Veranderd: alleen nog een code in de opslag, oude opslag wordt omgezet, fouten opgelost, 18 tests toegevoegd, `AGENT-TAKEN.md` gemaakt.
- Agents: deze run geen agent aangepast.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld aan deze sessie).
- Nog nooit bekeken: freed-cloud.github.io, ict-portfolio, Factcheckbot (pull request #2 staat open sinds oktober en heeft conflicten met main), welkom-terug.

## 2026-12-23 (run 21:09)

- Project: Kliplab, zelfde branch en pull request (#63).
- Gevonden: na OBS koppelen met OBS open en de WebSocket-server uit, verdween de knop OBS koppelen en stond de stap op klaar, terwijl de Live-check OBS niet kon lezen. Kliplab zei daarna "klik opnieuw op OBS koppelen", maar die knop was nergens meer. Ook noemden meldingen knoppen die sinds 1.25.0 niet meer bestaan, zoals "YouTube instellen" als YouTube opnieuw moet inloggen.
- Veranderd: de knop blijft staan met de reden, OBS opnieuw koppelen staat in het menu Onderhoud, en de meldingen wijzen de juiste plek aan. Het draaiboek voor de TikTok-aanvraag is ook bijgewerkt. Een nieuwe test vergelijkt elke verwijzing met het venster.
- Agents: deze run geen agent aangepast.
- Kon niet: de mappen op de pc openen. Ze staan in de opdracht en de pc was bereikbaar, maar er waren geen mappen gekoppeld aan deze sessie. Geïnstalleerde versie en clips dus niet nagekeken.

## 2026-12-23 (run 23:09)

- Agent: Vacature-agent. **Voorstel, niet doorgevoerd.** update_trigger is geweigerd: een geplande run mag een andere geplande taak niet wijzigen zonder een bericht van Freddy zelf.
  - Gevonden: klaargezette sollicitaties van eerdere dagen verdwijnen uit beeld, want het overzicht noemt alleen nieuwe. Voorstel: een kopje "Wacht nog op jou", met erbij of de vacature nog open staat.
  - Gevonden: LinkedIn zette de zoekopdracht voor thuiswerk op 20 en 22 december zelf om naar Venlo. Voorstel: na het laden de plaats controleren en Nederland invullen.
  - Gevonden: het Indeed-filter Thuiswerken werkt beter dan de zoeklink alleen, maar staat niet in de opdracht. Voorstel: toevoegen.
  - Gevonden: Chrome was op 23 december niet verbonden en de agent ging meteen verder via het web. Voorstel: later in de run nog een keer proberen.
  - Ook voorgesteld: in het werkdocument zoeken op bedrijf en functie (nagekeken, dat werkt), en oude brieven controleren voor het versturen. Extra veiligheidsregel: geen assessment- of uploadlinks openen. Geen bestaande veiligheidsregel aangepast.
- De voorstellen voor Wekelijks streamplan, Socials en IT-scout Venlo staan nu in die opdrachten.
- Hersteld: in dit logboek stonden bij de run van 21 december 23:13 persoonlijke gegevens over sollicitaties, terwijl deze repo openbaar is. Die zijn weggehaald. In de oudere commits van deze branch staan ze nog.
- Afspraak voor volgende runs: geen gegevens over sollicitaties, mails of cv in dit logboek of in een pull request.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld aan deze sessie).

## 2026-12-24 (run 00:26, met de hand gestart)

- Project: Kliplab, zelfde branch en pull request (#63).
- De mappen op de pc waren na een vraag om toegang te openen (alleen lezen). Voor het eerst sinds 21 december echt nagekeken.
- Gevonden: de clips van 21 en 22 december zijn gemaakt met een Kliplab van voor 1.24.0, terwijl 1.25.0 op 22 december om 22:02 klaarstond. In die oude versie komen nieuwe clips achter alle oude in de wachtrij. De namen, teksten, hashtags en games van de 19 nagelezen clips zijn in orde; 6 ervan zijn Zwak.
- Gevonden: Kliplab keek alleen bij het openen naar een nieuwe versie en vroeg er na een keer Nee nooit meer naar.
- Veranderd: elke 6 uur kijken, de nieuwe versie bovenin en bij Controle van de wachtrij, en Nieuwe versie zoeken in het menu Onderhoud. Geen melding in beeld tijdens een stream.
- Agents: deze run geen agent aangepast.
- Kon niet: de instellingen in AppData bekijken (mag niet), dus welke versie er nu precies staat en of keuren op de telefoon aan staat is niet bevestigd. Geen opdrachtregel op de pc.

## 2026-12-24 (vraag van Freddy na de run van 00:26)

- Project: Kliplab, branch `claude/verbeter-20261224-01`. Freddy gaf toegang om de Kliplab-gegevens op de pc te lezen. Bestanden met inloggegevens zijn niet geopend.
- Correctie op de vorige run: de volgorde in de wachtrij was niet de hoofdoorzaak. De wachtrij was leeg, want alle 169 clips wachtten op goedkeuring. Sinds 21 december is er niets gepost.
- Veranderd: dat staat nu groot op Overzicht en in de meldingen; de clip-hulp meldt een nieuwe versie; overlappende clips gaan niet allebei online; Twitch-clips gaan niet meer verloren als Twitch zegt dat het te snel gaat.
- Niet gedaan: het vinkje op de pc veranderen (automatisch posten zet Freddy zelf aan of uit).

## 2026-12-24 (run 12:10)

- Project: freed-cloud.github.io (freddydenhaan.com), voor het eerst. Branch `claude/verbeter-20261224-12`, pull request 16 in die repo.
- Gevonden: sinds 20 december was de homepagina kapot door een vergeten aanhalingsteken. "Zo pak ik een probleem aan" stond onleesbaar in het Kliplab-blok. De handleiding ging nog over 1.23, en het privacybeleid noemde de verkeerde opslag (R2 in plaats van Workers KV).
- Veranderd: hersteld, teksten en schermafbeeldingen naar 1.25, en een controle die bij elke pull request en voor elke upload kapotte pagina's tegenhoudt. De bewaker controleert nu ook de Kliplab-pagina en de terugpagina voor Instagram.
- Kliplab: alleen de grootte van de download voor ondertitels verbeterd (1,6 GB in plaats van 0,5 GB).
- Agents: deze run geen agent aangepast.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld; niet nodig voor deze taak), en de live site zelf openen vanuit deze omgeving.
- Nog nooit bekeken: ict-portfolio, Factcheckbot (pull request 2 heeft conflicten met main), welkom-terug. Volgende beurt: Kliplab, daarna een agent.

## 2026-12-24 (run 13:09)

- Project: Kliplab, zelfde branch en pull request als de run van 12:10 (#67).
- Pc: de clipsmap was na een vraag om toegang te lezen. 41 clips van 20 tot en met 24 december bekeken.
- Gevonden: Kliplab 1.25.0 staat er nu op. 5 clips laten alleen het wachtrijscherm van een server zien en kregen toch score 93 tot 100, 3 clips vooral de landkaart (77 tot 100). Het menufilter kende die schermen niet, en Top-clips gaan juist als eerste online. Ook stond "motherfucking" voluit in de ondertitels van een Top-clip.
- Veranderd: wachtrij en landkaart worden herkend, ook bij clips die al klaarstaan (die worden Zwak, met de reden erbij). Scheldwoorden midden in een woord worden afgeplakt.
- Agents: deze run geen agent aangepast. Volgende beurt: een agent.
- Kon niet: git of Kliplab op de pc draaien (geen opdrachtregel).

## 2026-12-24 (run 15:09)

- Agent: IT-scout Venlo. **Voorstel, niet doorgevoerd.** Eerdere runs kregen steeds een weigering (een geplande run mag een andere taak niet wijzigen zonder bericht van Freddy), dus nu niet opnieuw geprobeerd. De nieuwe tekst staat in het bericht van deze run.
  - Gecontroleerd: de lijst opent goed en heeft 54 bedrijven. De run van 24 december voegde er 5 toe.
  - Gevonden: bij alle bedrijven staat dat het Google Bedrijfsprofiel niet is gecontroleerd, terwijl het vaak wel als kans wordt genoemd.
  - Gevonden: bedrijven waarvan niet zeker is of ze nog bestaan krijgen soms toch score 4.
  - Gevonden: de opdracht zegt nog "wissel elke dag", maar de taak draait een keer per week.
- Project: welkom-terug, voor het eerst. Branch `claude/verbeter-20261224-15` in die repo.
  - Gevonden: vaste wensen kwamen niet in de keuken aan, de bewaartermijn werkte alleen bij het opstarten, en pincodes waren onbeperkt te raden via een nieuw profiel.
  - Veranderd: opgelost, met 18 tests, en `AGENT-TAKEN.md` gemaakt.
- Kliplab: deze run niet aan de code gewerkt.
- Pc: bereikbaar, maar er waren geen mappen gekoppeld. Niet nodig voor deze run.
- Nog nooit bekeken: ict-portfolio en Factcheckbot (pull request 2 heeft conflicten met main). Volgende beurt: Kliplab.

## 2026-12-24 (run 17:09)

- Project: Kliplab, zelfde branch en pull request (#67).
- Gevonden: titels uit een halve zin. De oorzaak was groter dan een los voegwoord: de controle op slecht verstane zinnen werkte in de praktijk nooit, want `maak-staand.ps1` gaf de zekerheid per woord niet door (de tests gaven die wel mee). En na het wegknippen van stiltes zag de titelzoeker geen pauzes meer, waardoor zinnen aan elkaar konden plakken.
- Veranderd: alleen hele, goed verstane zinnen worden een titel. Anders komt er een titel die past bij het soort moment. De ondertitels en de video veranderen niet.
- Agents: deze run geen agent aangepast. Volgende beurt: een ander project (ict-portfolio of Factcheckbot, allebei nog nooit bekeken).
- Kon niet: de clips op de pc nakijken (de pc was bereikbaar, maar er waren geen mappen gekoppeld).

## 2026-12-24 (run 19:09)

- Project: Factcheckbot, voor het eerst. Branch `claude/verbeter-20261224-19` in die repo, met alles van pull request 2 erin.
- Gevonden: pull request 2 stond sinds oktober vast door conflicten. De bot las "Klopt helemaal niet" en "Klopt deels" als "Klopt", gaf ook zonder bronnen een oordeel, en de beloofde limiet per uur bestond niet.
- Veranderd: opgelost, met 31 extra tests, en `AGENT-TAKEN.md` gemaakt.
- Agents: deze run geen agent aangepast.
- Pc: bereikbaar, maar er waren geen mappen gekoppeld. Niet nodig voor deze run.
- Nog nooit bekeken: ict-portfolio. Volgende beurt: Kliplab, daarna een agent.

## 2026-12-24 (run 21:09)

- Project: Kliplab, zelfde branch en pull request (#67).
- Pc: de clipsmap was na een vraag om toegang te lezen (alleen lezen). De titels van alle 41 klaarstaande clips met een citaat bekeken.
- Gevonden: 10 van de 41 titels zijn niet af. Woorden met een streepje kregen een spatie ("knock -out", "Coastal B -shooting"), ook in de ondertitels, omdat `viraal.py` niet keek of Whisper een nieuw woord begon.
- Veranderd: woorden worden weer heel, alleen afgemaakte zinnen worden een titel, en de 10 klaarstaande titels worden een keer hersteld zodra deze versie draait. De oude titel blijft in `info.json` staan.
- Agents: deze run geen agent aangepast. Volgende beurt: een agent (Wekelijks streamplan of Socials), daarna Kliplab, daarna ict-portfolio (nog nooit bekeken).
- Kon niet: Kliplab of git op de pc draaien (geen opdrachtregel).

## 2026-12-24 (run 23:09)

- Project: ict-portfolio, voor het eerst. Branch `claude/verbeter-20261224-23` in die repo. Alle projecten zijn nu minstens een keer bekeken.
- Gevonden: het portfolio stond stil sinds 21 november. Kliplab ontbrak, en statussen en links waren verouderd.
- Veranderd: bijgewerkt met alleen feiten uit de repo's, en `AGENT-TAKEN.md` gemaakt met vragen aan Freddy.
- Agents: alle opdrachten gelezen, niets aangepast. De eerdere voorstellen voor Wekelijks streamplan en Socials staan erin. Aan Socials: weekrapport is nog steeds geen map gekoppeld, dus het dashboard wordt zondag niet bijgewerkt. Dat kan alleen Freddy instellen.
- Kliplab: niet aan de code gewerkt.
- Pc: bereikbaar, maar er waren geen mappen gekoppeld. Niet nodig voor deze run.
- Volgende beurt: Kliplab, daarna een agent (Wekelijks streamplan of Socials).

## 2026-12-25 (run 11:09)

- Project: Kliplab, branch `claude/verbeter-20261225-11`. Bouwt verder op pull request #67.
- Gevonden: veranderde de titel of tekst van een clip op de pc, dan bleef op de telefoon de oude staan. Je keurde dan iets anders dan er gepost wordt. Dat geldt ook voor de titels die #67 herstelt.
- Gevonden: na keuren uit en weer aan stonden goedgekeurde en afgekeurde clips op de telefoon weer bij Keuren.
- Veranderd: titel, tekst, game en score worden apart bijgewerkt, de open app laat ze meteen zien, en keuzes komen goed terug na uit en aan.
- Pc: de clipsmap was na een vraag om toegang te lezen (alleen lezen). De nieuwste clips zijn van 24 december, van vandaag staan er geen.
- Open pull requests nagekeken: #67 en #68 zitten helemaal in #69.
- Agents: deze run geen agent aangepast. Volgende beurt: een agent (Wekelijks streamplan of Socials).
- Kon niet: Kliplab of git op de pc draaien (geen opdrachtregel).

## 2026-12-25 (run 13:09)

- Agent: Wekelijks streamplan. **Voorstel, niet doorgevoerd.** Een geplande run mag een andere taak niet wijzigen zonder bericht van Freddy. Dat is eerder steeds geweigerd, dus niet opnieuw geprobeerd. De nieuwe tekst staat in het bericht van deze run.
  - Gevonden: de Affiliate-eisen zijn in 2026 verlaagd naar 25 volgers, 4 uur en 4 dagen, met gemiddeld 3 kijkers op 4 dagen. Subs en bits zijn er nu voor alle streamers; alleen voor uitbetaling is Affiliate nodig. Bron: Twitch-blog van 13 mei 2026.
  - Gevonden: de Twitch-hulppagina waar de opdracht naar verwijst laadt niet via WebFetch. De geprobeerde TwitchTracker-pagina ook niet.
  - Voorstel: de nieuwe eisen met bron in de opdracht, geen kijkcijfers schatten als een pagina niet opent, en rekening houden met feestdagen in die week.
- Project: privacytool, zelfde branch en pull request (1 in die repo).
  - Gevonden: gestopte en hernoemde bedrijven in de lijst, en een lange brief opende op Windows geen mail, zonder melding.
  - Veranderd: opgelost, 4 nieuwe tests (22 in totaal, allemaal geslaagd).
- Open pull requests van deze agent nagekeken: geen conflicten, en waar tests draaien zijn ze geslaagd.
- Pc: bereikbaar, maar er waren geen mappen gekoppeld. Niet nodig voor deze run.
- Volgende beurt: Kliplab, daarna een ander project (freed-cloud.github.io is het langst geleden).

## 2026-12-25 (run 20:55)

- Project: Kliplab, branch `claude/verbeter-20261225-20`. Alle open Kliplab-pull requests (#65, #67 tot en met #72) samengevoegd en samen getest; los waren ze groen, samen was dat nog niet nagekeken.
- Gevonden: #69 (privélijst) en #72 (melden dat er niets gepost is) misten elkaar. Hield de privélijst alles tegen, dan kwam er geen melding en stond er "Zet nieuwe clips klaar".
- Gevonden: afgekeurde clips gingen alsnog online zodra je Clips keuren op je telefoon uitzette. Dit zat al in de uitgebrachte versie.
- Veranderd: beide opgelost, met tests die op de oude code mislukken. De releasetekst van 1.26.0 noemt nu ook #70, #71 en #72. Geen versienummer verhoogd (1.26.0 komt uit #69).
- Pc: de clipsmap was na een vraag om toegang te lezen (alleen lezen). Er zijn geen clips van een stream van 25 december. Twee clips van 24 december zijn vandaag opnieuw gemaakt na een keuze bij het keuren (andere hook, minder effecten); dat werkt dus.
- Agents: opdrachten bekeken, niets aangepast. Volgende beurt: een ander project (freed-cloud.github.io is het langst geleden).
- Kon niet: Kliplab of git op de pc draaien (geen opdrachtregel).

## 2026-12-25 (run 21:09)

- Project: freed-cloud.github.io (freddydenhaan.com), zelfde branch en pull request (16 in die repo).
- Gevonden: de links "Uitleg" bij TikTok en Instagram in Kliplab gingen naar plekken in de handleiding die niet bestonden. Over een video die YouTube op privé zet stond er niets, terwijl Kliplab daarvoor naar de handleiding verwijst.
- Gevonden: YouTube heeft de regel over niet-gecontroleerde projecten op 2 november 2026 geschrapt (bron: Revision History van de YouTube Data API). De melding in Kliplab over een audit was dus verouderd.
- Veranderd: handleiding aangevuld, eigen 404-pagina, README, en de bewaker controleert ook de download van Kliplab. Pull request 16 en 17 gaan samen zonder conflict.
- Kliplab: alleen die ene melding aangepast, in pull request #73.
- Agents: deze run geen agent aangepast. Volgende beurt: Kliplab, daarna een agent (Socials is het langst geleden).
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld; niet nodig voor deze taak), en de live site zelf openen.

## 2026-12-25 (run 23:09)

- Project: Kliplab, zelfde branch en pull request (#73).
- Gevonden: #76 (langere clips) botste met #73 en #75 in `viraal.py`. Dat is de plek waar ook de privélijst en "eerst zelf nakijken" hun tekst vandaan halen. Koos je bij het samenvoegen de kant van #76, dan stonden die twee controles stil bij nieuwe clips.
- Veranderd: #75 en #76 zitten nu in #73, met een test die de langere clip en de controles samen nakijkt. De cijfers per lengte kennen nu ook 35 tot 45 en 45 tot 60 seconden (alles boven 35 viel op een hoop).
- Veranderd: README-plaatje "Zo ziet een Kliplab-clip eruit" (Filmisch beloofde "tot 45 seconden", maar die grens werd nergens gebruikt) en de releasetekst van 1.26.0.
- Nagerekend: buurclips overlappen door de extra ruimte hoogstens een paar seconden, dus ze houden elkaar niet tegen. Een voorvertoning van 60 seconden blijft onder de grens van 25 MB van de server.
- Agents: deze run geen agent aangepast. Volgende beurt: een agent (Socials is het langst geleden), daarna Kliplab.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld; niet nodig voor deze taak).

## 2026-12-26 (run 10:09)

- Project: Kliplab, zelfde branch en pull request (#73).
- Gevonden: na het samenvoegen van #77 (webcam-zoom en drie opmaken) hadden #73 en #75 weer conflicten met main. Samenvoegen vanaf de telefoon kon dus niet.
- Veranderd: main en de laatste stand van #75 zitten nu in #73. In `maak-staand.ps1` blijven de privelijst en de webcam-opmaak allebei staan. In `viraal.py` is de versie gehouden die een fout bij het uitschrijven opvangt. Een nieuwe test let op dat de gegevens van beide wijzigingen in `info.json` staan.
- Veranderd: releasetekst van 1.26.0, README, SECURITY.md en het plaatje van de clipopbouw noemen de webcam-zoom en de drie opmaken.
- Agents: opdrachten bekeken, niets aangepast. Het voorstel voor IT-scout Venlo van 24 december is nog niet overgenomen (de opdracht zegt nog "wissel elke dag", de taak draait een keer per week). Volgende beurt: een agent (Socials is het langst geleden).
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld).

## 2026-12-26 (run 11:09)

- Agent: Socials: weekrapport en groeitips. **Voorstel, niet doorgevoerd.** Een geplande run mag een andere taak niet wijzigen zonder bericht van Freddy. Dat is eerder steeds geweigerd, dus niet opnieuw geprobeerd. De nieuwe tekst staat in het bericht van deze run.
  - Gevonden: Chrome was om 11:15 niet verbonden. De agent slaat een platform dan over en probeert het niet opnieuw. Is dat zondag om 19:24 ook zo, dan staan er geen eigen cijfers in het rapport. Voorstel: later in de run nog een keer proberen, en in de eerste zin melden als cijfers ontbreken.
  - Gevonden: de kanaalpagina's op YouTube en TikTok openen met WebFetch geeft een toestemmingsvraag. In deze run stond die vraag ongeveer 5 minuten open zonder antwoord. Voorstel: WebFetch nooit voor kanaalpagina's gebruiken.
  - Gevonden: de agent zoekt elke week dezelfde advertentie-uitleg opnieuw uit. Voorstel: de gecontroleerde feiten met datum en bron in de opdracht, en alleen melden wat veranderd is.
  - Nog steeds zo: er is geen map aan deze taak gekoppeld, dus het dashboard wordt niet bijgewerkt. Dat kan alleen Freddy instellen.
  - Veiligheidsregels (niets posten, niets kopen, geen wachtwoorden) blijven ongewijzigd.
- Kliplab: niet aan de code gewerkt. Nagekeken dat #65, #67 tot en met #71, #75 en main helemaal in #73 zitten en dat #73 geen conflicten heeft.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld).
- Volgende beurt: Kliplab, daarna een ander project (welkom-terug, Factcheckbot en ict-portfolio zijn het langst geleden, alle drie 24 december).

## 2026-12-26 (run 14:03)

- Project: Kliplab, zelfde branch en pull request (#73). Geen nieuwe pull request: er staan er al 3 open van deze agent.
- Gevonden: Kliplab koos de "beste lengte" op het percentage dat bleef kijken. Een korte clip wordt vanzelf voor een groter deel bekeken, dus kort won altijd. Nu clips tot 60 seconden kunnen worden (#76) zou Kliplab ten onrechte adviseren om ze korter te maken.
- Veranderd: lengtes worden vergeleken op weergaven, per platform, pas bij 8 clips per lengte van 3 dagen of ouder en alleen als het verschil groter is dan toeval. Anders staat er dat er geen duidelijk verschil is. De cijfers tonen per lengte de gekeken seconden. 11 nieuwe tests.
- Veranderd: #78 (zoom bij het hele streambeeld) zit nu ook in #73, zonder conflicten.
- Gevonden, niet aangepast: bij hooktekst, zoom, clipstijl en opmaak speelt iets vergelijkbaars via de Instagram-cijfers. Dat stuurt het maken van clips, dus eerst nakijken met echte cijfers. Staat in `AGENT-TAKEN.md`.
- Agents: deze run geen agent aangepast.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel).
- Volgende beurt: een ander project (welkom-terug, Factcheckbot en ict-portfolio zijn het langst geleden, alle drie 24 december).

## 2026-12-26 (run 15:09)

- Project: welkom-terug, zelfde branch en pull request (1 in die repo).
- Gevonden: bij beschadigde opslag begon de app opnieuw en overschreef alles stil. Bij een volle opslag kreeg de gast toch "Bedankt". Een gerecht zonder prijs werd 0 euro. Twee open tabbladen (gast en keuken) overschreven elkaars bestellingen. Een langere bewaartermijn gold ook voor gasten die voor een kortere toestemming gaven.
- Veranderd: opgelost, met 13 nieuwe tests die op de vorige versie mislukken (31 in totaal, allemaal geslaagd).
- Kliplab: niet aan de code gewerkt.
- Agents: opdrachten bekeken, niets aangepast.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet nodig voor deze run.
- Volgende beurt: Kliplab, daarna een agent (IT-scout Venlo of Vacature-agent), daarna Factcheckbot of ict-portfolio.

## 2026-12-26 (run 17:09)

- Project: Kliplab, nieuwe branch `claude/verbeter-20261226-17` (#73 en de rest zijn samengevoegd, er stond niets meer open).
- Gevonden: drie fouten rond het keuren. Van een afgekeurde clip kwam toch een openbare Twitch-clip. De telefoon waarschuwde niet bij een uitspraak die je eerst zelf moet horen. En keurde je op de pc tijdens een ronde van de clip-hulp, dan ging het tijdstip verloren, waardoor de clip van een volle telefoon meteen verdween.
- Veranderd: alle drie opgelost, met nieuwe tests. Venster Twitch-clips, README en releasetekst van 1.26.0 bijgewerkt.
- Agents: opdrachten bekeken, niets aangepast.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet nagekeken op de echte pc, telefoon of Twitch.
- Volgende beurt: een agent (IT-scout Venlo of Vacature-agent), daarna Kliplab, daarna Factcheckbot of ict-portfolio.

## 2026-12-26 (run 19:09)

- Agent: Vacature-agent. **Voorstel, niet doorgevoerd.** Een geplande run mag een andere taak niet wijzigen zonder bericht van Freddy. Dat is eerder steeds geweigerd, dus niet opnieuw geprobeerd. De nieuwe tekst staat in het bericht van deze run (niet hier, want deze repo is openbaar).
  - Gevonden: klaargezet werk blijft liggen. De agent stelt per vacature steeds dezelfde vragen, en het overzicht noemt alleen wat nieuw is.
  - Voorstel: vaste vragen een keer stellen en het antwoord hergebruiken, en een kort kopje "Wacht nog op jou" in het overzicht.
  - Gevonden: Chrome was op 2 van de laatste 3 avonden niet verbonden, en de agent probeert het niet opnieuw. Voorstel: later in de run nog een keer proberen.
  - Veiligheidsregels blijven ongewijzigd.
- Project: Factcheckbot, zelfde branch en pull request (3 in die repo).
  - Gevonden: onder "Bronnen" stonden soms zoekresultaten waar de uitleg niet naar verwees. En ging het versturen een keer mis, dan kreeg de gebruiker niets.
  - Veranderd: allebei opgelost, met 10 nieuwe tests (157 in totaal, allemaal geslaagd). De tests draaien nu ook op GitHub.
- Kliplab: niet aan de code gewerkt.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet nodig voor deze run.
- Volgende beurt: Kliplab, daarna ict-portfolio (24 december), daarna een agent (IT-scout Venlo is het langst geleden).

## 2026-12-26 (run 21:09)

- Project: Kliplab, nieuwe branch `claude/verbeter-20261226-21` (er stond niets open).
- Gevonden: viel het internet weg tijdens het posten, dan kon een clip dubbel op YouTube of Instagram komen. En elke storing telde als fout van de clip: na 3 keer verdween een goede clip voorgoed uit de wachtrij.
- Veranderd: Kliplab vraagt eerst na wat er al binnen is of online staat, en een storing telt niet meer als fout van de clip. Nieuwe tests met een nep-server die de verbinding laat vallen.
- Agents: opdrachten bekeken, niets aangepast.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet getest met de echte YouTube en Instagram.
- Volgende beurt: ict-portfolio (24 december), daarna Kliplab, daarna een agent (IT-scout Venlo is het langst geleden).

## 2026-12-26 (run 23:09)

- Project: ict-portfolio, zelfde branch en pull request (1 in die repo).
- Gevonden: de pagina over de Factcheckbot ging nog uit van de oude pull request, er was geen korte route voor een werkgever, en de README beloofde elke week een update.
- Veranderd: alle drie opgelost, tijdlijn aangevuld. Bestanden en git-geschiedenis doorzocht op geheimen en contactgegevens: niets gevonden. De repo staat nog op prive.
- Kliplab: alleen `SECURITY.md`. Daar stond dat voorvertoningen op de server blijven als je keuren uitzet. De code haalt ze weg (sinds 22 december) en de README zegt dat ook.
- Agents: opdrachten deels bekeken, niets aangepast.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet nodig voor deze run.
- Volgende beurt: Kliplab, daarna een agent (IT-scout Venlo is het langst geleden), daarna privacytool.

## 2026-12-27 (run 10:55)

- Project: Kliplab, zelfde branch en pull request (#80).
- Gevonden: twee manieren waarop een clip nog dubbel online kon komen. TikTok: viel het antwoord weg of sloot je het venster, dan stond de clip op mislukt of werd hij vergeten, terwijl TikTok hem gewoon plaatste. YouTube: na een lange storing of een pc die uitvalt wist Kliplab niet meer dat er al een upload liep.
- Veranderd: Kliplab onthoudt een lopende YouTube-upload en een onbevestigde TikTok-post, en kijkt die eerst na. Nieuwe tests met de nep-server.
- Agents: opdrachten deels bekeken, niets aangepast.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet getest met de echte YouTube en TikTok.
- Volgende beurt: een agent (IT-scout Venlo is het langst geleden), daarna Kliplab, daarna privacytool.

## 2026-12-27 (run 11:09)

- Agent: IT-scout Venlo. **Voorstel, niet doorgevoerd.** Een geplande run mag een andere taak niet wijzigen zonder bericht van Freddy. Dat is eerder steeds geweigerd, dus niet opnieuw geprobeerd. De nieuwe tekst staat in het bericht van deze run.
  - Gecontroleerd: de lijst opent goed en heeft 59 bedrijven. De runs van 24 en 26 december voegden er elk 5 toe.
  - Gevonden: alle 59 staan nog op Nieuw. De agent vult aan, maar helpt niet kiezen. Voorstel: in elke melding de 3 beste kansen uit de hele lijst.
  - Gevonden: bij bijna alle bedrijven staat dat het Google Bedrijfsprofiel niet is gecontroleerd, terwijl het vaak wel als kans wordt genoemd. En een bedrijf waarvan niet zeker is of het nog bestaat kreeg weer score 4.
  - Gevonden: de opdracht zegt nog "wissel elke dag", maar de taak draait een keer per week.
  - Veiligheidsregels (geen contact, niets versturen, bestaande rijen niet wijzigen) blijven ongewijzigd.
- Project: privacytool, zelfde branch en pull request (1 in die repo).
  - Gevonden: opnieuw verzoeken maken zette verstuurde brieven terug, waardoor een bedrijf twee keer een verzoek kon krijgen. Een brief en mailadres van het vorige bedrijf bleven staan. Wissen ging met een klik.
  - Veranderd: opgelost, met 9 nieuwe tests die op de vorige versie mislukken (31 in totaal, allemaal geslaagd).
- Kliplab: niet aan de code gewerkt.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet nodig voor deze run.
- Volgende beurt: Kliplab, daarna freed-cloud.github.io (25 december), daarna een agent (Wekelijks streamplan is het langst geleden).

## 2026-12-27 (run 13:09)

- Project: Kliplab, zelfde branch en pull request (#80).
- Gevonden: de laatste bekende manier waarop een clip dubbel online kon komen. Viel de pc of het internet uit tijdens het plaatsen op Instagram, dan plaatste Kliplab de Reel bij de herkansing nog een keer. Ook kon het nummer van een andere Reel met dezelfde tekst bij de clip komen te staan.
- Veranderd: Kliplab onthoudt de lopende Instagram-post en kijkt die eerst na. Bij het zoeken van de Reel telt het tijdstip mee. Nieuwe tests met de nep-server.
- `SECURITY.md`: de zin over keuren uitzetten is hier teruggezet, want #81 verbetert dezelfde zin. Zo botsen #80 en #81 niet.
- Agents: opdrachten deels bekeken, niets aangepast.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet getest met het echte Instagram.
- Volgende beurt: freed-cloud.github.io (25 december), daarna Kliplab, daarna een agent (Wekelijks streamplan is het langst geleden).

## 2026-12-27 (run 15:09)

- Project: freed-cloud.github.io, nieuwe branch `claude/verbeter-20261227-15`.
- Gevonden: Kliplab 1.26.0 kwam vanmiddag uit, de site ging nog over 1.25. In het privacybeleid ontbraken de privélijst, het kijken naar de webcam, de reacties van kijkers en het weghalen van clips als je keuren uitzet. De bewaker meldde sinds 25 december drie keer "site niet bereikbaar", terwijl de site het om 15:15 gewoon deed vanaf de pc.
- Veranderd: Kliplab-pagina, handleiding, privacybeleid (versie 10) en 12 afbeeldingen. De bewaker probeert het nu 8 minuten in plaats van 1 en zegt waarom het niet lukt.
- Project: Kliplab, zelfde branch en pull request (#80). De releasetekst stond onder 1.26.0, maar die versie is uitgebracht zonder #80. Plaatje "Zo werkt Kliplab" noemt de drie opmaken. De releasetekst zegt nu dat de uitgeschreven tekst wel naar Claude gaat als je een sleutel invult.
- Agents: opdrachten bekeken, niets aangepast.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel).
- Volgende beurt: een agent (Wekelijks streamplan is het langst geleden), daarna Kliplab, daarna Welkom Terug of Factcheckbot (26 december).

## 2026-12-27 (run 17:09)

- Agent: Wekelijks streamplan. **Voorstel, niet doorgevoerd.** Een geplande run mag een andere taak niet wijzigen zonder bericht van Freddy. Dat is eerder steeds geweigerd, dus niet opnieuw geprobeerd. De nieuwe tekst staat in het bericht van deze run en vervangt het voorstel van 25 december.
  - Gevonden: een TwitchTracker-pagina uit de zoekresultaten was een kopie van mei 2025, en die van Streams Charts ging over oktober 2025. Voorstel: kijkcijfers ouder dan 2 weken niet gebruiken, en dat zeggen.
  - Nagekeken op de Twitch-blog van 13 mei 2026: Affiliate vraagt 25 volgers, 4 uur, 4 dagen en minstens 3 kijkers gemiddeld op 4 dagen. Subs en bits zijn er voor alle streamers, uitbetaling pas met Affiliate.
  - Ook in het voorstel: feestdagen in het weekplan, en de achtergrond van het kanaal bijwerken.
  - Veiligheidsregels (niets posten, versturen of kopen) blijven ongewijzigd.
- Project: Kliplab, nieuwe branch `claude/verbeter-20261227-17`, verder op pull request #82 (daar zitten #80 en #81 al in).
  - Gevonden bij het nalopen van #82: een clip kon voorgoed afgekeurd worden terwijl Instagram alleen nog geen cijfers had, of terwijl er een ander account gekoppeld was.
  - Veranderd: opgelost, met nieuwe tests die op de vorige versie mislukken.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet getest met het echte Instagram.
- Volgende beurt: een ander project (Welkom Terug of Factcheckbot, allebei 26 december), daarna Kliplab, daarna een agent (Vacature-agent of Socials).

## 2026-12-27 (run 19:09)

- Project: Welkom Terug, zelfde branch en pull request (1 in die repo).
  - Gevonden: menuwijzigingen gingen stil verloren als er in een ander tabblad een bestelling binnenkwam. De naam en wensen van een verlopen profiel bleven staan in een bestelling die nooit was afgehandeld. Een gerecht dat op raakte verdween zonder uitleg uit de bestelling, en een oude opmerking ging mee met de volgende.
  - Veranderd: alle vier opgelost, met 7 nieuwe tests die op de vorige versie mislukken (38 in totaal, allemaal geslaagd). De tests draaien nu ook op GitHub.
- Kliplab: niet aan de code gewerkt. #80, #81 en #82 zijn vanavond samengevoegd, #83 staat nog open.
- Agents: opdrachten deels bekeken, niets aangepast.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet nodig voor deze run.
- Volgende beurt: Kliplab, daarna een agent (Vacature-agent of Socials), daarna Factcheckbot (26 december).

## 2026-12-27 (run 21:09)

- Project: Kliplab, zelfde branch en pull request (#83). Kliplab 1.28.0 is om 20:25 uitgebracht, zonder #83.
- Gevonden: stonden er twee clips van hetzelfde moment klaar en haalde de ene de test op Instagram niet, dan ging de andere alsnog online. Hetzelfde moment stond dan twee keer op Instagram.
- Veranderd: een clip die op Instagram staat houdt het moment bezet, met de reden bij Overgeslagen. Kliplab begrijpt bij het keuren ook "slowmo weg", "eerste 5 seconden eraf", "laatste stuk mag weg" en "snellere start". Nieuwe tests, releasetekst aangevuld.
- Agents: opdrachten deels bekeken, niets aangepast.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet getest met het echte Instagram.
- Volgende beurt: een agent (Vacature-agent of Socials), daarna Kliplab, daarna Factcheckbot (26 december).

## 2026-12-28 (run 11:10)

- Project: Kliplab, branch `claude/verbeter-20261228-11-clips`. Tegelijk draaide er nog een run, die maakte #84.
- De mappen op de pc waren weer niet vanzelf gekoppeld, maar zijn op verzoek gekoppeld (alleen lezen). Bekeken: 34 klaarstaande clips van 25 tot en met 27 december, van de meeste ook de ondertitels.
- Gevonden: een clip met label Goed die niet online mag door wat er in de ondertitels staat (meteen gemeld aan Freddy), 3 clips van alleen het pauze- of startscherm (een met score 100), en de pc draait nog 1.25.0.
- Veranderd: klaarstaande clips worden alsnog gecontroleerd op uitspraken, discriminerende scheldwoorden worden afgeplakt, en het pauzescherm telt als menu. Nieuwe tests.
- Agents: deze run geen agent aangepast.
- Kon niet: git of Kliplab draaien op de pc (geen opdrachtregel). Het beluisteren zelf is getest zonder spraakmodel.

## 2026-12-28 (run 17:09)

- Agent: Vacature-agent. **Voorstel, niet doorgevoerd.** Een geplande run mag een andere taak niet wijzigen zonder bericht van Freddy. Dat is eerder steeds geweigerd, dus niet opnieuw geprobeerd. De nieuwe tekst staat in het bericht van deze run (niet hier, want deze repo is openbaar) en vervangt het voorstel van 26 december.
  - Gevonden: dezelfde vragen komen bij bijna elke vacature terug en klaargezet werk blijft liggen. Een waarschuwing in de opdracht klopt niet meer. Twee zoekstappen leveren al weken niets op of zoeken op de verkeerde plek.
  - Veiligheidsregels blijven ongewijzigd.
- Project: Kliplab, zelfde branch en pull request (#85).
  - Gevonden: lukte het beluisteren van een klaarstaande clip 3 keer niet, dan ging hij zonder controle online en zei Kliplab niets.
  - Veranderd: Controle van de wachtrij noemt die clips. Met tests.
  - #84, #85 en #86 opnieuw samengevoegd in een proefkopie, nu met 1.29.0 erbij: geen conflicten.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel).
- Volgende beurt: Kliplab, daarna privacytool of freed-cloud.github.io (27 december), daarna een agent (IT-scout Venlo is het langst geleden).

## 2026-12-27 (run 23:09)

- Agent: Socials: weekrapport en groeitips. **Voorstel, niet doorgevoerd.** Een geplande run mag een andere taak niet wijzigen zonder bericht van Freddy. Dat is eerder steeds geweigerd, dus niet opnieuw geprobeerd. De nieuwe tekst staat in het bericht van deze run en vervangt het voorstel van 26 december.
  - Gevonden: de run van vanavond (19:24) duurde maar 4 minuten en staat als geslaagd. Wat hij heeft gedaan is vanuit hier niet te zien.
  - Nog steeds zo: er is geen map aan die taak gekoppeld, dus het dashboard kan niet bijgewerkt worden. Dat kan alleen Freddy instellen.
  - Voorstel: Chrome later in de run nog een keer proberen, ontbrekende cijfers in de eerste zin melden, en WebFetch niet gebruiken voor kanaalpagina's.
  - Veiligheidsregels (niets posten, niets kopen, geen wachtwoorden) blijven ongewijzigd.
- Project: Factcheckbot, zelfde branch en pull request (3 in die repo).
  - Gevonden: Perplexity heeft een veld hernoemd (`preset` is nu `effort`). Een spatie achter een geheim liet alles stil mislukken. Een half antwoord kon verstuurd worden. Berichten in het Arabisch of Oekraïens werden als groet gezien. Een link uit het bericht kon als eigen bewijs onder "Bronnen" komen.
  - Veranderd: alle vijf opgelost, met 15 nieuwe tests (172 in totaal, allemaal geslaagd). Ook lokaal gedraaid in de omgeving van Cloudflare, met nepsleutels.
- Kliplab: niet aan de code gewerkt. #83 staat nog open en zit niet in 1.28.0.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet nodig voor deze run. De Factcheckbot is niet getest met een echte sleutel of een echt WhatsApp-bericht.
- Volgende beurt: Kliplab, daarna ict-portfolio (26 december), daarna een agent (Vacature-agent is het langst geleden).

## 2026-12-28 (run 11:06)

- Project: Kliplab, nieuwe branch `claude/verbeter-20261228-11`. #83 is vanochtend samengevoegd.
- Gevonden en nagespeeld: een kapotte clip stopte het maken van alle clips voorgoed, alleen zichtbaar in het logboek. Een opname waarbij iets mislukte werd pas na een herstart opnieuw geprobeerd.
- Veranderd: de rest gaat door, Kliplab probeert het vanzelf opnieuw, en de reden staat op Overzicht, bij Controle van de wachtrij en een keer op de telefoon. Met nieuwe tests.
- Agents: niets aangepast.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Dus niet nagekeken of dit op de pc van Freddy nu speelt.
- Volgende beurt: ict-portfolio (26 december), daarna Kliplab, daarna een agent (Vacature-agent is het langst geleden).

## 2026-12-28 (run 13:09)

- Project: ict-portfolio, zelfde branch en pull request (1 in die repo). De pagina over Kliplab ging nog over 1.25.0 en is gelijkgetrokken met 1.28.0. Aantal tests van de Factcheckbot, tijdlijn en contactregel bijgewerkt.
- Kliplab: geen code veranderd. #84, #85 en #86 los getest waren goed, maar nog niet samen. Nu samengevoegd in een proefkopie: geen conflicten, en alle tests slagen (PowerShell 7 op Linux, server en Python).
- Agents: niets aangepast. De eerdere voorstellen wachten nog op Freddy.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel) en de live websites openen (toestemming nodig).
- Volgende beurt: Kliplab, daarna een agent (Vacature-agent is het langst geleden), daarna privacytool of freed-cloud.github.io (27 december).

## 2026-12-28 (run 15:22)

- Project: Kliplab, zelfde branch en pull request (#84). Er staan al 3 pull requests open, dus geen nieuwe.
- #84 botste met main sinds #87 (verhaal op Instagram) erin zit. Opgelost: main zit nu in de branch.
- Gevonden bij het nalopen van #87 (1.29.0, nog niet uitgebracht): het verhaal kon twee keer online komen als de clip-hulp tijdens het plaatsen opnieuw startte. Gaf Instagram geen antwoord, dan kreeg je de vraag het zelf te delen terwijl het er al stond. Een foto die niet te lezen is werd elke keer opnieuw gekozen. Mislukte er iets, dan stond dat alleen in het logboek.
- Veranderd: alle vier opgelost. De reden staat nu op Overzicht en een keer op de telefoon. Nieuwe tests, waarvan er 11 mislukken op de vorige versie.
- Agents: niets aangepast. De eerdere voorstellen wachten nog op Freddy.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet getest met het echte Instagram.
- Volgende beurt: een agent (Vacature-agent is het langst geleden), daarna Kliplab, daarna privacytool of freed-cloud.github.io (27 december).

## 2026-12-28 (run 19:09)

- Project: Kliplab, zelfde branch en pull request (#84). Er staan nog 3 pull requests open, dus geen nieuwe.
- #84 botste weer met main sinds #88 (1.30.0, beste clips naar TikTok). Opgelost: main zit in de branch.
- Gevonden bij het nalopen van #88:
  - Mist Kliplab toestemming voor de weergaven van je Reels, dan stond dat alleen in het logboek. "Eerst testen op Instagram" en de TikTok-kaart werken daar niet goed zonder.
  - Een clip die in de TikTok-inbox bleef liggen verdween voorgoed uit de lijst.
  - "Er staan al 5 video's in je inbox" kon een uur blijven staan nadat je ze had afgemaakt.
  - Wisselde je van kanaal tijdens het versturen, dan werd de clip bij het verkeerde kanaal afgevinkt.
- Veranderd: alle vier opgelost, met nieuwe tests.
- Agents: opdrachten bekeken, niets aangepast. De eerdere voorstellen wachten nog op Freddy.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet getest met het echte TikTok of Instagram.
- Volgende beurt: privacytool of freed-cloud.github.io (27 december), daarna Kliplab, daarna een agent (IT-scout Venlo is het langst geleden).

## 2026-12-28 (run 21:09)

- Project: privacytool (Vergeet Mij), zelfde branch en pull request (1 in die repo).
  - Gevonden: een telefoonnummer als 0612345678 werd bij Bing, DuckDuckGo en de personenzoekers niet gezocht (alleen de +31-vorm), en een buitenlands nummer werd "undefined". Een meisjesnaam met tussenvoegsel werd zonder voornaam gezocht. De termijn stond te vroeg op verlopen als hij in het weekend eindigt of verlengd is. Een verzoek kon dubbel in het overzicht komen.
  - Veranderd: alle vier opgelost, met 7 nieuwe tests die op de vorige versie mislukken (38 in totaal, allemaal geslaagd). De tests draaien nu ook op GitHub.
- Kliplab: niet aan de code gewerkt. Nagekeken of de open pull requests samengaan: #84 botst met #89 en met #90, en #89 botst met #90. #89 en #90 heten allebei 1.31.0.
- Agents: opdrachten bekeken, niets aangepast. De eerdere voorstellen wachten nog op Freddy.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet nodig voor deze run.
- Volgende beurt: Kliplab, daarna een agent (IT-scout Venlo is het langst geleden), daarna freed-cloud.github.io (27 december).

## 2026-12-28 (run 23:09)

- Project: Kliplab, zelfde branch en pull request (#84). Er staan nog 3 pull requests open, dus geen nieuwe.
- #84 botste weer met main sinds #90 en #93 (1.31.0 en 1.35.0). Opgelost: main zit in de branch.
- Gevonden bij het nalopen van 1.31.0: vanzelf bijwerken wacht zolang het Kliplab-venster of OBS open staat. Staan die altijd open, dan kwam er nooit een nieuwe versie en stond dat alleen in het logboek. Begon je te streamen tijdens het downloaden, dan duurde het 6 uur tot de volgende poging.
- Veranderd: na een dag wachten staat de reden op Overzicht en een keer op de telefoon. Na uitstel tijdens het downloaden probeert Kliplab het elke 10 minuten opnieuw. Met 6 nieuwe tests.
- Op de pc gelezen (alleen de map met clips, op verzoek gekoppeld): de clips van 27 december zijn op 28 december om 11:00 nog gemaakt met 1.25.0. In moment 02 staat de webcam half in beeld.
- Nagekeken of de open pull requests samengaan: #85 en #86 gaan samen met main en met #84. #91 gaat samen met main, maar botst in `maak-staand.ps1` met #84. #89 (1.32.0) en #92 (1.34.0) botsen met main, en hun versienummer is lager dan 1.35.0.
- Agents: opdrachten deels bekeken, niets aangepast. De eerdere voorstellen wachten nog op Freddy.
- Kon niet: git of Kliplab draaien op de pc (geen opdrachtregel).
- Volgende beurt: een agent (IT-scout Venlo is het langst geleden), daarna Kliplab, daarna freed-cloud.github.io (27 december).

## 2026-12-29 (run 12:03)

- Project: freed-cloud.github.io, zelfde branch en pull request (21 in die repo).
  - Gevonden: de site ging nog over Kliplab 1.26, terwijl 1.30.0 uit is. Het privacybeleid zei dat Kliplab niets over volgers leest. Sinds 1.28.0 leest Kliplab het aantal volgers op Instagram, en soms de lijst van de laatste posts.
  - Veranderd: Kliplab-pagina, handleiding, privacybeleid (versie 11, Nederlands en Engels) en 13 afbeeldingen. De beelden zijn gemaakt met precies de code van 1.30.0, via een tijdelijke branch in stream-tools.
- Kliplab: #84 botste weer met main sinds #91 en #94 (1.33.0 en 1.35.1). Opgelost: main zit in de branch. Verder geen code veranderd.
- Agents: opdrachten bekeken, niets aangepast. De eerdere voorstellen wachten nog op Freddy.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel).
- Volgende beurt: Kliplab, daarna een agent (IT-scout Venlo is het langst geleden), daarna welkom-terug (27 december).

## 2026-12-29 (run 13:09)

- Project: Kliplab, zelfde branch en pull request (#84). Er staan al 3 pull requests open, dus geen nieuwe.
- Gevonden en nagespeeld: lukte Hook wisselen, Effecten minder of Opnieuw maken niet, dan stond de reden alleen in het logboek. Ging het wisselen op het laatste moment mis, dan was de oude versie al weg en verdween de clip uit de wachtrij. Was de server even niet bereikbaar, dan bleef de clip op de telefoon in de maak staan.
- Veranderd: de reden staat bij de clip in Kliplab en op de telefoon, Kliplab probeert het 3 keer, en de oude versie komt terug met eigen titel en tekst. Met nieuwe tests.
- Agents: opdrachten bekeken, niets aangepast. De eerdere voorstellen wachten nog op Freddy.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel).
- Nagekeken: #96 botst met #84 (`kliplab.yml` en `RELEASE.md`). #89 en #92 botsen met main.
- Volgende beurt: een agent (IT-scout Venlo is het langst geleden), daarna Kliplab, daarna welkom-terug (27 december).

## 2026-12-29 (run 15:09)

- Project: Kliplab, nieuwe branch `claude/verbeter-20261229-15` (#84 is vandaag samengevoegd).
- Gevonden: kwam de clip-hulp tussen een uur en 5 minuten voor de start niet aan het verhaal toe (pc uit, slaapstand, of te lang bezig met clips), dan kwam er geen verhaal en stond dat nergens. Ontbrak ffmpeg of was de starttijd niet te lezen, dan stond dat elke minuut in het logboek en niet in Kliplab.
- Veranderd: beide staan nu op Overzicht en gaan een keer naar de telefoon. Zette je het verhaal pas na het tijdvak aan, dan komt er geen melding. Met nieuwe tests.
- Main was op 28 december om 23:55 rood door een test die vlak voor middernacht mislukt (5 minuten later was het al de volgende dag). Kliplab zelf was niet stuk. De test is hersteld.
- Agent: IT-scout Venlo was aan de beurt, niets aangepast. Hij heeft sinds het voorstel van 27 december niet gedraaid (volgende run: zaterdag 2 januari), dus er is niets nieuws. Alle eerdere voorstellen wachten nog op Freddy.
- Kon niet: PowerShell ophalen in de cloud (geen toegang), dus alleen getest via de GitHub-tests. De mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel).
- Volgende beurt: welkom-terug (27 december), daarna Kliplab, daarna een agent.

## 2026-12-29 (run 17:09)

- Project: welkom-terug, zelfde branch en pull request (1 in die repo).
  - Gevonden en nagespeeld: kwam de tablet uit slaapstand, dan stond de vorige gast (of het beheer) nog open. Een openstaande vraag "Weet je zeker" hield de automatische uitlog tegen. Mijn gegevens zei "alles", maar toonde alleen het aantal bestellingen. Een verkeerde tik op Afgehandeld was niet terug te draaien.
  - Veranderd: alle vier opgelost, teksten beter leesbaar, 3 schermafbeeldingen vernieuwd. 8 nieuwe tests, 46 in totaal, allemaal geslaagd.
- Kliplab: geen code veranderd. Dit logboek staat in #99; die gaat nog samen met main (1.35.2).
- Agents: niets aangepast. De eerdere voorstellen wachten nog op Freddy.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel).
- Volgende beurt: Kliplab, daarna een agent, daarna factcheckbot (27 december).

## 2026-12-29 (run 19:09)

- Project: Kliplab, zelfde branch en pull request (#99). Main (1.35.2) zit nu in de branch, zonder conflicten.
- Gevonden bij het nalopen van #98 (lange clips op Instagram):
  - Zegt Instagram pas na het uploaden dat verwerken niet lukte (status ERROR), dan stuurde Kliplab de kleinere versie niet.
  - Een clip die na 3 pogingen of 3 dagen niet op Instagram kwam, stond nergens in Kliplab. Na 3 pogingen kreeg je alleen een melding op je telefoon, na 3 dagen helemaal niets.
- Veranderd: ook bij status ERROR volgt nu de kleinere versie. Controle van de wachtrij noemt de clips die niet op Instagram kwamen, met de reden, tot 2 weken terug. Kliplab post ze niet uit zichzelf alsnog. Met nieuwe tests.
- Agents: niets aangepast. De eerdere voorstellen wachten nog op Freddy.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet getest met het echte Instagram.
- Volgende beurt: een agent, daarna Kliplab, daarna factcheckbot (27 december).
- Nagekeken: #96 en #97 botsen met main (onder meer `Stream-app.ps1` en het versienummer). #85 gaat samen met deze branch.

## 2026-12-29 (run 21:09)

- Project: Factcheckbot, zelfde branch en pull request (3 in die repo).
  - Gevonden en nagespeeld: had Perplexity even een storing, dan kreeg de gebruiker meteen een excuusbericht. Van een bericht boven de 2000 tekens werd alleen het eerste deel gecheckt, zonder dat te zeggen. Zette de AI zelf een bronnenlijst onder de uitleg, dan telden die bronnen ook als bewijs. Bij een link tussen haakjes bleef er "(zie" staan.
  - Veranderd: alle vier opgelost, README bijgewerkt. 20 nieuwe tests, 192 in totaal, allemaal geslaagd.
- Kliplab: geen code veranderd. Nagekeken of de open pull requests samengaan met main (1.35.2): #85, #86, #95 en #99 wel, #89, #92, #96 en #97 botsen.
- Agents: opdrachten bekeken, niets aangepast. De eerdere voorstellen wachten nog op Freddy.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). De Factcheckbot is niet getest met een echte sleutel of een echt WhatsApp-bericht.
- Volgende beurt: Kliplab, daarna een agent, daarna ict-portfolio of privacytool (28 december).

## 2026-12-30 (run 09:09)

- Project: Kliplab, nieuwe branch `claude/verbeter-20261230-09`, los van #102.
- Op de pc gelezen (alleen de map met clips, op verzoek gekoppeld): titels van 24 tot en met 29 december.
- Gevonden: 54 van de 70 clips hebben een losse zin uit het gesprek als titel. Van de 53 die zijn bekeken zeggen er 30 een onbekende kijker niets. Hoofdletters stonden vaak op het verkeerde woord, en een titel die al gebruikt was kreeg "(deel 4)".
- Veranderd: een vlakke zin wordt geen titel meer, hoofdletters op het woord waar het om gaat, geen "(deel 4)", en 20 nieuwe titels in de lijst. Geldt voor nieuwe clips.
- Agents: opdrachten bekeken, niets aangepast. De eerdere voorstellen wachten nog op Freddy.
- Kon niet: git of Kliplab draaien op de pc (geen opdrachtregel).
- Volgende beurt: een agent, daarna Kliplab, daarna ict-portfolio of privacytool (28 december).

## 2026-12-29 (run 23:09)

- Project: Kliplab, branch `claude/verbeter-20261228-11-clips` en pull request #85 (main 1.35.2 zit er nu in).
- De mappen op de pc waren weer niet vanzelf gekoppeld, maar zijn op verzoek gekoppeld (alleen lezen). Bekeken: de 10 clips van vanavond, en 74 clips gemeten op beweging.
- Gevonden: moment 03 van 29 december toont alleen het kerstscherm "Starting soon", met score 100 en label Top. De tekstlezer mist de sierletters, dus #85 zou hem ook doorlaten. In 4 van de 10 clips staat de webcam half in beeld, want de pc draait nog 1.30.0.
- Veranderd: bij nieuwe clips kijkt Kliplab ook of het beeld stilstaat terwijl er niemand te zien is. Zo'n clip wordt Zwak, met de reden erbij. Klaarstaande clips worden hier niet op nagekeken: dat gaf te veel kans op een vergissing.
- Nagekeken: 1.35.2 vindt het nieuwe roze webcamkader wel.
- Agents: niets aangepast. De eerdere voorstellen wachten nog op Freddy.
- Kon niet: git of Kliplab draaien op de pc (geen opdrachtregel). Het pauzescherm is getest met tesseract, niet met de tekstlezer van Windows.
- Volgende beurt: een agent, daarna Kliplab, daarna ict-portfolio of privacytool (28 december).

## 2026-12-30 (na antwoord van Freddy)

- Project: Kliplab, nieuwe branch `claude/verbeter-20261230-00`. #85 en #99 zijn samengevoegd.
- Gevraagd door Freddy: staat het spel bijna stil en zijn jullie te zien, dan de webcam groot in beeld. Gedaan voor nieuwe clips.
- Gevonden bij het testen: de startscherm-controle uit #85 zei "niemand te zien" bij iemand die bijna stilzit. Zo'n clip zou ten onrechte Zwak worden. Hersteld, en Kliplab vindt de webcam nu ook als je stilzit.
- Agents: niets aangepast.

## 2026-12-30 (run 11:09)

- Project: Kliplab, branch `claude/verbeter-20261230-11`, bovenop #105 (1.38.0). Volgens de beurt was een agent aan de beurt, maar #105 staat klaar om samen te voegen en was nog niet nagelopen.
- Gevonden: de enige manier om de chat-hook uit te zetten ging verloren zodra Kliplab zijn instellingen bewaarde. Chatberichten bleven langer dan 30 dagen staan als je niet meer live ging. README, SECURITY.md en het privacyplaatje klopten niet meer met 1.38.0.
- Veranderd: alle drie opgelost, met een vinkje bij Viraal > Clip-recept en nieuwe tests die op #105 mislukken.
- De tests van #105 waren rood (5 fouten bij TikTok kiezen op je telefoon). Kliplab was niet stuk: twee tests uit #84 en #89 zaten elkaar in de weg. In #105 zelf intussen hersteld, dat zit ook in deze branch.
- Agents: opdrachten bekeken, niets aangepast.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet getest met een echte Twitch-chat.
- PowerShell 7 was deze keer wel op te halen in de cloud.
- Volgende beurt: een agent, daarna Kliplab, daarna ict-portfolio of privacytool (28 december).

## 2026-12-30 (run 13:09)

- Project: freed-cloud.github.io, zelfde branch en pull request (21 in die repo). ict-portfolio en privacytool waren langer geleden, maar het privacybeleid moet kloppen voordat 1.38.0 uitkomt.
- Gevonden: het privacybeleid noemde de toestemming `yt-analytics.readonly` niet, terwijl Kliplab die al in 1.30.0 vraagt. Ook SECURITY.md miste hem. Over het meelezen met de chat in 1.38.0 stond niets. De site ging nog over 1.30.0, terwijl 1.35.2 uit is.
- Veranderd: privacybeleid versie 12 (Nederlands en Engels), Kliplab-pagina, handleiding en 12 schermafbeeldingen bij 1.35.2. Hier alleen SECURITY.md en dit logboek.
- Agents: opdrachten bekeken, niets aangepast. De eerdere voorstellen wachten nog op Freddy.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet nodig voor deze run.
- Volgende beurt: Kliplab, daarna een agent, daarna ict-portfolio of privacytool (28 december).

## 2026-12-30 (run 15:09)

- Project: Kliplab, zelfde branch en pull request (#106, bovenop #105). Er staan al meer dan 3 pull requests open, dus geen nieuwe.
- Gevonden en nagespeeld met echte clips:
  - Haalde je het chatbericht uit een clip, dan kwam het bij de volgende aanpassing terug, met de naam van de kijker.
  - "Chatbericht weg", "niet langer dan 30 seconden" en "begin bij 12 seconden" begreep Kliplab niet. Bij "het moment begint pas na 8 seconden" maakte hij de clip langer in plaats van het begin eraf te knippen.
- Veranderd: alle vier opgelost. Zet je de chat-hook uit, dan verdwijnt het bericht ook uit een clip die je daarna aanpast. Met nieuwe tests; drie ervan maken echte clips en mislukken op de vorige versie.
- Nagelezen zonder fouten te vinden: het leren van wegswipers en kijktijd, en het kiezen van TikTok-clips op de telefoon.
- Agents: opdracht van de Event-agent en IT-scout gezien, niets aangepast. De eerdere voorstellen wachten nog op Freddy.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet getest met een echte Twitch-chat.
- Volgende beurt: een agent, daarna Kliplab, daarna ict-portfolio of privacytool (28 december).

## 2026-12-30 (run 17:09)

- Project: ict-portfolio, zelfde branch en pull request (1 in die repo).
  - Gevonden: de pagina over Kliplab ging nog over 1.28.0, en zei dat TikTok "met een klik" gaat. De laatste stap doe je zelf in de TikTok-app. De open vraag over de TikTok-keuring staat beantwoord in `Kliplab/TIKTOK-AANVRAAG.md`.
  - Veranderd: Kliplab 1.35.2, stand van de TikTok-keuring, 192 tests bij de Factcheckbot, en de tijdlijn.
- Kliplab: geen code veranderd. Nagekeken: #106 bevat #105 helemaal, gaat samen met main, en alle tests zijn groen.
- Privacytool: niets veranderd. Alle 38 tests geslaagd, pull request 1 gaat samen met main.
- Agents: een agent was aan de beurt. Opdrachten bekeken, niets aangepast: de vorige voorstellen wachten nog op Freddy.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet nodig voor deze run.
- Volgende beurt: Kliplab, daarna een agent, daarna privacytool (28 december).

## 2026-12-30 (run 19:09)

- Project: Kliplab, zelfde branch en pull request (#106, bovenop #105). Geen nieuwe, er staan er al meer dan 3 open.
- Gevonden en nagespeeld: was de clip-hulp lang bezig, dan stopte het meelezen van de chat na 12 minuten terwijl je nog live was. Clips uit die tijd kregen dan nooit een chatbericht.
- Veranderd: het meelezen kijkt dan zelf of je nog live bent en OBS opneemt. Het stopt nog steeds als je niet meer live bent, niet meer opneemt, het vinkje uitzet of Kliplab afsluit. De clip-hulp kijkt nu ook tussen lange stappen door of je live bent.
- Agents: opdrachten bekeken, niets aangepast. De eerdere voorstellen wachten nog op Freddy.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Getest met een nagemaakte chatserver, niet met een echte Twitch-chat.
- Volgende beurt: een agent, daarna Kliplab, daarna privacytool (28 december).

## 2026-12-30 (run 21:09)

- Project: Kliplab, zelfde branch en pull request (#106, bovenop #105). Geen nieuwe, er staan er al meer dan 3 open.
- Gevonden en nagespeeld bij het keuren met een opmerking:
  - "Stop bij 25 seconden" begreep Kliplab niet. Bij "stop na 25 seconden" haalde hij hooguit 4 seconden van het eind, en bij "knip hem af na 20 seconden" mocht hij ook het begin wegknippen.
  - Opnieuw maken met alleen "top" of "ziet er goed uit" verving een clip waar je tevreden over was.
- Veranderd: de clip stopt nu op de seconde die je noemt, met hetzelfde begin. Bij "top" maakt Kliplab niets nieuws en zegt hij waarom. "Zoom is goed maar te vaak" werkt, en bij "ondertitels hoger" en "webcam half in beeld" staat wat wel kan. Met nieuwe tests, ook met een echt gemaakte clip.
- Agents: een agent was aan de beurt. Opdrachten bekeken, niets aangepast: de eerdere voorstellen wachten nog op Freddy.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet nodig voor deze run.
- Volgende beurt: privacytool (28 december), daarna Kliplab, daarna een agent.

## 2026-12-30 (nakijken van #106, 21:45)

- De venstertest was een keer rood: na Link kopiëren was het klembord leeg. In een tweede run van dezelfde commit slaagde hij. Waarschijnlijk hield een ander programma het klembord even vast; dat staat niet in het log.
- Gevonden: Kliplab probeerde kopiëren maar een keer, en zei bij TikTok dat de tekst op je klembord stond, ook als dat niet gelukt was.
- Veranderd: Kliplab probeert het tot 10 keer, kijkt na of de tekst er staat, en zegt het als kopiëren niet lukte. Met 3 nieuwe tests.

## 2026-12-30 (run 23:09)

- Project: privacytool, zelfde branch en pull request (1 in die repo).
- Gevonden: stap 5 telde geen feestdagen mee. Een verzoek van 1 december stond op 2 januari al op verlopen, terwijl het bedrijf tot en met 4 januari heeft. Het overzicht bleef op de stand van gisteren als de pagina open bleef staan. Na Wis al mijn gegevens zat de brief nog in de verborgen mailknop.
- Veranderd: alle drie opgelost, met 3 nieuwe tests die op de vorige versie mislukken.
- Kliplab: geen code veranderd. #106 en alles wat erin zat staat op main, en de tests op main zijn groen. #97 (1.37.0, opmerkingen bij het keuren) botst nu met main.
- Agents: opdrachten bekeken, niets aangepast. De eerdere voorstellen wachten nog op Freddy.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet nodig voor deze run. De site van de Autoriteit Persoonsgegevens weigerde de aanvraag weer.
- Volgende beurt: Kliplab, daarna een agent, daarna welkom-terug of factcheckbot (kijk welke het langst geleden is).

## 2026-12-31 (run 09:42)

- Project: Kliplab, nieuwe branch `claude/verbeter-20261231-09`. Het logboek van #107 zit erin.
- Pc: de clipsmap was na een vraag om toegang te lezen (alleen lezen). De 9 clips van 30 december bekeken, en 35 oudere om een grens te kiezen.
- Goed nieuws: Kliplab 1.35.2 staat op de pc en vindt in alle 9 clips de webcam.
- Gevonden: moment 05 is 37 seconden bijna zwart (nacht in Arma) met een kleine webcam in de hoek, en toch label Goed. Ook 1.38.0 zou hem zo maken, want die kijkt alleen of het spel stilstaat.
- Veranderd: bijna zwart telt nu ook als niets te zien, dus de webcam komt groot. Is er ook niemand te zien, dan wordt de clip Zwak, met de reden erbij. Van de 44 clips veranderen er 2, allebei echt zwart.
- Agents: opdrachten van de Event-agent en IT-scout gezien, niets aangepast.
- Kon niet: git of Kliplab draaien op de pc (geen opdrachtregel). Getest met een opname die is nagebouwd uit de klare clip, want de originele opname staat niet in de gekoppelde mappen.
- Volgende beurt: een agent, daarna Kliplab (landkaart herkennen), daarna welkom-terug of factcheckbot.

## 2026-12-31 (run 11:09)

- Project: Kliplab, nieuwe branch `claude/verbeter-20261231-11` (#108 is samengevoegd).
- Pc: de clipsmap was na een vraag om toegang te lezen (alleen lezen). 63 klare clips bekeken, van 16 november tot en met 30 december.
- Gevonden: clips waarin bijna alleen de landkaart van Arma te zien is, kregen toch label Top. De tekstlezer herkent de kaart aan plaatsnamen, en mist hem als er weinig of heel kleine op staan. Het gaat om 15 december moment 02 (score 76), 16 december moment 10 (100) en 21 december 18-40 moment 07 (94).
- Veranderd: Kliplab herkent de kaart nu ook aan het raster en de kleur. Geldt voor nieuwe clips en, een paar per ronde, voor clips die al klaarstaan. F9-clips en clips die je zelf goedkeurt blijven zoals ze zijn. Op de 63 clips telde geen enkel gewoon spelbeeld als kaart.
- Ook gezien: 27 december moment 05 heeft discriminerende scheldwoorden voluit in de ondertitels. De versie op de pc (1.35.2) houdt die niet tegen, 1.38.0 wel.
- Agents: een agent was aan de beurt. Opdrachten bekeken, niets aangepast: een geplande run mag dat niet zonder bericht van Freddy, en de eerdere voorstellen wachten nog.
- Kon niet: git of Kliplab draaien op de pc (geen opdrachtregel). De originele opnames staan niet in de gekoppelde mappen.
- Volgende beurt: welkom-terug of factcheckbot (kijk welke het langst geleden is), daarna Kliplab, daarna een agent.

## 2026-12-31 (run 13:09)

- Project: welkom-terug, zelfde branch en pull request (1 in die repo).
- Gevonden: een naam op het beginscherm bleef staan voor de volgende gast als iemand wegliep. Een bestelling verdween na 90 seconden zonder waarschuwing. Bij het verwijderen van een profiel verdwenen de vaste wensen ("geen noten") stil bij de keuken, ook als die nog bezig was.
- Veranderd: alle drie opgelost. De browser mag geen eerdere wensen of opmerkingen meer voorstellen, en Enter werkt in elk formulier. Met 9 nieuwe tests.
- Kliplab: geen code veranderd. #110 was groen en gaat samen met main; alleen dit logboek is erbij gekomen.
- Agents: opdrachten van de Event-agent en IT-scout gezien, niets aangepast.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet nodig voor deze run. Niet getest op een echte tablet.
- Volgende beurt: Kliplab, daarna een agent, daarna factcheckbot (29 december).

## 2026-12-31 (run 15:09)

- Project: Kliplab, zelfde branch en pull request (#110). Geen nieuwe, zodat er een ding te keuren is.
- Gevonden bij het keuren met een opmerking:
  - "Van 5 tot 25 seconden" werd een clip van ongeveer 25 seconden in plaats van dat stuk.
  - "Van 10 tot 15 seconden is het saai" maakte er een clip van 15 seconden van.
  - "Vanaf 25 seconden is het saai" en "pas vanaf 8 seconden wordt het leuk" begreep Kliplab niet of verkeerd.
- Veranderd: alle vier opgelost. Een stuk uit het midden halen kan niet; dat zegt Kliplab nu, met wat wel kan. Met nieuwe tests, ook met een echt gemaakte clip.
- Pc: de clipsmap was na een vraag om toegang te lezen (alleen lezen). Van vandaag staan er geen nieuwe clips. Drie clips van 29 december zijn op 30 december opnieuw gemaakt met de wens "langere clips", met 1.35.2: moment 06 bleef 17,7 seconden, moment 07 ging van 18,6 naar 18 en moment 08 van 12,6 naar 17,3. 1.38.0 kan daarvoor een groter stuk uit de opname knippen, maar die versie is nog niet uit.
- Agents: opdrachten van de Event-agent en IT-scout gezien, niets aangepast.
- Kon niet: git of Kliplab draaien op de pc (geen opdrachtregel). PowerShell kwam deze keer van conda-forge, want de GitHub-release was niet bereikbaar.
- Volgende beurt: een agent, daarna Kliplab, daarna factcheckbot (29 december).

## 2026-12-31 (run 17:09)

- Project: Kliplab, nieuwe branch `claude/verbeter-20261231-17`, bovenop #109 (1.39.0, tijdstip van het verhaal kiezen). Die staat klaar om samen te voegen en was nog niet nagelopen.
- Gevonden en nagespeeld:
  - Was er op het gekozen tijdstip geen internet (pc net aan), dan probeerde Kliplab het maar een keer. Die dag kwam er geen verhaal, terwijl er nu tot 18 uur tijd voor is.
  - Was je op dat moment al live, dan zette Kliplab toch "Vanavond live, 21:00" op Instagram.
- Veranderd: zonder verbinding elke 10 minuten opnieuw, tot vlak voor de start. Al live, dan geen verhaal vooraf meer. Een weigering van Instagram wordt niet herhaald, zodat er niets dubbel online komt.
- Openstaande pull requests nagekeken: #97 zit al helemaal in main, en #86 is vervangen door een nieuwere oplossing (alle tests van #86 slagen op main). Freddy kan beide sluiten.
- Agents: een agent was aan de beurt. Opdrachten bekeken, niets aangepast: een geplande run mag dat niet zonder bericht van Freddy, en de eerdere voorstellen wachten nog.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet getest met het echte Instagram-account.
- Volgende beurt: factcheckbot (29 december), daarna Kliplab, daarna een agent.

## 2026-12-31 (run 19:09)

- Project: factcheckbot, zelfde branch en pull request (3 in die repo).
- Gevonden:
  - Nam WhatsApp een antwoord aan maar kon het daarna niet afleveren, dan negeerde de bot die melding. Je zag het nergens.
  - Na een dag of langer onbereikbaar deed de bot betaalde checks voor berichten waar hij niet meer op mag antwoorden (WhatsApp staat dat tot 24 uur toe, Meta stuurt gemiste berichten tot 7 dagen later).
  - Een pagina uit het bericht zelf kwam toch onder Bronnen als de gedeelde link extra codes had.
- Veranderd: alle drie opgelost. Alleen "Klopt dit?" kost geen check meer, en een lek in een testpakket is gedicht. Met 26 nieuwe tests.
- Kliplab: geen code veranderd. #110 en #111 zijn groen; alleen dit logboek is erbij gekomen.
- Agents: opdrachten bekeken, niets aangepast.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet nodig voor deze run. Niet getest met een echt WhatsApp-bericht of een echte Perplexity-sleutel.
- Volgende beurt: Kliplab, daarna een agent, daarna ict-portfolio of freed-cloud.github.io (kijk welke het langst geleden is).

## 2026-12-31 (run 21:09)

- Project: Kliplab, nieuwe branch `claude/verbeter-20261231-21`.
- Pc: de 7 nieuwe clips van vandaag (stream 15:21) bekeken, alleen gelezen. Gemaakt met 1.35.2. In alle 7 is League of Legends te zien, maar ze hebben geen game en geen hashtag van de game.
- Gevonden: een game die niet in de instellingen staat kon je bij Game kiezen niet kiezen of toevoegen, terwijl Kliplab er wel om vroeg. En een verkeerd ingevulde game was daar niet te verbeteren.
- Veranderd: Kliplab noemt de game die op Twitch stond, en bij Game kiezen voeg je hem toe of typ je een andere. Een verkeerde game wordt vervangen. De melding zegt alleen nog "niet gepost" als dat zo is.
- Openstaand van andere gesprekken: #112 (1.40.0) en #113 (1.41.0) botsen met elkaar. Na het samenvoegen van de ene moet de andere worden bijgewerkt.
- Agents: een agent was al een paar keer aan de beurt. Opdrachten gezien, niets aangepast.
- Kon niet: git of Kliplab draaien op de pc (geen opdrachtregel), en dus niet nakijken wat Twitch die middag aangaf of welke games zijn ingesteld.
- Volgende beurt: een agent, daarna Kliplab, daarna ict-portfolio of freed-cloud.github.io (kijk welke het langst geleden is).

## 2026-12-31 (run 23:09)

- Project: Kliplab, nieuwe branch `claude/verbeter-20261231-23`. Daar zit alles in wat openstond: #112 (1.40.0), #113 (1.41.0) en #114. Die eerste twee botsten met elkaar.
- Gevonden bij het samenvoegen: clips van het spraakcommando namen de losse microfoonsporen uit #112 niet mee.
- Gevonden in het spraakcommando (#113):
  - Viel OBS weg bij het bewaren, dan was je clip weg en hoorde je geen toon.
  - Mislukte het knippen, dan ging de replay naar de F9-clips en zei Kliplab later ten onrechte dat OBS niets bewaarde.
  - Werkte het luisteren niet, dan stond dat alleen op Instellingen.
  - Na het sluiten van OBS bleef er een foutmelding staan. De replaybuffer die Kliplab aanzette liep na de stream door.
- Veranderd: alles hierboven opgelost, met 10 nieuwe tests. Is de replaybuffer in OBS te kort, dan staat dat nu bij het vinkje.
- Agents: een agent was aan de beurt. Opdrachten bekeken, niets aangepast (de runs zelf niet nagelopen). De eerdere voorstellen wachten nog op Freddy.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet getest met echte OBS of een echte microfoon.
- Volgende beurt: ict-portfolio of freed-cloud.github.io (kijk welke het langst geleden is), daarna Kliplab, daarna een agent.

## 2027-01-01 (run 10:21)

- Project: freed-cloud.github.io, nieuwe branch `claude/verbeter-20270101-10` (pull request 23 in die repo).
- Gevonden: het privacybeleid zei niets over het meeluisteren met de microfoon (1.41) en microfoons apart opnemen (1.40), terwijl die al op main staan.
- Veranderd: staat er nu in, Nederlands en Engels (versie 13), met "vanaf Kliplab 1.40" en "vanaf Kliplab 1.41" erbij. De bewaker en de laatste uploads van de site zijn groen.
- Kliplab: #113 is los samengevoegd, waardoor #115 botste met main. Opgelost in de releasetekst en de tests, verder geen code veranderd. Alle controles op GitHub zijn groen.
- Agents: niets aangepast.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel).
- Volgende beurt: Kliplab, daarna een agent, daarna ict-portfolio (30 december).

## 2027-01-01 (run 11:09)

- Project: Kliplab, zelfde branch en pull request (#115), zodat er een ding te keuren is.
- Gevonden bij het nalopen van 1.40.0 (luisteren naar uitroepen bij het zoeken naar momenten):
  - Viel de zoeker om bij het luisteren, of bleef hij hangen, dan kwamen er van die stream geen clips. Elke nieuwe poging ging weer mis.
  - Het zoeken duurt tot een kwartier langer. Ging je intussen live, dan begon het meelezen van de chat en het spraakcommando pas daarna.
  - Het zoeken draaide met gewone prioriteit.
- Veranderd: lukt het luisteren niet, dan zoekt Kliplab meteen opnieuw op het geluid alleen. Na een uur stopt hij een zoeker die hangt. Intussen kijkt hij elke 15 seconden of je live bent, en het zoeken heeft lage prioriteit. Met 5 nieuwe tests.
- Pc: de 10 clips van 31 december 21:41 bekeken (alleen gelezen). Gemaakt met 1.35.2. Game en hashtag (Arma Reforger) kloppen in alle 10. Moment 07 heeft het label Zwak en blijft daardoor buiten de wachtrij.
- Agents: niets aangepast.
- Kon niet: git of Kliplab draaien op de pc (geen opdrachtregel). Het luisteren zelf is niet met het echte spraakmodel getest; de zoeker is in de tests nagebootst.
- Volgende beurt: een agent, daarna Kliplab, daarna ict-portfolio (30 december).

## 2027-01-01 (run 13:09)

- Project: Kliplab, zelfde branch en pull request (#115), zodat er een ding te keuren is.
- Gevonden: ging je live terwijl Kliplab nog het geluid uit je vorige opname haalde, het beeld bekeek of clips knipte, dan begonnen het meelezen van de chat en het spraakcommando pas na die stap. Bleef ffmpeg daarbij hangen, dan stond de clip-hulp stil zonder melding.
- Veranderd: ook bij die stappen kijkt Kliplab elke 15 seconden of je live bent, en ze draaien met lage prioriteit. Een ffmpeg die hangt wordt gestopt, later opnieuw geprobeerd en gemeld. Bij staande clips kijkt Kliplab na elke clip in plaats van na elke twee. Mislukt knippen, dan staat de reden in het logboek. Met 8 nieuwe tests.
- Pc: de clipsmap was na een vraag om toegang te lezen (alleen lezen). Geen nieuwe clips sinds 31 december 21:41. Op de pc kost een staande clip ongeveer 1 tot 2,5 minuut; zolang kan het meelezen nu nog later beginnen.
- Agents: een agent was aan de beurt. Opdrachten bekeken, niets aangepast: een geplande run mag dat niet zonder bericht van Freddy. IT-scout Venlo heeft niet gedraaid sinds het voorstel van 27 december (volgende run: 2 januari).
- Kon niet: git of Kliplab draaien op de pc (geen opdrachtregel). Niet getest met een echte lange opname of een echte stream.
- Volgende beurt: ict-portfolio (30 december), daarna Kliplab, daarna een agent (na 2 januari heeft IT-scout nieuwe uitkomsten).

## 2027-01-01 (run 15:09)

- Project: ict-portfolio, zelfde branch en pull request (1 in die repo).
- Gevonden: het aantal tests van de Factcheckbot en het versienummer van Kliplab stonden vast in de tekst en waren elke paar dagen verouderd. De voorlopers van Kliplab stonden nog op "in gebruik", terwijl het overzicht zegt dat ze in Kliplab zijn opgegaan.
- Veranderd: een link naar de nieuwste versie, "ruim 200 tests" en de juiste status. De beschrijving van de pull request is korter.
- Kliplab: geen code veranderd. #115 was groen en gaat samen met main; alleen dit logboek is erbij gekomen. De nieuwste uitgebrachte versie is nog 1.35.2.
- Agents: opdrachten gezien, niets aangepast.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet nodig voor deze run. De live pagina's zijn niet geopend.
- Volgende beurt: Kliplab, daarna een agent (na 2 januari heeft IT-scout nieuwe uitkomsten), daarna privacytool (30 december).

## 2027-01-01 (run 17:09)

- Project: Kliplab, zelfde branch en pull request (#115), zodat er een ding te keuren is.
- Pc: de clipsmap was na een vraag om toegang te lezen (alleen lezen). De 7 nieuwe clips van vandaag (stream 12:10, gemaakt met 1.35.2) bekeken.
- Gevonden: in alle 7 is League of Legends te zien, maar ze hebben #ArmaReforger. In moment 04 en 07 staat "Arma Reforger" ook in de hooktekst in de video. Waarschijnlijk stond Twitch nog op de game van de avond ervoor; de meting op de pc zelf is niet te lezen. Ook gevonden: een game kiezen voor de hele stream (#114) sloeg clips van 1.35.2 over.
- Veranderd: Kliplab leest van elke nieuwe stream de tekst in beeld voordat de clips gemaakt worden. Is dat duidelijk een andere game dan op Twitch, dan gaat het beeld voor, met een melding. Clips met de verkeerde game in de hooktekst worden opnieuw gemaakt. Wat je zelf koos of typte blijft staan. Kiezen voor de hele stream werkt nu ook bij oude clips. Met 19 nieuwe tests.
- Gemeten op echte clips: 1 januari herkend als League of Legends, 31 december 21:41 als Arma Reforger. 31 december 15:21 had te weinig leesbare tekst; dan gokt Kliplab niet.
- Agents: opdrachten gezien, niets aangepast.
- Kon niet: git of Kliplab draaien op de pc (geen opdrachtregel). Het lezen is getest met een andere tekstlezer dan die van Windows, en op klare clips in plaats van een hele opname.
- Volgende beurt: een agent (na 2 januari heeft IT-scout nieuwe uitkomsten), daarna Kliplab, daarna privacytool (30 december).

## 2027-01-01 (run 19:09)

- Project: privacytool, zelfde branch en pull request (1 in die repo).
- Gevonden, door de sites in Chrome te openen: opencompanies.nl geeft een foutpagina en bedrijvenbase.nl is nu een blog, dus die zoekopdrachten leverden alleen dode pagina's op. De link naar de Autoriteit Persoonsgegevens werkte, maar ging naar uitleg voor organisaties. Stap 5 zei "verlopen" terwijl de termijn kan stilstaan als een bedrijf om bewijs vraagt.
- Veranderd: beide gidsen eruit, de link gaat naar de pagina voor slachtoffers, en er is een status "Bedrijf wacht op mij" die de termijn stilzet. Met 3 nieuwe tests, 44 in totaal, allemaal geslaagd.
- Kliplab: geen code veranderd, alleen dit logboek. #115 was groen en gaat samen met main.
- Agents: een agent was aan de beurt. Opdrachten gelezen, niets aangepast: de eerdere voorstellen wachten nog op Freddy en IT-scout draait pas weer op 2 januari.
- Kon niet: gevonden.cc laadde niet, en een deel van de bedrijvenlijst is nog niet geopend. Op de pc waren geen mappen gekoppeld en er is geen opdrachtregel; niet nodig voor deze run.
- Volgende beurt: Kliplab, daarna een agent (na 2 januari heeft IT-scout nieuwe uitkomsten), daarna ict-portfolio of freed-cloud.github.io (kijk welke het langst geleden is).

## 2027-01-01 (run 21:09)

- Project: Kliplab, zelfde branch en pull request (#115), zodat er een ding te keuren is.
- Gevonden: ging je live terwijl Kliplab een staande clip maakte, dan begonnen het meelezen van de chat en het spraakcommando pas als die clip af was (een paar minuten). Bleef ffmpeg bij een staande clip hangen, dan stond de clip-hulp voorgoed stil, zonder melding.
- Veranderd: ook tijdens een staande clip kijkt Kliplab elke 15 seconden of je live bent. Een ffmpeg die hangt wordt na een uur gestopt; lukt het maken daardoor niet, dan telt dat als mislukte clip en komt er een melding zoals bij andere mislukte clips. Met 4 nieuwe tests. Hiermee is de hele reeks lange stappen gedaan (zie de runs van 11:09 en 13:09).
- Pc: de clipsmap was na een vraag om toegang te bekijken (alleen de bestandslijst). Geen nieuwe clips sinds stream 12:10 van vandaag.
- Agents: opdrachten gezien, niets aangepast. IT-scout Venlo draait pas weer op 2 januari om 18:45.
- Kon niet: git of Kliplab draaien op de pc (geen opdrachtregel). Niet getest met een echte stream.
- Volgende beurt: een agent (na 2 januari 18:45 heeft IT-scout nieuwe uitkomsten), daarna Kliplab, daarna welkom-terug (31 december) of factcheckbot (31 december).

## 2027-01-01 (run 23:09)

- Project: welkom-terug, zelfde branch en pull request (1 in die repo).
- Gevonden: een bestelling van langer dan 24 uur geleden was na een verkeerde tik op Afgehandeld meteen voorgoed weg. Wie in Beheer op Menu of Instellingen stond, zag geen nieuwe bestellingen. Welkom terug en Mijn gegevens liepen niet mee met het andere tabblad. Met een dubbele spatie of ander aanhalingsteken in de naam lukte inloggen niet.
- Veranderd: alle vier opgelost, plus twee teksten. Met 10 nieuwe tests, 65 in totaal, allemaal geslaagd.
- Kliplab: geen code veranderd. #115 was groen en gaat samen met main; alleen dit logboek is erbij gekomen.
- Agents: een agent was aan de beurt. Opdrachten gelezen, niets aangepast: een geplande run mag dat niet zonder bericht van Freddy, en IT-scout Venlo draait pas weer op 2 januari om 18:45.
- Kon niet: de mappen op de pc openen (de pc was bereikbaar, maar er waren geen mappen gekoppeld en er is geen opdrachtregel). Niet nodig voor deze run. Niet getest op een echte tablet.
- Volgende beurt: Kliplab, daarna een agent (na 2 januari 18:45 heeft IT-scout nieuwe uitkomsten), daarna factcheckbot (31 december).

## 2027-01-02 (run 10:56)

- Project: Kliplab, zelfde branch en pull request (#115), zodat er een ding te keuren is.
- Pc: de clipsmap was na een vraag om toegang te lezen (alleen lezen). De 10 nieuwe clips van 1 januari 20:11 bekeken (per clip 6 beelden). Gemaakt met 1.35.2. Game en hashtag (Arma Reforger) kloppen in alle 10. Moment 07 is Zwak en blijft daardoor buiten de wachtrij.
- Gevonden: bij een hooktekst van twee regels viel "17 seconden eerder..." over de tweede regel (moment 08). @playingparentsnl stond bij de gesplitste opmaak door de voortgangsbalk en de balk van de stream heen (moment 02 en 10).
- Veranderd: beide teksten krijgen een plek die vrij is, in alle opmaken. Nagekeken op beelden uit een echte clip, opnieuw gemaakt met de nieuwe code. Met nieuwe tests.
- Agents: opdrachten gezien, niets aangepast. IT-scout Venlo draait vandaag om 18:45.
- Kon niet: git of Kliplab draaien op de pc (geen opdrachtregel). Klaarstaande clips veranderen niet vanzelf.
- Volgende beurt: een agent (na 18:45 heeft IT-scout nieuwe uitkomsten), daarna Kliplab, daarna factcheckbot (31 december).

## 2027-01-02 (run 11:09)

- Project: factcheckbot, zelfde branch en pull request (#3 in die repo).
- Gevonden: deelde iemand een filmpje via `youtu.be/...`, dan kon datzelfde filmpje als bron terugkomen onder `youtube.com/watch?v=...`. Hetzelfde bij X, Instagram en de mobiele Wikipedia. En bij "(zie [1])" bleef er "(zie)" in de uitleg staan.
- Veranderd: beide opgelost. Met 19 nieuwe tests, 237 in totaal, allemaal geslaagd.
- Dubbel werk: de run van 10:56 was nog bezig toen deze begon. Allebei losten ze de teksten over elkaar in Kliplab op. De versie van 10:56 is gebleven, die van deze run is weggegooid.
- Agents: opdrachten gezien, niets aangepast. IT-scout Venlo draait vandaag om 18:45.
- Kon niet: testen met een echt WhatsApp-bericht en een echte Perplexity-sleutel.
- Voor de volgende run: kijk eerst met `git fetch` en `list_triggers` of er nog een run bezig is, en kies dan een ander project.
- Volgende beurt: Kliplab, daarna een agent (na 18:45 heeft IT-scout nieuwe uitkomsten), daarna ict-portfolio of freed-cloud.github.io (kijk welke het langst geleden is).

## 2027-01-02 (run 13:09)

- Project: freed-cloud.github.io, zelfde branch en pull request (23 in die repo). Kliplab was aan de beurt, maar 1.41.0 is vanochtend uitgebracht en het privacybeleid op de site noemt het meeluisteren met de microfoon nog niet.
- Veranderd op de site: Kliplab-pagina, handleiding en 14 schermafbeeldingen bij 1.41.0. Het privacybeleid (versie 13) stond al klaar.
- Kliplab (#115), geen code veranderd: de reparaties hier zitten niet in 1.41.0. In `RELEASE.md` stonden ze onder 1.41.0; nu onder "sinds 1.41.0". Er is een nieuw versienummer nodig, dat kiest Freddy.
- Pc: de clipsmap was na een vraag om toegang te lezen (alleen lezen). Gevonden: de pc draait nu 1.41.0. Geen nieuwe clips sinds 1 januari 20:11.
- Agents: opdrachten gezien, niets aangepast. IT-scout Venlo draait vandaag om 18:45.
- Kon niet: git of Kliplab draaien op de pc (geen opdrachtregel), en de live site openen.
- Volgende beurt: Kliplab (eerste clips van 1.41.0 nakijken), daarna een agent (na 18:45 heeft IT-scout nieuwe uitkomsten), daarna ict-portfolio (1 januari).

## 2027-01-02 (run 15:09)

- Project: Kliplab, zelfde branch en pull request (#115), zodat er een ding te keuren is.
- Pc: de clipsmap was na een vraag om toegang te lezen (alleen lezen). Geen nieuwe clips sinds 1 januari 20:11, dus nog geen clip die met 1.41.0 gemaakt is. 1.41.0 kijkt sinds 11:32 de klaarstaande clips na, ongeveer een per minuut.
- Nagekeken: zes clips die 1.41.0 vandaag op Zwak zette (16, 17, 26 en 27 december). Alle zes terecht: alleen de landkaart of "Be right back" in beeld, soms met een lege stoel, en toch score 59 tot 100.
- Kliplab hoorde mogelijk discriminerende taal in 30 november 00-32 moment 03 (GTA 6) en 27 december moment 05. Die gaan niet vanzelf online.
- Gevonden: clips die al op YouTube stonden werden nooit op zulke uitspraken nagekeken, en konden daarna nog naar TikTok (kaart Beste clip voor TikTok) of Instagram (tweede poging).
- Veranderd: die clips worden nu ook beluisterd. Vindt Kliplab iets, dan staat dat bij Controle van de wachtrij en stelt hij de clip niet meer voor. Kliplab haalt zelf niets weg. Met nieuwe tests.
- Agents: opdrachten gezien, niets aangepast. IT-scout Venlo draait vandaag om 18:45.
- Kon niet: git of Kliplab draaien op de pc (geen opdrachtregel). Zien welke clips al gepost zijn: dat staat in de instellingen van Kliplab, daar kijk ik niet in.
- Volgende beurt: een agent (na 18:45 heeft IT-scout nieuwe uitkomsten), daarna Kliplab (eerste clips van 1.41.0), daarna ict-portfolio (1 januari).

## 2027-01-02 (run 17:09)

- Project: ict-portfolio, zelfde branch en pull request (1 in die repo). Een agent was aan de beurt, maar IT-scout Venlo draait pas om 18:45.
- Veranderd in het portfolio: Kliplab gelijkgetrokken met 1.41.0 (spraakcommando, kleur per spreker, chatbericht in beeld, privacy) en de tijdlijn aangevuld.
- Ook freed-cloud.github.io, nieuwe pull request. Gevonden: de bewaker meldde vannacht om 01:24 weer dat de site onbereikbaar was. De server antwoordde wel, maar brak HTTP/2 af (curl-fout 92). Alle andere controles vielen daardoor weg, ook of de site onveranderd is. Nu probeert de bewaker HTTP/1.1 en gaan die controles door. De melding blijft komen en zegt wat er aan de hand is.
- Kliplab (#115): `SECURITY.md` noemde het meeluisteren met de microfoon en het apart opnemen van microfoons nog niet, terwijl 1.41.0 is uitgebracht. Nu wel. Geen code veranderd.
- Agents: opdrachten gelezen, niets aangepast. De eerdere voorstellen wachten nog op Freddy.
- Kon niet: de clipsmap bekijken (er waren geen mappen gekoppeld) en git draaien op de pc. De HTTP/2-fout is nagebootst met een eigen server, niet met die van TransIP.
- Volgende beurt: een agent (na 18:45 heeft IT-scout nieuwe uitkomsten), daarna Kliplab (eerste clips van 1.41.0), daarna privacytool (1 januari).

## 2027-01-02 (run 19:09)

- Agent: IT-scout Venlo. **Voorstel, niet doorgevoerd.** Een geplande run mag een andere taak niet wijzigen zonder bericht van Freddy. Dat is eerder steeds geweigerd, dus niet opnieuw geprobeerd. De nieuwe tekst staat in het bericht van deze run en vervangt het voorstel van 27 december.
  - Gecontroleerd: de run van vandaag 18:45 voegde 5 bedrijven toe. De lijst heeft er nu 64, zonder dubbele websites, en alle 64 staan op Nieuw.
  - Gevonden: bij alle 64 staat dat het Google Bedrijfsprofiel niet is gecontroleerd. Een bedrijf kreeg score 4 terwijl het belangrijkste punt (het formulier) niet echt was bekeken. Een jaartal 2025 in de footer telde op 2 januari als verouderd. Van een ander bedrijf is niet bekend of het nog bestaat.
  - Gevonden: 40 van de 64 bedrijven zitten in Venlo of Tegelen. Lomm en Boekend komen als plaats niet voor.
  - Veiligheidsregels blijven ongewijzigd.
- Project: Kliplab, nieuwe branch `claude/verbeter-20270102-18` (#115 is vandaag samengevoegd).
  - Gevonden: zet Kliplab het posten op pauze, dan zeiden Overzicht en Controle van de wachtrij dat pas na een dag. De uitleg noemde een knop die op dat moment anders heet. Bij Microfoons apart opnemen verwezen drie foutmeldingen naar een knop die meestal verborgen is, of zonder te zeggen waar die staat.
  - Veranderd: de pauze staat er meteen, met Verder posten in het menu van de knop. De verwijzingen kloppen. Met nieuwe tests.
- Pc: de clipsmap was na een vraag om toegang te bekijken (alleen de bestandslijst). Geen nieuwe clips sinds 1 januari 20:11, dus nog geen clip van 1.41.0.
- Kon niet: PowerShell ophalen in de cloud (geweigerd), dus alleen getest via de GitHub-tests. Git of Kliplab draaien op de pc (geen opdrachtregel).
- Volgende beurt: Kliplab (eerste clips van 1.41.0), daarna privacytool (1 januari), daarna een agent (Wekelijks streamplan draait maandag).

## 2027-01-02 (run 21:09)

- Project: Kliplab, nieuwe branch `claude/verbeter-20270102-21` (#116 is vandaag samengevoegd).
- Pc: de clipsmap was na een vraag om toegang te bekijken (alleen de bestandslijst). Geen nieuwe clips sinds 1 januari 20:11, dus nog geen clip van 1.41.0.
- Gevonden in de code van het spraakcommando: stopt het luisteren door een fout, of blijft het hangen, dan zag Freddy daar niets van. De clip-hulp startte het steeds opnieuw. Ook kwam er geen melding als de fout ouder was dan 45 seconden, en verdween een commando vlak na het begin van de opname zonder uitleg.
- Veranderd: de reden staat nu op Overzicht en in een melding. Kapotte onderdelen haalt Kliplab een keer opnieuw op. Een luisteraar die vastloopt wordt gestopt en opnieuw gestart. Met nieuwe tests.
- Agents: opdrachten gezien, niets aangepast. Het voorstel voor IT-scout Venlo (run 19:09) wacht nog op Freddy.
- Kon niet: git of Kliplab draaien op de pc (geen opdrachtregel). Niet getest met een echte microfoon en OBS.
- Tip: PowerShell ophalen in de cloud lukt weer. De cloud draait nu op arm64, dus neem `linux-arm64` en geef `pwsh` uitvoerrechten.
- Volgende beurt: privacytool (1 januari), daarna Kliplab (eerste clips van 1.41.0), daarna een agent (Wekelijks streamplan draait maandag).
