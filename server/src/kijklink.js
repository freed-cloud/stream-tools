// Kijklink: de link naar je Twitch-kanaal voor in je bio. Links in de tekst van een Reel, Short of TikTok zijn niet
// aanklikbaar; die in je profiel wel. Elk platform krijgt een eigen link, zodat Kliplab weet waar kijkers vandaan komen.
//
//   GET /live/<kanaal>/<bron>   (iedereen)  -> door naar twitch.tv/<kanaal>; telt een klik. bron: i, y, t (of niets)
//   GET /kijklink/stand         (pc, Authorization: Bearer <Twitch-token van Kliplab>)
//                               -> { kanaal, links: { instagram, ... }, kliks: { instagram: 12, ... } }
//
// De eerste keer dat de pc de stand vraagt, gaat het tellen voor dat kanaal aan. Twitch bevestigt daarbij van wie het
// kanaal is, dus een ander kan jouw cijfers niet opvragen. Voor andere kanalen stuurt de link wel door, maar telt niets.
// Bewaard: alleen een totaal per kanaal en platform. Niet wie er klikte en niet wanneer. Om dubbele kliks te herkennen
// staat er een uur lang een HMAC van het internetadres en het soort browser in de tabel limieten.

import { telLimiet } from './account.js';

export const BRONNEN = { i: 'instagram', y: 'youtube', t: 'tiktok' };
// Voorvertoningen van apps en zoekmachines openen de link ook: dat zijn geen kijkers.
const BOT = /bot\b|bot\/|crawl|spider|slurp|facebookexternalhit|facebookcatalog|meta-external|whatsapp|telegram|discord|preview|embedly|skypeuripreview|headless|curl|wget|python|okhttp|go-http|monitor/i;
const DUBBEL_MINUTEN = 60;

const schemaKlaar = new WeakSet();
async function zorgVoorSchema(env) {
  if (schemaKlaar.has(env.DB)) return;
  await env.DB.prepare('CREATE TABLE IF NOT EXISTS kijklinks (kanaal TEXT PRIMARY KEY, gemaakt INTEGER NOT NULL)').run();
  await env.DB.prepare('CREATE TABLE IF NOT EXISTS kijkkliks (kanaal TEXT NOT NULL, bron TEXT NOT NULL, aantal INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (kanaal, bron))').run();
  schemaKlaar.add(env.DB);
}

export async function kijklink(request, env, pad, doFetch = fetch) {
  if (pad === '/kijklink/stand' && request.method === 'GET') return stand(request, env, doFetch);
  const m = /^\/live\/([a-z0-9_]{3,25})(?:\/([iyt]))?$/i.exec(pad);
  if (!m || (request.method !== 'GET' && request.method !== 'HEAD')) return json({ error: 'not_found' }, 404);
  const kanaal = m[1].toLowerCase(), bron = BRONNEN[(m[2] || '').toLowerCase()] || 'overig';
  // Tellen mag nooit in de weg zitten: gaat het mis, dan komt de kijker toch op Twitch.
  if (request.method === 'GET') { try { await tel(request, env, kanaal, bron); } catch (e) { console.error('Kijklink tellen:', e && e.message); } }
  return new Response(null, { status: 302, headers: { location: 'https://www.twitch.tv/' + kanaal, 'cache-control': 'no-store', 'referrer-policy': 'no-referrer', 'x-robots-tag': 'noindex' } });
}

async function tel(request, env, kanaal, bron) {
  if (!env.DB) return;
  const ua = request.headers.get('user-agent') || '';
  if (!ua || BOT.test(ua) || /prefetch|prerender/i.test((request.headers.get('sec-purpose') || '') + (request.headers.get('purpose') || ''))) return;
  await zorgVoorSchema(env);
  if (!(await env.DB.prepare('SELECT 1 AS ja FROM kijklinks WHERE kanaal = ?').bind(kanaal).first())) return;
  const ip = request.headers.get('cf-connecting-ip') || '';
  if (ip && (await telLimiet(env, 'kijk|' + kanaal + '|' + ip + '|' + ua, [1, DUBBEL_MINUTEN]))) return;
  await env.DB.prepare('INSERT INTO kijkkliks (kanaal, bron, aantal) VALUES (?, ?, 1) ON CONFLICT(kanaal, bron) DO UPDATE SET aantal = aantal + 1').bind(kanaal, bron).run();
}

async function stand(request, env, doFetch) {
  if (!env.DB || !env.TWITCH_CLIENT_ID) return json({ error: 'niet_ingesteld', error_description: 'De kijklink is op deze server nog niet ingesteld.' }, 503);
  const token = (/^Bearer ([A-Za-z0-9]+)$/.exec(request.headers.get('authorization') || '') || [])[1];
  if (!token) return json({ error: 'niet_ingelogd', error_description: 'Koppel eerst Twitch.' }, 401);
  const r = await doFetch('https://id.twitch.tv/oauth2/validate', { headers: { Authorization: 'OAuth ' + token } });
  if (r.status >= 500) return json({ error: 'twitch_fout', error_description: 'Twitch gaf geen antwoord.' }, 502);
  const v = await r.json().catch(() => ({}));
  const kanaal = String(v.login || '').toLowerCase();
  // Alleen een token dat via Kliplab is gemaakt (niet van een andere app).
  if (!r.ok || v.client_id !== env.TWITCH_CLIENT_ID || !/^[a-z0-9_]{3,25}$/.test(kanaal)) return json({ error: 'niet_ingelogd', error_description: 'Koppel Twitch opnieuw.' }, 401);
  await zorgVoorSchema(env);
  await env.DB.prepare('INSERT INTO kijklinks (kanaal, gemaakt) VALUES (?, ?) ON CONFLICT(kanaal) DO NOTHING').bind(kanaal, Date.now()).run();
  const basis = (env.APP_ADRES || new URL(request.url).origin).replace(/\/+$/, '') + '/live/' + kanaal;
  const links = {}, kliks = { overig: 0 };
  for (const [k, naam] of Object.entries(BRONNEN)) { links[naam] = basis + '/' + k; kliks[naam] = 0; }
  const rijen = await env.DB.prepare('SELECT bron, aantal FROM kijkkliks WHERE kanaal = ?').bind(kanaal).all();
  for (const x of rijen.results) kliks[x.bron] = x.aantal;
  return json({ kanaal, links, kliks });
}

function json(obj, status = 200) {
  return new Response(JSON.stringify(obj), { status, headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' } });
}
