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
 * A window's dates follow the reader's locale, so the group that reads one
 * inside a month runs again under each of OTHER_LOCALES ("between November 1
 * and 30" where the month comes first).
 *
 *   node scripts/check-groups.mjs     → exits 0, prints a line per group
 */
import { spawnSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'

// The artboards' locale and a pinned zone, so every machine reads the same
// days and dates. The locale is fixed when the process starts, so re-run once,
// then once per other locale for the one group that is about them.
const OTHER_LOCALES = ['en-US', 'ja-JP', 'fa-IR']
if (process.env.CHECK_GROUPS_CHILD !== '1') {
  const run = (locale, only) => {
    const posix = `${locale.replace('-', '_')}.UTF-8`
    const env = { ...process.env, CHECK_GROUPS_CHILD: '1', CHECK_GROUPS_ONLY: only, TZ: 'Europe/London', LC_ALL: posix, LANG: posix }
    return spawnSync(process.execPath, [fileURLToPath(import.meta.url), ...process.argv.slice(2)], { stdio: 'inherit', env }).status ?? 1
  }
  const failed = [run('en-GB', ''), ...OTHER_LOCALES.map((locale) => run(locale, locale))].some((status) => status !== 0)
  process.exit(failed ? 1 : 0)
}

const { buildFixture, ARTBOARD_NOW, PREVIEW_DID } = await import('./preview/fixture.mjs')
const G = await import('../src/utils/groups.js')
const M = await import('../src/utils/challengeMake.js')
const E = await import('../src/utils/challengeEdit.js')
const { challengeProgressFor, challengeStoppedWords, compatibleTrackers, templateConnection, trackersOutside, withOutside } = await import('../src/utils/challenge.js')
const { libraryConnection } = await import('../src/utils/library.js')
const FG = await import('../src/utils/friendsGroups.js')
const { deriveGoalStatus } = await import('../src/utils/goals.js')
const { substrateOf } = await import('../src/constants/kinds.js')
const U = await import('../src/utils/units.js')
const W = await import('../src/utils/workout.js')
const F = await import('../src/utils/trackerForm.js')
const K = await import('../src/utils/challengeStreaks.js')
const A = await import('../src/utils/challengeAgain.js')
const V = await import('../src/utils/challengeView.js')

// The two ways to win on days, last in every list of them (D-67).
const ON_DAYS = ['Longest streak', 'Most weeks or months']
// One target for everyone, after one each (D-81 §14).
const TOGETHER = 'Reach a target together'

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

/* ---- a window inside one month, in the reader's locale ---- */

// What a window's dates read as where the month comes first, where the day
// carries a word of its own, and in another calendar. Each runs alone, in a
// process started in its locale (the head of this file).
const ONLY = process.env.CHECK_GROUPS_ONLY || ''
if (ONLY) {
  const reach = (start, end) => ({ substrate: 'number', template: { unit: 'km', scale: 3 }, goal: { type: 'reach', aggregation: 'sum', targetValue: 100000 }, startDate: G.dayIso(start), endDate: G.dayIso(end) })
  const streak = (start, end) => ({ substrate: 'number', template: { inputMethod: 'toggle' }, goal: { type: 'streak', cadence: { frequency: 'daily' } }, startDate: G.dayIso(start), endDate: G.dayIso(end) })
  const line = (start, end) => G.ruleLine(reach(start, end))
  const whole = (start, end) => [G.dayMonth(start), G.dayMonth(end)]
  check(`${ONLY}: this process reads dates in the locale it was started for`, () => {
    eq(new Intl.DateTimeFormat().resolvedOptions().locale, ONLY)
  })

  if (ONLY === 'en-US') {
    check('en-US: a window inside one month says the month first, once', () => {
      eq(line('2026-11-01', '2026-11-30'), 'Reach 100 km between November 1 and 30')
      eq(line('2026-11-01', '2026-11-20'), 'Reach 100 km between November 1 and 20', 'never "between 1 and November 20"')
      eq(G.ruleLine(streak('2026-10-03', '2026-10-17')), 'Longest streak between October 3 and 17')
      eq(G.dayRange('2026-11-01', '2026-11-20'), ['November 1', '20'])
      eq(line('2026-10-28', '2026-11-20'), 'Reach 100 km between October 28 and November 20', 'across two months both are whole, as before')
      eq(line('2026-11-01', '2027-11-20'), 'Reach 100 km between November 1 and November 20', 'the same month of another year is not the same month')
      // The lines that never cut a date read as they did.
      eq(G.ruleLine(streak('2026-10-01', '2026-10-31')), 'Longest streak in October')
      eq(G.ruleLine({ ...reach('2026-11-01', '2026-11-30'), startDate: undefined }), 'Reach 100 km until November 30')
      eq(G.ruleSentence(reach('2026-11-03', '2026-11-20'), new Date('2026-11-10T10:00')), 'Reach 100 km from November 3. Ends Friday, November 20.')
      eq(G.rowLine(reach('2026-11-03', '2026-11-20'), new Date('2026-11-10T10:00')).words, 'Reach 100 km between November 3 and 20 · 10 days left')
    })
  }
  if (ONLY === 'ja-JP') {
    check('ja-JP: the short day keeps what the locale writes after it', () => {
      eq(G.dayRange('2026-11-01', '2026-11-20'), ['11月1日', '20日'])
      eq(line('2026-11-01', '2026-11-20'), 'Reach 100 km between 11月1日 and 20日')
      eq(G.dayRange('2026-10-28', '2026-11-20'), ['10月28日', '11月20日'])
    })
  }
  if (ONLY === 'fa-IR') {
    check('fa-IR: the short day is the full date’s own, in its calendar and its digits', () => {
      // 1 to 20 November is 10 to 29 Aban: one month there too.
      const [from, to] = G.dayRange('2026-11-01', '2026-11-20')
      eq(to, G.dayMonth('2026-11-20'), 'the day comes first, so the end is whole')
      ok(from !== '1' && from !== G.dayMonth('2026-11-01') && G.dayMonth('2026-11-01').startsWith(`${from} `), `the start is the day its full date begins with, not the Gregorian 1: ${from}`)
      eq(line('2026-11-01', '2026-11-20'), `${G.whatWords(reach('2026-11-01', '2026-11-20'))} between ${from} and ${to}`)
    })
    check('fa-IR: a month of ours that is two of the reader’s names both', () => {
      // 1 to 30 November is 10 Aban to 9 Azar.
      ok(G.monthOf('2026-11-01') !== G.monthOf('2026-11-30'), 'two months in this calendar')
      eq(G.dayRange('2026-11-01', '2026-11-30'), whole('2026-11-01', '2026-11-30'))
    })
  }
  console.log(`${passed} passed, ${failed} failed (${ONLY})`)
  process.exit(failed || passed < 2 ? 1 : 0)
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
const readingTracker = st.trackers.find((t) => t.value.name === 'Reading')

// A challenge like D14's "100 km in November", built from Autumn kilometres.
const november = {
  uri: 'at://did:plc:someone/app.ethogram.challenge/3nov',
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
  eq(G.joinedCount(999999), '1000k')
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
  const t = { uri: 'at://x/app.ethogram.number/t', value: { inputMethod: 'value', scale: 0 }, substrate: 'number' }
  const res = challengeProgressFor(v, t, [{ value: { date: '2026-09-30', value: 5 } }, { value: { date: '2026-10-01', value: 1 } }, { value: { date: '2026-10-31', value: 2 } }], { substrateOf, deriveGoalStatus })
  eq(res.current, 3, 'the first and the last day count, the day before does not')
  ok(G.wholeMonth(autumn.value), 'October is a whole month')
  ok(G.wholeMonth(november.value), 'November is a whole month')
  ok(!G.wholeMonth({ startDate: G.dayIso('2026-10-03'), endDate: G.dayIso('2026-10-31') }), 'a part month is not')
})

check('a private group’s board is scored again on a new day', () => {
  const t = { uri: 'at://x/app.ethogram.number/t', value: { inputMethod: 'toggle', scale: 0 }, substrate: 'number' }
  const days = ['2026-10-12', '2026-10-13', '2026-10-14', '2026-10-15'].map((date) => ({ value: { date, value: 1 } }))
  const on = (day) => deriveGoalStatus({ ...t, value: { ...t.value, goal: { type: 'streak', cadence: { frequency: 'daily' } } } }, days, { now: new Date(`${day}T10:00:00`) }).current
  eq([on('2026-10-16'), on('2026-10-17')], [4, 0], 'the same rows, a day later')
  // So the board's rows go by the day, and by your place in it, not only by what was read.
  const hook = readFileSync(new URL('../src/hooks/useSpaceLeaderboard.js', import.meta.url), 'utf8')
  const deps = /return rankParticipants\(out\)[^[]*\[([^\]]*)\]/.exec(hook)?.[1].split(', ') || []
  eq(['mine', 'myTracker', 'myEntries', 'today'].filter((d) => !deps.includes(d)), [], 'what hooks/useSpaceLeaderboard.js keeps its rows by')
})

/* ---- the rule in words ---- */

check('rule lines (D12, D13, D14)', () => {
  eq(G.ruleLine(autumn.value), 'Most km in October')
  eq(G.rowLine(autumn.value, now), { rule: 'Most km in October', when: '13 days left', words: 'Most km in October · 13 days left' }, 'the row line ChallengeLine draws, in its two parts')
  eq(G.ruleSentence(autumn.value, now), 'Most km in October. Ends Saturday 31 October.')
  eq(G.ruleLine(november.value), 'Reach 100 km between 1 and 30 November')
  eq(G.ruleSentence(november.value, now), 'Reach 100 km in November. Starts Sunday 1 November.', 'each date once')
  eq(G.ruleLine(reading.value), 'Longest streak in October')
  eq(G.ruleSentence(autumn.value, new Date('2026-11-03T10:00')), 'Most km in October. Ended Saturday 31 October.')
})

check('a window’s two days: the month once inside one month (other locales: the head of this file)', () => {
  eq(G.dayRange('2026-11-01', '2026-11-30'), ['1', '30 November'])
  eq(G.dayRange('2026-11-03', '2026-11-20'), ['3', '20 November'])
  eq(G.dayRange('2026-09-20', '2026-10-20'), ['20 September', '20 October'], 'across two months')
  eq(G.dayRange('2026-11-01', '2027-11-20'), ['1 November', '20 November'], 'the same month of another year is not the same month')
  eq([G.dayRange('2026-11-01', ''), G.dayRange('', '2026-11-30'), G.dayRange('', '')], [['1 November', ''], ['', '30 November'], ['', '']], 'a day that is missing is left out')
  eq(G.ruleLine({ ...reading.value, startDate: G.dayIso('2026-10-03'), endDate: G.dayIso('2026-10-17') }), 'Longest streak between 3 and 17 October')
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
  eq(G.ruleSentence(reading.value, now), 'Longest streak in October. Ends Saturday 31 October.')
  eq(G.ruleSentence({ substrate: 'number', template: { unit: 'km' }, goal: { type: 'reach', aggregation: 'sum' } }, now), 'Most km.')
})

check('what wins, by goal', () => {
  const W = (goal, extra = {}) => G.whatWords({ substrate: 'number', template: { unit: 'km', scale: 1 }, goal, ...extra })
  eq(W({ type: 'reach', aggregation: 'sum', direction: 'increase' }), 'Most km')
  eq(W({ type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 1000 }), 'Reach 100 km')
  eq(W({ type: 'reach', aggregation: 'mean', direction: 'increase' }), 'Highest average')
  eq(W({ type: 'reach', aggregation: 'sum', direction: 'decrease' }), 'Least km')
  const S = (frequency, timesPerPeriod, winBy) => W({ type: 'streak', cadence: { frequency, ...(timesPerPeriod ? { timesPerPeriod } : {}) } }, winBy ? { winBy } : {})
  eq([S('daily'), S('daily', 1, 'run'), S('weekly', 3, 'run'), S('weekly'), S('weekly', 7), S('monthly', 10, 'run')], ['Longest streak', 'Longest streak', 'Longest run of 3-day weeks', 'Longest run of weeks', 'Longest run of full weeks', 'Longest run of 10-day months'], 'won by the longest run')
  eq([S('weekly', 3, 'periods'), S('weekly', 7, 'periods'), S('weekly', 1, 'periods'), S('monthly', 10, 'periods'), S('daily', 1, 'periods')], ['Most 3-day weeks', 'Most full weeks', 'Most weeks', 'Most 10-day months', 'Most days'], 'won by the most of them')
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
  // A challenge's colour may be one of its maker's own (D-37), read as it is.
  eq(G.challengeColor({ uri: 'x', value: { color: '#c2267a' } }, run), '#C2267A')
  // Its emoji: the trophy for a race, the counted tracker's for a streak (D-37).
  eq(G.challengeEmoji(autumn.value, '🏃'), '🏆')
  eq(G.challengeEmoji(reading.value, '📚'), '📚')
  eq(G.challengeEmoji(reading.value, null), '🏆')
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
  // A board of hundreds, of which only the top was read.
  const top = Array.from({ length: 200 }, (_, n) => ({ id: `p${n}`, current: 400 - n }))
  const page = (current, opts) => G.rankPage([...top, { id: 'y', current, you: true }], autumn.value, opts)
  const far = page(12, { of: 512, place: 347 })
  const me = (rows) => rows.find((r) => r.you)
  eq([me(far).rank, far.at(-1).you, far[0].rank], [347, true, 1], 'past the ones read, your row says where the board has you')
  eq(G.standingFor({ v: autumn.value, board: far }), { strong: '347th', rest: 'of 512', kind: 'rank' })
  eq(G.gapWords(far, autumn.value), '189.0 km to 200th', 'the gap is to the last of the ones read')
  eq(me(page(12, { of: 512, place: null })), undefined, 'a place that couldn’t be read is never said as last of the ones read')
  eq([me(page(350.5, { of: 512 })).rank, me(page(350.5, { of: 512 })).of], [51, 512], 'among the ones read, your rank is the board’s')
  eq([me(page(201, { of: 512 })).rank, me(page(201, { of: 512 })).of], [200, 512], 'level with the last of them')
  eq(me(page(12, { of: 512, place: 180 })).rank, 201, 'a place from before the top moved is never above it')
  eq(G.rankPage([{ id: 'z', current: 5 }, { id: 'y', current: 9, you: true }], autumn.value, { of: 2 }), G.rankRows([{ id: 'z', current: 5 }, { id: 'y', current: 9, you: true }], autumn.value), 'a board read whole')
})

check('a limit ranks the least first', () => {
  const v = { substrate: 'number', template: { unit: 'coffees' }, goal: { type: 'limit', targetValue: 2, cadence: { frequency: 'daily' } } }
  eq(G.rankRows([{ id: 'a', current: 3 }, { id: 'b', current: 1 }], v).map((r) => r.id), ['b', 'a'])
  eq(G.whatWords(v), 'Under 2 coffees a day')
})

/* ---- your standing without a board ---- */

check('a board’s rows: a figure that couldn’t be read is blank, with no bar, and moves nobody else’s', () => {
  const rows = [
    { id: 'a', did: 'a', name: 'Mira', current: 50 },
    { id: 'b', did: 'b', name: 'Sam', current: null },
    { id: 'c', did: 'c', name: '', current: 25 },
    { id: 'y', did: 'y', name: 'Alex', current: 10, you: true },
  ]
  const most = G.boardRows(G.rankRows(rows, autumn.value), autumn.value, { hrefFor: (did) => `/p/${did}` })
  eq(most.map((r) => [r.rank, r.name, r.value, r.fraction, r.href]), [
    [1, 'Mira', '50.0', 1, '/p/a'],
    [2, 'A member', '25.0', 0.5, '/p/c'],
    [3, 'You', '10.0', 0.2, undefined],
    [4, 'Sam', '', null, '/p/b'],
  ])
  const least = { ...autumn.value, goal: { type: 'limit', targetValue: 500, period: 'day' } }
  eq(G.rankOrder(least), 'asc')
  eq(G.boardRows(G.rankRows(rows, least), least).map((r) => [r.name, r.fraction]), [['You', 1], ['A member', 0.4], ['Mira', 0.2], ['Sam', null]], 'the least wins: an unread figure is no 0 to beat')
  eq(G.boardRows(rows.map((r) => ({ ...r, current: r.current && r.current / 10 })), reading.value).map((r) => [r.value, r.unit]), [['5', 'days'], ['', undefined], ['3', 'days'], ['1', 'day']], 'a board won on days says its word with each figure')
  eq([G.boardRows([{ id: 'z', current: 0 }], autumn.value)[0].value, G.boardRows(null, autumn.value)], ['0.0', []], 'a read 0 is a 0')
})

check('the gap is to a figure that could be read', () => {
  const v = autumn.value
  eq(G.gapWords(G.rankRows([{ id: 'y', current: 5, you: true }, { id: 'b', current: null }], v), v), '', 'nobody read to be ahead of')
  const progress = { ...v, substrate: 'project', goal: undefined, template: {} }
  eq(G.gapWords([{ id: 'a', current: null, rank: 1 }, { id: 'y', current: 5, you: true, rank: 2 }], progress), '', 'nor to be behind')
  eq(G.gapWords([{ id: 'y', current: null, you: true, rank: 1 }, { id: 'b', current: 3, rank: 2 }], v), '', 'yours unread')
})

check('a day that names no date is left out of the words', () => {
  const bad = '2026-13-45T12:00:00Z'
  const both = { ...autumn.value }
  const noStart = { ...both, startDate: bad }
  const noEnd = { ...both, endDate: bad }
  const early = new Date('2026-10-05T09:00:00')
  eq(G.whenWords(noStart, early), 'Starts soon')
  eq(G.windowDays(noStart, early), { total: null, elapsed: null, left: 26, startsIn: null })
  eq(G.ruleLine(noStart), 'Most km until 31 October')
  eq(G.ruleSentence(noStart, early), 'Most km. Ends Saturday 31 October.')
  eq(G.ruleLine(noEnd), 'Most km from 1 October')
  eq(G.ruleSentence(noEnd, early), 'Most km from 1 October.')
  eq(G.whenWords(noEnd, early), '')
  eq([G.saidDay(bad), G.saidDay(both.startDate), G.saidDay('')], ['', '2026-10-01', ''])
  for (const v of [noStart, noEnd, { ...both, startDate: bad, endDate: bad }]) {
    const said = [G.ruleLine(v), G.ruleSentence(v, early), G.whenWords(v, early), G.rowLine(v, early).words, G.qualifyWords({ value: v }, run)].join(' | ')
    ok(!/Invalid|NaN/.test(said), said)
  }
})

check('your standing from your own tracker (no board yet)', () => {
  eq(G.standingFor({ v: autumn.value, status: statusFor(autumn), now }), { strong: '47.6', rest: 'km', kind: 'total' })
  const best = statusFor(reading).current
  ok(best > 1 && best <= 18, `the longest run of days in October: ${best}`)
  eq(G.standingFor({ v: reading.value, status: statusFor(reading) }), { strong: String(best), rest: 'days in a row', kind: 'run' })
  eq(G.standingFor({ v: november.value, status: { type: 'reach', current: 47.6, target: 100 }, now }), { strong: '47.6', rest: 'of 100 km', kind: 'target' })
  eq(G.standingFor({ v: november.value, status: { type: 'reach', current: 37.9, target: 400 }, now }).rest, 'of 400 km', 'a round target keeps no decimals')
  eq(G.standingFor({ v: november.value, status: { type: 'reach', current: 2, target: 12.5 }, now }).rest, 'of 12.5 km', 'a target with a fraction keeps it')
  eq(G.standingFor({ v: autumn.value, status: null }), null)
})

check('a recorded miss is not a day done', () => {
  const v = { startDate: G.dayIso('2026-10-12'), endDate: G.dayIso('2026-10-31'), goal: { type: 'streak' } }
  const entries = [
    { value: { date: '2026-10-12', value: 0 } },
    { value: { date: '2026-10-13', value: 1 } },
    { value: { date: '2026-10-13', value: 1 } },
    { value: { date: '2026-10-14' } },
    { value: { date: '2026-10-11', value: 1 } },
  ]
  eq([...K.doneDays(v, entries)], ['2026-10-13', '2026-10-14'], 'a No is no day, one logged twice is one, and only the challenge’s own days')
})

/* ---- won on days (D-67): every figure here is counted by hand ---- */

// 21 September is a Monday and 1 November a Sunday: six whole weeks, the
// fourth of them ending today, Sunday 18 October.
const threeDays = { substrate: 'number', startDate: G.dayIso('2026-09-21'), endDate: G.dayIso('2026-11-01'), winBy: 'periods', goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } }, template: { inputMethod: 'toggle', scale: 0 } }
const daysOn = (...list) => list.map((d) => ({ value: { date: `2026-${d}`, value: 1 } }))
const weeksDone = daysOn('09-21', '09-23', '09-28', '09-29', '10-02', '10-05', '10-06', '10-07', '10-08', '10-13', '10-16')
const standing = (v, entries, at = now) => K.streakStatus(v, K.doneDays(v, entries), at)
const inARow = (v) => ({ ...v, winBy: 'run' })

