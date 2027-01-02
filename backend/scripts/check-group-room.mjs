#!/usr/bin/env node
/**
 * check-group-room: who may start a group on our own group host, and how many
 * (D-73; lib/group-room.js, sql/041, docs/GROUPS.md "Who may start a group").
 *
 *   node scripts/check-group-room.mjs     → exits 0 when all pass
 *
 * No network, no Supabase. First the rule and its words, then what is read and
 * kept, word for word, over a small client kept here. Then the real endpoints,
 * /groups/room, /groups/gate and /groups/rpc, over a database, a group host and
 * somebody's own host in memory. Then sql/041 for real, in PGlite (Postgres in
 * WASM) over sql/001 to 039 with Supabase's roles. PGlite is not in
 * package.json: without it that part says so and is skipped.
 *
 *   npm i --no-save --no-package-lock @electric-sql/pglite
 *   (or PGLITE=<a folder that has node_modules/@electric-sql/pglite>)
 */
import { createRequire } from 'node:module';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HOST = 'https://groups.example';
const SECRET = 'the-gate-s-own-secret';
for (const k of ['GROUP_DAYS', 'FREE_GROUPS', 'SUPPORTER_GROUPS', 'STRIPE_SECRET_KEY']) delete process.env[k];
Object.assign(process.env, {
  ENABLE_SPACES: 'true', ENABLE_GROUPS: 'true', GROUP_HOST_URL: HOST, GROUP_GATE_SECRET: SECRET,
  BASE_URL: 'https://app.example', VERCEL_URL: 'app.example',
});
const require = createRequire(import.meta.url);
const SQL = join(dirname(fileURLToPath(import.meta.url)), '../../sql');

