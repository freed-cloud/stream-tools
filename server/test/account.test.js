import { test } from 'node:test';
import assert from 'node:assert/strict';
import { nepD1 } from './nep-d1.js';
import { route } from '../src/index.js';
import { sessieGebruiker, totp, base32, sleutelBytes, ipDeel } from '../src/account.js';

const sleutel = Buffer.alloc(32, 7).toString('base64');
const base = 'https://kliplab.example';
const post = (pad, body, token) => new Request(base + pad, { method: 'POST', headers: { 'content-type': 'application/json', ...(token ? { authorization: 'Bearer ' + token } : {}) }, body: JSON.stringify(body) });
const get = (pad, token) => new Request(base + pad, { headers: token ? { authorization: 'Bearer ' + token } : {} });
function unbase32(s) {
  const a = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'; let bits = 0, v = 0; const out = [];
  for (const c of s) { v = (v << 5) | a.indexOf(c); bits += 5; if (bits >= 8) { out.push((v >>> (bits - 8)) & 255); bits -= 8; } }
  return new Uint8Array(out);
}
const codeNu = (g, delta = 0) => totp(unbase32(g), Math.floor(Date.now() / 30000) + delta);

async function nieuwAccount(env, email = 'streamer@voorbeeld.nl', wachtwoord = 'GeheimWachtwoord!7') {
  const r = await route(post('/account/registreer', { email, wachtwoord }), env);
  assert.equal(r.status, 200);
  const j = await r.json();
  const code = await codeNu(j.geheim);
  const b = await route(post('/account/registreer/bevestig', { setup_token: j.setup_token, code }), env);
  assert.equal(b.status, 200);
  return { ...j, ...(await b.json()), email, wachtwoord, code };
}

test('totp volgt RFC 6238 (testvector SHA-1)', async () => {
  const g = new TextEncoder().encode('12345678901234567890');
  assert.equal(await totp(g, Math.floor(59 / 30)), '287082');
  assert.equal(await totp(g, Math.floor(1111111109 / 30)), '081804');
  assert.equal(base32(new TextEncoder().encode('foobar')), 'MZXW6YTBOI');
});

test('zonder database: account-routes 503, rest blijft werken', async () => {
  const r = await route(post('/account/login', { email: 'a@b.nl', wachtwoord: 'x' }), {});
  assert.equal(r.status, 503);
  assert.equal((await route(new Request(base + '/config'), {})).status, 200);
});

test('registreren: QR, geheim versleuteld opgeslagen, wachtwoord gehasht', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel };
  const r = await route(post('/account/registreer', { email: 'Streamer@Voorbeeld.nl ', wachtwoord: 'GeheimWachtwoord!7' }), env);
  const j = await r.json();
  assert.match(j.otpauth, /^otpauth:\/\/totp\/Kliplab%3Astreamer%40voorbeeld\.nl\?secret=[A-Z2-7]{32}&issuer=Kliplab/);
  assert.ok(j.qr.length >= 21 && j.qr.every((rij) => /^[01]+$/.test(rij) && rij.length === j.qr.length));
  const u = env.DB.raw.prepare('SELECT * FROM users').get();
  assert.ok(!u.totp_enc.includes(j.geheim) && !u.pw_hash.includes('Geheim'));
  assert.equal(u.totp_actief, 0);
});

test('zwak wachtwoord en dubbel account worden geweigerd', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel };
  assert.equal((await route(post('/account/registreer', { email: 'a@b.nl', wachtwoord: 'kort' }), env)).status, 400);
  assert.equal((await route(post('/account/registreer', { email: 'geen-mail', wachtwoord: 'GeheimWachtwoord!7' }), env)).status, 400);
  await nieuwAccount(env, 'a@b.nl');
  assert.equal((await route(post('/account/registreer', { email: 'a@b.nl', wachtwoord: 'AnderWachtwoord!8' }), env)).status, 409);
});

