#!/usr/bin/env node
/**
 * check-usage: how much the app is used, for its admins (D-71; sql/040).
 *
 *   node scripts/check-usage.mjs     → exits 0 when all pass
 *
 * No network, no Supabase. First lib/usage.js (the zone the days run in, an
 * open counted once a day and never in a launch's way, what the read makes of
 * a failure) and the real endpoint (api/admin/usage.js). Then sql/040 for
 * real, in PGlite (Postgres in WASM) over every file before it, with every
 * figure worked out by hand. PGlite is not in package.json: without it that
 * part says so and is skipped.
 *
 *   npm i --no-save --no-package-lock @electric-sql/pglite
 */
import { createRequire } from 'node:module';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { isDeepStrictEqual } from 'node:util';

const require = createRequire(import.meta.url);
const SQL = join(dirname(fileURLToPath(import.meta.url)), '../../sql');
const U = require('../lib/usage.js');
const { TtlCache } = require('../lib/ttl-cache.js');
const { handleUsage } = require('../api/admin/usage.js');

const ANN = 'did:plc:annannannannannannannann';
const BEN = 'did:plc:benbenbenbenbenbenbenben';
const CAT = 'did:plc:catcatcatcatcatcatcatcat';

let checks = 0;
let failures = 0;
const ok = (cond, what) => { checks++; if (!cond) { failures++; console.error(`  ✗ ${what}`); } };
const same = (a, b, what) => ok(isDeepStrictEqual(a, b), `${what}\n      got  ${JSON.stringify(a)}\n      want ${JSON.stringify(b)}`);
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

/* ── lib/usage.js ────────────────────────────────────────────────────────── */

/** A Supabase client whose every rpc answers `answer(name, args)`. */
function fake(answer) {
  const asked = [];
  const db = { rpc: (name, args) => ({ abortSignal: async (signal) => { asked.push([name, args, signal instanceof AbortSignal]); return answer(name, args); } }) };
  return { asked, getClient: () => db };
}

await group('the zone the days run in', async () => {
  ok(U.usageTimeZone({}) === 'America/New_York' && U.usageTimeZone({ USAGE_TIME_ZONE: ' ' }) === U.ZONE, 'Eastern time without one');
  ok(U.usageTimeZone({ USAGE_TIME_ZONE: ' Europe/London ' }) === 'Europe/London' && U.usageTimeZone({ USAGE_TIME_ZONE: 'UTC' }) === 'UTC', 'a zone by its name');
  for (const bad of ['Mars/Olympus', '+05:00', '-5', "UTC'; DROP"]) {
    const { out, said } = await quiet(() => U.usageTimeZone({ USAGE_TIME_ZONE: bad }));
    ok(out === U.ZONE && said.length === 1, `${bad} isn't one: Eastern time, and the log says so`);
  }
  const at = new Date('2027-01-02T03:30:00Z');
  same([U.dayIn('UTC', at), U.dayIn('America/New_York', at), U.dayIn('Asia/Tokyo', new Date('2027-01-02T20:00:00Z'))], ['2027-01-02', '2027-01-01', '2027-01-03'], 'a day in a zone');
});

