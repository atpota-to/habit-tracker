#!/usr/bin/env node
/**
 * check-insights — Trends and Insights (D-51, P26; spec §6 "Trends and
 * Insights"): the pure models behind a tracker's trend, the Insights view
 * and a challenge's lines.
 *
 *   src/utils/trend.js            what a trend counts, a day's totals, the
 *                                 ranges, the chart's points and reference
 *                                 line, the days of the week, the shaded month
 *   src/utils/insights.js         the period and the one before it, the
 *                                 scopes, the three figures, what changed,
 *                                 the week grid
 *   src/utils/challengeLines.js   what a challenge's lines add up, a
 *                                 member's days, the index's rows, the
 *                                 chart, each row against the pace, a
 *                                 group's week together
 *
 * Every expected value is worked out by hand from the made-up entries here.
 *
 *   node scripts/check-insights.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'Europe/London'

import * as T from '../src/utils/trend.js'
import * as I from '../src/utils/insights.js'
import * as L from '../src/utils/challengeLines.js'
import { paceLine } from '../src/utils/challengeView.js'
import { boardRows, targetNumber } from '../src/utils/groups.js'
import { setUnitsViewer } from '../src/utils/units.js'
import { INSIGHTS_PATH, insightsPath } from '../src/app/nav.js'

let failures = 0
let checks = 0
function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}
function eq(a, b, what) {
  const same = JSON.stringify(a) === JSON.stringify(b)
  ok(same, `${what}: got ${JSON.stringify(a)}, want ${JSON.stringify(b)}`)
}
function group(name, fn) {
  const before = failures
  try {
    fn()
  } catch (e) {
    failures++
    console.error(`  ✗ ${name} threw: ${e.stack || e}`)
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}
const near = (a, b, eps = 1e-6) => a != null && b != null && Math.abs(a - b) <= eps

setUnitsViewer({ system: 'metric', did: 'did:plc:me' })

// Sunday 18 October 2026, the evening, in London.
const NOW = new Date(2026, 9, 18, 20, 20)
const ME = 'did:plc:me'
const NS = 'app.ethogram'
const day = (m, d) => `2026-${String(m).padStart(2, '0')}-${String(d).padStart(2, '0')}`
const md = (m, d) => new Date(2026, m - 1, d).toLocaleDateString(undefined, { day: 'numeric', month: 'short' })

let seq = 0
const entry = (date, value, extra = {}) => ({ uri: `at://${ME}/${NS}.entry/e${++seq}`, value: { date, ...(value == null ? {} : { value }), createdAt: `${date}T09:00:00.000Z`, ...extra } })
const number = (name, value, rkey = name.toLowerCase()) => ({ uri: `at://${ME}/${NS}.number/${rkey}`, substrate: 'number', value: { name, createdAt: '2026-08-01T08:00:00.000Z', ...value } })

// Run: kilometres at one decimal place, a goal that adds up.
const RUN = number('Run', { inputMethod: 'value', unit: 'km', scale: 1, goal: { type: 'reach', aggregation: 'sum', scope: 'current', period: 'week', targetValue: 200 } })
// Mood: a rating from 1 to 5.
const MOOD = number('Mood', { inputMethod: 'rating', rating: { min: 1, max: 5 }, visibility: 'unlisted' })
// Stretch: a yes or no.
const STRETCH = number('Stretch', { inputMethod: 'toggle' })
const WEIGHT = number('Weight', { inputMethod: 'value', unit: 'kg', scale: 1 })
const READING = { uri: `at://${ME}/${NS}.time/reading`, substrate: 'time', value: { name: 'Reading' } }
const NOTES = { uri: `at://${ME}/${NS}.list/notes`, substrate: 'list', value: { name: 'Garden log', inputMethod: 'note' } }
const PROJECT = { uri: `at://${ME}/${NS}.project/p`, substrate: 'project', value: { name: 'Shed' } }
const SECRET = { ...number('Pulse', { inputMethod: 'value', unit: 'bpm', scale: 0 }, 'pulse'), uri: `at:space/${ME}/${NS}.personal/self/${ME}/${NS}.number/pulse` }

// Run: 5.0 km on every even day of September and October so far.
const runEntries = []
for (let d = 2; d <= 30; d += 2) runEntries.push(entry(day(9, d), 50))
for (let d = 2; d <= 18; d += 2) runEntries.push(entry(day(10, d), 50))
// Mood: 4 on a run day, 2 on the others, every day of October so far.
const moodEntries = []
for (let d = 1; d <= 18; d++) moodEntries.push(entry(day(10, d), d % 2 === 0 ? 4 : 2))
// Stretch: done on every day of October so far but the 6th.
const stretchEntries = []
for (let d = 1; d <= 18; d++) if (d !== 6) stretchEntries.push(entry(day(10, d), 1))

group('trend · what a trend counts', () => {
  eq(T.trendBasis(RUN), { kind: 'value', mode: 'sum', noun: { one: 'day', many: 'days' } }, 'a goal that adds up: a total')
  eq(T.trendBasis(WEIGHT).mode, 'mean', 'a plain amount: readings')
  eq([T.trendBasis(MOOD).mode, T.trendBasis(MOOD).rating], ['mean', true], 'a rating: readings')
  eq([T.trendBasis(STRETCH).kind, T.trendBasis(STRETCH).mode], ['done', 'sum'], 'a yes or no: the days done')
  eq([T.trendBasis(READING).kind, T.trendBasis(READING).mode], ['seconds', 'sum'], 'time: seconds')
  eq(T.trendBasis(NOTES).kind, 'count', 'a journal: its entries')
  eq(T.trendBasis(PROJECT), null, 'a project has steps, not days')
  // A form reads what its goal reads; someone else never reads a private column.
  const form = {
    uri: `at://${ME}/${NS}.dataset/lift`,
    substrate: 'dataset',
    value: { name: 'Lifts', fields: [{ key: 'reps', label: 'Reps', type: 'number' }, { key: 'kg', label: 'Weight', type: 'number', visibility: 'private' }], goal: { type: 'reach', aggregation: 'sum', basis: 'field', key: 'kg', targetValue: 100 } },
  }
  eq([T.trendBasis(form).kind, T.trendBasis(form).key], ['field', 'kg'], 'the owner: the goal’s column')
  eq(T.trendBasis(form, { viewer: true }).kind, 'count', 'someone else: the rows, never the private column')
  ok(T.trendReadsPrivate(form, T.trendBasis(form)) && !T.trendReadsPrivate(form, T.trendBasis(form, { viewer: true })), 'which of the two waits for the private parts')
})

group('trend · a day’s totals and the ranges', () => {
  const days = T.dayTotals(RUN, [...runEntries, entry(day(10, 18), 12)])
  ok(near(days.get(day(10, 18)).total, 6.2) && days.get(day(10, 18)).n === 2, 'two entries on a day add up (5.0 + 1.2 km)')
  ok(!days.has(day(10, 17)), 'a day with nothing is not a zero')
  eq(T.firstDayOf(days), day(9, 2), 'the first day')
  eq(T.weekdayOf(NOW), 6, 'Sunday is the last day of the week')
  // 2 September is more than four weeks back but less than twelve weeks before this Monday.
  eq(T.trendRanges(day(9, 2), NOW).map((r) => r.id), ['4w', '3m'], 'a range is offered once it shows more than the one before')
  eq(T.trendRanges(day(10, 10), NOW).map((r) => r.id), ['4w'], 'eight days in: four weeks only')
  eq(T.trendRanges('2025-09-02', NOW).map((r) => r.id), ['4w', '3m', '1y', 'all'], 'over a year: all four')
  eq([T.defaultRange(T.trendRanges(day(9, 2), NOW), T.trendBasis(RUN)), T.defaultRange(T.trendRanges(day(9, 2), NOW), T.trendBasis(MOOD))], ['3m', '4w'], 'totals open on three months, readings on four weeks')
  eq(T.niceTicks(0, 47).ticks, [0, 20, 40, 60], 'round steps, about four of them')
  eq(T.timeTicks(5400).ticks, [0, 1800, 3600, 5400], 'a time axis in half hours')
  eq([T.tickDuration(0), T.tickDuration(2700), T.tickDuration(5400)], ['0', '45m', '1h 30m'], 'its ticks')
})

group('trend · the chart', () => {
  const m = T.trendModel(RUN, runEntries, { range: '3m', now: NOW })
  eq([m.kind, m.bucket, m.points.length], ['bars', 'week', 13], 'what adds up: thirteen bars, a week each')
  const last = m.points[m.points.length - 1]
  // The week of Monday 12 October holds the 12th, 14th, 16th and 18th: 20 km.
  ok(near(last.value, 20) && last.now, 'this week’s bar: 20 km')
  eq(m.reference?.kind, 'goal', 'the weekly goal is the dashed line')
  ok(near(m.reference.value, 20), 'at 20 km')
  ok(m.points.some((p) => p.before), 'a week from before the first entry is marked, never a zero bar')
  const mood = T.trendModel(MOOD, moodEntries, { range: '4w', now: NOW })
  eq([mood.kind, mood.bucket, mood.points.length], ['line', 'day', 28], 'readings: a line, a point a day')
  eq(mood.points[mood.points.length - 1].value, 4, 'today’s reading')
  eq(mood.points[0].value, null, 'a day with nothing is a gap, never a zero')
  eq(mood.reference?.kind, 'average', 'a reading’s dashed line is its average')
  ok(near(mood.reference.value, 3), 'nine 4s and nine 2s: 3')
  eq(T.trendModel(RUN, [runEntries[0]], { now: NOW }), null, 'one day is a figure, not a trend')
  eq(T.trendModel(PROJECT, [], { now: NOW }), null, 'nothing to chart')
})

group('trend · the days of the week and the shaded month', () => {
  const w = T.weekdayModel(MOOD, moodEntries, { range: '4w', now: NOW })
  eq(w.days.length, 7, 'seven bars, Monday first')
  // October's even days so far: Fri 2, Sun 4, Tue 6, Thu 8, Sat 10, Mon 12, Wed 14, Fri 16, Sun 18.
  // Fridays hold the 2nd (4), 9th (2) and 16th (4): 3.33; Sundays the 4th (4), 11th (2) and 18th (4).
  ok(near(w.days[4].value, 10 / 3, 0.01) && near(w.days[6].value, 10 / 3, 0.01), 'a reading’s bar is that weekday’s average')
  ok(near(w.days[0].value, 3, 0.01), 'Mondays hold the 5th (2) and the 12th (4)')
  // 1 km on the 1st, 2 on the 2nd, up to 10 on the 10th: shaded against the
  // busy day (what a tenth of the days reach: 10 km), in four steps.
  const climb = Array.from({ length: 10 }, (_, i) => entry(day(10, i + 1), (i + 1) * 10))
  const shades = T.monthShades(RUN, climb, '2026-10')
  eq([shades.shades.length, shades.steps, shades.legend], [31, 4, ['Less', 'More']], 'a step for each day of the month')
  eq(shades.shades.slice(0, 11), [1, 1, 2, 2, 2, 3, 3, 4, 4, 4, 0], 'more is darker; a day with nothing has no shade')
  eq(T.monthShades(RUN, runEntries, '2026-10'), null, 'days that all hold the same have nothing to shade')
  eq(T.monthShades(MOOD, moodEntries, '2026-10').shades.slice(0, 2), [2, 4], 'a rating is shaded by its own steps (2 of 5, then 4)')
  eq(T.monthShades(STRETCH, stretchEntries, '2026-10'), null, 'a yes or no keeps its ticks: no shades')
})

group('insights · the period and the one before', () => {
  const m = I.insightPeriod('month', '', NOW)
  eq([m.kind, m.key, m.from, m.through, m.days, m.current], ['month', day(10, 1), day(10, 1), day(10, 18), 18, true], 'this month, so far')
  eq([m.prev.from, m.prev.through], [day(9, 1), day(9, 18)], 'set against September up to the same day')
  eq([m.prev.by, m.prev.label], ['by 18 Sep', 'September, to the 18th'], 'named by that day')
  const sep = I.insightPeriod('month', day(9, 10), NOW)
  eq([sep.current, sep.from, sep.through, sep.prev.from, sep.prev.through], [false, day(9, 1), day(9, 30), day(8, 1), day(8, 31)], 'a month gone by is whole, against the whole one before')
  const w = I.insightPeriod('week', '', NOW)
  eq([w.from, w.through, w.label, w.prev.from], [day(10, 12), day(10, 18), 'This week', day(10, 5)], 'a week runs from Monday')
  const y = I.insightPeriod('year', '', NOW)
  eq([y.from, y.through, y.label], ['2026-01-01', day(10, 18), '2026'], 'a year')
  eq(I.shiftPeriod(m, 1, NOW), '', 'nothing later than now')
  eq(I.insightPeriod('month', I.shiftPeriod(m, -1, NOW), NOW).from, day(9, 1), 'one earlier')
  eq(I.INSIGHT_PERIODS.map((p) => p.value), ['week', 'month', 'year'], 'the three periods')
})

group('insights · the scopes', () => {
  const trackers = [RUN, MOOD, STRETCH, SECRET, PROJECT, { ...WEIGHT, value: { ...WEIGHT.value, archivedAt: '2026-09-01T00:00:00.000Z' } }]
  const live = I.insightTrackers(trackers)
  eq(live.map((t) => t.value.name), ['Run', 'Mood', 'Stretch', 'Pulse'], 'live trackers with a trend: no project, nothing archived')
  const scopes = I.insightScopes({
    trackers: live,
    areas: [{ rkey: 'body', name: 'Body', uris: [RUN.uri, SECRET.uri] }, { rkey: 'none', name: 'Empty', uris: [] }],
    checkins: [{ id: 'evening', name: 'Evening check-in', uris: [MOOD.uri, STRETCH.uri] }],
    isPrivate: (t) => t.uri.startsWith('at:space/'),
  })
  eq(scopes.map((s) => s.value), ['', 'area:body', 'checkin:evening', 'private'], 'Everything, each area and check-in that holds one, Just you')
  eq(scopes[scopes.length - 1].label, 'Just you', 'the private ones, in the app’s words')
  eq(I.scopedTrackers(live, scopes[1], '').map((t) => t.value.name), ['Run', 'Pulse'], 'an area’s trackers')
  eq(I.scopedTrackers(live, scopes[0], 'moo').map((t) => t.value.name), ['Mood'], 'the search narrows them')
  eq(I.insightsFootLine({ anyPrivate: false }), 'Only you see this page. It is worked out on this device from what you’ve logged, and none of it is saved or sent anywhere.', 'the foot')
  ok(I.insightsFootLine({ anyPrivate: true }).includes('private trackers included'), 'and with private trackers')
})

const BY = { [RUN.uri]: runEntries, [MOOD.uri]: moodEntries, [STRETCH.uri]: stretchEntries }

group('insights · the three figures', () => {
  const month = I.insightPeriod('month', '', NOW)
  const all = [RUN, MOOD, STRETCH]
  eq(I.daysLoggedTile(all, BY, month, NOW), { key: 'days', label: 'Days you logged', value: '18 of 18', note: 'Every day so far.' }, 'every day of October holds a mood')
  const tile = I.daysLoggedTile([STRETCH], BY, month, NOW)
  eq(tile.value, '17 of 18', 'Stretch alone misses the 6th')
  ok(tile.note.startsWith('Nothing on') && tile.note.includes('6'), 'and the note names the day')
  // An entry an app logged is not a day you logged.
  const auto = I.daysLoggedTile([STRETCH], { [STRETCH.uri]: [...stretchEntries, entry(day(10, 6), 1, { auto: true })] }, month, NOW)
  eq(auto.value, '17 of 18', 'a day only an app logged doesn’t count')
  eq(I.goalsTile([MOOD, STRETCH], BY, { now: NOW }), null, 'no goals: no tile')
  const goals = I.goalsTile(all, BY, { now: NOW })
  eq([goals.label, goals.value], ['Goals on pace', '1 of 1'], 'this week’s 20 km is met')
  eq(I.goalStanding(RUN, runEntries.filter((e) => e.value.date < day(10, 12)), NOW), 'behind', 'nothing this week: behind')
})

group('insights · what changed', () => {
  const month = I.insightPeriod('month', '', NOW)
  const rows = I.whatChanged([RUN, MOOD, STRETCH], BY, month, {})
  const by = Object.fromEntries(rows.map((r) => [r.name, r]))
  // Run: nine 5 km days in October so far against nine by 18 September: the same.
  eq([by.Run.figure, by.Run.direction, by.Run.change], [{ value: '45.0', unit: 'km' }, 'same', 'About the same'], 'Run: 45 km both times')
  // Mood and Stretch begin in October.
  eq([by.Mood.direction, by.Mood.change, by.Mood.mark], ['new', month.newWord, 'off-profile'], 'Mood is new this month, and off your profile')
  eq([by.Stretch.figure, by.Stretch.direction], [{ value: '17', unit: 'days' }, 'new'], 'Stretch: 17 days')
  eq(by.Run.spark.now.length, 18, 'a point a day so far')
  ok(by.Run.spark.now[17] === by.Run.spark.before[17], 'the two lines end level')
  ok(rows[rows.length - 1].name === 'Run', 'the largest change first, the same last')
  const sep = I.whatChanged([RUN], BY, I.insightPeriod('month', day(9, 10), NOW), {})[0]
  eq([sep.direction, sep.figure.value], ['new', '75.0'], 'September: 15 runs, 75 km, with nothing in August')
  // A unit in the owner's words is a plural: one of them is said without it.
  const WATER = number('Water', { inputMethod: 'counter', unit: 'glasses', scale: 0 })
  const water = (sep, oct) => ({ [WATER.uri]: [entry(day(9, 3), sep), entry(day(10, 3), oct)] })
  eq(I.whatChanged([WATER], water(7, 8), month, {})[0].change, `1 more than ${month.prev.by}`, 'never "1 glasses more"')
  eq(I.whatChanged([WATER], water(5, 8), month, {})[0].change, `3 glasses more than ${month.prev.by}`, 'three of them keep it')
  const waiting = I.whatChanged([RUN], BY, month, { waits: () => true })[0]
  ok(waiting.pending && waiting.label.endsWith('still loading.'), 'a tracker whose private parts are still loading waits')
  // A tracker in a space is marked with the lock.
  eq(I.whatChanged([SECRET], { [SECRET.uri]: [entry(day(10, 2), 58), entry(day(10, 3), 57)] }, month, {})[0].mark, 'space', 'in a private space')
})

group('insights · your week', () => {
  const grid = I.weekGrid([MOOD, STRETCH], BY, { now: NOW })
  eq(grid.rows.map((r) => r.name).sort(), ['Mood', 'Stretch'], 'a row a tracker')
  eq(grid.rows[0].cells.length, 7, 'seven cells, Monday first')
  ok(grid.rows.every((r) => r.cells.every((c) => c.step >= 0 && c.step <= 4)), 'each a step from 0 to 4')
  ok(/^Since /.test(grid.since), 'named from the first day when that is inside the twelve weeks')
  // Eighteen days is under three weeks: no weekday is named yet.
  eq(grid.sentence, '', 'no fullest day from under three weeks')
  const long = I.weekGrid([RUN], BY, { now: NOW })
  // Run's even days over seven weeks fall on every weekday about as often.
  ok(long.sentence !== '' && /^(Your days are about even|\w+s are your fullest day)/.test(long.sentence), 'a sentence once there are weeks to go by')
  // Eight weeks from Monday 24 August, every day but some Thursdays.
  const HABIT = number('Floss', { inputMethod: 'toggle' })
  const eightWeeks = (skip) => {
    const out = []
    for (let d = new Date(2026, 7, 24); d <= NOW; d = new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1)) {
      const key = day(d.getMonth() + 1, d.getDate())
      if (!skip.includes(key)) out.push(entry(key, 1))
    }
    return out
  }
  // One Thursday missed: 7 weeks of 8 against 8 of 8, drawn as the same shade.
  const one = I.weekGrid([HABIT], { [HABIT.uri]: eightWeeks([day(9, 10)]) }, { now: NOW })
  eq(one.rows[0].cells.map((c) => c.step), [4, 4, 4, 4, 4, 4, 4], 'seven squares of one shade')
  eq(one.rows[0].cells[3].text, '7 of 8 weeks', 'Thursday: 7 of 8 weeks')
  eq(one.sentence, 'Your days are about even across the week.', 'no fullest day named over squares that look the same')
  // Five Thursdays missed: 3 of 8, two shades down.
  const five = I.weekGrid([HABIT], { [HABIT.uri]: eightWeeks([day(8, 27), day(9, 3), day(9, 10), day(9, 17), day(9, 24)]) }, { now: NOW })
  eq(five.rows[0].cells[3].step, 2, 'Thursday: 3 of 8 weeks, the second step')
  eq(five.sentence, 'Mondays are your fullest day. Thursdays are the thinnest.', 'named where the grid shows it')
  eq([INSIGHTS_PATH, insightsPath({ scope: 'area:body' })], ['/trackers/insights', '/trackers/insights?scope=area%3Abody'], 'the address')
})

/* ==========================================================================
   A challenge's lines
   ========================================================================== */

