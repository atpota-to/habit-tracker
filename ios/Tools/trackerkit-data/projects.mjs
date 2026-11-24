// F-projects (04 §2.18.1, §2.18.3, §2.11.1, §5.17, §5.11; build unit 2g,
// its first builder): what the web's own project.js, completions.js and the
// two number voices of readings.js answer, for the Swift ports in
// Util/Project/Project.swift, Util/Completions.swift and Util/Readings.swift
// to be held against.
//
//   js-projects-steps.json        project.js over drawn projects: resolveMilestones, stepsInOrder (stored and
//                                 resolved), missingLinkCtx, projectSteps, projectProgress, linkedNote and
//                                 projectSpan, each against a pool of trackers the steps link to, with parts
//                                 of the pool and of its entries left out
//   js-projects-order.json        stepsInOrder of raw lists whose `order`s are every kind of value
//   js-projects-completions.json  completions.js over accounts whose entries change step by step
//   js-projects-numbers.json      readings.js#fmtReal and #fmtShort in en-US
//   js-projects-numbers-de.json   the same inputs in de-DE, where 00 I-28's fix of fmtShort shows
//
// projectSteps, projectProgress and completionSnapshot hand the goal engine no
// moment, so the JS reads its own clock there; each is run with the clock
// pinned to the case's moment (`pinned`), which the Swift ports take as `now`.
//
// Every case is on a list of awkward inputs or drawn from a seeded generator
// (mulberry32), so a second run writes the same bytes.
//
// How values are spelled. A number (`num`) is itself when it is a whole
// number JSON holds exactly, else the 16 hex digits of its bits, as a string
// (so NaN, the infinities and fractions all pass). An instant is whole
// milliseconds since 1970, null for an Invalid Date.
//
// A row is only ever an input the Swift ports are meant to answer as the JS
// does. Left out, as the Swift is narrower there on purpose: a `null` step in
// a list that resolveMilestones or projectSpan reads (the JS throws; Swift
// passes it over), a `milestones` that is truthy and no list (the JS throws),
// a stored date V8 reads in a form JSDate.parse does not (01 §3.6), and an
// entry value that is not a number where a streak reads it (04 §6 question 6).
//
// `builders` is exported so a larger comparison can be run from a scratch
// folder (each builder takes `times`); the committed files are `times: 1`.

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
const ms = (d) => (d instanceof Date && !Number.isNaN(d.getTime()) ? d.getTime() : null)

// `fn`'s answer with the global clock held at `at` (ms): `new Date()` and
// `Date.now()` answer that moment, for the JS that reads its own clock.
function pinned(at, fn) {
  const Real = Date
  class Pinned extends Real {
    constructor(...a) {
      super(...(a.length ? a : [at]))
    }
    static now() {
      return at
    }
  }
  globalThis.Date = Pinned
  try {
    return fn()
  } finally {
    globalThis.Date = Real
  }
}

const EXPORTS = {
  'src/utils/project.js': ['resolveMilestones', 'stepsInOrder', 'missingLinkCtx', 'projectSteps', 'projectProgress', 'linkedNote', 'projectSpan'],
  'src/utils/completions.js': ['completionSnapshot', 'completionEvents', 'completionTitle'],
}

// Every export of the two modules is read by a builder below; a new one
// stops the run, so it cannot go unported unnoticed. readings.js is read for
// its two number voices only: the rest of it is unit 2g2's.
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
  out.readings = await load('src/utils/readings.js')
  return out
}

// The warnings project.js writes through console.warn while `fn` runs.
function warnings(fn) {
  const said = []
  const was = console.warn
  console.warn = (...a) => said.push(a.join(' '))
  try {
    return { value: fn(), said }
  } finally {
    console.warn = was
  }
}

/* ---- records ---------------------------------------------------------------- */

const DID = 'did:plc:test'
const uriOf = (substrate, rkey) => `at://${DID}/to.atpota.tracker.${substrate}/${rkey}`
const trackerOf = (substrate, rkey, value) => ({ substrate, uri: uriOf(substrate, rkey), rkey, value: { $type: `to.atpota.tracker.${substrate}`, ...value } })
let entrySeq = 0
const entryOf = (tracker, value) => ({ rkey: `e${++entrySeq}`, value: { $type: 'to.atpota.tracker.entry', tracker: tracker.uri, trackerKind: tracker.substrate, ...value } })
// A record as the fixture writes it: what RepoRecord(persisted:) reads.
const persisted = (t) => ({ uri: t.uri, rkey: t.rkey, substrate: t.substrate, value: t.value })