await group('an open is counted once a day, and never in a launch’s way', async () => {
  const at = (iso) => new Date(iso);
  const cache = new TtlCache({ ttlMs: 1e9 });
  const env = { USAGE_TIME_ZONE: 'America/New_York' };
  const db = fake(() => ({ data: true, error: null }));
  const see = (iso, did = ANN) => U.noteSeen(did, { getClient: db.getClient, now: at(iso), cache, env });
  await see('2027-01-02T15:00:00Z');
  await see('2027-01-02T20:00:00Z');
  await see('2027-01-03T03:00:00Z'); // still the 2nd in New York
  same(db.asked, [['trackerapp_seen', { p_did: ANN, p_tz: 'America/New_York' }, true]], 'asked once for the day, with a limit on the wait');
  await see('2027-01-03T06:00:00Z');
  await see('2027-01-03T06:00:00Z', BEN);
  same(db.asked.map((a) => a[1].p_did), [ANN, ANN, BEN], 'again the next day, and for someone else');

  for (const [what, answer, again] of [
    ['before sql/040', () => ({ data: null, error: { code: 'PGRST202', message: 'no function' } }), 1],
    ['an error', () => ({ data: null, error: { code: '57014', message: 'timed out' } }), 2],
    ['no answer', () => { throw new Error('aborted'); }, 2],
  ]) {
    const broken = fake(answer);
    const own = new TtlCache({ ttlMs: 1e9 });
    const { out } = await quiet(async () => {
      const one = await U.noteSeen(ANN, { getClient: broken.getClient, cache: own, env });
      const two = await U.noteSeen(ANN, { getClient: broken.getClient, cache: own, env });
      return [one, two];
    });
    ok(out.every((x) => x === undefined) && broken.asked.length === again, `${what}: nothing thrown, asked ${again} time(s) of two (${broken.asked.length})`);
  }
  ok(await U.noteSeen(ANN, { getClient: () => null, cache: new TtlCache({ ttlMs: 1 }) }) === undefined, 'no database: nothing');
});

await group('the read: one function, kept a minute, and what a failure is called', async () => {
  const answer = { today: '2027-01-02', day: [], week: [], month: [], totals: {}, top: {} };
  const db = fake(() => ({ data: answer, error: null }));
  const cache = new TtlCache({ ttlMs: 1e9 });
  const got = await U.readUsage({ getClient: db.getClient, cache, env: {} });
  same(got, { timeZone: U.ZONE, ...answer }, 'the answer with its zone');
  await U.readUsage({ getClient: db.getClient, cache, env: {} });
  same(db.asked, [['trackerapp_usage', { p_tz: U.ZONE, p_from: U.FIRST_DAY, p_top: U.TOP }, true]], 'asked once in a minute');
  const why = async (reply) => (await fails(U.readUsage({ getClient: typeof reply === 'function' ? fake(reply).getClient : () => null, cache: new TtlCache({ ttlMs: 1 }), env: {} })))?.code;
  same([await why(() => ({ error: { code: 'PGRST202' } })), await why(() => ({ error: { code: '42883' } }))], ['NOT_SET_UP', 'NOT_SET_UP'], 'before sql/040');
  same([await why(() => ({ error: { code: '57014' } })), await why(() => ({ data: null, error: null })), await why(() => ({ data: {}, error: null })), await why(null)], Array(4).fill('UNAVAILABLE'), 'anything else didn’t answer, and is never an empty dashboard');
});

/* ── The endpoint ────────────────────────────────────────────────────────── */

await group('the endpoint: an admin’s alone, asked at every call', async () => {
  const USAGE = { timeZone: 'UTC', today: '2027-01-02' };
  const read = [];
  const deps = {
    validateSession: async (t) => ({ userDid: { ann: ANN, ben: BEN }[t] || null, error: t === 'down' ? 'SUPABASE_UNAVAILABLE' : null }),
    isAdmin: async (did) => did === ANN,
    readUsage: async () => { read.push(1); return USAGE; },
  };
  const ask = async (method, token, more = {}) => {
    const r = { code: 0, body: null, headers: {} };
    const res = { setHeader: (k, v) => { r.headers[k] = v; }, status: (c) => { r.code = c; return res; }, json: (b) => { r.body = b; return res; }, end: () => res };
    await quiet(() => handleUsage({ method, headers: token ? { authorization: `Bearer ${token}` } : {} }, res, { ...deps, ...more }));
    return r;
  };
  const refused = [await ask('GET', null), await ask('GET', 'old'), await ask('GET', 'down'), await ask('GET', 'ben'), await ask('POST', 'ann')];
  same(refused.map((r) => [r.code, r.body.error]), [[401, 'FRONTEND_SESSION_INVALID'], [401, 'FRONTEND_SESSION_INVALID'], [503, 'UNAVAILABLE'], [403, 'NOT_ADMIN'], [405, 'METHOD_NOT_ALLOWED']], 'refused, and why');
  ok(read.length === 0, 'and nothing was read for any of them');
  const good = await ask('GET', 'ann');
  same([good.code, good.body, good.headers['Cache-Control']], [200, { success: true, usage: USAGE }, 'no-store'], 'an admin: the whole answer, kept by nobody on the way');
  ok((await ask('OPTIONS', null)).code === 200, 'a preflight');
  for (const [code, want] of [['NOT_SET_UP', 'NOT_SET_UP'], ['UNAVAILABLE', 'UNAVAILABLE'], [undefined, 'UNAVAILABLE']]) {
    const r = await ask('GET', 'ann', { readUsage: async () => { throw Object.assign(new Error('x'), { code }); } });
    same([r.code, r.body], [503, { success: false, error: want }], `a read that failed (${code})`);
  }
  ok((await ask('GET', 'ann', { isAdmin: async () => { throw new Error('down'); } })).code === 503, 'who is an admin couldn’t be asked: nobody is let in');
});

