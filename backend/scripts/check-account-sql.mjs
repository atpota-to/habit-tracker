#!/usr/bin/env node
/**
 * check-account-sql: sql/028 and what follows it run for real, in PGlite
 * (Postgres in WASM, no server, no network), over sql/001 to 027 with
 * Supabase's roles.
 * docs/design/account-deletion.md §10 and §16.
 *
 * PGlite is not in package.json: without it this says so and passes, so
 * `npm run check` never needs it. To run it:
 *
 *   npm i --no-save --no-package-lock @electric-sql/pglite
 *   node scripts/check-account-sql.mjs [--sql <another 028>] [--entries 50000]
 *
 * or PGLITE=<a folder that has node_modules/@electric-sql/pglite>.
 *
 * Two accounts have rows in every table of the schema. One is deleted, and
 * every row of every table is compared with what §3.2's list
 * (account-tables.mjs) says it must be. Then what must change nothing, the
 * accounts that are away, the sweep, who may call what, the leaderboard, and
 * how long it takes. sql/032's views and function (Bluesky follows and blocks)
 * have a group of their own.
 */
import { createRequire } from 'node:module';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { ACCOUNT_TABLES } from './account-tables.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const SQL = join(HERE, '../../sql');
const arg = (name) => { const i = process.argv.indexOf(name); return i < 0 ? null : process.argv[i + 1]; };
const FILE_028 = resolve(arg('--sql') || join(SQL, '028_account_deletion.sql'));
const ENTRIES = Number(arg('--entries') || 50_000);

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
  console.log('sql/028 was NOT run here: PGlite isn\'t installed (npm i --no-save --no-package-lock @electric-sql/pglite).');
  process.exit(0);
}

