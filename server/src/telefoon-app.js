// De Kliplab-telefoonapp: een webapp (PWA) die je vanuit de browser op je beginscherm zet.
//   GET /app                       de app zelf (inloggen + clips keuren)
//   GET /app/manifest.webmanifest  naam, kleuren en pictogrammen voor "Toevoegen aan beginscherm"
//   GET /app/sw.js                 service worker: de app opent ook bij slecht bereik
//   GET /app/icoon-192.png, /app/icoon-512.png, /app/apple-touch-icon.png
//   GET /app/qr                    { url, qr } : QR-code van de app-link (Kliplab op de pc toont hem)
//                                  Staat APP_ADRES op de server (bv. https://kliplab.freddydenhaan.com), dan wijst de QR daarheen.
// Alles praat met dezelfde server: /account/... om in te loggen, /telefoon/... voor de clips.

import { encode as qrEncode } from './vendor/uqr.js';
import { icoon192, icoon512, apple180 } from './telefoon-iconen.js';

export const APP_VERSIE = '4';

export function telefoonApp(request, pad, env = {}) {
  const url = new URL(request.url);
  if (request.method !== 'GET' && request.method !== 'HEAD') return new Response('Niet gevonden.', { status: 404 });
  switch (pad) {
    case '/app': return appPagina();
    case '/app/manifest.webmanifest': return tekst(JSON.stringify(manifest()), 'application/manifest+json; charset=utf-8', 'no-cache');
    case '/app/sw.js': {
      // De app staat op /app (zonder slash); zonder deze kop mag de service worker alleen /app/... bedienen.
      const r = tekst(SW_JS, 'text/javascript; charset=utf-8', 'no-cache');
      r.headers.set('service-worker-allowed', '/app');
      return r;
    }
    case '/app/icoon-192.png': return png(icoon192);
    case '/app/icoon-512.png': return png(icoon512);
    case '/app/apple-touch-icon.png': return png(apple180);
    case '/app/qr': {
      const link = `${appBasis(env, url)}/app`;
      const qr = qrEncode(link, { ecc: 'M', border: 0 }).data.map((rij) => rij.map((x) => (x ? '1' : '0')).join(''));
      return new Response(JSON.stringify({ url: link, qr }), { headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' } });
    }
    default: return new Response('Niet gevonden.', { status: 404 });
  }
}

// Het adres waarop mensen de app openen. De pc praat soms via een ander adres met de server
// (workers.dev), maar de QR-code moet het eigen domein tonen.
function appBasis(env, url) {
  const a = String(env.APP_ADRES || '').trim().replace(/\/+$/, '');
  return /^https:\/\/[a-z0-9.-]+$/i.test(a) ? a : url.origin;
}

function manifest() {
  return {
    name: 'Kliplab', short_name: 'Kliplab', description: 'Keur je clips voordat Kliplab ze post.',
    id: '/app', start_url: '/app', scope: '/app', display: 'standalone', orientation: 'portrait',
    background_color: '#05060C', theme_color: '#05060C', lang: 'nl',
    icons: [
      { src: '/app/icoon-192.png', sizes: '192x192', type: 'image/png', purpose: 'any' },
      { src: '/app/icoon-512.png', sizes: '512x512', type: 'image/png', purpose: 'any maskable' },
    ],
  };
}
// Content-Security-Policy: de browser voert alleen het script uit dat in APP_HTML staat (vergeleken met de hash) en
// praat alleen met deze server. Tekst die toch als script op de pagina belandt, doet dus niets en kan niets wegsturen.
// De hash volgt vanzelf uit APP_HTML. Laadt de app ooit iets van een ander adres, dan moet dat adres er hier bij.
// Stijl mag wel los in de pagina staan (style="..."): daar kan geen script in.
let csp = '';
async function appPagina() {
  if (!csp) {
    const hashes = [];
    for (const [, code] of APP_HTML.matchAll(/<script>([\s\S]*?)<\/script>/g)) {
      const h = new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(code)));
      hashes.push(`'sha256-${btoa(String.fromCharCode(...h))}'`);
    }
    csp = ["default-src 'none'", `script-src ${hashes.join(' ')}`, "style-src 'unsafe-inline'", "img-src 'self'", "media-src 'self'",
      "connect-src 'self'", "manifest-src 'self'", "worker-src 'self'", "base-uri 'none'", "form-action 'none'", "frame-ancestors 'none'"].join('; ');
  }
  const r = tekst(APP_HTML, 'text/html; charset=utf-8', 'no-cache');
  r.headers.set('content-security-policy', csp);
  r.headers.set('x-frame-options', 'DENY');   // zelfde als frame-ancestors, voor oude browsers
  return r;
}
function tekst(s, type, cache) {
  return new Response(s, { headers: { 'content-type': type, 'cache-control': cache, 'x-content-type-options': 'nosniff', 'referrer-policy': 'no-referrer' } });
}
function png(b64) {
  const bytes = Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
  return new Response(bytes, { headers: { 'content-type': 'image/png', 'cache-control': 'public, max-age=86400' } });
}

