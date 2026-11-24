// F-sharing-log (06 §5.17; unit 2o of K2.8, its second part): what the
// web's own shareLog.js answers, so the Swift port
// (Util/Social/Share/ShareLog.swift) is checked against the JS row by row.
//
//   js-sharing-log.json      goalPeriodWords and logShareFigure, in
//                            Europe/London and en_GB (check-sharing's zone
//                            and locale)
//   js-sharing-log-de.json   logShareFigure again in de_DE, fewer rows, so
//                            the locale the numbers are written in is the
//                            one handed in
//
// logShareFigure reads the clock (`now`, passed in on every row), the zone
// (a time tracker's today, and every goal window and streak through
// goals.js and metrics.js) and the locale (formatNum). Its rows are the
// preview account's trackers (scripts/preview/fixture.mjs, the `dashboards`
// variant check-sharing reads, built at 20:20 on 18 October 2026) at a few
// moments, then trackers and entries drawn from a seeded generator
// (mulberry32), so a second run writes the same bytes.
//
// How a row is spelled:
// - `tracker` is a key into the file's `trackers`, `{ "preview": uri }` (a
//   tracker of preview-london-2026-10-18T2020.json's `dashboards` variant),
//   or null (the JS was handed none);
// - `entries` is a key into `entrySets`, `{ "preview": uri }` (that
//   tracker's entries in the same snapshot), or absent (`[]`);
// - `valueScaled` is absent where the JS was not given one;
// - `now` is an ISO instant; `result` is the JS's answer as it is.
// A tracker is `{ substrate, rkey, value }`, and an entry in a set is only
// its record's value, `{ date, value }`: logShareFigure reads no URI, no
// rkey and no `createdAt` (the Swift side gives each entry an rkey of its
// own). A number entry's `value` is a JSON number, `null` or absent, never
// a string (04 §6 question 6: the Swift metric pipeline reads a string
// there as none, on purpose).
// The Swift suite that reads these is ShareLogTests.

const PREVIEW_BUILT = '2026-10-18T20:20'
const PREVIEW_VARIANT = 'dashboards'

/* ---- the generator --------------------------------------------------------- */