let checks = 0;
let failures = 0;
const ok = (cond, what) => { checks++; if (!cond) { failures++; console.error(`  ✗ ${what}`); } };
const group = async (name, fn) => {
  const before = failures;
  try { await fn(); } catch (e) { failures++; console.error(`  ✗ ${name} threw: ${e.message}`); }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`);
};

/* ── A project as Supabase makes one ─────────────────────────────────────── */

const FILES = readdirSync(SQL).filter((f) => /^\d{3}_[a-z0-9_]+\.sql$/.test(f)).sort();
const OLDER = FILES.filter((f) => f < '028');
const LATER = FILES.filter((f) => f > '028_account_deletion.sql'); // 031, 032, 034, 037, 038, 040, 041 and 042 make some of 028's functions again

/**
 * `postgres` on Supabase is no superuser and passes row security; exposing a
 * schema gives the three API roles everything on whatever is made in it, which
 * is the worst case for a function that forgets to take it back.
 */
async function project() {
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
  for (const f of OLDER) {
    if (f.startsWith('027_supporters')) await seed016(db); // while trackerapp_supporters is still a table (027_account_email is another file)
    try { await db.exec(readFileSync(join(SQL, f), 'utf8')); } catch (e) { throw new Error(`${f}: ${e.message}`); }
  }
  return db;
}
// 036 makes the challenge leaderboard again, and its DROP is refused while
// 038's view stands on it: the view goes first, as both files' headers say,
// and 038, later in the list, makes it again.
const FIRST = { '036_challenge_kinds.sql': 'DROP VIEW IF EXISTS trackerapp.trackerapp_challenge_standings' };
const run028 = async (db) => {
  for (const f of [FILE_028, ...LATER.map((x) => join(SQL, x))]) {
    const name = f.split('/').pop();
    try {
      if (FIRST[name]) await db.exec(FIRST[name]);
      await db.exec(readFileSync(f, 'utf8'));
    } catch (e) { throw new Error(`${name}: ${e.message}`); }
  }
};
const q = async (db, sql, params) => (await db.query(sql, params)).rows;
const call = async (db, fn, ...args) => (await q(db, `SELECT trackerapp.${fn}(${args.map((_, i) => `$${i + 1}`).join(', ')}) AS r`, args))[0].r;
const failsWith = async (p) => { try { await p; return null; } catch (e) { return e.message; } };

/** Every row of every table, as text, in one order. */
async function everything(db) {
  const tables = (await q(db, `SELECT table_name AS t FROM information_schema.tables
    WHERE table_schema = 'trackerapp' AND table_type = 'BASE TABLE' ORDER BY 1`)).map((r) => r.t);
  const out = {};
  for (const t of tables) out[t] = (await q(db, `SELECT to_jsonb(x) AS row FROM trackerapp.${t} x`)).map((r) => r.row);
  return out;
}
const text = (row) => JSON.stringify(row, Object.keys(row).sort());
const sorted = (rows) => rows.map(text).sort();

/* ── Two accounts with something in every table ──────────────────────────── */

const ANN = 'did:plc:annannannannannannannann';
const BEN = 'did:plc:benbenbenbenbenbenbenben';
const CAT = 'did:plc:catcatcatcatcatcatcatcat'; // named by others, holds one follow
const GRP = 'did:plc:grpgrpgrpgrpgrpgrpgrpgrp'; // a group they manage
const NS = 'app.ethogram';

async function insert(db, table, row) {
  const cols = Object.keys(row);
  const vals = cols.map((c, i) => (row[c] !== null && typeof row[c] === 'object' && !Array.isArray(row[c]) ? `$${i + 1}::jsonb` : `$${i + 1}`));
  await db.query(`INSERT INTO trackerapp.${table} (${cols.join(', ')}) VALUES (${vals.join(', ')})`,
    cols.map((c) => (row[c] !== null && typeof row[c] === 'object' && !Array.isArray(row[c]) ? JSON.stringify(row[c]) : row[c])));
}

async function seed016(db, people = [ANN, BEN]) {
  for (const did of people) {
    await insert(db, 'trackerapp_supporters', { did, handle: `${did.slice(8, 11)}.example`, status: 'active', tier: 'monthly', source: 'patreon' });
  }
}

/** One person's rows. `other` is who they follow, answer, report and invite. */
async function seed(db, did, other, tag) {
  const uri = (coll, rkey) => `at://${did}/${NS}.${coll}/${rkey}`;
  const rec = (coll, rkey, more = {}) => ({
    did, handle: `${tag}.example`, collection: `${NS}.${coll}`, type: coll, cid: `cid-${tag}-${rkey}`, uri: uri(coll, rkey),
    created_at: '2026-01-01T00:00:00Z', record: { $type: `${NS}.${coll}`, by: tag }, ...more,
  });
  await insert(db, 'trackerapp_tracker_records', rec('number', 'run', { kind: 'number', name: 'Run', visibility: 'public' }));
  for (const [rkey, day, value] of [['e1', '2026-01-02', 5], ['e2', '2026-01-03', 7]]) {
    await insert(db, 'trackerapp_entry_records', rec('entry', rkey, { tracker_uri: uri('number', 'run'), tracker_kind: 'number', entry_date: day, value, visibility: 'public' }));
  }
  await insert(db, 'trackerapp_challenge_records', rec('challenge', 'c1', { name: 'Easy', substrate: 'number', goal: { type: 'reach' } }));
  await insert(db, 'trackerapp_challenge_participant_records', rec('challengeParticipant', 'own', { challenge_uri: uri('challenge', 'c1'), tracker_uri: uri('number', 'run'), tracker_kind: 'number' }));
  await insert(db, 'trackerapp_challenge_participant_records', rec('challengeParticipant', 'theirs', { challenge_uri: `at://${other}/${NS}.challenge/c1`, tracker_uri: uri('number', 'run'), tracker_kind: 'number' }));
  await insert(db, 'trackerapp_folder_records', rec('folder', 'f1', { name: 'Body' }));
  await insert(db, 'trackerapp_comment_records', rec('comment', 'k1', { subject: `at://${other}/${NS}.entry/e1`, subject_did: other, text: 'well run' }));
  await insert(db, 'trackerapp_follow_records', rec('follow', 'w1', { subject_did: other }));
  await insert(db, 'trackerapp_like_records', rec('like', 'l1', { subject: `at://${other}/${NS}.entry/e1`, subject_did: other }));
  await insert(db, 'trackerapp_block_records', rec('block', 'b1', { subject_did: CAT }));
  await insert(db, 'trackerapp_progress_records', rec('progress', 'self', { claimed_level: 3 }));
  await insert(db, 'trackerapp_referral_records', rec('referral', 'self', { referrer_did: other }));
  await insert(db, 'trackerapp_graph_settings', { did, handle: `${tag}.example`, collection: `${NS}.preferences`, uri: uri('preferences', 'self'), follows: true, blocks: true });
  await insert(db, 'trackerapp_bsky_follow_records', { did, uri: `at://${did}/app.bsky.graph.follow/1`, subject_did: other });
  await insert(db, 'trackerapp_bsky_block_records', { did, uri: `at://${did}/app.bsky.graph.block/1`, subject_did: CAT });
  await insert(db, 'trackerapp_group_declarations', { did, handle: `${tag}.example`, collection: 'org.atgrp.declaration', uri: `at://${did}/org.atgrp.declaration/self` });
  // To them from someone else, and from them to the other.
  await insert(db, 'trackerapp_notifications', { key: `cat>${tag}`, recipient_did: did, type: 'follow', actor_did: CAT, reason_uri: `at://${CAT}/${NS}.follow/x` });
  await insert(db, 'trackerapp_notifications', { key: `${tag}>other`, recipient_did: other, type: 'like', actor_did: did, reason_uri: uri('like', 'l1'), record: { by: tag } });
  // Signing in: two devices, one of them run out.
  await insert(db, 'trackerapp_oauth_sessions', { sub: did, session_data: { tokenSet: { sub: did, access_token: `at-${tag}` } } });
  // The app signed in as a group by them, and as them by someone else.
  await insert(db, 'trackerapp_oauth_sessions', { sub: `group:${did}::${GRP}`, session_data: { tokenSet: { sub: GRP } } });
  await insert(db, 'trackerapp_oauth_sessions', { sub: `group:${CAT}::${did}`, session_data: { tokenSet: { sub: did } } });
  await insert(db, 'trackerapp_space_notify', { did, space: `at:space/${did}/org.atgrp.inbox/self`, token: `notify-${tag}` });
  await insert(db, 'trackerapp_oauth_state', { key: `state-${tag}`, state_data: { appState: JSON.stringify({ handle: did }) } });
  await insert(db, 'trackerapp_oauth_state', { key: `done:${tag}`, state_data: { did, token: `${tag}-phone` } });
  // Someone else, signing in from their page.
  await insert(db, 'trackerapp_oauth_state', { key: `visitor-${tag}`, state_data: { appState: JSON.stringify({ handle: 'zoe.example', redirect_uri: `https://app.example/profile/${did}` }) } });
  await insert(db, 'trackerapp_oauth_locks', { key: `@atproto-oauth-client-${did}`, holder: tag, expires_at: '2036-01-01T00:00:00Z' });
  await insert(db, 'trackerapp_frontend_sessions', { token: `${tag}-phone`, user_did: did, expires_at: '2036-01-01T00:00:00Z' });
  await insert(db, 'trackerapp_frontend_sessions', { token: `${tag}-laptop`, user_did: did, expires_at: '2036-01-01T00:00:00Z' });
  await insert(db, 'trackerapp_frontend_sessions', { token: `${tag}-old`, user_did: did, expires_at: '2020-01-01T00:00:00Z' });
  await insert(db, 'trackerapp_oauth_wanted', { did, collections: ['app.example.thing'] });
  await insert(db, 'trackerapp_oauth_collections', { nsid: `app.example.${tag}`, requested_by: did });
  // Reminders and reports: one they sent, about the other.
  await insert(db, 'trackerapp_push_subscriptions', { did, endpoint: `https://push.example/${tag}`, p256dh: 'k', auth: 'a' });
  const sub = (await q(db, 'SELECT id FROM trackerapp.trackerapp_push_subscriptions WHERE did = $1', [did]))[0].id;
  await insert(db, 'trackerapp_push_schedules', { subscription_id: sub, did, checkin_id: 'evening', name: 'Evening', kind: 'times', days: [1], times: ['20:00'], timezone: 'UTC' });
  await insert(db, 'trackerapp_reports', { reporter_did: did, subject_type: 'account', subject_did: other, reason: 'spam' });
  // Support of every kind: live, over, and long past its date.
  const ent = (provider, id, more) => insert(db, 'trackerapp_supporter_entitlements', { provider, external_id: `${id}_${tag}`, did, state: 'active', ...more });
  await ent('stripe', 'sub_live', { tier: 'monthly', customer_ref: `cus_${tag}` });
  await ent('stripe', 'sub_over', { state: 'inactive', customer_ref: `cus_${tag}` });
  await ent('apple', 'apple_live', { will_renew: true, expires_at: '2036-03-03T00:00:00Z', environment: 'Production' });
  await ent('apple', 'apple_past', { will_renew: false, expires_at: '2020-03-03T00:00:00Z', environment: 'Sandbox', counts: false });
  await ent('patreon', 'pat', {});
  // sql/037: full access given by hand, which bills nothing and goes whole.
  await insert(db, 'trackerapp_supporter_entitlements', { provider: 'grant', external_id: did, did, state: 'active', tier: 'admin' });
  // sql/042: the friend they brought, who has counted, and the months it
  // earned. Each brought the other here, so a deletion meets both sides of it.
  await insert(db, 'trackerapp_invited_friends', { referrer_did: did, friend_did: other === CAT ? `did:web:friend-of-${tag}.example` : other }); // one row a friend
  await insert(db, 'trackerapp_supporter_entitlements', { provider: 'invites', external_id: `${did}/3`, did, state: 'active', tier: 'invites', will_renew: false, expires_at: '2036-04-04T00:00:00Z' });
  await insert(db, 'trackerapp_appstore_accounts', { did, app_account_token: `00000000-0000-4000-8000-0000000000${tag === 'ann' ? 'aa' : 'bb'}` });
  await insert(db, 'trackerapp_appstore_notifications', { notification_uuid: `00000000-0000-4000-8000-1111111111${tag === 'ann' ? 'aa' : 'bb'}`, notification_type: 'DID_RENEW', original_transaction_id: `apple_live_${tag}` });
  await insert(db, 'trackerapp_away_accounts', { did, said: 'silent' });
  // sql/034: the terms they accepted, and how they can be reached.
  await insert(db, 'trackerapp_terms_acceptances', { did, version: 1, policy_date: 'December 31, 2026', client: 'web' });
  // sql/040: the days they first and last opened the app, and the count they are in.
  await insert(db, 'trackerapp_account_seen', { did, first_day: '2026-12-28', last_day: '2027-01-02' });
  await q(db, "INSERT INTO trackerapp.trackerapp_usage_opened AS o (unit, start, people) VALUES ('day', '2027-01-02', 1) ON CONFLICT (unit, start) DO UPDATE SET people = o.people + 1");
  await insert(db, 'trackerapp_account_emails', { did, email: `${tag}@example.com`, email_confirmed: true, news_opt_in: tag === 'ann', notify_opt_in: tag === 'ann' });
  // sql/038: what they did as a moderator, about the other: a record hidden,
  // a limit they lifted again, reports dismissed, and (Ben alone: an account
  // has one) a stop that still stands.
  const did036 = (action, more = {}) => insert(db, 'trackerapp_moderation_actions', { action, subject_type: 'account', subject_did: other, actor_did: did, ...more });
  await did036('hide', { subject_type: 'entry', subject_uri: `at://${other}/${NS}.entry/hidden-by-${tag}`, subject_collection: `${NS}.entry`, reports: { spam: 1 } });
  await did036('limit', { lifted_at: '2026-02-01T00:00:00Z', lifted_by: did });
  await did036('dismiss', { note: 'nothing in it', reports: { other: 2 } });
  if (tag === 'ben') await did036('stop', { note: 'spam' });
  // sql/041: a group they started on our group host.
  await insert(db, 'trackerapp_group_starts', { group_did: `did:plc:groupof${tag}`, did });
}

