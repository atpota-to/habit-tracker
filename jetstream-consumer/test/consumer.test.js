// The consumer's tests: `npm test` (node --test). Each finding the review
// confirmed in the consumer has a test here that fails on the code it found
// and passes now. No network: Supabase is test/fakeSupabase.js, the PLC
// directory and handle hosts are a stubbed fetch, DNS a stubbed lookup.
import { test, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, existsSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

process.env.SUPABASE_URL = 'http://supabase.test';
process.env.SUPABASE_KEY = 'service-role-test';
process.env.CURSOR_FILE = join(mkdtempSync(join(tmpdir(), 'consumer-test-')), 'cursor.txt');
process.env.LOG_LEVEL = 'error';
process.env.HANDLE_HTTP_TIMEOUT_MS = '200';
process.env.MISSING_TABLE_RECHECK_MS = '50';
process.env.MAX_BUFFERED_ROWS = '6';
process.env.BATCH_FLUSH_MS = '20';
process.env.READBACK_RETRY_MS = '10';
process.env.READBACK_WRITE_WAIT_MS = '250';

const { fakeSupabase } = await import('./fakeSupabase.js');
const { buildRow, toTimestamp, toDate, cleanString } = await import('../src/mapper.js');
const db = await import('../src/db.js');
const { ingestCommit, _resetRevs } = await import('../src/ingest.js');
const { BY_NSID } = await import('../src/collections.js');
const cursor = await import('../src/cursor.js');
const resolver = await import('../src/resolver.js');
const accounts = await import('../src/accounts.js');
const accountState = await import('../src/accountState.js');
const { restoredAt } = await import('../src/ingest.js');
const repo = await import('../src/repo.js');

const NS = 'to.atpota.tracker';
const def = (c) => BY_NSID.get(`${NS}.${c}`);
const TABLES = ['trackerapp_tracker_records', 'trackerapp_entry_records', 'trackerapp_like_records', 'trackerapp_follow_records', 'trackerapp_block_records', 'trackerapp_challenge_records', 'trackerapp_comment_records', 'trackerapp_notifications', 'trackerapp_inactive_accounts'];

// The network: PLC documents by DID, well-known answers by handle, delays by
// DID, and repos on https://pds.test (net.repo()).
const net = { docs: new Map(), wellKnown: new Map(), delay: new Map(), repos: new Map() };
const PDS_DOC = { service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: 'https://pds.test' }] };
/** A repo on the fake PDS: `records` by collection; `revFails` getLatestCommit calls fail first; `gates` hold a collection's listing. */
net.repo = (did, records, { rev = '3zz', revFails = 0 } = {}) => {
  net.docs.set(did, PDS_DOC);
  const r = { rev, revFails, records, gates: new Map(), revCalls: 0 };
  net.repos.set(did, r);
  return r;
};
globalThis.fetch = async (url) => {
  const u = new URL(String(url));
  const body = (b, status = 200) => new Response(typeof b === 'string' ? b : JSON.stringify(b), { status });
  if (u.host === 'pds.test') {
    const r = net.repos.get(u.searchParams.get('did') || u.searchParams.get('repo'));
    if (!r) return body({ error: 'RepoNotFound' }, 400);
    if (u.pathname === '/xrpc/com.atproto.sync.getLatestCommit') {
      r.revCalls++;
      if (r.revFails > 0) {
        r.revFails--;
        return body({ error: 'InternalServerError' }, 500);
      }
      return body({ cid: 'bafyc', rev: r.rev });
    }
    if (u.pathname === '/xrpc/com.atproto.repo.listRecords') {
      const c = u.searchParams.get('collection');
      if (r.gates.has(c)) await r.gates.get(c);
      const did = u.searchParams.get('repo');
      return body({ records: (r.records[c] || []).map(([rkey, value]) => ({ uri: `at://${did}/${c}/${rkey}`, cid: 'bafyr', value })) });
    }
  }
  if (u.host === 'plc.directory') {
    const did = decodeURIComponent(u.pathname.slice(1));
    const wait = net.delay.get(did);
    if (wait) await new Promise((r) => setTimeout(r, wait));
    return net.docs.has(did) ? body(net.docs.get(did)) : body({ error: 'NotFound' }, 404);
  }
  if (u.pathname === '/.well-known/atproto-did') return net.wellKnown.has(u.host) ? body(net.wellKnown.get(u.host)) : body('', 404);
  return body({ error: 'MethodNotImplemented' }, 501);
};
resolver._setTxtLookup(async () => {
  throw Object.assign(new Error('ENODATA'), { code: 'ENODATA' });
});

let sb;
beforeEach(async () => {
  await accounts._readBacksDone();
  await db.stopWriter({ deadlineMs: 50 });
  sb = fakeSupabase({ tables: TABLES });
  db._setClient(sb);
  db._resetWriter();
  accounts._resetAccountsQueue();
  accountState._resetAccounts();
  _resetRevs();
  resolver._resetHandles();
  cursor._resetCursorState();
  db.resetStats();
  net.docs.clear();
  net.wellKnown.clear();
  net.delay.clear();
  net.repos.clear();
});

const commit = (collection, operation, rkey, record, rev) => ({ collection: `${NS}.${collection}`, operation, rkey, record, cid: 'bafy', rev });
const like = (subject) => ({ $type: `${NS}.like`, subject, subjectDid: 'did:plc:bob', createdAt: '2026-10-31T10:00:00.000Z' });
const flushAll = () => db.flush({ force: true });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
/** Wait until `fn()` is true (polling), at most `ms`. */
async function until(fn, ms = 2000) {
  const end = Date.now() + ms;
  while (!fn() && Date.now() < end) await sleep(5);
}
// Account events carry their host's time (subscribeRepos#account `time`).
const at = (min) => new Date(Date.UTC(2026, 9, 31, 12, min)).toISOString();
const inactiveRows = () => sb.rows('trackerapp_inactive_accounts');

// ---- consumer-1: ordering, never a skipped delete ------------------------------

test('consumer-1: like, unlike, like, unlike inside a minute leaves no like and no notification', async () => {
  const s = 'at://did:plc:bob/to.atpota.tracker.entry/e1';
  await ingestCommit(def('like'), 'did:plc:amy', commit('like', 'create', 'L', like(s), '3l1'));
  await flushAll();
  await ingestCommit(def('like'), 'did:plc:amy', commit('like', 'delete', 'L', undefined, '3l2'));
  await flushAll();
  await ingestCommit(def('like'), 'did:plc:amy', commit('like', 'create', 'L', like(s), '3l3'));
  await flushAll();
  await ingestCommit(def('like'), 'did:plc:amy', commit('like', 'delete', 'L', undefined, '3l4'));
  await flushAll();
  assert.equal(sb.rows('trackerapp_like_records').length, 0, 'the second delete applied');
  assert.equal(sb.rows('trackerapp_notifications').length, 0, 'and took the notification');
});

