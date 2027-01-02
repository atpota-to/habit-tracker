#!/usr/bin/env node
/**
 * check-invites: supporter status earned by inviting friends (sql/042, D-78;
 * docs/SUPPORTERS.md "Earned by inviting friends").
 *
 *   node scripts/check-invites.mjs     → exits 0 when all pass
 *
 * No network, no Supabase. First what the server makes of the answer
 * (lib/invites.js), of the months as support (lib/supporters.js) and the status
 * endpoint carrying both. Then sql/042 for real, in PGlite (Postgres in WASM)
 * over every migration with Supabase's roles: who counts and who doesn't, each
 * step given once, what waits for another support to end, and deleting either
 * side. PGlite is not in package.json: without it that part says so and is
 * skipped.
 *
 *   npm i --no-save --no-package-lock @electric-sql/pglite
 */
import { createRequire } from 'node:module';
import Module from 'node:module';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const require = createRequire(import.meta.url);
const SQL = join(dirname(fileURLToPath(import.meta.url)), '../../sql');
const I = require('../lib/invites.js');
const S = require('../lib/supporters.js');

const ANN = 'did:plc:annannannannannannannann';
const BEN = 'did:plc:benbenbenbenbenbenbenben';
const DAY = 86400_000;
const NOW = Date.parse('2027-01-20T12:00:00Z');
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

/* ── The server's side ───────────────────────────────────────────────────── */

await group('the steps: three friends for three months, ten for a year', () => {
  same(I.STEPS, [{ friends: 3, months: 3 }, { friends: 10, months: 12 }], 'the two steps');
  ok(I.DAYS === 3, 'a friend logs on three days');
});

await group('the answer, and every way there is none', async () => {
  const raw = { joined: 4, counted: 3, given: 3, until: '2027-04-20T12:00:00+00:00', waiting: null, granted: true, friends: [{ did: BEN, state: 'counted' }, { did: ANN, state: 'odd' }, null] };
  same(I.invitesOf(raw), { steps: I.STEPS, days: 3, joined: 4, counted: 3, given: 3, until: '2027-04-20T12:00:00.000Z', waiting: null, granted: true, friends: [{ did: BEN, state: 'counted' }] }, 'as the apps get it');
  for (const bad of [null, undefined, 'x', [], {}, { counted: 'three' }]) ok(I.invitesOf(bad) === null, `no answer from ${JSON.stringify(bad)}`);

  const asked = [];
  const client = (answer) => () => ({ rpc: async (name, args) => { asked.push([name, args]); return answer(); } });
  ok((await I.readInvites(ANN, { getClient: client(() => ({ data: raw, error: null })) })).counted === 3, 'read');
  same(asked, [['trackerapp_invites', { p_did: ANN, p_steps: I.STEPS, p_days: 3 }]], 'asked for the one account, with the steps');
  for (const code of I.NO_SUCH_FUNCTION) {
    const { out, said } = await quiet(() => I.readInvites(ANN, { getClient: client(() => ({ data: null, error: { code, message: 'no function' } })) }));
    ok(out === null && !said.length, `before sql/042 (${code}): nothing, quietly`);
  }
  const { out, said } = await quiet(() => I.readInvites(ANN, { getClient: client(() => ({ data: null, error: { code: '08006', message: 'down' } })) }));
  ok(out === null && said.length === 1 && !said[0].includes(ANN), 'a failed read: nothing, said in the log without who');
  ok((await quiet(() => I.readInvites(ANN, { getClient: () => { throw new Error('no client'); } }))).out === null, 'a client that throws: nothing');
  ok(await I.readInvites(ANN, { getClient: () => null }) === null && await I.readInvites(null) === null, 'no database, or nobody: nothing');
});

const earned = (more = {}) => ({ provider: 'invites', external_id: `${ANN}/3`, did: ANN, state: 'active', tier: 'invites', counts: true, expires_at: at(60), will_renew: false, signed_at: at(-30), updated_at: at(-30), ...more });

