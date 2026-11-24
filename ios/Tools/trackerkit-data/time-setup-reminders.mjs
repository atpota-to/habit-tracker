// F-time (04 §2.16, §5.15; build unit 2h, its first builder): what the web's
// own clock.js, timeTracking.js and timeEntry.js answer, for the Swift ports
// in Util/Time/ClockMemory.swift, TimeTracking.swift and TimeEntry.swift to
// be held against. (Unit 2h's second builder adds check-in setup and
// reminders here.)
//
//   js-time-clock.json              clock.js: `elapsed` (elapsedSeconds of starts of every form at a moment),
//                                   `armed` (armedClockTracker and timeTrackers over drawn lists, each answer
//                                   an index into `trackers`), and `memory` (readLastClock and writeLastClock
//                                   through a stand-in localStorage that starts holding `raw`: each `read`
//                                   step's answer, and each `write` step's text left in the store)
//   js-time-tracking.json           timeTracking.js in Europe/London: `weeks` (weekEntries, as indexes into
//                                   `entries`, weekByCategory with or without a running clock, and `today`:
//                                   todaySessions, `i` the row's entry's index), `clocks` (clockModel),
//                                   `conflicts` (conflictChoice, with `drop`: dropFor of each rkey and of one
//                                   that is none), `live` (liveConflicts), and what reads no zone: `stops`,
//                                   `choices`, `starts`, `fits`, `issues`, `renames`, `removes`, `restores`,
//                                   `moves`, `adds`
//   js-time-tracking-santiago.json  `weeks`, `clocks` and `conflicts` in America/Santiago, around
//                                   the days its clocks skip midnight (6 September 2026) and repeat an hour
//                                   (5 April 2026)
//   js-time-entry.json              timeEntry.js in Europe/London: `fmt` (fmtMin), `parse` (parseMin),
//                                   `before` (dayBefore), `seeds` (seedFor), `spans` (spanMinutes and
//                                   crossesMidnight), `saves` (canSaveSession), `times` (sessionTimes),
//                                   `options` (categoryOptions), `locks` (timeLocked)
//   js-time-entry-santiago.json     `before`, `seeds` and `times` in America/Santiago
//
// Every case is on a list of awkward inputs or drawn from a seeded generator
// (mulberry32), so a second run writes the same bytes.
//
// How values are spelled. A number (`num`) is itself when it is a whole
// number JSON holds exactly, else the 16 hex digits of its bits, as a string
// (so NaN, the infinities, -0 and fractions all pass). An instant is whole
// milliseconds since 1970. An entry is `{ rkey, value }`; a tracker
// `{ substrate, uri, value }` (`substrate` null: none). A running clock is
// `{ trackerUri, startedAt, category }`, always with the two strings.
//
// A row is only ever an input the Swift ports are meant to answer as the JS
// does. Left out, as the Swift is narrower there on purpose (the Swift
// files' headers say why): a `choice`, `note`, `startedAt`, `endedAt` or
// `createdAt` that is no string where a session is read (as `Analytics`
// reads one); a tracker's `categories` that is no list or holds what is no
// string; a session start that is no date, or a length past what an Int
// holds, in `seedFor`; a day text that V8 reads in a form `JSCalendar`
// does not (01 §3.6: `+002026-09-19`); and a memory text nested deeper than
// `TrackerJSON.maxDepth`.
//
// `builders` is exported so a larger comparison can be run from a scratch
// folder (each builder takes `times`); the committed files are `times: 1`.

const LONDON_ZONE = 'Europe/London'
const SANTIAGO_ZONE = 'America/Santiago'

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

