// F-challenges (06 §5.4, §5.15, §2.9; unit 2l of K2.8, its first part): what
// the web's own code answers for the engagement gate, the challenge model,
// a challenge's readings and the notes on one, so the Swift ports
// (Util/Social/Engagement.swift, Challenges/Challenge.swift,
// Challenges/ChallengeReadings.swift and Groups/GroupsNotes.swift) are
// checked against the JS row by row.
//
//   js-challenges-engagement.json    engagement.js: every export
//   js-challenges-model.json         challenge.js: every export, in London
//   js-challenges-compatible.json    challenge.js#compatibleTrackers over drawn challenges and trackers
//   js-challenges-readings.json      challengeView.js: every export, in London and en_US
//   js-challenges-readings-gb.json   challengeView.js's dates again, in en_GB
//   js-challenges-new-york.json      the dates, the window and the lifecycle in America/New_York
//   js-challenges-notes.json         groupsNotes.js: every export
//
// Every case is either on a list of awkward inputs or drawn from a seeded
// generator (mulberry32), so a second run writes the same bytes. Nothing
// reads the clock or Math.random: every `now` is on a list.
//
// How values are spelled, because JSON cannot hold them all:
// - an argument or a key the JS was not given (`undefined`) is a key left
//   out; where the Swift side reads `undefined` and `null` alike (a mode, a
//   DID, an edge), `undefined` is written `null`;
// - a number is itself when it is whole, else the 16 hex digits of its bits
//   (as js-goals-*.json spell one), so NaN, -0 and a fraction survive;
// - a status's `current` or `target` the JS held as no number (`undefined`,
//   a string) is written as the number `Number(x)` made of it, NaN for both:
//   the readings read nothing else of it;
// - an id generateRkey() made (a TID) is `*new*`, what the Swift side's
//   `newId` hands out.
// The Swift suites that read these are EngagementTests, ChallengeTests,
// ChallengeReadingsTests and GroupsTests (JSChallengesFixture.swift).

const NS = 'to.atpota.tracker'
const DID = 'did:plc:alex'
const MIRA = 'did:plc:mira'
const SPACE = `at://${DID}/space/${NS}.personal/self`
const GROUP = `at://${DID}/space/${NS}.group/3kgroup`
const OTHER_GROUP = `at://${MIRA}/space/${NS}.group/3kother`
const NEW = '*new*'
const TID = /^[234567a-z]{13}$/
const NEW_YORK = 'America/New_York'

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
  return { next, int, pick, chance: (p) => next() < p }
}

const ONCE = { times: 1, seed: 0 }

const view = new DataView(new ArrayBuffer(8))
const bitsOf = (x) => {
  view.setFloat64(0, x)
  return view.getBigUint64(0).toString(16).padStart(16, '0')
}
// A number as the fixtures spell it; null for null and undefined.
const num = (x) => (x == null ? null : Number.isInteger(x) && Math.abs(x) <= 2 ** 53 && !Object.is(x, -0) ? x : bitsOf(x))
// A value with the keys whose value is undefined left out, as JSON writes it.
const json = (v) => (v === undefined ? undefined : JSON.parse(JSON.stringify(v)))
// A row with the keys whose value is undefined left out, in the order given.
const row = (fields) => Object.fromEntries(Object.entries(fields).filter(([, v]) => v !== undefined))
// The ids generateRkey made as `*new*`, -0 as 0, undefined keys left out.
function renew(v) {
  if (typeof v === 'number') return Object.is(v, -0) ? 0 : v
  if (Array.isArray(v)) return v.map(renew)
  if (v && typeof v === 'object') {
    const out = {}
    for (const [k, x] of Object.entries(v)) {
      if (x === undefined) continue
      out[k] = k === 'id' && typeof x === 'string' && TID.test(x) ? NEW : renew(x)
    }
    return out
  }
  return v
}

// Stops when a module exports a name this file does not read, so a new
// function cannot go unported unnoticed.
function readsAll(fail, file, module, read) {
  for (const name of Object.keys(module)) if (!read.includes(name)) fail(`${file} exports ${name}, which challenges.mjs does not read: add its rows, and its port`)
  for (const name of read) if (!(name in module)) fail(`${file} no longer exports ${name}`)
}

/* ---- the social fixture (check-social-models.mjs) --------------------------- */

const T = (substrate, rkey, value, { did = DID, space = null } = {}) => ({
  substrate,
  uri: space ? `${space}/${did}/${NS}.${substrate}/${rkey}` : `at://${did}/${NS}.${substrate}/${rkey}`,
  rkey,
  ...(space ? { space } : {}),
  value: { $type: `${NS}.${substrate}`, visibility: 'public', createdAt: '2026-09-01T08:00:00.000Z', ...value },
})
const E = (t, rkey, value) => ({
  uri: t.space ? `${t.space}/${DID}/${NS}.entry/${rkey}` : `at://${DID}/${NS}.entry/${rkey}`,
  rkey,
  value: { $type: `${NS}.entry`, tracker: t.uri, trackerKind: t.substrate, visibility: t.value.visibility, ...value },
})
const at = (day, hh, mm) => new Date(2026, 9, day, hh, mm).toISOString()

function socialFixture() {
  const run = T('number', 'run', { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, color: 'brick', goal: { type: 'reach', aggregation: 'sum', targetValue: 2000, period: 'week' } })
  const water = T('number', 'water', { name: 'Water', inputMethod: 'counter', unit: 'glasses', scale: 0, color: 'slate' })
  const stretch = T('number', 'stretch', { name: 'Stretch', inputMethod: 'toggle', scale: 0 })
  const mood = T('number', 'mood', { name: 'Mood', inputMethod: 'rating', scale: 0, rating: { min: 1, max: 5 }, visibility: 'unlisted' })
  const read = T('time', 'read', { name: 'Reading', inputMethod: 'clock', categories: ['Papers', 'Novel'], color: 'plum' })
  const garden = T('list', 'garden', { name: 'Garden log', inputMethod: 'note' })
  const lifts = T('dataset', 'lifts', {
    name: 'Lifts',
    inputMethod: 'form',
    fields: [{ key: 'exercise', label: 'Exercise', type: 'text' }, { key: 'reps', label: 'Reps', type: 'number', scale: 0 }],
    rollups: [{ key: 'volume', label: 'Volume', expr: 'reps * 2' }],
  })
  const shed = T('project', 'shed', {
    name: 'Shed',
    milestones: [
      { id: 'm1', title: 'Pour the base', done: true, doneAt: at(17, 15, 0), order: 0 },
      { id: 'm2', title: 'Walls', order: 1 },
    ],
  })
  const secret = T('number', 'secret', { name: 'Secret', inputMethod: 'value', unit: 'mg', scale: 0 }, { space: SPACE })
  const entriesByTracker = {
    [run.uri]: [
      E(run, 'r1', { date: '2026-10-17', value: 84, createdAt: at(17, 7, 40) }),
      E(run, 'r2', { date: '2026-10-18', value: 59, createdAt: at(18, 7, 40), note: 'Canal loop' }),
      E(run, 'r3', { date: '2026-10-16', value: 50, createdAt: at(16, 7, 40), visibility: 'unlisted' }),
      E(run, 'r4', { date: '2026-10-10', value: 30, createdAt: at(10, 7, 40), backfill: true }),
    ],
    [water.uri]: [E(water, 'w1', { date: '2026-10-18', value: 6, createdAt: at(18, 12, 0) })],
    [stretch.uri]: [E(stretch, 's1', { date: '2026-10-18', value: 1, createdAt: at(18, 8, 0) }), E(stretch, 's2', { date: '2026-10-17', value: 0, createdAt: at(17, 8, 0) })],
    [mood.uri]: [E(mood, 'm1', { date: '2026-10-18', value: 4, createdAt: at(18, 20, 0) })],
    [read.uri]: [
      E(read, 't1', { date: '2026-10-18', value: 3960, startedAt: at(18, 18, 0), endedAt: at(18, 19, 6), choice: 'Papers', createdAt: at(18, 19, 6) }),
      E(read, 't2', { date: '2026-10-17', value: 2520, startedAt: at(17, 21, 0), endedAt: at(17, 21, 42), choice: 'Novel', createdAt: at(17, 21, 42) }),
    ],
    [garden.uri]: [
      E(garden, 'g1', { date: '2026-10-18', value: 1, title: 'Beds', note: 'Canal loop, finally dry', createdAt: at(18, 16, 0) }),
      E(garden, 'g2', { date: '2026-10-15', value: 1, note: 'Mulched', createdAt: at(15, 16, 0) }),
      E(garden, 'g3', { date: '2026-10-14', value: 1, createdAt: at(14, 16, 0) }),
    ],
    [lifts.uri]: [E(lifts, 'l1', { date: '2026-10-17', fields: [{ key: 'exercise', text: 'Squat' }, { key: 'reps', value: 5 }], note: 'Felt good', createdAt: at(17, 18, 0) })],
    [secret.uri]: [E(secret, 'x1', { date: '2026-10-18', value: 3, createdAt: at(18, 9, 0) })],
  }
  const trackers = [run, water, stretch, mood, read, garden, lifts, shed, secret]
  return { run, water, stretch, mood, read, garden, lifts, shed, secret, trackers, entriesByTracker }
}

