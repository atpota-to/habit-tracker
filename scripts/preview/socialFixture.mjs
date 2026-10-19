// The social fixture for `shoot.mjs --social`: the people around Alex Rivera
// in the Concept D artboards (D1, D11, DD5, D12, D13, D14, D15), their own
// public repos, and what the AppView would hold once the jetstream consumer
// has indexed them (appview.mjs does the indexing, with the consumer's own
// registry). Dated RELATIVE to `now`, like fixture.mjs, and deterministic:
// the same base fixture and `now` give byte-identical output.
//
// Kept apart from fixture.mjs so the default harness, and every check script
// that imports the default fixture, stays exactly as it was: nothing here
// runs unless --social (or --referral, for the people directory alone) is on.
//
// What it holds (the artboards' figures, at the artboards' moment):
//   Mira Okafor   evening check-in 20:12 today: Run 8.4 km ("Canal loop,
//                 finally dry."), Water 8 of 8, Meditate, Reading 40m; 3 likes
//                 and Sam's reply on it; Level 14 Dedicated, 212 followers,
//                 180 following; this week Run 32.1 km, Reading 5h 05m, the
//                 garden note "Picked chard. Last of the tomatoes are on the sill."
//   Sam Lee       19:15: Reading 1h 10m, Water 6 of 8
//   Jonas Berg    morning check-in 07:40: Run 12.0 km, Sleep 6h 50m, Stretch;
//                 shows his check-in streak on his profile
//   Autumn kilometres (Alex's): Jonas 58.3, Mira 52.0, Alex 47.6, Ana 31.0,
//                 Sam 22.4, Tomas 9.8; Read every day: Mira and Sam joined
//   Starting soon: 100 km in November (Ana's, 214 in, Jonas among them) and
//                 8 glasses, 30 days (Priya's, 1,204 in)
//   An invite:    Jonas's Sunday long runs (invite only, off the broadcast
//                 surfaces), with Alex, Mira and Sam on its list
// plus Ana Ruiz, Tomas Kral, Priya Nair (climbing rows, a dataset), Ben Ortiz
// (guitar sessions), the two group members Rowan and Imani, and a crowd of
// generated accounts behind the big counts (followers, "214 joined").
//
// Nobody here is blocked, and Alex's own repo is untouched: the likes and
// replies on Alex's entries are other people's records, so Alex's derived XP
// (4160, D16) stays what the default fixture gives, and the AppView's level
// for Alex is computed from Alex's indexed rows (appview.mjs), which matches.

import {
  C,
  FRIENDS,
  NS,
  SPACE_MEMBERS,
  at,
  dateKey,
  dayOf,
  deterministicEntryRkey,
  deterministicRkey,
  fakeCid,
  plusMin,
  tidAt,
} from './fixture.mjs'

/** The fake PDS every person's DID document points at (socialNet.mjs serves it). */
export const SOCIAL_PDS = 'https://pds.preview.test'

// ------------------------------------------------------------------ the people

// The named people: the artboards' (FRIENDS in fixture.mjs, with the same
// DIDs and handles) and the two group members from the space fixture. `xp`
// is their level in the AppView (their history reaches back further than the
// fixture's fortnight); `bio` is their Bluesky bio; `custom` their own
// to.atpota.tracker.profile record when they wrote one.
const NAMED = {
  mira: {
    xp: 9620, // Level 14 Dedicated (D15)
    badge: 'onFire',
    bio: 'Runner. Gardener. Reader.',
    custom: { displayName: 'Mira Okafor', description: 'Runner, slow gardener, reads on the bus.' },
  },
  jonas: {
    xp: 12480, // Level 16 Relentless
    badge: 'centurion',
    bio: 'Long runs on Sundays.',
    custom: { displayName: 'Jonas Berg', description: 'Up before the sun. Long runs on Sundays.' },
  },
  sam: { xp: 2450, badge: '', bio: 'Reading more, scrolling less.' }, // Level 7 Committed
  ana: { xp: 5940, badge: 'dedicated', bio: 'Trail runs and terrible puns.' }, // Level 11 Dedicated
  tomas: { xp: 780, badge: '', bio: 'Couch to 5k, slowly.' }, // Level 4 Habitual
  priya: { xp: 7100, badge: 'connected', bio: 'Bouldering three nights a week.' }, // Level 12 Dedicated
  ben: { xp: 1240, badge: '', bio: 'Learning guitar at 40.' }, // Level 5 Habitual
  rowan: { xp: 3150, badge: '', bio: 'Morning runs with the crew.' }, // Level 8 Committed
  imani: { xp: 1720, badge: '', bio: 'Yoga, mostly.' }, // Level 6 Committed
}

