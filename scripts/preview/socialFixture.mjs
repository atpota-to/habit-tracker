// The social fixture for `shoot.mjs --social`: the people around Alex Rivera
// in the Concept D artboards (D1, D11, DD5, D12, D13, D14, D15), their own
// public repos, and what the AppView would hold once the jetstream consumer
// has indexed them (appview.mjs does the indexing, with the consumer's own
// registry). Dated RELATIVE to `now`, like fixture.mjs, and deterministic:
// the same base fixture and `now` give byte-identical output.
//
// Kept apart from fixture.mjs so the default harness, and every check script
// that imports the default fixture, stays exactly as it was: nothing here
// runs unless --social or --logged-out (whose visitor reads the people's
// repos, with the AppView dark unless --social; --all's signed-out rows
// too) is on, or --referral, for the people directory alone.
//
// What it holds (the artboards' figures, at the artboards' moment):
//   Mira Okafor   evening check-in 20:12 today: Run 8.4 km ("Canal loop,
//                 finally dry."), Water 8 of 8, Meditate, Reading 40m; 3 likes
//                 (Jonas, Sam and Alex: D11's filled heart) and Sam's reply on
//                 it; Level 14 Dedicated, 212 followers, 180 following; this
//                 week Run 32.1 km, Reading 5h 05m, the garden note "Picked
//                 chard. Last of the tomatoes are on the sill."; her check-ins
//                 singleton and an occurrence for every evening she logged
//   Sam Lee       evening check-in 19:15: Reading 1h 10m, Water 6 of 8 (his
//                 check-ins and occurrences too)
//   Jonas Berg    morning check-in 07:40: Run 12.0 km, Sleep 6h 50m, Stretch;
//                 shows his check-in streak on his profile
//   Autumn kilometres (Alex's): Jonas 58.3, Mira 52.0, Alex 47.6, Ana 31.0,
//                 Sam 22.4, Tomas 9.8; Read every day: Mira and Sam joined
//   Starting soon: 100 km in November (Ana's, 214 in, Jonas among them, with
//                 his note "Canal loop on the 1st, anyone?") and 8 glasses,
//                 30 days (Priya's, 1,204 in)
//   An invite:    Jonas's Sunday long runs (invite only, off the broadcast
//                 surfaces), with Alex, Mira and Sam on its list
// plus Ana Ruiz, Tomas Kral, Priya Nair (climbing rows, a dataset), Ben Ortiz
// (guitar sessions), the two group members Rowan and Imani, and a crowd of
// generated accounts behind the big counts (followers, "214 joined").
//
// Records that must stay HIDDEN, so a regression in a read rule shoots
// differently from correct behaviour (check-preview-social drives the app's
// own services over them):
//   - Mira's unlisted Mood, rated tonight at 20:11 inside her card's window:
//     never on her card, her activity page or her profile;
//   - Sam's Run is unlisted but enrolled in Autumn kilometres: it still counts
//     (22.4), as sql/022 counts entries regardless of visibility;
//   - blocked-one (Alex blocked them) logs in public, likes and replies to
//     Mira's lead and follows Alex; a crowd account blocks Alex and logs in
//     public: none of it reaches Alex's feeds, counts, threads or
//     notifications;
//   - Ben only takes replies from people he follows, and doesn't follow Alex.
//
// Alex's own repo gains three records under --social only (`own`): the like on
// Mira's Run and Bluesky follows of Priya and Ben (DD5's "You follow them on
// Bluesky"). A like is 2 XP; the AppView's level for Alex leaves that one like
// out (`levelsExempt`) so You still reads 280 XP to 9, while the local
// derivation (shown offline) counts it. Every other figure of Alex's is the
// default fixture's.
//
// Nothing is dated after `now`: a record whose createdAt (or a session's
// endedAt, an occurrence's finishedAt) is later is left out, and so is what
// hangs off it, so `--now 2026-10-18T12:00` shows the morning only.
//
// Built on a `measured` base fixture (--variant measured, P8.1), every
// person's km is measured too (fixture.mjs#toMeasured): the same figures in
// metres, so the km challenges' standings keep everyone. On a `metrics` one
// (P8.2) Mira's Run carries "Longest run" (at least 10 km) and "This month".
// On a `private-fields` one (P8.3) Mira has a form of her own, "Swim"
// (detail:Mira/Swim): Distance and Time public, Heart rate private, Calories
// off her profile, and a metric on each of three. Her swims (Tuesday,
// Thursday and this morning) carry the public and off-her-profile values
// and never a heart rate: those would be parts in HER personal space, which
// nobody but her reads, so the fixture holds none and nothing here serves
// one. The Friends feed and her profile must not print Calories (off her
// profile), her tracker's page may; nothing anywhere has her heart rate.
// On a `routes` one (P8.6) Mira has a workout of her own, "Running"
// (detail:Mira/Running: sport run, kraft, routes Public), with three runs
// she imported from her watch, each with its public route trimmed (the first
// and last 500 m cut: fixture.mjs#trackImport over a loop of her own, from a
// made-up door of her own in the North Atlantic), the newest at 17:30
// today, an hour clear of her 20:12 check-in card, so the Friends feed
// carries a friend's route.

import {
  BLOCKED,
  C,
  FRIENDS,
  NS,
  SHARED_PUBLICATION,
  SPACE_MEMBERS,
  at,
  challengeDay,
  dateKey,
  dayOf,
  deterministicEntryRkey,
  deterministicRkey,
  fakeCid,
  plusMin,
  tidAt,
  toMeasured,
  trackImport,
} from './fixture.mjs'
import { COMMUNITY_PEOPLE } from './community.mjs'
// A workout's columns and metrics, as New tracker writes them (pure).
import { defaultMetrics, workoutColumns } from '../../src/utils/workout.js'

/** The fake PDS every person's DID document points at (socialNet.mjs serves it). */
export const SOCIAL_PDS = 'https://pds.preview.test'

// ------------------------------------------------------------------ the people

// The named people: the artboards' (FRIENDS in fixture.mjs, with the same
// DIDs and handles) and the two group members from the space fixture. `xp`
// is their level in the AppView (their history reaches back further than the
// fixture's fortnight); `bio` is their Bluesky bio; `custom` their own
// app.ethogram.profile record when they wrote one.
const NAMED = {
  mira: {
    xp: 6620, // Level 14 Dedicated (D15)
    badge: 'onFire',
    bio: 'Runner. Gardener. Reader.',
    custom: { displayName: 'Mira Okafor', description: 'Runner, slow gardener, reads on the bus.' },
  },
  jonas: {
    xp: 8240, // Level 16 Relentless
    badge: 'centurion',
    bio: 'Long runs on Sundays.',
    custom: { displayName: 'Jonas Berg', description: 'Up before the sun. Long runs on Sundays.' },
  },
  sam: { xp: 2250, badge: '', bio: 'Reading more, scrolling less.' }, // Level 7 Committed
  ana: { xp: 4640, badge: 'dedicated', bio: 'Trail runs and terrible puns.' }, // Level 11 Dedicated
  tomas: { xp: 780, badge: '', bio: 'Couch to 5k, slowly.' }, // Level 4 Habitual
  priya: { xp: 5300, badge: 'connected', bio: 'Bouldering three nights a week.' }, // Level 12 Dedicated
  ben: { xp: 1240, badge: '', bio: 'Learning guitar at 40.' }, // Level 5 Habitual
  rowan: { xp: 2790, badge: '', bio: 'Morning runs with the crew.' }, // Level 8 Committed
  imani: { xp: 1720, badge: '', bio: 'Yoga, mostly.' }, // Level 6 Committed
}

const FIRST = ['Ada', 'Bea', 'Cal', 'Dev', 'Eli', 'Fay', 'Gus', 'Hana', 'Ivo', 'Jade', 'Kit', 'Lena', 'Milo', 'Nia', 'Otto', 'Pia', 'Quin', 'Rhea', 'Sol', 'Tara', 'Uma', 'Vik', 'Wren', 'Xan', 'Yara', 'Zed', 'Abe', 'Bo', 'Cleo', 'Dara', 'Esme', 'Finn', 'Gia', 'Hal', 'Iris', 'Jun', 'Kai', 'Lia', 'Max', 'Noor']
const LAST = ['Abbott', 'Bauer', 'Chen', 'Diaz', 'Evans', 'Fischer', 'Garcia', 'Hughes', 'Ito', 'Jensen', 'Kowalski', 'Lopez', 'Moreau', 'Nakamura', 'Owens', 'Patel', 'Quinn', 'Rossi', 'Silva', 'Tanaka', 'Ueda', 'Vance', 'Weber', 'Xu', 'Young', 'Zhou', 'Adler', 'Brooks', 'Costa', 'Duarte', 'Engel', 'Ferreira', 'Gray', 'Holm', 'Ibarra']

/**
 * Someone on Bluesky who has never used the app (D-56): in the directory,
 * with a Bluesky profile and a repo that holds nothing of this app's. Her
 * profile says she isn't here yet, and a Bluesky follow of her (the
 * `bluesky` and `no-follows` variants) counts nowhere.
 */
export const ELSEWHERE = { key: 'greta', did: 'did:plc:preview8elsewhere8one', handle: 'gretalindqvist.bsky.social', displayName: 'Greta Lindqvist', description: 'Letterpress and long walks.' }

/** How many generated accounts stand behind the big counts. */
export const CROWD_SIZE = 1300

