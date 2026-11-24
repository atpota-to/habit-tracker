// F-services-social-2 (03 §2.4.8, §2.4.10, §2.8.9, §2.8.12, §2.8.13,
// §2.8.14, §5.12; unit 3f of K3.2, its second part): what
// discoveryService.js, referralService.js, reportService.js and
// supporterService.js do over the network, so Services/DiscoveryService.swift,
// ReferralService.swift, ReportService.swift and SupporterService.swift are
// checked against them. Each function is run as it is, with `fetch`
// answering from the row's script and keeping every request. The AppView is
// a real supabase-js client made as src/services/supabase.js makes one, its
// requests going through the same `fetch`; a row marked `dark` runs the
// module with `supabase === null`. The backend's address and the web app's
// origin are the build's `VITE_BACKEND_URL` and `VITE_APP_URL`, so a module
// is built once for each one a row names.
//
//   js-services-social-2.json
//     supabaseURL, anonKey   what the AppView client was made with
//     discover        loadDiscoverTrackers({ kind, search, sort, limit }): each absent for the default; `dark`;
//                     `result` `{ configured, items }` (items as the JS handed them on) or `thrown`
//     savers          loadTrackerSavers(uri, limit): `uri` and `limit` absent for undefined; `dark`;
//                     `result` (the rows) or `thrown`
//     referralCount   loadReferralCount(did) and readReferralCount(did) over the same answers:
//                     `did` absent for undefined; `dark`; `load`, `read` (null for null)
//     leaderboard     loadReferralLeaderboard({ limit }): `limit` absent for the default; `dark`;
//                     `result` `[{ did, handle, referrals }]` (`did` absent where the JS left it undefined)
//     inviteLinks     buildInviteLink({ handle, did, path, params }): `origin` the build's VITE_APP_URL
//                     (absent: none), `params` as `[name, value]` pairs (the JS is handed the object
//                     they make; no name repeats), each other field absent for undefined; `result`
//     captureRef      captureRefFromUrl() with `location.href` = `href` and `tracker-pending-ref`
//                     holding `stored` (absent: nothing): `result`, `storedAfter` (absent: nothing)
//     reports         submitReport({ sessionToken: token }, subject, reason, details): `backend` the
//                     build's VITE_BACKEND_URL (absent: none), `token`, `subject` and `details` absent
//                     for undefined; `requests` `[{ method, url, headers, body }]`; `result` (absent for
//                     undefined) or `thrown` `{ message, status, code, failure }` (the first three
//                     absent when the error had none; `code` as the JS set it; `failure` what
//                     utils/moderation.js#reportFailure reads the error as, online)
//     supportInfo     fetchSupportInfo({ sessionToken: token }): `backend` (absent: none), `token`
//                     absent for undefined; `requests` `[{ method, url, headers }]`; `result`
//                     `{ ok, supporter, stripeConfigured }` with `supporter` as the JS handed it on
//     supporterSet    readSupporterSet(dids): `dark`; `result` the Set's members in its order, or null
//   Every row has `answers`, what fetch answered, one per request, in order:
//   `{ status, body }` (the body as text; absent: none) or `{ throws: true }`
//   (a TypeError "fetch failed", Node's own). An AppView row's `requests`
//   is each request's address (all are GETs: the exporter checks). A
//   thrown AppView read is `{ code, message }` (the PostgREST error; `code`
//   "" where it had none).
//
// Left out on purpose, and the exporter stops if one slips in: a
// supporter set's member that is not text (a row whose `did` is no text,
// which no caller asks about), and a report whose note is cut inside a
// surrogate pair (the port sends the note without the half; the Swift
// suite holds that case by hand).
//
// Every row is on a list or drawn from a seeded generator (mulberry32), and
// `setTimeout` runs at once while a read runs (supabase-js waits between
// its retries), so a second run writes the same bytes and waits for
// nothing. SocialServicesTests reads this.

import path from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')
const SUPABASE_URL = 'https://appview.supabase.test'
const ANON_KEY = 'anon-key.for-tests'
const PENDING_REF_KEY = 'tracker-pending-ref'

// The backends a report row may be built with, and the one the support rows
// are (a support row with none is built with none).
const REPORT_BACKENDS = ['https://bff.example', 'https://bff.example///', 'https://bff.example/base/']
const SUPPORT_BACKEND = 'https://bff.example/'
const ORIGINS = ['https://app.example', 'https://app.example//', 'https://web.example/app']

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

/* ---- loading the services ---------------------------------------------------- */

// services/supabase.js reads import.meta.env, which Node does not have, so a
// service that imports it is bundled with that one module replaced: by
// `null` (the dark AppView), or by the client made below. `env` is the
// build's import.meta.env.
const DARK = 'export const supabase = null'
const LIVE = 'export const supabase = globalThis.__servicesSocial2Supabase'