await group('the months are support like any other, bill nothing, and end on their date', () => {
  const u = (rows) => S.supporterUnion(rows, NOW);
  same(u([earned()]), { active: true, tier: 'invites', source: 'invites', sources: ['invites'], endedAt: null }, 'while they run');
  same(u([earned({ expires_at: at(-5) })]), { active: false, tier: 'invites', source: 'invites', sources: [], endedAt: at(-5) }, 'after: ended on the date, so the 30 days start there');
  const stripe = { provider: 'stripe', external_id: 'sub_1', did: ANN, state: 'active', tier: 'monthly', counts: true, customer_ref: 'cus_1', signed_at: at(-1), updated_at: at(-90) };
  same(u([earned(), stripe]).sources, ['stripe', 'invites'], 'a plan begun meanwhile is named first');
  ok(u([earned(), stripe]).source === 'stripe', 'and is the one they can manage');
  same(S.billingOf([earned()], NOW), [], 'nothing to bill');
  ok(!S.isAdmin([earned({ tier: 'admin' })]), 'never an admin');
  let threw = null;
  try { S.toRow({ provider: 'invites', externalId: `${ANN}/3`, did: ANN, state: 'active' }); } catch (e) { threw = e; }
  ok(threw && /provider/.test(threw.message), "no payment's event can write them");
});

await group('the status carries them, and reads the rows again when it gave something', async () => {
  const file = require.resolve('../api/stripe/status.js');
  const load = (stubs) => {
    const real = Module._load;
    Module._load = function (id, parent, ...rest) {
      if (parent && parent.filename === file && id in stubs) return stubs[id];
      return real.call(this, id, parent, ...rest);
    };
    delete require.cache[file];
    try { return require(file); } finally { Module._load = real; delete require.cache[file]; }
  };
  const ask = async ({ invites, rows = [null], did = ANN }) => {
    const reads = [];
    const handler = load({
      '../../lib/oauth-storage': { frontendSessionStore: { validateWithDetails: async () => ({ userDid: did, error: did ? null : 'expired' }) } },
      '../../lib/stripe': {
        getSupporter: async () => { const r = rows[Math.min(reads.length, rows.length - 1)]; reads.push(r); if (r instanceof Error) throw r; return r; },
        isStripeReady: () => false, planPrices: async () => null, SUPPORTER_READ_FAILED: S.SUPPORTER_READ_FAILED,
      },
      '../../lib/invites': { readInvites: async () => { if (invites instanceof Error) throw invites; return invites; } },
    });
    const res = { statusCode: 200, body: null, setHeader() {}, status(c) { this.statusCode = c; return this; }, json(b) { this.body = b; return this; }, end() { return this; } };
    await quiet(() => handler({ method: 'GET', headers: { authorization: 'Bearer t' } }, res));
    return { res, reads: reads.length };
  };
  const answer = (more) => ({ steps: I.STEPS, days: 3, joined: 1, counted: 1, given: null, until: null, waiting: null, granted: false, friends: [], ...more });
  let r = await ask({ invites: answer() });
  ok(r.res.statusCode === 200 && r.res.body.invites.counted === 1 && r.res.body.supporter === null && r.reads === 1, 'the answer, and one read of the rows');
  const on = { active: true, tier: 'invites', source: 'invites', sources: ['invites'], endedAt: null, billing: [], admin: false };
  r = await ask({ invites: answer({ counted: 3, given: 3, until: at(90), granted: true }), rows: [null, on] });
  ok(r.reads === 2 && r.res.body.supporter.active && r.res.body.supporter.source === 'invites', 'just given: a supporter in the same answer');
  r = await ask({ invites: null });
  ok(r.res.statusCode === 200 && r.res.body.invites === null, "couldn't be said: null, and the status stands");
  r = await ask({ invites: new Error('x') });
  ok(r.res.statusCode === 200 && r.res.body.invites === null, 'a read that throws: the same');
  r = await ask({ invites: answer(), rows: [Object.assign(new Error('down'), { code: S.SUPPORTER_READ_FAILED })] });
  ok(r.res.statusCode === 503 && !('invites' in r.res.body), "the rows couldn't be read: still a 503");
  r = await ask({ invites: answer(), did: null });
  ok(r.res.statusCode !== 200 && !('invites' in r.res.body), 'no session: nothing');
});