/**
 * The i-th generated account: `{ key, did, handle, displayName, crowd: true }`.
 * The surname steps by 3 from one account to the next (and by 16 each time
 * the first names come round), so a list of neighbours never repeats one,
 * and every (first, last) pair is still unique below 35 rounds (1,400).
 */
export function crowdPerson(i) {
  const first = FIRST[i % FIRST.length]
  const last = LAST[(Math.floor(i / FIRST.length) + 3 * i) % LAST.length]
  return {
    key: `crowd${i}`,
    did: `did:plc:preview7crowd7${String(i).padStart(4, '0')}`,
    handle: `${first}${last}.bsky.social`.toLowerCase(),
    displayName: `${first} ${last}`,
    crowd: true,
  }
}

/**
 * Everyone the harness can answer for, by DID: Alex (the signed-in account),
 * the named people, Greta (on Bluesky, not here) and the crowd. Each: `{ key,
 * did, handle, displayName, description, xp?, badge? }`. `bskyBio` is Alex's Bluesky bio (only with
 * --bsky-profile, which writes the record it comes from).
 */
export function buildDirectory(base, { bskyBio = '' } = {}) {
  const people = new Map()
  const add = (p) => people.set(p.did, p)
  add({ key: 'you', did: base.did, handle: base.handle, displayName: base.displayName, description: bskyBio, you: true })
  for (const f of FRIENDS) add({ ...f, description: NAMED[f.key]?.bio || '', ...pick(NAMED[f.key]) })
  for (const m of SPACE_MEMBERS) {
    const key = m.displayName.toLowerCase()
    add({ key, did: m.did, handle: m.handle, displayName: m.displayName, description: NAMED[key]?.bio || '', ...pick(NAMED[key]) })
  }
  add({ ...ELSEWHERE })
  for (let i = 0; i < CROWD_SIZE; i++) add({ ...crowdPerson(i), description: '' })
  // The two accounts Alex blocked (D16 "Blocked accounts 2"): no name of
  // their own, as Blocked accounts draws them.
  for (const b of BLOCKED) add({ key: b.handle.split('.')[0], did: b.did, handle: b.handle, displayName: '', description: '', blocked: true })
  return people
}
const pick = (n) => (n ? { xp: n.xp, badge: n.badge } : {})

const lower = (s) => String(s || '').trim().toLowerCase().replace(/^@/, '')

/** A named person (not the crowd) by key, first name, full name, handle or DID; null if none. */
export function findPerson(directory, label) {
  const l = lower(label)
  if (!l) return null
  for (const p of directory.values()) {
    if (p.crowd || p.you) continue
    const name = lower(p.displayName)
    if (p.key === l || p.did === l || lower(p.handle) === l || name === l || name.split(' ')[0] === l) return p
  }
  return null
}

/**
 * --referral <who>: what `?ref=` would carry for one of the named people
 * (their handle; a DID stays a DID), as `tracker-pending-ref` holds it.
 * `nobody` is an invite whose handle no longer leads anywhere.
 * `mira:app`, `mira:challenge` and `mira:group` are an invite's own address
 * (D-78), which says who invited you on the public pages too.
 */
export function referrerRef(value, base) {
  // An invite from a handle that leads nowhere.
  if (value === 'nobody') return 'nobody.example#app'
  const [, who, to] = /^(.+?):(app|challenge|group)$/.exec(String(value)) || []
  if (to) return `${referrerRef(who, base)}#${to}`
  const p = findPerson(buildDirectory(base), value)
  if (!p) {
    const have = [...buildDirectory(base).values()].filter((x) => !x.crowd && !x.you && !x.blocked).map((x) => x.key)
    throw new Error(`--referral ${value}: not one of the fixture people (${have.join(', ')}; a name, handle or DID works too)`)
  }
  return String(value).startsWith('did:') ? p.did : p.handle
}

/** Who joined through someone's link: the DIDs whose referral record names them. */
export function invitedBy(social, did) {
  return Object.entries(social.repos)
    .filter(([, r]) => r[C.referral]?.[0]?.value.referrer === did)
    .map(([who]) => who)
}

// ----------------------------------------------------------------- the repos

/**
 * The social fixture around a base fixture (fixture.mjs#buildFixture output).
 *
 * Returns `{ did, now, directory, repos, own, snapshot, levelsExempt,
 * supporters, notifSeen, challenges, byKey }`:
 *   - `repos`: `{ [did]: { [collection]: [{ uri, cid, value }] } }`, every
 *     person's public repo (Alex's is the base fixture's own `records` plus
 *     `own`), the one source both the fake PDS (socialNet.mjs) and the fake
 *     AppView (appview.mjs) read, so the two always agree;
 *   - `own`: `[{ collection, rkey, value }]`, what --social adds to Alex's
 *     live repo (shoot.mjs puts them there): the like on Mira's Run and the
 *     Bluesky follows of Priya and Ben;
 *   - `snapshot`: the base snapshot with that like in `likes`, for the cold
 *     paint (the base fixture's own snapshot is left as it was);
 *   - `levelsExempt`: the URIs the AppView's levels view leaves out (that
 *     like), so Alex's AppView level stays D16's;
 *   - `supporters`: rows of `trackerapp_supporters` (Stripe-fed, not a PDS
 *     record): Priya (active) and Jonas (cancelled), and Alex too with
 *     `stripe: 'supporter'`, `'appstore'`, `'appstore-ending'` or `'patreon'`;
 *   - `notifSeen`: the read mark for the Notifications page
 *     (`tracker-notif-seen-<did>`): yesterday 21:00, so the evening's and
 *     today's notifications are new there (shoot.mjs seeds it only when the
 *     target is /notifications; everywhere else everything is read, as the
 *     artboards draw the badge-free tab bar);
 *   - `challenges`: the other people's challenges `[{ uri, did, rkey, value }]`.
 *
 * `opts`: `{ stripe, bskyBio, referrals }` (referrals: how many people joined
 * through Alex's link, --referrals).
 */
