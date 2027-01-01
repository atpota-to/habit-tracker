#!/usr/bin/env node
/**
 * check-services — what the services, their hooks and the backend make of a
 * host's answers, against stand-ins for the host (nothing here reaches a
 * network).
 *
 *   utils/recordNotFound.js, api/oauth/proxy.js   only a host that says there
 *     is no such record is believed: the words real hosts use for it, through
 *     the real proxy, and never a 404 from in front of the host, which would
 *     have the next save rebuild a singleton from nothing
 *   backend/lib/spaces.js   a host's 200 that isn't an answer fails the read
 *     (your own records in a space, a member's in a group: `partial`) and the
 *     write; it never reads as an empty space. A member whose host is no
 *     public https one (backend/lib/hosts.js) is never asked and couldn't be
 *     read either, and a group's read ends in time whoever hangs
 *   backend/lib/push.js   a reminder goes only when the host says its check-in
 *     isn't there
 *   api/oauth/proxy.js   an AppView of the account's own that doesn't answer
 *     falls back to Bluesky's, and the app gets a status that is one, from
 *     api/oauth/upload-blob.js too
 *   api/oauth/upload-blob.js, oauth-client-backend.js   a picture goes as
 *     itself, in base64 in JSON where the backend is from before, and the
 *     backend takes both
 *   utils/eachCursor.js   a listing whose cursors go in a circle fails, in
 *     every reader of one; Bluesky follows stop with what came; a member's
 *     host that never finishes is a member who couldn't be read
 *   state/challengeDevice.js   signing out, or taking an account off the
 *     device, takes its challenge notes and the challenges it read along, and
 *     nothing still on its way puts them back
 *   hooks/useChallengeRecord.js   a group's challenge has one copy, the
 *     group's own read: its page says what its lists say
 *   state/spaceStore.js, services/spaceService.js   what one account's host
 *     serves is not another's answer, and a group with no name, or one whose
 *     name couldn't be read, is asked again
 *   services/feedService.js   a follow that couldn't be looked up is not
 *     known, never no
 *   hooks/useHomeFriends.js, useChallengeBlocks.js   someone you blocked is
 *     left out and named as blocked, whoever said so, until you unblock them,
 *     and a list of people from the index (a board, the leaderboard, Discover)
 *     names nobody until it is known who blocked you
 *   hooks/useResolvedDid.js, services/identityService.js   a handle whose
 *     lookup got no answer is not an account that is gone
 *   oauth-client-backend.js   asking for access given elsewhere learns of it
 *   hooks/useAuth.js, screens/accounts/useSignOutOther.js   "Sign out again to
 *     discard it." is answered once it could be read (utils/readFirst.js), and
 *     the end of a double press signs nobody else out. A trip to another site,
 *     or closing the tab, asks first while a change is kept nowhere else
 *     (state/outbox.js#losesUntold)
 *   services/ownRepo.js, oauth-client-backend.js   your own public records come
 *     straight from the host this session's answer names, and only its page,
 *     its record or its "no such record" is believed: anything else is asked
 *     again through the backend. A long list is read in ranges, and walked
 *     where a host's cursors aren't its keys: every row once, whatever it
 *     says. A load asks beside that whether the session
 *     still stands; the same answer again draws nothing
 *   services/theirEntries.js, hooks/useRemoteEntries.js   someone else's
 *     entries are read in the same ranges, whole or not at all, and kept for
 *     their next tracker
 *   services/bskyService.js   finding people asks the index of every account,
 *     then Bluesky where that doesn't answer, answers late or finds nobody; one
 *     that failed is left alone for a minute; "couldn't search" is said only
 *     when nobody answered; an AppView chosen on this device is asked alone
 *   utils/images.js   no picked file goes up as it is: every one is drawn
 *     again, in the format that keeps it, under the cap; a face is made small
 *   screens/library/Cover.jsx, utils/bskyPictures.js   a cover in a list is the
 *     small copy Bluesky's picture host has of it, for a picture on one of
 *     Bluesky's own hosts alone, then the whole file, then the glyph; in a
 *     sheet, the whole file first
 *   screens/library/BookSheet.jsx, FilmSheet.jsx   a save names the version its
 *     form was made from, so what the other app changed since is refused, never
 *     written over
 *   ui/Avatar.jsx   a small face is the small copy Bluesky has of an avatar, and
 *     so is a larger one whose whole picture doesn't draw
 *   hooks/useAvatarUrl.js, utils/images.js   a picture imported from Bluesky is
 *     shown from Bluesky's address, or from your host where that doesn't draw,
 *     and a failed lookup of a host isn't kept
 *
 *   node scripts/check-services.mjs     → exits 0, prints a line per check
 */
import fs from 'node:fs'
import Module, { createRequire } from 'node:module'
import http from 'node:http'
import net from 'node:net'
import path from 'node:path'
import { PassThrough, Readable } from 'node:stream'
import { fileURLToPath } from 'node:url'
import { MINI_REACT } from './mini-react.mjs'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const esbuild = await import('esbuild').catch(() => null)

let failed = 0
let passed = 0
async function check(name, fn) {
  try {
    await fn()
    passed++
    console.log(`ok    ${name}`)
  } catch (e) {
    failed++
    console.log(`FAIL  ${name}\n      ${e.message}`)
  }
}
function eq(a, b, msg = '') {
  const A = JSON.stringify(a)
  const B = JSON.stringify(b)
  if (A !== B) throw new Error(`${msg ? `${msg}: ` : ''}expected ${B}, got ${A}`)
}
function ok(cond, msg) {
  if (!cond) throw new Error(msg)
}
/** What `fn` throws, or null. */
async function thrown(fn) {
  try {
    await fn()
    return null
  } catch (e) {
    return e
  }
}
/** `ms` for something that must end, so a loop that never does is a failure and not a hang. */
const ends = (p, what, ms = 2000) => Promise.race([p, new Promise((_, no) => setTimeout(() => no(new Error(`${what}: never ended`)), ms).unref())])

/**
 * Bundle `rel` with esbuild and import it, a fresh copy each time; `{ Name:
 * rel }` for several that share their modules, each under its name. `stubs`
 * maps a path suffix ("services/feedService.js", "react") to a module's source.
 */
async function load(rel, stubs = {}) {
  if (!esbuild) throw new Error('esbuild is not installed (npm install)')
  const entry =
    typeof rel === 'string'
      ? { entryPoints: [path.join(ROOT, rel)] }
      : { stdin: { contents: Object.entries(rel).map(([name, at]) => `export * as ${name} from ${JSON.stringify(`./${at}`)}`).join('\n'), resolveDir: ROOT } }
  const out = await esbuild.build({
    ...entry,
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    jsx: 'automatic',
    logLevel: 'silent',
    define: { 'import.meta.env': '{"VITE_OAUTH_BACKEND_URL":"https://backend.test"}', 'process.env.NODE_ENV': '"production"' },
    plugins: [
      {
        name: 'stubs',
        setup(build) {
          build.onResolve({ filter: /.*/ }, (args) => {
            const hit = Object.keys(stubs).find((k) => args.path === k || args.path.endsWith(`/${k}`))
            return hit ? { path: hit, namespace: 'stub' } : undefined
          })
          build.onLoad({ filter: /.*/, namespace: 'stub' }, (args) => ({ contents: stubs[args.path], loader: 'js' }))
        },
      },
    ],
  })
  return import(`data:text/javascript;base64,${Buffer.from(`${out.outputFiles[0].text}\n//${Math.random()}`).toString('base64')}`)
}

/** Require a backend (CommonJS) file fresh, `stubs` standing in for the modules named exactly. */
const requireCjs = createRequire(import.meta.url)
function loadBackend(rel, stubs = {}) {
  const backend = path.join(ROOT, 'backend') + path.sep
  for (const k of Object.keys(requireCjs.cache)) if (k.startsWith(backend)) delete requireCjs.cache[k]
  const original = Module._load
  Module._load = function (request, ...rest) {
    if (Object.prototype.hasOwnProperty.call(stubs, request)) return stubs[request]
    return original.call(this, request, ...rest)
  }
  // Its modules say on load what the environment lacks.
  const saved = { log: console.log, warn: console.warn }
  Object.assign(console, { log() {}, warn() {} })
  try {
    return requireCjs(path.join(ROOT, rel))
  } finally {
    Module._load = original
    Object.assign(console, saved)
  }
}

/** The backend's functions log each refusal; these are asked for, several at once. */
const spoken = { log: console.log, warn: console.warn, error: console.error }
let quiet = 0
async function quietly(fn) {
  if (!quiet++) Object.assign(console, { log() {}, warn() {}, error() {} })
  try {
    return await fn()
  } finally {
    if (!--quiet) Object.assign(console, spoken)
  }
}

const ME = 'did:plc:me'
const MIRA = 'did:plc:mira'
const SAM = 'did:plc:sam'
const tick = (ms = 5) => new Promise((r) => setTimeout(r, ms))
const HOST = 'https://pds.test'
const json = (body, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } })
const page = (body, status = 200, type = 'text/html') => new Response(body, { status, headers: { 'content-type': type } })

/**
 * A call through the real api/oauth/proxy.js to a stand-in host, and the
 * `{ status, body }` the app gets: `host(url, init)` answers with a Response.
 */
function proxyTo(host) {
  const session = { did: ME, fetchHandler: async (p, init) => host(new URL(p, HOST), init) }
  const proxy = loadBackend('backend/api/oauth/proxy.js', {
    '../../lib/oauth-client': { restoreSession: async () => session, grantedScope: async () => null, forgetGrant() {}, evictSession() {} },
    '../../lib/oauth-storage': { frontendSessionStore: { validateWithDetails: async () => ({ userDid: ME }) } },
  })
  return async (method, nsid, params, headers = {}) => {
    const answer = { status: 200, body: null }
    const res = {
      setHeader() {},
      status: (c) => ((answer.status = c), res),
      json: (b) => {
        // As a server writes one.
        if (answer.status < 100 || answer.status > 999) throw new RangeError(`Invalid status code: ${answer.status}`)
        answer.body = JSON.parse(JSON.stringify(b))
        return res
      },
      end: () => res,
    }
    const query = method === 'GET' ? Object.fromEntries(Object.entries(params).filter(([, v]) => v != null).map(([k, v]) => [k, String(v)])) : {}
    await quietly(() => proxy({ method, headers: { authorization: 'Bearer t', 'x-xrpc-method': nsid, ...headers }, query, body: method === 'POST' ? params : undefined }, res))
    return answer
  }
}

/** An agent whose calls go that way. A refusal is thrown as oauth-client-backend.js#_failure words it. */
function agentThrough(host) {
  const ask = proxyTo(host)
  const call = (method, nsid) => async (params) => {
    const answer = await ask(method, nsid, params)
    if (answer.status >= 400 || answer.body?.success === false) throw Object.assign(new Error(answer.body?.error || 'failed'), { status: answer.status, code: answer.body?.code })
    return { data: answer.body.data }
  }
  return {
    com: {
      atproto: {
        repo: { getRecord: call('GET', 'com.atproto.repo.getRecord'), listRecords: call('GET', 'com.atproto.repo.listRecords'), putRecord: call('POST', 'com.atproto.repo.putRecord') },
        space: { listSpaces: call('GET', 'com.atproto.space.listSpaces'), getRecord: call('GET', 'com.atproto.space.getRecord'), listRecords: call('GET', 'com.atproto.space.listRecords'), deleteRecord: call('POST', 'com.atproto.space.deleteRecord') },
      },
    },
  }
}

/* ------------------------------------------------------- no such record */

// What a host says of a record it doesn't have.
const NO_RECORD = {
  'the reference PDS': () => json({ error: 'RecordNotFound', message: 'Could not locate record: at://x' }, 400),
  'an older one': () => json({ error: 'InvalidRequest', message: 'Could not locate record: at://x' }, 400),
  'one that answers 404': () => json({ error: 'RecordNotFound', message: 'Record not found' }, 404),
  'one with its own name for it': () => json({ error: 'NotFound', message: 'record not found' }, 404),
  'one that answers in plain text': () => page('record not found', 404, 'text/plain; charset=utf-8'),
}
// What stands in front of a host says when the host is away, and a host's own refusals.
const NO_ANSWER = {
  'a front server’s page': () => page('<html><body><h1>404 Not Found</h1></body></html>', 404),
  'a router’s plain text': () => page('404 page not found\n', 404, 'text/plain; charset=utf-8'),
  'an empty 404': () => new Response(null, { status: 404 }),
  'a gateway’s JSON': () => json({ message: 'no Route matched with those values' }, 404),
  'a method it doesn’t have': () => json({ error: 'XRPCNotSupported', message: 'Not Found' }, 404),
  'a server error': () => json({ error: 'InternalServerError', message: 'Internal Server Error' }, 500),
  'a repo it refuses': () => json({ error: 'RepoTakendown', message: 'Repo is unavailable' }, 400),
}

await check('a singleton reads as none only when the host says there is no such record', async () => {
  const svc = await load('src/services/trackerService.js')
  for (const [who, answer] of Object.entries(NO_RECORD)) eq(await svc.loadPreferences(agentThrough(answer), ME), null, who)
  for (const [who, answer] of Object.entries(NO_ANSWER)) ok(await thrown(() => svc.loadPreferences(agentThrough(answer), ME)), `${who}: a failed read, or the next save writes a record of nothing over the one there`)
  const held = await svc.loadPreferences(agentThrough(() => json({ uri: `at://${ME}/app.ethogram.preferences/self`, cid: 'bafyreib2rxk3rybk3aobmv5cjuql3bm2twh4jo5uxgf5kpqcsgz7soitae', value: { theme: 'dark' } })), ME)
  eq(held.value, { theme: 'dark' }, 'and one that is there is read')
})

await check('first run’s profile step: “no Bluesky profile” is never a host that is away', async () => {
  const P = await load('src/utils/firstRunProfile.js')
  for (const [who, answer] of Object.entries(NO_RECORD)) eq((await P.probeBskyProfile(agentThrough(answer), ME)).status, 'absent', who)
  for (const [who, answer] of Object.entries(NO_ANSWER)) eq((await P.probeBskyProfile(agentThrough(answer), ME)).status, 'failed', who)
})

await check('someone else’s record, and a challenge you joined, the same way off their host', async () => {
  const saved = globalThis.fetch
  const doc = { service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: HOST }] }
  let answer = null
  globalThis.fetch = async (url) => (String(url).startsWith(HOST) ? answer() : json(doc))
  try {
    const R = await load('src/utils/didResolver.js')
    const T = await load('src/utils/trackerPage.js')
    const why = async (a) => ((answer = a), T.remoteReadFailure(await thrown(() => R.getRecordFromPds('did:plc:mira', 'a.b.c', 'x'))))
    for (const [who, a] of Object.entries(NO_RECORD)) eq(await why(a), 'missing', who)
    for (const who of ['a front server’s page', 'a router’s plain text', 'an empty 404', 'a gateway’s JSON', 'a server error']) eq(await why(NO_ANSWER[who]), 'failed', who)
    eq(await why(NO_ANSWER['a repo it refuses']), 'missing', 'a refusal is an answer')
    eq(await why(() => page('<p>DNS record not found</p>', 404)), 'failed', 'a page is never the host’s word')
    for (const said of ['record not found', ['record not found']]) eq(await why(() => json(said, 404)), 'missing', 'bare words, in JSON’s quotes')
  } finally {
    globalThis.fetch = saved
  }
})

// A 404 in words of a host's own: what its list says settles it.
const OWN_WORDS = { ...NO_ANSWER, 'its own words': () => json({ error: 'NotFound', message: 'Not found' }, 404) }
for (const who of ['a server error', 'a repo it refuses']) delete OWN_WORDS[who]
const BLOCK = 'bafyreib2rxk3rybk3aobmv5cjuql3bm2twh4jo5uxgf5kpqcsgz7soitae'
const row = (rkey) => ({ uri: `at://${ME}/a.b.c/${rkey}`, cid: BLOCK, value: {} })
const LISTS = {
  'a whole list without it': [() => json({ records: [] }), true],
  'one with others in it': [() => json({ records: [row('other')] }), true],
  'the list has it': [() => json({ records: [row('self')] }), false],
  'there is more of the list': [() => json({ records: [row('other')], cursor: 'other' }), false],
  'the list isn’t answered': [() => page('404 page not found', 404, 'text/plain'), false],
  'a page in its place': [() => page('<html>', 200), false],
  'a repo it doesn’t have': [() => json({ error: 'InvalidRequest', message: 'Could not find repo' }, 400), false],
}
await check('a 404 that doesn’t say is settled by the host’s own list, with one more request; nothing else asks for one', async () => {
  const T = await load('src/services/trackerService.js')
  const P = await load('src/utils/firstRunProfile.js')
  const R = await load('src/utils/didResolver.js')
  let asked = []
  const host = (record, list) => (url) => {
    const nsid = url.pathname.split('.').pop()
    asked.push([nsid, url.searchParams.get('repo')])
    return nsid === 'getRecord' ? record() : list()
  }
  const saved = globalThis.fetch
  const doc = { service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: HOST }] }
  const readers = {
    'a singleton': (h) => T.loadPreferences(agentThrough(h), ME).then((r) => r === null),
    'your Bluesky profile': (h) => T.loadBskyProfileRecord(agentThrough(h), ME).then((r) => r === null),
    'first run’s look for it': async (h) => {
      const { status } = await P.probeBskyProfile(agentThrough(h), ME)
      if (status === 'failed') throw new Error('failed')
      return status === 'absent'
    },
    'someone’s record': async (h) => {
      globalThis.fetch = async (url) => (String(url).startsWith(HOST) ? h(new URL(url)) : json(doc))
      const e = await thrown(() => R.getRecordFromPds(ME, 'a.b.c', 'self'))
      if (e && e.code !== 'RecordNotFound') throw e
      return !!e
    },
  }
  try {
    for (const [who, read] of Object.entries(readers)) {
      for (const [how, record] of Object.entries(OWN_WORDS))
        for (const [what, [list, gone]] of Object.entries(LISTS)) {
          asked = []
          const e = await thrown(async () => ok(await read(host(record, list)), 'read as something'))
          eq([e === null, asked], [gone, [['getRecord', ME], ['listRecords', ME]]], `${who}, ${how}, ${what}`)
        }
      for (const [how, record] of Object.entries({ ...NO_RECORD, 'a server error': NO_ANSWER['a server error'], 'a refusal': NO_ANSWER['a repo it refuses'], 'the record': () => json({ uri: `at://${ME}/a.b.c/self`, cid: BLOCK, value: { a: 1 } }) })) {
        asked = []
        await thrown(() => read(host(record, () => json({ records: [] }))))
        eq(asked.length, 1, `${who}: one request after ${how}`)
      }
    }
    ok(await readers['someone’s record'](host(OWN_WORDS['its own words'], () => json({ records: null }))), 'null is some hosts’ empty list')
  } finally {
    globalThis.fetch = saved
  }
})

/* ------------------------------------------- a write the host didn't refuse */

const NS = 'app.ethogram'
const PERSONAL = `at:space/${ME}/app.ethogram.personal/self`

await check('a write turned back by a server in front of the host isn’t named as the host’s refusal', async () => {
  const put = (host) => thrown(() => agentThrough(host).com.atproto.repo.putRecord({ repo: ME, collection: 'app.ethogram.entry', rkey: 'x', record: { $type: 'app.ethogram.entry' } }))
  // The SDK numbers a bare 402, 405, 408, 410 or 421 a 400 of its own.
  for (const status of [401, 402, 403, 404, 405, 408, 410, 421]) {
    for (const [who, answer] of Object.entries({
      'a page': () => page('<h1>Not here</h1>', status),
      'nothing': () => new Response(null, { status }),
      'plain text': () => page('no available server\n', status, 'text/plain; charset=utf-8'),
      'a gateway’s JSON': () => json({ message: 'no Route matched with those values' }, status),
      'JSON that is no object': () => json(null, status),
    })) eq((await put(answer))?.code, 'HOST_UNCLEAR', `${status}, ${who}`)
  }
  eq((await put(() => page('<h1>Not here</h1>', 404))).status, 404)
  // What the host says of it goes on as it was, and so does a failure the app tries again on by its status.
  for (const [body, status] of [
    [{ error: 'RepoNotFound', message: 'Could not find repo' }, 404],
    [{ error: 'Forbidden', message: 'Not yours' }, 403],
    [{ error: 'InvalidSwap', message: 'Record was at bafy' }, 400],
    [{ error: 'AccountTakedown', message: 'Taken down' }, 401],
  ]) {
    const e = await put(() => json(body, status))
    eq([e.status, e.code, e.message], [status, body.error, body.message])
  }
  eq((await put(() => page('<h1>Bad gateway</h1>', 502))).status, 502)
  // And one about the request itself, or its limit, whoever says it.
  for (const status of [400, 413, 429]) {
    const e = await put(() => page('<h1>No</h1>', status))
    ok(e.status === status && e.code !== 'HOST_UNCLEAR', `${status}: ${e.status} ${e.code}`)
  }
  // Into a space the name is the host's own, or there is none.
  const gone = (host) => thrown(() => agentThrough(host).com.atproto.space.deleteRecord({ space: PERSONAL, repo: ME, collection: 'a.b.c', rkey: 'x' }))
  for (const [body, code] of [[{ error: 'XRPCNotSupported' }, 'XRPCNotSupported'], [{ message: 'no Route matched' }, undefined]]) eq((await gone(() => json(body, 404))).code, code)
})

/* ------------------------------------------------- a 200 that is no answer */

const GROUP = `at:space/${ME}/app.ethogram.group/3kg`
const CHECKIN_PAGE = () => page('<html><body>Sign in to the network</body></html>')

await check('your own records in a space: a page in place of an answer is a failed read, never an empty space', async () => {
  const svc = await load('src/services/spaceService.js')
  const list = (host) => svc.listSpaceRecords(agentThrough(host), PERSONAL, ME, 'app.ethogram.number')
  for (const [what, host] of Object.entries({
    'a page': CHECKIN_PAGE,
    'an answer cut short': () => page('{"records":[{"rk', 200, 'application/json'),
    'an empty body': () => page('', 200, 'application/json'),
    'null': () => json(null),
    'a list of its own': () => json([]),
    'no list in it': () => json({}),
  })) ok(await thrown(() => list(host)), what)
  eq(await list(() => json({ records: [] })), [], 'an empty list is one')
  eq(await list(() => json({ records: null })), [], 'and so is null, as some hosts say it')
  eq((await list(() => json({ records: [{ rkey: 'a', cid: 'c', value: { name: 'Run' } }] }))).map((r) => r.value.name), ['Run'])
  const out = await svc.loadSpaceBundle(agentThrough(CHECKIN_PAGE), ME, PERSONAL)
  ok(out.failed.includes('app.ethogram.number') && out.failed.includes('app.ethogram.entryPart'), 'the store is told which reads failed, and keeps what it has')
})

