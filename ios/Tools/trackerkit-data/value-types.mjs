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
//
// Nothing here reads the clock, a zone or the network: `fetch` and the
// AppView client are stood in for while a service runs, and every moment is
// passed in. A key the JS left undefined is left out.
//
// What is left out on purpose, because a Swift value cannot hold it:
// - searchActorsTypeahead keeps an actor with no `did` or no `handle` as it
//   is (`did: undefined`). Bluesky's lexicon requires both, and an
//   ActorSummary has both, so the search rows all have them.
// - a `displayName` or an `avatar` that is truthy and not a string (a
//   number) passes through the JS as it is. The Swift reads it as missing.
// The Swift suites that read this are SocialServicesTests,
// BskyFriendsServiceTests and ChallengeServiceTests.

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

/* ---- the output ----------------------------------------------------------------- */

export default function register({ fixture, load, fail }) {
  fixture(
    'js-value-types',
    async () => ({
      referrals: await referrals(fail),
      actors: await actors(load, fail),
      openChallenges: await openChallenges(fail),
    }),
    { depth: 3 },
  )
}