export function buildSocialFixture(base, now, opts = {}) {
  const iso = (d) => new Date(d).toISOString()
  const nowMs = new Date(now).getTime()
  const directory = buildDirectory(base, { bskyBio: opts.bskyBio || '' })
  const byKey = new Map([...directory.values()].map((p) => [p.key, p]))
  const me = byKey.get('you')
  const repos = { [base.did]: base.records }
  // A record dated after `now` hasn't happened yet: by its write, a session's
  // stop, an occurrence's finish or its last edit.
  const LATER = ['createdAt', 'endedAt', 'finishedAt', 'updatedAt']
  const isFuture = (value) => LATER.some((k) => value?.[k] && Date.parse(value[k]) > nowMs)

  // ---- a person's repo, with the record builders the app's store uses ----
  function repoOf(person) {
    const did = person.did
    const records = (repos[did] ||= {})
    let seq = 0
    // Null (and nothing written) for a record dated after `now`.
    const put = (collection, rkey, value) => {
      if (isFuture(value)) return null
      const row = { uri: `at://${did}/${collection}/${rkey}`, cid: fakeCid(`${did}/${collection}/${rkey}`), value }
      ;(records[collection] ||= []).push(row)
      return row
    }
    const r = { person, did, records, put }
    // Trackers and challenges are made days back, so they always exist.
    r.tracker = (substrate, createdOff, value) => {
      const created = at(now, createdOff, 9)
      const rkey = tidAt(created.getTime(), seq++)
      const v = { $type: C[substrate], ...value, createdAt: iso(created), updatedAt: iso(created) }
      put(C[substrate], rkey, v)
      return { substrate, uri: `at://${did}/${C[substrate]}/${rkey}`, rkey, value: v }
    }
    const entry = (t, rkey, value) => put(C.entry, rkey, { $type: C.entry, tracker: t.uri, ...value, visibility: t.value.visibility })
    // number: one per (tracker, day), the deterministic per-day rkey
    r.num = (t, when, real, { note } = {}) => {
      const scale = t.value.scale || 0
      const date = dateKey(when)
      return entry(t, deterministicEntryRkey(t.uri, date), {
        trackerKind: 'number',
        date,
        value: Math.round(real * 10 ** scale),
        createdAt: iso(when),
        ...(note ? { note } : {}),
      })
    }
    // time: a session (whole seconds), its day the day it started; logged at
    // `loggedAt` (a session typed in after the fact) or when it stopped
    r.session = (t, start, minutes, category, { loggedAt = null, lane = 0 } = {}) => {
      const end = plusMin(start, minutes)
      return entry(t, tidAt(start.getTime(), lane), {
        trackerKind: 'time',
        date: dateKey(start),
        value: Math.round(minutes * 60),
        startedAt: iso(start),
        endedAt: iso(end),
        ...(category ? { choice: category } : {}),
        createdAt: iso(loggedAt || end),
      })
    }
    // list: a note, value 1
    r.note = (t, when, text) => entry(t, tidAt(when.getTime(), 200), { trackerKind: 'list', date: dateKey(when), value: 1, note: text, createdAt: iso(when) })
    // dataset: a row, no value
    r.row = (t, when, fields, lane = 0) => entry(t, tidAt(when.getTime(), 400 + lane), { trackerKind: 'dataset', date: dateKey(when), fields, createdAt: iso(when) })
    r.follow = (subject, when) => put(C.follow, deterministicRkey(`${did}|${subject}`), { $type: C.follow, subject, createdAt: iso(when) })
    r.like = (subject, when) =>
      put(C.like, deterministicRkey(`${did}|${subject}`), {
        $type: C.like,
        subject,
        subjectDid: subject.split('/')[2],
        subjectCollection: subject.split('/')[3],
        createdAt: iso(when),
      })
    r.reply = (subject, text, when) =>
      put(C.comment, tidAt(when.getTime(), 600), {
        $type: C.comment,
        subject,
        subjectDid: subject.split('/')[2],
        subjectCollection: subject.split('/')[3],
        text,
        visibility: 'public',
        createdAt: iso(when),
      })
    r.challenge = (createdAt, value) => {
      const rkey = tidAt(createdAt.getTime(), 700)
      const v = { $type: C.challenge, ...value, createdAt: iso(createdAt), updatedAt: iso(createdAt) }
      put(C.challenge, rkey, v)
      return { uri: `at://${did}/${C.challenge}/${rkey}`, did, rkey, value: v }
    }
    r.block = (subject, when) => put(C.block, deterministicRkey(`${did}|${subject}`), { $type: C.block, subject, createdAt: iso(when) })
    r.join = (challengeUri, t, when, via = 'bind') =>
      put(C.challengeParticipant, tidAt(when.getTime(), 750 + (seq++ % 50)), {
        $type: C.challengeParticipant,
        challenge: challengeUri,
        tracker: t.uri,
        trackerKind: t.substrate,
        joinedVia: via,
        displayName: person.displayName,
        createdAt: iso(when),
      })
    r.single = (collection, value, when) => put(collection, 'self', { $type: collection, ...value, createdAt: iso(when) })
    return r
  }

  const P = Object.fromEntries(['mira', 'jonas', 'sam', 'ana', 'tomas', 'priya', 'ben', 'rowan', 'imani'].map((k) => [k, repoOf(byKey.get(k))]))
  const OCT = (n) => 17 - (n - 1) // the n-th of the month as a day offset (the 1st is 17 days back)
  const noon = (off) => challengeDay(now, off)
  // --variant metrics (P8.2): Mira's Run carries two metrics, read on her
  // tracker's page off her PDS (detail:Mira/Run); the measured pass below
  // converts the target with her km.
  const metricsOn = String(base.variant || '').split(',').map((x) => x.trim()).includes('metrics')
  // --variant private-fields (P8.3): Mira's Swim (below).
  const privateFieldsOn = String(base.variant || '').split(',').map((x) => x.trim()).includes('private-fields')
  // --variant sittings (D-59): Jonas's Book and Guitar (below).
  const sittingsOn = String(base.variant || '').split(',').map((x) => x.trim()).includes('sittings')
  const publicationsOn = String(base.variant || '').split(',').map((x) => x.trim()).includes('publications')
  // --variant routes (P8.6): Mira's Running, her imported runs with public routes (below).
  const routesOn = String(base.variant || '').split(',').map((x) => x.trim()).includes('routes')
  const MIRA_RUN_METRICS = [
    // At least 10 km in a day: 100 at her Run's scale 1.
    { key: 'longest-run', label: 'Longest run', basis: 'value', aggregation: 'max', period: 'all', goal: { type: 'reach', targetValue: 100, direction: 'increase' } },
    { key: 'this-month', label: 'This month', basis: 'value', aggregation: 'sum', period: 'month' },
  ]
  const goalWeeklySum = (target) => ({ type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: target, period: 'week', scope: 'current', cadence: { frequency: 'weekly' } })
  const goalDaily = (target) => ({ type: 'reach', basis: 'value', aggregation: 'latest', direction: 'increase', targetValue: target, cadence: { frequency: 'daily' } })
  const streakDaily = { type: 'streak', cadence: { frequency: 'daily' } }
  const runTracker = (r, off, extra = {}) =>
    r.tracker('number', off, { name: 'Run', prompt: 'How far did you run?', inputMethod: 'value', unit: 'km', scale: 1, color: 'brick', visibility: 'public', ...extra })
  // Someone's evening check-in on their own PDS, as Jonas's morning is
  // below: the check-ins singleton (asking `trackers`, made at `created`)
  // and one occurrence per evening in `days` ({ off, answered, entries,
  // startedAt, finishedAt, lastAt }: finishedAt when the last answer is due,
  // lastAt the last one by `now`), rkey evening-<date>-1. A finished one
  // skips what it didn't answer; one due to finish after `now` is still in
  // progress (what is answered so far, no skips, no finishedAt), and one
  // started after `now` isn't there.
  function eveningCheckins(r, trackers, days, created) {
    r.single(C.checkins, { checkins: [{ id: 'evening', name: 'Evening', trackers: trackers.map((t) => t.uri), schedule: { kind: 'times', count: 1 } }], updatedAt: iso(created) }, created)
    for (const d of days) {
      if (d.startedAt.getTime() > nowMs) continue
      const done = d.finishedAt.getTime() <= nowMs
      const date = dateKey(dayOf(now, d.off))
      const skipped = done ? trackers.map((t) => t.uri).filter((u) => !d.answered.includes(u)) : []
      r.put(C.checkin, `evening-${date}-1`, {
        $type: C.checkin,
        checkin: 'evening',
        date,
        n: 1,
        ...(d.answered.length ? { answered: d.answered } : {}),
        ...(skipped.length ? { skipped } : {}),
        ...(d.entries.length ? { entries: d.entries } : {}),
        startedAt: iso(d.startedAt),
        ...(done ? { finishedAt: iso(d.finishedAt) } : {}),
        createdAt: iso(d.startedAt),
        updatedAt: iso(done ? d.finishedAt : d.lastAt || d.startedAt),
      })
    }
  }

  // ======================================================== Mira Okafor (D15)
  // Evening check-ins at about eight: Run, Water, Meditate, a garden note,
  // Reading. This week Run 32.1 km, Reading 5h 05m; October Run 52.0 km.
  const mira = {}
  {
    const r = P.mira
    // D15's tiles are newest first: Run, Garden log, Sleep, Reading, then the two older ones.
    mira.run = runTracker(r, 100, { goal: goalWeeklySum(250), ...(metricsOn ? { metrics: MIRA_RUN_METRICS } : {}) })
    mira.garden = r.tracker('list', 105, { name: 'Garden log', description: 'Two beds and a lot of hope.', inputMethod: 'note', color: 'mustard', visibility: 'public' })
    // Eight hours a night on average (a mean goal), so D15's tile can read
    // "7h 20m average this week". The app's tile doesn't yet: a time tile
    // sums the week ("36h 40m this week") whatever the goal says
    // (utils/friendsProfile.js#trackerTile; README "Known gaps").
    mira.sleep = r.tracker('time', 110, { name: 'Sleep', inputMethod: 'clock', goal: { type: 'reach', basis: 'value', aggregation: 'mean', direction: 'increase', targetValue: 28800, cadence: { frequency: 'daily' } }, visibility: 'public' })
    mira.reading = r.tracker('time', 115, { name: 'Reading', description: 'On the bus, both ways.', inputMethod: 'clock', categories: ['Fiction', 'Non-fiction'], color: 'plum', visibility: 'public' })
    mira.water = r.tracker('number', 140, { name: 'Water', inputMethod: 'counter', unit: 'glasses', scale: 0, color: 'slate', goal: goalDaily(8), visibility: 'public' })
    mira.meditate = r.tracker('number', 150, { name: 'Meditate', inputMethod: 'toggle', scale: 0, color: 'moss', goal: streakDaily, visibility: 'public' })
    // HIDDEN: off her profile (unlisted), rated tonight inside her card's
    // window. No surface Alex sees may show it.
    mira.mood = r.tracker('number', 145, {
      name: 'Mood',
      prompt: 'How was today?',
      inputMethod: 'rating',
      scale: 0,
      rating: { min: 1, max: 5, labels: ['Awful', 'Low', 'Okay', 'Good', 'Great'] },
      color: 'plum',
      visibility: 'unlisted',
    })

    const RUN = { [OCT(3)]: 6.5, [OCT(6)]: 7.0, [OCT(9)]: 6.4, 6: 6.2, 4: 7.8, 2: 9.7, 0: 8.4 }
    const RUN_NOTES = { 0: 'Canal loop, finally dry.', 2: 'Long one. Legs fine, lungs not.' }
    const WATER = { 13: 7, 12: 8, 11: 6, 10: 8, 9: 8, 8: 7, 7: 8, 6: 7, 5: 8, 4: 8, 3: 6, 2: 8, 1: 7, 0: 8 }
    const MOOD = { 6: 4, 5: 3, 3: 4, 2: 2, 1: 4, 0: 5 } // unlisted: tonight's at 20:11
    const READING = { 13: 35, 12: 50, 11: 40, 10: 30, 9: 45, 8: 55, 7: 40, 6: 45, 5: 50, 4: 40, 3: 60, 2: 30, 1: 40, 0: 40 }
    const GARDEN = {
      9: 'Sowed green manure in the empty beds.',
      5: 'Lifted the last leeks.',
      3: 'Netted the brassicas against the pigeons.',
      1: 'Picked chard. Last of the tomatoes are on the sill.',
    }
    // Her evening check-in asks Run, Water, Meditate, Garden log and Reading
    // (not Mood, which she rates on her own, nor Sleep, typed in mornings).
    // Each evening's occurrence answers what she logged and skips the rest;
    // the note and the session are listed by URI (D-19), so D11's card reads
    // "Evening check-in · 20:12" (utils/friendsFeed.js#occurrenceIndex).
    const EVENING = [mira.run, mira.water, mira.meditate, mira.garden, mira.reading]
    const evenings = []
    for (let off = 15; off >= 0; off--) {
      // Today is D11 to the minute: Run 20:06, Water 20:08, Meditate 20:10,
      // Reading 19:32 to 20:12. Other evenings drift a little.
      const m0 = off === 0 ? 4 : (off * 7) % 25
      const t = (k) => at(now, off, 20, m0 + k)
      // finishedAt is when the last answer is due; lastAt the last one that
      // has happened by `now` (an answer after `now` isn't written).
      const day = { off, answered: [], entries: [], startedAt: t(1), finishedAt: null, lastAt: null }
      const got = (tr, row, when, listed = false) => {
        if (!day.finishedAt || when > day.finishedAt) day.finishedAt = when
        if (!row) return
        day.answered.push(tr.uri)
        if (listed) day.entries.push(row.uri)
        if (!day.lastAt || when > day.lastAt) day.lastAt = when
      }
      if (RUN[off] != null) got(mira.run, r.num(mira.run, t(2), RUN[off], { note: RUN_NOTES[off] }), t(2))
      if (WATER[off] != null) got(mira.water, r.num(mira.water, t(4), WATER[off]), t(4))
      if (off <= 13) got(mira.meditate, r.num(mira.meditate, t(6), 1), t(6))
      if (GARDEN[off]) got(mira.garden, r.note(mira.garden, t(7), GARDEN[off]), t(7), true)
      if (MOOD[off] != null) r.num(mira.mood, t(7), MOOD[off])
      if (READING[off]) got(mira.reading, r.session(mira.reading, plusMin(t(8), -READING[off]), READING[off], off % 3 ? 'Fiction' : 'Non-fiction'), t(8), true)
      if (day.finishedAt) evenings.push(day)
    }
    eveningCheckins(r, EVENING, evenings, at(now, 30, 8))
    // private-fields: Swim, a form with a private Heart rate and an
    // off-her-profile Calories column, made 62 days back. Its rkey has a
    // lane of its own (not r.tracker's counter), so every other record of
    // hers keeps its rkey under the variant. Three swims before work, each
    // entry its public and off-her-profile values only: a heart rate never
    // enters a public record (it would be her part, in her personal space).
    if (privateFieldsOn) {
      const created = at(now, 62, 9)
      const rkey = tidAt(created.getTime(), 90)
      const value = {
        $type: C.dataset,
        name: 'Swim',
        description: 'Lengths before work.',
        prompt: 'Did you swim today?',
        inputMethod: 'form',
        color: 'slate',
        fields: [
          { key: 'distance', label: 'Distance', type: 'number', dimension: 'distance', unit: 'm', scale: 3 },
          { key: 'time', label: 'Time', type: 'duration', unit: 'min', scale: 0 },
          { key: 'hr', label: 'Heart rate', type: 'number', unit: 'bpm', scale: 0, visibility: 'private' },
          { key: 'calories', label: 'Calories', type: 'number', unit: 'kcal', scale: 0, visibility: 'unlisted' },
        ],
        metrics: [
          { key: 'this-weeks-distance', label: 'This week’s distance', basis: 'field', field: 'distance', aggregation: 'sum', period: 'week' },
          { key: 'average-heart-rate', label: 'Average heart rate', basis: 'field', field: 'hr', aggregation: 'mean', period: 'week' },
          { key: 'calories-this-week', label: 'Calories this week', basis: 'field', field: 'calories', aggregation: 'sum', period: 'week' },
        ],
        visibility: 'public',
        createdAt: iso(created),
        updatedAt: iso(created),
      }
      r.put(C.dataset, rkey, value)
      mira.swim = { substrate: 'dataset', uri: `at://${r.did}/${C.dataset}/${rkey}`, rkey, value }
      // [off, metres, minutes, kcal]: in at 07:00, the row typed in 5 minutes after.
      for (const [off, metres, minutes, kcal] of [[5, 1500, 33, 286], [3, 1750, 38, 322], [0, 2000, 41, 351]]) {
        r.row(mira.swim, plusMin(at(now, off, 7, 0), minutes + 5), [{ key: 'distance', value: metres * 1000 }, { key: 'time', value: minutes }, { key: 'calories', value: kcal }], 9)
      }
    }
    // routes: Running, a workout (sport run) with its routes Public, made
    // 21 days back. Its rkey has a lane of its own (91, not r.tracker's
    // counter), so every other record of hers keeps its rkey under the
    // variant. Three runs imported from her watch, key for key as the
    // store's importWorkouts writes one (auto, startedAt and endedAt, the
    // trimmed route), imported a few minutes after each ended (no backfill):
    // [off, hour, minute, km, moving s, elevation m, heart rate].
    if (routesOn) {
      const created = at(now, 21, 9)
      const rkey = tidAt(created.getTime(), 91)
      const value = {
        $type: C.dataset,
        name: 'Running',
        inputMethod: 'form',
        entryMode: 'workout',
        sport: 'run',
        fields: workoutColumns('run'),
        metrics: defaultMetrics('run'),
        routes: { visibility: 'public' },
        color: 'kraft',
        visibility: 'public',
        createdAt: iso(created),
        updatedAt: iso(created),
      }
      r.put(C.dataset, rkey, value)
      mira.running = { substrate: 'dataset', uri: `at://${r.did}/${C.dataset}/${rkey}`, rkey, value }
      const MIRA_HOME = { lat: 44.9, lon: -35.3 }
      const RUNS = [
        [5, 18, 10, 6.6, 2110, 40, 149],
        [3, 7, 20, 10.1, 3290, 85, 152],
        [0, 17, 30, 8.4, 2650, 60, 154],
      ]
      RUNS.forEach(([off, h, m, km, moving, elevation, hr], i) => {
        const startMs = at(now, off, h, m).getTime()
        const imp = trackImport({ seed: 3100 + i, metres: km * 1000, home: MIRA_HOME, startMs, movingS: moving, gain: elevation, hr, cad: 86, sport: 'run', visibility: 'public' })
        const fields = [
          { key: 'distance', value: Math.round(km * 1e6) },
          { key: 'moving', value: moving },
          { key: 'elevation', value: elevation * 1000 },
          { key: 'hr', value: hr },
        ].filter((fv) => value.fields.some((f) => f.key === fv.key))
        r.put(C.entry, imp.rkey, {
          $type: C.entry,
          tracker: mira.running.uri,
          trackerKind: 'dataset',
          date: imp.times.date,
          startedAt: imp.times.startedAt,
          endedAt: imp.times.endedAt,
          fields,
          route: { ...imp.route },
          visibility: value.visibility,
          auto: true,
          createdAt: imp.times.createdAt,
        })
      })
    }
    // Sleep, typed in each morning; last night's isn't in yet (so today has
    // only her evening card, as D11 draws it).
    // This week's five nights (Mon to Fri) average 440 minutes, 7h 20m.
    const SLEEP = [440, 445, 430, 450, 425, 440, 455, 435, 440, 430, 445, 450, 435]
    SLEEP.forEach((min, i) => {
      const night = 14 - i // the evening it started
      const start = at(now, night, 23, 30 + ((night * 11) % 25))
      r.session(mira.sleep, start, min, null, { loggedAt: at(now, night - 1, 7, 20) })
    })
  }

  // ========================================================= Jonas Berg (D11)
  // A morning check-in: Run (when he ran), Sleep (last night), Stretch. He
  // shows his check-in streak on his profile (preferences.showStreak).
  const jonas = {}
  {
    const r = P.jonas
    jonas.run = runTracker(r, 200, { goal: goalWeeklySum(400) })
    jonas.sleep = r.tracker('time', 190, { name: 'Sleep', inputMethod: 'clock', visibility: 'public' })
    jonas.stretch = r.tracker('number', 180, { name: 'Stretch', inputMethod: 'toggle', scale: 0, color: 'moss', goal: streakDaily, visibility: 'public' })
    // October 58.3 km (D13): the 4th 9.6, the 8th 9.0, then this week.
    const RUN = { 21: 11.2, 18: 8.8, [OCT(4)]: 9.6, [OCT(8)]: 9.0, 6: 8.1, 4: 10.2, 2: 9.4, 0: 12.0 }
    const DAYS = 21
    const occurrences = []
    for (let off = DAYS; off >= 0; off--) {
      // Today: Run 07:30, Sleep 07:35 (last night 23:50 to 06:40, 6h 50m), Stretch 07:40.
      const m0 = off === 0 ? 0 : (off * 7) % 15
      const t = (k) => at(now, off, 7, 30 + m0 + k)
      const answered = []
      const skipped = []
      if (RUN[off] != null) {
        r.num(jonas.run, t(0), RUN[off])
        answered.push(jonas.run.uri)
      } else skipped.push(jonas.run.uri)
      const minutes = off === 0 ? 410 : 380 + ((off * 37) % 90)
      const start = off === 0 ? at(now, 1, 23, 50) : at(now, off + 1, 23, 20 + ((off * 13) % 40))
      r.session(jonas.sleep, start, minutes, null, { loggedAt: t(5) })
      answered.push(jonas.sleep.uri)
      r.num(jonas.stretch, t(10), 1)
      answered.push(jonas.stretch.uri)
      occurrences.push({ off, answered, skipped, startedAt: t(-1), finishedAt: t(10) })
    }
    r.single(C.preferences, { showStreak: true, defaultVisibility: 'public' }, at(now, 200, 9))
    r.single(
      C.checkins,
      { checkins: [{ id: 'morning', name: 'Morning', trackers: [jonas.run.uri, jonas.sleep.uri, jonas.stretch.uri], schedule: { kind: 'times', count: 1 } }], updatedAt: iso(at(now, 30, 8)) },
      at(now, 30, 8),
    )
    for (const o of occurrences) {
      const date = dateKey(dayOf(now, o.off))
      r.put(C.checkin, `morning-${date}-1`, {
        $type: C.checkin,
        checkin: 'morning',
        date,
        n: 1,
        answered: o.answered,
        ...(o.skipped.length ? { skipped: o.skipped } : {}),
        startedAt: iso(o.startedAt),
        finishedAt: iso(o.finishedAt),
        createdAt: iso(o.startedAt),
        updatedAt: iso(o.finishedAt),
      })
    }
  }

  // --variant sittings (D-59): what Jonas logged outside his check-in. A yes
  // on Book at 13:43 and the same one again at 14:01 from another app, under a
  // rkey of its own, which is one card at 13:43; and two goes at Guitar that
  // ended at 19:40 and 19:52, a card with a line for each.
  if (sittingsOn) {
    const r = P.jonas
    const book = r.tracker('number', 60, { name: 'Book', icon: '📖', inputMethod: 'toggle', scale: 0, color: 'mustard', goal: streakDaily, visibility: 'public' })
    const first = r.num(book, at(now, 0, 13, 43), 1, { note: 'Light Bringer' })
    const again = at(now, 0, 14, 1)
    if (first) r.put(C.entry, tidAt(again.getTime(), 7), { ...first.value, createdAt: iso(again) })
    const guitar = r.tracker('time', 59, { name: 'Guitar', icon: '🎸', inputMethod: 'clock', categories: ['Songs', 'Scales'], color: 'plum', visibility: 'public' })
    r.session(guitar, at(now, 0, 19, 15), 25, 'Songs')
    r.session(guitar, at(now, 0, 19, 42), 10, 'Scales')
  }

  // --variant publications (D-79): the one Alex writes in that is Jonas's.
  if (publicationsOn) P.jonas.put('site.standard.publication', SHARED_PUBLICATION.split('/').pop(), { $type: 'site.standard.publication', name: 'The allotment', url: 'https://allotment.example.net' })

  // ============================================================ Sam Lee (DD5)
  // 19:15: Reading 1h 10m (18:00 to 19:10), then Water 6 of 8.
  const sam = {}
  {
    const r = P.sam
    sam.reading = r.tracker('time', 160, { name: 'Reading', inputMethod: 'clock', categories: ['Fiction', 'Non-fiction'], color: 'mustard', visibility: 'public' })
    sam.water = r.tracker('number', 158, { name: 'Water', inputMethod: 'counter', unit: 'glasses', scale: 0, color: 'slate', goal: goalDaily(8), visibility: 'public' })
    // Off his profile (unlisted) but enrolled in Autumn kilometres: enrolment
    // is the grant, so his October 22.4 km (D13) still counts on the board.
    sam.run = runTracker(r, 150, { visibility: 'unlisted' })
    // October 22.4 km (D13).
    const RUN = { [OCT(5)]: 5.0, [OCT(10)]: 6.2, 4: 5.6, 1: 5.6 }
    const READING = { 12: 40, 11: 55, 9: 30, 8: 45, 6: 50, 5: 35, 3: 60, 2: 25, 1: 45, 0: 70 }
    const WATER = { 12: 6, 11: 7, 9: 5, 8: 8, 6: 6, 5: 7, 3: 8, 2: 6, 1: 7, 0: 6 }
    // His evening check-in asks Reading and Water (his unlisted Run is
    // logged in the mornings, on its own): today's is DD5's "Evening
    // check-in · 19:15", opened as the 19:10 session stopped.
    const evenings = []
    for (let off = 13; off >= 0; off--) {
      const end = off === 0 ? at(now, 0, 19, 10) : at(now, off, 19, 5 + ((off * 9) % 30))
      const day = { off, answered: [], entries: [], startedAt: end, finishedAt: null, lastAt: null }
      if (RUN[off] != null) r.num(sam.run, at(now, off, 7, 15), RUN[off])
      if (READING[off]) {
        day.finishedAt = end
        const row = r.session(sam.reading, plusMin(end, -READING[off]), READING[off], off % 2 ? 'Non-fiction' : 'Fiction')
        if (row) {
          day.answered.push(sam.reading.uri)
          day.entries.push(row.uri)
          day.lastAt = end
        }
      }
      if (WATER[off] != null) {
        day.finishedAt = plusMin(end, 5)
        if (r.num(sam.water, plusMin(end, 5), WATER[off])) {
          day.answered.push(sam.water.uri)
          day.lastAt = plusMin(end, 5)
        }
      }
      if (day.finishedAt) evenings.push(day)
    }
    eveningCheckins(r, [sam.reading, sam.water], evenings, at(now, 20, 19))
  }

  // ============================================================ Ana Ruiz
  // Run (October 31.0 km) and push-ups; only people she follows can reply.
  const ana = {}
  {
    const r = P.ana
    ana.run = runTracker(r, 130, { goal: goalWeeklySum(300), engagement: 'following' })
    ana.pushups = r.tracker('number', 120, { name: 'Push-ups', inputMethod: 'counter', unit: 'push-ups', scale: 0, color: 'kraft', goal: goalDaily(50), visibility: 'public', engagement: 'following' })
    const RUN = { [OCT(2)]: 7.5, [OCT(7)]: 8.0, 5: 7.0, 1: 8.5 }
    for (const [off, km] of Object.entries(RUN)) r.num(ana.run, at(now, Number(off), 18, 40), km)
    for (let off = 12; off >= 0; off--) if (off % 4 !== 2) r.num(ana.pushups, at(now, off, 8, 15), 30 + ((off * 7) % 25))
  }

  // ============================================================ Tomas Kral
  // Couch to 5k (October 9.8 km) and steps; only his followers can reply.
  const tomas = {}
  {
    const r = P.tomas
    tomas.run = runTracker(r, 60, { description: 'Couch to 5k.', engagement: 'followers' })
    tomas.steps = r.tracker('number', 58, { name: 'Steps', inputMethod: 'counter', unit: 'steps', scale: 0, color: 'slate', goal: goalDaily(8000), visibility: 'public', engagement: 'followers' })
    const RUN = { [OCT(9)]: 3.0, 5: 3.2, 2: 3.6 }
    for (const [off, km] of Object.entries(RUN)) r.num(tomas.run, at(now, Number(off), 18, 5), km)
    for (let off = 9; off >= 0; off--) r.num(tomas.steps, at(now, off, 19, 50), 5200 + ((off * 1373) % 4200))
  }

  // ============================================================ Priya Nair
  // Climbing rows (a dataset) on Mon, Wed, Fri and today, and sleep.
  const priya = {}
  {
    const r = P.priya
    priya.climbing = r.tracker('dataset', 90, {
      name: 'Climbing',
      description: 'Routes at the wall: grade, attempts, sent or not.',
      inputMethod: 'form',
      color: 'plum',
      fields: [
        { key: 'route', label: 'Route', type: 'text', required: true },
        { key: 'grade', label: 'Grade', type: 'choice', vocabulary: ['5', '6a', '6b', '6c', '7a'] },
        { key: 'attempts', label: 'Attempts', type: 'number', scale: 0 },
        { key: 'sent', label: 'Sent', type: 'toggle' },
      ],
      visibility: 'public',
    })
    priya.sleep = r.tracker('time', 85, { name: 'Sleep', inputMethod: 'clock', visibility: 'public' })
    const SESSIONS = {
      6: [['Blue overhang', '6a', 3, 1], ['Corner crack', '6b', 5, 0]],
      4: [['Corner crack', '6b', 2, 1], ['The slab', '5', 1, 1]],
      2: [['Orange roof', '6c', 6, 0], ['Blue overhang', '6a', 1, 1]],
      0: [['Orange roof', '6c', 3, 1], ['Pink arete', '6b', 2, 1]],
    }
    for (const [off, rows] of Object.entries(SESSIONS)) {
      rows.forEach(([route, grade, attempts, sent], i) =>
        r.row(
          priya.climbing,
          at(now, Number(off), 18, 20 + i * 4),
          [{ key: 'route', text: route }, { key: 'grade', choice: grade }, { key: 'attempts', value: attempts }, { key: 'sent', value: sent }],
          i,
        ),
      )
    }
    for (let night = 8; night >= 1; night--) r.session(priya.sleep, at(now, night, 23, 0), 420 + ((night * 23) % 60), null, { loggedAt: at(now, night - 1, 7, 50) })
  }

  // ============================================================ Ben Ortiz
  // Only people he follows can reply, and he doesn't follow Alex, so Alex
  // reads the closed gate on his sessions.
  const ben = {}
  {
    const r = P.ben
    ben.guitar = r.tracker('time', 70, { name: 'Guitar practice', inputMethod: 'clock', categories: ['Scales', 'Songs'], color: 'moss', visibility: 'public', engagement: 'following' })
    for (let off = 10; off >= 0; off--) if (off % 3 !== 1) r.session(ben.guitar, at(now, off, 16, 0), 25 + ((off * 11) % 20), off % 2 ? 'Scales' : 'Songs')
  }

  // ======================================================== Rowan and Imani
  {
    const cycling = P.rowan.tracker('number', 50, { name: 'Cycling', inputMethod: 'value', unit: 'km', scale: 1, color: 'moss', visibility: 'public' })
    for (const off of [6, 4, 1]) P.rowan.num(cycling, at(now, off, 17, 30), 18 + off * 1.5)
    const yoga = P.imani.tracker('number', 40, { name: 'Yoga', inputMethod: 'toggle', scale: 0, color: 'plum', goal: streakDaily, visibility: 'public' })
    for (let off = 6; off >= 0; off--) P.imani.num(yoga, at(now, off, 7, 0), 1)
  }

  // ================================================== profiles and progress
  for (const [k, r] of Object.entries(P)) {
    const n = NAMED[k]
    if (n?.custom) r.single(C.profile, n.custom, at(now, 300, 9))
    r.single(C.progress, { claimedLevel: 99, ...(n?.badge ? { equippedBadge: n.badge } : {}) }, at(now, 300, 9))
  }

  // ===================================================== the follow graph
  // Alex follows Mira, Jonas and Sam (the base fixture's own records).
  // Back the other way: Mira, Jonas, Sam, Ana and Tomas follow Alex.
  const crowd = (i) => byKey.get(`crowd${i}`)
  const followAt = (who, subject, off, h = 21) => P[who].follow(subject, at(now, off, h, 10))
  followAt('mira', me.did, 65)
  followAt('jonas', me.did, 58)
  followAt('sam', me.did, 40)
  followAt('ana', me.did, 3, 21)
  P.tomas.follow(me.did, at(now, 0, 9, 15))
  // Between the friends. Recent, so on Mira's Followers and Following pages
  // (newest first) the people the artboards name come before the crowd.
  followAt('mira', byKey.get('jonas').did, 3)
  followAt('mira', byKey.get('sam').did, 5)
  followAt('mira', byKey.get('ana').did, 8)
  followAt('mira', byKey.get('priya').did, 11)
  followAt('mira', byKey.get('ben').did, 14)
  followAt('jonas', byKey.get('mira').did, 4)
  followAt('jonas', byKey.get('tomas').did, 120)
  followAt('sam', byKey.get('mira').did, 6)
  followAt('ana', byKey.get('mira').did, 9)
  followAt('ana', byKey.get('jonas').did, 230)
  followAt('tomas', byKey.get('jonas').did, 60)
  followAt('priya', byKey.get('mira').did, 12)
  // Mira's 212 followers and 180 following (D15), and Jonas's crowd.
  const crowdRepos = new Map()
  const crowdRepo = (i) => {
    if (!crowdRepos.has(i)) crowdRepos.set(i, repoOf(crowd(i)))
    return crowdRepos.get(i)
  }
  for (let i = 300; i < 507; i++) crowdRepo(i).follow(byKey.get('mira').did, at(now, 2 + (i % 280), 8 + (i % 12), i % 60))
  for (let i = 600; i < 774; i++) P.mira.follow(crowd(i).did, at(now, 2 + (i % 250), 8 + (i % 12), i % 60))
  for (let i = 300; i < 386; i++) crowdRepo(i).follow(byKey.get('jonas').did, at(now, 3 + (i % 200), 9 + (i % 10), i % 60))
  for (let i = 600; i < 651; i++) P.jonas.follow(crowd(i).did, at(now, 3 + (i % 200), 9 + (i % 10), i % 60))

  // ============================================================= challenges
  // Alex's own two (the base fixture's), joined by friends with their trackers.
  const ownChallenge = (name) => (base.snapshot?.challenges || []).find((c) => c.value?.name === name) || null
  const autumn = ownChallenge('Autumn kilometres')
  const readDaily = ownChallenge('Read every day')
  if (autumn) {
    P.jonas.join(autumn.uri, jonas.run, at(now, 17, 18, 30))
    P.mira.join(autumn.uri, mira.run, at(now, 16, 20, 0))
    P.ana.join(autumn.uri, ana.run, at(now, 15, 12, 40))
    P.sam.join(autumn.uri, sam.run, at(now, 14, 7, 50))
    P.tomas.join(autumn.uri, tomas.run, at(now, 10, 19, 5))
  }
  if (readDaily) {
    P.mira.join(readDaily.uri, mira.reading, at(now, 16, 20, 5))
    P.sam.join(readDaily.uri, sam.reading, at(now, 15, 19, 0))
  }
  // The streaks variant's two (D-67): any tracker of theirs says which days were done.
  const move = ownChallenge('Move three days a week')
  const limber = ownChallenge('Three weeks of stretching')
  if (move) {
    P.mira.join(move.uri, mira.run, at(now, 26, 20, 0))
    P.jonas.join(move.uri, jonas.stretch, at(now, 26, 21, 0))
    P.sam.join(move.uri, sam.run, at(now, 25, 7, 50))
    P.ana.join(move.uri, ana.pushups, at(now, 25, 12, 40))
  }
  if (limber) {
    P.jonas.join(limber.uri, jonas.stretch, at(now, 33, 21, 0))
    P.mira.join(limber.uri, mira.meditate, at(now, 33, 20, 0))
  }
  const challenges = []
  // D12, D14: 100 km in November, Ana's, starting on the 1st; 214 in, Jonas among them.
  const november = P.ana.challenge(at(now, 5, 10, 0), {
    name: '100 km in November',
    description: 'Reach 100 km between 1 and 30 November.',
    icon: '🏃',
    substrate: 'number',
    goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 1000 },
    template: { inputMethod: 'value', unit: 'km', scale: 1, color: 'brick' },
    startDate: noon(OCT(32)), // 1 November
    endDate: noon(OCT(61)), // 30 November
    visibility: 'public',
  })
  challenges.push(november)
  P.ana.join(november.uri, ana.run, at(now, 5, 10, 5))
  P.jonas.join(november.uri, jonas.run, at(now, 4, 7, 55))
  // A note someone else left on it (a comment on the challenge, data-map
  // §6.11), so a note's More menu (Report this note, Block Jonas Berg) can be
  // shot. It notifies Ana, not Alex.
  P.jonas.reply(november.uri, 'Canal loop on the 1st, anyone?', at(now, 4, 8, 0))
  // D12: 8 glasses, 30 days, Priya's, running; 1,204 in ("1.2k joined").
  const glasses = P.priya.challenge(at(now, 25, 9, 0), {
    name: '8 glasses, 30 days',
    description: 'Eight glasses of water a day, thirty days running.',
    icon: '💧',
    substrate: 'number',
    goal: { type: 'streak', cadence: { frequency: 'daily' } },
    template: { inputMethod: 'counter', unit: 'glasses', scale: 0, color: 'slate' },
    startDate: noon(OCT(1)),
    endDate: noon(OCT(92)), // 31 December
    visibility: 'public',
  })
  challenges.push(glasses)
  const priyaWater = P.priya.tracker('number', 25, { name: '8 glasses, 30 days', inputMethod: 'counter', unit: 'glasses', scale: 0, color: 'slate', goal: goalDaily(8), visibility: 'public' })
  P.priya.join(glasses.uri, priyaWater, at(now, 25, 9, 5), 'clone')
  // The invite: Jonas's Sunday long runs, invite only and off the broadcast
  // surfaces (unlisted), so it notifies Alex without joining Starting soon.
  const sundays = P.jonas.challenge(at(now, 2, 8, 0), {
    name: 'Sunday long runs',
    description: 'Ten km or more, every Sunday until December.',
    icon: '🏃',
    substrate: 'number',
    goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase' },
    template: { inputMethod: 'value', unit: 'km', scale: 1, color: 'brick' },
    startDate: noon(7),
    endDate: noon(-42),
    allowlist: [byKey.get('jonas').did, me.did, byKey.get('mira').did, byKey.get('sam').did],
    visibility: 'unlisted',
  })
  challenges.push(sundays)
  // The streaks variant's one to join: Sam's, a yes or no, the longest run of months.
  if (move) {
    const pages = P.sam.challenge(at(now, 20, 20, 0), {
      name: 'Ten days a month',
      description: 'Something made, mended or practised.',
      icon: '🛠️',
      substrate: 'number',
      goal: { type: 'streak', cadence: { frequency: 'monthly', timesPerPeriod: 10 } },
      winBy: 'run',
      template: { inputMethod: 'toggle', scale: 0, color: 'plum' },
      startDate: noon(OCT(1)),
      endDate: noon(OCT(92)), // 31 December
      visibility: 'public',
    })
    challenges.push(pages)
    P.sam.join(pages.uri, sam.reading, at(now, 20, 20, 5))
    P.mira.join(pages.uri, mira.reading, at(now, 18, 20, 5))
  }
  P.jonas.join(sundays.uri, jonas.run, at(now, 2, 8, 1))
  P.mira.join(sundays.uri, mira.run, at(now, 2, 12, 30))
  P.sam.join(sundays.uri, sam.run, at(now, 1, 9, 10))
  // The crowd joins with copies of the template (unlisted, so they never
  // crowd Discover).
  const cloneJoin = (i, ch, off) => {
    const r = crowdRepo(i)
    const t = r.tracker('number', off, { name: ch.value.name, ...ch.value.template, visibility: 'unlisted' })
    r.join(ch.uri, t, at(now, off, 9 + (i % 12), i % 60), 'clone')
  }
  for (let i = 0; i < 1203; i++) cloneJoin(i, glasses, 1 + (i % 24))
  for (let i = 0; i < 212; i++) cloneJoin(i, november, 1 + (i % 4))
  // --community (D-81): the app's own account's challenges, which aren't in
  // `challenges` (Starting soon leaves that account out), and who is in them.
  const friends = { mira, jonas, sam, ana, tomas }
  for (const c of opts.community?.rows || []) {
    const host = (repos[opts.community.owner] ||= {})
    // The sample account's own (--community host) are in its repo already.
    if (opts.community.owner !== base.did) (host[C.challenge] ||= []).push({ uri: c.uri, cid: fakeCid(c.uri), value: c.value })
    const who = COMMUNITY_PEOPLE[c.id]
    for (const [key, name, off] of who.friends) P[key].join(c.uri, friends[key][name], at(now, off, 8, 10))
    for (let i = 0; i < who.strangers; i++) {
      const r = crowdRepo(i)
      const off = Math.max(1, who.since - (i < 6 ? 0 : i % (who.since + 1)))
      const t = r.tracker(c.value.substrate, off, { name: c.value.name, ...c.value.template, visibility: 'unlisted' })
      r.join(c.uri, t, at(now, off, 9 + (i % 12), i % 60), 'clone')
      const days = who.logs?.days[i] || 0
      for (let d = 0; d < days; d++) r.num(t, at(now, who.logs.from - d, 19, 5 + i), who.logs.value?.[i] ?? 1)
    }
  }

  // ====================================================== likes and replies
  const today = (h, m) => at(now, 0, h, m)
  const firstOn = (t, off) => (P[t.owner]?.records[C.entry] || []).find((e) => e.value.tracker === t.uri && e.value.date === dateKey(dayOf(now, off)))
  for (const [k, list] of Object.entries({ mira, jonas, sam, ana, tomas, priya, ben })) for (const t of Object.values(list)) t.owner = k
  // Alex's own additions (`own`): kept apart from base.records, which other
  // callers share, and merged into Alex's repo below.
  const own = []
  const ownPut = (collection, rkey, value) => {
    if (isFuture(value)) return null
    own.push({ collection, rkey, value })
    return { uri: `at://${me.did}/${collection}/${rkey}` }
  }
  const ownLike = (subject, when) =>
    ownPut(C.like, deterministicRkey(`${me.did}|${subject}`), {
      $type: C.like,
      subject,
      subjectDid: subject.split('/')[2],
      subjectCollection: subject.split('/')[3],
      createdAt: iso(when),
    })

  // D11, DD5: Mira's card hangs off her first answer (Run): 3 likes (Jonas,
  // Sam, and Alex, so the heart is filled) and Sam's reply. Each hangs off
  // the entry only once the entry exists (an early --now has none of it).
  const miraRun = firstOn(mira.run, 0)
  const alexLike = miraRun ? ownLike(miraRun.uri, today(20, 15)) : null
  if (miraRun) {
    P.jonas.like(miraRun.uri, today(20, 14))
    P.sam.like(miraRun.uri, today(20, 16))
    P.sam.reply(miraRun.uri, 'Dry at last. Same loop tomorrow?', today(20, 17))
  }
  // Earlier in the week.
  const hang = (entry, fn) => entry && fn(entry.uri)
  hang(firstOn(mira.run, 2), (u) => {
    P.jonas.like(u, at(now, 2, 21, 0))
    P.ana.like(u, at(now, 2, 21, 30))
    P.jonas.reply(u, 'That pace on a Friday. Who are you?', at(now, 2, 21, 2))
  })
  hang(firstOn(sam.reading, 3), (u) => P.mira.like(u, at(now, 3, 21, 15)))
  hang(firstOn(jonas.run, 4), (u) => P.mira.like(u, at(now, 4, 8, 20)))
  hang(firstOn(priya.climbing, 2), (u) => {
    P.mira.like(u, at(now, 2, 19, 40))
    P.priya.reply(u, 'Next week, the roof.', at(now, 2, 19, 45))
  })

  // ============================================== HIDDEN: blocks, both ways
  // blocked-one: Alex blocked them (the base fixture's block record). They
  // log in public tonight, like and reply to Mira's lead and follow Alex.
  // Alex must see none of it: not the entry (All), not the like (Mira's card
  // still reads 3) or the reply (still 1), not the follow notification.
  {
    const r = repoOf(byKey.get('blocked-one'))
    const plunge = r.tracker('number', 40, { name: 'Cold plunges', inputMethod: 'toggle', scale: 0, color: 'slate', visibility: 'public' })
    for (const off of [3, 1, 0]) r.num(plunge, at(now, off, 19, 45), 1)
    if (miraRun) {
      r.like(miraRun.uri, today(20, 13))
      r.reply(miraRun.uri, 'Saw you on the canal.', today(20, 18))
    }
    r.follow(me.did, at(now, 1, 22, 0))
  }
  // A crowd account that blocked Alex and logs in public: an incoming block
  // hides them from Alex just the same.
  {
    const r = repoOf(crowd(1299))
    const walks = r.tracker('number', 30, { name: 'Night walks', inputMethod: 'value', unit: 'km', scale: 1, color: 'kraft', visibility: 'public' })
    for (const off of [2, 0]) r.num(walks, at(now, off, 19, 50), 3.2 + off)
    r.block(me.did, at(now, 20, 10))
  }

  // On Alex's own public entries, so You, Notifications and Alex's own
  // threads have something in them.
  const alexEntry = (trackerName, off, latest = false) => {
    const t = (base.snapshot?.trackers || []).find((x) => x.value?.name === trackerName)
    const list = (t && base.snapshot.entriesByTracker?.[t.uri]) || []
    const day = list.filter((e) => e.value?.date === dateKey(dayOf(now, off)))
    return (latest ? day[day.length - 1] : day[0]) || null
  }
  const alexRunThu = alexEntry('Run', 3)
  if (alexRunThu) {
    P.mira.like(alexRunThu.uri, at(now, 3, 21, 40))
    P.sam.like(alexRunThu.uri, at(now, 3, 22, 5))
    P.sam.reply(alexRunThu.uri, 'Hill repeats on a Thursday? Brave.', at(now, 3, 22, 6))
    P.jonas.like(alexRunThu.uri, at(now, 2, 7, 50))
  }
  const alexGardenThu = alexEntry('Garden log', 3)
  if (alexGardenThu) P.mira.like(alexGardenThu.uri, at(now, 2, 12, 10))
  const alexRunSat = alexEntry('Run', 1)
  if (alexRunSat) {
    P.mira.like(alexRunSat.uri, at(now, 1, 21, 30))
    P.mira.reply(alexRunSat.uri, 'Nice and steady.', at(now, 1, 21, 31))
  }
  const alexReading = alexEntry('Reading', 0, true)
  if (alexReading) {
    P.sam.like(alexReading.uri, today(19, 20))
    P.mira.reply(alexReading.uri, 'What are you reading?', today(20, 15))
  }

  // ========================================================= referrals
  // Mira brought in Priya, Ben and three more; Jonas brought Tomas and Ana.
  const referral = (r, referrer, off) => r.single(C.referral, { referrer, via: 'link' }, at(now, off, 12))
  referral(P.priya, byKey.get('mira').did, 200)
  referral(P.ben, byKey.get('mira').did, 150)
  referral(P.tomas, byKey.get('jonas').did, 80)
  referral(P.ana, byKey.get('jonas').did, 90)
  for (const i of [1100, 1101, 1102]) referral(crowdRepo(i), byKey.get('mira').did, 40 + (i % 7))
  // --referrals <n>: n crowd accounts (1150 on, past every other crowd use
  // but the challenge fields) joined through Alex's link, days back, so the
  // invites page's count and the ladder's reached steps can be shot. Each is
  // 100 XP in the levels view, as sql/018 counts it.
  for (let k = 0; k < (Number(opts.referrals) || 0); k++) referral(crowdRepo(1150 + k), me.did, 3 + (k % 40))

  // ================================================= Track this too copies
  // Who saved whose tracker (the discovery view's save_count counts these).
  const SAVES = [
    [mira.run, 23],
    [mira.garden, 9],
    [mira.reading, 14],
    [jonas.run, 31],
    [jonas.sleep, 12],
    [priya.climbing, 18],
    [ben.guitar, 7],
    [ana.pushups, 4],
    [sam.reading, 6],
    [tomas.steps, 2],
  ]
  let saver = 900
  for (const [t, n] of SAVES) {
    for (let k = 0; k < n; k++) {
      const r = crowdRepo(saver++)
      const { $type, createdAt, updatedAt, ...rest } = t.value // eslint-disable-line no-unused-vars
      r.tracker(t.substrate, 1 + (saver % 60), { ...rest, visibility: 'unlisted', source: { uri: t.uri, did: t.uri.split('/')[2] } })
    }
  }

  // ========================================================= supporters
  // Priya carries the badge (no artboard draws her head); D15 draws Mira's
  // head without one, so she isn't a supporter.
  const supporters = [
    { did: byKey.get('priya').did, handle: byKey.get('priya').handle, status: 'active', tier: 'yearly', source: 'stripe', created_at: iso(at(now, 200, 12)), updated_at: iso(at(now, 200, 12)) },
    { did: byKey.get('jonas').did, handle: byKey.get('jonas').handle, status: 'canceled', tier: 'monthly', source: 'stripe', created_at: iso(at(now, 300, 12)), updated_at: iso(at(now, 100, 12)) },
  ]
  if (opts.stripe && !['off', 'configured', 'ended', 'anisota-ended'].includes(opts.stripe)) supporters.push({ did: me.did, handle: me.handle, status: 'active', tier: 'monthly', source: 'stripe', created_at: iso(at(now, 10, 12)), updated_at: iso(at(now, 10, 12)) })

  // ====================================== Alex's Bluesky follows (DD5's rail)
  // "You follow them on Bluesky": Priya ("Tracks climbing, sleep") and Ben
  // ("Tracks guitar practice"), people Alex follows on Bluesky but not here.
  // app.bsky.graph.follow records in Alex's repo (socialNet.mjs answers
  // app.bsky.graph.getFollows from them); the consumer reads them only for an
  // account that counts them here (D-36: the `bluesky` variant, which adds a
  // follow of someone who isn't here, and blocks of Tomas and of another).
  // The connected variant already follows everyone on Bluesky: no doubles.
  // The no-follows variant follows only Greta there, who isn't here (D-56).
  const BSKY_FOLLOW = 'app.bsky.graph.follow'
  const variants = String(base.variant || '').split(',').map((v) => v.trim())
  const bskyFollowed = new Set((base.records[BSKY_FOLLOW] || []).map((r) => r.value?.subject))
  ;(variants.includes('no-follows')
    ? []
    : [
        ['priya', 120],
        ['ben', 95],
      ]
  ).forEach(([k, off], i) => {
    const subject = byKey.get(k).did
    if (bskyFollowed.has(subject)) return
    const when = at(now, off, 21, 5)
    ownPut(BSKY_FOLLOW, tidAt(when.getTime(), 900 + i), { $type: BSKY_FOLLOW, subject, createdAt: iso(when) })
  })
  if (variants.includes('no-follows') && !variants.includes('bluesky') && !bskyFollowed.has(ELSEWHERE.did)) {
    const when = at(now, 130, 21, 30)
    ownPut(BSKY_FOLLOW, tidAt(when.getTime(), 910), { $type: BSKY_FOLLOW, subject: ELSEWHERE.did, createdAt: iso(when) })
  }
  if (variants.includes('bluesky')) {
    const BSKY_BLOCK = 'app.bsky.graph.block'
    ;[
      [BSKY_FOLLOW, ELSEWHERE.did, 130],
      [BSKY_BLOCK, byKey.get('tomas').did, 80],
      [BSKY_BLOCK, 'did:plc:preview8elsewhere8two', 75],
    ].forEach(([nsid, subject, off], i) => {
      const when = at(now, off, 21, 30)
      ownPut(nsid, tidAt(when.getTime(), 910 + i), { $type: nsid, subject, createdAt: iso(when) })
    })
  }

  // ============================================ measured (P8.1, D-24, D-25)
  // A base fixture built with the `measured` variant has Run, Weight and
  // Autumn kilometres in base units; everyone else's km follows, or sql/025's
  // rule (a tracker counts only toward a challenge of its own dimension)
  // would drop the friends' free-text runs from the measured standings. The
  // friends' runs, Rowan's Cycling, Night walks, the crowd's clones and
  // saves with their entries, and the km challenges (November, Sundays);
  // names, descriptions, notes and replies as written. Alex's repo is the
  // base fixture's, already converted.
  const measured = String(base.variant || '').split(',').map((s) => s.trim()).includes('measured')
  if (measured) toMeasured(Object.entries(repos).filter(([d]) => d !== base.did).map(([, r]) => r))

  // Alex's repo as the AppView and the other hosts see it: the base records
  // plus `own` (a copy: base.records itself is left alone).
  const mine = { ...base.records }
  for (const o of own) mine[o.collection] = [...(mine[o.collection] || []), { uri: `at://${me.did}/${o.collection}/${o.rkey}`, cid: fakeCid(`${me.did}/${o.collection}/${o.rkey}`), value: o.value }]
  repos[base.did] = mine
  const ownLikes = own.filter((o) => o.collection === C.like).map((o) => ({ uri: `at://${me.did}/${o.collection}/${o.rkey}`, cid: fakeCid(`${me.did}/${o.collection}/${o.rkey}`), rkey: o.rkey, value: o.value }))
  const snapshot = base.snapshot ? { ...base.snapshot, likes: [...ownLikes, ...(base.snapshot.likes || [])] } : base.snapshot

  return {
    did: base.did,
    now: iso(now),
    directory,
    byKey,
    repos,
    own,
    snapshot,
    levelsExempt: new Set(alexLike ? [alexLike.uri] : []),
    supporters,
    challenges,
    // Whoever has records here and isn't one of the people: the app's own account.
    names: opts.community?.owner && opts.community.owner !== base.did ? { [opts.community.owner]: 'ethogram.app' } : {},
    notifSeen: at(now, 1, 21, 0).getTime(),
  }
}

