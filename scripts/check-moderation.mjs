#!/usr/bin/env node
/**
 * check-moderation: asserts the pure parts of moderation (plan P6.12):
 *
 *   - utils/moderation.js: who may report what (never your own), the subject
 *     a report sends, the one way a person is named, the sheet's title and
 *     detail line for every type, the words beside a Block (honest about a
 *     public record), what a failed send means, where a draft waits, and the
 *     copy rules (sentence case, no em dash, no exclamation mark);
 *   - utils/engagement.js: a tracker carries its mode (a missing one is
 *     everyone, whatever the owner's default), Save stamps a real mode, the
 *     five options mark the account default ("Followers · your default"),
 *     the words say "reply", not "comment", and with no viewer (signed
 *     out) no mode lets anyone respond;
 *   - backend/api/moderation/report.js#validateReport: the five subject
 *     types (comment included), strict shapes, the URI's parts agreeing with
 *     the DID and collection sent, no self-report, no reporter handle taken
 *     from the body; and the handler (with stand-ins for the session store
 *     and Supabase): not set up answers 503 not_configured before the
 *     session is checked, so does a missing table, a repeat answers with the
 *     open report, and one account is capped per hour;
 *   - parity: the reasons the frontend offers are the reasons the backend
 *     takes, and the subject types match; the preview harness's --report
 *     answers give the sheet the states their names say;
 *   - the moderator's side (D-66), utils/moderator.js: who may act on what
 *     (never their own, nothing in a space), a menu's items by what stands,
 *     the confirm's and the toasts' words, why an action failed, the queue
 *     grouped by subject, what stands as the Hidden view lists it, a list
 *     leaving what was taken down; parity with the report sheet's reasons
 *     and with what backend/api/moderation/review.js accepts; the copy
 *     rules; and the harness's fakes (preview/moderation.mjs) held to
 *     sql/038: the table of columns its read rules reach, the views, and
 *     what acting and undoing do. The SQL itself and the endpoint are run
 *     by backend/scripts/check-moderation-sql.mjs and check-moderation.mjs.
 *
 *   node scripts/check-moderation.mjs     → exits 0, prints a line per check
 */
