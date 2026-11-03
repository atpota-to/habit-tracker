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
//
// Plain Node with one app import: the workouts variant takes its columns and
// metrics from src/utils/workout.js itself (pure, no browser API), so its
// records are exactly what New tracker writes for a sport. Everything else
// the app defines (the device keys, the units table) is a copy, checked by
// check-preview-social.mjs.

import { createHash } from 'node:crypto'
import { defaultMetrics, workoutColumns } from '../../src/utils/workout.js'

export const NS = 'to.atpota.tracker'
export const C = {
  number: `${NS}.number`,
  time: `${NS}.time`,
  list: `${NS}.list`,
  dataset: `${NS}.dataset`,
  game: `${NS}.game`,
  project: `${NS}.project`,
  entry: `${NS}.entry`,
  // A form row's private part (P8.3, D-26): only ever in the personal space
  // (buildSpaceFixture), never in the public repo `records` holds.
  entryPart: `${NS}.entryPart`,
  folder: `${NS}.folder`,
  // An area's private part (P8.4, D-27): its folder's rkey, only ever in the
  // personal space (buildSpaceFixture, and the owner's snapshot with
  // --variant areas), never in the public repo `records` holds.
  folderPart: `${NS}.folderPart`,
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
//   measured      Run and Weight measured (distance in metres at scale 3, mass
//                 in grams at scale 1), Strength's weight column and volume
//                 rollup mass, Autumn kilometres' template distance; every
//                 figure converted to base, names and labels as written: P8.1
//   metrics       metrics on Run ("This month", "Longest day" at least 10 km),
//                 Strength ("This week’s volume", "Heaviest") and Reading
//                 ("Fiction this week"), plus "Ride", a dataset (a distance
//                 column in metres, a moving time in minutes, five weeks of
//                 rows) with four: the week's distance, Longest ride, Speed
//                 and Pace. Composes with measured (metric targets convert
//                 with their tracker) and legacy-extra (the running clock):
//                 P8.2
//   private-fields  IMPLIES metrics. Ride gains a private Heart rate column
//                 (bpm; its values never in a public entry: each row's
//                 private part, a to.atpota.tracker.entryPart with the
//                 entry's rkey, sits in the personal space, buildSpaceFixture)
//                 and an off-your-profile Calories column (kcal, in the
//                 entries), "Average heart rate" (the week's mean of Heart
//                 rate) and "Calories this week"; nothing logged on it today,
//                 and it joins the evening check-in last (evening:6 leaves
//                 its workout card to do, evening:done answers it at 21:14).
//                 Strength gains an off-your-profile RPE column with a value
//                 on every row. "Easy rides", a public challenge of Alex's
//                 that Ride joined, reads Heart rate (its average at most
//                 140), so Ride has stopped counting there. The snapshot
//                 holds the parts and Ride's rows joined with them (the
//                 store's shape), unless built with `spaces: false` (--spaces
//                 off: another device, or ENABLE_SPACES off): then none.
//                 Needs --spaces or --spaces off in shoot.mjs: P8.3
//   areas         Body, an area (P8.4, D-27), also holds Resting pulse, the
//                 personal space's tracker, after Weight. The public folder
//                 can't name it (the leak rule), so Body's whole order is its
//                 private part, a to.atpota.tracker.folderPart with Body's
//                 rkey in the personal space (areaParts). No public record
//                 changes. With `spacesMode: 'on'` (shoot.mjs --spaces)
//                 buildSpaceFixture serves the part and the snapshot holds
//                 it; with 'off' (--spaces off) only the snapshot holds it
//                 (read on an earlier session) and no space is served; with
//                 neither the variant changes nothing. A no-op where there
//                 is no Body (first-run, no-trackers): P8.4
//   workouts      three workouts (D-28), each a public dataset with
//                 entryMode 'workout' and a sport, its columns and metrics
//                 the sport's defaults from src/utils/workout.js (in base
//                 units, no pin, no prompt, in no folder, board or
//                 challenge): Running (run, brick; twelve runs over the
//                 last month, two on Thursday, none today, 27.5 km over four
//                 this week), Cycling (ride, mustard, with cadence; eight
//                 rides) and Pool swims (swim, slate; six swims). Running
//                 joins the evening check-in last (after Ride with
//                 private-fields); evening:6 leaves its card to do,
//                 evening:done answers it with today's run at 21:14: P8.5
export const FIXTURE_VARIANTS = ['artboard', 'evening:<0-6>', 'evening:done', 'no-checkins', 'random-due', 'count', 'first-run', 'legacy-extra', 'depth', 'double-stop', 'journal', 'dashboards', 'connected', 'no-trackers', 'all-archived', 'reminders-off', 'measured', 'metrics', 'private-fields', 'areas', 'workouts']

// A variant that brings another with it: private-fields's columns are Ride's,
// and Ride is the metrics variant's.
const VARIANT_IMPLIES = { 'private-fields': ['metrics'] }

// The variants no-trackers and all-archived can't go with: ones that add or
// answer trackers (no-trackers would strip them again), and each other.
// evening:<k> and evening:done clash with both (tonight's answers need live
// trackers). Everything else combines (areas with no-trackers too: with no
// Body it has nothing to change).
const VARIANT_CLASHES = {
  'no-trackers': ['first-run', 'all-archived', 'count', 'legacy-extra', 'depth', 'double-stop', 'journal', 'dashboards', 'metrics', 'private-fields', 'workouts', 'evening'],
  'all-archived': ['first-run', 'no-trackers', 'metrics', 'private-fields', 'workouts', 'evening'],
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
    else if (!['artboard', 'no-checkins', 'random-due', 'count', 'first-run', 'legacy-extra', 'depth', 'double-stop', 'journal', 'dashboards', 'connected', 'no-trackers', 'all-archived', 'reminders-off', 'measured', 'metrics', 'private-fields', 'areas', 'workouts'].includes(f)) {
      throw new Error(`Unknown fixture variant "${f}". Have: ${FIXTURE_VARIANTS.join(', ')}`)
    }
  }
  for (const [v, clashes] of Object.entries(VARIANT_CLASHES)) {
    if (!flags.has(v)) continue
    const bad = [...flags].filter((f) => clashes.includes(f.startsWith('evening:') ? 'evening' : f))
    if (bad.length) throw new Error(`Fixture variant "${v}" doesn't go with ${bad.join(', ')}`)
  }
  // What a variant brings with it (after the clashes, which name what was asked).
  for (const [v, implied] of Object.entries(VARIANT_IMPLIES)) if (flags.has(v)) for (const i of implied) flags.add(i)
  return { flags, evening }
}

