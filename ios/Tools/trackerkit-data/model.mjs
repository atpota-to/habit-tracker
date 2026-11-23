// F-model (01 §3.10, §3.14 to §3.16, §4.9, §4.10, §4.14, §4.15 and §4.17,
// K1.2): the web's own constants, orders and record builders, so the last
// quarter of the Swift model (`Model/Kinds.swift`, `Spaces.swift`,
// `Features.swift`, `AppInfo.swift`, `RecordOrder.swift`,
// `RecordBuilders.swift`) is checked against the JS row by row and not
// against a copy of it in a spec.
//
//   js-model-app.json       constants/app.js and constants/features.js, whole
//   js-model-kinds.json     constants/kinds.js: every table, every predicate over
//                           substrates and over whole trackers, goalsForInput
//   js-model-spaces.json    constants/spaces.js: every constant, policyLabel,
//                           spaceAcceptsCollection
//   js-model-order.json     trackerService.js: byEntryTime, byOccurrence and the
//                           newest-first order of its loaders
//   js-model-builders.json  trackerService.js: the records createTracker,
//                           updateTracker, logNumber and appendEntry write, what
//                           stripLinkedDone and toggleMilestone make of a
//                           project's steps, projectPercent
//
// Every case is either on a list of awkward inputs or drawn from a seeded
// generator (mulberry32), so a second run writes the same bytes. Nothing
// reads the clock: the service's writers run with it pinned (`atClock`).
//
// The service's writers are async and talk to an agent. Each is run as it
// is, with an agent that keeps what it is handed, so a row is the record
// the web would have put, and a private function (`stripLinkedDone`,
// `byNewest`) is reached through the exported one that calls it.
//
// How values are spelled, because JSON cannot hold them all:
// - a key the JS left `undefined` is a key left out (a row with no `s`, a
//   reading with no `substrate`);
// - where a row's arguments must say `{ key: undefined }` (a patch that
//   removes a key), the keys are listed in `removed`;
// - a double is its 64 bits as 16 hex digits (`x`): it can be NaN;
// - a call that throws is a row with `throws: true` and no answer.
// The Swift suites that read these are in Tests/TrackerKitTests/Model/.

const NS = 'to.atpota.tracker'
const DID = 'did:plc:me'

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

const view = new DataView(new ArrayBuffer(8))
const bitsOf = (x) => {
  view.setFloat64(0, x)
  return view.getBigUint64(0).toString(16).padStart(16, '0')
}

// A copy with no key whose value is undefined, so a row can be handed back
// to the JS and written as JSON alike.
const defined = (object) => Object.fromEntries(Object.entries(object).filter(([, v]) => v !== undefined))

// Every export of a module is one this exporter reads. A new export stops
// the output, so a new table or predicate cannot go unported unnoticed.
function exportsOf(module, path, known, fail) {
  const names = Object.keys(module).sort()
  const want = [...known].sort()
  if (names.join() !== want.join()) {
    const extra = names.filter((n) => !want.includes(n))
    const gone = want.filter((n) => !names.includes(n))
    fail(`${path} exports ${extra.length ? `${extra.join(', ')}, which model.mjs does not read` : ''}${extra.length && gone.length ? '; ' : ''}${gone.length ? `no ${gone.join(', ')} any more` : ''}`)
  }
}

/* ---- app.js and features.js ------------------------------------------------- */

async function appFixture(load, fail) {
  const app = await load('src/constants/app.js')
  const features = await load('src/constants/features.js')
  exportsOf(app, 'src/constants/app.js', ['APP_NAME', 'APP_SHORT_NAME', 'APP_TAGLINE', 'APP_DESCRIPTION'], fail)
  exportsOf(features, 'src/constants/features.js', ['SHOW_PROFILE_BANNER'], fail)
  return {
    about:
      'app: every export of src/constants/app.js, by its JS name (AppInfo.name is APP_NAME, shortName APP_SHORT_NAME, tagline APP_TAGLINE, description APP_DESCRIPTION). features: every export of src/constants/features.js (FeatureFlags.showProfileBanner is SHOW_PROFILE_BANNER).',
    app: { APP_NAME: app.APP_NAME, APP_SHORT_NAME: app.APP_SHORT_NAME, APP_TAGLINE: app.APP_TAGLINE, APP_DESCRIPTION: app.APP_DESCRIPTION },
    features: { SHOW_PROFILE_BANNER: features.SHOW_PROFILE_BANNER },
  }
}

/* ---- kinds.js ---------------------------------------------------------------- */

const SUBSTRATES = ['number', 'time', 'list', 'dataset', 'game', 'project']
const INPUTS = ['toggle', 'counter', 'value', 'rating', 'clock', 'note', 'composer', 'choice', 'form', 'scorecard']

// Strings that are no substrate: the kinds the recut deleted, near misses,
// other collections, and the names every JS object answers to.
const NOT_SUBSTRATES = [
  'habit', 'target', 'average', 'logbook', 'timer', 'bogus', '', 'Number', 'NUMBER', ' number', 'number ', 'numbers', 'num', 'number\n',
  'project\u0301', '\uff4eumber', 'entry', 'folder', 'challenge', `${NS}.number`, 'number:toggle', 'constructor', 'toString', '__proto__',
  'true', 'null', 'undefined', '0',
]

// What can sit where a tracker's `inputMethod` is: each method, the retired
// one, strings that are none, and values that are not strings.
const INPUT_VALUES = [...INPUTS, 'timer', 'hologram', '', 'Toggle', 'toggle ', null, 5, 0, true, false, { a: 1 }, {}, []]

// What can sit where a tracker's `goal` is (01 §6.8 first).
const GOAL_VALUES = [
  { type: 'streak' }, {}, { type: null }, { type: 'frobnicate' },
  { type: 'reach', aggregation: 'sum', targetValue: 4000 }, { basis: 'count', targetValue: 10 }, { type: '' }, { type: 'none' }, { type: 0 },
  { type: false }, { type: [] }, { type: {} }, null, 'streak', '', 5, 0, true, [], [{ type: 'streak' }],
]

function kindsReadings(kinds, t) {
  return {
    t,
    substrate: kinds.substrateOf(t),
    inputMethod: kinds.inputMethodOf(t),
    goal: kinds.goalOf(t),
    active: kinds.hasActiveGoal(t),
    day: kinds.usesDayRkey(t),
    tid: kinds.usesTidRkey(t),
    connectable: kinds.isConnectable(t),
    challenge: kinds.isChallengeEligible(t),
    images: kinds.canAttachImages(t),
    goals: kinds.goalsForInput(kinds.substrateOf(t), kinds.inputMethodOf(t)),
  }
}