function mulberry32(seed) {
  let a = seed >>> 0
  return () => {
    a = (a + 0x6d2b79f5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

function random(seed) {
  const next = mulberry32(seed)
  const int = (lo, hi) => lo + Math.floor(next() * (hi - lo + 1))
  const pick = (list) => list[int(0, list.length - 1)]
  return { next, int, pick, chance: (p) => next() < p }
}

// A row with the keys whose value is undefined left out, in the order given.
const row = (fields) => Object.fromEntries(Object.entries(fields).filter(([, v]) => v !== undefined))

// Stops when shareLog.js exports a name this file does not read, so a new
// function cannot go unported unnoticed.
function readsAll(fail, module, read) {
  for (const name of Object.keys(module)) if (!read.includes(name)) fail(`shareLog.js exports ${name}, which sharing-log.mjs does not read: add its rows, and its port`)
  for (const name of read) if (!(name in module)) fail(`shareLog.js no longer exports ${name}`)
}

const pad = (n) => String(n).padStart(2, '0')
const dayKey = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`
// A local wall time `YYYY-MM-DDTHH:MM` as a Date, in the zone the tool runs in.
const local = (s) => new Date(s)
const addDays = (d, n) => {
  const x = new Date(d)
  x.setDate(x.getDate() + n)
  return x
}

/* ---- goalPeriodWords ------------------------------------------------------------ */

const SCOPES = [undefined, 'current', 'all', 'Current', '', null, 1]
const PERIODS = [undefined, 'day', 'week', 'month', 'rolling', 'year', 'Week', '', null]
// Number(x) || 7 over every kind of value a record can hold.
const DAYS = [undefined, null, 0, 7, 14, 30, 1.5, -3, '14', ' 21 ', '0x10', 'x', '', true, false, [], [5], ['9'], [1, 2], {}, 1e21, 2 ** 53 + 2, 1e-7]

function periodRows(L) {
  const goals = [undefined, null, 'current', 5, true, [], [{ scope: 'current', period: 'week' }], {}]
  for (const scope of SCOPES) for (const period of PERIODS) goals.push(row({ scope, period }))
  for (const rollingWindowDays of DAYS) goals.push(row({ scope: 'current', period: 'rolling', rollingWindowDays }))
  // A window's days that are not the rolling one's are not read.
  goals.push({ scope: 'current', period: 'week', rollingWindowDays: 14 }, { scope: 'all', period: 'rolling', rollingWindowDays: 14 }, { period: 'rolling', rollingWindowDays: 14 })
  return goals.map((goal) => row({ goal, result: L.goalPeriodWords(goal) }))
}

/* ---- logShareFigure: the preview account -------------------------------------- */

// The moments the preview rows are read at, as local wall times: the
// account's own, its morning, the next day, the end of British Summer Time,
// a month on, the Monday before.
const PREVIEW_NOWS = ['2026-10-18T20:20', '2026-10-18T00:05', '2026-10-19T08:00', '2026-10-25T12:00', '2026-11-30T09:00', '2026-10-12T23:59']
const PREVIEW_SCALED = [0, 102, -5, 59, 3960, 7200, 1234567]

function previewRows(L, snapshot, { small }) {
  const out = []
  const nows = small ? PREVIEW_NOWS.slice(0, 2) : PREVIEW_NOWS
  for (const t of snapshot.trackers) {
    const entries = snapshot.entriesByTracker[t.uri] || []
    for (const at of nows) {
      const now = local(at)
      out.push({ tracker: { preview: t.uri }, entries: { preview: t.uri }, now: now.toISOString(), result: L.logShareFigure(t, entries, { now }) })
    }
    const now = local(PREVIEW_BUILT)
    // No entries at all, and each stored value standing in for the figure.
    out.push({ tracker: { preview: t.uri }, now: now.toISOString(), result: L.logShareFigure(t, [], { now }) })
    for (const valueScaled of small ? PREVIEW_SCALED.slice(0, 3) : PREVIEW_SCALED) {
      out.push({ tracker: { preview: t.uri }, entries: { preview: t.uri }, valueScaled, now: now.toISOString(), result: L.logShareFigure(t, entries, { valueScaled, now }) })
    }
  }
  return out
}

/* ---- logShareFigure: drawn trackers and entries --------------------------------- */

const UNITS = [undefined, '', 'km', 'glasses', 5, ' ', 'pages read']
const SCALES = [undefined, 0, 0, 1, 1, 2, '2', 7, -1, 2.5, true, null]
const FREQS = [undefined, 'daily', 'daily', 'weekly', 'monthly', 'yearly', 'fortnightly', '', 5]
const TIMES = [undefined, undefined, 1, 2, 3, '2', 0, 1.5]
const AGGS = [undefined, 'sum', 'sum', 'sum', 'mean', 'mean', 'latest', 'SUM', '', 'max', 0]
const TARGETS = [undefined, 0, 200, 200, 50, -5, '100', 12345, 1]
const GOAL_PERIODS = [undefined, 'day', 'day', 'week', 'week', 'week', 'month', 'month', 'rolling', 'rolling', 'year', 'Week', '']
const GOAL_SCOPES = [undefined, 'current', 'current', 'current', 'current', 'current', 'all', 'Current']
const ROLLING = [undefined, 7, 14, 0, '3', 'x']

function cadence(r) {
  return r.chance(0.8) ? row({ frequency: r.pick(FREQS), timesPerPeriod: r.pick(TIMES) }) : undefined
}

function windowed(r) {
  return { period: r.pick(GOAL_PERIODS), scope: r.pick(GOAL_SCOPES), rollingWindowDays: r.pick(ROLLING) }
}

function numberGoal(r) {
  switch (r.pick(['none', 'none', 'streak', 'streak', 'reach', 'reach', 'reach', 'reach', 'range', 'limit', 'limit', 'odd'])) {
    case 'none':
      return r.pick([undefined, null, {}, { type: null }, 'x', { aggregation: 'sum', period: 'week', scope: 'current' }])
    case 'streak':
      return row({ type: 'streak', cadence: cadence(r), aggregation: r.chance(0.2) ? 'sum' : undefined })
    case 'reach':
      return row({
        type: 'reach', aggregation: r.pick(AGGS), targetValue: r.pick(TARGETS), direction: r.pick([undefined, 'increase', 'decrease']),
        ...windowed(r), startValue: r.chance(0.15) ? 10 : undefined, cadence: r.chance(0.3) ? cadence(r) : undefined,
      })
    case 'range':
      return row({ type: 'range', min: r.pick([undefined, 10, '5', 0]), max: r.pick([undefined, 50, 1000]), aggregation: r.pick(AGGS), ...windowed(r) })
    case 'limit':
      return row({ type: 'limit', targetValue: r.pick([0, 0, 30, 100, undefined]), aggregation: r.pick(AGGS), ...windowed(r) })
    default:
      return row({ type: r.pick(['average', 'Reach', 5, '']), aggregation: 'sum', period: 'week', scope: 'current', targetValue: 100 })
  }
}

function timeGoal(r) {
  switch (r.pick(['none', 'none', 'streak', 'streak', 'reach', 'limit'])) {
    case 'none':
      return r.pick([undefined, null, {}, { type: null }])
    case 'streak':
      return row({ type: 'streak', cadence: cadence(r) })
    case 'reach':
      return row({ type: 'reach', aggregation: r.pick(['sum', 'mean', undefined]), targetValue: r.pick([3600, 0, 600]), ...windowed(r) })
    default:
      return row({ type: 'limit', targetValue: r.pick([1800, 0]), ...windowed(r) })
  }
}

function drawTracker(r, i) {
  const substrate = r.chance(0.06) ? r.pick(['list', 'dataset', 'game', 'project']) : r.pick(['number', 'number', 'time'])
  const rkey = `t${i}`
  if (substrate === 'number') {
    return { substrate, rkey, value: row({ name: `Number ${i}`, unit: r.pick(UNITS), scale: r.pick(SCALES), goal: numberGoal(r) }) }
  }
  if (substrate === 'time') return { substrate, rkey, value: row({ name: `Time ${i}`, goal: timeGoal(r) }) }
  // A goal on the other substrates is never read for a figure.
  return { substrate, rkey, value: row({ name: `Other ${i}`, unit: r.pick(UNITS), goal: r.pick([undefined, { type: 'streak' }, { type: 'reach', aggregation: 'sum', period: 'week', scope: 'current', targetValue: 3 }]) }) }
}

// A number entry's value: whole stored values (scale applies on reading),
// a fraction, none.
const NUMBER_VALUES = [0, 1, 1, 1, 2, 5, 10, 59, 84, 120, -3, 1234567, 2.5, null, undefined]
const SECONDS = [0, 59, 60, 600, 1800, 3600, 3960, 5400, 86400, null, undefined, -60, 2.5]
// Dates that are odd: none, null, junk, a day its month lacks (V8 rolls it
// on, and so does JSCalendar.parseLocal). Not one of the shorter forms V8
// also reads as a day ('2026-10'): the Swift calendar reads those as no day
// on purpose (01 §3.6), so a goal or a streak would differ.
const ODD_DATES = [undefined, null, 'bad', '2026-02-30', '']

// The entries' values (`{ date, value }`), in the order drawn: the reader
// takes them in the order given, as the JS does.
function drawEntries(r, base, time) {
  const n = r.chance(0.08) ? 0 : r.int(1, 12)
  const list = []
  for (let k = 0; k < n; k++) {
    let date
    if (r.chance(0.05)) date = r.pick(ODD_DATES)
    else date = dayKey(addDays(base, r.pick([0, 0, 0, 0, -1, -1, -2, -3, -4, -5, -6, -7, -8, -10, -14, -20, -30, -45, 1, 2])))
    list.push(row({ date, value: time ? r.pick(SECONDS) : r.pick(NUMBER_VALUES) }))
  }
  return list
}

// Entries on most days of the six weeks up to `base`, one or two a day.
function dense(r, base, time) {
  const list = []
  for (let d = -42; d <= 0; d++) {
    if (r.chance(0.12)) continue
    const date = dayKey(addDays(base, d))
    for (let k = 0, n = time && r.chance(0.3) ? 2 : 1; k < n; k++) {
      list.push({ date, value: time ? r.pick([600, 1200, 1800, 3600, 5400]) : r.pick([0, 1, 1, 2, 5, 10, 34, 59, 84]) })
    }
  }
  return list
}

// The moments the drawn rows are read at, as local wall times; each set of
// entries is drawn around one of them.
const NOWS = ['2026-10-18T20:20', '2026-10-18T00:00', '2026-10-19T00:30', '2026-10-25T01:30', '2026-10-31T23:59', '2026-11-01T12:00', '2026-03-29T03:00', '2026-01-01T00:00']
const SCALED = [0, 1, 102, -5, 59, 3600, 3960, 86399, 1234567, 2 ** 31, 2 ** 53]

function drawnRows(L, { times, seed, small }) {
  const r = random(20261124 + 77 + seed)
  const trackers = {}
  const entrySets = {}
  const rows = []
  // Every reach goal's aggregation in every window, then every streak's
  // cadence, over entries on most days of the six weeks before NOW_FRIENDS.
  const base = local(PREVIEW_BUILT)
  entrySets.denseNumber = dense(r, base, false)
  entrySets.denseTime = dense(r, base, true)
  const listed = []
  for (const aggregation of [undefined, 'sum', 'mean', 'latest', 'max']) {
    for (const [period, rollingWindowDays] of [['day'], ['week'], ['month'], ['rolling', 14], ['rolling'], ['year'], [undefined]]) {
      for (const scope of ['current', undefined]) {
        listed.push(['number', row({ type: 'reach', aggregation, targetValue: r.pick([200, 0, 50]), period, scope, rollingWindowDays })])
      }
    }
  }
  for (const frequency of [undefined, 'daily', 'weekly', 'monthly', 'yearly']) {
    for (const timesPerPeriod of [undefined, 2]) {
      for (const substrate of ['number', 'time']) listed.push([substrate, { type: 'streak', cadence: row({ frequency, timesPerPeriod }) }])
    }
  }
  for (const [n, [substrate, goal]] of listed.entries()) {
    const t = { substrate, rkey: `l${n}`, value: row({ name: `Listed ${n}`, unit: substrate === 'number' ? r.pick(['km', '', undefined]) : undefined, scale: substrate === 'number' ? r.pick([0, 1, 2]) : undefined, goal }) }
    trackers[t.rkey] = t
    const key = substrate === 'time' ? 'denseTime' : 'denseNumber'
    const entries = entrySets[key].map((value, k) => ({ rkey: `${key}e${k}`, value }))
    for (const now of small ? [base] : [base, addDays(base, 1)]) rows.push({ tracker: t.rkey, entries: key, now: now.toISOString(), result: L.logShareFigure(t, entries, { now }) })
  }

  const count = Math.round((small ? 30 : 100) * times)
  for (let i = 0; i < count; i++) {
    const t = drawTracker(r, i)
    trackers[t.rkey] = t
    // Two or three moments for each tracker, each with its own entries.
    for (let m = 0, moments = r.int(2, 3); m < moments; m++) {
      const at = r.pick(NOWS)
      const now = local(at)
      const key = `${t.rkey}m${m}`
      const time = t.substrate === 'time' ? !r.chance(0.1) : r.chance(0.1)
      const values = drawEntries(r, now, time)
      entrySets[key] = values
      const entries = values.map((value, k) => ({ rkey: `${key}e${k}`, value }))
      const valueScaled = r.chance(0.2) ? r.pick(SCALED) : undefined
      rows.push(row({ tracker: t.rkey, entries: key, valueScaled, now: now.toISOString(), result: L.logShareFigure(t, entries, row({ valueScaled, now })) }))
    }
  }
  // A unit that is a list: truthy, printing as "", so the JS still writes
  // its space ("8 ", "0  avg"). Not drawn, so the drawn rows keep their
  // bytes.
  const at = local(PREVIEW_BUILT)
  entrySets.listUnit = [{ date: dayKey(at), value: 8 }, { date: dayKey(addDays(at, -1)), value: 3 }]
  const listGoals = [undefined, { type: 'reach', aggregation: 'sum', targetValue: 50, period: 'week', scope: 'current' }, { type: 'reach', aggregation: 'sum' },
    { type: 'reach', aggregation: 'mean', period: 'week', scope: 'current' }, { type: 'reach' }, { type: 'limit', targetValue: 30 }, { type: 'range', min: 1, max: 9 }]
  for (const [n, unit] of [[], [''], [null], [[]]].entries()) {
    for (const [g, goal] of listGoals.entries()) {
      const t = { substrate: 'number', rkey: `u${n}g${g}`, value: row({ name: `List unit ${n}`, unit, goal }) }
      trackers[t.rkey] = t
      const entries = entrySets.listUnit.map((value, k) => ({ rkey: `listUnite${k}`, value }))
      rows.push({ tracker: t.rkey, entries: 'listUnit', now: at.toISOString(), result: L.logShareFigure(t, entries, { now: at }) })
      if (g === 0) rows.push({ tracker: t.rkey, entries: 'listUnit', valueScaled: 12, now: at.toISOString(), result: L.logShareFigure(t, entries, { valueScaled: 12, now: at }) })
    }
  }
  if (!rows.some((x) => / $/.test(x.result.valueText))) throw new Error('no list-unit row writes its space')

  // No tracker at all.
  const now = local(PREVIEW_BUILT)
  rows.push({ tracker: null, now: now.toISOString(), result: L.logShareFigure(null, [], { now }) })
  rows.push({ tracker: null, valueScaled: 102, now: now.toISOString(), result: L.logShareFigure(undefined, [], { valueScaled: 102, now }) })
  return { trackers, entrySets, rows }
}

/* ---- the files --------------------------------------------------------------------- */

async function sharingLog(load, fail, { times = 1, seed = 0, small = false } = {}) {
  const L = await load('src/utils/shareLog.js')
  readsAll(fail, L, ['goalPeriodWords', 'logShareFigure'])
  const { buildFixture, PREVIEW_DID } = await load('scripts/preview/fixture.mjs')
  const snapshot = buildFixture(PREVIEW_DID, local(PREVIEW_BUILT), { variant: PREVIEW_VARIANT }).snapshot

  // check-sharing's own cases (06 §5.17), so the file says them too.
  const run = snapshot.trackers.find((t) => t.value.name === 'Run')
  if (!run) fail('the preview account has no Run')
  const unscoped = { ...run, value: { ...run.value, goal: { ...run.value.goal, scope: undefined, period: undefined } } }
  const drawn = drawnRows(L, { times, seed, small })
  drawn.trackers['run-unscoped'] = JSON.parse(JSON.stringify(unscoped))
  const now = local(PREVIEW_BUILT)
  drawn.rows.unshift({ tracker: 'run-unscoped', entries: { preview: run.uri }, now: now.toISOString(), result: L.logShareFigure(unscoped, snapshot.entriesByTracker[run.uri] || [], { now }) })

  return {
    about:
      'shareLog.js. goalPeriodWords: `goal` is what it was handed (absent for undefined). logShareFigure: `tracker` is a key into `trackers`, `{ preview: uri }` (preview-london-2026-10-18T2020.json, variant `dashboards`) or null; `entries` a key into `entrySets`, `{ preview: uri }` (that tracker\'s entries in the same snapshot) or absent for []; `valueScaled` absent where none was given; `now` an ISO instant; `result` the JS answer.',
    preview: { file: 'preview-london-2026-10-18T2020', variant: PREVIEW_VARIANT, built: PREVIEW_BUILT },
    ...(small ? {} : { goalPeriodWords: periodRows(L) }),
    logShareFigure: [...previewRows(L, snapshot, { small }), ...drawn.rows],
    trackers: drawn.trackers,
    entrySets: drawn.entrySets,
  }
}

const FIXTURES = {
  'js-sharing-log': { run: (load, fail, more) => sharingLog(load, fail, more), locale: 'en_GB' },
  'js-sharing-log-de': { run: (load, fail, more) => sharingLog(load, fail, { ...more, small: true, seed: (more.seed || 0) + 500 }), locale: 'de_DE' },
}

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, { run, locale }] of Object.entries(FIXTURES)) {
    fixture(name, () => run(load, fail, {}), { zone: LONDON, locale, depth: 2 })
  }
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many drawn trackers from seeds moved on by `seed`. Nothing here writes
 * a file. A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs ShareLogTests with
 * TRACKERKIT_SHARING_FIXTURES naming that folder (JSSharingFixture.swift).
 * Run each name in Europe/London and the locale FIXTURES gives it.
 */
export const names = Object.keys(FIXTURES)
export const locales = Object.fromEntries(Object.entries(FIXTURES).map(([name, { locale }]) => [name, locale]))
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name].run(load, fail, { times, seed })
}