// The day `n` days from `now`, as the JS's setDate walks it.
function dayFrom(now, n) {
  const d = new Date(now.getTime())
  d.setDate(d.getDate() + n)
  return keyOf(d)
}

/* ---- js-projects-steps -------------------------------------------------------- */

// Orders of every kind: a step's rank is Number(order) when finite and
// order is neither null nor ''.
const ORDERS = [0, 1, 2, 3, 5, -1, 1.5, 1e308, -1e308, '2', ' 3 ', '', null, true, false, 'x', [], [4], [1, 2], {}, 'Infinity', '0x10', '1e3', '-0']
// Stored dates in forms both V8 and JSDate.parse read (or both refuse), and
// values that are no string. A space form ends in no offset, which both read
// as local time.
const DATES = [
  '2026-10-01T09:00:00.000Z',
  '2026-10-25T00:30:00.000Z',
  '2026-11-28T00:00:00.000Z',
  '2026-07-13T23:00:00.000Z',
  '2026-10-05',
  '2026-10-03T10:00',
  '2026-10-03T10:00:00',
  '2026-10-25T01:30',
  '2026-03-29T01:30',
  '2026-10-04 08:15:00',
  '2026-10-02T12:00:00+02:00',
  '2026-10-02T12:00:00.5-0130',
  '2027-01-01T00:00:00Z',
  'garbage',
  'x',
  '',
  5,
  0,
  1.5e12,
  true,
  ['2026-10-03T10:00:00.000Z'],
  ['a', 'b'],
  {},
  null,
]
const TITLES = ['Demo', 'Paint', 'Worktop', '', 'Électrics', '漢字', 'Splashback']
const DONES = [true, false, 1, 0, 'yes', '', null, undefined]
const WEIGHTS = [undefined, undefined, 1, 2, 3, 0, -1, '3', 0.5, null, 'x', [2], true, 1e308]

// The trackers a step may link to: goals met and not, goals that cannot be
// told, no goal, and one URI held by two records (the first is read).
function pool(now) {
  const day = (n) => dayFrom(now, n)
  const daily = (target) => ({ type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: target, cadence: { frequency: 'daily' } })
  const t = {
    waterMet: trackerOf('number', 'water-met', { name: 'Water', inputMethod: 'counter', unit: 'gl', scale: 0, goal: daily(8) }),
    waterShort: trackerOf('number', 'water-short', { name: 'Water', inputMethod: 'counter', unit: 'gl', scale: 0, goal: daily(8) }),
    floss: trackerOf('number', 'floss', { name: 'Floss', inputMethod: 'toggle', scale: 0, goal: { type: 'streak', cadence: { frequency: 'daily', timesPerPeriod: 1 } } }),
    weight: trackerOf('number', 'weight', { name: 'Weight', inputMethod: 'value', unit: 'kg', scale: 1, goal: { type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 700, startValue: 800 } }),
    garden: trackerOf('list', 'garden', { name: 'Garden', inputMethod: 'note', goal: { type: 'reach', basis: 'count', aggregation: 'sum', targetValue: 3, cadence: { frequency: 'weekly' } } }),
    reading: trackerOf('time', 'reading', { name: 'Reading', inputMethod: 'clock', goal: { type: 'limit', targetValue: 3600, cadence: { frequency: 'daily' } } }),
    sleep: trackerOf('number', 'sleep', { name: 'Sleep', inputMethod: 'value', unit: 'h', scale: 1, goal: { type: 'range', min: 70, max: 90 } }),
    open: trackerOf('number', 'open', { name: 'Open', inputMethod: 'value', scale: 0 }),
    leftover: trackerOf('number', 'leftover', { name: '', inputMethod: 'value', scale: 0, goal: {} }),
    unknown: trackerOf('number', 'unknown', { name: 'Hologram', inputMethod: 'value', scale: 0, goal: { type: 'hologram' } }),
    gone: trackerOf('dataset', 'lifts', { name: 'Lifts', inputMethod: 'form', fields: [{ key: 'reps', type: 'number' }], goal: { type: 'reach', basis: 'field', key: 'weight', aggregation: 'sum', targetValue: 10 } }),
    named: trackerOf('number', 'named', { name: 5, inputMethod: 'counter', scale: 0, goal: daily(2) }),
  }
  const twin = { ...trackerOf('number', 'water-met', { name: 'Twin', inputMethod: 'counter', scale: 0 }), uri: t.waterMet.uri }
  const entries = {
    [t.waterMet.uri]: [entryOf(t.waterMet, { date: day(-1), value: 8 }), entryOf(t.waterMet, { date: day(0), value: 9 })],
    [t.waterShort.uri]: [entryOf(t.waterShort, { date: day(0), value: 3 })],
    [t.floss.uri]: [1, 2, 3].map((n) => entryOf(t.floss, { date: day(-n), value: 1 })).concat([entryOf(t.floss, { date: day(0), value: 1 })]),
    [t.weight.uri]: [entryOf(t.weight, { date: day(-3), value: 712 }), entryOf(t.weight, { date: day(-1), value: 698 })],
    [t.garden.uri]: [entryOf(t.garden, { date: day(0), value: 1, note: 'Beds' })],
    [t.reading.uri]: [entryOf(t.reading, { date: day(0), value: 1500 })],
    [t.sleep.uri]: [],
    [t.open.uri]: [entryOf(t.open, { date: day(0), value: 4 })],
    [t.leftover.uri]: [],
    [t.unknown.uri]: [entryOf(t.unknown, { date: day(0), value: 4 })],
    [t.gone.uri]: [entryOf(t.gone, { date: day(0), fields: [{ key: 'reps', value: 5 }] })],
    [t.named.uri]: [entryOf(t.named, { date: day(0), value: 2 })],
  }
  return { trackers: [...Object.values(t), twin], entries, missing: uriOf('number', 'gone-for-good') }
}

