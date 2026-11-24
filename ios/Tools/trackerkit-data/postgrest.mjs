// F-postgrest (03 §2.6, §5.4; unit 3c of K3.1): what supabase-js sends for
// an AppView read and what it makes of the answer, so the Swift port
// (Net/AppView/PostgRESTQuery.swift, AppViewClient.swift) is checked
// against it: the installed @supabase/supabase-js and
// @supabase/postgrest-js (the versions are written into the file, so a
// dependency bump shows as a stale fixture), with the client made the way
// src/services/supabase.js makes it (`createClient(url, anonKey, { db: {
// schema: 'trackerapp' } })`) and handed a fake fetch. Zone-free.
//
//   js-postgrest.json
//     versions   postgrestJs, supabaseJs: the package.json versions that answered
//     supabaseURL, anonKey, schema: what every query and response row's client was made with
//     bases      `url`: a VITE_SUPABASE_URL, and `request`, the address `from('trackerapp_levels').select()`
//                requests with it, or `threw`, createClient's message where it refuses the address
//     queries    `table` and `steps` (below): the first request's `method`, `url` and `headers`
//                (names lowercased; supabase-js's X-Client-Info left out, the port sends none)
//     responses  `table`, `steps`, then `answers`: what fetch answered, one per request, in order:
//                `{ status, headers, body }` (the body as text; absent: none) or `{ throws }`
//                ('fetch': Node's TypeError "fetch failed"; 'abort': an AbortError).
//                `requests`: one per request, `{ method, retry }` (the X-Retry-Count header, absent
//                on the first); every request's address and other headers are the first's (the
//                exporter checks). `delays`: each wait before a retry, in ms, as handed to
//                setTimeout. `result`: `{ data, error, count, status }` as the read answered, with
//                `count` "NaN" where parseInt found no number, and no `details` in the error of a
//                request with no answer (it is a stack trace)
//
// A step is one builder call: ["select", columns] or ["select", columns, { count, head }],
// ["eq" | "gt" | "gte" | "lt" | "lte" | "ilike", column, value], ["in", column, [values]],
// ["not", column, op, value], ["or", filters], ["order", column, ascending], ["limit", n],
// ["maybeSingle"]. `select` is always first and only once (a second one is the transform
// builder's, which adds `Prefer: return=representation`, something the port never sends), and
// `maybeSingle` last.
//
// fetch is handed no body for a HEAD, as a real one never reads one; the answer row keeps
// the body, and the port, handed it, must not read it. A status that cannot have a body
// (204, 205, 304) has none. Every row is on a list or drawn from a seeded generator
// (mulberry32), and setTimeout is stood in for while a read runs (it records the wait and runs
// at once), so a second run writes the same bytes and waits for nothing. The Swift suites that
// read this are PostgRESTQueryTests and AppViewClientTests.

import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')
const PACKAGES = path.join(ROOT, 'node_modules/@supabase')

const SUPABASE_URL = 'https://appview.supabase.test'
const ANON_KEY = 'anon-key.for-tests'
const SCHEMA = 'trackerapp'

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

/* ---- pools ----------------------------------------------------------------- */

const TABLES = [
  'trackerapp_entry_records', 'trackerapp_tracker_records', 'trackerapp_like_records', 'trackerapp_comment_records',
  'trackerapp_follow_records', 'trackerapp_block_records', 'trackerapp_supporters', 'trackerapp_tracker_discovery',
  'trackerapp_levels', 'trackerapp_notifications', 'trackerapp_referrals', 'trackerapp_challenge_leaderboard',
  'trackerapp_challenge_records', 'trackerapp_challenge_participant_records',
]

// Names that are also the builder's own keys (order, limit, select, or) are here on purpose:
// set() replaces the first pair of a name and drops the rest, append() adds one.
const COLUMNS = ['did', 'subject_did', 'indexed_at', 'visibility', 'name', 'kind', 'uri', 'created_at',
  'order', 'limit', 'select', 'or', 'a b', 'c+d', 'é', 'é', 'x.y', 'not', 'in', '']

const VALUES = ['public', 'did:plc:viewer', 'did:web:ex.com', '2026-10-18T19:20:00.123456+00:00', 'c++ a&b', 'x y',
  '%read%', '*read*', '100%', 'a=b&c', '#hash?q', '/path/', '"quoted"', "it's", 'a,b', '(paren)', 'a)b', 'é', 'é',
  '日本語', '🏃‍♀️', 'tab\there', 'line\nbreak', 'nbsp x', '', 'null', 'true', '0', '-1', "~!*()'", ' ', 'K', 'K']

const SELECTS = ['*', 'did,handle', 'did, handle', ' did ,\thandle\n', 'uri,did,handle,kind,name,description,icon,unit,save_count,created_at,record',
  '"my col", other', 'a,"b c",d e', 'x y', 'x　y', 'x​y', 'x﻿y', 'x\u0085y', '"unclosed  a b', '', 'alias:col::text',
  'items(id, name)', '"a""b" c', 'é, é']

const ORS = ['backfill.is.null,backfill.eq.false', 'did.eq.did:plc:viewer,subject_did.eq.did:plc:viewer',
  'and(a.eq.1,b.eq.2),c.is.null', 'name.ilike.*x y*', '', 'did.eq."a,b"']

