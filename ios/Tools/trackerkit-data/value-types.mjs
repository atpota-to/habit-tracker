// F-value-types (unit 2w): what the web's services answer where the Swift
// value types that Phase 2's utils take are read from a row or a table, so
// the ports are checked against the JS row by row.
//
//   js-value-types.json
//     referrals       services/referralService.js: the ladder's constants, REFERRAL_TIERS,
//                     and referralTier, nextReferralReward and referralPerks of each count
//                     (Services/ReferralService.swift: ReferralLadder)
//     actors.search   services/bskyService.js#searchActorsTypeahead: each actor as it is mapped
//     actors.follows  services/friendsService.js#loadBskyFollows: the same, and the actors it leaves out
//                     (Services/BskyService.swift: ActorSummary.init(row:))
//     openChallenges  services/challengeService.js#loadOpenChallenges: each row as it is listed
//                     (Services/ChallengeService.swift: OpenChallenge.init(row:joined:))
//     clocks.steps    state/trackerStore.js: the running clock as each of its ways of making one
//                     left it in the snapshot (Store/Core/StoreTypes.swift: RunningClock)
//     keys.rows       how localStorage tells two keys apart, and what `startsWith` calls a prefix
//                     (Store/Persistence/KeyValueStore.swift: MemoryKeyValueStore)
//
// Nothing here reads the clock, a zone or the network: `fetch`, the AppView
// client, the store's outbox, its localStorage and its PDS are stood in for
// while a module runs, the store's clock is pinned, and every other moment
// is passed in. A key the JS left undefined is left out.
//
// What is left out on purpose, because a Swift value cannot hold it:
// - searchActorsTypeahead keeps an actor with no `did` or no `handle` as it
//   is (`did: undefined`). Bluesky's lexicon requires both, and an
//   ActorSummary has both, so the search rows all have them.
// - a `displayName` or an `avatar` that is truthy and not a string (a
//   number) passes through the JS as it is. The Swift reads it as missing.
// - a clock whose category or note is not text or null. The store keeps
//   whatever startClock is handed; the app hands it a string or nothing.
// - a key that is not well-formed UTF-16 (half of a surrogate pair). A
//   Swift String cannot hold one.
// The Swift suites that read this are SocialServicesTests,
// BskyFriendsServiceTests, ChallengeServiceTests, SnapshotTests and
// SmallStoresTests.

import path from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')
const NS = 'to.atpota.tracker'

/* ---- loading a service ------------------------------------------------------ */

// services/supabase.js reads import.meta.env, which Node does not have, so a
// service that imports it is bundled with that one module replaced, the way
// scripts/check-referrals.mjs loads referralService.js.
const NO_APPVIEW = 'export const supabase = null'

// An AppView that hands each query to globalThis.__valueTypesAppView as
// { table, head, filters } and answers what it returns.
const FAKE_APPVIEW = `
function query(table) {
  const q = { table, head: false, filters: [] }
  const keep = (op) => (column, value) => { q.filters.push([op, column, value]); return b }
  const b = {
    select(_columns, options) { if (options && options.head) q.head = true; return b },
    eq: keep('eq'), gt: keep('gt'), gte: keep('gte'), lte: keep('lte'), in: keep('in'),
    order() { return b }, limit() { return b },
    then(resolve, reject) { return Promise.resolve(globalThis.__valueTypesAppView(q)).then(resolve, reject) },
  }
  return b
}
export const supabase = { from: query }
`

async function bundle(rel, appView, fail) {
  let esbuild
  try {
    esbuild = await import('esbuild')
  } catch {
    fail('esbuild is not installed. Run npm install in the repo root (Vite brings it).')
  }
  let out
  try {
    out = await esbuild.build({
      entryPoints: [path.join(ROOT, rel)],
      bundle: true,
      write: false,
      format: 'esm',
      platform: 'node',
      logLevel: 'silent',
      // Empty, as outside a Vite build: no configured origin, no AppView.
      define: { 'import.meta.env': '{}' },
      plugins: [
        {
          name: 'appview',
          setup(build) {
            build.onResolve({ filter: /(^|\/)supabase\.js$/ }, () => ({ path: 'supabase', namespace: 'appview' }))
            build.onLoad({ filter: /.*/, namespace: 'appview' }, () => ({ contents: appView, loader: 'js' }))
          },
        },
      ],
    })
  } catch (err) {
    fail(`${rel} did not bundle:\n${err.message}`)
  }
  return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
}

