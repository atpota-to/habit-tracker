// F-services-social (03 §2.7, §2.8.5, §2.8.6, §2.8.10, §5.9, §5.12; unit 3f
// of K3.2, its first part): what bskyService.js, friendsService.js and
// levelingService.js do over the network, so Services/BskyService.swift,
// FriendsService.swift and LevelingService.swift are checked against them.
// Each function is run as it is, with `fetch` answering from the row's
// script and keeping every address it is asked for. The AppView is a real
// supabase-js client made as src/services/supabase.js makes one, its
// requests going through the same `fetch`; a row marked `dark` runs the
// module with `supabase === null`.
//
//   js-services-social.json
//     appView      the public Bluesky AppView every public read names (the default)
//     supabaseURL, anonKey   what the AppView client was made with
//     search       searchActorsTypeahead(query, limit, { onError }): `query` (absent: undefined),
//                  `limit` (absent: the default)
//     profiles     getProfiles(dids)
//     follows      loadBskyFollows(did, { max }): `did` (absent: undefined), `max` (absent: the default)
//     trackerNames loadPublicTrackerNames(dids), `dark`
//     level        loadLevel(did, { onError }), `dark`
//     levels       loadLevels(dids), `dark`
//     leaderboard  loadLeaderboard({ limit, onError }): `limit` (absent: the default), `dark`
//   Every row has `answers`, what fetch answered, one per request, in order:
//   `{ status, body }` (the body as text; absent: none) or `{ throws: true }`
//   (a TypeError "fetch failed", Node's own); `requests`, the address of each
//   request (all are GETs: the exporter checks); `result`; and, where the
//   function takes an `onError`, `errors`: what it heard, `{ kind }` with
//   kind `http` (and its `message`, "HTTP <status>"), `fetch` (the thrown
//   fetch itself), `syntax` (the body was not JSON), `type` (a TypeError
//   reading the answer) or `postgrest` (and its `code` and `message`).
//   A row may have `override`: the AppView address held under
//   `tracker-appview-url`, which appViewService.js reads at every call.
//
// A result is written as plain JSON: getProfiles' `Map` as `[did, profile]`
// pairs in its order, loadPublicTrackerNames' `byDid` and loadLevels' `Map`
// the same. A key that is not text (a profile or a row whose `did` is a
// number, or none) is left out: no caller ever asks for one.
//
// Left out on purpose, as a Swift value cannot hold it, and the exporter
// stops if one slips into a result: an actor or a follow whose `did` is not
// non-empty text (the search keeps it as `undefined`); a `handle`,
// `displayName`, `avatar` or `description` that is truthy and not text; a
// tracker row's `created_at` that is truthy and not text; a level's
// `handle` that is truthy and not text, and an XP that is not finite. The
// Swift suites hold those readings by hand.
//
// Every row is on a list or drawn from a seeded generator (mulberry32), and
// `setTimeout` runs at once while a read runs (supabase-js waits between
// its retries), so a second run writes the same bytes and waits for
// nothing. The Swift suites that read this are BskyFriendsServiceTests and
// SocialServicesTests.

import path from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')
const APPVIEW = 'https://public.api.bsky.app'
const SUPABASE_URL = 'https://appview.supabase.test'
const ANON_KEY = 'anon-key.for-tests'
const APPVIEW_KEY = 'tracker-appview-url'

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

/* ---- loading the services ------------------------------------------------------ */

// services/supabase.js reads import.meta.env, which Node does not have, so a
// service that imports it is bundled with that one module replaced: by
// `null` (the dark AppView), or by the client made below.
const DARK = 'export const supabase = null'
const LIVE = 'export const supabase = globalThis.__servicesSocialSupabase'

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

