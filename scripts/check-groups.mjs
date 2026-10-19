#!/usr/bin/env node
/**
 * check-groups — asserts utils/groups.js, the words and decisions behind
 * Groups and challenges (D12), a challenge (D13), joining one (D14) and
 * starting one (plan P5.3, P5.4, P6.10).
 *
 * Runs against the preview fixture (scripts/preview/fixture.mjs, Alex
 * Rivera's week) at the artboards' moment, Sunday 18 October 2026, 20:20, so
 * the words are the ones the artboards print: "Most km in October · 13 days
 * left", "Most km in October. Ends Saturday 31 October.", "Your Run tracker",
 * "4.4 km to 2nd", "Joining is public: your name and November km show on the
 * board".
 *
 *   node scripts/check-groups.mjs     → exits 0, prints a line per group
 */
import { spawnSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'

// The artboards' locale and a pinned zone, so every machine reads the same
// days and dates. The locale is fixed when the process starts, so re-run once.
if (process.env.CHECK_GROUPS_CHILD !== '1') {
  const r = spawnSync(process.execPath, [fileURLToPath(import.meta.url), ...process.argv.slice(2)], {
    stdio: 'inherit',
    env: { ...process.env, CHECK_GROUPS_CHILD: '1', TZ: 'Europe/London', LC_ALL: 'en_GB.UTF-8', LANG: 'en_GB.UTF-8' },
  })
  process.exit(r.status ?? 1)
}

const { buildFixture, ARTBOARD_NOW, PREVIEW_DID } = await import('./preview/fixture.mjs')
const G = await import('../src/utils/groups.js')
const { challengeProgressFor } = await import('../src/utils/challenge.js')
const { deriveGoalStatus } = await import('../src/utils/goals.js')
const { substrateOf } = await import('../src/constants/kinds.js')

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
function eq(a, b, msg = '') {
  const A = JSON.stringify(a)
  const B = JSON.stringify(b)
  if (A !== B) throw new Error(`${msg ? `${msg}: ` : ''}expected ${B}, got ${A}`)
}
function ok(cond, msg) {
  if (!cond) throw new Error(msg)
}

const now = new Date(ARTBOARD_NOW)
const fx = buildFixture(PREVIEW_DID, now)
const st = fx.snapshot
const byName = (name) => st.challenges.find((c) => c.value.name === name)
const autumn = byName('Autumn kilometres')
const reading = byName('Read every day')
const trackerFor = (c) => st.trackers.find((t) => t.uri === st.participations.find((p) => p.value.challenge === c.uri)?.value?.tracker)
const statusFor = (c) => {
  const t = trackerFor(c)
  return challengeProgressFor(c.value, t, st.entriesByTracker[t.uri] || [], { substrateOf, deriveGoalStatus })
}
const run = st.trackers.find((t) => t.value.name === 'Run')

// A challenge like D14's "100 km in November", built from Autumn kilometres.
const november = {
  uri: 'at://did:plc:someone/to.atpota.tracker.challenge/3nov',
  value: {
    ...autumn.value,
    name: '100 km in November',
    goal: { ...autumn.value.goal, targetValue: 1000 },
    startDate: G.localNoonIso('2026-11-01'),
    endDate: G.localNoonIso('2026-11-30'),
  },
}

/* ---- small words ---- */

check('ordinals', () => {
  eq([1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101, 111].map(G.ordinal), ['1st', '2nd', '3rd', '4th', '11th', '12th', '13th', '21st', '22nd', '23rd', '101st', '111th'])
})

check('people, members, joined counts', () => {
  eq(G.peopleWords(6), '6 people')
  eq(G.peopleWords(1), '1 person')
  eq(G.memberWords(4), '4 members')
  eq(G.joinedCount(214), '214')
  eq(G.joinedCount(1200), '1.2k')
  eq(G.joinedCount(15400), '15k')
})

/* ---- when it runs ---- */

check('the window in local days (D12 "13 days left")', () => {
  eq(G.phaseOf(autumn.value, now), 'active')
  eq(G.windowDays(autumn.value, now), { total: 31, elapsed: 18, left: 13, startsIn: null })
  eq(G.whenWords(autumn.value, now), '13 days left')
  eq(G.phaseOf(november.value, now), 'upcoming')
  eq(G.whenWords(november.value, now), 'Starts in 14 days')
  eq(G.whenWords(autumn.value, new Date('2026-10-31T21:00')), 'Ends today')
  eq(G.phaseOf(autumn.value, new Date('2026-10-31T21:00')), 'active', 'the last day runs to midnight')
  eq(G.phaseOf(autumn.value, new Date('2026-11-01T00:10')), 'ended')
  eq(G.whenWords(autumn.value, new Date('2026-11-02T09:00')), 'Ended')
  eq(G.whenWords(november.value, new Date('2026-10-31T10:00')), 'Starts tomorrow')
})

check('local noon keeps the day in any zone', () => {
  const iso = G.localNoonIso('2026-11-01')
  eq(G.dayOf(iso), '2026-11-01')
  eq(G.localNoonIso('nope'), undefined)
  ok(G.wholeMonth(autumn.value), 'October is a whole month')
  ok(G.wholeMonth(november.value), 'November is a whole month')
  ok(!G.wholeMonth({ startDate: G.localNoonIso('2026-10-03'), endDate: G.localNoonIso('2026-10-31') }), 'a part month is not')
})

/* ---- the rule in words ---- */

check('rule lines (D12, D13, D14)', () => {
  eq(G.ruleLine(autumn.value), 'Most km in October')
  eq(G.rowSubtitle(autumn.value, now), 'Most km in October · 13 days left')
  eq(G.ruleSentence(autumn.value, now), 'Most km in October. Ends Saturday 31 October.')
  eq(G.ruleLine(november.value), 'Reach 100 km between 1 and 30 November')
  eq(G.ruleSentence(november.value, now), 'Reach 100 km between 1 and 30 November. Starts Sunday 1 November.')
  eq(G.ruleLine(reading.value), 'Every day in October')
  eq(G.ruleSentence(autumn.value, new Date('2026-11-03T10:00')), 'Most km in October. Ended Saturday 31 October.')
})

check('what wins, by goal', () => {
  const W = (goal, extra = {}) => G.whatWords({ substrate: 'number', template: { unit: 'km', scale: 1 }, goal, ...extra })
  eq(W({ type: 'reach', aggregation: 'sum', direction: 'increase' }), 'Most km')
  eq(W({ type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 1000 }), 'Reach 100 km')
  eq(W({ type: 'reach', aggregation: 'mean', direction: 'increase' }), 'Highest average')
  eq(W({ type: 'reach', aggregation: 'sum', direction: 'decrease' }), 'Least km')
  eq(W({ type: 'streak', cadence: { frequency: 'daily' } }), 'Every day')
  eq(W({ type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } }), '3 times a week')
  eq(W(null), 'Track together')
  eq(G.whatWords({ substrate: 'time', template: {}, goal: { type: 'reach', aggregation: 'sum' } }), 'Most time')
  eq(G.whatWords({ substrate: 'time', template: {}, goal: { type: 'reach', aggregation: 'sum', targetValue: 36000 } }), 'Reach 10h')
  eq(G.whatWords({ substrate: 'list', template: {}, goal: { type: 'reach', basis: 'count' } }), 'Most entries')
  eq(G.whatWords({ substrate: 'list', template: {}, goal: { type: 'reach', basis: 'count', targetValue: 30 } }), 'Reach 30 entries')
  eq(G.whatWords({ substrate: 'number', template: { inputMethod: 'toggle' }, goal: { type: 'reach', basis: 'value', aggregation: 'sum' } }), 'Most days')
  eq(G.whatWords({ substrate: 'project', template: {} }), 'Most steps done')
})

