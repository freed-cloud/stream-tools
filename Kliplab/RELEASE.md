**Kliplab** maakt van je Twitch-stream automatisch korte clips en zet ze op YouTube Shorts, TikTok en Instagram Reels.

**Installeren:** download `Kliplab-Setup.exe` hieronder en dubbelklik. Geen beheerdersrechten nodig. Een eerdere versie van Kliplab wordt netjes bijgewerkt; je instellingen en koppelingen blijven staan.

**Nieuw in 1.12.0: clipstijlen zoals grote gaming-clipaccounts**
- *Drie clipstijlen:* **Reactie** (grote ondertitels, kernwoord geel, de webcam zoomt in op het hoogtepunt), **Chaos** (neon-ondertitels, inzoomen met een schok, 1 seconde slow motion en "x seconden eerder...") en **Filmisch** (rustig, zwarte balken, kleine ondertitels). Alleen de technieken, niets van andermans merk.
- *Automatisch per game:* GTA krijgt Chaos, Arma Filmisch, andere games met webcam Reactie. Ongeveer 1 van de 4 clips krijgt een andere stijl, zodat Kliplab uit je YouTube- en Instagram-cijfers leert welke stijl kijkers het langst vasthoudt (ook per game). Zelf kiezen kan bij *Instellingen > Clipstijl*.
- *Geluidseffecten:* elke stijl krijgt een bas-dreun op het hoogtepunt en een "woesj" bij de overgang. Zelf gemaakt door Kliplab, dus geen rechtenproblemen.
- *Clipbait-hooks:* de hooktekst is nu een open lus waardoor je de clip wilt afkijken, maar belooft alleen wat er echt gebeurt.
- *Strenger op grappig:* Claude geeft elke clip ook een cijfer voor hoe grappig of spannend hij is. Een 1 of 2 wordt overgeslagen, en het cijfer telt mee in de viraal-score.
- *Loop-einde:* bij Reactie en Chaos stopt de clip kort na de laatste zin als het hoogtepunt al geweest is, zodat hij vloeiend opnieuw begint.
- *Opgelost:* ondertitels konden tot een halve seconde te vroeg of te laat staan (de tijd werd afgerond op hele seconden).

**Ook in 1.9.1: meldingen op je telefoon werken weer**
- *Telefoonmeldingen:* sinds 1.8.1 kwamen meldingen op je telefoon (na een post of bij een fout) niet meer aan door een fout in Kliplab. Dat is opgelost.

**Ook in 1.9.0: meerdere kanalen**
- *Meer dan één kanaal:* bij *Posten* kies je bovenaan het kanaal, of je voegt er een toe met *+ Kanaal toevoegen...*. Elk kanaal heeft zijn eigen YouTube-, Instagram- en TikTok-koppeling, een eigen map met clips, een eigen wachtrij en eigen posttijden. Je bestaande instellingen blijven gewoon staan als het hoofdkanaal.
- *Video's van buiten Kliplab:* zet een video met een .txt met dezelfde naam in *Vandaag posten* van een kanaal (bijvoorbeeld een video uit HeyGen). Ze gaan allemaal mee, ook zonder viraal-score.
- *Automatisch posten per kanaal:* elk kanaal krijgt een eigen Windows-taak. Meldingen op je telefoon krijgen de naam van het kanaal ervoor.
- *Nooit op het verkeerde kanaal:* Kliplab koppelt een YouTube-kanaal of Instagram-account niet als dat al bij een ander kanaal hoort, en houdt een upload tegen als de inlog bij een ander kanaal hoort. Een extra kanaal met dezelfde map als een ander kanaal stopt, het andere kanaal gaat gewoon door.

**Ook in 1.8.1: venster bevriest niet meer**
- *Geen vastloper bij TikTok:* reageerde TikTok (of een andere dienst) niet, dan bleef Kliplab eindeloos wachten en kwam er "Kliplab reageert niet". Nu geeft Kliplab het na hooguit een minuut op en zie je een duidelijke melding. Video-uploads zelf mogen gewoon lang duren.