async function bundle(rel, appView, env, fail) {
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
      define: { 'import.meta.env': JSON.stringify(env) },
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
  globalThis.__servicesSocial2Supabase = client
  const DISCOVERY = 'src/services/discoveryService.js'
  const REFERRAL = 'src/services/referralService.js'
  const REPORT = 'src/services/reportService.js'
  const SUPPORTER = 'src/services/supporterService.js'
  try {
    const links = { '': await bundle(REFERRAL, DARK, {}, fail) }
    for (const o of ORIGINS) links[o] = await bundle(REFERRAL, DARK, { VITE_APP_URL: o }, fail)
    const reports = { '': await bundle(REPORT, DARK, {}, fail) }
    for (const b of REPORT_BACKENDS) reports[b] = await bundle(REPORT, DARK, { VITE_BACKEND_URL: b }, fail)
    const { reportFailure } = await import(pathToFileURL(path.join(ROOT, 'src/utils/moderation.js')).href)
    return {
      reportFailure,
      discovery: { live: await bundle(DISCOVERY, LIVE, {}, fail), dark: await bundle(DISCOVERY, DARK, {}, fail) },
      referral: { live: await bundle(REFERRAL, LIVE, {}, fail), dark: links[''], links },
      reports,
      supporter: {
        live: await bundle(SUPPORTER, LIVE, { VITE_BACKEND_URL: SUPPORT_BACKEND }, fail),
        dark: await bundle(SUPPORTER, DARK, {}, fail),
      },
    }
  } finally {
    delete globalThis.__servicesSocial2Supabase
  }
}

/* ---- running one call ------------------------------------------------------------ */

const NULL_BODY = new Set([204, 205, 304])

// Runs `fn` with fetch answering from `answers` in turn. An AppView request
// is kept as its address (and must be a GET); a backend request, with
// `backend: true`, as `{ method, url, headers, body }`. Answers no request
// took are cut from the row, so a row holds only what its requests took.
// Answers `{ requests, result, thrown }`.
async function run(fail, what, answers, fn, { backend = false } = {}) {
  const requests = []
  const realFetch = globalThis.fetch
  const realTimeout = globalThis.setTimeout
  globalThis.fetch = async (url, init = {}) => {
    const method = init.method || 'GET'
    if (backend) {
      const req = { method, url: String(url), headers: { ...init.headers } }
      if (init.body !== undefined) req.body = init.body
      requests.push(req)
    } else {
      if (method !== 'GET') fail(`${what}: a ${method} request`)
      requests.push(String(url))
    }
    const answer = answers[requests.length - 1]
    if (!answer) fail(`${what}: request ${requests.length} has no answer (${answers.length} given): ${url}`)
    if (answer.throws) throw new TypeError('fetch failed')
    if (NULL_BODY.has(answer.status) && answer.body !== undefined) fail(`${what}: status ${answer.status} cannot have a body`)
    return new Response(answer.body ?? null, { status: answer.status })
  }
  globalThis.setTimeout = (cb, _ms, ...args) => realTimeout(cb, 0, ...args)
  let result
  let thrown
  try {
    result = await fn()
  } catch (e) {
    thrown = e
  } finally {
    globalThis.fetch = realFetch
    globalThis.setTimeout = realTimeout
  }
  answers.length = requests.length
  return { requests, result, thrown }
}

// A thrown AppView read: the PostgREST error the service rethrew.
function postgrestError(e, what, fail) {
  if (!e || typeof e !== 'object' || typeof e.message !== 'string' || e instanceof Error) fail(`${what}: threw ${e?.stack || JSON.stringify(e)}`)
  return { code: e.code ?? '', message: e.message }
}

/* ---- answers ------------------------------------------------------------------------ */

const J = (status, json) => ({ status, body: JSON.stringify(json) })
const T = (status, body) => (body === undefined ? { status } : { status, body })
const THROWS = { throws: true }
const PG_ERROR = { code: '42703', message: 'column trackerapp_tracker_discovery.kindd does not exist', details: null, hint: null }

// A thrown fetch or a 503 is retried three times: four answers, the last
// either the same or a list.
const withRetries = (first, r, then = []) => [first, ...(first.throws || first.status === 503 ? [first, first, r.chance(0.5) ? first : J(200, then)] : [])]

// The AppView's ways of failing, and of answering something odd.
const APPVIEW_ODD = [
  () => J(400, PG_ERROR),
  () => J(500, { message: 'boom' }),
  () => T(502, 'Bad gateway'),
  () => T(200, 'not json'),
  () => T(404, '[]'),
  () => T(404),
  () => J(503, { code: 'PGRST002', message: 'Retrying.' }),
  () => THROWS,
  () => J(200, null),
]

/* ---- discovery ---------------------------------------------------------------------- */

const KINDS = [undefined, 'all', '', 'number', 'list', 'dataset', 'project', 'time', 'game', 'All', 'a b', 'café', 'x&y=1']
const SEARCHES = [undefined, '', '   ', 'run', '  Run  ', 'a%b', '50%', 'café', 'café', ' x ', '​x', '﻿y﻿', '\u0085z', 'q&limit=1', '*', 'a,b(c)']
const SORTS = [undefined, 'popular', 'recent', 'top']

