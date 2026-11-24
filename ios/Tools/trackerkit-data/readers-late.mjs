// F-readers-late (05 §4.2 step 3, §5.6, §5.11, §5.17; unit 2i2): what the
// web's own trackerSettings.js, exportData.js and homeLetGo.js answer, so
// their Swift ports are checked against the JS row by row.
//
//   js-readers-late-settings.json  trackerSettings.js: the words (plural,
//                           lockNote, the field and rollup lines, goalEquals,
//                           goalPeriod, goalScaleOf) over generated inputs,
//                           and check-tracker-form's goal periods at a pinned
//                           clock
//   js-readers-late-trackers.json  trackerSettings.js: every reader of a
//                           tracker (settingsSummary, firstEntryDay,
//                           visibilityWords, goalMeasure, goalPeriods,
//                           categoryRows, configLine) over generated
//                           trackers, entries, goals and moments
//   js-readers-late-export.json  exportData.js: trackerCsv over 05 §5.11's,
//                           check-you's and check-timeprojgame's cases and
//                           generated ones; the files exportTrackerCsv,
//                           exportTrackerJson and exportAllJson hand
//                           downloadFile (name, MIME type and text); and
//                           exportDocument written as exportAllJson writes it
//   js-readers-late-letgo.json  homeLetGo.js: letGoKey, withLetGo and
//                           laterWithLetGo over generated occurrence records,
//                           keys and moments, and check-home's sidebar case
//                           (soonestCheckin over withLetGo, D1b)
//
// Every generated case is drawn from a seeded generator (mulberry32), so a
// second run writes the same bytes, and the clock is pinned (atClock) where
// the JS reads it: goalPeriods buckets on the real clock, configLine and a
// project CSV judge a linked step's goal at it, and the downloads stamp
// `exportedAt` with it. A case the JS throws on (a record no writer makes) is
// not drawn; the run stops if one is.
//
// How values are spelled: a number is itself when it is whole, else the 16
// hex digits of its bits (`num`); a key the JS left `undefined` is left out;
// a moment is an ISO instant. A record a document holds is drawn in the shape
// and key order the JS store holds (`{ substrate, uri, cid, rkey, space,
// value }`, `cid` null for none), a value's keys in OrderedJSON's order, so
// the JS's text and the port's can be compared byte for byte.
//
// The Swift suites that read these are TrackerSettingsTests, ExportDataTests
// and HomeLetGoTests (JSReadersLateFixture.swift).

const NS = 'to.atpota.tracker'
const DID = 'did:plc:test'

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

// A value from the list, or (one time in five) a key left out or a null.
const ABSENT = Symbol('absent')
const maybe = (r, list, p = 0.2) => (r.chance(p) ? r.pick([ABSENT, ABSENT, null]) : r.pick(list))
// An object from [key, value] pairs, the absent ones left out.
const obj = (pairs) => Object.fromEntries(pairs.filter(([, v]) => v !== ABSENT))

const ONCE = { times: 1, seed: 0 }

const view = new DataView(new ArrayBuffer(8))
const bitsOf = (x) => {
  view.setFloat64(0, x)
  return view.getBigUint64(0).toString(16).padStart(16, '0')
}
// A number as the fixtures spell it; null for null and undefined.
const num = (x) => (x == null ? null : Number.isInteger(x) && Math.abs(x) <= 2 ** 53 && !Object.is(x, -0) ? x : bitsOf(x))

// Stops when a module exports a name this file does not read, so a new
// function cannot go unported unnoticed.
function readsAll(fail, file, module, read) {
  for (const name of Object.keys(module)) if (!read.includes(name)) fail(`${file} exports ${name}, which readers-late.mjs does not read: add its rows, and its port`)
  for (const name of read) if (!(name in module)) fail(`${file} no longer exports ${name}`)
}

// Runs the JS on one case: a throw stops the run, naming the case.
function run(fail, what, fn) {
  try {
    return fn()
  } catch (err) {
    return fail(`${what} threw (${err?.message || err}): the generator drew a case no writer makes`)
  }
}

// Keys in the order OrderedJSON writes a value's: array indexes by number,
// then the rest by UTF-16 code unit. A JS object lists its index keys first
// whatever the order they were set in, so setting the rest in code-unit order
// gives that order, all the way down.
function sorted(v) {
  if (Array.isArray(v)) return v.map(sorted)
  if (v && typeof v === 'object') {
    const out = {}
    for (const k of Object.keys(v).sort()) out[k] = sorted(v[k])
    return out
  }
  return v
}