/* ---- colour and icon ---- */

check('colour: its own, else your tracker, else a stable pick', () => {
  eq(G.challengeColor(autumn, trackerFor(autumn)), 'brick')
  eq(G.challengeColor(reading, trackerFor(reading)), 'mustard')
  eq(G.challengeColor({ uri: 'x', value: { color: 'slate' } }, run), 'slate')
  eq(G.challengeColor({ uri: 'x', value: { template: { color: 'moss' } } }), 'moss')
  const a = G.challengeColor({ uri: 'at://a/b/c', value: {} })
  eq(G.challengeColor({ uri: 'at://a/b/c', value: {} }), a, 'stable')
  ok(['brick', 'slate', 'mustard', 'moss', 'plum', 'kraft'].includes(a), 'a label id')
  eq(G.challengeGlyph(autumn.value, 'run'), 'trophy')
  eq(G.challengeGlyph(reading.value, 'book'), 'book')
})

/* ---- ranks, not names ---- */

// D13's board: Jonas 58.3, Mira 52.0, you 47.6, Ana 31.0, Sam 22.4, Tomas 9.8.
const D13 = [
  { id: 'jb', current: 58.3 },
  { id: 'mo', current: 52.0 },
  { id: 'you', current: 47.6, you: true },
  { id: 'ar', current: 31.0 },
  { id: 'sl', current: 22.4 },
  { id: 'tk', current: 9.8 },
]

