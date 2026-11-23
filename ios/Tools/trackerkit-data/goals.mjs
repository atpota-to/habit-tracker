// F-goals (04 §2.6, §2.9, §2.10, §2.15, §5.8, §5.14, §5.15; build unit 2b):
// what the web's own goals.js, goalText.js, goalForm.js and pace.js answer,
// for the Swift ports in Util/Goals (GoalEngine, GoalText, GoalForm) and
// Util/Pace to be held against.
//
//   js-goals-status-<zone>.json  deriveGoalStatus over a table of trackers and lists of entries: every goal
//                                type, aggregation, cadence and substrate, each read at a pinned moment
//   js-goals-pace-<zone>.json    pace.js: daysBetween, targetPace, targetPaceForTracker, projectPace
//   js-goals-words.json          goalText.js in en-US: goalLine, goalClause, specLine, goalWords, paceWords,
//                                runOut, with trackerSettings.js#goalScaleOf and the unit of goalMeasure
//   js-goals-words-gb.json       the rows of the same that word a date or group a number, in en-GB
//   js-goals-form.json           goalForm.js, whole
//   js-goals-accounts.json       all four over two whole accounts: check-tracker-models' fixture and the
//                                preview harness's sample account
//
// Every case is on a list of awkward inputs or drawn from a seeded generator
// (mulberry32), so a second run writes the same bytes. Nothing reads the real
// clock or Math.random.
//
// How values are spelled. A number (`num`) is itself when it is a whole
// number JSON holds exactly, else the 16 hex digits of its bits, as a string
// (so NaN, the infinities, -0 and fractions all pass). An instant is whole
// milliseconds since 1970. A key the JS left undefined is absent or null.
//
// A row is only ever an input the Swift port is meant to answer as the JS
// does. Where the port is narrower on purpose the input is left out, and
// the exporter stops if one slips in (`checkStatusCase`, `checkWords`):
// - a day key is exactly YYYY-MM-DD, or text V8 reads no date in once
//   `T00:00:00` is added; a date is a string or missing;
// - a number tracker's entry holds a number, null or no value where the
//   engine reads it through metrics.js (a streak, a reach, a limit);
// - a dataset goal's key is a string, or matches no field or rollup;
// - a word looked up in a table (a frequency, a period, an aggregation, an
//   input method) is no member of Object.prototype (`constructor`);
// - a timestamp that is a date to V8 is in a form JSDate.parse reads.
// And it never asks what the JS does not answer: a streak whose walk reaches
// the day after one a zone skipped (Pacific/Apia), or a record it throws on.
//
// `builders` is exported so a larger comparison can be run from a scratch
// folder (each builder takes a `scale`); the committed files are scale 1.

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
// A number as the fixtures spell it; null for null and undefined.
const num = (x) => (x == null ? null : Number.isInteger(x) && Math.abs(x) <= 2 ** 53 && !Object.is(x, -0) ? x : bitsOf(x))
const two = (n) => String(n).padStart(2, '0')
const keyOf = (d) => `${d.getFullYear()}-${two(d.getMonth() + 1)}-${two(d.getDate())}`
const DAY = 86400000
// Without the keys that are undefined, as a record is.
const json = (v) => (v === undefined ? undefined : JSON.parse(JSON.stringify(v)))
// A word the JS would find on Object.prototype when it looks it up in a table.
const inherited = (word) => word != null && String(word) in {}

/* ---- the four modules, whole -------------------------------------------------- */

const EXPORTS = {
  'src/utils/goals.js': ['deriveGoalStatus', 'default'],
  'src/utils/goalForm.js': ['PER_DAY', 'GOAL_KIND_WORDS', 'GOAL_FORM_OPTIONS', 'goalKindsFor', 'reachAggFor', 'defaultAgg', 'resolveBinding', 'bindingOptions', 'bindingId', 'goalContext', 'goalFormFrom', 'goalFromForm', 'goalFormSignature', 'goalTargetSpan', 'goalFormPace', 'goalFormDuration'],
  'src/utils/goalText.js': ['goalLine', 'INPUT_WORDS', 'runOut', 'goalClause', 'specLine', 'goalWords', 'paceWords', 'readTarget'],
  'src/utils/pace.js': ['daysBetween', 'targetPace', 'targetPaceForTracker', 'projectPace'],
}

// Every export of the four modules is read by a builder below. A name that
// is not here stops the run, so a new function cannot go unported unnoticed.
async function modules(load, fail) {
  const out = {}
  for (const [file, known] of Object.entries(EXPORTS)) {
    const module = await load(file)
    const added = Object.keys(module).filter((k) => !known.includes(k))
    const gone = known.filter((k) => !(k in module))
    if (added.length) fail(`${file} exports ${added.join(', ')}, which this exporter does not read: add it here, to the Swift port and to its suite`)
    if (gone.length) fail(`${file} no longer exports ${gone.join(', ')}`)
    out[file.replace(/^.*\/(\w+)\.js$/, '$1')] = module
  }
  if (out.goals.default !== out.goals.deriveGoalStatus) fail('goals.js: the default export is no longer deriveGoalStatus')
  out.settings = await load('src/utils/trackerSettings.js')
  return out
}

/* ---- zones ------------------------------------------------------------------- */

const ZONES = [
  { name: 'london', zone: 'Europe/London', full: true },
  { name: 'santiago', zone: 'America/Santiago' }, // the clocks skip midnight
  { name: 'apia', zone: 'Pacific/Apia' }, // skipped 30 December 2011 whole
]

const OFFSETS_FROM = 1971
const OFFSETS_TO = 2038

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
    out.push({ at: hi, after: -next * 60000 })
    offset = next
  }
  return out
}

// As in js-core-date-<zone>.json: the zone's every change of offset as Node
// has it, so a test can tell a rule that is wrong from a time zone database
// that is not Node's.
function zoneBlock(zone) {
  const all = transitions(OFFSETS_FROM, OFFSETS_TO)
  return {
    zone,
    tz: process.versions.tz,
    offsets: {
      from: Date.UTC(OFFSETS_FROM, 0, 1),
      to: Date.UTC(OFFSETS_TO, 0, 1),
      first: 0 - new Date(Date.UTC(OFFSETS_FROM, 0, 1)).getTimezoneOffset(),
      changes: all.map((tr) => [tr.at, 0 + tr.after / 60000]),
    },
  }
}

// The moments a zone file reads at: the specs' NOW, the turns of a week, a
// month and a year, both sides of the zone's changes of clocks in 2026, and
// (Apia) the day that never was.
function moments(r, { name }) {
  const out = [
    new Date(2026, 9, 18, 20, 20),
    new Date(2026, 9, 19, 7, 30),
    new Date(2026, 9, 19, 0, 0),
    new Date(2026, 9, 18, 23, 59),
    new Date(2026, 8, 19, 14, 32),
    new Date(2026, 9, 31, 12, 0),
    new Date(2026, 10, 1, 0, 5),
    new Date(2026, 11, 31, 23, 30),
    new Date(2027, 0, 1, 0, 30),
    new Date(2024, 1, 29, 9, 0),
  ].map((d) => d.getTime())
  for (const tr of transitions(2026, 2027)) for (const by of [-2 * DAY, -3600000, -1, 0, 3600000, DAY, 3 * DAY]) out.push(tr.at + by)
  if (name === 'apia') for (const d of [28, 29, 31]) out.push(new Date(2011, 11, d, 12).getTime(), new Date(2012, 0, d - 27, 8).getTime())
  for (let i = 0; i < 4; i++) out.push(Date.UTC(r.int(2022, 2030), r.int(0, 11), r.int(1, 28), r.int(0, 23), r.int(0, 59)))
  return out
}

/* ---- what may stand where ------------------------------------------------------- */

// Text that is no day key: none is a date to V8 once `T00:00:00` is added.
const JUNK_KEYS = ['junk', '', ' ', '2026-1-5', '20261018', '2026/10/18', 'NaN', 'undefined', 'today', '2026-10-18T', 'zz', '2026-10-18x']
// A day key in shape that names no day: V8 and the port read no date in the
// first three, and roll the rest into the next month.
const ODD_KEYS = ['2026-13-01', '2026-01-32', '0000-00-00', '2026-02-29', '2026-02-31', '2026-09-31']

function checkKey(fail, key) {
  if (key == null) return
  if (typeof key !== 'string') fail(`a date of ${JSON.stringify(key)} is not a string: the Swift port reads it as missing`)
  if (/^\d{4}-\d{2}-\d{2}$/.test(key)) return
  if (!Number.isNaN(new Date(`${key}T00:00:00`).getTime())) fail(`V8 reads ${JSON.stringify(key)}T00:00:00 as a date, and the Swift port reads no such key: take it out`)
}

// A timestamp: missing, a string in a form JSDate.parse reads (a day, or a
// day and a time with or without an offset), or text that is no date to V8.
const STAMP = /^\d{4}-\d{2}-\d{2}(T\d{2}:\d{2}(:\d{2}(\.\d{1,3})?)?(Z|[+-]\d{2}:\d{2})?)?$/
function checkStamp(fail, s) {
  if (s == null || s === '') return
  if (typeof s !== 'string') fail(`a timestamp of ${JSON.stringify(s)} is not a string: the Swift port reads it as missing`)
  const named = /^(\d{4})-(\d{2})-(\d{2})/.exec(s)
  if (Number.isNaN(Date.parse(s))) {
    if (STAMP.test(s) && named && Number(named[2]) >= 1 && Number(named[2]) <= 12 && Number(named[3]) >= 1 && Number(named[3]) <= 28) fail(`${JSON.stringify(s)} looks like a timestamp and is no date to V8`)
    return
  }
  const day = new Date(0)
  if (named) day.setUTCFullYear(Number(named[1]), Number(named[2]) - 1, Number(named[3]))
  // The day has to exist: V8 rolls one that does not, and JSDate.parse reads no date.
  if (!STAMP.test(s) || !named || day.getUTCMonth() !== Number(named[2]) - 1) fail(`${JSON.stringify(s)} is a date to V8 in a form JSDate.parse does not read: take it out`)
}

// Whether the day before `key` is `key` again: the zone skipped it whole.
function afterSkippedDay(key) {
  const d = new Date(`${key}T00:00:00`)
  if (Number.isNaN(d.getTime())) return false
  const before = new Date(d)
  before.setDate(before.getDate() - 1)
  return before.getTime() >= d.getTime()
}