// Runs `fn` with `fetch` answering `body` to every request, and puts the
// real one back.
async function withFetch(body, fn) {
  const real = globalThis.fetch
  globalThis.fetch = async () => ({ ok: true, status: 200, json: async () => body })
  try {
    return await fn()
  } finally {
    globalThis.fetch = real
  }
}

/* ---- referrals ---------------------------------------------------------------- */

// Every count around a threshold, the spec's own (03 §5.12), and some far out.
const COUNTS = [-1000, -4, -1, ...Array.from({ length: 31 }, (_, n) => n), 99, 100, 1000, 123456]

async function referrals(fail) {
  const svc = await bundle('src/services/referralService.js', NO_APPVIEW, fail)
  for (const name of ['REFERRAL_XP', 'PREMIUM_SCHEMES_AT', 'SUPPORTER_AT', 'REFERRAL_TIERS', 'referralTier', 'nextReferralReward', 'referralPerks']) {
    if (!(name in svc)) fail(`referralService.js no longer exports ${name}`)
  }
  return {
    xp: svc.REFERRAL_XP,
    premiumSchemesAt: svc.PREMIUM_SCHEMES_AT,
    supporterAt: svc.SUPPORTER_AT,
    tiers: svc.REFERRAL_TIERS.map((t) => ({ min: t.min, name: t.name })),
    counts: COUNTS.map((n) => ({ n, tier: svc.referralTier(n), next: svc.nextReferralReward(n), perks: svc.referralPerks(n) })),
  }
}

/* ---- actors ------------------------------------------------------------------- */

// Actors as Bluesky sends them (app.bsky.actor.defs#profileViewBasic and
// #profileView): `did` and `handle` always, the rest when the account has it.
const ACTORS = [
  { did: 'did:plc:miraokafor', handle: 'miraokafor.bsky.social', displayName: 'Mira Okafor', avatar: 'https://cdn.example/avatar/mira.jpg' },
  { did: 'did:plc:jonasberg', handle: 'jonasberg.bsky.social' },
  { did: 'did:plc:empty', handle: 'empty.test', displayName: '', avatar: '' },
  { did: 'did:plc:nulls', handle: 'nulls.test', displayName: null, avatar: null },
  { did: 'did:plc:nameonly', handle: 'nameonly.test', displayName: 'Name Only' },
  { did: 'did:plc:avataronly', handle: 'avataronly.test', avatar: 'https://cdn.example/avatar/only.jpg' },
  {
    did: 'did:web:sam.example',
    handle: 'sam.example',
    displayName: 'Sam 🏃🏽‍♀️ Lee',
    avatar: 'https://cdn.example/avatar/sam.jpg',
    description: 'Runs slowly.',
    labels: [],
    viewer: { muted: false },
    indexedAt: '2026-10-01T08:00:00.000Z',
  },
  { did: 'did:plc:spaces', handle: 'spaces.test', displayName: '  Padded  ', avatar: ' ' },
]

// What only the follow list is asked: a missing handle is '', and an actor
// with no `did` is left out.
const FOLLOWS_ONLY = [
  { did: 'did:plc:nohandle' },
  { did: 'did:plc:nullhandle', handle: null, displayName: 'Null Handle' },
  { did: 'did:plc:emptyhandle', handle: '', avatar: 'https://cdn.example/avatar/e.jpg' },
  { handle: 'nodid.test', displayName: 'No did' },
  { did: '', handle: 'emptydid.test' },
  { did: null, handle: 'nulldid.test' },
  {},
]

async function actors(load, fail) {
  const bsky = await load('src/services/bskyService.js')
  const friends = await bundle('src/services/friendsService.js', NO_APPVIEW, fail)

  const search = []
  for (const actor of ACTORS) {
    const found = await withFetch({ actors: [actor] }, () => bsky.searchActorsTypeahead('q', 8, { onError: (e) => fail(`searchActorsTypeahead: ${e.message}`) }))
    if (found.length !== 1) fail(`searchActorsTypeahead mapped ${JSON.stringify(actor)} to ${found.length} actors`)
    search.push({ actor, out: found[0] })
  }

  const follows = []
  for (const actor of [...ACTORS, ...FOLLOWS_ONLY]) {
    const answer = await withFetch({ follows: [actor] }, () => friends.loadBskyFollows('did:plc:alexrivera', { max: 200 }))
    if (!answer.answered || answer.follows.length > 1) fail(`loadBskyFollows answered ${JSON.stringify(answer)} for ${JSON.stringify(actor)}`)
    // `out` is left out for an actor the list drops.
    follows.push({ actor, out: answer.follows[0] })
  }
  if (!follows.some((f) => f.out === undefined)) fail('loadBskyFollows no longer leaves out an actor with no did')
  return { search, follows }
}

