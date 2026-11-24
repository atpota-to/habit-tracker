// F-readings (04 §2.11, §5.11; build unit 2g2): what the web's own
// readings.js answers, for the Swift port in Util/Readings.swift to be held
// against. (The two number voices, fmtReal and fmtShort, are in
// projects.mjs's js-projects-numbers*.json, unit 2g's.)
//
//   js-readings-bench.json            check-tracker-models' account (models-fixture.json) at its NOW, the
//                                     trackers its "readings" group adds, and the landing's sample week
//                                     (check-welcome's moments): every reader of every tracker
//   js-readings-drawn-<zone>.json     drawn accounts in London and in America/Santiago (whose clocks skip
//                                     and repeat midnight), at moments around the changes of clocks, month
//                                     ends and a New Year: every reader of every tracker, notYetToday
//   js-readings-items.json            entryText and itemReading of drawn feed rows, typedStored of typed
//                                     texts, nextCeiling, and time trackers whose values are text
//
// A project's linked steps are judged by the goal engine, which readings.js
// hands no moment there, so every call runs with the clock pinned to its
// case's `now` (`pinned`), which the Swift takes as `now`. project.js warns
// once per caller when a project is read without the trackers it links to;
// those warnings are held back here (ReadingsTests checks them by hand).
//
// Every case is on a list of awkward inputs or drawn from a seeded generator
// (mulberry32), so a second run writes the same bytes.
//
// How values are spelled. A number (`num`) is itself when it is a whole
// number JSON holds exactly, else the 16 hex digits of its bits, as a string.
// An instant is whole milliseconds since 1970. A tracker is in its persisted
// form ({ uri, rkey, substrate, value }), an entry is { rkey, value }.
//
// A row is only ever an input the Swift port is meant to answer as the JS
// does. Left out, as the Swift is narrower there on purpose (Readings.swift's
// header):
// - a `scale` that is not a whole number from 0 to 6 on a tracker (00 C-52),
//   and a `unit` that is no string (read as its text, as TrackerPage reads it);
// - a word looked up in a table that names a member of Object.prototype;
// - a number entry's `value` that is text (04 §6 question 6), and a `date`
//   that is not a day key on a tracker the goal engine reads (a number
//   tracker, or one a project links to);
// - a dataset row's `fields` that is truthy and no list, or holds `null`, and
//   a project's `milestones` that is a non-empty string (the JS throws);
// - a `date` handed to runningTotal that V8 reads only by its fallback
//   parser (`2026-10-1`; 01 §3.6);
// - a feed row's `substrate`, `title`, `note`, `choice`, `unit` or
//   `inputMethod` that is no string (FeedItem holds strings), and a `scale`
//   that is no whole number.
// Where the Swift answers in its own type, the suite says so: a quick input
// that is none of the four is `.value` there; a typed figure past `Int` is
// nil there; a lone surrogate the JS keeps at a cut is dropped there.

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

const view = new DataView(new ArrayBuffer(8))
const bitsOf = (x) => {
  view.setFloat64(0, x)
  return view.getBigUint64(0).toString(16).padStart(16, '0')
}
const num = (x) => (x == null ? null : Number.isInteger(x) && Math.abs(x) <= 2 ** 53 && !Object.is(x, -0) ? x : bitsOf(x))
const two = (n) => String(n).padStart(2, '0')
const keyOf = (d) => `${d.getFullYear()}-${two(d.getMonth() + 1)}-${two(d.getDate())}`

// `fn`'s answer with the global clock held at `at` (ms): `new Date()` and
// `Date.now()` answer that moment, for the JS that reads its own clock. A
// Date made outside is still a Date inside (readings.js asks
// `date instanceof Date`).
function pinned(at, fn) {
  const Real = Date
  class Pinned extends Real {
    constructor(...a) {
      super(...(a.length ? a : [at]))
    }
    static now() {
      return at
    }
    static [Symbol.hasInstance](x) {
      return x instanceof Real
    }
  }
  globalThis.Date = Pinned
  try {
    return fn()
  } finally {
    globalThis.Date = Real
  }
}

// project.js's warnings, held back while `fn` runs.
function quiet(fn) {
  const was = console.warn
  console.warn = () => {}
  try {
    return fn()
  } finally {
    console.warn = was
  }
}

// A lone surrogate the JS keeps where `firstWords` cuts a pair: a Swift
// String cannot hold one, and JSText.utf16Prefix drops it.
const LONE = /[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]/g
const whole = (s) => (typeof s === 'string' ? s.replace(LONE, '') : s)

/* ---- the modules ----------------------------------------------------------- */

const READERS = [
  'fmtReal', 'fmtShort', 'trackerReading', 'runningTotal', 'entryText', 'notYetToday', 'soloFigure', 'figureFor',
  'weekNumberFigures', 'quickInputFor', 'pickerBounds', 'typedStored', 'nextCeiling', 'numberWrite', 'itemReading',
]

// Every export is read by a builder below (fmtReal and fmtShort by
// projects.mjs); a new one stops the run, so it cannot go unported unnoticed.
async function modules(load, fail) {
  const readings = await load('src/utils/readings.js')
  const added = Object.keys(readings).filter((k) => !READERS.includes(k))
  const gone = READERS.filter((k) => !(k in readings))
  if (added.length) fail(`readings.js exports ${added.join(', ')}, which this exporter does not read: add it here, to the Swift port and to its suite`)
  if (gone.length) fail(`readings.js no longer exports ${gone.join(', ')}`)
  return {
    readings,
    dates: await load('src/utils/dates.js'),
    landing: await load('src/utils/landingSample.js'),
    bench: await load('ios/Tools/models-fixture.mjs'),
  }
}