const pad = (n) => String(n).padStart(2, '0')
const keyOf = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`
// The local day `n` days from the local moment `iso`.
function dayFrom(iso, n) {
  const d = new Date(iso)
  d.setDate(d.getDate() + n)
  return keyOf(d)
}
// A UTC instant on the local day `n` days from `iso`, at `h:m` local.
function instantFrom(iso, n, h, m = 0) {
  const d = new Date(iso)
  d.setDate(d.getDate() + n)
  d.setHours(h, m, 0, 0)
  return d.toISOString()
}

// Moments in London across the autumn: the clocks going back (25 October),
// month and year ends, the small hours.
const MOMENTS = [
  '2026-10-18T20:20', '2026-10-19T07:30', '2026-10-25T00:30', '2026-10-25T01:30', '2026-10-25T03:00', '2026-10-26T09:00',
  '2026-10-31T23:59', '2026-11-01T00:00', '2026-11-30T12:00', '2026-12-31T23:30', '2027-01-01T00:10', '2026-09-19T14:32',
  '2026-03-29T01:30', '2026-03-29T03:15', '2026-02-28T22:00', '2026-06-02T08:00',
]

const SUBSTRATES = ['number', 'time', 'list', 'dataset', 'game', 'project']
const METHODS = {
  number: ['toggle', 'counter', 'value', 'rating'],
  time: ['clock'],
  list: ['note', 'composer', 'choice'],
  dataset: ['form'],
  game: ['scorecard'],
  project: [],
}

/* ---- goals ---------------------------------------------------------------------- */

const GOAL_TYPES = ['streak', 'reach', 'range', 'limit']

function goalOf(r, fieldKeys = [], rollupKeys = []) {
  if (r.chance(0.12)) return r.pick([null, {}, { type: null }, { type: '' }, { targetValue: 5 }])
  const type = r.pick([...GOAL_TYPES, 'reach', 'reach', 'streak'])
  const keys = [...fieldKeys, ...rollupKeys, 'gone']
  return obj([
    ['type', type],
    ['aggregation', maybe(r, ['sum', 'mean', 'latest', 'sum'], 0.35)],
    ['direction', maybe(r, ['increase', 'decrease', 'increase'], 0.5)],
    ['targetValue', maybe(r, [5, 8, 20, 200, 1500, 0, 71, 3600, '30', 2.5], 0.15)],
    ['min', type === 'range' ? maybe(r, [2, 60, 0, 700, '1'], 0.2) : ABSENT],
    ['max', type === 'range' ? maybe(r, [4, 90, 8, 900], 0.2) : ABSENT],
    ['period', maybe(r, ['day', 'week', 'month', 'year', 'rolling', 'week', 'fortnight'], 0.45)],
    ['scope', maybe(r, ['current', 'overall'], 0.5)],
    ['basis', maybe(r, ['value', 'count', 'field', 'rollup', 'field'], 0.4)],
    ['key', maybe(r, keys, 0.3)],
    ['cadence', maybe(r, [
      { frequency: 'daily' }, { frequency: 'weekly', timesPerPeriod: 3 }, { frequency: 'monthly' }, { frequency: 'yearly' },
      { frequency: 'weekly', timesPerPeriod: 0 }, { frequency: 'x' }, { timesPerPeriod: 2 }, {}, { frequency: 'daily', rate: 80 },
    ], 0.4)],
    ['deadline', maybe(r, ['2026-12-31T00:00:00.000Z'], 0.9)],
  ])
}

/* ---- trackers and entries --------------------------------------------------------- */

const FIELD_TYPES = ['number', 'text', 'choice', 'rating', 'duration', 'toggle']

function fieldOf(r, k) {
  const type = maybe(r, [...FIELD_TYPES, 'number', 'hologram'], 0.1)
  return obj([
    ['key', maybe(r, [`f${k}`, `f${k}`, 'reps', 'weight', 'w', '', 'x y'], 0.08)],
    ['label', maybe(r, ['Reps', 'Weight', '', 'Sets', 'Distance (km)', 'Café', 'Speed (km/h)', 'Sets*Reps'], 0.35)],
    ['type', type],
    ['unit', maybe(r, ['kg', 'km', '', 'reps'], 0.5)],
    ['scale', maybe(r, [0, 1, 2, 3, 6, 7, '2', -1, true], 0.4)],
    ['step', maybe(r, [5, 0.5, 1], 0.7)],
    ['min', type === 'rating' ? maybe(r, [1, 0, 2, '3'], 0.4) : ABSENT],
    ['max', type === 'rating' ? maybe(r, [5, 10, 7], 0.4) : ABSENT],
    ['vocabulary', type === 'choice' ? maybe(r, [['a', 'b'], [], ['Gym', 'Home', 'Park'], ['x', null, 3]], 0.2) : ABSENT],
    ['required', maybe(r, [true, false, 1, ''], 0.6)],
  ])
}

const ROLLUP_EXPRS = ['reps * weight', 'f0 * f1', 'f0 + f1 / 2', '(f0 - f1) * 100', 'reps*weight/sets', 'f0', 'nope + 1', '', 'f0 *', '  w / 2  ', 'Reps * W_2']

function trackerOf(r, i, now) {
  const substrate = r.chance(0.04) ? 'hologram' : r.pick(SUBSTRATES)
  const rkey = `t${i}`
  const fields = substrate === 'dataset' ? Array.from({ length: r.int(0, 4) }, (_, k) => fieldOf(r, k)) : null
  const fieldKeys = (fields || []).map((f) => f.key).filter((k) => typeof k === 'string')
  const rollups = substrate === 'dataset' && r.chance(0.6)
    ? Array.from({ length: r.int(1, 2) }, (_, k) => obj([['key', `r${k}`], ['label', maybe(r, ['Volume', ''], 0.4)], ['expr', r.pick(ROLLUP_EXPRS)], ['unit', maybe(r, ['kg', ''], 0.6)]]))
    : null
  const categories = substrate === 'time' ? maybe(r, [['Fiction', 'Non-fiction', 'Poetry'], [], ['Deep'], ['A', 'B', 'Removed']], 0.2) : maybe(r, [['x']], 0.92)
  const milestones = substrate === 'project'
    ? Array.from({ length: r.int(0, 4) }, (_, k) => obj([
      ['id', `m${k}`],
      ['title', maybe(r, ['Demo', 'Paint', '', 'Tiles, grout', 'Say "hi"'], 0.15)],
      ['done', maybe(r, [true, false], 0.3)],
      ['order', maybe(r, [0, 1, 2, 3, '1', null], 0.3)],
      ['trackerUri', r.chance(0.35) ? r.pick([`at://${DID}/${NS}.number/c0`, `at://${DID}/${NS}.number/gone`]) : ABSENT],
    ]))
    : null
  const value = obj([
    ['name', maybe(r, ['Run', 'Water', '', 'Reading', 'Café', 'A, B'], 0.1)],
    ['inputMethod', maybe(r, [...(METHODS[substrate] || []), 'value'], 0.3)],
    ['unit', maybe(r, ['km', 'glasses', '', 'kg'], substrate === 'number' ? 0.4 : 0.85)],
    // A number tracker's figures are written with `10 ** scale` of the stored
    // scale as it is and the clamped one's decimals; the port reads the
    // clamped one throughout (05 §2.0.1's open question 2), so a scale no
    // writer stores (`'2'`, 7) is drawn only where no figure is written.
    ['scale', maybe(r, ['number', 'project', 'hologram'].includes(substrate) ? [0, 1, 2, 0, 3, 6] : [0, 1, 2, 0, 3, 7, '2'], 0.4)],
    ['visibility', maybe(r, ['public', 'unlisted', 'public', 'private'], 0.2)],
    ['createdAt', maybe(r, [instantFrom(now, -r.int(0, 90), 9), instantFrom(now, -1, 23), instantFrom(now, 0, 0, 5), 'nope', '2026-02-28T09:00:00'], 0.25)],
    ['categories', categories],
    ['fields', fields ?? ABSENT],
    ['rollups', rollups ?? ABSENT],
    ['milestones', milestones ?? ABSENT],
    ['goal', r.chance(0.85) ? goalOf(r, fieldKeys, (rollups || []).map((x) => x.key)) : ABSENT],
  ])
  const space = r.chance(0.08) ? `at://${DID}/space/${NS}.personal/self` : ABSENT
  return obj([['substrate', substrate], ['uri', `at://${DID}/${NS}.${substrate}/${rkey}`], ['rkey', rkey], ['space', space], ['value', value]])
}

// The port reads a dataset goal's `key` and its fields' and rollups' keys as
// strings (00 C-52, as GoalEngine reads them): a goal whose key is none or
// `null` binds nothing there, where the JS's `===` binds the first field or
// rollup whose key is the same none. No writer makes a keyless field, so
// that pair is not drawn: such a goal's key becomes one nothing has (the
// Swift suite pins the port's reading by hand). No draw is used, so the
// rest of the run is unchanged.
function bindsByNone(tracker, goal) {
  if (!goal || typeof goal !== 'object' || typeof goal.key === 'string') return false
  const list = goal.basis === 'field' ? tracker.value.fields : goal.basis === 'rollup' ? tracker.value.rollups : null
  return Array.isArray(list) && list.some((x) => x != null && x.key === goal.key)
}

function entryDate(r, now) {
  if (r.chance(0.04)) return r.pick(['', '2026-02-30', 'garbage', ABSENT, '2026-13-01'])
  return dayFrom(now, -r.int(0, 45))
}

function entriesOf(r, tracker, now) {
  const n = r.chance(0.12) ? 0 : r.int(1, 10)
  const v = tracker.value
  const fields = (v.fields || []).filter((f) => f && typeof f === 'object')
  const cats = Array.isArray(v.categories) ? v.categories : []
  const out = []
  for (let k = 0; k < n; k++) {
    const date = entryDate(r, now)
    const e = obj([
      ['date', date],
      // A stamp on a day the month has: V8 rolls `2026-02-30T…` into March,
      // where JSDate.parse reads no day (01 §3.6).
      ['createdAt', maybe(r, [typeof date === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(date) && !Number.isNaN(Date.parse(date)) && new Date(`${date}T12:00:00`).getDate() === Number(date.slice(8)) ? `${date}T19:15:00.000Z` : '2026-10-17T19:15:00.000Z', instantFrom(now, -r.int(0, 3), 7, 40)], 0.15)],
      ['note', maybe(r, ['ok', '', 'a,b', 'He said "hi"', 'line\nbreak', 'cr\rreturn'], 0.5)],
    ])
    switch (tracker.substrate) {
      case 'time':
        e.value = maybe(r, [1500, 3960, 600, 0, 45, 2700.5], 0.1)
        if (e.value === ABSENT) delete e.value
        e.choice = r.pick([...cats, '', 'Removed', ...cats])
        if (r.chance(0.2)) delete e.choice
        if (r.chance(0.7)) e.startedAt = instantFrom(now, -r.int(0, 10), 18)
        if (r.chance(0.6)) e.endedAt = instantFrom(now, -r.int(0, 10), 19)
        break
      case 'list':
        e.value = 1
        if (r.chance(0.6)) e.title = r.pick(['Beds, south', 'Morning', ''])
        if (r.chance(0.5)) e.choice = r.pick(['Pasta', 'Soup', ''])
        break
      case 'game':
        e.rounds = Array.from({ length: r.int(0, 3) }, (_, j) => ({ index: j, fields: [{ key: 'score', value: r.int(0, 30) }] }))
        if (r.chance(0.5)) e.opponent = 'Sam'
        if (r.chance(0.5)) e.result = r.pick(['win', 'loss', 'draw'])
        break
      case 'dataset': {
        const cells = []
        for (const f of fields) {
          if (r.chance(0.2)) continue
          if (f.type === 'text') cells.push({ key: f.key, text: r.pick(['Squat', 'Bench, flat', ''] ) })
          else if (f.type === 'choice') cells.push({ key: f.key, choice: r.pick(['Gym', 'a']) })
          else cells.push({ key: f.key, value: r.pick([825, 10, 0, 3, 1500, null]) })
        }
        if (r.chance(0.1)) cells.push({ key: 'stray', value: 4 })
        e.fields = cells
        break
      }
      default:
        e.value = maybe(r, [1, 0, 8, 5, 71, 7150, 200, 3, 12, 2.5], 0.12)
        if (e.value === ABSENT) delete e.value
        if (r.chance(0.1)) e.auto = true
        if (r.chance(0.05)) e.backfill = true
    }
    out.push({ rkey: `e${k}`, value: e })
  }
  return out
}