/**
 * The variant flags a `variant` string turns on, what each brings with it
 * included ('private-fields' brings 'metrics'): a Set. Throws on an unknown
 * variant or a clash, as buildFixture does. shoot.mjs names its shots and
 * checks its flags with it.
 */
export function variantFlags(variant) {
  return new Set(parseVariant(variant).flags)
}

// -------------------------------------------------------------------- measured
// The `measured` variant (P8.1, D-24): the fixture's km and kg figures as a
// measured tracker stores them, in its dimension's BASE unit at that
// dimension's fixed scale. Run's 6.1 km (stored 61 at scale 1) becomes 6100 m
// (stored 6100000 at scale 3), Weight's 71.4 kg (714) 71400 g (714000), so on
// metric the screens read as the default does and on imperial they read
// miles and pounds. Only the figures move: names, descriptions, notes and
// pick labels ("5 km") stay as written.
//
// A copy, not an import (this file stays plain Node with no app imports):
// src/utils/units.js is the source of truth, DIMENSIONS for each dimension's
// base unit and scale and UNITS for a unit's size in that base
// (UNITS.km.toBase(1) = 1000). check-preview-social.mjs asserts they agree.
export const MEASURED = {
  // A free-text unit the variant measures: its dimension, and its size in the base unit.
  units: {
    km: { dimension: 'distance', factor: 1000 },
    kg: { dimension: 'mass', factor: 1000 },
  },
  // What each dimension stores: its base unit and fixed scale.
  dimensions: {
    distance: { base: 'm', scale: 3 },
    mass: { base: 'g', scale: 1 },
  },
}

const GOAL_FIGURES = ['targetValue', 'min', 'max', 'startValue']
const isFigure = (n) => typeof n === 'number' && Number.isFinite(n)
const times = (n, f) => Math.round(n * f)

/** × this turns a stored figure in `unit` at `scale` into the measured one; null for a unit the variant leaves alone. */
function measuredFactor(unit, scale) {
  const u = MEASURED.units[unit]
  if (!u) return null
  const s = Number.isFinite(Number(scale)) ? Number(scale) : 0
  return u.factor * 10 ** (MEASURED.dimensions[u.dimension].scale - s)
}

// `obj` rewritten in place: `dimension` just before `unit`, the base unit,
// then the base scale (none when `scale` is null: a rollup's), every other
// key where it was. The shape the app's units.js#measureFields writes.
function measureInPlace(obj, dimension, unit, scale) {
  const out = []
  for (const [k, v] of Object.entries(obj)) {
    if (k === 'scale' || k === 'dimension' || k === 'unitOverride') continue
    if (k !== 'unit') out.push([k, v])
    else {
      out.push(['dimension', dimension], ['unit', unit])
      if (scale != null) out.push(['scale', scale])
    }
  }
  for (const k of Object.keys(obj)) delete obj[k]
  for (const [k, v] of out) obj[k] = v
}

// A goal's figures × `factor` (a fresh object; a count goal and one with no
// figure come back as they were).
function measuredGoal(goal, factor) {
  if (!goal || typeof goal !== 'object' || !factor || goal.basis === 'count') return goal
  if (!GOAL_FIGURES.some((k) => isFigure(goal[k]))) return goal
  const out = { ...goal }
  for (const k of GOAL_FIGURES) if (isFigure(out[k])) out[k] = times(out[k], factor)
  return out
}

// One number tracker's record value, in place: an unconnected amount in km
// or kg becomes measured, with its picks, goal and guardrails in base. The
// factor its entries take, or null when it doesn't measure. Nested objects
// are replaced, never changed, since a copy (Track this too) can share them.
function measureNumber(value) {
  if (!value || value.dimension || value.connection) return null
  if (value.inputMethod && value.inputMethod !== 'value') return null
  const factor = measuredFactor(value.unit, value.scale)
  if (!factor) return null
  const { dimension } = MEASURED.units[value.unit]
  const { base, scale } = MEASURED.dimensions[dimension]
  measureInPlace(value, dimension, base, scale)
  if (Array.isArray(value.presets)) value.presets = value.presets.map((p) => (p && isFigure(p.value) ? { ...p, value: times(p.value, factor) } : p))
  if (value.goal) value.goal = measuredGoal(value.goal, factor)
  // A metric on the amount (P8.2) keeps its target at the tracker's scale,
  // so it moves with the goal; a count of days never does.
  if (Array.isArray(value.metrics)) value.metrics = value.metrics.map((m) => (m?.goal && m.basis === 'value' && m.aggregation !== 'count' ? { ...m, goal: measuredGoal(m.goal, factor) } : m))
  if (value.entry && (isFigure(value.entry.min) || isFigure(value.entry.max))) {
    const entry = { ...value.entry }
    for (const k of ['min', 'max']) if (isFigure(entry[k])) entry[k] = times(entry[k], factor)
    value.entry = entry
  }
  return factor
}