const EXPORTS = {
  'src/utils/clock.js': ['LAST_CLOCK_KEY', 'readLastClock', 'writeLastClock', 'elapsedSeconds', 'timeTrackers', 'armedClockTracker'],
  'src/utils/timeTracking.js': [
    'CATEGORY_MAX_CHARS', 'MAX_CATEGORIES', 'NO_CATEGORY', 'weekEntries', 'weekByCategory', 'todaySessions', 'clockModel', 'stopWords',
    'categoryChoices', 'startCategory', 'segmentsFit', 'liveConflicts', 'conflictChoice', 'categoryIssues', 'renameCategory',
    'removeCategory', 'restoreCategory', 'moveCategory', 'canAddCategory',
  ],
  'src/utils/timeEntry.js': [
    'DAY_MIN', 'MIN_STEP', 'fmtMin', 'parseMin', 'dayBefore', 'seedFor', 'spanMinutes', 'crossesMidnight', 'timeLocked', 'canSaveSession',
    'sessionTimes', 'categoryOptions',
  ],
}

// Every export of the three modules is read by a builder below; a new one
// stops the run, so it cannot go unported unnoticed.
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
  const { clock, timeTracking, timeEntry } = out
  if (clock.LAST_CLOCK_KEY !== 'tracker-last-clock') fail(`LAST_CLOCK_KEY is ${clock.LAST_CLOCK_KEY}: ClockMemory.key says tracker-last-clock`)
  if (timeTracking.NO_CATEGORY !== 'No category' || timeTracking.MAX_CATEGORIES !== 64 || timeTracking.CATEGORY_MAX_CHARS !== 40) {
    fail('timeTracking.js constants changed: TimeTracking.noCategory, maxCategories and categoryMaxChars say No category, 64, 40')
  }
  if (timeEntry.DAY_MIN !== 1440 || timeEntry.MIN_STEP !== 5) fail('timeEntry.js constants changed: TimeEntryForm.dayMin and minStep say 1440, 5')
  return out
}

/* ---- the moments and records ------------------------------------------------ */

const DID = 'did:plc:test'
const CATS = ['Fiction', 'Non-fiction', 'fiction', 'Papers', 'With kid', 'Caf\u00e9', 'Cafe\u0301']

// The moments of each zone: (y, m0, d, h, mi) local.
const MOMENTS = {
  [LONDON_ZONE]: [
    [2026, 9, 18, 20, 20], // the artboards' Sunday
    [2026, 9, 25, 1, 30], // the repeated hour
    [2026, 9, 26, 0, 10], // the Monday after the clocks went back
    [2026, 2, 29, 3, 0], // after the gap
    [2026, 2, 30, 0, 0], // a Monday's midnight
    [2026, 8, 19, 14, 32], // check-tracker-models' NOW
    [2026, 11, 31, 23, 59],
    [2027, 0, 1, 0, 1],
  ],
  [SANTIAGO_ZONE]: [
    [2026, 8, 6, 1, 30], // midnight was skipped
    [2026, 8, 7, 0, 0],
    [2026, 3, 5, 23, 30], // the hour repeated before midnight
    [2026, 3, 4, 23, 30],
    [2026, 3, 6, 0, 0],
  ],
}

const momentsOf = (zone) => MOMENTS[zone].map(([y, m, d, h, mi]) => new Date(y, m, d, h, mi))

// A session of the test tracker: started `start`, `min` minutes long.
function sessionAt(r, rkey, start, min) {
  const value = { date: keyOf(start), value: min * 60, startedAt: start.toISOString(), endedAt: new Date(start.getTime() + min * 60000).toISOString() }
  if (r.chance(0.7)) value.choice = r.pick([...CATS, ''])
  if (r.chance(0.3)) value.note = r.pick(['Bus', '', 'A long read'])
  return { rkey, value }
}