async function seeded() {
  const db = await project();
  await run028(db);
  await seed(db, ANN, BEN, 'ann');
  await seed(db, BEN, ANN, 'ben');
  // A group is an account too: who started each of them, were they one.
  await insert(db, 'trackerapp_group_starts', { group_did: ANN, did: BEN });
  await insert(db, 'trackerapp_group_starts', { group_did: BEN, did: ANN });
  await db.query(`SELECT trackerapp.trackerapp_refresh_leaderboard()`);
  return db;
}

/** What every table must hold afterwards, from what it held, by §3.2's list. */
function expected(before, did) {
  const out = {};
  for (const [table, rows] of Object.entries(before)) {
    const rule = ACCOUNT_TABLES.find((x) => x.table === table);
    if (!rule) { out[table] = null; continue; }
    const theirs = (row) => [].concat(rule.column || []).some((c) => row[c] === did);
    if (rule.rule === 'keep') out[table] = rows;
    else if (rule.rule === 'delete') out[table] = rows.filter((r) => !theirs(r));
    else if (rule.rule === 'session') out[table] = rows.filter((r) => !(theirs(r) || r.sub.startsWith(`group:${did}::`) || (r.sub.startsWith('group:') && r.sub.endsWith(`::${did}`))));
    else if (rule.rule === 'value') out[table] = rows.filter((r) => !JSON.stringify(r[rule.column]).replaceAll('\\"', '"').includes(`"${did}"`));
    else if (rule.rule === 'ends') out[table] = rows.filter((r) => !r[rule.column].endsWith(did));
    else if (rule.rule === 'rename') out[table] = rows.map((r) => (theirs(r) ? { ...r, [rule.column]: 'deleted' } : r));
    else if (rule.rule === 'mark') out[table] = rows.map((r) => (theirs(r) ? { ...r, user_did: '', data_deleted: true, expires_at: 'a year on' } : r));
    else if (rule.rule === 'moderation') {
      const stands = (r) => ['hide', 'limit', 'stop'].includes(r.action) && r.lifted_at === null;
      // What is kept about them says only that it stands: no note, no count.
      out[table] = rows.filter((r) => r.subject_did !== did || stands(r))
        .map((r) => (r.subject_did === did ? { ...r, note: null, reports: null } : r))
        .map((r) => ({ ...r, actor_did: r.actor_did === did ? 'deleted' : r.actor_did, lifted_by: r.lifted_by === did ? 'deleted' : r.lifted_by }));
    }
    // Who they brought goes; whoever brought them keeps the count, unnamed.
    else if (rule.rule === 'friends') out[table] = rows.filter((r) => r.referrer_did !== did).map((r) => (r.friend_did === did ? { ...r, friend_did: null } : r));
    else if (rule.rule === 'support') {
      out[table] = rows.filter((r) => !(theirs(r) && (['patreon', 'grant', 'invites'].includes(r.provider) || r.external_id.startsWith('legacy:'))))
        .map((r) => (theirs(r) ? { ...r, did: null, customer_ref: null, updated_at: 'now' } : r));
    }
  }
  return out;
}
/** `after`, with the two moments the SQL writes made comparable. */
async function settle(db, after) {
  const [{ year, now }] = await q(db, `SELECT NOW() + INTERVAL '365 days' AS year, NOW() AS now`);
  const near = (a, b) => Math.abs(new Date(a) - new Date(b)) < 60_000;
  return {
    ...after,
    trackerapp_frontend_sessions: after.trackerapp_frontend_sessions.map((r) => (r.data_deleted && near(r.expires_at, year) ? { ...r, expires_at: 'a year on' } : r)),
    trackerapp_supporter_entitlements: after.trackerapp_supporter_entitlements.map((r) => (r.did === null && near(r.updated_at, now) ? { ...r, updated_at: 'now' } : r)),
  };
}
function compare(want, got, what) {
  for (const table of Object.keys(got)) {
    if (!want[table]) { ok(false, `${what}: ${table} isn't in §3.2's list`); continue; }
    const a = sorted(want[table]);
    const b = sorted(got[table]);
    const extra = b.filter((x) => !a.includes(x));
    const missing = a.filter((x) => !b.includes(x));
    ok(!extra.length && !missing.length && a.length === b.length,
      `${what}: ${table}\n      left or changed that shouldn't be: ${extra.join('\n        ') || 'none'}\n      gone or not as it should be: ${missing.join('\n        ') || 'none'}`);
  }
}

/* ── The proof ───────────────────────────────────────────────────────────── */

console.log(`${(await q(new lib.PGlite(), 'SELECT version() AS v'))[0].v.split(' on ')[0]}, sql/001 to 027 then ${FILE_028.split('/').pop()}`);

await group('028 runs, and runs again, and changes no row the second time', async () => {
  const db = await seeded();
  const before = await everything(db);
  await run028(db);
  compare(before, await everything(db), 'run again');
  for (const { table, rule } of ACCOUNT_TABLES) {
    const rows = before[table] || [];
    ok(rows.length > 0, `${table} has a row to prove it on`);
    ok(rule === 'keep' || rows.length > 1, `${table} has a row of each account`);
  }
  await db.close();
});

await group('one account deleted: every row of every table as §3.2 says, the other account whole', async () => {
  const db = await seeded();
  const before = await everything(db);
  const r = await call(db, 'trackerapp_delete_account', ANN, 'ann-phone');
  compare(expected(before, ANN), await settle(db, await everything(db)), 'deleted');
  ok(r.board === true, 'says they were on a board');
  ok(r.rows === 17, `counts the index's rows (${r.rows})`);
  const live = r.support.map((s) => `${s.provider} ${s.id} ${s.renews} ${s.until && s.until.slice(0, 10)}`).sort();
  ok(JSON.stringify(live) === JSON.stringify([
    'apple apple_live_ann true 2036-03-03', `patreon legacy:${ANN} null null`, 'patreon pat_ann null null', 'stripe sub_live_ann null null',
  ]), `answers what was live: ${live.join(' | ')}`);
  const flat = JSON.stringify(await everything(db));
  // What still names them is other people's: Ben's own records, his report and
  // his invitation, the address a visitor is signing in to come back to, and
  // the marks that are kept (sql/038): what a moderator did that still stands,
  // here a record of hers hidden and a stop.
  const stands = (row) => ['hide', 'stop'].includes(row.action) && row.lifted_at === null && row.subject_did === ANN && row.note === null && row.reports === null;
  for (const [table, rows] of Object.entries(await everything(db))) {
    for (const row of rows) {
      if (!JSON.stringify(row).includes(ANN)) continue;
      ok(row.did === BEN || row.reporter_did === BEN || row.key === 'visitor-ann' || (table === 'trackerapp_moderation_actions' && stands(row)), `${table}: a row that isn't Ben's still names the account: ${text(row)}`);
    }
  }
  ok(!flat.includes('cus_ann'), 'the Stripe customer is off its rows');
  const live028 = await q(db, `SELECT external_id FROM trackerapp.trackerapp_supporter_entitlements WHERE provider = 'stripe' AND did IS NULL AND state = 'active'`);
  ok(live028.length === 1 && live028[0].external_id === 'sub_live_ann', 'a live Stripe row with no account is what is still to cancel');
  ok((await q(db, 'SELECT did FROM trackerapp.trackerapp_supporters')).every((x) => x.did === BEN), 'the badge goes');

  // A second call, and the other devices.
  ok(await call(db, 'trackerapp_delete_account', ANN, 'ann-phone') === null, 'the same session again: NULL');
  ok(await call(db, 'trackerapp_delete_account', ANN, 'ann-laptop') === null, 'their other device: NULL');

  // The board, once it is worked out again.
  const board = () => q(db, 'SELECT challenge_uri, participant_did FROM trackerapp.trackerapp_challenge_leaderboard');
  ok((await board()).some((x) => x.participant_did === ANN), '(the board still has them until then)');
  await call(db, 'trackerapp_refresh_leaderboard');
  const rows = await board();
  ok(rows.length === 1 && rows[0].participant_did === BEN && rows[0].challenge_uri.startsWith(`at://${BEN}/`), `the board has Ben on his own challenge alone: ${JSON.stringify(rows)}`);
  await db.close();
});

