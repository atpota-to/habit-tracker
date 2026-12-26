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
 *
 *   node scripts/check-services.mjs     → exits 0, prints a line per check
 */
import Module, { createRequire } from 'node:module'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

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
 * Bundle `rel` with esbuild and import it, a fresh copy each time. `stubs`
 * maps a path suffix ("services/feedService.js", "react") to a module's source.
 */
async function load(rel, stubs = {}) {
  if (!esbuild) throw new Error('esbuild is not installed (npm install)')
  const out = await esbuild.build({
    entryPoints: [path.join(ROOT, rel)],
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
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

/** The backend's functions log each refusal; these are asked for. */
async function quietly(fn) {
  const saved = { log: console.log, warn: console.warn, error: console.error }
  for (const k of Object.keys(saved)) console[k] = () => {}
  try {
    return await fn()
  } finally {
    Object.assign(console, saved)
  }
}

const ME = 'did:plc:me'
const HOST = 'https://pds.test'
const json = (body, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } })
const page = (body, status = 200, type = 'text/html') => new Response(body, { status, headers: { 'content-type': type } })

/**
 * An agent whose calls go through the real api/oauth/proxy.js to a stand-in
 * host: `host(url, init)` answers with a Response. A refusal is thrown as
 * oauth-client-backend.js#_failure words it.
 */
function agentThrough(host) {
  const session = { did: ME, fetchHandler: async (p, init) => host(new URL(p, HOST), init) }
  const proxy = loadBackend('backend/api/oauth/proxy.js', {
    '../../lib/oauth-client': { restoreSession: async () => session, grantedScope: async () => null, forgetGrant() {}, evictSession() {} },
    '../../lib/oauth-storage': { frontendSessionStore: { validateWithDetails: async () => ({ userDid: ME }) } },
    '@atproto/identity': { IdResolver: class {} },
  })
  const call = (method, nsid) => async (params) => {
    const answer = { status: 200, body: null }
    const res = {
      setHeader() {},
      status: (c) => ((answer.status = c), res),
      json: (b) => ((answer.body = JSON.parse(JSON.stringify(b))), res),
      end: () => res,
    }
    const query = method === 'GET' ? Object.fromEntries(Object.entries(params).filter(([, v]) => v != null).map(([k, v]) => [k, String(v)])) : {}
    await quietly(() => proxy({ method, headers: { authorization: 'Bearer t', 'x-xrpc-method': nsid }, query, body: method === 'POST' ? params : undefined }, res))
    if (answer.status >= 400 || answer.body?.success === false) throw Object.assign(new Error(answer.body?.error || 'failed'), { status: answer.status, code: answer.body?.code })
    return { data: answer.body.data }
  }
  return {
    com: {
      atproto: {
        repo: { getRecord: call('GET', 'com.atproto.repo.getRecord'), listRecords: call('GET', 'com.atproto.repo.listRecords'), putRecord: call('POST', 'com.atproto.repo.putRecord') },
        space: { getRecord: call('GET', 'com.atproto.space.getRecord'), listRecords: call('GET', 'com.atproto.space.listRecords'), deleteRecord: call('POST', 'com.atproto.space.deleteRecord') },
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
  const held = await svc.loadPreferences(agentThrough(() => json({ uri: `at://${ME}/to.atpota.tracker.preferences/self`, cid: 'bafyreib2rxk3rybk3aobmv5cjuql3bm2twh4jo5uxgf5kpqcsgz7soitae', value: { theme: 'dark' } })), ME)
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
  } finally {
    globalThis.fetch = saved
  }
})

/* ---------------------------------------------------------------- result */

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