const FIRST = ['Ada', 'Bea', 'Cal', 'Dev', 'Eli', 'Fay', 'Gus', 'Hana', 'Ivo', 'Jade', 'Kit', 'Lena', 'Milo', 'Nia', 'Otto', 'Pia', 'Quin', 'Rhea', 'Sol', 'Tara', 'Uma', 'Vik', 'Wren', 'Xan', 'Yara', 'Zed', 'Abe', 'Bo', 'Cleo', 'Dara', 'Esme', 'Finn', 'Gia', 'Hal', 'Iris', 'Jun', 'Kai', 'Lia', 'Max', 'Noor']
const LAST = ['Abbott', 'Bauer', 'Chen', 'Diaz', 'Evans', 'Fischer', 'Garcia', 'Hughes', 'Ito', 'Jensen', 'Kowalski', 'Lopez', 'Moreau', 'Nakamura', 'Owens', 'Patel', 'Quinn', 'Rossi', 'Silva', 'Tanaka', 'Ueda', 'Vance', 'Weber', 'Xu', 'Young', 'Zhou', 'Adler', 'Brooks', 'Costa', 'Duarte', 'Engel', 'Ferreira', 'Gray', 'Holm', 'Ibarra']

/** How many generated accounts stand behind the big counts. */
export const CROWD_SIZE = 1300