// ---------------------------------------------------------------- targeting

const PUBLIC_URI = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/

/** A person's entries, oldest first by (date, createdAt). */
function entriesOf(social, did) {
  const rows = [...(social.repos[did]?.[C.entry] || [])]
  return rows.sort((a, b) => String(a.value.date).localeCompare(String(b.value.date)) || String(a.value.createdAt).localeCompare(String(b.value.createdAt)))
}

function trackersOf(social, did) {
  const out = []
  for (const [collection, rows] of Object.entries(social.repos[did] || {})) {
    if (!collection.startsWith(`${NS}.`) || !['number', 'time', 'list', 'dataset', 'game', 'project'].includes(collection.slice(NS.length + 1))) continue
    for (const r of rows) if (r.value?.name) out.push(r)
  }
  return out
}

/**
 * The first entry of someone's newest card, the one its likes and replies
 * hang off (utils/friendsFeed.js#clusterItems: one card per person for the
 * entries of one day, each logged within 15 minutes of the one before).
 */
function leadOfNewestCard(list) {
  const t = (e) => Date.parse(e.value.createdAt)
  const sorted = [...list].sort((a, b) => t(a) - t(b))
  let i = sorted.length - 1
  while (i > 0 && sorted[i - 1].value.date === sorted[i].value.date && t(sorted[i]) - t(sorted[i - 1]) <= 15 * 60000) i--
  return sorted[i]
}

