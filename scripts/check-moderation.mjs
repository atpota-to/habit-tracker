#!/usr/bin/env node
/**
 * check-moderation: asserts the pure parts of moderation (plan P6.12):
 *
 *   - utils/moderation.js: who may report what (never your own), the subject
 *     a report sends, the sheet's title and detail line for every type, what
 *     a failed send means, and the copy rules (sentence case, no em dash, no
 *     exclamation mark);
 *   - utils/engagement.js: a tracker carries its mode (a missing one is
 *     everyone, whatever the owner's default), Save stamps a real mode, the
 *     five options mark the account default ("Followers · your default"),
 *     and the words say "reply", not "comment";
 *   - backend/api/moderation/report.js#validateReport: the five subject
 *     types (comment included), strict shapes, the URI's parts agreeing with
 *     the DID and collection sent, no self-report;
 *   - parity: the reasons the frontend offers are the reasons the backend
 *     takes, and the subject types match.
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
  eq(M.reportTitle(account), 'Report @miraokafor.bsky.social')
  eq(M.reportTitle({ type: 'account', did: MIRA, name: 'Mira Okafor' }), 'Report Mira Okafor')
  eq(M.reportTitle(tracker), 'Report “Morning run”')
  eq(M.reportTitle({ ...tracker, label: undefined, trackerName: 'Garden log' }), 'Report “Garden log”')
  eq(M.reportTitle({ ...tracker, label: undefined }), 'Report this tracker')
  eq(M.reportTitle(entry), 'Report this check-in')
  eq(M.reportTitle(reply), 'Report this reply')
  eq(M.reportTitle(note), 'Report this note')
  eq(M.reportTitle(challenge), 'Report this challenge')
})

check('the detail line says which one, and whose', () => {
  eq(M.reportDetail(account), 'Mira Okafor')
  eq(M.reportDetail({ type: 'account', did: MIRA, name: 'Mira Okafor' }), '', 'the title already names them')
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
  eq(M.reportFailure(new TypeError('Failed to fetch')), 'error')
  for (const k of ['offline', 'unavailable', 'signed-out', 'error']) ok(M.FAILURE_WORDS[k], `words for ${k}`)
})

check('report copy: sentence case, no em dash, no exclamation mark', () => {
  const words = [
    ...[account, tracker, entry, reply, note, challenge].flatMap((t) => [M.reportTitle(t), M.reportDetail(t)]),
    ...Object.values(M.FAILURE_WORDS),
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

check('the gate reads the mode the tracker carries', () => {
  const rel = { viewerFollowsOwner: false, ownerFollowsViewer: null }
  // A follower-only tracker the old "Your default" saved as undefined: now stamped, so it holds.
  ok(!E.canEngage({ ownerDid: MIRA, viewerDid: ME, mode: E.effectiveEngagement({ value: { engagement: E.engagementToSave('followers') } }), rel }), 'stamped followers holds')
  ok(E.canEngage({ ownerDid: MIRA, viewerDid: ME, mode: E.effectiveEngagement({ value: {} }), rel }), 'no mode is everyone')
  ok(E.canEngage({ ownerDid: MIRA, viewerDid: MIRA, mode: 'nobody' }), 'the owner always can')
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

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