/* ---- open challenges ------------------------------------------------------------ */

const OWNER = 'did:plc:jonasberg'
const challengeUri = (rkey) => `at://${OWNER}/${NS}.challenge/${rkey}`
const NOW = '2026-10-18T19:20:00.000Z'
const template = (substrate, extra = {}) => ({
  $type: `${NS}.challenge`,
  name: 'A challenge',
  substrate,
  startDate: '2026-11-01T00:00:00.000Z',
  endDate: '2026-11-30T23:59:59.999Z',
  visibility: 'public',
  createdAt: '2026-10-10T09:00:00.000Z',
  ...extra,
})

// Rows of trackerapp_challenge_records that loadOpenChallenges lists (a
// record that names a challenge substrate, open to anyone), and how many
// people the AppView counts in each: a number, or an error answer.
const CHALLENGE_ROWS = [
  { row: { uri: challengeUri('3kopen1'), did: OWNER, handle: 'jonasberg.bsky.social', name: '100 km in November', start_date: '2026-11-01T00:00:00+00:00', end_date: '2026-11-30T23:59:59.999+00:00', visibility: 'public', record: template('number', { name: '100 km in November', goal: { type: 'reach', aggregation: 'sum', target: 1000 }, template: { unit: 'km', scale: 1 } }) }, count: 214 },
  { row: { uri: challengeUri('3kopen2'), did: OWNER, handle: null, name: 'Read every day', start_date: '2026-11-02T00:00:00+00:00', end_date: null, visibility: 'public', record: template('time', { name: 'Read every day', goal: { type: 'streak' } }) }, count: 0 },
  { row: { uri: challengeUri('3kopen3'), did: OWNER, handle: '', name: 'Notes', start_date: '2026-11-03T00:00:00+00:00', end_date: '2026-11-30T00:00:00+00:00', visibility: 'public', record: template('list', { allowlist: [] }) }, count: 1 },
  { row: { uri: challengeUri('3kopen4'), did: OWNER, name: 'No handle column', start_date: '2026-11-04T00:00:00+00:00', end_date: '2026-11-30T00:00:00+00:00', visibility: 'public', record: template('dataset') }, count: { error: { message: 'boom' } } },
  { row: { uri: challengeUri('3kopen5'), did: OWNER, handle: 'jonasberg.bsky.social', name: null, start_date: '2026-11-05T00:00:00+00:00', end_date: '2026-11-30T00:00:00+00:00', visibility: 'public', record: { substrate: 'project' } }, count: 2.7 },
]

// Rows it does not list. One with no record never reaches the mapper's
// `record || { name }`: with no substrate it is not a challenge to join.
const CHALLENGE_ROWS_DROPPED = [
  { uri: challengeUri('3kdrop1'), did: OWNER, handle: 'jonasberg.bsky.social', name: 'No record', start_date: '2026-11-06T00:00:00+00:00', end_date: null, visibility: 'public', record: null },
  { uri: challengeUri('3kdrop2'), did: OWNER, handle: 'jonasberg.bsky.social', name: 'A game', start_date: '2026-11-07T00:00:00+00:00', end_date: null, visibility: 'public', record: template('game') },
  { uri: challengeUri('3kdrop3'), did: OWNER, handle: 'jonasberg.bsky.social', name: 'Empty record', start_date: '2026-11-08T00:00:00+00:00', end_date: null, visibility: 'public', record: {} },
]