function drawStep(r, i, uris) {
  if (r.chance(0.07)) return r.pick([5, 'str', [], [3], true, 0, '', false])
  const m = {}
  if (r.chance(0.9)) m.id = `s${i}`
  if (r.chance(0.85)) m.title = r.pick(TITLES)
  if (r.chance(0.6)) m.order = r.pick(ORDERS)
  const done = r.pick(DONES)
  if (done !== undefined) m.done = done
  if (r.chance(0.45)) m.trackerUri = r.chance(0.85) ? r.pick(uris) : r.pick(['', null, 5, ['x'], {}])
  const weight = r.pick(WEIGHTS)
  if (weight !== undefined) m.weight = weight
  if (r.chance(0.35)) m.doneAt = r.pick(DATES)
  if (r.chance(0.35)) m.dueDate = r.pick(DATES)
  return m
}

function statusCells(s) {
  return s == null ? null : [s.type, s.met ?? null, !!s.indeterminate, s.label ?? null]
}

function stepsFixture(m, fail, { times = 1 } = {}) {
  const now = new Date(2026, 9, 18, 20, 20)
  const P = pool(now)
  const uris = [...new Set(P.trackers.map((t) => t.uri)), P.missing]
  const cases = []

  // The benches' projects first: check-tracker-models' kitchen (its Paint
  // step linked to a water goal, met), and what 04 §5.17 asks of it.
  const fixed = [
    {
      name: 'kitchen',
      value: {
        name: 'Kitchen',
        startDate: '2026-06-10T08:00:00.000Z',
        targetDate: '2026-11-27T09:00:00.000Z',
        milestones: [
          { id: 'm1', title: 'Demo', order: 0, done: true, doneAt: '2026-09-08T10:00:00.000Z' },
          { id: 'm2', title: 'Worktop', order: 1, done: true, doneAt: '2026-10-15T14:00:00.000Z' },
          { id: 'm3', title: 'Splashback', order: 2, dueDate: '2026-10-27T09:00:00.000Z' },
          { id: 'm4', title: 'Paint', order: 3, dueDate: '2026-11-07T09:00:00.000Z', trackerUri: P.trackers[0].uri },
        ],
      },
    },
    { name: 'empty', value: {} },
    { name: 'no list', value: { milestones: null } },
    { name: 'empty list', value: { milestones: [] } },
    { name: 'steps only', value: { milestones: [{ dueDate: '2026-10-23T08:00:00.000Z' }, { doneAt: '2026-10-13T08:00:00.000Z' }] } },
    { name: 'all linked', value: { milestones: [{ id: 'a', trackerUri: P.trackers[0].uri }, { id: 'b', trackerUri: P.trackers[1].uri }] } },
    { name: 'weights', value: { milestones: [{ id: 'a', weight: 3, done: true }, { id: 'b', weight: 0 }, { id: 'c', weight: '2', trackerUri: P.trackers[3].uri }] } },
    { name: 'not objects', value: { milestones: [5, 'ab', [], { id: 'a', done: true }, true, 0] } },
    { name: 'goalless and unknown', value: { milestones: [{ id: 'a', trackerUri: uriOf('number', 'open') }, { id: 'b', trackerUri: uriOf('number', 'unknown') }, { id: 'c', trackerUri: uriOf('number', 'leftover') }] } },
  ]
  for (const f of fixed) cases.push({ name: f.name, project: trackerOf('project', 'p0', f.value), drop: [], unloaded: [] })

  const r = random(2701)
  for (let i = 0; i < 110 * times; i++) {
    const count = r.pick([0, 1, 2, 3, 4, 5, 6, 8, 12])
    const milestones = Array.from({ length: count }, (_, k) => drawStep(r, k, uris))
    const value = { name: `P${i}`, milestones }
    if (r.chance(0.5)) value.startDate = r.pick(DATES)
    if (r.chance(0.5)) value.targetDate = r.pick(DATES)
    // The context a reader hands over: some trackers left out (their steps
    // break), some entry lists left out (their goals cannot be told).
    const drop = P.trackers.map((_, k) => k).filter(() => r.chance(0.15))
    const unloaded = Object.keys(P.entries).filter(() => r.chance(0.15))
    cases.push({ name: `drawn ${i}`, project: trackerOf('project', `p${i + 1}`, value), drop, unloaded })
  }

  const out = []
  let caller = 0
  for (const c of cases) {
    const p = c.project
    const trackers = P.trackers.filter((_, k) => !c.drop.includes(k))
    const entriesByTracker = Object.fromEntries(Object.entries(P.entries).filter(([uri]) => !c.unloaded.includes(uri)))
    const ctx = { trackers, entriesByTracker }
    const list = p.value.milestones
    if (Array.isArray(list) && list.includes(null)) fail(`${c.name}: a null step, which resolveMilestones throws on`)

    const rows = m.project.resolveMilestones(p, trackers, entriesByTracker, now)
    // The order, as indexes: of resolved rows (each a new object), and of the
    // stored list through stand-ins that hold only its `order` (a stored list
    // may hold equal primitives, which indexOf would not tell apart).
    const resolvedOrder = m.project.stepsInOrder(rows).map((x) => rows.indexOf(x))
    const stand = (list || []).map((s, k) => ({ order: s?.order, k }))
    const storedOrder = m.project.stepsInOrder(stand).map((x) => x.k)

    const where = `case-${++caller}`
    const missing = warnings(() => m.project.missingLinkCtx(p, undefined, where))
    const again = warnings(() => m.project.missingLinkCtx(p, undefined, where))
    if (again.said.length) fail(`${c.name}: missingLinkCtx warned twice for ${where}`)
    const withCtx = m.project.missingLinkCtx(p, ctx, where)
    const stepsWith = pinned(now.getTime(), () => m.project.projectSteps(p, ctx, `steps-${caller}`))
    const stepsWithout = warnings(() => pinned(now.getTime(), () => m.project.projectSteps(p, undefined, `steps-${caller}`)))
    const progress = pinned(now.getTime(), () => m.project.projectProgress(p, trackers, entriesByTracker))
    const bare = pinned(now.getTime(), () => m.project.projectProgress(p))
    const span = m.project.projectSpan(p, now)

    out.push({
      name: c.name,
      value: p.value,
      drop: c.drop,
      unloaded: c.unloaded,
      rows: rows.map((x) => [x.done, x.linked, x.broken, x.indeterminate, statusCells(x.goalStatus), m.project.linkedNote(x, trackers), m.project.linkedNote(x, [])]),
      resolvedOrder,
      storedOrder,
      missing: [missing.value, missing.said[0] ?? null, withCtx],
      steps: [stepsWith.done, stepsWith.total, stepsWithout.value.done, stepsWithout.value.total, stepsWithout.said.length],
      progress: [num(progress.percent), progress.indeterminate, num(progress.done), num(progress.total)],
      bare: [num(bare.percent), bare.indeterminate, num(bare.done), num(bare.total)],
      span: [ms(span.start), ms(span.end)],
    })
  }
  return {
    about:
      'project.js over projects (the first nine named, the rest drawn), at `now` in London. pool: the trackers a step may link to (RepoRecord persisted form; the last shares the first one\'s URI), entries: their entries by URI. Each case: value, the project record\'s value; drop, the indexes of pool trackers left out of the context; unloaded, the URIs whose entries are left out. rows: resolveMilestones(project, trackers, entriesByTracker, now), each [done, linked, broken, indeterminate, goalStatus as [type, met, indeterminate, label] or null, linkedNote(row, trackers), linkedNote(row, [])]. resolvedOrder: stepsInOrder of the rows, as their indexes. storedOrder: stepsInOrder of the stored list, as indexes. missing: [missingLinkCtx(project, undefined, w), the warning it wrote (null for none), missingLinkCtx(project, ctx, w)]. steps: [projectSteps(project, ctx).done, .total, projectSteps(project, undefined).done, .total, the warnings that wrote]. progress: projectProgress(project, trackers, entriesByTracker) as [percent, indeterminate, done, total]; bare: projectProgress(project). Both read with the clock pinned to now. span: projectSpan(project, now) as [start, end], instants in ms, null for an Invalid Date.',
    now: now.getTime(),
    pool: P.trackers.map(persisted),
    entries: P.entries,
    cases: out,
  }
}