async function services(fail) {
  const entry = path.join(ROOT, 'node_modules/@supabase/supabase-js/dist/index.mjs')
  const { createClient } = await import(pathToFileURL(entry).href)
  // As supabase.js makes it; its requests go to whatever `fetch` is now.
  const client = createClient(SUPABASE_URL, ANON_KEY, { db: { schema: 'trackerapp' }, global: { fetch: (...args) => globalThis.fetch(...args) } })
  // Its auth half starts its timers the first time it is asked for a
  // session, which every read asks; asked once here, before any read runs.
  await client.auth.getSession()
  globalThis.__servicesSocialSupabase = client
  try {
    return {
      bsky: await bundle('src/services/bskyService.js', DARK, fail),
      friends: { live: await bundle('src/services/friendsService.js', LIVE, fail), dark: await bundle('src/services/friendsService.js', DARK, fail) },
      leveling: { live: await bundle('src/services/levelingService.js', LIVE, fail), dark: await bundle('src/services/levelingService.js', DARK, fail) },
    }
  } finally {
    delete globalThis.__servicesSocialSupabase
  }
}

/* ---- running one read ------------------------------------------------------------ */

const NULL_BODY = new Set([204, 205, 304])

// Runs `fn` with fetch answering from `answers` in turn. Answers no request
// took are cut from the row, so a row holds only what its requests took.
async function run(fail, what, answers, fn, { override } = {}) {
  const requests = []
  const heard = []
  const realFetch = globalThis.fetch
  const realTimeout = globalThis.setTimeout
  const hadStorage = 'localStorage' in globalThis
  globalThis.fetch = async (url, init = {}) => {
    if ((init.method || 'GET') !== 'GET') fail(`${what}: a ${init.method} request`)
    requests.push(String(url))
    const answer = answers[requests.length - 1]
    if (!answer) fail(`${what}: request ${requests.length} has no answer (${answers.length} given): ${url}`)
    if (answer.throws) {
      const err = new TypeError('fetch failed')
      err.thrownByFetch = true
      throw err
    }
    if (NULL_BODY.has(answer.status) && answer.body !== undefined) fail(`${what}: status ${answer.status} cannot have a body`)
    return new Response(answer.body ?? null, { status: answer.status })
  }
  globalThis.setTimeout = (cb, _ms, ...args) => realTimeout(cb, 0, ...args)
  if (override !== undefined) {
    globalThis.localStorage = { getItem: (k) => (k === APPVIEW_KEY ? override : null), setItem() {}, removeItem() {} }
  }
  let result
  try {
    result = await fn((e) => heard.push(errorOf(e, what, fail)))
  } finally {
    globalThis.fetch = realFetch
    globalThis.setTimeout = realTimeout
    if (override !== undefined && !hadStorage) delete globalThis.localStorage
  }
  answers.length = requests.length
  return { requests, result, heard }
}

function errorOf(e, what, fail) {
  if (e?.thrownByFetch) return { kind: 'fetch' }
  if (e instanceof SyntaxError) return { kind: 'syntax' }
  if (e instanceof TypeError) return { kind: 'type' }
  if (e instanceof Error) {
    if (!/^HTTP \d{3}$/.test(e.message)) fail(`${what}: heard an error the port does not word: ${e.message}`)
    return { kind: 'http', message: e.message }
  }
  if (e && typeof e === 'object' && typeof e.message === 'string') return { kind: 'postgrest', code: e.code ?? '', message: e.message }
  fail(`${what}: heard ${JSON.stringify(e)}`)
}

/* ---- answers ------------------------------------------------------------------------ */

const J = (status, json) => ({ status, body: JSON.stringify(json) })
const T = (status, body) => (body === undefined ? { status } : { status, body })
const THROWS = { throws: true }
const PG_ERROR = { code: '42703', message: 'column trackerapp_levels.xpp does not exist', details: null, hint: null }

// Statuses that are no answer to read, each with a body a host might send.
const FAILURES = [T(500, 'Internal Server Error'), J(502, { error: 'UpstreamFailure' }), T(404), J(400, { error: 'InvalidRequest', message: 'bad' }), T(429, 'slow down'), T(301), T(401)]

/* ---- actors ----------------------------------------------------------------------- */

