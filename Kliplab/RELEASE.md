**Kliplab** maakt van je Twitch-stream automatisch korte clips en zet ze op YouTube Shorts, TikTok en Instagram Reels.

**Installeren:** download `Kliplab-Setup.exe` hieronder en dubbelklik. Geen beheerdersrechten nodig. Een eerdere versie van Kliplab wordt netjes bijgewerkt; je instellingen en koppelingen blijven staan.

**Nieuw sinds 1.41.0: een nieuwe game streamen**
- *Kliplab noemt de game:* speel je iets dat nog niet in je lijst staat, dan zegt de melding welke game er op Twitch stond. Bij *Clips > Aanpassen > Game kiezen* zet je hem er met een klik bij, of je typt zelf een naam bij *Andere game*.
- *Verkeerde game?* Kies je bij een clip een andere game, dan vervangt Kliplab de oude hashtag. Geldt je keuze voor de hele stream, dan gaat die voor wat er op Twitch stond.
- *Twitch vergeten om te zetten?* Kliplab leest na je stream ook wat de game zelf in beeld zet. Is dat duidelijk een andere game dan op Twitch stond, dan verbetert Kliplab de hashtag en krijg je daar een melding van. Clips waar de verkeerde game ook in de hooktekst staat, worden opnieuw gemaakt. Werkt nu voor League of Legends, Arma Reforger en GTA 6. Bij andere games, of als er weinig tekst in beeld kwam, kies je de game zelf.

**Nieuw sinds 1.41.0: welke clips brengen mensen naar je stream?**
- *Kijklink voor in je bio:* bij *Instellingen > Koppelingen > Twitch-clips* kopieer je voor Instagram, TikTok en YouTube een eigen link naar je Twitch-kanaal. Kliplab telt hoe vaak erop geklikt wordt en hoeveel nieuwe volgers je op Twitch krijgt.
- *Kliplab leert ervan:* geen enkel platform vertelt per clip wie er doorklikt. Kliplab vergelijkt daarom welke clips bekeken werden in de dagen dat er meer mensen kwamen. Het blijft een schatting en telt pas mee vanaf 20 kliks en volgers over 10 dagen. Je ziet het op het tabblad *Viraal*.
- *Lange clips eerlijk vergeleken:* een lange clip wordt vanzelf voor een kleiner deel bekeken. Hooktekst, zoom, clipstijl en opmaak met vaak lange clips leken daardoor slechter. Kliplab rekent de lengte er nu uit, en kiest pas een winnaar als het verschil waarschijnlijk geen toeval is.

**Ook verbeterd sinds 1.41.0: het spraakcommando valt niet meer stil**
- *Te korte replaybuffer:* staat die in OBS op 20 seconden, dan kan de clip geen 30 seconden worden. Kliplab zegt dat bij het vinkje. Zet hem in OBS op 40 seconden.
- *Werkt het luisteren niet?* Dan staat dat op Overzicht en krijg je een melding, bijvoorbeeld als de microfoon niet opengaat. Valt OBS net weg als je het zegt, dan probeert Kliplab het nog 25 seconden en hoor je anders de lage toon.
- *Wie praat er:* ook clips die je met je stem maakt gebruiken nu de losse microfoons.

**Ook verbeterd sinds 1.41.0: een storing bij het luisteren kost je geen clips meer**
- *Luisteren naar uitroepen mislukt?* Dan kwamen er van die stream geen clips. Nu kiest Kliplab dan op het geluid alleen.
- *Meteen klaar als je live gaat:* was Kliplab nog bezig met je vorige stream, dan begonnen het meelezen van de chat en het spraakcommando pas als dat klaar was. Nu kijkt Kliplab tussendoor elke 15 seconden of je live bent.

**Ook verbeterd sinds 1.41.0: teksten staan niet meer over elkaar**
- "17 seconden eerder..." komt nu onder de hooktekst, ook als die twee regels lang is. Je @kanaalnaam staat niet meer door de voortgangsbalk heen. Geldt voor clips die je daarna maakt.

**Ook verbeterd sinds 1.41.0: clips die al online staan worden ook nagekeken**
- Kliplab beluistert nu ook clips die al op YouTube staan op mogelijk discriminerende uitspraken, bedreiging, misbruik en privégegevens. Een per keer, als er verder niets te doen is en alleen als ondertitels aan staan. Vindt het iets, dan staat dat bij *Controle van de wachtrij*. Kliplab haalt zelf niets weg.
- Zo'n clip, en een clip die je eerst zelf moet horen, stelt Kliplab niet meer voor bij *Beste clip voor TikTok*.

**Ook verbeterd sinds 1.41.0: staat posten op pauze, dan zie je dat meteen**
- Zet Kliplab het posten op pauze (bijvoorbeeld omdat YouTube een video op privé zette), dan staat dat nu direct op Overzicht en bij *Controle van de wachtrij*. Eerst pas na een dag.
- *Verder posten* staat nu in het menu van de knop *Automatisch: op pauze*. Eerst moest je posten uitzetten en weer aanzetten.

**Ook in 1.41.0: zeg "Kliplab, clip dat" en je hebt een clip**
- *Tijdens je stream:* zeg "Kliplab, clip dat" en de laatste 30 seconden worden een clip. Het commando zelf valt eraf. Daarna gaat hij dezelfde weg als je andere clips: staande versie, titel, keuren en posten.
- *Aanzetten:* vinkje *Spraakcommando* bij *Instellingen > Deze pc*. Het staat uit tot je het zelf aanzet. De eerste keer haalt Kliplab ongeveer 55 MB op.
- *Je hoort of het lukte:* twee oplopende piepjes is gelukt, een lage toon is niet gelukt. Hoor je niets, dan verstond Kliplab je niet: zeg het nog een keer.
- *Replaybuffer:* Kliplab zet die in OBS zelf aan als hij in OBS is ingesteld (*Instellingen > Uitvoer > Replaybuffer*). Dan is de clip er meteen. Zonder replaybuffer komt de clip na de stream uit je opname.
- *Privacy:* Kliplab luistert alleen als je streamt of opneemt, met de microfoons die in OBS staan. Alles gebeurt op je eigen pc: er wordt geen geluid bewaard of verstuurd. Werkt zonder Claude.
- *Goed om te weten:* met harde gamegeluiden door je microfoon verstaat Kliplab het minder vaak. Praat dan wat dichter bij de microfoon.

**Ook nieuw sinds 1.35.2 (1.40.0): Kliplab luistert beter en weet wie er praat**
- *Elke microfoon apart:* hebben jullie elk een eigen microfoon in OBS? Kies dan *Onderhoud > Microfoons apart opnemen (wie praat er)* en vul de namen in. OBS neemt elke stem voortaan ook los op, zonder spelgeluid erdoorheen. Kliplab verstaat jullie dan apart. Je stream zelf verandert niet. Geldt voor opnames die je daarna maakt.
- *Eigen kleur per persoon:* zijn er twee of meer microfoons ingesteld, dan krijgt iedereen in de ondertitels een eigen kleur, en praten twee mensen nooit in een en dezelfde regel. Andere stemmen, zoals Discord, blijven wit.
- *Twee keer luisteren bij twijfel:* is Kliplab niet zeker van een zin, dan luistert een tweede spraakmodel mee. Komt dat op iets heel anders uit, dan laat Kliplab de zin weg. Het maken van een clip duurt daardoor soms langer.
- *Momenten kiezen op wat je roept:* bij het zoeken naar momenten luistert Kliplab nu ook naar uitroepen zoals "nee!", "wat?!" en "oh mijn god". Het zoeken duurt daardoor hoogstens een kwartier langer.
- *Je eigen woorden als hooktekst:* een korte, sterke zin die heel zeker goed verstaan is, kan nu ook de hooktekst zijn. Kliplab meet of die soort meer weergaven haalt en kiest hem alleen vaker als dat zo is.
- *Verbeter een woord en Kliplab onthoudt het:* typ bij het keuren "het is Tadek, niet Tarek". Een naam geldt voortaan voor alle clips, een gewoon woord alleen voor die clip. Vergist? Typ het andersom.
- Neemt OBS op in dezelfde kwaliteit als je stream, dan past er maar een geluidsspoor in. Kliplab zegt dan wat je in OBS moet omzetten.
- Spraakherkenning blijft fouten maken, vooral als jullie door elkaar praten. Alles gebeurt op je eigen pc, zonder Claude en zonder betaalde dienst.

