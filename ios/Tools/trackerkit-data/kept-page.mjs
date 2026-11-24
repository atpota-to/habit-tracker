// F-kept-page (05 §2.5.1, §2.5.8, §2.16, §2.36, §5.5, §5.17, §5.18; build
// unit 2g, its second builder): what the web's own kept.js, ownRecords.js and
// the head of trackerPage.js (its lines 1 to 289) answer, for the Swift ports
// in Util/Trackers/Kept.swift, OwnRecords.swift and TrackerPage.swift to be
// held against.
//
//   js-kept-page-head.json            trackerPage.js's words: sourceName, inSpace and visibilityOf, goalRowWords
//                                     with latestPerDay, goalScopeOf and listWords of drawn trackers, askedIn
//                                     against drawn check-ins, foreignCopy, and the private lastDayWord
//   js-kept-page-states.json          missingState and ownRecordsState over every store state, and
//                                     remoteReadFailure over errors of every kind
//   js-kept-page-kept-<zone>.json     kept.js over drawn accounts: paceFor, keptOnDate with and without the
//                                     trackers a project links to, keptOn, weekSummary, ledgerDays and
//                                     ledgerRows, in London and Santiago (whose clocks skip and repeat midnight)
//   js-kept-page-singles.json         paceFor, keptOnDate and weekSummary of single trackers, on entries of
//                                     every kind (values that are text, dates that are no day)
//
// A project's linked steps are judged by the goal engine, which kept.js hands
// no moment, so its own clock decides there: every kept.js call runs with the
// clock pinned to the case's `now` (`pinned`), which the Swift port takes as
// `now`. project.js warns once per caller when a project is read without the
// trackers it links to; those warnings are held back here (KeptTests checks
// them by hand).
//
// `lastDayWord` is not exported: its source is cut out of trackerPage.js and
// run with the module's own imports (`lastDayWordOf`), so the answers are the
// JS's and a change to it shows here.
//
// Every case is on a list of awkward inputs or drawn from a seeded generator
// (mulberry32), so a second run writes the same bytes.
//
// How values are spelled. A number (`num`) is itself when it is a whole
// number JSON holds exactly, else the 16 hex digits of its bits, as a string.
// An instant is whole milliseconds since 1970. A tracker is in its persisted
// form ({ uri, rkey, substrate, value }, with `space` when it has one), an
// entry is { rkey, value }.
//
// A row is only ever an input the Swift ports are meant to answer as the JS
// does. Left out, as the Swift is narrower there on purpose:
// - a `scale` that is not a whole number from 0 to 6 (00 C-52: the port reads
//   `effectiveScale`, where the JS's `scale || 0` would use `"2"` as text);
// - a word looked up in a table that names a member of Object.prototype (a
//   frequency of `constructor`);
// - a foreignCopy step that is a non-empty string or list (the JS spreads it
//   into index keys);
// - a check-in that is not an object, and an error status that is not a
//   whole number;
// - an error whose kind stands for a failed fetch, a timeout, an abort or a
//   page that is not JSON and whose words also carry an `HTTP nnn` (the
//   Swift errors of those kinds have no words of their own);
// - an entry `value` that is not a number, null or absent on a tracker the
//   goal engine reads (one a project links to): 04 §6 question 6;
// - a day key for `lastDayWord` that V8 reads only by its fallback parser,
//   with a field of one digit (`2026-10-1`, which `shortDate` hands to
//   `new Date` and V8 reads as 1 October): `JSDate.parse` reads none of
//   those forms (01 §3.6), so Swift says `""`. A key no parse finds a day in
//   (`2026-10-32`, `garbage`) is in.

import fs from 'node:fs'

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

/* ---- the modules ----------------------------------------------------------- */

const EXPORTS = {
  'src/utils/kept.js': ['paceFor', 'keptOnDate', 'keptOn', 'weekSummary', 'ledgerDays', 'ledgerRows'],
  'src/utils/ownRecords.js': ['ownRecordsState'],
}
// trackerPage.js: the head is this unit's; the rest of it is unit 2k2's.
const HEAD = ['missingState', 'remoteReadFailure', 'sourceName', 'inSpace', 'visibilityOf', 'goalRowWords', 'askedIn', 'foreignCopy', 'listWords', 'latestPerDay', 'goalScopeOf', 'scopeWords']
const REST = ['heroModel', 'monthModel', 'shiftMonth', 'weekStats', 'rowWords', 'historyItems', 'mainAction']

// Every export is read by a builder below (or is 2k2's); a new one stops the
// run, so it cannot go unported unnoticed.
async function modules(load, fail) {
  const out = {}
  const files = { ...EXPORTS, 'src/utils/trackerPage.js': [...HEAD, ...REST] }
  for (const [file, known] of Object.entries(files)) {
    const module = await load(file)
    const added = Object.keys(module).filter((k) => !known.includes(k))
    const gone = known.filter((k) => !(k in module))
    if (added.length) fail(`${file} exports ${added.join(', ')}, which this exporter does not read: add it here, to the Swift port and to its suite`)
    if (gone.length) fail(`${file} no longer exports ${gone.join(', ')}`)
    out[file.replace(/^.*\/(\w+)\.js$/, '$1')] = module
  }
  out.dates = await load('src/utils/dates.js')
  out.lastDayWord = lastDayWordOf(out.dates, fail)
  return out
}

