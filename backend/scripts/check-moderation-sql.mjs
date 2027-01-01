#!/usr/bin/env node
/**
 * check-moderation-sql: sql/038 run for real, in PGlite, and read as the app
 * reads it (the `anon` role, through row security) and as the backend does
 * (the service role).
 *
 * What it proves: a hidden record, an account kept off feeds and an account
 * that isn't shown are each left out of exactly what sql/038 says, for every
 * client that reads the index; lifting one puts it all back; the list itself
 * can't be read or changed by the app's key; and a NULL column is never read
 * as hidden.
 *
 * PGlite is not in package.json: without it this says so and passes, as
 * check-account-sql.mjs does.
 *
 *   npm i --no-save --no-package-lock @electric-sql/pglite
 *   node scripts/check-moderation-sql.mjs
 */
import { createRequire } from 'node:module';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const SQL = join(HERE, '..', '..', 'sql');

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
if (!lib) {
  console.log('sql/038 was NOT run here: PGlite isn\'t installed (npm i --no-save --no-package-lock @electric-sql/pglite).');
  process.exit(0);
}

let passed = 0;
let failed = 0;
const ok = (cond, what) => {
  if (cond) passed += 1;
  else { failed += 1; console.log(`  ✗ ${what}`); }
};
const same = (a, b, what) => ok(JSON.stringify(a) === JSON.stringify(b), `${what}\n      got  ${JSON.stringify(a)}\n      want ${JSON.stringify(b)}`);
async function group(name, fn) {
  const before = failed;
  try { await fn(); } catch (e) { failed += 1; console.log(`  ✗ ${name} threw: ${e.message}`); }
  console.log(`${failed === before ? '✓' : '✗'} ${name}`);
}

const FILES = readdirSync(SQL).filter((f) => /^\d{3}_[a-z0-9_]+\.sql$/.test(f)).sort();
const FILE_038 = FILES.find((f) => f.startsWith('038_'));

/** A Supabase project as the migrations find it (check-account-sql.mjs#project). */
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
  for (const f of FILES) {
    try { await db.exec(readFileSync(join(SQL, f), 'utf8')); } catch (e) { throw new Error(`${f}: ${e.message}`); }
  }
  return db;
}
const q = async (db, sql, params) => (await db.query(sql, params)).rows;
/** Read as a role, then be the owner again. */
async function as(db, role, sql, params) {
  await db.exec(`SET ROLE ${role}`);
  try { return await q(db, sql, params); } finally { await db.exec('SET ROLE project_owner'); }
}
const anon = (db, sql, params) => as(db, 'anon', sql, params);
const server = (db, sql, params) => as(db, 'service_role', sql, params);
const failsWith = async (p) => { try { await p; return null; } catch (e) { return e.message; } };
/** One column of what a role reads, sorted. */
const col = async (db, role, sql, params) => (await as(db, role, sql, params)).map((r) => Object.values(r)[0]).sort();

async function insert(db, table, row) {
  const cols = Object.keys(row);
  const isJson = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);
  await db.query(`INSERT INTO trackerapp.${table} (${cols.join(', ')}) VALUES (${cols.map((c, i) => (isJson(row[c]) ? `$${i + 1}::jsonb` : `$${i + 1}`)).join(', ')})`,
    cols.map((c) => (isJson(row[c]) ? JSON.stringify(row[c]) : row[c])));
}

/* ── Three people, a moderator, and something in every table a rule reads ── */

const NS = 'app.ethogram';
const MIRA = 'did:plc:miramiramiramiramiramira';
const JONAS = 'did:plc:jonasjonasjonasjonasjona';
const ALEX = 'did:plc:alexalexalexalexalexalex';
const MOD = 'did:plc:modmodmodmodmodmodmodmod';
const at = (did, coll, rkey) => `at://${did}/${NS}.${coll}/${rkey}`;
const RUN = at(MIRA, 'number', 'run');
const SWIM = at(JONAS, 'number', 'swim');
const E1 = at(MIRA, 'entry', 'e1');
const E2 = at(MIRA, 'entry', 'e2');
const J1 = at(JONAS, 'entry', 'j1');
const LOOSE = at(ALEX, 'entry', 'loose'); // an entry whose tracker was never indexed
const K1 = at(JONAS, 'comment', 'k1'); // Jonas on Mira's e1
const K2 = at(ALEX, 'comment', 'k2'); // Alex on Mira's e1
const K3 = at(ALEX, 'comment', 'k3'); // Alex on Jonas's j1
const C1 = at(JONAS, 'challenge', 'c1');