function discoveryRow(r, n) {
  const kind = r.pick(['number', 'list', 'dataset', 'time'])
  const row = {
    uri: `at://did:plc:d${n}/to.atpota.tracker.${kind}/3k${n}`,
    did: `did:plc:d${n}`,
    handle: r.pick([`d${n}.test`, null]),
    kind,
    name: r.pick(['Run', 'Sleep', 'Zoë 🌱', null]),
    description: r.pick([null, 'Every morning.', '']),
    icon: r.pick([null, '🏃']),
    unit: r.pick([null, 'km']),
    save_count: r.pick([0, 1, 31, '4', null]),
    created_at: r.pick(['2026-09-01T07:00:00+00:00', '2026-10-18T19:20:00.123456+00:00', null]),
    record: r.pick([null, { $type: `to.atpota.tracker.${kind}`, name: 'Run', visibility: 'public' }]),
  }
  if (r.chance(0.1)) delete row.uri
  return row
}

function discoverAnswer(r) {
  const rows = Array.from({ length: r.int(0, 4) }, (_, i) => discoveryRow(r, r.int(0, 99) + i))
  if (r.chance(0.12)) rows.splice(r.int(0, rows.length), 0, r.pick([null, 5, 'x', {}, []]))
  return r.pick([() => J(200, rows), () => J(200, rows), () => J(200, rows), () => J(200, r.pick([{}, 'abc', 5, true, false, 0, ''])), ...APPVIEW_ODD])()
}

async function discoverRows(svc, fail, r, times) {
  const rows = [
    // 03 §2.8.9: the defaults, then each filter and the other order.
    { args: {}, answers: [J(200, [])] },
    { args: { kind: 'number', search: ' run ', sort: 'recent', limit: 10 }, answers: [J(200, [discoveryRow(r, 1)])] },
    { args: { kind: 'all', search: '' }, answers: [J(200, [discoveryRow(r, 2), null, discoveryRow(r, 3)])] },
    { args: {}, answers: [J(400, PG_ERROR)] },
    { args: {}, answers: [THROWS, THROWS, THROWS, THROWS] },
    { args: {}, answers: [J(200, { uri: 'at://x/y/z' })] },
    { args: {}, answers: [J(200, null)] },
    { args: { kind: 'list' }, dark: true, answers: [] },
  ]
  for (let n = 0; n < 40 * times; n++) {
    const args = {}
    for (const [key, list] of [['kind', KINDS], ['search', SEARCHES], ['sort', SORTS], ['limit', [undefined, 60, 1, 0, 25]]]) {
      const v = r.pick(list)
      if (v !== undefined) args[key] = v
    }
    rows.push({ args, ...(r.chance(0.05) ? { dark: true } : {}), answers: withRetries(discoverAnswer(r), r) })
  }
  const out = []
  for (const row of rows) {
    const what = `discover ${JSON.stringify(row.args)}`
    const fn = row.dark ? svc.dark : svc.live
    const answers = row.dark ? [] : row.answers
    const { requests, result, thrown } = await run(fail, what, answers, () => fn.loadDiscoverTrackers(row.args))
    out.push({ ...row, answers, requests, ...(thrown ? { thrown: postgrestError(thrown, what, fail) } : { result }) })
  }
  return out
}

function saverRow(r) {
  return { did: `did:plc:s${r.int(0, 99)}`, handle: r.pick([null, 'saver.test', '']), created_at: r.pick(['2026-10-01T08:00:00+00:00', null]) }
}

async function saverRows(svc, fail, r, times) {
  const U = 'at://did:plc:a/to.atpota.tracker.number/3krun'
  const rows = [
    { uri: U, answers: [J(200, [saverRow(r), saverRow(r)])] },
    { uri: U, limit: 3, answers: [J(200, [saverRow(r), null, 5, saverRow(r)])] },
    { uri: U, answers: [J(400, PG_ERROR)] },
    { uri: U, answers: [J(200, { did: 'did:plc:x' })] },
    { answers: [] },
    { uri: '', answers: [] },
    { uri: U, dark: true, answers: [] },
  ]
  for (let n = 0; n < 16 * times; n++) {
    const list = Array.from({ length: r.int(0, 4) }, () => saverRow(r))
    if (r.chance(0.15)) list.push(r.pick([null, 'x', 7]))
    const first = r.pick([() => J(200, list), () => J(200, list), () => J(200, r.pick([{}, 'abc', 5])), ...APPVIEW_ODD])()
    rows.push({ uri: r.pick([U, 'at://did:plc:café/to.atpota.tracker.list/3k', 'at://did:plc:b/to.atpota.tracker.number/a b']), ...(r.chance(0.3) ? { limit: r.pick([12, 1, 50]) } : {}), answers: withRetries(first, r) })
  }
  const out = []
  for (const row of rows) {
    const what = `savers ${JSON.stringify(row.uri)}`
    const fn = row.dark ? svc.dark : svc.live
    const { requests, result, thrown } = await run(fail, what, row.answers, () => (row.limit === undefined ? fn.loadTrackerSavers(row.uri) : fn.loadTrackerSavers(row.uri, row.limit)))
    out.push({ ...row, requests, ...(thrown ? { thrown: postgrestError(thrown, what, fail) } : { result }) })
  }
  return out
}

