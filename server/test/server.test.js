import { test } from 'node:test';
import assert from 'node:assert/strict';
import { route, resetTwitchToken } from '../src/index.js';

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
  assert.equal(j.tiktok_client_key, 'tt-key');
  // Zonder geheim kan TikTok koppelen niet: dan de sleutel ook niet geven, anders eindigt inloggen in een fout.
  const zonder = await (await route(new Request(base + '/config'), { ...env, TIKTOK_CLIENT_SECRET: '' })).json();
  assert.equal(zonder.tiktok_client_key, '');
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

// Twitch-categorie: welke game wordt er nu gestreamd?
const twitchEnv = { ...env, TWITCH_CLIENT_ID: 'tw-id', TWITCH_CLIENT_SECRET: 'tw-geheim' };
function nepTwitch(antwoorden) {
  const calls = [];
  const f = async (url, init = {}) => {
    calls.push({ url: String(url), headers: init.headers || {}, body: init.body ? Object.fromEntries(new URLSearchParams(String(init.body))) : null });
    const a = antwoorden.shift();
    return new Response(JSON.stringify(a.body), { status: a.status || 200 });
  };
  f.calls = calls;
  return f;
}
test('twitch: live game wordt gegeven, geheim blijft op de server', async () => {
  resetTwitchToken();
  const f = nepTwitch([{ body: { access_token: 'app', expires_in: 5000000 } }, { body: { data: [{ game_name: 'Grand Theft Auto VI', game_id: '1', started_at: '2026-12-16T20:00:00Z' }] } }]);
  const r = await route(new Request(base + '/twitch/game?login=PlayingParentsNL'), twitchEnv, f);
  const j = await r.json();
  assert.equal(r.status, 200);
  assert.deepEqual([j.live, j.game], [true, 'Grand Theft Auto VI']);
  assert.equal(f.calls[0].body.client_secret, 'tw-geheim');
  assert.equal(f.calls[1].url, 'https://api.twitch.tv/helix/streams?user_login=playingparentsnl');
  assert.equal(f.calls[1].headers.Authorization, 'Bearer app');
  assert.ok(!JSON.stringify(j).includes('geheim'));
  // Token wordt hergebruikt.
  const f2 = nepTwitch([{ body: { data: [] } }]);
  const j2 = await (await route(new Request(base + '/twitch/game?login=playingparentsnl'), twitchEnv, f2)).json();
  assert.deepEqual([j2.live, j2.game, f2.calls.length], [false, '', 1]);
});
test('twitch: verlopen token wordt een keer vernieuwd', async () => {
  const f = nepTwitch([{ status: 401, body: {} }, { body: { access_token: 'nieuw', expires_in: 3600 } }, { body: { data: [{ game_name: 'Arma Reforger' }] } }]);
  const j = await (await route(new Request(base + '/twitch/game?login=playingparentsnl'), twitchEnv, f)).json();
  assert.equal(j.game, 'Arma Reforger');
  assert.equal(f.calls[2].headers.Authorization, 'Bearer nieuw');
});
test('twitch: niet ingesteld en foute naam', async () => {
  const f = nepTwitch([]);
  assert.equal((await route(new Request(base + '/twitch/game?login=playingparentsnl'), env, f)).status, 503);
  assert.equal((await route(new Request(base + '/twitch/game?login=x%20y'), twitchEnv, f)).status, 400);
  assert.equal(f.calls.length, 0);
});