import { createRequire } from 'node:module'
import { readFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

const HERE = dirname(fileURLToPath(import.meta.url))
const ROOT = join(HERE, '..')
const require = createRequire(import.meta.url)

const M = await import('../src/utils/moderation.js')
const E = await import('../src/utils/engagement.js')
const backend = require('../backend/api/moderation/report.js')

let failed = 0
let passed = 0
function check(name, fn) {
  try {
    fn()
    passed++
    console.log(`ok    ${name}`)
  } catch (e) {
    failed++
    console.log(`FAIL  ${name}\n      ${e.message}`)
  }
}
const eq = (a, b, what = '') => {
  const x = JSON.stringify(a)
  const y = JSON.stringify(b)
  if (x !== y) throw new Error(`${what ? `${what}: ` : ''}got ${x}, want ${y}`)
}
const ok = (v, what) => {
  if (!v) throw new Error(what || 'expected true')
}

const ME = 'did:plc:alexrivera'
const MIRA = 'did:plc:miraokafor'
const ENTRY = `at://${MIRA}/app.ethogram.entry/3kabc`
const TRACKER = `at://${MIRA}/app.ethogram.number/3ktrk`
const COMMENT = `at://${MIRA}/app.ethogram.comment/3kcom`
const CHALLENGE = `at://${MIRA}/app.ethogram.challenge/3kchl`
const SPACE_COMMENT = `at:space/${MIRA}/app.ethogram.group/3kgrp/${MIRA}/app.ethogram.comment/3kcom`

const account = { type: 'account', did: MIRA, handle: 'miraokafor.bsky.social', name: 'Mira Okafor' }
const tracker = { type: 'tracker', did: MIRA, uri: TRACKER, collection: 'app.ethogram.number', handle: 'miraokafor.bsky.social', name: 'Mira Okafor', label: 'Morning run' }
const entry = { type: 'entry', did: MIRA, uri: ENTRY, collection: 'app.ethogram.entry', name: 'Mira Okafor', label: 'Run 8.4 km' }
const reply = { type: 'comment', did: MIRA, uri: COMMENT, collection: 'app.ethogram.comment', name: 'Sam Lee', label: 'Dry at last. Same loop tomorrow?' }
const note = { ...reply, noun: 'note' }
const challenge = { type: 'challenge', did: MIRA, uri: CHALLENGE, collection: 'app.ethogram.challenge', label: 'Autumn kilometres' }

/* ---------------------------------------------------------------- reports */

check('who: the handle, else the name, else "this account"', () => {
  eq(M.whoWords({ handle: '@miraokafor.bsky.social' }), '@miraokafor.bsky.social')
  eq(M.whoWords({ name: 'Mira Okafor' }), 'Mira Okafor')
  eq(M.whoWords({}), 'this account')
  eq(M.whoWords(null), 'this account')
})

check('a person is named one way: the name, else the handle, else "this account"', () => {
  eq(M.personWords({ name: 'Mira Okafor', handle: 'miraokafor.bsky.social' }), 'Mira Okafor')
  eq(M.personWords({ handle: '@miraokafor.bsky.social' }), '@miraokafor.bsky.social')
  eq(M.personWords({ name: 'Someone', handle: 'sam.bsky.social' }), '@sam.bsky.social', 'a placeholder is not a name')
  eq(M.personWords({ name: '@sam.bsky.social' }), 'this account', 'a handle passed as a name is not a name')
  eq(M.personWords({}), 'this account')
  eq(M.personWords(null), 'this account')
})

check('the words beside a Block say it is a public record, and unfollow only when you follow', () => {
  const on = M.blockWords({ following: true })
  const off = M.blockWords({ following: false })
  ok(on.includes('stop following them'), on)
  ok(!off.includes('following'), off)
  for (const w of [on, off]) {
    ok(w.includes('public record'), `public record: ${w}`)
    ok(w.includes('aren’t told'), `not told: ${w}`)
  }
  eq(M.blockWords(), off)
})

check('never your own, and nothing without a record', () => {
  for (const t of [account, tracker, entry, reply, challenge]) {
    ok(M.canReportTarget(t, ME), `${t.type} by someone else`)
    ok(!M.canReportTarget({ ...t, did: ME }, ME), `your own ${t.type}`)
  }
  ok(!M.canReportTarget({ ...entry, uri: undefined }, ME), 'an entry with no uri')
  ok(!M.canReportTarget({ ...entry, uri: 'https://example.com' }, ME), 'not an at-uri')
  ok(!M.canReportTarget({ type: 'post', did: MIRA, uri: ENTRY }, ME), 'an unknown type')
  ok(!M.canReportTarget({ type: 'account' }, ME), 'no did')
  ok(M.canReportTarget(account, null), 'signed-out callers still get a decision')
})

check('the subject a report sends', () => {
  eq(M.reportSubject(account), { type: 'account', did: MIRA })
  eq(M.reportSubject(reply), { type: 'comment', uri: COMMENT, did: MIRA, collection: 'app.ethogram.comment' })
  eq(M.reportSubject({ ...entry, collection: undefined }), { type: 'entry', uri: ENTRY, did: MIRA, collection: null })
  eq(M.reportSubject({ ...entry, uri: null }), null)
})

check('the title names what is reported', () => {
  eq(M.reportTitle(account), 'Report Mira Okafor')
  eq(M.reportTitle({ type: 'account', did: MIRA, handle: 'miraokafor.bsky.social' }), 'Report @miraokafor.bsky.social')
  eq(M.reportTitle({ type: 'account', did: MIRA }), 'Report this account')
  eq(M.reportTitle(tracker), 'Report “Morning run”')
  eq(M.reportTitle({ ...tracker, label: undefined, trackerName: 'Garden log' }), 'Report “Garden log”')
  eq(M.reportTitle({ ...tracker, label: undefined }), 'Report this tracker')
  eq(M.reportTitle(entry), 'Report this check-in')
  eq(M.reportTitle(reply), 'Report this reply')
  eq(M.reportTitle(note), 'Report this note')
  eq(M.reportTitle(challenge), 'Report this challenge')
})

check('the detail line says which one, and whose', () => {
  eq(M.reportDetail(account), '@miraokafor.bsky.social', 'the handle says which account')
  eq(M.reportDetail({ type: 'account', did: MIRA, name: 'Mira Okafor' }), '', 'no handle to add')
  eq(M.reportDetail({ type: 'account', did: MIRA, handle: 'miraokafor.bsky.social' }), '', 'the title already shows the handle')
  eq(M.reportDetail(tracker), 'By Mira Okafor')
  eq(M.reportDetail(entry), 'Run 8.4 km · Mira Okafor')
  eq(M.reportDetail({ ...entry, name: undefined, handle: 'miraokafor.bsky.social' }), 'Run 8.4 km · @miraokafor.bsky.social')
  eq(M.reportDetail(reply), '“Dry at last. Same loop tomorrow?” · Sam Lee')
  eq(M.reportDetail(challenge), 'Autumn kilometres')
  eq(M.reportDetail({ ...challenge, name: 'Ana Ruiz' }), 'Autumn kilometres · made by Ana Ruiz')
  const long = M.reportDetail({ ...reply, label: 'This is a very long reply that keeps on going well past the length a single line can carry' })
  ok(long.length < 90 && long.includes('…'), `a long reply is cut: ${long}`)
})

check('a snippet is cut on a word', () => {
  eq(M.snippet('short one'), 'short one')
  const s = M.snippet('one two three four five six seven eight nine ten eleven twelve thirteen', 30)
  ok(s.endsWith('…') && s.length <= 30 && !s.includes('  '), s)
})

check('what a failed send means', () => {
  eq(M.reportFailure(new Error('x'), { online: false }), 'offline')
  eq(M.reportFailure(Object.assign(new Error('x'), { code: 'not_configured', status: 503 })), 'unavailable')
  eq(M.reportFailure(Object.assign(new Error('x'), { status: 401 })), 'signed-out')
  eq(M.reportFailure(Object.assign(new Error('x'), { status: 500 })), 'error')
  eq(M.reportFailure(Object.assign(new Error('x'), { status: 429, code: 'rate_limited' })), 'rate-limited')
  eq(M.reportFailure(new TypeError('Failed to fetch')), 'error')
  for (const k of ['offline', 'unavailable', 'signed-out', 'rate-limited', 'error']) ok(M.FAILURE_WORDS[k], `words for ${k}`)
  ok(!/server/i.test(M.FAILURE_WORDS.unavailable), 'no jargon: server')
  ok(/kept/.test(M.FAILURE_WORDS['signed-out']), 'a lapsed sign-in keeps the draft')
})

check('an unsent report waits under one key per thing reported', () => {
  eq(M.reportDraftKey(account), `report-draft:account:${MIRA}`)
  eq(M.reportDraftKey(entry), `report-draft:entry:${ENTRY}`)
  ok(M.reportDraftKey(entry) !== M.reportDraftKey(reply), 'different things, different keys')
  eq(M.reportDraftKey(null), '')
  const kept = { by: MIRA, reason: 'spam', details: 'Links' }
  eq(M.reportDraftOf(JSON.stringify(kept), MIRA), kept)
  eq(M.reportDraftOf(JSON.stringify(kept), 'did:plc:someoneelse'), null)
  for (const raw of [null, '', '{', '[]', '4']) eq(M.reportDraftOf(raw, MIRA), null)
})

check('report copy: sentence case, no em dash, no exclamation mark', () => {
  const words = [
    ...[account, tracker, entry, reply, note, challenge].flatMap((t) => [M.reportTitle(t), M.reportDetail(t)]),
    ...Object.values(M.FAILURE_WORDS),
    M.blockWords({ following: true }),
    M.blockWords({ following: false }),
  ].filter(Boolean)
  for (const w of words) {
    ok(!w.includes('—'), `em dash in "${w}"`)
    ok(!w.includes('!'), `exclamation in "${w}"`)
    ok(/^[A-Z“@]/.test(w), `sentence case: "${w}"`)
  }
})

/* ------------------------------------------------------------- engagement */

check('a tracker without a mode is open to everyone, whatever the default', () => {
  eq(E.effectiveEngagement({ value: {} }), 'everyone')
  eq(E.effectiveEngagement({ value: {} }, 'followers'), 'everyone', 'the default never reaches a viewer')
  eq(E.effectiveEngagement({ value: { engagement: 'mutuals' } }), 'mutuals')
  eq(E.effectiveEngagement({ engagement: 'nobody' }), 'nobody', 'a feed item')
  eq(E.effectiveEngagement({ value: { engagement: 'nope' } }), 'everyone')
})

check('Save stamps a real mode, never "inherit"', () => {
  eq(E.engagementToSave('followers'), 'followers')
  eq(E.engagementToSave(''), 'everyone')
  eq(E.engagementToSave(undefined), 'everyone')
  eq(E.engagementToSave('whatever'), 'everyone')
})

check('the five modes, the account default marked', () => {
  const opts = E.engagementOptions('followers')
  eq(opts.map((o) => o.value), ['everyone', 'followers', 'following', 'mutuals', 'nobody'])
  eq(opts.map((o) => o.label), ['Everyone', 'Followers · your default', 'People you follow', 'Mutuals', 'No one'])
  eq(E.engagementOptions(undefined)[0].label, 'Everyone · your default')
  eq(E.engagementOptions('bogus').filter((o) => o.label.includes('your default')).length, 1)
})

check('engagement words say reply, never comment', () => {
  for (const o of E.ENGAGEMENT_OPTIONS) ok(!/comment/i.test(`${o.label} ${o.help}`), `${o.value}: ${o.help}`)
  ok(E.ENGAGEMENT_OPTIONS.find((o) => o.value === 'everyone').help.includes('reply'), 'everyone says reply')
})

check('no mode promises that likes and replies already given go', () => {
  const nobody = E.ENGAGEMENT_OPTIONS.find((o) => o.value === 'nobody').help
  ok(!/entirely/i.test(nobody) && /new/i.test(nobody), nobody)
})

check('the gate reads the mode the tracker carries', () => {
  const rel = { viewerFollowsOwner: false, ownerFollowsViewer: null }
  // A follower-only tracker the old "Your default" saved as undefined: now stamped, so it holds.
  ok(!E.canEngage({ ownerDid: MIRA, viewerDid: ME, mode: E.effectiveEngagement({ value: { engagement: E.engagementToSave('followers') } }), rel }), 'stamped followers holds')
  ok(E.canEngage({ ownerDid: MIRA, viewerDid: ME, mode: E.effectiveEngagement({ value: {} }), rel }), 'no mode is everyone')
  ok(E.canEngage({ ownerDid: MIRA, viewerDid: MIRA, mode: 'nobody' }), 'the owner always can')
})

check('with no viewer (signed out, a public page: P6.19) the gate is shut for every mode', () => {
  const every = { viewerFollowsOwner: true, ownerFollowsViewer: true }
  for (const mode of [...E.ENGAGEMENT_OPTIONS.map((o) => o.value), undefined, null, 'bogus']) {
    for (const viewerDid of [null, undefined, '']) {
      ok(!E.canEngage({ ownerDid: MIRA, viewerDid, mode }), `${mode}, viewer ${viewerDid}`)
      ok(!E.canEngage({ ownerDid: MIRA, viewerDid, mode, rel: every }), `${mode}, viewer ${viewerDid}, every edge`)
    }
    ok(!E.canEngage({ ownerDid: null, viewerDid: null, mode }), `${mode}, no owner either: never "the owner always can"`)
  }
})

/* ---------------------------------------------------------------- backend */

const V = (body, reporter = ME) => backend.validateReport(body, reporter)

check('the backend takes the five subject types, comment included', () => {
  eq(backend.SUBJECT_TYPES, ['account', 'tracker', 'entry', 'comment', 'challenge'])
  ok(V({ subjectType: 'comment', reason: 'harassment', subjectUri: COMMENT, subjectDid: MIRA, subjectCollection: 'app.ethogram.comment' }).row, 'a reply')
  ok(V({ subjectType: 'comment', reason: 'spam', subjectUri: SPACE_COMMENT, subjectDid: MIRA, subjectCollection: 'app.ethogram.comment' }).row, 'a note in a group')
  ok(V({ subjectType: 'challenge', reason: 'misleading', subjectUri: CHALLENGE }).row, 'a challenge, DID and collection taken from the URI')
  eq(V({ subjectType: 'challenge', reason: 'misleading', subjectUri: CHALLENGE }).row.subject_did, MIRA)
  eq(V({ subjectType: 'challenge', reason: 'misleading', subjectUri: CHALLENGE }).row.subject_collection, 'app.ethogram.challenge')
  eq(V({ subjectType: 'account', reason: 'spam', subjectDid: MIRA }).row.subject_uri, null)
})

check('the backend stays strict', () => {
  const bad = (body, why, reporter) => ok(V(body, reporter).error, `${why}: ${JSON.stringify(V(body, reporter))}`)
  bad({ subjectType: 'post', reason: 'spam', subjectUri: ENTRY }, 'unknown type')
  bad({ subjectType: 'entry', reason: 'rude', subjectUri: ENTRY }, 'unknown reason')
  bad({ subjectType: 'entry', reason: 'spam' }, 'content without a URI')
  bad({ subjectType: 'entry', reason: 'spam', subjectUri: 'https://example.com/x' }, 'not an at-uri')
  bad({ subjectType: 'entry', reason: 'spam', subjectUri: `at://${MIRA}/app.ethogram.entry` }, 'no rkey')
  bad({ subjectType: 'entry', reason: 'spam', subjectUri: `at://${MIRA}/app.ethogram.entry/a b` }, 'a space in the URI')
  bad({ subjectType: 'entry', reason: 'spam', subjectUri: ENTRY, subjectDid: 'did:plc:someoneelse' }, 'DID not the URI repo')
  bad({ subjectType: 'entry', reason: 'spam', subjectUri: ENTRY, subjectCollection: 'app.ethogram.comment' }, 'collection not the URI one')
  bad({ subjectType: 'entry', reason: 'spam', subjectUri: ENTRY, subjectDid: 'mira' }, 'not a DID')
  bad({ subjectType: 'entry', reason: 'spam', subjectUri: `at://${MIRA}/${'x'.repeat(600)}/1` }, 'too long')
  bad({ subjectType: 'entry', reason: 'spam', subjectUri: ENTRY, details: 'x'.repeat(1001) }, 'details over 1000')
  bad({ subjectType: 'entry', reason: 'spam', subjectUri: ENTRY, details: { nope: 1 } }, 'details not a string')
  bad({ subjectType: 'account', reason: 'spam' }, 'account without a DID')
  bad({ subjectType: 'account', reason: 'spam', subjectDid: MIRA, subjectUri: ENTRY }, 'account with a URI')
  bad({ subjectType: 'account', reason: 'spam', subjectDid: ME }, 'yourself')
  bad(null, 'no body')
  ok(V({ subjectType: 'entry', reason: 'spam', subjectUri: ENTRY, details: 'x'.repeat(1000) }).row, '1000 characters is fine')
  ok(V({ subjectType: 'entry', reason: 'spam', subjectUri: ENTRY, details: '   ' }).row.details === null, 'blank details are none')
})

check('the reporter is the session alone: a handle in the body is ignored', () => {
  const r = V({ subjectType: 'entry', reason: 'spam', subjectUri: ENTRY, reporterHandle: 'someone.else.bsky.social' }).row
  eq(r.reporter_did, ME)
  eq(r.reporter_handle, null)
})

/* ------------------------------------------------------- backend handler */

// Stand-ins for the session store and Supabase, put where the handler's lazy
// requires look, so the handler runs here without the backend's packages.
const SUPA_PATH = require.resolve('../backend/lib/supabase.js')
const STORE_PATH = require.resolve('../backend/lib/oauth-storage.js')
const world = { client: true, session: ME, dupe: [], count: 0, error: null, inserted: [], validated: 0 }
function fakeQuery(table) {
  const q = { table, kind: 'select', filters: [], head: false }
  const api = {
    select(_c, opts) {
      if (opts?.head) q.head = true
      return api
    },
    insert(row) {
      q.kind = 'insert'
      q.row = row
      return api
    },
    eq: (k, v) => (q.filters.push(['eq', k, v]), api),
    gte: (k, v) => (q.filters.push(['gte', k, v]), api),
    is: (k, v) => (q.filters.push(['is', k, v]), api),
    limit: () => api,
    single: () => api,
    then(resolve, reject) {
      let out
      if (world.error) out = { data: null, error: world.error, count: null }
      else if (q.kind === 'insert') {
        world.inserted.push(q.row)
        out = { data: { id: 42 }, error: null }
      } else if (q.head) out = { data: null, error: null, count: world.count }
      else out = { data: world.dupe, error: null }
      return Promise.resolve(out).then(resolve, reject)
    },
  }
  return api
}
require.cache[SUPA_PATH] = { id: SUPA_PATH, filename: SUPA_PATH, loaded: true, exports: { getSupabaseClient: () => (world.client ? { from: fakeQuery } : null) } }
require.cache[STORE_PATH] = {
  id: STORE_PATH,
  filename: STORE_PATH,
  loaded: true,
  exports: {
    frontendSessionStore: {
      validateWithDetails: async () => {
        world.validated++
        return world.client ? { userDid: world.session, error: null } : { userDid: null, error: 'SUPABASE_UNAVAILABLE' }
      },
    },
  },
}
async function call(body, patch = {}) {
  Object.assign(world, { client: true, session: ME, dupe: [], count: 0, error: null, inserted: [], validated: 0 }, patch)
  const res = {
    statusCode: 200,
    body: null,
    headers: {},
    setHeader(k, v) {
      this.headers[k] = v
    },
    status(c) {
      this.statusCode = c
      return this
    },
    json(b) {
      this.body = b
      return this
    },
    end() {
      return this
    },
  }
  await backend({ method: 'POST', headers: { authorization: 'Bearer t0ken' }, body }, res)
  return res
}
const GOOD = { subjectType: 'entry', reason: 'spam', subjectUri: ENTRY, subjectDid: MIRA, subjectCollection: 'app.ethogram.entry' }
const handlerChecks = []
const acheck = (name, fn) => handlerChecks.push([name, fn])

acheck('no Supabase: 503 not_configured, before the session is checked', async () => {
  const r = await call(GOOD, { client: false })
  eq(r.statusCode, 503)
  eq(r.body.code, 'not_configured')
  eq(world.validated, 0, 'the session is never looked up')
})
acheck('no report table (sql/021 not applied): 503 not_configured', async () => {
  for (const code of ['42P01', 'PGRST205']) {
    const r = await call(GOOD, { error: { code, message: 'relation does not exist' } })
    eq(r.statusCode, 503, code)
    eq(r.body.code, 'not_configured', code)
  }
  ok(backend.missingTable({ code: '42P01' }) && !backend.missingTable({ code: '23505' }), 'only a missing table')
})
acheck('a report is stored with the session as the reporter', async () => {
  const r = await call({ ...GOOD, reporterHandle: 'liar.bsky.social' })
  eq(r.statusCode, 200)
  eq(r.body.report.id, 42)
  eq(world.inserted.length, 1)
  eq(world.inserted[0].reporter_did, ME)
  eq(world.inserted[0].reporter_handle, null)
})
acheck('the same open report again answers with it, storing nothing', async () => {
  const r = await call(GOOD, { dupe: [{ id: 7 }] })
  eq(r.statusCode, 200)
  eq(r.body.duplicate, true)
  eq(r.body.report.id, 7)
  eq(world.inserted.length, 0)
})
acheck('one account is capped per hour: 429 rate_limited', async () => {
  const r = await call(GOOD, { count: backend.RATE_MAX })
  eq(r.statusCode, 429)
  eq(r.body.code, 'rate_limited')
  eq(world.inserted.length, 0)
  const under = await call(GOOD, { count: backend.RATE_MAX - 1 })
  eq(under.statusCode, 200)
})
acheck('a bad body is still a 400, a missing token a 401', async () => {
  eq((await call({ subjectType: 'entry', reason: 'rude', subjectUri: ENTRY })).statusCode, 400)
  const res = { statusCode: 0, body: null, setHeader() {}, status(c) { this.statusCode = c; return this }, json(b) { this.body = b; return this } }
  Object.assign(world, { client: true })
  await backend({ method: 'POST', headers: {}, body: GOOD }, res)
  eq(res.statusCode, 401)
})
for (const [name, fn] of handlerChecks) {
  try {
    await fn()
    passed++
    console.log(`ok    ${name}`)
  } catch (e) {
    failed++
    console.log(`FAIL  ${name}\n      ${e.message}`)
  }
}

/* ----------------------------------------------------------------- parity */

check('the reasons and the types match across frontend, backend and the sheet', () => {
  const svc = readFileSync(join(ROOT, 'src/services/reportService.js'), 'utf8')
  const reasons = [...svc.matchAll(/\{ value: '([a-z]+)', label: /g)].map((m) => m[1])
  eq(reasons, backend.REASONS, 'REPORT_REASONS values')
  eq(M.REPORT_TYPES, backend.SUBJECT_TYPES, 'subject types')
  ok(/REPORT_DETAILS_MAX = 1000/.test(svc), 'the note limit is 1000')
  const sql = readFileSync(join(ROOT, 'sql/021_moderation.sql'), 'utf8')
  const table = sql.slice(sql.indexOf('CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_reports'), sql.indexOf(');', sql.indexOf('CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_reports')))
  ok(table && !/CHECK\s*\(/i.test(table), 'no CHECK on the report table, so the comment type needs no migration')
})

// The preview harness's --report answers (scripts/preview/flags.mjs) are the
// backend's, read the way services/reportService.js#submitReport reads them,
// so each mode shoots the sheet state it names.
const flags = await import('./preview/flags.mjs')
check('the harness --report modes give the sheet the states they name', () => {
  const failureOf = (mode) => {
    const res = flags.bffExtra('/moderation/report', { http: 'POST', report: mode, state: { blobs: 0 } })
    if (!res) return null
    const data = JSON.parse(res.body || '{}')
    return M.reportFailure({ status: res.status, code: data.code }, { online: true })
  }
  eq(flags.REPORT_MODES, ['sent', 'not-set-up', 'signed-out', 'rate-limited', 'error', 'hold'], 'modes')
  eq(
    flags.REPORT_MODES.map((m) => [m, failureOf(m)]),
    [
      ['sent', null],
      ['not-set-up', 'unavailable'],
      ['signed-out', 'signed-out'],
      ['rate-limited', 'rate-limited'],
      ['error', 'error'],
      ['hold', null],
    ],
  )
  eq(flags.bffExtra('/moderation/report', { http: 'POST', report: null, state: { blobs: 0 } }), null, 'no flag: shoot.mjs stores it')
  ok(flags.flagSuffix({ report: 'signed-out' }) === '-report-signed-out' && flags.flagSuffix({ report: 'sent' }) === '', 'file names carry the mode, the default none')
})

/* ------------------------------------------------ the moderator's side (D-66) */

const MD = await import('../src/utils/moderator.js')
// The sheet's reasons, read off the service's source (it needs the build's env to import).
const REPORT_REASONS = [...readFileSync(join(ROOT, 'src/services/reportService.js'), 'utf8').matchAll(/\{ value: '([a-z]+)', label: '([^']+)'/g)].map((m) => ({ value: m[1], label: m[2] }))
const PM = await import('./preview/moderation.mjs')

const MOD = 'did:plc:moderator'
const THEM = 'did:plc:them'
const T_ENTRY = `at://${THEM}/app.ethogram.entry/3kentry`
const T_TRACKER = `at://${THEM}/app.ethogram.number/3ktracker`
const person = { did: THEM, handle: 'them.example.com', name: 'Ben Okafor' }
const act = (id, action, over = {}) => ({ id, action, type: action === 'hide' ? 'entry' : 'account', did: THEM, uri: action === 'hide' ? T_ENTRY : null, collection: null, by: MOD, note: null, reports: {}, at: '2026-12-30T10:00:00Z', liftedAt: null, liftedBy: null, ...over })

check('moderator: who may act on what', () => {
  const can = (target, viewer = MOD, moderator = true) => MD.canModerateTarget(target, viewer, moderator)
  ok(can({ type: 'account', did: THEM }), 'an account')
  ok(can({ type: 'entry', did: THEM, uri: T_ENTRY }) && can({ type: 'tracker', did: THEM, uri: T_TRACKER }), 'a record at its owner’s public address')
  ok(!can({ type: 'account', did: THEM }, MOD, false) && !can({ type: 'account', did: THEM }, MOD, 'yes') && !can({ type: 'account', did: THEM }, null), 'only a moderator, signed in')
  ok(!can({ type: 'account', did: MOD }) && !can({ type: 'entry', did: MOD, uri: `at://${MOD}/app.ethogram.entry/3k` }), 'never their own')
  ok(!can({ type: 'entry', did: THEM, uri: `at://did:plc:other/app.ethogram.entry/3k` }), 'never a record that isn’t its owner’s')
  ok(!can({ type: 'entry', did: THEM, uri: `at:space/${THEM}/app.ethogram.group/3k/${THEM}/app.ethogram.entry/3k` }), 'never anything in a space: the index holds none of it')
  ok(!can({ type: 'folder', did: THEM, uri: `at://${THEM}/app.ethogram.folder/3k` }) && !can({ type: 'entry', did: THEM }), 'only the four kinds of record, by an address')
  eq(MD.moderationSubject({ type: 'entry', did: THEM, uri: T_ENTRY, handle: 'x', label: 'Run' }), { type: 'entry', did: THEM, uri: T_ENTRY }, 'a record is sent as its type, owner and address')
  eq(MD.moderationSubject({ type: 'account', did: THEM, uri: T_ENTRY }), { type: 'account', did: THEM }, 'an account as its DID alone')
  eq(MD.moderationSubject({}), null)
})

check('moderator: a menu’s items, by what stands', () => {
  const none = MD.standingIndex([])
  const keys = (list) => list.map((c) => [c.key, c.label, c.action || null, c.confirm === true, c.lift ?? null])
  const entry = { type: 'entry', ...person, uri: T_ENTRY }
  eq(keys(MD.moderatorChoices(entry, none)), [
    ['hide', 'Hide for everyone', 'hide', false, null],
    ['limit', 'Keep Ben Okafor off feeds', 'limit', true, null],
  ], 'a record: hide it, or keep its owner off feeds (which asks first)')
  eq(keys(MD.moderatorChoices(entry, none, { account: false, label: 'Run 8.4 km' })), [['hide', 'Hide Run 8.4 km for everyone', 'hide', false, null]], 'named where a menu holds several')
  const hidden = MD.standingIndex([act(7, 'hide')])
  eq(keys(MD.moderatorChoices(entry, hidden, { account: false })), [['show', 'Show again', null, false, 7]], 'hidden: show it again, by the action’s id')
  eq(keys(MD.moderatorChoices(entry, hidden, { account: false, label: 'Run' })), [['show', 'Show Run again', null, false, 7]])
  const account = { type: 'account', ...person }
  eq(keys(MD.moderatorChoices(account, none)), [
    ['limit', 'Keep off feeds', 'limit', true, null],
    ['stop', 'Stop showing this account', 'stop', true, null],
  ], 'an account on its own page')
  eq(keys(MD.moderatorChoices(account, none, { named: true })).map((k) => k[1]), ['Keep Ben Okafor off feeds', 'Stop showing Ben Okafor'], 'named on a menu that isn’t their page')
  const limited = MD.standingIndex([act(8, 'limit')])
  eq(keys(MD.moderatorChoices(account, limited)), [
    ['unlimit', 'Put back in feeds', null, false, 8],
    ['stop', 'Stop showing this account', 'stop', true, null],
  ], 'kept off feeds: put back, or go further')
  eq(keys(MD.moderatorChoices(entry, limited)).map((k) => k[0]), ['hide'], 'a record of an account with a standing level offers only the hide')
  const stopped = MD.standingIndex([act(9, 'stop')])
  eq(keys(MD.moderatorChoices(account, stopped, { named: true })), [['unstop', 'Show Ben Okafor again', null, false, 9]], 'stopped: only the undo')
  eq(keys(MD.moderatorChoices({ type: 'account', did: THEM }, none, { named: true })).map((k) => k[1]), ['Keep this account off feeds', 'Stop showing this account'], 'nobody to name: "this account"')
})

check('moderator: what stands is looked up live, a lifted action isn’t', () => {
  const index = MD.standingIndex([act(1, 'hide'), act(2, 'stop'), act(3, 'limit', { did: 'did:plc:other' }), act(4, 'hide', { uri: T_TRACKER, liftedAt: '2026-12-31T00:00:00Z' }), act(5, 'dismiss'), null])
  eq([[...index.hidden.keys()], [...index.accounts.keys()]], [[T_ENTRY], [THEM, 'did:plc:other']])
  eq([MD.targetState(index, { did: THEM, uri: T_ENTRY }).hidden.id, MD.targetState(index, { did: THEM, uri: T_ENTRY }).level.action, MD.targetState(index, { did: 'did:plc:x', uri: T_TRACKER })], [1, 'stop', { hidden: null, level: null }])
  eq(MD.targetState(null, { did: THEM }), { hidden: null, level: null }, 'no index: nothing stands')
  eq(['hide', 'limit', 'stop', 'dismiss', act(1, 'stop')].map((a) => MD.standingWords(a)), ['Hidden for everyone', 'Kept off feeds', 'Not shown to anyone', '', 'Not shown to anyone'])
})

check('moderator: a list leaves what was taken down as it is done', () => {
  const items = [
    { uri: T_ENTRY, trackerUri: T_TRACKER, actorDid: THEM },
    { uri: 'at://did:plc:a/app.ethogram.entry/1', trackerUri: 'at://did:plc:a/app.ethogram.number/1', actorDid: 'did:plc:a' },
    { uri: 'at://did:plc:b/app.ethogram.entry/1', trackerUri: 'at://did:plc:b/app.ethogram.number/1', actorDid: 'did:plc:b' },
    { uri: `at://${MOD}/app.ethogram.entry/1`, trackerUri: `at://${MOD}/app.ethogram.number/1`, actorDid: MOD },
  ]
  const dids = (list) => list.map((i) => i.actorDid)
  ok(MD.itemsShown(items, MD.standingIndex([])) === items && MD.itemsShown(items, null) === items, 'nothing stands: the same list, by reference')
  eq(dids(MD.itemsShown(items, MD.standingIndex([act(1, 'hide')]))), ['did:plc:a', 'did:plc:b', MOD], 'a hidden check-in')
  eq(dids(MD.itemsShown(items, MD.standingIndex([act(1, 'hide', { uri: T_TRACKER })]))), ['did:plc:a', 'did:plc:b', MOD], 'a hidden tracker takes its check-ins')
  const levels = MD.standingIndex([act(2, 'limit', { did: 'did:plc:a' }), act(3, 'stop', { did: 'did:plc:b' }), act(4, 'stop', { did: MOD })])
  eq(dids(MD.itemsShown(items, levels, { viewerDid: MOD })), [THEM, MOD], 'a feed: without the accounts kept off it or stopped; your own stay')
  eq(dids(MD.itemsShown(items, levels, { feed: false, viewerDid: MOD })), [THEM, 'did:plc:a', MOD], 'a profile’s tab keeps an account that is only kept off feeds')
  const rows = [{ uri: T_TRACKER, did: THEM }, { uri: 'at://did:plc:a/app.ethogram.number/1', did: 'did:plc:a' }, { uri: 'at://did:plc:b/app.ethogram.number/1', did: 'did:plc:b' }]
  eq(MD.trackersShown(rows, levels).map((r) => r.did), [THEM], 'Discover')
  eq(MD.trackersShown(rows, levels, { feed: false }).map((r) => r.did), [THEM, 'did:plc:a'], 'a profile’s tiles')
  eq(MD.trackersShown(rows, MD.standingIndex([act(1, 'hide', { uri: T_TRACKER })])).map((r) => r.did), ['did:plc:a', 'did:plc:b'], 'a hidden tracker')
  ok(MD.trackersShown(rows, MD.standingIndex([])) === rows, 'nothing stands: the same rows')
})

check('moderator: the confirm says what it does, what it leaves, and that they aren’t told', () => {
  for (const action of ['limit', 'stop']) {
    const w = MD.confirmWords(action, person)
    ok(w.title.endsWith('?') && w.title.includes('Ben Okafor'), `${action}: the title asks, naming them`)
    ok(w.description.endsWith('They aren’t told.'), `${action}: ends "They aren’t told."`)
    ok(w.confirm && !w.confirm.includes('?'), `${action}: the button says what it does`)
  }
  eq(MD.confirmWords('stop', person), {
    title: 'Stop showing Ben Okafor?',
    description: 'Nothing of theirs is shown to anyone else here, and their pages say they aren’t available. They can still use the app. They aren’t told.',
    confirm: 'Stop showing',
  })
  eq(MD.confirmWords('limit', { did: THEM }), {
    title: 'Keep this account off feeds?',
    description: 'Their check-ins, trackers and challenges leave All, Following, Discover, Starting soon and the leaderboard. Their profile and links to it still open. They aren’t told.',
    confirm: 'Keep off feeds',
  })
  eq(['hide', 'show', 'limit', 'unlimit', 'stop', 'unstop', 'dismiss', 'nope'].map((k) => MD.doneWords(k, person)), [
    'Hidden for everyone.', 'Showing again.', 'Ben Okafor is kept off feeds.', 'Ben Okafor is back in feeds.', 'Ben Okafor is no longer shown.', 'Ben Okafor is shown again.', 'Dismissed.', 'Done.',
  ])
  eq(MD.doneWords('stop', { did: THEM }), 'This account is no longer shown.', 'nobody to name starts the sentence')
  eq(MD.UNDO_OF, { hide: 'show', limit: 'unlimit', stop: 'unstop', dismiss: 'reopen' })
})

check('moderator: why an action didn’t go through', () => {
  const f = (err, online = true) => MD.moderationFailure(err, { online })
  eq([f({ code: 'not_configured', status: 503 }), f({ code: 'protected', status: 400 }), f({ code: 'not_moderator', status: 403 }), f({ status: 403 }), f({ status: 401 }), f({ code: 'not_found', status: 404 }), f({ status: 500 }), f(null), f({ status: 500 }, false)], [
    'Moderation isn’t set up on this server yet.',
    'A moderator can’t be moderated here.',
    'This account isn’t a moderator.',
    'This account isn’t a moderator.',
    'Sign in again to do that.',
    'That was already undone.',
    'That didn’t go through. Try again.',
    'That didn’t go through. Try again.',
    'You’re offline. Try again when you’re back online.',
  ])
})

check('moderator: the queue groups reports by what they are about', () => {
  const r = (id, over) => ({ id, type: 'entry', did: THEM, uri: T_ENTRY, collection: 'app.ethogram.entry', reason: 'spam', details: null, reporter: 'did:plc:r1', reporterHandle: 'r1.example.com', at: '2026-12-30T10:00:00Z', ...over })
  const groups = MD.reportGroups([
    r(1),
    r(2, { reason: 'harassment', at: '2026-12-30T12:00:00Z', details: ' Again. ' }),
    r(3, { reason: 'spam', at: '2026-12-30T11:00:00Z' }),
    r(4, { type: 'account', uri: null, collection: null, reason: 'misleading', at: '2026-12-31T09:00:00Z' }),
    r(5, { type: 'account', did: null, uri: null }),
    null,
  ])
  eq(groups.map((g) => [g.key, g.count, g.latest]), [[`account:${THEM}`, 1, '2026-12-31T09:00:00Z'], [T_ENTRY, 3, '2026-12-30T12:00:00Z']], 'an account by its DID, a record by its address, the newest group first; one about nobody is left out')
  eq(groups[1].reports.map((x) => x.id), [2, 3, 1], 'a group’s reports newest first')
  eq(groups[1].reasons, [{ reason: 'spam', count: 2 }, { reason: 'harassment', count: 1 }], 'its reasons, the most given first')
  eq([MD.reasonsLine(groups[1]), MD.reasonsLine(groups[0]), MD.reasonsLine(null)], ['Spam, Harassment', 'Misleading', ''])
  eq(groups[1].subject, { type: 'entry', did: THEM, uri: T_ENTRY, collection: 'app.ethogram.entry' })
  eq(groups[0].subject, { type: 'account', did: THEM })
  eq(MD.groupRow(groups[1], { person, excerpt: { title: 'Run', text: 'Deal of the week' } }), { title: 'Check-in by Ben Okafor', subtitle: 'Run: Deal of the week · Spam, Harassment', value: '3 reports' })
  eq(MD.groupRow(groups[0], { person }), { title: 'Ben Okafor', subtitle: 'Misleading', value: '1 report' })
  eq(['entry', 'comment', 'tracker', 'challenge', 'folder'].map((type) => MD.subjectTitle({ type, did: THEM, uri: T_ENTRY }, person)), ['Check-in by Ben Okafor', 'Reply by Ben Okafor', 'Tracker by Ben Okafor', 'Challenge by Ben Okafor', 'Record by Ben Okafor'])
  eq(MD.subjectTitle({ type: 'account', did: THEM }, { did: THEM }), 'An account', 'nobody to name')
  eq(MD.reportLine(groups[1].reports[0], { did: 'did:plc:r1', name: 'Ana Ruiz' }, '30 Dec'), { title: 'Harassment · 30 Dec', subtitle: 'From Ana Ruiz: Again.' })
  eq(MD.reportLine(r(9, { reason: 'made-up' }), { did: 'did:plc:r1' }), { title: 'Something else', subtitle: 'From an account' }, 'a reason this build doesn’t know, a reporter with no name')
  eq([MD.excerptLine({ title: 'Run', text: '' }), MD.excerptLine({ title: '', text: 'well run' }), MD.excerptLine(null)], ['Run', 'well run', ''])
  eq([MD.reportsCount(1), MD.reportsCount(2), MD.reportsCount(0)], ['1 report', '2 reports', '0 reports'])
})

check('moderator: what stands, as the Hidden view lists it', () => {
  const lists = MD.standingLists([
    act(1, 'hide', { at: '2026-12-29T10:00:00Z' }),
    act(2, 'stop', { at: '2026-12-30T10:00:00Z' }),
    act(3, 'limit', { did: 'did:plc:other', at: '2026-12-31T10:00:00Z' }),
    act(4, 'hide', { uri: T_TRACKER, at: '2026-12-31T11:00:00Z' }),
    act(5, 'hide', { uri: `${T_TRACKER}x`, liftedAt: '2026-12-31T12:00:00Z' }),
    act(6, 'dismiss'),
  ])
  eq([lists.accounts.map((a) => a.id), lists.records.map((a) => a.id)], [[3, 2], [4, 1]], 'accounts, then records, each newest first; lifted and dismissed left out')
  eq(['hide', 'limit', 'stop'].map((a) => MD.liftWords(act(1, a))), ['Show again', 'Put back', 'Show again'])
})

check('moderator: parity with the report sheet, the backend and the copy rules', () => {
  eq(Object.entries(MD.REASON_WORDS), REPORT_REASONS.map((r) => [r.value, r.label]), 'the reasons a report can give, in the sheet’s own words')
  const review = require('../backend/api/moderation/review.js')
  eq([MD.MOD_ACTIONS, MD.MOD_RECORD_TYPES], [review.ACTIONS, review.RECORD_TYPES], 'the actions and record types the backend takes')
  // What the app sends is what the backend accepts.
  const sent = (target, action) => review.validateAct({ action, subject: MD.moderationSubject(target) }, { moderators: new Set([MOD]) })
  eq(sent({ type: 'entry', did: THEM, uri: T_ENTRY }, 'hide').args, { action: 'hide', type: 'entry', did: THEM, uri: T_ENTRY, collection: 'app.ethogram.entry', note: null })
  eq(sent({ type: 'entry', did: THEM, uri: T_ENTRY }, 'limit').args, { action: 'limit', type: 'account', did: THEM, uri: null, collection: null, note: null }, 'a level is always about the account')
  eq(sent({ type: 'account', did: MOD }, 'stop').code, 'protected', 'a moderator can’t be acted on')
  // Every word a moderator reads: sentence case, no em dash, no exclamation mark, no "atproto".
  const words = [
    ...Object.values(MD.MOD_WORDS), MD.MOD_ROW, MD.MOD_NOTE, ...MD.MOD_VIEWS.map((v) => v.label), ...Object.values(MD.REASON_WORDS),
    ...['limit', 'stop'].flatMap((a) => Object.values(MD.confirmWords(a, person))),
    ...['hide', 'show', 'limit', 'unlimit', 'stop', 'unstop', 'dismiss'].map((k) => MD.doneWords(k, person)),
    ...['hide', 'limit', 'stop'].map((a) => MD.standingWords(a)),
    ...[{ code: 'not_configured' }, { code: 'protected' }, { status: 403 }, { status: 401 }, { code: 'not_found' }, {}].map((e) => MD.moderationFailure(e)),
    ...Object.values(MD.MOD_EMPTY).flatMap((e) => Object.values(e)),
  ]
  for (const w of words) {
    ok(typeof w === 'string' && w.length > 0, 'a word')
    ok(!/[—!]/.test(w), `no em dash or exclamation mark: ${w}`)
    ok(!/atproto|AT Protocol/i.test(w), `the Atmosphere, never the protocol: ${w}`)
    ok(/^[A-Z0-9]/.test(w) && !/ [A-Z][a-z]+ [A-Z][a-z]+ [A-Z][a-z]+/.test(w.replace('Ben Okafor', 'x')), `sentence case: ${w}`)
  }
  ok(/Nobody is told/.test(MD.MOD_NOTE), 'the page says nobody is told')
})

check('moderator: the harness’s fakes keep sql/038’s rules', () => {
  const sql = readFileSync(join(ROOT, 'sql/038_moderation_actions.sql'), 'utf8')
  // Section 4's table, as the SQL has it.
  const rules = {}
  for (const m of sql.matchAll(/\('(trackerapp_\w+)',\s+ARRAY\[([^\]]*)\](?:::TEXT\[\])?,\s+ARRAY\[([^\]]*)\](?:::TEXT\[\])?\)/g)) {
    const list = (x) => [...x.matchAll(/'(\w+)'/g)].map((y) => y[1])
    rules[m[1]] = { accounts: list(m[2]), records: list(m[3]) }
  }
  eq(rules, PM.MODERATED_COLUMNS, 'which column of which table a stopped account or a hidden record reaches')
  eq(Object.keys(rules).length, 16, 'sixteen tables')
  for (const closed of PM.MODERATED_CLOSED) ok(new RegExp(`REVOKE ALL ON trackerapp\\.${closed} FROM PUBLIC, anon, authenticated;`).test(sql), `${closed} is closed to the app’s key`)
  ok(/ALTER VIEW trackerapp\.trackerapp_referrals SET \(security_invoker = true\)/.test(sql) && PM.MODERATED_VIEWS.trackerapp_referrals, 'the referral counts read through the table’s rule')
  for (const view of ['trackerapp_feed_entries', 'trackerapp_profile_entries', 'trackerapp_tracker_discovery', 'trackerapp_profile_trackers', 'trackerapp_xp_leaderboard', 'trackerapp_challenge_discovery']) {
    ok(new RegExp(`VIEW trackerapp\\.${view}\\s+WITH \\(security_invoker = true\\)`).test(sql), `${view} runs as its caller`)
    ok(PM.MODERATED_VIEWS[view], `${view} is in the fake`)
  }
  // The feeds' three views leave out the accounts kept off them; the pages' two don't.
  // A view's statement, whether it opens "VIEW x\n  WITH (…) AS" or "VIEW x AS".
  const body = (view) => {
    const at = sql.search(new RegExp(`CREATE (?:OR REPLACE )?VIEW trackerapp\\.${view}\\b`))
    return at < 0 ? '' : sql.slice(at).split(';')[0]
  }
  for (const view of ['trackerapp_feed_entries', 'trackerapp_tracker_discovery', 'trackerapp_challenge_discovery', 'trackerapp_xp_leaderboard']) ok(/moderation_limited\(\)/.test(body(view)) && PM.MODERATED_VIEWS[view].limited === 'did', `${view}: less the accounts kept off feeds`)
  for (const view of ['trackerapp_profile_entries', 'trackerapp_profile_trackers']) ok(!/moderation_limited\(\)/.test(body(view)) && !PM.MODERATED_VIEWS[view].limited, `${view}: keeps them`)
  ok(/moderation_stopped\(\)/.test(body('trackerapp_challenge_standings')) && /moderation_hidden\(\)/.test(body('trackerapp_challenge_standings')), 'the board’s view filters both itself')
  ok(!/security_invoker/.test(body('trackerapp_challenge_standings')) && PM.MODERATED_VIEWS.trackerapp_challenge_standings, 'and is the one that runs as its owner: its caller can’t read the board')
  ok(/split_part\(b\.challenge_uri, '\/', 3\)/.test(body('trackerapp_challenge_standings')) && /p\.tracker_uri = ANY/.test(body('trackerapp_challenge_standings')), 'less a stopped account’s challenge and a place counted with a hidden tracker')

  // The fake's actions, as the SQL's functions behave (backend/scripts/check-moderation-sql.mjs runs the real ones).
  const social = { directory: new Map(), repos: {}, challenges: [] }
  const mod = PM.buildModeration(social, { moderator: true, me: { did: MOD, handle: 'mod.example.com' }, now: new Date('2026-12-31T12:00:00Z') })
  mod.state.reports.push(
    { id: 1, status: 'open', action_id: null, subject_type: 'entry', subject_did: THEM, subject_uri: T_ENTRY, subject_collection: 'app.ethogram.entry', reason: 'spam', details: null, reporter_did: 'did:plc:r1', reporter_handle: 'r1.example.com', created_at: '2026-12-31T10:00:00Z' },
    { id: 2, status: 'open', action_id: null, subject_type: 'account', subject_did: THEM, subject_uri: null, subject_collection: null, reason: 'harassment', details: null, reporter_did: 'did:plc:r2', reporter_handle: null, created_at: '2026-12-31T11:00:00Z' },
  )
  const post = (body) => mod.review('POST', JSON.stringify(body))
  const get = () => mod.review('GET').body
  eq(get().reports.map((r) => r.id), [2, 1], 'the queue, newest first')
  const hide = post({ action: 'hide', subject: { type: 'entry', did: THEM, uri: T_ENTRY } })
  eq([hide.status, hide.body.already, hide.body.action.action, hide.body.action.reports], [200, false, 'hide', { spam: 1 }], 'a hide closes the reports about that record')
  eq(post({ action: 'hide', subject: { type: 'entry', did: THEM, uri: T_ENTRY } }).body.already, true, 'twice is once')
  eq(get().reports.map((r) => r.id), [2], 'the account’s report still waits')
  const limit = post({ action: 'limit', subject: { type: 'account', did: THEM } })
  eq([limit.body.action.type, limit.body.action.uri, limit.body.action.reports], ['account', null, { harassment: 1 }], 'a limit is about the account and closes the account’s reports')
  const stop = post({ action: 'stop', subject: { type: 'account', did: THEM } })
  eq(get().standing.map((a) => a.action).sort(), ['hide', 'stop'], 'a stop replaces the limit: one level per account')
  const lower = post({ action: 'limit', subject: { type: 'account', did: THEM } })
  eq([lower.body.already, lower.body.action.action, lower.body.action.id, get().standing.map((a) => a.action).sort()], [true, 'stop', stop.body.action.id, ['hide', 'stop']], 'a limit never lowers a stop: it answers the stop, done already')
  eq([[...mod.lists().stopped], [...mod.lists().limited], [...mod.lists().hidden]], [[THEM], [THEM], [T_ENTRY]], 'stopped is kept off feeds too')
  eq(mod.probe({ p_dids: [THEM, 'did:plc:x'], p_uris: [T_ENTRY, T_TRACKER] }), { dids: [THEM], uris: [T_ENTRY] }, 'the probe answers only what was asked and is down')
  eq(mod.probe({ p_dids: `{"${THEM}"}`, p_uris: '{}' }), { dids: [THEM], uris: [] }, 'asked in an address too, as a link preview does')
  const lifted = post({ action: 'lift', id: stop.body.action.id, reopen: true })
  eq([lifted.status, !!lifted.body.action.liftedAt, [...mod.lists().limited]], [200, true, []], 'lifting the stop doesn’t bring the limit back')
  eq(post({ action: 'lift', id: hide.body.action.id, reopen: true }).status, 200)
  eq(get().reports.map((r) => r.id), [1], 'an undo reopens the reports its action closed')
  eq([post({ action: 'lift', id: 999 }).status, post({ action: 'lift', id: 999 }).body.code], [404, 'not_found'])
  eq([post({ action: 'stop', subject: { type: 'account', did: MOD } }).body.code, post({ action: 'ban', subject: { type: 'account', did: THEM } }).body.code], ['protected', 'invalid'])
  // Another app's record: the fake refuses a hide as the endpoint does, and takes a dismiss.
  const onBoard = { type: 'comment', did: THEM, uri: `at://${THEM}/app.userinput.discussion/3kfeedback` }
  eq([post({ action: 'hide', subject: onBoard }).status, post({ action: 'hide', subject: onBoard }).body.code, get().standing.length], [400, 'not_indexed', 0], 'feedback can’t be hidden in the index')
  ok(/isAppCollection\(m\[2\]\)[^\n]*'not_indexed'/.test(readFileSync(join(ROOT, 'backend/api/moderation/review.js'), 'utf8')), 'as the endpoint refuses it')
  const dismissed = post({ action: 'dismiss', subject: { type: 'entry', did: THEM, uri: T_ENTRY } })
  eq([dismissed.body.action.action, get().reports.length, get().standing.length], ['dismiss', 0, 0], 'a dismiss closes the reports and hides nothing')
  const anyone = PM.buildModeration(social, { moderator: false, me: { did: 'did:plc:anyone', handle: 'a.example.com' } })
  eq([anyone.review('GET').status, anyone.review('GET').body.code, anyone.review('POST', '{}').status], [403, 'not_moderator', 403], 'anyone else gets 403 and nothing more')

  // The fake index's rows, with something taken down.
  const lists = { stopped: new Set(['did:plc:s']), limited: new Set(['did:plc:s', 'did:plc:l']), hidden: new Set([T_TRACKER]) }
  const entries = [
    { uri: T_ENTRY, did: THEM, tracker_uri: T_TRACKER },
    { uri: 'at://did:plc:s/app.ethogram.entry/1', did: 'did:plc:s', tracker_uri: 'at://did:plc:s/app.ethogram.number/1' },
    { uri: 'at://did:plc:l/app.ethogram.entry/1', did: 'did:plc:l', tracker_uri: 'at://did:plc:l/app.ethogram.number/1' },
    { uri: 'at://did:plc:k/app.ethogram.entry/1', did: 'did:plc:k', tracker_uri: null },
  ]
  const dids = (name, rows) => PM.moderatedRows(name, rows, lists).map((r) => r.did || r.participant_did)
  eq(dids('trackerapp_entry_records', entries), ['did:plc:l', 'did:plc:k'], 'the table: less a stopped account and a hidden tracker’s entries')
  eq(dids('trackerapp_profile_entries', entries), ['did:plc:l', 'did:plc:k'], 'a profile’s view: the same')
  eq(dids('trackerapp_feed_entries', entries), ['did:plc:k'], 'the feeds’ view: less the account kept off them too')
  eq(PM.moderatedRows('trackerapp_follow_records', [{ did: 'did:plc:a', subject_did: 'did:plc:s' }, { did: 'did:plc:s', subject_did: 'did:plc:a' }, { did: 'did:plc:a', subject_did: 'did:plc:l' }], lists).length, 1, 'a stopped account follows nobody and is followed by nobody')
  eq(dids('trackerapp_challenge_standings', [{ participant_did: 'did:plc:s', challenge_uri: 'x' }, { participant_did: 'did:plc:l', challenge_uri: 'x' }, { participant_did: 'did:plc:k', challenge_uri: T_TRACKER }]), ['did:plc:l'], 'a board: less a stopped participant and a hidden challenge’s rows; kept off feeds still counts')
  const theirs = 'at://did:plc:s/app.ethogram.challenge/1'
  eq(dids('trackerapp_challenge_standings', [{ participant_did: 'did:plc:k', challenge_uri: theirs }, { participant_did: 'did:plc:k', challenge_uri: 'x' }]), ['did:plc:k'], 'and less everyone’s place in a stopped account’s challenge')
  eq(
    PM.moderatedRows('trackerapp_challenge_standings', [{ participant_did: THEM, challenge_uri: 'x' }, { participant_did: 'did:plc:k', challenge_uri: 'x' }], lists, { participants: [{ did: THEM, challenge_uri: 'x', tracker_uri: T_TRACKER }, { did: 'did:plc:k', challenge_uri: 'x', tracker_uri: 'at://did:plc:k/app.ethogram.number/1' }] }).map((r) => r.participant_did),
    ['did:plc:k'],
    'and less the place of someone counting it with a hidden tracker',
  )
  // What points at a stopped account's record goes with it, whoever wrote it.
  const sEntry = 'at://did:plc:s/app.ethogram.entry/1'
  eq(dids('trackerapp_comment_records', [{ uri: 'at://did:plc:k/app.ethogram.comment/1', did: 'did:plc:k', subject: sEntry }, { uri: 'at://did:plc:k/app.ethogram.comment/2', did: 'did:plc:k', subject: 'at://did:plc:l/app.ethogram.entry/1' }]), ['did:plc:k'], 'a reply under a stopped account’s check-in isn’t served; one under a limited account’s is')
  eq(dids('trackerapp_like_records', [{ did: 'did:plc:k', subject: sEntry }]), [], 'nor a like on it')
  eq(PM.moderatedRows('trackerapp_notifications', [{ actor_did: 'did:plc:k', subject_uri: sEntry, reason_uri: null }, { actor_did: 'did:plc:k', subject_uri: null, reason_uri: 'at://did:plc:k/app.ethogram.follow/1' }], lists).length, 1, 'nor a notification about it')
  eq(dids('trackerapp_challenge_participant_records', [{ did: 'did:plc:k', challenge_uri: theirs, tracker_uri: null }, { did: THEM, challenge_uri: 'x', tracker_uri: T_TRACKER }, { did: 'did:plc:k', challenge_uri: 'x', tracker_uri: null }]), ['did:plc:k'], 'nor a place in their challenge, nor one counted with a hidden tracker')
  eq(dids('trackerapp_block_records', [{ did: 'did:plc:s', subject_did: 'did:plc:k' }, { did: 'did:plc:k', subject_did: 'did:plc:s' }]), ['did:plc:k'], 'a stopped account’s blocks aren’t served; a block OF them is (it names no record of theirs)')
  eq(PM.moderatedRows('trackerapp_referral_records', [{ did: 'did:plc:s', referrer_did: 'did:plc:k' }, { did: 'did:plc:k', referrer_did: 'did:plc:s' }, { did: 'did:plc:k', referrer_did: 'did:plc:l' }], lists).length, 1, 'a referral by or of a stopped account isn’t counted')
  eq(dids('trackerapp_xp_leaderboard', [{ did: 'did:plc:l' }, { did: 'did:plc:k' }]), ['did:plc:k'])
  eq(dids('trackerapp_referrals', [{ did: 'did:plc:s' }, { did: 'did:plc:l' }]), ['did:plc:l'], 'a stopped account has no referral count; one kept off feeds has')
  eq(dids('trackerapp_supporters', [{ did: 'did:plc:s' }]), ['did:plc:s'], 'a view the rules leave alone: whether an account supports the app')
  ok(PM.moderatedRows('trackerapp_entry_records', entries, null) === entries && PM.moderatedRows('trackerapp_entry_records', entries, { stopped: new Set(), limited: new Set(), hidden: new Set() }) === entries, 'nobody moderated: the same rows')
  eq(PM.parseMarks('stop:Jonas, limit:Sam,hide:detail:Mira/Run,hide:challenge:100 km in November'), [
    { action: 'stop', head: 'person', arg: 'Jonas' },
    { action: 'limit', head: 'person', arg: 'Sam' },
    { action: 'hide', head: 'detail', arg: 'Mira/Run' },
    { action: 'hide', head: 'challenge', arg: '100 km in November' },
  ])
  for (const bad of ['ban:Jonas', 'hide:Mira', 'stop']) {
    let threw = false
    try {
      PM.parseMarks(bad)
    } catch {
      threw = true
    }
    ok(threw, `a bad mark is refused: ${bad}`)
  }
  eq(PM.parseMarks(''), [])
})

check('moderator: the app asks the server, and shows nobody what stands against them', () => {
  const file = (p) => readFileSync(join(ROOT, p), 'utf8')
  // The capability only decides what is drawn.
  ok(/moderator: client\.capabilities\?\.moderator === true/.test(file('src/hooks/useAuth.js')), 'the session’s capability, true only when it says true')
  ok(/const on = !!isAuthenticated && moderator === true && moderationEnabled && !!did\n/.test(file('src/hooks/useModerator.js')), 'a moderator only while signed in, with a backend to ask')
  // A page read from a host never asks about the viewer's own things, and
  // goes by the model's keys (probeKeys, above).
  const gate = file('src/hooks/useModerated.js')
  ok(/probeKeys\(\{ viewerDid, did, uris \}\)/.test(gate) && /if \(held\) return HELD/.test(gate), 'useModerated asks what probeKeys says, and holds the page where it can’t ask')
  ok(/ownerOf\(u\) !== viewerDid/.test(gate), 'a list leaves the viewer’s own records out too')
  // The two short addresses hand the screen a DID's address, a handle resolved first.
  const routes = file('src/app/routes.jsx')
  ok(/path: 'challenge\/:did\/:rkey', element: <ShortRecordRoute kind="challenge" \/>/.test(routes) && /path: 'activity\/:did\/:rkey', element: <ShortRecordRoute kind="activity" \/>/.test(routes), 'the short addresses resolve a handle before the screen reads')
  ok(/String\(did\)\.startsWith\('did:'\)/.test(file('src/screens/challenge/Challenge.jsx')) && /String\(params\.did \|\| ''\)\.startsWith\('did:'\)/.test(file('src/screens/friends/Activity.jsx')), 'and neither screen builds an address from a handle')
  // The challenges you joined are read from their makers' hosts: each list asks.
  for (const hook of ['useChallengeList', 'useJoinedChallenge', 'useFriendsGroups']) ok(/useTakenDown\(/.test(file(`src/hooks/${hook}.js`)), `${hook} asks which were taken down`)
  // Done already: no Undo, which would lift someone else's action.
  const run = file('src/screens/moderation/moderate.js')
  ok(run.indexOf('if (res.already) {') > 0 && run.indexOf('if (res.already) {') < run.indexOf("label: 'Undo'"), 'a press that did nothing offers no Undo')
  // The store and its actions ask mayWrite, and keep nothing on the device.
  const store = file('src/state/moderationStore.js')
  ok((store.match(/mayWrite\(/g) || []).length >= 4, 'the store asks mayWrite before and after its calls')
  ok(!/localStorage|indexedDB|sessionStorage/.test(store + gate + file('src/services/moderationService.js')), 'nothing about moderation is kept on the device')
  // Nothing tells the person.
  const sqlFile = file('sql/038_moderation_actions.sql')
  ok(!/INSERT INTO trackerapp\.trackerapp_notifications/.test(sqlFile), 'sql/038 writes no notification')
  ok(!/notif/i.test(file('backend/api/moderation/review.js').replace(/Nothing here\s+\*?\s*writes a notification[^\n]*/g, '')), 'nor does the endpoint')
  // The row and the page are for moderators.
  // Settings has one row for whoever looks after the app, Admin (D-71), and this is on that page.
  ok(/staff\.moderator && \{ id: 'moderation'/.test(file('src/screens/settings/Admin.jsx')) && !/MODERATION_PATH/.test(file('src/screens/settings/SettingsRows.jsx')), 'the row on Admin, for a moderator alone')
  eq([null, { loadedAt: null, reports: [] }, { loadedAt: 1, reports: [] }, { loadedAt: 1, reports: [{}] }].map(MD.reportsWord), ['', '', 'No reports', '1 report'], 'its value, nothing until they are read')
  ok(!/SettingsRows|moderat/i.test(file('src/screens/you/You.jsx')), 'and nothing of it on You')
  ok(/settings\/moderation/.test(file('src/app/routes.jsx')) && /MODERATION_PATH = '\/settings\/moderation'/.test(file('src/app/nav.js')), 'its address')
})

check('moderator: what a page asks the index about', () => {
  const mine = `at://${MOD}/app.ethogram.entry/3kmine`
  eq(MD.probeKeys({ viewerDid: MOD, did: THEM, uris: [T_ENTRY, T_TRACKER] }), { keys: [THEM, T_ENTRY, T_TRACKER], held: false }, 'the account and the records')
  eq(MD.probeKeys({ viewerDid: null, did: THEM, uris: [T_ENTRY, T_ENTRY, null, '', undefined] }), { keys: [THEM, T_ENTRY], held: false }, 'signed out too, each once')
  eq(MD.probeKeys({ viewerDid: MOD, did: MOD, uris: [mine] }), { keys: [], held: false }, 'never your own account')
  eq(MD.probeKeys({ viewerDid: MOD, did: null, uris: [mine, T_ENTRY] }), { keys: [T_ENTRY], held: false }, 'nor a record of yours, whoever’s page it is on')
  eq(MD.probeKeys({ viewerDid: MOD, did: 'them.example.com', uris: [] }), { keys: [], held: true }, 'a handle can’t be asked: the page is held, not told "nothing is hidden"')
  eq(MD.probeKeys({ viewerDid: MOD, did: null, uris: ['at://them.example.com/app.ethogram.challenge/3k'] }), { keys: [], held: true }, 'nor an address under a handle')
  eq(MD.probeKeys({ viewerDid: MOD, did: THEM, uris: [`at:space/${THEM}/app.ethogram.group/3k/${THEM}/app.ethogram.challenge/3k`] }), { keys: [THEM], held: false }, 'a record in a space isn’t in the index and is left out')
  eq(MD.probeKeys(), { keys: [], held: false })
  eq([MD.probeOwner(THEM), MD.probeOwner(T_ENTRY)], [THEM, THEM])
})

check('moderator: what can be hidden, and a press that did nothing', () => {
  ok(MD.canHide({ type: 'entry', did: THEM, uri: T_ENTRY }) && MD.canHide({ type: 'challenge', did: THEM, uri: `at://${THEM}/app.ethogram.challenge/3k` }), 'a public record of its owner’s')
  ok(!MD.canHide({ type: 'entry', did: THEM, uri: `at:space/did:plc:authority/app.ethogram.group/3k/${THEM}/app.ethogram.entry/3k` }), 'not a record in a space: its report is dismissed, its account acted on')
  ok(!MD.canHide({ type: 'account', did: THEM }) && !MD.canHide({ type: 'entry', did: THEM, uri: 'at://did:plc:other/app.ethogram.entry/3k' }) && !MD.canHide(null), 'not an account, nor a record that isn’t theirs')
  // A report about a space record still groups, by its address.
  const spaced = `at:space/did:plc:authority/app.ethogram.group/3k/${THEM}/app.ethogram.entry/3k`
  const [g] = MD.reportGroups([{ id: 1, type: 'entry', did: THEM, uri: spaced, collection: 'app.ethogram.entry', reason: 'spam', at: '2026-12-31T10:00:00Z' }])
  eq([g.key, g.subject.did, MD.canHide(g.subject)], [spaced, THEM, false])
  // Another app's record is never in the index, so a hide of it would do
  // nothing: feedback (D-61) is userinput.app's, and is reported through the
  // same sheet. Its reports are dismissed, its account acted on.
  const fbSource = readFileSync(join(ROOT, 'src/constants/feedback.js'), 'utf8')
  const nsidOf = (key) => new RegExp(`\\b${key}: '([^']+)'`).exec(fbSource)?.[1]
  const FB = `at://${THEM}/${nsidOf('discussion')}/3kfeedback`
  const FB_REPLY = `at://${THEM}/${nsidOf('reply')}/3kreply`
  eq([nsidOf('discussion'), nsidOf('reply')], ['app.userinput.discussion', 'app.userinput.reply'], 'the feedback board’s two records, as constants/feedback.js names them')
  for (const uri of [FB, FB_REPLY, `at://${THEM}/app.bsky.feed.post/3k`, `at://${THEM}/to.atpota.tracker.entry/3k`]) {
    ok(!MD.canHide({ type: 'comment', did: THEM, uri }), `${uri}: can’t be hidden here`)
    ok(!MD.canModerateTarget({ type: 'comment', did: THEM, uri }, MOD, true), `${uri}: no menu offers it`)
  }
  eq(MD.INDEXED_PREFIX, `${/export const NS = '([^']+)'/.exec(readFileSync(join(ROOT, 'src/services/trackerService.js'), 'utf8'))?.[1]}.`, 'the prefix the index’s records share is the lexicons’ own (trackerService.js#NS)')
  eq(MD.feedbackSubject({ type: 'comment', did: THEM, uri: FB }), { did: THEM, rkey: '3kfeedback', reply: false }, 'a piece of feedback opens by its own address')
  eq(MD.feedbackSubject({ type: 'comment', did: THEM, uri: FB_REPLY }), { did: THEM, rkey: '3kreply', reply: true }, 'a reply doesn’t say which feedback it is under')
  eq([MD.feedbackSubject({ type: 'comment', did: THEM, uri: `at://${THEM}/app.ethogram.comment/3k` }), MD.feedbackSubject({ type: 'account', did: THEM, uri: FB }), MD.feedbackSubject(null)], [null, null, null], 'nothing else is on the board')
  const fbGroups = MD.reportGroups([
    { id: 2, type: 'comment', did: THEM, uri: FB, collection: nsidOf('discussion'), reason: 'spam', at: '2027-01-01T10:00:00Z' },
    { id: 3, type: 'comment', did: THEM, uri: FB_REPLY, reason: 'harassment', at: '2027-01-01T09:00:00Z' },
  ])
  eq(fbGroups.map((x) => [MD.subjectTitle(x.subject, person), MD.canHide(x.subject)]), [['Feedback by Ben Okafor', false], ['Feedback reply by Ben Okafor', false]], 'the queue says it is feedback, by its address’s own collection')
  eq(MD.subjectTitle({ type: 'comment', did: THEM, uri: `at://${THEM}/app.ethogram.comment/3k` }, person), 'Reply by Ben Okafor', 'a reply here is still a reply')
  eq(MD.subjectTitle({ type: 'comment', did: THEM, uri: `at://${THEM}/app.ethogram.comment/3k`, collection: 'app.userinput.discussion' }, person), 'Reply by Ben Okafor', 'whatever collection its report claimed')
  ok(/feedback board/.test(MD.FEEDBACK_ELSEWHERE) && !MD.FEEDBACK_ELSEWHERE.includes('—'), 'and where it is hidden instead')
  eq(MD.moderationFailure({ code: 'not_indexed', status: 400 }), 'That can’t be hidden here: it isn’t one of this app’s records.', 'the server’s refusal, in words')
  // Done already by someone else: the toast says what stands, and carries no Undo.
  eq(MD.alreadyWords('limit', act(7, 'stop'), person), 'Ben Okafor is already not shown to anyone.', 'a limit asked for where a stop stands says the stop')
  eq(MD.alreadyWords('limit', act(7, 'stop'), {}), 'This account is already not shown to anyone.')
  eq([MD.alreadyWords('limit', act(7, 'limit'), person), MD.alreadyWords('stop', act(7, 'stop'), person), MD.alreadyWords('hide', act(7, 'hide'), person)], [MD.doneWords('limit', person), MD.doneWords('stop', person), MD.doneWords('hide', person)], 'the same level again reads as done')
  ok(!/—|\u2014/.test(MD.alreadyWords('limit', act(7, 'stop'), person)), 'no dash')
})

// The two reads that remember an index from before sql/038, bundled with a
// fake index in place of the client (they need the build's env to import).
const esbuild = await import('esbuild').catch(() => null)
async function withIndex(rel) {
  const out = await esbuild.build({
    entryPoints: [join(ROOT, rel)],
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    logLevel: 'silent',
    define: { 'import.meta.env': '{}' },
    plugins: [
      {
        name: 'index',
        setup(build) {
          build.onResolve({ filter: /\/supabase\.js$/ }, () => ({ path: 'index', namespace: 'fake' }))
          build.onLoad({ filter: /.*/, namespace: 'fake' }, () => ({ contents: 'export const supabase = globalThis.__index', loader: 'js' }))
        },
      },
    ],
  })
  return import(`data:text/javascript;base64,${Buffer.from(`${out.outputFiles[0].text}\n//${Math.random()}`).toString('base64')}`)
}
async function checkAsync(name, fn) {
  try {
    await fn()
    passed++
    console.log(`ok    ${name}`)
  } catch (e) {
    failed++
    console.log(`FAIL  ${name}\n      ${e.message}`)
  }
}

if (!esbuild) console.log('skip  moderator: an index from before sql/038 is asked again (esbuild is not installed)')
else {
  await checkAsync('moderator: an index from before sql/038 is asked again five minutes on', async () => {
    const MIN = 60 * 1000
    // The view switch.
    const asked = []
    let has = false
    globalThis.__index = { from: (name) => name }
    const V = await withIndex('src/services/views.js')
    const ask = async (from) => {
      asked.push(from)
      return from === 'new_view' && !has ? { data: null, error: { code: 'PGRST205' } } : { data: [from], error: null }
    }
    eq((await V.onView('new_view', 'old_view', ask, 0)).data, ['old_view'], 'a missing view: the older name')
    eq(asked.splice(0), ['new_view', 'old_view'])
    await V.onView('new_view', 'old_view', ask, 4 * MIN)
    eq(asked.splice(0), ['old_view'], 'not asked for again within five minutes')
    has = true
    await V.onView('new_view', 'old_view', ask, 4 * MIN + 59000)
    eq(asked.splice(0), ['old_view'], 'even once it is there')
    eq((await V.onView('new_view', 'old_view', ask, 5 * MIN)).data, ['new_view'], 'five minutes on it is asked for, and read')
    eq(asked.splice(0), ['new_view'])
    has = false
    eq((await V.onView('new_view', 'old_view', ask, 6 * MIN)).data, ['old_view'], 'one that answered is asked every time')
    eq(asked.splice(0), ['new_view', 'old_view'])
    eq(V.MISSING_FOR_MS, 5 * MIN)
    const failing = async () => ({ data: null, error: { code: '42501' } })
    eq((await V.onView('closed', 'old_view', failing, 0)).error.code, '42501', 'a refusal is an answer: no older name is tried')
    // The migration goes in while the app is open: the older name starts
    // refusing the app's key, and the view is asked for at once.
    let applied = false
    const board = async (from) => {
      asked.push(from)
      if (from === 'standings') return applied ? { data: ['standings'], error: null } : { data: null, error: { code: 'PGRST205' } }
      return applied ? { data: null, error: { code: '42501' } } : { data: ['leaderboard'], error: null }
    }
    asked.length = 0
    eq((await V.onView('standings', 'leaderboard', board, 0)).data, ['leaderboard'], 'before sql/038: the board by its older name')
    applied = true
    eq((await V.onView('standings', 'leaderboard', board, MIN)).data, ['standings'], 'sql/038 applied a minute later: the older name refuses, so the view is asked at once')
    eq(asked.splice(0), ['standings', 'leaderboard', 'leaderboard', 'standings'])
    eq((await V.onView('standings', 'leaderboard', board, MIN + 1)).data, ['standings'], 'and from then on')
    eq(asked.splice(0), ['standings'])

    // The probe.
    const calls = []
    let answer = { data: null, error: { code: 'PGRST202' } }
    globalThis.__index = {
      rpc: async (name, args, opts) => {
        calls.push({ name, args, get: opts?.get === true })
        return answer
      },
    }
    const P = await withIndex('src/services/moderationService.js')
    const none = await P.loadModerated({ dids: [THEM], uris: [T_ENTRY] }, 0)
    eq([[...none.dids], [...none.uris], calls.length], [[], [], 1], 'no probe (an index from before sql/038): nothing is hidden')
    eq([calls[0].name, calls[0].args, calls[0].get], ['trackerapp_moderated', { p_dids: [THEM], p_uris: [T_ENTRY] }, true], 'asked as a read, by DID and address')
    await P.loadModerated({ dids: [THEM] }, 4 * MIN)
    eq(calls.length, 1, 'not asked again within five minutes')
    answer = { data: { dids: [THEM, 'did:plc:unasked'], uris: [T_ENTRY, 'at://did:plc:x/app.ethogram.entry/1'] }, error: null }
    const got = await P.loadModerated({ dids: [THEM], uris: [T_ENTRY, 'at:space/x/y/z'] }, 5 * MIN)
    eq([[...got.dids], [...got.uris], calls.length], [[THEM], [T_ENTRY], 2], 'five minutes on it is asked, and answers only what was asked')
    eq(calls[1].args.p_uris, [T_ENTRY], 'never a record in a space')
    answer = { data: null, error: { code: 'PGRST202' } }
    await P.loadModerated({ dids: [THEM] }, 6 * MIN)
    await P.loadModerated({ dids: [THEM] }, 7 * MIN)
    eq(calls.length, 3, 'gone again (a migration taken back): remembered again')
    P.forgetProbe()
    answer = { data: null, error: { code: '57014', message: 'canceling statement due to statement timeout' } }
    let threw = null
    await P.loadModerated({ dids: [THEM] }, 8 * MIN).catch((e) => (threw = e))
    ok(threw && threw.code === '57014', 'a read that failed throws: never read as "nothing is hidden"')
    answer = { data: { dids: [], uris: [] }, error: null }
    const many = Array.from({ length: 21 }, (_, i) => `did:plc:n${i}`)
    await P.loadModerated({ dids: many }, 9 * MIN)
    eq(calls.at(-1).get, false, 'a long list goes in a body')
    eq((await P.loadModerated({}, 9 * MIN)).dids.size, 0)
    eq(P.NO_PROBE_FOR_MS, 5 * MIN)
    delete globalThis.__index
  })
}

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