test('account werkt pas na bevestigen met code; verkeerde code telt', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel };
  const j = await (await route(post('/account/registreer', { email: 'a@b.nl', wachtwoord: 'GeheimWachtwoord!7' }), env)).json();
  const nietAf = await route(post('/account/login', { email: 'a@b.nl', wachtwoord: 'GeheimWachtwoord!7' }), env);
  assert.equal(nietAf.status, 409);
  assert.equal((await nietAf.json()).error, 'niet_afgemaakt');
  assert.equal((await route(post('/account/login', { email: 'a@b.nl', wachtwoord: 'FoutWachtwoord!7' }), env)).status, 401);
  assert.equal((await route(post('/account/registreer/bevestig', { setup_token: j.setup_token, code: '000000' }), env)).status, 401);
  const b = await route(post('/account/registreer/bevestig', { setup_token: j.setup_token, code: await codeNu(j.geheim) }), env);
  const bj = await b.json();
  assert.equal(bj.herstelcodes.length, 10);
  assert.ok(bj.sessie);
});

test('inloggen: wachtwoord + code geeft sessie; ik en uitloggen', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel };
  const a = await nieuwAccount(env);
  const l = await (await route(post('/account/login', { email: a.email, wachtwoord: a.wachtwoord }), env)).json();
  assert.ok(l.login_token && !l.sessie);
  // dezelfde code als bij het bevestigen mag niet nog een keer (replay)
  // (de code van het bevestigen zelf: op de grens van 30 seconden is 'de code van nu' al een andere)
  const zelfde = await route(post('/account/login/code', { login_token: l.login_token, code: a.code }), env);
  assert.equal(zelfde.status, 401);
  const c = await route(post('/account/login/code', { login_token: l.login_token, code: await codeNu(a.geheim, 1) }), env);
  assert.equal(c.status, 200);
  const s = (await c.json()).sessie;
  const ik = await (await route(get('/account/ik', s), env)).json();
  assert.equal(ik.email, a.email);
  assert.equal(ik.herstelcodes_over, 10);
  assert.deepEqual(await sessieGebruiker(get('/x', s), env), { id: 1, email: a.email });
  await route(post('/account/uitloggen', {}, s), env);
  assert.equal((await route(get('/account/ik', s), env)).status, 401);
  assert.equal(await sessieGebruiker(get('/x', 'nep'), env), null);
});

test('herstelcode werkt precies 1 keer', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel };
  const a = await nieuwAccount(env);
  const code = a.herstelcodes[0].toUpperCase();
  const l1 = await (await route(post('/account/login', { email: a.email, wachtwoord: a.wachtwoord }), env)).json();
  const r1 = await route(post('/account/login/code', { login_token: l1.login_token, herstelcode: code }), env);
  assert.equal(r1.status, 200);
  assert.equal((await r1.json()).herstelcodes_over, 9);
  const l2 = await (await route(post('/account/login', { email: a.email, wachtwoord: a.wachtwoord }), env)).json();
  assert.equal((await route(post('/account/login/code', { login_token: l2.login_token, herstelcode: code }), env)).status, 401);
});

test('verkeerd wachtwoord: zelfde melding als onbekend account, na 5 keer op slot', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel };
  const a = await nieuwAccount(env);
  const onbekend = await (await route(post('/account/login', { email: 'niemand@b.nl', wachtwoord: 'x' }), env)).json();
  let fout;
  for (let i = 0; i < 5; i++) fout = await (await route(post('/account/login', { email: a.email, wachtwoord: 'fout-wachtwoord' }), env)).json();
  assert.equal(fout.error_description, onbekend.error_description);
  const r = await route(post('/account/login', { email: a.email, wachtwoord: a.wachtwoord }), env);
  assert.equal(r.status, 429);
});

