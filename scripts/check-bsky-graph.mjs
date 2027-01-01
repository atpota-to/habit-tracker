#!/usr/bin/env node
/**
 * check-bsky-graph: your Bluesky follows and blocks, counted here live (D-36).
 *
 *   - utils/bskyGraph.js: who you follow and block over both sources, the
 *     exceptions, a block over a follow wherever each came from, who is known
 *     to be here, when a list may be read as the whole of it, the words;
 *   - the same rules on the server: jetstream-consumer/src/collections.js
 *     #graphCols reads the preferences as graphSettings does, and the lexicon
 *     has what graphRecord writes;
 *   - state/trackerStore.js bundled over a fake PDS and AppView: turning it
 *     on, following and blocking and undoing each, what is written (never an
 *     app.bsky record), a read that fails, another account;
 *   - services/feedService.js over a fake AppView: the edge views, the tables
 *     where sql/032 isn't applied, long lists in several reads, a page filled
 *     past the people left out; a page asked for beside the blocks and never
 *     given back without them, pages that meet at one moment, what a page asks
 *     for; utils/blockMemory.js, what it keeps and for how long;
 *   - only XP, the export and Delete account read the store's own `follows`
 *     and `blocks`: every screen reads `graph`.
 *
 *   node scripts/check-bsky-graph.mjs     → exits 0, prints a line per check
 */
import { readFileSync, readdirSync } from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import * as B from '../src/utils/bskyGraph.js'
import { graphCols } from '../jetstream-consumer/src/collections.js'
import { BLOCKS_MS, blockMemory } from '../src/utils/blockMemory.js'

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
    console.log(`FAIL  ${name}\n      ${e.stack?.split('\n').slice(0, 3).join('\n      ') || e}`)
  }
}
const eq = (a, b, what = '') => {
  const x = JSON.stringify(a)
  const y = JSON.stringify(b)
  if (x !== y) throw new Error(`${what ? `${what}: ` : ''}got ${x}, want ${y}`)
}
const ok = (v, what) => {
  if (!v) throw new Error(what || 'expected true')
}

const [ME, MIRA, JO, KIM, FAR, RUDE] = ['me', 'mira', 'jo', 'kim', 'far', 'rude'].map((n) => `did:plc:${n}`)
const rec = (did) => ({ value: { subject: did } })
const on = (more = {}) => B.graphSettings({ bskyGraph: { follows: true, blocks: true, ...more } })
const names = (list) => [...list].map((d) => d.slice(8)).sort().join(' ')

/* ------------------------------------------------------------------ the model */

await check('nothing chosen: your own records are the whole of it', () => {
  const g = B.graphOf({ follows: [rec(MIRA), rec(MIRA), rec('nobody'), null], blocks: [rec(RUDE)], held: { follows: [JO], blocks: [KIM], here: [JO, KIM] } })
  eq([g.follows, g.blocks, names(g.allFollows), names(g.allBlocks)], [[MIRA], [RUDE], 'mira', 'rude'])
  eq(B.graphSettings(null), { follows: false, blocks: false, unfollowed: [], unblocked: [], asked: false })
  eq(B.graphSettings({ bskyGraph: [] }).asked, false, 'a list is no answer')
  eq(B.graphSettings({ bskyGraph: { follows: 1, blocks: 'true' } }), { follows: false, blocks: false, unfollowed: [], unblocked: [], asked: true }, 'only true is on')
})

await check('both sources: lists of those who are here, sets of everyone', () => {
  const g = B.graphOf({ follows: [rec(KIM)], blocks: [], settings: on(), held: { follows: [MIRA, FAR, KIM], blocks: [RUDE], here: [MIRA, KIM] } })
  eq(g.follows, [KIM, MIRA], 'your own first, each once')
  eq([names(g.allFollows), g.blocks, names(g.allBlocks)], ['far kim mira', [], 'rude'], 'and a question about one person knows them all')
  eq(B.graphOf({ settings: on(), held: { follows: [MIRA], blocks: null, here: null } }).follows, [], 'nobody is claimed to be here before the AppView says so')
  eq(B.blockList(B.graphOf({ blocks: [rec(KIM)], settings: on(), held: { blocks: [FAR, RUDE], here: [RUDE] } })), [KIM, RUDE, FAR], 'what a read leaves out names those here first')
})

await check('a block wins over a follow, wherever each came from', () => {
  const held = { follows: [MIRA, JO], blocks: [KIM], here: [MIRA, JO, KIM] }
  const g = B.graphOf({ follows: [rec(KIM)], blocks: [rec(MIRA)], settings: on(), held })
  eq([names(g.follows), names(g.allFollows), names(g.blocks)], ['jo', 'jo', 'kim mira'])
  eq(names(B.graphOf({ follows: [rec(KIM)], settings: on({ blocks: false }), held }).follows), 'jo kim mira', 'with their blocks not counted, not')
})

await check('exceptions: undoing one here, taking it back, and letting go of one that Bluesky no longer has', () => {
  const held = { follows: [MIRA, JO], blocks: [RUDE], here: [MIRA, JO] }
  const s1 = B.withException('follow', MIRA, true, on(), held)
  eq([s1.unfollowed, names(B.graphOf({ settings: s1, held }).allFollows)], [[MIRA], 'jo'])
  eq(B.withException('follow', MIRA, true, s1, held), null, 'once')
  eq(B.withException('follow', KIM, true, s1, held), null, 'nobody Bluesky doesn’t have you following')
  eq(B.withException('follow', JO, true, on({ follows: false }), held), null, 'nor with follows off')
  eq(B.withException('follow', MIRA, false, s1, held).unfollowed, [])
  eq(B.withException('follow', JO, false, s1, held), null, 'nothing to take back')
  eq(B.withException('block', RUDE, true, on(), held).unblocked, [RUDE])
  eq(B.withException('follow', JO, true, s1, { ...held, follows: [JO] }).unfollowed, [JO], 'one unfollowed there too needs none')
  eq(B.pruneExceptions(s1, { follows: null }).unfollowed, [MIRA], 'a list not read keeps them')
  const g = B.graphOf({ follows: [rec(MIRA)], settings: s1, held })
  ok(g.allFollows.has(MIRA), 'your own follow counts, whatever the exception says')
})