// The values a stored number takes: mostly small counts, then what a record
// should not hold and JSON can.
function someValue(r) {
  const roll = r.next()
  if (roll < 0.36) return 1
  if (roll < 0.46) return 0
  if (roll < 0.64) return r.pick([2, 3, 4, 5, 8, 12])
  if (roll < 0.76) return r.int(10, 5000)
  if (roll < 0.81) return -r.int(1, 40)
  if (roll < 0.87) return r.pick([0.5, 2.5, 1.25, 0.1, 71.8, 1e-7, 3.999999])
  if (roll < 0.95) return null
  return r.pick([1e21, 2 ** 60, 1e300, 9007199254740993, -1e18])
}

function someDate(r, now, span, junk = 0.04) {
  const roll = r.next()
  if (roll < 0.03) return null
  if (roll < 0.03 + junk) return r.pick(JUNK_KEYS)
  if (roll < 0.03 + junk * 2) return r.pick(ODD_KEYS)
  const d = new Date(now)
  d.setDate(d.getDate() - r.int(r.chance(0.1) ? -3 : 0, span))
  return keyOf(d)
}

const byDate = (a, b) => String(a.date).localeCompare(String(b.date))

// A number tracker's entries around `now`, oldest first most of the time. A
// missing date or value is left out at even places and null at odd ones.
function numberList(r, now, { n = r.int(0, 14), span = r.int(1, 45), tidy = r.chance(0.75) } = {}) {
  const out = []
  for (let i = 0; i < n; i++) {
    const v = {}
    const date = someDate(r, now, span)
    const value = someValue(r)
    if (date != null) v.date = date
    else if (i % 2) v.date = null
    if (value != null) v.value = value
    else if (i % 2) v.value = null
    out.push(v)
  }
  if (tidy) out.sort(byDate)
  return out
}

// What may stand where an entry's `value` is, where analytics.js reads it (as Number() does).
const RAW_VALUES = [1500, 60, 0, 3600, 2100, 600, 45, null, undefined, '900', ' 60 ', 'abc', '', true, false, [120], [], {}, 1.5, -30, 1e12, '1e3']

function timeList(r, now, n = r.int(0, 9), span = r.pick([1, 3, 10, 40])) {
  return Array.from({ length: n }, () => {
    const v = { trackerKind: 'time' }
    const date = someDate(r, now, span, 0.03)
    if (date != null) v.date = date
    const value = r.chance(0.8) ? r.pick([1500, 60, 600, 2100, 3960, 45, 7200, 0, 1, 86400]) : r.pick(RAW_VALUES)
    if (value !== undefined) v.value = value
    if (r.chance(0.5)) v.choice = r.pick(['Fiction', 'Papers'])
    return v
  }).sort(byDate)
}

function itemList(r, now, kind, n = r.int(0, 9), span = r.pick([1, 4, 12, 45])) {
  return Array.from({ length: n }, () => {
    const v = { trackerKind: kind, value: 1 }
    const date = someDate(r, now, span, 0.03)
    if (date != null) v.date = date
    if (kind === 'game' && r.chance(0.5)) v.rounds = [{ index: 0, fields: [{ key: 'score', value: r.int(0, 180) }] }]
    return v
  })
}

const CELL_KEYS = ['reps', 'weight', 'reps', 'weight', 'sets', 'rpe', 5, null, undefined, '', '__proto__', 'volume']
const CELL_VALUES = [8, 5, 80, 825, 3, 0, 750, 1000, null, undefined, '8', ' 12 ', 'x', true, false, 2.5, -4, [6], {}, 100000]

function rowList(r, now, n = r.int(0, 7), span = r.pick([1, 5, 14])) {
  return Array.from({ length: n }, () => {
    const v = { trackerKind: 'dataset' }
    const date = someDate(r, now, span, 0.03)
    if (date != null) v.date = date
    if (!r.chance(0.06)) {
      const cells = []
      for (let i = r.int(0, 4); i > 0; i--) {
        if (r.chance(0.06)) cells.push(r.pick([null, 'cell', 5, [], true]))
        else cells.push(json({ key: r.pick(CELL_KEYS), value: r.pick(CELL_VALUES) }))
      }
      v.fields = cells
    }
    return v
  })
}

// What may stand in a goal.
const FREQS = ['daily', 'daily', 'weekly', 'weekly', 'monthly', 'yearly', undefined, undefined, null, 'hourly', '', 'Daily', 5, true, ['weekly'], ['x'], {}, [], ' daily ']
const TIMES = [undefined, undefined, 1, 1, 2, 3, 3, '3', 0, -1, 2.9, 0.5, null, 'x', true, 7, 1000000, 1e30]
const RATES = [undefined, undefined, undefined, 80, 50, 100, 150, 0, -5, '80', 33.3, 0.5, null, 1e21, 'x', true]
const AGGS = [undefined, 'latest', 'sum', 'mean', 'sum', 'mean', 'max', '', 5, ['sum'], null]
const DIRECTIONS = [undefined, undefined, 'increase', 'decrease', 'decrease', 'x', '', 5, null, ['increase']]
const TARGETS = [0, 1, 2, 5, 10, 20, 200, 700, 1800, 3600, 36000, '10', ' 7 ', 'x', '', null, undefined, true, -5, 3.5, 1e21, [10], 'Infinity', '-Infinity']
const STARTS = [undefined, undefined, undefined, 0, 800, 9, -3, '5', 'x', null, true, 'Infinity']
const SCOPES = [undefined, undefined, 'current', 'current', 'current', 'overall', 'x', true, null, '']
const PERIODS = [undefined, 'day', 'week', 'week', 'month', 'rolling', 'rolling', 'year', 5, null]
const WINDOWS = [undefined, 3, 7, 1, 0, '3', 30, 2.5, -2, null, 'x']
const BOUNDS = [undefined, null, 0, 2, 70, 90, 4, '70', 'x', '', true, -3, 6.5]
const BASES = [undefined, 'count', 'field', 'field', 'rollup', 'rollup', 'value', 'x', null, 5]
const KEYS = [undefined, 'reps', 'weight', 'weight', 'volume', 'gone', '', null]
const CADENCES = [undefined, null, 'daily', [], 5]
const NO_GOALS = [undefined, null, {}, { cadence: { frequency: 'daily' } }, { type: null, targetValue: 5 }, 'streak', [], 5, false, { targetValue: 3 }]
const ODD_TYPES = ['weird', 'Reach', '', 0, 5, false, true, [], ['streak'], {}]

function someCadence(r) {
  if (r.chance(0.08)) return r.pick(CADENCES)
  return { frequency: r.pick(FREQS), timesPerPeriod: r.pick(TIMES), rate: r.pick(RATES) }
}

// A goal of `type` for a tracker of `substrate`, as a record may hold it.
function someGoal(r, type, substrate) {
  const g = { type }
  if (substrate === 'dataset' || r.chance(0.1)) {
    g.basis = r.pick(BASES)
    g.key = r.pick(KEYS)
  }
  if (type === 'streak' || type === 'limit' || r.chance(0.25)) g.cadence = someCadence(r)
  if (type === 'reach' || r.chance(0.15)) {
    g.aggregation = r.pick(AGGS)
    g.startValue = r.pick(STARTS)
    g.scope = r.pick(SCOPES)
    g.period = r.pick(PERIODS)
    g.rollingWindowDays = r.pick(WINDOWS)
  }
  if (type !== 'range' || r.chance(0.2)) g.targetValue = r.pick(TARGETS)
  if (type === 'reach' || type === 'limit' || r.chance(0.2)) g.direction = r.pick(DIRECTIONS)
  if (type === 'range' || r.chance(0.1)) {
    g.min = r.pick(BOUNDS)
    g.max = r.pick(BOUNDS)
  }
  return g
}

const SCALES = [0, 0, 1, 1, 2, 3, 6, undefined, null, '2', 7, 2.9, -1, 0.5, true, [2], 'x', 1e21]
const UNITS = ['km', 'kg', 'h', '', undefined, null, 5, ' spaced ', [], ['a', 'b'], true, {}]
const DATASETS = [
  { fields: [{ key: 'reps', label: 'Reps', type: 'number', scale: 0 }, { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 }], rollups: [{ key: 'volume', label: 'Volume', expr: 'reps * weight' }] },
  { fields: [{ key: 'reps' }, { key: 'weight', unit: 5, scale: '2' }, { key: 'weight', unit: 'lb', scale: 2 }, 5, 'x', { key: 7, scale: 1 }], rollups: [{ key: 'volume', expr: 'reps *' }, { key: 'volume', expr: 'reps + weight' }] },
  { fields: [{ key: 'weight', scale: 7, unit: '' }, { key: 'reps', scale: 2.9 }], rollups: [{ key: 'volume' }, { key: 'gone', expr: 'weight / reps' }] },
  {},
  { fields: [], rollups: [] },
  { fields: [{ key: '__proto__', scale: 2 }, { key: 'reps', scale: 0 }, { key: 'weight', scale: 1, unit: ' kg ' }], rollups: [{ key: 'volume', expr: '__proto__ + reps' }, { key: 'weight', expr: 'weight * 2' }] },
  { fields: [{ key: 'reps', scale: 0 }, { key: 'weight', scale: 1, unit: 'kg' }], rollups: [{ key: 'volume', expr: 'reps * weight / (reps - reps)' }, { key: 'gone', expr: 5 }] },
]
const SUBSTRATES = ['number', 'number', 'number', 'time', 'list', 'dataset', 'dataset', 'game', 'project', 'hologram']

// A tracker's record value around `goal`.
function someTracker(r, substrate, goal) {
  const v = {}
  if (substrate === 'dataset') Object.assign(v, r.pick(DATASETS))
  if (substrate === 'number' || substrate === 'project' || substrate === 'hologram' || r.chance(0.15)) {
    v.scale = r.pick(SCALES)
    v.unit = r.pick(UNITS)
  }
  if (goal !== undefined) v.goal = goal
  return json(v)
}

const entriesFor = (r, substrate, now) =>
  substrate === 'time' ? timeList(r, now) : substrate === 'list' || substrate === 'game' ? itemList(r, now, substrate) : substrate === 'dataset' ? rowList(r, now) : numberList(r, now)

// The JS's own shapes for the Swift side's records.
const trackerOf = (substrate, value, i = 0) => ({ substrate, uri: `at://did:plc:test/to.atpota.tracker.${substrate}/t${i}`, rkey: `t${i}`, value })
const entriesOf = (list) => list.map((value, i) => ({ rkey: `e${i}`, value }))

/* ---- deriveGoalStatus ------------------------------------------------------------ */

