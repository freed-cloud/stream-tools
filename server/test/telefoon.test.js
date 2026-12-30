import { test } from 'node:test';
import assert from 'node:assert/strict';
import { nepD1 } from './nep-d1.js';
import { nepR2, nepKV } from './nep-r2.js';
import { route } from '../src/index.js';
import { totp } from '../src/account.js';
import { leesRange, MAX_CLIPS, MAX_TIKTOK, MAX_VIDEO_KV } from '../src/telefoon.js';

const sleutel = Buffer.alloc(32, 9).toString('base64');
const base = 'https://kliplab.example';
const post = (pad, body, token) => new Request(base + pad, { method: 'POST', headers: { 'content-type': 'application/json', ...(token ? { authorization: 'Bearer ' + token } : {}) }, body: JSON.stringify(body) });
const get = (pad, token, extra = {}) => new Request(pad.startsWith('http') ? pad : base + pad, { headers: { ...(token ? { authorization: 'Bearer ' + token } : {}), ...extra } });
function unbase32(s) {
  const a = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'; let bits = 0, v = 0; const out = [];
  for (const c of s) { v = (v << 5) | a.indexOf(c); bits += 5; if (bits >= 8) { out.push((v >>> (bits - 8)) & 255); bits -= 8; } }
  return new Uint8Array(out);
}
async function sessie(env, email = 'streamer@voorbeeld.nl') {
  const r = await route(post('/account/registreer', { email, wachtwoord: 'GeheimWachtwoord!7' }), env);
  const j = await r.json();
  const b = await route(post('/account/registreer/bevestig', { setup_token: j.setup_token, code: await totp(unbase32(j.geheim), Math.floor(Date.now() / 30000)) }), env);
  return (await b.json()).sessie;
}
function mp4(n = 2000, vul = 1) { const d = new Uint8Array(n).fill(vul); d.set([0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70], 0); return d; }
const info = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
function upload(naam, token, data = mp4(), i = { titel: 'Dit ging NIET goed', stijl: 'chaos', score: 72, hook: 'Wie zag dit aankomen?', nakijken: 'Eerst goed luisteren' }) {
  return new Request(`${base}/telefoon/clip?naam=${encodeURIComponent(naam)}`, { method: 'PUT', headers: { authorization: 'Bearer ' + token, 'content-type': 'video/mp4', 'x-kliplab-info': info(i) }, body: data });
}
const NAAM = 'Kliplab 2026-12-19 20-01-02 moment 03';

test('zonder inloggen: 401; zonder R2: duidelijke 503 bij uploaden', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel };
  assert.equal((await route(get('/telefoon/clips'), env)).status, 401);
  const s = await sessie(env);
  const r = await route(upload(NAAM, s), env);
  assert.equal(r.status, 503);
  assert.equal((await r.json()).error, 'opslag_niet_ingesteld');
  const l = await (await route(get('/telefoon/clips', s), env)).json();
  assert.equal(l.opslag, false);
});

test('TikTok: eigen lijst naast het keuren, alleen kiezen of overslaan', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel, CLIPS: nepR2() };
  const s = await sessie(env);
  assert.equal((await (await route(get('/config'), env)).json()).telefoon_tiktok, true);
  const naam = 'TikTok 2026-12-19 20-01-02 m03';
  await route(upload(NAAM, s), env);
  assert.equal((await route(upload(naam, s, mp4(), { titel: 'Beste', doel: 'tiktok', plek: 1, ig: 1240, yt: 236, keer: 3.1 }), env)).status, 200);
  const clips = async () => (await (await route(get('/telefoon/clips', s), env)).json()).clips;
  const t = (await clips()).find((c) => c.naam === naam);
  assert.deepEqual([t.info.doel, t.info.plek, t.info.ig, t.info.yt, t.info.keer], ['tiktok', 1, 1240, 236, 3.1]);
  assert.equal((await clips()).find((c) => c.naam === NAAM).info.doel, undefined);
  const kies = async (keuze) => (await route(post('/telefoon/keuze', { naam, keuze }, s), env)).status;
  assert.equal(await kies('hook'), 400);
  assert.equal(await kies('goed'), 200);
  // Vol voor TikTok (20) staat los van de 80 om te keuren.
  for (let i = 1; i < MAX_TIKTOK; i++) assert.equal((await route(upload('TikTok ' + i, s), env)).status, 200);
  assert.equal((await route(upload('TikTok te veel', s), env)).status, 409);
  assert.equal((await route(upload('Kliplab nog een', s), env)).status, 200);
});