async function openChallenges(fail) {
  const svc = await bundle('src/services/challengeService.js', FAKE_APPVIEW, fail)
  const all = [...CHALLENGE_ROWS.map((c) => c.row), ...CHALLENGE_ROWS_DROPPED]
  globalThis.__valueTypesAppView = (q) => {
    if (q.head) {
      const uri = q.filters.find((f) => f[0] === 'eq' && f[1] === 'challenge_uri')?.[2]
      const count = CHALLENGE_ROWS.find((c) => c.row.uri === uri)?.count
      return typeof count === 'number' ? { count, error: null } : { count: null, ...count }
    }
    // The upcoming query (start_date > now) answers every row; the running one, none.
    return { data: q.filters.some((f) => f[0] === 'gt') ? all : [], error: null }
  }
  let answer
  try {
    answer = await svc.loadOpenChallenges({ limit: all.length, page: all.length, now: new Date(NOW) })
  } finally {
    delete globalThis.__valueTypesAppView
  }
  if (!answer.answered || answer.failed) fail(`loadOpenChallenges answered ${JSON.stringify(answer)}`)
  const listed = answer.items.map((i) => i.uri)
  const want = CHALLENGE_ROWS.map((c) => c.row.uri)
  if (JSON.stringify(listed) !== JSON.stringify(want)) fail(`loadOpenChallenges listed ${JSON.stringify(listed)}, not the ${want.length} rows value-types.mjs holds as open`)
  return {
    listed: CHALLENGE_ROWS.map((c, i) => ({ row: c.row, item: answer.items[i] })),
    dropped: CHALLENGE_ROWS_DROPPED,
  }
}

/* ---- the running clock ---------------------------------------------------------- */

// state/trackerStore.js is run the way scripts/check-shell.mjs runs it:
// bundled, with its outbox in memory. Its localStorage is a Map, and its
// PDS holds nothing but the timer record a case puts there.
const OUTBOX_IN_MEMORY = `
const ops = new Map()
export const opKey = (did, collection, rkey, space = null) => (space ? did + '::' + space + '::' + collection + '::' + rkey : did + '::' + collection + '::' + rkey)
export async function addOp(op) { ops.set(op.key, op) }
export async function addOps(list) { for (const op of list) ops.set(op.key, op) }
export async function deleteOp(key) { ops.delete(key) }
export async function deleteOpIf(key, op) { if (ops.get(key)?.id === op.id) ops.delete(key) }
export async function getOps(did) { return [...ops.values()].filter((o) => o.did === did).sort((a, b) => a.ts - b.ts) }
export async function getOp(key) { return ops.get(key) }
export async function countOps(did) { return (await getOps(did)).length }
`