// How the JS reads a goal's type: which branch it takes.
const kindOf = (value) => {
  const goal = value?.goal
  if (!goal || goal.type == null) return 'none'
  return ['streak', 'reach', 'range', 'limit'].includes(goal.type) ? goal.type : 'other'
}

// Stops on an input the Swift port is not meant to answer as the JS does.
function checkStatusCase(fail, substrate, value, list) {
  const kind = kindOf(value)
  const goal = value?.goal
  const numberLike = !['time', 'list', 'dataset', 'game'].includes(substrate)
  for (const v of list || []) {
    checkKey(fail, v.date)
    if (numberLike && ['streak', 'reach', 'limit'].includes(kind) && v.value != null && typeof v.value !== 'number') fail(`a number entry's value of ${JSON.stringify(v.value)} is not a number: metrics reads it as missing in the Swift port`)
    if (v.fields != null && !Array.isArray(v.fields)) fail('fields is not a list')
  }
  if (kind === 'none' || kind === 'other') return
  const frequency = goal.cadence?.frequency
  if (inherited(frequency)) fail(`a frequency of ${JSON.stringify(frequency)} names a member of Object.prototype`)
  if (substrate === 'dataset' && kind !== 'streak') {
    for (const list of [value.fields, value.rollups]) {
      if (list != null && !Array.isArray(list)) fail('fields or rollups is not a list')
      for (const def of list || []) {
        if (def === null) fail('the JS throws on a null field or rollup')
        if (typeof goal.key !== 'string' && def.key === goal.key) fail(`a goal key of ${JSON.stringify(goal.key)} matches a definition without a string key: the Swift port binds nothing there`)
      }
    }
  }
}

const spellStatus = (s) => [String(s.type), s.met, num(s.progress), num(s.current), num(s.target), num(s.min), num(s.max), String(s.unit), s.direction == null ? null : String(s.direction), s.label, s.indeterminate]

// 04 §5.8's rows: [substrate, value, entries (null: not loaded), now].
function specRows() {
  const NOW = new Date(2026, 9, 18, 20, 20).getTime()
  const MORNING = new Date(2026, 9, 18, 7, 0).getTime()
  const e = (day, value, extra = {}) => ({ date: `2026-10-${two(day)}`, value, ...extra })
  const dated = (date, value, extra = {}) => ({ date, value, ...extra })
  const kg = { scale: 1, unit: 'kg' }
  const hours = { scale: 1, unit: 'h' }
  const down = { type: 'reach', aggregation: 'latest', targetValue: 700, direction: 'decrease' }
  const strength = { fields: [{ key: 'reps', type: 'number', scale: 0 }, { key: 'weight', type: 'number', unit: 'kg', scale: 1 }], rollups: [{ key: 'volume', expr: 'reps * weight' }] }
  const row = (day, cells) => ({ date: `2026-10-${two(day)}`, fields: Object.entries(cells).map(([key, value]) => ({ key, value })) })
  const ones = (...days) => days.map((d) => e(d, 1))
  return [
    ['number', kg, [e(17, 718)], NOW],
    ['number', { goal: { cadence: { frequency: 'daily' } } }, [e(17, 3)], NOW],
    ['number', { goal: { type: 'reach', targetValue: 5 } }, null, NOW],
    ['number', { ...kg, goal: down }, [e(17, 718)], NOW],
    ['number', { ...kg, goal: { ...down, startValue: 800 } }, [e(17, 718)], NOW],
    ['number', { ...kg, goal: { ...down, startValue: 800 } }, [], NOW],
    ['number', { scale: 1, unit: 'km', goal: { type: 'reach', aggregation: 'sum', targetValue: 200, period: 'week', scope: 'current' } }, [e(9, 75), e(15, 80), e(17, 61)], NOW],
    ['number', { scale: 1, unit: 'km', goal: { type: 'reach', aggregation: 'sum', targetValue: 200 } }, [e(9, 75), e(15, 80), e(17, 61)], NOW],
    ['number', { goal: { type: 'reach', aggregation: 'mean', targetValue: 4, period: 'week', scope: 'current' } }, [e(11, 1), e(12, 3), e(13, 4), e(14, 5)], NOW],
    ['number', { goal: { type: 'reach', aggregation: 'mean', targetValue: 4, period: 'rolling', rollingWindowDays: 3, scope: 'current' } }, [e(14, 1), e(16, 3), e(17, 4), e(18, 5)], NOW],
    ['number', { goal: { type: 'reach', aggregation: 'latest', targetValue: 0 } }, [e(18, 0)], NOW],
    ['number', { ...hours, goal: { type: 'range', min: 70, max: 90 } }, [e(17, 75), e(18, 62)], NOW],
    ['number', { ...hours, goal: { type: 'range', min: 70 } }, [e(17, 75)], NOW],
    ['number', { ...hours, goal: { type: 'range', min: 70, max: 90 } }, [], NOW],
    ['number', { goal: { type: 'limit', targetValue: 2, cadence: { frequency: 'daily' } } }, [e(17, 3), e(18, 1)], NOW],
    ['number', { goal: { type: 'limit', targetValue: 5, cadence: { frequency: 'weekly' } } }, [e(12, 3), e(18, 4)], NOW],
    ['number', { goal: { type: 'limit', targetValue: 0, cadence: { frequency: 'daily' } } }, [e(10, 2), e(15, 0)], NOW],
    ['number', { goal: { type: 'limit', targetValue: 0, cadence: { frequency: 'daily' } } }, [], NOW],
    ['number', { goal: { type: 'limit', targetValue: 0, cadence: { frequency: 'daily' } } }, [e(18, 1)], NOW],
    ['number', { goal: { type: 'streak', cadence: { frequency: 'daily' } } }, ones(13, 14, 15, 16, 17), NOW],
    ['number', { goal: { type: 'streak', cadence: { frequency: 'daily' } } }, ones(14, 15, 16, 17, 18), NOW],
    ['number', { goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } } }, ones(5, 6, 8, 12, 13, 14, 16), NOW],
    ['number', { goal: { type: 'streak', cadence: { frequency: 'daily', rate: 80 } } }, [e(14, 1), e(15, 0), e(16, 1), e(17, 1), e(18, 1)], NOW],
    ['list', { goal: { type: 'streak', cadence: { frequency: 'daily' } } }, [e(16, 1), e(16, 1), e(17, 1)], NOW],
    ['time', { goal: { type: 'reach', aggregation: 'sum', targetValue: 1800, cadence: { frequency: 'daily' } } }, [e(17, 2100), e(18, 1500), e(18, 3960)], NOW],
    ['time', { goal: { type: 'reach', aggregation: 'sum', targetValue: 36000, period: 'week', scope: 'current' } }, [e(17, 2100), e(18, 1500)], NOW],
    ['time', { goal: { type: 'limit', targetValue: 3600, cadence: { frequency: 'daily' } } }, [e(18, 1500), e(18, 3960)], NOW],
    ['list', { goal: { type: 'reach', basis: 'count', targetValue: 10 } }, [e(16, 1), e(17, 1), e(18, 1)], NOW],
    ['list', { goal: { type: 'reach', basis: 'count', targetValue: 10, period: 'month', scope: 'current' } }, [dated('2026-09-30', 1), e(16, 1), e(17, 1)], NOW],
    ['game', { goal: { type: 'reach', basis: 'count', targetValue: 3 } }, [e(17, 301), e(18, undefined)], NOW],
    ['dataset', { ...strength, goal: { type: 'reach', basis: 'field', key: 'weight', aggregation: 'latest', targetValue: 1000 } }, [row(16, { reps: 5, weight: 800 }), row(18, { reps: 5, weight: 850 })], NOW],
    ['dataset', { ...strength, goal: { type: 'reach', basis: 'rollup', key: 'volume', aggregation: 'sum', targetValue: 1000 } }, [row(16, { reps: 5, weight: 800 }), row(18, { reps: 8 })], NOW],
    ['dataset', { ...strength, goal: { type: 'reach', basis: 'count', targetValue: 3 } }, [row(16, { reps: 5 }), row(18, { reps: 8 })], NOW],
    ['dataset', { ...strength, goal: { type: 'reach', basis: 'field', key: 'gone', targetValue: 3 } }, [row(16, { reps: 5 })], NOW],
    ['dataset', { ...strength, goal: { type: 'reach', targetValue: 3 } }, [row(16, { reps: 5 })], NOW],
    ['number', { goal: { type: 'weird', targetValue: 3 } }, [e(18, 1)], NOW],
    ['project', { goal: { type: 'reach', targetValue: 1 } }, [], NOW],
    // check-trackers: a latest reading going down is not met before the weigh-in.
    ['number', { ...kg, goal: { ...down, cadence: { frequency: 'daily' } } }, [e(17, 718)], MORNING],
    ['number', { ...kg, goal: { ...down, period: 'day', scope: 'current' } }, [e(17, 718)], MORNING],
    ['number', { ...kg, goal: { ...down, cadence: { frequency: 'daily' }, period: 'day', scope: 'current' } }, [e(17, 718)], MORNING],
    ['number', { ...kg, goal: { ...down, cadence: { frequency: 'daily' }, period: 'day', scope: 'current' } }, [e(17, 718), e(18, 699)], MORNING],
    // check-tracker-models: a linked water goal, met.
    ['number', { unit: 'gl', goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 8, cadence: { frequency: 'daily' } } }, [e(18, 9)], NOW],
    // What is not a number where one is read: an open tracker and a range read `Number(x)` of the last entry.
    ['number', kg, [e(18, null)], NOW],
    ['number', kg, [{ date: '2026-10-18' }], NOW],
    ['number', { scale: 1, unit: 5, goal: { type: 'range', min: '70', max: null } }, [e(18, '75')], NOW],
    ['number', { scale: 1, goal: { type: 'range', min: 70, max: 90 } }, [e(17, 62), e(18, true)], NOW],
    ['number', kg, [e(18, [718])], NOW],
    ['number', kg, [e(18, {})], NOW],
    ['number', { goal: { type: 5 } }, [e(18, 1)], NOW],
    // A date that is no day, where a cap of 0 counts the days since, and a day after today.
    ['number', { goal: { type: 'limit', targetValue: 0 } }, [dated('zz', 1), e(10, 2)], NOW],
    ['number', { goal: { type: 'limit', targetValue: 0 } }, [e(10, 2), e(25, 2)], NOW],
    ['time', { goal: { type: 'range', min: 60 } }, [e(18, 90)], NOW],
    // Times that are not whole: 2.9 asks for 2.
    ['number', { goal: { type: 'streak', cadence: { timesPerPeriod: 2.9 } } }, [e(17, 2), e(18, 2)], NOW],
    ['number', { goal: { type: 'streak', cadence: { timesPerPeriod: 2.9 } } }, [e(17, 3), e(18, 1)], NOW],
    ['number', { goal: { type: 'streak', cadence: { timesPerPeriod: 2.9, rate: 50.9 } } }, [e(16, 1), e(17, 2), e(18, 2)], NOW],
    // No way to go: a start and a target that are both infinite leave NaN between them.
    ['number', { goal: { type: 'reach', aggregation: 'sum', targetValue: 'Infinity', startValue: 'Infinity' } }, [e(18, 3)], NOW],
    ['number', { goal: { type: 'reach', aggregation: 'sum', targetValue: 'Infinity', startValue: 'Infinity' } }, [e(17, 1e308), e(18, 1e308)], NOW],
    ['number', { goal: { type: 'reach', aggregation: 'sum', targetValue: 'Infinity', direction: 'decrease' } }, [e(18, 3)], NOW],
    // A rollup's names: a field called __proto__ is none, and a field that is no object is called undefined.
    ['dataset', { fields: [{ key: '__proto__', scale: 2 }, { key: 'reps', scale: 0 }], rollups: [{ key: 'volume', expr: '__proto__ + reps' }], goal: { type: 'reach', basis: 'rollup', key: 'volume', aggregation: 'sum', targetValue: 10 } }, [row(16, { reps: 5 })], NOW],
    ['dataset', { fields: [5, { key: 'reps', scale: 0 }], rollups: [{ key: 'volume', expr: 'undefined + reps' }], goal: { type: 'reach', basis: 'rollup', key: 'volume', aggregation: 'sum', targetValue: 10 } }, [row(16, { reps: 5 })], NOW],
    ['dataset', { fields: [{ key: 'reps', scale: 0 }], rollups: [{ key: 'volume', expr: 'undefined + reps' }], goal: { type: 'reach', basis: 'rollup', key: 'volume', aggregation: 'sum', targetValue: 10 } }, [row(16, { reps: 5 })], NOW],
  ]
}

