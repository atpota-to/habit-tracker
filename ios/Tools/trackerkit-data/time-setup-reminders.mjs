// F-time (04 §2.16, §5.15; build unit 2h, its first builder): what the web's
// own clock.js, timeTracking.js and timeEntry.js answer, for the Swift ports
// in Util/Time/ClockMemory.swift, TimeTracking.swift and TimeEntry.swift to
// be held against. Unit 2h's second builder added check-in setup and
// reminders (04 §2.4, §2.5, §5.6, §5.7): their files are listed further
// down, where their builders are.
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

/* ---- check-in setup and reminders (unit 2h, its second builder) -------------- */
//
//   js-checkin-setup.json            checkinSetup.js in Europe/London: the words (`howMany` of record values,
//                                    `joins`, `clocks`, `cleanTimes`, `days` (cleanDays, daysPhrase),
//                                    `trackerCounts`, `windows` (windowOf), `schedules` (scheduleWords and
//                                    checkinName of drawn check-ins and devices)),
//                                    `drafts` (draftFrom of a drawn check-in, then drawn edits: its schedule,
//                                    device, draftKey, timesNote, validateDraft, a slot added and each slot
//                                    taken out, isDirty and promptChanges against the first draft), `walks`
//                                    (add, take out and type, step by step), `suggestTime`, `suggestName`,
//                                    `moves` (moveIn), `moved` (movedWords),
//                                    `saved` (savedTrackerUris), `crosses` (windowCrossesMidnight)
//   js-checkin-setup-trackers.json   `pool` (every tracker, `{ substrate, uri, space?, value }`) and `cases`,
//                                    each a drawn `set` of the pool's indexes: canAsk and notAskedWhy (`ask`),
//                                    trackerChoices, orderRows, trackerCounts, askedTrackers, checkinRow and
//                                    toggleIn; an order row's and an asked tracker's index into the set
//   js-checkin-setup-pause.json      dayAfter, pauseEndFor, pauseState and untilWords (en-GB and en-US) in
//                                    Europe/London, around the days the clocks change
//   js-checkin-setup-pause-santiago.json   the same in America/Santiago, whose clocks skip midnight
//   js-reminders.json                reminders.js and push-schedule.js in Europe/London: `schedules`
//                                    (reminderEligibility, reminderSchedule and reminderFingerprint of drawn
//                                    check-ins and devices; sameMoments with the row `against` names, or
//                                    with none), `rows`
//                                    (reminderRow), `privacy`, `reminds` (deviceReminds), `texts`
//                                    (reminderText), `payloads` (reminderPayload's url and tag), `paused`
//                                    (isPausedAt)
//   js-reminders-parity.json         push-schedule.js: `bench` (check-reminders' five cases, 21 days from 12
//                                    October in London), and in nine zones `moments` (the backend's momentsForDay of
//                                    the schedule reminderSchedule sends, read back through
//                                    normalizeScheduleInput, day by day around each zone's clock changes),
//                                    `instants` (zonedInstant), `next` (nextMoment), `stale` (isStale)
//
// A row is only an input the Swift port is meant to answer as the JS does.
// Left out, as the Swift types are narrower on purpose (CheckinSetup.swift
// and Reminders.swift say why): a device time or a draft number that is no
// string or no whole number, a window with both spellings, a timestamp V8
// reads that `JSDate.parse` does not (01 §3.6: V8 rolls
// `2026-02-30T00:00:00Z` into March), a tracker with a `health` key (which
// the Swift reads as Apple Health's link, 00 C-8), and URIs or ids a Swift
// dictionary key would join (no two canonically equal spellings in one
// table). A JS draft is written with every field it has.

const SETUP_EXPORTS = {
  'src/utils/checkinSetup.js': [
    'ALL_DAYS', 'ERROR_ORDER', 'MAX_CHECKINS', 'MAX_CHECKIN_TRACKERS', 'MAX_TIMES', 'NAME_MAX', 'PRIVACY_LINE', 'SETUP_KINDS', 'WEEKDAYS',
    'addTimeSlot', 'askedTrackers', 'canAsk', 'checkinName', 'checkinRow', 'cleanClock', 'cleanDays', 'cleanTimes', 'dayAfter', 'daysPhrase',
    'deviceFromDraft', 'draftFrom', 'draftKey', 'howMany', 'isDirty', 'joinWords', 'moveIn', 'movedWords', 'notAskedWhy', 'orderRows',
    'pauseEndFor', 'pauseState', 'promptChanges', 'removeTimeSlot', 'savedTrackerUris', 'scheduleFromDraft', 'scheduleWords', 'suggestName',
    'suggestTime', 'timesNote', 'toggleIn', 'trackerChoices', 'trackerCount', 'trackerCounts', 'untilWords', 'validateDraft',
    'windowCrossesMidnight', 'windowOf',
  ],
  'src/utils/reminders.js': [
    'PRIVACY_LINE_REMINDING', 'REMINDER_COPY', 'REMINDER_KINDS', 'REMINDER_LABEL', 'deviceReminds', 'isIosLike', 'pushSupportFrom',
    'reminderEligibility', 'reminderFingerprint', 'reminderPrivacy', 'reminderRow', 'reminderSchedule', 'sameMoments',
  ],
}

