# TikTok-aanvraag (productie-app Kliplab)

## Invullen in het TikTok Developer Portal

- **App name:** Kliplab
- **Category:** Entertainment (of Video)
- **Description (en):** Kliplab is a Windows desktop app for streamers. It turns Twitch stream recordings into short vertical clips and lets the creator publish them to TikTok after reviewing each post.
- **Website / Terms / Privacy:**
  - https://freddydenhaan.com/kliplab/
  - https://freddydenhaan.com/clip-poster/voorwaarden.html
  - https://freddydenhaan.com/clip-poster/privacy.html
- **Platform:** Desktop (Windows). Redirect URI: `http://127.0.0.1:*/tiktok/`
- **Products:** Login Kit, Content Posting API (Direct Post aan)
- **Scopes:** user.info.basic, video.upload, video.publish

## Uitleg voor de reviewer (Engels, plakken in "Explain how each product and scope works")

> Kliplab is a desktop app (Windows) used by small streamers, starting with the Twitch channel playingparentsnl. It cuts stream recordings into short vertical clips.
>
> **Login Kit + user.info.basic:** the creator clicks "Socials koppelen" > "TikTok koppelen" (Connect TikTok) in Kliplab. The TikTok authorization page opens in the browser (PKCE, loopback redirect to 127.0.0.1). After login, Kliplab shows the creator's display name and avatar so they can see which account will receive the post.
>
> **Content Posting API, video.upload + video.publish (Direct Post):** the creator selects a clip and clicks "Post on TikTok". Kliplab first calls creator_info/query and shows a posting screen with: the creator's nickname, a video preview, an editable title, a privacy level dropdown filled from privacy_level_options with no default selected, the comment/duet/stitch switches (off by default, disabled when the creator has them disabled), the commercial content disclosure ("Your brand" / "Branded content") and the music usage confirmation. The Post button stays disabled until the creator has chosen a privacy level. Nothing is ever posted automatically. After posting, Kliplab polls publish/status/fetch and tells the creator when the video is processed.
>
> Tokens are stored encrypted on the creator's own PC (Windows DPAPI). Kliplab has no server and does not collect data. Users can disconnect at any time in the app.

## Demovideo (1 tot 2 minuten, schermopname met OBS)

Neem het hele scherm op, zonder geluid of met Engelse tekst in beeld. Gebruik de sandbox-app (staat op SELF_ONLY, dat mag in de demo).

1. **Kliplab openen.** Toon het hoofdscherm met de lijst clips onder *Posten*. (5 s)
2. **TikTok koppelen.** Ga naar *Posten*, klik *Socials koppelen* > *TikTok koppelen*. De TikTok-inlogpagina opent in de browser met de naam van de app en de gevraagde rechten. Log in en klik *Authorize*. Terug in Kliplab staat "Gekoppeld als ..." met je TikTok-naam. (30 s)
3. **Clip kiezen.** Selecteer een clip en klik *Post op TikTok*. (5 s)
4. **Postscherm laten zien.** Wijs met de muis langs: TikTok-naam, videovoorbeeld, titel, privacy-keuze zonder standaard, de schakelaars voor reacties/duet/stitch, de commerciële-inhoud-melding en de toestemmingstekst. Laat zien dat *Posten* grijs blijft tot je een privacy kiest. (30 s)
5. **Posten.** Kies *Alleen ik* (SELF_ONLY), klik *Posten*. Laat de statusmelding zien tot "Verwerkt". (20 s)
6. **Resultaat in TikTok.** Open TikTok (app of web) en laat de geposte video zien in je profiel. (10 s)

Upload de video (mp4, max 50 MB) bij *Demo video* in het portal en klik daarna op *Submit for review*.