const ACTORS = [
  { did: 'did:plc:miraokafor', handle: 'miraokafor.bsky.social', displayName: 'Mira Okafor', avatar: 'https://cdn.example/avatar/mira.jpg' },
  { did: 'did:plc:jonasberg', handle: 'jonasberg.bsky.social' },
  { did: 'did:plc:empty', handle: 'empty.test', displayName: '', avatar: '' },
  { did: 'did:plc:nulls', handle: 'nulls.test', displayName: null, avatar: null },
  { did: 'did:plc:nameonly', handle: 'nameonly.test', displayName: 'Name Only' },
  { did: 'did:web:sam.example', handle: 'sam.example', displayName: 'Sam 🏃🏽‍♀️ Lee', avatar: 'https://cdn.example/avatar/sam.jpg', description: 'Runs slowly.', labels: [], viewer: { muted: false } },
  { did: 'did:plc:spaces', handle: 'spaces.test', displayName: '  Padded  ', avatar: ' ' },
  { did: 'did:plc:cafe', handle: 'café.test', displayName: 'Cafe\u0301 au lait' },
]

// What a follow list or a profile list may also hold: nobody to show.
const NOBODY = [{ handle: 'nodid.test', displayName: 'No did' }, { did: '', handle: 'emptydid.test' }, { did: null, handle: 'nulldid.test' }, {}]

/* ---- search -------------------------------------------------------------------------- */

const QUERIES = ['mira', '  mira  ', 'a b', 'é', 'Ünïcode 🏃', '\u00a0x\u00a0', '\u200bx', '\u0085x', 'q&limit=1', '100%', 'did:plc:x', '\ufeffy\ufeff']

function searchAnswers(r) {
  const actors = Array.from({ length: r.int(0, 6) }, () => r.pick(ACTORS))
  return r.pick([
    () => J(200, { actors }),
    () => J(200, { actors, cursor: 'c' }),
    () => J(200, { actors: [] }),
    () => J(200, {}),
    () => J(200, { actors: null }),
    () => J(200, { actors: r.pick(['abc', {}, 5, true]) }),
    () => J(200, { actors: [...actors, null] }),
    () => J(200, r.pick([null, [], 'text', 7])),
    () => T(200, r.pick(['not json', '', '{"actors":'])),
    () => T(204),
    () => r.pick(FAILURES),
    () => THROWS,
  ])()
}

async function searchRows(svc, fail, r, times) {
  const rows = [
    // 03 §5.9's own.
    { query: '  ', answers: [] },
    { query: 'mira', answers: [J(200, { actors: [{ did: 'did:plc:a', handle: 'a.test' }] })] },
    { query: 'mira', answers: [T(500)] },
    { query: 'mira', limit: 8, answers: [T(502)] },
    { query: 'mira', limit: 8, answers: [THROWS] },
    { answers: [] },
    { query: null, answers: [] },
    { query: '', answers: [] },
    { query: '\t\n ', answers: [] },
    { query: 'mira', override: 'https://appview.example///', answers: [J(200, { actors: ACTORS.slice(0, 3) })] },
    { query: 'mira', limit: 0, answers: [J(200, { actors: ACTORS })] },
  ]
  for (const query of QUERIES) rows.push({ query, limit: r.pick([undefined, 8, 5, 25, 100]), answers: [searchAnswers(r)] })
  for (let n = 0; n < 50 * times; n++) rows.push({ query: r.pick(QUERIES), limit: r.pick([undefined, 8, 3]), answers: [searchAnswers(r)] })

  const out = []
  for (const row of rows) {
    const what = `search ${JSON.stringify(row.query)}`
    const args = 'limit' in row && row.limit !== undefined ? [row.limit] : [undefined]
    const { requests, result, heard } = await run(fail, what, row.answers, (onError) => svc.searchActorsTypeahead(row.query, ...args, { onError }), row)
    for (const a of result) {
      if (typeof a.did !== 'string' || !a.did || typeof a.handle !== 'string') fail(`${what}: an actor Swift cannot hold: ${JSON.stringify(a)}`)
    }
    const kept = { ...row }
    if (kept.limit === undefined) delete kept.limit
    if (kept.query === undefined) delete kept.query
    out.push({ ...kept, requests, result, errors: heard })
  }
  return out
}

/* ---- profiles -------------------------------------------------------------------------- */

const didN = (n) => `did:plc:p${String(n).padStart(3, '0')}`