async function kindsFixture(load, fail) {
  const kinds = await load('src/constants/kinds.js')
  exportsOf(kinds, 'src/constants/kinds.js', [
    'SUBSTRATES', 'SUBSTRATE_ORDER', 'SUBSTRATE_META', 'INPUT_METHODS', 'INPUT_METHOD_META', 'GOAL_TYPES', 'GOALS_FOR_INPUT',
    'REACH_AGG_FOR_INPUT', 'PRESET_CATALOG', 'substrateOf', 'inputMethodOf', 'goalOf', 'hasActiveGoal', 'usesDayRkey', 'usesTidRkey',
    'isConnectable', 'isChallengeEligible', 'canAttachImages', 'goalsForInput',
  ], fail)
  if (kinds.SUBSTRATE_ORDER.join() !== SUBSTRATES.join()) fail('kinds.js SUBSTRATE_ORDER is not the six substrates model.mjs draws its rows from')
  if (Object.keys(kinds.INPUT_METHOD_META).join() !== INPUTS.join()) fail('kinds.js INPUT_METHOD_META is not the ten input methods model.mjs draws its rows from')

  // The five predicates read only the substrate: of a tracker that names it
  // in `substrate`, and of an older one that names it in `kind`.
  const bySubstrate = []
  const predicates = (t) => ({
    day: kinds.usesDayRkey(t), tid: kinds.usesTidRkey(t), connectable: kinds.isConnectable(t), challenge: kinds.isChallengeEligible(t),
    images: kinds.canAttachImages(t),
  })
  for (const s of [...SUBSTRATES, ...NOT_SUBSTRATES, null, undefined]) {
    const row = { s, ...predicates({ substrate: s }) }
    const legacy = predicates({ kind: s })
    if (JSON.stringify(legacy) !== JSON.stringify(predicates({ substrate: s }))) fail(`kinds.js reads { kind: ${JSON.stringify(s)} } differently from { substrate: ... }`)
    bySubstrate.push(row)
  }
  // No tracker at all.
  if (JSON.stringify(predicates(null)) !== JSON.stringify(predicates(undefined))) fail('kinds.js reads a null tracker differently from an undefined one')
  bySubstrate.push({ none: true, ...predicates(null) })

  // Whole trackers, as the store holds one: `{ substrate, uri, rkey, value }`.
  const trackers = []
  const coerced = []
  let n = 0
  const tracker = (head, value) => {
    const rkey = `3k${String(n++).padStart(4, '0')}`
    const collection = SUBSTRATES.includes(head.substrate) ? head.substrate : SUBSTRATES.includes(head.kind) ? head.kind : null
    return defined({ ...head, uri: collection ? `at://${DID}/${NS}.${collection}/${rkey}` : undefined, rkey, value })
  }
  const put = (t) => {
    const row = kindsReadings(kinds, t)
    // A list where a string belongs is joined into goalsForInput's key, so
    // `['toggle']` finds what `'toggle'` finds.
    const joined = Array.isArray(t?.value?.inputMethod) || Array.isArray(t?.substrate)
    ;(joined ? coerced : trackers).push(row)
  }
  for (const s of SUBSTRATES) {
    for (const inputMethod of INPUT_VALUES) put(tracker({ substrate: s }, { name: 'A', inputMethod }))
    put(tracker({ substrate: s }, { name: 'A' }))
    put(tracker({ substrate: s }, {}))
    put(tracker({ substrate: s }, undefined))
    put(tracker({ substrate: s }, null))
    for (const goal of GOAL_VALUES) put(tracker({ substrate: s }, { name: 'A', inputMethod: kinds.INPUT_METHODS[s][0], goal }))
    // An older snapshot's tracker, with `kind`.
    put(tracker({ kind: s }, { name: 'A', inputMethod: kinds.INPUT_METHODS[s][0], goal: { type: 'streak' } }))
    put(tracker({ substrate: s, kind: SUBSTRATES[(SUBSTRATES.indexOf(s) + 1) % 6] }, { name: 'A', goal: {} }))
    put(tracker({ substrate: null, kind: s }, { name: 'A' }))
    put(tracker({ substrate: s }, { name: 'A', inputMethod: ['toggle'] }))
  }
  // A substrate this app does not know, and none.
  for (const s of ['bogus', 'habit', '']) put(tracker({ substrate: s }, { name: 'A', inputMethod: 'toggle', goal: { type: 'streak' } }))
  put(tracker({ kind: 'bogus' }, { name: 'A', inputMethod: 'value' }))
  put(tracker({}, { name: 'A', inputMethod: 'toggle', goal: { type: 'streak' } }))
  put(tracker({}, undefined))
  put(tracker({ substrate: ['number'] }, { name: 'A', inputMethod: 'toggle' }))
  put(null)

  // Where `substrate` is there and is no substrate, the JS reads it as it is
  // and never looks at `kind`.
  const lenient = [
    tracker({ substrate: 'bogus', kind: 'list' }, { name: 'A', inputMethod: 'note' }),
    tracker({ substrate: '', kind: 'number' }, { name: 'A', inputMethod: 'toggle' }),
    tracker({ substrate: 5, kind: 'time' }, { name: 'A', inputMethod: 'clock' }),
    tracker({ substrate: false, kind: 'dataset' }, { name: 'A' }),
  ].map((t) => kindsReadings(kinds, t))

  // goalsForInput over strings, null and undefined.
  const goalsFor = []
  for (const s of [...SUBSTRATES, 'bogus', '', 'Project', 'number:toggle', null, undefined]) {
    for (const i of [...INPUTS, 'timer', 'hologram', '', 'x', 'toggle:', null, undefined]) goalsFor.push({ s, i, goals: kinds.goalsForInput(s, i) })
  }
  goalsFor.push({ s: 'number', i: 'hologram', goals: kinds.goalsForInput('number', 'hologram') }) // 01 §6.13 test 3
  goalsFor.push({ s: 'project\u0301', i: 'x', goals: kinds.goalsForInput('project\u0301', 'x') })
  goalsFor.push({ s: 'number', i: '\u0301toggle', goals: kinds.goalsForInput('number', '\u0301toggle') })
  goalsFor.push({ s: 'num', i: 'ber:toggle', goals: kinds.goalsForInput('num', 'ber:toggle') })
  goalsFor.push({ s: 'number:', i: 'toggle', goals: kinds.goalsForInput('number:', 'toggle') })

  return {
    about:
      'kinds.js. The tables are the exports of those names, whole: substrates (SUBSTRATES), substrateOrder, substrateMeta, inputMethods, inputMethodMeta, goalTypes (GOAL_TYPES), goalsForInput (GOALS_FOR_INPUT), reachAggForInput, presetCatalog. bySubstrate: usesDayRkey, usesTidRkey, isConnectable, isChallengeEligible and canAttachImages (day, tid, connectable, challenge, images) of { substrate: s }; no `s` is undefined, and `none` is the call with no tracker at all (null; the exporter stops if undefined answers differently, or { kind: s }). trackers: every reader of a whole tracker `t` as the store holds one: substrateOf (no `substrate` is undefined), inputMethodOf, goalOf, hasActiveGoal (active), the five predicates, and goalsForInput(substrateOf(t), inputMethodOf(t)) as goals; a `t` of null is no tracker. coerced: the same for a tracker whose `inputMethod` or `substrate` is a list, which the JS joins into the key of GOALS_FOR_INPUT, so a list of one method finds that method\'s goals. lenient: the same for a tracker whose `substrate` is there and names no substrate, beside a `kind` that names one: the JS reads `substrate` as it is. goalsFor: goalsForInput(s, i); no `s` or `i` is undefined.',
    substrates: kinds.SUBSTRATES,
    substrateOrder: kinds.SUBSTRATE_ORDER,
    substrateMeta: kinds.SUBSTRATE_META,
    inputMethods: kinds.INPUT_METHODS,
    inputMethodMeta: kinds.INPUT_METHOD_META,
    goalTypes: kinds.GOAL_TYPES,
    goalsForInput: kinds.GOALS_FOR_INPUT,
    reachAggForInput: kinds.REACH_AGG_FOR_INPUT,
    presetCatalog: kinds.PRESET_CATALOG,
    bySubstrate,
    trackers,
    coerced,
    lenient,
    goalsFor,
  }
}

