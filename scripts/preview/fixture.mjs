// Headless-preview fixture: a whole fake PDS repo for one user, dated RELATIVE
// to a `now` you pass in, so screenshots always look like "this week".
//
// The record shapes are the real ones — `$type`s from lexicons/, the substrate
// vocabulary from src/constants/kinds.js, the entry conventions from
// src/services/trackerService.js and src/state/trackerStore.js §4.5:
//   number  → ONE entry per (tracker, date), deterministic per-day rkey
//   time    → many per day, TID rkey, value = whole SECONDS, choice = category
//   list    → many per day, TID rkey, value = 1, text in `note`
//   dataset → many per day, TID rkey, NO `value`, row data in `fields[]`
//   project → no entries at all; milestones are embedded in the record
// and the check-in records from lexicons/to.atpota.tracker.checkin{s,}.json:
//   checkins → the setup singleton (rkey `self`): ids, names, ordered trackers,
//              schedule SHAPES; never a clock time (decision D-1)
//   checkin  → one per occurrence, rkey `<id>-<YYYY-MM-DD>-<n>` (D-2)
// The clock times, the random window and Later live on the device, so they are
// returned as `storage` (localStorage key → string) for the harness to seed.
//
// Sample content mirrors the Concept D artboards (docs/design/artboards/, and
// the table in docs/design/data-map.md §10.4): Alex Rivera's week. Their "now"
// is Sunday 18 October 2026, 20:20, ten minutes before the evening check-in
// asks, so every figure below is a whole-day offset back from `now` (today = 0,
// yesterday = 1 …) with the week running Mon(6) … Sun(0). The figures only
// read as the artboards do when `now` is a Sunday evening; on any other day the
// same data slides under different weekday labels.
//
// Everything is deterministic: same `did` + same `now` (+ same `variant`) ⇒
// byte-identical output.

import { createHash } from 'node:crypto'
import { APP_NAME } from '../../src/constants/app.js'

export const NS = 'to.atpota.tracker'
export const C = {
  number: `${NS}.number`,
  time: `${NS}.time`,
  list: `${NS}.list`,
  dataset: `${NS}.dataset`,
  game: `${NS}.game`,
  project: `${NS}.project`,
  entry: `${NS}.entry`,
  folder: `${NS}.folder`,
  challenge: `${NS}.challenge`,
  challengeParticipant: `${NS}.challengeParticipant`,
  comment: `${NS}.comment`,
  follow: `${NS}.follow`,
  like: `${NS}.like`,
  block: `${NS}.block`,
  dashboard: `${NS}.dashboard`,
  dashboardWidget: `${NS}.dashboard.widget`,
  preferences: `${NS}.preferences`,
  progress: `${NS}.progress`,
  referral: `${NS}.referral`,
  profile: `${NS}.profile`,
  timer: `${NS}.timer`,
  checkins: `${NS}.checkins`,
  checkin: `${NS}.checkin`,
}

// The identity the harness signs in as. Not a real DID — nothing resolves it.
// The handle and name are the artboards' account.
export const PREVIEW_DID = 'did:plc:preview7harness7fixturez'
export const PREVIEW_HANDLE = 'alexrivera.bsky.social'
export const PREVIEW_DISPLAY_NAME = 'Alex Rivera'

// The artboards' moment, local wall-clock time (data-map §10.4): Sunday 18
// October 2026, 20:20, ten minutes before the evening check-in asks. shoot.mjs
// builds the fixture at this moment and pins the browser clock to it unless
// told otherwise (--now, --clock), so the figures read as the artboards do.
export const ARTBOARD_NOW = '2026-10-18T20:20'

// The people around Alex in the artboards (D1, D11, D13, D15, DD1, DD5). Not
// real DIDs. The account follows the first three; the rest are in the Autumn
// kilometres standings or suggested from Bluesky. Their own records are
// served only with --social or --logged-out (socialFixture.mjs builds on this
// list); the default harness keeps the AppView dark and their repos unread.
export const FRIENDS = [
  { key: 'mira', did: 'did:plc:preview7friend7mira', handle: 'miraokafor.bsky.social', displayName: 'Mira Okafor' },
  { key: 'jonas', did: 'did:plc:preview7friend7jonas', handle: 'jonasberg.bsky.social', displayName: 'Jonas Berg' },
  { key: 'sam', did: 'did:plc:preview7friend7sam', handle: 'samlee.bsky.social', displayName: 'Sam Lee' },
  { key: 'ana', did: 'did:plc:preview7friend7ana', handle: 'anaruiz.bsky.social', displayName: 'Ana Ruiz' },
  { key: 'tomas', did: 'did:plc:preview7friend7tomas', handle: 'tomaskral.bsky.social', displayName: 'Tomas Kral' },
  { key: 'priya', did: 'did:plc:preview7friend7priya', handle: 'priyanair.bsky.social', displayName: 'Priya Nair' },
  { key: 'ben', did: 'did:plc:preview7friend7ben', handle: 'benortiz.bsky.social', displayName: 'Ben Ortiz' },
]
export const FOLLOWING = ['mira', 'jonas', 'sam']
// "Blocked accounts 2" (D16).
export const BLOCKED = [
  { did: 'did:plc:preview7blocked7one', handle: 'blocked-one.preview.test' },
  { did: 'did:plc:preview7blocked7two', handle: 'blocked-two.preview.test' },
]

// The localStorage keys src/state/checkinDevice.js reads (CHECKIN_DEVICE_KEYS
// there). A copy, not an import: this file stays plain Node with no app or
// React imports. Keep the two in step.
export const CHECKIN_DEVICE_KEYS = {
  settings: (did) => `tracker-checkin-device-${did}`,
  later: (did) => `tracker-checkin-later-${did}`,
  // Device-wide, not per account; absent means on. Never in `storage`: the
  // harness writes '0' only for `--no-shortcuts`.
  shortcuts: 'tracker-keyboard-shortcuts',
}

// What `opts.variant` accepts (comma-separate to combine, e.g.
// 'random-due,count'). data-map.md §10.4 says which artboard each one shoots.
//   artboard      the default: Sunday 20:20, morning done, the evening to do
//   evening:<k>   tonight's evening started 20:31, the first k (0-6) answered,
//                 not finished (DD2 is k = 2, D2b k = 3, D2c k = 4)
//   evening:done  five answered, finished 21:14, Garden log put off for Later (D3, D1b)
//   no-checkins   no check-ins record and no occurrences
//   random-due    the random Mood check-in is not paused
//   count         plus a "Weigh in" check-in, twice a week, done once this week
//   first-run     no onboardedAt and nothing else: the first-run flow (D0a, D0b)
//   legacy-extra  plus the Cribbage scorecard and a running clock on Reading
//   depth         plus Game night (points, a match in play against Sam), Darts
//                 (cricket, a match in play against Jonas), and three linked
//                 steps on Kitchen reno (to Run, to Meditate, and one whose
//                 tracker is gone): P6.5, P6.6
//   double-stop   plus a double stop on today's Reading (one clock, stopped on
//                 two devices at 19:40 and 19:52): P6.4
//   journal       Garden log entries with titles and photos (alt text, no
//                 bytes), a photo on the newest Strength row, plus "Sky", a
//                 pick-a-word list: P6.7
//   dashboards    two custom boards: "Weekly review" (five charts) and
//                 "Garden" (one): P6.8
//   connected     records from other apps in the repo (Bluesky posts, likes
//                 and follows, teal.fm plays, a statusphere app) and "Posts",
//                 a tracker counting the posts since 12 days ago: P6.9
//   no-trackers   onboarded (first run doesn't open) with nothing to track:
//                 no trackers, entries, folders, boards, challenges or
//                 occurrences; the check-ins record stays, each check-in
//                 naming no trackers (what deleting every tracker leaves),
//                 and so do this device's times: P6.18
//   all-archived  every tracker archived a few minutes before `now`: P6.18
//   reminders-off this device's check-in settings say remind: false for
//                 every check-in, so no "This device will remind you": P6.18
//   uncounted     "Artists heard", counting the distinct artists in 4,100
//                 teal.fm plays since it was connected 12 days ago: more
//                 records than a sync reads (connectionService's 40 pages of
//                 100), so it can't tell which are new and counts nothing
//                 (the store's connection note 'uncounted')
//   undated       "Night walks", counting each of 4,100 walks from a walking
//                 app (strides.run) on the day in its own `startedAt` field:
//                 more records than a sync reads, and a day from another
//                 field, so a record not read could fall on any day and it
//                 counts nothing (the store's connection note 'undated')
export const FIXTURE_VARIANTS = ['artboard', 'evening:<0-6>', 'evening:done', 'no-checkins', 'random-due', 'count', 'first-run', 'legacy-extra', 'depth', 'double-stop', 'journal', 'dashboards', 'connected', 'no-trackers', 'all-archived', 'reminders-off', 'uncounted', 'undated']

// The variants no-trackers and all-archived can't go with: ones that add or
// answer trackers (no-trackers would strip them again), and each other.
// evening:<k> and evening:done clash with both (tonight's answers need live
// trackers). Everything else combines.
const VARIANT_CLASHES = {
  'no-trackers': ['first-run', 'all-archived', 'count', 'legacy-extra', 'depth', 'double-stop', 'journal', 'dashboards', 'uncounted', 'undated', 'evening'],
  'all-archived': ['first-run', 'no-trackers', 'evening'],
}

// ---------------------------------------------------------------- rkeys / cids

// Same alphabet + layout as src/utils/tid.js#generateTid, but seeded from a
// timestamp we choose so the rkey is stable AND time-sortable (list/time/dataset
// detail views sort on it).
const B32_SORTABLE = '234567abcdefghijklmnopqrstuvwxyz'
function tidAt(ms, seq = 0) {
  let n = (BigInt(Math.floor(ms) * 1000 + seq) << 10n) | 512n
  let s = ''
  for (let i = 0; i < 13; i++) {
    s = B32_SORTABLE[Number(n & 31n)] + s
    n >>= 5n
  }
  return s
}

const B32_LOWER = 'abcdefghijklmnopqrstuvwxyz234567'
function base32(bytes) {
  let bits = 0
  let value = 0
  let out = ''
  for (const b of bytes) {
    value = (value << 8) | b
    bits += 8
    while (bits >= 5) {
      out += B32_LOWER[(value >>> (bits - 5)) & 31]
      bits -= 5
    }
  }
  if (bits > 0) out += B32_LOWER[(value << (5 - bits)) & 31]
  return out
}
const sha = (s) => new Uint8Array(createHash('sha256').update(String(s)).digest())

// Byte-for-byte the same rkey src/utils/tid.js#deterministicEntryRkey produces,
// so logging a day in the preview UPSERTS the fixture's entry for that day
// instead of appending a duplicate.
export function deterministicEntryRkey(trackerUri, date) {
  return base32(sha(`${trackerUri}|${date}`)).slice(0, 13)
}
// …and src/utils/tid.js#deterministicRkey, which follows and blocks key on
// (`${did}|${subject}`), so unfollowing in a preview deletes the fixture's row.
export function deterministicRkey(input) {
  return base32(sha(input)).slice(0, 13)
}
const fakeCid = (seed) => `bafyrei${base32(sha(seed)).slice(0, 52)}`

// ------------------------------------------------------------------ date maths

const pad = (n) => String(n).padStart(2, '0')
const dateKey = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`

// Local midnight, `off` whole days before `now`.
const dayOf = (now, off) => new Date(now.getFullYear(), now.getMonth(), now.getDate() - off)
// A local wall-clock moment `off` days back. `at(now, 1, 20, 31)` is yesterday
// 20:31; a float hour with no minute (9.1 = 09:06) still works, as the space
// fixture writes them. Built from calendar fields, so a DST day keeps its
// wall-clock times; minutes past 59 roll over.
function at(now, off, hour, minute) {
  const h = Math.floor(hour)
  const m = minute ?? Math.round((hour - h) * 60)
  return new Date(now.getFullYear(), now.getMonth(), now.getDate() - off, h, m)
}
const plusMin = (d, min) => new Date(d.getTime() + min * 60 * 1000)

// Small LCG so the older filler history is varied but identical run to run
// (the same constants as utils/checkin.js#lcg; check-checkin.mjs asserts it).
function rng(seed) {
  let s = seed >>> 0
  return () => {
    s = (s * 1664525 + 1013904223) >>> 0
    return s / 0x100000000
  }
}

function parseVariant(variant) {
  const flags = new Set(
    String(variant || 'artboard')
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean),
  )
  let evening = null
  for (const f of flags) {
    const m = /^evening:(done|[0-6])$/.exec(f)
    if (m) evening = m[1] === 'done' ? 'done' : Number(m[1])
    else if (!['artboard', 'no-checkins', 'random-due', 'count', 'first-run', 'legacy-extra', 'depth', 'double-stop', 'journal', 'dashboards', 'connected', 'no-trackers', 'all-archived', 'reminders-off', 'uncounted', 'undated'].includes(f)) {
      throw new Error(`Unknown fixture variant "${f}". Have: ${FIXTURE_VARIANTS.join(', ')}`)
    }
  }
  for (const [v, clashes] of Object.entries(VARIANT_CLASHES)) {
    if (!flags.has(v)) continue
    const bad = [...flags].filter((f) => clashes.includes(f.startsWith('evening:') ? 'evening' : f))
    if (bad.length) throw new Error(`Fixture variant "${v}" doesn't go with ${bad.join(', ')}`)
  }
  return { flags, evening }
}

// -------------------------------------------------------------------- builders

