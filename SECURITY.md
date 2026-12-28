# Beveiliging

- **Geen geheimen in de code.** Het OBS-wachtwoord, `client_secret.json` en de YouTube-inlogsleutel staan alleen op de eigen pc (in `%APPDATA%`), nooit in deze repository. `.gitignore` blokkeert ze, en de geschiedenis is vóór het openbaar maken op sleutels doorzocht.
- **Versleuteld opslaan.** Het OBS-wachtwoord, de YouTube-inlogsleutel en het tijdelijke adres van een lopende YouTube-upload worden versleuteld met Windows DPAPI (gekoppeld aan het Windows-account).
- **Zo weinig mogelijk rechten.** Kliplab vraagt `youtube.upload` (uploaden) en `youtube.readonly` (cijfers van de eigen video's lezen). Hij kan niets verwijderen of aanpassen. Na het inloggen controleert hij of het upload-recht echt gegeven is.
- **OAuth met PKCE en state-controle** tegen het onderscheppen of vervalsen van de inlog.
- **Verkeerd kanaal = stop.** Komt een upload op een ander kanaal terecht dan ingesteld, dan telt hij niet als gepost en stopt het automatisch posten.
- **Geen admin nodig.** De automatische taak draait als gewone gebruiker.
- **Telefoonmeldingen** (optioneel, via ntfy.sh) bevatten alleen korte teksten, zoals de link naar een geposte video of een foutmelding. Een uitzondering is *Verhaal op Instagram* (staat uit tot je het aanzet): dan gaat het plaatje van het verhaal als bijlage mee, een plaatje dat bedoeld is om openbaar te delen. Het onderwerp is een willekeurige code die bij de eerste start op de pc wordt gemaakt en niet in deze repository staat.
- **Clips keuren op je telefoon** (optioneel, standaard uit). Dan gaat van elke clip die klaarstaat een kleine voorvertoning (540 pixels breed, hoogstens 90 seconden) met titel, tekst, hooktekst, game en score, en wat je zelf bij het keuren typt, naar de Kliplab-server (Cloudflare). De originele clip blijft op de pc. De lijst en de keuzes vragen een ingelogd Kliplab-account met tweestapsverificatie; een video opent via een ondertekende link die 6 uur geldig is. Staat een clip op YouTube of is hij uit de clipsmap verdwenen, dan haalt Kliplab de voorvertoning weg. Zet je keuren uit, dan haalt Kliplab alle voorvertoningen binnen een paar minuten van de server.
- **Privélijst** (optioneel). De woorden staan in `%APPDATA%\Kliplab\prive-woorden.txt` en wat er in clips gezegd wordt in `%APPDATA%\Kliplab\gesproken`. Beide zijn gewone tekstbestanden die alleen op de pc staan; ze worden niet versleuteld. De gesproken tekst van clips die er niet meer zijn verdwijnt na 30 dagen. De woorden komen niet in het logboek, in meldingen of op de server. Het is een vangnet: wat de spraakherkenning verkeerd verstaat of wat alleen in beeld te zien is, vindt Kliplab niet.
- **Kijken naar de webcam** (voor de zoom en de opmaak van een clip). Kliplab zoekt in de opname naar gezichten en beweging, met een klein model dat op de pc draait (`beeld.py`). Het herkent niet wie iemand is, en er gaat hiervoor geen beeld naar internet. In `info.json` naast de clip staan alleen de soort en de tijden van de momenten. Uitzetten kan met `BeeldKijken` op `false` in `instellingen.json`.
- **Alleen lokaal.** De Live-check praat alleen met OBS op `127.0.0.1`.

Privacybeleid: https://freddydenhaan.com/clip-poster/privacy.html

Een probleem gevonden? Neem contact op via https://freddydenhaan.com/.