// One drawn session near `now`, of any shape a record can hold here.
function drawnSession(r, now, i) {
  const start = new Date(now.getTime())
  start.setDate(start.getDate() + r.int(-10, 2))
  start.setHours(r.int(0, 23), r.pick([0, 5, 30, 35, 59]), r.chance(0.1) ? 30 : 0, 0)
  const e = sessionAt(r, r.chance(0.05) ? '' : `s${i}`, start, r.pick([0, 1, 5, 29, 37, 55, 90, 240, 1500]))
  const v = e.value
  const odd = r.int(0, 20)
  if (odd === 0) delete v.endedAt
  else if (odd === 1) {
    delete v.startedAt
    v.createdAt = start.toISOString()
  } else if (odd === 2) delete v.startedAt
  else if (odd === 3) v.value = r.pick(['120', ' 60 ', true, null, -60, 1.5, 'x'])
  else if (odd === 4) delete v.value
  else if (odd === 5) v.date = r.pick([20261018, null, [v.date], '', 'nope'])
  else if (odd === 6) delete v.date
  else if (odd === 7) v.startedAt = 'nope'
  else if (odd === 8) v.endedAt = ''
  else if (odd === 9) v.startedAt = keyOf(start) + 'T' + two(start.getHours()) + ':' + two(start.getMinutes()) // local, no offset
  return e
}

function drawnRunning(r, now) {
  const minutes = r.pick([-5, 0, 0.5, 1, 42, 66, 600, 1500, 9 * 1440, 20000])
  const startedAt = r.chance(0.08) ? r.pick(['', 'nope', '2026-10-18']) : new Date(now.getTime() - minutes * 60000).toISOString()
  return { trackerUri: r.pick(['at://t', 'at://t', 'at://other', '']), startedAt, category: r.pick([...CATS, '', null]) }
}

/* ---- js-time-clock ------------------------------------------------------------ */

function clockFixture({ clock }, fail, { times = 1 } = {}) {
  const r = random(2026_11_24)
  const now = new Date(2026, 9, 18, 20, 20)
  const starts = [
    null, '', 'nope', '2026-10-18', '2026-10-18T19:00', '2026-10-18T20:20:00.000Z', '2026-10-18T19:38:00.000Z', '2026-10-18T20:19:59.001Z',
    '2026-10-18T20:20:00.999Z', '2026-10-18T21:00:00.000Z', '2026-10-18T20:19:00+01:00', '2026-10-18T20:20:00.5+01:00', '2026-03-29T01:30',
    '1970-01-01T00:00:00Z', '2026-10-18 19:00:00', '2026-10-18T19:00:00.123456Z',
  ]
  const elapsed = []
  for (const s of starts) {
    for (const at of [now, new Date(now.getTime() + 999), new Date(2026, 2, 29, 3, 0)]) {
      elapsed.push({ s, now: at.getTime(), r: clock.elapsedSeconds(s, at.getTime()) })
    }
  }

  const armed = []
  const trackerPool = [
    { substrate: 'time', uri: 'at://t1', value: { name: 'Reading' } },
    { substrate: 'time', uri: 'at://t2', value: { name: 'Practice' } },
    { substrate: 'time', uri: 'at://t3', value: { name: 'Old', archivedAt: '2026-01-01T00:00:00.000Z' } },
    { substrate: 'time', uri: 'at://t4', value: { name: 'Zero', archivedAt: '' } },
    { substrate: 'number', uri: 'at://n1', value: { name: 'Run' } },
    { substrate: 'list', uri: 'at://l1', value: { name: 'Notes' } },
    { substrate: null, uri: 'at://x1', value: {} },
    { substrate: 'time', uri: 'at://caf\u00e9', value: { name: 'Composed' } },
    { substrate: 'time', uri: 'at://cafe\u0301', value: { name: 'Decomposed' } },
    { substrate: 'time', uri: 'at://t1', value: { name: 'Twin' } },
  ]
  for (let i = 0; i < 120 * times; i++) {
    const trackers = trackerPool.filter(() => r.chance(0.45))
    const running = r.chance(0.5) ? { trackerUri: r.pick([...trackerPool.map((t) => t.uri), 'at://gone', '']), startedAt: '2026-10-18T19:00:00.000Z', category: null } : null
    const last = r.pick([null, '', 'at://gone', ...trackerPool.map((t) => t.uri)])
    const out = clock.armedClockTracker(trackers, running, last)
    armed.push({
      trackers: trackers.map((t) => ({ substrate: t.substrate, uri: t.uri, value: t.value })),
      running,
      last,
      r: out ? trackers.indexOf(out) : null,
      times: clock.timeTrackers(trackers).map((t) => trackers.indexOf(t)),
    })
  }

  // The memory: a stand-in localStorage holding `raw` (null: nothing).
  const raws = [
    null, '', '{not json', 'null', '5', '"str"', 'true', '[]', '["a","b"]', '[1,"x",null]', '{}', '{"did:plc:a":"at://a"}', '{"did:plc:a":5}',
    '{"did:plc:a":null}', '{"5":"y","did:plc:a":"x","1":"z"}', '{"did:plc:a":"x","did:plc:a":"y"}', '{"a":{"b":[1,2,{"c":null}]},"did:plc:b":"q"}',
    '{"n":1.5,"big":1e400,"neg":-0,"e":1e21,"i":12345678901234567890}', ' {"did:plc:a":"x"} ', '{"__proto__":"p"}',
    '{"caf\u00e9":"composed","cafe\u0301":"decomposed"}', '\ufeff{"did:plc:a":"x"}', '{"k":"line\\nbreak \\u0001 \\"q\\" / \u00e9"}',
    '{"4294967294":"top","4294967295":"past","01":"lead","did:plc:a":"x"}',
  ]
  const dids = [null, '', 'did:plc:a', 'did:plc:b', '0', '3', '10', '4294967295', '__proto__', 'constructor', 'toString', 'length', 'caf\u00e9', 'cafe\u0301']
  const uris = [null, '', 'at://x/y/z', 'at://a', 'caf\u00e9']
  const memory = []
  const mem = new Map()
  globalThis.localStorage = { getItem: (k) => (mem.has(k) ? mem.get(k) : null), setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k) }
  try {
    for (let i = 0; i < raws.length * 3 * times; i++) {
      const raw = raws[i % raws.length]
      mem.clear()
      if (raw !== null) mem.set(clock.LAST_CLOCK_KEY, raw)
      const steps = []
      for (let s = r.int(2, 6); s > 0; s--) {
        if (r.chance(0.5)) {
          const did = r.pick(dids)
          steps.push({ op: 'read', did, r: clock.readLastClock(did) })
        } else {
          const did = r.pick(dids)
          const uri = r.pick(uris)
          clock.writeLastClock(did, uri)
          steps.push({ op: 'write', did, uri, raw: mem.has(clock.LAST_CLOCK_KEY) ? mem.get(clock.LAST_CLOCK_KEY) : null })
        }
      }
      memory.push({ raw, steps })
    }
  } finally {
    delete globalThis.localStorage
  }
  return { elapsed, armed, memory }
}