check('ranking a board (D13)', () => {
  const shuffled = [D13[4], D13[2], D13[0], D13[5], D13[1], D13[3]]
  const ranked = G.rankRows(shuffled, autumn.value)
  eq(ranked.map((r) => r.id), ['jb', 'mo', 'you', 'ar', 'sl', 'tk'])
  eq(ranked.map((r) => r.rank), [1, 2, 3, 4, 5, 6])
  eq(G.gapWords(ranked, autumn.value), '4.4 km to 2nd')
  eq(G.standingFor({ v: autumn.value, board: ranked }), { strong: '3rd', rest: 'of 6', kind: 'rank' })
})

check('ties share a rank; the gap names the rank above', () => {
  const ranked = G.rankRows(
    [
      { id: 'a', current: 10 },
      { id: 'b', current: 8 },
      { id: 'c', current: 8, you: true },
      { id: 'd', current: null },
    ],
    autumn.value,
  )
  eq(ranked.map((r) => r.rank), [1, 2, 2, 4])
  eq(ranked.at(-1).id, 'd', 'nothing to read goes last')
  eq(G.gapWords(ranked, autumn.value), '2.0 km to 1st')
  const first = G.rankRows([{ id: 'y', current: 12, you: true }, { id: 'z', current: 5.7 }], autumn.value)
  eq(G.gapWords(first, autumn.value), '6.3 km ahead of 2nd')
  const level = G.rankRows([{ id: 'y', current: 5, you: true }, { id: 'z', current: 5 }], autumn.value)
  eq(G.gapWords(level, autumn.value), 'Level with 2nd')
  eq(G.gapWords([{ id: 'y', current: 5, you: true, rank: 1 }], autumn.value), '', 'alone')
})

check('a limit ranks the least first', () => {
  const v = { substrate: 'number', template: { unit: 'coffees' }, goal: { type: 'limit', targetValue: 2, cadence: { frequency: 'daily' } } }
  eq(G.rankRows([{ id: 'a', current: 3 }, { id: 'b', current: 1 }], v).map((r) => r.id), ['b', 'a'])
  eq(G.whatWords(v), 'Under 2 coffees a day')
})

/* ---- your standing without a board ---- */

check('your standing from your own tracker (no board yet)', () => {
  eq(G.standingFor({ v: autumn.value, status: statusFor(autumn), now }), { strong: '47.6', rest: 'km', kind: 'total' })
  const days = G.daysLogged(st.entriesByTracker[trackerFor(reading).uri], reading.value, now)
  eq(days.of, 18)
  ok(days.done > 0 && days.done <= 18, `days logged in October: ${days.done}`)
  eq(G.standingFor({ v: reading.value, status: statusFor(reading), entries: st.entriesByTracker[trackerFor(reading).uri], now }), {
    strong: String(days.done),
    rest: 'of 18 days',
    kind: 'days',
  })
  eq(G.standingFor({ v: november.value, status: { type: 'reach', current: 47.6, target: 100 }, now }), { strong: '47.6', rest: 'of 100.0 km', kind: 'target' })
  eq(G.standingFor({ v: autumn.value, status: null }), null)
})

check('a recorded miss is not a day logged', () => {
  const v = { startDate: G.localNoonIso('2026-10-12'), endDate: G.localNoonIso('2026-10-31'), goal: { type: 'streak' } }
  const entries = [
    { value: { date: '2026-10-12', value: 0 } },
    { value: { date: '2026-10-13', value: 1 } },
    { value: { date: '2026-10-13', value: 1 } },
    { value: { date: '2026-10-14' } },
    { value: { date: '2026-10-11', value: 1 } },
  ]
  eq(G.daysLogged(entries, v, now), { done: 2, of: 7 })
})

check('figures at the template’s decimals; time as a duration', () => {
  eq(G.boardValue(autumn.value, { type: 'reach', current: 52 }), '52.0')
  eq(G.boardValue({ substrate: 'time', template: {} }, { type: 'reach', current: 3960 }), '1h 06m')
  eq(G.boardValue(reading.value, { type: 'streak', current: 4 }), '4')
  eq(G.boardValue(autumn.value, null), '')
})