// trackerPage.js's private lastDayWord, cut out of the file and run with the
// imports it names. Stops when the function is no longer there as written.
function lastDayWordOf(dates, fail) {
  const source = fs.readFileSync(new URL('../../../src/utils/trackerPage.js', import.meta.url), 'utf8')
  const found = /\nfunction lastDayWord\(key, now\) \{\n[\s\S]*?\n\}\n/.exec(source)
  if (!found) fail('trackerPage.js has no `function lastDayWord(key, now) {` at the start of a line: read it again and port it')
  const body = found[0]
  const names = ['dayKey', 'parseDayKey', 'weekdayName', 'shortDate']
  const used = [...new Set(body.match(/\b[a-zA-Z]+(?=\()/g))].filter((n) => !['function', 'lastDayWord', 'Date', 'round', 'getDate', 'setDate'].includes(n))
  const strange = used.filter((n) => !names.includes(n))
  if (strange.length) fail(`lastDayWord now calls ${strange.join(', ')}: give it to the function here`)
  // eslint-disable-next-line no-new-func
  return new Function(...names, `${body}\nreturn lastDayWord`)(...names.map((n) => dates[n]))
}

/* ---- records ------------------------------------------------------------------ */

const DID = 'did:plc:test'
const uriOf = (substrate, rkey) => `at://${DID}/to.atpota.tracker.${substrate}/${rkey}`
const spaceUriOf = (substrate, rkey) => `at://${DID}/space/to.atpota.tracker.personal/self/${DID}/to.atpota.tracker.${substrate}/${rkey}`
const trackerOf = (substrate, rkey, value) => ({ substrate, uri: uriOf(substrate, rkey), rkey, value: { $type: `to.atpota.tracker.${substrate}`, ...value } })
let entrySeq = 0
// An entry holds only what the readers here look at (its `$type`, `tracker`
// and `trackerKind` are left out, to keep the files small).
const entryOf = (tracker, value) => ({ rkey: `e${++entrySeq}`, value })
const persisted = (t) => {
  const out = { uri: t.uri, rkey: t.rkey, substrate: t.substrate, value: t.value }
  if (t.space !== undefined) out.space = t.space
  return out
}
// A value with its undefined keys left out, as JSON writes it.
const clean = (o) => JSON.parse(JSON.stringify(o))

function dayFrom(now, n) {
  const d = new Date(now.getTime())
  d.setDate(d.getDate() + n)
  return keyOf(d)
}

/* ---- js-kept-page-head ---------------------------------------------------------- */

const COLLECTIONS = [
  'app.bsky.feed.post', 'fm.teal.alpha.feed.play', 'app.bsky.feed.like', 'app.bsky.feed.repost', 'app.bsky.graph.follow',
  ' app.bsky.feed.post ', '\tfm.teal.alpha.feed.play\n', ' app.bsky.feed.like ', 'APP.BSKY.FEED.POST', 'app.bsky.feed', 'app.bsky.feed.post.x',
  'com.example.counter', 'to.atpota.tracker.number', '', ' ', null,
]

const UNITS = [undefined, '', 'km', 'glasses', 'kg', 'h', 'L', 5, 'pages read']
const FREQUENCIES = ['daily', 'daily', 'weekly', 'weekly', 'monthly', 'yearly', 'fortnightly', '', null, 7, undefined]
const PERIODS = [undefined, undefined, 'day', 'week', 'month', 'year', 'all', '', null]
const SCOPES = [undefined, undefined, 'current', 'current', 'overall', '', null, 'CURRENT']
const AGGREGATIONS = [undefined, 'sum', 'sum', 'latest', 'mean', 'median', '', null, 0]
const DIRECTIONS = [undefined, undefined, 'increase', 'decrease', 'decrease', 'down', null]
const TYPES = ['reach', 'reach', 'reach', 'limit', 'range', 'streak', 'none', 'leftover', 'nulltype', 'hologram']

function drawCadence(r) {
  if (r.chance(0.25)) return undefined
  if (r.chance(0.05)) return r.pick(['daily', 5, []])
  const c = {}
  const f = r.pick(FREQUENCIES)
  if (f !== undefined) c.frequency = f
  const times = r.pick([undefined, undefined, 1, 2, 3, 0, '2', 1.5, null])
  if (times !== undefined) c.timesPerPeriod = times
  return c
}

// A goal of every kind, with figures stored at `scale` (seconds for time).
function drawGoal(r, substrate, scale) {
  const type = r.pick(TYPES)
  if (type === 'none') return undefined
  if (type === 'leftover') return {}
  if (type === 'nulltype') return { type: null, targetValue: 5 }
  const big = substrate === 'time' ? r.pick([600, 1800, 3600, 5400, 10800, 36000]) : r.pick([1, 2, 3, 5, 8, 10, 20, 70, 200, 700, 1250, 4000]) * 10 ** r.int(0, scale)
  const figure = () => r.pick([big, big, big, 0, null, undefined, String(big), -big])
  const set = (g, k, v) => {
    if (v !== undefined) g[k] = v
    return g
  }
  const g = { type }
  if (type === 'hologram') return set(g, 'targetValue', figure())
  if (type === 'reach') {
    set(g, 'aggregation', r.pick(AGGREGATIONS))
    set(g, 'basis', substrate === 'dataset' ? r.pick(['count', 'count', 'value', 'field', undefined]) : r.pick([undefined, undefined, 'value', 'count']))
    set(g, 'direction', r.pick(DIRECTIONS))
    set(g, 'targetValue', figure())
    set(g, 'cadence', drawCadence(r))
    set(g, 'period', r.pick(PERIODS))
    set(g, 'scope', r.pick(SCOPES))
    if (r.chance(0.2)) g.startValue = r.pick([0, big * 2])
    return g
  }
  if (type === 'limit') {
    set(g, 'targetValue', figure())
    set(g, 'direction', r.pick(DIRECTIONS))
    return set(g, 'cadence', drawCadence(r))
  }
  if (type === 'range') {
    set(g, 'min', r.pick([big, Math.round(big / 2), 0, null, undefined]))
    return set(g, 'max', r.pick([big * 2, big, null, undefined, '30']))
  }
  return set(g, 'cadence', drawCadence(r))
}

const INPUTS = {
  number: ['toggle', 'counter', 'value', 'value', 'rating', undefined, 'timer'],
  time: ['clock', undefined],
  list: ['note', 'composer', 'choice', undefined, ''],
  dataset: ['form'],
  game: ['scorecard'],
  project: [undefined],
}
const SUBSTRATES = ['number', 'number', 'number', 'time', 'list', 'dataset', 'game', 'project']

function drawTrackerValue(r, substrate, i) {
  const v = { name: r.pick(['Run', 'Water', 'Weight', 'Mood', 'Reading', 'Garden log', 'Strength', 'Darts', 'Shed', '', `T${i}`]) }
  const input = r.pick(INPUTS[substrate])
  if (input !== undefined) v.inputMethod = input
  const scale = substrate === 'number' && input !== 'rating' ? r.pick([0, 0, 1, 1, 2, 3]) : 0
  if (substrate === 'number') {
    if (r.chance(0.9)) v.scale = scale
    const unit = r.pick(UNITS)
    if (unit !== undefined) v.unit = unit
    if (input === 'rating') v.rating = r.pick([{ min: 1, max: 5 }, { min: 1, max: 5, labels: ['Low', 'Meh', 'Fine', 'Good', 'Great'] }, { min: 0, max: 4, labels: ['', 'One', 5, null] }, { max: 3, labels: ['A', 'B', 'C'] }, { min: '2', max: 6, labels: ['two', 'three'] }])
  }
  if (substrate === 'time' && r.chance(0.3)) v.unit = 'should be read as nothing'
  if (substrate === 'dataset') v.fields = [{ key: 'reps', label: 'Reps', type: 'number' }, { key: 'weight', label: 'Weight', type: 'number', unit: 'kg' }]
  if (substrate === 'game') v.format = r.pick(['solo', 'versus'])
  const goal = substrate === 'project' ? r.pick([undefined, { type: 'reach', targetValue: 1 }, {}]) : drawGoal(r, substrate, scale)
  if (goal !== undefined) v.goal = goal
  if (r.chance(0.08)) v.goal = r.pick(['reach', 5, [], null])
  return v
}

function headFixture(m, fail, { times = 1 } = {}) {
  const r = random(3401)
  const tp = m.trackerPage

  // sourceName
  const sources = COLLECTIONS.map((c) => [c, tp.sourceName(c)])

  // inSpace and visibilityOf
  const visibility = []
  const VIS = [undefined, 'public', 'unlisted', 'PUBLIC', null, true, '']
  for (const vis of VIS) {
    for (const where of ['public', 'space uri', 'space field', 'empty field', 'both']) {
      const t = { substrate: 'number', rkey: `v${visibility.length}`, value: { name: 'V' } }
      if (vis !== undefined) t.value.visibility = vis
      t.uri = where === 'space uri' || where === 'both' ? spaceUriOf('number', t.rkey) : uriOf('number', t.rkey)
      if (where === 'space field' || where === 'both') t.space = 'at://did:plc:test/space/to.atpota.tracker.personal/self'
      if (where === 'empty field') t.space = ''
      const w = tp.visibilityOf(t)
      visibility.push({ tracker: persisted(t), inSpace: tp.inSpace(t), kind: w.kind, word: w.word })
    }
  }

  // goalRowWords, latestPerDay, goalScopeOf and listWords of trackers.
  const fixed = [
    // check-trackers' and check-spaces' trackers (05 §5.5).
    trackerOf('number', 'run', { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, goal: { type: 'reach', basis: 'value', aggregation: 'sum', targetValue: 200, cadence: { frequency: 'weekly' } } }),
    trackerOf('number', 'water', { name: 'Water', inputMethod: 'counter', unit: 'glasses', scale: 0, goal: { type: 'reach', aggregation: 'latest', direction: 'increase', targetValue: 8, cadence: { frequency: 'daily' } } }),
    trackerOf('number', 'glasses', { name: 'Water', inputMethod: 'counter', unit: 'glasses', scale: 0, goal: { type: 'reach', aggregation: 'latest', targetValue: 8, cadence: { frequency: 'daily' } } }),
    trackerOf('number', 'mood', { name: 'Mood', inputMethod: 'rating', scale: 0 }),
    trackerOf('project', 'kitchen', { name: 'Kitchen reno', milestones: [] }),
    trackerOf('number', 'scale', { name: 'Scale', inputMethod: 'value', unit: 'kg', scale: 1, goal: { type: 'reach', basis: 'value', aggregation: 'latest', direction: 'decrease', targetValue: 700 } }),
    trackerOf('number', 'scale-daily', { name: 'Scale', inputMethod: 'value', unit: 'kg', scale: 1, goal: { type: 'reach', basis: 'value', aggregation: 'latest', direction: 'decrease', targetValue: 700, cadence: { frequency: 'daily' } } }),
    trackerOf('number', 'scale-day', { name: 'Scale', inputMethod: 'value', unit: 'kg', scale: 1, goal: { type: 'reach', basis: 'value', aggregation: 'latest', direction: 'decrease', targetValue: 700, period: 'day', scope: 'current' } }),
    trackerOf('number', 'scale-both', { name: 'Scale', inputMethod: 'value', unit: 'kg', scale: 1, goal: { type: 'reach', basis: 'value', aggregation: 'latest', direction: 'decrease', targetValue: 700, cadence: { frequency: 'daily' }, period: 'day' } }),
    trackerOf('number', 'crew', { name: 'Crew km', inputMethod: 'value', unit: 'km', scale: 1, goal: { type: 'reach', aggregation: 'sum', targetValue: 4000 } }),
    trackerOf('number', 'crew-week', { name: 'Crew km', inputMethod: 'value', unit: 'km', scale: 1, goal: { type: 'reach', aggregation: 'sum', targetValue: 200, period: 'week', scope: 'current' } }),
    trackerOf('number', 'crew-day', { name: 'Crew km', inputMethod: 'value', unit: 'km', scale: 1, goal: { type: 'reach', aggregation: 'sum', targetValue: 80, cadence: { frequency: 'daily' } } }),
    trackerOf('time', 'reading', { name: 'Reading', inputMethod: 'clock', goal: { type: 'reach', aggregation: 'sum', targetValue: 1800, cadence: { frequency: 'daily' } } }),
    trackerOf('list', 'sky', { name: 'Sky', inputMethod: 'choice', vocabulary: ['Clear', 'Cloudy'] }),
    trackerOf('number', 'ss', { name: 'Steps', inputMethod: 'counter', unit: 'ßteps', goal: { type: 'streak', cadence: { frequency: 'daily' } } }),
  ]
  const goals = []
  const goalRow = (t) => {
    const g = t.value?.goal ?? null
    const goal = g && typeof g === 'object' && !Array.isArray(g) ? g : null
    const lw = tp.listWords(t)
    goals.push({
      tracker: persisted(t),
      row: tp.goalRowWords(t),
      latestPerDay: tp.latestPerDay(goal),
      scope: tp.goalScopeOf(goal),
      words: tp.scopeWords(tp.goalScopeOf(goal)),
      list: [lw.one, lw.many, lw.none],
    })
  }
  fixed.forEach(goalRow)
  for (let i = 0; i < 260 * times; i++) {
    const substrate = r.pick(SUBSTRATES)
    goalRow(trackerOf(substrate, `g${i}`, drawTrackerValue(r, substrate, i)))
  }
  // Goals alone, as the head, the tile and the log sheet hand them over.
  const bare = [null, {}, { aggregation: 'latest' }, { cadence: 'daily' }, { cadence: { frequency: 'daily' }, direction: 'decrease' }]
  for (let i = 0; i < 60 * times; i++) bare.push(drawGoal(r, 'number', 1) ?? {})
  const goalsAlone = bare.map((g) => [g, tp.latestPerDay(g), tp.goalScopeOf(g)])

  // askedIn: trackers against drawn check-ins.
  const subjects = [
    trackerOf('number', 'asked', { name: 'Run', inputMethod: 'value' }),
    trackerOf('list', 'asked-list', { name: 'Notes', inputMethod: 'note' }),
    trackerOf('number', 'posts', { name: 'Posts', inputMethod: 'counter', connection: { collection: 'app.bsky.feed.post', metric: 'count' } }),
    trackerOf('list', 'stray', { name: 'Stray', inputMethod: 'note', connection: { collection: 'app.bsky.feed.post' } }),
    trackerOf('number', 'blank-conn', { name: 'Blank', inputMethod: 'value', connection: { collection: '' } }),
    { ...trackerOf('number', 'private', { name: 'Private' }), uri: spaceUriOf('number', 'private') },
    { ...trackerOf('number', 'fielded', { name: 'Fielded' }), space: 'at://did:plc:test/space/to.atpota.tracker.personal/self' },
  ]
  const NAMES = ['Morning', 'Evening', 'Evening check-in', 'Evening Check-In', ' Lunch checkin ', 'check-in', 'Check-in', 'CHECKIN', 'Check in', 'Mood  CHECK-IN', 'Night\tcheck-in', 'Recheck-in', 'Checks', 'check-in check-in', 'Mood check-in ', 'Weekend check--in', 'ﬁnal check-in', '', null, 5, undefined]
  const IDS = ['morning', 'evening', 'x', 'y', 'z', '', 0, 5, null, undefined]
  const PAUSED = [undefined, undefined, undefined, true, true, false, 'true', 1, null]
  const asked = []
  const askedFixed = [
    { t: 0, checkins: [{ id: 'm', name: 'Mood', trackers: [subjects[0].uri], paused: true }] },
    { t: 0, checkins: [{ id: 'x', name: 'Morning check-in', trackers: [subjects[0].uri] }] },
    { t: 0, checkins: [{ id: 'x', name: 'Morning', trackers: [subjects[0].uri] }, { id: 'y', name: 'Evening', trackers: [subjects[0].uri] }] },
    { t: 0, checkins: [] },
    { t: 2, checkins: [{ id: 'x', name: 'Morning', trackers: [subjects[2].uri] }] },
    { t: 5, checkins: [] },
  ]
  const askOne = ({ t, checkins }) => {
    const a = tp.askedIn(subjects[t], checkins)
    asked.push({ tracker: t, checkins: clean(checkins), list: a.list.map((c) => [String(c.id), c.name, c.paused]), words: a.words, href: a.href == null ? null : String(a.href), never: a.never })
  }
  askedFixed.forEach(askOne)
  for (let i = 0; i < 150 * times; i++) {
    const t = r.int(0, subjects.length - 1)
    const checkins = Array.from({ length: r.pick([0, 1, 1, 2, 2, 2, 3, 4, 5]) }, () => {
      const c = {}
      const id = r.pick(IDS)
      if (id !== undefined) c.id = id
      const name = r.pick(NAMES)
      if (name !== undefined) c.name = name
      const listed = r.chance(0.75)
      if (r.chance(0.92)) {
        const others = [uriOf('number', 'other'), 5, null, subjects[(t + 1) % subjects.length].uri]
        const list = r.chance(0.5) ? [r.pick(others)] : []
        if (listed) list.splice(r.int(0, list.length), 0, subjects[t].uri)
        c.trackers = list
      } else {
        c.trackers = r.pick([subjects[t].uri, null, { 0: subjects[t].uri }])
      }
      const paused = r.pick(PAUSED)
      if (paused !== undefined) c.paused = paused
      return c
    })
    askOne({ t, checkins })
  }

  // foreignCopy
  const copies = []
  const STEP = () =>
    r.pick([
      { id: 'a', title: 'Step', trackerUri: uriOf('number', 'theirs'), done: true, doneAt: '2026-10-01T09:00:00.000Z' },
      { id: 'b', title: 'Plain', done: true },
      { id: 'c', title: 'Open', order: 2, weight: 3 },
      { id: 'd', trackerUri: '', done: false, doneAt: null },
      {},
      null,
      5,
      true,
      0,
      '',
      [],
    ])
  const copyCases = [
    { name: 'X', share: { enabled: true, every: 1 }, engagement: 'mutuals', milestones: [{ id: 'a', title: 'Step', trackerUri: 'at://did:plc:o/to.atpota.tracker.number/1', done: true }] },
    null,
    {},
    { name: 'No steps', share: null, engagement: undefined, visibility: 'public', createdAt: '2026-01-01T00:00:00.000Z' },
    { name: 'Steps not a list', milestones: 'some' },
    { name: 'Steps an object', milestones: { 0: { done: true } } },
  ]
  for (let i = 0; i < 40 * times; i++) {
    const v = { name: `C${i}` }
    if (r.chance(0.6)) v.share = r.pick([{ enabled: true, every: 3 }, null, false, 'yes'])
    if (r.chance(0.6)) v.engagement = r.pick(['everyone', 'mutuals', 'nobody', null])
    if (r.chance(0.8)) v.milestones = Array.from({ length: r.int(0, 5) }, STEP)
    if (r.chance(0.3)) v.goal = { type: 'reach', targetValue: 1 }
    copyCases.push(v)
  }
  for (const c of copyCases) copies.push([c === null ? null : clean(c), clean(tp.foreignCopy(c))])

  // listWords by input method alone.
  const lists = ['note', 'composer', 'choice', '', null, 5, 'CHOICE', 'form', 'value', undefined].map((input) => {
    const t = { substrate: 'list', uri: uriOf('list', 'l'), rkey: 'l', value: input === undefined ? {} : { inputMethod: input } }
    const w = tp.listWords(t)
    return [input === undefined ? '(absent)' : input, w.one, w.many, w.none]
  })

  // lastDayWord: keys around `now`, at moments near both changes of clocks.
  const days = []
  const NOWS = [new Date(2026, 9, 18, 20, 20), new Date(2026, 9, 25, 0, 30), new Date(2026, 9, 26, 23, 59), new Date(2026, 2, 29, 3, 0), new Date(2026, 2, 30, 0, 0), new Date(2027, 0, 3, 12, 0)]
  for (const now of NOWS) {
    const keys = [...Array.from({ length: 13 }, (_, i) => dayFrom(now, 2 - i)), dayFrom(now, 30), dayFrom(now, -40), dayFrom(now, -400)]
    keys.push('', null, '2026-13-01', '2026-10-32', '2026-00-10', '2026-02-30', 'garbage', '20261001')
    for (const key of keys) days.push([now.getTime(), key, m.lastDayWord(key, now)])
  }
  for (const [, key] of days) if (key !== null && typeof key !== 'string') fail('a lastDayWord key is a string or null')

  return {
    about:
      "trackerPage.js's head in London, en-US. sources: [collection, sourceName]. visibility: a tracker (persisted form), inSpace, visibilityOf's kind and word. goals: a tracker, goalRowWords, latestPerDay, goalScopeOf and scopeWords of its goal (the goal when it is an object, else null), listWords as [one, many, none]. goalsAlone: [goal, latestPerDay, goalScopeOf]. subjects: the trackers askedIn is asked about; asked: the subject's index, the check-ins, and askedIn's list as [String(id), name, paused], words, href (String(href) or null), never. copies: [record value or null, foreignCopy]. lists: [inputMethod or '(absent)', one, many, none] of a list tracker. days: [now in ms, key, lastDayWord(key, now)], the function cut from the module's source.",
    sources,
    visibility,
    goals,
    goalsAlone,
    subjects: subjects.map(persisted),
    asked,
    copies,
    lists,
    days,
  }
}

/* ---- js-kept-page-states --------------------------------------------------------- */

function statesFixture(m, fail) {
  const tp = m.trackerPage
  const store = []
  const STATUS = [undefined, 'idle', 'loading', 'ready', 'error']
  const STAMPS = [undefined, null, 4, 1792353600000]
  const ONLINE = [true, false, undefined, null]
  for (const status of STATUS) {
    for (const loadedAt of STAMPS) {
      for (const settledAt of STAMPS) {
        for (const online of ONLINE) {
          const facts = {}
          if (status !== undefined) facts.status = status
          if (loadedAt !== undefined) facts.loadedAt = loadedAt
          if (settledAt !== undefined) facts.settledAt = settledAt
          store.push([status ?? null, loadedAt ?? null, settledAt ?? null, online === undefined ? '(absent)' : online, tp.missingState(facts, online), m.ownRecords.ownRecordsState(facts, online)])
        }
      }
    }
  }
  // No store at all.
  const none = [tp.missingState(), tp.missingState(undefined, true), m.ownRecords.ownRecordsState(), m.ownRecords.ownRecordsState(undefined, false)]

  // remoteReadFailure. `kind` is what the Swift side builds: `status` an
  // error with a status and words (XRPCError or HTTPStatusError), `words` an
  // error with words alone, `fetch`, `timeout`, `abort`, `syntax` the errors
  // that stand for the JS's TypeError, TimeoutError, AbortError and
  // SyntaxError.
  const MESSAGES = [
    '', 'oops', 'getRecord 404', 'HTTP 404', 'HTTP 410', 'HTTP 400', 'HTTP 503', 'HTTP 502', 'HTTP 408', 'HTTP 429', 'HTTP 200', 'HTTP 302', 'HTTP 499', 'HTTP 999', 'HTTP 000',
    'PLC directory lookup failed: HTTP 404', 'PLC directory lookup failed: HTTP 410', 'PLC directory lookup failed: HTTP 503',
    'Failed to resolve handle old.example.com: HTTP 400', 'Unsupported DID method: did:key:z6Mk', 'No PDS endpoint found for did:plc:x (did:plc:x)',
    'HTTP 4040', 'HTTP 404x', 'HTTP 404_', 'HTTP 404-', 'HTTP 404é', 'HTTP 404.', 'HTTP 404\n', 'oops HTTP 200', 'xHTTP 502', 'HTTP 4040 then HTTP 503', 'HTTP 000 then HTTP 503',
    'HTTP  404', 'http 404', 'HTTP 40', 'HTTP 4 04', 'HTTPS 404', 'HTTP 5021', 'HTTP 5O3', 'HTTP\t404', 'HTTP 503HTTP 404', 'ÄHTTP 429', 'HTTP 404 HTTP 503',
  ]
  const STATUSES = [undefined, 0, 400, 404, 410, 408, 429, 500, 502, 503, 599, 200, 302, 499, 600, 1, -1]
  const remote = []
  const named = (name, message) => Object.assign(new Error(message), { name })
  for (const status of STATUSES) {
    for (const message of MESSAGES) {
      const e = status === undefined ? new Error(message) : Object.assign(new Error(message), { status })
      remote.push(['status', status ?? null, message, tp.remoteReadFailure(e)])
    }
  }
  const pattern = /HTTP (\d{3})\b/
  for (const message of MESSAGES) {
    if (pattern.test(message)) continue
    remote.push(['fetch', null, message, tp.remoteReadFailure(new TypeError(message))])
    remote.push(['syntax', null, message, tp.remoteReadFailure(new SyntaxError(message))])
    remote.push(['abort', null, message, tp.remoteReadFailure(named('AbortError', message))])
    remote.push(['timeout', null, message, tp.remoteReadFailure(named('TimeoutError', message))])
  }
  // The shapes 05 §5.5 names, for the record: these never reach the Swift
  // side as they are (an error there is a typed value).
  const shapes = [null, undefined, {}, { status: '404' }, { status: 0, message: 'HTTP 502' }, { status: 502 }, { status: 400 }, { message: 'oops HTTP 200' }].map((e) => [e === undefined ? '(undefined)' : e, tp.remoteReadFailure(e)])

  return {
    about:
      'missingState and ownRecordsState of every store state: store, [status, loadedAt, settledAt, online, missingState, ownRecordsState] (null for a key left out; online \'(absent)\' when not passed). none: missingState(), missingState(undefined, true), ownRecordsState(), ownRecordsState(undefined, false). remote: [kind, status, message, remoteReadFailure]: kind `status` is an Error with those words and (unless null) that status; `fetch`, `syntax`, `abort` and `timeout` are a TypeError, a SyntaxError, and Errors named AbortError and TimeoutError, with words carrying no HTTP status. shapes: [the value thrown, remoteReadFailure] of the plain values 05 §5.5 names.',
    store,
    none,
    remote,
    shapes,
  }
}

/* ---- js-kept-page-kept-<zone> ------------------------------------------------------ */

// The changes of offset the zone had from 2024 to 2029, so a test can tell a
// rule that is wrong from a time zone database that is not Node's (as
// js-core-date-<zone>.json does).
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
      // 0 - x, not -x: UTC itself would come out as -0, which JSON cannot hold.
      first: 0 - new Date(Date.UTC(OFFSETS_FROM, 0, 1)).getTimezoneOffset(),
      changes: transitions(OFFSETS_FROM, OFFSETS_TO),
    },
  }
}