test('opmerking bij het keuren: mee naar de pc, uitleg terug, weg bij een nieuwe versie', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel, CLIPS: nepR2() };
  const s = await sessie(env);
  await route(upload(NAAM, s), env);
  const clip = async () => (await (await route(get('/telefoon/clips', s), env)).json()).clips[0];
  const opdracht = async () => (await (await route(get('/telefoon/opdrachten', s), env)).json()).opdrachten[0];
  const kies = async (b) => (await route(post('/telefoon/keuze', { naam: NAAM, ...b }, s), env)).status;
  assert.equal((await clip()).opmerking, '');
  assert.equal(await kies({ keuze: 'goed', opmerking: '  te lang,\n  ondertitels   groter ' }), 200);
  let o = await opdracht();
  assert.equal(o.opmerking, 'te lang, ondertitels groter');
  // De pc meldt wat hij begreep.
  await route(post('/telefoon/klaar', { naam: NAAM, nr: o.nr, status: 'goed', opmerking: o.opmerking, uitleg: 'Begrepen: korter.' }, s), env);
  let c = await clip();
  assert.equal(c.opmerking, 'te lang, ondertitels groter');
  assert.equal(c.uitleg, 'Begrepen: korter.');
  // Alleen een duim: de opmerking blijft.
  assert.equal(await kies({ keuze: 'goed', duim: 'op' }), 200);
  c = await clip();
  assert.equal(c.opmerking, 'te lang, ondertitels groter');
  assert.equal(c.uitleg, 'Begrepen: korter.');
  // Een oude pc stuurt niets over de opmerking mee: die blijft staan. Een melding over een oudere keuze verandert niets.
  o = await opdracht();
  await route(post('/telefoon/klaar', { naam: NAAM, nr: o.nr - 1, status: 'goed', opmerking: 'oud', uitleg: 'oud' }, s), env);
  await route(post('/telefoon/klaar', { naam: NAAM, nr: o.nr, status: 'goed' }, s), env);
  assert.equal((await clip()).opmerking, 'te lang, ondertitels groter');
  // Toch weer keuren: leeg.
  assert.equal(await kies({ keuze: 'terug' }), 200);
  assert.equal((await clip()).opmerking, '');
  // Hoogstens 200 tekens, en alleen tekst.
  assert.equal(await kies({ keuze: 'opnieuw', opmerking: 'a'.repeat(300) }), 200);
  assert.equal((await clip()).opmerking.length, 200);
  assert.equal(await kies({ keuze: 'goed', opmerking: { a: 1 } }), 400);
  // Een nieuwe versie begint zonder opmerking.
  await route(upload(NAAM, s), env);
  c = await clip();
  assert.equal(c.opmerking, '');
  assert.equal(c.uitleg, '');
  assert.equal(c.status, 'keuren');
  // De pc zegt daarna wat er in die nieuwe versie veranderd is. Een duim erbij haalt dat niet weg.
  assert.equal(await kies({ keuze: 'opnieuw', opmerking: 'duurt te kort' }), 200);
  o = await opdracht();
  await route(upload(NAAM, s), env);
  await route(post('/telefoon/klaar', { naam: NAAM, nr: o.nr, status: 'keuren', opmerking: 'duurt te kort', uitleg: 'Gedaan: van 30 naar 48 seconden.' }, s), env);
  assert.equal(await kies({ keuze: 'terug', duim: 'op' }), 200);
  c = await clip();
  assert.equal(c.status, 'keuren');
  assert.equal(c.opmerking, 'duurt te kort');
  assert.equal(c.uitleg, 'Gedaan: van 30 naar 48 seconden.');
});

