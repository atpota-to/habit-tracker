// F-home (05 §2.10, §2.27, §5.8, §5.13.2; unit 2n2): what the web's own
// homeModel.js and firstRun.js answer, so HomeModel and FirstRun are checked
// against the JS row by row.
//
//   js-home-states.json    homeModel.js over the preview account
//                          (scripts/preview/fixture.mjs, the preview-london-*
//                          files): homeCheckins, soFarToday, newWeekReadings,
//                          todayTrackers, weekLedger, the row readings,
//                          whenAsked and lastFinishedRkey, at check-home's
//                          moments and many more, with its variations (let
//                          go, reminders off, one check-in, paused, another
//                          device, Later)
//   js-home-synth.json     homeCheckins (and soFarToday, todayTrackers, the
//                          row readings, now and then the ledger) over drawn
//                          check-ins, devices, occurrence records, entries,
//                          Later lists, let-go keys and moments, on a fixed
//                          pool of trackers
//   js-home-words.json     the words: randomStretch, timeWords, streakText,
//                          listWords, ordinal, daysFmt, spaceSentence,
//                          visibilitySentence, friendsQuiet, friendsToday,
//                          pickChallenge, dueSoon, weekFigure, dateLine,
//                          greetingFor, weekdayOf, dayWords, remindsHere
//   js-home-firstrun.json  firstRun.js: planCheckins, joinSentence,
//                          firstCheckin, checkinWrites, plannedCounts,
//                          startTimes, existingCheckin, deviceTimesWrite,
//                          alreadyTracking, startVisibility, seedItemsFor
//
// Every drawn case comes from a seeded generator (mulberry32), so a second
// run writes the same bytes. Nothing reads the clock: every moment is built
// from a day and a clock in the zone the file is written in (London).
//
// How values are spelled:
// - a moment is whole milliseconds since 1970, or null;
// - a described check-in, a catch-up card, a ledger row and the like are
//   arrays in a fixed order (the suites name each slot), so the files stay
//   small; a JS `undefined` is written as null;
// - a seeded tracker's fields leave out the random ids of its steps and
//   quick picks (generateRkey), as preset-fields.json does.
// The suites that read these are HomeModelTests and FirstRunTests
// (JSHomeFixture.swift).

const NS = 'to.atpota.tracker'
const DID = 'did:plc:test'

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
  const chance = (p) => next() < p
  // `k` items of a list, each at most once, in the list's order.
  const some = (list, k) => {
    const idx = list.map((_, i) => i)
    for (let i = idx.length - 1; i > 0; i--) {
      const j = int(0, i)
      ;[idx[i], idx[j]] = [idx[j], idx[i]]
    }
    return idx.slice(0, Math.min(k, list.length)).sort((a, b) => a - b).map((i) => list[i])
  }
  return { next, int, pick, chance, some }
}