/* ---- records ------------------------------------------------------------------ */

const DID = 'did:plc:test'
const uriOf = (substrate, rkey) => `at://${DID}/to.atpota.tracker.${substrate}/${rkey}`
const trackerOf = (substrate, rkey, value) => ({ substrate, uri: uriOf(substrate, rkey), rkey, value: { $type: `to.atpota.tracker.${substrate}`, ...value } })
let entrySeq = 0
// An entry holds only what the readers look at (its `$type`, `tracker` and
// `trackerKind` are left out, to keep the files small).
const entryOf = (value) => ({ rkey: `e${++entrySeq}`, value })
const persisted = (t) => ({ uri: t.uri, rkey: t.rkey, substrate: t.substrate, value: t.value })
const bareEntry = (e) => ({ rkey: e.rkey, value: e.value })

function dayFrom(now, n) {
  const d = new Date(now.getTime())
  d.setDate(d.getDate() + n)
  return keyOf(d)
}

// A quick input as the JS hands it on: its word, or the JSON of a value that
// is no string (`["toggle"]`), which equals no input method.
const inputOf = (x) => (typeof x === 'string' ? x : JSON.stringify(x))
const boundsOf = (b) => (b == null ? null : [inputOf(b.input), num(b.value), b.logged, num(b.min), num(b.max), num(b.step), num(b.target), b.scale])
const figuresOf = (f) => [f.kept, f.short, f.days, f.total, f.best, f.mean, f.unit]
const soloOf = (s) => (s == null ? null : [s.fig, s.sub])

// Every reader of one tracker, at `now`, the clock pinned to it.
function answers(m, t, es, { now, ctx, keys, lives, ceilings, values, window, items }) {
  const R = m.readings
  const at = now.getTime()
  const run = (fn) => pinned(at, () => quiet(fn))
  const out = {
    reading: run(() => R.trackerReading(t, es, now, ctx)),
    bare: run(() => R.trackerReading(t, es, now)),
    running: keys.map((k) => {
      const r = run(() => R.runningTotal(t, es, k, now, ctx))
      return [r.text, r.cadence]
    }),
    solo: lives.map((live) => soloOf(run(() => R.soloFigure(t, es, now, live, ctx)))),
    soloBare: soloOf(run(() => R.soloFigure(t, es, now, 0))),
    quick: R.quickInputFor(t) == null ? null : inputOf(R.quickInputFor(t)),
  }
  if (t.substrate === 'number') {
    out.figures = [...es.map((e) => R.figureFor(t, e)), R.figureFor(t, null)]
    out.week = figuresOf(run(() => R.weekNumberFigures(t, es, window, now)))
    out.picker = ceilings.map((c) => boundsOf(run(() => R.pickerBounds(t, es, { ceiling: c, now }))))
    out.writes = values.map((v) => {
      const w = run(() => R.numberWrite(t, es, v, now))
      return [num(w.value), w.op]
    })
  }
  if (items) out.items = items.map((it) => whole(R.entryText(t, it)))
  return out
}

// A feed-shaped row of an entry, as feed.js#buildFeed makes one (only the
// keys entryText reads).
function itemOf(t, e, r) {
  const it = { id: e.rkey, type: 'entry', entry: { uri: uriOf('entry', e.rkey), rkey: e.rkey, value: e.value } }
  if (r.chance(0.85)) it.substrate = t.substrate
  else if (r.chance(0.5)) it.substrate = r.pick(['', 'time', 'list', 'number'])
  if (e.value.value !== undefined) it.value = e.value.value
  if (typeof t.value.scale === 'number' && Number.isInteger(t.value.scale)) it.scale = t.value.scale
  if (typeof t.value.unit === 'string') it.unit = t.value.unit
  for (const k of ['title', 'note', 'choice']) if (typeof e.value[k] === 'string') it[k] = e.value[k]
  return it
}

/* ---- trackers and entries ------------------------------------------------------ */

const UNITS = [undefined, '', 'km', 'glasses', 'kg', 'h', 'posts', 'records', 'pages read']
const FREQUENCIES = ['daily', 'daily', 'weekly', 'weekly', 'monthly', 'yearly', 'fortnightly', '', null, 7, ['weekly'], undefined]
const AGGREGATIONS = [undefined, 'sum', 'sum', 'latest', 'mean', 'median', '', null]

function drawCadence(r) {
  if (r.chance(0.2)) return undefined
  if (r.chance(0.04)) return r.pick(['daily', 5, []])
  const c = {}
  const f = r.pick(FREQUENCIES)
  if (f !== undefined) c.frequency = f
  const times = r.pick([undefined, undefined, 1, 2, 3, 0, '2', 1.5, null])
  if (times !== undefined) c.timesPerPeriod = times
  return c
}