const october = { startDate: '2026-10-01T00:00:00.000Z', endDate: '2026-10-31T00:00:00.000Z' }
const KM = { substrate: 'number', ...october, goal: { type: 'reach', aggregation: 'sum', targetValue: 1000 }, template: { inputMethod: 'value', unit: 'km', scale: 1 } }
const evens = (per, upTo = 18) => {
  const m = new Map()
  for (let d = 2; d <= upTo; d += 2) m.set(day(10, d), per)
  return m
}

group('challenge lines · what they add up', () => {
  eq([L.linesMeasure(KM), L.linesMeasure(KM, { space: true })], ['total', 'total'], 'a target that sums')
  const streak = { ...KM, goal: { type: 'streak', cadence: { frequency: 'daily' } } }
  eq([L.linesMeasure(streak), L.linesMeasure(streak, { space: true }), L.linesMeasure({ ...streak, winBy: 'periods' })], ['run', 'run', 'periods'], 'one won on days: the same on a public board and in a group')
  eq(L.linesMeasure({ ...KM, goal: { type: 'reach', aggregation: 'mean', targetValue: 50 } }, { space: true }), null, 'an average has no running total')
  eq(L.linesMeasure({ ...KM, substrate: 'time' }), 'total', 'a public board adds time up too')
  eq(L.linesMeasure({ ...KM, goal: { type: 'reach', aggregation: 'mean', targetValue: 50 } }), null, 'an average on a public board: a board, and no line')
  eq(L.linesMeasure({ ...KM, substrate: 'time' }, { space: true }), 'total', 'a group’s does')
  eq(L.linesMeasure({ substrate: 'project', goal: { type: 'reach' } }, { space: true }), null, 'a project has steps')
  eq(targetNumber(KM), 100, 'the target as a real number')
})