async function statusFixture(load, fail, entry, seed, scale = 1) {
  const { goals } = await modules(load, fail)
  const r = random(seed)
  const count = (n) => Math.max(1, Math.round(n * (entry.full ? 1 : 0.35) * scale))
  const nows = moments(r, entry)
  const trackers = []
  const lists = []
  const cases = []

  function add(substrate, value, list, now) {
    let v = json(value)
    const entries = list === null ? null : json(list)
    const kind = kindOf(v)
    if (kind === 'streak' && entries) {
      const frequency = v.goal.cadence?.frequency
      // habitStreak never returns once its walk reaches the day after one the
      // zone skipped (Pacific/Apia, 31 December 2011): read such a list by the week.
      if (!['weekly', 'monthly', 'yearly'].includes(frequency) && entries.some((x) => typeof x.date === 'string' && afterSkippedDay(x.date))) {
        v = { ...v, goal: { ...v.goal, cadence: { ...(v.goal.cadence && typeof v.goal.cadence === 'object' && !Array.isArray(v.goal.cadence) ? v.goal.cadence : {}), frequency: 'weekly' } } }
      }
      // A target past an Int counts as Int.max in the Swift walk: keep the counts under it.
      const times = Math.floor(Number(v.goal.cadence?.timesPerPeriod))
      if (times >= 2 ** 63 && entries.some((x) => Math.abs(Number(x.value) || 0) >= 2 ** 60)) v = { ...v, goal: { ...v.goal, cadence: { ...v.goal.cadence, timesPerPeriod: 2 } } }
    }
    // A goal key that is not a string binds nothing in the port, and in the JS
    // it matches a definition that has no key either: give such a goal a real one.
    if (substrate === 'dataset' && v.goal && typeof v.goal === 'object' && typeof v.goal.key !== 'string') {
      if ([...(v.fields || []), ...(v.rollups || [])].some((def) => def.key === v.goal.key)) v = { ...v, goal: { ...v.goal, key: 'reps' } }
    }
    checkStatusCase(fail, substrate, v, entries)
    let status
    try {
      status = goals.deriveGoalStatus(trackerOf(substrate, v), entries && entriesOf(entries), { now: new Date(now) })
    } catch (err) {
      fail(`deriveGoalStatus threw on ${JSON.stringify(v)}: ${err.message}. Take the input out.`)
    }
    const listAt = entries === null ? null : lists.push(entries) - 1
    cases.push([trackers.push({ s: substrate, v }) - 1, listAt, now, ...spellStatus(status)])
  }

  if (entry.full) for (const [substrate, value, list, now] of specRows()) add(substrate, value, list, now)
  // A tracker that is missing (a linked one that is gone).
  const missing = goals.deriveGoalStatus(null, [], { now: new Date(nows[0]) })
  const absent = spellStatus(missing)

  for (let i = 0; i < count(90); i++) {
    const substrate = SUBSTRATES[i % SUBSTRATES.length]
    const now = r.pick(nows)
    const list = entriesFor(r, substrate, now)
    // One list read under several goals: each kind of goal, and a tracker with none.
    const types = ['streak', 'reach', (Math.floor(i / SUBSTRATES.length) + i) % 2 ? 'limit' : 'range']
    if (i % 5 === 0) types.push(r.pick(ODD_TYPES))
    for (const type of types) add(substrate, someTracker(r, substrate, someGoal(r, type, substrate)), list, now)
    if (i % 4 === 0) add(substrate, someTracker(r, substrate, r.pick(NO_GOALS)), list, now)
    if (i % 9 === 0) add(substrate, someTracker(r, substrate, someGoal(r, r.pick(['reach', 'limit', 'streak', 'range']), substrate)), null, now)
  }
  // A number tracker's last entry as an open tracker and a range read it: any kind of value.
  const odd = [null, undefined, '75', ' 7 ', 'x', '', true, false, [], [718], [1, 2], {}, 0, -3, 2.5, 1e21, 'Infinity', '-Infinity']
  for (let i = 0; i < odd.length; i++) {
    const last = json({ date: '2026-10-18', value: odd[i] })
    const list = [{ date: '2026-10-17', value: 62 }, last]
    add('number', { scale: [1, 0, 2][i % 3], unit: 'kg' }, list, nows[0])
    add('number', { scale: 1, goal: { type: 'range', min: 70, max: i % 2 ? 90 : undefined } }, list, nows[0])
  }

  return {
    about:
      'deriveGoalStatus in one zone. tz and offsets: as in js-core-date-<zone>.json. trackers: { s, the substrate (hologram: none this app knows); v, the record value }. lists: lists of entries, each entry its record value. missing: the status of a tracker that is null. cases: [tracker, list, now, type, met, progress, current, target, min, max, unit, direction, label, indeterminate]: the places of the tracker and of the list (null: entries not loaded), now in ms, then deriveGoalStatus(tracker, entries, { now }). type, unit and direction are String() of what the JS answered (direction null for none); a number is itself when whole, else the 16 hex digits of its bits.',
    ...zoneBlock(entry.zone),
    missing: absent,
    trackers,
    lists,
    cases,
  }
}

/* ---- pace.js -------------------------------------------------------------------- */

// A date as pace.js is handed one: an ISO string in a form JSDate.parse reads, or text that is no date.
function someStamp(r, around, span) {
  const d = new Date(around + r.int(-span, span) * DAY + r.int(0, 86399) * 1000)
  return r.pick([d.toISOString(), d.toISOString(), `${keyOf(d)}T${two(d.getHours())}:${two(d.getMinutes())}`, keyOf(d), `${keyOf(d)}T${two(d.getHours())}:${two(d.getMinutes())}:${two(d.getSeconds())}+02:00`])
}

