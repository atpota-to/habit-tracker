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
// and the check-in records from lexicons/app.ethogram.checkin{s,}.json:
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
// Plain Node with three app imports, all pure (no browser API): the workouts
// variant takes its columns and metrics from src/utils/workout.js itself, so
// its records are exactly what New tracker writes for a sport, and the
// routes variant reads its synthetic tracks and keys its imports through
// src/utils/routeParse.js and route.js themselves (parseGpx, summarise,
// sourceIdOf; importRkey, importTimes, storedRoute), so each routed row is
// exactly what Import from a file writes for that track. Everything else the
// app defines (the device keys, the units table, fieldPrivacy.js's join) is
// a copy, checked by check-preview-social.mjs.

import { createHash } from 'node:crypto'
import { defaultMetrics, workoutColumns } from '../../src/utils/workout.js'
import { importRkey, importTimes, pathDistance, storedRoute } from '../../src/utils/route.js'
import { parseGpx, sourceIdOf, summarise } from '../../src/utils/routeParse.js'
import { LINK_FIELD, LINK_SOURCES } from '../../src/utils/linkSources.js'
import { sampleLinks } from './links.mjs'

export const NS = 'app.ethogram'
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
// The publications variant's one of Jonas's, which Alex writes in too (D-79).
export const SHARED_PUBLICATION = `at://${FRIENDS[1].did}/site.standard.publication/3mallotment22`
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
//                 private part, an app.ethogram.entryPart with the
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
//                 private part, an app.ethogram.folderPart with Body's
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
//   routes        IMPLIES workouts (D-28, P8.6). Running's routes are Public
//                 (`routes: { visibility: 'public' }`) and Cycling's in A
//                 private space (`'private'`); Pool swims keeps none. Their
//                 newest rows before today (Running's five, Cycling's three:
//                 RUN_ROUTES, RIDE_ROUTES) become imports, each from a
//                 synthetic GPX track (routeLoop: a closed loop from one
//                 made-up door in the North Atlantic, no address), keyed
//                 and dated as Import from a file writes them (route.js:
//                 importRkey's TID, auto: true, startedAt and endedAt,
//                 createdAt the start; imported within the hour, so no
//                 backfill), the same columns and figures, so the week's
//                 27.5 km over 4 runs and 83.6 km hold. A Running import's
//                 entry carries its route trimmed (storedRoute 'public':
//                 the first and last 500 m cut off); a Cycling import's
//                 entry carries none: its route is its private part, a
//                 app.ethogram.entryPart holding only the route
//                 (`fields: []`) in the personal space (buildSpaceFixture,
//                 after Ride's), in the snapshot only with `spacesMode:
//                 'on'` (--spaces); --spaces off or without the flag, no
//                 route anywhere. Every other row (evening:done's 21:14 run
//                 too) is the workouts variant's own: P8.6
//   pace          two goals with a date to reach them by (D-30, P9.2).
//                 Books (number · value, books, mustard, public): 24 in
//                 all by 70 days from now, started 120 days ago, with
//                 checkpoints 8 (60 days ago), 12 "Halfway" (20 days ago)
//                 and 18 (30 days ahead); 15 books, one every eight days,
//                 so it is on pace with the first two reached and the
//                 third next. Sketchbook (list · note, plum, off your
//                 profile): 40 notes by 40 days from now, started 30 days
//                 ago, checkpoints 10 (15 days ago, missed) and 20 "Half
//                 the book" (10 days ahead); 8 notes, so it is behind.
//                 Both are asked last in the evening check-in. Films
//                 (number · value, films, slate, public): 12 counting from
//                 its start 100 days ago, by 10 days ago, a checkpoint 6
//                 (55 days ago); 9 since the start (4 before it don't
//                 count), so its date has gone by and its Pace section
//                 offers Start again. Autumn kilometres counts up to 100
//                 km (1000 at scale 1), so the challenge's page and Home's
//                 card say its pace: P9.2
//   streaks       challenges won on days (D-67). "Move three days a week"
//                 (a yes or no, the most 3-day weeks, six weeks from the
//                 Monday four weeks back), counted with Run; "Three weeks
//                 of stretching" (a yes or no, the longest streak, 21 days
//                 that ended two weeks ago), counted with Stretch. With
//                 --social Mira, Jonas, Sam and Ana are in the first and
//                 Jonas and Mira in the second; with --spaces the crew has
//                 "Crew out the door" (the longest run of 2-day weeks),
//                 running, and "Crew September" (the most days, a count),
//                 over: P39.1
//   library       a Bookhive shelf and a Popfeed diary in the repo (D-31),
//                 as those apps write them: two books reading, three to
//                 read, six finished (five this year), one given up on;
//                 nine films over three months, eight with stars (two in words), the
//                 Watched Movies list and items, and a Movie Watchlist of
//                 three. "Books" (kraft) and "Films" (plum) count them by
//                 the library's connection, history brought in; not with
//                 pace, whose Books and Films share the names: P10
//   coffee        what Arabica keeps in the repo (D-82): five weeks of brews,
//                 the newest this morning, two bags open and two finished,
//                 three roasters, three brewers, two grinders and a recipe;
//                 "Coffee" (kraft) counts the brews by the library's
//                 connection, history brought in: P56
//   coffee-new    a Coffee tracker made this morning, nothing in Arabica and
//                 a sign-in that may not write there yet: the sheet asks
//                 once, a fake /oauth/step-up allows it in place, and the
//                 first brew names its beans and brewer: P56
//   bluesky       the account counts its Bluesky follows and blocks here
//                 (preferences.bskyGraph, D-36), and with --social has some:
//                 the follows of Priya and Ben that --social always gives it,
//                 one of someone who isn't here, and blocks of Tomas and of
//                 someone who isn't here (socialFixture.mjs). With first-run
//                 the records are there and the setting isn't: what a new
//                 account finds in its profile step
//   no-follows    the account follows nobody here, and with --social nobody
//                 on Bluesky but someone who isn't here (socialFixture.mjs):
//                 Friends' Following feed with nobody in it (D-56)
//   other-apps    other apps' records in the repo, as those apps write them,
//                 and no tracker counting them (D-45): a month of teal.fm
//                 plays in the collection it writes now (about 25 a day, so
//                 the first pages hold only the last days), a Bookhive
//                 shelf (four finished this year, one reading, one years
//                 ago), a Popfeed diary (episodes and two films), Semble
//                 cards (links and a note) and an article from standard.site
//                 months ago, too old to suggest. With first-run they
//                 survive the clearing: what a new account that already
//                 uses those apps finds on its ideas step
//   followers     New followers, a tracker that counts who follows the
//                 account on Bluesky (D-69) from what the fake index of links
//                 says (links.mjs): connected 40 days ago, with the 30 days
//                 before brought in, and a goal of 100 by the year's end,
//                 counting from the day it was made
//   publications  articles in standard.site's collection, in four publications
//                 (D-79): "Field notes" and "Slow kitchen", Alex's; "The
//                 allotment", which is Jonas's (named with --social: its
//                 record is in his repo), and a web address with no record;
//                 "Long runs", Alex's too, has none yet. "Articles published"
//                 counts the ones in Field notes since 40 days ago
//   sittings      with --social: what Jonas logged outside his check-in, a
//                 yes said twice and a timer used twice (socialFixture.mjs, D-59)
//   colours       seven trackers in colours of their own, a near-white and
//                 a near-black among them, and one with no emoji, which
//                 wears its stand-in (D-37, P14)
//   tiles         the board's tiles as Alex has picked them (D-58): each
//                 picture on a tracker that doesn't start with it. With pace
//                 its Books, Films and Sketchbook have a pick too
//   times         five yes or nos to do so many times a week or a month (D-74):
//                 none of four this month, one of two weeks done, one done for
//                 the month, and one of fifteen times, in two rows
//   only:<names>  the account keeps only the trackers named, joined by "+"
//                 (only:Books, only:Posts+Kitchen reno), with their entries:
//                 everything else that hangs off a tracker goes, as under
//                 no-trackers, and each check-in asks only what is left.
//                 With library or connected it is an account whose trackers
//                 are none of them logged day by day (Home's "Your trackers"
//                 over "Nothing to log each day yet", spec §10.57). A name
//                 the account doesn't have is refused
export const FIXTURE_VARIANTS = ['artboard', 'evening:<0-6>', 'evening:done', 'no-checkins', 'random-due', 'count', 'first-run', 'legacy-extra', 'depth', 'double-stop', 'journal', 'dashboards', 'connected', 'no-trackers', 'all-archived', 'reminders-off', 'measured', 'metrics', 'private-fields', 'areas', 'workouts', 'routes', 'pace', 'library', 'coffee', 'coffee-new', 'bluesky', 'no-follows', 'followers', 'publications', 'sittings', 'colours', 'tiles', 'times', 'other-apps', 'streaks', 'only:<names>']

// The plain flags parseVariant accepts: every listed variant but the
// evening ones and only:<names> (each read by its own pattern).
const PLAIN_VARIANTS = FIXTURE_VARIANTS.filter((v) => !v.startsWith('evening:') && !v.startsWith('only:'))

// A flag as the clash lists name it: every evening:<k> is 'evening', every
// only:<names> 'only', and coffee-new a coffee.
const clashName = (f) => (f.startsWith('evening:') ? 'evening' : f.startsWith('only:') ? 'only' : f === 'coffee-new' ? 'coffee' : f)

// A variant that brings another with it: private-fields's columns are Ride's,
// and Ride is the metrics variant's; routes are Running's and Cycling's, the
// workouts variant's.
const VARIANT_IMPLIES = { 'private-fields': ['metrics'], routes: ['workouts'] }