await check('a space is read in one listing; where a page of it fails, a collection at a time, and what didn’t read is named', async () => {
  const col = (c) => `${NS}.${c}`
  const row = (c, n, value = {}) => ({ collection: col(c), rkey: `${c}${n}`, cid: `c${n}`, value })
  const many = (c, n, value) => Array.from({ length: n }, (_, i) => row(c, i, value?.(i)))
  const mine = [
    ...many('entry', 450, (i) => ({ tracker: 't', date: '2026-10-01', createdAt: '2026-10-01', n: i })),
    row('entryPart', 0, { tracker: 'x' }),
    row('folderPart', 0),
    row('number', 0, { name: 'Pulse' }),
    row('comment', 0),
  ]
  const asked = []
  /** That host: a page of everything, or of the collection named. */
  const from = (rows, over = {}) => (nsid, q, n) => {
    const of = rows.filter((r) => !q.collection || r.collection === q.collection)
    const at = Number(q.cursor) || 0
    const end = at + Math.min(Number(q.limit), 1000)
    return json({ records: of.slice(at, end), ...(end < of.length ? { cursor: String(end) } : {}), ...over })
  }
  const bundle = async (host, { space = PERSONAL, svc, held } = {}) => {
    svc ||= await load('src/services/spaceService.js')
    asked.length = 0
    const agent = agentThrough((...a) => {
      const q = Object.fromEntries(new URL(a[0]).searchParams)
      asked.push(q)
      return host(new URL(a[0]).pathname.split('/').pop(), q, asked.length)
    })
    return { svc, ...(await svc.loadSpaceBundle(agent, ME, space, held ? { held } : {})) }
  }
  const sizes = (b) => [b.trackers.length, b.entriesByTracker.t?.length, b.parts.length, b.folderParts.length, b.folders.length, b.challenges.length, b.failed]
  const WHOLE = [1, 450, 1, 1, 0, 0, []]
  const good = await bundle(from(mine))
  eq([sizes(good), asked.map((q) => [q.collection, q.limit, q.cursor])], [WHOLE, [[undefined, '400', undefined], [undefined, '400', '400']]], 'two pages, and only what the type declares')
  eq(good.trackers[0].uri, `${PERSONAL}/${ME}/${col('number')}/number0`)
  eq(sizes(await bundle(from([...mine, row('challenge', 0)]))), WHOLE, 'what a personal space doesn’t declare is left')
  eq([sizes(await bundle(from([...mine, row('challenge', 0)]), { space: GROUP })), asked.length], [[1, 450, 0, 0, 0, 1, []], 2], 'a group: its challenges, never a part')
  eq([sizes(await bundle(from([]))), asked.length], [[0, undefined, 0, 0, 0, 0, []], 1], 'an empty space')
  // Anything odd on a page of everything: nothing of it is kept, and the same
  // space comes whole by its collections, now and for the session.
  const odd = {
    'HTML': CHECKIN_PAGE,
    'a collection it wants named': () => json({ error: 'InvalidRequest', message: 'Params must have the property "collection"' }, 400),
    'a space it says it doesn’t have': () => json({ error: 'SpaceNotFound', message: 'Could not find space' }, 400),
    'too many requests': () => json({ error: 'RateLimitExceeded' }, 429),
    'an error': () => json({ error: 'InternalServerError' }, 500),
    'no answer': () => Promise.reject(new TypeError('fetch failed')),
    'no list in it': () => json({}),
    'a row that doesn’t say its collection': () => json({ records: [{ rkey: 'a', cid: 'c', value: {} }] }),
    'the same cursor again': (nsid, q) => json({ records: mine.slice(0, 400), cursor: '400' }),
  }
  for (const [what, page] of Object.entries(odd)) {
    for (const nth of what === 'the same cursor again' ? [2] : [1, 2]) {
      const host = (nsid, q) => (!q.collection && (q.cursor ? 2 : 1) === nth ? page(nsid, q) : from(mine)(nsid, q))
      const b = await bundle(host)
      eq(sizes(b), WHOLE, `${what}, page ${nth}`)
      const again = await bundle(host, { svc: b.svc })
      eq([sizes(again), asked.filter((q) => !q.collection).length], [WHOLE, 0], `${what}: not asked for everything again`)
    }
  }
  // The backend never heard of a page of it: the line, not the host.
  for (const nth of [1, 2]) {
    const one = await load('src/services/spaceService.js')
    let pages = 0
    const agent = agentThrough((...a) => from(mine)('', Object.fromEntries(new URL(a[0]).searchParams)))
    const { listRecords } = agent.com.atproto.space
    agent.com.atproto.space.listRecords = async (q) => (!q.collection && ++pages === nth ? Promise.reject(new TypeError('Failed to fetch')) : listRecords(q))
    eq(sizes(await one.loadSpaceBundle(agent, ME, PERSONAL)), WHOLE, `a line lost at page ${nth}`)
    pages = 2
    eq([sizes(await one.loadSpaceBundle(agent, ME, PERSONAL)), pages], [WHOLE, 4], 'and the next load asks for everything again')
  }
  // One collection fails however it is asked: it alone is named.
  const without = (c) => (nsid, q) => (!q.collection || q.collection === col(c) ? json({ error: 'InternalServerError' }, 500) : from(mine)(nsid, q))
  for (const c of ['entry', 'entryPart', 'number', 'folder']) eq((await bundle(without(c))).failed, [col(c)], c)
  eq((await bundle(() => json({ error: 'InternalServerError' }, 500))).failed.length, 18, 'the host is away')
  // None of something the store holds is asked about before it is believed.
  const held = new Set([col('entry'), col('number')])
  const quiet = (nsid, q) => (q.collection ? from(mine)(nsid, q) : json({ records: mine.filter((r) => r.collection === col('number')) }))
  eq([sizes(await bundle(quiet, { held })).slice(0, 2), asked.map((q) => q.collection)], [[1, 450], [undefined, ...Array(5).fill(col('entry'))]])
  eq((await bundle((nsid, q) => (q.collection ? json({}, 500) : json({ records: [] })), { held })).failed.sort(), [...held].sort())
  eq([(await bundle(from([]), { held })).failed, asked.length], [[], 3], 'none, and it is so')
  // Two loads at once, one of them failing: each has its own rows.
  const svc = await load('src/services/spaceService.js')
  let n = 0
  const flaky = (nsid, q) => (!q.collection && ++n === 2 ? json({}, 500) : from(mine)(nsid, q))
  const two = await Promise.all([bundle(flaky, { svc }), bundle(flaky, { svc })])
  eq(two.map(sizes), [WHOLE, WHOLE])
})

await check('a write answered with a page was not saved: it waits in the queue', async () => {
  const gone = (host) => agentThrough(host).com.atproto.space.deleteRecord({ space: PERSONAL, repo: ME, collection: 'a.b.c', rkey: 'x' })
  eq((await thrown(() => gone(CHECKIN_PAGE)))?.status, 502, 'a status the outbox tries again on')
  eq(await thrown(() => gone(() => page('', 200))), null, 'no body at all is how a write may answer')
})

// The space's own host, and two members' hosts; `jose` signs nothing here.
const JOSE = `data:text/javascript,${encodeURIComponent('export const generateKeyPair = async () => ({}); export const exportJWK = async () => ({}); export class SignJWT { setProtectedHeader() { return this } setIssuedAt() { return this } async sign() { return "proof" } }')}`
const signingNothing = () => Module.registerHooks({ resolve: (name, ctx, next) => (name === 'jose' ? { url: JOSE, shortCircuit: true } : next(name, ctx)) })
const hosted = (did, serviceEndpoint) => ({ id: did, service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint }] })
/** What `answer()` gives, unless `signal` ends it first. */
async function until(signal, answer) {
  signal?.throwIfAborted()
  return Promise.race([answer(), new Promise((_, no) => signal?.addEventListener('abort', () => no(signal.reason)))])
}
/** The backend's hosts.js, its requests answered by `answers`, and the session that asks for a delegation. */
function groupWorld({ repos = () => json({ repos: [{ repo: ME }, { repo: MIRA }] }), mine, mira, credential = () => json({ credential: 'c' }), delegation = () => json({ token: 't' }), document = (did) => hosted(did, did === ME ? HOST : 'https://mira.test') }) {
  const asking = (url, { signal } = {}) => {
    const at = new URL(url)
    return until(signal, () => (at.pathname.endsWith('authorizeSpaceSync') ? credential() : at.pathname.endsWith('listWriters') ? repos(at) : at.origin === HOST ? mine(at) : mira(at)))
  }
  return {
    hosts: { ...requireCjs(path.join(ROOT, 'backend/lib/hosts.js')), publicFetch: asking, ownHostFetch: asking, didDocument: (did, { signal } = {}) => until(signal, () => document(did)) },
    session: { fetchHandler: (_, { signal } = {}) => until(signal, delegation) },
  }
}
async function readGroup(answers) {
  const hooks = signingNothing()
  const { hosts, session } = groupWorld(answers)
  try {
    return await loadBackend('backend/lib/spaces.js', { './hosts': hosts }).readSpaceCollection(session, ME, GROUP, 'app.ethogram.entry')
  } finally {
    hooks.deregister()
  }
}
const entries = (...rkeys) => () => json({ records: rkeys.map((rkey) => ({ rkey, value: { value: 1 } })) })

await check('a group: a member whose host answers with a page is one who couldn’t be read, not one with nothing', async () => {
  const out = await readGroup({ mine: entries('a'), mira: CHECKIN_PAGE })
  eq([out.records.map((r) => r.rkey), out.partial, out.failures.map((f) => f.did)], [['a'], true, ['did:plc:mira']])
  const none = await readGroup({ mine: entries('a'), mira: () => json({ message: 'hello' }) })
  eq(none.partial, true, 'nor is an answer with no list in it')
  const whole = await readGroup({ mine: entries('a'), mira: entries() })
  eq([whole.records.length, whole.partial], [1, false], 'one with nothing is')
  ok(await thrown(() => readGroup({ repos: CHECKIN_PAGE, mine: entries('a'), mira: entries() })), 'and a group whose members can’t be listed is not an empty one')
})

/* ------------------------------------------------- a cursor that goes round */

await check('a listing whose cursors go in a circle fails instead of going on for ever', async () => {
  const T = await load('src/services/trackerService.js')
  const Sp = await load('src/services/spaceService.js')
  const Co = await load('src/services/connectionService.js')
  let asked = 0
  // A new object from each answer, as JSON makes them.
  const CURSORS = { words: () => (asked % 2 ? 'a' : 'b'), 'an object': () => ({ after: 3 }), 'a list': () => ['a'] }
  let next = null
  // A host that never says no: past 200 pages the reader isn't going to stop.
  const round = (key, row) => async () => {
    if (++asked > 200) throw new Error('still asking')
    return { data: { [key]: [row], cursor: next() } }
  }
  const record = { uri: `at://${ME}/a.b.c/x`, rkey: 'x', value: { tracker: 't' } }
  const agent = { com: { atproto: { repo: { listRecords: round('records', record) }, space: { listRecords: round('records', record), listSpaces: round('spaces', { space: PERSONAL }) }, memberspace: { listMembers: round('members', { did: ME }) } } } }
  for (const [what, read] of Object.entries({
    'the trackers': () => T.loadTrackersOfKind(agent, ME, 'number'),
    'the folders': () => T.loadFolders(agent, ME),
    'a collection': () => T.loadFollows(agent, ME),
    'one tracker’s entries': () => T.loadEntries(agent, ME, 't'),
    'every entry': () => T.loadEntriesByTracker(agent, ME),
    'the spaces': () => Sp.listSpaces(agent),
    'a group’s members': () => Sp.listMembers(agent, GROUP),
    'a space’s records': () => Sp.listSpaceRecords(agent, PERSONAL, ME, 'a.b.c'),
    'another app’s records': () => Co.listForeignRecords(agent, ME, 'a.b.c'),
  })) {
    for (const [kind, cursor] of Object.entries(CURSORS)) {
      asked = 0
      next = cursor
      const e = await thrown(() => ends(read(), what))
      ok(e && e.message !== 'still asking' && asked <= 4, `${what}, by ${kind}: ${e ? e.message : 'read as whole'}, after ${asked} pages`)
    }
  }
  for (const cursor of ['a', { after: 3 }, []]) {
    let mine = 0
    const out = await readGroup({ mine: (at) => (at.searchParams.get('collection') === 'com.atproto.label.record' ? entries()() : json({ records: [{ rkey: `r${++mine}`, value: {} }], ...(mine < 60 ? { cursor } : {}) })), mira: entries() })
    eq([out.partial, mine], [true, 2], `a member’s host, ${JSON.stringify(cursor)}: that member couldn’t be read`)
  }
})

await check('a group: a member whose host never finishes is one who couldn’t be read, and holds nobody else up', async () => {
  const timeout = AbortSignal.timeout
  const alive = setInterval(() => {}, 1000)
  let allowed = null
  AbortSignal.timeout = (ms) => {
    allowed = ms
    const c = new AbortController()
    setTimeout(() => c.abort(), 60)
    return c.signal
  }
  try {
    let pages = 0
    for (const [who, mira] of Object.entries({
      'one that never answers': () => new Promise(() => {}),
      // It ends by itself long after the reader should have.
      'one with always another page': async () => (await tick(1), json({ records: [], ...(++pages < 400 ? { cursor: `c${pages}` } : {}) })),
    })) {
      const out = await ends(readGroup({ mine: entries('a'), mira }), who)
      eq([out.records.map((r) => r.rkey), out.partial, out.failures.map((f) => f.did)], [['a'], true, ['did:plc:mira']], who)
    }
    ok(allowed * 3 < 30_000, 'a challenge’s board reads three collections in the one request the server allows 30 s')
    const never = () => new Promise(() => {})
    for (const [who, hangs] of Object.entries({
      'whose members never come': { repos: never },
      'whose credential never comes': { credential: never },
      'your own host never asks for': { delegation: never },
      'whose host can’t be looked up': { document: never },
    })) eq((await thrown(() => ends(readGroup({ mine: entries('a'), mira: entries(), ...hangs }), who)))?.status, 504, `and a group ${who} is not an empty one`)
    const lost = await ends(readGroup({ mine: entries('a'), mira: entries('b'), document: (did) => (did === ME ? hosted(did, HOST) : never()) }), 'her document')
    eq([lost.records.map((r) => r.rkey), lost.partial], [['a'], true], 'one whose document never comes couldn’t be read')
  } finally {
    AbortSignal.timeout = timeout
    clearInterval(alive)
  }
})

/** The real api/spaces/read.js, answering `body` for ME. */
async function readThrough(body, { hosts, session }) {
  const read = loadBackend('backend/api/spaces/read.js', {
    '../../lib/oauth-client': { restoreSession: async () => session },
    '../../lib/oauth-storage': { frontendSessionStore: { validateWithDetails: async () => ({ userDid: ME }) } },
    ...(hosts ? { './hosts': hosts } : {}),
  })
  const answer = { status: 200, body: null }
  const res = { setHeader() {}, status: (c) => ((answer.status = c), res), json: (b) => ((answer.body = b), res), end: () => res }
  const hooks = signingNothing()
  try {
    await quietly(() => read({ method: 'POST', headers: { authorization: 'Bearer t' }, body }, res))
  } finally {
    hooks.deregister()
  }
  return answer
}

await check('a group: however many hosts hang, its read ends in the time a function has, with what came', async () => {
  const saved = { timeout: AbortSignal.timeout, now: Date.now }
  const begun = saved.now()
  let now = begun
  let due = []
  let lists = 0
  Date.now = () => now
  AbortSignal.timeout = (ms) => {
    const c = new AbortController()
    due.push({ at: now + ms, c })
    return c.signal
  }
  // Time passes only while nothing else does.
  const clock = setInterval(() => {
    if (!due.length) return
    now = Math.max(now, Math.min(...due.map((d) => d.at)))
    for (const d of due.filter((x) => x.at <= now)) d.c.abort(new DOMException('late', 'TimeoutError'))
    due = due.filter((d) => d.at > now)
  }, 5)
  try {
    const dids = Array.from({ length: 20 }, (_, i) => ({ repo: `did:plc:m${i}` }))
    const world = groupWorld({ repos: () => (lists++, json({ repos: [{ repo: ME }, ...dids] })), mine: entries('a'), mira: () => new Promise(() => {}) })
    const collections = ['app.ethogram.challenge', 'app.ethogram.challengeParticipant', 'app.ethogram.entry']
    const out = await ends(readThrough({ space: GROUP, collections }, world), 'the read')
    eq([out.status, out.body.data?.partial, out.body.data?.records[0]?.rkey, out.body.data?.members.length], [200, true, 'a', 21])
    ok(now - begun < 28_000, `it took ${(now - begun) / 1000} s of the 30`)
    eq(lists, 1, 'its members are listed once')
  } finally {
    clearInterval(clock)
    AbortSignal.timeout = saved.timeout
    Date.now = saved.now
  }
})

await check('a group: a member whose host is no public https one is never asked, and couldn’t be read', async () => {
  let met = 0
  const inside = net.createServer((s) => (met++, s.destroy()))
  const mine = http.createServer((req, res) => {
    const { pathname } = new URL(req.url, 'http://x')
    res.setHeader('content-type', 'application/json')
    if (pathname === '/away') return res.writeHead(302, { location: `http://127.0.0.1:${inside.address().port}/` }).end()
    res.end(JSON.stringify(pathname.endsWith('authorizeSpaceSync') ? { credential: 'c' } : pathname.endsWith('listWriters') ? { repos: [{ repo: ME }, { repo: MIRA }] } : { records: [{ rkey: 'a', value: {} }] }))
  })
  const listening = (s) => new Promise((done) => s.listen(0, '127.0.0.1', () => done(s.address().port)))
  const [port, own] = [await listening(inside), await listening(mine)]
  const here = `http://127.0.0.1:${own}`
  const saved = { fetch: globalThis.fetch, env: process.env.PRIVATE_HOST_ORIGINS }
  let theirs
  globalThis.fetch = async (url, init) => {
    if (!String(url).startsWith('https://plc.directory/')) return saved.fetch(url, init)
    const did = decodeURIComponent(String(url).split('/').pop())
    return json(hosted(did, did === ME ? here : theirs))
  }
  process.env.PRIVATE_HOST_ORIGINS = here
  try {
    for (theirs of [`http://127.0.0.1:${port}`, `https://127.0.0.1:${port}`, `https://localhost:${port}`, `http://localhost:${port}`, `https://a:b@127.0.0.1:${port}`, `http://[::1]:${port}`, `http://[::ffff:127.0.0.1]:${port}`, `http://2130706433:${port}`]) {
      const out = await ends(readThrough({ space: GROUP, collections: ['app.ethogram.entry'] }, { session: { fetchHandler: async () => json({ token: 't' }) } }), theirs)
      eq([out.status, out.body.data?.records.map((r) => r.did), out.body.data?.partial, out.body.data?.failures.map((f) => f.did), met], [200, [ME], true, [MIRA], 0], theirs)
    }
  } finally {
    globalThis.fetch = saved.fetch
    if (saved.env === undefined) delete process.env.PRIVATE_HOST_ORIGINS
    else process.env.PRIVATE_HOST_ORIGINS = saved.env
    mine.closeAllConnections()
    mine.close()
    inside.close()
  }
})

await check('a reminder is dropped when the host says its check-in is gone, never when it couldn’t be read', async () => {
  const NOW = Date.parse('2026-12-26T08:01:00Z')
  const ENV = { VAPID_PUBLIC_KEY: 'p', VAPID_PRIVATE_KEY: 'k', VAPID_SUBJECT: 'mailto:a@a.test', CRON_SECRET: 's' }
  const saved = Object.fromEntries(Object.keys(ENV).map((k) => [k, process.env[k]]))
  Object.assign(process.env, ENV)
  const run = async (answer) => {
    const done = []
    const row = { id: 7, did: ME, checkin_id: 'morning', name: 'Morning', kind: 'times', count: 1, days: [], times: ['08:00'], timezone: 'UTC', created_at: '2026-12-01T00:00:00Z', next_due_at: '2026-12-26T08:00:00Z', next_due_date: '2026-12-26', next_due_n: 1, subscription: { id: 1, endpoint: 'https://push.test/x', p256dh: 'x', auth: 'x' } }
    const push = loadBackend('backend/lib/push.js', {
      './push-store': { dueSchedules: async () => [row], claimSchedule: async () => true, deleteScheduleById: async () => done.push('deleted'), markSent: async () => {}, deleteSubscriptionById: async () => {}, markFailure: async () => {} },
      './supabase': { isSupabaseAvailable: () => true },
      './hosts': { ...requireCjs(path.join(ROOT, 'backend/lib/hosts.js')), didDocument: async (did) => hosted(did, HOST), ownHostFetch: async () => answer() },
    })
    // It asks for the push library only as it runs.
    const original = Module._load
    Module._load = function (request, ...rest) {
      return request === 'web-push' ? { sendNotification: async () => done.push('sent') } : original.call(this, request, ...rest)
    }
    try {
      await quietly(() => push.runDue({ now: NOW }))
    } finally {
      Module._load = original
    }
    return done
  }
  try {
    eq(await run(NO_RECORD['the reference PDS']), ['deleted'], 'no record of any')
    eq(await run(() => json({ uri: 'at://x', value: { checkins: [] } })), ['deleted'], 'a record that doesn’t list it')
    for (const [who, answer] of Object.entries({
      ...NO_ANSWER,
      'an account it doesn’t find': () => json({ error: 'RepoNotFound', message: 'Repo not found' }, 400),
      'an answer with no record in it': () => json({}),
      'a page in its place': () => page('<html>'),
    })) eq(await run(answer), ['sent'], who)
  } finally {
    for (const [k, v] of Object.entries(saved)) if (v === undefined) delete process.env[k]; else process.env[k] = v
  }
})

/* ------------------------------------------------------ the chosen AppView */

await check('an AppView that doesn’t answer falls back to Bluesky’s, and no answer is a status that is one', async () => {
  const CHOSEN = 'did:web:appview.test#bsky_appview'
  const BLUESKY = 'did:web:api.bsky.app#bsky_appview'
  const profile = () => json({ did: MIRA, handle: 'mira.test' })
  const down = () => { throw new TypeError('fetch failed') }
  const DOWN = {
    'no answer at all': down,
    'an answer that can’t be read': () => json({ nobody: true }),
    'its host’s 502': () => json({ error: 'UpstreamFailure', message: 'pipethrough network error' }, 502),
    'a server error': () => json({ error: 'InternalServerError' }, 500),
  }
  let asked = []
  const ask = (answers, method = 'GET', headers = { 'x-atproto-proxy': CHOSEN }, nsid = 'app.bsky.actor.getProfile') => {
    asked = []
    return proxyTo((url, init) => {
      const to = new Headers(init.headers).get('atproto-proxy')
      asked.push(to)
      return (answers[to] || answers.host)()
    })(method, nsid, method === 'GET' ? { actor: MIRA } : { repo: ME, collection: 'app.bsky.feed.post', rkey: 'x', record: { $type: 'app.bsky.feed.post', text: '', createdAt: '2026-01-01T00:00:00Z' } }, headers)
  }
  for (const [what, answer] of Object.entries(DOWN)) {
    const out = await ask({ [CHOSEN]: answer, [BLUESKY]: profile })
    eq([out.status, out.body?.data?.handle, asked], [200, 'mira.test', [CHOSEN, BLUESKY]], what)
    const neither = await ask({ [CHOSEN]: answer, [BLUESKY]: down })
    eq([neither.status, neither.body.success, asked.length], [502, false, 2], `${what}, and Bluesky’s down too`)
    // Nobody chose one, or it is Bluesky's already: a failure the app tries again on.
    for (const headers of [{}, { 'x-atproto-proxy': BLUESKY }]) {
      const plain = await ask({ [BLUESKY]: answer, host: answer }, 'GET', headers)
      ok(plain.status >= 500 && plain.status <= 599 && plain.body.success === false && asked.length === 1, `${what}, with none chosen: ${plain.status}`)
    }
    const write = await ask({ [CHOSEN]: answer }, 'POST', undefined, 'com.atproto.repo.putRecord')
    ok(write.status >= 500 && write.status <= 599 && asked.length === 1, `${what}, to a write, which is not made twice: ${write.status}`)
  }
  for (const [status, error] of [[400, 'InvalidRequest'], [404, 'NotFound'], [429, 'RateLimitExceeded']]) {
    const out = await ask({ [CHOSEN]: () => json({ error, message: 'no' }, status), [BLUESKY]: profile })
    eq([out.status, asked.length], [status, 1], `its own ${status} is an answer`)
  }
})