async function paceFixture(load, fail, entry, seed, scale = 1) {
  const { pace } = await modules(load, fail)
  const r = random(seed)
  const count = (n) => Math.max(1, Math.round(n * (entry.full ? 1 : 0.4) * scale))
  const nows = moments(r, entry)
  const spellTarget = (p) => [p.hasPace, p.onPace, num(p.expectedToday), num(p.requiredRate), num(p.projectedFinishValue), num(p.deltaFromExpected)]
  const numbers = [0, 0, 1, 10, 100, 40, 80, 71.8, 70, -5, 2.5, 1e6, 1e21]

  const days = []
  for (let i = 0; i < count(80); i++) {
    const a = r.pick(nows) + r.int(-40, 40) * DAY + r.int(0, 86399) * 1000
    const b = r.chance(0.2) ? a + r.int(-7200, 7200) * 1000 : r.pick(nows) + r.int(-400, 400) * DAY + r.int(0, 86399) * 1000
    days.push([a, b, pace.daysBetween(new Date(a), new Date(b))])
    // The same from the strings.
    if (pace.daysBetween(new Date(a).toISOString(), new Date(b).toISOString()) !== days[days.length - 1][2]) fail('daysBetween no longer reads an ISO string as its Date')
  }

  // 04 §5.15's straight line, then draws. A date is ms, a string, or null (missing).
  const target = []
  function addTarget(p) {
    for (const k of ['startDate', 'targetDate']) if (typeof p[k] === 'string') checkStamp(fail, p[k])
    const call = { ...p, startDate: typeof p.startDate === 'number' ? new Date(p.startDate) : p.startDate, targetDate: typeof p.targetDate === 'number' ? new Date(p.targetDate) : p.targetDate, today: new Date(p.today) }
    target.push({ ...json(p), startValue: num(p.startValue), targetValue: num(p.targetValue), current: num(p.current), r: spellTarget(pace.targetPace(call)) })
  }
  const d = (day) => new Date(2026, 9, day, 9, 0).getTime()
  addTarget({ startValue: 0, targetValue: 100, startDate: d(1), targetDate: d(11), direction: 'increase', current: 40, today: d(6) })
  addTarget({ startValue: 80, targetValue: 70, startDate: d(1), targetDate: d(11), direction: 'decrease', current: 74, today: d(6) })
  addTarget({ startValue: 0, targetValue: 100, startDate: null, targetDate: d(11), direction: 'increase', current: 40, today: d(6) })
  addTarget({ startValue: 0, targetValue: 100, startDate: d(1), targetDate: null, direction: 'increase', current: 40, today: d(6) })
  addTarget({ startValue: 0, targetValue: 100, startDate: d(1), targetDate: d(1), direction: 'increase', current: 40, today: d(1) })
  addTarget({ startValue: 0, targetValue: 100, startDate: d(11), targetDate: d(1), direction: 'increase', current: 40, today: d(6) })
  addTarget({ startValue: 0, targetValue: 100, startDate: 'nonsense', targetDate: '2026-10-11', direction: 'increase', current: 40, today: d(6) })
  addTarget({ startValue: 0, targetValue: 100, startDate: '2026-10-01', targetDate: 'x', direction: 'decrease', current: 40, today: d(6) })
  for (let i = 0; i < count(70); i++) {
    const today = r.pick(nows)
    const start = today + r.int(-60, 10) * DAY
    const end = start + r.int(-5, 120) * DAY
    const date = (ms) => (r.chance(0.5) ? ms : r.chance(0.08) ? r.pick([null, 'nonsense', 'x']) : someStamp(r, ms, 0))
    addTarget({ startValue: r.pick(numbers), targetValue: r.pick(numbers), startDate: date(start), targetDate: date(end), direction: r.pick(['increase', 'increase', 'decrease', 'x', '']), current: r.pick(numbers), today })
  }

  // The same through a tracker record.
  const tracker = []
  const dates = (ms) => r.pick([undefined, null, 5, true, 'nonsense', '', someStamp(r, ms, 20), someStamp(r, ms, 20), someStamp(r, ms, 200), someStamp(r, ms, 200)])
  for (let i = 0; i < count(80); i++) {
    const today = r.pick(nows)
    let goal = r.pick(NO_GOALS)
    if (r.chance(0.9)) {
      goal = someGoal(r, r.chance(0.85) ? 'reach' : r.pick(['streak', 'limit', 'range', 'weird']), 'number')
      goal.deadline = dates(today + 30 * DAY)
    }
    const value = json({ scale: r.pick(SCALES), startDate: dates(today - 30 * DAY), targetDate: dates(today + 60 * DAY), goal })
    // A date that is not a string counts as missing in the port: the row holds the record so read.
    const read = json(value)
    for (const holder of [read, read.goal]) {
      if (!holder || typeof holder !== 'object') continue
      for (const k of ['startDate', 'targetDate', 'deadline']) {
        if (holder[k] != null && typeof holder[k] !== 'string') delete holder[k]
        else checkStamp(fail, holder[k])
      }
    }
    const current = r.pick(numbers)
    tracker.push({ v: read, current: num(current), today, r: spellTarget(pace.targetPaceForTracker({ value: read }, { current, today: new Date(today) })) })
  }

  const project = []
  for (let i = 0; i < count(60); i++) {
    const today = r.pick(nows)
    const start = today + r.int(-90, 10) * DAY
    const end = start + r.int(-5, 150) * DAY
    const date = (ms) => (r.chance(0.3) ? ms : r.chance(0.12) ? r.pick([null, 'nonsense', '']) : someStamp(r, ms, 0))
    const p = { startDate: date(start), targetDate: date(end), actualPct: r.pick([0, 0.25, 0.5, 0.5, 0.75, 1, 0.3333333333333333]), today }
    for (const k of ['startDate', 'targetDate']) if (typeof p[k] === 'string') checkStamp(fail, p[k])
    const answer = pace.projectPace({ ...p, startDate: typeof p.startDate === 'number' ? new Date(p.startDate) : p.startDate, targetDate: typeof p.targetDate === 'number' ? new Date(p.targetDate) : p.targetDate, today: new Date(today) })
    project.push({ ...p, actualPct: num(p.actualPct), r: [answer.hasPace, answer.onPace, num(answer.expectedPct)] })
  }

  return {
    about:
      'pace.js in one zone. tz and offsets: as in js-core-date-<zone>.json. A number is itself when whole, else the 16 hex digits of its bits; an instant is ms since 1970. days: [a, b, daysBetween(a, b)]. target: targetPace({ startValue, targetValue, startDate, targetDate, direction, current, today }) as r = [hasPace, onPace, expectedToday, requiredRate, projectedFinishValue, deltaFromExpected]; a date is ms (a Date), a string, or null. tracker: targetPaceForTracker({ value: v }, { current, today }) as the same six. project: projectPace({ startDate, targetDate, actualPct, today }) as r = [hasPace, onPace, expectedPct].',
    ...zoneBlock(entry.zone),
    days,
    target,
    tracker,
    project,
  }
}

/* ---- goalText.js ------------------------------------------------------------------ */

const METHODS = { number: ['toggle', 'counter', 'value', 'rating', 'rating', 'timer'], time: ['clock'], list: ['note', 'composer', 'choice'], dataset: ['form'], game: ['scorecard'], project: [undefined], hologram: ['value'] }
const ODD_METHODS = [undefined, null, '', 'Slider', 'ΟΔΟΣ', 'TIMER', 5, true, 'İ', ['rating']]
const VOCABULARIES = [undefined, [], ['Pasta', 'Curry', 'Soup', 'Salad', 'Stew'], ['Run', 'Swim'], ['a', '', null, 'b', 0, 'c', 5, 'd'], ['one'], ['x', 'y', 'z'], ['x', 'y', 'z', 'w'], [['a', 'b'], { k: 1 }, true]]
const RATINGS = [undefined, { min: 1, max: 5 }, { min: 0, max: 10 }, { min: '2', max: 'x' }, {}, null, { min: null }, 'x', { min: 1.5, max: 1e21 }]

function checkWords(fail, value) {
  const goals = [value?.goal].filter((g) => g && typeof g === 'object')
  for (const g of goals) {
    for (const word of [g.cadence?.frequency, g.period, g.aggregation]) if (inherited(word)) fail(`${JSON.stringify(word)} names a member of Object.prototype`)
    if (g.deadline != null && typeof g.deadline !== 'string') fail('a deadline that is not a string is no date in the Swift port')
    checkStamp(fail, g.deadline)
    if (typeof g.key !== 'string') for (const def of value.fields || []) if (def && def.key === g.key && g.basis === 'field' && g.key) fail('a goal key that is not a string matches a field')
  }
  if (inherited(value?.inputMethod)) fail('an input method names a member of Object.prototype')
  if (value?.targetDate != null && typeof value.targetDate !== 'string') fail('a targetDate that is not a string is no date in the Swift port')
  checkStamp(fail, value?.targetDate)
  if (value?.vocabulary != null && !Array.isArray(value.vocabulary)) fail('the JS throws on a vocabulary that is not a list')
  for (const def of value?.fields || []) if (def === null) fail('the JS throws on a null field')
}

// scale.js#clampScale: what fromStored makes of a scale.
const clampScale = (s) => (Number.isFinite(s) ? Math.max(0, Math.min(6, Math.trunc(s))) : 0)