// The two modules this half reads, checked as `modules` checks the clock's;
// and the backend's twin (CommonJS: its exports are on `default`).
async function setupModules(load, fail) {
  const out = {}
  for (const [file, known] of Object.entries(SETUP_EXPORTS)) {
    const module = await load(file)
    const added = Object.keys(module).filter((k) => !known.includes(k))
    const gone = known.filter((k) => !(k in module))
    if (added.length) fail(`${file} exports ${added.join(', ')}, which this exporter does not read: add it here, to the Swift port and to its suite`)
    if (gone.length) fail(`${file} no longer exports ${gone.join(', ')}`)
    out[file.replace(/^.*\/(\w+)\.js$/, '$1')] = module
  }
  const backend = await load('backend/lib/push-schedule.js')
  out.push = backend.default || backend
  const { checkinSetup: S, push: P } = out
  if (S.NAME_MAX !== 64 || S.MAX_TIMES !== 24 || S.MAX_CHECKINS !== 32 || S.MAX_CHECKIN_TRACKERS !== 64) {
    fail('checkinSetup.js limits changed: CheckinSetup.nameMax, maxTimes, maxCheckins and maxCheckinTrackers say 64, 24, 32, 64')
  }
  if (P.STALE_MS !== 30 * 60000 || P.LOOKAHEAD_DAYS !== 9) fail('push-schedule.js STALE_MS or LOOKAHEAD_DAYS changed: Reminders.staleSeconds and the parity suite say 30 minutes, 9 days')
  return out
}

const NS = 'to.atpota.tracker'
const SPACE = `at://${DID}/space/${NS}.personal/self`
const trackerUri = (substrate, rkey) => `at://${DID}/${NS}.${substrate}/${rkey}`

// A tracker as the fixture writes it: `{ substrate, uri, value }`, and `space` when set.
const trackerOut = (t) => ({ substrate: t.substrate, uri: t.uri, ...(t.space !== undefined ? { space: t.space } : {}), value: t.value })

const CLOCKS = ['20:30', '7:00', '07:00', ' 7:00 ', '07:30', '12:30', '12:00', '00:00', '23:59', '24:00', '25:00', '7:5', '7:61', '', 'nope', '1:30', '01:30', '02:30', '22:00', ' 07:00', '٧:00', '9:15', '18:45', '06:00']
const NAMES = ['Evening', 'evening', 'Morning', 'Midday', 'Night', 'Weekend review', 'WEEKEND REVIEW', '  Mood  ', '', 'Café', 'café', 'Évening', 'apple', 'Apple', 'Run', 'run', 'Zebra', 'İstanbul', 'Straße', 'STRASSE']

function drawnCheckin(r, i) {
  const c = { id: r.pick(['evening', 'morning', 'mood-sample', 'weigh-in', `c${i}`, 'Not OK']) }
  if (r.chance(0.9)) c.name = r.chance(0.85) ? r.pick(NAMES) : r.pick([null, 5, ['Evening'], true])
  const kind = r.pick(['times', 'times', 'random', 'count', 'anytime', 'hourly', '', null, undefined])
  if (r.chance(0.95)) {
    const sc = {}
    if (kind !== undefined) sc.kind = kind
    if (r.chance(0.8)) sc.count = r.pick([1, 2, 3, 4, 24, 30, 0, -1, '3', 2.5, null, '', true])
    if (r.chance(0.5)) sc.days = r.pick([[], [1, 2, 3, 4, 5], [6, 7], [7, 6], [5, 1, 3], [0, 8, 2], [1, 2, 3, 4, 5, 6, 7], [7, 6, 5, 4, 3, 2, 1], ['3', 3.7, null], [2, 2, 4]])
    if (r.chance(0.4)) sc.period = r.pick(['week', 'day', 'month', null])
    if (r.chance(0.1)) sc.every = 2
    c.schedule = sc
  } else if (r.chance(0.5)) c.schedule = r.pick([null, 'times', 5])
  if (r.chance(0.8)) c.trackers = r.pick([[], ['at://a/b/c'], [trackerUri('number', 'run'), trackerUri('number', 'water')], ['at://a/b/c', 5, null, 'at://a/b/c']])
  if (r.chance(0.3)) c.paused = r.pick([true, false, 'true', 1])
  return c
}

function drawnDevice(r) {
  if (r.chance(0.1)) return r.pick([undefined, null, {}])
  const d = {}
  if (r.chance(0.7)) d.times = Array.from({ length: r.int(0, 5) }, () => r.pick(CLOCKS))
  if (r.chance(0.5)) {
    const w = {}
    const spelling = r.chance(0.8) ? ['from', 'to'] : ['start', 'end']
    if (r.chance(0.9)) w[spelling[0]] = r.pick(CLOCKS)
    if (r.chance(0.9)) w[spelling[1]] = r.pick(CLOCKS)
    d.window = r.chance(0.05) ? null : w
  }
  if (r.chance(0.3)) d.remind = r.pick([true, false])
  return d
}

