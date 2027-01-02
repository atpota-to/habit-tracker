#!/usr/bin/env node
/**
 * The feedback board (D-61): its pure model (src/utils/feedback.js), every
 * record it writes against userinput.app's lexicons (copies in
 * scripts/fixtures/userinput/), and the store and the service end to end
 * over the preview harness's fake hosts (scripts/preview/feedback.mjs: the
 * owner's and the people's repos, the link index, the record cache), with
 * the store bundled by esbuild and its account stubbed.
 *
 *   node scripts/check-feedback.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'Europe/London'

import { readFileSync, readdirSync } from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { FEEDBACK_INDEX_URL, FEEDBACK_LIMITS, FEEDBACK_OWNER_DID, FEEDBACK_RECORDS_URL, FEEDBACK_SPACE_RKEY, FEEDBACK_SPACE_URI, FEEDBACK_WRITES, USERINPUT } from '../src/constants/feedback.js'
import * as M from '../src/utils/feedback.js'
import { FEEDBACK_MODES, FEEDBACK_PDS, FEEDBACK_PEOPLE, buildFeedbackFixture, makeFeedbackNet } from './preview/feedback.mjs'

const ROOT = path.dirname(path.dirname(fileURLToPath(import.meta.url)))
const read = (rel) => readFileSync(path.join(ROOT, rel), 'utf8')

let failures = 0
let checks = 0
function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`    ✗ ${what}`)
  }
}
const same = (a, b, what) => {
  const A = JSON.stringify(a)
  const B = JSON.stringify(b)
  checks++
  if (A !== B) {
    failures++
    console.error(`    ✗ ${what}\n        got  ${A}\n        want ${B}`)
  }
}
async function group(name, fn) {
  const before = failures
  await fn()
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}

const ME = 'did:plc:check7feedback7me'
const NOW = new Date('2026-10-18T20:20:00.000Z')
const person = (key) => FEEDBACK_PEOPLE.find((p) => p.key === key)
const TID = /^[234567abcdefghij][234567abcdefghijklmnopqrstuvwxyz]{12}$/

// ---- the lexicons -----------------------------------------------------------------

const LEXICONS = Object.fromEntries(
  readdirSync(path.join(ROOT, 'scripts/fixtures/userinput'))
    .filter((f) => f.endsWith('.json'))
    .map((f) => JSON.parse(read(`scripts/fixtures/userinput/${f}`)))
    .map((l) => [l.id, l]),
)
const bytes = (s) => new TextEncoder().encode(s).length
const isDate = (s) => typeof s === 'string' && /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z$/.test(s) && !Number.isNaN(Date.parse(s))
const isRef = (v) => !!v && typeof v === 'object' && /^at:\/\/did:[^/]+\/[^/]+\/[^/]+$/.test(v.uri || '') && typeof v.cid === 'string' && v.cid.length > 0

// Why `record` isn't one its lexicon takes, or [] when it is.
function problemsOf(record, rkey) {
  const lex = LEXICONS[record?.$type]
  if (!lex) return [`no lexicon for ${record?.$type}`]
  const main = lex.defs.main
  const out = []
  if (main.key === 'tid' && !TID.test(rkey)) out.push(`the key ${rkey} is not a TID`)
  for (const k of main.record.required || []) if (record[k] == null) out.push(`${k} is required`)
  for (const [k, v] of Object.entries(record)) {
    if (k === '$type') continue
    const p = main.record.properties[k]
    if (!p) {
      out.push(`${k} is not in the lexicon`)
      continue
    }
    if (p.type === 'string') {
      if (typeof v !== 'string') out.push(`${k} is not a string`)
      else {
        if (p.maxLength && bytes(v) > p.maxLength) out.push(`${k} is over ${p.maxLength} bytes`)
        if (p.maxGraphemes && M.graphemes(v) > p.maxGraphemes) out.push(`${k} is over ${p.maxGraphemes} characters`)
        if (p.enum && !p.enum.includes(v)) out.push(`${k} is ${v}, not one of the lexicon's`)
        if (p.format === 'datetime' && !isDate(v)) out.push(`${k} is not a date`)
        if (p.format === 'did' && !/^did:[a-z]+:.+/.test(v)) out.push(`${k} is not a DID`)
      }
    } else if (p.type === 'ref' && p.ref === 'com.atproto.repo.strongRef') {
      if (!isRef(v)) out.push(`${k} is not a strong reference`)
    } else if (p.type === 'array') {
      if (!Array.isArray(v)) out.push(`${k} is not a list`)
      else if (p.maxLength && v.length > p.maxLength) out.push(`${k} holds over ${p.maxLength}`)
      else if (p.items?.type === 'string' && v.some((x) => typeof x !== 'string' || bytes(x) > (p.items.maxLength || Infinity))) out.push(`${k} holds something that is no short string`)
      else if (p.items?.ref === '#tag' && v.some((x) => typeof x?.value !== 'string' || !x.value)) out.push(`${k} holds a tag with no value`)
    }
  }
  return out
}

// ---- the pure model ---------------------------------------------------------------

const SPACE = { uri: FEEDBACK_SPACE_URI, cid: 'bafyspace' }
const KINDS = M.kindsOf({ value: M.spaceRecord(undefined, { now: NOW }) })
const disc = (did, rkey, over = {}, at = NOW) => ({
  uri: `at://${did}/${USERINPUT.discussion}/${rkey}`,
  cid: `bafy${rkey}`,
  did,
  value: { ...M.discussionRecord({ kind: 'bug', title: `Title ${rkey}`, body: '' }, { space: SPACE, kinds: KINDS, now: at }), ...over },
})

await group('addresses, lengths and the constants', () => {
  same(M.uriParts('at://did:plc:a/app.userinput.discussion/3abc'), { did: 'did:plc:a', collection: 'app.userinput.discussion', rkey: '3abc' }, 'an address in its parts')
  ok(M.uriParts('https://x') === null && M.uriParts('at://did:plc:a/x') === null && M.uriParts(null) === null, 'anything else is no address')
  ok(M.feedbackUri('did:plc:a', '3abc') === 'at://did:plc:a/app.userinput.discussion/3abc', 'a piece of feedback’s address')
  ok(M.graphemes('añ👍🏽') === 3 && M.graphemes('') === 0 && M.graphemes(null) === 0, 'characters as a person counts them')
  ok(!M.tooLong('a'.repeat(300), 300) && M.tooLong('a'.repeat(301), 300), 'a limit in characters')
  ok(M.tooLong('語'.repeat(201), 300) && !M.tooLong('語'.repeat(200), 300), 'and in bytes: twice as many, so three-byte characters are long sooner')
  ok(TID.test(FEEDBACK_SPACE_RKEY) && FEEDBACK_SPACE_URI === `at://${FEEDBACK_OWNER_DID}/${USERINPUT.space}/${FEEDBACK_SPACE_RKEY}`, 'the board’s address is fixed, at a TID')
  same(Object.values(USERINPUT).sort(), Object.keys(LEXICONS).sort(), 'a lexicon is held here for every collection the app writes')
  const all = [...FEEDBACK_WRITES.everyone, ...FEEDBACK_WRITES.moderator, ...FEEDBACK_WRITES.owner]
  same([...all].sort(), Object.values(USERINPUT).sort(), 'every collection is someone’s to write, once')
  ok(new URL(FEEDBACK_INDEX_URL).protocol === 'https:' && new URL(FEEDBACK_RECORDS_URL).protocol === 'https:', 'the index and the cache are asked over https')
  for (const [k, max] of [['title', 'title'], ['body', 'body']]) ok(FEEDBACK_LIMITS[max] === LEXICONS[USERINPUT.discussion].defs.main.record.properties[k].maxGraphemes, `the ${k} limit is the lexicon’s`)
  ok(FEEDBACK_LIMITS.note === LEXICONS[USERINPUT.status].defs.main.record.properties.note.maxGraphemes, 'the note limit is the lexicon’s')
})

await group('the statuses', () => {
  same(M.FEEDBACK_STATES.map((s) => s.value), LEXICONS[USERINPUT.status].defs.main.record.properties.state.enum, 'the lexicon’s nine, in its order')
  same(M.FEEDBACK_STATES.map((s) => s.label), ['Open', 'Under review', 'Backlog', 'Planned', 'In progress', 'Done', 'Declined', 'Duplicate', 'Closed'], 'their words')
  same(M.FEEDBACK_STATES.filter((s) => s.resolved).map((s) => s.value), ['implemented', 'declined', 'duplicate', 'closed'], 'which are resolved')
  ok(M.FEEDBACK_STATES.every((s) => s.said && /\.$/.test(s.said)), 'each has its toast')
  ok(M.stateLabel('implemented') === 'Done' && M.stateLabel('nonsense') === 'Open' && M.DEFAULT_STATE === 'open', 'an unknown state reads as open')
  ok(M.isResolved('closed') && !M.isResolved('planned') && !M.isResolved(undefined), 'resolved or not')
})

await group('the records, against the lexicons', () => {
  const tid = '3mxp7b2bv2224'
  const space = M.spaceRecord(undefined, { now: NOW })
  same(problemsOf(space, FEEDBACK_SPACE_RKEY), [], 'the board')
  same(space.tags.map((t) => t.value), ['bug', 'suggestion', 'question'], 'its kinds')
  const d = M.discussionRecord({ kind: 'bug', title: '  The  clock   stops ', body: ' It stops. \n' }, { space: SPACE, kinds: KINDS, now: NOW })
  same(problemsOf(d, tid), [], 'a piece of feedback')
  same([d.title, d.body, d.tags, d.space, d.createdAt], ['The clock stops', 'It stops.', ['bug'], SPACE, NOW.toISOString()], 'trimmed, its kind as a tag, the board by its version')
  const bare = M.discussionRecord({ kind: 'nonsense', title: 'x', body: '' }, { space: SPACE, kinds: KINDS, now: NOW })
  ok(!('body' in bare) && !('tags' in bare), 'no empty body, no kind the board doesn’t have')
  const subject = { uri: `at://${ME}/${USERINPUT.discussion}/${tid}`, cid: 'bafyd', value: d }
  same(problemsOf(M.replyRecord({ subject, body: ' Thanks. ' }, { now: NOW }), tid), [], 'a reply')
  ok(M.replyRecord({ subject, body: ' Thanks. ' }, { now: NOW }).body === 'Thanks.', 'trimmed')
  same(problemsOf(M.voteRecord(subject, { now: NOW }), tid), [], 'a vote')
  same(M.voteRecord(subject, { now: NOW }).subject, { uri: subject.uri, cid: 'bafyd' }, 'names what it is for by its version')
  for (const st of M.FEEDBACK_STATES) same(problemsOf(M.statusRecord({ subject, state: st.value, note: ' On it. ' }, { now: NOW }), tid), [], `a status: ${st.value}`)
  ok(M.statusRecord({ subject, state: 'nonsense' }, { now: NOW }).state === 'open' && !('note' in M.statusRecord({ subject, state: 'open', note: '  ' }, { now: NOW })), 'an unknown state is open; no empty note')
  same(problemsOf(M.memberRecord({ space: SPACE, did: person('lena').did }, { now: NOW }), tid), [], 'a moderator')
  ok(M.memberRecord({ space: SPACE, did: 'did:plc:x' }, { now: NOW }).role === 'moderator', 'as a moderator')
  same(problemsOf(M.markRecord('pin', { space: SPACE, subject }, { now: NOW }), tid), [], 'a pin')
  same(problemsOf(M.markRecord('hide', { space: SPACE, subject }, { now: NOW }), tid), [], 'a hide')
  ok(M.markRecord('pin', { space: SPACE, subject }).$type === USERINPUT.pin && M.markRecord('hide', { space: SPACE, subject }).$type === USERINPUT.hide, 'each its own collection')
  const lock = M.lockRecord({ subject }, { now: NOW })
  same(problemsOf(lock, tid), [], 'closed replies')
  ok(lock.lockedAt === NOW.toISOString(), 'from now')
  // An edit keeps what this app doesn't show.
  const held = { ...d, images: [{ alt: 'a' }], tags: ['bug', 'ios'], langs: ['en'] }
  const edited = M.editedDiscussion(held, { kind: 'suggestion', title: 'New title', body: '' }, { kinds: KINDS })
  same([edited.title, edited.tags, edited.images, edited.langs, edited.createdAt, edited.space, 'body' in edited], ['New title', ['suggestion', 'ios'], [{ alt: 'a' }], ['en'], d.createdAt, SPACE, false], 'an edit: the kind swapped, the other tag, the pictures and the first date kept, an emptied body gone')
  same(M.draftOf({ kind: 'bug', title: 'T', body: 'B' }), { kind: 'bug', title: 'T', body: 'B' }, 'an item as a draft')
})

await group('the form’s blockers', () => {
  const p = (d) => M.draftProblem(d, { kinds: KINDS })
  same([p({ kind: null, title: '', body: '' }), p({ kind: 'bug', title: ' ', body: '' }), p({ kind: 'bug', title: 'a'.repeat(301), body: '' }), p({ kind: 'bug', title: 'ok', body: 'a'.repeat(10001) }), p({ kind: 'bug', title: 'ok', body: '' })], ['kind', 'title', 'titleLong', 'bodyLong', null], 'in order')
  ok(p({ kind: 'nonsense', title: 'ok', body: '' }) === 'kind', 'a kind the board doesn’t have is none')
  same(['kind', 'title', 'titleLong', 'bodyLong', null].map((x) => M.sendWords(x)), ['Pick a kind', 'Add a title', 'Shorten the title', 'Shorten the details', 'Send'], 'the button says what is missing')
  ok(M.sendWords(null, { editing: true }) === 'Save', 'Save on an edit')
  same([M.replyProblem(''), M.replyProblem('  '), M.replyProblem('a'), M.replyProblem('a'.repeat(10001))], ['empty', 'empty', null, 'long'], 'a reply')
  ok(M.noteProblem('a'.repeat(1500)) === null && M.noteProblem('a'.repeat(1501)) === 'long', 'a note')
})

await group('who moderates', () => {
  const lena = person('lena').did
  const omar = person('omar').did
  const member = (repo, did, over = {}) => ({ uri: `at://${repo}/${USERINPUT.member}/3m${did.slice(-4)}`, did: repo, value: { ...M.memberRecord({ space: SPACE, did }, { now: NOW }), ...over } })
  const members = [member(FEEDBACK_OWNER_DID, lena), member(FEEDBACK_OWNER_DID, omar, { space: { uri: 'at://did:plc:other/app.userinput.space/3x', cid: 'c' } })]
  same(M.moderatorsOf(FEEDBACK_OWNER_DID, members, FEEDBACK_SPACE_URI), [FEEDBACK_OWNER_DID, lena], 'the owner, and whom the owner named for this board')
  same(M.memberRows(members, FEEDBACK_SPACE_URI).map((m) => m.did), [lena], 'a member of another board is none of this one’s')
  ok(M.roleOf(FEEDBACK_OWNER_DID, { ownerDid: FEEDBACK_OWNER_DID, moderators: [] }) === 'owner' && M.roleOf(lena, { ownerDid: FEEDBACK_OWNER_DID, moderators: [lena] }) === 'moderator' && M.roleOf(omar, { ownerDid: FEEDBACK_OWNER_DID, moderators: [lena] }) === null && M.roleOf(null, {}) === null, 'a role, or none')
})

await group('what the moderators decided', () => {
  const lena = person('lena').did
  const omar = person('omar').did
  const d = disc(ME, '3aaaaaaaaaaa2')
  const status = (did, state, at, note) => ({ uri: `at://${did}/${USERINPUT.status}/3s${at}`, did, value: M.statusRecord({ subject: d, state, note }, { now: new Date(NOW.getTime() + at * 1000) }) })
  const mark = (kind, did, n = 1) => ({ uri: `at://${did}/${kind === 'lock' ? USERINPUT.lock : kind === 'pin' ? USERINPUT.pin : USERINPUT.hide}/3k${n}`, did, value: kind === 'lock' ? M.lockRecord({ subject: d }, { now: new Date(NOW.getTime() + n * 1000) }) : M.markRecord(kind, { space: SPACE, subject: d }, { now: NOW }) })
  const raw = {
    statuses: [status(FEEDBACK_OWNER_DID, 'planned', 10, 'Soon.'), status(lena, 'in-progress', 20), status(omar, 'implemented', 30)],
    pins: [mark('pin', lena), mark('pin', omar, 2)],
    hides: [mark('hide', omar, 3)],
    locks: [mark('lock', FEEDBACK_OWNER_DID, 50), mark('lock', lena, 40)],
  }
  const mod = M.moderationOf(raw, { spaceUri: FEEDBACK_SPACE_URI, moderators: [FEEDBACK_OWNER_DID, lena] })
  same([mod.status.get(d.uri).state, mod.status.get(d.uri).by], ['in-progress', lena], 'the newest status stands, and only a moderator’s: a stranger’s later one is nothing')
  same([mod.pins.get(d.uri).length, mod.hides.has(d.uri), mod.locks.get(d.uri).length], [1, false, 2], 'a stranger’s pin and hide are nothing either')
  ok(M.lockedAtOf(mod, d.uri) === NOW.getTime() + 40 * 1000, 'replies closed from the earliest lock')
  ok(M.lockedAtOf(M.NO_MODERATION, d.uri) === null, 'open while nobody closed them')
  same([M.markChoice([], lena), M.markChoice(mod.pins.get(d.uri), lena), M.markChoice(mod.pins.get(d.uri), FEEDBACK_OWNER_DID)], ['add', 'remove', 'theirs'], 'a mark is added, taken back by who made it, or theirs')
  const early = M.moderationOf({ statuses: [status(lena, 'planned', 20), status(FEEDBACK_OWNER_DID, 'declined', 10)] }, { spaceUri: FEEDBACK_SPACE_URI, moderators: [FEEDBACK_OWNER_DID, lena] })
  ok(early.status.get(d.uri).state === 'planned', 'newest by its own date, whoever set it')
})

await group('the board’s items and views', () => {
  const tove = person('tove').did
  const kofi = person('kofi').did
  const a = disc(tove, '3aaaaaaaaaaa2', {}, new Date(NOW.getTime() - 5 * 86400e3))
  const b = disc(kofi, '3bbbbbbbbbbb2', { tags: ['suggestion'] }, new Date(NOW.getTime() - 86400e3))
  const mineIndexed = disc(ME, '3ccccccccccc2', { title: 'Stale copy' })
  const mine = disc(ME, '3ccccccccccc2', { title: 'Mine' })
  const hidden = disc(kofi, '3ddddddddddd2')
  const other = disc(kofi, '3eeeeeeeeeee2', { space: { uri: 'at://did:plc:x/app.userinput.space/3x', cid: 'c' } })
  const moderation = M.moderationOf(
    {
      statuses: [{ uri: 'at://o/s/1', did: FEEDBACK_OWNER_DID, value: M.statusRecord({ subject: a, state: 'implemented' }, { now: NOW }) }],
      pins: [{ uri: 'at://o/p/1', did: FEEDBACK_OWNER_DID, value: M.markRecord('pin', { space: SPACE, subject: b }, { now: NOW }) }],
      hides: [{ uri: 'at://o/h/1', did: FEEDBACK_OWNER_DID, value: M.markRecord('hide', { space: SPACE, subject: hidden }, { now: NOW }) }],
      locks: [],
    },
    { spaceUri: FEEDBACK_SPACE_URI, moderators: [FEEDBACK_OWNER_DID] },
  )
  const counts = { [a.uri]: { votes: 9, replies: 2 }, [b.uri]: { votes: 1, replies: 0 }, [mine.uri]: { votes: 3, replies: 1 } }
  const items = M.feedbackItems({ space: SPACE, indexed: [a, b, mineIndexed, hidden, other, a], own: [mine], me: ME, counts, voted: new Set([a.uri]), moderation, now: NOW.getTime() })
  same(items.map((i) => i.title).sort(), ['Mine', 'Title 3aaaaaaaaaaa2', 'Title 3bbbbbbbbbbb2', 'Title 3ddddddddddd2'], 'each once, your own from your own repo, another board’s left out')
  const by = Object.fromEntries(items.map((i) => [i.rkey, i]))
  same([by['3aaaaaaaaaaa2'].votes, by['3aaaaaaaaaaa2'].replies, by['3aaaaaaaaaaa2'].voted, by['3aaaaaaaaaaa2'].state, by['3bbbbbbbbbbb2'].pinned, by['3bbbbbbbbbbb2'].kindLabel, by['3ccccccccccc2'].mine, by['3ddddddddddd2'].hidden], [9, 2, true, 'implemented', true, 'Suggestion', true, true], 'counts, your vote, the status, the pin, the kind, yours, hidden')
  ok(M.feedbackItems({ space: null, indexed: [a] }).length === 0, 'no board, no items')
  const names = (view) => view.map((i) => i.rkey.slice(1, 2))
  same(names(M.boardView(items, { tab: 'top' })), ['b', 'c'], 'Top: pinned first, then by votes; the done one and the hidden one left out')
  same(names(M.boardView(items, { tab: 'top', show: 'all' })), ['b', 'a', 'c'], 'Show everything')
  same(names(M.boardView(items, { tab: 'top', show: 'implemented' })), ['a'], 'one status')
  same(names(M.boardView(items, { tab: 'top', kind: 'suggestion' })), ['b'], 'one kind')
  same(names(M.boardView(items, { tab: 'new', show: 'all' })), ['b', 'c', 'a'], 'New: pinned first, then newest')
  same(names(M.boardView(items, { tab: 'yours', kind: 'suggestion', show: 'implemented' })), ['c'], 'Yours: whatever the filters say')
  same(names(M.boardView(items, { tab: 'new', show: 'all', isModerator: true })).sort(), ['a', 'b', 'c', 'd'], 'a moderator sees the hidden one')
  ok(M.canSee(by['3ddddddddddd2'], { isModerator: false }) === false && M.canSee({ hidden: true, mine: true }, { isModerator: false }) === true, 'hidden from everyone but its author and the moderators')
  same(M.kindOptions(KINDS).map((o) => o.value), ['all', 'bug', 'suggestion', 'question'], 'Kind')
  ok(M.showOptions(items, { isModerator: false })[0].value === 'active' && M.showOptions(items, { isModerator: false }).some((o) => o.value === 'all'), 'Show: Active first, and everything')
  ok(M.heldChoice('nonsense', M.BOARD_TABS, 'top') === 'top' && M.heldChoice('new', M.BOARD_TABS, 'top') === 'new', 'an address’s word is held to the choices')
})

await group('counts this device moved', () => {
  const now = NOW.getTime()
  same(M.shownCounts({ votes: 3, replies: 1 }, null, now), { votes: 3, replies: 1 }, 'the index’s')
  same(M.shownCounts({ votes: 3, replies: 1 }, { votes: 4, replies: 1, until: now + 1000 }, now), { votes: 4, replies: 1 }, 'what was just done, for two minutes')
  same(M.shownCounts({ votes: 5, replies: 1 }, { votes: 4, replies: 1, until: now - 1 }, now), { votes: 5, replies: 1 }, 'then the index’s again')
  same(M.shownCounts(undefined, null, now), { votes: 0, replies: 0 }, 'none known')
  ok(M.COUNT_GRACE_MS === 2 * 60 * 1000, 'two minutes')
})

await group('a thread', () => {
  const lena = person('lena').did
  const kofi = person('kofi').did
  const d = disc(kofi, '3aaaaaaaaaaa2')
  const reply = (did, rkey, secs, body = 'x') => ({ uri: `at://${did}/${USERINPUT.reply}/${rkey}`, cid: 'c', did, value: M.replyRecord({ subject: d, body }, { now: new Date(NOW.getTime() + secs * 1000) }) })
  const r1 = reply(kofi, '3r1', 10)
  const r2 = reply(lena, '3r2', 20)
  const late = reply(kofi, '3r3', 90)
  const mine = reply(ME, '3r4', 30, 'Mine')
  const elsewhere = { ...reply(kofi, '3r5', 5), value: { ...reply(kofi, '3r5', 5).value, subject: { uri: 'at://x/y/z', cid: 'c' } } }
  const open = M.threadView({ subjectUri: d.uri, indexed: [r2, r1, late, elsewhere, r1], own: [mine], me: ME, moderators: [FEEDBACK_OWNER_DID, lena] })
  same(open.map((r) => r.rkey), ['3r1', '3r2', '3r4', '3r3'], 'oldest first, each once, yours from your own repo, another thread’s left out')
  same([open[1].team, open[0].team, open[2].mine], [true, false, true], 'a moderator’s is the team’s')
  const moderation = M.moderationOf(
    {
      locks: [{ uri: 'at://o/l/1', did: FEEDBACK_OWNER_DID, value: M.lockRecord({ subject: d }, { now: new Date(NOW.getTime() + 60 * 1000) }) }],
      hides: [{ uri: 'at://o/h/1', did: FEEDBACK_OWNER_DID, value: M.markRecord('hide', { space: SPACE, subject: r1 }, { now: NOW }) }],
    },
    { spaceUri: FEEDBACK_SPACE_URI, moderators: [FEEDBACK_OWNER_DID] },
  )
  same(M.threadView({ subjectUri: d.uri, indexed: [r1, r2, late], own: [mine], me: ME, moderation, moderators: [FEEDBACK_OWNER_DID] }).map((r) => r.rkey), ['3r2', '3r4'], 'one written after replies closed isn’t shown, nor a hidden one')
  const seen = M.threadView({ subjectUri: d.uri, indexed: [r1, r2], own: [], me: ME, moderation, moderators: [FEEDBACK_OWNER_DID], isModerator: true })
  same([seen.map((r) => r.rkey), seen[0].hidden], [['3r1', '3r2'], true], 'a moderator sees the hidden one, marked')
})

await group('the words', () => {
  same([M.voteWords(0), M.voteWords(1), M.voteWords(12)], ['0 votes', '1 vote', '12 votes'], 'votes')
  same([M.replyWords(0), M.replyWords(1), M.replyWords(3)], ['', '1 reply', '3 replies'], 'replies, and none said for none')
  same([M.authorWords({ mine: true }, null), M.authorWords({ mine: false }, { displayName: 'Tove Lind', handle: 'tove.test' }), M.authorWords({ mine: false }, { handle: 'tove.test' }), M.authorWords({ mine: false }, null)], ['You', 'Tove Lind', '@tove.test', 'Someone'], 'who sent it')
  ok(/^Vote for /.test(M.voteLabel({ title: 'T', votes: 2, voted: false })) && /^Take back your vote/.test(M.voteLabel({ title: 'T', votes: 3, voted: true })), 'the vote button’s name says what a press does')
  same([M.writeWords({ code: 'OFFLINE' }, 'x'), M.writeWords({ code: 'SCOPE_MISSING' }, 'x'), M.writeWords({ code: 'OAUTH_SESSION_MISSING' }, 'x'), M.writeWords(new Error('boom'), 'Fallback.')], ['You’re offline. Try that again when you’re back online.', 'Allow feedback first, then try once more.', 'Sign in again first, then try once more.', 'Fallback.'], 'why a write failed')
  const flat = (o) => Object.values(o).flatMap((v) => (typeof v === 'string' ? [v] : flat(v)))
  const words = flat(M.FEEDBACK_COPY)
  ok(words.length > 60 && words.every((w) => !/—|\.\.\.|atproto|AT Protocol|PDS|lexicon/i.test(w)), 'no em dash, no three dots, no protocol words on screen')
  ok(M.FEEDBACK_COPY.public.includes('public') && M.FEEDBACK_COPY.allow.line.includes('public'), 'the form and the allow sheet say it is public')
  const palette = read('src/utils/palette.js')
  ok(/key: 'feedback', title: 'Feedback'/.test(palette) && /id: 'do:feedback', title: 'Send feedback'/.test(palette), 'Search and commands goes there, and sends some')
})

// ---- the store, over the fake hosts ------------------------------------------------

const key = (row) => row.uri.split('/').pop()
function makeLive(did, own = []) {
  const cols = new Map()
  let seq = 0
  const col = (c) => cols.get(c) || cols.set(c, new Map()).get(c)
  const api = {
    list: (c) => [...col(c).values()],
    put(c, rkey, value) {
      const row = { uri: `at://${did}/${c}/${rkey}`, cid: `bafylive${++seq}`, value }
      col(c).set(rkey, row)
      return row
    },
    del: (c, rkey) => col(c).delete(rkey),
  }
  for (const o of own) api.put(o.collection, o.rkey, o.value)
  return api
}

// One account's world: the fixture for `mode`, its live repo, the hosts, and
// what was written and asked.
function makeWorld(mode, { did = ME } = {}) {
  const fb = buildFeedbackFixture({ did, handle: 'me.test', displayName: 'Me' }, NOW, mode)
  const live = makeLive(did, fb.own)
  const net = makeFeedbackNet({ fb, liveRepo: live, did })
  const w = { fb, live, net, did, writes: [], requests: [], failWrites: null, down: new Set() }
  w.agent = {
    com: {
      atproto: {
        repo: {
          async listRecords({ collection, limit = 50, cursor }) {
            if (w.down.has('own')) throw new Error('own host down')
            const sorted = live.list(collection).sort((a, b) => (key(a) < key(b) ? 1 : -1))
            const from = cursor ? sorted.filter((r) => key(r) < cursor) : sorted
            const page = from.slice(0, limit)
            return { data: { records: page.map((r) => ({ ...r })), ...(from.length > limit ? { cursor: key(page[page.length - 1]) } : {}) } }
          },
          async putRecord({ repo, collection, rkey, record }) {
            if (w.failWrites) throw Object.assign(new Error('refused'), w.failWrites)
            w.writes.push({ op: 'put', repo, collection, rkey, record })
            const row = live.put(collection, rkey, record)
            return { data: { uri: row.uri, cid: row.cid } }
          },
          async deleteRecord({ repo, collection, rkey }) {
            if (w.failWrites) throw Object.assign(new Error('refused'), w.failWrites)
            w.writes.push({ op: 'delete', repo, collection, rkey })
            live.del(collection, rkey)
            return { data: {} }
          },
        },
      },
    },
  }
  const ask = (url) => {
    const u = new URL(url)
    if (w.down.has(u.host)) return { status: 502, body: JSON.stringify({ error: 'Down' }) }
    return net.handle(u, 'fetch') || { status: 404, body: '{}' }
  }
  // Someone else's host, as utils/didResolver.js reads it.
  w.pds = async (method, params) => {
    const q = new URLSearchParams(Object.entries(params).filter(([, v]) => v != null).map(([k, v]) => [k, String(v)]))
    const a = ask(`${FEEDBACK_PDS}/xrpc/${method}?${q}`)
    const body = JSON.parse(a.body)
    if (a.status !== 200) throw Object.assign(new Error(body.message || 'failed'), { status: a.status, code: body.error })
    return body
  }
  w.fetch = async (url, init = {}) => {
    const u = new URL(url)
    w.requests.push({ host: u.host, path: u.pathname, url: String(url), init })
    const a = ask(url)
    return new Response(a.body, { status: a.status, headers: { 'content-type': 'application/json' } })
  }
  return w
}

let esbuild = null
try {
  esbuild = await import('esbuild')
} catch {
  console.log('the store over fake hosts  (skipped: esbuild is not installed)')
}

if (esbuild) {
  const G = (globalThis.__fb = { world: null, mayWrite: true })
  globalThis.fetch = (url, init) => G.world.fetch(url, init)
  const stub = {
    'src/state/trackerStore.js': 'export const networkAccount = () => (globalThis.__fb.world && !globalThis.__fb.signedOut ? { did: globalThis.__fb.world.did, agent: globalThis.__fb.world.agent } : null)',
    'src/state/deletionStore.js': 'export const mayWrite = () => globalThis.__fb.mayWrite !== false',
    'src/services/ownRepo.js': 'export const ownReads = (agent) => agent',
    'src/utils/didResolver.js': `const pds = (...a) => globalThis.__fb.world.pds(...a)
export const fromTheirHost = (did, fn) => fn('${FEEDBACK_PDS}')
export const listRecordsFromPds = (host, did, collection, { cursor, limit } = {}) => pds('com.atproto.repo.listRecords', { repo: did, collection, cursor, limit })
export const getRecordFromPds = (did, collection, rkey) => pds('com.atproto.repo.getRecord', { repo: did, collection, rkey })`,
  }
  const abs = Object.fromEntries(Object.entries(stub).map(([k, v]) => [path.join(ROOT, k), v]))
  const out = await esbuild.build({
    entryPoints: [path.join(ROOT, 'src/state/feedbackStore.js')],
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    logLevel: 'silent',
    plugins: [
      {
        name: 'feedback-stubs',
        setup(build) {
          build.onResolve({ filter: /^react$/ }, () => ({ path: 'react', namespace: 'custom' }))
          build.onResolve({ filter: /^\./ }, async (args) => {
            if (args.pluginData?.skip) return undefined
            const r = await build.resolve(args.path, { resolveDir: args.resolveDir, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
            return abs[r.path] != null ? { path: r.path, namespace: 'custom' } : r
          })
          build.onLoad({ filter: /.*/, namespace: 'custom' }, (a) => ({ contents: a.path === 'react' ? 'export const useSyncExternalStore = (_, get) => get()' : abs[a.path], loader: 'js' }))
        },
      },
    ],
  })
  const code = out.outputFiles[0].text
  let round = 0
  // A store of its own for each case, over `mode`'s world.
  const start = async (mode, opts) => {
    G.world = makeWorld(mode, opts)
    G.mayWrite = true
    G.signedOut = false
    const S = await import(`data:text/javascript;base64,${Buffer.from(`${code}\n// ${++round}`).toString('base64')}`)
    const board = () => M.boardOf(S.getFeedbackState(), { me: G.world.did, ownerDid: FEEDBACK_OWNER_DID })
    const item = (id) => board().items.find((i) => i.uri === G.world.fb.items[id].uri)
    return { S, w: G.world, board, item, uri: (id) => G.world.fb.items[id].uri }
  }
  const INDEX = new URL(FEEDBACK_INDEX_URL).host
  const CACHE = new URL(FEEDBACK_RECORDS_URL).host

  await group('the board, read as one of the people', async () => {
    const { S, w, board, item, uri } = await start('open')
    // What must count for nothing: a stranger's status and a stranger naming themselves a moderator.
    const tove = person('tove').did
    const sunday = w.fb.repos[tove][USERINPUT.discussion].find((r) => r.uri === uri('sunday'))
    ;(w.fb.repos[tove][USERINPUT.status] ??= []).push({ uri: `at://${tove}/${USERINPUT.status}/3zzzzzzzzzzz2`, cid: 'c', value: M.statusRecord({ subject: sunday, state: 'implemented' }, { now: NOW }) })
    ;(w.fb.repos[tove][USERINPUT.member] ??= []).push({ uri: `at://${tove}/${USERINPUT.member}/3zzzzzzzzzzy2`, cid: 'c', value: M.memberRecord({ space: SPACE, did: tove }, { now: NOW }) })
    const read = await S.loadFeedback()
    ok(read.status === 'ready' && read.space?.uri === FEEDBACK_SPACE_URI && read.loadedAt > 0 && read.partial === false, 'ready, with the board’s record')
    const b = board()
    same([b.role, b.moderators], [null, [FEEDBACK_OWNER_DID, person('lena').did]], 'nobody to it; the owner and whom the owner named moderate')
    same(b.items.length, 9, 'nine pieces of feedback')
    same(b.items.filter((i) => i.mine).map((i) => i.title), ['A photo didn’t upload on a slow connection'], 'your own, once, from your own repo')
    same([item('sunday').votes, item('sunday').replies, item('sunday').voted, item('sunday').state, item('sunday').pinned], [6, 1, true, 'planned', true], 'votes, replies, your vote, the owner’s status and pin: a stranger’s status counts for nothing')
    same([item('clock').state, item('clock').status.by, item('project').locked, item('project').state, item('spam').hidden, item('picture').state, item('picture').status], ['under-review', person('lena').did, true, 'closed', true, 'open', null], 'a moderator’s status, closed replies, a hidden one, and open with no status')
    same(M.boardView(b.items, { tab: 'top' }).map((i) => i.title), ['Let a week start on Sunday', 'An Apple Watch app', 'The running clock stops when the phone locks', 'A photo didn’t upload on a slow connection', 'Save a tracker’s chart as a picture', 'A streak ended after a flight across time zones'], 'Top, as the board draws it')
    ok(!w.requests.some((r) => r.url.includes(encodeURIComponent(w.did)) && r.host === CACHE), 'the cache is never asked for your own records')
    ok(w.requests.every((r) => [INDEX, CACHE].includes(r.host)) && w.requests.every((r) => !r.init?.method || r.init.method === 'GET') && w.requests.every((r) => !r.init?.headers?.Authorization && !r.init?.credentials), 'the index and the cache get plain reads: nothing of the session')
    const asked = w.requests.length
    await S.loadFeedback()
    ok(w.requests.length === asked, 'a second look reads nothing again')
    await S.loadFeedback({ force: true })
    ok(w.requests.length > asked && S.getFeedbackState().status === 'ready', 'until asked to')
    // A thread.
    const t = await S.loadThread(uri('clock'))
    same([t.status, t.records.length, t.partial], ['ready', 2, false], 'a thread’s replies')
    same(M.threadOf(S.getFeedbackState(), board(), uri('clock'), { me: w.did }).map((r) => [r.did === FEEDBACK_OWNER_DID ? 'owner' : 'kofi', r.team]), [['owner', true], ['kofi', false]], 'oldest first, the owner’s marked')
    same(M.threadOf(S.getFeedbackState(), board(), uri('sunday'), { me: w.did }).map((r) => [r.mine, r.body]), [[true, 'Monday works for me, but a choice would be good.']], 'your own reply, before the thread is read')
  })

  await group('a vote', async () => {
    const { S, w, item, uri } = await start('open')
    await S.loadFeedback()
    const before = item('watch').votes
    const press = S.toggleVote(uri('watch'))
    same([item('watch').voted, item('watch').votes], [true, before + 1], 'shown at once')
    const again = await S.toggleVote(uri('watch'))
    ok(again.ok && again.ignored === true, 'a second press while it is on its way is ignored')
    const res = await press
    ok(res.ok && res.voted === true, 'written')
    const put = w.writes.at(-1)
    same([put.op, put.collection, put.rkey, put.record.subject.uri], ['put', USERINPUT.upvote, uri('watch').split('/').pop(), uri('watch')], 'under the subject’s own key, so one person has one')
    same(problemsOf(put.record, put.rkey), [], 'a record the lexicon takes')
    const back = await S.toggleVote(uri('watch'))
    same([back.ok, back.voted, item('watch').voted, item('watch').votes, w.writes.at(-1).op], [true, false, false, before, 'delete'], 'taken back')
    w.failWrites = { status: 500 }
    const failed = await S.toggleVote(uri('watch'))
    same([failed.ok, item('watch').voted, item('watch').votes], [false, false, before], 'a vote that didn’t save is put back')
    w.failWrites = null
    const unread = await S.toggleVote('at://did:plc:nobody/app.userinput.discussion/3nonexistent2')
    ok(unread.ok === false && w.writes.every((x) => x.rkey !== '3nonexistent2'), 'never for something the board hasn’t read')
  })

  await group('sending, editing and deleting feedback', async () => {
    const { S, w, board } = await start('open')
    await S.loadFeedback()
    const n = w.writes.length
    const res = await S.sendFeedback({ kind: 'suggestion', title: ' A dark icon ', body: 'For the home screen.' })
    ok(res.ok && M.uriParts(res.uri)?.did === w.did, 'sent')
    const [d, v] = w.writes.slice(n)
    same([d.collection, v.collection, d.rkey === v.rkey, TID.test(d.rkey), d.repo], [USERINPUT.discussion, USERINPUT.upvote, true, true, w.did], 'the feedback, then your own vote for it under the same key, in your own repo')
    same([problemsOf(d.record, d.rkey), problemsOf(v.record, v.rkey)], [[], []], 'both records the lexicons take')
    same([d.record.title, d.record.tags, d.record.space.uri], ['A dark icon', ['suggestion'], FEEDBACK_SPACE_URI], 'as typed, on this board')
    const it = board().items.find((i) => i.uri === res.uri)
    same([it.mine, it.votes, it.voted, it.state, M.boardView(board().items, { tab: 'yours' })[0].uri === res.uri], [true, 1, true, 'open', true], 'on the board at once, first of yours, with your vote')
    const saved = await S.saveFeedback(res.uri, { kind: 'bug', title: 'A dark icon', body: '' })
    const e = w.writes.at(-1)
    same([saved.ok, e.rkey, e.record.tags, 'body' in e.record, e.record.createdAt === d.record.createdAt, board().items.find((i) => i.uri === res.uri).kind], [true, d.rkey, ['bug'], false, true, 'bug'], 'an edit: the same key, the first date kept')
    const notMine = await S.saveFeedback(w.fb.items.clock.uri, { kind: 'bug', title: 'Mine now', body: '' })
    ok(notMine.ok === false && w.writes.at(-1) === e, 'never someone else’s')
    const gone = await S.deleteFeedback(res.uri)
    same([gone.ok, w.writes.slice(-2).map((x) => [x.op, x.collection]), board().items.some((i) => i.uri === res.uri)], [true, [['delete', USERINPUT.discussion], ['delete', USERINPUT.upvote]], false], 'deleted, with your vote for it')
  })

  await group('a reply', async () => {
    const { S, w, board, item, uri } = await start('open')
    await S.loadFeedback()
    await S.loadThread(uri('clock'))
    const res = await S.sendReply(uri('clock'), ' Same on a Pixel. ')
    const put = w.writes.at(-1)
    same([res.ok, put.collection, put.record.body, put.record.subject.uri, problemsOf(put.record, put.rkey)], [true, USERINPUT.reply, 'Same on a Pixel.', uri('clock'), []], 'written, about the feedback by its version')
    const thread = () => M.threadOf(S.getFeedbackState(), board(), uri('clock'), { me: w.did })
    same([thread().length, thread().at(-1).mine, item('clock').replies], [3, true, 3], 'in the thread, and counted, at once')
    const del = await S.deleteReply(res.uri)
    same([del.ok, del.record.uri, thread().length, item('clock').replies], [true, res.uri, 2, 2], 'deleted')
    const back = await S.restoreReply(del.record)
    const again = w.writes.at(-1)
    same([back.ok, again.op, again.rkey, again.record.createdAt === put.record.createdAt, thread().length], [true, 'put', put.rkey, true, 3], 'Undo: the same record at the same key')
    const theirs = await S.deleteReply(thread()[0].uri)
    ok(theirs.ok === false, 'never someone else’s reply')
  })

  await group('a moderator’s tools, and who has them', async () => {
    const plain = await start('open')
    await plain.S.loadFeedback()
    const n = plain.w.writes.length
    const refused = await plain.S.setStatus(plain.uri('zones'), 'planned')
    const refusedMark = await plain.S.setMark('hide', plain.uri('zones'), true)
    same([refused.ok, refused.error?.code, refusedMark.error?.code, plain.w.writes.length], [false, 'NOT_MODERATOR', 'NOT_MODERATOR', n], 'someone who doesn’t moderate writes nothing')
    const notOwner = await plain.S.addModerator(person('omar').did)
    same([notOwner.ok, notOwner.error?.code, (await plain.S.setUpBoard()).error?.code], [false, 'NOT_OWNER', 'NOT_OWNER'], 'nor names a moderator, nor makes the board')

    const { S, w, board, item, uri } = await start('moderator')
    await S.loadFeedback()
    ok(board().role === 'moderator', 'named by the owner: a moderator')
    const set = await S.setStatus(uri('zones'), 'planned', ' Next month. ')
    const put = w.writes.at(-1)
    same([set.ok, put.collection, put.record.state, put.record.note, problemsOf(put.record, put.rkey), item('zones').state, item('zones').status.by], [true, USERINPUT.status, 'planned', 'Next month.', [], 'planned', w.did], 'a status, shown at once')
    const undone = await S.takeBackStatus(set.uri)
    same([undone.ok, w.writes.at(-1).op, item('zones').state], [true, 'delete', 'open'], 'Undo: the record deleted, the one before stands')
    const over = await S.setStatus(uri('sunday'), 'in-progress')
    ok(over.ok && item('sunday').state === 'in-progress', 'over the owner’s, since it is newer')
    await S.takeBackStatus(over.uri)
    ok(item('sunday').state === 'planned', 'and the owner’s stands again')
    for (const [kind, collection, field] of [['pin', USERINPUT.pin, 'pinned'], ['hide', USERINPUT.hide, 'hidden'], ['lock', USERINPUT.lock, 'locked']]) {
      const on = await S.setMark(kind, uri('zones'), true)
      const rec = w.writes.at(-1)
      same([on.ok, rec.collection, problemsOf(rec.record, rec.rkey), item('zones')[field]], [true, collection, [], true], `${kind}: written and shown`)
      const off = await S.setMark(kind, uri('zones'), false)
      same([off.ok, w.writes.at(-1).op, item('zones')[field]], [true, 'delete', false], `${kind}: taken back`)
    }
    const n2 = w.writes.length
    await S.setMark('pin', uri('sunday'), false)
    same([w.writes.length, item('sunday').pinned, M.markChoice(board().moderation.pins.get(uri('sunday')), w.did)], [n2, true, 'theirs'], 'the owner’s pin is the owner’s to take back')
    // A reply can be hidden once its thread is read.
    await S.loadThread(uri('clock'))
    const reply = M.threadOf(S.getFeedbackState(), board(), uri('clock'), { me: w.did })[1]
    const hid = await S.setMark('hide', reply.uri, true)
    ok(hid.ok && w.writes.at(-1).record.subject.uri === reply.uri && M.threadOf(S.getFeedbackState(), board(), uri('clock'), { me: w.did }).find((r) => r.uri === reply.uri).hidden === true, 'a reply hidden')
  })

  await group('the owner: making the board, naming moderators', async () => {
    const { S, w, board } = await start('setup', { did: FEEDBACK_OWNER_DID })
    const first = await S.loadFeedback()
    same([first.status, first.space, board().role], ['ready', null, 'owner'], 'read, and not made yet')
    const unsent = await S.sendFeedback({ kind: 'bug', title: 'x', body: '' })
    ok(unsent.ok === false && w.writes.length === 0, 'nothing is sent to a board that isn’t there')
    const made = await S.setUpBoard()
    const put = w.writes[0]
    same([made.ok, put.collection, put.rkey, problemsOf(put.record, put.rkey), put.record.name, S.getFeedbackState().space?.uri], [true, USERINPUT.space, FEEDBACK_SPACE_RKEY, [], 'Ethogram', FEEDBACK_SPACE_URI], 'Set up feedback: the board’s record at its fixed key')
    const lena = person('lena').did
    const added = await S.addModerator(lena)
    const m = w.writes.at(-1)
    same([added.ok, m.collection, m.record.subject, m.record.role, problemsOf(m.record, m.rkey), board().moderators, board().members.map((x) => x.did)], [true, USERINPUT.member, lena, 'moderator', [], [FEEDBACK_OWNER_DID, lena], [lena]], 'a moderator named')
    await new Promise((r) => setTimeout(r, 20))
    const removed = await S.removeModerator(lena)
    same([removed.ok, w.writes.at(-1).op, board().moderators], [true, 'delete', [FEEDBACK_OWNER_DID]], 'and taken back')
    const sent = await S.sendFeedback({ kind: 'question', title: 'The first one', body: '' })
    ok(sent.ok && board().items.length === 1, 'the board takes feedback')
  })

  await group('a failed read is never an empty board', async () => {
    const closed = await start('closed')
    const c = await closed.S.loadFeedback()
    same([c.status, c.space], ['ready', null], 'no board: known, from its owner’s host saying so')

    const { S, w, board } = await start('error')
    const e = await S.loadFeedback()
    same([e.status, e.space, board().items.length], ['error', undefined, 0], 'the owner’s host down: an error, the board not known')
    ok((await S.sendFeedback({ kind: 'bug', title: 'x', body: '' })).ok === false, 'and nothing sent')

    const part = await start('partial')
    const p = await part.S.loadFeedback()
    const kofi = person('kofi').did
    same([p.status, p.partial, part.board().items.some((i) => i.did === kofi), part.board().items.length], ['ready', true, false, 7], 'the cache failing for one person: said, with the rest')

    const idx = await start('open')
    idx.w.down.add(INDEX)
    const x = await idx.S.loadFeedback()
    same([x.status, idx.board().items.length], ['error', 0], 'the index down on a first read: an error, not your own few as the whole board')
    idx.w.down.clear()
    const y = await idx.S.loadFeedback({ force: true })
    same([y.status, idx.board().items.length], ['ready', 9], 'Try again')
    idx.w.down.add(INDEX)
    const z = await idx.S.loadFeedback({ force: true })
    same([z.status, idx.board().items.length, z.partial], ['ready', 9, true], 'down on a later read: what was read stays, and it says some didn’t load')

    const t = await start('open')
    await t.S.loadFeedback()
    t.w.down.add(INDEX)
    const th = await t.S.loadThread(t.uri('clock'))
    ok(th.status === 'error' && !th.records, 'a thread that didn’t load is an error, never no replies')

    const cold = await start('open')
    await cold.S.loadFeedback()
    await cold.S.loadFeedbackItem(person('kofi').did, '3nonexistent22')
    same(cold.S.getFeedbackState().extra[M.feedbackUri(person('kofi').did, '3nonexistent22')]?.status, 'missing', 'a page opened on no such feedback: its author’s host says so')
  })

  await group('no account, another account, an account being deleted', async () => {
    const { S, w, board } = await start('open')
    G.signedOut = true
    same([await S.loadFeedback(), (await S.toggleVote(w.fb.items.watch.uri)).error?.code, w.requests.length, w.writes.length], [null, 'OAUTH_SESSION_MISSING', 0, 0], 'signed out: nothing read, nothing written')
    G.signedOut = false
    await S.loadFeedback()
    ok(board().items.length === 9, 'signed in: the board')
    G.mayWrite = false
    const n = w.requests.length
    const refused = await S.sendFeedback({ kind: 'bug', title: 'x', body: '' })
    same([refused.ok, w.writes.length, await S.loadFeedback({ force: true }), w.requests.length], [false, 0, null, n], 'an account being deleted: nothing written, nothing read (deletionStore.js#mayWrite)')
    G.mayWrite = true
    // Another account in the same page: what the first read is let go.
    const first = w.did
    const other = makeWorld('moderator', { did: 'did:plc:check7feedback7other' })
    G.world = other
    await S.loadFeedback()
    ok(M.boardOf(S.getFeedbackState(), { me: other.did, ownerDid: FEEDBACK_OWNER_DID }).role === 'moderator' && S.getFeedbackState().status === 'ready', 'another account reads its own')
    G.world = w
    ok(S.getFeedbackState().status === 'idle' && first === w.did, 'and the first account’s read was let go: nothing of one account is shown to another')
  })
}

