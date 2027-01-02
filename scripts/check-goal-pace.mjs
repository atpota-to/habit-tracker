#!/usr/bin/env node
/**
 * check-goal-pace — pace toward a goal (D-30, P9.2; src/utils/goalPace.js):
 * which goals build over time, the plan's start and baseline, checkpoints
 * dated on the way bending the line, on pace and behind (whole counts and
 * real figures), the projection's first day, what is left per day, week or
 * month, past the date, met, each checkpoint's state, the words on the head
 * and the page, a challenge's pace, the goal form's round trip (a date and
 * checkpoints only where the goal builds, a measured figure kept as read),
 * the figure movers, Save's blocker, the goal's words with its date, the
 * lexicon's #checkpoint against the model, and Counts' This year (P9.4): the
 * goal it writes with no date picked, what it is read back as, what leaving
 * it puts back, and where it isn't offered.
 *
 *   node scripts/check-goal-pace.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'Europe/London'

import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import * as P from '../src/utils/goalPace.js'
import { figureSpec, goalFigureWords, goalPlanSections, goalRowWords, heroModel, metricTiles, paceClause, paceReading, planFigureSpec, startAgainWrite } from '../src/utils/trackerPage.js'
import { countFromDay, deriveGoalStatus, goalSeriesDays } from '../src/utils/goals.js'
import { goalWords, specLine } from '../src/utils/goalText.js'
import { buildPresetFields, getPreset, PRESETS } from '../src/constants/onboardingPresets.js'
import { checkpointIssues, countsPatch, formBuilds, formCanCountFrom, formCounts, formIsYearly, goalContext, goalFormFrom, goalFromForm, nextCheckpoint, yearDays, yearGoal, CHECKPOINT_NAME_MAX } from '../src/utils/goalForm.js'
import { CHECKPOINT_BLOCKER, createBlocker, goalLineFor, rescaleGoal, settingsBlocker, stepBlocker } from '../src/utils/trackerForm.js'
import { dateToIso, dayKey, dayStamp, stampDay } from '../src/utils/dates.js'
import { setUnitsViewer } from '../src/utils/units.js'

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

// Thursday 17 December 2026, noon in London.
const NOW = new Date('2026-12-17T12:00:00Z')
// A date as these lines print it, in this machine's locale (dayText's own
// call), so the checks hold whatever the locale.
const md = (y, m, d) => new Date(y, m - 1, d).toLocaleDateString(undefined, { month: 'short', day: 'numeric' })
const iso = (day) => dateToIso(day)
setUnitsViewer({ system: 'metric', did: 'did:plc:me' })

const numberTracker = (goal, over = {}) => ({
  uri: 'at://did:plc:me/app.ethogram.number/t1',
  substrate: 'number',
  value: { name: 'Books', inputMethod: 'value', unit: 'books', scale: 0, createdAt: '2025-06-01T10:00:00Z', goal, ...over },
})
const day = (date, value) => ({ uri: `at://did:plc:me/app.ethogram.entry/${date}`, value: { date, value } })

// Books: 3 before the plan's start, then 2 a month to August and 1 a month after: 23 by 10 Dec.
const BOOK_DAYS = [day('2025-09-01', 3)]
for (let m = 1; m <= 12; m++) BOOK_DAYS.push(day(`2026-${String(m).padStart(2, '0')}-10`, m <= 8 ? 2 : 1))
const booksGoal = (over = {}) => ({
  type: 'reach',
  aggregation: 'sum',
  direction: 'increase',
  targetValue: 24,
  deadline: iso('2026-12-31'),
  startDate: iso('2026-01-01'),
  checkpoints: [{ value: 10, date: iso('2026-06-30') }, { value: 20, name: 'Almost there' }],
  ...over,
})

group('which goals build over time', () => {
  const t = (goal, over) => numberTracker(goal, over)
  ok(P.buildsOverTime(t({ type: 'reach', aggregation: 'sum', targetValue: 24 })), 'a total in all builds')
  ok(!P.buildsOverTime(t({ type: 'reach', aggregation: 'sum', targetValue: 24, scope: 'current', period: 'week' })), 'a weekly total does not')
  ok(P.buildsOverTime(t({ type: 'reach', aggregation: 'latest', targetValue: 70 })), 'a latest reading builds')
  ok(!P.buildsOverTime(t({ type: 'reach', aggregation: 'latest', targetValue: 8, cadence: { frequency: 'daily' } })), 'a per-day benchmark does not')
  ok(P.buildsOverTime(t({ type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 70, cadence: { frequency: 'daily' } })), 'a reading coming down does')
  ok(!P.buildsOverTime(t({ type: 'reach', aggregation: 'mean', targetValue: 7, scope: 'current', period: 'week' })), 'an average never does')
  ok(!P.buildsOverTime(t({ type: 'streak', cadence: { frequency: 'daily' } })), 'a streak does not')
  ok(!P.buildsOverTime(t({ type: 'limit', targetValue: 2, direction: 'decrease', cadence: { frequency: 'daily' } })), 'a limit does not')
  const journal = { uri: 'at://did:plc:me/app.ethogram.list/j', substrate: 'list', value: { name: 'Sketches', inputMethod: 'note', goal: { type: 'reach', basis: 'count', targetValue: 30 } } }
  ok(P.buildsOverTime(journal), 'a count of notes builds')
  ok(!P.hasPlan(journal), 'no plan without a date or checkpoints')
  ok(P.hasPlan({ ...journal, value: { ...journal.value, goal: { ...journal.value.goal, checkpoints: [{ value: 10 }] } } }), 'checkpoints alone make a plan')
  ok(!P.hasPlan(t({ type: 'reach', aggregation: 'sum', targetValue: 24, scope: 'current', period: 'week', deadline: iso('2026-12-31') })), 'a weekly total with a date has none')
  ok(!P.buildsOverTime(t({ type: 'reach', aggregation: 'latest', targetValue: 8 }, { inputMethod: 'counter' })), 'a counter’s reading is the day’s: it does not')
  const counter = { type: 'reach', substrate: 'number', inputMethod: 'counter', scale: 0 }
  ok(!formBuilds({ aggregation: 'latest', direction: 'increase' }, counter), 'nor does the form offer it a date')
  ok(!('deadline' in goalFromForm({ aggregation: 'latest', targetValue: '8', deadline: '2026-12-31' }, counter)), 'nor keep one')
  const ride = { substrate: 'dataset', value: { entryMode: 'workout', sport: 'ride', fields: [{ key: 'moving', label: 'Moving time', type: 'duration', unit: 's' }], goal: { type: 'reach', basis: 'field', key: 'moving', aggregation: 'sum', targetValue: 360000 } } }
  ok(!P.buildsOverTime(ride), 'a workout’s moving time does not')
})

group('the plan: start, baseline and the line through a dated checkpoint', () => {
  const plan = P.goalPlan(numberTracker(booksGoal()), BOOK_DAYS, { now: NOW })
  eq(plan.agg, 'sum', 'a total')
  ok(plan.whole, 'books at scale 0 count whole')
  eq(plan.startDay, '2026-01-01', 'starts on startDate')
  eq(plan.baseline, 3, 'the total before the start')
  eq(plan.current, 23, 'the total in all')
  eq(plan.deadlineDay, '2026-12-31', 'the date as a local day')
  // 30 Jun is day 181 (the end of it), 31 Dec day 365.
  eq(plan.points, [{ x: 0, y: 3 }, { x: 181, y: 10 }, { x: 365, y: 24 }], 'the line bends through the dated checkpoint')
  eq(plan.t, 350, 'today is day 350, at its start')
  eq(plan.pace.state, 'on', 'on pace')
  ok(near(plan.pace.expected, 10 + (14 * 169) / 184), 'the line stands at 22.86 today')
  eq(plan.pace.behindBy, 0, 'nothing behind')
  eq(plan.pace.remaining, 1, 'one to go')
  eq(plan.pace.daysLeft, 15, '15 days left')
  eq(plan.pace.projected, 23, 'at this rate, 23 (a count floors: 23.8 is 23 books)')
  // Without startDate, createdAt starts it; the line is straight.
  const plain = P.goalPlan(numberTracker(booksGoal({ startDate: undefined, checkpoints: undefined })), BOOK_DAYS, { now: NOW })
  eq(plain.startDay, '2025-06-01', 'createdAt starts a goal with no startDate')
  eq(plain.baseline, 0, 'nothing before it')
  eq(plain.points.length, 2, 'a straight line')
  // A start in the future reads as today.
  eq(P.planStartDay(numberTracker(booksGoal({ startDate: iso('2027-02-01') })), [], NOW), '2026-12-17', 'a start ahead is today')
})

group('behind the pace, whole and real', () => {
  const few = BOOK_DAYS.slice(0, 9) // 3 + 8 × 2 = 19
  const plan = P.goalPlan(numberTracker(booksGoal()), few, { now: NOW })
  eq(plan.current, 19, '19 books')
  eq(plan.pace.state, 'behind', 'behind')
  eq(plan.pace.behindBy, 3, 'the line floored to 22: 3 behind')
  const fig = goalFigureWords(numberTracker(booksGoal()))
  eq(P.paceNote(plan, fig, '5 books to go', NOW), `5 books to go, 3 books behind the pace for ${md(2026, 12, 31)}.`, 'the head says how far behind')
  eq(P.paceLine(plan, fig, NOW), `3 books behind the pace for ${md(2026, 12, 31)}.`, 'the section line')
  // A whole count on the line's day is on pace: the line rounds toward the start.
  const p = P.paceAlong({ points: [{ x: 0, y: 0 }, { x: 10, y: 10 }], t: 5, current: 5, baseline: 0, target: 10, whole: true })
  eq(p.state, 'on', '5 on day 5 of 10 is on pace')
  const q = P.paceAlong({ points: [{ x: 0, y: 0 }, { x: 10, y: 10 }], t: 5, current: 4.99, baseline: 0, target: 10 })
  eq(q.state, 'on', 'within a thousandth of the span is on pace')
  const r = P.paceAlong({ points: [{ x: 0, y: 0 }, { x: 10, y: 10 }], t: 5, current: 4.9, baseline: 0, target: 10 })
  eq(r.state, 'behind', 'a tenth short is behind')
  ok(near(r.behindBy, 0.1), 'by a tenth')
})

group('the projection waits for a tenth of the plan', () => {
  const line = [{ x: 0, y: 0 }, { x: 365, y: 24 }]
  eq(P.paceAlong({ points: line, t: 5, current: 1, baseline: 0, target: 24 }).projected, null, 'day 6 of 365: none yet')
  ok(P.paceAlong({ points: line, t: 13, current: 1, baseline: 0, target: 24 }).projected != null, 'day 14 of 365: there is one (14 at most)')
  const short = [{ x: 0, y: 0 }, { x: 20, y: 10 }]
  eq(P.paceAlong({ points: short, t: 1, current: 1, baseline: 0, target: 10 }).projected, null, 'day 2 of 20: none (3 at least)')
  ok(P.paceAlong({ points: short, t: 2, current: 1, baseline: 0, target: 10 }).projected != null, 'day 3 of 20: one')
})

group('what is left: per day, week or month', () => {
  const fig = (n, o = {}) => `${Math.round(n * 10 ** (o.places ?? 0)) / 10 ** (o.places ?? 0)} km`
  eq(P.rateWords(48, 20, fig), '2.4 km a day', 'per day when a day reads 1 or more')
  eq(P.rateWords(6, 20, fig), '2.1 km a week', 'per week when a day reads less')
  eq(P.rateWords(5, 120, fig), '1.3 km a month', 'per month when a week reads less')
  eq(P.rateWords(1, 15, fig), '1 km in 15 days', 'the lot over the days when none reads 1')
  eq(P.rateWords(1, 20, fig), '1 km in 20 days', 'under three weeks: days')
  eq(P.rateWords(1, 35, fig), '1 km in 5 weeks', 'past three weeks: weeks')
  eq(P.rateWords(1, 60, fig), '1 km in 9 weeks', 'up to two months: weeks')
  eq(P.rateWords(4, 185, fig), '4 km in 6 months', 'past two months: months')
  eq(P.rateWords(3, 1, fig), '3 km today', 'the last day: the lot')
  eq(P.rateWords(0, 10, fig), '', 'nothing left: nothing')
  eq(P.rateWords(3, 15, fig, { reading: true }), '1.4 km a week', 'a reading: per week')
  eq(P.rateWords(3, 5, fig, { reading: true }), '0.6 km a day', 'a reading under a week: per day')
})

group('past the date, and met', () => {
  const later = new Date('2027-01-05T12:00:00Z')
  const plan = P.goalPlan(numberTracker(booksGoal()), BOOK_DAYS, { now: later })
  eq(plan.pace, { state: 'past', short: 1 }, 'past it, one short')
  const fig = goalFigureWords(numberTracker(booksGoal()))
  eq(P.paceNote(plan, fig, '1 books to go', later), `1 books to go, past ${P.dayText('2026-12-31', later)}.`, 'the head says it')
  eq(P.paceLine(plan, fig, later), `1 books to go, past ${P.dayText('2026-12-31', later)}.`, 'Pace’s line says it')
  eq(P.paceShort(plan, fig, later), `1 books to go, past ${P.dayText('2026-12-31', later)}`, 'a row says it')
  eq(P.paceShort(plan, fig, later, { carriesFigure: true }), `past ${P.dayText('2026-12-31', later)}`, 'after the figure, the date alone')
  eq(P.paceRows(plan, fig, later), [], 'no rows once past')
  const met = [...BOOK_DAYS, day('2026-12-14', 2)]
  const done = P.goalPlan(numberTracker(booksGoal()), met, { now: NOW })
  eq(done.pace.state, 'met', 'met')
  eq(done.reachedOn, '2026-12-14', 'reached on the 14th')
  eq(P.paceNote(done, fig, 'Goal reached', NOW), null, 'the head keeps "Goal reached."')
  eq(P.paceRows(done, fig, NOW), [{ title: 'Reached', value: md(2026, 12, 14) }], 'Reached')
  eq(P.paceMark(done), null, 'no mark once met')
})

group('checkpoints: reached, missed, next, later', () => {
  const plan = P.goalPlan(numberTracker(booksGoal()), BOOK_DAYS, { now: NOW })
  const fig = goalFigureWords(numberTracker(booksGoal()))
  eq(plan.checkpoints.map((c) => [c.value, c.state, c.reachedOn]), [[10, 'reached', '2026-04-10'], [20, 'reached', '2026-09-10']], 'both reached, on the day the total got there')
  eq(P.checkpointRow(plan, plan.checkpoints[0], fig, NOW), { title: `10 books by ${md(2026, 6, 30)}`, subtitle: '', value: `Reached ${md(2026, 4, 10)}` }, 'an unnamed row')
  eq(P.checkpointRow(plan, plan.checkpoints[1], fig, NOW), { title: 'Almost there', subtitle: '20 books', value: `Reached ${md(2026, 9, 10)}` }, 'a named row')
  // A journal: 8 notes in November, 4 in December.
  const notes = []
  for (let i = 1; i <= 8; i++) notes.push({ value: { date: `2026-11-${String(i * 3).padStart(2, '0')}`, value: 1 } })
  for (const d of ['2026-12-02', '2026-12-04', '2026-12-08', '2026-12-16']) notes.push({ value: { date: d, value: 1 } })
  const journal = {
    uri: 'at://did:plc:me/app.ethogram.list/j',
    substrate: 'list',
    value: {
      name: 'Sketches',
      inputMethod: 'note',
      createdAt: '2026-10-20T10:00:00Z',
      goal: { type: 'reach', basis: 'count', targetValue: 30, deadline: iso('2026-12-31'), startDate: iso('2026-11-01'), checkpoints: [{ value: 25 }, { value: 20, date: iso('2026-12-15') }, { value: 10, date: iso('2026-11-30') }, { value: 30 }] },
    },
  }
  const jp = P.goalPlan(journal, notes, { now: NOW })
  eq(jp.checkpoints.map((c) => [c.value, c.state]), [[10, 'reached'], [20, 'missed'], [25, 'next']], 'in order, one at the target left out')
  eq(jp.checkpoints[0].reachedOn, '2026-12-04', 'reached late, on the tenth note')
  eq(jp.checkpoints[1].short, 9, 'missed by 9 (11 on the 15th)')
  eq(jp.checkpoints[2].toGo, 13, '13 to go')
  const jfig = goalFigureWords(journal)
  eq(P.checkpointRow(jp, jp.checkpoints[1], jfig, NOW).value, 'Missed by 9 notes', 'Missed by')
  eq(P.checkpointRow(jp, jp.checkpoints[2], jfig, NOW).value, '13 notes to go', 'the next one')
  // The line runs through each dated checkpoint, and through where the goal
  // stood on one it missed (8 on 30 Nov, 11 on 15 Dec), so the pace from
  // then on is judged from there; the missed one's row says by how much.
  eq(jp.points, [{ x: 0, y: 0 }, { x: 30, y: 8 }, { x: 45, y: 11 }, { x: 61, y: 30 }], 'two missed checkpoints bend it through the figures on their days')
  eq(jp.pace.state, 'on', '12 keeps up with the line from 11 on the 15th')
  eq(jp.pace.behindBy, 0, 'nothing behind')
  // The page: the head is the week, so the figure is Pace's meta and the pace its line.
  const s = goalPlanSections(journal, notes, { now: NOW })
  eq(s.pace.meta, '12 of 30 notes', 'the figure where the head lacks it')
  eq(s.pace.line, `On pace for ${md(2026, 12, 31)}.`, 'the pace as a line')
  eq(s.checkpoints.meta, '', 'said once, on Pace')
  eq(s.checkpoints.rows.length, 3, 'a row each')
  // Without the note on the 16th, it falls behind the line from 11.
  const fewer = notes.filter((n) => n.value.date !== '2026-12-16')
  const fp = P.goalPlan(journal, fewer, { now: NOW })
  eq([fp.pace.state, fp.pace.behindBy], ['behind', 1], 'behind by 1 (11, the line at 12.2)')
  eq(goalPlanSections(journal, fewer, { now: NOW }).pace.line, `1 note behind the pace for ${md(2026, 12, 31)}.`, 'said on Pace, one in the singular')
  // A checkpoint reached on its day leaves the line where it was planned.
  const early = [...notes.slice(0, 8), { value: { date: '2026-11-28', value: 1 } }, { value: { date: '2026-11-29', value: 1 } }, ...notes.slice(8)]
  eq(P.goalPlan(journal, early, { now: NOW }).points[1], { x: 30, y: 10 }, 'met on time: its own figure')
  // Without a date, the last dated checkpoint ends the line (15 Dec, gone by:
  // no pace); its date counts, so the one on 15 Dec was missed.
  const undated = { ...journal, value: { ...journal.value, goal: { ...journal.value.goal, deadline: undefined } } }
  const up = P.goalPlan(undated, notes, { now: NOW })
  eq(up.end?.day, '2026-12-15', 'the last dated checkpoint ends the line')
  eq(up.pace, null, 'no pace once it has gone by')
  eq(up.checkpoints.map((c) => [c.date, c.state]), [['2026-11-30', 'reached'], ['2026-12-15', 'missed'], [null, 'next']], 'dated checkpoints count without the goal’s date')
  const us = goalPlanSections(undated, notes, { now: NOW })
  eq(us.pace, null, 'no Pace section')
  eq(us.checkpoints.meta, '12 of 30 notes', 'Checkpoints carries the figure then')
  // Ahead of the last dated one, the pace runs to it.
  const ahead = P.goalPlan(undated, notes, { now: new Date('2026-12-10T12:00:00Z') })
  eq(ahead.end?.checkpoint?.value, 20, 'the line ends at 20')
  eq(P.endText(ahead, goalFigureWords(undated), new Date('2026-12-10T12:00:00Z')), `20 notes by ${md(2026, 12, 15)}`, 'and the words say so')
})

group('a reading coming down', () => {
  const weight = numberTracker(
    { type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 750, deadline: iso('2026-12-31'), startDate: iso('2026-10-01') },
    { name: 'Weight', unit: 'kg', scale: 1 },
  )
  const reads = [day('2026-09-28', 820), day('2026-10-15', 800), day('2026-11-15', 790), day('2026-12-15', 780)]
  const plan = P.goalPlan(weight, reads, { now: NOW })
  eq(plan.agg, 'latest', 'the latest reading')
  ok(!plan.whole, 'kg at scale 1 is not whole')
  eq(plan.baseline, 82, 'the reading on the start day')
  eq(plan.current, 78, 'now 78')
  eq(plan.points, [{ x: 0, y: 82 }, { x: 92, y: 75 }], 'the line down')
  eq(plan.pace.state, 'behind', 'behind the line')
  ok(near(plan.pace.behindBy, 78 - (82 - (7 * 77) / 92)), 'by 1.86 kg')
  const fig = goalFigureWords(weight)
  eq(P.paceNote(plan, fig, '3 kg to lose', NOW), `3 kg to lose, 1.9 kg behind the pace for ${md(2026, 12, 31)}.`, 'the head')
  eq(P.paceRows(plan, fig, NOW), [{ title: 'At this rate', value: `77.3 kg by ${md(2026, 12, 31)}` }, { title: 'To get there', value: '1.4 kg a week' }], 'the rows')
  eq(P.paceMark(plan), null, 'no mark: a goal coming down draws no bar')
  const hero = heroModel(weight, reads, { now: NOW })
  eq(hero.note, `3.0 kg to lose, 1.9 kg behind the pace for ${md(2026, 12, 31)}.`, 'heroModel says it')
  // startValue names the start figure.
  const named = numberTracker({ ...weight.value.goal, startValue: 850 }, { name: 'Weight', unit: 'kg', scale: 1 })
  eq(P.goalPlan(named, reads, { now: NOW }).baseline, 85, 'startValue wins')
  // No reading on or before the start: the first after it starts the line.
  const late = P.goalPlan(weight, reads.slice(1), { now: NOW })
  eq([late.originDay, late.baseline], ['2026-10-15', 80], 'the first reading starts it')
})

group('the head: mark and note', () => {
  const t = numberTracker(booksGoal())
  const hero = heroModel(t, BOOK_DAYS, { now: NOW })
  eq(hero.note, `1 books to go, on pace for ${md(2026, 12, 31)}.`, 'on pace')
  ok(near(hero.progress.mark, 22 / 24), 'the mark where the line stands, as a whole count (22.86 is 22)')
  const open = heroModel(numberTracker(booksGoal({ deadline: undefined })), BOOK_DAYS, { now: NOW })
  eq(open.note, '1 books to go.', 'no date: the note as before')
  ok(!('mark' in open.progress), 'and no mark')
  const s = goalPlanSections(t, BOOK_DAYS, { now: NOW })
  eq(s.pace, { meta: '', line: '', rows: [{ title: 'To get there', value: '1 books in 15 days' }] }, 'Pace: on pace with a rate that falls short, no At this rate; the head says the rest')
})

group('a challenge’s pace', () => {
  const fig = (n, o = {}) => `${Math.round(n * 10 ** (o.places ?? 1)) / 10 ** (o.places ?? 1)} km`
  const base = { target: 400, startDay: '2026-12-01', endDay: '2026-12-31', now: NOW, fig }
  eq(P.challengePaceWords({ ...base, current: 300 }), 'On pace, 547.1 km at this rate.', 'on pace, with a projection')
  eq(P.challengePaceWords({ ...base, current: 150 }), 'Behind the pace, 16.7 km a day gets you there.', 'behind, with the rate')
  eq(P.challengePaceWords({ ...base, current: 150, reaches: '400 km' }), 'Behind the pace, 16.7 km a day reaches 400 km.', 'with the target named')
  eq(P.challengePaceWords({ ...base, current: 390, now: new Date('2026-12-31T12:00:00Z') }), 'On pace, 10 km today gets you there.', 'the last day: what is left today')
  eq(P.challengePaceWords({ ...base, current: 400 }), '', 'met: nothing')
  eq(P.challengePaceWords({ ...base, current: 10, now: new Date('2026-11-20T12:00:00Z') }), '', 'not started: nothing')
  eq(P.challengePaceWords({ ...base, current: 30, startDay: '2026-12-16' }), '', 'on pace too soon for a projection: nothing')
})

group('the goal form: a date and checkpoints round trip', () => {
  const ctx = { type: 'reach', substrate: 'number', inputMethod: 'value', scale: 0 }
  const goal = booksGoal()
  const form = goalFormFrom(goal, ctx)
  eq(form.deadline, '2026-12-31', 'the date as a day')
  eq(form.startDate, '2026-01-01', 'the start as a day')
  eq(form.checkpoints.map((c) => [c.value, c.date, c.name]), [['10', '2026-06-30', ''], ['20', '', 'Almost there']], 'the rows')
  ok(formBuilds(form, ctx), 'a total in all offers them')
  const back = goalFromForm(form, ctx, goal)
  eq(back.deadline, goal.deadline, 'the date back')
  eq(back.startDate, goal.startDate, 'the start back')
  eq(back.checkpoints, goal.checkpoints, 'the checkpoints back')
  // Ordered on save, a blank one dropped, a name clamped, dates only with the goal's.
  const edited = { ...form, deadline: '', checkpoints: [{ value: '15', date: '2026-08-01', name: 'x'.repeat(80) }, { value: '' }, { value: '5', date: '', name: ' First ' }] }
  const g2 = goalFromForm(edited, ctx, goal)
  eq(g2.deadline, undefined, 'no date')
  eq(g2.checkpoints, [{ value: 5, name: 'First' }, { value: 15, date: '2026-08-01T12:00:00.000Z', name: 'x'.repeat(CHECKPOINT_NAME_MAX) }], 'ordered, a date kept without the goal’s, clamped')
  eq(g2.startDate, goal.startDate, 'checkpoints alone keep the start')
  const g3 = goalFromForm({ ...form, deadline: '', checkpoints: [] }, ctx, goal)
  ok(!('startDate' in g3) && !('checkpoints' in g3), 'neither: no start')
  // A weekly total takes neither.
  const weekly = { ...form, sumPeriod: 'week' }
  ok(!formBuilds(weekly, ctx), 'a weekly total offers neither')
  const g4 = goalFromForm(weekly, ctx, goal)
  ok(!('deadline' in g4) && !('checkpoints' in g4) && !('startDate' in g4), 'and keeps neither')
  // Coming down: largest first.
  const down = goalFromForm({ ...goalFormFrom({ type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 70 }, ctx), checkpoints: [{ value: '78' }, { value: '74' }, { value: '80' }] }, ctx)
  eq(down.checkpoints.map((c) => c.value), [80, 78, 74], 'largest first coming down')
  // A count is whole.
  const count = goalFromForm({ targetValue: '30', checkpoints: [{ value: '10.7' }] }, { type: 'reach', substrate: 'list', inputMethod: 'note' })
  eq(count.checkpoints, [{ value: 10 }], 'a count floors')
  // What the editor marks, and where Add starts.
  eq(checkpointIssues({ targetValue: '24', deadline: '2026-12-31', startDate: '2026-01-01', checkpoints: [{ value: '24' }, { value: '10', date: '2027-01-02' }, { value: '12', date: '2026-12-01' }, { value: '' }] }, ctx, { now: NOW }), ['past', 'late', '', ''], 'past, late, fine, blank')
  eq(checkpointIssues({ targetValue: '24', deadline: '2026-12-31', checkpoints: [{ value: '12', date: '2026-12-01' }] }, ctx, { now: NOW }), ['early'], 'a new plan starts today: a date before it is early')
  eq(checkpointIssues({ targetValue: '24', startDate: '2026-01-01', checkpoints: [{ value: '12', date: '2026-06-01' }, { value: '10', date: '2026-08-01' }] }, ctx, { now: NOW, detail: true }), [{ issue: '' }, { issue: 'order', prior: 12 }], 'a later date has to pass an earlier one')
  eq(checkpointIssues({ targetValue: '70', direction: 'decrease', checkpoints: [{ value: '69' }, { value: '72' }] }, ctx), ['past', ''], 'past coming down')
  eq(nextCheckpoint({ targetValue: '24', checkpoints: [] }, ctx).value, '12', 'halfway from nothing')
  eq(nextCheckpoint({ targetValue: '24', checkpoints: [{ value: '12' }] }, ctx).value, '18', 'halfway from the last')
  eq(nextCheckpoint({ targetValue: '70', direction: 'decrease', startValue: '80', checkpoints: [] }, ctx).value, '75', 'from the start coming down')
})

group('a measured goal: a checkpoint kept as read', () => {
  const shape = { substrate: 'number', inputMethod: 'value', unit: 'm', scale: 3, dimension: 'distance', unitOverride: 'mi' }
  const ctx = goalContext({ type: 'reach', substrate: 'number', inputMethod: 'value', scale: 3, unit: 'm', spec: shape })
  ok(ctx.measured, 'a measured context')
  const goal = { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 400000000, checkpoints: [{ value: 123456789 }] }
  const form = goalFormFrom(goal, ctx)
  const back = goalFromForm(form, ctx, goal)
  eq(back.checkpoints, goal.checkpoints, 'untouched, the stored figure stays')
  const typed = goalFromForm({ ...form, checkpoints: [{ ...form.checkpoints[0], value: '100' }] }, ctx, goal)
  ok(near(typed.checkpoints[0].value, 160934400, 1), 'typed in miles, stored in metres')
})

group('the figure movers carry checkpoints', () => {
  const g = { type: 'reach', aggregation: 'sum', targetValue: 240, startValue: 10, checkpoints: [{ value: 100, name: 'a' }, { value: 200 }] }
  eq(rescaleGoal(g, 1, 2), { ...g, targetValue: 2400, startValue: 100, checkpoints: [{ value: 1000, name: 'a' }, { value: 2000 }] }, 'a scale change moves them all')
  const same = P.mapGoalFigures(g, (v) => v)
  ok(same === g, 'nothing moved: the same goal')
  eq(P.mapGoalFigures(g, () => null), g, 'null leaves a figure')
})

group('Save and Next stop on a marked checkpoint', () => {
  const draft = { name: 'Books', icon: '📚', substrate: 'number', inputMethod: 'value', config: { unit: 'books', scale: 0 }, goal: booksGoal({ checkpoints: [{ value: 30 }] }) }
  eq(P.checkpointProblem(draft.goal), 'past', 'at or past the target')
  eq(createBlocker(draft), CHECKPOINT_BLOCKER, 'Create stops')
  eq(settingsBlocker(draft), 'Fix the marked checkpoint to save', 'Save stops')
  eq(stepBlocker('details', draft), '', 'Details does not')
  eq(stepBlocker('goal', draft), CHECKPOINT_BLOCKER, 'the goal step does')
  eq(P.checkpointProblem(booksGoal({ checkpoints: [{ value: 5, date: iso('2027-01-03') }] })), 'late', 'after the date')
  eq(P.checkpointProblem(booksGoal()), '', 'fine')
})

group('the goal’s words end with its date', () => {
  eq(goalRowWords(numberTracker(booksGoal()), { now: NOW }), `24 books in all by ${md(2026, 12, 31)}`, 'the Goal row')
  eq(goalRowWords(numberTracker(booksGoal({ deadline: undefined })), { now: NOW }), '24 books in all', 'none without one')
  eq(goalLineFor(booksGoal(), { substrate: 'number', inputMethod: 'value', unit: 'books', scale: 0 }, { now: NOW }), `24 books in all by ${md(2026, 12, 31)}`, 'the settings card’s line')
  eq(goalLineFor({ type: 'reach', basis: 'count', targetValue: 30, deadline: iso('2026-12-31') }, { substrate: 'list', inputMethod: 'note' }, { now: NOW }), `30 notes in all by ${md(2026, 12, 31)}`, 'a count’s, in its own nouns')
  eq(goalRowWords(numberTracker({ type: 'reach', aggregation: 'sum', targetValue: 20, scope: 'current', period: 'week', deadline: iso('2026-12-31') }), { now: NOW }), '20 books a week', 'a weekly total never names one')
  // Another year's date says its year, whatever today is.
  const later = new Date('2027-01-02T12:00:00Z')
  const said = P.dayText('2026-12-31', later)
  ok(/2026/.test(said), 'the year is in the date')
  eq(goalRowWords(numberTracker(booksGoal()), { now: later }), `24 books in all by ${said}`, 'the Goal row reads the clock it is given')
  eq(goalLineFor(booksGoal(), { substrate: 'number', inputMethod: 'value', unit: 'books', scale: 0 }, { now: later }), `24 books in all by ${said}`, 'and so does the settings card')
  ok(specLine(numberTracker(booksGoal()), { now: later }).endsWith(`goal 24 books in all by ${said}`), 'and the spec line')
  // Counting from its start with no start of its own: from the tracker's, on both.
  const open = numberTracker(booksGoal({ countFrom: 'start', startDate: undefined }), { createdAt: '2025-06-01T09:00:00Z' })
  const both = `24 books from ${P.dayText('2025-06-01', NOW)} to ${md(2026, 12, 31)}`
  eq(goalRowWords(open, { now: NOW }), both, 'the Goal row: from the day it was made')
  eq(goalLineFor(open.value.goal, { substrate: 'number', inputMethod: 'value', unit: 'books', scale: 0, createdAt: open.value.createdAt }, { now: NOW }), both, 'the settings card says the same')
})

group('a day that is none has no words and no pace', () => {
  const bad = '2026-13-45T12:00:00Z'
  const plan = P.goalPlan(numberTracker(booksGoal({ deadline: bad })), BOOK_DAYS, { now: NOW })
  eq([plan?.points, plan?.t, plan?.pace], [[], 0, null], 'a plan ending on one draws no line and has no pace')
  eq(P.paceRows({ pace: { state: 'met' }, reachedOn: 'junk' }, String, NOW), [], 'reached on one: no row')
  const c = { current: 150, target: 400, startDay: '2026-12-01', fig: Object.assign((n) => `${n} km`, { amount: (n) => n }), now: NOW }
  eq(P.challengePaceWords({ ...c, endDay: '2026-13-45' }), '', 'a challenge ending on one says nothing')
  eq(P.challengePaceWords({ ...c, startDay: '2026-00-01', endDay: '2026-12-31' }), '', 'nor one starting on one')
  const words = [
    goalRowWords(numberTracker(booksGoal({ deadline: bad })), { now: NOW }),
    goalRowWords(numberTracker(booksGoal({ countFrom: 'start', startDate: bad })), { now: NOW }),
    goalRowWords(numberTracker(booksGoal({ countFrom: 'start', startDate: bad, deadline: undefined })), { now: NOW }),
    goalWords(numberTracker(booksGoal({ countFrom: 'start', startDate: bad })), undefined, { now: NOW }),
  ]
  ok(words.every((w) => !/(by|from|to|since) *($|to|·)/.test(w) && !/NaN|Invalid/.test(w)), `the goal's words leave it out: ${JSON.stringify(words)}`)
  const head = heroModel(numberTracker(booksGoal({ countFrom: 'start', startDate: bad })), BOOK_DAYS, { now: NOW }).label
  eq(head, 'So far', 'the head too')
})

group('the lexicon’s #checkpoint', () => {
  const root = fileURLToPath(new URL('..', import.meta.url))
  for (const s of ['number', 'time', 'list', 'dataset', 'game']) {
    const lex = JSON.parse(readFileSync(`${root}lexicons/app.ethogram.${s}.json`, 'utf8'))
    const goal = lex.defs.goal.properties
    eq(goal.checkpoints?.maxLength, P.MAX_CHECKPOINTS, `${s}: at most ${P.MAX_CHECKPOINTS}`)
    eq(goal.startDate?.format, 'datetime', `${s}: startDate`)
    eq(lex.defs.checkpoint?.properties?.name?.maxGraphemes, CHECKPOINT_NAME_MAX, `${s}: a name's length`)
    eq(lex.defs.checkpoint?.required, ['value'], `${s}: a figure required`)
  }
  const ch = JSON.parse(readFileSync(`${root}lexicons/app.ethogram.challenge.json`, 'utf8'))
  ok(!ch.defs.goal?.properties?.checkpoints, 'a challenge’s goal has none')
})

/* ---- the follow-up: counting from the start, Start again, pace elsewhere ---- */

