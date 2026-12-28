// check-accounts.mjs: the consumer over a made-up database, made-up hosts and a
// made-up clock (docs/design/account-deletion.md §11 and §16). Nothing leaves
// this machine. `npm run check`.
import { spawn } from 'node:child_process';
import { EventEmitter } from 'node:events';
import fs, { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = fileURLToPath(import.meta.url);
const DAY = 86_400_000;
const MIN = 60_000;
const C = 'app.ethogram.';
const [ANN, BEN, STRANGER] = ['did:plc:ann', 'did:plc:ben', 'did:plc:stranger'];

const everAsked = new Set(); // every function called, with its arguments

// --- a made-up PostgREST -------------------------------------------------------
function database() {
  const db = {
    tables: new Map(), asked: everAsked, calls: [], reads: [], deleted: [], sweeps: 0, boards: 0, held: new Set(), fail: null, slow: 0, board: false, clock: () => Date.now(), open: 0,
    rows: (name) => {
      if (!db.tables.has(name)) db.tables.set(name, []);
      return db.tables.get(name);
    },
    uris: (name) => db.rows(`trackerapp_${name}_records`).map((r) => r.uri),
    away: (did) => db.rows('trackerapp_away_accounts').find((r) => r.did === did),
  };
  const forget = (did, received = true) => {
    for (const [name, rows] of db.tables) {
      if (name.endsWith('_records')) db.tables.set(name, rows.filter((r) => r.did !== did));
      if (name === 'trackerapp_graph_settings') db.tables.set(name, rows.filter((r) => r.did !== did));
      if (name === 'trackerapp_notifications') db.tables.set(name, rows.filter((r) => !(received && r.recipient_did === did) && r.actor_did !== did));
    }
    return { rows: 0, board: db.board };
  };
  const holds = (did) => db.held.has(did) || [...db.tables].some(([name, rows]) => name.endsWith('_records') && rows.some((r) => r.did === did));
  // sql/028's functions, in few words; check-account-sql.mjs has the real ones.
  const functions = {
    trackerapp_set_away({ p_did, p_said }) {
      const rows = db.rows('trackerapp_away_accounts');
      let row = rows.find((r) => r.did === p_did);
      if (!row) rows.push((row = { did: p_did, said: p_said, since: new Date(db.clock()).toISOString() }));
      else {
        if (![row.said, 'silent'].includes(p_said)) row.since = new Date(db.clock()).toISOString();
        if (p_said !== 'silent') row.said = p_said;
      }
      const hides = row.said !== 'silent' || db.clock() - Date.parse(row.since) > 30 * DAY;
      return { ...(hides ? forget(p_did, false) : {}), said: row.said, since: row.since };
    },
    trackerapp_delete_account({ p_did }) {
      const out = forget(p_did);
      db.held.delete(p_did);
      db.deleted.push(p_did);
      db.tables.set('trackerapp_away_accounts', db.rows('trackerapp_away_accounts').filter((r) => r.did !== p_did));
      return out;
    },
    trackerapp_forget_index: ({ p_did, p_received }) => forget(p_did, p_received),
    trackerapp_next_dids: ({ p_after }) => [...new Set([...db.held, ...[...db.tables].filter(([n]) => n.endsWith('_records')).flatMap(([, rows]) => rows.map((r) => r.did))])].sort().filter((d) => d > p_after).slice(0, 2),
    trackerapp_sweep_sessions: () => { db.sweeps += 1; return null; },
    trackerapp_refresh_leaderboard: () => { db.boards += 1; return null; },
    // sql/032's; the real one is in check-account-sql.mjs too.
    trackerapp_settle_graph({ p_did, p_follows_since, p_blocks_since }) {
      const row = db.rows('trackerapp_graph_settings').find((r) => r.did === p_did);
      if (!row) return null;
      for (const [kind, since] of [['follow', p_follows_since], ['block', p_blocks_since]]) {
        const table = `trackerapp_bsky_${kind}_records`;
        db.tables.set(table, db.rows(table).filter((r) => r.did !== p_did || (row[`${kind}s`] && !(since && r.seen_at < since))));
        row[`${kind}s_read_at`] = row[`${kind}s`] ? since ?? row[`${kind}s_read_at`] ?? null : null;
      }
      return 0;
    },
  };
  const json = (body, status = 200) => new Response(status === 204 ? null : JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
  db.fetch = async (url, init) => {
    const name = url.pathname.split('/').pop();
    const method = init.method || 'GET';
    db.open += 1;
    try {
      if (db.slow) await new Promise((r) => setTimeout(r, db.slow));
      else await null;
      const refused = db.fail?.({ name, method, body: init.body, url: String(url) });
      if (refused === 'dead') throw new TypeError('fetch failed');
      if (refused) return json(refused.error, refused.status);
      if (url.pathname.includes('/rpc/')) {
        const args = JSON.parse(init.body || '{}');
        db.asked.add(`${name}(${Object.keys(args)})`);
        db.calls.push([name.replace('trackerapp_', ''), args.p_did, args.p_said].filter(Boolean).join(' '));
        return json(functions[name](args));
      }
      if (method === 'POST') {
        const key = url.searchParams.get('on_conflict');
        for (const row of JSON.parse(init.body)) {
          const old = db.rows(name).find((r) => r[key] === row[key]);
          const rows = db.rows(name).filter((r) => r !== old);
          rows.push({ ...old, ...row }); // the columns it wasn't given stay
          db.tables.set(name, rows);
        }
        db.calls.push(`write ${name} ${JSON.parse(init.body).length}`);
        return new Response(null, { status: 201 });
      }
      const [column, how] = [...url.searchParams].find(([k]) => !['select', 'order', 'limit'].includes(k)) ?? [];
      if (method === 'PATCH') {
        db.calls.push(`change ${name}`);
        for (const row of db.rows(name)) if (row[column] === how.slice(3)) Object.assign(row, JSON.parse(init.body));
        return json(null, 204);
      }
      if (method === 'DELETE') {
        const wanted = how.startsWith('eq.') ? [how.slice(3)] : how.slice(4, -1).split(',').map((v) => v.replace(/^"|"$/g, ''));
        db.calls.push(`delete ${name} ${wanted.length}`);
        db.tables.set(name, db.rows(name).filter((r) => !wanted.includes(r[column])));
        return json(null, 204);
      }
      db.reads.push(name);
      if (name === 'trackerapp_account_dids') return json(how.slice(4, -1).split(',').filter(holds).slice(0, 1).map((did) => ({ did })));
      if (how?.startsWith('eq.')) return json(db.rows(name).filter((r) => r[column] === how.slice(3)));
      // Two rows are a page here, as PostgREST gives 1,000 whatever is asked for.
      const counted = url.searchParams.has('or') ? (r) => r.follows || r.blocks || r.follows_read_at || r.blocks_read_at : () => true;
      return json(db.rows(name).filter((r) => (!how || r.did > how.slice(3)) && counted(r)).sort((a, b) => (a.did < b.did ? -1 : 1)).slice(0, 2));
    } finally {
      db.open -= 1;
    }
  };
  return db;
}

if (process.env.CHECK_INDEX) await asIndex();
else await main();

// --- src/index.js itself, in a process of its own ---------------------------------
async function asIndex() {
  const { registerHooks } = await import('node:module');
  const db = database();
  db.rows('trackerapp_away_accounts').push({ did: BEN, said: 'paused', since: new Date().toISOString() });
  for (const n of [1, 2, 3, 4, 5]) db.rows('trackerapp_progress_records').push({ did: `did:plc:held${n}`, uri: `at://did:plc:held${n}/${C}progress/self` });
  db.slow = 20;
  const urls = [];
  const stops = [];
  let early = null;
  globalThis.fetch = async (input, init = {}) => {
    const url = new URL(String(input?.url ?? input));
    return db.fetch(url, init);
  };
  class Socket extends EventEmitter {
    static OPEN = 1;
    constructor(url) {
      super();
      urls.push([url, db.reads.length]);
      setTimeout(() => {
        this.emit('open');
        const at = (did, n) => ({ did, time_us: 1000 + n, kind: 'commit', commit: { rev: `r${n}`, operation: 'create', collection: `${C}entry`, rkey: `${n}`, cid: `c${n}`, record: { createdAt: '2026-12-26T00:00:00Z' } } });
        for (const event of [at(ANN, 1), at(BEN, 2), at(ANN, 3)]) this.emit('message', Buffer.from(JSON.stringify(event)));
        this.emit('message', Buffer.from('not json'));
        if (urls.length === 2) setTimeout(() => { early = readFileSync('tracker-cursor.txt', 'utf8'); process.emit('SIGTERM'); }, 100); // their handles take 400
      }, 5);
    }
    ping() {} close() {}
    pause() { stops.push('pause'); }
    resume() { stops.push('resume'); }
  }
  globalThis.__Socket = Socket;
  registerHooks({ resolve: (s, c, next) => (s === 'ws' ? { url: 'data:text/javascript,export default globalThis.__Socket', shortCircuit: true } : next(s, c)) });
  const exit = process.exit;
  process.exit = (code) => {
    process.stdout.write(`${JSON.stringify({ code, early, urls, stops, uris: db.uris('entry'), told: db.rows('trackerapp_notifications').length })}\n`, () => exit(code));
  };
  const { network } = await import(process.env.CHECK_INDEX);
  network.get = async (address) => {
    const url = new URL(address);
    const did = decodeURIComponent(url.pathname.slice(1));
    if (url.host === 'plc.directory') return { status: 200, json: { id: did, alsoKnownAs: [`at://${did.slice(8)}.example`], service: [{ id: '#atproto_pds', serviceEndpoint: 'https://pds.example' }] } };
    if (url.searchParams.has('handle')) {
      await new Promise((r) => setTimeout(r, 400));
      return { status: 200, json: { did: `did:plc:${url.searchParams.get('handle').split('.')[0]}` } };
    }
    const kind = url.searchParams.get('collection').replace(C, '');
    const value = { entry: {}, like: { subject: `at://${BEN}/${C}entry/1`, subjectDid: BEN } }[kind];
    return { status: 200, json: { records: value ? [{ uri: 'at://x/y/9', cid: 'c', value }] : [] } };
  };
}

// --- the checks --------------------------------------------------------------------
async function main() {
  const scratch = mkdtempSync(join(tmpdir(), 'tracker-check-'));
  Object.assign(process.env, { SUPABASE_URL: 'http://db.invalid', SUPABASE_KEY: 'k', LOG_LEVEL: 'none', DRY_RUN: 'false', CURSOR_FILE: join(scratch, 'cursor.txt') });
  const src = pathToFileURL(join(here, '..', '..', 'src')).href;
  const { config } = await import(`${src}/config.js`);
  const { logger } = await import(`${src}/logger.js`);
  const { network, askHost, isPublicAddress, publicLookup, publicGet, resolvePds } = await import(`${src}/hosts.js`);
  const writer = await import(`${src}/db.js`);
  const order = await import(`${src}/order.js`);
  const { createAccounts, limiter } = await import(`${src}/accounts.js`);
  const { createRouter } = await import(`${src}/router.js`);
  const { ingest, readRepo } = await import(`${src}/ingest.js`);
  const { resolveHandle, isTracked } = await import(`${src}/resolver.js`);
  const { recordCursor, saveCursor } = await import(`${src}/cursor.js`);
  const { createPressure } = await import(`${src}/pressure.js`);
  const { createGraph } = await import(`${src}/graph.js`);
  const { connectAccounts } = await import(`${src}/jetstream.js`);
  const { ALL_TABLES, WANTED_COLLECTIONS } = await import(`${src}/collections.js`);
  Object.assign(config, { writeRetryMs: [1, 1], writeAwayMs: 3 });
  const said = [];
  for (const level of ['warn', 'error', 'info']) logger[level] = (msg) => said.push(`${level}: ${msg}`);

  let passed = 0;
  let failed = 0;
  let about = '';
  const ok = (truth, words) => {
    if (truth) passed += 1;
    else {
      failed += 1;
      console.log(`✗ ${about}: ${words}`);
    }
  };
  const same = (got, want, words) => ok(JSON.stringify(got) === JSON.stringify(want), `${words}: ${JSON.stringify(got)}, not ${JSON.stringify(want)}`);

  // Each group has a world of its own; the modules are one, so the DIDs differ.
  let worlds = 0;
  let db;
  let handleGate = null;
  globalThis.fetch = async (input, init = {}) => {
    const url = new URL(String(input?.url ?? input));
    if (url.host !== 'db.invalid') throw new TypeError(`only the database is asked this way, not ${url.host}`);
    return db.fetch(url, init);
  };
  const tick = () => new Promise((r) => setImmediate(r));
  /** Until nothing is under way. */
  async function quiet() {
    for (let still = 0; still < 6; ) {
      await tick();
      still = db.open || net.open ? 0 : still + 1;
    }
  }

  let net;
  const hostOf = { active: { status: 200, json: { active: true } }, paused: { status: 200, json: { active: false, status: 'deactivated' } }, gone: { status: 400, json: { error: 'RepoNotFound', message: 'Could not find repo' } }, nothing: null };
  function world() {
    worlds += 1;
    const w = { ann: `${ANN}${worlds}`, ben: `${BEN}${worlds}`, stranger: `${STRANGER}${worlds}`, now: Date.parse('2026-12-26T00:00:00Z'), timers: [], events: 0 };
    db = database();
    db.clock = () => w.now;
    w.db = db;
    // The hosts: did -> what each question gets.
    net = { open: 0, asked: [], docs: new Map(), says: new Map(), repos: new Map(), pages: 0, gate: null, names: new Map(), holders: new Map() };
    w.net = net;
    network.get = async (address, opts) => {
      const url = new URL(address);
      const kind = url.host === 'plc.directory' ? 'doc' : url.pathname.split('.').pop();
      if (kind === 'resolveHandle') {
        const handle = url.searchParams.get('handle');
        net.asked.push(`${kind} ${handle}`);
        if (handleGate) await handleGate;
        if (net.holders.has(handle)) return net.holders.get(handle);
        return { status: 200, json: { did: `did:plc:${handle.split('.')[0]}` } };
      }
      const did = kind === 'doc' ? decodeURIComponent(url.pathname.slice(1)) : url.searchParams.get('did') ?? url.searchParams.get('repo') ?? `did:web:${url.host}`;
      net.asked.push(`${kind} ${did}`);
      net.open += 1;
      try {
        await null;
        if (kind === 'doc' || kind === 'json') {
          if (net.docs.has(did)) return net.docs.get(did);
          return { status: 200, json: { id: did, alsoKnownAs: net.names.get(did) ?? [`at://${did.split(':')[2]}.example`], service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: 'https://pds.example/' }] } };
        }
        if (kind === 'getRepoStatus') {
          const answer = net.says.get(did) ?? hostOf.nothing;
          return typeof answer === 'function' ? answer() : answer && { ...answer, json: answer.json?.active === undefined ? answer.json : { did, ...answer.json } };
        }
        const repo = net.repos.get(did) ?? {};
        if (kind === 'describeRepo') return repo.describe ?? (net.says.get(did) === hostOf.active ? { status: 200, json: { did, collections: Object.keys(repo) } } : { status: 400, json: { error: 'RepoDeactivated' } });
        net.pages += 1;
        if (net.gate) await net.gate;
        let records = repo[url.searchParams.get('collection')] ?? [];
        if (typeof records === 'function') return records(url.searchParams.get('cursor'), opts);
        records = [...records].sort((a, b) => (a[0] < b[0] ? 1 : -1)); // the newest first, unless it's asked otherwise
        if (url.searchParams.get('reverse') === 'true') records.reverse();
        return { status: 200, json: { records: records.map(([rkey, value, cid = `c-${rkey}`]) => ({ uri: `at://${did}/x/${rkey}`, cid, value })) } };
      } finally {
        net.open -= 1;
      }
    };
    const after = (ms, task) => {
      const timer = { at: w.now + ms, task };
      w.timers.push(timer);
      return () => { w.timers = w.timers.filter((t) => t !== timer); };
    };
    w.place = join(scratch, `looks${worlds}.json`);
    w.start = () => {
      w.accounts = createAccounts({ now: () => w.now, after, looksPath: w.place });
      w.route = createRouter({ accounts: w.accounts });
    };
    w.start();
    /** Time goes on, and what was due in it happens. */
    w.pass = async (ms) => {
      const until = w.now + ms;
      await quiet();
      for (;;) {
        const due = w.timers.filter((t) => t.at <= until).sort((a, b) => a.at - b.at)[0];
        if (!due) break;
        w.timers = w.timers.filter((t) => t !== due);
        w.now = Math.max(due.at, w.now);
        due.task();
        await quiet();
      }
      w.now = until;
      await quiet();
    };
    w.commit = (did, operation, kind, rkey, rev, record = {}, at = 0) => w.route({ did, time_us: at * 1000 + 1, kind: 'commit', commit: { rev, operation, collection: C + kind, rkey, ...(operation === 'delete' ? {} : { cid: `c-${rev}`, record: { createdAt: '2026-12-26T00:00:00Z', ...record } }) } });
    w.notice = (did, active, status, time = `t${(w.events += 1)}`, at = 0) => w.route({ did, time_us: at * 1000 + 1, kind: 'account', account: { did, active, ...(status ? { status } : {}), seq: 1, time } });
    w.write = async () => { await quiet(); await writer.flush(); await quiet(); };
    /** An account with one entry in the index and a purchase on our server. */
    w.has = async (did) => {
      db.held.add(did);
      if (!net.says.has(did)) {
        net.says.set(did, hostOf.active);
        net.repos.set(did, { [`${C}entry`]: [['1', {}]] });
      }
      w.commit(did, 'create', 'entry', '1', 'r1');
      await w.write();
      db.calls.length = db.reads.length = net.asked.length = 0;
    };
    return w;
  }
  const uri = (did, kind, rkey) => `at://${did}/${C}${kind}/${rkey}`;
  const group = async (name, run) => {
    about = name;
    handleGate = null;
    try {
      await run();
    } catch (err) {
      ok(false, `threw ${err.stack}`);
    }
    db.fail = null;
    db.slow = 0;
    await quiet();
  };

  await group('events in order', async () => {
    let w = world();
    let let_go;
    handleGate = new Promise((r) => (let_go = r));
    w.commit(w.ann, 'create', 'entry', 'a', 'r1');
    w.commit(w.ann, 'delete', 'entry', 'a', 'r2');
    w.commit(w.ann, 'create', 'entry', 'b', 'r3');
    await quiet();
    ok(order.isBusy(w.ann), 'the account waits for its handle');
    const done = w.commit(w.ben, 'delete', 'entry', 'x', 'r1');
    ok(done === undefined && !order.isBusy(w.ben), 'nobody else waits');
    let_go();
    handleGate = null;
    await w.write();
    same(db.uris('entry'), [uri(w.ann, 'entry', 'b')], 'a create still waiting when its delete comes is not there');
    ok(!order.isBusy(w.ann), 'nothing is left behind');

    // The second host is behind: the same events again.
    w.commit(w.ann, 'create', 'entry', 'a', 'r1');
    w.commit(w.ann, 'delete', 'entry', 'a', 'r2');
    db.calls.length = 0;
    w.commit(w.ann, 'create', 'entry', 'b', 'r3');
    await w.write();
    same(db.uris('entry'), [uri(w.ann, 'entry', 'b')], 'the second host’s late create does not bring it back');
    same(db.calls, [], 'a repeat writes nothing');
    w.commit(w.ann, 'create', 'entry', 'a', 'r4');
    w.commit(w.ann, 'update', 'entry', 'b', 'r5', { note: 'new' });
    await w.write();
    w.commit(w.ann, 'update', 'entry', 'b', 'r3', { note: 'old' });
    await w.write();
    same(db.uris('entry').sort(), [uri(w.ann, 'entry', 'a'), uri(w.ann, 'entry', 'b')], 'made again later, it is there');
    same(db.rows('trackerapp_entry_records').find((r) => r.uri.endsWith('/b')).note, 'new', 'an older edit does not win');

    // In one batch.
    w = world();
    await w.has(w.ann);
    w.commit(w.ann, 'delete', 'entry', '1', 'r2');
    w.commit(w.ann, 'create', 'entry', '1', 'r3', { note: 'again' });
    w.commit(w.ann, 'create', 'progress', 'self', 'r4');
    w.commit(w.ann, 'delete', 'progress', 'self', 'r5');
    w.commit(w.ann, 'create', 'progress', 'self', 'r6', { claimedLevel: 3 });
    w.commit(w.ann, 'create', 'referral', 'self', 'r7');
    w.commit(w.ann, 'delete', 'referral', 'self', 'r8');
    await w.write();
    same(db.rows('trackerapp_entry_records').map((r) => r.note), ['again'], 'deleted and made again in one batch');
    same(db.rows('trackerapp_progress_records').map((r) => r.claimed_level), [3], 'the same for a row kept by account');
    same(db.uris('referral'), [], 'made and deleted in one batch');
    ok(order.isNewer('x', undefined) && order.isNewer('x', undefined), 'an event with no revision is always taken');

    const most = config.revCacheMax;
    config.revCacheMax = 8;
    for (let i = 0; i < 3; i++) order.isNewer(`fill${i}`, 'r9');
    order.isNewer('kept', 'r9');
    for (let i = 0; i < 3; i++) order.isNewer(`more${i}`, 'r9');
    ok(!order.isNewer('kept', 'r8'), 'the last records are remembered');
    for (let i = 0; i < 8; i++) order.isNewer(`later${i}`, 'r9');
    ok(order.isNewer('kept', 'r8'), 'the oldest are let go');
    config.revCacheMax = most;

    await order.inOrder('did:x', async () => { throw new Error('x'); }).catch(() => {});
    let ran = 0;
    const first = order.inOrder('did:x', () => new Promise((_, no) => setTimeout(no, 5, new Error('x'))));
    const second = order.inOrder('did:x', () => { ran += 1; });
    await Promise.allSettled([first, second]);
    ok(ran === 1, 'one that fails does not stop the next');
    const turns = [];
    const turn = (n, ms) => order.inOrder('did:y', async () => { turns.push(n); await new Promise((r) => setTimeout(r, ms)); turns.push(-n); });
    const one = turn(1, 5);
    const two = turn(2, 15);
    await one;
    await tick();
    await Promise.all([two, turn(3, 1)]);
    same(turns, [1, -1, 2, -2, 3, -3], 'nor does the end of one let a third in beside the second');
    order.inOrder('did:slow', () => new Promise((r) => setTimeout(r, 60)));
    same(await order.settled(5), 1, 'closing waits no longer than it may');
    same(await order.settled(2000), 0, 'and until all is done when it can');
  });

  await group('handles', async () => {
    const no = { status: 200, json: { did: 'did:plc:theowner' } }; // somebody else's
    const none = { status: 400, json: { error: 'HandleNotFound', message: 'Unable to resolve handle' } };
    const says = (w, did, handle) => w.route({ did, kind: 'identity', identity: { did, ...(handle ? { handle } : {}) } });
    const shown = (did) => [...new Set([...db.tables].filter(([n]) => n.endsWith('_records')).flatMap(([, rows]) => rows).filter((r) => r.did === did).map((r) => r.handle))].join(' ');
    const told = (did) => db.rows('trackerapp_notifications').filter((r) => r.actor_did === did).map((r) => r.actor_handle);
    const looks = (did) => net.asked.filter((q) => q === `doc ${did}`).length;
    const { retryMs } = config.accounts;
    config.handleGapMs = 0;
    config.accounts.retryMs = [];
    // A look still to come waits until it is let go here.
    const plain = [globalThis.setTimeout, globalThis.clearTimeout];
    const later = new Map();
    globalThis.setTimeout = (run, ms, ...rest) => {
      if (ms < 50_000) return plain[0](run, ms, ...rest);
      const timer = {};
      later.set(timer, run);
      return timer;
    };
    globalThis.clearTimeout = (timer) => later.delete(timer) || plain[1](timer);
    const goOn = async (w) => {
      const runs = [...later.values()];
      later.clear();
      for (const run of runs) run();
      await w.write();
      return runs.length;
    };

    for (const [what, doc, holder, want] of [
      ['its own', ['at://own.example'], 'own', 'own.example'],
      ['in capitals, after what is no handle', ['https://a.example', 7, 'at://x', 'at://a_b.example', 'at://Own.Example', 'at://bsky.app'], 'own', 'own.example'],
      ['after one too long to be any', [`at://${'abcdefghi.'.repeat(25)}example`, 'at://own.example'], null, 'own.example'],
      ['somebody else’s', ['at://bsky.app'], no, 'unknown'],
      ['somebody else’s, and its own second', ['at://bsky.app', 'at://own.example'], no, 'unknown'],
      ['nobody’s', ['at://bsky.app'], none, 'unknown'],
      ['no answer', ['at://bsky.app'], null, 'unknown'],
      ['none at all', undefined, null, 'unknown'],
    ]) {
      const w = world();
      net.docs.set(w.ann, { status: 200, json: { id: w.ann, alsoKnownAs: doc } });
      net.holders.set('bsky.app', holder).set('own.example', { status: 200, json: { did: w.ann } });
      w.commit(w.ann, 'create', 'follow', '1', 'r1', { subject: w.ben });
      await w.write();
      same([shown(w.ann), told(w.ann)], [want, [want]], `a document that names ${what}`);
    }

    let w = world();
    await w.has(w.ann);
    const own = `ann${worlds}.example`;
    w.commit(w.ann, 'create', 'follow', '1', 'r2', { subject: w.ben });
    await w.write();
    ok(says(w, w.stranger, 'x.example') === undefined && !isTracked(w.stranger), 'a stranger’s event is nothing');
    net.asked.length = 0;
    says(w, w.ann, own);
    await w.write();
    same(net.asked, [], 'nor one with the handle it has');

    // The event's word alone, and the document's.
    says(w, w.ann, 'bsky.app');
    await w.write();
    same([shown(w.ann), looks(w.ann)], [own, 1], 'what an event says is looked up');
    net.names.set(w.ann, ['at://bsky.app']);
    net.holders.set('bsky.app', null);
    says(w, w.ann, 'bsky.app');
    await w.write();
    same([shown(w.ann), told(w.ann)], [own, [own]], 'no answer is no yes: the last one confirmed stays');
    w.commit(w.ann, 'create', 'entry', '2', 'r3');
    await w.write();
    same(shown(w.ann), own, 'on new rows too');
    net.holders.set('bsky.app', no);
    says(w, w.ann, 'bsky.app');
    await w.write();
    same([shown(w.ann), told(w.ann)], ['unknown', ['unknown']], 'one that leads to somebody else is never theirs, and the last one no longer is');
    net.names.set(w.ann, ['at://new.example']);
    net.holders.set('new.example', { status: 200, json: { did: w.ann } });
    says(w, w.ann);
    await w.write();
    same([shown(w.ann), told(w.ann)], ['new.example', ['new.example']], 'a true change reaches every row and notification, without the event naming it');

    // Beside everything else.
    let open;
    handleGate = new Promise((r) => (open = r));
    net.names.set(w.ann, ['at://newer.example']);
    net.holders.set('newer.example', { status: 200, json: { did: w.ann } });
    const waits = says(w, w.ann, 'newer.example');
    for (let i = 0; i < 20; i++) await tick();
    ok(waits === undefined && !order.isBusy(w.ann), 'a look holds up neither the account nor the cursor');
    w.commit(w.ann, 'create', 'entry', '3', 'r4');
    await writer.flush();
    ok(db.uris('entry').includes(uri(w.ann, 'entry', '3')), 'rows are written meanwhile');
    w.commit(w.ann, 'create', 'entry', '4', 'r5'); // in the writer still
    open();
    handleGate = null;
    await w.write();
    same(shown(w.ann), 'newer.example', 'and put right after it, one that was waiting too');

    // However often it is said.
    net.asked.length = 0;
    says(w, w.ann, 'n.example');
    config.handleGapMs = 60_000;
    for (let i = 0; i < 500; i++) says(w, w.ann, `n${i}.example`);
    net.names.set(w.ann, ['at://last.example']);
    net.holders.set('last.example', { status: 200, json: { did: w.ann } });
    says(w, w.ann, 'last.example');
    await w.write();
    same([looks(w.ann), later.size], [1, 1], 'of many changes at once one more look is to come');
    await goOn(w);
    same([looks(w.ann), shown(w.ann)], [2, 'last.example'], 'and it has the newest');
    says(w, w.ann, 'm.example');
    await w.write();
    same([looks(w.ann), later.size], [2, 1], 'a minute after the last at the earliest');
    later.clear();
    const { handleMaxCache } = config;
    config.handleMaxCache = 1;
    says(w, w.ben, 'm.example'); // not tracked: nothing
    w.commit(w.ben, 'create', 'entry', '1', 'r6');
    await w.write();
    says(w, w.ben, 'm.example');
    same(later.size, 0, 'and no more of them are kept than accounts');
    config.handleMaxCache = handleMaxCache;
    config.handleGapMs = 0;

    // Asked again.
    w = world();
    config.accounts.retryMs = [60_000, 120_000, 240_000];
    net.docs.set(w.ann, null);
    w.commit(w.ann, 'create', 'entry', '1', 'r1');
    await w.write();
    same(shown(w.ann), 'unknown', 'a directory that is down');
    net.docs.delete(w.ann);
    await goOn(w);
    same([shown(w.ann), looks(w.ann)], [`ann${worlds}.example`, 2], 'is asked again, and the rows put right');
    net.names.set(w.ben, []);
    w.commit(w.ben, 'create', 'entry', '1', 'r1');
    await w.write();
    let more = 0;
    while (await goOn(w)) more += 1;
    same([shown(w.ben), looks(w.ben), more], ['unknown', 4, 3], 'so often and no more');

    // An event ahead of the directory.
    const was = shown(w.ann);
    net.holders.set('moved.example', { status: 200, json: { did: w.ann } });
    net.asked.length = 0;
    says(w, w.ann, 'Moved.example');
    await w.write();
    same([shown(w.ann), looks(w.ann), later.size], [was, 1, 1], 'a new handle the document hasn’t got yet: the old one stays, and it is asked again');
    net.names.set(w.ann, ['at://moved.example']);
    await goOn(w);
    same([shown(w.ann), looks(w.ann), later.size], ['moved.example', 2, 0], 'and changed once it has');
    for (let i = 0; i < 2; i++) {
      says(w, w.ann, 'never.example');
      await w.write();
    }
    same([looks(w.ann), later.size], [4, 1], 'an event is looked into at once, whatever was still to come');
    for (more = 0; await goOn(w); ) more += 1;
    same([shown(w.ann), looks(w.ann), more], ['moved.example', 7, 3], 'a handle that never comes is asked for so often and no more');
    [globalThis.setTimeout, globalThis.clearTimeout] = plain;
    config.accounts.retryMs = retryMs;
    config.handleGapMs = 60_000;
  });

  await group('a notification goes with the record it is of', async () => {
    const w = world();
    const theirs = () => db.rows('trackerapp_notifications').map((r) => `${r.type} ${r.recipient_did === w.ben}`);
    const like = { subject: uri(w.ben, 'entry', '1'), subjectDid: w.ben };
    w.commit(w.ann, 'create', 'like', 'l', 'r1', like);
    w.commit(w.ann, 'create', 'comment', 'c', 'r2', { subject: like.subject, subjectDid: w.ben, text: 'well done' });
    w.commit(w.ann, 'create', 'challengeParticipant', 'p', 'r3', { challenge: uri(w.ben, 'challenge', '1') });
    w.commit(w.ann, 'create', 'challenge', 'h', 'r4', { allowlist: [w.ben, w.stranger, w.ann] });
    await w.write();
    same(db.rows('trackerapp_notifications').length, 5, 'one each, none to oneself');
    w.commit(w.ann, 'delete', 'comment', 'c', 'r5');
    w.commit(w.ann, 'delete', 'challengeParticipant', 'p', 'r6');
    w.commit(w.ann, 'delete', 'challenge', 'h', 'r7');
    await w.write();
    same(theirs(), ['like true'], 'they go with the comment, the joining and the challenge');
    w.commit(w.ann, 'delete', 'like', 'l', 'r8');
    w.commit(w.ann, 'create', 'like', 'l', 'r9', like);
    w.commit(w.ann, 'create', 'challengeParticipant', 'p', 'r10', { challenge: uri(w.ben, 'challenge', '1') });
    w.commit(w.ann, 'delete', 'challengeParticipant', 'p', 'r11');
    w.commit(w.ann, 'create', 'challengeParticipant', 'q', 'r12', { challenge: uri(w.ben, 'challenge', '1') });
    w.commit(w.ann, 'delete', 'challengeParticipant', 'q', 'r13');
    w.commit(w.ann, 'create', 'challengeParticipant', 'q', 'r14', { challenge: uri(w.ben, 'challenge', '1') });
    await w.write();
    same(theirs().sort(), ['challenge_join true', 'like true'], 'undone and done again in one batch: there; done and undone: not');
  });

  await group('the writer', async () => {
    const w = world();
    db.slow = 15;
    w.commit(w.ann, 'create', 'entry', '1', 'r1');
    await order.settled(1000);
    const first = writer.flush();
    await tick();
    w.commit(w.ann, 'create', 'entry', '2', 'r2');
    const second = writer.flush();
    await first;
    same(db.uris('entry').length, 1, 'a flush resolves when what was queued before it is sent');
    await second;
    same(db.uris('entry').length, 2, 'also when another was under way');
    db.slow = 0;

    let times = 0;
    db.fail = ({ method }) => (method !== 'GET' && (times += 1) < 3 ? { status: 503, error: { message: 'away' } } : null);
    w.commit(w.ann, 'create', 'entry', '3', 'r3');
    await writer.flush();
    same([db.uris('entry').length, times], [3, 3], 'a database that is away for a moment is asked again');
    times = 0;
    db.fail = ({ method }) => (method === 'DELETE' && (times += 1) < 2 ? 'dead' : null);
    w.commit(w.ann, 'delete', 'entry', '3', 'r4');
    await writer.flush();
    same([db.uris('entry').length, times], [2, 2], 'a delete too, and when nothing answers');
    for (const [k, what, answer] of [[1, 'nothing answers', 'dead'], [2, 'only what stands before it does', { status: 503, error: { code: 'PGRST001', message: 'no connection' } }], [3, 'it doesn’t take the key', { status: 401, error: { message: 'Invalid API key' } }]]) {
      w.commit(w.ann, 'create', 'entry', 'late', `r4${k}`);
      await writer.flush();
      db.fail = () => answer;
      const n = db.uris('entry').length;
      w.commit(w.ann, 'delete', 'entry', 'late', `r4${k}x`);
      let done = false;
      const waiting = writer.flush().then(() => { done = true; });
      await new Promise((r) => setTimeout(r, 60));
      const before = done;
      db.fail = null;
      await waiting;
      same([before, db.uris('entry').length], [false, n - 1], `while ${what}, a delete waits, however long, and is done then`);
    }
    db.fail = ({ name, method }) => (method === 'POST' && name.includes('entry') ? { status: 503, error: { message: 'too much' } } : null);
    writer.resetStats();
    w.commit(w.ann, 'create', 'entry', 'much', 'r44');
    w.commit(w.ann, 'create', 'number', '1', 'r45');
    await writer.flush();
    same([writer.getStats().errors, db.uris('tracker').length], [1, 1], 'a write that alone gets no answer does not hold up the rest');
    times = 0;
    db.fail = ({ method }) => (method === 'DELETE' ? { status: 400, error: { message: 'no', code: 'PGRST100', n: (times += 1) } } : null);
    writer.resetStats();
    w.commit(w.ann, 'delete', 'entry', '2', 'r5');
    await writer.flush();
    same([times, writer.getStats().errors], [1, 1], 'one that is refused is not');

    db.fail = ({ method, body }) => (method === 'POST' && JSON.parse(body).some((r) => r.created_at === 'soon') ? { status: 400, error: { code: '22007', message: 'invalid input syntax for type timestamp' } } : null);
    writer.resetStats();
    for (let i = 0; i < 9; i++) w.commit(i === 4 ? w.ben : w.ann, 'create', 'entry', `n${i}`, `r2${i}`, i === 4 ? { createdAt: 'soon' } : {});
    await w.write();
    same([db.uris('entry').filter((u) => u.includes('/n')).length, writer.getStats().errors], [8, 1], 'one bad record does not cost the others of its batch');
    db.fail = ({ method, body }) => {
      const bad = method === 'POST' && JSON.parse(body).find((r) => r.created_at === 'does not exist');
      return bad ? { status: 400, error: { code: '22007', message: `invalid input syntax for type timestamp with time zone: "${bad.created_at}"` } } : null;
    };
    for (let i = 0; i < 4; i++) w.commit(i === 1 ? w.ben : w.ann, 'create', 'entry', `gone${i}`, `r2a${i}`, i === 1 ? { createdAt: 'does not exist' } : {});
    await w.write();
    w.commit(w.ann, 'create', 'entry', 'gone9', 'r2a9');
    await w.write();
    same(db.uris('entry').filter((u) => u.includes('/gone')).length, 4, 'and one that says so is not a table that doesn’t exist');
    // Postgres' index takes 2,700 bytes of an address; PostgREST may call that 413 or 500.
    times = 0;
    db.fail = ({ method, body }) => (method === 'POST' && (times += 1) && JSON.parse(body).some((r) => r.tracker_uri?.length > 2700) ? { status: 500, error: { code: '54000', message: 'index row size 8016 exceeds btree version 4 maximum 2704' } } : null);
    writer.resetStats();
    for (let i = 0; i < 8; i++) w.commit(i === 4 ? w.ben : w.ann, 'create', 'entry', `long${i}`, `r2b${i}`, i === 4 ? { tracker: 'x'.repeat(8000) } : {});
    await w.write();
    same([db.uris('entry').filter((u) => u.includes('/long')).length, writer.getStats().errors, times], [7, 1, 7], 'nor one with an address no index takes, and nothing is waited for');
    db.fail = null;
    writer.resetStats();
    for (let i = 0; i < 4; i++) w.commit(i === 2 ? w.ben : w.ann, 'create', 'entry', `deep${i}`, `r2c${i}`, i === 2 ? { more: JSON.parse('['.repeat(20_000) + ']'.repeat(20_000)) } : {});
    await w.write();
    same([db.uris('entry').filter((u) => u.includes('/deep')).length, writer.getStats().errors], [3, 1], 'nor one nested too deep to be sent');
    db.fail = ({ method, url }) => (method === 'DELETE' && url.length > 4000 ? { status: 414, error: { message: 'URI Too Long' } } : null);
    for (let i = 0; i < 9; i++) w.commit(w.ben, 'delete', 'entry', `${'x'.repeat(500)}${i}`, `r2d${i}`);
    w.commit(w.ann, 'delete', 'entry', 'n1', 'r2e');
    await w.write();
    ok(!db.uris('entry').some((u) => u.endsWith('/n1')), 'long names of someone else’s do not cost a delete');
    times = 0;
    db.fail = ({ method }) => (method === 'POST' && (times += 1) ? { status: 400, error: { code: 'PGRST204', message: 'Could not find the column' } } : null);
    for (let i = 0; i < 9; i++) w.commit(w.ann, 'create', 'entry', `m${i}`, `r3${i}`);
    await writer.flush();
    same(times, 1, 'a column that is missing is not asked for row by row');
    db.fail = null;

    const most = config.batchMaxRows;
    config.batchMaxRows = 5;
    db.calls.length = 0;
    for (let i = 0; i < 5; i++) w.commit(w.ann, 'create', 'entry', `k${i}`, `r4${i}`);
    await quiet();
    same(db.calls, ['write trackerapp_entry_records 5'], 'a full batch goes by itself');
    config.batchMaxRows = most;
    config.dryRun = true;
    db.calls.length = 0;
    w.commit(w.ann, 'create', 'entry', 'dry', 'r50');
    w.commit(w.ann, 'delete', 'entry', 'k1', 'r51');
    await writer.flush();
    same(db.calls, [], 'a dry run writes nothing');
    config.dryRun = false;
  });

  await group('more than it can hold', async () => {
    const did = [];
    let written;
    const stream = { pause: () => did.push('pause'), resume: () => did.push('resume') };
    const hold = createPressure({ stream, flush: () => new Promise((r) => (did.push('write'), written = r)) });
    const of = (n, text = 'x') => Buffer.from(text.repeat(n));
    config.holdMax = 1000;
    hold(of(490));
    same(did, [], 'a little is nothing');
    let handle;
    order.inOrder(STRANGER, () => new Promise((r) => (handle = r)));
    const emptied = hold(of(20));
    await tick();
    same(did, ['pause'], 'then the sockets wait, first for what waits for a handle');
    handle();
    await quiet();
    hold(of(20)); // was on its way
    same(did, ['pause', 'write'], 'then for the database');
    written();
    await emptied;
    same(did, ['pause', 'write', 'resume'], 'and go on once it has it all');
    hold(of(400));
    same(did.length, 3, 'from nothing again');
    did.length = 0;
    createPressure({ stream, flush: async () => {} })(of(10, '{},'));
    same(did, ['pause'], 'many values in little text weigh as much as they take');
    config.holdMax = 16_000_000;
  });

  await group('a stranger’s notice', async () => {
    const w = world();
    ok(w.notice(w.stranger, true) === undefined, 'active: nothing at all');
    await quiet();
    same([db.reads, net.asked], [[], []], 'not even a question');
    w.notice(w.stranger, false, 'deleted', 'T1');
    await w.pass(0);
    same([db.reads, net.asked], [['trackerapp_account_dids'], []], 'not active: one read');
    db.calls.length = 0;
    w.notice(w.stranger, false, 'deleted', 'T1');
    await w.pass(3 * 60 * MIN);
    same([db.reads.length, net.asked, db.calls], [1, [], []], 'and the other host’s copy of it none');
    // A wave of them, and two of ours in it.
    const wave = Array.from({ length: 301 }, (_, i) => `${w.stranger}n${String(i).padStart(3, '0')}`);
    for (const did of [wave[7], wave[290]]) { db.held.add(did); net.says.set(did, hostOf.paused); }
    db.reads.length = 0;
    for (const did of wave) w.notice(did, false, 'takendown');
    await w.pass(0);
    ok(db.reads.length < 40, `many at once are asked about together: ${db.reads.length} reads`);
    same(db.rows('trackerapp_away_accounts').map((r) => r.did).sort(), [wave[7], wave[290]], 'and ours among them are found');
    ok(w.route({ did: w.stranger, kind: 'account', account: {} }) === undefined && w.route({ did: w.stranger, kind: 'account' }) === undefined, 'one that says nothing is nothing');
    db.fail = ({ name }) => (name === 'trackerapp_account_dids' ? { status: 404, error: { code: 'PGRST205', message: "Could not find the table 'trackerapp.trackerapp_account_dids' in the schema cache" } } : null);
    w.notice(w.stranger, false, 'deleted', 'T2');
    await quiet();
    ok(!w.timers.length && said.some((s) => s.includes('028')), 'before sql/028: said, and nobody is ours');
  });

  const table = async (name, answer, { status = 'deactivated', doc, web } = {}) => {
    const w = world();
    const did = web ? `did:web:h${worlds}.example` : w.ann;
    await w.has(did);
    await w.has(w.ben);
    net.says.set(did, typeof answer === 'string' ? hostOf[answer] : answer);
    if (doc !== undefined) net.docs.set(did, doc);
    w.notice(did, false, status);
    await quiet();
    about = name;
    return { w, did, there: () => db.uris('entry').some((u) => u.includes(`${did}/`)), kept: () => db.held.has(did) && !db.deleted.length, others: () => db.uris('entry').some((u) => u.includes(`${w.ben}/`)) && db.held.has(w.ben) };
  };

  await group('what the host says', async () => {
    let t = await table('active', 'active', { status: 'deleted' });
    await t.w.pass(100 * DAY);
    ok(t.there() && t.kept(), 'an old host’s word, after a move, changes nothing');
    same(db.calls.filter((c) => !/^write/.test(c)), [], 'and nothing is run');

    t = await table('paused', 'paused');
    ok(!t.there() && t.kept() && t.others(), 'the index’s copy goes, what only we hold stays, nobody else is touched');
    same(db.calls, [`set_away ${t.did} paused`], 'at once');
    t = await table('taken down', { status: 200, json: { active: false, status: 'takendown' } }, { status: 'takendown' });
    same(db.away(t.did)?.said, 'paused', 'whatever the reason');
    t = await table('deleted, says a 200', { status: 200, json: { active: false, status: 'deleted' } }, { status: 'deleted' });
    ok(!t.there() && t.kept(), 'only an exact RepoNotFound is gone');

    t = await table('gone, and the network said deleted', 'gone', { status: 'deleted' });
    same([db.deleted, t.others()], [[t.did], true], 'everything goes at once');
    same(db.calls, [`set_away ${t.did} gone`, `delete_account ${t.did}`], 'the row first, so that a failure is tried again');
    t.w.commit(t.did, 'create', 'entry', 'late', 'r9');
    await t.w.write();
    ok(!t.there(), 'the second host’s late create does not come back');
    t = await table('gone, says the directory', 'nothing', { doc: { status: 410, json: { message: 'DID not available' } } });
    ok(!t.there() && t.kept(), 'the copy goes; its owner can still undo that for three days');
    await t.w.pass(7 * DAY);
    await t.w.accounts.daily();
    same(db.deleted, [t.did], 'everything goes when it is so 7 days on');
    t = await table('gone, say the directory and the network', 'nothing', { status: 'deleted', doc: { status: 410, json: { message: 'DID not available' } } });
    same(db.deleted, [t.did], 'everything goes at once');
    t = await table('gone, without the network’s word', 'gone');
    ok(!t.there() && t.kept(), 'the copy goes, and nothing else that day');

    for (const [name, answer, more] of [
      ['a page of HTML with RepoNotFound in it', { status: 400, json: undefined }],
      ['RepoNotFound with a 5xx', { status: 500, json: { error: 'RepoNotFound' } }],
      ['another error', { status: 400, json: { error: 'InvalidRequest', message: 'RepoNotFound' } }],
      ['another account’s answer', { status: 200, json: { did: 'did:plc:other', active: false } }],
      ['an answer with no word', { status: 200, json: { active: 'no' } }],
      ['nothing', null],
      ['a did:web with no document', 'gone', { web: true, doc: { status: 410, json: {} } }],
      ['a document of someone else’s', 'gone', { doc: { status: 200, json: { id: 'did:plc:other', service: [{ id: '#atproto_pds', serviceEndpoint: 'https://pds.example' }] } } }],
      ['a document with no host', 'gone', { doc: { status: 200, json: { id: null } } }],
      ['a directory that is down', 'gone', { doc: { status: 503, json: {} } }],
    ]) {
      t = await table(name, answer, { status: 'deleted', ...more });
      ok(t.there() && t.kept(), 'nothing goes at once');
      const asked = () => net.asked.filter((q) => q.startsWith(more ? (more.web ? 'json' : 'doc') : 'getRepoStatus')).length;
      const times = [asked()];
      for (const minutes of [1, 5, 30]) { await t.w.pass(minutes * MIN); times.push(asked()); ok(t.there(), `still there after ${minutes} more minutes`); }
      await t.w.pass(119 * MIN);
      ok(t.there(), 'and just before the last');
      await t.w.pass(MIN);
      times.push(asked());
      same(times, [1, 2, 3, 4, 5], 'asked again after 1, 5, 30 and 120 minutes');
      ok(!t.there() && t.kept() && db.away(t.did)?.said === 'paused', 'then it counts as paused');
      same(t.w.timers.filter((x) => x.at - t.w.now !== 10 * MIN && x.at !== t.w.now).length, 0, 'and no more');
    }

    for (const answer of [{ status: 501, json: { error: 'MethodNotImplemented' } }, { status: 404, json: undefined }]) {
      t = await table(`a host that doesn’t know the question: ${answer.status}`, null);
      net.says.set(t.did, answer);
      net.repos.set(t.did, { describe: { status: 200, json: { did: t.did, collections: [] } } });
      await t.w.pass(MIN);
      ok(t.there() && !db.away(t.did) && !t.w.timers.length, 'but shows the repo: it is there');
    }

    t = await table('nothing, then an answer', null);
    net.says.set(t.did, hostOf.active);
    await t.w.pass(MIN);
    ok(t.there() && !db.away(t.did) && !t.w.timers.length, 'the answer is what counts');

    t = await table('nothing, then it is said to be back', null);
    t.w.notice(t.did, true);
    await quiet();
    await t.w.pass(200 * MIN);
    ok(t.there() && !db.away(t.did), 'the newest notice is the one that counts');

    const w = world();
    await w.has(w.ann);
    net.says.set(w.ann, hostOf.gone);
    order.inOrder(w.ann, tick); // something of theirs is under way
    w.notice(w.ann, false, 'deactivated');
    w.notice(w.ann, false, 'deleted');
    await quiet();
    same([db.deleted, net.asked.filter((q) => q.startsWith('getRepoStatus')).length], [[w.ann], 1], 'two waiting are one look, for the newest');

    const x = world();
    await x.has(x.ann);
    let answer;
    net.says.set(x.ann, () => new Promise((r) => (answer = r)));
    x.notice(x.ann, false, 'deactivated');
    for (let i = 0; i < 20; i++) await tick();
    x.notice(x.ann, true);
    net.says.set(x.ann, hostOf.active);
    answer({ status: 200, json: { did: x.ann, active: false } });
    await quiet();
    ok(!db.away(x.ann) && db.uris('entry').length === 1, 'and one that comes while the host is asked is not lost');
  });

  await group('the days after', async () => {
    let t = await table('paused for 90 days', 'paused');
    for (let day = 1; day < 90; day++) { await t.w.pass(DAY); await t.w.accounts.daily(); await quiet(); }
    ok(t.kept() && db.away(t.did), 'on the 89th everything only we hold is there');
    await t.w.pass(DAY + 1);
    await t.w.accounts.daily();
    same([db.deleted, t.others()], [[t.did], true], 'on the 90th it goes');
    t = await table('paused, and the host goes quiet', 'paused');
    net.says.set(t.did, null);
    await t.w.pass(89 * DAY);
    await t.w.accounts.daily();
    same([db.away(t.did)?.said, db.deleted], ['paused', []], 'no answer keeps what was said');
    await t.w.pass(DAY + 1);
    await t.w.accounts.daily();
    same(db.deleted, [t.did], 'after 90 days a host that has gone quiet does not keep a row for ever');

    t = await table('gone for 7 days', 'gone');
    await t.w.pass(6 * DAY + 23 * 60 * MIN);
    await t.w.accounts.daily();
    ok(t.kept(), 'not before');
    net.says.set(t.did, null);
    await t.w.pass(60 * MIN);
    await t.w.accounts.daily();
    ok(t.kept(), 'the 7 days need that day’s own answer');
    net.says.set(t.did, hostOf.paused);
    await t.w.accounts.daily();
    ok(t.kept() && db.away(t.did).said === 'paused', 'nor when it says paused by then');
    net.says.set(t.did, hostOf.gone);
    await t.w.pass(DAY);
    await t.w.accounts.daily();
    ok(t.kept(), 'and the days begin again');
    await t.w.pass(7 * DAY);
    await t.w.accounts.daily();
    same(db.deleted, [t.did], 'then');
    // Back in between, at a host that can't be read whole: the row is still there.
    for (const [word, days] of [['gone', 6], ['paused', 89]]) {
      t = await table(`${word}, back for a day, and ${word} again`, word);
      net.repos.set(t.did, { [`${C}entry`]: () => ({ status: 500 }) });
      await t.w.pass(days * DAY);
      net.says.set(t.did, hostOf.active);
      await t.w.accounts.daily();
      await quiet();
      ok(db.away(t.did), 'not read');
      net.says.set(t.did, hostOf[word]);
      await t.w.pass(2 * DAY);
      await t.w.accounts.daily();
      ok(t.kept(), 'only days in a row count');
      await t.w.pass(days * DAY);
      await t.w.accounts.daily();
      same(db.deleted, [t.did], 'then it goes');
    }
    t = await table('gone at the directory by the next day', 'gone');
    net.docs.set(t.did, { status: 410, json: {} });
    await t.w.pass(DAY);
    await t.w.accounts.daily();
    ok(t.kept(), 'counts from the first day');
    await t.w.pass(6 * DAY);
    await t.w.accounts.daily();
    same(db.deleted, [t.did], 'and goes on the 7th');
    t = await table('gone for a day, a wrong word', 'gone');
    net.repos.set(t.did, { [`${C}entry`]: [['1', {}]] });
    net.says.set(t.did, hostOf.active);
    await t.w.pass(DAY);
    await t.w.accounts.daily();
    await quiet();
    ok(t.there() && t.kept() && !db.away(t.did), 'costs a copy that is read again');
  });

  await group('the network still brings them', async () => {
    // Our server can't reach their host, and they are there every week.
    let t = await table('paused once, then no answer to us', 'paused');
    db.rows('trackerapp_notifications').push({ key: 'k', recipient_did: t.did, actor_did: t.w.stranger });
    net.says.set(t.did, null);
    for (let week = 1; week <= 30; week++) {
      await t.w.pass(7 * DAY);
      if (week % 2) t.w.commit(t.did, 'create', 'entry', `w${week}`, `w${100 + week}`, {}, t.w.now);
      else t.w.notice(t.did, true, undefined, `a${week}`, t.w.now);
      await t.w.pass(200 * MIN);
      await t.w.accounts.daily();
      await quiet();
    }
    ok(t.kept() && db.away(t.did)?.said === 'paused', '210 days on, what only we hold is there');
    ok(db.rows('trackerapp_notifications').some((r) => r.key === 'k'), 'and what others sent them');
    for (let i = 0; i < 91; i++) { await t.w.pass(DAY); await t.w.accounts.daily(); }
    same(db.deleted, [t.did], 'until 90 days have brought nothing');

    t = await table('old events, sent again', 'paused');
    net.says.set(t.did, null);
    for (let day = 0; day < 91; day++) {
      t.w.commit(t.did, 'create', 'entry', `o${day}`, `o${100 + day}`, {}, Date.parse(db.away(t.did)?.since) + 9 * MIN);
      t.w.notice(t.did, true, undefined, `o${day}`, Date.parse(db.away(t.did)?.since) - DAY);
      await t.w.pass(DAY);
      await t.w.accounts.daily();
    }
    same(db.deleted, [t.did], 'are no sign of them');

    const w = world();
    const did = `did:plc:w${worlds}`;
    await w.has(did);
    net.says.set(did, null);
    const walk = w.accounts.weekly();
    await w.pass(20_000);
    await walk;
    same(db.away(did)?.said, 'silent', 'a host that never answers us');
    for (let week = 1; week <= 30; week++) {
      await w.pass(7 * DAY);
      w.commit(did, 'create', 'entry', `w${week}`, `w${100 + week}`, {}, w.now);
      await w.accounts.daily();
      await w.write();
    }
    same(db.uris('entry').length, 31, 'costs nothing while records still come');
    w.start(); // a restart
    await w.accounts.load();
    w.commit(did, 'create', 'entry', 'x', 'x1', {}, w.now);
    await w.write();
    same(db.uris('entry').length, 32, 'nor after a restart');
  });

  await group('a row under way when the account goes', async () => {
    const w = world();
    await w.has(w.ann);
    net.says.set(w.ann, hostOf.paused);
    w.commit(w.ann, 'create', 'entry', '2', 'r2'); // in the writer
    db.slow = 10;
    const writing = writer.flush(); // and on its way
    await tick();
    w.commit(w.ann, 'create', 'entry', '3', 'r3');
    w.notice(w.ann, false, 'deactivated');
    w.commit(w.ann, 'create', 'entry', '4', 'r4'); // right behind the notice
    await writing;
    await w.write();
    same(db.uris('entry'), [], 'none of them comes back');
    w.commit(w.ann, 'create', 'entry', '5', 'r5');
    w.commit(w.ann, 'create', 'like', '6', 'r6', { subject: uri(w.ben, 'entry', '1') });
    w.commit(w.ben, 'create', 'entry', '7', 'r7');
    await w.write();
    same([db.uris('entry'), db.uris('like'), db.rows('trackerapp_notifications')], [[uri(w.ben, 'entry', '7')], [], []], 'what they still send is not written, nobody else’s is left out');

    // Nothing of theirs is in the database yet: only in the writer.
    const x = world();
    net.says.set(x.ann, hostOf.gone);
    x.commit(x.ann, 'create', 'entry', '1', 'r1');
    await order.settled(1000);
    x.notice(x.ann, false, 'deleted');
    await x.write();
    same([db.uris('entry'), db.deleted], [[], [x.ann]], 'someone we have just met is ours too');

    // Their records are being read again, and one of them waits for the handle.
    const y = world();
    const did = `${y.ann}y`;
    db.held.add(did);
    db.rows('trackerapp_away_accounts').push({ did, said: 'paused', since: new Date(y.now - DAY).toISOString() });
    await y.accounts.load();
    net.says.set(did, hostOf.active);
    net.repos.set(did, { [`${C}entry`]: [['1', {}]] });
    let open;
    handleGate = new Promise((r) => (open = r));
    y.notice(did, true);
    for (let i = 0; i < 30; i++) await tick();
    db.slow = 30;
    net.says.set(did, hostOf.paused);
    y.notice(did, false, 'deactivated');
    for (let i = 0; i < 30; i++) await tick();
    open();
    handleGate = null;
    await order.settled(1000);
    await y.write();
    same([db.uris('entry'), db.away(did)?.said], [[], 'paused'], 'nor does the one that was being read');
  });

  await group('the database fails', async () => {
    const w = world();
    await w.has(w.ann);
    net.says.set(w.ann, hostOf.gone);
    db.fail = ({ name }) => (name.startsWith('trackerapp_delete') ? { status: 500, error: { message: 'timeout' } } : null);
    w.notice(w.ann, false, 'deleted');
    await quiet();
    ok(db.away(w.ann) && !db.deleted.length, 'the row says so');
    db.fail = null;
    await w.pass(MIN);
    same(db.deleted, [w.ann], 'tried again');
    const x = world();
    await x.has(x.stranger);
    db.fail = () => ({ status: 500, error: { message: 'no' } });
    const y = `${x.ann}y`;
    db.held.add(y);
    net.says.set(y, hostOf.paused);
    x.notice(y, false, 'deactivated');
    await quiet();
    same(net.asked, [], 'whether it is ours is not known');
    db.fail = null;
    await x.pass(MIN);
    same(db.away(y)?.said, 'paused', 'so it is asked again');
  });

  await group('back again', async () => {
    const w = world();
    await w.has(w.ann);
    net.says.set(w.ann, hostOf.paused);
    w.notice(w.ann, false, 'deactivated');
    await quiet();
    ok(!db.uris('entry').length, 'away');
    // One like is edited and one deleted by the network while the host is read.
    net.repos.set(w.ann, { [`${C}entry`]: [['1', { note: 'read' }], ['2', { note: 'read' }], ['3', { note: 'read' }]], [`${C}like`]: [['l', { subject: uri(w.ben, 'entry', '1'), subjectDid: w.ben }]], [`${C}checkins`]: [['self', {}]] });
    let open;
    net.gate = new Promise((r) => (open = r));
    net.says.set(w.ann, hostOf.active);
    w.notice(w.ann, true);
    for (let i = 0; i < 20; i++) await tick();
    ok(net.pages === 1 && db.away(w.ann), 'its row stays while it is read');
    w.commit(w.ann, 'update', 'entry', '2', 's2', { note: 'live' });
    w.commit(w.ann, 'delete', 'entry', '3', 's3');
    w.commit(w.ann, 'create', 'entry', '4', 's4', { note: 'live' });
    open();
    net.gate = null;
    await w.write();
    same(db.rows('trackerapp_entry_records').map((r) => `${r.uri.split('/').pop()} ${r.note}`).sort(), ['1 read', '2 live', '4 live'], 'read again, and what the network said meanwhile is newer');
    same([db.uris('like').length, db.rows('trackerapp_notifications')], [1, []], 'with no notification for an old like');
    ok(!db.away(w.ann) && !w.accounts.away.has(w.ann), 'then its row goes');
    ok(net.asked.filter((q) => q.startsWith('listRecords')).length === WANTED_COLLECTIONS.length, 'only the kinds this app has');
    w.commit(w.ann, 'create', 'entry', '5', 's5');
    await w.write();
    ok(db.uris('entry').includes(uri(w.ann, 'entry', '5')), 'and what comes is written');
    ok(db.boards === 0 && w.timers.length === 1, 'the standings follow');

    // On and off again.
    net.says.set(w.ann, hostOf.paused);
    await w.pass(60 * MIN);
    w.notice(w.ann, false, 'deactivated');
    await quiet();
    net.pages = 0;
    net.says.set(w.ann, hostOf.active);
    w.notice(w.ann, true);
    await quiet();
    ok(!net.pages && db.away(w.ann) && !db.uris('entry').length, 'a second time that day it stays away');
    await w.pass(DAY);
    await w.accounts.daily();
    await quiet();
    ok(net.pages && !db.away(w.ann) && db.uris('entry').length === 3, 'until the next day’s look');

    // Gone again in the middle of being read.
    const x = world();
    await x.has(x.ann);
    net.says.set(x.ann, hostOf.paused);
    x.notice(x.ann, false, 'deactivated');
    await quiet();
    net.pages = 0;
    net.repos.set(x.ann, { [WANTED_COLLECTIONS[0]]: (cursor) => ({ status: 200, json: { cursor: `${Number(cursor ?? 0) + 1}`, records: Number(cursor ?? 0) < 9 ? [{ uri: `at://${x.ann}/x/${cursor}`, cid: 'c', value: {} }] : [] } }) });
    net.gate = new Promise((r) => (open = r));
    net.says.set(x.ann, hostOf.active);
    x.notice(x.ann, true);
    for (let i = 0; i < 20; i++) await tick();
    net.says.set(x.ann, hostOf.paused);
    x.notice(x.ann, false, 'deactivated');
    for (let i = 0; i < 20; i++) await tick();
    open();
    net.gate = null;
    await x.write();
    ok(!db.uris('tracker').length && db.away(x.ann), 'the reading stops and nothing of it is left');
    same(net.pages, 1, 'no page more is asked for');
    x.commit(x.ann, 'create', 'entry', '9', 's9');
    await x.write();
    ok(!db.uris('entry').length, 'nor written afterwards');

    // The host fails half way.
    const y = world();
    await y.has(y.ann);
    net.says.set(y.ann, hostOf.gone);
    y.notice(y.ann, false, 'deactivated');
    await quiet();
    net.says.set(y.ann, hostOf.active);
    net.repos.set(y.ann, { [`${C}number`]: [['t', {}]], [`${C}entry`]: () => ({ status: 500 }), [`${C}like`]: [['l', {}]] });
    y.notice(y.ann, true);
    await quiet();
    ok(db.away(y.ann) && db.uris('tracker').length === 1 && db.uris('like').length === 1, 'a kind the host refuses: the others are read, and the row stays');
    net.repos.set(y.ann, { [`${C}number`]: [['t', {}]], [`${C}entry`]: [['1', {}]] });
    await y.pass(DAY);
    await y.accounts.daily();
    await quiet();
    ok(!db.away(y.ann) && db.uris('entry').length === 1, 'for the next day');

    // Many are back at once: the third waits, and goes on writing meanwhile.
    const v = world();
    const three = ['a', 'b', 'c'].map((x) => `${v.ann}${x}`);
    for (const did of three) {
      await v.has(did);
      net.says.set(did, hostOf.paused);
      v.notice(did, false, 'deactivated');
      await quiet();
      net.says.set(did, hostOf.active);
    }
    net.gate = new Promise((r) => (open = r));
    for (const did of three) v.notice(did, true);
    for (let i = 0; i < 60; i++) await tick();
    v.commit(three[2], 'create', 'entry', 'mine', 's1', { note: 'mine' });
    await order.settled(1000);
    net.repos.set(three[2], { [`${C}entry`]: [['1', {}], ['mine', { note: 'mine' }]] });
    open();
    net.gate = null;
    await v.write();
    ok(!db.away(three[2]) && db.uris('entry').includes(uri(three[2], 'entry', 'mine')), 'what was made while the reading waited its turn is read with the rest');

    // Deleted, and there after all.
    const z = world();
    await z.has(z.ann);
    net.says.set(z.ann, hostOf.gone);
    z.notice(z.ann, false, 'deleted');
    await quiet();
    net.says.set(z.ann, hostOf.active);
    net.repos.set(z.ann, { [`${C}entry`]: [['1', {}]] });
    z.notice(z.ann, true);
    await quiet();
    z.commit(z.ann, 'create', 'entry', '2', 's2');
    await z.write();
    same(db.uris('entry').length, 2, 'an account deleted and then active is written again');
  });

  await group('a host that never ends', async () => {
    const w = world();
    const did = w.ann;
    let page = 0;
    const many = (cursor) => ({ status: 200, json: { cursor: `c${(page += 1)}`, records: Array.from({ length: 100 }, (_, i) => ({ uri: `at://${did}/x/${page}-${i}`, cid: 'c', value: {} })) } });
    net.repos.set(did, { [`${C}entry`]: many });
    same(await readRepo(did, 'https://pds.example', { max: 250 }), 250, 'a repo of no end is left at its most');
    net.repos.set(did, { [`${C}entry`]: (cursor) => (net.pages > 500 ? null : { ...many(), json: { ...many().json, cursor: 'same' } }) });
    net.pages = 0;
    same(await readRepo(did, 'https://pds.example', { max: 1e6 }), 200, 'a cursor seen before ends it');
    const big = (cursor) => ({ ...many(), size: 4_000_000 });
    net.repos.set(did, { [`${C}entry`]: big, [`${C}like`]: big });
    same(await readRepo(did, 'https://pds.example', {}), 2400, '100 MB of one account are enough');
    net.repos.set(did, { [`${C}number`]: async () => { await new Promise((r) => setTimeout(r, 2)); return { status: 200, json: { cursor: `c${(page += 1)}`, records: [] } }; }, [`${C}entry`]: [['1', {}]] });
    const at = Date.now();
    same(await readRepo(did, 'https://pds.example', { ms: 80 }), 0, 'empty pages for ever');
    ok(Date.now() - at < 1500, 'end when the time is over');
    net.repos.set(did, { [`${C}entry`]: () => ({ status: 200, json: { records: [{ uri: `at://${w.ben}/${C}entry/mine`, cid: 'c', value: { note: 'x' } }, null, { uri: 7 }, { uri: 'at://x/y/z', value: 'text' }] } }), [`${C}like`]: [['bad', { subject: 7, subjectDid: 7 }]], [`${C}challengeParticipant`]: [['bad', { challenge: { uri: 7 } }]] });
    db.tables.clear();
    await readRepo(did, 'https://pds.example', { notify: true });
    same([db.uris('entry'), db.uris('like').length], [[uri(did, 'entry', 'mine')], 1], 'a record that says it is another’s is the asked account’s; what is no record is left out');
    await ok((await readRepo(did, 'https://pds.example', { live: () => false })) === 0, 'it stops when told');
    config.accounts.readMaxRecords === 50_000 && config.accounts.readMaxMs === 600_000 ? ok(true) : ok(false, '50,000 records, 10 minutes');

    const running = [0, 0];
    const two = limiter(2);
    await Promise.all(Array.from({ length: 7 }, () => two(async () => { running[0] += 1; running[1] = Math.max(running[1], running[0]); await tick(); running[0] -= 1; })));
    same(running, [0, 2], 'two at a time');
    let after = 0;
    await Promise.allSettled([limiter(1)(async () => { throw new Error(); }), two(async () => { after += 1; })]);
    ok(after === 1, 'one that fails lets the next begin');
  });

  await group('once a day', async () => {
    const w = world();
    await w.has(w.ann);
    await w.has(w.ben);
    db.rows('trackerapp_away_accounts').push({ did: w.ann, said: 'paused', since: new Date(w.now - DAY).toISOString() }, { did: `${w.ann}b`, said: 'silent', since: new Date(w.now - DAY).toISOString() }, { did: `${w.ann}c`, said: 'gone', since: new Date(w.now - DAY).toISOString() });
    net.says.set(w.ann, hostOf.paused);
    net.says.set(`${w.ann}b`, hostOf.active);
    net.says.set(`${w.ann}c`, hostOf.gone);
    // A restart: the table is read before anything is written.
    await w.accounts.load();
    for (const did of [w.ann, `${w.ann}b`, `${w.ann}c`]) w.commit(did, 'create', 'entry', 'new', 'z1');
    await w.write();
    same(db.uris('entry').filter((u) => u.endsWith('/new')), [uri(`${w.ann}b`, 'entry', 'new')], 'after a restart nothing of the ones away is written; one that only does not answer is still there');
    w.accounts.start();
    await w.pass(59_000);
    same(db.sweeps, 0, 'not at once');
    await w.pass(2000);
    same([db.sweeps, db.boards], [1, 1], 'a minute after launch: the old sessions, and the standings');
    ok(!db.away(`${w.ann}b`) && !net.pages, 'one that is there after all needs no reading: its copy never went');
    same(db.calls.filter((c) => c.startsWith('set_away')), [`set_away ${w.ann} paused`, `set_away ${w.ann}c gone`], 'each is asked about');
    const asked = net.asked.length;
    await w.pass(DAY - 1000);
    ok(db.sweeps === 2 && net.asked.length > asked, 'and every day');

    // Its owner came back while we weren't looking, deleted everything here, and goes on.
    const x = world();
    await x.has(x.ann);
    net.says.set(x.ann, hostOf.paused);
    x.notice(x.ann, false, 'deactivated');
    await quiet();
    db.tables.set('trackerapp_away_accounts', []);
    await x.accounts.load();
    x.commit(x.ann, 'create', 'entry', 'new', 'z1');
    await x.write();
    same(db.uris('entry'), [uri(x.ann, 'entry', 'new')], 'the table is what counts');
    net.says.set(x.ann, hostOf.gone);
    x.notice(x.ann, false, 'deleted');
    await quiet();
    await x.accounts.load();
    ok(writer.isDropped(x.ann), 'one just deleted is still left out');
    await x.pass(DAY + 1);
    await x.accounts.load();
    ok(!writer.isDropped(x.ann), 'a day later nothing of it is kept in mind');
    await x.has(x.ben);
    net.says.set(x.ben, hostOf.paused);
    x.notice(x.ben, false, 'deactivated');
    await x.pass(3 * DAY);
    await x.accounts.load();
    ok(writer.isDropped(x.ben), 'one that is away is, however long');
    db.fail = ({ name }) => (name === 'trackerapp_sweep_sessions' ? 'dead' : null);
    db.boards = 0;
    await x.accounts.daily();
    same(db.boards, 1, 'one part that fails leaves the others');
  });

  await group('the standings', async () => {
    const w = world();
    db.board = true;
    for (const did of [w.ann, w.ben, `${w.ann}c`, `${w.ann}d`]) { await w.has(did); net.says.set(did, hostOf.paused); }
    db.board = true;
    w.notice(w.ann, false, 'deactivated');
    await w.pass(0);
    same(db.boards, 1, 'worked out again when someone on them goes');
    w.notice(w.ben, false, 'deactivated');
    w.notice(`${w.ann}c`, false, 'deactivated');
    w.notice(`${w.ann}d`, false, 'deactivated');
    await w.pass(9 * MIN);
    same(db.boards, 1, 'but not twice in 10 minutes');
    await w.pass(MIN);
    same(db.boards, 2, 'once for all who went meanwhile');
    await w.pass(60 * MIN);
    same(db.boards, 2, 'and no more');
    db.board = false;
    const x = world();
    await x.has(x.ann);
    net.says.set(x.ann, hostOf.paused);
    x.notice(x.ann, false, 'deactivated');
    await x.pass(60 * MIN);
    same(db.boards, 0, 'not for someone who was on none');
  });

  await group('once a week', async () => {
    const w = world();
    const [quietOne, emptied, there, left] = ['a', 'b', 'c', 'd'].map((x) => `did:plc:w${worlds}${x}`);
    for (const did of [quietOne, emptied, there, left]) await w.has(did);
    db.rows('trackerapp_notifications').push({ key: 'invited', recipient_did: emptied, actor_did: there }, { key: 'theirs', recipient_did: there, actor_did: emptied });
    db.held.add('nonsense');
    net.says.set(quietOne, null);
    net.says.set(left, hostOf.gone);
    net.repos.set(emptied, { 'app.bsky.feed.post': [] });
    net.repos.set(there, { [`${C}entry`]: [['1', {}]] });
    const has = (did) => db.uris('entry').some((u) => u.includes(`${did}/`));
    const all = w.accounts.weekly();
    await w.pass(1500);
    same(net.asked.filter((q) => q.startsWith('doc')).length, 1, 'one account a second');
    await w.pass(1000);
    w.accounts.close();
    await w.pass(1000);
    await all;
    const place = JSON.parse(readFileSync(w.place, 'utf8'));
    same(place.at, emptied, 'where it is, is kept');
    ok(!has(emptied) && db.held.has(emptied) && !db.away(emptied), 'an active account with nothing of ours: the copy goes, and only that');
    same(db.rows('trackerapp_notifications').map((r) => r.key), ['invited'], 'an invitation to someone with no record yet stays');
    w.start(); // a restart
    await w.accounts.load();
    net.asked.length = 0;
    const rest = w.accounts.weekly();
    await w.pass(10_000);
    await rest;
    ok(!net.asked.includes(`doc ${emptied}`) && net.asked.includes(`doc ${there}`) && !net.asked.includes('doc nonsense'), 'a restart goes on from there');
    ok(has(there), 'one with something of ours keeps it');
    ok(!has(left) && db.held.has(left) && db.away(left).said === 'gone', 'a notice missed is made up for');
    ok(has(quietOne) && db.away(quietOne).said === 'silent', 'no answer takes nothing yet');
    net.asked.length = 0;
    await w.pass(6 * DAY);
    await w.accounts.weekly();
    same(net.asked, [], 'not again within the week');
    await w.pass(DAY);
    net.repos.set(there, { describe: { status: 200, json: { did: there } } });
    const again = w.accounts.weekly();
    await w.pass(10_000);
    await again;
    ok(net.asked.includes(`doc ${there}`) && has(there), 'then again; a host that lists nothing it can read proves nothing');
    net.repos.set(there, { describe: { status: 200, json: { did: 'did:plc:other', collections: [] } } });
    await w.pass(7 * DAY);
    const third = w.accounts.weekly();
    await w.pass(10_000);
    await third;
    ok(has(there), 'nor one that speaks of someone else');

    // Silent: 30 days, and never what only we hold.
    net.repos.set(there, { [`${C}entry`]: [['1', {}]] });
    net.says.set(left, null);
    await w.pass(15 * DAY);
    await w.accounts.daily();
    w.commit(quietOne, 'create', 'entry', 'new', 'y1');
    await w.write();
    ok(has(quietOne) && db.uris('entry').includes(uri(quietOne, 'entry', 'new')), 'silent for 29 days: still there, and still written');
    await w.pass(2 * DAY);
    await w.accounts.daily();
    ok(!has(quietOne) && db.held.has(quietOne), 'after 30 the copy goes');
    w.commit(quietOne, 'create', 'entry', 'late', 'z1');
    await w.write();
    ok(!has(quietOne), 'and is not written');
    await w.pass(200 * DAY);
    await w.accounts.daily();
    ok(db.held.has(quietOne) && !db.deleted.includes(quietOne), 'what our server keeps never does');
    net.says.set(quietOne, hostOf.active);
    net.repos.set(quietOne, { [`${C}entry`]: () => ({ status: 500 }) });
    await w.pass(DAY);
    await w.accounts.daily();
    await quiet();
    w.start(); // a restart
    await w.accounts.load();
    ok(db.away(quietOne) && !has(quietOne), 'not read whole: it is still to do');
    net.repos.set(quietOne, { [`${C}entry`]: [['1', {}]] });
    await w.pass(DAY);
    await w.accounts.daily();
    await quiet();
    ok(has(quietOne) && !db.away(quietOne), 'and it is read again when it answers');
  });

  await group('once a week, what nobody heard', async () => {
    const { retryMs } = config.accounts;
    config.accounts.retryMs = [];
    const w = world();
    const [renamed, back, whole, fails] = ['a', 'b', 'c', 'd'].map((x) => `did:plc:v${worlds}${x}`);
    for (const did of [renamed, back, whole, fails]) await w.has(did);
    const row = (did, kind, rkey) => db.rows(kind === 'number' ? 'trackerapp_tracker_records' : 'trackerapp_entry_records').find((r) => r.uri === uri(did, kind, rkey));
    // Renamed while this was down, and a name from before anyone checked.
    row(renamed, 'entry', '1').handle = 'old.example';
    db.rows('trackerapp_notifications').push({ key: 'n', actor_did: renamed, recipient_did: whole, actor_handle: 'bsky.app' });
    // Deleted and back while this was down, and an entry made since.
    net.repos.set(back, { [`${C}number`]: [['0', { name: 'Run' }], ['2', { name: 'Swim' }]], [`${C}entry`]: [['0', {}], ['00', {}], ['1', {}]], 'app.bsky.feed.post': [['0', {}]] });
    db.rows('trackerapp_tracker_records').push({ did: back, uri: uri(back, 'number', '2') });
    net.repos.set(fails, { [`${C}entry`]: () => ({ status: 500 }) });
    w.start(); // a restart
    await w.accounts.load();
    w.notice(back, true); // sent again from where this stopped: it can't say that it is news
    await quiet();
    same(db.uris('entry').filter((u) => u.includes(back)).length, 1, 'only what it made since is there');
    net.asked.length = db.calls.length = 0;
    const all = w.accounts.weekly();
    await w.pass(10_000);
    await all;
    await w.write();
    same([row(renamed, 'entry', '1').handle, db.rows('trackerapp_notifications')[0].actor_handle], [`${renamed.slice(8)}.example`, `${renamed.slice(8)}.example`], 'a handle nobody confirmed, or that changed, is put right');
    same([db.uris('entry').filter((u) => u.includes(back)).length, db.uris('tracker').length, Boolean(db.away(back))], [3, 2, false], 'an account whose oldest records are missing is read again');
    same(net.asked.filter((q) => q === `listRecords ${whole}`).length, 1, 'one that has them costs a question for each kind it has');
    same(net.asked.filter((q) => q === `listRecords ${fails}`).length, 1, 'and no answer is no reason to read');
    ok(!db.calls.some((c) => /set_away|delete_account|forget_index/.test(c)), 'nothing goes for it');
    // The next week it is whole.
    net.asked.length = 0;
    await w.pass(7 * DAY);
    const next = w.accounts.weekly();
    await w.pass(10_000);
    await next;
    same(net.asked.filter((q) => q === `listRecords ${back}`).length, 2, 'once');
    config.accounts.retryMs = retryMs;
  });

  await group('a look that ends this process', async () => {
    const w = world();
    const [first, second] = ['a', 'b'].map((x) => `did:plc:x${worlds}${x}`);
    for (const did of [first, second]) await w.has(did);
    let met = 0;
    net.says.set(first, () => { met += 1; return new Promise(() => {}); }); // as good as gone
    w.accounts.weekly();
    await w.pass(1500);
    w.start(); // systemd starts it again
    const rest = w.accounts.weekly();
    await w.pass(5000);
    net.says.set(first, null);
    ok(met === 1 && net.asked.includes(`doc ${second}`), 'isn’t the first one again');
    w.accounts.close();
    await Promise.race([rest, tick()]);
  });

  await group('a dry run', async () => {
    const w = world();
    await w.has(w.ann);
    config.dryRun = true;
    net.says.set(w.ann, hostOf.gone);
    w.notice(w.ann, false, 'deleted');
    await quiet();
    await w.accounts.daily();
    const all = w.accounts.weekly();
    await w.pass(20_000);
    await all;
    same(db.calls.filter((c) => c !== 'next_dids'), [], 'asks, and writes nothing');
    ok(db.uris('entry').length === 1 && !existsSync(w.place), 'here or there');
    net.says.set(w.ann, hostOf.active);
    w.notice(w.ann, true);
    await quiet();
    same(db.calls.filter((c) => c !== 'next_dids'), [], 'also when it is back');
    config.dryRun = false;
  });

  await group('a stranger’s server', async () => {
    world();
    for (const a of ['8.8.8.8', '1.1.1.1', '172.32.0.1', '2606:4700::1111', '2a00:1450:4001::1']) ok(isPublicAddress(a), `${a} is public`);
    for (const a of ['127.0.0.1', '10.1.2.3', '172.16.0.1', '172.31.255.255', '192.168.1.1', '169.254.169.254', '100.64.0.1', '0.0.0.0', '224.0.0.1', '255.255.255.255', '198.18.0.1', '::1', '::', 'fe80::1', 'fd00::1', '::ffff:10.0.0.1', '::ffff:8.8.8.8', '64:ff9b::a00:1', '2002:a00:1::', '2001:db8::1', '2001::1', 'ff02::1', 'x']) ok(!isPublicAddress(a), `${a} is not`);
    const look = (found, options = {}) => new Promise((r) => publicLookup('h.example', options, (err, ...rest) => r(err ? 'refused' : rest), (_, __, done) => done(null, found)));
    const [pub, priv] = [{ address: '8.8.8.8', family: 4 }, { address: '10.0.0.1', family: 4 }];
    same(await look([pub]), ['8.8.8.8', 4], 'a public name');
    same(await look([pub], { all: true }), [[pub]], 'as Node asks for it');
    same([await look([priv]), await look([pub, priv]), await look([])], ['refused', 'refused', 'refused'], 'a private address, or one among public ones');
    let sent = 0;
    const never = () => { sent += 1; return new EventEmitter(); };
    for (const address of ['http://pds.example/', 'https://127.0.0.1/', 'https://0x7f.1/', 'https://[::1]/', 'https://8.8.8.8/', 'file:///etc/hosts', 'nonsense']) same(await publicGet(address, { request: never, ms: 5 }), null, `${address} is not asked`);
    same(sent, 0, 'none of them');
    same(await publicGet('https://localhost/', { ms: 3000 }), null, 'this machine by its name');
    const answer = (status, parts, end = true) => (url, options, done) => {
      ok(options.lookup === publicLookup, 'every name goes through the lookup');
      const req = Object.assign(new EventEmitter(), { destroy() { req.destroyed = true; } });
      setImmediate(() => { const res = Object.assign(new EventEmitter(), { statusCode: status }); done(res); for (const p of parts) res.emit('data', Buffer.from(p)); if (end) res.emit('end'); });
      last = req;
      return req;
    };
    let last;
    same(await publicGet('https://a.example/', { request: answer(200, ['{"a":', '1}']) }), { status: 200, json: { a: 1 }, size: 7 }, 'JSON in parts');
    same(await publicGet('https://a.example/', { request: answer(400, ['<html>RepoNotFound']) }), { status: 400, size: 18 }, 'a page is no JSON');
    same(await publicGet('https://a.example/', { request: answer(200, ['12345', '67890', '1']), bytes: 10 }), null, 'an answer too long is cut');
    ok(last.destroyed, 'and hung up on');
    const list = (n) => [`[${'{},'.repeat(n)}0]`];
    same(await publicGet('https://a.example/', { request: answer(200, [' '.repeat(300_000)]) }), null, 'with no word on how long it may be, 256 KB');
    same((await publicGet('https://a.example/', { request: answer(200, list(200_000)), bytes: 5e6 })).json, undefined, 'little text that is a great many values is not read');
    same((await publicGet('https://a.example/', { request: answer(200, list(100_000)), bytes: 5e6 })).json?.length, 100_001, 'as many as a page of records may have are');
    same(await publicGet('https://a.example/', { request: answer(200, ['{'], false), ms: 20 }), null, 'one that never ends too');
    same(await publicGet('https://a.example/', { request: () => { const r = Object.assign(new EventEmitter(), { destroy() {} }); setImmediate(() => r.emit('error', new Error('x'))); return r; } }), null, 'nor one that fails');

    const seen = [];
    let limits = [];
    network.get = async (url, opts) => { seen.push(url); limits.push(opts?.bytes); return null; };
    await readRepo('did:plc:x', 'https://pds.example').catch(() => {});
    same([limits.length, limits[0]], [1, 5_000_000], 'a page of records may be longer');
    seen.length = 0;
    await resolveHandle(`did:web:b${worlds}.example`, 'x');
    same(seen, [`https://b${worlds}.example/.well-known/did.json`], 'the server of a did:web is a stranger’s too');
    seen.length = 0;
    await resolvePds('did:web:a.example');
    await resolvePds('did:web:a.example:u:ann');
    await resolvePds('did:web:a.example%3A8443');
    await resolvePds('did:web:%');
    await askHost('did:plc:x y');
    same(seen, ['https://a.example/.well-known/did.json', 'https://a.example/u/ann/did.json', 'https://a.example:8443/.well-known/did.json', 'https://plc.directory/did%3Aplc%3Ax%20y'], 'where a DID’s document is');
    same(await ingest('did:plc:x', `${C}checkins`, { uri: 'at://a/b/c', value: {} }), false, 'a kind that isn’t indexed');
  });

  await group('.env.example', async () => {
    const read = (...at) => readFileSync(join(here, '..', '..', ...at), 'utf8');
    const code = ['config.js', 'logger.js'].map((file) => read('src', file)).join('\n');
    const used = [...new Set([...code.matchAll(/process\.env\.([A-Z_]+)|(?:int|bool)\('([A-Z_]+)'/g)].map((m) => m[1] ?? m[2]))].sort();
    const lines = read('.env.example').split('\n').filter((line) => line && !line.startsWith('#'));
    ok(used.length > 15 && lines.every((line) => /^[A-Z_]+=$/.test(line)), `names alone: ${lines}`);
    same(lines.map((line) => line.slice(0, -1)).sort(), used, 'every one the code reads, and no other');
    for (const file of ['README.md', 'tracker-jetstream.service']) ok(read(file).includes('.env.example') && !read(file).includes('.env.template'), `${file} says to copy it`);
  });

  await group('Bluesky follows and blocks', async () => {
    const F = 'app.bsky.graph.follow';
    const B = 'app.bsky.graph.block';
    const kept = (kind) => db.rows(`trackerapp_bsky_${kind}_records`).map((r) => `${r.did.slice(8, 11)}>${r.subject_did.slice(8)}`).sort();
    const settings = (did) => db.rows('trackerapp_graph_settings').find((r) => r.did === did);
    const records = (...who) => who.map((name, i) => [String(i), { subject: `did:plc:${name}` }]);
    const reads = () => net.asked.filter((a) => a.startsWith('listRecords')).length;
    /** A graph beside a world's router, over sockets that only say what they were given. */
    const graphed = (w = world()) => {
      w.hosts = [];
      w.connect = (options) => {
        const host = { ...options, told: [options.wanted()], open: true, update: () => host.told.push(options.wanted()), close: () => { host.open = false; } };
        w.hosts.push(host);
        return host;
      };
      w.graphPlace ??= join(scratch, `graph${worlds}.json`);
      const after = (ms, task) => {
        const timer = { at: w.now + ms, task };
        w.timers.push(timer);
        return () => { w.timers = w.timers.filter((t) => t !== timer); };
      };
      w.graph = createGraph({ now: () => w.now, after, connect: w.connect, file: w.graphPlace });
      w.route = createRouter({ accounts: w.accounts, graph: w.graph });
      w.says = (did, bskyGraph, rev = `p${(w.events += 1)}`) => w.commit(did, bskyGraph === null ? 'delete' : 'update', 'preferences', 'self', rev, { theme: 'dark', bskyGraph });
      w.bsky = (did, operation, collection, rkey, rev, subject) => w.graph.onEvent({ did, time_us: w.now * 1000, kind: 'commit', commit: { rev, operation, collection, rkey, ...(subject ? { record: { subject: `did:plc:${subject}` } } : {}) } });
      return w;
    };

    let w = graphed();
    net.repos.set(w.ann, { [F]: records('mira', 'jo', 'mira'), [B]: records('rude') });
    w.graph.start();
    await w.pass(1000);
    same([w.hosts.length, w.graph.size()], [0, 0], 'nobody counts them: nothing is listened to');
    w.says(w.ann, undefined);
    w.says(w.ben, { follows: 'yes', blocks: 1, unfollowed: 'did:plc:x' });
    await w.pass(10_000);
    const cols = ({ follows, blocks, unfollowed, unblocked }) => [follows, blocks, unfollowed, unblocked];
    same([w.ann, w.ben].map((d) => cols(settings(d))), [[false, false, [], []], [false, false, [], []]], 'everyone who has settings is here, and what isn’t true is off');
    ok(!('record' in settings(w.ann)), 'the rest of the settings isn’t kept');
    same([w.hosts.length, reads(), db.calls.filter((c) => c.startsWith('settle')).length], [0, 0, 0], 'and still nothing is listened to, read or settled');

    w.says(w.ann, { follows: true, blocks: true, unfollowed: ['did:plc:jo', 'did:plc:jo', 'nobody', 7], unblocked: [] });
    await w.pass(1000);
    same(w.hosts.map((h) => [h.told[0].collections, h.told[0].dids]), [[[F, B], [w.ann]]], 'one who does is listened to, and nobody else');
    same(settings(w.ann).unfollowed, ['did:plc:jo'], 'DIDs alone, each once');
    same(reads(), 0, 'before the list is read');
    // Between the two: one follow more, and one taken back, that the list still has.
    w.bsky(w.ann, 'create', F, '7', 'r7', 'new');
    w.bsky(w.ann, 'delete', F, '1', 'r8');
    await w.pass(10_000);
    same([kept('follow'), kept('block')], [['ann>mira', 'ann>mira', 'ann>new'], ['ann>rude']], 'then the list, but for what the network said meanwhile');
    ok(Date.parse(settings(w.ann).follows_read_at) > 0 && Date.parse(settings(w.ann).blocks_read_at) > 0, 'and when is kept');
    same(reads(), 2, 'one page each');

    w.bsky(w.ann, 'create', F, '8', 'r9', 'kim');
    w.bsky(w.ann, 'create', F, '8', 'r9', 'kim');
    w.bsky(w.ben, 'create', F, '8', 'r9', 'kim');
    w.bsky(w.ann, 'create', B, '8', 'r9', 'loud');
    w.bsky(w.ann, 'create', B, '9', 'r9');
    w.graph.onEvent({ did: w.ann, time_us: 1, kind: 'identity', identity: {} });
    w.bsky(w.ann, 'delete', F, '0', 'rA');
    db.calls.length = 0;
    await w.pass(6000);
    same([kept('follow'), kept('block')], [['ann>kim', 'ann>mira', 'ann>new'], ['ann>loud', 'ann>rude']], 'what comes is written and deleted, of those that count it alone');
    same(db.calls.filter((c) => c.startsWith('settle')), [`settle_graph ${w.ann}`], 'and settled once');

    w.says(w.ann, { follows: false, blocks: true });
    await w.pass(10_000);
    same([kept('follow'), kept('block'), settings(w.ann).follows_read_at], [[], ['ann>loud', 'ann>rude'], null], 'one of the two turned off goes, the other stays');
    w.bsky(w.ann, 'create', F, '9', 'rB', 'late');
    await w.pass(6000);
    same(kept('follow'), [], 'and isn’t written any more');
    w.says(w.ann, { follows: true, blocks: true });
    await w.pass(10_000);
    same(kept('follow'), ['ann>jo', 'ann>mira', 'ann>mira'], 'on again: read again');
    w.says(w.ben, { follows: true });
    await w.pass(10_000);
    same([w.hosts.length, w.hosts[0].told.at(-1).dids], [1, [w.ann, w.ben]], 'another account goes to the same hosts');
    w.says(w.ben, null);
    w.says(w.ann, null);
    await w.pass(10_000);
    same([w.hosts[0].open, w.graph.size(), db.rows('trackerapp_graph_settings').length], [false, 0, 0], 'with the settings deleted there is nobody left, and nobody is never asked for: that would be everybody');
    ok(w.hosts.every((h) => h.told.every(({ dids }) => dids.length && dids.every((d) => d.startsWith('did:')))), 'nor was it');

    // A host that doesn't answer, one that never ends, and one that says too much.
    w = graphed();
    let answers = false;
    net.repos.set(w.ann, { [F]: () => (answers ? { status: 200, json: { records: [{ uri: 'at://did:plc:other/x/1', value: { subject: 'did:plc:mira' } }, { uri: 5, value: { subject: 'mira' } }, null] } } : { status: 502 }) });
    db.rows('trackerapp_graph_settings').push({ did: w.ann, follows: true, blocks: false }); // the backfill wrote it: no event
    w.graph.start();
    await w.pass(9 * MIN);
    same(reads(), 1, 'a host that fails isn’t asked again at once');
    await w.pass(25 * MIN);
    same(reads(), 2, 'but a while later');
    same([settings(w.ann).follows_read_at ?? null, kept('follow')], [null, []], 'and nothing is taken for read');
    answers = true;
    await w.pass(3 * 60 * MIN);
    same([kept('follow'), db.rows('trackerapp_bsky_follow_records')[0].uri], [['ann>mira'], `at://${w.ann}/${F}/1`], 'then it is, under the address asked for');
    const before = reads();
    await w.pass(6 * DAY);
    same(reads(), before, 'not again within the week');
    await w.pass(1.1 * DAY);
    same(reads(), before + 1, 'and after it');
    net.repos.set(w.ann, { [F]: records() });
    await w.pass(8 * DAY);
    same(kept('follow'), [], 'one that is gone from the list goes');
    let page = 0;
    net.repos.set(w.ben, { [F]: () => ({ status: 200, json: { cursor: `p${(page += 1)}`, records: Array.from({ length: 100 }, (_, i) => ({ uri: `at://x/y/${page}-${i}`, value: { subject: `did:plc:p${page}i${i}` } })) } }) });
    const most = config.graph.maxRecords;
    config.graph.maxRecords = 250;
    w.says(w.ben, { follows: true });
    await w.pass(10_000);
    same([kept('follow').length, page], [250, 3], 'of a list without an end, the newest');
    config.graph.maxRecords = most;
    const long = config.graph.readMs;
    config.graph.readMs = 0;
    w.says(w.ann, { follows: false });
    await w.pass(10_000);
    w.says(w.ann, { follows: true });
    await w.pass(10_000);
    same(settings(w.ann).follows_read_at, null, 'one that takes too long isn’t taken for read');
    config.graph.readMs = long;

    // Stopped, and started again.
    w = graphed();
    net.repos.set(w.ann, { [F]: records('mira') });
    w.graph.start();
    w.says(w.ann, { follows: true });
    await w.pass(20_000);
    const begins = (host) => (w.now - host.wanted().cursor / 1000) / MIN;
    ok(begins(w.hosts[0]) > 9 && begins(w.hosts[0]) < 11, 'it begins a little before now');
    await w.pass(3 * 60 * MIN);
    w.hosts[0].alive();
    await w.pass(MIN);
    ok(begins(w.hosts[0]) < 12, 'and, on a quiet account, a little before the last sign of the host');
    const save = async () => { w.graph.save(() => writer.flush()); await quiet(); w.graph.close(); };
    await save();
    const again = async (away) => {
      w.timers = [];
      w.now += away;
      net.asked.length = 0;
      graphed(w).graph.start();
      await w.pass(20_000);
      return reads();
    };
    same(await again(60 * MIN), 0, 'an hour away: nothing is read');
    ok(begins(w.hosts[0]) > 70, 'the hosts send what was missed');
    w.hosts[0].alive();
    await save();
    same(await again(13 * 60 * MIN), 1, 'half a day away: the lists are');
    ok(begins(w.hosts[0]) < 11, 'and it begins at now');
    w.hosts[0].alive();
    await w.pass(20 * MIN);
    same(reads(), 1, 'once');
    await w.pass(13 * 60 * MIN);
    w.hosts[0].alive();
    await w.pass(11 * MIN);
    same(reads(), 2, 'nor does it need a restart');
    w.graph.close();
    rmSync(w.graphPlace, { force: true });
    same(await again(MIN), 1, 'with its file gone they are read too');
    w.graph.close();

    // Before sql/032.
    w = graphed();
    db.fail = ({ name }) => name === 'trackerapp_graph_settings' && { status: 404, error: { code: 'PGRST205', message: 'no table' } };
    said.length = 0;
    w.graph.start();
    await w.pass(30 * MIN);
    same(said.filter((line) => line.includes('sql/032')).length, 1, 'without sql/032 it says so once');
    same([w.hosts.length, said.length], [0, 1], 'and does nothing');
    db.fail = null;

    // On the wire: the list of accounts goes in a message, before which the host sends nothing.
    const wire = [];
    const { WebSocketServer } = await import('ws');
    const server = new WebSocketServer({ port: 0 });
    await new Promise((r) => server.on('listening', r));
    const { default: Real } = await import('ws');
    server.on('connection', (socket, request) => {
      wire.push(request.url);
      socket.on('message', (data) => {
        wire.push(JSON.parse(data));
        socket.send(JSON.stringify({ kind: 'commit', did: 'did:plc:x' }));
      });
    });
    const hosts = config.jetstreamHosts;
    config.jetstreamHosts = ['wire.invalid'];
    const dids = ['did:plc:x'];
    let came;
    const event = new Promise((r) => (came = r));
    let signs = 0;
    const stream = connectAccounts({ onEvent: came, alive: () => (signs += 1), wanted: () => ({ collections: [F, B], dids, cursor: 12 }), Socket: class extends Real { constructor(url) { super(url.replace('wss://wire.invalid', `ws://127.0.0.1:${server.address().port}`)); } } });
    await event;
    dids.push('did:plc:y');
    stream.update();
    for (let i = 0; i < 200 && wire.length < 3; i++) await new Promise((r) => setTimeout(r, 5));
    const hello = (...who) => ({ type: 'options_update', payload: { wantedCollections: [F, B], wantedDids: who } });
    same(wire, ['/subscribe?requireHello=true&cursor=12', hello('did:plc:x'), hello('did:plc:x', 'did:plc:y')], 'what a host is told, and told again');
    ok(signs > 0, 'a message is a sign of the host');
    dids.length = 0;
    let refused = null;
    try { stream.update(); } catch (err) { refused = err.message; }
    ok(refused, 'nobody is never said');
    stream.close();
    server.close();
    config.jetstreamHosts = hosts;
  });

  await group('sql/028, and what came after it, has what is asked of it', async () => {
    const files = readdirSync(join(here, '..', '..', '..', 'sql')).filter((f) => f >= '028').sort();
    const sql = files.map((f) => readFileSync(join(here, '..', '..', '..', 'sql', f), 'utf8')).join('\n');
    same(new Set([...everAsked].map((call) => call.split('(')[0])).size, 7, 'every function was called');
    for (const call of everAsked) {
      const [, name, args] = /^(\w+)\((.*)\)$/.exec(call);
      const takes = new RegExp(`FUNCTION trackerapp\\.${name}\\(([^)]*)\\)`).exec(sql)?.[1];
      ok(takes !== undefined && args.split(',').every((a) => takes.includes(a)), `${call} is there, with those arguments`);
    }
    // Each as the last file to define it leaves it (sql/032 has both again).
    const last = (what) => {
      const text = files.map((f) => readFileSync(join(here, '..', '..', '..', 'sql', f), 'utf8')).filter((t) => t.includes(`CREATE OR REPLACE ${what}`)).pop();
      const from = text.indexOf(`CREATE OR REPLACE ${what}`);
      const to = text.indexOf('CREATE OR REPLACE', from + 1);
      return text.slice(from, to < 0 ? undefined : to);
    };
    const forgets = last('FUNCTION trackerapp.trackerapp_forget_index');
    const knows = last('VIEW trackerapp.trackerapp_account_dids');
    for (const table of ALL_TABLES) ok(forgets.includes(`'${table}'`) && knows.includes(`trackerapp.${table}\n`), `${table} is one it knows and forgets`);
  });

  await group('a host that lists no collections of anyone’s', async () => {
    for (const [what, repo, stays] of [
      ['but shows the records', { [`${C}entry`]: [['1', {}]] }, true],
      ['and fails when asked for each', { [`${C}progress`]: () => ({ status: 500 }) }, true],
      ['and has none', {}, false],
    ]) {
      const w = world();
      await w.has(w.ann);
      net.repos.set(w.ann, { ...repo, describe: { status: 200, json: { did: w.ann, collections: [] } } });
      const all = w.accounts.weekly();
      await w.pass(3000);
      await all;
      ok(net.asked.includes(`describeRepo ${w.ann}`) && db.uris('entry').length > 0 === stays, `${what}: the copy ${stays ? 'stays' : 'goes'}`);
    }
  });

  await group('where a restart begins', async () => {
    const kept = () => readFileSync(process.env.CURSOR_FILE, 'utf8');
    let open;
    const work = new Promise((r) => (open = r));
    recordCursor(5, work);
    recordCursor(9);
    recordCursor(12, Promise.reject(new Error('x')));
    await tick();
    await saveCursor(async () => {});
    same(kept(), '5', 'at what still waits');
    open();
    await tick();
    let written;
    const saving = saveCursor(() => new Promise((r) => (written = r)));
    recordCursor(15);
    await tick();
    same(kept(), '5', 'and until the database has it');
    written();
    await saving;
    same(kept(), '12', 'then after what was done with by then');
    const real = fs.writeFileSync;
    try {
      fs.writeFileSync = (file) => {
        real(file, ''); // stopped, or no room left, half way through
        throw new Error('stopped');
      };
      await saveCursor(async () => {});
    } finally {
      fs.writeFileSync = real;
    }
    same(kept(), '12', 'and a stop while it is saved leaves the one before');
  });

  await group('the whole of it, started and stopped', async () => {
    world();
    const cwd = scratch;
    const start = async (file, ...args) => {
      const child = spawn(process.execPath, ['--import', pathToFileURL(here).href, fileURLToPath(`${src}/${file}`), ...args], { cwd, env: { PATH: process.env.PATH, CHECK_INDEX: `${src}/hosts.js`, SUPABASE_URL: 'http://db.invalid', SUPABASE_KEY: 'k', LOG_LEVEL: 'error', JETSTREAM_HOSTS: 'a.invalid,b.invalid', CURSOR_SAVE_INTERVAL_MS: '20', HOLD_MAX_BYTES: '3000' } });
      let out = '';
      child.stdout.on('data', (d) => (out += d));
      child.stderr.on('data', (d) => (out += d));
      await new Promise((r) => child.on('close', r));
      try { return JSON.parse(out.trim().split('\n').at(-1)); } catch { ok(false, `it said ${out}`); return {}; }
    };
    const [got, filled, every, named] = await Promise.all([start('index.js'), start('backfill.js', ANN, BEN), start('backfill.js'), start('backfill.js', '@ann.example')]);
    same([filled.code, filled.uris, filled.told], [0, [uri(ANN, 'entry', '9')], 1], 'the backfill reads an account, notifications and all, and leaves one that is away');
    same(every.uris, [1, 2, 3, 4, 5].map((n) => uri(`did:plc:held${n}`, 'entry', '9')), 'with no name it reads every account there is, however many pages they are');
    same(named.uris, [uri(ANN, 'entry', '9')], 'and one by its handle');
    same([got.code, got.uris], [0, [uri(ANN, 'entry', '1'), uri(ANN, 'entry', '3')]], 'records waiting for a handle when it is stopped are written, those of an account away are not');
    ok(got.urls?.length === 2 && got.urls.every(([url, reads]) => url.includes('/subscribe?wantedCollections=') && !url.includes('cursor=') && reads > 0), 'both hosts, once it knows who is away');
    same(got.stops, ['pause', 'pause', 'pause', 'resume', 'resume'], 'more than it may hold: both hosts wait, one that connects meanwhile too, and go on');
    same(readFileSync(join(cwd, 'tracker-cursor.txt'), 'utf8'), '1003', 'and the cursor is kept');
    same(got.early, '1001', 'at the oldest event that isn’t done with, until it is');
  });
  rmSync(scratch, { recursive: true, force: true });

  console.log(`${passed}/${passed + failed} checks passed`);
  process.exit(failed ? 1 : 0);
}