// ---- where the code is --------------------------------------------------------------

await group('the rules on the files', () => {
  const store = read('src/state/feedbackStore.js')
  const service = read('src/services/feedbackService.js')
  const model = read('src/utils/feedback.js')
  ok(!/\$type/.test(store) && !/\$type/.test(service), 'records are built only by utils/feedback.js (rule 25)')
  ok(!/putRecord|deleteRecord|createRecord|applyWrites/.test(store) && /putRecord/.test(service) && /deleteRecord/.test(service), 'and written only by services/feedbackService.js')
  ok(!/outbox|enqueue/i.test(store.replace(/\/\/.*$/gm, '').replace(/\/\*[\s\S]*?\*\//g, '')), 'never through the outbox')
  ok(!/localStorage|sessionStorage|indexedDB/.test(store + service + model), 'nothing is kept on the device')
  same([...model.matchAll(/^import .* from '([^']+)'$/gm)].map((m) => m[1]), ['../constants/feedback.js', './graphemes.js'], 'the model imports the constants and how characters are counted, and nothing else')
  ok(/mayWrite/.test(store), 'the store asks deletionStore.js#mayWrite (rule 17)')
  // The shell never loads the board: every way in is lazy.
  const eager = ['src/app/AppRoot.jsx', 'src/app/Shell.jsx', 'src/app/nav.js', 'src/app/overlays.js', 'src/app/routes.jsx', 'src/hooks/useAuth.js', 'src/services/accountDeletionService.js', 'src/screens/settings/SettingsRows.jsx']
  for (const f of eager) ok(!/from '[^']*(feedbackStore|feedbackService|utils\/feedback|hooks\/useFeedback|screens\/feedback)/.test(read(f)), `${f} imports none of it`)
  ok(/lazy\(\(\) => loadChunk\(\(\) => import\('\.\.\/screens\/feedback\/FeedbackSheet\.jsx'\)\)\)/.test(read('src/app/OverlayHost.jsx')), 'the form is a lazy overlay, asked for again when its file didn’t come')
  ok(/Feedback: \(\) => import\('\.\.\/screens\/feedback\/Feedback\.jsx'\)/.test(read('src/app/screens.jsx')) && /FeedbackItem: \(\) => import\('\.\.\/screens\/feedback\/FeedbackItem\.jsx'\)/.test(read('src/app/screens.jsx')), 'and both screens are lazy')
  // The form leads to the board, and keeps what was typed only in memory and only for the account that typed it.
  const form = read('src/screens/feedback/FeedbackSheet.jsx')
  ok(/!uri && pathname !== FEEDBACK_PATH && \(\s*<ListRow/.test(form) && /go\(FEEDBACK_PATH, \{ state: fromHere\(\) \}\)/.test(form), 'the form leads to the board by a row with a chevron, but not from the board or an edit')
  ok(M.BOARD_TABS.some((t) => t.value === 'yours') && /What you sent/.test(M.FEEDBACK_COPY.form.boardLine), 'and the board has what its words promise: your own, under Yours')
  ok(/kept\.me === fb\.me/.test(form) && !/localStorage|sessionStorage/.test(form), 'and what was typed waits for the same account, in memory')
  // The harness's modes are the ones its help and README name.
  const help = read('scripts/preview/shoot.mjs')
  ok(FEEDBACK_MODES.every((m) => help.includes(m)), 'the harness’s help names every --feedback mode')
  // The policy says it.
  const legal = read('src/constants/legal.js')
  ok(/\*\*Feedback:\*\*[^\n]*public records/.test(legal) && /\*\*Microcosm:\*\*[^\n]*IP address/.test(legal) && /send feedback, vote or reply/.test(legal), 'the privacy policy says what is saved, who is asked, and that sign-in doesn’t ask for it')
})

console.log(`\n${checks - failures}/${checks} checks passed`)
process.exit(failures ? 1 : 0)