// One account: trackers of every substrate with drawn goals, their entries
// over the weeks around `now`, projects linking to them.
function drawAccount(r, a, now) {
  const trackers = []
  const entries = {}
  const count = r.int(5, 9)
  for (let i = 0; i < count; i++) {
    const substrate = r.pick(['number', 'number', 'number', 'time', 'list', 'dataset', 'game'])
    const t = trackerOf(substrate, `a${a}t${i}`, drawTrackerValue(r, substrate, i))
    if (r.chance(0.08)) t.value.archivedAt = '2026-09-01T00:00:00.000Z'
    if (r.chance(0.2)) t.value.color = r.pick(['brick', 'moss', 'slate', ''])
    trackers.push(t)
    entries[t.uri] = drawEntries(r, t, now, { linkable: true })
  }
  // Projects: steps ticked by hand and linked to the account's trackers.
  const projects = r.int(0, 2)
  for (let p = 0; p < projects; p++) {
    const uris = trackers.map((t) => t.uri).concat([uriOf('number', 'gone-for-good')])
    const milestones = Array.from({ length: r.int(0, 4) }, (_, k) => {
      const s = { id: `s${k}`, title: `Step ${k}` }
      if (r.chance(0.5)) s.done = r.pick([true, false, 1])
      if (r.chance(0.45)) s.trackerUri = r.pick(uris)
      return s
    })
    const v = { name: `Project ${p}`, milestones }
    const goal = r.pick([{ type: 'reach', targetValue: 1 }, { type: 'reach', targetValue: 1 }, undefined, {}])
    if (goal !== undefined) v.goal = goal
    trackers.push(trackerOf('project', `a${a}p${p}`, v))
  }
  if (r.chance(0.3)) trackers.reverse()
  return { trackers, entries }
}

