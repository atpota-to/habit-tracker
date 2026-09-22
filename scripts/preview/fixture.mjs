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
//
// Sample content mirrors docs/multitrack/artboards/{Week,Log,Solo-Time,
// Solo-Project,Solo-Dataset}.dc.html. In those boards "now" is Sat 19 Sep 14:32,
// so every figure below is expressed as a whole-day offset back from `now`
// (today = 0, yesterday = 1 …) with the week running Mon(5) … Sat(0).
//
// Everything is deterministic: same `did` + same `now` ⇒ byte-identical output.

import { createHash } from 'node:crypto'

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
}

// The identity the harness signs in as. Not a real DID — nothing resolves it.
export const PREVIEW_DID = 'did:plc:preview7harness7fixturez'
export const PREVIEW_HANDLE = 'preview.tracker.test'
export const PREVIEW_DISPLAY_NAME = 'Preview'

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
const fakeCid = (seed) => `bafyrei${base32(sha(seed)).slice(0, 52)}`

// ------------------------------------------------------------------ date maths

const pad = (n) => String(n).padStart(2, '0')
const dateKey = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`

// Local midnight, `off` whole days before `now`.
const dayOf = (now, off) => new Date(now.getFullYear(), now.getMonth(), now.getDate() - off)
// A local wall-clock moment: `off` days back, at `hour` expressed as a float
// (12.17 = 12:10), which is how the artboards encode their times.
function at(now, off, hour) {
  const d = dayOf(now, off)
  d.setHours(0, 0, 0, 0)
  d.setMilliseconds(Math.round(hour * 3600 * 1000))
  return d
}

// Small LCG so the older filler history is varied but identical run to run.
function rng(seed) {
  let s = seed >>> 0
  return () => {
    s = (s * 1664525 + 1013904223) >>> 0
    return s / 0x100000000
  }
}

// -------------------------------------------------------------------- builders

export function buildFixture(did = PREVIEW_DID, now = new Date(), opts = {}) {
  // `theme` rides the preferences record so `shoot.mjs --theme dark` is not undone
  // by SettingsSync applying a light record to the DOM after boot.
  const themePref = opts.theme === 'dark' ? 'dark' : 'light'
  const nowMs = now.getTime()
  const iso = (d) => new Date(d).toISOString()
  const uriOf = (collection, rkey) => `at://${did}/${collection}/${rkey}`

  const records = {}
  for (const nsid of Object.values(C)) records[nsid] = []

  const push = (collection, rkey, value) => {
    const row = { uri: uriOf(collection, rkey), cid: fakeCid(`${collection}/${rkey}`), value }
    records[collection].push(row)
    return row
  }

  // A tracker record + its { substrate, uri, cid, rkey, value } store row.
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
    ;(entriesByTracker[trackerUri] ||= []).push({ uri: row.uri, cid: row.cid, rkey, value: row.value })
    return row
  }

  // -- number: one datapoint per day, deterministic rkey ---------------------
  function numberEntry(t, off, real, { hour = 9, note } = {}) {
    const scale = t.value.scale || 0
    const when = at(now, off, hour)
    const date = dateKey(when)
    entry(t.uri, deterministicEntryRkey(t.uri, date), {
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
  function session(t, off, startHour, durHours, category, seq) {
    const start = at(now, off, startHour)
    const end = new Date(start.getTime() + durHours * 3600 * 1000)
    entry(t.uri, tidAt(start.getTime(), LANE.time + seq), {
      trackerKind: 'time',
      date: dateKey(start), // a session belongs wholly to startedAt's local day
      value: Math.round(durHours * 3600),
      startedAt: iso(start),
      endedAt: iso(end),
      choice: category,
      visibility: t.value.visibility,
      createdAt: iso(end),
    })
  }

  // -- list: a page, value always 1, text in `note` --------------------------
  function note(t, off, hour, text, seq) {
    const when = at(now, off, hour)
    entry(t.uri, tidAt(when.getTime(), LANE.list + seq), {
      trackerKind: 'list',
      date: dateKey(when),
      value: 1,
      note: text,
      visibility: t.value.visibility,
      createdAt: iso(when),
    })
  }

  // -- dataset: a row, NO `value`, data in `fields[]` ------------------------
  function row(t, off, hour, fields, seq) {
    const when = at(now, off, hour)
    entry(t.uri, tidAt(when.getTime(), LANE.dataset + seq), {
      trackerKind: 'dataset',
      date: dateKey(when),
      fields,
      visibility: t.value.visibility,
      createdAt: iso(when),
    })
  }

  // ======================================================== 1. Reading (time)
  const reading = tracker('time', 240, {
    name: 'Reading time',
    description: 'Fiction, papers, and twenty minutes with the kid.',
    inputMethod: 'clock',
    categories: ['Fiction', 'Papers', 'With kid'],
    color: 'slate',
    icon: '📖',
    // 30 minutes a day. `mean` is the per-day benchmark form (a reach on the
    // daily-total series), which is what makes an under-target day read
    // `partial` on the home band.
    goal: {
      type: 'reach',
      basis: 'value',
      aggregation: 'mean',
      direction: 'increase',
      targetValue: 30 * 60, // time targets are raw seconds, scale 0
      cadence: { frequency: 'daily' },
    },
    engagement: 'everyone',
    visibility: 'public',
  })

  // This week, straight off Solo-Time.dc.html (Sun 13 → Sat 19 = off 6 → 0).
  // The board's last clip (today 13:50, 0:42) is the RUNNING clock, so it is a
  // timer singleton below rather than a finished session.
  const READING_WEEK = [
    [6, 7.3, 0.5, 'Fiction'],
    [6, 21.0, 0.6, 'Fiction'],
    [5, 12.1, 0.33, 'Papers'],
    [4, 7.4, 0.4, 'Fiction'],
    [4, 20.5, 0.2, 'With kid'],
    [3, 12.2, 0.5, 'Papers'],
    [2, 7.2, 0.37, 'Fiction'],
    [1, 12.17, 0.58, 'Papers'],
    [0, 7.33, 0.42, 'Fiction'],
    [0, 12.08, 0.42, 'With kid'],
  ]
  READING_WEEK.forEach(([off, h, dur, cat], i) => session(reading, off, h, dur, cat, i))
  // Depth behind the week so charts and streaks have something to draw.
  {
    const r = rng(11)
    const cats = ['Fiction', 'Papers', 'With kid']
    for (let off = 7; off <= 55; off++) {
      if (r() < 0.18) continue // a few empty days
      const n = r() < 0.3 ? 2 : 1
      for (let k = 0; k < n; k++) {
        session(reading, off, 7 + Math.round(r() * 14), 0.2 + Math.round(r() * 8) / 10, cats[Math.floor(r() * 3)], k)
      }
    }
  }

  // =========================================================== 2. Run (number)
  const run = tracker('number', 232, {
    name: 'Run',
    description: 'Road and trail. Distance only.',
    inputMethod: 'value',
    unit: 'km',
    scale: 1,
    color: 'brick',
    icon: '🏃',
    presets: [
      { id: 'easy', label: '5 k', value: 50, op: 'set' },
      { id: 'long', label: '10 k', value: 100, op: 'set' },
    ],
    // 20 km a week. NOTE the current app's deriveReach ignores goal.scope for
    // aggregation:'sum' (see README known limits) — the intent is the week.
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
    engagement: 'everyone',
    visibility: 'public',
  })
  // Week 38 from Week.dc.html: 8.0 on Wed (off 3), 6.1 on Fri (off 1). The ten
  // together are 61.1 km — the artboard's month total — and they are ALL the
  // runs there are, so the all-time sum the current deriveReach shows is the
  // month figure too (see the README's note on goal.scope).
  const RUNS = [
    [1, 6.1], [3, 8.0], [7, 5.4], [9, 7.2], [11, 4.9],
    [14, 10.2], [16, 5.8], [18, 6.6], [21, 3.9], [23, 3.0],
  ]
  RUNS.forEach(([off, km]) => numberEntry(run, off, km, { hour: 7.52 }))

  // ========================================================= 3. Water (number)
  const water = tracker('number', 228, {
    name: 'Water',
    inputMethod: 'counter',
    unit: 'glasses',
    scale: 0,
    color: 'mustard',
    icon: '💧',
    goal: {
      type: 'reach',
      basis: 'value',
      aggregation: 'latest', // a per-day benchmark → draws a notch on the row
      direction: 'increase',
      targetValue: 8,
      cadence: { frequency: 'daily' },
    },
    engagement: 'everyone',
    visibility: 'public',
  })
  // Week.dc.html water = [7,8,8,7,8,3] for Mon…Sat, i.e. off 5 → 0.
  const WATER_WEEK = { 5: 7, 4: 8, 3: 8, 2: 7, 1: 8, 0: 3 }
  for (const [off, n] of Object.entries(WATER_WEEK)) numberEntry(water, Number(off), n, { hour: 7.08 })
  {
    const r = rng(23)
    for (let off = 6; off <= 55; off++) {
      if (r() < 0.08) continue
      numberEntry(water, off, 5 + Math.floor(r() * 4), { hour: 7.08 })
    }
  }

  // ===================================================== 4. Garden log (list)
  const garden = tracker('list', 300, {
    name: 'Garden log',
    description: 'What went in, what came out, what the slugs got.',
    inputMethod: 'note',
    color: 'moss',
    icon: '🌱',
    engagement: 'everyone',
    visibility: 'public',
  })
  // Week.dc.html flags: Wed "Mulched", Fri "Staked" (+ one on Mon = 3 notes/wk).
  note(garden, 5, 17.5, 'Sowed winter lettuce under the cloche', 0)
  note(garden, 3, 16.75, 'Mulched the beds', 0)
  note(garden, 1, 18.67, 'Staked tomatoes', 0)
  const OLD_NOTES = [
    [8, 'Second sowing of radish'],
    [12, 'Netted the brassicas — pigeons again'],
    [17, 'First courgette. Enormous.'],
    [23, 'Pruned the espalier'],
    [31, 'Compost turned'],
    [40, 'Potted on the chillies'],
    [52, 'Beans in, 40 cm apart'],
  ]
  OLD_NOTES.forEach(([off, text], i) => note(garden, off, 17, text, i))

  // ================================================= 5. Strength log (dataset)
  const strength = tracker('dataset', 210, {
    name: 'Strength log',
    description: 'Exercise, sets, reps, weight. Volume is computed.',
    inputMethod: 'form',
    color: 'plum',
    icon: '🏋️',
    fields: [
      { key: 'exercise', label: 'Exercise', type: 'text', required: true },
      { key: 'sets', label: 'Sets', type: 'number', scale: 0 },
      { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
      { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 },
    ],
    rollups: [{ key: 'volume', label: 'Volume', expr: 'sets * reps * weight', unit: 'kg', scale: 0 }],
    engagement: 'everyone',
    visibility: 'public',
  })
  // Solo-Dataset.dc.html: sessions on Mon (off 5), Wed (off 3), Fri (off 1).
  const LIFTS = [
    [5, [['Squat', 3, 5, 80], ['Press', 3, 5, 45], ['Row', 3, 8, 60]]],
    [3, [['Bench', 3, 5, 70], ['Row', 3, 8, 60]]],
    [1, [['Deadlift', 1, 5, 120], ['Squat', 3, 5, 82.5], ['Chin-up', 3, 6, null]]],
    [8, [['Squat', 3, 5, 77.5], ['Bench', 3, 5, 67.5], ['Row', 3, 8, 57.5]]],
    [10, [['Deadlift', 1, 5, 115], ['Press', 3, 5, 42.5]]],
    [12, [['Squat', 3, 5, 75], ['Bench', 3, 5, 65], ['Chin-up', 3, 6, null]]],
    [15, [['Deadlift', 1, 5, 110], ['Press', 3, 5, 40], ['Row', 3, 8, 55]]],
    [17, [['Squat', 3, 5, 72.5], ['Bench', 3, 5, 62.5]]],
    [19, [['Deadlift', 1, 5, 105], ['Squat', 3, 5, 70], ['Row', 3, 8, 52.5]]],
  ]
  for (const [off, rows] of LIFTS) {
    rows.forEach(([ex, sets, reps, weight], i) => {
      const fields = [
        { key: 'exercise', text: ex },
        { key: 'sets', value: sets },
        { key: 'reps', value: reps },
      ]
      if (weight != null) fields.push({ key: 'weight', value: Math.round(weight * 10) })
      row(strength, off, 20.25 + i * 0.05, fields, i)
    })
  }

  // ========================================================= 6. Mood (number)
  const mood = tracker('number', 220, {
    name: 'Mood',
    inputMethod: 'rating',
    scale: 0,
    rating: { min: 1, max: 5, labels: ['awful', 'low', 'okay', 'good', 'great'] },
    // Mood is the one tracker with no colour tape and no goal — an open reading.
    engagement: 'everyone',
    visibility: 'public',
  })
  // Week.dc.html mood = [3,4,2,3,4] Mon…Fri (off 5 → 1); nothing logged today
  // yet ("Not yet today: Run · Strength · Garden · Mood" — Log.dc.html).
  const MOOD_WEEK = { 5: 3, 4: 4, 3: 2, 2: 3, 1: 4 }
  for (const [off, n] of Object.entries(MOOD_WEEK)) numberEntry(mood, Number(off), n, { hour: 21.5 })
  {
    const r = rng(37)
    for (let off = 6; off <= 55; off++) {
      if (r() < 0.14) continue
      numberEntry(mood, off, 2 + Math.floor(r() * 4), { hour: 21.5 })
    }
  }

  // ==================================================== 7. Kitchen (project)
  // Solo-Project.dc.html, with the board's Jun 14 → Oct 30 span re-expressed as
  // day offsets around today (the board's "now" is Sep 19).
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
    engagement: 'everyone',
    visibility: 'public',
  })

  // ====================================================== 8. Cribbage (game)
  // A versus scorecard so the game solo has something to draw: three matches
  // this week, points summed over the rounds, the result derived.
  const cribbage = tracker('game', 120, {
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
    engagement: 'everyone',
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
    const end = new Date(start.getTime() + 55 * 60 * 1000)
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

  // ------------------------------------------------------------------ folders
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
  folder('Body', '🫀', [reading.uri, run.uri, water.uri, mood.uri], 200)
  folder('Home', '🏠', [garden.uri, strength.uri, kitchen.uri], 199)

  // --------------------------------------------------------------- singletons
  const prefsCreated = at(now, 240, 9)
  const preferencesValue = {
    $type: C.preferences,
    hand: 'right',
    theme: themePref,
    scheme: 'sky',
    uiStyle: 'default',
    navOrder: ['insights', 'challenges', 'feed', 'profile', 'trackers'],
    defaultEngagement: 'everyone',
    haptics: false, // no vibration API noise in headless Chromium
    autoShareEnabled: false, // never open the Bluesky composer from a preview
    onboardedAt: iso(prefsCreated),
    createdAt: iso(prefsCreated),
  }
  const prefsRow = push(C.preferences, 'self', preferencesValue)

  // claimedLevel is deliberately high so LevelWatcher never fires a level-up
  // sheet over a screenshot. The displayed level is derived, not this number.
  const progressRow = push(C.progress, 'self', {
    $type: C.progress,
    claimedLevel: 99,
    createdAt: iso(prefsCreated),
  })

  const profileRow = push(C.profile, 'self', {
    $type: C.profile,
    displayName: PREVIEW_DISPLAY_NAME,
    description: 'Headless preview harness fixture. Nothing here is real.',
    createdAt: iso(prefsCreated),
  })

  // ------------------------------------------------- the running clock (42 m)
  const startedAt = new Date(nowMs - 42 * 60 * 1000)
  push(C.timer, 'self', {
    $type: C.timer,
    tracker: reading.uri,
    startedAt: iso(startedAt),
    category: 'Papers',
    createdAt: iso(startedAt),
  })
  const runningTimer = {
    trackerUri: reading.uri,
    startedAt: iso(startedAt),
    category: 'Papers',
    note: null,
  }

  // ------------------------------------------------------------ two leagues
  // Challenges live in the user's own repo (loadChallenges reads the own
  // collection), so a fixture can only seed leagues this account created. One
  // running league the account has also joined with Run, one that has ended.
  const challenges = []
  const participations = []
  function league(createdOff, value) {
    const created = at(now, createdOff, 10)
    const rkey = tidAt(created.getTime())
    const record = { $type: C.challenge, ...value, createdAt: iso(created), updatedAt: iso(created) }
    const row = push(C.challenge, rkey, record)
    const c = { uri: row.uri, cid: row.cid, rkey, value: record }
    challenges.push(c)
    return c
  }
  const dayKeyOff = (off) => at(now, off, 12).toISOString().slice(0, 10)
  const autumnKm = league(10, {
    name: 'Autumn kilometres',
    description: 'A hundred kilometres between us before the clocks change.',
    substrate: 'number',
    goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 1000 },
    template: { inputMethod: 'value', unit: 'km', scale: 1 },
    startDate: dayKeyOff(10),
    endDate: dayKeyOff(-20),
    visibility: 'public',
  })
  {
    const created = at(now, 9, 18)
    const rkey = tidAt(created.getTime())
    const record = {
      $type: C.challengeParticipant,
      challenge: autumnKm.uri,
      tracker: run.uri,
      trackerKind: 'number',
      joinedVia: 'bind',
      displayName: PREVIEW_DISPLAY_NAME,
      createdAt: iso(created),
    }
    const row = push(C.challengeParticipant, rkey, record)
    participations.push({ uri: row.uri, cid: row.cid, rkey, value: record })
  }
  league(44, {
    name: 'September pages',
    description: 'Ten hours of reading in the month. Ended.',
    substrate: 'time',
    goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 36000 },
    template: { inputMethod: 'clock', categories: ['Fiction', 'Papers'] },
    startDate: dayKeyOff(44),
    endDate: dayKeyOff(14),
    visibility: 'public',
  })

  // ------------------------------------------------------------------- tidy up
  // trackerService sorts trackers newest-first and entries by (date, createdAt).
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

  // The localStorage snapshot trackerStore paints from before its first read
  // (key `tracker-cache-v2-<did>`; see trackerStore §4.2 — exactly these keys).
  const snapshot = {
    trackers,
    entriesByTracker,
    folders,
    challenges,
    participations,
    follows: [],
    likes: [],
    blocks: [],
    dashboards: [],
    widgets: [],
    preferences: { uri: prefsRow.uri, cid: prefsRow.cid, rkey: 'self', value: prefsRow.value },
    progress: { uri: progressRow.uri, cid: progressRow.cid, rkey: 'self', value: progressRow.value },
    referral: null,
    profile: { uri: profileRow.uri, cid: profileRow.cid, rkey: 'self', value: profileRow.value },
    runningTimer,
  }

  return {
    did,
    handle: PREVIEW_HANDLE,
    displayName: PREVIEW_DISPLAY_NAME,
    now: iso(now),
    records,
    snapshot,
    // Handy for assertions / waiting on the real UI.
    trackerNames: trackers.map((t) => t.value.name),
  }
}

export default buildFixture

// --------------------------------------------------------- atproto Spaces

// A second, OPT-IN fixture: the permissioned side of the app (docs/SPACES.md),
// served only when `shoot.mjs --spaces` is passed. Kept apart from
// buildFixture so the default harness output stays byte-identical — spaces are
// off on nearly every PDS today, and the common case is the one the plain run
// has to show.
//
// Two spaces, both anchored on the preview account:
//   personal  at://<did>/space/to.atpota.tracker.personal/self   (one track in it)
//   group     at://<did>/space/to.atpota.tracker.group/<tid>     (three members,
//             named by a `folder` DESCRIPTOR record, as spaceService writes it)
//
// A record inside a space lives in the writer's own repo for that space, so
// the shape is space → repo did → collection → rows, exactly what
// `com.atproto.space.listRecords({space, repo, collection})` answers.
export const SPACE_NS = {
  personal: `${NS}.personal`,
  group: `${NS}.group`,
}

// Two other members of the group. Not real DIDs — nothing resolves them, and
// the harness answers getProfiles for them itself.
export const SPACE_MEMBERS = [
  { did: 'did:plc:preview7member7rowan', handle: 'rowan.tracker.test', displayName: 'Rowan' },
  { did: 'did:plc:preview7member7imani', handle: 'imani.tracker.test', displayName: 'Imani' },
]

export function buildSpaceFixture(did = PREVIEW_DID, now = new Date()) {
  const iso = (d) => new Date(d).toISOString()
  const groupSkey = tidAt(at(now, 30, 9).getTime())
  const personalUri = `at://${did}/space/${SPACE_NS.personal}/self`
  const groupUri = `at://${did}/space/${SPACE_NS.group}/${groupSkey}`

  // space → repo → collection → [{ rkey, cid, value }]
  const repos = {}
  const put = (space, repo, collection, rkey, value) => {
    const bySpace = (repos[space] ||= {})
    const byRepo = (bySpace[repo] ||= {})
    const rows = (byRepo[collection] ||= [])
    rows.push({ rkey, cid: fakeCid(`${space}/${repo}/${collection}/${rkey}`), collection, value })
    return `${space}/${repo}/${collection}/${rkey}`
  }

  // ---- the private space: one number track, logged for the last few days
  const weightRkey = tidAt(at(now, 26, 8).getTime())
  const weightUri = put(personalUri, did, C.number, weightRkey, {
    $type: C.number,
    name: 'Weight',
    description: 'Off the public network.',
    inputMethod: 'value',
    unit: 'kg',
    scale: 1,
    color: 'plum',
    visibility: 'unlisted',
    createdAt: iso(at(now, 26, 8)),
    updatedAt: iso(at(now, 1, 8)),
  })
  const WEIGHTS = [
    [4, 781],
    [3, 779],
    [2, 780],
    [1, 776],
  ]
  for (const [off, value] of WEIGHTS) {
    const when = at(now, off, 7.5)
    const date = dateKey(dayOf(now, off))
    put(personalUri, did, C.entry, deterministicEntryRkey(weightUri, date), {
      $type: C.entry,
      tracker: weightUri,
      trackerKind: 'number',
      date,
      value,
      createdAt: iso(when),
      updatedAt: iso(when),
    })
  }

  // ---- the group space: its descriptor (the folder that names it) and a
  //      shared track the crew logs into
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
    { repo: SPACE_MEMBERS[0].did, name: SPACE_MEMBERS[0].displayName, off: 0.1, days: [[8, 140], [5, 132], [3, 118], [1, 96]] },
    { repo: SPACE_MEMBERS[1].did, name: SPACE_MEMBERS[1].displayName, off: 0.2, days: [[7, 64], [4, 52], [2, 47]] },
  ]
  for (const m of CREW) {
    const trackUri = crewTrack(m.repo, m.off)
    put(groupUri, m.repo, C.challengeParticipant, tidAt(at(now, 28, 10 + m.off).getTime()), {
      $type: C.challengeParticipant,
      challenge: leagueUri,
      tracker: trackUri,
      trackerKind: 'number',
      joinedVia: 'clone',
      ...(m.name ? { displayName: m.name } : {}),
      createdAt: iso(at(now, 28, 10)),
    })
    for (const [off, value] of m.days) {
      const when = at(now, off, 7.5)
      const date = dateKey(dayOf(now, off))
      put(groupUri, m.repo, C.entry, deterministicEntryRkey(trackUri, date), {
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

  return {
    did,
    personalUri,
    groupUri,
    // What com.atproto.space.listSpaces answers.
    spaces: [
      { uri: personalUri, type: SPACE_NS.personal, skey: 'self' },
      { uri: groupUri, type: SPACE_NS.group, skey: groupSkey },
    ],
    // What com.atproto.simplespace.listMembers answers, per space.
    members: {
      [personalUri]: [{ did, read: true, write: true }],
      [groupUri]: [
        { did, read: true, write: true },
        ...SPACE_MEMBERS.map((m) => ({ did: m.did, read: true, write: true })),
      ],
    },
    repos,
  }
}