group('challenge lines · a member’s days', () => {
  const inWindow = [entry(day(9, 30), 90), entry(day(10, 2), 50), entry(day(10, 2), 12), entry(day(10, 4), 30), entry(day(11, 1), 70)]
  const days = L.memberDays(KM, RUN, inWindow, 'total')
  eq([...days.keys()], [day(10, 2), day(10, 4)], 'only the challenge’s days')
  ok(near(days.get(day(10, 2)), 6.2) && near(days.get(day(10, 4)), 3), 'a day’s entries add up, in real numbers')
  const streak = { ...KM, goal: { type: 'streak', cadence: { frequency: 'daily' } } }
  eq([...L.memberDays(streak, RUN, [...inWindow, entry(day(10, 5), 0)]).entries()], [[day(10, 2), 1], [day(10, 4), 1]], 'won on days: the days done, a No not one')
  eq(L.memberDays(KM, null, inWindow, 'total'), null, 'no tracker: no days')
  eq(L.memberDays(KM, RUN, null, 'total'), null, 'entries not loaded: no days, never an empty month')
  // The index's rows, stored integers, summed as its board sums them.
  const by = L.indexDays(KM, [
    { did: 'a', entry_date: day(10, 2), value: 50 },
    { did: 'a', entry_date: day(10, 2), value: 12 },
    { did: 'b', entry_date: `${day(10, 3)}T00:00:00`, value: 40 },
  ])
  ok(near(by.get('a').get(day(10, 2)), 6.2) && near(by.get('b').get(day(10, 3)), 4), 'the index’s rows, by person and day')
  const ranked = Array.from({ length: 12 }, (_, i) => ({ id: `p${i}`, did: `p${i}`, you: i === 10 }))
  const { shown, more } = L.linesMembers(ranked)
  eq([shown.length, more, shown.some((r) => r.you), shown[0].id], [L.LINES_MAX, 4, true, 'p0'], 'you and the leaders, in the board’s order')
  eq([L.linesMembers(ranked, { of: 500 }).more, L.linesMembers(ranked, { of: 11 }).more, L.linesMembers([], { of: 0 }).more], [492, 4, 0], 'the people left out of a long board, of which only the top was read, are all of them')
})