await group('a session that ended, is another\'s or never was: NULL, and nothing changed', async () => {
  const db = await seeded();
  const before = await everything(db);
  for (const token of ['ann-old', 'ben-phone', 'no-such-token', '']) {
    ok(await call(db, 'trackerapp_delete_account', ANN, token) === null, `token "${token}" answers NULL`);
  }
  for (const did of ['', 'ann.example', 'did:', 'did:plc:', null]) {
    ok(/not a DID/.test(await failsWith(call(db, 'trackerapp_delete_account', did, null)) || ''), `"${did}" is refused`);
    ok(/not a DID/.test(await failsWith(call(db, 'trackerapp_forget_index', did)) || ''), `"${did}" is refused by forget_index`);
  }
  compare(before, await everything(db), 'nothing changed');
  // A marked row holds '' for its account: '' must never match them all.
  await call(db, 'trackerapp_delete_account', ANN, 'ann-phone');
  const marked = await everything(db);
  ok(/not a DID/.test(await failsWith(call(db, 'trackerapp_delete_account', '', 'ann-phone')) || ''), 'the empty DID with a marked token is refused');
  compare(marked, await everything(db), 'nothing changed after the marks');
  await db.close();
});

await group('on a board as a runner, as its owner, or not at all', async () => {
  const db = await project();
  await run028(db);
  const OLA = 'did:plc:olaolaolaolaolaolaolaola';
  await seed(db, ANN, BEN, 'ann');
  await seed(db, BEN, ANN, 'ben');
  await db.exec(`DELETE FROM trackerapp.trackerapp_challenge_records WHERE did = '${ANN}';
    DELETE FROM trackerapp.trackerapp_challenge_participant_records WHERE did = '${BEN}' AND challenge_uri LIKE 'at://${BEN}/%'`);
  await call(db, 'trackerapp_refresh_leaderboard');
  const rows = await q(db, 'SELECT DISTINCT challenge_uri, participant_did FROM trackerapp.trackerapp_challenge_leaderboard');
  ok(rows.length === 1 && rows[0].participant_did === ANN && rows[0].challenge_uri.startsWith(`at://${BEN}/`), `(Ann alone on Ben's challenge: ${JSON.stringify(rows)})`);
  ok((await call(db, 'trackerapp_forget_index', OLA)).board === false, 'on none: the board needn\'t be worked out again');
  ok((await call(db, 'trackerapp_forget_index', BEN)).board === true, 'the owner of one that others are on');
  ok((await call(db, 'trackerapp_forget_index', ANN)).board === true, 'on someone else\'s');
  await db.close();
});

await group('what a request already under way still wrote goes half a minute later', async () => {
  const db = await seeded();
  const seed0 = await everything(db);
  await call(db, 'trackerapp_delete_account', ANN, 'ann-phone');
  const clean = await everything(db);
  // Each table only the server holds, but for the sign-in: Ann's rows again.
  for (const t of ACCOUNT_TABLES) {
    if (t.in !== 'trackerapp_forget_private') continue;
    for (const row of seed0[t.table].filter((r) => r[t.column] === ANN)) {
      const gone = t.rule === 'support' && !(row.provider === 'patreon' || row.external_id.startsWith('legacy:')) || t.rule === 'rename';
      if (t.rule === 'rename') await db.query(`UPDATE trackerapp.${t.table} SET ${t.column} = $1 WHERE nsid = $2`, [ANN, row.nsid]);
      else if (gone) await db.query(`UPDATE trackerapp.${t.table} SET did = $1, customer_ref = 'cus_ann' WHERE external_id = $2`, [ANN, row.external_id]);
      else if (t.table === 'trackerapp_push_schedules') continue; // with its subscription, below
      else {
        const { id, ...own } = row;
        await insert(db, t.table, own);
        if (t.table !== 'trackerapp_push_subscriptions') continue;
        const [{ id: sub }] = await q(db, 'SELECT id FROM trackerapp.trackerapp_push_subscriptions WHERE did = $1', [ANN]);
        const { id: _, ...schedule } = seed0.trackerapp_push_schedules.find((r) => r.did === ANN);
        await insert(db, 'trackerapp_push_schedules', { ...schedule, subscription_id: sub });
      }
    }
  }
  const late = await everything(db);
  ok(JSON.stringify(late).includes('cus_ann') && late.trackerapp_push_subscriptions.length > clean.trackerapp_push_subscriptions.length, '(they are there)');
  // They signed in again meanwhile, on another device: nothing is touched.
  await insert(db, 'trackerapp_oauth_sessions', { sub: ANN, session_data: {} });
  ok(await call(db, 'trackerapp_forget_private', ANN, true) === null, 'signed in again at the host: NULL');
  await db.query('DELETE FROM trackerapp.trackerapp_oauth_sessions WHERE sub = $1', [ANN]);
  await insert(db, 'trackerapp_frontend_sessions', { token: 'ann-new', user_did: ANN, expires_at: '2036-01-01T00:00:00Z' });
  ok(await call(db, 'trackerapp_forget_private', ANN, true) === null, 'a new session: NULL');
  await db.query('DELETE FROM trackerapp.trackerapp_frontend_sessions WHERE user_did = $1', [ANN]);
  compare(late, await everything(db), 'signed in again: nothing changed');
  ok(Array.isArray(await call(db, 'trackerapp_forget_private', ANN, true)), 'nobody signed in: done');
  compare(await settle(db, clean), await settle(db, await everything(db)), 'as the deletion left it');
  await db.close();
});

await group('gone from the network (no token): the same, with the sessions deleted', async () => {
  const db = await seeded();
  const before = await everything(db);
  const r = await call(db, 'trackerapp_delete_account', ANN);
  const want = expected(before, ANN);
  want.trackerapp_frontend_sessions = before.trackerapp_frontend_sessions.filter((x) => x.user_did !== ANN);
  compare(want, await settle(db, await everything(db)), 'gone');
  ok(r && r.support.length === 4, 'answers what was live');
  const again = await call(db, 'trackerapp_delete_account', ANN);
  ok(again && again.rows === 0 && again.board === true && again.support.length === 0, 'again: nothing left (the board not yet worked out)');
  await db.close();
});

await group('an account whose DID begins another\'s', async () => {
  const db = await project();
  await run028(db);
  const short = 'did:web:ann.example';
  const long = 'did:web:ann.example.org';
  await seed(db, short, CAT, 'ann');
  await seed(db, long, CAT, 'ben');
  const before = await everything(db);
  await call(db, 'trackerapp_delete_account', short, 'ann-phone');
  const got = await settle(db, await everything(db));
  const want = expected(before, short);
  compare(want, got, 'the longer one is untouched');
  ok(got.trackerapp_oauth_state.map((r) => r.key).sort().join() === 'done:ben,state-ben,visitor-ann,visitor-ben', 'a sign-in under way for the longer DID goes on, and one from the page of the shorter');
  await db.close();
});

await group('every table that says whose a row is, is in "every account we hold something of"', async () => {
  const db = await project();
  await run028(db);
  await seed(db, ANN, BEN, 'ann');
  await db.query(`DELETE FROM trackerapp.trackerapp_supporter_entitlements WHERE did = $1`, [BEN]); // his 016 row
  await db.query(`UPDATE trackerapp.trackerapp_invited_friends SET friend_did = NULL WHERE friend_did = $1`, [BEN]); // named as her friend
  const rows = await everything(db);
  // Left out on purpose: moments of a sign-in, what others were told, 016's record, the away list itself, and
  // 032's two that have a row only where trackerapp_graph_settings has one.
  const notHeld = new Set(['trackerapp_oauth_state', 'trackerapp_oauth_locks', 'trackerapp_oauth_collections', 'trackerapp_notifications', 'trackerapp_supporters_016', 'trackerapp_away_accounts', 'trackerapp_bsky_follow_records', 'trackerapp_bsky_block_records']);
  const def = (await q(db, `SELECT pg_get_viewdef('trackerapp.trackerapp_account_dids'::regclass) AS d`))[0].d;
  for (const t of ACCOUNT_TABLES) {
    if (t.rule === 'keep' || notHeld.has(t.table)) continue;
    ok(def.includes(`trackerapp.${t.table}`), `${t.table} is in trackerapp_account_dids`);
    ok(rows[t.table].length > 0, `${t.table} was seeded`);
  }
  ok((await q(db, 'SELECT DISTINCT did FROM trackerapp.trackerapp_account_dids')).map((x) => x.did).join() === ANN, 'it lists the one account');
  await call(db, 'trackerapp_delete_account', ANN, 'ann-phone');
  ok((await q(db, 'SELECT did FROM trackerapp.trackerapp_account_dids')).length === 0, 'and nobody once they are deleted, marks and all');
  await db.close();
});