/**
 * A target shortcut that names someone (with --social or --logged-out), or
 * null when it doesn't: `activity:Mira` (their newest entry) and
 * `activity:Mira/Run` (their newest on that tracker), `activity-link:` the
 * same at the entry's record permalink, `detail:Mira/Run` (their tracker's
 * page; `history:`, `log:` and `settings:Mira/Run[/<section>]` its
 * sub-pages), `person:Rowan[/<tab>]` (anyone in the directory),
 * `challenge:<Name>` for a challenge someone else made ("100 km in
 * November") and `challenge-link:<Name>` its record permalink, the address
 * its share links named until 2027-01-01.
 */
export function socialPath(head, arg, social) {
  if (!social) return null
  const [label, ...rest] = arg.split('/')
  const tail = rest.join('/')
  const person = findPerson(social.directory, label)
  const byName = (list, name, what) => {
    const hit = list.find((x) => lower(x.value?.name) === lower(name))
    if (!hit) throw new Error(`${person.displayName} has no ${what} named "${name}". Have: ${list.map((x) => x.value?.name).join(', ')}`)
    return hit
  }
  // A public record's permalink (app/nav.js#trackerPath's shape).
  const permalink = (uri, suffix = '') => {
    const m = PUBLIC_URI.exec(uri)
    return `/profile/${m[1]}/${m[2]}/${m[3]}${suffix ? `/${suffix}` : ''}`
  }
  if (head === 'challenge' || head === 'challenge-link') {
    const c = social.challenges.find((x) => lower(x.value?.name) === lower(arg))
    if (!c) return null
    return head === 'challenge' ? `/challenge/${c.did}/${c.rkey}` : permalink(c.uri)
  }
  if (!person) return null
  if (head === 'person') return `/profile/${person.did}${tail ? `/${tail}` : ''}`
  if (head === 'activity' || head === 'activity-link') {
    let list = entriesOf(social, person.did)
    if (tail) {
      const t = byName(trackersOf(social, person.did), tail, 'tracker')
      list = list.filter((e) => e.value.tracker === t.uri)
    }
    // Without a tracker: the newest card the feed draws, so public entries only.
    else list = list.filter((e) => e.value.visibility === 'public')
    if (!list.length) throw new Error(`${person.displayName || person.handle} has no entries${tail ? ` on ${tail}` : ''}`)
    const e = tail ? list[list.length - 1] : leadOfNewestCard(list)
    return head === 'activity' ? `/activity/${person.did}/${e.uri.split('/').pop()}` : permalink(e.uri)
  }
  const sub = { detail: '', tracker: '', history: 'history', log: 'log', settings: 'edit' }
  if (Object.hasOwn(sub, head) && tail) {
    // settings:Mira/Run/goal: the tracker is the first part, the section the rest.
    const [name, ...section] = head === 'settings' ? tail.split('/') : [tail]
    const t = byName(trackersOf(social, person.did), name, 'tracker')
    return permalink(t.uri, [sub[head], ...section].filter(Boolean).join('/'))
  }
  return null
}

/**
 * rkey -> { kind, name, collection } for the social records, so a file name
 * says "run", not "3m2k…" (the collection: shoot.mjs#nameForPath names an
 * address under another collection by its nsid instead).
 */
export function socialNames(social) {
  const names = new Map()
  const collectionOf = (uri) => uri.split('/').at(-2)
  for (const p of social.directory.values()) {
    if (p.crowd || p.you) continue
    const trackers = new Map(trackersOf(social, p.did).map((t) => [t.uri, t.value.name]))
    for (const [uri, name] of trackers) names.set(uri.split('/').pop(), { kind: 'tracker', name, collection: collectionOf(uri) })
    for (const e of social.repos[p.did]?.[C.entry] || []) names.set(e.uri.split('/').pop(), { kind: 'entry', name: `${trackers.get(e.value.tracker) || 'entry'} ${e.value.date}`, collection: C.entry })
  }
  for (const c of social.challenges) names.set(c.rkey, { kind: 'challenge', name: c.value.name, collection: collectionOf(c.uri) })
  return names
}
