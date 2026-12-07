// Kliplab-accounts: e-mail + wachtwoord + code uit een authenticator-app (TOTP). Tweestapsverificatie staat
// altijd aan: een account werkt pas nadat de eerste code uit de app is bevestigd.
//
// Opslag: Cloudflare D1 (binding DB, tabellen in server/schema.sql).
// Geheimen: ACCOUNT_SLEUTEL (32 bytes, base64) versleutelt de TOTP-geheimen in de database (AES-GCM).
// Wachtwoorden: PBKDF2-SHA256 met eigen zout per account. Sessies en herstelcodes: alleen hun SHA-256 staat opgeslagen.
//
// Routes (JSON):
//   POST /account/registreer          { email, wachtwoord }         -> { setup_token, geheim, otpauth, qr }
//   POST /account/registreer/bevestig { setup_token, code }         -> { sessie, verloopt, herstelcodes }
//   POST /account/login               { email, wachtwoord }         -> { login_token }  (409 niet_afgemaakt: app nog niet gekoppeld)
//   POST /account/login/code          { login_token, code | herstelcode } -> { sessie, verloopt, herstelcodes_over }
//   GET  /account/ik                  (Authorization: Bearer sessie) -> { email, herstelcodes_over }
//   POST /account/uitloggen           (Authorization: Bearer sessie) -> { ok }
// Andere delen van de server controleren een sessie met sessieGebruiker(request, env).

import { encode as qrEncode } from './vendor/uqr.js';

const PBKDF2_RONDES = 100000;          // maximum dat Cloudflare Workers toestaat
const SESSIE_DAGEN = 30;
const LOGIN_MINUTEN = 5;               // tijd tussen wachtwoord en code
const SETUP_MINUTEN = 30;              // tijd om de authenticator-app in te stellen
const MAX_FOUTEN = 5;                  // daarna gaat het account even op slot
const SLOT_MINUTEN = 15;
const MAX_POGINGEN_TOKEN = 5;          // codes proberen per login- of setup-token
const HERSTELCODES = 10;
const ISSUER = 'Kliplab';

const enc = new TextEncoder();
const nu = () => Date.now();

export async function account(request, env, pad) {
  if (!env.DB || !env.ACCOUNT_SLEUTEL) return json({ error: 'niet_ingesteld', error_description: 'Accounts zijn op deze server nog niet ingesteld.' }, 503);
  // Een verkeerd geplakte ACCOUNT_SLEUTEL maakte registreren onmogelijk (500 bij elke poging). Dan liever duidelijk
  // "niet ingesteld": de app opent dan zonder account, net als voordat er accounts waren.
  if (!sleutelBytes(env.ACCOUNT_SLEUTEL)) {
    console.error('ACCOUNT_SLEUTEL is geen geldige sleutel van 32 bytes (base64 of hex).');
    return json({ error: 'niet_ingesteld', error_description: 'Inloggen werkt nu even niet: de Kliplab-server is nog niet goed ingesteld.' }, 503);
  }
  if (request.method === 'GET' && pad === '/account/status') return json({ accounts: true });
  if (request.method === 'GET' && pad === '/account/ik') return ik(request, env);
  if (request.method !== 'POST') return json({ error: 'not_found' }, 404);
  const body = await leesJson(request);
  switch (pad) {
    case '/account/registreer': return registreer(env, body);
    case '/account/registreer/bevestig': return bevestig(env, body);
    case '/account/login': return login(env, body);
    case '/account/login/code': return loginCode(env, body);
    case '/account/uitloggen': return uitloggen(request, env);
    default: return json({ error: 'not_found' }, 404);
  }
}

// Voor andere routes: geeft { id, email } bij een geldige sessie, anders null.
export async function sessieGebruiker(request, env) {
  const t = bearer(request);
  if (!t || !env.DB) return null;
  const rij = await env.DB.prepare(
    "SELECT u.id, u.email FROM tokens t JOIN users u ON u.id = t.user_id WHERE t.hash = ? AND t.soort = 'sessie' AND t.verloopt > ? AND u.totp_actief = 1",
  ).bind(await sha256Hex(t), nu()).first();
  return rij ? { id: rij.id, email: rij.email } : null;
}