// A tracker's entries over the days around `now`. `linkable`: the goal
// engine may read them (a project links to it), so a number's value is a
// number, null or absent.
function drawEntries(r, t, now, { linkable }) {
  const out = []
  const s = t.substrate
  const scale = typeof t.value.scale === 'number' ? t.value.scale : 0
  const target = typeof t.value.goal?.targetValue === 'number' && t.value.goal.targetValue > 0 ? t.value.goal.targetValue : 10 ** scale * 8
  const density = r.pick([0.25, 0.5, 0.75, 0.95, 1])
  for (let n = -16; n <= 2; n++) {
    if (!r.chance(density)) continue
    let date = dayFrom(now, n)
    // A date the goal engine never reads (05 §2.0.6): only where it reads none.
    if (!linkable && r.chance(0.04)) date = r.pick(['2026-10-1', '', 5])
    const many = s === 'number' ? (r.chance(0.08) ? 2 : 1) : r.pick([1, 1, 1, 2, 3])
    for (let k = 0; k < many; k++) {
      const v = { date }
      if (s === 'number') {
        const input = t.value.inputMethod
        let value = input === 'toggle' ? r.pick([1, 1, 1, 0]) : input === 'rating' ? r.int(0, 6) : Math.round(target * r.pick([0, 0.3, 0.6, 0.9, 1, 1, 1.2, 2]))
        if (r.chance(0.05)) value = r.pick(linkable ? [null, undefined, -value || 0] : [null, undefined, String(value), 'x', '', -value || 0])
        if (value !== undefined) v.value = value
      } else if (s === 'time') {
        const value = r.pick([300, 900, 1800, 2400, 3600, 3960, 5400, 0])
        if (!r.chance(0.04)) v.value = value
      } else if (s === 'list') {
        v.value = 1
      } else if (s === 'dataset') {
        v.fields = [{ key: 'reps', value: r.int(1, 12) }]
      } else if (s === 'game') {
        const result = r.pick(['win', 'win', 'loss', 'draw', undefined])
        if (result !== undefined) v.result = result
      }
      out.push(entryOf(t, v))
    }
  }
  if (r.chance(0.15)) out.reverse()
  return out
}