test('consumer-1: a replay (or the second host) of an older create after its delete is ignored', async () => {
  const s = 'at://did:plc:bob/to.atpota.tracker.entry/e1';
  const create = commit('block', 'create', 'B', { subject: 'did:plc:bob', createdAt: '2026-10-31T10:00:00Z' }, '3b1');
  await ingestCommit(def('block'), 'did:plc:amy', create);
  await ingestCommit(def('block'), 'did:plc:amy', commit('block', 'delete', 'B', undefined, '3b2'));
  await flushAll();
  // The rewind (or jetstream1 lagging jetstream2) delivers both again.
  await ingestCommit(def('block'), 'did:plc:amy', create);
  await ingestCommit(def('block'), 'did:plc:amy', commit('block', 'delete', 'B', undefined, '3b2'));
  await ingestCommit(def('like'), 'did:plc:amy', commit('like', 'create', 'L', like(s), '3b0'));
  await flushAll();
  assert.equal(sb.rows('trackerapp_block_records').length, 0, 'Block with Undo leaves no phantom block');
});

test('consumer-1: a create still waiting on its handle loses to the delete that overtook it', async () => {
  net.delay.set('did:plc:slow', 80);
  const s = 'at://did:plc:bob/to.atpota.tracker.entry/e1';
  const creating = ingestCommit(def('like'), 'did:plc:slow', commit('like', 'create', 'L', like(s), '3s1'));
  await new Promise((r) => setTimeout(r, 10));
  assert.equal(await ingestCommit(def('like'), 'did:plc:slow', commit('like', 'delete', 'L', undefined, '3s2')), 'delete');
  assert.equal(await creating, 'stale');
  await flushAll();
  assert.equal(sb.rows('trackerapp_like_records').length, 0);
});

// ---- consumer-2: one bad record never sinks the batch ---------------------------

test('consumer-2: the mapper makes values fit their columns', () => {
  const e = def('entry');
  const { row } = buildRow(e, { did: 'did:plc:x', commit: { rkey: 'r', cid: 'c', record: { value: 1.5, date: 'yesterday', createdAt: 'soon', note: 'a\u0000b\ud800c', fields: [{ key: 'k\u0000', text: 'x\u0000' }], tracker: 'at://did:plc:x/to.atpota.tracker.number/t' } } }, 'x.test');
  assert.equal(row.value, null);
  assert.equal(row.entry_date, null);
  assert.ok(Number.isFinite(Date.parse(row.created_at)), 'createdAt falls back to now');
  assert.equal(row.note, 'abc');
  assert.deepEqual(row.fields, [{ key: 'k', text: 'x' }]);
  assert.equal(row.record.note, 'abc');
  assert.equal('indexed_at' in row, false, 'indexed_at is the DEFAULT, never restamped');
  assert.equal(toDate('2026-02-30'), null);
  assert.equal(toDate('2028-02-29'), '2028-02-29');
  assert.equal(toTimestamp('2026-10-31T10:00:00.123456Z'), '2026-10-31T10:00:00.123456Z');
  assert.equal(toTimestamp('2026-13-01T00:00:00Z'), null);
  assert.equal(toTimestamp('2026-10-31'), '2026-10-31T00:00:00.000Z');
  assert.equal(cleanString('\udc00ok'), 'ok');
});

test('consumer-2: a row the database refuses is split out and dropped alone; the rest of the batch lands', async () => {
  const e = def('entry');
  const good = (i) => ({ tracker: 'at://did:plc:x/to.atpota.tracker.number/t', date: '2026-10-31', value: i, createdAt: '2026-10-31T10:00:00Z' });
  for (let i = 0; i < 30; i++) db.enqueueUpsert({ ...buildRow(e, { did: 'did:plc:x', commit: { rkey: `r${i}`, cid: 'c', record: good(i) } }, 'x.test') });
  // A value the mapper can't see is bad (as if a column type changed): forced in.
  const bad = buildRow(e, { did: 'did:plc:evil', commit: { rkey: 'bad', cid: 'c', record: good(1) } }, 'evil.test');
  bad.row.value = 1.5;
  db.enqueueUpsert(bad);
  await flushAll();
  const got = sb.rows('trackerapp_entry_records');
  assert.equal(got.length, 30, 'every good row');
  assert.ok(!got.some((r) => r.uri.includes('evil')), 'not the bad one');
  assert.equal(db.getStats().errors, 1);
});

// ---- consumer-3: no row lost to an outage; the cursor waits for the writes -------

test('consumer-3: an outage keeps the rows buffered and the cursor behind them; they land when it ends', async () => {
  const s = 'at://did:plc:bob/to.atpota.tracker.entry/e1';
  cursor.recordCursor(100);
  cursor.holdCursor(100);
  await ingestCommit(def('like'), 'did:plc:amy', commit('like', 'create', 'L1', like(s), '3o1'), { t: 100 });
  cursor.releaseCursor(100);
  cursor.recordCursor(200);
  sb.failNext(1000);
  await flushAll();
  await flushAll();
  assert.equal(sb.rows('trackerapp_like_records').length, 0, 'not written');
  assert.equal(db.pendingCount() > 0, true, 'still buffered');
  assert.equal(cursor.safeCursor(), 100, 'the cursor stays at the unwritten event');
  sb.failNext(0);
  await flushAll();
  assert.equal(sb.rows('trackerapp_like_records').length, 1, 'written after the outage');
  assert.equal(cursor.safeCursor(), 200, 'and the cursor moves on');
});

test('consumer-3: past the buffer cap an outage drops the oldest waiting rows, never the newest', async () => {
  const block = (rkey, i) => buildRow(def('block'), { did: 'did:plc:amy', commit: { rkey, cid: 'c', record: { subject: `did:plc:p${i}`, createdAt: '2026-10-31T10:00:00Z' } } }, 'amy.test');
  for (let i = 0; i < 4; i++) db.enqueueUpsert(block(`old${i}`, i));
  sb.failNext(1000);
  const failing = db.flush({ force: true });
  // These arrive while that flush is out (6 waiting is the cap here).
  for (let i = 0; i < 4; i++) db.enqueueUpsert(block(`new${i}`, i + 4));
  await failing;
  sb.failNext(0);
  await flushAll();
  const got = sb.rows('trackerapp_block_records').map((r) => r.uri.split('/').pop()).sort();
  assert.deepEqual(got, ['new0', 'new1', 'new2', 'new3', 'old2', 'old3']);
  assert.equal(db.getStats().dropped, 2);
});