// A journal, a form of pages read and a practice clock, each a goal that
// builds, for counting from the start (countFrom: 'start').
const journalOf = (goal) => ({ uri: 'at://did:plc:me/app.ethogram.list/j', substrate: 'list', value: { name: 'Sketches', inputMethod: 'note', createdAt: '2026-10-20T10:00:00Z', goal } })
const NOTES = ['2026-10-25', '2026-10-28', '2026-11-02', '2026-11-05', '2026-12-01'].map((d) => ({ value: { date: d, value: 1 } }))
const pagesOf = (goal, over = {}) => ({
  uri: 'at://did:plc:me/app.ethogram.dataset/d',
  substrate: 'dataset',
  value: { name: 'Reading', createdAt: '2026-01-01T10:00:00Z', fields: [{ key: 'pages', label: 'Pages', type: 'number', unit: 'pages', scale: 0 }, { key: 'title', label: 'Title', type: 'text' }], goal, ...over },
})
const PAGE_ROWS = [['2026-02-01', 100], ['2026-05-01', 50], ['2026-07-01', 60], ['2026-09-01', 40]].map(([d, p]) => ({ value: { date: d, fields: [{ key: 'pages', value: p }] } }))
const clockOf = (goal) => ({ uri: 'at://did:plc:me/app.ethogram.time/c', substrate: 'time', value: { name: 'Practice', inputMethod: 'clock', createdAt: '2026-01-01T10:00:00Z', goal } })
const SESSIONS = [['2026-03-01', 3600], ['2026-06-30', 1800], ['2026-07-01', 1800], ['2026-07-01', 600], ['2026-12-01', 3600]].map(([d, s]) => ({ value: { date: d, value: s, startedAt: `${d}T10:00:00Z` } }))
// Entries up to and including a day (a plan read on that day sees no later ones).
const upTo = (list, d) => list.filter((e) => e.value.date <= d)