/* ---- spaces.js --------------------------------------------------------------- */

// Whatever `fn` answers, or that it threw.
const answer = (key, fn) => {
  try {
    return { [key]: fn() }
  } catch {
    return { throws: true }
  }
}

async function spacesFixture(load, fail) {
  const spaces = await load('src/constants/spaces.js')
  const { TRACKER_COLLECTIONS } = await load('src/services/trackerService.js')
  exportsOf(spaces, 'src/constants/spaces.js', [
    'SPACE_TYPES', 'PERSONAL_SKEY', 'SPACE_COLLECTIONS', 'spaceAcceptsCollection', 'POLICY', 'APP_ACCESS', 'policyLabel', 'DESTINATION', 'SPACE_COPY',
  ], fail)
  const { POLICY, APP_ACCESS } = spaces
  if (Object.keys(POLICY).join() !== 'public,memberList,managingApp') fail('spaces.js POLICY no longer has public, memberList and managingApp')
  if (Object.keys(APP_ACCESS).join() !== 'open,allowList') fail('spaces.js APP_ACCESS no longer has open and allowList')

  const PUBLIC = '#publicPolicy'
  const policies = [
    // 01 §6.9
    POLICY.public, POLICY.memberList, POLICY.managingApp('did:web:x'), {}, null, undefined, { $type: 'x#publicPolicyX' },
    // how the name ends
    { $type: PUBLIC }, { $type: 'publicPolicy' }, { $type: `com.other.defs${PUBLIC}` }, { $type: '#PublicPolicy' }, { $type: '#publicpolicy' },
    { $type: `${PUBLIC} ` }, { $type: ` ${PUBLIC}` }, { $type: `#memberListPolicy${PUBLIC}` }, { $type: `${PUBLIC}#memberListPolicy` },
    { $type: `${PUBLIC}#managingAppPolicy` }, { $type: '#managingAppPolicy', managingApp: 5 }, { $type: 'com.atproto.simplespace.defs#managingAppPolicy' },
    APP_ACCESS.open, APP_ACCESS.allowList(['did:web:x']), { type: `x${PUBLIC}` }, { $type: '#policy' }, { $type: '#' }, { $type: 'Policy' },
    // not ASCII: an accent before the `#`, after the name, and a character that joins the `#` to itself
    { $type: `\u00e9${PUBLIC}` }, { $type: `x\u0301${PUBLIC}` }, { $type: `\u0600${PUBLIC}` }, { $type: `${PUBLIC}\u0301` }, { $type: `\ud83d\ude00#memberListPolicy` },
    { $type: '\uff03publicPolicy' },
    // a `$type` that is not a string: falsy ones read as none, the rest throw
    { $type: '' }, { $type: null }, { $type: 0 }, { $type: false }, { $type: 5 }, { $type: true }, { $type: [PUBLIC] }, { $type: [] }, { $type: {} },
    { $type: { $type: PUBLIC } },
    // a policy that is not an object
    `com.atproto.simplespace.defs${PUBLIC}`, '', 5, 0, true, false, [], [{ $type: PUBLIC }],
  ]

  const types = [
    spaces.SPACE_TYPES.personal, spaces.SPACE_TYPES.group, 'personal', 'group', 'nope', '', null, undefined, `${NS}.personal `, `${NS}.Personal`,
    `${NS}.personal\u0301`, `${NS}.groups`, `${NS}.`, NS, `${NS}.number`, 'com.atproto.space.personal', 'constructor', 'toString', '__proto__', 'hasOwnProperty',
  ]
  const collections = [
    ...Object.values(TRACKER_COLLECTIONS), 'entry', '', `${NS}.entry `, ` ${NS}.entry`, `${NS}.Entry`, `${NS}.entry\u0301`, `${NS}.entries`, `${NS}.personal`,
    `${NS}.group`, 'app.bsky.feed.post', `${NS}.habit`,
  ]
  const accepts = []
  for (const type of types) {
    for (const collection of collections) accepts.push({ type, collection, ...answer('ok', () => spaces.spaceAcceptsCollection(type, collection)) })
  }

  return {
    about:
      'spaces.js. types (SPACE_TYPES), personalSkey (PERSONAL_SKEY), collections (SPACE_COLLECTIONS, by space type, in the JS\'s order), policy (POLICY.public and .memberList), appAccess (APP_ACCESS.open), destination (DESTINATION) and copy (SPACE_COPY) are the exports, whole. managingApp: POLICY.managingApp(app). allowList: APP_ACCESS.allowList(allowed). policyLabels: policyLabel(policy); no `policy` is undefined; `throws` where the JS throws (a `$type` that is truthy and not a string has no endsWith). accepts: spaceAcceptsCollection(type, collection) as ok; no `type` is undefined; `throws` where the JS throws (a type that names something every object has, like `constructor`).',
    types: spaces.SPACE_TYPES,
    personalSkey: spaces.PERSONAL_SKEY,
    collections: spaces.SPACE_COLLECTIONS,
    policy: { public: POLICY.public, memberList: POLICY.memberList },
    appAccess: { open: APP_ACCESS.open },
    destination: spaces.DESTINATION,
    copy: spaces.SPACE_COPY,
    managingApp: ['did:web:x', 'did:plc:abc', '', 'did:web:\u00e9.example'].map((app) => ({ app, policy: POLICY.managingApp(app) })),
    allowList: [[], ['did:web:x'], ['did:web:x', 'did:plc:abc'], [{ did: 'did:web:x' }], null, 'did:web:x'].map((allowed) => ({ allowed, access: APP_ACCESS.allowList(allowed) })),
    policyLabels: policies.map((policy) => ({ policy, ...answer('label', () => spaces.policyLabel(policy)) })),
    accepts,
  }
}

