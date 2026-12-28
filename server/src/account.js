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
//   POST /account/wachtwoord/vergeten { email }                      -> { ok }  (altijd, verraadt niet of het account bestaat)
//   POST /account/wachtwoord/nieuw    { email, code, wachtwoord }    -> { ok }  (code uit de e-mail)
//   GET  /account/email/bevestig?t=   (link uit de e-mail)           -> HTML-pagina
//   POST /account/email/opnieuw       (Authorization: Bearer sessie) -> { ok }
// E-mail gaat via Resend (geheim RESEND_API_KEY, afzender MAIL_VAN). Zonder sleutel werkt alles behalve
// wachtwoord vergeten (503) en de bevestigingsmail (wordt overgeslagen).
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
const RESET_MINUTEN = 30;              // geldigheid van de code uit de wachtwoord-vergeten-mail
const RESET_WACHT_MINUTEN = 2;         // niet vaker dan dit een nieuwe mail sturen
const BEVESTIG_DAGEN = 7;              // geldigheid van de bevestigingslink
const MAIL_VAN = 'Kliplab <kliplab@freddydenhaan.com>';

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
  await zorgVoorSchema(env);
  if (request.method === 'GET' && pad === '/account/status') return json({ accounts: true, email: !!env.RESEND_API_KEY });
  if (request.method === 'GET' && pad === '/account/ik') return ik(request, env);
  if (request.method === 'GET' && pad === '/account/email/bevestig') return emailBevestigen(env, new URL(request.url).searchParams.get('t'));
  if (request.method !== 'POST') return json({ error: 'not_found' }, 404);
  const body = await leesJson(request);
  const basis = new URL(request.url).origin;
  switch (pad) {
    case '/account/registreer': return registreer(env, body);
    case '/account/registreer/bevestig': return bevestig(env, body, basis);
    case '/account/login': return login(env, body);
    case '/account/login/code': return loginCode(env, body);
    case '/account/uitloggen': return uitloggen(request, env);
    case '/account/wachtwoord/vergeten': return wachtwoordVergeten(env, body);
    case '/account/wachtwoord/nieuw': return wachtwoordNieuw(env, body);
    case '/account/email/opnieuw': return emailOpnieuw(request, env, basis);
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

async function bevestig(env, b, basis) {
  const tok = await pakToken(env, b.setup_token, 'setup');
  if (!tok) return fout('verlopen', 'De instelling is verlopen. Begin opnieuw met een account maken.', 401);
  const u = await env.DB.prepare('SELECT * FROM users WHERE id = ?').bind(tok.user_id).first();
  const stap = await checkTotp(env, u, b.code);
  if (!stap) return codeFout(tok, 'De code klopt niet. Kijk of de tijd op je telefoon goed staat en probeer de nieuwste code.');
  await env.DB.prepare('UPDATE users SET totp_actief = 1, laatste_stap = ? WHERE id = ?').bind(stap, u.id).run();
  await env.DB.prepare('DELETE FROM tokens WHERE hash = ?').bind(tok.hash).run();
  const herstelcodes = await maakHerstelcodes(env, u.id);
  const sessie = await maakToken(env, u.id, 'sessie', SESSIE_DAGEN * 86400000);
  // Bevestigingsmail: mislukt die (of is e-mail niet ingesteld), dan werkt het account gewoon.
  await stuurBevestiging(env, u, basis);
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
  // De poging telt mee voordat het wachtwoord wordt gecontroleerd: zie pogingNemen.
  const poging = u.totp_actief ? await pogingNemen(env, u.id) : 0;
  if (u.totp_actief && !poging) return opSlot(await slotVan(env, u.id));
  if (!(await wachtwoordKlopt(u, b.wachtwoord))) {
    if (poging) await pogingFout(env, u.id, poging);
    return algemeen();
  }
  if (poging) await pogingTerug(env, u.id);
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
  const poging = await pogingNemen(env, u.id);
  if (!poging) return opSlot(await slotVan(env, u.id));

  if (b.herstelcode) {
    const h = await sha256Hex(normHerstel(b.herstelcode));
    const r = await env.DB.prepare('UPDATE herstelcodes SET gebruikt = ? WHERE user_id = ? AND hash = ? AND gebruikt = 0').bind(nu(), u.id, h).run();
    if (!r.meta?.changes) { await pogingFout(env, u.id, poging); return codeFout(tok, 'Deze herstelcode klopt niet of is al gebruikt.'); }
  } else {
    const stap = await checkTotp(env, u, b.code);
    if (!stap) { await pogingFout(env, u.id, poging); return codeFout(tok, 'De code klopt niet. Probeer de nieuwste code uit je authenticator-app.'); }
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
  const u = await env.DB.prepare('SELECT email_bevestigd FROM users WHERE id = ?').bind(g.id).first();
  return json({ email: g.email, herstelcodes_over: await herstelOver(env, g.id), email_bevestigd: !!(u && u.email_bevestigd) });
}

// ---------------------------------------------------------------- e-mail: wachtwoord vergeten en bevestigen

async function wachtwoordVergeten(env, b) {
  if (!env.RESEND_API_KEY) return fout('niet_ingesteld', 'Wachtwoord herstellen per e-mail werkt nog niet. Neem contact op via freddydenhaan.com.', 503);
  const email = normEmail(b.email);
  if (!email) return fout('ongeldig_email', 'Vul een geldig e-mailadres in.');
  const ok = json({ ok: true });
  const u = await env.DB.prepare('SELECT * FROM users WHERE email = ? AND totp_actief = 1').bind(email).first();
  if (!u) return ok;                                  // zelfde antwoord: verraadt niet of het account bestaat
  const recent = await env.DB.prepare("SELECT COUNT(*) AS n FROM tokens WHERE user_id = ? AND soort = 'reset' AND verloopt > ?")
    .bind(u.id, nu() + (RESET_MINUTEN - RESET_WACHT_MINUTEN) * 60000).first();
  if (recent && recent.n) return ok;                  // net al een mail gestuurd
  await env.DB.prepare("DELETE FROM tokens WHERE user_id = ? AND soort = 'reset'").bind(u.id).run();
  const code = maakMailcode();
  await env.DB.prepare("INSERT INTO tokens (hash, user_id, soort, verloopt, pogingen) VALUES (?, ?, 'reset', ?, 0)")
    .bind(await sha256Hex('reset:' + u.id + ':' + code.replace('-', '')), u.id, nu() + RESET_MINUTEN * 60000).run();
  const tekst = `Hoi,\n\nJe hebt gevraagd om een nieuw wachtwoord voor Kliplab. Vul deze code in Kliplab in:\n\n    ${code}\n\n`
    + `De code werkt ${RESET_MINUTEN} minuten. Daarna heb je nog steeds de code uit je authenticator-app nodig om in te loggen.\n\n`
    + 'Heb je dit niet zelf gevraagd? Dan kun je deze mail negeren: je wachtwoord blijft hetzelfde.\n\nKliplab';
  const verstuurd = await stuurMail(env, email, 'Je code voor een nieuw Kliplab-wachtwoord', tekst);
  if (!verstuurd) return fout('mail_mislukt', 'De e-mail kon nu niet worden verstuurd. Probeer het over een paar minuten opnieuw.', 502);
  return ok;
}

async function wachtwoordNieuw(env, b) {
  const email = normEmail(b.email);
  const u = email ? await env.DB.prepare('SELECT * FROM users WHERE email = ? AND totp_actief = 1').bind(email).first() : null;
  const ongeldig = () => fout('onjuiste_code', 'Deze code klopt niet of is verlopen. Vraag een nieuwe aan.', 401);
  if (!u) return ongeldig();
  if (u.slot_tot > nu()) return opSlot(u);
  const poging = await pogingNemen(env, u.id);
  if (!poging) return opSlot(await slotVan(env, u.id));
  const code = String(b.code || '').toUpperCase().replace(/[^A-Z0-9]/g, '');
  const tok = code ? await env.DB.prepare("SELECT * FROM tokens WHERE hash = ? AND soort = 'reset' AND user_id = ?")
    .bind(await sha256Hex('reset:' + u.id + ':' + code), u.id).first() : null;
  if (!tok || tok.verloopt < nu()) {
    await pogingFout(env, u.id, poging);              // gokken kost pogingen: na 5 keer op slot
    return ongeldig();
  }
  const pwFout = checkWachtwoord(b.wachtwoord, email);
  if (pwFout) { await pogingTerug(env, u.id); return fout('zwak_wachtwoord', pwFout); }
  const zout = randomBytes(16);
  const hash = await pbkdf2(b.wachtwoord, zout, PBKDF2_RONDES);
  await env.DB.prepare('UPDATE users SET pw_hash = ?, pw_zout = ?, pw_rondes = ?, fouten = 0, slot_tot = 0, email_bevestigd = 1 WHERE id = ?')
    .bind(b64(hash), b64(zout), PBKDF2_RONDES, u.id).run();
  // Overal uitloggen: wie het oude wachtwoord kende, is er dan ook uit.
  await env.DB.prepare("DELETE FROM tokens WHERE user_id = ? AND soort IN ('reset', 'sessie', 'login')").bind(u.id).run();
  await stuurMail(env, email, 'Je Kliplab-wachtwoord is gewijzigd',
    'Hoi,\n\nHet wachtwoord van je Kliplab-account is zojuist gewijzigd. Was jij dit niet? Neem dan meteen contact op via freddydenhaan.com.\n\nKliplab');
  return json({ ok: true });
}

async function emailOpnieuw(request, env, basis) {
  const g = await sessieGebruiker(request, env);
  if (!g) return fout('geen_sessie', 'Log opnieuw in.', 401);
  if (!env.RESEND_API_KEY) return fout('niet_ingesteld', 'E-mail versturen werkt nog niet op deze server.', 503);
  const u = await env.DB.prepare('SELECT * FROM users WHERE id = ?').bind(g.id).first();
  if (u.email_bevestigd) return json({ ok: true, al_bevestigd: true });
  const recent = await env.DB.prepare("SELECT COUNT(*) AS n FROM tokens WHERE user_id = ? AND soort = 'email' AND verloopt > ?")
    .bind(u.id, nu() + (BEVESTIG_DAGEN * 1440 - RESET_WACHT_MINUTEN) * 60000).first();
  if (recent && recent.n) return json({ ok: true });
  if (!(await stuurBevestiging(env, u, basis))) return fout('mail_mislukt', 'De e-mail kon nu niet worden verstuurd. Probeer het later opnieuw.', 502);
  return json({ ok: true });
}

async function stuurBevestiging(env, u, basis) {
  if (!env.RESEND_API_KEY || !u || u.email_bevestigd) return false;
  await env.DB.prepare("DELETE FROM tokens WHERE user_id = ? AND soort = 'email'").bind(u.id).run();
  const t = await maakToken(env, u.id, 'email', BEVESTIG_DAGEN * 86400000);
  const link = basis + '/account/email/bevestig?t=' + encodeURIComponent(t);
  return stuurMail(env, u.email, 'Bevestig je e-mailadres voor Kliplab',
    `Hoi,\n\nWelkom bij Kliplab! Klik op deze link om je e-mailadres te bevestigen:\n\n${link}\n\n`
    + 'Dan kun je je wachtwoord herstellen als je het ooit vergeet.\n\nHeb je geen Kliplab-account gemaakt? Dan kun je deze mail negeren.\n\nKliplab');
}

async function emailBevestigen(env, t) {
  const tok = await pakToken(env, t, 'email');
  if (!tok) return pagina('Deze link werkt niet meer', 'De link is verlopen of al gebruikt. Je kunt in Kliplab een nieuwe aanvragen.', 400);
  await env.DB.prepare('UPDATE users SET email_bevestigd = 1 WHERE id = ?').bind(tok.user_id).run();
  await env.DB.prepare("DELETE FROM tokens WHERE user_id = ? AND soort = 'email'").bind(tok.user_id).run();
  return pagina('E-mailadres bevestigd', 'Dank je! Je kunt dit venster sluiten en verder in Kliplab.');
}

// Verstuurt een gewone tekstmail via Resend. Geeft true als Resend hem aannam.
async function stuurMail(env, aan, onderwerp, tekst) {
  if (!env.RESEND_API_KEY) return false;
  try {
    const doFetch = env.__fetch || fetch;            // (__fetch alleen in de tests)
    const r = await doFetch('https://api.resend.com/emails', {
      method: 'POST',
      headers: { authorization: 'Bearer ' + String(env.RESEND_API_KEY).trim(), 'content-type': 'application/json' },
      body: JSON.stringify({ from: env.MAIL_VAN || MAIL_VAN, to: [aan], subject: onderwerp, text: tekst }),
    });
    if (!r.ok) console.error('Resend gaf', r.status, (await r.text()).slice(0, 300));
    return r.ok;
  } catch (e) {
    console.error('Mail versturen mislukt:', e && e.message);
    return false;
  }
}
// Code van 8 tekens (zonder 0/O en 1/I/L), getoond als ABCD-EFGH.
function maakMailcode() {
  const tekens = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  const c = Array.from(randomBytes(8), (x) => tekens[x % tekens.length]).join('');
  return c.slice(0, 4) + '-' + c.slice(4);
}
function pagina(kop, tekst, status = 200) {
  const esc = (x) => String(x).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);
  const html = `<!DOCTYPE html><html lang="nl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${esc(kop)} - Kliplab</title>`
    + '<style>body{margin:0;background:#07090D;color:#F2F5FA;font:16px/1.5 "Segoe UI",system-ui,sans-serif;display:grid;place-items:center;min-height:100vh}'
    + 'main{max-width:420px;padding:32px;background:#10141B;border:1px solid #222A37;border-radius:14px}h1{margin:0 0 8px;font-size:22px;color:#C8F560}</style></head>'
    + `<body><main><h1>${esc(kop)}</h1><p>${esc(tekst)}</p></main></body></html>`;
  return new Response(html, { status, headers: { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store' } });
}
// Kolom email_bevestigd is later toegevoegd: bestaat hij nog niet in de live database, dan nu toevoegen.
let schemaKlaar = false;
async function zorgVoorSchema(env) {
  if (schemaKlaar) return;
  try { await env.DB.prepare('ALTER TABLE users ADD COLUMN email_bevestigd INTEGER NOT NULL DEFAULT 0').run(); } catch { /* bestaat al */ }
  schemaKlaar = true;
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
// Pakt een token en telt meteen een poging mee, in een enkele databaseopdracht. Eerst lezen en later ophogen liet
// verzoeken die tegelijk binnenkwamen allemaal door: dan kon je met een token veel meer dan 5 codes proberen.
// Wie het token goed gebruikt, haalt het daarna weg; de meegetelde poging doet er dan niet meer toe.
async function pakToken(env, t, soort) {
  if (typeof t !== 'string' || !t) return null;
  const h = await sha256Hex(t);
  const r = await env.DB.prepare('UPDATE tokens SET pogingen = pogingen + 1 WHERE hash = ? AND soort = ? AND verloopt >= ? AND pogingen < ? RETURNING *')
    .bind(h, soort, nu(), MAX_POGINGEN_TOKEN).first();
  if (r) return r;
  await env.DB.prepare('DELETE FROM tokens WHERE hash = ? AND soort = ?').bind(h, soort).run();   // verlopen of op
  return null;
}
// tok.pogingen is hier al opgehoogd door pakToken.
function codeFout(tok, tekst) {
  const over = MAX_POGINGEN_TOKEN - tok.pogingen;
  return fout('onjuiste_code', over > 0 ? tekst : 'Te vaak een verkeerde code. Begin opnieuw.', 401);
}
// Mislukte pogingen per account: hoogstens MAX_FOUTEN, daarna SLOT_MINUTEN op slot. Een poging wordt geteld voordat
// hij wordt gecontroleerd, in een enkele databaseopdracht. Eerst lezen en na de controle ophogen liet verzoeken die
// tegelijk binnenkwamen allemaal door. Geeft het nummer van deze poging, of 0 als het account op slot zit.
async function pogingNemen(env, userId) {
  const t = nu();
  const r = await env.DB.prepare('UPDATE users SET fouten = fouten + 1 WHERE id = ? AND slot_tot <= ? AND fouten < ? RETURNING fouten')
    .bind(userId, t, MAX_FOUTEN).first();
  if (r) return Number(r.fouten);
  // Alle pogingen zijn uitgedeeld maar het slot staat er nog niet op (ze lopen nog, of een verzoek brak af): nu op slot.
  await env.DB.prepare('UPDATE users SET slot_tot = ?, fouten = 0 WHERE id = ? AND slot_tot <= ? AND fouten >= ?')
    .bind(t + SLOT_MINUTEN * 60000, userId, t, MAX_FOUTEN).run();
  return 0;
}
// De poging was fout. Was het de laatste, dan gaat het account op slot.
async function pogingFout(env, userId, poging) {
  if (poging < MAX_FOUTEN) return;
  const t = nu();
  await env.DB.prepare('UPDATE users SET slot_tot = ?, fouten = 0 WHERE id = ? AND slot_tot <= ?').bind(t + SLOT_MINUTEN * 60000, userId, t).run();
}
// De poging was goed: hij telt niet als fout.
async function pogingTerug(env, userId) {
  await env.DB.prepare('UPDATE users SET fouten = MAX(fouten - 1, 0) WHERE id = ?').bind(userId).run();
}
async function slotVan(env, userId) {
  const r = await env.DB.prepare('SELECT slot_tot FROM users WHERE id = ?').bind(userId).first();
  return { slot_tot: r ? Number(r.slot_tot) : 0 };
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