async function seeded() {
  const db = await project();
  const rec = (did, coll, rkey, more = {}) => ({
    did, handle: `${did.slice(8, 12)}.example`, collection: `${NS}.${coll}`, type: coll, cid: `cid-${rkey}`, uri: at(did, coll, rkey),
    created_at: '2026-06-01T00:00:00Z', record: { $type: `${NS}.${coll}` }, ...more,
  });
  await insert(db, 'trackerapp_tracker_records', rec(MIRA, 'number', 'run', { kind: 'number', name: 'Run', visibility: 'public' }));
  await insert(db, 'trackerapp_tracker_records', rec(JONAS, 'number', 'swim', { kind: 'number', name: 'Swim', visibility: 'public' }));
  const entry = (did, rkey, tracker, day) => insert(db, 'trackerapp_entry_records', rec(did, 'entry', rkey, { tracker_uri: tracker, tracker_kind: 'number', entry_date: day, value: 5, visibility: 'public' }));
  await entry(MIRA, 'e1', RUN, '2026-06-02');
  await entry(MIRA, 'e2', RUN, '2026-06-03');
  await entry(JONAS, 'j1', SWIM, '2026-06-02');
  await entry(ALEX, 'loose', null, '2026-06-02');
  await insert(db, 'trackerapp_comment_records', rec(JONAS, 'comment', 'k1', { subject: E1, subject_did: MIRA, subject_collection: `${NS}.entry`, text: 'rude', visibility: 'public' }));
  await insert(db, 'trackerapp_comment_records', rec(ALEX, 'comment', 'k2', { subject: E1, subject_did: MIRA, subject_collection: `${NS}.entry`, text: 'well run', visibility: 'public' }));
  await insert(db, 'trackerapp_comment_records', rec(ALEX, 'comment', 'k3', { subject: J1, subject_did: JONAS, subject_collection: `${NS}.entry`, text: 'nice swim', visibility: 'public' }));
  await insert(db, 'trackerapp_like_records', rec(JONAS, 'like', 'l1', { subject: E1, subject_did: MIRA }));
  await insert(db, 'trackerapp_like_records', rec(ALEX, 'like', 'l2', { subject: J1, subject_did: JONAS }));
  await insert(db, 'trackerapp_follow_records', rec(JONAS, 'follow', 'f1', { subject_did: MIRA }));
  await insert(db, 'trackerapp_follow_records', rec(MIRA, 'follow', 'f2', { subject_did: JONAS }));
  await insert(db, 'trackerapp_follow_records', rec(ALEX, 'follow', 'f3', { subject_did: MIRA }));
  await insert(db, 'trackerapp_challenge_records', rec(JONAS, 'challenge', 'c1', { name: 'Laps', substrate: 'number', goal: { type: 'reach' }, visibility: 'public' }));
  await insert(db, 'trackerapp_challenge_participant_records', rec(JONAS, 'challengeParticipant', 'p1', { challenge_uri: C1, tracker_uri: SWIM, tracker_kind: 'number' }));
  await insert(db, 'trackerapp_challenge_participant_records', rec(MIRA, 'challengeParticipant', 'p2', { challenge_uri: C1, tracker_uri: RUN, tracker_kind: 'number' }));
  await insert(db, 'trackerapp_folder_records', rec(JONAS, 'folder', 'body', { name: 'Body' }));
  await insert(db, 'trackerapp_progress_records', rec(JONAS, 'progress', 'self', { claimed_level: 2 }));
  // To Mira: Jonas's reply, and one with no actor at all.
  await insert(db, 'trackerapp_notifications', { key: 'k1>mira', recipient_did: MIRA, type: 'comment', actor_did: JONAS, subject_uri: E1, reason_uri: K1 });
  await insert(db, 'trackerapp_notifications', { key: 'system>mira', recipient_did: MIRA, type: 'referral', actor_did: null, subject_uri: null, reason_uri: null });
  await insert(db, 'trackerapp_notifications', { key: 'k2>mira', recipient_did: MIRA, type: 'comment', actor_did: ALEX, subject_uri: E1, reason_uri: K2 });
  // To Jonas: Alex's reply under his check-in.
  await insert(db, 'trackerapp_notifications', { key: 'k3>jonas', recipient_did: JONAS, type: 'comment', actor_did: ALEX, subject_uri: J1, reason_uri: K3 });
  // Jonas invited Mira, Mira invited Alex; Jonas blocks Alex, here and on Bluesky; two accounts' graph settings.
  await insert(db, 'trackerapp_referral_records', rec(MIRA, 'referral', 'self', { referrer_did: JONAS }));
  await insert(db, 'trackerapp_referral_records', rec(ALEX, 'referral', 'self', { referrer_did: MIRA }));
  await insert(db, 'trackerapp_block_records', rec(JONAS, 'block', 'b1', { subject_did: ALEX }));
  for (const did of [JONAS, MIRA]) {
    await insert(db, 'trackerapp_graph_settings', { did, handle: `${did.slice(8, 12)}.example`, collection: `${NS}.preferences`, uri: at(did, 'preferences', 'self'), follows: true, blocks: true });
  }
  await insert(db, 'trackerapp_bsky_block_records', { uri: `at://${JONAS}/app.bsky.graph.block/b1`, did: JONAS, subject_did: ALEX });
  // Reports: two about Jonas's check-in, one about his reply, one about him, one about Mira.
  const report = (by, type, did, uri, reason) => insert(db, 'trackerapp_reports', { reporter_did: by, subject_type: type, subject_did: did, subject_uri: uri, reason });
  await report(ALEX, 'entry', JONAS, J1, 'spam');
  await report(MIRA, 'entry', JONAS, J1, 'harassment');
  await report(MIRA, 'comment', JONAS, K1, 'harassment');
  await report(ALEX, 'account', JONAS, null, 'spam');
  await report(ALEX, 'account', MIRA, null, 'other');
  await db.query('SELECT trackerapp.trackerapp_refresh_leaderboard()');
  return db;
}