const MARK = { true: '1', false: '0', null: '-' }

function keptAnswers(m, fail, { trackers, entries, now, window, ctx }) {
  const kept = m.kept
  const at = now.getTime()
  const keys = []
  for (let d = new Date(window.start.getTime()); d < window.end; d.setDate(d.getDate() + 1)) keys.push(keyOf(d))
  const around = [dayFrom(now, -9), ...keys, dayFrom(now, 1), dayFrom(now, 3)]
  const perTracker = trackers.map((t) => {
    const es = entries[t.uri] || []
    const withCtx = around.map((k) => MARK[pinned(at, () => quiet(() => kept.keptOnDate(t, es, k, now, ctx)))]).join('')
    const bare = around.map((k) => MARK[pinned(at, () => quiet(() => kept.keptOnDate(t, es, k, now)))]).join('')
    return {
      uri: t.uri,
      pace: num(kept.paceFor(t)),
      kept: withCtx,
      bare,
      week: pinned(at, () => quiet(() => kept.weekSummary(t, es, { window, now, ctx }))),
      weekBare: pinned(at, () => quiet(() => kept.weekSummary(t, es, { window, now }))),
    }
  })
  const keptOn = around.map((k) => {
    const c = pinned(at, () => quiet(() => kept.keptOn(trackers, entries, k, now)))
    return [c.kept, c.total]
  })
  const days = pinned(at, () => quiet(() => kept.ledgerDays(trackers, entries, { window, now }))).map((d) => [d.key, d.label, d.today, d.future, d.kept, d.total, d.text])
  const rows = pinned(at, () => quiet(() => kept.ledgerRows(trackers, entries, { window, now }))).map((row) => {
    if (row.id !== row.trackerUri) fail('a ledger row\'s id is its tracker\'s URI')
    return {
      uri: row.trackerUri,
      name: row.name,
      label: row.label,
      week: row.week,
      cells: row.cells.map((c) => {
        if (c.id !== `${row.trackerUri}:${c.date}`) fail('a ledger cell\'s id is the URI and the day')
        return [c.date, c.mark, c.figure, c.text, c.sr, c.blank, c.future, c.today, c.aria]
      }),
    }
  })
  return { around, perTracker, keptOn, days, rows }
}