function profileOf(did, r) {
  const p = { did, handle: `${did.slice(8)}.test` }
  if (r.chance(0.3)) p.displayName = r.pick(['Pat', '', null, 'Zoë 🌱'])
  if (r.chance(0.2)) p.avatar = r.pick(['https://cdn.example/a.jpg', '', null])
  if (r.chance(0.2)) p.description = r.pick(['Bio.', '', null, 'Line one\nline two'])
  if (r.chance(0.1)) p.handle = r.pick([null, undefined])
  if (p.handle === undefined) delete p.handle
  return p
}

function profilesAnswer(chunk, r) {
  const list = chunk.filter(() => r.chance(0.85)).map((d) => profileOf(d, r))
  if (r.chance(0.2) && list.length) list.splice(r.int(0, list.length), 0, null)
  if (r.chance(0.15)) list.push(r.pick([5, 'x', [], { did: 7 }, ...NOBODY]))
  if (r.chance(0.1) && list.length) list.push({ ...list[0], displayName: 'Again' })
  if (r.chance(0.1)) list.push(profileOf('did:plc:stranger', r))
  return r.pick([
    () => J(200, { profiles: list }),
    () => J(200, { profiles: list }),
    () => J(200, { profiles: list }),
    () => J(200, { profiles: r.pick(['abc', {}, 5, true, null, []]) }),
    () => J(200, {}),
    () => J(200, null),
    () => T(200, 'not json'),
    () => r.pick(FAILURES),
    () => THROWS,
  ])()
}

async function profileRows(svc, fail, r, times) {
  const twentySix = Array.from({ length: 26 }, (_, n) => didN(n))
  const rows = [
    // 03 §5.9: 26 unique, a null, "" and a duplicate: two requests, 25 then 1.
    { dids: [...twentySix.slice(0, 10), null, '', twentySix[3], ...twentySix.slice(10)], plan: [{ ok: true }, { ok: true }] },
    { dids: twentySix, plan: [{ status: 500 }, { ok: true }] },
    { dids: [], plan: [] },
    { dids: [null, ''], plan: [] },
    { dids: ['did:plc:caf\u00e9', 'did:plc:cafe\u0301', 'did:plc:caf\u00e9'], plan: [{ ok: true }] },
    { dids: [didN(1)], override: 'https://appview.example/', plan: [{ ok: true }] },
  ]
  for (let n = 0; n < 36 * times; n++) {
    const size = r.pick([1, 2, 3, 5, 12, 26])
    const dids = Array.from({ length: size }, () => didN(r.int(0, 80)))
    if (r.chance(0.3)) dids.splice(r.int(0, dids.length), 0, r.pick([null, '']))
    rows.push({ dids })
  }
  const out = []
  for (const row of rows) {
    const what = `profiles ${row.dids.length}`
    const unique = [...new Set(row.dids.filter(Boolean))]
    const answers = []
    for (let i = 0, c = 0; i < unique.length; i += 25, c++) {
      const chunk = unique.slice(i, i + 25)
      const plan = row.plan?.[c]
      if (plan?.ok) answers.push(J(200, { profiles: chunk.map((d) => profileOf(d, r)) }))
      else if (plan?.status) answers.push(T(plan.status))
      else answers.push(profilesAnswer(chunk, r))
    }
    const { requests, result } = await run(fail, what, answers, () => svc.getProfiles(row.dids), row)
    const pairs = []
    for (const [did, p] of result) {
      if (typeof did !== 'string') continue
      for (const key of ['displayName', 'avatar', 'description']) if (typeof p[key] !== 'string') fail(`${what}: a ${key} Swift cannot hold`)
      if (p.handle != null && typeof p.handle !== 'string') fail(`${what}: a handle Swift cannot hold`)
      pairs.push([did, p])
    }
    out.push({ dids: row.dids, ...(row.override ? { override: row.override } : {}), answers, requests, result: pairs })
  }
  return out
}

/* ---- follows ---------------------------------------------------------------------------- */

function followsPage(r, size) {
  const actor = () => (r.chance(0.7) ? { did: `did:plc:f${r.int(0, 999)}`, handle: `f${r.int(0, 999)}.test` } : { ...r.pick(ACTORS), did: `did:plc:f${r.int(0, 999)}` })
  const list = Array.from({ length: size }, () => (r.chance(0.08) ? r.pick([null, ...NOBODY, 'x', 5]) : actor()))
  if (r.chance(0.1)) list.forEach((a) => a && typeof a === 'object' && r.chance(0.3) && (a.handle = r.pick([null, ''])))
  return list
}

