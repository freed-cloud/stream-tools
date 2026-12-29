# TikTok-aanvraag (productie-app Kliplab)

**Stand 28 december 2026:** ronde 1 is klaar. De app staat sinds 25 december 2026 live in productie. Naar de TikTok-inbox sturen kan daarmee voor iedereen, ook openbaar posten vanuit de TikTok-app. Nog te doen: `TIKTOK_CLIENT_KEY` en `TIKTOK_CLIENT_SECRET` op de Kliplab-server zetten (zie `server/README.md`). Ronde 2, de Direct Post-audit, is nog niet aangevraagd; die is alleen nodig om de laatste stap in de TikTok-app over te slaan.

## Zo werkt het: twee rondes bij TikTok

1. **App review** (app live zetten). Zonder goedkeuring werkt alleen de sandbox. Duurt volgens TikTok een paar dagen tot twee weken.
2. **Audit van Direct Post** (aparte aanvraag, pas na stap 1). Tot die audit:
   - kan elke post alleen zichtbaar zijn voor jezelf ("Alleen ik");
   - moet het TikTok-account op **privé** staan op het moment van posten (anders weigert TikTok de post met een 403-fout);
   - mogen maximaal 5 gebruikers per 24 uur posten via de app.

Ook na de audit post Kliplab nooit vanzelf naar TikTok: TikTok eist dat de maker elke post zelf ziet en bevestigt (privacy kiezen zonder standaard, toestemming per upload). Daarom gaat TikTok via de knop *TikTok* of *Post op alle socials*, en niet via automatisch posten.

## Stappen

1. Controleer dat deze pagina's online staan: website, voorwaarden en privacybeleid (zie hieronder).
2. Open developers.tiktok.com > *Manage apps* > Kliplab (de productie-app, niet de sandbox).
3. Vul alles in zoals onder *Invullen in het TikTok Developer Portal*.
4. Plak de reviewertekst bij *Explain how each product and scope works*.
5. Neem de demovideo op (draaiboek hieronder) en upload hem.
6. Klik *Submit for review* en wacht op de mail van TikTok.
7. Na goedkeuring: vraag in het portal de **Direct Post audit** aan (Content Posting API). Gebruik dezelfde uitleg en demovideo.
8. Na de audit: vul in Kliplab bij *Instellingen > Koppelingen > Instagram en TikTok koppelen* de Client key en Client secret van de productie-app in, koppel TikTok opnieuw en zet het vinkje *Mijn TikTok-app is goedgekeurd door TikTok* aan. Zet je TikTok-account weer op openbaar; daarna kun je bij posten "Iedereen" kiezen.

Let op: TikTok keurt geen app goed die alleen bedoeld is om je eigen accounts te beheren. Beschrijf Kliplab daarom als app voor streamers in het algemeen (zoals hieronder).

## Invullen in het TikTok Developer Portal

- **App name:** Kliplab
- **Category:** Entertainment (of Video)
- **Description (en):** Kliplab is a Windows desktop app for streamers. It turns Twitch stream recordings into short vertical clips and lets the creator publish them to TikTok after reviewing each post.
- **Website / Terms / Privacy:**
  - https://freddydenhaan.com/kliplab/
  - https://freddydenhaan.com/clip-poster/voorwaarden.html
  - https://freddydenhaan.com/clip-poster/privacy.html
- **Platform:** Desktop (Windows). Redirect URI: `http://127.0.0.1:53682/tiktok/` (deze vaste poort gebruikt Kliplab)
- **Products:** Login Kit, Content Posting API (Direct Post aan)
- **Scopes:** user.info.basic, video.upload, video.publish. Kliplab gebruikt video.upload (naar de inbox sturen) zolang de Direct Post-audit nog loopt, en video.publish daarna. Na de audit: zet `TIKTOK_DIRECT_POST = "true"` op de Kliplab-server (zie `server/README.md`).

## Uitleg voor de reviewer (Engels, plakken in "Explain how each product and scope works")

> Kliplab is a desktop app (Windows) for small and mid-size streamers (Twitch, YouTube Live). It cuts stream recordings into short vertical clips.
>
> **Login Kit + user.info.basic:** the creator opens Settings > Connections ("Instellingen" > "Koppelingen" > "Instagram en TikTok koppelen") and clicks "TikTok koppelen" (Connect TikTok) in Kliplab. The TikTok authorization page opens in the browser (PKCE, loopback redirect to 127.0.0.1). After login, Kliplab shows the creator's display name and avatar so they can see which account will receive the post.
>
> **Content Posting API, video.publish (Direct Post):** the creator selects a clip and clicks "Alleen op" > "TikTok" (or "Post op alle socials"). Kliplab first calls creator_info/query and shows a posting screen with: the creator's nickname, a video preview, an editable title, a privacy level dropdown filled from privacy_level_options with no default selected, the comment/duet/stitch switches (off by default, disabled when the creator has them disabled), the commercial content disclosure ("Your brand" / "Branded content") and the music usage confirmation. The Post button stays disabled until the creator has chosen a privacy level. Nothing is ever posted automatically. After posting, Kliplab polls publish/status/fetch and tells the creator when the video is processed.
>
> **Content Posting API, video.upload (Upload to inbox):** until the Direct Post audit is approved, Kliplab sends the selected clip to the creator's TikTok inbox. The creator gets a notification in the TikTok app and finishes the post there (caption, privacy, posting). Kliplab tells the creator this before uploading.
>
> Tokens are stored encrypted on the creator's own PC (Windows DPAPI). Kliplab uses a small server only to exchange the authorization code and refresh tokens with the client secret; it does not store tokens or collect data. Videos are uploaded directly from the creator's PC to TikTok. Users can disconnect at any time in the app.

## Demovideo (1 tot 2 minuten, schermopname met OBS)

Neem het hele scherm op, zonder geluid of met Engelse tekst in beeld. Gebruik de sandbox-app (staat op SELF_ONLY, dat mag in de demo).

1. **Kliplab openen.** Toon het hoofdscherm met de lijst clips onder *Clips*. (5 s)
2. **TikTok koppelen.** Ga naar *Instellingen*, klik *Koppelingen* > *Instagram en TikTok koppelen* > *TikTok koppelen*. De TikTok-inlogpagina opent in de browser met de naam van de app en de gevraagde rechten. Log in en klik *Authorize*. Terug in Kliplab staat "Gekoppeld als ..." met je TikTok-naam. (30 s)
3. **Clip kiezen.** Ga naar *Clips*, selecteer een clip en klik *Posten* > *TikTok*. (5 s)
4. **Postscherm laten zien.** Wijs met de muis langs: TikTok-naam, videovoorbeeld, titel, privacy-keuze zonder standaard, de schakelaars voor reacties/duet/stitch, de commerciële-inhoud-melding en de toestemmingstekst. Laat zien dat *Posten* grijs blijft tot je een privacy kiest. (30 s)
5. **Posten.** Kies *Alleen ik* (SELF_ONLY), klik *Posten*. Laat de statusmelding zien tot "Verwerkt". (20 s)
6. **Resultaat in TikTok.** Open TikTok (app of web) en laat de geposte video zien in je profiel. (10 s)

Upload de video (mp4, max 50 MB) bij *Demo video* in het portal en klik daarna op *Submit for review*.
