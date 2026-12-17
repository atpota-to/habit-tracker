#!/usr/bin/env node
/**
 * check-goal-pace — pace toward a goal (D-30, P9.2; src/utils/goalPace.js):
 * which goals build over time, the plan's start and baseline, checkpoints
 * dated on the way bending the line, on pace and behind (whole counts and
 * real figures), the projection's first day, what is left per day, week or
 * month, past the date, met, each checkpoint's state, the words on the head
 * and the page, a challenge's pace, the goal form's round trip (a date and
 * checkpoints only where the goal builds, a measured figure kept as read),
 * the figure movers, Save's blocker, the goal's words with its date, and the
 * lexicon's #checkpoint against the model.
 *
 *   node scripts/check-goal-pace.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'Europe/London'

import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import * as P from '../src/utils/goalPace.js'
import { goalFigureWords, goalPlanSections, goalRowWords, heroModel } from '../src/utils/trackerPage.js'
import { checkpointIssues, formBuilds, goalContext, goalFormFrom, goalFromForm, nextCheckpoint, CHECKPOINT_NAME_MAX } from '../src/utils/goalForm.js'
import { CHECKPOINT_BLOCKER, createBlocker, goalLineFor, rescaleGoal, settingsBlocker, stepBlocker } from '../src/utils/trackerForm.js'
import { dateToIso } from '../src/utils/dates.js'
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
  uri: 'at://did:plc:me/to.atpota.tracker.number/t1',
  substrate: 'number',
  value: { name: 'Books', inputMethod: 'value', unit: 'books', scale: 0, createdAt: '2025-06-01T10:00:00Z', goal, ...over },
})
const day = (date, value) => ({ uri: `at://did:plc:me/to.atpota.tracker.entry/${date}`, value: { date, value } })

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
  const journal = { uri: 'at://did:plc:me/to.atpota.tracker.list/j', substrate: 'list', value: { name: 'Sketches', inputMethod: 'note', goal: { type: 'reach', basis: 'count', targetValue: 30 } } }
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
  eq(plan.pace.projected, 24, 'at this rate, 24 (rounded)')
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
  eq(P.paceNote(plan, fig, '1 books to go', later), `Past ${P.dayText('2026-12-31', later)}, 1 books short.`, 'the head says it')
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
    uri: 'at://did:plc:me/to.atpota.tracker.list/j',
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
  // The line runs through 10 on 30 Nov and 20 on 15 Dec.
  eq(jp.points, [{ x: 0, y: 0 }, { x: 30, y: 10 }, { x: 45, y: 20 }, { x: 61, y: 30 }], 'two dated checkpoints bend it')
  eq(jp.pace.state, 'behind', '12 is behind 20 on the 17th')
  eq(jp.pace.behindBy, 8, 'by 8')
  // The page: the head is the week, so the figure is Pace's meta and the pace its line.
  const s = goalPlanSections(journal, notes, { now: NOW })
  eq(s.pace.meta, '12 of 30 notes', 'the figure where the head lacks it')
  eq(s.pace.line, `8 notes behind the pace for ${md(2026, 12, 31)}.`, 'the pace as a line')
  eq(s.checkpoints.meta, '', 'said once, on Pace')
  eq(s.checkpoints.rows.length, 3, 'a row each')
  // Without a date, checkpoints keep no date, and nothing is missed.
  const undated = { ...journal, value: { ...journal.value, goal: { ...journal.value.goal, deadline: undefined } } }
  const up = P.goalPlan(undated, notes, { now: NOW })
  eq(up.pace, null, 'no pace without a date')
  eq(up.checkpoints.map((c) => [c.date, c.state]), [[null, 'reached'], [null, 'next'], [null, 'later']], 'dates count only with the goal’s')
  const us = goalPlanSections(undated, notes, { now: NOW })
  eq(us.pace, null, 'no Pace section')
  eq(us.checkpoints.meta, '12 of 30 notes', 'Checkpoints carries the figure then')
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
  ok(near(hero.progress.mark, (10 + (14 * 169) / 184) / 24), 'the mark where the line stands')
  const open = heroModel(numberTracker(booksGoal({ deadline: undefined })), BOOK_DAYS, { now: NOW })
  eq(open.note, '1 books to go.', 'no date: the note as before')
  ok(!('mark' in open.progress), 'and no mark')
  const s = goalPlanSections(t, BOOK_DAYS, { now: NOW })
  eq(s.pace, { meta: '', line: '', rows: [{ title: 'At this rate', value: `24 books by ${md(2026, 12, 31)}` }, { title: 'To get there', value: '1 books in 15 days' }] }, 'Pace: rows only, the head says the rest')
})

group('a challenge’s pace', () => {
  const fig = (n, o = {}) => `${Math.round(n * 10 ** (o.places ?? 1)) / 10 ** (o.places ?? 1)} km`
  const base = { target: 400, startDay: '2026-12-01', endDay: '2026-12-31', now: NOW, fig }
  eq(P.challengePaceWords({ ...base, current: 300 }), 'On pace, 547.1 km at this rate.', 'on pace, with a projection')
  eq(P.challengePaceWords({ ...base, current: 150 }), 'Behind the pace, 16.7 km a day reaches 400 km.', 'behind, with the rate')
  eq(P.challengePaceWords({ ...base, current: 400 }), '', 'met: nothing')
  eq(P.challengePaceWords({ ...base, current: 10, now: new Date('2026-11-20T12:00:00Z') }), '', 'not started: nothing')
  eq(P.challengePaceWords({ ...base, current: 30, startDay: '2026-12-16' }), 'On pace.', 'too soon for a projection')
})

group('the goal form: a date and checkpoints round trip', () => {
  const ctx = { type: 'reach', substrate: 'number', inputMethod: 'value', scale: 0 }
  const goal = booksGoal()
  const form = goalFormFrom(goal, ctx)
  eq(form.deadline, '2026-12-31', 'the date as a day')
  eq(form.startDate, goal.startDate, 'the start kept')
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
  eq(g2.checkpoints, [{ value: 5, name: 'First' }, { value: 15, name: 'x'.repeat(CHECKPOINT_NAME_MAX) }], 'ordered, undated, clamped')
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
  eq(checkpointIssues({ targetValue: '24', deadline: '2026-12-31', checkpoints: [{ value: '24' }, { value: '10', date: '2027-01-02' }, { value: '12', date: '2026-12-01' }, { value: '' }] }, ctx), ['past', 'late', '', ''], 'past, late, fine, blank')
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
  const draft = { name: 'Books', substrate: 'number', inputMethod: 'value', config: { unit: 'books', scale: 0 }, goal: booksGoal({ checkpoints: [{ value: 30 }] }) }
  eq(P.checkpointProblem(draft.goal), 'past', 'at or past the target')
  eq(createBlocker(draft), CHECKPOINT_BLOCKER, 'Create stops')
  eq(settingsBlocker(draft), 'Fix the marked checkpoint to save', 'Save stops')
  eq(stepBlocker('details', draft), '', 'Details does not')
  eq(stepBlocker('goal', draft), CHECKPOINT_BLOCKER, 'the goal step does')
  eq(P.checkpointProblem(booksGoal({ checkpoints: [{ value: 5, date: iso('2027-01-03') }] })), 'late', 'after the date')
  eq(P.checkpointProblem(booksGoal()), '', 'fine')
})

group('the goal’s words end with its date', () => {
  eq(goalRowWords(numberTracker(booksGoal())), `24 books in all by ${md(2026, 12, 31)}`, 'the Goal row')
  eq(goalRowWords(numberTracker(booksGoal({ deadline: undefined }))), '24 books in all', 'none without one')
  eq(goalLineFor(booksGoal(), { substrate: 'number', inputMethod: 'value', unit: 'books', scale: 0 }), `24 books in all by ${md(2026, 12, 31)}`, 'the settings card’s line')
  eq(goalLineFor({ type: 'reach', basis: 'count', targetValue: 30, deadline: iso('2026-12-31') }, { substrate: 'list', inputMethod: 'note' }), `30 entries in all by ${md(2026, 12, 31)}`, 'a count’s')
  eq(goalRowWords(numberTracker({ type: 'reach', aggregation: 'sum', targetValue: 20, scope: 'current', period: 'week', deadline: iso('2026-12-31') })), '20 books a week', 'a weekly total never names one')
})

group('the lexicon’s #checkpoint', () => {
  const root = fileURLToPath(new URL('..', import.meta.url))
  for (const s of ['number', 'time', 'list', 'dataset', 'game']) {
    const lex = JSON.parse(readFileSync(`${root}lexicons/to.atpota.tracker.${s}.json`, 'utf8'))
    const goal = lex.defs.goal.properties
    eq(goal.checkpoints?.maxLength, P.MAX_CHECKPOINTS, `${s}: at most ${P.MAX_CHECKPOINTS}`)
    eq(goal.startDate?.format, 'datetime', `${s}: startDate`)
    eq(lex.defs.checkpoint?.properties?.name?.maxGraphemes, CHECKPOINT_NAME_MAX, `${s}: a name's length`)
    eq(lex.defs.checkpoint?.required, ['value'], `${s}: a figure required`)
  }
  const ch = JSON.parse(readFileSync(`${root}lexicons/to.atpota.tracker.challenge.json`, 'utf8'))
  ok(!ch.defs.goal?.properties?.checkpoints, 'a challenge’s goal has none')
})

console.log(`\n${failures ? `${failures} of ${checks} checks failed` : `All ${checks} checks pass`}.`)
process.exit(failures ? 1 : 0)