const clone = (v) => (v === undefined ? undefined : JSON.parse(JSON.stringify(v)))
const nil = (v) => (v === undefined ? null : v)
const pad = (n) => String(n).padStart(2, '0')
const msOf = (d) => (d instanceof Date && !Number.isNaN(d.getTime()) ? d.getTime() : null)
// Plain calendar maths at UTC noon, independent of the modules under test.
const utcDay = (day, n) => {
  const [y, m, d] = day.split('-').map(Number)
  return new Date(Date.UTC(y, m - 1, d + n, 12)).toISOString().slice(0, 10)
}
// The local moment `hm` on `day`.
const at = (day, hm) => {
  const [y, mo, d] = day.split('-').map(Number)
  const [h, m] = hm.split(':').map(Number)
  return new Date(y, mo - 1, d, h, m)
}
const localIso = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`

/* ---- the answers, as the suites read them ----------------------------------- */

// A described check-in: [id, state, actionable, soon, catchUp, today, date,
// n, rkey, at, remaining, done, total, toGo, headline, line, lineDesktop,
// startLabel, startable, subtitle, queue [[uri, name, color]], pending,
// streak, streakRkey].
function describedOut(d) {
  if (!d) return null
  return [
    d.id, d.state, d.actionable, !!d.soon, !!d.catchUp, d.today, d.date, nil(d.n), nil(d.rkey), msOf(d.at),
    nil(d.remaining), nil(d.done), nil(d.total), nil(d.toGo), nil(d.headline), nil(d.line), nil(d.lineDesktop),
    nil(d.startLabel), d.startable, d.subtitle, d.queue.map((q) => [q.id, q.name, q.color]), d.pending,
    nil(d.streak), nil(d.streakRkey),
  ]
}

function checkinsOut(fail, h) {
  const pendingAt = [...h.pending].map((u) => {
    if (!h.pendingAt.has(u)) fail(`homeCheckins: ${u} is pending with no pendingAt`)
    return [u, msOf(h.pendingAt.get(u))]
  })
  if (h.pendingAt.size !== h.pending.size) fail('homeCheckins: pendingAt and pending differ')
  return {
    has: h.hasCheckins,
    hero: describedOut(h.hero),
    upcoming: describedOut(h.upcoming),
    others: h.others.map(describedOut),
    catchUps: h.catchUps.map((c) => [c.key, c.id, c.name, c.date, nil(c.n), nil(c.rkey), c.reason, c.title, c.text, c.color, c.uris, c.names]),
    lastNight: h.lastNight ? [h.lastNight.id, h.lastNight.date, h.lastNight.n, h.lastNight.rkey, h.lastNight.title, h.lastNight.subtitle] : null,
    pending: pendingAt,
    word: h.pendingWord,
    allPaused: h.allPaused,
  }
}

const rowOut = (x) => [x.uri, x.name, x.color, x.glyph, x.value]

// The ledger: { caption, days [[short, long, today]], groups [[id, title,
// rows]], footnote, kind, words, empty }; a row is [id, name, color,
// offProfile, href, cells [[kind, text, sr]], summary].
function ledgerOut(L) {
  return {
    caption: L.caption,
    days: L.days.map((d) => [d.short, d.long, !!d.today]),
    groups: L.groups.map((g) => [g.id, nil(g.title), g.rows.map((r) => [r.id, r.name, r.color, r.offProfile, nil(r.href), r.cells.map((c) => [c.kind, nil(c.text), nil(c.sr)]), r.summary])]),
    footnote: L.footnote,
    kind: L.footnoteKind,
    words: nil(L.words.pending),
    empty: L.empty,
  }
}

const hrefFor = (t) => `/t/${t.rkey}`

/* ---- js-home-states.json: the preview account ------------------------------- */

// [file stamp, variant, now, options]. The file is preview-london-<stamp>.json
// (preview.mjs). Options: `remindersLive`, `letGo` ('catchUps' takes the
// keys of the unfinished catch-up cards and of a catch-up hero), `only`
// (check-in ids kept), `pausedUntil`, `device` (an id's settings replaced,
// null removes them), `later` (Later lists replaced), `upTo` (entries on
// this day or before), `ledger` and `rows` (also write the ledger and the
// row readings).
const STATES = [
  // check-home's D1 and DD1, and the artboard's Sunday around it.
  ['2026-10-18T2020', 'artboard', '2026-10-18T20:20', { ledger: true, rows: true }],
  ['2026-10-18T2020', 'artboard', '2026-10-18T06:00', {}],
  ['2026-10-18T2020', 'artboard', '2026-10-18T09:00', { rows: true }],
  ['2026-10-18T2020', 'artboard', '2026-10-18T14:00', { ledger: true }],
  ['2026-10-18T2020', 'artboard', '2026-10-18T19:00', {}],
  ['2026-10-18T2020', 'artboard', '2026-10-18T20:29', {}],
  ['2026-10-18T2020', 'artboard', '2026-10-18T20:31', {}],
  ['2026-10-18T2020', 'artboard', '2026-10-18T23:59', {}],
  ['2026-10-18T2020', 'artboard', '2026-10-19T00:30', {}],
  ['2026-10-18T2020', 'artboard', '2026-10-19T09:00', { ledger: true, rows: true }],
  ['2026-10-18T2020', 'artboard', '2026-10-19T09:00', { letGo: 'catchUps' }],
  ['2026-10-18T2020', 'artboard', '2026-10-19T09:00', { only: ['evening'] }],
  ['2026-10-18T2020', 'artboard', '2026-10-19T09:00', { only: ['evening'], letGo: 'catchUps' }],
  ['2026-10-18T2020', 'artboard', '2026-10-19T11:59', {}],
  ['2026-10-18T2020', 'artboard', '2026-10-19T12:00', {}],
  ['2026-10-18T2020', 'artboard', '2026-10-21T09:00', { rows: true }],
  ['2026-10-18T2020', 'artboard', '2026-10-18T20:20', { pausedUntil: '2026-10-25T00:00:00.000Z' }],
  ['2026-10-18T2020', 'artboard', '2026-10-18T14:00', { device: { evening: { times: ['20:30'] }, morning: { times: ['07:00'] } } }],
  ['2026-10-18T2020', 'artboard', '2026-10-18T14:00', { device: { evening: { remind: true }, morning: { times: ['07:00'] } } }],
  ['2026-10-18T2020', 'artboard', '2026-10-18T14:00', { remindersLive: false }],
  // Home's "due soon" (built 14:00, the sidebar's chip beside it).
  ['2026-10-18T1400', 'artboard', '2026-10-18T19:00', {}],
  ['2026-10-18T1400', 'artboard', '2026-10-18T19:29', {}],
  ['2026-10-18T1400', 'artboard', '2026-10-18T19:30', {}],
  ['2026-10-18T1400', 'artboard', '2026-10-18T20:20', {}],
  // D1b: Monday morning after a finished evening with Garden log for Later.
  ['2026-10-18T2114', 'evening:done', '2026-10-19T07:30', { ledger: true, rows: true }],
  ['2026-10-18T2114', 'evening:done', '2026-10-19T12:30', {}],
  ['2026-10-18T2114', 'evening:done', '2026-10-18T21:40', { ledger: true }],
  ['2026-10-18T2114', 'evening:done', '2026-10-18T21:40', { remindersLive: false }],
  ['2026-10-18T2114', 'evening:done', '2026-10-18T21:40', { device: { evening: { times: ['20:30'] }, morning: { times: ['07:00'] } } }],
  ['2026-10-18T2114', 'evening:done', '2026-10-19T07:30', { letGo: ['evening|2026-10-18|1'] }],
  // An unfinished evening beside the morning hero; the let-go route.
  ['2026-10-18T2040', 'evening:3', '2026-10-19T07:30', { ledger: true }],
  ['2026-10-18T2040', 'evening:3', '2026-10-19T07:30', { letGo: 'catchUps', ledger: true }],
  ['2026-10-18T2040', 'evening:2', '2026-10-19T09:00', {}],
  ['2026-10-18T2040', 'evening:2', '2026-10-19T09:00', { letGo: 'catchUps' }],
  ['2026-10-18T2040', 'evening:2', '2026-10-19T09:00', { later: { 'evening|2026-10-18': 'Garden log' } }],
  ['2026-10-18T2040', 'evening:2', '2026-10-19T09:00', { later: { 'evening|2026-10-18': 'Garden log' }, letGo: 'catchUps' }],
  // In progress.
  ['2026-10-18T2020', 'evening:2', '2026-10-18T20:40', { rows: true }],
  // A random moment waiting, and its day.
  ['2026-10-18T2020', 'random-due', '2026-10-18T20:20', { ledger: true }],
  ['2026-10-18T0900', 'random-due', '2026-10-18T09:00', {}],
  ['2026-10-18T0900', 'random-due', '2026-10-18T09:00', { device: { 'mood-sample': { window: { from: '10:00', to: '20:00' }, remind: true } } }],
  ['2026-10-18T0900', 'random-due', '2026-10-18T09:00', { device: { 'mood-sample': { window: { from: '10:00', to: '20:00' }, remind: true } }, remindersLive: false }],
  ['2026-10-18T0900', 'random-due', '2026-10-18T13:00', {}],
  ['2026-10-18T0900', 'random-due', '2026-10-18T21:00', {}],
  ['2026-10-18T0900', 'random-due', '2026-10-17T23:00', {}],
  // A weekly count.
  ['2026-10-18T2020', 'count', '2026-10-19T09:00', {}],
  ['2026-10-18T2020', 'count', '2026-10-18T20:20', {}],
  ['2026-10-18T2020', 'count', '2026-10-13T09:00', { only: ['weigh-in'], upTo: '2026-10-12' }],
  // No check-ins at all (D-15).
  ['2026-10-18T2020', 'no-checkins', '2026-10-18T20:20', { ledger: true, rows: true }],
]

async function statesFixture(load, fail) {
  const { buildFixture, PREVIEW_DID, CHECKIN_DEVICE_KEYS } = await load('scripts/preview/fixture.mjs')
  const H = await load('src/utils/homeModel.js')
  const built = new Map()
  const fixtureOf = (stamp, variant) => {
    const key = `${stamp}|${variant}`
    if (!built.has(key)) built.set(key, buildFixture(PREVIEW_DID, new Date(stamp.replace(/(\d\d)(\d\d)$/, '$1:$2')), { variant }))
    return built.get(key)
  }
  const cases = []
  for (const [stamp, variant, nowText, opts] of STATES) {
    const f = fixtureOf(stamp, variant)
    const s = f.snapshot
    const dev = { ...JSON.parse(f.storage[CHECKIN_DEVICE_KEYS.settings(PREVIEW_DID)] || '{}') }
    for (const [id, v] of Object.entries(opts.device || {})) {
      if (v === null) delete dev[id]
      else dev[id] = v
    }
    let later = JSON.parse(f.storage[CHECKIN_DEVICE_KEYS.later(PREVIEW_DID)] || '{}')
    if (opts.later) {
      later = {}
      for (const [k, name] of Object.entries(opts.later)) later[k] = [s.trackers.find((t) => t.value.name === name).uri]
    }
    let config = s.checkins
    if (opts.only || opts.pausedUntil) {
      const v = { ...config.value }
      if (opts.only) v.checkins = v.checkins.filter((c) => opts.only.includes(c.id))
      if (opts.pausedUntil) v.pausedUntil = opts.pausedUntil
      config = { ...config, value: v }
    }
    let entriesByTracker = s.entriesByTracker
    if (opts.upTo) entriesByTracker = Object.fromEntries(Object.entries(entriesByTracker).map(([u, l]) => [u, l.filter((e) => e.value.date <= opts.upTo)]))
    const now = new Date(nowText)
    const st = {
      config,
      deviceFor: (id) => dev[id] || null,
      records: s.checkinRecords,
      trackers: s.trackers,
      entriesByTracker,
      laterFor: (id, d) => later[`${id}|${d}`] || [],
      letGo: new Set(),
      now,
    }
    if (opts.remindersLive === false) st.remindersLive = false
    let letGo = []
    if (opts.letGo === 'catchUps') {
      const first = H.homeCheckins(st)
      letGo = first.catchUps.filter((c) => c.reason === 'unfinished').map((c) => c.key)
      if (first.hero?.catchUp) letGo.push(H.letGoKey(first.hero.id, first.hero.date, first.hero.n))
      if (!letGo.length) fail(`js-home-states: ${stamp} ${variant} at ${nowText} has nothing to let go`)
    } else if (Array.isArray(opts.letGo)) {
      letGo = opts.letGo
    }
    st.letGo = new Set(letGo)
    const checkins = H.homeCheckins(st)
    const order = [checkins.hero, checkins.upcoming, ...checkins.others].filter(Boolean).map((d) => d.id)
    const ctx = { trackers: s.trackers, entriesByTracker }
    const out = {
      file: `preview-london-${stamp}`,
      variant,
      now: now.getTime(),
      remindersLive: opts.remindersLive === false ? false : undefined,
      letGo: letGo.length ? letGo : undefined,
      only: opts.only,
      pausedUntil: opts.pausedUntil,
      device: opts.device,
      later: opts.later ? later : undefined,
      upTo: opts.upTo,
      checkins: checkinsOut(fail, checkins),
      soFar: H.soFarToday({ ...st, pending: checkins.pending }).map(rowOut),
      newWeek: H.newWeekReadings(st).map(rowOut),
      today: (({ todo, done, all }) => ({ todo: todo.map((t) => t.uri), done: done.map((t) => t.uri), all: all.map((t) => t.uri) }))(H.todayTrackers(st)),
      asked: s.trackers.map((t) => H.whenAsked(checkins.pendingAt, t.uri)),
      finished: (config?.value?.checkins || []).map((c) => [c.id, H.lastFinishedRkey(s.checkinRecords, c.id)]),
      greeting: H.greetingFor(now),
    }
    if (opts.ledger) out.ledger = ledgerOut(H.weekLedger({ ...st, order, pending: checkins.pending, pendingWord: checkins.pendingWord, hrefFor }))
    if (opts.rows) {
      out.rows = s.trackers.map((t) => {
        const e = entriesByTracker[t.uri]
        return [H.rowReading(t, e, now, ctx), H.trackerSubtitle(t, e, now, ctx), H.trackerSubtitle(t, e, now, ctx, { offProfile: false })]
      })
    }
    cases.push(out)
  }
  return {
    about:
      'homeModel.js over the preview account (scripts/preview/fixture.mjs) in London: each case names the preview file and variant the suites read, the moment (ms) and what was changed (remindersLive, letGo keys, only: the check-ins kept, pausedUntil, device: settings replaced (null removes), later: the Later lists replacing the device\'s, upTo: entries on that day or before). checkins: homeCheckins as { has, hero, upcoming, others, catchUps, lastNight, pending [[uri, ms]], word, allPaused }, a described check-in being [id, state, actionable, soon, catchUp, today, date, n, rkey, at, remaining, done, total, toGo, headline, line, lineDesktop, startLabel, startable, subtitle, queue [[uri, name, color]], pending, streak, streakRkey] and a catch-up [key, id, name, date, n, rkey, reason, title, text, color, uris, names]. soFar and newWeek: rows [uri, name, color, glyph, value]. today: todayTrackers\' URIs. asked: whenAsked(pendingAt, uri) of each tracker. finished: [id, lastFinishedRkey]. ledger: weekLedger with order [hero, upcoming, others] and hrefFor /t/<rkey>. rows: [rowReading, trackerSubtitle, trackerSubtitle with offProfile false] of each tracker, ctx being every tracker and its entries.',
    zone: 'Europe/London',
    cases,
  }
}

/* ---- js-home-synth.json: drawn check-ins on a pool of trackers ---------------- */

const T = (substrate, rkey, value) => ({ substrate, uri: `at://${DID}/${NS}.${substrate}/${rkey}`, cid: null, rkey, value: { $type: `${NS}.${substrate}`, visibility: 'public', createdAt: '2026-09-01T09:00:00.000Z', ...value } })
const POOL = [
  T('number', 'water', { name: 'Water', inputMethod: 'counter', unit: 'glasses', scale: 0, color: 'slate', goal: { type: 'reach', aggregation: 'sum', targetValue: 8, cadence: { frequency: 'daily' }, period: 'day', scope: 'current' } }),
  T('number', 'run', { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, color: 'brick', goal: { type: 'reach', aggregation: 'sum', targetValue: 200, cadence: { frequency: 'weekly' }, period: 'week', scope: 'current' } }),
  T('number', 'weight', { name: 'Weight', inputMethod: 'value', unit: 'kg', scale: 1, color: 'kraft', visibility: 'unlisted' }),
  T('number', 'med', { name: 'Meditate', inputMethod: 'toggle', scale: 0, color: 'moss', goal: { type: 'streak', cadence: { frequency: 'daily', timesPerPeriod: 1 } } }),
  T('number', 'mood', { name: 'Mood', inputMethod: 'rating', rating: { min: 1, max: 5, labels: ['Awful', 'Low', 'Okay', 'Good', 'Great'] }, color: 'plum', visibility: 'unlisted' }),
  T('number', 'strength', { name: 'Strength', inputMethod: 'toggle', scale: 0, goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } } }),
  T('number', 'pages', { name: 'Pages', inputMethod: 'counter', scale: 0, goal: { type: 'reach', basis: 'count', targetValue: 4, cadence: { frequency: 'weekly' }, period: 'week' } }),
  T('time', 'read', { name: 'Reading', color: 'mustard', categories: ['Fiction'], goal: { type: 'reach', aggregation: 'sum', targetValue: 36000, cadence: { frequency: 'weekly' }, period: 'week', scope: 'current' } }),
  T('list', 'garden', { name: 'Garden log', inputMethod: 'note', color: 'mustard' }),
  T('dataset', 'gym', { name: 'Workout', fields: [{ key: 'reps', label: 'Reps', type: 'number' }] }),
  T('game', 'darts', { name: 'Darts' }),
  T('project', 'shed', { name: 'Shed', milestones: [{ id: 'm1', title: 'Plan' }] }),
  T('number', 'posts', { name: 'Posts', inputMethod: 'value', connection: { collection: 'app.bsky.feed.post', metric: 'count', connectedAt: '2026-09-01T09:00:00.000Z' } }),
  T('number', 'old', { name: 'Old', inputMethod: 'value', archivedAt: '2026-10-01T00:00:00.000Z' }),
  { ...T('number', 'pulse', { name: 'Resting pulse', inputMethod: 'value', unit: 'bpm' }), uri: `at://${DID}/space/${NS}.personal/self/${DID}/${NS}.number/pulse` },
  T('number', 'steps', { name: '', inputMethod: 'value', goal: { type: 'reach', targetValue: 10000, cadence: { frequency: 'daily' } } }),
]
const ASKABLE = POOL.map((t) => t.uri)