function followsAnswers(r) {
  const pages = []
  const count = r.int(1, 4)
  for (let p = 0; p < count; p++) {
    const size = r.pick([0, 1, 2, 3, 5, 8])
    // The last page scripted ends the list, so the loop never asks past the script.
    const cursor = p === count - 1 ? r.pick([undefined, '', null, 0, false]) : r.pick(['c1', `page-${p + 1}`, 'c2', undefined, '', null, 5, { at: 1 }, [1, 2], true, 'a b&c'])
    const body = { follows: followsPage(r, size) }
    if (cursor !== undefined) body.cursor = cursor
    if (r.chance(0.1)) body.follows = r.pick([null, 'abc', {}, 7, true, []])
    pages.push(r.pick([() => J(200, body), () => J(200, body), () => J(200, body), () => J(200, body), () => r.pick(FAILURES), () => THROWS, () => T(200, 'not json')])())
  }
  return pages
}

async function followRows(svc, fail, r, times) {
  // A page of `n` follows with only a `did` (the rest read as '').
  const page = (n, from, cursor) => {
    const body = { follows: Array.from({ length: n }, (_, i) => ({ did: `did:plc:f${from + i}` })) }
    if (cursor !== undefined) body.cursor = cursor
    return J(200, body)
  }
  const rows = [
    // 03 §5.9's own (BskyFriendsServiceTests also writes them out by hand).
    { did: 'did:plc:me', answers: [page(100, 0, 'c1'), page(100, 100, 'c2'), page(100, 200, 'c3')] },
    { did: 'did:plc:me', answers: [page(30, 0, 'c1'), page(0, 30, 'c2')] },
    { did: 'did:plc:me', answers: [T(500)] },
    { did: 'did:plc:me', answers: [page(100, 0, 'c1'), THROWS] },
    { did: 'did:plc:me', answers: [page(40, 0)] },
    { answers: [] },
    { did: null, answers: [] },
    { did: '', answers: [] },
    { did: 'did:plc:me', max: 0, answers: [] },
    { did: 'did:plc:me', max: -1, answers: [] },
    { did: 'did:plc:me', max: 1, answers: [page(3, 0, 'c1')] },
    { did: 'did:plc:me', override: 'https://appview.example', answers: [page(2, 0)] },
    { did: 'did:web:sam.example', max: 101, answers: [page(100, 0, 'c1'), page(1, 100, 'c2')] },
  ]
  for (let n = 0; n < 50 * times; n++) {
    rows.push({ did: r.pick(['did:plc:me', 'did:web:sam.example', 'did:plc:caf\u00e9']), max: r.pick([undefined, 200, 1, 3, 5, 7, 12]), answers: followsAnswers(r) })
  }
  const out = []
  for (const row of rows) {
    const what = `follows ${JSON.stringify(row.did)} ${row.max}`
    const opts = row.max === undefined ? {} : { max: row.max }
    const { requests, result } = await run(fail, what, row.answers, () => svc.loadBskyFollows(row.did, opts), row)
    for (const a of result.follows) {
      if (typeof a.did !== 'string' || !a.did) fail(`${what}: a follow Swift cannot hold`)
      for (const key of ['handle', 'displayName', 'avatar']) if (typeof a[key] !== 'string') fail(`${what}: a ${key} Swift cannot hold`)
    }
    const kept = { ...row }
    if (kept.did === undefined) delete kept.did
    if (kept.max === undefined) delete kept.max
    out.push({ ...kept, requests, result })
  }
  return out
}

/* ---- the AppView's rows ------------------------------------------------------------------ */

const NAMES = ['Run', 'Sleep', '', null, 5, 1.5, true, false, 0, { a: 1 }, [1, [2, 3]], 'Zoë 🌱', 'BJJ', 1e21, -0.5]
const CREATED = ['2026-09-01T07:00:00+00:00', '2026-10-18T19:20:00.123456+00:00', null, '', 0, false, undefined]

