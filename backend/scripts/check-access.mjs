#!/usr/bin/env node
/**
 * check-access: full access without paying (sql/037, D-55; docs/SUPPORTERS.md
 * "Full access without paying").
 *
 *   node scripts/check-access.mjs     → exits 0 when all pass
 *
 * No network, no Supabase. First what the server makes of a grant and of an
 * Anisota membership (lib/supporters.js), the real endpoint
 * (api/admin/access.js) over a small list kept here, and the two database
 * modules' calls word for word. Then sql/037 for real, in PGlite (Postgres in
 * WASM) over sql/001 to 036 with Supabase's roles, beside a copy of Anisota's
 * own table and without one. PGlite is not in package.json: without it that
 * part says so and is skipped.
 *
 *   npm i --no-save --no-package-lock @electric-sql/pglite
 */
import { createRequire } from 'node:module';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const require = createRequire(import.meta.url);
const SQL = join(dirname(fileURLToPath(import.meta.url)), '../../sql');
const S = require('../lib/supporters.js');
const A = require('../lib/access.js');
const { handleAccess } = require('../api/admin/access.js');

const ANN = 'did:plc:annannannannannannannann';
const BEN = 'did:plc:benbenbenbenbenbenbenben';
const CAT = 'did:plc:catcatcatcatcatcatcatcat';
const DEE = 'did:web:dee.example';
const DAY = 86400_000;
const NOW = Date.parse('2027-01-02T12:00:00Z');
const at = (days) => new Date(NOW + days * DAY).toISOString();