group('countFrom: the day a goal counts from', () => {
  const sum = { type: 'reach', aggregation: 'sum', targetValue: 24, countFrom: 'start', startDate: dayStamp('2026-03-01') }
  eq(countFromDay(sum), '2026-03-01', 'a total counting from its start: startDate’s day')
  eq(countFromDay({ ...sum, countFrom: 'all' }), '', '‘all’ counts everything')
  eq(countFromDay({ ...sum, countFrom: undefined }), '', 'absent counts everything')
  eq(countFromDay({ ...sum, aggregation: 'latest' }), '', 'never a latest reading')
  eq(countFromDay({ ...sum, aggregation: 'mean' }), '', 'never an average')
  eq(countFromDay({ ...sum, scope: 'current', period: 'week' }), '', 'never a total over a period (its period windows it)')
  eq(countFromDay({ type: 'streak', countFrom: 'start', startDate: dayStamp('2026-03-01') }, 'sum'), '', 'never a streak')
  eq(countFromDay(null), '', 'no goal: nothing')
  const count = { type: 'reach', basis: 'count', targetValue: 30, countFrom: 'start', startDate: dayStamp('2026-11-01') }
  eq(countFromDay(count, 'sum'), '2026-11-01', 'a count sums: its start’s day')
  eq(countFromDay(count), '', 'read as its stored aggregation (none: a reading), a count needs the caller’s sum')
  eq(countFromDay({ ...sum, startDate: undefined }, 'sum', numberTracker({})), '2025-06-01', 'no startDate: the tracker’s createdAt day')
  eq(countFromDay({ ...sum, startDate: undefined }, 'sum'), '', 'no startDate and no tracker: nothing')
  eq(countFromDay({ ...sum, startDate: '2026-05-31T23:00:00.000Z' }), '2026-06-01', 'an older local-midnight start reads as its own day')
})