await check('a picture whose host doesn’t answer is sent again, and never signs anyone out', async () => {
  let answers
  const session = { did: ME, fetchHandler: async () => answers.shift()() }
  const upload = loadBackend('backend/api/oauth/upload-blob.js', {
    '../../lib/oauth-client': { restoreSession: async () => session, grantedScope: async () => null },
    '../../lib/oauth-storage': { frontendSessionStore: { validate: async () => ME } },
  })
  const put = async (...given) => {
    answers = given
    const answer = { status: 200, body: null }
    const res = { setHeader() {}, status: (c) => ((answer.status = c), res), json: (b) => ((answer.body = b), res), end: () => res }
    await quietly(() => upload({ method: 'POST', headers: { authorization: 'Bearer t' }, body: { blob: 'aGk=', encoding: 'image/jpeg' } }, res))
    return [answer.status, answer.body.success, answer.body.code, answers.length]
  }
  const down = () => { throw new TypeError('fetch failed') }
  const unread = () => json({ nothing: true })
  const stored = () => json({ blob: { $type: 'blob', ref: { $link: BLOCK }, mimeType: 'image/jpeg', size: 2 } })
  const wait = globalThis.setTimeout
  globalThis.setTimeout = (fn, _, ...rest) => wait(fn, 0, ...rest)
  try {
    eq(await put(down, unread, stored), [200, true, undefined, 0], 'the third time')
    eq(await put(down, down, down, stored), [502, false, undefined, 1], 'no answer, three times')
    eq(await put(unread, unread, unread, stored), [502, false, undefined, 1], 'nothing that can be read, three times')
    eq(await put(() => json({ error: 'InvalidToken', message: 'Token has expired' }, 401), stored), [401, false, 'SESSION_EXPIRED', 1], 'a session that is over is')
  } finally {
    globalThis.setTimeout = wait
  }
})

await check('a picture goes up as itself, and as base64 in JSON where the backend is from before', async () => {
  // The client and the backend's function, over this machine's own loopback.
  const PICTURE = Uint8Array.from({ length: 300_000 }, (_, i) => (i * 7) % 256)
  const REF = { $type: 'blob', ref: { $link: BLOCK }, mimeType: 'image/jpeg', size: PICTURE.length }
  let given = []
  let granted = 'atproto blob:image/*'
  let host = () => json({ blob: REF })
  const session = { did: ME, fetchHandler: async (url, init) => (given.push([new Headers(init.headers).get('content-type'), Buffer.from(await new Response(init.body).arrayBuffer())]), host()) }
  const upload = loadBackend('backend/api/oauth/upload-blob.js', {
    '../../lib/oauth-client': { restoreSession: async () => session, grantedScope: async () => granted },
    '../../lib/oauth-storage': { frontendSessionStore: { validate: async (t) => (t === 't' ? ME : null) } },
  })
  // From before: it reads JSON alone, as the runtime parses it.
  const before = async (req, res) => {
    try {
      const { blob, encoding } = req.body
      given.push([encoding, Buffer.from(blob, 'base64')])
      res.json({ success: true, data: { blob: REF } })
    } catch (e) {
      res.status(500).json({ success: false, error: e.message })
    }
  }
  let backend = upload
  let asked = []
  const server = http.createServer(async (req, res) => {
    const type = req.headers['content-type'] || ''
    asked.push({ type, bytes: Number(req.headers['content-length']) })
    if (type === 'application/json') {
      const parts = []
      for await (const p of req) parts.push(p)
      req.body = JSON.parse(Buffer.concat(parts))
    }
    res.status = (c) => ((res.statusCode = c), res)
    res.json = (b) => (res.setHeader('content-type', 'application/json'), res.end(JSON.stringify(b)))
    await quietly(() => backend(req, res))
  })
  await new Promise((done) => server.listen(0, '127.0.0.1', done))
  const at = `http://127.0.0.1:${server.address().port}`
  device()
  try {
    const { BackendOAuthClient } = await load('oauth-client-backend.js')
    const open = (token = 't') => Object.assign(new BackendOAuthClient(), { backendUrl: at, sessionToken: token, session: { did: ME } })
    const send = async (c, what = PICTURE, encoding = 'image/jpeg') => {
      given = []
      asked = []
      const r = await c._buildAgent().uploadBlob(what, { encoding }).then((v) => v.data.blob, (e) => [e.status, e.code, e.message])
      return [r, asked.map((x) => [x.type, x.bytes]), given.map(([type, b]) => [type, b.equals(Buffer.from(PICTURE))])]
    }
    const c = open()
    const whole = [REF, [['image/jpeg', PICTURE.length]], [['image/jpeg', true]]]
    eq(await send(c), whole, 'bytes')
    eq(await send(c, new Blob([PICTURE], { type: 'image/jpeg' })), whole, 'a Blob')
    eq(await send(c, PICTURE.buffer), whole, 'a buffer')
    // The same answers as the JSON form's: the grant, the size, the host's.
    granted = 'atproto repo:app.ethogram.number'
    eq(await send(c), [[403, 'SCOPE_MISSING', 'This sign-in can\'t upload image/jpeg files.'], [['image/jpeg', PICTURE.length]], []], 'the grant is asked')
    granted = 'atproto blob:image/*'
    eq((await send(open('gone')))[0].slice(0, 1), [401])
    eq(asked.length, 1, 'a session that is over is not asked twice')
    host = () => json({ error: 'InvalidRequest', message: 'No room' }, 400)
    eq(await send(c), [[400, undefined, 'No room'], [['image/jpeg', PICTURE.length]], [['image/jpeg', true]]], 'the host’s no is the answer')
    host = () => json({ blob: REF })
    const big = await send(c, new Uint8Array(4_000_000))
    eq([big[0], big[1].length, big[2]], [[413, undefined, 'The picture is too large'], 1, []], 'too large')
    // One that doesn't say how long it is, is read no further than the limit.
    given = []
    let sent = 0
    const endless = new ReadableStream({ pull: async (ctrl) => (await new Promise(setImmediate), ++sent > 1000 ? ctrl.close() : ctrl.enqueue(new Uint8Array(64 * 1024))) })
    const r = await fetch(`${at}/oauth/upload-blob`, { method: 'POST', headers: { Authorization: 'Bearer t', 'Content-Type': 'image/png' }, body: endless, duplex: 'half' })
    eq([r.status, given, sent < 1000], [413, [], true], 'too large, and not saying so')
    // A backend from before, or one the picture doesn't reach: nothing is there, or the reading fails.
    const reading = (body) => (req, res) => (req.headers['content-type'] === 'application/json' ? upload(req, res) : upload(Object.assign(body(), { method: 'POST', headers: { ...req.headers, 'content-length': undefined } }), res))
    const gone = () => { const r = new Readable({ read() {} }); r.destroy(); return r }
    for (const [what, b] of [['from before', before], ['nothing read', reading(() => Readable.from([]))], ['closed before it is read', reading(gone)], ['no way to read it', reading(() => ({}))]]) {
      backend = b
      const old = open()
      const got = await send(old)
      eq([got[0], got[1].map(([type]) => type), got[2]], [REF, ['image/jpeg', 'application/json'], [['image/jpeg', true]]], what)
      const next = await send(old)
      eq([next[0], next[1].map(([type]) => type), next[2]], [REF, ['application/json'], [['image/jpeg', true]]], `${what}, the next one`)
    }
    // @vercel/node's helpers, as its dev server has them (restoreBody): the request read first, and put back behind read() and on().
    backend = async (req, res) => {
      const body = []
      for await (const p of req) body.push(p)
      const again = new PassThrough()
      const on = req.on.bind(req)
      req.read = again.read.bind(again)
      req.on = req.addListener = (name, f) => (name === 'data' || name === 'end' ? again.on(name, f) : on(name, f))
      again.end(Buffer.concat(body))
      return upload(req, res)
    }
    eq(await send(open()), whole, 'read by the runtime first')
    // A page from before, and the iOS app, with the backend of now.
    backend = upload
    given = []
    const json1 = await fetch(`${at}/oauth/upload-blob`, { method: 'POST', headers: { Authorization: 'Bearer t', 'Content-Type': 'application/json' }, body: JSON.stringify({ blob: Buffer.from(PICTURE).toString('base64'), encoding: 'image/jpeg' }) })
    eq([json1.status, (await json1.json()).data.blob, given.map(([t, b]) => [t, b.equals(Buffer.from(PICTURE))])], [200, REF, [['image/jpeg', true]]])
    eq((await send(c, PICTURE, 'application/pdf'))[1].map(([type]) => type), ['application/json'], 'anything but a picture goes as it did')
  } finally {
    server.closeAllConnections()
    server.close()
    delete globalThis.localStorage
  }
})

await check('a listing of several pages is read to its end, and another app’s stops where it is capped', async () => {
  const T = await load('src/services/trackerService.js')
  const Co = await load('src/services/connectionService.js')
  const agent = { com: { atproto: { repo: { listRecords: async ({ cursor }) => { const n = Number(cursor || 0); return { data: { records: [{ uri: `at://${ME}/a.b.c/${n}`, value: { tracker: 't', n } }], ...(n < 4 ? { cursor: String(n + 1) } : { cursor: '' }) } } } } } } }
  eq((await T.loadEntries(agent, ME, 't')).length, 5)
  eq([(await Co.listForeignRecords(agent, ME, 'a.b.c')).records.length, (await Co.listForeignRecords(agent, ME, 'a.b.c')).capped], [5, false])
  const capped = await Co.listForeignRecords(agent, ME, 'a.b.c', { maxPages: 2 })
  eq([capped.records.length, capped.capped], [2, true])
  eq((await Co.listForeignRecords(agent, ME, 'a.b.c', { maxPages: 5 })).capped, false, 'nothing left past the cap')
})

await check('whether an account is here is its own host’s word, and no answer is never a no (D-56)', async () => {
  const saved = globalThis.fetch
  const HER = 'did:plc:her'
  let repo = { collections: [] }
  let status = 200
  const asked = []
  globalThis.fetch = async (url) => {
    const u = String(url?.url || url)
    asked.push(u)
    if (u.includes('describeRepo')) return status === 200 ? json(repo) : json({ error: 'InternalServerError' }, status)
    // The directory: where her records are.
    return json({ id: HER, service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: 'https://pds.test' }] })
  }
  try {
    const F = await load('src/services/friendsService.js', { 'services/supabase.js': 'export const supabase = null', './supabase.js': 'export const supabase = null' })
    repo = { collections: ['app.bsky.feed.post', 'app.bsky.graph.follow'] }
    eq(await ends(F.loadAccountHere(HER), 'the ask'), false, 'a repo with nothing of ours')
    eq(asked.some((u) => u === 'https://pds.test/xrpc/com.atproto.repo.describeRepo?repo=did%3Aplc%3Aher'), true, 'asked of her own host, with no sign-in')
    repo = { collections: ['app.bsky.feed.post', 'app.ethogram.preferences'] }
    eq(await F.loadAccountHere(HER), true, 'one collection of ours')
    repo = { collections: ['to.atpota.tracker.number'] }
    eq(await F.loadAccountHere(HER), true, 'records from before the rename: she has used it')
    repo = { collections: ['app.ethogramish.thing', 'xapp.ethogram.entry', 7, null] }
    eq(await F.loadAccountHere(HER), false, 'a name that only looks like ours')
    repo = { did: HER }
    eq(await F.loadAccountHere(HER), null, 'an answer with no list says nothing')
    status = 502
    eq(await F.loadAccountHere(HER), null, 'a host that is down says nothing')
    const before = asked.length
    eq([await F.loadAccountHere(''), await F.loadAccountHere('her.test'), await F.loadAccountHere(null), asked.length], [null, null, null, before], 'no DID: nothing asked')
  } finally {
    globalThis.fetch = saved
  }
})

/** What a component or a hook is drawn with: a small React, no stylesheet, no primitives. */
const DRAWN = {
  react: `${MINI_REACT}\nexport const createContext = () => ({})\nexport const useContext = () => null\n`,
  'react/jsx-runtime': 'export const jsx = (type, props) => ({ type, props }); export const jsxs = jsx',
  ui: "export const Icons = { film: 'a film', book: 'a book' }",
  'Library.module.css': 'export default {}',
  'Avatar.module.css': 'export default {}',
}

/* --------------------------------------------- a picture, before it goes up */

/**
 * A page that can draw: `pictures` names what each file decodes to (its size,
 * and whether it can be seen through), `bytes(type, canvas, quality)` how big
 * an encoding comes out; `describe`: what goes up says its type and long edge.
 * Nothing here can carry a file's own bytes along.
 */
async function withCanvas({ pictures, bytes = () => 1000, writes = ['image/png', 'image/webp', 'image/jpeg'], describe = false }, fn) {
  const saved = { createImageBitmap: globalThis.createImageBitmap, document: globalThis.document, Image: globalThis.Image }
  const seen = []
  globalThis.createImageBitmap = async (file, options) => {
    const picture = pictures[file.name]
    if (!picture || picture.vector) throw new Error('InvalidStateError')
    seen.push(options)
    return { ...picture, close() {} }
  }
  globalThis.Image = class {
    async decode() {
      if (!this.src?.startsWith('blob:') || !Object.values(pictures).some((p) => p.vector)) throw new Error('EncodingError')
      Object.assign(this, { naturalWidth: 100, naturalHeight: 80, seeThrough: true })
    }
  }
  const canvas = () => ({
    getContext() {
      const self = this
      return (self.ctx ||= {
        drawImage: (source) => (self.drawn = source),
        fillRect: () => (self.filled = true),
        getImageData: () => ({ data: self.drawn.seeThrough ? [0, 0, 0, 255, 0, 0, 0, 120] : [0, 0, 0, 255, 0, 0, 0, 255] }),
      })
    },
    toBlob(done, type, quality) {
      const as = writes.includes(type) ? type : 'image/png'
      const size = bytes(as, this, quality)
      done({ type: as, size, drawn: this.drawn, white: !!this.filled, edge: Math.max(this.width, this.height), quality, arrayBuffer: async () => new TextEncoder().encode(describe ? `${as} ${Math.max(this.width, this.height)}` : `drawn again as ${as}`).buffer })
    },
  })
  globalThis.document = { createElement: canvas }
  try {
    return await fn(seen)
  } finally {
    Object.assign(globalThis, saved)
  }
}
const CAMERA = 'Exif 52.5200 13.4050'
const picked = (name, type, size = 0) => new File([CAMERA, new Uint8Array(size)], name, { type })

await check('a small photo is drawn again before it goes up, as every picture is: nothing its file says goes with it', async () => {
  const I = await load('src/utils/images.js')
  const pictures = { 'walk.jpg': { width: 1200, height: 900 }, 'me.png': { width: 400, height: 400 }, 'phone.heic': { width: 4032, height: 3024 }, 'pic.webp': { width: 640, height: 480 } }
  await withCanvas({ pictures }, async (seen) => {
    const sent = []
    const client = { agent: { uploadBlob: async (body, { encoding }) => (sent.push([encoding, new TextDecoder().decode(body)]), { data: { blob: { $type: 'blob' } } }) } }
    await I.uploadEntryImages(client, [{ file: picked('walk.jpg', 'image/jpeg', 900_000), alt: ' The river ' }, { file: picked('phone.heic', 'image/heic', 3_000_000) }])
    await I.uploadBlobImage(client, picked('me.png', 'image/png'))
    await I.uploadBlobImage(client, picked('pic.webp', 'image/webp'))
    eq(sent, [['image/jpeg', 'drawn again as image/jpeg'], ['image/jpeg', 'drawn again as image/jpeg'], ['image/png', 'drawn again as image/png'], ['image/jpeg', 'drawn again as image/jpeg']])
    ok(seen.every((o) => o?.imageOrientation === 'from-image'), 'each the right way up')
  })
})

await check('one you can see through stays see-through, and every one under the cap', async () => {
  const I = await load('src/utils/images.js')
  const pictures = { 'cut.png': { width: 3000, height: 2000, seeThrough: true }, 'cut.webp': { width: 800, height: 800, seeThrough: true }, 'shot.png': { width: 3000, height: 2000 }, 'dance.gif': { width: 300, height: 200 }, 'logo.svg': { vector: true } }
  const big = (type, c, q) => (type === 'image/png' ? Math.max(c.width, c.height) * 900 : type === 'image/webp' ? 1_000_000 * (q || 1) * 1.2 : 900_000)
  const of = (b) => [b.type, b.edge, b.white]
  await withCanvas({ pictures }, async () => {
    eq(of(await I.prepareImage(picked('cut.png', 'image/png'))), ['image/png', 2048, false])
    eq(of(await I.prepareImage(picked('cut.webp', 'image/webp'))), ['image/png', 800, false])
    eq(of(await I.prepareImage(picked('dance.gif', 'image/gif'))), ['image/png', 300, false], 'an animation is its first frame')
    eq(of(await I.prepareImage(picked('logo.svg', 'image/svg+xml'))), ['image/png', 100, false], 'a drawing createImageBitmap won’t read')
  })
  await withCanvas({ pictures, bytes: big }, async () => {
    eq(of(await I.prepareImage(picked('cut.png', 'image/png'))), ['image/webp', 2048, false], 'too big for a PNG')
    eq(of(await I.prepareImage(picked('shot.png', 'image/png'))), ['image/jpeg', 2048, false], 'nothing shows through this one')
  })
  await withCanvas({ pictures, bytes: big, writes: ['image/png', 'image/jpeg'] }, async () => {
    eq(of(await I.prepareImage(picked('cut.png', 'image/png'))), ['image/png', 1024, false], 'a browser that writes no WebP: smaller, until it fits')
  })
  await withCanvas({ pictures, bytes: (type) => (type === 'image/jpeg' ? 900_000 : 2_000_000) }, async () => {
    eq(of(await I.prepareImage(picked('cut.png', 'image/png'))), ['image/jpeg', 2048, true], 'last, on white')
  })
  await withCanvas({ pictures, bytes: () => 2_000_000 }, async () => {
    eq((await thrown(() => I.prepareImage(picked('shot.png', 'image/png'))))?.message, 'That image is too large even after resizing.')
  })
  await withCanvas({ pictures: {} }, async () => {
    eq((await thrown(() => I.prepareImage(picked('notes.jpg', 'image/jpeg'))))?.message, 'That image couldn’t be read. Try another.', 'never sent as it is')
  })
})

await check('a face goes up at 512 px and about 150 KB, yours and a group’s: one you can see through as it is, a banner as large as ever', async () => {
  const pictures = { 'me.jpg': { width: 4032, height: 3024 }, 'me.png': { width: 3000, height: 3000 }, 'logo.png': { width: 400, height: 400 }, 'cut.png': { width: 2000, height: 2000, seeThrough: true }, 'noise.jpg': { width: 4000, height: 4000 } }
  const sent = []
  const client = {
    agent: { uploadBlob: async (body) => (sent.push(new TextDecoder().decode(body)), { data: { blob: { $type: 'blob' } } }) },
    uploadGroupBlob: async (did, body) => (sent.push(new TextDecoder().decode(body)), { blob: { $type: 'blob' } }),
  }
  // What each comes to, as measured on a real page: a PNG by its area, a JPEG by its quality too.
  const bytes = (type, c, q) => c.width * c.height * (type === 'image/png' ? (c.drawn.width === 400 ? 0.3 : c.drawn.seeThrough ? 1.5 : 2) : c.drawn.width === 4000 ? 0.7 : 0.45 * q)
  const of = (b) => [b.type, b.edge, b.quality]
  await withCanvas({ pictures, bytes }, async () => {
    const I = await load('src/utils/images.js')
    const face = async (name, type) => of(await I.prepareImage(picked(name, type), I.AVATAR))
    eq(await face('me.jpg', 'image/jpeg'), ['image/jpeg', 512, 0.85])
    eq(await face('me.png', 'image/png'), ['image/jpeg', 512, 0.85], 'a photo kept as a PNG')
    eq(await face('logo.png', 'image/png'), ['image/png', 400, undefined], 'a small drawing stays exact')
    eq(await face('cut.png', 'image/png'), ['image/png', 512, undefined], 'see-through')
    eq(await face('noise.jpg', 'image/jpeg'), ['image/jpeg', 512, 0.85], 'one that comes to more still goes up')
  })
  await withCanvas({ pictures, describe: true }, async () => {
    const { Draft, Group } = await load({ Draft: 'src/hooks/useProfileDraft.js', Group: 'src/services/groupService.js' }, { ...DRAWN, 'state/trackerStore.js': 'export const saveProfile = async () => ({ ok: true }); export const getTrackerState = () => ({}); export const useTrackers = () => ({}); export const networkAccount = () => null; export const importBskyProfile = async () => null; export const getBskyProfileRecord = async () => null', 'useAuth.js': 'export const useAuth = () => ({})' })
    const jpg = () => picked('me.jpg', 'image/jpeg')
    await Draft.commitOnboardingProfile({ mode: 'fresh', avatarDraft: jpg(), oauthClient: client })
    await Group.uploadGroupAvatar(client, 'did:plc:crew', jpg())
    await Draft.blobForDraft(client, jpg())
    eq(sent, ['image/jpeg 512', 'image/jpeg 512', 'image/jpeg 2048'])
  })
})

/* ------------------------------------------- what an account leaves behind */

/** This device's storage, `kept` in it. */
function device(kept = {}) {
  const all = new Map(Object.entries(kept))
  globalThis.localStorage = {
    getItem: (k) => all.get(k) ?? null,
    setItem: (k, v) => void all.set(k, String(v)),
    removeItem: (k) => void all.delete(k),
    key: (i) => [...all.keys()][i] ?? null,
    get length() {
      return all.size
    },
  }
  return all
}

await check('signing out takes the challenge notes and the challenges read along; another account’s stay its own', async () => {
  const theirs = `at://${MIRA}/app.ethogram.challenge/3kc1`
  const keys = (did) => [`tracker-challenge-notes-${did}`, `tracker-challenges-read-${did}`]
  const kept = {}
  for (const did of [ME, MIRA, 'did:plc:sam']) {
    for (const k of keys(did)) kept[k] = JSON.stringify({ [theirs]: k.includes('notes') ? [{ text: 'Rowan' }] : { name: 'October' } })
    kept[`tracker-share-${did}`] = '{"counts":{},"posted":{},"milestones":{"x::goal":true}}'
  }
  const all = device(kept)
  const saved = globalThis.fetch
  let answer
  const held = new Promise((r) => (answer = r))
  globalThis.fetch = async (url) => (String(url).includes('getRecord') ? (await held, json({ uri: theirs, value: { name: 'November' } })) : json({ id: MIRA, service: [{ id: '#atproto_pds', serviceEndpoint: 'https://mira.test' }] }))
  try {
    const { Store, Read } = await load({ Store: 'src/state/trackerStore.js', Read: 'src/hooks/useChallengeRecord.js' })
    const client = { agent: agentThrough(() => json({ records: [] })), addEventListener() {} }
    Store.initTrackers(client.agent, ME, 'me.test')
    eq(Read.cachedChallenge(theirs, ME)?.value.name, 'October', 'kept from an earlier visit')
    const reading = Read.readChallenge(theirs, { did: ME, force: true })
    await new Promise((r) => setTimeout(r, 5))
    Store.resetTrackers({ forgetSnapshot: true })
    answer()
    await reading
    const left = (did) => keys(did).filter((k) => all.has(k))
    eq([left(ME), left(MIRA).length], [[], 2], 'the account you were in, a read of its landing after it')
    Store.forgetAccountOnDevice(MIRA)
    eq([left(MIRA), left('did:plc:sam').length], [[], 2], 'and another one taken off the device')
    eq([...all.keys()].filter((k) => k.startsWith('tracker-share-')).length, 3, 'which milestones were posted stays, or the next sign-in would post them again')
  } finally {
    globalThis.fetch = saved
    delete globalThis.localStorage
  }
})

/* ----------------------------------------------- a challenge in a group */