const KEPT_ZONES = {
  london: { zone: 'Europe/London', seed: 3411, nows: () => [new Date(2026, 9, 18, 20, 12), new Date(2026, 9, 25, 0, 30), new Date(2026, 9, 26, 7, 0), new Date(2026, 2, 29, 23, 0), new Date(2026, 8, 19, 14, 32), new Date(2026, 11, 31, 23, 59), new Date(2027, 0, 4, 0, 0)] },
  santiago: { zone: 'America/Santiago', seed: 3412, nows: () => [new Date(2026, 8, 6, 12, 0), new Date(2026, 8, 8, 0, 30), new Date(2026, 3, 5, 9, 0), new Date(2026, 3, 4, 23, 30), new Date(2026, 9, 18, 20, 20)] },
}

function keptFixture(m, fail, zoneName, { times = 1 } = {}) {
  const { seed, nows } = KEPT_ZONES[zoneName]
  const r = random(seed)
  const accounts = []
  const moments = nows()
  const n = (zoneName === 'london' ? 14 : 7) * times
  for (let a = 0; a < n; a++) {
    const now = moments[a % moments.length]
    const { trackers, entries } = drawAccount(r, a, now)
    // The window: the week of `now` or of a week near it, or a span that
    // starts at no midnight.
    let window
    const shape = r.pick(['week', 'week', 'week', 'last week', 'next week', 'span'])
    if (shape === 'span') {
      const start = new Date(now.getTime())
      start.setDate(start.getDate() - r.int(1, 6))
      start.setHours(r.pick([0, 9, 15, 23]), r.pick([0, 30]), 0, 0)
      const end = new Date(start.getTime() + r.int(1, 9) * 864e5 + r.pick([0, -3600e3, 3600e3, 1]))
      window = { start, end }
    } else {
      const anchor = new Date(now.getTime())
      anchor.setDate(anchor.getDate() + (shape === 'last week' ? -7 : shape === 'next week' ? 7 : 0))
      window = m.dates.weekWindow(anchor, now)
    }
    // The context a reader hands over: these trackers, or some left out.
    const dropped = trackers.filter(() => r.chance(0.12)).map((t) => t.uri)
    const ctx = { trackers: trackers.filter((t) => !dropped.includes(t.uri)), entriesByTracker: entries }
    const answers = keptAnswers(m, fail, { trackers, entries, now, window, ctx })
    accounts.push({
      now: now.getTime(),
      window: [window.start.getTime(), window.end.getTime()],
      dropped,
      trackers: trackers.map(persisted),
      entries,
      ...answers,
    })
  }

  return {
    ...zoneBlock(KEPT_ZONES[zoneName].zone),
    about: `kept.js in ${KEPT_ZONES[zoneName].zone}, en-US, each call with the clock pinned to its now. zone, tz and offsets: the zone, Node's time zone database and the zone's changes of offset from ${OFFSETS_FROM} to ${OFFSETS_TO} (as in js-core-date-<zone>.json). accounts: now (ms); window [start, end] in ms (a Monday-to-Sunday week, or a span from no midnight); dropped, the URIs of trackers left out of ctx; trackers (persisted form, in the order passed); entries by tracker URI; around, the day keys asked about (a day before the window, the window's days, two after); perTracker: uri, pace (paceFor), kept and bare (keptOnDate of each day of around with ctx and without, as 1, 0 or - for null), week and weekBare (weekSummary with ctx and without); keptOn, [kept, total] for each day of around; days, ledgerDays as [key, label, today, future, kept, total, text]; rows, ledgerRows (no ctx) as { uri, name, label, week, cells: [date, mark, figure, text, sr, blank, future, today, aria] } (a row's id is its URI, a cell's the URI and the day).`,
    accounts,
  }
}