/* ---- engagement ------------------------------------------------------------- */

const ME = 'did:plc:me'
const ENTRY = `at://${DID}/${NS}.entry/r2`
const OTHER_ENTRY = `at://${DID}/${NS}.entry/r9`
// A mode as a record or a picker may hold one: the five, then what is none of them.
const MODES = ['everyone', 'followers', 'following', 'mutuals', 'nobody', 'bogus', null, undefined, '', 'Everyone', ' everyone', 'nobody ', 'inherit', 'FOLLOWERS', 'mutualś', 'everyone​']

async function engagementFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const G = await load('src/utils/engagement.js')
  readsAll(fail, 'engagement.js', G, [
    'ENGAGEMENT_MODES', 'DEFAULT_ENGAGEMENT', 'ENGAGEMENT_OPTIONS', 'engagementLabel', 'effectiveEngagement', 'engagementToSave', 'engagementOptions',
    'canEngage', 'needsOwnerEdge', 'needsViewerEdge', 'FOLLOWS_UNKNOWN', 'FOLLOW_WAITS', 'engagementBlockedReason', 'likeCountWithLocal',
  ])
  const spell = (m) => (m === undefined ? null : m)

  // Each mode through every reader of one.
  const modes = MODES.map((m) => ({
    m: spell(m),
    label: G.engagementLabel(m),
    save: G.engagementToSave(m),
    ownerEdge: G.needsOwnerEdge(m),
    viewerEdge: G.needsViewerEdge(m),
    reason: G.engagementBlockedReason(m),
    picker: G.engagementOptions(m).map((o) => [o.value, o.label]),
  }))

  // effectiveEngagement of `{ value: { engagement: v }, engagement: i }`.
  const effective = []
  for (const v of MODES) for (const i of ['nobody', null, undefined, 'bogus']) effective.push(row({ v: spell(v), i: spell(i), r: G.effectiveEngagement({ value: { engagement: v }, engagement: i }) }))
  effective.push({ v: null, i: null, r: G.effectiveEngagement(null), none: true })

  // The 49 cells of 06 §2.10's table: the five modes, an unknown and a
  // missing one, against every pair of edges.
  const cols = [[true, true], [true, false], [false, true], [false, false], [true, null], [null, true], [null, null]]
  const tableModes = ['everyone', 'followers', 'following', 'mutuals', 'nobody', 'bogus', null]
  const table = tableModes.map((mode) => cols.map(([vfo, ofv]) => G.canEngage({ ownerDid: 'did:o', viewerDid: 'did:v', mode, rel: { viewerFollowsOwner: vfo, ownerFollowsViewer: ofv } })))

  // canEngage over owners, viewers, modes and edges.
  const owners = [MIRA, ME, null, undefined, '']
  const viewers = [ME, MIRA, null, undefined, '', 'did:plc:Me', `${ME} `]
  const rels = [null, undefined, {}, { viewerFollowsOwner: true, ownerFollowsViewer: true }, { viewerFollowsOwner: true, ownerFollowsViewer: false }, { viewerFollowsOwner: false, ownerFollowsViewer: true }, { viewerFollowsOwner: true }, { ownerFollowsViewer: true }, { viewerFollowsOwner: null, ownerFollowsViewer: true }, { viewerFollowsOwner: true, ownerFollowsViewer: null }]
  const gateModes = ['everyone', 'followers', 'following', 'mutuals', 'nobody', 'bogus', null, undefined, '']
  const gate = []
  owners.forEach((o, oi) => viewers.forEach((v, vi) => gateModes.forEach((m, mi) => rels.forEach((r, ri) => {
    gate.push([oi, vi, mi, ri, G.canEngage({ ownerDid: o, viewerDid: v, mode: m, rel: r })])
  }))))

  // likeCountWithLocal: the bench's rows, then drawn ones.
  const likes = []
  const like = (item, subjects, uri, opts) => {
    const list = subjects.map((s) => (s === null ? { value: {} } : { value: { subject: s } }))
    const r = opts === undefined ? (uri === undefined ? G.likeCountWithLocal(item, list) : G.likeCountWithLocal(item, list, uri)) : G.likeCountWithLocal(item, list, uri, opts)
    likes.push(row({ item: item === null ? null : json(item), likes: subjects, uri, known: opts?.known, unliked: opts?.unliked ? [...opts.unliked] : opts?.unliked === null ? null : undefined, r }))
  }
  const L = [ENTRY]
  like({ uri: ENTRY, likeCount: 2, likedByMe: false }, L)
  like({ uri: ENTRY, likeCount: 3, likedByMe: true }, L)
  like({ uri: ENTRY, likeCount: 3, likedByMe: true }, [])
  like({ uri: ENTRY, likeCount: 0, likedByMe: true }, [])
  like({ likeCount: 1 }, L, ENTRY)
  like(null, [])
  const indexed = { uri: ENTRY, likeCount: 3, likedByMe: true }
  like(indexed, [], ENTRY, { known: false })
  like(indexed, [], ENTRY, { known: false, unliked: new Set([ENTRY]) })
  like(indexed, L, ENTRY, { known: false, unliked: new Set([ENTRY]) })
  like({ uri: ENTRY, likeCount: 3, likedByMe: false }, [], ENTRY, { known: false })
  like({ likeCount: 3, likedByMe: true }, [], undefined, { known: false })
  like({ likeCount: 3, likedByMe: true }, [], ENTRY, { known: false })
  const r = random(301 + seed)
  const counts = [undefined, null, 0, 1, 2, 3, 7, -1, 1000]
  const flags = [undefined, null, true, false]
  const uris = [ENTRY, OTHER_ENTRY, '', undefined]
  for (let i = 0; i < 260 * times; i++) {
    const item = r.chance(0.06) ? null : row({ uri: r.pick(uris), likeCount: r.pick(counts), likedByMe: r.pick(flags) })
    const subjects = r.pick([[], [], [ENTRY], [OTHER_ENTRY], [ENTRY, ENTRY], [null], [OTHER_ENTRY, ENTRY], ['']])
    const uri = r.chance(0.5) ? undefined : r.pick([ENTRY, OTHER_ENTRY, '', null])
    const opts = r.chance(0.25) ? undefined : row({ known: r.pick([true, false, false]), unliked: r.pick([undefined, null, new Set(), new Set([ENTRY]), new Set([OTHER_ENTRY]), new Set([''])]) })
    like(item, subjects, uri, opts)
  }

  return {
    about:
      'engagement.js. modes: for each mode m (null for null and undefined alike), engagementLabel, engagementToSave, needsOwnerEdge, needsViewerEdge, engagementBlockedReason, and engagementOptions(m) as [value, label]. effective: effectiveEngagement({ value: { engagement: v }, engagement: i }) (none: of null). options: ENGAGEMENT_OPTIONS. tables: FOLLOWS_UNKNOWN and FOLLOW_WAITS. table: 06 §2.10\'s 49 cells, canEngage for owner did:o and viewer did:v, a row per mode of tableModes and a column per [viewerFollowsOwner, ownerFollowsViewer] of cols. gate: [owner, viewer, mode, rel, canEngage], each the place in its list (null for null and undefined; a rel with a key left out). likes: likeCountWithLocal(item, likes, uri, { known, unliked }): likes as subjects (null: a like with none), uri left out where the JS took the default, unliked as a list.',
    modes,
    effective,
    options: G.ENGAGEMENT_OPTIONS,
    tables: { followsUnknown: G.FOLLOWS_UNKNOWN, followWaits: G.FOLLOW_WAITS },
    tableModes,
    cols,
    table,
    owners: owners.map(spell),
    viewers: viewers.map(spell),
    gateModes: gateModes.map(spell),
    rels: rels.map((x) => (x === undefined ? null : x)),
    gate,
    likes,
  }
}

/* ---- the challenge model ---------------------------------------------------- */

const CH = (value, { uri = `at://${MIRA}/${NS}.challenge/c1`, space } = {}) => row({ uri, rkey: uri.split('/').pop(), space, value: { name: 'X', visibility: 'public', ...value } })