/* ---- the orders --------------------------------------------------------------- */

// What can sit where a record's day is. Real days, with repeats so that
// records tie, then everything else a record could hold there.
const DATES = [
  '2026-10-01', '2026-10-01', '2026-10-01', '2026-10-02', '2026-10-02', '2026-10-10', '2026-09-30', '2025-12-31', '2026-10-01', '2026-10-02',
  '', null, undefined, 0, false, 5, 20261001, true, [], ['2026-10-01'], {}, '2026-9-30', '2026-10-01T00:00:00.000Z', 'Z', 'a', 'A', '\u00e9',
]
// Timestamps as the app writes them, with repeats, then the forms another
// client writes and what is no timestamp at all.
const STAMPS = [
  '2026-10-01T08:00:00.000Z', '2026-10-01T08:00:00.000Z', '2026-10-01T08:00:00.001Z', '2026-10-01T20:00:00.000Z', '2026-10-02T09:00:00.000Z',
  '2026-10-01T07:00:00.000Z', '2026-10-01T07:00:00.000Z', '2026-09-30T23:59:59.999Z', '2026-10-01T08:00:00Z', '2026-10-01T09:00:00+01:00',
  '2026-10-01T08:00:00.000+00:00', '2026-10-01t08:00:00.000z', '2026-10-01 08:00:00', '2026-10-01', 'z', 'Z', 'a', '', null, undefined, 0, 5,
  1790000000000, true, false, [], {}, ['2026-10-01T08:00:00.000Z'],
]
const OCCURRENCE_RKEYS = [
  'morning-2026-10-01-1', 'evening-2026-10-01-1', 'a-2026-10-01-1', 'x-2026-10-01-10', 'x-2026-10-01-9', 'x-2026-10-01-1', 'morning-2026-10-02-1',
  'Morning-2026-10-01-1', 'mid_day-2026-10-01-1', 'mid-day-2026-10-01-1', '3kabc', '3kAbc', 'x', 'a', 'b', 'self',
]

// A record as the store holds an optimistic one: `{ rkey, value }`, the
// value's keys left out where the draw is undefined.
const drawRecord = (r, fields, rkeys, i) => {
  const value = {}
  for (const [key, pool] of fields) {
    const v = r.pick(pool)
    if (v !== undefined) value[key] = v
  }
  return { rkey: rkeys ? r.pick(rkeys) : `r${i}`, ...(r.chance(0.03) ? {} : { value }) }
}

// The places the records of a sorted list came from, so ties show that the
// sort kept their order.
const placesOf = (sorted) => sorted.map((x) => x.i).join(' ')
const SIGNS = { '-1': '<', 0: '=', 1: '>' }

async function orderFixture(load, fail) {
  const svc = await load('src/services/trackerService.js')
  const r = random(41)

  // The loaders sort newest first with a comparator the module keeps to
  // itself. An agent that lists these records gets them back in that order.
  const listing = (records) => async () => ({ data: { records: records.map((x, i) => ({ uri: `at://${DID}/c/${i}`, cid: null, value: x.value })) } })
  const agentOf = (listRecords) => ({ com: { atproto: { repo: { listRecords } } } })
  const loaded = async (loader, records) => (await loader(agentOf(listing(records)), DID)).map((x) => Number(x.rkey))
  const newestOrder = (records) => loaded(svc.loadChallenges, records)
  // Every loader that sorts newest first sorts the same way.
  const sameInEveryLoader = async (records, order) => {
    for (const other of [svc.loadFolders, svc.loadParticipations, svc.loadFollows, svc.loadLikes, svc.loadBlocks, svc.loadDashboards, svc.loadDashboardWidgets]) {
      if ((await loaded(other, records)).join() !== order.join()) fail(`trackerService.js#${other.name} no longer sorts as loadChallenges does`)
    }
    const onlyNumbers = agentOf((args) => (args.collection === svc.TRACKER_COLLECTIONS.number ? listing(records)() : { data: { records: [] } }))
    const all = await svc.loadAllTrackers(onlyNumbers, DID)
    if (all.map((x) => Number(x.rkey)).join() !== order.join()) fail('trackerService.js#loadAllTrackers no longer sorts as loadChallenges does')
  }

  const entryFields = [['date', DATES], ['createdAt', STAMPS]]
  const occurrenceFields = [['date', DATES], ['startedAt', STAMPS]]
  const newestFields = [['updatedAt', STAMPS], ['createdAt', STAMPS]]
  // The first drawn list is the one whose every pair is compared. The last
  // few are long, so the sort has runs to merge.
  const PAIRED = 44
  const lists = (fields, rkeys, first) => {
    const out = [...first, Array.from({ length: PAIRED }, (_, i) => drawRecord(r, fields, rkeys, i))]
    for (let n = 0; n < 40; n++) out.push(Array.from({ length: n < 34 ? r.int(2, 20) : r.int(70, 160) }, (_, i) => drawRecord(r, fields, rkeys, i)))
    return out
  }
  const entry = (date, createdAt, rkey = 'r') => ({ rkey, value: defined({ date, createdAt }) })
  const occurrence = (date, startedAt, rkey) => ({ rkey, value: defined({ date, startedAt }) })
  const stamped = (updatedAt, createdAt, rkey) => ({ rkey, value: defined({ updatedAt, createdAt }) })

  const entryLists = lists(entryFields, null, [
    // 01 §6.10
    [entry('2026-10-02', '2026-10-02T09:00'), entry('2026-10-01', '2026-10-01T20:00'), entry('2026-10-01', '2026-10-01T08:00'), entry(undefined, 'z'), entry('2026-10-01', undefined)],
    // 03 §5.5
    [entry('2026-10-18', '2026-10-18T10:00:00.000Z'), entry('2026-10-17', '2026-10-17T09:00:00.000Z'), entry('2026-10-18', '2026-10-18T08:00:00.000Z'), { rkey: 'r', value: {} }],
    // every record ties
    Array.from({ length: 40 }, (_, i) => entry('2026-10-01', '2026-10-01T08:00:00.000Z', `r${i}`)),
  ])
  const occurrenceLists = lists(occurrenceFields, OCCURRENCE_RKEYS, [
    // 01 §6.10
    [
      occurrence('2026-10-02', 'a', 'x'), occurrence('2026-10-01', '2026-10-01T20:00:00Z', 'evening-2026-10-01-1'),
      occurrence('2026-10-01', '2026-10-01T07:00:00Z', 'morning-2026-10-01-1'), occurrence('2026-10-01', '2026-10-01T07:00:00Z', 'a-2026-10-01-1'),
    ],
    // 03 §5.5
    [
      occurrence('2026-10-18', '2026-10-18T19:00:00.000Z', 'evening-2026-10-18-2'), occurrence('2026-10-18', '2026-10-18T07:00:00.000Z', 'morning-2026-10-18-1'),
      occurrence('2026-10-17', undefined, 'b'), occurrence('2026-10-17', undefined, 'a'),
    ],
    Array.from({ length: 40 }, () => occurrence('2026-10-01', '2026-10-01T07:00:00.000Z', 'morning-2026-10-01-1')),
  ])
  const newestLists = lists(newestFields, null, [
    // 03 §5.5
    [stamped('2026-10-18T10:00:00.000Z', undefined, 'A'), stamped(undefined, '2026-10-19T00:00:00.000Z', 'B'), { rkey: 'C', value: {} }],
    // 01 §6.10: five trackers with one `updatedAt`
    Array.from({ length: 5 }, (_, i) => stamped('2026-10-20T08:00:00.000Z', `2026-10-0${i + 1}T08:00:00.000Z`, `t${i}`)),
    Array.from({ length: 40 }, (_, i) => stamped('2026-10-20T08:00:00.000Z', undefined, `t${i}`)),
  ])

  // A list, its sorted order, and for the paired list the comparator's sign
  // for every two of its records, each way round.
  const compared = (all, compare) => all.map((records) => ({
    records,
    order: placesOf(records.map((record, i) => ({ record, i })).sort((x, y) => compare(x.record, y.record))),
    ...(records.length === PAIRED ? { signs: records.map((a) => records.map((b) => SIGNS[Math.sign(compare(a, b))]).join('')) } : {}),
  }))

  const newest = []
  for (const records of newestLists) {
    const order = await newestOrder(records)
    await sameInEveryLoader(records, order)
    const row = { records, order: order.join(' ') }
    if (records.length === PAIRED) {
      // The comparator's sign, read off two sorts of each pair: a stable
      // sort hands a pair back swapped only when the second sorts first.
      row.signs = []
      for (const a of records) {
        let line = ''
        for (const b of records) line += (await newestOrder([a, b])).join() === '1,0' ? '>' : (await newestOrder([b, a])).join() === '1,0' ? '<' : '='
        row.signs.push(line)
      }
    }
    newest.push(row)
  }

  return {
    about:
      'trackerService.js. A record is `{ rkey, value }`, as the store holds one it has just made; one with no `value` has none. Each row is a list of `records` and its sorted `order`: the places the records came from, counted from 0, so ties show that the sort keeps their order. One row of each table (the one of 44 records) also has `signs`: character b of `signs[a]` is `<` where the comparator puts record a before record b, `>` where after, `=` where it does not order them. entryTime: `records.sort(byEntryTime)` and byEntryTime(a, b). occurrence: the same with byOccurrence. newest: the order loadChallenges returns the records in (the module keeps that comparator to itself; the exporter stops if loadFolders, the other six loaders or loadAllTrackers sort otherwise), and for a pair, which of the two a loader puts first.',
    entryTime: compared(entryLists, svc.byEntryTime),
    occurrence: compared(occurrenceLists, svc.byOccurrence),
    newest,
  }
}

