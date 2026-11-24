// F-boards (05 §4.2 step 5, §5.9, §5.10; unit 2k): what the web's own
// boardGroups.js and dashboard.js answer, so their Swift ports
// (Util/Trackers/BoardGroups.swift, Util/Boards/Dashboard.swift) are
// checked against the JS row by row.
//
//   js-boards-groups.json      boardGroups.js: checkinGroups over drawn
//                              check-ins, occurrences, device settings,
//                              entries and moments; countTrackers,
//                              folderPickList,
//                              folderMembersToSave and moveMember
//   js-boards-folders.json     boardGroups.js: folderGroups (with and without
//                              the empty folders), filterGroups and
//                              countTrackers over drawn folders
//   js-boards-dashboards.json  dashboard.js: the boards, a board's charts,
//                              the moves, the goal geometry and
//                              heatmapColumns
//   js-boards-rates.json       dashboard.js: which trackers can be charted,
//                              the sheet's choices and drafts, and the rate
//   js-boards-tiles.json       dashboard.js#widgetTile over drawn widgets,
//                              trackers, entries and moments, and over the
//                              preview account's boards (its `dashboards`
//                              variant, check-sharing's)
//
// Every case is drawn from a seeded generator (mulberry32), so a second run
// writes the same bytes, and every moment is passed in (draftFields asks
// hasGoalLine with the real clock: it runs with the clock pinned). The
// generator draws nothing the JS throws on, and no record a writer never
// makes: a check-in's records are its own occurrences, an entry's `date` a
// day key. No tracker carries a `health` link: the web knows none, and the
// Swift port reads one on purpose (00 C-8), so BoardGroupsTests checks that
// by hand.
//
// How values are spelled: a record is as the JS holds one, `{ substrate,
// uri, rkey, space?, value }` (an empty `uri` is the JS's "no uri"); a
// tracker in an answer is its place in the case's pool; a moment is an ISO
// instant; a key the JS left `undefined` is left out; -0 is written 0.

const NS = 'to.atpota.tracker'
const DID = 'did:plc:test'
const SPACE_SELF = `at://${DID}/space/${NS}.personal/self`
const SPACE_GROUP = `at://${DID}/space/${NS}.group/3kgrp7xyzab2c`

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
  const some = (list, p = 0.5) => list.filter(() => next() < p)
  return { next, int, pick, some, chance: (p) => next() < p }
}

// A value from the list, or (one time in five) a key left out or a null.
const ABSENT = Symbol('absent')
const maybe = (r, list, p = 0.2) => (r.chance(p) ? r.pick([ABSENT, ABSENT, null]) : r.pick(list))
// An object from [key, value] pairs, the absent ones left out.
const obj = (pairs) => Object.fromEntries(pairs.filter(([, v]) => v !== ABSENT))

// -0 as 0, all the way down; undefined keys left out (JSON.stringify's own).
function clean(v) {
  if (typeof v === 'number') return Object.is(v, -0) ? 0 : v
  if (Array.isArray(v)) return v.map(clean)
  if (v && typeof v === 'object') {
    const out = {}
    for (const [k, x] of Object.entries(v)) if (x !== undefined) out[k] = clean(x)
    return out
  }
  return v
}

const ONCE = { times: 1, seed: 0 }

// Stops when a module exports a name this file does not read, so a new
// function cannot go unported unnoticed.
function readsAll(fail, file, module, read) {
  for (const name of Object.keys(module)) if (!read.includes(name)) fail(`${file} exports ${name}, which boards.mjs does not read: add its rows, and its port`)
  for (const name of read) if (!(name in module)) fail(`${file} no longer exports ${name}`)
}

// Runs the JS on one case: a throw stops the run, naming the case.
function run(fail, what, fn) {
  try {
    return fn()
  } catch (err) {
    return fail(`${what} threw (${err?.message || err}): the generator drew a case no writer makes`)
  }
}

const pad = (n) => String(n).padStart(2, '0')
const keyOf = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`
// The local day `n` days after the local day of `at`, and a local time on it.
const dayAfter = (at, n) => keyOf(new Date(at.getFullYear(), at.getMonth(), at.getDate() + n, 12))
const timeOn = (day, h, m) => {
  const [y, mo, d] = day.split('-').map(Number)
  return new Date(y, mo - 1, d, h, m)
}

// The moments the cases are read at (London): a Sunday evening (the
// artboards'), just after a Monday's midnight, both of 2026's clock changes,
// a morning, the last minute of a month.
const MOMENTS = ['2026-10-18T20:20', '2026-10-18T07:12', '2026-10-19T00:05', '2026-03-29T12:00', '2026-10-25T01:30', '2026-01-01T09:00', '2026-02-28T23:59']

/* ---- boardGroups.js ------------------------------------------------------- */

const T = (substrate, rkey, value, extra = {}) => ({ substrate, uri: `at://${DID}/${NS}.${substrate}/${rkey}`, rkey, value, ...extra })