await check('a group’s challenge is what the group’s last read says, on its page as in the lists', async () => {
  const { Read, Groups } = await load({ Read: 'src/hooks/useChallengeRecord.js', Groups: 'src/hooks/useGroupsChallenges.js' })
  const uri = `${GROUP}/did:plc:mira/app.ethogram.challenge/3kc1`
  let name = 'October'
  let answer = () => ({ records: name ? [{ uri, rkey: '3kc1', did: 'did:plc:mira', collection: 'app.ethogram.challenge', value: { name } }] : [], members: [], partial: false })
  let asked = 0
  const oauthClient = { readSpace: async () => (asked++, answer()) }
  const shown = () => [Read.readState(uri), Read.cachedChallenge(uri, ME)?.value.name ?? null]
  eq(shown(), ['unread', null])
  await Read.readChallenge(uri, { oauthClient, did: ME })
  eq([shown(), asked], [['ready', 'October'], 1])
  await Read.readChallenge(uri, { oauthClient, did: ME })
  eq(asked, 1, 'read once a session')
  // Its owner renames it, and the group is read again by its own page.
  name = 'November'
  await Groups.loadGroupChallenges(oauthClient, GROUP, { force: true })
  eq(shown(), ['ready', 'November'])
  eq((await Read.readChallenge(uri, { oauthClient, did: ME }))?.value.name, 'November')
  // A read that fails keeps it; one that isn't whole can't say it is gone.
  answer = () => {
    throw new Error('502')
  }
  await Groups.loadGroupChallenges(oauthClient, GROUP, { force: true })
  eq(shown(), ['ready', 'November'])
  const again = async () => (await Groups.loadGroupChallenges(oauthClient, GROUP, { force: true })).challenges.map((c) => c.value.name)
  const jonas = { uri: `${GROUP}/did:plc:jonas/app.ethogram.challenge/3kc2`, rkey: '3kc2', did: 'did:plc:jonas', collection: 'app.ethogram.challenge', value: { name: 'Swim' } }
  answer = () => ({ records: [jonas], members: [], partial: true })
  eq([await again(), shown()], [['Swim', 'November'], ['ready', 'November']], 'one member’s host silent: theirs stays, beside what was read')
  answer = () => ({ records: [{ ...jonas, value: { name: 'Long swim' } }], members: [], partial: true })
  eq(await again(), ['Long swim', 'November'], 'and what was read is the new one, once')
  Groups.forgetGroupChallenge(jonas.uri)
  answer = () => ({ records: [], members: [], partial: true })
  eq(await again(), ['November'], 'one deleted here doesn’t come back')
  eq(Read.readState(jonas.uri), 'unreachable', 'and of one it never had, a partial read says nothing')
  answer = () => ({ records: [], members: [], partial: false })
  await Groups.loadGroupChallenges(oauthClient, GROUP, { force: true })
  eq(shown(), ['gone', null], 'deleted')
  // Nothing here can read a space: that is no answer, not a wait for ever.
  const other = `at:space/${ME}/app.ethogram.group/3kh/${ME}/app.ethogram.challenge/3kc2`
  await Read.readChallenge(other, { oauthClient: null, did: ME })
  eq(Read.readState(other), 'unreachable')
})

/* ------------------------------------------------- spaces on this device */

const LISTED = { listSpaces: () => json({ spaces: [{ space: GROUP }] }) }
const spacesClient = (answer, readSpace = async () => ({ records: [], members: [], partial: false })) => ({ agent: agentThrough(answer), capabilities: { spaces: true }, readSpace })

await check('one account’s host serving spaces says nothing of the next one’s', async () => {
  // The device-wide answer an earlier build kept.
  const all = device({ 'tracker-spaces-support': JSON.stringify({ v: true, at: Date.now() }) })
  const yes = spacesClient(LISTED.listSpaces)
  const no = spacesClient(() => json({ error: 'MethodNotImplemented' }, 501))
  try {
    const signIn = async (client, did) => {
      const S = await load('src/state/spaceStore.js')
      await S.initSpaces(client, did)
      return S
    }
    eq((await signIn(yes, ME)).getSpaceState().supported, true)
    // A switch opens the page anew as the other account; then back.
    eq((await signIn(no, MIRA)).getSpaceState().supported, false, 'after a switch')
    const back = await signIn(yes, ME)
    eq(back.getSpaceState().supported, true, 'and back')
    // Signing out with a check still out: its answer isn't kept.
    let answer
    const slow = spacesClient(() => new Promise((r) => (answer = () => r(LISTED.listSpaces()))))
    const S = await signIn(yes, ME)
    const S2 = await load('src/state/spaceStore.js')
    all.delete(`tracker-spaces-support-${ME}`)
    const waiting = S2.initSpaces(slow, ME)
    await tick()
    S2.resetSpaces({ forgetCache: true })
    answer()
    await waiting
    eq([...all.keys()].filter((k) => k.startsWith('tracker-spaces') && !k.includes(MIRA)), [], 'nothing of the one signed out')
    S.forgetSpacesCacheOf(MIRA)
    eq([...all.keys()].filter((k) => k.startsWith('tracker-spaces')), [], 'nor of one taken off the device')
  } finally {
    delete globalThis.localStorage
  }
})

await check('a tab that hears its session’s answer after another signed the account out keeps nothing of its spaces or groups', async () => {
  const all = device({ [`tracker-backend-session-${ME}`]: 'T' })
  const known = {
    [`tracker-spaces-${ME}`]: { supported: true, personal: null, groups: [{ uri: GROUP }], labelsBySpace: { [GROUP]: 'Crew km' } },
    [`tracker-groups-${ME}`]: { mine: [MIRA], groups: { [MIRA]: { did: MIRA, handle: 'walkers.test', profile: { about: { name: 'Walkers' } } } } },
  }
  let out // what every call waits for (oauth-client-backend.js#_afterCheck)
  const gone = async () => {
    await out
    throw new TypeError('Failed to fetch')
  }
  try {
    for (const capabilities of [{ spaces: false }, { spaces: true, groups: true }]) {
      for (const [k, v] of Object.entries(known)) all.set(k, JSON.stringify(v))
      all.set(`tracker-backend-session-${ME}`, 'T')
      const { S, G, D } = await load({ S: 'src/state/spaceStore.js', G: 'src/state/groupStore.js', D: 'src/state/deletionStore.js' })
      D.pageStartsWith(ME)
      let answer
      out = new Promise((r) => (answer = r))
      const client = { ...spacesClient(gone, gone), capabilities, settled: () => out }
      const waiting = [S.initSpaces(client, ME), G.initGroups(client, ME)]
      await tick()
      eq(S.getSpaceState().labelsBySpace, { [GROUP]: 'Crew km' }, 'drawn meanwhile')
      for (const k of [...all.keys()]) if (k.includes(ME)) all.delete(k) // the other tab's sign-out
      out = null
      answer(true) // the page is leaving, which reads as no answer
      await Promise.all(waiting)
      await tick()
      eq([...all.keys()].filter((k) => k.includes(ME)), [], JSON.stringify(capabilities))
    }
  } finally {
    delete globalThis.localStorage
  }
})

await check('a host’s answer about spaces that lands after another tab signed the account out isn’t kept', async () => {
  const all = device()
  try {
    for (const says of [LISTED.listSpaces, () => json({ error: 'MethodNotImplemented' }, 501)]) {
      all.clear()
      all.set(`tracker-backend-session-${ME}`, 'T')
      const { S, D } = await load({ S: 'src/state/spaceStore.js', D: 'src/state/deletionStore.js' })
      D.pageStartsWith(ME)
      const asked = []
      const waiting = S.initSpaces(spacesClient(() => new Promise((r) => asked.push(() => r(says())))), ME)
      for (let i = 0; i < 50 && !asked.length; i++) await tick()
      all.clear() // the other tab's sign-out
      let over = false
      waiting.then(() => (over = true))
      while (!over) {
        asked.splice(0).forEach((answer) => answer())
        await tick()
      }
      eq([...all.keys()], [], String(says))
    }
  } finally {
    delete globalThis.localStorage
  }
})

await check('a device that last heard spaces don’t work says so again only once it has asked, and groups wait for that', async () => {
  const all = device()
  try {
    for (const now of [true, false]) {
      all.clear()
      all.set(`tracker-spaces-${ME}`, JSON.stringify({ supported: false, personal: null, groups: [], labelsBySpace: {} }))
      const { S, G, V } = await load({ S: 'src/state/spaceStore.js', G: 'src/state/groupStore.js', V: 'src/utils/spacesView.js' })
      let answer
      let out = new Promise((r) => (answer = r)) // the launch's session check, still out
      const client = { ...spacesClient(LISTED.listSpaces), capabilities: { spaces: false, groups: false }, settled: () => out }
      const waiting = [S.initSpaces(client, ME), G.initGroups(client, ME)]
      await tick()
      eq(V.spaceGate(S.getSpaceState()).state, 'checking', 'still out')
      out = null
      client.capabilities = { spaces: now, groups: now }
      answer(true)
      await Promise.all(waiting)
      await tick(20)
      const gate = V.spaceGate(S.getSpaceState())
      eq([gate.state, gate.reason ?? null, G.getGroupState().status === 'off'], now ? ['ready', null, false] : ['off', 'backend', true], `spaces ${now ? 'on' : 'off'} now`)
    }
  } finally {
    delete globalThis.localStorage
  }
})

await check('a launch’s groups are read once its answer is here, and once, whatever the saved one allowed', async () => {
  device()
  const all = { spaces: true, groups: true, groupGrant: true }
  const noGrant = { ...all, groupGrant: false }
  const none = { spaces: true, groups: false }
  try {
    // The first on a device that knows nothing of spaces yet, the rest on what it kept.
    for (const [saved, now] of [[noGrant, all], [noGrant, all], [none, all], [all, all], [all, none]]) {
      const { S, G } = await load({ S: 'src/state/spaceStore.js', G: 'src/state/groupStore.js' })
      let answer
      let out = new Promise((r) => (answer = r)) // the launch's session check, still out
      const asked = []
      const ask = async (what, then) => {
        await out
        if (what.includes('org.atgrp.')) asked.push(what)
        return then()
      }
      const client = { ...spacesClient(LISTED.listSpaces, (space) => ask(space, () => ({ records: [], members: [], partial: false }))), capabilities: saved, settled: () => out }
      const { space } = client.agent.com.atproto
      const list = space.listSpaces
      space.listSpaces = (params) => ask(params.spaceType, () => list(params))
      space.createSpace = (params) => ask(`make ${params.spaceType}`, () => ({ data: {} }))
      const waiting = [S.initSpaces(client, ME), G.initGroups(client, ME)]
      await tick()
      out = null
      client.capabilities = now
      answer(true)
      await Promise.all(waiting)
      await tick(20)
      const how = `${JSON.stringify(saved)} → ${JSON.stringify(now)}`
      eq(asked.filter((w, i) => asked.indexOf(w) !== i), [], `${how}: nothing twice`)
      eq([asked.includes('org.atgrp.members'), G.getGroupState().status !== 'off', G.getGroupState().grant], now.groups ? [true, true, true] : [false, false, true], how)
    }
  } finally {
    delete globalThis.localStorage
  }
})

await check('spaces are off only when the host says it doesn’t know them; anything else leaves what was known', async () => {
  const all = device()
  const NO = {
    'the reference PDS’s AppView': () => json({ error: 'MethodNotImplemented', message: 'Method Not Implemented' }, 501),
    'Bluesky’s': () => json({ error: 'XRPCNotSupported', message: 'XRPCNotSupported' }, 404),
    'a PDS with no AppView': () => json({ error: 'InvalidRequest', message: 'No service configured for com.atproto.space.listSpaces' }, 400),
    'in words': () => json({ message: 'Unknown XRPC method: com.atproto.space.listSpaces' }, 400),
  }
  const UNTOLD = {
    ...NO_ANSWER,
    'a refusal of this request': () => json({ error: 'InvalidRequest', message: 'Invalid limit' }, 400),
    'a grant without them': () => json({ error: 'ScopeMissingError', message: 'Missing required scope' }, 403),
    'a page in its place': () => page('<html>'),
    'a 501 that is a page': () => page('<html><h1>501 Not Implemented</h1></html>', 501),
    'a media type': () => json({ error: 'InvalidRequest', message: 'Unsupported media type' }, 415),
  }
  delete UNTOLD['a method it doesn’t have']
  const said = (sp) => [sp.status, sp.supported, sp.reason]
  const kept = () => JSON.parse(all.get(`tracker-spaces-support-${ME}`) || 'null')?.v ?? null
  let answer
  const client = spacesClient(() => answer())
  const start = async (first) => {
    all.clear()
    answer = first
    const S = await load('src/state/spaceStore.js')
    await S.initSpaces(client, ME)
    return S
  }
  try {
    for (const [who, no] of Object.entries(NO)) {
      eq([said((await start(no)).getSpaceState()), kept()], [['unsupported', false, 'pds'], false], who)
      const S = await start(LISTED.listSpaces)
      answer = no
      await S.refreshSpaces({ force: true })
      eq([said(S.getSpaceState()), kept()], [['unsupported', false, 'pds'], false], `${who}, once it did`)
    }
    for (const [who, untold] of Object.entries(UNTOLD)) {
      eq([said((await start(untold)).getSpaceState()), kept()], [['unsupported', false, null], null], who)
      for (const [was, first] of [['they work', LISTED.listSpaces], ['they don’t', NO['Bluesky’s']]]) {
        const S = await start(first)
        const before = [said(S.getSpaceState()), S.getSpaceState().groups.length, kept()]
        answer = untold
        eq((await S.refreshSpaces({ force: true })).answered, false, who)
        eq([said(S.getSpaceState()), S.getSpaceState().groups.length, kept()], before, `${who}, where ${was}`)
      }
    }
    const S = await start(NO['Bluesky’s'])
    answer = UNTOLD['a page in its place']
    await S.initSpaces(client, MIRA)
    eq(said(S.getSpaceState()), ['unsupported', false, null], 'one host’s no isn’t another account’s')
  } finally {
    delete globalThis.localStorage
  }
})

await check('a group named later shows its name, and one whose name couldn’t be read is asked again', async () => {
  const all = device()
  let name = null
  let failing = false
  let asked = 0
  const client = spacesClient(LISTED.listSpaces, async () => {
    asked++
    await tick(2)
    if (failing) throw new Error('502')
    return { records: name ? [{ collection: 'app.ethogram.folder', value: { name } }] : [], members: [], partial: false }
  })
  const open = async () => {
    const S = await load('src/state/spaceStore.js')
    await S.initSpaces(client, ME)
    return S
  }
  try {
    let S = await open()
    eq([await Promise.all([S.loadSpaceLabel(GROUP), S.loadSpaceLabel(GROUP)]), asked], [[null, null], 1], 'no name yet: one read for every row')
    eq([await S.loadSpaceLabel(GROUP), asked], [null, 1], 'which stands while the app is open')
    S = await open()
    failing = true
    eq(await S.loadSpaceLabel(GROUP), null)
    failing = false
    name = 'Crew km'
    eq(await S.loadSpaceLabel(GROUP), 'Crew km', 'a failure is no answer')
    const before = asked
    S = await open()
    eq([await S.loadSpaceLabel(GROUP), asked], ['Crew km', before], 'a name is kept')
    // A device that kept "no name", as builds before this did.
    all.set(`tracker-spaces-${ME}`, JSON.stringify({ supported: true, personal: null, groups: [], labelsBySpace: { [GROUP]: null } }))
    S = await open()
    eq(await S.loadSpaceLabel(GROUP), 'Crew km')
  } finally {
    delete globalThis.localStorage
  }
})

/* ------------------------------------------------------ people and blocks */

// The hooks run in a small React over a store and an AppView made here, on a
// device that is online (node's navigator doesn't say).
if (typeof navigator !== 'undefined') Object.defineProperty(navigator, 'onLine', { value: true, configurable: true })
// Whom a store follows and blocks (`graph`) is built as the store builds it.
const { graphOf } = await load('src/utils/bskyGraph.js')
const people = (store) => ({ ...store, graph: graphOf(store) })
const HOOKED = {
  react: `${MINI_REACT}\nexport const createContext = () => ({})\nexport const useContext = () => null\n`,
  'state/trackerStore.js': `
    const w = globalThis.__world
    export const useTrackers = () => w.store
    export const getTrackerState = () => w.store
    export const blockedDids = () => w.store.graph.blocks
    export const blueskyHas = () => false
    export const unblockUser = async (did) => { w.store = w.people({ ...w.store, blocks: w.store.blocks.filter((b) => b.value.subject !== did) }) }`,
  'hooks/useAuth.js': `export const useAuth = () => ({ session: { did: '${ME}' } })`,
  'useAuth.js': `export const useAuth = () => ({ session: { did: '${ME}' } })`,
  'supabase.js': 'export const supabase = globalThis.__world.supabase',
}
/** An AppView whose every read is `answer(table, filters)`. */
const appView = (answer) => ({
  from(table) {
    const filters = {}
    const q = new Proxy(
      {},
      {
        get(_, name) {
          if (name === 'then') return (yes, no) => Promise.resolve(answer(table, filters)).then(yes, no)
          return (...args) => ((filters[name] = [...(filters[name] || []), args]), q)
        },
      },
    )
    return q
  },
})
const block = (did) => ({ value: { subject: did } })

await check('a follow that couldn’t be looked up is not known, and is asked again', async () => {
  let failing = true
  globalThis.__world = { store: {}, supabase: appView((table, f) => (f.eq[0][1] === MIRA && failing ? { count: null, error: { message: '503' } } : { count: 1, error: null })) }
  const F = await load('src/services/feedService.js', { 'supabase.js': HOOKED['supabase.js'] })
  eq(await F.loadRelationship(ME, MIRA), { viewerFollowsOwner: true, ownerFollowsViewer: null })
  failing = false
  eq(await F.loadRelationship(ME, MIRA), { viewerFollowsOwner: true, ownerFollowsViewer: true })
})

await check('Home’s friends leave out someone you blocked, though the feed didn’t load again', async () => {
  const world = (globalThis.__world = { store: people({ follows: [block(MIRA), block(SAM)], blocks: [] }), supabase: {}, sync: { online: true } })
  const now = new Date(2026, 9, 19, 9, 41)
  const item = (did) => ({ actorDid: did, actorName: did.slice(-4), name: 'Run', substrate: 'number', createdAt: new Date(2026, 9, 19, 8, 0).toISOString(), date: '2026-10-19' })
  const items = [item(MIRA), item(SAM)]
  world.items = items
  const M = await load({ Home: 'src/hooks/useHomeFriends.js', React: 'react' }, { ...HOOKED, 'useFeed.js': 'export const useFeed = () => ({ items: globalThis.__world.items, loading: false, failed: true, refresh() {} })' })
  const h = M.React.renderHook(() => M.Home.useHomeFriends(now, ME))
  h.render()
  eq(h.result.people.map((p) => p.did).sort(), [MIRA, SAM])
  world.store = people({ ...world.store, blocks: [block(MIRA)] })
  h.render()
  eq(h.result.people.map((p) => p.did), [SAM])
})

await check('Home opened again shows who had checked in at once and reads again behind it, its words as they were', async () => {
  const at = new Date()
  const row = (did, n) => ({ uri: `at://${did}/e/${n}`, did, indexed_at: at.toISOString(), created_at: at.toISOString(), tracker_kind: 'list', entry_date: '' })
  let rows = [row(SAM, 1)]
  let status = 200
  let asked = []
  const answer = (table) => {
    asked.push(table)
    if (table === 'trackerapp_feed_entries' && status !== 200) return { data: null, error: { message: '503' } }
    return { data: table === 'trackerapp_feed_entries' ? rows : [], error: null }
  }
  const store = (over = {}) => people({ status: 'ready', loadedAt: 1, follows: [block(MIRA), block(SAM)], blocks: [], ...over })
  const world = (globalThis.__world = { people, sync: { online: true }, store: store(), supabase: appView(answer) })
  const M = await load({ Home: 'src/hooks/useHomeFriends.js', Use: 'src/hooks/useFeed.js', Feed: 'src/services/feedService.js', React: 'react' }, { ...HOOKED, 'bskyService.js': 'export const getProfiles = async () => new Map()' })
  const open = () => {
    asked = []
    const h = M.React.renderHook(() => M.Home.useHomeFriends(at, ME))
    h.render()
    return h
  }
  const who = (h) => h.result.people.map((p) => p.did)
  const first = open()
  eq([first.result.loading, who(first)], [true, []])
  await tick()
  eq([first.result.loading, who(first), asked.sort()], [false, [SAM], ['trackerapp_block_edges', 'trackerapp_feed_entries']], 'and nothing a strip doesn’t draw')
  rows = [row(MIRA, 2), ...rows]
  const again = open()
  eq(who(again), [SAM], 'at once')
  await tick()
  eq([who(again).sort(), asked], [[MIRA, SAM], ['trackerapp_feed_entries']], 'and read again behind it')
  // That read not coming back keeps them.
  status = 503
  const failing = open()
  await tick()
  eq([who(failing).sort(), failing.result.failed], [[MIRA, SAM], true])
  // Someone blocked, or not followed any more, and a sign-out: none of it.
  for (const over of [{ blocks: [block(MIRA)] }, { follows: [block(SAM)] }]) {
    world.store = store(over)
    eq([who(open()), open().result.loading], [[], true])
    await tick()
  }
  world.store = store()
  eq(who(open()).length, 2, 'still held for these')
  await tick()
  M.Feed.forgetPeople()
  eq(who(open()), [])
  await tick()
  // A quiet day is said again at once; a read that fails then says it failed,
  // and Try again is heard to be reading.
  status = 200
  rows = []
  const quiet = open()
  eq(quiet.result.loading, true)
  await tick()
  eq([quiet.result.loading, quiet.result.failed], [false, false])
  status = 503
  const quietAgain = open()
  eq(quietAgain.result.loading, false)
  await tick()
  eq([quietAgain.result.loading, quietAgain.result.failed], [false, true])
  quietAgain.result.retry()
  eq(quietAgain.result.loading, true)
  await tick()
  // Friends has likes and replies to draw: it never starts from Home's page.
  status = 200
  rows = [row(SAM, 1)]
  await (open(), tick())
  asked = []
  const friends = M.React.renderHook(() => M.Use.useFeed('following'))
  friends.render()
  eq([friends.result.items, friends.result.loading], [[], true])
  await tick()
  eq([friends.result.items.length, asked.includes('trackerapp_like_records')], [1, true])
})

await check('…but only while the last word on who blocked you is two minutes old at most: past that Home waits for it, and names nobody when it can’t be had', async () => {
  const saved = Date.now
  let at = new Date().setHours(12, 0, 0, 0)
  Date.now = () => at
  const row = (did) => ({ uri: `at://${did}/e/1`, did, indexed_at: new Date(at).toISOString(), created_at: new Date(at).toISOString(), tracker_kind: 'list', entry_date: '' })
  const rows = [row(MIRA), row(SAM)]
  let edges = { data: [], error: null }
  const answer = (table) => (table === 'trackerapp_block_edges' ? edges : { data: table === 'trackerapp_feed_entries' ? rows : [], error: null })
  globalThis.__world = { people, sync: { online: true }, store: people({ status: 'ready', loadedAt: 1, follows: [block(MIRA), block(SAM)], blocks: [] }), supabase: appView(answer) }
  try {
    const M = await load({ Home: 'src/hooks/useHomeFriends.js', Kept: 'src/utils/blockMemory.js', React: 'react' }, { ...HOOKED, 'bskyService.js': 'export const getProfiles = async () => new Map()' })
    const open = () => {
      const h = M.React.renderHook(() => M.Home.useHomeFriends(new Date(at), ME))
      h.render()
      return h
    }
    const who = (h) => h.result.people.map((p) => p.did).sort()
    open()
    await tick()
    at += M.Kept.BLOCKS_MS - 1
    eq(who(open()), [MIRA, SAM], 'at once')
    await tick()
    // Sam blocks you, and Home is opened after that.
    at += 2
    let go
    edges = new Promise((yes) => (go = yes))
    const asking = open()
    eq([who(asking), asking.result.loading], [[], true], 'while it is being asked')
    go({ data: [{ did: SAM }], error: null })
    await tick()
    eq([who(asking), asking.result.loading], [[MIRA], false])
    at += M.Kept.BLOCKS_MS
    edges = { data: null, error: { message: '503' } }
    const failing = open()
    await tick()
    eq([who(failing), failing.result.failed], [[], true], 'after it failed')
  } finally {
    Date.now = saved
  }
})