const moderate = (db, ...args) => server(db, `SELECT trackerapp.trackerapp_moderate(${args.map((_, i) => `$${i + 1}`).join(', ')}) AS r`, args).then((r) => r[0].r);
const lift = (db, id, reopen = false) => server(db, 'SELECT trackerapp.trackerapp_moderation_lift($1, $2, $3) AS r', [MOD, id, reopen]).then((r) => r[0].r);
const openReports = async (db) => (await q(db, `SELECT subject_type || ':' || COALESCE(subject_uri, subject_did) AS s FROM trackerapp.trackerapp_reports WHERE status = 'open' ORDER BY id`)).map((r) => r.s);

/** What the app's key reads, by surface. */
async function seen(db, role = 'anon') {
  const c = (sql) => col(db, role, sql);
  return {
    entries: await c('SELECT uri FROM trackerapp.trackerapp_entry_records'),
    feed: await c('SELECT uri FROM trackerapp.trackerapp_feed_entries'),
    profileEntries: await c('SELECT uri FROM trackerapp.trackerapp_profile_entries'),
    trackers: await c('SELECT uri FROM trackerapp.trackerapp_tracker_records'),
    discover: await c('SELECT uri FROM trackerapp.trackerapp_tracker_discovery'),
    profileTrackers: await c('SELECT uri FROM trackerapp.trackerapp_profile_trackers'),
    comments: await c('SELECT uri FROM trackerapp.trackerapp_comment_records'),
    likes: await c('SELECT did FROM trackerapp.trackerapp_like_records'),
    follows: await c(`SELECT did || '>' || subject_did FROM trackerapp.trackerapp_follow_records`),
    followEdges: await c(`SELECT did || '>' || subject_did FROM trackerapp.trackerapp_follow_edges`),
    challenges: await c('SELECT uri FROM trackerapp.trackerapp_challenge_records'),
    startingSoon: await c('SELECT uri FROM trackerapp.trackerapp_challenge_discovery'),
    participants: await c('SELECT did FROM trackerapp.trackerapp_challenge_participant_records'),
    standings: await c('SELECT participant_did FROM trackerapp.trackerapp_challenge_standings'),
    // The materialized board: the server's alone since sql/038, whoever asks here.
    board: await col(db, 'service_role', 'SELECT participant_did FROM trackerapp.trackerapp_challenge_leaderboard'),
    folders: await c('SELECT did FROM trackerapp.trackerapp_folder_records'),
    progress: await c('SELECT did FROM trackerapp.trackerapp_progress_records'),
    notifications: await c('SELECT key FROM trackerapp.trackerapp_notifications'),
    levels: await c('SELECT did FROM trackerapp.trackerapp_levels'),
    leaderboard: await c('SELECT did FROM trackerapp.trackerapp_xp_leaderboard'),
    invited: await c('SELECT did FROM trackerapp.trackerapp_referral_records'),
    inviters: await c('SELECT referrer_did FROM trackerapp.trackerapp_referrals'),
    blocks: await c('SELECT did FROM trackerapp.trackerapp_block_records'),
    bskyBlocks: await c('SELECT did FROM trackerapp.trackerapp_bsky_block_records'),
    blockEdges: await c(`SELECT did || '>' || subject_did FROM trackerapp.trackerapp_block_edges`),
    graph: await c('SELECT did FROM trackerapp.trackerapp_graph_settings'),
    here: (await as(db, role, 'SELECT trackerapp.trackerapp_accounts_here($1) AS r', [[MIRA, JONAS, ALEX]]))[0].r,
  };
}
const without = (all, ...gone) => all.filter((x) => !gone.includes(x));
/** The tables sql/038 puts a read rule on (its section 4). */
const RULED = [
  'tracker_records', 'entry_records', 'challenge_records', 'challenge_participant_records', 'folder_records', 'comment_records',
  'like_records', 'follow_records', 'bsky_follow_records', 'block_records', 'bsky_block_records', 'graph_settings',
  'referral_records', 'progress_records', 'group_declarations', 'notifications',
].map((t) => `trackerapp_${t}`);

console.log(`${(await q(new lib.PGlite(), 'SELECT version() AS v'))[0].v.split(' on ')[0]}, sql/001 to ${FILE_038}`);