function trackerRow(dids, r) {
  const row = {}
  const did = r.chance(0.9) ? r.pick(dids) : r.pick([undefined, null, '', 7, 'did:plc:stranger'])
  if (did !== undefined) row.did = did
  const name = r.chance(0.7) ? r.pick(['Run', 'Sleep', 'Read', 'Guitar practice']) : r.pick(NAMES)
  if (name !== undefined) row.name = name
  const created = r.pick(CREATED)
  if (created !== undefined) row.created_at = created
  return row
}

function namesAnswer(chunk, r) {
  const rows = Array.from({ length: r.int(0, 12) }, () => trackerRow(chunk, r))
  if (r.chance(0.1)) rows.splice(r.int(0, rows.length), 0, r.pick([null, 5, 'x', []]))
  return r.pick([
    () => J(200, rows),
    () => J(200, rows),
    () => J(200, rows),
    () => J(200, rows),
    () => J(200, r.pick([{}, null, 'abc', 5])),
    () => J(400, PG_ERROR),
    () => J(500, { message: 'boom' }),
    () => T(200, 'not json'),
    () => T(404, '[]'),
    () => T(404),
    () => J(503, { code: 'PGRST002', message: 'Retrying.' }),
    () => THROWS,
  ])()
}

async function trackerNameRows(svc, fail, r, times) {
  const did = (n) => `did:plc:t${String(n).padStart(3, '0')}`
  const rows = [
    // 03 §5.9: 120 DIDs → three queries, 50, 50 and 20.
    { dids: Array.from({ length: 120 }, (_, n) => did(n)) },
    { dids: Array.from({ length: 120 }, (_, n) => did(n)), plan: [J(400, PG_ERROR)] },
    { dids: [did(1), 'nope', ' did:plc:x', 'DID:plc:y', did(1), 'did:', 'did:\u0301x'] },
    { dids: [] },
    { dids: ['not-a-did'] },
    { dids: [did(1), did(2)], dark: true },
  ]
  for (let n = 0; n < 36 * times; n++) {
    const size = r.pick([1, 2, 3, 5, 8, 12, 51])
    const dids = Array.from({ length: size }, () => (r.chance(0.95) ? did(r.int(0, 150)) : r.pick(['x', '', 'did:', 'Did:plc:a'])))
    rows.push({ dids, ...(r.chance(0.05) ? { dark: true } : {}) })
  }
  const out = []
  for (const row of rows) {
    const what = `trackerNames ${row.dids.length}`
    const unique = [...new Set(row.dids.filter((d) => typeof d === 'string' && d.startsWith('did:')))]
    const answers = []
    if (!row.dark) {
      for (let i = 0, c = 0; i < unique.length; i += 50, c++) {
        const chunk = unique.slice(i, i + 50)
        const planned = row.plan?.[c]
        // A thrown fetch or a 503 is sent again up to three times: four
        // failures, or two and then an answer.
        const first = planned ?? namesAnswer(chunk, r)
        if (first.throws || first.status === 503) answers.push(...(r.chance(0.5) ? [first, first, first, first] : [first, first, J(200, [trackerRow(chunk, r)])]))
        else answers.push(first)
      }
    }
    const fn = row.dark ? svc.dark : svc.live
    const { requests, result } = await run(fail, what, answers, () => fn.loadPublicTrackerNames(row.dids))
    const byDid = []
    for (const [key, list] of result.byDid) {
      if (typeof key !== 'string') continue
      for (const t of list) if (t.createdAt !== null && typeof t.createdAt !== 'string') fail(`${what}: a created_at Swift cannot hold`)
      byDid.push([key, list])
    }
    out.push({ dids: row.dids, ...(row.dark ? { dark: true } : {}), answers, requests, result: { byDid, answered: result.answered } })
  }
  return out
}

const XPS = [120, '120', 'abc', null, undefined, 0, -5, 1.5, '1e3', '0x10', true, [7], 1e20, '', ' 42 ', 0.5, -0.5]

function levelRow(did, r) {
  const row = {}
  if (did !== undefined) row.did = did
  const handle = r.pick(['a.test', null, '', undefined, 'zoë.test'])
  if (handle !== undefined) row.handle = handle
  const xp = r.chance(0.6) ? r.int(0, 5000) : r.pick(XPS)
  if (xp !== undefined) row.xp = xp
  const badge = r.pick(['sprout', null, '', undefined, 'first-log'])
  if (badge !== undefined) row.equipped_badge = badge
  return row
}

