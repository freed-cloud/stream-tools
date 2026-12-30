// Kliplab op je telefoon: clips keuren voordat ze gepost worden.
//
// De pc stuurt van elke clip in de wachtrij een kleine voorvertoning (mp4) naar deze server. Op de telefoon
// (de webapp op /app, in te loggen met het Kliplab-account) bekijk je de clip en kies je:
//   goed      -> de clip mag gepost worden
//   afkeuren  -> de clip wordt niet gepost
//   hook      -> opnieuw maken met een andere hooktekst
//   rustig    -> opnieuw maken met minder effecten
//   opnieuw   -> opnieuw maken met een andere stijl en hook (onbeperkt vaak)
// plus een duim omhoog of omlaag, en als je wilt een korte tekst (opmerking): wat kan er beter? De pc begrijpt die en
// stuurt terug wat hij ervan maakte (uitleg). De keuze blijft hier staan als opdracht tot de pc hem ophaalt en uitvoert.
//
// Clips met "TikTok " voor de naam (en doel "tiktok" in info) zijn geen clips om te keuren, maar je best bekeken Reels:
// op het tabblad TikTok kies je goed (naar je TikTok-inbox) of afkeuren (overslaan). Daar horen geen andere keuzes bij.
//
// Opslag: tabel telefoon_clips in D1 (binding DB), video's in R2 (binding CLIPS) of Workers KV (binding CLIPS_KV). Zonder beide werkt alles
// behalve de video's (503 opslag_niet_ingesteld), zodat de pc een duidelijke melding kan geven.
//
// Routes (Authorization: Bearer <sessie van /account/login/code>):
//   PUT  /telefoon/clip?naam=...    (pc) body = mp4, header x-kliplab-info = base64url(JSON) -> { versie }
//   GET  /telefoon/opdrachten       (pc) -> { opdrachten: [{ naam, opdracht, nr, duim, opmerking }] }
//   POST /telefoon/klaar            (pc) { naam, nr, status?, opmerking?, uitleg? } -> { ok }
//   POST /telefoon/info             (pc) { naam, info } -> { ok }   alleen titel, tekst enz.; video en keuze blijven
//   POST /telefoon/weg              (pc) { namen: [...] } -> { ok, weg }
//   GET  /telefoon/clips            (telefoon) -> { clips: [...], opslag }
//   POST /telefoon/keuze            (telefoon) { naam, keuze, duim?, opmerking? } -> { ok, status }
//   GET  /telefoon/video?...&sig=   (telefoon, link uit /telefoon/clips; ondertekend, 6 uur geldig, zonder sessie)

import { sessieGebruiker, sleutelBytes } from './account.js';

export const MAX_VIDEO = 40 * 1024 * 1024;   // voorvertoningen zijn klein (540x960); dit is ruim
export const MAX_VIDEO_KV = 25 * 1024 * 1024 - 1;   // Workers KV: een waarde is hoogstens 25 MiB
// Waar de video's staan: R2 (binding CLIPS) of, zonder R2, Workers KV (binding CLIPS_KV; gratis, geen betaalgegevens nodig).
function heeftOpslag(env) { return !!(env.CLIPS || env.CLIPS_KV); }
export const MAX_CLIPS = 80;                 // per account tegelijk op de server
export const MAX_TIKTOK = 20;                // daarnaast: clips om voor TikTok uit te kiezen
export const MAX_OPMERKING = 200;            // tekens (ook OpmerkingMax in Kliplab/app/opmerking.ps1)
const VIDEO_UREN = 6;
const KEUZES = new Set(['goed', 'afkeuren', 'hook', 'rustig', 'opnieuw', 'terug']);
const KEUZES_TIKTOK = new Set(['goed', 'afkeuren', 'terug']);
const DUIMEN = new Set(['op', 'neer', '']);
const enc = new TextEncoder();

