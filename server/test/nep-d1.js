// Nep-D1 bovenop SQLite (zelfde SQL als op Cloudflare). Voor de tests en de lokale testserver.
import { readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';

export function nepD1() {
  const db = new DatabaseSync(':memory:');
  db.exec(readFileSync(new URL('../schema.sql', import.meta.url), 'utf8'));
  return {
    raw: db,
    prepare(sql) {
      let args = [];
      const st = {
        bind(...a) { args = a; return st; },
        async first() { return db.prepare(sql).get(...args) ?? null; },
        async all() { return { results: db.prepare(sql).all(...args) }; },
        async run() { const r = db.prepare(sql).run(...args); return { meta: { changes: Number(r.changes), last_row_id: Number(r.lastInsertRowid) } }; },
      };
      return st;
    },
  };
}