// A draft edited as the form edits one, every field a type the Swift draft holds.
function editDraft(r, d) {
  const e = { ...d, times: [...d.times], spare: [...d.spare], days: [...d.days], window: { ...d.window }, prompts: { ...d.prompts } }
  for (let k = r.int(0, 4); k > 0; k--) {
    const what = r.int(0, 11)
    if (what === 0) e.name = r.pick(NAMES)
    else if (what === 1) e.kind = r.pick(['times', 'random', 'count', 'anytime', 'hourly', ''])
    else if (what === 2 && e.times.length) e.times[r.int(0, e.times.length - 1)] = r.pick(CLOCKS)
    else if (what === 3) e.days = r.pick([[], [1], [1, 2, 3, 4, 5], [6, 7], [0, 8], [7, 7, 1], [1, 2, 3, 4, 5, 6, 7]])
    else if (what === 4) e.draws = r.pick([0, 1, 3, 24, 30, -2])
    else if (what === 5) e.perPeriod = r.pick([0, 1, 2, 24, 99])
    else if (what === 6) e.period = r.pick(['week', 'day', 'month', ''])
    else if (what === 7) e.window = { from: r.pick(CLOCKS), to: r.pick(CLOCKS) }
    else if (what === 8) e.paused = !e.paused
    else if (what === 9) e.timesCount = r.pick([null, 0, 1, 2, 5, 24, 30, -3])
    else if (what === 10) e.spare = r.chance(0.5) ? e.spare.slice(1) : [...e.spare, r.chance(0.5)]
    else if (what === 11) e.trackers = r.pick([[], ['at://a/b/c'], [trackerUri('number', 'run'), 'nope', trackerUri('number', 'run')]])
  }
  if (r.chance(0.3)) e.prompts[r.pick([trackerUri('number', 'run'), trackerUri('number', 'water'), 'at://a/b/c'])] = r.pick(['', '  How far today?  ', 'How far did you run?', 'Glasses?'])
  return e
}

const draftOut = (d) => ({ ...d, original: d.original ?? null })

function setupFixture(m, fail, { times = 1 } = {}) {
  const { checkinSetup: S } = m
  const r = random(2026_11_24_2)

  // Words.
  const counts = [1, 2, 3, 0, 99, 24, 25, -1, '3', ' 4 ', '2.9', 2.5, null, '', true, false, 'x', [5], 1e30, -1e30]
  const howMany = counts.map((n) => [n, S.howMany(n)])
  const joinLists = [[], ['a'], ['a', 'b'], ['a', 'b', 'c'], ['a', null, '', 'b'], [null], ['', ''], ['Mon', 'Wed', 'Fri', 'Sun']]
  const joins = joinLists.map((l) => [l, S.joinWords(l)])
  const clocks = [...CLOCKS, null, '  23:59', '2:3', '19:60', '20:30:00', 'T20:30'].map((t) => [t, S.cleanClock(t)])
  const timeLists = [['20:30', '7:00', '20:30', '', 'nope', '25:00'], [], Array.from({ length: 30 }, (_, i) => `${String(i % 24).padStart(2, '0')}:${i < 24 ? '00' : '30'}`)]
  for (let k = 0; k < 20 * times; k++) timeLists.push(Array.from({ length: r.int(0, 8) }, () => r.pick(CLOCKS)))
  const cleanTimes = timeLists.map((l) => [l, S.cleanTimes(l)])
  const dayLists = [[], [1, 2, 3, 4, 5], [6, 7], [7, 6], [5, 1, 3], [0, 8, 2], [7, 6, 5, 4, 3, 2, 1], ['3', 3.7, null, true, '', ' 6 ', [2], 1e30], [2, 2, 4, 4]]
  for (let k = 0; k < 10 * times; k++) dayLists.push(Array.from({ length: r.int(0, 8) }, () => r.pick([0, 1, 2, 3, 4, 5, 6, 7, 8, 1.5, '5', null])))
  const days = dayLists.map((l) => [l, S.cleanDays(l), S.daysPhrase(l)])
  const trackerCounts = [0, 1, 2, 6, 64, -3].map((n) => [n, S.trackerCount(n)])
  const devices = []
  for (let k = 0; k < 30 * times; k++) devices.push(drawnDevice(r))
  const windows = devices.map((d) => [d ?? null, S.windowOf(d)])
  const schedules = []
  for (let k = 0; k < 120 * times; k++) {
    const c = drawnCheckin(r, k)
    const d = drawnDevice(r)
    schedules.push({ checkin: c, device: d ?? null, words: S.scheduleWords(c, d), name: S.checkinName(c) })
  }

  // Drafts: draftFrom, then edits.
  const drafts = []
  for (let k = 0; k < 90 * times; k++) {
    const c = r.chance(0.15) ? null : drawnCheckin(r, k)
    const device = drawnDevice(r)
    const suggest = r.pick([undefined, undefined, '', '07:00', '20:30'])
    const initial = S.draftFrom(c, device, suggest === undefined ? {} : { suggest })
    const d = r.chance(0.7) ? editDraft(r, initial) : initial
    const asked = r.pick([undefined, 0, 1, 64])
    const missing = r.pick([0, 0, 1, 3])
    const nameHint = r.pick([undefined, '', 'Midday'])
    const opts = { ...(asked !== undefined ? { asked } : {}), missing, ...(nameHint !== undefined ? { nameHint } : {}) }
    const byUri = new Map([
      [trackerUri('number', 'run'), { uri: trackerUri('number', 'run'), value: { name: 'Run', prompt: 'How far did you run? ' } }],
      [trackerUri('number', 'water'), { uri: trackerUri('number', 'water'), value: { name: 'Water' } }],
    ])
    const removes = [-1, 0, d.times.length - 1].map((i) => [i, S.removeTimeSlot(d, i)])
    drafts.push({
      checkin: c, device: device ?? null, suggest: suggest ?? null, initial: draftOut(initial), draft: draftOut(d),
      schedule: S.scheduleFromDraft(d), saves: S.deviceFromDraft(d), key: S.draftKey(d), note: S.timesNote(d),
      opts, errors: S.validateDraft(d, opts), add: S.addTimeSlot(d), removes,
      dirty: S.isDirty(d, initial, byUri), prompts: S.promptChanges(d, byUri).map((x) => [x.tracker.uri, x.prompt]),
    })
  }

  // Walks: the bench's moves, every step written.
  const walks = []
  const pool = ['06:00', '07:30', '09:15', '12:30', '15:00', '18:45', '20:30', '22:00', '']
  for (let k = 0; k < 6 * times; k++) {
    const count = r.int(1, 5)
    const have = r.int(0, 6)
    let d = S.draftFrom({ id: 'x', name: 'X', trackers: [], schedule: { kind: 'times', count } }, { times: pool.slice(0, have) }, {})
    const start = draftOut(d)
    const steps = []
    for (let n = 0; n < 25; n++) {
      const op = r.int(0, 2)
      const i = r.int(0, Math.max(0, d.times.length - 1))
      const t = r.pick(pool)
      if (op === 0) d = { ...d, ...(S.addTimeSlot(d) || {}) }
      else if (op === 1) d = { ...d, ...(S.removeTimeSlot(d, i) || {}) }
      else d = { ...d, times: d.times.map((x, j) => (j === i ? t : x)) }
      steps.push({ op, i, t, times: d.times, spare: d.spare, count: d.timesCount, key: S.draftKey(d) })
    }
    walks.push({ start, steps })
  }

  // Suggestions.
  const takenLists = [[], ['20:30'], ['20:30', '07:00'], ['20:30', '07:00', '12:00'], ['8:30', '7:00', '20:30'], ['12:00']]
  const suggestTime = takenLists.map((l) => [l, S.suggestTime(l)])
  const usedLists = [[], ['Morning', 'Evening'], ['evening'], ['Evening', 'Morning', 'Midday', 'Night', 'Weekend review'], ['  EVENING  ', 'morning'], ['İvening'], ['MIDDAY', 'Night']]
  const suggestName = []
  for (const used of usedLists) for (const time of ['20:30', '12:00', '07:00', '7:00', '', 'nope', '23:00']) suggestName.push([used, time, S.suggestName(used, time)])

  return { howMany, joins, clocks, cleanTimes, days, trackerCounts, windows, schedules, drafts, walks, suggestTime, suggestName, ...setupMoves(S) }
}