test('consumer-3: a missing table is asked about again, no restart needed', async () => {
  sb.drop('trackerapp_block_records');
  await ingestCommit(def('block'), 'did:plc:amy', commit('block', 'create', 'B1', { subject: 'did:plc:bob', createdAt: '2026-10-31T10:00:00Z' }, '3m1'));
  await flushAll();
  sb.restore('trackerapp_block_records');
  await new Promise((r) => setTimeout(r, 80)); // past MISSING_TABLE_RECHECK_MS
  await ingestCommit(def('block'), 'did:plc:amy', commit('block', 'create', 'B2', { subject: 'did:plc:cat', createdAt: '2026-10-31T10:00:00Z' }, '3m2'));
  await flushAll();
  assert.deepEqual(sb.rows('trackerapp_block_records').map((r) => r.subject_did), ['did:plc:cat']);
});

test('consumer-3: a missing column (a migration not applied yet) keeps its rows waiting, not its table skipped', async () => {
  const from = sb.from;
  let refuse = true;
  sb.from = (table) => {
    const q = from(table);
    if (table !== 'trackerapp_block_records') return q;
    return { ...q, upsert: (list, o) => (refuse ? Promise.resolve({ data: null, status: 400, error: { code: '42703', message: 'column "engagement" of relation "trackerapp_block_records" does not exist' } }) : q.upsert(list, o)) };
  };
  await ingestCommit(def('block'), 'did:plc:amy', commit('block', 'create', 'B', { subject: 'did:plc:bob', createdAt: '2026-10-31T10:00:00Z' }, '3k1'));
  await flushAll();
  assert.equal(db.pendingCount(), 1, 'waiting');
  refuse = false;
  await flushAll();
  assert.equal(sb.rows('trackerapp_block_records').length, 1, 'written once the column exists');
  sb.from = from;
});

test('consumer-3: stopping waits for the flush in progress, then writes what came in meanwhile', async () => {
  const s = 'at://did:plc:bob/to.atpota.tracker.entry/e1';
  await ingestCommit(def('like'), 'did:plc:amy', commit('like', 'create', 'A', like(s), '3w1'));
  const first = db.flush();
  await ingestCommit(def('like'), 'did:plc:amy', commit('like', 'create', 'B', like(`${s}2`), '3w2'));
  await db.stopWriter();
  await first;
  assert.deepEqual(sb.rows('trackerapp_like_records').map((r) => r.uri.split('/').pop()).sort(), ['A', 'B']);
});

// ---- consumer-6: indexed_at kept on edits ---------------------------------------

test('consumer-6: an edit or a re-ingest keeps the row its first indexed_at', async () => {
  const rec = (n) => ({ tracker: 'at://did:plc:x/to.atpota.tracker.number/t', date: '2026-10-01', value: n, createdAt: '2026-10-01T10:00:00Z' });
  await ingestCommit(def('entry'), 'did:plc:x', commit('entry', 'create', 'd1', rec(1), '3i1'));
  await flushAll();
  const first = sb.rows('trackerapp_entry_records')[0].indexed_at;
  await ingestCommit(def('entry'), 'did:plc:x', commit('entry', 'update', 'd1', rec(2), '3i2'));
  await flushAll();
  const row = sb.rows('trackerapp_entry_records')[0];
  assert.equal(row.value, 2);
  assert.equal(row.indexed_at, first);
});

// ---- notif-1: notifications follow their record ---------------------------------

test('notif-1: a deleted reply takes its notification (and its text) with it', async () => {
  const reply = { subject: 'at://did:plc:bob/to.atpota.tracker.entry/e1', subjectDid: 'did:plc:bob', subjectCollection: `${NS}.entry`, text: 'oops, wrong thread', visibility: 'public', createdAt: '2026-10-31T10:00:00Z' };
  await ingestCommit(def('comment'), 'did:plc:amy', commit('comment', 'create', 'c1', reply, '3n1'));
  await flushAll();
  assert.equal(sb.rows('trackerapp_notifications').length, 1);
  await ingestCommit(def('comment'), 'did:plc:amy', commit('comment', 'delete', 'c1', undefined, '3n2'));
  await flushAll();
  assert.equal(sb.rows('trackerapp_notifications').length, 0);
});

test('notif-1: an edited challenge drops the invites it no longer sends and keeps the rest as they were', async () => {
  const ch = (list) => ({ name: 'Run', substrate: 'number', allowlist: list, createdAt: '2026-10-31T10:00:00Z' });
  await ingestCommit(def('challenge'), 'did:plc:own', commit('challenge', 'create', 'c', ch(['did:plc:a', 'did:plc:b']), '3c1'));
  await flushAll();
  const kept = sb.rows('trackerapp_notifications').find((n) => n.recipient_did === 'did:plc:a');
  await ingestCommit(def('challenge'), 'did:plc:own', commit('challenge', 'update', 'c', ch(['did:plc:a']), '3c2'));
  await flushAll();
  const now = sb.rows('trackerapp_notifications');
  assert.deepEqual(now.map((n) => n.recipient_did), ['did:plc:a']);
  assert.equal(now[0].id, kept.id, 'the same row: not re-notified');
});

// ---- consumer-5: account events ---------------------------------------------------

test('consumer-5: a deactivated account is purged, its buffered writes dropped; a write after the event is kept', async () => {
  const s = 'at://did:plc:bob/to.atpota.tracker.entry/e1';
  await ingestCommit(def('like'), 'did:plc:gone', commit('like', 'create', 'L1', like(s), '3p1'));
  await flushAll();
  await ingestCommit(def('like'), 'did:plc:gone', commit('like', 'create', 'L2', like(`${s}2`), '3p2'));
  accounts.onAccount({ did: 'did:plc:gone', active: false, status: 'deactivated' });
  assert.equal(db.hasPendingPurge('did:plc:gone'), true);
  await flushAll();
  assert.equal(sb.rows('trackerapp_like_records').length, 0, 'purged');
  assert.equal(sb.rows('trackerapp_notifications').length, 0, 'its notifications too');
  assert.deepEqual(sb.calls.filter((c) => c.op === 'rpc').map((c) => c.name), ['trackerapp_purge_accounts']);
  accounts.onAccount({ did: 'did:plc:fine', active: false, status: 'throttled' });
  assert.equal(db.hasPendingPurge('did:plc:fine'), false, 'throttled keeps its rows');
});