const MEMBERS = [
  { id: 'mira', name: 'Mira', days: evens(8.2), current: 73.8 },
  { id: ME, name: 'Alex', you: true, days: evens(5.3), current: 47.7 },
  { id: 'rowan', name: 'Rowan', days: null, current: 12 },
]

group('challenge lines · the chart', () => {
  const m = L.challengeLines(KM, MEMBERS, { now: NOW })
  eq([m.ready, m.slots, m.count, m.last], [true, 31, 18, 17], 'the axis runs the whole month, the lines to today')
  eq(m.lines.map((l) => [l.name, l.you, l.values.length]), [['Mira', false, 18], ['You', true, 18]], 'a line each, yours named You')
  ok(near(m.lines[1].values[17], 47.7) && near(m.lines[1].values[0], 0) && near(m.lines[1].values[1], 5.3), 'a running total: nothing on the 1st, 5.3 after the 2nd, 47.7 now')
  eq(m.missing, ['Rowan'], 'someone whose days couldn’t be read has no line and is named')
  eq([m.guide.to, m.guide.label], [100, 'Pace to 100 km'], 'the even pace to the target')
  eq(m.axis.ticks.map((t) => t.value), [0, 25, 50, 75, 100], 'the axis reaches the target')
  eq([m.xTicks[0], m.xTicks[m.xTicks.length - 1]], [{ slot: 1, label: md(10, 1) }, { slot: 31, label: md(10, 31) }], 'the first day and the last are labelled')
  eq(m.legend.map((x) => x.label), ['You', 'Mira', 'Pace to 100 km'], 'the legend names the one other line')
  eq(m.axisWords, 'km', 'what the axis counts')
  const r = m.readout(9) // Saturday 10 October: five even days
  eq(r.rows.map((x) => [x.name, x.value]), [['Mira', '41.0'], ['You', '26.5']], 'a day’s totals, highest first')
  // The pace by the end of the 10th: 100 km × 10 / 31.
  eq([r.pace, r.paceNote], ['32.3', ''], 'and the pace by the end of that day')
  eq([m.readout(17).pace, m.readout(17).paceNote], ['58.1', 'by the end of today'], 'today’s is said to be the end of today’s')
  ok(m.valueText(9).includes('Mira 41.0 km, You 26.5 km') && m.valueText(9).includes('the pace 32.3 km'), 'the same in a sentence')
  eq(L.challengeLines(KM, MEMBERS, { now: new Date(2026, 8, 20) }).ready, false, 'before the first day: nothing')
  eq(L.challengeLines(KM, [MEMBERS[2]], { now: NOW }).ready, false, 'nobody’s days read: nothing, never a flat line')
  // No target: no pace, and the axis fits the leader.
  const most = L.challengeLines({ ...KM, goal: { type: 'reach', aggregation: 'sum' } }, MEMBERS, { now: NOW })
  eq([most.guide, most.readout(17).pace, most.axis.ticks[most.axis.ticks.length - 1].value], [null, '', 80], 'most km: no pace line')
  // Once over, the lines stop on the last day.
  const over = L.challengeLines(KM, MEMBERS, { now: new Date(2026, 10, 5) })
  eq([over.count, over.readout(30).paceNote], [31, ''], 'once it is over: the whole month')
})