/* ---- js-time-tracking -------------------------------------------------------- */

const weekOut = (list) => list.map((g) => ({ label: g.label, seconds: num(g.seconds), display: g.display }))

function trackingZoned({ timeTracking: T }, zone, r, times) {
  const weeks = []
  const clocks = []
  const conflicts = []
  for (const now of momentsOf(zone)) {
    for (let k = 0; k < 6 * times; k++) {
      const entries = Array.from({ length: r.int(0, 12) }, (_, i) => drawnSession(r, now, i))
      const running = r.chance(0.6) ? drawnRunning(r, now) : null
      const trackerUri = r.pick(['at://t', 'at://t', 'at://other', '', null])
      const opts = { running, trackerUri, nowMs: now.getTime() }
      weeks.push({
        now: now.getTime(),
        entries,
        running,
        trackerUri,
        week: T.weekEntries(entries, now).map((e) => entries.indexOf(e)),
        cats: weekOut(T.weekByCategory(entries, now, opts)),
        today: T.todaySessions(entries, now).map((x) => ({
          i: entries.indexOf(x.entry), id: x.id, rkey: x.rkey, seconds: num(x.seconds), title: x.title, subtitle: x.subtitle, value: x.value, label: x.label,
        })),
      })
    }
    for (let k = 0; k < 4 * times; k++) {
      const running = r.chance(0.9) ? drawnRunning(r, now) : null
      if (running && r.chance(0.5)) running.trackerUri = 'at://r'
      const trackers = [
        { substrate: 'time', uri: 'at://r', value: r.pick([{ name: 'Reading', categories: CATS.slice(0, 3) }, { name: '' }, {}, { name: 5 }, { name: 0, categories: [] }]) },
        { substrate: 'time', uri: 'at://t', value: { name: 'Practice', categories: ['A'] } },
      ].filter(() => r.chance(0.7))
      const trackerUri = r.pick(['at://r', 'at://t', '', null])
      const c = T.clockModel(running, trackers, { trackerUri, nowMs: now.getTime() })
      clocks.push({ now: now.getTime(), running, trackers, trackerUri, r: c })
    }
    for (let k = 0; k < 3 * times; k++) {
      const start = new Date(now.getTime() - r.int(0, 300) * 60000)
      const sessions = Array.from({ length: r.int(0, 4) }, (_, i) => ({
        rkey: r.chance(0.1) ? '' : `x${i}`,
        endedAt: r.chance(0.1) ? r.pick(['', 'nope']) : new Date(start.getTime() + r.int(1, 200) * 60000).toISOString(),
        seconds: r.pick([0, 59, 2100, 2820, 3965, 1.5]),
      }))
      const conflict = { trackerUri: r.pick(['at://r', '']), startedAt: r.chance(0.1) ? r.pick(['', 'nope']) : start.toISOString(), sessions }
      const c = T.conflictChoice(conflict)
      conflicts.push({
        c: { ...conflict, sessions: sessions.map((x) => ({ ...x, seconds: num(x.seconds) })) },
        r: { id: c.id, startText: c.startText, text: c.text, options: c.options, drop: [...sessions.map((x) => x.rkey), 'none'].map((keep) => [keep, c.dropFor(keep)]) },
      })
    }
  }
  return { weeks, clocks, conflicts }
}