await group('an account that isn\'t at its host: every pair of words', async () => {
  const db = await seeded();
  const DAN = 'did:plc:dandandandandandandandan';
  const words = ['paused', 'gone', 'silent'];
  const LONG = `NOW() - INTERVAL '10 days'`;
  for (const first of words) {
    for (const then of words) {
      await db.exec(`DELETE FROM trackerapp.trackerapp_away_accounts WHERE did = '${DAN}'`);
      await call(db, 'trackerapp_set_away', DAN, first);
      await db.exec(`UPDATE trackerapp.trackerapp_away_accounts SET since = ${LONG}, checked_at = ${LONG} WHERE did = '${DAN}'`);
      const r = await call(db, 'trackerapp_set_away', DAN, then);
      const [row] = await q(db, `SELECT said, since < NOW() - INTERVAL '9 days' AS kept, checked_at > NOW() - INTERVAL '1 hour' AS looked FROM trackerapp.trackerapp_away_accounts WHERE did = $1`, [DAN]);
      const said = then === 'silent' ? first : then;
      ok(row.said === said && r.said === said, `${first}, then ${then}: ${said} (${row.said})`);
      ok(row.kept === (then === first || then === 'silent'), `${first}, then ${then}: since is ${then === first || then === 'silent' ? 'kept' : 'now'}`);
      ok(row.looked, `${first}, then ${then}: looked at now`);
      ok(Math.abs(new Date(r.since) - Date.now()) < (row.kept ? 11 : 1) * 86400_000, `${first}, then ${then}: answers since`);
    }
  }
  ok(/check constraint/.test(await failsWith(call(db, 'trackerapp_set_away', DAN, 'asleep')) || ''), 'another word is refused');
  ok(/not a DID/.test(await failsWith(call(db, 'trackerapp_set_away', '', 'gone')) || ''), 'no DID is refused');
  await db.exec(`DELETE FROM trackerapp.trackerapp_away_accounts WHERE did IN ('${DAN}', '')`);

  // What goes at once, and what doesn't.
  const before = await everything(db);
  await call(db, 'trackerapp_set_away', ANN, 'silent');
  const quiet = await everything(db);
  compare({ ...before, trackerapp_away_accounts: quiet.trackerapp_away_accounts }, quiet, 'silent: nothing goes');
  await db.exec(`UPDATE trackerapp.trackerapp_away_accounts SET since = NOW() - INTERVAL '31 days' WHERE did = '${ANN}'`);
  await call(db, 'trackerapp_set_away', ANN, 'silent');
  const month = await everything(db);
  const want = { ...before, trackerapp_away_accounts: month.trackerapp_away_accounts };
  // One that comes back finds what others sent it: nothing reads that again.
  const hidden = (rows, did) => {
    const left = expected(rows, did);
    return { ...left, trackerapp_notifications: rows.trackerapp_notifications.filter((r) => r.actor_did !== did) };
  };
  for (const t of ACCOUNT_TABLES) if (t.in === 'trackerapp_forget_index') want[t.table] = hidden(before, ANN)[t.table];
  compare(want, month, 'silent for a month: the index\'s copy');
  await call(db, 'trackerapp_set_away', BEN, 'paused');
  const paused = await everything(db);
  const wantBen = { ...want, trackerapp_away_accounts: paused.trackerapp_away_accounts };
  for (const t of ACCOUNT_TABLES) {
    if (t.in === 'trackerapp_forget_index' || t.table.startsWith('trackerapp_push_')) wantBen[t.table] = hidden(want, BEN)[t.table];
  }
  compare(wantBen, paused, 'paused: the index\'s copy and the reminders, and nothing only we hold');
  ok(paused.trackerapp_notifications.filter((r) => r.recipient_did === BEN).length === 1, '(and there was one that others sent)');
  await db.close();
});

await group('the pages of accounts, and the sweep', async () => {
  const db = await seeded();
  const all = [];
  let after = '';
  for (let i = 0; i < 5; i++) {
    const page = await q(db, `SELECT * FROM trackerapp.trackerapp_next_dids($1, 1)`, [after]);
    if (!page.length) break;
    after = Object.values(page[0])[0];
    all.push(after);
  }
  ok(JSON.stringify(all) === JSON.stringify([ANN, BEN]), `each account once, in order: ${all}`);
  await insert(db, 'trackerapp_oauth_sessions', { sub: CAT, session_data: {} }); // a sign-in a moment old
  const LEE = 'did:plc:leeleeleeleeleeleeleelee';
  await insert(db, 'trackerapp_oauth_sessions', { sub: LEE, session_data: {} }); // nobody can use it any more
  await db.exec(`ALTER TABLE trackerapp.trackerapp_oauth_sessions DISABLE TRIGGER USER;
    UPDATE trackerapp.trackerapp_oauth_sessions SET updated_at = NOW() - INTERVAL '2 hours' WHERE sub <> '${CAT}';
    ALTER TABLE trackerapp.trackerapp_oauth_sessions ENABLE TRIGGER USER;`);
  await insert(db, 'trackerapp_oauth_state', { key: 'old', state_data: {}, expires_at: '2020-01-01T00:00:00Z' });
  await call(db, 'trackerapp_delete_account', ANN, 'ann-phone');
  const before = await everything(db);
  await db.query('SELECT trackerapp.trackerapp_sweep_sessions()');
  const want = {
    ...before,
    trackerapp_frontend_sessions: before.trackerapp_frontend_sessions.filter((r) => r.token !== 'ben-old'),
    trackerapp_oauth_state: before.trackerapp_oauth_state.filter((r) => r.key !== 'old'),
    // Nor a session as a group of someone who isn't signed in to us; Ben is.
    trackerapp_oauth_sessions: before.trackerapp_oauth_sessions.filter((r) => r.sub !== LEE && !r.sub.startsWith(`group:${CAT}::`)),
  };
  ok(want.trackerapp_oauth_sessions.some((r) => r.sub === `group:${BEN}::${GRP}`) && want.trackerapp_oauth_sessions.length < before.trackerapp_oauth_sessions.length - 1, '(one of each kind to tell apart)');
  compare(want, await everything(db), 'only what has run out; the marks and a sign-in a moment old stay');
  await db.close();
});

await group('a Stripe row with no account never gets one', async () => {
  const db = await seeded();
  await call(db, 'trackerapp_delete_account', ANN, 'ann-phone');
  const apply = (provider, id, did, state) => q(db, `SELECT * FROM trackerapp.trackerapp_apply_entitlement($1,$2,$3,$4,'monthly',NULL,NULL,TRUE,NULL,NULL,NULL,'cus_late',NOW())`, [provider, id, did, state]);
  let [row] = await apply('stripe', 'sub_live_ann', ANN, 'active');
  ok(row.did === null && row.customer_ref === null && row.state === 'active', 'a late event changes its state and gives it nobody back');
  [row] = await apply('stripe', 'sub_live_ben', BEN, 'active');
  ok(row.did === BEN && row.customer_ref === 'cus_late', 'one with an account goes on as today');
  [row] = await apply('stripe', 'sub_new', BEN, 'active');
  ok(row.did === BEN, 'and so does a new one');
  [row] = await apply('apple', 'apple_live_ann', BEN, 'active');
  ok(row.did === BEN, 'Apple\'s can be claimed again (Restore)');
  await db.close();
});