let schemaKlaar = false;
async function zorgVoorSchema(env) {
  if (schemaKlaar) return;
  await env.DB.prepare(`CREATE TABLE IF NOT EXISTS telefoon_clips (
    user_id INTEGER NOT NULL, naam TEXT NOT NULL, titel TEXT NOT NULL DEFAULT '', info TEXT NOT NULL DEFAULT '{}',
    versie INTEGER NOT NULL DEFAULT 0, status TEXT NOT NULL DEFAULT 'keuren', opdracht TEXT, nr INTEGER NOT NULL DEFAULT 0,
    duim TEXT NOT NULL DEFAULT '', grootte INTEGER NOT NULL DEFAULT 0, gemaakt INTEGER NOT NULL, bijgewerkt INTEGER NOT NULL,
    opmerking TEXT NOT NULL DEFAULT '', uitleg TEXT NOT NULL DEFAULT '',
    PRIMARY KEY (user_id, naam))`).run();
  // Een tabel van voor 1.27 heeft deze twee kolommen nog niet.
  try {
    await env.DB.prepare('SELECT opmerking, uitleg FROM telefoon_clips LIMIT 1').first();
  } catch {
    for (const kolom of ['opmerking', 'uitleg']) {
      try { await env.DB.prepare(`ALTER TABLE telefoon_clips ADD COLUMN ${kolom} TEXT NOT NULL DEFAULT ''`).run(); } catch { /* staat er al (een ander verzoek was eerder) */ }
    }
  }
  schemaKlaar = true;
}

export async function telefoon(request, env, pad) {
  if (!env.DB) return json({ error: 'niet_ingesteld', error_description: 'Accounts zijn op deze server nog niet ingesteld.' }, 503);
  await zorgVoorSchema(env);
  const url = new URL(request.url);
  if (pad === '/telefoon/video' && (request.method === 'GET' || request.method === 'HEAD')) return video(request, env, url);

  const g = await sessieGebruiker(request, env);
  if (!g) return json({ error: 'niet_ingelogd', error_description: 'Log eerst in met je Kliplab-account.' }, 401);

  if (pad === '/telefoon/clip' && request.method === 'PUT') return clipOpslaan(request, env, g, url);
  if (pad === '/telefoon/clips' && request.method === 'GET') return clipsLijst(env, g, url);
  if (pad === '/telefoon/opdrachten' && request.method === 'GET') return opdrachten(env, g);
  if (request.method !== 'POST') return json({ error: 'not_found' }, 404);
  const body = await leesJson(request);
  switch (pad) {
    case '/telefoon/keuze': return keuze(env, g, body);
    case '/telefoon/klaar': return klaar(env, g, body);
    case '/telefoon/info': return infoBijwerken(env, g, body);
    case '/telefoon/weg': return weg(env, g, body);
    default: return json({ error: 'not_found' }, 404);
  }
}

// ---------------------------------------------------------------- pc

