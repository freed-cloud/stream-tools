# Kliplab-server

Kleine server (Cloudflare Worker) zodat klanten YouTube, Instagram en TikTok koppelen met alleen inloggen,
zonder eigen developer-apps. De app doet het inloggen zelf (browser + 127.0.0.1); deze server houdt alleen
de app-geheimen bij zich en ruilt inlogcodes om voor tokens. Van het koppelen en posten wordt niets opgeslagen of gelogd. De tokens
blijven versleuteld op de pc van de klant, en de uploads gaan rechtstreeks van de pc naar het platform.
Daardoor blijft de server gratis, ook bij veel gebruikers.
Wel opgeslagen: Kliplab-accounts en, als je *Clips keuren op je telefoon* aanzet, een kleine voorvertoning van je clips (zie hieronder).

| Route | Wat |
|---|---|
| `GET /config` | Openbare ID's (Google client-ID, Instagram app-ID, TikTok client key; die laatste pas als `TIKTOK_CLIENT_SECRET` er ook staat) en `telefoon_tiktok` (de app heeft het tabblad TikTok) en of TikTok Direct Post al mag |
| `POST /google/token`, `/google/refresh` | Google-code of refresh-token omruilen (redirect alleen 127.0.0.1) |
| `POST /tiktok/token`, `/tiktok/refresh` | Idem voor TikTok (redirect `http://127.0.0.1:53682/tiktok/`) |
| `GET /terug/instagram` | https-terugpagina voor Instagram, stuurt door naar 127.0.0.1:poort uit `state` |
| `POST /instagram/token` | Meta-code (Unified login) omruilen voor een token dat niet verloopt |
| `POST /account/registreer`, `/account/registreer/bevestig` | Kliplab-account maken: wachtwoord, daarna authenticator-app koppelen met QR-code (tweestapsverificatie staat altijd aan), 10 herstelcodes |
| `POST /account/login`, `/account/login/code` | Inloggen: wachtwoord, dan code uit de authenticator-app of een herstelcode. Geeft een sessie van 30 dagen |
| `GET /account/ik`, `POST /account/uitloggen` | Sessie controleren of beeindigen (`Authorization: Bearer <sessie>`) |

## Accounts en tweestapsverificatie

De accounts staan in Cloudflare D1 (gratis laag). Wachtwoorden worden gehasht (PBKDF2-SHA256, 100.000 rondes, eigen zout),
de geheimen van de authenticator-app versleuteld met `ACCOUNT_SLEUTEL` (AES-GCM), en van sessies en herstelcodes staat
alleen een SHA-256 opgeslagen. Na 5 mislukte pogingen gaat een account 15 minuten op slot; een gebruikte code werkt geen
tweede keer. Per internetadres gelden limieten op inloggen, registreren en wachtwoord vergeten, en per e-mailadres op het
aantal mails (tabel `limieten`, maakt zichzelf aan; er staat alleen een HMAC van het adres in). Andere routes controleren een sessie met `sessieGebruiker(request, env)` uit `src/account.js`.
Posten en koppelen (`/google`, `/tiktok`, `/instagram`, `/config`) blijven werken zonder sessie.

## Clips keuren op je telefoon

De webapp op `/app` toont de clips die klaarstaan. De pc stuurt per clip een kleine voorvertoning met titel en tekst;
de originele clip blijft op de pc. Alle routes vragen een sessie, behalve de app zelf en de ondertekende videolink.

| Route | Wat |
|---|---|
| `GET /app` | De webapp (op het beginscherm te zetten); `/app/qr` geeft de QR-code voor het venster in Kliplab. Heeft een CSP: alleen het eigen script draait, en alleen verkeer met deze server |
| `PUT /telefoon/clip?naam=...` | Pc: voorvertoning (mp4) sturen. Dezelfde naam nog eens is een nieuwe versie |
| `GET /telefoon/opdrachten`, `POST /telefoon/klaar` | Pc: keuzes van de telefoon ophalen (met de opmerking die je typte) en afmelden (met wat de pc ervan begreep) |
| `POST /telefoon/info` | Pc: alleen de titel, tekst of game van een clip bijwerken. Video en keuze blijven staan |
| `POST /telefoon/weg` | Pc: clips en hun video van de server halen |
| `GET /telefoon/clips`, `POST /telefoon/keuze` | Telefoon: de lijst met videolinks, en een keuze doorgeven, met als je wilt een opmerking van hoogstens 200 tekens |
| `GET /telefoon/video` | De video, via een ondertekende link die 6 uur geldig is |

De lijst staat in D1, de video's in R2 (binding `CLIPS`) of, zonder R2, in Workers KV (binding `CLIPS_KV`, video's tot 25 MiB).
Hoogstens 80 clips per account. Elke versie krijgt een eigen plek in de opslag, want KV geeft na overschrijven nog ongeveer
een minuut de oude video terug. Aanzetten: zie de uitleg onderaan `wrangler.toml`.

Nog niet gebouwd (heeft e-mail versturen nodig): e-mailadres bevestigen en wachtwoord vergeten.

## Instellen (eenmalig)

1. `npm i -g wrangler` en `wrangler login` (gratis Cloudflare-account).
2. Vul de openbare ID's in `wrangler.toml` in.
3. Zet de geheimen:
   `wrangler secret put GOOGLE_CLIENT_SECRET`, `wrangler secret put INSTAGRAM_APP_SECRET`, `wrangler secret put TIKTOK_CLIENT_SECRET`