const NOT_OPS = [['in', '(did:plc:a,did:plc:b)'], ['is', 'null'], ['eq', 'x y'], ['ilike', '%a+b%'], ['cs', '{a,b}']]

const LIMITS = [0, 1, 24, 25, 40, 50, 60, 200, 1000, -1]

/* ---- the client --------------------------------------------------------------- */

const version = (name) => JSON.parse(fs.readFileSync(path.join(PACKAGES, name, 'package.json'), 'utf8')).version

async function loadSupabase() {
  const entry = path.join(PACKAGES, 'supabase-js/dist/index.mjs')
  return import(pathToFileURL(entry).href)
}

// The request a fake fetch is handed: its address, method and headers (names lowercased, the
// client's own X-Client-Info left out).
function seen(url, init = {}) {
  const headers = {}
  new Headers(init.headers || {}).forEach((v, k) => {
    if (k !== 'x-client-info') headers[k] = v
  })
  return { url: String(url), method: init.method || 'GET', headers, body: init.body }
}

const NULL_BODY = new Set([204, 205, 304])

function responseFor(answer, method, fail) {
  if (answer.throws === 'fetch') throw new TypeError('fetch failed')
  if (answer.throws === 'abort') throw new DOMException('This operation was aborted', 'AbortError')
  if (answer.throws) fail(`unknown throw ${answer.throws}`)
  if (NULL_BODY.has(answer.status) && answer.body !== undefined) fail(`status ${answer.status} cannot have a body`)
  const body = method === 'HEAD' ? null : (answer.body ?? null)
  return new Response(body, { status: answer.status, headers: answer.headers || {} })
}

function applyStep(b, step, fail) {
  const [op, ...a] = step
  switch (op) {
    case 'select': return a.length > 1 ? b.select(a[0], a[1]) : b.select(a[0])
    case 'eq': case 'gt': case 'gte': case 'lt': case 'lte': case 'ilike': return b[op](a[0], a[1])
    case 'in': return b.in(a[0], a[1])
    case 'not': return b.not(a[0], a[1], a[2])
    case 'or': return b.or(a[0])
    case 'order': return b.order(a[0], { ascending: a[1] })
    case 'limit': return b.limit(a[0])
    case 'maybeSingle': return b.maybeSingle()
    default: return fail(`unknown step ${op}`)
  }
}

function checkSteps(steps, fail) {
  if (!steps.length || steps[0][0] !== 'select') fail(`steps must start with select: ${JSON.stringify(steps)}`)
  if (steps.slice(1).some((s) => s[0] === 'select')) fail('select is called once')
  const single = steps.findIndex((s) => s[0] === 'maybeSingle')
  if (single !== -1 && single !== steps.length - 1) fail('maybeSingle is last')
}

// One read, start to end: the requests fetch was handed, the waits and the answer.
async function runRead(env, table, steps, answers, fail) {
  checkSteps(steps, fail)
  const requests = []
  const delays = []
  env.answer = (url, init) => {
    const req = seen(url, init)
    requests.push(req)
    const answer = answers[requests.length - 1]
    if (!answer) fail(`${table}: request ${requests.length} has no answer (${answers.length} given)`)
    return responseFor(answer, req.method, fail)
  }
  env.delays = delays
  let res
  try {
    let b = env.client.from(table)
    for (const step of steps) b = applyStep(b, step, fail)
    res = await b
  } finally {
    env.answer = null
    env.delays = null
  }
  if (delays.length !== Math.max(0, requests.length - 1)) fail(`${table}: ${delays.length} waits for ${requests.length} requests`)
  return { requests, delays, res }
}

// What the answer was, spelled for JSON: a count of NaN as "NaN", -0 as 0 (a Swift Int has
// one zero), and a transport failure's stack left out.
function resultOf(res) {
  let count = res.count
  if (Number.isNaN(count)) count = 'NaN'
  else if (Object.is(count, -0)) count = 0
  let error = res.error
  if (res.status === 0 && error && typeof error === 'object') {
    const { details, ...rest } = error
    error = rest
  }
  return { data: res.data, error, count, status: res.status }
}

/* ---- the listed rows ----------------------------------------------------------------- */

const ENTRY = 'trackerapp_entry_records'
const FEED_OR = 'backfill.is.null,backfill.eq.false'
const CHALLENGE_COLUMNS = 'uri,did,handle,name,start_date,end_date,visibility,record'
const DISCOVERY_COLUMNS = 'uri,did,handle,kind,name,description,icon,unit,save_count,created_at,record'
const LEVEL_COLUMNS = 'did,handle,xp,equipped_badge'