async function clipOpslaan(request, env, g, url) {
  if (!heeftOpslag(env)) return opslagFout();
  const maxVideo = env.CLIPS ? MAX_VIDEO : MAX_VIDEO_KV;
  const naam = normNaam(url.searchParams.get('naam'));
  if (!naam) return fout('invalid_request', 'naam klopt niet.');
  const lengte = Number(request.headers.get('content-length') || 0);
  if (lengte > maxVideo) return fout('te_groot', 'De voorvertoning is te groot.', 413);
  let info = {};
  try { info = JSON.parse(new TextDecoder().decode(unb64url(request.headers.get('x-kliplab-info') || ''))) || {}; } catch { info = {}; }
  info = schoonInfo(info);
  const bestaand = await env.DB.prepare('SELECT versie, gemaakt FROM telefoon_clips WHERE user_id = ? AND naam = ?').bind(g.id, naam).first();
  if (!bestaand) {
    const tiktok = isTikTok(naam);
    const n = await env.DB.prepare(`SELECT COUNT(*) AS n FROM telefoon_clips WHERE user_id = ? AND naam ${tiktok ? '' : 'NOT '}LIKE 'TikTok %'`).bind(g.id).first();
    if (tiktok && n && Number(n.n) >= MAX_TIKTOK) return fout('te_veel', `Er staan al ${MAX_TIKTOK} clips klaar voor TikTok.`, 409);
    if (!tiktok && n && Number(n.n) >= MAX_CLIPS) return fout('te_veel', `Er staan al ${MAX_CLIPS} clips klaar om te keuren. Keur eerst een paar clips.`, 409);
  }
  const data = new Uint8Array(await request.arrayBuffer());
  if (!data.length) return fout('invalid_request', 'Er zat geen video bij.');
  if (data.length > maxVideo) return fout('te_groot', 'De voorvertoning is te groot.', 413);
  if (!isMp4(data)) return fout('invalid_request', 'Dit is geen mp4-video.');
  const versie = (bestaand ? Number(bestaand.versie) : 0) + 1;
  const t = Date.now();
  const gemaakt = bestaand ? Number(bestaand.gemaakt) : t;
  const sleutel = await videoSleutel(g.id, naam, gemaakt, versie);
  if (env.CLIPS) await env.CLIPS.put(sleutel, data, { httpMetadata: { contentType: 'video/mp4' } });
  else await env.CLIPS_KV.put(sleutel, data);
  if (bestaand) {
    // Een nieuwe versie (bijv. na Hook wisselen): opnieuw te keuren, oude opdracht is uitgevoerd.
    await env.DB.prepare("UPDATE telefoon_clips SET titel = ?, info = ?, versie = ?, status = 'keuren', opdracht = NULL, duim = '', opmerking = '', uitleg = '', grootte = ?, bijgewerkt = ? WHERE user_id = ? AND naam = ?")
      .bind(info.titel || '', JSON.stringify(info), versie, data.length, t, g.id, naam).run();
  } else {
    await env.DB.prepare("INSERT INTO telefoon_clips (user_id, naam, titel, info, versie, status, opdracht, nr, duim, grootte, gemaakt, bijgewerkt) VALUES (?, ?, ?, ?, ?, 'keuren', NULL, 0, '', ?, ?, ?)")
      .bind(g.id, naam, info.titel || '', JSON.stringify(info), versie, data.length, gemaakt, t).run();
  }
  // Pas nu de vorige versie weghalen: ging er hierboven iets mis, dan speelt de oude video nog.
  if (bestaand) await videosWeg(env, g.id, naam, gemaakt, versie - 1);
  return json({ ok: true, versie });
}

// Titel, tekst of game is op de pc veranderd: alleen dat bijwerken. De video, de status en een keuze die nog wacht
// blijven staan. Velden die de pc niet meestuurt houden hun waarde.
async function infoBijwerken(env, g, b) {
  const naam = normNaam(b.naam);
  const nieuw = b.info;
  if (!naam || !nieuw || typeof nieuw !== 'object' || Array.isArray(nieuw)) return fout('invalid_request', 'naam en info zijn nodig.');
  const rij = await env.DB.prepare('SELECT info FROM telefoon_clips WHERE user_id = ? AND naam = ?').bind(g.id, naam).first();
  if (!rij) return fout('niet_gevonden', 'Deze clip staat niet op de server.', 404);
  let oud = {};
  try { oud = JSON.parse(rij.info || '{}') || {}; } catch { oud = {}; }
  const info = schoonInfo({ ...oud, ...nieuw });
  await env.DB.prepare('UPDATE telefoon_clips SET titel = ?, info = ? WHERE user_id = ? AND naam = ?').bind(info.titel, JSON.stringify(info), g.id, naam).run();
  return json({ ok: true });
}