// One dataset's record value, in place: each number column in km or kg
// measured, and each rollup in km or kg that reads one of them (its figure
// is then the base unit's, still at scale 0, with no scale of its own). The
// columns' factors by key, for the rows; empty when nothing measures.
function measureDataset(value) {
  const columns = new Map()
  if (!value || !Array.isArray(value.fields)) return columns
  value.fields = value.fields.map((fd) => {
    if (!fd || fd.dimension || (fd.type && fd.type !== 'number')) return fd
    const factor = measuredFactor(fd.unit, fd.scale)
    if (!factor) return fd
    const { dimension } = MEASURED.units[fd.unit]
    const { base, scale } = MEASURED.dimensions[dimension]
    const copy = { ...fd }
    measureInPlace(copy, dimension, base, scale)
    columns.set(fd.key, factor)
    return copy
  })
  const rollups = new Map()
  if (columns.size && Array.isArray(value.rollups)) {
    const reads = (expr) => [...columns.keys()].some((k) => new RegExp(`\\b${k}\\b`).test(String(expr || '')))
    value.rollups = value.rollups.map((r) => {
      const u = r && !r.dimension && MEASURED.units[r.unit]
      if (!u || !reads(r.expr)) return r
      const copy = { ...r }
      measureInPlace(copy, u.dimension, MEASURED.dimensions[u.dimension].base, null)
      rollups.set(r.key, u.factor)
      return copy
    })
  }
  const g = value.goal
  if (g && g.basis === 'field' && columns.has(g.key)) value.goal = measuredGoal(g, columns.get(g.key))
  else if (g && g.basis === 'rollup' && rollups.has(g.key)) value.goal = measuredGoal(g, rollups.get(g.key))
  // Metrics (P8.2) move as the goal does: a target on a converted column at
  // that column's scale (× its factor), one on a converted total in record
  // units at scale 0 (× the unit's size alone), a count never. A ratio's
  // target over a converted column would move by one column's factor over
  // the other's (a pace typed per km, read per metre); the fixture has none
  // (Ride is written in base), so it is left as written.
  if (columns.size && Array.isArray(value.metrics)) {
    value.metrics = value.metrics.map((m) => {
      if (!m?.goal || m.aggregation === 'count') return m
      if (m.basis === 'field' && columns.has(m.field)) return { ...m, goal: measuredGoal(m.goal, columns.get(m.field)) }
      if (m.basis === 'rollup' && rollups.has(m.field)) return { ...m, goal: measuredGoal(m.goal, rollups.get(m.field)) }
      return m
    })
  }
  return columns
}

// One challenge's record value, in place: a number template entered as an
// amount in km or kg measures (a template never carries a pin), and the
// goal's figures move with it.
function measureChallenge(value) {
  const t = value?.template
  if (!t || t.dimension || (value.substrate && value.substrate !== 'number')) return
  if (t.inputMethod && t.inputMethod !== 'value') return
  const factor = measuredFactor(t.unit, t.scale)
  if (!factor) return
  const { dimension } = MEASURED.units[t.unit]
  const { base, scale } = MEASURED.dimensions[dimension]
  const template = { ...t }
  measureInPlace(template, dimension, base, scale)
  value.template = template
  if (value.goal) value.goal = measuredGoal(value.goal, factor)
}

/**
 * The `measured` variant's pass over whole repos, in place: every number
 * tracker entered as an amount in km or kg (and not connected) measured,
 * every dataset's km and kg number columns and the rollups that read them,
 * every number challenge's km or kg template; then each entry of a converted
 * tracker (a number's `value`, a row's converted `fields[]`). `repos` is a
 * list of `{ [collection]: rows }`, rows `{ uri, value }`; `uriOf(collection,
 * row)` names a row that carries no `uri` (the space fixture's). Mutates the
 * record values themselves (the snapshot shares them) and never converts a
 * record twice. Returns how many trackers and challenges it turned.
 */
export function toMeasured(repos, { uriOf = (collection, row) => row.uri } = {}) {
  const numbers = new Map()
  const datasets = new Map()
  let challenges = 0
  for (const repo of repos) {
    for (const row of repo?.[C.number] || []) {
      const factor = measureNumber(row.value)
      if (factor) numbers.set(uriOf(C.number, row), factor)
    }
    for (const row of repo?.[C.dataset] || []) {
      const columns = measureDataset(row.value)
      if (columns.size) datasets.set(uriOf(C.dataset, row), columns)
    }
    for (const row of repo?.[C.challenge] || []) {
      const before = row.value?.template
      measureChallenge(row.value)
      if (row.value?.template !== before) challenges++
    }
  }
  for (const repo of repos) {
    for (const row of repo?.[C.entry] || []) {
      const v = row.value
      const factor = numbers.get(v?.tracker)
      if (factor && isFigure(v.value)) v.value = times(v.value, factor)
      const columns = datasets.get(v?.tracker)
      if (columns && Array.isArray(v.fields)) v.fields = v.fields.map((fv) => (fv && columns.has(fv.key) && isFigure(fv.value) ? { ...fv, value: times(fv.value, columns.get(fv.key)) } : fv))
    }
  }
  return { trackers: numbers.size + datasets.size, challenges }
}

// What `opts.units` (shoot.mjs --units) may put on the preferences record.
const UNIT_SYSTEMS = ['metric', 'imperial']

// Each many-per-day tracker gets its own microsecond lane inside the
// millisecond, so a reading session and a garden note logged at the same
// wall-clock minute can never collide on one rkey.
const LANE = { time: 0, list: 200, dataset: 400, game: 600 }

// ------------------------------------------------------------------------ Ride
// Ride, the metrics variant's form (P8.2), and with private-fields its two
// columns that aren't public (P8.3, D-26). Its URI and rows come from here
// alone, for buildFixture (the public entries, and the owner's snapshot with
// the rows joined) and buildSpaceFixture (each row's private part in the
// personal space), so the two never drift.

/** When Ride was made: 45 days back, 09:00 (its URI's rkey). */
const RIDE_CREATED_OFF = 45