// ---------------------------------------------------------------- routes

async function registreer(env, b) {
  const email = normEmail(b.email);
  if (!email) return fout('ongeldig_email', 'Vul een geldig e-mailadres in.');
  const pwFout = checkWachtwoord(b.wachtwoord, email);
  if (pwFout) return fout('zwak_wachtwoord', pwFout);

  const bestaand = await env.DB.prepare('SELECT id, totp_actief, gemaakt, pw_hash, pw_zout, pw_rondes FROM users WHERE email = ?').bind(email).first();
  if (bestaand) {
    if (bestaand.totp_actief) return fout('bestaat_al', 'Er is al een account met dit e-mailadres. Log in.', 409);
    // Een registratie die nooit is afgemaakt (authenticator-app niet gekoppeld), mag opnieuw: meteen met
    // hetzelfde wachtwoord, en met een ander wachtwoord na de setup-tijd. Zo zit niemand vast.
    const zelfde = await wachtwoordKlopt(bestaand, b.wachtwoord);
    if (!zelfde && nu() - bestaand.gemaakt < SETUP_MINUTEN * 60000) return fout('bestaat_al', 'Er is al een account met dit e-mailadres. Log in.', 409);
    await verwijderGebruiker(env, bestaand.id);
  }

  const zout = randomBytes(16);
  const hash = await pbkdf2(b.wachtwoord, zout, PBKDF2_RONDES);
  const geheim = randomBytes(20);
  const geheimEnc = await versleutel(env, geheim);
  const r = await env.DB.prepare(
    'INSERT INTO users (email, pw_hash, pw_zout, pw_rondes, totp_enc, totp_actief, laatste_stap, fouten, slot_tot, gemaakt) VALUES (?, ?, ?, ?, ?, 0, 0, 0, 0, ?)',
  ).bind(email, b64(hash), b64(zout), PBKDF2_RONDES, geheimEnc, nu()).run();
  const userId = r.meta?.last_row_id;
  const setup = await maakToken(env, userId, 'setup', SETUP_MINUTEN * 60000);

  const g32 = base32(geheim);
  const otpauth = `otpauth://totp/${encodeURIComponent(ISSUER + ':' + email)}?secret=${g32}&issuer=${ISSUER}&algorithm=SHA1&digits=6&period=30`;
  const qr = qrEncode(otpauth, { ecc: 'M', border: 0 }).data.map((rij) => rij.map((x) => (x ? '1' : '0')).join(''));
  return json({ setup_token: setup, geheim: g32, otpauth, qr });
}

async function bevestig(env, b) {
  const tok = await pakToken(env, b.setup_token, 'setup');
  if (!tok) return fout('verlopen', 'De instelling is verlopen. Begin opnieuw met een account maken.', 401);
  const u = await env.DB.prepare('SELECT * FROM users WHERE id = ?').bind(tok.user_id).first();
  const stap = await checkTotp(env, u, b.code);
  if (!stap) return await codeFout(env, tok, 'De code klopt niet. Kijk of de tijd op je telefoon goed staat en probeer de nieuwste code.');
  await env.DB.prepare('UPDATE users SET totp_actief = 1, laatste_stap = ? WHERE id = ?').bind(stap, u.id).run();
  await env.DB.prepare('DELETE FROM tokens WHERE hash = ?').bind(tok.hash).run();
  const herstelcodes = await maakHerstelcodes(env, u.id);
  const sessie = await maakToken(env, u.id, 'sessie', SESSIE_DAGEN * 86400000);
  return json({ sessie, verloopt: nu() + SESSIE_DAGEN * 86400000, herstelcodes });
}