/** The i-th generated account: `{ key, did, handle, displayName, crowd: true }`. */
export function crowdPerson(i) {
  const first = FIRST[i % FIRST.length]
  const last = LAST[Math.floor(i / FIRST.length) % LAST.length]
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
 * the named people and the crowd. Each: `{ key, did, handle, displayName,
 * description, xp?, badge? }`. `bskyBio` is Alex's Bluesky bio (only with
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
  for (let i = 0; i < CROWD_SIZE; i++) add({ ...crowdPerson(i), description: '' })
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
 */
export function referrerRef(value, base) {
  const p = findPerson(buildDirectory(base), value)
  if (!p) {
    const have = [...buildDirectory(base).values()].filter((x) => !x.crowd && !x.you).map((x) => x.key)
    throw new Error(`--referral ${value}: not one of the fixture people (${have.join(', ')}; a name, handle or DID works too)`)
  }
  return String(value).startsWith('did:') ? p.did : p.handle
}

// ----------------------------------------------------------------- the repos

/**
 * The social fixture around a base fixture (fixture.mjs#buildFixture output).
 *
 * Returns `{ did, now, directory, repos, supporters, notifSeen, challenges,
 * byKey }`:
 *   - `repos`: `{ [did]: { [collection]: [{ uri, cid, value }] } }`, every
 *     person's public repo (Alex's is the base fixture's own `records`), the
 *     one source both the fake PDS (socialNet.mjs) and the fake AppView
 *     (appview.mjs) read, so the two always agree;
 *   - `supporters`: rows of `trackerapp_supporters` (Stripe-fed, not a PDS
 *     record): Mira and Priya, and Alex too with `stripe: 'supporter'`;
 *   - `notifSeen`: the read mark to seed (`tracker-notif-seen-<did>`):
 *     yesterday 21:00, so the evening's and today's notifications are new;
 *   - `challenges`: the other people's challenges `[{ uri, did, rkey, value }]`.
 *
 * `opts`: `{ stripe, bskyBio }`.
 */
export function buildSocialFixture(base, now, opts = {}) {
  const iso = (d) => new Date(d).toISOString()
  const directory = buildDirectory(base, { bskyBio: opts.bskyBio || '' })
  const byKey = new Map([...directory.values()].map((p) => [p.key, p]))
  const me = byKey.get('you')
  const repos = { [base.did]: base.records }

  // ---- a person's repo, with the record builders the app's store uses ----
  function repoOf(person) {
    const did = person.did
    const records = (repos[did] ||= {})
    let seq = 0
    const put = (collection, rkey, value) => {
      const row = { uri: `at://${did}/${collection}/${rkey}`, cid: fakeCid(`${did}/${collection}/${rkey}`), value }
      ;(records[collection] ||= []).push(row)
      return row
    }
    const r = { person, did, records, put }
    r.tracker = (substrate, createdOff, value) => {
      const created = at(now, createdOff, 9)
      const rkey = tidAt(created.getTime(), seq++)
      const row = put(C[substrate], rkey, { $type: C[substrate], ...value, createdAt: iso(created), updatedAt: iso(created) })
      return { substrate, uri: row.uri, rkey, value: row.value }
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
      const row = put(C.challenge, rkey, { $type: C.challenge, ...value, createdAt: iso(createdAt), updatedAt: iso(createdAt) })
      return { uri: row.uri, did, rkey, value: row.value }
    }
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
  const noon = (off) => iso(at(now, off, 12))
  const goalWeeklySum = (target) => ({ type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: target, period: 'week', scope: 'current', cadence: { frequency: 'weekly' } })
  const goalDaily = (target) => ({ type: 'reach', basis: 'value', aggregation: 'latest', direction: 'increase', targetValue: target, cadence: { frequency: 'daily' } })
  const streakDaily = { type: 'streak', cadence: { frequency: 'daily' } }
  const runTracker = (r, off, extra = {}) =>
    r.tracker('number', off, { name: 'Run', prompt: 'How far did you run?', inputMethod: 'value', unit: 'km', scale: 1, color: 'brick', visibility: 'public', ...extra })

  // ======================================================== Mira Okafor (D15)
  // Evening check-ins at about eight: Run, Water, Meditate, a garden note,
  // Reading. This week Run 32.1 km, Reading 5h 05m; October Run 52.0 km.
  const mira = {}
  {
    const r = P.mira
    // D15's tiles are newest first: Run, Garden log, Sleep, Reading, then the two older ones.
    mira.run = runTracker(r, 100, { goal: goalWeeklySum(250) })
    mira.garden = r.tracker('list', 105, { name: 'Garden log', description: 'Two beds and a lot of hope.', inputMethod: 'note', color: 'mustard', visibility: 'public' })
    // Eight hours a night on average: D15's "7h 20m average this week".
    mira.sleep = r.tracker('time', 110, { name: 'Sleep', inputMethod: 'clock', goal: { type: 'reach', basis: 'value', aggregation: 'mean', direction: 'increase', targetValue: 28800, cadence: { frequency: 'daily' } }, visibility: 'public' })
    mira.reading = r.tracker('time', 115, { name: 'Reading', description: 'On the bus, both ways.', inputMethod: 'clock', categories: ['Fiction', 'Non-fiction'], color: 'plum', visibility: 'public' })
    mira.water = r.tracker('number', 140, { name: 'Water', inputMethod: 'counter', unit: 'glasses', scale: 0, color: 'slate', goal: goalDaily(8), visibility: 'public' })
    mira.meditate = r.tracker('number', 150, { name: 'Meditate', inputMethod: 'toggle', scale: 0, color: 'moss', goal: streakDaily, visibility: 'public' })

    const RUN = { [OCT(3)]: 6.5, [OCT(6)]: 7.0, [OCT(9)]: 6.4, 6: 6.2, 4: 7.8, 2: 9.7, 0: 8.4 }
    const RUN_NOTES = { 0: 'Canal loop, finally dry.', 2: 'Long one. Legs fine, lungs not.' }
    const WATER = { 13: 7, 12: 8, 11: 6, 10: 8, 9: 8, 8: 7, 7: 8, 6: 7, 5: 8, 4: 8, 3: 6, 2: 8, 1: 7, 0: 8 }
    const READING = { 13: 35, 12: 50, 11: 40, 10: 30, 9: 45, 8: 55, 7: 40, 6: 45, 5: 50, 4: 40, 3: 60, 2: 30, 1: 40, 0: 40 }
    const GARDEN = {
      9: 'Sowed green manure in the empty beds.',
      5: 'Lifted the last leeks.',
      3: 'Netted the brassicas against the pigeons.',
      1: 'Picked chard. Last of the tomatoes are on the sill.',
    }
    for (let off = 15; off >= 0; off--) {
      // Today is D11 to the minute: Run 20:06, Water 20:08, Meditate 20:10,
      // Reading 19:32 to 20:12. Other evenings drift a little.
      const m0 = off === 0 ? 4 : (off * 7) % 25
      const t = (k) => at(now, off, 20, m0 + k)
      if (RUN[off] != null) r.num(mira.run, t(2), RUN[off], { note: RUN_NOTES[off] })
      if (WATER[off] != null) r.num(mira.water, t(4), WATER[off])
      if (off <= 13) r.num(mira.meditate, t(6), 1)
      if (GARDEN[off]) r.note(mira.garden, t(7), GARDEN[off])
      if (READING[off]) r.session(mira.reading, plusMin(t(8), -READING[off]), READING[off], off % 3 ? 'Fiction' : 'Non-fiction')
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

  // ============================================================ Sam Lee (DD5)
  // 19:15: Reading 1h 10m (18:00 to 19:10), then Water 6 of 8.
  const sam = {}
  {
    const r = P.sam
    sam.reading = r.tracker('time', 160, { name: 'Reading', inputMethod: 'clock', categories: ['Fiction', 'Non-fiction'], color: 'mustard', visibility: 'public' })
    sam.water = r.tracker('number', 158, { name: 'Water', inputMethod: 'counter', unit: 'glasses', scale: 0, color: 'slate', goal: goalDaily(8), visibility: 'public' })
    sam.run = runTracker(r, 150)
    // October 22.4 km (D13).
    const RUN = { [OCT(5)]: 5.0, [OCT(10)]: 6.2, 4: 5.6, 1: 5.6 }
    const READING = { 12: 40, 11: 55, 9: 30, 8: 45, 6: 50, 5: 35, 3: 60, 2: 25, 1: 45, 0: 70 }
    const WATER = { 12: 6, 11: 7, 9: 5, 8: 8, 6: 6, 5: 7, 3: 8, 2: 6, 1: 7, 0: 6 }
    for (let off = 13; off >= 0; off--) {
      const end = off === 0 ? at(now, 0, 19, 10) : at(now, off, 19, 5 + ((off * 9) % 30))
      if (RUN[off] != null) r.num(sam.run, at(now, off, 7, 15), RUN[off])
      if (READING[off]) r.session(sam.reading, plusMin(end, -READING[off]), READING[off], off % 2 ? 'Non-fiction' : 'Fiction')
      if (WATER[off] != null) r.num(sam.water, plusMin(end, 5), WATER[off])
    }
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
  const ben = {}
  {
    const r = P.ben
    ben.guitar = r.tracker('time', 70, { name: 'Guitar practice', inputMethod: 'clock', categories: ['Scales', 'Songs'], color: 'moss', visibility: 'public' })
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
  // Between the friends.
  followAt('mira', byKey.get('jonas').did, 300)
  followAt('mira', byKey.get('sam').did, 290)
  followAt('mira', byKey.get('ana').did, 280)
  followAt('mira', byKey.get('priya').did, 270)
  followAt('mira', byKey.get('ben').did, 260)
  followAt('jonas', byKey.get('mira').did, 299)
  followAt('jonas', byKey.get('tomas').did, 120)
  followAt('sam', byKey.get('mira').did, 250)
  followAt('ana', byKey.get('mira').did, 240)
  followAt('ana', byKey.get('jonas').did, 230)
  followAt('tomas', byKey.get('jonas').did, 60)
  followAt('priya', byKey.get('mira').did, 220)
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
  const own = (name) => (base.snapshot?.challenges || []).find((c) => c.value?.name === name) || null
  const autumn = own('Autumn kilometres')
  const readDaily = own('Read every day')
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

  // ====================================================== likes and replies
  const today = (h, m) => at(now, 0, h, m)
  const firstOn = (t, off) => (P[t.owner]?.records[C.entry] || []).find((e) => e.value.tracker === t.uri && e.value.date === dateKey(dayOf(now, off)))
  for (const [k, list] of Object.entries({ mira, jonas, sam, ana, tomas, priya, ben })) for (const t of Object.values(list)) t.owner = k
  // D11: Mira's card hangs off her first answer (Run): 3 likes, Sam's reply.
  const miraRun = firstOn(mira.run, 0)
  P.jonas.like(miraRun.uri, today(20, 14))
  P.sam.like(miraRun.uri, today(20, 16))
  P.sam.reply(miraRun.uri, 'Dry at last. Same loop tomorrow?', today(20, 17))
  P.ana.like(miraRun.uri, today(20, 18))
  // Earlier in the week.
  const miraFri = firstOn(mira.run, 2)
  P.jonas.like(miraFri.uri, at(now, 2, 21, 0))
  P.ana.like(miraFri.uri, at(now, 2, 21, 30))
  P.jonas.reply(miraFri.uri, 'That pace on a Friday. Who are you?', at(now, 2, 21, 2))
  const samThu = firstOn(sam.reading, 3)
  P.mira.like(samThu.uri, at(now, 3, 21, 15))
  const jonasWed = firstOn(jonas.run, 4)
  P.mira.like(jonasWed.uri, at(now, 4, 8, 20))
  const priyaFri = firstOn(priya.climbing, 2)
  P.mira.like(priyaFri.uri, at(now, 2, 19, 40))
  P.priya.reply(priyaFri.uri, 'Next week, the roof.', at(now, 2, 19, 45))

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
  const supporters = [
    { did: byKey.get('mira').did, handle: byKey.get('mira').handle, status: 'active', tier: 'monthly', source: 'stripe', created_at: iso(at(now, 120, 12)), updated_at: iso(at(now, 30, 12)) },
    { did: byKey.get('priya').did, handle: byKey.get('priya').handle, status: 'active', tier: 'yearly', source: 'stripe', created_at: iso(at(now, 200, 12)), updated_at: iso(at(now, 200, 12)) },
    { did: byKey.get('jonas').did, handle: byKey.get('jonas').handle, status: 'canceled', tier: 'monthly', source: 'stripe', created_at: iso(at(now, 300, 12)), updated_at: iso(at(now, 100, 12)) },
  ]
  if (opts.stripe === 'supporter') supporters.push({ did: me.did, handle: me.handle, status: 'active', tier: 'monthly', source: 'stripe', created_at: iso(at(now, 10, 12)), updated_at: iso(at(now, 10, 12)) })

  return {
    did: base.did,
    now: iso(now),
    directory,
    byKey,
    repos,
    supporters,
    challenges,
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
 * entries of one day logged within the hour of each other).
 */
function leadOfNewestCard(list) {
  const t = (e) => Date.parse(e.value.createdAt)
  const sorted = [...list].sort((a, b) => t(a) - t(b))
  let i = sorted.length - 1
  while (i > 0 && sorted[i - 1].value.date === sorted[i].value.date && t(sorted[i]) - t(sorted[i - 1]) <= 60 * 60000) i--
  return sorted[i]
}

/**
 * A target shortcut that names someone (with --social), or null when it
 * doesn't: `activity:Mira` (their newest entry) and `activity:Mira/Run`
 * (their newest on that tracker), `detail:Mira/Run` (their tracker's page),
 * `person:Rowan[/<tab>]` (anyone in the directory), `challenge:<Name>` for a
 * challenge someone else made ("100 km in November").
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
  if (head === 'challenge') {
    const c = social.challenges.find((x) => lower(x.value?.name) === lower(arg))
    return c ? `/challenge/${c.did}/${c.rkey}` : null
  }
  if (!person) return null
  if (head === 'person') return `/profile/${person.did}${tail ? `/${tail}` : ''}`
  if (head === 'activity') {
    let list = entriesOf(social, person.did)
    if (tail) {
      const t = byName(trackersOf(social, person.did), tail, 'tracker')
      list = list.filter((e) => e.value.tracker === t.uri)
    }
    if (!list.length) throw new Error(`${person.displayName} has no entries${tail ? ` on ${tail}` : ''}`)
    return `/activity/${person.did}/${(tail ? list[list.length - 1] : leadOfNewestCard(list)).uri.split('/').pop()}`
  }
  if ((head === 'detail' || head === 'tracker') && tail) {
    const t = byName(trackersOf(social, person.did), tail, 'tracker')
    const m = PUBLIC_URI.exec(t.uri)
    return `/profile/${m[1]}/${m[2]}/${m[3]}`
  }
  return null
}

/** rkey -> { kind, name } for the social records, so a file name says "run", not "3m2k…". */
export function socialNames(social) {
  const names = new Map()
  for (const p of social.directory.values()) {
    if (p.crowd || p.you) continue
    const trackers = new Map(trackersOf(social, p.did).map((t) => [t.uri, t.value.name]))
    for (const [uri, name] of trackers) names.set(uri.split('/').pop(), { kind: 'tracker', name })
    for (const e of social.repos[p.did]?.[C.entry] || []) names.set(e.uri.split('/').pop(), { kind: 'entry', name: `${trackers.get(e.value.tracker) || 'entry'} ${e.value.date}` })
  }
  for (const c of social.challenges) names.set(c.rkey, { kind: 'challenge', name: c.value.name })
  return names
}