// A goal of every kind, figures stored at `scale` (seconds for time).
function drawGoal(r, substrate, scale) {
  const type = r.pick(['reach', 'reach', 'reach', 'limit', 'range', 'streak', 'streak', 'none', 'leftover', 'nulltype'])
  if (type === 'none') return undefined
  if (type === 'leftover') return {}
  if (type === 'nulltype') return { type: null, targetValue: 5 }
  const big = substrate === 'time' ? r.pick([600, 1800, 3600, 5400, 10800]) : r.pick([1, 2, 3, 5, 8, 10, 20, 70, 200, 1250]) * 10 ** r.int(0, scale)
  const figure = () => r.pick([big, big, big, 0, null, undefined, String(big)])
  const set = (g, k, v) => {
    if (v !== undefined) g[k] = v
    return g
  }
  const g = { type }
  if (type === 'reach') {
    set(g, 'aggregation', r.pick(AGGREGATIONS))
    set(g, 'direction', r.pick([undefined, undefined, 'increase', 'decrease']))
    set(g, 'targetValue', figure())
    set(g, 'cadence', drawCadence(r))
    set(g, 'period', r.pick([undefined, undefined, 'day', 'week', 'month']))
    set(g, 'scope', r.pick([undefined, undefined, 'current', 'overall']))
    if (r.chance(0.15)) g.startValue = r.pick([0, big * 2])
    return g
  }
  if (type === 'limit') {
    set(g, 'targetValue', figure())
    return set(g, 'cadence', drawCadence(r))
  }
  if (type === 'range') {
    set(g, 'min', r.pick([big, Math.round(big / 2), 0, null, undefined]))
    return set(g, 'max', r.pick([big * 2, big, null, undefined]))
  }
  return set(g, 'cadence', drawCadence(r))
}

const INPUTS = {
  number: ['toggle', 'toggle', 'counter', 'counter', 'value', 'value', 'rating', 'rating', undefined, 'timer', 'clock', 5, ['toggle'], ['rating']],
  time: ['clock', undefined],
  list: ['note', 'composer', 'choice', undefined],
  dataset: ['form'],
  game: ['scorecard'],
}
const RATINGS = [
  { min: 1, max: 5 },
  { min: 1, max: 5, labels: ['low', 'flat', 'okay', 'good', 'high'] },
  { min: 0, max: 4, labels: ['', 'One', 5, null, 'Four'] },
  { max: 3, labels: ['A', 'B', 'C'] },
  { min: '2', max: 6, labels: ['two', 'three'] },
  { min: null, max: '7', labels: ['nil', 'one'] },
  { min: 1, max: 5, labels: [[], ['flat'], [null], [''], {}] },
  { min: 1.5, max: 4 },
  { min: 3, max: 2 },
  'stars',
]
const GUARDRAILS = [
  { min: 400, max: 1200, step: 1 },
  { min: 0, max: 50, step: 0.5 },
  { min: '5', max: '9' },
  { max: null, step: 0 },
  { step: '2' },
  { step: 3 },
  { min: 10, max: 5 },
  { min: -20 },
  { max: 0 },
  5,
  [],
]

function drawTrackerValue(r, substrate, i) {
  const v = { name: r.pick(['Run', 'Water', 'Weight', 'Mood', 'Reading', 'Garden log', 'Strength', 'Darts', '', `T${i}`]) }
  const input = substrate === 'project' ? undefined : r.pick(INPUTS[substrate])
  if (input !== undefined) v.inputMethod = input
  const scale = substrate === 'number' && input !== 'rating' && input !== 'toggle' ? r.pick([0, 0, 0, 1, 1, 2, 3, 6]) : 0
  if (substrate === 'number') {
    if (r.chance(0.9)) v.scale = scale
    const unit = r.pick(UNITS)
    if (unit !== undefined) v.unit = unit
    if (input === 'rating') v.rating = r.pick(RATINGS)
    if (r.chance(0.25)) v.entry = r.pick(GUARDRAILS)
    if (r.chance(0.12)) v.connection = r.pick([{ collection: 'app.bsky.feed.post', metric: 'count' }, { collection: 'app.bsky.feed.post' }, { collection: '' }, { collection: 'fm.teal.alpha.feed.play', metric: 'distinct' }])
  }
  if (substrate === 'list' && r.chance(0.1)) v.connection = { collection: 'app.bsky.feed.post' }
  if (substrate === 'dataset') v.fields = [{ key: 'lift', label: 'Lift', type: 'text' }, { key: 'reps', label: 'Reps', type: 'number' }]
  if (r.chance(0.12)) v.color = r.pick(['brick', 'moss', 'slate', ''])
  const goal = drawGoal(r, substrate, scale)
  if (goal !== undefined) v.goal = goal
  if (r.chance(0.05)) v.goal = r.pick(['reach', 5, [], null])
  if (r.chance(0.07)) v.archivedAt = '2026-09-01T00:00:00.000Z'
  return v
}

const WORDS = ['Pasta', 'Curry night', 'A long walk along the canal and back again', '  spaced   out  ', 'Tab\tand\nnewline', '日本語のメモです、長い文章を書いています', 'Emoji 😀😀😀😀😀😀😀😀😀😀😀😀', '👍🏽 thumbs', 'x', ' nbsp sep ']

