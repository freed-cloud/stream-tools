# Beveiliging

- **Geen geheimen in de code.** Het OBS-wachtwoord, `client_secret.json` en de YouTube-inlogsleutel staan alleen op de eigen pc (in `%APPDATA%`), nooit in deze repository. `.gitignore` blokkeert ze, en de geschiedenis is vóór het openbaar maken op sleutels doorzocht.
- **Versleuteld opslaan.** Het OBS-wachtwoord en de YouTube-inlogsleutel worden versleuteld met Windows DPAPI (gekoppeld aan het Windows-account).
- **Zo weinig mogelijk rechten.** Kliplab vraagt `youtube.upload` (uploaden) en `youtube.readonly` (cijfers van de eigen video's lezen). Hij kan niets verwijderen of aanpassen. Na het inloggen controleert hij of het upload-recht echt gegeven is.
- **OAuth met PKCE en state-controle** tegen het onderscheppen of vervalsen van de inlog.
- **Verkeerd kanaal = stop.** Komt een upload op een ander kanaal terecht dan ingesteld, dan telt hij niet als gepost en stopt het automatisch posten.
- **Geen admin nodig.** De automatische taak draait als gewone gebruiker.
- **Telefoonmeldingen** (optioneel, via ntfy.sh) bevatten alleen korte teksten, zoals de link naar een geposte video of een foutmelding. Het onderwerp is een willekeurige code die bij de eerste start op de pc wordt gemaakt en niet in deze repository staat.
- **Clips keuren op je telefoon** (optioneel, standaard uit). Dan gaat van elke clip die klaarstaat een kleine voorvertoning (540 pixels breed, hoogstens 90 seconden) met titel, tekst, hooktekst, game en score naar de Kliplab-server (Cloudflare). De originele clip blijft op de pc. De lijst en de keuzes vragen een ingelogd Kliplab-account met tweestapsverificatie; een video opent via een ondertekende link die 6 uur geldig is. Staat een clip op YouTube of is hij uit de clipsmap verdwenen, dan haalt Kliplab de voorvertoning weg. Let op: zet je keuren uit, dan blijven de voorvertoningen die er al staan op de server tot je het weer aanzet.
- **Alleen lokaal.** De Live-check praat alleen met OBS op `127.0.0.1`.

Privacybeleid: https://freddydenhaan.com/clip-poster/privacy.html

Een probleem gevonden? Neem contact op via https://freddydenhaan.com/.