/* ---- the record builders ------------------------------------------------------ */

// An agent that keeps what it is asked to put and answers with nothing, so
// a writer falls back to the URI it builds itself. `stored` is the record a
// read returns.
function keepingAgent(stored) {
  const puts = []
  const repo = {
    putRecord: async (args) => {
      puts.push(args)
      return { data: {} }
    },
    getRecord: async () => ({ data: { value: stored } }),
  }
  return { agent: { com: { atproto: { repo } } }, puts }
}

const MOMENTS = ['2026-10-20T08:00:00.000Z', '2026-10-18T19:20:00.000Z', '2027-01-01T00:00:00.000Z', '2026-03-29T01:30:00.123Z']
const NUMBER_URI = `at://did:plc:abc/${NS}.number/3kabc`

// The keys a tracker's fields can hold, each with values a caller passes
// and values no caller should.
const TRACKER_FIELDS = [
  ['name', ['Run', 'Read', '', 'Caf\u00e9 \u2615']],
  ['inputMethod', ['value', 'toggle', 'counter', 'clock', 'note', 'hologram']],
  ['visibility', ['public', 'unlisted', 'friends', null]],
  ['unit', ['km', '']],
  ['scale', [0, 1, 2, '2']],
  ['goal', [{ type: 'reach', aggregation: 'sum', targetValue: 4000 }, {}, { type: 'streak', cadence: { frequency: 'daily', timesPerPeriod: 2 } }]],
  ['share', [{ enabled: true, every: 3, trigger: 'goal' }]],
  ['engagement', ['followers', 'nobody']],
  ['milestones', [[], [{ id: 'a', title: 'A', done: true, doneAt: '2026-10-01T08:00:00.000Z' }, { id: 'b', title: 'B', trackerUri: NUMBER_URI, done: true }]]],
  ['categories', [[], ['Deep work', 'Admin']]],
  ['createdAt', ['1999-01-01T00:00:00.000Z', null]],
  ['updatedAt', ['1999-01-01T00:00:00.000Z', null]],
  ['archivedAt', ['2026-01-01T00:00:00.000Z']],
  ['prompt', ['  How far?  ']],
  ['futureKey', [1, { a: [1, 2, { b: null }] }, [null], 'x', true, 1.5, null]],
  ['source', [{ uri: `at://did:plc:you/${NS}.number/3kzzz`, did: 'did:plc:you' }]],
]

// Some of the keys, each set to one of its values or, now and then, to
// undefined: `fields` and the keys in `removed`.
function drawFields(r, table, most) {
  const fields = {}
  const removed = []
  const keys = table.map(([key]) => key)
  for (let n = r.int(0, most); n > 0; n--) {
    const key = r.pick(keys)
    if (key in fields || removed.includes(key)) continue
    if (r.chance(0.18)) removed.push(key)
    else fields[key] = r.pick(table.find(([k]) => k === key)[1])
  }
  return { fields, removed }
}
const patchOf = ({ fields, removed }) => ({ ...fields, ...Object.fromEntries(removed.map((key) => [key, undefined])) })