test('login-token: na 5 verkeerde codes ongeldig', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel };
  const a = await nieuwAccount(env);
  const l = await (await route(post('/account/login', { email: a.email, wachtwoord: a.wachtwoord }), env)).json();
  for (let i = 0; i < 5; i++) await route(post('/account/login/code', { login_token: l.login_token, code: '123456' }), env);
  env.DB.raw.prepare('UPDATE users SET slot_tot = 0, fouten = 0').run();
  const r = await route(post('/account/login/code', { login_token: l.login_token, code: await codeNu(a.geheim, 1) }), env);
  assert.equal(r.status, 401);
});

test('niet afgemaakte registratie: opnieuw beginnen kan meteen met hetzelfde wachtwoord, niet met een ander', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel };
  const j1 = await (await route(post('/account/registreer', { email: 'a@b.nl', wachtwoord: 'GeheimWachtwoord!7' }), env)).json();
  assert.equal((await route(post('/account/registreer', { email: 'a@b.nl', wachtwoord: 'AnderWachtwoord!8' }), env)).status, 409);
  const r2 = await route(post('/account/registreer', { email: 'a@b.nl', wachtwoord: 'GeheimWachtwoord!7' }), env);
  assert.equal(r2.status, 200);
  const j2 = await r2.json();
  assert.notEqual(j2.geheim, j1.geheim);
  // het oude setup-token werkt niet meer, het nieuwe wel
  assert.equal((await route(post('/account/registreer/bevestig', { setup_token: j1.setup_token, code: await codeNu(j1.geheim) }), env)).status, 401);
  assert.equal((await route(post('/account/registreer/bevestig', { setup_token: j2.setup_token, code: await codeNu(j2.geheim) }), env)).status, 200);
  assert.equal(env.DB.raw.prepare('SELECT COUNT(*) AS n FROM users').get().n, 1);
});

test('ACCOUNT_SLEUTEL: geplakt met spaties/aanhalingstekens of als hex werkt, een verkeerde geeft 503 in plaats van 500', async () => {
  const b64s = Buffer.alloc(32, 9).toString('base64');
  assert.equal(sleutelBytes(` "${b64s}"\n`).length, 32);
  assert.equal(sleutelBytes(Buffer.alloc(32, 9).toString('hex')).length, 32);
  assert.equal(sleutelBytes(Buffer.alloc(32, 9).toString('base64url')).length, 32);
  assert.equal(sleutelBytes('openssl rand -base64 32'), null);
  assert.equal(sleutelBytes(Buffer.alloc(16, 9).toString('base64')), null);
  const fout = { DB: nepD1(), ACCOUNT_SLEUTEL: 'mijn-geheime-sleutel' };
  assert.equal((await route(get('/account/status'), fout)).status, 503);
  const r = await route(post('/account/registreer', { email: 'a@b.nl', wachtwoord: 'GeheimWachtwoord!7' }), fout);
  assert.equal(r.status, 503);
  assert.equal((await r.json()).error, 'niet_ingesteld');
  // met een sleutel in hex kan iemand gewoon een account maken
  await nieuwAccount({ DB: nepD1(), ACCOUNT_SLEUTEL: Buffer.alloc(32, 3).toString('hex') });
});

// Nep-Resend: onthoudt de mails in plaats van ze te versturen.
function metMail(env, ok = true) {
  env.RESEND_API_KEY = 're_test'; env.mails = [];
  env.__fetch = async (url, opt) => { env.mails.push({ url, ...JSON.parse(opt.body), auth: opt.headers.authorization }); return new Response('{}', { status: ok ? 200 : 500 }); };
  return env;
}
const codeUitMail = (m) => /\b([A-Z2-9]{4}-[A-Z2-9]{4})\b/.exec(m.text)[1];