test('twitch kanaal: titel, labels en vorige titels, met een nieuwe token na 401', async () => {
  resetTwitchToken();
  const antwoord = (url) => {
    if (url.includes('/oauth2/token')) return { body: { access_token: 'app', expires_in: 3600 } };
    if (url.includes('/users?')) return { body: { data: [{ id: '77' }] } };
    if (url.includes('/channels?')) return { body: { data: [{ title: 'kom gezellig zijn', game_name: 'Arma Reforger', content_classification_labels: ['MatureGame', 'ViolentGraphic'] }] } };
    return { body: { data: [{ title: 'kom gezellig zijn' }, { title: 'Papa solo' }] } };
  };
  const calls = []; let eerste = true;
  const f = async (url) => {
    calls.push(String(url));
    if (String(url).includes('/users?') && eerste) { eerste = false; return new Response('{}', { status: 401 }); }
    const a = antwoord(String(url)); return new Response(JSON.stringify(a.body), { status: 200 });
  };
  const r = await route(new Request(base + '/twitch/kanaal?login=@PlayingParentsNL'), twitchEnv, f);
  const j = await r.json();
  assert.equal(r.status, 200);
  assert.deepEqual(j, { gevonden: true, titel: 'kom gezellig zijn', game: 'Arma Reforger', labels: ['MatureGame', 'ViolentGraphic'], vorige: ['kom gezellig zijn', 'Papa solo'] });
  assert.equal(calls.filter((c) => c.includes('/oauth2/token')).length, 2);
  assert.ok(calls.some((c) => c === 'https://api.twitch.tv/helix/channels?broadcaster_id=77'));
});
test('twitch kanaal: onbekend, fout bij Twitch, niet ingesteld en foute naam', async () => {
  resetTwitchToken();
  const tok = { body: { access_token: 'app', expires_in: 3600 } };
  assert.deepEqual(await (await route(new Request(base + '/twitch/kanaal?login=bestaatniet'), twitchEnv, nepTwitch([tok, { body: { data: [] } }]))).json(), { gevonden: false });
  assert.equal((await route(new Request(base + '/twitch/kanaal?login=playingparentsnl'), twitchEnv, nepTwitch([{ status: 500, body: {} }]))).status, 502);
  assert.equal((await route(new Request(base + '/twitch/kanaal?login=playingparentsnl'), env, nepTwitch([]))).status, 503);
  assert.equal((await route(new Request(base + '/twitch/kanaal?login=x%20y'), twitchEnv, nepTwitch([]))).status, 400);
  resetTwitchToken();
});

const twEnv = { ...env, TWITCH_CLIENT_ID: 'tw-id', TWITCH_CLIENT_SECRET: 'tw-geheim' };

test('twitch token: vaste redirect, geheim gaat mee naar Twitch', async () => {
  const f = nepFetch([{ body: { access_token: 'a', refresh_token: 'r', scope: ['channel:manage:clips'] } }]);
  const r = await route(post('/twitch/token', { code: 'c', redirect_uri: 'http://localhost:53682/twitch/' }), twEnv, f);
  assert.equal(r.status, 200);
  assert.equal(f.calls[0].url, 'https://id.twitch.tv/oauth2/token');
  assert.equal(f.calls[0].body.client_secret, 'tw-geheim');
  assert.equal(f.calls[0].body.client_id, 'tw-id');
  assert.equal(f.calls[0].body.grant_type, 'authorization_code');
  assert.equal(f.calls[0].body.redirect_uri, 'http://localhost:53682/twitch/');
  assert.equal((await r.json()).refresh_token, 'r');
});

test('twitch token: andere redirect of geen code wordt geweigerd', async () => {
  const f = nepFetch([]);
  assert.equal((await route(post('/twitch/token', { code: 'c', redirect_uri: 'https://boef.example/' }), twEnv, f)).status, 400);
  assert.equal((await route(post('/twitch/token', { redirect_uri: 'http://localhost:53682/twitch/' }), twEnv, f)).status, 400);
  assert.equal(f.calls.length, 0);
});

test('twitch refresh: geheim mee, fout van Twitch gaat ongewijzigd door', async () => {
  const f = nepFetch([{ status: 400, body: { status: 400, message: 'Invalid refresh token' } }]);
  const r = await route(post('/twitch/refresh', { refresh_token: 'r' }), twEnv, f);
  assert.equal(r.status, 400);
  assert.equal(f.calls[0].body.grant_type, 'refresh_token');
  assert.equal(f.calls[0].body.client_secret, 'tw-geheim');
  assert.equal((await r.json()).message, 'Invalid refresh token');
});

test('twitch: zonder geheim op de server 503 en geen client-id in config', async () => {
  const f = nepFetch([]);
  const r = await route(post('/twitch/token', { code: 'c', redirect_uri: 'http://localhost:53682/twitch/' }), { ...env, TWITCH_CLIENT_ID: 'tw-id' }, f);
  assert.equal(r.status, 503);
  assert.equal(f.calls.length, 0);
  const c1 = await (await route(new Request(base + '/config'), { ...env, TWITCH_CLIENT_ID: 'tw-id' })).json();
  assert.equal(c1.twitch_client_id, '');
  const c2 = await (await route(new Request(base + '/config'), twEnv)).json();
  assert.equal(c2.twitch_client_id, 'tw-id');
  assert.ok(!JSON.stringify(c2).includes('geheim'));
});