// The variants no-trackers and all-archived can't go with: ones that add or
// answer trackers (no-trackers would strip them again), and each other.
// evening:<k> and evening:done clash with both (tonight's answers need live
// trackers). library and pace each make a Books and a Films, so they don't
// go together either. Everything else combines (areas with no-trackers too:
// with no Body it has nothing to change). only:<names> keeps some of the
// trackers the others add, so it goes with them, and not with the three that
// leave none to keep or answer tonight's.
const VARIANT_CLASHES = {
  'no-trackers': ['first-run', 'all-archived', 'count', 'legacy-extra', 'depth', 'double-stop', 'journal', 'dashboards', 'metrics', 'private-fields', 'workouts', 'routes', 'pace', 'library', 'coffee', 'evening'],
  'all-archived': ['first-run', 'no-trackers', 'metrics', 'private-fields', 'workouts', 'routes', 'pace', 'library', 'coffee', 'evening'],
  // library's Books and Films (D-31) and pace's (D-30) share their names
  library: ['pace'],
  only: ['first-run', 'no-trackers', 'evening'],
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
// The day `off` days back as a challenge stores one: noon UTC on it
// (src/utils/groups.js#dayIso), so it is that day in every zone.
export const challengeDay = (now, off) => `${dateKey(dayOf(now, off))}T12:00:00.000Z`

/** The `streaks` variant's challenges as the record says what wins them (D-67), by day of the week so that weeks are whole. */
export function streakWindows(now) {
  const monday = (dayOf(now, 0).getDay() + 6) % 7
  const won = (winBy, frequency, timesPerPeriod) => ({ winBy, goal: { type: 'streak', cadence: { frequency, ...(timesPerPeriod ? { timesPerPeriod } : {}) } } })
  const yesNo = { substrate: 'number', template: { inputMethod: 'toggle', scale: 0, color: 'moss' } }
  const dates = (from, to) => ({ startDate: challengeDay(now, from), endDate: challengeDay(now, to) })
  return {
    move: { ...yesNo, ...won('periods', 'weekly', 3), ...dates(monday + 21, monday - 20) },
    stretch: { ...yesNo, ...won('run', 'daily'), ...dates(monday + 28, monday + 8) },
    crew: { ...yesNo, ...won('run', 'weekly', 2), ...dates(monday + 28, monday - 13) },
    crewOver: { ...yesNo, ...won('periods', 'daily'), ...dates(monday + 28, monday + 8) },
  }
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
  // only:<names>: the tracker names to keep, or null.
  let only = null
  for (const f of flags) {
    const m = /^evening:(done|[0-6])$/.exec(f)
    const o = /^only:(.+)$/.exec(f)
    if (m) evening = m[1] === 'done' ? 'done' : Number(m[1])
    else if (o) only = [...(only || []), ...o[1].split('+').map((n) => n.trim()).filter(Boolean)]
    else if (!PLAIN_VARIANTS.includes(f)) {
      throw new Error(`Unknown fixture variant "${f}". Have: ${FIXTURE_VARIANTS.join(', ')}`)
    }
  }
  const named = [...flags].map(clashName)
  for (const [v, clashes] of Object.entries(VARIANT_CLASHES)) {
    if (!named.includes(v)) continue
    const bad = [...flags].filter((f) => clashes.includes(clashName(f)))
    if (bad.length) throw new Error(`Fixture variant "${v}" doesn't go with ${bad.join(', ')}`)
  }
  // What a variant brings with it (after the clashes, which name what was asked).
  for (const [v, implied] of Object.entries(VARIANT_IMPLIES)) if (flags.has(v)) for (const i of implied) flags.add(i)
  return { flags, evening, only }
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
  const space = `at:space/${did}/${SPACE_NS.personal}/self`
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
// entry's own fields as stored. A row with no part comes back as it is; one
// whose part holds no values (only a route) keeps its value as it is.
function joinedRow(row, part, columns) {
  if (!part) return row
  const own = Array.isArray(row.value?.fields) ? row.value.fields : null
  // A part with no values (routes: one holding only a route): nothing to
  // merge, the value as it is, the route on `part` (joinPart's own rule).
  if (!part.value.fields.length) return { ...row, part: { ...part, entryFields: own } }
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

// ---------------------------------------------------------------------- routes
// The routes variant (D-28, P8.6): Running's routes Public and Cycling's in
// A private space, and their newest rows before today imports, each from a
// synthetic GPX track. A track is made here (routeLoop), written as a GPX
// file (gpxText, the same writer the sample files under fixtures/ use), read
// back through routeParse.js#parseGpx and keyed, dated and trimmed as the
// import does (sourceIdOf, then route.js's importRkey, importTimes and
// storedRoute), so a routed row is what Import from a file writes for that
// file, and its route is only ever storedRoute's (never a polyline made by
// hand). The full track never leaves this module: only the stored route
// reaches a record.

/** How far each end of a public route is cut (route.js ROUTE_TRIM_METRES; check-preview-social asserts they agree). */
export const ROUTE_TRIM = 500

/** The made-up door every one of Alex's tracks leaves from and comes back to: open sea in the North Atlantic, no address. */
export const ROUTE_HOME = Object.freeze({ lat: 46.2, lon: -31.6 })

const EARTH_M = 6371008.8
const RAD = Math.PI / 180
const isoSec = (ms) => new Date(ms).toISOString().replace('.000Z', 'Z')

/**
 * A deterministic closed loop of about `metres` (its pathDistance within 1
 * %; in practice within 0.1 %) from rng(seed), out from and back to { lat,
 * lon } (the door): a wobbly ellipse in a direction of its own, a point
 * every 5 to 10 m, each { lat, lon, ele, time } (`time` ISO, whole seconds,
 * from `startMs` to `startMs + movingS` s at an even pace, so no pause), and
 * `hr` and `cad` when given (each point a beat or two either side). `ele`
 * climbs one hill of `gain` metres and comes back down. Synthetic
 * coordinates only: nowhere anyone lives.
 */
export function routeLoop(seed, metres, { lat, lon, startMs, movingS, gain = 0, hr = null, cad = null } = {}) {
  const r = rng(seed)
  // The shape: an ellipse (ratio 0.55 to 1) turned by `turn`, its radius
  // wobbling with four harmonics, unit-sized.
  const ratio = 0.55 + r() * 0.45
  const turn = r() * 2 * Math.PI
  const harmonics = [2, 3, 4, 5].map((k) => ({ k, a: (0.04 + r() * 0.12) / k, phi: r() * 2 * Math.PI }))
  const N = 4096
  const unit = []
  for (let i = 0; i <= N; i++) {
    const th = (i / N) * 2 * Math.PI
    const rad = 1 + harmonics.reduce((sum, h) => sum + h.a * Math.cos(h.k * th + h.phi), 0)
    const x0 = rad * Math.cos(th) * ratio
    const y0 = rad * Math.sin(th)
    unit.push([x0 * Math.cos(turn) - y0 * Math.sin(turn), x0 * Math.sin(turn) + y0 * Math.cos(turn)])
  }
  // Start at the door: every point relative to the first.
  const [ox, oy] = unit[0]
  for (const p of unit) {
    p[0] -= ox
    p[1] -= oy
  }
  const cum = [0]
  for (let i = 1; i <= N; i++) cum.push(cum[i - 1] + Math.hypot(unit[i][0] - unit[i - 1][0], unit[i][1] - unit[i - 1][1]))
  const unitLength = cum[N]
  const lat0 = lat * RAD
  const toLatLon = (x, y) => ({ lat: lat + (y / EARTH_M) / RAD, lon: lon + (x / (EARTH_M * Math.cos(lat0))) / RAD })
  const build = (scale) => {
    // The spacing draws come from their own stream, so a rescale walks the
    // same steps; the beats from a third.
    const step = rng(seed ^ 0x5bd1e995)
    const beat = rng(seed ^ 0x27d4eb2f)
    const total = unitLength * scale
    const out = []
    let s = 0
    let j = 0
    for (;;) {
      const at = Math.min(s, total)
      while (j < N - 1 && cum[j + 1] * scale < at) j++
      const seg = (cum[j + 1] - cum[j]) * scale
      const f = seg > 0 ? Math.min(1, Math.max(0, (at - cum[j] * scale) / seg)) : 0
      const x = (unit[j][0] + (unit[j + 1][0] - unit[j][0]) * f) * scale
      const y = (unit[j][1] + (unit[j + 1][1] - unit[j][1]) * f) * scale
      const frac = total > 0 ? at / total : 0
      const p = {
        ...toLatLon(at >= total ? 0 : x, at >= total ? 0 : y),
        ele: Math.round((20 + (gain * (1 - Math.cos(2 * Math.PI * frac))) / 2) * 10) / 10,
        time: isoSec(startMs + Math.round(movingS * frac) * 1000),
      }
      const wobble = Math.round((beat() - 0.5) * 4)
      if (hr != null) p.hr = Math.round(hr + wobble)
      if (cad != null) p.cad = Math.round(cad + Math.round((beat() - 0.5) * 2))
      out.push(p)
      if (at >= total) break
      s += 5 + step() * 5
      // The last step lands on the door itself, however short it is.
      if (s > total) s = total
    }
    return out
  }
  let scale = metres / unitLength
  let points = build(scale)
  for (let i = 0; i < 3; i++) {
    const d = pathDistance(points)
    if (Math.abs(d / metres - 1) < 0.0005) break
    scale *= metres / d
    points = build(scale)
  }
  return points
}

const xmlText = (s) => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')

/**
 * A GPX 1.1 file's text for one track: `{ name, time (ISO, the metadata's),
 * type (the trk's, e.g. 'running'), points }`, each point { lat, lon, ele,
 * time, hr?, cad? } (routeLoop's), hr and cad in Garmin's
 * TrackPointExtension (cad as a watch writes a run's: strides a minute, half
 * the steps). `segments` (optional): point indexes where a new trkseg
 * starts. The writer the routes variant and fixtures/build.mjs share.
 */
export function gpxText({ name, time, type = null, points, segments = [] }) {
  const out = [
    '<?xml version="1.0" encoding="UTF-8"?>',
    '<gpx version="1.1" creator="preview harness" xmlns="http://www.topografix.com/GPX/1/1" xmlns:gpxtpx="http://www.garmin.com/xmlschemas/TrackPointExtension/v1">',
    '  <metadata>',
    `    <name>${xmlText(name)}</name>`,
    `    <time>${isoSec(Date.parse(time))}</time>`,
    '  </metadata>',
    '  <trk>',
    `    <name>${xmlText(name)}</name>`,
    ...(type ? [`    <type>${xmlText(type)}</type>`] : []),
    '    <trkseg>',
  ]
  const cuts = new Set(segments)
  points.forEach((p, i) => {
    if (i > 0 && cuts.has(i)) out.push('    </trkseg>', '    <trkseg>')
    const ext = p.hr != null || p.cad != null ? `<extensions><gpxtpx:TrackPointExtension>${p.hr != null ? `<gpxtpx:hr>${p.hr}</gpxtpx:hr>` : ''}${p.cad != null ? `<gpxtpx:cad>${p.cad}</gpxtpx:cad>` : ''}</gpxtpx:TrackPointExtension></extensions>` : ''
    out.push(`      <trkpt lat="${p.lat.toFixed(7)}" lon="${p.lon.toFixed(7)}">${p.ele != null ? `<ele>${p.ele.toFixed(1)}</ele>` : ''}<time>${isoSec(Date.parse(p.time))}</time>${ext}</trkpt>`)
  })
  out.push('    </trkseg>', '  </trk>', '</gpx>', '')
  return out.join('\n')
}

/** Each sport's routed rows, newest first: Running's five newest before today, Cycling's three; none for the rest. */
const ROUTED = { run: 5, ride: 3 }
/** Each sport's routes setting under the variant (absent: off). */
const ROUTE_VISIBILITY = { run: 'public', ride: 'private' }
/** Each sport's per-row seed base, and whether its GPX carries heart rate and a set cadence (a run's strides; a ride's from its row). */
const ROUTE_SOURCE = { run: { seed: 1100, hr: true, cad: 84 }, ride: { seed: 2100, hr: true, cad: null } }
/** The trk type a watch names each sport by, and the GPX's name's noun. */
const GPX_SPORT = { run: ['running', 'run'], ride: ['cycling', 'ride'], swim: ['swimming', 'swim'], walk: ['walking', 'walk'], hike: ['hiking', 'hike'], row: ['rowing', 'row'] }

function newestRows(sport, n) {
  const w = WORKOUTS.find((x) => x[1] === sport)
  if (!w || !n) return []
  return w[6]
    .filter(([off]) => off > 0)
    .map((row, i) => [row, i])
    .sort((a, b) => a[0][0] - b[0][0] || b[0][1] * 60 + b[0][2] - (a[0][1] * 60 + a[0][2]) || b[1] - a[1])
    .slice(0, n)
    .map(([row]) => row)
}

/** Running's routed rows (WORKOUTS' own, [off, hour, minute, km, moving s, …]), newest first: its five newest before today. */
export const RUN_ROUTES = newestRows('run', ROUTED.run)
/** Cycling's routed rows, newest first: its three newest before today. */
export const RIDE_ROUTES = newestRows('ride', ROUTED.ride)

// A track's import, worked out once per track (the track is long; the
// fixture is built many times a run). Never the points.
const ROUTE_CACHE = new Map()

/**
 * One synthetic workout imported as Import from a file would: the loop
 * (routeLoop(seed, metres, …) from `home`), written as a GPX file (gpxText:
 * a watch's name for it, its sport's trk type), read back with routeParse.js's
 * parseGpx and summarised, keyed (sourceIdOf, importRkey) and dated
 * (importTimes, imported `importedAfter` ms after it ended: 12 minutes, so
 * no backfill), its route storedRoute's for `visibility` ('public': the
 * ends cut; 'private': the whole line simplified). `{ rkey, times: { date,
 * startedAt, endedAt, createdAt, backfill }, route, sourceId, visibility }`,
 * frozen; never a point. For socialFixture.mjs too.
 */
export function trackImport({ seed, metres, home = ROUTE_HOME, startMs, movingS, gain = 0, hr = null, cad = null, sport, visibility, importedAfter = 12 * 60 * 1000 }) {
  const key = JSON.stringify([seed, metres, home.lat, home.lon, startMs, movingS, gain, hr, cad, sport, visibility, importedAfter])
  if (ROUTE_CACHE.has(key)) return ROUTE_CACHE.get(key)
  const points = routeLoop(seed, metres, { ...home, startMs, movingS, gain, hr, cad })
  const [type, noun] = GPX_SPORT[sport] || [null, 'workout']
  const hour = new Date(startMs).getHours()
  const name = `${hour < 12 ? 'Morning' : hour < 17 ? 'Afternoon' : 'Evening'} ${noun}`
  const parsed = parseGpx(gpxText({ name, time: new Date(startMs).toISOString(), type, points }))
  const track = parsed.workouts[0]
  const summary = summarise(track, { sport })
  const times = importTimes(summary, { now: Date.parse(summary.endedAt) + importedAfter })
  const sourceId = sourceIdOf(parsed, track)
  const route = storedRoute(track.points, visibility)
  if (!route || !times || !sourceId) throw new Error(`routes: a ${metres} m ${sport} (seed ${seed}) would keep no import`)
  const out = Object.freeze({ rkey: importRkey(sourceId, summary.startedAt), times: Object.freeze(times), route: Object.freeze(route), sourceId, visibility })
  ROUTE_CACHE.set(key, out)
  return out
}

// One of Alex's routed rows' import (trackImport, from the door).
function routedImport(sport, row, index, now) {
  const [off, h, m, km, moving, elevation, hr, cadence] = row
  const src = ROUTE_SOURCE[sport]
  const imp = trackImport({
    seed: src.seed + index,
    metres: km * 1000,
    startMs: at(now, off, h, m).getTime(),
    movingS: moving,
    gain: elevation ?? 0,
    hr: src.hr && hr != null ? hr : null,
    cad: src.cad != null ? src.cad : cadence ?? null,
    sport,
    visibility: ROUTE_VISIBILITY[sport],
  })
  if (imp.times.backfill) throw new Error(`routes: ${sport} row ${index} would be backfill`)
  return imp
}

/** A sport's routed rows' imports, keyed by the WORKOUTS row itself; empty for a sport without. */
function routedImports(sport, now) {
  const rows = sport === 'run' ? RUN_ROUTES : sport === 'ride' ? RIDE_ROUTES : []
  return new Map(rows.map((row, i) => [row, routedImport(sport, row, i, now)]))
}

/** When Cycling was made: WORKOUTS' own days back, 09:00 (its URI's rkey). */
const CYCLING_CREATED_OFF = WORKOUTS.find((w) => w[1] === 'ride')[4]

/** Cycling's at:// URI for `did` at `now`: what buildFixture's tracker() gives it (workouts). */
export function cyclingUri(did, now) {
  return `at://${did}/${C.dataset}/${tidAt(at(now, CYCLING_CREATED_OFF, 9).getTime())}`
}

/**
 * The private parts of Cycling's routed rows (routes only, else []), as the
 * store keeps them once read from the personal space: `{ uri, cid, rkey,
 * space, value }`, value fieldPrivacy.js#partFor's `{ $type, entry, tracker,
 * fields: [], route, createdAt }` (a part holding only a route: the route
 * storedRoute gives a private one, `{ polyline }`; createdAt the import's,
 * its start), naming the PUBLIC entry, with its rkey, newest first (the
 * order buildSpaceFixture puts them, after Ride's). `variant` is a variant
 * string or parsed flags.
 */
export function cyclingRouteParts(did, now, variant) {
  const { flags } = typeof variant === 'string' || variant == null ? parseVariant(variant) : variant
  if (!flags.has('routes')) return []
  const space = `at:space/${did}/${SPACE_NS.personal}/self`
  const tracker = cyclingUri(did, now)
  const out = []
  for (const imp of routedImports('ride', now).values()) {
    const uri = `${space}/${did}/${C.entryPart}/${imp.rkey}`
    out.push({
      uri,
      cid: fakeCid(uri),
      rkey: imp.rkey,
      space,
      value: { $type: C.entryPart, entry: `at://${did}/${C.entry}/${imp.rkey}`, tracker, fields: [], route: { ...imp.route }, createdAt: imp.times.createdAt },
    })
  }
  return out
}

// ----------------------------------------------------------------------- areas
// The areas variant (P8.4, D-27): Body's private part. Resting pulse, the
// personal space's tracker (buildSpaceFixture), joins Body after Weight; the
// public folder never names a space tracker (the leak rule), so the area's
// whole order is an app.ethogram.folderPart in the personal space with
// Body's rkey, naming Body (never the reverse). Its URIs come from here
// alone, for buildSpaceFixture (the part served) and buildFixture (the
// owner's snapshot), so the two never drift.

/** When Resting pulse was made: 26 days back, 08:00 (its URI's rkey). */
const PULSE_CREATED_OFF = 26
/** When Resting pulse joined Body: 25 days back, 19:00 (the part's createdAt and updatedAt). */
const BODY_PART_OFF = 25

/** Resting pulse's space URI for `did` at `now`: what buildSpaceFixture's put() gives it. */
export function pulseUri(did, now) {
  return `at:space/${did}/${SPACE_NS.personal}/self/${did}/${C.number}/${tidAt(at(now, PULSE_CREATED_OFF, 8).getTime())}`
}

// Body's part, in the store's shape, from the folders and trackers a
// fixture holds: [] when there is no Body (first-run, no-trackers).
function bodyParts(did, now, folders, trackers) {
  const body = folders.find((f) => f.value?.name === 'Body')
  if (!body) return []
  const space = `at:space/${did}/${SPACE_NS.personal}/self`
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
  // and the app reads in the device's system. `timeFormat` ('12h' | '24h',
  // shoot.mjs --time-format) the same way. `spaces: false` is --spaces
  // off (private-fields' snapshot without its parts). `spacesMode` is the
  // run's --spaces word ('on' or 'off'; absent without the flag): with
  // --variant areas it says whether the snapshot holds Body's part, since
  // `spaces` is true on a run without the flag too, and with --variant
  // routes ('on' alone) whether it holds Cycling's route parts.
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
  // what brings the fixture's XP to 2870 (see the singletons).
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

    // The running clock (42 m): the app.ethogram.timer singleton.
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
    // `undated`: a record with no createdAt, as teal.fm's plays are.
    const foreign = (collection, when, value, rkey, { undated = false } = {}) => {
      records[collection] ||= []
      const record = { $type: collection, ...value }
      if (!undated) record.createdAt = value.createdAt || iso(when)
      return push(collection, rkey || tidAt(when.getTime(), 800 + (seq++ % 150)), record)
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
        // As teal.fm writes a play: its artists a list, in the collection it
        // writes now, dated only by playedTime:
        // a play carries no createdAt, so it lands on its day only because
        // the source is known (utils/connection.js#KNOWN_SOURCES).
        foreign('fm.teal.feed.play', played, { trackName, artists: [{ artistName }], duration, playedTime: iso(played) }, undefined, { undated: true })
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

  // ===================================================== followers only
  // D-69: its entries are exactly what the count writes (auto, the per-day
  // rkey, noon createdAt, backfill before it was connected), so the sync
  // after load finds nothing to change.
  if (has('followers')) {
    const connectedAt = at(now, 40, 9, 30)
    const { collection, linkPath, metric } = LINK_SOURCES[0]
    const followers = tracker('number', 40, {
      name: 'New followers',
      inputMethod: 'value',
      unit: 'followers',
      scale: 0,
      color: 'moss',
      icon: '🎉',
      goal: {
        type: 'reach',
        basis: 'value',
        aggregation: 'sum',
        direction: 'increase',
        targetValue: 100,
        countFrom: 'start',
        startDate: iso(dayOf(now, 40)),
        // New Year's Eve, from the artboards' day.
        deadline: iso(dayOf(now, -74)),
      },
      connection: { collection, linkPath, metric, field: LINK_FIELD, connectedAt: iso(connectedAt) },
      visibility: 'public',
    })
    const since = dateKey(connectedAt)
    const first = dateKey(dayOf(now, 70))
    const days = new Map()
    for (const r of sampleLinks(now)) if (r.collection === collection) days.set(dateKey(new Date(r.ms)), (days.get(dateKey(new Date(r.ms))) || 0) + 1)
    for (const [date, n] of [...days].sort()) {
      if (date < first) continue
      entry(followers.uri, deterministicEntryRkey(followers.uri, date), {
        trackerKind: 'number',
        date,
        value: n,
        visibility: followers.value.visibility,
        auto: true,
        ...(date < since ? { backfill: true } : {}),
        createdAt: `${date}T12:00:00.000Z`,
      })
    }
  }

  // ================================================== publications only
  // D-79: its entries are what the count writes, as the two above.
  if (has('publications')) {
    const PUB = 'site.standard.publication'
    const DOC = 'site.standard.document'
    records[PUB] ||= []
    records[DOC] ||= []
    const publication = (rkey, name, url) => push(PUB, rkey, { $type: PUB, name, url, preferences: { showInDiscover: true } }).uri
    const field = publication('3mfieldnotes2', 'Field notes', 'https://notes.example.com')
    const kitchen = publication('3mslowkitchen', 'Slow kitchen', 'https://kitchen.example.com/')
    publication('3mlongruns2zz', 'Long runs', 'https://runs.example.com')
    // [title, whose, how many days ago], the newest first, as a host lists them.
    const ARTICLES = [
      ['Bean rows, again', field, 0],
      ['Stock, slowly', kitchen, 1],
      ['First frost', field, 2],
      ['The canal before seven', field, 3],
      ['What the plot taught us', SHARED_PUBLICATION, 4],
      ['Hill repeats', field, 5],
      ['A letter to the zine', 'https://zine.example.org/', 8],
      ['Flatbread for six', kitchen, 9],
      ['Two weeks of rain', field, 11],
      ['A new trowel', field, 16],
      ['Leek and potato', kitchen, 19],
      ['Digging the far bed', SHARED_PUBLICATION, 22],
      ['On paper maps', 'https://zine.example.org', 25],
      ['September light', field, 30],
      ['Late swifts', field, 37],
      ['Plum jam', kitchen, 44],
      ['Summer, in lists', field, 58],
      ['Watering at dusk', SHARED_PUBLICATION, 63],
    ]
    const counted = new Map()
    const connectedAt = at(now, 40, 9, 30)
    ARTICLES.forEach(([title, site, off], i) => {
      const when = at(now, off, 8, 20)
      if (when > now) return
      push(DOC, tidAt(when.getTime(), 500 + i), { $type: DOC, title, path: `/${title.toLowerCase().replace(/[^a-z]+/g, '-')}`, site, publishedAt: iso(when) })
      if (site === field && when >= connectedAt) counted.set(dateKey(when), (counted.get(dateKey(when)) || 0) + 1)
    })
    const articles = tracker('number', 41, {
      name: 'Articles published',
      inputMethod: 'value',
      unit: 'articles',
      scale: 0,
      color: 'plum',
      icon: '📰',
      connection: { collection: DOC, metric: 'count', dateField: 'publishedAt', filters: [{ path: 'site', op: 'eq', equals: field }], connectedAt: iso(connectedAt) },
      visibility: 'public',
    })
    for (const [date, n] of [...counted].sort()) {
      entry(articles.uri, deterministicEntryRkey(articles.uri, date), { trackerKind: 'number', date, value: n, visibility: articles.value.visibility, auto: true, createdAt: `${date}T12:00:00.000Z` })
    }
  }

  // ======================================================= times only
  // D-74: yes or nos to do so many times a week or a month. The first is asked
  // last in the evening check-in. Every day is worked out from the week and the
  // month of `now`, so at the artboards' moment (Sunday 18 October) the week is
  // on its last day and the month has 14 days left.
  let timesAsked = null
  if (has('times')) {
    const weekday = (now.getDay() + 6) % 7
    const daysOfMonth = (back) => new Date(now.getFullYear(), now.getMonth() - back, 0).getDate()
    // The days back to the nth day of this month, or of the one `back` months before.
    const monthDay = (n, back = 0) => {
      let off = now.getDate() - n
      for (let i = 0; i < back; i++) off += daysOfMonth(i)
      return off
    }
    const weekDay = (i, back = 0) => weekday - i + 7 * back
    const yesno = (createdOff, name, icon, color, prompt, frequency, timesPerPeriod, offs) => {
      const t = tracker('number', createdOff, { name, prompt, inputMethod: 'toggle', scale: 0, color, icon, goal: { type: 'streak', cadence: { frequency, timesPerPeriod } }, visibility: 'public' })
      for (const off of offs.filter((d) => d >= 0).sort((a, b) => b - a)) numberEntry(t, at(now, off, 18, 30), 1)
      return t
    }
    // None yet this month, and one of four last month: no streak to say.
    timesAsked = yesno(121, 'Out without my phone', '🚶', 'slate', 'Did you go out without your phone?', 'monthly', 4, [monthDay(20, 1)])
    yesno(122, 'Call Mum', '📞', 'plum', 'Did you call Mum?', 'weekly', 1, [0, 1, 2, 3, 4, 5].map((w) => weekDay(2, w)))
    yesno(123, 'Long walk', '🥾', 'moss', 'Did you take a long walk?', 'weekly', 3, [weekDay(1), weekDay(4), ...[1, 2, 3, 4].flatMap((w) => [weekDay(1, w), weekDay(3, w), weekDay(5, w)])])
    yesno(124, 'Cook something new', '🍳', 'brick', 'Did you cook something new?', 'monthly', 3, [0, 1, 2].flatMap((m) => [monthDay(2, m), monthDay(6, m), monthDay(13, m)]))
    yesno(125, 'Read before bed', '📖', 'kraft', 'Did you read before bed?', 'monthly', 15, [1, 2, 4, 5, 7, 9, 10, 13, 16].map((n) => monthDay(n)))
  }

  // ======================================================== pace only
  // Books and Sketchbook are asked last in the evening check-in (its card
  // says the pace after the figure: "15 of 24 books, on pace").
  let paceBooks = null
  let paceSketch = null
  // D-30, P9.2: goals with a date and checkpoints. Books, a number total in
  // all (24 books ten weeks from now, started 120 days ago, three
  // checkpoints on the way, one named): on pace, its head's bar marked, the
  // first two reached and the next "3 books to go". Sketchbook, a journal
  // counting 40 notes in 40 days from now, started 30 days ago: behind the
  // pace, the figure and the pace in Pace's meta and line (a journal's head
  // is its week), its first checkpoint missed.
  if (has('pace')) {
    const books = (paceBooks = tracker('number', 120, {
      name: 'Books',
      description: 'Finished ones only.',
      prompt: 'Finish a book today?',
      inputMethod: 'value',
      unit: 'books',
      scale: 0,
      color: 'mustard',
      icon: '📚',
      goal: {
        type: 'reach',
        basis: 'value',
        aggregation: 'sum',
        direction: 'increase',
        targetValue: 24,
        deadline: iso(dayOf(now, -70)),
        startDate: iso(dayOf(now, 120)),
        checkpoints: [
          { value: 8, date: iso(dayOf(now, 60)) },
          { value: 12, date: iso(dayOf(now, 20)), name: 'Halfway' },
          { value: 18, date: iso(dayOf(now, -30)) },
        ],
      },
      // Written down as the 8th and the 12th book were logged (utils/reached.js).
      reached: [
        { kind: 'checkpoint', value: 8, startDate: iso(dayOf(now, 120)), at: iso(at(now, 59, 21, 10)) },
        { kind: 'checkpoint', value: 12, startDate: iso(dayOf(now, 120)), name: 'Halfway', at: iso(at(now, 27, 21, 10)) },
      ],
      visibility: 'public',
    }))
    // 15 books, one every eight days from 115 days ago.
    for (let i = 0; i < 15; i++) numberEntry(books, at(now, 115 - 8 * i, 21, 10), 1)
    const sketch = (paceSketch = tracker('list', 30, {
      name: 'Sketchbook',
      description: 'A page a day, when it happens.',
      prompt: 'Draw anything today?',
      inputMethod: 'note',
      color: 'plum',
      icon: '✏️',
      goal: {
        type: 'reach',
        basis: 'count',
        targetValue: 40,
        deadline: iso(dayOf(now, -40)),
        startDate: iso(dayOf(now, 30)),
        checkpoints: [
          { value: 10, date: iso(dayOf(now, 15)) },
          { value: 20, date: iso(dayOf(now, -10)), name: 'Half the book' },
        ],
      },
      visibility: 'unlisted',
    }))
    const PAGES = ['Kettle', 'Hands', 'The window', 'Bike', 'Shoes', 'Mug', 'A pear', 'The street']
    PAGES.forEach((text, i) => note(sketch, at(now, 28 - i * 4, 20, 40), text, 60))
    // Films: 12 films counting from its start 100 days ago, by 10 days ago;
    // 9 watched (and 4 before the start, which don't count), so its date has
    // gone by: "3 films to go", and Start again on its Pace section.
    const films = tracker('number', 160, {
      name: 'Films',
      description: 'At home or out.',
      inputMethod: 'value',
      unit: 'films',
      scale: 0,
      color: 'slate',
      icon: '🎬',
      goal: {
        type: 'reach',
        basis: 'value',
        aggregation: 'sum',
        direction: 'increase',
        targetValue: 12,
        deadline: iso(dayOf(now, 10)),
        startDate: iso(dayOf(now, 100)),
        countFrom: 'start',
        checkpoints: [{ value: 6, date: iso(dayOf(now, 55)) }],
      },
      reached: [{ kind: 'checkpoint', value: 6, startDate: iso(dayOf(now, 100)), at: iso(at(now, 45, 21, 30)) }],
      visibility: 'public',
    })
    for (let i = 0; i < 4; i++) numberEntry(films, at(now, 150 - 10 * i, 21, 30), 1)
    for (let i = 0; i < 9; i++) numberEntry(films, at(now, 95 - 10 * i, 21, 30), 1)
  }

  // A tracker kept in another app, counting its days as the sync would (library, coffee).
  const countedByDay = (t, days, connectedAt) => {
    const since = dateKey(connectedAt)
    for (const [date, n] of [...days].sort()) {
      entry(t.uri, deterministicEntryRkey(t.uri, date), {
        trackerKind: 'number',
        date,
        value: n,
        visibility: t.value.visibility || 'unlisted',
        auto: true,
        ...(date < since ? { backfill: true } : {}),
        createdAt: `${date}T12:00:00.000Z`,
      })
    }
  }

  // ======================================================== library only
  // D-31, P10: Books and Films, kept in Bookhive and Popfeed. Alex's repo
  // holds a Bookhive shelf (two reading, three to read, six finished, one
  // given up on) and a Popfeed diary (nine films over three months, eight
  // with stars (two in words), the Watched Movies list and its items, a Movie Watchlist with
  // three), as those apps write them. "Books" and "Films" count them by the
  // library's own connection, their history brought in, and their entries
  // are exactly what that count writes (auto, backfill before connectedAt,
  // the per-day rkey, noon createdAt), so the sync after a read finds
  // nothing to change.
  if (has('library')) {
    const BOOK = 'buzz.bookhive.book'
    const PF = { log: 'social.popfeed.feed.log', review: 'social.popfeed.feed.review', listItem: 'social.popfeed.feed.listItem', list: 'social.popfeed.feed.list' }
    let seq = 0
    const other = (collection, when, value) => {
      records[collection] ||= []
      return push(collection, tidAt(when.getTime(), 900 + (seq++ % 90)), { $type: collection, ...value })
    }
    const hive = (n) => `bk_preview${String(n).padStart(4, '0')}`
    const SHELF = [
      // [title, authors, status, startedOff, finishedOff, stars, pages, page, review]
      ['Piranesi', 'Susanna Clarke', 'reading', 9, null, null, 272, 120, null],
      ['The Left Hand of Darkness', 'Ursula K. Le Guin', 'reading', 3, null, null, null, null, null],
      ['Tomorrow, and Tomorrow, and Tomorrow', 'Gabrielle Zevin', 'wantToRead', null, null, null, null, null, null],
      ['The Overstory', 'Richard Powers', 'wantToRead', null, null, null, null, null, null],
      ['Klara and the Sun', 'Kazuo Ishiguro', 'wantToRead', null, null, null, null, null, null],
      ['Station Eleven', 'Emily St. John Mandel', 'finished', 21, 11, 7, null, null, null],
      ['Braiding Sweetgrass', 'Robin Wall Kimmerer', 'finished', 60, 34, 9, null, null, 'Slow, generous, and it changed how I garden.'],
      ['A Psalm for the Wild-Built', 'Becky Chambers', 'finished', 80, 77, 8, null, null, null],
      ['The Remains of the Day', 'Kazuo Ishiguro', 'finished', 130, 118, 10, null, null, null],
      ['Project Hail Mary', 'Andy Weir', 'finished', 200, 190, 8, null, null, null],
      ['The Dispossessed', 'Ursula K. Le Guin', 'finished', 330, 310, 9, null, null, null],
      ['Infinite Jest', 'David Foster Wallace', 'abandoned', 150, null, 4, null, null, null],
    ]
    const finishedDays = new Map()
    SHELF.forEach(([title, authors, status, startedOff, finishedOff, stars, pages, page, review], i) => {
      const added = at(now, Math.max(startedOff ?? 0, finishedOff ?? 0) + 5 + i, 19, 10)
      const v = { title, authors, hiveId: hive(i + 1), status: `buzz.bookhive.defs#${status}`, createdAt: iso(added), identifiers: { hiveId: hive(i + 1) } }
      if (startedOff != null) v.startedAt = iso(at(now, startedOff, 21, 0))
      if (finishedOff != null) {
        const done = at(now, finishedOff, 12, 0)
        v.finishedAt = iso(done)
        finishedDays.set(dateKey(done), (finishedDays.get(dateKey(done)) || 0) + 1)
      }
      if (stars) v.stars = stars
      if (review) v.review = review
      if (page != null) v.bookProgress = { currentPage: page, totalPages: pages, percent: Math.round((page / pages) * 100), updatedAt: iso(at(now, 1, 22, 15)) }
      other(BOOK, added, v)
    })

    const FILMS = [
      // [title, director, released, tmdb, imdb, watchedOff, stars, review, revisit]
      ['Perfect Days', 'Wim Wenders', '2023-05-25', '976893', 'tt27503384', 2, 9, 'Toilets and Lou Reed. I’ll be thinking about it for weeks.', false],
      ['Paddington 2', 'Paul King', '2017-11-10', '346648', 'tt4468740', 6, 10, null, true],
      ['Past Lives', 'Celine Song', '2023-01-21', '666277', 'tt13238346', 13, 8, null, false],
      ['Aftersun', 'Charlotte Wells', '2022-05-21', '965150', 'tt19770238', 27, 9, 'The last ten minutes.', false],
      ['Arrival', 'Denis Villeneuve', '2016-09-01', '329865', 'tt2543164', 33, 8, null, true],
      ['Spirited Away', 'Hayao Miyazaki', '2001-07-20', '129', 'tt0245429', 41, 10, null, true],
      ['Portrait of a Lady on Fire', 'Céline Sciamma', '2019-05-19', '531428', 'tt8613070', 55, 9, null, false],
      ['The Grand Budapest Hotel', 'Wes Anderson', '2014-02-06', '120467', 'tt2278388', 68, 7, null, false],
      ['Columbus', 'Kogonada', '2017-01-19', '413768', 'tt5990474', 83, null, null, false],
    ]
    const WATCHLIST = [
      ['Tokyo Story', 'Yasujirō Ozu', '1953-11-03', '18148', 'tt0046438', 20],
      ['Stalker', 'Andrei Tarkovsky', '1979-05-25', '1398', 'tt0079944', 45],
      ['Close-Up', 'Abbas Kiarostami', '1990-02-01', '30017', 'tt0100234', 90],
    ]
    const work = ([title, director, released, tmdb, imdb]) => ({ creativeWorkType: 'movie', identifiers: { tmdbId: tmdb, imdbId: imdb }, title, mainCredit: director, mainCreditRole: 'director', releaseDate: `${released}T00:00:00.000Z` })
    const listAt = at(now, 120, 20, 0)
    const watchedList = other(PF.list, listAt, { name: 'Watched Movies', listType: 'watched_movies', description: 'A list of movies I have watched', ordered: false, tags: [], createdAt: iso(listAt) })
    const watchList = other(PF.list, plusMin(listAt, 1), { name: 'Movie Watchlist', listType: 'movie_watchlist', description: 'A list of movies I want to watch', ordered: false, tags: [], createdAt: iso(plusMin(listAt, 1)) })
    const watchedDays = new Map()
    for (const f of FILMS) {
      const [, , , , , off, stars, text, revisit] = f
      const when = at(now, off, 22, 30)
      const day = dateKey(when)
      watchedDays.set(day, (watchedDays.get(day) || 0) + 1)
      const logRkey = tidAt(when.getTime(), 950 + (seq++ % 40))
      const logUri = uriOf(PF.log, logRkey)
      let reviewUri = null
      if (stars) {
        records[PF.review] ||= []
        const rr = push(PF.review, tidAt(when.getTime() - 1000, 990), { $type: PF.review, ...work(f), rating: stars, logUri, isRevisit: revisit, containsSpoilers: false, ...(text ? { text } : {}), createdAt: iso(when) })
        reviewUri = rr.uri
      }
      records[PF.log] ||= []
      push(PF.log, logRkey, { $type: PF.log, ...work(f), experiencedOn: day, isRevisit: revisit, ...(stars ? { rating: stars } : {}), ...(reviewUri ? { reviewUri } : {}), createdAt: iso(when) })
      other(PF.listItem, plusMin(when, 1), { ...work(f), listUri: watchedList.uri, listType: 'watched_movies', addedAt: iso(when), completedAt: iso(when), sourceLogUri: logUri })
    }
    for (const w of WATCHLIST) {
      const when = at(now, w[5], 21, 0)
      other(PF.listItem, when, { ...work(w), listUri: watchList.uri, listType: 'movie_watchlist', addedAt: iso(when) })
    }

    // The trackers, counting as the sync would.
    const booksAt = at(now, 40, 9, 0)
    const books = tracker('number', 40, {
      name: 'Books',
      inputMethod: 'value',
      unit: 'books',
      scale: 0,
      color: 'kraft',
      connection: { collection: BOOK, metric: 'count', dateField: 'finishedAt', filters: [{ path: 'status', op: 'eq', equals: 'buzz.bookhive.defs#finished' }], connectedAt: iso(booksAt), backfilledAt: iso(plusMin(booksAt, 1)) },
      visibility: 'public',
    })
    countedByDay(books, finishedDays, booksAt)
    const filmsAt = at(now, 60, 9, 0)
    const films = tracker('number', 60, {
      name: 'Films',
      inputMethod: 'value',
      unit: 'films',
      scale: 0,
      color: 'plum',
      connection: { collection: PF.log, metric: 'count', dateField: 'experiencedOn', filters: [{ path: 'creativeWorkType', op: 'eq', equals: 'movie' }], connectedAt: iso(filmsAt), backfilledAt: iso(plusMin(filmsAt, 1)) },
      visibility: 'public',
    })
    countedByDay(films, watchedDays, filmsAt)
  }

  // ======================================================== coffee only
  // D-82, P56: Coffee, kept in Arabica. Alex's repo holds what that app
  // writes: three roasters, two bags open and two finished, a V60, an
  // AeroPress and an espresso machine, two grinders, a recipe, and five
  // weeks of brews, most mornings with a second some afternoons, the newest
  // this morning at 7:40. "Coffee" counts them by the library's own
  // connection, made 30 days ago with the days before brought in, and its
  // entries are what that count writes, as the library variant's are.
  if (has('coffee')) {
    const A = (name) => `social.arabica.alpha.${name}`
    let seq = 0
    const kept = (name, when, value) => {
      const collection = A(name)
      records[collection] ||= []
      return push(collection, tidAt(when.getTime(), 900 + (seq++ % 90)), { $type: collection, ...value, createdAt: iso(when) }).uri
    }
    const day = (off) => dateKey(dayOf(now, off))
    const first = at(now, 60, 9, 0)
    const roaster = (name, location) => kept('roaster', first, { name, location })
    const square = roaster('Square Mile', 'London')
    const onyx = roaster('Onyx Coffee Lab', 'Rogers, Arkansas')
    const assembly = roaster('Assembly', 'London')
    const bean = (off, v) => kept('bean', at(now, off, 9, 5), { closed: false, ...v })
    const red = bean(38, { name: 'Red Brick', roasterRef: square, origin: 'Brazil and Ethiopia', roastLevel: 'Medium', roastDate: day(42), closed: true, rating: 7 })
    const chelbesa = bean(13, { name: 'Chelbesa', roasterRef: onyx, origin: 'Ethiopia', variety: 'Wolisho', process: 'Washed', roastLevel: 'Light', roastDate: day(18), rating: 9, notes: 'Jasmine and peach. Better from the second week.', link: 'https://example.com/chelbesa' })
    const house = bean(20, { name: 'House Espresso', roasterRef: assembly, origin: 'Colombia', process: 'Natural', roastLevel: 'Medium-Dark', roastDate: day(24) })
    bean(55, { name: 'Sweetshop', roasterRef: square, roastDate: day(60), closed: true })
    const v60 = kept('brewer', first, { name: 'Hario V60 02', brewerType: 'Pour-Over' })
    const aero = kept('brewer', first, { name: 'AeroPress', brewerType: 'immersion' })
    const gaggia = kept('brewer', first, { name: 'Gaggia Classic', brewerType: 'espresso', description: 'Flat white machine. 9 bar spring.' })
    const ode = kept('grinder', first, { name: 'Fellow Ode', grinderType: 'electric', burrType: 'flat' })
    const comandante = kept('grinder', first, { name: 'Comandante C40', grinderType: 'hand', burrType: 'conical' })
    const recipe = kept('recipe', first, { name: 'One cup V60', brewerRef: v60, brewerType: 'pourover', coffeeAmount: 150, waterAmount: 2500, pours: [{ waterAmount: 50, timeSeconds: 0 }, { waterAmount: 100, timeSeconds: 45 }, { waterAmount: 100, timeSeconds: 75 }] })
    const brewedDays = new Map()
    const brew = (off, hh, mm, v) => {
      const when = at(now, off, hh, mm)
      kept('brew', when, v)
      const key = dateKey(when)
      brewedDays.set(key, (brewedDays.get(key) || 0) + 1)
    }
    const NOTES = { 0: 'Peach, then black tea as it cooled.', 3: 'A little sour. Grind finer.', 9: 'The best of this bag.' }
    for (let off = 0; off <= 36; off++) {
      if (off % 7 === 5) continue
      const bag = off <= 12 ? chelbesa : red
      brew(off, 7, 40 + (off % 9), {
        beanRef: bag,
        brewerRef: off % 6 === 4 ? aero : v60,
        grinderRef: off % 6 === 4 ? comandante : ode,
        grindSize: off % 6 === 4 ? '22 clicks' : '4.5',
        coffeeAmount: 15,
        waterAmount: off % 6 === 4 ? 220 : 250,
        temperature: 930 + (off % 3) * 10,
        timeSeconds: off % 6 === 4 ? 120 : 185 + (off % 5) * 6,
        ...(off % 6 === 4 ? {} : { recipeRef: recipe, pouroverParams: { bloomWater: 50, bloomSeconds: 45 }, pours: [{ waterAmount: 50, timeSeconds: 0 }, { waterAmount: 100, timeSeconds: 45 }, { waterAmount: 100, timeSeconds: 75 }] }),
        ...(off % 4 === 2 ? {} : { rating: 6 + ((off * 3) % 5) }),
        ...(NOTES[off] ? { tastingNotes: NOTES[off] } : {}),
      })
      if (off > 0 && off < 20 && off % 3 === 1) brew(off, 14, 20, { beanRef: house, brewerRef: gaggia, grinderRef: ode, grindSize: '1.2', coffeeAmount: 18, timeSeconds: 28, espressoParams: { yieldWeight: 361, pressure: 90, preInfusionSeconds: 6 }, ...(off === 4 ? { rating: 8 } : {}) })
    }
    const coffeeAt = at(now, 30, 9, 0)
    const coffee = tracker('number', 30, {
      name: 'Coffee',
      inputMethod: 'value',
      unit: 'brews',
      scale: 0,
      color: 'kraft',
      icon: '☕',
      connection: { collection: A('brew'), metric: 'count', dateField: 'createdAt', connectedAt: iso(coffeeAt), backfilledAt: iso(plusMin(coffeeAt, 1)) },
      visibility: 'public',
    })
    countedByDay(coffee, brewedDays, coffeeAt)
  }
  // The same tracker on its first day, with nothing kept yet (`asks`, below).
  if (has('coffee-new')) {
    tracker('number', 0, {
      name: 'Coffee',
      inputMethod: 'value',
      unit: 'brews',
      scale: 0,
      color: 'kraft',
      icon: '☕',
      connection: { collection: 'social.arabica.alpha.brew', metric: 'count', dateField: 'createdAt', connectedAt: iso(at(now, 0, 9, 0)) },
      visibility: 'public',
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
      // routes (P8.6): Running's Public, Cycling's private, and their newest
      // rows imports (routedImports; empty for Pool swims and without it).
      const routesVis = has('routes') ? ROUTE_VISIBILITY[sport] || null : null
      const imports = routesVis ? routedImports(sport, now) : new Map()
      const t = tracker('dataset', createdOff, {
        name,
        inputMethod: 'form',
        entryMode: 'workout',
        sport,
        fields: workoutColumns(sport),
        metrics: defaultMetrics(sport),
        ...(routesVis ? { routes: { visibility: routesVis } } : {}),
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
      // An import, key for key as the store's importWorkouts writes one: the
      // public route in the entry when routes are Public; a private one is
      // the row's part (cyclingRouteParts), never here.
      const imported = (imp, figures) =>
        entry(t.uri, imp.rkey, {
          trackerKind: 'dataset',
          date: imp.times.date,
          startedAt: imp.times.startedAt,
          endedAt: imp.times.endedAt,
          fields: workoutFields(t.value.fields, figures),
          ...(imp.visibility === 'public' ? { route: { ...imp.route } } : {}),
          visibility: t.value.visibility,
          auto: true,
          createdAt: imp.times.createdAt,
        })
      // Logged as each one ended (its start plus its moving time, rounded to
      // the minute); a routed row is imported instead.
      for (const r of rows) {
        const [off, h, m, ...figures] = r
        if (imports.has(r)) {
          const imp = imports.get(r)
          const e = imported(imp, figures)
          // routes: yesterday's evening check-in answers Running with that
          // day's routed run, so its summary draws the route and its post's
          // card carries the coarse line (done:evening). This is exactly the
          // state the app writes: opening a check-in after importing that
          // day's run links it (useCheckinFlow's D-19 effect: an `auto` row,
          // never a backfill, that no other occurrence of the day lists).
          if (t === running && imp.times.date === dateKey(dayOf(now, 1))) {
            const occ = occurrences.find((o) => o.value.checkin === 'evening' && o.value.date === imp.times.date)
            if (occ) {
              occ.value.answered = [...(occ.value.answered || []), t.uri]
              occ.value.entries = [...(occ.value.entries || []), e.uri]
            }
          }
        } else row(plusMin(at(now, off, h, m), Math.round(figures[1] / 60)), figures)
      }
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
    // workouts: Running after it, added then too; pace: Books and Sketchbook.
    { id: 'evening', name: 'Evening', trackers: [...EVENING, ...(has('private-fields') && ride ? [ride] : []), ...(running ? [running] : []), ...(paceBooks ? [paceBooks, paceSketch] : []), ...(timesAsked ? [timesAsked] : [])].map((t) => t.uri), schedule: { kind: 'times', count: 1 } },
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
    ...(['12h', '24h'].includes(opts.timeFormat) ? { timeFormat: opts.timeFormat } : {}),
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
    ...(has('bluesky') && !has('first-run') ? { bskyGraph: { follows: true, blocks: true } } : {}),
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
  const noonOff = (off) => challengeDay(now, off)
  // The 1st of the month is 17 days back and the 31st 13 ahead: "13 days left".
  const autumnKm = challenge(20, {
    name: 'Autumn kilometres',
    description: 'Most km in October.',
    substrate: 'number',
    // Ranked on the sum with no target: "Most km". With `pace` (D-30) a
    // target of 100 km, so its page and Home's card say your pace.
    goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', ...(has('pace') ? { targetValue: 1000 } : {}) },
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
  if (has('streaks')) {
    const w = streakWindows(now)
    const move = challenge(28, {
      name: 'Move three days a week',
      description: 'Anything that gets you out of the chair.',
      icon: '👟',
      ...w.move,
      visibility: 'public',
    })
    join(move, run, 27)
    const limber = challenge(35, {
      name: 'Three weeks of stretching',
      description: 'Five minutes counts.',
      icon: '🤸',
      ...w.stretch,
      visibility: 'public',
    })
    join(limber, stretch, 34)
  }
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
  ;(has('no-follows') ? [] : FOLLOWING).forEach((key, i) => {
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

  // ======================================================== colours only
  // D-37: seven of the artboards' trackers in a colour of Alex's own (a hex
  // in `color`), picked to press on what utils/customColor.js derives: one
  // drawn as picked under white words (Run, Water, Reading), one drawn a
  // little lighter under ink words (Stretch), a pale one that needs its ring
  // (Mood), one near black and one near white (Strength, Garden log). And
  // Kitchen reno with no emoji of its own, so it wears its kind's.
  if (has('colours')) {
    const OWN = { Water: '#12A594', Stretch: '#FF66AA', Mood: '#F7E36B', Run: '#C2267A', Strength: '#15161A', 'Garden log': '#EAF4EC', Reading: '#3E63DD' }
    for (const t of trackers) {
      if (OWN[t.value?.name]) t.value.color = OWN[t.value.name]
      if (t.value?.name === 'Kitchen reno') delete t.value.icon
    }
  }

  // ========================================================== tiles only
  // D-58: how each tile is drawn, as its owner picked it on the board
  // (src/utils/tileViews.js#TILE_VIEWS), every picture at least once.
  if (has('tiles')) {
    const DRAWN = { Run: 'calendar', Water: 'week', Stretch: 'calendar', Mood: 'year', Strength: 'year', Meditate: 'figure', Weight: 'year', Reading: 'week', 'Garden log': 'week', 'Kitchen reno': 'progress', Books: 'year', Films: 'week', Sketchbook: 'progress' }
    for (const t of trackers) if (DRAWN[t.value?.name]) t.value.tile = DRAWN[t.value.name]
  }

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
    // what a brand new account has once the app has stamped its defaults. It
    // has chosen nothing, so New trackers start as is the app's own, Public.
    delete preferencesValue.onboardedAt
    delete preferencesValue.defaultVisibility
    for (const nsid of Object.keys(records)) if (nsid !== C.preferences && nsid !== C.progress) records[nsid] = []
    for (const list of [trackers, folders, challenges, participations, follows, blocks, occurrences, dashboards, widgets]) list.length = 0
    for (const uri of Object.keys(entriesByTracker)) delete entriesByTracker[uri]
    checkins = null
    later = {}
    runningTimer = null
  }
  // ====================================================== other-apps only
  // After first-run's clearing, so a new account can hold them. Each
  // collection is pushed newest first, the order a host lists records in
  // (this fake lists them as pushed), since the suggestions read only the
  // first pages. No tracker counts any of it.
  if (has('other-apps')) {
    let seq = 0
    const theirs = (collection, when, value) => {
      records[collection] ||= []
      return push(collection, tidAt(when.getTime(), 700 + (seq++ % 200)), { $type: collection, ...value })
    }
    const r = rng(43)
    // teal.fm, as piper writes a play: no createdAt, the time without a fraction.
    const PLAYS = [
      ['It Is What It Is', 'Blood Orange', 'Cupid Deluxe', 307],
      ['Pink Moon', 'Nick Drake', 'Pink Moon', 126],
      ['Roygbiv', 'Boards of Canada', 'Music Has the Right to Children', 151],
      ['Re: Stacks', 'Bon Iver', 'For Emma, Forever Ago', 401],
      ['Motion Sickness', 'Phoebe Bridgers', 'Stranger in the Alps', 229],
      ['Cellophane', 'FKA twigs', 'Magdalene', 204],
      ['Kyoto', 'Phoebe Bridgers', 'Punisher', 184],
      ['Avril 14th', 'Aphex Twin', 'Drukqs', 125],
    ]
    for (let off = 0; off <= 30; off++) {
      const n = 18 + Math.floor(r() * 14)
      const times = []
      for (let i = 0; i < n; i++) times.push(at(now, off, 7 + Math.floor(r() * 15), Math.floor(r() * 60)))
      times.sort((a, b) => b - a)
      for (const played of times) {
        if (played > now) continue
        const [trackName, artistName, releaseName, duration] = PLAYS[Math.floor(r() * PLAYS.length)]
        theirs('fm.teal.feed.play', played, {
          trackName,
          artists: [{ artistName }],
          releaseName,
          duration,
          playedTime: iso(played).replace(/\.\d{3}Z$/, 'Z'),
          musicServiceUri: 'https://music.apple.com',
          submissionClientAgent: 'piper/v0.3.0',
        })
      }
    }
    // Bookhive: listed by when each was added to the shelf, not when it was finished.
    const hive = (n) => `bk_other${String(n).padStart(4, '0')}`
    const BOOKS = [
      // [title, authors, status, addedOff, finishedOff]
      ['Piranesi', 'Susanna Clarke', 'reading', 9, null],
      ['Station Eleven', 'Emily St. John Mandel', 'finished', 26, 11],
      ['Braiding Sweetgrass', 'Robin Wall Kimmerer', 'finished', 65, 34],
      ['A Psalm for the Wild-Built', 'Becky Chambers', 'finished', 85, 77],
      ['The Remains of the Day', 'Kazuo Ishiguro', 'finished', 135, 118],
      ['The Dispossessed', 'Ursula K. Le Guin', 'finished', 900, 880],
    ]
    BOOKS.forEach(([title, authors, status, addedOff, finishedOff], i) => {
      const added = at(now, addedOff, 19, 10)
      const v = { title, authors, hiveId: hive(i + 1), status: `buzz.bookhive.defs#${status}`, createdAt: iso(added), identifiers: { hiveId: hive(i + 1) } }
      if (finishedOff != null) v.finishedAt = iso(at(now, finishedOff, 12, 0))
      theirs('buzz.bookhive.book', added, v)
    })
    // Popfeed's diary: an episode is a log of its own, a film another.
    const LOGS = [
      // [type, title, off]
      ['tv_episode', 'Severance: Cold Harbor', 1],
      ['tv_episode', 'Severance: The After Hours', 2],
      ['movie', 'Perfect Days', 4],
      ['tv_episode', 'Slow Horses: Hello Goodbye', 6],
      ['tv_episode', 'Slow Horses: Returns', 8],
      ['tv_episode', 'The Bear: Tomorrow', 15],
      ['tv_episode', 'The Bear: Next', 22],
      ['movie', 'Past Lives', 40],
    ]
    for (const [creativeWorkType, title, off] of LOGS) {
      const when = at(now, off, 22, 30)
      theirs('social.popfeed.feed.log', when, { creativeWorkType, title, identifiers: {}, experiencedOn: dateKey(when), isRevisit: false, createdAt: iso(when) })
    }
    // Semble: a card is a link, or a note on one.
    const CARDS = [
      ['URL', 'https://atproto.com/guides/permissioned-data', 'Permissioned data', 1],
      ['NOTE', null, 'Read this before the spaces work.', 1],
      ['URL', 'https://www.inkandswitch.com/local-first/', 'Local-first software', 3],
      ['URL', 'https://standard.site', 'Standard.site', 9],
      ['URL', 'https://overreacted.io/open-social/', 'Open social', 17],
      ['URL', 'https://www.robinsloan.com/notes/home-cooked-app/', 'An app can be a home-cooked meal', 50],
    ]
    for (const [type, url, words, off] of CARDS) {
      const when = at(now, off, 13, 5)
      const content = type === 'URL' ? { $type: 'network.cosmik.card#urlContent', url, metadata: { title: words, type: 'link' } } : { $type: 'network.cosmik.card#noteContent', text: words }
      theirs('network.cosmik.card', when, { type, content, createdAt: iso(when) })
    }
    // One article, long ago: there, and too old to suggest.
    const wrote = at(now, 420, 10, 0)
    theirs('site.standard.document', wrote, { title: 'Why I track things', path: '/why-i-track', site: `at://${did}/site.standard.publication/self`, publishedAt: iso(wrote) })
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
  if (variant.only) {
    // Only the trackers named stay, with their entries. What else hangs off a
    // tracker goes, as under no-trackers (folders, boards, the challenges and
    // their joins, occurrences, the clock), and each check-in keeps only the
    // ones left, since deleting a tracker takes it out of every check-in.
    const names = trackers.map((t) => t.value.name)
    const unknown = variant.only.filter((n) => !names.includes(n))
    if (unknown.length) throw new Error(`Fixture variant only: no tracker named ${unknown.map((n) => `"${n}"`).join(', ')}. Have: ${names.join(', ')}`)
    const keep = trackers.filter((t) => variant.only.includes(t.value.name))
    const kept = new Set(keep.map((t) => t.uri))
    for (const nsid of [C.number, C.time, C.list, C.dataset, C.game, C.project]) records[nsid] = records[nsid].filter((r) => kept.has(r.uri))
    records[C.entry] = records[C.entry].filter((r) => kept.has(r.value.tracker))
    for (const nsid of [C.folder, C.challenge, C.challengeParticipant, C.dashboard, C.dashboardWidget, C.checkin, C.timer]) records[nsid] = []
    trackers.splice(0, trackers.length, ...keep)
    for (const list of [folders, challenges, participations, occurrences, dashboards, widgets]) list.length = 0
    for (const uri of Object.keys(entriesByTracker)) if (!kept.has(uri)) delete entriesByTracker[uri]
    for (const c of checkinsValue.checkins) c.trackers = c.trackers.filter((u) => kept.has(u))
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
  // routes: Cycling's routes are its imports' parts (each only a route), so
  // the snapshot holds them, and the rows joined, only once the personal
  // space was read this session (--spaces: `spacesMode: 'on'`). --spaces off
  // or without the flag: a device where spaces don't work, where a private
  // route was never written (no route anywhere), so none.
  if (has('routes') && opts.spacesMode === 'on') {
    const routeParts = cyclingRouteParts(did, now, variant)
    entryParts = [...entryParts, ...routeParts]
    const t = trackers.find((x) => x.uri === cyclingUri(did, now))
    const byRkey = new Map(routeParts.map((p) => [p.rkey, p]))
    if (t && entriesByTracker[t.uri]) entriesByTracker[t.uri] = entriesByTracker[t.uri].map((e) => joinedRow(e, byRkey.get(e.rkey), t.value.fields))
  }

  // areas: the store, once it has read the personal space, holds Body's
  // part, and so does what it saved; with --spaces off (`spacesMode: 'off'`)
  // it was saved on an earlier session and is held where it can't be read.
  // Without the flag (`spacesMode` absent) the variant changes nothing, and
  // without the variant (or with no Body: first-run, no-trackers) the
  // snapshot has no `folderParts` key at all.
  const folderParts = has('areas') && ['on', 'off'].includes(opts.spacesMode) ? bodyParts(did, now, folders, trackers) : []

  // The snapshot trackerStore paints from before its first read, seeded as the
  // localStorage value it had until it was kept in IndexedDB
  // (`tracker-cache-v2-<did>`, state/deviceCopy.js; exactly the keys of
  // trackerStore.persist()): every run makes the move.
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
    // Another app's records this sign-in may not write until the fake step-up.
    asks: has('coffee-new') ? 'social.arabica.alpha.' : null,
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
//   personal  at:space/<did>/app.ethogram.personal/self   (one track in it)
//   group     at:space/<did>/app.ethogram.group/<tid>     (three members,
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
// app.ethogram.entryPart per row, with the entry's rkey, naming the
// entry and Ride (rideParts, the same rows buildFixture writes). Without any
// of them the output is what it always was. With `routes` (P8.6) it also
// holds Cycling's private routes: one entryPart per routed ride, holding only
// the route (cyclingRouteParts), after Ride's.
export function buildSpaceFixture(did = PREVIEW_DID, now = new Date(), opts = {}) {
  const iso = (d) => new Date(d).toISOString()
  const variant = parseVariant(opts.variant)
  const flags = [...variant.flags]
  const groupSkey = tidAt(at(now, 30, 9).getTime())
  const personalUri = `at:space/${did}/${SPACE_NS.personal}/self`
  const groupUri = `at:space/${did}/${SPACE_NS.group}/${groupSkey}`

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

  // ---- routes: Cycling's private routes, each import's part holding only
  //      its route (fields: []), after Ride's. Only here, in Alex's own repo
  //      in the personal space: the public entries carry none.
  for (const part of cyclingRouteParts(did, now, variant)) put(personalUri, did, C.entryPart, part.rkey, part.value)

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
    startDate: challengeDay(now, 28),
    endDate: challengeDay(now, -2),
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

  // ---- streaks: two challenges of the crew's won on days (D-67), a yes or
  //      no of each member's own in both, and the days back they did it
  if (flags.includes('streaks')) {
    const w = streakWindows(now)
    const DONE = [
      { repo: did, name: null, off: 0, days: [33, 32, 29, 26, 24, 23, 19, 18, 15, 12, 10, 5, 4, 2] },
      { repo: SPACE_MEMBERS[0].did, name: SPACE_MEMBERS[0].displayName, off: 0.1, days: [34, 33, 31, 30, 28, 26, 25, 22, 20, 18, 16, 15, 13, 11, 9, 8, 6, 4, 2, 1] },
      { repo: SPACE_MEMBERS[1].did, name: SPACE_MEMBERS[1].displayName, off: 0.2, days: [32, 30, 27, 21, 17, 12, 11, 6, 3] },
    ]
    for (const [k, name, description, made] of [
      ['crew', 'Crew out the door', 'Two mornings a week, whatever the weather.', 27],
      ['crewOver', 'Crew September', 'Every morning counts once.', 35],
    ]) {
      const uri = put(groupUri, did, C.challenge, tidAt(at(now, made, 9).getTime()), {
        $type: C.challenge,
        name,
        description,
        icon: '🌅',
        ...w[k],
        visibility: 'unlisted',
        createdAt: iso(at(now, made, 9)),
        updatedAt: iso(at(now, made, 9)),
      })
      for (const m of DONE) {
        const made2 = at(now, made, 11 + m.off)
        const track = put(groupUri, m.repo, C.number, tidAt(made2.getTime()), { $type: C.number, name, icon: '🌅', ...w[k].template, visibility: 'unlisted', goal: w[k].goal, createdAt: iso(made2), updatedAt: iso(made2) })
        put(groupUri, m.repo, C.challengeParticipant, tidAt(made2.getTime(), 1), { $type: C.challengeParticipant, challenge: uri, tracker: track, trackerKind: 'number', joinedVia: 'clone', ...(m.name ? { displayName: m.name } : {}), createdAt: iso(made2) })
        for (const off of m.days) {
          const date = dateKey(dayOf(now, off))
          put(groupUri, m.repo, C.entry, deterministicEntryRkey(track, date), { $type: C.entry, tracker: track, trackerKind: 'number', date, value: 1, createdAt: iso(at(now, off, 7.5)), updatedAt: iso(at(now, off, 7.5)) })
        }
      }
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
    // What com.atproto.memberspace.listMembers answers, per space.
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