// Columns and totals a dataset tracker or a template may hold.
const COLUMNS = [
  { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
  { key: 'reps', label: 'Reps', type: 'text' },
  { key: 'reps' },
  { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 },
  { key: 'weight', type: 'number', unit: ' KG ', scale: '1' },
  { key: 'weight', type: 'number', unit: 'lb', scale: 1 },
  { key: 'weight', type: 'number', unit: 'kg', scale: 2 },
  { key: 'feel', type: 'rating', rating: { min: 1, max: 5 } },
  { key: 'feel', type: 'rating' },
  { key: 'feel', type: 'rating', rating: { min: 1, max: 10 } },
  { key: 'feel', type: 'rating', rating: { min: null, max: 5 } },
  { key: 'exercise', label: 'Exercise', type: 'text' },
  { label: 'No key', type: 'number' },
  { key: 5, type: 'number' },
  null,
]
const TOTALS = [
  { key: 'volume', label: 'Volume', expr: 'reps * weight' },
  { key: 'volume', expr: 'reps*weight' },
  { key: 'volume', expr: ' reps *\tweight ' },
  { key: 'volume', expr: 'reps + weight' },
  { key: 'volume', expr: 'reps * 2' },
  { key: 'volume', expr: 'reps * (' },
  { key: 'volume', expr: 'reps * mystery' },
  { key: 'volume', expr: '' },
  { key: 'volume' },
  { key: 'total', expr: 'weight' },
  { key: 'load', expr: 'feel * reps' },
  null,
]
const INPUTS = [undefined, undefined, null, '', 'value', 'counter', 'toggle', 'rating', 'timer', 'clock', 'note', 'composer', 'choice', 'form', 'scorecard', 'bogus', 'Value']
const UNITS = [undefined, undefined, null, '', 'km', 'km', ' KM ', 'Km', 'mi', 'glasses', 'kg', ' km　', 'Ḱm']
const SCALES = [undefined, undefined, null, 0, 0, 1, 1, 2, '1', ' 1 ', 2.5, 9, -3, 'x', true, [1]]
const RATINGS = [undefined, null, { min: 1, max: 5 }, { min: 1, max: 10 }, { min: '1', max: '5' }, { min: null, max: 5 }, {}, { min: 1, max: 5, labels: ['Bad', 'Meh', 'OK', 'Good', 'Great'] }, { min: 'x' }, { min: 0, max: 4 }, 'stars']
const GOALS = [
  undefined, null, {}, { type: null }, { type: '' },
  { type: 'reach' }, { type: 'reach', aggregation: 'sum' }, { type: 'reach', aggregation: 'mean' }, { type: 'reach', aggregation: 'latest' }, { type: 'reach', aggregation: 'median' },
  { type: 'reach', aggregation: '' }, { type: 'reach', basis: 'count' }, { type: 'reach', basis: 'count', aggregation: 'mean' },
  { type: 'reach', basis: 'field', key: 'reps', aggregation: 'sum' }, { type: 'reach', basis: 'field', key: 'weight', aggregation: 'sum' },
  { type: 'reach', basis: 'field', key: 'feel', aggregation: 'mean' }, { type: 'reach', basis: 'rollup', key: 'volume', aggregation: 'sum' },
  { type: 'reach', basis: 'rollup', key: 'tonnage', aggregation: 'sum' }, { type: 'reach', basis: 'field', key: '' }, { type: 'reach', basis: 'field' },
  { type: 'streak', cadence: { frequency: 'daily' } }, { type: 'limit', targetValue: 3 }, { type: 'range', min: 1, max: 4 }, { type: 'Reach' }, 'reach',
]
const SPACES = [null, null, null, SPACE, GROUP, '']
const VISIBILITIES = ['public', 'public', 'public', 'unlisted', undefined, null, 'Public']
const SUBSTRATES = ['number', 'number', 'time', 'list', 'dataset', 'dataset', 'project', 'game']

function drawColumns(r) {
  const n = r.int(0, 4)
  const out = []
  for (let i = 0; i < n; i++) out.push(r.pick(COLUMNS))
  return out
}

function drawTotals(r) {
  const n = r.int(0, 2)
  const out = []
  for (let i = 0; i < n; i++) out.push(r.pick(TOTALS))
  return out
}

// A tracker of any substrate, most of them near what a challenge asks for.
function drawTracker(r, i) {
  const substrate = r.pick(SUBSTRATES)
  const space = r.pick(SPACES)
  const value = row({
    name: `t${i}`,
    inputMethod: r.pick(INPUTS),
    unit: r.pick(UNITS),
    scale: r.pick(SCALES),
    rating: r.chance(0.4) ? r.pick(RATINGS) : undefined,
    goal: r.chance(0.6) ? r.pick(GOALS) : undefined,
    fields: substrate === 'dataset' || r.chance(0.05) ? drawColumns(r) : undefined,
    rollups: substrate === 'dataset' && r.chance(0.7) ? drawTotals(r) : undefined,
    visibility: r.pick(VISIBILITIES),
    archivedAt: r.chance(0.08) ? r.pick(['2026-10-01T00:00:00Z', '', 0, 'yes']) : undefined,
  })
  return space ? T(substrate, `d${i}`, value, { space }) : T(substrate, `d${i}`, value)
}

// A challenge whose template is near the trackers.
function drawChallenge(r, i) {
  const substrate = r.chance(0.04) ? r.pick([undefined, null, '', 'hologram']) : r.pick(SUBSTRATES)
  const where = r.pick(['public', 'public', 'public', 'group', 'group-keyed', 'personal'])
  const space = where === 'group' || where === 'group-keyed' ? GROUP : where === 'personal' ? SPACE : null
  const uri = space ? `${space}/${MIRA}/${NS}.challenge/c${i}` : `at://${MIRA}/${NS}.challenge/c${i}`
  const template = r.chance(0.06)
    ? r.pick([undefined, null, 'value', []])
    : row({
        inputMethod: r.pick(INPUTS),
        unit: r.pick(UNITS),
        scale: r.pick(SCALES),
        rating: r.chance(0.3) ? r.pick(RATINGS) : undefined,
        fields: substrate === 'dataset' && r.chance(0.75) ? [...COLUMNS.slice(0, 1), ...drawColumns(r)] : undefined,
        rollups: substrate === 'dataset' && r.chance(0.6) ? drawTotals(r) : undefined,
      })
  const value = row({ substrate, goal: r.chance(0.85) ? r.pick(GOALS) : undefined, template, visibility: r.pick(VISIBILITIES) })
  return CH(value, { uri, space: where === 'group-keyed' ? GROUP : undefined })
}

// The rows of check-social-models' two compatibleTrackers groups, as
// challenges over pools, so the bench's cases are rows here too.
function benchCompatible(S) {
  const ch = (value, uri = `at://${MIRA}/${NS}.challenge/c1`, space = null) => ({ uri, ...(space ? { space } : {}), value: { name: 'Autumn kilometres', startDate: '2026-10-01', endDate: '2026-10-31', visibility: 'public', ...value } })
  const { run, water, stretch, mood, garden, lifts, shed, trackers } = S
  const out = []
  const add = (name, c, pool, spaceOf) => out.push({ name, c, pool, spaceOf })
  const km = ch({ substrate: 'number', goal: { type: 'reach', aggregation: 'sum', targetValue: 4000 }, template: { inputMethod: 'value', unit: 'km', scale: 1 } })
  add('km sum', km, trackers)
  const variants = [
    { ...run, rkey: 'archived', value: { ...run.value, archivedAt: '2026-10-01T00:00:00Z' } },
    { ...run, rkey: 'unlisted', value: { ...run.value, visibility: 'unlisted' } },
    { ...run, rkey: 'novis', value: { ...run.value, visibility: undefined } },
    { ...run, rkey: 'mi', value: { ...run.value, unit: 'mi' } },
    { ...run, rkey: 'KM', value: { ...run.value, unit: ' KM ' } },
    { ...run, rkey: 'scale2', value: { ...run.value, scale: 2 } },
    { ...run, rkey: 'latest', value: { ...run.value, goal: { type: 'reach', aggregation: 'latest', targetValue: 50 } } },
    { ...run, rkey: 'deflatest', value: { ...run.value, goal: { type: 'reach', targetValue: 50 } } },
    { ...run, rkey: 'streak', value: { ...run.value, goal: { type: 'streak', cadence: { frequency: 'daily' } } } },
    { ...run, rkey: 'nogoal', value: { ...run.value, goal: undefined } },
    T('number', 'run2', { ...run.value }, { space: SPACE }),
    T('time', 'clock', { unit: 'km', scale: 1 }),
  ]
  add('km variants', km, variants)
  add('yes/no streak', ch({ substrate: 'number', goal: { type: 'streak' }, template: { inputMethod: 'toggle', scale: 0 } }), trackers)
  const list = ch({ substrate: 'list', goal: { type: 'reach', targetValue: 30 }, template: { inputMethod: 'note' } })
  add('list', list, trackers)
  add('list own mean', list, [{ ...garden, value: { ...garden.value, goal: { type: 'reach', aggregation: 'mean', targetValue: 2 } } }])
  const vol = ch({ substrate: 'dataset', goal: { type: 'reach', basis: 'rollup', key: 'volume', aggregation: 'sum' }, template: { inputMethod: 'form' } })
  add('rollup volume', vol, [lifts])
  add('rollup tonnage', { ...vol, value: { ...vol.value, goal: { ...vol.value.goal, key: 'tonnage' } } }, [lifts])
  add('field reps', { ...vol, value: { ...vol.value, goal: { type: 'reach', basis: 'field', key: 'reps', aggregation: 'sum' } } }, [lifts])
  add('row count', { ...vol, value: { ...vol.value, goal: { type: 'reach', basis: 'count' } } }, [lifts])
  const inGroup = ch({ substrate: 'number', visibility: 'unlisted', goal: { type: 'reach', aggregation: 'sum' }, template: { unit: 'km', scale: 1 } }, `${GROUP}/${MIRA}/${NS}.challenge/c2`, GROUP)
  const groupRun = T('number', 'grun', { ...run.value, visibility: 'unlisted' }, { space: GROUP })
  const personalRun = T('number', 'prun', { ...run.value }, { space: SPACE })
  add('group', inGroup, [run, groupRun, personalRun])
  add('group, spaceOf', inGroup, [run, groupRun], 'space')
  add('no challenge', null, trackers)
  add('no substrate', { uri: `at://${MIRA}/${NS}.challenge/c0`, value: {} }, trackers)

  const ch9 = (value) => ({ uri: `at://${MIRA}/${NS}.challenge/c9`, value: { name: 'X', visibility: 'public', ...value } })
  const pub = (t) => ({ ...t, value: { ...t.value, visibility: 'public' } })
  const water0 = { ...water, value: { ...water.value, unit: undefined } }
  add('inputs: yes/no', ch9({ substrate: 'number', goal: { type: 'streak', cadence: { frequency: 'daily' } }, template: { inputMethod: 'toggle', scale: 0 } }), [water0, pub(mood), stretch])
  const count = ch9({ substrate: 'number', goal: { type: 'reach', aggregation: 'sum', targetValue: 40 }, template: { inputMethod: 'counter', unit: 'glasses', scale: 0 } })
  add('inputs: amounts', count, [water, { ...water, rkey: 'water2', value: { ...water.value, inputMethod: 'value' } }, { ...water, rkey: 'water3', value: { ...water.value, inputMethod: undefined } }, { ...water, rkey: 'water4', value: { ...water.value, inputMethod: 'timer' } }])
  add('inputs: no template input', { ...count, value: { ...count.value, template: { unit: 'glasses', scale: 0 } } }, [water])
  add('inputs: toggle template', { ...count, value: { ...count.value, template: { inputMethod: 'toggle', unit: 'glasses', scale: 0 } } }, [water])
  const rate = ch9({ substrate: 'number', goal: { type: 'reach', aggregation: 'mean', targetValue: 4 }, template: { inputMethod: 'rating', scale: 0, rating: { min: 1, max: 5 } } })
  const mood5 = pub(mood)
  add('inputs: ratings', rate, [mood5, { ...mood5, rkey: 'mood10', value: { ...mood5.value, rating: { min: 1, max: 10 } } }, { ...mood5, rkey: 'moodNo', value: { ...mood5.value, rating: undefined } }, { ...mood5, rkey: 'moodW', value: { ...mood5.value, rating: { min: 1, max: 5, labels: ['Bad', 'Meh', 'OK', 'Good', 'Great'] } } }])
  add('inputs: lists', ch9({ substrate: 'list', goal: { type: 'reach', targetValue: 30 }, template: { inputMethod: 'note' } }), [garden, { ...garden, rkey: 'g2', value: { ...garden.value, inputMethod: 'composer' } }, { ...garden, rkey: 'g3', value: { ...garden.value, inputMethod: 'choice', vocabulary: ['A'] } }])
  const tplFields = [{ key: 'exercise', label: 'Exercise', type: 'text' }, { key: 'reps', label: 'Reps', type: 'number', scale: 0 }, { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 }]
  const field = (key) => ch9({ substrate: 'dataset', goal: { type: 'reach', basis: 'field', key, aggregation: 'sum' }, template: { inputMethod: 'form', fields: tplFields, rollups: [{ key: 'volume', label: 'Volume', expr: 'reps * weight' }] } })
  const ds = (rkey, fields, rollups = []) => T('dataset', rkey, { name: rkey, inputMethod: 'form', fields, rollups })
  const all = [
    ds('same', tplFields, [{ key: 'volume', label: 'Vol', expr: 'reps*weight' }]),
    ds('lbs', [tplFields[0], tplFields[1], { ...tplFields[2], unit: 'lb' }], [{ key: 'volume', expr: 'reps * weight' }]),
    ds('fine', [tplFields[0], tplFields[1], { ...tplFields[2], scale: 2 }], [{ key: 'volume', expr: 'reps * weight' }]),
    ds('text', [tplFields[0], { ...tplFields[1], type: 'text' }, tplFields[2]], [{ key: 'volume', expr: 'reps * weight' }]),
    ds('other', tplFields, [{ key: 'volume', expr: 'reps + weight' }]),
  ]
  add('datasets: weight', field('weight'), all)
  add('datasets: reps', field('reps'), all)
  add('datasets: rollup', { ...field('weight'), value: { ...field('weight').value, goal: { type: 'reach', basis: 'rollup', key: 'volume', aggregation: 'sum' } } }, all)
  add('datasets: rating field', ch9({ substrate: 'dataset', goal: { type: 'reach', basis: 'field', key: 'feel', aggregation: 'mean' }, template: { inputMethod: 'form', fields: [{ key: 'feel', type: 'rating' }] } }), [ds('r5', [{ key: 'feel', type: 'rating', rating: { min: 1, max: 5 } }]), ds('r10', [{ key: 'feel', type: 'rating', rating: { min: 1, max: 10 } }])])
  add('datasets: old template', ch9({ substrate: 'dataset', goal: { type: 'reach', basis: 'field', key: 'weight', aggregation: 'sum' }, template: { inputMethod: 'form' } }), all)
  add('project', ch9({ substrate: 'project', template: {} }), [shed])
  return out
}

async function modelFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const C = await load('src/utils/challenge.js')
  readsAll(fail, 'challenge.js', C, [
    'rankDescriptor', 'challengeLifecycle', 'LIFECYCLE_LABEL', 'challengeProgressFor', 'rankParticipants', 'TEMPLATE_KEYS', 'CHALLENGE_SUBSTRATES',
    'templateFromTracker', 'templateFromDraft', 'buildTemplate', 'metricFor', 'goalAggregation', 'compatibleTrackers',
  ])
  const goals = await load('src/utils/goals.js')
  const kinds = await load('src/constants/kinds.js')
  const D = await load('src/utils/trackerDraft.js')
  const S = socialFixture()
  const NOW = new Date(2026, 9, 18, 20, 12)
  const r = random(401 + seed)

  // rankDescriptor of a challenge's value.
  const rank = []
  const rankValues = [
    null, undefined, {}, { substrate: 'project' }, { substrate: 'project', goal: { type: 'streak' } }, { goal: { type: 'streak' } }, { goal: { type: 'reach' } },
    { goal: { type: 'reach' }, template: { unit: 'km' } }, { goal: { type: 'reach', direction: 'decrease' }, template: { unit: 'kg' } }, { goal: { type: 'reach', direction: 'decrease' } },
    { goal: { type: 'range' } }, { goal: { type: 'limit' } }, { goal: { type: 'limit' }, template: { unit: 'cups' } }, { goal: { type: 'other' } },
    { goal: { type: '' } }, { goal: { type: null } }, { goal: 'reach' }, { goal: { type: 'reach' }, template: { unit: '  ' } }, { goal: { type: 'reach', direction: 'decrease' }, template: { unit: ' kg ' } },
    { goal: { type: 'reach' }, template: { unit: 5 } }, { goal: { type: 'reach' }, template: 'km' }, { goal: { type: 'Reach' } }, { goal: { type: 'reach', direction: 'Decrease' }, template: { unit: 'kg' } },
    { substrate: 'number', goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase' }, template: { inputMethod: 'value', unit: 'km', scale: 1 } },
  ]
  for (const v of rankValues) rank.push(row({ v: json(v), none: v === undefined || undefined, r: C.rankDescriptor(v) }))

  // challengeLifecycle over windows and moments, in London.
  const windows = lifecycleWindows()
  const nows = [NOW, new Date(2026, 9, 17, 19, 0), new Date(2026, 9, 18, 0, 0), new Date(2026, 9, 18, 0, 59, 59), new Date(2026, 9, 18, 23, 59, 59), new Date(2026, 9, 19, 0, 0), new Date(2026, 9, 1, 0, 0), new Date(2026, 9, 31, 12, 0), new Date(2026, 10, 1, 0, 30), new Date(Date.UTC(2026, 9, 18, 0, 0, 0))].map((d) => d.getTime())
  const lifecycle = []
  windows.forEach((w, wi) => nows.forEach((n, ni) => lifecycle.push([wi, ni, C.challengeLifecycle(w, new Date(n))])))

  // challengeProgressFor over the fixture's trackers.
  const progressWindows = [
    {}, { startDate: '2026-10-01', endDate: '2026-10-31' }, { startDate: '2026-10-17T12:00:00.000Z', endDate: '2026-10-18' }, { startDate: '2026-10-18T12:00:00.000Z' },
    { endDate: '2026-10-16T23:00:00Z' }, { startDate: '2026-10-15', endDate: '2026-10-17' }, { startDate: '', endDate: '' }, { startDate: '2026-10', endDate: '2026-10-18T' },
  ]
  const progressGoals = [
    undefined, null, {}, { type: null }, { type: 'reach', aggregation: 'sum', targetValue: 1000 }, { type: 'streak', cadence: { frequency: 'daily' } },
    { type: 'limit', targetValue: 100, cadence: { frequency: 'daily' } }, { type: 'reach', basis: 'count', targetValue: 3 }, { type: 'range', min: 10, max: 100 },
  ]
  const derive = (t, e) => goals.deriveGoalStatus(t, e, { now: NOW })
  const spellStatus = (s) => (s == null ? null : [String(s.type), s.met ?? null, num(s.progress), num(s.current), num(s.target), num(s.min), num(s.max), String(s.unit ?? ''), s.direction == null ? null : String(s.direction), s.label ?? null, !!s.indeterminate])
  const progress = []
  const challengeValues = []
  for (const w of progressWindows) for (const g of progressGoals) challengeValues.push(row({ ...w, goal: g }))
  challengeValues.forEach((v, ci) => S.trackers.forEach((t, ti) => progress.push([ci, ti, spellStatus(C.challengeProgressFor(v, t, S.entriesByTracker[t.uri] || [], { substrateOf: kinds.substrateOf, deriveGoalStatus: derive }))])))
  // A project whose steps are linked, done, or not objects.
  const projects = [
    T('project', 'p1', { name: 'P', milestones: [] }),
    T('project', 'p2', { name: 'P', milestones: [{ id: 'a', done: true }, { id: 'b', done: true, trackerUri: S.run.uri }, { id: 'c' }, { id: 'd', done: 1 }, { id: 'e', done: '', trackerUri: '' }] }),
    T('project', 'p3', { name: 'P', milestones: [{ id: 'a', done: true }, { id: 'b', done: 'yes' }] }),
    T('project', 'p4', { name: 'P' }),
  ]
  projects.forEach((t, i) => progress.push([0, S.trackers.length + i, spellStatus(C.challengeProgressFor({}, t, [], { substrateOf: kinds.substrateOf, deriveGoalStatus: derive }))]))
  // check-groups: the first and the last day count, the day before does not.
  const dayIso = (key) => `${key}T12:00:00.000Z`
  const groupsCase = {
    v: { startDate: dayIso('2026-10-01'), endDate: dayIso('2026-10-31'), goal: { type: 'reach', aggregation: 'sum' } },
    t: { uri: 'at://x/to.atpota.tracker.number/t', rkey: 't', value: { inputMethod: 'value', scale: 0 }, substrate: 'number' },
    entries: [{ uri: 'at://x/to.atpota.tracker.entry/a', rkey: 'a', value: { date: '2026-09-30', value: 5 } }, { uri: 'at://x/to.atpota.tracker.entry/b', rkey: 'b', value: { date: '2026-10-01', value: 1 } }, { uri: 'at://x/to.atpota.tracker.entry/c', rkey: 'c', value: { date: '2026-10-31', value: 2 } }],
  }
  groupsCase.r = spellStatus(C.challengeProgressFor(groupsCase.v, groupsCase.t, groupsCase.entries, { substrateOf: kinds.substrateOf, deriveGoalStatus: derive }))

  // templateFromTracker and buildTemplate of a tracker.
  const templates = []
  const templateTrackers = [
    ...S.trackers,
    { ...S.run, value: { ...S.run.value, icon: '🏃' } },
    T('number', 'nulls', { unit: null, inputMethod: 'value', name: 'x' }),
    T('number', 'odd', { unit: 5, scale: '2', rating: 'x', vocabulary: null, categories: [], fields: {}, rollups: null, milestones: 0, icon: 0 }),
    T('project', 'steps', { milestones: [{ id: 'a', title: 'A' }], icon: '' }),
    T('time', 'clock', { inputMethod: 'clock', categories: ['A', 'B'], icon: '⏱️', junk: 1 }),
  ]
  templateTrackers.forEach((t) => templates.push({ t, r: C.templateFromTracker(t), built: C.buildTemplate({ tracker: t }) }))
  templates.push({ t: null, r: C.templateFromTracker(null) })

  // templateFromDraft and buildTemplate of a draft, through the real
  // buildFields at a pinned moment.
  const T0 = new Date(2026, 8, 19, 9, 0)
  const build = (d) => D.buildFields(d, { now: T0 })
  const drafts = draftsFor(D)
  const fromDrafts = drafts.map((d) => ({
    d: renew(d),
    r: renew(C.templateFromDraft(d, build)),
    built: renew(C.buildTemplate({ draft: d, icon: '🏃' }, build)),
  }))

  // metricFor.
  const keyed = { serializeFields: (f) => f.map((x) => ({ key: 'reps', ...x })), serializeRollups: (rs, keys) => rs.map((x) => ({ ...x, keys })) }
  const blank = { serializeFields: (f) => f.map((x) => ({ key: 'reps', ...x })), serializeRollups: () => undefined }
  const metrics = []
  const metric = (args, sers) => {
    const r = C.metricFor(args, sers === 'keyed' ? keyed : sers === 'blank' ? blank : undefined)
    metrics.push(row({ tracker: args?.tracker, challenge: args?.challenge, draft: args?.draft, sers, r: { ...r, scale: num(r.scale) } }))
  }
  for (const t of S.trackers) metric({ tracker: t })
  for (const t of templateTrackers.slice(S.trackers.length)) metric({ tracker: t })
  metric({ tracker: { ...S.run, value: { ...S.run.value, scale: 9 } } })
  metric({ tracker: { ...S.run, value: { ...S.run.value, scale: 2.5, rating: { min: 1 } } } })
  const stored = { uri: `at://${MIRA}/${NS}.challenge/c1`, value: { substrate: 'time', template: { inputMethod: 'clock', scale: -3 } } }
  metric({ challenge: stored })
  metric({ tracker: S.run, challenge: stored })
  metric({ challenge: { uri: stored.uri, value: { substrate: 'dataset', template: { inputMethod: 'form', unit: 'kg', scale: '2', rating: { min: 0, max: 3 }, fields: [COLUMNS[0]], rollups: [TOTALS[0]] } } } })
  metric({ challenge: { uri: stored.uri, value: { substrate: 'number' } } })
  const draftCfg = { substrate: 'dataset', inputMethod: 'form', config: { scale: '3', unit: 'kg', fields: [{ label: 'Reps', type: 'number' }], rollups: [{ label: 'X', expr: 'reps' }] } }
  for (const sers of [undefined, 'keyed', 'blank']) {
    metric({ draft: draftCfg }, sers)
    metric({ draft: { substrate: 'dataset', inputMethod: 'form', config: { fields: [{ key: 'a', type: 'number' }, { key: 'b', type: 'text' }, { key: 'c', type: 'rating' }, { key: 'd', type: 'duration' }, { key: 'e', type: 'toggle' }, { key: 7, type: 'number' }, { type: 'number' }], rollups: [{ key: 'v', expr: 'a * c' }] } } }, sers)
    metric({ draft: { substrate: 'number', inputMethod: 'value', config: { scale: 7.5, unit: '', rating: { min: 1, max: 5 } } } }, sers)
    metric({ draft: { substrate: 'list', inputMethod: '', config: {} } }, sers)
    metric({ draft: { config: { scale: 'x', unit: 'mi' } } }, sers)
    metric(undefined, sers)
  }

  // goalAggregation.
  const aggregations = []
  for (const g of GOALS) for (const s of ['number', 'time', 'list', 'dataset', 'game', 'project', undefined]) aggregations.push(row({ g: json(g), none: g === undefined || undefined, s, r: C.goalAggregation(g, s) }))

  // compatibleTrackers: the bench's rows, then drawn challenges over a drawn pool.
  const compatible = []
  for (const { name, c, pool, spaceOf } of benchCompatible(S)) {
    const kept = spaceOf ? C.compatibleTrackers(c, pool, (rec) => rec?.space || null) : C.compatibleTrackers(c, pool)
    compatible.push(row({ name, c: json(c), pool: pool.map(json), spaceOf, keep: kept.map((t) => pool.indexOf(t)) }))
  }
  // rankParticipants.
  const ranks = [{ rows: [[1, null], [2, 0.5], [3, 1], [4], [5, 0]] }]
  for (let i = 0; i < 40 * times; i++) {
    const n = r.int(0, 7)
    const rows = []
    for (let k = 0; k < n; k++) rows.push(r.chance(0.2) ? [k] : [k, r.pick([null, 0, 0, 0.25, 0.5, 0.5, 1, 1, 0.75, 0.1])])
    ranks.push({ rows })
  }
  for (const x of ranks) {
    const input = x.rows.map(([id, p]) => ({ id, ...(p === undefined ? {} : { status: p === null ? null : { progress: p } }) }))
    x.order = C.rankParticipants(input).map((o) => o.id)
    x.rows = x.rows.map(([id, ...p]) => [id, ...p.map(num)])
  }

  return {
    about:
      'challenge.js in Europe/London. labels: LIFECYCLE_LABEL. keys: TEMPLATE_KEYS. substrates: CHALLENGE_SUBSTRATES. rank: rankDescriptor(v) (none: of undefined). windows and nows (ms): lifecycle is [window, now, challengeLifecycle(window, now)]. progress: [challenge, tracker, status] of challengeProgressFor(challenges[c], trackers[t], the tracker\'s entries, { substrateOf, deriveGoalStatus at now }), the status as [type, met, progress, current, target, min, max, unit, direction, label, indeterminate] or null; trackers are the social fixture\'s (entries by URI), then four projects with no entries. groups: check-groups\' window case. templates: templateFromTracker(t) (r) and buildTemplate({ tracker: t }) (built). drafts: templateFromDraft(d, buildFields) and buildTemplate({ draft: d, icon: 🏃 }, buildFields), buildFields at 19 September 2026 09:00 London. metrics: metricFor({ tracker, challenge, draft }, serializers) with sers keyed (fields gain key reps; rollups gain the numeric keys as keys) or blank (fields keyed; rollups undefined), the scale spelled as a number. aggregations: goalAggregation(g, s) (none: g undefined). compatible: compatibleTrackers(c, pool) as the kept places in the pool (spaceOf "space": the caller\'s `r.space || null`): check-social-models\' rows (js-challenges-compatible.json holds drawn ones). ranks: rankParticipants of rows [id, progress] (no progress: no status; null: a status with progress null) as ids.',
    labels: C.LIFECYCLE_LABEL,
    keys: C.TEMPLATE_KEYS,
    substrates: C.CHALLENGE_SUBSTRATES,
    now: NOW.getTime(),
    rank,
    windows,
    nows,
    lifecycle,
    trackers: [...S.trackers, ...projects],
    entriesByTracker: S.entriesByTracker,
    challenges: challengeValues,
    progress,
    groups: groupsCase,
    templates,
    t0: T0.getTime(),
    drafts: fromDrafts,
    metrics,
    aggregations,
    compatible,
    ranks,
  }
}

// A drawn tracker or challenge without the keys compatibleTrackers never
// reads, so the file stays small.
function compact(record) {
  const { $type, createdAt, name, ...value } = record.value
  return { ...record, value }
}

async function compatibleFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const C = await load('src/utils/challenge.js')
  const r = random(451 + seed)
  const pool = []
  for (let i = 0; i < 50 * times; i++) pool.push(compact(drawTracker(r, i)))
  const drawn = []
  for (let i = 0; i < 70 * times; i++) {
    const c = compact(drawChallenge(r, i))
    // A pool of trackers drawn near the challenge's own template.
    const near = []
    for (let k = 0; k < 6; k++) {
      const t = drawTracker(r, 1000 + i * 10 + k)
      const v = c.value
      if (r.chance(0.7) && typeof v.substrate === 'string' && v.substrate !== 'hologram' && v.substrate) t.substrate = v.substrate
      const tpl = v.template && typeof v.template === 'object' ? v.template : {}
      for (const key of ['inputMethod', 'unit', 'scale', 'rating', 'fields', 'rollups']) if (r.chance(0.6) && key in tpl) t.value[key] = tpl[key]
      if (r.chance(0.6)) t.value.visibility = 'public'
      const space = c.space || (c.uri.includes('/space/') ? GROUP : null)
      if (r.chance(0.5)) {
        if (space) t.space = space
        else delete t.space
      }
      t.uri = t.space ? `${t.space}/${DID}/${NS}.${t.substrate}/${t.rkey}` : `at://${DID}/${NS}.${t.substrate}/${t.rkey}`
      near.push(compact(t))
    }
    const kept = C.compatibleTrackers(c, near)
    drawn.push({ c: json(c), pool: near.map(json), keep: kept.map((t) => near.indexOf(t)) })
  }
  const overPool = drawn.slice(0, 30).map(({ c }) => ({ c, keep: C.compatibleTrackers(c, pool).map((t) => pool.indexOf(t)) }))
  return {
    about: 'challenge.js#compatibleTrackers over drawn records (the keys it never reads left out). drawn: each challenge c over a pool of six trackers drawn near its template, keep the kept places in the pool. pool: fifty drawn trackers; overPool: thirty of the drawn challenges over that pool.',
    drawn,
    pool: pool.map(json),
    overPool,
  }
}

