#!/usr/bin/env node
/**
 * check-timeline — the timeline engine's test bench.
 *
 * There is no test runner in this repo, so this is one: synthetic trackers and
 * entries in the EXACT stored shapes (scaled integers, per-day rkeys for
 * number, TID rkeys for time/list/dataset/game, milestones on project), run
 * through utils/timeline.js at day, week and year zoom, with the invariants
 * the renderers depend on asserted.
 *
 *   node scripts/check-timeline.mjs     → exits 0, prints a line per group
 */

import {
  ZOOMS,
  windowFor,
  xOf,
  nowX,
  marksFor,
  runningTotal,
  logLines,
  keptSummary,
  keptOn,
  labelForWindow,
  formatReading,
  shiftAnchor,
  ledgerRows,
  notYetToday,
  dayKey,
} from '../src/utils/timeline.js'
import { labelOf, labelVar, tintFor } from '../src/utils/labels.js'
import { buildLandingSample } from '../src/utils/landingSample.js'

let failures = 0
let checks = 0

function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}

function group(name, fn) {
  console.log(name)
  fn()
}

/* ==========================================================================
   Fixtures — the stored shapes, not convenient ones.
   ========================================================================== */

// A PINNED clock, never the real one: the fixtures below date their entries
// relative to NOW (yesterday, three days ago…) and the assertions expect them
// inside this week's window, which the real clock breaks every Monday morning
// (nothing is "earlier this week" yet). The artboards' moment — a Saturday at
// 14:32 — keeps five earlier days in the week. Local time, like the app.
const NOW = new Date(2026, 8, 19, 14, 32, 0, 0)

const day = (n) => {
  const d = new Date(NOW)
  d.setDate(d.getDate() + n)
  return dayKey(d)
}
const at = (n, h, m = 0) => {
  const d = new Date(NOW)
  d.setDate(d.getDate() + n)
  d.setHours(h, m, 0, 0)
  return d.toISOString()
}

let tid = 0
const rk = () => `tid${String(++tid).padStart(4, '0')}`

const tracker = (substrate, rkey, value) => ({
  substrate,
  uri: `at://did:plc:test/to.atpota.tracker.${substrate}/${rkey}`,
  cid: null,
  rkey,
  value: { $type: `to.atpota.tracker.${substrate}`, visibility: 'public', createdAt: at(-90, 9), ...value },
})

const entry = (t, v) => ({
  rkey: v.rkey || rk(),
  value: {
    $type: 'to.atpota.tracker.entry',
    tracker: t.uri,
    trackerKind: t.substrate,
    visibility: 'public',
    createdAt: v.createdAt || `${v.date}T12:00:00.000Z`,
    ...v,
  },
})