await group('with nothing hidden, the app reads what it read before', async () => {
  const db = await seeded();
  const all = await seen(db);
  same(all, await seen(db, 'service_role'), 'the app\'s key and the server\'s read the same');
  same(all.entries, [LOOSE, J1, E1, E2].sort(), 'every entry');
  same(all.feed, all.entries, 'the feed holds them all');
  same(all.standings, [JONAS, MIRA].sort(), 'both are on the board');
  same(all.standings, all.board, 'which is the whole board');
  same(all.inviters, [JONAS, MIRA].sort(), 'both inviters are counted');
  same(all.leaderboard, all.levels, 'the leaderboard is the levels view');
  same((await anon(db, 'SELECT trackerapp.trackerapp_moderated($1, $2) AS r', [[JONAS, MIRA], [J1, E1]]))[0].r, { dids: [], uris: [] }, 'asked, nothing is hidden');
  same((await anon(db, 'SELECT trackerapp.trackerapp_moderated() AS r'))[0].r, { dids: [], uris: [] }, 'asked about nothing, it answers nothing');
  same((await anon(db, 'SELECT trackerapp.trackerapp_moderated(NULL, NULL) AS r'))[0].r, { dids: [], uris: [] }, 'nor for NULL lists');
  await db.close();
});

await group('the list is the server\'s alone', async () => {
  const db = await seeded();
  await moderate(db, MOD, 'stop', 'account', JONAS);
  for (const role of ['anon', 'authenticated']) {
    ok(/permission denied/.test(await failsWith(as(db, role, 'SELECT * FROM trackerapp.trackerapp_moderation_actions')) || ''), `${role} can't read the list`);
    ok(/permission denied/.test(await failsWith(as(db, role, `INSERT INTO trackerapp.trackerapp_moderation_actions (action, subject_type, subject_did, actor_did) VALUES ('stop', 'account', '${MIRA}', '${ALEX}')`)) || ''), `${role} can't write to it`);
    ok(/permission denied/.test(await failsWith(as(db, role, `UPDATE trackerapp.trackerapp_moderation_actions SET lifted_at = NOW()`)) || ''), `${role} can't lift what stands`);
    ok(/permission denied/.test(await failsWith(as(db, role, `SELECT trackerapp.trackerapp_moderate('${ALEX}', 'stop', 'account', '${MIRA}')`)) || ''), `${role} can't act`);
    ok(/permission denied/.test(await failsWith(as(db, role, 'SELECT trackerapp.trackerapp_moderation_lift($1, 1, FALSE)', [ALEX])) || ''), `${role} can't undo`);
    ok(/permission denied/.test(await failsWith(as(db, role, 'SELECT * FROM trackerapp.trackerapp_reports')) || ''), `${role} still can't read reports`);
  }
  // The whole list can only be asked for where the API can't reach.
  const listers = await q(db, `SELECT n.nspname AS s, p.proname AS f FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE p.proname LIKE 'moderation_%' ORDER BY 2`);
  same(listers.map((r) => `${r.s}.${r.f}`), ['trackerapp_private.moderation_hidden', 'trackerapp_private.moderation_limited', 'trackerapp_private.moderation_stopped'], 'the three that answer a whole list are in trackerapp_private');
  const inApi = await q(db, `SELECT p.proname AS f, pg_get_function_result(p.oid) AS r FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'trackerapp' AND p.proname LIKE '%moderat%' ORDER BY 1`);
  same(inApi.map((r) => r.f), ['trackerapp_moderate', 'trackerapp_moderated', 'trackerapp_moderation_lift'], 'the exposed schema has the probe and the two the server calls');
  same((await anon(db, 'SELECT trackerapp.trackerapp_moderated($1, $2) AS r', [[MIRA], []]))[0].r, { dids: [], uris: [] }, 'the probe says nothing of an account it wasn\'t asked about');
  const many = Array.from({ length: 200 }, (_, i) => `did:plc:filler${i}`);
  same((await anon(db, 'SELECT trackerapp.trackerapp_moderated($1, $2) AS r', [[...many, JONAS], []]))[0].r, { dids: [], uris: [] }, 'and reads 200 of a list, no more');
  same((await anon(db, 'SELECT trackerapp.trackerapp_moderated($1, $2) AS r', [[JONAS, JONAS], []]))[0].r, { dids: [JONAS], uris: [] }, 'asked twice, it answers once');
  await db.close();
});