// The windows a lifecycle reads: dates alone (midnight UTC), local datetimes,
// offsets, a number of milliseconds, and what is no date.
function lifecycleWindows() {
  return [
    {}, { startDate: '2026-10-19' }, { endDate: '2026-10-18' }, { endDate: '2026-10-18T23:59:59' }, { startDate: '2026-10-18' }, { startDate: '2026-10-01', endDate: '2026-10-31' },
    { startDate: '2026-10-01T11:00:00.000Z', endDate: '2026-10-31T12:00:00.000Z' }, { startDate: '2026-11-01T12:00:00.000Z', endDate: '2026-11-30T12:00:00.000Z' },
    { startDate: '2026-10-18T20:12', endDate: '2026-10-18T20:12:00.001' }, { startDate: '2026-10-18T10:00:00+13:00' }, { endDate: '2026-10-18T00:00:00-05:00' },
    { startDate: 'nope', endDate: 'never' }, { startDate: '', endDate: '' }, { startDate: null, endDate: null }, { startDate: 1792368000000 }, { endDate: 1760745600000 },
    { startDate: '2026-10-18 21:00:00' }, { endDate: '2026-10-17T23:00:00Z' }, { startDate: '2026-10-31', endDate: '2026-10-01' },
  ]
}

// Drafts a challenge is started from: one of each kind New challenge offers
// from scratch, then the shapes a draft can hold (06 §2.23, 05 §2.2).
function draftsFor(D) {
  const base = (p) => ({ ...D.EMPTY_DRAFT, ...p })
  return [
    base({ substrate: 'number' }),
    base({ substrate: 'number', inputMethod: 'value', config: { unit: 'km', scale: 1 } }),
    base({ substrate: 'number', inputMethod: 'value', name: ' Run ', icon: '🏃', visibility: 'unlisted', description: 'Out', config: { unit: ' km ', scale: '1', presets: [{ id: 'p', label: 'Easy', value: '3', op: 'set' }] } }),
    base({ substrate: 'number', inputMethod: 'counter', config: { unit: 'glasses', step: '2', scale: 0 } }),
    base({ substrate: 'number', inputMethod: 'toggle', config: {} }),
    base({ substrate: 'number', inputMethod: 'toggle', config: { polarity: 'bad' } }),
    base({ substrate: 'number', inputMethod: 'rating', config: { rating: { min: '1', max: '5', labels: ['', ' low ', ''] } } }),
    base({ substrate: 'number', inputMethod: 'rating', config: { rating: { min: '0', max: '10' } } }),
    base({ substrate: 'time', inputMethod: 'clock', config: { categories: [' Fiction ', '', 'Papers'] } }),
    base({ substrate: 'time', inputMethod: 'clock', config: {} }),
    base({ substrate: 'list', inputMethod: 'note', config: { vocabulary: ['ignored'] } }),
    base({ substrate: 'list', inputMethod: 'choice', config: { vocabulary: [' Pasta', '', 'Rice'] } }),
    base({ substrate: 'list', inputMethod: 'composer' }),
    base({ substrate: 'dataset', config: { fields: [{ label: 'Lift', type: 'text' }, { label: 'Reps', type: 'number' }, { label: 'Done', type: 'toggle' }], rollups: [{ label: 'Load', expr: 'reps * done' }, { label: 'Bad', expr: 'lift * 2' }] } }),
    base({ substrate: 'dataset', inputMethod: 'form', config: { fields: [{ id: 'f1', key: 'reps', label: 'Reps', type: 'number', scale: 0 }, { id: 'f2', key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 }], rollups: [{ id: 'r1', key: 'volume', label: 'Volume', expr: 'reps * weight' }] } }),
    base({ substrate: 'dataset', config: { fields: [] } }),
    base({ substrate: 'project', config: { targetDate: '2026-12-01', milestones: [{ id: 'a', title: ' Demo ' }, { id: 'b', title: 'Ship' }] } }),
    base({ substrate: 'project', config: { milestones: [{ title: 'No id' }, { id: 'c', title: '  ' }] } }),
    base({ substrate: 'game', inputMethod: 'scorecard', config: { format: 'solo', entryMode: 'generic', roundFields: [{ label: 'Score', type: 'number' }], scoring: { key: 'score' }, resultMode: 'none' } }),
    base({ substrate: 'number', inputMethod: 'counter', connection: { collection: 'app.bsky.feed.post', metric: 'count', dateField: 'createdAt' } }),
    base({ name: ' ' }),
    base({}),
  ]
}

