import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { createHmac } from 'node:crypto';
import { route } from '../src/index.js';
import { handtekeningKlopt, status, _kopen } from '../src/abonnement.js';

function nepD1() {
  const db = new DatabaseSync(':memory:');
  db.exec(readFileSync(new URL('../schema.sql', import.meta.url), 'utf8'));
  return {
    raw: db,
    prepare(sql) {
      let args = [];
      const st = {
        bind(...a) { args = a; return st; },
        async first() { return db.prepare(sql).get(...args) ?? null; },
        async run() { const r = db.prepare(sql).run(...args); return { meta: { changes: Number(r.changes) } }; },
      };
      return st;
    },
  };
}
const GEHEIM = 'pdl_ntfset_test';
const base = 'https://kliplab.example';
function teken(body, ts = Math.floor(Date.now() / 1000), geheim = GEHEIM) {
  return `ts=${ts};h1=${createHmac('sha256', geheim).update(`${ts}:${body}`).digest('hex')}`;
}
function hook(ev, kop) {
  const body = JSON.stringify(ev);
  return new Request(base + '/abonnement/paddle', { method: 'POST', headers: { 'paddle-signature': kop ?? teken(body) }, body });
}
const ev = (status, user = '1', occurred = '2026-12-05T10:00:00Z', type = 'subscription.updated') => ({
  event_type: type, occurred_at: occurred,
  data: { id: 'sub_01', customer_id: 'ctm_01', status, custom_data: { kliplab_user: user }, current_billing_period: { ends_at: '2027-01-05T10:00:00Z' } },
});

test('handtekening: goed, fout geheim, verlopen, ontbreekt', async () => {
  const b = '{"a":1}';
  assert.equal(await handtekeningKlopt(teken(b), b, GEHEIM), true);
  assert.equal(await handtekeningKlopt(teken(b, undefined, 'ander'), b, GEHEIM), false);
  assert.equal(await handtekeningKlopt(teken(b, Math.floor(Date.now() / 1000) - 3600), b, GEHEIM), false);
  assert.equal(await handtekeningKlopt(teken(b), b + ' ', GEHEIM), false);
  assert.equal(await handtekeningKlopt(null, b, GEHEIM), false);
});

test('webhook zonder geldige handtekening wordt geweigerd en slaat niets op', async () => {
  const env = { DB: nepD1(), PADDLE_WEBHOOK_SECRET: GEHEIM };
  const r = await route(hook(ev('active'), 'ts=1;h1=00'), env);
  assert.equal(r.status, 401);
  assert.deepEqual(await status(env, 1), { actief: false, status: 'geen', tot: null });
});

test('webhook zet status; oudere gebeurtenis overschrijft niet', async () => {
  const env = { DB: nepD1(), PADDLE_WEBHOOK_SECRET: GEHEIM };
  assert.equal((await route(hook(ev('active', '1', '2026-12-05T10:00:00Z', 'subscription.created')), env)).status, 200);
  assert.deepEqual(await status(env, 1), { actief: true, status: 'active', tot: '2027-01-05T10:00:00Z' });
  await route(hook(ev('canceled', '1', '2026-12-06T10:00:00Z')), env);
  assert.equal((await status(env, 1)).actief, false);
  await route(hook(ev('active', '1', '2026-12-05T12:00:00Z')), env); // te laat binnen, ouder
  assert.equal((await status(env, 1)).status, 'canceled');
});

test('past_due en trialing tellen als actief; paused niet', async () => {
  const env = { DB: nepD1(), PADDLE_WEBHOOK_SECRET: GEHEIM };
  for (const [s, actief, t] of [['trialing', true, '01'], ['past_due', true, '02'], ['paused', false, '03']]) {
    await route(hook(ev(s, '1', `2026-12-${t}T00:00:00Z`)), env);
    assert.equal((await status(env, 1)).actief, actief, s);
  }
});

test('webhook zonder Kliplab-gebruiker of ander soort bericht: genegeerd', async () => {
  const env = { DB: nepD1(), PADDLE_WEBHOOK_SECRET: GEHEIM };
  assert.equal((await route(hook(ev('active', 'abc')), env)).status, 200);
  assert.equal((await route(hook({ event_type: 'transaction.completed', data: {} }), env)).status, 200);
  assert.equal(env.DB.raw.prepare('SELECT COUNT(*) n FROM abonnementen').get().n, 0);
});

test('status en kopen vragen een sessie; zonder database 503', async () => {
  assert.equal((await route(new Request(base + '/abonnement'), { DB: nepD1() })).status, 401);
  assert.equal((await route(new Request(base + '/abonnement/kopen', { method: 'POST' }), { DB: nepD1() })).status, 401);
  assert.equal((await route(new Request(base + '/abonnement'), {})).status, 503);
});

test('kopen: maakt Paddle-transactie met Kliplab-gebruiker en geeft de betaal-url', async () => {
  const env = { DB: nepD1(), PADDLE_API_KEY: 'k', PADDLE_PRICE_ID: 'pri_1', PADDLE_SANDBOX: 'true' };
  let gezien;
  const r = await _kopen(env, { id: 7 }, async (url, init) => { gezien = { url, init }; return new Response(JSON.stringify({ data: { checkout: { url: 'https://pay.example/c' } } }), { status: 201 }); });
  assert.equal(r.status, 200);
  assert.deepEqual(await r.json(), { url: 'https://pay.example/c' });
  assert.equal(gezien.url, 'https://sandbox-api.paddle.com/transactions');
  assert.equal(gezien.init.headers.authorization, 'Bearer k');
  assert.deepEqual(JSON.parse(gezien.init.body), { items: [{ price_id: 'pri_1', quantity: 1 }], custom_data: { kliplab_user: '7' } });
  const fout = await _kopen(env, { id: 8 }, async () => new Response('{}', { status: 400 }));
  assert.equal(fout.status, 502);
});

test('heeftAbonnement: alleen met sessie en actief abonnement', async () => {
  const { heeftAbonnement } = await import('../src/abonnement.js');
  assert.equal(await heeftAbonnement(new Request(base + '/x'), { DB: nepD1() }), false);
  assert.equal(await heeftAbonnement(new Request(base + '/x'), {}), false);
});
