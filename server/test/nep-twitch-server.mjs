// De echte Kliplab-server op deze pc, met een nep-Twitch erachter. Voor tests/Kliktest-LiveCheck.ps1.
// Gebruik: node nep-twitch-server.mjs <poort>
import { createServer } from 'node:http';
import { route } from '../src/index.js';

const env = { TWITCH_CLIENT_ID: 'nep', TWITCH_CLIENT_SECRET: 'nep' };
const nepTwitch = async (url) => {
  const u = String(url);
  const data = u.includes('/oauth2/token') ? { access_token: 'nep', expires_in: 3600 }
    : u.includes('/users?') ? { data: [{ id: '1' }] }
    : u.includes('/channels?') ? { data: [{ title: 'kom gezellig zijn', game_name: 'Arma Reforger', content_classification_labels: ['DrugsIntoxication', 'MatureGame', 'ViolentGraphic'] }] }
    : { data: [{ title: 'kom gezellig zijn' }, { title: 'kom gezellig zijn' }, { title: 'kom gezellig zijn' }] };
  return new Response(JSON.stringify(data), { status: 200 });
};
createServer(async (req, res) => {
  const r = await route(new Request('http://127.0.0.1' + req.url), env, nepTwitch);
  res.writeHead(r.status, { 'Content-Type': 'application/json; charset=utf-8' });
  res.end(await r.text());
}).listen(Number(process.argv[2]), '127.0.0.1');
