import { test } from 'node:test';
import assert from 'node:assert/strict';
import { route } from '../src/index.js';

const env = {
  GOOGLE_CLIENT_ID: 'g-id', GOOGLE_CLIENT_SECRET: 'g-geheim',
  INSTAGRAM_APP_ID: 'ig-id', INSTAGRAM_APP_SECRET: 'ig-geheim', INSTAGRAM_CONFIG_ID: 'cfg-1',
  TIKTOK_CLIENT_KEY: 'tt-key', TIKTOK_CLIENT_SECRET: 'tt-geheim', TIKTOK_DIRECT_POST: 'false',
};
const base = 'https://kliplab.example';
const post = (pad, body) => new Request(base + pad, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) });
function nepFetch(antwoorden) {
  const calls = [];
  const f = async (url, init = {}) => {
    calls.push({ url: String(url), body: init.body ? Object.fromEntries(new URLSearchParams(String(init.body))) : null });
    const a = antwoorden.shift();
    return new Response(JSON.stringify(a.body), { status: a.status || 200 });
  };
  f.calls = calls;
  return f;
}

test('config geeft alleen openbare ID\'s', async () => {
  const r = await route(new Request(base + '/config'), env);
  const j = await r.json();
  assert.equal(j.google_client_id, 'g-id');
  assert.equal(j.instagram_config_id, 'cfg-1');
  assert.equal(j.tiktok_direct_post, false);
  assert.ok(!JSON.stringify(j).includes('geheim'));
});

test('google token: geheim gaat mee naar Google, niet terug', async () => {
  const f = nepFetch([{ body: { access_token: 'a', refresh_token: 'r', scope: 'x' } }]);
  const r = await route(post('/google/token', { code: 'c', code_verifier: 'v', redirect_uri: 'http://127.0.0.1:5000' }), env, f);
  assert.equal(r.status, 200);
  assert.equal(f.calls[0].url, 'https://oauth2.googleapis.com/token');
  assert.equal(f.calls[0].body.client_secret, 'g-geheim');
  assert.equal((await r.json()).refresh_token, 'r');
});

test('google token: andere redirect wordt geweigerd', async () => {
  const f = nepFetch([]);
  const r = await route(post('/google/token', { code: 'c', code_verifier: 'v', redirect_uri: 'https://boef.example/' }), env, f);
  assert.equal(r.status, 400);
  assert.equal(f.calls.length, 0);
});

test('google refresh: fout van Google gaat ongewijzigd door', async () => {
  const f = nepFetch([{ status: 400, body: { error: 'invalid_grant' } }]);
  const r = await route(post('/google/refresh', { refresh_token: 'r' }), env, f);
  assert.equal(r.status, 400);
  assert.equal((await r.json()).error, 'invalid_grant');
});

test('tiktok token: vaste redirect en geheim', async () => {
  const f = nepFetch([{ body: { access_token: 'a', refresh_token: 'r', open_id: 'o' } }]);
  const r = await route(post('/tiktok/token', { code: 'c', code_verifier: 'v', redirect_uri: 'http://127.0.0.1:53682/tiktok/' }), env, f);
  assert.equal(r.status, 200);
  assert.equal(f.calls[0].body.client_secret, 'tt-geheim');
  assert.equal(f.calls[0].body.client_key, 'tt-key');
  const r2 = await route(post('/tiktok/token', { code: 'c', code_verifier: 'v', redirect_uri: 'http://127.0.0.1:1/tiktok/' }), env, nepFetch([]));
  assert.equal(r2.status, 400);
});

test('instagram terugpagina stuurt door naar de poort uit state', async () => {
  const r = await route(new Request(base + '/terug/instagram?code=abc%23_&state=xyz.53682'), env);
  assert.equal(r.status, 302);
  const loc = new URL(r.headers.get('location'));
  assert.equal(loc.host, '127.0.0.1:53682');
  assert.equal(loc.pathname, '/instagram/');
  assert.equal(loc.searchParams.get('code'), 'abc');
  assert.equal(loc.searchParams.get('state'), 'xyz.53682');
  const fout = await route(new Request(base + '/terug/instagram?code=a&state=xyz.80'), env);
  assert.equal(fout.status, 400);
});

test('instagram token (Unified login): code wordt omgeruild bij graph.facebook.com', async () => {
  const f = nepFetch([{ body: { access_token: 'bisu', token_type: 'bearer' } }]);
  const r = await route(post('/instagram/token', { code: 'c#_' }), env, f);
  const j = await r.json();
  assert.equal(r.status, 200);
  assert.equal(j.access_token, 'bisu');
  assert.equal(j.expires_in, 0);
  const u = new URL(f.calls[0].url);
  assert.equal(u.host, 'graph.facebook.com');
  assert.equal(u.pathname, '/v23.0/oauth/access_token');
  assert.equal(u.searchParams.get('client_secret'), 'ig-geheim');
  assert.equal(u.searchParams.get('redirect_uri'), base + '/terug/instagram');
  assert.equal(u.searchParams.get('code'), 'c');
});

test('instagram token: fout van Meta gaat door', async () => {
  const f = nepFetch([{ status: 400, body: { error: { message: 'Invalid code' } } }]);
  const r = await route(post('/instagram/token', { code: 'x' }), env, f);
  assert.equal(r.status, 400);
});

test('onbekende route en GET op een POST-route geven 404', async () => {
  assert.equal((await route(new Request(base + '/google/token'), env)).status, 404);
  assert.equal((await route(post('/iets', {}), env, nepFetch([]))).status, 404);
});