/** Ride's at:// URI for `did` at `now`: what buildFixture's tracker() gives it. */
export function rideUri(did, now) {
  return `at://${did}/${C.dataset}/${tidAt(at(now, RIDE_CREATED_OFF, 9).getTime())}`
}

/** Ride's columns: distance and moving time; with private-fields Heart rate (private) and Calories (off your profile). */
function rideFields(privateFields) {
  return [
    { key: 'distance', label: 'Distance', type: 'number', dimension: 'distance', unit: 'm', scale: 3 },
    { key: 'moving', label: 'Moving time', type: 'duration', unit: 'min', scale: 0 },
    ...(privateFields
      ? [
          { key: 'hr', label: 'Heart rate', type: 'number', unit: 'bpm', scale: 0, visibility: 'private' },
          { key: 'calories', label: 'Calories', type: 'number', unit: 'kcal', scale: 0, visibility: 'unlisted' },
        ]
      : []),
  ]
}

/** Ride's private columns' keys (its part holds these). */
const RIDE_PRIVATE = ['hr']

/**
 * Ride's rows, oldest first: `{ rkey, date, createdAt, fields }`, `fields`
 * every column's #fieldValue in column order (Heart rate's too: the caller
 * splits them). Five Monday-start weeks back from this one, two to four
 * rides a week on different days, one a day: weekday commutes from about
 * 07:40, weekend loops from about 09:30. 12 to 48 km at 18 to 27 km/h, the
 * moving time in whole minutes. Nothing that ends after `now`. The draws are
 * the metrics variant's (rng 91); Heart rate (124 to 154 bpm) and Calories
 * (7 to 11 a minute) come from a stream of their own (rng 97), so without
 * private-fields the rows are what they were. With it nothing is logged on
 * Ride today (the evening check-in asks it), and with evening:done tonight's
 * answer is a row at 21:14.
 */
function rideRows(now, { privateFields = false, evening = null } = {}) {
  const r = rng(91)
  const h = rng(97)
  const today = dateKey(dayOf(now, 0))
  const rows = []
  const weekday0 = (now.getDay() + 6) % 7 // Mon 0 … Sun 6
  for (let w = 0; w < 5; w++) {
    const days = [0, 1, 2, 3, 4, 5, 6]
    for (let i = days.length - 1; i > 0; i--) {
      const j = Math.floor(r() * (i + 1))
      ;[days[i], days[j]] = [days[j], days[i]]
    }
    const n = 2 + Math.floor(r() * 3)
    for (const wd of days.slice(0, n).sort((a, b) => a - b)) {
      const off = w * 7 + (weekday0 - wd)
      const km = Math.round((12 + r() * 36) * 10) / 10
      const kmh = 18 + r() * 9
      const minutes = Math.max(1, Math.round((km / kmh) * 60))
      const start = wd < 5 ? at(now, off, 7, 40 + Math.floor(r() * 20)) : at(now, off, 9, 30 + Math.floor(r() * 30))
      const bpm = Math.round(124 + h() * 30)
      const kcal = Math.round(minutes * (7 + h() * 4))
      const end = plusMin(start, minutes)
      if (off < 0 || end > now) continue
      if (privateFields && dateKey(start) === today) continue
      rows.push({
        rkey: tidAt(start.getTime(), LANE.dataset + 80),
        date: dateKey(start),
        createdAt: new Date(end).toISOString(),
        fields: [
          { key: 'distance', value: Math.round(km * 1e6) },
          { key: 'moving', value: minutes },
          ...(privateFields ? [{ key: 'hr', value: bpm }, { key: 'calories', value: kcal }] : []),
        ],
      })
    }
  }
  // Tonight's answers are written at their artboard times whatever `now`
  // says (D3 is shot at --now 21:14), as the evening variants' others are.
  if (privateFields && evening === 'done') {
    const when = at(now, 0, 21, 14)
    rows.push({
      rkey: tidAt(when.getTime(), LANE.dataset + 81),
      date: today,
      createdAt: when.toISOString(),
      fields: [
        { key: 'distance', value: 18400000 },
        { key: 'moving', value: 47 },
        { key: 'hr', value: 136 },
        { key: 'calories', value: 410 },
      ],
    })
  }
  return rows
}

/**
 * The private parts of Ride's rows (private-fields only, else []), as the
 * store keeps them once read from the personal space: `{ uri, cid, rkey,
 * space, value }`, value `{ $type, entry, tracker, fields, createdAt }`
 * naming the PUBLIC entry (never the other way round), with the entry's
 * rkey. In the order buildSpaceFixture puts them (the order its
 * listRecords answers). `variant` is a variant string or parsed flags.
 */
export function rideParts(did, now, variant) {
  const { flags, evening } = typeof variant === 'string' || variant == null ? parseVariant(variant) : variant
  if (!flags.has('private-fields')) return []
  const space = `at://${did}/space/${SPACE_NS.personal}/self`
  const tracker = rideUri(did, now)
  const out = []
  for (const row of rideRows(now, { privateFields: true, evening })) {
    const fields = row.fields.filter((fv) => RIDE_PRIVATE.includes(fv.key))
    if (!fields.length) continue
    out.push({
      uri: `${space}/${did}/${C.entryPart}/${row.rkey}`,
      cid: fakeCid(`${space}/${did}/${C.entryPart}/${row.rkey}`),
      rkey: row.rkey,
      space,
      value: { $type: C.entryPart, entry: `at://${did}/${C.entry}/${row.rkey}`, tracker, fields, createdAt: row.createdAt },
    })
  }
  return out
}