async function wordsFixture(load, fail, { dated = false, seed = 861, scale = 1 } = {}) {
  const { goalText, settings } = await modules(load, fail)
  const r = random(seed)
  const NOW = new Date(2026, 9, 18, 20, 20)
  const now = NOW.getTime()
  const local = (...a) => new Date(...a).toISOString()
  const deadlines = [undefined, undefined, undefined, local(2026, 9, 31), local(2026, 9, 31), '2026-12-01T09:00:00+02:00', '2026-10-31', '2027-01-04T12:00', 'nonsense', '', null, '31/10/2026', 'not a date at all']
  const targetDates = [undefined, local(2026, 10, 27, 9), local(2026, 9, 31, 9), local(2026, 9, 18, 20, 20), local(2026, 9, 18, 9), local(2026, 9, 14, 9), local(2026, 9, 19, 20), local(2026, 9, 31, 20, 19), local(2026, 10, 1, 9), '2026-10-20', 'nonsense', '', null]

  function wordsTracker(i) {
    const substrate = SUBSTRATES[i % SUBSTRATES.length]
    let goal = r.pick(NO_GOALS)
    if (r.chance(0.85)) {
      goal = someGoal(r, r.chance(0.9) ? r.pick(['streak', 'reach', 'reach', 'range', 'limit']) : r.pick(ODD_TYPES), substrate)
      goal.deadline = r.pick(deadlines)
    }
    const v = someTracker(r, substrate, goal) || {}
    const method = r.chance(0.85) ? r.pick(METHODS[substrate]) : r.pick(ODD_METHODS)
    if (method !== undefined) v.inputMethod = method
    if (substrate === 'list' || r.chance(0.1)) v.vocabulary = r.pick(VOCABULARIES)
    if (substrate === 'project' || r.chance(0.1)) v.targetDate = r.pick(targetDates)
    if (v.inputMethod === 'rating' || r.chance(0.1)) v.rating = r.pick(RATINGS)
    // A goal key that is not a string binds nothing in the port: give such a goal a real one.
    if (v.goal && typeof v.goal === 'object' && v.goal.basis === 'field' && v.goal.key && typeof v.goal.key !== 'string') v.goal.key = 'weight'
    return { substrate, value: json(v) }
  }

  const answer = (substrate, value, at) => {
    checkWords(fail, value)
    const t = trackerOf(substrate, value)
    const g = value.goal
    const goal = g && typeof g === 'object' && !Array.isArray(g) ? g : null
    const unit = settings.goalMeasure(t, [], goal).unit
    try {
      return {
        s: substrate,
        v: value,
        now: at,
        clause: goalText.goalClause(t),
        spec: goalText.specLine(t, { now: new Date(at) }),
        bare: goalText.specLine(t, { goal: false, now: new Date(at) }),
        words: goalText.goalWords(t),
        pace: goalText.paceWords(t, goal),
        scaleOf: clampScale(settings.goalScaleOf(value, goal)),
        unit: unit ? String(unit) : '',
      }
    } catch (err) {
      return fail(`goalText threw on ${JSON.stringify(value)}: ${err.message}. Take the input out.`)
    }
  }

  // The bench's own trackers (check-tracker-models, 04 §5.14) come in js-goals-accounts.json.
  const trackers = []
  // What the generator rarely draws together: seconds that are not whole (a clause cuts them, the words round
  // them), a scale that is not whole, a sum of nothing, an input method that is no string, a word to trim.
  const fixed = [
    ['time', { inputMethod: 'clock', goal: { type: 'limit', targetValue: 3.5 } }],
    ['time', { inputMethod: 'clock', goal: { type: 'reach', aggregation: 'sum', targetValue: 59.5, period: 'week', scope: 'current' } }],
    ['time', { inputMethod: 'clock', unit: 'x', goal: { type: 'range', min: 0.5, max: 89.5 } }],
    ['number', { scale: 2.9, unit: 'kg', goal: { type: 'reach', targetValue: 3.5 } }],
    ['number', { scale: 0.5, goal: { type: 'limit', targetValue: 3.5 } }],
    ['number', { unit: 'km', goal: { type: 'reach', aggregation: 'sum', period: 'week', targetValue: 0 } }],
    ['number', { unit: 'km', goal: { type: 'reach', aggregation: 'sum', period: 'month', targetValue: -5 } }],
    ['number', { unit: 'km', inputMethod: ['rating'], rating: { min: 0, max: 10 }, goal: { type: 'reach', aggregation: 'sum', period: 'year', targetValue: 3650 } }],
    ['number', { inputMethod: 'rating', unit: 'stars' }],
    ['list', { goal: { type: 'limit', targetValue: 2, cadence: { frequency: [] } } }],
    ['number', { goal: { type: 'reach', targetValue: 5, deadline: 'not a date at all' } }],
    ['project', { inputMethod: 'value', targetDate: 'not a date at all' }],
  ]
  if (!dated) for (const [substrate, value] of fixed) trackers.push(answer(substrate, json(value), now))
  for (let i = 0; i < Math.round((dated ? 60 : 150) * scale); i++) {
    const { substrate, value } = wordsTracker(i)
    const row = answer(substrate, value, r.chance(0.8) ? now : now + r.int(-40, 40) * DAY + r.int(0, 86399) * 1000)
    // The en-GB file keeps the rows that word a date or group a number.
    if (dated && !/due |by \w|\d[,.]\d{3}/.test(`${row.spec} ${row.words} ${row.pace}`)) continue
    trackers.push(row)
  }

  // goalWords and paceWords for a goal that is handed in: null is no goal.
  const given = []
  for (let i = 0; i < Math.round((dated ? 30 : 70) * scale); i++) {
    const { substrate, value } = wordsTracker(i * 3 + 1)
    let goal = i % 9 === 0 ? null : someGoal(r, r.pick(['streak', 'reach', 'reach', 'reach', 'range', 'limit']), substrate)
    if (goal) {
      goal.deadline = r.pick(deadlines)
      if (goal.basis === 'field' && goal.key && typeof goal.key !== 'string') goal.key = 'weight'
      goal = json(goal)
    }
    checkWords(fail, { ...value, goal })
    const t = trackerOf(substrate, value)
    const unit = settings.goalMeasure(t, [], goal).unit
    const row = { s: substrate, v: value, g: goal, words: goalText.goalWords(t, goal), pace: goalText.paceWords(t, goal), scaleOf: clampScale(settings.goalScaleOf(value, goal)), unit: unit ? String(unit) : '' }
    if (dated && !/by \w|\d[,.]\d{3}/.test(`${row.words} ${row.pace}`)) continue
    given.push(row)
  }

  const out = { trackers, given }
  if (!dated) {
    // goalLine: a goal at a scale, for a time tracker or any other.
    const lines = []
    for (const [g, at, substrate] of [
      [{ type: 'limit', targetValue: 2, cadence: { frequency: [] } }, 0, ''],
      [{ type: 'limit', targetValue: 2, cadence: { frequency: ' daily ' } }, 0, ''],
      [{ type: 'reach', targetValue: 5, deadline: 'not a date at all' }, 0, ''],
      [{ type: 'reach', targetValue: 3.5, startValue: -2.5 }, 0, 'time'],
      [{ type: 'range', min: 59.5, max: 3599.5 }, 0, 'time'],
      [{ type: 'reach', basis: ' field ', key: ' a  b ', targetValue: 5 }, 0, ''],
    ]) lines.push({ g, scale: at, time: substrate === 'time', line: goalText.goalLine(g, at, substrate) })
    for (let i = 0; i < Math.round(150 * scale); i++) {
      const substrate = r.pick(['', '', 'time', 'number', 'dataset'])
      const g = i % 23 === 0 ? r.pick(NO_GOALS) : someGoal(r, r.chance(0.92) ? r.pick(['streak', 'reach', 'reach', 'reach', 'range', 'limit']) : r.pick(ODD_TYPES), substrate === 'dataset' ? 'dataset' : 'number')
      if (g && typeof g === 'object' && !Array.isArray(g)) g.deadline = r.pick(deadlines)
      const goal = json(g)
      // The Swift takes a goal object, or none.
      const read = goal && typeof goal === 'object' && !Array.isArray(goal) ? goal : null
      if (read) checkStamp(fail, read.deadline)
      const at = r.pick([0, 0, 1, 2, 3, 6])
      if (goalText.goalLine(goal, at, substrate) !== goalText.goalLine(read, at, substrate)) fail('goalLine reads a goal that is no object as a goal')
      lines.push({ g: read, scale: at, time: substrate === 'time', line: goalText.goalLine(read, at, substrate) })
    }
    out.lines = lines

    // runOut: a due date against a moment.
    const runOut = []
    const stamps = ['', null, 'x', 'nonsense', '2026-10-18', '2026-10-31', '2026-10-25T12:00', local(2026, 9, 31), local(2026, 9, 18, 20, 20), local(2026, 9, 18, 8, 19), local(2026, 9, 19, 8, 21), local(2026, 9, 17, 8, 20), local(2026, 9, 17, 8, 19), local(2026, 10, 1, 8, 19), local(2026, 10, 1, 8, 20), local(2026, 11, 25, 12), local(2025, 0, 1), local(2030, 5, 1)]
    for (const s of stamps) {
      checkStamp(fail, s)
      runOut.push([s, now, goalText.runOut(s, NOW)])
    }
    for (let i = 0; i < Math.round(70 * scale); i++) {
      const at = now + r.int(-30, 30) * DAY + r.int(0, 86399) * 1000
      const due = someStamp(r, at, r.pick([1, 3, 15, 40, 400]))
      checkStamp(fail, due)
      runOut.push([due, at, goalText.runOut(due, new Date(at))])
    }
    out.runOut = runOut
    out.inputWords = goalText.INPUT_WORDS
    out.readTarget = [goalText.readTarget((n) => `<${n}>`, 'km', 8), goalText.readTarget((n) => `<${n}>`, '', 8), goalText.readTarget((n) => `<${n}>`, 'km', null), goalText.readTarget((n) => `<${n}>`, 'km', 0)]
  }
  return {
    about:
      'goalText.js in Europe/London, in the locale the file is named for. trackers: for a tracker of substrate s (hologram: none this app knows) with the record value v, at `now` (ms): clause, goalClause (null: none); spec, specLine(t, { now }); bare, specLine(t, { goal: false, now }); words, goalWords(t); pace, paceWords(t, its own goal when that is an object); scaleOf, trackerSettings.js#goalScaleOf as fromStored clamps it; unit, the unit of goalMeasure. given: goalWords(t, g) and paceWords(t, g) for a goal g that is handed in (null: no goal), with scaleOf and unit for it. lines: goalLine(g, scale, time ? "time" : another substrate). runOut: [targetDate, now, runOut(targetDate, now)]. inputWords: INPUT_WORDS. readTarget: readTarget(fmt, unit, value) for (km, 8), ("", 8), (km, null), (km, 0), fmt writing <n>. The words of a date (due …, by …) are the engine\'s own.',
    now,
    ...out,
  }
}

/* ---- goalForm.js ------------------------------------------------------------------- */

const FORM_SUBSTRATES = ['number', 'time', 'list', 'dataset', 'game', 'project']
const FORM_METHODS = ['toggle', 'counter', 'value', 'rating', 'timer', 'clock', 'note', 'composer', 'choice', 'form', 'scorecard']
const FORM_TYPES = ['none', 'streak', 'reach', 'range', 'limit']
const FORM_KEYS = ['targetHours', 'targetMinutes', 'frequency', 'timesPerPeriod', 'rate', 'aggregation', 'direction', 'targetValue', 'startValue', 'min', 'max', 'deadline', 'scope', 'period', 'sumPeriod', 'rollingWindowDays']
// What a person may type where a number goes.
const TYPED = ['20', '5.5', '', ' 12 ', '1,5', 'abc', '-3', '0', '1e3', '0x10', '.5', '100', '2', '7', '65', '0.004', '1e30', '-0.5', '12.7', '3']

function someContext(r, type = r.pick(FORM_TYPES)) {
  const substrate = r.pick(['number', 'number', 'number', 'time', 'list', 'dataset', 'dataset', 'game', 'project'])
  const method = r.chance(0.8) ? r.pick(METHODS[substrate]) : r.pick(FORM_METHODS)
  const ctx = { type, substrate, scale: r.pick([0, 0, 1, 1, 2, 3, 6]) }
  if (method !== undefined) ctx.inputMethod = method
  if (r.chance(0.5)) ctx.unit = r.pick(['km', 'kg', '', 'h'])
  if (ctx.inputMethod === 'rating' && substrate === 'number' && r.chance(0.8)) ctx.bounds = r.pick([{ min: 1, max: 5 }, { min: 0, max: 10 }, { min: 1.5, max: 4.5 }])
  if (substrate === 'dataset' && type !== 'streak' && type !== 'none' && r.chance(0.85)) {
    ctx.basis = r.pick(['count', 'field', 'field', 'rollup'])
    if (ctx.basis !== 'count' || r.chance(0.2)) ctx.bindKey = r.pick(['weight', 'reps', 'volume', ''])
    ctx.needsBinding = true
  }
  return ctx
}