/* ---- js-projects-order --------------------------------------------------------- */

function orderFixture(m, fail, { times = 1 } = {}) {
  const r = random(2702)
  const lists = [
    // check-timeprojgame's and 04 §5.17's
    [{ id: 'A', order: 2 }, { id: 'B', order: 0 }, { id: 'C', order: 1 }],
    [{ id: 'x' }, { id: 'y', order: 0 }, { id: 'z' }],
    [{ id: 'x', order: 5 }, { id: 'y' }, { id: 'z', order: null }],
    [{ id: 'x', order: 1 }, { id: 'y', order: 1 }, { id: 'z', order: 0 }],
    [],
    [null, { id: 'a', order: 0 }, 5, 'str', { id: 'b', order: -1 }],
  ]
  for (let i = 0; i < 120 * times; i++) {
    const n = r.int(1, 9)
    lists.push(
      Array.from({ length: n }, (_, k) => {
        if (r.chance(0.08)) return r.pick([null, 5, 'str', [], true])
        const s = { id: `s${k}` }
        if (r.chance(0.75)) s.order = r.pick(ORDERS)
        return s
      }),
    )
  }
  const cases = lists.map((list) => {
    const stand = list.map((s, k) => ({ s, k }))
    // stepsInOrder reads `m?.order`; a stand-in reads the item's.
    const order = m.project.stepsInOrder(stand.map(({ s, k }) => ({ order: s?.order, k }))).map((x) => x.k)
    const direct = m.project.stepsInOrder(list)
    if (direct.length !== order.length || direct.some((x, i) => x !== list[order[i]])) fail('stepsInOrder of a stand-in differs from the list itself')
    return { list, order }
  })
  return {
    about: 'project.js#stepsInOrder of raw milestone lists (the bench\'s four first): list as stored, order the items\' indexes in the order it returns.',
    cases,
  }
}