// Every query src/services/ makes (03 §2.6's table), 03 §5.4's seven first, then the rules
// one at a time.
const QUERIES = [
  { name: '5.4 global feed', table: ENTRY, steps: [['select', '*'], ['eq', 'visibility', 'public'], ['or', FEED_OR], ['order', 'indexed_at', false], ['limit', 40], ['not', 'did', 'in', '(did:plc:a,did:plc:b)'], ['lt', 'indexed_at', '2026-10-18T19:20:00.123456+00:00']] },
  { name: '5.4 following feed', table: ENTRY, steps: [['select', '*'], ['eq', 'visibility', 'public'], ['or', FEED_OR], ['in', 'did', ['did:plc:a', 'did:plc:b', 'did:plc:a', 'x,y']], ['order', 'indexed_at', false], ['limit', 40]] },
  { name: '5.4 block exclusion', table: 'trackerapp_block_records', steps: [['select', 'did,subject_did'], ['or', 'did.eq.did:plc:viewer,subject_did.eq.did:plc:viewer']] },
  { name: '5.4 relationship count', table: 'trackerapp_follow_records', steps: [['select', '*', { count: 'exact', head: true }], ['eq', 'did', 'did:plc:viewer'], ['eq', 'subject_did', 'did:plc:o']] },
  { name: '5.4 discovery', table: 'trackerapp_tracker_discovery', steps: [['select', DISCOVERY_COLUMNS], ['eq', 'kind', 'time'], ['ilike', 'name', '%read%'], ['order', 'save_count', false], ['order', 'created_at', false], ['limit', 60]] },
  { name: '5.4 level', table: 'trackerapp_levels', steps: [['select', LEVEL_COLUMNS], ['eq', 'did', 'did:plc:viewer'], ['maybeSingle']] },
  { name: '5.4 upcoming challenges', table: 'trackerapp_challenge_records', steps: [['select', CHALLENGE_COLUMNS], ['eq', 'visibility', 'public'], ['gt', 'start_date', '2026-10-18T19:20:00.000Z'], ['order', 'start_date', true], ['limit', 24]] },
  { name: 'user feed', table: ENTRY, steps: [['select', '*'], ['eq', 'did', 'did:plc:mira'], ['eq', 'visibility', 'public'], ['or', FEED_OR], ['order', 'indexed_at', false], ['limit', 30], ['lt', 'indexed_at', '2026-10-18T19:20:00+00:00']] },
  { name: 'enrich trackers', table: 'trackerapp_tracker_records', steps: [['select', 'uri,name,icon,kind,input_method,unit,scale,color,fields,engagement,record'], ['in', 'uri', ['at://did:plc:a/to.atpota.tracker.number/3k', 'at://did:plc:b/to.atpota.tracker.time/3l']]] },
  { name: 'enrich likes', table: 'trackerapp_like_records', steps: [['select', 'subject,did'], ['in', 'subject', ['at://did:plc:a/to.atpota.tracker.entry/1', 'at://did:plc:a/to.atpota.tracker.entry/2']]] },
  { name: 'enrich comments', table: 'trackerapp_comment_records', steps: [['select', 'subject,did'], ['eq', 'visibility', 'public'], ['in', 'subject', ['at://did:plc:a/to.atpota.tracker.entry/1']]] },
  { name: 'thread likes', table: 'trackerapp_like_records', steps: [['select', 'did'], ['eq', 'subject', 'at://did:plc:a/to.atpota.tracker.entry/1']] },
  { name: 'thread comments', table: 'trackerapp_comment_records', steps: [['select', 'uri,did,handle,text,created_at,indexed_at'], ['eq', 'subject', 'at://did:plc:a/to.atpota.tracker.entry/1'], ['eq', 'visibility', 'public'], ['order', 'indexed_at', true]] },
  { name: 'following dids', table: 'trackerapp_follow_records', steps: [['select', 'subject_did'], ['eq', 'did', 'did:plc:viewer']] },
  { name: 'follower list', table: 'trackerapp_follow_records', steps: [['select', 'did'], ['eq', 'subject_did', 'did:plc:viewer'], ['order', 'indexed_at', false], ['limit', 200]] },
  { name: 'follower count', table: 'trackerapp_follow_records', steps: [['select', '*', { count: 'exact', head: true }], ['eq', 'subject_did', 'did:plc:viewer']] },
  { name: 'supporters', table: 'trackerapp_supporters', steps: [['select', 'did'], ['eq', 'status', 'active'], ['in', 'did', ['did:plc:a', 'did:plc:b']]] },
  { name: 'discovery recent', table: 'trackerapp_tracker_discovery', steps: [['select', DISCOVERY_COLUMNS], ['order', 'created_at', false], ['limit', 60]] },
  { name: 'savers', table: 'trackerapp_tracker_records', steps: [['select', 'did,handle,created_at'], ['eq', 'source_uri', 'at://did:plc:a/to.atpota.tracker.number/3k'], ['order', 'created_at', false], ['limit', 12]] },
  { name: 'public trackers', table: 'trackerapp_tracker_discovery', steps: [['select', 'did,name,created_at'], ['in', 'did', ['did:plc:a']]] },
  { name: 'levels list', table: 'trackerapp_levels', steps: [['select', LEVEL_COLUMNS], ['in', 'did', ['did:plc:a', 'did:plc:b']]] },
  { name: 'leaderboard', table: 'trackerapp_levels', steps: [['select', LEVEL_COLUMNS], ['order', 'xp', false], ['limit', 50]] },
  { name: 'notifications', table: 'trackerapp_notifications', steps: [['select', '*'], ['eq', 'recipient_did', 'did:plc:viewer'], ['order', 'indexed_at', false], ['limit', 50]] },
  { name: 'referral count', table: 'trackerapp_referrals', steps: [['select', 'referrals'], ['eq', 'referrer_did', 'did:plc:viewer'], ['maybeSingle']] },
  { name: 'referral board', table: 'trackerapp_referrals', steps: [['select', 'referrer_did,handle,referrals'], ['order', 'referrals', false], ['limit', 25]] },
  { name: 'challenge board', table: 'trackerapp_challenge_leaderboard', steps: [['select', 'participant_did,participant_handle,total,days_logged,rank_by'], ['eq', 'challenge_uri', 'at://did:plc:a/to.atpota.tracker.challenge/3k'], ['limit', 200]] },
  { name: 'running challenges', table: 'trackerapp_challenge_records', steps: [['select', CHALLENGE_COLUMNS], ['eq', 'visibility', 'public'], ['lte', 'start_date', '2026-10-18T19:20:00.000Z'], ['gte', 'end_date', '2026-10-18T19:20:00.000Z'], ['order', 'start_date', false], ['limit', 24]] },
  { name: 'challenge people', table: 'trackerapp_challenge_participant_records', steps: [['select', 'challenge_uri', { count: 'exact', head: true }], ['eq', 'challenge_uri', 'at://did:plc:a/to.atpota.tracker.challenge/3k']] },
  { name: 'first joined', table: 'trackerapp_challenge_participant_records', steps: [['select', 'did,created_at'], ['eq', 'challenge_uri', 'at://did:plc:a/to.atpota.tracker.challenge/3k'], ['in', 'did', ['did:plc:a', 'did:plc:b']], ['order', 'created_at', true], ['limit', 1]] },
  // The rules, one at a time.
  { name: 'select drops whitespace outside quotes', table: 'trackerapp_levels', steps: [['select', ' did ,\thandle\n, "my col" , x　y﻿']] },
  { name: 'select keeps U+0085 and U+200B', table: 'trackerapp_levels', steps: [['select', 'a\u0085b,c​d']] },
  { name: 'select quote left open', table: 'trackerapp_levels', steps: [['select', 'a, "b c, d e']] },
  { name: 'select empty', table: 'trackerapp_levels', steps: [['select', '']] },
  { name: 'select with no columns', table: 'trackerapp_levels', steps: [['select']] },
  { name: 'head without a count', table: 'trackerapp_follow_records', steps: [['select', '*', { head: true }], ['eq', 'did', 'did:plc:a']] },
  { name: 'a count on a GET', table: 'trackerapp_follow_records', steps: [['select', 'did', { count: 'exact' }], ['limit', 5]] },
  { name: 'order and limit set in place', table: ENTRY, steps: [['select', '*'], ['limit', 5], ['order', 'a', true], ['eq', 'did', 'x'], ['limit', 10], ['order', 'b', false]] },
  { name: 'an eq on a column named order', table: ENTRY, steps: [['select', '*'], ['eq', 'order', 'x'], ['eq', 'did', 'y'], ['eq', 'order', 'z'], ['order', 'c', true]] },
  { name: 'an eq on a column named limit', table: ENTRY, steps: [['select', '*'], ['eq', 'limit', '3'], ['eq', 'limit', '4'], ['limit', 7]] },
  { name: 'an eq on a column named select', table: ENTRY, steps: [['select', 'did'], ['eq', 'select', 'x']] },
  { name: 'or adds a pair each time', table: ENTRY, steps: [['select', '*'], ['or', 'a.eq.1'], ['or', 'b.eq.2'], ['eq', 'or', 'c']] },
  { name: 'in de-duplicates by code unit', table: ENTRY, steps: [['select', '*'], ['in', 'did', ['é', 'é', 'é', 'K', 'K', 'K']]] },
  { name: 'in quotes , ( ) but not "', table: ENTRY, steps: [['select', '*'], ['in', 'did', ['a,b', '(x)', 'p)q', '"q"', 'plain', 'a b', '']]] },
  { name: 'in with nothing', table: ENTRY, steps: [['select', '*'], ['in', 'did', []]] },
  { name: 'not is null', table: ENTRY, steps: [['select', '*'], ['not', 'backfill', 'is', 'null']] },
  { name: 'ilike keeps % and *', table: 'trackerapp_tracker_discovery', steps: [['select', '*'], ['ilike', 'name', '%run *fast* 100%%']] },
  { name: 'awkward values', table: ENTRY, steps: [['select', '*'], ['eq', 'a b', 'c++ a&b=d#e?f/g'], ['eq', 'é', '日本語 🏃‍♀️'], ['gte', 'x', '~!*()\''], ['lte', 'y', 'tab\tline\nend ']] },
  { name: 'empty names and values', table: ENTRY, steps: [['select', '*'], ['eq', '', ''], ['gt', 'a', ''], ['or', '']] },
  { name: 'limit zero and negative', table: ENTRY, steps: [['select', '*'], ['limit', 0], ['limit', -1]] },
]