await check('the record: no empty list, nothing past the cap, the newest kept', () => {
  eq(B.graphRecord({ follows: true }), { follows: true, blocks: false })
  const many = Array.from({ length: 2100 }, (_, i) => `did:plc:p${i}`)
  const r = B.graphRecord({ follows: true, blocks: true, unfollowed: many, unblocked: [RUDE, 'x'] })
  eq([r.unfollowed.length, r.unfollowed[0], r.unblocked], [2000, 'did:plc:p0', [RUDE]])
  const lex = JSON.parse(readFileSync(path.join(ROOT, 'lexicons/app.ethogram.preferences.json'), 'utf8')).defs
  const def = lex.bskyGraph
  eq(lex.main.record.properties.bskyGraph.ref, '#bskyGraph')
  eq(Object.keys(def.properties).sort(), Object.keys(r).sort(), 'the lexicon has every field')
  for (const k of ['unfollowed', 'unblocked']) eq([def.properties[k].maxLength, def.properties[k].items.format], [B.MAX_EXCEPTIONS, 'did'], k)
})

await check('the server reads the setting as the app does', () => {
  const many = Array.from({ length: 2100 }, (_, i) => `did:plc:p${i}`)
  for (const g of [undefined, null, [], 'x', {}, { follows: true }, { follows: 'true', blocks: 1 }, { blocks: true, unblocked: [RUDE, RUDE, 'x', null, 'did:', 'did:web:a.example'] }, { follows: true, unfollowed: MIRA }, { follows: true, unfollowed: many }]) {
    const mine = B.graphSettings({ bskyGraph: g })
    const { asked, ...rest } = mine
    eq(graphCols({ bskyGraph: g }), { ...rest, unfollowed: rest.unfollowed.slice(0, 2000), unblocked: rest.unblocked.slice(0, 2000) }, JSON.stringify(g)?.slice(0, 60))
  }
  eq(graphCols(null).follows, false)
})

await check('what a device held: read back whole or not at all, and a key that moves only with the answer', () => {
  eq(B.heldGraph({ follows: [MIRA, 5], blocks: null }), { follows: [MIRA], blocks: null, here: null })
  for (const bad of [null, 'x', {}, { here: [] }]) eq(B.heldGraph(bad), null)
  const at = (held, follows = []) => B.graphOf({ follows, settings: on(), held }).key
  eq(at({ follows: [MIRA], here: [MIRA] }), at({ follows: [MIRA], here: [MIRA, KIM] }), 'someone here whom you don’t follow')
  ok(at({ follows: [MIRA], here: [] }) !== at({ follows: [JO], here: [] }), 'one swapped for another, neither here')
  ok(at({ follows: [MIRA], here: [] }) !== at({ follows: [MIRA], here: [MIRA] }), 'someone who has joined')
})

await check('a list is the whole of it only once read: never “nobody” while it waits or failed', () => {
  const s = on({ blocks: false })
  const st = (x) => B.graphState({ settings: s, ...x })
  eq(st({ own: 'wait' }), 'wait')
  eq(st({}), 'wait')
  eq(st({ failed: true }), 'failed')
  eq(st({ online: false }), 'offline')
  eq(st({ at: 1 }), 'known')
  eq(st({ held: { follows: [] } }), 'known', 'what this device held from before will do')
  eq(st({ held: { follows: [] }, fresh: true }), 'wait', 'but where a new one would be missed')
  eq(st({ kind: 'block' }), 'known', 'the other list isn’t counted')
  eq(B.graphState({ settings: B.graphSettings(null) }), 'known')
})

