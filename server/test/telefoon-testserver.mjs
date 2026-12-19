// Kliplab-server met nep-database en nep-R2, voor de pc-test van Clips keuren op je telefoon (tests/Run-Tests.ps1).
// Gebruik: node test/telefoon-testserver.mjs <poort>   (schrijft "KLAAR <poort> <sessie>" zodra hij luistert)
import { createServer } from 'node:http';
import { randomBytes } from 'node:crypto';
import { route } from '../src/index.js';
import { totp } from '../src/account.js';
import { nepD1 } from './nep-d1.js';
import { nepR2 } from './nep-r2.js';

const poort = Number(process.argv[2] || 8788);
const base = `http://127.0.0.1:${poort}`;
const env = { DB: nepD1(), ACCOUNT_SLEUTEL: randomBytes(32).toString('base64'), CLIPS: nepR2() };
function unbase32(s) { const a = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'; let bits = 0, v = 0; const out = []; for (const c of s) { v = (v << 5) | a.indexOf(c); bits += 5; if (bits >= 8) { out.push((v >>> (bits - 8)) & 255); bits -= 8; } } return new Uint8Array(out); }
const post = (p, b) => route(new Request(base + p, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(b) }), env);
const reg = await (await post('/account/registreer', { email: 'pc@voorbeeld.nl', wachtwoord: 'GeheimWachtwoord!7' })).json();
const code = await totp(unbase32(reg.geheim), Math.floor(Date.now() / 30000));
const sessie = (await (await post('/account/registreer/bevestig', { setup_token: reg.setup_token, code })).json()).sessie;

createServer(async (req, res) => {
  const delen = [];
  for await (const d of req) delen.push(d);
  const body = delen.length && req.method !== 'GET' && req.method !== 'HEAD' ? Buffer.concat(delen) : undefined;
  const headers = {};
  for (const [k, v] of Object.entries(req.headers)) if (typeof v === 'string') headers[k] = v;
  // Voor de test: hoeveel video's staan er in de opslag.
  if (req.url === '/test/r2') { res.writeHead(200, { 'content-type': 'application/json' }); res.end(JSON.stringify({ aantal: env.CLIPS.data.size })); return; }
  try {
    const r = await route(new Request(base + req.url, { method: req.method, headers, body }), env);
    res.writeHead(r.status, Object.fromEntries(r.headers));
    res.end(Buffer.from(await r.arrayBuffer()));
  } catch (e) {
    res.writeHead(500, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ error: 'server_error', error_description: String(e) }));
  }
}).listen(poort, '127.0.0.1', () => console.log(`KLAAR ${poort} ${sessie}`));