const J = (status, json, headers) => ({ status, ...(headers ? { headers } : {}), body: JSON.stringify(json) })
const T = (status, body, headers) => ({ status, ...(headers ? { headers } : {}), ...(body === undefined ? {} : { body }) })
const NO_ANSWER = { throws: 'fetch' }
const ABORT = { throws: 'abort' }
const ROW = { did: 'did:plc:a', handle: 'a.test', xp: 120, equipped_badge: null }
const ROW_B = { did: 'did:plc:b', handle: 'b.test', xp: 80, equipped_badge: 'sprout' }
const BAD_COLUMN = { code: '42703', message: 'column trackerapp_levels.xpp does not exist' }
const PG_503 = { code: 'PGRST002', details: null, hint: null, message: 'Could not query the database for the schema cache. Retrying.' }

const LEVEL = [['select', LEVEL_COLUMNS], ['eq', 'did', 'did:plc:viewer']]
const LEVEL_ONE = [...LEVEL, ['maybeSingle']]
const COUNT = [['select', '*', { count: 'exact', head: true }], ['eq', 'did', 'did:plc:viewer'], ['eq', 'subject_did', 'did:plc:o']]
const COUNT_GET = [['select', 'did', { count: 'exact' }], ['eq', 'did', 'did:plc:viewer']]
const FOLLOWS = 'trackerapp_follow_records'
const LEVELS = 'trackerapp_levels'