// ---- consumer-4: only verified handles ----------------------------------------------

test('consumer-4: a DID document claiming someone else’s handle is stored as unknown; a verified one is stored', async () => {
  net.docs.set('did:plc:faker', { alsoKnownAs: ['at://famous.bsky.social'] });
  net.wellKnown.set('famous.bsky.social', 'did:plc:famous');
  net.docs.set('did:plc:famous', { alsoKnownAs: ['at://famous.bsky.social'] });
  assert.equal(await resolver.resolveHandle('did:plc:faker', 't'), 'unknown');
  assert.equal(await resolver.resolveHandle('did:plc:famous', 't'), 'famous.bsky.social');
  net.docs.set('did:plc:dns', { alsoKnownAs: ['at://dns.example.com'] });
  resolver._setTxtLookup(async (name) => (name === '_atproto.dns.example.com' ? [['did=did:plc:dns']] : Promise.reject(new Error('ENODATA'))));
  assert.equal(await resolver.resolveHandle('did:plc:dns', 't'), 'dns.example.com');
  assert.equal(resolver.isHandleSyntax('localhost'), false);
  assert.equal(resolver.isHandleSyntax('a.local'), false);
});

// ---- consumer-3: a failed flush puts back only what nothing newer replaced ----------

test('consumer-3: an unlike and a like again during an outage leave the like and its notification', async () => {
  const s = 'at://did:plc:bob/to.atpota.tracker.entry/e1';
  await ingestCommit(def('like'), 'did:plc:amy', commit('like', 'create', 'L', like(s), '3q1'));
  await flushAll();
  await ingestCommit(def('like'), 'did:plc:amy', commit('like', 'delete', 'L', undefined, '3q2'));
  await ingestCommit(def('like'), 'did:plc:amy', commit('like', 'create', 'L', like(s), '3q3'));
  sb.failNext(1); // the prune's read fails, so the whole flush is put back
  await flushAll();
  await flushAll();
  assert.equal(sb.rows('trackerapp_like_records').length, 1, 'the like');
  assert.equal(sb.rows('trackerapp_notifications').length, 1, 'its notification');
});

test('consumer-3: a purge put back after an outage keeps the writes that came after it, and drops the ones before', async () => {
  const s = 'at://did:plc:bob/to.atpota.tracker.entry/e1';
  accounts.onAccount({ did: 'did:plc:amy', active: false, status: 'deactivated', time: at(1) });
  // The account comes back and likes something: a write after the purge.
  accounts.onAccount({ did: 'did:plc:amy', active: true, time: at(2) });
  await ingestCommit(def('like'), 'did:plc:amy', commit('like', 'create', 'L1', like(s), '3r1'));
  sb.failNext(1); // the purge fails
  await flushAll();
  await flushAll();
  assert.deepEqual(sb.rows('trackerapp_like_records').map((r) => r.uri.split('/').pop()), ['L1'], 'the like after the purge');
  // A purge that arrives while a flush is out drops the older rows put back.
  await ingestCommit(def('like'), 'did:plc:amy', commit('like', 'create', 'L2', like(`${s}2`), '3r2'));
  sb.failNext(1000);
  const out = db.flush({ force: true });
  accounts.onAccount({ did: 'did:plc:amy', active: false, status: 'takendown', time: at(3) });
  await out;
  sb.failNext(0);
  await flushAll();
  assert.equal(sb.rows('trackerapp_like_records').length, 0, 'purged, and L2 not written after it');
});

// ---- B4: account events, purges and read-backs (wave 4 review) ----------------------
// An account purged earlier and remembered, as sql/025 leaves it.
async function purged(did, status = 'deactivated', time = at(1)) {
  accounts.onAccount({ did, active: false, status, time });
  await flushAll();
}
const tracker = { $type: `${NS}.number`, name: 'Run', visibility: 'public', createdAt: '2026-10-01T08:00:00Z' };
const entry = (did, n) => ({ $type: `${NS}.entry`, tracker: `at://${did}/${NS}.number/t1`, trackerKind: 'number', date: '2026-10-02', value: n, visibility: 'public', createdAt: '2026-10-02T08:00:00Z' });

test('B4-1: a create still waiting on its handle when the account is deleted is not written after the purge', async () => {
  const did = 'did:plc:leaving';
  net.delay.set(did, 80);
  const creating = ingestCommit(def('like'), did, commit('like', 'create', 'L1', like('at://did:plc:bob/to.atpota.tracker.entry/e1'), '3d1'), { t: 100 });
  await sleep(10);
  accounts.onAccount({ did, active: false, status: 'deleted', time: at(1) }, 200);
  await flushAll(); // the purge is written while the create waits
  assert.equal(await creating, 'stale');
  await flushAll();
  assert.equal(sb.rows('trackerapp_like_records').length, 0, 'no like after the purge');
  assert.equal(sb.rows('trackerapp_notifications').length, 0, 'and no notification to bob');
  assert.equal(inactiveRows().length, 0, 'a deleted account is never remembered');
});

test('B4-1: the second host’s late copy of a commit from before the deactivation is not written after the purge', async () => {
  const did = 'did:plc:lag';
  const s = 'at://did:plc:bob/to.atpota.tracker.entry/e1';
  await ingestCommit(def('like'), did, commit('like', 'create', 'L1', like(s), '3h1'), { t: 100 });
  await flushAll();
  await purged(did, 'takendown');
  assert.equal(sb.rows('trackerapp_like_records').length, 0);
  // jetstream1 lags jetstream2: its copy of an earlier create lands now.
  assert.equal(await ingestCommit(def('like'), did, commit('like', 'create', 'L2', like(`${s}2`), '3h0'), { t: 150 }), 'stale');
  await flushAll();
  assert.equal(sb.rows('trackerapp_like_records').length, 0, 'the taken-down account stays purged');
  assert.equal(sb.rows('trackerapp_notifications').length, 0);
  assert.deepEqual(inactiveRows().map((r) => [r.did, r.status]), [[did, 'takendown']]);
});