test('na account maken: bevestigingsmail met link, link bevestigt het e-mailadres een keer', async () => {
  const env = metMail({ DB: nepD1(), ACCOUNT_SLEUTEL: sleutel });
  const a = await nieuwAccount(env);
  assert.equal(env.mails.length, 1);
  assert.equal(env.mails[0].url, 'https://api.resend.com/emails');
  assert.equal(env.mails[0].auth, 'Bearer re_test');
  assert.deepEqual(env.mails[0].to, [a.email]);
  assert.match(env.mails[0].from, /Kliplab/);
  const link = /https:\/\/kliplab\.example\/account\/email\/bevestig\?t=\S+/.exec(env.mails[0].text)[0];
  assert.equal((await (await route(get('/account/ik', a.sessie), env)).json()).email_bevestigd, false);
  const p = await route(new Request(link), env);
  assert.equal(p.status, 200);
  assert.match(await p.text(), /E-mailadres bevestigd/);
  assert.equal((await (await route(get('/account/ik', a.sessie), env)).json()).email_bevestigd, true);
  assert.equal((await route(new Request(link), env)).status, 400);
  // opnieuw sturen hoeft dan niet meer
  assert.equal((await (await route(post('/account/email/opnieuw', {}, a.sessie), env)).json()).al_bevestigd, true);
});

test('zonder RESEND_API_KEY: account maken werkt, wachtwoord vergeten zegt duidelijk dat het nog niet kan', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel };
  const a = await nieuwAccount(env);
  const r = await route(post('/account/wachtwoord/vergeten', { email: a.email }), env);
  assert.equal(r.status, 503);
  assert.match((await r.json()).error_description, /werkt nog niet/);
  assert.equal((await (await route(get('/account/status'), env)).json()).email, false);
});

test('wachtwoord vergeten: code per mail, nieuw wachtwoord, oude sessies weg, oude wachtwoord werkt niet meer', async () => {
  const env = metMail({ DB: nepD1(), ACCOUNT_SLEUTEL: sleutel });
  const a = await nieuwAccount(env);
  // onbekend adres: zelfde antwoord, geen mail
  assert.equal((await route(post('/account/wachtwoord/vergeten', { email: 'niemand@b.nl' }), env)).status, 200);
  assert.equal(env.mails.length, 1);
  assert.equal((await route(post('/account/wachtwoord/vergeten', { email: a.email.toUpperCase() }), env)).status, 200);
  assert.equal(env.mails.length, 2);
  const code = codeUitMail(env.mails[1]);
  // meteen nog een keer vragen: geen tweede mail (spam voorkomen)
  await route(post('/account/wachtwoord/vergeten', { email: a.email }), env);
  assert.equal(env.mails.length, 2);
  // te zwak nieuw wachtwoord
  assert.equal((await route(post('/account/wachtwoord/nieuw', { email: a.email, code, wachtwoord: 'kort' }), env)).status, 400);
  const r = await route(post('/account/wachtwoord/nieuw', { email: a.email, code: code.toLowerCase().replace('-', ' '), wachtwoord: 'NieuwWachtwoord!9' }), env);
  assert.equal(r.status, 200);
  assert.match(env.mails[2].subject, /gewijzigd/);
  assert.equal((await route(get('/account/ik', a.sessie), env)).status, 401);
  assert.equal((await route(post('/account/login', { email: a.email, wachtwoord: a.wachtwoord }), env)).status, 401);
  const l = await route(post('/account/login', { email: a.email, wachtwoord: 'NieuwWachtwoord!9' }), env);
  assert.equal(l.status, 200);
  // de code werkt maar een keer
  assert.equal((await route(post('/account/wachtwoord/nieuw', { email: a.email, code, wachtwoord: 'NogEenWachtwoord!1' }), env)).status, 401);
  assert.equal(env.DB.raw.prepare('SELECT email_bevestigd FROM users').get().email_bevestigd, 1);
});

test('wachtwoord vergeten: codes raden zet het account op slot', async () => {
  const env = metMail({ DB: nepD1(), ACCOUNT_SLEUTEL: sleutel });
  const a = await nieuwAccount(env);
  await route(post('/account/wachtwoord/vergeten', { email: a.email }), env);
  const code = codeUitMail(env.mails[1]);
  for (let i = 0; i < 5; i++) assert.equal((await route(post('/account/wachtwoord/nieuw', { email: a.email, code: 'AAAA-AAAA', wachtwoord: 'NieuwWachtwoord!9' }), env)).status, 401);
  assert.equal((await route(post('/account/wachtwoord/nieuw', { email: a.email, code, wachtwoord: 'NieuwWachtwoord!9' }), env)).status, 429);
});

