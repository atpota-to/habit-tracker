#!/usr/bin/env node
/**
 * check-groups — asserts utils/groups.js, the words and decisions behind
 * Groups and challenges (D12), a challenge (D13), joining one (D14) and
 * starting one (plan P5.3, P5.4, P6.10), and utils/challengeEdit.js, the
 * owner's edit with its locks and leaving with your copy (P6.18).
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
const E = await import('../src/utils/challengeEdit.js')
const { challengeProgressFor, challengeLifecycle } = await import('../src/utils/challenge.js')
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
    startDate: G.dayIso('2026-11-01'),
    endDate: G.dayIso('2026-11-30'),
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

check('challengeLifecycle runs the first and last day whole, as phaseOf does', () => {
  // The days are stored at noon UTC; read as instants, Autumn kilometres
  // would end at noon on 31 October and November would start at noon.
  const moments = [
    [autumn, '2026-10-31T21:00', 'active'],
    [autumn, '2026-11-01T00:10', 'ended'],
    [november, '2026-11-01T08:00', 'active'],
    [november, '2026-10-31T23:30', 'upcoming'],
  ]
  for (const [c, at, want] of moments) {
    const when = new Date(at)
    eq([challengeLifecycle(c.value, when), G.phaseOf(c.value, when)], [want, want], `${c.value.name} at ${at}`)
  }
})

check('an ended challenge is scored as it stood at its close', () => {
  const two = (d) => `${d}`.padStart(2, '0')
  const days = (from, to, value) => Array.from({ length: to - from + 1 }, (_, i) => ({ value: { date: `2026-10-${two(from + i)}`, value } }))
  const t = { uri: 'at://x/to.atpota.tracker.number/s', value: { inputMethod: 'toggle', scale: 0 }, substrate: 'number' }
  const streak = { substrate: 'number', startDate: G.dayIso('2026-10-01'), endDate: G.dayIso('2026-10-20'), goal: { type: 'streak', cadence: { frequency: 'daily' } } }
  const later = new Date('2026-10-31T12:00')
  const a = challengeProgressFor(streak, t, days(1, 31, 1), { substrateOf, deriveGoalStatus, now: later })
  const b = challengeProgressFor(streak, t, days(15, 31, 1), { substrateOf, deriveGoalStatus, now: later })
  eq([a.current, b.current], [20, 6], 'every day of the window, and its last six')
  eq(G.rankRows([{ id: 'A', current: a.current }, { id: 'B', current: b.current }], streak).map((r) => r.rank), [1, 2], 'they do not tie')
  const cap = { substrate: 'number', startDate: G.dayIso('2026-10-01'), endDate: G.dayIso('2026-10-20'), goal: { type: 'limit', targetValue: 2, cadence: { frequency: 'weekly' } } }
  eq(challengeProgressFor(cap, t, days(1, 20, 9), { substrateOf, deriveGoalStatus, now: later }).met, false, 'over the cap in its last week is not met')
  const during = challengeProgressFor(streak, t, days(1, 31, 1), { substrateOf, deriveGoalStatus, now: new Date('2026-10-10T12:00') })
  eq(during.current, 10, 'while it runs, read now')
})

check('a stored day reads the same in every zone and every reader', () => {
  const iso = G.dayIso('2026-11-01')
  eq(iso, '2026-11-01T12:00:00.000Z', 'noon UTC on that date')
  eq(G.dayOf(iso), '2026-11-01')
  eq(G.dayIso('nope'), undefined)
  eq(G.dayIso('2026-02-30'), undefined, 'not a real day')
  // A record written as local noon in Auckland (UTC+13) names its date as
  // the scoring and the AppView read it: the date part.
  eq(G.dayOf('2026-09-30T23:00:00.000Z'), '2026-09-30')
  eq(G.dayOf('2026-10-01T00:00:00+13:00'), '2026-10-01', 'an offset keeps the author’s day')
  eq(G.dayOf(''), '')
  // utils/challenge.js windows with the same date part, so the last day counts.
  const v = { startDate: G.dayIso('2026-10-01'), endDate: G.dayIso('2026-10-31'), goal: { type: 'reach', aggregation: 'sum' } }
  const t = { uri: 'at://x/to.atpota.tracker.number/t', value: { inputMethod: 'value', scale: 0 }, substrate: 'number' }
  const res = challengeProgressFor(v, t, [{ value: { date: '2026-09-30', value: 5 } }, { value: { date: '2026-10-01', value: 1 } }, { value: { date: '2026-10-31', value: 2 } }], { substrateOf, deriveGoalStatus })
  eq(res.current, 3, 'the first and the last day count, the day before does not')
  ok(G.wholeMonth(autumn.value), 'October is a whole month')
  ok(G.wholeMonth(november.value), 'November is a whole month')
  ok(!G.wholeMonth({ startDate: G.dayIso('2026-10-03'), endDate: G.dayIso('2026-10-31') }), 'a part month is not')
})

/* ---- the rule in words ---- */

check('rule lines (D12, D13, D14)', () => {
  eq(G.ruleLine(autumn.value), 'Most km in October')
  eq(G.rowLine(autumn.value, now), { rule: 'Most km in October', when: '13 days left', words: 'Most km in October · 13 days left' }, 'the row line ChallengeLine draws, in its two parts')
  eq(G.ruleSentence(autumn.value, now), 'Most km in October. Ends Saturday 31 October.')
  eq(G.ruleLine(november.value), 'Reach 100 km between 1 and 30 November')
  eq(G.ruleSentence(november.value, now), 'Reach 100 km in November. Starts Sunday 1 November.', 'each date once')
  eq(G.ruleLine(reading.value), 'Every day in October')
  eq(G.ruleSentence(autumn.value, new Date('2026-11-03T10:00')), 'Most km in October. Ended Saturday 31 October.')
})

check('the line under the name says each date once (D13)', () => {
  const crew = {
    substrate: 'number',
    template: { unit: 'km', scale: 1 },
    goal: { type: 'reach', aggregation: 'sum', targetValue: 4000 },
    startDate: G.dayIso('2026-09-20'),
    endDate: G.dayIso('2026-10-20'),
  }
  eq(G.ruleLine(crew), 'Reach 400 km between 20 September and 20 October')
  eq(G.ruleSentence(crew, now), 'Reach 400 km from 20 September. Ends Tuesday 20 October.')
  eq(G.ruleSentence(crew, new Date('2026-09-10T10:00')), 'Reach 400 km until 20 October. Starts Sunday 20 September.')
  eq(G.ruleSentence(crew, new Date('2026-10-25T10:00')), 'Reach 400 km from 20 September. Ended Tuesday 20 October.')
  eq(G.ruleSentence(reading.value, now), 'Every day in October. Ends Saturday 31 October.')
  eq(G.ruleSentence({ substrate: 'number', template: { unit: 'km' }, goal: { type: 'reach', aggregation: 'sum' } }, now), 'Most km.')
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
  eq(G.gapWords(level, autumn.value), 'Level with 1st', 'a 1st everyone shares names 1st, not a rank nobody holds')
  const allFirst = G.rankRows([{ id: 'x', current: 5 }, { id: 'y', current: 5, you: true }, { id: 'z', current: 5 }], autumn.value)
  eq(allFirst.map((r) => r.rank), [1, 1, 1])
  eq(G.gapWords(allFirst, autumn.value), 'Level with 1st', 'three level at 1st')
  const sharedFirst = G.rankRows([{ id: 'x', current: 5 }, { id: 'y', current: 5, you: true }, { id: 'z', current: 2 }], autumn.value)
  eq(G.gapWords(sharedFirst, autumn.value), '3.0 km ahead of 3rd', 'a shared 1st reads the gap to the next rank held')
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
  eq(G.standingFor({ v: november.value, status: { type: 'reach', current: 47.6, target: 100 }, now }), { strong: '47.6', rest: 'of 100 km', kind: 'target' })
  eq(G.standingFor({ v: november.value, status: { type: 'reach', current: 37.9, target: 400 }, now }).rest, 'of 400 km', 'a round target keeps no decimals')
  eq(G.standingFor({ v: november.value, status: { type: 'reach', current: 2, target: 12.5 }, now }).rest, 'of 12.5 km', 'a target with a fraction keeps it')
  eq(G.standingFor({ v: autumn.value, status: null }), null)
})

check('a recorded miss is not a day logged', () => {
  const v = { startDate: G.dayIso('2026-10-12'), endDate: G.dayIso('2026-10-31'), goal: { type: 'streak' } }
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
  eq(G.eyebrowFor({ space: true, open: true, count: 3 }), 'Group · 3 people', 'a group host’s group opened to anyone isn’t private')
  eq(G.boardNote(autumn.value), 'Totals in km, from each person’s tracker for this challenge.')
  eq(G.boardNote(reading.value), 'Streaks in days, from each person’s tracker for this challenge.')
  // verify:ui6 (the idle fixture's Steady 10): a figure that isn't a sum is never called a total.
  const reach = (aggregation, extra = {}) => ({ ...autumn.value, goal: { ...autumn.value.goal, type: 'reach', aggregation }, ...extra })
  eq(G.boardNote(reach('mean')), 'Averages in km, from each person’s tracker for this challenge.', 'an average')
  eq(G.boardNote(reach('latest', { template: { ...autumn.value.template, unit: 'kg' } })), 'Latest figures in kg, from each person’s tracker for this challenge.', 'the latest')
  eq(G.boardNote(reach('sum')), 'Totals in km, from each person’s tracker for this challenge.', 'a sum stays a total')
  eq(G.boardNote({ substrate: 'time', goal: { type: 'reach', aggregation: 'mean', targetValue: 3600 } }), 'Averages in hours and minutes, from each person’s tracker for this challenge.')
  for (const a of ['mean', 'latest']) plainWords(G.boardNote(reach(a)), `board note ${a}`)
})

/* ---- the AppView's board measures what you are scored by ---- */

check('the public board only where it measures the same thing', () => {
  eq(G.boardMeasure(autumn.value), 'total', 'a sum')
  eq(G.boardMeasure(november.value), 'total', 'a target that adds up')
  eq(G.boardMeasure({ substrate: 'number', goal: { type: 'streak', cadence: { frequency: 'daily' } } }), 'days')
  eq(G.boardMeasure({ substrate: 'list', goal: { type: 'reach', basis: 'count' } }), 'total')
  eq(G.boardMeasure({ substrate: 'list', goal: { type: 'streak' } }), 'days')
  eq(G.boardMeasure({ substrate: 'number', goal: { type: 'reach', basis: 'value', aggregation: 'mean' } }), null, 'a mean would sit beside sums')
  eq(G.boardMeasure({ substrate: 'number', goal: { type: 'reach', aggregation: 'latest' } }), null)
  eq(G.boardMeasure({ substrate: 'number', goal: { type: 'limit', targetValue: 2 } }), null)
  eq(G.boardMeasure({ substrate: 'number', goal: { type: 'range' } }), null)
  eq(G.boardMeasure(reading.value), null, 'time is not on the AppView board')
  eq(G.boardMeasure({ substrate: 'dataset', goal: { type: 'reach', basis: 'count' } }), null)
  eq(G.boardMeasure({ substrate: 'number' }), null, 'no goal')
})

check('your figure on the board is measured as everyone’s is', () => {
  eq(G.boardSelfValue(autumn.value, { status: statusFor(autumn), now }), 47.6, 'the window total')
  const v = { substrate: 'number', startDate: G.dayIso('2026-10-12'), endDate: G.dayIso('2026-10-31'), goal: { type: 'streak' } }
  const entries = [
    { value: { date: '2026-10-12', value: 0 } },
    { value: { date: '2026-10-13', value: 1 } },
    { value: { date: '2026-10-15', value: 1 } },
    { value: { date: '2026-10-16', value: 1 } },
    { value: { date: '2026-10-11', value: 1 } },
  ]
  // The view counts every day with an entry (days_logged), not the current run (2).
  eq(G.boardSelfValue(v, { status: { type: 'streak', current: 2 }, entries, now }), 4)
  eq(G.boardSelfValue({ ...v, goal: { type: 'reach', aggregation: 'mean' } }, { status: { current: 4.2 } }), null)
  eq(G.boardSelfValue(autumn.value, { status: { indeterminate: true } }), null)
  eq(G.boardNote(reading.value, { days: true }), 'Days logged, from each person’s tracker for this challenge.')
})

check('invite only: the board counts only the people on its list', () => {
  const c = { uri: 'at://did:plc:maker/to.atpota.tracker.challenge/3x', value: { ...november.value, allowlist: ['did:plc:maker', 'did:plc:mira'] } }
  ok(G.notInvited(c, 'did:plc:sam'), 'not on the list')
  ok(!G.notInvited(c, 'did:plc:mira'), 'on the list')
  ok(!G.notInvited(c, null) === false, 'signed out is not on it')
  ok(!G.notInvited(november, 'did:plc:sam'), 'an open challenge')
  const space = 'at://did:plc:maker/space/to.atpota.tracker.group/3g'
  ok(!G.notInvited({ uri: `${space}/did:plc:maker/to.atpota.tracker.challenge/3c`, value: c.value }, 'did:plc:sam'), 'a group is its members')
})

