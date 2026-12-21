// Nep-R2 in het geheugen (zelfde aanroepen als Cloudflare R2: put, get met range, head, delete).
export function nepR2() {
  const data = new Map();
  return {
    data,
    async put(k, v) { data.set(k, new Uint8Array(v instanceof ArrayBuffer ? v : v.buffer ? v : new TextEncoder().encode(String(v)))); return {}; },
    async head(k) { const d = data.get(k); return d ? { size: d.length } : null; },
    async get(k, opt = {}) {
      const d = data.get(k);
      if (!d) return null;
      const r = opt.range;
      const stuk = r ? d.slice(r.offset, r.offset + (r.length ?? d.length)) : d;
      return { size: d.length, body: stuk };
    },
    async delete(k) { data.delete(k); },
  };
}

// Nep-Workers-KV in het geheugen (put, get met type, delete), voor de opslag zonder R2.
export function nepKV() {
  const data = new Map();
  return {
    data,
    async put(k, v) { data.set(k, new Uint8Array(v instanceof ArrayBuffer ? v : v.buffer ? v : new TextEncoder().encode(String(v)))); },
    async get(k, type) {
      const d = data.get(k);
      if (!d) return null;
      if (type === 'arrayBuffer') return d.slice().buffer;
      return new TextDecoder().decode(d);
    },
    async delete(k) { data.delete(k); },
  };
}
