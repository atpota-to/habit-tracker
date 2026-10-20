// The landing page's sample week (plan P6.1; screens/landing, utils/landingModel.js):
// Alex Rivera's week from the Concept D artboards (the preview fixture's week,
// data-map §10.4) in the store's own record shapes: a tracker row
// `{ substrate, uri, rkey, value }` and entries `{ uri, rkey, value }` with the
// conventions trackerService keeps (number = one datapoint per day; time =
// seconds + startedAt/endedAt + category in `choice`; list = value 1 + `note`;
// dataset = NO value + `fields`; project = milestones on the record), plus the
// two check-ins and their occurrence records, so the landing can run Home's
// own models over it. Nothing here is a picture of a week: it is a week.
//
// Everything is dated RELATIVE TO `now`, and nothing is dated after it. The
// landing builds it at `landingMoment(now)`, the Sunday evening on or before
// the visit, so the calendar week Home's models read is always full: a
// visitor on a Monday sees the same whole week as one on a Sunday.
//
// Pure: no store, no DOM, no network. `buildLandingWeek(now)` is
// deterministic for a given `now` (scripts/check-welcome.mjs pins it).

import { dayKey } from './dates.js'

const NS = 'to.atpota.tracker'

/* ---- date maths (local time) --------------------------------------------- */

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

/* ==========================================================================
   Concept D: Alex Rivera's week, for the landing (P6.1)
   ========================================================================== */

// Figures by day OFFSET back from today (index 1 = yesterday … 13). The
// landing always builds at a Sunday (landingMoment), where the first seven
// read as the artboards' week does (D1, DD1); built on another day the
// board's Monday-to-Sunday week only has the days up to today.
const W_WATER = [null, 8, 8, 6, 8, 7, 8, 7, 8, 7, 8, 6, 8, 7]
const W_STRETCH = [null, 1, 1, 1, 1, 1, 0, 1, 1, 1, 0, 1, 1, 1]
const W_MOOD = [null, 4, 4, 3, 2, 4, 3, 3, 4, 4, 2, 3, 4, 3]
const W_RUN = { 1: 6.1, 3: 8.0, 8: 5.2, 10: 8.4, 12: 6.0 }
const W_WEIGHT = [71.4, 71.5, 71.6, 71.6, 71.7, 71.9, 71.8, 72.0, 71.9, 72.1, 72.0, 72.2, 72.1, 72.3]
// Reading minutes by offset; 0 is today's, and today's land only once they've happened.
const W_READING = { 1: 80, 3: 30, 4: 55, 6: 40, 7: 45, 9: 35, 10: 50, 12: 25, 13: 60 }
const W_TODAY_READING = [
  [7.5, 25, 'Fiction'],
  [12.5, 41, 'Non-fiction'],
]
const W_LIFTS = {
  3: [
    ['Squat', 5, 5, 80],
    ['Bench', 5, 5, 55],
  ],
  6: [
    ['Squat', 5, 5, 77.5],
    ['Row', 3, 8, 60],
  ],
  10: [['Deadlift', 1, 5, 120]],
  13: [
    ['Squat', 5, 5, 75],
    ['Press', 3, 5, 40],
  ],
}
const W_NOTES = {
  3: 'Garlic in, bed three. Mulched with the last of the straw.',
  5: 'Lifted the last potatoes.',
  10: 'Sowed winter lettuce under the cloche.',
}
const W_STEPS = [
  ['Demo', -97, true],
  ['Electrics', -76, true],
  ['Plumbing', -48, true],
  ['Cabinets in', -30, true],
  ['Worktop', -3, true],
  ['Splashback', 9, false],
  ['Paint', 21, false],
  ['Flooring', 31, false],
  ['Snag list', 41, false],
]
// The evening check-in has been kept every evening this far back (D1's
// "23-day streak"); the morning one was set up two weeks ago.
const W_EVENING_DAYS = 23
const W_MORNING_DAYS = 13

/** The sample account's DID, so nothing in the sample is mistaken for a real one. */
export const LANDING_WEEK_DID = 'did:plc:samplelanding'

/** The sample's hour and minute: the artboards' 20:20, ten minutes before the evening check-in asks. */
export const LANDING_TIME = [20, 20]

/**
 * The moment the landing's sample is drawn at: the Sunday on or before `now`
 * (local), at 20:20. Home's models read the calendar week (Monday to today),
 * so a sample drawn at the visit itself would be one day full on a Monday;
 * drawn at its Sunday it is always a whole week, and the same all week long.
 * A Sunday visit before 20:20 gets that evening. An invalid `now` is read as
 * the current time.
 */
export function landingMoment(now = new Date()) {
  const base = now instanceof Date && Number.isFinite(now.getTime()) ? now : new Date()
  const d = startOfDay(base)
  d.setDate(d.getDate() - d.getDay())
  d.setHours(LANDING_TIME[0], LANDING_TIME[1], 0, 0)
  return d
}