// Single trackers, for paceFor and keptOnDate: every goal and input, on
// entries of every kind (values that are text, dates that are no day).
function singlesFixture(m, fail, { times = 1 } = {}) {
  const r = random(3413)
  const singles = []
  const now = new Date(2026, 9, 18, 20, 12)
  const window = m.dates.weekWindow(now, now)
  const keys = Array.from({ length: 8 }, (_, k) => dayFrom(now, k - 6))
  for (let i = 0; i < 200 * times; i++) {
    const substrate = r.pick(['number', 'number', 'number', 'number', 'time', 'list', 'dataset', 'game'])
    const t = trackerOf(substrate, `s${i}`, drawTrackerValue(r, substrate, i))
    const es = drawEntries(r, t, now, { linkable: false }).filter((e) => typeof e.value.date !== 'string' || e.value.date === '' || e.value.date >= dayFrom(now, -6))
    singles.push({
      tracker: persisted(t),
      entries: es,
      pace: num(m.kept.paceFor(t)),
      kept: keys.map((k) => MARK[pinned(now.getTime(), () => m.kept.keptOnDate(t, es, k, now))]).join(''),
      week: pinned(now.getTime(), () => m.kept.weekSummary(t, es, { window, now })),
    })
  }
  return {
    about: `kept.js over single trackers in London, en-US, at now (${now.toISOString()}), the clock pinned to it: a tracker (persisted form) and its entries, pace (paceFor), kept (keptOnDate of the eight days from six before now, no ctx, as 1, 0 or - for null), week (weekSummary of the week of now, no ctx).`,
    now: now.getTime(),
    keys,
    singles,
  }
}

/* ---- registration -------------------------------------------------------------------- */

const LONDON_ZONE = 'Europe/London'
const FIXTURES = {
  'js-kept-page-head': { run: headFixture },
  'js-kept-page-states': { run: statesFixture },
  'js-kept-page-kept-london': { run: (m, fail, more) => keptFixture(m, fail, 'london', more), depth: 3 },
  'js-kept-page-kept-santiago': { run: (m, fail, more) => keptFixture(m, fail, 'santiago', more), zone: 'America/Santiago', depth: 3 },
  'js-kept-page-singles': { run: singlesFixture },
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
 * and runs the suites with TRACKERKIT_KEPT_PAGE_FIXTURES naming that folder
 * (JSKeptPageFixture.swift). Run each with the TZ its file is written in
 * (`zoneOf`). `load` is import() of a path from the repo root and `fail`
 * throws.
 */
export const names = Object.keys(FIXTURES)
export const zoneOf = (name) => FIXTURES[name].zone || LONDON_ZONE
export function build(name, { load, fail, times = 1 }) {
  return run(name, load, fail, { times })
}
