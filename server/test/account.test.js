import { test } from 'node:test';
import assert from 'node:assert/strict';
import { nepD1 } from './nep-d1.js';
import { route } from '../src/index.js';
import { sessieGebruiker, totp, base32, sleutelBytes } from '../src/account.js';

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
  const b = await route(post('/account/registreer/bevestig', { setup_token: j.setup_token, code: await codeNu(j.geheim) }), env);
  assert.equal(b.status, 200);
  return { ...j, ...(await b.json()), email, wachtwoord };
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
  const zelfde = await route(post('/account/login/code', { login_token: l.login_token, code: await codeNu(a.geheim) }), env);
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