check('weeks with enough days: the most of them, or the longest run', () => {
  const most = standing(threeDays, weeksDone)
  eq([most.current, most.streak.total, most.progress, most.met], [2, 6, 2 / 6, false], 'the second and the third of six; the first has two days')
  eq(G.standingFor({ v: threeDays, status: most }), { strong: '2', rest: 'of 6 weeks', kind: 'periods' })
  eq(G.streakNote(most), '2 of 3 days this week.')
  const run = standing(inARow(threeDays), weeksDone)
  eq(G.standingFor({ v: inARow(threeDays), status: run }), { strong: '2', rest: 'weeks in a row', kind: 'run' })
  eq(run.streak.going, 2, 'the week that is running doesn’t break it')
  const today = standing(inARow(threeDays), [...weeksDone, ...daysOn('10-18')])
  eq([today.current, today.met, G.streakNote(today)], [3, true, 'This week counts.'])
  eq(G.streakNote(standing(threeDays, daysOn('10-13'))), '1 of 3 days this week, with too few left for it to count.', 'one day left, two to do')
  // A miss, then a longer run: 1, then 3 and 4 of the weeks.
  const gap = daysOn('09-21', '09-22', '09-23', '10-05', '10-06', '10-07', '10-12', '10-13', '10-14')
  eq([standing(threeDays, gap).current, standing(inARow(threeDays), gap).current], [3, 2])
  const after = standing(inARow(threeDays), daysOn('09-21', '09-22', '09-23', '09-28', '09-29', '09-30', '10-12', '10-13', '10-14'))
  eq(G.streakNote(after), 'This week counts, 1 week in a row now.', 'the run that is going isn’t the longest')
})

check('days in a row: the longest run in the dates, whatever came after it', () => {
  const v = { ...threeDays, startDate: G.dayIso('2026-10-01'), endDate: G.dayIso('2026-10-31'), winBy: 'run', goal: { type: 'streak', cadence: { frequency: 'daily' } } }
  const six = daysOn('10-03', '10-04', '10-05', '10-06', '10-07', '10-08', '10-16', '10-17')
  eq([standing(v, six).current, G.streakNote(standing(v, six))], [6, '2 days in a row so far. Today is still to do.'])
  eq(G.streakNote(standing(v, [...six, ...daysOn('10-18')])), '3 days in a row now.')
  eq(G.streakNote(standing(v, daysOn('10-16', '10-17', '10-18'))), 'Still going.')
  eq(G.streakNote(standing(v, daysOn('10-16', '10-17'))), 'Still going. Today is still to do.')
  eq(standing(v, daysOn('09-29', '09-30', '10-01')).current, 1, 'days before it starts are not in the run')
  // Over: the figure stays, and nothing is said about today.
  const over = standing(v, six, new Date(2026, 10, 3, 9))
  eq([over.current, over.met, G.streakNote(over)], [6, null, ''])
  eq(standing({ ...v, winBy: undefined }, six).current, 6, 'one from before the field is a run, as it always said')
})

check('months, a year’s end, and what a week needs', () => {
  const months = { ...threeDays, startDate: G.dayIso('2026-11-01'), endDate: G.dayIso('2027-01-31'), winBy: 'run', goal: { type: 'streak', cadence: { frequency: 'monthly', timesPerPeriod: 2 } } }
  const at = new Date(2027, 0, 31, 9)
  eq(standing(months, [...daysOn('11-01', '11-30', '12-01', '12-31'), { value: { date: '2027-01-01', value: 1 } }], at).current, 2, 'November and December; January has one day')
  eq(K.periodsIn(months), 3)
  eq(K.streakRule({ goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 40 } } }).need, 7, 'a week has seven days')
  eq(K.streakRule({ goal: { type: 'reach' } }), null)
  const won = (by, frequency, timesPerPeriod) => G.whatWords({ ...threeDays, winBy: by, goal: { type: 'streak', cadence: { frequency, timesPerPeriod } } })
  eq([won('run', 'daily'), won('run', 'weekly', 1), won('run', 'weekly', 3), won('periods', 'weekly', 7), won('periods', 'monthly', 12), won('periods', 'daily')], ['Longest streak', 'Longest run of weeks', 'Longest run of 3-day weeks', 'Most full weeks', 'Most 12-day months', 'Most days'])
})

check('how many periods a window holds, counted without listing them', () => {
  // The same worked out day by day: each period's days inside the dates.
  const DAY = 864e5
  const key = (ms) => new Date(ms).toISOString().slice(0, 10)
  const monday = (ms) => ms - ((new Date(ms).getUTCDay() + 6) % 7) * DAY
  const slow = (start, end, freq, need) => {
    const held = new Map()
    for (let at = Date.parse(start); at <= Date.parse(end); at += DAY) {
      const p = freq === 'weekly' ? key(monday(at)) : freq === 'monthly' ? key(at).slice(0, 7) : freq === 'yearly' ? key(at).slice(0, 4) : key(at)
      if (!held.has(p)) held.set(p, [])
      held.get(p).push(key(at))
    }
    return [...held.values()].filter((d) => d.length >= need).map((d, i) => [i + 1, d[0], d.at(-1)])
  }
  let seed = 7
  const pick = (n) => (seed = (seed * 16807) % 2147483647) % n
  for (let i = 0; i < 400; i++) {
    const freq = ['daily', 'weekly', 'monthly', 'yearly'][i % 4]
    const from = Date.parse('2026-01-01') + pick(800) * DAY
    const [start, end] = [key(from), key(from + pick(i % 4 === 3 ? 1200 : 160) * DAY)]
    const need = 1 + pick({ daily: 1, weekly: 7, monthly: 28, yearly: 365 }[freq])
    const v = { startDate: G.dayIso(start), endDate: G.dayIso(end), winBy: 'periods', goal: { type: 'streak', cadence: { frequency: freq, timesPerPeriod: need } } }
    const all = slow(start, end, freq, need)
    const today = from + (pick(300) - 60) * DAY
    const at = new Date(`${key(today)}T12:00:00`)
    const where = `${start} to ${end}, ${need} a ${freq} period, on ${key(today)}`
    eq(K.periodsIn(v), all.length, where)
    const upTo = all.filter(([, a]) => a <= key(today)).length
    const skip = Math.max(0, upTo - 8)
    eq(K.periodColumns(v, { now: at, max: 8 }).map((p) => [p.n, p.from, p.to]), all.length <= 8 ? all : all.slice(skip, skip + 8), where)
  }
  // Someone else's dates, and a year half typed: neither takes the page with it.
  const far = (startDate, endDate, frequency) => ({ startDate, endDate, goal: { type: 'streak', cadence: { frequency } } })
  const t = performance.now()
  for (const f of ['daily', 'weekly', 'monthly']) for (const s of ['0002-01-01', '0202-01-01', '2026-10-01']) K.periodColumns(far(s, '9999-12-31', f), { now })
  eq(K.periodsIn(far('0202-01-01', '2027-01-31', 'daily')) > 600000, true)
  ok(performance.now() - t < 200, 'at once')
})

check('starting one won on days: whole weeks or months, until someone picks the dates', () => {
  const draft = { ...G.emptyDraft(now), source: 'scratch', kind: 'yesno', name: 'Out the door' }
  const weeks = { ...draft, ...G.winPatch(draft, { win: 'periods' }, now) }
  eq([weeks.start, weeks.end], ['2026-10-19', '2026-11-15'], 'four weeks from the next Monday')
  eq(G.draftStreak(weeks), { by: 'periods', freq: 'weekly', need: 3 })
  eq(G.datesNote(weeks), '4 weeks can count. Weeks start on Monday.')
  const months = { ...weeks, ...G.winPatch(weeks, { every: 'monthly' }, now) }
  eq([months.start, months.end, G.datesNote(months)], ['2026-11-01', '2027-01-31', '3 months can count.'])
  const back = { ...months, ...G.winPatch(months, { win: 'streak', every: 'daily' }, now) }
  eq([back.start, back.end, G.datesNote(back)], [draft.start, draft.end, ''], 'and back to 30 days')
  const own = { ...draft, start: '2026-10-20' }
  eq(G.winPatch(own, { win: 'periods' }, now), { win: 'periods' }, 'dates someone picked stay')
  // What it counts changed, so how it's won is asked again: its dates go back with it.
  const over = { ...months, ...G.winPatch(months, { kind: 'amount', win: null }, now) }
  eq([over.start, over.end], [draft.start, draft.end], 'another kind starts from the usual 30 days')
  const short = { ...weeks, start: '2026-10-23', end: '2026-10-24' }
  eq(G.tooShort({ ...threeDays }, '2026-10-23', '2026-10-24'), 'No week in these dates has 3 days.')
  eq(G.draftProblem(short, { now })?.message, 'No week in these dates has 3 days.')
  const f = G.challengeFields({ ...months, need: { monthly: 12 } }, { trackers: [] })
  eq([f.goal, f.winBy], [{ type: 'streak', cadence: { frequency: 'monthly', timesPerPeriod: 12 } }, 'periods'])
  eq(G.challengeFields({ ...draft, win: 'most' }, { trackers: [] }).winBy, undefined, 'one not won on days doesn’t say how')
})

check('its owner’s edit leaves it a week that can count', () => {
  const soon = { uri: 'at://x/app.ethogram.challenge/s', value: { ...threeDays, name: 'Out the door', startDate: G.dayIso('2026-10-19'), endDate: G.dayIso('2026-11-15') } }
  const m = E.editModel(soon, { now, others: 0 })
  const draft = { name: 'Out the door', about: '', start: '2026-10-19', end: '2026-11-15' }
  eq(E.editFields(soon, { ...draft, end: '2026-10-20' }, m).problem, { field: 'end', message: 'No week in these dates has 3 days.' })
  eq(E.editFields(soon, { ...draft, end: '2026-10-25' }, m).fields.endDate, G.dayIso('2026-10-25'), 'one whole week')
  eq(E.editFields(soon, draft, m).problem, null)
})