test('een tabel van voor 1.27 krijgt de nieuwe kolommen erbij, met behoud van de clips', async () => {
  // Verse module: zorgVoorSchema onthoudt dat het schema klaar is.
  const { telefoon } = await import('../src/telefoon.js?oudetabel');
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel, CLIPS: nepR2() };
  const s = await sessie(env);
  await env.DB.prepare('DROP TABLE IF EXISTS telefoon_clips').run();
  await env.DB.prepare(`CREATE TABLE telefoon_clips (
    user_id INTEGER NOT NULL, naam TEXT NOT NULL, titel TEXT NOT NULL DEFAULT '', info TEXT NOT NULL DEFAULT '{}',
    versie INTEGER NOT NULL DEFAULT 0, status TEXT NOT NULL DEFAULT 'keuren', opdracht TEXT, nr INTEGER NOT NULL DEFAULT 0,
    duim TEXT NOT NULL DEFAULT '', grootte INTEGER NOT NULL DEFAULT 0, gemaakt INTEGER NOT NULL, bijgewerkt INTEGER NOT NULL,
    PRIMARY KEY (user_id, naam))`).run();
  await env.DB.prepare("INSERT INTO telefoon_clips (user_id, naam, titel, versie, status, gemaakt, bijgewerkt) SELECT id, ?, 'Oude clip', 1, 'keuren', 1, 1 FROM users").bind(NAAM).run();
  const l = await (await telefoon(get('/telefoon/clips', s), env, '/telefoon/clips')).json();
  assert.equal(l.clips.length, 1);
  assert.equal(l.clips[0].titel, 'Oude clip');
  assert.equal(l.clips[0].opmerking, '');
  const r = await telefoon(post('/telefoon/keuze', { naam: NAAM, keuze: 'goed', opmerking: 'korter' }, s), env, '/telefoon/keuze');
  assert.equal(r.status, 200);
});

test('pc stuurt clip, telefoon ziet hem met afspeelbare link (ook in stukjes voor iPhone)', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel, CLIPS: nepR2() };
  const s = await sessie(env);
  const data = mp4(5000, 7);
  const r = await route(upload(NAAM, s, data), env);
  assert.equal(r.status, 200);
  assert.equal((await r.json()).versie, 1);
  const l = await (await route(get('/telefoon/clips', s), env)).json();
  assert.equal(l.clips.length, 1);
  const c = l.clips[0];
  assert.equal(c.status, 'keuren');
  assert.equal(c.titel, 'Dit ging NIET goed');
  assert.equal(c.info.stijl, 'chaos');
  assert.equal(c.info.score, 72);
  assert.equal(c.info.nakijken, 'Eerst goed luisteren');
  assert.ok(c.video.startsWith(base + '/telefoon/video?'));
  // Hele video zonder sessie (de link is ondertekend)
  const v = await route(get(c.video), env);
  assert.equal(v.status, 200);
  assert.equal(v.headers.get('content-type'), 'video/mp4');
  assert.equal(v.headers.get('accept-ranges'), 'bytes');
  assert.deepEqual(new Uint8Array(await v.arrayBuffer()), data);
  // Range zoals Safari vraagt
  const d = await route(get(c.video, '', { range: 'bytes=0-1' }), env);
  assert.equal(d.status, 206);
  assert.equal(d.headers.get('content-range'), 'bytes 0-1/5000');
  assert.equal((await d.arrayBuffer()).byteLength, 2);
  const eind = await route(get(c.video, '', { range: 'bytes=4990-' }), env);
  assert.equal(eind.status, 206);
  assert.equal((await eind.arrayBuffer()).byteLength, 10);
  assert.equal((await route(get(c.video, '', { range: 'bytes=9000-' }), env)).status, 416);
  // Geknoeide of verlopen link: geweigerd
  assert.equal((await route(get(c.video.replace(/sig=[^&]+/, 'sig=nep')), env)).status, 403);
  const u = new URL(c.video); u.searchParams.set('n', 'Kliplab andere clip');
  assert.equal((await route(get(u.toString()), env)).status, 403);
  const oud = new URL(c.video); oud.searchParams.set('tot', String(Date.now() - 1000));
  assert.equal((await route(get(oud.toString()), env)).status, 403);
});

