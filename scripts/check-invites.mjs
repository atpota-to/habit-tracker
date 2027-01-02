#!/usr/bin/env node
/**
 * check-invites: inviting friends, as the app says it (D-72).
 *
 *   the answer      what the supporter status's `invites` may be read as, and
 *                   that the numbers in it are the server's (backend/lib/invites.js)
 *   the words       the offer, the next step, how far along, what was earned,
 *                   a friend's state, at every point on the way
 *   the card        its places: who counts, who is on the way, the empty ones
 *   the news        what a new answer is worth saying, and once
 *   the targets     what an invite can be to: never in a space, never ended,
 *                   never a group or a challenge the link's reader can't join
 *   being invited   the strip's words, when a new account is asked
 *   one promise     no screen writes the numbers itself
 *
 *   node scripts/check-invites.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'UTC'

import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import * as REWARD from '../src/utils/invites.js'
import * as TARGETS from '../src/utils/inviteTargets.js'
import * as SERVER from '../backend/lib/invites.js'
import { cleanReading } from '../src/utils/limits.js'

const I = { ...REWARD, ...TARGETS }
const ROOT = path.dirname(path.dirname(fileURLToPath(import.meta.url)))
const ME = 'did:plc:me'
const [MIRA, JONAS, SAM] = ['did:plc:mira', 'did:plc:jonas', 'did:plc:sam']

let failures = 0
function ok(cond, what) {
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}
const eq = (a, b, what) => ok(JSON.stringify(a) === JSON.stringify(b), `${what}: expected ${JSON.stringify(b)}, got ${JSON.stringify(a)}`)
async function group(name, fn) {
  const before = failures
  try {
    await fn()
  } catch (e) {
    ok(false, `threw ${e?.stack || e}`)
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}

/** An answer as the backend sends it, `counted` friends along. */
const answer = (counted, more = {}) => ({ steps: SERVER.STEPS, days: SERVER.DAYS, joined: counted, counted, given: null, until: null, waiting: null, granted: false, friends: [], ...more })
const at = (counted, more) => I.cleanInvites(answer(counted, more))

await group('the answer: the server’s numbers, and nothing promised without one', () => {
  eq(SERVER.STEPS, [{ friends: 3, months: 3 }, { friends: 10, months: 12 }], 'the owner’s decision (D-72)')
  eq(at(0), { steps: SERVER.STEPS, days: 3, joined: 0, counted: 0, given: null, waiting: null, granted: false, until: null, friends: [] }, 'nobody yet')
  for (const bad of [null, undefined, 'x', {}, answer(0, { steps: [] }), answer(0, { steps: null }), answer(-1), answer(1.5), answer(0, { days: 0 }), answer(0, { steps: [{ friends: 0, months: 3 }] })]) eq(I.cleanInvites(bad), null, `no offer: ${JSON.stringify(bad)}`)
  eq(at(2, { joined: 1 }).joined, 2, 'whoever counts has joined')
  eq(at(1, { friends: [{ did: MIRA, state: 'counted' }, { did: JONAS, state: 'odd' }, { state: 'started' }, null] }).friends, [{ did: MIRA, state: 'counted' }], 'only friends it knows how to say')
  eq(I.cleanInvites(answer(0, { steps: [...SERVER.STEPS].reverse() })).steps, SERVER.STEPS, 'in order')
  for (const fn of ['laterWords', 'nextWords', 'progressWords', 'ruleWords', 'earnedWords', 'inviteRowWord', 'supportInviteWords']) eq(I[fn](null), '', `${fn} says nothing without an answer`)
  eq([I.nextInviteStep(null), I.inviteMark(null), I.inviteNews(null, null)], [null, null, ''], 'and nothing else does')
})