/* ---- trackerSettings.js ----------------------------------------------------------- */

const SAMPLES = [0, 1, 2.5, 0.125, 3599.5, 1234.5678, 86400, -3.25, 1e7]

const SETTINGS_EXPORTS = ['plural', 'firstEntryDay', 'visibilityWords', 'settingsSummary', 'lockNote', 'goalScaleOf', 'goalMeasure', 'goalPeriod', 'goalPeriods', 'fieldTypeWord', 'fieldDetail', 'rollupDetail', 'categoryRows', 'goalEquals', 'configLine']

function settingsFixture(load, fail, atClock, { times, seed } = ONCE) {
  return (async () => {
    const S = await load('src/utils/trackerSettings.js')
    readsAll(fail, 'trackerSettings.js', S, SETTINGS_EXPORTS)
    const { substrateOf } = await load('src/constants/kinds.js')
    const r = random(9301 + seed)

    // The words.
    const plurals = [0, 1, 2, 71, 1200, 1234567, -1, 10000000].flatMap((n) => [[n, 'entry', 'entries'], [n, 'category', 'categories']])
      .map(([n, one, many]) => ({ n, one, many, result: S.plural(n, one, many) }))
    const locks = [0, 1, 2, 71, 1200].map((n) => ({ n, result: S.lockNote(n) }))
    const fieldList = [null, {}, ...FIELD_TYPES.map((type) => ({ type })), { type: 'hologram' }, { type: 5 },
      { type: 'number', unit: 'kg', scale: 1, step: 5, required: true }, { type: 'choice', vocabulary: ['a', 'b'] }, { type: 'rating', min: 1, max: 10 },
      { type: 'rating', min: null, max: '7' }, { key: 'reps' }, { type: 'duration', scale: 3 }, { type: 'number', scale: 7 }, { type: 'number', scale: '2' },
      { type: 'number', scale: -1 }, { type: 'number', scale: true }, { type: 'choice' }, { type: 'choice', vocabulary: [null, 'x', 3, ['y', 'z']] }]
    for (let i = 0; i < 60 * times; i++) fieldList.push(fieldOf(r, i))
    const fields = fieldList.map((f) => ({ f, type: S.fieldTypeWord(f), detail: S.fieldDetail(f) }))
    const rollupList = [
      [{ key: 'v', expr: 'reps * weight' }, [{ key: 'reps', label: 'Reps' }, { key: 'weight', label: 'Weight' }]],
      [{ key: 'v', expr: 'sets*reps / 100 + bonus' }, [{ key: 'sets', label: 'Sets' }, { key: 'reps' }, { key: 'bonus', label: '' }]],
      [{ expr: '' }, []], [null, []], [{ expr: '  a_b - B  ' }, [{ key: 'a_b', label: 'Ab' }, { key: 'B', label: 'Bee' }, { key: 'b', label: 'lower' }]],
      [{ expr: 'kg*2' }, [{ key: 'kg', label: 'Weight, kg' }, { key: 'kg', label: 'Later' }]], [{ expr: 'é*x' }, [{ key: 'x', label: 'Ex' }]],
      [{ expr: 'w/2' }, [{ key: 'w', label: 0 }]], [{ expr: '100 * 3' }, [{ key: '100', label: 'Hundred' }]],
      // A name's own `*` and `/` are turned into signs too (the whole text is).
      [{ expr: 'speed * time' }, [{ key: 'speed', label: 'Speed (km/h)' }, { key: 'time', label: 'Time' }]],
      [{ expr: 'a / b' }, [{ key: 'a', label: 'Sets*Reps' }, { key: 'b', label: 'Pace (min/km)' }]],
      [{ expr: ' a ' }, [{ key: 'a', label: ' /x/ ' }]],
    ]
    for (let i = 0; i < 40 * times; i++) {
      const fs = Array.from({ length: r.int(0, 4) }, (_, k) => fieldOf(r, k))
      rollupList.push([obj([['key', 'r'], ['expr', r.pick(ROLLUP_EXPRS)]]), fs])
    }
    const rollups = rollupList.map(([rollup, fs]) => ({ rollup, fields: fs, result: S.rollupDetail(rollup, fs) }))

    // goalEquals: the bench's variants against each other, and generated pairs.
    const variants = [
      null, {}, { type: 'reach', targetValue: 200, aggregation: 'sum', period: 'week', scope: 'current' },
      { type: 'reach', targetValue: 200, aggregation: 'sum', period: 'week', scope: 'current', direction: 'increase', basis: 'value', cadence: { frequency: 'weekly' } },
      { scope: 'current', period: 'week', aggregation: 'sum', targetValue: 200, type: 'reach' },
      { type: 'reach', targetValue: 201, aggregation: 'sum', period: 'week', scope: 'current' },
      { type: 'streak', cadence: { frequency: 'daily' } }, { type: 'streak', cadence: { frequency: 'weekly' } },
      { type: 'limit', targetValue: 2, direction: 'decrease', cadence: { frequency: 'daily' } }, { type: 'reach', targetValue: 5, scope: 'overall' },
      { type: 'reach', targetValue: 5 }, { type: 'reach', targetValue: 5, deadline: null }, { type: 'range', min: 2, max: 4, cadence: { frequency: 'daily' } },
      { type: 'range', min: 2, max: 4 }, { type: 'reach', targetValue: 5, scope: '', period: '' }, { type: 'reach', targetValue: 5, cadence: null },
      { type: 'streak', cadence: { frequency: 'daily', b: 1, a: 2 } }, { type: 'streak', cadence: { a: 2, frequency: 'daily', b: 1 } },
      { type: 'reach', key: 'é' }, { type: 'reach', key: 'é' }, { type: 'reach', targetValue: '5' }, { type: 'reach', tags: [1, 'a', null, [2]] },
    ]
    // Every pair of the variants, as [i, j, goalEquals(variants[i], variants[j])].
    const pairs = []
    for (const [i, a] of variants.entries()) for (const [j, b] of variants.entries()) pairs.push([i, j, S.goalEquals(a, b)])
    const goals = []
    for (let i = 0; i < 120 * times; i++) {
      const a = goalOf(r, ['w'], ['v'])
      const b = r.chance(0.4) ? { ...a } : goalOf(r, ['w'], ['v'])
      if (b && r.chance(0.3)) b.direction = 'increase'
      goals.push({ a, b, result: S.goalEquals(a, b) })
    }
    const periodsOf = [null, ...variants.slice(1)]
    for (let i = 0; i < 60 * times; i++) periodsOf.push(goalOf(r))
    const goalPeriodRows = periodsOf.map((goal) => ({ goal, result: S.goalPeriod(goal) }))
    const scaleRows = []
    for (let i = 0; i < 80 * times; i++) {
      const v = obj([['scale', maybe(r, [0, 1, 2, 3, 7, '2', -1], 0.3)], ['fields', maybe(r, [[{ key: 'w', scale: 1 }, { key: 'r' }], [{ key: 'w', scale: 3 }, { key: 'w', scale: 1 }], [], [{ key: 'w', scale: '2' }]], 0.3)]])
      const goal = r.chance(0.1) ? null : obj([['basis', maybe(r, ['field', 'count', 'rollup', 'value'], 0.3)], ['key', maybe(r, ['w', 'r', 'gone', ''], 0.3)]])
      scaleRows.push({ v, goal, result: S.goalScaleOf(v, goal) })
    }

    // The readers of a whole tracker.
    const trackers = []
    for (let i = 0; i < 110 * times; i++) {
      const now = r.pick(MOMENTS)
      const tracker = trackerOf(r, i, now)
      const entries = entriesOf(r, tracker, now)
      const goal = r.chance(0.8) ? tracker.value.goal ?? null : goalOf(r)
      if (bindsByNone(tracker, goal)) goal.key = 'gone'
      const n = r.pick([4, 4, 4, 1, 2, 6])
      const substrate = r.chance(0.1) ? r.pick(SUBSTRATES) : substrateOf(tracker)
      const method = r.chance(0.2) ? r.pick([null, 'choice', 'clock', 'value', 'scorecard']) : tracker.value.inputMethod ?? null
      // A project's linked steps point at c0 (a tracker of the case's own) or at one that is gone.
      const linked = { substrate: 'number', uri: `at://${DID}/${NS}.number/c0`, rkey: 'c0', value: { name: 'Water', scale: 0, goal: { type: 'reach', aggregation: 'latest', targetValue: 8, cadence: { frequency: 'daily' } } } }
      const linkedEntries = r.chance(0.5) ? [{ rkey: 'l0', value: { date: dayFrom(now, 0), value: r.pick([9, 3]) } }] : []
      const ctx = tracker.substrate === 'project' && r.chance(0.6) ? { trackers: [linked], entriesByTracker: r.chance(0.8) ? { [linked.uri]: linkedEntries } : {} } : null
      const name = `generated ${i}`
      const measure = run(fail, `goalMeasure(${name})`, () => S.goalMeasure(tracker, entries, goal))
      const periods = await atClock(now, () => run(fail, `goalPeriods(${name})`, () => S.goalPeriods(tracker, entries, goal, n, { now: new Date(now) })))
      const config = await atClock(now, () => run(fail, `configLine(${name})`, () => S.configLine(tracker, entries, substrate, method, ctx ?? undefined)))
      const cats = run(fail, `categoryRows(${name})`, () => S.categoryRows(tracker, entries, new Date(now)))
      trackers.push({
        name,
        tracker,
        entries,
        goal,
        now: new Date(now).toISOString(),
        n,
        substrate,
        method,
        ...(ctx ? { ctx } : {}),
        summary: S.settingsSummary(tracker, entries),
        first: S.firstEntryDay(entries),
        visibility: S.visibilityWords(tracker),
        scaleOf: S.goalScaleOf(tracker.value, goal),
        measure: {
          points: ['time', 'list', 'game', 'dataset'].includes(substrateOf(tracker)) ? measure.points.map((p) => [p.value.date, num(p.value.value)]) : null,
          count: measure.points.length,
          scale: measure.scale,
          unit: measure.unit,
          texts: SAMPLES.map((x) => measure.fmt(x)),
        },
        periods: {
          bars: periods.bars.map((b) => [b.key, b.label, num(b.value), b.met]),
          target: num(periods.target),
          unit: periods.unit,
          texts: SAMPLES.map((x) => periods.fmt(x)),
          met: periods.met,
          of: periods.of,
          period: periods.period,
          periodWord: periods.periodWord,
          current: periods.current,
        },
        categories: {
          rows: cats.rows.map((c) => [c.label, c.sessions, num(c.seconds), num(c.pct)]),
          weekTotal: num(cats.weekTotal),
          uncategorised: cats.uncategorised,
          uncategorisedSeconds: num(cats.uncategorisedSeconds),
        },
        config,
      })
    }

    // check-tracker-form's goal periods, with entries `k` days back from a
    // pinned today and the clock pinned there (the bench builds them off the
    // real clock, as goalPeriods buckets on it).
    const formNow = '2026-10-18T15:00'
    const daysAgo = (k) => dayFrom(formNow, -k)
    const numEntry = (k, value) => ({ uri: `at://me/${NS}.entry/e${k}`, rkey: `e${k}`, value: { date: daysAgo(k), value, trackerKind: 'number' } })
    const water = (goal, createdAt) => ({ uri: `at://me/${NS}.number/water`, substrate: 'number', rkey: 'water', value: { name: 'Water', inputMethod: 'counter', unit: 'glasses', scale: 0, createdAt, goal } })
    const ago = (days) => new Date(new Date(formNow).getTime() - days * 864e5).toISOString()
    const latest = { type: 'reach', aggregation: 'latest', direction: 'increase', targetValue: 8, cadence: { frequency: 'daily' } }
    const limit = { type: 'limit', targetValue: 2, direction: 'decrease', cadence: { frequency: 'daily' } }
    const week = [8, 8, 6, 8, 7, 8].map((v, i) => numEntry(i + 1, v)).concat([numEntry(0, 5)])
    const formCases = [
      ['short today', water(latest, ago(60)), week, latest],
      ['met today', water(latest, ago(60)), week.slice(0, -1).concat([numEntry(0, 9)]), latest],
      ['a limit under so far', water(limit, ago(60)), [numEntry(0, 1), numEntry(1, 3)], limit],
      ['a young tracker', water(latest, ago(1)), [numEntry(1, 8), numEntry(0, 3)], latest],
      ['imported history', water(latest, ago(0)), [numEntry(3, 8), numEntry(2, 8)], latest],
    ]
    const form = []
    for (const [name, tracker, entries, goal] of formCases) {
      const p = await atClock(formNow, () => S.goalPeriods(tracker, entries, goal, 4))
      form.push({ name, tracker, entries, goal, now: new Date(formNow).toISOString(), bars: p.bars.map((b) => [b.key, b.label, num(b.value), b.met]), met: p.met, of: p.of, period: p.period, current: p.current })
    }

    return {
      about:
        'trackerSettings.js in Europe/London, en-US. plurals: { n, one, many, result }; locks: lockNote(n); fields: { f, type: fieldTypeWord(f), detail: fieldDetail(f) }; rollups: { rollup, fields, result: rollupDetail(rollup, fields) }; variants and pairs: [i, j, goalEquals(variants[i], variants[j])]; goals: { a, b, result: goalEquals(a, b) }; periods: { goal, result: goalPeriod(goal) }; scales: { v, goal, result: goalScaleOf(v, goal) }. trackers: a tracker ({ substrate, uri, rkey, space?, value }), its entries ({ rkey, value }), a goal, now, n, the substrate and method configLine is handed (the draft\'s), ctx (a project\'s { trackers, entriesByTracker }) and the answers: settingsSummary, firstEntryDay, visibilityWords, goalScaleOf(value, goal), goalMeasure(tracker, entries, goal) as { points ([date, value], null for a number tracker, whose points are its entries), count, scale, unit, texts: fmt of each of `samples` }, goalPeriods(tracker, entries, goal, n, { now }) with the clock pinned at now as { bars [key, label, value, met], target, unit, texts, met, of, period, periodWord, current }, categoryRows(tracker, entries, now) as { rows [label, sessions, seconds, pct], weekTotal, uncategorised, uncategorisedSeconds } and configLine(tracker, entries, substrate, method, ctx) with the clock pinned at now. form: check-tracker-form\'s goal periods at a pinned today. A number is itself when whole, else the 16 hex digits of its bits.',
      zone: 'Europe/London',
      samples: SAMPLES.map(num),
      plurals,
      locks,
      fields,
      rollups,
      variants,
      pairs,
      goals,
      periods: goalPeriodRows,
      scales: scaleRows,
      trackers,
      form,
    }
  })()
}