async function opdrachten(env, g) {
  const r = await env.DB.prepare('SELECT naam, opdracht, nr, duim, opmerking FROM telefoon_clips WHERE user_id = ? AND opdracht IS NOT NULL ORDER BY bijgewerkt').bind(g.id).all();
  return json({ opdrachten: (r.results || []).map((x) => ({ naam: x.naam, opdracht: x.opdracht, nr: Number(x.nr), duim: x.duim || '', opmerking: x.opmerking || '' })) });
}

// De pc heeft opdracht nr uitgevoerd. Alleen wissen als er intussen geen nieuwere keuze is gemaakt.
async function klaar(env, g, b) {
  const naam = normNaam(b.naam);
  const nr = Number(b.nr);
  if (!naam || !Number.isInteger(nr)) return fout('invalid_request', 'naam en nr zijn nodig.');
  const status = ['keuren', 'goed', 'afgekeurd', 'bezig', 'gepost'].includes(b.status) ? b.status : null;
  if (status) {
    await env.DB.prepare('UPDATE telefoon_clips SET opdracht = NULL, status = ?, bijgewerkt = ? WHERE user_id = ? AND naam = ? AND nr = ?').bind(status, Date.now(), g.id, naam, nr).run();
  } else {
    await env.DB.prepare('UPDATE telefoon_clips SET opdracht = NULL WHERE user_id = ? AND naam = ? AND nr = ?').bind(g.id, naam, nr).run();
  }
  // Wat je typte (ook als dat op de pc was) en wat de pc ervan begreep. Een oudere pc stuurt dit niet mee.
  if (b.opmerking !== undefined || b.uitleg !== undefined) {
    await env.DB.prepare('UPDATE telefoon_clips SET opmerking = ?, uitleg = ? WHERE user_id = ? AND naam = ? AND nr = ?')
      .bind(schoneOpmerking(b.opmerking), String(b.uitleg ?? '').slice(0, 500), g.id, naam, nr).run();
  }
  return json({ ok: true });
}

// Clips die niet meer gekeurd hoeven te worden (gepost of weg): video en regel weghalen.
async function weg(env, g, b) {
  const namen = Array.isArray(b.namen) ? b.namen.map(normNaam).filter(Boolean).slice(0, 200) : [];
  let n = 0;
  for (const naam of namen) {
    const rij = await env.DB.prepare('SELECT versie, gemaakt FROM telefoon_clips WHERE user_id = ? AND naam = ?').bind(g.id, naam).first();
    if (!rij) continue;
    const r = await env.DB.prepare('DELETE FROM telefoon_clips WHERE user_id = ? AND naam = ?').bind(g.id, naam).run();
    await videosWeg(env, g.id, naam, Number(rij.gemaakt), Number(rij.versie));
    n += Number(r?.meta?.changes || 0);
  }
  return json({ ok: true, weg: n });
}

// ---------------------------------------------------------------- telefoon

async function clipsLijst(env, g, url) {
  const r = await env.DB.prepare('SELECT naam, titel, info, versie, status, opdracht, duim, opmerking, uitleg, gemaakt, bijgewerkt FROM telefoon_clips WHERE user_id = ? ORDER BY gemaakt DESC').bind(g.id).all();
  const tot = Date.now() + VIDEO_UREN * 3600 * 1000;
  const clips = [];
  for (const x of r.results || []) {
    let info = {};
    try { info = JSON.parse(x.info || '{}'); } catch { info = {}; }
    const sig = await onderteken(env, `${g.id}|${x.naam}|${x.versie}|${x.gemaakt}|${tot}`);
    const q = new URLSearchParams({ u: String(g.id), n: x.naam, v: String(x.versie), g: String(x.gemaakt), tot: String(tot), sig });
    clips.push({
      naam: x.naam, titel: x.titel, info, versie: Number(x.versie), status: x.status, opdracht: x.opdracht || '', duim: x.duim || '',
      opmerking: x.opmerking || '', uitleg: x.uitleg || '',
      bijgewerkt: Number(x.bijgewerkt), video: heeftOpslag(env) && sig ? `${url.origin}/telefoon/video?${q}` : '',
    });
  }
  return json({ clips, opslag: heeftOpslag(env), email: g.email });
}