test('zonder R2, met Workers KV (CLIPS_KV): uploaden, afspelen in stukjes, opruimen', async () => {
  const kv = nepKV();
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel, CLIPS_KV: kv };
  const s = await sessie(env);
  const data = mp4(5000, 3);
  assert.equal((await route(upload(NAAM, s, data), env)).status, 200);
  assert.equal(kv.data.size, 1);
  const l = await (await route(get('/telefoon/clips', s), env)).json();
  assert.equal(l.opslag, true);
  const c = l.clips[0];
  assert.ok(c.video.startsWith(base + '/telefoon/video?'));
  const v = await route(get(c.video), env);
  assert.equal(v.status, 200);
  assert.equal(v.headers.get('content-length'), '5000');
  assert.deepEqual(new Uint8Array(await v.arrayBuffer()), data);
  const d = await route(get(c.video, '', { range: 'bytes=0-1' }), env);
  assert.equal(d.status, 206);
  assert.equal(d.headers.get('content-range'), 'bytes 0-1/5000');
  assert.deepEqual(new Uint8Array(await d.arrayBuffer()), data.slice(0, 2));
  const eind = await route(get(c.video, '', { range: 'bytes=4990-' }), env);
  assert.equal((await eind.arrayBuffer()).byteLength, 10);
  assert.equal((await route(get(c.video, '', { range: 'bytes=9000-' }), env)).status, 416);
  const h = await route(new Request(c.video, { method: 'HEAD' }), env);
  assert.equal(h.status, 200);
  assert.equal(h.headers.get('content-length'), '5000');
  assert.equal((await route(get(c.video.replace(/sig=[^&]+/, 'sig=nep')), env)).status, 403);
  // Groter dan een KV-waarde mag zijn: geweigerd
  assert.equal((await route(upload('Kliplab te groot', s, mp4(MAX_VIDEO_KV + 1)), env)).status, 413);
  await route(post('/telefoon/weg', { namen: [NAAM] }, s), env);
  assert.equal(kv.data.size, 0);
});