test('B4-1: a late copy of an older deactivation, after the account came back, changes nothing', async () => {
  const did = 'did:plc:twice';
  await ingestCommit(def('number'), did, commit('number', 'create', 't1', tracker, '3t1'));
  await flushAll();
  await purged(did, 'deactivated', at(1));
  const repo = net.repo(did, { [`${NS}.number`]: [['t1', tracker]], [`${NS}.like`]: [['L1', like('at://did:plc:bob/to.atpota.tracker.entry/e1')]] });
  let open;
  repo.gates.set(`${NS}.like`, new Promise((r) => (open = r)));
  accounts.onAccount({ did, active: true, time: at(2) });
  await accounts.checkReactivated();
  await until(() => sb.rows('trackerapp_tracker_records').length === 1); // the trackers are read and written
  assert.equal(sb.rows('trackerapp_tracker_records').length, 1, 'tracker back mid read');
  const rpcs = sb.calls.filter((c) => c.op === 'rpc').length;
  accounts.onAccount({ did, active: false, status: 'deactivated', time: at(1) }); // the other host's copy of the old event
  assert.equal(db.hasPendingPurge(did), false, 'not applied');
  open();
  await accounts._readBacksDone();
  await flushAll();
  accounts.onAccount({ did, active: true, time: at(2) }); // and its copy of active: a no-op
  await accounts.checkReactivated();
  await accounts._readBacksDone();
  assert.equal(sb.calls.filter((c) => c.op === 'rpc').length, rpcs, 'no second purge');
  assert.equal(sb.rows('trackerapp_tracker_records').length, 1, 'the active account keeps its tracker');
  assert.equal(sb.rows('trackerapp_like_records').length, 1);
  assert.equal(inactiveRows().length, 0, 'read back, so no longer remembered');
});

test('B4-1: a takedown while the account is being read back stops the read and keeps the inactive row', async () => {
  const did = 'did:plc:again';
  await ingestCommit(def('number'), did, commit('number', 'create', 't1', tracker, '3a1'));
  await flushAll();
  await purged(did, 'deactivated', at(1));
  const repo = net.repo(did, { [`${NS}.number`]: [['t1', tracker]], [`${NS}.like`]: [['L1', like('at://did:plc:bob/to.atpota.tracker.entry/e1')]] });
  let open;
  repo.gates.set(`${NS}.like`, new Promise((r) => (open = r)));
  accounts.onAccount({ did, active: true, time: at(2) });
  await accounts.checkReactivated();
  await until(() => sb.rows('trackerapp_tracker_records').length === 1);
  assert.equal(sb.rows('trackerapp_tracker_records').length, 1, 'tracker back mid read');
  accounts.onAccount({ did, active: false, status: 'takendown', time: at(3) });
  await flushAll(); // the takedown's purge is written
  open(); // the rest of the listing comes in after it
  await accounts._readBacksDone();
  await flushAll();
  assert.equal(sb.rows('trackerapp_tracker_records').length, 0);
  assert.equal(sb.rows('trackerapp_like_records').length, 0, 'nothing of the taken-down account written after the purge');
  assert.equal(sb.rows('trackerapp_notifications').length, 0);
  assert.deepEqual(inactiveRows().map((r) => [r.did, r.status]), [[did, 'takendown']], 'still remembered');
});

test('B4-2: a read-back restores old rows at their own time; a like seen before stays seen; a batch mixing them with live rows writes both', async () => {
  const did = 'did:plc:away';
  const s = 'at://did:plc:bob/to.atpota.tracker.entry/e1';
  const old = { ...like(s), createdAt: '2026-10-02T09:00:00.000Z' };
  await ingestCommit(def('entry'), did, commit('entry', 'create', 'e1', entry(did, 1), '3e1'));
  await ingestCommit(def('like'), did, commit('like', 'create', 'L1', old, '3e2'));
  await flushAll();
  const lastSeen = Date.parse(sb.rows('trackerapp_notifications')[0].indexed_at); // bob opened Notifications
  await purged(did, 'deactivated', at(1));
  const purgedAt = inactiveRows()[0].purged_at;
  net.repo(did, { [`${NS}.entry`]: [['e1', entry(did, 1)]], [`${NS}.like`]: [['L1', old]] });
  // A live like from someone else waits in the same batch as the restored one.
  await ingestCommit(def('like'), 'did:plc:amy', commit('like', 'create', 'A1', like(s), '3e3'));
  accounts.onAccount({ did, active: true, time: at(2) });
  await accounts.checkReactivated();
  await accounts._readBacksDone();
  const e = sb.rows('trackerapp_entry_records')[0];
  assert.equal(Date.parse(e.indexed_at), Date.parse('2026-10-02T08:00:00Z'), 'the entry sorts at its own time, not at the top of the feeds');
  assert.ok(Date.parse(e.indexed_at) <= Date.parse(purgedAt));
  const n = sb.rows('trackerapp_notifications').find((x) => x.actor_did === did);
  assert.ok(n, 'the like notification is back');
  assert.ok(Date.parse(n.indexed_at) <= lastSeen, 'and reads as already seen');
  assert.equal(sb.rows('trackerapp_like_records').length, 2, 'the live like and the restored one');
  assert.ok(sb.rows('trackerapp_like_records').find((r) => r.did === 'did:plc:amy').indexed_at, 'the live one keeps its DEFAULT');
  assert.deepEqual(sb.refused.filter((c) => c === '23502'), [], 'no batch nulled an indexed_at');
  assert.equal(inactiveRows().length, 0);
  // When a restored row happened: createdAt, never later than now, else the purge.
  const now = Date.parse('2026-10-31T12:00:00Z');
  assert.equal(restoredAt('2026-10-02T08:00:00Z', purgedAt, now), '2026-10-02T08:00:00Z');
  assert.equal(restoredAt('2099-01-01T00:00:00Z', purgedAt, now), '2026-10-31T12:00:00.000Z');
  assert.equal(Date.parse(restoredAt(undefined, '2026-10-20T00:00:00.123456+00:00', now)), Date.parse('2026-10-20T00:00:00.123Z'));
});