await check('someone you blocked is named as blocked before your own records load, and an unblock takes at once', async () => {
  const world = (globalThis.__world = { people, store: people({ status: 'error', blocks: [] }), supabase: appView(() => ({ data: [{ did: ME, subject_did: MIRA }, { did: SAM, subject_did: ME }], error: null })) })
  const M = await load({ Blocks: 'src/hooks/useChallengeBlocks.js', React: 'react' }, HOOKED)
  const seen = (did) => {
    const h = M.React.renderHook(() => M.Blocks.useBlockedBy(ME, did))
    h.render()
    return h
  }
  const mira = seen(MIRA)
  await tick()
  eq([mira.result.known, mira.result.iBlocked, mira.result.blocked], [true, true, false], 'the AppView says so')
  await M.Blocks.unblockAccount(ME, MIRA)
  eq(seen(MIRA).result.iBlocked, false, 'and is behind once you unblock them')
  const sam = seen(SAM).result
  eq([sam.iBlocked, sam.blocked], [false, true], 'they blocked you')
  // The store's own block counts whatever the AppView has.
  world.store = people({ status: 'ready', loadedAt: 1, blocks: [block(SAM)] })
  eq(seen(SAM).result.iBlocked, true)
  // Every screen's Unblock goes this way, or the AppView's row would stand.
  const screens = fs.readdirSync(path.join(ROOT, 'src/screens'), { recursive: true }).filter((f) => /^(?!.* \d\.).*\.jsx$/.test(f))
  eq(screens.filter((f) => /\bunblockUser\b/.test(fs.readFileSync(path.join(ROOT, 'src/screens', f), 'utf8'))), [])
})

await check('a screen about someone waits until it is known who blocked you, and your own blocks are asked for only until the store has them', async () => {
  const asked = []
  let status = 200
  const answer = (table, f) => {
    if (table !== 'trackerapp_block_edges') return { data: [], error: null }
    const half = f.eq[0][0] === 'subject_did' ? 'incoming' : 'outgoing'
    asked.push(half)
    return status === 200 ? { data: half === 'incoming' ? [{ did: SAM }] : [{ subject_did: MIRA }], error: null } : { data: null, error: { message: '503' } }
  }
  const world = (globalThis.__world = { people, sync: { online: true }, store: people({ status: 'ready', loadedAt: 1, blocks: [] }), supabase: appView(answer) })
  const M = await load({ Blocks: 'src/hooks/useChallengeBlocks.js', Feed: 'src/services/feedService.js', React: 'react' }, HOOKED)
  const open = (did) => {
    const h = M.React.renderHook(() => M.Blocks.useBlockedBy(ME, did))
    h.render()
    return h
  }
  status = 503
  const sam = open(SAM)
  eq([sam.result.known, sam.result.busy], [false, true], 'not yet')
  await tick()
  eq([sam.result.known, sam.result.failed, sam.result.blocked, asked], [false, true, false, ['incoming']], 'no answer is not a no')
  status = 200
  sam.result.retry()
  await tick()
  eq([sam.result.known, sam.result.blocked, asked], [true, true, ['incoming', 'incoming']])
  // Every other surface goes by the same answer, the feeds and threads too.
  eq(open(MIRA).result.known, true)
  await M.Feed.loadGlobalFeed({ viewerDid: ME, localOutgoing: true })
  eq(asked.filter((half) => half === 'incoming').length, 2)
  // The store can't say any more who you block (a load that failed): the
  // AppView's rows count, and until they are here nothing is known.
  world.store = people({ status: 'error', blocks: [] })
  const mira = open(MIRA)
  eq(mira.result.known, false)
  await tick()
  eq([mira.result.known, mira.result.iBlocked, asked.filter((half) => half === 'outgoing').length], [true, true, 1])
  // Signed out of: nobody's answers stay.
  M.Feed.forgetPeople()
  eq(open(SAM).result.known, false)
})

await check('a page about one person never goes by a block read from before the last two minutes, and stays as it is while it is open', async () => {
  const saved = Date.now
  let at = saved()
  let status = 200
  let rows = []
  let hold = null
  let asked = 0
  const answer = async (table) => {
    asked++
    if (hold) await hold.until
    return status === 200 ? { data: rows, error: null } : { data: null, error: { message: '503' } }
  }
  const out = () => {
    hold = {}
    hold.until = new Promise((go) => (hold.go = () => ((hold = null), go())))
    return hold
  }
  globalThis.__world = { people, sync: { online: true }, store: people({ status: 'ready', loadedAt: 1, blocks: [] }), supabase: appView(answer) }
  Date.now = () => at
  const M = await load({ Blocks: 'src/hooks/useChallengeBlocks.js', Kept: 'src/utils/blockMemory.js', React: 'react' }, HOOKED)
  const open = (did) => {
    const h = M.React.renderHook(() => M.Blocks.useBlockedBy(ME, did))
    h.render()
    return h
  }
  try {
    const mira = open(MIRA)
    await tick()
    eq([mira.result.known, asked], [true, 1])
    at += M.Kept.BLOCKS_MS - 1
    eq([open(MIRA).result.known, asked], [true, 1], 'the next page within two minutes, at once')
    // Sam blocks you, and his page is opened an hour on.
    at += 3600_000
    rows = [{ did: SAM }]
    const wait = out()
    const sam = open(SAM)
    eq([sam.result.known, sam.result.blocked, sam.result.busy], [false, false, true], 'an hour-old answer is none')
    mira.render()
    eq(mira.result.known, true, 'the page that was open stays')
    wait.go()
    await tick()
    eq([sam.result.known, sam.result.blocked], [true, true])
    at += 3600_000
    status = 503
    const again = open(MIRA)
    await tick()
    eq([again.result.known, again.result.failed], [false, true], 'nor is it after a read that failed')
    status = 200
    again.result.retry()
    await tick()
    eq([again.result.known, again.result.failed], [true, false])
    // One that took longer than that to come is this page's own answer.
    at += 3600_000
    const slow = out()
    const late = open(MIRA)
    at += M.Kept.BLOCKS_MS + 1
    slow.go()
    await tick()
    eq([late.result.known, late.result.failed], [true, false])
    // A list that only leaves people out goes by the last answer, which is asked again behind it.
    at += 3600_000
    const board = M.React.renderHook(() => M.Blocks.useChallengeBlocks(ME))
    board.render()
    eq([[...board.result.blocked], board.result.known], [[SAM], false])
    await tick()
    eq(board.result.known, true)
  } finally {
    Date.now = saved
  }
})

// The lists that come from the index and name people: what each asks for, and
// whom it has drawn.
const CHALLENGE = { uri: `at://${ME}/app.ethogram.challenge/c`, value: { name: 'Autumn', substrate: 'number', goal: { type: 'reach', aggregation: 'sum', target: 100 }, startDate: '2026-10-01T12:00:00Z', endDate: '2026-12-31T12:00:00Z', template: {} } }
const theirChallenge = (did) => ({ uri: `at://${did}/app.ethogram.challenge/x`, did, handle: '', name: 'Theirs', record: { name: 'Theirs', substrate: 'number' } })
const PEOPLE_LISTS = {
  'a public challenge’s board': {
    hook: (M) => M.Board.useChallengeBoard(CHALLENGE, { myDid: ME }),
    drawn: (r) => r.ranked.map((x) => x.did),
    failed: (r) => r.error === 'failed',
    again: (r) => r.retry(),
  },
  'the leaderboard': { hook: (M) => M.Leaders.useLeaderboard(), drawn: (r) => r.rows.map((x) => x.did), loading: (r) => !r.settled, failed: (r) => r.failed, again: (r) => r.refresh() },
  Discover: { hook: (M) => M.Discover.useFriendsDiscover(true), drawn: (r) => r.items.map((x) => x.did), loading: (r) => r.status === 'loading', failed: (r) => r.status === 'error', again: (r) => r.retry() },
  'Starting soon': { hook: (M) => M.Soon.useChallengeDiscovery({ viewerDid: ME }), drawn: (r) => r.items.map((x) => x.did), failed: (r) => r.failed },
  'You follow them on Bluesky': { hook: (M) => M.Sky.useFriendsBluesky(), drawn: (r) => [...new Set([...(r.offer?.dids || []), ...r.people.map((x) => x.did)])], loading: (r) => !r.offer, failed: (r) => !r.offer },
}

await check('a list of people from the index names nobody until it is known who blocked you, and nobody when that couldn’t be read', async () => {
  const at = new Date().toISOString()
  const tables = {
    trackerapp_challenge_leaderboard: [MIRA, SAM].map((did, i) => ({ participant_did: did, participant_handle: '', total: 20 - i, days_logged: 1, rank_by: 'total' })),
    trackerapp_levels: [MIRA, SAM].map((did) => ({ did, xp: 500 })),
    trackerapp_tracker_discovery: [MIRA, SAM].map((did) => ({ uri: `at://${did}/app.ethogram.number/t`, did, kind: 'number', name: 'Run', created_at: at, record: { name: 'Run' } })),
    trackerapp_tracker_records: [MIRA, SAM].map((did) => ({ did, name: 'Run', uri: `at://${did}/app.ethogram.number/t` })),
    trackerapp_challenge_records: [theirChallenge(MIRA), theirChallenge(SAM)],
  }
  // sql/038's views, which these lists ask first (D-65): with nobody moderated, each is the one it stands beside.
  Object.assign(tables, { trackerapp_challenge_standings: tables.trackerapp_challenge_leaderboard, trackerapp_xp_leaderboard: tables.trackerapp_levels, trackerapp_challenge_discovery: tables.trackerapp_challenge_records })
  let edges = null // the answer about who blocked you
  const answer = (table) => (table === 'trackerapp_block_edges' ? edges : { data: tables[table] || [], count: (tables[table] || []).length, error: null })
  const AWAY = { data: null, error: { message: '503' } }
  for (const [name, list] of Object.entries(PEOPLE_LISTS)) {
    let go
    edges = new Promise((yes) => (go = yes))
    globalThis.__world = { people, sync: { online: true }, store: people({ status: 'ready', loadedAt: 1, follows: [], blocks: [], trackers: [], entriesByTracker: {} }), supabase: appView(answer) }
    const M = await load(
      { Board: 'src/hooks/useChallengeBoard.js', Leaders: 'src/hooks/useLeaderboard.js', Discover: 'src/hooks/useFriendsDiscover.js', Soon: 'src/hooks/useChallengeDiscovery.js', Sky: 'src/hooks/useFriendsBluesky.js', React: 'react' },
      {
        ...HOOKED,
        'state/trackerStore.js': `${HOOKED['state/trackerStore.js']}\nexport const spaceOf = () => null\nexport const entriesFor = () => []\nexport const challengeSelfProgress = () => null`,
        './useGroups.js': 'export const useGroupBoard = () => ({ ranked: [] })',
        'bskyService.js': `export const getProfiles = async (dids) => new Map(dids.map((did) => [did, { did, handle: 'x.test', displayName: 'X' }]))`,
        'useBskyGraph.js': `const read = { follows: ['${MIRA}', '${SAM}'], blocks: [], here: ['${MIRA}', '${SAM}'] }
          export const useBskyGraph = () => ({ status: 'found', read })`,
        'friendsService.js': `export const loadPublicTrackerNames = async () => ({ byDid: new Map([['${MIRA}', ['Run']], ['${SAM}', ['Run']]]), answered: true })`,
      },
    )
    const open = () => {
      const h = M.React.renderHook(() => list.hook(M))
      h.render()
      return h
    }
    const loading = list.loading || ((r) => r.loading)
    const h = open()
    await tick()
    await tick()
    eq([list.drawn(h.result), loading(h.result)], [[], true], `${name}: while that is being asked`)
    go(AWAY)
    await tick()
    await tick()
    eq([list.drawn(h.result), list.failed(h.result)], [[], true], `${name}: after it failed`)
    edges = { data: [{ did: SAM }], error: null }
    const now = list.again ? h : open()
    list.again?.(h.result)
    await tick()
    await tick()
    await tick()
    eq(list.drawn(now.result), [MIRA], `${name}: once it has answered`)
  }
})

await check('someone’s profile: each part lands as it is answered, and nothing of theirs is asked for until the page says', async () => {
  // An index with sql/038: a profile reads its own two views (`profile_trackers`, `profile_entries`),
  // which keep someone a moderator keeps off the feeds (D-65). Without them it asks the feeds' (check-bsky-graph).
  const waits = {}
  const asked = []
  let down = ''
  const held = (name, value) => (asked.push(name), new Promise((go) => (waits[name] = () => go(value))))
  const nameOf = (table, f) => {
    const col = f.eq?.find(([c]) => c === 'did' || c === 'subject_did')?.[0]
    if (table === 'trackerapp_follow_edges') return `${f.select[0][1]?.head ? 'count' : 'list'} ${col === 'did' ? 'following' : 'followers'}${f.in ? ` ${f.in[0][1].length}` : ''}`
    return table.replace('trackerapp_', '')
  }
  const counts = { 'count followers': 212, 'count followers 2': 2, 'count following': 9, 'count following 2': 0 }
  const answer = (table, f) => {
    const name = nameOf(table, f)
    if (table === 'trackerapp_block_edges') return { data: [{ did: SAM }], error: null }
    return held(name, name === down ? { data: null, error: { message: '503' } } : { data: name === 'profile_trackers' ? [{ uri: `at://${MIRA}/t/1` }] : name.startsWith('list') ? [{ did: SAM, subject_did: SAM }] : [], count: counts[name] ?? 0, error: null })
  }
  const world = (globalThis.__world = { people, sync: { online: true }, store: people({ status: 'ready', loadedAt: 1, follows: [], blocks: [block('did:plc:blocked')] }), supabase: appView(answer) })
  world.profiles = () => held('profile', new Map([[MIRA, { did: MIRA, handle: 'mira.test', displayName: 'Mira on Bluesky', description: 'Here.' }]]))
  world.record = () => held('record', { value: { displayName: 'Mira Okafor' } })
  const M = await load(
    { P: 'src/hooks/useUserProfile.js', Feed: 'src/services/feedService.js', React: 'react' },
    { ...HOOKED, 'bskyService.js': 'export const getProfiles = () => globalThis.__world.profiles()', 'friendsService.js': 'export const loadAccountHere = async () => null', 'didResolver.js': 'export const getRecordFromPds = () => globalThis.__world.record()\nexport const resolvePdsEndpoint = async () => ({ pdsEndpoint: null })', 'useAvatarUrl.js': 'export const useAvatarUrl = () => null' },
  )
  await M.Feed.loadBlockExclusion(ME, [], { localOutgoing: true })
  let opts = { actor: { handle: 'mira.test' }, open: false, show: 'trackers' }
  const frames = []
  const h = M.React.renderHook(() => (frames.push(M.P.useUserProfile(MIRA, opts)), frames.at(-1)))
  h.render()
  // The first frame of a page opened by its address: waiting, so no tab and no
  // list can say there is nobody.
  eq(frames[0].waiting, { profile: true, counts: true, feed: true, trackers: true, people: true })
  eq([asked.sort(), h.result.handle, h.result.name], [['profile', 'record'], 'mira.test', 'mira.test'], 'who they are, and no more')
  waits.profile()
  await tick()
  eq([h.result.waiting.profile, h.result.effective.description], [true, ''], 'their own record may say otherwise')
  waits.record()
  await tick()
  eq([h.result.waiting.profile, h.result.name, h.result.effective.description, asked.length], [false, 'Mira Okafor', 'Here.', 2], 'so the head comes whole')
  // The blocks are read, and neither of you is in them.
  opts = { ...opts, open: true }
  h.render()
  await tick()
  eq(asked.slice(2).sort(), ['count followers', 'count followers 2', 'count following', 'count following 2', 'profile_trackers', 'supporters'], 'no activity yet, and no list of people: this tab draws neither')
  down = 'profile_entries'
  waits.profile_trackers()
  await tick()
  eq([asked.slice(8), h.result.waiting.feed], [['profile_entries'], true], 'the next tab’s, once the tiles are answered')
  eq([h.result.waiting.trackers, h.result.publicTrackers.length, h.result.waiting.counts, h.result.countsKnown.followers], [false, 1, true, false], 'the tiles don’t wait for the counts')
  for (const k of Object.keys(waits).filter((n) => /count|supporters/.test(n))) waits[k]()
  await tick()
  eq([h.result.followerCount, h.result.followingCount, h.result.countsKnown, h.result.anyone], [210, 9, { followers: true, following: true }, true], 'less the two either side of a block with you')
  // Someone blocked and let go of again before the new figures are in: the ones
  // on screen are right, and nobody waits for others.
  const was = world.store
  world.store = people({ ...was, blocks: [...was.blocks, block('did:plc:jo')] })
  h.render()
  await tick()
  eq(h.result.waiting.counts, true)
  world.store = was
  h.render()
  await tick()
  for (const k of Object.keys(waits).filter((n) => /count|supporters/.test(n))) waits[k]()
  await tick()
  eq([h.result.waiting.counts, h.result.followerCount], [false, 210])
  // Another tab asks for nothing that was asked for already; back, nothing.
  let n = asked.length
  opts = { ...opts, show: 'check-ins' }
  h.render()
  await tick()
  eq([asked.slice(n), h.result.waiting.feed, h.result.publicTrackers.length], [[], true, 1])
  waits.profile_entries()
  await tick()
  eq([h.result.waiting.feed, h.result.failed, h.result.feed], [false, { counts: false, feed: true, trackers: false, people: false }, []])
  n = asked.length
  down = ''
  h.result.retry()
  await tick()
  eq([asked.slice(n).sort(), h.result.failed.feed, h.result.waiting.feed, h.result.countsKnown.followers], [['profile', 'profile_entries', 'record'], true, true, true], 'Try again asks for what failed, and the head')
  waits.profile_entries()
  await tick()
  eq([h.result.failed.feed, h.result.waiting.feed], [false, false])
  // A list of people is all its page reads beside the head.
  asked.length = 0
  for (const [show, want] of [['followers', ['list followers']], ['following', ['list following']]]) {
    asked.length = 0
    const list = M.React.renderHook(() => M.P.useUserProfile(MIRA, { open: true, show }))
    list.render()
    eq(list.result.waiting.people, true)
    await tick()
    eq(asked.filter((a) => a !== 'profile' && a !== 'record'), want)
    waits[want[0]]()
    await tick()
    eq([list.result.waiting.people, list.result[show === 'followers' ? 'followerDids' : 'followingDids']], [false, [SAM]])
  }
})

await check('a profile whose handle got no answer says so and asks again; an account nobody has is gone', async () => {
  globalThis.__world = { store: {}, supabase: null }
  const saved = globalThis.fetch
  let status = 503
  let asked = 0
  globalThis.fetch = async () => (asked++, status === 200 ? json({ did: MIRA }) : json({ error: 'InvalidRequest', message: 'Unable to resolve handle' }, status))
  try {
    const M = await load({ Who: 'src/hooks/useResolvedDid.js', React: 'react' }, HOOKED)
    const h = M.React.renderHook(() => M.Who.useResolvedActor('mira.test'))
    h.render()
    eq(h.result.status, 'resolving')
    await tick()
    eq(h.result.status, 'failed')
    status = 200
    h.result.retry()
    await tick()
    eq([h.result.status, h.result.did, asked], ['ready', MIRA, 2])
    status = 400
    const nobody = M.React.renderHook(() => M.Who.useResolvedActor('@nobody.test'))
    nobody.render()
    await tick()
    eq(nobody.result.status, 'missing')
    // A record's page and the route that draws it look the handle up each for
    // itself. Where the route's failed, the page's Try again is for both, or
    // the page would wait for the route's address for ever.
    status = 503
    const route = M.React.renderHook(() => M.Who.useResolvedActor('sam.test'))
    route.render()
    await tick()
    eq(route.result.status, 'failed')
    status = 200
    const screen = M.React.renderHook(() => M.Who.useResolvedActor('@Sam.test'))
    screen.render()
    await tick()
    eq([screen.result.did, route.result.did, route.result.status], [MIRA, MIRA, 'ready'], 'the one that failed has it too')
    // The profile page has no lookup of its own, which took every failure as gone.
    const page = fs.readFileSync(path.join(ROOT, 'src/screens/profile/Profile.jsx'), 'utf8')
    if (!/useResolvedActor\(/.test(page) || !/status === 'failed' \? \(\s*<MissingRecord/.test(page)) throw new Error('the profile page doesn’t say a lookup failed')
  } finally {
    globalThis.fetch = saved
  }
})

await check('a handle whose lookup never answers is said not to have loaded, and Try again asks a new one', async () => {
  globalThis.__world = { store: {}, supabase: null }
  const saved = { fetch: globalThis.fetch, setTimeout: globalThis.setTimeout, clearTimeout: globalThis.clearTimeout, now: Date.now }
  const answers = []
  const timers = new Map()
  let at = saved.now()
  globalThis.fetch = () => new Promise((yes) => answers.push((did) => yes(json({ did }))))
  try {
    Date.now = () => at
    const M = await load({ Who: 'src/hooks/useResolvedDid.js', React: 'react' }, HOOKED)
    globalThis.setTimeout = (fn, ms, ...rest) => (ms === M.Who.LOOKUP_MS ? (timers.set(fn, ms), fn) : saved.setTimeout(fn, ms, ...rest))
    globalThis.clearTimeout = (t) => (timers.delete(t) ? undefined : saved.clearTimeout(t))
    const open = (who) => {
      const h = M.React.renderHook(() => M.Who.useResolvedActor(who))
      h.render()
      return h
    }
    const pass = async (ms) => {
      at += ms
      for (const [fn, due] of [...timers]) if (ms >= due) (timers.delete(fn), fn())
      await tick()
    }
    const h = open('mira.test')
    const beside = open('@Mira.test')
    eq([h.result.status, answers.length], ['resolving', 1], 'one question for the page and its route')
    await pass(M.Who.LOOKUP_MS)
    eq([h.result.status, beside.result.status], ['failed', 'failed'])
    h.result.retry()
    await tick()
    eq([h.result.status, answers.length], ['resolving', 2], 'not the one nobody will answer')
    answers[1](MIRA)
    await tick()
    eq([h.result.status, h.result.did, beside.result.status, timers.size], ['ready', MIRA, 'ready', 0])
    // One that comes after all is the answer.
    const slow = open('sam.test')
    await pass(M.Who.LOOKUP_MS)
    eq(slow.result.status, 'failed')
    answers[2](SAM)
    await tick()
    eq([slow.result.status, slow.result.did], ['ready', SAM])
  } finally {
    globalThis.fetch = saved.fetch
    globalThis.setTimeout = saved.setTimeout
    globalThis.clearTimeout = saved.clearTimeout
    Date.now = saved.now
  }
})

/* ------------------------------------------------------ where pictures are read */

const CID = 'bafkreibl4bjx7trp7lhtj7qm2gztcpqueuwvgnws3ddrsf47l3pebdead4'
const blobRef = (cid = CID) => ({ $type: 'blob', ref: { $link: cid }, mimeType: 'image/jpeg', size: 182000 })
const HOSTS = { [ME]: 'https://morel.us-east.host.bsky.network', [MIRA]: 'https://pds.test' }
const getBlobOf = (did, cid = CID) => `${HOSTS[did]}/xrpc/com.atproto.sync.getBlob?did=${encodeURIComponent(did)}&cid=${cid}`

/** Run `fn` with the directory answering `status`, or failing where it is 0; counts what was asked of it. */
async function withDirectory(fn) {
  const saved = globalThis.fetch
  const dir = { status: 200, asked: 0 }
  globalThis.fetch = async (url) => {
    const did = decodeURIComponent(String(url).split('https://plc.directory/')[1] || '')
    if (!HOSTS[did]) throw new Error(`asked ${url}`)
    dir.asked++
    if (!dir.status) throw new TypeError('Failed to fetch')
    return json({ id: did, service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: HOSTS[did] }] }, dir.status)
  }
  try {
    return await fn(dir)
  } finally {
    globalThis.fetch = saved
  }
}

