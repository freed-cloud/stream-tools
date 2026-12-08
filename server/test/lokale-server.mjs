// Lokale Kliplab-server met een nep-database, voor de Windows-test van het inlogvenster (tests/Kliktest-Account.ps1).
// Gebruik: node test/lokale-server.mjs <poort>   (schrijft "KLAAR <poort>" zodra hij luistert)
import { createServer } from 'node:http';
import { randomBytes } from 'node:crypto';
import { route } from '../src/index.js';
import { nepD1 } from './nep-d1.js';

const poort = Number(process.argv[2] || 8787);
// E-mail: niet echt versturen, maar onthouden (de kliktest leest ze via GET /test/mails).
const mails = [];
const env = {
  DB: nepD1(), ACCOUNT_SLEUTEL: randomBytes(32).toString('base64'), RESEND_API_KEY: 're_test',
  __fetch: async (url, opt) => { mails.push(JSON.parse(opt.body)); return new Response('{}', { status: 200 }); },
};

createServer(async (req, res) => {
  const delen = [];
  for await (const d of req) delen.push(d);
  const body = delen.length && req.method !== 'GET' && req.method !== 'HEAD' ? Buffer.concat(delen) : undefined;
  const headers = {};
  for (const [k, v] of Object.entries(req.headers)) if (typeof v === 'string') headers[k] = v;
  if (req.url === '/test/mails') { res.writeHead(200, { 'content-type': 'application/json' }); res.end(JSON.stringify(mails)); return; }
  try {
    const r = await route(new Request(`http://127.0.0.1:${poort}${req.url}`, { method: req.method, headers, body }), env);
    res.writeHead(r.status, Object.fromEntries(r.headers));
    res.end(Buffer.from(await r.arrayBuffer()));
  } catch (e) {
    res.writeHead(500, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ error: 'server_error', error_description: String(e) }));
  }
}).listen(poort, '127.0.0.1', () => console.log(`KLAAR ${poort}`));