await group('the words: every point on the way', () => {
  eq([1, 3, 12, 18, 24].map(I.lengthWords), ['a month', '3 months', 'a year', '18 months', '2 years'], 'how long')
  eq([0, 2, 3].map((n) => I.laterWords(at(n))), ['Bring 10 and it’s a year.', 'Bring 10 and it’s a year.', ''], 'what is beyond the next step')
  eq([0, 1, 3].map((n) => I.nextWords(at(n), { kept: true })), ['Bring 3 friends and you earn 3 months as a supporter, kept for when your support ends.', '2 more and you earn 3 months as a supporter, kept for when your support ends.', '7 more and it’s a year, kept for when your support ends.'], 'for someone who pays')
  const along = [0, 1, 2].map((n) => [I.nextWords(at(n)), I.progressWords(at(n))])
  eq(along, [
    ['Bring 3 friends and you’re a supporter for 3 months.', ''],
    ['2 more and you’re a supporter for 3 months.', '1 of 3 friends'],
    ['1 more and you’re a supporter for 3 months.', '2 of 3 friends'],
  ], 'to the first step')
  const until = '2027-04-02T10:00:00.000Z'
  const three = at(3, { given: 3, until })
  eq([I.nextWords(three), I.progressWords(three)], ['7 more and it’s a year.', '3 of 10 friends'], 'to the second')
  eq(I.earnedWords(three, 'en-GB'), 'You’re a supporter until 2 April 2027, for bringing 3 friends.', 'what was earned')
  const ten = at(10, { given: 10, until: '2028-01-02T10:00:00.000Z' })
  eq([I.nextInviteStep(ten), I.nextWords(ten), I.progressWords(ten), I.inviteRowWord(ten)], [null, '', '', '10 friends here'], 'all of it')
  const waits = at(3, { waiting: 3 })
  eq(I.earnedWords(waits), 'You’ve earned 3 months as a supporter. It starts when the support you have now ends.', 'kept for later')
  eq(I.nextWords(waits), '7 more and it’s a year.', 'and the next step is the next one')
  // A friend who left: the step stays given, and the next is counted from who is still here.
  eq(I.nextInviteStep(at(2, { given: 3, until })), { friends: 10, months: 12, left: 8 }, 'a step given is never asked for again')
  eq([0, 1, 3].map((n) => I.inviteRowWord(at(n))), ['', '1 of 3 friends', '3 of 10 friends'], 'Settings’ row')
  eq([I.supportInviteWords(at(0)), I.supportInviteWords(three), I.supportInviteWords(ten)], ['Or bring 3 friends for 3 months free', 'Or bring 10 friends for a free year', ''], 'the Support sheet’s other way in')
  eq(['counted', 'started', 'before'].map((x) => I.friendStateWords(x, at(0))), ['Counts', 'Not yet: 3 days of logging', 'Was already here'], 'a friend’s state')
  const rule = I.ruleWords(at(0))
  for (const word of ['said you invited them', 'made a tracker', '3 days', 'new to Ethogram', 'private space']) ok(rule.includes(word), `the rule names “${word}”`)
  for (const w of [I.nextWords(at(0)), I.laterWords(at(0)), rule, I.earnedWords(three), I.earnedWords(waits), I.supportInviteWords(at(0))]) ok(!/—|'|!/.test(w), `house style: ${w}`)
})

await group('the card: who counts, who is on the way, the places left', () => {
  const some = at(1, { joined: 3, friends: [{ did: JONAS, state: 'started' }, { did: MIRA, state: 'counted' }, { did: SAM, state: 'before' }] })
  eq(I.inviteCard(some), { line: '2 more and you’re a supporter for 3 months.', count: '1 of 3 friends', slots: [{ state: 'counted', did: MIRA }, { state: 'started', did: JONAS }, { state: 'open', did: null }] }, 'one counts, one is on the way')
  eq(I.inviteCard(at(1)).slots[0], { state: 'counted', did: null }, 'one who deleted their data still counts, and is nobody')
  const many = at(2, { friends: ['a', 'b', 'c', 'd'].map((x) => ({ did: `did:plc:${x}`, state: 'started' })) })
  eq(I.inviteCard(many).slots.map((x) => x.state), ['counted', 'counted', 'started'], 'never more places than the step has')
  eq(I.inviteCard(at(3, { given: 3 })).slots.length, 10, 'the next step’s places')
  eq(I.inviteCard(at(10, { given: 10 })), null, 'nothing left to earn, no card')
  eq(I.inviteCard(null), { line: 'Send a link to the app, a challenge or a group.', count: '', slots: [] }, 'no answer: an invitation, and no promise')
})

await group('the news: said once, and never on a new phone', () => {
  const mark = (n, given = 0) => ({ counted: n, given })
  eq(I.inviteMark(at(3, { given: 3 })), mark(3, 3), 'what is kept')
  eq(I.inviteNews(mark(0), at(1)), 'A friend you invited counts now. 2 more and you’re a supporter for 3 months.', 'one more')
  eq(I.inviteNews(mark(0), at(2)), '2 friends you invited count now. 1 more and you’re a supporter for 3 months.', 'two at once')
  eq(I.inviteNews(mark(2), at(3, { given: 3 })), 'You’ve brought 3 friends. You’re a supporter for 3 months.', 'a step given')
  eq(I.inviteNews(mark(9, 3), at(10, { given: 10 })), 'You’ve brought 10 friends. You’re a supporter for a year.', 'and the next')
  eq(I.inviteNews(mark(2), at(3, { waiting: 3 })), 'A friend you invited counts now. 7 more and it’s a year.', 'one kept for later isn’t said to have begun')
  eq([I.inviteNews(mark(1), at(1)), I.inviteNews(mark(3, 3), at(3, { given: 3 })), I.inviteNews(mark(2), at(1))], ['', '', ''], 'nothing moved, or one left')
  eq([I.inviteNews(null, at(2)), I.inviteNews(null, at(3, { given: 3 }))], ['', ''], 'a device that had heard nothing')
  ok(I.inviteNews(null, at(3, { given: 3, granted: true })).startsWith('You’ve brought 3 friends'), 'but a step this answer gave is news anywhere')
  const kept = cleanReading({ limits: null, active: true, endedAt: null, via: 'invites', invited: mark(3, 3) })
  eq([kept.via, kept.invited], ['invites', mark(3, 3)], 'kept beside the limits')
  eq(cleanReading({ limits: null, active: false, endedAt: null, invited: { counted: 'x', given: 1 } }).invited, undefined, 'or not at all')
  // What they earn is kept too, so the card is there at once; who they are never is.
  const whole = at(3, { given: 3, until: '2027-04-02T10:00:00.000Z', granted: true, friends: [{ did: MIRA, state: 'counted' }] })
  const device = cleanReading({ limits: null, active: true, endedAt: null, invites: whole })
  eq(device.invites, { ...whole, granted: false, friends: [] }, 'kept without who they are')
  eq(cleanReading(JSON.parse(JSON.stringify(device))), device, 'and read back the same')
  eq('invites' in cleanReading({ limits: null, active: true, endedAt: null, invites: null }), false, 'nothing where the server offers nothing')
})

await group('the targets: only what a link’s reader could join', () => {
  const ch = (owner, rkey, v = {}, more = {}) => ({ challenge: { uri: `at://${owner}/app.ethogram.challenge/${rkey}`, value: { name: `C ${rkey}`, phase: 'active', ...v }, ...more } })
  const items = [
    ch(ME, 'mine'),
    ch(MIRA, 'hers'),
    ch(MIRA, 'asked', { allowlist: [ME] }),
    ch(ME, 'picked', { allowlist: [MIRA] }),
    ch(ME, 'over', { phase: 'ended' }),
    { challenge: null },
    { challenge: { uri: 'at:space/did:plc:me/app.ethogram.group/3abc/did:plc:me/app.ethogram.challenge/3def', space: 'at:space/did:plc:me/app.ethogram.group/3abc', value: { name: 'Crew', phase: 'active' } } },
    { challenge: { uri: 'at://did:plc:me/app.ethogram.challenge/3ghi', space: 'x', value: { name: 'Crew', phase: 'active' } } },
  ]
  const groups = [
    { did: 'did:plc:run', handle: 'longrun.sample.org', name: 'Long Run', policy: 'open' },
    { did: 'did:plc:walk', handle: null, name: '', policy: 'approval' },
    { did: 'did:plc:shut', handle: 'shut.sample.org', name: 'Shut', policy: 'invite' },
    { did: 'did:plc:unread', handle: 'unread.sample.org', name: 'Unread', policy: null },
  ]
  const got = I.inviteTargets({ challenges: items, groups, phase: (v) => v.phase, when: () => 'Ends in 3 days' })
  eq(got.map((t) => [t.kind, t.name, t.actor, t.rkey]), [
    ['challenge', 'C mine', ME, 'mine'],
    ['challenge', 'C hers', MIRA, 'hers'],
    ['group', 'Long Run', 'longrun.sample.org', undefined],
    ['group', 'A group', 'did:plc:walk', undefined],
  ], 'challenges that run, groups that take a link')
  eq(got.map(I.targetWords), ['Challenge · Ends in 3 days', 'Challenge · Ends in 3 days', 'Group · Anyone can join', 'Group · An admin lets them in'], 'each in a line')
  eq([I.challengeTarget(items[6].challenge), I.challengeTarget(null)], [null, null], 'nothing in a space')
})

await group('being invited, and when to ask', () => {
  eq([['Mira', 'link'], ['Mira', 'challenge'], ['Mira', 'group'], ['', 'link'], ['', 'challenge']].map((x) => I.invitedWords(...x)), ['Mira invited you to Ethogram', 'Mira invited you to a challenge', 'Mira invited you to a group', 'You’re invited to Ethogram', 'You’re invited to a challenge'], 'the strip')
  const now = Date.parse('2027-01-10T12:00:00Z')
  const ask = (days, more = {}) => I.shouldAskInviter({ pending: true, onboardedAt: new Date(now - days * 86400000).toISOString(), now, ...more })
  eq([ask(0), ask(13), ask(15), ask(1, { pending: false }), ask(1, { asked: true }), I.shouldAskInviter({ pending: true, onboardedAt: null, now })], [true, true, false, false, false, false], 'a new account, once')
  eq([['day', 3], ['day', 4], ['day', 30], ['week', 4], ['week', 3], ['odd', 3]].map(([unit, length]) => I.isInviteStreak({ unit, length })), [true, false, true, true, false, false], 'streaks worth asking someone along at')
  eq(I.isInviteStreak(null), false, 'or none')
})

await group('one promise: the numbers are the server’s everywhere', () => {
  const walk = (dir) => fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => (e.isDirectory() ? walk(path.join(dir, e.name)) : /\.(jsx?|mjs)$/.test(e.name) ? [path.join(dir, e.name)] : []))
  for (const file of walk(path.join(ROOT, 'src'))) {
    // The badges for inviting have words of their own (Ambassador: 10 friends).
    if (file.endsWith('utils/youSettings.js')) continue
    const code = fs.readFileSync(file, 'utf8').replace(/^\s*(\/\/|\*|\/\*).*$/gm, '')
    ok(!/(3|three|10|ten) friends/i.test(code), `${path.relative(ROOT, file)} names how many friends by itself`)
  }
})

if (failures) {
  console.error(`\ncheck-invites: ${failures} failure${failures === 1 ? '' : 's'}`)
  process.exit(1)
}
console.log('\ncheck-invites: all good')