async function trackerRows(svc, atClock, fail) {
  const r = random(51)
  const created = []
  const draws = [
    // 01 §6.12, 03 §5.5
    { substrate: 'number', fields: { name: 'Run', inputMethod: 'value' }, removed: [] },
    { substrate: 'number', fields: { name: 'Run', inputMethod: 'value', visibility: 'public' }, removed: [] },
    { substrate: 'number', fields: { name: 'Run', visibility: 'public' }, removed: [] },
    { substrate: 'list', fields: {}, removed: [] },
    { substrate: 'time', fields: { name: 'Focus' }, removed: ['visibility'] },
    { substrate: 'game', fields: { name: 'Darts', visibility: null }, removed: [] },
    { substrate: 'project', fields: { name: 'Kitchen', createdAt: 'then', updatedAt: 'then' }, removed: [] },
    { substrate: 'dataset', fields: { name: 'Gym' }, removed: ['createdAt', 'updatedAt', 'name'] },
  ]
  for (let n = 0; n < 90; n++) draws.push({ substrate: r.pick(SUBSTRATES), ...drawFields(r, TRACKER_FIELDS, 7) })
  for (const [n, draw] of draws.entries()) {
    const now = MOMENTS[n % MOMENTS.length]
    const { agent, puts } = keepingAgent()
    const made = await atClock(now, () => svc.createTracker(agent, DID, draw.substrate, patchOf(draw)))
    if (puts.length !== 1 || puts[0].record !== made.value || puts[0].collection !== `${NS}.${draw.substrate}`) fail('trackerService.js#createTracker no longer puts the record it returns')
    created.push({ ...draw, now, record: made.value })
  }
  // With no fields at all: the parameter's default.
  const bare = keepingAgent()
  created.push({ substrate: 'number', removed: [], now: MOMENTS[0], record: (await atClock(MOMENTS[0], () => svc.createTracker(bare.agent, DID, 'number'))).value })

  // `$type` among the fields: the JS spreads the fields over it.
  const typed = []
  for (const fields of [{ name: 'Run', $type: 'app.bsky.feed.post' }, { $type: `${NS}.list` }, { name: 'Run', $type: null }]) {
    const { agent } = keepingAgent()
    typed.push({ substrate: 'number', fields, removed: [], now: MOMENTS[0], record: (await atClock(MOMENTS[0], () => svc.createTracker(agent, DID, 'number', fields))).value })
  }

  const existingFields = [...TRACKER_FIELDS, ['$type', [`${NS}.number`, `${NS}.list`, 'app.bsky.feed.post', 5]], ['connection', [{ collection: 'app.bsky.feed.post', metric: 'count' }]]]
  const patchFields = [...TRACKER_FIELDS, ['$type', ['app.bsky.feed.post', null]]]
  const updated = []
  const pairs = [
    // 01 §6.12
    {
      substrate: 'number',
      existing: { $type: `${NS}.number`, name: 'Run', inputMethod: 'value', visibility: 'public', createdAt: '2026-10-01T08:00:00.000Z', updatedAt: '2026-10-01T08:00:00.000Z', futureKey: 1, goal: { type: 'reach', targetValue: 4000 } },
      fields: {}, removed: ['goal'],
    },
    { substrate: 'number', existing: {}, fields: { name: 'Run' }, removed: [] },
    { substrate: 'list', existing: { name: 'Notes', goal: { type: 'streak', cadence: { frequency: 'daily' } } }, fields: { goal: { type: 'reach' } }, removed: [] },
    { substrate: 'project', existing: { name: 'Kitchen', $type: `${NS}.number`, createdAt: 'then' }, fields: { $type: 'x', updatedAt: 'x' }, removed: ['createdAt'] },
    { substrate: 'time', existing: { name: 'Focus', archivedAt: '2026-01-01T00:00:00.000Z' }, fields: {}, removed: ['archivedAt', 'nothing'] },
  ]
  for (let n = 0; n < 90; n++) {
    pairs.push({ substrate: r.pick(SUBSTRATES), existing: drawFields(r, existingFields, 9).fields, ...drawFields(r, patchFields, 5) })
  }
  for (const [n, pair] of pairs.entries()) {
    const now = MOMENTS[n % MOMENTS.length]
    const { agent, puts } = keepingAgent(pair.existing)
    const made = await atClock(now, () => svc.updateTracker(agent, DID, pair.substrate, '3kabc', patchOf(pair)))
    if (puts.length !== 1 || puts[0].record !== made.value) fail('trackerService.js#updateTracker no longer puts the record it returns')
    updated.push({ ...pair, now, record: made.value })
  }
  return { created, typed, updated }
}

const NOTES = [undefined, null, '', '  ', 'Felt good', '0', 'false', '\u2615', 'e\u0301', '\n', 'a'.repeat(300)]
const VISIBILITIES = [undefined, 'public', 'unlisted']
const ENTRY_DAYS = ['2026-10-20', '2026-10-18', '2026-01-01', '2028-02-29', '']
const TRACKER_URIS = [
  NUMBER_URI, `at://did:plc:me/${NS}.list/3kgarden`, `at://did:plc:me/space/${NS}.personal/self/did:plc:me/${NS}.dataset/3kgym`,
  `at://did:plc:me/space/${NS}.group/3kgrp/did:plc:you/${NS}.number/3krun`, `at://did:web:example.com/${NS}.time/3kfocus`, '',
]
const CELLS = [
  { key: 'reps', value: 10 }, { key: 'weight', value: 625 }, { key: 'exercise', text: 'Squat' }, { key: 'mood', choice: 'good' }, { key: 'done', value: 0 },
  { key: 'x', value: -3, future: true }, { key: '' }, {},
]
const BLOB = (cid, size) => ({ $type: 'blob', ref: { $link: cid }, mimeType: 'image/jpeg', size })
const IMAGES = [{ image: BLOB('bafkreiabc', 12345), alt: 'A tomato plant' }, { image: BLOB('bafkreixyz', 1) }, { image: BLOB('bafkreiq', 999999), alt: '' }, { alt: 'no image' }]

