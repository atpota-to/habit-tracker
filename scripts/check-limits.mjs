#!/usr/bin/env node
/**
 * check-limits: what the app lets you use without supporting it (D-43): the
 * rules and the words (utils/limits.js), what each surface makes of a tracker
 * past the limit, and the store refusing it end to end (state/trackerStore.js
 * bundled over a fake host, with state/limitsStore.js holding the server's
 * answer).
 *
 *   node scripts/check-limits.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'UTC'

import path from 'node:path'
import { fileURLToPath } from 'node:url'
import * as L from '../src/utils/limits.js'
import { queueFor } from '../src/utils/checkin.js'
import { oneTapFor } from '../src/utils/oneTap.js'
import { mainAction } from '../src/utils/trackerPage.js'
import { loggableTrackers, refusalFor } from '../src/utils/trackerPageLog.js'
import { rowReading, tileModel } from '../src/utils/boardTiles.js'
import { notAskedWhy } from '../src/utils/checkinSetup.js'
import { challengesOver, sourceTrackers } from '../src/utils/groups.js'
import { compatibleTrackers } from '../src/utils/challenge.js'
import { exportDocument } from '../src/utils/exportData.js'
import { TRACKER_COLLECTIONS as TC } from '../src/services/trackerService.js'

const ROOT = path.dirname(path.dirname(fileURLToPath(import.meta.url)))
const ME = 'did:plc:me'
const MIRA = 'did:plc:mira'
const DAY = 86400000

let failures = 0
let checks = 0
function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}
const eq = (a, b, what) => ok(JSON.stringify(a) === JSON.stringify(b), `${what}: expected ${JSON.stringify(b)}, got ${JSON.stringify(a)}`)
async function group(name, fn) {
  const before = failures
  try {
    await fn()
  } catch (e) {
    ok(false, `threw ${e?.stack || e}`)
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}

const iso = (n) => new Date(Date.UTC(2026, 0, 1) + n * DAY).toISOString()
const uri = (rkey, did = ME, coll = TC.number) => `at://${did}/${coll}/${rkey}`
const number = (name, day, more = {}) => ({ $type: TC.number, name, inputMethod: 'value', unit: 'pages', scale: 0, visibility: 'public', createdAt: iso(day), ...more })
const tr = (rkey, day, more) => ({ uri: uri(rkey), rkey, substrate: 'number', value: number(rkey, day, more) })
const marks = (list) => list.filter((t) => t.overLimit).map((t) => t.rkey || t.uri)
const TEN = { limits: { trackers: 10, boards: 1 }, active: false, endedAt: null }

await group('the server’s answer: what is a limit, and when it is in force', () => {
  eq(L.cleanLimits({ trackers: 10, boards: 1 }), { trackers: 10, boards: 1 }, 'both')
  eq(L.cleanLimits({ trackers: 10 }), { trackers: 10, boards: null }, 'one alone')
  eq(L.cleanLimits({ trackers: 0, boards: 0 }), { trackers: null, boards: 0 }, 'no trackers at all is never a limit; no boards is')
  for (const bad of [null, undefined, {}, { trackers: '10' }, { trackers: 1.5 }, { trackers: -1, boards: -1 }]) eq(L.cleanLimits(bad), null, `${JSON.stringify(bad)} limits nothing`)
  eq(L.cleanReading('x'), null, 'an answer that can’t be read')
  eq(L.cleanReading({ limits: TEN.limits, active: 'yes', endedAt: 'soon' }), { limits: TEN.limits, active: false, endedAt: null }, 'only true counts as support, only a date as an end')
  const now = Date.UTC(2026, 5, 1)
  eq(L.limitsFor(null, now), null, 'nothing known limits nothing')
  eq(L.limitsFor(TEN, now), TEN.limits, 'never supported')
  eq(L.limitsFor({ ...TEN, active: true }, now), null, 'a supporter')
  eq(L.limitsFor({ ...TEN, limits: null }, now), null, 'the server sets none')
  const ended = (days) => ({ ...TEN, endedAt: new Date(now - days * DAY).toISOString() })
  eq(L.limitsFor(ended(0), now), null, 'ended today')
  eq(L.limitsFor(ended(29.9), now), null, 'inside 30 days')
  eq(L.limitsFor(ended(30), now), TEN.limits, 'at 30 days')
  eq(L.limitsFor({ ...ended(3), active: true }, now), null, 'an old end beside support that counts')
})

await group('which trackers count, and which are past the limit', () => {
  const twelve = Array.from({ length: 12 }, (_, i) => tr(`t${String(i).padStart(2, '0')}`, i))
  const shuffled = [...twelve.slice(6), ...twelve.slice(0, 6)]
  const at = (trackers, participations = [], limits = TEN.limits, over) => L.applyLimits({ trackers, dashboards: [], participations }, { limits, did: ME, over })
  eq(marks(at(shuffled).trackers).sort(), ['t10', 't11'], 'the oldest ten stay in use, whatever the order they are listed in')
  eq(at(shuffled).trackers.map((t) => t.rkey), shuffled.map((t) => t.rkey), 'and the list keeps its order')
  eq(at(shuffled).trackers.find((t) => t.rkey === 't11').overLimit, 10, 'the mark is the limit it is past')
  ok(at(twelve.slice(0, 10)).trackers === twelve.slice(0, 10) || marks(at(twelve.slice(0, 10)).trackers).length === 0, 'ten are all in use')
  const ten = twelve.slice(0, 10)
  ok(at(ten).trackers === ten, 'nothing to mark: the same array, so no screen draws again')
  const marked = at(twelve).trackers
  ok(at(marked).trackers === marked, 'marked already: the same array')
  const lifted = at(marked, [], null).trackers
  ok(marks(lifted).length === 0 && !('overLimit' in lifted[11]), 'with no limit the marks go')
  const archived = twelve.map((t) => (t.rkey === 't03' ? { ...t, value: { ...t.value, archivedAt: iso(100) } } : t))
  eq(marks(at(archived).trackers), ['t11'], 'archiving one lets the next in')
  const undated = [...twelve.slice(0, 10), { ...tr('a', 0), value: { ...number('a', 0), createdAt: undefined } }]
  eq(marks(at(undated).trackers), ['a'], 'one with no date counts last')
  const same = Array.from({ length: 11 }, (_, i) => tr(`s${String(i).padStart(2, '0')}`, 5)).reverse()
  eq(marks(at(same).trackers), ['s10'], 'the same moment: by address, so every device agrees')

  const part = (challenge, tracker, joinedVia = 'clone') => ({ uri: `p-${tracker}`, value: { challenge, tracker, joinedVia } })
  const theirs = uri('c1', MIRA, TC.challenge)
  const mine = uri('c1', ME, TC.challenge)
  eq(marks(at(twelve, [part(theirs, uri('t00'))]).trackers), ['t11'], 'one made to join someone else’s challenge counts toward nothing')
  eq(marks(at(twelve, [part(theirs, uri('t11'))]).trackers), ['t10'], 'and is in use itself')
  eq(marks(at(twelve, [part(mine, uri('t00'))]).trackers), ['t10', 't11'], 'one made for your own challenge counts')
  eq(marks(at(twelve, [part(theirs, uri('t00'), 'link')]).trackers), ['t10', 't11'], 'so does one of yours a challenge counts with')
  eq(marks(at(twelve, [part(theirs, uri('t00'))], TEN.limits, new Set([theirs])).trackers), ['t10', 't11'], 'and one whose challenge is over')
  const group = `at:space/${MIRA}/app.ethogram.group/3k`
  eq(L.challengeOwner(`${group}/${MIRA}/${TC.challenge}/c`), MIRA, 'a challenge in a space is the member’s who wrote it')
  eq(L.challengeOwner(`${group}/${ME}/${TC.challenge}/c`), ME, 'mine in someone’s group is mine')
  const left = (n, more = []) => L.trackersLeft({ trackers: twelve.slice(0, n), participations: more }, { limits: TEN.limits, did: ME })
  eq([left(0), left(8), left(10), left(12)], [10, 2, 0, 0], 'room left, never under nothing')
  eq(left(10, [part(theirs, uri('t00'))]), 1, 'a challenge’s tracker takes no room')
  eq(L.trackersLeft({ trackers: twelve }, { limits: null }), null, 'no limit')
})

await group('custom boards', () => {
  const b = (rkey, day) => ({ uri: uri(rkey, ME, TC.dashboard), rkey, value: { title: rkey, createdAt: iso(day) } })
  const boards = [b('late', 9), b('first', 1)]
  const at = (limits) => L.applyLimits({ trackers: [], dashboards: boards, participations: [] }, { limits, did: ME }).dashboards
  eq(at(TEN.limits).map((x) => [x.rkey, x.overLimit]), [['late', true], ['first', undefined]], 'the oldest stays editable')
  eq(marks(at({ trackers: null, boards: 0 })), ['late', 'first'], 'none allowed: all are view only')
  ok(at({ trackers: 10, boards: null }) === boards, 'trackers limited alone')
  eq([L.boardsLeft({ dashboards: boards }, { limits: TEN.limits }), L.boardsLeft({ dashboards: [] }, { limits: TEN.limits }), L.boardsLeft({ dashboards: boards }, { limits: null })], [0, 1, null], 'room left')
})

await group('what each surface makes of a tracker past the limit', () => {
  const now = new Date('2026-06-01T12:00:00Z')
  const free = tr('free', 1)
  const over = { ...tr('over', 2), overLimit: 10 }
  const arch = tr('gone', 3, { archivedAt: iso(9) })
  const both = [free, over, arch]
  eq(both.map(L.isReadOnly), [false, true, true], 'isReadOnly: archived, or past the limit')
  eq(refusalFor(over), L.readOnlyWords(10), 'the log sheet says why')
  ok(refusalFor(arch) !== refusalFor(over) && !refusalFor(free), 'archived keeps its own words, and one in use has none')
  eq(loggableTrackers(both).map((t) => t.rkey), ['free'], 'not in the picker')
  const m = mainAction(over, [], null, { now })
  eq([m.main, m.quick, m.reason], [{ kind: 'support', label: 'Support the app' }, null, L.readOnlyWords(10)], 'its page’s foot')
  eq(mainAction(free, [], null, { now }).main?.kind === 'support', false, 'one in use keeps its own')
  ok(oneTapFor(free, []) && oneTapFor(over, []) === null, 'no one tap')
  const clock = { uri: uri('clk', ME, TC.time), rkey: 'clk', substrate: 'time', overLimit: 10, value: { $type: TC.time, name: 'Work', inputMethod: 'clock', categories: [], createdAt: iso(1) } }
  ok(oneTapFor(clock, []) === null, 'no clock starts on it')
  ok(oneTapFor(clock, [], { trackerUri: clock.uri, value: { tracker: clock.uri, startedAt: now.toISOString() } }), 'one already running can be stopped')
  const checkin = { id: 'morning', name: 'Morning', trackers: both.map((t) => t.uri), schedule: { kind: 'anytime' } }
  eq((queueFor(checkin, null, both, {}, new Set(), '2026-06-01') || []).map((x) => x.uri || x.tracker?.uri), [free.uri], 'no check-in asks about it')
  ok(/read only/i.test(notAskedWhy(over)), 'and its setup says so')
  eq(sourceTrackers(both).map((t) => t.rkey), ['free'], 'no challenge is built from it')
  const challenge = { uri: uri('c', MIRA, TC.challenge), value: { substrate: 'number', goal: { type: 'reach', aggregation: 'sum', target: 10 }, template: { inputMethod: 'value', unit: 'pages', scale: 0 } } }
  eq(compatibleTrackers(challenge, both).map((t) => t.rkey), ['free'], 'nor counted with it')
  eq(tileModel(over, [], { now }).meta, 'Read only', 'its tile')
  ok(!tileModel(over, [], { now }).action && !!tileModel(over, [], { now }).name === !!tileModel(free, [], { now }).name, 'with no action')
  ok(/read only/i.test(JSON.stringify(rowReading(over, [], { now }))), 'its row')
  const held = (u, day) => ({ uri: u, state: 'ready', challenge: { uri: u, value: { startDate: iso(0), endDate: iso(day) } } })
  eq(challengesOver([held('a', 10), held('b', 400), { uri: 'c', state: 'missing' }, { uri: 'd', state: 'loading' }, { uri: 'e', state: 'error' }], now), ['a', 'c'], 'a challenge is over once it has ended or is gone, never while it can’t be read')
})

await group('the words', () => {
  eq(L.readOnlyWords(10), 'Read only. You can keep 10 active trackers without supporting the app, the oldest first. Archive older ones to use this one.', 'read only')
  ok(L.readOnlyWords(10, 'Reading').startsWith('Reading is read only. You can keep 10'), 'named, on a page that isn’t its own')
  const full = (n, past) => L.trackersFullWords({ limits: { trackers: n }, past })
  eq([full(1, 0), full(10, 0), full(10, 4)], ['You can keep 1 active tracker without supporting the app. Archive one to make room.', 'You can keep 10 active trackers without supporting the app. Archive one to make room.', 'You can keep 10 active trackers without supporting the app, and you have 14. Archive 5 to make room.'], 'full: what would make room, those past it counted')
  const pastOf = (n, past) => L.pastLimitWords({ limits: { trackers: n }, past })
  eq(
    [pastOf(10, 3), pastOf(10, 1)],
    [
      '3 trackers are read only. You can keep 10 active trackers without supporting the app, the oldest first. Archive older ones to use them.',
      '1 tracker is read only. You can keep 10 active trackers without supporting the app, the oldest first. Archive an older one to use it.',
    ],
    'over Trackers: how many are read only, why, and the way out that costs nothing',
  )
  eq([pastOf(10, 0), L.pastLimitWords({ limits: null, past: 0 }), L.pastLimitWords(L.NO_LIMITS), L.pastLimitWords()], ['', '', '', ''], 'nothing past the limit, nothing said')
  eq([4, 3, 1, 0, null].map(L.roomNote), ['', 'You can add 3 more trackers without supporting the app.', 'You can add 1 more tracker without supporting the app.', '', ''], 'said only when little is left')
  eq(L.tooManyWords(5, 2), 'You picked 5 new trackers. You can add 2 more trackers without supporting the app.', 'too many')
  eq(L.tooManyWords(1, 0), 'You picked 1 new tracker. You can’t add more trackers without supporting the app.', 'and none left')
  eq([L.boardsFullWords(2), L.boardsFullWords(1), L.boardsFullWords(0)], ['You can keep 2 custom boards without supporting the app.', 'You can keep 1 custom board without supporting the app.', 'Custom boards come with supporting the app.'], 'boards')
  const now = Date.parse('2026-06-10T00:00:00Z')
  eq(L.withoutSupportWords(TEN, now), 'Without it you can keep 10 active trackers and 1 custom board.', 'without it')
  eq(L.withoutSupportWords({ ...TEN, endedAt: '2026-06-01T00:00:00Z' }, now), 'Your support has ended. From 1 July you can keep 10 active trackers and 1 custom board, and the rest will be read only.', 'ended lately')
  eq([L.withoutSupportWords({ ...TEN, active: true }, now), L.withoutSupportWords({ limits: null }, now), L.withoutSupportWords(null, now)], ['', '', ''], 'nothing limited, nothing said')
  ok(!/active trackers|custom boards/.test(L.supportWords(null)), 'with no limits, supporting promises only what it gives')
  ok(/active trackers and custom boards/.test(L.supportWords(TEN.limits)), 'with both it names both')
})

/* ---- the store, bundled ---- */