check('once it is over: who won, and your own line', () => {
  const row = (id, rank, current, you = false) => ({ id, did: id, rank, current, you })
  const notes = (ranked, v) => [...G.resultNotes(ranked, v)]
  const field = [row('mira', 1, 4), row('me', 2, 3, true), row('sam', 3, 0)]
  eq([notes(field, threeDays), G.resultLine(field, threeDays)], [[['mira', 'Won']], ''])
  const tied = [row('mira', 1, 4), row('me', 1, 4, true)]
  eq([notes(tied, threeDays), G.resultLine(tied, threeDays)], [[['mira', 'Won, tied'], ['me', 'Won, tied']], 'You tied for 1st.'])
  eq(G.resultLine([row('me', 1, 4, true), row('mira', 2, 1)], threeDays), 'You won.')
  eq(notes([row('me', 1, 0, true), row('mira', 1, 0)], threeDays), [], 'nobody wins with nothing')
  eq(notes([row('me', 1, 4, true)], threeDays), [], 'nor against nobody')
  // By a limit the figure is the day's; where the least is 1st, someone who never logged has the least.
  eq(notes([row('me', 1, 0, true), row('mira', 1, 0), row('sam', 3, 2)], { substrate: 'number', goal: { type: 'limit', targetValue: 3 } }), [], 'a limit has no winner')
  const least = { substrate: 'number', goal: { type: 'reach', direction: 'decrease', aggregation: 'sum' }, template: {} }
  eq(notes([row('me', 1, 0, true), row('mira', 2, 4)], least), [], 'the least of anything isn’t none of it')
  eq(notes([row('me', 1, 3, true), row('mira', 2, 4)], least), [['me', 'Won']])
  // A target is everyone's own: 100 km.
  const km = [row('mira', 1, 120), row('me', 2, 100, true), row('sam', 3, 99.9)]
  eq([notes(km, november.value), G.resultLine(km, november.value)], [[['mira', 'Reached it'], ['me', 'Reached it']], 'You reached it.'])
  eq(G.resultLine([], november.value, { current: 104 }), 'You reached it.', 'from your own figure, where there is no board')
  eq(G.gapWords([row('mira', 1, 4), row('me', 2, 3, true)], threeDays, { over: true }), '1 week behind 1st')
  eq(G.gapWords([row('mira', 1, 4), row('me', 2, 3, true)], threeDays), '1 week to 1st')
})

check('doing it again: as long, the same setup, the same people', () => {
  const stretch = { name: 'Stretching', substrate: 'number', startDate: G.dayIso('2026-09-14'), endDate: G.dayIso('2026-10-04'), goal: { type: 'streak', cadence: { frequency: 'daily' } }, winBy: 'run', template: { inputMethod: 'toggle', scale: 0 }, visibility: 'public', surprise: 'x' }
  eq(A.againDates(stretch, now), { start: '2026-10-18', end: '2026-11-07' }, '21 days from today')
  eq(A.againDates(threeDays, now), { start: '2026-10-19', end: '2026-11-29' }, 'six whole weeks from the next Monday')
  eq(A.againDates({ ...threeDays, startDate: G.dayIso('2026-08-01'), endDate: G.dayIso('2026-09-30'), goal: { type: 'streak', cadence: { frequency: 'monthly', timesPerPeriod: 10 } } }, now), { start: '2026-11-01', end: '2026-12-31' }, 'two whole months')
  const ME = PREVIEW_DID
  const f = A.againFields(stretch, { name: ' Again ', start: '2026-10-18', end: '2026-11-07', myDid: ME })
  eq(Object.keys(f).sort(), ['endDate', 'goal', 'name', 'startDate', 'substrate', 'template', 'winBy'], 'its setup, and nothing it doesn’t know')
  eq([f.name, f.goal, f.startDate], ['Again', stretch.goal, G.dayIso('2026-10-18')])
  const named = (name, extra = {}) => A.againFields({ ...stretch, ...extra }, { name, start: '2026-10-18', end: '2026-11-07', myDid: ME, space: !!extra.space })
  eq(Array.from(named('🏃'.repeat(150)).name).length, G.NAME_MAX, 'no longer than a name may be')
  eq([named('A', { visibility: 'unlisted' }).visibility, named('A', { visibility: 'unlisted', space: true }).visibility], ['unlisted', undefined], 'one by link stays by link')
  const invited = { ...stretch, allowlist: [ME, 'did:plc:mira', 'did:plc:mira', 42] }
  eq(A.againFields(invited, { name: 'A', start: '2026-10-18', end: '2026-11-07', myDid: ME, makerDid: 'did:plc:jonas' }).allowlist, [ME, 'did:plc:mira', 'did:plc:jonas'], 'whoever made the last one is asked too')
  eq(A.againFields(invited, { name: 'A', start: '2026-10-18', end: '2026-11-07', space: true, myDid: ME }).allowlist, undefined, 'a group’s is the group’s')
  eq([A.againWho(stretch), A.againWho(stretch, { space: true }), A.againWho(invited, { myDid: ME })], ['Anyone can join.', 'Every member can join.', 'It counts only you and the person who was in the last one.'])
  eq(A.againProblem(stretch, { name: ' ', start: '2026-10-18', end: '2026-11-07', now }), { field: 'name', message: 'Give it a name.' })
  eq(A.againProblem(threeDays, { name: 'A', start: '2026-10-20', end: '2026-10-21', now })?.message, 'No week in these dates has 3 days.')
  eq(A.againProblem(stretch, { name: 'A', start: '2026-10-18', end: '2026-11-07', now }), null)
  // The tracker that counted it is the one it takes again, off your profile or not.
  const toggle = (rkey, visibility) => ({ substrate: 'number', rkey, uri: `at://${ME}/app.ethogram.number/${rkey}`, value: { name: rkey, inputMethod: 'toggle', scale: 0, visibility } })
  const [open, off] = [toggle('open', 'public'), toggle('off', 'unlisted')]
  const c = { uri: `at://${ME}/app.ethogram.challenge/a`, value: stretch }
  const spaceOf = () => null
  eq(A.againTracker(c, [off, open], { spaceOf })?.rkey, 'open')
  eq(A.againTracker(c, [off, run], { spaceOf, last: run })?.rkey, run.rkey, 'another of your trackers counted the last one')
  eq(A.againTracker(c, [off], { spaceOf }), null)
})

check('a yes or no won on days takes another of your trackers', () => {
  const c = { uri: 'at://did:plc:mira/app.ethogram.challenge/d', value: { ...threeDays, visibility: 'public' } }
  const m = G.joinModel(c, [run, readingTracker], { spaceOf: () => null })
  const other = m.options.find((o) => o.others)
  eq(other?.others.map((x) => x.label), [run.value.name, readingTracker.value.name])
  eq(m.defaultValue, 'copy', 'never picked for you')
  eq([G.pickOn(m.options, other.value), G.cardOf(m.options, run.uri), G.pickedTracker(m.options, readingTracker.uri)?.rkey], [run.uri, G.OTHER, readingTracker.rkey])
  const km = { ...c, value: { ...c.value, goal: { type: 'reach', aggregation: 'sum' } } }
  eq(G.joinModel(km, [run, readingTracker], { spaceOf: () => null }).options.some((o) => o.others), false, 'only where days are what wins')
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
  eq(G.eyebrowFor({ kind: 'circle', count: 3 }), 'Circle · 3 people')
  eq(G.eyebrowFor({ kind: 'group', count: 3 }), 'Group · 3 people')
  eq(G.boardNote(autumn.value), 'Totals in km, from each person’s tracker for this challenge.')
  eq(G.boardNote(reading.value), 'The longest run of days, from each person’s tracker for this challenge.')
  const weeks = { ...reading.value, goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } } }
  eq([G.boardNote(weeks), G.boardNote({ ...weeks, winBy: 'periods' })], ['The longest run of weeks with 3 days done, from each person’s tracker for this challenge.', 'Weeks with 3 days done, from each person’s tracker for this challenge.'])
})

/* ---- the AppView's board measures what you are scored by ---- */

check('the public board only where it measures the same thing', () => {
  eq(G.boardMeasure(autumn.value), 'total', 'a sum')
  eq(G.boardMeasure(november.value), 'total', 'a target that adds up')
  eq(G.boardMeasure({ substrate: 'number', goal: { type: 'streak', cadence: { frequency: 'daily' } } }), 'run')
  eq(G.boardMeasure({ substrate: 'list', goal: { type: 'reach', basis: 'count' } }), 'total')
  eq(G.boardMeasure({ substrate: 'list', winBy: 'periods', goal: { type: 'streak' } }), 'periods')
  eq(G.boardMeasure({ substrate: 'number', goal: { type: 'reach', basis: 'value', aggregation: 'mean' } }), 'mean', 'an average as one, never beside sums')
  eq(G.boardMeasure({ substrate: 'number', goal: { type: 'reach', aggregation: 'latest' } }), null)
  eq(G.boardMeasure({ substrate: 'number', goal: { type: 'limit', targetValue: 2 } }), null)
  eq(G.boardMeasure({ substrate: 'number', goal: { type: 'range' } }), null)
  eq(G.boardMeasure(reading.value), 'run', 'time, a streak')
  ok(G.newerBoard(reading.value) && !G.newerBoard(autumn.value), 'a streak needs sql/039’s view')
  eq([G.boardSays([{ measure: 'days' }], reading.value), G.boardSays([{ measure: 'run' }], reading.value), G.boardSays([{}], autumn.value)], [false, true, true], 'the view before it ranks by days logged, which nobody is shown')
  eq(G.boardMeasure({ substrate: 'time', goal: { type: 'reach', aggregation: 'sum' } }), 'total')
  eq(G.boardMeasure({ substrate: 'time', goal: { type: 'reach', aggregation: 'mean' } }), null, 'a day’s average of time isn’t the view’s')
  eq(G.boardMeasure({ substrate: 'dataset', goal: { type: 'reach', basis: 'count' } }), 'total', 'a form’s rows')
  eq(G.boardMeasure({ substrate: 'dataset', goal: { type: 'reach', basis: 'field', key: 'km', aggregation: 'sum' } }), 'total', 'one of its columns')
  eq(G.boardMeasure({ substrate: 'dataset', goal: { type: 'reach', basis: 'field', key: 'km', aggregation: 'mean' } }), null)
  eq(G.boardMeasure({ substrate: 'dataset', goal: { type: 'reach', basis: 'rollup', key: 'vol', aggregation: 'sum' } }), null, 'a worked-out total is each person’s own')
  eq(G.boardMeasure({ substrate: 'project' }), 'total', 'steps done')
  eq(G.boardMeasure({ substrate: 'number' }), null, 'no goal')
})

check('your figure on the board is measured as everyone’s is', () => {
  eq(G.boardSelfValue(autumn.value, statusFor(autumn)), 47.6, 'the window total')
  const v = { substrate: 'number', startDate: G.dayIso('2026-10-12'), endDate: G.dayIso('2026-10-31'), goal: { type: 'streak' } }
  eq(G.boardSelfValue(v, { type: 'streak', current: 2 }), 2, 'the longest run')
  eq(G.boardSelfValue({ ...v, goal: { type: 'reach', aggregation: 'mean' } }, { current: 4.2 }), 4.2)
  eq(G.boardSelfValue({ ...v, goal: { type: 'limit', targetValue: 2 } }, { current: 4.2 }), null)
  eq(G.boardSelfValue(autumn.value, { indeterminate: true }), null)
  eq(G.boardSelfValue(autumn.value, null), null)
})

check('a tracker that stopped counting has no figure (P8.3, D-26)', () => {
  // Its counted column went private: challenge.js's stopped status, read nowhere as a figure.
  const NS = 'app.ethogram'
  const fields = (hr) => [
    { key: 'distance', label: 'Distance', type: 'number', unit: 'km', scale: 1 },
    { key: 'hr', label: 'Heart rate', type: 'number', scale: 0, ...(hr ? { visibility: hr } : {}) },
  ]
  const v = { substrate: 'dataset', startDate: G.dayIso('2026-10-01'), endDate: G.dayIso('2026-10-31'), goal: { type: 'reach', basis: 'field', key: 'hr', aggregation: 'sum' }, template: { inputMethod: 'form', fields: fields() } }
  const ride = { uri: `at://${PREVIEW_DID}/${NS}.dataset/ride`, substrate: 'dataset', value: { name: 'Ride', visibility: 'public', inputMethod: 'form', fields: fields('private') } }
  const rows = [
    { rkey: 'a', value: { date: '2026-10-05', fields: [{ key: 'distance', value: 300 }, { key: 'hr', value: 150 }] } },
    { rkey: 'b', value: { date: '2026-10-06', fields: [{ key: 'distance', value: 200 }, { key: 'hr', value: 140 }] } },
  ]
  const deps = { substrateOf, deriveGoalStatus }
  const stopped = challengeProgressFor(v, ride, rows, deps)
  ok(stopped?.stopped?.key === 'hr' && stopped.indeterminate && stopped.current === null, `stopped: ${JSON.stringify(stopped)}`)
  eq(G.boardSelfValue(v, stopped), null, 'boardSelfValue')
  eq(G.boardSelfValue(autumn.value, stopped), null, 'even where the board measures a total')
  const streakV = { substrate: 'number', startDate: G.dayIso('2026-10-12'), endDate: G.dayIso('2026-10-31'), goal: { type: 'streak' } }
  eq(G.boardSelfValue(streakV, stopped), null, '…or a streak')
  eq(G.standingFor({ v, status: stopped }), null, 'standingFor: no figure for the rows and the hero')
  eq(G.standingFor({ v: streakV, status: stopped }), null, '…not even a run')
  const entry = { challenge: { uri: 'at://x/c/1', value: v } }
  eq(FG.challengeFigure(entry, stopped), null, "friendsGroups' card figure")
  eq(FG.figureText(FG.challengeFigure(entry, stopped)), '', '…and its text')
  eq(challengeStoppedWords(stopped, 'Ride'), 'Heart rate is private now, so Ride doesn’t count here.')
  // An off-your-profile column keeps counting, and so does a public one.
  const off = { ...ride, value: { ...ride.value, fields: fields('unlisted') } }
  const offSt = challengeProgressFor(v, off, rows, deps)
  eq([offSt.stopped, offSt.current], [undefined, 290], 'off your profile counts')
  eq(G.standingFor({ v, status: offSt })?.strong, '290', '…with its figure')
  // A group's space: a tracker there has no column of its own private, so it scores as before.
  const GROUP = `at:space/${PREVIEW_DID}/${NS}.group/3kgroup`
  const gv = { ...v, visibility: 'unlisted' }
  const gride = { uri: `${GROUP}/${PREVIEW_DID}/${NS}.dataset/gride`, space: GROUP, substrate: 'dataset', value: { ...ride.value, visibility: 'unlisted' } }
  const gst = challengeProgressFor(gv, gride, rows, deps)
  eq([gst.stopped, gst.current, gst.indeterminate], [undefined, 290, false], 'a group-space challenge on a space tracker is unaffected')
  eq(G.standingFor({ v: gv, status: gst, entries: rows, now })?.strong, '290', '…and its standing reads')
})

check('invite only: the board counts only the people on its list', () => {
  const c = { uri: 'at://did:plc:maker/app.ethogram.challenge/3x', value: { ...november.value, allowlist: ['did:plc:maker', 'did:plc:mira'] } }
  ok(G.notInvited(c, 'did:plc:sam'), 'not on the list')
  ok(!G.notInvited(c, 'did:plc:mira'), 'on the list')
  ok(!G.notInvited(c, null) === false, 'signed out is not on it')
  ok(!G.notInvited(november, 'did:plc:sam'), 'an open challenge')
  const space = 'at:space/did:plc:maker/app.ethogram.group/3g'
  ok(!G.notInvited({ uri: `${space}/did:plc:maker/app.ethogram.challenge/3c`, value: c.value }, 'did:plc:sam'), 'a group is its members')
})