async function login(env, b) {
  const email = normEmail(b.email);
  const u = email ? await env.DB.prepare('SELECT * FROM users WHERE email = ?').bind(email).first() : null;
  const algemeen = () => fout('onjuist', 'E-mailadres of wachtwoord klopt niet.', 401);
  if (u && u.slot_tot > nu()) return opSlot(u);
  if (!u || typeof b.wachtwoord !== 'string') {
    await pbkdf2(String(b.wachtwoord || ''), randomBytes(16), PBKDF2_RONDES); // zelfde wachttijd, verraadt niet of het account bestaat
    return algemeen();
  }
  if (!(await wachtwoordKlopt(u, b.wachtwoord))) {
    if (u.totp_actief) await telFout(env, u);
    return algemeen();
  }
  // Wachtwoord klopt, maar de authenticator-app is bij het aanmaken nooit gekoppeld: de app maakt het account dan af.
  if (!u.totp_actief) return fout('niet_afgemaakt', 'Je account is nog niet af: de authenticator-app is nog niet gekoppeld.', 409);
  const login_token = await maakToken(env, u.id, 'login', LOGIN_MINUTEN * 60000);
  return json({ login_token });
}

async function loginCode(env, b) {
  const tok = await pakToken(env, b.login_token, 'login');
  if (!tok) return fout('verlopen', 'Dit duurde te lang. Log opnieuw in.', 401);
  const u = await env.DB.prepare('SELECT * FROM users WHERE id = ?').bind(tok.user_id).first();
  if (!u || !u.totp_actief) return fout('verlopen', 'Log opnieuw in.', 401);
  if (u.slot_tot > nu()) return opSlot(u);

  if (b.herstelcode) {
    const h = await sha256Hex(normHerstel(b.herstelcode));
    const r = await env.DB.prepare('UPDATE herstelcodes SET gebruikt = ? WHERE user_id = ? AND hash = ? AND gebruikt = 0').bind(nu(), u.id, h).run();
    if (!r.meta?.changes) { await telFout(env, u); return await codeFout(env, tok, 'Deze herstelcode klopt niet of is al gebruikt.'); }
  } else {
    const stap = await checkTotp(env, u, b.code);
    if (!stap) { await telFout(env, u); return await codeFout(env, tok, 'De code klopt niet. Probeer de nieuwste code uit je authenticator-app.'); }
    await env.DB.prepare('UPDATE users SET laatste_stap = ? WHERE id = ?').bind(stap, u.id).run();
  }
  await env.DB.prepare('UPDATE users SET fouten = 0, slot_tot = 0 WHERE id = ?').bind(u.id).run();
  await env.DB.prepare('DELETE FROM tokens WHERE hash = ? OR (user_id = ? AND verloopt < ?)').bind(tok.hash, u.id, nu()).run();
  const sessie = await maakToken(env, u.id, 'sessie', SESSIE_DAGEN * 86400000);
  return json({ sessie, verloopt: nu() + SESSIE_DAGEN * 86400000, herstelcodes_over: await herstelOver(env, u.id) });
}

async function ik(request, env) {
  const g = await sessieGebruiker(request, env);
  if (!g) return fout('geen_sessie', 'Log opnieuw in.', 401);
  return json({ email: g.email, herstelcodes_over: await herstelOver(env, g.id) });
}

async function uitloggen(request, env) {
  const t = bearer(request);
  if (t) await env.DB.prepare("DELETE FROM tokens WHERE hash = ? AND soort = 'sessie'").bind(await sha256Hex(t)).run();
  return json({ ok: true });
}

// ---------------------------------------------------------------- hulpjes