async function bundleStore(fail) {
  let esbuild
  try {
    esbuild = await import('esbuild')
  } catch {
    fail('esbuild is not installed. Run npm install in the repo root (Vite brings it).')
  }
  const standIns = { [path.join(ROOT, 'src/state/outbox.js')]: OUTBOX_IN_MEMORY }
  let out
  try {
    out = await esbuild.build({
      stdin: {
        contents: "export * from './trackerStore.js'\nexport { exportDocument } from '../utils/exportData.js'",
        loader: 'js',
        resolveDir: path.join(ROOT, 'src/state'),
        sourcefile: 'value-types-store.js',
      },
      bundle: true,
      write: false,
      format: 'esm',
      platform: 'node',
      logLevel: 'silent',
      define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
      plugins: [
        {
          name: 'stand-ins',
          setup(build) {
            build.onResolve({ filter: /^\./ }, async (args) => {
              if (args.pluginData?.skip) return undefined
              const found = await build.resolve(args.path, { resolveDir: args.resolveDir, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
              return standIns[found.path] != null ? { path: found.path, namespace: 'stand-in' } : found
            })
            build.onLoad({ filter: /.*/, namespace: 'stand-in' }, (a) => ({ contents: standIns[a.path], loader: 'js' }))
          },
        },
      ],
    })
  } catch (err) {
    fail(`src/state/trackerStore.js did not bundle:\n${err.message}`)
  }
  return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
}

const ME = 'did:plc:alexrivera'
const READING = `at://${ME}/${NS}.time/3ktimereading`
// A time tracker in the personal space: its clock stays on this device, and
// the snapshot holds it the same way.
const SPACE_READING = `at://${ME}/space/${NS}.personal/self/${ME}/${NS}.time/3kspacereading`
const EARLIER = '2026-10-18T18:05:00.000Z'
const timerRecord = (extra = {}) => ({ $type: `${NS}.timer`, tracker: READING, startedAt: EARLIER, createdAt: EARLIER, ...extra })

// Every way the store makes or changes its running clock, in order. Each
// `start`, `restore` and `load` begins with no clock running; a `set` changes
// the clock the step before it left. `args` are the call's own (a `load` has
// the timer record another device left on the PDS).
const CLOCK_STEPS = [
  ['startClock', [{ uri: READING }]],
  ['startClock', [{ uri: READING }, {}]],
  ['startClock', [{ uri: READING }, { category: 'Fiction' }]],
  ['startClock', [{ uri: READING }, { note: 'Chapter 4' }]],
  ['startClock', [{ uri: READING }, { category: null, note: null }]],
  ['startClock', [{ uri: READING }, { category: '', note: '' }]],
  ['startClock', [{ uri: SPACE_READING }, { category: 'Deep work 🏃🏽‍♀️', note: 'With "quotes", a \\ and\na second line' }]],
  ['startClock', [{ uri: READING }, { category: 'Fiction', note: 'Chapter 4' }]],
  ['setClockCategory', ['Papers']],
  ['setClockCategory', []],
  ['setClockNote', ['Page 12']],
  ['setClockNote', [null]],
  ['setClockCategory', ['']],
  ['restoreClock', [{ trackerUri: READING, startedAt: EARLIER }]],
  ['restoreClock', [{ trackerUri: READING, startedAt: EARLIER, category: 'Fiction', note: 'Chapter 4' }]],
  ['restoreClock', [{ trackerUri: SPACE_READING, startedAt: '2026-10-18T19:05:00+01:00', category: 'Fiction' }]],
  ['load', [timerRecord()]],
  ['load', [timerRecord({ category: 'Fiction', note: 'Chapter 4' })]],
  ['load', [timerRecord({ category: '', note: '' })]],
  ['load', [timerRecord({ note: 'Chapter 4' })]],
]

const same = (a, b) => JSON.stringify(a) === JSON.stringify(b)

async function clocks(atClock, fail) {
  const store = await bundleStore(fail)
  for (const name of ['initTrackers', 'resetTrackers', 'getTrackerState', 'load', 'flush', 'startClock', 'cancelClock', 'restoreClock', 'setClockCategory', 'setClockNote', 'exportDocument']) {
    if (typeof store[name] !== 'function') fail(`trackerStore.js no longer exports ${name}`)
  }
  const held = new Map()
  let onPds = null
  const none = async () => {
    throw Object.assign(new Error('RecordNotFound'), { status: 400, error: 'RecordNotFound' })
  }
  const empty = async () => ({ data: { records: [], collections: [] } })
  const repo = {
    listRecords: empty,
    describeRepo: empty,
    getRecord: async ({ collection }) => (collection === `${NS}.timer` && onPds ? { data: { uri: `at://${ME}/${NS}.timer/self`, cid: 'bafyreitimer', value: onPds } } : none()),
    putRecord: async () => ({ data: {} }),
    createRecord: async () => ({ data: {} }),
    deleteRecord: async () => ({ data: {} }),
  }
  const real = { localStorage: Object.getOwnPropertyDescriptor(globalThis, 'localStorage'), navigator: Object.getOwnPropertyDescriptor(globalThis, 'navigator') }
  const put = (name, value) => Object.defineProperty(globalThis, name, { value, configurable: true, writable: true })
  put('localStorage', { getItem: (k) => (held.has(k) ? held.get(k) : null), setItem: (k, v) => void held.set(k, String(v)), removeItem: (k) => void held.delete(k) })
  put('navigator', { onLine: true })

  const state = () => store.getTrackerState()
  const snapshot = () => JSON.parse(held.get(`tracker-cache-v2-${ME}`))
  const idle = async () => {
    await store.cancelClock()
    await store.flush()
    if (state().runningTimer) fail('cancelClock left a clock running')
  }
  const rows = []
  try {
    await atClock(NOW, async () => {
      store.initTrackers({ com: { atproto: { repo } } }, ME, 'alexrivera.bsky.social')
      for (let n = 0; n < 400 && state().settledAt == null; n++) await new Promise((r) => setTimeout(r, 5))
      if (state().status !== 'ready') fail(`the store's first load ended ${state().status}`)
      for (const [how, args] of CLOCK_STEPS) {
        if (how === 'load') {
          await idle()
          onPds = args[0]
          await store.load()
          onPds = null
        } else if (how === 'startClock' || how === 'restoreClock') {
          await idle()
          const answer = await store[how](...args)
          if (how === 'restoreClock' && !answer?.ok) fail(`restoreClock refused ${JSON.stringify(args[0])}`)
        } else {
          if (!state().runningTimer) fail(`${how} has no clock to change`)
          store[how](...args)
        }
        const clock = snapshot().runningTimer
        if (!clock) fail(`${how}(${JSON.stringify(args)}) left no clock in the snapshot`)
        // The snapshot is JSON of the state, and the account's export
        // (utils/exportData.js#exportDocument) writes the same object.
        if (!same(clock, state().runningTimer)) fail(`after ${how} the snapshot's clock is not the state's`)
        if (!same(clock, store.exportDocument(state(), new Date(NOW)).runningTimer)) fail(`after ${how} exportDocument's clock is not the state's`)
        rows.push({ how, args, clock })
      }
      await idle()
      if (snapshot().runningTimer !== null) fail('a cancelled clock is not null in the snapshot')
    })
  } finally {
    store.resetTrackers()
    for (const name of ['localStorage', 'navigator']) {
      if (real[name]) Object.defineProperty(globalThis, name, real[name])
      else delete globalThis[name]
    }
  }
  return rows
}

/* ---- keys ----------------------------------------------------------------------- */

// localStorage finds a key by its UTF-16 code units, and `startsWith` reads
// a prefix the same way: nothing is normalized and a character is not a
// unit. Every string here is one Swift's `==` or `hasPrefix` reads
// otherwise for some other string here: two spellings of one character
// (composed and decomposed, a sign and its letter, Hangul and its jamo, two
// orders of two marks), a prefix that ends inside a character (CR of CR LF,
// a letter before its mark, part of an emoji), and beside them the app's
// own keys, where one account's DID starts another's. Each is written with
// escapes and this list is ASCII, so nothing that normalizes a file's text
// can turn one spelling into the other.
const KEYS = [
  '',
  'a',
  'A',
  'ab',
  '\r',
  '\n',
  '\r\n',
  '\r\nx',
  'K',
  'k',
  '\u212A', // the Kelvin sign: K to Swift
  'e',
  '\u00E9', // e with an acute, composed
  'e\u0301', // and decomposed
  '\u0301', // the mark alone
  '\u00E9x',
  'e\u0301x',
  'ex',
  '\u00C5', // A with a ring, composed
  'A\u030A', // and decomposed
  '\u212B', // the Angstrom sign
  'A\u0301\u0323', // an acute, then a dot below
  'A\u0323\u0301', // the same two marks the other way round
  '\uAC00', // a Hangul syllable
  '\u1100\u1161', // its two jamo
  '\u1100',
  '\uFB01', // the fi ligature: not "fi" to anyone
  'fi',
  '1',
  '1\uFE0F\u20E3', // keycap 1
  '\u{1F469}', // woman
  '\u{1F469}\u200D', // and a joiner
  '\u{1F469}\u200D\u{1F4BB}', // woman technologist
  '\u{1F1EC}', // a regional indicator
  '\u{1F1EC}\u{1F1E7}', // the flag it starts
  '\u0000',
  'a\u0000',
  'ui-theme',
  'tracker-cache-v2-',
  'tracker-cache-v2-did:plc:a',
  'tracker-cache-v2-did:plc:ab',
  'tracker-cache-v2-did:web:example.com',
  'tracker-cache-v2-did:web:example.com:u:alex',
  'tracker-checkin-device-did:plc:a',
]

// For each key: its code units, the keys a store that holds it finds it
// under (`same`: a Map, as localStorage looks one up), and the keys it
// starts with (`startsWith`), both as indexes into this list.
function keys(fail) {
  for (const key of KEYS) if (!key.isWellFormed()) fail(`${JSON.stringify(key)} is not well-formed UTF-16, so no Swift String holds it`)
  if (new Set(KEYS).size !== KEYS.length) fail('KEYS holds one key twice')
  const indexes = (test) => KEYS.flatMap((other, j) => (test(other) ? [j] : []))
  return KEYS.map((key) => {
    const stored = new Map([[key, 'held']])
    return {
      units: Array.from({ length: key.length }, (_, n) => key.charCodeAt(n)),
      same: indexes((other) => stored.has(other)),
      startsWith: indexes((other) => key.startsWith(other)),
    }
  })
}

/* ---- the output ----------------------------------------------------------------- */

export default function register({ fixture, load, atClock, fail }) {
  fixture(
    'js-value-types',
    async () => ({
      referrals: await referrals(fail),
      actors: await actors(load, fail),
      openChallenges: await openChallenges(fail),
      clocks: { steps: await clocks(atClock, fail) },
      keys: { rows: keys(fail) },
    }),
    { depth: 3 },
  )
}