// 03 §5.4's responses first, then each rule of processResponse and of the retries.
const RESPONSES = [
  { name: '5.4 head count */214', table: FOLLOWS, steps: COUNT, answers: [T(200, undefined, { 'Content-Range': '*/214' })] },
  { name: '5.4 head count 0-24/3573', table: FOLLOWS, steps: COUNT, answers: [T(200, undefined, { 'Content-Range': '0-24/3573' })] },
  { name: '5.4 maybeSingle none', table: LEVELS, steps: LEVEL_ONE, answers: [J(200, [])] },
  { name: '5.4 maybeSingle one', table: LEVELS, steps: LEVEL_ONE, answers: [J(200, [ROW])] },
  { name: '5.4 maybeSingle two', table: LEVELS, steps: LEVEL_ONE, answers: [J(200, [ROW, ROW_B], { 'Content-Range': '0-1/2' })] },
  { name: '5.4 400 error', table: LEVELS, steps: LEVEL, answers: [J(400, BAD_COLUMN)] },
  { name: '5.4 no answer, four times', table: LEVELS, steps: LEVEL, answers: [NO_ANSWER, NO_ANSWER, NO_ANSWER, NO_ANSWER] },
  { name: '5.4 503 four times', table: LEVELS, steps: LEVEL, answers: [J(503, PG_503), J(503, PG_503), J(503, PG_503), J(503, PG_503)] },
  { name: '5.4 Retry-After 2', table: LEVELS, steps: LEVEL, answers: [J(503, PG_503, { 'Retry-After': '2' }), J(200, [ROW])] },
  { name: 'rows', table: LEVELS, steps: LEVEL, answers: [J(200, [ROW, ROW_B])] },
  { name: 'a HEAD answer has no body', table: FOLLOWS, steps: COUNT, answers: [T(200, '[{"x":1}]', { 'Content-Range': '0-0/1' })] },
  { name: 'a HEAD 404 is a 204', table: FOLLOWS, steps: COUNT, answers: [T(404, '{"message":"no"}')] },
  { name: 'a HEAD 500', table: FOLLOWS, steps: COUNT, answers: [T(500, '{"message":"no"}')] },
  { name: 'a count on a GET', table: FOLLOWS, steps: COUNT_GET, answers: [J(200, [{ did: 'did:plc:viewer' }], { 'Content-Range': '0-0/9' })] },
  { name: 'a count with no Content-Range', table: FOLLOWS, steps: COUNT, answers: [T(200)] },
  { name: 'a count with no total', table: FOLLOWS, steps: COUNT, answers: [T(200, undefined, { 'Content-Range': '0-24/*' })] },
  { name: 'a count in hex', table: FOLLOWS, steps: COUNT, answers: [T(200, undefined, { 'Content-Range': '0-1/0x1F' })] },
  { name: 'a count with words after it', table: FOLLOWS, steps: COUNT, answers: [T(200, undefined, { 'Content-Range': '0-1/ 12abc' })] },
  { name: 'a count with two slashes', table: FOLLOWS, steps: COUNT, answers: [T(200, undefined, { 'Content-Range': '1/2/3' })] },
  { name: 'a count with no slash', table: FOLLOWS, steps: COUNT, answers: [T(200, undefined, { 'Content-Range': '214' })] },
  { name: 'a negative count', table: FOLLOWS, steps: COUNT, answers: [T(200, undefined, { 'Content-Range': '*/-5' })] },
  { name: 'a count of minus zero', table: FOLLOWS, steps: COUNT, answers: [T(200, undefined, { 'Content-Range': '*/-0' })] },
  { name: 'a count past Int', table: FOLLOWS, steps: COUNT, answers: [T(200, undefined, { 'Content-Range': '*/99999999999999999999' })] },
  { name: 'a Content-Range not asked for', table: LEVELS, steps: LEVEL, answers: [J(200, [ROW], { 'Content-Range': '0-0/1' })] },
  { name: 'an empty 200', table: LEVELS, steps: LEVEL, answers: [T(200, '')] },
  { name: 'a 204', table: LEVELS, steps: LEVEL, answers: [T(204)] },
  { name: 'a 200 of null', table: LEVELS, steps: LEVEL, answers: [T(200, 'null')] },
  { name: 'a 200 of an object', table: LEVELS, steps: LEVEL, answers: [J(200, ROW)] },
  { name: 'a 200 that is not JSON', table: LEVELS, steps: LEVEL, answers: [T(200, '<html>ok</html>')] },
  { name: 'a 200 that is not JSON, with a count', table: FOLLOWS, steps: COUNT_GET, answers: [T(200, 'oops', { 'Content-Range': '0-0/3' })] },
  { name: 'a byte order mark', table: LEVELS, steps: LEVEL, answers: [T(200, '﻿[{"a":1}]')] },
  { name: 'only a byte order mark', table: LEVELS, steps: LEVEL, answers: [T(200, '﻿')] },
  { name: 'whitespace around JSON', table: LEVELS, steps: LEVEL, answers: [T(200, '  [ ]  ')] },
  { name: 'only whitespace', table: LEVELS, steps: LEVEL, answers: [T(200, '  ')] },
  { name: 'maybeSingle of [null]', table: LEVELS, steps: LEVEL_ONE, answers: [J(200, [null])] },
  { name: 'maybeSingle of an object', table: LEVELS, steps: LEVEL_ONE, answers: [J(200, ROW)] },
  { name: 'maybeSingle, three rows', table: LEVELS, steps: LEVEL_ONE, answers: [J(200, [ROW, ROW_B, ROW])] },
  { name: 'maybeSingle, two rows, counted', table: FOLLOWS, steps: [...COUNT_GET, ['maybeSingle']], answers: [J(200, [ROW, ROW_B], { 'Content-Range': '0-1/2' })] },
  { name: 'maybeSingle, one row, counted', table: FOLLOWS, steps: [...COUNT_GET, ['maybeSingle']], answers: [J(200, [ROW], { 'Content-Range': '0-0/1' })] },
  { name: 'maybeSingle of a 404 []', table: LEVELS, steps: LEVEL_ONE, answers: [J(404, [])] },
  { name: 'a 404 of a list', table: LEVELS, steps: LEVEL, answers: [J(404, [ROW])] },
  { name: 'a 404 with no body', table: LEVELS, steps: LEVEL, answers: [T(404, '')] },
  { name: 'a 404 of an error', table: LEVELS, steps: LEVEL, answers: [J(404, { code: 'PGRST205', details: null, hint: 'Perhaps you meant the table x', message: 'Could not find the table' })] },
  { name: 'a 404 of whitespace', table: LEVELS, steps: LEVEL, answers: [T(404, ' ')] },
  { name: 'a 400 of a list', table: LEVELS, steps: LEVEL, answers: [J(400, [1])] },
  { name: 'a 500 of null', table: LEVELS, steps: LEVEL, answers: [T(500, 'null')] },
  { name: 'a 500 of false', table: LEVELS, steps: LEVEL, answers: [T(500, 'false')] },
  { name: 'a 500 of 0', table: LEVELS, steps: LEVEL, answers: [T(500, '0')] },
  { name: 'a 500 of ""', table: LEVELS, steps: LEVEL, answers: [T(500, '""')] },
  { name: 'a 500 of 7', table: LEVELS, steps: LEVEL, answers: [T(500, '7')] },
  { name: 'a 500 of true', table: LEVELS, steps: LEVEL, answers: [T(500, 'true')] },
  { name: 'a 500 of text', table: LEVELS, steps: LEVEL, answers: [T(500, '"boom"')] },
  { name: 'a 500 of {}', table: LEVELS, steps: LEVEL, answers: [T(500, '{}')] },
  { name: 'an error whose members are not text', table: LEVELS, steps: LEVEL, answers: [J(500, { code: 42, message: ['no'], details: 1, hint: true })] },
  { name: 'a 502 page', table: LEVELS, steps: LEVEL, answers: [T(502, '<html><body>502 Bad Gateway</body></html>')] },
  { name: 'a 401 with no body', table: LEVELS, steps: LEVEL, answers: [T(401, '')] },
  { name: 'a 500 is not retried', table: LEVELS, steps: LEVEL, answers: [J(500, PG_503)] },
  { name: 'a 520 is retried', table: LEVELS, steps: LEVEL, answers: [T(520, ''), J(200, [ROW])] },
  { name: 'no answer, then rows', table: LEVELS, steps: LEVEL, answers: [NO_ANSWER, J(200, [ROW])] },
  { name: 'no answer, then 503s', table: LEVELS, steps: LEVEL, answers: [NO_ANSWER, J(503, PG_503), NO_ANSWER, J(503, PG_503)] },
  { name: 'a HEAD is retried', table: FOLLOWS, steps: COUNT, answers: [T(503, '', { 'Retry-After': '1' }), T(200, undefined, { 'Content-Range': '*/4' })] },
  { name: 'an abort is not retried', table: LEVELS, steps: LEVEL, answers: [ABORT] },
  { name: 'an abort after a 503', table: LEVELS, steps: LEVEL, answers: [J(503, PG_503), ABORT] },
  { name: 'Retry-After 0', table: LEVELS, steps: LEVEL, answers: [T(503, '', { 'Retry-After': '0' }), J(200, [])] },
  { name: 'Retry-After negative', table: LEVELS, steps: LEVEL, answers: [T(503, '', { 'Retry-After': '-3' }), J(200, [])] },
  { name: 'Retry-After a word', table: LEVELS, steps: LEVEL, answers: [T(503, '', { 'Retry-After': 'soon' }), J(200, [])] },
  { name: 'Retry-After empty', table: LEVELS, steps: LEVEL, answers: [T(503, '', { 'Retry-After': '' }), J(200, [])] },
  { name: 'Retry-After 2.9', table: LEVELS, steps: LEVEL, answers: [T(503, '', { 'Retry-After': '2.9' }), J(200, [])] },
  { name: 'Retry-After with a space and a sign', table: LEVELS, steps: LEVEL, answers: [T(503, '', { 'Retry-After': ' +3' }), J(200, [])] },
  { name: 'Retry-After 1e3', table: LEVELS, steps: LEVEL, answers: [T(503, '', { 'Retry-After': '1e3' }), J(200, [])] },
  { name: 'Retry-After in hex', table: LEVELS, steps: LEVEL, answers: [T(503, '', { 'Retry-After': '0x10' }), J(200, [])] },
  { name: 'Retry-After a date', table: LEVELS, steps: LEVEL, answers: [T(503, '', { 'Retry-After': 'Wed, 21 Oct 2015 07:28:00 GMT' }), J(200, [])] },
  { name: 'Retry-After past the timer', table: LEVELS, steps: LEVEL, answers: [T(503, '', { 'Retry-After': '99999999999' }), J(200, [])] },
  { name: 'Retry-After on the last 503', table: LEVELS, steps: LEVEL, answers: [J(503, PG_503), J(503, PG_503), J(503, PG_503), J(503, PG_503, { 'Retry-After': '9' })] },
  { name: 'Retry-After on a 500', table: LEVELS, steps: LEVEL, answers: [J(500, PG_503, { 'Retry-After': '2' })] },
]