await group('a hidden check-in: gone for everyone, with what hangs off it', async () => {
  const db = await seeded();
  const before = await seen(db);
  const row = await moderate(db, MOD, 'hide', 'entry', JONAS, J1, `${NS}.entry`, 'spam links');
  ok(row.action === 'hide' && row.subject_uri === J1 && row.actor_did === MOD && row.lifted_at === null && row.note === 'spam links', 'the action is written');
  same(row.reports, { spam: 1, harassment: 1 }, 'it says which reports it answered, by reason, with no reporter');
  same(await openReports(db), [`comment:${K1}`, `account:${JONAS}`, `account:${MIRA}`], 'the two reports about it are closed, the rest stay open');
  same((await q(db, `SELECT DISTINCT status, action_id FROM trackerapp.trackerapp_reports WHERE subject_uri = $1`, [J1])), [{ status: 'resolved', action_id: row.id }], 'closed as resolved, naming the action');
  const after = await seen(db);
  same(after.entries, without(before.entries, J1), 'the entry is gone from the table');
  same(after.feed, without(before.feed, J1), 'from the feed');
  same(after.profileEntries, without(before.profileEntries, J1), 'and from his profile\'s check-ins');
  same(after.likes, without(before.likes, ALEX), 'the like on it doesn\'t count');
  same(after.comments, without(before.comments, K3), 'the reply under it goes with it');
  same(after.notifications, without(before.notifications, 'k3>jonas'), 'and the notification of that reply');
  const moved = { entries: 0, feed: 0, profileEntries: 0, likes: 0, comments: 0, notifications: 0 };
  same({ ...after, ...moved }, { ...before, ...moved }, 'nothing else moved');
  same(await seen(db, 'service_role'), before, 'the server still reads it all');
  same((await anon(db, 'SELECT trackerapp.trackerapp_moderated($1, $2) AS r', [[JONAS], [J1, E1]]))[0].r, { dids: [], uris: [J1] }, 'a page asking about it is told');
  const again = await moderate(db, MOD, 'hide', 'entry', JONAS, J1, `${NS}.entry`);
  ok(again.already === true && again.id === row.id, 'hiding it twice is hiding it once');
  same((await q(db, 'SELECT COUNT(*)::int AS n FROM trackerapp.trackerapp_moderation_actions'))[0].n, 1, 'one row');
  // Show again, days later: the reports stay closed.
  const lifted = await lift(db, row.id);
  ok(lifted.lifted_at && lifted.lifted_by === MOD && !lifted.already, 'lifted, by whom');
  same(await seen(db), before, 'and it is all back');
  same(await openReports(db), [`comment:${K1}`, `account:${JONAS}`, `account:${MIRA}`], 'its reports stay closed');
  ok((await lift(db, row.id)).already === true, 'lifting it twice is lifting it once');
  ok((await lift(db, 999)) === null, 'an id that names nothing answers NULL');
  // Hidden again: a new row, since the first is the log now.
  const second = await moderate(db, MOD, 'hide', 'entry', JONAS, J1, `${NS}.entry`);
  ok(second.id !== row.id && !second.already, 'it can be hidden again');
  same(second.reports, {}, 'which answers no report this time');
  await db.close();
});

await group('Undo at once opens the reports again', async () => {
  const db = await seeded();
  const open = await openReports(db);
  const row = await moderate(db, MOD, 'hide', 'comment', JONAS, K1, `${NS}.comment`);
  same(await openReports(db), without(open, `comment:${K1}`), 'closed');
  await lift(db, row.id, true);
  same(await openReports(db), open, 'open again');
  same((await q(db, 'SELECT COUNT(*)::int AS n FROM trackerapp.trackerapp_reports WHERE action_id IS NOT NULL'))[0].n, 0, 'and no longer tied to the action');
  await db.close();
});

await group('a hidden reply, and the notification that said it', async () => {
  const db = await seeded();
  const before = await seen(db);
  await moderate(db, MOD, 'hide', 'comment', JONAS, K1, `${NS}.comment`);
  const after = await seen(db);
  same(after.comments, without(before.comments, K1), 'the reply is gone');
  same(after.notifications, without(before.notifications, 'k1>mira'), 'and Mira\'s notification of it');
  ok(after.notifications.includes('system>mira'), 'a notification with no actor and no subject is still read');
  same({ ...after, comments: 0, notifications: 0 }, { ...before, comments: 0, notifications: 0 }, 'nothing else moved');
  await db.close();
});

await group('a hidden tracker takes its check-ins with it', async () => {
  const db = await seeded();
  const before = await seen(db);
  await moderate(db, MOD, 'hide', 'tracker', MIRA, RUN, `${NS}.number`);
  const after = await seen(db);
  same(after.trackers, without(before.trackers, RUN), 'the tracker');
  same(after.discover, without(before.discover, RUN), 'off Discover');
  same(after.profileTrackers, without(before.profileTrackers, RUN), 'off her profile');
  same(after.entries, without(before.entries, E1, E2), 'its entries');
  same(after.feed, without(before.feed, E1, E2), 'off the feed');
  ok(after.entries.includes(LOOSE) && after.feed.includes(LOOSE), 'an entry with no tracker at all is never read as hidden');
  // What hangs off those check-ins goes too, though none of it names the tracker.
  same(after.comments, without(before.comments, K1, K2), 'the replies under its check-ins');
  same(after.likes, without(before.likes, JONAS), 'the like on one');
  same(after.notifications, without(before.notifications, 'k1>mira', 'k2>mira'), 'the notifications of those replies');
  same(after.participants, without(before.participants, MIRA), 'her place in a challenge she counts with it');
  same(after.standings, without(before.standings, MIRA), 'and on its board');
  same(after.board, before.board, '(the server still reads the whole board)');
  same((await anon(db, 'SELECT trackerapp.trackerapp_moderated($1, $2) AS r', [[MIRA], [E1, E2, RUN, J1]]))[0].r, { dids: [], uris: [E1, E2, RUN].sort() }, 'a page asking about one of its check-ins is told');
  const moved = { trackers: 0, discover: 0, profileTrackers: 0, entries: 0, feed: 0, profileEntries: 0, comments: 0, likes: 0, notifications: 0, participants: 0, standings: 0 };
  same({ ...after, ...moved }, { ...before, ...moved }, 'nothing else moved');
  const row = (await q(db, 'SELECT id FROM trackerapp.trackerapp_moderation_actions'))[0];
  await lift(db, row.id);
  same(await seen(db), before, 'shown again, it is all back');
  await db.close();
});