// `keyed`: loadLevels' rows, where a `did` that is not text only keys the
// row out of reach; the other reads hand it on, which a Swift value cannot hold.
function levelAnswer(dids, r, many, keyed = false) {
  const odd = keyed ? [undefined, 7, 'did:plc:stranger'] : [undefined, 'did:plc:stranger']
  const rows = Array.from({ length: many ? r.int(0, 8) : r.pick([0, 1, 1, 1, 2]) }, () => levelRow(r.chance(0.9) ? r.pick(dids) : r.pick(odd), r))
  if (r.chance(0.08)) rows.splice(r.int(0, rows.length), 0, r.pick([null, 5, 'x']))
  return r.pick([
    () => J(200, rows),
    () => J(200, rows),
    () => J(200, rows),
    () => J(200, rows),
    () => J(200, r.pick([{}, null, 'abc', 5, { did: dids[0], xp: 3 }])),
    () => J(400, PG_ERROR),
    () => J(500, { message: 'boom' }),
    () => T(200, 'not json'),
    () => T(404, '[]'),
    () => T(404),
    () => THROWS,
  ])()
}

// A thrown fetch or a 503 is retried three times: four answers.
const withRetries = (first, r) => [first, ...(first.throws || first.status === 503 ? [first, first, r.chance(0.5) ? first : J(200, [])] : [])]

async function levelRows(svc, fail, r, times) {
  const A = 'did:plc:a'
  const rows = [
    // 03 §5.12's own.
    { did: A, answers: withRetries(T(500, '{"code":"XX000","message":"boom"}'), r) },
    { did: A, answers: [J(200, [])] },
    { did: A, answers: [J(200, [{ did: A, handle: null, xp: '120', equipped_badge: null }])] },
    { did: A, answers: [J(200, [{ did: A, handle: 'a.test', xp: 'abc', equipped_badge: 'sprout' }])] },
    { did: A, answers: [J(200, [{ did: A, xp: 1 }, { did: A, xp: 2 }])] },
    { did: A, answers: [J(200, [null])] },
    { did: A, answers: [J(200, [5])] },
    { did: A, answers: [THROWS, THROWS, THROWS, THROWS] },
    { did: A, answers: [], dark: true },
    { answers: [] },
    { did: null, answers: [] },
    { did: '', answers: [] },
  ]
  for (let n = 0; n < 50 * times; n++) rows.push({ did: r.pick([A, 'did:plc:b', 'did:web:sam.example']), answers: withRetries(levelAnswer([A], r, false), r) })
  const out = []
  for (const row of rows) {
    const what = `level ${JSON.stringify(row.did)}`
    const fn = row.dark ? svc.dark : svc.live
    const { requests, result, heard } = await run(fail, what, row.answers, (onError) => fn.loadLevel(row.did, { onError }))
    checkLevel(result, what, fail)
    const kept = { ...row }
    if (kept.did === undefined) delete kept.did
    out.push({ ...kept, requests, result, errors: heard })
  }
  return out
}

function checkLevel(level, what, fail) {
  if (level === null) return
  if (level.did !== undefined && typeof level.did !== 'string') fail(`${what}: a did Swift cannot hold`)
  if (level.handle !== null && typeof level.handle !== 'string') fail(`${what}: a handle Swift cannot hold`)
  if (!Number.isFinite(level.xp)) fail(`${what}: an XP Swift cannot hold`)
  if (typeof level.equippedBadge !== 'string') fail(`${what}: a badge Swift cannot hold`)
}