function trackingFixture(m, fail, { times = 1 } = {}) {
  const T = m.timeTracking
  const r = random(2026_10_18)
  const out = trackingZoned(m, LONDON_ZONE, r, times)

  const live = []
  for (let k = 0; k < 40 * times; k++) {
    const start = new Date(2026, 9, 18, 19, r.pick([5, 30]))
    const other = new Date(start.getTime() + 3600000)
    const entries = Array.from({ length: r.int(0, 5) }, (_, i) => {
      const s = r.chance(0.7) ? start : other
      return { rkey: `e${i}`, value: { date: keyOf(s), value: r.int(1, 90) * 60, startedAt: s.toISOString(), endedAt: new Date(s.getTime() + r.int(1, 90) * 60000).toISOString() } }
    })
    const stored = Array.from({ length: r.int(0, 3) }, () => ({ trackerUri: r.pick(['at://r', 'at://other']), startedAt: r.pick([start, other]).toISOString(), sessions: [] }))
    const trackerUri = r.pick(['at://r', 'at://other'])
    live.push({ stored, trackerUri, entries, r: T.liveConflicts(stored, trackerUri, entries).map((c) => ({ ...c, sessions: c.sessions.map((s) => ({ ...s, seconds: num(s.seconds) })) })) })
  }

  const stops = [0, 30, 59, 60, 2520, 3600, 3960, 3965, 86400, 1.5, -5].flatMap((s) => [null, '', 'Reading', ' '].map((name) => [num(s), name, T.stopWords(s, name)]))

  const lists = [[], ['Fiction'], ['Fiction', 'Non-fiction'], ['', 'A'], ['Caf\u00e9'], ['A', 'B', 'C']]
  const currents = [null, '', 'Old', 'Fiction', 'A', 'Cafe\u0301', 'Caf\u00e9']
  const choices = lists.flatMap((l) => currents.map((c) => [l, c, T.categoryChoices(l, c)]))
  const starts = []
  for (const l of lists) {
    for (const picked of [null, '', 'A', 'B', 'Gone', 'Fiction', 'Cafe\u0301']) {
      for (const last of [null, '', 'B', 'Gone', 'Fiction', 'Caf\u00e9']) starts.push([l, picked, last, T.startCategory(l, { picked, last })])
    }
  }

  const fits = []
  for (const w of [0, -1, 300, 358, 360, 361, 390, 800, 1200]) {
    for (const widths of [[], [40], [56, 85, 90], [56, 85, 125, 90], [40, 40, 40, 40], [40, 40, 40, 40, 40], [100, 100], [300], [174.5, 174.5]]) {
      for (const max of [4, 2, 5]) fits.push([num(w), widths.map(num), max, T.segmentsFit(w, widths, { max })])
    }
  }
  fits.push([bitsOf(NaN), [40], 4, T.segmentsFit(NaN, [40], { max: 4 })])
  fits.push([358, [bitsOf(NaN)], 4, T.segmentsFit(358, [NaN], { max: 4 })])

  const long = 'x'.repeat(41)
  const issueLists = [
    ['Fiction', '', 'fiction', long], ['', '  ', 'a', 'A', ' a '], ['x'.repeat(40)], ['\u00e9'.repeat(40)], ['\u00e9'.repeat(41)],
    ['\u{1F600}'.repeat(20)], ['\u{1F600}'.repeat(21)], ['\u{1F468}\u200D\u{1F469}\u200D\u{1F467}'.repeat(3)], ['\u039F\u0394\u039F\u03A3', '\u03BF\u03B4\u03BF\u03C2'],
    ['Caf\u00e9', 'Cafe\u0301', 'CAF\u00c9'], ['\u0130', 'i\u0307'], ['\u00a0a\u3000', 'a'], ['ß', 'SS', 'ss'],
  ]
  for (let k = 0; k < 20 * times; k++) issueLists.push(Array.from({ length: r.int(0, 6) }, () => r.pick([...CATS, '', ' ', ' Fiction ', 'y'.repeat(r.int(38, 42))])))
  const issues = issueLists.map((l) => [l, T.categoryIssues(l)])

  const renames = []
  const removes = []
  const restores = []
  const moves = []
  for (const l of [[], ['A'], ['A', 'B'], ['A', 'B', 'C'], ['A', 'b', 'C'], ['', 'A']]) {
    for (const i of [-1, 0, 1, 2, 3]) {
      for (const text of [null, '', 'C', ' x ']) renames.push([l, i, text, T.renameCategory(l, i, text)])
      removes.push([l, i, T.removeCategory(l, i)])
      for (const dir of [-1, 1, 0, 2, -2]) moves.push([l, i, dir, T.moveCategory(l, i, dir)])
    }
    for (const removed of [null, '', ' ', 'B', 'b', ' B ', 'D', 'a']) {
      for (const index of [null, -1, 0, 1, 2, 9]) restores.push([l, removed, index, T.restoreCategory(l, removed, index ?? Infinity)])
    }
  }
  const adds = [0, 1, 63, 64, 65].map((n) => [n, T.canAddCategory(new Array(n).fill('x'))])

  return { ...out, live, stops, choices, starts, fits, issues, renames, removes, restores, moves, adds }
}