test('keuzes gaan als opdracht naar de pc; nieuwe versie is weer te keuren', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel, CLIPS: nepR2() };
  const s = await sessie(env);
  await route(upload(NAAM, s), env);
  // Hook wisselen
  let k = await route(post('/telefoon/keuze', { naam: NAAM, keuze: 'hook' }, s), env);
  assert.equal(k.status, 200);
  assert.equal((await k.json()).status, 'bezig');
  let o = await (await route(get('/telefoon/opdrachten', s), env)).json();
  assert.deepEqual(o.opdrachten, [{ naam: NAAM, opdracht: 'hook', nr: 1, duim: '', opmerking: '' }]);
  // pc heeft het briefje gezet
  assert.equal((await route(post('/telefoon/klaar', { naam: NAAM, nr: 1 }, s), env)).status, 200);
  o = await (await route(get('/telefoon/opdrachten', s), env)).json();
  assert.equal(o.opdrachten.length, 0);
  let c = (await (await route(get('/telefoon/clips', s), env)).json()).clips[0];
  assert.equal(c.status, 'bezig');
  // nieuwe versie komt binnen
  const r2 = await route(upload(NAAM, s, mp4(3000, 3), { titel: 'Nieuwe hook', ronde: 1 }), env);
  assert.equal((await r2.json()).versie, 2);
  c = (await (await route(get('/telefoon/clips', s), env)).json()).clips[0];
  assert.equal(c.status, 'keuren');
  assert.equal(c.titel, 'Nieuwe hook');
  assert.equal(c.info.ronde, 1);
  // Goedkeuren met duim omhoog
  k = await route(post('/telefoon/keuze', { naam: NAAM, keuze: 'goed', duim: 'op' }, s), env);
  assert.equal((await k.json()).status, 'goed');
  o = await (await route(get('/telefoon/opdrachten', s), env)).json();
  assert.deepEqual(o.opdrachten, [{ naam: NAAM, opdracht: 'goed', nr: 2, duim: 'op', opmerking: '' }]);
  // Een nieuwere keuze voordat de pc klaar meldt: de oude "klaar" wist hem niet
  await route(post('/telefoon/keuze', { naam: NAAM, keuze: 'afkeuren' }, s), env);
  await route(post('/telefoon/klaar', { naam: NAAM, nr: 2 }, s), env);
  o = await (await route(get('/telefoon/opdrachten', s), env)).json();
  assert.equal(o.opdrachten[0].opdracht, 'afkeuren');
  assert.equal(o.opdrachten[0].duim, 'op');   // duim blijft staan als hij niet meegestuurd wordt
  // Onzin wordt geweigerd
  assert.equal((await route(post('/telefoon/keuze', { naam: NAAM, keuze: 'verwijder-alles' }, s), env)).status, 400);
  assert.equal((await route(post('/telefoon/keuze', { naam: 'Bestaat niet', keuze: 'goed' }, s), env)).status, 404);
  assert.equal((await route(post('/telefoon/keuze', { naam: '../x', keuze: 'goed' }, s), env)).status, 400);
});

// Workers KV geeft na overschrijven of wissen nog een tijdje de oude waarde terug. Nagebootst: eenmaal gelezen = onthouden.
function traagKV() {
  const kv = nepKV(), gelezen = new Map();
  return { ...kv, async get(k, type) { if (gelezen.has(k)) return gelezen.get(k); const v = await kv.get(k, type); if (v) gelezen.set(k, v); return v; } };
}
const eersteClip = async (env, s) => (await (await route(get('/telefoon/clips', s), env)).json()).clips[0];
const beeld = async (env, link) => new Uint8Array(await (await route(get(link), env)).arrayBuffer());

test('nieuwe versie van een clip: meteen de nieuwe video, ook als KV de oude nog onthoudt', async () => {
  const kv = traagKV();
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel, CLIPS_KV: kv };
  const s = await sessie(env);
  await route(upload(NAAM, s, mp4(3000, 1)), env);
  assert.deepEqual(await beeld(env, (await eersteClip(env, s)).video), mp4(3000, 1));
  await route(upload(NAAM, s, mp4(4000, 2)), env);
  assert.deepEqual(await beeld(env, (await eersteClip(env, s)).video), mp4(4000, 2));
  assert.equal(kv.data.size, 1);   // de vorige versie is opgeruimd
  // Weggehaald en later opnieuw gestuurd: versie begint weer bij 1, maar het is een andere video.
  await route(post('/telefoon/weg', { namen: [NAAM] }, s), env);
  assert.equal(kv.data.size, 0);
  await new Promise((r) => setTimeout(r, 5));
  await route(upload(NAAM, s, mp4(5000, 3)), env);
  const c = await eersteClip(env, s);
  assert.equal(c.versie, 1);
  assert.deepEqual(await beeld(env, c.video), mp4(5000, 3));
});