group('countFrom: the engine counts only from that day', () => {
  // Books: 3 in 2025, 20 in 2026 to 10 Dec.
  const books = (over) => numberTracker(booksGoal({ countFrom: 'start', ...over }))
  eq(deriveGoalStatus(books(), BOOK_DAYS, { now: NOW }).current, 20, 'a number total: 2026’s 20, not 2025’s 3')
  eq(deriveGoalStatus(books({ countFrom: 'all' }), BOOK_DAYS, { now: NOW }).current, 23, '‘all’: every book')
  eq(deriveGoalStatus(books({ countFrom: undefined }), BOOK_DAYS, { now: NOW }).current, 23, 'absent: every book')
  eq(deriveGoalStatus(books({ startDate: undefined }), BOOK_DAYS, { now: NOW }).current, 23, 'no startDate: from createdAt, which is before them all')
  // A journal: 5 notes, 3 of them from 1 Nov.
  const jg = { type: 'reach', basis: 'count', targetValue: 10, countFrom: 'start', startDate: dayStamp('2026-11-01'), deadline: dayStamp('2026-12-31') }
  eq(deriveGoalStatus(journalOf(jg), NOTES, { now: NOW }).current, 3, 'a list count: the 3 notes from 1 Nov')
  eq(deriveGoalStatus(journalOf({ ...jg, countFrom: undefined }), NOTES, { now: NOW }).current, 5, 'counting everything: 5')
  eq(deriveGoalStatus(journalOf({ ...jg, startDate: undefined }), [{ value: { date: '2026-10-19', value: 1 } }, ...NOTES], { now: NOW }).current, 5, 'no startDate: from createdAt (20 Oct), the 19th left out')
  eq(goalSeriesDays(journalOf(jg), NOTES)?.days, [{ date: '2026-11-02', value: 1 }, { date: '2026-11-05', value: 1 }, { date: '2026-12-01', value: 1 }], 'the series starts on that day')
  // A form: 4 rows, 250 pages; from 1 Jun, 2 rows and 100 pages.
  const rowsGoal = { type: 'reach', basis: 'count', targetValue: 10, countFrom: 'start', startDate: dayStamp('2026-06-01'), deadline: dayStamp('2026-12-31') }
  eq(deriveGoalStatus(pagesOf(rowsGoal), PAGE_ROWS, { now: NOW }).current, 2, 'a dataset row count: 2 rows from 1 Jun')
  eq(deriveGoalStatus(pagesOf({ ...rowsGoal, countFrom: 'all' }), PAGE_ROWS, { now: NOW }).current, 4, 'every row: 4')
  const fieldGoal = { type: 'reach', basis: 'field', key: 'pages', aggregation: 'sum', targetValue: 500, countFrom: 'start', startDate: dayStamp('2026-06-01'), deadline: dayStamp('2026-12-31') }
  eq(deriveGoalStatus(pagesOf(fieldGoal), PAGE_ROWS, { now: NOW }).current, 100, 'a dataset field total: 100 pages from 1 Jun')
  eq(deriveGoalStatus(pagesOf({ ...fieldGoal, countFrom: undefined }), PAGE_ROWS, { now: NOW }).current, 250, 'every page: 250')
  // A clock: 3h 10m in all, 1h 40m from 1 Jul (the 30 Jun session left out).
  const timeGoal = { type: 'reach', aggregation: 'sum', targetValue: 36000, countFrom: 'start', startDate: dayStamp('2026-07-01'), deadline: dayStamp('2026-12-31') }
  eq(deriveGoalStatus(clockOf(timeGoal), SESSIONS, { now: NOW }).current, 6000, 'a time total: 6000 s from 1 Jul')
  eq(deriveGoalStatus(clockOf({ ...timeGoal, countFrom: undefined }), SESSIONS, { now: NOW }).current, 11400, 'every session: 11400 s')
  eq(goalSeriesDays(clockOf(timeGoal), SESSIONS)?.days, [{ date: '2026-07-01', value: 2400 }, { date: '2026-12-01', value: 3600 }], 'a day’s sessions summed, from 1 Jul')
  // A latest reading ignores it: the reading is the reading.
  const weight = numberTracker({ type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 750, countFrom: 'start', startDate: dayStamp('2026-10-01'), deadline: dayStamp('2026-12-31') }, { unit: 'kg', scale: 1 })
  eq(deriveGoalStatus(weight, [day('2026-09-28', 820)], { now: NOW }).current, 82, 'a reading before the start still reads')
})

group('countFrom: the plan, the head and the words', () => {
  const t = numberTracker(booksGoal({ countFrom: 'start' }))
  const plan = P.goalPlan(t, BOOK_DAYS, { now: NOW })
  eq(plan.countFrom, '2026-01-01', 'the plan knows the day')
  eq(plan.startDay, '2026-01-01', 'and starts on it')
  eq(plan.baseline, 0, 'from nothing: the books before it count for nothing')
  eq(plan.current, 20, '20 since 1 Jan')
  eq(plan.points, [{ x: 0, y: 0 }, { x: 181, y: 10 }, { x: 365, y: 24 }], 'the line from 0')
  eq([plan.pace.state, plan.pace.behindBy], ['behind', 2], '20 against the line’s 22: 2 behind')
  const created = P.goalPlan(numberTracker(booksGoal({ countFrom: 'start', startDate: undefined, checkpoints: undefined })), BOOK_DAYS, { now: NOW })
  eq([created.countFrom, created.startDay, created.baseline], ['2025-06-01', '2025-06-01', 0], 'no startDate: createdAt is its day and its start')
  const jp = P.goalPlan(journalOf({ type: 'reach', basis: 'count', targetValue: 10, countFrom: 'start', startDate: dayStamp('2026-11-01'), deadline: dayStamp('2026-12-31') }), NOTES, { now: NOW })
  eq([jp.startDay, jp.baseline, jp.current], ['2026-11-01', 0, 3], 'a count’s plan from its day: 3 notes since')
  const tp = P.goalPlan(clockOf({ type: 'reach', aggregation: 'sum', targetValue: 36000, countFrom: 'start', startDate: dayStamp('2026-07-01'), deadline: dayStamp('2026-12-31') }), SESSIONS, { now: NOW })
  eq([tp.startDay, tp.baseline, tp.current], ['2026-07-01', 0, 6000], 'a clock’s plan from its day')
  // The head says from when, not "So far".
  const hero = heroModel(t, BOOK_DAYS, { now: NOW })
  eq(hero.label, `Since ${md(2026, 1, 1)}`, 'the head’s label: Since 1 Jan')
  eq([hero.value, hero.unit], ['20', 'of 24 books'], 'and its figure since then')
  eq(hero.note, `4 books to go, 2 books behind the pace for ${md(2026, 12, 31)}.`, 'its note counts from then')
  eq(heroModel(numberTracker(booksGoal()), BOOK_DAYS, { now: NOW }).label, 'So far', 'counting everything: So far')
  eq(heroModel(numberTracker(booksGoal({ countFrom: 'all' })), BOOK_DAYS, { now: NOW }).label, 'So far', '‘all’: So far')
  const plain = numberTracker({ type: 'reach', aggregation: 'sum', targetValue: 30, countFrom: 'start', startDate: dayStamp('2025-01-01') })
  eq(heroModel(plain, [day('2025-12-15', 5), day('2026-12-15', 1)], { now: NOW }).label, `Since ${P.dayText('2025-01-01', NOW)}`, 'another year’s day says its year')
  eq(heroModel(numberTracker({ type: 'reach', aggregation: 'sum', targetValue: 3, scope: 'current', period: 'week', countFrom: 'start', startDate: dayStamp('2026-01-01') }), [day('2026-12-15', 1)], { now: NOW }).label, 'This week', 'a weekly total keeps its period’s label')
  const latest = numberTracker({ type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 750, countFrom: 'start', startDate: dayStamp('2026-10-01'), deadline: dayStamp('2026-12-31') }, { unit: 'kg', scale: 1 })
  eq(heroModel(latest, [day('2026-12-15', 780)], { now: NOW }).label, 'Latest', 'a reading keeps Latest')
  // The goal's words say the span (goalText.js#goalSpan), read on the clock it is given.
  eq(goalRowWords(t, { now: NOW }), `24 books from ${P.dayText('2026-01-01', NOW)} to ${P.dayText('2026-12-31', NOW)}`, 'the Goal row: from 1 Jan to 31 Dec, no "in all"')
  eq(goalRowWords(numberTracker(booksGoal({ countFrom: 'start', deadline: undefined })), { now: NOW }), `24 books since ${P.dayText('2026-01-01', NOW)}`, 'checkpoints alone: since 1 Jan')
  eq(goalRowWords(numberTracker(booksGoal({ countFrom: 'all' })), { now: NOW }), `24 books in all by ${P.dayText('2026-12-31', NOW)}`, '‘all’ reads as before')
  const shape = { substrate: 'number', inputMethod: 'value', unit: 'books', scale: 0 }
  eq(goalLineFor(booksGoal({ countFrom: 'start' }), shape, { now: NOW }), `24 books from ${P.dayText('2026-01-01', NOW)} to ${P.dayText('2026-12-31', NOW)}`, 'the settings card’s line')
  eq(goalLineFor({ type: 'reach', aggregation: 'sum', targetValue: 24, countFrom: 'start', startDate: dayStamp('2026-01-01'), checkpoints: [{ value: 10 }] }, shape, { now: NOW }), `24 books since ${P.dayText('2026-01-01', NOW)}`, 'the line with checkpoints alone')
  eq(goalLineFor({ type: 'reach', basis: 'count', targetValue: 30, countFrom: 'start', startDate: dayStamp('2026-11-01'), deadline: dayStamp('2026-12-31') }, { substrate: 'list', inputMethod: 'note' }, { now: NOW }), `30 notes from ${P.dayText('2026-11-01', NOW)} to ${P.dayText('2026-12-31', NOW)}`, 'a count’s, in its nouns')
  eq(goalRowWords(journalOf({ type: 'reach', basis: 'count', targetValue: 30, countFrom: 'start', startDate: dayStamp('2026-11-01'), deadline: dayStamp('2026-12-31') }), { now: NOW }), `30 notes from ${P.dayText('2026-11-01', NOW)} to ${P.dayText('2026-12-31', NOW)}`, 'and its Goal row')
})