await check('a cover in a list: the small copy Bluesky’s picture host has, then the whole file, then the glyph', async () => {
  await withDirectory(async () => {
    const M = await load({ Cover: 'src/screens/library/Cover.jsx', React: 'react' }, DRAWN)
    const draw = async (props) => {
      const h = M.React.renderHook(() => M.Cover.default(props).props.children)
      h.render()
      await tick()
      return h
    }
    /** Every address it asks for when none of them draws, and what is there at the end. */
    const asks = async (props) => {
      const h = await draw(props)
      const srcs = []
      while (h.result.type === 'img' && srcs.length < 9) {
        srcs.push(h.result.props.src)
        h.result.props.onError()
      }
      return [...srcs, h.result.type]
    }
    const small = `https://cdn.bsky.app/img/feed_thumbnail/plain/${ME}/${CID}`
    eq(await asks({ did: ME, blob: blobRef(), thumbnail: true }), [small, getBlobOf(ME), 'a book'], 'on a host of Bluesky’s')
    eq(await asks({ did: MIRA, blob: blobRef(), thumbnail: true }), [getBlobOf(MIRA), 'a book'], 'on any other, its host alone is asked')
    eq(await asks({ did: ME, blob: blobRef() }), [getBlobOf(ME), small, 'a book'], 'its own sheet has the whole file, or what the list drew')
    eq(await asks({ did: MIRA, blob: blobRef() }), [getBlobOf(MIRA), 'a book'])
    eq(await asks({ url: 'https://images.test/1.jpg', kind: 'film', thumbnail: true }), ['https://images.test/1.jpg', 'a film'], 'an address the record gave is as it is')
    eq(await asks({ thumbnail: true }), ['a book'])
    eq(await asks({ did: ME, blob: blobRef('../../x?y'), thumbnail: true }), [getBlobOf(ME, encodeURIComponent('../../x?y')), 'a book'], 'a name that isn’t a blob’s goes in no address of ours')
    // A cover changed meanwhile is a new address, tried from the start.
    const props = { did: ME, blob: blobRef(), thumbnail: true }
    const h = await draw(props)
    h.result.props.onError()
    props.blob = blobRef('bafkreinew')
    h.render()
    await tick()
    eq(h.result.props.src, small.replace(CID, 'bafkreinew'))
  })
})

await check('a book’s or a film’s form replaces the version it was made from, whatever is read behind it', async () => {
  const G = (globalThis.__sheet = { ran: [] })
  const M = await load(
    { Book: 'src/screens/library/BookSheet.jsx', Film: 'src/screens/library/FilmSheet.jsx', React: 'react' },
    {
      ...DRAWN,
      react: `${DRAWN.react}\nexport const useId = () => 'id'\n`,
      'react/jsx-runtime': `${DRAWN['react/jsx-runtime']}; export const Fragment = 'fragment'`,
      ui: ['Button', 'Checkbox', 'ChipRadioGroup', 'DayPicker', 'Field', 'FieldLabel', 'PrivacyNote', 'ResponsiveSheet', 'StarRating', 'Stepper', 'TextArea'].map((c) => `export const ${c} = '${c}'`).join('\n'),
      'Cover.jsx': "export default 'Cover'; export const didOfUri = () => ''",
      'LibrarySheet.jsx': "export const AccessButton = 'AccessButton', AccessLine = 'AccessLine', CatalogSearch = 'CatalogSearch'",
      'useCatalogSearch.js': 'export const useCatalogSearch = () => ({ results: [] })',
      'useMinute.js': 'const now = new Date(2026, 11, 17, 18, 30); export const useMinute = () => now',
      'useLibrarySheet.js': 'export const useLibrarySheet = () => globalThis.__sheet.sheet',
      'libraryStore.js': 'export const loadLibrary = () => {}',
      'libraryService.js': 'export const uploadCover = async () => null',
      'trackerStore.js': `export const networkAccount = () => ({ did: '${ME}' })`,
    },
  )
  /** The element under `x` that `is` the one. */
  const find = (x, is) => {
    if (!x || typeof x !== 'object') return null
    if (Array.isArray(x)) return x.reduce((hit, c) => hit || find(c, is), null)
    return is(x) ? x : find(x.props?.footer, is) || find(x.props?.children, is)
  }
  const row = (nsid, rkey, cid, value) => ({ uri: `at://${ME}/${nsid}/${rkey}`, cid, value })
  /** Opens a sheet on the first of `held`, reads `newer` behind it, types a review and presses Save; the ops of each press, the first one refused. */
  const saves = async (Sheet, held, newer) => {
    const uri = Object.values(held)[0][0].uri
    const showing = (records) => (G.sheet = { entry: { status: 'ready', records }, online: true, access: {}, needsAccess: false, saving: false, error: '', tracker: null, run: async (ops) => (G.ran.push(ops), G.ran.length > 1) })
    G.ran = []
    showing(held)
    const h = M.React.renderHook(() => Sheet({ open: true, onClose() {}, trackerUri: 'at://t', uri }))
    h.render()
    showing(newer)
    h.render()
    find(h.result, (x) => x.type === 'TextArea').props.onChange({ target: { value: 'Mine' } })
    for (let i = 0; i < 2; i++) {
      find(h.result, (x) => x.type === 'Button' && x.props.children === 'Save').props.onClick()
      await tick()
    }
    return G.ran.map((ops) => ops.map((o) => [o.op, o.swap, o.record.review ?? o.record.text ?? null, o.record.kept]))
  }
  const BOOK = 'buzz.bookhive.book'
  const LOG = 'social.popfeed.feed.log'
  const REVIEW = 'social.popfeed.feed.review'
  const book = (cid, more) => ({ [BOOK]: [row(BOOK, 'a', cid, { title: 'Emma', hiveId: 'bk_a', status: 'buzz.bookhive.defs#finished', ...more })] })
  try {
    eq(
      await saves(M.Book.default, book('b1', { kept: 'old' }), book('b2', { kept: 'new', stars: 9, review: 'Theirs' })),
      [[['put', 'b1', 'Mine', 'old']], [['put', 'b2', 'Mine', 'new']]],
      'the one it was made from, so the host refuses it; then the one read again',
    )
    const film = (log, review, more) => ({
      [LOG]: [row(LOG, 'l', log, { creativeWorkType: 'movie', title: 'Arrival', identifiers: { tmdbId: '329865' }, experiencedOn: '2026-12-10', rating: 8, reviewUri: `at://${ME}/${REVIEW}/r`, kept: log })],
      [REVIEW]: [row(REVIEW, 'r', review, { creativeWorkType: 'movie', title: 'Arrival', rating: 8, logUri: `at://${ME}/${LOG}/l`, kept: review, ...more })],
    })
    eq(
      await saves(M.Film.default, film('l1', 'r1'), film('l2', 'r2', { text: 'Theirs' })),
      [[['put', 'r1', 'Mine', 'r1'], ['put', 'l1', null, 'l1']], [['put', 'r2', 'Mine', 'r2'], ['put', 'l2', null, 'l2']]],
      'a film’s review and its log both',
    )
  } finally {
    delete globalThis.__sheet
  }
})

await check('a face: Bluesky’s 128 px copy up to 44 px, then the one it was given, the other way round above, then the initials', async () => {
  const M = await load({ A: 'src/ui/Avatar.jsx', React: 'react' }, DRAWN)
  const at = (preset, end = '') => `https://cdn.bsky.app/img/${preset}/plain/${ME}/${CID}${end}`
  /** What a face asks for, each address failing in its turn. */
  const faces = (props) => {
    const h = M.React.renderHook(() => M.A.default({ name: 'Mira Okafor', ...props }).props.children)
    const seen = []
    h.render()
    while (h.result[1] && seen.length < 9) {
      seen.push(h.result[1].props.src)
      h.result[1].props.onError()
      h.render()
    }
    eq(h.result[0].props.children, 'MO')
    return seen
  }
  for (const size of [32, 36, 40, 44]) eq(faces({ size, src: at('avatar') }), [at('avatar_thumbnail'), at('avatar')], `${size}`)
  eq(faces({ src: at('avatar', '@jpeg') }), [at('avatar_thumbnail', '@jpeg'), at('avatar', '@jpeg')], 'the size it takes unsaid')
  for (const size of [60, 76]) eq(faces({ size, src: at('avatar') }), [at('avatar'), at('avatar_thumbnail')], `${size}: whole, or what a small face drew`)
  // Your own picture on your host, another AppView's, a file just picked, none.
  for (const src of [getBlobOf(ME), `https://cdn.elsewhere.test/img/avatar/plain/${ME}/${CID}`, 'https://cdn.bsky.app.elsewhere.test/img/avatar/x', 'blob:face']) eq(faces({ size: 32, src }), [src])
  eq(faces({ size: 32, src: null }), [])
})

await check('a picture of your own here: Bluesky’s address where it is the same blob, else your host’s', async () => {
  await withDirectory(async (dir) => {
    const M = await load({ Avatar: 'src/hooks/useAvatarUrl.js', React: 'react' }, DRAWN)
    /** Every address it gave, in order. */
    const gives = async (...args) => {
      const seen = []
      const h = M.React.renderHook(() => {
        const url = M.Avatar.useAvatarUrl(...args)
        if (seen.at(-1) !== url) seen.push(url)
      })
      h.render()
      await tick()
      return seen
    }
    const bluesky = (cid, end = '') => `https://cdn.bsky.app/img/avatar/plain/${ME}/${cid}${end}`
    eq(await gives(ME, blobRef(), bluesky(CID)), [bluesky(CID)], 'imported from there')
    eq(await gives(ME, blobRef(), bluesky(CID, '@jpeg')), [bluesky(CID, '@jpeg')], 'with the format in its address')
    eq(dir.asked, 0, 'and nothing is looked up for it')
    eq(await gives(ME, blobRef(), bluesky('bafkreiolder')), [bluesky('bafkreiolder'), getBlobOf(ME)], 'another picture is the one you chose here')
    eq(await gives(ME, blobRef(), null), [null, getBlobOf(ME)])
    eq(await gives(ME, null, bluesky(CID)), [bluesky(CID)])
  })
})

await check('a picture imported from Bluesky whose address there doesn’t draw: the same one on your host', async () => {
  await withDirectory(async (dir) => {
    const M = await load({ Avatar: 'src/hooks/useAvatarUrl.js', Face: 'src/ui/Avatar.jsx', React: 'react' }, DRAWN)
    const at = (preset) => `https://cdn.bsky.app/img/${preset}/plain/${ME}/${CID}`
    /** Every picture a face of this size asks for, those on Bluesky's picture host failing. */
    const asked = async (size) => {
      const seen = []
      const you = M.React.renderHook(() => M.Avatar.useAvatarUrl(ME, blobRef(), at('avatar')))
      const face = M.React.renderHook((src) => M.Face.default({ name: 'Mira Okafor', size, src }).props.children[1]?.props)
      you.render()
      for (let i = 0; i < 9; i++) {
        await tick()
        face.rerender(you.result)
        const img = face.result
        if (!img || seen.at(-1) === img.src) break
        seen.push(img.src)
        if (img.src.startsWith('https://cdn.bsky.app/')) img.onError()
      }
      return seen
    }
    eq(await asked(40), [at('avatar_thumbnail'), at('avatar'), getBlobOf(ME)], 'small, whole, then your host’s')
    eq(await asked(76), [getBlobOf(ME)], 'the next face doesn’t try it again')
    eq(dir.asked, 1)
  })
})

await check('…but not while a small copy of it draws: no face on the page loses its picture', async () => {
  await withDirectory(async (dir) => {
    const M = await load({ Avatar: 'src/hooks/useAvatarUrl.js', Face: 'src/ui/Avatar.jsx', React: 'react' }, DRAWN)
    const at = (preset) => `https://cdn.bsky.app/img/${preset}/plain/${ME}/${CID}`
    // The sidebar's, drawn; then the connection is lost and You is opened, its whole picture never held.
    const sidebar = M.React.renderHook(() => M.Avatar.useAvatarUrl(ME, blobRef(), at('avatar')))
    sidebar.render()
    const you = M.React.renderHook(() => M.Face.default({ name: 'Mira Okafor', size: 60, src: at('avatar') }).props.children[1]?.props)
    you.render()
    you.result.onError()
    await tick()
    eq(you.result.src, at('avatar_thumbnail'))
    eq(sidebar.result, at('avatar'))
    eq(dir.asked, 0, 'and its host isn’t looked for')
  })
})

await check('where someone’s pictures are: kept once known, asked again after a lookup that failed', async () => {
  await withDirectory(async (dir) => {
    const I = await load('src/utils/images.js')
    const of = () => I.resolveImageUrl(MIRA, { image: blobRef() })
    dir.status = 0
    eq(await Promise.all([of(), of()]), [null, null])
    eq(dir.asked, 1, 'two at once ask once')
    dir.status = 503
    eq(await of(), null)
    dir.status = 200
    eq([await of(), await of()], [getBlobOf(MIRA), getBlobOf(MIRA)])
    eq(dir.asked, 3)
  })
})

/* ------------------------------------------------------- finding people */

const INDEX = 'typeahead.waow.tech'
const BLUESKY = 'public.api.bsky.app'
/** A search over stand-ins for both hosts: `hosts[host](url)` answers; `asked` says who was, in order. */
async function searching(fn) {
  const saved = { fetch: globalThis.fetch, storage: globalThis.localStorage, now: Date.now, setTimeout: globalThis.setTimeout }
  const kept = new Map()
  const net = { asked: [], urls: [], hosts: {}, ahead: 0, hurry: false }
  globalThis.localStorage = { getItem: (k) => kept.get(k) ?? null, setItem: (k, v) => kept.set(k, v), removeItem: (k) => kept.delete(k) }
  Date.now = () => saved.now() + net.ahead
  globalThis.setTimeout = (f, ms, ...a) => saved.setTimeout(f, net.hurry ? Math.min(ms, 5) : ms, ...a)
  globalThis.fetch = async (url, init) => {
    const at = new URL(url)
    net.asked.push(at.host)
    net.urls.push(String(url))
    return net.hosts[at.host](at, init)
  }
  try {
    const S = await load({ Bsky: 'src/services/bskyService.js', View: 'src/utils/appViewService.js' })
    const find = async (q = 'mira', limit) => {
      net.asked = []
      net.urls = []
      const errors = []
      const people = await ends(S.Bsky.searchActorsTypeahead(q, limit, { onError: (e) => errors.push(e?.message || String(e)) }), 'the search')
      return { who: people.map((p) => p.handle), people, asked: net.asked, errors }
    }
    return await fn({ net, find, View: S.View })
  } finally {
    globalThis.fetch = saved.fetch
    globalThis.localStorage = saved.storage
    Date.now = saved.now
    globalThis.setTimeout = saved.setTimeout
  }
}
const actors = (...handles) => () => json({ actors: handles.map((handle) => ({ did: `did:plc:${handle}`, handle, labels: [] })) })
const unreachable = () => Promise.reject(new TypeError('Failed to fetch'))

await check('finding people: the index is asked, by Bluesky’s own method, and Bluesky is not when it has someone', async () => {
  await searching(async ({ net, find }) => {
    net.hosts = { [INDEX]: () => json({ actors: [{ did: 'did:plc:m', handle: 'mira.test', displayName: 'Mira', avatar: 'https://cdn/a.jpg', createdAt: 'x' }, { did: 'did:plc:n', handle: 'n.test' }] }), [BLUESKY]: actors('never') }
    const r = await find(' mira é ')
    eq(r.people, [{ did: 'did:plc:m', handle: 'mira.test', displayName: 'Mira', avatar: 'https://cdn/a.jpg' }, { did: 'did:plc:n', handle: 'n.test', displayName: '', avatar: '' }])
    eq(net.urls, [`https://${INDEX}/xrpc/app.bsky.actor.searchActorsTypeahead?q=mira+%C3%A9&limit=8`])
    eq(r.errors, [])
    eq((await find('  ')).asked, [], 'nothing typed asks nobody')
  })
})

await check('…Bluesky is asked where it fails, and it is left alone for a minute', async () => {
  const FAILS = {
    'a 429': () => json({ error: 'RateLimitExceeded' }, 429),
    'a 503': () => json({ error: 'SearchUnavailable' }, 503),
    'no connection to it': unreachable,
    'a page in place of an answer': () => new Response('<html>', { status: 200 }),
    'an answer of another shape': () => json({ actors: 'x' }),
  }
  for (const [what, fails] of Object.entries(FAILS)) {
    await searching(async ({ net, find }) => {
      net.hosts = { [INDEX]: fails, [BLUESKY]: actors('from.bluesky') }
      let r = await find()
      eq([r.who, r.asked, r.errors], [['from.bluesky'], [INDEX, BLUESKY], []], what)
      net.ahead = 59_000
      eq((await find('miran')).asked, [BLUESKY], `${what}: the next letter`)
      net.hosts[INDEX] = actors('from.index')
      net.ahead = 61_000
      r = await find()
      eq([r.who, r.asked], [['from.index'], [INDEX]], `${what}: a minute on`)
    })
  }
})

await check('…and where it never answers: its request is given up, and the search goes on', async () => {
  await searching(async ({ net, find }) => {
    let gaveUp = false
    net.hurry = true
    net.hosts = {
      [INDEX]: (url, { signal }) =>
        new Promise((_, no) =>
          signal.addEventListener('abort', () => {
            gaveUp = true
            no(signal.reason)
          }),
        ),
      [BLUESKY]: actors('from.bluesky'),
    }
    const r = await find()
    eq([r.who, r.asked, r.errors, gaveUp], [['from.bluesky'], [INDEX, BLUESKY], [], true])
  })
})

await check('…an account the index lacks is looked for on Bluesky, and “nobody” is never “couldn’t search”', async () => {
  await searching(async ({ net, find }) => {
    net.hosts = { [INDEX]: actors(), [BLUESKY]: actors('new.here') }
    const r = await find()
    eq([r.who, r.asked], [['new.here'], [INDEX, BLUESKY]])
    eq((await find()).asked, [INDEX, BLUESKY], 'finding nobody is an answer: it isn’t left alone for it')
    net.hosts[BLUESKY] = actors()
    eq([(await find()).who, (await find()).errors], [[], []], 'neither has them')
    net.hosts[BLUESKY] = unreachable
    eq((await find()).errors, [], 'one of them answered')
    net.hosts[INDEX] = unreachable
    net.hosts[BLUESKY] = () => json({}, 502)
    eq((await find()).errors, ['HTTP 502'], 'neither did')
    eq((await find()).errors, ['HTTP 502'], 'nor while the index is left alone')
  })
})

await check('…an AppView chosen on this device is the only one asked', async () => {
  await searching(async ({ net, find, View }) => {
    net.hosts = { 'view.test': actors('from.view'), [INDEX]: actors('never'), [BLUESKY]: actors('never') }
    View.setAppViewUrl('https://view.test/')
    const r = await find()
    eq([r.who, r.asked], [['from.view'], ['view.test']])
    net.hosts['view.test'] = actors()
    eq((await find()).asked, ['view.test'])
  })
})

await check('signing in: only an answer that says no account has the handle reads so', async () => {
  const saved = globalThis.fetch
  let answer
  globalThis.fetch = async () => answer()
  try {
    const I = await load('src/services/identityService.js')
    const asked = async (a) => {
      answer = a
      return I.resolveSignInIdentity('mira.test').then(
        () => 'found',
        (e) => e.name,
      )
    }
    const NOBODY = {
      'the AppView and the reference PDS': () => json({ error: 'InvalidRequest', message: 'Unable to resolve handle' }, 400),
      'by the lexicon’s name': () => json({ error: 'HandleNotFound', message: 'x' }, 400),
      'with a 404': () => json({ error: 'HandleNotFound', message: 'Handle not found' }, 404),
      'no handle is written so': () => json({ error: 'InvalidRequest', message: 'Error: Params/handle must be a valid handle' }, 400),
    }
    const UNASKED = {
      ...NO_ANSWER,
      'a 403': () => json({ error: 'Forbidden', message: 'Forbidden' }, 403),
      'a firewall’s page': () => page('<html>Unable to resolve handle</html>', 403),
      'a firewall in its words': () => json({ message: 'Handle not found' }, 403),
      'a refusal of something else': () => json({ error: 'InvalidRequest' }, 400),
      'a timeout': () => json({ error: 'RequestTimeout' }, 408),
      'too many requests': () => json({ error: 'RateLimitExceeded' }, 429),
      'an answer with no account in it': () => json({}),
      'a page in its place': () => page('<html>'),
      'an array': () => json(['Unable to resolve handle'], 400),
    }
    for (const [who, a] of Object.entries(NOBODY)) eq(await asked(a), 'IdentityNotFoundError', who)
    for (const [who, a] of Object.entries(UNASKED)) eq(await asked(a), 'IdentityLookupError', who)
  } finally {
    globalThis.fetch = saved
  }
})

/* ------------------------- "Sign out again to discard it.", a double press */

/** The page's clock, in the check's hands: `at(ms)` moves it on. */
function pressClock() {
  let t = 5000
  performance.now = () => t
  return { at: (ms) => void (t += ms), done: () => void delete performance.now }
}

await check('a clock only this device has is discarded by a second press that was read, not by a double one', async () => {
  // Running on a tracker in a space that hasn't loaded, so its session can't be saved.
  device({ [`tracker-cache-v2-${ME}`]: JSON.stringify({ trackers: [], runningTimer: { trackerUri: `at:space/${ME}/app.ethogram.personal/self/${ME}/app.ethogram.time/reading`, startedAt: '2026-10-05T10:00:00.000Z' } }) })
  const client = `
    export const isSignInReturn = () => false
    export class BackendOAuthClient {
      userDid = '${ME}'
      onAccountsChange() {} onDataDeleted() {} onChange() {} refreshAgents() {}
      accounts() { return [] }
      nextAccount() { return null }
      async signOut() { return { next: null } }
    }`
  const down = async () => {
    throw Object.assign(new Error('down'), { status: 503 })
  }
  const clock = pressClock()
  try {
    const { Auth, Store, Toasts } = await load({ Auth: 'src/hooks/useAuth.js', Store: 'src/state/trackerStore.js', Toasts: 'src/state/toastStore.js' }, { 'oauth-client-backend.js': client })
    Store.initTrackers({ com: { atproto: { repo: { listRecords: down, getRecord: down, describeRepo: down }, space: {} } } }, ME, 'me.test')
    const press = async (after) => {
      clock.at(after)
      return (await Auth.signOutEverywhere({ reload: false })).ok
    }
    eq(Store.isLocalClock(), true)
    eq([await press(0), await press(120), await press(400)], [false, false, false], 'a double press, and a hasty third')
    eq([await press(61000), await press(300)], [false, false], 'a minute on it is asked again')
    eq([await press(300), Store.isLocalClock()], [true, false], 'the words were up 0.6 s: out, the clock with it')
  } finally {
    clock.done()
    delete globalThis.localStorage
  }
})

await check('a sign-out, and an account’s data deleted here, let go of who blocked you and of the people Home last showed', async () => {
  const client = `
    export const isSignInReturn = () => false
    export class BackendOAuthClient {
      onAccountsChange() {} onDataDeleted() {} onChange() {} refreshAgents() {}
      accounts() { return [] }
      nextAccount() { return null }
      async signOut() { return { next: null } }
    }`
  const ends = {
    'a sign-out': (M) => M.Auth.signOutEverywhere({ reload: false }),
    'a deletion': (M) => M.Deletion.eraseAccountOnDevice(ME, { client: { userDid: ME, leaveAccount: () => null, eraseAccount: () => true } }),
  }
  globalThis.__world = { supabase: appView(() => ({ data: [{ did: SAM }], error: null })) }
  for (const [what, end] of Object.entries(ends)) {
    device({})
    try {
      const M = await load({ Auth: 'src/hooks/useAuth.js', Deletion: 'src/services/accountDeletionService.js', Feed: 'src/services/feedService.js' }, { 'oauth-client-backend.js': client, 'supabase.js': HOOKED['supabase.js'] })
      await M.Feed.blocks.read('incoming', ME)
      M.Feed.keepFollowing('a page', [{ uri: 'at://x' }])
      const held = () => [[...(M.Feed.blocks.last('incoming', ME) || [])], !!M.Feed.keptFollowing('a page')]
      eq(held(), [[SAM], true], `${what}: held until then`)
      await end(M)
      eq(held(), [[], false], what)
    } finally {
      delete globalThis.localStorage
    }
  }
})