// A tracker's entries over the days around `now`. `linkable`: the goal
// engine may read them, so a value is a number, null or absent and a date is
// a day key.
function drawEntries(r, t, now, { linkable }) {
  const out = []
  const s = t.substrate
  const scale = typeof t.value.scale === 'number' ? t.value.scale : 0
  const target = typeof t.value.goal?.targetValue === 'number' && t.value.goal.targetValue > 0 ? t.value.goal.targetValue : 10 ** scale * 8
  const density = r.pick([0, 0.25, 0.5, 0.75, 1])
  for (let n = -40; n <= 2; n++) {
    if (n < -16 && !r.chance(0.15)) continue
    if (!r.chance(density)) continue
    let date = dayFrom(now, n)
    if (!linkable && r.chance(0.05)) date = r.pick(['', 5, 'garbage', `${date}x`])
    const many = s === 'number' ? (r.chance(0.1) ? 2 : 1) : r.pick([1, 1, 2, 3])
    for (let k = 0; k < many; k++) {
      const v = { date }
      if (s === 'number') {
        const input = t.value.inputMethod
        let value = input === 'toggle' ? r.pick([1, 1, 1, 0, 2]) : input === 'rating' ? r.int(0, 7) : Math.round(target * r.pick([0, 0.3, 0.6, 0.9, 1, 1, 1.2, 2]))
        if (r.chance(0.06)) value = r.pick([null, undefined, -value || 0, value + 0.2, -value - 0.5])
        if (value !== undefined) v.value = value
      } else if (s === 'time') {
        const value = r.pick([300, 900, 1800, 2400, 3600, 3960, 5400, 0])
        if (!r.chance(0.05)) v.value = value
        if (r.chance(0.3)) v.choice = r.pick(['Papers', 'Fiction'])
      } else if (s === 'list') {
        v.value = 1
        if (r.chance(0.6)) v.note = r.pick(WORDS)
        if (r.chance(0.3)) v.title = r.pick(WORDS)
        if (r.chance(0.3)) v.choice = r.pick(['Pasta', 'Curry', 'Soup'])
      } else if (s === 'dataset') {
        v.fields = r.pick([
          [{ key: 'lift', text: r.pick(WORDS) }, { key: 'reps', value: r.int(1, 12) }],
          [{ key: 'reps', value: 5 }, { key: 'lift', choice: 'Squat' }],
          [{ key: 'reps', value: 5 }],
          [],
          ['x', { key: 'lift', text: '' }, { key: 'lift', text: 7 }],
        ])
      } else if (s === 'game') {
        const result = r.pick(['win', 'win', 'loss', 'draw', undefined, 'forfeit', ''])
        if (result !== undefined) v.result = result
      }
      out.push(entryOf(v))
    }
  }
  if (r.chance(0.15)) out.reverse()
  return out
}

// One account: trackers of every substrate with drawn goals, their entries,
// and projects linking to them.
function drawAccount(r, a, now) {
  const trackers = []
  const entries = {}
  // The trackers a project may link to: the goal engine reads their entries.
  const linkable = []
  const count = r.int(5, 9)
  for (let i = 0; i < count; i++) {
    const substrate = r.pick(['number', 'number', 'number', 'number', 'time', 'list', 'dataset', 'game'])
    const t = trackerOf(substrate, `a${a}t${i}`, drawTrackerValue(r, substrate, i))
    trackers.push(t)
    const canLink = substrate === 'number' || substrate === 'time' || r.chance(0.5)
    if (canLink) linkable.push(t.uri)
    entries[t.uri] = drawEntries(r, t, now, { linkable: canLink })
  }
  const projects = r.int(0, 2)
  for (let p = 0; p < projects; p++) {
    const uris = linkable.concat([uriOf('number', 'gone-for-good')])
    const milestones = Array.from({ length: r.pick([0, 1, 2, 3, 4]) }, (_, k) => {
      const s = { id: `s${k}`, title: `Step ${k}` }
      if (r.chance(0.5)) s.done = r.pick([true, false, 1])
      if (r.chance(0.45)) s.trackerUri = r.pick(uris)
      return s
    })
    const v = { name: `Project ${p}`, milestones: r.chance(0.05) ? null : milestones }
    if (r.chance(0.05)) v.archivedAt = '2026-09-01T00:00:00.000Z'
    trackers.push(trackerOf('project', `a${a}p${p}`, v))
    entries[trackers[trackers.length - 1].uri] = []
  }
  return { trackers, entries }
}

/* ---- js-readings-bench --------------------------------------------------------- */

