#!/usr/bin/env node
/**
 * check-moderation: who is a moderator, and /moderation/review over fakes
 * (D-65, docs/MODERATION.md §4).
 *
 *   node scripts/check-moderation.mjs
 *
 * What it proves: MODERATOR_DIDS is read as a list of DIDs and nothing else;
 * nobody but a moderator gets past 403, and nothing is read for them; the
 * moderator an action is by is the session's, never the request's; a
 * moderator can't be acted on; a request is turned into sql/038's arguments
 * exactly; the session says `moderator` only to one. What the SQL then does
 * is check-moderation-sql.mjs.
 */
import { createRequire } from 'node:module';
import Module from 'node:module';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { isDeepStrictEqual } from 'node:util';
import { readFileSync } from 'node:fs';

const require = createRequire(import.meta.url);
const BACKEND = join(dirname(fileURLToPath(import.meta.url)), '..');
const say = console.log.bind(console);
for (const level of ['log', 'info', 'warn', 'error', 'debug']) console[level] = () => {};

let failures = 0;
let checks = 0;
const ok = (cond, what) => { checks++; if (!cond) { failures++; say(`  ✗ ${what}`); } };
const same = (got, want, what) => ok(isDeepStrictEqual(got, want), `${what}: got ${JSON.stringify(got)}, want ${JSON.stringify(want)}`);
async function group(name, fn) {
  const before = failures;
  try { await fn(); } catch (e) { failures++; say(`  ✗ ${name} threw: ${e.stack || e}`); }
  say(`${failures === before ? '✓' : '✗'} ${name}`);
}

const MOD = 'did:plc:modmodmodmodmodmodmodmod';
const BRAND = 'did:web:ethogram.app';
const ANN = 'did:plc:annannannannannannannann';
const BEN = 'did:plc:benbenbenbenbenbenbenben';
const NS = 'app.ethogram';
const ENTRY = `at://${BEN}/${NS}.entry/3lf2abc`;

const { moderatorDids, isModerator } = require('../lib/moderators.js');

await group('MODERATOR_DIDS: a list of DIDs, and nothing else', () => {
  same([...moderatorDids({})], [], 'unset: nobody');
  same([...moderatorDids({ MODERATOR_DIDS: '' })], [], 'empty: nobody');
  same([...moderatorDids({ MODERATOR_DIDS: `${MOD}, ${BRAND}` })], [MOD, BRAND], 'commas');
  same([...moderatorDids({ MODERATOR_DIDS: `${MOD}\n${BRAND}  ${MOD}` })], [MOD, BRAND], 'spaces and lines, each once');
  same([...moderatorDids({ MODERATOR_DIDS: `alex.example, *, true, ${MOD}` })], [MOD], 'a handle, a star or a word is nobody');
  ok(isModerator(MOD, { MODERATOR_DIDS: MOD }), 'the one named is one');
  ok(!isModerator(ANN, { MODERATOR_DIDS: MOD }), 'anyone else isn\'t');
  ok(!isModerator('', { MODERATOR_DIDS: MOD }) && !isModerator(null, { MODERATOR_DIDS: MOD }) && !isModerator(undefined, { MODERATOR_DIDS: MOD }), 'nor is nobody');
  ok(!isModerator(MOD.slice(0, -1), { MODERATOR_DIDS: MOD }) && !isModerator(`${MOD}x`, { MODERATOR_DIDS: MOD }), 'nor a DID that begins or ends another');
  ok(!isModerator(MOD, {}), 'with the setting unset, nobody is');
});

process.env.MODERATOR_DIDS = `${MOD},${BRAND}`;
const review = require('../api/moderation/review.js');
const { validateAct } = review;