// The settings fixture in two files, each under the size rule: the words and
// goals, and the readers of whole trackers.
async function settingsParts(load, fail, atClock, more) {
  const all = await settingsFixture(load, fail, atClock, more)
  const { trackers, samples, ...words } = all
  return {
    words: { ...words, samples },
    trackers: {
      about: 'trackerSettings.js over generated trackers: see js-readers-late-settings.json\'s about (its `trackers`).',
      zone: all.zone,
      samples,
      trackers,
    },
  }
}

/* ---- exportData.js ------------------------------------------------------------------- */

// downloadFile's DOM, stood in: each call's file name, MIME type and text.
// Every exporter of a zone runs in one process, so `restore` puts the globals
// back as they were (another exporter fakes its own document).
function captureDownloads() {
  const files = []
  let pending = null
  const was = { Blob: globalThis.Blob, document: globalThis.document, create: URL.createObjectURL, revoke: URL.revokeObjectURL }
  const hadDocument = 'document' in globalThis
  globalThis.Blob = class {
    constructor(parts, opts) {
      pending = { mime: opts?.type, content: parts.join('') }
    }
  }
  URL.createObjectURL = () => 'blob:stand-in'
  URL.revokeObjectURL = () => {}
  globalThis.document = {
    body: { appendChild() {} },
    createElement() {
      return {
        click() {
          files.push({ name: this.download, ...pending })
        },
        remove() {},
      }
    },
  }
  const restore = () => {
    globalThis.Blob = was.Blob
    URL.createObjectURL = was.create
    URL.revokeObjectURL = was.revoke
    if (hadDocument) globalThis.document = was.document
    else delete globalThis.document
  }
  return { files, restore }
}