group('Start again: restartedGoal moves the plan', () => {
  const t = numberTracker(booksGoal())
  const jan3 = new Date('2027-01-03T12:00:00Z')
  const renewed = P.restartedGoal(t, { now: jan3 })
  eq(renewed.startDate, '2027-01-01T12:00:00.000Z', 'gone by 3 days ago: it starts the day after its date')
  eq(renewed.deadline, '2027-12-31T12:00:00.000Z', '12 whole months: to 31 Dec')
  eq(renewed.checkpoints, [{ value: 10, date: '2027-06-30T12:00:00.000Z' }, { value: 20, name: 'Almost there' }], '30 Jun stays 30 Jun; an undated one stays as it is')
  eq([renewed.type, renewed.aggregation, renewed.targetValue], ['reach', 'sum', 24], 'the goal itself kept')
  ok(!('countFrom' in renewed), 'no countFrom asked: none added')
  const stamps = [renewed.startDate, renewed.deadline, renewed.checkpoints[0].date]
  ok(stamps.every((s) => /T12:00:00\.000Z$/.test(s)), 'every date a day stamp, noon UTC')
  ok(stamps.every((s) => dayStamp(stampDay(s)) === s), 'each stamp reads back as itself')
  // An older goal dated at local midnight starts again the same way.
  const older = numberTracker(booksGoal({ deadline: '2026-12-31T00:00:00.000Z', startDate: '2026-01-01T00:00:00.000Z', checkpoints: [{ value: 10, date: '2026-06-29T23:00:00.000Z' }] }))
  eq(P.restartedGoal(older, { now: jan3 }), { ...renewed, checkpoints: [renewed.checkpoints[0]] }, 'local-midnight dates read as their days')
  // Exactly 31 days on, still from the day after; 32, from today.
  eq(P.restartedGoal(t, { now: new Date('2027-02-01T12:00:00Z') }).startDate, '2027-01-01T12:00:00.000Z', '31 days after its date: still the day after')
  const late = P.restartedGoal(t, { now: new Date('2027-02-10T12:00:00Z') })
  eq([late.startDate, late.deadline], ['2027-02-10T12:00:00.000Z', '2028-02-09T12:00:00.000Z'], 'more than a month gone: from today, its 12 months kept')
  eq(late.checkpoints[0].date, '2027-08-09T12:00:00.000Z', 'its checkpoint 6 months on from the new start')
  // Its date still ahead: from today.
  const ahead = P.restartedGoal(t, { now: NOW })
  eq([ahead.startDate, ahead.deadline, ahead.checkpoints[0].date], ['2026-12-17T12:00:00.000Z', '2027-12-16T12:00:00.000Z', '2027-06-16T12:00:00.000Z'], 'not gone by: from today, whole months kept')
  // A month's plan keeps to the month: February's renewed runs to 31 Mar.
  const feb = numberTracker({ type: 'reach', aggregation: 'sum', targetValue: 10, startDate: dayStamp('2026-02-01'), deadline: dayStamp('2026-02-28'), checkpoints: [{ value: 5, date: dayStamp('2026-02-14') }] })
  const mar = P.restartedGoal(feb, { now: new Date('2026-03-02T12:00:00Z') })
  eq([mar.startDate, mar.deadline], ['2026-03-01T12:00:00.000Z', '2026-03-31T12:00:00.000Z'], '1 to 28 Feb renewed: 1 to 31 Mar, the month’s last day')
  eq(mar.checkpoints[0].date, '2026-03-14T12:00:00.000Z', 'a checkpoint 13 days in moves by days (28)')
  // A span of no whole months moves by days: 1 Jan to 15 Mar is 73 days.
  const spring = numberTracker(booksGoal({ deadline: dayStamp('2026-03-15'), checkpoints: [{ value: 10, date: dayStamp('2026-02-10') }] }))
  const s2 = P.restartedGoal(spring, { now: new Date('2026-03-20T12:00:00Z') })
  eq([s2.startDate, s2.deadline, s2.checkpoints[0].date], ['2026-03-16T12:00:00.000Z', '2026-05-28T12:00:00.000Z', '2026-04-25T12:00:00.000Z'], 'from 16 Mar, everything 74 days on')
  // A checkpoint moved by days stays on or before a date moved by months.
  const jan = numberTracker({ type: 'reach', aggregation: 'sum', targetValue: 10, startDate: dayStamp('2027-01-01'), deadline: dayStamp('2027-01-31'), checkpoints: [{ value: 8, date: dayStamp('2027-01-30') }] })
  const febJ = P.restartedGoal(jan, { now: new Date('2027-02-01T12:00:00Z') })
  eq([febJ.deadline, febJ.checkpoints[0].date], ['2027-02-28T12:00:00.000Z', '2027-02-28T12:00:00.000Z'], 'January renewed for February: 30 Jan lands on 28 Feb, not 2 Mar')
  eq(P.checkpointProblem({ ...febJ, type: 'reach' }, { startDay: '2027-02-01' }), '', 'so the stored goal stays valid')
  ok(P.checkpointProblem({ ...febJ, checkpoints: [{ value: 8, date: dayStamp('2027-03-02') }] }, { startDay: '2027-02-01' }) !== '', 'where 2 Mar would have been marked')
  // From the day after, a short plan would end already gone: from today.
  const week = numberTracker({ type: 'reach', aggregation: 'sum', targetValue: 5, deadline: dayStamp('2026-12-05'), startDate: dayStamp('2026-11-30') })
  const w2 = P.restartedGoal(week, { now: NOW })
  eq([w2.startDate, w2.deadline], ['2026-12-17T12:00:00.000Z', '2026-12-22T12:00:00.000Z'], '30 Nov to 5 Dec renewed on the 17th: 17 to 22 Dec')
})

group('Start again: what it counts, and a goal with no plan', () => {
  const jan3 = new Date('2027-01-03T12:00:00Z')
  eq(P.restartedGoal(numberTracker(booksGoal()), { now: jan3, countFrom: 'start' }).countFrom, 'start', 'a total counts from the new start')
  const notes = journalOf({ type: 'reach', basis: 'count', targetValue: 30, deadline: dayStamp('2026-12-31'), startDate: dayStamp('2026-11-01') })
  const n2 = P.restartedGoal(notes, { now: jan3, countFrom: 'start' })
  eq([n2.startDate, n2.deadline, n2.countFrom], ['2027-01-01T12:00:00.000Z', '2027-02-28T12:00:00.000Z', 'start'], 'a count (it sums) too, 2 whole months on: to 28 Feb')
  const weight = numberTracker({ type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 750, deadline: dayStamp('2026-12-31'), startDate: dayStamp('2026-10-01') }, { unit: 'kg', scale: 1 })
  const w2 = P.restartedGoal(weight, { now: jan3, countFrom: 'start' })
  ok(!('countFrom' in w2), 'a reading never counts from anything')
  eq([w2.startDate, w2.deadline], ['2027-01-01T12:00:00.000Z', '2027-03-31T12:00:00.000Z'], 'its 3 months kept')
  eq(P.restartedGoal(numberTracker(booksGoal({ countFrom: 'start' })), { now: jan3 }).countFrom, 'start', 'none asked: it keeps how it counted')
  const bare = numberTracker({ type: 'reach', aggregation: 'sum', targetValue: 24 })
  ok(P.restartedGoal(bare, { now: jan3 }) === bare.value.goal, 'no plan: the same goal back')
  const weekly = numberTracker({ type: 'reach', aggregation: 'sum', targetValue: 24, scope: 'current', period: 'week', deadline: dayStamp('2026-12-31') })
  ok(P.restartedGoal(weekly, { now: jan3 }) === weekly.value.goal, 'a weekly total takes no plan: the same goal back')
  const streak = numberTracker({ type: 'streak', cadence: { frequency: 'daily' } })
  ok(P.restartedGoal(streak, { now: jan3 }) === streak.value.goal, 'a streak: the same goal back')
})

group('Start again and Add a checkpoint: when the page offers them', () => {
  eq(P.canStartAgain(null), false, 'no plan: no')
  eq(P.canStartAgain({ deadlineDay: null, agg: 'sum', met: true, pace: null }), false, 'no date: no')
  eq(P.canStartAgain({ deadlineDay: '2026-12-31', agg: 'latest', met: false, pace: { state: 'past', short: 1 } }), true, 'past its date: yes, a reading too')
  eq(P.canStartAgain({ deadlineDay: '2026-12-31', agg: 'sum', met: true, pace: { state: 'met' } }), true, 'a total met with a date: yes')
  eq(P.canStartAgain({ deadlineDay: '2026-12-31', agg: 'latest', met: true, pace: { state: 'met' } }), false, 'a reading met: no')
  eq(P.canStartAgain({ deadlineDay: '2026-12-31', agg: 'sum', met: false, pace: { state: 'on' } }), false, 'running: no')
  const t = numberTracker(booksGoal())
  const later = new Date('2027-01-05T12:00:00Z')
  const past = goalPlanSections(t, BOOK_DAYS, { now: later })
  eq([past.restart, past.addNext], [true, false], 'past the date: Start again, no Add')
  const met = [...BOOK_DAYS, day('2026-12-14', 2)]
  const done = goalPlanSections(t, met, { now: NOW })
  eq([done.restart, done.addNext], [true, false], 'a total met with its date ahead: Start again, no Add')
  const running = goalPlanSections(t, BOOK_DAYS, { now: NOW })
  eq([running.restart, running.addNext], [false, true], 'on the way, every checkpoint reached: Add, no Start again')
  const nextUp = goalPlanSections(numberTracker(booksGoal({ checkpoints: [{ value: 10 }, { value: 22 }] })), BOOK_DAYS.slice(0, 9), { now: NOW })
  eq([nextUp.restart, nextUp.addNext], [false, false], 'a checkpoint still ahead: neither')
  const fill = (n) => numberTracker(booksGoal({ checkpoints: Array.from({ length: n }, (_, i) => ({ value: i + 1 })) }))
  eq(goalPlanSections(fill(P.MAX_CHECKPOINTS), BOOK_DAYS, { now: NOW }).addNext, false, `${P.MAX_CHECKPOINTS} checkpoints: no room for another`)
  eq(goalPlanSections(fill(P.MAX_CHECKPOINTS - 1), BOOK_DAYS, { now: NOW }).addNext, true, `${P.MAX_CHECKPOINTS - 1}: room for one`)
  const weight = numberTracker({ type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 750, deadline: iso('2026-12-31'), startDate: iso('2026-10-01') }, { name: 'Weight', unit: 'kg', scale: 1 })
  const reached = goalPlanSections(weight, [day('2026-09-28', 820), day('2026-10-15', 800), day('2026-12-15', 745)], { now: NOW })
  eq([reached.restart, reached.addNext], [false, false], 'a reading met: neither')
  eq(reached.pace?.rows, [{ title: 'Reached', value: md(2026, 12, 15) }], 'its Pace says Reached')
  const undated = numberTracker(booksGoal({ deadline: undefined }))
  const u = goalPlanSections(undated, met, { now: NOW })
  eq([u.restart, u.addNext], [false, false], 'met without a date: neither')
  const gone = goalPlanSections(numberTracker(booksGoal({ deadline: undefined, checkpoints: [{ value: 10, date: dayStamp('2026-06-30') }] })), BOOK_DAYS, { now: NOW })
  eq([gone.pace, gone.restart, gone.addNext], [null, false, true], 'its only checkpoint gone by, reached: no Pace, Add the next')
})