4. `wrangler deploy`. De Worker draait op `https://kliplab.freddy-fdh.workers.dev` (Cloudflare, gratis). Een eigen domein kan later via Workers > Settings > Domains.
   Een ander adres? Zet dan `$KliplabServer` in `Kliplab/app/ClipPoster.ps1` op dat adres.
5. Zet bij de platforms deze terug-adressen:
   - Google (OAuth-client type *Desktop*): niets nodig, loopback mag altijd.
   - Instagram (Meta-app, eigendom van een bedrijfsportfolio > Use cases > Instagram > API setup with Unified login > Create new configuration):
     redirect `https://kliplab.freddy-fdh.workers.dev/terug/instagram`, token dat niet verloopt, rechten om content te publiceren.
     Zet de configuratie-ID in `INSTAGRAM_CONFIG_ID` (wrangler.toml). Nieuwe Meta-apps kunnen de oudere Instagram Login niet meer instellen.
   - TikTok (Login Kit > Desktop): `http://127.0.0.1:53682/tiktok/`
6. Twitch (welke game er live staat, voor `GET /twitch/game?login=<kanaal>`, titel en labels voor de
   Live-check via `GET /twitch/kanaal?login=<kanaal>`, en Twitch-clips maken uit opgeslagen
   uitzendingen via `POST /twitch/token` en `/twitch/refresh`): maak op https://dev.twitch.tv/console een app
   (categorie *Application Integration*, type *Confidential*, OAuth Redirect URL precies `http://localhost:53682/twitch/`).
   Zet de Client ID in `TWITCH_CLIENT_ID` (wrangler.toml of Variables) en `wrangler secret put TWITCH_CLIENT_SECRET`.
   Zonder deze twee geven de Twitch-routes 503, toont `/config` geen `twitch_client_id` en werkt de rest gewoon.
   Dezelfde Client ID is nodig voor de kijklink: `GET /live/<kanaal>/<i|y|t>` stuurt door naar twitch.tv en telt een klik,
   `GET /kijklink/stand` geeft de pc de links en de aantallen (Twitch-token in `Authorization`). De tabellen maken zichzelf.
7. Na de TikTok Direct Post-audit: `TIKTOK_DIRECT_POST = "true"` en opnieuw `wrangler deploy`.

Tests: `npm test` (Node 22.5 of nieuwer, geen pakketten nodig). De QR-code komt van `src/vendor/uqr.js` (MIT, ongewijzigd overgenomen).

Accounts aanzetten: zie het blok `d1_databases` onderaan `wrangler.toml` (database maken, `schema.sql` uitvoeren, `ACCOUNT_SLEUTEL` zetten).

## Limieten van de platforms (niet van Kliplab)

Met één centrale app per platform tellen sommige limieten voor alle gebruikers samen:

- **YouTube:** `videos.insert` heeft een eigen dagquotum van 100 uploads per dag per Google-project, voor alle gebruikers samen
  ([quotumkosten](https://developers.google.com/youtube/v3/determine_quota_cost)). Ophogen is gratis via de
  [audit en quotumaanvraag](https://developers.google.com/youtube/v3/guides/quota_and_compliance_audits). Vraag dat aan zodra de app openbaar is.
- **Instagram:** 50 posts per 24 uur per Instagram-account ([content_publishing_limit](https://developers.facebook.com/docs/instagram-platform/instagram-graph-api/reference/ig-user/content_publishing_limit)). Ruim genoeg voor streamers.
- **TikTok:** zonder audit alleen privé-posts en maximaal 5 gebruikers per 24 uur; naar de inbox sturen kan maximaal
  5 openstaande video's per 24 uur per account ([upload naar inbox](https://developers.tiktok.com/doc/content-posting-api-reference-upload-video)).
  TikTok zet daarnaast zelf een dagmaximum per account.
- **Cloudflare Workers (gratis):** 100.000 verzoeken per dag. Kliplab gebruikt er per gebruiker per dag maar een paar.

## Abonnement (Paddle)

Freemium: de basis van Kliplab (clips maken, posten, koppelen) is gratis en onbeperkt. Alleen betaalde uitbreidingen vragen een abonnement;
zo'n route checkt dat met `heeftAbonnement(request, env)`. Paddle regelt betalen en btw; de server onthoudt per Kliplab-account alleen de status.

| Route | Wat |
|---|---|
| `GET /abonnement` (sessie) | `{ actief, status, tot }`. Actief bij `active`, `trialing` en `past_due` (Paddle probeert de betaling dan nog opnieuw) |
| `POST /abonnement/kopen` (sessie) | Maakt een Paddle-transactie met `custom_data.kliplab_user` en geeft de betaal-url |
| `POST /abonnement/paddle` | Webhook van Paddle. Handtekening (`Paddle-Signature`, max. 5 minuten oud) is verplicht; een oudere gebeurtenis overschrijft nooit een nieuwere |

Instellen: in Paddle (eerst sandbox) een product met maandprijs, een standaard betaallink (Checkout settings) en een webhook naar
`https://kliplab.freddy-fdh.workers.dev/abonnement/paddle` voor `subscription.*`. Dan `PADDLE_PRICE_ID` in `wrangler.toml`,
`wrangler secret put PADDLE_API_KEY` en `wrangler secret put PADDLE_WEBHOOK_SECRET`, de tabel `abonnementen` uit `schema.sql` aanmaken,
en na het testen `PADDLE_SANDBOX = "false"`.