await group('who may call what', async () => {
  const db = await seeded();
  const calls = {
    trackerapp_next_dids: `SELECT * FROM trackerapp.trackerapp_next_dids('', 10)`,
    trackerapp_forget_index: `SELECT trackerapp.trackerapp_forget_index('did:plc:nobody')`,
    trackerapp_refresh_leaderboard: `SELECT trackerapp.trackerapp_refresh_leaderboard()`,
    trackerapp_forget_private: `SELECT trackerapp.trackerapp_forget_private('did:plc:nobody', TRUE)`,
    trackerapp_delete_account: `SELECT trackerapp.trackerapp_delete_account('${ANN}', 'ann-phone')`,
    trackerapp_set_away: `SELECT trackerapp.trackerapp_set_away('did:plc:nobody', 'gone')`,
    trackerapp_sweep_sessions: `SELECT trackerapp.trackerapp_sweep_sessions()`,
    trackerapp_apply_entitlement: `SELECT * FROM trackerapp.trackerapp_apply_entitlement('stripe','x',NULL,'inactive',NULL,NULL,NULL,TRUE,NULL,NULL,NULL,NULL,NULL)`,
    trackerapp_account_dids: 'SELECT * FROM trackerapp.trackerapp_account_dids LIMIT 1',
    trackerapp_away_accounts: 'SELECT * FROM trackerapp.trackerapp_away_accounts LIMIT 1',
    trackerapp_terms_acceptances: 'SELECT * FROM trackerapp.trackerapp_terms_acceptances LIMIT 1',
    trackerapp_account_emails: 'SELECT * FROM trackerapp.trackerapp_account_emails LIMIT 1',
  };
  const made = (await q(db, `SELECT p.proname AS n FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'trackerapp'`)).map((r) => r.n);
  const named = [...readFileSync(FILE_028, 'utf8').matchAll(/CREATE OR REPLACE FUNCTION trackerapp\.(\w+)/g)].map((m) => m[1]);
  ok(named.length === 8 && named.every((n) => calls[n] && made.includes(n)), `every function of 028 is tried here (${named})`);
  const before = await everything(db);
  // The right itself, so that a refusal further in (a table it reads) can't
  // stand for it.
  for (const role of ['anon', 'authenticated']) {
    const open = (await q(db, `SELECT p.proname AS n FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE n.nspname = 'trackerapp' AND p.proname = ANY($2) AND has_function_privilege($1, p.oid, 'EXECUTE')`, [role, named])).map((r) => r.n);
    ok(!open.length, `${role} has no right to call ${open.join(', ') || 'any of them'}`);
    for (const t of ['trackerapp_account_dids', 'trackerapp_away_accounts', 'trackerapp_terms_acceptances', 'trackerapp_account_emails']) {
      const has = (await q(db, `SELECT has_table_privilege($1, $2, 'SELECT, INSERT, UPDATE, DELETE') AS h`, [role, `trackerapp.${t}`]))[0].h;
      ok(has === false, `${role} has no right to ${t}`);
    }
  }
  for (const role of ['anon', 'authenticated']) {
    await db.exec(`RESET ROLE; SET ROLE ${role}`);
    for (const [name, sql] of Object.entries(calls)) {
      ok(/permission denied/.test(await failsWith(db.query(sql)) || ''), `${role} may not use ${name}`);
    }
    ok(/permission denied/.test(await failsWith(db.query(`INSERT INTO trackerapp.trackerapp_away_accounts (did, said) VALUES ('${BEN}', 'gone')`)) || ''), `${role} can't write trackerapp_away_accounts`);
    await db.exec('RESET ROLE');
  }
  compare(before, await everything(db), 'nothing changed by the attempts');
  await db.exec('REVOKE ALL ON trackerapp.trackerapp_challenge_leaderboard FROM service_role; GRANT SELECT ON trackerapp.trackerapp_challenge_leaderboard TO service_role; SET ROLE service_role');
  ok(/must be owner|permission denied/.test(await failsWith(db.query('REFRESH MATERIALIZED VIEW trackerapp.trackerapp_challenge_leaderboard')) || ''), '(the server\'s key can\'t refresh the board by itself)');
  for (const [name, sql] of Object.entries(calls)) {
    const e = await failsWith(db.query(sql));
    ok(e === null, `the server's key may use ${name} (${e})`);
  }
  await db.exec('RESET ROLE');
  const definer = (await q(db, `SELECT p.proname AS n FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'trackerapp' AND p.prosecdef`)).map((r) => r.n);
  ok(definer.join() === 'trackerapp_refresh_leaderboard', `only the refresh runs as its owner: ${definer}`);
  await db.close();
});

await group('sql/034: an address someone asked us not to keep is never kept again', async () => {
  const db = await seeded();
  const T = 'trackerapp.trackerapp_account_emails';
  const row = async (did) => (await q(db, `SELECT email, email_confirmed, news_opt_in, notify_opt_in, withheld FROM ${T} WHERE did = $1`, [did]))[0];
  // The backend's writes, as PostgREST runs them: only the columns they name
  // (lib/account-email.js#saveAccountEmail, setEmailChoices, forgetAccountEmail).
  const keep = (did, email) => db.query(
    `INSERT INTO ${T} (did, email, email_confirmed, updated_at) VALUES ($1, $2, TRUE, NOW())
     ON CONFLICT (did) DO UPDATE SET email = EXCLUDED.email, email_confirmed = EXCLUDED.email_confirmed, updated_at = EXCLUDED.updated_at`, [did, email]);
  const choose = (did, yes) => db.query(`UPDATE ${T} SET news_opt_in = $2, news_opt_in_at = NOW(), notify_opt_in = $2, notify_opt_in_at = NOW() WHERE did = $1`, [did, yes]);
  const forget = (did) => db.query(`DELETE FROM ${T} WHERE did = $1 AND withheld = FALSE`, [did]);
  ok((await row(ANN)).email === 'ann@example.com' && (await row(ANN)).withheld === false, 'kept, and not withheld, to begin with');
  await keep(ANN, 'ann@new.example');
  ok((await row(ANN)).email === 'ann@new.example' && (await row(ANN)).news_opt_in === true, 'a later sign-in brings a new address, and leaves the choices');
  ok(/address_or_withheld/.test(await failsWith(db.query(`UPDATE ${T} SET email = NULL WHERE did = $1`, [BEN])) || ''), 'a row that is not withheld always has an address');
  await db.query(`UPDATE ${T} SET withheld = TRUE WHERE did = $1`, [ANN]);
  let r = await row(ANN);
  ok(r.email === null && r.email_confirmed === false && r.news_opt_in === false && r.notify_opt_in === false && r.withheld === true, 'withheld by hand: the address goes at once, and both choices with it');
  await keep(ANN, 'ann@again.example');
  r = await row(ANN);
  ok(r.email === null && r.email_confirmed === false && r.withheld === true, 'a later sign-in keeps nothing');
  await choose(ANN, true);
  r = await row(ANN);
  ok(r.news_opt_in === false && r.notify_opt_in === false && r.email === null, 'nor can a choice be turned on');
  await forget(ANN);
  ok((await row(ANN))?.withheld === true, 'a sign-in with no address leaves the mark where it is');
  ok((await q(db, `SELECT count(*)::int AS n FROM ${T} WHERE news_opt_in AND email_confirmed`))[0].n === 0 && (await row(BEN)).email === 'ben@example.com', 'nobody withheld is on a mailing run, and the other account is as it was');
  await db.query(`UPDATE ${T} SET withheld = FALSE, email = 'ann@back.example' WHERE did = $1`, [ANN]);
  await keep(ANN, 'ann@back.example');
  ok((await row(ANN)).email === 'ann@back.example' && (await row(ANN)).news_opt_in === false, 'put back by hand, the next sign-in keeps it again, the choices off until made again');
  await forget(BEN);
  ok((await row(BEN)) === undefined, 'an account with no address any more loses its row');
  await db.exec(readFileSync(join(SQL, '034_terms_and_email.sql'), 'utf8'));
  ok((await row(ANN)).email === 'ann@back.example' && (await row(ANN)).withheld === false, 'run again: the same');
  await db.close();
});