group('challenge lines · against the pace', () => {
  const notes = L.paceStandings(KM, MEMBERS, { now: NOW })
  // When the 18th began the even pace stood at 100 × 17 / 31 = 54.84 km.
  eq([notes.get('mira'), notes.get(ME), notes.get('rowan')], ['19 km ahead', '7.1 km behind', '42.8 km behind'], 'each row against where the pace stood when today began')
  // The head's own line agrees with yours: behind.
  ok(paceLine(KM, { type: 'reach', current: 47.7, target: 100 }, 'active', NOW).startsWith('Behind the pace'), 'the head says behind too')
  eq(L.paceStandings(KM, [{ id: 'a', current: 100 }], { now: NOW }).get('a'), 'Reached', 'at the target')
  eq(L.paceStandings(KM, [{ id: 'a', current: 92 }], { now: new Date(2026, 10, 5) }).get('a'), '8 km short', 'once it is over')
  eq(L.paceStandings({ ...KM, goal: { type: 'reach', aggregation: 'sum' } }, MEMBERS, { now: NOW }).size, 0, 'no target: nothing to be against')
  // The standings carry it under the figure.
  const rows = boardRows([{ id: ME, did: ME, you: true, current: 47.7, rank: 1 }], KM, { notes })
  eq(rows[0].note, '7.1 km behind', 'a board row’s note')
  ok(!('note' in boardRows([{ id: ME, did: ME, you: true, current: 47.7, rank: 1 }], KM)[0]), 'none without')
})