/* ---- js-projects-completions --------------------------------------------------------- */

// Accounts whose entries change state by state, and sometimes the clock
// with them; each state's snapshot and the events since the last.
function completionsFixture(m, fail, { times = 1 } = {}) {
  const r = random(2703)
  const scenarios = []
  const start = new Date(2026, 9, 18, 20, 20)
  for (let s = 0; s < 14 * times; s++) {
    const daily = (target) => ({ type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: target, cadence: { frequency: 'daily' } })
    const t = []
    const add = (substrate, rkey, value) => {
      const tr = trackerOf(substrate, `${rkey}${s}`, value)
      t.push(tr)
      return tr
    }
    const water = add('number', 'water', { name: 'Water', inputMethod: 'counter', scale: 0, goal: daily(r.pick([3, 5, 8])) })
    const coffee = add('number', 'coffee', { name: 'Coffee', inputMethod: 'counter', scale: 0, goal: { type: 'limit', targetValue: 2, cadence: { frequency: 'daily' } } })
    const floss = add('number', 'floss', { name: 'Floss', inputMethod: 'toggle', scale: 0, goal: { type: 'streak', cadence: { frequency: 'daily' } } })
    const stretch = add('number', 'stretch', { name: 'Stretch', inputMethod: 'toggle', scale: 0 })
    const typeless = add('number', 'typeless', { name: 'Typeless', inputMethod: r.pick(['toggle', 'counter']), scale: 0, goal: r.pick([{ type: '' }, { type: 0 }, 'reach', { type: null }]) })
    const notes = add('list', 'notes', { name: 'Notes', inputMethod: 'note', goal: { type: 'reach', basis: 'count', aggregation: 'sum', targetValue: 2, cadence: { frequency: 'daily' } } })
    const archived = add('number', 'archived', { name: 'Old', inputMethod: 'toggle', scale: 0, archivedAt: '2026-09-01T00:00:00.000Z', goal: daily(1) })
    const manual = add('project', 'shed', { name: 'Shed', milestones: [{ id: 'a', done: true }, { id: 'b', done: r.chance(0.5) }] })
    const linked = add('project', 'kitchen', { name: 'Kitchen', milestones: [{ id: 'a', done: true }, { id: 'b', trackerUri: water.uri, weight: r.pick([1, 2]) }] })
    const waiting = add('project', 'deck', { name: 'Deck', milestones: [{ id: 'a', trackerUri: notes.uri }] })
    add('project', 'none', { name: 'Nothing', milestones: [] })
    // A URI listed twice: the snapshot keeps its first place and its last value.
    if (r.chance(0.5)) t.push({ ...trackerOf('number', `floss${s}`, { name: 'Floss again', inputMethod: r.pick(['toggle', 'value']), scale: 0, goal: daily(1) }), uri: floss.uri })
    if (r.chance(0.3)) t.reverse()

    // The entries, state by state.
    let now = new Date(start.getTime())
    const counts = { water: 0, coffee: 0, notes: 0 }
    const streakDays = { floss: r.int(0, 3), stretch: r.int(0, 8) }
    const states = []
    for (let k = 0; k < 6; k++) {
      if (k > 0) {
        if (r.chance(0.25)) {
          now = new Date(now.getTime())
          now.setDate(now.getDate() + 1)
          counts.water = 0
          counts.coffee = 0
          counts.notes = 0
        }
        counts.water += r.int(0, 4)
        counts.coffee += r.int(0, 2)
        counts.notes += r.int(0, 1)
        if (r.chance(0.6)) streakDays.floss += 1
        if (r.chance(0.5)) streakDays.stretch += r.int(1, 4)
        if (r.chance(0.15)) streakDays.floss = 0
      }
      const day = (n) => dayFrom(now, n)
      const run = (tr, n) => Array.from({ length: n }, (_, i) => entryOf(tr, { date: day(-i), value: 1 }))
      const byTracker = {
        [water.uri]: [entryOf(water, { date: day(0), value: counts.water })],
        [coffee.uri]: [entryOf(coffee, { date: day(0), value: counts.coffee })],
        [floss.uri]: run(floss, streakDays.floss),
        [stretch.uri]: run(stretch, streakDays.stretch),
        [notes.uri]: Array.from({ length: counts.notes }, () => entryOf(notes, { date: day(0), value: 1 })),
        [archived.uri]: [entryOf(archived, { date: day(0), value: 1 })],
        [typeless.uri]: run(typeless, r.int(0, 4)),
      }
      // Sometimes a list is not loaded yet: the linked project cannot tell.
      if (r.chance(0.15)) delete byTracker[notes.uri]
      if (r.chance(0.1)) delete byTracker[water.uri]
      void manual
      void linked
      void waiting
      states.push({ now, byTracker })
    }

    let prev = null
    const answers = states.map((st) => {
      const snap = pinned(st.now.getTime(), () => m.completions.completionSnapshot(t, st.byTracker))
      const events = m.completions.completionEvents(prev, snap, t)
      const fromEmpty = m.completions.completionEvents({ met: new Map(), streaks: new Map() }, snap, t)
      prev = snap
      return {
        now: st.now.getTime(),
        entries: Object.fromEntries(Object.entries(st.byTracker).map(([uri, list]) => [uri, list.map((e) => [e.value.date, e.value.value])])),
        met: [...snap.met.entries()],
        streaks: [...snap.streaks.entries()],
        events: events.map((e) => [e.kind, e.uri, e.milestone ?? null]),
        fromEmpty: fromEmpty.length,
        titles: events.map((e) => m.completions.completionTitle(e)),
      }
    })
    scenarios.push({ trackers: t.map(persisted), states: answers })
  }
  const titles = [null, {}, { kind: 'goal' }, { kind: 'project' }, { kind: 'streak', milestone: 7 }, { kind: 'streak' }, { kind: 'hologram' }].map((e) => [e?.kind ?? null, e?.milestone ?? null, m.completions.completionTitle(e)])
  return {
    about:
      'completions.js over accounts whose entries change, six states each; the clock is pinned to each state\'s now (sometimes a day on) while completionSnapshot runs. trackers: RepoRecord persisted form, in the order passed (a URI may be listed twice). Each state: entries, by tracker URI, as [date, value] (an entry list left out is not loaded); met and streaks, the snapshot\'s two Maps as [uri, value] in insertion order; events, completionEvents(the state before, or null for the first, this, trackers) as [kind, uri, milestone]; fromEmpty, how many events against an empty snapshot; titles, completionTitle of each event. titles (top level): completionTitle of hand-made events as [kind, milestone, title].',
    scenarios,
    titles,
  }
}