async function maakToken(env, userId, soort, ms) {
  const t = b64url(randomBytes(32));
  await env.DB.prepare('INSERT INTO tokens (hash, user_id, soort, verloopt, pogingen) VALUES (?, ?, ?, ?, 0)').bind(await sha256Hex(t), userId, soort, nu() + ms).run();
  return t;
}
async function pakToken(env, t, soort) {
  if (typeof t !== 'string' || !t) return null;
  const h = await sha256Hex(t);
  const r = await env.DB.prepare('SELECT * FROM tokens WHERE hash = ? AND soort = ?').bind(h, soort).first();
  if (!r) return null;
  if (r.verloopt < nu() || r.pogingen >= MAX_POGINGEN_TOKEN) { await env.DB.prepare('DELETE FROM tokens WHERE hash = ?').bind(h).run(); return null; }
  return r;
}
async function codeFout(env, tok, tekst) {
  await env.DB.prepare('UPDATE tokens SET pogingen = pogingen + 1 WHERE hash = ?').bind(tok.hash).run();
  const over = MAX_POGINGEN_TOKEN - tok.pogingen - 1;
  return fout('onjuiste_code', over > 0 ? tekst : 'Te vaak een verkeerde code. Begin opnieuw.', 401);
}
async function telFout(env, u) {
  const f = (u.fouten || 0) + 1;
  const slot = f >= MAX_FOUTEN ? nu() + SLOT_MINUTEN * 60000 : 0;
  await env.DB.prepare('UPDATE users SET fouten = ?, slot_tot = ? WHERE id = ?').bind(slot ? 0 : f, slot, u.id).run();
}
function opSlot(u) {
  const min = Math.max(1, Math.ceil((u.slot_tot - nu()) / 60000));
  return fout('op_slot', `Te veel mislukte pogingen. Probeer het over ${min} minuten opnieuw.`, 429);
}
async function verwijderGebruiker(env, id) {
  await env.DB.prepare('DELETE FROM tokens WHERE user_id = ?').bind(id).run();
  await env.DB.prepare('DELETE FROM herstelcodes WHERE user_id = ?').bind(id).run();
  await env.DB.prepare('DELETE FROM users WHERE id = ?').bind(id).run();
}
async function maakHerstelcodes(env, userId) {
  await env.DB.prepare('DELETE FROM herstelcodes WHERE user_id = ?').bind(userId).run();
  const tekens = 'abcdefghjkmnpqrstuvwxyz23456789';
  const codes = [];
  for (let i = 0; i < HERSTELCODES; i++) {
    const b = randomBytes(10);
    const c = Array.from(b, (x) => tekens[x % tekens.length]).join('');
    codes.push(c.slice(0, 5) + '-' + c.slice(5));
    await env.DB.prepare('INSERT INTO herstelcodes (user_id, hash, gebruikt) VALUES (?, ?, 0)').bind(userId, await sha256Hex(c)).run();
  }
  return codes;
}
async function herstelOver(env, userId) {
  const r = await env.DB.prepare('SELECT COUNT(*) AS n FROM herstelcodes WHERE user_id = ? AND gebruikt = 0').bind(userId).first();
  return r ? r.n : 0;
}
const normHerstel = (c) => String(c).toLowerCase().replace(/[^a-z0-9]/g, '');

// TOTP (RFC 6238): 6 cijfers, 30 seconden, 1 stap speling, elke stap maar 1 keer bruikbaar.
async function checkTotp(env, u, code) {
  code = String(code || '').replace(/\s/g, '');
  if (!/^\d{6}$/.test(code) || !u) return 0;
  const geheim = await ontsleutel(env, u.totp_enc);
  const stap = Math.floor(nu() / 30000);
  for (const s of [stap, stap - 1, stap + 1]) {
    if (s <= (u.laatste_stap || 0)) continue;
    if (gelijk(enc.encode(await totp(geheim, s)), enc.encode(code))) return s;
  }
  return 0;
}
export async function totp(geheim, stap) {
  const teller = new Uint8Array(8);
  let x = stap;
  for (let i = 7; i >= 0; i--) { teller[i] = x & 0xff; x = Math.floor(x / 256); }
  const k = await crypto.subtle.importKey('raw', geheim, { name: 'HMAC', hash: 'SHA-1' }, false, ['sign']);
  const h = new Uint8Array(await crypto.subtle.sign('HMAC', k, teller));
  const o = h[19] & 0xf;
  const n = ((h[o] & 0x7f) << 24) | (h[o + 1] << 16) | (h[o + 2] << 8) | h[o + 3];
  return String(n % 1000000).padStart(6, '0');
}