test('wachtwoord vergeten: mail mislukt geeft een duidelijke fout', async () => {
  const env = metMail({ DB: nepD1(), ACCOUNT_SLEUTEL: sleutel }, false);
  const a = await nieuwAccount(env);
  const r = await route(post('/account/wachtwoord/vergeten', { email: a.email }), env);
  assert.equal(r.status, 502);
});

// ---------- limieten, ook bij verzoeken die tegelijk binnenkomen
const tegelijk = (n, maak) => Promise.all(Array.from({ length: n }, (_, i) => maak(i)));
const tel = (rs, status) => rs.filter((r) => r.status === status).length;
const postIp = (pad, body, ip) => { const r = post(pad, body); r.headers.set('cf-connecting-ip', ip); return r; };

test('60 wachtwoorden tegelijk: er worden er maar 5 bekeken, daarna op slot', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel };
  const a = await nieuwAccount(env);
  const rs = await tegelijk(60, (i) => route(post('/account/login', { email: a.email, wachtwoord: 'fout-wachtwoord-' + i }), env));
  assert.equal(tel(rs, 401), 5);
  assert.equal(tel(rs, 429), 55);
  assert.equal((await route(post('/account/login', { email: a.email, wachtwoord: a.wachtwoord }), env)).status, 429);
  // na een kwartier mag het weer, met opnieuw 5 pogingen
  env.DB.raw.prepare('UPDATE users SET slot_tot = 1').run();
  assert.equal((await route(post('/account/login', { email: a.email, wachtwoord: 'fout-wachtwoord' }), env)).status, 401);
  assert.equal((await route(post('/account/login', { email: a.email, wachtwoord: a.wachtwoord }), env)).status, 200);
});

test('60 codes tegelijk: hoogstens 5, ook over meer login-tokens samen', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel };
  const a = await nieuwAccount(env);
  const tokens = [];
  for (let i = 0; i < 6; i++) tokens.push((await (await route(post('/account/login', { email: a.email, wachtwoord: a.wachtwoord }), env)).json()).login_token);
  const rs = await tegelijk(60, (i) => route(post('/account/login/code', { login_token: tokens[i % 6], code: 'x' }), env));
  assert.equal(rs.filter((r) => r.status === 200).length, 0);
  assert.equal(env.DB.raw.prepare('SELECT fouten FROM users').get().fouten, 5);
  assert.ok(env.DB.raw.prepare('SELECT slot_tot FROM users').get().slot_tot > Date.now());
  const redenen = await Promise.all(rs.map(async (r) => (await r.json()).error));
  assert.equal(redenen.filter((e) => e === 'onjuiste_code').length, 5);
});

test('60 codes tegelijk bij registreren: hoogstens 5 bekeken', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel };
  const j = await (await route(post('/account/registreer', { email: 'a@b.nl', wachtwoord: 'GeheimWachtwoord!7' }), env)).json();
  const rs = await tegelijk(60, () => route(post('/account/registreer/bevestig', { setup_token: j.setup_token, code: 'x' }), env));
  const redenen = await Promise.all(rs.map(async (r) => (await r.json()).error));
  assert.equal(redenen.filter((e) => e === 'onjuiste_code').length, 5);
});

test('goed wachtwoord kost geen poging en maakt eerdere foute codes niet ongedaan', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel };
  const a = await nieuwAccount(env);
  for (let i = 0; i < 12; i++) assert.equal((await route(post('/account/login', { email: a.email, wachtwoord: a.wachtwoord }), env)).status, 200);
  // wie het wachtwoord kent, krijgt door steeds opnieuw in te loggen niet meer dan 5 codes
  for (let i = 0; i < 5; i++) {
    const l = await (await route(post('/account/login', { email: a.email, wachtwoord: a.wachtwoord }), env)).json();
    assert.equal((await route(post('/account/login/code', { login_token: l.login_token, code: 'x' }), env)).status, 401);
  }
  assert.equal((await route(post('/account/login', { email: a.email, wachtwoord: a.wachtwoord }), env)).status, 429);
});