// One entry row joined with its part, in the store's shape (a copy of
// src/utils/fieldPrivacy.js#joinPart, which check-preview-social.mjs asserts
// it matches): `value.fields` the entry's and the part's merged in the
// tracker's column order, and `part` the part's row plus `entryFields`, the
// entry's own fields as stored. A row with no part comes back as it is.
function joinedRow(row, part, columns) {
  if (!part) return row
  const own = Array.isArray(row.value?.fields) ? row.value.fields : null
  const held = new Set(part.value.fields.map((fv) => fv.key))
  const merged = [...(own || []).filter((fv) => !held.has(fv?.key)), ...part.value.fields]
  const order = new Map(columns.map((f, i) => [f.key, i]))
  const pos = (fv) => (order.has(fv?.key) ? order.get(fv.key) : order.size)
  const fields = merged.map((fv, i) => [fv, i]).sort((a, b) => pos(a[0]) - pos(b[0]) || a[1] - b[1]).map(([fv]) => fv)
  return { ...row, value: { ...row.value, fields }, part: { ...part, entryFields: own } }
}

// -------------------------------------------------------------------- workouts
// The workouts variant (D-28, P8.5): three public workouts, each a dataset
// with entryMode 'workout' and a sport, written as New tracker writes one:
// the sport's default columns (utils/workout.js#workoutColumns: distance in
// metres at scale 3, moving time in whole seconds, elevation in metres at
// scale 3, heart rate and cadence as whole numbers) and its default metrics
// (#defaultMetrics), no pin, no prompt (so the sport's question asks), in no
// folder, board or challenge. Each row is a form row (fields[], no value,
// no startedAt or endedAt: a manual log), keyed and dated when it was
// logged, as the store's addRow writes one: at the end of the workout.

/**
 * The three, in the order they were made: [name, sport, colour, icon, made
 * (days back, 09:00), entry lane (LANE.dataset + this: apart from Strength's
 * and Ride's), rows]. A row is [days back, start hour, start minute, km,
 * moving seconds, then its other columns in column order: elevation m, heart
 * rate, cadence]. Running: twelve runs over the last month at 4:45 to 6:10
 * /km, two on Thursday (off 3), none today, 27.5 km over four this week, the
 * longest 21.1 km; Cycling: eight rides at 22 to 30 km/h; Pool swims: six of
 * 1000 to 2500 m at 1:45 to 2:10 /100 m.
 */
const WORKOUTS = [
  [
    'Running', 'run', 'brick', '🏃', 38, 100,
    [
      [29, 7, 10, 8.0, 2720, 60, 148],
      [24, 8, 0, 12.4, 4092, 140, 152],
      [22, 7, 15, 5.0, 1550, 20, 158],
      [20, 9, 30, 16.0, 5520, 210, 150],
      [17, 7, 5, 7.3, 2336, 55, 155],
      [15, 18, 45, 5.5, 1595, 25, 166],
      [13, 9, 10, 21.1, 7700, 250, 147],
      [8, 7, 0, 6.0, 1890, 40, 156],
      [5, 7, 10, 10.2, 3130, 110, 157],
      [3, 6, 50, 5.2, 1482, 30, 168],
      [3, 18, 20, 6.0, 2220, 45, 141],
      [1, 9, 0, 6.1, 1907, 35, 151],
    ],
  ],
  [
    'Cycling', 'ride', 'mustard', '🚴', 33, 120,
    [
      [30, 9, 30, 42.0, 6000, 380, 138, 84],
      [26, 7, 40, 22.5, 3375, 120, 135, 86],
      [23, 10, 0, 64.0, 8828, 720, 142, 82],
      [16, 9, 15, 35.4, 4584, 260, 145, 88],
      [12, 7, 45, 20.8, 3313, 90, 132, 80],
      [9, 10, 30, 80.2, 11367, 950, 140, 83],
      [6, 7, 35, 28.0, 3417, 150, 148, 91],
      [2, 9, 0, 55.6, 7413, 610, 143, 87],
    ],
  ],
  [
    'Pool swims', 'swim', 'slate', '🏊', 28, 140,
    [
      [25, 7, 0, 1.5, 1800],
      [18, 7, 0, 2.0, 2300],
      [14, 12, 30, 1.0, 1300],
      [11, 7, 0, 2.5, 2950],
      [7, 7, 15, 1.8, 1980],
      [4, 7, 0, 2.2, 2310],
    ],
  ],
]

/** evening:done's answer for Running: today's run, logged at 21:14 [km, moving seconds, elevation m, heart rate]. */
const RUN_TONIGHT = [5.0, 1575, 25, 149]

// A row's #fieldValue[] in its tracker's column order: distance (metres at
// scale 3), moving time (whole seconds), then the rest, whole numbers but
// elevation (metres at scale 3).
function workoutFields(columns, [km, moving, ...rest]) {
  const raw = { distance: Math.round(km * 1e6), moving, elevation: rest[0] == null ? null : Math.round(rest[0] * 1000), hr: rest[1], cadence: rest[2] }
  return columns.filter((c) => raw[c.key] != null).map((c) => ({ key: c.key, value: raw[c.key] }))
}

// ----------------------------------------------------------------------- areas
// The areas variant (P8.4, D-27): Body's private part. Resting pulse, the
// personal space's tracker (buildSpaceFixture), joins Body after Weight; the
// public folder never names a space tracker (the leak rule), so the area's
// whole order is a to.atpota.tracker.folderPart in the personal space with
// Body's rkey, naming Body (never the reverse). Its URIs come from here
// alone, for buildSpaceFixture (the part served) and buildFixture (the
// owner's snapshot), so the two never drift.

/** When Resting pulse was made: 26 days back, 08:00 (its URI's rkey). */
const PULSE_CREATED_OFF = 26
/** When Resting pulse joined Body: 25 days back, 19:00 (the part's createdAt and updatedAt). */
const BODY_PART_OFF = 25

/** Resting pulse's space URI for `did` at `now`: what buildSpaceFixture's put() gives it. */
export function pulseUri(did, now) {
  return `at://${did}/space/${SPACE_NS.personal}/self/${did}/${C.number}/${tidAt(at(now, PULSE_CREATED_OFF, 8).getTime())}`
}