const CHECKIN_IDS = ['evening', 'morning', 'mood-sample', 'weigh-in', 'ev2']
const NAMES = ['Evening', 'Morning', 'Mood', '', '  ', undefined, 'Weigh-in', ' Late ']
const TIMES = ['07:00', '07:00', '12:00', '18:00', '20:30', '20:30', '21:00', '23:30', '00:30', '06:00', '09:00', '13:00', '22:15', '17:00', '16:59']
const WINDOWS = [{ from: '10:00', to: '20:00' }, { from: '22:00', to: '02:00' }, { start: '08:30', end: '21:45' }, { from: '09:00', to: '09:00' }, undefined, { from: '20:00', to: '23:59' }]
const CENTERS = ['2026-10-18', '2026-10-18', '2026-10-19', '2026-10-21', '2026-10-24', '2026-10-25', '2026-03-29', '2026-10-12']
const CLOCKS = ['00:30', '06:30', '07:00', '08:00', '09:30', '11:59', '12:00', '12:30', '14:00', '16:59', '17:00', '19:29', '19:30', '20:20', '20:29', '20:30', '20:45', '21:00', '22:00', '23:59']

function drawSchedule(r) {
  const kind = r.pick(['times', 'times', 'times', 'random', 'random', 'count', 'count', 'anytime', 'anytime', 'hourly'])
  const o = { kind }
  if (kind === 'times' || kind === 'random' || kind === 'count') o.count = r.pick([1, 1, 2, 2, 3])
  if (kind === 'count') o.period = r.pick(['week', 'day', 'week'])
  if ((kind === 'times' || kind === 'random') && r.chance(0.2)) o.days = r.pick([[1, 2, 3, 4, 5], [6, 7], [7], [1]])
  return o
}