/* ---- a challenge's readings -------------------------------------------------- */

// Statuses as goals.js and challengeProgressFor answer them, and as the
// bench hands them in.
function statusList(r, times) {
  const list = [
    null,
    { type: 'reach', direction: 'increase', current: 268, target: 400, unit: 'km', met: false, progress: 0.67 },
    { type: 'reach', direction: 'decrease', current: 80, target: 75, unit: 'kg', met: false },
    { type: 'reach', direction: 'increase', current: 420, target: 400, unit: 'km', met: true, progress: 1 },
    { type: 'project', current: 2, target: 5, unit: 'milestones', met: false },
    { type: 'streak', current: 6, target: null, met: false },
    { type: 'limit', current: 3600, target: 7200, unit: '', met: false },
    { type: 'reach', current: 42750, target: 0, unit: 'ml' },
    { type: 'reach', indeterminate: true },
    { type: 'reach', current: 'x', target: 4 },
    { type: 'reach', current: 1, target: 5, unit: '' },
    { type: 'none', met: null, progress: null, current: null, target: null, min: null, max: null, unit: '', direction: null, label: null, indeterminate: false },
    { type: 'reach', met: null, current: null, target: null, unit: 'km', indeterminate: true },
    { type: 'reach', current: 3960, target: 36000, unit: '' },
    { type: 'limit', current: 2, target: 3, unit: 'days' },
    { type: 'reach', current: -5, target: 10 },
    { type: 'reach', current: 1234567.891, target: 2000000, unit: 'steps' },
    { type: 'reach', current: '12', target: '40', unit: 'pages' },
    { type: 'reach', current: 0.005, target: 0.01 },
  ]
  const types = ['reach', 'reach', 'limit', 'streak', 'range', 'project', 'none', 'other']
  const figures = [undefined, null, 0, 1, 2, 5, 10, 17.5, 268, 400, 461.555, -3, 0.125, 1e6, 'x', '7', Infinity]
  for (let i = 0; i < 90 * times; i++) {
    list.push(row({
      type: r.pick(types),
      direction: r.pick([undefined, undefined, null, 'increase', 'decrease', 'Decrease']),
      current: r.pick(figures),
      target: r.pick(figures),
      unit: r.pick([undefined, '', '', 'km', 'milestones']),
      met: r.pick([undefined, null, true, false, false]),
      indeterminate: r.pick([undefined, false, false, true]),
    }))
  }
  return list
}