async function formFixture(load, fail, scale = 1) {
  const { goalForm } = await modules(load, fail)
  const r = random(883)
  const local = (...a) => new Date(...a).toISOString()

  // What each substrate and input offers.
  const offers = []
  for (const substrate of FORM_SUBSTRATES) {
    for (const method of [undefined, ...FORM_METHODS]) {
      offers.push(json({ substrate, method, kinds: goalForm.goalKindsFor(substrate, method), aggs: goalForm.reachAggFor(substrate, method), agg: goalForm.defaultAgg(substrate, method), bounded: goalForm.defaultAgg(substrate, method, { min: 1, max: 5 }) }))
    }
  }
  // An input method this app does not know is no method.
  for (const substrate of FORM_SUBSTRATES) {
    if (JSON.stringify(goalForm.reachAggFor(substrate, 'x')) !== JSON.stringify(goalForm.reachAggFor(substrate, undefined)) || JSON.stringify(goalForm.goalKindsFor(substrate, 'x')) !== JSON.stringify(goalForm.goalKindsFor(substrate, undefined))) fail('goalForm.js reads an unknown input method and none differently')
  }

  // Bindings. A field or a rollup is an object with string keys (the Swift takes lenses).
  const fieldLists = [
    [{ key: 'lift', label: 'Lift', type: 'text' }, { key: 'reps', label: 'Reps', type: 'number', scale: 0 }, { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1, required: true }],
    [{ key: 'reps', type: 'number' }, { key: 'ok', label: 'OK', type: 'toggle' }, { key: 'mood', label: '', type: 'rating', scale: 2, unit: 5 }, { key: 'time', type: 'duration', scale: '1' }, { key: 'pick', type: 'choice' }, { key: 'none' }, { type: 'number' }, { key: 'odd', type: 'Number' }, { key: 'weight', type: 'number', scale: 7, unit: '' }],
    [],
  ]
  const rollupLists = [[{ key: 'volume', label: 'Volume', expr: 'reps * weight' }], [{ key: 'volume' }, { label: 'No key', expr: '1' }, { key: 'total', label: '', expr: 'reps' }], []]
  const bound = [null, undefined, {}, { basis: 'count' }, { basis: 'count', key: 'weight' }, { basis: 'field', key: 'weight' }, { basis: 'field', key: 'gone' }, { basis: 'field' }, { basis: 'field', key: 'mood' }, { basis: 'field', key: 'time' }, { basis: 'rollup', key: 'volume' }, { basis: 'rollup' }, { basis: 'value', key: 'weight' }, { basis: 'x', key: 'weight' }, { basis: '', key: 'weight' }, { type: 'reach', basis: 'field', key: 'reps', targetValue: 5 }]
  const bindings = []
  const spellBinding = (b) => (b ? [b.basis, b.key ?? null, clampScale(b.scale), b.unit ? String(b.unit) : ''] : null)
  for (const goal of bound) {
    fieldLists.forEach((fields, at) => {
      const b = goalForm.resolveBinding(goal, fields, rollupLists[at])
      bindings.push(json({ g: goal ?? null, fields: at, r: spellBinding(b), id: goalForm.bindingId(b) }))
    })
  }
  const options = []
  fieldLists.forEach((fields, at) => {
    for (const type of FORM_TYPES) {
      const opts = goalForm.bindingOptions(fields, rollupLists[at], type)
      options.push({ fields: at, type, r: opts.map((o) => [o.id, o.basis, o.key ?? null, o.label == null ? '' : String(o.label), clampScale(o.scale), o.unit ? String(o.unit) : '']) })
    }
  })
  const ids = [null, { basis: 'count' }, { basis: 'count', key: 'x' }, { basis: 'rollup', key: 'volume' }, { basis: 'field', key: 'weight' }, { basis: 'field' }, { basis: 'rollup' }].map((b) => [json(b), goalForm.bindingId(b)])

  // goalContext.
  const ratings = [null, { min: 1, max: 5 }, { min: 0, max: 10 }, { min: '2', max: '9' }, { min: 'x', max: 5 }, {}, { min: null, max: 5 }, { min: 1 }, { min: 1.5, max: 4.5 }, { min: true, max: [7] }]
  const binds = [null, { basis: 'count', key: null, scale: 0, unit: 'rows' }, { basis: 'field', key: 'weight', scale: 1, unit: 'kg' }, { basis: 'field', key: 'reps', scale: 0, unit: '' }, { basis: 'rollup', key: 'volume', scale: 0, unit: '' }, { basis: 'field', scale: 2, unit: 'lb' }]
  const contexts = []
  const addContext = (args) => {
    const c = goalForm.goalContext(args)
    contexts.push({ args, r: json({ scale: c.scale, unit: c.unit, bounds: c.bounds ? [num(c.bounds.min), num(c.bounds.max)] : null, basis: c.basis, bindKey: c.bindKey ?? undefined, needsBinding: !!c.needsBinding }), signature: goalForm.goalFormSignature(c) })
  }
  // Every rating as a number tracker's, and as another tracker's.
  for (const rating of ratings) {
    addContext(json({ type: 'reach', substrate: 'number', inputMethod: 'rating', scale: 0, unit: '', rating, binding: null }))
    addContext(json({ type: 'range', substrate: 'dataset', inputMethod: 'rating', scale: 0, unit: '', rating, binding: binds[2] }))
  }
  for (let i = 0; i < Math.round(80 * scale); i++) {
    const substrate = FORM_SUBSTRATES[i % FORM_SUBSTRATES.length]
    const args = json({ type: FORM_TYPES[i % FORM_TYPES.length], substrate, inputMethod: i % 7 === 6 ? undefined : r.chance(0.8) ? r.pick(METHODS[substrate]) : r.pick(FORM_METHODS), scale: r.pick([0, 1, 2, 3, 6]), unit: r.pick(['', 'km', 'kg']), rating: r.pick(ratings), binding: r.pick(binds) })
    addContext(args)
  }

  // A stored goal as the form. The bench's rows first (04 §5.14).
  const from = []
  const dl = local(2026, 9, 31)
  const deadlines = [undefined, undefined, dl, '2026-12-01T09:00:00+02:00', '2026-10-31', 'nonsense', '', null]
  function addFrom(goal, ctx) {
    const g = json(goal) ?? null
    const read = g && typeof g === 'object' && !Array.isArray(g) ? g : null
    if (read) {
      if (read.deadline != null && typeof read.deadline !== 'string') delete read.deadline
      checkStamp(fail, read.deadline)
    }
    const form = goalForm.goalFormFrom(read, ctx)
    if (JSON.stringify(Object.keys(form)) !== JSON.stringify(FORM_KEYS)) fail('goalFormFrom no longer answers the sixteen fields')
    from.push({ g: read, ctx: json(ctx), r: FORM_KEYS.map((k) => String(form[k])) })
    return form
  }
  const ctxN = { type: 'reach', substrate: 'number', inputMethod: 'value', scale: 1 }
  const ctxT = { type: 'reach', substrate: 'time', inputMethod: 'clock', scale: 0 }
  const ctxS = { type: 'streak', substrate: 'number', inputMethod: 'toggle', scale: 0 }
  const ctxL = { type: 'limit', substrate: 'number', inputMethod: 'counter', scale: 0 }
  const ctxR = { type: 'range', substrate: 'number', inputMethod: 'rating', scale: 0, bounds: { min: 1, max: 5 } }
  const ctxC = { type: 'reach', substrate: 'list', inputMethod: 'note', scale: 0 }
  const ctxD = { type: 'reach', substrate: 'dataset', inputMethod: 'form', scale: 1, basis: 'field', bindKey: 'weight' }
  const run = { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 200, cadence: { frequency: 'weekly' } }
  const reading = { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 1800, cadence: { frequency: 'daily' } }
  const coffee = { type: 'limit', targetValue: 2, direction: 'decrease', cadence: { frequency: 'daily' } }
  const trips = [
    [run, ctxN],
    [{ type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 200, period: 'week', scope: 'current' }, ctxN],
    [{ type: 'reach', aggregation: 'mean', direction: 'decrease', targetValue: 55, period: 'month', scope: 'overall' }, ctxN],
    [{ type: 'reach', aggregation: 'latest', direction: 'increase', targetValue: 30, deadline: dl, startValue: 10 }, ctxN],
    [reading, ctxT],
    [{ type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3, rate: 80 } }, ctxS],
    [coffee, ctxL],
    [{ type: 'range', min: 2, max: 4 }, ctxR],
    [{ type: 'reach', basis: 'count', targetValue: 12 }, ctxC],
  ]
  for (const ctx of [ctxN, ctxT, ctxS, ctxL, ctxR, { ...ctxR, type: 'reach' }, ctxC, ctxD]) addFrom(null, ctx)
  for (const [goal, ctx] of trips) addFrom(goal, ctx)
  addFrom(run, { ...ctxN, type: 'streak' })
  // Seconds that are not whole are cut, and a count is read as it is stored, whatever the scale.
  for (const secs of [119.5, 59.5, 3599.5, -5, 'x']) addFrom({ type: 'reach', targetValue: secs }, ctxT)
  const countD = { type: 'reach', substrate: 'dataset', inputMethod: 'form', scale: 1, unit: 'kg', basis: 'count', needsBinding: true }
  for (const ctx of [{ ...ctxC, scale: 2 }, countD, { ...ctxR, type: 'reach', scale: 1 }]) {
    addFrom({ type: 'reach', basis: 'count', targetValue: 12 }, ctx)
    addFrom({ type: 'reach', basis: 'count' }, ctx)
    addFrom({ type: 'reach', basis: 'field', key: 'weight', targetValue: 12 }, ctx)
  }
  for (let i = 0; i < Math.round(110 * scale); i++) {
    const ctx = someContext(r)
    const goal = i % 17 === 0 ? r.pick(NO_GOALS) : someGoal(r, r.chance(0.8) && ctx.type !== 'none' ? ctx.type : r.pick(FORM_TYPES), ctx.substrate)
    if (goal && typeof goal === 'object' && !Array.isArray(goal)) goal.deadline = r.pick(deadlines)
    addFrom(goal, ctx)
  }

  // The form as a goal. A number the form makes has to be one JSON holds, and hours an Int holds.
  const to = []
  function addTo(form, ctx) {
    const goal = goalForm.goalFromForm(form, ctx)
    JSON.stringify(goal, (k, x) => (typeof x === 'number' && !Number.isFinite(x) ? fail(`goalFromForm made ${x} of ${JSON.stringify(form)}: take the input out`) : x))
    const row = { f: json(form), ctx: json(ctx), r: json(goal), pace: goalForm.goalFormPace(form, ctx) }
    // The Swift answers Ints: a span past one is left out.
    const s = goalForm.goalTargetSpan(form, ctx)
    if (Math.abs(s.min) < 2 ** 62 && Math.abs(s.max) < 2 ** 62) row.span = [s.min, s.max]
    to.push(row)
  }
  const f0 = goalForm.goalFormFrom(null, ctxN)
  const ft = goalForm.goalFormFrom(reading, ctxT)
  for (const [form, ctx] of [
    [{ ...f0, targetValue: '20', aggregation: 'sum', sumPeriod: 'week' }, ctxN],
    [{ ...f0, targetValue: '20', aggregation: 'sum', sumPeriod: 'all' }, ctxN],
    [{ ...f0, targetValue: '5.5', aggregation: 'mean', period: 'rolling', rollingWindowDays: '0' }, ctxN],
    [{ ...f0, targetValue: '80', startValue: '95.5', direction: 'decrease' }, ctxN],
    [{ ...f0, targetValue: '80', startValue: '' }, ctxN],
    [{ ...f0, targetValue: '1', deadline: '2026-10-31' }, ctxN],
    [{ ...f0, targetValue: '1', deadline: '31/10/2026' }, ctxN],
    [{ ...ft, targetHours: '2', targetMinutes: '15' }, ctxT],
    [{ ...ft, targetHours: '1', targetMinutes: '6' }, { ...ctxT, type: 'limit' }],
    [goalForm.goalFormFrom(null, ctxS), ctxS],
    [{ frequency: 'weekly', timesPerPeriod: '3', rate: '150' }, ctxS],
    [{ frequency: 'daily', timesPerPeriod: '0', rate: '-5' }, ctxS],
    [{ ...goalForm.goalFormFrom(null, ctxL), targetValue: '2' }, ctxL],
    [{ min: '6.5', max: '9' }, { type: 'range', substrate: 'number', inputMethod: 'value', scale: 1 }],
    [{ targetValue: '12.7' }, ctxC],
    [{ targetValue: '100', aggregation: 'latest' }, ctxD],
    [{ targetValue: '20' }, ctxN],
    [{ targetValue: '' }, ctxC],
    [{ targetValue: '3' }, ctxR],
    [{ targetValue: '20', aggregation: 'sum', sumPeriod: 'week' }, { ...ctxN, unit: 'km' }],
    [{}, { type: 'none', substrate: 'number', inputMethod: 'value' }],
    [{}, { ...ctxD, type: 'none' }],
    [{}, { ...ctxD, type: 'streak' }],
    // Times and a rate that are not whole are cut.
    [{ timesPerPeriod: '2.9', rate: '33.3' }, ctxS],
    [{ timesPerPeriod: '2.5', rate: '99.9' }, ctxS],
    [{ targetValue: '5', aggregation: 'mean', period: 'rolling', rollingWindowDays: '2.9' }, ctxN],
    // A pace: a period the table does not have is a day; none for a count, for nothing and for less.
    [{ targetValue: '20', aggregation: 'sum', sumPeriod: 'fortnight' }, { ...ctxN, unit: 'km' }],
    [{ targetValue: '20', aggregation: 'sum', sumPeriod: 'week' }, ctxC],
    [{ targetValue: '20', aggregation: 'sum', sumPeriod: 'week' }, countD],
    [{ targetValue: '-20', aggregation: 'sum', sumPeriod: 'week' }, ctxN],
    [{ targetValue: '0', aggregation: 'sum', sumPeriod: 'week' }, ctxN],
  ]) addTo(form, ctx)
  for (const [goal, ctx] of trips) addTo(goalForm.goalFormFrom(goal, ctx), ctx)
  for (let i = 0; i < Math.round(130 * scale); i++) {
    const ctx = someContext(r, r.pick(['streak', 'reach', 'reach', 'reach', 'range', 'limit', 'none']))
    const form = {}
    const put = (k, list, p = 0.75) => {
      if (r.chance(p)) form[k] = r.pick(list)
    }
    put('targetHours', ['0', '1', '2', '', '1.9', 'x', ' 3 ', '-1', '100'])
    put('targetMinutes', ['0', '15', '6', '', '59', '90', 'x', '-30'])
    put('frequency', ['daily', 'weekly', 'monthly', 'yearly', ''])
    put('timesPerPeriod', ['1', '3', '0', '', '2.9', 'x', '-2', '1e3', ' 4 '])
    put('rate', ['', '80', '150', '-5', '0', '33.3', 'x', '100', '0.5'])
    put('aggregation', ['latest', 'sum', 'mean', 'sum', 'mean', '', 'max'])
    put('direction', ['increase', 'decrease', '', 'x'])
    put('targetValue', TYPED, 0.9)
    put('startValue', ['', '', ' ', '95.5', '0', 'x', '10', '-2.5'])
    put('min', TYPED)
    put('max', TYPED)
    put('deadline', ['', '2026-10-31', '31/10/2026', ' 2026-10-31 ', '2026-02-31', '2026-13-01', '2026-03-29', 'x'])
    put('scope', ['current', 'overall', ''])
    put('period', ['day', 'week', 'month', 'rolling', 'rolling', ''])
    put('sumPeriod', ['all', 'day', 'week', 'month', '', 'year', 'fortnight'])
    put('rollingWindowDays', ['7', '3', '0', '', '2.5', 'x', '-4', '30'])
    addTo(form, ctx)
  }

  // "That is 2h 15m."
  const duration = []
  for (const hours of [undefined, '', '0', '1', '2', '1.9', 'x', '-1', '100', ' 3 ']) {
    for (const minutes of [undefined, '', '0', '6', '15', '59', '90', 'x', '-30']) {
      if (hours === undefined && minutes !== undefined && minutes !== '6') continue
      duration.push(json({ hours, minutes, r: goalForm.goalFormDuration({ targetHours: hours, targetMinutes: minutes }) }))
    }
  }

  return {
    about:
      'goalForm.js, in Europe/London and en-US. perDay, kindWords and options: PER_DAY, GOAL_KIND_WORDS and GOAL_FORM_OPTIONS whole. offers: for a substrate and an input method (absent: none), kinds (goalKindsFor), aggs (reachAggFor), agg (defaultAgg) and bounded (defaultAgg with bounds). fieldLists and rollupLists: lists the binding rows name by place. bindings: resolveBinding(g, fieldLists[fields], rollupLists[fields]) as r = [basis, key, scale, unit] (null: none) and id, its bindingId. options: bindingOptions(fieldLists[fields], rollupLists[fields], type) as [id, basis, key, label, scale, unit]. ids: [binding, bindingId(binding)]. contexts: goalContext(args) as r, and signature, goalFormSignature of that context. from: goalFormFrom(g, ctx) as the sixteen fields in the form\'s order (targetHours, targetMinutes, frequency, timesPerPeriod, rate, aggregation, direction, targetValue, startValue, min, max, deadline, scope, period, sumPeriod, rollingWindowDays), each as String() writes it. to: r = goalFromForm(f, ctx), f holding the fields that are set; span, goalTargetSpan(f, ctx) as [min, max] (absent when it is past an Int); pace, goalFormPace(f, ctx). duration: goalFormDuration({ targetHours: hours, targetMinutes: minutes }). A scale is given as fromStored clamps it.',
    perDay: goalForm.PER_DAY,
    kindWords: goalForm.GOAL_KIND_WORDS,
    options: goalForm.GOAL_FORM_OPTIONS,
    offers,
    fieldLists: json(fieldLists),
    rollupLists: json(rollupLists),
    bindings,
    bindingOptions: options,
    ids,
    contexts,
    from,
    to,
    duration,
  }
}