await group('a request, as what sql/038 is called with', () => {
  const subject = { type: 'entry', did: BEN, uri: ENTRY };
  same(validateAct({ action: 'hide', subject, note: '  spam links ' }), { args: { action: 'hide', type: 'entry', did: BEN, uri: ENTRY, collection: `${NS}.entry`, note: 'spam links' } }, 'hide');
  same(validateAct({ action: 'hide', subject: { ...subject, collection: 'app.evil.thing' } }).args.collection, `${NS}.entry`, 'the collection is the address\'s own, never the request\'s');
  // Another app's record is never in the index: feedback (D-61) is
  // userinput.app's, and is reported through the same sheet.
  for (const coll of ['app.userinput.discussion', 'app.userinput.reply', 'app.bsky.feed.post', 'to.atpota.tracker.entry', `${NS}.nothing`]) {
    const uri = `at://${BEN}/${coll}/3kaaa`;
    same(validateAct({ action: 'hide', subject: { type: 'comment', did: BEN, uri } }).code, 'not_indexed', `${coll}: a hide is refused, it would do nothing`);
    same(validateAct({ action: 'dismiss', subject: { type: 'comment', did: BEN, uri } }).args, { action: 'dismiss', type: 'comment', did: BEN, uri, collection: coll, note: null }, `${coll}: its reports can still be dismissed`);
    same(validateAct({ action: 'limit', subject: { type: 'comment', did: BEN, uri } }).args.type, 'account', `${coll}: and its account acted on`);
  }
  for (const coll of ['number', 'time', 'list', 'dataset', 'game', 'project', 'entry', 'comment', 'challenge']) {
    same(validateAct({ action: 'hide', subject: { type: 'tracker', did: BEN, uri: `at://${BEN}/${NS}.${coll}/3kaaa` } }).args?.collection, `${NS}.${coll}`, `${NS}.${coll} can be hidden`);
  }
  same(validateAct({ action: 'limit', subject: { type: 'account', did: BEN } }), { args: { action: 'limit', type: 'account', did: BEN, uri: null, collection: null, note: null } }, 'limit');
  same(validateAct({ action: 'stop', subject }).args, { action: 'stop', type: 'account', did: BEN, uri: null, collection: null, note: null }, 'a stop named from a record is still about the account');
  same(validateAct({ action: 'dismiss', subject }).args.uri, ENTRY, 'dismissing a record\'s reports');
  same(validateAct({ action: 'dismiss', subject: { type: 'account', did: BEN } }).args, { action: 'dismiss', type: 'account', did: BEN, uri: null, collection: null, note: null }, 'dismissing an account\'s');
  // A report may be about what can't be hidden (report.js takes a record in a
  // space, and any record key with no space or slash in it). Dismiss closes it.
  const SPACED = `at:space/did:plc:authority/${NS}.group/3kgroup/${BEN}/${NS}.entry/3kentry`;
  const ODD = `at://${BEN}/${NS}.entry/a,b(c)`;
  for (const uri of [SPACED, ODD]) {
    const report = require('../api/moderation/report.js');
    ok(!report.validateReport({ subjectType: 'entry', subjectUri: uri, subjectDid: BEN, reason: 'spam' }, 'did:plc:reporter').error, `a report may be about ${uri}`);
    same(validateAct({ action: 'dismiss', subject: { type: 'entry', did: BEN, uri } }).args, { action: 'dismiss', type: 'entry', did: BEN, uri, collection: `${NS}.entry`, note: null }, `so its reports can be dismissed: ${uri}`);
    same(validateAct({ action: 'hide', subject: { type: 'entry', did: BEN, uri } }).code, 'invalid', 'though it can\'t be hidden: it isn\'t in the index');
  }
  same(validateAct({ action: 'dismiss', subject: { type: 'entry', did: BEN, uri: SPACED.replace(BEN, 'did:plc:someoneelse') } }).code, 'invalid', 'a space record that isn\'t theirs is refused');
  same(validateAct({ action: 'dismiss', subject: { type: 'entry', did: BEN, uri: `at://${BEN}/${NS}.entry/has space` } }).code, 'invalid', 'as is an address with a space in it');
  same(validateAct({ action: 'dismiss', subject: { type: 'entry', did: BEN, uri: `at://${BEN}/${NS}.entry/${'x'.repeat(600)}` } }).code, 'invalid', 'or one longer than a report can carry');
  same(validateAct({ action: 'hide', subject, note: 'x'.repeat(900) }).args.note.length, 500, 'a note is cut at 500');
  same(validateAct({ action: 'hide', subject, note: '   ' }).args.note, null, 'an empty note is none');
  same(validateAct({ action: 'lift', id: 7 }), { lift: { id: 7, reopen: false } }, 'lift');
  same(validateAct({ action: 'lift', id: '7', reopen: true }), { lift: { id: 7, reopen: true } }, 'lift, and open its reports again');
  same(validateAct({ action: 'lift', id: 7, reopen: 'yes' }).lift.reopen, false, 'reopen only when it is true');

  const refused = (body, code = 'invalid') => same(validateAct(body).code, code, `refused: ${JSON.stringify(body)}`);
  refused(null);
  refused({});
  refused({ action: 'delete', subject });
  refused({ action: 'lift' });
  refused({ action: 'lift', id: 0 });
  refused({ action: 'lift', id: -3 });
  refused({ action: 'lift', id: '7; DROP' });
  refused({ action: 'lift', id: 1.5 });
  refused({ action: 'hide', subject: { type: 'entry', did: 'ben.example', uri: ENTRY } });
  refused({ action: 'hide', subject: { type: 'entry', did: BEN } });
  refused({ action: 'hide', subject: { type: 'entry', did: BEN, uri: `at://${ANN}/${NS}.entry/3lf2abc` } });
  refused({ action: 'hide', subject: { type: 'entry', did: BEN, uri: `at:space/${BEN}/${NS}.personal/self/${BEN}/${NS}.entry/3lf2abc` } });
  refused({ action: 'hide', subject: { type: 'entry', did: BEN, uri: `${ENTRY}/extra` } });
  refused({ action: 'hide', subject: { type: 'entry', did: BEN, uri: `at://${BEN}/${NS}.entry/` } });
  refused({ action: 'hide', subject: { type: 'account', did: BEN, uri: ENTRY } });
  refused({ action: 'hide', subject: { type: 'post', did: BEN, uri: ENTRY } });
  refused({ action: 'hide', subject, note: 7 });
  // A moderator can't be acted on, whichever way it is asked.
  for (const action of ['hide', 'limit', 'stop', 'dismiss']) {
    refused({ action, subject: { type: 'entry', did: MOD, uri: `at://${MOD}/${NS}.entry/3lf2abc` } }, 'protected');
  }
  refused({ action: 'stop', subject: { type: 'account', did: BRAND } }, 'protected');
  same(validateAct({ action: 'stop', subject: { type: 'account', did: BEN } }, { moderators: new Set([BEN]) }).code, 'protected', 'by the list it is given');
});