check('the main action names the tracker on a challenge page', () => {
  eq(G.actionWords({ kind: 'start', label: 'Start' }, 'Reading'), 'Start Reading')
  eq(G.actionWords({ kind: 'stop', label: 'Stop' }, 'Reading'), 'Stop Reading')
  eq(G.actionWords({ kind: 'sheet', label: 'Add a note' }, 'Garden log'), 'Add a note to Garden log')
  eq(G.actionWords({ kind: 'sheet', label: 'Pick one' }, 'Mood words'), 'Pick one for Mood words')
  eq(G.actionWords({ kind: 'sheet', label: 'Log Run' }, 'Run'), 'Log Run', 'already named')
  eq(G.actionWords({ kind: 'unarchive', label: 'Unarchive' }, 'Run'), 'Unarchive Run')
  eq(G.actionWords({ kind: 'milestone', label: 'Mark Tiles done' }, 'Kitchen reno'), 'Mark Tiles done')
  eq(G.actionWords({ kind: 'library', label: 'Add a book' }, 'Books'), 'Add a book')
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
  const kg = { uri: 'at://x/app.ethogram.challenge/kg', value: { ...november.value, template: { inputMethod: 'value', unit: 'miles', scale: 1 } } }
  const m = G.joinModel(kg, st.trackers, { checkins: st.checkins.value.checkins })
  eq(m.options, [])
  eq(m.defaultValue, 'copy')
  eq(m.copy.description, 'Starts empty, set up exactly like everyone else’s.')
  eq(m.checkin?.id, 'morning', 'the first check-in')
})

check('joining: a check-in with no name is a check-in', () => {
  for (const name of [undefined, '', '  ']) {
    const m = G.joinModel(november, st.trackers, { checkins: [{ id: 'x', ...(name === undefined ? {} : { name }), trackers: [] }] })
    eq(G.checkinWords(m.checkin), 'Add it to a check-in')
  }
})

check('joining a group: no check-in, the members see it', () => {
  const space = 'at:space/did:plc:preview7harness7fixturez/app.ethogram.group/3grp'
  const c = { uri: `${space}/did:plc:preview7harness7fixturez/app.ethogram.challenge/3c`, value: november.value }
  const m = G.joinModel(c, st.trackers, { checkins: st.checkins.value.checkins })
  eq(m.options.map((o) => o.title), ['Your Run tracker'], 'a public tracker of yours can count for a group (D-57)')
  ok(/It stays public, not only for members\.$/.test(m.options[0].description), m.options[0].description)
  eq(m.checkin, null)
  c.space = space
  const spaceOfT = (t) => t?.space || null
  const off = { ...run, uri: `${run.uri}off`, value: { ...run.value, name: 'Quiet run', visibility: 'unlisted' } }
  const personal = { ...run, uri: 'at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.number/p', space: 'at:space/did:plc:me/app.ethogram.personal/self' }
  const inIt = { ...run, uri: `${space}/did:plc:preview7harness7fixturez/app.ethogram.number/in`, space, value: { ...run.value, name: 'Crew km' } }
  const j = G.joinModel(c, [off, personal, run, inIt], { spaceOf: spaceOfT })
  eq(j.options.map((o) => o.title), ['Your Crew km tracker', 'Your Quiet run tracker', 'Your Run tracker'], 'in the group first; never one in another space')
  ok(/It stays off your profile, not only for members\.$/.test(j.options[1].description), j.options[1].description)
  ok(!/It stays/.test(j.options[0].description), j.options[0].description)
  eq(G.joinModel(c, [off], { spaceOf: spaceOfT }).defaultValue, 'copy', 'one off your profile is offered, never picked for you')
  eq(G.joinSentence(c), 'Joining shows your name and November km to the other members. Leave any time; what you log stays yours.')
  ok(G.joinable(c.value, now), 'joinable before it starts')
  ok(!G.joinable(autumn.value, new Date('2026-11-05T10:00')), 'not after it ends')
})

/* ---- starting one ---- */

check('what a challenge counts from another app is read as anyone’s record (D-57)', () => {
  const chal = (connection, more = {}, tplMore = {}) => ({ uri: 'at://you/app.ethogram.challenge/1', value: { name: 'X', substrate: 'number', template: { inputMethod: 'value', unit: 'books', scale: 0, connection, ...tplMore }, goal: { type: 'reach', basis: 'value', aggregation: 'sum' }, startDate: '2026-10-01T12:00:00.000Z', ...more } })
  eq(templateConnection(chal(libraryConnection('books')).value), libraryConnection('books'))
  eq(templateConnection(chal({ collection: 'com.example.walk', connectedAt: 'x', backfilledAt: 'y' }).value), { collection: 'com.example.walk', metric: 'count' }, 'never when its owner connected it')
  for (const bad of [null, 'x', 7, [], {}, { collection: 3 }, { collection: 'walks' }, { collection: '../x.y.z' }, { collection: 'com.example.walk', filters: 9 }, { collection: 'com.example.walk', filters: [{ path: {} }] }, { collection: 'com.example.walk', metric: 'sum', field: 4 }]) {
    const c = chal(bad)
    eq(templateConnection(c.value), null, JSON.stringify(bad))
    eq(G.joinModel(c, []).copy.title, 'A new tracker for this', 'and the Join sheet still opens')
  }
  eq(templateConnection(chal(libraryConnection('books'), { substrate: 'time' }).value), null, 'only a number fills itself in')
  eq(templateConnection(chal(libraryConnection('books'), {}, { inputMethod: 'counter' }).value), null, 'and only an amount')
  eq([templateConnection(null), templateConnection({})], [null, null])
  eq(G.joinModel(chal(libraryConnection('books')), []).copy.description, 'Fills itself in from your Bookhive.')
  eq(G.joinModel(chal(libraryConnection('books')), [], { checkins: [{ id: 'evening', name: 'Evening', trackers: [] }] }).checkin, null, 'nothing to ask in a check-in')
})

check('a group’s board: who counts it with a tracker outside the group (D-57)', () => {
  const grp = 'at:space/did:plc:me/app.ethogram.group/3g'
  const chal = { uri: `${grp}/did:plc:me/app.ethogram.challenge/3c` }
  const p = (did, tracker, challenge = chal.uri) => ({ did, value: { challenge, tracker } })
  const mira = 'at://did:plc:mira/app.ethogram.number/books'
  const field = {
    participants: [
      p('did:plc:mira', mira),
      p('did:plc:mira', mira),
      p('did:plc:jonas', `${grp}/did:plc:jonas/app.ethogram.number/k`),
      p('did:plc:sam', mira),
      p('did:plc:me', 'at://did:plc:me/app.ethogram.number/books'),
      p('did:plc:lena', 'at://did:plc:lena/app.ethogram.number/x', `${grp}/did:plc:me/app.ethogram.challenge/other`),
      p('did:plc:ana', null),
    ],
    trackers: [{ uri: 'in' }],
    entriesByTracker: { in: [1] },
    partial: false,
  }
  eq(trackersOutside(field, chal, 'did:plc:me'), [{ did: 'did:plc:mira', uri: mira }], 'once each, their own alone, in this challenge, not yours')
  eq(trackersOutside(null, chal), [])
  const joined = withOutside(field, { trackers: [{ uri: mira }], entriesByTracker: { [mira]: [2] }, missed: [] })
  eq([joined.trackers, joined.entriesByTracker, joined.partial], [[{ uri: 'in' }, { uri: mira }], { in: [1], [mira]: [2] }, false])
  ok(withOutside(field, { trackers: [], entriesByTracker: {}, missed: [mira] }).partial, 'one that couldn’t be read is said')
  ok(withOutside({ ...field, partial: true }, { trackers: [], entriesByTracker: {}, missed: [] }).partial)
})

check('what it can count, and how it is won', () => {
  eq(G.SCRATCH_KINDS.map((k) => k.id), ['amount', 'count', 'yesno', 'time', 'notes', 'rating', 'workout', 'form', 'project', 'books', 'films', 'coffee', 'auto'], 'every kind New tracker has, but a game')
  eq(G.SCRATCH_KINDS.filter((k) => k.own).map((k) => k.id), ['rating', 'workout', 'form', 'project', 'books', 'films', 'coffee', 'auto'], 'the ones with a setup of their own')
  ok(G.SCRATCH_KINDS.every((k) => k.sub.length <= 21), 'each caption fits one line of a two-up tile at 390px')
  const fromRun = G.metricOf({ source: 'tracker', trackerUri: run.uri }, st.trackers)
  eq(fromRun, { substrate: 'number', inputMethod: 'value', unit: 'km', scale: 1, rating: null })
  eq(G.winOptions(fromRun).map((w) => w.title), ['Most km', 'Reach a target', TOGETHER, ...ON_DAYS])
  eq(G.winOptions(G.metricOf({ source: 'scratch', kind: 'yesno' })).map((w) => w.id), ['streak', 'periods', 'most', 'together'])
  eq(G.winOptions(G.metricOf({ source: 'scratch', kind: 'time' })).map((w) => w.title), ['Most time', 'Reach a target', TOGETHER, ...ON_DAYS])
  eq(G.winOptions(G.metricOf({ source: 'scratch', kind: 'notes' })).map((w) => w.title), ['Most entries', 'Reach a target', TOGETHER, ...ON_DAYS])
  eq(G.winOptions({ substrate: 'project' }), [])
  const sources = G.sourceTrackers(st.trackers).map((t) => t.value.name)
  ok(sources.includes('Run') && sources.includes('Reading') && sources.includes('Kitchen reno'), 'trackers it can start from')
  // One that fills itself in starts a challenge like any other (D-31), and
  // everyone's fills itself in (D-57).
  const books = { uri: 'at://me/app.ethogram.number/books', substrate: 'number', value: { name: 'Books', visibility: 'public', inputMethod: 'value', unit: 'books', scale: 0, connection: { ...libraryConnection('books'), connectedAt: now.toISOString(), backfilledAt: now.toISOString() } } }
  eq(G.sourceTrackers([books, { ...books, value: { ...books.value, archivedAt: now.toISOString() } }]), [books], 'Books, until it is archived')
  const made = G.challengeFields({ ...G.emptyDraft(now), source: 'tracker', trackerUri: books.uri, win: 'most', name: 'Winter reading' }, { trackers: [books] })
  eq(made.template, { inputMethod: 'value', unit: 'books', scale: 0, connection: libraryConnection('books') }, 'what it counts, never when yours was connected')
  const byHand = { ...books, uri: 'at://me/app.ethogram.number/hand', value: { ...books.value, connection: undefined } }
  eq(compatibleTrackers({ uri: 'at://me/app.ethogram.challenge/1', value: made }, [books, byHand]), [books, byHand], 'both count for it')
})