function trackingSantiago(m, fail, { times = 1 } = {}) {
  return trackingZoned(m, SANTIAGO_ZONE, random(2026_09_06), times)
}

/* ---- js-time-entry ------------------------------------------------------------- */

const DAY_SHAPE = /^\d{4}-\d{2}-\d{2}$/

function entryZoned({ timeEntry: E }, zone, r, times) {
  const keys = [
    '2026-03-01', '2026-10-26', '2026-10-25', '2026-03-29', '2026-03-30', '2026-01-01', '2027-01-01', '2024-03-01', '2025-03-01', '2026-02-31',
    '2026-02-30', '2026-13-01', '2026-00-10', '2026-09-32', 'nope', '', '2026-9-19', '+002026-09-19', '0099-01-01', '1000-01-01', '2026-09-06',
    '2026-09-07', '2026-04-05', '2026-04-06', '9999-12-31',
  ]
  const before = keys.filter((k) => DAY_SHAPE.test(k) || E.dayBefore(k) === 'NaN-NaN-NaN').map((k) => [k, E.dayBefore(k)])

  const seeds = []
  for (const now of momentsOf(zone)) {
    const today = keyOf(now)
    seeds.push({ entry: null, today, now: now.getTime(), r: E.seedFor(null, today, now) })
    for (let k = 0; k < 8 * times; k++) {
      const start = new Date(now.getTime() - r.int(0, 3000) * 60000)
      const value = {}
      const startForm = r.int(0, 6)
      if (startForm === 0) value.startedAt = start.toISOString()
      else if (startForm === 1) value.createdAt = start.toISOString()
      else if (startForm === 2) {
        value.startedAt = ''
        value.createdAt = start.toISOString()
      } else if (startForm === 3) value.startedAt = keyOf(start) + 'T' + two(start.getHours()) + ':' + two(start.getMinutes())
      else if (startForm === 4) value.startedAt = start.getTime() // a number: milliseconds
      else if (startForm === 5) value.startedAt = keyOf(start) // a bare day: UTC midnight
      if (r.chance(0.8)) value.value = r.pick([0, 29, 30, 89, 90, 1500, 3600, 5399, 86400, 200000, '120', ' 90 ', true, null, -60, -90, 1.5, 'x'])
      if (r.chance(0.7)) value.date = r.pick([keyOf(start), '', 20261018, '2026-01-01'])
      if (r.chance(0.6)) value.choice = r.pick([...CATS, '', 5])
      if (r.chance(0.4)) value.note = r.pick(['Bus', '', 0, 'A note'])
      const entry = { rkey: `s${k}`, value }
      seeds.push({ entry, today, now: now.getTime(), r: E.seedFor(entry, today, now) })
    }
  }

  const times_ = []
  const dates = keys.filter((k) => DAY_SHAPE.test(k) || E.sessionTimes(k, 0, 10) === null)
  for (const date of dates) {
    for (const [s, e] of [[0, 10], [1380, 0], [60, 60], [90, 150], [120, 180], [1439, 1], [1440, 30], [-30, 30], [2000, 100], [30, 1500]]) {
      times_.push([date, s, e, E.sessionTimes(date, s, e)])
    }
  }
  for (let k = 0; k < 60 * times; k++) {
    const date = r.pick(dates)
    const s = r.int(-1500, 3000)
    const e = r.int(-1500, 3000)
    times_.push([date, s, e, E.sessionTimes(date, s, e)])
  }
  return { before, seeds, times: times_ }
}