/* ── The handler, over a fake database ───────────────────────────────────── */

/** `from(table)` chains that answer `tables[table]`, and `rpc(name, args)`; each call is noted. */
function fakeDb({ tables = {}, rpc = {}, fail = {} } = {}) {
  const calls = [];
  const chain = (table) => {
    const q = { table, filters: [] };
    const self = new Proxy({}, {
      get(_, key) {
        if (key === 'then') {
          return (yes) => {
            calls.push({ from: table, filters: q.filters });
            if (fail[table]) return yes({ data: null, error: fail[table] });
            let rows = tables[table] || [];
            for (const [op, a, b] of q.filters) {
              if (op === 'eq') rows = rows.filter((r) => r[a] === b);
              if (op === 'in') rows = rows.filter((r) => b.includes(r[a]));
              if (op === 'is') rows = rows.filter((r) => (r[a] ?? null) === b);
            }
            return yes({ data: rows, error: null });
          };
        }
        return (...args) => { q.filters.push([key, ...args]); return self; };
      },
    });
    return self;
  };
  return {
    calls,
    from: chain,
    rpc: async (name, args) => {
      calls.push({ rpc: name, args });
      if (fail[name]) return { data: null, error: fail[name] };
      return { data: typeof rpc[name] === 'function' ? rpc[name](args) : rpc[name] ?? null, error: null };
    },
  };
}

async function call({ method = 'GET', body, token = 'Bearer t', session = { userDid: MOD }, db = fakeDb() } = {}) {
  const stubs = {
    './supabase': { getSupabaseClient: () => db },
    './oauth-storage': { frontendSessionStore: { validateWithDetails: async () => session } },
  };
  const file = join(BACKEND, 'api/moderation/review.js');
  delete require.cache[file];
  const load = Module._load;
  Module._load = function (request, ...rest) {
    const name = `./${request.split('/').pop()}`;
    return Object.hasOwn(stubs, name) ? stubs[name] : load.call(this, request, ...rest);
  };
  const res = { statusCode: 200, headers: {}, setHeader: (k, v) => { res.headers[k] = v; return res; }, status: (c) => { res.statusCode = c; return res; }, json: (b) => { res.body = JSON.parse(JSON.stringify(b)); return res; }, end: () => res };
  try {
    const handler = require(file);
    await handler({ method, headers: token ? { authorization: token } : {}, body }, res);
  } finally {
    Module._load = load;
  }
  return { res, db };
}

const ROW = { id: 4, action: 'hide', subject_type: 'entry', subject_did: BEN, subject_uri: ENTRY, subject_collection: `${NS}.entry`, actor_did: MOD, note: null, reports: { spam: 2 }, created_at: '2027-01-01T10:00:00Z', lifted_at: null, lifted_by: null };