await check('the words: counts, one and many, none here yet, and the copy rules', () => {
  const held = { follows: [MIRA, JO, FAR], blocks: [RUDE], here: [MIRA] }
  eq(B.graphChoices(held).map((c) => [c.kind, c.note]), [['follows', '3 accounts, 1 here so far'], ['blocks', '1 account, none here so far']])
  eq(B.graphChoices({ follows: [MIRA], blocks: [], here: [] }).map((c) => c.kind), ['follows'], 'nobody blocked: no switch')
  eq(B.graphChoices({ follows: [], blocks: [], here: [] }, on()).map((c) => c.kind), ['follows', 'blocks'], 'unless it is on, or it couldn’t be turned off')
  eq([on(), on({ blocks: false }), on({ follows: false }), B.graphSettings(null)].map(B.graphWord), ['On', 'Follows', 'Blocks', 'Off'])
  const blocked = (own, theirs, here) => B.blockedElsewhere(B.graphOf({ blocks: own.map(rec), settings: on(), held: { blocks: theirs, here } }))
  eq([blocked([], [], []), blocked([], [RUDE], [RUDE]), blocked([], [RUDE], []), blocked([], [RUDE, FAR], []), blocked([KIM], [RUDE], []), blocked([KIM], [RUDE, FAR], [])], ['', '', 'The account you block on Bluesky isn’t here so far.', 'None of the 2 accounts you block on Bluesky are here so far.', '1 account you block on Bluesky isn’t here so far.', '2 accounts you block on Bluesky aren’t here so far.'])
  const all = [B.GRAPH_TITLE, B.GRAPH_ROW, B.GRAPH_PUBLIC, B.graphHint({ follows: true }), B.graphHint({}), B.stillOnBluesky('follow', '@mira.test'), B.stillOnBluesky('block', '@mira.test'), blocked([], [RUDE, FAR], []), ...B.graphChoices(held).flatMap((c) => [c.label, c.note])]
  for (const s of all) ok(!/[—–!']|atproto|AT Protocol/i.test(s), s)
  ok(!/told/.test(B.graphHint({})) && /told/.test(B.graphHint({ follows: true })), 'who hears of it is said only while follows are on')
})

/* ------------------------------------------------------- who reads what */

await check('only XP, the export and Delete account read the store’s own records', () => {
  const files = readdirSync(path.join(ROOT, 'src'), { recursive: true }).filter((f) => /\.jsx?$/.test(f)).map((f) => f.split(path.sep).join('/'))
  const own = files.filter((f) => /\b(?:state|store|getTrackerState\(\)|useTrackers\(\))\??\.(?:follows|blocks)\b|\{[^{}]*\b(?:follows|blocks)\b[^{}]*\}\s*=\s*(?:store|state|useTrackers\(\)|getTrackerState\(\))/.test(readFileSync(path.join(ROOT, 'src', f), 'utf8').replace(/^\s*(\/\/|\*).*$/gm, '')))
  const may = ['hooks/useLeveling.js', 'state/trackerStore.js', 'utils/accountDeletion.js', 'utils/exportData.js', 'utils/leveling.js']
  eq(own.filter((f) => !/^(?:hooks\/useFriendsBluesky\.js|utils\/bskyGraph\.js)$/.test(f)).sort(), may)
  // Bluesky's records are read, never written.
  for (const f of files) {
    const src = readFileSync(path.join(ROOT, 'src', f), 'utf8')
    ok(!/enqueue(?:Put|Delete)\(\s*(?:BSKY_FOLLOW|BSKY_BLOCK|'app\.bsky\.graph)/.test(src), `${f} writes a Bluesky record`)
  }
})

/* ------------------------------------------- who blocked whom, kept a moment */

await check('blocks: asked once however many ask, for two minutes, and a failure is never an answer', async () => {
  let at = 1000
  let asked = []
  let answer = async () => new Set([RUDE])
  const M = blockMemory((half, who) => (asked.push(`${half} ${who.slice(8)}`), answer(half)), { now: () => at })
  eq([M.now('incoming', ME), M.last('incoming', ME)], [null, null], 'not read yet is not nobody')
  const [a, b] = await Promise.all([M.read('incoming', ME), M.read('incoming', ME)])
  ok(a === b && a.has(RUDE), 'shared')
  await M.read('incoming', ME)
  eq(asked, ['incoming me'])
  ok(M.now('outgoing', ME) === null && M.now('incoming', KIM) === null, 'one half, and one person’s')
  at += BLOCKS_MS - 1
  ok(M.now('incoming', ME) === a, 'two minutes')
  at += 1
  ok(M.now('incoming', ME) === null && M.last('incoming', ME) === a, 'past them it is asked again, and a screen drawn by it keeps it until then')
  ok((await M.read('incoming', ME)) === a && asked.length === 2, 'the same people: the same Set, so nothing worked out from it is worked out again')
  answer = async () => {
    throw new Error('503')
  }
  let heard = 0
  await M.read('incoming', ME, { again: true }).catch(() => heard++)
  ok(heard === 1 && asked.length === 3 && M.now('incoming', ME) === a, 'Try again asks; what was known is still known')
  at += BLOCKS_MS
  await M.read('incoming', ME).catch(() => heard++)
  ok(heard === 2 && M.now('incoming', ME) === null, 'and a failure leaves nothing to go by')
  at -= 10 * BLOCKS_MS
  eq(M.now('incoming', ME), null, 'a clock set back makes none of it younger')
})

await check('blocks: one you took back counts at once, whatever the index still says; an old answer never lands over a newer one', async () => {
  let at = 1000
  const due = []
  const M = blockMemory(() => new Promise((yes) => due.push(yes)), { now: () => at })
  const first = M.read('outgoing', ME)
  due.shift()(new Set([RUDE, JO]))
  await first
  M.unblocked(JO)
  eq(names(M.now('outgoing', ME)), 'rude')
  at += BLOCKS_MS
  const next = M.read('outgoing', ME)
  due.shift()(new Set([RUDE, JO])) // the delete hasn't reached the index
  eq([names(await next), names(M.now('outgoing', ME))], ['rude', 'rude'], 'nor in the next answer')
  const old = M.read('incoming', ME)
  at += 10
  const fresh = M.read('incoming', ME, { again: true })
  due[1](new Set([KIM]))
  await fresh
  due[0](new Set())
  await old
  eq(names(M.now('incoming', ME)), 'kim')
  const late = M.read('incoming', KIM)
  M.forget()
  due[2](new Set([JO]))
  await late
  eq([M.last('incoming', KIM), M.last('incoming', ME), M.last('outgoing', ME)], [null, null, null], 'a sign-out: nothing stays, and nothing comes after it')
})

/* ------------------------------------------------------------- the store */

const STUBS = {
  'src/state/outbox.js': `
const ops = (globalThis.__ops = new Map())
export const opKey = (did, collection, rkey, space = null) => [did, space, collection, rkey].filter(Boolean).join('::')
export async function addOp(op) { ops.set(op.key, op) }
export async function addOps(list) { for (const op of list) ops.set(op.key, op) }
export const isStored = () => true
export const letGo = () => {}
export const store = async () => true
export async function deleteOpIf(key, op) { if (ops.get(key)?.id === op.id) ops.delete(key) }
export async function getOps(did) { return [...ops.values()].filter((o) => o.did === did) }
export async function getOp(key) { return ops.get(key) }
export async function countOps(did) { return (await getOps(did)).length }
`,
  'src/state/toastStore.js': `export function pushToast() { return 1 }\nexport function dismissToast() {}\nexport function toastShowing() { return false }\nexport const useToasts = () => []\n`,
  'src/state/spaceStore.js': `export function getSpaceState() { return { status: 'unsupported', supported: false, reason: 'pds', personal: null, groups: [] } }\nexport function allSpaceUris() { return [] }\nexport function subscribeSpaces() { return () => {} }\nexport const personalKeeps = () => false\nexport const ensurePersonalSpace = async () => null\n`,
  'src/services/bskyGraphService.js': `export const readBskyList = (...a) => globalThis.__bsky.read(...a)\nexport const accountsHere = (...a) => globalThis.__bsky.here(...a)\n`,
  'src/services/supabase.js': 'export const supabase = globalThis.__supabase ?? null',
  'src/services/bskyService.js': 'export const getProfiles = async () => new Map()\nexport const getProfile = async () => null',
}
async function bundle(rel, names) {
  const stubs = Object.fromEntries(names.map((k) => [path.join(ROOT, k), STUBS[k]]))
  const out = await esbuild.build({
    entryPoints: [path.join(ROOT, rel)],
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    logLevel: 'silent',
    define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
    plugins: [
      {
        name: 'stubs',
        setup(build) {
          build.onResolve({ filter: /^\./ }, async (args) => {
            if (args.pluginData?.skip) return undefined
            const r = await build.resolve(args.path, { resolveDir: args.resolveDir, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
            return stubs[r.path] != null ? { path: r.path, namespace: 'stub' } : r
          })
          build.onLoad({ filter: /.*/, namespace: 'stub' }, (a) => ({ contents: stubs[a.path], loader: 'js' }))
        },
      },
    ],
  })
  return import(`data:text/javascript;base64,${Buffer.from(`${out.outputFiles[0].text}\n//${Math.random()}`).toString('base64')}`)
}
const define = (k, v) => Object.defineProperty(globalThis, k, { value: v, configurable: true, writable: true })
async function until(fn, what, ms = 3000) {
  const t0 = Date.now()
  while (!fn()) {
    if (Date.now() - t0 > ms) throw new Error(`never: ${what}`)
    await new Promise((r) => setTimeout(r, 5))
  }
}

/** The store, signed in to a repo made here. `repo`: collection → rkey → record. */
async function device({ repo = {}, bsky = {}, mem = new Map(), did = ME } = {}) {
  define('navigator', { onLine: true })
  define('localStorage', { getItem: (k) => (mem.has(k) ? mem.get(k) : null), setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k) })
  const w = { repo, mem, bsky: { follow: [], block: [], here: [], ...bsky }, reads: [], fail: false, writes: [] }
  define('__bsky', {
    read: async (who, kind) => {
      w.reads.push(`${who.slice(8)} ${kind}`)
      if (w.gate) await w.gate
      if (w.fail) throw new Error('502')
      return [...w.bsky[kind]]
    },
    here: async (dids) => (w.bsky.here ? dids.filter((d) => w.bsky.here.includes(d)) : null),
  })
  const rowsOf = (collection) => Object.entries(repo[collection] || {}).map(([rkey, value]) => ({ uri: `at://${did}/${collection}/${rkey}`, cid: `c${rkey}`, value }))
  const missing = () => Object.assign(new Error('Could not locate record'), { status: 400, code: 'RecordNotFound' })
  w.agent = {
    com: {
      atproto: {
        repo: {
          listRecords: async ({ collection }) => ({ data: { records: rowsOf(collection) } }),
          getRecord: async ({ collection, rkey }) => {
            const hit = rowsOf(collection).find((r) => r.uri.endsWith(`/${rkey}`))
            if (!hit) throw missing()
            return { data: hit }
          },
          describeRepo: async () => ({ data: { collections: Object.keys(repo) } }),
          putRecord: async ({ collection, rkey, record }) => {
            w.writes.push(['put', collection, record])
            ;(repo[collection] ||= {})[rkey] = record
            return { data: { uri: `at://${did}/${collection}/${rkey}`, cid: 'c' } }
          },
          createRecord: async () => ({ data: {} }),
          deleteRecord: async ({ collection, rkey }) => {
            w.writes.push(['delete', collection])
            delete repo[collection]?.[rkey]
            return { data: {} }
          },
        },
      },
    },
  }
  w.store = await bundle('src/state/trackerStore.js', ['src/state/outbox.js', 'src/state/toastStore.js', 'src/state/spaceStore.js', 'src/services/bskyGraphService.js'])
  w.S = () => w.store.getTrackerState()
  w.graph = () => [names(w.S().graph.follows), names(w.S().graph.blocks)]
  w.prefs = () => repo['app.ethogram.preferences']?.self?.bskyGraph
  w.signIn = (who = did) => w.store.initTrackers(w.agent, who, 'me.test')
  w.sent = () => until(() => !globalThis.__ops.size, 'every change sent')
  return w
}

if (!esbuild) console.log('skip  the store and the feeds (esbuild is not installed)')
else {
  const NS = 'app.ethogram'
  await check('the store: turned on, followed, blocked and undone here, and nothing of Bluesky’s written', async () => {
    const w = await device({ repo: { [`${NS}.preferences`]: { self: { theme: 'dark', createdAt: '2026-01-01T00:00:00Z' } }, [`${NS}.follow`]: { a: { subject: KIM } } }, bsky: { follow: [MIRA, JO, FAR], block: [RUDE], here: [MIRA, JO, KIM, RUDE] } })
    await w.signIn()
    await until(() => w.S().loadedAt, 'loaded')
    eq([w.graph(), w.reads], [['kim', ''], []], 'off: Bluesky isn’t asked')
    ok(await w.store.setBskyGraph({ follows: true, blocks: true }, { follows: w.bsky.follow, blocks: w.bsky.block, here: w.bsky.here }), 'saved')
    eq(w.graph(), ['jo kim mira', 'rude'], 'on: at once, from what the screen had read')
    ok(w.store.isFollowing(FAR) && w.store.isBlocked(RUDE) && w.store.blueskyHas('follow', MIRA) && !w.store.blueskyHas('follow', KIM), 'and about one person')
    await w.sent()
    eq([w.prefs(), w.repo[`${NS}.preferences`].self.theme], [{ follows: true, blocks: true }, 'dark'], 'the rest of the settings stay')

    await w.store.unfollowUser(MIRA)
    eq(w.graph()[0], 'jo kim')
    await w.store.unfollowUser(KIM)
    eq(w.graph()[0], 'jo', 'one of this app’s own')
    await w.store.unblockUser(RUDE)
    eq(w.graph()[1], '')
    await w.sent()
    eq([w.prefs(), Object.keys(w.repo[`${NS}.follow`])], [{ follows: true, blocks: true, unfollowed: [MIRA], unblocked: [RUDE] }, []])
    await w.store.followUser(MIRA)
    await w.store.blockUser(RUDE)
    await w.sent()
    eq([w.graph(), w.prefs(), Object.keys(w.repo[`${NS}.follow`]).length, Object.keys(w.repo[`${NS}.block`] || {}).length], [['jo mira', 'rude'], { follows: true, blocks: true }, 0, 0], 'taken back: no record of our own needed')
    await w.store.blockUser(JO)
    await w.sent()
    eq([w.graph(), w.prefs().unfollowed, Object.values(w.repo[`${NS}.block`]).map((r) => r.subject)], [['mira', 'jo rude'], [JO], [JO]], 'blocked here: the follow goes too')
    await w.store.unblockUser(JO)
    await w.sent()
    eq(w.graph(), ['mira', 'rude'], 'and doesn’t come back with the unblock')
    ok(w.writes.length > 5 && w.writes.every(([, c]) => c.startsWith(`${NS}.`)), `only this app’s records: ${[...new Set(w.writes.map(([, c]) => c))]}`)

    await w.store.setBskyGraph({ follows: false, blocks: false })
    await w.sent()
    eq([w.graph(), w.S().bsky, w.mem.has(`tracker-bsky-graph-${ME}`), w.prefs().unfollowed], [['', ''], null, false, [JO]], 'off: this device lets go of the lists, and who you unfollowed here is remembered')
  })

  await check('the store: a read that comes back after another account signed in gives it nothing', async () => {
    const repo = { [`${NS}.preferences`]: { self: { bskyGraph: { follows: true, blocks: true }, createdAt: '2026-01-01T00:00:00Z' } } }
    const w = await device({ repo, bsky: { follow: [MIRA], block: [RUDE], here: [MIRA, RUDE] } })
    let answer
    w.gate = new Promise((r) => { answer = r })
    await w.signIn()
    await until(() => w.reads.length === 2, 'the first account’s read under way')
    w.gate = null
    w.bsky = { follow: [JO], block: [], here: [JO] }
    repo[`${NS}.preferences`].self = { bskyGraph: { follows: true, blocks: false }, createdAt: '2026-01-01T00:00:00Z' }
    w.store.resetTrackers()
    await w.signIn(KIM)
    await until(() => w.S().bskyAt, 'the second account’s own read, not the first one’s waited for')
    w.bsky = { follow: [MIRA], block: [RUDE], here: [MIRA, RUDE] }
    answer()
    await new Promise((r) => setTimeout(r, 30))
    eq([w.graph(), w.mem.has(`tracker-bsky-graph-${ME}`)], [['jo', ''], false])
  })

  await check('the store: read again at each start, a failure never taken for “nobody”, nobody else’s lists', async () => {
    const mem = new Map()
    const repo = { [`${NS}.preferences`]: { self: { bskyGraph: { follows: true, blocks: true, unfollowed: [JO] }, createdAt: '2026-01-01T00:00:00Z' } } }
    const w = await device({ repo, mem, bsky: { follow: [MIRA, JO], block: [RUDE], here: [MIRA, JO, RUDE] } })
    await w.signIn()
    await until(() => w.S().bskyAt, 'the lists read')
    eq([w.graph(), w.reads.sort()], [['mira', 'rude'], ['me block', 'me follow']])
    ok(mem.has(`tracker-bsky-graph-${ME}`) && !JSON.stringify([...mem].filter(([k]) => !k.startsWith('tracker-bsky-graph'))).includes('"allFollows"'), 'kept under a key of their own, and nothing worked out is')
    // The next day, their host is away.
    const w2 = await device({ repo, mem, bsky: { follow: [MIRA, KIM], block: [], here: null } })
    w2.fail = true
    await w2.signIn()
    await until(() => w2.S().bskyFailed, 'the failure known')
    eq([w2.graph(), w2.S().bskyAt], [['mira', 'rude'], null], 'what this device had stays, and isn’t called whole')
    w2.fail = false
    await w2.store.syncBskyGraph()
    eq([w2.graph(), w2.S().bskyFailed], [['mira', ''], false], 'read again; an AppView that can’t say keeps who was here')
    ok(w2.store.isFollowing(KIM), 'and someone new is followed')
    w2.reads.length = 0
    await w2.store.syncBskyGraph()
    eq(w2.reads, [], 'not again at once')
    // Another account while a read is under way.
    let open
    w2.gate = new Promise((r) => (open = r))
    const late = w2.store.syncBskyGraph({ force: true })
    await w2.signIn('did:plc:other')
    open()
    await late
    ok(!w2.S().graph.allFollows.has(MIRA) || w2.reads.includes('other follow'), 'its answer isn’t the other account’s')
  })

  /* ----------------------------------------------------------- the feeds */

  /** PostgREST in few words: `tables` maps a name to rows; a name not there is missing. */
  const appView = (tables, asked = [], wait = null) => ({
    from(table) {
      const q = { table, filters: [], order: [], eq: {}, limit: 1000, from: 0, head: false }
      const run = () => {
        const rows = tables[table]
        if (!rows) return q.head ? { data: null, count: null, error: null, status: 204 } : { data: null, error: { code: 'PGRST205', message: 'no table' } }
        let out = rows.filter((r) => q.filters.every((f) => f(r)))
        for (const [c, asc] of [...q.order].reverse()) out = [...out].sort((a, b) => (a[c] < b[c] ? -1 : a[c] > b[c] ? 1 : 0) * (asc ? 1 : -1))
        const count = out.length
        out = out.slice(q.from, q.from + Math.min(q.limit, 1000))
        return q.head ? { data: null, count, error: null } : { data: out, count, error: null }
      }
      const list = (v) => (Array.isArray(v) ? v : v.slice(1, -1).split(','))
      // A cursor's half of it: `indexed_at.lt."…",uri.lt."…"`.
      const either = (s) => {
        const any = [...s.matchAll(/(\w+)\.lt\."([^"]*)"/g)]
        if (!any.length) throw new Error(`or(${s})`)
        return (r) => any.some(([, c, v]) => r[c] < v)
      }
      const api = {
        select: (c, o) => ((q.select = c), (q.head = !!o?.head), api),
        eq: (c, v) => ((q.eq[c] = v), q.filters.push((r) => r[c] === v), api),
        lte: (c, v) => (q.filters.push((r) => r[c] <= v), api),
        in: (c, v) => ((q.in = Math.max(q.in || 0, v.length)), q.filters.push((r) => v.includes(r[c])), api),
        not: (c, _op, v) => ((q.in = list(v).length), q.filters.push((r) => !list(v).includes(r[c])), api),
        or: (s) => (q.filters.push(either(s)), api),
        order: (c, o) => (q.order.push([c, o?.ascending !== false]), api),
        limit: (n) => ((q.limit = n), api),
        range: (a, b) => ((q.from = a), (q.limit = b - a + 1), api),
        then: (yes, no) => {
          asked.push(q)
          return Promise.resolve(wait?.(q)).then(run).then(yes, no)
        },
      }
      return api
    },
  })
  const feeds = async (tables, asked, wait) => {
    globalThis.__supabase = appView(tables, asked, wait)
    return bundle('src/services/feedService.js', ['src/services/supabase.js', 'src/services/bskyService.js'])
  }
  const entry = (did, n) => ({ did, uri: `at://${did}/e/${n}`, visibility: 'public', backfill: false, tracker_uri: null, indexed_at: `2026-12-${String(1 + Math.floor(n / 1000)).padStart(2, '0')}T${String(Math.floor((n % 1000) / 60)).padStart(2, '0')}:${String(n % 60).padStart(2, '0')}:00Z` })
  const rest = { trackerapp_like_records: [], trackerapp_comment_records: [], trackerapp_supporters: [], trackerapp_tracker_records: [] }

  await check('the feeds: follows and blocks from both sources, or this app’s own before sql/032', async () => {
    const own = { trackerapp_follow_records: [{ did: ME, subject_did: KIM }], trackerapp_block_records: [{ did: RUDE, subject_did: ME }] }
    const both = { ...own, trackerapp_follow_edges: [{ did: ME, subject_did: KIM }, { did: MIRA, subject_did: ME }], trackerapp_block_edges: [{ did: RUDE, subject_did: ME }, { did: JO, subject_did: ME }, { did: ME, subject_did: FAR }] }
    let F = await feeds({ ...rest, ...both })
    eq([...(await F.loadBlockExclusion(ME, []))].sort(), [JO, RUDE, FAR].sort())
    eq([...(await F.loadBlockExclusion(ME, [KIM], { localOutgoing: true }))].sort(), [JO, RUDE, KIM].sort(), 'your own as the device has them')
    eq(await F.loadRelationship(ME, MIRA), { viewerFollowsOwner: false, ownerFollowsViewer: true })
    const asked = []
    F = await feeds({ ...rest, ...own }, asked)
    eq([...(await F.loadBlockExclusion(ME, []))], [RUDE])
    eq(await F.loadRelationship(ME, KIM), { viewerFollowsOwner: true, ownerFollowsViewer: false }, 'a count alone says a view is missing with no word')
    const views = () => asked.filter((q) => q.table.endsWith('_edges')).length
    const before = views()
    await F.loadBlockExclusion(ME, [])
    await F.loadRelationship(ME, KIM)
    eq(views(), before, 'and it isn’t asked for again')
  })

  await check('the feeds: a long list goes in several reads, and nobody left out shows', async () => {
    const crowd = Array.from({ length: 400 }, (_, i) => `did:plc:c${i}`)
    const asked = []
    const F = await feeds({ ...rest, trackerapp_follow_edges: [], trackerapp_block_edges: [], trackerapp_feed_entries: crowd.map((d, i) => entry(d, i)) }, asked)
    const got = await F.loadFollowingFeed({ did: ME, followees: crowd, limit: 40 })
    eq([got.items.length, got.followingCount, got.items[0].uri, got.items[39].uri], [40, 400, 'at://did:plc:c399/e/399', 'at://did:plc:c360/e/360'], 'the newest of all of them')
    ok(asked.every((q) => !(q.in > 150)), `no read names more than fits an address (${Math.max(...asked.map((q) => q.in || 0))})`)
    // You block the 300 newest: more than one address names.
    const page = await F.loadGlobalFeed({ viewerDid: ME, blockedDids: crowd.slice(100), localOutgoing: true, limit: 40 })
    eq([page.length, page[0].uri], [40, 'at://did:plc:c99/e/99'], 'the page is filled past them')
    const next = await F.loadGlobalFeed({ viewerDid: ME, blockedDids: crowd.slice(100), localOutgoing: true, limit: 40, before: page[39] })
    ok(next.length > 0 && next.every((i) => Number(i.uri.split('/').pop()) < 60), 'and the next goes on from there')
  })

  const views = { trackerapp_follow_edges: [], trackerapp_block_edges: [] }
  const rows = (asked) => asked.filter((q) => q.table === 'trackerapp_feed_entries')
  const blockReads = (asked) => asked.filter((q) => q.table === 'trackerapp_block_edges').length
  const own = { blockedDids: [], localOutgoing: true }

  await check('the feeds: the entries are asked for beside the blocks, and nothing more, nor shown, until those have answered', async () => {
    const tables = { ...rest, ...views, trackerapp_block_edges: [{ did: RUDE, subject_did: ME }], trackerapp_feed_entries: [entry(RUDE, 3), entry(MIRA, 2), entry(RUDE, 1), entry(JO, 0)] }
    for (const [name, load] of [
      ['All', (F) => F.loadGlobalFeed({ viewerDid: ME, ...own })],
      ['Following', async (F) => {
        const got = await F.loadFollowingFeed({ did: ME, followees: [MIRA, RUDE, JO], ...own })
        eq(got.followingCount, 2, 'who blocked you isn’t counted either')
        return got.items
      }],
    ]) {
      const asked = []
      let say
      const said = new Promise((r) => (say = r))
      const F = await feeds(tables, asked, (q) => (q.table === 'trackerapp_block_edges' ? said : null))
      let done = false
      const page = load(F).then((items) => ((done = true), items))
      await new Promise((r) => setTimeout(r, 20))
      eq([rows(asked).length, blockReads(asked), asked.length, done], [1, 1, 2, false], `${name}: both out, nothing else`)
      say()
      eq((await page).map((i) => i.actorDid), [MIRA, JO], name)
      ok(asked.every((q) => q.table === 'trackerapp_feed_entries' || !(q.eq.subject || '').includes(RUDE)), 'nobody asks about what they wrote')
      const before = blockReads(asked)
      await F.loadGlobalFeed({ viewerDid: ME, ...own })
      await F.loadEngagement(`at://${MIRA}/e/2`, ME, [], { localOutgoing: true })
      eq(blockReads(asked), before, 'the next page, and a thread, go by the same answer')
      await F.loadGlobalFeed({ viewerDid: ME, ...own, again: true })
      eq(blockReads(asked), before + 1, 'Try again doesn’t')
    }
    const F = await feeds(tables)
    eq(await F.loadUserFeed({ did: RUDE, viewerDid: ME, ...own }), [], 'their own page')
  })

  await check('the feeds: blocks that couldn’t be read throw the page away', async () => {
    const asked = []
    let down = true
    const tables = { ...rest, ...views, trackerapp_feed_entries: [entry(MIRA, 1)] }
    const F = await feeds(tables, asked, (q) => {
      if (down && q.table === 'trackerapp_block_edges') throw new Error('503')
    })
    let failed = 0
    const onError = () => failed++
    eq([await F.loadGlobalFeed({ viewerDid: ME, ...own, onError }), await F.loadFollowingFeed({ did: ME, followees: [MIRA], ...own, onError }), await F.loadUserFeed({ did: MIRA, viewerDid: ME, ...own, onError }), failed], [[], { items: [], followingCount: 1 }, [], 3])
    // A profile asks its own view first (sql/038), then the feeds' on an index without it, as this one is.
    ok(asked.every((q) => ['trackerapp_block_edges', 'trackerapp_feed_entries', 'trackerapp_profile_entries'].includes(q.table)), 'nothing was asked about it')
    down = false
    eq((await F.loadGlobalFeed({ viewerDid: ME, ...own, onError })).length, 1, 'and the failure isn’t remembered')
  })

  await check('the feeds: many people who blocked you, and the page is still filled past them', async () => {
    const crowd = Array.from({ length: 200 }, (_, i) => `did:plc:c${i}`)
    const tables = { ...rest, ...views, trackerapp_block_edges: crowd.slice(40).map((did) => ({ did, subject_did: ME })), trackerapp_feed_entries: crowd.map((d, i) => entry(d, i)) }
    const F = await feeds(tables)
    const page = await F.loadGlobalFeed({ viewerDid: ME, ...own, limit: 30 })
    eq([page.length, page[0].uri, page[29].uri], [30, 'at://did:plc:c39/e/39', 'at://did:plc:c10/e/10'])
    const of = await F.loadFollowingFeed({ did: ME, followees: crowd, ...own, limit: 30 })
    eq([of.items.map((i) => i.uri), of.followingCount], [page.map((i) => i.uri), 40])
  })

  await check('the feeds: page after page, each entry once, however many were indexed in one moment', async () => {
    // 90 entries in runs of 1 to 9 that share their moment, the runs across people.
    const all = []
    for (let run = 0; all.length < 90; run++) for (let k = 0; k <= run % 9; k++) all.push({ ...entry([MIRA, JO, KIM][k % 3], all.length), indexed_at: `2026-12-01T10:00:${String(run).padStart(2, '0')}.5+00:00` })
    const F = await feeds({ ...rest, ...views, trackerapp_feed_entries: all })
    const walk = async (load) => {
      const seen = []
      let before = null
      for (let n = 0; n < 99; n++) {
        const page = await load(before)
        seen.push(...page.map((i) => i.uri))
        if (page.length < 7) break
        before = page[page.length - 1]
      }
      return seen
    }
    const order = (list) => [...list].sort((a, b) => (a.indexed_at === b.indexed_at ? (a.uri < b.uri ? 1 : -1) : a.indexed_at < b.indexed_at ? 1 : -1)).map((r) => r.uri)
    eq(await walk((before) => F.loadGlobalFeed({ viewerDid: ME, ...own, limit: 7, before })), order(all), 'All')
    eq(await walk(async (before) => (await F.loadFollowingFeed({ did: ME, followees: [MIRA, JO, KIM], ...own, limit: 7, before })).items), order(all), 'Following')
    eq(await walk((before) => F.loadUserFeed({ did: JO, viewerDid: ME, ...own, limit: 7, before })), order(all.filter((r) => r.did === JO)), 'one person’s')
    // More people than one address names: the pages of several reads meet at a
    // moment, which comes whole (what is held already is dropped: useFeed).
    const strangers = Array.from({ length: 300 }, (_, i) => `did:plc:z${i}`)
    const crowd = [MIRA, ...strangers.slice(0, 149), JO, ...strangers.slice(149, 298), KIM]
    const seen = await walk(async (before) => (await F.loadFollowingFeed({ did: ME, followees: crowd, ...own, limit: 7, before })).items)
    eq([...new Set(seen)].sort(), all.map((r) => r.uri).sort(), 'none skipped')
  })

  await check('the feeds: a page asks for what a card draws: its columns alone, no levels, imported history left out as the index has it', async () => {
    const asked = []
    const F = await feeds({ ...rest, ...views, trackerapp_feed_entries: [entry(MIRA, 1), { ...entry(MIRA, 2), backfill: true }] }, asked)
    eq((await F.loadGlobalFeed({ viewerDid: ME, ...own })).map((i) => i.uri), [`at://${MIRA}/e/1`])
    const q = rows(asked)[0]
    eq([q.eq, q.order], [{ visibility: 'public', backfill: false }, [['indexed_at', false], ['uri', false]]], 'feed_page’s own shape')
    const cols = q.select.split(',')
    ok(!cols.includes('*') && !cols.includes('record') && !cols.includes('route'), q.select)
    eq(cols.filter((c) => c.includes('->')), ['images:record->images', 'recordRoute:record->route'], 'only these are in no column')
    ok(!asked.some((x) => x.table === 'trackerapp_levels'), 'no levels')
  })

  await check('a check-in’s page: the likes and replies of all its entries asked for together, and no figure when one read fails', async () => {
    const uris = Array.from({ length: 8 }, (_, i) => `at://${ME}/e/${i}`)
    const by = (did, i) => ({ did, subject: uris[i], visibility: 'public', indexed_at: '2026-12-01T00:00:00Z' })
    const tables = { ...rest, trackerapp_block_edges: [{ did: RUDE, subject_did: ME }], trackerapp_like_records: [by(MIRA, 0), by(ME, 0), by(RUDE, 0), by(RUDE, 1), by(JO, 7), { ...by(JO, 0), subject: 'at://elsewhere' }], trackerapp_comment_records: [by(JO, 0), by(JO, 0), by(RUDE, 2), { ...by(JO, 3), visibility: 'hidden' }] }
    const asked = []
    const F = await feeds(tables, asked)
    const got = await F.loadEngagementCounts(uris, ME, [], { localOutgoing: true })
    eq(asked.length, 3)
    eq([...got.keys()], uris)
    eq(got.get(uris[0]), { likeCount: 2, likedByMe: true, commentCount: 2 })
    for (const u of uris) {
      const one = await F.loadEngagement(u, ME, [], { localOutgoing: true })
      eq(got.get(u), { likeCount: one.likeCount, likedByMe: one.likedByMe, commentCount: one.comments.length }, 'as one by one')
    }
    asked.length = 0
    const many = Array.from({ length: 120 }, (_, i) => `at://${ME}/e/${i}`)
    eq((await F.loadEngagementCounts(many, ME, [], { localOutgoing: true })).size, 120)
    ok(asked.length === 6 && asked.every((q) => q.in <= 50), 'in as many addresses as it takes')
    const loved = Array.from({ length: 2300 }, (_, i) => ({ ...by(`did:plc:l${i}`, i % 2), uri: `at://did:plc:l${i}/l/${i}` }))
    const H = await feeds({ ...tables, trackerapp_like_records: loved }, asked)
    eq([...(await H.loadEngagementCounts(uris.slice(0, 2), ME, [], { localOutgoing: true })).values()].map((c) => c.likeCount), [1150, 1150], 'past the 1,000 rows one answer holds')
    for (const table of ['trackerapp_block_edges', 'trackerapp_like_records', 'trackerapp_comment_records']) {
      const G = await feeds(tables, [], (q) => {
        if (q.table === table) throw new Error('503')
      })
      eq(await G.loadEngagementCounts(uris, ME, [], { localOutgoing: true }), null, table)
    }
  })

  await check('a profile’s figures: followers and following less everyone either side of a block with you, however many they are', async () => {
    const crowd = Array.from({ length: 400 }, (_, i) => `did:plc:c${i}`)
    const edges = [...crowd.map((did) => ({ did, subject_did: MIRA })), ...crowd.slice(0, 10).map((subject_did) => ({ did: MIRA, subject_did }))]
    const asked = []
    const F = await feeds({ ...rest, trackerapp_follow_edges: edges, trackerapp_block_edges: [] }, asked)
    eq(await F.loadFollowCounts(MIRA), { followers: 400, following: 10, any: true })
    eq(asked.length, 2)
    asked.length = 0
    eq(await F.loadFollowCounts(MIRA, { without: [...crowd.slice(5, 125), 'did:plc:stranger'] }), { followers: 280, following: 5, any: true })
    ok(asked.length === 4 && asked.every((q) => q.head), 'figures alone')
    // Thousands of blocks, as Bluesky's can be: who follows is read, not one request for every 150.
    asked.length = 0
    const many = Array.from({ length: 3000 }, (_, i) => `did:plc:b${i}`)
    eq(await F.loadFollowCounts(MIRA, { without: [...many, ...crowd.slice(5, 325)] }), { followers: 80, following: 5, any: true })
    eq(asked.length, 2)
    // Someone with more followers than that is worth reading: by name, and no address too long to send.
    const star = Array.from({ length: 4500 }, (_, i) => `did:plc:s${i}`)
    const S = await feeds({ trackerapp_follow_edges: star.map((did) => ({ did, subject_did: MIRA })) }, asked)
    for (const [n, want] of [[200, 5], [320, 7], [1200, 6]]) {
      asked.length = 0
      eq(await S.loadFollowCounts(MIRA, { without: [...star.slice(4490), ...many.slice(0, n)] }), { followers: 4490, following: 0, any: true })
      ok(asked.length <= want && asked.every((q) => (q.in || 0) <= 150), `${n} blocks: ${asked.length} requests`)
    }
    eq(await F.loadFollowCounts(MIRA, { without: crowd }), { followers: 0, following: 0, any: true }, 'nobody left to count, though there was somebody')
    for (const [without, wait] of [[crowd.slice(0, 100), (q) => q.in], [crowd, () => true]]) {
      let failed = 0
      const G = await feeds({ trackerapp_follow_edges: edges }, [], (q) => {
        if (wait(q)) throw new Error('503')
      })
      eq([await G.loadFollowCounts(MIRA, { without, onError: () => failed++ }), failed], [{ followers: 0, following: 0, any: false }, 1], 'who to leave out didn’t answer: no figure')
    }
  })

  await check('a profile’s tiles: this week’s entries in one light read, and none of someone’s either side of a block', async () => {
    const at = (day, n) => `2026-12-${String(day).padStart(2, '0')}T10:${String(Math.floor(n / 60)).padStart(2, '0')}:${String(n % 60).padStart(2, '0')}Z`
    const lifts = `at://${MIRA}/t/lifts`
    const row = (day, n) => ({ ...entry(MIRA, n), indexed_at: at(day, n), entry_date: `2026-12-${String(day).padStart(2, '0')}`, tracker_uri: lifts, tracker_kind: 'dataset', fields: [{ key: 'reps', value: n }, { key: 'weight', value: 80 }] })
    const since = Date.parse('2026-12-14T00:00:00Z')
    const tables = { ...rest, ...views, trackerapp_tracker_records: [{ uri: lifts, did: MIRA, kind: 'dataset', fields: [{ key: 'reps', label: 'Reps', type: 'number' }, { key: 'weight', label: 'Weight', type: 'number', visibility: 'unlisted' }] }], trackerapp_feed_entries: [row(16, 1), row(15, 2), row(9, 3)] }
    const asked = []
    const F = await feeds(tables, asked)
    const week = await F.loadRecentEntries({ did: MIRA, since, viewerDid: ME, ...own })
    eq([week.partial, week.items.map((i) => [i.trackerUri, i.date, i.fields])], [false, [[lifts, '2026-12-16', [{ key: 'reps', value: 1 }]], [lifts, '2026-12-15', [{ key: 'reps', value: 2 }]], [lifts, '2026-12-09', [{ key: 'reps', value: 3 }]]]], 'and a column kept off the profile stays off its tiles')
    // Their profile's own view first (sql/038), which this index hasn't got, then the feeds'.
    eq(asked.map((q) => q.table).sort(), ['trackerapp_block_edges', 'trackerapp_feed_entries', 'trackerapp_profile_entries', 'trackerapp_tracker_records'])
    // Where the index has it, the tiles are read from it alone: someone a moderator keeps off the feeds still has theirs.
    const kept = []
    const P = await feeds({ ...tables, trackerapp_feed_entries: [], trackerapp_profile_entries: tables.trackerapp_feed_entries }, kept)
    eq((await P.loadRecentEntries({ did: MIRA, since, viewerDid: ME, ...own })).items.length, 3, 'from the profile’s view')
    ok(!kept.some((q) => q.table === 'trackerapp_feed_entries'), 'and not the feeds’')
    ok(!rows(asked)[0].select.includes('record'), rows(asked)[0].select)
    // A busy week is read on for, back to Monday and no further.
    const busy = Array.from({ length: F.RECENT_PAGE * 3 }, (_, i) => row(16 - Math.floor(i / 120), 999 - i))
    const more = await feeds({ ...tables, trackerapp_feed_entries: busy }, asked)
    asked.length = 0
    const got = await more.loadRecentEntries({ did: MIRA, since: Date.parse('2026-12-15T00:00:00Z'), viewerDid: ME, ...own })
    eq([got.partial, got.items.length, new Set(got.items.map((i) => i.uri)).size], [false, 300, 300])
    eq(rows(asked).length, 3)
    // Stopped short of Monday, by a page that failed: the figures say "lately".
    let n = 0
    const short = await feeds({ ...tables, trackerapp_feed_entries: busy }, [], (q) => {
      if (q.table === 'trackerapp_feed_entries' && ++n === 2) throw new Error('503')
    })
    const part = await short.loadRecentEntries({ did: MIRA, since, viewerDid: ME, ...own })
    eq([part.partial, part.items.length], [true, F.RECENT_PAGE])
    for (const [edges, wait] of [[[{ did: MIRA, subject_did: ME }], null], [[], (q) => { if (q.table === 'trackerapp_block_edges') throw new Error('503') }]]) {
      const G = await feeds({ ...tables, trackerapp_block_edges: edges }, [], wait)
      eq((await G.loadRecentEntries({ did: MIRA, since, viewerDid: ME, ...own })).items, [], wait ? 'blocks that couldn’t be read' : 'she blocked you')
    }
  })

  await check('the feeds: read from sql/033’s view alone; without it they say they couldn’t load', async () => {
    const all = { ...rest, trackerapp_follow_edges: [], trackerapp_block_edges: [], trackerapp_entry_records: [entry(KIM, 1)] }
    const reads = async (tables) => {
      const asked = []
      const F = await feeds(tables, asked)
      let failed = 0
      const onError = () => failed++
      const got = [await F.loadGlobalFeed({ viewerDid: ME, onError }), (await F.loadFollowingFeed({ did: ME, followees: [KIM], onError })).items, await F.loadUserFeed({ did: KIM, viewerDid: ME, onError })]
      ok(asked.every((q) => q.table !== 'trackerapp_entry_records'), 'the entry table is never asked: it can’t say whose tracker went off their profile')
      return [got.map((g) => g.length), failed]
    }
    eq(await reads({ ...all, trackerapp_feed_entries: [] }), [[0, 0, 0], 0], 'what the view leaves out stays out')
    eq(await reads({ ...all, trackerapp_feed_entries: [entry(KIM, 1)] }), [[1, 1, 1], 0])
    eq(await reads(all), [[0, 0, 0], 3], 'no view: an error, not an empty feed')
  })

  await check('the feeds: more than 1,000 people who blocked you are all read', async () => {
    const F = await feeds({ ...rest, trackerapp_block_edges: Array.from({ length: 2300 }, (_, i) => ({ did: `did:plc:b${String(i).padStart(4, '0')}`, subject_did: ME })) })
    eq((await F.loadBlockExclusion(ME, [])).size, 2300)
  })
}

console.log(`\ncheck-bsky-graph: ${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