/* ---- js-projects-numbers --------------------------------------------------------- */

const NUMBERS = [
  null, 0, 14.1, 20, 5.9, 1250, 0.1 + 0.2, 71.4, 2.345, 1.005, 19.999, 1234.5, 7, -1.5, -0.04, 0.5, 2.5, 1.25, 0.125, 1e21, 1e-7,
  123456789.123, 1e15 + 0.3, 9.995, 99.95, 1000, 1000000, -1000, 0.0005, 1.0005, 2.0015, NaN, Infinity, -Infinity, 2 ** 53, 1e300,
]
const SCALES = [0, 1, 2, 3, 4, 6, 9, -1]

function numbersFixture(m, fail, { times = 1 } = {}) {
  const r = random(2704)
  const inputs = []
  for (const n of NUMBERS) for (const scale of SCALES) inputs.push([n, scale])
  // Stored figures read at their scale, as the readers hand them over.
  for (let i = 0; i < 160 * times; i++) {
    const scale = r.pick([0, 1, 2, 3])
    const magnitude = r.pick([10, 1000, 100000, 1e9])
    const stored = Math.round((r.next() - 0.3) * magnitude)
    inputs.push([stored / 10 ** scale, r.chance(0.8) ? scale : r.pick(SCALES)])
  }
  return {
    about: 'readings.js#fmtReal and #fmtShort: each case [n, scale, fmtReal(n, scale), fmtShort(n, scale)], n spelled as a number of the fixture (null is null).',
    cases: inputs.map(([n, scale]) => [num(n), scale, m.readings.fmtReal(n, scale), m.readings.fmtShort(n, scale)]),
  }
}

/* ---- registration -------------------------------------------------------------------- */

const LONDON_ZONE = 'Europe/London'
const FIXTURES = {
  'js-projects-steps': { run: stepsFixture, depth: 3 },
  'js-projects-order': { run: orderFixture },
  'js-projects-completions': { run: completionsFixture, depth: 3 },
  'js-projects-numbers': { run: numbersFixture },
  'js-projects-numbers-de': { run: numbersFixture, locale: 'de_DE' },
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
 * and runs the suites with TRACKERKIT_PROJECTS_FIXTURES naming that folder
 * (JSProjectsFixture.swift):
 *
 *   for (const name of names) fs.writeFileSync(`${dir}/${name}.json`, JSON.stringify(await build(name, { load, fail, times: 20 })))
 *
 * Run each with the TZ and LC_ALL its file is written in (`zoneOf`,
 * `localeOf`). `load` is import() of a path from the repo root and `fail`
 * throws.
 */
export const names = Object.keys(FIXTURES)
export const zoneOf = (name) => FIXTURES[name].zone || LONDON_ZONE
export const localeOf = (name) => FIXTURES[name].locale || 'en_US'
export function build(name, { load, fail, times = 1 }) {
  return run(name, load, fail, { times })
}