// A record in the JS store's shape and key order (trackerService.js's loads,
// spaceService.js's, the store's optimistic records): `cid` always, `null`
// until a load gives one, and no `collection` (the snapshot reader takes it
// from the slice, the substrate or the URI).
function storeRecord(uri, rkey, value, { substrate, cid, space } = {}) {
  return obj([
    ['substrate', substrate ?? ABSENT],
    ['uri', uri],
    ['cid', cid ?? null],
    ['rkey', rkey],
    ['space', space ?? ABSENT],
    ['value', sorted(value)],
  ])
}

function csvCase(r, i) {
  const now = r.pick(MOMENTS)
  const substrate = r.chance(0.04) ? 'hologram' : r.pick(SUBSTRATES)
  const t = trackerOf(r, i, now)
  t.substrate = substrate
  t.uri = `at://${DID}/${NS}.${substrate}/t${i}`
  if (substrate === 'game') {
    const scoringKey = r.pick(['score', 'gone', '', undefined])
    const format = maybe(r, ['versus', 'solo'], 0.3)
    if (format !== ABSENT) t.value.format = format
    if (r.chance(0.25)) t.value.entryMode = 'cricket'
    t.value.scoring = r.chance(0.1) ? null : obj([['key', scoringKey ?? ABSENT], ['aggregation', maybe(r, ['sum', 'count', 'last', 'mean'], 0.3)]])
    t.value.roundFields = [{ key: 'score', label: 'Score', type: 'number', scale: r.pick([0, 1, 2, '1', 7]) }]
  }
  if (substrate === 'dataset' && r.chance(0.2)) t.value.fields = [...(t.value.fields || []), { key: 'f0', scale: 2 }]
  const entries = entriesOf(r, t, now)
  if (substrate === 'game') {
    for (const e of entries) {
      if (t.value.entryMode === 'cricket') e.value.rounds = Array.from({ length: r.int(0, 4) }, (_, j) => ({ index: j, fields: [{ key: r.pick(['n20', 'n19', 'bull']), value: r.int(0, 3) }], oppFields: r.chance(0.5) ? [{ key: 'n20', value: r.int(0, 3) }] : [] }))
      else if (r.chance(0.6)) for (const round of e.value.rounds || []) round.oppFields = [{ key: 'score', value: r.int(0, 30) }]
      if (r.chance(0.1)) delete e.value.rounds
    }
  }
  const linked = { substrate: 'number', uri: `at://${DID}/${NS}.number/c0`, rkey: 'c0', value: { name: 'Water', scale: 0, goal: { type: 'reach', aggregation: 'latest', targetValue: 8, cadence: { frequency: 'daily' } } } }
  const ctx = substrate === 'project' && r.chance(0.6)
    ? obj([['trackers', [linked]], ['entriesByTracker', { [linked.uri]: r.chance(0.5) ? [{ rkey: 'l0', value: { date: dayFrom(now, 0), value: 9 } }] : [] }], ['now', r.chance(0.5) ? new Date(now).toISOString() : ABSENT]])
    : null
  return { name: `generated ${i}`, tracker: t, entries, ctx, now }
}