/* ---- drawn rows ----------------------------------------------------------------- */

function drawQuery(r) {
  const table = r.pick(TABLES)
  const steps = []
  const opts = {}
  if (r.chance(0.25)) opts.count = 'exact'
  if (r.chance(opts.count ? 0.5 : 0.1)) opts.head = true
  steps.push(Object.keys(opts).length ? ['select', r.pick(SELECTS), opts] : ['select', r.pick(SELECTS)])
  const n = r.int(0, 6)
  for (let i = 0; i < n; i++) {
    const op = r.pick(['eq', 'eq', 'gt', 'gte', 'lt', 'lte', 'ilike', 'in', 'in', 'not', 'or', 'order', 'order', 'limit'])
    switch (op) {
      case 'in': {
        const values = Array.from({ length: r.int(0, 5) }, () => r.pick(VALUES))
        if (values.length && r.chance(0.4)) values.push(values[r.int(0, values.length - 1)])
        steps.push(['in', r.pick(COLUMNS), values])
        break
      }
      case 'not': {
        const [o, v] = r.pick(NOT_OPS)
        steps.push(['not', r.pick(COLUMNS), o, r.chance(0.7) ? v : r.pick(VALUES)])
        break
      }
      case 'or': steps.push(['or', r.pick(ORS)]); break
      case 'order': steps.push(['order', r.pick(COLUMNS), r.chance(0.5)]); break
      case 'limit': steps.push(['limit', r.pick(LIMITS)]); break
      default: steps.push([op, r.pick(COLUMNS), r.pick(VALUES)])
    }
  }
  if (!opts.head && r.chance(0.15)) steps.push(['maybeSingle'])
  return { table, steps }
}