group('the pace in a few words: paceShort, paceClause, paceReading', () => {
  const t = numberTracker(booksGoal())
  const fig = goalFigureWords(t)
  const few = BOOK_DAYS.slice(0, 7) // 3 + 6 × 2 = 15
  eq(P.paceShort(P.goalPlan(t, BOOK_DAYS, { now: NOW }), fig, NOW), 'on pace', 'on pace')
  eq(P.paceShort(P.goalPlan(t, few, { now: NOW }), fig, NOW), '7 books behind the pace', 'behind: 15 against the line’s 22')
  const later = new Date('2027-01-05T12:00:00Z')
  const past = P.goalPlan(t, BOOK_DAYS, { now: later })
  eq(P.paceShort(past, fig, later), `1 books to go, past ${P.dayText('2026-12-31', later)}`, 'past: what is left and the date')
  eq(P.paceShort(past, fig, later, { carriesFigure: true }), `past ${P.dayText('2026-12-31', later)}`, 'past, after the figure: the date alone')
  eq(P.paceShort(P.goalPlan(t, [...BOOK_DAYS, day('2026-12-14', 2)], { now: NOW }), fig, NOW), '', 'met: nothing')
  const undated = numberTracker(booksGoal({ deadline: undefined, checkpoints: [{ value: 10, date: dayStamp('2026-06-30') }] }))
  eq(P.paceShort(P.goalPlan(undated, BOOK_DAYS, { now: NOW }), fig, NOW), '', 'no pace (its end gone by): nothing')
  eq(P.paceShort(null, fig, NOW), '', 'no plan: nothing')
  const first = P.goalPlan(numberTracker(booksGoal({ startDate: iso('2026-12-17'), checkpoints: undefined })), few, { now: NOW })
  eq([first.t, P.paceShort(first, fig, NOW)], [0, ''], 'its first day: nothing, every plan is on pace')
  eq(P.paceShort({ pace: { state: 'behind', behindBy: 3 }, t: 0, whole: true, direction: 'increase', end: { day: '2026-12-31', value: 24, checkpoint: null } }, fig, NOW), '', 't < 1 says nothing, behind or not')
  const weight = numberTracker({ type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 750, deadline: iso('2026-12-31'), startDate: iso('2026-10-01') }, { name: 'Weight', unit: 'kg', scale: 1 })
  const wfig = goalFigureWords(weight)
  eq(P.paceShort({ pace: { state: 'behind', behindBy: 0.01 }, t: 5, whole: false, direction: 'decrease', end: { day: '2026-12-31', value: 75, checkpoint: null } }, wfig, NOW), 'on pace', 'behind by less than prints: on pace')
  const wpast = P.goalPlan(weight, [day('2026-09-28', 820), day('2026-12-15', 762)], { now: later })
  eq(P.paceShort(wpast, wfig, later), `1.2 kg to lose, past ${P.dayText('2026-12-31', later)}`, 'coming down: to lose')
  // The tracker's own: its figure and the pace.
  eq(paceReading(t, few, { now: NOW }), { figure: '15 of 24 books', pace: '7 books behind the pace' }, 'paceReading: the figure and the pace')
  eq(paceClause(t, few, { now: NOW }), '7 books behind the pace', 'paceClause: the pace alone')
  eq(paceReading(t, BOOK_DAYS, { now: later, carriesFigure: true }), { figure: '23 of 24 books', pace: `past ${P.dayText('2026-12-31', later)}` }, 'with the figure carried, past says the date')
  eq(paceReading(t, null, { now: NOW }), null, 'entries not loaded: null')
  eq(paceClause(t, null, { now: NOW }), '', 'and no words')
  eq(paceReading(numberTracker({ type: 'reach', aggregation: 'sum', targetValue: 24 }), BOOK_DAYS, { now: NOW }), null, 'no plan: null')
  eq(paceClause(numberTracker({ type: 'reach', aggregation: 'sum', targetValue: 24 }), BOOK_DAYS, { now: NOW }), '', 'and no words')
  const none = paceReading(weight, [], { now: NOW })
  ok(!none?.figure && !none?.pace, 'a reading goal with no reading: no figure, no words')
  eq(paceReading(journalOf({ type: 'reach', basis: 'count', targetValue: 10, countFrom: 'start', startDate: dayStamp('2026-11-01'), deadline: dayStamp('2026-12-31') }), NOTES, { now: NOW }), { figure: '3 of 10 notes', pace: '4 notes behind the pace' }, 'a journal counting from 1 Nov: its notes since')
})

group('planFigureSpec: the goal’s figure where Pace prints it', () => {
  eq(planFigureSpec(numberTracker(booksGoal())), null, 'a number goal: the head carries it')
  eq(planFigureSpec(journalOf({ type: 'reach', basis: 'count', targetValue: 30 })), null, 'no plan: none')
  const dated = { deadline: dayStamp('2026-12-31') }
  eq(planFigureSpec(journalOf({ type: 'reach', basis: 'count', targetValue: 30, ...dated })), { basis: 'count', aggregation: 'count', period: 'all', choice: null }, 'a list count')
  eq(planFigureSpec(journalOf({ type: 'reach', basis: 'count', targetValue: 30, countFrom: 'start', startDate: dayStamp('2026-11-01'), ...dated })).period, 'since', 'counting from its start: its own days')
  const fieldGoal = { type: 'reach', basis: 'field', key: 'pages', aggregation: 'sum', targetValue: 500, startDate: dayStamp('2026-06-01'), ...dated }
  eq(planFigureSpec(pagesOf(fieldGoal)), { basis: 'field', field: 'pages', aggregation: 'sum', period: 'all', choice: null }, 'a dataset field total')
  eq(planFigureSpec(pagesOf({ type: 'reach', basis: 'count', targetValue: 10, ...dated })), { basis: 'count', aggregation: 'count', period: 'all', choice: null }, 'a dataset row count')
  eq(planFigureSpec(pagesOf({ type: 'reach', basis: 'rollup', key: 'vol', aggregation: 'sum', targetValue: 500, ...dated }, { rollups: [{ key: 'vol', label: 'Volume', expr: 'pages * 2' }] })), { basis: 'rollup', field: 'vol', aggregation: 'sum', period: 'all', choice: null }, 'a total')
  eq(planFigureSpec(clockOf({ type: 'reach', aggregation: 'sum', targetValue: 36000, ...dated })), { basis: 'value', aggregation: 'sum', period: 'all', choice: null }, 'a clock’s hours in all')
  // On the page a metric tile saying the same is left out (TrackerBody's skip).
  const metrics = [
    { key: 'all', label: 'Pages in all', basis: 'field', field: 'pages', aggregation: 'sum', period: 'all' },
    { key: 'wk', label: 'Pages this week', basis: 'field', field: 'pages', aggregation: 'sum', period: 'week' },
    { key: 'rows', label: 'Books', basis: 'count', aggregation: 'count', period: 'all' },
  ]
  const tilesFor = (goal) => {
    const tr = pagesOf(goal, { metrics })
    return metricTiles(tr, PAGE_ROWS, { now: NOW, skip: [figureSpec(tr, PAGE_ROWS, { now: NOW, where: 'head' }), planFigureSpec(tr)] }).map((x) => x.key)
  }
  eq(tilesFor(fieldGoal), ['wk', 'rows'], 'the pages in all tile yields to Pace')
  eq(tilesFor({ type: 'reach', basis: 'count', targetValue: 10, ...dated }), ['all', 'wk'], 'a row count’s tile yields')
  eq(tilesFor({ ...fieldGoal, countFrom: 'start' }), ['all', 'wk', 'rows'], 'counting from its start, no tile says the same')
  eq(tilesFor({ type: 'reach', basis: 'field', key: 'pages', aggregation: 'sum', targetValue: 500 }), ['all', 'wk', 'rows'], 'no plan: every tile')
})

group('day stamps: dayStamp and stampDay', () => {
  eq(dayStamp('2026-12-31'), '2026-12-31T12:00:00.000Z', 'noon UTC of the day')
  eq(dayStamp(' 2026-01-05 '), '2026-01-05T12:00:00.000Z', 'trimmed')
  eq([dayStamp('2026-02-30'), dayStamp('2026-1-5'), dayStamp('junk'), dayStamp(''), dayStamp(undefined)], [undefined, undefined, undefined, undefined, undefined], 'nothing for anything but a real day')
  eq(stampDay('2026-12-31T12:00:00.000Z'), '2026-12-31', 'a stamp: its date part')
  eq(stampDay('2026-12-31T12:00:00Z'), '2026-12-31', 'without milliseconds too')
  eq(stampDay('2026-06-29T23:00:00.000Z'), '2026-06-30', 'an older local midnight (BST): the local day')
  eq(stampDay(iso('2026-12-31')), '2026-12-31', 'dateToIso’s local midnight: its day')
  eq(stampDay('2026-12-31T13:00:00.000Z'), '2026-12-31', 'any other instant: its local day')
  eq([stampDay(''), stampDay('junk'), stampDay(undefined), stampDay(null)], ['', '', '', ''], 'nothing: ""')
  for (const d of ['2026-01-01', '2026-03-29', '2026-06-30', '2026-10-25', '2026-12-31']) eq(stampDay(dayStamp(d)), d, `${d} round trips`)
})

group('the lexicons’ #goal countFrom', () => {
  const root = fileURLToPath(new URL('..', import.meta.url))
  for (const s of ['number', 'time', 'list', 'dataset', 'game']) {
    const lex = JSON.parse(readFileSync(`${root}lexicons/app.ethogram.${s}.json`, 'utf8'))
    const cf = lex.defs.goal?.properties?.countFrom
    eq(cf?.type, 'string', `${s}: a string`)
    eq(cf?.knownValues, ['all', 'start'], `${s}: all or start`)
    ok(!(lex.defs.goal?.required || []).includes('countFrom'), `${s}: optional`)
  }
  const ch = JSON.parse(readFileSync(`${root}lexicons/app.ethogram.challenge.json`, 'utf8'))
  ok(!ch.defs.goal?.properties?.countFrom, 'a challenge’s goal has none')
})

// D-60: a preset's goal for the year is a pace goal (a total with a date),
// from the day it is made to 31 December. scripts/check-presets.mjs has the
// rule itself; here, that what it makes is a plan this file's rules run.
group('the presets: a goal for the year is a plan to 31 December, a month’s total is none', () => {
  const yearly = Object.values(PRESETS).filter((p) => p.goal?.perYear != null)
  ok(yearly.length >= 30, `many presets carry a goal for the year (${yearly.length})`)
  // 18 October 2026: 75 of the year's 365 days are left, today included.
  const now = new Date(2026, 9, 18, 20, 20)
  for (const p of yearly) {
    const fields = buildPresetFields(p, { now, system: 'metric' })
    const goal = fields.goal
    eq([goal.type, goal.startDate, goal.deadline], ['reach', dayStamp('2026-10-18'), dayStamp('2026-12-31')], `${p.id}: from today to 31 December, as day stamps`)
    eq(goal.countFrom, p.goal.fromStart ? 'start' : undefined, `${p.id}: counts from its start only where it can hold older days`)
    ok(!('period' in goal) && !goal.checkpoints, `${p.id}: a total in all, no period, no checkpoints`)
    const tracker = { substrate: p.substrate, uri: `at://did:plc:me/x/${p.id}`, value: { ...fields, createdAt: now.toISOString() } }
    ok(P.hasPlan(tracker), `${p.id}: a plan`)
    const plan = P.goalPlan(tracker, [], { now })
    eq([plan?.end?.day, plan?.points?.[0]?.y], ['2026-12-31', 0], `${p.id}: the line runs from nothing today to 31 December`)
    ok(plan?.end?.value >= 1, `${p.id}: to a target of one or more (${plan?.end?.value})`)
  }
  eq(yearly.filter((p) => p.goal.fromStart).map((p) => p.id), ['reader-books', 'film-count', 'music-artists', 'online-followers', 'online-photos'], 'the ones that count another app’s records count from the start')
  // Books: 24 a year. 24 × 75/365 = 4.93, so 5 from 18 October; all 24 on
  // 1 January; and in December the plan is next year's, whole.
  const books = (d) => buildPresetFields(getPreset('reader-books'), { now: d }).goal
  eq(books(now), { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 5, startDate: dayStamp('2026-10-18'), deadline: dayStamp('2026-12-31'), countFrom: 'start' }, 'Books on 18 October: 5 by 31 December, counting from today')
  eq([books(new Date(2027, 0, 1, 9)).targetValue, books(new Date(2027, 0, 1, 9)).deadline], [24, dayStamp('2027-12-31')], 'on 1 January: all 24')
  eq([books(new Date(2026, 11, 15, 9)).targetValue, books(new Date(2026, 11, 15, 9)).startDate, books(new Date(2026, 11, 15, 9)).deadline], [24, dayStamp('2026-12-15'), dayStamp('2027-12-31')], 'in December: all 24 by the end of next year')
  // Its words, as the setup step and New tracker's rows print them.
  eq(goalLineFor(books(now), { kind: 'amount', unit: 'books' }, { now }), `5 books from ${md(2026, 10, 18)} to ${md(2026, 12, 31)}`, 'and its line says the plan')
  // A total over a month is no plan: it starts again each month.
  const run = buildPresetFields(getPreset('athlete-run'), { system: 'metric' })
  eq(run.goal, { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 100000000, period: 'month', scope: 'current' }, 'Distance run: 100 km (in metres at 3) this month')
  ok(!P.hasPlan({ substrate: 'number', value: run }), 'a month’s total takes no plan')
  eq(buildPresetFields(getPreset('athlete-run'), { system: 'imperial' }).goal, run.goal, 'the same goal in miles country')
})