await group('only a moderator gets past the door, and nothing is read for anyone else', async () => {
  for (const method of ['GET', 'POST']) {
    const body = { action: 'stop', subject: { type: 'account', did: BEN } };
    let r = await call({ method, body, token: '' });
    same([r.res.statusCode, r.db.calls], [401, []], `${method}, no token`);
    r = await call({ method, body, session: { userDid: null } });
    same([r.res.statusCode, r.db.calls], [401, []], `${method}, a token that names no session`);
    r = await call({ method, body, session: { userDid: null, error: 'x' } });
    same([r.res.statusCode, r.db.calls], [503, []], `${method}, a session that couldn't be looked up`);
    r = await call({ method, body, session: { userDid: ANN } });
    same([r.res.statusCode, r.res.body.code, r.db.calls], [403, 'not_moderator', []], `${method}, signed in and not a moderator`);
    ok(!('reports' in r.res.body) && !('action' in r.res.body), `${method}: and the answer holds nothing`);
  }
  const r = await call({ method: 'PUT' });
  same(r.res.statusCode, 405, 'PUT');
  const none = await call({ db: null });
  same([none.res.statusCode, none.res.body.code], [503, 'not_configured'], 'no database: not set up');
});

await group('the queue: open reports, what stands, the log, and a line of each record', async () => {
  const lifted = { ...ROW, id: 2, action: 'limit', subject_type: 'account', subject_uri: null, subject_collection: null, lifted_at: '2026-12-30T00:00:00Z', lifted_by: MOD };
  const db = fakeDb({
    tables: {
      trackerapp_reports: [
        { id: 9, reporter_did: ANN, reporter_handle: 'ann.example', subject_type: 'entry', subject_uri: ENTRY, subject_did: BEN, subject_collection: `${NS}.entry`, reason: 'spam', details: 'links', status: 'open', created_at: '2027-01-01T09:00:00Z' },
        { id: 8, reporter_did: ANN, reporter_handle: null, subject_type: 'account', subject_uri: null, subject_did: BEN, subject_collection: null, reason: 'other', details: null, status: 'resolved', created_at: '2026-12-31T09:00:00Z' },
      ],
      trackerapp_moderation_actions: [ROW, lifted],
      trackerapp_entry_records: [{ uri: ENTRY, handle: 'ben.example', tracker_uri: `at://${BEN}/${NS}.number/run`, entry_date: '2026-12-31', note: 'buy   now\nhttp://spam.example', record: { title: 'Deal' } }],
      trackerapp_tracker_records: [{ uri: `at://${BEN}/${NS}.number/run`, handle: 'ben.example', name: 'Run', description: '' }],
    },
  });
  const { res } = await call({ db });
  same(res.statusCode, 200, 'answered');
  same(res.headers['Cache-Control'], 'no-store', 'never kept by a cache');
  same(res.body.reports, [{ id: 9, type: 'entry', did: BEN, uri: ENTRY, collection: `${NS}.entry`, reason: 'spam', details: 'links', reporter: ANN, reporterHandle: 'ann.example', at: '2027-01-01T09:00:00Z' }], 'the open reports, with who sent each');
  same(res.body.standing.map((a) => a.id), [4], 'what stands: the hide, not the lifted limit');
  same(res.body.standing[0], { id: 4, action: 'hide', type: 'entry', did: BEN, uri: ENTRY, collection: `${NS}.entry`, by: MOD, note: null, reports: { spam: 2 }, at: '2027-01-01T10:00:00Z', liftedAt: null, liftedBy: null }, 'in the app\'s words');
  same(res.body.log.map((a) => a.id), [4, 2], 'the log has both');
  same(res.body.excerpts, { [ENTRY]: { title: 'Run', text: 'Deal: buy now http://spam.example', day: '2026-12-31', handle: 'ben.example' } }, 'a line of the record, on one line');
  const empty = await call();
  same([empty.res.statusCode, empty.res.body.reports, empty.res.body.standing, empty.res.body.log, empty.res.body.excerpts], [200, [], [], [], {}], 'nothing waiting: empty lists');
  for (const code of ['42P01', 'PGRST205']) {
    const r = await call({ db: fakeDb({ fail: { trackerapp_moderation_actions: { code } } }) });
    same([r.res.statusCode, r.res.body.code], [503, 'not_configured'], `before sql/038 (${code}): not set up`);
  }
  const broken = await call({ db: fakeDb({ fail: { trackerapp_reports: { code: '57014', message: 'timeout' } } }) });
  same(broken.res.statusCode, 500, 'a read that failed is a failure, not an empty queue');
  ok(!('reports' in broken.res.body), 'with no list in it');
});