// Alleen de app zelf bewaren (zodat hij opent zonder bereik). Clips en inloggen gaan altijd naar de server.
const SW_JS = `const KAST = 'kliplab-app-${APP_VERSIE}';
const SCHIL = ['/app', '/app/manifest.webmanifest', '/app/icoon-192.png', '/app/apple-touch-icon.png'];
self.addEventListener('install', (e) => { e.waitUntil(caches.open(KAST).then((c) => c.addAll(SCHIL)).then(() => self.skipWaiting())); });
self.addEventListener('activate', (e) => { e.waitUntil(caches.keys().then((ks) => Promise.all(ks.filter((k) => k !== KAST).map((k) => caches.delete(k)))).then(() => self.clients.claim())); });
self.addEventListener('fetch', (e) => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET' || u.origin !== location.origin || !SCHIL.includes(u.pathname)) return;
  e.respondWith(fetch(e.request).then((r) => { const kopie = r.clone(); caches.open(KAST).then((c) => c.put(e.request, kopie)); return r; }).catch(() => caches.match(e.request)));
});
`;

// Stijl: zoals Kliplab op de pc (Aurora Bento): donker, glazen tegels, limoen als accent. Niets beweegt vanzelf.
const APP_HTML = `<!DOCTYPE html>
<html lang="nl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="theme-color" content="#05060C">
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
<meta name="apple-mobile-web-app-title" content="Kliplab">
<meta name="referrer" content="no-referrer">
<title>Kliplab</title>
<link rel="manifest" href="/app/manifest.webmanifest">
<link rel="icon" type="image/png" href="/app/icoon-192.png">
<link rel="apple-touch-icon" href="/app/apple-touch-icon.png">
<style>
:root{--achter:#05060C;--zij:#0B0D16;--kaart:#11131E;--kaart2:#1A1D2B;--rand:#2A2F45;--tekst:#F1F3FA;--zacht:#B4BAD4;--accent:#C8F560;--cyaan:#38E1F0;--rood:#FF8A7A;--paars:#A78BFA}
*{box-sizing:border-box;-webkit-tap-highlight-color:transparent}
html,body{margin:0;background:var(--achter);color:var(--tekst);font:16px/1.45 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif}
body{min-height:100vh;padding:env(safe-area-inset-top) 0 env(safe-area-inset-bottom)}
body:before{content:"";position:fixed;inset:-20% -20% auto;height:60vh;pointer-events:none;z-index:-1;
  background:radial-gradient(40% 50% at 20% 30%,rgba(76,125,255,.22),transparent 70%),radial-gradient(35% 45% at 85% 20%,rgba(255,138,61,.16),transparent 70%),radial-gradient(30% 40% at 55% 60%,rgba(200,245,96,.10),transparent 70%)}
header{position:sticky;top:0;z-index:5;display:flex;align-items:center;gap:10px;padding:12px 16px;background:rgba(5,6,12,.86);backdrop-filter:blur(12px);-webkit-backdrop-filter:blur(12px);border-bottom:1px solid var(--rand)}
header img{width:30px;height:30px;border-radius:8px}
header h1{font-size:19px;margin:0;font-weight:800;letter-spacing:.2px;flex:1}
main{max-width:560px;margin:0 auto;padding:14px 14px 40px}
.kaart{background:var(--kaart);border:1px solid var(--rand);border-radius:18px;padding:16px;margin:0 0 14px}
.zacht{color:var(--zacht)}
.klein{font-size:13px}
label{display:block;font-size:14px;color:var(--zacht);margin:12px 0 6px}
input{width:100%;font:inherit;font-size:17px;color:var(--tekst);background:var(--kaart2);border:1px solid var(--rand);border-radius:12px;padding:13px 14px;outline:none}
input:focus{border-color:var(--accent)}
button{font:inherit;font-weight:700;border:1px solid var(--rand);border-radius:14px;background:var(--kaart2);color:var(--tekst);padding:12px 14px;min-height:48px;cursor:pointer}
button:active{background:#242838}
button:disabled{opacity:.5}
.hoofd{background:var(--accent);color:#0B0D16;border-color:var(--accent)}
.hoofd:active{background:#D7FA86}
.gevaar{color:var(--rood);border-color:#5A2A26}
.breed{width:100%;margin-top:16px}
.tekstknop{background:none;border:none;color:var(--zacht);font-weight:600;min-height:40px;padding:8px}
.melding{margin:10px 0 0;padding:10px 12px;border-radius:12px;background:#2A1614;color:var(--rood);font-size:14px;display:none}
.melding.goed{background:#16210F;color:var(--accent)}
.tabs{display:grid;grid-template-columns:repeat(4,1fr);gap:6px;margin:0 0 14px}
.tabs button{min-height:44px;padding:6px 4px;border-radius:12px;font-size:13px;line-height:1.15}
.tabs button b{display:block;font-size:17px}
.clip.tt video,.clip.tt .speel{max-height:42vh}
.tabs.vijf{grid-template-columns:repeat(5,1fr);gap:4px}
.tabs.vijf button{font-size:11.5px;padding:6px 1px;letter-spacing:-.1px}
.binnen .lnk{display:flex;align-items:center;justify-content:center;border:1px solid var(--rand);border-radius:14px;background:var(--kaart2);color:var(--tekst);font-weight:700;min-height:48px;padding:12px 8px;text-decoration:none;text-align:center}
.tabs button.aan{background:var(--tekst);color:var(--achter);border-color:var(--tekst)}
.clip{padding:0;overflow:hidden}
.clip video{display:block;width:100%;max-height:58vh;aspect-ratio:9/16;object-fit:contain;background:#000}
.clip .speel{position:relative;display:flex;align-items:center;justify-content:center;width:100%;max-height:58vh;aspect-ratio:9/16;margin:0;padding:0;border:0;border-radius:0;background:#000;color:var(--tekst);font:inherit;cursor:pointer}
.clip .speel span{display:flex;align-items:center;gap:10px;padding:14px 22px;border-radius:999px;background:rgba(255,255,255,.12);font-size:17px;font-weight:600}
.clip .geen-video{aspect-ratio:9/16;max-height:40vh;display:flex;align-items:center;justify-content:center;background:#000;color:var(--zacht);padding:20px;text-align:center;font-size:14px}
.clip .video-fout{flex-direction:column;gap:12px;aspect-ratio:auto;min-height:200px}
.clip .video-fout p{margin:0}
.clip .binnen{padding:14px 14px 16px}
.clip h2{font-size:17px;margin:0 0 6px;line-height:1.3;word-wrap:break-word}
.chips{display:flex;flex-wrap:wrap;gap:6px;margin:0 0 12px}
.chip{font-size:12px;padding:3px 9px;border-radius:999px;background:var(--kaart2);border:1px solid var(--rand);color:var(--zacht)}
.chip.groen{color:var(--accent);border-color:#3B4A1E}
.chip.paars{color:var(--paars);border-color:#3C3463}
.chip.rood{color:var(--rood);border-color:#5A2A26}
.nakijken{margin:0 0 12px;padding:10px 12px;border-radius:12px;background:#2A1614;color:var(--rood);font-size:14px;font-weight:600}
.rij{display:grid;grid-template-columns:1fr 1fr;gap:8px}
.rij3{display:grid;grid-template-columns:1fr 1fr 1fr;gap:8px;margin-top:8px}
.rij3 button{font-size:13px;padding:10px 6px;line-height:1.2}
.duimen{display:flex;gap:8px;margin-top:8px}
.duimen button{flex:1;min-height:44px;font-size:20px}
.duimen button.aan{border-color:var(--accent);background:#1C2412}
.status{margin:0 0 10px;padding:10px 12px;border-radius:12px;background:var(--kaart2);font-size:14px;color:var(--zacht)}
.status.goed{color:var(--accent);background:#16210F}
.status.af{color:var(--rood);background:#2A1614}
.opm{margin:0 0 12px}
.opm label{margin:0 0 6px;font-size:13px}
.opm input{font-size:16px;padding:11px 12px}
.opm input::placeholder{color:#8088A6}
.opmerking{margin:0 0 10px;padding:10px 12px;border-radius:12px;border:1px solid var(--rand);font-size:14px;overflow-wrap:anywhere}
.opmerking p{margin:4px 0 0;color:var(--zacht);font-size:13px}
.leeg{text-align:center;padding:30px 16px}
.leeg b{display:block;font-size:18px;margin-bottom:6px}
details{margin-top:10px}
summary{color:var(--zacht);font-size:14px;cursor:pointer}
pre{white-space:pre-wrap;font:13px/1.45 inherit;color:var(--zacht);margin:8px 0 0}
.verborgen{display:none!important}
.uitleg{padding:12px 14px;font-size:14px}
.uitleg ol{margin:6px 0 0;padding-left:20px;color:var(--zacht)}
.uitleg li{margin:2px 0}
.uitleg .tekstknop{min-height:36px;padding:4px;margin-top:4px;font-size:13px}
</style>
</head>
<body>
<header><img src="/app/icoon-192.png" alt=""><h1>Kliplab</h1><button id="vernieuw" class="tekstknop verborgen" type="button">Vernieuwen</button><button id="uit" class="tekstknop verborgen" type="button">Uitloggen</button></header>
<main>
  <section id="login" class="verborgen">
    <div class="kaart">
      <h2 style="margin:0 0 4px;font-size:22px">Inloggen</h2>
      <p class="zacht klein" style="margin:0">Met je Kliplab-account, net als op je pc.</p>
      <form id="fWachtwoord">
        <label for="email">E-mailadres</label><input id="email" type="email" autocomplete="username" inputmode="email" required>
        <label for="ww">Wachtwoord</label><input id="ww" type="password" autocomplete="current-password" required>
        <button class="hoofd breed" type="submit">Verder</button>
      </form>
      <form id="fCode" class="verborgen">
        <label for="code">Code uit je authenticator-app</label><input id="code" inputmode="numeric" autocomplete="one-time-code" maxlength="20" required>
        <p class="zacht klein" style="margin:6px 0 0">Geen toegang tot de app? Vul een van je herstelcodes in.</p>
        <button class="hoofd breed" type="submit">Inloggen</button>
        <button id="terugLogin" class="tekstknop breed" type="button">Terug</button>
      </form>
      <p id="loginFout" class="melding"></p>
    </div>
  </section>
  <section id="clips" class="verborgen">
    <div id="installeer" class="kaart uitleg verborgen">
      <b>Zet Kliplab op je beginscherm</b>
      <ol id="installeerStappen"></ol>
      <button id="installeerKnop" class="hoofd breed verborgen" type="button">Op beginscherm zetten</button>
      <button id="installeerWeg" class="tekstknop breed" type="button">Niet meer tonen</button>
    </div>
    <div class="tabs" id="tabs"></div>
    <p id="clipsFout" class="melding"></p>
    <div id="lijst"></div>
  </section>
</main>
<script>
'use strict';
const $ = (id) => document.getElementById(id);
const opslag = { get: (k) => { try { return localStorage.getItem(k) || ''; } catch { return ''; } }, set: (k, v) => { try { v ? localStorage.setItem(k, v) : localStorage.removeItem(k); } catch {} } };
let sessie = opslag.get('kliplab_sessie');
let loginToken = '';
let alle = [];
let tab = 'keuren';
let bezigMet = new Set();
const concept = new Map();   // wat je typte en nog niet verstuurde, per clip (blijft staan als de lijst ververst)

const TABS = [['keuren', 'Keuren'], ['bezig', 'In de maak'], ['goed', 'Goed'], ['afgekeurd', 'Afgekeurd']];
// Je best bekeken Reels, om naar TikTok te sturen. Het tabblad is er alleen als de pc clips heeft klaargezet.
const TIKTOK = ['tiktok', 'TikTok'];
function isTikTok(c) { return !!(c.info && c.info.doel === 'tiktok'); }
const STIJL = { reactie: 'Reactie', chaos: 'Chaos', filmisch: 'Filmisch', klassiek: 'Klassiek' };
const OPDRACHT = { hook: 'Andere hook', rustig: 'Minder effecten', opnieuw: 'Opnieuw maken', goed: 'Goedgekeurd', afkeuren: 'Afgekeurd', terug: 'Terug naar keuren' };

async function api(methode, pad, body) {
  const h = {};
  if (sessie) h.authorization = 'Bearer ' + sessie;
  if (body) h['content-type'] = 'application/json';
  let r;
  try { r = await fetch(pad, { method: methode, headers: h, body: body ? JSON.stringify(body) : undefined, cache: 'no-store' }); }
  catch { return { ok: false, status: 0, data: { error_description: 'Geen verbinding met Kliplab. Heb je internet?' } }; }
  let data = {};
  try { data = await r.json(); } catch {}
  if (r.status === 401 && pad.startsWith('/telefoon/')) { uitloggen(false); }
  return { ok: r.ok, status: r.status, data };
}
function melding(el, tekst, goed) { el.textContent = tekst || ''; el.style.display = tekst ? 'block' : 'none'; el.classList.toggle('goed', !!goed); }
function toon(scherm) {
  $('login').classList.toggle('verborgen', scherm !== 'login');
  $('clips').classList.toggle('verborgen', scherm !== 'clips');
  $('uit').classList.toggle('verborgen', scherm !== 'clips');
  $('vernieuw').classList.toggle('verborgen', scherm !== 'clips');
}

// ---------- inloggen
$('fWachtwoord').addEventListener('submit', async (e) => {
  e.preventDefault(); melding($('loginFout'), '');
  const knop = e.submitter || e.target.querySelector('button'); knop.disabled = true;
  const r = await api('POST', '/account/login', { email: $('email').value.trim(), wachtwoord: $('ww').value });
  knop.disabled = false;
  if (!r.ok) { melding($('loginFout'), r.data.error_description || 'Inloggen lukte niet.'); return; }
  loginToken = r.data.login_token;
  $('fWachtwoord').classList.add('verborgen'); $('fCode').classList.remove('verborgen'); $('code').value = ''; $('code').focus();
});
$('fCode').addEventListener('submit', async (e) => {
  e.preventDefault(); melding($('loginFout'), '');
  const knop = e.submitter || e.target.querySelector('button'); knop.disabled = true;
  const c = $('code').value.replace(/\\s+/g, '');
  const body = /^\\d{6}$/.test(c) ? { login_token: loginToken, code: c } : { login_token: loginToken, herstelcode: c };
  const r = await api('POST', '/account/login/code', body);
  knop.disabled = false;
  if (!r.ok) { melding($('loginFout'), r.data.error_description || 'Die code klopt niet.'); return; }
  sessie = r.data.sessie; opslag.set('kliplab_sessie', sessie); $('ww').value = '';
  opslag.set('kliplab_email', $('email').value.trim());
  start();
});
$('terugLogin').addEventListener('click', () => { $('fCode').classList.add('verborgen'); $('fWachtwoord').classList.remove('verborgen'); melding($('loginFout'), ''); });
async function uitloggen(vraag) {
  if (vraag && !confirm('Uitloggen op deze telefoon?')) return;
  if (vraag && sessie) await api('POST', '/account/uitloggen', {});
  sessie = ''; opslag.set('kliplab_sessie', '');
  $('fCode').classList.add('verborgen'); $('fWachtwoord').classList.remove('verborgen');
  $('email').value = opslag.get('kliplab_email');
  toon('login');
}
$('uit').addEventListener('click', () => uitloggen(true));
$('vernieuw').addEventListener('click', () => laad(true));

// ---------- clips
async function laad(knop) {
  if (!sessie) return;
  if (knop) { $('vernieuw').disabled = true; $('vernieuw').textContent = 'Bezig...'; }
  const r = await api('GET', '/telefoon/clips');
  if (knop) { $('vernieuw').disabled = false; $('vernieuw').textContent = 'Vernieuwen'; }
  if (!sessie) return;
  if (!r.ok) { melding($('clipsFout'), r.data.error_description || 'Clips ophalen lukte niet.'); return; }
  melding($('clipsFout'), r.data.opslag ? '' : 'De opslag voor video\\'s staat nog niet aan op de Kliplab-server. Je ziet de clips zodra die aan staat.');
  alle = r.data.clips || [];
  for (const n of [...concept.keys()]) if (!alle.some((c) => c.naam === n && c.status === 'keuren')) concept.delete(n);
  if (typt()) { straks = true; return; }
  teken();
}
// Typ je net een opmerking, dan wacht het verversen van de lijst: anders valt het toetsenbord weg.
let straks = false;
function typt() { const a = document.activeElement; return !!(a && a.closest && a.closest('.opm')); }
// Even wachten na het typen, zodat de knop waar je op tikt niet onder je vinger wordt vervangen.
document.addEventListener('focusout', () => { setTimeout(() => { if (straks && !typt() && !bezigMet.size) { straks = false; teken(); } }, 600); });
function aantal(t) { return t === 'tiktok' ? alle.filter((c) => isTikTok(c) && c.status === 'keuren').length : alle.filter((c) => c.status === t && !isTikTok(c)).length; }
// Eerst wat je nog moet kiezen (beste bovenaan), dan wat onderweg is, en als laatste wat je oversloeg.
function tikTokClips() {
  const rang = { keuren: 0, goed: 1, gepost: 2, afgekeurd: 3 };
  return alle.filter(isTikTok).sort((a, b) => (rang[a.status] - rang[b.status]) || (a.info.plek - b.info.plek));
}
function teken() {
  straks = false;
  const tabs = $('tabs'); tabs.textContent = '';
  const metTikTok = alle.some(isTikTok);
  if (tab === 'tiktok' && !metTikTok) tab = 'keuren';
  tabs.classList.toggle('vijf', metTikTok);
  for (const [k, naam] of metTikTok ? [TABS[0], TIKTOK, ...TABS.slice(1)] : TABS) {
    const b = document.createElement('button'); b.type = 'button';
    const tal = document.createElement('b'); tal.textContent = aantal(k); b.append(tal, naam);
    b.className = k === tab ? 'aan' : '';
    b.addEventListener('click', () => { tab = k; teken(); window.scrollTo(0, 0); });
    tabs.appendChild(b);
  }
  // Video's die al in beeld staan laten staan (anders stopt een clip die je net afspeelt).
  const lijst = $('lijst');
  const zicht = tab === 'tiktok' ? tikTokClips() : alle.filter((c) => c.status === tab && !isTikTok(c));
  const oud = new Map([...lijst.querySelectorAll('[data-naam]')].map((el) => [el.dataset.naam + '|' + el.dataset.versie + '|' + el.dataset.status, el]));
  lijst.textContent = '';
  if (!zicht.length) {
    const d = document.createElement('div'); d.className = 'kaart leeg';
    const b = document.createElement('b');
    const p = document.createElement('p'); p.className = 'zacht klein'; p.style.margin = '0';
    if (tab === 'keuren') { b.textContent = 'Niets te keuren'; p.textContent = alle.length ? 'Alle clips zijn gekeurd. Nieuwe clips verschijnen hier vanzelf zodra Kliplab ze heeft gemaakt.' : 'Nog geen clips. Staat Clips keuren op je telefoon aan in Kliplab op je pc (Instellingen > Koppelingen)? Dan verschijnen nieuwe clips hier vanzelf.'; }
    else if (tab === 'bezig') { b.textContent = 'Niets in de maak'; p.textContent = 'Kies bij een clip Hook wisselen, Effecten minder of Opnieuw maken: dan maakt je pc een nieuwe versie.'; }
    else { b.textContent = 'Nog niets hier'; p.textContent = ''; }
    d.append(b, p); lijst.appendChild(d); return;
  }
  for (const c of zicht) {
    const k = c.naam + '|' + c.versie + '|' + c.status;
    const el = oud.get(k);
    lijst.appendChild(el && !bezigMet.has(c.naam) && !linkOud(el, c.video) && !tekstOud(el, c) ? el : kaart(c));
  }
}
// Een videolink is 6 uur geldig. Blijft de app langer open, dan krijgt de kaart de nieuwe link (behalve als hij net speelt).
// Vergeleken met de nieuwe link en niet met de klok van de telefoon, want die kan verkeerd staan.
function linkTot(u) { const m = /[?&]tot=(\\d+)/.exec(u || ''); return m ? Number(m[1]) : 0; }
function linkOud(el, nieuw) {
  const v = el.querySelector('video');
  if (v && !v.paused) return false;
  if (el.querySelector('.video-fout')) return true;   // video laadde niet: opnieuw proberen
  const oud = (el.dataset && el.dataset.video) || '';
  if (!oud || !nieuw) return oud !== (nieuw || '');
  return linkTot(nieuw) - linkTot(oud) > 3 * 3600 * 1000;
}
// Video's pas laden als je erop tikt, en steeds maar een tegelijk. Tientallen video's tegelijk laden (80 clips om te
// keuren) kost een Android-telefoon zoveel geheugen dat Chrome de app afsluit zodra je er een afspeelt.
function speelVlak(link) {
  const b = document.createElement('button'); b.type = 'button'; b.className = 'speel'; b.setAttribute('aria-label', 'Video afspelen');
  const s = document.createElement('span'); s.textContent = '\u25B6  Afspelen'; b.appendChild(s);
  b.addEventListener('click', () => speel(b, link));
  return b;
}
function stopVideo(v) {
  const kaartEl = v.closest('[data-video]');
  v.pause(); v.removeAttribute('src'); try { v.load(); } catch {}
  v.replaceWith(speelVlak(kaartEl ? kaartEl.dataset.video : ''));
}
function speel(vlak, link) {
  for (const andere of document.querySelectorAll('video')) stopVideo(andere);
  const v = document.createElement('video');
  v.controls = true; v.playsInline = true; v.setAttribute('playsinline', ''); v.preload = 'auto'; v.autoplay = true; v.src = link;
  v.addEventListener('error', () => videoFout(v));
  vlak.replaceWith(v);
  const p = v.play(); if (p && p.catch) p.catch(() => {});
}
// Titel, tekst of game veranderd op de pc: kaart opnieuw maken, behalve als de video net speelt.
function kaartTekst(c) { return JSON.stringify([c.titel, c.info, c.opmerking || '', c.uitleg || '', c.opdracht && c.opmerking ? 1 : 0]); }
function tekstOud(el, c) { const v = el.querySelector('video'); return (!v || v.paused) && el.dataset.tekst !== kaartTekst(c); }
function chip(tekst, soort) { const s = document.createElement('span'); s.className = 'chip' + (soort ? ' ' + soort : ''); s.textContent = tekst; return s; }
function knop(tekst, klasse, fn) { const b = document.createElement('button'); b.type = 'button'; b.textContent = tekst; if (klasse) b.className = klasse; b.addEventListener('click', fn); return b; }
// Laadt een video niet, zeg dat dan in plaats van een zwart vlak. Vernieuwen haalt een nieuwe link op.
function videoFout(v) {
  const g = document.createElement('div'); g.className = 'geen-video video-fout';
  const t = document.createElement('p'); t.textContent = navigator.onLine === false ? 'Geen internet, dus de video laadt niet.' : 'De video laadt niet.';
  g.append(t, knop('Opnieuw laden', '', () => laad(true)));
  v.replaceWith(g);
}
// Korte tekst bij je keuze: wat kan er beter? Gaat mee met de knop waar je daarna op tikt.
function opmerkingVeld(c) {
  const d = document.createElement('div'); d.className = 'opm';
  const l = document.createElement('label'); l.textContent = 'Wat kan beter? (mag leeg)';
  const i = document.createElement('input'); i.type = 'text'; i.maxLength = 200; i.autocomplete = 'off'; i.enterKeyHint = 'done';
  i.placeholder = 'Bijv. stopt te vroeg, ondertitels groter'; i.value = concept.get(c.naam) || '';
  i.id = 'opm-' + c.naam; l.htmlFor = i.id;
  i.addEventListener('input', () => { if (i.value.trim()) concept.set(c.naam, i.value); else concept.delete(c.naam); });
  i.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); i.blur(); } });
  d.append(l, i); return d;
}
// Wat je typte, en wat de pc ervan begreep zodra die het heeft verwerkt.
function opmerkingTekst(c) {
  const d = document.createElement('div'); d.className = 'opmerking'; d.textContent = 'Jouw opmerking: ' + c.opmerking;
  const p = document.createElement('p'); p.textContent = c.uitleg || (c.opdracht ? 'Je pc leest dit zodra hij aan staat.' : '');
  if (p.textContent) d.appendChild(p);
  return d;
}
function kaart(c) {
  const d = document.createElement('article');
  d.className = 'kaart clip'; d.dataset.naam = c.naam; d.dataset.versie = c.versie; d.dataset.status = c.status; d.dataset.tekst = kaartTekst(c);
  if (c.video) {
    d.dataset.video = c.video;
    d.appendChild(speelVlak(c.video));
  } else {
    const g = document.createElement('div'); g.className = 'geen-video'; g.textContent = 'Geen video (opslag staat nog niet aan).'; d.appendChild(g);
  }
  const b = document.createElement('div'); b.className = 'binnen';
  const i = c.info || {};
  if (isTikTok(c)) { d.classList.add('tt'); tikTokBinnen(b, c, i); d.appendChild(b); return d; }
  const h = document.createElement('h2'); h.textContent = c.titel || c.naam; b.appendChild(h);
  const chips = document.createElement('div'); chips.className = 'chips';
  if (i.stijl) chips.appendChild(chip('Stijl ' + (STIJL[i.stijl] || i.stijl), 'paars'));
  if (i.score !== null && i.score !== undefined) chips.appendChild(chip('Viraal-score ' + i.score, 'groen'));
  if (i.duur) chips.appendChild(chip(Math.round(i.duur) + ' s'));
  if (i.game) chips.appendChild(chip(i.game));
  if (i.rustig) chips.appendChild(chip('Minder effecten'));
  if (i.ronde) chips.appendChild(chip('Versie ' + (i.ronde + 1)));
  if (c.versie > 1 && !i.ronde) chips.appendChild(chip('Versie ' + c.versie));
  b.appendChild(chips);
  if (i.nakijken) { const p = document.createElement('p'); p.className = 'nakijken'; p.textContent = i.nakijken; b.appendChild(p); }
  if (i.hook) { const p = document.createElement('p'); p.className = 'klein zacht'; p.style.margin = '0 0 12px'; p.textContent = 'Hook: ' + i.hook; b.appendChild(p); }

  // Ook bij een nieuwe versie: dan staat eronder wat Kliplab met je opmerking deed.
  if (c.opmerking) b.appendChild(opmerkingTekst(c));
  // Weer te keuren met uitleg erbij: een nieuwe versie maken lukte niet, en waarom.
  else if (c.status === 'keuren' && c.uitleg) { const m = document.createElement('div'); m.className = 'opmerking'; m.textContent = c.uitleg; b.appendChild(m); }
  if (c.status === 'bezig') {
    const s = document.createElement('div'); s.className = 'status';
    s.textContent = (OPDRACHT[c.opdracht] || 'Nieuwe versie') + ': je pc maakt een nieuwe versie. Die verschijnt vanzelf bij Keuren (staat je pc uit, dan gebeurt het zodra hij aan gaat).';
    b.appendChild(s);
  } else if (c.status === 'goed') {
    const s = document.createElement('div'); s.className = 'status goed'; s.textContent = 'Goedgekeurd. Kliplab post deze clip op de volgende posttijd.'; b.appendChild(s);
    b.appendChild(knop('Toch weer keuren', 'breed', () => kies(c, 'terug')));
  } else if (c.status === 'afgekeurd') {
    const s = document.createElement('div'); s.className = 'status af'; s.textContent = 'Afgekeurd. Deze clip wordt niet gepost.'; b.appendChild(s);
    b.appendChild(knop('Toch weer keuren', 'breed', () => kies(c, 'terug')));
  } else {
    b.appendChild(opmerkingVeld(c));
    const rij = document.createElement('div'); rij.className = 'rij';
    rij.append(knop('Goed, posten', 'hoofd', () => kies(c, 'goed')), knop('Afkeuren', 'gevaar', () => kies(c, 'afkeuren')));
    b.appendChild(rij);
    const rij3 = document.createElement('div'); rij3.className = 'rij3';
    rij3.append(knop('Hook wisselen', '', () => kies(c, 'hook')), knop('Effecten minder', '', () => kies(c, 'rustig')), knop('Opnieuw maken', '', () => kies(c, 'opnieuw')));
    b.appendChild(rij3);
  }
  if (c.status !== 'bezig') {
    const du = document.createElement('div'); du.className = 'duimen';
    const op = knop('\\u{1F44D}', c.duim === 'op' ? 'aan' : '', () => duim(c, c.duim === 'op' ? '' : 'op'));
    const neer = knop('\\u{1F44E}', c.duim === 'neer' ? 'aan' : '', () => duim(c, c.duim === 'neer' ? '' : 'neer'));
    op.setAttribute('aria-label', 'Duim omhoog'); neer.setAttribute('aria-label', 'Duim omlaag');
    du.append(op, neer); b.appendChild(du);
  }
  if (i.tekst) {
    const det = document.createElement('details'); const s = document.createElement('summary'); s.textContent = 'Tekst bij de post';
    const pre = document.createElement('pre'); pre.textContent = i.tekst; det.append(s, pre); b.appendChild(det);
  }
  d.appendChild(b);
  return d;
}
// Een clip op het tabblad TikTok: hoe vaak bekeken, en kiezen. Kopieren en TikTok openen als hij in je inbox staat.
function tikTokBinnen(b, c, i) {
  const h = document.createElement('h2'); h.textContent = c.titel || c.naam; b.appendChild(h);
  const chips = document.createElement('div'); chips.className = 'chips';
  if (i.ig) chips.appendChild(chip(i.ig + 'x bekeken op Instagram', 'groen'));
  if (i.keer >= 1.5) chips.appendChild(chip(String(i.keer).replace('.', ',') + ' keer je middelste Reel', 'paars'));
  if (i.yt) chips.appendChild(chip(i.yt + 'x op YouTube'));
  b.appendChild(chips);
  if (i.eigen) {
    const e = document.createElement('p'); e.className = 'zacht klein'; e.style.margin = '0 0 12px';
    e.textContent = i.hook ? 'Nieuw voor TikTok, in beeld: ' + i.hook : 'Nieuwe titel voor TikTok.'; b.appendChild(e);
  }
  const s = document.createElement('div'); s.className = 'status';
  if (c.status === 'gepost') { s.className = 'status goed'; s.textContent = c.uitleg || 'Staat in je TikTok-inbox.'; b.appendChild(s); b.appendChild(tikTokAfmaken(i)); }
  else if (c.status === 'goed') { s.textContent = c.uitleg || 'Gekozen. Je pc stuurt hem naar je TikTok-inbox (staat je pc uit, dan zodra hij aan gaat).'; b.append(s, knop('Toch niet', 'breed', () => kies(c, 'terug'))); }
  else if (c.status === 'afgekeurd') { s.textContent = c.uitleg || 'Overgeslagen voor TikTok.'; b.append(s, knop('Toch weer kiezen', 'breed', () => kies(c, 'terug'))); }
  else {
    if (c.uitleg) { s.className = 'status af'; s.textContent = c.uitleg; b.appendChild(s); }
    const rij = document.createElement('div'); rij.className = 'rij';
    rij.append(knop('Naar TikTok', 'hoofd', () => kies(c, 'goed')), knop('Overslaan', '', () => kies(c, 'afkeuren')));
    b.appendChild(rij);
  }
  if (i.tekst) {
    const det = document.createElement('details'); const sm = document.createElement('summary'); sm.textContent = 'Tekst bij de post';
    const pre = document.createElement('pre'); pre.textContent = i.tekst; det.append(sm, pre); b.appendChild(det);
  }
}
function tikTokAfmaken(i) {
  const rij = document.createElement('div'); rij.className = 'rij';
  const k = knop('Tekst kopi\u00EBren', 'hoofd', async () => {
    try { await navigator.clipboard.writeText(i.tekst || ''); k.textContent = 'Gekopieerd'; } catch { k.textContent = 'Lukte niet: kopieer hieronder'; }
  });
  const a = document.createElement('a'); a.className = 'lnk'; a.href = 'https://www.tiktok.com/'; a.target = '_blank'; a.rel = 'noopener noreferrer'; a.textContent = 'TikTok openen';
  rij.append(k, a); return rij;
}
async function kies(c, keuze) {
  bezigMet.add(c.naam);
  for (const el of document.querySelectorAll('[data-naam] button')) if (el.closest('[data-naam]').dataset.naam === c.naam) el.disabled = true;
  const body = { naam: c.naam, keuze };
  if (c.status === 'keuren' && !isTikTok(c)) body.opmerking = (concept.get(c.naam) || '').replace(/\\s+/g, ' ').trim();
  const r = await api('POST', '/telefoon/keuze', body);
  bezigMet.delete(c.naam);
  if (!r.ok) { melding($('clipsFout'), r.data.error_description || 'Dat lukte niet. Probeer het nog eens.'); await laad(); return; }
  melding($('clipsFout'), '');
  concept.delete(c.naam);
  werkBij(c, { status: r.data.status, opdracht: keuze, opmerking: body.opmerking || '', uitleg: '' });
  teken();
}
// De lijst kan intussen ververst zijn: dan is c een oude kopie. Daarom ook de clip in de lijst van nu bijwerken.
function werkBij(c, velden) { Object.assign(c, velden); const nu = alle.find((x) => x.naam === c.naam); if (nu && nu !== c) Object.assign(nu, velden); }
async function duim(c, d) {
  const r = await api('POST', '/telefoon/keuze', { naam: c.naam, keuze: c.status === 'goed' ? 'goed' : c.status === 'afgekeurd' ? 'afkeuren' : 'terug', duim: d });
  if (!r.ok) { melding($('clipsFout'), r.data.error_description || 'Dat lukte niet.'); return; }
  werkBij(c, { duim: d, status: r.data.status }); bezigMet.add(c.naam); teken(); bezigMet.delete(c.naam);
}

// ---------- op het beginscherm zetten
let installPrompt = null;
window.addEventListener('beforeinstallprompt', (e) => { e.preventDefault(); installPrompt = e; installUitleg(); });
function installUitleg() {
  const los = matchMedia('(display-mode: standalone)').matches || navigator.standalone;
  if (los || opslag.get('kliplab_installeer_weg')) { $('installeer').classList.add('verborgen'); return; }
  const ios = /iphone|ipad|ipod/i.test(navigator.userAgent);
  const ol = $('installeerStappen'); ol.textContent = '';
  const stappen = ios
    ? ['Open deze pagina in Safari.', 'Tik onderin op Deel (het vierkantje met de pijl omhoog).', 'Kies Zet op beginscherm en tik op Voeg toe.']
    : installPrompt ? ['Tik op de knop hieronder.'] : ['Tik in Chrome rechtsboven op de drie puntjes.', 'Kies App installeren of Toevoegen aan startscherm.'];
  for (const s of stappen) { const li = document.createElement('li'); li.textContent = s; ol.appendChild(li); }
  $('installeerKnop').classList.toggle('verborgen', !installPrompt);
  $('installeer').classList.remove('verborgen');
}
$('installeerKnop').addEventListener('click', async () => { if (!installPrompt) return; installPrompt.prompt(); try { await installPrompt.userChoice; } catch {} installPrompt = null; installUitleg(); });
$('installeerWeg').addEventListener('click', () => { opslag.set('kliplab_installeer_weg', '1'); $('installeer').classList.add('verborgen'); });

// ---------- start
function start() {
  if (!sessie) { $('email').value = opslag.get('kliplab_email'); toon('login'); return; }
  toon('clips'); installUitleg(); laad();
}
// Bij terugkomen in de app (of elke halve minuut als hij open staat) nieuwe clips ophalen. Niets beweegt vanzelf:
// alleen de lijst wordt bijgewerkt, en een video die je afspeelt blijft staan.
document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') laad(); });
setInterval(() => { if (document.visibilityState === 'visible' && ![...document.querySelectorAll('video')].some((v) => !v.paused)) laad(); }, 30000);
if ('serviceWorker' in navigator) navigator.serviceWorker.register('/app/sw.js', { scope: '/app' }).catch(() => {});
start();
</script>
</body>
</html>`;