test('B4-2: backfill.js, run as the log says after a read-back gave up, restores at their own time and clears the inactive row', async () => {
  const did = 'did:plc:fallback';
  const s = 'at://did:plc:bob/to.atpota.tracker.entry/e1';
  const old = { ...like(s), createdAt: '2026-10-02T09:00:00.000Z' };
  await ingestCommit(def('like'), did, commit('like', 'create', 'L1', old, '3g1'));
  await flushAll();
  const lastSeen = Date.parse(sb.rows('trackerapp_notifications')[0].indexed_at); // bob opened Notifications
  await purged(did, 'deactivated', at(1));
  net.repo(did, { [`${NS}.like`]: [['L1', old]] }, { revFails: 3 }); // every attempt fails
  accounts.onAccount({ did, active: true, time: at(2) });
  await accounts.checkReactivated();
  await accounts._readBacksDone();
  assert.equal(inactiveRows().length, 1, 'the read-back gave up');
  // backfill.js runs in its own process: no revisions seen.
  _resetRevs();
  const res = await repo.backfillRepo(did, { onCollection: () => db.flush({ force: true }) });
  await flushAll();
  assert.equal(res.restored, true);
  const n = sb.rows('trackerapp_notifications').find((x) => x.actor_did === did);
  assert.ok(n, 'the like notification is back');
  assert.equal(Date.parse(n.indexed_at), Date.parse(old.createdAt), 'at the like’s own time');
  assert.ok(Date.parse(n.indexed_at) <= lastSeen, 'so bob doesn’t see it as new');
  assert.equal(Date.parse(sb.rows('trackerapp_like_records')[0].indexed_at), Date.parse(old.createdAt));
  assert.equal(res.cleared, true);
  assert.equal(inactiveRows().length, 0, 'restored, so no longer remembered');
  // A repo the consumer never purged is read as before: indexed_at is the DEFAULT.
  const other = 'did:plc:plain';
  net.repo(other, { [`${NS}.like`]: [['L1', old]] });
  const plain = await repo.backfillRepo(other, { onCollection: () => db.flush({ force: true }) });
  await flushAll();
  assert.equal(plain.restored, false);
  assert.notEqual(Date.parse(sb.rows('trackerapp_like_records').find((r) => r.did === other).indexed_at), Date.parse(old.createdAt));
});

test('B4-3: a read-back without the repo revision keeps the inactive row and tries again', async () => {
  const did = 'did:plc:norev';
  const s = 'at://did:plc:bob/to.atpota.tracker.entry/e1';
  await ingestCommit(def('like'), did, commit('like', 'create', 'L1', like(s), '3v1')); // seen moments ago
  await flushAll();
  await purged(did, 'deactivated', at(1));
  const repo = net.repo(did, { [`${NS}.like`]: [['L1', like(s)]] }, { revFails: 3 });
  accounts.onAccount({ did, active: true, time: at(2) });
  await accounts.checkReactivated();
  await accounts._readBacksDone();
  assert.equal(repo.revCalls, 3, 'every attempt asked for the revision');
  assert.equal(inactiveRows().length, 1, 'not read, so still remembered');
  assert.equal(sb.rows('trackerapp_like_records').length, 0);
  // The PDS answers on the first attempt this time.
  repo.revFails = 1;
  accounts.onAccount({ did, active: false, status: 'deactivated', time: at(3) });
  await flushAll();
  accounts.onAccount({ did, active: true, time: at(4) });
  await accounts.checkReactivated();
  await accounts._readBacksDone();
  assert.equal(sb.rows('trackerapp_like_records').length, 1, 'the like recently seen is read back, not skipped');
  assert.equal(inactiveRows().length, 0);
});

test('B4-3: a read-back whose rows aren’t written keeps the inactive row, and its event holds the cursor', async () => {
  const did = 'did:plc:outage';
  const s = 'at://did:plc:bob/to.atpota.tracker.entry/e1';
  await ingestCommit(def('like'), did, commit('like', 'create', 'L1', like(s), '3w1'));
  await flushAll();
  await purged(did, 'deactivated', at(1));
  net.repo(did, { [`${NS}.like`]: [['L1', like(s)]] });
  // The like table's writes fail as in an outage; the inactive row's delete would go through.
  const from = sb.from;
  let failing = true;
  let tried = 0;
  sb.from = (table) => {
    const q = from(table);
    if (table !== 'trackerapp_like_records' || !failing) return q;
    return { ...q, upsert: () => (tried++, Promise.resolve({ data: null, status: 0, error: { code: '', message: 'TypeError: fetch failed' } })) };
  };
  cursor.recordCursor(500);
  accounts.onAccount({ did, active: true, time: at(2) }, 500);
  cursor.recordCursor(600);
  await accounts.checkReactivated();
  await until(() => tried > 0); // its like was read and failed to write
  assert.equal(cursor.safeCursor(), 500, 'a restart now replays the event that brought the account back');
  await accounts._readBacksDone();
  assert.equal(inactiveRows().length, 1, 'rows not written, so still remembered');
  // The read-back gave up, but its like and notification still wait: they
  // hold the event, so a restart now replays it and finds the inactive row.
  assert.ok(db.pendingCount() > 0, 'its rows still wait to be written');
  assert.equal(cursor.safeCursor(), 500, 'the waiting rows still hold the event that brought the account back');
  failing = false;
  sb.from = from;
  await db.whenIdle();
  await flushAll();
  assert.equal(sb.rows('trackerapp_like_records').length, 1, 'written once the outage ends');
  assert.equal(cursor.safeCursor(), 600, 'let go once they are written');
  await db.stopWriter({ deadlineMs: 50 });
});

test('B4-n1: an account whose rows were only waiting in the buffer when it deactivated is remembered and read back', async () => {
  const did = 'did:plc:new';
  sb.failNext(1000);
  await ingestCommit(def('number'), did, commit('number', 'create', 't1', tracker, '3b1'));
  await flushAll(); // the outage: the tracker waits in the buffer
  accounts.onAccount({ did, active: false, status: 'deactivated', time: at(1) }); // drops it
  sb.failNext(0);
  await flushAll();
  const rpc = sb.calls.filter((c) => c.op === 'rpc').pop();
  assert.deepEqual(rpc.args.p_remember, [true]);
  assert.deepEqual(inactiveRows().map((r) => r.did), [did], 'remembered with no row in the database');
  // Rows in a flush that fails while the deactivation arrives count too.
  const other = 'did:plc:inflight';
  await ingestCommit(def('number'), other, commit('number', 'create', 't1', tracker, '3b2'));
  sb.failNext(1000);
  const out = db.flush({ force: true });
  accounts.onAccount({ did: other, active: false, status: 'suspended', time: at(1) });
  await out;
  sb.failNext(0);
  await flushAll();
  assert.deepEqual(inactiveRows().map((r) => r.did).sort(), [did, other].sort());
  // Back again: its tracker is read from the PDS.
  net.repo(did, { [`${NS}.number`]: [['t1', tracker]] });
  accounts.onAccount({ did, active: true, time: at(2) });
  await accounts.checkReactivated();
  await accounts._readBacksDone();
  assert.deepEqual(sb.rows('trackerapp_tracker_records').map((r) => r.uri), [`at://${did}/${NS}.number/t1`]);
  assert.deepEqual(inactiveRows().map((r) => r.did), [other]);
});