for (const [soort, maak] of [['R2', () => ({ CLIPS: nepR2() })], ['KV', () => ({ CLIPS_KV: nepKV() })]]) {
  test(`video van voor de versienummers (${soort}): blijft afspeelbaar en wordt opgeruimd`, async () => {
    const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel, ...maak() };
    const data = (env.CLIPS || env.CLIPS_KV).data;
    const s = await sessie(env);
    await route(upload(NAAM, s, mp4(3000, 5)), env);
    const oudeNaam = () => { const [k, v] = [...data][0]; data.clear(); data.set(k.replace(/-\d+-\d+\.mp4$/, '.mp4'), v); };
    oudeNaam();
    assert.match([...data.keys()][0], /^telefoon\/\d+\/[0-9a-f]{64}\.mp4$/);
    assert.deepEqual(await beeld(env, (await eersteClip(env, s)).video), mp4(3000, 5));
    await route(upload(NAAM, s, mp4(3500, 6)), env);
    assert.equal(data.size, 1);
    assert.deepEqual(await beeld(env, (await eersteClip(env, s)).video), mp4(3500, 6));
    oudeNaam();
    await route(post('/telefoon/weg', { namen: [NAAM] }, s), env);
    assert.equal(data.size, 0);
  });
}

test('app: een kaart met een oude videolink krijgt de nieuwe link, tenzij de video speelt', async () => {
  const html = await (await route(get('/app'), {})).text();
  const stuk = html.slice(html.indexOf('function linkTot('), html.indexOf('function speelVlak('));
  const linkOud = new Function(stuk + '; return linkOud;')();
  const uur = 3600 * 1000, nu = 1800000000000;
  const link = (t) => `${base}/telefoon/video?u=1&v=1&tot=${t}&sig=x`;
  const kaart = (t, video = null, fout = false) => ({ dataset: { video: link(t) }, querySelector: (q) => (q === 'video' ? video : q === '.video-fout' && fout ? {} : null) });
  assert.equal(linkOud(kaart(nu), link(nu + uur / 2)), false);     // net opgehaald: laten staan
  assert.equal(linkOud(kaart(nu), link(nu + 7 * uur)), true);      // verlopen
  assert.equal(linkOud(kaart(nu, { paused: true }), link(nu + 7 * uur)), true);
  assert.equal(linkOud(kaart(nu, { paused: false }), link(nu + 7 * uur)), false);   // speelt: niet onderbreken
  assert.equal(linkOud(kaart(nu, null, true), link(nu)), true);    // video laadde niet: opnieuw proberen
  assert.equal(linkOud({ dataset: {}, querySelector: () => null }, link(nu)), true);   // eerst geen video, nu wel
});

test('app: video pas laden na tikken, en steeds maar een tegelijk (anders sluit Android de app)', async () => {
  const html = await (await route(get('/app'), {})).text();
  const kaartCode = html.slice(html.indexOf('function kaart('), html.indexOf('async function kies('));
  assert.ok(!kaartCode.includes("createElement('video')"), 'kaart maakt zelf geen video meer');
  assert.ok(kaartCode.includes('speelVlak(c.video)'));
  const speel = html.slice(html.indexOf('function speel('), html.indexOf('function speel(') + 600);
  assert.match(speel, /querySelectorAll\('video'\)\) stopVideo/);
});

test('app: een kaart met een oude titel wordt vernieuwd, tenzij de video speelt', async () => {
  const html = await (await route(get('/app'), {})).text();
  const stuk = html.slice(html.indexOf('function kaartTekst('), html.indexOf('function chip('));
  const { kaartTekst, tekstOud } = new Function(stuk + '; return { kaartTekst, tekstOud };')();
  const c = { titel: 'Nieuw', info: { score: 7 } };
  const kaart = (tekst, paused = true) => ({ dataset: { tekst }, querySelector: () => ({ paused }) });
  assert.equal(tekstOud(kaart(kaartTekst(c)), c), false);
  assert.equal(tekstOud(kaart(kaartTekst({ ...c, titel: 'Oud' })), c), true);
  assert.equal(tekstOud(kaart(kaartTekst({ ...c, titel: 'Oud' }), false), c), false);
});