// Body's part, in the store's shape, from the folders and trackers a
// fixture holds: [] when there is no Body (first-run, no-trackers).
function bodyParts(did, now, folders, trackers) {
  const body = folders.find((f) => f.value?.name === 'Body')
  if (!body) return []
  const space = `at://${did}/space/${SPACE_NS.personal}/self`
  const weight = trackers.find((t) => t.value?.name === 'Weight')
  const members = [...body.value.members]
  const after = weight ? members.indexOf(weight.uri) : -1
  members.splice(after >= 0 ? after + 1 : members.length, 0, pulseUri(did, now))
  const when = new Date(at(now, BODY_PART_OFF, 19)).toISOString()
  const uri = `${space}/${did}/${C.folderPart}/${body.rkey}`
  return [{ uri, cid: fakeCid(uri), rkey: body.rkey, space, value: { $type: C.folderPart, folder: body.uri, members, createdAt: when, updatedAt: when } }]
}

/**
 * The private parts of the account's areas (areas only, else []), as the
 * store keeps them once read from the personal space: `{ uri, cid, rkey,
 * space, value }`, value `{ $type, folder, members, createdAt, updatedAt }`,
 * `folder` the PUBLIC folder's at:// URI and `members` the area's whole
 * order (Body's members, Resting pulse's space URI after Weight's), with the
 * folder's rkey. Body is read from buildFixture(did, now, { variant }), so
 * its rkey and URIs match exactly. `variant` is a variant string or parsed
 * flags.
 */
export function areaParts(did, now, variant) {
  const { flags } = typeof variant === 'string' || variant == null ? parseVariant(variant) : variant
  if (!flags.has('areas')) return []
  const { snapshot } = buildFixture(did, now, { variant: [...flags].join(',') })
  return bodyParts(did, now, snapshot.folders, snapshot.trackers)
}

// -------------------------------------------------------------------- builders