async function wachtwoordKlopt(u, wachtwoord) {
  if (typeof wachtwoord !== 'string' || !u.pw_hash) return false;
  return gelijk(await pbkdf2(wachtwoord, unb64(u.pw_zout), u.pw_rondes), unb64(u.pw_hash));
}
async function pbkdf2(wachtwoord, zout, rondes) {
  const k = await crypto.subtle.importKey('raw', enc.encode(wachtwoord), 'PBKDF2', false, ['deriveBits']);
  return new Uint8Array(await crypto.subtle.deriveBits({ name: 'PBKDF2', hash: 'SHA-256', salt: zout, iterations: rondes }, k, 256));
}
// ACCOUNT_SLEUTEL: 32 bytes als base64 (ook base64url) of als 64 hex-tekens. Spaties, enters en aanhalingstekens
// eromheen (makkelijk mee te plakken) worden genegeerd. Geeft null bij een ongeldige sleutel.
export function sleutelBytes(waarde) {
  const s = String(waarde || '').trim().replace(/^["']+|["']+$/g, '').replace(/\s+/g, '');
  if (/^[0-9a-fA-F]{64}$/.test(s)) return Uint8Array.from(s.match(/../g), (h) => parseInt(h, 16));
  try {
    const raw = unb64(s.replace(/-/g, '+').replace(/_/g, '/'));
    return raw.length === 32 ? raw : null;
  } catch { return null; }
}
async function aesSleutel(env) {
  const raw = sleutelBytes(env.ACCOUNT_SLEUTEL);
  if (!raw) throw new Error('ACCOUNT_SLEUTEL moet 32 bytes (base64 of hex) zijn.');
  return crypto.subtle.importKey('raw', raw, 'AES-GCM', false, ['encrypt', 'decrypt']);
}
async function versleutel(env, data) {
  const iv = randomBytes(12);
  const c = new Uint8Array(await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, await aesSleutel(env), data));
  return b64(iv) + '.' + b64(c);
}
async function ontsleutel(env, s) {
  const [iv, c] = String(s).split('.');
  return new Uint8Array(await crypto.subtle.decrypt({ name: 'AES-GCM', iv: unb64(iv) }, await aesSleutel(env), unb64(c)));
}

function normEmail(e) {
  if (typeof e !== 'string') return '';
  e = e.trim().toLowerCase();
  return e.length <= 254 && /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(e) ? e : '';
}
function checkWachtwoord(w, email) {
  if (typeof w !== 'string' || w.length < 10) return 'Kies een wachtwoord van minstens 10 tekens.';
  if (w.length > 200) return 'Dit wachtwoord is te lang.';
  if (w.toLowerCase() === email || /^(.)\1+$/.test(w) || /^(0123456789|1234567890|wachtwoord|password)/i.test(w)) return 'Dit wachtwoord is te makkelijk te raden. Kies een ander.';
  return '';
}
function bearer(request) {
  const m = /^Bearer\s+(\S+)$/i.exec(request.headers.get('authorization') || '');
  return m ? m[1] : '';
}
function gelijk(a, b) {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a[i] ^ b[i];
  return d === 0;
}
function randomBytes(n) { return crypto.getRandomValues(new Uint8Array(n)); }
async function sha256Hex(s) {
  const h = new Uint8Array(await crypto.subtle.digest('SHA-256', enc.encode(String(s))));
  return Array.from(h, (x) => x.toString(16).padStart(2, '0')).join('');
}
function b64(u) { let s = ''; for (const x of u) s += String.fromCharCode(x); return btoa(s); }
function unb64(s) { return Uint8Array.from(atob(String(s)), (c) => c.charCodeAt(0)); }
function b64url(u) { return b64(u).replace(/=+$/, '').replace(/\+/g, '-').replace(/\//g, '_'); }
export function base32(u) {
  const a = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  let bits = 0, waarde = 0, s = '';
  for (const x of u) {
    waarde = (waarde << 8) | x; bits += 8;
    while (bits >= 5) { s += a[(waarde >>> (bits - 5)) & 31]; bits -= 5; }
  }
  if (bits > 0) s += a[(waarde << (5 - bits)) & 31];
  return s;
}
async function leesJson(request) {
  try { return (await request.json()) || {}; } catch { return {}; }
}
function fout(error, beschrijving, status = 400) { return json({ error, error_description: beschrijving }, status); }
function json(obj, status = 200) {
  return new Response(JSON.stringify(obj), { status, headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' } });
}