test('een ander account ziet en wijzigt jouw clips niet', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel, CLIPS: nepR2() };
  const a = await sessie(env, 'a@voorbeeld.nl');
  const b = await sessie(env, 'b@voorbeeld.nl');
  await route(upload(NAAM, a), env);
  assert.equal((await (await route(get('/telefoon/clips', b), env)).json()).clips.length, 0);
  assert.equal((await route(post('/telefoon/keuze', { naam: NAAM, keuze: 'afkeuren' }, b), env)).status, 404);
  await route(post('/telefoon/weg', { namen: [NAAM] }, b), env);
  assert.equal((await (await route(get('/telefoon/clips', a), env)).json()).clips.length, 1);
});

test('gepost of weg: clip en video worden opgeruimd', async () => {
  const r2 = nepR2();
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel, CLIPS: r2 };
  const s = await sessie(env);
  await route(upload(NAAM, s), env);
  assert.equal(r2.data.size, 1);
  const w = await route(post('/telefoon/weg', { namen: [NAAM, 'Kliplab bestaat niet'] }, s), env);
  assert.equal((await w.json()).weg, 1);
  assert.equal(r2.data.size, 0);
  assert.equal((await (await route(get('/telefoon/clips', s), env)).json()).clips.length, 0);
});

test('geen mp4, te veel clips of zonder naam: geweigerd', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel, CLIPS: nepR2() };
  const s = await sessie(env);
  assert.equal((await route(upload(NAAM, s, new TextEncoder().encode('<html>geen video</html>')), env)).status, 400);
  assert.equal((await route(upload('', s), env)).status, 400);
  for (let i = 0; i < MAX_CLIPS; i++) assert.equal((await route(upload('Kliplab clip ' + i, s), env)).status, 200);
  assert.equal((await route(upload('Kliplab clip extra', s), env)).status, 409);
  assert.equal((await route(upload('Kliplab clip 3', s), env)).status, 200);   // bestaande clip bijwerken mag wel
});

test('leesRange', () => {
  assert.equal(leesRange(null, 100), null);
  assert.deepEqual(leesRange('bytes=0-9', 100), { van: 0, tot: 9 });
  assert.deepEqual(leesRange('bytes=90-', 100), { van: 90, tot: 99 });
  assert.deepEqual(leesRange('bytes=-10', 100), { van: 90, tot: 99 });
  assert.deepEqual(leesRange('bytes=50-500', 100), { van: 50, tot: 99 });
  assert.equal(leesRange('bytes=100-', 100), false);
  assert.equal(leesRange('bytes=9-3', 100), false);
});

test('app: CSP laat alleen het eigen script toe en alleen verkeer met de eigen server', async () => {
  const r = await route(get('/app'), {});
  const html = await r.text();
  const regels = Object.fromEntries(r.headers.get('content-security-policy').split('; ').map((x) => [x.split(' ')[0], x.split(' ').slice(1)]));
  const scripts = [...html.matchAll(/<script[^>]*>([\s\S]*?)<\/script>/g)];
  assert.ok(scripts.length > 0);
  const hash = async (s) => `'sha256-${Buffer.from(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(s))).toString('base64')}'`;
  assert.deepEqual(regels['script-src'], await Promise.all(scripts.map((m) => hash(m[1]))));   // dus geen 'unsafe-inline'
  assert.deepEqual(regels['default-src'], ["'none'"]);
  for (const k of ['media-src', 'connect-src', 'img-src', 'manifest-src', 'worker-src']) assert.deepEqual(regels[k], ["'self'"], k);
  for (const k of ['frame-ancestors', 'base-uri', 'form-action']) assert.deepEqual(regels[k], ["'none'"], k);
  // onclick="..." en javascript:-links worden door de CSP geblokkeerd: die mogen er dus niet in sluipen.
  assert.doesNotMatch(html.replace(/<script>[\s\S]*?<\/script>/g, ''), /\son[a-z]+=|javascript:/i);
});