check('goals for a win (the shared #goal shape)', () => {
  const km = { substrate: 'number', inputMethod: 'value', unit: 'km', scale: 1 }
  eq(G.goalForWin('most', km), { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase' })
  eq(G.goalForWin('reach', km, 100), { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 1000 })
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
  eq(G.draftBlocker({ ...d, where: 'group' }, { trackers: st.trackers, now, step: 'who' }), 'Name the new circle, or pick one.')
  eq(G.draftBlocker({ ...d, end: '2026-10-01', start: '2026-09-01' }, { trackers: st.trackers, now }), 'The end has already passed.')
})

check('the first problem names its control', () => {
  const d = { ...G.emptyDraft(now), source: 'tracker', trackerUri: run.uri }
  eq(G.draftProblem(d, { trackers: st.trackers, now, step: 'rules' }), { step: 'rules', field: 'win', message: 'Pick how it’s won.' })
  eq(G.draftProblem({ ...d, win: 'reach' }, { trackers: st.trackers, now, step: 'rules' })?.field, 'target')
  eq(G.draftProblem({ ...d, win: 'most' }, { trackers: st.trackers, now, step: 'rules' })?.field, 'name')
  // A target that would be stored as 0 is no target; a count is whole.
  const rules = (o) => G.draftProblem({ ...G.emptyDraft(now), source: 'scratch', win: 'reach', name: 'x', ...o }, { now, step: 'rules' })
  const whole = { step: 'rules', field: 'target', message: 'The target is a whole number, 1 or more.' }
  eq(rules({ kind: 'notes', target: '0.5' }), whole, 'half a note')
  eq(rules({ kind: 'notes', target: '2.5' }), whole, 'two and a half')
  for (const target of ['0.4', '0.5', '2.5']) eq(rules({ kind: 'count', unit: 'glasses', target }), whole, `${target} of something counted in ones`)
  eq(rules({ kind: 'count', unit: 'glasses', target: '1000' }), null)
  eq([rules({ kind: 'notes', target: '1' }), rules({ kind: 'notes', target: '30' }), rules({ kind: 'amount', unit: 'km', scale: 1, target: '0.5' })], [null, null, null], 'one, thirty, and half a km are targets')
  eq(rules({ kind: 'notes', target: '0' }).message, 'Set a target above 0.')
  // A pad set to a language that writes 2,5 has no point to type.
  eq([rules({ kind: 'amount', unit: 'km', scale: 1, target: '2,5' }), rules({ kind: 'time', target: '1,5' })], [null, null], 'a decimal comma')
  eq(rules({ kind: 'count', unit: 'glasses', target: '2,5' }), whole, 'and two and a half still isn’t whole')
  eq([G.goalForWin('reach', { substrate: 'number', scale: 1 }, '2,5').targetValue, G.goalForWin('reach', { substrate: 'time' }, '1,5').targetValue], [25, 5400], 'stored as 2.5 and 1.5 hours')
  // Grouped as the viewer's language groups, it is that number (utils/scale.js#typedNumber).
  const EN = { locale: 'en-US' }
  const DE = { locale: 'de-DE' }
  eq(['1,500', '12,000', '2,5'].map((t) => G.goalForWin('reach', { substrate: 'number', scale: 1 }, t, EN).targetValue), [15000, 120000, 25], '1,500 km typed in English is 1,500 km')
  eq(['1,500', '1.500', '2,5'].map((t) => G.goalForWin('reach', { substrate: 'number', scale: 1 }, t, DE).targetValue), [15, 15000, 25], 'and 1.5 in German, whose 1.500 it is')
  eq(G.goalForWin('reach', { substrate: 'list' }, '1,500', EN).targetValue, 1500, 'a count of entries')
  const thousand = { ...G.emptyDraft(now), source: 'scratch', kind: 'count', unit: 'steps', win: 'reach', target: '1,500', name: 'Steps' }
  eq([G.draftProblem(thousand, { now, step: 'rules' }), G.draftProblem(thousand, { now, step: 'rules', ...EN })], [whole, null], '1,500 steps is a whole target')
  eq([G.challengeFields(thousand, EN).goal.targetValue, G.draftRule(thousand, EN)], [1500, 'Reach 1,500 steps between 18 October and 16 November'], 'written, and said, as 1,500')
  eq(rules({ kind: 'amount', unit: 'km', scale: 1, target: '0.04' }).message, 'Set a target above 0.', 'less than its first place')
  eq(G.draftProblem({ ...d, win: 'most', name: 'x', end: '2026-01-01' }, { trackers: st.trackers, now, step: 'rules' })?.field, 'end')
  eq(G.draftProblem({ ...d, win: 'most', name: 'x' }, { trackers: st.trackers, now, step: 'rules' }), null)
  eq(G.draftProblem({ ...d, win: 'most', name: 'x', where: 'group' }, { trackers: st.trackers, now })?.field, 'group')
  eq(G.draftProblem({ ...d, win: null, name: 'x', where: 'group' }, { trackers: st.trackers, now })?.step, 'rules', 'the last step finds an earlier one')
})

check('taking part as you make it: what you can count it with (D-3, D-57)', () => {
  const spaceOfT = (t) => t?.space || null
  const km = (rkey, name, visibility, more = {}) => ({ uri: `at://me/app.ethogram.number/${rkey}`, substrate: 'number', value: { name, visibility, inputMethod: 'value', unit: 'km', scale: 1 }, ...more })
  const pub = km('run', 'Run', 'public')
  const off = km('mood', 'Mood', 'unlisted')
  const grp = 'at:space/did:plc:me/app.ethogram.group/3g'
  const inGroup = km('c', 'Crew km', 'unlisted', { uri: `${grp}/did:plc:me/app.ethogram.number/c`, space: grp })
  const personal = km('p', 'Resting pulse', 'unlisted', { uri: 'at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.number/p', space: 'at:space/did:plc:me/app.ethogram.personal/self' })
  ok(G.bindsAsIs(pub, { where: 'public' }, spaceOfT), 'a public tracker in a public challenge')
  ok(!G.bindsAsIs(off, { where: 'public' }, spaceOfT), 'off your profile: a copy, as the join sheet would')
  ok(G.bindsAsIs(inGroup, { where: 'group', group: grp }, spaceOfT), 'in its own group')
  ok(!G.bindsAsIs(inGroup, { where: 'group', group: null }, spaceOfT), 'a new group')
  ok(!G.bindsAsIs(personal, { where: 'public' }, spaceOfT), 'a private space')
  ok(G.bindsAsIs(pub, { where: 'group', group: grp }, spaceOfT) && G.bindsAsIs(off, { where: 'group', group: null }, spaceOfT), 'from your public repo, in any group')
  const from = (t, more = {}) => ({ ...G.emptyDraft(now), source: 'tracker', trackerUri: t.uri, win: 'most', name: 'Autumn', ...more })
  const model = (d, trackers, more = {}) => G.countModel(d, { trackers, spaceOf: spaceOfT, locale: 'en-GB', ...more })
  // Started from a public one: that one counts, a new one the other way.
  const own = model(from(pub), [pub, off, personal])
  eq([own.options.map((o) => o.label), own.value, own.tracker], [['Your Run tracker', 'A new tracker for this'], pub.uri, pub])
  // Your other that fits is offered, the one it is built from first and picked.
  const second = km('walk', 'Walk', 'public')
  eq(model(from(pub), [second, pub]).options.map((o) => o.value), [pub.uri, second.uri, 'copy'])
  eq(model(from(pub, { countWith: second.uri }), [second, pub]).tracker, second, 'the one you pick')
  eq(model(from(pub, { countWith: 'copy' }), [second, pub]).tracker, null)
  eq(model(from(pub, { countWith: 'at://me/app.ethogram.number/gone' }), [second, pub]).value, pub.uri, 'one that no longer fits: the one offered')
  // Off your profile, or in a private space: a new one, and why.
  const o = model(from(off), [off])
  eq([o.options, o.value, o.copyNote], [[], 'copy', 'Mood is off your profile, so a new public one set up the same way counts for you.'])
  eq(model(from(personal), [personal]).copyNote, 'Resting pulse is in a private space, so a new one set up the same way counts for you.')
  const why = model(from(off), [off, pub])
  eq([why.options.map((x) => x.label), why.value, why.options[1].note], [['Your Run tracker', 'A new tracker for this'], 'copy', 'Mood is off your profile, so a new public one set up the same way counts for you.'], 'another of yours is offered, not picked for you')
  // Something new: yours that fit are offered, a new one picked.
  const fresh = { ...G.emptyDraft(now), source: 'scratch', kind: 'amount', unit: 'km', scale: 1, win: 'most', name: 'Autumn' }
  eq([model(fresh, [pub]).value, model(fresh, [pub]).options.length, model(fresh, [off]).options], ['copy', 2, []])
  // No room for a new one (D-43): it is there, locked, and nothing is picked that can't be.
  const full = model(fresh, [pub], { full: 'No room.' })
  eq([full.value, full.options[1].disabled, full.options[1].note], [null, true, 'No room.'])
  eq(G.draftProblem(fresh, { trackers: [pub], now, step: 'who', counting: full }), { step: 'who', field: 'countWith', message: 'Pick what you count it with.' })
  eq(G.draftProblem({ ...fresh, takePart: false }, { trackers: [pub], now, step: 'who', counting: full }), null, 'nothing to pick when you don’t take part')
  eq([model(from(pub), [pub], { full: 'No room.' }).value, model(fresh, [], { full: 'No room.' }).value], [pub.uri, null])
  // One that fills itself in, and so does its copy; yours from the same records is picked.
  const fills = (t) => ({ ...t, value: { ...t.value, name: 'Books', unit: 'books', scale: 0, connection: { ...libraryConnection('books'), connectedAt: now.toISOString() } } })
  const mine = fills(pub)
  const start = { start: '2026-10-01', end: '2026-10-31' }
  eq(model(from(mine, start), [mine]).options.map((x) => x.note), ['What’s in Books from 1 October counts.', 'Fills itself in from your Bookhive.'])
  eq(model(from(fills(off)), [fills(off)]).copyNote, 'Books is off your profile, so a new public one that fills itself in from your Bookhive counts for you.')
  eq(model(from(mine, { ...start, where: 'group', group: grp }), [mine]).options.map((x) => x.note), ['What’s in Books from 1 October counts. It stays public, not only for members.', 'Fills itself in from your Bookhive, off your profile.'])
  const made = { ...G.emptyDraft(now), source: 'scratch', kind: 'books', make: M.makeFor('books'), win: 'most', name: 'Winter', built: M.builtFrom(M.makeFor('books'), { now, system: 'metric' }) }
  eq(model(made, [mine]).value, mine.uri, 'a new Books challenge counts with your Books')
  eq(model(made, [pub]).value, 'copy')
  eq(model({ ...made, where: 'group' }, [fills(off)]).value, 'copy', 'never one off your profile by itself')
  ok(G.setupLeaves(personal, { where: 'public' }, spaceOfT), 'a private tracker’s setup into a public challenge')
  ok(G.setupLeaves(inGroup, { where: 'group', group: 'at:space/did:plc:me/app.ethogram.group/other' }, spaceOfT), 'into another group')
  ok(!G.setupLeaves(inGroup, { where: 'group', group: grp }, spaceOfT), 'its own group')
  ok(!G.setupLeaves(pub, { where: 'public' }, spaceOfT), 'a public tracker')
})

/* ---- one target everyone reaches together (D-81 §14) ---- */

const MOST = { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase' }
const KM = { inputMethod: 'value', unit: 'km', scale: 1 }
const LOIRE = { name: 'The Loire', substrate: 'number', template: KM, goal: MOST, sharedTarget: 100000, startDate: G.dayIso('2026-10-09'), endDate: G.dayIso('2026-11-07') }

check('together: which challenges are one', () => {
  const on = (more) => G.hasShared({ ...LOIRE, ...more })
  ok(on({}), 'a total and its figure')
  ok(on({ substrate: 'time', template: {}, goal: { type: 'reach', aggregation: 'sum' } }) && on({ substrate: 'list', template: {}, goal: { type: 'reach', basis: 'count' } }) && on({ template: { inputMethod: 'toggle' } }), 'time, entries and days done add up too')
  const no = {
    'no figure': { sharedTarget: undefined },
    'nothing': { sharedTarget: 0 },
    'not a figure': { sharedTarget: 'lots' },
    'everyone’s own target': { goal: { ...MOST, targetValue: 1000 } },
    'an average': { goal: { ...MOST, aggregation: 'mean' } },
    'the least': { goal: { ...MOST, direction: 'decrease' } },
    'a streak': { goal: { type: 'streak', cadence: { frequency: 'daily' } } },
    'a limit': { goal: { type: 'limit' } },
    'a project': { substrate: 'project', goal: undefined, template: {} },
    'no goal': { goal: undefined },
  }
  for (const [why, more] of Object.entries(no)) ok(!on(more), why)
  ok(!G.hasShared(null) && !G.hasShared(undefined), 'no record')
  // A record is a stranger's: whatever it says beside the figure, it reads as what it is without it.
  eq(G.whatWords({ ...LOIRE, ...no['a streak'] }), 'Longest streak')
  eq(G.whatWords({ ...LOIRE, ...no['everyone’s own target'] }), 'Reach 100 km')
})

check('together: the rule, and what everyone has added up', () => {
  eq(G.whatWords(LOIRE), 'Reach 10,000 km together')
  eq(G.ruleLine(LOIRE), 'Reach 10,000 km together between 9 October and 7 November')
  eq(G.ruleSentence(LOIRE, now), 'Reach 10,000 km together from 9 October. Ends Saturday 7 November.')
  const f = G.sharedFigure(LOIRE, 3412.9)
  eq([f.strong, f.rest, f.full, f.met, f.value, f.max], ['3,412', 'of 10,000 km', '3,412 km', false, 3412.9, 10000], 'whole kilometres')
  eq([G.sharedFigure(LOIRE, 47.68).strong, G.sharedFigure(LOIRE, 0).strong, G.sharedFigure(LOIRE, null).strong], ['47.6', '0', '0'], 'one place under 100')
  const close = G.sharedFigure(LOIRE, 9999.96)
  eq([close.strong, close.met], ['9,999', false], 'just short never reads as there')
  eq([G.sharedFigure(LOIRE, 10000).met, G.sharedFigure(LOIRE, 12000.4).strong], [true, '12,000'], 'and past it says so')
  eq(G.sharedFigure(LOIRE, 0.3 * 3).strong, '0.9', 'no float’s dust')
  // A yes or no in days, entries as entries, a workout in its own words, time as time.
  const days = { ...LOIRE, template: { inputMethod: 'toggle' }, sharedTarget: 1000 }
  eq([G.whatWords(days), G.sharedFigure(days, 312).full, G.sharedFigure(days, 1).full], ['Reach 1,000 days done together', '312 days done', '1 day done'], 'never “days” alone, which reads as how long it lasts')
  eq(G.sharedFigure(days, 312).rest, 'of 1,000 days done')
  const notes = { ...LOIRE, substrate: 'list', template: { inputMethod: 'note' }, goal: { type: 'reach', basis: 'count' }, sharedTarget: 1500 }
  eq([G.whatWords(notes), G.sharedFigure(notes, 1200).full, G.sharedFigure(notes, 1).full], ['Reach 1,500 entries together', '1,200 entries', '1 entry'])
  const runs = { ...notes, substrate: 'dataset', template: { inputMethod: 'form', entryMode: 'workout', sport: 'run', fields: [] } }
  eq([G.whatWords(runs), G.sharedFigure(runs, 1200).full], ['Reach 1,500 runs together', '1,200 runs'])
  const time = { ...LOIRE, substrate: 'time', template: {}, goal: { type: 'reach', aggregation: 'sum' }, sharedTarget: 3600000 }
  eq([G.whatWords(time), G.sharedFigure(time, 45000).strong, G.sharedFigure(time, 4320000).strong], ['Reach 1,000h together', '12h 30m', '1,200h'])
  // Measured: stored in metres, read in the viewer's unit.
  const base = { ...LOIRE, template: { inputMethod: 'value', unit: 'm', scale: 3, dimension: 'distance' }, sharedTarget: 1000000000 }
  const read = (system) => {
    U.setUnitsViewer({ system, did: PREVIEW_DID })
    const { strong, rest, full } = G.sharedFigure(base, 340100)
    U.setUnitsViewer({ system: null, did: null })
    return [strong, rest, full]
  }
  eq(read('metric'), ['340', 'of 1,000 km', '340 km'])
  eq(read('imperial'), ['211', 'of 621.37 mi', '211 mi'])
})

check('together: nobody is ahead, and nobody wins', () => {
  const ranked = G.rankRows([{ id: 'a', current: 120 }, { id: 'b', current: 90, you: true }, { id: 'c', current: 30 }], LOIRE)
  eq(G.gapWords(ranked, LOIRE), '')
  eq(G.resultNotes(ranked, LOIRE).size, 0, 'over, no one won it')
  const status = { type: 'reach', current: 90, target: null }
  eq(G.standingFor({ v: LOIRE, status, board: ranked }), { strong: '90.0', rest: 'km', kind: 'total' }, 'what you added, never your place')
  eq(G.standingFor({ v: { ...LOIRE, sharedTarget: undefined }, status, board: ranked }).kind, 'rank', 'the same board as a race')
  eq([G.challengeEmoji(LOIRE, '🥾'), G.challengeEmoji({ ...LOIRE, sharedTarget: undefined }, '🥾')], ['🥾', '🏆'], 'no trophy')
})

check('together: how it stands, in words', () => {
  const at = (n) => G.sharedFigure(LOIRE, n)
  eq(V.sharedNote(LOIRE, at(10000), 'active', now), 'Reached together.')
  eq(V.sharedNote(LOIRE, at(8760), 'ended', now), 'It ended 1,240 km short.')
  eq(V.sharedNote(LOIRE, at(9999.99), 'ended', now), 'It ended just short.')
  // 9 October to 7 November is 30 days; nine of them are over as the 18th begins.
  ok(V.sharedNote(LOIRE, at(3500), 'active', now).startsWith('On pace'), V.sharedNote(LOIRE, at(3500), 'active', now))
  ok(V.sharedNote(LOIRE, at(1000), 'active', now).startsWith('Behind the pace'), V.sharedNote(LOIRE, at(1000), 'active', now))
  eq([V.sharedNote(LOIRE, null, 'active', now), V.sharedNote(LOIRE, at(0), 'upcoming', now)], ['', ''], 'not known, or not begun')
  eq([V.sharedSoFar(at(3412), 'active'), V.sharedSoFar(at(10240), 'active'), V.sharedSoFar(at(8760), 'ended'), V.sharedSoFar(null, 'active')], ['3,412 km so far', '10,240 km, reached together', '8,760 km in all', ''])
  eq(V.sharedMark(LOIRE, at(3412), 'active', now), 9 / 30, 'an even pace as today began')
  eq([V.sharedMark(LOIRE, at(10000), 'active', now), V.sharedMark(LOIRE, at(10), 'ended', now), V.sharedMark(LOIRE, null, 'active', now), V.sharedMark(LOIRE, at(0), 'active', new Date(2026, 9, 9, 12)), V.sharedMark({ ...LOIRE, endDate: undefined }, at(5), 'active', now)], [undefined, undefined, undefined, undefined, undefined], 'nowhere to be once there, once over, unread, on the first day, or with no end')
})

check('together: days done, in a sentence', () => {
  const DAYS = { ...LOIRE, template: { inputMethod: 'toggle' }, sharedTarget: 100 }
  const at = (n) => G.sharedFigure(DAYS, n)
  const on = (...day) => new Date(...day)
  eq([V.sharedSoFar(at(42), 'active'), V.sharedSoFar(at(100), 'active'), V.sharedSoFar(at(42), 'ended')], ['42 days done so far', '100 days done, reached together', '42 days done in all'])
  eq(V.sharedNote(DAYS, at(42), 'active', on(2026, 9, 18, 20)), 'On pace, 126 days done at this rate.')
  // The number alone where the word would double a day or read as time left.
  eq(V.sharedNote(DAYS, at(12), 'active', on(2026, 9, 18, 20)), 'Behind the pace, 4.2 a day gets you there.')
  eq([V.sharedNote(DAYS, at(42), 'active', on(2026, 10, 7, 12)), V.sharedNote(DAYS, at(99), 'active', on(2026, 10, 7, 12))], ['Behind the pace, 58 today gets you there.', 'On pace, 1 today gets you there.'], 'the last day')
  eq([V.sharedNote(DAYS, at(42), 'ended', now), V.sharedNote(DAYS, at(99), 'ended', now)], ['It ended 58 short.', 'It ended 1 short.'])
  // Any other total keeps its unit in all of them.
  eq(V.sharedNote(LOIRE, G.sharedFigure(LOIRE, 9000), 'active', on(2026, 10, 7, 12)), 'Behind the pace, 1,000 km today gets you there.')
})

check('together: how many people a target in days done takes', () => {
  const yesno = { ...G.emptyDraft(now), source: 'scratch', kind: 'yesno', win: 'together', name: 'Away from phone', start: '2026-10-18', end: '2026-11-16' }
  const note = (o = {}, opts = {}) => G.draftDoers({ ...yesno, ...o }, G.metricOf({ ...yesno, ...o }), { now, ...opts })
  eq(note({ target: '100' }), 'About 4 people doing it every day.', '100 over 30 days')
  eq([note({ target: '90' }), note({ target: '91' }), note({ target: '31' })], ['3 people doing it every day.', 'About 4 people doing it every day.', 'About 2 people doing it every day.'], 'rounded up, so they get there')
  eq([note({ target: '30' }), note({ target: '29' }), note({ target: '1' })], ['One person doing it every day.', 'One person could reach it alone.', 'One person could reach it alone.'], 'too small for a crowd')
  eq(note({ target: '1,000,000' }, { locale: 'en-GB' }), 'About 33,334 people doing it every day.', 'as the viewer types it')
  eq([note({ target: '100', end: '2026-10-27' }), note({ target: '100', end: '2026-10-18' })], ['10 people doing it every day.', '100 people doing it every day.'], 'it moves with the dates, one day too')
  eq(note({ target: '100', start: '2026-03-20', end: '2026-04-18' }, { now: new Date(2026, 2, 20, 12) }), 'About 4 people doing it every day.', 'the clocks changing is no day more or less')
  const none = { 'nothing typed': {}, 'nothing': { target: '0' }, 'below it': { target: '-5' }, 'half a day': { target: '2.5' }, 'no number': { target: 'lots' } }
  for (const [why, o] of Object.entries(none)) eq(note(o), '', why)
  for (const o of [{ end: '' }, { start: '' }, { end: '2026-10-17' }, { start: '2026-09-01', end: '2026-10-01' }, { end: '2026-1' }]) eq(note({ target: '100', ...o }), '', `dates that start nothing: ${JSON.stringify(o)}`)
  eq([note({ target: '100', win: 'most' }), note({ target: '100', kind: 'amount', unit: 'km' }), note({ target: '100', kind: 'notes' }), note({ target: '100', kind: 'time' })], ['', '', '', ''], 'only for days done, together')
  // The owner's edit says the same of what is typed there.
  const v = { ...LOIRE, template: { inputMethod: 'toggle' }, sharedTarget: 100 }
  eq([G.doersNote(v, { target: '100', start: '2026-10-20', end: '2026-11-18', now }), G.doersNote(LOIRE, { target: '100', start: '2026-10-20', end: '2026-11-18', now })], ['About 4 people doing it every day.', ''])
  const line = (kind) => G.winOptions(G.metricOf({ ...yesno, kind })).find((w) => w.id === 'together').description
  eq([line('yesno'), line('count'), line('notes')], ['Each person adds 1 for every day they do it.', 'What everyone logs adds up to one figure.', 'What everyone logs adds up to one figure.'])
  eq(G.metricTarget(G.metricOf(yesno)).unit, 'days done')
})

check('together: starting one', () => {
  const scratch = (o) => ({ ...G.emptyDraft(now), source: 'scratch', win: 'together', name: 'All of us', ...o })
  const rules = (o) => G.draftProblem(scratch(o), { now, step: 'rules' })
  eq(rules({ kind: 'amount', unit: 'km', scale: 1 })?.field, 'target', 'it asks for the figure')
  eq(rules({ kind: 'notes', target: '2.5' })?.message, 'The target is a whole number, 1 or more.')
  eq(rules({ kind: 'yesno', target: '0.5' })?.field, 'target', 'half a day')
  // Every kind that offers it writes one the page reads as one, whose goal is the race's own.
  const made = {
    km: [{ kind: 'amount', unit: 'km', scale: 1, target: '10000' }, 100000, 'Reach 10,000 km together'],
    days: [{ kind: 'yesno', target: '1000' }, 1000, 'Reach 1,000 days done together'],
    time: [{ kind: 'time', target: '100' }, 360000, 'Reach 100h together'],
    notes: [{ kind: 'notes', target: '500' }, 500, 'Reach 500 entries together'],
  }
  for (const [name, [draft, stored, words]] of Object.entries(made)) {
    const d = scratch(draft)
    ok(G.winOptions(G.metricOf(d)).some((w) => w.id === 'together'), `${name}: offered`)
    eq(G.draftProblem(d, { now }), null, name)
    const f = G.challengeFields(d, {})
    eq([f.sharedTarget, f.goal.targetValue, G.hasShared(f), G.whatWords(f)], [stored, undefined, true, words], name)
    eq(f.goal, G.challengeFields({ ...d, win: 'most' }, {}).goal, `${name}: an app that doesn’t know the field reads the most of it`)
  }
  eq(G.challengeFields(scratch({ ...made.km[0], win: 'most' }), {}).sharedTarget, undefined, 'a target left typed is no part of a race')
  eq(G.challengeFields(scratch({ ...made.km[0], win: 'reach' }), {}).sharedTarget, undefined)
  for (const t of st.trackers) {
    const m = G.metricOf({ source: 'tracker', trackerUri: t.uri }, [t])
    if (!m || !G.winOptions(m).some((w) => w.id === 'together')) continue
    const f = G.challengeFields({ ...G.emptyDraft(now), source: 'tracker', trackerUri: t.uri, win: 'together', target: '50', name: 'x' }, { trackers: [t] })
    ok(G.hasShared(f), `${t.value.name}: what is offered is what is read`)
  }
  ok(!G.winOptions(G.metricOf(scratch({ kind: 'rating' }))).some((w) => w.id === 'together'), 'ratings don’t add up')
})

check('together: the owner’s edit, and doing it again', () => {
  const c = { uri: 'at://did:plc:me/app.ethogram.challenge/l', value: { ...LOIRE, startDate: G.dayIso('2026-10-20') } }
  const m = E.editModel(c, { now, others: 0 })
  eq([m.target.shared, m.target.value, m.target.unit], [true, 10000, 'km'])
  const draft = { name: 'The Loire', about: '', start: '2026-10-20', end: '2026-11-07', target: '12,000' }
  const { fields, problem } = E.editFields(c, draft, m, { locale: 'en-GB' })
  eq([problem, fields], [null, { name: 'The Loire', sharedTarget: 120000 }], 'the one figure, the goal untouched')
  eq(E.editFields(c, { ...draft, target: '10000' }, m).fields, { name: 'The Loire' }, 'left as it is')
  eq(E.editFields(c, { ...draft, target: '0' }, m).problem?.field, 'target')
  const days = { ...c, value: { ...c.value, template: { inputMethod: 'toggle' }, sharedTarget: 1000 } }
  const dm = E.editModel(days, { now, others: 0 })
  eq([dm.target.value, dm.target.unit, E.editFields(days, { ...draft, target: '1200' }, dm).fields.sharedTarget], [1000, 'days done', 1200])
  eq(E.editFields(days, { ...draft, target: '1200.5' }, dm).problem?.field, 'target', 'half a day')
  eq(A.againFields(LOIRE, { name: 'Again', start: '2026-11-08', end: '2026-12-07', myDid: PREVIEW_DID }).sharedTarget, 100000, 'the same target next time')
})

check('from scratch', () => {
  const d = { ...G.emptyDraft(now), source: 'scratch', kind: 'amount', unit: 'km', scale: '1', win: 'most', name: 'Autumn kilometres', start: '2026-10-01', end: '2026-10-31' }
  const f = G.challengeFields(d)
  eq(f.template, { inputMethod: 'value', unit: 'km', scale: 1 })
  eq(f.goal, { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase' })
  eq(G.ruleLine(f), 'Most km in October')
  const y = G.challengeFields({ ...d, kind: 'yesno', unit: 'ignored', win: 'streak' })
  eq([y.template, y.goal, y.winBy], [{ inputMethod: 'toggle' }, { type: 'streak', cadence: { frequency: 'daily' } }, 'run'])
  eq(G.ruleLine(y), 'Longest streak in October')
})

/* ---- a measured challenge (D-24, D-25, P8.1) ---- */

// Each block pins the reader's system (and who they are), then lets it go.
function inUnits(system, fn) {
  U.setUnitsViewer({ system, did: PREVIEW_DID })
  try {
    return fn()
  } finally {
    U.setUnitsViewer({ system: null, did: null })
  }
}
const BASE_KM = { inputMethod: 'value', unit: 'm', scale: 3, dimension: 'distance' }
// Autumn kilometres, measured: the template in metres, Reach 100 km stored in base.
const measuredAutumn = { ...autumn, value: { ...autumn.value, template: BASE_KM } }
const measuredNov = { ...november, value: { ...november.value, template: BASE_KM, goal: { ...november.value.goal, targetValue: 100000000 } } }
const mRun = { ...run, uri: run.uri.replace(/[^/]+$/, 'mrun'), value: { ...run.value, unit: 'm', scale: 3, dimension: 'distance', unitOverride: 'mi' } }

check('measured: what it counts, and how it is won', () =>
  inUnits('metric', () => {
    const fromRun = G.metricOf({ source: 'tracker', trackerUri: mRun.uri }, [mRun])
    eq(fromRun, { substrate: 'number', inputMethod: 'value', unit: 'm', scale: 3, rating: null, dimension: 'distance' }, 'a measured tracker’s metric is the base, never its pin')
    const scratch = G.metricOf({ source: 'scratch', kind: 'amount', unit: 'km', scale: 1, dimension: 'distance' })
    eq(scratch, { substrate: 'number', inputMethod: 'value', unit: 'm', scale: 3, rating: null, dimension: 'distance' })
    eq(G.metricOf({ source: 'scratch', kind: 'count', unit: 'glasses', dimension: 'distance' }), { substrate: 'number', inputMethod: 'counter', unit: 'glasses', scale: 0, rating: null }, 'a count never measures')
    eq(G.metricOf({ source: 'scratch', kind: 'amount', unit: 'km', scale: 1, dimension: null }), { substrate: 'number', inputMethod: 'value', unit: 'km', scale: 1, rating: null }, 'Something else: no key')
    eq(G.winOptions(scratch).map((w) => w.title), ['Most km', 'Reach a target', TOGETHER, ...ON_DAYS])
    eq(G.metricTarget(scratch), { unit: 'km', step: 0.1, decimals: 2 })
    eq(G.metricTarget({ substrate: 'number', unit: 'km', scale: 1 }), { unit: 'km', step: 0.1, decimals: null }, 'free text: its own unit')
    eq(G.goalForWin('reach', scratch, 100), { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 100000000 }, '100 km in metres at scale 3')
    eq(G.scratchTemplate(scratch), BASE_KM, 'the template names the dimension, never a pin')
    const d = { ...G.emptyDraft(now), source: 'scratch', kind: 'amount', dimension: 'distance', win: 'reach', target: '100', name: 'Autumn kilometres', start: '2026-11-01', end: '2026-11-30' }
    const f = G.challengeFields(d)
    eq([f.template, f.goal.targetValue], [BASE_KM, 100000000])
    eq(G.ruleLine(f), 'Reach 100 km between 1 and 30 November')
    eq(G.emptyDraft(now).dimension, null, 'a new draft measures nothing')
  }),
)

check('measured: in miles on imperial, typed and read', () =>
  inUnits('imperial', () => {
    const scratch = G.metricOf({ source: 'scratch', kind: 'amount', dimension: 'distance' })
    eq(G.winOptions(scratch)[0].title, 'Most mi')
    eq(G.metricTarget(scratch), { unit: 'mi', step: 0.1, decimals: 2 })
    eq(G.goalForWin('reach', scratch, 100).targetValue, 160934400, '100 mi stored in metres')
    eq(G.whatWords(measuredNov.value), 'Reach 62.14 mi', 'the target in the reader’s unit, trimmed')
    eq(G.ruleLine(measuredAutumn.value), 'Most mi in October')
    eq(G.whatWords({ ...measuredAutumn.value, goal: { ...measuredAutumn.value.goal, direction: 'decrease' } }), 'Least mi')
    eq(G.boardNote(measuredAutumn.value), 'Totals in mi, from each person’s tracker for this challenge.')
    eq(G.challengeUnit(measuredAutumn.value), 'mi')
    eq(G.challengeUnit(autumn.value), 'km', 'a free-text unit is never converted')
    eq(G.fmtFor(measuredAutumn.value, 'reach')(14100), '8.76')
    eq(G.fmtFor(measuredAutumn.value, 'streak')(5), '5', 'days stay days')
    eq(G.joinSentence({ uri: november.uri, value: measuredNov.value }), 'Joining is public: your name and November mi show on the board. Leave any time; what you log stays yours.')
  }),
)

check('measured: your standing and the board in the reader’s unit', () => {
  const status = { type: 'reach', current: 14100, target: 100000, unit: 'm' }
  inUnits('metric', () => {
    eq(G.standingFor({ v: measuredNov.value, status, now }), { strong: '14.10', rest: 'of 100 km', kind: 'target' })
    eq(G.standingFor({ v: measuredAutumn.value, status: { ...status, target: null }, now }), { strong: '14.10', rest: 'km', kind: 'total' })
    eq(G.boardValue(measuredAutumn.value, status), '14.10')
    eq(G.togetherWords([{ current: 14100 }, { current: 200000 }], measuredAutumn.value), '214 km together')
    eq(G.gapWords(G.rankRows([{ id: 'a', current: 18500 }, { id: 'b', current: 14100, you: true }], measuredAutumn.value), measuredAutumn.value), '4.40 km to 1st')
    eq(G.gapWords(G.rankRows([{ id: 'a', current: 14100 }, { id: 'b', current: 14100, you: true }], measuredAutumn.value), measuredAutumn.value), 'Level with 1st', 'level is the record figures’')
  })
  inUnits('imperial', () => {
    eq(G.standingFor({ v: measuredNov.value, status, now }), { strong: '8.76', rest: 'of 62.14 mi', kind: 'target' })
    eq(G.togetherWords([{ current: 14100 }, { current: 200000 }], measuredAutumn.value), '133 mi together')
    eq(G.gapWords(G.rankRows([{ id: 'a', current: 18500 }, { id: 'b', current: 14100, you: true }], measuredAutumn.value), measuredAutumn.value), '2.73 mi to 1st')
    // °F is affine: a gap is the difference of what each reads, never a base gap converted.
    const temp = { substrate: 'number', goal: { type: 'reach', aggregation: 'mean' }, template: { inputMethod: 'value', unit: '°C', scale: 2, dimension: 'temperature' } }
    eq(G.gapWords(G.rankRows([{ id: 'a', current: 20 }, { id: 'b', current: 18, you: true }], temp), temp), '3.6 °F to 1st', 'a 2 °C gap reads 3.6 °F')
    // A limit of 0 counts days clean, never an amount.
    const clean = { ...measuredAutumn.value, goal: { type: 'limit', targetValue: 0 } }
    eq(G.standingFor({ v: clean, status: { type: 'limit', current: 12, target: 0, unit: 'days' }, now }), { strong: '12', rest: 'days', kind: 'total' })
    eq(G.boardValue(clean, { type: 'limit', current: 12, unit: 'days' }), '12')
  })
})

check('a count’s target is edited in whole numbers', () => {
  const notes = { uri: november.uri, value: { ...november.value, substrate: 'list', template: { inputMethod: 'note' }, goal: { type: 'reach', basis: 'count', targetValue: 30 } } }
  const m = E.editModel(notes, { now, others: 0 })
  const base = { name: 'Notes', start: '2026-11-01', end: '2026-11-30' }
  const whole = { field: 'target', message: 'The target is a whole number, 1 or more.' }
  eq(E.editFields(notes, { ...base, target: '0.5' }, m).problem, whole)
  eq(E.editFields(notes, { ...base, target: '12.5' }, m).problem, whole)
  eq(E.editFields(notes, { ...base, target: '12' }, m).fields.goal.targetValue, 12)
  eq(E.editFields(notes, { ...base, target: '30' }, m).fields.goal, undefined, 'left as it is')
  const glasses = { uri: november.uri, value: { ...november.value, template: { inputMethod: 'counter', unit: 'glasses', scale: 0 }, goal: { ...november.value.goal, targetValue: 30 } } }
  const g = E.editModel(glasses, { now, others: 0 })
  for (const target of ['0.4', '0.5', '12.5']) eq(E.editFields(glasses, { ...base, target }, g).problem, whole, `${target} glasses`)
  eq([E.editFields(glasses, { ...base, target: '12' }, g).fields.goal.targetValue, E.editFields(glasses, { ...base, target: '30' }, g).fields.goal], [12, undefined], 'whole glasses')
  eq(E.editFields(glasses, { ...base, target: '12,5' }, g).problem, whole, 'a decimal comma')
  const m5 = E.editModel(november, { now, others: 0 })
  eq(E.editFields(november, { ...base, target: '62,5' }, m5).fields?.goal, E.editFields(november, { ...base, target: '62.5' }, m5).fields.goal, '62,5 is 62.5')
  const edit = (c, target, locale) => E.editFields(c, { ...base, target }, E.editModel(c, { now, others: 0 }), { locale }).fields?.goal?.targetValue
  eq([edit(november, '1,500', 'en-US'), edit(november, '1,500', 'de-DE'), edit(november, '1.500', 'de-DE')], [15000, 15, 15000], 'edited: 1,500 km in English, 1.5 in German')
  eq([edit(glasses, '1,500', 'en-US'), edit(notes, '1,500', 'en-GB')], [1500, 1500], 'a whole target too')
  const small = E.editFields(november, { ...base, target: '0.04' }, E.editModel(november, { now, others: 0 }))
  eq(small.problem, { field: 'target', message: 'Give it a target above 0.' }, '0.04 km at one place')
})

check('measured: joining matches on what it measures', () =>
  inUnits('metric', () => {
    const c = { uri: november.uri, value: measuredNov.value }
    eq(G.qualifyWords(c, mRun), 'What you log in Run from 1 November counts, so you log once. It’s public and measures distance, so it qualifies.')
    eq(G.joinModel(c, [mRun, run]).options.map((o) => o.value), [mRun.uri], 'a measured tracker with its own pin fits; a free-text km one doesn’t')
    eq(G.joinModel(november, [mRun, run]).options.map((o) => o.value), [run.uri], 'and a free-text challenge takes only free text')
  }),
)

check('measured: the owner’s edit, in the reader’s unit', () => {
  const m = E.editModel(measuredNov, { now, others: 0 })
  inUnits('imperial', () => {
    const t = E.editModel(measuredNov, { now, others: 0 }).target
    eq([t.kind, t.value, t.unit, t.step], ['amount', 62.14, 'mi', 0.1])
    const mi = E.editModel(measuredNov, { now, others: 0 })
    const base = { name: measuredNov.value.name, start: '2026-11-01', end: '2026-11-30' }
    eq(E.editFields(measuredNov, { ...base, target: String(t.value) }, mi).fields.goal, undefined, 'an untouched 62.14 mi writes nothing (it would store 100004 m)')
    eq(E.editFields(measuredNov, { ...base, target: '50' }, mi).fields.goal.targetValue, 80467200, '50 mi stored in metres')
    eq(E.targetToStored(measuredNov.value, 50), 80467200)
  })
  inUnits('metric', () => {
    eq(E.editModel(measuredNov, { now, others: 0 }).target.value, 100)
    eq(m.target.kind, 'amount')
  })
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
  const grp = (skey, name) => ({ uri: `at:space/did:plc:me/app.ethogram.group/${skey}`, skey, name })
  eq(G.groupChoices([grp(tid(t), 'Morning run crew')]), [{ value: grp(tid(t)).uri, label: 'Morning run crew' }])
  eq(G.groupChoices([grp(tid(t), '')])[0].label, 'A circle', 'no name yet')
  const two = G.groupChoices([grp(tid(t), ''), grp(tid(t + 9 * 86400000), '')])
  eq(two.map((c) => c.label), ['A circle, made 3 October', 'A circle, made 12 October'])
  const same = G.groupChoices([grp(tid(t), 'Crew'), grp(tid(t + 60000), 'Crew'), grp('notatid', 'Crew')])
  eq(same.map((c) => c.label), ['Crew, made 3 October (1)', 'Crew, made 3 October (2)', 'Crew'])
})

/* ---- notes on a challenge ---- */

const N = await import('../src/utils/groupsNotes.js')

check('notes: each once, oldest first, yours marked', () => {
  const me = 'did:plc:me'
  const read = [
    { uri: 'at://did:plc:mira/app.ethogram.comment/3b', did: 'did:plc:mira', text: 'Out in the rain', createdAt: '2026-10-17T08:00:00Z' },
    { uri: `at://${me}/app.ethogram.comment/3a`, did: me, text: 'Week one done', createdAt: '2026-10-12T19:00:00Z' },
    { uri: 'at://did:plc:jonas/app.ethogram.comment/3c', did: 'did:plc:jonas', text: '   ', createdAt: '2026-10-18T08:00:00Z' },
  ]
  const kept = [
    { uri: `at://${me}/app.ethogram.comment/3a`, did: me, text: 'Week one done', createdAt: '2026-10-12T19:00:00Z' },
    { uri: `at://${me}/app.ethogram.comment/3d`, did: me, text: 'Just now', createdAt: '2026-10-18T20:20:00Z' },
  ]
  const notes = N.mergeNotes(read, kept, me)
  eq(notes.map((n) => n.text), ['Week one done', 'Out in the rain', 'Just now'])
  eq(notes.map((n) => n.mine), [true, false, true])
  // A space read and the post's answer name the same record the same way.
  const sp = 'at:space/did:plc:me/app.ethogram.group/3grp'
  const inSpace = N.mergeNotes(
    [{ uri: `${sp}/did:plc:rowan/app.ethogram.comment/3x`, did: 'did:plc:rowan', text: 'Go crew', createdAt: '2026-10-18T07:00:00Z' }],
    [{ uri: `${sp}/did:plc:rowan/app.ethogram.comment/3x`, did: 'did:plc:rowan', text: 'Go crew', createdAt: '2026-10-18T07:00:00Z' }],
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
  const copy = { uri: 'at://me/app.ethogram.number/c', value: { name: '100 km in November', source: { uri: november.uri } } }
  eq(E.leaveModel({ challenge: november, participation: clone, tracker: copy, entries: new Array(12).fill({}) }), { copy: true, entries: 12, label: 'Also delete my copy (12 entries)', also: 0, note: '' })
  eq(E.leaveModel({ challenge: november, participation: clone, tracker: copy, entries: [{}] }).label, 'Also delete my copy (1 entry)')
  eq(E.leaveModel({ challenge: november, participation: clone, tracker: copy, entries: [] }).label, 'Also delete my copy (nothing logged yet)')
  eq(E.leaveModel({ challenge: autumn, participation: { value: { joinedVia: 'bind' } }, tracker: run, entries: [] }).copy, false, 'your own tracker is never offered')
  eq(E.leaveModel({ challenge: november, participation: clone, tracker: { value: { source: { uri: 'at://else' } } } }).copy, false, 'a copy of something else stays')
  // The copy is public and set up like it, so another challenge may count with it too (D-3).
  const other = { value: { challenge: 'at://ana/app.ethogram.challenge/dec', tracker: copy.uri } }
  const mineToo = [{ value: { ...clone.value, tracker: copy.uri } }, other, { value: { challenge: 'at://x/c/y', tracker: 'at://me/app.ethogram.number/else' } }]
  const named = E.leaveModel({ challenge: november, participation: clone, tracker: copy, participations: mineToo, nameOf: (u) => (u === other.value.challenge ? 'December climb' : '') })
  eq([named.label, named.also, named.note], ['Also delete my copy (nothing logged yet)', 1, 'It also counts for December climb.'], 'a copy that counts elsewhere says where')
  eq(E.leaveModel({ challenge: november, participation: clone, tracker: copy, participations: mineToo }).note, 'It also counts for another challenge.', 'unnamed: another challenge')
  const two = [...mineToo, { value: { challenge: 'at://b/c/z', tracker: copy.uri } }]
  eq(E.leaveModel({ challenge: november, participation: clone, tracker: copy, participations: two }).note, 'It also counts for 2 other challenges.')
  eq(E.leaveModel({ challenge: november, participation: clone, tracker: copy, participations: [{ value: { ...clone.value, tracker: copy.uri } }] }).note, '', 'only this one: no note')
})

check('a form bound to a column or a total reads that column, never rows (P8.3’s Easy rides)', () => {
  const ride = { fields: [{ key: 'hr', label: 'Heart rate', type: 'number', unit: 'bpm', scale: 0 }, { key: 'kcal', label: 'Calories', type: 'number', unit: 'kcal', scale: 1 }], rollups: [{ key: 'load', label: 'Load', expr: 'hr * 2' }] }
  const hr = { substrate: 'dataset', template: ride, goal: { type: 'reach', basis: 'field', key: 'hr', aggregation: 'mean', direction: 'decrease', targetValue: 140 }, startDate: '2026-10-01', endDate: '2026-10-31' }
  eq(G.whatWords(hr), 'Get down to 140 bpm')
  eq(G.ruleLine(hr), 'Get down to 140 bpm between 1 and 31 October')
  eq(G.challengeUnit(hr), 'bpm')
  eq(G.whatWords({ ...hr, goal: { ...hr.goal, targetValue: undefined } }), 'Lowest average', 'a mean with no target')
  eq(G.whatWords({ ...hr, goal: { type: 'reach', basis: 'field', key: 'kcal', aggregation: 'sum', targetValue: 50005 } }), 'Reach 5,000.5 kcal', 'the column’s scale')
  eq(G.whatWords({ ...hr, goal: { type: 'reach', basis: 'rollup', key: 'load', aggregation: 'sum', targetValue: 900 } }), 'Reach 900', 'a total at scale 0, no unit')
  eq(G.whatWords({ ...hr, goal: { type: 'reach', basis: 'count', targetValue: 12 } }), 'Reach 12 rows', 'a count still reads rows')
  eq(G.whatWords({ ...hr, goal: { type: 'reach', basis: 'field', key: 'gone', aggregation: 'sum' } }), 'Most in total', 'a column that is gone reads no unit, not rows')
})

/* ---- workouts (D-28, P8.5) ---- */

// A workout is a form with entryMode workout and a sport. Started from one, a
// challenge's template carries both (never its columns' visibility, a pin or
// its metrics), so joining by a copy makes a workout of the same sport and a
// swim's distance reads in metres or yards; joining with one of yours is a
// form's rule (a measured distance matches a measured distance).
const workoutOf = (rkey, sport, extra = {}) => ({
  substrate: 'dataset',
  uri: `at://${PREVIEW_DID}/app.ethogram.dataset/${rkey}`,
  rkey,
  value: { $type: 'app.ethogram.dataset', name: W.getSport(sport)?.name || 'Workout', icon: '🏃', inputMethod: 'form', entryMode: 'workout', sport, fields: W.workoutColumns(sport), metrics: W.defaultMetrics(sport), visibility: 'public', ...extra },
})
const mineRunning = workoutOf('wrun', 'run', { fields: W.workoutColumns('run').map((f) => (f.key === 'hr' ? { ...f, visibility: 'private' } : f.key === 'distance' ? { ...f, unitOverride: 'mi' } : f)) })

check('a workout: started from one, its template names the mode and the sport', () => {
  const draft = { ...G.emptyDraft(now), source: 'tracker', trackerUri: mineRunning.uri, win: 'most', name: 'Autumn runs' }
  const f = G.challengeFields(draft, { trackers: [mineRunning] })
  eq(f.substrate, 'dataset')
  eq(Object.keys(f.template), ['inputMethod', 'entryMode', 'sport', 'fields'], 'input, mode, sport, columns')
  eq([f.template.entryMode, f.template.sport], ['workout', 'run'])
  eq(f.template.fields, W.workoutColumns('run'), 'its columns without the owner’s pin or a private column')
  ok(!('metrics' in f.template) && f.icon === '🏃', 'no metrics; its icon on the challenge')
  const form = { substrate: 'dataset', uri: `at://${PREVIEW_DID}/app.ethogram.dataset/lift`, rkey: 'lift', value: { name: 'Lifts', inputMethod: 'form', fields: [{ key: 'reps', label: 'Reps', type: 'number' }], visibility: 'public' } }
  const ff = G.challengeFields({ ...draft, trackerUri: form.uri }, { trackers: [form] })
  eq(Object.keys(ff.template), ['inputMethod', 'fields'], 'a plain form’s template as it was')
})

check('a workout: a swim’s distance reads in metres or yards, a run’s in km or mi', () => {
  const swim = workoutOf('wswim', 'swim')
  const goal = { type: 'reach', basis: 'field', key: 'distance', aggregation: 'sum', targetValue: 5000000 }
  const of = (t) => ({ substrate: 'dataset', template: G.challengeFields({ ...G.emptyDraft(now), source: 'tracker', trackerUri: t.uri, win: 'reach' }, { trackers: [t] }).template, goal, startDate: '2026-10-01', endDate: '2026-10-31' })
  try {
    U.setUnitsViewer({ system: 'metric' })
    eq(G.whatWords(of(swim)), 'Reach 5,000 m')
    eq(G.ruleLine(of(swim)), 'Reach 5,000 m between 1 and 31 October')
    eq(G.whatWords(of(mineRunning)), 'Reach 5 km')
    U.setUnitsViewer({ system: 'imperial' })
    eq(G.whatWords(of(swim)), 'Reach 5,468 yd')
    eq(G.challengeUnit(of(swim)), 'yd')
    eq(G.whatWords(of(mineRunning)), 'Reach 3.11 mi', 'the template carries no pin: each reader’s own system')
  } finally {
    U.setUnitsViewer({ system: null, did: null })
  }
})

check('a workout: a count reads in the sport’s nouns, never rows', () => {
  const tplOf = (t) => G.challengeFields({ ...G.emptyDraft(now), source: 'tracker', trackerUri: t.uri, win: 'most' }, { trackers: [t] }).template
  const count = (t, goal) => ({ substrate: 'dataset', template: tplOf(t), goal, startDate: '2026-10-01', endDate: '2026-10-31' })
  const most = { type: 'reach', basis: 'count', aggregation: 'sum' }
  const reach12 = { ...most, targetValue: 12 }
  eq(G.whatWords(count(mineRunning, most)), 'Most runs')
  eq(G.whatWords(count(mineRunning, reach12)), 'Reach 12 runs')
  eq(G.whatWords(count(workoutOf('wswim', 'swim'), reach12)), 'Reach 12 swims')
  eq(G.standingFor({ v: count(mineRunning, reach12), status: { type: 'reach', current: 3, target: 12 } }), { strong: '3', rest: 'of 12 runs', kind: 'target' })
  eq(G.togetherWords([{ current: 3 }, { current: 4 }], count(mineRunning, most)), '7 runs together')
  eq(G.winOptions({ substrate: 'dataset', inputMethod: 'form', entryMode: 'workout', sport: 'ride' })[0].title, 'Most rides')
  eq(G.winOptions({ substrate: 'dataset', inputMethod: 'form', entryMode: 'workout' })[0].title, 'Most workouts', 'no sport: the fallback’s nouns')
  const lifts = { substrate: 'dataset', uri: `at://${PREVIEW_DID}/app.ethogram.dataset/lift`, rkey: 'lift', value: { name: 'Lifts', inputMethod: 'form', fields: [{ key: 'reps', label: 'Reps', type: 'number' }], visibility: 'public' } }
  eq(G.whatWords(count(lifts, most)), 'Most rows', 'a plain form keeps its rows')
  eq(G.whatWords(count(lifts, reach12)), 'Reach 12 rows')
  eq(G.winOptions({ substrate: 'dataset', inputMethod: 'form' })[0].title, 'Most rows')
  eq(G.togetherWords([{ current: 3 }, { current: 4 }], count(lifts, most)), '7 rows together')
  eq([E.targetField(count(mineRunning, reach12)).kind, E.targetField(count(mineRunning, reach12)).unit], ['count', 'runs'], 'the owner’s edit types runs')
  eq(E.targetField(count(lifts, reach12)).unit, 'rows', 'a plain form’s rows')
})

check('a workout: starting one from it offers the sport’s nouns, the record as it was', () => {
  const base = { substrate: 'dataset', inputMethod: 'form', unit: '', scale: 0, rating: null }
  const m = G.metricOf({ source: 'tracker', trackerUri: mineRunning.uri }, [mineRunning])
  const km = W.workoutColumns('run').find((f) => f.key === 'distance')
  eq(m, { ...base, unit: 'm', scale: 3, dimension: 'distance', entryMode: 'workout', sport: 'run', column: km }, 'its mode and sport ride the metric, its distance first (D-57)')
  eq(G.winOptions(m).map((w) => w.title), ['Most km', 'Reach a target', TOGETHER, ...ON_DAYS])
  eq(G.countChoices(mineRunning).slice(0, 3).map((x) => x.label), ['Distance', 'Runs', 'Moving time'])
  const runs = G.metricOf({ source: 'tracker', trackerUri: mineRunning.uri, count: '' }, [mineRunning])
  eq(runs, { ...base, entryMode: 'workout', sport: 'run' }, 'its runs, when they are picked')
  eq(G.winOptions(runs).map((w) => w.title), ['Most runs', 'Reach a target', TOGETHER, ...ON_DAYS])
  const swim = workoutOf('wswim', 'swim')
  eq(G.winOptions(G.metricOf({ source: 'tracker', trackerUri: swim.uri, count: '' }, [swim]))[0].title, 'Most swims')
  eq(G.winOptions(G.metricOf({ source: 'tracker', trackerUri: swim.uri }, [swim]))[0].title, 'Most m', 'a swim’s distance in metres')
  const noSport = workoutOf('wnone', undefined)
  eq(G.metricOf({ source: 'tracker', trackerUri: noSport.uri, count: '' }, [noSport]), { ...base, entryMode: 'workout' }, 'no sport: no key')
  const lifts = { substrate: 'dataset', uri: `at://${PREVIEW_DID}/app.ethogram.dataset/lift`, rkey: 'lift', value: { name: 'Lifts', inputMethod: 'form', fields: [{ key: 'reps', label: 'Reps', type: 'number' }], visibility: 'public' } }
  const lm = G.metricOf({ source: 'tracker', trackerUri: lifts.uri }, [lifts])
  eq(lm, base, 'a plain form’s metric as it was')
  eq(Object.keys(lm), ['substrate', 'inputMethod', 'unit', 'scale', 'rating'])
  eq(G.winOptions(lm).map((w) => w.title), ['Most rows', 'Reach a target', TOGETHER, ...ON_DAYS])
  const generic = { ...lifts, value: { ...lifts.value, entryMode: 'generic' } }
  eq(G.metricOf({ source: 'tracker', trackerUri: generic.uri }, [generic]), base, 'a form saying generic: no key')
  // The words change; the challenge it writes doesn't (challengeFields reads
  // the substrate and goalForWin, which neither key moves).
  const bare = { ...runs }
  delete bare.entryMode
  delete bare.sport
  for (const [win, target, goal, winBy] of [
    ['most', '', { type: 'reach', basis: 'count' }],
    ['reach', '12', { type: 'reach', basis: 'count', targetValue: 12 }],
    ['streak', '', { type: 'streak', cadence: { frequency: 'daily' } }, 'run'],
    ['periods', '', { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } }, 'periods'],
  ]) {
    if (!winBy) eq(G.goalForWin(win, runs, target), G.goalForWin(win, bare, target), `${win}: the same goal`)
    const draft = { ...G.emptyDraft(now), source: 'tracker', trackerUri: mineRunning.uri, count: '', win, target, name: 'Autumn runs', invitees: [{ did: 'did:plc:mira' }] }
    const f = G.challengeFields(draft, { trackers: [mineRunning], myDid: PREVIEW_DID })
    eq(Object.keys(f).sort(), ['name', 'substrate', 'startDate', 'endDate', 'goal', 'template', 'icon', 'allowlist', ...(winBy ? ['winBy'] : [])].sort(), `${win}: its keys`)
    eq([f.goal, f.winBy], [goal, winBy], `${win}: its goal`)
    eq(f.template, { inputMethod: 'form', entryMode: 'workout', sport: 'run', fields: W.workoutColumns('run') }, `${win}: its template`)
    eq([f.name, f.substrate, f.icon, f.allowlist], ['Autumn runs', 'dataset', '🏃', [PREVIEW_DID, 'did:plc:mira']])
  }
  const nov = { ...G.emptyDraft(now), source: 'tracker', trackerUri: mineRunning.uri, win: 'most', name: 'Autumn runs', start: '2026-11-01', end: '2026-11-30' }
  eq(G.draftRule({ ...nov, count: '' }, { trackers: [mineRunning] }), 'Most runs in November', 'the summary agrees with the rules step')
  eq(G.draftRule(nov, { trackers: [mineRunning] }), 'Most km in November')
  eq(G.draftRule({ ...nov, count: 'moving' }, { trackers: [mineRunning] }), 'Most time in November')
  eq(G.draftRule({ ...nov, count: 'elevation' }, { trackers: [mineRunning] }), 'Most elevation gain in November')
  eq(G.challengeFields({ ...nov, win: 'reach', target: '100' }, { trackers: [mineRunning] }).goal, { type: 'reach', basis: 'field', key: 'distance', aggregation: 'sum', direction: 'increase', targetValue: 100000000 })
  eq(G.challengeFields({ ...nov, count: 'moving', win: 'reach', target: '5' }, { trackers: [mineRunning] }).goal.targetValue, 18000, 'hours, kept in seconds')
  // A column kept in a private space is never what it is raced on (P8.3).
  const shy = { ...mineRunning, value: { ...mineRunning.value, fields: mineRunning.value.fields.map((f) => (f.key === 'distance' ? { ...f, visibility: 'private' } : f)) } }
  ok(!G.countChoices(shy).some((x) => x.value === 'distance'))
})

check('a kind with its own setup: what it still needs, and what it makes (D-57)', () =>
  inUnits('metric', () => {
    const made = (kind, edit = (x) => x) => {
      const make = edit(M.makeFor(kind))
      return { ...G.emptyDraft(now), source: 'scratch', kind, make, built: M.builtFrom(make, { now, system: 'metric' }), name: 'Autumn', start: '2026-11-01', end: '2026-11-30' }
    }
    const stop = (d) => G.draftProblem(d, { now, step: 'what', makeProblem: M.makeProblem(d.make) })
    eq([M.makeFor('amount'), M.makeFor('nothing'), M.builtFrom(null), M.makeProblem(null)], [null, null, null, ''], 'a simple kind has none')
    for (const k of G.SCRATCH_KINDS.filter((x) => x.own)) {
      const d = made(k.id)
      const p = stop(d)
      eq(!!p, !d.built, `${k.id}: it makes something exactly when nothing is missing`)
      if (p) ok(p.field === 'make' && /^[A-Z].*\.$/.test(p.message), `${k.id}: ${p.message}`)
    }
    eq(stop(made('workout')).message, 'Pick a sport.')
    eq(stop(made('project')).message, 'Add a step.')
    eq(stop(made('auto')).field, 'make')
    const pick = (sport) => (d) => M.editedMake(d, F.pickSport(d, sport))
    const runs = made('workout', pick('run'))
    eq(G.winOptions(G.metricOf(runs)).map((w) => w.title), ['Most km', 'Reach a target', TOGETHER, ...ON_DAYS])
    const tpl = G.challengeFields({ ...runs, win: 'most' }).template
    eq([tpl.entryMode, tpl.sport], ['workout', 'run'])
    ok(!tpl.fields.some((f) => /^hr/.test(f.key)), 'heart rate is never on for everyone by itself (D-35)')
    const withHeart = made('workout', (d) => { const r = pick('run')(d); return M.editedMake(r, F.setWorkoutColumn(r, 'hr', true, { create: true })) })
    ok(G.challengeFields({ ...withHeart, win: 'most' }).template.fields.some((f) => f.key === 'hr'), 'ticked, it is')
    // How a column is read is each person's own (D-25, D-54): a pin and a
    // precision, from a template or another way in, stay out of the challenge.
    const lifts = made('form', (d) => {
      const row = (d.config?.fields || [])[0]
      const named = { ...d, config: { ...d.config, fields: [{ ...row, label: 'Distance', type: 'number' }] } }
      return F.setColumnPlaces(F.setColumnMeasure(named, row.id, 'distance', 'mi', { system: 'metric' }), row.id, 0, { system: 'metric' })
    })
    const column = lifts.built.value.fields[0]
    eq([column.unitOverride, column.precision], ['mi', { unit: 'mi', places: 0 }], 'a tracker of your own would keep both')
    const shared = G.challengeFields({ ...lifts, win: 'most' }).template.fields[0]
    eq([shared.dimension, shared.unitOverride, shared.precision], ['distance', undefined, undefined])
    const steps = made('project', (d) => ({ ...d, config: { ...d.config, milestones: [{ id: 'a', title: 'Plan it' }, { id: 'b', title: 'Do it' }] } }))
    eq(G.winOptions(G.metricOf(steps)), [])
    eq(G.challengeFields(steps).template.milestones.map((m) => m.title), ['Plan it', 'Do it'])
    const films = made('films')
    eq(G.challengeFields({ ...films, win: 'most' }).template, { inputMethod: 'value', unit: 'films', scale: 0, connection: libraryConnection('films') })
    eq(G.draftRule({ ...films, win: 'most' }), 'Most films in November')
    const rating = made('rating')
    eq(G.winOptions(G.metricOf(rating)).map((w) => w.id), ['average', 'streak', 'periods'])
    for (const d of [runs, steps, films, rating]) {
      const f = G.challengeFields({ ...d, win: d.kind === 'rating' ? 'average' : 'most' })
      const clone = { uri: 'at://me/x/1', substrate: f.substrate, value: { ...f.template, name: 'Mine', visibility: 'public' } }
      eq(compatibleTrackers({ uri: 'at://you/app.ethogram.challenge/1', value: f }, [clone]), [clone], `${d.kind}: what joining it makes can count for it`)
    }
  }),
)

check('a workout: a goal on its moving time reads and is typed as a time, never seconds', () => {
  const tplOf = (t) => G.challengeFields({ ...G.emptyDraft(now), source: 'tracker', trackerUri: t.uri, win: 'most' }, { trackers: [t] }).template
  const on = (t, goal) => ({ substrate: 'dataset', template: tplOf(t), goal: { basis: 'field', key: 'moving', ...goal }, startDate: '2026-10-01', endDate: '2026-10-31' })
  const reach = on(mineRunning, { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 18000 })
  eq(G.whatWords(reach), 'Reach 5h')
  eq(G.ruleLine(reach), 'Reach 5h between 1 and 31 October')
  eq(G.whatWords(on(mineRunning, { type: 'limit', targetValue: 3600, cadence: { frequency: 'daily' } })), 'Under 1h a day')
  eq(G.whatWords(on(mineRunning, { type: 'reach', aggregation: 'sum', direction: 'increase' })), 'Most time', 'a race to the most moving time')
  eq(G.challengeUnit(reach), '', 'no unit: its figures are durations')
  eq(G.fmtFor(reach, 'reach')(3130), '52m')
  eq(G.standingFor({ v: reach, status: { type: 'reach', current: 14355, target: 18000 } }), { strong: '3h 59m', rest: 'of 5h', kind: 'target' })
  eq(G.togetherWords([{ current: 3600 }, { current: 5400 }], on(mineRunning, { type: 'reach', aggregation: 'sum', direction: 'increase' })), '2h 30m together')
  eq(G.boardNote(reach), 'Totals in hours and minutes, from each person’s tracker for this challenge.')
  eq(E.targetField(reach), { kind: 'hours', value: 5, unit: 'hours', step: 0.5 }, 'the owner’s edit types hours')
  eq(E.targetToStored(reach, 2.5), 9000, 'and stores whole seconds')
  // The distance, a count, and a plain form's duration column read as before.
  const dist = { ...reach, goal: { type: 'reach', basis: 'field', key: 'distance', aggregation: 'sum', targetValue: 100000000 } }
  try {
    U.setUnitsViewer({ system: 'metric' })
    eq(G.whatWords(dist), 'Reach 100 km')
    eq(E.targetField(dist).unit, 'km')
  } finally {
    U.setUnitsViewer({ system: null, did: null })
  }
  const timed = { substrate: 'dataset', uri: `at://${PREVIEW_DID}/app.ethogram.dataset/timed`, rkey: 'timed', value: { name: 'Sessions', inputMethod: 'form', fields: [{ key: 'moving', label: 'Moving time', type: 'duration', unit: 's', scale: 0 }], visibility: 'public' } }
  const plain = on(timed, { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 18000 })
  eq(G.whatWords(plain), 'Reach 18,000 s', 'a plain form’s duration column keeps its seconds')
  eq(G.challengeUnit(plain), 's')
})

check('a workout: joining with yours takes a workout of its sport, the copy one tap away', () => {
  const f = G.challengeFields({ ...G.emptyDraft(now), source: 'tracker', trackerUri: mineRunning.uri, win: 'reach', target: '100', name: 'Autumn runs' }, { trackers: [mineRunning] })
  const challenge = { uri: 'at://did:plc:mira/app.ethogram.challenge/wk', value: { ...f, goal: { type: 'reach', basis: 'field', key: 'distance', aggregation: 'sum', targetValue: 100000000 }, visibility: 'public' } }
  const ride = workoutOf('wride', 'ride')
  const freeKm = { substrate: 'dataset', uri: `at://${PREVIEW_DID}/app.ethogram.dataset/log`, rkey: 'log', value: { name: 'Log', inputMethod: 'form', fields: [{ key: 'distance', label: 'Distance', type: 'number', unit: 'km', scale: 1 }], visibility: 'public' } }
  const m = G.joinModel(challenge, [mineRunning, ride, freeKm], { spaceOf: (t) => t.space || null })
  eq(m.options.map((o) => o.tracker.rkey), ['wrun'], 'a run of yours counts; a ride, or a form with a free-text distance, doesn’t')
  eq(m.options[0].title, 'Your Running tracker')
  eq(m.defaultValue, mineRunning.uri)
  eq(m.copy.title, 'A new tracker for this')
})

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