// The trackers a check-in lists, drawn from one pool.
function setupTrackers(m, fail, { times = 1 } = {}) {
  const { checkinSetup: S } = m
  const r = random(2026_11_24_3)
  const trackerPool = () => [
    { substrate: 'number', uri: trackerUri('number', 'run'), value: { name: 'Run', color: 'brick', prompt: 'How far?' } },
    { substrate: 'number', uri: trackerUri('number', 'water'), value: { name: 'water', color: 'slate' } },
    { substrate: 'number', uri: trackerUri('number', 'weight'), value: { name: 'Weight' } },
    { substrate: 'number', uri: trackerUri('number', 'old'), value: { name: 'Old', archivedAt: '2026-10-01T09:00:00.000Z' } },
    { substrate: 'number', uri: trackerUri('number', 'zero'), value: { name: 'Zero', archivedAt: '' } },
    { substrate: 'number', uri: trackerUri('number', 'posts'), value: { name: 'Posts', connection: { collection: 'app.bsky.feed.post', metric: 'count' } } },
    { substrate: 'number', uri: trackerUri('number', 'plays'), value: { name: 'Plays', connection: { collection: ' fm.teal.alpha.feed.play ' } } },
    { substrate: 'number', uri: trackerUri('number', 'other'), value: { name: 'Other', connection: { collection: 'com.example.thing' } } },
    { substrate: 'number', uri: trackerUri('number', 'nocol'), value: { name: 'No collection', connection: { collection: '' } } },
    { substrate: 'number', uri: trackerUri('number', 'numcol'), value: { name: 'Number collection', connection: { collection: 5 } } },
    { substrate: 'number', uri: trackerUri('number', 'oldposts'), value: { name: 'Old posts', archivedAt: '2026-01-01T00:00:00Z', connection: { collection: 'app.bsky.feed.post' } } },
    { substrate: 'number', uri: `${SPACE}/${DID}/${NS}.number/p`, space: SPACE, value: { name: 'Aardvark', color: 'plum' } },
    { substrate: 'number', uri: `${SPACE}/${DID}/${NS}.number/q`, value: { name: 'Hidden', color: '#123456' } },
    { substrate: 'number', uri: trackerUri('number', 'spacefield'), space: '', value: { name: 'Empty space', color: 123456 } },
    { substrate: 'number', uri: trackerUri('number', 'sp2'), space: SPACE, value: { name: 'In space' } },
    { substrate: 'list', uri: trackerUri('list', 'garden'), value: { name: '  Garden log ', color: 'mustard' } },
    { substrate: 'list', uri: trackerUri('list', 'cafe'), value: { name: 'Café' } },
    { substrate: 'list', uri: trackerUri('list', 'cafe2'), value: { name: 'cafe' } },
    { substrate: 'time', uri: trackerUri('time', 'reading'), value: { name: 'Étude', color: 'MOSS' } },
    { substrate: 'number', uri: trackerUri('number', 'unnamed'), value: { name: '' } },
    { substrate: 'number', uri: trackerUri('number', 'numname'), value: { name: 7 } },
    { substrate: 'number', uri: '', value: { name: 'No uri' } },
    { substrate: 'number', uri: trackerUri('number', 'run'), value: { name: 'Run twin', color: 'kraft' } },
  ]
  const pool = trackerPool()
  const cases = []
  for (let k = 0; k < 40 * times; k++) {
    const all = pool
    const set = all.filter(() => r.chance(0.55))
    const byUri = new Map(set.map((t) => [t.uri, t]))
    const uris = [...all.map((t) => t.uri), 'at://gone/x/y', 'nope']
    const included = Array.from({ length: r.int(0, 6) }, () => r.pick(uris))
    const list = Array.from({ length: r.int(0, 8) }, () => r.pick(uris))
    const checkin = { id: 'c', name: r.pick(NAMES), trackers: list, schedule: r.pick([{ kind: 'times', count: 1 }, { kind: 'random', count: 2, days: [6, 7] }, { kind: 'anytime' }]) }
    const device = r.pick([{ times: ['20:30'] }, {}, { window: { from: '09:00', to: '17:00' } }])
    const index = (t) => set.indexOf(t)
    const toggles = []
    for (let n = 0; n < 4; n++) {
      const uri = r.pick(uris)
      const on = r.chance(0.6)
      toggles.push([uri, on, S.toggleIn(list, uri, on, byUri)])
    }
    cases.push({
      set: set.map((t) => all.indexOf(t)),
      ask: set.map((t) => [S.canAsk(t), S.notAskedWhy(t)]),
      included,
      choices: S.trackerChoices(set, included),
      list,
      order: S.orderRows(list, byUri).map((row) => ({ ...row, tracker: index(row.tracker) })),
      counts: S.trackerCounts(list, byUri),
      asked: S.askedTrackers(checkin, byUri).map(index),
      checkin,
      device,
      row: S.checkinRow(checkin, device, byUri),
      bare: S.checkinRow(checkin, device),
      toggles,
    })
  }
  return { pool: pool.map(trackerOut), cases }
}

