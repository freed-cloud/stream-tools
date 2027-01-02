// Kliplab-server: houdt de app-geheimen van Google, Instagram, TikTok en Twitch buiten de app.
// De app op de pc doet het inloggen zelf (browser + 127.0.0.1); deze server ruilt alleen de
// inlogcode om voor tokens en ververst ze. Er wordt niets opgeslagen of gelogd.
//
// Instellen (Cloudflare): wrangler secret put GOOGLE_CLIENT_SECRET / INSTAGRAM_APP_SECRET / TIKTOK_CLIENT_SECRET
// en de openbare ID's in wrangler.toml [vars].

import { account } from './account.js';
import { abonnement } from './abonnement.js';
import { telefoon } from './telefoon.js';
import { telefoonApp } from './telefoon-app.js';
import { kijklink } from './kijklink.js';

const TIKTOK_REDIRECT = 'http://127.0.0.1:53682/tiktok/';
// Twitch staat voor een app op de pc alleen http://localhost toe; dit adres staat zo in de Twitch-app (dev.twitch.tv).
const TWITCH_REDIRECT = 'http://localhost:53682/twitch/';
const GOOGLE_REDIRECT = /^http:\/\/127\.0\.0\.1:\d{2,5}\/?$/;

export default {
  async fetch(request, env) {
    try {
      return await route(request, env);
    } catch (e) {
      console.error('Kliplab-server fout:', e && e.stack ? e.stack : e);   // zichtbaar in de Worker-logs
      return json({ error: 'server_error', error_description: 'Er ging iets mis op de Kliplab-server.' }, 500);
    }
  },
};