group('a missed checkpoint re-anchors a goal coming down', () => {
  const weight = (goal) => numberTracker({ type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 750, startDate: iso('2026-10-01'), deadline: iso('2026-12-31'), ...goal }, { name: 'Weight', unit: 'kg', scale: 1 })
  const reads = [day('2026-09-28', 820), day('2026-10-15', 800), day('2026-11-15', 790), day('2026-12-15', 780)]
  // 77 by 15 Nov: missed (79 that day), so the line runs through 79.
  const w = weight({ checkpoints: [{ value: 770, date: dayStamp('2026-11-15') }] })
  const plan = P.goalPlan(w, reads, { now: NOW })
  eq(plan.points, [{ x: 0, y: 82 }, { x: 46, y: 79 }, { x: 92, y: 75 }], 'through 79 on 15 Nov, not the 77 it missed')
  eq(plan.checkpoints.map((c) => [c.value, c.state, c.short]), [[77, 'missed', 2]], 'missed by 2')
  eq(plan.pace.state, 'behind', 'still behind the line from there')
  ok(near(plan.pace.behindBy, 78 - (79 - (4 * 31) / 46)), 'by 1.7 kg, judged from 79 (not 2.3 from 77)')
  const fig = goalFigureWords(w)
  eq(P.checkpointRow(plan, plan.checkpoints[0], fig, NOW), { title: `77 kg by ${md(2026, 11, 15)}`, subtitle: '', value: 'Missed by 2.0 kg' }, 'its row says by how much')
  eq(heroModel(w, reads, { now: NOW }).note, `3.0 kg to lose, 1.7 kg behind the pace for ${md(2026, 12, 31)}.`, 'the head')
  // Met on its day: the line keeps its own figure.
  const kept = P.goalPlan(weight({ checkpoints: [{ value: 800, date: dayStamp('2026-10-31') }] }), reads, { now: NOW })
  eq(kept.points, [{ x: 0, y: 82 }, { x: 31, y: 80 }, { x: 92, y: 75 }], 'reached on 15 Oct: 80 on 31 Oct stays')
  eq(kept.checkpoints.map((c) => [c.state, c.reachedOn]), [['reached', '2026-10-15']], 'reached')
})

group('dated checkpoints without a date: the last one ends the line', () => {
  const books = (cps) => numberTracker({ type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 24, startDate: iso('2026-01-01'), checkpoints: cps })
  const t = books([{ value: 10, date: dayStamp('2026-06-30') }, { value: 22, date: dayStamp('2026-10-31') }])
  const sep = new Date('2026-09-15T12:00:00Z')
  const seen = upTo(BOOK_DAYS, '2026-09-15') // 3 + 16 + 1 = 20
  const plan = P.goalPlan(t, seen, { now: sep })
  eq(plan.deadlineDay, null, 'no date')
  eq([plan.end?.day, plan.end?.value, plan.end?.checkpoint?.value], ['2026-10-31', 22, 22], 'the end: 22 by 31 Oct')
  eq(plan.points, [{ x: 0, y: 3 }, { x: 181, y: 10 }, { x: 304, y: 22 }], 'the line through 10 to 22')
  eq(plan.t, 257, 'today is day 257')
  eq([plan.pace.state, plan.pace.remaining, plan.pace.daysLeft], ['on', 2, 47], 'on pace, 2 to go to it in 47 days')
  const fig = goalFigureWords(t)
  eq(P.endText(plan, fig, sep), `22 books by ${md(2026, 10, 31)}`, 'where it runs to')
  eq(P.paceShort(plan, fig, sep), 'on pace', 'in a few words')
  eq(heroModel(t, seen, { now: sep }).note, `4 books to go, on pace for 22 books by ${md(2026, 10, 31)}.`, 'the head names the checkpoint')
  eq(P.paceRows(plan, fig, sep).map((r) => r.title), ['At this rate', 'To get there'], 'Pace’s rows')
  eq(P.paceRows(plan, fig, sep)[0].value, `22 books by ${md(2026, 10, 16)}`, 'at this rate, 22 by 16 Oct')
  // Named, its name.
  const named = books([{ value: 10, date: dayStamp('2026-06-30') }, { value: 22, date: dayStamp('2026-10-31'), name: 'Most of the way' }])
  eq(P.endText(P.goalPlan(named, seen, { now: sep }), fig, sep), `Most of the way by ${md(2026, 10, 31)}`, 'a named end says its name')
  // Behind it: 15 on 15 Sep against the line's 17.
  const fewer = upTo(BOOK_DAYS, '2026-06-30')
  const behind = P.goalPlan(t, fewer, { now: sep })
  eq([behind.current, behind.pace.state, behind.pace.behindBy], [15, 'behind', 2], '15 against 17: 2 behind')
  eq(P.paceLine(behind, fig, sep), `2 books behind the pace for 22 books by ${md(2026, 10, 31)}.`, 'Pace’s line names it')
  // Gone by short of it: no pace, the checkpoint missed.
  const nov = new Date('2026-11-05T12:00:00Z')
  const gone = P.goalPlan(t, upTo(BOOK_DAYS, '2026-11-05'), { now: nov })
  eq(gone.pace, null, 'no pace once it has gone by')
  eq(gone.checkpoints.map((c) => [c.value, c.state, c.short]), [[10, 'reached', null], [22, 'missed', 1]], '22 missed by 1 (21 on 31 Oct)')
  // Reached early: no pace either.
  eq(P.goalPlan(t, upTo(BOOK_DAYS, '2026-09-15').concat(day('2026-09-15', 2)), { now: sep }).pace, null, 'reached before its day: nothing left to pace')
})

group('At this rate only where it agrees with the pace’s words', () => {
  const books = (over) => numberTracker({ type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 24, deadline: iso('2026-12-31'), startDate: iso('2026-01-01'), ...over })
  // Behind, the rate falls short: it says where the rate comes to.
  const slow = books()
  const burst = []
  for (let d = 4; d <= 17; d++) burst.push(day(`2026-12-${String(d).padStart(2, '0')}`, 1))
  const sp = P.goalPlan(slow, burst, { now: NOW })
  eq([sp.pace.state, sp.pace.behindBy, sp.pace.projected, sp.pace.reachDay], ['behind', 9, 14, null], 'behind by 9, 14 at this rate')
  eq(P.paceRows(sp, goalFigureWords(slow), NOW)[0], { title: 'At this rate', value: `14 books by ${md(2026, 12, 31)}` }, 'behind and short: At this rate says so')
  // Behind the line through an early checkpoint, but the rate gets there: no At this rate.
  const front = books({ checkpoints: [{ value: 20, date: dayStamp('2026-03-31') }] })
  const jun30 = new Date('2026-06-30T12:00:00Z')
  const fp = P.goalPlan(front, [day('2026-01-10', 20)], { now: jun30 })
  eq([fp.pace.state, fp.pace.behindBy, fp.pace.reachDay], ['behind', 1, '2026-08-06'], 'behind by 1, yet the rate reaches 24 by 6 Aug')
  eq(P.paceRows(fp, goalFigureWords(front), jun30), [{ title: 'To get there', value: '4 books in 6 months' }], 'behind and getting there: no At this rate beside "behind"')
  // On pace and getting there: At this rate names the day (the Sep case above);
  // on pace and short of it: none (the head's Books case above).
})

group('a challenge on pace whose rate falls short: just On pace', () => {
  const fig = (n, o = {}) => `${Math.round(n * 10 ** (o.places ?? 1)) / 10 ** (o.places ?? 1)} km`
  const base = { target: 400, startDay: '2026-12-01', endDay: '2026-12-31', now: NOW, fig }
  eq(P.challengePaceWords({ ...base, current: 210 }), 'On pace.', '210 of 400 on the 17th: on the line, 382.9 at this rate')
  eq(P.challengePaceWords({ ...base, current: 220 }), 'On pace, 401.2 km at this rate.', '220: the rate gets there, so it says how far')
  eq(P.challengePaceWords({ ...base, current: 205 }), 'Behind the pace, 13 km a day gets you there.', '205: behind')
})

group('Start again: the goal it writes and the words beside it', () => {
  const films = numberTracker(
    { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 12, deadline: dayStamp('2026-12-07'), startDate: dayStamp('2026-09-08'), countFrom: 'start' },
    { name: 'Films', unit: 'films' },
  )
  const seen = [day('2026-07-01', 1), day('2026-09-10', 1), day('2026-10-10', 3), day('2026-11-10', 3)]
  const next = P.startAgainGoal(films, NOW)
  eq([next.startDate, next.deadline, next.countFrom], ['2026-12-08T12:00:00.000Z', '2027-03-07T12:00:00.000Z', 'start'], 'gone by 10 days ago: from the day after, its 3 months kept, counting from then')
  eq(P.startAgainWords(films, NOW), `Started again, it would run from ${P.dayText('2026-12-08', NOW)} to ${P.dayText('2027-03-07', NOW)}.`, 'the words name both days')
  const notes = journalOf({ type: 'reach', basis: 'count', targetValue: 30, deadline: dayStamp('2026-12-07'), startDate: dayStamp('2026-11-01') })
  eq(P.startAgainGoal(notes, NOW).countFrom, 'start', 'a count counts from the new start too')
  const weight = numberTracker({ type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 750, deadline: dayStamp('2026-12-07'), startDate: dayStamp('2026-10-01') }, { unit: 'kg', scale: 1 })
  const w = P.startAgainGoal(weight, NOW)
  ok(!('countFrom' in w), 'a reading never counts from anything')
  eq([w.startDate, w.deadline], ['2026-12-08T12:00:00.000Z', '2027-02-13T12:00:00.000Z'], 'a reading’s plan moves the same way')
  eq(P.startAgainWords(numberTracker({ type: 'reach', aggregation: 'sum', targetValue: 24 }), NOW), '', 'no plan: no words')
  // Pressed: from the page's clock, never this machine's, and so its toast.
  const pressed = startAgainWrite(films, NOW)
  eq(pressed.goal, next, 'the goal written is the one the words beside it named')
  eq(pressed.said, `Started again: 12 films from ${P.dayText('2026-12-08', NOW)} to ${P.dayText('2027-03-07', NOW)}.`, 'its toast names both days, by the same clock')
  const later = new Date('2027-05-01T10:00:00')
  eq(startAgainWrite(films, later).said, `Started again: 12 films from ${P.dayText(P.startAgainGoal(films, later).startDate.slice(0, 10), later)} to ${P.dayText(P.startAgainGoal(films, later).deadline.slice(0, 10), later)}.`, 'read in another year')
  eq(startAgainWrite(numberTracker({ type: 'reach', aggregation: 'sum', targetValue: 24 }), NOW), null, 'no plan: nothing is written')
  // Past its date with no checkpoints, the head carries the goal: Pace holds only Start again's words.
  const s = goalPlanSections(films, seen, { now: NOW })
  eq(s.pace, { meta: '', line: '', rows: [], again: P.startAgainWords(films, NOW) }, 'a Pace section just for Start again')
  eq([s.checkpoints, s.restart, s.addNext], [null, true, false], 'no checkpoints, Start again, no Add')
  // Running, nothing to start again: no words.
  ok(!('again' in (goalPlanSections(numberTracker(booksGoal()), BOOK_DAYS, { now: NOW }).pace || {})), 'on the way: no again')
})

/* ==========================================================================
   This year (P9.4): a yearly goal with no date picked
   ========================================================================== */

// The form's edits as the editor makes them: a patch over the form.
const pick = (form, value, now = NOW) => ({ ...form, ...countsPatch(form, value, now) })
const JAN1 = '2026-01-01T12:00:00.000Z'
const DEC31 = '2026-12-31T12:00:00.000Z'

group('This year: the year it is', () => {
  eq(yearDays(NOW), { start: '2026-01-01', end: '2026-12-31' }, 'the year now is in')
  // The device's own year: half past midnight on 1 January in London.
  eq(yearDays(new Date('2027-01-01T00:30:00Z')), { start: '2027-01-01', end: '2027-12-31' }, 'the new year from its first minute')
  eq(yearDays(new Date('2026-12-31T23:30:00Z')), { start: '2026-01-01', end: '2026-12-31' }, 'the old one to its last')
  // A leap year ends on the 31st as any other; the days are days, not a count.
  eq(yearDays(new Date('2028-02-29T12:00:00Z')), { start: '2028-01-01', end: '2028-12-31' }, 'a leap year')
})