function benchFixture(m, fail) {
  const B = m.bench
  const now = B.NOW
  const ctx = { trackers: B.trackers, entriesByTracker: B.entriesByTracker }
  const keys = [...B.WEEK.cols.map((c) => c.key), dayFrom(now, -9), dayFrom(now, -2), dayFrom(now, 1), dayFrom(now, -30), '']
  const r = random(2201)
  const itemsByTracker = {}
  const rows = B.trackers.map((t) => {
    const es = B.entriesByTracker[t.uri] || []
    const items = es.map((e) => itemOf(t, e, r))
    itemsByTracker[t.rkey] = items
    return {
      rkey: t.rkey,
      ...answers(m, t, es, { now, ctx, keys, lives: [0, 600, -30], ceilings: [0, 500, 5000], values: [0, 5, 50, 700], window: B.WEEK, items }),
    }
  })

  // The trackers check-tracker-models' readings group makes, and 04 §5.11's
  // generated rows.
  const extra = []
  const water = B.trackers.find((t) => t.rkey === 'water')
  const floss = B.trackers.find((t) => t.rkey === 'floss')
  const run = B.trackers.find((t) => t.rkey === 'run')
  const flossOpen = trackerOf('number', 'floss-open', { name: 'Floss open', inputMethod: 'toggle', scale: 0 })
  const gym = trackerOf('number', 'gym', { name: 'Gym', inputMethod: 'toggle', scale: 0, goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } } })
  const fullStep = trackerOf('project', 'all-linked', { name: 'All linked', milestones: [{ id: 'a', title: 'A', trackerUri: water.uri }] })
  const runWeek = { ...run, uri: uriOf('number', 'run-week'), rkey: 'run-week', value: { ...run.value, goal: { ...run.value.goal, period: 'week', scope: 'current' } } }
  const connectedOpen = { ...flossOpen, uri: uriOf('number', 'floss-open-auto'), rkey: 'floss-open-auto', value: { ...flossOpen.value, connection: { collection: 'app.bsky.feed.post' } } }
  const weekDays = B.WEEK.cols.filter((c) => c.key <= dayFrom(now, 0)).map((c) => c.key)
  const add = (t, es) => extra.push({ tracker: persisted(t), entries: es.map(bareEntry) })
  add(flossOpen, [])
  add(flossOpen, [entryOf({ date: dayFrom(now, 0), value: 0 })])
  add(flossOpen, [entryOf({ date: dayFrom(now, 0), value: 1 })])
  add(flossOpen, B.entriesByTracker[floss.uri])
  add(connectedOpen, [])
  add(gym, [])
  add(gym, [entryOf({ date: dayFrom(now, 0), value: 1 })])
  add(gym, weekDays.slice(-4).map((d) => entryOf({ date: d, value: 1 })))
  add(gym, [entryOf({ date: dayFrom(now, -1), value: 0 })])
  add(fullStep, [])
  add(runWeek, B.entriesByTracker[run.uri])
  const extraCtx = { trackers: [...B.trackers, ...extra.map((x) => x.tracker)], entriesByTracker: B.entriesByTracker }
  const extras = extra.map((x) => ({
    ...x,
    ...answers(m, x.tracker, x.entries, { now, ctx: extraCtx, keys, lives: [0], ceilings: [0], values: [5], window: B.WEEK }),
  }))

  // The landing's sample week, at check-welcome's moments (its trackers'
  // readings, the Run's `14.1 of 20 km` among them).
  const MOMENTS = [new Date(2026, 9, 18, 20, 20), new Date(2026, 9, 19, 6, 30), new Date(2026, 9, 21, 13, 0), new Date(2026, 9, 24, 23, 59)]
  const landing = MOMENTS.map((visit) => {
    const at = m.landing.landingMoment(visit)
    const w = pinned(at.getTime(), () => m.landing.buildLandingWeek(at))
    return {
      now: at.getTime(),
      trackers: w.trackers.map(persisted),
      entries: Object.fromEntries(Object.entries(w.entriesByTracker).map(([k, list]) => [k, list.map(bareEntry)])),
      readings: w.trackers.map((t) => pinned(at.getTime(), () => quiet(() => m.readings.trackerReading(t, w.entriesByTracker[t.uri] || [], at, w)))),
    }
  })
  if (landing.some((l) => !l.readings.includes('14.1 of 20 km'))) fail("the landing's Run no longer reads 14.1 of 20 km: read check-welcome again")

  return {
    about:
      "readings.js over check-tracker-models' account (models-fixture.json: its trackers, entries and NOW) in London, en-US, the clock pinned to NOW. keys: the days runningTotal is asked about (the bench's WEEK, day -9, -2, +1, -30, and '' for today). rows, one per bench tracker in its order (rkey): reading (trackerReading with ctx = { trackers, entriesByTracker }), bare (without ctx), running ([text, cadence] for each key, ctx), solo (soloFigure with ctx and liveSeconds 0, 600 and -30, as [fig, sub] or null), soloBare (liveSeconds 0, no ctx), quick (quickInputFor: its word, the JSON of a value that is no string, or null); a number tracker's figures (figureFor of each entry, then of null), week (weekNumberFigures over WEEK: [kept, short, days, total, best, mean, unit]), picker (pickerBounds with ceiling 0, 500 and 5000: [input, value, logged, min, max, step, target, scale] or null, input spelled as quick) and writes (numberWrite of 0, 5, 50 and 700: [value, op]); items (entryText of each entry's feed row, itemsByTracker[rkey]). extras: trackers check-tracker-models' readings group and 04 §5.11 make (Floss open four ways and connected, Gym four ways, All linked, Run with a current-week scope), each with its entries and the same answers (ctx: the bench's and these trackers; keys as above; liveSeconds 0; ceiling 0; value 5). landing: the landing's sample week at check-welcome's four moments: now (ms), trackers, entries by URI, and trackerReading of each tracker with the week as ctx.",
    keys,
    rows,
    itemsByTracker,
    extras,
    landing,
  }
}

/* ---- js-readings-drawn-<zone> -------------------------------------------------------- */

const OFFSETS_FROM = 2024
const OFFSETS_TO = 2029

function transitions(fromYear, toYear) {
  const out = []
  const end = Date.UTC(toYear, 0, 1)
  let t = Date.UTC(fromYear, 0, 1)
  let offset = new Date(t).getTimezoneOffset()
  for (; t < end; t += 3600000) {
    const next = new Date(t + 3600000).getTimezoneOffset()
    if (next === offset) continue
    let lo = t
    let hi = t + 3600000
    while (hi - lo > 1) {
      const mid = Math.floor((lo + hi) / 2)
      if (new Date(mid).getTimezoneOffset() === offset) lo = mid
      else hi = mid
    }
    out.push([hi, 0 - next])
    offset = next
  }
  return out
}