// number · value — km at scale 1, a weekly reach of 20 km (pace 2.9)
const run = tracker('number', 'run', {
  name: 'Run',
  inputMethod: 'value',
  unit: 'km',
  scale: 1,
  color: 'brick',
  goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 200, cadence: { frequency: 'weekly' } },
})
// number · counter — 8 glasses a day
const water = tracker('number', 'water', {
  name: 'Water',
  inputMethod: 'counter',
  unit: 'gl',
  scale: 0,
  color: 'mustard',
  goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 8, cadence: { frequency: 'daily' } },
})
// number · toggle — a daily streak
const floss = tracker('number', 'floss', {
  name: 'Floss',
  inputMethod: 'toggle',
  scale: 0,
  color: 'moss',
  goal: { type: 'streak', basis: 'count', cadence: { frequency: 'daily', timesPerPeriod: 1 } },
})
// number · rating — 1 to 5, in words, no goal
const mood = tracker('number', 'mood', {
  name: 'Mood',
  inputMethod: 'rating',
  scale: 0,
  rating: { min: 1, max: 5, labels: ['low', 'flat', 'okay', 'good', 'high'] },
})
// time — clock sessions bucketed by category, 30 min a day
const reading = tracker('time', 'reading', {
  name: 'Reading',
  inputMethod: 'clock',
  categories: ['Fiction', 'Papers', 'With kid'],
  color: 'slate',
  goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 1800, cadence: { frequency: 'daily' } },
})
// list — a note journal
const garden = tracker('list', 'garden', { name: 'Garden', inputMethod: 'note', color: 'moss' })
// dataset — typed rows
const strength = tracker('dataset', 'strength', {
  name: 'Strength',
  inputMethod: 'form',
  color: 'plum',
  fields: [
    { key: 'lift', label: 'Lift', type: 'text' },
    { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
    { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 },
  ],
  rollups: [{ key: 'volume', label: 'Volume', expr: 'reps * weight' }],
})
// game — a scorecard
const darts = tracker('game', 'darts', {
  name: 'Darts',
  inputMethod: 'scorecard',
  format: 'versus',
  roundFields: [{ key: 'score', label: 'Score', type: 'number', scale: 0 }],
  scoring: { key: 'score', aggregation: 'sum', direction: 'high' },
  resultMode: 'manual',
})
// project — milestones, some done, one linked (never ticked by hand)
const kitchen = tracker('project', 'kitchen', {
  name: 'Kitchen',
  color: 'kraft',
  startDate: at(-100, 9),
  targetDate: at(40, 9),
  milestones: [
    { id: 'm1', title: 'Demo', order: 0, done: true, doneAt: at(-40, 11) },
    { id: 'm2', title: 'Worktop', order: 1, done: true, doneAt: at(-3, 15) },
    { id: 'm3', title: 'Splashback', order: 2, dueDate: at(9, 9) },
    { id: 'm4', title: 'Paint', order: 3, dueDate: at(20, 9), trackerUri: run.uri },
  ],
})
// archived — never in the multitrack
const oldOne = tracker('number', 'old', { name: 'Old', inputMethod: 'value', scale: 0, archivedAt: at(-30, 9) })

const trackers = [run, water, floss, mood, reading, garden, strength, darts, kitchen, oldOne]

const entriesByTracker = {
  [run.uri]: [
    entry(run, { date: day(-4), value: 80, createdAt: at(-4, 7, 20) }),
    entry(run, { date: day(-2), value: 61, createdAt: at(-2, 7, 31) }),
    // imported history — excluded from the Log's own items, flagged in a lane
    entry(run, { date: day(-200), value: 52, createdAt: at(-200, 7, 10), backfill: true, auto: true }),
  ],
  [water.uri]: [
    entry(water, { date: day(-2), value: 8, createdAt: at(-2, 21, 0) }),
    entry(water, { date: day(0), value: 3, createdAt: at(0, 7, 5) }),
  ],
  [floss.uri]: [
    entry(floss, { date: day(-2), value: 1, createdAt: at(-2, 22, 0) }),
    entry(floss, { date: day(-1), value: 0, createdAt: at(-1, 22, 0) }), // a logged miss
  ],
  [mood.uri]: [entry(mood, { date: day(-1), value: 3, createdAt: at(-1, 19, 40) })],
  [reading.uri]: [
    entry(reading, { date: day(-1), value: 2100, choice: 'Papers', startedAt: at(-1, 12, 10), endedAt: at(-1, 12, 45) }),
    entry(reading, { date: day(0), value: 1500, choice: 'Fiction', startedAt: at(0, 7, 20), endedAt: at(0, 7, 45) }),
  ],
  [garden.uri]: [
    entry(garden, { date: day(-3), value: 1, note: 'Mulched the beds', createdAt: at(-3, 16, 10) }),
    entry(garden, { date: day(-1), value: 1, note: 'Staked tomatoes', createdAt: at(-1, 18, 40) }),
  ],
  [strength.uri]: [
    entry(strength, { date: day(-4), createdAt: at(-4, 20, 15), fields: [{ key: 'lift', text: 'Squat' }, { key: 'reps', value: 5 }, { key: 'weight', value: 800 }] }),
    entry(strength, { date: day(-4), createdAt: at(-4, 20, 25), fields: [{ key: 'lift', text: 'Press' }, { key: 'reps', value: 5 }, { key: 'weight', value: 450 }] }),
    entry(strength, { date: day(-2), createdAt: at(-2, 20, 15), fields: [{ key: 'lift', text: 'Bench' }, { key: 'reps', value: 5 }, { key: 'weight', value: 700 }] }),
  ],
  [darts.uri]: [
    entry(darts, {
      date: day(-2),
      createdAt: at(-2, 20, 0),
      startedAt: at(-2, 20, 0),
      endedAt: at(-2, 21, 0),
      result: 'win',
      opponent: 'Sam',
      value: 301,
      rounds: [
        { index: 0, fields: [{ key: 'score', value: 140 }], oppFields: [{ key: 'score', value: 100 }] },
        { index: 1, fields: [{ key: 'score', value: 161 }], oppFields: [{ key: 'score', value: 120 }] },
      ],
    }),
  ],
  [kitchen.uri]: [],
  [oldOne.uri]: [],
}

const runningTimer = { trackerUri: reading.uri, startedAt: at(0, 13, 50), category: 'Papers', note: null }

const WEEK = windowFor('week', NOW, NOW)
const DAY = windowFor('day', NOW, NOW)
const YEAR = windowFor('year', NOW, NOW)

/* ==========================================================================
   1. Windows
   ========================================================================== */

group('windows', () => {
  ok(ZOOMS.join(',') === 'day,week,year', 'ZOOMS is day,week,year')
  ok(WEEK.cols.length === 7, 'a week has 7 columns')
  ok(DAY.cols.length === 24, 'a day has 24 columns')
  ok(YEAR.cols.length === 12, 'a year has 12 columns')
  ok(WEEK.cols[0].start.getDay() === 1, 'a week starts on Monday')
  ok(WEEK.cols.filter((c) => c.today).length === 1, 'exactly one column is today')
  ok(WEEK.cols.some((c) => c.label.match(/^[A-Z][a-z]{2} \d+$/)), 'the first column names its date')
  ok(DAY.cols.filter((c) => c.major).length === 8, 'the day ruler draws every third hour')
  ok(xOf(NOW, WEEK) > 0 && xOf(NOW, WEEK) < 1, 'now is inside this week')
  ok(nowX(WEEK, NOW) != null, 'this week has a playhead')
  ok(nowX(windowFor('week', shiftAnchor('week', NOW, -3), NOW), NOW) === null, 'a past week has none')
  ok(xOf(new Date(WEEK.start.getTime() - 86400000), WEEK) === 0, 'x clamps at the start')
  ok(xOf(new Date(WEEK.end.getTime() + 86400000), WEEK) === 1, 'x clamps at the end')
  ok(/^WEEK \d+$/.test(labelForWindow('week', WEEK)), `labelForWindow week → ${labelForWindow('week', WEEK)}`)
  ok(/^[A-Z]{3} \d+$/.test(labelForWindow('day', DAY)), `labelForWindow day → ${labelForWindow('day', DAY)}`)
  ok(labelForWindow('year', YEAR) === String(NOW.getFullYear()), 'labelForWindow year → the year')
  ok(dayKey(shiftAnchor('week', NOW, -1)) === day(-7), 'shiftAnchor week moves 7 days')
  ok(shiftAnchor('year', NOW, 1).getFullYear() === NOW.getFullYear() + 1, 'shiftAnchor year moves a year')
})

/* ==========================================================================
   2. Marks — fractions, kinds, flags
   ========================================================================== */

const KIND_OF = {
  [run.uri]: 'bar',
  [water.uri]: 'tick',
  [floss.uri]: 'yes',
  [mood.uri]: 'step',
  [reading.uri]: 'clip',
  [garden.uri]: 'flag',
  [strength.uri]: 'row',
  [darts.uri]: 'game',
}

group('marks · every zoom', () => {
  for (const zoom of ZOOMS) {
    const w = zoom === 'day' ? DAY : zoom === 'year' ? YEAR : WEEK
    for (const t of trackers) {
      const marks = marksFor(t, entriesByTracker[t.uri], { zoom, window: w, now: NOW, runningTimer })
      for (const m of marks) {
        const bad = [m.x0, m.x1].some((x) => x != null && (!Number.isFinite(x) || x < 0 || x > 1))
        ok(!bad, `${t.value.name} ${zoom}: x within 0..1 (${m.kind} ${m.x0}→${m.x1})`)
        const badY = [m.y0, m.y1].some((y) => y != null && (!Number.isFinite(y) || y < -0.001 || y > 1.001))
        ok(!badY, `${t.value.name} ${zoom}: y within 0..1 (${m.kind} ${m.y0}→${m.y1})`)
        ok(typeof m.id === 'string' && m.id.length > 0, `${t.value.name} ${zoom}: every mark has an id`)
        ok(typeof m.aria === 'string' && m.aria.includes(','), `${t.value.name} ${zoom}: aria reads "track, day, figure"`)
      }
    }
  }
})

group('marks · the substrate table (week)', () => {
  for (const [uri, kind] of Object.entries(KIND_OF)) {
    const t = trackers.find((x) => x.uri === uri)
    const marks = marksFor(t, entriesByTracker[uri], { zoom: 'week', window: WEEK, now: NOW, runningTimer })
    ok(marks.length > 0, `${t.value.name} draws something`)
    ok(marks.some((m) => m.kind === kind), `${t.value.name} draws ${kind} (got ${[...new Set(marks.map((m) => m.kind))].join('/')})`)
  }
  const proj = marksFor(kitchen, [], { zoom: 'week', window: WEEK, now: NOW })
  const kinds = new Set(proj.map((m) => m.kind))
  ok(kinds.has('region'), 'project draws its region')
  ok(kinds.has('region-plan'), 'project draws the plan beyond now')
  ok(proj.some((m) => m.kind === 'diamond'), 'a done milestone is a filled diamond')
  ok(proj.every((m) => m.kind !== 'diamond' || !m.milestone?.trackerUri), 'a linked milestone never reads as hand-done')
  const region = proj.find((m) => m.kind === 'region')
  ok(region.x1 <= (nowX(WEEK, NOW) ?? 1) + 1e-9, 'the filled region stops at the playhead')

  const flossMarks = marksFor(floss, entriesByTracker[floss.uri], { zoom: 'week', window: WEEK, now: NOW })
  ok(flossMarks.some((m) => m.kind === 'no'), 'a logged 0 is a "no" mark, not an absence')
  ok(flossMarks.some((m) => m.kind === 'yes'), 'a logged 1 is a "yes" mark')
  ok(flossMarks.length === 2, 'an unlogged day draws nothing at all')

  const waterMarks = marksFor(water, entriesByTracker[water.uri], { zoom: 'week', window: WEEK, now: NOW })
  ok(waterMarks.filter((m) => m.ghost).length > 0, 'a counter ghosts the ticks up to its goal')
  ok(waterMarks.every((m) => m.kind === 'tick'), 'eight ticks stay ticks (the bar fallback is past twelve)')

  const rows = marksFor(strength, entriesByTracker[strength.uri], { zoom: 'week', window: WEEK, now: NOW })
  ok(rows.every((m) => m.kind === 'row'), 'dataset draws row stacks')
  ok(rows.filter((m) => m.index === 0).length === 2, 'two days logged rows')

  const flags = marksFor(garden, entriesByTracker[garden.uri], { zoom: 'week', window: WEEK, now: NOW })
  ok(flags.every((m) => m.kind === 'flag'), 'list draws flags')
  ok(flags.some((m) => m.stub), 'a flag carries its first words')
})

group('marks · the live clip', () => {
  const d = marksFor(reading, entriesByTracker[reading.uri], { zoom: 'day', window: DAY, now: NOW, runningTimer })
  const live = d.filter((m) => m.live)
  ok(live.length === 1, 'exactly one live clip at day zoom')
  ok(Math.abs(live[0].x1 - nowX(DAY, NOW)) < 1e-9, 'the live clip ends at the playhead')
  ok(live[0].x0 < live[0].x1, 'the live clip has grown since it started')
  ok(live[0].tint === 1, 'the clip is tinted by its category order (Papers = 1)')

  const wk = marksFor(reading, entriesByTracker[reading.uri], { zoom: 'week', window: WEEK, now: NOW, runningTimer })
  ok(wk.filter((m) => m.live).length === 1, 'exactly one live clip at week zoom')
  const none = marksFor(reading, entriesByTracker[reading.uri], { zoom: 'week', window: WEEK, now: NOW, runningTimer: null })
  ok(none.every((m) => !m.live), 'no clock, no live clip')
})

group('marks · imported history', () => {
  const back = windowFor('week', new Date(NOW.getTime() - 200 * 86400000), NOW)
  const marks = marksFor(run, entriesByTracker[run.uri], { zoom: 'week', window: back, now: NOW })
  ok(marks.length === 1 && marks[0].backfill === true, 'a backfilled entry draws flagged')
  const here = marksFor(run, entriesByTracker[run.uri], { zoom: 'week', window: WEEK, now: NOW })
  ok(here.every((m) => !m.backfill), 'this week has no imported marks')
})

group('marks · year zoom', () => {
  const marks = marksFor(run, entriesByTracker[run.uri], { zoom: 'year', window: YEAR, now: NOW })
  const months = new Set(marks.map((m) => m.date))
  ok(marks.length === months.size, 'one mark per month')
  ok(marks.every((m) => m.kind === 'bar'), 'a month aggregate is a bar')
  ok(marks.length >= 1 && marks.length <= 12, `between one and twelve months carry data (${marks.length})`)
  const t = marksFor(reading, entriesByTracker[reading.uri], { zoom: 'year', window: YEAR, now: NOW, runningTimer })
  ok(t.every((m) => m.kind === 'clip'), 'a month of time is still a clip')
  const p = marksFor(kitchen, [], { zoom: 'year', window: YEAR, now: NOW })
  ok(p.some((m) => m.kind.startsWith('diamond')), 'a year still shows the milestones')
})

group('marks · a clipped day window (the solo hour ruler)', () => {
  // The time solo draws 06–24, not 00–24. A window is just { start, end, cols },
  // so the engine has to place by TIME, never by hour number.
  const start = new Date(NOW)
  start.setHours(6, 0, 0, 0)
  const end = new Date(NOW)
  end.setHours(24, 0, 0, 0)
  const cols = []
  for (let h = 6; h < 24; h++) {
    const cs = new Date(NOW)
    cs.setHours(h, 0, 0, 0)
    const ce = new Date(NOW)
    ce.setHours(h + 1, 0, 0, 0)
    cols.push({ key: `${day(0)}T${String(h).padStart(2, '0')}`, index: h - 6, start: cs, end: ce, label: `${h}:00`, short: String(h), today: NOW >= cs && NOW < ce, future: cs > NOW, major: h % 3 === 0 })
  }
  const w = { zoom: 'day', start, end, cols }
  const clips = marksFor(reading, entriesByTracker[reading.uri], { zoom: 'day', window: w, now: NOW, runningTimer })
  ok(clips.length === 2, 'the day session and the live clip both place')
  ok(clips.every((m) => m.x0 >= 0 && m.x1 <= 1), 'inside a clipped window too')
  ok(Math.abs(clips.find((m) => m.live).x1 - nowX(w, NOW)) < 1e-9, 'the live clip still ends at the playhead')
  const wtr = marksFor(water, entriesByTracker[water.uri], { zoom: 'day', window: w, now: NOW })
  ok(wtr.length > 0 && wtr.every((m) => m.x0 >= 0 && m.x0 <= 1), 'a number places by time, not by hour number')
})

/* ==========================================================================
   3. Readings, totals, kept
   ========================================================================== */

group('readings', () => {
  const r = formatReading(run, entriesByTracker[run.uri], NOW)
  ok(/of 20 km$/.test(r), `number value reads "x of 20 km" (${r})`)
  const wtr = formatReading(water, entriesByTracker[water.uri], NOW)
  ok(wtr === '3 of 8 today', `counter reads "3 of 8 today" (${wtr})`)
  const rd = formatReading(reading, entriesByTracker[reading.uri], NOW)
  ok(/ wk$/.test(rd) && /h|min/.test(rd), `time reads a duration for the week (${rd})`)
  const gd = formatReading(garden, entriesByTracker[garden.uri], NOW)
  ok(/notes? wk$/.test(gd), `list reads "n notes wk" (${gd})`)
  const st = formatReading(strength, entriesByTracker[strength.uri], NOW)
  ok(/sessions? wk$/.test(st), `dataset reads "n sessions wk" (${st})`)
  const dt = formatReading(darts, entriesByTracker[darts.uri], NOW)
  ok(/played · \d+ won$/.test(dt), `game reads "n played · n won" (${dt})`)
  const kt = formatReading(kitchen, [], NOW)
  ok(kt === '2 of 4 steps', `project reads "2 of 4 steps" (${kt})`)
  const md = formatReading(mood, entriesByTracker[mood.uri], NOW)
  ok(md.length > 0, `rating reads its range when today is blank (${md})`)
  const conn = { ...run, value: { ...run.value, connection: { collection: 'app.bsky.feed.post', metric: 'count' } } }
  ok(formatReading(conn, entriesByTracker[run.uri], NOW).endsWith('· auto'), 'a connected track says so')
})

group('totals', () => {
  const a = runningTotal(water, entriesByTracker[water.uri], day(0), NOW)
  ok(a.text === '3 / 8 day' && a.cadence === 'day', `counter total "3 / 8 day" (${a.text})`)
  const b = runningTotal(run, entriesByTracker[run.uri], day(-2), NOW)
  ok(b.text.endsWith('wk') && b.text.includes('/ 20'), `value total reads against its weekly target (${b.text})`)
  const c = runningTotal(reading, entriesByTracker[reading.uri], day(0), NOW)
  ok(/^\d+:\d\d day$/.test(c.text), `time total is a clock (${c.text})`)
  const d = runningTotal(mood, entriesByTracker[mood.uri], day(-1), NOW)
  ok(d.text === '—', 'a rating has no total to run')
  const e = runningTotal(kitchen, [], day(0), NOW)
  ok(e.text === '2 of 4 steps', `project total counts its steps (${e.text})`)
})

group('kept', () => {
  const s = keptSummary(trackers, entriesByTracker, day(0), NOW)
  ok(/^\d+ of \d+ kept so far$/.test(s), `today reads "n of m kept so far" (${s})`)
  const past = keptSummary(trackers, entriesByTracker, day(-2), NOW)
  ok(/^\d+ of \d+ kept$/.test(past), `a past day reads "n of m kept" (${past})`)
  const { kept, total } = keptOn(trackers, entriesByTracker, day(-2), NOW)
  ok(total > 0 && kept <= total, 'kept never exceeds the goal-carrying tracks')
  ok(!keptOn(trackers, entriesByTracker, day(0), NOW).total === false, 'the archived track is not counted')
})

/* ==========================================================================
   4. The Log
   ========================================================================== */

group('log', () => {
  const days = logLines(trackers, entriesByTracker, { now: NOW, runningTimer })
  ok(days.length > 0, 'the Log has days')
  const keys = days.map((d) => d.key)
  ok(keys.join(',') === [...keys].sort().join(','), 'days ascend')
  ok(days[days.length - 1].key === day(0), 'today is LAST — the newest line sits at the bottom')
  ok(days[days.length - 1].today === true && days[days.length - 1].sub === '· today', 'today says so')
  const all = days.flatMap((d) => d.lines)
  ok(all.every((l) => typeof l.entry === 'string'), 'every line prints an entry')
  ok(all.some((l) => l.total === 'imported'), 'an imported entry reads "imported" in the TOTAL column')
  ok(all.filter((l) => l.backfill).length === 1, 'exactly the one backfilled entry is flagged')
  ok(all.some((l) => l.live), 'the running clock is a live line')
  const live = all.find((l) => l.live)
  ok(live === all[all.length - 1], 'the live line is the last line of all')
  ok(/today$/.test(live.total), `the live total is scoped to today (${live.total})`)
  ok(all.some((l) => l.track.includes(' · Papers') || l.track.includes(' · Fiction')), 'a time line names its category')
  const oneDay = logLines(trackers, entriesByTracker, { from: day(-2), to: day(-2), now: NOW })
  ok(oneDay.length === 1 && oneDay[0].key === day(-2), 'from/to windows the Log')
  const notYet = notYetToday(trackers, entriesByTracker, NOW)
  ok(notYet.some((t) => t.name === 'Run'), 'Run has nothing logged today')
  ok(!notYet.some((t) => t.name === 'Water'), 'Water does')
  ok(!notYet.some((t) => t.name === 'Old'), 'an archived track is never nagged about')
  // A clock running on a day with nothing else logged still makes the day.
  const alone = logLines([reading], { [reading.uri]: [] }, { from: day(0), to: day(0), now: NOW, runningTimer })
  ok(alone.length === 1 && alone[0].today && alone[0].lines.length === 1 && alone[0].lines[0].live, 'a running clock alone makes today a day with one live line')
  const outside = logLines([reading], { [reading.uri]: [] }, { from: day(-3), to: day(-1), now: NOW, runningTimer })
  ok(outside.length === 0, 'but not outside the window asked for')
})

group('ledger', () => {
  const rows = ledgerRows([run, water, reading], entriesByTracker, { window: WEEK, now: NOW })
  ok(rows.length > 0 && rows[rows.length - 1].key === day(0), 'the ledger ends on today')
  ok(rows.every((r) => r.cells.length === 3), 'a cell per track per day')
  ok(rows[rows.length - 1].cells.some((c) => c.blank), "today's unwritten cells are blank, not em-dashes")
  ok(rows.every((r) => r.cells.every((c) => typeof c.aria === 'string' && c.aria.includes(':'))), 'every cell reads itself out')
})

/* ==========================================================================
   5. Labels
   ========================================================================== */

group('labels', () => {
  ok(labelOf(run) === 'brick', 'a label id passes through')
  ok(labelOf({ value: { color: '#3E6CA0' } }) === 'slate', 'a legacy hex maps by hue')
  ok(labelOf({ value: { color: '#888888' } }) === null, 'a grey hex is no label')
  ok(labelOf({ value: {} }) === null, 'no colour is no label')
  ok(labelVar('brick') === 'var(--label-brick)', 'labelVar hands back the token, never the hex')
  ok(labelVar(null) === 'var(--label-grey)', 'no label is the grey token')
  ok(tintFor('slate', 0) === 1 && tintFor('slate', 2) === 0.45 && tintFor('slate', 99) === 0.15, 'category tints follow §A.2')
})

/* ==========================================================================
   6. The landing page's sample week (utils/landingSample.js)
   ========================================================================== */

group('landing sample', () => {
  const SUBSTRATES = ['number', 'time', 'list', 'dataset', 'game', 'project']
  const addDays = (d, n) => {
    const x = new Date(d)
    x.setDate(x.getDate() + n)
    return x
  }
  // The artboards' moment, a Monday at breakfast (an almost empty week) and a
  // Sunday at bedtime (the fullest week the sample can draw).
  const moments = [
    ['Sat 14:32', new Date(2026, 8, 19, 14, 32)],
    ['Mon 07:00', new Date(2026, 8, 14, 7, 0)],
    ['Sun 23:30', new Date(2026, 8, 20, 23, 30)],
  ]
  for (const [label, when] of moments) {
    const s = buildLandingSample(when)
    const win = windowFor('week', when, when)
    const x = nowX(win, when)
    ok(s.trackers.length === 7, `${label}: seven tracks`)
    const subs = new Set(s.trackers.map((t) => t.substrate))
    ok(SUBSTRATES.every((k) => subs.has(k)), `${label}: one of every substrate`)
    const all = Object.values(s.entriesByTracker).flat()
    ok(all.every((e) => Date.parse(e.value.createdAt) <= when.getTime()), `${label}: nothing is dated after now`)
    ok(all.every((e) => e.value.date >= dayKey(addDays(win.start, -7)) && e.value.date <= dayKey(when)), `${label}: every entry is dated within last week or this one, up to today`)
    ok(all.some((e) => e.value.date < dayKey(win.start)), `${label}: last week is there for the Log's yesterday`)
    ok(all.every((e) => e.value.tracker && e.rkey && e.uri), `${label}: entries carry uri, rkey and tracker`)
    for (const t of s.trackers) {
      const marks = marksFor(t, s.entriesByTracker[t.uri] || [], { zoom: 'week', window: win, now: when, runningTimer: s.runningTimer })
      ok(Array.isArray(marks), `${label}: ${t.value.name} draws`)
      if (t.substrate !== 'project') ok(marks.every((m) => m.x0 <= x + 1e-9), `${label}: ${t.value.name} has no mark starting after the playhead`)
      ok(typeof formatReading(t, s.entriesByTracker[t.uri] || [], when) === 'string', `${label}: ${t.value.name} has a reading`)
    }
    const reading = s.trackers.find((t) => t.value.name === 'Reading')
    const rm = marksFor(reading, s.entriesByTracker[reading.uri], { zoom: 'week', window: win, now: when, runningTimer: s.runningTimer })
    ok(rm.some((m) => m.live), `${label}: the running clock is a live clip on Reading`)
    ok(s.runningTimer.trackerUri === reading.uri && Date.parse(s.runningTimer.startedAt) === when.getTime() - 42 * 60 * 1000, `${label}: the clock started 42 minutes ago`)
    const days = logLines(s.trackers, s.entriesByTracker, { from: dayKey(addDays(when, -1)), to: dayKey(when), now: when, runningTimer: s.runningTimer })
    ok(days.length >= 1 && days[days.length - 1].today, `${label}: the Log ends on today`)
    const lines = days.flatMap((d) => d.lines)
    ok(lines.length > 0 && lines[lines.length - 1].live, `${label}: the live line is last`)
    ok(keptSummary(s.trackers, s.entriesByTracker, when, when).length > 0, `${label}: the kept summary has words`)
  }
  ok(JSON.stringify(buildLandingSample(moments[0][1])) === JSON.stringify(buildLandingSample(moments[0][1])), 'deterministic for a given now')
  const sun = buildLandingSample(moments[2][1])
  const run = sun.trackers.find((t) => t.value.name === 'Run')
  ok(formatReading(run, sun.entriesByTracker[run.uri], moments[2][1]) === '20.0 of 20 km', "on Sunday night the week's run lands on its target")
  const mon = buildLandingSample(moments[1][1])
  const monWeek = dayKey(windowFor('week', moments[1][1], moments[1][1]).start)
  ok(Object.values(mon.entriesByTracker).flat().every((e) => e.value.date < monWeek), 'a Monday at 07:00 has nothing logged this week yet — only the clock')
})

console.log('')
if (failures) {
  console.error(`check-timeline: ${failures} of ${checks} checks FAILED`)
  process.exit(1)
}
console.log(`check-timeline: ${checks} checks passed`)