// The trackers a list is drawn from: every substrate, a counter and a
// measure that can be logged today, a connected one, an archived one, one
// in a space, a URI that is not ASCII, one with no URI and two that share
// a URI.
function groupPool() {
  return [
    T('number', 'water', { name: 'Water', inputMethod: 'counter', unit: 'glasses', description: 'Glasses a day', goal: { type: 'reach', aggregation: 'latest', targetValue: 8 } }),
    T('number', 'stretch', { name: 'Stretch', inputMethod: 'toggle' }),
    T('number', 'mood', { name: 'Mood', inputMethod: 'rating', visibility: 'unlisted' }),
    T('number', 'weight', { name: 'Weight', inputMethod: 'value', unit: 'kg', scale: 1 }),
    T('number', 'posts', { name: 'Posts', inputMethod: 'counter', connection: { collection: 'app.bsky.feed.post', metric: 'count' } }),
    T('time', 'reading', { name: 'Reading', inputMethod: 'clock', categories: ['Fiction'] }),
    T('list', 'garden', { name: 'Garden log', inputMethod: 'note', description: 'Slugs, beds and the greenhouse' }),
    T('dataset', 'strength', { name: 'Strength', inputMethod: 'form', fields: [] }),
    T('game', 'darts', { name: 'Darts', inputMethod: 'scorecard' }),
    T('project', 'kitchen', { name: 'Kitchen reno', milestones: [] }),
    T('number', 'old', { name: 'Old', inputMethod: 'toggle', archivedAt: '2026-09-01T00:00:00Z' }),
    { ...T('number', 'pulse', { name: 'Resting pulse', inputMethod: 'value' }), uri: `${SPACE_SELF}/${DID}/${NS}.number/pulse`, space: SPACE_SELF },
    T('number', 'café', { name: 'Café visits', inputMethod: 'counter', description: 'Flat whites' }),
    { substrate: 'number', uri: '', rkey: 'nouri', value: { name: 'No uri', inputMethod: 'toggle' } },
    T('number', 'meditate', { name: 'Meditate', inputMethod: 'toggle' }),
    T('number', 'water', { name: 'Water again', inputMethod: 'counter' }),
  ]
}

const GONE = `at://${DID}/${NS}.number/gone`
const CHALLENGE = `at://${DID}/${NS}.challenge/c1`

function randomCheckin(r, i, uris) {
  const kind = maybe(r, ['anytime', 'times', 'times', 'times', 'random', 'count', 'count', 'nonsense'], 0.1)
  const id = r.chance(0.08) ? r.pick(['', null, 'Bad Id', ABSENT]) : `c${i}`
  const schedule = obj([
    ['kind', kind],
    ['count', maybe(r, [1, 1, 2, 3, '2', 0, -1, 30, 2.5], 0.3)],
    ['period', maybe(r, ['day', 'week', 'week', 'month'], 0.4)],
    ['days', r.chance(0.3) ? r.some([1, 2, 3, 4, 5, 6, 7], 0.6) : ABSENT],
  ])
  return obj([
    ['id', id],
    ['name', maybe(r, ['Morning', 'Evening', 'Lunch', '', 'Café'], 0.15)],
    ['trackers', [...r.some(uris, 0.35), ...(r.chance(0.15) ? [r.pick(uris)] : []), ...(r.chance(0.1) ? [GONE] : [])]],
    ['schedule', r.chance(0.05) ? ABSENT : schedule],
    ['paused', r.chance(0.1) ? true : ABSENT],
  ])
}

function randomDevice(r, checkin) {
  if (!checkin.id || r.chance(0.2)) return null
  const kind = checkin.schedule?.kind
  if (kind === 'times') return obj([['times', r.some(['07:00', '07:30', '12:30', '20:30', '23:00'], 0.4)], ['remind', r.chance(0.5)]])
  if (kind === 'random') return obj([['window', r.chance(0.5) ? { from: r.pick(['09:00', '10:00', '22:00']), to: r.pick(['20:00', '23:30', '02:00']) } : ABSENT]])
  return {}
}

// A check-in's own occurrences on the days about `now`.
function randomRecords(r, checkin, now) {
  if (!checkin.id || typeof checkin.id !== 'string') return []
  const out = []
  for (let k = r.int(0, 3); k > 0; k--) {
    const date = dayAfter(now, -r.pick([0, 0, 0, 1, 1, 2, 6]))
    const n = r.int(1, 2)
    const startedAt = timeOn(date, r.pick([6, 7, 12, 20]), r.pick([0, 12, 30]))
    const value = obj([
      ['checkin', checkin.id],
      ['date', date],
      ['n', n],
      ['answered', r.some(checkin.trackers || [], 0.4)],
      ['skipped', r.some(checkin.trackers || [], 0.2)],
      ['startedAt', startedAt.toISOString()],
      ['finishedAt', r.chance(0.6) ? new Date(startedAt.getTime() + r.pick([4, 12, 50]) * 60000).toISOString() : ABSENT],
    ])
    out.push({ rkey: `${checkin.id}-${date}-${n}`, value })
  }
  return out
}

function groupRow(groups, pool) {
  return groups.map((g) => clean({ ...g, trackers: undefined, t: g.trackers.map((t) => pool.indexOf(t)) }))
}