function zoneBlock(zone) {
  return {
    zone,
    tz: process.versions.tz,
    offsets: {
      from: Date.UTC(OFFSETS_FROM, 0, 1),
      to: Date.UTC(OFFSETS_TO, 0, 1),
      first: 0 - new Date(Date.UTC(OFFSETS_FROM, 0, 1)).getTimezoneOffset(),
      changes: transitions(OFFSETS_FROM, OFFSETS_TO),
    },
  }
}

const DRAWN_ZONES = {
  london: {
    zone: 'Europe/London',
    seed: 2211,
    accounts: 10,
    nows: () => [new Date(2026, 8, 19, 14, 32), new Date(2026, 9, 25, 0, 30), new Date(2026, 9, 26, 7, 0), new Date(2026, 2, 29, 23, 0), new Date(2026, 9, 31, 22, 0), new Date(2026, 11, 31, 23, 59), new Date(2027, 0, 4, 0, 0), new Date(2028, 1, 29, 12, 0)],
  },
  santiago: {
    zone: 'America/Santiago',
    seed: 2212,
    accounts: 6,
    nows: () => [new Date(2026, 8, 6, 12, 0), new Date(2026, 8, 8, 0, 30), new Date(2026, 3, 5, 9, 0), new Date(2026, 3, 4, 23, 30), new Date(2026, 9, 18, 20, 20)],
  },
}

function drawnFixture(m, fail, zoneName, { times = 1 } = {}) {
  const { zone, seed, accounts: n, nows } = DRAWN_ZONES[zoneName]
  const r = random(seed)
  const moments = nows()
  const accounts = []
  for (let a = 0; a < n * times; a++) {
    const now = moments[a % moments.length]
    const { trackers, entries } = drawAccount(r, a, now)
    const dropped = trackers.filter(() => r.chance(0.12)).map((t) => t.uri)
    const ctx = r.chance(0.85) ? { trackers: trackers.filter((t) => !dropped.includes(t.uri)), entriesByTracker: entries } : undefined
    const shape = r.pick(['week', 'week', 'last week', 'next week'])
    const anchor = new Date(now.getTime())
    anchor.setDate(anchor.getDate() + (shape === 'last week' ? -7 : shape === 'next week' ? 7 : 0))
    const window = m.dates.weekWindow(anchor, now)
    const keys = [dayFrom(now, -9), ...Array.from({ length: 9 }, (_, k) => dayFrom(now, k - 7)), dayFrom(now, 1), dayFrom(now, -31), dayFrom(now, -370), '', 'garbage', '2026-02-31', '2026-13-01']
    const rows = trackers.map((t) => {
      const es = entries[t.uri]
      const opts = {
        now,
        ctx,
        keys,
        lives: t.substrate === 'time' ? [0, r.pick([60, 3600, -30, 0.5])] : [0],
        ceilings: [0, r.pick([1, 50, 500, 5000, 123456])],
        values: [0, r.int(-5, 2000)],
        window,
        items: es.slice(0, 6).map((e) => itemOf(t, e, r)),
      }
      const row = answers(m, t, es, opts)
      row.lives = opts.lives.map(num)
      row.ceilings = opts.ceilings
      row.values = opts.values
      row.itemRows = opts.items
      return row
    })
    const notYet = pinned(now.getTime(), () => m.readings.notYetToday(trackers, entries, now)).map((x) => [x.uri, x.name, x.label])
    accounts.push({
      now: now.getTime(),
      anchor: anchor.getTime(),
      window: [window.start.getTime(), window.end.getTime()],
      ctx: ctx === undefined ? null : ctx.trackers.map((t) => t.uri),
      trackers: trackers.map(persisted),
      entries: Object.fromEntries(Object.entries(entries).map(([k, list]) => [k, list.map(bareEntry)])),
      keys,
      rows,
      notYet,
    })
  }
  return {
    ...zoneBlock(zone),
    about: `readings.js in ${zone}, en-US, each call with the clock pinned to its now. zone, tz and offsets: the zone, Node's time zone database and the zone's changes of offset from ${OFFSETS_FROM} to ${OFFSETS_TO}. accounts: now (ms); anchor (ms), now or a week before or after; window [start, end] in ms (weekWindow(anchor, now), whose columns weekNumberFigures reads); ctx, the URIs of the trackers handed as ctx.trackers (with every entry list), or null for no ctx; trackers (persisted form); entries by tracker URI; keys, the days runningTotal is asked about ('' is today; 'garbage' and '2026-13-01' are Invalid Dates, '2026-02-31' rolls on); rows, one per tracker: reading, bare, running, solo (one per lives, the liveSeconds asked, spelled as numbers), soloBare, quick, and for a number tracker figures, week, picker (one per ceilings) and writes (one per values), spelled as in js-readings-bench.json; itemRows, feed rows of its first entries, and items, entryText of each; notYet, notYetToday as [uri, name, label].`,
    accounts,
  }
}

/* ---- js-readings-items ---------------------------------------------------------------- */

