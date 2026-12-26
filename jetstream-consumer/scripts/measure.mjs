// measure.mjs: how many events a second the consumer takes, over made-up
// events from two made-up hosts. The whole of src/index.js runs, in a process
// of its own with the memory the service has; only its socket (ws) and its
// network (fetch, and hosts.js’s own) are replaced. Nothing leaves this machine.
//
//   node scripts/measure.mjs [--events 200000] [--src <dir>]
//
// "wrong rows" is what is in the made-up database at the end and shouldn't be,
// or the other way round.
import { spawnSync } from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = fileURLToPath(import.meta.url);
const arg = (name, or) => { const i = process.argv.indexOf(`--${name}`); return i > 0 ? process.argv[i + 1] : or; };
const EVENTS = Number(arg('events', 200000));

if (!process.env.MEASURE) {
  const src = resolve(arg('src', join(dirname(here), '..', 'src')));
  for (const mix of ['the network: nine in ten a stranger’s', 'ours alone']) {
    const cwd = mkdtempSync(join(tmpdir(), 'tracker-measure-'));
    const run = spawnSync(process.execPath, ['--max-old-space-size=256', '--expose-gc', '--import', pathToFileURL(here).href, join(src, 'index.js')], {
      cwd, encoding: 'utf8', env: { PATH: process.env.PATH, MEASURE: mix, MEASURE_EVENTS: String(EVENTS), SUPABASE_URL: 'http://db.invalid', SUPABASE_KEY: 'k', JETSTREAM_HOSTS: 'a.invalid,b.invalid', STATS_INTERVAL_MS: '0', LOG_LEVEL: 'error', MEASURE_HOSTS: pathToFileURL(join(src, 'hosts.js')).href },
    });
    rmSync(cwd, { recursive: true, force: true });
    console.log(run.stdout.trim() || run.stderr.trim().slice(-2000));
  }
} else {
  const { registerHooks } = await import('node:module');
  const { EventEmitter } = await import('node:events');
  const { performance } = await import('node:perf_hooks');
  let seed = 7;
  const rnd = (n) => { seed = (seed * 1103515245 + 12345) & 0x7fffffff; return (seed >> 8) % n; };
  const C = 'to.atpota.tracker.';
  const A32 = '234567abcdefghijklmnopqrstuvwxyz';
  const tid = (n) => { let s = ''; for (let i = 0; i < 13; i++) { s = A32[n % 32] + s; n = Math.floor(n / 32); } return s; };

  // The events, as text: one list, which the second host sends 300 behind.
  const ours = process.env.MEASURE.startsWith('ours') ? 100 : 10;
  const count = Number(process.env.MEASURE_EVENTS) / 2;
  const alive = new Map(); // what a true copy holds at the end
  const kept = [];
  const lines = [];
  for (let i = 0; i < count; i++) {
    const rev = tid(1.7e15 + i * 1000);
    const time_us = 1.7e15 + i;
    if (rnd(100) >= ours) {
      const did = `did:plc:stranger${i}`;
      lines.push(JSON.stringify(rnd(2)
        ? { did, time_us, kind: 'identity', identity: { did, handle: `s${i}.example`, seq: i, time: '2026-12-26T00:00:00Z' } }
        : { did, time_us, kind: 'account', account: { did, active: rnd(100) !== 0, seq: i, time: '2026-12-26T00:00:00Z' } }));
      continue;
    }
    const did = `did:plc:ours${rnd(1000)}`;
    let commit;
    if (kept.length && rnd(100) < 25) {
      const [uri] = kept.splice(rnd(kept.length), 1);
      const [, , d, collection, rkey] = uri.split('/');
      alive.delete(uri);
      lines.push(JSON.stringify({ did: d, time_us, kind: 'commit', commit: { rev, operation: 'delete', collection, rkey } }));
      continue;
    }
    const like = rnd(5) === 0;
    const collection = C + (like ? 'like' : 'entry');
    const rkey = tid(1.6e15 + i * 7);
    const uri = `at://${did}/${collection}/${rkey}`;
    const cid = `bafy${i}`;
    commit = { rev, operation: 'create', collection, rkey, cid, record: like
      ? { $type: collection, subject: `at://did:plc:ours${rnd(1000)}/${C}entry/${rkey}`, createdAt: '2026-12-26T00:00:00Z' }
      : { $type: collection, tracker: `at://${did}/${C}number/1`, trackerKind: 'number', value: rnd(100), date: '2026-12-26', note: 'A run in the park, slower than yesterday’s but further.', createdAt: '2026-12-26T00:00:00Z' } };
    alive.set(uri, cid); kept.push(uri);
    lines.push(JSON.stringify({ did, time_us, kind: 'commit', commit }));
  }

  const rows = new Map();
  let requests = 0; let last = 0; let reads = 0;
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  const json = (body, status = 200) => new Response(status === 204 ? null : JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
  globalThis.fetch = async (input, init = {}) => {
    const url = new URL(typeof input === 'string' ? input : input.url ?? String(input));
    const method = init.method || 'GET';
    if (url.host !== 'db.invalid') { await wait(20); return json({ handle: 'someone.example', did: url.searchParams.get('repo') }); }
    requests++;
    await wait(5);
    last = performance.now();
    const table = url.pathname.split('/').pop();
    if (method === 'POST' && !url.pathname.includes('/rpc/')) {
      if (table !== 'trackerapp_notifications') for (const r of JSON.parse(init.body)) rows.set(r.uri, r.cid);
      return new Response(null, { status: 201 });
    }
    if (method === 'DELETE') {
      if (table !== 'trackerapp_notifications') for (const u of (url.searchParams.get('uri') || '').matchAll(/at:\/\/[^",)]+/g)) rows.delete(u[0]);
      return json(null, 204);
    }
    reads++;
    return json([]);
  };

  // The handles too: each is its own account's, after as long as fetch takes.
  const { network } = await import(process.env.MEASURE_HOSTS);
  network.get = async (address) => {
    const url = new URL(address);
    await wait(20);
    const handle = url.searchParams.get('handle');
    if (handle) return { status: 200, json: { did: `did:plc:${handle.split('.')[0]}` } };
    const did = decodeURIComponent(url.pathname.slice(1));
    return url.host === 'plc.directory' ? { status: 200, json: { id: did, alsoKnownAs: [`at://${did.slice(8)}.example`] } } : null;
  };

  let started = 0; let ended = 0; let peak = 0; let open = 0; let cpu;
  class Socket extends EventEmitter {
    static OPEN = 1;
    constructor() {
      super();
      this.readyState = 1; this.n = open++;
      setImmediate(() => { this.emit('open'); this.pump(this.n ? -300 : 0); });
    }
    ping() {} close() {}
    pause() { this.waits = true; }
    resume() { this.waits = false; this.go?.(); this.go = null; }
    pump(at) {
      if (this.waits) return (this.go = () => this.pump(at));
      if (!started) { started = performance.now(); cpu = process.cpuUsage(); }
      const to = Math.min(at + 200, lines.length);
      for (let i = Math.max(at, 0); i < to; i++) this.emit('message', Buffer.from(lines[i]));
      if (this.n) peak = Math.max(peak, process.memoryUsage().heapUsed);
      if (to < lines.length) setImmediate(() => this.pump(to));
      else if (++ended === 2) finish(performance.now());
      return undefined;
    }
  }
  globalThis.__Socket = Socket;
  registerHooks({
    resolve: (s, c, next) => (s === 'ws' ? { url: 'data:text/javascript,export default globalThis.__Socket', shortCircuit: true } : next(s, c)),
  });

  const finish = async (sent) => {
    do await wait(300); while (performance.now() - last < 2500);
    const used = process.cpuUsage(cpu);
    let wrong = 0;
    for (const [uri, cid] of alive) if (rows.get(uri) !== cid) wrong++;
    for (const uri of rows.keys()) if (!alive.has(uri)) wrong++;
    const secs = (Math.max(last, sent) - started) / 1000;
    const taking = (sent - started) / 1000;
    globalThis.gc?.();
    process.stdout.write(`${process.env.MEASURE}: ${lines.length * 2} events taken in ${taking.toFixed(2)} s, ${Math.round((lines.length * 2) / taking)} a second; the last written at ${secs.toFixed(2)} s; ${((used.user + used.system) / 1e6).toFixed(2)} s of processor; heap ${(peak / 1048576).toFixed(0)} MB at most, ${(process.memoryUsage().heapUsed / 1048576).toFixed(0)} MB after; ${requests} requests (${reads} reads); ${rows.size} rows, ${wrong} wrong\n`, () => process.exit(0));
  };
}