await group('a hidden challenge: its record, who joined, its board', async () => {
  const db = await seeded();
  const before = await seen(db);
  await moderate(db, MOD, 'hide', 'challenge', JONAS, C1, `${NS}.challenge`);
  const after = await seen(db);
  same(after.challenges, [], 'the challenge');
  same(after.startingSoon, [], 'off Starting soon');
  same(after.participants, [], 'nobody is listed in it');
  same(after.standings, [], 'and its board is empty');
  same(after.board, before.board, '(the materialized board itself isn\'t filtered: only the server reads it)');
  await db.close();
});

await group('kept off feeds: off the feeds, still there by a link', async () => {
  const db = await seeded();
  const before = await seen(db);
  const row = await moderate(db, MOD, 'limit', 'account', JONAS, null, null, 'spam');
  ok(row.action === 'limit' && row.subject_type === 'account' && row.subject_uri === null, 'the action is about the account');
  same(row.reports, { spam: 1 }, 'it answers the report about the account');
  same(await openReports(db), [`entry:${J1}`, `entry:${J1}`, `comment:${K1}`, `account:${MIRA}`], 'the reports about his records stay open');
  const after = await seen(db);
  same(after.feed, without(before.feed, J1), 'off All and Following');
  same(after.discover, without(before.discover, SWIM), 'off Discover');
  same(after.startingSoon, [], 'his challenge is off Starting soon');
  same(after.leaderboard, without(before.leaderboard, JONAS), 'off the leaderboard');
  const kept = ['entries', 'profileEntries', 'trackers', 'profileTrackers', 'comments', 'likes', 'follows', 'followEdges', 'challenges', 'participants', 'standings', 'folders', 'progress', 'notifications', 'levels', 'invited', 'inviters', 'blocks', 'bskyBlocks', 'blockEdges', 'graph', 'here'];
  for (const k of kept) same(after[k], before[k], `${k}: as it was`);
  same((await anon(db, 'SELECT trackerapp.trackerapp_moderated($1, $2) AS r', [[JONAS], [J1, SWIM]]))[0].r, { dids: [], uris: [] }, 'a page asking is told nothing: his pages open');
  ok((await moderate(db, MOD, 'limit', 'account', JONAS)).already === true, 'limiting twice is limiting once');
  await lift(db, row.id);
  same(await seen(db), before, 'lifted, it is all back');
  await db.close();
});