/* ---- referrals ---------------------------------------------------------------------------- */

const COUNTS = [4, 0, '7', ' 12 ', -3, 2.5, null, 'abc', true, [3], 1e20, '0x10', '']

function countAnswer(r) {
  const row = {}
  const c = r.pick(COUNTS)
  if (r.chance(0.9)) row.referrals = c
  if (r.chance(0.5)) row.referrer_did = 'did:plc:a'
  return r.pick([
    () => J(200, [row]),
    () => J(200, [row]),
    () => J(200, []),
    () => J(200, [row, row]),
    () => J(200, row),
    () => J(200, [null]),
    () => J(200, [r.pick([5, 'x'])]),
    ...APPVIEW_ODD,
  ])()
}

async function referralCountRows(svc, fail, r, times) {
  const A = 'did:plc:a'
  const rows = [
    // 03 §5.12's own.
    { did: A, answers: [J(400, { code: 'XX000', message: 'boom' })] },
    { did: A, answers: [THROWS, THROWS, THROWS, THROWS] },
    { did: A, answers: [J(200, [])] },
    { did: A, answers: [J(200, [{ referrals: 4 }])] },
    { did: A, dark: true, answers: [] },
    { answers: [] },
    { did: '', answers: [] },
    { did: null, answers: [] },
    { did: A, answers: [J(200, [{ referrals: -3 }])] },
    { did: A, answers: [J(200, [{ referrals: 2.5 }])] },
  ]
  for (let n = 0; n < 40 * times; n++) rows.push({ did: r.pick([A, 'did:plc:café', 'did:web:sam.example']), answers: withRetries(countAnswer(r), r) })
  const out = []
  for (const row of rows) {
    const what = `referralCount ${JSON.stringify(row.did)}`
    const fn = row.dark ? svc.dark : svc.live
    const load = await run(fail, `${what} load`, [...row.answers], () => fn.loadReferralCount(row.did))
    const read = await run(fail, `${what} read`, [...row.answers], () => fn.readReferralCount(row.did))
    if (load.thrown || read.thrown) fail(`${what}: threw ${load.thrown || read.thrown}`)
    if (JSON.stringify(load.requests) !== JSON.stringify(read.requests)) fail(`${what}: the two reads asked differently`)
    row.answers.length = load.requests.length
    const kept = { ...row }
    if (kept.did === undefined) delete kept.did
    out.push({ ...kept, requests: load.requests, load: load.result, read: read.result })
  }
  return out
}

function leaderRow(r, n) {
  const row = {}
  if (r.chance(0.9)) row.referrer_did = r.chance(0.9) ? `did:plc:r${n}` : r.pick([7, null, ''])
  if (r.chance(0.8)) row.handle = r.pick([`r${n}.test`, null, '', 5])
  if (r.chance(0.95)) row.referrals = r.chance(0.6) ? r.int(0, 40) : r.pick(COUNTS)
  return row
}

async function leaderboardRows(svc, fail, r, times) {
  const rows = [
    { answers: [J(200, [{ referrer_did: 'did:plc:a', handle: 'a.test', referrals: 12 }, { referrer_did: 'did:plc:b', handle: null, referrals: '3' }, { referrer_did: 'did:plc:c', referrals: 0 }, { referrer_did: 'did:plc:d', handle: '', referrals: 0.5 }])] },
    { answers: [J(200, [{ referrer_did: 'did:plc:a', referrals: 2 }, null])] },
    { answers: [J(200, [{ referrer_did: 'did:plc:a', referrals: 2 }, 5, 'x', {}])] },
    { answers: [J(200, { referrer_did: 'did:plc:a', referrals: 2 })] },
    { answers: [J(400, PG_ERROR)] },
    { limit: 3, answers: [J(200, [])] },
    { dark: true, answers: [] },
  ]
  for (let n = 0; n < 30 * times; n++) {
    const list = Array.from({ length: r.int(0, 6) }, (_, i) => leaderRow(r, i))
    if (r.chance(0.08)) list.splice(r.int(0, list.length), 0, r.pick([null, 5, 'x']))
    const first = r.pick([() => J(200, list), () => J(200, list), () => J(200, list), () => J(200, r.pick([{}, 'abc', 5])), ...APPVIEW_ODD])()
    rows.push({ ...(r.chance(0.3) ? { limit: r.pick([25, 10, 100]) } : {}), answers: withRetries(first, r) })
  }
  const out = []
  for (const row of rows) {
    const what = `leaderboard ${row.limit}`
    const fn = row.dark ? svc.dark : svc.live
    const { requests, result, thrown } = await run(fail, what, row.answers, () => fn.loadReferralLeaderboard(row.limit === undefined ? {} : { limit: row.limit }))
    if (thrown) fail(`${what}: threw ${thrown}`)
    out.push({ ...row, requests, result })
  }
  return out
}