let checks = 0;
let failures = 0;
const ok = (cond, what) => { checks++; if (!cond) { failures++; console.error(`  ✗ ${what}`); } };
const same = (a, b, what) => ok(JSON.stringify(a) === JSON.stringify(b), `${what}: ${JSON.stringify(a)}`);
const group = async (name, fn) => {
  const before = failures;
  try { await fn(); } catch (e) { failures++; console.error(`  ✗ ${name} threw: ${e.stack || e}`); }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`);
};
const quiet = async (fn) => {
  const kept = { log: console.log, warn: console.warn, error: console.error };
  const said = [];
  for (const k of Object.keys(kept)) console[k] = (...a) => said.push(a.join(' '));
  try { return { out: await fn(), said }; } finally { Object.assign(console, kept); }
};
const fails = async (p) => { try { await p; return null; } catch (e) { return e; } };

/* ── What counts ─────────────────────────────────────────────────────────── */

const grant = (more = {}) => ({ provider: 'grant', external_id: ANN, did: ANN, state: 'active', tier: 'member', counts: true, signed_at: at(-3), updated_at: at(-3), ...more });
const member = (more = {}) => S.anisotaRow({ did: ANN, tier: 'cocoon', active: true, changed_at: at(-90), ...more });
const stripe = (more = {}) => ({ provider: 'stripe', external_id: 'sub_1', did: ANN, state: 'active', tier: 'monthly', counts: true, customer_ref: 'cus_1', signed_at: at(-200), updated_at: at(-200), ...more });

await group('a grant and an Anisota membership make a supporter, and bill nothing', () => {
  const u = (rows) => S.supporterUnion(rows, NOW);
  same(u([grant()]), { active: true, tier: 'member', source: 'grant', sources: ['grant'], endedAt: null }, 'a grant');
  same(u([member()]), { active: true, tier: 'cocoon', source: 'anisota', sources: ['anisota'], endedAt: null }, 'a membership');
  same(u([member(), grant({ tier: 'admin' })]), { active: true, tier: 'admin', source: 'grant', sources: ['anisota', 'grant'], endedAt: null }, 'both: the newest of the two');
  same(u([grant(), stripe()]), { active: true, tier: 'monthly', source: 'stripe', sources: ['stripe', 'grant'], endedAt: null }, 'what someone pays for comes first, however old, so they can still change it');
  same(u([grant(), stripe({ state: 'inactive' })]), { active: true, tier: 'member', source: 'grant', sources: ['grant'], endedAt: null }, 'a plan that ended, and a grant that counts');
  same(S.billingOf([grant(), member()], NOW), [], 'nothing to bill');
  same(S.billingOf([grant(), member(), stripe()], NOW).map((b) => b.provider), ['stripe'], 'and the plan that does is still named');
  ok(S.stripeCustomerOf([grant(), member()], NOW) === null, 'no billing portal to open');
  ok(S.anisotaRow(null) === null && S.anisotaRow({ did: null }) === null, 'no membership is no row');
});

await group('taken away, or a membership that ended: support that ended then', () => {
  same(S.supporterUnion([grant({ state: 'revoked', signed_at: at(-2), updated_at: at(-2) })], NOW), { active: false, tier: 'member', source: 'grant', sources: [], endedAt: at(-2) }, 'a grant taken away two days ago');
  same(S.supporterUnion([member({ tier: 'caterpillar', active: false, changed_at: at(-5) })], NOW), { active: false, tier: 'caterpillar', source: 'anisota', sources: [], endedAt: at(-5) }, 'a membership that ended five days ago');
  same(S.supporterUnion([member({ tier: 'caterpillar', active: false, changed_at: at(-5) }), grant()], NOW).endedAt, null, 'nothing has ended while something counts');
});

await group('who may change the list', () => {
  ok(S.isAdmin([grant({ tier: 'admin' })]), 'an admin');
  for (const [rows, what] of [
    [[grant()], 'a member'], [[grant({ tier: 'admin', state: 'revoked' })], 'an admin taken off'], [[grant({ tier: 'admin', did: null })], 'a grant with no account'],
    [[stripe({ tier: 'admin' })], 'a tier called admin on a payment'], [[member({ tier: 'team' })], 'Anisota\'s team'], [[], 'nobody'],
  ]) ok(!S.isAdmin(rows), `not ${what}`);
  let threw = null;
  try { S.toRow({ provider: 'grant', externalId: ANN, did: ANN, state: 'active', tier: 'admin' }); } catch (e) { threw = e; }
  ok(threw && /provider/.test(threw.message), 'no payment event can write a grant');
});

await group('reading support: the membership beside the rows, and what a failed read means', async () => {
  const store = (own, anisota) => ({ forDid: async () => own, anisotaFor: async () => { if (anisota instanceof Error) throw anisota; return anisota; } });
  const down = Object.assign(new Error('down'), { code: S.SUPPORTER_READ_FAILED });
  const read = (own, anisota) => S.readSupport(ANN, { store: store(own, anisota), nowMs: NOW });
  ok((await read([], member())).supporter.source === 'anisota', 'a member with no row of ours');
  ok((await read([], null)).supporter === null, 'neither');
  ok((await fails(read([], down)))?.code === S.SUPPORTER_READ_FAILED, 'not known, and nothing else counts: unknown, never "not a supporter"');
  ok((await fails(read([grant({ state: 'revoked' })], down)))?.code === S.SUPPORTER_READ_FAILED, 'the same with a row that is over');
  ok((await read([stripe()], down)).supporter.active, 'not known, and a plan counts: a supporter all the same');

  const asked = [];
  const client = (answer) => () => ({
    from: (table) => { const q = { select: (c, o) => { asked.push([table, 'select', c, o]); return q; }, eq: (c, v) => { asked.push([table, c, v]); return q; }, order: () => q, limit: () => q, then: (y, n) => Promise.resolve().then(answer).then(y, n) }; return q; },
    rpc: async (name, args) => { asked.push([name, args]); return answer(); },
  });
  const row = await S.liveStore(client(() => ({ data: [{ did: ANN, tier: 'cocoon', active: true, changed_at: at(-90) }], error: null }))).anisotaFor(ANN);
  ok(row.provider === 'anisota' && row.state === 'active' && asked.some((a) => a[0] === 'trackerapp_anisota_members' && a[1] === 'did' && a[2] === ANN), 'asks the view for the one account');
  for (const code of ['PGRST205', '42P01']) ok(await S.liveStore(client(() => ({ data: null, error: { code, message: 'no such table' } }))).anisotaFor(ANN) === null, `before sql/037 (${code}): nobody has it that way`);
  ok((await fails(S.liveStore(client(() => ({ data: null, error: { code: '08006', message: 'x' } }))).anisotaFor(ANN)))?.code === S.SUPPORTER_READ_FAILED, 'any other error is a failed read');

  asked.length = 0;
  ok(await A.setAccess({ did: BEN, role: null, by: ANN }, { getClient: client(() => ({ data: 'ok', error: null })) }) === 'ok', 'a change');
  same(asked, [['trackerapp_set_access', { p_did: BEN, p_role: null, p_by: ANN }]], 'calls the function with its three parameters, and who asks');
  ok(await fails(A.setAccess({ did: BEN, role: null, by: ANN }, { getClient: client(() => ({ data: null, error: null })) })), 'an answer it doesn\'t know is an error, not a yes');
  const list = await A.listPeople({ getClient: client(() => ({ data: [{ did: BEN, tier: 'member' }, { did: ANN, tier: 'admin' }, { did: null, tier: 'admin' }], error: null })) });
  same(list, [{ did: ANN, role: 'admin' }, { did: BEN, role: 'member' }], 'the list: admins first, no row without an account');
  ok(await A.countAnisota({ getClient: client(() => ({ count: 12, error: null })) }) === 12, 'how many through Anisota');
  const { out } = await quiet(() => A.countAnisota({ getClient: client(() => ({ count: null, error: { code: '', message: '' } })) }));
  ok(out === null, 'or that it can\'t be said');
  ok(await A.isAdminNow(ANN, { getClient: client(() => ({ data: [], error: null })) }) === false, 'no row: not an admin');
});

/* ── The endpoint ────────────────────────────────────────────────────────── */

function world() {
  const people = new Map([[ANN, 'admin'], [BEN, 'member']]);
  const w = { people, wrote: [], down: null };
  const up = (name) => { if (w.down === name) throw new Error('database down'); };
  w.deps = {
    validateSession: async (t) => ({ userDid: { ann: ANN, ben: BEN, cat: CAT }[t] || null, error: t === 'down' ? 'SUPABASE_UNAVAILABLE' : null }),
    isAdmin: async (did) => { up('isAdmin'); return people.get(did) === 'admin'; },
    listPeople: async () => { up('list'); return [...people].map(([did, role]) => ({ did, role })); },
    countAnisota: async () => { up('count'); return 12; },
    setAccess: async ({ did, role, by }) => {
      up('set');
      if (people.get(by) !== 'admin') return 'not_admin';
      if (role !== 'admin' && people.get(did) === 'admin' && [...people.values()].filter((r) => r === 'admin').length === 1) return 'last_admin';
      w.wrote.push([did, role, by]);
      if (role) people.set(did, role); else people.delete(did);
      return 'ok';
    },
  };
  return w;
}
async function ask(w, method, token, body) {
  const r = { code: 0, body: null, headers: {} };
  const res = { setHeader: (k, v) => { r.headers[k] = v; }, status: (c) => { r.code = c; return res; }, json: (b) => { r.body = b; return res; }, end: () => res };
  const { said } = await quiet(() => handleAccess({ method, headers: token ? { authorization: `Bearer ${token}` } : {}, body }, res, w.deps));
  return { ...r, said };
}

await group('GET: the list, for an admin alone', async () => {
  const w = world();
  const r = await ask(w, 'GET', 'ann');
  ok(r.code === 200 && r.headers['Cache-Control'] === 'no-store', 'answered, and kept nowhere');
  same(r.body, { success: true, people: [{ did: ANN, role: 'admin' }, { did: BEN, role: 'member' }], anisota: 12 }, 'the people, and how many through Anisota');
  const no = [['ben', 403, 'NOT_ADMIN'], ['cat', 403, 'NOT_ADMIN'], ['gone', 401, 'FRONTEND_SESSION_INVALID'], [null, 401, 'FRONTEND_SESSION_INVALID'], ['down', 503, 'UNAVAILABLE']];
  for (const [token, code, error] of no) {
    for (const method of ['GET', 'POST']) {
      const x = await ask(w, method, token, { did: CAT, role: 'admin' });
      ok(x.code === code && x.body.error === error && !('people' in x.body), `${method} as ${token}: ${x.code} ${x.body.error}, and no list`);
    }
  }
  ok(!w.wrote.length, 'and nobody was added');
  ok((await ask(w, 'DELETE', 'ann')).code === 405 && (await ask(w, 'OPTIONS', null)).code === 200, 'no other method');
  w.down = 'count';
  ok((await ask(w, 'GET', 'ann')).body.anisota === null, 'the count not known: the list all the same');
  for (const part of ['isAdmin', 'list']) { w.down = part; ok((await ask(w, 'GET', 'ann')).code === 503, `${part} not answered: 503, never an empty list`); }
});

await group('POST: add, change, take away', async () => {
  const w = world();
  let r = await ask(w, 'POST', 'ann', { did: CAT, role: 'member' });
  ok(r.code === 200 && r.body.people.some((p) => p.did === CAT && p.role === 'member'), 'added, and the answer is the list as it now stands');
  ok(r.said.some((l) => l.includes(CAT) && l.includes(ANN)), 'who did it is in the server\'s log');
  r = await ask(w, 'POST', 'ann', { did: BEN, role: 'admin' });
  ok(r.body.people.filter((p) => p.role === 'admin').length === 2, 'a member made an admin');
  r = await ask(w, 'POST', 'ben', { did: ANN, role: null });
  ok(r.code === 200 && !r.body.people.some((p) => p.did === ANN), 'who can then take another off');
  ok((await ask(w, 'POST', 'ann', { did: ANN, role: 'admin' })).code === 403, 'and the one taken off can\'t put themselves back');
  for (const role of [null, 'member']) {
    const x = await ask(w, 'POST', 'ben', { did: BEN, role });
    ok(x.code === 409 && x.body.error === 'LAST_ADMIN' && w.people.get(BEN) === 'admin', `the last admin stays (${role})`);
  }
  const before = w.wrote.length;
  for (const did of ['cat.example', '', null, 5, 'did:', `did:plc:${'a'.repeat(300)}`, "did:plc:x' OR 1=1", ['did:plc:x']]) ok((await ask(w, 'POST', 'ben', { did, role: 'member' })).body.error === 'BAD_DID', `refused: ${JSON.stringify(did)?.slice(0, 30)}`);
  for (const body of [{ did: CAT }, { did: CAT, role: 'owner' }, { did: CAT, role: '' }, { did: CAT, role: ['admin'] }]) ok((await ask(w, 'POST', 'ben', body)).body.error === 'BAD_ROLE', `refused: ${JSON.stringify(body)}`);
  ok((await ask(w, 'POST', 'ben', 'x')).body.error === 'BAD_DID' && w.wrote.length === before, 'and nothing written by any of them');
  ok((await ask(w, 'POST', 'ben', { did: DEE, role: 'member' })).code === 200, 'a did:web is an account too');
  w.down = 'set';
  ok((await ask(w, 'POST', 'ben', { did: CAT, role: null })).code === 503, 'a write that didn\'t answer: 503');
});

/* ── sql/037 for real ────────────────────────────────────────────────────── */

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

if (!lib) console.log('sql/037 was NOT run here: PGlite isn\'t installed (npm i --no-save --no-package-lock @electric-sql/pglite).');
else {
  const FILES = readdirSync(SQL).filter((f) => /^\d{3}_[a-z0-9_]+\.sql$/.test(f)).sort();
  const text = (f) => readFileSync(join(SQL, f), 'utf8');
  const OWN = '037_full_access.sql';
  // Anisota's table as its own migrations leave it (anisota-cocoon, 010 and 015), without what 037 doesn't read.
  const ANISOTA = `
    CREATE TABLE public.membership_tiers (
      user_did TEXT PRIMARY KEY, tier TEXT NOT NULL CHECK (tier IN ('caterpillar', 'cocoon', 'moth', 'lepidopterist', 'team', 'none')),
      source TEXT, stripe_customer_id TEXT, stripe_subscription_id TEXT, event_created BIGINT,
      updated_at TIMESTAMPTZ NOT NULL DEFAULT now(), payment_state TEXT NOT NULL DEFAULT 'current');
    ALTER TABLE public.membership_tiers ENABLE ROW LEVEL SECURITY;`;
  const project = async ({ anisota = true, until = null } = {}) => {
    const db = new lib.PGlite();
    await db.exec(`
      CREATE ROLE anon NOLOGIN; CREATE ROLE authenticated NOLOGIN; CREATE ROLE service_role NOLOGIN BYPASSRLS;
      CREATE ROLE project_owner NOLOGIN CREATEROLE BYPASSRLS;
      GRANT anon, authenticated, service_role TO project_owner;
      GRANT CREATE ON DATABASE postgres TO project_owner; GRANT CREATE ON SCHEMA public TO project_owner;
      SET ROLE project_owner;
      CREATE SCHEMA trackerapp;
      GRANT USAGE ON SCHEMA trackerapp TO anon, authenticated, service_role;
      ALTER DEFAULT PRIVILEGES IN SCHEMA trackerapp GRANT ALL ON TABLES TO anon, authenticated, service_role;
      ALTER DEFAULT PRIVILEGES IN SCHEMA trackerapp GRANT ALL ON ROUTINES TO anon, authenticated, service_role;
      ALTER DEFAULT PRIVILEGES IN SCHEMA trackerapp GRANT ALL ON SEQUENCES TO anon, authenticated, service_role;`);
    if (anisota) await db.exec(ANISOTA);
    for (const f of FILES.filter((x) => !until || x < until)) { try { await db.exec(text(f)); } catch (e) { throw new Error(`${f}: ${e.message}`); } }
    return db;
  };
  const q = async (db, sql, params) => (await db.query(sql, params)).rows;
  const set = async (db, ...args) => (await q(db, `SELECT trackerapp.trackerapp_set_access(${args.map((_, i) => `$${i + 1}`).join(', ')}) AS r`, args))[0].r;
  const pay = (db, did, tier, more = {}) => db.query('INSERT INTO public.membership_tiers (user_did, tier, source, stripe_subscription_id, event_created, payment_state) VALUES ($1, $2, $3, $4, $5, $6)',
    [did, tier, more.source || 'stripe', more.sub === undefined ? `sub_${did.slice(8, 11)}` : more.sub, more.event === undefined ? 1_790_000_000 : more.event, more.payment || 'current']);
  const here = (db, did, how = 'settings') => how === 'settings'
    ? db.query(`INSERT INTO trackerapp.trackerapp_graph_settings (did, collection, uri) VALUES ($1, 'app.ethogram.preferences', $2)`, [did, `at://${did}/app.ethogram.preferences/self`])
    : db.query(`INSERT INTO trackerapp.trackerapp_tracker_records (did, collection, type, uri, created_at, record, kind, name, visibility) VALUES ($1, 'app.ethogram.number', 'number', $2, NOW(), '{}', 'number', 'Run', 'public')`, [did, `at://${did}/app.ethogram.number/run`]);
  const shown = async (db, role = 'anon') => { await db.exec(`SET ROLE ${role}`); try { return (await q(db, 'SELECT did, status FROM trackerapp.trackerapp_supporters ORDER BY did')).map((r) => `${r.did} ${r.status}`).join(', '); } finally { await db.exec('SET ROLE project_owner'); } };
  const pub = (...dids) => [...dids].sort().map((d) => `${d} active`).join(', ');

  await group('sql/037: the badge lists who has full access, once they are here, and says no more', async () => {
    const db = await project();
    ok(await shown(db) === '', 'nobody to begin with');
    ok(await set(db, ANN, 'admin') === 'ok' && await set(db, BEN, 'member', ANN) === 'ok', 'the first admin by hand, the next from the app');
    await pay(db, CAT, 'cocoon');
    await pay(db, DEE, 'lepidopterist');
    ok(await shown(db) === '', 'none of them has been here: anyone may read this view, so it names nobody yet');
    await here(db, ANN);
    await here(db, BEN, 'tracker');
    await here(db, CAT);
    ok(await shown(db) === pub(ANN, BEN, CAT) && await shown(db, 'authenticated') === pub(ANN, BEN, CAT), `those who are (${await shown(db)})`);
    ok((await q(db, `SELECT column_name AS c FROM information_schema.columns WHERE table_schema = 'trackerapp' AND table_name = 'trackerapp_supporters' ORDER BY ordinal_position`)).map((r) => r.c).join() === 'did,status', 'two columns still: never which way');
    // Someone who pays as well, and someone who only pays, here or not (027's rule).
    await db.query(`INSERT INTO trackerapp.trackerapp_supporter_entitlements (provider, external_id, did, state, tier) VALUES ('stripe', 'sub_x', $1, 'active', 'monthly'), ('stripe', 'sub_y', 'did:plc:payer', 'active', 'yearly'), ('stripe', 'sub_z', 'did:plc:lapsed', 'inactive', 'yearly')`, [ANN]);
    ok(await shown(db) === pub(ANN, BEN, CAT, 'did:plc:payer'), `once each, and 027's rule for who pays (${await shown(db)})`);
    await set(db, BEN, null, ANN);
    await db.query(`UPDATE public.membership_tiers SET tier = 'caterpillar', event_created = 1790000100 WHERE user_did = $1`, [CAT]);
    ok(await shown(db) === pub(ANN, 'did:plc:payer'), 'taken away, and a membership that ended: both go at once');
    await db.close();
  });

  await group('sql/037: who Anisota\'s members are is its own table\'s word, and the server\'s alone', async () => {
    const db = await project();
    const tiers = ['cocoon', 'moth', 'lepidopterist', 'team', 'caterpillar', 'none'];
    for (const t of tiers) await pay(db, `did:plc:${t}`, t, { sub: null, source: 'list', event: null });
    await pay(db, 'did:plc:retrying', 'cocoon', { payment: 'past_due' });
    await pay(db, 'did:plc:ended', 'caterpillar', { event: 1_798_000_000 });
    const rows = await q(db, 'SELECT did, tier, active, changed_at FROM trackerapp.trackerapp_anisota_members ORDER BY did');
    same(rows.filter((r) => r.active).map((r) => r.did.slice(8)).sort(), ['cocoon', 'lepidopterist', 'moth', 'retrying', 'team'], 'the four paid tiers, one whose payment is being retried among them');
    same(rows.filter((r) => !r.active).map((r) => r.did.slice(8)), ['ended'], 'of the rest, only one who once paid');
    ok(new Date(rows.find((r) => r.did === 'did:plc:ended').changed_at).getTime() === 1_798_000_000_000, 'ended when Stripe said so');
    ok(rows.every((r) => r.changed_at), 'every one with a date');
    for (const role of ['anon', 'authenticated']) {
      await db.exec(`SET ROLE ${role}`);
      for (const t of ['trackerapp.trackerapp_anisota_members', 'trackerapp.trackerapp_supporter_entitlements', 'public.membership_tiers']) ok(/permission denied/.test((await fails(db.query(`SELECT * FROM ${t}`)))?.message || ''), `${role} can't read ${t}`);
      ok(/permission denied/.test((await fails(db.query(`SELECT trackerapp.trackerapp_set_access($1, 'admin')`, [CAT])))?.message || ''), `${role} can't give themselves access`);
      ok(/permission denied|cannot insert|cannot delete/.test((await fails(db.query(`INSERT INTO trackerapp.trackerapp_supporters VALUES ($1, 'active')`, [CAT])))?.message || ''), `${role} can't write the badge`);
      await db.exec('SET ROLE project_owner');
    }
    await db.exec('SET ROLE service_role');
    ok((await q(db, `SELECT count(*)::int AS n FROM trackerapp.trackerapp_anisota_members WHERE active`))[0].n === 5 && await set(db, ANN, 'admin') === 'ok', 'the server\'s key reads the members and changes the list');
    ok(/permission denied/.test((await fails(db.query(`DELETE FROM public.membership_tiers`)))?.message || ''), '(this check\'s server key has no right of its own to Anisota\'s table, so the view is what lets it read)');
    await db.exec('SET ROLE project_owner');
    await db.close();
  });

  await group('sql/037: giving, taking away, and the last admin', async () => {
    const db = await project();
    const row = async (did) => (await q(db, `SELECT did, state, tier, signed_at, created_at FROM trackerapp.trackerapp_supporter_entitlements WHERE provider = 'grant' AND external_id = $1`, [did]))[0];
    ok(await set(db, BEN, 'member', ANN) === 'not_admin' && !(await row(BEN)), 'nobody who isn\'t an admin may add anyone, with no admins at all either');
    ok(await set(db, ANN, 'admin') === 'ok' && (await row(ANN)).tier === 'admin' && (await row(ANN)).did === ANN, 'the first, by hand');
    ok(await set(db, ANN, 'member', ANN) === 'last_admin' && await set(db, ANN, null, ANN) === 'last_admin' && await set(db, ANN, null) === 'last_admin' && (await row(ANN)).tier === 'admin', 'the only admin stays one, asked from the app or by hand');
    ok(await set(db, BEN, 'member', ANN) === 'ok' && await set(db, CAT, 'member', BEN) === 'not_admin', 'a member may not add anyone');
    const first = await row(BEN);
    await set(db, BEN, 'member', ANN);
    ok(String((await row(BEN)).signed_at) === String(first.signed_at), 'given again what they have: nothing changes');
    ok(await set(db, BEN, 'admin', ANN) === 'ok' && await set(db, ANN, null, BEN) === 'ok', 'with a second admin, the first can go');
    ok((await row(ANN)).state === 'revoked' && (await row(ANN)).did === ANN, 'kept as ended, so the 30 days can be counted');
    ok(await set(db, BEN, null, ANN) === 'not_admin', 'and has no say any more');
    ok(await set(db, CAT, null, BEN) === 'ok' && !(await row(CAT)), 'taking away what nobody gave is nothing');
    ok(await set(db, ANN, 'member', BEN) === 'ok' && (await row(ANN)).state === 'active' && (await row(ANN)).tier === 'member', 'given back');
    for (const bad of ['dame.example', 'did:', 'did:plc:', '', null, 'did:plc:x y']) ok(/not a DID/.test((await fails(set(db, bad, 'member')))?.message || ''), `"${bad}" is refused`);
    ok(/not a role/.test((await fails(set(db, CAT, 'owner')))?.message || ''), 'a role it doesn\'t know is refused');
    const E = 'INSERT INTO trackerapp.trackerapp_supporter_entitlements (provider, external_id, did, state, tier) VALUES';
    for (const [values, what] of [[`('grant', 'dame.example', 'dame.example', 'active', 'admin')`, 'a handle typed by hand'], [`('grant', 'did:plc:x', 'did:plc:x', 'active', 'owner')`, 'another role'], [`('grant', 'did:plc:x', 'did:plc:x', 'active', NULL)`, 'no role'], [`('paypal', '1', 'did:plc:x', 'active', NULL)`, 'another provider']]) ok(/violates check constraint/.test((await fails(db.query(`${E} ${values}`)))?.message || ''), `${what} is refused by the table too`);
    await db.close();
  });

  await group('sql/037: Delete account takes what was given, and it is nothing that bills', async () => {
    const db = await project();
    await set(db, ANN, 'admin');
    await set(db, BEN, 'member');
    await pay(db, ANN, 'cocoon');
    for (const did of [ANN, BEN]) { await here(db, did); await db.query(`INSERT INTO trackerapp.trackerapp_frontend_sessions (token, user_did, expires_at) VALUES ($1, $2, '2036-01-01')`, [`t-${did}`, did]); }
    await db.query(`INSERT INTO trackerapp.trackerapp_supporter_entitlements (provider, external_id, did, state, tier) VALUES ('stripe', 'sub_x', $1, 'active', 'monthly')`, [ANN]);
    const r = (await q(db, `SELECT trackerapp.trackerapp_delete_account($1, $2) AS r`, [ANN, `t-${ANN}`]))[0].r;
    same(r.support.map((x) => x.provider), ['stripe'], 'the answer names the plan to cancel and nothing else');
    ok(!JSON.stringify(await q(db, 'SELECT * FROM trackerapp.trackerapp_supporter_entitlements')).includes(ANN), 'no row names the account');
    ok(await shown(db) === pub(BEN), 'the badge goes, a live Anisota membership or not');
    ok((await q(db, 'SELECT tier FROM public.membership_tiers WHERE user_did = $1', [ANN]))[0].tier === 'cocoon', 'which is Anisota\'s, and stays');
    ok(await set(db, ANN, 'admin') === 'ok', 'and the list, with nobody to change it, is begun again by hand');
    await db.close();
  });

  await group('sql/037: run again, over what was there, and with no Anisota beside it', async () => {
    const db = await project({ until: '037' });
    await db.query(`INSERT INTO trackerapp.trackerapp_supporter_entitlements (provider, external_id, did, state, tier) VALUES ('stripe', 'sub_y', 'did:plc:payer', 'active', 'yearly')`);
    const was = await shown(db);
    ok(was === pub('did:plc:payer') && /check constraint/.test((await fails(db.query(`INSERT INTO trackerapp.trackerapp_supporter_entitlements (provider, external_id, did, state, tier) VALUES ('grant', $1, $1, 'active', 'admin')`, [ANN])))?.message || ''), '(before it: no grant can be kept)');
    await pay(db, CAT, 'cocoon');
    await here(db, CAT);
    for (let i = 0; i < 3; i++) await db.exec(text(OWN));
    ok(await shown(db) === pub(CAT, 'did:plc:payer'), 'the supporters there were, and Anisota\'s');
    await set(db, ANN, 'admin');
    await here(db, ANN);
    await db.exec(text(OWN));
    ok(await shown(db) === pub(ANN, CAT, 'did:plc:payer'), 'run again with someone on the list: the same');
    await db.close();

    const alone = await project({ anisota: false });
    await set(alone, ANN, 'admin');
    await here(alone, ANN);
    ok(await shown(alone) === pub(ANN) && (await q(alone, 'SELECT * FROM trackerapp.trackerapp_anisota_members')).length === 0, 'without Anisota\'s table: the view is empty and the rest works');
    await alone.exec(`${ANISOTA}`);
    await pay(alone, CAT, 'cocoon');
    await here(alone, CAT);
    await alone.exec(text(OWN));
    ok(await shown(alone) === pub(ANN, CAT), 'the table made later, and this run again: its members count');
    await alone.close();
  });
}

console.log(`\n${checks - failures}/${checks} checks passed`);
process.exit(failures ? 1 : 0);