export function buildFixture(did = PREVIEW_DID, now = new Date(), opts = {}) {
  // `theme` ('light' | 'dark' | 'system', default light) rides the preferences
  // record, so `shoot.mjs --theme dark` is not undone by PreferencesSync
  // applying a light record to the page once the store loads.
  const themePref = ['light', 'dark', 'system'].includes(opts.theme) ? opts.theme : 'light'
  const variant = parseVariant(opts.variant)
  const has = (f) => variant.flags.has(f)
  const nowMs = now.getTime()
  const iso = (d) => new Date(d).toISOString()
  const uriOf = (collection, rkey) => `at://${did}/${collection}/${rkey}`
  const today = dateKey(dayOf(now, 0))

  const records = {}
  for (const nsid of Object.values(C)) records[nsid] = []

  const push = (collection, rkey, value) => {
    const row = { uri: uriOf(collection, rkey), cid: fakeCid(`${collection}/${rkey}`), value }
    records[collection].push(row)
    return row
  }

  // A tracker record + its { substrate, uri, cid, rkey, value } store row.
  // No tracker sets its own `engagement`, so every one is open to everyone (a
  // viewer applies a tracker's own field, and one without it is open). The
  // account default (preferences.defaultEngagement, "People you follow" in
  // D16) is only what a new tracker is stamped with.
  const trackers = []
  function tracker(substrate, createdOff, value) {
    const created = at(now, createdOff, 9)
    const rkey = tidAt(created.getTime())
    const record = {
      $type: C[substrate],
      ...value,
      createdAt: iso(created),
      updatedAt: iso(created),
    }
    const row = push(C[substrate], rkey, record)
    const t = { substrate, uri: row.uri, cid: row.cid, rkey, value: record }
    trackers.push(t)
    return t
  }

  const entriesByTracker = {}
  function entry(trackerUri, rkey, value) {
    const row = push(C.entry, rkey, { $type: C.entry, tracker: trackerUri, ...value })
    const e = { uri: row.uri, cid: row.cid, rkey, value: row.value }
    ;(entriesByTracker[trackerUri] ||= []).push(e)
    return e
  }

  // -- number: one datapoint per day, deterministic rkey ---------------------
  function numberEntry(t, when, real, { note } = {}) {
    const scale = t.value.scale || 0
    const date = dateKey(when)
    return entry(t.uri, deterministicEntryRkey(t.uri, date), {
      trackerKind: 'number',
      date,
      value: Math.round(real * 10 ** scale),
      visibility: t.value.visibility,
      createdAt: iso(when),
      ...(note ? { note } : {}),
    })
  }

  // Each many-per-day tracker gets its own microsecond lane inside the
  // millisecond, so a reading session and a garden note logged at the same
  // wall-clock minute can never collide on one rkey.
  const LANE = { time: 0, list: 200, dataset: 400, game: 600 }

  // -- time: a session, value = whole seconds, category in `choice` ----------
  function session(t, start, minutes, category, seq = 0) {
    const end = plusMin(start, minutes)
    return entry(t.uri, tidAt(start.getTime(), LANE.time + seq), {
      trackerKind: 'time',
      date: dateKey(start), // a session belongs wholly to startedAt's local day
      value: Math.round(minutes * 60),
      startedAt: iso(start),
      endedAt: iso(end),
      choice: category,
      visibility: t.value.visibility,
      createdAt: iso(end),
    })
  }

  // -- list: a page, value always 1, text in `note` --------------------------
  function note(t, when, text, seq = 0) {
    return entry(t.uri, tidAt(when.getTime(), LANE.list + seq), {
      trackerKind: 'list',
      date: dateKey(when),
      value: 1,
      note: text,
      visibility: t.value.visibility,
      createdAt: iso(when),
    })
  }

  // -- dataset: a row, NO `value`, data in `fields[]` ------------------------
  // One lift per row: [exercise, sets, reps, kg]; kg null = bodyweight.
  function lift(t, when, [ex, sets, reps, kg], seq = 0) {
    const fields = [
      { key: 'exercise', text: ex },
      { key: 'sets', value: sets },
      { key: 'reps', value: reps },
    ]
    if (kg != null) fields.push({ key: 'weight', value: Math.round(kg * 10) })
    return entry(t.uri, tidAt(when.getTime(), LANE.dataset + seq), {
      trackerKind: 'dataset',
      date: dateKey(when),
      fields,
      visibility: t.value.visibility,
      createdAt: iso(when),
    })
  }

  // ================================================================ trackers
  // The ten of D4/D5 (D4's "10 trackers" counts Kitchen reno, which is only on
  // the board). Most are two or three months old; Strength, Stretch and
  // Meditate are newer, and their history starts when they were made.

  const water = tracker('number', 92, {
    name: 'Water',
    prompt: 'How many glasses of water today?',
    inputMethod: 'counter',
    unit: 'glasses',
    scale: 0,
    color: 'slate',
    icon: '💧',
    // A per-day benchmark ("5 of 8 glasses"): the latest reading against 8.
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

  const stretch = tracker('number', 34, {
    name: 'Stretch',
    prompt: 'Did you stretch today?',
    inputMethod: 'toggle',
    scale: 0,
    color: 'moss',
    icon: '🤸',
    goal: { type: 'streak', cadence: { frequency: 'daily' } },
    visibility: 'public',
  })

  const mood = tracker('number', 91, {
    name: 'Mood',
    prompt: 'How was today, overall?',
    inputMethod: 'rating',
    scale: 0,
    rating: { min: 1, max: 5, labels: ['Awful', 'Low', 'Okay', 'Good', 'Great'] },
    color: 'plum',
    icon: '🙂',
    // Open: no goal. "Off your profile" in the artboards.
    visibility: 'unlisted',
  })

  const run = tracker('number', 90, {
    name: 'Run',
    description: 'Road and trail. Distance only.',
    prompt: 'How far did you run?',
    inputMethod: 'value',
    unit: 'km',
    scale: 1,
    color: 'brick',
    icon: '🏃',
    presets: [
      { id: 'easy', label: '5 km', value: 50, op: 'set' },
      { id: 'long', label: '10 km', value: 100, op: 'set' },
    ],
    // 20 km a week: a summed reach narrowed to the current Monday-start week.
    goal: {
      type: 'reach',
      basis: 'value',
      aggregation: 'sum',
      direction: 'increase',
      targetValue: 200, // 20.0 km at scale 1
      period: 'week',
      scope: 'current',
      cadence: { frequency: 'weekly' },
    },
    visibility: 'public',
  })

  const strength = tracker('dataset', 42, {
    name: 'Strength',
    description: 'Exercise, sets, reps, weight. Volume is computed.',
    prompt: 'Did you train today?',
    inputMethod: 'form',
    color: 'kraft',
    icon: '🏋️',
    fields: [
      { key: 'exercise', label: 'Exercise', type: 'text', required: true },
      { key: 'sets', label: 'Sets', type: 'number', scale: 0 },
      { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
      { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 },
    ],
    rollups: [{ key: 'volume', label: 'Volume', expr: 'sets * reps * weight', unit: 'kg', scale: 0 }],
    // Three sessions a week ("2 of 3"): a weekly streak on days with rows.
    goal: { type: 'streak', basis: 'count', cadence: { frequency: 'weekly', timesPerPeriod: 3 } },
    visibility: 'public',
  })

  const garden = tracker('list', 87, {
    name: 'Garden log',
    description: 'What went in, what came out, what the slugs got.',
    prompt: 'Anything from the garden today?',
    inputMethod: 'note',
    color: 'mustard',
    icon: '🌱',
    visibility: 'public',
  })

  const meditate = tracker('number', 24, {
    name: 'Meditate',
    prompt: 'Did you meditate this morning?',
    inputMethod: 'toggle',
    scale: 0,
    color: 'moss',
    icon: '🧘',
    goal: { type: 'streak', cadence: { frequency: 'daily' } },
    visibility: 'public',
  })

  const weight = tracker('number', 85, {
    name: 'Weight',
    prompt: 'What did you weigh this morning?',
    inputMethod: 'value',
    unit: 'kg',
    scale: 1,
    // No `color`: grey. No goal: an open reading.
    icon: '⚖️',
    visibility: 'public',
  })

  const reading = tracker('time', 84, {
    name: 'Reading',
    description: 'Fiction on the bus, non-fiction at lunch.',
    prompt: 'How long did you read?',
    inputMethod: 'clock',
    categories: ['Fiction', 'Non-fiction'],
    color: 'mustard',
    icon: '📖',
    visibility: 'public',
  })

  // Solo-Project's span re-expressed as day offsets around today: 9 steps,
  // 5 done, "Next: splashback" (D5).
  const MILESTONES = [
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
  const kitchen = tracker('project', 104, {
    name: 'Kitchen reno',
    description: 'New worktop, plumbing, the lot.',
    color: 'kraft',
    icon: '🔨',
    startDate: iso(dayOf(now, 99)),
    targetDate: iso(dayOf(now, -41)),
    milestones: MILESTONES.map(([title, rel, done], i) => {
      const due = dayOf(now, -rel)
      return {
        id: tidAt(at(now, 104, 9).getTime(), i),
        title,
        order: i,
        weight: 1,
        dueDate: iso(due),
        ...(done ? { done: true, doneAt: iso(due) } : { done: false }),
      }
    }),
    visibility: 'public',
  })

  // ================================================================ the data
  // Evening check-in history reaches back HISTORY days. Three days AWAY in the
  // middle have no check-in at all: three missed days in a row always cost
  // two days of one Monday-start week, so they break the run whatever weekday
  // `now` is (utils/checkin.js#streak forgives one a week). That gives the
  // evening its 23-day run (off 1 … 23) and its longest, 31 (off 27 … 57).
  // The morning check-in was set up while away, so its history starts the
  // morning after (off 23 … 0): "24-day streak" on Monday (D1b).
  const HISTORY = 57
  const MORNING_FROM = 23
  const AWAY = new Set([24, 25, 26])
  const checkedIn = (off) => off >= 0 && off <= HISTORY && !AWAY.has(off)
  const trackerExists = (t, off) => Date.parse(t.value.createdAt) < at(now, off, 0).getTime()

  // ---- Water: 8, 7, 8, 6, 8, 8 Mon … Sat, 5 so far today ("5 of 8").
  const WATER = { 6: 8, 5: 7, 4: 8, 3: 6, 2: 8, 1: 8, 0: 5 }
  {
    const r = rng(23)
    for (let off = 7; off <= HISTORY; off++) if (checkedIn(off)) WATER[off] = [5, 6, 7, 7, 8, 8, 8, 9][Math.floor(r() * 8)]
  }

  // ---- Stretch: a recorded miss on Monday (D-21: "No" on a yes/no card is a
  // 0, and answered), then done Tue … Sat: "5-day streak".
  const STRETCH = { 6: 0, 5: 1, 4: 1, 3: 1, 2: 1, 1: 1 }
  {
    const r = rng(29)
    for (let off = 7; off <= HISTORY; off++) if (checkedIn(off) && trackerExists(stretch, off)) STRETCH[off] = r() < 0.8 ? 1 : 0
  }

  // ---- Mood: 3, 4, 2, 3, 4, 4 Mon … Sat ("Average 3.3"); not rated today.
  const MOOD = { 6: 3, 5: 4, 4: 2, 3: 3, 2: 4, 1: 4 }
  const MOOD_NOTES = { 1: 'Long day, good dinner with Sam.' }
  {
    const r = rng(37)
    for (let off = 7; off <= HISTORY; off++) if (checkedIn(off)) MOOD[off] = 2 + Math.floor(r() * 4)
  }

  // ---- Run: October is D6's calendar (the 2nd, 4th, 7th, 9th, 11th, 15th
  // and 17th: "47.6 km · 7 runs"), this week Thu 8.0 and Sat 6.1 ("14.1 of
  // 20 km"). September before it, every two or three days.
  const RUN = { 16: 6.2, 14: 7.5, 11: 5.8, 9: 6.4, 7: 7.6, 3: 8.0, 1: 6.1 }
  const RUN_NOTES = { 3: 'Hill repeats. Legs gone.' }
  {
    const r = rng(41)
    for (const off of [19, 21, 23, 28, 30, 33, 35, 37, 40, 42, 44, 47, 49, 51, 54, 56]) RUN[off] = Math.round(40 + r() * 60) / 10
  }

  // ---- Strength: this week Mon and Thu ("2 of 3"); Thursday is D2c's "Same
  // as Thursday?" pair. Three sessions a week before that.
  const STRENGTH = {
    6: [['Squat', 5, 5, 77.5], ['Bench', 5, 5, 52.5]],
    3: [['Squat', 5, 5, 80], ['Bench', 5, 5, 55]],
  }
  {
    const A = (kg) => [['Squat', 5, 5, kg], ['Bench', 5, 5, kg - 25], ['Row', 3, 8, kg - 20]]
    const B = (kg) => [['Deadlift', 1, 5, kg + 30], ['Press', 5, 5, kg - 42.5], ['Chin-up', 3, 6, null]]
    const OLDER = [8, 10, 13, 15, 17, 20, 22, 27, 29, 31, 34, 36, 38, 41, 43, 45, 48, 50, 52, 55, 57]
    OLDER.forEach((off, i) => {
      // Older sessions are lighter: 2.5 kg less every fortnight back.
      const kg = 77.5 - Math.floor((off - 6) / 14) * 2.5
      STRENGTH[off] = i % 2 ? B(kg) : A(kg)
    })
  }

  // ---- Garden log: Tue and Thu this week ("2 notes", "Last note Thursday").
  const GARDEN = {
    5: 'Cleared the bean rows and saved seed from the best plants.',
    3: 'Garlic in, bed three. Mulched with the last of the straw.',
    9: 'Last of the tomatoes are on the sill.',
    12: 'Lifted the maincrop potatoes.',
    16: 'Netted the brassicas. Pigeons again.',
    19: 'Sowed broad beans for spring.',
    23: 'Squash curing in the shed.',
    29: 'Compost turned.',
    33: 'Picked the last courgette. Enormous.',
    37: 'Pruned the raspberries.',
    40: 'Potted on the chillies.',
    44: 'Planted onion sets.',
    47: 'Leaf bins built from old pallets.',
    51: 'First frost warning. Fleeced the chard.',
    55: 'Beans in, 40 cm apart.',
  }

  // ---- Meditate: every morning off 0 … 12 ("13-day streak", today 07:12),
  // skipped off 13, and every morning before that.
  const meditated = (off) => off !== 13

  // ---- Weight: 71.8, 71.9, 71.7, 71.6, 71.6, 71.5, 71.4 Mon … today (07:05),
  // 72.0 on the 1st of the month (off 17): "−0.6 kg this month", "−0.4 kg"
  // this week. Every morning check-in; before it, once a week on its own.
  const WEIGHT = {
    6: 71.8, 5: 71.9, 4: 71.7, 3: 71.6, 2: 71.6, 1: 71.5, 0: 71.4,
    7: 71.9, 8: 72.0, 9: 71.8, 10: 72.0, 11: 72.1, 12: 71.9, 13: 72.0, 14: 72.2, 15: 72.1,
    16: 72.1, 17: 72.0, 18: 72.3, 19: 72.2, 20: 72.4, 21: 72.3, 22: 72.5, 23: 72.4,
  }
  const WEIGHT_BEFORE = { 28: 72.6, 35: 72.8, 42: 72.7, 49: 73.0, 56: 73.1 }

  // ---- Reading (not in a check-in): 40m, none, 55m, 30m, none, 1h 20m and
  // 1h 06m today = "4h 31m" (DD1), about 58% fiction (D5).
  // [off, startHour, startMinute, minutes, category]
  const READING_WEEK = [
    [6, 21, 5, 40, 'Fiction'],
    [4, 12, 40, 55, 'Non-fiction'],
    [3, 21, 30, 30, 'Fiction'],
    [1, 15, 10, 50, 'Fiction'],
    [1, 22, 0, 30, 'Non-fiction'],
    [0, 12, 35, 29, 'Non-fiction'],
    [0, 17, 30, 37, 'Fiction'],
  ]

  // ============================================================ the entries
  // The morning and evening answers are written inside their occurrences, so
  // each entry's createdAt falls between the occurrence's startedAt and
  // finishedAt. Occurrences are generated FROM the entries: a tracker with an
  // entry that day is answered, one without is skipped (a real "No run today").
  const MORNING = [meditate, weight]
  const EVENING = [water, stretch, mood, run, strength, garden]
  const occurrences = []
  const occurrence = (id, off, { answered, skipped, entries, startedAt, finishedAt }) => {
    const date = dateKey(dayOf(now, off))
    const rkey = `${id}-${date}-1`
    const value = {
      $type: C.checkin,
      checkin: id,
      date,
      n: 1,
      ...(answered.length ? { answered } : {}),
      ...(skipped.length ? { skipped } : {}),
      ...(entries.length ? { entries } : {}),
      startedAt: iso(startedAt),
      ...(finishedAt ? { finishedAt: iso(finishedAt) } : {}),
      createdAt: iso(startedAt),
      updatedAt: iso(finishedAt || startedAt),
    }
    const row = push(C.checkin, rkey, value)
    occurrences.push({ uri: row.uri, cid: row.cid, rkey, value })
  }

  // ---- mornings: Meditate, then Weight, a few minutes after seven. Today is
  // D1's "Weight 71.4 kg · 07:05" and "Meditate Done · 07:12", finished 07:12.
  {
    const r = rng(61)
    for (const [off, kg] of Object.entries(WEIGHT_BEFORE)) numberEntry(weight, at(now, Number(off), 7, 30), kg)
    for (let off = MORNING_FROM; off >= 0; off--) {
      const start = off === 0 ? at(now, 0, 7, 4) : at(now, off, 6, 55 + Math.floor(r() * 15))
      const weighedAt = plusMin(start, 1)
      const satAt = off === 0 ? at(now, 0, 7, 12) : plusMin(start, 8 + Math.floor(r() * 4))
      const answered = []
      const skipped = []
      if (meditated(off)) {
        numberEntry(meditate, satAt, 1)
        answered.push(meditate.uri)
      } else skipped.push(meditate.uri)
      numberEntry(weight, weighedAt, WEIGHT[off])
      answered.push(weight.uri)
      occurrence('morning', off, { answered, skipped, entries: [], startedAt: start, finishedAt: satAt })
    }
  }

  // ---- evenings: Water, Stretch, Mood, Run, Strength, Garden log, from
  // about 20:30. Tonight (off 0) has no occurrence yet: "6 to go".
  {
    const r = rng(67)
    for (let off = HISTORY; off >= 1; off--) {
      if (!checkedIn(off)) continue
      const start = at(now, off, 20, 30 + Math.floor(r() * 10))
      let t = start
      const answered = []
      const skipped = []
      const entries = []
      const tick = () => (t = plusMin(t, 1 + Math.floor(r() * 3)))
      for (const tr of EVENING) {
        if (!trackerExists(tr, off)) continue
        tick()
        let wrote = []
        if (tr === water) wrote = [numberEntry(water, t, WATER[off])]
        else if (tr === stretch && STRETCH[off] != null) wrote = [numberEntry(stretch, t, STRETCH[off])]
        else if (tr === mood) wrote = [numberEntry(mood, t, MOOD[off], { note: MOOD_NOTES[off] })]
        else if (tr === run && RUN[off] != null) wrote = [numberEntry(run, t, RUN[off], { note: RUN_NOTES[off] })]
        else if (tr === strength && STRENGTH[off]) wrote = STRENGTH[off].map((l, i) => lift(strength, plusMin(t, i), l, i))
        else if (tr === garden && GARDEN[off]) wrote = [note(garden, t, GARDEN[off])]
        if (wrote.length) {
          answered.push(tr.uri)
          // Only many-per-day answers are listed (D-19); a number answer is
          // found by its per-day rkey.
          if (tr.substrate !== 'number') entries.push(...wrote.map((e) => e.uri))
        } else skipped.push(tr.uri)
      }
      occurrence('evening', off, { answered, skipped, entries, startedAt: start, finishedAt: tick() })
    }
    // Today's water so far, logged outside the check-in (a counter is still
    // asked tonight: utils/checkin.js#asksAgainAfterLogging).
    numberEntry(water, at(now, 0, 18, 40), WATER[0])
  }

  // ---- Reading sessions: this week from DD1, and READING_DAYS_BEFORE days
  // before it, newest first (two sessions a day while away). The count is
  // what brings the fixture's XP to 4160 (see the singletons).
  READING_WEEK.forEach(([off, h, m, min, cat], i) => session(reading, at(now, off, h, m), min, cat, i))
  {
    const READING_DAYS_BEFORE = 32
    const r = rng(11)
    let days = 0
    for (let off = 7; off <= HISTORY && days < READING_DAYS_BEFORE; off++) {
      if (!AWAY.has(off) && r() < 0.3) continue // a few empty days
      days++
      const n = AWAY.has(off) ? 2 : 1
      for (let k = 0; k < n; k++) {
        const start = at(now, off, k ? 15 : 21, Math.floor(r() * 50))
        session(reading, start, 20 + Math.floor(r() * 50), r() < 0.6 ? 'Fiction' : 'Non-fiction', k)
      }
    }
  }

  // ============================================== variants: tonight's evening
  // DD2, D2b, D2c and D3 are tonight's evening part-way through or done. The
  // answers are the artboards': Water to 8, Stretch done, Mood Good, Run 5.9 km
  // (the pick that reaches 20), Strength the same as Thursday, a garden note.
  let later = {}
  if (variant.evening != null) {
    const done = variant.evening === 'done'
    const k = done ? 5 : variant.evening
    const start = at(now, 0, 20, 31)
    // Done: answered over the evening and finished at 21:14 (D3, D1b).
    const times = done ? [32, 41, 47, 58, 73, 84] : [32, 33, 34, 36, 38, 40]
    const when = (i) => at(now, 0, 20, times[i])
    const answered = []
    const entries = []
    const TONIGHT = [
      () => {
        const e = entriesByTracker[water.uri].find((x) => x.value.date === today)
        e.value.value = 8 // the same per-day rkey: 5 so far becomes 8
        return []
      },
      () => (numberEntry(stretch, when(1), 1), []),
      () => (numberEntry(mood, when(2), 4), []),
      () => (numberEntry(run, when(3), 5.9), []),
      () => STRENGTH[3].map((l, i) => lift(strength, plusMin(when(4), i), l, i).uri),
      () => [note(garden, when(5), 'Lifted the last of the beetroot.').uri],
    ]
    for (let i = 0; i < k; i++) {
      entries.push(...TONIGHT[i]())
      answered.push(EVENING[i].uri)
    }
    occurrence('evening', 0, { answered, skipped: [], entries, startedAt: start, finishedAt: done ? at(now, 0, 21, 14) : null })
    // Garden log put off for Later: open until noon tomorrow (D3, D1b).
    if (done) later = { [`evening|${today}`]: [garden.uri] }
  }

  // ==================================================== legacy-extra only
  // A versus scorecard (the game solo) and a running clock, which the Concept D
  // artboards don't have (D4 lists Reading with "Start", not a clock).
  let runningTimer = null
  if (has('legacy-extra')) {
    const cribbage = tracker('game', 80, {
      name: 'Cribbage',
      description: 'Friday nights, 121 up.',
      inputMethod: 'scorecard',
      format: 'versus',
      entryMode: 'generic',
      color: 'plum',
      icon: '\u{1F0A1}',
      roundFields: [{ key: 'points', label: 'Points', type: 'number', scale: 0 }],
      scoring: { key: 'points', aggregation: 'sum', direction: 'high' },
      resultMode: 'derived',
      visibility: 'public',
    })
    // [dayOffset, opponent, [[mine, theirs], ...]]
    const MATCHES = [
      [4, 'Ada', [[24, 18], [31, 27], [30, 22], [36, 41]]],
      [2, 'Ada', [[19, 28], [22, 33], [27, 30], [24, 35]]],
      [0, 'Sam', [[28, 21], [33, 24], [29, 31], [31, 26]]],
    ]
    MATCHES.forEach(([off, opp, hands], m) => {
      const start = at(now, off, 20)
      const end = plusMin(start, 55)
      const mine = hands.reduce((n, h) => n + h[0], 0)
      const theirs = hands.reduce((n, h) => n + h[1], 0)
      entry(cribbage.uri, tidAt(start.getTime(), LANE.game + m), {
        trackerKind: 'game',
        date: dateKey(start),
        rounds: hands.map(([a, b], i) => ({
          index: i,
          fields: [{ key: 'points', value: a }],
          oppFields: [{ key: 'points', value: b }],
        })),
        startedAt: iso(start),
        endedAt: iso(end),
        opponent: opp,
        result: mine > theirs ? 'win' : mine < theirs ? 'loss' : 'draw',
        value: mine,
        visibility: cribbage.value.visibility,
        createdAt: iso(end),
      })
    })

    // The running clock (42 m): the to.atpota.tracker.timer singleton.
    const startedAt = new Date(nowMs - 42 * 60 * 1000)
    push(C.timer, 'self', {
      $type: C.timer,
      tracker: reading.uri,
      startedAt: iso(startedAt),
      category: 'Fiction',
      createdAt: iso(startedAt),
    })
    runningTimer = { trackerUri: reading.uri, startedAt: iso(startedAt), category: 'Fiction', note: null }
  }

  // =========================================================== depth only
  // The parts of time, projects and games the artboards don't draw (P6.4 to
  // P6.6): two scorecards with a match in play, and linked steps.
  if (has('depth')) {
    // Game night: points, against someone, the higher total wins.
    const gameNight = tracker('game', 70, {
      name: 'Game night',
      description: 'Cards on Fridays.',
      inputMethod: 'scorecard',
      format: 'versus',
      entryMode: 'generic',
      color: 'slate',
      icon: '\u{1F0CF}',
      roundFields: [{ key: 'points', label: 'Points', type: 'number', scale: 0 }],
      scoring: { key: 'points', aggregation: 'sum', direction: 'high' },
      resultMode: 'derived',
      visibility: 'public',
    })
    // [dayOffset, opponent, [[mine, theirs], ...], finished]
    const NIGHTS = [
      [9, 'Sam', [[42, 35], [38, 40], [51, 33]], true],
      [2, 'Ada', [[30, 44], [36, 41]], true],
      [0, 'Sam', [[44, 38], [29, 35]], false],
    ]
    NIGHTS.forEach(([off, opp, hands, finished], m) => {
      const start = at(now, off, off ? 20 : 19, off ? 0 : 40)
      const end = plusMin(start, 50)
      const mine = hands.reduce((n, h) => n + h[0], 0)
      const theirs = hands.reduce((n, h) => n + h[1], 0)
      entry(gameNight.uri, tidAt(start.getTime(), LANE.game + 20 + m), {
        trackerKind: 'game',
        date: dateKey(start),
        rounds: hands.map(([a, b], i) => ({ index: i, fields: [{ key: 'points', value: a }], oppFields: [{ key: 'points', value: b }] })),
        startedAt: iso(start),
        ...(finished ? { endedAt: iso(end), result: mine > theirs ? 'win' : mine < theirs ? 'loss' : 'draw' } : {}),
        opponent: opp,
        value: mine,
        visibility: gameNight.value.visibility,
        createdAt: iso(finished ? end : start),
      })
    })

    // Darts: cricket against someone; a finished match, and one in play.
    const darts = tracker('game', 60, {
      name: 'Darts',
      description: 'Cricket at the pub.',
      inputMethod: 'scorecard',
      format: 'versus',
      entryMode: 'cricket',
      color: 'brick',
      icon: '\u{1F3AF}',
      roundFields: ['n20', 'n19', 'n18', 'n17', 'n16', 'n15', 'bull'].map((key) => ({ key, label: key === 'bull' ? 'Bull' : key.slice(1), type: 'number', scale: 0 })),
      resultMode: 'derived',
      visibility: 'public',
    })
    const turn = (marks) => Object.entries(marks).map(([key, value]) => ({ key, value }))
    const MATCHES = [
      // A won match a week ago: every number closed with the lead.
      [7, 'Jonas', [
        [{ n20: 3, n19: 2 }, { n20: 2 }],
        [{ n19: 1, n18: 3 }, { n19: 3, n18: 1 }],
        [{ n17: 3, n16: 3 }, { n17: 1 }],
        [{ n15: 3, bull: 2 }, { n16: 2 }],
        [{ bull: 1, n20: 1 }, { n15: 1 }],
      ], true],
      // Tonight, in play: three turns each.
      [0, 'Jonas', [
        [{ n20: 3, n19: 1 }, { n20: 2, n18: 1 }],
        [{ n20: 1, n19: 2 }, { n18: 3 }],
        [{ n17: 2 }, { n20: 1, n17: 1 }],
      ], false],
    ]
    MATCHES.forEach(([off, opp, turns, finished], m) => {
      const start = at(now, off, off ? 21 : 20, off ? 10 : 5)
      const end = plusMin(start, 35)
      const rounds = []
      for (const [mine, theirs] of turns) {
        rounds.push({ index: rounds.length, fields: turn(mine) })
        rounds.push({ index: rounds.length, fields: [], oppFields: turn(theirs) })
      }
      entry(darts.uri, tidAt(start.getTime(), LANE.game + 40 + m), {
        trackerKind: 'game',
        date: dateKey(start),
        rounds,
        startedAt: iso(start),
        ...(finished ? { endedAt: iso(end), result: 'win' } : {}),
        opponent: opp,
        visibility: darts.value.visibility,
        createdAt: iso(finished ? end : start),
      })
    })

  }

  // ===================================================== double-stop only
  // A double stop on today's Reading: one clock (19:05) stopped on two devices.
  if (has('double-stop')) {
    const dbl = at(now, 0, 19, 5)
    for (const [k, min] of [[0, 35], [1, 47]]) {
      entry(reading.uri, tidAt(dbl.getTime(), LANE.time + 30 + k), {
        trackerKind: 'time',
        date: dateKey(dbl),
        value: min * 60,
        startedAt: iso(dbl),
        endedAt: iso(plusMin(dbl, min)),
        choice: 'Fiction',
        visibility: reading.value.visibility,
        createdAt: iso(plusMin(dbl, min)),
      })
    }
  }

  if (has('depth')) {
    // Kitchen reno: three linked steps. One to Run's weekly goal (not met
    // yet), one to Meditate's streak (met), one to a tracker that is gone.
    const ms = kitchen.value.milestones
    const linkAt = (title, trackerUri) => ms.push({ id: tidAt(at(now, 20, 9).getTime(), 50 + ms.length), title, order: ms.length, weight: 1, trackerUri })
    linkAt('Run 20 km this week', run.uri)
    linkAt('Meditate every morning', meditate.uri)
    linkAt('Water the herbs', `at://${did}/${C.number}/3mgone2tracker`)
  }

  // ====================================================== connected only
  // P6.9: what other apps keep in Alex's repo, for the "From another app"
  // picker, its field suggestions and its preview: Bluesky posts (some with
  // a link card), likes and follows, teal.fm plays, the Bluesky profile (one
  // record, which the picker hides) and an app it can't name. "Posts" counts
  // the posts since it was connected 12 days ago; its entries are exactly
  // what the sync writes (auto, the per-day rkey, noon createdAt), so the
  // sync after load finds nothing to change.
  if (has('connected')) {
    let seq = 0
    const foreign = (collection, when, value, rkey) => {
      records[collection] ||= []
      return push(collection, rkey || tidAt(when.getTime(), 800 + (seq++ % 150)), { $type: collection, ...value, createdAt: value.createdAt || iso(when) })
    }
    const r = rng(69)
    const TEXTS = ['Hill repeats before work.', 'Garlic in, bed three.', 'Reading on the train again.', 'First frost on the car.', 'Long day, good dinner.', 'New shoes, same route.']
    const postDays = new Map()
    for (let off = 59; off >= 0; off--) {
      const n = off === 0 ? 2 : Math.floor(r() * 4)
      for (let i = 0; i < n; i++) {
        const when = off === 0 ? at(now, 0, i ? 13 : 9, i ? 40 : 14) : at(now, off, 8 + Math.floor(r() * 12), Math.floor(r() * 60))
        const link = r() < 0.3
        foreign('app.bsky.feed.post', when, {
          text: TEXTS[Math.floor(r() * TEXTS.length)],
          langs: ['en'],
          ...(link ? { embed: { $type: 'app.bsky.embed.external', external: { uri: 'https://example.com/route', title: 'A route', description: 'Ten km by the canal' } } } : {}),
        })
        postDays.set(dateKey(when), (postDays.get(dateKey(when)) || 0) + 1)
      }
    }
    for (let off = 59; off >= 0; off--) {
      const n = Math.floor(r() * 7)
      for (let i = 0; i < n; i++) {
        const when = at(now, off, 7 + Math.floor(r() * 12), Math.floor(r() * 60))
        if (when > now) continue
        foreign('app.bsky.feed.like', when, { subject: { uri: `at://${FRIENDS[i % FRIENDS.length].did}/app.bsky.feed.post/3l${off}x${i}`, cid: fakeCid(`like/${off}/${i}`) } })
      }
    }
    const SONGS = [
      ['Pink Moon', 'Nick Drake', 124],
      ['Holocene', 'Bon Iver', 337],
      ['Night Owl', 'Gerry Rafferty', 382],
      ['Harvest Moon', 'Neil Young', 303],
      ['Teardrop', 'Massive Attack', 330],
      ['Re: Stacks', 'Bon Iver', 401],
      ['River Man', 'Nick Drake', 261],
      ['Roygbiv', 'Boards of Canada', 151],
    ]
    for (let off = 29; off >= 0; off--) {
      const n = Math.floor(r() * 9)
      for (let i = 0; i < n; i++) {
        const played = at(now, off, 7 + Math.floor(r() * 12), Math.floor(r() * 60))
        if (played > now) continue
        const [trackName, artistName, duration] = SONGS[Math.floor(r() * SONGS.length)]
        foreign('fm.teal.alpha.feed.play', played, {
          trackName,
          artistName,
          artists: [{ artistName }],
          duration,
          playedTime: iso(played),
          createdAt: iso(plusMin(played, 1)),
        })
      }
    }
    FRIENDS.forEach((f, i) => foreign('app.bsky.graph.follow', at(now, 200 - i * 17, 21), { subject: f.did }))
    foreign('app.bsky.actor.profile', at(now, 300, 9), { displayName: PREVIEW_DISPLAY_NAME }, 'self')
    for (let off = 20; off >= 0; off -= 4) foreign('xyz.statusphere.status', at(now, off, 8), { status: '🏃' })

    const connectedAt = at(now, 12, 9, 30)
    const posts = tracker('number', 12, {
      name: 'Posts',
      description: 'What I post on Bluesky.',
      inputMethod: 'value',
      unit: 'posts',
      scale: 0,
      color: 'plum',
      icon: '💬',
      connection: { collection: 'app.bsky.feed.post', metric: 'count', connectedAt: iso(connectedAt) },
      visibility: 'unlisted',
    })
    // "Links shared": a count made five days ago with nothing logged yet, so
    // its settings can connect it ("Connect it" sets the unit with it).
    tracker('number', 5, { name: 'Links shared', inputMethod: 'counter', unit: 'links', scale: 0, color: 'slate', visibility: 'unlisted' })
    const since = dateKey(connectedAt)
    for (const [date, n] of [...postDays].sort()) {
      if (date < since) continue
      entry(posts.uri, deterministicEntryRkey(posts.uri, date), {
        trackerKind: 'number',
        date,
        value: n,
        visibility: posts.value.visibility,
        auto: true,
        createdAt: `${date}T12:00:00.000Z`,
      })
    }
  }

  // ====================================================== uncounted only
  // U8: a distinct count over more records than one sync reads. 4,100
  // teal.fm plays, ten a day back over 410 days. A distinct count reads the
  // whole collection, so the forward sync's 40 pages of 100 end with a
  // cursor still set (connectionService#listForeignRecords: capped), and it
  // can't be worked out at all: trackerStore#syncConnectedTracker notes
  // 'uncounted' and writes nothing. Its tracker has nothing logged.
  if (has('uncounted')) {
    const PLAYS = 4100
    const ARTISTS = ['Nick Drake', 'Bon Iver', 'Gerry Rafferty', 'Neil Young', 'Massive Attack', 'Boards of Canada', 'Joni Mitchell', 'Sufjan Stevens', 'Low', 'Cocteau Twins', 'Talk Talk', 'Grouper']
    const plays = (records['fm.teal.alpha.feed.play'] ||= [])
    for (let i = 0; i < PLAYS; i++) {
      // Ten a day back from an hour ago, minutes apart.
      const played = new Date(nowMs - 3_600_000 - Math.floor(i / 10) * 86_400_000 - (i % 10) * 47 * 60_000)
      const artistName = ARTISTS[(i * 7) % ARTISTS.length]
      const rkey = tidAt(played.getTime(), 950)
      plays.push({ uri: uriOf('fm.teal.alpha.feed.play', rkey), cid: fakeCid(`play/${i}`), value: { $type: 'fm.teal.alpha.feed.play', trackName: `Track ${(i % 23) + 1}`, artistName, artists: [{ artistName }], duration: 180 + (i % 120), playedTime: iso(played), createdAt: iso(played) } })
    }
    // Made a day before Posts (connected), so the two never share an rkey
    // when the variants combine (a tracker's rkey is its creation time).
    tracker('number', 13, {
      name: 'Artists heard',
      description: 'Every artist I play on teal.fm.',
      inputMethod: 'value',
      unit: 'artists',
      scale: 0,
      color: 'brick',
      connection: { collection: 'fm.teal.alpha.feed.play', metric: 'distinct', field: 'artistName', connectedAt: iso(at(now, 12, 9, 30)) },
      visibility: 'unlisted',
    })
  }

  // ======================================================== undated only
  // U8b: a count whose day comes from another field ("The date it counts
  // on": the walk's own startedAt, not the record's createdAt) over more
  // records than one sync reads. 4,100 walks from a walking app, one a
  // night back over 4,100 nights (an old log the app imported), each
  // written when the watch synced, an hour after the walk began. A day
  // from another field can't stop the read at the connected day (a record
  // written long ago may fall after it), so the forward sync reads the
  // whole collection, its 40 pages of 100 end with a cursor still set
  // (capped), and no day's count is whole: trackerStore
  // #syncConnectedTracker notes 'undated' and writes nothing. (Named as
  // the social fixture's walker names hers, so check-glyphs knows it.)
  if (has('undated')) {
    const WALKS = 4100
    const NSID = 'run.strides.walk'
    const walks = (records[NSID] ||= [])
    for (let i = 0; i < WALKS; i++) {
      const started = at(now, i + 1, 21, (i * 7) % 50)
      const written = new Date(started.getTime() + 3_600_000)
      const rkey = tidAt(written.getTime(), 960)
      walks.push({ uri: uriOf(NSID, rkey), cid: fakeCid(`walk/${i}`), value: { $type: NSID, distance: 2400 + ((i * 37) % 1800), startedAt: iso(started), createdAt: iso(written) } })
    }
    // A day before Artists heard (uncounted), for the same reason.
    tracker('number', 14, {
      name: 'Night walks',
      description: 'Every walk the watch logs.',
      inputMethod: 'value',
      unit: 'walks',
      scale: 0,
      color: 'slate',
      connection: { collection: NSID, metric: 'count', dateField: 'startedAt', connectedAt: iso(at(now, 12, 9, 30)) },
      visibility: 'unlisted',
    })
  }

  // ======================================================== journal only
  // P6.7: Garden log entries with a title and photos (blob refs with alt
  // text; the harness serves no image bytes, so the app shows the words),
  // and "Sky", a pick-a-word list with a week of picks.
  if (has('journal')) {
    const blob = (seed) => ({ $type: 'blob', ref: { $link: `bafkrei${base32(sha(`photo/${seed}`)).slice(0, 52)}` }, mimeType: 'image/jpeg', size: 182000 })
    const gardenOn = (off) => (entriesByTracker[garden.uri] || []).find((e) => e.value.date === dateKey(dayOf(now, off)))
    const tue = gardenOn(5)
    if (tue) {
      tue.value.title = 'Bean rows'
      tue.value.images = [
        { image: blob('beans-1'), alt: 'The cleared bean rows, canes stacked at the far end' },
        { image: blob('beans-2'), alt: 'Seed pods drying on a tray by the window' },
      ]
    }
    const tomatoes = gardenOn(9)
    if (tomatoes) tomatoes.value.images = [{ image: blob('tomatoes'), alt: 'Six green tomatoes on the kitchen sill' }]
    // The newest Strength row has a photo too, so History's "Delete this
    // entry?" (a row with photos has no Undo) can be shot.
    const lift = [...(entriesByTracker[strength.uri] || [])].sort((a, b) => String(b.value.createdAt).localeCompare(String(a.value.createdAt)))[0]
    if (lift) lift.value.images = [{ image: blob('lift'), alt: 'The bar loaded for the last set' }]
    const sky = tracker('list', 30, {
      name: 'Sky',
      description: 'One word for the sky each morning.',
      prompt: 'What was the sky like?',
      inputMethod: 'choice',
      vocabulary: ['Clear', 'Cloudy', 'Rain', 'Fog', 'Frost'],
      color: 'slate',
      icon: '☁️',
      visibility: 'unlisted',
    })
    const PICKS = { 6: 'Cloudy', 5: 'Rain', 4: 'Rain', 3: 'Fog', 2: 'Clear', 1: 'Cloudy', 0: 'Frost' }
    for (const [off, word] of Object.entries(PICKS)) {
      const when = at(now, Number(off), 7, 50)
      entry(sky.uri, tidAt(when.getTime(), LANE.list + 50), {
        trackerKind: 'list',
        date: dateKey(when),
        value: 1,
        choice: word,
        ...(word === 'Frost' ? { note: 'First frost on the car.' } : {}),
        visibility: sky.value.visibility,
        createdAt: iso(when),
      })
    }
  }

  // ===================================================== dashboards only
  // P6.8 (D-4): custom boards beside "Your trackers", each an ordered list of
  // widget records that backlink to the board and the tracker they chart.
  const dashboards = []
  const widgets = []
  if (has('dashboards')) {
    const board = (title, createdOff, charts) => {
      const created = at(now, createdOff, 21)
      const rkey = tidAt(created.getTime(), 700)
      const uri = uriOf(C.dashboard, rkey)
      const uris = charts.map(([t, type, config, title2], i) => {
        const wkey = tidAt(created.getTime(), 710 + i)
        const value = {
          $type: C.dashboardWidget,
          dashboard: uri,
          tracker: t.uri,
          type,
          ...(title2 ? { title: title2 } : {}),
          config,
          createdAt: iso(created),
          updatedAt: iso(created),
        }
        const row = push(C.dashboardWidget, wkey, value)
        widgets.push({ uri: row.uri, cid: row.cid, rkey: wkey, value })
        return row.uri
      })
      const value = { $type: C.dashboard, title, widgets: uris, visibility: 'unlisted', createdAt: iso(created), updatedAt: iso(created) }
      const row = push(C.dashboard, rkey, value)
      dashboards.push({ uri: row.uri, cid: row.cid, rkey, value })
    }
    board('Weekly review', 20, [
      [run, 'bar', { rangeDays: 90, period: 'week', aggregation: 'sum', showGoal: true }],
      [mood, 'line', { rangeDays: 30 }],
      [water, 'heatmap', { rangeDays: 90 }],
      [reading, 'stat', { stat: 'total' }, 'Reading time'],
      [strength, 'bar', { rangeDays: 90, period: 'week', aggregation: 'sum', basis: 'rollup', fieldKey: 'volume' }, 'Strength volume'],
    ])
    board('Garden', 10, [[garden, 'heatmap', { rangeDays: 90 }]])
    // trackerStore lists the newest board first.
    dashboards.reverse()
  }

  // ------------------------------------------------------------------ folders
  // D-13 keeps folders as the second grouping on Trackers.
  const folders = []
  function folder(name, icon, members, createdOff) {
    const created = at(now, createdOff, 10)
    const rkey = tidAt(created.getTime())
    const value = {
      $type: C.folder,
      name,
      icon,
      members,
      visibility: 'unlisted',
      createdAt: iso(created),
      updatedAt: iso(created),
    }
    const r = push(C.folder, rkey, value)
    folders.push({ uri: r.uri, cid: r.cid, rkey, value })
  }
  folder('Body', '🫀', [run.uri, strength.uri, stretch.uri, water.uri, meditate.uri, weight.uri, mood.uri], 60)
  folder('Home', '🏠', [garden.uri, kitchen.uri, reading.uri], 59)

  // ---------------------------------------------------------------- check-ins
  // The setup singleton (D-1): ids, names, ask order and schedule shapes. The
  // times are this device's, in `storage` below.
  const setupCreated = at(now, HISTORY + 1, 21)
  const checkinList = [
    { id: 'morning', name: 'Morning', trackers: MORNING.map((t) => t.uri), schedule: { kind: 'times', count: 1 } },
    { id: 'evening', name: 'Evening', trackers: EVENING.map((t) => t.uri), schedule: { kind: 'times', count: 1 } },
    // Paused: live, it would ask for Mood by day and contradict D4's "Not
    // rated yet". Mood stays in the evening too.
    {
      id: 'mood-sample',
      name: 'Mood',
      trackers: [mood.uri],
      schedule: { kind: 'random', count: 3 },
      ...(has('random-due') ? {} : { paused: true }),
    },
  ]
  if (has('count')) {
    checkinList.push({ id: 'weigh-in', name: 'Weigh in', trackers: [weight.uri], schedule: { kind: 'count', count: 2, period: 'week' } })
    // Once this week already ("1 of 2"), Tuesday after the morning.
    occurrence('weigh-in', 5, { answered: [weight.uri], skipped: [], entries: [], startedAt: at(now, 5, 7, 20), finishedAt: at(now, 5, 7, 21) })
  }
  const checkinsValue = {
    $type: C.checkins,
    checkins: checkinList,
    createdAt: iso(setupCreated),
    updatedAt: iso(has('count') ? at(now, 6, 9) : setupCreated),
  }
  const checkinsRow = push(C.checkins, 'self', checkinsValue)

  // This device (checkinDevice.js): Morning at 07:00, Evening at 20:30, both
  // reminding; the Mood draws inside 10:00 to 20:00.
  const deviceSettings = {
    morning: { times: ['07:00'], remind: true },
    evening: { times: ['20:30'], remind: true },
    'mood-sample': { window: { from: '10:00', to: '20:00' } },
  }
  // reminders-off: no check-in reminds on this device. The app reads
  // `remind: false` as it reads the key absent (checkinDevice.js keeps only
  // remind === true); written out here so the variant says what it does.
  if (has('reminders-off')) for (const s of Object.values(deviceSettings)) s.remind = false

  // --------------------------------------------------------------- singletons
  const prefsCreated = at(now, 95, 9)
  const preferencesValue = {
    $type: C.preferences,
    hand: 'right',
    theme: themePref,
    scheme: 'sky',
    uiStyle: 'default',
    navOrder: ['insights', 'challenges', 'feed', 'profile', 'trackers'],
    // D16: "Who can like and reply · People you follow", "New trackers start
    // as · Off your profile", "Show my check-in streak · Only me".
    defaultEngagement: 'following',
    defaultVisibility: 'unlisted',
    showStreak: false,
    haptics: false, // no vibration API noise in headless Chromium
    autoShareEnabled: false, // never open the Bluesky composer from a preview
    onboardedAt: iso(prefsCreated),
    createdAt: iso(prefsCreated),
  }
  const prefsRow = push(C.preferences, 'self', preferencesValue)

  // claimedLevel is deliberately high so LevelWatcher never fires a level-up
  // toast over a screenshot. The displayed level is derived, not this number.
  const progressRow = push(C.progress, 'self', {
    $type: C.progress,
    claimedLevel: 99,
    createdAt: iso(prefsCreated),
  })

  const profileRow = push(C.profile, 'self', {
    $type: C.profile,
    displayName: PREVIEW_DISPLAY_NAME,
    description: 'Runs before work, lifts after it, gardens badly at weekends.',
    createdAt: iso(prefsCreated),
  })

  // ------------------------------------------------------------ two challenges
  // Challenges live in the user's own repo (loadChallenges reads the own
  // collection), so a fixture can only seed ones this account created. Both
  // run through October and Alex is in both, with Run and with Reading.
  const challenges = []
  const participations = []
  function challenge(createdOff, value) {
    const created = at(now, createdOff, 10)
    const rkey = tidAt(created.getTime())
    const record = { $type: C.challenge, ...value, createdAt: iso(created), updatedAt: iso(created) }
    const row = push(C.challenge, rkey, record)
    const c = { uri: row.uri, cid: row.cid, rkey, value: record }
    challenges.push(c)
    return c
  }
  function join(c, t, createdOff) {
    const created = at(now, createdOff, 18)
    const rkey = tidAt(created.getTime())
    const record = {
      $type: C.challengeParticipant,
      challenge: c.uri,
      tracker: t.uri,
      trackerKind: t.substrate,
      joinedVia: 'bind',
      displayName: PREVIEW_DISPLAY_NAME,
      createdAt: iso(created),
    }
    const row = push(C.challengeParticipant, rkey, record)
    participations.push({ uri: row.uri, cid: row.cid, rkey, value: record })
  }
  // Local noon, so the date part reads as the same local day in any time zone
  // (utils/challenge.js slices the first ten characters).
  const noonOff = (off) => iso(at(now, off, 12))
  // The 1st of the month is 17 days back and the 31st 13 ahead: "13 days left".
  const autumnKm = challenge(20, {
    name: 'Autumn kilometres',
    description: 'Most km in October.',
    substrate: 'number',
    // Ranked on the sum with no target: "Most km".
    goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase' },
    template: { inputMethod: 'value', unit: 'km', scale: 1 },
    startDate: noonOff(17),
    endDate: noonOff(-13),
    visibility: 'public',
  })
  join(autumnKm, run, 19)
  const readEveryDay = challenge(21, {
    name: 'Read every day',
    description: '20 minutes a day in October.',
    substrate: 'time',
    goal: { type: 'streak', cadence: { frequency: 'daily' } },
    template: { inputMethod: 'clock', categories: ['Fiction', 'Non-fiction'] },
    startDate: noonOff(17),
    endDate: noonOff(-13),
    visibility: 'public',
  })
  join(readEveryDay, reading, 18)

  // ----------------------------------------------------- follows and blocks
  // Deterministic rkeys, exactly as trackerStore.followUser / blockUser write.
  const follows = []
  FOLLOWING.forEach((key, i) => {
    const subject = FRIENDS.find((f) => f.key === key).did
    const rkey = deterministicRkey(`${did}|${subject}`)
    const value = { $type: C.follow, subject, createdAt: iso(at(now, 70 - i * 9, 19)) }
    const row = push(C.follow, rkey, value)
    follows.push({ uri: row.uri, cid: row.cid, rkey, value })
  })
  const blocks = []
  BLOCKED.forEach(({ did: subject }, i) => {
    const rkey = deterministicRkey(`${did}|${subject}`)
    const value = { $type: C.block, subject, createdAt: iso(at(now, 50 - i * 38, 22)) }
    const row = push(C.block, rkey, value)
    blocks.push({ uri: row.uri, cid: row.cid, rkey, value })
  })

  // ---------------------------------------------------- variants: take away
  let checkins = { uri: checkinsRow.uri, cid: checkinsRow.cid, rkey: 'self', value: checkinsRow.value }
  if (has('no-checkins')) {
    records[C.checkins] = []
    records[C.checkin] = []
    occurrences.length = 0
    checkins = null
  }
  if (has('first-run')) {
    // Only the preferences (without onboardedAt) and the progress singleton:
    // what a brand new account has once the app has stamped its defaults.
    delete preferencesValue.onboardedAt
    for (const nsid of Object.keys(records)) if (nsid !== C.preferences && nsid !== C.progress) records[nsid] = []
    for (const list of [trackers, folders, challenges, participations, follows, blocks, occurrences, dashboards, widgets]) list.length = 0
    for (const uri of Object.keys(entriesByTracker)) delete entriesByTracker[uri]
    checkins = null
    later = {}
    runningTimer = null
  }
  if (has('no-trackers')) {
    // Onboarded, with nothing to track: every tracker and everything that
    // hangs off one is gone (entries, folders, boards, the two challenges and
    // their joins, occurrences, the clock). Records from other apps
    // (`connected`), follows, blocks and the singletons stay. Deleting a
    // tracker takes it out of every check-in, so the check-ins record stays
    // with each check-in naming none, and this device keeps its times.
    const GONE = [C.number, C.time, C.list, C.dataset, C.game, C.project, C.entry, C.folder, C.challenge, C.challengeParticipant, C.dashboard, C.dashboardWidget, C.checkin, C.timer]
    for (const nsid of GONE) records[nsid] = []
    for (const list of [trackers, folders, challenges, participations, occurrences, dashboards, widgets]) list.length = 0
    for (const uri of Object.keys(entriesByTracker)) delete entriesByTracker[uri]
    for (const c of checkinsValue.checkins) c.trackers = []
    checkinsValue.updatedAt = iso(at(now, 2, 21))
    later = {}
    runningTimer = null
  }
  if (has('all-archived')) {
    // Every tracker archived a few minutes ago, one a minute (archivedAt is
    // what the app reads; Archive stamps updatedAt with it). The records and
    // the snapshot share the value objects.
    trackers.forEach((t, i) => {
      const when = iso(plusMin(now, -(10 + i)))
      t.value.archivedAt = when
      t.value.updatedAt = when
    })
  }

  // ------------------------------------------------------------------- tidy up
  // trackerService sorts trackers newest-first and entries by (date, createdAt);
  // occurrences sort by (date, startedAt, rkey) (trackerService.byOccurrence).
  trackers.sort((a, b) =>
    String(b.value.updatedAt || b.value.createdAt).localeCompare(String(a.value.updatedAt || a.value.createdAt)),
  )
  for (const list of Object.values(entriesByTracker)) {
    list.sort(
      (a, b) =>
        String(a.value.date).localeCompare(String(b.value.date)) ||
        String(a.value.createdAt).localeCompare(String(b.value.createdAt)),
    )
  }
  records[C.entry].sort((a, b) => a.uri.localeCompare(b.uri))
  occurrences.sort(
    (a, b) =>
      String(a.value.date).localeCompare(String(b.value.date)) ||
      String(a.value.startedAt).localeCompare(String(b.value.startedAt)) ||
      a.rkey.localeCompare(b.rkey),
  )

  // What the harness writes to localStorage before the app boots (the keys
  // checkinDevice.js reads). Later is left out when it is empty.
  const firstRun = has('first-run')
  const storage = {}
  if (checkins) storage[CHECKIN_DEVICE_KEYS.settings(did)] = JSON.stringify(deviceSettings)
  if (Object.keys(later).length) storage[CHECKIN_DEVICE_KEYS.later(did)] = JSON.stringify(later)

  // The localStorage snapshot trackerStore paints from before its first read
  // (key `tracker-cache-v2-<did>`; exactly the keys of trackerStore.persist()).
  const snapshot = {
    trackers,
    entriesByTracker,
    folders,
    challenges,
    participations,
    follows,
    likes: [],
    blocks,
    dashboards,
    widgets,
    preferences: { uri: prefsRow.uri, cid: prefsRow.cid, rkey: 'self', value: prefsRow.value },
    progress: { uri: progressRow.uri, cid: progressRow.cid, rkey: 'self', value: progressRow.value },
    referral: null,
    profile: firstRun ? null : { uri: profileRow.uri, cid: profileRow.cid, rkey: 'self', value: profileRow.value },
    runningTimer,
    checkins,
    checkinRecords: occurrences,
  }

  return {
    did,
    handle: PREVIEW_HANDLE,
    displayName: PREVIEW_DISPLAY_NAME,
    now: iso(now),
    variant: [...variant.flags].join(',') || 'artboard',
    records,
    snapshot,
    storage,
    // The same values, parsed: { settings, later } as checkinDevice.js keeps them.
    device: checkins ? { settings: deviceSettings, later } : { settings: {}, later: {} },
    // Handy for assertions / waiting on the real UI.
    trackerNames: trackers.map((t) => t.value.name),
  }
}

export default buildFixture

// The rkey, cid and date helpers, for the social fixture (socialFixture.mjs),
// so its records are made exactly the way these are.
export { tidAt, fakeCid, dateKey, dayOf, at, plusMin, rng }

// --------------------------------------------------------- atproto Spaces

// A second, OPT-IN fixture: the permissioned side of the app (docs/SPACES.md,
// the October 29 2026 alpha), served only when `shoot.mjs --spaces` is
// passed. Kept apart from buildFixture so the default harness output stays
// byte-identical: spaces are off on nearly every PDS today, and the common
// case is the one the plain run has to show. scripts/preview/spaces.mjs
// serves it (the PDS's space methods, /spaces/read, /groups/host).
//
// The groups, by the state a screen shows (`groups` in the result lists
// them; README.md "--spaces" too):
//   Morning run crew     made by you (at://<you>/space/to.atpota.tracker.group/<tid>):
//                        Rowan and Imani joined, Sol added and hasn't joined;
//                        the league Crew 400 km
//   Rainshadow riders    an Open Social group, the app added, members only:
//                        Wren's challenge Ridge 200 km, you, Wren and Dara in it
//   Tidepool swimmers    Open Social, not added, you may add it (an admin)
//   Lantern hikers       Open Social, not added, you may not
//   Quarry climbers      Open Social, adding it didn't finish (stuck)
//   Commons gardeners    Open Social, added, open to anyone
//   with `--spaces invitee`:
//   Sunday swim          Imani's, lists you as a member, you haven't joined
//   with `--spaces refused` (closed to you, and each still holds a tracker
//   of yours, so its page offers Delete what I wrote):
//   Hill repeats         Imani's, she took you off (not-member)
//   Track club           Rowan's, he deleted it (deleted)
//   Harbour rowers       Open Social, you left it on its site (not-member)
//   Dune runners         Open Social, switched off (deactivated)
//   Orchard walkers      Open Social, you're in it, its admins made the app's
//                        data readable by admins only (closed-to-members)
//   with `--spaces partial`: Rowan's and Dara's servers don't answer a group
//   read, so a board across members is missing them and says so
//   with `--spaces unopenable` (this app can't open them, and each still
//   holds a tracker of yours, so its page offers Delete what I wrote):
//   Ferry crew           Imani's, her server is on a version of the alpha
//                        this app can't read (version)
//   Pier anglers         Open Social, on no host this app knows
//                        (unknown-host)
//
// A record inside a space lives in the writer's own repo for that space, so
// the shape is space → repo did → collection → rows, what
// `com.atproto.space.listRecords({ space, repo })` answers.
export const SPACE_NS = {
  personal: `${NS}.personal`,
  group: `${NS}.group`,
  hostedGroup: `${NS}.hostedGroup`,
}
// The records a group's owner publishes its member list as (the PDS writes
// them: `publishMembers`), one per member in the owner's repo, keyed by DID.
export const MEMBER_NSID = 'com.atproto.memberspace.member'
// What createSpace is given (src/constants/spaces.js#POLICY).
export const SPACE_POLICY = {
  personal: { $type: 'com.atproto.personalspace.policy' },
  group: { $type: 'com.atproto.memberspace.policy', publishMembers: true },
}
// --spaces <words> (comma-separated): the fixture's other states, and the
// gates (spaces.mjs: what the sign-in or the PDS says; at most one).
//   invitee, refused, lookup-off, partial   (the header above)
//   unheard     as partial, and Imani's server doesn't answer either, and you
//               hold no track in Crew 400 km: nobody in it is heard from
//   clock       a clock running on this device on a time tracker in a space:
//               Stretching in your private space, or with refused, Lap clock
//               in Track club (a group closed to you)
//   empty       (with refused) Track club also holds Relay splits, a number
//               tracker with nothing logged
//   returning   this device's snapshot holds your records in your spaces, as
//               a load that last read them all wrote it, and its spaces cache
//               is kept under a gate too (a device that had spaces working)
//   unreachable / unreachable-entries   your PDS answers 503 to every read of
//               your private space's records, or to its entries only
//   capped      your private space's entry listing never ends (every page
//               hands back a cursor), so a read stops at the app's page cap
//   unconfirmed no read of a group someone else runs is answered before the
//               shot: the cold window, before a group's confirm read lands
//   queued      (with refused) this device's outbox still holds two entries
//               for Hill repeats, logged before it knew she took you off
//   timeout     Rowan's server doesn't answer a group read in time: every
//               read across members names him 'timeout' with nothing of his
//   budget      the read's call budget has no room for Dara: every read
//               across members names her 'budget' with nothing of hers
//   cut         Morning run crew's writer list stops before Rowan (as when a
//               group has more writers than the backend reads): every read
//               there says writersTruncated and leaves him out unnamed, and
//               one record of his is named 'truncated'
//   gone        Rowan deleted his latest Crew km day: a read of that one
//               record finds nothing (records [], no failure)
//   idle        Imani logged nothing on Crew 400 km: her Crew km track and
//               her join are there, no days; and Steady 10, an average of
//               the days logged that the three of you count your Crew km
//               for, so her figure there is none (where a sum is 0)
//   opened      Commons gardeners (its admins opened it to anyone) holds your
//               Seed swaps tracker and two days, written before they did
//               (logging to it is fine; making something new there isn't)
//   own-challenge (with refused) Track club also holds Lap ladder, a
//               challenge you made there, still running, not joined
//   unlisted    your PDS answers 502 to the listing of your groups (both
//               group types; your private space still lists), and this
//               device has no spaces cache: a launch that never learns which
//               groups are yours (spaceStore ownListing 'error')
//   unopenable  two groups this app can't open that still hold a tracker of
//               yours: Ferry crew (every read refused 'version') and Pier
//               anglers (the host refuses it 'unknown-host', and so does
//               every read); both sort with the closed groups
export const SPACES_VARIANTS = ['invitee', 'refused', 'lookup-off', 'partial', 'unheard', 'clock', 'empty', 'returning', 'unreachable', 'unreachable-entries', 'capped', 'unconfirmed', 'queued', 'timeout', 'budget', 'cut', 'gone', 'idle', 'opened', 'own-challenge', 'unlisted', 'unopenable']
export const SPACES_GATES = ['not-granted', 'signin-refused', 'wildcard', 'pds-off', 'scope']
// The words that say what this launch's reads meet, never what the device
// last saw: a returning device's seeds (spaces.mjs#returningDeviceCache,
// returningDeviceRecords) are made without them, and without a gate that
// shuts spaces.
export const SPACES_READ_WORDS = ['unreachable', 'unreachable-entries', 'capped', 'unconfirmed', 'timeout', 'budget', 'cut', 'unlisted']
// /spaces/read's failure codes the backend names a writer with
// (backend/lib/spaces.js#READ_FAILURE_CODES), which a word may give a
// member here: what reads across members say of them (spaces.mjs).
export const READ_FAILURE_CODES = ['unresolved', 'timeout', 'unreachable', 'refused', 'error', 'bad-response', 'too-large', 'truncated', 'budget']
// The gates that shut spaces (all but the development grant).
export const SPACES_SHUT_GATES = SPACES_GATES.filter((w) => w !== 'wildcard')
// The words whose device last read your spaces, so its snapshot holds what
// it read there (`returning`, and each word whose state needs it: a clock
// runs on a tracker the device had loaded, a read that fails or stops short
// keeps what the device held, changes were queued on records it held).
export const SPACES_RETURNING = ['returning', 'clock', 'unreachable', 'unreachable-entries', 'capped', 'queued']
// Words that only mean something beside another.
const SPACES_NEEDS = { empty: 'refused', queued: 'refused', 'own-challenge': 'refused' }

// Two other members of the group. Not real DIDs: nothing resolves them, and
// the harness answers getProfiles for them itself.
export const SPACE_MEMBERS = [
  { did: 'did:plc:preview7member7rowan', handle: 'rowan.tracker.test', displayName: 'Rowan' },
  { did: 'did:plc:preview7member7imani', handle: 'imani.tracker.test', displayName: 'Imani' },
]
// Everyone the space fixture names: the two above, Sol (added to Morning run
// crew, hasn't joined) and the two people in the Open Social groups.
export const SPACE_PEOPLE = [
  ...SPACE_MEMBERS,
  { did: 'did:plc:preview7member7sol', handle: 'sol.tracker.test', displayName: 'Sol' },
  { did: 'did:plc:preview7member7wren', handle: 'wren.tracker.test', displayName: 'Wren' },
  { did: 'did:plc:preview7member7dara', handle: 'dara.tracker.test', displayName: 'Dara' },
]
const person = (name) => SPACE_PEOPLE.find((p) => p.displayName === name)

// The group host the backend is configured with (GROUP_HOSTS' default).
export const GROUP_HOST = { origin: 'https://opensocial.fyi', name: 'opensocial.fyi', did: 'did:web:opensocial.fyi' }
// What each role may do on the host (viewer.actions is the union of a
// member's roles' actions; by default only an admin may add a space).
export const HOST_ROLE_ACTIONS = {
  admin: ['member.invite', 'member.remove', 'space.create', 'space.configure', 'space.delete'],
  member: [],
}
// An admin's roles: the reference host gives a group's founder both
// (packages/group-host/src/bootstrap.ts), and a space readable by `member`
// is read by holders of that role (access.ts#canRead), admins included.
const ADMIN = ['admin', 'member']
export const hostedUriOf = (groupDid) => `at://${groupDid}/space/${SPACE_NS.hostedGroup}/self`

/** The --spaces words as a list, fixture words then a gate ('on' and '' are the plain fixture). */
export function spacesWords(variant) {
  const words = String(variant || '')
    .split(',')
    .map((s) => s.trim())
    .filter((w) => w && w !== 'on' && w !== 'true')
  const known = [...SPACES_VARIANTS, ...SPACES_GATES]
  for (const w of words) if (!known.includes(w)) throw new Error(`Unknown --spaces word "${w}". Have: ${known.join(', ')}`)
  const gates = SPACES_GATES.filter((w) => words.includes(w))
  if (gates.length > 1) throw new Error(`--spaces takes one gate at most, not ${gates.join(' and ')}`)
  for (const [w, needs] of Object.entries(SPACES_NEEDS)) {
    if (words.includes(w) && !words.includes(needs)) throw new Error(`--spaces ${w} is about a group closed to you: add ${needs} (--spaces ${needs},${w})`)
  }
  return known.filter((w) => words.includes(w))
}

/** The words a returning device's seeds are made with: the --spaces words less SPACES_READ_WORDS and a gate that shuts spaces. */
export function seedWords(variant) {
  return spacesWords(variant).filter((w) => !SPACES_READ_WORDS.includes(w) && !SPACES_SHUT_GATES.includes(w))
}

export function buildSpaceFixture(did = PREVIEW_DID, now = new Date(), { variant = '' } = {}) {
  const words = spacesWords(variant)
  const has = (w) => words.includes(w)
  const iso = (d) => new Date(d).toISOString()
  const groupSkey = tidAt(at(now, 30, 9).getTime())
  const personalUri = `at://${did}/space/${SPACE_NS.personal}/self`
  const groupUri = `at://${did}/space/${SPACE_NS.group}/${groupSkey}`
  const [rowan, imani] = SPACE_MEMBERS
  const sol = person('Sol')
  const wren = person('Wren')
  const dara = person('Dara')

  // space → repo → collection → [{ rkey, cid, value }]
  const repos = {}
  const put = (space, repo, collection, rkey, value) => {
    const bySpace = (repos[space] ||= {})
    const byRepo = (bySpace[repo] ||= {})
    const rows = (byRepo[collection] ||= [])
    rows.push({ rkey, cid: fakeCid(`${space}/${repo}/${collection}/${rkey}`), collection, value })
    return `${space}/${repo}/${collection}/${rkey}`
  }
  // The spaces made on a PDS (the personal one and the app-made groups):
  // who made each, and its policy. A group host's spaces are `host`'s.
  const spaces = []
  const members = {}
  const groups = []
  // `deleted`: its owner deleted it (deleteSpace tombstones it and takes
  // the owner's own repo there; the members' repos stay, unread).
  // `refuse`: every read of it across members is refused with that code
  // (a server this app can't read: 'version'; one that admits only other
  // apps: 'app-refused'), and nothing written there is seen.
  const made = (uri, authority, type, skey, policy, list = null, { deleted = false, refuse = null } = {}) => {
    spaces.push({ uri, type, skey, authority, policy, ...(deleted ? { deleted: true } : {}), ...(refuse ? { refuse } : {}) })
    if (list) members[uri] = list.map((d) => ({ did: d, read: true, write: true }))
    // publishMembers: the owner's repo holds a member record per member.
    if (list && policy.publishMembers && !deleted) for (const d of list) put(uri, authority, MEMBER_NSID, d.replace('%3A', ':'), { $type: MEMBER_NSID, read: true, write: true })
  }
  const numberTrack = (space, repo, when, fields) =>
    put(space, repo, C.number, tidAt(when.getTime()), {
      $type: C.number,
      inputMethod: 'value',
      unit: 'km',
      scale: 1,
      color: 'moss',
      visibility: 'unlisted',
      createdAt: iso(when),
      updatedAt: iso(at(now, 2, 9)),
      ...fields,
    })
  const logDays = (space, repo, trackUri, days) => {
    for (const [off, value] of days) {
      const when = at(now, off, 7.5)
      const date = dateKey(dayOf(now, off))
      put(space, repo, C.entry, deterministicEntryRkey(trackUri, date), {
        $type: C.entry,
        tracker: trackUri,
        trackerKind: 'number',
        date,
        value,
        createdAt: iso(when),
        updatedAt: iso(when),
      })
    }
  }
  const descriptor = (space, repo, when, name, description) =>
    put(space, repo, C.folder, tidAt(when.getTime()), {
      $type: C.folder,
      name,
      ...(description ? { description } : {}),
      members: [],
      visibility: 'unlisted',
      createdAt: iso(when),
      updatedAt: iso(when),
    })
  const KM_GOAL = (target) => ({ type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: target })
  // A challenge in a group, and each person's tracker, participant record
  // and days for it (descending figures, so a board has a real order).
  const league = (space, author, { name, description, start, end, target, when, crew, track }) => {
    const challengeUri = put(space, author, C.challenge, tidAt(when.getTime()), {
      $type: C.challenge,
      name,
      description,
      substrate: 'number',
      startDate: iso(at(now, start, 7)),
      endDate: iso(at(now, end, 7)),
      visibility: 'unlisted',
      goal: KM_GOAL(target),
      template: { inputMethod: 'value', unit: 'km', scale: 1, color: 'moss' },
      createdAt: iso(when),
      updatedAt: iso(when),
    })
    for (const m of crew) {
      const trackUri = numberTrack(space, m.repo, new Date(when.getTime() + 60_000 * (1 + m.off)), { name: track, goal: KM_GOAL(target) })
      put(space, m.repo, C.challengeParticipant, tidAt(when.getTime() + 3_600_000 + 60_000 * m.off), {
        $type: C.challengeParticipant,
        challenge: challengeUri,
        tracker: trackUri,
        trackerKind: 'number',
        joinedVia: 'clone',
        createdAt: iso(new Date(when.getTime() + 3_600_000)),
      })
      logDays(space, m.repo, trackUri, m.days)
    }
    return challengeUri
  }

  // ---- the private space: one number track, logged for the last few days.
  //      Not "Weight": the public account already has a Weight tracker.
  made(personalUri, did, SPACE_NS.personal, 'self', SPACE_POLICY.personal)
  const pulseRkey = tidAt(at(now, 26, 8).getTime())
  const pulseUri = put(personalUri, did, C.number, pulseRkey, {
    $type: C.number,
    name: 'Resting pulse',
    description: 'Off the public network.',
    inputMethod: 'value',
    unit: 'bpm',
    scale: 0,
    color: 'plum',
    visibility: 'unlisted',
    createdAt: iso(at(now, 26, 8)),
    updatedAt: iso(at(now, 1, 8)),
  })
  const PULSES = [
    [4, 58],
    [3, 57],
    [2, 59],
    [1, 56],
  ]
  for (const [off, value] of PULSES) {
    const when = at(now, off, 7.5)
    const date = dateKey(dayOf(now, off))
    put(personalUri, did, C.entry, deterministicEntryRkey(pulseUri, date), {
      $type: C.entry,
      tracker: pulseUri,
      trackerKind: 'number',
      date,
      value,
      createdAt: iso(when),
      updatedAt: iso(when),
    })
  }

  // ---- Morning run crew, made by you: a memberspace whose members are
  //      published. Rowan and Imani joined (each wrote into it); Sol was
  //      added and hasn't joined (no repo there yet), so only the owner sees
  //      him, as "added, hasn't joined".
  made(groupUri, did, SPACE_NS.group, groupSkey, SPACE_POLICY.group, [rowan.did, imani.did, sol.did])
  put(groupUri, did, C.folder, tidAt(at(now, 30, 9.1).getTime()), {
    $type: C.folder,
    name: 'Morning run crew',
    description: 'Five of us, same route, off the firehose.',
    members: [],
    visibility: 'unlisted',
    createdAt: iso(at(now, 30, 9.1)),
    updatedAt: iso(at(now, 30, 9.1)),
  })
  // ---- the group league, and the three members' own tracks in the space
  //      A permissioned board is assembled from EVERY member's repo, so each
  //      member carries their own clone of the template plus their entries;
  //      that is what `POST /spaces/read` returns and what
  //      `useSpaceLeaderboard` ranks.
  const crewTrack = (repo, off) =>
    put(groupUri, repo, C.number, tidAt(at(now, 30, 9.2 + off).getTime()), {
      $type: C.number,
      name: 'Crew km',
      inputMethod: 'value',
      unit: 'km',
      scale: 1,
      color: 'moss',
      visibility: 'unlisted',
      goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 4000 },
      createdAt: iso(at(now, 30, 9.2)),
      updatedAt: iso(at(now, 2, 9)),
    })

  const leagueRkey = tidAt(at(now, 29, 9).getTime())
  const leagueUri = put(groupUri, did, C.challenge, leagueRkey, {
    $type: C.challenge,
    name: 'Crew 400 km',
    description: 'Four weeks, one route, nobody outside the group sees it.',
    substrate: 'number',
    startDate: iso(at(now, 28, 7)),
    endDate: iso(at(now, -2, 7)),
    visibility: 'unlisted',
    goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 4000 },
    template: { inputMethod: 'value', unit: 'km', scale: 1, color: 'moss' },
    allowlist: SPACE_MEMBERS.map((m) => m.did),
    createdAt: iso(at(now, 29, 9)),
    updatedAt: iso(at(now, 29, 9)),
  })

  // you · Rowan · Imani — descending km so the board has a real order.
  const CREW = [
    { repo: did, name: null, off: 0, days: [[9, 121], [6, 96], [4, 88], [2, 74]] },
    { repo: rowan.did, name: rowan.displayName, off: 0.1, days: [[8, 140], [5, 132], [3, 118], [1, 96]] },
    { repo: imani.did, name: imani.displayName, off: 0.2, days: [[7, 64], [4, 52], [2, 47]] },
  ]
  // --spaces gone: the entries a member deleted after they were written, as
  // { uri, tracker, value } (a link to one finds nothing now).
  const removed = []
  const crewTracks = new Map()
  for (const m of CREW) {
    // --spaces unheard: you never took a track in it, so nobody in it is
    // heard from once the others' servers don't answer.
    if (has('unheard') && m.repo === did) continue
    const trackUri = crewTrack(m.repo, m.off)
    crewTracks.set(m.repo, trackUri)
    put(groupUri, m.repo, C.challengeParticipant, tidAt(at(now, 28, 10 + m.off).getTime()), {
      $type: C.challengeParticipant,
      challenge: leagueUri,
      tracker: trackUri,
      trackerKind: 'number',
      joinedVia: 'clone',
      ...(m.name ? { displayName: m.name } : {}),
      createdAt: iso(at(now, 28, 10)),
    })
    // --spaces idle: Imani joined and logged nothing (her track, no days).
    if (has('idle') && m.repo === imani.did) continue
    // --spaces gone: Rowan deleted his latest day (the last in CREW's list).
    const days = has('gone') && m.repo === rowan.did ? m.days.slice(0, -1) : m.days
    logDays(groupUri, m.repo, trackUri, days)
    for (const [off, value] of m.days.slice(days.length)) {
      const date = dateKey(dayOf(now, off))
      const when = iso(at(now, off, 7.5))
      removed.push({ uri: `${groupUri}/${m.repo}/${C.entry}/${deterministicEntryRkey(trackUri, date)}`, tracker: trackUri, value: { $type: C.entry, tracker: trackUri, trackerKind: 'number', date, value, createdAt: when, updatedAt: when } })
    }
  }
  // --spaces idle: a second league whose figure is an average (Steady 10:
  // the mean of the days logged), each of you counting your Crew km. With
  // no days Imani's average is no figure at all (deriveGoalStatus's null),
  // where Crew 400 km's sum of nothing is a real 0.
  if (has('idle')) {
    const steadyRkey = tidAt(at(now, 27, 9).getTime())
    const steadyUri = put(groupUri, did, C.challenge, steadyRkey, {
      $type: C.challenge,
      name: 'Steady 10',
      description: 'Ten kilometres a run, on average.',
      substrate: 'number',
      startDate: iso(at(now, 26, 7)),
      endDate: iso(at(now, -4, 7)),
      visibility: 'unlisted',
      goal: { type: 'reach', basis: 'value', aggregation: 'mean', direction: 'increase', targetValue: 100 },
      template: { inputMethod: 'value', unit: 'km', scale: 1, color: 'moss' },
      allowlist: SPACE_MEMBERS.map((m) => m.did),
      createdAt: iso(at(now, 27, 9)),
      updatedAt: iso(at(now, 27, 9)),
    })
    for (const m of CREW) {
      if (!crewTracks.has(m.repo)) continue
      put(groupUri, m.repo, C.challengeParticipant, tidAt(at(now, 26, 10 + m.off).getTime()), {
        $type: C.challengeParticipant,
        challenge: steadyUri,
        tracker: crewTracks.get(m.repo),
        trackerKind: 'number',
        joinedVia: 'bind',
        ...(m.name ? { displayName: m.name } : {}),
        createdAt: iso(at(now, 26, 10)),
      })
    }
  }
  groups.push({ key: 'crew', name: 'Morning run crew', kind: 'own', uri: groupUri, authority: did, state: 'yours', note: 'Rowan and Imani joined; Sol added, not joined; Crew 400 km' })

  // ---- Open Social groups on the group host. Each is an account whose PDS
  //      is the host; the host is the authority of its spaces and answers
  //      fyi.opensocial.getActorGroups, getGroup and createSpace
  //      (spaces.mjs#makeGroupHost). `made`: the app's space exists on the
  //      host (createSpace says SpaceAlreadyExists); `spaces`: the group's
  //      index (getGroup.spaces), which is what "added" reads.
  const hosted = []
  // Set under `refused`: Track club's space (`clock` puts its tracker there),
  // and the ops `queued` leaves in this device's outbox.
  let closedTrackClub = null
  const queuedOps = []
  const hostGroup = (key, g) => {
    const uri = hostedUriOf(g.did)
    hosted.push({ key, uri, made: false, spaces: [], ...g })
    groups.push({ key, name: g.displayName, kind: 'hosted', uri, did: g.did, handle: g.handle, state: g.state, note: g.note })
    return uri
  }
  const appSpace = (groupDid, readableBy) => ({ uri: hostedUriOf(groupDid), type: SPACE_NS.hostedGroup, name: APP_NAME, readableBy })

  // Added and members-only, with Wren's challenge and three people in it
  // (you among them: your PDS lists the space, since you wrote into it).
  const rainshadow = 'did:plc:preview7group7rainshadow'
  const rainUri = hostGroup('rainshadow', {
    did: rainshadow,
    handle: 'rainshadow-riders.opensocial.fyi',
    displayName: 'Rainshadow riders',
    description: 'Gravel rides east of the ridge, most weekends.',
    members: [
      { did, roles: ['member'] },
      { did: wren.did, roles: ADMIN },
      { did: dara.did, roles: ['member'] },
    ],
    made: true,
    spaces: [appSpace(rainshadow, ['member'])],
    state: 'added-private',
    note: "Wren's Ridge 200 km: Wren, you, Dara",
  })
  league(rainUri, wren.did, {
    name: 'Ridge 200 km',
    description: 'Two hundred kilometres before the clocks change.',
    start: 20,
    end: -6,
    target: 2000,
    when: at(now, 21, 18),
    track: 'Cycling',
    crew: [
      { repo: wren.did, off: 0, days: [[9, 412], [6, 388], [3, 355], [1, 290]] },
      { repo: did, off: 1, days: [[7, 305], [4, 260], [2, 218]] },
      { repo: dara.did, off: 2, days: [[8, 210], [5, 186], [2, 164]] },
    ],
  })

  // Not added; you're an admin, so you may add it. Its index lists another
  // app's space, which is never taken for this app's.
  const tidepool = 'did:plc:preview7group7tidepool'
  hostGroup('tidepool', {
    did: tidepool,
    handle: 'tidepool.opensocial.fyi',
    displayName: 'Tidepool swimmers',
    description: 'Cold water, early mornings.',
    url: 'https://tidepool.example',
    members: [
      { did, roles: ADMIN },
      { did: wren.did, roles: ['member'] },
    ],
    spaces: [{ uri: `at://${tidepool}/space/dev.rainshare.board/rainshare`, type: 'dev.rainshare.board', name: 'Rainshare', readableBy: ['member'] }],
    state: 'not-added-can-add',
    note: 'Add it: createSpace answers, the page turns to added',
  })

  // Not added; you're a member without space.create.
  hostGroup('lantern', {
    did: 'did:plc:preview7group7lantern',
    handle: 'lantern-hikers.opensocial.fyi',
    displayName: 'Lantern hikers',
    description: 'Night walks on the last Friday of the month.',
    members: [
      { did, roles: ['member'] },
      { did: dara.did, roles: ADMIN },
      { did: wren.did, roles: ['member'] },
    ],
    state: 'not-added-cannot-add',
    note: 'An admin of the group can add it',
  })

  // The space exists on the host but the group's index doesn't list it (a
  // create that stopped half way): createSpace answers SpaceAlreadyExists
  // and the backend gives up with `stuck`. This device remembers trying
  // (the spaces cache's `stuck`, spaces.mjs#spacesDeviceStorage).
  const quarry = 'did:plc:preview7group7quarry'
  const quarryUri = hostGroup('quarry', {
    did: quarry,
    handle: 'quarry.opensocial.fyi',
    displayName: 'Quarry climbers',
    description: 'Bouldering at the old quarry.',
    members: [
      { did, roles: ADMIN },
      { did: dara.did, roles: ['member'] },
    ],
    made: true,
    state: 'stuck',
    note: "Adding it didn't finish (and adding again stays stuck)",
  })

  // Added, and its admins opened it to anyone.
  const commons = 'did:plc:preview7group7commons'
  const commonsUri = hostGroup('commons', {
    did: commons,
    handle: 'commons-garden.opensocial.fyi',
    displayName: 'Commons gardeners',
    description: 'The plots behind the library.',
    members: [
      { did, roles: ['member'] },
      { did: wren.did, roles: ADMIN },
      { did: dara.did, roles: ['member'] },
    ],
    made: true,
    spaces: [appSpace(commons, ['member', 'public'])],
    state: 'open',
    note: 'Open to anyone: not offered for private data',
  })
  // --spaces opened: your tracker and two days there, written while it was
  // members only (your PDS lists the space, as for any space you wrote
  // into). Logging to it now is fine (the host takes a member's write, and
  // its page says anyone can read it); making a new tracker or challenge
  // there isn't (spaces.mjs#checkSpaceWrite).
  if (has('opened')) {
    const swaps = numberTrack(commonsUri, did, at(now, 27, 18), { name: 'Seed swaps', inputMethod: 'counter', unit: 'packets', scale: 0, color: 'moss' })
    logDays(commonsUri, did, swaps, [
      [20, 3],
      [13, 5],
    ])
  }

  // ---- --spaces invitee: Imani's group lists you as a member (her published
  //      member records) and you haven't joined: no repo of yours there, so
  //      your PDS doesn't list it. Its link opens it; Join writes your
  //      membership record.
  if (has('invitee')) {
    const skey = tidAt(at(now, 12, 19).getTime())
    const uri = `at://${imani.did}/space/${SPACE_NS.group}/${skey}`
    made(uri, imani.did, SPACE_NS.group, skey, SPACE_POLICY.group, [did, rowan.did])
    descriptor(uri, imani.did, at(now, 12, 19.1), 'Sunday swim', 'The lido, then breakfast.')
    league(uri, imani.did, {
      name: 'Swim 20 km',
      description: 'Lengths add up.',
      start: 10,
      end: -18,
      target: 200,
      when: at(now, 11, 20),
      track: 'Swimming',
      crew: [
        { repo: imani.did, off: 0, days: [[8, 24], [4, 22], [1, 20]] },
        { repo: rowan.did, off: 1, days: [[7, 18], [3, 16]] },
      ],
    })
    groups.push({ key: 'sunday', name: 'Sunday swim', kind: 'own', uri, authority: imani.did, state: 'invitee', note: "Imani's; you were added and haven't joined; Join" })
  }

  // ---- --spaces refused: two groups closed to you that still hold records
  //      of yours (your PDS lists a space you wrote into, for good), so the
  //      page offers to delete what you wrote.
  if (has('refused')) {
    // Imani's, and she took you off: the read is refused (not-member).
    const skey = tidAt(at(now, 40, 18).getTime())
    const uri = `at://${imani.did}/space/${SPACE_NS.group}/${skey}`
    made(uri, imani.did, SPACE_NS.group, skey, SPACE_POLICY.group, [rowan.did])
    descriptor(uri, imani.did, at(now, 40, 18.1), 'Hill repeats', 'Tuesdays, the long hill.')
    const reps = put(uri, did, C.number, tidAt(at(now, 38, 19).getTime()), {
      $type: C.number,
      name: 'Hill repeats',
      inputMethod: 'counter',
      unit: 'reps',
      scale: 0,
      color: 'brick',
      visibility: 'unlisted',
      createdAt: iso(at(now, 38, 19)),
      updatedAt: iso(at(now, 24, 19)),
    })
    logDays(uri, did, reps, [[38, 6], [31, 8], [24, 9]])
    groups.push({ key: 'hill', name: 'Hill repeats', kind: 'own', uri, authority: imani.did, state: 'removed', note: 'Imani took you off; your tracker and 3 days are still there' })
    // --spaces queued: yesterday and today logged on Hill repeats 40 and 25
    // minutes ago, before this device knew Imani took you off, still in its
    // outbox (state/outbox.js's ops, keyed as outbox.js#opKey keys an op
    // into a space).
    if (has('queued')) {
      for (const [off, value, mins] of [
        [1, 7, 40],
        [0, 5, 25],
      ]) {
        const date = dateKey(dayOf(now, off))
        const rkey = deterministicEntryRkey(reps, date)
        const when = iso(now.getTime() - mins * 60_000)
        const record = { $type: C.entry, tracker: reps, trackerKind: 'number', date, value, createdAt: when, updatedAt: when }
        queuedOps.push({ key: `${did}::${uri}::${C.entry}::${rkey}`, id: `preview-queued-${off}`, did, type: 'put', collection: C.entry, rkey, record, space: uri, ts: Date.parse(when) })
      }
    }

    // An Open Social group you left on its site: the host no longer lists
    // you, so the backend refuses its read (not-member).
    const harbour = 'did:plc:preview7group7harbour'
    const harbourUri = hostGroup('harbour', {
      did: harbour,
      handle: 'harbour-rowers.opensocial.fyi',
      displayName: 'Harbour rowers',
      description: 'Sculls out of the north basin.',
      members: [
        { did: wren.did, roles: ADMIN },
        { did: dara.did, roles: ['member'] },
      ],
      made: true,
      spaces: [appSpace(harbour, ['member'])],
      state: 'left',
      note: 'You left it on its site; your tracker and 3 days are still there',
    })
    const rowing = numberTrack(harbourUri, did, at(now, 33, 18), { name: 'Rowing', color: 'slate' })
    logDays(harbourUri, did, rowing, [[33, 62], [26, 71], [19, 80]])

    // Rowan's, and he deleted it: its read says `deleted`. Nobody can read
    // its name any more (it was in his repo there).
    const trackSkey = tidAt(at(now, 52, 18).getTime())
    const trackUri = `at://${rowan.did}/space/${SPACE_NS.group}/${trackSkey}`
    made(trackUri, rowan.did, SPACE_NS.group, trackSkey, SPACE_POLICY.group, [did, imani.did], { deleted: true })
    const laps = numberTrack(trackUri, did, at(now, 50, 18), { name: 'Track laps', inputMethod: 'counter', unit: 'laps', scale: 0, color: 'mustard' })
    logDays(trackUri, did, laps, [[50, 12], [43, 14]])
    groups.push({ key: 'track', name: 'Track club', kind: 'own', uri: trackUri, authority: rowan.did, state: 'deleted', note: 'Rowan deleted it; your tracker and 2 days are still there' })
    closedTrackClub = trackUri
    // --spaces empty: a tracker there with nothing logged (From another app
    // is offered for one: it has no entries).
    if (has('empty')) numberTrack(trackUri, did, at(now, 48, 18), { name: 'Relay splits', color: 'mustard' })
    // --spaces own-challenge: a challenge you made there before he deleted
    // it, running to after now, that you never joined: its page says once
    // that the group was deleted and offers no Join and no Invite (the store
    // would refuse a place, a copy or Track laps there: the group is closed).
    if (has('own-challenge')) {
      const made = at(now, 51, 19)
      put(trackUri, did, C.challenge, tidAt(made.getTime()), {
        $type: C.challenge,
        name: 'Lap ladder',
        description: 'A hundred laps before the first frost.',
        substrate: 'number',
        startDate: iso(at(now, 49, 7)),
        endDate: iso(at(now, -21, 7)),
        visibility: 'unlisted',
        goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 100 },
        template: { inputMethod: 'counter', unit: 'laps', scale: 0, color: 'mustard' },
        createdAt: iso(made),
        updatedAt: iso(made),
      })
    }

    // An Open Social group that's switched off: the host leaves it out of
    // your groups and answers getGroup with `deactivated` alone.
    const dune = 'did:plc:preview7group7dune'
    const duneUri = hostGroup('dune', {
      did: dune,
      handle: 'dune-runners.opensocial.fyi',
      displayName: 'Dune runners',
      description: 'Sand, at low tide.',
      deactivated: true,
      members: [
        { did, roles: ['member'] },
        { did: wren.did, roles: ADMIN },
      ],
      made: true,
      spaces: [appSpace(dune, ['member'])],
      state: 'deactivated',
      note: 'Switched off; your tracker and 2 days are still there',
    })
    const sand = numberTrack(duneUri, did, at(now, 45, 18), { name: 'Sand runs', color: 'kraft' })
    logDays(duneUri, did, sand, [[45, 41], [38, 52]])

    // An Open Social group you're in, whose admins made the app's data
    // readable by admins only: the host still vouches for you, the read is
    // refused, and the host shows you nothing of who reads it.
    const orchard = 'did:plc:preview7group7orchard'
    const orchardUri = hostGroup('orchard', {
      did: orchard,
      handle: 'orchard-walkers.opensocial.fyi',
      displayName: 'Orchard walkers',
      description: 'Sunday walks through the old orchards.',
      members: [
        { did, roles: ['member'] },
        { did: dara.did, roles: ADMIN },
      ],
      made: true,
      spaces: [appSpace(orchard, ['admin'])],
      state: 'closed-to-members',
      note: 'Readable by its admins only; your tracker and 2 days are still there',
    })
    const walks = numberTrack(orchardUri, did, at(now, 36, 18), { name: 'Orchard walks', color: 'moss' })
    logDays(orchardUri, did, walks, [[36, 63], [29, 58]])
  }

  // ---- --spaces unopenable: two groups this app can't open that still hold
  //      a tracker of yours (your PDS lists a space you wrote into, for
  //      good): each row sorts with the closed ones and says it can't be
  //      opened here, and each page offers Delete what I wrote.
  if (has('unopenable')) {
    // Imani's, on a server this app can't read yet: every read of it across
    // members is refused 'version'. Nobody can read its name here.
    const ferrySkey = tidAt(at(now, 30, 18).getTime())
    const ferryUri = `at://${imani.did}/space/${SPACE_NS.group}/${ferrySkey}`
    made(ferryUri, imani.did, SPACE_NS.group, ferrySkey, SPACE_POLICY.group, [did], { refuse: 'version' })
    descriptor(ferryUri, imani.did, at(now, 30, 18.1), 'Ferry crew', 'The 7:10 across, every weekday.')
    const crossings = numberTrack(ferryUri, did, at(now, 28, 19), { name: 'Crossings', inputMethod: 'counter', unit: 'crossings', scale: 0, color: 'slate' })
    logDays(ferryUri, did, crossings, [[28, 2], [21, 2]])
    groups.push({ key: 'ferry', name: 'Ferry crew', kind: 'own', uri: ferryUri, authority: imani.did, state: 'version', note: "Imani's, on a server this app can't read; your tracker and 2 days are still there" })
    // An Open Social group on no host this app knows: the group host answers
    // getGroup GroupNotFound (the backend's unknown-host, the row's
    // hostRefused), and the backend refuses every read of it the same way.
    const pier = 'did:plc:preview7group7pier'
    const pierUri = hostedUriOf(pier)
    const catches = numberTrack(pierUri, did, at(now, 26, 18), { name: 'Catches', inputMethod: 'counter', unit: 'fish', scale: 0, color: 'kraft' })
    logDays(pierUri, did, catches, [[26, 3], [19, 1]])
    groups.push({ key: 'pier', name: 'Pier anglers', kind: 'hosted', uri: pierUri, did: pier, handle: 'pier-anglers.opensocial.fyi', state: 'unknown-host', note: 'On no host this app knows; your tracker and 2 days are still there' })
  }

  // ---- --spaces clock: a clock running on this device, 42 minutes in, on a
  //      time tracker in a space (a clock on a space tracker never writes the
  //      public timer singleton: trackerStore#isLocalClock, so it lives in
  //      the snapshot's runningTimer). In your private space, or with
  //      `refused` in Track club, the group Rowan deleted, where the page's
  //      lock line sits beside a Stop that still works. Two earlier sessions
  //      each, so the week by category has something in it.
  let clock = null
  if (has('clock')) {
    const closed = !!closedTrackClub
    const space = closed ? closedTrackClub : personalUri
    const cats = closed ? ['Laps', 'Drills'] : ['Hips', 'Shoulders']
    const made = at(now, closed ? 49 : 20, 18)
    const timeUri = put(space, did, C.time, tidAt(made.getTime()), {
      $type: C.time,
      name: closed ? 'Lap clock' : 'Stretching',
      inputMethod: 'clock',
      categories: cats,
      color: closed ? 'mustard' : 'slate',
      visibility: 'unlisted',
      createdAt: iso(made),
      updatedAt: iso(made),
    })
    for (const [off, h, min, cat] of [
      [3, 7.25, 18, cats[0]],
      [1, 7.5, 24, cats[1]],
    ]) {
      const start = at(now, off, h)
      const end = new Date(start.getTime() + min * 60_000)
      put(space, did, C.entry, tidAt(start.getTime()), {
        $type: C.entry,
        tracker: timeUri,
        trackerKind: 'time',
        date: dateKey(start),
        value: min * 60,
        startedAt: iso(start),
        endedAt: iso(end),
        choice: cat,
        createdAt: iso(end),
      })
    }
    clock = { trackerUri: timeUri, startedAt: iso(now.getTime() - 42 * 60_000), category: cats[0], note: null }
  }

  // What a read across members says of a member whose records it couldn't
  // bring (a READ_FAILURE_CODES code): Rowan's and Dara's own servers don't
  // answer with `partial`, and Imani's too with `unheard`; Rowan's is too
  // slow with `timeout`; the call budget has no room for Dara with `budget`.
  const readFails = {}
  if (has('partial') || has('unheard')) for (const p of [rowan, dara, ...(has('unheard') ? [imani] : [])]) readFails[p.did] = 'unreachable'
  if (has('timeout')) readFails[rowan.did] = 'timeout'
  if (has('budget')) readFails[dara.did] = 'budget'
  // `cut`: whose repos a space's writer list stops before ({ [space]: [did] }).
  const writersCut = has('cut') ? { [groupUri]: [rowan.did] } : {}

  return {
    did,
    now: iso(now),
    variant: words,
    personalUri,
    groupUri,
    // The spaces made on a PDS (the personal one and the app-made groups),
    // with their authority and policy.
    spaces,
    // Each app-made group's member list, as its owner reads it
    // (com.atproto.memberspace.listMembers); the owner is never on it.
    members,
    repos,
    // The group host and its groups (spaces.mjs#makeGroupHost).
    host: { ...GROUP_HOST, groups: hosted },
    // Every group above, by the state it shows: { key, name, kind, uri,
    // authority?, did?, handle?, state, note }.
    groups,
    // This device: the group host lookup is on unless `lookup-off`, and it
    // remembers that adding the app to Quarry climbers didn't finish.
    // `returning`: its snapshot holds your records in your spaces (and each
    // word in SPACES_RETURNING says so too); `clock`: the clock it has
    // running, as the store keeps it ({ trackerUri, startedAt, category,
    // note }); `outbox`: the ops still queued in it (`queued`).
    device: { lookup: !has('lookup-off'), stuck: [quarryUri], returning: SPACES_RETURNING.some(has), clock, outbox: queuedOps },
    people: SPACE_PEOPLE,
    // `partial`, `unheard`, `timeout`, `budget`: { [did]: code }, the
    // members a read across members brings nothing of, each named in its
    // `failures` with that code (spaces.mjs#makeSpacesWorld's read).
    readFails,
    // `cut`: { [space]: [did] }, the writers a space's listing stops before
    // (the read says writersTruncated and leaves them out unnamed; one
    // record of theirs is named 'truncated').
    writersCut,
    // `gone`: the entries a member deleted, [{ uri, tracker, value }]: a
    // link to one finds nothing now (shoot.mjs's space-entry: shortcut can
    // still name it).
    removed,
    // What your PDS answers a read of your own records in your private space
    // (com.atproto.space.listRecords): `unreachable`, a 503 for every
    // collection; `unreachable-entries`, for the entry collection; `capped`,
    // an entry listing that never ends. spaces.mjs#makeSpacesWorld.
    ownReads: {
      space: personalUri,
      failing: has('unreachable') ? 'all' : has('unreachable-entries') ? [C.entry] : [],
      endless: has('capped') ? [C.entry] : [],
    },
    // `unconfirmed`: no read of a group someone else runs is answered
    // before the shot (shoot.mjs holds them; spaces.mjs#readsOthersGroup).
    holdOthersReads: has('unconfirmed'),
    // `unlisted`: the space types whose com.atproto.space.listSpaces your
    // PDS answers with a 502 (the two group types), and no spaces cache on
    // this device (spaces.mjs#spacesDeviceStorage).
    listingFails: has('unlisted') ? [SPACE_NS.group, SPACE_NS.hostedGroup] : [],
  }
}