function drawDay(r, center) {
  return utcDay(center, r.int(-9, 0))
}

// The pool's URIs, and one more no tracker has: a record names a tracker by
// its index here.
const URIS = [...ASKABLE, `at://${DID}/${NS}.number/gone`]

// One drawn set of entries a center day: [tracker index, date, value (null
// for none), createdAt ms, updatedAt ms or null], expanded by `entryOf`
// (and the suites' `entryOf`) into the record the store holds.
function drawEntrySet(r, center) {
  const out = []
  POOL.forEach((t, ti) => {
    if (t.value.archivedAt && r.chance(0.5)) return
    for (let i = -8; i <= 0; i++) {
      const day = utcDay(center, i)
      if (!r.chance(i === 0 ? 0.45 : 0.4)) continue
      const n = t.substrate === 'number' ? 1 : r.int(1, 2)
      for (let k = 0; k < n; k++) {
        const created = at(day, r.pick(['06:40', '07:05', '08:10', '12:00', '18:30', '20:12', '21:30'])).getTime()
        let value = null
        if (t.substrate === 'number') {
          const im = t.value.inputMethod
          value = im === 'toggle' ? r.pick([1, 1, 1, 0]) : im === 'rating' ? r.int(1, 5) : im === 'counter' ? r.int(1, 9) : t.rkey === 'weight' ? r.int(700, 730) : r.int(0, 90)
        } else if (t.substrate === 'time') value = r.int(1, 90) * 60
        else if (t.substrate === 'list' || t.substrate === 'game') value = 1
        out.push([ti, day, value, created, r.chance(0.2) ? created + 600000 : null])
      }
    }
  })
  return out
}

function entryOf([ti, date, value, created, updated], k) {
  const t = POOL[ti]
  const v = { $type: `${NS}.entry`, tracker: t.uri, trackerKind: t.substrate, date, createdAt: new Date(created).toISOString() }
  if (value !== null) v.value = value
  if (t.substrate === 'time') v.startedAt = v.createdAt
  if (updated !== null) v.updatedAt = new Date(updated).toISOString()
  return { uri: `at://${DID}/${NS}.entry/e${k}`, rkey: t.substrate === 'number' ? `${t.rkey}-${date}` : `e${k}`, value: v }
}

function entriesByTrackerOf(set) {
  const by = {}
  for (const t of POOL) by[t.uri] = []
  set.forEach((row, k) => by[POOL[row[0]].uri].push(entryOf(row, k)))
  return by
}

// Occurrence records: [check-in id, date, n, answered (URIS indices),
// skipped, startedAt ms, finishedAt ms or null], expanded by `recordOf`.
function drawRecords(r, checkins, center, now) {
  const recs = []
  for (const c of checkins) {
    const idx = c.trackers.map((u) => URIS.indexOf(u))
    for (let i = -8; i <= 0; i++) {
      const day = utcDay(center, i)
      const count = i < 0 ? r.int(0, 2) : r.int(0, 1)
      for (let n = 1; n <= count; n++) {
        const start = at(day, r.pick(['06:55', '07:05', '11:40', '17:55', '20:20', '20:35', '21:00', '22:30'])).getTime()
        if (start > now.getTime()) continue
        const answered = r.some(idx, r.int(0, idx.length))
        const rest = idx.filter((u) => !answered.includes(u))
        const skipped = r.some(rest, r.int(0, Math.min(1, rest.length)))
        const finished = r.chance(i < 0 ? 0.75 : 0.4) ? Math.min(now.getTime(), start + r.int(1, 50) * 60000) : null
        recs.push([c.id, day, n, answered, skipped, start, finished])
      }
    }
  }
  return recs
}

function recordOf([id, date, n, answered, skipped, started, finished]) {
  const value = { $type: `${NS}.checkin`, checkin: id, date, n, answered: answered.map((i) => URIS[i]), skipped: skipped.map((i) => URIS[i]), startedAt: new Date(started).toISOString() }
  if (finished !== null) value.finishedAt = new Date(finished).toISOString()
  const rkey = `${id}-${date}-${n}`
  return { uri: `at://${DID}/${NS}.checkin/${rkey}`, rkey, value }
}

function drawCase(r) {
  const center = r.pick(CENTERS)
  const now = at(center, r.pick(CLOCKS))
  const ids = r.some(CHECKIN_IDS, r.int(1, 3))
  const checkins = ids.map((id) => {
    const c = { id, schedule: drawSchedule(r) }
    const name = r.pick(NAMES)
    if (name !== undefined) c.name = name
    c.trackers = r.some(URIS, r.int(1, 7))
    if (r.chance(0.08)) c.paused = true
    return c
  })
  const config = { checkins }
  if (r.chance(0.08)) config.pausedUntil = new Date(now.getTime() + r.pick([-1, 1]) * r.int(1, 48) * 3600000).toISOString()
  const device = {}
  for (const c of checkins) {
    if (r.chance(0.1)) continue
    const d = {}
    if (c.schedule.kind === 'times' || r.chance(0.1)) d.times = r.some(TIMES, r.chance(0.12) ? 0 : r.int(1, Math.max(1, c.schedule.count || 1)))
    if (c.schedule.kind === 'random' || r.chance(0.05)) {
      const w = r.pick(WINDOWS)
      if (w) d.window = w
    }
    if (r.chance(0.5)) d.remind = true
    device[c.id] = d
  }
  const records = drawRecords(r, checkins, center, now)
  const yesterday = utcDay(center, -1)
  const later = {}
  for (const c of checkins) {
    for (const day of [center, yesterday]) {
      if (r.chance(0.25)) later[`${c.id}|${day}`] = r.some(c.trackers, r.int(1, 2))
    }
  }
  const letGo = []
  for (const c of checkins) {
    if (r.chance(0.2)) letGo.push(`${c.id}|${r.pick([yesterday, yesterday, center])}|${r.pick([1, 1, 2])}`)
  }
  if (r.chance(0.05)) letGo.push(r.pick(['junk', 'evening|nope|1', '|2026-10-18|1', 'evening||1']))
  return { center, now, config, device, records, later, letGo, remindersLive: r.chance(0.8) }
}