check('eyebrow and board note (D13)', () => {
  eq(G.eyebrowFor({ visibility: 'public', count: 6 }), 'Public challenge · 6 people')
  eq(G.eyebrowFor({ visibility: 'public' }), 'Public challenge')
  eq(G.eyebrowFor({ space: true, count: 3 }), 'Private group · 3 people')
  eq(G.boardNote(autumn.value), 'Totals in km, from each person’s tracker for this challenge.')
  eq(G.boardNote(reading.value), 'Streaks in days, from each person’s tracker for this challenge.')
})

/* ---- groups (D-9) ---- */

check('a group’s combined total, no target (D-9)', () => {
  const crew = { substrate: 'number', template: { unit: 'km', scale: 1 }, goal: { type: 'reach', aggregation: 'sum', targetValue: 4000 } }
  const rows = [{ status: { current: 121 } }, { status: { current: 140.5 } }, { status: { current: 6.4 } }]
  eq(G.togetherWords(rows, crew), '268 km together')
  eq(G.groupLine({ members: 4, together: G.togetherWords(rows, crew) }), '4 members · 268 km together')
  eq(G.groupLine({ members: null, together: '' , running: 'Crew 400 km' }), 'Crew 400 km')
  eq(G.togetherWords(rows, reading.value), '', 'a streak does not add up')
})

/* ---- joining (D-3) ---- */

check('joining: your compatible tracker by default, the copy one tap away (D14)', () => {
  const m = G.joinModel(november, st.trackers, { checkins: st.checkins.value.checkins })
  eq(m.options.map((o) => o.title), ['Your Run tracker'])
  eq(m.defaultValue, run.uri)
  eq(m.options[0].description, 'What you log in Run from 1 November counts, so you log once. It’s public and uses km, so it qualifies.')
  eq(m.copy.title, 'A new tracker for this')
  eq(m.copy.description, 'Starts empty, set up exactly like everyone else’s. Your check-in would ask for it as well as Run.')
  eq(m.checkin, { id: 'evening', name: 'Evening' })
  eq(G.checkinWords(m.checkin), 'Add it to the Evening check-in')
  eq(G.joinSentence(november), 'Joining is public: your name and November km show on the board. Leave any time; what you log stays yours.')
})

check('joining: no compatible tracker means a copy', () => {
  const kg = { uri: 'at://x/to.atpota.tracker.challenge/kg', value: { ...november.value, template: { inputMethod: 'value', unit: 'miles', scale: 1 } } }
  const m = G.joinModel(kg, st.trackers, { checkins: st.checkins.value.checkins })
  eq(m.options, [])
  eq(m.defaultValue, 'copy')
  eq(m.copy.description, 'Starts empty, set up exactly like everyone else’s.')
  eq(m.checkin?.id, 'morning', 'the first check-in')
})

check('joining a group: no check-in, the members see it', () => {
  const space = 'at://did:plc:preview7harness7fixturez/space/to.atpota.tracker.group/3grp'
  const c = { uri: `${space}/did:plc:preview7harness7fixturez/to.atpota.tracker.challenge/3c`, value: november.value }
  const m = G.joinModel(c, st.trackers, { checkins: st.checkins.value.checkins })
  eq(m.options, [], 'a public tracker cannot count in a space')
  eq(m.checkin, null)
  eq(G.joinSentence(c), 'Joining shows your name and November km to the group’s members. Leave any time; what you log stays yours.')
  ok(G.joinable(c.value, now), 'joinable before it starts')
  ok(!G.joinable(autumn.value, new Date('2026-11-05T10:00')), 'not after it ends')
})

/* ---- starting one ---- */

check('what it can count, and how it is won', () => {
  eq(G.SCRATCH_KINDS.map((k) => k.id), ['amount', 'count', 'yesno', 'time', 'notes'])
  const fromRun = G.metricOf({ source: 'tracker', trackerUri: run.uri }, st.trackers)
  eq(fromRun, { substrate: 'number', inputMethod: 'value', unit: 'km', scale: 1, rating: null })
  eq(G.winOptions(fromRun).map((w) => w.title), ['Most km', 'Reach a target', 'Every day'])
  eq(G.winOptions(G.metricOf({ source: 'scratch', kind: 'yesno' })).map((w) => w.id), ['daily', 'most'])
  eq(G.winOptions(G.metricOf({ source: 'scratch', kind: 'time' })).map((w) => w.title), ['Most time', 'Reach a target', 'Every day'])
  eq(G.winOptions(G.metricOf({ source: 'scratch', kind: 'notes' })).map((w) => w.title), ['Most entries', 'Reach a target', 'Every day'])
  eq(G.winOptions({ substrate: 'project' }), [])
  const sources = G.sourceTrackers(st.trackers).map((t) => t.value.name)
  ok(sources.includes('Run') && sources.includes('Reading') && sources.includes('Kitchen reno'), 'trackers it can start from')
})