await group('not shown at all: nothing of theirs, anywhere', async () => {
  const db = await seeded();
  const before = await seen(db);
  const limit = await moderate(db, MOD, 'limit', 'account', JONAS);
  const stop = await moderate(db, MOD, 'stop', 'account', JONAS, null, null, 'ban evasion');
  same((await q(db, `SELECT action, lifted_by FROM trackerapp.trackerapp_moderation_actions ORDER BY id`)), [{ action: 'limit', lifted_by: MOD }, { action: 'stop', lifted_by: null }], 'the stop replaces the limit');
  ok(limit.id !== stop.id, 'as a new action');
  same(stop.reports, { spam: 1, harassment: 2 }, 'it answers every report about him and his records (the limit answered the one about the account)');
  same(await openReports(db), [`account:${MIRA}`], 'only the report about someone else is open');
  const after = await seen(db);
  same(after.entries, without(before.entries, J1), 'his entries');
  same(after.trackers, without(before.trackers, SWIM), 'his trackers');
  same(after.comments, without(before.comments, K1, K3), 'his replies, and a reply under his check-in');
  same(after.likes, [], 'his likes, and a like on his check-in');
  same(after.follows, [`${ALEX}>${MIRA}`], 'his follows, and everyone\'s of him');
  same(after.followEdges, [`${ALEX}>${MIRA}`], 'through the view the lists read too');
  same(after.challenges, [], 'his challenges');
  same(after.participants, [], 'his place in a challenge, and everyone\'s in his');
  same(after.standings, [], 'and his challenge\'s board');
  same(after.folders, [], 'his areas');
  same(after.progress, [], 'his badge');
  same(after.notifications, without(before.notifications, 'k1>mira', 'k3>jonas'), 'what he did in other people\'s notifications, and what was done under his check-in');
  same(after.invited, [ALEX], 'the invitation he made');
  same(after.inviters, [MIRA], 'so he is counted as nobody\'s inviter');
  same(after.blocks, [], 'his blocks');
  same(after.bskyBlocks, [], 'his Bluesky blocks');
  same(after.blockEdges, [], 'through the view the reads ask too');
  same(after.graph, [MIRA], 'his graph settings');
  same(after.here, [MIRA], 'and that he is here at all');
  same(after.levels, without(before.levels, JONAS), 'his level');
  same(after.leaderboard, without(before.leaderboard, JONAS), 'the leaderboard');
  same(after.feed, without(before.feed, J1), 'the feed');
  same(after.discover, without(before.discover, SWIM), 'Discover');
  ok(after.entries.includes(E1) && after.trackers.includes(RUN), 'other people are untouched');
  // The server passes the tables' rules; the feeds' views leave him out for it too.
  const served = await seen(db, 'service_role');
  for (const k of ['entries', 'profileEntries', 'trackers', 'profileTrackers', 'comments', 'likes', 'follows', 'followEdges', 'challenges', 'participants', 'board', 'folders', 'progress', 'notifications', 'levels', 'invited', 'inviters', 'blocks', 'bskyBlocks', 'blockEdges', 'graph', 'here']) {
    same(served[k], before[k], `the server still reads ${k} whole`);
  }
  same((await anon(db, 'SELECT trackerapp.trackerapp_moderated($1, $2) AS r', [[MIRA, JONAS], [J1]]))[0].r, { dids: [JONAS], uris: [] }, 'a page asking about him is told');
  // One standing level per account, whatever is tried.
  ok(/duplicate key/.test(await failsWith(db.query(`INSERT INTO trackerapp.trackerapp_moderation_actions (action, subject_type, subject_did, actor_did) VALUES ('limit', 'account', $1, $2)`, [JONAS, MOD])) || ''), 'an account has one standing level');
  await lift(db, stop.id);
  same(await seen(db), before, 'lifted, it is all back: the limit it replaced does not return');
  await db.close();
});

await group('a limit never lowers a stop', async () => {
  const db = await seeded();
  const stop = await moderate(db, MOD, 'stop', 'account', JONAS);
  const open = await openReports(db);
  const late = await moderate(db, 'did:plc:othermodothermodothermod', 'limit', 'account', JONAS);
  ok(late.already === true && late.id === stop.id && late.action === 'stop', 'a limit asked for over a stop answers with the stop');
  same(await q(db, 'SELECT action, actor_did, lifted_at FROM trackerapp.trackerapp_moderation_actions'), [{ action: 'stop', actor_did: MOD, lifted_at: null }], 'which stands, untouched');
  same(await openReports(db), open, 'and no report moved');
  same((await anon(db, 'SELECT trackerapp.trackerapp_moderated($1, $2) AS r', [[JONAS], []]))[0].r, { dids: [JONAS], uris: [] }, 'he is still not shown');
  await db.close();
});

await group('what the app\'s key may read is all accounted for', async () => {
  const db = await seeded();
  await moderate(db, MOD, 'stop', 'account', JONAS);
  await moderate(db, MOD, 'hide', 'challenge', MIRA, at(MIRA, 'challenge', 'none'), `${NS}.challenge`);
  for (const role of ['anon', 'authenticated']) {
    ok(/permission denied/.test(await failsWith(as(db, role, 'SELECT * FROM trackerapp.trackerapp_challenge_leaderboard')) || ''), `${role} can't read the materialized board, which no rule reaches`);
  }
  same(await col(db, 'anon', 'SELECT participant_did FROM trackerapp.trackerapp_challenge_standings'), [], 'the view over it answers, filtered');
  // Every table, view and materialized view in the schema the API serves that
  // the app's key can read is one of: a table under sql/038's rule, a table
  // with row security and no rule at all (nothing is read), a view that runs
  // as its caller (so the tables' rules hold under it), or one of the two
  // named here. A new one that is none of these fails this, on purpose.
  const OWNER_RUN = {
    trackerapp_challenge_standings: 'filters the board by the same lists',
    trackerapp_supporters: 'an account\'s ID and whether it supports, from a private table',
  };
  const readable = await q(db, `
    SELECT c.relname AS name, c.relkind AS kind, c.relrowsecurity AS rls, COALESCE(array_to_string(c.reloptions, ','), '') AS opts,
           (SELECT COALESCE(string_agg(p.qual, ' | '), '') FROM pg_policies p
             WHERE p.schemaname = 'trackerapp' AND p.tablename = c.relname AND p.cmd IN ('SELECT', 'ALL')) AS rules
      FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = 'trackerapp' AND c.relkind IN ('r', 'v', 'm', 'p', 'f')
       AND (has_table_privilege('anon', c.oid, 'SELECT') OR has_table_privilege('authenticated', c.oid, 'SELECT'))
     ORDER BY 1`);
  ok(readable.length > 20, 'the catalogue was read');
  const unruled = [];
  for (const r of readable) {
    if (r.kind === 'v') {
      if (!/security_invoker=true/.test(r.opts) && !OWNER_RUN[r.name]) unruled.push(`${r.name}: a view that runs as its owner`);
    } else if (r.kind === 'r') {
      if (!r.rls) unruled.push(`${r.name}: a table with no row security`);
      else if (r.rules && !/moderation_stopped/.test(r.rules)) unruled.push(`${r.name}: read by a rule that doesn't ask the list (${r.rules.slice(0, 40)})`);
    } else {
      unruled.push(`${r.name}: a relation no read rule reaches`);
    }
  }
  same(unruled, [], 'nothing the app\'s key reads passes the rules by');
  same(readable.filter((r) => r.kind === 'r' && /moderation_stopped/.test(r.rules)).map((r) => r.name), [...RULED].sort(), 'the tables under the rule are the ones sql/038 lists');
  for (const name of Object.keys(OWNER_RUN)) ok(readable.some((r) => r.name === name), `${name} is still there to be named`);
  // No function the app's key can call runs as its owner in the served schema.
  const definers = await q(db, `
    SELECT p.proname AS f FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
     WHERE n.nspname = 'trackerapp' AND p.prosecdef
       AND (has_function_privilege('anon', p.oid, 'EXECUTE') OR has_function_privilege('authenticated', p.oid, 'EXECUTE'))`);
  same(definers.map((r) => r.f), [], 'and no function it can call reads past them');
  await db.close();
});