async function entryRows(svc, atClock, fail) {
  const r = random(61)
  const numbers = []
  const logs = [
    // 01 §6.12
    { trackerUri: NUMBER_URI, date: '2026-10-20', value: 15, note: undefined, visibility: 'public' },
    { trackerUri: NUMBER_URI, date: '2026-10-20', value: 15, note: '', visibility: 'public' },
    { trackerUri: NUMBER_URI, date: '2026-10-20', value: 15, note: '  ', visibility: 'public' },
    { trackerUri: NUMBER_URI, date: '2026-10-20', value: 1, note: 'Felt good', visibility: undefined },
  ]
  for (let n = 0; n < 70; n++) {
    logs.push({
      trackerUri: r.pick(TRACKER_URIS), date: r.pick(ENTRY_DAYS), value: r.pick([0, 1, 15, 141, -5, 4000, 86400, 1000000, 9007199254740991, -9007199254740991, r.int(-999, 99999)]),
      note: r.pick(NOTES), visibility: r.pick(VISIBILITIES),
    })
  }
  for (const [n, log] of logs.entries()) {
    const now = MOMENTS[n % MOMENTS.length]
    const { agent, puts } = keepingAgent()
    const made = await atClock(now, () => svc.logNumber(agent, DID, log))
    if (puts.length !== 1 || puts[0].record !== made.value || puts[0].rkey !== made.rkey || puts[0].collection !== `${NS}.entry`) fail('trackerService.js#logNumber no longer puts the record it returns')
    numbers.push({ ...defined(log), now, rkey: made.rkey, record: made.value })
  }

  const appended = []
  const list = (r2, pool, most) => (r2.chance(0.25) ? undefined : Array.from({ length: r2.int(0, most) }, () => r2.pick(pool)))
  const T = `at://did:plc:me/${NS}.list/3kgarden`
  const inputs = [
    // 01 §6.12, 03 §5.5
    { trackerUri: T, substrate: 'list', date: '2026-10-20', note: 'Planted tomatoes', title: '', choice: undefined, fields: undefined, images: [], visibility: 'unlisted' },
    { trackerUri: T, substrate: 'dataset', date: '2026-10-20', fields: [{ key: 'reps', value: 10 }, { key: 'weight', value: 625 }] },
    { trackerUri: T, substrate: 'dataset', date: '2026-10-20', fields: [] },
    { trackerUri: T, substrate: 'list', date: '2026-10-20' },
    { trackerUri: T, substrate: 'list', date: '2026-10-20', title: 'Day one', note: 'Sowed', choice: 'good', images: [IMAGES[0]], visibility: 'public' },
  ]
  for (let n = 0; n < 110; n++) {
    inputs.push({
      trackerUri: r.pick(TRACKER_URIS), substrate: n < 80 ? r.pick(['list', 'dataset']) : r.pick(SUBSTRATES), date: r.pick(ENTRY_DAYS), note: r.pick(NOTES),
      title: r.pick(NOTES), choice: r.pick(NOTES), fields: list(r, CELLS, 4), images: list(r, IMAGES, 4), visibility: r.pick(VISIBILITIES),
    })
  }
  for (const [n, input] of inputs.entries()) {
    const now = MOMENTS[n % MOMENTS.length]
    const { agent, puts } = keepingAgent()
    const made = await atClock(now, () => svc.appendEntry(agent, DID, input))
    if (puts.length !== 1 || puts[0].record !== made.value || puts[0].collection !== `${NS}.entry`) fail('trackerService.js#appendEntry no longer puts the record it returns')
    appended.push({ input: defined(input), now, record: made.value })
  }
  return { numbers, appended }
}

// A project's steps: manual ones, linked ones, the same with what should
// not be there, and items that are no step at all.
// A weight is a whole number, or missing. The rest is what a record could
// hold there: JS `+` joins text on, so a weight of text makes text of the sum.
const PLAIN_WEIGHTS = [undefined, undefined, undefined, 1, 1, 2, 3, 5, 10, 0]
const ODD_WEIGHTS = [-1, -2, 0.5, 2.5, 1e21, '2', '', 'abc', true, false, null, [], [2], {}]
const WEIGHTS = [...PLAIN_WEIGHTS.slice(2), ...ODD_WEIGHTS]
const DONES = [undefined, true, false, true, false, 1, 0, 'yes', '', null]
const LINKS = [undefined, undefined, undefined, NUMBER_URI, `at://did:plc:me/${NS}.list/3kgarden`, '', null, 0, 1, true, false, [], {}]
const STEP_IDS = ['a', 'b', 'c', 'a', 'e\u0301', '\u00e9', 5, undefined]
const NOT_STEPS = ['junk', '', 5, 0, true, false, [], ['a'], [{ id: 'a' }]]

function drawStep(r) {
  if (r.chance(0.08)) return r.pick(NOT_STEPS)
  if (r.chance(0.03)) return null
  return defined({
    id: r.pick(STEP_IDS), title: r.chance(0.7) ? r.pick(['A', 'B', 'Order tiles']) : undefined, done: r.pick(DONES),
    doneAt: r.chance(0.3) ? '2026-10-01T08:00:00.000Z' : undefined, trackerUri: r.pick(LINKS), weight: r.pick(r.chance(0.85) ? PLAIN_WEIGHTS : ODD_WEIGHTS), order: r.chance(0.2) ? r.int(0, 5) : undefined,
    future: r.chance(0.1) ? { a: 1 } : undefined,
  })
}