test('B4-n1: a create waiting on its handle when the account deactivates gets the account remembered', async () => {
  const did = 'did:plc:first';
  net.delay.set(did, 80);
  const creating = ingestCommit(def('number'), did, commit('number', 'create', 't1', tracker, '3f1'));
  await sleep(10);
  accounts.onAccount({ did, active: false, status: 'deactivated', time: at(1) });
  await flushAll(); // nothing of it written or waiting: not remembered yet
  assert.equal(inactiveRows().length, 0);
  assert.equal(await creating, 'stale');
  await flushAll();
  assert.equal(sb.rows('trackerapp_tracker_records').length, 0);
  assert.deepEqual(inactiveRows().map((r) => r.did), [did], 'remembered once the create gave way');
});

// ---- B16: a read-back that gave up is tried again later -------------------------------
const { config } = await import('../src/config.js');
/** A clock for checkReactivated: each call is past every round due so far. */
let recheckClock = 0;
const later = () => (recheckClock = Math.max(recheckClock, Date.now()) + config.readBackRecheckMs + 1000);

test('B16: a read-back that gives up before it writes a row is tried again later, and clears the inactive row', async () => {
  const did = 'did:plc:slowpds';
  const s = 'at://did:plc:bob/to.atpota.tracker.entry/e1';
  await ingestCommit(def('like'), did, commit('like', 'create', 'L1', like(s), '3s1'));
  await flushAll();
  await purged(did, 'deactivated', at(1));
  const repo = net.repo(did, { [`${NS}.like`]: [['L1', like(s)]] }, { revFails: 3 }); // its PDS is down for the first round
  cursor.recordCursor(500);
  accounts.onAccount({ did, active: true, time: at(2) }, 500);
  cursor.recordCursor(600);
  await accounts.checkReactivated();
  await accounts._readBacksDone();
  assert.equal(repo.revCalls, 3, 'the first round gave up');
  assert.equal(sb.rows('trackerapp_like_records').length, 0);
  assert.equal(inactiveRows().length, 1);
  assert.equal(cursor.safeCursor(), 600, 'nothing holds the cursor while it waits');
  assert.deepEqual([...accounts._retrying()], [[did, 1]], 'waiting for its next round');
  await accounts.checkReactivated(); // not due yet
  await accounts._readBacksDone();
  assert.equal(repo.revCalls, 3, 'not tried again before it is due');
  await accounts.checkReactivated(later());
  await accounts._readBacksDone();
  assert.equal(repo.revCalls, 4, 'tried again once due');
  assert.equal(sb.rows('trackerapp_like_records').length, 1, 'read back');
  assert.equal(inactiveRows().length, 0, 'and no longer remembered');
  assert.equal(accounts._retrying().size, 0);
});

test('B16: the later rounds stop after READBACK_RECHECK_ROUNDS, on an account event, and once the inactive row is gone', async () => {
  const s = 'at://did:plc:bob/to.atpota.tracker.entry/e1';
  const down = async (did, rev) => {
    await ingestCommit(def('like'), did, commit('like', 'create', 'L1', like(s), rev));
    await flushAll();
    await purged(did, 'deactivated', at(1));
    const repo = net.repo(did, { [`${NS}.like`]: [['L1', like(s)]] }, { revFails: 1e6 }); // never answers
    accounts.onAccount({ did, active: true, time: at(2) });
    return repo;
  };
  // Bounded: the first round and READBACK_RECHECK_ROUNDS more, then it stops.
  const gone = await down('did:plc:gonepds', '3x1');
  await accounts.checkReactivated();
  await accounts._readBacksDone();
  for (let i = 0; i < config.readBackRecheckRounds + 2; i++) {
    await accounts.checkReactivated(later());
    await accounts._readBacksDone();
  }
  assert.equal(gone.revCalls, 3 * (1 + config.readBackRecheckRounds), 'three attempts a round, then no more');
  assert.equal(accounts._retrying().size, 0, 'nothing left waiting');
  assert.equal(inactiveRows().length, 1, 'the inactive row stays for backfill.js');
  // An account event lets the waiting round go: deactivated again, it is purged and not read.
  const away = await down('did:plc:awayagain', '3x2');
  await accounts.checkReactivated();
  await accounts._readBacksDone();
  assert.equal(accounts._retrying().get('did:plc:awayagain'), 1);
  accounts.onAccount({ did: 'did:plc:awayagain', active: false, status: 'deactivated', time: at(3) });
  assert.equal(accounts._retrying().has('did:plc:awayagain'), false, 'let go by the event');
  await flushAll();
  await accounts.checkReactivated(later());
  await accounts._readBacksDone();
  assert.equal(away.revCalls, 3, 'not tried again once inactive');
  // backfill.js cleared the row meanwhile: nothing to read back.
  const fixed = await down('did:plc:backfilled', '3x3');
  await accounts.checkReactivated();
  await accounts._readBacksDone();
  sb.db.set('trackerapp_inactive_accounts', inactiveRows().filter((r) => r.did !== 'did:plc:backfilled'));
  await accounts.checkReactivated(later());
  await accounts._readBacksDone();
  assert.equal(fixed.revCalls, 3, 'not read again once its row is gone');
  assert.equal(accounts._retrying().size, 0);
});

test('B16: a later round waits while the last round’s rows still wait, so they keep holding the cursor', async () => {
  const did = 'did:plc:stillwaiting';
  const s = 'at://did:plc:bob/to.atpota.tracker.entry/e1';
  await ingestCommit(def('like'), did, commit('like', 'create', 'L1', like(s), '3q1'));
  await flushAll();
  await purged(did, 'deactivated', at(1));
  const repo = net.repo(did, { [`${NS}.like`]: [['L1', like(s)]] });
  // The like table's writes fail as in an outage.
  const from = sb.from;
  let failing = true;
  sb.from = (table) => {
    const q = from(table);
    if (table !== 'trackerapp_like_records' || !failing) return q;
    return { ...q, upsert: () => Promise.resolve({ data: null, status: 0, error: { code: '', message: 'TypeError: fetch failed' } }) };
  };
  cursor.recordCursor(500);
  accounts.onAccount({ did, active: true, time: at(2) }, 500);
  cursor.recordCursor(600);
  await accounts.checkReactivated();
  await accounts._readBacksDone();
  assert.equal(repo.revCalls, 3);
  assert.equal(cursor.safeCursor(), 500, 'its rows wait, holding the event');
  await accounts.checkReactivated(later()); // due, but its rows still wait
  await accounts._readBacksDone();
  assert.equal(repo.revCalls, 3, 'not read again over the rows still waiting');
  assert.equal(cursor.safeCursor(), 500, 'so they still hold the event');
  assert.equal(accounts._retrying().get(did), 2, 'that round counted');
  failing = false;
  sb.from = from;
  await db.whenIdle();
  await flushAll();
  assert.equal(sb.rows('trackerapp_like_records').length, 1);
  assert.equal(inactiveRows().length, 1, 'written, but the row was not cleared');
  await accounts.checkReactivated(later()); // the next round reads it back and clears the row
  await accounts._readBacksDone();
  assert.equal(repo.revCalls, 4);
  assert.equal(inactiveRows().length, 0);
  assert.equal(cursor.safeCursor(), 600);
  await db.stopWriter({ deadlineMs: 50 });
});

