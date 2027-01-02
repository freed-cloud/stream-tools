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
const MAX_MAILS_DAG = 8;               // mails met een code of link per e-mailadres per 24 uur
// Limieten per internetadres (tabel limieten): [aantal, per hoeveel minuten]. Ruim genoeg voor een huishouden of kantoor.
const IP_INLOGGEN = [30, 15];          // wachtwoorden en codes samen
const IP_REGISTREREN = [10, 60];
const IP_VERGETEN = [10, 60];
const EMAIL_REGISTREREN = [10, 60];    // registreren met hetzelfde e-mailadres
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
  const soort = IP_LIMIET[pad];
  const ip = soort ? ipDeel(request.headers.get('cf-connecting-ip')) : '';
  if (ip) {
    const wacht = await telLimiet(env, soort[0] + '|ip|' + ip, soort[1]);
    if (wacht) return teVaak(wacht);
  }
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

const IP_LIMIET = {
  '/account/login': ['inloggen', IP_INLOGGEN], '/account/login/code': ['inloggen', IP_INLOGGEN], '/account/wachtwoord/nieuw': ['inloggen', IP_INLOGGEN],
  '/account/registreer': ['registreren', IP_REGISTREREN], '/account/wachtwoord/vergeten': ['vergeten', IP_VERGETEN],
};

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

  const wacht = await telLimiet(env, 'registreren|email|' + email, EMAIL_REGISTREREN);
  if (wacht) return teVaak(wacht);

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
  const tok = await pakPoging(env, b.setup_token, 'setup');
  if (!tok) return fout('verlopen', 'De instelling is verlopen. Begin opnieuw met een account maken.', 401);
  const u = await env.DB.prepare('SELECT * FROM users WHERE id = ?').bind(tok.user_id).first();
  const stap = await checkTotp(env, u, b.code);
  if (!stap) return codeFout(tok, 'De code klopt niet. Kijk of de tijd op je telefoon goed staat en probeer de nieuwste code.');
  const af = await env.DB.prepare('UPDATE users SET totp_actief = 1, laatste_stap = ? WHERE id = ? AND totp_actief = 0').bind(stap, u.id).run();
  if (!af.meta?.changes) return fout('verlopen', 'Dit account is al af. Log in.', 401);
  await env.DB.prepare('DELETE FROM tokens WHERE hash = ?').bind(tok.hash).run();
  const herstelcodes = await maakHerstelcodes(env, u.id);
  const sessie = await maakToken(env, u.id, 'sessie', SESSIE_DAGEN * 86400000);
  // Bevestigingsmail: mislukt die (of is e-mail niet ingesteld), dan werkt het account gewoon.
  if (env.RESEND_API_KEY && await magMailen(env, 'bevestig', u.email)) await stuurBevestiging(env, u, basis);
  return json({ sessie, verloopt: nu() + SESSIE_DAGEN * 86400000, herstelcodes });
}

async function login(env, b) {
  const email = normEmail(b.email);
  const u = email ? await env.DB.prepare('SELECT * FROM users WHERE email = ?').bind(email).first() : null;
  const algemeen = () => fout('onjuist', 'E-mailadres of wachtwoord klopt niet.', 401);
  if (!u || typeof b.wachtwoord !== 'string') {
    await pbkdf2(String(b.wachtwoord || ''), randomBytes(16), PBKDF2_RONDES); // zelfde wachttijd, verraadt niet of het account bestaat
    return algemeen();
  }
  const poging = await neemPoging(env, u.id);
  if (!poging) return opSlot(env, u.id);
  if (!(await wachtwoordKlopt(u, b.wachtwoord))) return algemeen();
  await geefPogingTerug(env, u.id, poging);
  // Wachtwoord klopt, maar de authenticator-app is bij het aanmaken nooit gekoppeld: de app maakt het account dan af.
  if (!u.totp_actief) return fout('niet_afgemaakt', 'Je account is nog niet af: de authenticator-app is nog niet gekoppeld.', 409);
  const login_token = await maakToken(env, u.id, 'login', LOGIN_MINUTEN * 60000);
  return json({ login_token });
}