await group('sql/033: the feeds hold public check-ins of trackers that are public now', async () => {
  const db = await project();
  await run028(db);
  const uri = (coll, rkey) => `at://${ANN}/${NS}.${coll}/${rkey}`;
  const rec = (coll, rkey, more) => ({ did: ANN, handle: 'ann.example', collection: `${NS}.${coll}`, type: coll, cid: 'c', uri: uri(coll, rkey), created_at: '2026-01-01T00:00:00Z', record: {}, ...more });
  await insert(db, 'trackerapp_tracker_records', rec('number', 'run', { kind: 'number', name: 'Run', visibility: 'public' }));
  await insert(db, 'trackerapp_tracker_records', rec('number', 'mood', { kind: 'number', name: 'Mood', visibility: 'unlisted' }));
  const log = (rkey, tracker, visibility) => insert(db, 'trackerapp_entry_records', rec('entry', rkey, { tracker_uri: uri('number', tracker), tracker_kind: 'number', entry_date: '2026-01-02', value: 1, visibility }));
  await log('r1', 'run', 'public');
  await log('r2', 'run', 'unlisted');
  await log('m1', 'mood', 'public');
  await log('x1', 'gone', 'public');
  const seen = async (role) => { await db.exec(`SET ROLE ${role}`); try { return (await q(db, `SELECT uri FROM trackerapp.trackerapp_feed_entries`)).map((r) => r.uri.split('/').pop()).sort().join(' '); } finally { await db.exec('RESET ROLE'); } };
  ok(await seen('anon') === 'r1 x1' && await seen('authenticated') === 'r1 x1', `public of a public tracker, or of one not indexed (${await seen('anon')})`);
  const turn = (v) => db.exec(`UPDATE trackerapp.trackerapp_tracker_records SET visibility = ${v} WHERE uri = '${uri('number', 'run')}'`);
  await turn(`'unlisted'`);
  ok(await seen('anon') === 'x1', 'taken off the profile, its old ones go');
  await turn('NULL');
  ok(await seen('anon') === 'x1', 'no visibility is not public');
  await turn(`'public'`);
  ok(await seen('anon') === 'r1 x1', 'and back: what was public returns, what was not stays out');
  const cols = async (t) => (await q(db, `SELECT column_name AS c FROM information_schema.columns WHERE table_schema = 'trackerapp' AND table_name = $1`, [t])).map((r) => r.c).sort().join(' ');
  // But first_seen_at (sql/041), which no feed reads.
  ok(await cols('trackerapp_feed_entries') === (await cols('trackerapp_entry_records')).replace('first_seen_at ', ''), 'every column of the entries: a migration that adds one makes the view again');
  await db.exec(readFileSync(join(SQL, '033_feed_view.sql'), 'utf8'));
  ok(await seen('anon') === 'r1 x1', 'run again: the same');
  await db.close();
});

