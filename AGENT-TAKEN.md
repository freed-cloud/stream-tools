# Taken voor de verbeter-agent (Kliplab)

Bovenste open taak eerst. Afgevinkt = klaar en in een pull request.

## 1. Nieuwe clips komen niet in de wachtrij, telefoon toont geen filmpjes

Nagekeken op de pc (21 december, alleen gelezen): 237 staande clips in `Clips voor socials`, waarvan 9 van 20 december. Alle namen kloppen. Van de 18 clips die zijn nagelezen (17 tot en met 20 december) zijn ook tekst, hashtag en game in orde. De naam was dus niet de oorzaak.

- [x] Telefoon vol: de server bewaart 80 clips en ook gekeurde en geposte clips hielden een plek bezet. Nieuwe clips werden dan elke minuut geweigerd, alleen zichtbaar in het logboek. Nu maken geposte, gekeurde en oudere clips plaats.
- [x] Clipsmap onbereikbaar: de sync wiste dan alle keuringen (ook afgekeurd). Nu gebeurt er niets en komt er een melding.
- [x] Telefoon toont niets: het venster (Clips keuren op je telefoon) en Posten > Meer > Controle van de wachtrij zeggen waarom.
- [x] Clipsmap bestaat niet: staat nu bij Controle van de wachtrij.
- [x] Nieuwe clips staan achteraan in de wachtrij (oudste eerst per game). Controle van de wachtrij zegt op welke plek de nieuwste staat.
- [x] Sinds 1.23.0 blijft alles met label Zwak buiten de wachtrij. Van de 9 clips van 20 december zijn dat er 4 (moment 06, 07, 08 en 09).
- [x] Staande clips met een naam die Kliplab niet herkent staan bij Overgeslagen met de reden.
- [ ] Nog niet bevestigd, want instellingen in AppData mag de agent niet aanraken: welke versie er precies geïnstalleerd is (de clips van 20 december zijn met minstens 1.23.0 gemaakt), of keuren aan staat, en of `ClipsMap`, `EchoDatums` en `GameVerplicht` goed staan. Freddy ziet dit in Kliplab zelf.
- [x] Nieuwste clips komen eerst aan de beurt (Kliplab 1.24.0, pull request #64).
- [x] Nagekeken op de pc (24 december, alleen gelezen): de clips van 21 en 22 december zijn nog gemaakt met een Kliplab van voor 1.24.0. In hun `info.json` ontbreken `kliplab` (de versie) en `gesprek`, die er sinds 1.24.0 altijd in staan. 1.25.0 stond toen al klaar (22 december 22:02). Met de teksten van 19 van die clips nagespeeld tussen oude testclips: in 1.23.1 staan ze achteraan (plek 66 tot 90 van 99), in de nieuwe versie vooraan (plek 2 tot 28). Van de 19 zijn er 6 Zwak, die gaan niet vanzelf online.
- [x] Kliplab keek alleen bij het openen van het venster naar een nieuwe versie, en na een keer Nee nooit meer voor die versie. Nu elke 6 uur; de nieuwe versie staat bovenin en bij Controle van de wachtrij, en je kunt zelf zoeken via Onderhoud.
- [x] **De echte oorzaak (24 december, in de Kliplab-gegevens op de pc nagekeken).** Er is sinds 21 december 21:03 niets meer gepost: het vinkje "Pas posten nadat ik een clip heb goedgekeurd" staat aan. Op 23 december wachtten 169 clips, dus de wachtrij was leeg. Dat vinkje stond in 1.21 tot 1.23.1 standaard aan; 1.23.2 zette het alleen voor nieuwe gebruikers uit. Geïnstalleerd is 1.23.1.
- [x] Kliplab zei dan "Geen clips meer, zet nieuwe clips klaar". Nu staat er dat er niets gepost wordt en waarom, op Overzicht (met knoppen Clips keuren en Posten zonder keuren), in de melding op de telefoon en bij Controle van de wachtrij. Kliplab zet het vinkje niet zelf uit: dat kiest Freddy.
- [x] Draait alleen de clip-hulp, dan zag niemand een nieuwe versie. De clip-hulp kijkt nu ook, en stuurt een melding op de telefoon (een keer, na 3 dagen weer).
- [x] Twee clips van hetzelfde moment (minstens 30 procent overlap): alleen de sterkste gaat vanzelf online, de andere staat bij Overgeslagen met de reden. Zelf goedgekeurd gaat altijd door. Uit te zetten met `OverlapOverslaan` in config.json.
- [x] Nagekeken op 2 januari: de pc draait 1.41.0. De klaarstaande clips van 1 januari hebben sinds 11:32 `menuCheck` 3 in hun `info.json`, en dat schrijft van de uitgebrachte versies alleen 1.41.0.
- [ ] Freddy: de reparaties van #115 zitten niet in 1.41.0. Na het samenvoegen is een nieuw versienummer nodig (1.41.1): publiceer je opnieuw als 1.41.0, dan ziet de pc geen nieuwe versie en blijft de oude tekst bij de release staan.
- [ ] Keuze van Freddy: overlappende clips samenvoegen tot een langere clip? Kan uit de originelen (F9-clips), maar is meer werk.
- [x] (Gedaan: op 2 januari draait 1.41.0 op de pc.) Freddy: werk Kliplab bij. De clips van 28 december 11:00 zijn nog gemaakt met 1.25.0 (staat in hun `info.json`), terwijl 1.26.0 en 1.28.0 klaarstaan.
- [x] Bijgewerkt: de clips van 24 december zijn gemaakt met Kliplab 1.25.0 (staat in hun `info.json`).
- [ ] Freddy: op Instellingen > Koppelingen > Clips keuren op je telefoon het vinkje kiezen.
- [ ] Telefoon toont geen filmpjes: volgens de pc staan er 80 clips op de server (vol, status "keuren"). Aan de kant van de pc is het dus in orde. Nakijken: is de server op Cloudflare bijgewerkt na pull request #63 (`wrangler deploy`), en wat ziet Freddy precies in de app?
- [ ] 5 clips wachten op een game (Clips > Overgeslagen).
- [x] Nieuwe game: de 7 clips van 31 december zijn League of Legends, maar hebben geen game en geen hashtag. Staat een game niet in de instellingen, dan vroeg Kliplab "welke game?" terwijl hij er niet bij stond in Game kiezen. Nu noemt de melding de game van Twitch en voeg je hem daar toe. Zelf typen kan ook.
- [x] Een verkeerde game (Twitch stond nog op de vorige) was niet te verbeteren: Game kiezen sloeg clips met een game over. Nu wordt hij vervangen.
- [x] De 7 clips van 1 januari (stream 12:10) zijn League of Legends, maar kregen #ArmaReforger, en in moment 04 en 07 staat "Arma Reforger" in de hooktekst. Kliplab nam de categorie van Twitch over zonder in beeld te kijken. Nu leest Kliplab elke nieuwe stream voor de clips gemaakt worden, en gaat een duidelijk andere game in beeld voor. Kiezen voor de hele stream werkt nu ook bij clips van 1.35.2 (die hadden geen `gamebron` en werden overgeslagen).
- [ ] Freddy: keur moment 04 en 07 van 1 januari 12:10 af. De andere 5 hebben alleen een verkeerde hashtag.
- [ ] Nakijken op de pc: hoe vaak leest de tekstlezer van Windows genoeg in een hele opname van League of Legends? Getest met een andere tekstlezer op de klare clips: 1 januari herkend, 31 december 15:21 te weinig tekst in beeld (dan blijft de game van Twitch staan of vraagt Kliplab het).
- [x] De melding zei altijd dat clips zonder game niet gepost worden. Dat klopt alleen met het vinkje "Clips zonder herkende game overslaan".
- [ ] Freddy: kies na het bijwerken League of Legends bij een clip van 31 december, voor de hele stream. Voor die stream komt er geen nieuwe melding als de oude versie het al vroeg.
- [ ] Nakijken op de pc: het menu Game kiezen met de nieuwe regels is niet op Windows bekeken.

## 2. Betrouwbaarheid

- [x] #112 (1.40.0) en #113 (1.41.0) botsten: samengevoegd, samen met #114. Clips van het spraakcommando nemen nu ook de losse microfoonsporen mee.
- [x] Posten op pauze (video op privé gezet door YouTube, of upload naar het verkeerde kanaal): stond de eerste 24 uur alleen bij Clips en in een melding op de telefoon. Nu meteen op Overzicht en bij Controle van de wachtrij. De uitleg noemde een knop die dan anders heet; verder kon alleen via Uitzetten en Aanzetten. Nu staat Verder posten in dat menu.
- [x] Microfoons apart opnemen: bij een fout met OBS stond er "klik op OBS koppelen", maar die knop is dan meestal verborgen. Nu de weg via Instellingen > Onderhoud.
- [ ] Website: de handleiding (kopje over YouTube en prive) nalopen op Verder posten, pas als de nieuwe versie uit is. Uitzetten en weer aanzetten blijft ook werken.
- [x] Spraakcommando: viel OBS weg bij het bewaren, dan was je clip weg zonder dat je iets hoorde. Nu 25 seconden opnieuw proberen, anders de lage toon.
- [x] Spraakcommando: mislukte het knippen, dan ging de replay naar de F9-clips (met het commando erin) en zei Kliplab later dat OBS niets bewaarde. Nu blijft hij staan tot het lukt.
- [x] Spraakcommando: werkt het luisteren niet, dan stond dat alleen op Instellingen. Nu ook op Overzicht en in een melding.
- [x] Spraakcommando: na het sluiten van OBS bleef er een foutmelding staan, en de replaybuffer die Kliplab aanzette liep na de stream door.
- [x] Clips van 1 januari 20:11 bekeken: bij een hooktekst van twee regels stond "17 seconden eerder..." over de tweede regel (moment 08), en bij een regel raakten ze elkaar (moment 02). Nu komt die tekst altijd onder de hooktekst of het chatbericht.
- [x] @kanaal stond bij de gesplitste opmaak precies op de onderrand van het spel, door de voortgangsbalk en de balk van de stream zelf heen (moment 02 en 10). Nu ernaast.
- [ ] Staat je Twitch-chat linksonder in de stream, dan kan @kanaal daar nog overheen vallen (moment 06). Kliplab weet niet waar de chat staat. Freddy: storend, of zo laten?
- [ ] Nakijken op de pc met echte OBS en echte microfoon: het spraakcommando, de lengte van de replaybuffer en Microfoons apart opnemen. Hier alleen nagebootst.
- [x] Spraakcommando: stopte het luisteren door een fout (onderdelen kapot of weg, Python bijgewerkt) of bleef het hangen, dan startte de clip-hulp het steeds opnieuw zonder iets te zeggen. Een kapot spraakmodel leek een fout van OBS. Nu staat de reden op Overzicht en in een melding, haalt Kliplab kapotte onderdelen een keer opnieuw op, en stopt het een luisteraar die 3 minuten geen teken geeft.
- [x] Spraakcommando: een fout van een luisteraar die al gestopt was (zoals "de WebSocket-server van OBS staat uit") gaf vaak geen melding, omdat hij bij de volgende ronde al te oud was.
- [x] Spraakcommando vlak na het begin van de opname: er kwam geen clip en Kliplab zei niets. Nu staat de reden er.
- [ ] Nakijken op de pc: blijft een microfoon die je tijdens de stream lostrekt echt hangen, en herstelt Kliplab dat binnen een paar minuten? Alleen nagebootst.
- [ ] Spraakcommando aan zonder momenten-zoeker: bij het vinkje staat dat Kliplab de onderdelen ophaalt, maar dat begint pas als de momenten-zoeker er is.
- [ ] Live-check: staat bij Geluidsbronnen een bron zonder geluid, dan weigert OBS de vraag of hij gedempt is. De check stopt dan met "Onverwachte fout" en kijkt niet meer naar geluid en beeld. Gevonden in de code (`Test-Obs`), nog niet nagespeeld.
- [x] 1.30.0 (#88) nagelopen: geen toestemming voor de Instagram-weergaven stond alleen in het logboek, terwijl "Eerst testen op Instagram" en de TikTok-kaart daarop draaien. Staat nu op Overzicht, bij Controle van de wachtrij, op de TikTok-kaart en een keer op de telefoon, tot het meten lukt.
- [x] Een clip die in de TikTok-inbox bleef liggen verdween voorgoed uit de lijst. Na een week staat hij er weer, met uitleg. TikTok-inbox "vol" wordt voor het versturen opnieuw nagekeken.
- [ ] Nakijken met een echte koppeling: geeft TikTok na het afmaken echt `PUBLISH_COMPLETE` terug? Hier alleen nagebootst. En vraagt de Instagram-koppeling via de Kliplab-server om `instagram_manage_insights`? Dat staat in de configuratie bij Meta, niet in de code.
- [x] Clips met label Zwak: Kliplab zegt nu waarom (geen lach, gil of harde roep gehoord, veel menu, laag cijfer van Claude, of start en hoogtepunt niet sterk genoeg). Het tabblad Viraal zei ten onrechte dat ze allemaal onder het minimum van 30 zaten.
- [x] Freddy wil dat gesprekken diep beoordeeld worden: eigen cijfer (0 tot 10) met conclusie per clip, en een conclusie uit de Instagram-cijfers die de score bijstuurt.
- [ ] Gesprek-cijfer ijken met echte uitgeschreven clips. De regels zonder Claude zijn nog maar op een echte clip nagekeken.
- [ ] Clips die al klaarstaan krijgen pas een gesprek-cijfer als ze opnieuw gemaakt worden. Kan dat zonder de video opnieuw te maken?
- [ ] Of de herkenning zelf lachen mist, is niet te meten aan de klare clips: het geluid daarin is al gelijkgetrokken. Daar zijn de originele opnames voor nodig.
- [x] Titel en hooktekst beloofden een lachbui terwijl er geen lach of gil gehoord was. Zo'n clip krijgt nu een neutrale tekst ("Zo spelen wij Arma Reforger"). Clips die al klaarstaan houden hun tekst tot ze opnieuw gemaakt worden.
- [x] Heel lange teksten: de clip werd elke minuut opnieuw geweigerd door de server. De telefoon krijgt nu een ingekorte tekst; het tekstbestand blijft heel.
- [x] Server valt weg tijdens het sturen: Kliplab maakte dan voor elke andere wachtende clip toch een voorvertoning. Nu stopt de ronde meteen, met een melding.
- [x] Afkeuring kwijt: een ronde van de clip-hulp duurt soms minuten en schreef daarna `telefoon.json` over. Wat Freddy intussen op de pc koos (afkeuren, goedkeuren, vinkjes) was dan weg, en een afgekeurde clip kon toch online. Nu blijft het staan. Ook als de pc uitvalt na een keuze op de telefoon, of als `telefoon.json` kapot is (dan de vorige versie).
- [x] Nieuwe versie van een clip: elke versie heeft nu een eigen plek in de opslag, dus de telefoon krijgt niet meer de vorige video uit Workers KV. De oude versie wordt opgeruimd.
- [x] Telefoonapp lang open: een videolink is 6 uur geldig, maar de app hield de oude link vast. Daarna speelde geen enkele video meer, ook niet na Vernieuwen. Nu krijgt de kaart de nieuwe link.
- [x] Een video die niet laadt was alleen een zwart vlak. Nu staat er "De video laadt niet" met een knop Opnieuw laden.
- [x] `server/README.md` beschrijft de telefoonapp en wat er wordt opgeslagen.
- [ ] Nakijken zodra de nieuwe server draait: spelen de clips op de echte telefoon? Alleen getest met Chromium en een nep-opslag, niet op een iPhone en niet op Cloudflare zelf.
- [x] OBS koppelen: stond de WebSocket-server van OBS uit terwijl OBS open was, dan zei Kliplab "klik opnieuw op OBS koppelen", maar die knop was al weg en de stap stond op klaar. Nu blijft de knop staan met de reden (server uit, andere poort, ander wachtwoord) en kan het altijd via Instellingen > Onderhoud > OBS opnieuw koppelen.
- [ ] Nakijken met echte OBS: alleen getest met nagemaakte OBS-bestanden.

- [x] Clips met alleen een wachtrijscherm of landkaart kregen label Top (24 december, 41 echte clips bekeken). 5 tonen alleen "You are waiting in the server queue" (score 93 tot 100), 3 vooral de landkaart van Arma Reforger. Nu: nieuwe wachtrijclips worden niet meer gemaakt, kaartclips worden Zwak (niet bij zelf geknipte F9-clips), en clips die al klaarstaan worden een keer nagekeken. Video en tekst blijven zoals ze zijn; zelf goedkeuren kan altijd.
- [x] (Nagekeken op 2 januari, zie hieronder.) Nakijken op de pc: wat leest de tekstlezer van Windows op de echte clips? Op de 41 clips getest met een andere tekstlezer (tesseract); de Windows-lezer alleen met nagemaakte beelden op GitHub.
- [x] Heel ver ingezoomde kaart zonder coordinaten en met weinig plaatsnamen werd niet herkend (21 december 18-40-04 moment 07, Top met score 94). Nu wel, aan het raster.
- [x] Engelse scheldwoorden stonden voluit in de ondertitels als het woord er niet mee begon ("motherfucking", in de Top-clip van 24 december 00-08-56 moment 01). Nu ook afgeplakt.
- [ ] Clips die al klaarstaan houden hun ondertitels tot ze opnieuw gemaakt worden. Kliplab weet niet welke een scheldwoord bevatten.
- [x] Titels uit een halve zin ("Het is een ultra hardcore server en"). Zinnen die niet af zijn, of die de clip halverwege afkapt, worden geen titel meer. Daarbij twee fouten hersteld: Kliplab gaf de zekerheid van de spraakherkenning niet door (slecht verstane zinnen werden toch titel), en na het wegknippen van stiltes werden losse zinnen aan elkaar geplakt.
- [x] Klaarstaande clips met een halve titel (24 december, op de pc nagekeken): 41 van de 279 klaarstaande clips hebben een citaat als titel, 10 daarvan zijn niet af. Die krijgen een keer een passende titel. Goedgekeurde en geposte clips en zelf getypte titels blijven staan.
- [x] Een citaat zonder punt, uitroepteken of vraagteken wordt geen titel meer: op de echte clips waren alle 7 zulke titels half of onzin.
- [x] Whisper knipt woorden soms in stukken en Kliplab zette daar een spatie tussen ("knock -out" in titel en ondertitels). Nu weer een woord.
- [x] Vlakke titels: 54 van de 70 clips van 24 tot en met 29 december hebben een losse zin uit het gesprek als titel. Van de 53 die zijn bekeken zeggen er 30 niets ("Naar links draaien.", "Already have two."). Nu alleen nog een uitroep, een vraag of een zin met een sterk woord. Anders een titel die bij het moment past. Vraagwoorden en "echt" staan niet meer in hoofdletters ("Dat is WAT ik wist").
- [x] "(deel 4)" achter een titel die al gebruikt was: er is geen deel 1. Nu komt de titel terug die het langst geleden is.
- [ ] Klaarstaande clips houden hun vlakke titel. Freddy: die ook een keer vervangen, of zo laten?
- [ ] Nakijken na een paar weken: doen titels bij het moment het beter dan citaten? Kliplab houdt nog niet bij welke van de twee een clip kreeg.
- [ ] Slecht verstane titels van klaarstaande clips ("Dus voor hoppetjes.") zijn achteraf niet te herkennen: de zekerheid staat niet in `info.json`. Alleen op te lossen door de clip opnieuw te maken.
- [x] De telefoon toonde bij een clip die al gestuurd is de oude titel, want Kliplab stuurde alleen bij een nieuwe video opnieuw. Nu gaan titel, tekst, game en score apart mee als ze veranderen (`POST /telefoon/info`), zonder de video opnieuw te sturen en zonder je keuze te wissen. Mist de server een clip, dan stuurt Kliplab hem opnieuw.
- [x] Keuren uit en weer aan: goedgekeurde en afgekeurde clips stonden daarna op de telefoon weer bij Keuren (op de pc bleef de keuze goed). De server telt opnieuw vanaf 0 en weigerde het oude volgnummer van de pc.
- [ ] Freddy: `wrangler deploy` in de map `server` na het samenvoegen. Tot die tijd blijft de oude titel op de telefoon staan, zonder foutmelding.
- [x] Hield je privélijst (of een uitspraak die je eerst moet horen) alles tegen, dan bleef de stilstandmelding uit en zei de posttaak "Zet nieuwe clips klaar". Nu staat er dat er niets gepost wordt en waarom.
- [x] Afgekeurde clips gingen alsnog online als je Clips keuren op je telefoon uitzette. Nu blijven ze weg; terugdraaien kan met Aanpassen > Toch weer keuren.
- [x] Afgekeurde clips bleven meetellen bij "moet je eerst zelf nakijken".
- [x] Zette YouTube een video op privé, dan zei Kliplab "Vraag de gratis audit aan". Dat klopt niet meer: YouTube heeft die regel op 2 november 2026 geschrapt. Nu staat er wat je wel kunt doen.
- [x] Langere clips (#76) samen met de privélijst en "eerst zelf nakijken": de wijzigingen botsten in `viraal.py`. Nu tellen ook de extra aanleiding en reactie mee bij beide controles, met een test.
- [x] Cijfers per lengte: clips van 35 tot 45 en 45 tot 60 seconden apart, nu clips tot 60 seconden kunnen worden.
- [x] De beste lengte werd gekozen op het percentage dat bleef kijken. Dat is bij korte clips vanzelf hoger, dus kort won altijd. Nu telt het aantal weergaven per platform, pas bij 8 clips per lengte en een verschil dat groter is dan toeval. De cijfers tonen ook de gekeken seconden.
- [ ] Nakijken na de eerste stream met deze versie: hoe lang worden echte clips, en zijn de langere ook beter?
- [ ] Zelfde soort scheefheid bij hooktekst, zoom, clipstijl en opmaak: voor Instagram schat Kliplab "bleef kijken" als kijktijd gedeeld door cliplengte. Een stijl of opmaak die vaak lange clips oplevert lijkt dan slechter, en Kliplab kiest die minder. Eerst nakijken met echte cijfers (`geleerd.json`), dan pas aanpassen, want dit stuurt het maken van nieuwe clips.
- [x] Twitch-clips: Kliplab maakte ook een openbare Twitch-clip van een moment dat je had afgekeurd. Nu niet meer. Keur je hem later toch goed, dan komt de Twitch-clip alsnog. Twitch-clips die er al staan blijven staan.
- [ ] Freddy: staat "Pas posten nadat ik een clip heb goedgekeurd" aan, dan maakt Kliplab van een nog niet gekeurde clip wel al een Twitch-clip (de uitzending verdwijnt na een tijdje van Twitch). Zo laten, of ook laten wachten?
- [x] Uitspraak die je eerst zelf moet horen: de telefoon liet daar niets van zien, dus je kon zo'n clip met een tik goedkeuren zonder het te weten. Nu staat er "Eerst goed luisteren" bij (zonder te zeggen wat).
- [x] Keurde je op de pc terwijl de clip-hulp bezig was, dan ging het tijdstip verloren. Was de telefoon vol, dan verdween de clip meteen bij Goed of Afgekeurd.
- [x] Twitch-clips: "Request rate limited" telde als fout van de clip, en na 3 fouten maakt Kliplab hem nooit meer. Op de pc 90 keer gebeurd sinds 20 december. Nu wacht Kliplab 20 seconden, en stopt anders tot de volgende posttijd.

- [x] Uitspraken die je eerst zelf moet horen (discriminatie, bedreiging, misbruik, privegegevens): zo'n clip gaat niet vanzelf online, ook niet met een hoge score. Kliplab verwijdert niets. Gevraagd door Freddy op 24 december.
- [x] Clips die al klaarstonden hadden die controle niet en gingen dus gewoon online. Gevonden op 28 december in een klaarstaande clip met label Goed. Nu beluistert de clip-hulp ze alsnog, een per ronde, eerst wat vanzelf online kan. Alleen als ondertitels aan staan.
- [x] Discriminerende scheldwoorden stonden voluit in de ondertitels, ook van nieuwe clips. Nu afgeplakt. "Homo" en "gay" als scheldwoord tellen mee bij de controle.
- [x] Nagekeken op 2 januari: 1.41.0 kijkt op de pc de klaarstaande clips na op uitspraken, kaart, menu en pauzescherm. Zes clips die daardoor Zwak werden zijn bekeken (16 december moment 09, 17 december moment 08, 09 en 10, 26 december 18-30 moment 03, 27 december moment 04): alle zes terecht, alleen kaart of pauzescherm.
- [x] Clips die al op YouTube stonden werden nooit op uitspraken nagekeken, terwijl ze nog bij *Beste clip voor TikTok* en bij een tweede poging op Instagram konden komen. Ook een clip die je eerst zelf moet horen kon na de test op Instagram bij TikTok komen. Nu niet meer, en Controle van de wachtrij noemt wat er al online staat.
- [ ] Een clip zonder `info.json` (31 clips van november) wordt niet beluisterd. Nakijken of die allemaal al gepost zijn; `gepost-v4.json` is vanuit de cloud niet te lezen.
- [ ] Tot een klaarstaande clip beluisterd is, kan hij nog online gaan (met opzet, anders staat de wachtrij na het bijwerken uren stil). Freddy: liever wachten tot alles beluisterd is?
- [x] Lukte het beluisteren 3 keer niet, dan ging de clip zonder controle online en zei Kliplab niets. Nu noemt Controle van de wachtrij die clips. Ze worden niet tegengehouden: dat hoort bij de keuze hierboven.
- [x] Clips van alleen het pauze- of startscherm van de stream ("Be right back", "Stream starting soon"). Op 26 december 3 stuks, waarvan een met score 100. Ze worden niet meer gemaakt, en klaarstaande worden Zwak.
- [x] Een startscherm in sierletters (kerstscherm "Starting soon", clip van 29 december moment 03, score 100) leest de tekstlezer niet. Bij nieuwe clips kijkt Kliplab nu ook of het beeld stilstaat terwijl er niemand te zien is. Zo'n clip wordt Zwak.
- [x] Die controle zag iemand die bijna stilzit aan voor "niemand te zien" (fout uit #85). En `webcam.py` vond de webcam dan niet: 5 van 7 nagebouwde beelden misten hem, nu 0 van 7.
- [x] Keuze van Freddy (30 december): staat het spel bijna stil en zijn jullie te zien, dan komt de webcam groot in beeld.
- [ ] Nakijken met een echte opname: de stille clips zijn nagebouwd uit klare clips. Is de grens (70% van de clip) goed gekozen?
- [ ] Klaarstaande clips worden daar niet op nagekeken: in een klare clip staat de webcam soms half in beeld, en dan zou een stil gesprek ten onrechte Zwak worden (gemeten op 74 echte clips). Freddy: keur 29 december moment 03 zelf af.
- [x] Nacht in Arma: de clip van 30 december moment 05 is 37 seconden bijna zwart, met een kleine webcam in de hoek, en toch Goed (score 55). De regel van 30 december keek alleen of het spel stilstaat, en een zaklamp beweegt. Nu telt bijna zwart ook, en komt de webcam groot. Is er ook niemand te zien, dan wordt de clip Zwak.
- [ ] Freddy: keur 30 december moment 05 af of maak hem opnieuw na het bijwerken. Klaarstaande donkere clips worden niet vanzelf aangepast (ook 22 december moment 08 en 26 december 18-30 moment 10).
- [ ] Vindt Kliplab geen webcam, dan telt de webcam mee als spelbeeld en ziet hij een zwart spel niet.
- [x] De landkaart werd te weinig herkend (30 december moment 07: hele clip kaart, gemeten 50%). De tekstlezer mist kleine of weinig plaatsnamen. Nu zoekt `beeld.py --kaart` ook naar het raster en de kleur van de kaart. Nagekeken op 63 echte clips: moment 07 is nu 94%, en geen enkel gewoon spelbeeld telt als kaart. Drie Top-clips bleken bijna alleen kaart: 15 december moment 02, 16 december moment 10 en 21 december 18-40 moment 07.
- [ ] Nakijken met een echte opname (niet de klare clip): herkent Kliplab de kaart daar net zo goed? Hier getest met klare clips en een nagemaakte opname.
- [ ] De kaart van GTA wordt niet herkend (1 december 01-19 moment 02, 7 december moment 08). Alleen doen als Freddy dat spel weer speelt.
- [ ] Freddy: keur 27 december moment 05 af of luister hem na. In de ondertitels staan discriminerende scheldwoorden voluit. Sinds 1.41.0 op de pc draait (2 januari) gaat hij niet meer vanzelf online. Hetzelfde geldt voor 30 november 00-32 moment 03 (GTA 6): daar kan het ook een stem uit de game zijn.
- [x] Freddy: Kliplab is bijgewerkt. De clips van 30 december zijn gemaakt met 1.35.2, en in alle 9 is de webcam goed gevonden.
- [x] Nagekeken op 2 januari: de tekstlezer van Windows leest het pauzescherm. 26 december 18-30 moment 03 ("Be right back", score 100) staat nu op Zwak.
- [ ] Het is een woordenlijst: hij mist wat de spraakherkenning verkeerd verstaat en begrijpt geen context.

- [x] Internet weg tijdens het uploaden naar YouTube: Kliplab begon bij de volgende posttijd opnieuw, ook als de video al helemaal binnen was. De clip kon dan dubbel online komen. Nu vraagt Kliplab eerst na wat er binnen is en stuurt alleen de rest.
- [x] Instagram gaf geen antwoord bij het plaatsen terwijl de Reel er al stond: Kliplab zette hem later nog een keer online. Nu kijkt hij eerst.
- [x] Elke mislukte upload telde als fout van de clip, ook bij een storing of een probleem met de inlog. Na 3 keer verdween de clip voorgoed uit de wachtrij. Nu telt een storing pas mee na 6 keer bij dezelfde clip.
- [ ] Clips die door een oude storing op "upload 3 keer mislukt" staan komen niet vanzelf terug: waarom het misging is niet bewaard. Freddy: kijk bij Clips > Overgeslagen en post ze zelf.
- [x] Blijft het internet na het uploaden langer dan ongeveer 7 minuten weg, of gaat de pc precies dan uit, dan wist Kliplab niet of de video er stond. Nu bewaart Kliplab het adres van de upload (versleuteld, 6 dagen) en vraagt YouTube de volgende keer eerst na. Zo'n clip gaat voor in de wachtrij.
- [x] TikTok: viel het antwoord weg, dan zei Kliplab "Mislukt" terwijl TikTok de video gewoon plaatste. Nu vraagt Kliplab het na. Sloot je het venster tijdens het verwerken, of duurde dat langer dan 15 minuten, dan vergat Kliplab de clip en bood de TikTok-ronde hem opnieuw aan. Nu wordt dat eerst nagekeken.
- [ ] Nakijken met echte accounts: het hervatten bij YouTube en de statusvraag bij TikTok zijn alleen getest met een nep-server.
- [x] Instagram: ging de pc uit precies tijdens het plaatsen, dan wist Kliplab bij de herkansing niet of de Reel er al stond en plaatste hij hem nog een keer. Nu bewaart Kliplab het nummer van de container en kijkt hij eerst na, ook als je zelf op Posten klikt. Kan hij het niet nakijken, dan plaatst hij niets.
- [x] Het nummer van een Reel werd alleen op bijschrift gezocht. Veel clips hebben dezelfde tekst, dus de cijfers konden bij de verkeerde clip komen. Nu telt het tijdstip mee.
- [x] Kliplab 1.26.0 is op 27 december om 12:31 uitgebracht zonder pull request 80 (bescherming tegen dubbele posts). #80, #81 en #82 zijn op 27 december om 18:46 samengevoegd.
- [ ] Freddy: met een Claude-sleutel gaat van elke nieuwe clip de uitgeschreven tekst naar Claude, ook als er iets van je privélijst in zit. Zo laten (het privacybeleid zegt het nu zo), of zulke clips overslaan bij Claude?
- [ ] Nakijken met een echt Instagram-account: het nakijken van een vorige poging is alleen getest met een nep-server.
- [x] Eerst testen op Instagram (1.28.0): een lege cijferlijst van Instagram telde als 0 weergaven, en na het koppelen van een ander account werd elke geteste clip voorgoed afgekeurd ("de Reel staat niet meer op Instagram"). Nu wacht Kliplab, zegt wat er is, en gaat de clip na 7 dagen gewoon door.
- [x] Twee clips van hetzelfde moment: haalde de ene de test op Instagram niet, dan telde hij niet meer mee en ging de andere alsnog online, naast de eerste. Nu houdt een clip die op Instagram staat het moment bezet.
- [ ] Freddy: #83 is op 28 december samengevoegd, maar zit nog niet in een uitgebrachte versie (1.28.0 is van 27 december). De eerste uitslagen komen op zijn vroegst op 30 december. Breng voor die tijd een nieuwe versie uit.
- [ ] Freddy: keur je een clip goed die de test op Instagram al niet haalde, dan gaat hij toch niet vanzelf naar YouTube (met de hand kan wel). Zo laten, of telt jouw goedkeuring dan zwaarder?
- [ ] Nakijken na de eerste week testen: oude Reels tellen mee met al hun weergaven, nieuwe met die van 3 dagen. De lat kan in het begin dus te hoog liggen, en dan gaat er weinig naar YouTube. Schuift vanzelf bij na 20 nieuwe Reels.
- [x] Een kapotte clip (OBS of de pc viel uit) stopte het maken van alle clips voorgoed: na 3 mislukte pogingen pauzeerde Kliplab tot je zelf `staand-mislukt.txt` weggooide. Dat stond alleen in het logboek. Nu gaat de rest door, en een echte storing (3 verschillende clips) wordt elk uur opnieuw geprobeerd.
- [x] Mislukte het geluid halen, momenten zoeken of knippen bij een opname, dan probeerde de clip-hulp het pas na een herstart opnieuw. Nu na 10 minuten, een uur en daarna elke 6 uur.
- [x] Waar het op vastloopt staat nu op Overzicht, bij Controle van de wachtrij en een keer op de telefoon (`Hulp\storingen.json`, zie `storingen.ps1`).
- [ ] Freddy: staat er op de pc nu een `staand-mislukt.txt` met 3 erin (Video's\Kliplab, map Hulp)? Dan maakt Kliplab op dit moment geen clips. Vanuit de cloud niet na te kijken.
- [x] Mislukt *Opnieuw maken* van een clip, dan staat de reden bij de clip in Kliplab en op de telefoon. Ging het wisselen mis, dan verdween de clip uit de wachtrij; nu komt de oude versie terug (29 december).
- [ ] Freddy: `wrangler deploy` in de map `server` na het samenvoegen, anders staat die reden alleen in Kliplab en niet op de telefoon.
- [x] Vanzelf bijwerken (1.31.0): stond het Kliplab-venster of OBS dagen open, dan kwam er nooit een nieuwe versie en stond dat alleen in het logboek. Na een dag staat de reden nu op Overzicht en een keer op de telefoon.
- [x] Instagram (#98, 720p) nagelopen: zegt Instagram pas na het uploaden dat verwerken niet lukte (status ERROR), dan kwam de kleinere versie er niet. Nu wel.
- [x] Een clip die wel op YouTube kwam en niet op Instagram, en die Kliplab niet meer probeert (3 keer mislukt, of na 3 dagen nog niet gelukt), stond nergens in Kliplab. Nu staat hij met de reden bij Controle van de wachtrij.
- [ ] Nakijken met het echte account: geeft Instagram die status ERROR echt bij zware clips? Alleen nagebootst. Gemeten is tot nu toe alleen de weigering tijdens het uploaden.
- [ ] Nakijken op de pc: vanzelf bijwerken is alleen nagespeeld, niet met een echte installatie op de pc van Freddy.
- [x] (Gedaan op 2 januari.) Freddy: de pc draaide op 28 december om 11:08 nog 1.25.0 (staat in `info.json` van de clips van 27 december). Vanzelf bijwerken zit er pas vanaf 1.31.0 in, dus de eerste keer moet met de hand. 1.31.0 en 1.35.0 stonden op 28 december om 23:30 nog niet bij de releases, 1.30.0 was de nieuwste.
- [x] In een clip van 27 december (moment 02) staat de webcam half in beeld en niet in een eigen vak: het kader is roze, en 1.25.0 zoekt alleen oranje. Nagekeken op 29 december: `webcam.py` van 1.35.2 vindt het roze kader in 4 van 4 geteste spelclips van die dag, en ook de grote webcam van het praatscherm.
- [x] (Gedaan op 2 januari.) Freddy: de clips van 29 december 22:40 zijn nog gemaakt met 1.30.0 (staat in `info.json`), terwijl 1.35.2 klaarstaat. In 4 van de 10 staat de webcam daardoor half in beeld. Werk Kliplab een keer met de hand bij; pas vanaf 1.31.0 gaat het vanzelf.

Nagelopen: 1.38.0 (#105, alles wat openstond samen), 30 december:

- [x] De chat-hook was alleen uit te zetten met `"ChatHook": false` in instellingen.json, en Kliplab gooide die regel weg zodra hij zijn eigen instellingen bewaarde. Dan las hij de chat weer mee. Nu een vinkje bij Viraal > Clip-recept, dat meteen werkt. `ClaudeModel` had dezelfde fout. Een test controleert nu dat elke instelling die het maken van clips leest ook bewaard blijft.
- [x] Chatberichten gingen alleen na 30 dagen weg zolang je live ging met de chat-hook aan. Nu elke dag, ook als hij uit staat.
- [x] README, SECURITY.md en het plaatje "Wat blijft op je pc" noemden de chat, de Reels op het tabblad TikTok en de Live-check via de server niet.
- [x] Versie 12 van het privacybeleid (pull request 21 van freed-cloud.github.io) is samengevoegd op 30 december.
- [ ] Freddy: namen van kijkers komen vanzelf in beeld en online. Zo laten (staat standaard aan), of pas nadat je de clip hebt gekeurd?
- [x] Was de clip-hulp langer dan 12 minuten bezig (geluid uit een grote opname halen, clips maken), dan stopte het meelezen van de chat terwijl je gewoon live was. Nu kijkt het meelezen zelf of je nog live bent en opneemt, en de clip-hulp kijkt ook tussen de stappen door.
- [x] Zocht Kliplab nog momenten in je vorige stream (sinds 1.40.0 tot een kwartier langer) en ging je dan live, dan begon het meelezen van de chat en het spraakcommando pas daarna. Nu kijkt Kliplab tijdens het zoeken elke 15 seconden.
- [x] Viel de momenten-zoeker om of bleef hij hangen bij het luisteren naar uitroepen (1.40.0), dan kwamen er van die stream geen clips, bij elke poging opnieuw. Nu zoekt Kliplab meteen nog een keer zonder luisteren, en stopt hij na een uur als het hangt. Het zoeken draait ook met lage prioriteit.
- [x] Hetzelfde gold voor geluid uit een grote opname halen, het beeld bekijken en knippen. Ook daar kijkt Kliplab nu elke 15 seconden of je live bent, met lage prioriteit. Blijft ffmpeg hangen, dan stopt Kliplab hem en probeert het later opnieuw.
- [x] Staande clips maken: Kliplab keek alleen na elke clip of je live bent, niet tijdens (een paar minuten). Nu ook tijdens de clip, elke 15 seconden. Blijft ffmpeg bij een staande clip hangen, dan stopt Kliplab hem na een uur; eerst stond de clip-hulp dan voorgoed stil.
- [ ] Nakijken op de pc: begint het meelezen van de chat binnen een minuut als je live gaat terwijl Kliplab nog clips maakt? Alleen getest met een korte testclip.
- [x] Zette je de chat-hook uit en paste je daarna een clip aan die al een chatbericht had, dan bleef dat bericht als gewone hooktekst staan. Nu krijgt de clip een gewone hooktekst.
- [x] Haalde je een chatbericht uit een clip (andere hook), dan kwam het bij de volgende aanpassing ("iets korter") terug, met de naam van de kijker. Nu blijft het weg, ook bij opnieuw maken vanaf de pc.
- [x] "Chatbericht weg" of "de naam van die kijker moet weg" begreep Kliplab niet bij het keuren. Nu wel, alleen voor die clip.
- [x] "Niet langer dan 30 seconden" en "begin bij 12 seconden" begreep Kliplab niet, en bij "het moment begint pas na 8 seconden" maakte hij de clip langer. Nu knipt hij het begin eraf. Bij "niet posten" wijst Kliplab op Afkeuren.
- [x] "Stop bij 25 seconden" en "begin bij 5 en stop bij 25 seconden" begreep Kliplab niet, en "stop na 25 seconden" haalde er een vast stukje af. Nu stopt de clip op die seconde en blijft het begin hetzelfde. Ook "zoom is goed maar te vaak" werkt.
- [x] Bij "ondertitels hoger" en "webcam half in beeld" zegt Kliplab nu wat wel kan.
- [x] Koos je Opnieuw maken met alleen "top" of "ziet er goed uit", dan maakte Kliplab toch een andere versie. Nu blijft de clip zoals hij was, met uitleg erbij.
- [ ] Ondertitels hoger of lager zetten kan nog niet.
- [x] "Van 5 tot 25 seconden" werd een clip van ongeveer 25 seconden, en "vanaf 25 seconden is het saai" begreep Kliplab niet. "Van 10 tot 15 seconden is het saai" maakte er zelfs een clip van 15 seconden van. Nu houdt hij het stuk dat je noemt, stopt hij waar het saai wordt, en knipt hij eraf wat voor "pas vanaf 8 seconden wordt het leuk" zit.
- [ ] Een stuk uit het midden halen ("van 10 tot 15 seconden eruit") kan nog niet. Kliplab zegt dat nu eerlijk en noemt wat wel kan.
- [ ] Nakijken op de pc: het meelezen is niet getest met een echte Twitch-chat.

## 3. Afwerking

- [x] README, SECURITY.md en het plaatje "Wat blijft op je pc, wat gaat online" noemden Clips keuren op je telefoon niet. De README zei zelfs dat alleen geposte clips online gaan. Nu staat erin wat er naar de server gaat en wanneer het weer weg is. De bron van het plaatje staat in `docs/img/bron`.
- [x] README: map `server` en `npm test` stonden niet bij Voor ontwikkelaars.
- [x] Keuren uitzetten liet de voorvertoningen op de server staan (tot 80), en de telefoon toonde clips waarvan de knoppen niets meer deden. Nu haalt de clip-hulp eerst de laatste keuzes op en daarna de clips van de server. De keuringen blijven op de pc; weer aanzetten stuurt de clips opnieuw. Getest in CI (PowerShell), niet op de echte pc.
- [x] Plaatje "Zo werkt Kliplab": stap 4 zei "De beste gaan eerst" en "zwakke clips wachten tot jij kiest". Nu: zwakke clips gaan niet vanzelf online, en stap 5 zegt per game de nieuwste stream eerst. De bron staat in `docs/img/bron/hoe-het-werkt.html`.
- [ ] Onderaan het plaatje staat "gratis voor Windows 10 en 11". Volgens `server/README.md` is de basis gratis en vragen alleen betaalde uitbreidingen een abonnement. Freddy: laten staan of "gratis basis" maken?
- [x] Plaatje "Zo ziet een Kliplab-clip eruit": Chaos beloofde "zoom met een schok en 1 seconde slow motion", maar zooms glijden (geen schok) en slow motion komt alleen zonder webcam. "Game eronder: korte zooms op het hoogtepunt" klopte niet voor clips met webcam: dan zoomt de webcam, niet het spel. Opnieuw gemaakt, bron in `docs/img/bron/clip-opbouw.html`. Indeling, hooktekst, voortgangsbalk (alleen Pro) en de andere stijlen kloppen met `maak-staand.ps1`.
- [x] Teksten met menupaden nagelopen na 1.25.0 (minder knoppen). Meldingen noemden knoppen die niet meer bestaan ("YouTube instellen", "Muziek eronder", Posten > ...). Een test in `tests/Run-Tests.ps1` controleert nu elke verwijzing als `Instellingen > Koppelingen` tegen het echte venster.
- [x] Bij het vinkje Ondertitels en in de README stond een download van 0,5 GB. Sinds 1.22.0 is dat het grote spraakmodel van ongeveer 1,6 GB.
- [x] Met de hand nagelopen op 2 januari: alle zinnen met "klik op" in de app vergeleken met de knoppen. Vier klopten niet (pauze, en drie over OBS) en zijn verbeterd.
- [ ] Losse knopnamen zonder `>` (zoals "klik op OBS koppelen") controleert die test niet.
- [x] Na #77 (kijken naar de webcam, drie opmaken) klopten README, het plaatje "Zo ziet een Kliplab-clip eruit" en de releasetekst van 1.26.0 niet meer. In SECURITY.md staat nu dat het zoeken naar gezichten op de pc gebeurt.
- [ ] Bij Filmisch met opmaak "heel streambeeld" komen er geen zwarte balken (die zouden de webcam afdekken). Freddy: op de eerste echte clips kijken of dat er goed uitziet.
- [ ] De drie opmaken en de webcam-momenten zijn alleen met testbeelden nagekeken, niet met een echte clip van Freddy en Anne.

## 4. Verhaal op Instagram (1.29.0)

- [x] Een uur voor de starttijd een verhaal vanzelf op Instagram (zonder link, dat laat Instagram een app niet toe), bij live gaan een tweede verhaal als plaatje naar de telefoon om zelf te delen met de linksticker. Eigen foto's en clipbeelden om en om. Aanzetten bij Instellingen > Koppelingen > Verhaal op Instagram.
- [x] Verhaal vooraf kon dubbel online komen (clip-hulp start opnieuw tijdens het plaatsen, of Instagram geeft geen antwoord). Nu niet meer.
- [x] Lukt een verhaal niet, of kan Kliplab niet zien of je live bent, dan staat de reden op Overzicht en een keer op de telefoon.
- [x] Een eigen foto die niet te lezen is werd steeds opnieuw gekozen. Nu neemt Kliplab de volgende.
- [x] Stond de clip-hulp uit tussen een uur en 5 minuten voor de start (of was hij te lang bezig met clips), dan kwam er geen verhaal en zei Kliplab dat niet. Nu staat het op Overzicht en een keer op de telefoon. Ook een ontbrekende ffmpeg of een starttijd die niet te lezen is staat daar nu, en niet meer elke minuut in het logboek.
- [ ] Nakijken op de pc: het venster Verhaal op Instagram is niet bekeken (de tests openen het niet). Staan de vinkjes, het tijdvak en de knoppen goed, ook met grotere letters in Windows?
- [ ] Nakijken met het echte account: plaatsen als verhaal is alleen nagebootst getest. Instagram laat het alleen toe bij een zakelijk account. Welk soort account heeft playingparentsnl?
- [ ] Nakijken: komt het plaatje als bijlage aan in de ntfy-app op de telefoon, en is delen naar Instagram vandaar makkelijk genoeg?
- [ ] Beter: het live-verhaal in de Kliplab-app op de telefoon tonen met een knop Delen (dan hoeft ntfy niet). Vraagt een wijziging aan de server.
- [ ] De starttijd staat los van de Twitch-planning. Kan Kliplab die bij Twitch ophalen (vraagt een nieuw adres op de server)?
- [ ] Het verhaal vooraf gaat ook online op een avond dat er niet gestreamd wordt. Freddy: dagen kiezen in het venster, of een knop "vanavond niet"?
- [x] Geen internet op het gekozen tijdstip: Kliplab probeerde het verhaal vooraf maar een keer. Nu elke 10 minuten, tot vlak voor de start.
- [x] Was je al live op het gekozen tijdstip, dan kwam "Vanavond live" toch online. Nu niet meer.
- [ ] Alleen het hoofdkanaal. Extra kanalen hebben een eigen Instagram-koppeling maar krijgen nog geen verhaal.
- [ ] Het plaatje heeft een vaste stijl. De thema's per kanaal en de feestdagen (events) gebruikt het nog niet.