/**
 * The landing's sample account: ten trackers in the store's own record shapes
 * (Water, Stretch, Mood, Run, Strength, Garden log in the evening check-in;
 * Meditate and Weight in the morning one; Reading and Kitchen reno in none),
 * two weeks of entries up to `now`, the check-ins record, this device's times
 * and the occurrence records behind the evening's 23-day streak. Tonight's
 * evening check-in hasn't happened, so it is always "6 to go"; the morning
 * one and today's water and reading fill in as the clock passes them.
 * Deterministic for a given `now`.
 *
 * @param {Date} [now]
 * @returns {{ did, trackers, entriesByTracker, checkins, checkinRecords, device, today }}
 */
export function buildLandingWeek(now = new Date()) {
  const iso = (d) => new Date(d).toISOString()
  const did = LANDING_WEEK_DID
  const uriOf = (collection, rkey) => `at://${did}/${NS}.${collection}/${rkey}`
  const today = startOfDay(now)
  const dayAt = (offset) => addDays(today, -offset)
  const created = addDays(today, -90)
  const trackers = []
  const entriesByTracker = {}
  let seq = 0

  function track(substrate, rkey, value) {
    const t = {
      substrate,
      uri: uriOf(substrate, rkey),
      rkey,
      cid: null,
      value: { $type: `${NS}.${substrate}`, visibility: 'public', ...value, createdAt: iso(created), updatedAt: iso(created) },
    }
    trackers.push(t)
    entriesByTracker[t.uri] = []
    return t
  }
  // An entry lands only once it has happened: nothing is dated after now.
  function entry(t, when, value) {
    if (!(when <= now)) return null
    const rkey = `week${String(++seq).padStart(4, '0')}`
    const e = {
      uri: uriOf('entry', rkey),
      rkey,
      value: { $type: `${NS}.entry`, tracker: t.uri, visibility: t.value.visibility, createdAt: iso(when), ...value },
    }
    entriesByTracker[t.uri].push(e)
    return e
  }
  const number = (t, offset, hour, real) =>
    entry(t, atHour(dayAt(offset), hour), {
      trackerKind: 'number',
      date: dayKey(dayAt(offset)),
      value: Math.round(real * 10 ** (t.value.scale || 0)),
    })

  const water = track('number', 'water', {
    name: 'Water',
    prompt: 'How many glasses of water today?',
    inputMethod: 'counter',
    unit: 'glasses',
    scale: 0,
    color: 'slate',
    goal: { type: 'reach', basis: 'value', aggregation: 'latest', direction: 'increase', targetValue: 8, cadence: { frequency: 'daily' } },
  })
  const stretch = track('number', 'stretch', {
    name: 'Stretch',
    prompt: 'Did you stretch today?',
    inputMethod: 'toggle',
    scale: 0,
    color: 'moss',
    goal: { type: 'streak', cadence: { frequency: 'daily' } },
  })
  const mood = track('number', 'mood', {
    name: 'Mood',
    prompt: 'How was today, overall?',
    inputMethod: 'rating',
    scale: 0,
    rating: { min: 1, max: 5, labels: ['Awful', 'Low', 'Okay', 'Good', 'Great'] },
    color: 'plum',
    visibility: 'unlisted',
  })
  const run = track('number', 'run', {
    name: 'Run',
    prompt: 'How far did you run?',
    inputMethod: 'value',
    unit: 'km',
    scale: 1,
    color: 'brick',
    presets: [
      { id: 'easy', label: '5 km', value: 50, op: 'set' },
      { id: 'long', label: '10 km', value: 100, op: 'set' },
    ],
    goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 200, period: 'week', scope: 'current', cadence: { frequency: 'weekly' } },
  })
  const strength = track('dataset', 'strength', {
    name: 'Strength',
    prompt: 'Did you train today?',
    inputMethod: 'form',
    color: 'kraft',
    fields: [
      { key: 'exercise', label: 'Exercise', type: 'text', required: true },
      { key: 'sets', label: 'Sets', type: 'number', scale: 0 },
      { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
      { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 },
    ],
    rollups: [{ key: 'volume', label: 'Volume', expr: 'sets * reps * weight', unit: 'kg', scale: 0 }],
    goal: { type: 'streak', basis: 'count', cadence: { frequency: 'weekly', timesPerPeriod: 3 } },
  })
  const garden = track('list', 'garden', {
    name: 'Garden log',
    prompt: 'Anything from the garden today?',
    inputMethod: 'note',
    color: 'mustard',
  })
  const meditate = track('number', 'meditate', {
    name: 'Meditate',
    prompt: 'Did you meditate this morning?',
    inputMethod: 'toggle',
    scale: 0,
    color: 'moss',
    goal: { type: 'streak', cadence: { frequency: 'daily' } },
  })
  const weight = track('number', 'weight', {
    name: 'Weight',
    prompt: 'What did you weigh this morning?',
    inputMethod: 'value',
    unit: 'kg',
    scale: 1,
  })
  const reading = track('time', 'reading', {
    name: 'Reading',
    prompt: 'How long did you read?',
    inputMethod: 'clock',
    categories: ['Fiction', 'Non-fiction'],
    color: 'mustard',
  })
  track('project', 'kitchen', {
    name: 'Kitchen reno',
    color: 'kraft',
    startDate: iso(addDays(today, -99)),
    targetDate: iso(addDays(today, 41)),
    milestones: W_STEPS.map(([title, rel, done], i) => {
      const due = atHour(addDays(today, rel), 12.5)
      return { id: `step${i + 1}`, title, order: i, weight: 1, dueDate: iso(due), ...(done ? { done: true, doneAt: iso(due) } : { done: false }) }
    }),
  })

  for (let o = 13; o >= 1; o--) {
    number(water, o, 21.0, W_WATER[o])
    number(stretch, o, 21.02, W_STRETCH[o])
    number(mood, o, 21.03, W_MOOD[o])
    if (W_RUN[o] != null) number(run, o, 21.04, W_RUN[o])
    number(meditate, o, 7.2, 1)
    number(weight, o, 7.08, W_WEIGHT[o])
    const lifts = W_LIFTS[o]
    if (lifts) {
      lifts.forEach(([exercise, sets, reps, kg], k) => {
        const fields = [
          { key: 'exercise', text: exercise },
          { key: 'sets', value: sets },
          { key: 'reps', value: reps },
          { key: 'weight', value: Math.round(kg * 10) },
        ]
        entry(strength, atHour(dayAt(o), 21.05 + k * 0.01), { trackerKind: 'dataset', date: dayKey(dayAt(o)), fields })
      })
    }
    if (W_NOTES[o]) entry(garden, atHour(dayAt(o), 21.1), { trackerKind: 'list', date: dayKey(dayAt(o)), value: 1, note: W_NOTES[o] })
    if (W_READING[o]) session(o, 22, W_READING[o], o % 3 ? 'Fiction' : 'Non-fiction')
  }
  // Today: the morning check-in at 07:05 to 07:12, water through the day (one
  // glass by 08:00, then one every two hours, five at most before the
  // evening asks), reading at breakfast and lunch.
  number(weight, 0, 7.08, W_WEIGHT[0])
  number(meditate, 0, 7.2, 1)
  const h = now.getHours() + now.getMinutes() / 60
  const glasses = Math.max(0, Math.min(5, Math.floor((h - 8) / 2) + 1))
  if (glasses > 0) number(water, 0, 8 + (glasses - 1) * 2, glasses)
  for (const [hour, mins, category] of W_TODAY_READING) session(0, hour, mins, category)

  function session(offset, hour, mins, category) {
    const start = atHour(dayAt(offset), hour)
    const end = new Date(start.getTime() + mins * 60 * 1000)
    entry(reading, end, { trackerKind: 'time', date: dayKey(start), value: mins * 60, startedAt: iso(start), endedAt: iso(end), choice: category })
  }

  for (const list of Object.values(entriesByTracker)) {
    list.sort((a, b) => String(a.value.date).localeCompare(String(b.value.date)) || String(a.value.createdAt).localeCompare(String(b.value.createdAt)))
  }

  const EVENING = [water, stretch, mood, run, strength, garden]
  const MORNING = [meditate, weight]
  const t0 = iso(created)
  const checkins = {
    uri: uriOf('checkins', 'self'),
    rkey: 'self',
    cid: null,
    value: {
      $type: `${NS}.checkins`,
      checkins: [
        { id: 'morning', name: 'Morning', trackers: MORNING.map((t) => t.uri), schedule: { kind: 'times', count: 1 } },
        { id: 'evening', name: 'Evening', trackers: EVENING.map((t) => t.uri), schedule: { kind: 'times', count: 1 } },
      ],
      createdAt: t0,
      updatedAt: t0,
    },
  }
  const device = { morning: { times: ['07:00'], window: null, remind: false }, evening: { times: ['20:30'], window: null, remind: false } }

  // One occurrence record per check-in kept: a tracker with an entry that
  // day was answered, one without was a real "no" (skipped).
  const checkinRecords = []
  function occurrence(id, offset, members, startHour, finishHour) {
    const d = dayAt(offset)
    const finishedAt = atHour(d, finishHour)
    if (!(finishedAt <= now)) return
    const date = dayKey(d)
    const answered = []
    const skipped = []
    for (const t of members) {
      if (entriesByTracker[t.uri].some((e) => e.value.date === date)) answered.push(t.uri)
      else skipped.push(t.uri)
    }
    const rkey = `${id}-${date}-1`
    checkinRecords.push({
      uri: uriOf('checkin', rkey),
      rkey,
      cid: null,
      value: { $type: `${NS}.checkin`, checkin: id, date, n: 1, answered, skipped, startedAt: iso(atHour(d, startHour)), finishedAt: iso(finishedAt) },
    })
  }
  for (let o = W_EVENING_DAYS; o >= 1; o--) occurrence('evening', o, EVENING, 20.98, 21.15)
  for (let o = W_MORNING_DAYS; o >= 0; o--) occurrence('morning', o, MORNING, 7.05, 7.2)

  return { did, trackers, entriesByTracker, checkins, checkinRecords, device, today: dayKey(now) }
}