export function buildFixture(did = PREVIEW_DID, now = new Date(), opts = {}) {
  // `theme` ('light' | 'dark' | 'system', default light) rides the preferences
  // record, so `shoot.mjs --theme dark` is not undone by PreferencesSync
  // applying a light record to the page once the store loads. `units`
  // ('metric' | 'imperial', shoot.mjs --units) rides it too, as
  // preferences.units; absent (the default), the record has no `units` key
  // and the app reads in the device's system. `spaces: false` is --spaces
  // off (private-fields' snapshot without its parts). `spacesMode` is the
  // run's --spaces word ('on' or 'off'; absent without the flag): with
  // --variant areas it says whether the snapshot holds Body's part, since
  // `spaces` is true on a run without the flag too.
  const themePref = ['light', 'dark', 'system'].includes(opts.theme) ? opts.theme : 'light'
  const unitsPref = UNIT_SYSTEMS.includes(opts.units) ? opts.units : null
  const variant = parseVariant(opts.variant)
  const has = (f) => variant.flags.has(f)
  const nowMs = now.getTime()
  const iso = (d) => new Date(d).toISOString()
  const uriOf = (collection, rkey) => `at://${did}/${collection}/${rkey}`
  const today = dateKey(dayOf(now, 0))

  // The public repo. Never a part (an entry's or an area's): those live in
  // the personal space.
  const records = {}
  for (const nsid of Object.values(C)) if (nsid !== C.entryPart && nsid !== C.folderPart) records[nsid] = []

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
  // One lift per row: [exercise, sets, reps, kg]; kg null = bodyweight. With
  // private-fields every row carries its RPE (off your profile, in the entry).
  const RPE = { Squat: 8, Bench: 7, Row: 7, Deadlift: 9, Press: 8, 'Chin-up': 8 }
  function lift(t, when, [ex, sets, reps, kg], seq = 0) {
    const fields = [
      { key: 'exercise', text: ex },
      { key: 'sets', value: sets },
      { key: 'reps', value: reps },
    ]
    if (kg != null) fields.push({ key: 'weight', value: Math.round(kg * 10) })
    if (has('private-fields')) fields.push({ key: 'rpe', value: RPE[ex] ?? 7 })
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
    ...(has('metrics')
      ? {
          metrics: [
            { key: 'this-month', label: 'This month', basis: 'value', aggregation: 'sum', period: 'month' },
            // At least 10 km in a day: 100 at Run's scale 1.
            { key: 'longest-day', label: 'Longest day', basis: 'value', aggregation: 'max', period: 'all', goal: { type: 'reach', targetValue: 100, direction: 'increase' } },
          ],
        }
      : {}),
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
      // private-fields (P8.3): how hard it felt, off your profile.
      ...(has('private-fields') ? [{ key: 'rpe', label: 'RPE', type: 'number', scale: 0, visibility: 'unlisted' }] : []),
    ],
    rollups: [{ key: 'volume', label: 'Volume', expr: 'sets * reps * weight', unit: 'kg', scale: 0 }],
    // Three sessions a week ("2 of 3"): a weekly streak on days with rows.
    goal: { type: 'streak', basis: 'count', cadence: { frequency: 'weekly', timesPerPeriod: 3 } },
    ...(has('metrics')
      ? {
          metrics: [
            { key: 'this-weeks-volume', label: 'This week’s volume', basis: 'rollup', field: 'volume', aggregation: 'sum', period: 'week' },
            { key: 'heaviest', label: 'Heaviest', basis: 'field', field: 'weight', aggregation: 'max', period: 'all' },
          ],
        }
      : {}),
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
    ...(has('metrics') ? { metrics: [{ key: 'fiction-this-week', label: 'Fiction this week', basis: 'value', choice: 'Fiction', aggregation: 'sum', period: 'week' }] } : {}),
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

  // ======================================================== metrics only
  // P8.2 (D-26): "Ride", a dataset written in base units (distance in metres
  // at scale 3, moving time in whole minutes), with the four metrics a ride
  // reads: the week's distance (at least 60 km), Longest ride, an all-time
  // Speed (at least 25 km/h: 6.944 m/s at scale 6) and this month's Pace (at
  // most 2:30 /km: 0.15 s/m at scale 6). In no check-in, folder, board or
  // challenge. Run, Strength and Reading carry theirs in their records above.
  // private-fields (P8.3) adds Heart rate (private: the entries never carry
  // it, its values are the parts buildSpaceFixture puts in the personal
  // space) and Calories (off your profile, in the entries), a metric on each,
  // the evening check-in, and Easy rides (below). The rows are rideRows's.
  let ride = null
  if (has('metrics')) {
    const pf = has('private-fields')
    ride = tracker('dataset', RIDE_CREATED_OFF, {
      name: 'Ride',
      description: 'Commutes and weekend loops.',
      prompt: 'Did you ride today?',
      inputMethod: 'form',
      fields: rideFields(pf),
      metrics: [
        { key: 'this-weeks-distance', label: 'This week’s distance', basis: 'field', field: 'distance', aggregation: 'sum', period: 'week', goal: { type: 'reach', targetValue: 60000000, direction: 'increase' } },
        { key: 'longest-ride', label: 'Longest ride', basis: 'field', field: 'distance', aggregation: 'max', period: 'all' },
        { key: 'speed', label: 'Speed', basis: 'ratio', field: 'distance', over: 'moving', aggregation: 'sum', period: 'all', goal: { type: 'reach', targetValue: 6944444, direction: 'increase' } },
        { key: 'pace', label: 'Pace', basis: 'ratio', field: 'moving', over: 'distance', aggregation: 'sum', period: 'month', goal: { type: 'reach', targetValue: 150000, direction: 'decrease' } },
        // private-fields: one metric reading a private column, one an off-your-profile one.
        ...(pf
          ? [
              { key: 'average-heart-rate', label: 'Average heart rate', basis: 'field', field: 'hr', aggregation: 'mean', period: 'week' },
              { key: 'calories-this-week', label: 'Calories this week', basis: 'field', field: 'calories', aggregation: 'sum', period: 'week' },
            ]
          : []),
      ],
      color: 'slate',
      icon: '🚴',
      visibility: 'public',
    })
    // The PUBLIC entry of each row: every value but a private column's.
    for (const row of rideRows(now, { privateFields: pf, evening: variant.evening })) {
      const e = entry(ride.uri, row.rkey, {
        trackerKind: 'dataset',
        date: row.date,
        fields: row.fields.filter((fv) => !RIDE_PRIVATE.includes(fv.key)),
        visibility: ride.value.visibility,
        createdAt: row.createdAt,
      })
      // evening:done answers Ride tonight (21:14), inside the occurrence.
      if (row.date === today && variant.evening === 'done') {
        const occ = occurrences.find((o) => o.value.checkin === 'evening' && o.value.date === today)
        if (occ) {
          occ.value.answered = [...(occ.value.answered || []), ride.uri]
          occ.value.entries = [...(occ.value.entries || []), e.uri]
        }
      }
    }
  }

  // ======================================================= workouts only
  // P8.5 (D-28): Running, Cycling and Pool swims (WORKOUTS above), public
  // and in base units. Running joins the evening check-in last (below);
  // nothing is logged on it today, and evening:done answers it with a run
  // at 21:14, inside the occurrence.
  let running = null
  if (has('workouts')) {
    for (const [name, sport, color, icon, createdOff, lane, rows] of WORKOUTS) {
      const t = tracker('dataset', createdOff, {
        name,
        inputMethod: 'form',
        entryMode: 'workout',
        sport,
        fields: workoutColumns(sport),
        metrics: defaultMetrics(sport),
        color,
        icon,
        visibility: 'public',
      })
      if (sport === 'run') running = t
      const row = (when, figures) =>
        entry(t.uri, tidAt(when.getTime(), LANE.dataset + lane), {
          trackerKind: 'dataset',
          date: dateKey(when),
          fields: workoutFields(t.value.fields, figures),
          visibility: t.value.visibility,
          createdAt: iso(when),
        })
      // Logged as each one ended (its start plus its moving time, rounded to the minute).
      for (const [off, h, m, ...figures] of rows) row(plusMin(at(now, off, h, m), Math.round(figures[1] / 60)), figures)
      // Tonight's answer is written at its artboard time whatever `now` says, as Ride's is.
      if (t === running && variant.evening === 'done') {
        const e = row(at(now, 0, 21, 14), RUN_TONIGHT)
        const occ = occurrences.find((o) => o.value.checkin === 'evening' && o.value.date === today)
        if (occ) {
          occ.value.answered = [...(occ.value.answered || []), t.uri]
          occ.value.entries = [...(occ.value.entries || []), e.uri]
        }
      }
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
    // private-fields: Ride asked last, added this evening before it asks;
    // workouts: Running after it, added then too.
    { id: 'evening', name: 'Evening', trackers: [...EVENING, ...(has('private-fields') && ride ? [ride] : []), ...(running ? [running] : [])].map((t) => t.uri), schedule: { kind: 'times', count: 1 } },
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
    updatedAt: iso((has('private-fields') && ride) || running ? at(now, 0, 18) : has('count') ? at(now, 6, 9) : setupCreated),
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
    ...(unitsPref ? { units: unitsPref } : {}),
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
  // private-fields (P8.3): a challenge Ride joined while Heart rate was
  // public; it reads Heart rate (the average at most 140), which is private
  // now, so Ride has stopped counting there (utils/challenge.js's stopped
  // state). Its template is Ride's columns without their visibility (a
  // challenge's #field never carries it).
  if (has('private-fields') && ride) {
    const easyRides = challenge(16, {
      name: 'Easy rides',
      description: 'Keep the average heart rate under 140 through October.',
      substrate: 'dataset',
      goal: { type: 'reach', basis: 'field', key: 'hr', aggregation: 'mean', direction: 'decrease', targetValue: 140 },
      template: { inputMethod: 'form', fields: ride.value.fields.map(({ visibility: _v, ...f }) => f) },
      startDate: noonOff(17),
      endDate: noonOff(-13),
      visibility: 'public',
    })
    join(easyRides, ride, 15)
  }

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

  // ======================================================= measured only
  // P8.1: Run and Weight, Strength's weight column and volume rollup, and
  // Autumn kilometres' template measured, every figure in base units (see
  // toMeasured). After every builder, so tonight's answers, the variants'
  // extra trackers and their entries are converted too; before the take-away
  // variants, which may empty it all again. The record values are the
  // snapshot's own, so both change.
  if (has('measured')) toMeasured([records])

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

  // private-fields: the store, once it has read the personal space, holds
  // Ride's parts and its rows joined with them, and so does what it saved;
  // `spaces: false` (--spaces off) is a device where spaces don't work: no
  // parts, the rows as the public entries alone.
  let entryParts = []
  if (has('private-fields') && opts.spaces !== false) {
    entryParts = rideParts(did, now, variant)
    const t = trackers.find((x) => x.uri === ride?.uri)
    const byRkey = new Map(entryParts.map((p) => [p.rkey, p]))
    if (t && entriesByTracker[t.uri]) entriesByTracker[t.uri] = entriesByTracker[t.uri].map((e) => joinedRow(e, byRkey.get(e.rkey), t.value.fields))
  }

  // areas: the store, once it has read the personal space, holds Body's
  // part, and so does what it saved; with --spaces off (`spacesMode: 'off'`)
  // it was saved on an earlier session and is held where it can't be read.
  // Without the flag (`spacesMode` absent) the variant changes nothing, and
  // without the variant (or with no Body: first-run, no-trackers) the
  // snapshot has no `folderParts` key at all.
  const folderParts = has('areas') && ['on', 'off'].includes(opts.spacesMode) ? bodyParts(did, now, folders, trackers) : []

  // The localStorage snapshot trackerStore paints from before its first read
  // (key `tracker-cache-v2-<did>`; exactly the keys of trackerStore.persist()).
  const snapshot = {
    trackers,
    entriesByTracker,
    entryParts,
    ...(folderParts.length ? { folderParts } : {}),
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

// `opts.variant` (shoot.mjs passes the run's --variant): with `measured` in
// it, every member's Crew km and the league's template measure (distance,
// metres at scale 3; toMeasured), so a group board reads in each viewer's
// units. With `metrics` (P8.2) Rowan's Crew km carries "This month"
// (space:Rowan/Crew km, read through RemoteTracker) and Alex's "Longest run"
// (space:"Crew km"; not "This month", which would print the head's "So far"
// again, every run of Alex's being this month); Imani's carries none. With
// `private-fields` (P8.3, which brings metrics) the personal space also
// holds the private parts of Ride's public rows: one
// to.atpota.tracker.entryPart per row, with the entry's rkey, naming the
// entry and Ride (rideParts, the same rows buildFixture writes). Without any
// of them the output is what it always was.
export function buildSpaceFixture(did = PREVIEW_DID, now = new Date(), opts = {}) {
  const iso = (d) => new Date(d).toISOString()
  const variant = parseVariant(opts.variant)
  const flags = [...variant.flags]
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

  // ---- the private space: one number track, logged for the last few days.
  //      Not "Weight": the public account already has a Weight tracker.
  const pulseRkey = tidAt(at(now, PULSE_CREATED_OFF, 8).getTime())
  const pulseUri = put(personalUri, did, C.number, pulseRkey, {
    $type: C.number,
    name: 'Resting pulse',
    description: 'Off the public network.',
    inputMethod: 'value',
    unit: 'bpm',
    scale: 0,
    color: 'plum',
    visibility: 'unlisted',
    createdAt: iso(at(now, PULSE_CREATED_OFF, 8)),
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

  // ---- private-fields: Ride's heart rates, each row's private part. Only
  //      here, in Alex's own repo in the personal space: never in a group
  //      space, never in the public repo.
  for (const part of rideParts(did, now, variant)) put(personalUri, did, C.entryPart, part.rkey, part.value)

  // ---- areas: Body's private part, Resting pulse in its order after
  //      Weight. Only here, in Alex's own repo in the personal space: the
  //      public folder never names it, nor Resting pulse.
  for (const part of areaParts(did, now, variant)) put(personalUri, did, C.folderPart, part.rkey, part.value)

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
  const crewMetrics = new Map(
    flags.includes('metrics')
      ? [
          [did, [{ key: 'longest-run', label: 'Longest run', basis: 'value', aggregation: 'max', period: 'all' }]],
          [SPACE_MEMBERS[0].did, [{ key: 'this-month', label: 'This month', basis: 'value', aggregation: 'sum', period: 'month' }]],
        ]
      : [],
  )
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
      ...(crewMetrics.has(repo) ? { metrics: crewMetrics.get(repo) } : {}),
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

  // ---- measured: the Crew km tracks, their entries and the league's
  //      template in metres (a row here carries no uri: it is named by
  //      where it sits, space/repo/collection/rkey, as `put` returned it)
  if (flags.includes('measured')) {
    const uris = new Map()
    const all = []
    for (const [space, byRepo] of Object.entries(repos)) {
      for (const [repo, byCollection] of Object.entries(byRepo)) {
        all.push(byCollection)
        for (const [collection, rows] of Object.entries(byCollection)) for (const row of rows) uris.set(row, `${space}/${repo}/${collection}/${row.rkey}`)
      }
    }
    toMeasured(all, { uriOf: (collection, row) => uris.get(row) })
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