test('de app zelf: pagina, manifest, service worker, pictogrammen en QR', async () => {
  const env = {};
  const h = await route(get('/app'), env);
  assert.equal(h.status, 200);
  const html = await h.text();
  assert.match(html, /<link rel="manifest" href="\/app\/manifest.webmanifest">/);
  assert.match(html, /apple-touch-icon/);
  assert.equal((await route(get('/app/'), env)).status, 200);
  const m = await (await route(get('/app/manifest.webmanifest'), env)).json();
  assert.equal(m.display, 'standalone');
  assert.equal(m.start_url, '/app');
  assert.ok(m.icons.some((i) => i.sizes === '512x512'));
  const sw = await route(get('/app/sw.js'), env);
  assert.match(sw.headers.get('content-type'), /javascript/);
  assert.equal(sw.headers.get('service-worker-allowed'), '/app');
  for (const p of ['/app/icoon-192.png', '/app/icoon-512.png', '/app/apple-touch-icon.png']) {
    const r = await route(get(p), env);
    assert.equal(r.status, 200);
    const b = new Uint8Array(await r.arrayBuffer());
    assert.deepEqual([...b.slice(1, 4)], [0x50, 0x4e, 0x47]);   // "PNG"
  }
  const q = await (await route(get('/app/qr'), env)).json();
  assert.equal(q.url, base + '/app');
  const q2 = await (await route(get('/app/qr'), { ...env, APP_ADRES: 'https://kliplab.example.com/' })).json();
  assert.equal(q2.url, 'https://kliplab.example.com/app');
  const q3 = await (await route(get('/app/qr'), { ...env, APP_ADRES: 'javascript:alert(1)' })).json();
  assert.equal(q3.url, base + '/app');
  assert.ok(q.qr.length >= 21 && /^[01]+$/.test(q.qr[0]));
  assert.equal((await route(get('/app/bestaat-niet'), env)).status, 404);
});

test('titel gewijzigd op de pc: alleen de tekst verandert, video, status en een wachtende keuze blijven', async () => {
  const env = { DB: nepD1(), ACCOUNT_SLEUTEL: sleutel, CLIPS: nepR2() };
  const s = await sessie(env);
  const lijst = async () => (await (await route(get('/telefoon/clips', s), env)).json()).clips;
  await route(upload(NAAM, s), env);
  await route(post('/telefoon/keuze', { naam: NAAM, keuze: 'goed', duim: 'op' }, s), env);
  const voor = (await lijst())[0];
  const r = await route(post('/telefoon/info', { naam: NAAM, info: { titel: 'Nieuwe titel', tekst: 'Nieuwe titel\n#gaming' } }, s), env);
  assert.equal(r.status, 200);
  const na = (await lijst())[0];
  assert.equal(na.titel, 'Nieuwe titel');
  assert.equal(na.info.tekst, 'Nieuwe titel\n#gaming');
  assert.deepEqual([na.info.stijl, na.info.score, na.info.hook], [voor.info.stijl, voor.info.score, voor.info.hook]);
  assert.deepEqual([na.versie, na.status, na.duim, na.opdracht], [1, 'goed', 'op', 'goed']);
  assert.equal((await (await route(get('/telefoon/opdrachten', s), env)).json()).opdrachten.length, 1);
  // Onbekende clip, een ander account, geen info, niet ingelogd
  const weg = await route(post('/telefoon/info', { naam: 'Kliplab bestaat niet', info: { titel: 'x' } }, s), env);
  assert.equal(weg.status, 404);
  assert.equal((await weg.json()).error, 'niet_gevonden');
  const ander = await sessie(env, 'ander@voorbeeld.nl');
  assert.equal((await route(post('/telefoon/info', { naam: NAAM, info: { titel: 'x' } }, ander), env)).status, 404);
  for (const info of [undefined, 'tekst', ['x']]) assert.equal((await route(post('/telefoon/info', { naam: NAAM, info }, s), env)).status, 400);
  assert.equal((await route(post('/telefoon/info', { naam: NAAM, info: { titel: 'x' } }), env)).status, 401);
  assert.equal((await lijst())[0].titel, 'Nieuwe titel');
});