// A status as the fixture spells it: `current` and `target` as Number(x)
// made them (left out for undefined, null for null).
const figure = (x) => (x === undefined ? undefined : x === null ? null : num(Number(x)))
const spellIn = (s) => (s === null ? null : row({ type: s.type, direction: s.direction, current: figure(s.current), target: figure(s.target), unit: s.unit, met: s.met, indeterminate: s.indeterminate }))

const DATE_TEXTS = ['', null, undefined, 'nope', '2026-10-01', '2026-10-01T12:00:00.000Z', '2026-10-01T00:30', '2026-12-31T23:59:59Z', '2027-01-01', '2026-10-01T12:00:00+14:00', '2026-03-29T01:30', '0999-06-15', '2026-10-25T01:30:00']

function datesFor(V) {
  const dates = []
  for (const iso of DATE_TEXTS) for (const withYear of [false, true]) dates.push(row({ iso, withYear, r: V.fmtDate(iso, withYear) }))
  const texts = []
  const ws = [null, undefined, {}, { startDate: '2026-10-01', endDate: '2026-10-31' }, { startDate: '2026-10-01T12:00:00.000Z', endDate: '2026-10-31T12:00:00.000Z' }, { startDate: '2026-10-01' }, { endDate: '2026-10-31' }, { startDate: 'nope', endDate: '2026-10-31' }, { startDate: 1792368000000, endDate: 0 }, { startDate: '2026-12-25', endDate: '2027-01-05' }]
  for (const v of ws) for (const withYear of [false, true]) texts.push(row({ v: json(v), none: v === undefined || undefined, withYear, r: V.windowText(v, withYear) }))
  return { dates, texts }
}