function itemsFixture(m, fail, { times = 1 } = {}) {
  const R = m.readings
  const r = random(2221)
  const now = new Date(2026, 9, 18, 20, 20)

  // entryText of feed rows against trackers of every kind.
  const trackers = [
    trackerOf('number', 'toggle', { name: 'Floss', inputMethod: 'toggle', scale: 0 }),
    trackerOf('number', 'rating', { name: 'Mood', inputMethod: 'rating', scale: 0, rating: { min: 1, max: 5, labels: ['low', 'flat', 'okay', 'good', 'high'] } }),
    trackerOf('number', 'rating-zero', { name: 'Mood', inputMethod: 'rating', rating: { min: 0, max: 4, labels: ['nil', '', 3, 'three', 'four'] } }),
    trackerOf('number', 'value', { name: 'Run', inputMethod: 'value', scale: 1, unit: 'km' }),
    trackerOf('number', 'counter', { name: 'Water', inputMethod: 'counter', unit: 'glasses' }),
    trackerOf('number', 'none', { name: 'Bare' }),
    trackerOf('time', 'time', { name: 'Reading', inputMethod: 'clock' }),
    trackerOf('list', 'list', { name: 'Garden', inputMethod: 'note' }),
    trackerOf('dataset', 'dataset', { name: 'Strength', inputMethod: 'form' }),
    trackerOf('game', 'game', { name: 'Darts', inputMethod: 'scorecard' }),
    trackerOf('project', 'project', { name: 'Kitchen', milestones: [] }),
  ]
  const SUBSTRATES = [undefined, '', 'number', 'time', 'list', 'dataset', 'game', 'project', 'other']
  const VALUES = [undefined, null, 0, 1, 2, 3, 4, 7, 59, 80, 3960, 86399, 90061, -5, 1.5, '5', 'x', '', true, 1e21]
  const TEXTS = [undefined, '', ...WORDS, 'abcdefghijklmnopqrstuvwxyz0', 'abcdefghijklmnopqrstuvwxyz01', 'abcdefghijklmnopqrstuvwxyz012', `${'a'.repeat(26)}😀z`, `${'a'.repeat(27)}😀z`, `${'a'.repeat(22)}😀z`, `${'a'.repeat(23)}😀z`]
  const FIELDS = [undefined, [], [{ key: 'a', value: 5 }], [{ key: 'a', text: '' }, { key: 'b', choice: 'Squat' }], [{ key: 'a', text: 'Bench press with a pause at the bottom' }], [{ key: 'a', text: 7 }], ['x', 5, { choice: 'Deadlift' }], [{ text: '  ' }], [{ text: true }]]
  const RESULTS = [undefined, '', 'win', 'loss', 'draw', 'forfeit', 0, 5, ['win'], ['loss', 'draw'], true, {}]
  const SCALES = [undefined, 0, 1, 2, 3, 6, 9, -1]
  const UNITS2 = [undefined, '', 'km', 'posts']
  const entryText = []
  for (let i = 0; i < 300 * times; i++) {
    const t = r.pick(trackers)
    const v = {}
    const fields = r.pick(FIELDS)
    if (fields !== undefined) v.fields = fields
    const result = r.pick(RESULTS)
    if (result !== undefined) v.result = result
    const it = { id: `i${i}`, entry: { uri: uriOf('entry', `i${i}`), rkey: `i${i}`, value: v } }
    if (r.chance(0.08)) it.type = 'milestone'
    else if (r.chance(0.7)) it.type = 'entry'
    const substrate = r.pick(SUBSTRATES)
    if (substrate !== undefined) it.substrate = substrate
    const value = r.pick(VALUES)
    if (value !== undefined) it.value = value
    const scale = r.pick(SCALES)
    if (scale !== undefined) it.scale = scale
    const unit = r.pick(UNITS2)
    if (unit !== undefined) it.unit = unit
    for (const k of ['title', 'note', 'choice']) {
      const s = r.chance(0.4) ? r.pick(TEXTS) : undefined
      if (s !== undefined) it[k] = s
    }
    entryText.push([t.rkey, it, whole(String(R.entryText(t, it)))])
  }
  // A rating whose labels are truthy and spell nothing (`${word} · `), and an
  // inputMethod that is no string (=== matches no input method), each over
  // the same figures. Added after the draws, so the draws are unchanged.
  const odd = [
    trackerOf('number', 'rating-listed', { name: 'Mood', inputMethod: 'rating', scale: 0, rating: { min: 1, max: 6, labels: [[], ['flat'], [null], [''], {}, 0] } }),
    trackerOf('number', 'toggle-listed', { name: 'Floss', inputMethod: ['toggle'], scale: 0, unit: 'times' }),
    trackerOf('number', 'rating-listed-input', { name: 'Mood', inputMethod: ['rating'], scale: 0, rating: { min: 1, max: 5, labels: ['low', 'flat', 'okay', 'good', 'high'] } }),
  ]
  for (const t of odd) {
    trackers.push(t)
    for (const value of [0, 1, 2, 3, 4, 5, 6]) {
      const it = { id: `${t.rkey}-${value}`, type: 'entry', substrate: 'number', value, scale: 0, unit: t.value.unit || '', entry: { uri: uriOf('entry', `${t.rkey}-${value}`), rkey: `${t.rkey}-${value}`, value: { value } } }
      entryText.push([t.rkey, it, whole(String(R.entryText(t, it)))])
    }
  }

  // itemReading of AppView rows.
  const INPUTS2 = [undefined, '', 'toggle', 'counter', 'value', 'rating']
  const itemReading = [[null, R.itemReading(null)]]
  for (let i = 0; i < 250 * times; i++) {
    const it = { id: `r${i}` }
    const substrate = r.pick(SUBSTRATES)
    if (substrate !== undefined) it.substrate = substrate
    const input = r.pick(INPUTS2)
    if (input !== undefined) it.inputMethod = input
    const value = r.pick(VALUES)
    if (value !== undefined) it.value = value
    const scale = r.pick(SCALES)
    if (scale !== undefined) it.scale = scale
    const unit = r.pick(UNITS2)
    if (unit !== undefined) it.unit = unit
    for (const k of ['title', 'note', 'choice']) {
      const s = r.chance(0.35) ? r.pick(TEXTS) : undefined
      if (s !== undefined) it[k] = s
    }
    itemReading.push([it, R.itemReading(it)])
  }

  // typedStored of what a person types.
  const TYPED = [
    '5.25 km', '', 'abc', '1.2.3', '12e', '1e3', '-', '+5', '-.5', '.5', '5.', '.', 'e5', '1e+', '1e-3', '--1', '+-1', '1-2', ' 42 ', '١٢',
    '１２', '1,234.5', '3,5', 'Infinity', '1e400', '1e300', '-1e300', '123456789012345678901234567890', '9007199254740993', '-0', '0.0001', '2.675',
    '1.005', '-2.5', '7 kg 8', 'e', 'E-5', '5E2', '5e-1x', '..5', '+.e1', '0x10', '1_000', '−5', '4½', null, undefined, '٫5', '٣.٥', '3.14159',
  ]
  for (let i = 0; i < 60 * times; i++) {
    const chars = '0123456789.eE+-  ,kgx'
    TYPED.push(Array.from({ length: r.int(1, 9) }, () => chars[r.int(0, chars.length - 1)]).join(''))
  }
  const typed = []
  for (const text of TYPED) for (const scale of [0, 1, 2, 3, 6, -1, 9]) typed.push([text === undefined ? '(undefined)' : text, scale, num(R.typedStored(text, scale))])

  // nextCeiling.
  const PAIRS = [[900, 600], [500, 600], [600, 600], [-5, -10], [1.5, 1], [0.4, 0], [-0.4, -1], [601, 600], [1e300, 0], [2, 1.9999]]
  for (let i = 0; i < 30 * times; i++) PAIRS.push([r.int(-100, 5000) / r.pick([1, 1, 3, 7]), r.int(-100, 5000)])
  const ceilings = PAIRS.map(([v, max]) => [num(v), num(max), num(R.nextCeiling(v, max))])

  // Time trackers whose values are text, read as Number() reads them (no
  // goal engine reads them here).
  const times_ = []
  for (let i = 0; i < 20 * times; i++) {
    const t = trackerOf('time', `tt${i}`, { name: 'Reading', inputMethod: 'clock' })
    const es = []
    for (let n = -9; n <= 0; n++) {
      if (!r.chance(0.5)) continue
      const v = { date: dayFrom(now, n) }
      const value = r.pick([900, '900', '1e3', ' 60 ', 'x', '', null, true, 0x10, '0x10'])
      if (value !== undefined) v.value = value
      es.push(entryOf(v))
    }
    const at = now.getTime()
    times_.push({
      tracker: persisted(t),
      entries: es.map(bareEntry),
      reading: pinned(at, () => R.trackerReading(t, es, now)),
      running: pinned(at, () => R.runningTotal(t, es, dayFrom(now, 0), now)).text,
      solo: soloOf(pinned(at, () => R.soloFigure(t, es, now, 0))),
    })
  }

  return {
    about:
      "readings.js's readers of one row, in London, en-US, at now (ms) for the time trackers. trackers: the trackers entryText reads (persisted form). entryText: [tracker rkey, feed row, entryText]. itemReading: [feed row or null, itemReading]. typed: [text ('(undefined)' for none), scale, typedStored]. ceilings: [value, max, nextCeiling]. times: time trackers whose entries' values are text, numbers or none: tracker, entries, reading (trackerReading at now, no ctx), running (runningTotal of today's text), solo (soloFigure, liveSeconds 0). A lone surrogate the JS keeps where firstWords cuts a pair is left out (Readings.firstWords).",
    now: now.getTime(),
    trackers: trackers.map(persisted),
    entryText,
    itemReading,
    typed,
    ceilings,
    times: times_,
  }
}

