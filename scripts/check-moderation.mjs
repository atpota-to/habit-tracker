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
 *     answers give the sheet the states their names say.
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
const ENTRY = `at://${MIRA}/to.atpota.tracker.entry/3kabc`
const TRACKER = `at://${MIRA}/to.atpota.tracker.number/3ktrk`
const COMMENT = `at://${MIRA}/to.atpota.tracker.comment/3kcom`
const CHALLENGE = `at://${MIRA}/to.atpota.tracker.challenge/3kchl`
const SPACE_COMMENT = `at://${MIRA}/space/to.atpota.tracker.group/3kgrp/${MIRA}/to.atpota.tracker.comment/3kcom`

const account = { type: 'account', did: MIRA, handle: 'miraokafor.bsky.social', name: 'Mira Okafor' }
const tracker = { type: 'tracker', did: MIRA, uri: TRACKER, collection: 'to.atpota.tracker.number', handle: 'miraokafor.bsky.social', name: 'Mira Okafor', label: 'Morning run' }
const entry = { type: 'entry', did: MIRA, uri: ENTRY, collection: 'to.atpota.tracker.entry', name: 'Mira Okafor', label: 'Run 8.4 km' }
const reply = { type: 'comment', did: MIRA, uri: COMMENT, collection: 'to.atpota.tracker.comment', name: 'Sam Lee', label: 'Dry at last. Same loop tomorrow?' }
const note = { ...reply, noun: 'note' }
const challenge = { type: 'challenge', did: MIRA, uri: CHALLENGE, collection: 'to.atpota.tracker.challenge', label: 'Autumn kilometres' }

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
  eq(M.reportSubject(reply), { type: 'comment', uri: COMMENT, did: MIRA, collection: 'to.atpota.tracker.comment' })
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
  ok(V({ subjectType: 'comment', reason: 'harassment', subjectUri: COMMENT, subjectDid: MIRA, subjectCollection: 'to.atpota.tracker.comment' }).row, 'a reply')
  ok(V({ subjectType: 'comment', reason: 'spam', subjectUri: SPACE_COMMENT, subjectDid: MIRA, subjectCollection: 'to.atpota.tracker.comment' }).row, 'a note in a group')
  ok(V({ subjectType: 'challenge', reason: 'misleading', subjectUri: CHALLENGE }).row, 'a challenge, DID and collection taken from the URI')
  eq(V({ subjectType: 'challenge', reason: 'misleading', subjectUri: CHALLENGE }).row.subject_did, MIRA)
  eq(V({ subjectType: 'challenge', reason: 'misleading', subjectUri: CHALLENGE }).row.subject_collection, 'to.atpota.tracker.challenge')
  eq(V({ subjectType: 'account', reason: 'spam', subjectDid: MIRA }).row.subject_uri, null)
})

check('the backend stays strict', () => {
  const bad = (body, why, reporter) => ok(V(body, reporter).error, `${why}: ${JSON.stringify(V(body, reporter))}`)
  bad({ subjectType: 'post', reason: 'spam', subjectUri: ENTRY }, 'unknown type')
  bad({ subjectType: 'entry', reason: 'rude', subjectUri: ENTRY }, 'unknown reason')
  bad({ subjectType: 'entry', reason: 'spam' }, 'content without a URI')
  bad({ subjectType: 'entry', reason: 'spam', subjectUri: 'https://example.com/x' }, 'not an at-uri')
  bad({ subjectType: 'entry', reason: 'spam', subjectUri: `at://${MIRA}/to.atpota.tracker.entry` }, 'no rkey')
  bad({ subjectType: 'entry', reason: 'spam', subjectUri: `at://${MIRA}/to.atpota.tracker.entry/a b` }, 'a space in the URI')
  bad({ subjectType: 'entry', reason: 'spam', subjectUri: ENTRY, subjectDid: 'did:plc:someoneelse' }, 'DID not the URI repo')
  bad({ subjectType: 'entry', reason: 'spam', subjectUri: ENTRY, subjectCollection: 'to.atpota.tracker.comment' }, 'collection not the URI one')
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
const GOOD = { subjectType: 'entry', reason: 'spam', subjectUri: ENTRY, subjectDid: MIRA, subjectCollection: 'to.atpota.tracker.entry' }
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

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