/* ---- the invite link -------------------------------------------------------------------------- */

const HANDLES = [undefined, '', 'alex.bsky.social', '@alex.bsky.social', '@', '@@x', 'zoë.test', 'a b']
const DIDS = [undefined, '', 'did:plc:alex']
const PATHS = [undefined, '', '/', 'challenge/x', '/profile/did:plc:a', '/a b', '/x?y=1']
const PARAMS = [
  [],
  [['c', 'at://did:plc:a/to.atpota.tracker.challenge/1'], ['e', '']],
  [['ref', 'other']],
  [['a', null], ['b', '2']],
  [['x y', 'é&=+'], ['tab', 'trackers']],
  [['c', 'at://did:plc:café/x/1 2']],
]

function inviteLinkRows(svc, fail, r, times) {
  const rows = [
    // 03 §5.12's own.
    { origin: 'https://app.example', handle: '@alex.bsky.social', params: [] },
    { origin: 'https://app.example', handle: '@alex.bsky.social', path: 'challenge/x', params: [['c', 'at://did:plc:a/to.atpota.tracker.challenge/1'], ['e', '']] },
    { origin: 'https://app.example', did: 'did:plc:alex', params: [] },
    { origin: 'https://app.example', handle: '', did: 'did:plc:alex', params: [] },
    { params: [] },
  ]
  for (let n = 0; n < 50 * times; n++) {
    const row = { params: r.pick(PARAMS) }
    const origin = r.pick([...ORIGINS, undefined])
    if (origin !== undefined) row.origin = origin
    for (const [key, list] of [['handle', HANDLES], ['did', DIDS], ['path', PATHS]]) {
      const v = r.pick(list)
      if (v !== undefined) row[key] = v
    }
    rows.push(row)
  }
  return rows.map((row) => {
    const names = row.params.map(([k]) => k)
    if (new Set(names).size !== names.length || names.some((k) => /^\d+$/.test(k))) fail(`inviteLinks: params ${JSON.stringify(row.params)} would not keep their order in an object`)
    const fn = svc.links[row.origin ?? '']
    const result = fn.buildInviteLink({ handle: row.handle, did: row.did, path: row.path, params: Object.fromEntries(row.params) })
    return { ...row, result }
  })
}

/* ---- the pending ?ref= ------------------------------------------------------------------------- */

const HREFS = [
  'https://app.example/?ref=mira.bsky.social',
  'https://app.example/',
  'https://app.example/?ref=',
  'https://app.example/?ref=a&ref=b',
  'https://app.example/?ref=%40mira',
  'https://app.example/?ref=a+b',
  'https://app.example/?ref=caf%C3%A9',
  'https://app.example/?ref=%E9',
  'https://app.example/?REF=x',
  'https://app.example/challenge/x?c=at%3A%2F%2Fdid%3Aplc%3Aa&ref=jonas#notes',
  'https://app.example/#?ref=z',
  'https://app.example/?a=1?ref=b',
  'https://app.example/??ref=x',
  'https://app.example/?ref',
  'https://app.example/?ref=%zz',
  'https://app.example/?x=1&ref=y&ref=z',
  'https://app.example/profile/did:plc:mira?tab=1&ref=jonas',
  'https://app.example/?%72ef=encoded-name',
]

function captureRefRows(svc) {
  const rows = []
  for (const href of HREFS) for (const stored of [undefined, 'kept.test', '']) rows.push({ href, ...(stored === undefined ? {} : { stored }) })
  const realWindow = globalThis.window
  const realStorage = globalThis.localStorage
  const out = []
  try {
    for (const row of rows) {
      const store = new Map(row.stored === undefined ? [] : [[PENDING_REF_KEY, row.stored]])
      globalThis.localStorage = { getItem: (k) => (store.has(k) ? store.get(k) : null), setItem: (k, v) => store.set(k, String(v)), removeItem: (k) => store.delete(k) }
      globalThis.window = { location: { href: row.href }, history: { replaceState() {} } }
      const result = svc.dark.captureRefFromUrl()
      out.push({ ...row, result, ...(store.has(PENDING_REF_KEY) ? { storedAfter: store.get(PENDING_REF_KEY) } : {}) })
    }
  } finally {
    if (realWindow === undefined) delete globalThis.window
    else globalThis.window = realWindow
    if (realStorage === undefined) delete globalThis.localStorage
    else globalThis.localStorage = realStorage
  }
  return out
}

/* ---- reports ------------------------------------------------------------------------------------- */