/* ── sql/042 for real ────────────────────────────────────────────────────── */

async function findPGlite() {
  for (const dir of [join(SQL, '../backend'), join(SQL, '..')]) {
    const at = resolve(dir, 'node_modules/@electric-sql/pglite/dist/index.js');
    if (existsSync(at)) return import(pathToFileURL(at).href);
  }
  return null;
}
const lib = await findPGlite();

if (!lib) console.log('sql/042 was NOT run here: PGlite isn\'t installed (npm i --no-save --no-package-lock @electric-sql/pglite).');
else {
  const FILES = readdirSync(SQL).filter((f) => /^\d{3}_[a-z0-9_]+\.sql$/.test(f)).sort();
  const OWN = FILES.find((f) => f.startsWith('042_'));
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
    ALTER DEFAULT PRIVILEGES IN SCHEMA trackerapp GRANT ALL ON SEQUENCES TO anon, authenticated, service_role;
    CREATE TABLE public.membership_tiers (
      user_did TEXT PRIMARY KEY, tier TEXT NOT NULL, source TEXT, stripe_customer_id TEXT, stripe_subscription_id TEXT, event_created BIGINT,
      updated_at TIMESTAMPTZ NOT NULL DEFAULT now(), payment_state TEXT NOT NULL DEFAULT 'current');
    ALTER TABLE public.membership_tiers ENABLE ROW LEVEL SECURITY;`);
  for (const f of FILES) { try { await db.exec(readFileSync(join(SQL, f), 'utf8')); } catch (e) { throw new Error(`${f}: ${e.message}`); } }
  const q = async (sql, params) => (await db.query(sql, params)).rows;
  const ago = (days) => new Date(Date.now() - days * DAY).toISOString();
  const day = (days) => ago(days).slice(0, 10);
  const person = (n) => `did:plc:${n.toLowerCase().replace(/[^a-z]/g, '').padEnd(24, 'x').slice(0, 24)}`;
  const NS = 'app.ethogram';

  /** Someone who accepted the terms `here` days ago, and what they did since. */
  const join_ = async (name, { by = null, here = 10, said = here, tracker = true, days = [], auto = false, backfill = false, late = 0, edited = null } = {}) => {
    const did = person(name);
    const rec = (coll, rkey, more) => ({ did, handle: `${name}.example`, collection: `${NS}.${coll}`, type: coll, cid: `c-${rkey}`, uri: `at://${did}/${NS}.${coll}/${rkey}`, created_at: ago(here), record: '{}', ...more });
    const put = (table, row) => db.query(`INSERT INTO trackerapp.${table} (${Object.keys(row).join(', ')}) VALUES (${Object.keys(row).map((_, i) => `$${i + 1}`).join(', ')})`, Object.values(row));
    if (here != null) await put('trackerapp_terms_acceptances', { did, version: 1, policy_date: 'x', client: 'web', accepted_at: ago(here) });
    if (by) await put('trackerapp_referral_records', rec('referral', 'self', { referrer_did: person(by), indexed_at: ago(said), created_at: ago(said ?? 1) }));
    if (tracker) await put('trackerapp_tracker_records', rec('number', 'run', { kind: 'number', name: 'Run', visibility: 'public' }));
    for (const [i, d] of days.entries()) {
      await put('trackerapp_entry_records', rec('entry', `e${i}`, { tracker_uri: `at://${did}/${NS}.number/run`, tracker_kind: 'number', entry_date: day(d + late), value: 1, auto, backfill, visibility: 'public', first_seen_at: ago(d), indexed_at: ago(edited ?? d) }));
    }
    return did;
  };
  const invites = async (name) => {
    await db.exec('SET ROLE service_role');
    try { return (await q('SELECT trackerapp.trackerapp_invites($1, $2::jsonb, $3) AS r', [person(name), JSON.stringify(I.STEPS), I.DAYS]))[0].r; } finally { await db.exec('SET ROLE project_owner'); }
  };
  const states = (r) => Object.fromEntries(r.friends.map((f) => [f.did.slice(8).replace(/x+$/, ''), f.state]));
  const rows = (name) => q(`SELECT external_id, state, tier, expires_at, will_renew FROM trackerapp.trackerapp_supporter_entitlements WHERE provider = 'invites' AND did = $1 ORDER BY external_id`, [person(name)]);
  const months = (date) => Math.round((new Date(date) - Date.now()) / DAY);
  const badge = async (name) => (await q('SELECT status FROM trackerapp.trackerapp_supporters WHERE did = $1', [person(name)])).length === 1;

  await group('who counts, and who doesn\'t', async () => {
    await join_('ann', { here: 40 });
    await join_('good', { by: 'ann', days: [9, 5, 1] });
    await join_('twodays', { by: 'ann', days: [9, 5] });
    await join_('oneday', { by: 'ann', days: [5, 5, 5, 5] });
    await join_('typedin', { by: 'ann', days: [9, 5, 1], late: 6 });
    await join_('counted', { by: 'ann', days: [9, 5, 1], auto: true });
    await join_('imported', { by: 'ann', days: [9, 5, 1], backfill: true });
    await join_('notracker', { by: 'ann', days: [9, 5, 1], tracker: false });
    await join_('older', { by: 'ann', here: 60, said: 5, days: [9, 5, 1] });
    await join_('said', { by: 'ann', here: 39, said: 20, days: [19, 18, 17] });
    await join_('unsigned', { by: 'ann', here: null, said: 5, days: [4, 3, 2] });
    await join_('ofsomeone', { by: 'bob', days: [9, 5, 1] });
    const r = await invites('ann');
    const s = states(r);
    for (const [name, want] of Object.entries({ good: 'counted', twodays: 'started', oneday: 'started', typedin: 'started', counted: 'started', imported: 'started', notracker: 'started', older: 'before', said: 'before', unsigned: 'started' })) ok(s[name] === want, `${name}: ${want} (${s[name]})`);
    ok(!('ofsomeone' in s), 'someone else\'s friend isn\'t theirs');
    ok(r.counted === 1 && r.joined === 10 && r.given === null && r.until === null && !r.granted && r.waiting === null, `one counts of ten, and nothing is earned yet: ${JSON.stringify({ ...r, friends: 0 })}`);
    ok(!(await rows('ann')).length && !(await badge('ann')), 'no months and no badge');
  });

  await group('a log edited later keeps its day', async () => {
    await join_('zoe', { here: 40 });
    await join_('edits', { by: 'zoe', days: [9, 5, 1], edited: 0 });
    await join_('allatonce', { by: 'zoe', days: [0, 0, 0], edited: 0 });
    const s = states(await invites('zoe'));
    ok(s.edits === 'counted' && s.allatonce === 'started', `three days all corrected today: still three days; three logs today: one (${JSON.stringify(s)})`);
  });

  await group('nobody can invite themselves, or trade', async () => {
    const eve = await join_('eve', { here: 30, by: 'eve', days: [9, 5, 1] });
    ok((await invites('eve')).joined === 0 && eve, 'themselves: not even joined');
    await join_('fay', { here: 20, by: 'gil', days: [9, 5, 1] });
    await join_('gil', { here: 25, by: 'fay', days: [9, 5, 1] });
    ok((await invites('gil')).counted === 1, 'the later of the two counts for the earlier');
    ok((await invites('fay')).counted === 0, 'never the other way');
  });

  await group('three friends: three months, once, and the badge', async () => {
    await join_('second', { by: 'ann', days: [8, 6, 2] });
    ok((await invites('ann')).granted === false, 'two: nothing');
    await join_('third', { by: 'ann', days: [8, 6, 2] });
    const r = await invites('ann');
    ok(r.granted && r.counted === 3 && r.given === 3 && months(r.until) >= 89 && months(r.until) <= 92, `three: three months from today (${months(r.until)} days)`);
    ok(await badge('ann'), 'the badge');
    const again = await invites('ann');
    ok(!again.granted && again.until === r.until && (await rows('ann')).length === 1, 'asked again: nothing more');
    await db.query(`DELETE FROM trackerapp.trackerapp_entry_records WHERE did = $1`, [person('second')]);
    ok((await invites('ann')).counted === 3, 'a friend who stops and deletes their logs has still counted');
    await db.query(`UPDATE trackerapp.trackerapp_supporter_entitlements SET expires_at = NOW() - INTERVAL '3 days' WHERE provider = 'invites' AND did = $1`, [person('ann')]);
    const over = await invites('ann');
    ok(!over.granted && over.until === null && over.given === 3 && !(await badge('ann')), 'once over, the same three give nothing again');
  });

  await group('ten friends: a year from then', async () => {
    for (const n of 'defghij') await join_(`more${n}`, { by: 'ann', days: [8, 6, 2] });
    const r = await invites('ann');
    ok(r.counted === 10 && r.granted && r.given === 10 && months(r.until) >= 364 && months(r.until) <= 366, `a year (${months(r.until)} days)`);
    ok((await rows('ann')).length === 2 && !(await invites('ann')).granted, 'once');
    await join_('hal', { here: 40 });
    for (const n of 'abcdefghij') await join_(`hals${n}`, { by: 'hal', days: [8, 6, 2] });
    const h = await invites('hal');
    ok(h.given === 10 && (await rows('hal')).length === 1 && !(await invites('hal')).granted, 'ten at once: the year alone, and never the three months after it');
  });

  await group('another support: it waits, and begins once that has ended', async () => {
    await join_('ida', { here: 40 });
    for (const n of 'abc') await join_(`idas${n}`, { by: 'ida', days: [8, 6, 2] });
    await db.query(`INSERT INTO trackerapp.trackerapp_supporter_entitlements (provider, external_id, did, state, tier) VALUES ('stripe', 'sub_ida', $1, 'active', 'monthly')`, [person('ida')]);
    let r = await invites('ida');
    ok(r.waiting === 3 && !r.granted && r.given === null && r.until === null && !(await rows('ida')).length, 'a plan: three months waiting');
    await db.query(`UPDATE trackerapp.trackerapp_supporter_entitlements SET state = 'inactive' WHERE external_id = 'sub_ida'`);
    await db.query(`INSERT INTO public.membership_tiers (user_did, tier, source, stripe_subscription_id) VALUES ($1, 'cocoon', 'stripe', 'sub_x')`, [person('ida')]);
    r = await invites('ida');
    ok(r.waiting === 3 && !r.granted, 'a membership of Anisota: the same');
    await db.query(`DELETE FROM public.membership_tiers`);
    r = await invites('ida');
    ok(r.granted && r.waiting === null && months(r.until) >= 89, 'both over: they begin, whole');
  });

  await group('a moderator\'s stop: a stopped friend doesn\'t count, and a stopped account earns nothing', async () => {
    await join_('jan', { here: 40 });
    for (const n of 'abc') await join_(`jans${n}`, { by: 'jan', days: [8, 6, 2] });
    const stop = (name) => db.query(`INSERT INTO trackerapp.trackerapp_moderation_actions (action, subject_type, subject_did, actor_did) VALUES ('stop', 'account', $1, 'did:plc:mod')`, [person(name)]);
    await stop('jansa');
    const r = await invites('jan');
    ok(r.counted === 2 && r.joined === 2 && !r.granted, 'two of the three');
    await db.query('DELETE FROM trackerapp.trackerapp_moderation_actions');
    await stop('jan');
    ok((await invites('jan')).granted === false, 'stopped themselves: nothing given');
    await db.query('DELETE FROM trackerapp.trackerapp_moderation_actions');
    ok((await invites('jan')).granted, 'lifted: given');
  });

  await group('deleting: a friend goes unnamed and still counts, the person who invited goes whole', async () => {
    const before = (await invites('jan')).counted;
    await db.query(`INSERT INTO trackerapp.trackerapp_frontend_sessions (token, user_did, expires_at) VALUES ('f', $1, NOW() + INTERVAL '1 day'), ('j', $2, NOW() + INTERVAL '1 day')`, [person('jansb'), person('jan')]);
    await q('SELECT trackerapp.trackerapp_delete_account($1, $2)', [person('jansb'), 'f']);
    const r = await invites('jan');
    ok(before === 3 && r.counted === 3 && r.joined === 2 && !r.friends.some((f) => f.did === person('jansb')), 'the count holds and nobody is named');
    ok(!(await q(`SELECT 1 FROM trackerapp.trackerapp_invited_friends WHERE friend_did = $1`, [person('jansb')])).length, 'no row names them');
    const gone = (await q('SELECT trackerapp.trackerapp_delete_account($1, $2) AS r', [person('jan'), 'j']))[0].r;
    same(gone.support, [], 'nothing of it is named as billing them');
    ok(!(await q(`SELECT 1 FROM trackerapp.trackerapp_invited_friends WHERE referrer_did = $1`, [person('jan')])).length
      && !(await q(`SELECT 1 FROM trackerapp.trackerapp_supporter_entitlements WHERE external_id LIKE $1`, [`${person('jan')}%`])).length, 'the friends and the months are gone');
  });

  await group('the list and the count are the server\'s alone', async () => {
    for (const role of ['anon', 'authenticated']) {
      await db.exec(`SET ROLE ${role}`);
      for (const sql of ['SELECT * FROM trackerapp.trackerapp_invited_friends', `SELECT trackerapp.trackerapp_invites('${ANN}', '[]'::jsonb, 3)`]) {
        let refused = false;
        try { await q(sql); } catch (e) { refused = /permission denied/.test(e.message); }
        ok(refused, `${role}: ${sql.slice(0, 60)}`);
      }
      await db.exec('SET ROLE project_owner');
    }
    for (const bad of ['', 'ann.example', null]) {
      let refused = false;
      try { await q(`SELECT trackerapp.trackerapp_invites($1, '[]'::jsonb, 3)`, [bad]); } catch (e) { refused = /not a DID/.test(e.message); }
      ok(refused, `"${bad}" is refused`);
    }
    const bad = async (sql) => { try { await q(sql); return false; } catch { return true; } };
    ok(await bad(`INSERT INTO trackerapp.trackerapp_supporter_entitlements (provider, external_id, did, state) VALUES ('invites', '${ANN}/3', '${ANN}', 'active')`), 'months with no end can\'t be written');
  });

  await group('run again, over what is there; and 037 too', async () => {
    const count = async () => (await q('SELECT COUNT(*)::int AS n FROM trackerapp.trackerapp_invited_friends'))[0].n;
    const n = await count();
    for (const f of [OWN, '037_full_access.sql', OWN]) await db.exec(readFileSync(join(SQL, f), 'utf8'));
    ok(n > 20 && await count() === n && await badge('hal'), 'nothing lost');
  });
  await db.close();
}

console.log(failures ? `\n${failures} of ${checks} failed` : `\nAll ${checks} checks passed`);
process.exit(failures ? 1 : 0);