await check('Accounts, Edit: a clock is asked for the same way, and a double press takes one account, out or forgotten', async () => {
  const world = (globalThis.__world = { clocks: [MIRA], out: [], gone: [] })
  const useAuth = `
    const w = globalThis.__world
    export const useAuth = () => ({
      signOutAccount: async (did, o) => {
        if (!o.discardClock && w.clocks.includes(did)) return { ok: false, reason: 'clock' }
        w.out.push(did)
        return { ok: true }
      },
      forgetCosts: async () => ({ unsent: 0, flagged: false }),
      forgetAccount: async (did) => !!w.gone.push(did),
    })`
  const clock = pressClock()
  try {
    const M = await load({ Out: 'src/screens/accounts/useSignOutOther.js', Gone: 'src/screens/accounts/useForget.js', React: 'react' }, { react: MINI_REACT, 'useAuth.js': useAuth })
    const said = []
    const say = (words) => said.push(words)
    const h = M.React.renderHook(() => ({ signOut: M.Out.useSignOutOther(say), forget: M.Gone.useForget(say) }))
    h.render()
    const [mira, sam] = [MIRA, SAM].map((did) => ({ did, handle: `${did.slice(8)}.test` }))
    const press = async (after, what, account) => {
      clock.at(after)
      await h.result[what](account)
      return [world.out.length, world.gone.length]
    }
    eq([await press(0, 'signOut', mira), await press(120, 'signOut', mira), said.length], [[0, 0], [0, 0], 1], 'asked once, a double press or not')
    eq([await press(600, 'signOut', mira), said.at(-1)], [[1, 0], null], 'read, and pressed again')
    world.clocks = []
    eq([await press(120, 'signOut', sam), await press(600, 'signOut', sam)], [[1, 0], [2, 0]], 'the row that came up under the finger')
    eq([await press(120, 'forget', sam), await press(600, 'forget', sam)], [[2, 0], [2, 1]], 'its button is Forget now: the end of a double press on Sign out forgets nobody')
    eq([await press(120, 'signOut', mira), await press(600, 'signOut', mira)], [[2, 1], [3, 1]], 'and the end of one on Forget signs nobody out')
    eq([world.out, world.gone], [[MIRA, SAM, MIRA], [SAM]])
  } finally {
    clock.done()
  }
})

await check('access given in another tab: asking for it learns it is there', async () => {
  const saved = { fetch: globalThis.fetch, window: globalThis.window }
  device()
  globalThis.window = { location: { origin: 'https://app.test', pathname: '/trackers', search: '', href: '' } }
  const NSID = 'buzz.bookhive.book'
  globalThis.fetch = async (url) => {
    if (String(url).endsWith('/oauth/step-up')) return json({ success: true, already: true })
    if (String(url).includes('/oauth/session')) return json({ authenticated: true, did: ME, handle: 'me.test', grants: { repo: true, collections: [NSID] } })
    throw new Error(`unexpected ${url}`)
  }
  try {
    const { BackendOAuthClient } = await load('oauth-client-backend.js')
    const c = new BackendOAuthClient()
    Object.assign(c, { backendUrl: 'https://backend.test', sessionToken: 't', session: { did: ME }, grants: { repo: true, collections: [] } })
    eq(c.hasWriteAccess(NSID), false)
    eq(await c.requestAccess([NSID]), { already: true })
    eq(c.hasWriteAccess(NSID), true)
  } finally {
    Object.assign(globalThis, saved)
    delete globalThis.localStorage
  }
})

/* ------------------------------------------------- your Bluesky profile */

await check('Edit profile: a Bluesky profile that wasn’t read is not “none”, and asked again', async () => {
  let answer = NO_ANSWER['a server error']
  const { H, Sync, Store, React } = await load(
    { H: 'src/hooks/useProfileDraft.js', Sync: 'src/state/syncStore.js', Store: 'src/state/trackerStore.js', React: 'react' },
    { react: HOOKED.react, 'useAuth.js': HOOKED['useAuth.js'], 'useAvatarUrl.js': 'export const useAvatarUrl = () => null' },
  )
  device()
  const profile = () => json({ uri: `at://${ME}/app.bsky.actor.profile/self`, cid: BLOCK, value: { displayName: 'Alex' } })
  const client = agentThrough((url) => (url.searchParams.get('collection') === 'app.bsky.actor.profile' ? answer() : url.pathname.endsWith('getRecord') ? NO_RECORD['the reference PDS']() : json({ records: [] })))
  const form = React.renderHook(() => H.useProfileDraft())
  form.render()
  const said = async () => {
    await tick(60)
    return [form.result.hasBsky, form.result.bskyFailed, form.result.lookingForBsky]
  }
  try {
    Store.initTrackers(client, ME, 'me.test')
    eq(await said(), [false, true, false], 'it didn’t load, which is not that there is none')
    answer = profile
    form.result.lookForBsky()
    eq(await said(), [true, false, false], 'Try again finds it')
    answer = NO_ANSWER['a front server’s page']
    eq(await thrown(() => Store.importBskyProfile()).then((e) => !!e), true, 'nor is importing one that can’t be read “none to import”')
    form.result.lookForBsky()
    eq(await said(), [false, true, false])
    Sync.setSync({ online: false })
    answer = NO_RECORD['the reference PDS']
    eq(await said(), [false, true, false], 'offline, nothing is asked')
    Sync.setSync({ online: true })
    eq(await said(), [false, false, false], 'the connection back, it is asked again: there is none')
    eq(await Store.importBskyProfile(), { ok: false, empty: true })
  } finally {
    form.unmount()
    Store.resetTrackers()
    delete globalThis.localStorage
  }
})

/* --------------------------- your own records, straight from your host */

const own = (collection, rkey, value = {}) => ({ uri: `at://${ME}/${NS}.${collection}/${rkey}`, cid: BLOCK, value })
/**
 * An account's host and our backend, each answering `(nsid, query)` with a
 * Response (the backend's as the proxy words it), and who was asked for what.
 */
async function straight({ host, backend = () => null, session = {} }, fn) {
  const saved = { fetch: globalThis.fetch, window: globalThis.window }
  device({ 'tracker-backend-did': ME, [`tracker-backend-session-${ME}`]: 't1' })
  globalThis.window = { location: { origin: 'https://app.test', pathname: '/', search: '', href: 'https://app.test/' }, history: { replaceState() {} } }
  const w = { asked: [], sent: [], session: { authenticated: true, user: { did: ME, handle: 'me.test' }, pds: HOST, ...session }, host, backend }
  globalThis.fetch = async (url, init = {}) => {
    const u = new URL(url)
    const q = Object.fromEntries(u.searchParams)
    if (u.pathname === '/oauth/session') {
      w.asked.push('session')
      const a = typeof w.session === 'function' ? await w.session(init) : w.session
      return a instanceof Response ? a : json(a)
    }
    const direct = u.pathname.startsWith('/xrpc/')
    const nsid = direct ? u.pathname.slice('/xrpc/'.length) : init.headers['X-XRPC-Method']
    w.asked.push([direct ? 'host' : 'backend', nsid.split('.').pop(), q.collection.slice(NS.length + 1), q.cursor].filter(Boolean).join(' '))
    w.sent.push({ direct, init, q })
    if (direct) return w.host(nsid.split('.').pop(), q, init)
    const res = w.backend(nsid.split('.').pop(), q)
    const body = await res.json()
    return res.ok ? json({ success: true, data: body }) : json({ success: false, error: body.message, code: body.error }, res.status)
  }
  try {
    const M = await load({ Client: 'oauth-client-backend.js', T: 'src/services/trackerService.js', C: 'src/services/connectionService.js', L: 'src/services/libraryService.js', Own: 'src/services/ownRepo.js' })
    const client = new M.Client.BackendOAuthClient()
    client.backendUrl = 'https://backend.test'
    await client.initialize()
    w.asked.length = 0
    return await fn({ ...M, client, agent: client.agent, w, since: () => w.asked.splice(0) })
  } finally {
    Object.assign(globalThis, saved)
    delete globalThis.localStorage
  }
}
/** Rows as a PDS pages them: newest first, the cursor after every page with one in it. */
const paged = (rows, size = 100) => (nsid, q) => {
  const key = (r) => r.uri.split('/').pop()
  const at = `at://${ME}/${q.collection}/`
  const all = rows.filter((r) => r.uri.startsWith(at)).sort((a, b) => (key(a) < key(b) ? 1 : -1))
  if (nsid === 'getRecord') {
    const r = all.find((x) => key(x) === q.rkey)
    return r ? json(r) : json({ error: 'RecordNotFound', message: `Could not locate record: ${at}${q.rkey}` }, 400)
  }
  const page = all.filter((r) => !q.cursor || key(r) < q.cursor).slice(0, size)
  return json({ records: page, ...(page.length ? { cursor: key(page.at(-1)) } : {}) })
}
const never = (who) => () => {
  throw new Error(`${who} was asked`)
}

await check('your own records are read off your own host: a plain question, nothing kept, and the record as you wrote it', async () => {
  const long = { name: 'a\nb', note: 'x'.repeat(9000) }
  const rows = [own('number', 'aaa', long), own('folder', 'bbb', { name: 'Body' }), own('preferences', 'self', { theme: 'dark' }), own('time', 'ccc', {})]
  await straight({ host: paged(rows) }, async ({ agent, T, C, L, w, since }) => {
    eq((await T.loadTrackersOfKind(agent, ME, 'number'))[0].value, long, 'whole: it is written back')
    eq(since(), ['host listRecords number', 'host listRecords number aaa'])
    eq([(await T.loadPreferences(agent, ME)).value, await T.loadRunningTimer(agent, ME)], [{ theme: 'dark' }, null], 'a record, and the host’s word that there is none')
    eq(since(), ['host getRecord preferences', 'host getRecord timer'])
    eq((await C.listForeignRecords(agent, ME, `${NS}.folder`)).records, [{ name: 'Body' }])
    eq((await C.fetchSampleFields(agent, ME, `${NS}.folder`)).count, 1)
    eq((await L.listCollections(agent, ME, [`${NS}.time`]))[`${NS}.time`].records.length, 1)
    ok(since().every((a) => a.startsWith('host ')), 'another app’s records in your repo too')
    for (const { init } of w.sent) eq([init.method, init.headers, init.credentials, init.cache], [undefined, undefined, undefined, 'no-store'])
    w.backend = paged([])
    await thrown(() => agent.ownReads().com.atproto.repo.listRecords({ repo: MIRA, collection: `${NS}.number`, limit: 1 }))
    eq(since(), ['backend listRecords number'], 'only your own repo')
    eq([typeof agent.ownReads().com.atproto.repo.putRecord, agent.ownReads().com.atproto.space], ['undefined', undefined], 'it writes nothing, and a space isn’t there')
  })
})

// What a host says that is neither the page nor "there is no such record".
const NOT_THE_PAGE = {
  'a page of HTML': () => page('<html>'),
  'a server away': () => page('<h1>503</h1>', 503),
  'a repo it doesn’t have': () => json({ error: 'InvalidRequest', message: `Could not find repo: ${ME}` }, 400),
  'too many requests': () => json({ error: 'RateLimitExceeded', message: 'Rate Limit Exceeded' }, 429),
  'a server error': () => json({ error: 'InternalServerError' }, 500),
  'an answer with no records in it': () => json({}),
  'null for its records': () => json({ records: null }),
  'a record it doesn’t have, of a list': () => json({ error: 'RecordNotFound', message: 'Could not locate record' }, 400),
  'another repo’s': () => json({ records: [{ uri: `at://${MIRA}/${NS}.number/zzz`, cid: BLOCK, value: { name: 'Hers' } }] }),
  'another collection’s': () => json({ records: [own('numberx', 'zzz')] }),
  'a row with nothing in it': () => json({ records: [{ uri: `at://${ME}/${NS}.number/zzz`, cid: BLOCK }] }),
  'a cursor that isn’t one': () => json({ records: [], cursor: 7 }),
  'no answer': () => Promise.reject(new TypeError('Failed to fetch')),
  'one that never comes': (nsid, q, { signal }) =>
    new Promise((_, no) => {
      const gone = () => no(new DOMException('aborted', 'AbortError'))
      signal.aborted ? gone() : signal.addEventListener('abort', gone)
    }),
}
/** The ten seconds a host gets to begin, and the thirty for the rest, in five milliseconds and a hundred. */
async function hurried(fn) {
  const real = globalThis.setTimeout
  globalThis.setTimeout = (f, ms, ...a) => real(f, { 10000: 5, 30000: 100 }[ms] ?? ms, ...a)
  try {
    return await fn()
  } finally {
    globalThis.setTimeout = real
  }
}
await check('anything else it says is asked again through the backend, and so is the rest of that load', async () => {
  const rows = [own('number', 'aaa', { name: 'Run' }), own('number', 'bbb', { name: 'Swim' }), own('folder', 'ccc')]
  for (const [what, answer] of Object.entries(NOT_THE_PAGE)) {
    await hurried(() => straight({ host: answer, backend: paged(rows) }, async ({ agent, T, Own, w, since }) => {
      const reads = Own.ownReads(agent)
      eq((await ends(T.loadTrackersOfKind(reads, ME, 'number'), what)).length, 2, `${what}: read whole`)
      eq((await T.loadFolders(reads, ME)).length, 1)
      eq(since(), ['host listRecords number', 'backend listRecords number', 'backend listRecords number aaa', 'backend listRecords folder', 'backend listRecords folder ccc'], `${what}: asked once`)
      w.backend = () => json({ error: 'InternalServerError', message: 'no' }, 500)
      ok(await thrown(() => T.loadFolders(agent, ME)), `${what}, and no answer from the backend either: a failed read, never none`)
      eq(since(), ['host listRecords folder', 'backend listRecords folder'], 'the next load asks the host again')
      // Half way through a list, from where it was.
      w.backend = paged(rows, 1)
      w.host = (nsid, q, init) => (q.cursor ? answer(nsid, q, init) : paged(rows, 1)(nsid, q))
      eq((await ends(T.loadTrackersOfKind(agent, ME, 'number'), what)).map((t) => t.rkey), ['bbb', 'aaa'], `${what}, after the first page`)
      eq(since().filter((a) => a.startsWith('host')).length, 2)
    }))
  }
  for (const [what, answer] of Object.entries({ ...NO_ANSWER, 'another record': () => json(own('preferences', 'other', { theme: 'dark' })), 'one with no value': () => json({ uri: `at://${ME}/${NS}.preferences/self` }) })) {
    await straight({ host: answer, backend: paged([own('preferences', 'self', { theme: 'light' })]) }, async ({ agent, T, since }) => {
      eq((await T.loadPreferences(agent, ME)).value, { theme: 'light' }, `a singleton: ${what}`)
      eq(since(), ['host getRecord preferences', 'backend getRecord preferences'])
    })
  }
})

await check('a page on its way down a slow line is waited for; one that stops half way isn’t, for ever', async () => {
  const rows = [own('number', 'aaa'), own('number', 'bbb')]
  // An answer that begins at once: half of it, and the rest `later`.
  const arriving = (later) => async (nsid, q, { signal }) => {
    const text = await paged(rows)(nsid, q).text()
    const bytes = new TextEncoder().encode(text)
    const body = new ReadableStream({
      async start(line) {
        signal.addEventListener('abort', () => line.error(new DOMException('aborted', 'AbortError')))
        line.enqueue(bytes.slice(0, 20))
        await later
        if (signal.aborted) return
        line.enqueue(bytes.slice(20))
        line.close()
      },
    })
    return new Response(body, { headers: { 'content-type': 'application/json' } })
  }
  for (const [what, host, asked] of [
    ['slow', (...a) => arriving(tick(30))(...a), ['host listRecords number', 'host listRecords number aaa']],
    ['stopped', arriving(new Promise(() => {})), ['host listRecords number', 'backend listRecords number', 'backend listRecords number aaa']],
  ]) {
    await hurried(() => straight({ host, backend: paged(rows) }, async ({ agent, T, since }) => {
      eq((await ends(T.loadTrackersOfKind(agent, ME, 'number'), what)).length, 2, `${what}: read whole`)
      eq(since(), asked, what)
    }))
  }
})

await check('a short page isn’t the end of a list, and one whose cursors go round fails it', async () => {
  const rows = Array.from({ length: 7 }, (_, i) => own('number', `k${i}`))
  await straight({ host: paged(rows, 3), backend: never('the backend') }, async ({ agent, T, w, since }) => {
    eq((await T.loadTrackersOfKind(agent, ME, 'number')).length, 7)
    eq(since().length, 4, 'up to the page with nothing after it')
    w.host = () => json({ records: [own('number', 'k1')], cursor: 'k1' })
    ok(/circle/.test((await thrown(() => ends(T.loadTrackersOfKind(agent, ME, 'number'), 'the circle')))?.message), 'never a list read short')
  })
})

// A repo of entries: number days (a hash), and sessions and notes (TIDs) over
// two years, one of them keyed by the very letter a range starts at.
function manyEntries() {
  const ABC = '234567abcdefghijklmnopqrstuvwxyz'
  let seed = 7
  const next = () => (seed = (seed * 48271) % 2147483647)
  const word = (n) => Array.from({ length: n }, () => ABC[next() % 32]).join('')
  const entry = (rkey, n) => own('entry', rkey, { tracker: `at://${ME}/${NS}.number/water`, date: '2026-10-01', createdAt: '2026-10-01T10:00:00.000Z', n })
  const tid = (days) => {
    let n = BigInt(Math.round((Date.now() - days * 86400000) * 1000)) << 10n
    let s = ''
    for (let i = 0; i < 13; i++, n >>= 5n) s = ABC[Number(n & 31n)] + s
    return s
  }
  const keys = new Set(['v', 'j', 'f', '5'])
  for (let i = 0; i < 1100; i++) keys.add(word(13))
  for (let i = 0; i < 700; i++) keys.add(tid(i * 1.1))
  return [...keys].map(entry)
}
const MANY = manyEntries()
const inOrder = [...MANY].sort((a, b) => (a.uri < b.uri ? 1 : -1)).map((r) => r.value.n)
/** The entries a load gets, and how many questions were out at once. */
async function entriesOff(host, { backend = never('the backend'), session, cuts } = {}) {
  let out = 0
  let most = 0
  const waiting = async (...a) => {
    most = Math.max(most, ++out)
    await tick(1)
    try {
      return await host(...a)
    } finally {
      out--
    }
  }
  return straight({ host: waiting, backend, session }, async ({ agent, T, since, client }) => {
    cuts?.(client)
    const e = await thrown(async () => {
      const by = await ends(T.loadEntriesByTracker(agent, ME), 'the entries', 20_000)
      // All of one day and one stamp, so the order is the one they came in.
      since.got = by[`at://${ME}/${NS}.number/water`].map((r) => r.value.n)
    })
    const asked = since()
    return { got: since.got, e, most, host: asked.filter((a) => a.startsWith('host')).length, backend: asked.filter((a) => a.startsWith('backend')).length }
  })
}

await check('a long list of entries is read in ranges side by side: every one, once, in the order a walk gives', async () => {
  const plain = Math.ceil(MANY.length / 100) + 1
  const r = await entriesOff(paged(MANY))
  ok(JSON.stringify(r.got) === JSON.stringify(inOrder), 'the same rows in the same order')
  ok(r.most > 5 && r.host <= plain + 12, `${r.most} at once, ${r.host} questions for ${plain}`)
  // A page that ends short, with a cursor: the rest is still there.
  const short = await entriesOff(paged(MANY, 37))
  eq([short.got.length, short.most], [inOrder.length, 1], 'a first page that isn’t full is no proof: walked')
  let n = 0
  const later = await entriesOff((...a) => paged(MANY, n++ ? 37 : 100)(...a))
  ok(later.most > 5 && JSON.stringify(later.got) === JSON.stringify(inOrder), 'short pages after the first')
  // A page or less asks for nothing more than it did.
  const few = await entriesOff(paged(MANY.slice(0, 60)))
  eq([few.got.length, few.host, few.most], [60, 2, 1])
  // Through the backend it is one page after another.
  const through = await entriesOff(never('the host'), { backend: paged(MANY), session: { pds: null } })
  eq([through.got.length, through.host, through.backend], [inOrder.length, 0, plain])
})

await check('…and where a host’s cursors aren’t its keys, or any page is in doubt, the list is walked, never read short', async () => {
  const key = (r) => r.uri.split('/').pop()
  const real = paged(MANY)
  const known = new Set(MANY.map(key))
  // Newest made first, as some hosts list; a cursor names a row or a time.
  const made = MANY.map((r, i) => ({ r, at: (i * 7919) % MANY.length })).sort((a, b) => b.at - a.at).map((x) => x.r)
  const byTime = (cursorOf, from) => (nsid, q) => {
    const at = q.cursor ? from(q.cursor) : 0
    const records = made.slice(at, at + 100)
    return json({ records, ...(records.length ? { cursor: cursorOf(at + records.length) } : {}) })
  }
  const changed = (nth, change) => {
    let n = 0
    return (nsid, q) => (++n === nth ? change(real(nsid, q), q) : real(nsid, q))
  }
  const hosts = {
    'a place in the list for a cursor': byTime((i) => `n${i}`, (c) => Number(c.slice(1))),
    'made first, its last key for a cursor': byTime((i) => key(made[i - 1]), (c) => made.findIndex((r) => key(r) === c) + 1),
    'keys, and nothing below one it doesn’t hold': (nsid, q) => (q.cursor && !known.has(q.cursor) ? json({ records: [] }) : real(nsid, q)),
    'keys, and the top of the list for one it doesn’t hold': (nsid, q) => real(nsid, q.cursor && !known.has(q.cursor) ? { ...q, cursor: undefined } : q),
    'keys, and the next row but one for one it doesn’t hold': (nsid, q) => (q.cursor && !known.has(q.cursor) ? paged(MANY.filter((r) => r !== MANY.filter((x) => key(x) < q.cursor).sort((a, b) => (a.uri < b.uri ? 1 : -1))[0]))(nsid, q) : real(nsid, q)),
    'a page out of order': changed(16, async (res) => {
      const d = await res.json()
      return json({ ...d, records: [d.records[1], d.records[0], ...d.records.slice(2)] })
    }),
    'the top of the list again, part way down': changed(16, (_, q) => real('listRecords', { ...q, cursor: undefined })),
    'a cursor that isn’t its last row': changed(15, async (res) => json({ ...(await res.json()), cursor: 'zzz' })),
  }
  const all = JSON.stringify([...inOrder].sort((a, b) => a - b))
  for (const [what, host] of Object.entries(hosts)) {
    const r = await entriesOff(host)
    ok(!r.e, `${what}: ${r.e?.message}`)
    const got = JSON.stringify([...r.got].sort((a, b) => a - b))
    ok(got === all, `${what}: ${r.got.length} of ${MANY.length}, each once`)
  }
  // The host stops answering part way: the backend is asked, from the start.
  for (const what of ['a page of HTML', 'too many requests', 'a repo it doesn’t have', 'no answer', 'one that never comes']) {
    let n = 0
    const r = await hurried(() => entriesOff((...a) => (++n > 5 ? NOT_THE_PAGE[what](...a) : real(...a)), { backend: real }))
    ok(!r.e && JSON.stringify(r.got) === JSON.stringify(inOrder), what)
    eq(r.backend, Math.ceil(MANY.length / 100) + 1, `${what}: a whole walk of its own`)
    const neither = await hurried(() => entriesOff((...a) => (++n > 5 ? NOT_THE_PAGE[what](...a) : real(...a)), { backend: () => json({ error: 'InternalServerError' }, 500) }))
    ok(neither.e && !neither.got, `${what}, nor the backend: a failed read`)
  }
  // Signed out with the ranges out.
  let client
  let n = 0
  const r = await entriesOff((...a) => (++n === 5 ? ((client.userDid = null), real(...a)) : real(...a)), { cuts: (c) => (client = c) })
  ok(/Not authenticated/.test(r.e?.message) && !r.got && n < 15, `signed out: ${r.e?.message}, ${n}`)
})