const E = 'at://did:plc:mira/to.atpota.tracker.entry/3kentry'
const SUBJECTS = [
  { type: 'account', did: 'did:plc:mira' },
  { type: 'entry', uri: E, did: 'did:plc:mira', collection: 'to.atpota.tracker.entry' },
  { type: 'tracker', uri: 'at://did:plc:mira/to.atpota.tracker.number/3krun', did: 'did:plc:mira', collection: 'to.atpota.tracker.number' },
  { type: 'tracker', uri: '', did: '', collection: '' },
  { type: 'comment', uri: 'at://did:plc:mira/to.atpota.tracker.comment/3kc', did: 'did:plc:mira' },
  { type: 'challenge', uri: 'at://did:plc:café/to.atpota.tracker.challenge/3k "q"', did: 'did:plc:café', collection: 'to.atpota.tracker.challenge' },
]
const REASONS = ['spam', 'harassment', 'inappropriate', 'misleading', 'other', '', 'nope']
const DETAILS = [undefined, '', 'Some note.', 'x'.repeat(1200), 'line one\nline "two"\t\\ end', '   ', 'é'.repeat(1001), '🏃'.repeat(500) + 'x', 'a\u0001b\u001fc\u007f']

const REPORT_ANSWERS = [
  J(200, { success: true, report: { id: 7 } }),
  J(200, { success: true, duplicate: true, report: { id: null } }),
  J(201, { success: true, report: { id: 1 } }),
  J(429, { success: false, code: 'rate_limited', error: 'Too many reports. Try again later.' }),
  J(503, { success: false, code: 'not_configured', error: 'Reporting is not set up here' }),
  J(401, { success: false, authenticated: false }),
  J(401, { success: false, authenticated: false, error: 'Missing authorization' }),
  J(400, { success: false, error: 'Invalid reason' }),
  J(500, { success: false, error: 'Could not save report' }),
  J(405, { success: false, error: 'Method not allowed' }),
  T(502, '<html>Bad gateway</html>'),
  T(500),
  T(301),
  J(200, { success: false }),
  J(200, { success: false, error: 5, code: 7 }),
  J(200, { success: false, error: { a: 1 }, code: '' }),
  J(200, { success: false, error: [1, 2], code: true }),
  J(400, { error: '', code: 0 }),
  J(200, null),
  J(200, 5),
  J(200, []),
  J(200, 'x'),
  T(200, 'not json'),
  T(204),
  J(200, { success: true }),
  J(200, { report: 5 }),
  J(200, { success: 'false', report: { id: 'a' } }),
  THROWS,
]

const ODD_CODES = [['not_configured'], ['rate_limited'], ['not_configured', 'x'], 'not-configured', 'NOT_CONFIGURED', 'rate_limited', 5, true, { a: 1 }, '']

async function reportRows(svc, fail, r, times) {
  const B = REPORT_BACKENDS[0]
  const x1200 = 'x'.repeat(1200)
  const rows = [
    // 03 §5.12's own.
    { backend: B, token: 'tok', subject: SUBJECTS[1], reason: 'spam', details: x1200, answers: [REPORT_ANSWERS[0]] },
    { backend: B, token: 'tok', subject: SUBJECTS[0], reason: 'spam', answers: [J(503, { code: 'not_configured' })] },
    { backend: B, token: 'tok', subject: SUBJECTS[0], reason: 'spam', answers: [J(429, { code: 'rate_limited', error: 'Too many reports. Try again later.' })] },
    { backend: B, token: 'tok', subject: SUBJECTS[0], reason: 'spam', answers: [J(401, { authenticated: false })] },
    { backend: B, token: 'tok', subject: SUBJECTS[1], reason: 'spam', details: '', answers: [REPORT_ANSWERS[0]] },
    { backend: B, token: 'tok', reason: 'spam', answers: [REPORT_ANSWERS[0]] },
    { token: 'tok', subject: SUBJECTS[0], reason: 'spam', answers: [] },
    { backend: B, subject: SUBJECTS[0], reason: 'spam', answers: [] },
    { backend: B, token: '', subject: SUBJECTS[0], reason: 'spam', answers: [] },
    { backend: B, token: 'tok', subject: SUBJECTS[0], reason: 'spam', answers: [REPORT_ANSWERS[3]] },
    { backend: B, token: 'tok', subject: SUBJECTS[0], reason: 'spam', answers: [REPORT_ANSWERS[4]] },
    { backend: B, token: 'tok', subject: SUBJECTS[0], reason: 'spam', answers: [REPORT_ANSWERS[5]] },
    { backend: B, token: 'tok', subject: SUBJECTS[0], reason: 'spam', answers: [REPORT_ANSWERS[1]] },
    { backend: B, token: 'tok', subject: SUBJECTS[0], reason: 'spam', answers: [THROWS] },
  ]
  // A `code` of every shape at the statuses reportFailure reads: a list
  // whose String() spells a known code is no match for its `===`.
  for (const code of ODD_CODES) {
    for (const status of [400, 401, 429, 503]) rows.push({ backend: B, token: 'tok', subject: SUBJECTS[0], reason: 'spam', answers: [J(status, { success: false, code, error: 'e' })] })
  }
  for (const answer of REPORT_ANSWERS) rows.push({ backend: r.pick(REPORT_BACKENDS), token: 'tok', subject: r.pick(SUBJECTS), reason: r.pick(REASONS), details: r.pick(DETAILS), answers: [answer] })
  for (let n = 0; n < 30 * times; n++) {
    const row = { reason: r.pick(REASONS), answers: [r.pick(REPORT_ANSWERS)] }
    const backend = r.chance(0.9) ? r.pick(REPORT_BACKENDS) : undefined
    if (backend !== undefined) row.backend = backend
    const token = r.chance(0.9) ? r.pick(['tok', 'eyJ.a-b_c', 'x y']) : r.pick([undefined, ''])
    if (token !== undefined) row.token = token
    if (r.chance(0.95)) row.subject = r.pick(SUBJECTS)
    const details = r.pick(DETAILS)
    if (details !== undefined) row.details = details
    rows.push(row)
  }
  const out = []
  for (const row of rows) {
    const what = `report ${JSON.stringify(row.subject?.type)} ${row.backend}`
    if (row.details !== undefined) {
      const cut = String(row.details).slice(0, 1000)
      if (/[\ud800-\udbff]$/.test(cut)) fail(`${what}: the note is cut inside a surrogate pair (the suite holds that case by hand)`)
    }
    const fn = svc.reports[row.backend ?? '']
    const args = [{ sessionToken: row.token }, row.subject, row.reason, ...(row.details === undefined ? [] : [row.details])]
    const { requests, result, thrown } = await run(fail, what, row.answers, () => fn.submitReport(...args), { backend: true })
    const kept = { ...row }
    for (const k of ['backend', 'token', 'subject', 'details']) if (kept[k] === undefined) delete kept[k]
    let error
    if (thrown) {
      if (!(thrown instanceof Error)) fail(`${what}: threw ${JSON.stringify(thrown)}`)
      error = { message: thrown.message }
      if (thrown.status !== undefined) error.status = thrown.status
      if (thrown.code !== undefined) error.code = thrown.code
      error.failure = svc.reportFailure(thrown)
    }
    out.push({ ...kept, requests, ...(thrown ? { thrown: error } : result === undefined ? {} : { result }) })
  }
  return out
}