async function stepRows(svc, atClock, fail) {
  const r = random(71)
  const drawSteps = (most) => Array.from({ length: r.int(0, most) }, () => drawStep(r))

  // stripLinkedDone is private. mutateProject passes a project's steps
  // through it, whatever its mutator did.
  const strip = async (milestones) => {
    const { agent, puts } = keepingAgent({ milestones })
    const made = await svc.mutateProject(agent, DID, '3kabc', (project) => project)
    if (puts.length !== 1 || puts[0].record !== made.value) fail('trackerService.js#mutateProject no longer puts the record it returns')
    return made.value.milestones
  }
  const stripLists = [
    // 01 §6.12, 03 §5.5
    [{ id: 'a', title: 'A', done: true, doneAt: 'X' }, { id: 'b', title: 'B', trackerUri: 'U', done: true, doneAt: 'Y', order: 1 }, 'junk', null],
    [{ id: 'a', done: true, doneAt: 't' }, { id: 'b', trackerUri: 'u', done: true, doneAt: 't' }],
    [],
    // a `trackerUri` of every kind
    ...LINKS.map((trackerUri) => [defined({ id: 'a', done: true, doneAt: 't', trackerUri })]),
  ]
  for (let n = 0; n < 70; n++) stripLists.push(drawSteps(7))
  const stripped = []
  for (const milestones of stripLists) stripped.push({ milestones, stripped: await strip(milestones) })

  // toggleMilestone maps the project's steps, and the write then strips what
  // it mapped. The steps are handed over in a list whose own `map` keeps what
  // the mapper returned, so a row has both: `mapped`, and the `result` put.
  const toggle = async (milestones, id, now) => {
    const watched = [...milestones]
    let mapped
    let calls = 0
    watched.map = function map(fn) {
      calls++
      mapped = Array.prototype.map.call(this, fn)
      return mapped
    }
    const { agent } = keepingAgent({ milestones: watched })
    try {
      const result = (await atClock(now, () => svc.toggleMilestone(agent, DID, '3kabc', id))).value.milestones
      if (calls !== 1 || !Array.isArray(mapped)) fail('trackerService.js#toggleMilestone no longer maps the project\'s steps once')
      // A step un-ticked holds `doneAt: undefined`, which is no key once written.
      return { mapped: mapped.map((m) => (m && typeof m === 'object' && !Array.isArray(m) ? defined(m) : m)), result }
    } catch {
      return { throws: true }
    }
  }
  const toggles = [
    // 01 §6.12, 03 §5.5
    { milestones: [{ id: 'a', done: false }], id: 'a' },
    { milestones: [{ id: 'a', done: true, doneAt: 'X' }], id: 'a' },
    { milestones: [{ id: 'b', trackerUri: 'U' }], id: 'b' },
    { milestones: [{ id: 'a', done: false }, { id: 'b', trackerUri: 'U' }], id: 'nope' },
    { milestones: [{ id: 'm', done: false }], id: 'm' },
    { milestones: [{ id: 'm', done: true, doneAt: 't' }], id: 'm' },
    { milestones: [{ id: 'b', trackerUri: 'U', done: true, doneAt: 't' }], id: 'b' },
    { milestones: [{ id: 'a' }, { id: 'a', done: 1 }, { id: 'a', done: '' }, { id: 5 }, 'a', ['a']], id: 'a' },
    { milestones: [{ id: 'a' }, null], id: 'a' },
    { milestones: [], id: 'a' },
  ]
  for (let n = 0; n < 110; n++) {
    // Mostly the id of one of the steps, so that most rows tick or un-tick one.
    const milestones = drawSteps(6)
    const ids = milestones.filter((m) => typeof m?.id === 'string').map((m) => m.id)
    toggles.push({ milestones, id: ids.length && r.chance(0.8) ? r.pick(ids) : r.pick(['a', 'b', 'c', 'e\u0301', '\u00e9', '5', 'zz']) })
  }
  const toggled = []
  for (const [n, row] of toggles.entries()) {
    const now = MOMENTS[n % MOMENTS.length]
    toggled.push({ ...row, now, ...(await toggle(row.milestones, row.id, now)) })
  }

  // projectPercent, with each kind of `resolveDone`.
  const RESOLVERS = {
    none: undefined,
    true: () => true,
    false: () => false,
    null: () => null,
    // By the step it is handed: `a` is done, `b` is not, the rest are not known.
    byId: (m) => (m.id === 'a' ? true : m.id === 'b' ? false : null),
  }
  const percent = (project, resolve) => {
    try {
      return { x: bitsOf(svc.projectPercent(project, resolve === 'none' ? undefined : { resolveDone: RESOLVERS[resolve] })) }
    } catch {
      return { throws: true }
    }
  }
  const linked = [{ trackerUri: 'u' }, { done: true }]
  const projects = [
    // 01 §6.11
    [{ milestones: [] }, 'none'], [{ milestones: [{ done: true }, { done: false }] }, 'none'],
    [{ milestones: [{ done: true, weight: 3 }, { done: false, weight: 1 }] }, 'none'], [{ milestones: linked }, 'none'], [{ milestones: linked }, 'true'],
    [{ milestones: linked }, 'null'], [{ milestones: [{ done: true, weight: 0 }, { done: false, weight: 2 }] }, 'none'], [null, 'none'],
    // 03 §5.5
    [{ milestones: [{ weight: 2, done: true }, { done: false }, { trackerUri: 'x' }] }, 'true'],
    [{ milestones: [{ weight: 2, done: true }, { done: false }, { trackerUri: 'x' }] }, 'none'],
    [{ milestones: [{ trackerUri: 'x', weight: 0 }] }, 'null'],
    // no project, no steps, steps that are no list
    [undefined, 'none'], [{}, 'none'], [{ name: 'Kitchen' }, 'true'], [{ milestones: null }, 'none'], [{ milestones: 0 }, 'none'], [{ milestones: 5 }, 'none'],
    [{ milestones: true }, 'none'], [{ milestones: {} }, 'none'], [{ milestones: '' }, 'none'], [{ milestones: 'abc' }, 'none'], [{ milestones: { length: 2 } }, 'none'],
    // a weight of every kind, done and not done
    ...WEIGHTS.flatMap((weight) => [
      [{ milestones: [defined({ done: true, weight }), { done: false }] }, 'none'],
      [{ milestones: [{ done: true }, defined({ done: false, weight })] }, 'none'],
      [{ milestones: [defined({ done: true, weight }), defined({ done: true, weight }), { done: false, weight: 2 }] }, 'none'],
    ]),
    // items that are no step
    ...NOT_STEPS.map((item) => [{ milestones: [item, { done: true }] }, 'none']),
    [{ milestones: [null, { done: true }] }, 'none'],
  ]
  for (let n = 0; n < 220; n++) projects.push([{ name: 'Kitchen', milestones: drawSteps(8) }, r.pick(Object.keys(RESOLVERS))])
  const percents = projects.map(([project, resolve]) => ({ project, resolve, ...percent(project, resolve) }))

  return { stripped, toggled, percents }
}

async function buildersFixture(load, atClock, fail) {
  const svc = await load('src/services/trackerService.js')
  const { created, typed, updated } = await trackerRows(svc, atClock, fail)
  const { numbers, appended } = await entryRows(svc, atClock, fail)
  const { stripped, toggled, percents } = await stepRows(svc, atClock, fail)
  return {
    about:
      'trackerService.js, each writer run with the clock at `now` and an agent that keeps the record it is asked to put: `record` is that record. A patch\'s keys that are set to undefined are listed in `removed`. created: createTracker(agent, did, substrate, fields); a row with no `fields` is the call without them. typed: the same with a `$type` among the fields, which the JS writes over the collection\'s. updated: updateTracker(agent, did, substrate, rkey, fields), where a read of the tracker returns `existing`. numbers: logNumber(agent, did, { trackerUri, date, value, note, visibility }), with the `rkey` it put at; no `note` or `visibility` is undefined. appended: appendEntry(agent, did, input). stripped: what mutateProject puts for a project whose `milestones` are these and a mutator that changes nothing: stripLinkedDone(milestones). toggled: toggleMilestone(agent, did, rkey, id): `mapped` is what its mapper makes of the steps (a linked step and every other id untouched), and `result` the `milestones` it puts, which are those passed through stripLinkedDone; `throws` where the JS throws (a null among the steps). percents: projectPercent(project, { resolveDone }) as the bits of a double (`x`); no `project` is undefined; `resolve` names resolveDone: none (not given), true, false, null (always that), byId (true for the step whose id is `a`, false for `b`, null for any other); `throws` where the JS throws (a null among the steps, steps that are text).',
    created,
    typed,
    updated,
    numbers,
    appended,
    stripped,
    toggled,
    percents,
  }
}

export default function register({ fixture, load, atClock, fail, LONDON }) {
  fixture('js-model-app', () => appFixture(load, fail), { zone: LONDON, depth: 2 })
  fixture('js-model-kinds', () => kindsFixture(load, fail), { zone: LONDON, depth: 2 })
  fixture('js-model-spaces', () => spacesFixture(load, fail), { zone: LONDON, depth: 2 })
  fixture('js-model-order', () => orderFixture(load, fail), { zone: LONDON, depth: 4 })
  fixture('js-model-builders', () => buildersFixture(load, atClock, fail), { zone: LONDON, depth: 2 })
}