function setupMoves(S) {
  // Moves.
  const moves = []
  const lists = [['a', 'b', 'c'], ['a', 'gone', 'b'], ['a'], [], ['a', 'a', 'b'], ['gone', 'a', 'gone', 'b', 'c', 'gone']]
  for (const l of lists) {
    for (const uri of ['a', 'b', 'c', 'gone', 'x']) {
      for (const delta of [-2, -1, 0, 1, 2]) {
        moves.push([l, uri, delta, false, S.moveIn(l, uri, delta)])
        moves.push([l, uri, delta, true, S.moveIn(l, uri, delta, (u) => u !== 'gone')])
      }
    }
  }
  const moved = [['Run', -1, 1, 6], ['Run', 1, 5, 6], ['Garden log', 0, 0, 1], ['', -3, 2, 3]].map((a) => [...a, S.movedWords(...a)])

  const savedLists = [
    [trackerUri('number', 'run'), trackerUri('number', 'run'), 'nope', trackerUri('number', 'water')],
    [`${SPACE}/${DID}/${NS}.number/p`, 'at://', 'AT://x/y/z', ' at://x/y/z', 'at://x/space/y', 'at://x/spaces/y'],
    [],
  ]
  const saved = savedLists.map((l) => [l, S.savedTrackerUris(l)])

  const crosses = []
  for (const from of ['22:00', '10:00', '00:00', '23:59', '', '7:00', '24:00']) for (const to of ['02:00', '20:00', '00:00', '22:00', '', '6:59']) crosses.push([from, to, S.windowCrossesMidnight({ from, to })])

  return { moves, moved, saved, crosses }
}

// The pause words at the moments and days of one zone.
function setupPauseZoned(m, zone, fail, { times = 1 } = {}) {
  const S = m.checkinSetup
  const r = random(zone === LONDON_ZONE ? 2026_10_26 : 2026_09_07)
  const nows = (zone === LONDON_ZONE
    ? [[2026, 9, 18, 20, 20], [2026, 9, 25, 1, 30], [2026, 2, 28, 23, 0], [2026, 11, 31, 23, 59], [2027, 0, 1, 0, 0], [2026, 2, 29, 3, 0]]
    : [[2026, 8, 5, 23, 30], [2026, 8, 6, 1, 0], [2026, 3, 4, 23, 30], [2026, 3, 5, 0, 30], [2026, 11, 31, 12, 0]]
  ).map(([y, mo, d, h, mi]) => new Date(y, mo, d, h, mi))
  const after = []
  for (const now of nows) for (const n of [0, 1, 2, 7, -1, -30, 365, 1e9]) after.push([now.getTime(), n, S.dayAfter(now, n)])
  const keys = [
    '2026-10-26', '2026-02-30', '2026-03-29', '2026-10-25', '2026-09-06', '2026-04-05', '2027-01-04', '0099-01-01', '1000-01-01', '9999-12-31',
    '2026-13-01', '2026-00-10', '2026-1-01', '', null, 'nope', '2024-02-29', '2025-02-29',
  ]
  const ends = keys.map((k) => [k, S.pauseEndFor(k)?.getTime() ?? null])
  const untils = [
    '2026-10-20T00:00:00.000Z', '2020-01-01T00:00:00Z', '2026-10-18T19:20:00.000Z', '2026-10-18T19:20:00.001Z', '2026-10-26T00:00:00',
    '2026-10-26', 'soon', '', '2027-01-04T00:00:00+01:00', '2026-09-06T04:00:00.000Z', null, 5,
  ]
  const states = []
  for (const now of nows) {
    for (const u of untils) {
      const st = S.pauseState({ value: u === null ? {} : { pausedUntil: u } }, now)
      states.push([now.getTime(), u, st.paused, st.until ? st.until.getTime() : null])
    }
  }
  const words = []
  const moments = [...nows, ...keys.map((k) => S.pauseEndFor(k)).filter(Boolean), new Date(2026, 9, 20, 14, 0), new Date(2027, 0, 4), new Date(2026, 9, 26, 0, 30)]
  for (let k = 0; k < 10 * times; k++) moments.push(new Date(r.int(2025, 2028), r.int(0, 11), r.int(1, 28), r.pick([0, 0, 1, 9, 23]), r.pick([0, 0, 30])))
  for (const until of moments) {
    for (const now of [nows[0], nows[3], null]) {
      for (const locale of ['en-GB', 'en-US']) words.push([until.getTime(), now ? now.getTime() : null, locale, S.untilWords(until, now, locale)])
    }
  }
  return { after, ends, states, words }
}