async function keuze(env, g, b) {
  const naam = normNaam(b.naam);
  const k = String(b.keuze || '');
  if (!naam || !(isTikTok(naam) ? KEUZES_TIKTOK : KEUZES).has(k)) return fout('invalid_request', 'naam of keuze klopt niet.');
  const duim = b.duim === undefined ? null : String(b.duim);
  if (duim !== null && !DUIMEN.has(duim)) return fout('invalid_request', 'duim klopt niet.');
  if (b.opmerking !== undefined && typeof b.opmerking !== 'string') return fout('invalid_request', 'opmerking klopt niet.');
  const rij = await env.DB.prepare('SELECT status, duim, opmerking, uitleg FROM telefoon_clips WHERE user_id = ? AND naam = ?').bind(g.id, naam).first();
  if (!rij) return fout('niet_gevonden', 'Deze clip staat niet meer klaar (al gepost of weggehaald).', 404);
  if (rij.status === 'gepost') return fout('al_gepost', 'Deze clip is al gepost.', 409);
  // terug = een goedkeuring of afkeuring ongedaan maken: weer te keuren.
  const status = { goed: 'goed', afkeuren: 'afgekeurd', terug: 'keuren' }[k] || 'bezig';
  const d = duim === null ? (rij.duim || '') : duim;
  // Zonder opmerking erbij (alleen een duim) blijft staan wat je eerder typte. Terug naar keuren: weer leeg.
  const o = k === 'terug' && rij.status !== 'keuren' ? '' : b.opmerking === undefined ? (rij.opmerking || '') : schoneOpmerking(b.opmerking);
  const uitleg = o && o === rij.opmerking ? (rij.uitleg || '') : '';
  await env.DB.prepare('UPDATE telefoon_clips SET status = ?, opdracht = ?, nr = nr + 1, duim = ?, opmerking = ?, uitleg = ?, bijgewerkt = ? WHERE user_id = ? AND naam = ?')
    .bind(status, k, d, o, uitleg, Date.now(), g.id, naam).run();
  return json({ ok: true, status });
}

// Video afspelen (met Range: iPhones vragen video's altijd in stukjes op).
async function video(request, env, url) {
  if (!heeftOpslag(env)) return opslagFout();
  const u = Number(url.searchParams.get('u')), naam = normNaam(url.searchParams.get('n'));
  const v = Number(url.searchParams.get('v')), gemaakt = Number(url.searchParams.get('g')), tot = Number(url.searchParams.get('tot'));
  const sig = url.searchParams.get('sig') || '';
  if (!Number.isInteger(u) || !naam || !Number.isInteger(v) || !gemaakt || !tot || tot < Date.now()) return new Response('Link verlopen.', { status: 403 });
  const goed = await onderteken(env, `${u}|${naam}|${v}|${gemaakt}|${tot}`);
  if (!goed || !gelijk(goed, sig)) return new Response('Link klopt niet.', { status: 403 });
  let sleutel = await videoSleutel(u, naam, gemaakt, v);
  if (!env.CLIPS) return videoUitKv(request, env, sleutel, await oudeSleutel(u, naam));
  let kop = await env.CLIPS.head(sleutel);
  if (!kop) { sleutel = await oudeSleutel(u, naam); kop = await env.CLIPS.head(sleutel); }
  if (!kop) return new Response('Niet gevonden.', { status: 404 });
  const grootte = Number(kop.size);
  const headers = { 'content-type': 'video/mp4', 'accept-ranges': 'bytes', 'cache-control': 'private, max-age=3600' };
  const bereik = leesRange(request.headers.get('range'), grootte);
  if (bereik === false) return new Response(null, { status: 416, headers: { 'content-range': `bytes */${grootte}` } });
  if (request.method === 'HEAD') return new Response(null, { status: 200, headers: { ...headers, 'content-length': String(grootte) } });
  if (bereik) {
    const obj = await env.CLIPS.get(sleutel, { range: { offset: bereik.van, length: bereik.tot - bereik.van + 1 } });
    if (!obj) return new Response('Niet gevonden.', { status: 404 });
    return new Response(obj.body, { status: 206, headers: { ...headers, 'content-length': String(bereik.tot - bereik.van + 1), 'content-range': `bytes ${bereik.van}-${bereik.tot}/${grootte}` } });
  }
  const obj = await env.CLIPS.get(sleutel);
  if (!obj) return new Response('Niet gevonden.', { status: 404 });
  return new Response(obj.body, { status: 200, headers: { ...headers, 'content-length': String(grootte) } });
}