const DRAWN_BODIES = ['[]', JSON.stringify([ROW]), JSON.stringify([ROW, ROW_B]), JSON.stringify([ROW, ROW_B, ROW]), '[null]', '[1,"two"]',
  JSON.stringify(ROW), JSON.stringify(BAD_COLUMN), JSON.stringify(PG_503), '{"message":"x"}', '{}', 'null', '0', '1', 'false', 'true', '""',
  '"oops"', '<html>502</html>', '', '﻿[{"a":1}]', '  [ ]  ', '[1,]', '{"a":"é","b":"é"}', '[{"n":1.5,"big":12345678901234567890}]']
const DRAWN_FINAL = [200, 200, 200, 201, 204, 205, 206, 300, 304, 400, 401, 403, 404, 404, 406, 409, 416, 500, 502, 504, 599]
const DRAWN_RANGES = [undefined, undefined, '0-24/214', '*/214', '0-0/1', '0-24/*', '*/0', '0-1/0x10', '0-1/ 12abc', '1/2/3', 'abc', '*/-5', '/', '0-1/', ' */7', '*/ 7']
const DRAWN_RETRY_AFTER = [undefined, undefined, undefined, '2', '0', '-1', 'abc', '', '2.9', ' 3', '1e3', 'Wed, 21 Oct 2015 07:28:00 GMT', '99999999999', '+4', '5, 6']

function drawHeaders(r, retryable) {
  const headers = {}
  const range = r.pick(DRAWN_RANGES)
  if (range !== undefined) headers['Content-Range'] = range
  const after = r.chance(retryable ? 1 : 0.2) ? r.pick(DRAWN_RETRY_AFTER) : undefined
  if (after !== undefined) headers['Retry-After'] = after
  return Object.keys(headers).length ? headers : undefined
}

function drawAnswer(r, status) {
  const headers = drawHeaders(r, status === 503 || status === 520)
  const body = NULL_BODY.has(status) ? undefined : r.chance(0.1) ? undefined : r.pick(DRAWN_BODIES)
  return { status, ...(headers ? { headers } : {}), ...(body === undefined ? {} : { body }) }
}

function drawResponse(r) {
  const { table, steps } = drawQuery(r)
  const answers = []
  while (answers.length < 4) {
    const roll = r.next()
    if (roll < 0.15) answers.push(NO_ANSWER)
    else if (roll < 0.4) answers.push(drawAnswer(r, r.pick([503, 520])))
    else {
      answers.push(r.chance(0.04) ? ABORT : drawAnswer(r, r.pick(DRAWN_FINAL)))
      break
    }
  }
  return { table, steps, answers }
}