let checks = 0;
let failures = 0;
const ok = (cond, what) => { checks++; if (!cond) { failures++; console.error(`  ✗ ${what}`); } };
const same = (got, want, what) => ok(JSON.stringify(got) === JSON.stringify(want), `${what}\n      expected ${JSON.stringify(want)}\n      got      ${JSON.stringify(got)}`);
const group = async (name, fn) => {
  const before = failures;
  try { await fn(); } catch (e) { failures++; console.error(`  ✗ ${name} threw: ${e.stack || e}`); }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`);
};
const fails = async (p) => { try { await p; return null; } catch (e) { return e; } };
const quiet = async (fn) => {
  const kept = { log: console.log, warn: console.warn, error: console.error };
  const said = [];
  for (const k of Object.keys(kept)) console[k] = (...a) => said.push(a.join(' '));
  try { return { out: await fn(), said }; } finally { Object.assign(console, kept); }
};

const ANN = 'did:plc:annannannannannannannann';
const BEN = 'did:plc:benbenbenbenbenbenbenben';
const G = (n) => `did:plc:group${String(n).padStart(19, 'a')}`;
const R = await quiet(() => require('../lib/group-room.js')).then((r) => r.out);
const RULE = { days: 7, free: 1, supporters: 5 };

/* ── The rule ────────────────────────────────────────────────────────────── */

await group('the numbers: 7 days, 1 and 5, and the server’s own settings over them', () => {
  same(R.groupRule({}), RULE, 'unset');
  same(R.groupRule({ GROUP_DAYS: '0', FREE_GROUPS: '2', SUPPORTER_GROUPS: ' 10 ' }), { days: 0, free: 2, supporters: 10 }, 'set');
  same(R.groupRule({ GROUP_DAYS: 'none', FREE_GROUPS: '-1', SUPPORTER_GROUPS: '' }), RULE, 'not a number is not a setting');
});

await group('who may, and what stands in the way', () => {
  const may = (o) => { const d = R.decide({ days: 0, groups: 0, supporter: false, stopped: false, ...o }, RULE); return [d.may, d.reason]; };
  same(may({}), [false, 'days'], 'a new account');
  same(may({ days: 6 }), [false, 'days'], 'the sixth day');
  same(may({ days: 7 }), [true, null], 'the seventh');
  same(may({ days: 300, groups: 1 }), [false, 'full'], 'one is the most without support');
  same(may({ days: 2, groups: 1 }), [false, 'full'], 'and that is what is said first');
  same(may({ supporter: true }), [true, null], 'a supporter on the first day');
  same(may({ supporter: true, groups: 4 }), [true, null], 'their fifth');
  same(may({ supporter: true, groups: 5 }), [false, 'full'], 'not a sixth');
  same(may({ days: 300, groups: 3 }), [false, 'full'], 'support that ended: three stay, no fourth');
  same(may({ supporter: true, stopped: true }), [false, 'stopped'], 'an account a moderator stopped, whoever they are');
  const d = R.decide({ days: 40, groups: 0, supporter: false, stopped: false }, RULE);
  same([d.days, d.daysNeeded, d.groups, d.most, d.supporter], [7, 7, 0, 1, false], 'the days say no more than the rule asks');
});

await group('a refusal in words', () => {
  const words = (o, supporterMost = 5) => R.refusalWords({ ...R.decide({ days: 0, groups: 0, supporter: false, stopped: false, ...o }, RULE), supporterMost });
  same(words({ days: 4 }), 'You can start a group here once you’ve logged on 7 different days in Ethogram. So far that’s 4. Supporters of Ethogram don’t wait.', 'days');
  same(words({ days: 4 }, null), 'You can start a group here once you’ve logged on 7 different days in Ethogram. So far that’s 4.', 'where nobody can support it, it isn’t offered');
  same(words({ groups: 1 }), 'You’ve started a group here, and one is the most you can have. Deleting a group makes room. Supporters of Ethogram can have 5.', 'one');
  same(words({ groups: 3 }, null), 'You’ve started 3 groups here, and one is the most you can have. Deleting a group makes room.', 'three, after support ended');
  same(words({ groups: 5, supporter: true }), 'You’ve started 5 groups here, and 5 is the most you can have. Deleting a group makes room.', 'a supporter’s five');
  same(words({ stopped: true }), 'You can’t start a group here.', 'a stopped account isn’t told why');
  const none = { ...R.decide({ days: 9, groups: 0, supporter: false, stopped: false }, { ...RULE, free: 0 }), supporterMost: 5 };
  same(R.refusalWords(none), 'Supporters of Ethogram can start groups here.', 'none at all without support, if it is ever set so');
});

/* ── What is asked, and when ─────────────────────────────────────────────── */

/** A store in memory. `there` says which of the groups are still on the host. */
function memory({ days = 0, groups = [], stopped = false, supports = false, there = {} } = {}) {
  const s = { groups: [...groups], asked: [], forgot: [] };
  return Object.assign(s, {
    read: async () => ({ days, groups: [...s.groups], stopped }),
    supports: async () => supports,
    there: async (g) => { s.asked.push(g); return g in there ? there[g] : true; },
    forget: async (did, gone) => { s.forgot.push(...gone); s.groups = s.groups.filter((g) => !gone.includes(g)); },
  });
}
const ask = (store, more = {}) => R.roomFor(ANN, { store, rule: RULE, payable: true, ...more });

await group('a group that was deleted makes room, asked of the host only when it matters', async () => {
  let s = memory({ days: 9 });
  ok((await ask(s)).may && !s.asked.length, 'nothing started: nobody is asked');
  s = memory({ days: 9, groups: [G(1)], there: { [G(1)]: false } });
  same([(await ask(s)).may, s.forgot, s.groups], [true, [G(1)], []], 'deleted: room again, and no longer counted');
  s = memory({ days: 9, groups: [G(1)] });
  const full = await ask(s);
  same([full.may, full.reason, full.groups, s.forgot], [false, 'full', 1, []], 'still there');
  s = memory({ supports: true, groups: [G(1), G(2), G(3)] });
  same([(await ask(s)).may, s.asked], [true, []], 'a supporter with room to spare');
  s = memory({ supports: true, groups: [1, 2, 3, 4, 5].map(G), there: { [G(2)]: false, [G(4)]: false } });
  same([(await ask(s)).may, s.forgot], [true, [G(2), G(4)]], 'a supporter whose two are gone');
  s = memory({ days: 2, groups: [G(1)], there: { [G(1)]: false } });
  const days = await ask(s);
  same([days.reason, days.groups], ['days', 0], 'deleted, and the days still to come');
});

await group('a host that doesn’t say is no answer, unless it makes no difference', async () => {
  let e = await fails(ask(memory({ days: 9, groups: [G(1)], there: { [G(1)]: null } })));
  same([e?.status, e?.error], [503, R.GROUP_ROOM_READ_FAILED], 'not told there is no room, and not let in');
  same((await ask(memory({ days: 9, groups: [G(1), G(2)], there: { [G(1)]: null } }))).reason, 'full', 'one is surely there, and one is the most');
  e = await fails(ask(memory({ supports: true, groups: [1, 2, 3, 4, 5].map(G), there: { [G(3)]: null } })));
  same(e?.error, R.GROUP_ROOM_READ_FAILED, 'four surely there of five');
  const s = memory({ days: 9, groups: [G(1)], there: { [G(1)]: false } });
  s.forget = async () => { throw new Error('down'); };
  const { out, said } = await quiet(() => ask(s));
  ok(out.may && said.length === 1 && !said[0].includes('did:'), 'a row that couldn’t be dropped is no reason to refuse, and the log names nobody');
});

await group('a move begun again is the same group', async () => {
  const s = memory({ days: 9, groups: [G(1)] });
  ok((await ask(s, { moving: G(1) })).may, 'the one being moved isn’t counted against itself');
  same((await ask(s, { moving: G(2) })).reason, 'full', 'another is');
  same((await ask(memory({ days: 2 }), { moving: G(2) })).reason, 'days', 'bringing one here is starting one');
});

await group('support is named only where it can be had', async () => {
  same((await ask(memory())).supporterMost, 5, 'where it can');
  same((await ask(memory(), { payable: false })).supporterMost, null, 'where it can’t');
});

/* ── What is read and kept ───────────────────────────────────────────────── */

/** A Supabase client that keeps what it was asked. */
function client({ rpc = { data: { days: 3, groups: [G(1)], stopped: false }, error: null }, error = null } = {}) {
  const asked = [];
  const chain = (line) => new Proxy({}, {
    get: (_, k) => (k === 'then' ? (done) => { asked.push(line); done({ data: null, error }); } : (...a) => chain([...line, [k, ...a]])),
  });
  return { asked, getClient: () => ({ rpc: async (...a) => { asked.push(a); return rpc; }, from: (t) => chain([t]) }) };
}

await group('the calls, word for word, and a failed one is thrown', async () => {
  const c = client();
  const s = R.liveStore({ hostUrl: HOST, getClient: c.getClient });
  same(await s.read(ANN), { days: 3, groups: [G(1)], stopped: false }, 'the function’s answer');
  await s.forget(ANN, [G(1)]);
  await s.keep(ANN, G(2));
  same(c.asked[0], ['trackerapp_group_room', { p_did: ANN }], 'read');
  same(c.asked[1], ['trackerapp_group_starts', ['delete'], ['eq', 'did', ANN], ['in', 'group_did', [G(1)]]], 'forgotten: theirs alone');
  const [table, [verb, row, how]] = c.asked[2];
  same([table, verb, row.group_did, row.did, how], ['trackerapp_group_starts', 'upsert', G(2), ANN, { onConflict: 'group_did' }], 'kept, over whoever started it before');
  ok(Math.abs(Date.parse(row.started_at) - Date.now()) < 5000, 'and when');
  for (const [what, rpc] of [['an error', { data: null, error: { message: 'no such function' } }], ['nothing', { data: null, error: null }], ['something else', { data: { days: '3' }, error: null }]]) {
    same((await fails(R.liveStore({ getClient: client({ rpc }).getClient }).read(ANN)))?.error, R.GROUP_ROOM_READ_FAILED, `${what} is no answer`);
  }
  same((await fails(R.liveStore({ getClient: () => null }).read(ANN)))?.status, 503, 'no database');
  same((await fails(R.liveStore({ getClient: client({ error: { message: 'x' } }).getClient }).keep(ANN, G(1))))?.status, 503, 'a start that couldn’t be kept');
});

await group('is a group still on the host?', async () => {
  const there = (answer) => R.liveStore({ hostUrl: HOST, fetchHost: async (url) => { same(String(url), `${HOST}/xrpc/com.atproto.sync.getRepoStatus?did=${encodeURIComponent(G(1))}`, 'asked'); return answer(); } }).there(G(1));
  const json = (body, status = 200) => () => new Response(typeof body === 'string' ? body : JSON.stringify(body), { status });
  same(await there(json({ did: G(1), active: true })), true, 'up');
  same(await there(json({ did: G(1), active: false, status: 'takendown' })), true, 'taken down is still there');
  same(await there(json({ error: 'RepoNotFound', message: 'no repo' }, 400)), false, 'deleted');
  same(await there(json({ error: 'InternalServerError' }, 500)), null, 'a host in trouble');
  same(await there(json('<html>', 502)), null, 'a proxy’s page');
  same(await there(json({ error: 'RepoNotFound' }, 200)), null, 'an answer that makes no sense');
  same(await there(() => { throw new Error('refused'); }), null, 'no host');
  same(await R.liveStore({}).there(G(1)), null, 'no host set');
});

/* ── The endpoints ───────────────────────────────────────────────────────── */

const world = { days: 0, starts: new Map(), stopped: new Set(), gone: new Set(), supporters: new Set(), down: false, made: 0, asked: [], refuse: null };
const json = (body, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
const { handler } = (await quiet(() => {
  Object.assign(require('../lib/hosts.js'), {
    publicFetch: async (input) => {
      const url = new URL(input);
      world.asked.push(url.pathname.split('/').at(-1));
      if (url.pathname.endsWith('describeServer')) return json({ did: 'did:web:groups.example', availableUserDomains: ['.example'] });
      const did = url.searchParams.get('did');
      return world.gone.has(did) ? json({ error: 'RepoNotFound' }, 400) : json({ did, active: true });
    },
  });
  require('../lib/supporters.js').readSupport = async (did) => {
    if (world.down) throw Object.assign(new Error('down'), { code: 'SUPPORTER_READ_FAILED' });
    return { rows: [], supporter: { active: world.supporters.has(did) } };
  };
  require('../lib/supabase.js').getSupabaseClient = () => ({
    rpc: async (fn, { p_did }) => (world.down ? { data: null, error: { message: 'down' } } : {
      data: { days: world.days, groups: [...world.starts].filter(([, d]) => d === p_did).map(([g]) => g), stopped: world.stopped.has(p_did) }, error: null,
    }),
    from: () => ({
      upsert: async (row) => (world.keepFails ? { error: { message: 'down' } } : (world.starts.set(row.group_did, row.did), { error: null })),
      delete: () => ({ eq: () => ({ in: async (_, groups) => (groups.forEach((g) => world.starts.delete(g)), { error: null }) }) }),
    }),
  });
  require('../lib/oauth-storage.js').frontendSessionStore.validateWithDetails = async (t) => ({ userDid: { 'ann-token': ANN, 'ben-token': BEN }[t] ?? null, error: null });
  require('../lib/oauth-client.js').restoreSession = async () => ({
    fetchHandler: async (path, init) => {
      world.asked.push({ path, proxy: new Headers(init.headers).get('atproto-proxy') });
      if (world.refuse) return json(world.refuse, 400);
      return json({ did: G(`m${++world.made}`), meta: '', members: '' });
    },
  });
  return { handler: require('../api/groups/[action].js') };
})).out;

async function call(action, { body = null, token = 'ann-token' } = {}) {
  const res = { statusCode: 200, headers: {}, setHeader() {} };
  res.status = (code) => Object.assign(res, { statusCode: code });
  res.json = (b) => Object.assign(res, { body: b });
  world.asked.length = 0;
  const { said } = await quiet(() => handler({ method: body ? 'POST' : 'GET', query: { action }, headers: token ? { authorization: `Bearer ${token}` } : {}, body }, res));
  return { status: res.statusCode, ...res.body, said };
}
const start = (token) => call('rpc', { token, body: { method: 'org.atgrp.internal.createGroup', input: { handle: 'run-club.example', displayName: 'Run Club' } } });

await group('/groups/room says how far along you are, to you alone', async () => {
  world.days = 4;
  const r = await call('room');
  same([r.status, r.data], [200, { may: false, reason: 'days', days: 4, daysNeeded: 7, groups: 0, most: 1, supporter: false, supporterMost: null }], 'four days in');
  same((await call('room', { token: 'nobody' })).status, 401, 'nobody signed in');
  world.down = true;
  const down = await call('room');
  same([down.status, down.code], [503, R.GROUP_ROOM_READ_FAILED], 'no answer is said as none');
  world.down = false;
});

await group('New group: no group is asked for until there is room, and each one made is counted', async () => {
  world.days = 6;
  let r = await start();
  same([r.status, r.code, world.made], [403, 'NoGroupRoom', 0], 'six days');
  ok(/So far that’s 6\./.test(r.error), r.error);
  ok(!world.asked.some((a) => a.path), 'their host is never asked');
  world.days = 7;
  r = await start();
  same([r.status, r.data?.did, [...world.starts]], [200, G('m1'), [[G('m1'), ANN]]], 'seven');
  same(world.asked.find((a) => a.path)?.proxy, 'did:web:groups.example#atgrp', 'through their own host to ours');
  r = await start();
  same([r.status, r.code, world.made], [403, 'NoGroupRoom', 1], 'a second');
  world.gone.add(G('m1'));
  r = await start();
  same([r.status, [...world.starts.keys()]], [200, [G('m2')]], 'after deleting the first');
  world.supporters.add(BEN);
  world.days = 0;
  for (let i = 0; i < 5; i++) same((await start('ben-token')).status, 200, `a supporter’s ${i + 1}`);
  r = await start('ben-token');
  same([r.status, r.code], [403, 'NoGroupRoom'], 'a supporter’s sixth');
  ok(/5 is the most/.test(r.error), r.error);
});

await group('a group the host refused isn’t counted, and one that couldn’t be counted is still theirs', async () => {
  world.starts.clear();
  world.days = 9;
  world.refuse = { error: 'HandleTaken', message: 'taken' };
  let r = await start();
  same([r.status, r.code, world.starts.size], [400, 'HandleTaken', 0], 'refused');
  world.refuse = null;
  world.keepFails = true;
  r = await start();
  same([r.status, world.starts.size], [200, 0], 'made, not counted');
  ok(r.said.some((l) => /not counted/.test(l)) && !r.said.some((l) => l.includes(ANN)), 'the log says so, and not whose');
  world.keepFails = false;
  world.down = true;
  r = await start();
  same([r.status, r.code], [503, R.GROUP_ROOM_READ_FAILED], 'and with the database down none is started');
  world.down = false;
});

await group('the gate asks with its own secret, and with nothing else', async () => {
  world.starts.clear();
  world.days = 3;
  const gate = (body, token = SECRET) => call('gate', { body, token });
  let r = await gate({ did: ANN });
  same([r.status, r.data.may, r.data.reason], [200, false, 'days'], 'asked about someone');
  ok(/7 different days/.test(r.data.message) && Object.keys(r.data).length === 3, 'the words, and no more');
  world.days = 7;
  same((await gate({ did: ANN })).data, { may: true }, 'there is room');
  same([(await gate({ did: ANN, group: G(7) })).data, world.starts.get(G(7))], [{ kept: true }, ANN], 'one it let through');
  same((await gate({ did: ANN })).data.reason, 'full', 'is counted');
  same((await gate({ did: ANN, moving: G(7) })).data, { may: true }, 'and a move of it begun again is not');
  for (const token of ['ann-token', `${SECRET}x`, SECRET.slice(1), '', null]) same((await gate({ did: ANN, group: G(8) }, token)).status, 401, `not with ${token}`);
  ok(!world.starts.has(G(8)), 'nor does it write anything');
  for (const body of [{}, { did: 'ann' }, { did: ANN, group: 'x' }, { did: ANN, moving: 5 }, { did: [ANN] }]) same((await gate(body)).status, 400, JSON.stringify(body));
  const secret = process.env.GROUP_GATE_SECRET;
  delete process.env.GROUP_GATE_SECRET;
  for (const token of ['undefined', '', SECRET]) same((await gate({ did: ANN }, token)).status, 503, 'no secret set: no gate');
  process.env.GROUP_GATE_SECRET = secret;
  same((await call('gate', { token: SECRET })).status, 405, 'only as a POST');
});

/* ── sql/041 itself ──────────────────────────────────────────────────────── */

async function findPGlite() {
  for (const from of [process.env.PGLITE && join(resolve(process.env.PGLITE), 'x.js'), import.meta.url].filter(Boolean)) {
    try {
      const entry = createRequire(from).resolve('@electric-sql/pglite');
      return await import(pathToFileURL(existsSync(entry.replace(/\.cjs$/, '.js')) ? entry.replace(/\.cjs$/, '.js') : entry));
    } catch { /* not here */ }
  }
  return null;
}
const lib = await findPGlite();
if (!lib) {
  console.log('sql/041 was NOT run here: PGlite isn\'t installed (npm i --no-save --no-package-lock @electric-sql/pglite).');
} else {
  const FILES = readdirSync(SQL).filter((f) => /^\d{3}_[a-z0-9_]+\.sql$/.test(f)).sort();
  const FILE = FILES.find((f) => f.startsWith('041_'));
  const db = new lib.PGlite();
  await db.exec(`
    CREATE ROLE anon NOLOGIN; CREATE ROLE authenticated NOLOGIN; CREATE ROLE service_role NOLOGIN BYPASSRLS;
    CREATE ROLE project_owner NOLOGIN CREATEROLE BYPASSRLS;
    GRANT anon, authenticated, service_role TO project_owner;
    GRANT CREATE ON DATABASE postgres TO project_owner;
    SET ROLE project_owner;
    CREATE SCHEMA trackerapp;
    GRANT USAGE ON SCHEMA trackerapp TO anon, authenticated, service_role;
    ALTER DEFAULT PRIVILEGES IN SCHEMA trackerapp GRANT ALL ON TABLES TO anon, authenticated, service_role;
    ALTER DEFAULT PRIVILEGES IN SCHEMA trackerapp GRANT ALL ON ROUTINES TO anon, authenticated, service_role;
  `);
  for (const f of FILES.filter((x) => x < '041')) await db.exec(readFileSync(join(SQL, f), 'utf8'));
  const q = async (sql, params) => (await db.query(sql, params)).rows;
  const room = async (did) => (await q('SELECT trackerapp.trackerapp_group_room($1) AS r', [did]))[0].r;
  // As jetstream-consumer writes one: its own mapping, upserted whole by `uri`.
  const { buildRow } = await import('../../jetstream-consumer/src/mapper.js');
  const { BY_NSID } = await import('../../jetstream-consumer/src/collections.js');
  const log = (did, n, { createdAt = '2020-01-01T00:00:00Z', indexedAt = null, ...more } = {}) => {
    const record = { tracker: `at://${did}/app.ethogram.number/1`, trackerKind: 'number', date: createdAt, value: 1, createdAt, ...more };
    const row = { ...buildRow(BY_NSID.get('app.ethogram.entry'), { did, commit: { rkey: String(n), cid: `c${n}`, record } }).row, ...(indexedAt && { indexed_at: indexedAt }) };
    const cols = Object.keys(row);
    ok(!cols.includes('first_seen_at'), 'the consumer leaves first_seen_at to the database');
    return db.query(`INSERT INTO trackerapp.trackerapp_entry_records (${cols.join(', ')}) VALUES (${cols.map((_, i) => `$${i + 1}`).join(', ')})
      ON CONFLICT (uri) DO UPDATE SET ${cols.filter((c) => c !== 'uri').map((c) => `${c} = EXCLUDED.${c}`).join(', ')}`, Object.values(row));
  };
  const seenOn = (did, n, day) => db.query('UPDATE trackerapp.trackerapp_entry_records SET first_seen_at = $1 WHERE uri = $2', [day, `at://${did}/app.ethogram.entry/${n}`]);

  await group('sql/041: what was indexed before it keeps the day it was indexed', async () => {
    await log(BEN, 1, { indexedAt: '2026-12-29T10:00:00Z' });
    await log(BEN, 2, { indexedAt: '2026-12-30T10:00:00Z' });
    await db.exec(readFileSync(join(SQL, FILE), 'utf8'));
    same(await room(BEN), { days: 2, groups: [], stopped: false }, 'two days');
    await log(BEN, 3);
    await db.exec(readFileSync(join(SQL, FILE), 'utf8'));
    same((await room(BEN)).days, 3, 'and run again it changes nothing');
  });

  await group('sql/041: a day is when the log reached us, whatever the record says', async () => {
    for (let i = 0; i < 200; i++) await log(ANN, i, { createdAt: new Date(Date.UTC(2026, 0, 1 + i)).toISOString() });
    same((await room(ANN)).days, 1, 'two hundred backdated logs written today');
    await log(ANN, 0, { value: 2, indexedAt: '2030-01-01T00:00:00Z' });
    same((await room(ANN)).days, 1, 'nor does editing one on another day make a day');
    await seenOn(ANN, 1, '2026-12-25T23:59:00Z');
    await seenOn(ANN, 2, '2026-12-26T00:01:00Z');
    await seenOn(ANN, 3, '2026-12-26T12:00:00Z');
    same((await room(ANN)).days, 3, 'days in UTC');
    await log(ANN, 900, { backfill: true });
    await seenOn(ANN, 900, '2026-11-11T12:00:00Z');
    same((await room(ANN)).days, 3, 'imported history isn’t a day');
    same((await room('did:plc:nobody')), { days: 0, groups: [], stopped: false }, 'someone it never heard of');
  });

  await group('sql/041: the groups someone started, and a stop that stands', async () => {
    await db.query(`INSERT INTO trackerapp.trackerapp_group_starts (group_did, did, started_at) VALUES ($1, $3, '2027-01-02'), ($2, $3, '2027-01-01')`, [G(1), G(2), ANN]);
    same((await room(ANN)).groups, [G(2), G(1)], 'the oldest first');
    same((await room(BEN)).groups, [], 'nobody else’s');
    const act = (action, more = '') => db.query(`INSERT INTO trackerapp.trackerapp_moderation_actions (action, subject_type, subject_did, actor_did) VALUES ($1, 'account', $2, 'did:plc:mod')${more}`, [action, ANN]);
    await act('limit');
    same((await room(ANN)).stopped, false, 'kept off feeds is not stopped');
    await db.query(`UPDATE trackerapp.trackerapp_moderation_actions SET lifted_at = NOW()`);
    await act('stop');
    same((await room(ANN)).stopped, true, 'stopped');
    await db.query(`UPDATE trackerapp.trackerapp_moderation_actions SET lifted_at = NOW()`);
    same((await room(ANN)).stopped, false, 'and lifted again');
  });

  await group('sql/041: the list and the function are the server’s alone', async () => {
    for (const role of ['anon', 'authenticated', 'service_role']) {
      const mine = role === 'service_role';
      await db.exec(`SET ROLE ${role}`);
      const list = await fails(db.query('SELECT * FROM trackerapp.trackerapp_group_starts'));
      const fn = await fails(db.query(`SELECT trackerapp.trackerapp_group_room('${ANN}')`));
      const dids = await fails(db.query('SELECT * FROM trackerapp.trackerapp_account_dids'));
      await db.exec('RESET ROLE; SET ROLE project_owner');
      same([!list, !fn, !dids], [mine, mine, mine], role);
    }
    const [{ n }] = await q(`SELECT count(*)::int AS n FROM trackerapp.trackerapp_account_dids WHERE did = $1`, [ANN]);
    ok(n > 2, 'whoever started a group is an account we hold something of');
  });
  await db.close();
}

console.log(failures ? `\n${failures} of ${checks} failed` : `\n${checks} checks passed`);
process.exit(failures ? 1 : 0);