group('This year: one pick writes the goal, no date typed', () => {
  const ctx = { type: 'reach', substrate: 'number', inputMethod: 'value', scale: 0 }
  // A fresh total: 10 a week, as a number's Reach starts; then in all.
  const fresh = { ...goalFormFrom({ type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 10, period: 'week', scope: 'current' }, ctx, { now: NOW }), sumPeriod: 'all' }
  ok(formCanCountFrom(fresh, ctx), 'a total in all offers Counts')
  eq(formCounts(fresh, ctx), 'all', 'which starts on Everything')
  ok(!fresh.yearly && !formIsYearly(fresh, ctx), 'not this year’s yet')
  const year = pick(fresh, 'year')
  eq(formCounts(year, ctx), 'year', 'picked: This year')
  ok(formIsYearly(year, ctx), 'and the form knows it')
  eq([year.startDate, year.deadline, year.countFrom], ['2026-01-01', '2026-12-31', 'start'], 'the year’s two ends, counting from the first')
  const g = goalFromForm(year, ctx)
  eq(g, { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 10, deadline: DEC31, countFrom: 'start', startDate: JAN1 }, 'the goal: in all, from 1 Jan to 31 Dec')
  ok(!('period' in g) && !('scope' in g), 'no period: the lexicon has no year')
  ok(P.buildsOverTime(numberTracker(g), g), 'it builds over time, so it has a pace')
  eq(goalLineFor(g, { substrate: 'number', unit: 'films', scale: 0 }, { now: NOW }), `10 films from ${md(2026, 1, 1)} to ${md(2026, 12, 31)}`, 'its line says both dates')
  // The engine counts the year only: the day before 1 January is left out.
  const t = numberTracker(g, { createdAt: '2025-06-01T09:00:00.000Z' })
  const entries = [day('2025-12-31', 4), day('2026-01-01', 1), day('2026-03-10', 2)]
  eq(deriveGoalStatus(t, entries, { now: NOW }).current, 3, 'last year’s are not counted')
  // Picked again it is the same goal, and still remembers what came before.
  const twice = pick(year, 'year')
  eq(goalFromForm(twice, ctx), g, 'picked twice: the same goal')
  eq(twice.yearPrev, year.yearPrev, 'and what it held before is kept')
  // Picked in another year, that year's.
  const next = goalFromForm(pick(fresh, 'year', new Date('2027-01-01T12:13:00Z')), ctx)
  eq([stampDay(next.startDate), stampDay(next.deadline)], ['2027-01-01', '2027-12-31'], 'on 1 January 2027: 2027')
})

group('This year: read back from a goal, in its own year only', () => {
  const ctx = { type: 'reach', substrate: 'number', inputMethod: 'value', scale: 0 }
  const g = yearGoal({ type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 24 }, NOW)
  eq(g, { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 24, deadline: DEC31, countFrom: 'start', startDate: JAN1 }, 'yearGoal: the stored goal')
  eq(yearGoal({ type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 24, period: 'week', scope: 'current', deadline: 'x', startDate: 'y' }, NOW), g, 'a weekly total made this year’s drops its period and old dates')
  const form = goalFormFrom(g, ctx, { now: NOW })
  ok(form.yearly, 'read as this year’s')
  eq(formCounts(form, ctx), 'year', 'Counts says This year')
  eq(goalFromForm(form, ctx, g), g, 'and saves back byte for byte')
  // Dates typed by hand that are the year's ends are the same goal.
  const byHand = goalFormFrom({ ...g, startDate: '2026-01-01T00:00:00.000Z', deadline: '2026-12-31T00:00:00.000Z' }, ctx, { now: NOW })
  ok(byHand.yearly, 'an older instant of the same days reads the same')
  eq(goalFromForm(byHand, ctx).startDate, '2026-01-01T00:00:00.000Z', 'and keeps its stored bytes')
  // Next year it is last year's plan: the dates it has, its date gone by.
  const later = goalFormFrom(g, ctx, { now: new Date('2027-01-02T12:00:00Z') })
  ok(!later.yearly, 'in 2027 it is not this year’s')
  eq(formCounts(later, ctx), 'start', 'Counts says From a date')
  eq([later.startDate, later.deadline], ['2026-01-01', '2026-12-31'], 'with the dates it has')
  const moved = goalFromForm(pick(later, 'year', new Date('2027-01-02T12:00:00Z')), ctx, g)
  eq([stampDay(moved.startDate), stampDay(moved.deadline), moved.countFrom], ['2027-01-01', '2027-12-31', 'start'], 'This year then moves it to 2027')
  // Not this year's: another span, or a total counting everything.
  ok(!goalFormFrom({ ...g, deadline: iso('2026-11-30') }, ctx, { now: NOW }).yearly, 'ending in November: not this year’s')
  ok(!goalFormFrom({ ...g, startDate: iso('2026-02-01') }, ctx, { now: NOW }).yearly, 'from February: not this year’s')
  const all = { ...g }
  delete all.countFrom
  ok(!goalFormFrom(all, ctx, { now: NOW }).yearly, 'counting everything by 31 Dec: not this year’s')
  ok(!goalFormFrom({ type: 'streak', cadence: { frequency: 'daily' } }, { ...ctx, type: 'streak' }, { now: NOW }).yearly, 'nor a streak')
})

group('This year: leaving it puts back what was there', () => {
  const ctx = { type: 'reach', substrate: 'number', inputMethod: 'value', scale: 0 }
  const plain = goalFormFrom({ type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 10 }, ctx, { now: NOW })
  const shown = (f) => [formCounts(f, ctx), f.startDate, f.deadline]
  // Everything, This year, Everything: a plain total again.
  const back = pick(pick(plain, 'year'), 'all')
  eq(goalFromForm(back, ctx), { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 10 }, 'no date, no start, counting everything')
  eq([back.deadline, back.startDate, back.countFrom, back.yearly, back.yearPrev], ['', '', 'all', false, null], 'the form as it was')
  // The choices are a radio group: the arrow keys reach From a date through
  // This year. It is the same From a date as a press straight on it.
  const straight = pick(plain, 'start')
  const through = pick(pick(plain, 'year'), 'start')
  eq(shown(through), shown(straight), 'through This year or straight: the same')
  eq(shown(through), ['start', dayKey(NOW), ''], 'from today, with no By when')
  eq(goalFromForm(through, ctx), goalFromForm(straight, ctx), 'and the same goal')
  eq(goalFromForm(pick(through, 'all'), ctx), goalFromForm(plain, ctx), 'and on to Everything, the plain total')
  // A By when typed under Everything survives a look at This year.
  const dated = { ...plain, deadline: '2026-06-30', startDate: '2026-12-17' }
  eq(shown(pick(pick(dated, 'year'), 'all')), ['all', '2026-12-17', '2026-06-30'], 'By when and the plan’s start come back')
  // Dates typed under From a date come back to it, or to Everything.
  const mine = { ...plain, countFrom: 'start', startDate: '2026-03-01', deadline: '2026-09-30' }
  eq(shown(pick(pick(mine, 'year'), 'start')), ['start', '2026-03-01', '2026-09-30'], 'the dates typed before are back')
  eq(shown(pick(pick(mine, 'year'), 'all')), ['all', '2026-03-01', '2026-09-30'], 'or everything, by the date typed')
  eq(shown(pick(pick(pick(mine, 'year'), 'year'), 'start')), ['start', '2026-03-01', '2026-09-30'], 'picked twice, what was under it is still the first')
  // A goal read as this year's has its own two dates under it: they stay, now to change.
  const g = yearGoal({ type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 24 }, NOW)
  const stored = goalFormFrom(g, ctx, { now: NOW })
  const custom = pick(stored, 'start')
  eq(shown(custom), ['start', '2026-01-01', '2026-12-31'], 'From a date shows the year’s ends')
  ok(!custom.yearly, 'as dates of its own')
  eq(goalFromForm(custom, ctx, g), g, 'the same goal until one is moved')
  eq(goalFromForm({ ...custom, deadline: '2026-11-30' }, ctx, g).deadline, '2026-11-30T12:00:00.000Z', 'and one can be')
  eq(goalFromForm(pick(stored, 'all'), ctx, g), { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 24, deadline: DEC31, startDate: JAN1 }, 'Everything keeps its By when and stops counting from the start')
  eq(shown(pick(pick(stored, 'all'), 'year')), ['year', '2026-01-01', '2026-12-31'], 'and This year again is the year')
  // Checkpoints added under This year on a goal with no plan start today once it is left.
  const withCp = pick({ ...pick(plain, 'year'), checkpoints: [{ value: '5', date: '' }] }, 'all')
  eq(withCp.startDate, dayKey(NOW), 'its checkpoints’ plan starts today')
  eq(goalFromForm(withCp, ctx).startDate, dayStamp(dayKey(NOW)), 'and is stamped')
  // Without a year in play, the two old choices do what they did.
  eq(countsPatch(plain, 'all', NOW), { countFrom: 'all' }, 'Everything alone changes one thing')
  eq(countsPatch(plain, 'start', NOW), { countFrom: 'start', startDate: dayKey(NOW) }, 'From a date starts today')
  eq(countsPatch({ ...plain, startDate: '2026-10-09' }, 'start', NOW).startDate, '2026-10-09', 'or where the plan already started')
  eq(countsPatch({ ...mine, deadline: '2026-09-30' }, 'all', NOW), { countFrom: 'all' }, 'and Everything leaves a By when alone')
})

group('This year: checkpoints are held to the year', () => {
  const ctx = { type: 'reach', substrate: 'number', inputMethod: 'value', scale: 0 }
  const year = pick({ ...goalFormFrom({ type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 24 }, ctx, { now: NOW }), checkpoints: [{ value: '6', date: '2025-12-01' }, { value: '12', date: '2026-03-31' }, { value: '18', date: '2027-01-15' }] }, 'year')
  eq(checkpointIssues(year, ctx, { now: NOW }), ['early', '', 'late'], 'one before 1 January is early, one after 31 December late')
  eq(goalFromForm({ ...year, checkpoints: [{ value: '6', date: '2026-03-31' }] }, ctx).checkpoints, [{ value: 6, date: '2026-03-31T12:00:00.000Z' }], 'one inside it is kept')
})

group('This year: a count’s, a time tracker’s, and where it isn’t offered', () => {
  // A journal counts notes: no period, Counts always there.
  const list = { type: 'reach', substrate: 'list', inputMethod: 'note' }
  const notes = goalFormFrom({ type: 'reach', basis: 'count', targetValue: 50 }, list, { now: NOW })
  ok(formCanCountFrom(notes, list), 'a count offers Counts')
  eq(goalFromForm(pick(notes, 'year'), list), { type: 'reach', basis: 'count', targetValue: 50, deadline: DEC31, countFrom: 'start', startDate: JAN1 }, 'a count this year')
  ok(goalFormFrom(goalFromForm(pick(notes, 'year'), list), list, { now: NOW }).yearly, 'and read back')
  // A time tracker's hours in all.
  const time = { type: 'reach', substrate: 'time', inputMethod: 'clock' }
  const hours = { ...goalFormFrom({ type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 200 * 3600 }, time, { now: NOW }) }
  const th = goalFromForm(pick(hours, 'year'), time)
  eq([th.targetValue, th.deadline, th.countFrom, th.startDate], [200 * 3600, DEC31, 'start', JAN1], '200 hours this year')
  // A total a week, an average and a reading have no Counts, and a year picked before writes nothing there.
  const num = { type: 'reach', substrate: 'number', inputMethod: 'value', scale: 0 }
  const year = pick(goalFormFrom({ type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 10 }, num, { now: NOW }), 'year')
  for (const [what, edit] of [['a week', { sumPeriod: 'week' }], ['an average', { aggregation: 'mean' }]]) {
    const f = { ...year, ...edit }
    ok(!formCanCountFrom(f, num), `${what}: no Counts`)
    ok(!formIsYearly(f, num) && formCounts(f, num) === 'all', `${what}: not this year’s`)
    const g = goalFromForm(f, num)
    ok(!('deadline' in g) && !('countFrom' in g) && !('startDate' in g), `${what}: none of the year’s dates written`)
  }
  ok(!formCanCountFrom({ ...year, aggregation: 'latest' }, num), 'a reading has By when alone')
  ok(!formIsYearly({ ...year, aggregation: 'latest' }, num), 'and is never this year’s')
  // Back to a total in all, the year is still picked.
  ok(formIsYearly({ ...year, sumPeriod: 'week', sumPeriod: 'all' }, num), 'in all again: still This year')
  // A workout's moving time takes no date, so no year.
  const shape = { substrate: 'dataset', entryMode: 'workout', sport: 'run', fields: [{ key: 'moving', label: 'Moving time', type: 'duration', unit: 's' }] }
  const moving = goalContext({ type: 'reach', substrate: 'dataset', inputMethod: 'form', binding: { basis: 'field', key: 'moving', scale: 0, unit: 's' }, spec: shape })
  ok(!formCanCountFrom({ aggregation: 'sum', sumPeriod: 'all', direction: 'increase' }, moving), 'a workout’s moving time: no Counts')
})

console.log(`\n${failures ? `${failures} of ${checks} checks failed` : `All ${checks} checks pass`}.`)
process.exit(failures ? 1 : 0)