/* ---- the fixture ------------------------------------------------------------------- */

async function postgrestFixture(fail, { times = 1, seed = 0 } = {}) {
  const { createClient } = await loadSupabase()
  const env = { answer: null, delays: null, client: null }
  const fakeFetch = async (url, init) => {
    if (!env.answer) fail(`a request outside a read: ${url}`)
    return env.answer(url, init)
  }
  const realSetTimeout = globalThis.setTimeout
  globalThis.setTimeout = (fn, ms, ...args) => {
    if (env.delays) {
      env.delays.push(ms)
      return realSetTimeout(fn, 0, ...args)
    }
    return realSetTimeout(fn, ms, ...args)
  }
  try {
    // A client's auth half starts its own timers the first time it is asked for a session
    // (every read asks, for the bearer); it is asked once before any read is recorded, so
    // only postgrest-js's waits are.
    const makeClient = async (url) => {
      const client = createClient(url, ANON_KEY, { db: { schema: SCHEMA }, global: { fetch: fakeFetch } })
      await client.auth.getSession()
      return client
    }
    env.client = await makeClient(SUPABASE_URL)

    // The addresses VITE_SUPABASE_URL can be, as the request names them. Only those the
    // URL parser does not respell (it lowercases a scheme and a host, drops a default port).
    const bases = []
    for (const url of ['https://abc.supabase.co', 'https://abc.supabase.co/', 'https://abc.supabase.co//', 'http://localhost:54321',
      'https://h.example/prefix', 'https://h.example/prefix/', 'https://h.example/a/b', 'https://h.example/a?x=1', 'https://h.example/a#frag',
      'https://h.example:8443', 'ftp://h.example', 'h.example', 'mailto:x@h.example']) {
      let client
      try {
        client = await makeClient(url)
      } catch (e) {
        bases.push({ url, threw: e.message })
        continue
      }
      const saved = env.client
      env.client = client
      try {
        const { requests } = await runRead(env, 'trackerapp_levels', [['select']], [J(200, [])], fail)
        bases.push({ url, request: requests[0].url })
      } finally {
        env.client = saved
      }
    }

    const queries = []
    const queryRow = async ({ name, table, steps }) => {
      const { requests } = await runRead(env, table, steps, [J(200, [])], fail)
      const [req] = requests
      if (req.body !== undefined) fail(`${name || table}: a read with a body`)
      queries.push({ ...(name ? { name } : {}), table, steps, method: req.method, url: req.url, headers: req.headers })
    }
    for (const q of QUERIES) await queryRow(q)
    const rq = random(5050 + seed)
    for (let i = 0; i < 160 * times; i++) await queryRow(drawQuery(rq))

    const responses = []
    const responseRow = async ({ name, table, steps, answers }) => {
      const { requests, delays, res } = await runRead(env, table, steps, answers, fail)
      const [first] = requests
      for (const req of requests) {
        const { 'x-retry-count': retry, ...rest } = req.headers
        const { 'x-retry-count': none, ...firstRest } = first.headers
        if (req.url !== first.url || req.method !== first.method || JSON.stringify(rest) !== JSON.stringify(firstRest)) {
          fail(`${name || table}: a retry asked for something else`)
        }
      }
      responses.push({
        ...(name ? { name } : {}),
        table,
        steps,
        answers: answers.slice(0, requests.length),
        requests: requests.map((req) => ({ method: req.method, ...(req.headers['x-retry-count'] !== undefined ? { retry: req.headers['x-retry-count'] } : {}) })),
        delays,
        result: resultOf(res),
      })
    }
    for (const s of RESPONSES) await responseRow(s)
    const rs = random(6060 + seed)
    for (let i = 0; i < 160 * times; i++) await responseRow(drawResponse(rs))

    return {
      about:
        'What @supabase/supabase-js sends for an AppView read and what it answers (ios/Tools/trackerkit-data/postgrest.mjs says what each key holds).',
      versions: { postgrestJs: version('postgrest-js'), supabaseJs: version('supabase-js') },
      supabaseURL: SUPABASE_URL,
      anonKey: ANON_KEY,
      schema: SCHEMA,
      bases,
      queries,
      responses,
    }
  } finally {
    globalThis.setTimeout = realSetTimeout
  }
}

/* ---- registration ------------------------------------------------------------------------ */

const FIXTURES = {
  'js-postgrest': (fail, more) => postgrestFixture(fail, more),
}

export default function register({ fixture, fail, LONDON }) {
  for (const [name, build] of Object.entries(FIXTURES)) fixture(name, () => build(fail), { zone: LONDON, depth: 3 })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many drawn rows from seeds moved on by `seed`. Nothing here writes a
 * file. A script outside the repo imports this, writes the answer as
 * `js-postgrest.json` into a scratch folder, and runs PostgRESTQueryTests
 * and AppViewClientTests with TRACKERKIT_POSTGREST_FIXTURES naming that
 * folder:
 *
 *   fs.writeFileSync(`${dir}/js-postgrest.json`, JSON.stringify(await build('js-postgrest', { fail, times: 40, seed: 1000 })))
 */
export const names = Object.keys(FIXTURES)
export function build(name, { fail, times = 1, seed = 0 }) {
  return FIXTURES[name](fail, { times, seed })
}