/* ---- registration -------------------------------------------------------------------- */

const LONDON_ZONE = 'Europe/London'
const FIXTURES = {
  'js-readings-bench': { run: benchFixture, depth: 3 },
  'js-readings-drawn-london': { run: (m, fail, more) => drawnFixture(m, fail, 'london', more), depth: 3 },
  'js-readings-drawn-santiago': { run: (m, fail, more) => drawnFixture(m, fail, 'santiago', more), zone: 'America/Santiago', depth: 3 },
  'js-readings-items': { run: itemsFixture },
}

async function run(name, load, fail, more) {
  const m = await modules(load, fail)
  entrySeq = 0
  return FIXTURES[name].run(m, fail, more)
}

export default function register({ fixture, load, fail }) {
  for (const [name, { zone = LONDON_ZONE, locale = 'en_US', depth = 2 }] of Object.entries(FIXTURES)) {
    fixture(name, () => run(name, load, fail), { zone, locale, depth })
  }
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws. Nothing here writes a file. A script outside the repo
 * imports this, writes each answer as `<name>.json` into a scratch folder,
 * and runs the suite with TRACKERKIT_READINGS_FIXTURES naming that folder
 * (JSReadingsFixture.swift). Run each with the TZ its file is written in
 * (`zoneOf`). `load` is import() of a path from the repo root and `fail`
 * throws.
 */
export const names = Object.keys(FIXTURES)
export const zoneOf = (name) => FIXTURES[name].zone || LONDON_ZONE
export function build(name, { load, fail, times = 1 }) {
  return run(name, load, fail, { times })
}