async function synthFixture(load, fail, { times = 1, seed = 0 } = {}) {
  const H = await load('src/utils/homeModel.js')
  const r = random(2602 + seed)
  const sets = {}
  for (const center of new Set(CENTERS)) sets[center] = drawEntrySet(r, center)
  const byCenter = Object.fromEntries(Object.entries(sets).map(([k, set]) => [k, entriesByTrackerOf(set)]))
  const cases = []
  for (let i = 0; i < 60 * times; i++) {
    const c = drawCase(r)
    const entriesByTracker = byCenter[c.center]
    const st = {
      config: { value: c.config },
      deviceFor: (id) => c.device[id] || null,
      records: c.records.map(recordOf),
      trackers: POOL,
      entriesByTracker,
      laterFor: (id, d) => c.later[`${id}|${d}`] || [],
      letGo: new Set(c.letGo),
      remindersLive: c.remindersLive,
      now: c.now,
    }
    const h = H.homeCheckins(st)
    const today = H.todayTrackers(st)
    const out = {
      entries: c.center,
      now: c.now.getTime(),
      config: c.config,
      device: c.device,
      records: c.records,
      later: Object.keys(c.later).length ? c.later : undefined,
      letGo: c.letGo.length ? c.letGo : undefined,
      remindersLive: c.remindersLive ? undefined : false,
      checkins: checkinsOut(fail, h),
      soFar: H.soFarToday({ ...st, pending: h.pending }).map(rowOut),
      today: today.all.map((t) => POOL.indexOf(t)),
      todo: today.todo.map((t) => POOL.indexOf(t)),
    }
    if (i % 5 === 0) {
      const order = [h.hero, h.upcoming, ...h.others].filter(Boolean).map((d) => d.id)
      const ctx = { trackers: POOL, entriesByTracker }
      out.ledger = ledgerOut(H.weekLedger({ ...st, order, pending: h.pending, pendingWord: h.pendingWord, hrefFor }))
      out.newWeek = H.newWeekReadings(st).map(rowOut)
      out.rows = POOL.map((t) => [H.rowReading(t, entriesByTracker[t.uri], c.now, ctx), H.trackerSubtitle(t, entriesByTracker[t.uri], c.now, ctx)])
    }
    cases.push(out)
  }
  return {
    about:
      'homeModel.js#homeCheckins (and soFarToday, todayTrackers: all then todo as pool indices; every fifth case weekLedger with hrefFor /t/<rkey>, newWeekReadings and [rowReading, trackerSubtitle] of each pool tracker) over drawn check-ins (config: the checkins value), device settings by id, occurrence records, Later lists by "<id>|<day>", let-go keys, remindersLive (false when written) and moments (ms), in London, on the pool of trackers. uris: the pool\'s URIs and one no tracker has. entrySets: by day, the entries a case names (`entries`), each [tracker index, date, value or null, createdAt ms, updatedAt ms or null]: the record is { uri: at://did:plc:test/to.atpota.tracker.entry/e<index in the set>, rkey: <tracker rkey>-<date> for a number tracker else e<index>, value: { $type, tracker, trackerKind, date, createdAt, value (when not null), startedAt (= createdAt, time only), updatedAt (when not null) } }, and every pool tracker has a list. records: [check-in id, date, n, answered, skipped (uris indices), startedAt ms, finishedAt ms or null] as { uri, rkey: <id>-<date>-<n>, value: { $type, checkin, date, n, answered, skipped, startedAt, finishedAt? } }. Answers are spelled as in js-home-states.json.',
    zone: 'Europe/London',
    pool: POOL,
    uris: URIS,
    entrySets: sets,
    cases,
  }
}

/* ---- js-home-words.json ------------------------------------------------------- */