test('dezelfde goede code tegelijk werkt maar een keer', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel };
  const a = await nieuwAccount(env);
  const l = await (await route(post('/account/login', { email: a.email, wachtwoord: a.wachtwoord }), env)).json();
  const code = await codeNu(a.geheim, 1);
  const rs = await tegelijk(4, () => route(post('/account/login/code', { login_token: l.login_token, code }), env));
  assert.equal(tel(rs, 200), 1);
});

test('limiet per internetadres: inloggen 30 per kwartier, registreren en vergeten 10 per uur', async () => {
  const env = metMail({ DB: nepD1(), ACCOUNT_SLEUTEL: sleutel });
  const inlog = await tegelijk(40, (i) => route(postIp('/account/login', { email: `n${i}@b.nl`, wachtwoord: 'x' }, '1.2.3.4'), env));
  assert.equal(tel(inlog, 401), 30);
  assert.equal(tel(inlog, 429), 10);
  assert.equal((await route(postIp('/account/login', { email: 'n@b.nl', wachtwoord: 'x' }, '1.2.3.5'), env)).status, 401);
  const reg = await tegelijk(15, (i) => route(postIp('/account/registreer', { email: `n${i}@b.nl`, wachtwoord: 'GeheimWachtwoord!7' }, '1.2.3.4'), env));
  assert.equal(tel(reg, 200), 10);
  const verg = await tegelijk(15, (i) => route(postIp('/account/wachtwoord/vergeten', { email: `n${i}@b.nl` }, '1.2.3.4'), env));
  assert.equal(tel(verg, 429), 5);
  const melding = await (await route(postIp('/account/login', { email: 'n@b.nl', wachtwoord: 'x' }, '1.2.3.4'), env)).json();
  assert.match(melding.error_description, /over \d+ minuten opnieuw/);
  // geen internetadres of e-mailadres leesbaar in de tabel; na de wachttijd mag het weer
  assert.ok(env.DB.raw.prepare('SELECT sleutel FROM limieten').all().every((r) => /^[\w-]{43}$/.test(r.sleutel)));
  env.DB.raw.prepare('UPDATE limieten SET tot = 1').run();
  assert.equal((await route(postIp('/account/login', { email: 'n@b.nl', wachtwoord: 'x' }, '1.2.3.4'), env)).status, 401);
});

test('20 keer tegelijk wachtwoord vergeten: 1 mail, en hoogstens 8 mails per dag', async () => {
  const env = metMail({ DB: nepD1(), ACCOUNT_SLEUTEL: sleutel });
  const a = await nieuwAccount(env);
  const vraag = () => route(post('/account/wachtwoord/vergeten', { email: a.email }), env);
  const rs = await tegelijk(20, vraag);
  assert.equal(tel(rs, 200), 20);                       // zelfde antwoord, verraadt niets
  assert.equal(env.mails.length, 2);                    // bevestigingsmail + 1 code
  for (let i = 0; i < 12; i++) { env.DB.raw.prepare('UPDATE limieten SET tot = 1 WHERE tot < ?').run(Date.now() + 3 * 60000); await vraag(); }
  assert.equal(env.mails.length, 8);
});

test('ipDeel: IPv6 telt per /64, IPv4 heel', () => {
  assert.equal(ipDeel('1.2.3.4'), '1.2.3.4');
  assert.equal(ipDeel('2a02:0a44:1:2:3:4:5:6'), ipDeel('2A02:a44:1:2::9'));
  assert.notEqual(ipDeel('2a02:a44:1:2::1'), ipDeel('2a02:a44:1:3::1'));
  assert.equal(ipDeel('2a02::1'), '2a02:0:0:0');
  assert.equal(ipDeel(null), '');
});
