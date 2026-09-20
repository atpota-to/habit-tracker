// The landing page's SAMPLE WEEK — docs/multitrack.md §G "Landing".
//
// The logged-out page is the app: a board and a Log drawn by the real engines
// (`utils/timeline.js#marksFor`, `#logLines`, `#keptSummary`) over records in
// the store's own shapes — a tracker row `{ substrate, uri, rkey, value }` and
// entries `{ uri, rkey, value }` with the conventions trackerService keeps
// (number = one datapoint per day; time = seconds + startedAt/endedAt +
// category in `choice`; list = value 1 + `note`; dataset = NO value + `fields`;
// game = rounds + result; project = milestones on the record). Nothing here is
// a picture of a week: it is a week.
//
// Everything is dated RELATIVE TO `now`. The board's window is this calendar
// week (Mon–Sun, what the home board shows): the days before today carry a
// fixed weekday schedule, today carries what has "happened" by the clock, and
// the future is empty paper (rule 1). Last week carries the same schedule in
// full, so the Log's "yesterday" is never empty — a visitor on a Monday
// morning sees a fresh board with the playhead at its left edge and Sunday's
// lines under it, which is what the app looks like on a Monday morning. The
// one live thing is a clock on Reading that started 42 minutes ago
// (Week.dc.html's `0:42`).
//
// Pure: no store, no DOM, no network. `buildLandingSample(now)` is
// deterministic for a given `now`.

import { dayKey } from './timeline.js'

export const LANDING_DID = 'did:plc:sampleweek'
const NS = 'to.atpota.tracker'

/* ---- date maths (local time, like the rest of the engine) ---------------- */

function startOfDay(d) {
  const x = new Date(d)
  x.setHours(0, 0, 0, 0)
  return x
}
function addDays(d, n) {
  const x = new Date(d)
  x.setDate(x.getDate() + n)
  return x
}
// `hour` as a float: 12.17 = 12:10, the way the artboards write their times.
function atHour(day, hour) {
  const d = startOfDay(day)
  d.setMilliseconds(Math.round(hour * 3600 * 1000))
  return d
}
// The Monday of the week `d` falls in.
function mondayOf(d) {
  const x = startOfDay(d)
  return addDays(x, -((x.getDay() + 6) % 7))
}

/* ---- the schedule ---------------------------------------------------------
   Indexed by weekday, Mon = 0 … Sun = 6, so the board has the same shape for
   everyone who opens it on a Wednesday. */

// Water, past days: the artboard's [7, 8, 8, 7, 8, …] glasses.
const WATER = [7, 8, 8, 7, 8, 6, 7]
// Run: three runs a week, 20 km wanted (Week.dc.html: 8.1 Wed, 6.1 Fri), and
// the Sunday one lands the week exactly on its target.
const RUNS = { 2: 8.1, 4: 6.1, 6: 5.8 }
// Garden log notes (Week.dc.html: "Mulched" Wed, "Staked" Fri).
const NOTES = {
  0: [17.5, 'Sowed winter lettuce under the cloche'],
  2: [16.75, 'Mulched the beds'],
  4: [18.67, 'Staked tomatoes'],
  6: [10.25, 'Picked the first beans'],
}
// Strength log sessions (Solo-Dataset.dc.html: Mon, Wed, Fri).
const LIFTS = {
  0: [
    ['Squat', 3, 5, 80],
    ['Press', 3, 5, 45],
    ['Row', 3, 8, 60],
  ],
  2: [
    ['Bench', 3, 5, 70],
    ['Row', 3, 8, 60],
  ],
  4: [
    ['Deadlift', 1, 5, 120],
    ['Squat', 3, 5, 82.5],
    ['Chin-up', 3, 6, null],
  ],
}
// Cribbage: [opponent, [[mine, theirs] per hand]].
const MATCHES = {
  1: ['Ada', [[24, 18], [31, 27], [30, 22], [36, 41]]],
  3: ['Ada', [[19, 28], [22, 33], [27, 30], [24, 35]]],
  5: ['Sam', [[28, 21], [33, 24], [29, 31], [31, 26]]],
}
// Kitchen reno: nine steps, five done (Solo-Project.dc.html), as day offsets
// from today. The last finished step landed yesterday, so the Log has it.
const MILESTONES = [
  ['Demo', -97, true],
  ['Electrics', -76, true],
  ['Plumbing', -48, true],
  ['Cabinets in', -30, true],
  ['Worktop', -1, true],
  ['Splashback', 4, false],
  ['Paint', 21, false],
  ['Flooring', 31, false],
  ['Snag list', 41, false],
]

/**
 * The sample account: seven tracks, one of every substrate (number twice: a
 * figure and a count), last week's and this week's entries up to `now`, and a
 * running clock.
 *
 * @param {Date} [now]
 * @returns {{ trackers: Array, entriesByTracker: Object, runningTimer: Object, monday: Date }}
 */