async function wordsFixture(load, fail) {
  const H = await load('src/utils/homeModel.js')
  const r = random(4417)
  const out = {}

  const windows = [null, undefined, { from: '10:00', to: '20:00' }, { start: '10:00', end: '20:00' }, { from: '22:00', to: '02:00' }, { from: '20:00', to: '02:00' }, { start: '00:00', end: '06:00' }, { from: '09:00', to: '09:00' }, { start: 'nope' }, { from: '24:00', to: '10:00' }, { from: '10:00', to: '24:00' }, { start: '08:30', end: '21:45' }, { from: '23:00', to: '00:30' }, { start: null, from: '11:00', to: '15:00' }, { start: 5, end: '12:00' }, { from: '23:30', to: '23:31' }, { from: '00:00', to: '23:59' }, { from: '7:05', to: '19:55' }, 'x', []]
  const nums = [null, undefined, 0, 1, 2, 3, 4, 5, 7, 24, -1, 2.5, 0.4, 100]
  out.stretch = []
  for (const w of windows) {
    for (let i = 0; i < 6; i++) {
      const n = r.pick(nums)
      const k = r.pick(nums)
      out.stretch.push([w === undefined ? null : w, nil(n), nil(k), H.randomStretch(w, n, k)])
    }
  }
  out.timeWords = [null, 0, 1, 20, 40, 59, 59.9, 60, 61, 80, 89, 89.9, 90, 100, 120, 149, 150, 180, 200, 210, 3599, 3600, -5, 1e6].map((s) => [s, H.timeWords(s)])
  out.daysFmt = [null, 0, 1, 1.4, 1.5, 2.5, 5, -1, -0.4, -1.5, 0.5, 1e6].map((n) => [n, H.daysFmt(n)])
  out.ordinal = Array.from({ length: 125 }, (_, i) => H.ordinal(i))
  out.streaks = [[0, 'day'], [1, 'day'], [23, 'day'], [6, 'week'], [1, 'week'], [-1, 'day'], [3, 'month']].map(([length, unit]) => [length, unit, H.streakText({ length, unit })])
  const NAME = ['Water', 'Run', 'Mood', '', 'Sleep', 'Resting pulse', 'Crew km', 'Évening walk']
  out.lists = Array.from({ length: 30 }, () => {
    const names = Array.from({ length: r.int(0, 6) }, () => r.pick(NAME))
    return [names, H.listWords(names), H.spaceSentence(names)]
  })
  out.visibility = Array.from({ length: 30 }, () => {
    const rows = Array.from({ length: r.int(0, 6) }, () => ({ name: r.pick(NAME), offProfile: r.chance(0.4) }))
    return [rows.map((x) => [x.name, x.offProfile]), H.visibilitySentence(rows)]
  })
  out.quiet = []
  for (let bits = 0; bits < 128; bits++) {
    const o = { configured: !!(bits & 1), following: bits & 2 ? 3 : 0, loading: !!(bits & 4), people: bits & 8 ? [{ did: 'x' }] : [], online: !(bits & 16), live: !!(bits & 32), failed: !!(bits & 64) }
    out.quiet.push([bits, H.friendsQuiet(o)])
  }
  out.counts = [0, 1, 2, 3, 11].map((n) => [n, H.friendsCountText(n)])
  out.friendsFailed = H.FRIENDS_FAILED

  // friendsToday over drawn items.
  const ACTORS = [['did:plc:mira', 'Mira', 'mira.bsky.social'], ['did:plc:sam', '', 'sam.test'], ['did:plc:jo', '', ''], ['did:plc:me', 'Me', 'me.test'], ['', 'Nobody', 'x']]
  const ITEMS = [
    { name: 'Run', substrate: 'number', inputMethod: 'value', unit: 'km', scale: 1, trackerUri: 'at://x/run' },
    { name: 'Water', substrate: 'number', inputMethod: 'counter', trackerUri: 'at://x/water' },
    { name: 'Weight', substrate: 'number', inputMethod: '', unit: 'kg', scale: 2, trackerUri: 'at://x/w' },
    { name: 'Steps', substrate: 'number', inputMethod: 'value', scale: 0, trackerUri: 'at://x/steps' },
    { name: 'Reading', substrate: 'time', trackerUri: 'at://x/read' },
    { name: 'Notes', substrate: 'list', trackerUri: 'at://x/notes' },
    { name: '', substrate: 'number', inputMethod: 'value', trackerUri: '' },
    { name: 'Gym', substrate: 'dataset', trackerUri: 'at://x/gym' },
  ]
  const nowF = at('2026-10-18', '20:20')
  out.friends = Array.from({ length: 24 }, (_, j) => {
    const items = Array.from({ length: r.int(0, 8) }, (_, k) => {
      const [actorDid, actorName, actorHandle] = r.pick(ACTORS)
      const base = r.pick(ITEMS)
      const day = r.pick(['2026-10-18', '2026-10-18', '2026-10-17', '2026-10-19'])
      const stamp = at(day, r.pick(['07:05', '12:00', '19:15', '19:50', '20:05', '20:12', '23:30']))
      const it = { id: `i${j}-${k}`, actorDid, actorName, actorHandle, actorAvatar: actorHandle ? `https://a/${actorHandle}` : '', ...base, date: day }
      if (r.chance(0.85)) it.createdAt = stamp.toISOString()
      else if (r.chance(0.5)) it.startedAt = stamp.toISOString()
      if (base.substrate === 'number' || base.substrate === 'time') {
        if (r.chance(0.9)) it.value = base.substrate === 'time' ? r.int(1, 90) * 60 : r.int(0, 120)
        else if (r.chance(0.5)) it.value = null
      }
      return it
    })
    const myDid = r.pick([null, 'did:plc:me'])
    return [items, myDid, H.friendsToday(items, nowF, myDid).map((p) => [p.did, p.name, p.handle, p.avatar, p.what, p.time, p.count, p.latest])]
  })
  out.friendsNow = nowF.getTime()

  // pickChallenge: lifecycleOf reads each challenge's own `life`.
  const ENDS = ['2026-10-31', '2026-10-25', '2026-10-25T12:00:00.000Z', '', undefined, 'nope', '2026-11-01T00:00:00+01:00']
  out.picks = Array.from({ length: 30 }, (_, j) => {
    const challenges = Array.from({ length: r.int(0, 4) }, (_, k) => {
      const v = { name: `c${k}`, life: r.pick(['active', 'active', 'ended', 'upcoming']) }
      const end = r.pick(ENDS)
      if (end !== undefined) v.endDate = end
      return { uri: `at://${DID}/${NS}.challenge/c${k}`, rkey: `c${k}`, value: v }
    })
    const parts = Array.from({ length: r.int(0, 5) }, (_, k) => {
      const v = {}
      const target = r.pick([...challenges.map((c) => c.uri), `at://${DID}/${NS}.challenge/gone`, '', undefined])
      if (target !== undefined) v.challenge = target
      const created = r.pick(['2026-10-01T09:00:00.000Z', '2026-10-02T09:00:00.000Z', '', undefined])
      if (created !== undefined) v.createdAt = created
      return { uri: `at://${DID}/${NS}.challengeParticipant/p${j}${k}`, rkey: r.pick([`p${j}${k}`, '']), value: v }
    })
    const byUri = Object.fromEntries(challenges.map((c) => [c.uri, c]))
    const pick = H.pickChallenge(parts, (u) => byUri[u], (v) => v.life)
    return [challenges, parts, pick ? [parts.indexOf(pick.participation), pick.challenge.uri] : null]
  })

  // dueSoon over drawn occurrences.
  const nowD = at('2026-10-18', '20:20')
  out.dueSoon = []
  for (let i = 0; i < 60; i++) {
    const now = at(r.pick(['2026-10-18', '2026-10-18', '2026-10-17']), r.pick(['19:00', '19:30', '20:20', '20:29', '23:40', '00:10']))
    const kind = r.pick(['times', 'times', 'random', 'count', 'anytime', undefined])
    const state = r.pick(['upcoming', 'upcoming', 'upcoming', 'due', 'waiting', undefined])
    const atMs = r.chance(0.1) ? null : now.getTime() + r.int(-90, 120) * 60000 + r.pick([0, 0, 1, -1])
    const date = r.pick([localIso(now).slice(0, 10), localIso(now).slice(0, 10), utcDay(localIso(now).slice(0, 10), 1), undefined])
    const next = state === undefined && r.chance(0.3) ? null : { state, date, at: atMs == null ? null : new Date(atMs) }
    const checkin = kind ? { schedule: { kind, count: 2 } } : {}
    out.dueSoon.push([kind ?? null, next ? [nil(next.state), nil(next.date), msOf(next.at)] : null, now.getTime(), H.dueSoon(checkin, next, now)])
  }
  out.dueSoonExact = [
    [nowD.getTime(), nowD.getTime() + 3600000, H.dueSoon({ schedule: { kind: 'times' } }, { state: 'upcoming', date: '2026-10-18', at: new Date(nowD.getTime() + 3600000) }, nowD)],
    [nowD.getTime(), nowD.getTime() + 3600001, H.dueSoon({ schedule: { kind: 'times' } }, { state: 'upcoming', date: '2026-10-18', at: new Date(nowD.getTime() + 3600001) }, nowD)],
  ]

  // remindsHere.
  out.reminds = []
  for (let i = 0; i < 40; i++) {
    const kind = r.pick(['times', 'random', 'count', 'anytime', undefined])
    const device = r.pick([null, {}, { remind: true }, { remind: true, times: ['07:00'] }, { times: ['07:00'] }, { remind: true, times: [] }, { remind: 'yes', times: ['07:00'] }, { remind: true, times: ['7:5'] }])
    const live = r.pick([true, false])
    out.reminds.push([kind ?? null, device, live, H.remindsHere(kind ? { schedule: { kind, count: 1 } } : {}, device, live)])
  }

  // Dates in words.
  out.dates = []
  for (let i = 0; i < 40; i++) {
    const d = at(utcDay('2026-10-18', r.int(-200, 200)), r.pick(['00:00', '00:10', '06:00', '11:59', '12:00', '17:59', '18:00', '23:30']))
    out.dates.push([d.getTime(), H.greetingFor(d), H.partOfDay(d), H.dateLine(d, 'en-GB'), H.dateLine(d, 'en-US'), H.weekdayOf(localIso(d).slice(0, 10))])
  }
  out.weekdays = ['2026-10-18', '2026-10-19', '2026-02-30', '2026-13-01', '', 'nope', '2026-3-1'].map((k) => [k, H.weekdayOf(k)])

  // weekFigure over the pool, drawn summaries and entries.
  const SUMMARIES = ['No days at 8', '4 days at 8', '1 day at 8 glasses', '4 days at 8 glasses', 'No days at 30m', '0.0 of 20 km', '0.00 of 2 kg', '14.1 of 20 km', '5-day streak', '', 'Average 3.3', '−0.4 kg', '10 days at 5 km', 'x days at 5 km', '3 days at 5 kmx']
  const nowW = at('2026-10-18', '20:20')
  const H2 = await load('src/utils/dates.js')
  out.weekFigure = []
  for (let i = 0; i < 60; i++) {
    const t = r.pick([...POOL, T('number', 'g1', { name: 'Glasses', unit: 'glasses', inputMethod: 'counter' }), T('number', 'k1', { name: 'K', unit: 'km' }), T('list', 'l1', { name: 'L', goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 2 } } })])
    const now = r.chance(0.5) ? nowW : at(r.pick(['2026-10-12', '2026-10-14']), '09:00')
    const entries = Array.from({ length: r.int(0, 6) }, (_, k) => ({ uri: `at://${DID}/${NS}.entry/w${i}${k}`, rkey: `w${i}${k}`, value: { tracker: t.uri, date: utcDay('2026-10-18', r.int(-8, 1)), value: r.pick([0, 1, 2, undefined]) } }))
    const win = H2.weekWindow(now, now)
    const summary = r.pick(SUMMARIES)
    out.weekFigure.push([POOL.includes(t) ? POOL.indexOf(t) : t, entries, summary, now.getTime(), H.weekFigure(t, entries, summary, win, now)])
  }

  // dayWords over the pool.
  out.dayWords = []
  for (let i = 0; i < 50; i++) {
    const ti = r.int(0, POOL.length - 1)
    const t = POOL[ti]
    const key = r.pick(['2026-10-18', '2026-10-17'])
    const entries = Array.from({ length: r.int(0, 3) }, (_, k) => {
      const v = { tracker: t.uri, date: r.pick([key, key, '2026-10-16']) }
      const n = r.pick([0, 1, 3, 4, 5, 6, 714, 1500, 59, 7200, undefined, null, '3'])
      if (n !== undefined) v.value = n
      return { uri: `at://${DID}/${NS}.entry/d${i}${k}`, rkey: `d${i}${k}`, value: v }
    })
    const w = H.dayWords(t, entries, key)
    out.dayWords.push([ti, entries, key, w ? [w.text, w.clock] : null])
  }
  return {
    about:
      'homeModel.js\'s words in London. stretch: [window, count, k, randomStretch]. timeWords, daysFmt: [input, words]. ordinal: of 0 to 124. streaks: [length, unit, streakText]. lists: [names, listWords, spaceSentence]. visibility: [[name, offProfile], visibilitySentence]. quiet: [bits, friendsQuiet], bit 1 configured, 2 following 3 (else 0), 4 loading, 8 one person (else none), 16 offline, 32 live, 64 failed. counts: friendsCountText. friends: [items (feed rows), myDid, friendsToday as [did, name, handle, avatar, what, time, count, latest]] at friendsNow. picks: [challenges, participations, [index of the participation, challenge URI] or null], lifecycleOf reading each challenge\'s `life`. dueSoon: [schedule kind, next [state, date, at] or null, now, answer]; dueSoonExact: [now, at, answer] at 60 minutes and 60 minutes and 1 ms. reminds: [kind, device, live, remindsHere]. dates: [ms, greetingFor, partOfDay, dateLine en-GB, dateLine en-US, weekdayOf its day]. weekdays: [key, weekdayOf]. weekFigure: [pool index or a tracker, entries, summary, now, weekFigure over weekWindow(now, now)]. dayWords: [pool index, entries, key, [text, clock] or null].',
    zone: 'Europe/London',
    pool: POOL,
    ...out,
  }
}