/* ── sql/040, for real ───────────────────────────────────────────────────── */

async function findPGlite() {
  for (const from of [process.env.PGLITE && join(resolve(process.env.PGLITE), 'x.js'), import.meta.url].filter(Boolean)) {
    try {
      const entry = createRequire(from).resolve('@electric-sql/pglite');
      return await import(pathToFileURL(existsSync(entry.replace(/\.cjs$/, '.js')) ? entry.replace(/\.cjs$/, '.js') : entry));
    } catch { /* try the next */ }
  }
  return null;
}
const lib = await findPGlite();
if (!lib) console.log('sql/040 was NOT run here: PGlite isn\'t installed (npm i --no-save --no-package-lock @electric-sql/pglite).');
else {
  const FILES = readdirSync(SQL).filter((f) => /^\d{3}_[a-z0-9_]+\.sql$/.test(f)).sort();
  const FILE_040 = FILES.find((f) => f === '040_usage.sql');
  const sql040 = readFileSync(join(SQL, FILE_040), 'utf8');
  const q = async (db, sql, params) => (await db.query(sql, params)).rows;
  const one = async (db, sql, params) => Object.values((await q(db, sql, params))[0])[0];
  const insert = async (db, table, row) => {
    const cols = Object.keys(row);
    await db.query(`INSERT INTO trackerapp.${table} (${cols.join(', ')}) VALUES (${cols.map((_, i) => `$${i + 1}`).join(', ')})`, cols.map((c) => row[c]));
  };

  // A Supabase project as the migrations find it, up to the file before 040.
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
    ALTER DEFAULT PRIVILEGES IN SCHEMA trackerapp GRANT ALL ON SEQUENCES TO anon, authenticated, service_role;
  `);
  for (const f of FILES) if (f < FILE_040) await db.exec(readFileSync(join(SQL, f), 'utf8'));

  // Every day here is so many days before today, in Eastern time, since the
  // functions ask the clock. Noon, so no zone moves one by accident; today's are
  // its first second, never later than now.
  const todayKey = await one(db, `SELECT (NOW() AT TIME ZONE '${U.ZONE}')::DATE::TEXT`);
  const midnight = await one(db, `SELECT to_char((((NOW() AT TIME ZONE '${U.ZONE}')::DATE + TIME '00:00:01') AT TIME ZONE '${U.ZONE}') AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')`);
  const day = (back) => new Date(Date.parse(`${todayKey}T12:00:00Z`) - back * 86400_000).toISOString().slice(0, 10);
  const noon = (back) => (back ? `${day(back)}T12:00:00Z` : midnight);
  const monday = (key) => { const d = new Date(`${key}T12:00:00Z`); return new Date(d.getTime() - ((d.getUTCDay() + 6) % 7) * 86400_000).toISOString().slice(0, 10); };
  const first = (key) => `${key.slice(0, 7)}-01`;
  const START = { day: (k) => k, week: monday, month: first };
  const UNITS = ['day', 'week', 'month'];
  const session = (did, back = 0, token = `${did}-${back}`) => insert(db, 'trackerapp_frontend_sessions', { token, user_did: did, created_at: noon(back), expires_at: '2100-01-01T00:00:00Z' });
  const opened = async () => Object.fromEntries((await q(db, `SELECT unit || ' ' || start AS k, people FROM trackerapp.trackerapp_usage_opened ORDER BY 1`)).map((r) => [r.k, r.people]));
  const seenRows = () => q(db, `SELECT did, first_day::TEXT, last_day::TEXT FROM trackerapp.trackerapp_account_seen ORDER BY did`);

  await group('applied: everyone already here is not new today', async () => {
    await insert(db, 'trackerapp_terms_acceptances', { did: ANN, version: 1, policy_date: 'x', accepted_at: noon(40) });
    await session(ANN, 3);
    await db.query(`INSERT INTO trackerapp.trackerapp_oauth_sessions (sub, session_data, created_at, updated_at) VALUES ($1, '{}', $2, $3), ($4, '{}', $2, $3)`, [ANN, noon(3), noon(0), `group:${ANN}::${CAT}`]);
    await session(BEN, 70);
    await insert(db, 'trackerapp_frontend_sessions', { token: 'ended', user_did: '', expires_at: '2100-01-01T00:00:00Z' });
    await db.exec(sql040);
    same([...new Set(sql040.slice(sql040.indexOf('-- ── 4.'), sql040.indexOf('-- ── 5.')).match(/TIME ZONE '[^']+'/g))], [`TIME ZONE '${U.ZONE}'`], 'its days are the backend’s');
    same(await seenRows(), [{ did: ANN, first_day: day(40), last_day: day(0) }, { did: BEN, first_day: day(70), last_day: day(70) }], 'the first and last day signing in left; no group, no ended session');
    const want = Object.fromEntries(UNITS.map((u) => [`${u} ${START[u](day(0))}`, 1]));
    same(await opened(), want, 'today’s day, week and month start from them, and nothing before');
    await db.exec(sql040);
    await db.query(`UPDATE trackerapp.trackerapp_usage_opened SET people = 9 WHERE unit = 'day'`);
    await db.exec(sql040);
    same([(await seenRows()).length, (await opened())[`day ${day(0)}`]], [2, 9], 'run again: nobody twice, and no number touched');
    await db.query(`UPDATE trackerapp.trackerapp_usage_opened SET people = 1 WHERE unit = 'day'`);
  });

  const seen = (did, tz = U.ZONE) => one(db, 'SELECT trackerapp.trackerapp_seen($1, $2)', [did, tz]);
  await group('an open: once in the day, the week and the month', async () => {
    ok(await seen(ANN) === false, 'Ann is counted today already');
    ok(await seen(BEN) === true && await seen(BEN) === false && await seen(BEN) === false, 'Ben: once, whatever follows');
    same(await opened(), Object.fromEntries(UNITS.map((u) => [`${u} ${START[u](day(0))}`, 2])), 'two in each');
    same((await seenRows())[1], { did: BEN, first_day: day(70), last_day: day(0) }, 'his first day stays');
    // Ben last opened it the day before: a new day, and a new week or month only when yesterday was in the last one.
    await db.query(`UPDATE trackerapp.trackerapp_account_seen SET last_day = $2 WHERE did = $1`, [BEN, day(1)]);
    const before = await opened();
    ok(await seen(BEN) === true, 'the next day');
    const after = await opened();
    for (const u of UNITS) {
      const k = `${u} ${START[u](day(0))}`;
      same(after[k] - before[k], START[u](day(1)) === START[u](day(0)) ? 0 : 1, `${u}: counted only where yesterday wasn’t in it`);
    }
    for (const u of UNITS) await db.query('UPDATE trackerapp.trackerapp_usage_opened SET people = 2 WHERE unit = $1', [u]);

    ok(await seen(CAT) === false, 'an account with no session isn’t counted');
    await insert(db, 'trackerapp_frontend_sessions', { token: 'past', user_did: CAT, expires_at: '2020-01-01T00:00:00Z' });
    ok(await seen(CAT) === false, 'nor one whose session ran out');
    for (const bad of [null, '', `group:${ANN}::${CAT}`]) ok(await seen(bad) === false, `nor ${bad}`);
    same((await seenRows()).length, 2, 'and none of them left a row');
    await session(CAT);
    ok(await seen(CAT) === true, 'signed in, Cat is');
    same([(await seenRows())[2], (await opened())[`day ${day(0)}`]], [{ did: CAT, first_day: day(0), last_day: day(0) }, 3], 'here for the first time today');
    ok(/time zone/.test((await fails(seen(ANN, 'Mars/Olympus')))?.message || ''), 'a zone that isn’t one is refused, never guessed');
  });

  await group('what the page reads, each figure by hand', async () => {
    let n = 0;
    const rec = (coll, did, back, more = {}) => {
      n += 1;
      return { did, collection: `app.ethogram.${coll}`, type: coll, cid: `c${n}`, uri: `at://${did}/app.ethogram.${coll}/${n}`, created_at: noon(back), indexed_at: noon(back), ...more };
    };
    const RUN = `at://${ANN}/app.ethogram.number/run`;
    const log = (did, back, more = {}) => insert(db, 'trackerapp_entry_records', rec('entry', did, back, { tracker_uri: RUN, tracker_kind: 'number', visibility: 'public', ...more }));
    // Today: Ann three by hand on two trackers, Cat one, off her profile; one by an app; one imported.
    await log(ANN, 0);
    await log(ANN, 0);
    await log(ANN, 0, { tracker_uri: `${RUN}2` });
    await log(CAT, 0, { visibility: 'unlisted' });
    await log(BEN, 0, { auto: true });
    await log(BEN, 0, { auto: true, backfill: true });
    await log(BEN, 0, { backfill: true });
    // Eight days ago: Ben, twice; and one that claims next year, seen then.
    await log(BEN, 8);
    await log(BEN, 8, { created_at: '2099-01-01T00:00:00Z' });
    // No date of its own: the day the index had it. And one from before the app.
    await log(BEN, 8, { created_at: null });
    await log(ANN, 0, { created_at: '1999-01-01T00:00:00Z' });
    await insert(db, 'trackerapp_tracker_records', { ...rec('number', ANN, 8), kind: 'number', name: 'Run' });
    await insert(db, 'trackerapp_tracker_records', { ...rec('number', CAT, 0), kind: 'number', name: 'Swim' });
    await insert(db, 'trackerapp_follow_records', { ...rec('follow', ANN, 0), subject_did: BEN });
    await insert(db, 'trackerapp_like_records', { ...rec('like', BEN, 0), subject: RUN, subject_did: ANN });
    await insert(db, 'trackerapp_comment_records', { ...rec('comment', CAT, 8), subject: RUN, subject_did: ANN, text: 'hi' });
    const C = `at://${ANN}/app.ethogram.challenge/c`;
    await insert(db, 'trackerapp_challenge_records', { ...rec('challenge', ANN, 0), uri: C, name: 'Easy' });
    await insert(db, 'trackerapp_challenge_participant_records', { ...rec('challengeParticipant', ANN, 0), challenge_uri: C });
    await insert(db, 'trackerapp_challenge_participant_records', { ...rec('challengeParticipant', BEN, 0), challenge_uri: C });

    const read = (from, tz = U.ZONE, top = 20) => one(db, 'SELECT trackerapp.trackerapp_usage($1, $2, $3)', [tz, from, top]);
    const u = await read(day(60));
    same([u.today, u.counted, u.totals], [day(0), day(0), { people: 3, trackers: 2, logs: 8 }], 'today, when counting began, and the totals');
    const TODAY = { opened: 3, people: 1, logging: 2, logs: 4, auto: 1, trackers: 1, social: 2, challenges: 2 };
    const THEN = { opened: null, people: 0, logging: 1, logs: 3, auto: 0, trackers: 1, social: 1, challenges: 0 };
    const FIRST = { opened: null, people: 1, logging: 0, logs: 0, auto: 0, trackers: 0, social: 0, challenges: 0 }; // Ann's first day, forty days ago
    const row = (d, o) => ({ d, ...o });
    same(u.day, [row(day(40), FIRST), row(day(8), THEN), row(day(0), TODAY)], 'by day, oldest first, a day with nothing left out');
    // The same facts into weeks and months. Ben and Ann and Cat are each one person in a period, however many days they logged on.
    for (const unit of ['week', 'month']) {
      const facts = [[day(40), FIRST, []], [day(8), THEN, [BEN]], [day(0), TODAY, [ANN, CAT]]];
      const by = new Map();
      for (const [d, f, who] of facts) {
        const k = START[unit](d);
        const r = by.get(k) || { sums: { people: 0, logs: 0, auto: 0, trackers: 0, social: 0, challenges: 0 }, who: new Set(), opened: null };
        for (const m of Object.keys(r.sums)) r.sums[m] += f[m];
        who.forEach((x) => r.who.add(x));
        if (d === day(0)) r.opened = 3;
        by.set(k, r);
      }
      const want = [...by].sort(([a], [b]) => (a < b ? -1 : 1)).map(([d, r]) => row(d, { opened: r.opened, ...r.sums, logging: r.who.size }));
      same(u[unit], want, `by ${unit}`);
    }
    same(u.top.day, [{ did: ANN, logs: 3, trackers: 2 }, { did: CAT, logs: 1, trackers: 1 }], 'who logged the most today, by hand, and not the one from 1999');
    same(u.top.month.map((p) => p.did).includes(BEN), first(day(8)) === first(day(0)), 'this month’s has Ben where eight days ago is in it');
    same((await read(day(60), U.ZONE, 1)).top.day.length, 1, 'as many as asked for');
    same((await read(day(60), U.ZONE, -1)).top.day, [], 'and none for less than none');

    same((await read(day(5))).day.map((r) => r.d), [day(0)], 'nothing from before the first day it is told');
    // Fourteen hours ahead of UTC, noon eight days ago is the day after.
    ok((await read(day(60), 'Pacific/Kiritimati')).day.some((r) => r.d === day(7) && r.logs === 3), 'days run in the zone it is given');
  });

  await group('nobody else may read or call any of it, and a deletion takes the row', async () => {
    const calls = {
      trackerapp_account_seen: 'SELECT * FROM trackerapp.trackerapp_account_seen',
      trackerapp_usage_opened: 'SELECT * FROM trackerapp.trackerapp_usage_opened',
      trackerapp_seen: `SELECT trackerapp.trackerapp_seen('${ANN}', 'UTC')`,
      trackerapp_usage: `SELECT trackerapp.trackerapp_usage('UTC', '2020-01-01', 5)`,
      write: `INSERT INTO trackerapp.trackerapp_usage_opened VALUES ('day', '2020-01-01', 5)`,
    };
    for (const role of ['anon', 'authenticated', 'service_role']) {
      await db.exec(`SET ROLE ${role}`);
      for (const [name, sql] of Object.entries(calls)) {
        const e = (await fails(db.query(sql)))?.message || '';
        ok(role === 'service_role' ? e === '' : /permission denied/.test(e), `${role}, ${name}: ${e || 'allowed'}`);
      }
      await db.exec('SET ROLE project_owner');
    }
    const held = () => one(db, `SELECT COUNT(*)::INT FROM trackerapp.trackerapp_account_dids WHERE did = $1`, [CAT]);
    await db.query('DELETE FROM trackerapp.trackerapp_entry_records WHERE did = $1', [CAT]);
    ok(await held() > 0, 'Cat is an account we hold something of');
    const before = await opened();
    ok(await one(db, 'SELECT trackerapp.trackerapp_delete_account($1, $2)', [CAT, `${CAT}-0`]), 'Cat deletes her data');
    same([(await seenRows()).map((r) => r.did), await held()], [[ANN, BEN], 0], 'her two dates are gone');
    same(await opened(), before, 'the numbers, which name nobody, stay');
    ok(await seen(CAT) === false && (await seenRows()).length === 2, 'and a launch already on its way doesn’t put her back');
  });
}

console.log(`\n${checks - failures}/${checks} checks passed`);
process.exit(failures ? 1 : 0);