group('challenge lines · a group’s week together', () => {
  const three = [MEMBERS[0], MEMBERS[1], { id: 'imani', name: 'Imani', days: new Map([[day(10, 12), 4], [day(10, 13), 6]]), current: 10 }]
  const t = L.togetherModel(KM, three, { now: NOW })
  // 9 × 8.2 + 9 × 5.3 + 10 = 131.5 km.
  eq([t.total, t.since], ['132 km', `since ${md(10, 1)}`], 'what the totals come to')
  eq(t.rows.map((r) => r.name), ['Mira', 'You', 'Imani'], 'a row each')
  // The week of Monday 12 October: the even days are Mon, Wed, Fri and Sun.
  eq(t.rows[0].cells.map((c) => c.step), [4, 0, 4, 0, 4, 0, 4], 'who logged on each day')
  eq(t.rows[2].cells.map((c) => c.step), [4, 4, 0, 0, 0, 0, 0], 'Imani on Monday and Tuesday')
  eq(t.sentence, 'Everyone logged on Monday.', 'the day everyone is on')
  eq(L.togetherModel(KM, [MEMBERS[1]], { now: NOW }), null, 'one person is not together')
  // Midweek, the days to come are not yet days.
  const wed = L.togetherModel(KM, three, { now: new Date(2026, 9, 14, 9) })
  eq(wed.rows[0].cells.map((c) => c.step), [4, 0, 4, null, null, null, null], 'a day that hasn’t come is neither')
  // One everyone reaches together opens on its total (D-81 §14): not said again here.
  const { targetValue, ...most } = KM.goal
  const one = { ...KM, goal: most, sharedTarget: 5000 }
  eq([L.togetherModel(one, three, { now: NOW }).total, L.togetherModel(one, three, { now: NOW }).rows.length], ['', 3], 'who logged, no second total')
  eq(L.togetherModel(one, three, { now: new Date(2027, 1, 1) }), null, 'over, nothing is left to say')
})