/* ---- js-home-firstrun.json ------------------------------------------------------- */

async function firstRunFixture(load, fail, { times = 1, seed = 0 } = {}) {
  const F = await load('src/utils/firstRun.js')
  const I = await load('src/utils/firstRunIdeas.js')
  const r = random(9031 + seed)
  const customs = ['Pottery class', 'Évening walk', 'water', '  Stretch  ']
  // Two typed ideas whose ids differ only in their normal form (É composed
  // and decomposed): the directed rows after the draws. Not in the draws'
  // pool, so the drawn rows stay as they were.
  const twins = ['\u00c9vening walk', 'E\u0301vening walk']
  const extra = customs.map((t) => I.customIdea(t))
  const index = I.ideaIndex(extra)
  const all = [...index.values()]
  const chips = I.IDEAS
  const drawIdeas = (k) => Array.from({ length: k }, () => (r.chance(0.75) ? r.pick(chips) : r.pick(all)))
  const timesOf = () => ({
    evening: { on: r.chance(0.6), time: r.pick(['20:30', '21:15', '', '19:00']) },
    morning: { on: r.chance(0.5), time: r.pick(['07:00', '06:45', '']) },
  })
  const CONFIG_CHECKINS = [
    { id: 'evening', name: 'Evening', trackers: ['at://me/n/water', 'at://me/n/old'], schedule: { kind: 'times', count: 1 } },
    { id: 'm1', name: 'Morning', trackers: [], schedule: { kind: 'times', count: 1 } },
    { id: 'abc123', name: ' morning ', trackers: ['at://me/n/sleep'] },
    { id: 'evening', name: 'Evening', trackers: [], schedule: { kind: 'random', count: 3 } },
    { id: 'morning', name: 'Morning', schedule: { kind: 'anytime' } },
    { id: 'x9', name: 'EVENING', trackers: ['at://me/n/run', 'at://me/n/run'] },
    { id: '', name: 'Morning', schedule: { kind: 'times', count: 2 } },
    { name: 'Evening' },
  ]
  const drawConfig = () => {
    if (r.chance(0.2)) return null
    const list = r.some(CONFIG_CHECKINS, r.int(0, 3))
    return { value: { checkins: clone(list) } }
  }
  const out = { plans: [], starts: [], deviceTimes: [], already: [], visibility: [], seeds: [] }
  const hours = ['07:00', '11:59', '12:00', '20:20'].map((hm) => at('2026-10-18', hm))
  const planRow = (ideas, t, health, uris, config, counts) => {
    // The JS has no Apple Health step: its plan is the plan without those picks.
    const plan = F.planCheckins(ideas.filter((x) => !health.includes(x.id)), t)
    const planned = F.plannedCounts(plan, uris, config)
    out.plans.push([
      ideas.map((x) => x.id), [t.evening.on, t.evening.time, t.morning.on, t.morning.time], health,
      plan.checkins.map((c) => [c.id, c.name, c.time, c.ideas.map((x) => x.id)]), plan.left.map((x) => x.id), plan.askable.map((x) => x.id),
      F.joinSentence(plan),
      hours.map((h) => {
        const f = F.firstCheckin(plan, h, { counts })
        return f ? [f.id, f.count, f.sub] : null
      }),
      counts, Object.entries(uris), config,
      F.checkinWrites(plan, uris, config).map((w) => [w.op, w.planId, w.id, nil(w.name), w.time, w.trackers, nil(w.added)]),
      planned,
    ])
  }
  for (let i = 0; i < 80 * times; i++) {
    const ideas = drawIdeas(r.int(0, 7))
    const t = timesOf()
    const health = r.chance(0.15) ? r.some(ideas.map((x) => x.id), r.int(1, 2)) : []
    const uris = {}
    for (const idea of ideas) if (r.chance(0.8)) uris[idea.id] = r.pick([`at://me/n/${idea.key || idea.id}`, 'at://me/n/water', '', 'https://nope', 'at://me/n/run'])
    const config = drawConfig()
    const counts = r.chance(0.3) ? { [r.pick(['evening', 'morning'])]: r.int(0, 9) } : {}
    planRow(ideas, t, health, uris, config, counts)
  }
  const [nfc, nfd] = twins.map((t) => I.customIdea(t))
  const water = chips.find((x) => x.key === 'water')
  const both = { evening: { on: true, time: '20:30' }, morning: { on: true, time: '07:00' } }
  const eveningOnly = { evening: { on: true, time: '20:30' }, morning: { on: false, time: '07:00' } }
  const twinUris = { [nfc.id]: 'at://me/n/walk-a', [nfd.id]: 'at://me/n/walk-b' }
  planRow([nfc, nfd], eveningOnly, [], twinUris, null, {})
  planRow([nfc, water, nfd], both, [], { [nfd.id]: 'at://me/n/walk-b', [water.id]: 'at://me/n/water' }, null, {})
  planRow([nfd, nfc], eveningOnly, [], {}, { value: { checkins: [{ id: 'evening', name: 'Evening', trackers: ['at://me/n/walk-a'] }] } }, {})
  planRow([nfc, nfd], eveningOnly, [nfd.id], twinUris, null, {})
  const dev = (map) => (id) => (id in map ? map[id] : undefined)
  for (let i = 0; i < 40; i++) {
    const config = drawConfig()
    const map = {}
    for (const id of ['evening', 'morning', 'm1', 'abc123', 'x9']) if (r.chance(0.4)) map[id] = r.pick([{ times: ['21:15'] }, { times: [] }, { times: ['', '06:45'] }, {}, null, { times: ['06:45', '07:30'] }])
    const s = F.startTimes(config, dev(map))
    const e = F.existingCheckin(config, 'evening')
    const m = F.existingCheckin(config, 'morning')
    const x = F.existingCheckin(config, 'night')
    out.starts.push([config, map, [s.evening.on, s.evening.time, s.morning.on, s.morning.time], e ? config.value.checkins.indexOf(e) : null, m ? config.value.checkins.indexOf(m) : null, x])
  }
  const SCHEDULES = [{ kind: 'times', count: 2 }, { kind: 'times' }, { kind: 'random' }, { kind: 'anytime' }, undefined]
  for (let i = 0; i < 40; i++) {
    const write = r.chance(0.1) ? null : { op: r.pick(['create', 'update']), time: r.pick(['20:30', '12:00', '12:30', '']) }
    const sched = r.pick(SCHEDULES)
    const existing = r.chance(0.15) ? null : { id: 'x', ...(sched ? { schedule: sched } : {}) }
    const current = r.pick([[], ['12:00', '20:30'], ['20:30'], ['12:30'], ['', '09:00']])
    out.deviceTimes.push([write ? [write.op, write.time] : null, existing, current, F.deviceTimesWrite(write, existing, current)])
  }
  const TRACKERS = [
    { substrate: 'number', uri: 'at://me/n/1', value: { name: ' water ' } },
    { substrate: 'number', uri: 'at://me/n/2', value: { name: 'Mood', archivedAt: '2026-01-01T00:00:00Z' } },
    { substrate: 'list', uri: 'at://me/l/3', value: { name: 'Running' } },
    { substrate: 'number', uri: 'at://me/n/4', value: { name: 'RUNNING' } },
    { substrate: 'number', uri: 'at://me/n/5', value: { name: 'guitar   practice' } },
    { substrate: 'number', uri: 'at://me/n/6', value: { name: 'Mood' } },
    { substrate: 'time', uri: 'at://me/t/7', value: { name: 'Reading' } },
    { substrate: 'number', uri: 'at://me/n/8', value: {} },
    { substrate: 'number', uri: 'at://me/n/9', value: { name: 'Pottery class', archivedAt: '' } },
  ]
  for (const idea of all) {
    const list = r.some(TRACKERS, r.int(0, TRACKERS.length))
    const hit = F.alreadyTracking(idea, list)
    out.already.push([idea.id, list.map((t) => TRACKERS.indexOf(t)), hit ? hit.uri : null])
    out.visibility.push([idea.id, F.startVisibility(idea, undefined), F.startVisibility(idea, 'public'), F.startVisibility(idea, 'unlisted')])
  }
  out.trackers = TRACKERS
  const strip = (fields) => {
    const o = clone(fields)
    for (const key of ['milestones', 'presets']) if (Array.isArray(o[key])) o[key] = o[key].map((x) => (x && typeof x === 'object' ? Object.fromEntries(Object.entries(x).filter(([k]) => k !== 'id')) : x))
    return o
  }
  const nowS = at('2026-10-18', '20:20')
  for (let i = 0; i < 25; i++) {
    const ideas = drawIdeas(r.int(0, 8))
    const vis = {}
    for (const idea of ideas) if (r.chance(0.4)) vis[idea.id] = r.pick(['public', 'unlisted', 'space', ''])
    const skip = r.some(ideas.map((x) => x.id), r.int(0, 2))
    const items = F.seedItemsFor(ideas, vis, { now: nowS, skip: new Set(skip) })
    out.seeds.push([ideas.map((x) => x.id), Object.entries(vis), skip, items.map((x) => [x.id, x.substrate, strip(x.fields)])])
  }
  for (const [ideas, vis, skip] of [
    [[nfc, nfd], { [nfc.id]: 'public', [nfd.id]: 'unlisted' }, []],
    [[nfd, nfc, nfd], { [nfd.id]: 'public' }, []],
    [[nfc, nfd], { [nfc.id]: 'unlisted', [nfd.id]: 'public' }, [nfd.id]],
  ]) {
    const items = F.seedItemsFor(ideas, vis, { now: nowS, skip: new Set(skip) })
    out.seeds.push([ideas.map((x) => x.id), Object.entries(vis), skip, items.map((x) => [x.id, x.substrate, strip(x.fields)])])
  }
  out.seedNow = nowS.getTime()
  out.words = [0, 1, 2, 3, 4, 10, 11, 12, -1].map((n) => [n, F.numberWord(n), F.pickedWords(n)])
  return {
    about:
      'firstRun.js in London. customs: the typed words whose customIdea joins the ideas (ideaIndex), the last two spelling one word in two normal forms (composed and decomposed), which only the directed plans and seeds at the end of each list pick. plans: [idea ids, [evening on, time, morning on, time], healthFilled (the iOS addition: the JS plans the picks without them, and its joinSentence has no Apple Health line), checkins [[id, name, time, idea ids]], left, askable, joinSentence, firstCheckin at 07:00, 11:59, 12:00, 20:20 on 2026-10-18 with counts [id, count, sub], counts, uris as [idea id, uri] pairs in the object\'s order, config, checkinWrites [[op, planId, id, name, time, trackers, added]], plannedCounts]. starts: [config, device times by id, startTimes, existingCheckin evening and morning as an index in the config, night]. deviceTimes: [[op, time], existing, current, deviceTimesWrite]. already: [idea id, indices of trackers, alreadyTracking\'s URI]. visibility: [idea id, startVisibility with no default, public, unlisted]. seeds: [idea ids, visibility as [idea id, choice] pairs, skip, seedItemsFor [[id, substrate, fields without step and quick pick ids]]] at seedNow. words: [n, numberWord, pickedWords].',
    zone: 'Europe/London',
    customs: [...customs, ...twins],
    ...out,
  }
}

const FIXTURES = {
  'js-home-states': { run: (load, fail) => statesFixture(load, fail), depth: 2 },
  'js-home-synth': { run: (load, fail, more) => synthFixture(load, fail, more), depth: 2 },
  'js-home-words': { run: (load, fail) => wordsFixture(load, fail), depth: 2 },
  'js-home-firstrun': { run: (load, fail, more) => firstRunFixture(load, fail, more), depth: 2 },
}

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, { run, depth = 2 }] of Object.entries(FIXTURES)) fixture(name, () => run(load, fail), { zone: LONDON, depth })
}

/**
 * A larger comparison than the committed one: js-home-synth and
 * js-home-firstrun with `times` as many draws, from seeds moved on by
 * `seed`. Nothing here writes a file. A script outside the repo imports
 * this, writes each answer as `<name>.json` into a scratch folder, and runs
 * the Swift suites with TRACKERKIT_HOME_FIXTURES naming that folder
 * (JSHomeFixture.swift). Run it with TZ=Europe/London.
 */
export const names = Object.keys(FIXTURES)
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name].run(load, fail, { times, seed })
}