await group('sql/032: Bluesky follows and blocks counted here', async () => {
  const db = await project();
  await run028(db);
  const [MIA, JO, KIM, NEW, FAR, RUDE] = ['mia', 'jo', 'kim', 'new', 'far', 'rude'].map((n) => `did:plc:${n}`);
  const T = 'trackerapp.trackerapp_';
  const here = (p = 'anon') => async (dids) => { await db.exec(`SET ROLE ${p}`); try { return await call(db, 'trackerapp_accounts_here', dids); } finally { await db.exec('RESET ROLE'); } };
  ok(await here()([JO]) === null, 'with no settings indexed nobody can say who is here: NULL');
  const settings = (did, more = {}) => insert(db, 'trackerapp_graph_settings', { did, handle: `${did.slice(8)}.example`, collection: `${NS}.preferences`, uri: `at://${did}/${NS}.preferences/self`, ...more });
  const own = (kind, did, to) => insert(db, `trackerapp_${kind}_records`, { did, handle: 'x', collection: `${NS}.${kind}`, type: kind, cid: 'c', uri: `at://${did}/${NS}.${kind}/${to.slice(8)}`, subject_did: to, created_at: '2026-01-01T00:00:00Z', record: {} });
  const bsky = (kind, did, to, rkey = to.slice(8), seen = '2026-12-01T00:00:00Z') => insert(db, `trackerapp_bsky_${kind}_records`, { uri: `at://${did}/app.bsky.graph.${kind}/${rkey}`, did, subject_did: to, seen_at: seen });
  const edges = async (kind) => { await db.exec('SET ROLE anon'); try { return (await q(db, `SELECT did, subject_did FROM ${T}${kind}_edges`)).map((r) => `${r.did.slice(8)}>${r.subject_did.slice(8)}`).sort().join(' '); } finally { await db.exec('RESET ROLE'); } };
  const told = async () => (await q(db, `SELECT actor_did, recipient_did, reason_uri FROM ${T}notifications WHERE type = 'follow'`)).map((r) => `${r.actor_did.slice(8)}>${r.recipient_did.slice(8)}`).sort().join(' ');
  const say = (did, set) => db.exec(`UPDATE ${T}graph_settings SET ${set} WHERE did = '${did}'`);
  await settings(MIA, { follows: true, blocks: true });
  for (const did of [JO, NEW, RUDE]) await settings(did);
  await insert(db, 'trackerapp_tracker_records', { did: KIM, handle: 'kim.example', collection: `${NS}.number`, type: 'number', kind: 'number', cid: 'c', uri: `at://${KIM}/${NS}.number/a`, name: 'Run', visibility: 'public', created_at: '2026-01-01T00:00:00Z', record: {} });
  ok(JSON.stringify(await here()([KIM, FAR, JO, JO])) === JSON.stringify([JO, KIM].sort()), 'someone with settings or a tracker is here, someone with neither isn\'t');
  ok(JSON.stringify(await here()([])) === '[]' && JSON.stringify(await here()(null)) === '[]', 'of nobody: nobody, not NULL');

  for (const to of [JO, KIM, FAR, RUDE, MIA]) await bsky('follow', MIA, to);
  await bsky('follow', MIA, JO, 'again');
  await bsky('block', MIA, RUDE);
  await bsky('block', MIA, RUDE, 'again');
  await bsky('block', MIA, FAR);
  await bsky('follow', JO, MIA); // left from before Jo turned it off
  await bsky('block', JO, KIM);
  ok(await edges('block') === 'mia>far mia>rude', `blocks: once each, of someone not here too, none of one who has it off (${await edges('block')})`);
  ok(await edges('follow') === 'mia>jo mia>kim', `follows: once each, of those who are here, never oneself or one they block (${await edges('follow')})`);
  await own('follow', MIA, JO);
  await own('block', MIA, RUDE);
  await own('follow', KIM, FAR);
  ok(await edges('block') === 'mia>far mia>rude' && await edges('follow') === 'kim>far mia>jo mia>kim', 'one made here as well counts once, and one made here alone as before');

  ok(await call(db, 'trackerapp_settle_graph', MIA, null, null) === 1 && await told() === 'mia>kim', `each who is followed is told, unless a follow made here told them (${await told()})`);
  ok(await call(db, 'trackerapp_settle_graph', MIA, null, null) === 0 && await told() === 'mia>kim', 'once');
  await settings(FAR);
  await say(MIA, `unblocked = ARRAY['${FAR}'], unfollowed = ARRAY['${KIM}']`);
  ok(await edges('block') === 'mia>rude' && await edges('follow') === 'kim>far mia>far mia>jo', 'undone here: neither counts');
  await call(db, 'trackerapp_settle_graph', MIA, null, null);
  ok(await told() === 'mia>far', `and the notice goes with it (${await told()})`);
  await own('block', MIA, KIM);
  await own('follow', MIA, KIM);
  ok(!(await edges('follow')).includes('mia>kim'), 'a block hides a follow made here too');

  const at = '2026-12-10T00:00:00Z';
  await db.exec(`UPDATE ${T}bsky_follow_records SET seen_at = '${at}' WHERE did = '${MIA}' AND subject_did = '${FAR}'`);
  await call(db, 'trackerapp_settle_graph', MIA, at, null);
  const left = async (kind) => (await q(db, `SELECT DISTINCT subject_did FROM ${T}bsky_${kind}_records WHERE did = '${MIA}'`)).map((r) => r.subject_did.slice(8)).sort().join(' ');
  ok(await left('follow') === 'far' && await left('block') === 'far rude', 'after a whole reading what it didn\'t see goes, of that list alone');
  const row = async () => (await q(db, `SELECT follows_read_at AS f, blocks_read_at AS b FROM ${T}graph_settings WHERE did = '${MIA}'`))[0];
  ok(new Date((await row()).f).toISOString() === '2026-12-10T00:00:00.000Z' && (await row()).b === null, 'and when is kept');
  await call(db, 'trackerapp_settle_graph', MIA, null, at);
  ok((await row()).f !== null && (await row()).b !== null && await left('block') === '', 'of each');
  await say(MIA, 'follows = FALSE');
  ok(await edges('follow') === 'kim>far mia>jo', 'off: none counts at once');
  await call(db, 'trackerapp_settle_graph', MIA, null, null);
  ok(await left('follow') === '' && (await row()).f === null && (await row()).b !== null && await told() === '', 'and the copy goes with its notices');

  await say(JO, 'follows = TRUE');
  await call(db, 'trackerapp_settle_graph', JO, null, null);
  ok(await told() === 'jo>mia', '(Jo now)');
  await db.exec(`DELETE FROM ${T}graph_settings WHERE did = '${JO}'`);
  ok((await q(db, `SELECT 1 FROM ${T}bsky_follow_records WHERE did = '${JO}'`)).length === 0, 'settings deleted: the copy goes with them');
  ok(await call(db, 'trackerapp_settle_graph', JO, null, null) === null && await told() === '', 'and so do the notices');

  for (const role of ['anon', 'authenticated']) {
    await db.exec(`SET ROLE ${role}`);
    ok(/permission denied/.test(await failsWith(db.query(`SELECT trackerapp.trackerapp_settle_graph('${MIA}')`)) || ''), `${role} may not settle`);
    for (const t of ['graph_settings', 'bsky_follow_records', 'bsky_block_records']) {
      const gone = await db.query(`DELETE FROM ${T}${t}`).then((r) => r.affectedRows, () => 0);
      ok(!gone, `${role} deletes nothing of ${t}`);
      ok(await failsWith(db.query(`INSERT INTO ${T}${t} ${t === 'graph_settings' ? `(did, collection, uri) VALUES ('${FAR}x', 'c', 'u')` : `(uri, did, subject_did) VALUES ('u', '${MIA}', '${JO}')`}`)), `${role} writes nothing to ${t}`);
    }
    await db.exec('RESET ROLE');
  }
  await db.exec('SET ROLE service_role');
  ok(await call(db, 'trackerapp_settle_graph', MIA, null, null) !== null, 'the consumer\'s key may');
  await db.exec('RESET ROLE');

  // Many people, each following many: what the app asks for stays quick.
  await db.exec(`INSERT INTO ${T}graph_settings (did, collection, uri, follows, blocks) SELECT 'did:plc:u' || i, 'c', 'at://u' || i, TRUE, TRUE FROM generate_series(1, 200) i;
    INSERT INTO ${T}bsky_follow_records (uri, did, subject_did) SELECT 'at://u' || i || '/f/' || n, 'did:plc:u' || i, 'did:plc:u' || (n * 7 % 2000) FROM generate_series(1, 200) i, generate_series(1, 300) n;
    INSERT INTO ${T}bsky_block_records (uri, did, subject_did) SELECT 'at://u' || i || '/b/' || n, 'did:plc:u' || i, 'did:plc:z' || n FROM generate_series(1, 200) i, generate_series(1, 100) n; ANALYZE;`);
  const time = async (sql) => { const t = performance.now(); await q(db, sql); return Math.round(performance.now() - t); };
  const took = [
    await time(`SELECT did, subject_did FROM ${T}follow_edges WHERE did = 'did:plc:u5' LIMIT 1000`),
    await time(`SELECT did, subject_did FROM ${T}follow_edges WHERE subject_did = 'did:plc:u5' LIMIT 1000`),
    await time(`SELECT did FROM ${T}block_edges WHERE subject_did = 'did:plc:z5' LIMIT 1000`),
    await time(`SELECT count(*) FROM ${T}follow_edges WHERE subject_did = 'did:plc:u7'`),
    await time(`SELECT trackerapp.trackerapp_settle_graph('did:plc:u5')`),
  ];
  ok(took.every((ms) => ms < 500), `with 60,000 follows and 20,000 blocks no question takes long (${took} ms)`);
  console.log(`    their follows, their followers, who blocks them, the count, settling: ${took.join(', ')} ms (WASM)`);
  await db.close();
});

await group(`with ${ENTRIES.toLocaleString('en')} entries of theirs`, async () => {
  const db = await seeded();
  await db.exec(`
    INSERT INTO trackerapp.trackerapp_entry_records (did, handle, collection, uri, tracker_uri, tracker_kind, entry_date, value, record)
    SELECT d.did, 'x.example', '${NS}.entry', 'at://' || d.did || '/${NS}.entry/n' || i, 'at://' || d.did || '/${NS}.number/run', 'number',
           DATE '2026-01-01' + (i % 700), i % 40, jsonb_build_object('note', repeat('x', 200))
      FROM generate_series(1, ${ENTRIES}) i, (VALUES ('${ANN}'), ('${BEN}')) d(did);
    INSERT INTO trackerapp.trackerapp_notifications (key, recipient_did, actor_did, type, reason_uri)
    SELECT 'n' || i, CASE WHEN i % 2 = 0 THEN '${ANN}' ELSE '${BEN}' END, '${CAT}', 'like', 'at://x/' || i FROM generate_series(1, ${ENTRIES}) i;
    ANALYZE;`);
  const time = async (fn) => { const t = performance.now(); const r = await fn(); return [Math.round(performance.now() - t), r]; };
  // One stranger's notice, and fifty together, as the consumer asks.
  const among = (n) => `SELECT did FROM trackerapp.trackerapp_account_dids WHERE did IN (${Array.from({ length: n }, (_, i) => `'did:plc:stranger${i}'`)}) LIMIT 1`;
  const [look] = await time(() => q(db, among(1)));
  const [looks] = await time(() => q(db, among(50)));
  const plan = (await q(db, `EXPLAIN ${among(1)}`)).concat(await q(db, `EXPLAIN ${among(50)}`)).map((r) => r['QUERY PLAN']).join('\n');
  ok(!/Seq Scan on trackerapp_(entry|notif)/.test(plan), `a stranger's notice reads no big table through:\n${plan}`);
  const [page] = await time(() => q(db, `SELECT * FROM trackerapp.trackerapp_next_dids('', 500)`));
  const [refresh] = await time(() => call(db, 'trackerapp_refresh_leaderboard'));
  const [took, r] = await time(() => call(db, 'trackerapp_delete_account', ANN, 'ann-phone'));
  ok(r.rows === ENTRIES + 17, `all of them (${r.rows})`);
  ok((await q(db, `SELECT COUNT(*)::int AS n FROM trackerapp.trackerapp_entry_records WHERE did = $1`, [BEN]))[0].n === ENTRIES + 2, 'the other account\'s stay');
  ok(took < 8000, `inside the API roles' own 8 s, in WASM (${took} ms)`);
  console.log(`    deleted in ${took} ms; the board in ${refresh} ms; "is it ours?" in ${look} ms, of fifty in ${looks} ms; a page of accounts in ${page} ms (WASM, one core)`);
  await db.close();
});

console.log(`\n${checks - failures}/${checks} checks passed`);
process.exit(failures ? 1 : 0);