await check('…and check-ins the same way, cut by each check-in and its age; without the setup they are walked', async () => {
  const day = (back) => new Date(Date.now() - back * 86400000).toISOString().slice(0, 10)
  const rows = ['evening', 'morning', 'mood-sample', 'gone'].flatMap((id) => Array.from({ length: 420 }, (_, i) => own('checkin', `${id}-${day(i)}-1`, { date: day(i), startedAt: `${day(i)}T08:00:00.000Z` })))
  const setup = { value: { checkins: [{ id: 'evening' }, { id: 'morning' }, { id: 'mood-sample' }, {}, null] } }
  const host = paged(rows)
  for (const [what, given, ranged] of [['the setup', async () => setup, true], ['no setup', () => undefined, false], ['none made', async () => null, false], ['one that didn’t read', () => Promise.reject(new Error('down')), false]]) {
    let out = 0
    let most = 0
    await straight({ host: async (...a) => ((most = Math.max(most, ++out)), await tick(1), out--, host(...a)), backend: never('the backend') }, async ({ agent, T }) => {
      const list = await ends(T.loadCheckinRecords(agent, ME, { setup: given() }), what, 20_000)
      eq([list.length, new Set(list.map((r) => r.rkey)).size, list[0].value.date, list.at(-1).value.date, most > 1], [rows.length, rows.length, day(419), day(0), ranged], what)
    })
  }
})

await check('someone else’s tracker: their whole history in ranges, kept for their next one, and never part of it for a figure', async () => {
  const RUN = `at://${MIRA}/${NS}.number/run`
  const READ = `at://${MIRA}/${NS}.number/read`
  const rows = MANY.map((r, i) => ({ ...r, uri: r.uri.replace(ME, MIRA), value: { ...r.value, tracker: i % 3 ? RUN : READ } }))
  const key = (r) => r.uri.split('/').pop()
  const inKeys = (list) => [...list].sort((a, b) => (a.uri < b.uri ? 1 : -1))
  const theirs = (uri) => inKeys(rows).filter((r) => r.value.tracker === uri).map(key)
  const listed = (q, list = rows) => {
    const page = inKeys(list).filter((r) => !q.cursor || key(r) < q.cursor).slice(0, 100)
    return json({ records: page, ...(page.length ? { cursor: key(page.at(-1)) } : {}) })
  }
  const saved = { fetch: globalThis.fetch, now: Date.now }
  let host = listed
  let asked = []
  let out = 0
  let most = 0
  let now = saved.now()
  globalThis.fetch = async (url) => {
    const u = new URL(url)
    if (u.origin === 'https://plc.directory') return json({ id: MIRA, service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: HOST }] })
    const q = Object.fromEntries(u.searchParams)
    eq([u.origin, u.pathname, q.repo, q.collection], [HOST, '/xrpc/com.atproto.repo.listRecords', MIRA, `${NS}.entry`])
    asked.push(q.cursor || '')
    most = Math.max(most, ++out)
    await tick(1)
    out--
    return host(q)
  }
  const fresh = async () => {
    asked = []
    most = 0
    const world = (globalThis.__world = { sync: { online: true }, store: {}, supabase: null })
    const M = await load({ E: 'src/hooks/useRemoteEntries.js', React: 'react' }, { ...HOOKED, 'syncStore.js': 'export const useOnline = () => globalThis.__world.sync.online', 'useSignedOut.js': 'export const useSignedOut = () => false', 'spaceService.js': 'export const readAcrossMembers = async () => ({ records: [] })' })
    const open = (uri, opts) => {
      const frames = []
      const h = M.React.renderHook(() => (frames.push(M.E.useRemoteEntries(MIRA, uri, opts)), frames.at(-1)))
      h.render()
      return Object.assign(h, { frames })
    }
    return { world, open }
  }
  const lands = async (h) => {
    const until = saved.now() + 10_000
    while ((h.result.status === 'loading' || h.result.busy) && saved.now() < until) await tick(5)
    return [h.result.status, h.result.entries.length]
  }
  const plain = Math.ceil(rows.length / 100) + 1
  try {
    Date.now = () => now
    const { world, open } = await fresh()
    const shut = open(RUN, { enabled: false })
    await tick()
    eq([shut.result.status, asked.length], ['idle', 0], 'nothing until the page says so')
    const h = open(RUN)
    eq(h.frames[0].status, 'loading')
    await lands(h)
    eq([h.result.status, JSON.stringify(h.result.entries.map((e) => e.rkey)) === JSON.stringify(theirs(RUN))], ['ready', true], 'every one, once, in order')
    ok(most > 5 && asked.length <= plain + 12, `${most} at once, ${asked.length} questions for ${plain}`)
    // A short history is cut in fewer places: no more questions than it is worth.
    const few = await fresh()
    const some = rows.filter((_, i) => i % 7 === 0)
    host = (q) => listed(q, some)
    eq((await lands(few.open(RUN)))[0], 'ready')
    ok(most > 2 && asked.length <= Math.ceil(some.length / 100) + 6, `${some.length} entries, ${asked.length} questions, ${most} at once`)
    host = listed
    // Another of their trackers, and this one again: there from the first render.
    asked = []
    const other = open(READ)
    await tick()
    eq([other.frames[0].status, JSON.stringify(other.result.entries.map((e) => e.rkey)) === JSON.stringify(theirs(READ)), asked.length], ['ready', true, 0], 'nothing asked within the minute')
    eq([open(`${RUN}x`).result.status, asked.length], ['ready', 0], 'a tracker with no entries has none')
    now += 61_000
    const again = open(RUN)
    eq([again.frames[0].status, again.frames[0].entries === h.result.entries], ['ready', true])
    while (out || asked.length < plain) await tick(5)
    await tick(5)
    ok(again.result.entries === h.result.entries, 'read again behind: nothing new, so nothing drawn again')
    const added = { uri: `at://${MIRA}/${NS}.entry/zzzzzzzzzzzzz`, cid: BLOCK, value: { tracker: RUN, date: '2026-10-02' } }
    now += 61_000
    host = (q) => listed(q, [...rows, added])
    open(RUN)
    const before = theirs(RUN).length
    const late = open(RUN)
    for (let i = 0; i < 400 && late.result.entries.length === before; i++) await tick(5)
    eq([late.result.entries.length, late.result.entries.at(-1).rkey], [before + 1, 'zzzzzzzzzzzzz'], 'and a new one shows')
    // Offline it is what was read; a read that fails behind leaves it.
    now += 61_000
    world.sync = { online: false }
    eq(open(READ).result.status, 'ready')
    world.sync = { online: true }
    host = () => page('<h1>503</h1>', 503)
    const down = open(READ)
    await tick(60)
    eq(await lands(down), ['ready', theirs(READ).length])

    // Nothing was ever read: it says so, and a Try again asks.
    const cold = await fresh()
    const failed = cold.open(RUN)
    eq(await lands(failed), ['failed', 0])
    host = (q) => (asked.length === 9 ? page('<h1>503</h1>', 503) : listed(q))
    asked = []
    failed.result.retry()
    await tick()
    eq(await lands(failed), ['ready', theirs(RUN).length], 'a range that stopped half way: walked a page at a time')
    ok(asked.length > plain, `${asked.length}`)
    // And one whose host stops for good is none of it, never the part that came.
    const half = await fresh()
    host = (q) => (asked.length > 9 ? page('<h1>503</h1>', 503) : listed(q))
    const part = half.open(RUN)
    eq(await lands(part), ['failed', 0])
    eq(part.result.entries, [])
    // An answer with no list in it isn't an empty history.
    const odd = await fresh()
    host = () => json({})
    eq(await lands(odd.open(RUN)), ['failed', 0])
    // A host whose cursors aren't its keys.
    const numbered = await fresh()
    host = (q) => {
      const at = Number((q.cursor || 'n0').slice(1))
      return Number.isInteger(at) ? json({ records: rows.slice(at, at + 100), ...(at + 100 < rows.length ? { cursor: `n${at + 100}` } : {}) }) : json({ records: [] })
    }
    eq([await lands(numbered.open(RUN)), most], [['ready', theirs(RUN).length], 1])
    // One too long to read whole, or that never ends: said, in about the questions a walk of it took.
    const endless = await fresh()
    let n = 0
    host = (q) => {
      const from = q.cursor || 'zzzzzzzzzzzzz'
      const records = Array.from({ length: 100 }, (_, i) => ({ uri: `at://${MIRA}/${NS}.entry/${from.slice(0, 1)}${String(1e12 - ++n * 1000 - i).padStart(12, '0')}`, cid: BLOCK, value: { tracker: RUN, date: '2026-10-01' } }))
      return json({ records, cursor: key(records.at(-1)) })
    }
    eq(await lands(endless.open(RUN)), ['partial', 0])
    ok(asked.length <= 125, `${asked.length} questions`)
  } finally {
    globalThis.fetch = saved.fetch
    Date.now = saved.now
  }
})

await check('the address of your host is this session’s answer’s, and only ever that', async () => {
  const at = (session) => straight({ host: paged([]), backend: paged([]), session }, async ({ client, agent, T, since }) => {
    await T.loadFolders(agent, ME)
    ok(!/pds\.test|"pds"/.test(localStorage.getItem(`tracker-backend-profile-${ME}`)), 'never kept on the device')
    return [client.pds, since()[0].split(' ')[0]]
  })
  eq(await at({}), [HOST, 'host'])
  eq(await at({ pds: `${HOST}/` }), [HOST, 'host'])
  eq(await at({ pds: 'http://127.0.0.1:2583' }), ['http://127.0.0.1:2583', 'host'], 'one on this machine')
  for (const pds of [undefined, null, '', 'pds.test', 'http://pds.test', 'javascript:alert(1)', 7, { url: HOST }]) eq(await at({ pds }), [null, 'backend'], `${JSON.stringify(pds)}: through the backend`)
  eq(await at({ oauthSessionMissing: true }), [null, 'backend'], 'the sign-in behind it is gone')
  // Launched with no answer, the saved session stands and its host isn't known.
  await straight({ host: paged([]), backend: paged([]), session: {} }, async ({ Client, w, since }) => {
    w.session = () => json({ error: 'down' }, 503)
    const c = new Client.BackendOAuthClient()
    c.backendUrl = 'https://backend.test'
    await c.initialize()
    eq([c.offline, c.pds, c.agent.ownReads() === c.agent], [true, null, true])
    since()
    w.session = { authenticated: true, user: { did: ME }, pds: HOST }
    await c.agent.com.atproto.repo.listRecords({ repo: ME, collection: `${NS}.folder` })
    await tick()
    eq([c.offline, c.pds, since()], [false, HOST, ['backend listRecords folder', 'session']], 'a call that goes through still ends that, and the answer names it')
  })
})

await check('the sign-in behind a session missing for a moment: once a call goes through, its host and what it may do are asked for again', async () => {
  const good = { authenticated: true, user: { did: ME, handle: 'me.test' }, pds: HOST, capabilities: { groups: true, groupGrant: true } }
  await straight({ host: paged([]), backend: paged([]), session: good }, async ({ client, agent, T, w, since }) => {
    w.session = { ...good, oauthSessionMissing: true, pds: null, capabilities: { groups: true, groupGrant: false } }
    eq([await agent.ownReads().sessionStands(), client.signInReason, client.pds], [false, 'reauth', null])
    w.session = good
    since()
    await T.loadFolders(agent, ME)
    await tick()
    eq([client.signInReason, client.pds, client.capabilities.groupGrant, since()], [null, HOST, true, ['backend listRecords folder', 'session']])
    await T.loadFolders(agent, ME)
    eq(since(), ['host listRecords folder'])
  })
})

await check('a load asks whether the session stands: refused, moved or replaced by a sign-in at another host, it doesn’t; no answer isn’t a refusal', async () => {
  const good = { authenticated: true, user: { did: ME, handle: 'me.test' }, pds: HOST }
  const refusal = (code) => () => json({ success: false, authenticated: false, error: 'no', code }, 401)
  const asked = (session, before = () => {}) => straight({ host: paged([]), backend: paged([]) }, async ({ client, agent, w, since }) => {
    const reads = agent.ownReads()
    w.session = session
    before(client, w)
    const stands = await ends(reads.sessionStands(), 'the question')
    ok(client.signInReason ? !client.pds && agent.ownReads() === agent : stands === (client.pds === HOST || w.session.pds === null), 'refused, its host goes with it')
    return [stands, since().length, client.signInReason]
  })
  eq(await asked(good), [true, 1, null], 'asked once')
  eq(await asked({ ...good, pds: null }), [true, 1, null], 'an answer that doesn’t name the host says nothing against it')
  eq(await asked({ ...good, pds: 'https://moved.test' }), [false, 1, null], 'the account’s records are somewhere else now')
  eq(await asked({ ...good, oauthSessionMissing: true }), [false, 1, 'reauth'])
  eq(await asked(refusal('FRONTEND_SESSION_INVALID')), [false, 1, 'expired'])
  for (const [what, answer] of Object.entries({ 'a server error': () => json({}, 500), 'too many': () => json({ authenticated: false }, 429), 'a page': () => page('<html>'), 'no network': () => Promise.reject(new TypeError('Failed to fetch')) })) eq(await asked(answer), [true, 1, null], what)
  // Another tab signed in to this account again: the new session is asked about.
  const newer = (next) => asked((init) => (init.headers.Authorization === 'Bearer t1' ? refusal('FRONTEND_SESSION_INVALID')() : next()), () => localStorage.setItem(`tracker-backend-session-${ME}`, 't2'))
  eq(await newer(() => json(good)), [true, 2, null])
  eq(await newer(() => json({ ...good, pds: 'https://moved.test' })), [false, 2, null])
  eq(await newer(() => json({ ...good, pds: null })), [false, 2, null])
  eq(await newer(() => json({}, 500)), [false, 2, null], 'not heard of: what was read isn’t known to be its')
  // Deleted elsewhere: the handler has cleared the device before the load hears.
  const told = []
  eq(await asked(refusal('DATA_DELETED'), (client) => client.onDataDeleted(async (did) => (told.push(did), client.eraseAccount(did)))), [false, 1, null])
  eq(told, [ME])
})

await check('the same answer again draws nothing; a grant that is short stays said; one that comes after a sign-out puts nothing back', async () => {
  await straight({ host: paged([]), backend: paged([]) }, async ({ client, agent, w }) => {
    let told = 0
    client.onChange(() => told++)
    client.onAccountsChange(() => told++)
    const { session } = client
    eq([await agent.ownReads().sessionStands(), told, client.session === session], [true, 0, true])
    w.session = { ...w.session, user: { did: ME, handle: 'new.test' } }
    await agent.ownReads().sessionStands()
    eq([told > 0, client.session.handle, client.accounts()[0].handle], [true, 'new.test', 'new.test'], 'a new name does')
    // A write was refused for a collection the sign-in came before.
    w.session = { ...w.session, grants: { collections: [], missingAppCollections: [`${NS}.checkin`] } }
    client._setSignIn('scope')
    eq([await agent.ownReads().sessionStands(), client.signInReason], [true, 'scope'])
    w.session = { ...w.session, grants: { collections: [], missingAppCollections: [] } }
    eq([await agent.ownReads().sessionStands(), client.signInReason], [true, null], 'given since')
  })
  await straight({ host: paged([]), backend: paged([]) }, async ({ client, agent, w }) => {
    let answer
    const reads = agent.ownReads()
    const good = w.session
    w.session = () => new Promise((yes) => (answer = () => yes(json(good))))
    const asking = reads.sessionStands()
    await tick()
    client.eraseAccount(ME)
    answer()
    eq(await asking, false)
    eq([client.session, client.pds, localStorage.getItem(`tracker-backend-profile-${ME}`), client.accounts()], [null, null, null, []])
    ok(/Not authenticated/.test((await thrown(() => reads.com.atproto.repo.listRecords({ repo: ME, collection: `${NS}.folder` })))?.message), 'and a list half read isn’t read on')
  })
})

/* ------------------------------- leaving with a change only the page has */

const CLIENT = `
export const isSignInReturn = () => false
export class BackendOAuthClient {
  constructor() { Object.assign(this, globalThis.__client) }
  onAccountsChange() {} onDataDeleted() {} onChange() {} refreshAgents() {}
  accounts() { return [{ did: this.userDid, active: true, signedIn: true }] }
  nextAccount() { return null }
  async initialize() { return { authenticated: true, session: { did: this.userDid } } }
  async signOut() { this.left.push('signed out'); return { next: null } }
  async switchTo(did) { this.left.push(did); return { ok: true } }
  signIn(handle) { this.left.push('to sign in as ' + handle) }
  async requestAccess() { this.left.push('to give access'); return { redirecting: true } }
}`
/** The app signed in as ME in a browser with no database, one drink logged. */
async function unstoredLog() {
  device()
  const saw = { left: [], said: [], puts: 0, down: true }
  const gone = () => {
    throw Object.assign(new Error('down'), { status: 503 })
  }
  const water = { uri: `at://${ME}/app.ethogram.number/water`, cid: 'c', value: { $type: 'app.ethogram.number', name: 'Water', inputMethod: 'counter', visibility: 'public', createdAt: '2026-10-01T10:00:00.000Z' } }
  const repo = {
    listRecords: async ({ collection }) => ({ data: { records: collection === 'app.ethogram.number' ? [water] : [] } }),
    getRecord: async () => {
      throw Object.assign(new Error('Could not locate record'), { status: 400, code: 'RecordNotFound' })
    },
    describeRepo: async () => ({ data: { collections: [] } }),
    putRecord: async () => (saw.down ? gone() : ((saw.puts += 1), { data: {} })),
    deleteRecord: async () => (saw.down ? gone() : { data: {} }),
  }
  globalThis.__client = { userDid: ME, left: saw.left, said: saw.said }
  // The browser's own question, asked by whoever listens for the page closing.
  const closing = new Set()
  globalThis.window = { addEventListener: (type, fn) => type === 'beforeunload' && closing.add(fn), removeEventListener: () => {}, location: { search: '' } }
  globalThis.document = { addEventListener: () => {}, removeEventListener: () => {}, visibilityState: 'visible' }
  saw.asksToClose = () => {
    const e = { preventDefault: () => (e.asked = true), asked: false }
    closing.forEach((fn) => fn(e))
    return e.asked
  }
  const app = await load({ Auth: 'src/hooks/useAuth.js', Store: 'src/state/trackerStore.js', Sync: 'src/state/syncStore.js', Overlays: 'src/app/overlays.js', Ui: 'src/state/uiStore.js' }, {
    'oauth-client-backend.js': CLIENT,
    'toastStore.js': 'export const pushToast = (message) => globalThis.__client.said.push(message); export const dismissToast = () => {}; export const toastShowing = () => false',
  })
  app.Ui.setLeaveHandler(app.Overlays.leaveHandler) // as the root does
  await app.Auth.startAuth()
  app.Store.initTrackers({ com: { atproto: { repo, space: {} } } }, ME, 'me.test')
  for (let i = 0; i < 200 && app.Store.getTrackerState().status !== 'ready'; i++) await tick()
  await app.Store.logNumber(app.Store.getTrackerState().trackers[0], 3)
  return { ...app, saw }
}
const nothingLeft = () => {
  delete globalThis.localStorage
  delete globalThis.__client
  delete globalThis.window
  delete globalThis.document
}

await check('leaving an account: a change the browser wouldn’t store is sent first', async () => {
  for (const leave of [(a) => a.signOutEverywhere({ reload: false }), (a) => a.switchAccount(MIRA, { reload: false })]) {
    const { Auth, saw } = await unstoredLog()
    try {
      saw.down = false
      eq([(await leave(Auth)).ok, saw.puts > 0, saw.left.length], [true, true, 1])
    } finally {
      nothingLeft()
    }
  }
})

await check('…and what the question says isn’t said beside it', async () => {
  const { Auth, Store, saw } = await unstoredLog()
  try {
    eq(await Auth.unkeptChanges(), 1)
    await Store.flush()
    await tick(20)
    eq(saw.said, [], 'nor by a later pass')
    await Store.logNumber(Store.getTrackerState().trackers[0], 4)
    await Store.flush()
    await tick(20)
    eq(saw.said, ['Couldn’t queue an offline change.'], 'another change is')
  } finally {
    nothingLeft()
  }
})

await check('…and when it can’t be, nobody leaves before they were told it is lost', async () => {
  const { Auth, Store, saw } = await unstoredLog()
  try {
    eq(await Auth.changesLeft(), { pending: 1, unkept: 1 })
    eq(await Auth.switchAccount(MIRA, { reload: false }), { ok: false, reason: 'pending', pending: 1, unkept: 1 }, 'a switch')
    eq(await Auth.signOutEverywhere({ reload: false }), { ok: false, reason: 'unkept', unkept: 1 }, 'a sign-out')
    eq([saw.left, Object.values(Store.getTrackerState().entriesByTracker).flat().length], [[], 1], 'still here, the drink with it')
    eq((await Auth.signOutEverywhere({ reload: false, unkept: 1 })).ok, true, 'and told, they may')
    eq(saw.left, ['signed out'])
  } finally {
    nothingLeft()
  }
})

// Off to another site and back: signing in again, write access, Stripe (whose
// two forms go on mayLeave's word, hooks/useSupportInfo.js).
const TRIPS = {
  'signing in again': (a) => a.login('me.test'),
  'write access': (a) => a.requestAccess(['fm.teal.alpha.feed.play']),
  Stripe: async (a) => (await a.mayLeave()) && globalThis.__client.left.push('to Stripe'),
}

await check('a trip to another site: a change the browser wouldn’t store is sent first', async () => {
  for (const [what, go] of Object.entries(TRIPS)) {
    const { Auth, Overlays, saw } = await unstoredLog()
    try {
      saw.down = false
      await go(Auth)
      eq([saw.puts > 0, saw.left.length, Overlays.getOverlays().open.length, saw.asksToClose()], [true, 1, 0, false], what)
    } finally {
      nothingLeft()
    }
  }
})

await check('…and when it can’t be, the person is asked, and may stay', async () => {
  for (const [what, go] of Object.entries(TRIPS)) {
    const { Auth, Overlays, Ui, saw } = await unstoredLog()
    const asked = async () => {
      for (let i = 0; i < 200 && !Overlays.getOverlays().open.length; i++) await tick()
      const [o] = Overlays.getOverlays().open
      eq([o?.kind, o?.payload.unkept], ['leave', 1], `${what}: asked`)
      Overlays.closeOverlay(o.id)
      return o.payload.answer
    }
    try {
      let trip = go(Auth)
      const twice = go(Auth)
      ;(await asked())(false)
      await Promise.all([trip, twice])
      eq([saw.left, Overlays.getOverlays().open.length, saw.asksToClose()], [[], 0, true], `${what}: stayed, asked once for a double press`)
      Ui.setLeaveHandler(null)
      await go(Auth)
      eq(saw.left, [], `${what}: nobody to ask, and it stays`)
      Ui.setLeaveHandler(Overlays.leaveHandler)
      trip = go(Auth)
      ;(await asked())(true)
      await trip
      eq([saw.left.length, saw.asksToClose()], [1, false], `${what}: left, and the browser doesn’t ask again`)
    } finally {
      nothingLeft()
    }
  }
})

await check('closing the tab: the browser asks only while a change is kept nowhere else', async () => {
  const { Auth, Store, saw } = await unstoredLog()
  try {
    eq(saw.asksToClose(), true, 'not stored, and not sent')
    saw.down = false
    await Store.flush()
    eq([saw.puts > 0, saw.asksToClose()], [true, false], 'sent')
    const at = saw.left.length
    Auth.login('me.test')
    eq(saw.left.length, at + 1, 'with nothing to lose a sign-in starts at once')
    saw.down = true
    await Store.logNumber(Store.getTrackerState().trackers[0], 4)
    eq(saw.asksToClose(), true, 'another')
    eq((await Auth.signOutEverywhere({ reload: false, unkept: 1 })).ok, true)
    eq(saw.asksToClose(), false, 'a sign-out that said it is lost is not asked about again')
  } finally {
    nothingLeft()
  }
})

/* ---------------------------------------------------------------- result */

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