function remindersFixture(m, fail, { times = 1 } = {}) {
  const { reminders: R, push: P } = m
  const r = random(2026_10_18_2)
  const zones = ['Europe/London', 'Europe/Paris', '', null, 5, 'Nowhere/Land']
  const pauses = [null, '2026-10-20T00:00:00.000Z', 'soon', '', '2026-10-20T00:00', 5, '2026-10-20 00:00:00+01', '2026-10-20T00:00:00+0100']
  const schedules = []
  let before = null
  let against = null
  for (let k = 0; k < 160 * times; k++) {
    const c = r.chance(0.04) ? null : drawnCheckin(r, k)
    if (c && r.chance(0.1)) c.name = 'é'.repeat(r.int(60, 70)) + r.pick(['', ' ', '\u{1F600}'])
    const device = drawnDevice(r)
    const timezone = r.pick(zones)
    const pausedUntil = r.pick(pauses)
    const opts = { timezone, ...(pausedUntil !== null ? { pausedUntil } : {}) }
    const s = R.reminderSchedule(c, device, opts)
    schedules.push({
      checkin: c, device: device ?? null, timezone, pausedUntil,
      eligibility: R.reminderEligibility(c, device), schedule: s, print: R.reminderFingerprint(s), against, same: R.sameMoments(s, before),
    })
    const keep = r.chance(0.7)
    before = keep ? s : null
    against = keep ? k : null
  }

  const rows = []
  const pick = (r, list) => list[r.int(0, list.length - 1)]
  for (let k = 0; k < 300 * times; k++) {
    const input = {}
    const support = pick(r, [undefined, 'ok', 'ok', 'unsupported', 'ios-home-screen'])
    if (support !== undefined) input.support = support
    const eligibility = pick(r, [undefined, 'ok', 'ok', 'kind', 'no-time'])
    if (eligibility !== undefined) input.eligibility = eligibility
    const config = pick(r, [undefined, 'configured', 'configured', 'configured', 'loading', 'unconfigured', 'unknown'])
    if (config !== undefined) input.config = config
    const permission = pick(r, [undefined, 'default', 'granted', 'granted', 'denied', 'unsupported'])
    if (permission !== undefined) input.permission = permission
    const online = pick(r, [undefined, true, true, false])
    if (online !== undefined) input.online = online
    if (r.chance(0.6)) input.on = r.chance(0.6)
    if (r.chance(0.4)) input.pending = r.chance(0.5)
    const busy = pick(r, [undefined, undefined, null, 'on', 'off', 'x'])
    if (busy !== undefined) input.busy = busy
    if (r.chance(0.4)) input.endsOnSave = r.chance(0.5)
    rows.push([input, R.reminderRow(input)])
  }
  rows.push([null, R.reminderRow()])

  const privacy = ['times', 'random', 'count', 'anytime', null].map((k) => [k, R.reminderPrivacy(k)])
  const reminds = [
    { checkins: { evening: { remind: true } } }, { checkins: { evening: { times: ['20:30'] }, mood: { remind: false } } }, {}, null,
    { checkins: { a: { remind: 'true' } } }, { checkins: { a: {}, b: { remind: true } } }, { checkins: {} },
  ].map((s) => [s, R.deviceReminds(s)])

  const names = [
    'Evening', 'Evening check-in', 'Weekend review', 'AM meds', 'PT with Sam', 'Weekend Review', '', null, 'Check-in', '  morning Checkin ',
    'Evening  CHECK-IN', 'Evening check-in', 'Evening\tcheckin', 'Evening check in', 'Evening check-ins', 'Docheckin', 'check-in check-in',
    'A', 'Ab', 'Évening', 'eVENING', 'Evening check‑in', 'KKheck-in', '  ', 'Mood sample', 'CHECKIN',
  ]
  for (let k = 0; k < 60 * times; k++) {
    names.push(Array.from({ length: r.int(0, 14) }, () => r.pick([' ', 'c', 'h', 'e', 'k', '-', 'i', 'n', 'C', 'H', 'E', 'K', 'I', 'N', 'A', 'a', ' ', '\t', 'é', '　'])).join(''))
  }
  const texts = names.map((n) => [n, P.reminderText(n)])
  const ids = ['evening', 'mood-sample', 'a b', 'café', 'x/y?z#w', "!'()*", '\u{1F600}', '', 'Not OK']
  const payloads = ids.map((id) => [id, (({ url, tag }) => ({ url, tag }))(P.reminderPayload({ checkinId: id, name: 'Evening' }, { date: '2026-10-18', n: 1, at: 123 }))])
  const at = Date.parse('2026-10-18T19:30:00Z')
  const paused = []
  for (const p of [true, false, 'true', null]) {
    for (const until of [null, '2026-10-20T00:00:00Z', '2026-10-01T00:00:00Z', '2026-10-18T19:30:00.000Z', '2026-10-18T19:30:00.001Z', '2026-10-18T20:30', '2026-10-18T20:31', 'soon', '']) {
      for (const atMs of [at, at - 86400000, at + 86400000 * 3]) paused.push([p, until, atMs, P.isPausedAt({ paused: p, pausedUntil: until }, atMs)])
    }
  }
  return { schedules, rows, privacy, reminds, texts, payloads, paused }
}