function exportFixture(load, fail, atClock, { times, seed } = ONCE) {
  return (async () => {
    const X = await load('src/utils/exportData.js')
    readsAll(fail, 'exportData.js', X, ['downloadFile', 'trackerCsv', 'exportTrackerCsv', 'exportTrackerJson', 'exportDocument', 'exportAllJson'])
    const r = random(9401 + seed)
    const csv = []
    const addCsv = async (name, tracker, entries, ctx = null, now = '2026-10-18T20:20') => {
      const text = await atClock(now, () => run(fail, `trackerCsv(${name})`, () => X.trackerCsv(tracker, entries, ctx)))
      csv.push(obj([['name', name], ['tracker', tracker], ['entries', entries], ['ctx', ctx ?? ABSENT], ['now', new Date(now).toISOString()], ['csv', text]]))
    }

    // 05 §5.11's generated CSVs.
    const T = (substrate, value) => ({ substrate, uri: `at://${DID}/${NS}.${substrate}/x`, rkey: 'x', value })
    await addCsv('5.11 time', T('time', { name: 'Reading' }), [
      { rkey: 'a', value: { date: '2026-10-18', startedAt: '2026-10-18T07:20:00.000Z', endedAt: '2026-10-18T07:45:00.000Z', value: 1500, choice: 'Fiction', note: 'He said "hi", then\nleft' } },
      { rkey: 'b', value: { date: '2026-10-18', createdAt: '2026-10-18T09:00:00.000Z' } },
    ])
    await addCsv('5.11 list', T('list', { name: 'Garden' }), [
      { rkey: 'a', value: { date: '2026-10-17', createdAt: '2026-10-17T17:40:00.000Z', title: 'Beds, south', note: 'Mulched', choice: '' } },
      { rkey: 'b', value: { date: '2026-10-17' } },
    ])
    await addCsv('5.11 dataset', T('dataset', { fields: [{ key: 'lift', type: 'text' }, { key: 'w', type: 'number', scale: 1 }, { key: 'k', type: 'choice' }] }), [
      { rkey: 'a', value: { date: '2026-10-17', createdAt: '2026-10-17T19:15:00.000Z', fields: [{ key: 'lift', text: 'Squat' }, { key: 'w', value: 825 }, { key: 'k', choice: 'Gym' }], note: 'ok' } },
    ])
    await addCsv('5.11 number', T('number', { scale: 2, unit: 'kg' }), [
      { rkey: 'a', value: { date: '2026-10-15', value: 7150, note: 'a,b', auto: true, backfill: true } },
      { rkey: 'b', value: { date: '2026-10-16' } },
    ])
    await addCsv('5.11 project', T('project', { milestones: [{ id: 'b', title: 'B', order: 1 }, { id: 'a', title: 'A', order: 0, done: true }] }), [])
    // check-you's game, cricket and number.
    const game = { substrate: 'game', uri: `at://did:plc:x/${NS}.game/g`, rkey: 'g', value: { $type: `${NS}.game`, name: 'Game night', format: 'versus', scoring: { key: 'points', aggregation: 'sum', direction: 'high' }, roundFields: [{ key: 'points', label: 'Points', type: 'number', scale: 1 }] } }
    await addCsv('check-you game', game, [{ rkey: 'm1', value: { date: '2026-10-17', startedAt: '2026-10-17T19:00:00.000Z', endedAt: '2026-10-17T20:10:00.000Z', opponent: 'Sam', result: 'win', value: 215, rounds: [{ index: 0, fields: [{ key: 'points', value: 120 }], oppFields: [{ key: 'points', value: 95 }] }, { index: 1, fields: [{ key: 'points', value: 95 }], oppFields: [{ key: 'points', value: 80 }] }] } }])
    await addCsv('check-you cricket', { substrate: 'game', uri: 'at://x', rkey: 'c', value: { name: 'Darts', entryMode: 'cricket', format: 'versus' } }, [{ rkey: 'c', value: { date: '2026-10-18', rounds: [{ index: 0, fields: [{ key: 'n20', value: 3 }] }, { index: 1, fields: [{ key: 'n20', value: 2 }] }] } }])
    await addCsv('check-you number', { substrate: 'number', uri: `at://${DID}/${NS}.number/run`, rkey: 'run', value: { name: 'Run', scale: 1, unit: 'km' } }, [{ rkey: 'a', value: { date: '2026-10-15', value: 80 } }])
    // check-timeprojgame's project, with and without the trackers its linked step needs.
    const linkedTo = { uri: `at://did:plc:x/${NS}.number/run`, substrate: 'number', rkey: 'run', value: { name: 'Run', inputMethod: 'value', scale: 0, goal: { type: 'reach', targetValue: 5, aggregation: 'sum', period: 'week', scope: 'current' } } }
    const project = { uri: `at://did:plc:x/${NS}.project/p`, substrate: 'project', rkey: 'p', value: { name: 'P', milestones: [{ id: 'b', title: 'Second', order: 1, done: true }, { id: 'a', title: 'Run 5 a week', order: 0, trackerUri: linkedTo.uri }] } }
    const projectEntries = { [linkedTo.uri]: [{ rkey: 'r', value: { date: '2026-10-18', value: 6 } }] }
    await addCsv('check-timeprojgame with ctx', project, [], { trackers: [linkedTo], entriesByTracker: projectEntries, now: new Date('2026-10-18T20:20').toISOString() })
    await addCsv('check-timeprojgame without ctx', project, [])
    await addCsv('check-timeprojgame ctx without now', project, [], { trackers: [linkedTo], entriesByTracker: projectEntries }, '2026-10-19T10:00')
    // The awkward cells: quotes, commas, line feeds and carriage returns, a
    // value that is a list or an object, an Invalid Date, a timestamp at
    // the clocks going back.
    await addCsv('awkward time', T('time', {}), [
      { rkey: 'a', value: { date: '2026-10-25', startedAt: 'a"b', endedAt: 'x,y', value: [1, 2], choice: 'c\rd', note: '"' } },
      { rkey: 'b', value: { date: 20261025, value: { a: 1 }, choice: 0, note: false } },
      { rkey: 'c', value: { value: null, createdAt: '' } },
    ])
    await addCsv('awkward list', T('list', {}), [
      { rkey: 'a', value: { date: '2026-10-25', createdAt: '2026-10-25T00:30:00.000Z' } },
      { rkey: 'b', value: { date: '2026-10-25', createdAt: '2026-10-25T01:30:00.000Z' } },
      { rkey: 'c', value: { date: '2026-10-25', createdAt: 'nope' } },
      { rkey: 'd', value: { date: '2026-10-25', createdAt: 1761350400000 } },
      { rkey: 'e', value: { date: '2026-10-25', createdAt: '2026-10-25T09:15:30' } },
      { rkey: 'f', value: { date: '2026-10-25', createdAt: [] } },
      { rkey: 'g', value: { date: '2026-10-25', createdAt: true } },
    ])
    await addCsv('awkward dataset', T('dataset', { fields: [{ key: 'a', scale: 1 }, { key: 'a', scale: 2 }, { scale: 1 }, { key: 'b,c' }, { key: 'v', scale: '2' }] }), [
      { rkey: 'a', value: { date: '2026-10-25', fields: [{ key: 'a', value: 15 }, { key: 'a', text: 'later wins' }, { value: 3 }, { key: 'b,c', choice: 'x"y' }, { key: 'v', value: '125' }] } },
      { rkey: 'b', value: { date: '2026-10-25', fields: [{ key: 'v', value: 'abc' }, { key: 'a', text: null, choice: 'c' }] } },
    ])
    // A game with no scoring: rounds that are no list are counted as the JS
    // counts them (a string's length; nothing for anything else).
    await addCsv('awkward game', T('game', { name: 'Odd', format: 'versus' }), [
      { rkey: 'a', value: { date: '2026-10-25', rounds: 'abc' } },
      { rkey: 'b', value: { date: '2026-10-25', rounds: {} } },
      { rkey: 'c', value: { date: '2026-10-25', rounds: 5 } },
      { rkey: 'd', value: { date: '2026-10-25', rounds: [] } },
      { rkey: 'e', value: { date: '2026-10-25' } },
    ])
    for (let i = 0; i < 90 * times; i++) {
      const c = csvCase(r, i)
      await addCsv(c.name, c.tracker, c.entries, c.ctx, c.now)
    }

    // The three downloads, as downloadFile is handed them.
    const downloads = []
    const documents = []
    const { files, restore } = captureDownloads()
    try {
      const names = ['Run', '', '   ', 'Café au lait', 'İstanbul', 'Kelvin', '😀', 'A'.repeat(70), `${'a'.repeat(59)}--b`, '--a--b--', 'x/y\\z', 'ﬁle', 'ΣΑΣ', null, 5]
      for (const [k, name] of names.entries()) {
        const value = sorted(obj([['name', name ?? ABSENT], ['unit', 'km'], ['scale', 1], ['$type', `${NS}.number`], ['goal', { type: 'reach', targetValue: 50 }]]))
        const tracker = { substrate: 'number', uri: `at://${DID}/${NS}.number/n${k}`, rkey: `n${k}`, value }
        const entries = [{ rkey: `d${k}`, value: sorted({ date: '2026-10-18', value: 51, $type: `${NS}.entry`, tracker: tracker.uri }) }]
        const now = MOMENTS[k % MOMENTS.length]
        await atClock(now, () => X.exportTrackerCsv(tracker, entries))
        const csvFile = files.pop()
        await atClock(now, () => X.exportTrackerJson(tracker, entries))
        const jsonFile = files.pop()
        downloads.push({ tracker, entries, now: new Date(now).toISOString(), csv: csvFile, json: jsonFile })
      }

      // Whole documents, each over a state in the JS store's shape.
      const states = [{ name: 'empty', state: {} }]
      const clockUri = `at://${DID}/${NS}.time/reading`
      states.push({ name: 'a clock, no category or note', state: { runningTimer: { trackerUri: clockUri, startedAt: '2026-10-18T19:00:00.000Z', category: null, note: null } } })
      states.push({ name: 'a clock with a category', state: { runningTimer: { trackerUri: clockUri, startedAt: '2026-10-18T19:00:00.000Z', category: 'Novel', note: null } } })
      // An optimistic follow, with `cid: null`, as trackerStore.js#followUser holds one.
      states.push({ name: 'an optimistic follow', state: { follows: [storeRecord(`at://${DID}/${NS}.follow/f1`, 'f1', { $type: `${NS}.follow`, subject: 'did:plc:s1', createdAt: '2026-10-18T19:00:00.000Z' })] } })
      for (let i = 0; i < 6 * times; i++) states.push({ name: `generated ${i}`, state: stateOf(r, i) })
      for (const [k, { name, state }] of states.entries()) {
        const now = MOMENTS[k % MOMENTS.length]
        const doc = X.exportDocument(state, new Date(now))
        await atClock(now, () => X.exportAllJson(state))
        const file = files.pop()
        if (file.content !== JSON.stringify(doc, null, 2)) fail(`exportAllJson(${name}) is not exportDocument at its clock`)
        documents.push({ name, state, now: new Date(now).toISOString(), file })
      }
      if (files.length) fail('a download was not read')
    } finally {
      restore()
    }

    return {
      about:
        'exportData.js in Europe/London. csv: { name, tracker ({ substrate, uri, rkey, value }), entries ({ rkey, value }), ctx? ({ trackers, entriesByTracker, now? }), now (the clock, pinned: a linked step is judged at it when ctx has no now), csv: trackerCsv(tracker, entries, ctx) }. downloads: a number tracker and its entry (their values\' keys in OrderedJSON\'s order), now, and the files exportTrackerCsv and exportTrackerJson handed downloadFile ({ name, mime, content }) with the clock at now. documents: { name, state (records in the JS store\'s shape and key order: { substrate?, uri, cid (null for none), rkey, space?, value }), now, file: what exportAllJson handed downloadFile with the clock at now (exportDocument(state, now), 2-space indent) }.',
      zone: 'Europe/London',
      csv,
      downloads,
      documents,
    }
  })()
}