// The windows challengeWindow reads, and the moments it reads them at.
const WINDOWS = [
  { startDate: '2026-10-01', endDate: '2026-10-31' }, { startDate: '2026-11-01T00:00:00.000Z', endDate: '2026-11-30' }, { startDate: '2026-09-01', endDate: '2026-09-30' },
  { startDate: '2026-10-31', endDate: '2026-10-01' }, { startDate: '2026-10-18' }, {}, null, { startDate: '2026-10-18', endDate: '2026-10-18' }, { startDate: '2026-10-19', endDate: '2026-10-25' },
  { startDate: '2026-10-01', endDate: '2026-10-10' }, { startDate: '2026-10-19' }, { startDate: '2026-10-01T11:00:00.000Z', endDate: '2026-10-31T12:00:00.000Z' },
  { startDate: '2026-10-25', endDate: '2026-10-26' }, { startDate: '2026-03-28', endDate: '2026-03-30' }, { startDate: '2026-02-30', endDate: '2026-03-31' }, { startDate: 'nope', endDate: '2026-10-31' },
  { startDate: '2026-10-01', endDate: '2027-10-01' }, { startDate: '', endDate: '2026-10-31' }, { startDate: '2026-1-01', endDate: '2026-10-31' }, { startDate: 20261001, endDate: '2026-10-31' },
]

async function readingsFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const V = await load('src/utils/challengeView.js')
  readsAll(fail, 'challengeView.js', V, ['clamp01', 'fmtDate', 'windowText', 'challengeWindow', 'heroReading', 'readingText', 'paceLine', 'valueFormatter', 'challengeCount', 'whenText'])
  const { formatNum } = await load('src/utils/format.js')
  const { formatDurationPadded } = await load('src/utils/duration.js')
  const r = random(501 + seed)
  const NOW = new Date(2026, 9, 18, 20, 12)

  const clamp = [1.4, -2, NaN, 0.25, 0, 1, -0, Infinity, -Infinity, 0.9999999999, 1e-300].map((x) => [num(x), num(V.clamp01(x))])

  const nows = [NOW, new Date(2026, 9, 18, 0, 0), new Date(2026, 9, 18, 11, 59), new Date(2026, 9, 18, 12, 0), new Date(2026, 9, 18, 12, 0, 0, 1), new Date(2026, 9, 25, 1, 30), new Date(2026, 2, 29, 1, 30), new Date(2026, 9, 31, 23, 59), new Date(2026, 8, 1, 0, 0), new Date(2027, 0, 1, 12, 0)].map((d) => d.getTime())
  const windows = []
  WINDOWS.forEach((w, wi) => nows.forEach((n, ni) => {
    const x = V.challengeWindow(w, new Date(n))
    windows.push([wi, ni, x.totalDays, x.daysElapsed, x.daysLeft, x.startsInDays])
  }))

  const statuses = statusList(r, times)
  const fmts = { num: formatNum, duration: formatDurationPadded }
  const readings = []
  statuses.forEach((s, si) => {
    for (const f of ['num', 'duration']) {
      const h = V.heroReading(s, fmts[f])
      readings.push([si, f, h.big, h.unit, h.paired, V.readingText(s, fmts[f])])
    }
  })
  const paceWindows = [null, { totalDays: 31, daysElapsed: 18, daysLeft: 13, startsInDays: null }, { totalDays: 10, daysElapsed: 4, daysLeft: 6 }, { totalDays: 10, daysElapsed: 4, daysLeft: 0 }, { totalDays: null, daysElapsed: null, daysLeft: null, startsInDays: 3 }, { totalDays: 0, daysElapsed: 1, daysLeft: 1 }, { totalDays: 30, daysElapsed: null, daysLeft: null }, { totalDays: 1, daysElapsed: 1, daysLeft: 0 }, { totalDays: 365, daysElapsed: 200, daysLeft: 165 }]
  const pace = []
  statuses.forEach((s, si) => ['upcoming', 'active', 'ended'].forEach((lc) => paceWindows.forEach((w, wi) => {
    pace.push([si, lc, wi, V.paceLine(s, lc, w, formatNum), V.paceLine(s, lc, w, formatDurationPadded)])
  })))
  const formatter = []
  statuses.forEach((s, si) => ['time', 'number', 'list', undefined].forEach((sub) => {
    const f = V.valueFormatter(sub, s)
    formatter.push(row({ s: si, sub, r: f === formatDurationPadded ? 'duration' : f === formatNum ? 'num' : 'other' }))
  }))
  const counts = []
  for (const total of [0, 1, 2, 3, 12]) for (const active of [0, 1, 2]) for (const joined of [0, 1, 5]) counts.push([total, active, joined, V.challengeCount(total, active, joined)])
  const whenWindows = [null, { startsInDays: 1 }, { startsInDays: 0 }, { startsInDays: 14 }, { startsInDays: null }, { daysLeft: 0 }, { daysLeft: 1 }, { daysLeft: 13 }, { daysLeft: null }, { totalDays: 31, daysElapsed: 18, daysLeft: 13, startsInDays: null }, { totalDays: 30, daysElapsed: 1, daysLeft: 43, startsInDays: 14 }]
  const when = []
  for (const lc of ['upcoming', 'active', 'ended']) whenWindows.forEach((w, wi) => when.push([lc, wi, V.whenText(lc, w)]))

  return {
    about:
      'challengeView.js in Europe/London, en_US. clamp: [x, clamp01(x)]. windows and nows (ms): win is [window, now, totalDays, daysElapsed, daysLeft, startsInDays] of challengeWindow(windows[w], now). statuses: each status the readings were handed (null: none), current and target as Number(x) made them (a key left out for undefined). readings: [status, fmt, big, unit, paired, readingText] of heroReading(s, fmt), fmt num (formatNum) or duration (formatDurationPadded). paceWindows: pace is [status, lifecycle, window, paceLine(s, lifecycle, w, formatNum), the same with formatDurationPadded]. formatter: valueFormatter(sub, s) as num or duration. counts: [total, active, joined, challengeCount]. whenWindows: when is [lifecycle, window, whenText]. dates: fmtDate(iso, withYear); texts: windowText(v, withYear) (none: v undefined).',
    windowsIn: WINDOWS,
    nows,
    clamp,
    win: windows,
    statuses: statuses.map(spellIn),
    readings,
    paceWindows,
    pace,
    formatter,
    counts,
    whenWindows,
    when,
    ...datesFor(V),
  }
}

// The dates again in en_GB (London).
async function readingsGbFixture(load, fail) {
  const V = await load('src/utils/challengeView.js')
  return { about: 'challengeView.js#fmtDate and windowText in Europe/London, en_GB: dates is fmtDate(iso, withYear); texts is windowText(v, withYear) (none: v undefined).', ...datesFor(V) }
}