/* ---- two whole accounts --------------------------------------------------------------- */

function accountAnswers(m, fail, trackers, entriesByTracker, now) {
  const { goals, goalText, pace, settings } = m
  const out = {}
  for (const t of trackers) {
    const entries = entriesByTracker[t.uri] || []
    const value = t.value || {}
    checkStatusCase(fail, t.substrate, value, entries.map((e) => e.value))
    checkWords(fail, value)
    for (const k of ['startDate']) checkStamp(fail, value[k])
    const goal = value.goal && typeof value.goal === 'object' ? value.goal : null
    const status = goals.deriveGoalStatus(t, entries, { now })
    const unit = settings.goalMeasure(t, [], goal).unit
    const scaleOf = clampScale(settings.goalScaleOf(value, goal))
    const p = pace.targetPaceForTracker(t, { current: status.current ?? 0, today: now })
    out[t.uri] = {
      status: spellStatus(status),
      unloaded: spellStatus(goals.deriveGoalStatus(t, null, { now })),
      clause: goalText.goalClause(t),
      spec: goalText.specLine(t, { now }),
      bare: goalText.specLine(t, { goal: false, now }),
      words: goalText.goalWords(t),
      pace: goalText.paceWords(t, goal),
      line: goalText.goalLine(goal, scaleOf, t.substrate),
      scaleOf,
      unit: unit ? String(unit) : '',
      targetPace: [p.hasPace, p.onPace, num(p.expectedToday), num(p.requiredRate), num(p.projectedFinishValue), num(p.deltaFromExpected)],
    }
  }
  return { now: now.getTime(), trackers: out }
}

async function accountsFixture(load, fail) {
  const m = await modules(load, fail)
  const models = await load('ios/Tools/models-fixture.mjs')
  const { buildFixture, PREVIEW_DID } = await load('scripts/preview/fixture.mjs')
  const preview = {}
  for (const variant of ['artboard', 'dashboards']) {
    const f = buildFixture(PREVIEW_DID, new Date('2026-10-18T20:20'), { variant })
    preview[variant] = accountAnswers(m, fail, f.snapshot.trackers, f.snapshot.entriesByTracker, new Date(f.now))
  }
  return {
    about:
      'goals.js, goalText.js and pace.js over two whole accounts, by tracker URI. models: the trackers and entries of models-fixture.json at its `now`. preview: the `artboard` and `dashboards` variants of preview-london-2026-10-18T2020.json at their `now`. For each tracker: status, deriveGoalStatus(tracker, entries, { now }) as [type, met, progress, current, target, min, max, unit, direction, label, indeterminate]; unloaded, the same with entries null; clause, goalClause; spec and bare, specLine with and without the goal; words, goalWords; pace, paceWords of its own goal; line, goalLine(goal, scaleOf, substrate); scaleOf, goalScaleOf; unit, the unit of goalMeasure; targetPace, targetPaceForTracker(tracker, { current: status.current ?? 0, today: now }) as [hasPace, onPace, expectedToday, requiredRate, projectedFinishValue, deltaFromExpected]. A number is itself when whole, else the 16 hex digits of its bits.',
    models: accountAnswers(m, fail, models.trackers, models.entriesByTracker, models.NOW),
    preview,
  }
}

/* ---- registration ------------------------------------------------------------------------- */

export const builders = { ZONES, statusFixture, paceFixture, wordsFixture, formFixture, accountsFixture }

export default function register({ fixture, load, fail, LONDON }) {
  ZONES.forEach((entry, index) => {
    fixture(`js-goals-status-${entry.name}`, () => statusFixture(load, fail, entry, 841 + index), { zone: entry.zone, depth: 2 })
    fixture(`js-goals-pace-${entry.name}`, () => paceFixture(load, fail, entry, 851 + index), { zone: entry.zone, depth: 2 })
  })
  fixture('js-goals-words', () => wordsFixture(load, fail), { zone: LONDON, depth: 2 })
  fixture('js-goals-words-gb', () => wordsFixture(load, fail, { dated: true, seed: 871 }), { zone: LONDON, locale: 'en_GB', depth: 2 })
  fixture('js-goals-form', () => formFixture(load, fail), { zone: LONDON, depth: 2 })
  fixture('js-goals-accounts', () => accountsFixture(load, fail), { zone: LONDON, depth: 3 })
}