async function levelsRows(svc, fail, r, times) {
  const did = (n) => `did:plc:l${n}`
  const rows = [
    { dids: [did(1), null, '', did(1), did(2)], answers: [J(200, [levelRow(did(1), r), levelRow(did(2), r)])] },
    { dids: [did(1), did(2), did(3)], answers: [J(200, [levelRow(did(1), r), null, levelRow(did(3), r)])] },
    { dids: [did(1)], answers: [J(200, [levelRow(did(1), r), { ...levelRow(did(1), r), xp: 9 }])] },
    { dids: [did(1)], answers: [J(400, PG_ERROR)] },
    { dids: [], answers: [] },
    { dids: [null, ''], answers: [] },
    { dids: [did(1)], dark: true, answers: [] },
  ]
  for (let n = 0; n < 40 * times; n++) {
    const dids = Array.from({ length: r.int(1, 12) }, () => (r.chance(0.9) ? did(r.int(0, 20)) : r.pick([null, ''])))
    const live = dids.filter(Boolean)
    rows.push({ dids, answers: live.length ? withRetries(levelAnswer(live, r, true, true), r) : [] })
  }
  const out = []
  for (const row of rows) {
    const what = `levels ${row.dids.length}`
    const fn = row.dark ? svc.dark : svc.live
    const { requests, result } = await run(fail, what, row.answers, () => fn.loadLevels(row.dids))
    const pairs = []
    for (const [key, level] of result) {
      if (typeof key !== 'string') continue
      checkLevel(level, what, fail)
      pairs.push([key, level])
    }
    out.push({ ...row, requests, result: pairs })
  }
  return out
}

async function leaderboardRows(svc, fail, r, times) {
  const did = (n) => `did:plc:b${n}`
  const rows = [
    // 03 §5.12: a 500 answers [] and is heard once.
    { answers: withRetries(J(500, { code: 'XX000', message: 'boom' }), r) },
    { answers: [J(200, [{ did: did(1), xp: 300 }, { did: did(2), xp: 0 }, { did: did(3), xp: '120' }, { did: did(4), xp: 'abc' }, null, { did: did(5), xp: 0.5 }])] },
    { answers: [J(200, { did: did(1), xp: 3 })] },
    { answers: [J(200, 'abc')] },
    { answers: [J(200, null)] },
    { answers: [THROWS, THROWS, THROWS, THROWS] },
    { limit: 10, answers: [J(200, [])] },
    { limit: 0, answers: [J(200, [])] },
    { dark: true, answers: [] },
  ]
  for (let n = 0; n < 40 * times; n++) {
    const dids = Array.from({ length: 30 }, (_, i) => did(i))
    rows.push({ ...(r.chance(0.3) ? { limit: r.pick([10, 25, 100]) } : {}), answers: withRetries(levelAnswer(dids, r, true), r) })
  }
  const out = []
  for (const row of rows) {
    const what = `leaderboard ${row.limit}`
    const fn = row.dark ? svc.dark : svc.live
    const opts = row.limit === undefined ? {} : { limit: row.limit }
    const { requests, result, heard } = await run(fail, what, row.answers, (onError) => fn.loadLeaderboard({ ...opts, onError }))
    for (const level of result) checkLevel(level, what, fail)
    out.push({ ...row, requests, result, errors: heard })
  }
  return out
}

/* ---- the fixture -------------------------------------------------------------------------- */

async function buildSocial(fail, { times = 1, seed = 0 } = {}) {
  const svc = await services(fail)
  return {
    appView: APPVIEW,
    supabaseURL: SUPABASE_URL,
    anonKey: ANON_KEY,
    search: await searchRows(svc.bsky, fail, random(3101 + seed), times),
    profiles: await profileRows(svc.bsky, fail, random(3102 + seed), times),
    follows: await followRows(svc.friends.live, fail, random(3103 + seed), times),
    trackerNames: await trackerNameRows(svc.friends, fail, random(3104 + seed), times),
    level: await levelRows(svc.leveling, fail, random(3105 + seed), times),
    levels: await levelsRows(svc.leveling, fail, random(3106 + seed), times),
    leaderboard: await leaderboardRows(svc.leveling, fail, random(3107 + seed), times),
  }
}

export default function register({ fixture, fail }) {
  fixture('js-services-social', () => buildSocial(fail, { times: 1, seed: 0 }), { depth: 2 })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many drawn rows, from seeds moved on by `seed`. Nothing here writes a
 * file. A script outside the repo imports this and writes the answer into a
 * scratch folder as `js-services-social.json`, for the suites to read from
 * the folder `TRACKERKIT_SERVICES_SOCIAL_FIXTURES` names.
 */
export async function build({ fail, times = 1, seed = 0 }) {
  return buildSocial(fail, { times, seed })
}