// New York: a date alone is midnight UTC, the evening before there.
async function newYorkFixture(load, fail) {
  const V = await load('src/utils/challengeView.js')
  const C = await load('src/utils/challenge.js')
  const windows = lifecycleWindows()
  const nows = [new Date(2026, 9, 18, 10, 0), new Date(2026, 9, 17, 19, 0), new Date(2026, 9, 17, 20, 30), new Date(2026, 9, 18, 23, 59, 59), new Date(2026, 10, 1, 1, 30), new Date(2026, 2, 8, 2, 30)].map((d) => d.getTime())
  const lifecycle = []
  windows.forEach((w, wi) => nows.forEach((n, ni) => lifecycle.push([wi, ni, C.challengeLifecycle(w, new Date(n))])))
  const win = []
  WINDOWS.forEach((w, wi) => nows.forEach((n, ni) => {
    const x = V.challengeWindow(w, new Date(n))
    win.push([wi, ni, x.totalDays, x.daysElapsed, x.daysLeft, x.startsInDays])
  }))
  return {
    about: 'challengeView.js and challenge.js in America/New_York, en_US: dates is fmtDate(iso, withYear), texts windowText(v, withYear); windows (lifecycle\'s) and nows (ms): lifecycle is [window, now, challengeLifecycle]; windowsIn: win is [window, now, totalDays, daysElapsed, daysLeft, startsInDays] of challengeWindow.',
    ...datesFor(V),
    windows,
    nows,
    lifecycle,
    windowsIn: WINDOWS,
    win,
  }
}

/* ---- notes on a challenge ------------------------------------------------------ */

async function notesFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const N = await load('src/utils/groupsNotes.js')
  readsAll(fail, 'groupsNotes.js', N, ['NOTE_MAX', 'mergeNotes', 'noteAuthor', 'notesPrivacy'])
  const r = random(601 + seed)
  const me = 'did:plc:me'
  const sp = `at://${me}/space/${NS}.group/3grp`

  // check-groups' notes.
  const benchRead = [
    { uri: `at://${MIRA}/${NS}.comment/3b`, did: MIRA, text: 'Out in the rain', createdAt: '2026-10-17T08:00:00Z' },
    { uri: `at://${me}/${NS}.comment/3a`, did: me, text: 'Week one done', createdAt: '2026-10-12T19:00:00Z' },
    { uri: 'at://did:plc:jonas/to.atpota.tracker.comment/3c', did: 'did:plc:jonas', text: '   ', createdAt: '2026-10-18T08:00:00Z' },
  ]
  const benchKept = [
    { uri: `at://${me}/${NS}.comment/3a`, did: me, text: 'Week one done', createdAt: '2026-10-12T19:00:00Z' },
    { uri: `at://${me}/${NS}.comment/3d`, did: me, text: 'Just now', createdAt: '2026-10-18T20:20:00Z' },
  ]
  const spaceNote = { uri: `${sp}/did:plc:rowan/${NS}.comment/3x`, did: 'did:plc:rowan', text: 'Go crew', createdAt: '2026-10-18T07:00:00Z' }
  const merges = []
  const merge = (read, kept, myDid) => merges.push(row({ read, kept, me: myDid, r: N.mergeNotes(read, kept, myDid).map((n) => [n.id, n.uri, n.did, n.text, n.createdAt, n.mine]) }))
  merge(benchRead, benchKept, me)
  merge([spaceNote], [spaceNote], me)
  merge([], [], null)
  merge(benchRead, [], undefined)
  merge(benchRead, [], '')

  const dids = [me, MIRA, 'did:plc:jonas', '', undefined, null, 'did:plc:Me']
  const uris = (did, k) => [
    `at://${did || MIRA}/${NS}.comment/${k}`, `${sp}/${did || MIRA}/${NS}.comment/${k}`, `at://${did || MIRA}/${NS}.comment/`, 'nope', '', undefined, null,
    `at://${did || MIRA}/${NS}.comment/${k}?x`, `at://${did || MIRA}`, `at://${did || MIRA}/${NS}.comment/k${k}/extra`,
  ]
  const texts = ['Out in the rain', 'Week one done', '  Go crew  ', '   ', '', undefined, null, ' 　', '\u0085', '​hi​', '﻿BOM', 'é', 'é', 'Zoë', 'line\nbreak', '🏃🏽‍♀️ go']
  const stamps = ['2026-10-17T08:00:00Z', '2026-10-17T08:00:00.000Z', '2026-10-12T19:00:00Z', '2026-10-18T20:20:00Z', '', undefined, null, 'yesterday', '2026-10-17', 'Z', '2026-10-17t08:00:00z']
  const note = (k) => {
    const did = r.pick(dids)
    return row({ uri: r.pick(uris(did, r.pick(['3a', '3b', '3c', k]))), did, text: r.pick(texts), createdAt: r.pick(stamps) })
  }
  for (let i = 0; i < 90 * times; i++) {
    const read = []
    const kept = []
    for (let k = r.int(0, 6); k > 0; k--) read.push(note(`r${i}${k}`))
    for (let k = r.int(0, 3); k > 0; k--) kept.push(r.chance(0.4) && read.length ? { ...r.pick(read), text: r.pick(texts) } : note(`k${i}${k}`))
    merge(read, kept, r.pick([me, me, MIRA, null, undefined, '']))
  }
  // A spelling Swift's `==` calls equal and JS does not: two notes, two keys.
  merge([{ uri: `at://${MIRA}/${NS}.comment/café`, did: MIRA, text: 'one', createdAt: '2026-10-01T00:00:00Z' }, { uri: `at://${MIRA}/${NS}.comment/café`, did: MIRA, text: 'two', createdAt: '2026-10-01T00:00:00Z' }], [], me)

  // noteAuthor.
  const authors = []
  const profiles = [null, undefined, {}, { displayName: 'Mira Okafor', handle: 'mira.bsky.social' }, { displayName: '', handle: 'mira.bsky.social' }, { handle: '@mira.bsky.social' }, { handle: '@@x' }, { handle: '@' }, { handle: '' }, { displayName: ' ' }, { displayName: 'Someone' }, { handle: '@́x' }, { handle: '＠wide' }]
  for (const mine of [true, false, undefined]) for (const profile of profiles) for (const space of [false, true]) {
    const n = mine === undefined ? null : { mine }
    authors.push(row({ mine, profile: profile === undefined ? undefined : profile, space, r: N.noteAuthor(n, profile, { space }) }))
  }
  // notesPrivacy.
  const privacy = []
  for (const visibility of ['public', 'unlisted', undefined, null, 'Unlisted', '', 'private']) for (const space of [false, true]) privacy.push(row({ visibility, space, r: N.notesPrivacy(visibility === undefined ? {} : { visibility }, { space }) }))
  privacy.push({ none: true, r: N.notesPrivacy(null) })

  return {
    about: 'groupsNotes.js. max: NOTE_MAX. merges: mergeNotes(read, kept, me) as [id, uri, did, text, createdAt, mine] each (me left out: undefined): check-groups\' first, then drawn. authors: noteAuthor(mine == null ? null : { mine }, profile, { space }). privacy: notesPrivacy({ visibility }, { space }) (none: of null).',
    max: N.NOTE_MAX,
    merges,
    authors,
    privacy,
  }
}

/* ---- the outputs ------------------------------------------------------------------ */

const FIXTURES = {
  'js-challenges-engagement': { run: (load, fail, more) => engagementFixture(load, fail, more) },
  'js-challenges-model': { run: (load, fail, more) => modelFixture(load, fail, more) },
  'js-challenges-compatible': { run: (load, fail, more) => compatibleFixture(load, fail, more) },
  'js-challenges-readings': { run: (load, fail, more) => readingsFixture(load, fail, more) },
  'js-challenges-readings-gb': { run: (load, fail) => readingsGbFixture(load, fail), locale: 'en_GB' },
  'js-challenges-new-york': { run: (load, fail) => newYorkFixture(load, fail), zone: NEW_YORK },
  'js-challenges-notes': { run: (load, fail, more) => notesFixture(load, fail, more) },
}

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, { run, locale = 'en_US', zone = LONDON }] of Object.entries(FIXTURES)) fixture(name, () => run(load, fail), { zone, locale, depth: 2 })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws from seeds moved on by `seed`. Nothing here writes a file.
 * A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs the Swift suites with
 * TRACKERKIT_CHALLENGES_FIXTURES naming that folder (JSChallengesFixture.swift):
 *
 *   for (const name of names) fs.writeFileSync(`${dir}/${name}.json`, JSON.stringify(await build(name, { load, fail, times: 20, seed: 1000 })))
 *
 * Run it with the zone and locale `zoneOf` and `localeOf` give, as the tool
 * runs this module. `load` is import() of a path from the repo root and
 * `fail` throws.
 */
export const names = Object.keys(FIXTURES)
export const localeOf = (name) => FIXTURES[name].locale || 'en_US'
export const zoneOf = (name) => FIXTURES[name].zone || 'Europe/London'
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name].run(load, fail, { times, seed })
}