**Ook nieuw in 1.39.0: kies zelf hoe laat je verhaal op Instagram komt**
- *Eigen tijdstip:* bij *Instellingen > Koppelingen > Verhaal op Instagram* vul je nu naast je starttijd ook in hoe laat het verhaal geplaatst wordt. Tot nu toe was dat altijd een uur voor je start; zolang je niets verandert blijft dat zo. Het mag van 15 minuten tot 18 uur voor je start, op dezelfde dag.
- *Je ziet wat er gebeurt:* na *Opslaan* staat er wanneer het volgende verhaal komt. Is het gekozen tijdstip vandaag al voorbij en moet je stream nog beginnen, dan komt het verhaal er meteen op.
- *Geen dubbel verhaal:* verander je je starttijd nadat het verhaal er al op staat, dan komt er voor die stream geen tweede.
- Je pc moet op dat tijdstip aan staan. Staat hij dan uit, dan komt het verhaal er alsnog op zodra hij aan gaat, tot 5 minuten voor je start.
- *Geen internet op dat moment?* Dan probeert Kliplab het elke 10 minuten opnieuw, tot vlak voor je start.
- *Al live?* Begin je eerder dan gepland, dan komt er geen verhaal meer dat je straks live gaat. Je krijgt wel gewoon het verhaal voor als je live bent.

**Ook nieuw in 1.38.0: Kliplab snapt wat je bij een clip typt, en doet het ook**
- *Typ zoals je praat:* bij het keuren kun je gewone zinnen typen, ook met typefouten. "Dit filmpje is maar 30 seconden maar dit moment duurde later" betekent nu: maak hem langer. Eerder herkende Kliplab alleen vaste woorden, en dan gebeurde er niets met je tekst.
- *Seconden tellen mee:* "maak er 45 seconden van", "haal de eerste 3 seconden eraf", "stop bij 25 seconden", "van 5 tot 25 seconden", "vanaf 25 seconden is het saai" of "10 seconden langer" doet Kliplab precies zo, op een seconde of wat na. Een stuk uit het midden halen kan nog niet; dat zegt Kliplab dan ook.
- *Echt langer:* is het stukje video van de clip te kort, dan knipt Kliplab een groter stuk uit de hele opname van die stream. Is de opname weg, dan maakt hij de clip zo lang als kan en zegt hij waarom het niet langer werd.
- *Volgt het gesprek:* Kliplab luistert waar een gesprek over gaat, waar dat onderwerp begint en waar het klaar is. Typ je alleen "langer", dan wordt de clip zo lang als het onderwerp duurt (hoogstens 60 seconden), met de conclusie erbij. Nieuwe clips stoppen ook waar het onderwerp klaar is, als dat er vlakbij ligt.
- *Denkt zelf na:* typ je alleen "saai filmpje" of "kan beter" en kies je *Opnieuw maken*, dan zoekt Kliplab zelf wat er beter kan: een traag begin of een saaie staart eraf, het gesprek afmaken, of een sterker stuk vlakbij. Je krijgt een andere versie met een andere stijl en hooktekst, en ziet wat hij veranderde. Zat er niets beters in, dan zegt hij dat.
- *Je ziet wat er gebeurd is:* bij de nieuwe versie staat jouw opmerking met eronder bijvoorbeeld "Gedaan: van 30 naar 48 seconden". Begrijpt Kliplab iets niet of kan het niet, dan staat dat er eerlijk bij, met een voorbeeld van hoe het wel kan. Op je telefoon zie je dit zodra ook de Kliplab-server is bijgewerkt.
- Kliplab begrijpt niet elke zin en raadt het begin en eind van een onderwerp niet altijd goed. Werkt zonder Claude, alles op je eigen pc.

**Ook nieuw in 1.38.0: het chatbericht waar je op reageert komt in beeld**
- *Reageer je op je Twitch-chat?* Dan staat dat bericht in de clip, op de plek van de hooktekst: de naam in de kleur van de kijker, de tekst wit, de hele clip lang. De kijker ziet meteen waar het over gaat.
- *Alleen als het klopt:* Kliplab kiest een bericht dat vlak voor of tijdens de clip kwam en waar je het ook echt over hebt. Is er geen bericht dat past, dan krijgt de clip de gewone hooktekst.
- *Wat niet in beeld komt:* bots, opdrachten zoals !discord, links, grove berichten, alles van je privélijst en je eigen berichten.
- *Meelezen:* Kliplab leest de chat alleen mee als je live bent, zonder in te loggen. De berichten blijven op je pc en gaan na 30 dagen weg. Uitzetten kan bij *Viraal > Clip-recept* met het vinkje *Chatbericht in beeld*; het meelezen stopt dan binnen een paar minuten.
- *Eruit halen:* typ bij het keuren "chatbericht weg", of vraag om een andere hook. Dan komt de gewone hooktekst terug, en het bericht komt bij een volgende aanpassing van die clip niet meer terug. Werkt zonder Claude.

**Ook nieuw in 1.38.0: gebeurt er niets in het spel, dan komen jullie groot in beeld**
- *Staan jullie stil te praten in het spel?* Dan maakt Kliplab de clip met de webcam groot en het spel klein eronder. Vraag je bij het keuren om een andere opmaak, dan gaat dat voor. Geldt voor nieuwe clips.
- *Is het nacht in het spel?* Dan is er op een telefoon vaak alleen zwart te zien. Ook dan komt de webcam groot in beeld. Is er ook niemand te zien, dan wordt de clip Zwak en gaat hij niet vanzelf online.
- *Bijna de hele clip op de landkaart?* Kliplab herkent de kaart van Arma Reforger nu ook als er weinig plaatsnamen op staan. Zo'n clip wordt Zwak. Clips die al klaarstaan worden vanzelf nagekeken; zelf goedkeuren kan altijd, en clips die je zelf knipt met F9 blijven zoals ze zijn.

**Ook nieuw in 1.38.0: titels en onderschriften die een onbekende kijker iets zeggen**
- *Geen nietszeggende titels meer:* een zin uit de clip wordt alleen nog titel als het een uitroep of vraag is, of als er een sterk woord in zit. Anders krijgt de clip een titel die past bij het soort moment. Geen "(deel 4)" meer achter een titel.
- *Voor wie zijn je clips?* Bij *Instellingen > Jullie kanaal* staan twee nieuwe vakken: voor wie je clips zijn, en de woorden waarop je kijkers zoeken. Gebruik je een Claude-sleutel, dan komen die terug in het onderschrift. Vul je niets in, dan verandert er niets.

**Ook nieuw in 1.38.0: Kliplab leert wat kijkers vasthoudt**
- *Hoe lang kijken ze?* Kliplab haalt nu per Reel op hoeveel procent binnen 3 seconden wegswipet. Van YouTube komt de kijklijn: hoeveel mensen er na 3 seconden en aan het eind nog kijken, en waar ze afhaken. YouTube en Instagram geven dit alleen als een clip genoeg weergaven heeft, en de cijfers lopen tot 2 dagen achter. TikTok geeft apps geen kijktijd.
- *Waar gaat het mis?* Bij je laatste clips staat in gewone taal of het aan het begin lag, aan het verhaal erna, of dat de clip aan weinig mensen is getoond. Kliplab vergelijkt met je eigen andere clips.
- *Wie kijkt er?* Leeftijd, geslacht en land van je kijkers. Instagram geeft dit pas vanaf 100 volgers; tot dan staat er waarom het ontbreekt. Het zijn alleen totalen, nooit wie iemand is.
- *Drie openingen:* Kliplab wisselt af tussen eerst een stukje hoogtepunt, direct in de actie, en je gezicht groot in beeld. De opening die de meeste mensen vasthoudt komt vanzelf vaker terug. De andere twee blijven af en toe meedoen. Begint een clip direct in de actie, dan is hij soms korter omdat de aanloop eraf is.
- *Sneller leren met weinig weergaven:* Kliplab wacht niet meer tot er genoeg clips zijn, maar schuift stap voor stap op naar wat beter werkt. Eén uitschieter kan niet bepalen wat er gemaakt wordt.
- *Leren van hookteksten werkt nu ook zonder Claude.* Clips zonder Claude kregen geen soort hooktekst mee, dus daar leerde Kliplab niets van. Er zijn nieuwe hookteksten per soort moment.
- *Betere momenten:* halen bij jou bijvoorbeeld lachbuien meer weergaven dan gesprekken, dan zoekt Kliplab daar meer van en krijgen ze een hogere viraal-score.
- *Waar vind je het?* Bij *Viraal > Wat werkt bij jouw kijkers*, bij *Cijfers nu ophalen* en in het weekrapport op je telefoon. Er zijn geen nieuwe knoppen. Werkt zonder Claude, en elk kanaal leert van zijn eigen clips.