group('challenge lines · won on weeks or months, a square for each', () => {
  const v = { substrate: 'number', startDate: '2026-09-21T00:00:00.000Z', endDate: '2026-11-01T00:00:00.000Z', winBy: 'periods', goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } }, template: { inputMethod: 'toggle' } }
  const on = (...days) => new Map(days.map(([m, d]) => [day(m, d), 1]))
  const you = { id: ME, you: true, days: on([9, 21], [9, 28], [9, 29], [10, 2], [10, 13], [10, 16]) }
  const g = L.periodGrid(v, [you, { id: 'mira', name: 'Mira', days: null }, { id: 'sam', name: 'Sam', days: on([10, 5], [10, 6], [10, 7], [10, 8]) }], { now: NOW })
  eq([g.heads, g.corner], [['1', '2', '3', '4', '5', '6'], 'Week'], 'six weeks')
  eq(g.rows.map((r) => r.name), ['You', 'Sam'], 'whoever could be read')
  eq(g.rows[0].cells.map((c) => c.step), [1, 4, 0, 2, null, null], '1, 3, 0 and 2 of 3 days, and two weeks still to come')
  eq(g.rows[1].cells.map((c) => c.step), [0, 0, 4, 0, null, null], 'a fourth day is no more than a full one')
  eq(g.rows[0].cells[1].text, `Week 2, ${md(9, 28)} to ${md(10, 4)}: 3 of 3 days, counts`, 'read out')
  eq(g.missing, ['Mira'], 'and who couldn’t be is named')
  eq(g.sentence, 'A full square is a week that counts. This one ends today.', 'Sunday')
  eq(L.periodGrid(v, [you], { now: new Date(2026, 9, 13, 9) }).sentence, 'A full square is a week that counts. This one runs to Sunday.', 'Tuesday')
  eq(L.periodGrid(v, [you], { now: new Date(2026, 10, 9, 9) }).sentence, 'A full square is a week that counts.', 'once it is over')
  eq(L.periodGrid(v, [you], { now: new Date(2026, 8, 20, 9) }), null, 'nothing before it starts')
  eq(L.challengeLines(v, [you], { now: NOW }).ready, false, 'and no line')
  eq(L.togetherModel(v, [you, { id: 'sam', name: 'Sam', days: on([10, 13]) }], { now: NOW }).total, '', 'days don’t add up to a total')
  eq(L.togetherModel(v, [you, { id: 'sam', name: 'Sam', days: on([10, 13]) }], { now: new Date(2026, 10, 9, 9) }), null, 'and there is no week once it is over')
})