**Ook in 1.8.0: clips die beter vasthouden**
- *Auto-zoom:* op het hoogtepunt zoomt het spelbeeld even in, in de teaser en in de clip zelf. Uit te zetten bij *Instellingen*.
- *Sterkere hooktekst:* 3 tot 6 woorden, en per clip een andere soort: een vraag, een schok, een gewaagde uitspraak of iets wat elke gamer herkent.
- *Kliplab leert wat werkt:* bij elke clip en elke post bewaart Kliplab wat er gedaan is (soort hook, zoom, lengte, game). Een keer per week legt Kliplab dat naast je YouTube-cijfers. Houdt een soort hooktekst kijkers het best vast, dan krijgen ongeveer 3 van de 4 clips die soort; de rest blijft wisselen, zodat Kliplab blijft meten. Zo ook voor zoom (1 van de 5 clips gaat zonder, om te vergelijken). Kliplab leert pas iets als er per groep minstens 5 clips met cijfers zijn.
- *Weekrapport:* bij *Posten > Meer > Cijfers van YouTube* zie je per soort hooktekst, zoom en lengte hoeveel kijkers bleven kijken, en wat Kliplab daarvan leert. Staan meldingen op je telefoon aan, dan krijg je het kort elke week.
- *Leren van populaire Shorts:* een keer per week bekijkt Kliplab de best bekeken Shorts van de afgelopen 2 weken over de games waar jij het meest van post (alleen titel, lengte en weergaven). Die titels gebruikt Kliplab als voorbeeld voor de hooktekst. Je ziet ze bij *Cijfers van YouTube*.
- *Instagram-cijfers:* staat een clip ook op Instagram, dan telt Kliplab de weergaven en kijktijd van de Reel mee bij het leren. Daarvoor moet je Instagram een keer opnieuw koppelen.

**Ook in 1.8.0: veiliger en betrouwbaarder**
- *Wachtwoord vergeten:* op het inlogscherm vraag je een code aan per e-mail en kies je een nieuw wachtwoord. Je krijgt ook een mail om je e-mailadres te bevestigen.
- *Gecontroleerde downloads:* ffmpeg en Python worden bij installeren gecontroleerd met een vaste controlecode (SHA256). Klopt die niet, dan installeert Kliplab niets. De Python-onderdelen hebben vaste versies.
- *Duidelijke foutmelding:* gaat er iets mis bij een knop, dan zie je wat er mis ging in plaats van dat er niets gebeurt. Het staat ook in het logboek.
- *Logboeken blijven klein:* een logboek groter dan 2 MB wordt opzij gezet, zodat je schijf niet volloopt.

**Ook in 1.7.6: inloggen werkt weer**
- *Account maken en inloggen:* het inlogvenster is helemaal nagelopen. Een account maken, de authenticator-app koppelen, herstelcodes en inloggen werken.
- *Duidelijke meldingen:* je ziet nu wat er echt mis is (bijvoorbeeld "De code klopt niet") in plaats van alleen een foutcode.
- *Niet meer vast:* is een account ooit half aangemaakt (app nooit gekoppeld), dan laat Kliplab je bij inloggen de app alsnog koppelen.
- *Bestaand e-mailadres:* kies je bij account maken een adres dat al bestaat, dan gaat Kliplab meteen naar inloggen.

**Ook in 1.7.5**
- *Nieuw design:* donkerder en moderner, met een kleurverloop van limoen naar cyaan op de belangrijkste knoppen en een zachte gloed rond de kaarten. Ook het Live-check-venster heeft nu de Kliplab-stijl.
- *Minder knoppen:* van 54 naar 27 zichtbare knoppen. De Live-check staat als kaart op *Overzicht*, de koppelingen staan bij *Instellingen > Koppelingen*.
- *OBS automatisch koppelen:* Kliplab zoekt OBS, neemt de opnamemap over en stelt de verbinding voor de Live-check zelf in. Geen wachtwoord meer overtypen.
- *Alles in een map:* Kliplab gebruikt *Video's\Kliplab*. Oude losse mappen zet je er met een klik in.
- *Duidelijke namen:* wat Kliplab maakt heet "Kliplab ..."; je OBS-opnames en F9-replays houden hun eigen naam.
- *Aan de slag:* de knop van de stap die je nu moet doen valt op.
- *Kleine fouten opgelost:* invoervakken op volle breedte, lijsten zonder schuifbalk opzij, en de tekst bij YouTube koppelen klopt weer.

Windows meldt misschien "Onbekende uitgever": klik op *Meer informatie* > *Toch uitvoeren*. De SHA256-controlewaarde staat in `SHA256.txt`.