const OUTBOX_STUB = `
const ops = (globalThis.__limOps = new Map())
export const opKey = (did, collection, rkey, space = null) => (space ? did + '::' + space + '::' + collection + '::' + rkey : did + '::' + collection + '::' + rkey)
export async function addOp(op) { ops.set(op.key, op) }
export async function addOps(list) { for (const op of list) ops.set(op.key, op) }
export const isStored = () => true
export const letGo = () => {}
export const store = async () => true
export async function deleteOpIf(key, op) { if (ops.get(key)?.id === op.id) ops.delete(key) }
export async function getOps(did) { return [...ops.values()].filter((o) => o.did === did).sort((a, b) => a.ts - b.ts) }
export async function getOp(key) { return ops.get(key) }
export async function countOps(did) { return (await getOps(did)).length }
`
const TOAST_STUB = `
const T = (globalThis.__limToasts = [])
let n = 0
export function pushToast(message, type = 'info') { const id = ++n; T.push({ id, message, type }); return id }
export function dismissToast(id) { const i = T.findIndex((t) => t.id === id); if (i >= 0) T.splice(i, 1) }
export function toastShowing(id) { return T.some((t) => t.id === id) }
export const useToasts = () => T
`
let esbuild = null
try {
  esbuild = await import('esbuild')
} catch {
  console.log('the store refuses what is past the limit  (skipped: esbuild is not installed)')
}
if (esbuild) {
  const custom = { 'src/state/outbox.js': OUTBOX_STUB, 'src/state/toastStore.js': TOAST_STUB }
  const abs = Object.fromEntries(Object.entries(custom).map(([k, v]) => [path.join(ROOT, k), v]))
  const out = await esbuild.build({
    stdin: { contents: "export * from './trackerStore.js'\nexport { keepSupportReading, setChallengesOver, supportKey, forgetSupportOnDevice } from './limitsStore.js'", loader: 'js', resolveDir: path.join(ROOT, 'src/state'), sourcefile: 'check-limits-store.js' },
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    logLevel: 'silent',
    define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
    plugins: [
      {
        name: 'store-stubs',
        setup(build) {
          build.onResolve({ filter: /^\./ }, async (args) => {
            if (args.pluginData?.skip) return undefined
            const r = await build.resolve(args.path, { resolveDir: args.resolveDir, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
            return abs[r.path] != null ? { path: r.path, namespace: 'custom' } : r
          })
          build.onLoad({ filter: /.*/, namespace: 'custom' }, (a) => ({ contents: abs[a.path], loader: 'js' }))
        },
      },
    ],
  })
  const mem = new Map()
  const put = (k, v) => Object.defineProperty(globalThis, k, { value: v, configurable: true, writable: true })
  put('localStorage', { getItem: (k) => (mem.has(k) ? mem.get(k) : null), setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k), key: (i) => [...mem.keys()][i] ?? null, get length() { return mem.size } })
  const net = { onLine: true }
  put('navigator', net)
  const store = await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
  const ops = globalThis.__limOps
  const toasts = globalThis.__limToasts
  const theirs = uri('run', MIRA, TC.challenge)
  const chal = { $type: TC.challenge, name: 'Pages', substrate: 'number', goal: { type: 'reach', aggregation: 'sum', target: 100, cadence: { period: 'total' } }, template: { name: 'Pages', inputMethod: 'value', unit: 'pages', scale: 0 }, startDate: iso(0), endDate: iso(800), createdAt: iso(0) }
  const pub = {
    [TC.number]: Array.from({ length: 11 }, (_, i) => [`t${String(i).padStart(2, '0')}`, number(`T${i}`, i)]),
    [TC.dashboard]: [['b1', { $type: TC.dashboard, title: 'One', widgets: [], createdAt: iso(1) }], ['b2', { $type: TC.dashboard, title: 'Two', widgets: [], createdAt: iso(2) }]],
    [TC.challenge]: [['own', { ...chal, name: 'Own' }]],
  }
  const agent = {
    com: {
      atproto: {
        repo: {
          listRecords: async ({ collection }) => ({ data: { records: (pub[collection] || []).map(([rkey, value]) => ({ uri: uri(rkey, ME, collection), cid: `c-${rkey}`, value })) } }),
          getRecord: async () => {
            throw Object.assign(new Error('RecordNotFound'), { status: 400, code: 'RecordNotFound' })
          },
          describeRepo: async () => ({ data: { collections: [] } }),
          putRecord: async () => ({ data: {} }),
          createRecord: async () => ({ data: {} }),
          deleteRecord: async () => ({ data: {} }),
        },
      },
    },
  }
  const S = () => store.getTrackerState()
  const t = (rkey) => S().trackers.find((x) => x.rkey === rkey || x.uri === uri(rkey))
  const until = async (fn) => {
    const t0 = Date.now()
    while (!fn()) {
      if (Date.now() - t0 > 4000) return false
      await new Promise((r) => setTimeout(r, 15))
    }
    return true
  }
  // What one call queued and said, offline so its ops stay to be read.
  const run = async (fn) => {
    net.onLine = false
    const before = new Set(ops.keys())
    const said = toasts.length
    const got = await fn()
    return { got, queued: [...ops.keys()].filter((k) => !before.has(k)), said: toasts.slice(said).map((x) => x.message) }
  }

  await group('the store: nothing known limits nothing, then the server’s answer does', async () => {
    store.initTrackers(agent, ME, 'me.test')
    ok(await until(() => S().settledAt), 'loaded')
    eq([S().trackers.length, S().trackers.filter((x) => x.overLimit).length, S().room], [11, 0, { limits: null, trackers: null, boards: null, past: 0 }], 'no answer yet')
    store.keepSupportReading(ME, TEN)
    eq(S().trackers.filter((x) => x.overLimit).map((x) => x.uri), [uri('t10')], 'the newest is past it')
    eq([S().room.trackers, S().room.boards, S().room.past], [0, 0, 1], 'no room, one past it')
    eq(S().dashboards.filter((x) => x.overLimit).map((x) => x.value.title), ['Two'], 'the later board is view only')
    ok(mem.has(store.supportKey(ME)), 'kept on the device')
    store.keepSupportReading(MIRA, { ...TEN, active: true })
    eq(S().room.trackers, 0, 'an answer for another account changes nothing here')
  })

  await group('the store: a tracker past the limit takes no log', async () => {
    const no = await run(() => store.logNumber(t('t10'), 5))
    eq([no.queued, no.said], [[], [L.readOnlyWords(10)]], 'refused, and said')
    const yes = await run(() => store.logNumber(t('t09'), 5))
    ok(yes.queued.length === 1 && !yes.said.length, 'one in use logs')
    // A screen holding the tracker as it was before the answer came.
    const stale = await run(() => store.logNumber({ ...t('t10'), overLimit: undefined }, 5))
    eq(stale.queued, [], 'a stale copy is asked of the store, not of itself')
  })

  await group('the store: no room to make one, or to bring one back', async () => {
    const make = await run(() => store.createTracker('number', number('New', 50)))
    eq([make.got, make.queued, make.said], [null, [], ['You can keep 10 active trackers without supporting the app, and you have 11. Archive 2 to make room.']], 'createTracker')
    const copy = await run(() => store.copyTracker('number', t('t00').value))
    eq([copy.got, copy.queued], [null, []], 'copyTracker')
    const arch = await run(() => store.toggleArchive(t('t00')))
    eq(arch.got, { ok: true }, 'archiving is always allowed')
    ok(!t('t10').overLimit && S().room.trackers === 0, 'and lets the next in')
    const back = await run(() => store.toggleArchive(t('t00')))
    eq([back.got, back.said, !!t('t00').value.archivedAt], [{ ok: false }, ['You can keep 10 active trackers without supporting the app. Archive one to make room.'], true], 'unarchive waits for room')
    await run(() => store.toggleArchive(t('t01')))
    eq((await run(() => store.toggleArchive(t('t00')))).got, { ok: true }, 'with room it comes back')
    ok(!t('t00').value.archivedAt && S().room.trackers === 0, 'and takes it')
  })

  await group('the store: a challenge’s own tracker', async () => {
    const own = S().challenges.find((c) => c.value.name === 'Own')
    ok(own, 'my challenge is held')
    const mine = await run(() => store.joinChallengeByClone(own))
    eq([mine.got ?? null, mine.queued], [null, []], 'a copy for your own challenge needs room')
    const join = await run(() => store.joinChallengeByClone({ uri: theirs, cid: 'x', value: chal }))
    ok(join.queued.length >= 2 && !join.said.some((m) => /without supporting/.test(m)), 'someone else’s is joined with no room')
    const made = S().trackers.find((x) => x.value.name === 'Pages')
    ok(made && !made.overLimit, 'its tracker is in use')
    eq(S().trackers.filter((x) => x.overLimit).length, 0, 'and pushes none of yours past')
    store.setChallengesOver([theirs])
    ok(made && S().trackers.find((x) => x.uri === made.uri).overLimit === 10, 'once that is over it counts, as the newest')
    store.setChallengesOver([])
    ok(!S().trackers.find((x) => x.uri === made.uri).overLimit, 'and not while it runs')
  })

  await group('the store: custom boards', async () => {
    const two = () => S().dashboards.find((x) => x.value.title === 'Two')
    const one = () => S().dashboards.find((x) => x.value.title === 'One')
    const make = await run(() => store.createDashboard({ title: 'Three' }))
    eq([make.got ?? null, make.queued, make.said], [null, [], [L.boardsFullWords(1)]], 'no third')
    const add = await run(() => store.createWidget(two().uri, { tracker: uri('t05'), type: 'line' }))
    eq([add.queued, add.said], [[], [L.boardReadOnlyWords(1)]], 'no chart on one past the limit')
    eq((await run(() => store.updateDashboard(two(), { title: 'Renamed' }))).queued, [], 'nor a new name')
    ok((await run(() => store.createWidget(one().uri, { tracker: uri('t05'), type: 'line' }))).queued.length > 0, 'the oldest takes both')
    await run(() => store.deleteDashboard(one()))
    ok(!two().overLimit, 'deleting one lets the next in')
  })

  await group('the store: supporting lifts them, and the device remembers', async () => {
    store.keepSupportReading(ME, { ...TEN, active: true })
    eq([S().room.limits, S().trackers.filter((x) => x.overLimit).length], [null, 0], 'a supporter')
    ok((await run(() => store.createTracker('number', number('Twelfth', 60)))).got?.uri, 'makes another')
    store.keepSupportReading(ME, { ...TEN, endedAt: new Date(Date.now() - 5 * DAY).toISOString() })
    eq(S().room.limits, null, 'inside the 30 days nothing is limited')
    store.keepSupportReading(ME, { ...TEN, endedAt: new Date(Date.now() - 31 * DAY).toISOString() })
    ok(S().room.limits && S().trackers.some((x) => x.overLimit), 'after them it is')
    const doc = JSON.stringify(exportDocument(S()))
    ok(!doc.includes('overLimit'), 'the mark never reaches an export')
    ok(![...ops.values()].some((o) => JSON.stringify(o.record || o.value || {}).includes('overLimit')), 'nor a record')
    store.resetTrackers()
    net.onLine = true
    store.initTrackers(agent, ME, 'me.test')
    ok(S().room.limits, 'the next launch has it before the server answers')
    store.resetTrackers()
    store.initTrackers(agent, MIRA, 'mira.test')
    eq(S().room.limits, null, 'another account on this device starts with none')
  })
}

console.log(`\n${failures ? `${failures} failed of ${checks}` : `${checks} checks passed`}`)
process.exit(failures ? 1 : 0)