**Ook nieuw in 1.38.0: je beste Reels voor TikTok uitkiezen op je telefoon**
- *Tabblad TikTok in de app:* in de app waarin je clips keurt staan nu ook je 10 best bekeken Reels die nog niet op TikTok staan. Per clip zie je hoe vaak hij bekeken is en hoeveel beter dat is dan je middelste Reel. Kies *Naar TikTok* of *Overslaan*.
- *Elke clip krijgt een eigen TikTok-versie* met een nieuwe hooktekst in beeld en een nieuwe titel. Het moment en de stijl blijven, want die deden het goed. Je ziet precies de versie die naar TikTok gaat. De eerste keer duurt het even voor ze er staan, want je pc maakt ze een voor een. Lukt het niet (bijvoorbeeld omdat het origineel weg is), dan staat de gewone clip er.
- *Vast postmoment:* elke dag een melding op je telefoon op het uur waarop je Reels het meest bekeken worden, als er iets klaarstaat. Kliplab leert dat uur uit je eigen Reels; tot er genoeg zijn is het je beste posttijd. Je pc hoeft op dat moment niet aan te staan. *Meldingen op je telefoon* moeten aan staan.
- *Daarna:* je pc stuurt de clip binnen een paar minuten naar je TikTok-inbox (staat je pc uit, dan zodra hij aan gaat). In de app kopieer je de tekst en open je TikTok om hem te plaatsen.
- *Instagram bepaalt de volgorde,* ook op *Overzicht* op je pc. YouTube telt alleen voor clips zonder cijfers van Instagram. Een clip die de test op Instagram haalt, staat er meteen bij.
- *Bedacht?* *Toch weer kiezen* haalt een overgeslagen clip terug. Is je TikTok-inbox vol (5 video's), dan wacht je keuze tot er plek is.
- Werkt als *Clips keuren op je telefoon* aanstaat en TikTok gekoppeld is. Werkt zonder Claude.

**Ook nieuw in 1.38.0: de Live-check kijkt ook naar je titel en labels op Twitch**
- *Steeds dezelfde titel:* staat dezelfde titel ook boven je vorige twee of meer streams, dan zegt de Live-check dat voor je live gaat. Ook als je titel of categorie leeg is.
- *Labels die kijkers tegenhouden:* staat er een label voor drugs, geweld, seksuele inhoud of gokken aan, dan zie je dat. Twitch zet je dan niet op de voorpagina en nieuwe kijkers krijgen eerst een waarschuwing. Klopt het label, laat het dan staan: de volgende keer is het alleen nog een mededeling.
- *Kliplab verandert niets op Twitch* en vraagt alleen openbare gegevens op. Je kanaalnaam moet ingevuld zijn bij *Instellingen*. Werkt zonder Claude.

**Ook in 1.35.2: TikTok-lijst en Instagram-weergaven**
- *Geen toestemming voor je Instagram-weergaven?* Dat stond alleen in het logboek. Nu staat het op *Overzicht*, bij *Controle van de wachtrij*, op de TikTok-kaart en een keer op je telefoon, met wat je moet doen.
- *Niet afgemaakt in TikTok:* een clip die je naar je TikTok-inbox stuurde en niet afmaakte, verdween uit de lijst. Na een week staat hij er weer, met uitleg. Staat hij toch al op TikTok, dan stuurt Kliplab hem niet nog een keer.
- *Inbox vol?* Heb je clips net afgemaakt in de TikTok-app, dan ziet Kliplab dat nu meteen. Eerst kon dat een uur duren.
- *Wisselen van kanaal* kan niet meer tijdens het versturen naar TikTok. De clip werd anders bij het verkeerde kanaal afgevinkt.
- *Verhaal op Instagram:* lukt plaatsen niet, dan staat de reden ook op Overzicht. Is een eigen foto niet te lezen, dan neemt Kliplab de volgende.

**Ook in 1.35.2: lange clips komen weer op Instagram**
- *Clips van rond een minuut:* Instagram geeft het verwerken na ongeveer een halve minuut op en weigerde zo'n clip elke keer. Lukt het twee keer niet, dan stuurt Kliplab nu een kleinere versie (720p, 30 beelden per seconde). Clips die gewoon lukken blijven in volle kwaliteit.
- *Ook als je zelf post:* bij *Posten naar Instagram* probeert Kliplab het nu op dezelfde manier opnieuw.

**Ook in 1.35.2: je hoort het als bijwerken niet kan**
- *Staat het Kliplab-venster of OBS altijd open?* Dan werkte Kliplab zichzelf nooit bij en zag je dat nergens. Kan het na een dag nog steeds niet, dan staat de reden op *Overzicht* en krijg je een keer een melding op je telefoon.
- *Begon je net te streamen tijdens het downloaden?* Dan probeert Kliplab het daarna elke 10 minuten opnieuw, in plaats van pas na 6 uur.

**Ook in 1.35.2: een kapotte clip houdt de rest niet meer tegen**
- *Een beschadigde clip* (bijvoorbeeld omdat OBS of de pc uitviel) stopte het maken van alle clips, voorgoed. Nu gaan de andere clips gewoon door en probeert Kliplab de kapotte later nog eens.
- *Volle schijf of iets anders mis?* Dan probeert Kliplab het vanzelf opnieuw, ook bij hele opnames. Eerst gaf hij na een mislukte poging op tot je hem opnieuw startte.
- *Je ziet wat er misgaat:* op Overzicht bij *Waar staat het systeem?*, bij *Controle van de wachtrij* en een keer op je telefoon (als meldingen aan staan). Ook als er uit een stream geen clips komen omdat je microfoon niet te horen was.

**Ook in 1.35.2: je ziet waarom een nieuwe versie er niet komt**
- *Hook wisselen, Effecten minder of Opnieuw maken lukt niet?* Dan staat de reden bij de clip, in Kliplab en op je telefoon. Eerst stond de clip gewoon weer bij *Te keuren*, zonder uitleg. Kliplab probeert het nu 3 keer.
- *Je clip blijft in de wachtrij:* ging het wisselen op het laatste moment mis (bijvoorbeeld door een volle schijf), dan was de oude versie al weg. Nu zet Kliplab die terug, met je eigen titel en tekst.

**Ook in 1.35.1: lange, harde reacties worden niet meer overgeslagen**
- *Ook een lage stem telt:* Kliplab zocht bij lachen en gillen vooral naar hoge stemmen en korte uitschieters. Wie twintig seconden lang hard lacht of schreeuwt met een lage stem, kwam daardoor te laag op de lijst. Nu zoekt Kliplab ook naar het stuk van de stream waar het langst hard gereageerd wordt, en wisselt die af met de korte uitschieters.
- *Gemeten op je eigen F9-clips:* van vijf momenten die zelf met F9 geknipt waren koos Kliplab er eerst een, nu twee. Per stream verandert een van de tien clips; de rest blijft gelijk. Werkt zonder Claude.

**Ook in 1.35.0: je webcam wordt gevonden bij elke streamoverlay**
- *Je gezicht weer in beeld:* Kliplab zocht de webcam aan het oranje kader. Met een andere overlay vond hij hem niet, en dan kreeg de clip alleen het spel, zonder jou. Nu zoekt Kliplab een gezicht dat steeds op dezelfde plek zit en de rand eromheen. De kleur, de vorm en de plek van het kader maken niet meer uit, ook niet als de webcam strak in een hoek staat.
- *Geen vergissingen met het spel:* een personage dat rondloopt of een plaatje in een menu telt niet als webcam. Een echt mens beweegt altijd een beetje, een plaatje niet.
- *Ook als je even wegkijkt:* de plek wordt per stream onthouden. Zit je in een clip niet recht voor de camera, dan gebruikt Kliplab de plek uit een andere clip van dezelfde stream.
- *Clips die al gemaakt zijn* veranderen niet vanzelf. Klik bij zo'n clip op *Opnieuw maken* om hem met je gezicht erbij te krijgen. Werkt zonder Claude.

**Ook in 1.33.0: ondertitels en namen die kloppen**
- *Je eigen namenlijst:* bij *Instellingen > Namen in ondertitels* typ je medespelers, kijkers en bijnamen, met een komma ertussen. Kliplab schrijft ze zoals jij ze typt. Verstaat het iets steeds verkeerd, zet dan "fout = goed" in de lijst, zoals "Tarek = Tadek".
- *Beter verstaan:* Kliplab gebruikt nu het grootste spraakmodel. Dat verstaat Nederlands met spelgeluid erdoor beter. Clips maken duurt daardoor langer, en de eerste keer haalt Kliplab eenmalig ongeveer 3 GB op. Lukt dat niet op je pc, dan gebruikt het vanzelf het vorige model.
- *Namen ook na 30 seconden:* Kliplab gaf je kanaal en games alleen mee voor de eerste 30 seconden geluid. Nu voor het hele stuk.
- *Liever niets dan onzin:* een zin die Kliplab zelf niet goed verstond, komt niet meer in beeld. In het logboek staat hoeveel zinnen dat waren.
- *Titels:* een zin met een naam die Kliplab niet kent, wordt geen titel meer. Werkt zonder Claude.

**Ook in 1.31.0: geen lege stoel meer, lichtere clips en Kliplab werkt zichzelf bij**
- *Geen lege stoel:* zit er in een clip niemand achter de webcam, dan krijgt de clip geen apart webcamvak meer. Je ziet alleen het spel, met de tekst erboven. Kliplab kijkt daarvoor naar het hele stuk; ben je maar even weg, dan blijft de webcam gewoon staan.
- *Filmisch maakt je gezicht niet meer donker:* de stijl Filmisch (Arma Reforger en andere rustige games) legde zijn kleur en donkere hoeken over het hele beeld, ook over de webcam. Dat gebeurt nu alleen nog op het spel, en zachter.
- *Donker spel wordt lichter:* is het spelbeeld in een Filmisch-clip donker (nacht, binnen), dan maakt Kliplab het lichter zodat je op een telefoon ziet wat er gebeurt. In het logboek staat dan dat het gedaan is.
- *Kliplab werkt zichzelf bij:* staat er een nieuwe versie klaar, dan installeert Kliplab die zelf, zonder vensters. Nooit terwijl je live bent, er een opname loopt of OBS open staat, nooit terwijl er gepost of een clip gemaakt wordt, en niet als het Kliplab-venster open staat (dan vraagt het venster het, zoals altijd). Daarna krijg je een melding op je telefoon dat het gelukt is.
- *Uitzetten kan:* *Instellingen > Deze pc > Kliplab vanzelf bijwerken*. Lukt het 3 keer niet, dan krijg je de gewone melding dat er een nieuwe versie klaarstaat.
- *Deze ene keer nog zelf:* vanzelf bijwerken werkt vanaf 1.31. Deze versie installeer je dus nog met de hand. Werkt zonder Claude.

**Ook in 1.30.0: je best bekeken clips met één klik naar TikTok**
- *Beste clip voor TikTok:* op *Overzicht* staat de clip die het op Instagram of YouTube het best doet en nog niet op TikTok staat, met de weergaven erbij. Klik op *Naar TikTok* en Kliplab stuurt de video naar je TikTok-inbox. Daarna staat de volgende clip klaar. Past een clip niet, dan klik je op *Overslaan*.
- *Afmaken in de TikTok-app:* je krijgt een melding van TikTok. Tik erop, plak de tekst en post. Die laatste stap in de TikTok-app moet van TikTok. Staan *Meldingen op je telefoon* aan, dan stuurt Kliplab de tekst mee; op Android zit er een knop *Tekst kopiëren* bij.
- *Vanzelf afgevinkt:* heb je de clip in TikTok gepost, dan ziet Kliplab dat en vinkt hij hem af.
- *Hoogstens 5 tegelijk:* TikTok staat 5 video's per 24 uur toe die nog niet afgemaakt zijn. Zit je daaraan, dan zegt Kliplab dat.
- *Koppel TikTok één keer opnieuw.* TikTok heeft de Kliplab-app goedgekeurd, dus je hebt geen eigen TikTok-app meer nodig en je clips zijn niet meer alleen voor jezelf zichtbaar.
- *Koppel Instagram ook één keer opnieuw.* Kliplab vroeg nooit toestemming voor de weergaven van je Reels, dus die ontbraken. Daardoor kon *Eerst testen op Instagram* ook niets meten.
- *Verse weergaven:* Kliplab haalt ze nu elke dag op in plaats van elke week. Werkt zonder Claude.

**Ook in 1.29.0: een verhaal op Instagram als je gaat streamen**
- *Een uur voor je starttijd* maakt Kliplab een verhaal ("Vanavond live" met de tijd) en zet het zelf op Instagram. Instagram laat een app geen linksticker of aftelsticker plaatsen, dus dit verhaal heeft geen link: er staat "Link in bio" op.
- *Ga je live,* dan krijg je een tweede verhaal ("Nu live") als plaatje op je telefoon. Dat deel je zelf op Instagram en dan plak je de linksticker naar je kanaal erop. Het adres staat in de melding.
- *De foto:* zet eigen foto's in de map *Kliplab verhaal > Eigen foto's* bij je Afbeeldingen. Kliplab wisselt ze af met een stilstaand beeld uit de sterkste clip van je laatste stream. Heb je geen van beide, dan krijgt het verhaal een effen achtergrond.
- *Niet elk beeld:* uit een clip die je hebt afgekeurd, die Zwak is, die je nog moet nakijken of waar iets van je privélijst in zit, haalt Kliplab geen beeld.
- *Aanzetten:* *Instellingen > Koppelingen > Verhaal op Instagram*. Daar vul je in hoe laat je meestal start. Het staat uit tot je het aanzet.
- *Lukt vanzelf plaatsen niet* (bijvoorbeeld omdat je geen zakelijk Instagram-account hebt), dan gaat ook dat plaatje naar je telefoon en staat de reden in het logboek.
- Voor het plaatje op je telefoon moeten *Meldingen op je telefoon* aan staan; het plaatje gaat via ntfy en is daar 3 uur op te halen. De gemaakte verhalen staan ook in *Kliplab verhaal > Gemaakt* en gaan na 7 dagen weg. Werkt zonder Claude, voor het hoofdkanaal.

**Ook in 1.29.0: de test op Instagram keurt geen goede clips meer af**
- *Geen cijfers is geen 0 weergaven:* heeft Instagram nog geen cijfers, dan wacht Kliplab en gaat de clip na 7 dagen gewoon door. Eerst werd hij afgekeurd.
- *Ander Instagram-account gekoppeld?* Dan keurt Kliplab de geteste clips niet meer af, maar zegt hij in het logboek dat je Instagram opnieuw moet koppelen.
- *Twee clips van hetzelfde moment:* haalt de ene de test niet, dan zet Kliplab de andere niet alsnog online. Hij staat bij *Overgeslagen* met de reden; zelf goedkeuren kan altijd.
- *Uitspraken in clips die al klaarstaan:* Kliplab controleerde alleen nieuwe clips op mogelijk discriminerende uitspraken, bedreiging, misbruik en privégegevens. Nu krijgen ook de clips die er al stonden die controle, als ondertitels aan staan: een per ronde, eerst wat vanzelf online kan. Zit er iets in, dan staat de clip bij *Clips > Te keuren* met de reden. Lukt het beluisteren niet, dan staat dat bij *Controle van de wachtrij*.
- *Discriminerende scheldwoorden* worden ook afgeplakt in de ondertitels van nieuwe clips, en "homo" of "gay" als scheldwoord telt mee bij de controle.
- *Geen clips van je pauzescherm:* een clip met vooral "Be right back" of "Stream starting soon" in beeld wordt niet meer gemaakt. Staat er al een klaar, dan wordt hij Zwak en gaat hij niet vanzelf online. Ook een startscherm in sierletters, zoals je kerstscherm, wordt bij nieuwe clips herkend: het beeld staat stil en jullie zijn niet te zien.
- *Keuren:* Kliplab begrijpt nu ook "slowmo weg", "eerste 5 seconden eraf", "laatste stuk mag weg" en "snellere start".

**Nieuw in 1.28.0: eerst testen, dan pas posten**
- *Nieuwe clips gaan eerst alleen naar Instagram.* Na 3 dagen telt Kliplab de weergaven en vergelijkt ze met je laatste 20 Reels. Hoort een clip bij het beste derde deel, dan gaat hij ook naar YouTube en komt hij in de lijst voor TikTok. De rest gaat niet vanzelf verder; met de hand posten kan altijd.
- *Je ziet hoe het ervoor staat:* bij *Clips* staat per clip of de test loopt, geslaagd is of te weinig weergaven kreeg, met de aantallen erbij.
- *De eerste 3 dagen* komt er minder of niets op YouTube, omdat de eerste tests dan nog lopen.
- *Proefreels vanaf 200 volgers:* dan plaatst Kliplab de test als proefreel, die Instagram eerst alleen toont aan mensen die je nog niet volgen. Staat Instagram dat niet toe, dan wordt het een gewone Reel.
- *Aan of uit:* knop *Automatisch posten* bij Clips, *Eerst testen op Instagram*. Staat aan als automatisch posten ook naar Instagram gaat en er minstens 5 Reels gemeten zijn. Geldt alleen voor clips uit streams en lange video's. Werkt zonder Claude.
- *Geen cijfers?* Lukt het meten 7 dagen niet, of lukt plaatsen op Instagram 3 keer niet, dan gaat de clip gewoon naar YouTube.

**Ook in 1.27.0: zeg bij het keuren wat er beter kan**
- *Tekstvak bij het keuren:* onder een clip bij *Clips > Te keuren*, en in de app op je telefoon, typ je als je wilt kort wat er anders moet. Bijvoorbeeld "te lang, ondertitels groter". Het gaat mee met de knop waar je daarna op klikt. Leeg laten mag altijd.
- *Kliplab leert ervan:* nieuwe clips worden meteen een beetje aangepast. Zeg je hetzelfde bij meer clips, dan wordt het sterker. Zeg je later het omgekeerde, dan heft het elkaar op.
- *Wat Kliplab begrijpt:* langer of korter, sneller beginnen of meer aanloop, eerder of later stoppen, meer of minder zoom, effecten en geluidseffecten, geen slow motion, grotere of kleinere ondertitels en hooktekst, webcam groter of juist het hele spelbeeld, en een andere hook.
- *Alleen dat aanpassen:* kies je *Opnieuw maken* met een opmerking erbij, dan blijven de stijl, de hook en de opmaak hetzelfde en verandert alleen wat je vroeg.
- *Je ziet wat hij begreep.* Kan Kliplab er niets mee, dan zegt hij dat en blijft je tekst bewaard. Wat hij van je onthoudt staat bij *Viraal > Wat werkt bij jouw kijkers*.
- Werkt zonder Claude. Je tekst blijft op je pc; keur je op je telefoon, dan staat hij bij de clip op de Kliplab-server tot die clip daar weg is.
- *Ondertitels:* een heel lang woord past nu altijd in beeld.

**Ook in 1.26.0: jij bepaalt wat privé blijft**
- *Privélijst:* zet bij *Instellingen > Privélijst aanpassen* namen, woorden en onderwerpen neer die niet online mogen. Kliplab vergelijkt wat er in elke clip gezegd wordt, de titel, de tekst en de hooktekst ermee. Zit er iets in, dan gaat de clip niet vanzelf online en staat hij bij *Clips > Te keuren*, met de reden.
- *Ook voor clips die al klaarstaan:* de clip-hulp beluistert ze een voor een, de nieuwste eerst. Tot een clip beluisterd is, wordt hij niet vanzelf gepost. Een woord dat je toevoegt geldt meteen voor alle clips in de wachtrij.
- *Namen die anders gespeld worden* maar hetzelfde klinken worden ook gevonden.
- *Blijft op je pc:* de lijst gaat nergens heen. Werkt zonder Claude. Heb je zelf een Claude-sleutel ingevuld, dan gaat de uitgeschreven tekst van een nieuwe clip wel naar Claude.
- *Eerst zelf luisteren:* ook een clip met een mogelijk discriminerende uitspraak, bedreiging, misbruik of privégegevens gaat niet vanzelf online. Keur je op je telefoon, dan staat bij zo'n clip dat je eerst goed moet luisteren.
- *Geen wachtrijscherm of landkaart als Top-clip:* een nieuwe clip met vooral het wachtrijscherm van een server wordt niet gemaakt, en een clip met bijna alleen de landkaart gaat niet vanzelf online.
- *Titels:* geen halve zinnen meer als titel, en meer scheldwoorden worden afgeplakt in de ondertitels.
- Kliplab gooit niets weg: goedkeuren of zelf posten kan altijd.
- *Kliplab zegt het zelf als er een dag niets gepost is*, met de reden: op Overzicht en een keer per dag op je telefoon (als meldingen aan staan).
- *Afgekeurd blijft afgekeurd*, ook als je Clips keuren op je telefoon daarna uitzet. Van een afgekeurde clip maakt Kliplab ook geen openbare Twitch-clip meer.
- *Titel of tekst veranderd?* Dan zie je dat ook op je telefoon, en je keuzes blijven staan als je keuren uit en weer aan zet.
- *Clips zo lang als het moment nodig heeft:* loopt het gesprek rond een lach of gil door, dan gaan de aanleiding en de reactie mee. Is het eromheen stil, dan blijft de clip kort. De langste clip kies je bij *Viraal > Clip-recept*: 35, 45 of 60 seconden (standaard 60). Geldt voor nieuwe streams.
- *Zoom op je webcam:* komen jullie bij elkaar of is er een grote reactie, dan groeit de webcam even vloeiend naar voren en gaat daarna weer terug. Hoogstens 3 keer per clip. Bij het hele streambeeld komt op het hoogtepunt de webcam naar voren, in plaats van een zoom op het midden die de webcam half afsneed.
- *Drie opmaken:* webcam boven en spel onder, het hele streambeeld, of de webcam groot. Kliplab kiest wat bij het moment past, wisselt af en leert uit je cijfers en je keuringen wat werkt. *Opnieuw maken* geeft een andere opmaak. Het zoeken naar gezichten en beweging gebeurt op je pc, zonder Claude. Geldt voor nieuwe clips.
- *Cijfers per lengte:* clips van 35 tot 45 en van 45 tot 60 seconden tellen nu apart. Kliplab vergelijkt lengtes op weergaven en gekeken seconden, niet meer op het percentage dat bleef kijken: dat is bij korte clips vanzelf hoger.
- *Hookteksten (met een Claude-sleutel):* Claude bedenkt er per clip meer, kraakt ze af als een kritische kijker en kiest de beste. Bij *Instellingen > Onderhoud > Reacties van kijkers* zet je hoe je kijkers praten.
- *Beeld op Overzicht:* nieuwe clips tonen meteen een scherp beeld. Tot nu toe mislukte dat bij elke nieuwe clip en stond er eerst "Geen voorbeeld".
- *Opgeknapt:* het afspeelknopje valt niet meer over het label van een clip, het oude losse posten-venster opent nu gewoon Kliplab, de link naar de telefoonapp is die van de QR-code, en de opnamemap uit OBS staat er zonder dubbele backslashes.

**Nieuw na 1.26.0: bij een storing geen dubbele posts en geen verdwenen clips**
- *Internet weg tijdens het posten:* Kliplab vraagt YouTube eerst wat er al binnen is en stuurt alleen de rest. Zo komt een clip niet dubbel online. Ook na een lange storing of als de pc uitvalt kijkt hij de volgende keer eerst of de clip er al staat. Ook bij Instagram kijkt Kliplab eerst of de Reel er al staat, ook als je pc uitviel tijdens het plaatsen.
- *TikTok zegt niet meer Mislukt als het toch gelukt is:* komt het antwoord van TikTok niet aan, dan vraagt Kliplab na wat er binnen is. Sluit je het venster of duurt het verwerken lang, dan kijkt Kliplab het na voordat dezelfde clip nog een keer gaat.
- *Een storing kost je geen clips meer:* ligt het aan het internet, YouTube of je inlog, dan blijft de clip in de wachtrij. Eerst verdween hij na 3 mislukte pogingen voorgoed.

**Ook in 1.25.0: veel minder knoppen**
- *Vier tabbladen in plaats van zes:* Overzicht, Clips, Viraal en Instellingen. Clips en Posten zijn samen een tabblad *Clips*: al je clips, keuren en posten op een plek. Sneltoetsen: Ctrl+1 t/m Ctrl+4.
- *Per clip hooguit vier knoppen:* *Goedkeuren* en *Afkeuren* (als Clips keuren aan staat), *Aanpassen* (Pro-bewerking, Hook wisselen, Effecten minder, Opnieuw maken, Game kiezen, Afspelen) en *Posten* (nu op alle socials, of op een platform). Dubbelklik op een clip speelt hem af.
- *Hele wachtrij:* wat voor alle clips tegelijk geldt staat in een menu: volgende clip nu posten, TikTok-ronde, Pro-bewerking voor de hele wachtrij, oude clips opnieuw maken, muziek, controle en opruimen. De bestanden zelf (mappen, kluis, prullenbak) vind je daar ook.
- *Overzicht met twee knoppen:* Bekijk de clips en Check alles. De clip-hulp zet je aan of uit met een klik op de pil rechtsboven. OBS koppelen staat er alleen zolang dat nog moet.
- *Viraal met een knop:* bovenaan staat wat werkt bij jouw kijkers. Het clip-recept wordt meteen bewaard als je iets verandert; de knop Recept opslaan is weg. De viraal-score staat als kolom bij Clips.
- *Instellingen:* mapvakken kies je met een dubbelklik (geen knoppen Bladeren meer), en Opslag, Logboek en opnieuw installeren staan samen onder *Onderhoud*.
- Er is geen functie verdwenen: alles wat je zelden gebruikt staat in een menu.

**Ook in 1.24.0: verse clips eerst, en zien of de nieuwe bewerking werkt**
- *De nieuwste clips gaan eerst online:* per game post Kliplab nu eerst de clips van je nieuwste stream (binnen een stream op volgorde van de momenten). Nieuwe clips zijn met de nieuwste bewerking gemaakt en hoeven niet meer weken achter een lange rij oude clips te wachten. De games blijven om en om gaan. Oude clips komen aan de beurt als er geen nieuwere zijn.
- *Haalt de nieuwe bewerking meer views?* Bij Viraal (Wat werkt bij jouw kijkers) en bij Cijfers zie je de middelste clip met de oude bewerking naast die met de nieuwe (Kliplab 1.22 en later), apart voor Instagram en YouTube. Een oordeel komt pas bij 8 clips van elk die minstens 3 dagen online staan. Elke nieuwe clip onthoudt voortaan met welke versie hij gemaakt is.
- *Leren ook van Instagram:* clips die alleen op Instagram staan tellen nu mee bij wat Kliplab leert (soort hooktekst, zoom, lengte, clipstijl), ook als YouTube niet gekoppeld is of niet lukt. Bij oudere posts haalt Kliplab de lengte en de soort hook uit de clip zelf, zodat ook die meetellen.

**En verder in 1.24.0**
- *Telefoon loopt niet meer vol:* geposte, gekeurde en oudere clips maken plaats voor nieuwe, en Kliplab zegt waarom er niets op je telefoon komt.
- *Waarom is een clip Zwak?* De reden staat bij Overgeslagen, Viraal en Controle van de wachtrij.
- *Gesprekken krijgen een eigen cijfer* met een korte conclusie, en Kliplab trekt uit je Instagram-cijfers een conclusie of gesprekken views opleveren.
- *Geen lachbui beloven die er niet is:* titel en hooktekst noemen geen lach of gil meer als die niet gehoord is.

**Ook in 1.23.2: keuren is een extraatje, posten gaat door**
- *Vergeet je een clip te keuren, dan gaat hij gewoon op zijn posttijd online.* Alleen clips die je afkeurt, gaan nooit online. Het vinkje "Pas posten nadat ik een clip heb goedgekeurd" (Instellingen > Koppelingen > Clips keuren op je telefoon) staat voortaan standaard uit. Had je het al aan, dan blijft het aan tot je het zelf uitzet.

**Ook in 1.23.1: clips ook op de pc keuren**
- *Keuren zonder telefoon:* staat Clips keuren aan, dan zie je bij Posten onder de gekozen clip de knoppen *Goedkeuren* en *Afkeuren*, en bij *Aanpassen* dezelfde keuzes als op je telefoon: *Hook wisselen*, *Effecten minder*, *Opnieuw maken* en *Toch weer keuren*.
- *Alle clips die wachten op een bij elkaar:* kies bovenaan de lijst *Te keuren*. Rechtsklik op een tegel met "Wacht op keuring" op het Overzicht opent de clip daar meteen.
- *Pc en telefoon lopen gelijk:* wat je op de pc kiest, zie je binnen een minuut ook in de telefoonapp, en andersom. Keuzes op de pc tellen ook mee voor wat Kliplab leert.

**Ook in 1.23.0: alleen echte momenten online**
- *Geen PS5-menu of laadscherm meer als clip:* Kliplab leest bij elke nieuwe clip wat er in het spelbeeld staat (met de tekstlezer van Windows, zonder Claude en zonder internet). Begint de clip in het PS5-menu, het partyscherm of een laadscherm, dan gaat dat stuk eraf. Is de clip daarna nog vooral menu, dan wordt hij overgeslagen; staat er veel menu in, dan krijgt hij het label Zwak.
- *Zwakke clips gaan niet meer vanzelf online:* een clip met het label Zwak (viraal-score onder 45) blijft staan tot jij hem kiest of goedkeurt op je telefoon, ook als de score boven je minimale viraal-score ligt. Minimale viraal-score op 0 zetten = weer alles posten.
- *Instagram mist geen clips meer:* lukt een Instagram-post niet (bijvoorbeeld een time-out), dan probeert Kliplab het bij de volgende posttijden nog een keer, tot 3 keer, binnen 3 dagen. Lukt het dan nog niet, dan krijg je een melding op je telefoon.

**Ook in 1.22.1: Live-check kijkt naar Twitch en Kick**
- *Gaat je stream echt naar Twitch en Kick?* De Live-check kijkt nu waar OBS je stream heen stuurt: de eigen stream van OBS (Instellingen > Stream) en de extra bestemmingen van StreamElements Multistream. Per platform zie je of het ingesteld en aangezet is, of er een streamsleutel is en of de server van Twitch en Kick bereikbaar is.
- *Al live?* Draai de Live-check na Start Streaming en je ziet per platform of je stream er aankomt, hapert of niet meegestart is. Gaat Kick niet mee (zoals op 18 december), dan wordt dat rood met wat je moet doen.
- *Valt er een platform weg*, dan merk je dat: de Live-check onthoudt waar je naartoe streamt. Aanpassen kan bij *Instellingen* in de Live-check.
- *Twitch dubbel?* Stuurt OBS al naar Twitch en StreamElements ook, dan zegt de Live-check dat je Twitch in StreamElements uit kunt zetten (Twitch weigert die tweede verbinding).
- Streamsleutels worden alleen gelezen op je eigen pc en nooit getoond of verstuurd. Werkt zonder Claude.

**Ook in 1.22.0: Pro-bewerking echt pro (vloeiend)**
- *Effect waar het bij hoort:* is het hoogtepunt jouw reactie (lachen, gillen), dan zoomt je webcam glijdend in op je gezicht. Het spel staat dan niet meer stil op een moment waar niets gebeurt. Slow motion, een freeze en de dreun komen alleen nog bij een echte clou, en hoogstens een van beide per clip.
- *Glijdende zooms:* inzoomen gaat vloeiend in en uit in plaats van met een sprong, en het schudden is weg. Een zoom-wissel komt alleen nog op een echte knip.
- *Vloeiende slow motion:* Kliplab berekent de tussenbeelden, zodat slow motion niet meer schokt, en vertraagt naar 0,6x.
- *Freeze zonder verspringen:* bij een freeze blijven je webcam, je naam en de balk staan; er komt een korte, zachte flits over het spelbeeld.
- *Altijd een hooktekst:* ook zonder Claude staat er bovenin een hooktekst die past bij het soort moment en de game (bijvoorbeeld "Hier kwam niemand meer bij"). De hooktekst herhaalt niet wat er gezegd wordt: dat staat al in de ondertitels, en een verkeerd verstane zin komt zo nooit groot in beeld.
- *Ondertitels die beter kloppen:* Kliplab gebruikt een groter spraakmodel, dat Nederlands met spelgeluid erdoor veel beter verstaat. De eerste clip na het bijwerken duurt eenmalig langer (Kliplab haalt het model op, ongeveer 1,6 GB) en elke clip kost wat meer rekentijd. Lukt het grote model niet, dan gebruikt Kliplab vanzelf het oude, kleine model.
- Werkt zonder Claude.

**Ook in 1.21.0: clips keuren op je telefoon**
- *Kliplab-app op je telefoon (Android en iPhone):* open de link uit *Instellingen > Koppelingen > Clips keuren op je telefoon* (of scan de QR-code), log in met je Kliplab-account en zet de app op je beginscherm. Geen app store nodig.
- *Elke clip eerst zien:* je pc stuurt elke nieuwe clip uit de wachtrij als kleine voorvertoning naar je telefoon. Daar kies je *Goed, posten*, *Afkeuren*, *Hook wisselen*, *Effecten minder* of *Opnieuw maken*, en geef je een duim omhoog of omlaag.
- *Opnieuw maken zo vaak als je wilt:* je pc maakt de nieuwe versie en die staat binnen een paar minuten weer op je telefoon. Hook wisselen houdt de stijl en geeft een andere hooktekst (ook zonder Claude); Effecten minder haalt zoom, slow motion en geluidseffecten weg; Opnieuw maken kiest een andere stijl en hook. Elke vorige versie blijft bewaard in *_Oude versies*.
- *Kliplab onthoudt wat je kiest:* kies je vaak Effecten minder, dan maakt Kliplab nieuwe clips voortaan rustiger. Keur je een stijl of soort hook duidelijk vaker goed, dan krijgen nieuwe clips die vaker.
- *Pas posten na goedkeuring* (staat aan als je keuren aanzet): alleen clips die je goedkeurde gaan vanzelf online. Een goedgekeurde clip gaat ook met een lage viraal-score. Afgekeurde clips gaan nooit vanzelf.
- *Melding:* staan Meldingen op je telefoon aan, dan krijg je een melding als er clips klaarstaan; een tik opent de app.

**Ook in 1.20.0: tabblad Viraal**
- *Alles om viraal te gaan op een plek:* in het menu staat een nieuw tabblad **Viraal** (sneltoets Ctrl+5). Daar staat alles wat Kliplab doet om je clips viraal te laten gaan, in plaats van verspreid over Instellingen en Posten.
- *Clip-recept:* sterke start, hooktekst, ondertitels, auto-zoom, dode stukken eruit, Pro-bewerking, clipstijl en minimale viraal-score bij elkaar, met bovenaan hoeveel er aan staat. *Recept opslaan* bewaart het meteen, zonder dat Kliplab opnieuw start; met *Oude clips opnieuw maken* krijgen clips die al klaarstaan het recept ook.
- *Je clips op viraal-score:* alle clips die nog niet gepost zijn, de sterkste bovenaan (70 of hoger in groen), met de gemiddelde score en waarom een clip wordt overgeslagen. Afspelen, Pro-bewerking of opnieuw maken kan direct vanuit de lijst.
- *Wat werkt bij jouw kijkers:* wat Kliplab uit je cijfers geleerd heeft (welke hooktekst, zoom en clipstijl kijkers het best vasthouden) en je beste posttijd.
- *Populaire Shorts van jouw games:* hoe lang de best bekeken Shorts van jouw games zijn en welke titels werken.
- Werkt zonder Claude, en er beweegt niets vanzelf.

**Ook in 1.19.0: Twitch-clips, vanzelf**
- *Elk moment ook op Twitch:* Kliplab maakt van elk moment dat een clip werd ook een Twitch-clip, uit je opgeslagen uitzending, met dezelfde titel als op YouTube (tot 60 seconden). Ze staan op Twitch bij je kanaal onder *Clips*. Twitch laat geen eigen video's uploaden; dit is de manier die Twitch wel toestaat.
- *Gaat vanzelf* bij elke beurt van Automatisch posten, ook als posten op pauze staat, zolang de uitzending nog op Twitch staat (meestal 7 dagen). Elk moment krijgt maar een Twitch-clip.
- *Aanzetten:* *Instellingen > Koppelingen > Twitch-clips > Twitch koppelen* (alleen inloggen bij Twitch). Zet op Twitch *Uitzendingen opslaan* aan en clips aan voor iedereen. Met *Nu clips maken* doe je het meteen. Werkt zonder Claude.

**Ook in 1.18.1: elke clip een eigen titel**
- *Geen "Weer een moment uit de stream!" meer:* zonder Claude kreeg elke clip dezelfde titel. Nu kiest Kliplab zelf een titel bij wat er in de clip gebeurt: een zin die in de clip gezegd wordt (zoals clipkanalen doen, bijvoorbeeld *"Nee nee niet SCHIETEN!"*), of anders een titel die past bij het soort moment (doodgaan, lachen of gillen, praten met andere spelers, een druk gesprek), soms met de game erin. Werkt zonder Claude en zonder internet.
- *Altijd anders:* een titel die al bij een andere clip staat (ook bij clips die al gepost zijn) wordt niet nog eens gebruikt. Zinnen met een scheldwoord of die Kliplab niet goed verstond worden nooit een titel.
- *Ook de wachtrij:* clips die nog met de oude vaste titel klaarstaan krijgen vanzelf een eigen titel. Hashtags en de rest van de tekst blijven zoals ze waren; geposte clips blijven zoals ze zijn.
- Staat de game al in de titel, dan zet Kliplab hem er op YouTube niet nog eens achter.

**Ook in 1.18.0: rustig en vloeiend**
- *Niets beweegt meer vanzelf:* het witte lichtje dat over de lijnen van de kaarten gleed, de glans over de knoppen, het lijntje bij de clip-hulp, het ademende logo en de bewegende kleurvlekken op de achtergrond zijn weg. Alleen waar je met de muis bent licht iets op (en de clip-voorbeelden spelen af).
- *Geen haperen en flikkeren:* het venster tekende zichzelf vier keer per seconde helemaal opnieuw; dat is voorbij. Een andere pagina kiezen gaat in een keer, zonder geflikker. Het verversen van Overzicht (elke 15 seconden) doet het zware zoekwerk niet meer elke keer, zodat het venster niet meer even stilvalt.
- *Venster onthouden:* Kliplab opent op dezelfde plek en in dezelfde maat als je hem sloot (ook gemaximaliseerd). Staat die plek op een scherm dat er niet meer is, dan gewoon in het midden.
- *Sneltoetsen:* Ctrl+1 Overzicht, Ctrl+2 Clips, Ctrl+3 Posten, Ctrl+4 Instellingen, F5 ververst de pagina.
- *Opgelost:* na Opslaan bij Instellingen vroeg Kliplab opnieuw om een update waar je al Nee op had gezegd.

**Ook in 1.17.0: Kliplab weet zelf welke game je speelt**
- *Game via Twitch:* tijdens het opnemen kijkt Kliplab elke 5 minuten welke categorie er op je Twitch-stream staat. Elke clip krijgt de game die op dat moment live stond, ook als je halverwege de stream van game wisselt. Zo gaan nieuwe clips meteen mee in de wachtrij, zonder Claude en zonder dat je iets hoeft te kiezen.
- *Game aan de tekst in beeld:* na een opname leest Kliplab met de tekstlezer van Windows wat de game in beeld zet (bijvoorbeeld "Jason & Lucia" in GTA 6, "Capturing this base" in Arma Reforger). Zo herkent hij ook streams zonder Twitch-gegevens. Gratis, zonder internet en zonder Claude. Nu voor GTA 6 en Arma Reforger.
- *Je Twitch-naam* staat bij *Instellingen > Kanaalnaam* (bij de meeste mensen al ingevuld). Weet Kliplab het toch niet, dan vraagt hij het nog zoals voorheen.

**Ook in 1.16.0: knop Pro-bewerking**
- *Pro-bewerking:* bij *Posten* staat een nieuwe knop **Pro-bewerking**. Die maakt de gekozen clip opnieuw, zoals een professionele clipper hem zou bewerken: het beeld staat even stil vlak voor de clou (met een witte flits en een "bandstop"-geluid), het spelbeeld zoomt licht in en uit bij elke knip en kort op de belangrijkste woorden, die woorden krijgen een "plop", de hooktekst blijft klein in beeld staan en onderin het spelbeeld loopt een voortgangsbalk mee. Alles van *Viraal* staat daarbij aan (sterke start, hooktekst, ondertitels, zoom, dode stukken eruit, clipstijl). De oude versie gaat naar *_Oude versies*.
- *Alle clips tegelijk:* *Posten > Meer > Alle clips in de wachtrij: Pro-bewerking*. Wil je het voor elke nieuwe clip, zet dan het vinkje *Pro-bewerking bij elke nieuwe clip* aan bij *Instellingen > Viraal*.
- Gemaakt op verzoek van kijkers (meer clipbait, geluidseffecten en echt grappige clips). Alle geluiden maakt Kliplab zelf, dus geen rechtenproblemen.

**Ook in 1.15.1: clips op Overzicht gaan open met een klik**
- *Klik = afspelen:* klik je op een clip op Overzicht, dan speelt hij af in je eigen videospeler, ook clips uit de wachtrij (eerst ging je dan naar Posten en speelde er niets). Met de rechtermuisknop open je Posten met die clip gekozen.
- *Duidelijke melding:* lukt afspelen niet (de clip is verplaatst of er is geen videospeler voor .mp4), dan zegt Kliplab dat en opent hij de map met de clip.

**Ook in 1.15.0: Kliplab knipt als een professionele clipper**
- *Dode stukken eruit (jump cuts):* een stilte van 1,5 seconde of langer waarin ook het beeld stilstaat (wachten, niets te zien) wordt uit de clip geknipt. Aan beide kanten blijft 0,4 seconde staan, zodat het natuurlijk blijft. De stilte vlak voor het hoogtepunt blijft heel, want die spanning hoort bij de grap. Een achtervolging of schietpartij zonder praten wordt nooit geknipt. Ondertitels, zoom en geluidseffecten schuiven mee. Uitzetten kan met het vinkje *Dode stukken eruit* bij *Instellingen > Viraal*.
- *Kernwoorden groot en in kleur:* de belangrijkste of grappigste woorden (Claude kiest ze uit wat er gezegd wordt; zonder Claude de uitroepen) staan in een eigen kleur in de ondertitels en springen extra groot op als ze gezegd worden.
- *Strengere keuze van momenten:* Claude slaat nu ook clips over die een onbekende kijker zonder uitleg niet snapt, en clips zonder duidelijke clou (aanleiding, oplopen, hoogtepunt, klaar).
- Deze versie bevat ook de clipstijlen hieronder.

**Ook in 1.15.0: clipstijlen zoals grote gaming-clipaccounts**
- *Drie clipstijlen:* **Reactie** (grote ondertitels, het woord dat gezegd wordt geel, de webcam zoomt in op het hoogtepunt), **Chaos** (neon-ondertitels, inzoomen met een schok, 1 seconde slow motion en "x seconden eerder...") en **Filmisch** (rustig, zwarte balken, kleine ondertitels). Alleen de technieken, niets van andermans merk.
- *Automatisch per game:* GTA krijgt Chaos, Arma Filmisch, andere games met webcam Reactie. Weet Kliplab de game van de stream (zie *Game per stream* hieronder), dan krijgt ook een clip zonder Claude de stijl van die game. Ongeveer 1 van de 4 clips krijgt een andere stijl, zodat Kliplab uit je YouTube- en Instagram-cijfers leert welke stijl kijkers het langst vasthoudt (ook per game). Zelf kiezen kan bij *Instellingen > Clipstijl*.
- *Geluidseffecten:* elke stijl krijgt een bas-dreun op het hoogtepunt en een "woesj" bij de overgang. Zelf gemaakt door Kliplab, dus geen rechtenproblemen.
- *Clipbait-hooks:* de hooktekst is nu een open lus waardoor je de clip wilt afkijken, maar belooft alleen wat er echt gebeurt.
- *Strenger op grappig:* Claude geeft elke clip ook een cijfer voor hoe grappig of spannend hij is. Een 1 of 2 wordt overgeslagen, en het cijfer telt mee in de viraal-score.
- *Loop-einde:* bij Reactie en Chaos stopt de clip kort na de laatste zin als het hoogtepunt al geweest is, zodat hij vloeiend opnieuw begint.
- *Opgelost:* ondertitels konden tot een halve seconde te vroeg of te laat staan (de tijd werd afgerond op hele seconden).

**Ook in 1.14.0: strakker afgewerkt, en je ziet altijd je clips**
- *Je clips op Overzicht:* staat er niets (of weinig) in de wachtrij, dan zie je toch je nieuwste clips, met een label waarom ze niet in de wachtrij staan (Gepost, Te lage score, Muziek nodig, Mist iets of Nieuw). Klik je op zo'n clip, dan speelt hij af.
- *Sneller beeld:* elke clip krijgt eerst binnen een seconde een scherp stilstaand beeld; het bewegende voorbeeld komt daarna. Lukt een voorbeeld niet, dan staat de reden in kliplab-fout.txt.
- *Gladde lijnen:* ronde hoeken van tegels, knoppen en het menu worden nu met anti-aliasing getekend, zonder kartelranden; randen liggen precies op de pixel.
- *Donker tot in de rand:* de titelbalk en de schuifbalken zijn nu ook donker, en de keuzelijsten in de vensters van de clip-poster zijn rond, net als in Kliplab zelf.

**Ook in 1.13.1: clips met een onbekende game gaan weer mee**
- *Game per stream:* clips zonder game-hashtag (zoals #gta6) bleven bij *Overgeslagen* staan, ook als ze goed waren. Kliplab onthoudt nu de game per stream. Hebben andere clips van dezelfde stream al een game, dan krijgen de rest die vanzelf. Weet Kliplab het niet, dan krijg je een melding op je telefoon en kies je het één keer bij *Posten > Overgeslagen > Meer > Game kiezen*. Nieuwe clips van die stream krijgen de game daarna meteen.
- *Melding als de voorraad bijna op is:* staan er minder dan 2 dagen clips klaar, dan krijg je een melding op je telefoon (een keer per dag), ook met hoeveel clips op een game wachten.
- *Vaste hashtags:* een vaste hashtag zonder # in de instellingen (zoals "gamendeouders") wordt nu een echte hashtag.

**Ook in 1.13.0: een nieuw uiterlijk (Aurora Bento)**
- *Rustig donker met zachte kleuren:* achter alles bewegen heel langzaam zachte kleurvlekken in je kanaalkleur, blauw en oranje. De kaarten zijn tegels met ronde hoeken en de knoppen zijn rond.
- *Menu onderin:* het menu staat nu als zwevende balk onderaan in het midden; de gekozen pagina is een witte knop. Bovenaan staan het logo, je kanaal en de status van de clip-hulp.
- *Overzicht als tegels:* een grote tegel met hoeveel clips er klaarstaan en je laatste stream, en kleine tegels voor de wachtrij, de vrije ruimte en de Live-check.
- *Clips afspelen in de wachtrij:* op Overzicht zie je de volgende clips uit de wachtrij. Ga je er met de muis op, dan wordt de clip iets groter en speelt hij klein af. Klik je erop, dan opent Posten met die clip. Kliplab maakt de voorbeelden zelf op de achtergrond (met ffmpeg).
- *Nieuwe letter voor koppen:* Unbounded (meegeleverd, vrije licentie).

**Ook in 1.11.0: Kliplab beweegt**
- *Pagina's komen tot leven:* open je een pagina, dan lichten de kaarten een voor een op (de rand gloeit even in je kanaalkleur en de lichtlijn bovenaan groeit van links naar rechts) en schuift de titel in beeld. Kliplab zelf komt bij het opstarten zacht in beeld.
- *Een lichtgolf:* elke 9 seconden glijdt er een lichtje over de lichtlijnen van de kaarten (van boven naar beneden), gaat er een glans over de hoofdknoppen en licht de neon-gloed achter het logo op. Daartussen staat alles rustig.
- *Alles reageert op je muis:* de rand van een kaart licht op als je muis erboven is, hover op knoppen loopt vloeiend aan en uit (ook in het menu links), een klik geeft een korte lichtflits en het streepje bij de gekozen pagina groeit aan.
- *Je ziet dat Kliplab werkt:* draait de clip-hulp, dan pulseert de stip en loopt er onderin de zijbalk een scanlijn heen en weer. Tijdens het uploaden naar YouTube en het installeren van de momenten-zoeker beweegt er een voortgangsbalk.
- *Licht voor je pc:* de beweging draait alleen als Kliplab het actieve venster is, dus tijdens het gamen of streamen kost het niets. Uit te zetten bij *Instellingen > Deze pc > Beweging en animaties*.

**Ook in 1.10.0: Kliplab past zich aan wat je post**
- *Wat ga je posten?* Per kanaal drie korte vragen: waar gaat het over (24 onderwerpen, van gamen en nieuws tot eten, een lokale zaak of een kinderkanaal), waar komen je video's vandaan (stream, lange video of podcast, telefoon, AI of animatie, video's van anderen) en wat is je doel (geld via het platform, klanten, sponsors of alleen familie en vrienden). Je kiest het bij *Aan de slag*, bij *+ Kanaal toevoegen...* en bij *Posten* naast de kanaalkeuze (*wijzigen*). Een bestaand kanaal blijft werken zoals altijd tot je zelf iets kiest.
- *Juiste instellingen per platform:* Kliplab kiest de YouTube-categorie, zet "gemaakt voor kinderen" aan bij een kinderkanaal, zet het AI-label aan op YouTube en TikTok als beeld of stem echt lijkt, en meldt reclame (betaalde productplaatsing op YouTube; op TikTok zegt Kliplab dat je bekendmaken aan moet zetten).
- *Regels per soort:* nieuws gaat niet online zonder een regel "Bron: ..." en de nieuwste video gaat eerst. Met "DATUM: 20-12-2026" in de .txt (evenementen, vacatures) post Kliplab de video op tijd en daarna niet meer. Met "RECLAME: merknaam" zet Kliplab #adv in de tekst. Bij een kanaal voor klanten komt je website of adres onder elke post. Bij alleen familie en vrienden staat YouTube standaard op verborgen en gaat Instagram niet vanzelf (via Kliplab altijd openbaar). Wat niet mag, staat bij *Overgeslagen*, met de reden erbij.
- *Goed om te weten:* bij elke keuze zie je meteen wat Kliplab regelt en waar je zelf op moet letten, zoals de registratiecheck van het Commissariaat voor de Media, de regels van de AFM bij beleggen en de ontheffingsplicht die eraan komt voor vlogs met kinderen.
- *Aan de slag per soort:* wie niet streamt, krijgt geen stappen voor OBS, de clip-hulp en de grote downloads. Wie lange video's of podcasts heeft, kan er een kiezen en Kliplab knipt er clips uit.
- *Leren per soort:* Kliplab vergelijkt nu ook de lengte van video's die het niet zelf maakte (bijvoorbeeld uit HeyGen) en welke hashtags kijkers het best vasthouden, en bekijkt populaire Shorts over jouw onderwerpen. Is je doel geld, dan zie je bij *Cijfers van YouTube* hoe ver je bent richting het YouTube-partnerprogramma, ook met de hogere drempels vanaf 1 februari 2027.
- *Eigen kleur per kanaal:* elk kanaal heeft een kleur (te kiezen uit zeven). Wissel je van kanaal, dan loopt de kleur vloeiend over, glijdt er een lichtje over de bovenrand en zie je even een kaartje met de naam en de soort van het kanaal. In de kanaalkeuze staat bij elk kanaal een stip in zijn kleur.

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