// A whole account in the JS store's shape: every slice, some of them empty
// or absent, records in and out of a space.
function stateOf(r, i) {
  const space = `at://${DID}/space/${NS}.personal/self`
  const rec = (coll, rkey, value, opts = {}) => {
    const inSpace = opts.space
    const uri = inSpace ? `${space}/${DID}/${NS}.${coll}/${rkey}` : `at://${DID}/${NS}.${coll}/${rkey}`
    return storeRecord(uri, rkey, value, { cid: r.chance(0.7) ? `bafy${i}${rkey}` : undefined, space: inSpace ? space : undefined, substrate: opts.substrate })
  }
  const trackers = []
  const entriesByTracker = {}
  const nTrackers = r.int(0, 4)
  for (let k = 0; k < nTrackers; k++) {
    const substrate = r.pick(SUBSTRATES)
    const inSpace = r.chance(0.2)
    const t = rec(substrate, `t${i}x${k}`, { $type: `${NS}.${substrate}`, name: r.pick(['Run', 'Café', 'A "b"', 'x\ny']), createdAt: '2026-10-01T09:00:00.000Z', goal: { type: 'reach', targetValue: 5, 10: 'ten', 2: 'two' } }, { substrate, space: inSpace })
    trackers.push(t)
    if (r.chance(0.8)) entriesByTracker[t.uri] = Array.from({ length: r.int(0, 3) }, (_, j) => rec('entry', `e${k}y${j}`, { tracker: t.uri, date: '2026-10-18', value: r.pick([1, 2.5, 1e21, -0.5]), note: r.pick(['', 'ok\t"tab"', '\u0007bell']) }, { space: inSpace }))
  }
  // entriesByTracker's keys in OrderedJSON's order.
  const byTracker = {}
  for (const k of Object.keys(entriesByTracker).sort()) byTracker[k] = entriesByTracker[k]
  const list = (coll, n) => Array.from({ length: n }, (_, k) => rec(coll, `${coll.replace(/\W/g, '')}${k}`, { $type: `${NS}.${coll}`, subject: `did:plc:s${k}`, createdAt: '2026-10-01T00:00:00.000Z' }))
  const one = (coll) => (r.chance(0.6) ? rec(coll, 'self', { $type: `${NS}.${coll}`, displayName: 'Alex Rivera', theme: 'dark' }) : r.pick([null, ABSENT]))
  return obj([
    ['trackers', r.chance(0.9) ? trackers : ABSENT],
    ['entriesByTracker', r.chance(0.9) ? byTracker : ABSENT],
    ['folders', r.chance(0.8) ? list('folder', r.int(0, 2)) : ABSENT],
    ['challenges', r.chance(0.8) ? list('challenge', r.int(0, 2)) : ABSENT],
    ['participations', r.chance(0.8) ? list('challengeParticipant', r.int(0, 2)) : ABSENT],
    ['follows', r.chance(0.8) ? list('follow', r.int(0, 3)) : ABSENT],
    ['likes', r.chance(0.8) ? list('like', r.int(0, 2)) : ABSENT],
    ['blocks', r.chance(0.8) ? list('block', r.int(0, 2)) : ABSENT],
    ['dashboards', r.chance(0.8) ? list('dashboard', r.int(0, 1)) : ABSENT],
    ['widgets', r.chance(0.8) ? list('dashboard.widget', r.int(0, 2)) : ABSENT],
    ['preferences', one('preferences')],
    ['profile', one('profile')],
    ['progress', one('progress')],
    ['referral', one('referral')],
    ['runningTimer', r.chance(0.5) ? { trackerUri: `at://${DID}/${NS}.time/t`, startedAt: '2026-10-18T19:00:00.000Z', category: r.pick([null, 'Deep']), note: r.pick([null, 'a "note"']) } : r.pick([null, ABSENT])],
    ['checkins', one('checkins')],
    ['checkinRecords', r.chance(0.8) ? list('checkin', r.int(0, 3)) : ABSENT],
  ])
}

/* ---- homeLetGo.js ---------------------------------------------------------------------- */

const IDS = ['evening', 'morning', 'mid-day', 'e2', 'Bad', '']
const DATES = ['2026-10-17', '2026-10-18', '2026-10-19', '2026-10-25', '2026-02-30', '2026-1-5', '']

function occurrenceOf(r, k) {
  const id = r.pick(IDS.slice(0, 4))
  const date = r.pick(DATES.slice(0, 4))
  const n = r.pick([1, 1, 2, 3])
  const value = obj([
    ['checkin', maybe(r, [id, id, id, 'Bad'], 0.1)],
    ['date', maybe(r, [date, date, '2026-13-01'], 0.1)],
    ['n', maybe(r, [n, n, 0, 100, 1.5, '1'], 0.1)],
    ['answered', maybe(r, [['at://a'], [], ['at://a', 'at://b']], 0.3)],
    ['skipped', maybe(r, [[], ['at://c']], 0.5)],
    ['startedAt', maybe(r, ['2026-10-18T19:00:00.000Z', 'nope'], 0.3)],
    ['finishedAt', maybe(r, ['2026-10-18T19:10:00.000Z', 'nope', ''], 0.55)],
  ])
  const rkey = r.pick([`${id}-${date}-${n}`, `${id}-${date}-${n}`, 'tid3kxyz', `${id}-${date}-0${n}`])
  if (r.chance(0.12)) return { ...value, ...(r.chance(0.5) ? { rkey } : {}) }
  return obj([['uri', r.chance(0.8) ? `at://${DID}/${NS}.checkin/${rkey}` : r.pick([null, ABSENT])], ['rkey', r.chance(0.85) ? rkey : ABSENT], ['value', value]])
}

const KEY_PARTS_N = ['1', '2', '3', '01', '0', '100', '1.5', '', ' 1', '1e0', '0x1', 'x', '99']