check('the main action names the tracker on a challenge page', () => {
  eq(G.actionWords({ kind: 'start', label: 'Start' }, 'Reading'), 'Start Reading')
  eq(G.actionWords({ kind: 'stop', label: 'Stop' }, 'Reading'), 'Stop Reading')
  eq(G.actionWords({ kind: 'sheet', label: 'Add a note' }, 'Garden log'), 'Add a note to Garden log')
  eq(G.actionWords({ kind: 'sheet', label: 'Pick one' }, 'Mood words'), 'Pick one for Mood words')
  eq(G.actionWords({ kind: 'sheet', label: 'Log Run' }, 'Run'), 'Log Run', 'already named')
  eq(G.actionWords({ kind: 'unarchive', label: 'Unarchive' }, 'Run'), 'Unarchive Run')
  eq(G.actionWords({ kind: 'milestone', label: 'Mark Tiles done' }, 'Kitchen reno'), 'Mark Tiles done')
  eq(G.actionWords(null, 'Run'), '')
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
  ok(G.SCRATCH_KINDS.every((k) => k.sub.length <= 21), 'each caption fits one line of a two-up tile at 390px')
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
  eq(G.draftBlocker(d, { trackers: st.trackers, now }), 'Set a target above 0.', 'the same words as the field')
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

check('the first problem names its control', () => {
  const d = { ...G.emptyDraft(now), source: 'tracker', trackerUri: run.uri }
  eq(G.draftProblem(d, { trackers: st.trackers, now, step: 'rules' }), { step: 'rules', field: 'win', message: 'Pick how it’s won.' })
  eq(G.draftProblem({ ...d, win: 'reach' }, { trackers: st.trackers, now, step: 'rules' })?.field, 'target')
  eq(G.draftProblem({ ...d, win: 'most' }, { trackers: st.trackers, now, step: 'rules' })?.field, 'name')
  eq(G.draftProblem({ ...d, win: 'most', name: 'x', end: '2026-01-01' }, { trackers: st.trackers, now, step: 'rules' })?.field, 'end')
  eq(G.draftProblem({ ...d, win: 'most', name: 'x' }, { trackers: st.trackers, now, step: 'rules' }), null)
  eq(G.draftProblem({ ...d, win: 'most', name: 'x', where: 'group' }, { trackers: st.trackers, now })?.field, 'group')
  eq(G.draftProblem({ ...d, win: null, name: 'x', where: 'group' }, { trackers: st.trackers, now })?.step, 'rules', 'the last step finds an earlier one')
})

check('taking part as you make it: bound only where it can count as it is (D-3)', () => {
  const spaceOfT = (t) => t?.space || null
  const pub = { uri: 'at://me/to.atpota.tracker.number/run', value: { name: 'Run', visibility: 'public' } }
  const off = { uri: 'at://me/to.atpota.tracker.number/mood', value: { name: 'Mood', visibility: 'unlisted' } }
  const grp = 'at://me/space/to.atpota.tracker.group/3g'
  const inGroup = { uri: `${grp}/me/to.atpota.tracker.number/c`, space: grp, value: { name: 'Crew km', visibility: 'unlisted' } }
  const personal = { uri: 'at://me/space/to.atpota.tracker.personal/self/me/to.atpota.tracker.number/p', space: 'at://me/space/to.atpota.tracker.personal/self', value: { name: 'Resting pulse', visibility: 'unlisted' } }
  ok(G.bindsAsIs(pub, { where: 'public' }, spaceOfT), 'a public tracker in a public challenge')
  ok(!G.bindsAsIs(off, { where: 'public' }, spaceOfT), 'off your profile: a copy, as the join sheet would')
  ok(G.bindsAsIs(inGroup, { where: 'group', group: grp }, spaceOfT), 'in its own group')
  ok(!G.bindsAsIs(inGroup, { where: 'group', group: null }, spaceOfT), 'a new group')
  ok(!G.bindsAsIs(personal, { where: 'public' }, spaceOfT), 'a private space')
  eq(G.takePartWords(pub, { where: 'public' }, spaceOfT), { label: 'Take part, counting Run', description: '' })
  eq(G.takePartWords(off, { where: 'public' }, spaceOfT), { label: 'Take part with a tracker set up for it', description: 'Mood is off your profile, so a new public one set up the same way counts for you.' })
  eq(G.takePartWords(personal, { where: 'public' }, spaceOfT).description, 'Resting pulse is in your private space, so a new one set up the same way counts for you.', 'your own space, as every other screen says it (wave 6d K1)')
  eq(G.takePartWords(null, { where: 'public' }, spaceOfT), { label: 'Take part with a tracker set up for it', description: '' })
  ok(G.setupLeaves(personal, { where: 'public' }, spaceOfT), 'a private tracker’s setup into a public challenge')
  ok(G.setupLeaves(inGroup, { where: 'group', group: 'at://me/space/to.atpota.tracker.group/other' }, spaceOfT), 'into another group')
  ok(!G.setupLeaves(inGroup, { where: 'group', group: grp }, spaceOfT), 'its own group')
  ok(!G.setupLeaves(pub, { where: 'public' }, spaceOfT), 'a public tracker')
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

/* ---- naming groups to choose one (Start something together, step 3) ---- */

check('a group named in the chooser, never two alike', () => {
  const t = Date.UTC(2026, 9, 3, 9, 30)
  // A TID the way the app makes one (src/utils/tid.js): microseconds << 10 | clock id.
  const tid = (ms) => {
    let n = (BigInt(ms * 1000) << 10n) | 7n
    let out = ''
    for (let i = 0; i < 13; i++) {
      out = '234567abcdefghijklmnopqrstuvwxyz'[Number(n & 31n)] + out
      n >>= 5n
    }
    return out
  }
  eq(G.tidTime(tid(t)), t)
  eq(G.tidTime('self'), null)
  eq(G.tidTime(''), null)
  const grp = (skey, name) => ({ uri: `at://did:plc:me/space/to.atpota.tracker.group/${skey}`, skey, name })
  eq(G.groupChoices([grp(tid(t), 'Morning run crew')]), [{ value: grp(tid(t)).uri, label: 'Morning run crew' }])
  eq(G.groupChoices([grp(tid(t), '')])[0].label, 'A private group', 'no name yet')
  const two = G.groupChoices([grp(tid(t), ''), grp(tid(t + 9 * 86400000), '')])
  eq(two.map((c) => c.label), ['A private group, made 3 October', 'A private group, made 12 October'])
  const same = G.groupChoices([grp(tid(t), 'Crew'), grp(tid(t + 60000), 'Crew'), grp('notatid', 'Crew')])
  eq(same.map((c) => c.label), ['Crew, made 3 October (1)', 'Crew, made 3 October (2)', 'Crew'])
})

/* ---- notes on a challenge ---- */

const N = await import('../src/utils/groupsNotes.js')

check('notes: each once, oldest first, yours marked', () => {
  const me = 'did:plc:me'
  const read = [
    { uri: 'at://did:plc:mira/to.atpota.tracker.comment/3b', did: 'did:plc:mira', text: 'Out in the rain', createdAt: '2026-10-17T08:00:00Z' },
    { uri: `at://${me}/to.atpota.tracker.comment/3a`, did: me, text: 'Week one done', createdAt: '2026-10-12T19:00:00Z' },
    { uri: 'at://did:plc:jonas/to.atpota.tracker.comment/3c', did: 'did:plc:jonas', text: '   ', createdAt: '2026-10-18T08:00:00Z' },
  ]
  const kept = [
    { uri: `at://${me}/to.atpota.tracker.comment/3a`, did: me, text: 'Week one done', createdAt: '2026-10-12T19:00:00Z' },
    { uri: `at://${me}/to.atpota.tracker.comment/3d`, did: me, text: 'Just now', createdAt: '2026-10-18T20:20:00Z' },
  ]
  const notes = N.mergeNotes(read, kept, me)
  eq(notes.map((n) => n.text), ['Week one done', 'Out in the rain', 'Just now'])
  eq(notes.map((n) => n.mine), [true, false, true])
  // A space read and the post's answer name the same record the same way.
  const sp = 'at://did:plc:me/space/to.atpota.tracker.group/3grp'
  const inSpace = N.mergeNotes(
    [{ uri: `${sp}/did:plc:rowan/to.atpota.tracker.comment/3x`, did: 'did:plc:rowan', text: 'Go crew', createdAt: '2026-10-18T07:00:00Z' }],
    [{ uri: `${sp}/did:plc:rowan/to.atpota.tracker.comment/3x`, did: 'did:plc:rowan', text: 'Go crew', createdAt: '2026-10-18T07:00:00Z' }],
    me,
  )
  eq(inSpace.length, 1)
  eq(N.noteAuthor(notes[0]), 'You')
  eq(N.noteAuthor(notes[1], { displayName: 'Mira Okafor', handle: 'mira.bsky.social' }), 'Mira Okafor')
  eq(N.noteAuthor(notes[1], { displayName: '', handle: 'mira.bsky.social' }), '@mira.bsky.social')
  eq(N.noteAuthor(notes[1], null), 'Someone')
  eq(N.noteAuthor(notes[1], null, { space: true }), 'A member')
  eq(N.notesPrivacy({ visibility: 'public' }), 'Notes are public, like the challenge.')
  eq(N.notesPrivacy({ visibility: 'unlisted' }), 'Notes show to anyone who opens the challenge.')
  eq(N.notesPrivacy({ visibility: 'unlisted' }, { space: true }), '', 'a group says it under its standings')
})


/* ---- the owner's edit and leaving (utils/challengeEdit.js) ---- */

check('who else is in it: everyone less you, unknown stays unknown', () => {
  eq(E.othersJoined(6, true), 5)
  eq(E.othersJoined(1, true), 0)
  eq(E.othersJoined(0, false), 0)
  eq(E.othersJoined(null, true), null)
})

check('edit locks: before it starts and nobody else is in, everything moves', () => {
  const m = E.editModel(november, { now, others: 0 })
  eq([m.start.editable, m.end.editable, m.target.editable], [true, true, true])
  eq(m.start.min, '2026-10-18', 'never in the past')
  eq(m.target, { kind: 'amount', value: 100, unit: 'km', step: 0.1, editable: true, reason: '' })
})

check('edit locks: someone else joined, so the start and target stay and the end only moves later', () => {
  const m = E.editModel(november, { now, others: 213 })
  eq([m.start.editable, m.start.reason], [false, E.LOCK.joined])
  eq([m.target.editable, m.target.reason], [false, E.LOCK.joined])
  eq([m.end.editable, m.end.reason, m.end.min], [true, E.LOCK.laterOnly, '2026-11-30'])
  const unknown = E.editModel(november, { now, others: null })
  eq([unknown.start.reason, unknown.target.reason], [E.LOCK.unknown, E.LOCK.unknown], 'while who joined can’t be read')
  eq([unknown.end.editable, unknown.end.reason, unknown.end.min], [true, E.LOCK.laterUnknown, '2026-11-30'], 'the end only moves later, and says why without claiming anyone joined')
  const base = { name: 'x', about: '', start: '2026-11-01', end: '2026-11-20', target: '' }
  eq(E.editFields(november, base, unknown).problem.message, E.LOCK.laterUnknown, 'an earlier end says the same words')
})

check('edit locks: running, the start is fixed and the end never goes into the past', () => {
  const m = E.editModel(autumn, { now, others: 0 })
  eq([m.start.editable, m.start.reason], [false, E.LOCK.started])
  eq([m.end.editable, m.end.min], [true, '2026-10-18'])
  eq(m.target, null, 'a race to the most has no target to edit')
  const done = E.editModel(autumn, { now: new Date('2026-11-03T10:00'), others: 0 })
  eq([done.start.editable, done.end.editable], [false, false])
})

check('edit fields: only what changed, the target stored at the template scale', () => {
  const m = E.editModel(november, { now, others: 0 })
  const draft = { name: '  120 km in November ', about: 'Canal loop counts.', start: '2026-11-01', end: '2026-11-30', target: '120' }
  const { fields, problem } = E.editFields(november, draft, m)
  eq(problem, null)
  eq(fields.name, '120 km in November')
  eq(fields.description, 'Canal loop counts.')
  eq(fields.startDate, undefined, 'unchanged dates are not written')
  eq(fields.goal.targetValue, 1200, 'km at scale 1')
  eq(fields.goal.type, november.value.goal.type, 'the kind of goal stays')
  const moved = E.editFields(november, { ...draft, start: '2026-11-02', end: '2026-12-02' }, m).fields
  eq([moved.startDate, moved.endDate], [G.dayIso('2026-11-02'), G.dayIso('2026-12-02')])
})

check('edit fields: problems name their field', () => {
  const m = E.editModel(november, { now, others: 0 })
  const base = { name: 'x', about: '', start: '2026-11-01', end: '2026-11-30', target: '100' }
  eq(E.editFields(november, { ...base, name: '  ' }, m).problem.field, 'name')
  eq(E.editFields(november, { ...base, end: '2026-10-30' }, m).problem.field, 'end')
  eq(E.editFields(november, { ...base, start: '2026-10-01' }, m).problem.field, 'start')
  eq(E.editFields(november, { ...base, target: '0' }, m).problem.field, 'target')
  const joined = E.editModel(november, { now, others: 3 })
  eq(E.editFields(november, { ...base, end: '2026-11-20' }, joined).problem.message, E.LOCK.laterOnly, 'only later once people joined')
  const locked = E.editFields(november, { ...base, target: '500', start: '2026-11-05' }, joined)
  eq([locked.problem, locked.fields.goal, locked.fields.startDate], [null, undefined, undefined], 'locked fields are never written')
})

check('targets: hours for time, whole entries for a list', () => {
  const t = { value: { substrate: 'time', goal: { type: 'reach', targetValue: 36000 } } }
  eq(E.targetField(t.value).value, 10)
  eq(E.targetToStored(t.value, 12.5), 45000)
  const l = { value: { substrate: 'list', goal: { type: 'reach', basis: 'count', targetValue: 30 } } }
  eq([E.targetField(l.value).kind, E.targetField(l.value).unit], ['count', 'entries'])
  eq(E.targetToStored(l.value, 31.7), 31)
})

check('leaving: only a copy made for it may go too, with the honest count', () => {
  const clone = { value: { challenge: november.uri, joinedVia: 'clone' } }
  const copy = { uri: 'at://me/to.atpota.tracker.number/c', value: { name: '100 km in November', source: { uri: november.uri } } }
  eq(E.leaveModel({ challenge: november, participation: clone, tracker: copy, entries: new Array(12).fill({}) }), { copy: true, entries: 12, label: 'Also delete my copy (12 entries)', also: 0, note: '' })
  eq(E.leaveModel({ challenge: november, participation: clone, tracker: copy, entries: [{}] }).label, 'Also delete my copy (1 entry)')
  eq(E.leaveModel({ challenge: november, participation: clone, tracker: copy, entries: [] }).label, 'Also delete my copy (nothing logged yet)')
  eq(E.leaveModel({ challenge: autumn, participation: { value: { joinedVia: 'bind' } }, tracker: run, entries: [] }).copy, false, 'your own tracker is never offered')
  eq(E.leaveModel({ challenge: november, participation: clone, tracker: { value: { source: { uri: 'at://else' } } } }).copy, false, 'a copy of something else stays')
  // The copy is public and set up like it, so another challenge may count with it too (D-3).
  const other = { value: { challenge: 'at://ana/to.atpota.tracker.challenge/dec', tracker: copy.uri } }
  const mineToo = [{ value: { ...clone.value, tracker: copy.uri } }, other, { value: { challenge: 'at://x/c/y', tracker: 'at://me/to.atpota.tracker.number/else' } }]
  const named = E.leaveModel({ challenge: november, participation: clone, tracker: copy, participations: mineToo, nameOf: (u) => (u === other.value.challenge ? 'December climb' : '') })
  eq([named.label, named.also, named.note], ['Also delete my copy (nothing logged yet)', 1, 'It also counts for December climb.'], 'a copy that counts elsewhere says where')
  eq(E.leaveModel({ challenge: november, participation: clone, tracker: copy, participations: mineToo }).note, 'It also counts for another challenge.', 'unnamed: another challenge')
  const two = [...mineToo, { value: { challenge: 'at://b/c/z', tracker: copy.uri } }]
  eq(E.leaveModel({ challenge: november, participation: clone, tracker: copy, participations: two }).note, 'It also counts for 2 other challenges.')
  eq(E.leaveModel({ challenge: november, participation: clone, tracker: copy, participations: [{ value: { ...clone.value, tracker: copy.uri } }] }).note, '', 'only this one: no note')
})

/* ---- the two kinds of group (decision D-24, design §7) ---- */

const V = await import('../src/utils/spacesView.js')
const { SPACE_COPY, SPACE_TYPES, CLOSED_SPACE_CODES: CLOSED_SPACE_CODES_K2 } = await import('../src/constants/spaces.js')
const { buildSpaceUri, hostedSpaceUri } = await import('../src/utils/spaceUri.js')
const { APP_NAME } = await import('../src/constants/app.js')

const ME = 'did:plc:me'
const ownUri = (authority = ME, skey = '3kp2abcdefghi') => buildSpaceUri(authority, SPACE_TYPES.group, skey)
const GROUP_DID = 'did:plc:rainshadow'
const hostedUri = hostedSpaceUri(GROUP_DID)
const HANDLE = 'rainshadow-riders.opensocial.fyi'
// Group words never name the machinery (design §7): a group is never a
// "space", and nothing says credential, scope, PDS or repo. "A private
// space" and "Private spaces" are the feature's own names, and stay.
function plainWords(text, msg = '') {
  const t = String(text || '')
  ok(!/—/.test(t), `${msg}: no em dash in "${t}"`)
  ok(!/\b(credential|scope|PDS|repo)\b/i.test(t), `${msg}: no machinery in "${t}"`)
  const bare = t.replace(/private spaces?/gi, '').replace(/A space limits/g, '')
  ok(!/\bspaces?\b/i.test(bare), `${msg}: a group is never a space, in "${t}"`)
}

check('group kinds: the host names itself, the lookup says what it tells', () => {
  eq(V.hostLabel('https://opensocial.fyi/'), 'opensocial.fyi')
  eq(V.hostLabel(''), 'opensocial.fyi', 'the default host')
  eq(V.hostedLookUpTitle(), 'Your groups on opensocial.fyi')
  eq(V.hostedLookUpTitle('groups.example', { setting: true }), 'Look up my groups on groups.example')
  eq(V.hostedLookUpWords(), SPACE_COPY.hostedLookUp, 'the owner’s line, verbatim')
  eq(V.hostedLookUpWords('https://groups.example'), 'This asks groups.example which groups you’re in.')
  const w = V.hostedReadWords()
  eq(w, {
    loading: 'Looking up your groups on opensocial.fyi',
    failed: 'Couldn’t look up your groups on opensocial.fyi.',
    offline: 'Looking up your groups on opensocial.fyi needs a connection.',
    truncated: 'You’re in more groups on opensocial.fyi than this shows.',
  })
  for (const [k, t] of Object.entries(w)) plainWords(t, `hostedReadWords.${k}`)
})

check('group kinds: a row on Groups and challenges reads its kind', () => {
  const own = { uri: ownUri(), kind: 'own', mine: true }
  eq(V.groupListLine(own, { members: 3, together: '361 km together' }), '3 members · 361 km together')
  eq(V.groupListLine(own, { members: 3, running: 'Autumn kilometres' }), '3 members · Autumn kilometres')
  eq(V.groupListLine(own, { idle: true }), 'Nothing running yet', 'nothing running, nothing being read')
  eq(V.groupListLine(own, {}), '', 'still being read: no false "Nothing running yet"')
  const hosted = { uri: hostedUri, kind: 'hosted', handle: HANDLE, added: true, private: true }
  eq(V.groupListLine(hosted, { members: 12 }), `${HANDLE} · 12 members`, 'a group host’s reads its handle')
  eq(V.groupListLine(hosted, { members: 12, together: '103 km together' }), `${HANDLE} · 12 members · 103 km together`)
  eq(V.groupListLine({ ...hosted, added: false }, { members: 12 }), 'Not added yet')
  eq(V.groupListLine({ ...hosted, added: false, stuck: true }), 'Didn’t finish adding')
  eq(V.groupListLine({ ...own, refused: 'not-member' }, { members: 3, idle: true }), 'Not open to you', 'closed to you, said')
  eq(V.groupListLine({ ...own, refused: 'deleted' }), 'Deleted')
  eq(V.groupListLine({ ...hosted, deactivated: true }), 'Switched off')
  eq(V.groupListLine({ ...hosted, vouched: false }), 'Not open to you', 'the host no longer lists you')
  eq(V.groupListLine({ ...own, refused: 'scope' }, { members: 3 }), '3 members', 'a refusal that isn’t "closed" is the gate’s to word')
  eq(V.rowClosedCode({ ...hosted, vouched: null }), null, 'a host that didn’t say is no answer')
  // Your own listing names it, the host hasn't answered for it: never "Not added yet".
  const unknown = { uri: hostedUri, kind: 'hosted', known: false, added: false, joined: true }
  eq(V.groupListLine(unknown, { members: 3, idle: true }), '', 'still being read: nothing yet')
  eq(V.groupListLine(unknown, { hostDown: true }), 'Its host didn’t answer')
  eq(V.spacesGroupLine(unknown), '')
  eq(V.spacesGroupLine(unknown, { hostDown: true }), 'Its host didn’t answer')
})

check('group kinds: a row on Private spaces', () => {
  eq(V.spacesGroupLine({ kind: 'own', mine: true, members: 3 }), 'Yours · 3 members')
  eq(V.spacesGroupLine({ kind: 'own', mine: false, members: 2 }), 'You’re a member · 2 members')
  eq(V.spacesGroupLine({ kind: 'hosted', handle: HANDLE, added: true, members: 12 }), `${HANDLE} · 12 members`)
  eq(V.spacesGroupLine({ kind: 'hosted', handle: HANDLE, added: false }), 'Not added yet')
  eq(V.spacesGroupLine({ kind: 'hosted', handle: HANDLE, added: false, stuck: true }), 'Didn’t finish adding')
  eq(V.spacesGroupLine({ kind: 'own', mine: false, refused: 'not-member' }), 'Not open to you')
  eq(V.spacesGroupLine({ kind: 'hosted', added: true, deactivated: true }), 'Switched off')
})

check('group kinds: the page’s head, before and after its name', () => {
  eq(V.groupKicker({ kind: 'own' }, 3), 'Private group · 3 members')
  eq(V.groupKicker({ kind: 'own' }, null), 'Private group', 'an unknown count is never a false 0')
  eq(V.groupKicker({ kind: 'hosted', handle: HANDLE }, 12), `${HANDLE} · 12 members`)
  eq(V.groupKicker({ kind: 'hosted' }, 0), '', 'no handle yet: the title says “A group” already')
  eq(V.groupWaitTitle('own'), 'A private group')
  eq(V.groupWaitTitle('hosted'), 'A group', 'a group host’s may be open to anyone')
})

check('group kinds: a link that isn’t yours asks first', () => {
  const own = V.openGroupWords('own', { handle: 'mira.bsky.social', did: 'did:plc:mira' })
  eq(own, { title: 'Open this group?', address: { title: 'A private group', subtitle: 'Made by @mira.bsky.social' }, line: SPACE_COPY.openUnknown, open: 'Open it' })
  eq(V.openGroupWords('own', { did: 'did:plc:mira' }).address.subtitle, 'Made by did:plc:mira', 'no profile: its DID')
  eq(V.openGroupWords('hosted', { handle: HANDLE, did: GROUP_DID }).address, { title: 'A group', subtitle: HANDLE })
  eq(V.openGroupWords('hosted', { did: GROUP_DID }).address.subtitle, GROUP_DID, 'no handle: its DID')
  plainWords(own.line, 'openUnknown')
})

check('group kinds: why a group can’t be shown, by its code', () => {
  eq(V.groupRefusedPage('not-member'), { title: 'This group isn’t open to you', line: 'It may have been deleted, or you’re not in it.' })
  eq(V.groupRefusedPage('closed-to-members'), { title: `${APP_NAME} isn’t open to this group’s members right now`, line: 'Its admins can change that on the group’s site.' })
  eq(V.groupRefusedPage('deleted'), { title: 'This group was deleted', line: '' })
  eq(V.groupRefusedPage('deactivated'), { title: 'This group is switched off', line: '' })
  eq(V.groupRefusedPage('unknown-host').line, `It’s on a server ${APP_NAME} doesn’t know.`, 'the title already says this group')
  eq(V.groupRefusedPage('app-refused').line, `It doesn’t let ${APP_NAME} open it.`)
  eq(V.groupRefusedPage('version').line, `It’s on a server ${APP_NAME} can’t read yet.`)
  eq(V.groupRefusedPage('scope').title, 'Sign in again to open it')
  ok(/Sign out and back in/.test(V.groupRefusedPage('scope').line), 'scope: sign in again')
  // Spaces off on this account: the Private spaces gate's own words.
  const gate = V.spaceGate({ status: 'unsupported', reason: 'env-off' })
  eq(V.groupRefusedPage('unsupported', gate), { title: 'Groups aren’t available here', line: `${gate.line} ${gate.after}` })
  eq(V.groupRefusedPage('unsupported').title, 'Groups aren’t available here', 'no gate given: still worded')
  for (const code of ['not-member', 'closed-to-members', 'deleted', 'deactivated', 'unknown-host', 'app-refused', 'version', 'scope', 'unsupported', 'anything']) {
    const p = V.groupRefusedPage(code, gate)
    ok(p.title, `${code}: a title`)
    plainWords(p.title, code)
    plainWords(p.line, code)
  }
})

check('the refused gate has a way back: once the sign-in server allows it, a new sign-in (wave 6 U10, FE2)', () => {
  const g = V.spaceGate({ status: 'unsupported', reason: 'refused' })
  eq([g.reason, g.canRecheck], ['refused', false], 'nothing a check can change')
  eq(g.after, 'Once it does, sign out and back in to use them.')
  plainWords(g.after, 'refused after')
  // Groups and New group show it after the line, as for the other gates.
  eq(V.groupRefusedPage('unsupported', g).line, `${g.line} ${g.after}`)
})

check('group kinds: "unsupported" where private spaces work, or where the check had no answer', () => {
  const ready = V.spaceGate({ supported: true })
  // Spaces work: it's this group, never "your account's server doesn't offer them".
  const off = V.groupRefusedPage('unsupported', ready, { hostedOff: true })
  eq(off, { title: 'This group can’t be opened here', line: 'Groups on other servers aren’t available on this account.' }, 'a group host this sign-in can’t reach')
  eq(V.groupRefusedPage('unsupported', ready).line, `It’s on a server ${APP_NAME} can’t read yet.`, 'a server that can’t be read')
  ok(!/doesn’t offer/.test(V.groupRefusedPage('unsupported', ready).line), 'never the account’s gate words when the gate is open')
  // No answer from the check isn't a no (architecture rule 9): it says so and offers Check again.
  const none = V.groupRefusedPage('unsupported', V.spaceGate({ status: 'unsupported', reason: null }))
  eq([none.title, none.recheck], ['Couldn’t check whether groups work here', true])
  ok(!/aren’t available/.test(none.title), 'no answer: never "aren’t available"')
  eq(V.groupRefusedPage('unsupported', V.spaceGate({ status: 'unsupported', reason: null }, { online: false })).line, 'You’re offline. Checking needs a connection.')
  eq(V.groupRefusedPage('unsupported', V.spaceGate({ status: 'unsupported', reason: 'pds' })).recheck, undefined, 'a real no has no Check again here')
  for (const p of [off, none]) {
    plainWords(p.title, 'unsupported')
    plainWords(p.line, 'unsupported')
  }
})

check('group kinds: a group named by its handle never says it twice, and one no host knows says so', () => {
  const named = { uri: hostedUri, kind: 'hosted', handle: HANDLE, name: HANDLE, added: true, private: true, known: true }
  eq(V.groupListLine(named, { members: 3 }), '3 members', 'the title is the handle already')
  eq(V.spacesGroupLine({ ...named, members: 3 }), '3 members')
  eq(V.groupKicker(named, 3), '3 members')
  eq(V.groupListLine({ ...named, name: 'Rainshadow riders' }, { members: 3 }), `${HANDLE} · 3 members`, 'a display name keeps the handle beside it')
  eq(V.spacesGroupLine({ ...named, name: 'Rainshadow riders', members: 3 }), `${HANDLE} · 3 members`)
  const nowhere = { uri: hostedUri, kind: 'hosted', known: false, joined: true, hostRefused: 'unknown-host' }
  eq(V.groupListLine(nowhere, { idle: true }), 'Can’t be opened here')
  eq(V.spacesGroupLine(nowhere, { hostDown: true }), 'Can’t be opened here', 'its own host’s answer, not the lookup’s')
  plainWords(V.groupListLine(nowhere), 'unknown host')
})

check('group kinds: members, their place, the people not joined yet', () => {
  eq(V.memberRoleWords({ did: ME }, { authority: ME }), 'Owner')
  eq(V.memberRoleWords({ did: 'did:plc:a', owner: true }), 'Owner')
  eq(V.memberRoleWords({ did: 'did:plc:a', roles: ['member', 'admin'] }), 'Admin', 'a group host’s admin')
  eq(V.memberRoleWords({ did: 'did:plc:a', roles: ['member'] }), '')
  eq(V.ADDED_NOT_JOINED, 'Added, hasn’t joined yet')
  const list = [
    { did: 'did:plc:b', joined: true },
    { did: ME, joined: true, owner: true },
    { did: 'did:plc:c', joined: false },
    { did: 'did:plc:b', joined: true },
    { did: 'did:plc:d', joined: false },
  ]
  const split = G.splitMembers(list, ME)
  eq(split.joined.map((m) => m.did), [ME, 'did:plc:b'], 'the owner first, each once')
  eq(split.pending.map((m) => m.did), ['did:plc:c', 'did:plc:d'], 'added, not joined, in order')
  eq(G.splitMembers([{ did: 'did:plc:x', handle: 'x', roles: ['admin'], joined: true }], null).joined.length, 1, 'a group host’s roster is everyone in it')
  eq(G.splitMembers(null), { joined: [], pending: [] })
})

check('group kinds: the lists’ order and what Invite does in each', () => {
  const rows = [
    { uri: 'h-not', kind: 'hosted', added: false },
    { uri: 'o-in', kind: 'own', mine: false },
    { uri: 'h-gone', kind: 'hosted', added: true, vouched: false },
    { uri: 'h-added', kind: 'hosted', added: true },
    { uri: 'o-mine', kind: 'own', mine: true },
    { uri: 'o-gone', kind: 'own', mine: false, refused: 'deleted' },
    { uri: 'o-mine-2', kind: 'own', mine: true },
  ]
  eq(G.sortGroupRows(rows).map((g) => g.uri), ['o-mine', 'o-mine-2', 'o-in', 'h-added', 'h-not', 'h-gone', 'o-gone'])
  // wave 6d K2: every closed code sorts a row with the closed ones, as its page reads it.
  const more = [
    { uri: 'o-version', kind: 'own', mine: false, refused: 'version' },
    { uri: 'h-app', kind: 'hosted', added: true, refused: 'app-refused' },
    { uri: 'h-unknown', kind: 'hosted', added: true, hostRefused: 'unknown-host' },
    { uri: 'o-scope', kind: 'own', mine: false, refused: 'scope' },
    { uri: 'h-ok', kind: 'hosted', added: true },
  ]
  eq(G.sortGroupRows(more).map((g) => g.uri), ['o-scope', 'h-ok', 'o-version', 'h-app', 'h-unknown'], 'version, app-refused and a host’s unknown-host sort last; scope is no closed code')
  eq(G.inviteMode(null, ME), 'public')
  eq(G.inviteMode(ownUri(ME), ME), 'add', 'a group you made: add them')
  eq(G.inviteMode(ownUri('did:plc:mira'), ME), 'link', 'someone else’s group: its link')
  eq(G.inviteMode(hostedUri, ME), null, 'a group host’s: its admins run it')
  eq(G.inviteMode(ownUri(ME), null), 'link', 'no account known: never add')
  for (const code of ['not-member', 'closed-to-members', 'deleted', 'deactivated', 'unknown-host', 'app-refused', 'version']) ok(G.isClosedCode(code), `${code} closes it`)
  for (const code of ['scope', 'unsupported', 'unreachable', 'not-granted', null, '']) ok(!G.isClosedCode(code), `${code} doesn’t close it`)
})

check('wave 6d K2: the groups’ closed codes are CLOSED_SPACE_CODES, code for code', () => {
  eq([...G.CLOSED_CODES].sort(), [...CLOSED_SPACE_CODES_K2].sort(), 'utils/groups.js#CLOSED_CODES copies constants/spaces.js#CLOSED_SPACE_CODES')
  for (const code of CLOSED_SPACE_CODES_K2) ok(G.isClosedCode(code), `${code}: the page offers Delete what I wrote and the row sorts last`)
})

check('group kinds: what you hold in a group, for Delete what I wrote', () => {
  const space = ownUri('did:plc:mira')
  const spaceOf = (r) => r?.space || null
  const store = {
    trackers: [
      { uri: 't1', space },
      { uri: 't2', space },
      { uri: 't3', space: null },
    ],
    entriesByTracker: { t1: [{}, {}], t2: [{}], t3: [{}, {}, {}] },
    challenges: [{ uri: 'c1', space }],
    participations: [{ uri: 'p1', space }, { uri: 'p2', space: null }],
    folders: [{ uri: 'f1', space: 'elsewhere' }],
  }
  eq(G.myRecordsIn(space, store, spaceOf), { trackers: 2, entries: 3, other: 2 })
  eq(G.myRecordsIn(null, store, spaceOf), { trackers: 0, entries: 0, other: 0 })
  eq(V.deleteMyDataWords(G.myRecordsIn(space, store, spaceOf)).description, 'Your 2 trackers, 3 entries and 2 other records in it go for good. What others have already read can’t be recalled.')
})

check('group kinds: one privacy note, its lead for the kind of group', () => {
  eq(V.pickedGroupLead(null), SPACE_COPY.ownGroupLead, 'a new group is one this app makes')
  eq(V.pickedGroupLead({ kind: 'hosted' }), SPACE_COPY.hostedLead)
  eq(V.pickedGroupLead({ kind: 'own' }, { leaves: true, setupName: 'Run' }), `${SPACE_COPY.ownGroupLead} Its members see how Run is set up.`)
  eq(V.spaceChoiceLead({ kind: 'personal' }), '', 'your own space: the card already says only you')
  eq(V.spaceChoiceLead(null), '')
  eq(V.spaceChoiceLead({ kind: 'own' }), SPACE_COPY.ownGroupLead)
  eq(V.spaceChoiceLead({ kind: 'hosted', open: false }), SPACE_COPY.hostedLead)
  eq(V.groupsNoteLead([{ kind: 'own' }]), 'Only members can open a group.')
  eq(V.groupsNoteLead([]), 'Only members can open a group.')
  eq(V.groupsNoteLead([{ kind: 'own' }, { kind: 'hosted' }]), 'Only members can open a group, unless its admins open it to anyone.')
  // A group is never called a space (wave 6 U9).
  eq(V.groupsNoteLead([{ kind: 'own' }], { standings: true }), 'Only members can open a group and see its standings.')
  ok(!/space/i.test(V.groupsNoteLead([{ kind: 'own' }], { standings: true })), 'the standings lead never says space')
  eq(V.hostedStandingsLead(null), SPACE_COPY.hostedLead)
  eq(V.hostedStandingsLead({ open: true }), SPACE_COPY.hostedOpen, 'opened to anyone: said in place of the lead')
  for (const t of [SPACE_COPY.ownGroupLead, SPACE_COPY.hostedLead, SPACE_COPY.hostedOpen, SPACE_COPY.inviteSend, V.groupsNoteLead([{ kind: 'hosted' }])]) plainWords(t, 'a lead')
})

check('group kinds: joining a challenge in a group says who sees it', () => {
  const c = { uri: `${ownUri('did:plc:mira')}/did:plc:mira/to.atpota.tracker.challenge/c1`, value: november.value }
  eq(G.joinSentence(c), 'Joining shows your name and November km to the group’s members. Leave any time; what you log stays yours.')
  const h = { uri: `${hostedUri}/did:plc:mira/to.atpota.tracker.challenge/c1`, value: november.value }
  eq(G.joinSentence(h, { open: true }), 'Anyone can read this group, so your name and November km show to anyone who opens it. Leave any time; what you log stays yours.')
  eq(G.joinSentence(november, { open: true }), G.joinSentence(november), 'a public challenge is public either way')
})

check('group kinds: the toasts after a group’s writes', () => {
  eq(V.groupDoneWords('app', { name: 'Rainshadow Riders' }), `${APP_NAME} is in Rainshadow Riders now.`)
  eq(V.groupDoneWords('joined', { name: 'Crew' }), 'You’re in Crew now.')
  eq(V.groupDoneWords('added', { name: 'Crew', count: 1, who: 'Mira' }), 'Added Mira to Crew.')
  eq(V.groupDoneWords('added', { name: 'Crew', count: 3 }), 'Added 3 people to Crew.')
  eq(V.groupDoneWords('cleared', { name: '' }), 'What you wrote in the group is deleted.')
  eq(V.inviteeWords('Crew'), 'You were added to Crew.')
  ok(/manage|change or delete/.test(V.wildcardWords()), 'the wide sign-in says what it lets the app do')
  plainWords(V.wildcardWords().replace(/private space/g, 'private space'), 'wildcard')
  // The add's words (the data layer's), for the page's not-added and stuck states.
  eq(V.hostedStateWords({ kind: 'hosted', added: false, canAdd: false }), { line: `An admin of the group can add ${APP_NAME}.` })
  eq(V.hostedStateWords({ kind: 'hosted', added: false, canAdd: true }).action, `Add ${APP_NAME} to this group`)
  eq(V.hostedStateWords({ kind: 'hosted', stuck: true }).line, `Adding ${APP_NAME} didn’t finish, or the group removed it. Its admins can sort it out on the group’s site.`)
})

check('group kinds: every way adding this app to a group can be refused', () => {
  eq(V.addAppRefusedWords('forbidden'), `An admin of the group can add ${APP_NAME}.`, 'the host says you may not')
  eq(V.addAppRefusedWords('deactivated'), 'This group is switched off.')
  eq(V.addAppRefusedWords('unknown-host'), `This group is on a server ${APP_NAME} doesn’t know.`)
  eq(V.addAppRefusedWords('stuck'), V.hostedStateWords({ kind: 'hosted', stuck: true }).line)
  eq(V.addAppRefusedWords('offline'), 'Adding it needs a connection.')
  eq(V.addAppRefusedWords(null), 'Couldn’t add it to the group. Try again.')
  eq(V.addAppRefusedWords('error'), 'Couldn’t add it to the group. Try again.', 'no answer: worth another go')
  // A definite no never says to try again (wave 4 still open).
  eq(V.addAppRefusedWords('not-member'), 'This group isn’t open to you.', 'it no longer lists you')
  eq(V.addAppRefusedWords('version'), 'Couldn’t add it to the group.', 'a refusal it has no words for')
  for (const c of ['forbidden', 'deactivated', 'unknown-host', 'not-member', 'stuck', 'version']) ok(!/Try again/.test(V.addAppRefusedWords(c)), `${c}: no Try again`)
  for (const c of ['forbidden', 'deactivated', 'unknown-host', 'stuck', 'offline', null]) plainWords(V.addAppRefusedWords(c), `addAppRefusedWords(${c})`)
})

/* ==========================================================================
   Wave 4: partial boards, held records, the groups list, people by DID
   ========================================================================== */

// A board two members heard from, a third whose server didn't answer.
const crew = { value: { substrate: 'number', goal: { type: 'reach', aggregation: 'sum', targetValue: 4000, direction: 'increase' }, template: { unit: 'km', scale: 1 } } }
const heard = G.rankRows(
  [
    { id: 'me', did: 'did:me', current: 37.9, you: true, status: { type: 'reach', current: 37.9, target: 400 } },
    { id: 'imani', did: 'did:imani', name: 'Imani', current: 16.3 },
  ],
  crew.value,
)

check('a partial board states no place, lead or total (U1)', () => {
  eq(G.rankedBoard({ ranked: heard, partial: false }).length, 2, 'a whole board ranks')
  eq(G.rankedBoard({ ranked: heard, partial: true }), [], 'a partial board ranks nobody')
  eq(G.rankedBoard(null), [], 'no board')
  eq(V.groupPlace(heard), { strong: '1st', rest: 'of 2' }, 'a whole board gives your place')
  eq(V.groupPlace(heard, { partial: true }), null, 'never a place among the members heard from')
  ok(/together/.test(V.boardLine(heard, crew.value)), 'a whole board sums the group')
  ok(!/together/.test(V.boardLine(heard, crew.value, { partial: true })), 'never a total over the members heard from')
  eq(G.gapWords(G.rankedBoard({ ranked: heard, partial: true }), crew.value), '', 'no lead')
  // The hero and a row give your own figure instead.
  eq(G.standingFor({ v: crew.value, status: heard[0].status, board: G.rankedBoard({ ranked: heard, partial: true }).length > 1 ? heard : null }), { strong: '37.9', rest: 'of 400 km', kind: 'target' })
  const rows = V.heardFromRows(heard.slice().reverse(), crew.value, { hrefFor: (did) => `/p/${did}` })
  eq(rows.map((r) => r.name), ['You', 'Imani'], 'yours first, then by name')
  ok(rows.every((r) => !('rank' in r) && !('fraction' in r)), 'no rank and no bar')
  eq(rows[1].href, '/p/did:imani')
  eq(rows[0].href, undefined, 'your own row links nowhere')
})

check('one partial line for a group page and a challenge (U2)', () => {
  eq(V.partialBoardWords(), 'Not every member could be read, so someone may be missing. Places show once they can be.')
  plainWords(V.partialBoardWords(), 'partialBoardWords')
})

check('no groups only once your own listing came back whole (U10)', () => {
  eq(V.groupsListState({ count: 2, listing: 'loading' }), 'list', 'rows show whatever the listing says')
  eq(V.groupsListState({ count: 0, listing: 'idle' }), 'waiting')
  eq(V.groupsListState({ count: 0, listing: 'loading' }), 'waiting')
  eq(V.groupsListState({ count: 0, listing: 'error' }), 'failed')
  eq(V.groupsListState({ count: 0, listing: 'ready' }), 'none')
  eq(V.groupsListState({ count: 0, listing: 'ready', hostWaits: true }), 'host')
  eq(V.groupsListState({}), 'waiting', 'nothing known is not none')
})

const inGroup = (held) => ({ uri: 'at://did:me/space/to.atpota.tracker.group/3abc/did:me/to.atpota.tracker.number/3xyz', held, value: { name: 'Track laps' } })
const inPersonal = (held) => ({ uri: 'at://did:me/space/to.atpota.tracker.personal/self/did:me/to.atpota.tracker.number/3xyz', held, value: { name: 'Pulse' } })

check('a tracker in a group closed to you: one line, and it locks its writes (U6)', () => {
  for (const code of ['not-member', 'closed-to-members', 'deleted', 'deactivated', 'unknown-host', 'app-refused', 'version']) {
    eq(V.heldKind(code), 'closed', code)
    const lock = V.closedLockOf(inGroup(code))
    ok(lock && lock.code === code, `${code} locks`)
    // "edit", not "change": Delete (More) and Stop on a running clock still work beside it.
    ok(/so you can’t log to it or edit it\.$/.test(lock.line), `${code}: says what it means`)
    plainWords(lock.line, `closedTrackerWords(${code})`)
  }
  eq(V.closedLockOf(inGroup('deleted')).line, 'The group it was in was deleted, so you can’t log to it or edit it.')
  eq(V.closedLockOf(inGroup('closed-to-members')).line, `${APP_NAME} isn’t open to its group’s members right now, so you can’t log to it or edit it.`)
  // Only a group is ever closed (spaceStore reads groups alone): a closed code
  // on your own space locks nothing, so a screen never holds what the store writes.
  eq(V.closedLockOf(inPersonal('not-member')), null, 'your own space is never closed')
  eq(V.heldRowOf(inPersonal('deleted')), '', 'and its row says nothing of a group')
  for (const code of [null, undefined, 'env-off', 'not-granted', 'refused', 'pds', 'scope', 'unsupported']) eq(V.closedLockOf(inGroup(code)), null, `${code} doesn't lock: its writes wait in the outbox`)
})

check('a tracker held under a definite no says it may be out of date (U7)', () => {
  for (const code of ['env-off', 'not-granted', 'refused', 'pds', 'scope', 'unsupported']) {
    eq(V.heldKind(code), 'stale', code)
    eq(V.heldRowOf(inGroup(code)), 'May be out of date', code)
  }
  eq(V.heldKind(null), null)
  eq(V.heldRowOf(inGroup(null)), '', 'read this session: nothing to say')
  eq(V.heldRowOf(inGroup('deleted')), 'Its group was deleted')
  eq(V.heldRowOf(inGroup('not-member')), 'Its group isn’t open to you')
  eq(V.heldRowOf(inGroup('deactivated')), 'Its group is switched off')
  eq(V.heldRowOf(inGroup('version')), 'Its group can’t be opened here')
  eq(V.heldSpacesLine({}), '', 'none held')
  eq(V.heldSpacesLine({ personal: 1 }), 'Your tracker in your private space shows as this device last had it.')
  eq(V.heldSpacesLine({ groups: 2 }), 'Your 2 trackers in groups show as this device last had them.')
  eq(V.heldSpacesLine({ personal: 1, groups: 2 }), 'Your 3 trackers in your private space and in groups show as this device last had them.')
  for (const w of [V.heldSpacesLine({ personal: 1, groups: 2 }), V.heldRowOf(inGroup('scope'))]) plainWords(w, 'held words')
  // I2: a space the read couldn't reach (5xx, a timeout, the page cap) holds its records as 'unreachable'.
  eq(V.heldKind('unreachable'), 'stale', 'unreachable is stale, never closed')
  eq(V.heldRowOf(inGroup('unreachable')), 'May be out of date', 'its row says so')
  eq(V.heldRowOf(inPersonal('unreachable')), 'May be out of date', 'in your own space too')
  eq(V.closedLockOf(inGroup('unreachable')), null, 'and nothing locks: its writes wait')
})

check('people are looked up by DID, never by place (U11)', () => {
  const rows = [
    { did: 'did:b', displayName: 'Bea' },
    { did: 'did:a', displayName: 'Ana' },
  ]
  const by = G.profilesByDid(rows)
  // The list changed (did:a moved first) before its profiles were read again: each keeps its own name.
  eq(['did:a', 'did:b'].map((d) => by.get(d)?.displayName), ['Ana', 'Bea'])
  eq(by.get('did:c'), undefined, 'a DID not read yet has no one else’s name')
  eq(G.profilesByDid(null).size, 0)
})

check('a stuck group: Add again says how it went (U4)', () => {
  // GroupPage's Add again: 'stuck' has its own line, a refusal its code's words.
  eq(V.addAppRefusedWords('forbidden'), `An admin of the group can add ${APP_NAME}.`)
  ok(V.hostedStateWords({ kind: 'hosted', stuck: true, canAdd: true }).line, 'the stuck line stays over Add again')
})

const { readFileSync } = await import('node:fs')
check('a replace on a visit’s first page keeps the visit (U9: nav.js#keepVisit)', () => {
  for (const f of ['src/screens/groups/NewGroup.jsx', 'src/screens/groups/NewChallenge.jsx', 'src/screens/groups/GroupPage.jsx', 'src/screens/challenge/Challenge.jsx']) {
    const src = readFileSync(new URL(`../${f}`, import.meta.url), 'utf8')
    const replaces = src.split('\n').filter((l) => /navigate\(.*replace: true/.test(l))
    ok(replaces.length > 0, `${f}: has its replaces`)
    for (const l of replaces) ok(/keepVisit\(/.test(l), `${f}: a replace keeps the visit: ${l.trim().slice(0, 90)}`)
  }
})

check('a partial board with nobody heard from never says nobody joined (wave 4 verify, V3)', () => {
  // A group page's challenge and a challenge's standings: `partial` holds
  // with no rows too, so the partial line shows rather than "Nobody in the
  // group has joined", and HeardFrom draws no empty list.
  const gp = readFileSync(new URL('../src/screens/groups/GroupPage.jsx', import.meta.url), 'utf8')
  ok(/const partial = !!board\.partial\n/.test(gp) && /!rows\.length && \(board\.error \|\| !partial\)/.test(gp), 'GroupPage: an empty partial board goes to the partial line')
  const ch = readFileSync(new URL('../src/screens/challenge/Challenge.jsx', import.meta.url), 'utf8')
  ok(/const partial = !!board\.partial && \(rows\.length > 0 \|\| !board\.error\)/.test(ch), 'Challenge: an empty partial board goes to the partial line')
  const hf = readFileSync(new URL('../src/screens/groups/HeardFrom.jsx', import.meta.url), 'utf8')
  ok(/rows\.length > 0 && \(/.test(hf), 'HeardFrom: no empty list')
})

check('joining a challenge in a group host’s group says what the host keeps (F3-3)', () => {
  const hostedC = { uri: 'at://did:plc:group/space/to.atpota.tracker.hostedGroup/self/did:plc:wren/to.atpota.tracker.challenge/3ridge', value: november.value }
  const ownC = { uri: 'at://did:plc:me/space/to.atpota.tracker.group/3kgroup/did:plc:me/to.atpota.tracker.challenge/3crew', value: november.value }
  const priv = V.joinPrivacy(hostedC, { kind: 'hosted', open: false })
  eq(priv.kind, 'space')
  ok(priv.text.startsWith(SPACE_COPY.hostedLead), 'it leads with the host keeping a copy and its admins deciding')
  eq(priv.text, `${SPACE_COPY.hostedLead} Joining shows your name and November km to everyone who can read the group. Leave any time; what you log stays yours.`)
  eq(V.joinPrivacy(hostedC, null).text, priv.text, 'its row not known: the lead, which says its admins can open it')
  eq(V.joinPrivacy(hostedC, { kind: 'hosted', open: true }).text, G.joinSentence(hostedC, { open: true }), 'opened to anyone: anyone sees it')
  eq(V.joinPrivacy(ownC, { kind: 'own' }).text, 'Joining shows your name and November km to the group’s members. Leave any time; what you log stays yours.', 'a group this app made')
  eq(V.joinPrivacy(november), { kind: 'public', text: G.joinSentence(november) }, 'a public challenge')
  plainWords(priv.text, 'joinPrivacy hosted')
})

check('starting a challenge in an existing group queues offline; only making one or adding people needs a connection (F3-5)', () => {
  const me = 'did:plc:me'
  const mine = 'at://did:plc:me/space/to.atpota.tracker.group/3kmine'
  const theirs = 'at://did:plc:imani/space/to.atpota.tracker.group/3ktheirs'
  const hosted = 'at://did:plc:group/space/to.atpota.tracker.hostedGroup/self'
  const people = [{ did: 'did:plc:rowan' }]
  eq(G.createNeedsNet({ where: 'public', invitees: people }, me), null, 'a public challenge')
  eq(G.createNeedsNet({ where: 'group', group: null }, me), 'group', 'a new group is made now')
  eq(G.createNeedsNet({ where: 'group', group: mine, invitees: people }, me), 'people', 'adding people to yours')
  eq(G.createNeedsNet({ where: 'group', group: mine, invitees: [] }, me), null, 'yours, nobody to add')
  eq(G.createNeedsNet({ where: 'group', group: theirs, invitees: people }, me), null, 'someone else’s group: nobody is added from here')
  eq(G.createNeedsNet({ where: 'group', group: hosted }, me), null, 'a group host’s group')
  eq(G.createNetWords('group'), 'You’re offline. Making a group needs a connection.')
  eq(G.createNetWords('people'), 'You’re offline. Adding people to the group needs a connection.')
  eq(G.createNetWords(null), '')
  const src = readFileSync(new URL('../src/screens/groups/NewChallenge.jsx', import.meta.url), 'utf8')
  ok(/if \(!online && netNeed\) \{/.test(src) && !/if \(!online\) \{\s*\n\s*pushToast\('Making a private group needs a connection\.'/.test(src), 'Create refuses offline only for what needs the network')
  ok(/const netLine = last && !online \? createNetWords\(netNeed\) : ''/.test(src) && /aria-describedby=\{describedBy\}/.test(src), 'and says so beside Create before it is pressed')
})

check('Look them up says what it asks which host (F3-7)', () => {
  const src = readFileSync(new URL('../src/screens/groups/Groups.jsx', import.meta.url), 'utf8')
  ok(/subtitle=\{<span id=\{wordsId\}>\{hostedLookUpWords\(host\)\}<\/span>\}/.test(src), 'the line has an id')
  ok(/aria-describedby=\{offline \? `\$\{wordsId\} \$\{netId\}` : wordsId\}/.test(src), 'the button is described by it, online and off')
})

check('a group’s members read in part says someone may be missing, with no count (wave 4 still open)', () => {
  eq(V.partialMembersWords(), 'Not every member could be read, so someone may be missing.')
  eq(V.partialChallengesWords(), 'Not every member could be read, so a challenge may be missing.')
  eq(V.shownMemberCount(3, { partial: true }), null, 'no count from a read in part')
  eq(V.shownMemberCount(3), 3)
  for (const w of [V.partialMembersWords(), V.partialChallengesWords()]) plainWords(w, 'partial words')
  const gp = readFileSync(new URL('../src/screens/groups/GroupPage.jsx', import.meta.url), 'utf8')
  ok(/const partial = !!sp\.membersPartialBySpace\?\.\[group\.uri\]/.test(gp) && /\{partialMembersWords\(\)\}/.test(gp), 'the members block reads membersPartialBySpace')
  ok(/kicker=\{groupKicker\(group, shownMemberCount\(group\.members, \{ partial: !!sp\.membersPartialBySpace\?\.\[uri\] \}\)\)\}/.test(gp), 'the head drops the count')
  ok(/group\.challengesPartial \? \(/.test(gp), 'an empty challenges read in part is never "Nothing running yet"')
  const gr = readFileSync(new URL('../src/screens/groups/Groups.jsx', import.meta.url), 'utf8')
  ok(/group\.challengesState === 'ready' && !group\.challengesPartial/.test(gr) && /shownMemberCount\(group\.members/.test(gr), 'Groups’ row the same')
})

check('Add again keeps focus only while its button is there (wave 4 still open)', () => {
  const gp = readFileSync(new URL('../src/screens/groups/GroupPage.jsx', import.meta.url), 'utf8')
  ok(/ref=\{againRef\}/.test(gp) && /if \(!againRef\.current\?\.isConnected\) document\.getElementById\('main'\)\?\.focus/.test(gp), 'a refusal that takes it away moves focus to the page')
})

check('Delete what I wrote isn’t offered again once it went through (I3)', () => {
  const gp = readFileSync(new URL('../src/screens/groups/GroupPage.jsx', import.meta.url), 'utf8')
  ok(/const holds = isClosedCode\(code\) && !sp\.cleared\?\.\[uri\] && /.test(gp), 'spaceStore’s cleared stops the offer while the store drops the records')
  // wave 6d K2: the delete is your own PDS's under your own sign-in, so it is
  // offered for every closed code, where this sign-in covers the group's type.
  ok(/const holds = isClosedCode\(code\) && !sp\.cleared\?\.\[uri\] && spaceTypeCovered\(parseSpaceUri\(uri\)\?\.type\) && /.test(gp), 'only where the sign-in can delete in that kind of group')
})

check('a standing with nothing logged reads nothing, never 0 (F4-n1)', () => {
  eq(G.readingOf(null), null, 'null is no reading')
  eq(G.readingOf(undefined), null)
  eq(G.readingOf(''), null)
  eq(G.readingOf(0), 0, 'a real 0 stays')
  eq(G.readingOf('71.4'), 71.4)
  const home = readFileSync(new URL('../src/screens/home/HomeChallenge.jsx', import.meta.url), 'utf8')
  ok(/const mine = readingOf\(status\?\.current\)/.test(home) && !/Number\(r\.current\) \|\| 0/.test(home), 'Home’s card: no "You 0 kg", no 0 for a member with nothing')
  const done = readFileSync(new URL('../src/screens/checkin/CheckinDone.jsx', import.meta.url), 'utf8')
  ok(/status && readingOf\(status\.current\) != null \? readingText\(/.test(done), 'a check-in’s summary: no "0 of 70 kg"')
})

check('the sync line passes why changes are held, explicitly (I6)', () => {
  const src = readFileSync(new URL('../src/app/SyncStatus.jsx', import.meta.url), 'utf8')
  ok(/heldWords\(sync\.held, sync\.heldWhy \|\| \{\}\)/.test(src), 'SyncStatus hands heldWords the counts by reason, never its default')
})

check('a record link into a group that isn’t yours asks before reading, on every page (wave 5c item 1)', () => {
  // The data layer answers 'confirm' and reads nothing (useSpaceRecord,
  // useActivityItem, loadGroupChallenges); each page asks with the group
  // page's words and Open it says to read (spaceStore#confirmSpaceLink).
  const read = (f) => readFileSync(new URL(`../${f}`, import.meta.url), 'utf8')
  const shared = read('src/screens/shared/SpaceLinkConfirm.jsx')
  ok(/openGroupWords\(kind,/.test(shared) && /words\.line/.test(shared) && /words\.open/.test(shared), 'the ask is worded by openGroupWords (SPACE_COPY.openUnknown)')
  ok(/<Screen name=\{name\}/.test(shared), 'it is drawn as the page’s own screen key')
  const rt = read('src/screens/tracker/RemoteTracker.jsx')
  ok(/if \(space && priv\.status === 'confirm'\) return <SpaceLinkConfirm name="tracker" uri=\{space\} back=\{back\} onOpen=\{priv\.open\} \/>/.test(rt), 'a member’s tracker asks, and Open it reads (useSpaceRecord#open)')
  ok(rt.indexOf("priv.status === 'confirm'") < rt.indexOf('if (!showable || blockHeld || blockFailed)'), 'before the “can’t be shown” line')
  const ac = read('src/screens/friends/Activity.jsx')
  ok(/confirm, open, cut(, refused)? \} = useActivityItem\(/.test(ac), 'a check-in reads confirm, open and cut')
  ok(/<SpaceLinkConfirm name="activity" uri=\{spaceOfUri\(routeUri\)\} back=\{back\} onOpen=\{open\} \/>/.test(ac), 'a check-in in a group asks, and Open it reads (useActivityItem#open)')
  ok(ac.indexOf('confirm && !card') < ac.indexOf('} else if (failed) {'), 'before the “didn’t load” line')
  const ch = read('src/screens/challenge/Challenge.jsx')
  ok(/const asks = !off && !signedOut && !local && !!space && spaceLinkState\(space, sp\) === 'confirm'/.test(ch), 'a challenge asks while its group isn’t open to read (and spaces work here: wave 6 U6)')
  ok(/confirmSpaceLink\(space\)\s*\n\s*retry\(\)/.test(ch), 'Open it says to, then reads again')
  ok(/if \(asks\) return <SpaceLinkConfirm name="challenge"/.test(ch) && ch.indexOf('if (asks)') < ch.indexOf('if (!challenge) return <Unavailable'), 'before “can’t be reached”')
  const gp = read('src/screens/groups/GroupPage.jsx')
  ok(/status === 'confirm'\) return <SpaceLinkConfirm uri=\{uri\}/.test(gp) && !/function ConfirmPage\(/.test(gp), 'the group page asks with the same page')
})

check('where private spaces don’t work, a group’s challenge can’t be opened here and never asks to open the group (wave 6 U6)', () => {
  const pds = V.spaceGate({ status: 'unsupported', reason: 'pds' })
  eq(V.unreadSpaceWords('challenge', { gate: pds, group: 'own' }), { title: 'This challenge can’t be opened here', line: 'It’s kept in a private group, and private spaces aren’t available on this account.' })
  const none = V.unreadSpaceWords('challenge', { gate: V.spaceGate({ status: 'unsupported', reason: null }), group: 'own' })
  eq([none.title, none.recheck], ['Couldn’t check whether groups work here', true], 'the check had no answer: not a no, Check again')
  eq(V.unreadSpaceWords('challenge', { gate: V.spaceGate({ supported: true }), group: 'own' }), null, 'spaces work: nothing stops the read')
  eq(V.unreadSpaceWords('challenge', { gate: V.spaceGate({ status: 'checking' }), group: 'own' }), null, 'still checking: nothing said yet')
  for (const w of [V.unreadSpaceWords('challenge', { gate: pds, group: 'own' }), none]) {
    plainWords(w.title, 'unread title')
    plainWords(w.line, 'unread line')
    ok(!/a private space\b/.test(w.line.replace('private spaces aren’t available', '')), `a group is never called a space: ${w.line}`)
  }
  const ch = readFileSync(new URL('../src/screens/challenge/Challenge.jsx', import.meta.url), 'utf8')
  ok(/const off = gate\?\.state === 'off' \? unreadSpaceWords\('challenge', \{ gate, group: groupKindOf\(space\) \}\) : null/.test(ch), 'the challenge page reads the gate')
  ok(/if \(off\) return <SpacesOff/.test(ch) && ch.indexOf('if (off) return') < ch.indexOf('if (asks) return'), 'and says so before it would ask')
})

check('a group page says “in part” once when its list and a board both came back in part, and Try again stays ink (wave 6 U7)', () => {
  eq(V.partialGroupPageWords({ list: true, boards: true }), 'Not every member could be read, so a challenge or someone’s figures may be missing. Places show once they can be.')
  eq(V.partialGroupPageWords({ list: true, boards: false }), null, 'only the list: its own line')
  eq(V.partialGroupPageWords({ list: false, boards: true }), null, 'only a board: its own line')
  plainWords(V.partialGroupPageWords({ list: true, boards: true }), 'merged partial line')
  const read = (f) => readFileSync(new URL(`../${f}`, import.meta.url), 'utf8')
  const gp = read('src/screens/groups/GroupPage.jsx')
  ok(/partialGroupPageWords\(\{ list: !!group\.challengesPartial, boards: partialBoards\.size > 0 \}\)/.test(gp), 'the block hears which boards came back in part')
  ok(/merged=\{!!mergedWords\}/.test(gp) && /line=\{!merged\}/.test(gp), 'a merged page draws no line under each board')
  ok(/onRetry=\{mergedWords \? retryAll : onRetry\}/.test(gp) && /for \(const uri of partialBoards\) boardRetries\.current\.get\(uri\)\?\.\(\)/.test(gp), 'its one Try again reads the list and every partial board again')
  ok(/\{line && \(\s*<ReadFailed/.test(read('src/screens/groups/HeardFrom.jsx')), 'HeardFrom leaves the line out when asked')
  // Try again is ink whatever a caller's class gives the line (Groups.module.css .line is dim).
  const rf = read('src/screens/friends/ReadFailed.jsx')
  const css = read('src/screens/friends/ReadFailed.module.css')
  ok(/className=\{s\.retry\}/.test(rf) && /\.line \.retry \{\s*color: var\(--ink\);/.test(css), 'ReadFailed’s Try again is ink')
  ok(/color: var\(--dim\)/.test(read('src/screens/groups/Groups.module.css')), '(the line class that dimmed it is still dim for plain notes)')
})

check('one of your trackers in a space this session doesn’t read is never “gone” (wave 6 U1)', () => {
  const at = (type, skey) => `at://${PREVIEW_DID}/space/${type}/${skey}/${PREVIEW_DID}/to.atpota.tracker.number/w`
  const personal = at('to.atpota.tracker.personal', 'self')
  const crew = at('to.atpota.tracker.group', '3kcrew')
  const ready = { status: 'ready', supported: true }
  eq(V.ownSpaceRecordState(personal, ready), null, 'read this session: gone is gone')
  eq(V.ownSpaceRecordState(`at://${PREVIEW_DID}/to.atpota.tracker.number/w`, { status: 'unsupported', reason: 'pds' }), null, 'not in a space: as the store says')
  eq(V.ownSpaceRecordState(crew, { status: 'checking' }), 'wait', 'the spaces check is out: wait')
  eq(V.ownSpaceRecordState(crew, { status: 'idle' }), 'wait')
  const off = V.ownSpaceRecordState(crew, { status: 'unsupported', reason: 'pds' })
  eq(off, { title: 'This tracker can’t be opened here', line: 'It’s kept in a private group, and private spaces aren’t available on this account.' }, 'spaces don’t work here')
  const uncovered = V.ownSpaceRecordState(crew, ready, { covered: false })
  eq(uncovered, { title: 'This tracker can’t be opened here', line: 'It’s kept in a private group. Sign out and back in to open it.' }, 'this sign-in doesn’t cover that kind of space')
  eq(V.ownSpaceRecordState(personal, ready, { covered: false }).line, 'It’s kept in your private space. Sign out and back in to open it.', 'your own space')
  eq(V.ownSpaceRecordState(personal, { status: 'unsupported', reason: 'env-off' }).line, 'It’s kept in your private space, and private spaces aren’t available on this account.')
  const none = V.ownSpaceRecordState(personal, { status: 'unsupported', reason: null })
  eq([none.title, none.recheck], ['Couldn’t check whether private spaces work here', true], 'no answer from the check: Check again')
  const read = (f) => readFileSync(new URL(`../${f}`, import.meta.url), 'utf8')
  const page = read('src/screens/tracker/Tracker.jsx')
  ok(/const unread = useOwnSpaceState\(uri, seen === 'gone'\)/.test(page) && /const why = unread === 'wait' \? 'wait' : seen/.test(page), 'the tracker page asks before saying gone')
  ok(page.indexOf("if (unread && unread !== 'wait') return <Unread") < page.indexOf("if (why !== 'wait') return <Gone"), 'and says it can’t be opened here first')
  const settings = read('src/screens/tracker/TrackerSettings.jsx')
  ok(/useOwnSpaceState\(uri, !tracker && mine && seen === 'gone'\)/.test(settings) && /<OwnSpaceRecord words=\{unread\}/.test(settings), 'its settings too')
  ok(/spaceTypeCovered\(parseSpaceUri\(uri\)\?\.type\)/.test(read('src/screens/tracker/OwnSpaceRecord.jsx')), 'covered is the store’s word on that type')
})

check('a check-in cut short in a group says it can’t be opened here, Try again kept (wave 5c item 2)', () => {
  eq(V.activityFailWords({ cut: true }), { why: 'failed', title: 'This check-in can’t be opened here', line: 'Its owner has more in this group than [App name] can read at once.' })
  eq(V.activityFailWords({}).title, 'This check-in didn’t load')
  eq(V.activityFailWords({ offline: true, cut: true }).why, 'offline', 'offline says it waits for the connection first')
  const ac = readFileSync(new URL('../src/screens/friends/Activity.jsx', import.meta.url), 'utf8')
  ok(/activityFailWords\(\{ offline: online === false, cut, refused, gate, group: /.test(ac) && /onRetry=\{words\.why === 'failed' \? retry : undefined\}/.test(ac), 'the page words it by cut and keeps Try again')
})

check('verify:ui6: a sign-in that doesn’t cover spaces yet says to sign in again, never that they aren’t available (U1, U6)', () => {
  const at = (type, skey) => `at://${PREVIEW_DID}/space/${type}/${skey}/${PREVIEW_DID}/to.atpota.tracker.number/w`
  const crew = at('to.atpota.tracker.group', '3kcrew')
  const personal = at('to.atpota.tracker.personal', 'self')
  for (const reason of ['not-granted', 'scope']) {
    const sp = { status: 'unsupported', supported: false, reason }
    eq(V.ownSpaceRecordState(crew, sp), { title: 'This tracker can’t be opened here', line: 'It’s kept in a private group. Sign out and back in to open it.' }, `${reason}: a group of yours`)
    eq(V.ownSpaceRecordState(personal, sp).line, 'It’s kept in your private space. Sign out and back in to open it.', `${reason}: your own space`)
    eq(V.unreadSpaceWords('challenge', { gate: V.spaceGate(sp), group: 'own' }).line, 'It’s kept in a private group. Sign out and back in to open it.', `${reason}: a group's challenge`)
  }
  // The gates a new sign-in can't help keep their words.
  for (const reason of ['env-off', 'refused', 'pds']) eq(V.ownSpaceRecordState(crew, { status: 'unsupported', reason }).line, 'It’s kept in a private group, and private spaces aren’t available on this account.', reason)
})

check('verify:ui6: one of your trackers in a space your spaces listing didn’t bring back is never “gone” (U1, rule 9)', () => {
  const at = (type, skey) => `at://${PREVIEW_DID}/space/${type}/${skey}/${PREVIEW_DID}/to.atpota.tracker.number/w`
  const crew = at('to.atpota.tracker.group', '3kcrew')
  const personal = at('to.atpota.tracker.personal', 'self')
  const ready = { status: 'ready', supported: true }
  // The listing of your groups failed (spaceStore's ownListing 'error') and doesn't name it.
  eq(V.ownSpaceRecordState(crew, { ...ready, ownListing: 'error', error: 'HTTP 502' }, { listed: false }), { why: 'failed', title: 'This tracker didn’t load', line: 'It’s kept in a private group, and it couldn’t be read just now. Try again later.', retry: true }, 'a group listing that failed: didn’t load, Try again')
  eq(V.ownSpaceRecordState(crew, { ...ready, ownListing: 'loading' }, { listed: false }), 'wait', 'still listing: wait')
  eq(V.ownSpaceRecordState(crew, { ...ready, ownListing: 'idle' }, { listed: false }), 'wait', 'not listed yet this session: wait')
  eq(V.ownSpaceRecordState(crew, { ...ready, ownListing: 'ready' }, { listed: false }), null, 'a whole listing without it: gone is gone')
  eq(V.ownSpaceRecordState(crew, { ...ready, ownListing: 'error' }, { listed: true }), null, 'listed (from the cache) and read: as the store says')
  eq(V.ownSpaceRecordState(personal, { ...ready, ownListing: 'ready', error: 'HTTP 502' }, { listed: false }).title, 'This tracker didn’t load', 'your private space’s listing failed (its error): didn’t load')
  eq(V.ownSpaceRecordState(personal, { ...ready, ownListing: 'ready', error: null }, { listed: false }), null, 'listed whole without it: gone')
  eq(V.ownSpaceRecordState(crew, { ...ready, ownListing: 'error' }, { listed: false, online: false }), { why: 'offline', title: 'This tracker needs a connection', line: 'It’s kept in a private group. Opening it needs a connection.' }, 'offline: it needs a connection')
  for (const w of [V.ownSpaceRecordState(crew, { ...ready, ownListing: 'error' }, { listed: false }), V.ownSpaceRecordState(personal, { ...ready, error: 'x', ownListing: 'ready' }, { listed: false })]) {
    plainWords(w.title, 'listing title')
    plainWords(w.line, 'listing line')
  }
  const own = readFileSync(new URL('../src/screens/tracker/OwnSpaceRecord.jsx', import.meta.url), 'utf8')
  ok(/listed: !space \|\| allSpaceUris\(\)\.includes\(space\)/.test(own), 'the page asks whether the store reads that space')
  ok(/words\.retry \|\| words\.why === 'offline'/.test(own) && /onRetry=\{recheck\}/.test(own), 'didn’t load: Try again lists your spaces again')
  // Once it can be read (Check again answered, the listing came back) the
  // store's load of that space hasn't landed: wait for it, never gone between.
  ok(/\(settledAt \|\| 0\) === held\.current\.settled/.test(own) && /out = 'wait'/.test(own), 'it waits for the next load to settle before taking the store’s word')
})

check('verify:ui6: a check-in in a group where spaces don’t work can’t be opened here, never “its server didn’t answer” (D7, screen half)', () => {
  eq(V.activityFailWords({ refused: 'unsupported', group: 'own' }), { why: 'unread', title: 'This check-in can’t be opened here', line: 'It’s kept in a private group, and private spaces aren’t available on this account.' }, 'spaces off: plain words, no Try again')
  const pds = V.spaceGate({ status: 'unsupported', reason: 'pds' })
  eq(V.activityFailWords({ refused: 'unsupported', gate: pds, group: 'own' }).why, 'unread')
  const scope = V.spaceGate({ status: 'unsupported', reason: 'scope' })
  eq(V.activityFailWords({ refused: 'unsupported', gate: scope, group: 'own' }).line, 'It’s kept in a private group. Sign out and back in to open it.', 'a sign-in that doesn’t cover them: sign in again')
  const none = V.activityFailWords({ gate: V.spaceGate({ status: 'unsupported', reason: null }), group: 'own' })
  eq([none.why, none.title], ['failed', 'Couldn’t check whether groups work here'], 'the spaces check had no answer: says so, Try again checks again')
  eq(V.activityFailWords({ refused: 'closed-to-members', group: 'own' }), { why: 'failed', title: 'This check-in can’t be opened here', line: 'It’s kept in a group, and [App name] isn’t open to its members right now.' }, 'a refusal the read named says why')
  eq(V.activityFailWords({ refused: 'unsupported', offline: true }).why, 'offline', 'offline first')
  eq(V.activityFailWords({}).line, 'Its owner’s server didn’t answer. Try again in a moment.', 'no answer: as before')
  for (const w of [V.activityFailWords({ refused: 'unsupported', group: 'own' }), none, V.activityFailWords({ refused: 'app-refused', group: 'own' })]) {
    plainWords(w.title, 'activity title')
    plainWords(w.line, 'activity line')
    ok(!/server didn’t answer/.test(w.line), `never the server for a refusal: ${w.line}`)
  }
  const ac = readFileSync(new URL('../src/screens/friends/Activity.jsx', import.meta.url), 'utf8')
  ok(/const \{ item, loading, failed, busy, retry, confirm, open, cut, refused \} = useActivityItem\(/.test(ac), 'the page takes refused')
  ok(/refused === 'unsupported' \|\| \(!refused && known && !sp\.supported\)\) \? spaceGate\(sp/.test(ac), 'and the spaces gate where they don’t work')
})

check('a members read in part shows no count on Private spaces either (wave 5c item 3)', () => {
  eq(V.spacesGroupLine({ kind: 'own', mine: true, members: 3 }), 'Yours · 3 members')
  eq(V.spacesGroupLine({ kind: 'own', mine: true, members: 3, membersPartial: true }), 'Yours', 'who was found isn’t the group')
  eq(V.spacesGroupLine({ kind: 'hosted', added: true, handle: 'rainshadow-riders.opensocial.fyi', members: 12, membersPartial: true }), 'rainshadow-riders.opensocial.fyi', 'a group host’s too')
})

check('a group’s challenges read in part is said, and read again (wave 5c item 14)', () => {
  const src = readFileSync(new URL('../src/hooks/useGroups.js', import.meta.url), 'utf8')
  ok(/challengesPartial: !!read\?\.partial,/.test(src), 'every row carries challengesPartial (GroupPage and Groups read it)')
  ok(/if \(!read \|\| read\.status === 'error' \|\| read\.partial\) loadGroupChallenges\(oauthClient, g\.uri, \{ force: !!read\?\.partial \}\)/.test(src), 'a partial read is asked for afresh (the cache keeps it as ready)')
})

const CV = await import('../src/utils/challengeView.js')
check('a challenge reading with nothing logged is no figure, never 0 (wave 5c item 15)', () => {
  const none = { type: 'reach', current: null, target: 400, unit: 'km' }
  eq(CV.heroReading(none).big, null, 'the hero prints nothing')
  eq(CV.readingText(none), '', 'nor the line')
  eq(CV.readingText({ ...none, current: '' }), '', "'' is no reading either")
  eq(CV.paceLine(none, 'ended', null), 'Ended', 'ended with no reading: no "final 0"')
  eq(CV.paceLine(none, 'active', { totalDays: 30, daysElapsed: 10, daysLeft: 20 }), null, 'running with no reading: no pace from 0')
  eq(CV.readingText({ ...none, current: 0 }), '0 of 400 km', 'a real 0 stays')
  eq(CV.paceLine({ ...none, current: 120 }, 'ended', null), 'Ended, final 120')
})

check('joining by copy into a group closed to you says one thing (wave 5c item 21)', () => {
  const src = readFileSync(new URL('../src/screens/challenge/JoinSheet.jsx', import.meta.url), 'utf8')
  // wave 6e L1: the held test is joinCopyLockOf, which takes the closed code first (and a group host's group that takes no new tracker).
  ok(/closed: isSpaceClosed\(space\), \.\.\.groupOfferWhy\(space\) \}\)\s*if \(!held\) pushToast\('This challenge can’t be joined with a copy\.', 'error'\)/.test(src), 'the store’s closed toast stands alone')
  ok(V.joinCopyLockOf({ uri: 'at://did:plc:mira/space/to.atpota.tracker.group/3abc/did:plc:mira/to.atpota.tracker.challenge/3c' }, { closed: 'not-member' })?.code === 'not-member', 'a closed group holds the copy, whatever its kind')
})

check('verify:ui (wave 5c): a board member with nothing logged is no figure and no part of the scale, on the challenge page too', () => {
  const SV = V
  // Ranked low to high (a limit with a target): a member with no reading
  // was a 0 in the leader's scale, so every bar read empty.
  const low = { substrate: 'number', goal: { type: 'limit', targetValue: 10 }, template: { unit: 'drinks' } }
  eq(G.rankOrder(low), 'asc', 'this board ranks low to high')
  const rows = SV.groupBoardRows([{ id: 'a', did: 'did:plc:a', current: 4, rank: 1 }, { id: 'b', did: 'did:plc:b', current: null, rank: 2 }], low)
  eq(rows[0].fraction, 1, 'the leader’s bar is full')
  eq(rows[1].value, '', 'nothing logged: no figure')
  eq(rows[1].fraction, 0, 'and no bar')
  const ch = readFileSync(new URL('../src/screens/challenge/Challenge.jsx', import.meta.url), 'utf8')
  const boardRows = ch.slice(ch.indexOf('function boardRows('), ch.indexOf('function boardRows(') + 1200)
  ok(/const vals = ranked\.map\(\(r\) => readingOf\(r\.current\)\)\.filter\(\(n\) => n != null\)/.test(boardRows) && /const cur = readingOf\(r\.current\)/.test(boardRows), 'the challenge page’s public board reads null as no figure (never "0")')
  ok(/const cur = readingOf\(you\.current\)/.test(ch) && !/Number\(you\.current\)/.test(ch), 'and your figure beside your place')
})

const TP = await import('../src/utils/trackerPage.js')
check('verify:ui (wave 5c): a group is never called a space where a tracker or a challenge in one is worded', () => {
  const spaceOfT = (t) => t?.space || null
  const grp = 'at://did:plc:me/space/to.atpota.tracker.group/3g'
  const inGroup = { uri: `${grp}/did:plc:me/to.atpota.tracker.number/c`, space: grp, value: { name: 'Crew km', visibility: 'unlisted' } }
  eq(G.takePartWords(inGroup, { where: 'public' }, spaceOfT).description, 'Crew km is in a private group, so a new one set up the same way counts for you.', 'Start something together: a public challenge')
  eq(G.takePartWords(inGroup, { where: 'group', group: 'at://did:plc:me/space/to.atpota.tracker.group/other' }, spaceOfT).description, 'Crew km is in another group, so a new one set up the same way counts for you in the group.', 'and another group')
  for (const r of ['offline', 'refused', 'not-member', 'scope', 'signin', 'signedout', 'missing', 'partial', 'error', 'unsupported', 'app-refused', 'version']) {
    ok(!/space\b(?! aren)/.test(V.remoteSpaceWhy(r, { group: true }).replace('private spaces aren’t available', '')), `someone’s tracker in a group, '${r}': "${V.remoteSpaceWhy(r, { group: true })}"`)
  }
  eq(V.remoteSpaceWhy('refused'), 'It’s kept in a private space, and only its members can open it. This account isn’t one of them.', 'a space that isn’t a group keeps its words')
  // Final sweep S2: by the group's kind (groups.js#spacePlace): an Open Social group is "a group", one this app made "a private group".
  eq(V.remoteSpaceWhy('refused', { group: 'hosted' }), 'It’s kept in a group, and only its members can open it. This account isn’t one of them.', 'an Open Social group is a group')
  eq(V.remoteSpaceWhy('refused', { group: 'own' }), 'It’s kept in a private group, and only its members can open it. This account isn’t one of them.', 'a group this app made is a private group')
  eq(V.remoteSpaceWhy('offline', { group: 'hosted', own: true }), 'It’s kept in a group. Opening it needs a connection.', 'one of yours in an Open Social group')
  eq(V.remoteSpaceWhy('offline', { own: true }), 'It’s kept in your private space. Opening it needs a connection.', 'one of yours in your own space')
  ok(!/private group/.test(V.remoteSpaceWhy('scope', { group: true })), 'a group of a kind not given is "a group", true of both')
  eq(V.unreadSpaceWords('tracker', { covered: false, group: 'hosted', own: true }).line, 'It’s kept in a group. Sign out and back in to open it.', 'unreadSpaceWords passes the kind on')
  eq(V.activityFailWords({ refused: 'not-member', group: 'hosted' }).line, 'It’s kept in a group, and only its members can open it. This account isn’t one of them.', 'and activityFailWords')
  {
    const sp = { status: 'ready', supported: true, ownListing: 'error', error: null }
    const hostedTracker = 'at://did:plc:crew/space/to.atpota.tracker.hostedGroup/self/did:plc:me/to.atpota.tracker.number/c'
    eq(V.ownSpaceRecordState(hostedTracker, sp, { listed: false, online: false }).line, 'It’s kept in a group. Opening it needs a connection.', 'ownSpaceRecordState words your tracker in an Open Social group by its kind')
  }
  const rt = readFileSync(new URL('../src/screens/tracker/RemoteTracker.jsx', import.meta.url), 'utf8')
  ok(/remoteSpaceWhy\(reason, \{ group: groupKindOf\(space\) \}\)/.test(rt), 'RemoteTracker tells it the group’s kind')
  const ch = readFileSync(new URL('../src/screens/challenge/Challenge.jsx', import.meta.url), 'utf8')
  ok(/remoteSpaceWhy\('signedout', \{ group: groupKindOf\(spaceOfUri\(uri\)\) \}\)/.test(ch), 'a challenge signed out too')
  ok(/unreadSpaceWords\('challenge', \{ gate, group: groupKindOf\(space\) \}\)/.test(ch), 'and a challenge this session can’t read')
  const act = readFileSync(new URL('../src/screens/friends/Activity.jsx', import.meta.url), 'utf8')
  ok(/group: inSpace \? groupKindOf\(spaceOfUri\(routeUri\)\) : null \}\)/.test(act), 'and a check-in’s page')
  // Final sweep S5: the Counted with row reads as the tracker's own Who can see it row, so a group opened to anyone is "Open to anyone".
  const counted = ch.slice(ch.indexOf('function CountedWith('), ch.indexOf('function CountedWith(') + 900)
  ok(/const group = groupKindOf\(space\) \? groupRowFor\(space, sp\) \|\| \{ kind: groupKindOf\(space\) \} : null/.test(counted) && /subtitle=\{trackerVisibility\(visibilityOf\(tracker\), group\)\.word\}/.test(counted), 'the challenge’s Counted with row reads trackerVisibility over the group’s row')
  {
    const hosted = 'at://did:plc:commons/space/to.atpota.tracker.hostedGroup/self'
    const t = { uri: `${hosted}/did:plc:me/to.atpota.tracker.number/3r`, space: hosted, value: { name: 'Seed swaps' } }
    eq(V.trackerVisibility(TP.visibilityOf(t), { kind: 'hosted', open: true }).word, 'Open to anyone', 'Counted with: a group opened to anyone')
    eq(V.trackerVisibility(TP.visibilityOf(t), { kind: 'hosted' }).word, 'A private group', 'Counted with: a group kept to its members')
    const own = { uri: 'at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.number/3r', space: 'at://did:plc:me/space/to.atpota.tracker.personal/self', value: {} }
    eq(V.trackerVisibility(TP.visibilityOf(own), null).word, 'A private space', 'Counted with: your own space, as before')
    eq(V.trackerVisibility(TP.visibilityOf({ uri: 'at://did:plc:me/to.atpota.tracker.number/3r', value: { visibility: 'public' } }), null).word, 'Public', 'and a public tracker')
  }
  const nc = readFileSync(new URL('../src/screens/groups/NewChallenge.jsx', import.meta.url), 'utf8')
  ok(/space \? \(groupKindOf\(space\) \? 'A private group' : 'A private space'\) : ''/.test(nc), 'Start something together’s tracker picker')
})

check('verify:ui (wave 5c): Open it never leaves focus on nothing while the pages swap (spec §8)', () => {
  const src = readFileSync(new URL('../src/screens/shared/SpaceLinkConfirm.jsx', import.meta.url), 'utf8')
  // The button goes with the confirm page; the record's page comes through
  // its own loading page, so <main> is replaced once or twice.
  ok(/function keepFocusOnMain\(/.test(src) && /new MutationObserver\(/.test(src) && /if \(!at \|\| at === document\.body\) document\.getElementById\('main'\)\?\.focus\(/.test(src), 'focus left on nothing goes to <main>')
  ok(/if \(e\?\.currentTarget && document\.activeElement === e\.currentTarget\) keepFocusOnMain\(\)/.test(src), 'only when Open it held focus')
  ok(/addEventListener\('keydown', stop, true\)/.test(src) && /setTimeout\(stop, ms\)/.test(src), 'and only until a key or a press moves on, or a few seconds')
})

check('a group’s combined total leaves out a figure that isn’t a total: an average or the latest (wave 6b E7)', () => {
  const weigh = { substrate: 'number', template: { unit: 'kg', scale: 1 }, goal: { type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 700 } }
  const rows = [{ status: { current: 71.5 } }, { status: { current: 71.5 } }]
  eq(G.togetherWords(rows, weigh), '', 'two latest weights add up to nothing ("143 kg together")')
  eq(G.togetherWords(rows, { ...weigh, goal: { ...weigh.goal, aggregation: 'mean' } }), '', 'nor do two averages')
  eq(G.togetherWords(rows, { ...weigh, goal: { ...weigh.goal, aggregation: 'sum' } }), '143 kg together', 'a sum still does')
  eq(V.boardLine(rows, weigh), 'Latest figures in kg, from each person’s tracker for this challenge.', 'the board’s line is what the figures are, with no total')
})

check('verify:fe-ui6b (E7): a reach goal with no aggregation is scored on the latest reading (goals.js), so it is never added up or called a total either', () => {
  // The #goal def gives `aggregation` no default; goals.js#deriveReach (and
  // challenge.js#goalAggregation) read an absent one as 'latest'. A
  // challenge from another app may leave it out.
  const bare = { substrate: 'number', template: { unit: 'kg', scale: 1 }, goal: { type: 'reach', direction: 'decrease', targetValue: 700 } }
  const t = { uri: 'at://did:plc:x/to.atpota.tracker.number/w', value: { name: 'Weight', scale: 1, unit: 'kg', inputMethod: 'value', goal: bare.goal } }
  const scored = deriveGoalStatus(t, [{ value: { date: '2026-10-01', value: 720 } }, { value: { date: '2026-10-02', value: 715 } }], { now: new Date('2026-10-03T12:00') })
  eq(scored.current, 71.5, 'each row’s figure is the latest weigh-in, not a sum')
  const rows = [{ status: { current: 71.5 } }, { status: { current: 71.5 } }]
  eq(G.togetherWords(rows, bare), '', 'no "143 kg together"')
  eq(G.boardNote(bare), 'Latest figures in kg, from each person’s tracker for this challenge.', 'and never "Totals in kg"')
  eq(V.boardLine(rows, bare), 'Latest figures in kg, from each person’s tracker for this challenge.')
  const time = { substrate: 'time', goal: { type: 'reach', targetValue: 36000 } }
  eq(G.togetherWords([{ status: { current: 3600 } }, { status: { current: 7200 } }], time), '', 'a time reach with none is the latest day too')
  // What does add up still does, with or without the word.
  eq(G.togetherWords([{ status: { current: 3 } }, { status: { current: 4 } }], { substrate: 'list', goal: { type: 'reach', targetValue: 30 } }), '7 entries together', 'a list reach always sums')
  eq(G.togetherWords(rows, { ...bare, goal: { ...bare.goal, aggregation: 'sum' } }), '143 kg together')
})

check('every line about a read in part opens the same way, true whether a server failed or the read ran out of room (wave 6b E6)', () => {
  // budget (the read had no room for someone) and cut (the group lists more
  // writers than one read takes) are partial reads where no server failed.
  const lines = [V.partialBoardWords(), V.partialMembersWords(), V.partialChallengesWords(), V.partialGroupPageWords({ list: true, boards: true })]
  for (const l of lines) {
    ok(l.startsWith('Not every member could be read, so '), `one opening: ${l}`)
    ok(!/server|didn’t answer/.test(l), `never that a server didn’t answer: ${l}`)
    plainWords(l, 'partial line')
  }
  eq(lines.map((l) => l.slice('Not every member could be read, so '.length)), ['someone may be missing. Places show once they can be.', 'someone may be missing.', 'a challenge may be missing.', 'a challenge or someone’s figures may be missing. Places show once they can be.'], 'each keeps its own ending')
})

const { CLOSED_SPACE_CODES } = await import('../src/constants/spaces.js')
check('a challenge in a group closed to you says why its standings and notes can’t be read, with no Try again (wave 6b E5)', () => {
  eq(V.closedGroupWords('deleted'), 'This group was deleted.', 'Lap ladder in Track club (--spaces refused,own-challenge)')
  eq(V.closedGroupWords('not-member'), 'This group isn’t open to you.')
  eq(V.closedGroupWords('closed-to-members'), '[App name] isn’t open to this group’s members right now.')
  eq(V.closedGroupWords('deactivated'), 'This group is switched off.')
  eq(V.closedGroupWords('unknown-host'), 'This group is on a server [App name] doesn’t know.')
  eq(V.closedGroupWords('app-refused'), 'This group doesn’t let [App name] open it.', 'the two codes groupRefusedWords leaves out')
  eq(V.closedGroupWords('version'), 'This group is on a server [App name] can’t read yet.')
  for (const code of ['scope', 'unsupported', 'unreachable', null, '']) eq(V.closedGroupWords(code), '', `'${code}' doesn’t close a group`)
  for (const code of CLOSED_SPACE_CODES) {
    const w = V.closedGroupWords(code)
    ok(w && !/try again|didn’t load|couldn’t/i.test(w), `${code}: a definite no, never a failure to try again: ${w}`)
    plainWords(w, `closedGroupWords('${code}')`)
  }
  const read = (f) => readFileSync(new URL(`../${f}`, import.meta.url), 'utf8')
  const ch = read('src/screens/challenge/Challenge.jsx')
  ok(/const closed = space \? isSpaceClosed\(space\) : null/.test(ch), 'the page asks the spaces store whether the group is closed to you')
  ok((ch.match(/group=\{groupRow\} closed=\{closed\}/g) || []).length === 2 && (ch.match(/<Notes challenge=\{challenge\} canPost=\{canNote\} readOnlyLine=\{noteLine\} closed=\{closed\}/g) || []).length === 2, 'and tells the standings and the notes, on a phone and on desktop')
  // wave 6e L4: that test (a space, closed, its read errored, nothing of it shown) is standingsSayClosed, which the page asks too.
  ok(/const shut = standingsSayClosed\(space, board, closed\) \? <p className=\{s\.note\}>\{closedGroupWords\(closed\)\}<\/p> : null/.test(ch) && /return !!\(space && closed && board\.error && /.test(ch) && /const trouble = shut\n\s+\? shut/.test(ch), 'the standings say why, in place of "Couldn’t load the group’s standings." and its Try again')
  const notes = read('src/screens/challenge/Notes.jsx')
  ok(/const shut = space && failed \? \(CLOSED_SPACE_CODES\.has\(refused\) \? refused : closed\) \|\| null : null/.test(notes), 'the notes take the read’s own refusal, or the page’s word')
  ok(/const trouble = shut \? \(\s*said \? null : <p className=\{s\.note\}>\{closedGroupWords\(shut\)\}<\/p>\s*\) : failed \? \(/.test(notes), 'and say why in place of "Couldn’t load the notes." and its Try again (unless the page already did: wave 6e L4)')
  ok(/const poster = canPost && !signedOut && !shut/.test(notes) && /readOnlyLine && !signedOut && !shut &&/.test(notes), 'with no note field and no "Join it to add a note."')
})

check('verify:fe-ui6b (E4’s screen half): a challenge you joined whose group waits for Open says so, never that its host didn’t answer', () => {
  // useChallengeList gives 'confirm' when nothing was read because the
  // group isn't one of yours yet (spaceStore#spaceLinkState): no host was asked.
  const confirm = G.unreadChallengeWords('confirm', { online: true })
  eq(confirm, { title: 'A challenge you joined', subtitle: 'It’s in a group you haven’t opened here yet. Open it to see it.' })
  eq(G.unreadChallengeWords('confirm', { online: false }).subtitle, confirm.subtitle, 'offline too: nothing was asked')
  ok(!/didn’t answer|connection/.test(confirm.subtitle), 'never that a host didn’t answer')
  plainWords(confirm.subtitle, 'confirm row')
  eq(G.unreadChallengeWords('missing'), { title: 'A challenge that’s gone', subtitle: 'It was deleted. Open it to take it off your list.' })
  eq(G.unreadChallengeWords('unreachable', { online: true }).subtitle, 'Its host didn’t answer. Open it to try again or remove it.')
  eq(G.unreadChallengeWords('unreachable', { online: false }).subtitle, 'It needs a connection to load. Open it to remove it.')
  const src = readFileSync(new URL('../src/screens/groups/Groups.jsx', import.meta.url), 'utf8')
  ok(/unreadChallengeWords\(item\.state, \{ online \}\)/.test(src), 'Groups’ UnreadRow takes its words from it')
})

check('wave 6c G1: Duplicate makes no copy in a group opened to anyone, nor in one closed to you', () => {
  // A copy stays where its tracker is (trackerStore#copyTracker), and an open
  // group is never a place for new data (spaceStore#writableGroups keeps
  // private ones only, as New tracker's Which space does).
  const hostedUri = 'at://did:plc:commons/space/to.atpota.tracker.hostedGroup/self'
  const inHosted = (held = null) => ({ uri: `${hostedUri}/did:me/to.atpota.tracker.number/3seed`, held, value: { name: 'Seed swaps' } })
  const row = (patch) => ({ uri: hostedUri, kind: 'hosted', private: false, open: false, ...patch })
  eq(typeof V.copyLockOf, 'function', 'spacesView words the lock')
  // Final sweep S7: one family with the store's toast and the join sheet's line, true of a copy.
  eq(V.copyLockOf(inHosted(), row({ open: true })), { code: 'open', line: 'Its group is open to anyone, so a copy can’t go in it.' }, 'opened to anyone')
  eq(V.copyLockOf(inHosted(), row({ private: true })), null, 'a group that keeps it private takes the copy')
  eq(V.copyLockOf(inHosted(), null), null, 'a row not known yet holds nothing here (unless the caller says writableGroups doesn’t offer it: check-trackers, verify:screens)')
  eq(V.copyLockOf(inHosted(), row({ open: true, uri: 'at://did:plc:other/space/to.atpota.tracker.hostedGroup/self' })), null, 'another group’s row says nothing of this one')
  eq(V.copyLockOf(inGroup(null), { kind: 'own', open: true }), null, 'a group this app made is never open to anyone')
  eq(V.copyLockOf(inPersonal(null), row({ open: true })), null, 'your own space')
  eq(V.copyLockOf({ uri: 'at://did:me/to.atpota.tracker.number/3run', value: { name: 'Run' } }, null), null, 'outside a space')
  eq(V.copyLockOf(inGroup('deleted')), V.closedLockOf(inGroup('deleted')), 'a closed group’s lock wins')
  eq(V.copyLockOf(inHosted('not-member'), row({ open: true })).code, 'not-member', 'even in an open group')
  plainWords(V.OPEN_GROUP_COPY, 'OPEN_GROUP_COPY')
})

check('wave 6c G2: a challenge in a group closed to you offers no Join and no Invite', () => {
  const ch = readFileSync(new URL('../src/screens/challenge/Challenge.jsx', import.meta.url), 'utf8')
  ok(/const join = !signedOut && !placeUnknown && !closed && open && counted && /.test(ch), 'Join waits on the group being open to you')
  ok(/const canInvite = !signedOut && !closed && \(space \? !!invite : /.test(ch), 'and so does Invite')
  ok(/location\.state\?\.join && !joined && !closed && joinable\(v, now\) && counted/.test(ch), 'Starting soon’s join request opens no sheet there either')
  ok(/const noteLine = !canNote && !signedOut && !placeUnknown && !closed && open && counted \? 'Join it to add a note\.'/.test(ch), 'nor says to join it to add a note')
})

check('wave 6c G3: your groups’ listing out says so under the rows there are, and Your challenges may be short', () => {
  eq(V.groupsListShort({ count: 3, listing: 'error' }), { online: 'Couldn’t load all your groups, so some may be missing.', offline: 'Your groups need a connection.' }, 'a group host’s rows, your listing out')
  for (const listing of ['ready', 'loading', 'idle']) eq(V.groupsListShort({ count: 3, listing }), null, `${listing}: nothing to add`)
  eq(V.groupsListShort({ count: 0, listing: 'error' }), null, 'no rows: groupsListState’s own "Couldn’t load your groups."')
  eq(V.challengesGroupsShort('error'), 'A challenge in one of your groups may be missing.')
  for (const listing of ['ready', 'loading', 'idle', undefined]) eq(V.challengesGroupsShort(listing), '', `${listing}: nothing to add`)
  for (const w of [V.groupsListShort({ count: 1, listing: 'error' }).online, V.challengesGroupsShort('error')]) plainWords(w, 'listing out')
  const src = readFileSync(new URL('../src/screens/groups/Groups.jsx', import.meta.url), 'utf8')
  ok(/const short = shows === 'list' \? groupsListShort\(\{ count: groups\.length, listing \}\) : null/.test(src), 'Private groups asks under its rows')
  ok(/<ReadFailed onRetry=\{retry\} busy=\{retrying\} offline=\{short\.offline\} className=\{s\.line\}>\s*\{short\.online\}/.test(src), 'with Try again, the same read again')
  // verify:screens (wave 6e L6): told wherever the listing is out, not only where groups show (see below).
  ok(/groupsOut=\{challengesGroupsShort\(listing\)\}/.test(src), 'Your challenges is told')
  ok(/\) : !items\.length && short \? \(\s*short\s*\) : items\.length \?/.test(src), 'and says it in place of "No challenges yet"')
})

check('verify:g (G3): read again after it failed, your groups’ listing stands as failed until it answers, so neither line gives way to a loading row or "No challenges yet"', () => {
  eq(typeof V.listingShown, 'function', 'spacesView holds the failed listing')
  eq(V.listingShown('loading', 'error'), 'error', 'Try again (or back online) after a failed listing: the failure stands while it reads')
  eq(V.listingShown('loading', 'ready'), 'loading', 'never back to loading after a whole listing anyway')
  eq(V.listingShown('loading', null), 'loading', 'the first listing: it waits')
  eq(V.listingShown('ready', 'error'), 'ready', 'the read answered whole: the rows are all of them')
  eq(V.listingShown('error', 'error'), 'error')
  eq(V.listingShown('idle', 'error'), 'idle')
  // What that keeps on screen while the read runs (refreshSpaces sets 'loading' from 'error').
  const during = V.listingShown('loading', 'error')
  eq(V.challengesGroupsShort(during), 'A challenge in one of your groups may be missing.', 'Your challenges keeps its line, never "No challenges yet"')
  eq(V.groupsListState({ count: 0, listing: during }), 'failed', 'Private groups keeps "Couldn’t load your groups." with Try again busy')
  ok(!!V.groupsListShort({ count: 2, listing: during }), 'and the line under the rows stays')
  const src = readFileSync(new URL('../src/screens/groups/Groups.jsx', import.meta.url), 'utf8')
  ok(/if \(sp\.ownListing === 'ready' \|\| sp\.ownListing === 'error'\) settled\.current = sp\.ownListing/.test(src) && /const listing = listingShown\(sp\.ownListing, settled\.current\)/.test(src), 'GroupsList draws the listing through it')
  ok(/challengesGroupsShort\(listing\)/.test(src) && /listing=\{listing\} \/>/.test(src) && !/listing=\{sp\.ownListing\}/.test(src) && !/challengesGroupsShort\(sp\.ownListing\)/.test(src), 'both parts read it, never the store’s own field')
})

check('wave 6c G4: someone’s tracker read in part says not all of it could be read, true of a cut read too', () => {
  eq(V.remoteSpaceWhy('partial', { group: 'own' }), 'It’s kept in a private group, and not all of it could be read. Try again later.')
  eq(V.remoteSpaceWhy('partial'), 'It’s kept in a private space, and not all of it could be read. Try again later.')
  ok(!/didn’t answer/.test(V.remoteSpaceWhy('partial', { group: 'own' })), 'never that a server didn’t answer (useSpaceRecord: partial || truncated)')
  plainWords(V.remoteSpaceWhy('partial', { group: 'own' }), "remoteSpaceWhy('partial')")
})

check('wave 6d K1: where something in a space is, in a sentence’s words, never a group called a space', () => {
  eq(typeof G.spacePlace, 'function', 'groups.js words the place')
  const personal = buildSpaceUri(ME, SPACE_TYPES.personal, 'self')
  eq(G.spacePlace(personal), 'your private space', 'your own')
  eq(G.spacePlace(ownUri()), 'a private group', 'a group this app made')
  eq(G.spacePlace(hostedUri), 'a group', 'an Open Social group: its admins decide who reads it (spec §7)')
  eq(G.spacePlace(`${ownUri()}/${ME}/to.atpota.tracker.number/3k`), 'a private group', 'a record’s URI reads its space')
  eq(G.spacePlace(buildSpaceUri(ME, 'com.example.otherspace', 'x')), 'your private space', 'any other space is read as your own (spacesView#spaceRowWord)')
  eq(G.spacePlace('personal'), 'your private space', 'New tracker’s pick, by kind')
  eq(G.spacePlace('own'), 'a private group')
  eq(G.spacePlace('hosted'), 'a group')
  for (const none of [null, undefined, '', 'at://did:plc:me/to.atpota.tracker.number/3k', 'constructor']) eq(G.spacePlace(none), '', `outside a space: ${none}`)
  eq(G.SPACE_OR_GROUP, 'a private space or a private group', 'before the place is known')
  for (const w of [G.spacePlace(ownUri()), G.spacePlace(hostedUri), G.SPACE_OR_GROUP]) plainWords(w, 'spacePlace')
  // Start something together: an Open Social group is "a group".
  const spaceOfT = (t) => t?.space || null
  const hosted = { uri: `${hostedUri}/${ME}/to.atpota.tracker.number/h`, space: hostedUri, value: { name: 'Hill climbs', visibility: 'unlisted' } }
  eq(G.takePartWords(hosted, { where: 'public' }, spaceOfT).description, 'Hill climbs is in a group, so a new one set up the same way counts for you.')
  eq(G.takePartWords(hosted, { where: 'group', group: ownUri() }, spaceOfT).description, 'Hill climbs is in another group, so a new one set up the same way counts for you in the group.')
})

check('wave 6e L12: a row refused version, app-refused or a host’s unknown-host says it can’t be opened here, as its sort puts it with the closed ones', () => {
  const own = { uri: ownUri('did:plc:mira'), kind: 'own', mine: false, members: 3 }
  const hosted = { uri: hostedUri, kind: 'hosted', handle: HANDLE, added: true, private: true, known: true }
  for (const code of ['version', 'app-refused', 'unknown-host']) {
    eq(V.groupClosedLine(code), 'Can’t be opened here', `${code}: its row's few words`)
    eq(V.rowClosedCode({ ...own, refused: code }), code, `${code}: an app-made group's own refusal`)
    eq(V.groupListLine({ ...own, refused: code }, { members: 3, idle: true }), 'Can’t be opened here', `${code}: Groups and challenges`)
    eq(V.spacesGroupLine({ ...own, refused: code }), 'Can’t be opened here', `${code}: Private spaces`)
    eq(V.groupListLine({ ...hosted, refused: code }, { members: 12 }), 'Can’t be opened here', `${code}: a group host's, refused its read`)
  }
  eq(V.rowClosedCode({ ...hosted, hostRefused: 'unknown-host' }), 'unknown-host', 'the host’s own refusal closes a hosted row')
  eq(V.groupListLine({ ...hosted, hostRefused: 'unknown-host' }, { members: 12 }), 'Can’t be opened here')
  eq(V.rowClosedCode({ ...own, hostRefused: 'unknown-host' }), null, 'hostRefused is a group host’s word, never an app-made group’s')
  eq(V.rowClosedCode({ ...own, refused: 'scope' }), null, 'scope is no closed code: the gate words it')
  eq(V.rowClosedCode({ ...hosted, hostRefused: 'forbidden' }), null, 'a host refusal that isn’t a closed code closes nothing')
  // Every closed code a row can sort by has its row's words, and they agree with the sort.
  for (const code of CLOSED_SPACE_CODES_K2) {
    ok(!!V.groupClosedLine(code), `${code} has a row line`)
    ok(G.isClosedCode(V.rowClosedCode({ ...own, refused: code })), `${code}: rowClosedCode agrees with sortGroupRows`)
  }
  plainWords(V.groupClosedLine('version'), 'groupClosedLine(version)')
})

check('wave 6e L2: Private spaces’ Groups says your listing didn’t come back under the rows it has, and holds it through a read again', () => {
  const src = readFileSync(new URL('../src/screens/settings/Spaces.jsx', import.meta.url), 'utf8')
  ok(/const short = shows === 'list' \? groupsListShort\(\{ count: groups\.length, listing \}\) : null/.test(src), 'Groups asks under its rows, as Private groups does')
  ok(/<ReadFailed onRetry=\{retry\} busy=\{retrying\} offline=\{short\.offline\} className=\{s\.line\}>\s*\{short\.online\}/.test(src), 'with Try again, the same read again')
  ok(/if \(own === 'ready' \|\| own === 'error'\) settled\.current = own/.test(src) && /const listing = listingShown\(own, settled\.current\)/.test(src), 'the page draws the listing through listingShown')
  ok(/<Groups m=\{m\} listing=\{listing\} \/>/.test(src) && !/const listing = m\.sp\?\.ownListing/.test(src), 'and Groups reads that, never the store’s own field')
  // What it draws in each state: rows with the listing out say so; a read again keeps it.
  eq(V.groupsListShort({ count: 2, listing: V.listingShown('loading', 'error') })?.online, 'Couldn’t load all your groups, so some may be missing.')
  eq(V.groupsListState({ count: 0, listing: V.listingShown('loading', 'error') }), 'failed', 'no rows: Couldn’t load your groups stays while it reads again')
})

check('wave 6e L13: Home’s challenge card calls a challenge a group challenge only in a group', () => {
  const home = readFileSync(new URL('../src/screens/home/HomeChallenge.jsx', import.meta.url), 'utf8')
  ok(/space \? \(groupKindOf\(space\) \? 'Group challenge' : 'Private challenge'\) : v\.visibility === 'public' \? 'Public challenge' : 'Challenge'/.test(home), 'a space that isn’t a group reads "Private challenge"')
  ok(!/\[space \? 'Group challenge' :/.test(home), 'never "Group challenge" for any space')
  plainWords('Private challenge', 'HomeChallenge meta')
})

check('wave 6e L4: a challenge in a group closed to you says so once, and its foot offers nothing the store refuses', () => {
  const ch = readFileSync(new URL('../src/screens/challenge/Challenge.jsx', import.meta.url), 'utf8')
  const notes = readFileSync(new URL('../src/screens/challenge/Notes.jsx', import.meta.url), 'utf8')
  ok(/function standingsSayClosed\(space, board, closed\) \{\s*return !!\(space && closed && board\.error && !\(board\.ranked \|\| \[\]\)\.length\)/.test(ch), 'one test of whether Standings says it')
  ok(/const shut = standingsSayClosed\(space, board, closed\) \? <p className=\{s\.note\}>\{closedGroupWords\(closed\)\}<\/p> : null/.test(ch), 'Standings says it by that test')
  ok(/const closedInStandings = standingsSayClosed\(space, board, closed\)/.test(ch), 'and the page asks the same')
  // The foot: Stop on a running clock is the one write the store lets through (TrackerFoot's LockedFoot).
  ok(/closedLockOf\(tracker\) \|\| \(closed && spaceOf\(tracker\) === space \? \{ code: closed, line: closedTrackerWords\(closed\) \} : null\)/.test(ch), 'the tracker you count it with is locked with its group')
  ok(/const main = trackerLock && !stops \? null : act\.main/.test(ch), 'its main action is withheld, Stop aside')
  ok(/const lockLine = trackerLock \? \[closedInStandings \? '' : trackerLock\.line, stops \? CLOSED_STOP_WORDS : ''\]\.filter\(Boolean\)\.join\(' '\) : ''/.test(ch), 'the foot says why only where Standings didn’t, and that Stop still works')
  ok(/: trackerLock\s*\? lockLine\s*: main\?\.kind === 'unarchive'/.test(ch), 'the reason line takes it')
  ok(/const closedSaid = closedInStandings \|\| !!lockLine/.test(ch), 'said in Standings or by the foot')
  ok((ch.match(/closedSaid=\{closedSaid\}/g) || []).length === 2, 'both Notes (phone and desktop) are told')
  // Notes: not again, and no empty card.
  ok(/closed = null, closedSaid = false, desk = false \}\) \{/.test(notes), 'Notes takes closedSaid')
  ok(/const said = !!shut && closedSaid/.test(notes), 'its own line knows')
  ok(/if \(!poster && !rows\.length && \(!failed \|\| said\)\) return null/.test(notes), 'with nothing else to show there is no Notes')
  ok(/shut \? \(\s*said \? null : <p className=\{s\.note\}>\{closedGroupWords\(shut\)\}<\/p>\s*\) : failed \?/.test(notes), 'and with notes it has, no second line')
  eq(V.CLOSED_STOP_WORDS, 'Stop still works, and keeps the session on this device.', 'the Stop line, as the tracker’s page says it')
  ok((ch.match(/notes=\{canNote && !closed\}/g) || []).length === 2, 'the standings’ privacy note names the notes only where one can be posted')
})

check('wave 6e L1: the join sheet offers no new tracker where the store would refuse one in its group, and says why beside the choices', () => {
  eq(typeof V.joinCopyLockOf, 'function', 'spacesView words the lock')
  const hostedSpace = 'at://did:plc:commons/space/to.atpota.tracker.hostedGroup/self'
  const inHosted = { uri: `${hostedSpace}/did:plc:ana/to.atpota.tracker.challenge/3ch`, value: { name: 'Seed swap sprint' } }
  const row = (patch) => ({ uri: hostedSpace, kind: 'hosted', known: true, added: true, private: false, open: false, ...patch })
  // In the store's own refusal's words (groups.js#newTrackerGroupWords), so the sheet and the store's toast agree.
  eq(V.joinCopyLockOf(inHosted, { group: row({ open: true }), writable: false }), { code: 'open', line: 'This group is open to anyone, so a new tracker can’t go in it.' }, 'opened to anyone (spaceStore#writableGroups keeps private ones only)')
  eq(V.joinCopyLockOf(inHosted, { group: null, writable: false }), { code: 'unknown', line: 'This group hasn’t loaded, so a new tracker can’t go in it.' }, 'no row yet: it may turn out open, and the store refuses it')
  eq(V.joinCopyLockOf(inHosted, { group: row({ known: false, added: false }), writable: false }).code, 'unknown', 'its host hasn’t answered for it')
  eq(V.joinCopyLockOf(inHosted, { group: row({}), writable: false }).code, 'unknown', 'answered, but not whether anyone can read it')
  eq(V.joinCopyLockOf(inHosted, { group: row({ private: true, added: false }), writable: false }), { code: 'not-added', line: 'This group hasn’t added [App name] yet, so a new tracker can’t go in it.' }, 'private, but this app isn’t in it')
  eq(V.joinCopyLockOf(inHosted, { group: row({ private: true }), writable: true }), null, 'a group you can put data in takes the copy')
  eq(V.joinCopyLockOf(inHosted, { group: row({ open: true, uri: 'at://did:plc:other/space/to.atpota.tracker.hostedGroup/self' }), writable: false }).code, 'unknown', 'another group’s row says nothing of this one')
  for (const g of [null, row({ open: true }), row({ private: true, added: false }), row({})]) eq(V.joinCopyLockOf(inHosted, { group: g, writable: false }).line, G.newTrackerGroupWords(g), 'the store’s toast, word for word')
  eq(V.joinCopyLockOf(inHosted, { group: row({ private: true }), writable: false, closed: 'deleted' }), { code: 'deleted', line: 'This group was deleted.' }, 'a group closed to you: its words')
  const own = { uri: `${ownUri('did:plc:mira')}/did:plc:mira/to.atpota.tracker.challenge/3ch`, value: {} }
  eq(V.joinCopyLockOf(own, { group: null, writable: false }), null, 'a group this app made: the store takes a copy there')
  eq(V.joinCopyLockOf({ uri: 'at://did:plc:ana/to.atpota.tracker.challenge/3ch', value: {} }, { writable: false, closed: 'deleted' }), null, 'a public challenge')
  for (const w of [V.JOIN_NONE_IN_GROUP, V.joinCopyLockOf(inHosted, { group: row({ open: true }) }).line]) plainWords(w, 'join lock')
  const sheet = readFileSync(new URL('../src/screens/challenge/JoinSheet.jsx', import.meta.url), 'utf8')
  ok(/const copyLock = inSpace \? joinCopyLockOf\(challenge, \{ group: groupRow, writable: writableGroups\(sp\)\.some\(\(g\) => g\.uri === space\), closed: isSpaceClosed\(space\), \.\.\.groupOfferWhy\(space, sp\) \}\) : null/.test(sheet), 'the sheet reads the lock from the group’s row, writableGroups and groupOfferWhy, as the store refuses')
  ok(/\{!copyLock && \(\s*<ChoiceCard ref=\{model\.options\.length \? undefined : firstRef\} value="copy"/.test(sheet), '"A new tracker for this" only where it may be made')
  ok(/\{copyLock && <p className=\{s\.note\}>\{canJoin \? copyLock\.line : `\$\{copyLock\.line\} \$\{JOIN_NONE_IN_GROUP\}`\}<\/p>\}/.test(sheet), 'and the line says why, beside the choices')
  ok(/const start = copyLock && model\.defaultValue === 'copy' \? null : model\.defaultValue/.test(sheet) && /const picked = \(choice === 'copy' && copyLock \? null : choice\) \?\? start/.test(sheet), 'a copy is never the choice there')
  ok(/const canJoin = model\.options\.length > 0 \|\| !copyLock/.test(sheet) && /canJoin \? \(/.test(sheet) && /Close\s*<\/Button>/.test(sheet), 'nothing to count with and no copy: only Close')
  ok(/if \(busy \|\| !picked\) return/.test(sheet), 'Join with nothing picked does nothing')
  ok(/const held = inSpace && joinCopyLockOf\(challenge, \{ group: groupRowFor\(space\), writable: writableGroups\(\)\.some\(\(g\) => g\.uri === space\), closed: isSpaceClosed\(space\), \.\.\.groupOfferWhy\(space\) \}\)\s*if \(!held\) pushToast/.test(sheet), 'a refusal the store toasted for its group gets no second toast')
})

check('final sweep S3: a group left out only because spaces don’t work here, or the sign-in doesn’t cover it, says so, never that it hasn’t loaded', () => {
  const hostedSpace = 'at://did:plc:commons/space/to.atpota.tracker.hostedGroup/self'
  const inHosted = { uri: `${hostedSpace}/did:plc:ana/to.atpota.tracker.challenge/3ch`, value: { name: 'Seed swap sprint' } }
  const tracker = { uri: `${hostedSpace}/did:me/to.atpota.tracker.number/3seed`, value: { name: 'Seed swaps' } }
  // Known, added and private: writableGroups would offer it, but for the gate or the grant.
  const ok_ = { uri: hostedSpace, kind: 'hosted', known: true, added: true, private: true, open: false }
  const off = (reason) => V.spaceGate({ status: 'unsupported', supported: false, reason })
  eq(G.newTrackerGroupCode(ok_, { covered: false }), 'not-covered')
  eq(G.newTrackerGroupWords(ok_, { covered: false }), 'Your sign-in doesn’t cover groups on other servers, so a new tracker can’t go in this one.', 'the sign-in doesn’t cover the hostedGroup type')
  eq(G.newTrackerGroupWords(ok_, { gate: off('pds') }), 'Groups aren’t available here yet, so a new tracker can’t go in this one.', 'spaces don’t work on this account')
  eq(G.newTrackerGroupWords(ok_, { gate: off('env-off') }), 'Groups aren’t available here yet, so a new tracker can’t go in this one.', 'nor on this app’s server')
  eq(G.newTrackerGroupWords(ok_, { gate: off('not-granted') }), 'Your sign-in doesn’t cover groups yet, so a new tracker can’t go in this one. Sign out and back in to use them.', 'a sign-in from before they were on: sign in again, as the gate says')
  eq(G.newTrackerGroupWords(ok_, { gate: off('scope') }), 'Your sign-in doesn’t cover groups yet, so a new tracker can’t go in this one. Sign out and back in to use them.')
  eq(G.newTrackerGroupWords(null, { gate: off(null) }), 'Couldn’t check whether groups work here, so a new tracker can’t go in this one.', 'the check had no answer: not a no')
  eq(G.newTrackerGroupWords(null, { gate: V.spaceGate({ status: 'checking' }) }), 'This group hasn’t loaded, so a new tracker can’t go in it.', 'still checking: it hasn’t loaded')
  eq(G.newTrackerGroupWords(null, { gate: V.spaceGate({ supported: true }), covered: true }), 'This group hasn’t loaded, so a new tracker can’t go in it.', 'spaces work and the type is covered: its row hasn’t come in')
  eq(G.newTrackerGroupWords({ ...ok_, open: true, private: false }, { covered: false }), 'This group is open to anyone, so a new tracker can’t go in it.', 'open to anyone is the reason first: covering it would change nothing')
  eq(G.newTrackerGroupWords({ ...ok_, added: false }, { gate: off('pds') }), 'This group hasn’t added [App name] yet, so a new tracker can’t go in it.', 'and not added')
  // The join sheet and Duplicate take the same reasons.
  eq(V.joinCopyLockOf(inHosted, { group: ok_, writable: false, covered: false }), { code: 'not-covered', line: 'Your sign-in doesn’t cover groups on other servers, so a new tracker can’t go in this one.' }, 'the join sheet')
  eq(V.joinCopyLockOf(inHosted, { group: ok_, writable: false, gate: off('pds') }).code, 'spaces-off')
  eq(V.copyLockOf(tracker, ok_, { writable: false, covered: false }), { code: 'not-covered', line: 'Your sign-in doesn’t cover groups on other servers, so a copy can’t go in its group.' }, 'Duplicate')
  eq(V.copyLockOf(tracker, ok_, { writable: false, gate: off('refused') }), { code: 'spaces-off', line: 'Groups aren’t available here yet, so a copy can’t go in its group.' })
  for (const w of [G.newTrackerGroupWords(ok_, { covered: false }), G.newTrackerGroupWords(ok_, { gate: off('pds') }), G.newTrackerGroupWords(ok_, { gate: off('scope') }), G.newTrackerGroupWords(null, { gate: off(null) }), V.copyLockOf(tracker, ok_, { writable: false, covered: false }).line]) {
    plainWords(w, 'a group not offered')
    ok(!/\bspaces?\b/.test(w), `a group is never called a space: ${w}`)
  }
  // One place gives the gate and the grant, and all three callers ask it.
  const store = readFileSync(new URL('../src/state/spaceStore.js', import.meta.url), 'utf8')
  ok(/export function groupOfferWhy\(uri, s = state\) \{\s*return \{ gate: spaceGate\(s\), covered: spaceTypeCovered\(parseSpaceUri\(uri\)\?\.type\) \}/.test(store), 'spaceStore#groupOfferWhy')
  const ts = readFileSync(new URL('../src/state/trackerStore.js', import.meta.url), 'utf8')
  ok(/pushToast\(newTrackerGroupWords\(groupRowFor\(space\), groupOfferWhy\(space\)\), 'error'\)/.test(ts), 'the store’s toast')
  const more = readFileSync(new URL('../src/screens/tracker/settings/MoreSection.jsx', import.meta.url), 'utf8')
  ok(/\.\.\.\(kind === 'hosted' \? groupOfferWhy\(space, sp\) : \{\}\)/.test(more), 'More’s Duplicate')
})

check('final sweep S7: the copy, the join and the toast say a group opened to anyone in one family, each true of its action', () => {
  const hostedSpace = 'at://did:plc:commons/space/to.atpota.tracker.hostedGroup/self'
  const open = { uri: hostedSpace, kind: 'hosted', known: true, added: true, private: false, open: true }
  const tracker = { uri: `${hostedSpace}/did:me/to.atpota.tracker.number/3seed`, value: { name: 'Seed swaps' } }
  const challenge = { uri: `${hostedSpace}/did:plc:ana/to.atpota.tracker.challenge/3ch`, value: {} }
  const toast = G.newTrackerGroupWords(open)
  const join = V.joinCopyLockOf(challenge, { group: open, writable: false }).line
  const copy = V.copyLockOf(tracker, open).line
  eq(toast, 'This group is open to anyone, so a new tracker can’t go in it.', 'the store’s toast (New tracker, a copy, a challenge’s clone)')
  eq(join, toast, 'the join sheet’s "A new tracker for this": the toast, word for word')
  eq(copy, 'Its group is open to anyone, so a copy can’t go in it.', 'More’s Duplicate: the tracker’s group, and a copy')
  eq(V.OPEN_GROUP_COPY, copy)
  const frame = (w) => w.replace(/^(This|Its) group/, 'G').replace(/a new tracker|a copy/, 'X')
  eq(frame(copy), frame(toast), 'one sentence, differing only in whose group and what is made')
  // Every other reason Duplicate gives is the copy form of the toast's.
  for (const g of [null, { ...open, open: false, private: true, added: false }, { ...open, open: false }]) {
    eq(frame(V.copyLockOf(tracker, g, { writable: false }).line), frame(G.newTrackerGroupWords(g)), `the same reason: ${G.newTrackerGroupWords(g)}`)
  }
})

check('wave 6e L6: on a first launch Your challenges waits for your groups’ first listing, never "No challenges yet" before it', () => {
  eq(typeof V.challengesGroupsWait, 'function', 'spacesView says when it waits')
  // The probe (a first launch with no spaces cache), then the first listing.
  eq(V.challengesGroupsWait({ status: 'idle', listing: 'idle' }), true, 'before the spaces store asks: not known')
  eq(V.challengesGroupsWait({ status: 'checking', listing: 'idle' }), true, 'while it asks whether spaces work')
  eq(V.challengesGroupsWait({ status: 'checking', listing: 'loading' }), true)
  eq(V.challengesGroupsWait({ status: 'ready', listing: 'loading' }), true, 'spaces work, your groups not listed yet (a cached device too)')
  eq(V.challengesGroupsWait({ status: 'ready', listing: 'idle' }), true, 'a cache says they work and the listing hasn’t begun')
  eq(V.challengesGroupsWait({ status: 'unsupported', listing: 'loading' }), true, 'a cached no is asked again: it waits for the answer')
  eq(V.challengesGroupsWait({ status: 'ready', listing: 'ready' }), false, 'listed whole: an empty list is none')
  eq(V.challengesGroupsWait({ status: 'unsupported', listing: 'idle' }), false, 'a definite no: nothing to list, nothing to wait for')
  eq(V.challengesGroupsWait({ status: 'ready', listing: 'error' }), false, 'a failed listing says so instead (challengesGroupsShort)')
  eq(V.challengesGroupsWait({ status: 'ready', listing: V.listingShown('loading', 'error') }), false, 'read again after it failed: the failure stands, never a wait')
  eq(V.challengesGroupsWait({ status: 'ready', listing: V.listingShown('loading', 'ready') }), true, 'the shown listing decides')
  const src = readFileSync(new URL('../src/screens/groups/Groups.jsx', import.meta.url), 'utf8')
  ok(/groupsWait=\{challengesGroupsWait\(\{ status: sp\.status, listing \}\)\}/.test(src), 'Groups and challenges asks with the listing as it draws it')
  ok(/const body = !items\.length && \(own !== 'known' \|\| \(groupsWait && !short\)\) \? \(\s*\s*(\/\/[^\n]*\n\s*)?<OwnUnknown own=\{own !== 'known' \? own : online === false \? 'offline' : 'wait'\} className=\{s\.unknown\} \/>/.test(src), 'an empty list waits, a row’s shape (offline, that they load once back online), in place of "No challenges yet"')
  ok(!/groupsWait=\{showGroups/.test(src), 'not only where groups show: on a first launch none do until spaces are known to work')
})

// verify:screens (wave 6e L6): a first launch with no spaces cache whose
// spaces check gets no answer (the PDS answers listSpaces 502) leaves the
// spaces store 'unsupported' with no reason and the listing 'error': no
// group row shows (showGroups false), so Your challenges must still say a
// challenge in a group may be missing, never "No challenges yet".
const probeFail = await (async () => {
  const mem = new Map()
  const had = 'localStorage' in globalThis
  const prev = globalThis.localStorage
  globalThis.localStorage = { getItem: (k) => (mem.has(k) ? mem.get(k) : null), setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k), clear: () => mem.clear() }
  const SS = await import('../src/state/spaceStore.js')
  try {
    const err = Object.assign(new Error('Upstream'), { status: 502, code: 'UpstreamFailure' })
    const client = {
      capabilities: { spaces: true, spacesEnv: true, spaceTypes: { personal: true, group: true, hostedGroup: false } },
      agent: { com: { atproto: { space: { listSpaces: async () => { throw err } } } } },
      session: { did: 'did:plc:probe7first7launch' },
    }
    await SS.initSpaces(client, 'did:plc:probe7first7launch')
    const st = SS.getSpaceState()
    return { status: st.status, reason: st.reason, ownListing: st.ownListing, showGroups: !!st.supported || st.groups.length > 0 }
  } finally {
    SS.resetSpaces({ forgetCache: true })
    if (had) globalThis.localStorage = prev
    else delete globalThis.localStorage
  }
})()
check('verify:screens (wave 6e L6): a first launch whose spaces check got no answer lists no group, and Your challenges still says one may be missing', () => {
  eq(probeFail, { status: 'unsupported', reason: null, ownListing: 'error', showGroups: false }, 'the spaces store after the probe failed for now')
  eq(V.challengesGroupsWait({ status: probeFail.status, listing: probeFail.ownListing }), false, 'it waits for nothing more')
  eq(V.challengesGroupsShort(probeFail.ownListing), 'A challenge in one of your groups may be missing.', 'so the line takes "No challenges yet"’s place')
  const src = readFileSync(new URL('../src/screens/groups/Groups.jsx', import.meta.url), 'utf8')
  ok(!/groupsOut=\{showGroups/.test(src) && /groupsOut=\{challengesGroupsShort\(listing\)\}/.test(src), 'Groups and challenges tells Your challenges even where no group shows')
})

check('verify:screens (wave 6e L1): the join sheet always joins with the card it shows checked', () => {
  const sheet = readFileSync(new URL('../src/screens/challenge/JoinSheet.jsx', import.meta.url), 'utf8')
  // Opened before the group's row came in (the copy held, nothing of yours to count), then the row lifts the lock:
  // "A new tracker for this" is the default as it stands, checked, so Join isn't a button that does nothing.
  ok(/const picked = \(choice === 'copy' && copyLock \? null : choice\) \?\? start/.test(sheet), 'nothing chosen falls back to the default as it stands now')
  ok(/<ChoiceGroup legend="Count it with" value=\{picked\} onChange=\{setChoice\}>/.test(sheet), 'and the group shows that choice')
})

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