export async function route(request, env, doFetch = fetch) {
  const url = new URL(request.url);
  const p = url.pathname.replace(/\/+$/, '') || '/';

  if (p === '/account' || p.startsWith('/account/')) return account(request, env, p);
  if (p === '/abonnement' || p.startsWith('/abonnement/')) return abonnement(request, env, p);
  if (p.startsWith('/telefoon/')) return telefoon(request, env, p);
  if (p === '/app' || p.startsWith('/app/')) return telefoonApp(request, p, env);
  if (p.startsWith('/live/') || p === '/kijklink/stand') return kijklink(request, env, p, doFetch);
  if (request.method === 'GET' && p === '/') return new Response('Kliplab-server', { headers: { 'content-type': 'text/plain; charset=utf-8' } });
  if (request.method === 'GET' && p === '/config') return json(publicConfig(env));
  if (request.method === 'GET' && p === '/terug/instagram') return instagramTerug(url);
  if (request.method === 'GET' && p === '/twitch/game') return twitchGame(url, env, doFetch);
  if (request.method === 'GET' && p === '/twitch/kanaal') return twitchKanaal(url, env, doFetch);
  if (request.method !== 'POST') return json({ error: 'not_found' }, 404);

  const body = await readBody(request);
  switch (p) {
    case '/google/token':
      if (!GOOGLE_REDIRECT.test(body.redirect_uri || '')) return fout('invalid_request', 'redirect_uri hoort 127.0.0.1 te zijn.');
      if (!body.code || !body.code_verifier) return fout('invalid_request', 'code en code_verifier zijn nodig.');
      return proxyForm(doFetch, 'https://oauth2.googleapis.com/token', {
        client_id: env.GOOGLE_CLIENT_ID, client_secret: env.GOOGLE_CLIENT_SECRET, grant_type: 'authorization_code',
        code: body.code, code_verifier: body.code_verifier, redirect_uri: body.redirect_uri,
      });
    case '/google/refresh':
      if (!body.refresh_token) return fout('invalid_request', 'refresh_token is nodig.');
      return proxyForm(doFetch, 'https://oauth2.googleapis.com/token', {
        client_id: env.GOOGLE_CLIENT_ID, client_secret: env.GOOGLE_CLIENT_SECRET, grant_type: 'refresh_token', refresh_token: body.refresh_token,
      });
    case '/tiktok/token':
      if (body.redirect_uri !== TIKTOK_REDIRECT) return fout('invalid_request', 'redirect_uri klopt niet.');
      if (!body.code || !body.code_verifier) return fout('invalid_request', 'code en code_verifier zijn nodig.');
      return proxyForm(doFetch, 'https://open.tiktokapis.com/v2/oauth/token/', {
        client_key: env.TIKTOK_CLIENT_KEY, client_secret: env.TIKTOK_CLIENT_SECRET, grant_type: 'authorization_code',
        code: body.code, code_verifier: body.code_verifier, redirect_uri: TIKTOK_REDIRECT,
      });
    case '/tiktok/refresh':
      if (!body.refresh_token) return fout('invalid_request', 'refresh_token is nodig.');
      return proxyForm(doFetch, 'https://open.tiktokapis.com/v2/oauth/token/', {
        client_key: env.TIKTOK_CLIENT_KEY, client_secret: env.TIKTOK_CLIENT_SECRET, grant_type: 'refresh_token', refresh_token: body.refresh_token,
      });
    case '/twitch/token':
      // Twitch koppelen: Kliplab maakt daarna zelf Twitch-clips uit je opgeslagen uitzendingen (Create Clip From VOD).
      if (body.redirect_uri !== TWITCH_REDIRECT) return fout('invalid_request', 'redirect_uri klopt niet.');
      if (!body.code) return fout('invalid_request', 'code is nodig.');
      if (!env.TWITCH_CLIENT_ID || !env.TWITCH_CLIENT_SECRET) return json({ error: 'niet_ingesteld', error_description: 'Twitch is nog niet ingesteld op de Kliplab-server.' }, 503);
      return proxyForm(doFetch, 'https://id.twitch.tv/oauth2/token', {
        client_id: env.TWITCH_CLIENT_ID, client_secret: env.TWITCH_CLIENT_SECRET, grant_type: 'authorization_code',
        code: body.code, redirect_uri: TWITCH_REDIRECT,
      });
    case '/twitch/refresh':
      if (!body.refresh_token) return fout('invalid_request', 'refresh_token is nodig.');
      if (!env.TWITCH_CLIENT_ID || !env.TWITCH_CLIENT_SECRET) return json({ error: 'niet_ingesteld', error_description: 'Twitch is nog niet ingesteld op de Kliplab-server.' }, 503);
      return proxyForm(doFetch, 'https://id.twitch.tv/oauth2/token', {
        client_id: env.TWITCH_CLIENT_ID, client_secret: env.TWITCH_CLIENT_SECRET, grant_type: 'refresh_token', refresh_token: body.refresh_token,
      });
    case '/instagram/token':
      return instagramToken(doFetch, env, url, body);
    default:
      return json({ error: 'not_found' }, 404);
  }
}

export function publicConfig(env) {
  return {
    versie: 1,
    // De telefoonapp heeft een tabblad TikTok (clips uitkiezen). Een pc stuurt die clips pas als dit er staat.
    telefoon_tiktok: true,
    google_client_id: env.GOOGLE_CLIENT_ID || '',
    // Meta-app-ID en de configuratie-ID van "API setup with Unified login" (Facebook Login for Business).
    instagram_app_id: env.INSTAGRAM_APP_ID || '',
    instagram_config_id: env.INSTAGRAM_CONFIG_ID || '',
    // TikTok: net als Twitch alleen als ook het geheim er staat; anders kan koppelen niet.
    tiktok_client_key: env.TIKTOK_CLIENT_KEY && env.TIKTOK_CLIENT_SECRET ? env.TIKTOK_CLIENT_KEY : '',
    // true zodra TikTok de Direct Post-audit heeft goedgekeurd; tot dan gaat TikTok via de inbox.
    tiktok_direct_post: env.TIKTOK_DIRECT_POST === 'true',
    // Twitch: alleen als ook het geheim op de server staat (anders kan koppelen niet).
    twitch_client_id: env.TWITCH_CLIENT_ID && env.TWITCH_CLIENT_SECRET ? env.TWITCH_CLIENT_ID : '',
  };
}