group('challenge lines · the longest streak so far', () => {
  const v = { ...october, substrate: 'number', winBy: 'run', goal: { type: 'streak', cadence: { frequency: 'daily' } }, template: { inputMethod: 'toggle' } }
  const days = new Map([1, 2, 3, 5, 6, 7, 8].map((d) => [day(10, d), 1]))
  const m = L.challengeLines(v, [{ id: ME, you: true, days }], { now: NOW })
  eq(m.lines[0].values.slice(0, 9), [1, 2, 3, 3, 3, 3, 3, 4, 4], 'it never drops back: three, a miss, then four')
  eq(m.axisWords, 'Longest streak, in days', 'the axis')
  ok(m.valueText(0).endsWith(': You 1 day.') && m.valueText(1).endsWith(': You 2 days.'), 'one day, two days')
  const most = L.challengeLines({ ...v, winBy: 'periods' }, [{ id: ME, you: true, days }], { now: NOW })
  eq([most.lines[0].values.slice(0, 9), most.axisWords], [[1, 2, 3, 3, 4, 5, 6, 7, 7], 'Days done'], 'the most days adds them up')
})

console.log(`\n${failures ? `${failures} of ${checks} checks failed` : `All ${checks} checks pass`}.`)
process.exit(failures ? 1 : 0)