/* ---- support ---------------------------------------------------------------------------------------- */

const SUPPORTERS = [
  { active: true, tier: 'monthly', source: 'stripe' },
  { active: true, tier: 'yearly', source: 'apple', sources: ['apple', 'stripe'] },
  { active: false },
  { active: true, source: 'patreon', sources: ['patreon'] },
  { active: true },
  { active: 'yes', tier: 5, source: null, sources: 'apple' },
  { active: 0, sources: [5, 'apple', null] },
  { active: true, sources: [] },
  { active: true, sources: null, source: 'apple' },
  true,
  'x',
  [],
  0,
  '',
  false,
  null,
]

async function supportRows(svc, fail, r, times) {
  const ok = (supporter, extra = {}) => J(200, { success: true, authenticated: true, stripeConfigured: true, supporter, ...extra })
  const rows = [
    // 03 §5.12's own.
    { backend: true, token: 'tok', answers: [J(200, { success: true, authenticated: true, stripeConfigured: true, supporter: { active: true, tier: 'monthly', source: 'stripe' } })] },
    { backend: true, token: 'tok', answers: [J(200, { success: true, supporter: null, stripeConfigured: true })] },
    { backend: true, token: 'tok', answers: [J(503, { success: false, authenticated: true, error: 'Supporter status unavailable' })] },
    { backend: true, token: 'tok', answers: [T(200, 'not json')] },
    { backend: true, token: 'tok', answers: [J(200, { success: false })] },
    { backend: true, answers: [] },
    { backend: true, token: '', answers: [] },
    { token: 'tok', answers: [] },
    { backend: true, token: 'tok', answers: [J(200, { success: true, supporter: null, stripeConfigured: 'yes' })] },
    // 24 §10.1: with and without `sources`.
    { backend: true, token: 'tok', answers: [ok({ active: true, tier: 'yearly', source: 'apple', sources: ['apple', 'stripe'] }, { appStoreConfigured: true })] },
    { backend: true, token: 'tok', answers: [THROWS] },
  ]
  const bodies = [
    () => ok(r.pick(SUPPORTERS)),
    () => ok(r.pick(SUPPORTERS), { stripeConfigured: r.pick([true, false, null, 'yes', 1, undefined]) }),
    () => J(200, r.pick([null, false, 0, '', 'x', 5, true, [], [1], {}, { success: 'false' }, { success: false, supporter: { active: true } }])),
    () => J(401, { success: false, authenticated: false, error: 'Missing authorization' }),
    () => J(500, { success: false, error: 'boom' }),
    () => T(200, r.pick(['not json', ''])),
    () => T(204),
    () => T(301),
    () => THROWS,
  ]
  for (let n = 0; n < 40 * times; n++) {
    const row = { answers: [r.pick(bodies)()] }
    if (r.chance(0.9)) row.backend = true
    const token = r.chance(0.9) ? r.pick(['tok', 'eyJ.a-b_c']) : r.pick([undefined, ''])
    if (token !== undefined) row.token = token
    rows.push(row)
  }
  const out = []
  for (const row of rows) {
    const what = `support ${row.backend} ${JSON.stringify(row.token)}`
    const fn = row.backend ? svc.live : svc.dark
    const { requests, result, thrown } = await run(fail, what, row.answers, () => fn.fetchSupportInfo({ sessionToken: row.token }), { backend: true })
    if (thrown) fail(`${what}: threw ${thrown}`)
    const kept = { ...row }
    if (kept.token === undefined) delete kept.token
    if (!kept.backend) delete kept.backend
    else kept.backend = SUPPORT_BACKEND
    out.push({ ...kept, requests, result })
  }
  return out
}