await group('dismissed: the reports close and nothing is hidden', async () => {
  const db = await seeded();
  const before = await seen(db);
  const open = await openReports(db);
  const row = await moderate(db, MOD, 'dismiss', 'entry', JONAS, J1, `${NS}.entry`);
  same(row.reports, { spam: 1, harassment: 1 }, 'it answers the reports about the record');
  same((await q(db, `SELECT DISTINCT status FROM trackerapp.trackerapp_reports WHERE subject_uri = $1`, [J1])), [{ status: 'dismissed' }], 'as dismissed');
  same(await seen(db), before, 'and hides nothing');
  const account = await moderate(db, MOD, 'dismiss', 'account', JONAS);
  same(account.reports, { spam: 1 }, 'an account\'s dismissal answers the report about the account alone');
  same(await openReports(db), [`comment:${K1}`, `account:${MIRA}`], 'what is left');
  await lift(db, row.id, true);
  await lift(db, account.id, true);
  same(await openReports(db), open, 'undone, they are open again');
  await db.close();
});

await group('what can\'t be asked of it', async () => {
  const db = await seeded();
  ok(/unknown action/.test(await failsWith(moderate(db, MOD, 'delete', 'account', JONAS)) || ''), 'an action it doesn\'t know');
  ok(/hide needs a record/.test(await failsWith(moderate(db, MOD, 'hide', 'account', JONAS)) || ''), 'hiding with no record');
  ok(/required/.test(await failsWith(moderate(db, '', 'stop', 'account', JONAS)) || ''), 'no moderator');
  ok(/required/.test(await failsWith(moderate(db, MOD, 'stop', 'account', '')) || ''), 'no subject');
  same((await q(db, 'SELECT COUNT(*)::int AS n FROM trackerapp.trackerapp_moderation_actions'))[0].n, 0, 'and nothing was written');
  const long = await moderate(db, MOD, 'stop', 'account', JONAS, null, null, 'x'.repeat(900));
  same(long.note.length, 500, 'a note is cut at 500');
  await db.close();
});

await group('run again, it changes nothing and loosens nothing', async () => {
  const db = await seeded();
  await moderate(db, MOD, 'hide', 'entry', JONAS, J1, `${NS}.entry`);
  await moderate(db, MOD, 'limit', 'account', MIRA);
  const before = await seen(db);
  const rows = await q(db, 'SELECT to_jsonb(a) AS r FROM trackerapp.trackerapp_moderation_actions a ORDER BY id');
  await db.exec(readFileSync(join(SQL, FILE_038), 'utf8'));
  same(await seen(db), before, 'the app reads the same');
  same(await q(db, 'SELECT to_jsonb(a) AS r FROM trackerapp.trackerapp_moderation_actions a ORDER BY id'), rows, 'the list is as it was');
  const open = (await q(db, `SELECT tablename AS t FROM pg_policies WHERE schemaname = 'trackerapp' AND policyname = 'Public read access' AND qual = 'true' ORDER BY 1`)).map((r) => r.t);
  for (const t of RULED) {
    ok(!open.includes(t), `${t} is no longer read by USING (true)`);
  }
  const policies = (await q(db, `SELECT tablename AS t, COUNT(*)::int AS n FROM pg_policies WHERE schemaname = 'trackerapp' AND policyname = 'Public read access' GROUP BY 1 HAVING COUNT(*) > 1`));
  same(policies, [], 'and no table has the policy twice');
  await db.close();
});

console.log(`\n${passed}/${passed + failed} checks passed`);
process.exit(failed ? 1 : 0);