/** The like table's writes fail as in an outage until restore(); `hang()` makes the next one wait until released. */
function likeOutage() {
  const from = sb.from;
  let gate = null;
  const o = { on: true };
  sb.from = (table) => {
    const q = from(table);
    if (table !== 'trackerapp_like_records' || !o.on) return q;
    return {
      ...q,
      upsert: async () => {
        if (gate) {
          const g = gate;
          gate = null;
          await g;
        }
        return { data: null, status: 0, error: { code: '', message: 'TypeError: fetch failed' } };
      },
    };
  };
  o.hang = () => {
    let release;
    gate = new Promise((r) => (release = r));
    return release;
  };
  o.restore = () => {
    o.on = false;
    sb.from = from;
  };
  return o;
}

/** An account purged, back at time_us 500, whose first read-back round gave up before it wrote a row; its like L1 is updated live at 700. */
async function liveWriteWhileWaiting(did) {
  const s = 'at://did:plc:bob/to.atpota.tracker.entry/e1';
  await ingestCommit(def('like'), did, commit('like', 'create', 'L1', like(s), '3w1'));
  await flushAll();
  await purged(did, 'deactivated', at(1));
  const r = net.repo(did, { [`${NS}.like`]: [['L1', like(s)]] }, { revFails: 3 });
  cursor.recordCursor(500);
  accounts.onAccount({ did, active: true, time: at(2) }, 500);
  cursor.recordCursor(600);
  await accounts.checkReactivated();
  await accounts._readBacksDone();
  assert.equal(accounts._retrying().get(did), 1);
  const outage = likeOutage();
  await ingestCommit(def('like'), did, commit('like', 'update', 'L1', { ...like(s), createdAt: '2026-10-31T11:00:00.000Z' }, '3w2'), { t: 700 });
  cursor.recordCursor(700);
  cursor.recordCursor(800);
  await flushAll();
  assert.equal(cursor.safeCursor(), 700, 'the live write waits, holding its event');
  return { r, outage };
}

test('B16 verifier: a later round’s row that replaces a live write still waiting keeps holding its event', async () => {
  const did = 'did:plc:livewrite';
  const { outage } = await liveWriteWhileWaiting(did);
  await accounts.checkReactivated(later()); // round 1 reads L1 over the waiting live write
  await until(() => cursor.safeCursor() !== 700, 300);
  assert.equal(cursor.safeCursor(), 700, 'while the round runs, a restart still replays the live write');
  await accounts._readBacksDone();
  assert.equal(cursor.safeCursor(), 700, 'and after it gave up');
  outage.restore();
  await db.whenIdle();
  await flushAll();
  assert.equal(sb.rows('trackerapp_like_records').length, 1);
  assert.equal(cursor.safeCursor(), 800, 'let go once written');
  await db.stopWriter({ deadlineMs: 50 });
});

test('B16 verifier: a later round’s row enqueued while the live write’s flush is out, and that flush fails, keeps holding its event', async () => {
  const did = 'did:plc:midflush';
  const { r, outage } = await liveWriteWhileWaiting(did);
  let openListing;
  let reached = false;
  const listing = new Promise((res) => (openListing = res));
  r.gates.set(`${NS}.like`, { then: (ok, no) => ((reached = true), listing.then(ok, no)) });
  const running = accounts.checkReactivated(later()); // round 1 stops at the like listing
  await until(() => reached, 5000);
  assert.ok(reached, 'round 1 is at the like listing');
  await db.whenIdle();
  const release = outage.hang();
  const out = db.flush({ force: true }); // the writer's timer: the live write is out
  await sleep(5);
  openListing(); // and round 1 reads L1 meanwhile
  await until(() => db.pendingCount() > 0);
  assert.ok(db.pendingCount() > 0, 'the round’s row waits beside the flush');
  release();
  await out;
  assert.equal(cursor.safeCursor(), 700, 'the failed flush put the live write back behind the round’s row, which holds its event');
  await running;
  await accounts._readBacksDone();
  outage.restore();
  await db.whenIdle();
  await flushAll();
  assert.equal(cursor.safeCursor(), 800, 'let go once written');
  await db.stopWriter({ deadlineMs: 50 });
});

// ---- the README's env template --------------------------------------------------------

test('README: the env template the README and the unit file point to exists and lists every variable the consumer reads', () => {
  const dir = new URL('..', import.meta.url);
  const read = (f) => readFileSync(new URL(f, dir), 'utf8');
  const named = new Set(['README.md', 'tracker-jetstream.service'].flatMap((f) => [...read(f).matchAll(/\.env\.[a-z]+/g)].map((m) => m[0])));
  // The repo's .gitignore ignores .env.* except .env.example, so that is the one name a template can have.
  assert.deepEqual([...named], ['.env.example']);
  assert.ok(existsSync(new URL('.env.example', dir)), '.env.example exists');
  const template = read('.env.example');
  const vars = new Set();
  for (const f of ['src/config.js', 'src/logger.js']) {
    for (const m of read(f).matchAll(/(?:int|bool)\('([A-Z_]+)'|process\.env\.([A-Z_]+)/g)) vars.add(m[1] || m[2]);
  }
  assert.ok(vars.has('SUPABASE_KEY') && vars.has('READBACK_RECHECK_ROUNDS') && vars.has('LOG_LEVEL'), 'the variables are found');
  for (const v of vars) assert.match(template, new RegExp(`^(# )?${v}=`, 'm'), `${v} is in .env.example`);
  assert.doesNotMatch(template, /^SUPABASE_KEY=eyJ/m, 'no real key');
});