// The zones the backend's bench walks, each with the days around its clock
// changes in 2026 (none for Kolkata and UTC: an ordinary week).
const PARITY_ZONES = {
  'Europe/London': ['2026-03-28', '2026-03-29', '2026-03-30', '2026-10-24', '2026-10-25', '2026-10-26'],
  'America/Santiago': ['2026-04-04', '2026-04-05', '2026-04-06', '2026-09-05', '2026-09-06', '2026-09-07'],
  'America/Los_Angeles': ['2026-03-07', '2026-03-08', '2026-03-09', '2026-10-31', '2026-11-01', '2026-11-02'],
  'America/St_Johns': ['2026-03-08', '2026-03-09', '2026-11-01', '2026-11-02'],
  'Australia/Lord_Howe': ['2026-04-04', '2026-04-05', '2026-04-06', '2026-10-03', '2026-10-04', '2026-10-05'],
  'Pacific/Chatham': ['2026-04-04', '2026-04-05', '2026-09-26', '2026-09-27'],
  'Asia/Kolkata': ['2026-10-17', '2026-10-18'],
  'Asia/Kathmandu': ['2026-10-18'],
  UTC: ['2026-10-18', '2026-12-31'],
}

function parityFixture(m, fail, { times = 1 } = {}) {
  const { reminders: R, push: P } = m
  const r = random(2026_03_29)
  const shapes = [
    [{ id: 'evening', name: 'Evening', trackers: [], schedule: { kind: 'times', count: 1 } }, { times: ['20:30'] }],
    [{ id: 'evening', name: 'Evening', trackers: [], schedule: { kind: 'times', count: 2, days: [6, 7] } }, { times: ['07:00', '20:30', '23:00'] }],
    [{ id: 'night', name: 'Night', trackers: [], schedule: { kind: 'times', count: 4 } }, { times: ['00:00', '01:30', '02:15', '02:30', '03:00', '23:59'] }],
    [{ id: 'mood-sample', name: 'Mood sample', trackers: [], schedule: { kind: 'random', count: 3, days: [1, 2, 3, 4, 5] } }, {}],
    [{ id: 'mood-sample', name: 'Mood sample', trackers: [], schedule: { kind: 'random', count: 3 } }, { window: { from: '22:00', to: '02:00' } }],
    [{ id: 'mood-sample', name: 'Mood sample', trackers: [], schedule: { kind: 'random', count: 24 } }, { window: { from: '06:00', to: '23:30' } }],
    [{ id: 'gap', name: 'Gap', trackers: [], schedule: { kind: 'random', count: 7 } }, { window: { from: '00:30', to: '03:30' } }],
    [{ id: 'late', name: 'Late', trackers: [], schedule: { kind: 'random', count: 5 } }, { window: { from: '23:30', to: '23:00' } }],
  ]
  for (let k = 0; k < 4 * times; k++) {
    const random_ = r.chance(0.5)
    const c = { id: `d${k}`, name: 'Drawn', trackers: [], schedule: { kind: random_ ? 'random' : 'times', count: r.int(1, 6), ...(r.chance(0.3) ? { days: [r.int(1, 7)] } : {}) } }
    // No window side of 24:00: checkin.js draws up to midnight there, while reminders.js
    // sends the default window, so the web app and its server already part (PushScheduleParityTests).
    const sides = CLOCKS.filter((t) => t !== '24:00')
    const d = random_ ? { window: { from: r.pick(sides), to: r.pick(sides) } } : { times: Array.from({ length: r.int(1, 6) }, () => r.pick(CLOCKS)) }
    shapes.push([c, d])
  }
  const moments = []
  for (const [zone, days] of Object.entries(PARITY_ZONES)) {
    for (const [checkin, device] of shapes) {
      const sent = R.reminderSchedule(checkin, device, { timezone: zone })
      if (!sent) continue
      const read = P.normalizeScheduleInput(JSON.parse(JSON.stringify(sent)))
      if (!read.ok) fail(`the backend refused ${JSON.stringify(sent)}: ${read.error}`)
      moments.push({ zone, checkin, device, schedule: sent, days: days.map((day) => [day, P.momentsForDay(read.schedule, day)]) })
    }
  }
  // check-reminders' own five cases, 21 days from Monday 12 October in London (04 §5.7).
  const bench = []
  const EVENING = { id: 'evening', name: 'Evening', trackers: [], schedule: { kind: 'times', count: 1 } }
  const MOOD = { id: 'mood-sample', name: 'Mood sample', trackers: [], schedule: { kind: 'random', count: 3, days: [1, 2, 3, 4, 5] } }
  for (const [checkin, device] of [
    [EVENING, { times: ['20:30'] }],
    [{ ...EVENING, schedule: { kind: 'times', count: 2, days: [6, 7] } }, { times: ['07:00', '20:30', '23:00'] }],
    [MOOD, {}],
    [MOOD, { window: { from: '22:00', to: '02:00' } }],
    [{ ...MOOD, schedule: { kind: 'random', count: 24 } }, { window: { from: '06:00', to: '23:30' } }],
  ]) {
    const sent = R.reminderSchedule(checkin, device, { timezone: LONDON_ZONE })
    const read = P.normalizeScheduleInput(JSON.parse(JSON.stringify(sent)))
    if (!read.ok) fail(`the backend refused ${JSON.stringify(sent)}: ${read.error}`)
    const days = []
    for (let i = 0, day = '2026-10-12'; i < 21; i++, day = P.addDays(day, 1)) days.push([day, P.momentsForDay(read.schedule, day)])
    bench.push({ zone: LONDON_ZONE, checkin, device, schedule: sent, days })
  }
  const instants = []
  const days = ['2026-10-18', '2026-03-29', '2026-10-25', '2026-03-08', '2026-11-01', '2026-09-06', '2026-04-05', '2026-10-04', '2026-02-30', '2026-12-31', 'nope']
  for (const [zone] of Object.entries(PARITY_ZONES)) {
    for (const day of days) for (const minutes of [0, 30, 90, 120, 150, 1439, 1440, 1500, 2879, -1]) instants.push([zone, day, minutes, P.zonedInstant(day, minutes, zone)])
  }
  const next = []
  const base = { checkinId: 'evening', name: 'Evening', kind: 'times', count: 2, days: [], times: ['07:00', '20:30'], window: null, paused: false, pausedUntil: null }
  const nextShapes = [
    { ...base, timezone: 'Europe/London' },
    { ...base, count: 1, times: ['20:30'], timezone: 'Europe/London' },
    { ...base, count: 1, times: ['07:00'], days: [1, 2, 3, 4, 5], timezone: 'Europe/London' },
    { ...base, count: 1, times: ['07:00'], days: [7], timezone: 'America/Los_Angeles' },
    { ...base, checkinId: 'night', kind: 'random', count: 3, times: [], window: { from: '22:00', to: '02:00' }, timezone: 'Europe/London' },
    { ...base, checkinId: 'night', kind: 'random', count: 3, times: [], window: { from: '22:00', to: '02:00' }, timezone: 'America/Santiago' },
    { ...base, count: 2, times: ['01:30', '02:30'], timezone: 'Australia/Lord_Howe' },
  ]
  const starts = ['2026-10-18T19:20:00Z', '2026-10-18T19:30:00Z', '2026-10-18T19:29:59.999Z', '2026-10-24T23:30:00Z', '2026-10-25T08:00:00Z', '2026-03-28T23:59:00Z', '2026-09-05T03:30:00Z', '2026-10-03T15:00:00Z', '2026-10-23T07:00:00Z', '2026-12-31T23:59:59.999Z']
  for (const s of nextShapes) {
    for (const t of starts) {
      const after = Date.parse(t)
      next.push([s, after, P.nextMoment(s, after)])
    }
  }
  const at = Date.parse('2026-10-18T19:30:00Z')
  const stale = [0, 1, 29 * 60000, 30 * 60000, 30 * 60000 + 1, 31 * 60000, -60000].map((d) => [at, at + d, P.isStale(at, at + d)])
  return { bench, moments, instants, next, stale }
}