// Zelfde antwoord als hierboven, maar uit Workers KV: de hele video lezen (hoogstens 25 MiB) en het gevraagde stuk sturen.
async function videoUitKv(request, env, sleutel, oud) {
  const buf = (await env.CLIPS_KV.get(sleutel, 'arrayBuffer')) || (await env.CLIPS_KV.get(oud, 'arrayBuffer'));
  if (!buf) return new Response('Niet gevonden.', { status: 404 });
  const d = new Uint8Array(buf);
  const grootte = d.length;
  const headers = { 'content-type': 'video/mp4', 'accept-ranges': 'bytes', 'cache-control': 'private, max-age=3600' };
  const bereik = leesRange(request.headers.get('range'), grootte);
  if (bereik === false) return new Response(null, { status: 416, headers: { 'content-range': `bytes */${grootte}` } });
  if (request.method === 'HEAD') return new Response(null, { status: 200, headers: { ...headers, 'content-length': String(grootte) } });
  if (bereik) {
    return new Response(d.slice(bereik.van, bereik.tot + 1), { status: 206, headers: { ...headers, 'content-length': String(bereik.tot - bereik.van + 1), 'content-range': `bytes ${bereik.van}-${bereik.tot}/${grootte}` } });
  }
  return new Response(d, { status: 200, headers: { ...headers, 'content-length': String(grootte) } });
}

// ---------------------------------------------------------------- hulpjes

