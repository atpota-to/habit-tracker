#!/usr/bin/env node
/**
 * check-tile-views — how a tracker's tile on the board is drawn (D-58; spec
 * §6 "Trackers, board", §10.65).
 *
 *   src/utils/boardTiles.js   which tile a tracker starts with: a goal that
 *                             adds up over longer than a week draws its
 *                             progress, and everything else what it drew
 *   src/utils/tileViews.js    the pictures its owner may pick, what each
 *                             counts, which are offered, and what a pick
 *                             that can't be drawn falls back to
 *   src/utils/timesGoal.js    a yes or no to do so many times a week, a month
 *                             or a year (D-74): where the period stands, and
 *                             every surface that says it
 *
 * What the store writes for a pick is in check-tracker-models; the field's
 * parity across the six lexicons in validate-lexicons. Every expected value
 * is worked out by hand from the made-up entries here.
 *
 *   node scripts/check-tile-views.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'Europe/London'

import { readFileSync } from 'node:fs'
import { goalTile, outlastsWeek, tileModel } from '../src/utils/boardTiles.js'
import { CALENDAR_WEEKS, TILE_VIEWS, drawnTile, pickedView, tileViewOf, tileViewOptions } from '../src/utils/tileViews.js'
import { heroModel, weekStats } from '../src/utils/trackerPage.js'
import { MAX_SLOTS, timesGoalOf, timesInWeek, timesNote, timesReading, timesSlots, timesStreak, timesWords } from '../src/utils/timesGoal.js'
import { rowReading as listReading } from '../src/utils/boardTiles.js'
import { rowReading as homeReading, weekFigure } from '../src/utils/homeModel.js'
import { cardMeta } from '../src/utils/checkinFlow.js'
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
  ok(JSON.stringify(a) === JSON.stringify(b), `${what}: got ${JSON.stringify(a)}, want ${JSON.stringify(b)}`)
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

setUnitsViewer({ system: 'metric', did: 'did:plc:me' })

// Friday 1 January 2027, the day a yearly goal starts: the week is
// Monday 28 December to Sunday 3 January.
const NEW_YEAR = new Date(2027, 0, 1, 9, 0)
// Sunday 18 October 2026, the evening.
const NOW = new Date(2026, 9, 18, 20, 20)

const tracker = (substrate, rkey, value) => ({
  uri: `at://did:plc:me/app.ethogram.${substrate}/${rkey}`,
  rkey,
  substrate,
  value: { $type: `app.ethogram.${substrate}`, name: rkey, visibility: 'public', createdAt: '2025-06-01T09:00:00Z', ...value },
})
let n = 0
const row = (date, value, over = {}) => ({ rkey: `e${++n}`, value: { date, createdAt: `${date}T12:00:00Z`, ...(value === undefined ? {} : { value }), ...over } })
const reach = (targetValue, over = {}) => ({ type: 'reach', direction: 'increase', aggregation: 'sum', targetValue, ...over })
const year = (y, target) => reach(target, { countFrom: 'start', startDate: `${y}-01-01T12:00:00.000Z`, deadline: `${y}-12-31T12:00:00.000Z` })
const BOOKHIVE = { collection: 'buzz.bookhive.book', metric: 'count', dateField: 'finishedAt', filters: [{ path: 'finishedAt', op: 'exists' }] }
const ids = (t, list, now = NOW, opts = {}) => tileViewOptions(t, list, { now, ...opts }).map((o) => o.id)
const labels = (t, list, now = NOW, opts = {}) => tileViewOptions(t, list, { now, ...opts }).map((o) => o.label)
// What a km tracker stores: whole numbers at scale 1, as every figure in a record.
const KM = { inputMethod: 'value', unit: 'km', scale: 1 }
const pick = (t, tile) => ({ ...t, value: { ...t.value, tile } })
const words = (m) => [m.value, m.unit, m.note]

group('a goal longer than a week draws its progress', () => {
  const films = tracker('number', 'Films', { inputMethod: 'value', unit: 'films', goal: year(2027, 24) })
  const t = drawnTile(films, [], { now: NEW_YEAR })
  eq([t.kind, t.chart.value, t.chart.max], ['progress', 0, 24], 'the first day of a yearly goal: no bars of days')
  eq([t.value, t.unit], ['0', 'of 24 films'], 'its figure')
  ok(t.note.startsWith('24 films to go'), `what is left (${t.note})`)

  const three = [row('2027-01-04', 1), row('2027-02-10', 1), row('2027-03-01', 1)]
  const march = drawnTile(films, three, { now: new Date(2027, 2, 1, 12) })
  eq([march.chart.value, march.value], [3, '3'], 'three of them')
  ok(march.chart.mark > 0 && march.chart.mark < 1, `where it should stand, marked (${march.chart.mark})`)
  eq(drawnTile(films, Array.from({ length: 30 }, (_, i) => row(`2027-01-${String(i + 1).padStart(2, '0')}`, 1)), { now: new Date(2027, 0, 31, 12) }).chart.value, 24, 'past the target the bar is full, never over')

  const km = (goal) => tracker('number', 'Run', { ...KM, goal })
  eq(drawnTile(km(reach(1000, { scope: 'current', period: 'month', cadence: { frequency: 'monthly' } })), [row('2026-10-02', 300), row('2026-10-15', 120)], { now: NOW }).kind, 'progress', 'a month’s total')
  eq(drawnTile(km(reach(5000)), [row('2026-10-15', 12)], { now: NOW }).kind, 'progress', 'a total in all')
  eq(drawnTile(km({ type: 'limit', direction: 'decrease', targetValue: 400, cadence: { frequency: 'monthly' } }), [row('2026-10-15', 12)], { now: NOW }).kind, 'progress', 'a limit for the month')
  const piano = tracker('time', 'Piano', { inputMethod: 'clock', goal: reach(36000) })
  eq(drawnTile(piano, [row('2026-10-15', 3600)], { now: NOW }).kind, 'progress', 'a time tracker with one bucket')
  eq(drawnTile(piano, [row('2026-10-15', 3600)], { now: NOW, liveSeconds: 600 }).chart.value, 4200, 'and its running clock counts')
  const swims = tracker('number', 'Swims', { inputMethod: 'toggle', goal: reach(50) })
  eq(drawnTile(swims, [row('2026-10-15', 1)], { now: NOW }).kind, 'progress', 'a yes or no counted to fifty')
  const cups = drawnTile(tracker('number', 'Cups', { inputMethod: 'counter', goal: reach(300) }), [row('2026-10-18', 4)], { now: NOW })
  eq([cups.kind, cups.action?.kind], ['progress', 'step'], 'a counter keeps its plus')
})

group('…and nothing else changes what it starts with', () => {
  const km = (goal) => tracker('number', 'Run', { ...KM, ...(goal ? { goal } : {}) })
  const list = [row('2026-10-15', 82), row('2026-10-17', 59)]
  eq(drawnTile(km(reach(200, { scope: 'current', period: 'week', cadence: { frequency: 'weekly' } })), list, { now: NOW }).kind, 'bars', 'a week’s total: its days')
  eq(drawnTile(km(reach(30, { scope: 'current', period: 'day', cadence: { frequency: 'daily' } })), list, { now: NOW }).kind, 'bars', 'a day’s: the week’s days')
  eq(drawnTile(km({ type: 'limit', direction: 'decrease', targetValue: 100, cadence: { frequency: 'weekly' } }), list, { now: NOW }).kind, 'bars', 'a limit for the week')
  eq(drawnTile(km(), list, { now: NOW }).kind, 'trend', 'a measurement: its month')
  eq(drawnTile(tracker('number', 'Stretch', { inputMethod: 'toggle', goal: { type: 'streak', cadence: { frequency: 'daily' } } }), [], { now: NOW }).kind, 'boxes', 'a streak: its days')
  eq(drawnTile(tracker('number', 'Mood', { inputMethod: 'rating', rating: { min: 1, max: 5 } }), [row('2026-10-15', 3)], { now: NOW }).kind, 'line', 'a rating: its line')
  const notes = tracker('list', 'Sketches', { inputMethod: 'note', goal: year(2026, 40) })
  eq(drawnTile(notes, [row('2026-10-15', 1, { note: 'The street' })], { now: NOW }).kind, 'quote', 'a journal: its last note, whatever its goal')
  ok(!outlastsWeek(null) && !outlastsWeek({ type: 'streak' }) && !outlastsWeek(reach(5, { aggregation: 'mean' })), 'no goal, a streak and an average don’t outlast a week')
  // Last week is asked for by name: always its days.
  const films = tracker('number', 'Films', { inputMethod: 'value', unit: 'films', goal: year(2026, 24) })
  eq(drawnTile(films, [row('2026-10-07', 1)], { now: NOW, weekOffset: -1 }).kind, 'bars', 'last week: the week’s days')
  eq(drawnTile(pick(films, 'year'), [row('2026-10-07', 1)], { now: NOW, weekOffset: -1 }).chart.values.length, 7, 'last week over a pick too')
})

// Yes or nos to do so many times a period (D-74). NOW is Sunday 18 October
// 2026: the week's last day, 14 days of the month to go, today among them.
const often = (times, frequency = 'monthly', value = {}) => tracker('number', 'Outing', { name: 'Outing', inputMethod: 'toggle', goal: { type: 'streak', cadence: { frequency, timesPerPeriod: times } }, ...value })
const yes = (...days) => days.map((d) => row(d, 1))

group('four times a month: this month, a slot for each time (D-74)', () => {
  const t = often(4)
  const at = (list) => {
    const m = drawnTile(t, list, { now: NOW })
    return [m.kind, m.value, m.unit, m.note, m.chart.days.join(' '), m.summary]
  }
  eq(at([]), ['times', '0', 'of 4 this month', '', 'todo todo todo todo', 'Outing, 0 of 4 this month'], 'none yet: four empty slots, never 0 months')
  eq(at(yes('2026-09-20')), ['times', '0', 'of 4 this month', '', 'todo todo todo todo', 'Outing, 0 of 4 this month'], 'last month’s one is last month’s')
  eq(at(yes('2026-10-05', '2026-10-18')), ['times', '2', 'of 4 this month', '', 'done done todo todo', 'Outing, 2 of 4 this month'], 'two done')
  eq(at([...yes('2026-10-05'), row('2026-10-06', 0)]), ['times', '1', 'of 4 this month', '', 'done todo todo todo', 'Outing, 1 of 4 this month'], 'a No is not a time done')
  const august = yes('2026-08-03', '2026-08-04', '2026-08-05', '2026-08-06')
  const september = yes('2026-09-01', '2026-09-02', '2026-09-08', '2026-09-30')
  eq(at([...august, ...september]), ['times', '0', 'of 4 this month', '2-month streak', 'todo todo todo todo', 'Outing, 0 of 4 this month, 2-month streak'], 'two whole months behind it')
  const met = yes('2026-10-01', '2026-10-02', '2026-10-03', '2026-10-04', '2026-10-05')
  eq(at([...september, ...met]), ['times', '5', 'of 4 this month', '2-month streak', 'done done done done', 'Outing, 5 of 4 this month, 2-month streak'], 'more than it asks for: the slots full, the count true')
  eq(at(met)[3], '', 'the first month kept is no streak yet')
})

group('its page, its row, Home and the check-in’s card agree', () => {
  const head = (t, list, now = NOW) => {
    const h = heroModel(t, list, { now, ctx: {} })
    return [h.label, h.value, h.unit, h.progress, h.slots?.days.join(' ') ?? null, h.note]
  }
  const t = often(4)
  eq(head(t, []), ['This month', '0', 'of 4 times', null, 'todo todo todo todo', '4 to go, 14 days left.'], 'none yet')
  eq(head(t, yes('2026-10-05', '2026-10-18'))[5], '2 to go, 13 days left.', 'done today: today is no longer one of the days left')
  eq(head(t, yes('2026-10-01', '2026-10-02', '2026-10-03', '2026-10-05'))[5], 'Done for this month.', 'enough')
  const met = [...yes('2026-09-01', '2026-09-02', '2026-09-08', '2026-09-30'), ...yes('2026-10-01', '2026-10-02', '2026-10-03', '2026-10-05')]
  eq(head(t, met)[5], 'Done for this month. 2-month streak.', 'and the month before')
  eq(head(t, [], new Date(2026, 9, 31, 9))[5], '4 to go, 1 day left.', 'the month’s last day')
  eq(head(t, yes('2026-10-31'), new Date(2026, 9, 31, 9))[5], '3 to go, no days left.', 'and done on it')
  eq(head(often(3, 'weekly'), yes('2026-10-13'))[5], '2 to go, 1 day left.', 'a week ends on Sunday')
  eq(head(often(3, 'weekly'), yes('2026-10-13'), new Date(2026, 9, 14, 9)), ['This week', '1', 'of 3 times', null, 'done todo todo', '2 to go, 5 days left.'], 'Wednesday')
  eq(head(often(12, 'yearly'), [])[5], '12 to go, 75 days left.', 'a year ends on 31 December')
  eq(weekStats(t, yes('2026-10-13'), NOW), [], 'no Days done of 7, and none missed')
  const list = yes('2026-10-05', '2026-10-13')
  eq([listReading(t, list, { now: NOW }), homeReading(t, list, NOW, {})], ['2 of 4 this month', '2 of 4 this month'], 'the list’s row and Home’s')
  eq([cardMeta(t, 'yesno', list, '2026-10-18'), cardMeta(t, 'yesno', list, '2026-10-13')], ['2 of 4 this month', '1 of 4 this month'], 'the card: where it stood before its day')
  eq(cardMeta(t, 'yesno', list, '2026-11-01'), '0 of 4 this month', 'and in its month')
  const win = { cols: ['12', '13', '14', '15', '16', '17', '18'].map((d) => ({ key: `2026-10-${d}` })) }
  eq(weekFigure(t, list, '1 of 7 days', win, NOW), '2 of 4 in Oct', 'the week’s table names the month')
  eq(weekFigure(often(3, 'weekly'), list, '', win, NOW), '1 of 3', 'a weekly one is the week’s')
  eq(timesInWeek(timesReading(often(12, 'yearly'), list, { now: NOW }), NOW), '2 of 12 in 2026', 'and a yearly one the year')
})

group('once a period is done or not yet', () => {
  const t = often(1, 'weekly')
  const at = (list) => {
    const m = drawnTile(t, list, { now: NOW })
    const h = heroModel(t, list, { now: NOW, ctx: {} })
    return [m.value, m.unit, m.chart.days.join(' '), listReading(t, list, { now: NOW }), h.label, h.value, h.unit, h.note]
  }
  eq(at([]), ['Not yet', 'this week', 'todo', 'Not done yet this week', 'This week', 'Not yet', '', '1 day left.'], 'not yet')
  eq(at(yes('2026-10-14')), ['Done', 'this week', 'done', 'Done this week', 'This week', 'Done', '', ''], 'done')
  eq(at(yes('2026-10-07', '2026-10-14'))[7], '2-week streak.', 'and the week before')
  eq(timesGoalOf(often(undefined)), { of: 1, freq: 'monthly', scope: 'month' }, 'no number said is once')
})

group('the slots: one row to ten, two to twenty, then a bar', () => {
  const columns = (n) => timesSlots(timesReading(often(n), yes('2026-10-05'), { now: NOW }))?.columns ?? null
  eq([1, 4, 10, 11, 15, MAX_SLOTS, MAX_SLOTS + 1].map(columns), [1, 4, 10, 6, 8, 10, null], 'the columns')
  const many = drawnTile(often(25), yes('2026-10-05', '2026-10-06'), { now: NOW })
  eq([many.kind, many.value, many.unit, many.chart], ['progress', '2', 'of 25 this month', { value: 2, max: 25 }], 'twenty-five a month: a bar')
  const head = heroModel(often(25), yes('2026-10-05', '2026-10-06'), { now: NOW, ctx: {} })
  eq([head.progress, head.slots], [{ value: 2, max: 25 }, undefined], 'and on its page')
})

group('its other pictures, last week, and what has no such goal', () => {
  const list = yes('2026-10-06', '2026-10-08', '2026-10-13')
  const t = often(4)
  const offered = tileViewOptions(t, list, { now: NOW })
  eq(offered.map((o) => o.label), ['Progress', 'This week', 'Last 12 weeks', 'This year', 'Just the figure'], 'its slots are its Progress, offered once')
  eq([...new Set(offered.map((o) => `${o.model.value} ${o.model.unit}`))], ['3 of 4 this month'], 'the same figure over each')
  eq(drawnTile(pick(t, 'week'), list, { now: NOW }).chart.days.join(' '), 'missed done missed missed missed missed pending', 'This week: its days')
  eq(drawnTile(pick(t, 'progress'), list, { now: NOW }).kind, 'times', 'a pick of Progress is the slots')
  const last = (x) => {
    const m = drawnTile(x, list, { now: NOW, weekOffset: -1 })
    return [m.kind, m.value, m.unit]
  }
  eq([last(t), last(often(3, 'weekly'))], [['boxes', '2', 'of 7 days'], ['boxes', '2', 'of 3']], 'last week: its days, of the times a weekly one asks for')
  const none = [
    often(1, 'daily'),
    often(4, 'monthly', { goal: null }),
    often(4, 'monthly', { goal: { type: 'streak', cadence: { frequency: 'monthly', timesPerPeriod: 4, rate: 80 } } }),
    often(4, 'monthly', { inputMethod: 'counter' }),
    tracker('dataset', 'Gym', { goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } } }),
  ]
  eq(none.map((x) => [timesGoalOf(x), timesReading(x, list, { now: NOW })]), none.map(() => [null, null]), 'every day, no goal, a share of the months, a count and a form read as they did')
  const r = timesReading(t, list, { now: NOW })
  eq([timesWords(r), timesNote(r), timesStreak(r)], ['3 of 4 this month', '1 to go, 14 days left.', ''], 'the words alone')
})

group('the progress tile says what the tracker’s page says', () => {
  const lists = [row('2026-09-30', 95), row('2026-10-02', 300), row('2026-10-15', 123)]
  const goals = [reach(1000), reach(1000, { scope: 'current', period: 'month', cadence: { frequency: 'monthly' } }), reach(400), year(2026, 2000)]
  for (const goal of goals) {
    const t = tracker('number', 'Run', { ...KM, goal })
    const tile = goalTile(t, lists, { now: NOW })
    const hero = heroModel(t, lists, { now: NOW, ctx: {} })
    eq([tile.value, tile.unit], [hero.value, hero.unit], `figure of ${JSON.stringify(goal).slice(0, 90)}`)
  }
  const none = (goal, list = lists) => goalTile(tracker('number', 'X', { inputMethod: 'value', unit: 'kg', ...(goal ? { goal } : {}) }), list, { now: NOW })
  eq(none(null), null, 'no goal: none')
  eq(none({ type: 'streak', cadence: { frequency: 'daily' } }), null, 'a streak: none')
  eq(none({ type: 'range', min: 60, max: 70 }), null, 'a range: none')
  eq(none({ type: 'reach', direction: 'decrease', aggregation: 'latest', targetValue: 60 }), null, 'a goal coming down: none')
  eq(none({ type: 'limit', direction: 'decrease', targetValue: 0, cadence: { frequency: 'weekly' } }), null, 'a limit of none: none')
  eq(none({ type: 'reach', direction: 'increase', aggregation: 'latest', targetValue: 90 }, []), null, 'a reading never taken: none, not a 0')
  eq(goalTile(tracker('project', 'Shed', { milestones: [] }), [], { now: NOW }), null, 'a project with no steps: none')
})

group('what is offered, the one it starts with first', () => {
  const list = [row('2026-10-15', 82), row('2026-10-17', 59)]
  const run = tracker('number', 'Run', { ...KM, goal: reach(200, { scope: 'current', period: 'week', cadence: { frequency: 'weekly' } }) })
  eq(ids(run, list), ['', 'progress', 'calendar', 'year', 'figure'], 'a weekly total')
  eq(labels(run, list)[0], 'This week', 'its first is named for what it is')
  const books = tracker('number', 'Books', { inputMethod: 'value', unit: 'books', connection: BOOKHIVE, goal: year(2026, 24) })
  eq(labels(books, [row('2026-10-07', 1)]), ['Progress', 'This week', 'Last 12 weeks', 'This year', 'Just the figure'], 'Books with a yearly goal')
  eq(labels(tracker('number', 'Weight', { inputMethod: 'value', unit: 'kg' }), [row('2026-10-02', 71.9), row('2026-10-15', 71.4)]), ['This month', 'This year', 'Just the figure'], 'a measurement: no days to add up')
  eq(labels(tracker('number', 'Mood', { inputMethod: 'rating', rating: { min: 1, max: 5 } }), [row('2026-10-02', 3), row('2026-10-15', 4)]), ['This week', 'Last 12 weeks', 'This year', 'Just the figure'], 'a rating')
  eq(labels(tracker('list', 'Garden', { inputMethod: 'note' }), [row('2026-10-15', 1, { note: 'Garlic' })]), ['The last note', 'This week', 'Last 12 weeks', 'This year', 'Just the figure'], 'a journal')
  const shed = tracker('project', 'Shed', { milestones: [{ id: 'a', title: 'a', done: true }, { id: 'b', title: 'b', done: false }] })
  eq(labels(shed, []), ['Every step', 'Progress', 'Just the figure'], 'a project: no days')
  const water = tracker('number', 'Water', { inputMethod: 'counter', unit: 'glasses', presets: [], goal: reach(8, { scope: 'current', period: 'day', cadence: { frequency: 'daily' } }) })
  eq(labels(water, [row('2026-10-18', 5)])[0], 'Today', 'a daily count: today’s ring')
  for (const t of [run, books, shed, water]) {
    const seen = labels(t, list)
    eq(new Set(seen).size, seen.length, `${t.value.name}: no label twice`)
    for (const o of tileViewOptions(t, list, { now: NOW })) ok(!!o.model && (o.id === '' || o.id === 'figure' || !!o.model.chart || o.id === 'year'), `${t.value.name} ${o.label}: has a tile`)
  }
})

group('a pick, and one that can’t be drawn', () => {
  const list = [row('2026-10-15', 82), row('2026-10-17', 59)]
  const run = tracker('number', 'Run', { ...KM, goal: reach(200, { scope: 'current', period: 'week', cadence: { frequency: 'weekly' } }) })
  for (const o of tileViewOptions(run, list, { now: NOW })) {
    if (!o.id) eq(drawnTile(run, list, { now: NOW }), tileModel(run, list, { now: NOW }), 'no pick: the tile it starts with')
    else eq(drawnTile(pick(run, o.id), list, { now: NOW }).kind, o.model.kind, `${o.id} is drawn as it was offered`)
  }
  eq(drawnTile(pick(run, 'week'), list, { now: NOW }), tileModel(run, list, { now: NOW }), 'the one it starts with, picked by its name')
  eq(pickedView(pick(run, 'week'), tileViewOptions(run, list, { now: NOW })), '', '…is the first option')
  eq(tileViewOf(pick(run, 'pie')), '', 'a word this app doesn’t know')
  eq(drawnTile(pick(run, 'pie'), list, { now: NOW }).kind, 'bars', '…draws what it starts with')
  const open = tracker('number', 'Walks', { inputMethod: 'toggle', tile: 'progress' })
  eq(drawnTile(open, [], { now: NOW }).kind, 'boxes', 'progress with its goal gone')
  eq(pickedView(open, tileViewOptions(open, [], { now: NOW })), '', '…and the sheet shows the first one picked')
  eq(drawnTile(tracker('number', 'Weight', { inputMethod: 'value', unit: 'kg', tile: 'calendar' }), list, { now: NOW }).kind, 'trend', 'a calendar of a measurement')
  // One fact: the figure is the tracker's, whatever is under it.
  const heads = tileViewOptions(run, list, { now: NOW }).map((o) => [o.model.value, o.model.unit])
  ok(heads.every((h) => JSON.stringify(h) === JSON.stringify(heads[0])), `the same headline under each: ${JSON.stringify(heads)}`)
  eq(words(drawnTile(pick(run, 'year'), list, { now: NOW })), ['14.1', 'of 20 km', '5.9 km to go this week'], 'a week’s figure over the year says which week')
  eq(drawnTile(pick(run, 'figure'), list, { now: NOW }).chart, null, 'the figure alone: no chart')
})

group('the calendar and the year, counted by hand', () => {
  const run = tracker('number', 'Run', { ...KM, goal: reach(200, { scope: 'current', period: 'week', cadence: { frequency: 'weekly' } }) })
  // Twelve weeks to Sunday 18 October start on Monday 27 July.
  const list = [row('2025-10-15', 990), row('2026-07-26', 70), row('2026-07-27', 40), row('2026-10-15', 80), row('2026-10-18', 20)]
  const cal = drawnTile(pick(run, 'calendar'), list, { now: NOW })
  const cells = cal.chart.cols.flatMap((c) => c.days || c.cells || c).filter((c) => c && c.key)
  eq([cal.kind, cal.chart.cols.length, cells.length], ['heat', CALENDAR_WEEKS, CALENDAR_WEEKS * 7], 'twelve weeks of seven days')
  eq([cells[0].key, cells[cells.length - 1].key], ['2026-07-27', '2026-10-18'], 'from a Monday to this week’s Sunday')
  ok(/: 3 days with something logged$/.test(cal.chart.label), `said in words, the day before the first left out (${cal.chart.label})`)

  const y = drawnTile(pick(run, 'year'), list, { now: NOW }).chart
  eq(y.values, [null, null, null, null, null, null, 11, null, null, 10, null, null], 'a bar a month: July 11, October 10, nothing of last year')
  eq([y.todayIndex, y.lettered, y.labels.length], [9, true, 12], 'this month marked, its letters kept')
  ok(/by month in 2026: July 11 km, October 10 km$/.test(y.label), y.label)

  // A rating's year: each reading, then a week at a time once they span eight weeks.
  const mood = tracker('number', 'Mood', { inputMethod: 'rating', rating: { min: 1, max: 5 }, tile: 'year' })
  eq(drawnTile(mood, [row('2026-10-02', 3), row('2026-10-05', 5), row('2026-10-15', 4)], { now: NOW }).chart.values, [3, 5, 4], 'a few readings: each of them')
  const weekly = []
  for (let i = 0; i < 8; i += 1) {
    const d = new Date(2026, 7, 24 + i * 7)
    const key = (o) => `2026-${String(new Date(d.getTime() + o * 864e5).getMonth() + 1).padStart(2, '0')}-${String(new Date(d.getTime() + o * 864e5).getDate()).padStart(2, '0')}`
    weekly.push(row(key(0), 1), row(key(2), 4))
  }
  eq(drawnTile(mood, weekly, { now: NOW }).chart.values, Array(8).fill(2.5), 'eight weeks of them: each week’s average')
  eq(drawnTile(mood, [row('2026-10-02', 3)], { now: NOW }).chart, null, 'one reading draws no line')

  const weight = tracker('number', 'Weight', { inputMethod: 'value', unit: 'kg', tile: 'year' })
  eq(words(drawnTile(weight, [row('2025-12-01', 90), row('2026-01-05', 74), row('2026-10-15', 71)], { now: NOW })), ['71', 'kg', '−3 kg this year'], 'a weight’s year says the year’s change')
  const reading = tracker('time', 'Reading', { inputMethod: 'clock', tile: 'year' })
  eq(drawnTile(reading, [row('2026-10-15', 3600)], { now: NOW, liveSeconds: 60 }).chart.values[9], 3660, 'the running clock counts toward its month')
})

group('a private column is never drawn before its values are read', () => {
  const fields = [{ key: 'reps', label: 'Reps', type: 'number', visibility: 'private' }, { key: 'note', label: 'Note', type: 'text' }]
  const form = tracker('dataset', 'Lifts', { inputMethod: 'form', fields, goal: reach(500, { basis: 'field', key: 'reps' }) })
  const list = [row('2026-10-15', undefined, { fields: [{ key: 'note', text: 'ok' }] })]
  const held = ids(form, list, NOW, { ctx: { partsState: { read: false, reachable: true } } })
  ok(!held.includes('progress') && !held.includes('week') && !held.includes('year'), `while they wait, nothing counted from them is offered (${held})`)
  eq(drawnTile(pick(form, 'year'), list, { now: NOW, ctx: { partsState: { read: false, reachable: true } } }).kind, 'session', 'a pick waits as the tile it starts with, never a year of nothing')
  const whole = [row('2026-10-15', undefined, { fields: [{ key: 'reps', value: 40 }] })]
  ok(ids(form, whole, NOW, { ctx: { partsState: { read: true, reachable: true } } }).includes('year'), 'read, they are')
})

group('the lexicon and the app name the same pictures', () => {
  for (const s of ['number', 'time', 'list', 'dataset', 'game', 'project']) {
    const doc = JSON.parse(readFileSync(new URL(`../lexicons/app.ethogram.${s}.json`, import.meta.url), 'utf8'))
    eq(doc.defs.main.record.properties.tile?.knownValues, [...TILE_VIEWS], s)
  }
})

console.log(`\n${checks - failures} of ${checks} checks passed`)
process.exit(failures ? 1 : 0)
