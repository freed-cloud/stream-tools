# Kliplab-server

Kleine server (Cloudflare Worker) zodat klanten YouTube, Instagram en TikTok koppelen met alleen inloggen,
zonder eigen developer-apps. De app doet het inloggen zelf (browser + 127.0.0.1); deze server houdt alleen
de app-geheimen bij zich en ruilt inlogcodes om voor tokens. Er wordt niets opgeslagen of gelogd. De tokens
blijven versleuteld op de pc van de klant, en de uploads gaan rechtstreeks van de pc naar het platform.
Daardoor blijft de server gratis, ook bij veel gebruikers.

| Route | Wat |
|---|---|
| `GET /config` | Openbare ID's (Google client-ID, Instagram app-ID, TikTok client key) en of TikTok Direct Post al mag |
| `POST /google/token`, `/google/refresh` | Google-code of refresh-token omruilen (redirect alleen 127.0.0.1) |
| `POST /tiktok/token`, `/tiktok/refresh` | Idem voor TikTok (redirect `http://127.0.0.1:53682/tiktok/`) |
| `GET /terug/instagram` | https-terugpagina voor Instagram, stuurt door naar 127.0.0.1:poort uit `state` |
| `POST /instagram/token` | Meta-code (Unified login) omruilen voor een token dat niet verloopt |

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
6. Na de TikTok Direct Post-audit: `TIKTOK_DIRECT_POST = "true"` en opnieuw `wrangler deploy`.

Tests: `npm test` (Node 22, geen pakketten nodig).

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