await group('acting: the moderator is the session\'s, and the answer is the action', async () => {
  const body = { action: 'hide', subject: { type: 'entry', did: BEN, uri: ENTRY }, note: 'spam', actor: ANN, p_actor: ANN, by: ANN };
  let r = await call({ method: 'POST', body, db: fakeDb({ rpc: { trackerapp_moderate: ROW } }) });
  same(r.db.calls, [{ rpc: 'trackerapp_moderate', args: { p_actor: MOD, p_action: 'hide', p_subject_type: 'entry', p_subject_did: BEN, p_subject_uri: ENTRY, p_subject_collection: `${NS}.entry`, p_note: 'spam' } }], 'one call, by the session\'s account whatever the request says');
  same([r.res.statusCode, r.res.body.success, r.res.body.already, r.res.body.action.id], [200, true, false, 4], 'answered with the action');
  r = await call({ method: 'POST', body, db: fakeDb({ rpc: { trackerapp_moderate: { ...ROW, already: true } } }) });
  same(r.res.body.already, true, 'one that already stood says so');
  r = await call({ method: 'POST', body: { action: 'lift', id: 4, reopen: true }, session: { userDid: BRAND }, db: fakeDb({ rpc: { trackerapp_moderation_lift: { ...ROW, lifted_at: '2027-01-01T10:01:00Z', lifted_by: BRAND } } }) });
  same(r.db.calls, [{ rpc: 'trackerapp_moderation_lift', args: { p_actor: BRAND, p_id: 4, p_reopen: true } }], 'lift, by the other moderator');
  same(r.res.body.action.liftedBy, BRAND, 'answered with who lifted it');
  r = await call({ method: 'POST', body: { action: 'lift', id: 99 }, db: fakeDb({ rpc: { trackerapp_moderation_lift: null } }) });
  same([r.res.statusCode, r.res.body.code], [404, 'not_found'], 'an action that isn\'t there');
  r = await call({ method: 'POST', body: { action: 'stop', subject: { type: 'account', did: BRAND } } });
  same([r.res.statusCode, r.res.body.code, r.db.calls], [400, 'protected', []], 'a moderator can\'t be stopped, and nothing is called');
  r = await call({ method: 'POST', body: { action: 'stop', subject: { type: 'account', did: MOD } } });
  same([r.res.statusCode, r.res.body.code], [400, 'protected'], 'nor themselves');
  r = await call({ method: 'POST', body: { action: 'hide' } });
  same([r.res.statusCode, r.res.body.code, r.db.calls], [400, 'invalid', []], 'a request that names nothing');
  for (const code of ['PGRST202', '42883']) {
    r = await call({ method: 'POST', body, db: fakeDb({ fail: { trackerapp_moderate: { code } } }) });
    same([r.res.statusCode, r.res.body.code], [503, 'not_configured'], `before sql/038 (${code}): not set up`);
  }
  r = await call({ method: 'POST', body, db: fakeDb({ fail: { trackerapp_moderate: { code: 'P0001', message: 'boom' } } }) });
  same(r.res.statusCode, 500, 'a failure is said');
  ok(!JSON.stringify(r.res.body).includes('boom'), 'without the database\'s words');
});

await group('the session says who is a moderator, and the route is there', async () => {
  const src = readFileSync(join(BACKEND, 'api/oauth/session.js'), 'utf8');
  ok(/moderator:\s*isModerator\(validation\.userDid\)/.test(src), 'capabilities.moderator is asked of the session\'s own DID');
  ok(/require\('\.\.\/\.\.\/lib\/moderators'\)/.test(src), 'from lib/moderators');
  const vercel = JSON.parse(readFileSync(join(BACKEND, 'vercel.json'), 'utf8'));
  ok(vercel.rewrites.some((r) => r.source === '/moderation/review' && r.destination === '/api/moderation/review'), '/moderation/review is routed');
  const headers = vercel.headers.find((h) => h.source === '/moderation/(.*)');
  const allowed = headers.headers.find((h) => h.key === 'Access-Control-Allow-Headers').value;
  ok(/Authorization/.test(allowed) && /Content-Type/.test(allowed), 'its preflight allows the two headers the app sends');
  // Nothing about moderation ever tells the person.
  const sql = readFileSync(join(BACKEND, '..', 'sql', '038_moderation_actions.sql'), 'utf8');
  ok(!/INSERT INTO trackerapp\.trackerapp_notifications/.test(sql), 'sql/038 writes no notification');
  ok(!/trackerapp_notifications/.test(readFileSync(join(BACKEND, 'api/moderation/review.js'), 'utf8')), 'nor does the endpoint');
});

say(`\n${checks - failures} of ${checks} checks passed`);
process.exit(failures ? 1 : 0);