check('goals for a win (the shared #goal shape)', () => {
  const km = { substrate: 'number', inputMethod: 'value', unit: 'km', scale: 1 }
  eq(G.goalForWin('most', km), { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase' })
  eq(G.goalForWin('reach', km, 100), { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 1000 })
  eq(G.goalForWin('daily', km), { type: 'streak', cadence: { frequency: 'daily' } })
  eq(G.goalForWin('reach', { substrate: 'time' }, 10), { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 36000 })
  eq(G.goalForWin('reach', { substrate: 'list' }, 30.7), { type: 'reach', basis: 'count', targetValue: 30 })
  eq(G.scratchTemplate({ substrate: 'number', inputMethod: 'value', unit: 'km', scale: 1 }), { inputMethod: 'value', unit: 'km', scale: 1 })
  eq(G.scratchTemplate({ substrate: 'time', inputMethod: 'clock' }), { inputMethod: 'clock' })
})

check('the draft: what stops it, and the record it writes', () => {
  const d = { ...G.emptyDraft(now) }
  eq(d.start, '2026-10-18')
  eq(d.end, '2026-11-16')
  eq(G.draftBlocker(d, { now }), 'Pick what it counts.')
  d.source = 'tracker'
  d.trackerUri = run.uri
  eq(G.draftBlocker(d, { trackers: st.trackers, now }), 'Pick how it’s won.')
  d.win = 'reach'
  eq(G.draftBlocker(d, { trackers: st.trackers, now }), 'Set the target.')
  d.target = '100'
  eq(G.draftBlocker(d, { trackers: st.trackers, now }), 'Give it a name.')
  d.name = '  100 km in November  '
  d.start = '2026-11-01'
  d.end = '2026-10-30'
  eq(G.draftBlocker(d, { trackers: st.trackers, now }), 'The end is before the start.')
  d.end = '2026-11-30'
  eq(G.draftBlocker(d, { trackers: st.trackers, now }), '')
  d.invitees = [{ did: 'did:plc:mira', handle: 'mira.bsky.social' }, { did: 'did:plc:mira' }]
  const f = G.challengeFields(d, { trackers: st.trackers })
  eq(f.name, '100 km in November')
  eq(f.substrate, 'number')
  eq(f.goal, { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 1000 })
  eq(f.template, { inputMethod: 'value', unit: 'km', scale: 1 })
  eq(G.dayOf(f.startDate), '2026-11-01')
  eq(G.dayOf(f.endDate), '2026-11-30')
  eq(f.allowlist, ['did:plc:mira'])
  eq(G.challengeFields(d, { trackers: st.trackers, myDid: PREVIEW_DID }).allowlist, [PREVIEW_DID, 'did:plc:mira'], 'the maker is on the allowlist')
  eq(G.ruleLine(f), 'Reach 100 km between 1 and 30 November')
  eq(G.draftRule(d, { trackers: st.trackers }), 'Reach 100 km between 1 and 30 November')
  const g = G.challengeFields({ ...d, where: 'group' }, { trackers: st.trackers })
  eq(g.allowlist, undefined, 'a group is its members, not an allowlist')
  eq(G.draftBlocker({ ...d, where: 'group' }, { trackers: st.trackers, now, step: 'who' }), 'Name the new group, or pick one.')
  eq(G.draftBlocker({ ...d, end: '2026-10-01', start: '2026-09-01' }, { trackers: st.trackers, now }), 'The end has already passed.')
})

check('from scratch', () => {
  const d = { ...G.emptyDraft(now), source: 'scratch', kind: 'amount', unit: 'km', scale: '1', win: 'most', name: 'Autumn kilometres', start: '2026-10-01', end: '2026-10-31' }
  const f = G.challengeFields(d)
  eq(f.template, { inputMethod: 'value', unit: 'km', scale: 1 })
  eq(f.goal, { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase' })
  eq(G.ruleLine(f), 'Most km in October')
  const y = G.challengeFields({ ...d, kind: 'yesno', unit: 'ignored', win: 'daily' })
  eq(y.template, { inputMethod: 'toggle' })
  eq(G.ruleLine(y), 'Every day in October')
})

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