async function loginCode(env, b) {
  const tok = await pakPoging(env, b.login_token, 'login');
  if (!tok) return fout('verlopen', 'Dit duurde te lang. Log opnieuw in.', 401);
  const u = await env.DB.prepare('SELECT * FROM users WHERE id = ?').bind(tok.user_id).first();
  if (!u || !u.totp_actief) return fout('verlopen', 'Log opnieuw in.', 401);
  if (!(await neemPoging(env, u.id))) return opSlot(env, u.id);

  if (b.herstelcode) {
    const h = await sha256Hex(normHerstel(b.herstelcode));
    const r = await env.DB.prepare('UPDATE herstelcodes SET gebruikt = ? WHERE user_id = ? AND hash = ? AND gebruikt = 0').bind(nu(), u.id, h).run();
    if (!r.meta?.changes) return codeFout(tok, 'Deze herstelcode klopt niet of is al gebruikt.');
  } else {
    const stap = await checkTotp(env, u, b.code);
    // De voorwaarde op laatste_stap: ook bij twee verzoeken tegelijk werkt een code maar een keer.
    const nieuw = stap ? await env.DB.prepare('UPDATE users SET laatste_stap = ? WHERE id = ? AND laatste_stap < ?').bind(stap, u.id, stap).run() : null;
    if (!nieuw?.meta?.changes) return codeFout(tok, 'De code klopt niet. Probeer de nieuwste code uit je authenticator-app.');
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
  if (!(await magMailen(env, 'reset', email))) return ok;   // net al een mail gestuurd, of te veel vandaag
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
  const poging = await neemPoging(env, u.id);         // gokken kost pogingen: na 5 keer op slot
  if (!poging) return opSlot(env, u.id);
  const code = String(b.code || '').toUpperCase().replace(/[^A-Z0-9]/g, '');
  const tok = code ? await env.DB.prepare("SELECT * FROM tokens WHERE hash = ? AND soort = 'reset' AND user_id = ?")
    .bind(await sha256Hex('reset:' + u.id + ':' + code), u.id).first() : null;
  if (!tok || tok.verloopt < nu()) return ongeldig();
  await geefPogingTerug(env, u.id, poging);
  const pwFout = checkWachtwoord(b.wachtwoord, email);
  if (pwFout) return fout('zwak_wachtwoord', pwFout);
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
  if (!(await magMailen(env, 'bevestig', u.email))) return json({ ok: true });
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
  await env.DB.prepare('CREATE TABLE IF NOT EXISTS limieten (sleutel TEXT PRIMARY KEY, aantal INTEGER NOT NULL, tot INTEGER NOT NULL)').run();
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
async function pakToken(env, t, soort) {
  if (typeof t !== 'string' || !t) return null;
  const h = await sha256Hex(t);
  const r = await env.DB.prepare('SELECT * FROM tokens WHERE hash = ? AND soort = ?').bind(h, soort).first();
  if (!r) return null;
  if (r.verloopt < nu() || r.pogingen >= MAX_POGINGEN_TOKEN) { await env.DB.prepare('DELETE FROM tokens WHERE hash = ?').bind(h).run(); return null; }
  return r;
}
// Voor tokens waar een code bij hoort: telt de poging meteen, voor de code wordt bekeken. Tellen en controleren gebeurt in
// een databasestap, zodat gelijktijdige verzoeken samen nooit meer dan MAX_POGINGEN_TOKEN pogingen krijgen.
async function pakPoging(env, t, soort) {
  if (typeof t !== 'string' || !t) return null;
  return env.DB.prepare('UPDATE tokens SET pogingen = pogingen + 1 WHERE hash = ? AND soort = ? AND verloopt >= ? AND pogingen < ? RETURNING *')
    .bind(await sha256Hex(t), soort, nu(), MAX_POGINGEN_TOKEN).first();
}
function codeFout(tok, tekst) {
  return fout('onjuiste_code', tok.pogingen < MAX_POGINGEN_TOKEN ? tekst : 'Te vaak een verkeerde code. Begin opnieuw.', 401);
}
// Neemt een inlogpoging voor dit account, voor het wachtwoord of de code wordt bekeken (weer in een databasestap).
// De vijfde poging zet het account meteen op slot; klopt die poging, dan gaat het slot er weer af. null = op slot.
async function neemPoging(env, id) {
  const t = nu();
  return env.DB.prepare(`UPDATE users SET fouten = CASE WHEN slot_tot > 0 THEN 1 ELSE fouten + 1 END,
      slot_tot = CASE WHEN slot_tot = 0 AND fouten + 1 >= ? THEN ? ELSE 0 END
    WHERE id = ? AND slot_tot <= ? RETURNING fouten, slot_tot`).bind(MAX_FOUTEN, t + SLOT_MINUTEN * 60000, id, t).first();
}
// De poging was goed: die telt niet mee. Alleen het slot dat deze poging zelf zette gaat eraf.
async function geefPogingTerug(env, id, poging) {
  await env.DB.prepare('UPDATE users SET fouten = MAX(fouten - 1, 0), slot_tot = CASE WHEN slot_tot = ? THEN 0 ELSE slot_tot END WHERE id = ?')
    .bind(poging.slot_tot, id).run();
}
async function opSlot(env, id) {
  const u = await env.DB.prepare('SELECT slot_tot FROM users WHERE id = ?').bind(id).first();
  const min = Math.max(1, Math.ceil(((u ? u.slot_tot : 0) - nu()) / 60000));
  return fout('op_slot', `Te veel mislukte pogingen. Probeer het over ${min} minuten opnieuw.`, 429);
}

// Telt een verzoek mee. Geeft 0 als het mag, anders over hoeveel minuten het weer mag. In de database staat alleen een
// HMAC van het internet- of e-mailadres, en verlopen regels worden opgeruimd.
export async function telLimiet(env, naam, [max, minuten]) {
  const t = nu();
  const k = await crypto.subtle.importKey('raw', sleutelBytes(env.ACCOUNT_SLEUTEL), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const sleutel = b64url(new Uint8Array(await crypto.subtle.sign('HMAC', k, enc.encode('limiet|' + naam))));
  const r = await env.DB.prepare(`INSERT INTO limieten (sleutel, aantal, tot) VALUES (?, 1, ?)
    ON CONFLICT(sleutel) DO UPDATE SET aantal = CASE WHEN limieten.tot <= ? THEN 1 ELSE limieten.aantal + 1 END,
      tot = CASE WHEN limieten.tot <= ? THEN excluded.tot ELSE limieten.tot END RETURNING aantal, tot`)
    .bind(sleutel, t + minuten * 60000, t, t).first();
  if (r.aantal === 1) await env.DB.prepare('DELETE FROM limieten WHERE tot < ?').bind(t).run();
  return r.aantal > max ? Math.max(1, Math.ceil((r.tot - t) / 60000)) : 0;
}
async function magMailen(env, soort, email) {
  if (await telLimiet(env, 'mail-' + soort + '|' + email, [1, RESET_WACHT_MINUTEN])) return false;
  return !(await telLimiet(env, 'mail-dag|' + email, [MAX_MAILS_DAG, 1440]));
}
function teVaak(min) { return fout('te_vaak', `Te veel pogingen achter elkaar. Probeer het over ${min} ${min === 1 ? 'minuut' : 'minuten'} opnieuw.`, 429); }
// IPv6: iemand krijgt meestal een heel blok (/64), dus alleen de eerste helft telt. '' = onbekend (buiten Cloudflare).
export function ipDeel(ip) {
  const s = String(ip || '').trim().toLowerCase();
  if (!s.includes(':') || s.includes('.')) return s;
  const [voor, na] = s.split('::');
  const a = voor ? voor.split(':') : [];
  const b = na ? na.split(':') : [];
  const alle = na === undefined ? a : [...a, ...Array(Math.max(0, 8 - a.length - b.length)).fill('0'), ...b];
  return alle.slice(0, 4).map((x) => x.replace(/^0+(?=.)/, '')).join(':');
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