async function setupRun(name, load, fail, more) {
  const m = await setupModules(load, fail)
  return { zone: SETUP_FIXTURES[name].zone || LONDON_ZONE, ...(await SETUP_FIXTURES[name].run(m, fail, more)) }
}

const SETUP_FIXTURES = {
  'js-checkin-setup': { run: setupFixture, depth: 2 },
  'js-checkin-setup-trackers': { run: setupTrackers, depth: 2 },
  'js-checkin-setup-pause': { run: (m, fail, more) => setupPauseZoned(m, LONDON_ZONE, fail, more), depth: 2 },
  'js-checkin-setup-pause-santiago': { run: (m, fail, more) => setupPauseZoned(m, SANTIAGO_ZONE, fail, more), zone: SANTIAGO_ZONE, depth: 2 },
  'js-reminders': { run: remindersFixture, depth: 2 },
  'js-reminders-parity': { run: parityFixture, depth: 2 },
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
  for (const [name, { zone = LONDON_ZONE, depth = 2 }] of Object.entries(SETUP_FIXTURES)) {
    fixture(name, () => setupRun(name, load, fail), { zone, depth })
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
export const names = [...Object.keys(FIXTURES), ...Object.keys(SETUP_FIXTURES)]
export const zoneOf = (name) => (FIXTURES[name] || SETUP_FIXTURES[name]).zone || LONDON_ZONE
export function build(name, { load, fail, times = 1 }) {
  return FIXTURES[name] ? run(name, load, fail, { times }) : setupRun(name, load, fail, { times })
}