// Instagram staat alleen https-redirects toe. Deze pagina stuurt het antwoord door naar Kliplab op de pc.
// De poort staat achter de laatste punt in "state" (state = willekeurig + '.' + poort).
function instagramTerug(url) {
  const state = url.searchParams.get('state') || '';
  const poort = Number(state.split('.').pop());
  if (!Number.isInteger(poort) || poort < 1024 || poort > 65535) return new Response('Onbekende aanvraag.', { status: 400 });
  const doel = new URL(`http://127.0.0.1:${poort}/instagram/`);
  for (const k of ['code', 'state', 'error', 'error_reason', 'error_description']) {
    let v = url.searchParams.get(k);
    if (v === null) continue;
    if (k === 'code') v = v.replace(/#_$/, '');
    doel.searchParams.set(k, v);
  }
  return new Response(null, { status: 302, headers: { location: doel.toString(), 'cache-control': 'no-store' } });
}

// Instagram via Meta "Unified login" (Facebook Login for Business met config_id). De code wordt omgeruild
// voor een Business Integration System User-token; dat verloopt standaard niet.
// Nieuwe Meta-apps kunnen de oudere "Instagram Login" (api.instagram.com) niet meer instellen.
const META_VERSIE = 'v23.0';
async function instagramToken(doFetch, env, url, body) {
  if (!body.code) return fout('invalid_request', 'code is nodig.');
  const q = new URLSearchParams({
    client_id: env.INSTAGRAM_APP_ID, client_secret: env.INSTAGRAM_APP_SECRET,
    redirect_uri: `${url.origin}/terug/instagram`, code: String(body.code).replace(/#_$/, ''),
  });
  const r = await doFetch(`https://graph.facebook.com/${META_VERSIE}/oauth/access_token?${q}`);
  const t = await r.json().catch(() => ({}));
  if (!r.ok || !t.access_token) return json(t, r.ok ? 400 : r.status);
  return json({ access_token: t.access_token, token_type: t.token_type || '', expires_in: t.expires_in || 0 });
}

// Welke game speelt een kanaal nu op Twitch (de categorie van de stream)? Kliplab vraagt dit tijdens het opnemen,
// zodat clips vanzelf de juiste game krijgen. Alleen openbare gegevens; er wordt niets opgeslagen.
// Instellen: TWITCH_CLIENT_ID in [vars] en wrangler secret put TWITCH_CLIENT_SECRET (app op dev.twitch.tv).
let twitchToken = { token: '', tot: 0 };
export function resetTwitchToken() { twitchToken = { token: '', tot: 0 }; }
async function twitchAppToken(env, doFetch, opnieuw = false) {
  if (!opnieuw && twitchToken.token && Date.now() < twitchToken.tot) return twitchToken.token;
  const r = await doFetch('https://id.twitch.tv/oauth2/token', {
    method: 'POST', headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ client_id: env.TWITCH_CLIENT_ID, client_secret: env.TWITCH_CLIENT_SECRET, grant_type: 'client_credentials' }),
  });
  const t = await r.json().catch(() => ({}));
  if (!r.ok || !t.access_token) return '';
  twitchToken = { token: t.access_token, tot: Date.now() + Math.max(60, (t.expires_in || 3600) - 300) * 1000 };
  return twitchToken.token;
}
async function twitchGame(url, env, doFetch) {
  const login = String(url.searchParams.get('login') || '').trim().toLowerCase().replace(/^[@#]/, '');
  if (!/^[a-z0-9_]{3,25}$/.test(login)) return fout('invalid_request', 'login (Twitch-kanaalnaam) klopt niet.');
  if (!env.TWITCH_CLIENT_ID || !env.TWITCH_CLIENT_SECRET) return json({ error: 'niet_ingesteld', error_description: 'Twitch is nog niet ingesteld op de Kliplab-server.' }, 503);
  for (let poging = 0; poging < 2; poging++) {
    const token = await twitchAppToken(env, doFetch, poging > 0);
    if (!token) return json({ error: 'twitch_fout', error_description: 'Twitch gaf geen toegang (controleer TWITCH_CLIENT_ID en TWITCH_CLIENT_SECRET).' }, 502);
    const r = await doFetch(`https://api.twitch.tv/helix/streams?user_login=${encodeURIComponent(login)}`, {
      headers: { 'Client-Id': env.TWITCH_CLIENT_ID, Authorization: `Bearer ${token}` },
    });
    if (r.status === 401 && poging === 0) continue;          // token verlopen: een keer een nieuwe halen
    const j = await r.json().catch(() => ({}));
    if (!r.ok) return json({ error: 'twitch_fout', error_description: `Twitch gaf code ${r.status}.` }, 502);
    const s = Array.isArray(j.data) && j.data.length ? j.data[0] : null;
    return json({ live: !!s, game: s ? String(s.game_name || '') : '', game_id: s ? String(s.game_id || '') : '', started_at: s ? String(s.started_at || '') : '' });
  }
  return json({ error: 'twitch_fout', error_description: 'Twitch gaf geen toegang.' }, 502);
}

// Hoe staat een kanaal er op Twitch voor: titel, categorie, labels voor gevoelige inhoud en de titels van de laatste
// uitzendingen (nieuwste eerst). De Live-check kijkt daarnaar voor je live gaat. Alleen openbare gegevens; er wordt niets opgeslagen.
async function twitchKanaal(url, env, doFetch) {
  const login = String(url.searchParams.get('login') || '').trim().toLowerCase().replace(/^[@#]/, '');
  if (!/^[a-z0-9_]{3,25}$/.test(login)) return fout('invalid_request', 'login (Twitch-kanaalnaam) klopt niet.');
  if (!env.TWITCH_CLIENT_ID || !env.TWITCH_CLIENT_SECRET) return json({ error: 'niet_ingesteld', error_description: 'Twitch is nog niet ingesteld op de Kliplab-server.' }, 503);
  let token = await twitchAppToken(env, doFetch);
  const haal = async (pad) => {
    for (let poging = 0; ; poging++) {
      const r = await doFetch('https://api.twitch.tv/helix/' + pad, { headers: { 'Client-Id': env.TWITCH_CLIENT_ID, Authorization: `Bearer ${token}` } });
      if (r.status === 401 && poging === 0) {                // token verlopen: een keer een nieuwe halen
        token = await twitchAppToken(env, doFetch, true);
        if (token) continue;
      }
      const j = await r.json().catch(() => ({}));
      return { ok: r.ok, status: r.status, data: Array.isArray(j.data) ? j.data : [] };
    }
  };
  const mis = (status) => json({ error: 'twitch_fout', error_description: `Twitch gaf code ${status}.` }, 502);
  if (!token) return json({ error: 'twitch_fout', error_description: 'Twitch gaf geen toegang (controleer TWITCH_CLIENT_ID en TWITCH_CLIENT_SECRET).' }, 502);
  const u = await haal('users?login=' + encodeURIComponent(login));
  if (!u.ok) return mis(u.status);
  if (!u.data.length) return json({ gevonden: false });
  const id = encodeURIComponent(String(u.data[0].id));
  const [k, v] = await Promise.all([haal('channels?broadcaster_id=' + id), haal('videos?type=archive&first=5&user_id=' + id)]);
  if (!k.ok || !k.data.length) return mis(k.status);
  const c = k.data[0];
  return json({
    gevonden: true, titel: String(c.title || ''), game: String(c.game_name || ''),
    labels: (Array.isArray(c.content_classification_labels) ? c.content_classification_labels : []).map((l) => String(l && l.id ? l.id : l)),
    vorige: v.data.map((x) => String(x.title || '')),        // geen opgeslagen uitzendingen: leeg
  });
}

async function proxyForm(doFetch, target, fields) {
  const r = await doFetch(target, {
    method: 'POST', headers: { 'content-type': 'application/x-www-form-urlencoded' }, body: new URLSearchParams(fields),
  });
  const text = await r.text();
  return new Response(text, { status: r.status, headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' } });
}

async function readBody(request) {
  const type = request.headers.get('content-type') || '';
  try {
    if (type.includes('application/json')) return (await request.json()) || {};
    return Object.fromEntries(new URLSearchParams(await request.text()));
  } catch { return {}; }
}

function fout(error, beschrijving) { return json({ error, error_description: beschrijving }, 400); }
function json(obj, status = 200) {
  return new Response(JSON.stringify(obj), { status, headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' } });
}