function letGoKeyOf(r) {
  if (r.chance(0.08)) return r.pick(['', 'evening', 'evening|2026-10-18', '|2026-10-18|1', 'evening||1', 'a|b|c|d', 'é|2026-10-18|1'])
  return `${r.pick(IDS)}|${r.pick(DATES)}|${r.pick(KEY_PARTS_N)}`
}

// What the Swift port reads a returned record as: { uri, rkey, value }, a
// bare value (no `value` object) being the value itself.
function readBack(rec) {
  const inner = rec.value && typeof rec.value === 'object' && !Array.isArray(rec.value)
  const str = (x) => (typeof x === 'string' ? x : null)
  return { uri: str(rec.uri), rkey: str(rec.rkey), value: inner ? rec.value : rec }
}

function letGoFixture(load, fail, atClock, { times, seed } = ONCE) {
  return (async () => {
    const L = await load('src/utils/homeLetGo.js')
    readsAll(fail, 'homeLetGo.js', L, ['letGoKey', 'withLetGo', 'laterWithLetGo', 'letGoContext'])
    const r = random(9501 + seed)

    const keys = [['evening', '2026-10-18', 1], ['morning', '2026-10-17', 12], ['a', 'b', undefined], ['evening', '2026-10-18', 99]]
      .map(([id, date, n]) => obj([['id', id], ['date', date], ['n', n ?? ABSENT], ['result', L.letGoKey(id, date, n)]]))

    const withRows = []
    for (let i = 0; i < 100 * times; i++) {
      const records = Array.from({ length: r.int(0, 6) }, (_, k) => occurrenceOf(r, k))
      const letGo = Array.from({ length: r.int(0, 4) }, () => letGoKeyOf(r))
      // Keys of records drawn: a let-go key that names one of them.
      for (const rec of records) if (r.chance(0.3)) {
        const v = rec.value || rec
        letGo.push(`${v.checkin}|${v.date}|${v.n}`)
      }
      if (r.chance(0.15) && letGo.length) letGo.push(letGo[0])
      const now = r.chance(0.08) ? r.pick([null, 'invalid']) : new Date(r.pick(MOMENTS)).toISOString()
      const at = now === 'invalid' ? new Date('nope') : now == null ? undefined : new Date(now)
      const result = run(fail, `withLetGo(${i})`, () => L.withLetGo(records, new Set(letGo), at))
      withRows.push({ records, letGo, now, result: result.map(readBack) })
      // letGoContext is the two together.
      const ctx = L.letGoContext({ records, laterFor: () => ['at://x'], letGo: new Set(letGo), now: at })
      if (JSON.stringify(ctx.records.map(readBack)) !== JSON.stringify(result.map(readBack))) fail('letGoContext is not withLetGo')
    }

    const laterRows = []
    for (let i = 0; i < 60 * times; i++) {
      const letGo = Array.from({ length: r.int(0, 4) }, () => letGoKeyOf(r))
      const map = {}
      for (let k = r.int(0, 3); k > 0; k--) map[`${r.pick(IDS)}|${r.pick(DATES)}`] = r.pick([['at://g'], ['at://g', 'at://h'], []])
      const none = r.chance(0.15)
      const read = L.laterWithLetGo(none ? null : (id, d) => map[`${id}|${d}`] || [], new Set(letGo))
      const queries = Array.from({ length: 6 }, () => [r.pick(IDS), r.pick(DATES)])
      for (const key of Object.keys(map)) queries.push(key.split('|'))
      laterRows.push({ letGo, later: map, none, queries: queries.map(([id, d]) => [id, d, read(id, d)]) })
    }

    // check-home: the sidebar ranks with soonestCheckin over withLetGo.
    const { buildFixture, PREVIEW_DID, CHECKIN_DEVICE_KEYS } = await load('scripts/preview/fixture.mjs')
    const H = await load('src/utils/homeModel.js')
    const { soonestCheckin } = await load('src/utils/checkin.js')
    const f = buildFixture(PREVIEW_DID, new Date('2026-10-18T20:20'), { variant: 'artboard' })
    const s = f.snapshot
    const dev = JSON.parse(f.storage[CHECKIN_DEVICE_KEYS.settings(PREVIEW_DID)] || '{}')
    const now = new Date('2026-10-19T09:00')
    const only = { ...s.checkins, value: { ...s.checkins.value, checkins: s.checkins.value.checkins.filter((c) => c.id === 'evening') } }
    const st = { config: only, deviceFor: (id) => dev[id] || null, records: s.checkinRecords, trackers: s.trackers, entriesByTracker: s.entriesByTracker, laterFor: () => [], letGo: new Set(), now }
    const m = H.homeCheckins(st)
    if (!m.hero?.catchUp) fail('check-home: the evening is no longer last night\'s catch-up')
    const key = H.letGoKey('evening', m.hero.date, m.hero.n)
    const before = soonestCheckin(only, st.deviceFor, st.records, now)
    const letRecords = L.withLetGo(st.records, new Set([key]), now)
    const after = soonestCheckin(only, st.deviceFor, letRecords, now)
    const pick = (x) => ({ id: x?.checkin?.id ?? null, date: x?.next?.date ?? null, state: x?.next?.state ?? null, at: x?.next?.at ? x.next.at.toISOString() : null })
    const sidebar = {
      checkins: only.value,
      devices: dev,
      records: s.checkinRecords,
      key,
      now: now.toISOString(),
      before: pick(before),
      after: pick(after),
    }

    return {
      about:
        'homeLetGo.js in Europe/London. keys: { id, date, n?, result: letGoKey(id, date, n) }. with: { records (a store record { uri, rkey, value } or a bare value), letGo (the Set\'s keys in order, a key there twice counting once), now (ISO; null for none, "invalid" for an Invalid Date), result: withLetGo(records, new Set(letGo), now), each read as { uri, rkey, value } (a bare value is the value) }. later: { letGo, later (what laterFor reads: "<id>|<date>" to its list), none (laterFor is null), queries: [id, date, laterWithLetGo(laterFor, new Set(letGo))(id, date)] }. sidebar: check-home\'s "let go: kept on this device": the artboard variant of the preview fixture built at 2026-10-18T20:20, its check-ins cut to the evening, the device settings and records, the let-go key of last night\'s catch-up, now (Monday 09:00), and soonestCheckin before and after withLetGo ({ id, date, state, at }).',
      zone: 'Europe/London',
      keys,
      with: withRows,
      later: laterRows,
      sidebar,
    }
  })()
}

/* ---- registration ---------------------------------------------------------------- */

const FIXTURES = {
  'js-readers-late-settings': { run: async (load, fail, atClock, more) => (await settingsParts(load, fail, atClock, more)).words, depth: 2 },
  'js-readers-late-trackers': { run: async (load, fail, atClock, more) => (await settingsParts(load, fail, atClock, more)).trackers, depth: 2 },
  'js-readers-late-export': { run: (load, fail, atClock, more) => exportFixture(load, fail, atClock, more), depth: 2 },
  'js-readers-late-letgo': { run: (load, fail, atClock, more) => letGoFixture(load, fail, atClock, more), depth: 2 },
}

export default function register({ fixture, load, fail, atClock, LONDON }) {
  for (const [name, { run: build, zone = LONDON, depth = 2 }] of Object.entries(FIXTURES)) fixture(name, () => build(load, fail, atClock), { zone, depth })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws from seeds moved on by `seed`. Nothing here writes a file.
 * A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs the Swift suites with
 * TRACKERKIT_READERS_LATE_FIXTURES naming that folder
 * (JSReadersLateFixture.swift). Run it with TZ=Europe/London. `load` is
 * import() of a path from the repo root, `fail` throws, and `atClock` pins
 * the clock as the tool's does.
 */
export const names = Object.keys(FIXTURES)
export function build(name, { load, fail, atClock, times = 1, seed = 0 }) {
  return FIXTURES[name].run(load, fail, atClock, { times, seed })
}