// "bytes=a-b", "bytes=a-" of "bytes=-n". null = hele bestand, false = buiten het bestand.
export function leesRange(h, grootte) {
  const m = /^bytes=(\d*)-(\d*)$/.exec(String(h || '').trim());
  if (!m || (m[1] === '' && m[2] === '')) return null;
  let van, tot;
  if (m[1] === '') { const n = Number(m[2]); if (!n) return false; van = Math.max(0, grootte - n); tot = grootte - 1; }
  else { van = Number(m[1]); tot = m[2] === '' ? grootte - 1 : Math.min(Number(m[2]), grootte - 1); }
  if (van >= grootte || tot < van) return false;
  return { van, tot };
}
// Clipnamen van Kliplab ("Kliplab 2026-11-21 13-54-15 moment 06"): letters, cijfers, spatie en - _ . ( ).
function normNaam(n) {
  const s = String(n ?? '').trim();
  return s.length >= 1 && s.length <= 160 && /^[\p{L}\p{N} ._()\-]+$/u.test(s) ? s : '';
}
function isTikTok(naam) { return naam.startsWith('TikTok '); }
function schoneOpmerking(v) { return String(v ?? '').replace(/\s+/g, ' ').trim().slice(0, MAX_OPMERKING).trim(); }
function schoonInfo(i) {
  const tekst = (v, max) => String(v ?? '').slice(0, max);
  const getal = (v) => (Number.isFinite(Number(v)) && v !== '' && v !== null ? Number(v) : null);
  return {
    ...(i.doel === 'tiktok' ? { doel: 'tiktok', eigen: i.eigen === true, plek: getal(i.plek) || 0, ig: getal(i.ig) || 0, yt: getal(i.yt) || 0, keer: getal(i.keer) || 0 } : {}),
    titel: tekst(i.titel, 200), tekst: tekst(i.tekst, 2200), game: tekst(i.game, 80), stijl: tekst(i.stijl, 30),
    hook: tekst(i.hook, 200), hooksoort: tekst(i.hooksoort, 30), score: getal(i.score), label: tekst(i.label, 40), nakijken: tekst(i.nakijken, 120),
    duur: getal(i.duur), pro: !!i.pro, rustig: !!i.rustig, ronde: getal(i.ronde) || 0,
    edits: Array.isArray(i.edits) ? i.edits.slice(0, 30).map((e) => tekst(e, 40)) : [],
  };
}
function isMp4(d) { return d.length > 12 && d[4] === 0x66 && d[5] === 0x74 && d[6] === 0x79 && d[7] === 0x70; }   // "ftyp"
// Elke versie krijgt een eigen plek in de opslag. Workers KV geeft na overschrijven of wissen nog ongeveer een minuut de
// oude waarde terug; met een vaste plek zag je dan de vorige versie. "gemaakt" zit erin omdat versie weer bij 1 begint
// als een clip is weggehaald en later opnieuw komt.
async function videoSleutel(uid, naam, gemaakt, versie) { return `telefoon/${uid}/${await sha256Hex(naam)}-${gemaakt}-${versie}.mp4`; }
// Zo heetten video's voor 21 december 2026. Die blijven afspeelbaar tot de clip vernieuwd of weggehaald wordt.
async function oudeSleutel(uid, naam) { return `telefoon/${uid}/${await sha256Hex(naam)}.mp4`; }
async function videosWeg(env, uid, naam, gemaakt, versie) {
  const bak = env.CLIPS || env.CLIPS_KV;
  if (!bak) return;
  for (const k of [await videoSleutel(uid, naam, gemaakt, versie), await oudeSleutel(uid, naam)]) {
    try { await bak.delete(k); } catch { /* al weg */ }
  }
}
async function onderteken(env, tekst) {
  const raw = sleutelBytes(env.ACCOUNT_SLEUTEL);
  if (!raw) return '';
  // Eigen sleutel voor de videolinks, afgeleid van ACCOUNT_SLEUTEL (dan hoeft er geen extra geheim te komen).
  const basis = await crypto.subtle.importKey('raw', raw, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const afgeleid = new Uint8Array(await crypto.subtle.sign('HMAC', basis, enc.encode('kliplab-telefoon-video')));
  const k = await crypto.subtle.importKey('raw', afgeleid, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  return b64url(new Uint8Array(await crypto.subtle.sign('HMAC', k, enc.encode(tekst))));
}
function gelijk(a, b) {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}
async function sha256Hex(s) {
  const h = new Uint8Array(await crypto.subtle.digest('SHA-256', enc.encode(String(s))));
  return Array.from(h, (x) => x.toString(16).padStart(2, '0')).join('');
}
function b64url(u) { let s = ''; for (const x of u) s += String.fromCharCode(x); return btoa(s).replace(/=+$/, '').replace(/\+/g, '-').replace(/\//g, '_'); }
function unb64url(s) {
  s = String(s).replace(/-/g, '+').replace(/_/g, '/');
  while (s.length % 4) s += '=';
  return Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
}
async function leesJson(request) { try { return (await request.json()) || {}; } catch { return {}; } }
function opslagFout() { return json({ error: 'opslag_niet_ingesteld', error_description: 'De opslag voor video\'s (R2-bucket met binding CLIPS, of KV met binding CLIPS_KV) staat nog niet aan op de Kliplab-server.' }, 503); }
function fout(error, beschrijving, status = 400) { return json({ error, error_description: beschrijving }, status); }
function json(obj, status = 200) {
  return new Response(JSON.stringify(obj), { status, headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' } });
}
