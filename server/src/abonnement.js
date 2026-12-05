// Kliplab-abonnement via Paddle (Billing). Paddle regelt betalen en btw; deze server onthoudt alleen
// per Kliplab-account de status van het abonnement. Freemium: de basis (clips maken, posten, koppelen) blijft gratis
// en onbeperkt; alleen betaalde uitbreidingen vragen een actief abonnement (heeftAbonnement).
//
// Routes:
//   GET  /abonnement            (sessie)  -> { actief, status, tot }
//   POST /abonnement/kopen      (sessie)  -> { url } naar de betaalpagina van Paddle
//   POST /abonnement/paddle               webhook van Paddle (handtekening verplicht)
//
// Instellen: wrangler secret put PADDLE_API_KEY / PADDLE_WEBHOOK_SECRET, en PADDLE_PRICE_ID (+ PADDLE_SANDBOX) in wrangler.toml.

import { sessieGebruiker } from './account.js';

// Statussen van Paddle waarmee Kliplab werkt. past_due = betaling mislukt, Paddle probeert opnieuw: nog even doorwerken.
const GELDIG = new Set(['active', 'trialing', 'past_due']);
const MAX_LEEFTIJD_WEBHOOK = 5 * 60; // seconden

export async function abonnement(request, env, pad) {
  if (!env.DB) return json({ error: 'niet_ingesteld', error_description: 'Abonnementen zijn op deze server nog niet ingesteld.' }, 503);
  if (pad === '/abonnement/paddle' && request.method === 'POST') return webhook(request, env);

  const gebruiker = await sessieGebruiker(request, env);
  if (!gebruiker) return json({ error: 'niet_ingelogd', error_description: 'Log eerst in met je Kliplab-account.' }, 401);
  if (pad === '/abonnement' && request.method === 'GET') return json(await status(env, gebruiker.id));
  if (pad === '/abonnement/kopen' && request.method === 'POST') return kopen(env, gebruiker);
  return json({ error: 'not_found' }, 404);
}

// Voor betaalde uitbreidingen: true bij een geldige sessie met actief abonnement. De gratis basis (posten, koppelen) gebruikt dit niet.
export async function heeftAbonnement(request, env) {
  if (!env.DB) return false;
  const g = await sessieGebruiker(request, env);
  return !!g && (await status(env, g.id)).actief;
}

export async function status(env, userId) {
  const rij = await env.DB.prepare('SELECT status, tot FROM abonnementen WHERE user_id = ?').bind(userId).first();
  if (!rij) return { actief: false, status: 'geen', tot: null };
  return { actief: GELDIG.has(rij.status), status: rij.status, tot: rij.tot || null };
}

async function kopen(env, gebruiker, doFetch = fetch) {
  if (!env.PADDLE_API_KEY || !env.PADDLE_PRICE_ID) return json({ error: 'niet_ingesteld', error_description: 'Betalen is nog niet ingesteld.' }, 503);
  const huidig = await status(env, gebruiker.id);
  if (huidig.actief) return json({ error: 'al_actief', error_description: 'Je hebt al een actief abonnement.' }, 409);
  const r = await doFetch(paddleApi(env) + '/transactions', {
    method: 'POST',
    headers: { authorization: 'Bearer ' + env.PADDLE_API_KEY, 'content-type': 'application/json' },
    body: JSON.stringify({ items: [{ price_id: env.PADDLE_PRICE_ID, quantity: 1 }], custom_data: { kliplab_user: String(gebruiker.id) } }),
  });
  const j = await r.json().catch(() => ({}));
  const url = j && j.data && j.data.checkout && j.data.checkout.url;
  if (!r.ok || !url) return json({ error: 'paddle_fout', error_description: 'De betaalpagina kon niet worden gemaakt. Probeer het later opnieuw.' }, 502);
  return json({ url });
}
export { kopen as _kopen };

async function webhook(request, env) {
  if (!env.PADDLE_WEBHOOK_SECRET) return json({ error: 'niet_ingesteld' }, 503);
  const ruw = await request.text();
  if (!(await handtekeningKlopt(request.headers.get('paddle-signature'), ruw, env.PADDLE_WEBHOOK_SECRET))) {
    return json({ error: 'ongeldige_handtekening' }, 401);
  }
  let ev;
  try { ev = JSON.parse(ruw); } catch { return json({ error: 'ongeldig' }, 400); }
  if (!ev || typeof ev.event_type !== 'string' || !ev.event_type.startsWith('subscription.')) return json({ ok: true });
  const d = ev.data || {};
  const userId = Number(d.custom_data && d.custom_data.kliplab_user);
  if (!Number.isInteger(userId) || userId <= 0 || !d.id || !d.status) return json({ ok: true, genegeerd: true });
  const tot = (d.current_billing_period && d.current_billing_period.ends_at) || null;
  const moment = Date.parse(ev.occurred_at || '') || Date.now();
  // Nieuwere gebeurtenis wint; Paddle kan berichten in andere volgorde of dubbel sturen.
  await env.DB.prepare(
    `INSERT INTO abonnementen (user_id, paddle_id, klant_id, status, tot, bijgewerkt) VALUES (?, ?, ?, ?, ?, ?)
     ON CONFLICT(user_id) DO UPDATE SET paddle_id = excluded.paddle_id, klant_id = excluded.klant_id, status = excluded.status,
       tot = excluded.tot, bijgewerkt = excluded.bijgewerkt WHERE excluded.bijgewerkt >= abonnementen.bijgewerkt`,
  ).bind(userId, String(d.id), String(d.customer_id || ''), String(d.status), tot, moment).run();
  return json({ ok: true });
}

// Paddle-Signature: "ts=1671552777;h1=<hex>" ; h1 = HMAC-SHA256(secret, ts + ":" + ruwe body).
export async function handtekeningKlopt(kop, ruw, geheim, nuSec = Math.floor(Date.now() / 1000)) {
  if (!kop) return false;
  const delen = Object.fromEntries(kop.split(';').map((s) => s.trim().split('=')).filter((a) => a.length === 2));
  const ts = Number(delen.ts);
  if (!Number.isFinite(ts) || Math.abs(nuSec - ts) > MAX_LEEFTIJD_WEBHOOK) return false;
  const h1s = kop.split(';').map((s) => s.trim()).filter((s) => s.startsWith('h1=')).map((s) => s.slice(3).toLowerCase());
  if (!h1s.length) return false;
  const verwacht = await hmacHex(geheim, delen.ts + ':' + ruw);
  return h1s.some((h) => gelijk(h, verwacht));
}

function paddleApi(env) { return env.PADDLE_SANDBOX === 'true' ? 'https://sandbox-api.paddle.com' : 'https://api.paddle.com'; }
async function hmacHex(geheim, tekst) {
  const enc = new TextEncoder();
  const k = await crypto.subtle.importKey('raw', enc.encode(geheim), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  return [...new Uint8Array(await crypto.subtle.sign('HMAC', k, enc.encode(tekst)))].map((b) => b.toString(16).padStart(2, '0')).join('');
}
function gelijk(a, b) {
  if (a.length !== b.length) return false;
  let v = 0; for (let i = 0; i < a.length; i++) v |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return v === 0;
}
function json(obj, s = 200) { return new Response(JSON.stringify(obj), { status: s, headers: { 'content-type': 'application/json; charset=utf-8' } }); }