export function buildLandingSample(now = new Date()) {
  const iso = (d) => new Date(d).toISOString()
  const uriOf = (collection, rkey) => `at://${LANDING_DID}/${NS}.${collection}/${rkey}`
  const monday = mondayOf(now)
  const todayKey = dayKey(now)
  // Weekday `i` (Mon = 0) of week `w` (0 = this week, -1 = last week).
  const day = (w, i) => addDays(monday, 7 * w + i)
  const WEEKS = [-1, 0]
  const created = addDays(monday, -60)

  const trackers = []
  const entriesByTracker = {}
  let seq = 0

  function track(substrate, rkey, value) {
    const t = {
      substrate,
      uri: uriOf(substrate, rkey),
      rkey,
      value: { $type: `${NS}.${substrate}`, ...value, createdAt: iso(created), updatedAt: iso(created) },
    }
    trackers.push(t)
    entriesByTracker[t.uri] = []
    return t
  }

  // An entry lands only if it has happened: the future is empty paper.
  function entry(t, when, value) {
    if (!(when <= now)) return null
    const rkey = `sample${String(++seq).padStart(3, '0')}`
    const e = {
      uri: uriOf('entry', rkey),
      rkey,
      value: { $type: `${NS}.entry`, tracker: t.uri, visibility: 'public', createdAt: iso(when), ...value },
    }
    entriesByTracker[t.uri].push(e)
    return e
  }

  const numberEntry = (t, d, hour, real) =>
    entry(t, atHour(d, hour), {
      trackerKind: 'number',
      date: dayKey(d),
      value: Math.round(real * 10 ** (t.value.scale || 0)),
    })

  // A session belongs wholly to its start's day and is written when it ends.
  // Nothing may overlap the clock that is running now, so a session that
  // would still be going 42 minutes ago is left out.
  const clockStart = new Date(now.getTime() - 42 * 60 * 1000)
  function session(t, d, hour, mins, category) {
    const start = atHour(d, hour)
    const end = new Date(start.getTime() + mins * 60 * 1000)
    if (!(end <= clockStart)) return
    entry(t, end, {
      trackerKind: 'time',
      date: dayKey(start),
      value: mins * 60,
      startedAt: iso(start),
      endedAt: iso(end),
      choice: category,
    })
  }

  /* ---- 1. Reading (time · clock) ---------------------------------------- */
  const reading = track('time', 'reading', {
    name: 'Reading',
    description: 'Fiction, papers, and twenty minutes with the kid.',
    inputMethod: 'clock',
    categories: ['Fiction', 'Papers', 'With kid'],
    color: 'slate',
    // 30 minutes a day: a reach on the daily total.
    goal: {
      type: 'reach',
      basis: 'value',
      aggregation: 'mean',
      direction: 'increase',
      targetValue: 30 * 60,
      cadence: { frequency: 'daily' },
    },
    visibility: 'public',
  })
  for (const w of WEEKS) {
    for (let i = 0; i < 7; i++) {
      session(reading, day(w, i), 7.33, 25, 'Fiction')
      if (i % 2 === 0) session(reading, day(w, i), 12.17, 35, 'Papers')
      else session(reading, day(w, i), 20.5, 20, 'With kid')
    }
  }

  /* ---- 2. Run (number · value, 20 km a week) ----------------------------- */
  const run = track('number', 'run', {
    name: 'Run',
    description: 'Road and trail. Distance only.',
    inputMethod: 'value',
    unit: 'km',
    scale: 1,
    color: 'brick',
    goal: {
      type: 'reach',
      basis: 'value',
      aggregation: 'sum',
      direction: 'increase',
      targetValue: 200,
      period: 'week',
      scope: 'current',
      cadence: { frequency: 'weekly' },
    },
    visibility: 'public',
  })
  for (const w of WEEKS) for (const [i, km] of Object.entries(RUNS)) numberEntry(run, day(w, Number(i)), 7.52, km)

  /* ---- 3. Water (number · counter, 8 a day) ------------------------------ */
  const water = track('number', 'water', {
    name: 'Water',
    inputMethod: 'counter',
    unit: 'glasses',
    scale: 0,
    color: 'mustard',
    goal: {
      type: 'reach',
      basis: 'value',
      aggregation: 'latest',
      direction: 'increase',
      targetValue: 8,
      cadence: { frequency: 'daily' },
    },
    visibility: 'public',
  })
  for (const w of WEEKS) {
    for (let i = 0; i < 7; i++) {
      const d = day(w, i)
      if (dayKey(d) !== todayKey) {
        numberEntry(water, d, 7.08, WATER[i])
        continue
      }
      // Today's count grows with the clock: one glass by 07:05, then one
      // every two hours, and the record's time is the last tap's.
      const h = now.getHours() + now.getMinutes() / 60
      const n = Math.max(0, Math.min(8, Math.floor((h - 5) / 2)))
      if (n > 0) numberEntry(water, d, 7.08 + (n - 1) * 2, n)
    }
  }

  /* ---- 4. Garden log (list · note) --------------------------------------- */
  const garden = track('list', 'garden', {
    name: 'Garden log',
    description: 'What went in, what came out, what the slugs got.',
    inputMethod: 'note',
    color: 'moss',
    visibility: 'public',
  })
  for (const w of WEEKS) {
    for (const [i, [hour, text]] of Object.entries(NOTES)) {
      const d = day(w, Number(i))
      entry(garden, atHour(d, hour), { trackerKind: 'list', date: dayKey(d), value: 1, note: text })
    }
  }

  /* ---- 5. Strength log (dataset · form) ---------------------------------- */
  const strength = track('dataset', 'strength', {
    name: 'Strength log',
    description: 'Exercise, sets, reps, weight. Volume is computed.',
    inputMethod: 'form',
    color: 'plum',
    fields: [
      { key: 'exercise', label: 'Exercise', type: 'text', required: true },
      { key: 'sets', label: 'Sets', type: 'number', scale: 0 },
      { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
      { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 },
    ],
    rollups: [{ key: 'volume', label: 'Volume', expr: 'sets * reps * weight', unit: 'kg', scale: 0 }],
    visibility: 'public',
  })
  for (const w of WEEKS) {
    for (const [i, rows] of Object.entries(LIFTS)) {
      const d = day(w, Number(i))
      rows.forEach(([exercise, sets, reps, weight], k) => {
        const fields = [
          { key: 'exercise', text: exercise },
          { key: 'sets', value: sets },
          { key: 'reps', value: reps },
        ]
        if (weight != null) fields.push({ key: 'weight', value: Math.round(weight * 10) })
        entry(strength, atHour(d, 20.25 + k * 0.05), { trackerKind: 'dataset', date: dayKey(d), fields })
      })
    }
  }

  /* ---- 6. Cribbage (game · scorecard) ------------------------------------ */
  const cribbage = track('game', 'cribbage', {
    name: 'Cribbage',
    description: 'Friday nights, 121 up.',
    inputMethod: 'scorecard',
    format: 'versus',
    entryMode: 'generic',
    roundFields: [{ key: 'points', label: 'Points', type: 'number', scale: 0 }],
    scoring: { key: 'points', aggregation: 'sum', direction: 'high' },
    resultMode: 'derived',
    visibility: 'public',
  })
  for (const w of WEEKS) {
    for (const [i, [opponent, hands]] of Object.entries(MATCHES)) {
      const start = atHour(day(w, Number(i)), 20)
      const end = new Date(start.getTime() + 55 * 60 * 1000)
      const mine = hands.reduce((n, h) => n + h[0], 0)
      const theirs = hands.reduce((n, h) => n + h[1], 0)
      entry(cribbage, end, {
        trackerKind: 'game',
        date: dayKey(start),
        rounds: hands.map(([a, b], k) => ({
          index: k,
          fields: [{ key: 'points', value: a }],
          oppFields: [{ key: 'points', value: b }],
        })),
        startedAt: iso(start),
        endedAt: iso(end),
        opponent,
        result: mine > theirs ? 'win' : mine < theirs ? 'loss' : 'draw',
        value: mine,
      })
    }
  }

  /* ---- 7. Kitchen reno (project) ----------------------------------------- */
  track('project', 'kitchen', {
    name: 'Kitchen reno',
    description: 'Nine steps. Five done.',
    color: 'kraft',
    startDate: iso(addDays(startOfDay(now), -99)),
    targetDate: iso(addDays(startOfDay(now), 41)),
    milestones: MILESTONES.map(([title, rel, done], i) => {
      const due = atHour(addDays(startOfDay(now), rel), 12.5)
      return {
        id: `step${i + 1}`,
        title,
        order: i,
        weight: 1,
        dueDate: iso(due),
        ...(done ? { done: true, doneAt: iso(due) } : { done: false }),
      }
    }),
    visibility: 'public',
  })

  // Entries in the order the store keeps them: by (date, createdAt).
  for (const list of Object.values(entriesByTracker)) {
    list.sort(
      (a, b) =>
        String(a.value.date).localeCompare(String(b.value.date)) ||
        String(a.value.createdAt).localeCompare(String(b.value.createdAt))
    )
  }

  const runningTimer = {
    trackerUri: reading.uri,
    startedAt: iso(clockStart),
    category: 'Papers',
    note: null,
  }

  return { trackers, entriesByTracker, runningTimer, monday }
}

export default buildLandingSample