async function supporterSetRows(svc, fail, r, times) {
  const did = (n) => `did:plc:s${n}`
  const rows = [
    // 03 §5.12's own.
    { dids: ['did:plc:a', 'did:plc:b'], answers: [J(200, [{ did: 'did:plc:a' }])] },
    { dids: ['did:plc:a'], answers: [J(400, { code: 'XX000', message: 'boom' })] },
    { dids: ['did:plc:a'], answers: [THROWS, THROWS, THROWS, THROWS] },
    { dids: ['did:plc:a'], dark: true, answers: [] },
    { dids: [], dark: true, answers: [] },
    { dids: [], answers: [] },
    { dids: [null, ''], answers: [] },
    { dids: [did(1), null, '', did(1), did(2)], answers: [J(200, [{ did: did(2) }, { did: did(1) }, { did: did(2) }])] },
    { dids: [did(1)], answers: [J(200, [{ did: did(1) }, null])] },
    { dids: [did(1)], answers: [J(200, [{ did: did(1) }, 5, 'x', {}, { did: '' }])] },
    { dids: [did(1)], answers: [J(200, { did: did(1) })] },
    { dids: [did(1)], answers: [J(200, null)] },
  ]
  for (let n = 0; n < 30 * times; n++) {
    const dids = Array.from({ length: r.int(1, 8) }, () => (r.chance(0.9) ? did(r.int(0, 12)) : r.pick([null, ''])))
    const live = dids.filter(Boolean)
    const list = live.filter(() => r.chance(0.5)).map((d) => ({ did: d, ...(r.chance(0.3) ? { status: 'active' } : {}) }))
    if (r.chance(0.08)) list.splice(r.int(0, list.length), 0, r.pick([null, 5, 'x', {}]))
    const first = r.pick([() => J(200, list), () => J(200, list), () => J(200, list), () => J(200, r.pick([{}, 'abc', 5])), ...APPVIEW_ODD])()
    rows.push({ dids, ...(r.chance(0.05) ? { dark: true } : {}), answers: live.length ? withRetries(first, r) : [] })
  }
  const out = []
  for (const row of rows) {
    const what = `supporterSet ${row.dids.length}`
    const fn = row.dark ? svc.dark : svc.live
    const answers = row.dark ? [] : row.answers
    const { requests, result, thrown } = await run(fail, what, answers, () => fn.readSupporterSet(row.dids))
    if (thrown) fail(`${what}: threw ${thrown}`)
    if (result !== null && [...result].some((d) => typeof d !== 'string')) {
      // A row whose `did` is no text: kept by the JS, which no caller asks for.
      out.push({ ...row, answers, requests, result: [...result].filter((d) => typeof d === 'string') })
      continue
    }
    out.push({ ...row, answers, requests, result: result === null ? null : [...result] })
  }
  return out
}

/* ---- the fixture --------------------------------------------------------------------------------------- */

async function build2(fail, { times = 1, seed = 0 } = {}) {
  const svc = await services(fail)
  return {
    supabaseURL: SUPABASE_URL,
    anonKey: ANON_KEY,
    discover: await discoverRows(svc.discovery, fail, random(3201 + seed), times),
    savers: await saverRows(svc.discovery, fail, random(3202 + seed), times),
    referralCount: await referralCountRows(svc.referral, fail, random(3203 + seed), times),
    leaderboard: await leaderboardRows(svc.referral, fail, random(3204 + seed), times),
    inviteLinks: inviteLinkRows(svc.referral, fail, random(3205 + seed), times),
    captureRef: captureRefRows(svc.referral),
    reports: await reportRows(svc, fail, random(3206 + seed), times),
    supportInfo: await supportRows(svc.supporter, fail, random(3207 + seed), times),
    supporterSet: await supporterSetRows(svc.supporter, fail, random(3208 + seed), times),
  }
}

export default function register({ fixture, fail }) {
  fixture('js-services-social-2', () => build2(fail, { times: 1, seed: 0 }), { depth: 2 })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many drawn rows, from seeds moved on by `seed`. Nothing here writes a
 * file. A script outside the repo imports this and writes the answer into a
 * scratch folder as `js-services-social-2.json`, for the suite to read from
 * the folder `TRACKERKIT_SERVICES_SOCIAL_FIXTURES` names.
 */
export async function build({ fail, times = 1, seed = 0 }) {
  return build2(fail, { times, seed })
}