function entryFixture(m, fail, { times = 1 } = {}) {
  const E = m.timeEntry
  const r = random(2026_09_19)
  const out = entryZoned(m, LONDON_ZONE, r, times)

  const fmtInputs = [
    0, 1, 59, 60, 450, 1439, 1440, 1441, -1, -30, -1440, -1441, 2880, 100000, 0.5, -0.5, 1.5, -1.5, 1439.5, -1439.5, 0.49999999999999994,
    -0, NaN, Infinity, -Infinity, 1e20, -1e20, 2 ** 53 + 2, 1440 * 1e6 + 7, 1e308, Number.MIN_VALUE, 59.5, 719.5,
  ]
  for (let k = 0; k < 40 * times; k++) fmtInputs.push(r.int(-5000, 5000) + r.pick([0, 0, 0.5, 0.25, 0.75]))
  const fmt = fmtInputs.map((v) => [num(v), E.fmtMin(v)])

  const parseInputs = [
    '7:30', '07:30', '730', '7h30', '7', '24', '7:61', 'x', '', '99:00', null, '7H30', '7.30', '7 : 30', ' 7:30 ', '7h', '7:', '7.', ':30', '123', '1234',
    '12345', '0', '00', '000', '0000', '00:00', '23:59', '24:00', '24:01', '25', '7:5', '7:300', '7::30', '7hh30', '7 h 30', '\u00a07:30\u3000',
    '7\u200b30', '7\t:\n30', '\u0667:30', '\uff17:30', '7m30', '-7:30', '+7:30', '1 30', '1  30', '12 34', '1e2', '0x10', '7:3 0', '7 3 0', '   ',
    '\ufeff7:30', '7\u202f30', '7:30:00', '07:30am',
  ]
  for (let k = 0; k < 40 * times; k++) {
    const len = r.int(1, 6)
    parseInputs.push(Array.from({ length: len }, () => r.pick(['0', '1', '2', '5', '9', ':', '.', 'h', 'H', ' ', 'x'])).join(''))
  }
  const parse = parseInputs.map((s) => [s, E.parseMin(s)])

  const spans = []
  const pairs = [[1380, 60], [60, 120], [60, 60], [0, 0], [0, 1440], [1440, 0], [-30, 30], [30, -30], [100000, 5], [-100000, 5], [1439, 0]]
  for (let k = 0; k < 40 * times; k++) pairs.push([r.int(-3000, 3000), r.int(-3000, 3000)])
  for (const [s, e] of pairs) spans.push([s, e, E.spanMinutes(s, e), E.crossesMidnight(s, e)])

  const saves = []
  for (const hasTracker of [undefined, true, false]) {
    for (const date of [null, '', '2026-09-19', 'x']) {
      for (const busy of [undefined, false, true]) {
        for (const locked of [undefined, false, true]) {
          for (const [startMin, endMin] of [[60, 60], [60, 120], [1380, 0], [0, 1440]]) {
            const args = { hasTracker, date, busy, locked, startMin, endMin }
            saves.push({ args, r: E.canSaveSession(args) })
          }
        }
      }
    }
  }

  const lists = [[], ['A'], ['A', 'B'], ['Caf\u00e9']]
  const options = lists.flatMap((l) => [null, '', 'A', 'Old', 'Cafe\u0301', 'Caf\u00e9'].map((c) => [l, c, E.categoryOptions(l, c)]))
  const locks = [[true, false], [true, true], [false, false], [false, true]].map(([a, b]) => [a, b, E.timeLocked(a, b)])

  return { fmt, parse, spans, saves, options, locks, ...out }
}