function groupsFixture(load, fail, { times, seed } = ONCE) {
  return (async () => {
    const BG = await load('src/utils/boardGroups.js')
    readsAll(fail, 'boardGroups.js', BG, ['checkinGroups', 'folderGroups', 'folderPickList', 'folderMembersToSave', 'moveMember', 'filterGroups', 'countTrackers'])
    const r = random(9601 + seed)
    const pool = groupPool()
    const uris = [...new Set(pool.map((t) => t.uri).filter(Boolean))]
    const counters = pool.filter((t) => t.uri && t.substrate === 'number')

    const checkins = []
    for (let i = 0; i < 90 * times; i++) {
      const nowIso = r.pick(MOMENTS)
      const now = new Date(nowIso)
      const ts = pool.map((_, k) => k).filter(() => r.chance(0.85))
      const trackers = ts.map((k) => pool[k])
      const list = Array.from({ length: r.pick([0, 1, 2, 2, 3, 3, 4]) }, (_, k) => randomCheckin(r, k, uris))
      const shape = r.pick(['value', 'value', 'value', 'array', 'null'])
      const value = obj([['checkins', list], ['pausedUntil', r.chance(0.08) ? r.pick([new Date(now.getTime() + 3600000).toISOString(), new Date(now.getTime() - 3600000).toISOString()]) : ABSENT]])
      const input = shape === 'array' ? list : shape === 'null' ? null : value
      const device = {}
      for (const c of list) {
        const d = randomDevice(r, c)
        if (d && typeof c.id === 'string' && c.id) device[c.id] = d
      }
      const later = {}
      for (const c of list) if (typeof c.id === 'string' && c.id && r.chance(0.2)) later[c.id] = r.some(c.trackers || [], 0.5)
      const records = list.flatMap((c) => randomRecords(r, c, now))
      const entries = {}
      for (const t of counters) {
        if (!r.chance(0.3)) continue
        const date = dayAfter(now, -r.pick([0, 0, 1]))
        entries[t.uri] = [{ rkey: `${t.rkey}-${date}`, value: { date, value: r.pick([0, 1, 3]) } }]
      }
      const groups = run(fail, `checkinGroups ${i}`, () =>
        BG.checkinGroups({ trackers, checkins: input, records, entriesByTracker: entries, now, device: (id) => device[id], later: (id) => later[id] || [] }))
      checkins.push(clean({ now: now.toISOString(), ts, shape, checkins: input, records, device, later, entries, groups: groupRow(groups, pool) }))
    }

    const folders = []
    const QUERIES = ['', 'water', 'GARDEN slugs', 'café', ' e ']
    for (let i = 0; i < 70 * times; i++) {
      const ts = pool.map((_, k) => k).filter(() => r.chance(0.8))
      const trackers = ts.map((k) => pool[k])
      const list = Array.from({ length: r.int(0, 5) }, (_, k) => {
        const form = r.pick(['plain', 'plain', 'plain', 'plain', 'descriptor', 'spaceUri', 'nouri'])
        const members = [...r.some(uris, 0.3), ...(r.chance(0.2) ? [CHALLENGE] : []), ...(r.chance(0.1) ? [GONE] : []), ...(r.chance(0.1) ? [r.pick(uris)] : [])]
        const value = obj([['name', maybe(r, ['Body', 'Home', 'Later', '', 'Mind'], 0.2)], ['members', r.chance(0.05) ? ABSENT : members]])
        if (form === 'descriptor') return { uri: `${SPACE_GROUP}/${DID}/${NS}.folder/d${k}`, rkey: `d${k}`, space: SPACE_GROUP, value }
        if (form === 'spaceUri') return { uri: `${SPACE_GROUP}/${DID}/${NS}.folder/s${k}`, rkey: `s${k}`, value }
        if (form === 'nouri') return { uri: '', rkey: `n${k}`, value }
        return { uri: `at://${DID}/${NS}.folder/f${k}`, rkey: `f${k}`, value }
      })
      const board = run(fail, `folderGroups ${i}`, () => BG.folderGroups(trackers, list))
      const listed = run(fail, `folderGroups ${i} withEmpty`, () => BG.folderGroups(trackers, list, { withEmpty: true }))
      const queries = QUERIES.map((q) => ({
        q,
        board: BG.filterGroups(board, q).map((g) => [g.key, g.trackers.map((t) => pool.indexOf(t))]),
        list: BG.filterGroups(listed, q).map((g) => [g.key, g.trackers.map((t) => pool.indexOf(t))]),
      }))
      folders.push(clean({ ts, folders: list, board: groupRow(board, pool), list: groupRow(listed, pool), counts: [BG.countTrackers(board), BG.countTrackers(listed)], queries }))
    }

    const picks = []
    for (let i = 0; i < 20 * times; i++) {
      const ts = pool.map((_, k) => k).filter(() => r.chance(0.7))
      picks.push({ ts, kept: BG.folderPickList(ts.map((k) => pool[k])).map((t) => pool.indexOf(t)) })
    }
    const ALPHABET = ['a', 'b', 'c', 'n', '', 'chal', 'é', 'é', 'b']
    const saves = []
    for (let i = 0; i < 50 * times; i++) {
      const args = [0, 1, 2].map(() => Array.from({ length: r.int(0, 5) }, () => r.pick(ALPHABET)))
      saves.push({ args, out: BG.folderMembersToSave(...args) })
    }
    const moves = []
    for (let i = 0; i < 50 * times; i++) {
      const list = Array.from({ length: r.int(0, 5) }, () => r.pick(ALPHABET))
      const uri = r.pick([...list, 'z', 'é'])
      const dir = r.pick([-1, 1, -1, 1, 2, -2, 0])
      moves.push({ list, uri, dir, out: BG.moveMember(list, uri, dir) })
    }
    // countTrackers over handmade groups: a tracker with no URI is told by itself.
    const counted = [BG.countTrackers([]), BG.countTrackers([{ trackers: [pool[0], pool[0], pool[15]] }, { trackers: [pool[1]] }]), BG.countTrackers([{ trackers: [pool[13], pool[13]] }])]

    return {
      about:
        'boardGroups.js in Europe/London. pool: the trackers every case draws from (a tracker in an answer is its place here). checkins: checkinGroups({ trackers: pool at ts, checkins, records, entriesByTracker: entries, now, device: (id) => device[id], later: (id) => later[id] || [] }); `shape` says whether `checkins` is the singleton\'s value, the array or null. picks: folderPickList. saves: folderMembersToSave(...args). moves: moveMember(list, uri, dir). counted: countTrackers([]), of two groups sharing a tracker and a URI, and of one tracker with no URI twice (the same object).',
      zone: 'Europe/London',
      pool,
      checkins,
      folders: { about: "boardGroups.js#folderGroups, #filterGroups and #countTrackers in Europe/London, over the pool of js-boards-groups.json: folderGroups(pool at ts, folders) as `board` and with { withEmpty: true } as `list`, countTrackers of each, and filterGroups of each for every query as [key, places].", zone: 'Europe/London', cases: folders },
      picks,
      saves,
      moves,
      counted,
    }
  })()
}

