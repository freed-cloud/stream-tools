import test from 'node:test';
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { route } from '../src/index.js';
import { nepD1 } from './nep-d1.js';

const base = 'https://kliplab.test';
const TEL = 'Mozilla/5.0 (iPhone; CPU iPhone OS 19_0 like Mac OS X) AppleWebKit/605.1.15 Instagram 400.0';
const maakEnv = () => ({ DB: nepD1(), ACCOUNT_SLEUTEL: randomBytes(32).toString('base64'), TWITCH_CLIENT_ID: 'tw-id', APP_ADRES: 'https://kliplab.voorbeeld.nl' });
const twitch = (body, status = 200) => async (url, opt) => {
  assert.equal(url, 'https://id.twitch.tv/oauth2/validate');
  assert.equal(opt.headers.Authorization, 'OAuth tok123');
  return new Response(JSON.stringify(body), { status });
};
const mijn = twitch({ client_id: 'tw-id', login: 'PlayingParentsNL' });
const stand = (env, f = mijn, kop = { authorization: 'Bearer tok123' }) => route(new Request(base + '/kijklink/stand', { headers: kop }), env, f);
const klik = (env, pad, ip = '1.1.1.1', ua = TEL, extra = {}) => route(new Request(base + pad, { headers: { 'user-agent': ua, 'cf-connecting-ip': ip, ...extra } }), env);

test('kijklink: stuurt door naar Twitch en telt per platform', async () => {
  const env = maakEnv();
  const s = await (await stand(env)).json();
  assert.equal(s.kanaal, 'playingparentsnl');
  assert.equal(s.links.instagram, 'https://kliplab.voorbeeld.nl/live/playingparentsnl/i');
  assert.deepEqual(s.kliks, { overig: 0, instagram: 0, youtube: 0, tiktok: 0 });
  const r = await klik(env, '/live/PlayingParentsNL/i');
  assert.equal(r.status, 302);
  assert.equal(r.headers.get('location'), 'https://www.twitch.tv/playingparentsnl');
  assert.equal(r.headers.get('cache-control'), 'no-store');
  await klik(env, '/live/playingparentsnl/i', '2.2.2.2');
  await klik(env, '/live/playingparentsnl/y', '3.3.3.3');
  await klik(env, '/live/playingparentsnl', '4.4.4.4');
  assert.deepEqual((await (await stand(env)).json()).kliks, { overig: 1, instagram: 2, youtube: 1, tiktok: 0 });
});
test('kijklink: dubbele kliks, voorvertoningen, HEAD en prefetch tellen niet', async () => {
  const env = maakEnv(); await stand(env);
  for (let i = 0; i < 5; i++) await klik(env, '/live/playingparentsnl/i');
  await klik(env, '/live/playingparentsnl/i', '5.5.5.5', 'facebookexternalhit/1.1');
  await klik(env, '/live/playingparentsnl/i', '6.6.6.6', '');
  await klik(env, '/live/playingparentsnl/i', '7.7.7.7', TEL, { 'sec-purpose': 'prefetch' });
  const h = await route(new Request(base + '/live/playingparentsnl/i', { method: 'HEAD', headers: { 'user-agent': TEL } }), env);
  assert.equal(h.status, 302);
  assert.equal((await (await stand(env)).json()).kliks.instagram, 1);
  assert.equal(JSON.stringify(env.DB.raw.prepare('SELECT * FROM limieten').all()).includes('1.1.1.1'), false);
});
test('kijklink: een onbekend kanaal wordt doorgestuurd maar niet opgeslagen', async () => {
  const env = maakEnv(); await stand(env);
  assert.equal((await klik(env, '/live/iemandanders/i')).status, 302);
  assert.equal(env.DB.raw.prepare('SELECT COUNT(*) AS n FROM kijkkliks').get().n, 0);
  assert.equal(env.DB.raw.prepare('SELECT COUNT(*) AS n FROM limieten').get().n, 0);
});
test('kijklink: werkt ook zonder database, en stuurt nooit ergens anders heen', async () => {
  assert.equal((await klik({}, '/live/playingparentsnl/i')).status, 302);
  const stuk = { DB: { prepare() { throw new Error('stuk'); } } };
  assert.equal((await klik(stuk, '/live/playingparentsnl/i')).status, 302);
  for (const pad of ['/live/a', '/live/evil.com/i', '/live/%2f%2fevil/i', '/live/naam/x', '/live/naam/i/extra']) assert.equal((await klik(maakEnv(), pad)).status, 404, pad);
});
test('kijklink: de stand is alleen voor de eigenaar van het kanaal', async () => {
  const env = maakEnv();
  assert.equal((await stand(env, mijn, {})).status, 401);
  assert.equal((await stand(env, twitch({ status: 401 }, 401))).status, 401);
  assert.equal((await stand(env, twitch({ client_id: 'andere-app', login: 'playingparentsnl' }))).status, 401);
  assert.equal((await stand(env, twitch({}, 503))).status, 502);
  assert.equal((await stand({}, mijn)).status, 503);
});