function entrySantiago(m, fail, { times = 1 } = {}) {
  return entryZoned(m, SANTIAGO_ZONE, random(2026_04_05), times)
}

/* ---- the registry -------------------------------------------------------------- */

const FIXTURES = {
  'js-time-clock': { run: clockFixture, depth: 2 },
  'js-time-tracking': { run: trackingFixture, depth: 2 },
  'js-time-tracking-santiago': { run: trackingSantiago, zone: SANTIAGO_ZONE, depth: 2 },
  'js-time-entry': { run: entryFixture, depth: 2 },
  'js-time-entry-santiago': { run: entrySantiago, zone: SANTIAGO_ZONE, depth: 2 },
}

async function run(name, load, fail, more) {
  const m = await modules(load, fail)
  const zone = FIXTURES[name].zone || LONDON_ZONE
  const out = await FIXTURES[name].run(m, fail, more)
  return { zone, ...out }
}

export default function register({ fixture, load, fail }) {
  for (const [name, { zone = LONDON_ZONE, depth = 2 }] of Object.entries(FIXTURES)) {
    fixture(name, () => run(name, load, fail), { zone, depth })
  }
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws. Nothing here writes a file. A script outside the repo
 * imports this, writes each answer as `<name>.json` into a scratch folder,
 * and runs the suites with TRACKERKIT_TIME_FIXTURES naming that folder
 * (JSTimeFixture.swift):
 *
 *   for (const name of names) fs.writeFileSync(`${dir}/${name}.json`, JSON.stringify(await build(name, { load, fail, times: 20 })))
 *
 * Run each with the TZ its file is written in (`zoneOf`). `load` is import()
 * of a path from the repo root and `fail` throws.
 */
export const names = Object.keys(FIXTURES)
export const zoneOf = (name) => FIXTURES[name].zone || LONDON_ZONE
export function build(name, { load, fail, times = 1 }) {
  return run(name, load, fail, { times })
}