/* ---- dashboard.js ---------------------------------------------------------- */

const CATEGORIES = ['Deep', 'Papers', 'Fiction']
const VOCAB = ['Pasta', 'Curry', 'Soup']
const DS_FIELDS = [
  { key: 'sets', label: 'Sets', type: 'number', scale: 0 },
  { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
  { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 },
  { key: 'feel', type: 'rating' },
  { key: 'where', label: 'Where', type: 'choice' },
]
const DS_ROLLUPS = [
  { key: 'volume', label: 'Volume', expr: 'sets * reps' },
  { key: 'load', expr: 'reps * weight', unit: 'kg' },
]

const GOALS = [
  ABSENT, ABSENT, ABSENT,
  { type: 'streak', basis: 'count', cadence: { frequency: 'daily' } },
  { type: 'streak', basis: 'count', cadence: { frequency: 'weekly', timesPerPeriod: 3 } },
  { type: 'streak', cadence: { frequency: 'monthly', timesPerPeriod: 2 } },
  { type: 'streak' },
  { type: 'reach', aggregation: 'latest', direction: 'increase', targetValue: 8 },
  { type: 'reach', aggregation: 'sum', period: 'week', scope: 'current', targetValue: 200 },
  { type: 'reach', aggregation: 'sum', period: 'day', scope: 'current', targetValue: 1800 },
  { type: 'reach', aggregation: 'sum', targetValue: 4000 },
  { type: 'reach', aggregation: 'mean', period: 'month', scope: 'current', targetValue: 4 },
  { type: 'reach', aggregation: 'mean', targetValue: 4 },
  { type: 'reach', basis: 'count', targetValue: 3 },
  { type: 'reach', targetValue: 30, period: 'year', scope: 'current' },
  { type: 'limit', targetValue: 2, direction: 'decrease', cadence: { frequency: 'daily' } },
  { type: 'limit', targetValue: 10, cadence: { frequency: 'weekly' } },
  { type: 'limit', targetValue: 1, cadence: { frequency: 'fortnightly' } },
  { type: 'range', min: 70, max: 90 },
  { type: 'nonsense' },
  { type: null },
  {},
]

function randomChartTracker(r, i) {
  const substrate = r.pick(['number', 'number', 'number', 'number', 'number', 'time', 'time', 'list', 'list', 'dataset', 'dataset', 'game', 'project'])
  const rkey = `c${i}`
  const base = [
    ['name', maybe(r, ['Run', 'Water', 'Mood', 'Reading', 'Café', 'garden log', ''], 0.1)],
    ['goal', r.pick(GOALS)],
    ['archivedAt', r.chance(0.1) ? '2026-09-01T00:00:00Z' : ABSENT],
  ]
  const extra = {
    number: [
      ['inputMethod', maybe(r, ['toggle', 'counter', 'value', 'value', 'rating'], 0.1)],
      ['scale', maybe(r, [0, 0, 1, 2], 0.2)],
      ['unit', maybe(r, ['km', 'glasses', ''], 0.3)],
      ['rating', r.chance(0.3) ? obj([['min', maybe(r, [0, 1, 2], 0.2)], ['max', maybe(r, [5, 10], 0.2)]]) : ABSENT],
    ],
    time: [['inputMethod', 'clock'], ['categories', CATEGORIES]],
    list: [['inputMethod', r.pick(['note', 'composer', 'choice'])], ['vocabulary', VOCAB]],
    dataset: [['inputMethod', 'form'], ['fields', DS_FIELDS.filter(() => r.chance(0.8))], ['rollups', r.chance(0.2) ? ABSENT : DS_ROLLUPS.filter(() => r.chance(0.7))]],
    game: [['inputMethod', 'scorecard']],
    project: [['milestones', []]],
  }[substrate]
  return obj([
    ['substrate', substrate],
    ['uri', `at://${DID}/${NS}.${substrate}/${rkey}`],
    ['rkey', rkey],
    ['space', r.chance(0.08) ? r.pick([SPACE_SELF, SPACE_GROUP]) : ABSENT],
    ['value', obj([...base, ...extra])],
  ])
}

// Entries on the days about `now`: day keys only (05 §2.15.4's `periodSpan`
// reads them by their numbers).
function randomChartEntries(r, tracker, now, i) {
  const n = r.pick([0, 1, 3, 6, 8, 12, 16])
  const out = []
  for (let k = 0; k < n; k++) {
    const date = dayAfter(now, -r.pick([0, 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 20, 27, 35, 45, 60, 95, -1]))
    const sub = tracker?.substrate
    const value =
      sub === 'time' ? [['value', r.pick([60, 600, 1500, 3960, 7200])], ['choice', maybe(r, CATEGORIES, 0.3)]]
        : sub === 'list' ? [['value', 1], ['choice', maybe(r, VOCAB, 0.3)]]
          : sub === 'dataset' ? [['fields', DS_FIELDS.filter(() => r.chance(0.7)).map((f) => (f.type === 'choice' ? { key: f.key, choice: r.pick(VOCAB) } : { key: f.key, value: r.pick([0, 1, 3, 5, 8, 450]) }))]]
            : [['value', maybe(r, [0, 1, 1, 2, 3, 4, 5, 8, 61, 140, 712], 0.08)]]
    out.push({ rkey: `e${k}`, value: obj([['date', date], ...value]) })
  }
  return out
}

function randomWidget(r, tracker, board) {
  return {
    uri: `at://${DID}/${NS}.dashboard.widget/w${r.int(0, 9999)}`,
    rkey: 'w',
    value: obj([
      ['dashboard', board || ABSENT],
      ['type', maybe(r, ['heatmap', 'line', 'line', 'area', 'bar', 'bar', 'stat', 'stat', 'distribution', 'nonsense'], 0.08)],
      ['tracker', tracker?.uri || `at://${DID}/${NS}.number/gone`],
      ['title', maybe(r, ['Body', '  ', 'Run km', 'Reading time'], 0.6)],
      ['config', r.chance(0.05) ? ABSENT : obj([
        ['rangeDays', maybe(r, [0, 7, 10, 30, 30, 90, 180, 365], 0.3)],
        ['period', maybe(r, ['day', 'week', 'week', 'month', 'year', 'fortnight'], 0.3)],
        ['aggregation', maybe(r, ['sum', 'sum', 'mean', 'max', 'min', 'last', 'count', 'median'], 0.3)],
        ['stat', maybe(r, ['total', 'average', 'current', 'streak', 'best', 'days', 'rate', 'rate', 'nonsense'], 0.2)],
        ['showGoal', maybe(r, [true, true, false, 1, 0], 0.3)],
        ['basis', maybe(r, ['count', 'field', 'rollup', 'xyz'], 0.4)],
        ['fieldKey', maybe(r, ['reps', 'weight', 'volume', 'load', 'nope', ''], 0.3)],
      ])],
      ['createdAt', '2026-10-01T00:00:00.000Z'],
    ]),
  }
}

const board = (rkey, title, created, extra = {}) => ({ uri: `at://${DID}/${NS}.dashboard/${rkey}`, rkey, value: obj([['title', title], ['widgets', []], ['createdAt', created], ...Object.entries(extra)]) })

// What a tile's chart is, written short: a calendar as its column sizes,
// first and last keys, steps (null for none), today's place, the number of
// days to come and the [place, value] of its days with a value.
function chartOut(c) {
  if (!c) return null
  if (c.kind === 'heatmap') {
    const cells = c.cols.flat()
    return {
      kind: c.kind, weeks: c.weeks, sizes: c.cols.map((col) => col.length), first: cells[0]?.key, last: cells.at(-1)?.key,
      steps: cells.map((x) => x.step), today: cells.findIndex((x) => x.today), future: cells.filter((x) => x.future).length,
      values: cells.flatMap((x, i) => (x.value == null ? [] : [[i, x.value]])),
    }
  }
  return c
}

function dashboardsFixture(load, fail, atClock, { times, seed } = ONCE) {
  return (async () => {
    const D = await load('src/utils/dashboard.js')
    readsAll(fail, 'dashboard.js', D, [
      'DEFAULT_BOARD', 'DEFAULT_BOARD_NAME', 'BOARD_NAME_MAX', 'CHART_TITLE_MAX', 'BOARD_MAX_CHARTS', 'liveBoards', 'boardName', 'boardOptions',
      'boardForKey', 'boardNameError', 'boardCharts', 'deleteBoardWords', 'moveChart', 'phoneSpans', 'placeChart', 'chartPickList',
      'archivedChartable', 'chartRefusal', 'chartKinds', 'RANGES', 'PERIODS', 'AGGREGATIONS', 'STATS', 'ratePeriod', 'statOptions',
      'goalRate', 'rateFigure', 'hasGoalLine', 'defaultDraft', 'draftFromWidget', 'draftFields', 'sourceOptions', 'leadStat', 'lineGoalTop',
      'barGoalTop', 'heatmapColumns', 'widgetTile',
    ])
    const r = random(9602 + seed)
    const constants = {
      defaultBoard: D.DEFAULT_BOARD, defaultBoardName: D.DEFAULT_BOARD_NAME, boardNameMax: D.BOARD_NAME_MAX, chartTitleMax: D.CHART_TITLE_MAX,
      boardMaxCharts: D.BOARD_MAX_CHARTS, ranges: D.RANGES, periods: D.PERIODS, aggregations: D.AGGREGATIONS, stats: D.STATS,
      kinds: [undefined, 'line', 'area', 'bar', 'heatmap', 'stat', 'distribution'].map((c) => ({ current: c, kinds: D.chartKinds(c) })),
    }

    // Boards: the Select, a key, names.
    const TITLES = ['Garden', 'garden', ' Garden ', '', '  ', 'Your trackers', 'Weekly review', 'Café', 'Café', ABSENT]
    const CREATED = ['2026-10-08T21:00:00Z', '2026-09-28T21:00:00Z', '2026-09-28T21:00:00Z', '', ABSENT, '2026-01-01T00:00:00.000Z']
    const NAMES = ['', '   ', 'Garden', ' garden ', 'GARDEN', 'Old', 'your trackers', 'YOUR TRACKERS ', 'Café', 'x'.repeat(200), 'x'.repeat(201), '😀'.repeat(200), '😀'.repeat(201), 'New one']
    const boards = []
    for (let i = 0; i < 40 * times; i++) {
      const list = Array.from({ length: r.int(0, 5) }, (_, k) => board(r.pick([`b${k}`, `b${k}`, `a${k}`, `B${k}`]), r.pick(TITLES), r.pick(CREATED), r.chance(0.2) ? { archivedAt: '2026-02-01T00:00:00Z' } : {}))
      const keys = [...list.map((d) => d.rkey), ...(list.length ? [list[0].uri] : []), '', null, 'nope']
      const selves = [null, list[0]?.uri ?? null, list[1]?.uri ?? null]
      boards.push(clean({
        list,
        live: D.liveBoards(list).map((d) => list.indexOf(d)),
        options: D.boardOptions(list),
        names: list.map((d) => D.boardName(d)),
        forKey: keys.map((k) => [k, list.indexOf(D.boardForKey(list, k))]),
        errors: NAMES.map((n) => selves.map((s) => D.boardNameError(n, list, s))),
      }))
    }
    const emptyName = D.boardName(null)

    // A board's charts, in order.
    const charts = []
    for (let i = 0; i < 30 * times; i++) {
      const me = `at://${DID}/${NS}.dashboard/me`
      const pool = Array.from({ length: r.int(0, 6) }, (_, k) => ({
        uri: `at://${DID}/${NS}.dashboard.widget/w${k}`, rkey: `w${k}`,
        value: obj([['dashboard', r.pick([me, me, `at://${DID}/${NS}.dashboard/other`, ABSENT])], ['type', 'stat'], ['createdAt', r.pick(['1', '2', '3', '9', '', ABSENT])]]),
      }))
      const listed = [...r.some(pool.map((w) => w.uri), 0.6), ...(r.chance(0.3) ? [`at://${DID}/${NS}.dashboard.widget/gone`] : []), ...(r.chance(0.15) && pool.length ? [pool[0].uri] : [])]
      const d = { uri: me, rkey: 'me', value: { title: 'Me', widgets: listed, createdAt: '' } }
      charts.push(clean({ widgets: pool, listed, order: D.boardCharts(d, pool).map((w) => pool.indexOf(w)) }))
    }
    const noBoard = D.boardCharts(null, []).length

    const words = []
    for (const title of ['Garden', '', 'Weekly review']) for (const count of [0, 1, 2, 5, 100]) words.push({ title, count, words: D.deleteBoardWords(board('x', title, ''), count) })

    const ORDER = ['a', 'b', 'c', 'n', 'é', 'é']
    const moves = []
    for (let i = 0; i < 40 * times; i++) {
      const order = r.some(ORDER, 0.6)
      if (r.chance(0.2)) order.push(r.pick(ORDER))
      const uri = r.pick([...order, 'x'])
      const dir = r.pick([-1, 1, -2, 2, 0])
      const index = r.pick([-1, 0, 1, 2, 9])
      moves.push({ order, uri, dir, index, moved: D.moveChart(order, uri, dir), placed: D.placeChart(order, uri, index) })
    }
    const spans = []
    for (let i = 0; i < 30 * times; i++) {
      const wides = Array.from({ length: r.int(0, 7) }, () => r.chance(0.5))
      spans.push({ wides, spans: D.phoneSpans(wides) })
    }

    // Which trackers, which board; the sheet's choices; the rate.
    const trackers = Array.from({ length: 70 * times }, (_, i) => randomChartTracker(r, i))
    const pub = board('pub', 'Weekly', '')
    const BOARDS = [pub, { ...pub, space: SPACE_SELF }, { ...pub, space: SPACE_GROUP }, null]
    const TYPES = ['line', 'area', 'bar', 'heatmap', 'stat', 'distribution', 'nonsense', undefined]
    const CFGS = [{}, { stat: 'average' }, { stat: 'rate' }, { stat: 'nonsense' }, { basis: 'field', fieldKey: 'reps' }, { basis: 'rollup', fieldKey: 'volume' }, { basis: 'count' }, { basis: 'xyz' }]
    const sheet = {
      pick: D.chartPickList(trackers).map((t) => trackers.indexOf(t)),
      archived: D.archivedChartable(trackers),
      none: [D.chartPickList(null).length, D.archivedChartable(null), D.chartRefusal(null, pub), D.ratePeriod(null), D.defaultDraft(null)],
      trackers: trackers.map((t) => clean({
        refusals: BOARDS.map((b) => D.chartRefusal(t, b)),
        period: D.ratePeriod(t),
        stats: D.statOptions(t).map((o) => [o.value, o.label]),
        draft: D.defaultDraft(t),
        sources: D.sourceOptions(t),
        lead: TYPES.map((type) => CFGS.map((cfg) => D.leadStat(t, type, cfg)).join(' ')),
      })),
    }

    const geometry = {
      line: [],
      bar: [],
      heat: [],
    }
    for (const goal of [null, 0, 5, 10, -3, 12, 2.5, 1e-9]) for (const [lo, hi] of [[0, 10], [3, 3], [1, 5], [-2, 2], [10, 0]]) geometry.line.push([goal, lo, hi, D.lineGoalTop(goal, lo, hi)])
    for (const goal of [null, 0, 20, 40, 80, -5, 2.5]) for (const top of [40, 0, -1, 1e-9, 3]) geometry.bar.push([goal, top, D.barGoalTop(goal, top)])
    for (let i = 0; i < 30 * times; i++) {
      const cells = Array.from({ length: r.int(0, 16) }, (_, k) => obj([
        ['key', `k${k}`], ['weekday', r.pick([0, 1, 2, 3, 4, 5, 6, 0])], ['value', maybe(r, [0, 1, 2, 3, 4, 7.5, 8, 0.1], 0.2)], ['today', r.chance(0.1)], ['future', r.chance(0.2)],
      ]))
      const h = D.heatmapColumns(cells)
      geometry.heat.push(clean({ cells, top: h.top, cols: h.cols }))
    }

    const rates = []
    for (let i = 0; i < 130 * times; i++) {
      const t = trackers[r.int(0, trackers.length - 1)]
      const nowIso = r.pick(MOMENTS)
      const now = new Date(nowIso)
      const entries = randomChartEntries(r, t, now, i)
      const rate = run(fail, `goalRate ${i}`, () => D.goalRate(t, entries, now))
      const fig = D.rateFigure(t, entries, now)
      rates.push(clean({ t: trackers.indexOf(t), now: now.toISOString(), entries, rate, figure: fig, goalLine: D.hasGoalLine(t, entries, now) }))
    }

    const drafts = []
    for (let i = 0; i < 60 * times; i++) {
      const t = r.chance(0.05) ? null : trackers[r.int(0, trackers.length - 1)]
      const nowIso = r.pick(MOMENTS)
      const w = r.chance(0.1) ? null : randomWidget(r, t, null)
      const back = D.draftFromWidget(w, t)
      const edited = { ...back, title: r.pick([back.title, '  Run  ', '', 'Weekly distance']), showGoal: r.pick([back.showGoal, true]), rangeDays: r.pick([back.rangeDays, 0, 30]) }
      const fields = await atClock(nowIso, () => [D.draftFields(back, t), D.draftFields(edited, t)])
      // What updateWidget makes of each over the stored chart (`{ ...cur.value, ...fields }`, before its
      // $type and updatedAt): a blank title's `undefined` takes the stored one off.
      const saved = w ? fields.map((f) => ({ ...w.value, ...f })) : undefined
      drafts.push(clean({ t: t ? trackers.indexOf(t) : null, now: new Date(nowIso).toISOString(), widget: w, back, edited, fields, saved }))
    }

    return {
      boards: {
        about:
          "dashboard.js in Europe/London, en-US. constants: the limits, RANGES, PERIODS, AGGREGATIONS, STATS and chartKinds(current). emptyName: boardName(null). boards: for a drawn list, liveBoards (places in list), boardOptions, boardName of each, boardForKey as [key, place] (-1 none) and boardNameError(name, list, self) for each name of `names` and each self (null, the first board's URI, the second's). charts: boardCharts(me, widgets) as places, `listed` the board's widgets list; noBoard: boardCharts(null, []).length. words: deleteBoardWords. moves: moveChart(order, uri, dir) and placeChart(order, uri, index). spans: phoneSpans. geometry: lineGoalTop [goal, lo, hi, top], barGoalTop [goal, top, at], heatmapColumns of drawn cells.",
        zone: 'Europe/London',
        constants,
        emptyName,
        boards,
        names: NAMES,
        charts,
        noBoard,
        words,
        moves,
        spans,
        geometry,
      },
      rates: {
        about:
          "dashboard.js in Europe/London, en-US, over drawn trackers (a tracker in a row is its place in `trackers`). sheet: chartPickList and archivedChartable (places); `none`: chartPickList(null).length, archivedChartable(null), chartRefusal(null, a public board), ratePeriod(null), defaultDraft(null); and for each tracker chartRefusal on a public board, one in the personal space, one in a group space and none; ratePeriod; statOptions as [value, label]; defaultDraft; sourceOptions; leadStat(t, type, cfg) for the types of `types` (null: none given) and the configs of `configs`, a row a type. rates: goalRate, rateFigure and hasGoalLine of a tracker (t) over drawn entries at now. drafts: draftFromWidget(widget, tracker) as back, an edit of it, and draftFields of both with the clock pinned at now (t null: no tracker), and, for a drawn widget, `saved`: the stored chart with each spread over it as trackerStore.updateWidget spreads it (a blank title's undefined takes the stored title off).",
        zone: 'Europe/London',
        trackers,
        types: TYPES.map((x) => x ?? null),
        configs: CFGS,
        sheet,
        rates,
        drafts,
      },
    }
  })()
}

function tilesFixture(load, fail, atClock, { times, seed } = ONCE) {
  return (async () => {
    const D = await load('src/utils/dashboard.js')
    const r = random(9603 + seed)
    const pool = []
    for (let k = 0; k < 60 * times; k++) {
      const tracker = k === 0 ? null : randomChartTracker(r, k)
      pool.push({ tracker, moment: r.pick(MOMENTS) })
    }
    const tiles = []
    for (let i = 0; i < 200 * times; i++) {
      const t = r.chance(0.04) ? 0 : r.int(1, pool.length - 1)
      const { tracker } = pool[t]
      const nowIso = r.pick(MOMENTS)
      const now = new Date(nowIso)
      const entries = randomChartEntries(r, tracker, now, i)
      const widget = randomWidget(r, tracker, `at://${DID}/${NS}.dashboard/b`)
      const tile = await atClock(nowIso, () => run(fail, `widgetTile ${i}`, () => D.widgetTile(widget, tracker, entries, now)))
      tiles.push(clean({ t, now: now.toISOString(), widget, entries, tile: { ...tile, chart: chartOut(tile.chart) } }))
    }

    // The preview account's boards at its moment (check-sharing's `dashboards` variant).
    const { buildFixture, PREVIEW_DID, ARTBOARD_NOW } = await load('scripts/preview/fixture.mjs')
    const now = new Date(ARTBOARD_NOW)
    const st = buildFixture(PREVIEW_DID, now, { variant: 'dashboards' }).snapshot
    const preview = []
    for (const w of st.widgets) {
      const tracker = st.trackers.find((t) => t.uri === w.value.tracker) || null
      const tile = await atClock(now, () => D.widgetTile(w, tracker, (tracker && st.entriesByTracker[tracker.uri]) || [], now))
      preview.push(clean({ widget: w.uri, tile: { ...tile, chart: chartOut(tile.chart) } }))
    }

    return {
      about:
        "dashboard.js#widgetTile(widget, tracker, entries, now) in Europe/London, en-US, the clock pinned at now. pool: drawn trackers of every substrate (the first is none: a deleted tracker). tiles: drawn widgets of every type, range, period, reduction, stat, goal line, dataset basis and field key (an unknown one of each included), each naming a tracker of the pool by its place (t), with drawn entries about now. A calendar's chart is written short: its column sizes, first and last keys, every cell's step, today's place, how many days are to come and the [place, value] of its days with a value. preview: widgetTile of every widget of preview-london-2026-10-18T2020.json's `dashboards` variant, at its moment, by the widget's URI, with its tracker's entries.",
      zone: 'Europe/London',
      pool: pool.map((p) => clean(p.tracker)),
      tiles,
      previewAt: now.toISOString(),
      preview,
    }
  })()
}

/* ---- registration ---------------------------------------------------------------- */

const FIXTURES = {
  'js-boards-groups': { run: async (load, fail, atClock, more) => ({ ...(await groupsFixture(load, fail, more)), folders: undefined }), depth: 2 },
  'js-boards-folders': { run: async (load, fail, atClock, more) => (await groupsFixture(load, fail, more)).folders, depth: 2 },
  'js-boards-dashboards': { run: async (load, fail, atClock, more) => (await dashboardsFixture(load, fail, atClock, more)).boards, depth: 2 },
  'js-boards-rates': { run: async (load, fail, atClock, more) => (await dashboardsFixture(load, fail, atClock, more)).rates, depth: 2 },
  'js-boards-tiles': { run: (load, fail, atClock, more) => tilesFixture(load, fail, atClock, more), depth: 2 },
}

export default function register({ fixture, load, fail, atClock, LONDON }) {
  for (const [name, { run: build, zone = LONDON, depth = 2 }] of Object.entries(FIXTURES)) fixture(name, () => build(load, fail, atClock), { zone, depth })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws from seeds moved on by `seed`. Nothing here writes a file.
 * A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs the Swift suites with
 * TRACKERKIT_BOARDS_FIXTURES naming that folder (JSBoardsFixture.swift).
 * Run it with TZ=Europe/London. `load` is import() of a path from the repo
 * root, `fail` throws, and `atClock` pins the clock as the tool's does.
 */
export const names = Object.keys(FIXTURES)
export function build(name, { load, fail, atClock, times = 1, seed = 0 }) {
  return FIXTURES[name].run(load, fail, atClock, { times, seed })
}
