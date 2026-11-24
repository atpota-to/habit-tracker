// F-store-device (02 §1.14, §1.17, §2.18, §2.22, §2.24; unit 3j of K3.3): the
// check-in setup's normalisers, the device's check-in store and the
// composer's registry, run as the web runs them, so the Swift ports
// (Store/Pure/CheckinSetupNormalize.swift, Store/CheckinDeviceStore.swift and
// Store/ComposeRequests.swift) are checked against the JS row by row and step
// by step.
//
//   js-store-device-setup.json              trackerStore.js's clampText, cleanPauses, endPausesAt,
//                                           normalizeSchedule, normalizeCheckin, cleanCheckinTrackers,
//                                           refuseSpaceTrackers, newCheckinId and reorderBy
//   js-store-device-settings.json           state/checkinDevice.js: sequences of steps over a localStorage of
//                                           its own, and the snapshot and storage after each (London)
//   js-store-device-settings-santiago.json  the same in America/Santiago, whose clocks change at midnight
//   js-store-device-compose.json            state/uiStore.js: sequences of opens and handlers, and what each
//                                           handler had and how many wait after each step
//
// Every case is either on a list of awkward ones or drawn from a seeded
// generator (mulberry32), so a second run writes the same bytes. Nothing
// reads the real clock: while a case runs, `Date` is a class pinned to the
// case's moment.
//
// How each is run:
// - trackerStore.js is bundled (esbuild) with its private names exported and
//   a setter of its `state` added at the end. Two modules are stood in for:
//   utils/tid.js (its `generateRkey` answers TID, the rest is the real
//   module) and state/toastStore.js (a toast is noted, with no timer).
// - checkinDevice.js is bundled with React's hook stood in for and
//   services/pushService.js replaced by one that notes each
//   `forgetPushAccount` and answers `dropDeviceSubscription` at once. Each
//   sequence gets a module of its own, imported once its localStorage is
//   seeded (the module reads the shortcuts switch as it loads).
// - uiStore.js is plain JS; each sequence gets a module of its own.
//
// How values are spelled, because JSON cannot hold them all: an argument the
// JS was not given (`undefined`) is a key left out; a `null` answer is null.
// A timestamp is one of the strings in STAMPS or BAD: V8's Date.parse reads
// more than JSDate.parse (01 §3.6), and none of these is where they differ.
//
// What is left out on purpose (the Swift reads these loosely, which
// CheckinDeviceStore.swift's header says and CheckinDeviceStoreTests holds):
// a stored settings entry that is not an object, and a stored Later entry
// that is not a list of strings.

import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')
const NS = 'to.atpota.tracker'
const STORE_JS = 'src/state/trackerStore.js'
const TID = '3ktidtidtidaa'
const NOW = '2026-10-18T19:20:00.000Z'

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
  const some = (list, lo = 0, hi = list.length) => list.filter(() => next() < 0.5).slice(0, int(lo, hi))
  return { next, int, pick, some, chance: (p) => next() < p }
}

const ONCE = { times: 1, seed: 0 }
const clone = (v) => (v === undefined ? undefined : JSON.parse(JSON.stringify(v)))

/* ---- the clock ------------------------------------------------------------------ */

// Runs `fn` with `Date` pinned to `iso`: `new Date()` and `Date.now()` are
// that moment, everything else is the real Date. `fn` must not await.
function pinned(iso, fn) {
  const Real = Date
  const fixed = new Real(iso).getTime()
  if (Number.isNaN(fixed)) throw new Error(`pinned: ${iso} is not a moment`)
  class Pinned extends Real {
    constructor(...a) {
      super(...(a.length ? a : [fixed]))
    }
    static now() {
      return fixed
    }
  }
  globalThis.Date = Pinned
  try {
    return fn()
  } finally {
    globalThis.Date = Real
  }
}

/* ---- bundling --------------------------------------------------------------------- */

async function esbuildOf(fail) {
  try {
    return await import('esbuild')
  } catch {
    return fail('esbuild is not installed. Run npm install in the repo root (Vite brings it).')
  }
}

// `rel` bundled, with the files of `standIns` (path from the repo root →
// source) replaced, and `append` added to the end of `rel` itself. A stand-in
// may import the real file it replaces as `<absolute path>?real`.
async function bundle(rel, fail, { standIns = {}, append = '' } = {}) {
  const esbuild = await esbuildOf(fail)
  const entry = path.join(ROOT, rel)
  const replaced = Object.fromEntries(Object.entries(standIns).map(([k, v]) => [path.join(ROOT, k), v]))
  try {
    const out = await esbuild.build({
      entryPoints: [entry],
      bundle: true,
      write: false,
      format: 'esm',
      platform: 'node',
      logLevel: 'silent',
      define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
      plugins: [
        {
          name: 'store-device',
          setup(build) {
            build.onResolve({ filter: /\?real$/ }, (args) => ({ path: args.path.slice(0, -'?real'.length) }))
            build.onResolve({ filter: /^react$/ }, (args) => (replaced.react != null ? { path: 'react', namespace: 'stand-in' } : undefined))
            build.onResolve({ filter: /^\./ }, async (args) => {
              if (args.pluginData?.skip) return undefined
              const found = await build.resolve(args.path, { resolveDir: args.resolveDir, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
              return replaced[found.path] != null ? { path: found.path, namespace: 'stand-in' } : found
            })
            build.onLoad({ filter: /.*/, namespace: 'stand-in' }, (a) => ({ contents: a.path === 'react' ? replaced.react : replaced[a.path], loader: 'js', resolveDir: ROOT }))
            if (append) build.onLoad({ filter: /\.js$/ }, (a) => (a.path === entry ? { contents: `${fs.readFileSync(entry, 'utf8')}\n${append}`, loader: 'js' } : null))
          },
        },
      ],
    })
    return out.outputFiles[0].text
  } catch (err) {
    return fail(`${rel} did not bundle:\n${err.message}`)
  }
}

// A module of its own from a bundle's text: the same text imported twice is
// one module, so each gets a line that tells it apart.
let instances = 0
const instance = (text) => import(`data:text/javascript;base64,${Buffer.from(`${text}\n// instance ${++instances}\n`).toString('base64')}`)

/* ---- the setup's normalisers (trackerStore.js) -------------------------------------- */

const TID_STAND_IN = `
export { generateTid, deterministicEntryRkey, deterministicRkey } from ${JSON.stringify(path.join(ROOT, 'src/utils/tid.js') + '?real')}
export const generateRkey = () => ${JSON.stringify(TID)}
`
const TOAST_STAND_IN = `
export const ACTION_TTL = 8000
export function pushToast(message) { (globalThis.__storeDevice ||= { toasts: [] }).toasts.push(message); return 1 }
export function dismissToast() {}
export function holdToast() {}
export function toastShowing() { return false }
export function useToasts() { return [] }
`
const PRIVATE = ['clampText', 'cleanPauses', 'endPausesAt', 'normalizeSchedule', 'normalizeCheckin', 'cleanCheckinTrackers', 'refuseSpaceTrackers', 'newCheckinId', 'reorderBy', 'MAX_PAUSES', 'MAX_CHECKIN_TRACKERS', 'CHECKIN_NAME_MAX', 'KNOWN_SCHEDULE_KINDS']
const HOOKS = `
export { ${PRIVATE.join(', ')} }
export function __storeDeviceSet(o) { state = { ...INITIAL_STATE, ...o } }
`

let setupStore = null
async function bundleSetup(fail) {
  if (setupStore) return setupStore
  const text = await bundle(STORE_JS, fail, { standIns: { 'src/utils/tid.js': TID_STAND_IN, 'src/state/toastStore.js': TOAST_STAND_IN }, append: HOOKS })
  globalThis.__storeDevice = { toasts: [] }
  const store = await import(`data:text/javascript;base64,${Buffer.from(text).toString('base64')}`)
  for (const name of PRIVATE) if (store[name] === undefined) fail(`${STORE_JS} no longer has ${name}`)
  if (store.MAX_PAUSES !== 64 || store.MAX_CHECKIN_TRACKERS !== 64 || store.CHECKIN_NAME_MAX !== 64) fail(`${STORE_JS}: a check-in limit changed`)
  if (JSON.stringify(store.KNOWN_SCHEDULE_KINDS) !== JSON.stringify(['anytime', 'times', 'random', 'count'])) fail(`${STORE_JS}: KNOWN_SCHEDULE_KINDS changed`)
  setupStore = store
  return store
}

const ME = 'did:plc:me'
const C = (name) => `${NS}.${name}`
const PERSONAL = `at://${ME}/space/${C('personal')}/self`
const T = (k) => `at://${ME}/${C('number')}/${k}`
const L = `at://${ME}/${C('list')}/l1`
const SPACE_NUMBER = `${PERSONAL}/${ME}/${C('number')}/s1`

// Timestamps both parsers read alike, and strings neither reads.
const STAMPS = [
  '2026-10-01T00:00:00.000Z', '2026-10-02T00:00:00.000Z', '2026-10-05T08:00:00.000Z', '2026-10-10T00:00:00.000Z',
  '2026-10-12T00:00:00.000Z', '2026-10-13T00:00:00.000Z', '2026-10-14T00:00:00.000Z', '2026-10-15T00:00:00.000Z',
  '2026-10-18T19:20:00.000Z', '2026-10-18T19:20:00.001Z', '2026-10-19T00:00:00.000Z', '2026-10-30T00:00:00.000Z',
  '2026-10-10T10:00', '2026-10-10T10:00:00', '2026-10-10 10:00', '2026-10-10', '2026-10-10T11:00:00+01:00',
  '2026-10-10T10:00:00.5Z', '2026-10-25T01:30', '2026-03-29T01:30', '2026-10-10T10:00:00Z',
]
const BAD = ['bad', '', 'nope', 'T10:00', '2026-13-01T00:00:00Z', '2026-10-10T25:00:00Z', 'x2026-10-10', '20261010']
const NOWS = [NOW, '2026-10-01T00:00:00.000Z', '2026-10-10T10:00:00.000Z', '2026-10-25T00:30:00.000Z', '2026-03-29T01:00:00.000Z']

const awkwardText = [
  undefined, null, '', '  Evening  ', 'Evening', '😀'.repeat(70), 5, 0, true, false, [1, 2], [], {}, { a: 1 },
  '  x ', 'é', '﻿hi﻿', '👨‍👩‍👧‍👦 family', 'x'.repeat(130), '​zero', '\u0085next\u0085', 'a\tb\n',
]

function drawPause(r) {
  const p = {}
  if (r.chance(0.9)) p.start = r.chance(0.85) ? r.pick(STAMPS) : r.pick([...BAD, 5, null, true])
  if (r.chance(0.5)) p.end = r.chance(0.8) ? r.pick(STAMPS) : r.pick([...BAD, null, 7])
  if (r.chance(0.1)) p.note = 'kept?'
  return p
}
function drawPauses(r) {
  if (r.chance(0.05)) return r.pick(['nope', 5, null, { start: STAMPS[0] }])
  const list = []
  for (let i = 0; i < r.int(0, 6); i++) list.push(r.chance(0.08) ? r.pick([null, 'x', 3, []]) : drawPause(r))
  return list
}

const KINDS = ['anytime', 'times', 'random', 'count', 'lunar', '', 'Times', 5, null]
function drawSchedule(r) {
  if (r.chance(0.06)) return r.pick([undefined, null, 'times', 5, ['times'], true])
  const s = {}
  if (r.chance(0.85)) s.kind = r.pick(KINDS)
  if (r.chance(0.7)) s.count = r.pick([0, 1, 2, 2.7, -4, 24, 25, 30, '3', '30', 'x', null, true, [], [5], '1e400', Infinity, -0.5, 1e21])
  if (r.chance(0.4)) s.period = r.pick(['day', 'week', 'month', 'Week', null, 1])
  if (r.chance(0.5)) s.days = r.chance(0.1) ? r.pick(['1,2', 3, null]) : r.some([7, 1, 1, 9, '3', 0, 2.9, -1, '7', 'x', null, true, 6.5, [4], 5, 1e30, -3], 0, 8)
  if (r.chance(0.3)) s.times = ['07:00', '20:30']
  if (r.chance(0.2)) s.window = { from: '10:00', to: '20:00' }
  if (r.chance(0.15)) s.remind = true
  if (r.chance(0.1)) s.reminders = [1]
  if (r.chance(0.1)) s.later = []
  if (r.chance(0.2)) s.extra = r.pick(['kept', 1, null, { deep: true }])
  // Infinity and 1e400 are not JSON: spell them as text that Number reads so.
  if (s.count === Infinity) s.count = 'Infinity'
  return s
}

const TRACKER_LISTS = [
  [T('a'), 'x', 5, T('a'), SPACE_NUMBER, L], [], 'nope', null, [null, {}, [T('a')]], [PERSONAL], [`AT://${ME}/${C('number')}/u`],
  [' at://x/y/z', 'at://', 'at:/x', `at://${ME}/space/${C('personal')}`], Array.from({ length: 70 }, (_, i) => T(`t${i}`)),
  [...Array.from({ length: 63 }, (_, i) => T(`t${i}`)), T('t0'), SPACE_NUMBER, T('last'), T('after')],
]
function drawTrackers(r) {
  if (r.chance(0.1)) return r.pick(TRACKER_LISTS)
  return r.some([T('a'), T('b'), T('c'), L, SPACE_NUMBER, T('a'), 'x', 5, '', `${PERSONAL}`, `at://${ME}/space/${C('group')}/3kg/${ME}/${C('number')}/g1`, null], 0, 7)
}

function drawCheckin(r) {
  if (r.chance(0.05)) return r.pick([undefined, null, 'evening', 5, [], ['id']])
  const c = {}
  if (r.chance(0.95)) c.id = r.chance(0.9) ? r.pick(['evening', 'm', 'morning-2', 'é']) : r.pick(['', 5, null, ['evening']])
  if (r.chance(0.9)) c.name = r.pick(awkwardText)
  if (r.chance(0.8)) c.trackers = drawTrackers(r)
  if (r.chance(0.8)) c.schedule = drawSchedule(r)
  if (r.chance(0.5)) c.paused = r.pick([true, false, 1, 0, 'yes', '', null])
  if (r.chance(0.6)) c.pauses = drawPauses(r)
  for (const k of ['times', 'window', 'remind', 'reminders', 'later']) if (r.chance(0.1)) c[k] = k === 'remind' ? true : []
  if (r.chance(0.2)) c.futureField = r.pick([1, 'x', { a: [1] }, null])
  return c
}

const WANTED = [
  undefined, '', '---', 'Morning', 'evening', 'Night', '  Lunch Break! ', 'Café au lait', 'A'.repeat(40), 'x--y__z', '-lead', 'trail-',
  'İstanbul', 'Kelvin K', 'ΣΑΣ', '日本語', '😀run', `${'a'.repeat(27)}-b`, `${'a'.repeat(28)}-b`, 'abc-'.repeat(10), 'MORNING', 'morning-2',
  'évening', '0', '9 to 5', 'a', '-', ' ', ' x', 'ß', 'ǅ', 'ⓐⓑ', 'aİ', 'evening-2',
]

async function jsSetup(load, fail, more = ONCE) {
  const store = await bundleSetup(fail)
  const at = (iso, fn) => pinned(iso, fn)

  const clampText = []
  const maxes = [64, 3, 0, -2, 120, 1]
  for (const value of awkwardText) {
    for (const max of maxes) {
      const row = {}
      if (value !== undefined) row.value = value
      row.max = max
      row.result = store.clampText(value, max)
      clampText.push(row)
    }
  }

  const cleanPauses = []
  const specPauses = [
    [{ start: '2026-10-10T00:00:00.000Z', end: '2026-10-12T00:00:00.000Z' }, { start: 'bad' }, { start: '2026-10-05T00:00:00.000Z' }, { start: '2026-10-14T00:00:00.000Z', end: '2026-10-13T00:00:00.000Z' }, { start: '2026-10-15T00:00:00.000Z', end: '2026-10-15T00:00:00.000Z' }, null],
    'nope',
    Array.from({ length: 70 }, (_, i) => ({ start: new Date(Date.UTC(2026, 0, 1 + i)).toISOString() })),
    [{ start: '2026-10-10T10:00:00Z' }, { start: '2026-10-10T11:00:00+01:00', end: '2026-10-12T00:00:00.000Z' }, { start: '2026-10-10T10:00' }],
  ]
  const pauseInputs = [...specPauses]
  for (let t = 0; t < more.times; t++) {
    const r = random(101 + more.seed + t)
    for (let i = 0; i < 70; i++) pauseInputs.push(drawPauses(r))
  }
  for (const list of pauseInputs) {
    const row = {}
    if (list !== undefined) row.list = list
    row.result = store.cleanPauses(clone(list))
    cleanPauses.push(row)
  }

  const endPausesAt = []
  const endInputs = [
    { pauses: [{ start: '2026-10-10T00:00:00.000Z' }, { start: '2026-10-01T00:00:00.000Z', end: '2026-10-30T00:00:00.000Z' }, { start: '2026-10-01T00:00:00.000Z', end: '2026-10-02T00:00:00.000Z' }, { start: '2026-10-19T00:00:00.000Z' }], at: NOW },
  ]
  for (let t = 0; t < more.times; t++) {
    const r = random(202 + more.seed + t)
    for (let i = 0; i < 50; i++) endInputs.push({ pauses: store.cleanPauses(drawPauses(r)), at: r.pick(NOWS) })
  }
  for (const { pauses, at: when } of endInputs) {
    endPausesAt.push({ pauses, at: when, result: store.endPausesAt(clone(pauses), when) })
  }

  const normalizeSchedule = []
  const specSchedules = [
    undefined, null, {}, { kind: 'anytime', count: 3 }, { kind: 'times', count: '30', days: [7, 1, 1, 9, '3', 0], times: ['07:00'] },
    { kind: 'count', count: 0, period: 'month' }, { kind: 'count', count: 2.7, period: 'week' }, { kind: 'random', count: 'x', days: [], window: { from: '10:00', to: '20:00' } },
    { kind: 'lunar', phase: 'full', times: ['x'] }, { kind: '', count: 5 }, { kind: 'times', count: -4, extra: 'kept' },
  ]
  const scheduleInputs = [...specSchedules]
  for (let t = 0; t < more.times; t++) {
    const r = random(303 + more.seed + t)
    for (let i = 0; i < 80; i++) scheduleInputs.push(drawSchedule(r))
  }
  for (const schedule of scheduleInputs) {
    const row = {}
    if (schedule !== undefined) row.schedule = schedule
    row.result = store.normalizeSchedule(clone(schedule))
    normalizeSchedule.push(row)
  }

  const normalizeCheckin = []
  const specCheckins = [
    { id: 'evening', name: '  Evening  ', trackers: [T('a')], schedule: { kind: 'times', count: 1, times: ['20:30'] }, remind: true, later: [], paused: false, pauses: [{ start: '2026-10-10T00:00:00.000Z' }], futureField: 1 },
    { id: 'm', name: 'M', paused: true, pauses: [{ start: '2026-10-10T00:00:00.000Z' }] },
    { id: '', name: 'x' },
    { id: 'emoji', name: '😀'.repeat(70) },
  ]
  const checkinInputs = specCheckins.map((checkin) => ({ checkin, now: NOW }))
  for (let t = 0; t < more.times; t++) {
    const r = random(404 + more.seed + t)
    for (let i = 0; i < 90; i++) checkinInputs.push({ checkin: drawCheckin(r), now: r.chance(0.7) ? NOW : r.pick(NOWS) })
  }
  for (const { checkin, now } of checkinInputs) {
    const row = {}
    if (checkin !== undefined) row.checkin = checkin
    row.now = now
    row.result = at(now, () => store.normalizeCheckin(clone(checkin)))
    normalizeCheckin.push(row)
  }

  const cleanCheckinTrackers = []
  const refuseSpaceTrackers = []
  const trackerInputs = [...TRACKER_LISTS]
  for (let t = 0; t < more.times; t++) {
    const r = random(505 + more.seed + t)
    for (let i = 0; i < 30; i++) trackerInputs.push(drawTrackers(r))
  }
  for (const list of trackerInputs) {
    const row = {}
    if (list !== undefined) row.list = list
    cleanCheckinTrackers.push({ ...row, result: store.cleanCheckinTrackers(clone(list)) })
    globalThis.__storeDevice.toasts = []
    const refused = store.refuseSpaceTrackers(clone(list))
    const toast = globalThis.__storeDevice.toasts
    if (refused !== (toast.length === 1)) fail('refuseSpaceTrackers: a refusal toasts once, and only a refusal')
    refuseSpaceTrackers.push({ ...row, result: refused })
  }
  globalThis.__storeDevice.toasts = []
  store.refuseSpaceTrackers([SPACE_NUMBER])
  const refusedWords = globalThis.__storeDevice.toasts[0]

  const idStates = [
    { checkins: ['morning', 'evening', 'evening-2'], occurrences: ['night'] },
    { checkins: [], occurrences: [] },
    { checkins: ['a', ...Array.from({ length: 998 }, (_, i) => `a-${i + 2}`)], occurrences: [] },
    { checkins: ['lunch-break', 'lunch-break-2'], occurrences: ['lunch-break-3', 5, null] },
    { checkins: ['evening', 7, null], occurrences: ['morning', 'morning-2', 'morning-4'] },
    { checkins: ['e\u0301vening', 'caf-au-lait'], occurrences: ['istanbul', 'i-stanbul', 'k', 'kelvin-k'] },
  ]
  const idRows = []
  idStates.forEach((st, index) => {
    const value = { checkins: st.checkins.map((id) => ({ id, name: String(id) })) }
    const checkinRecords = st.occurrences.map((checkin, i) => ({ uri: `at://${ME}/${C('checkin')}/o${i}`, rkey: `o${i}`, value: { checkin } }))
    store.__storeDeviceSet({ checkins: { uri: `at://${ME}/${C('checkins')}/self`, rkey: 'self', value }, checkinRecords })
    const wanted = index === 2 ? ['a', 'A', 'b'] : WANTED
    for (const w of wanted) {
      const row = { state: index }
      if (w !== undefined) row.wanted = w
      row.result = store.newCheckinId(w)
      idRows.push(row)
    }
  })
  const newCheckinId = { states: idStates, rows: idRows }
  store.__storeDeviceSet({})

  const reorderCheckins = []
  const reorderTrackers = []
  const item = (id, n) => (id === undefined ? { n } : { id, n })
  const checkinItems = [
    [item('a', 0), item('b', 1), item('c', 2), item('d', 3)],
    [item('a', 0), item('a', 1), item('b', 2)],
    [item('a', 0), item(5, 1), item(undefined, 2), item('', 3)],
    [],
  ]
  const keysList = [undefined, [], ['c', 'x', 'a', 'c'], ['a'], ['b', 'a'], ['', 'a', 'a'], ['d', 'c', 'b', 'a', 'e'], ['5']]
  for (const items of checkinItems) {
    for (const keys of keysList) {
      const row = { items }
      if (keys !== undefined) row.keys = keys
      row.result = store.reorderBy(clone(items), clone(keys), (c) => c.id)
      reorderCheckins.push(row)
    }
  }
  const trackerItems = [['a', 'b', 'c', 'd'], ['a', 'a', 'b'], ['', 'a', 'b', ''], [], ['é', 'é', 'x']]
  const trackerKeys = [undefined, [], ['c', 'x', 'a', 'c'], ['', 'b'], ['b', 'a'], ['é', 'é'], ['x', 'x']]
  for (const items of trackerItems) {
    for (const keys of trackerKeys) {
      const row = { items }
      if (keys !== undefined) row.keys = keys
      row.result = store.reorderBy(clone(items), clone(keys), (u) => u)
      reorderTrackers.push(row)
    }
  }
  for (let t = 0; t < more.times; t++) {
    const r = random(606 + more.seed + t)
    for (let i = 0; i < 30; i++) {
      const pool = ['a', 'b', 'c', 'd', 'e', '']
      const items = r.some(pool.slice(0, 5), 0, 5).map((id, n) => item(r.chance(0.15) ? r.pick(pool) : id, n))
      const keys = r.chance(0.1) ? undefined : Array.from({ length: r.int(0, 6) }, () => r.pick(pool))
      const row = { items }
      if (keys !== undefined) row.keys = keys
      row.result = store.reorderBy(clone(items), clone(keys), (c) => c.id)
      reorderCheckins.push(row)
      const strings = Array.from({ length: r.int(0, 6) }, () => r.pick(pool))
      const srow = { items: strings }
      if (keys !== undefined) srow.keys = keys
      srow.result = store.reorderBy(clone(strings), clone(keys), (u) => u)
      reorderTrackers.push(srow)
    }
  }

  return {
    about:
      'trackerStore.js, bundled, its private names exported. A missing key is an argument not given (undefined). `now` (and normalizeCheckin\'s own `now`) is the clock while the function ran; newCheckinId\'s TID is `tid`. refusedWords: the toast refuseSpaceTrackers pushes.',
    now: NOW,
    tid: TID,
    refusedWords,
    clampText,
    cleanPauses,
    endPausesAt,
    normalizeSchedule,
    normalizeCheckin,
    cleanCheckinTrackers,
    refuseSpaceTrackers,
    newCheckinId,
    reorderCheckins,
    reorderTrackers,
  }
}

/* ---- the device store (state/checkinDevice.js) -------------------------------------- */

const REACT_STAND_IN = `
export const useSyncExternalStore = (subscribe, getSnapshot) => getSnapshot()
export const useEffect = () => {}
`
const PUSH_STAND_IN = `
export function forgetPushAccount(did) { globalThis.__checkinDevice.forgot.push(did) }
export async function dropDeviceSubscription() {}
`

let deviceText = null
async function deviceBundle(fail) {
  deviceText ||= await bundle('src/state/checkinDevice.js', fail, { standIns: { react: REACT_STAND_IN, 'src/services/pushService.js': PUSH_STAND_IN } })
  return deviceText
}

const DID = 'did:plc:me'
const OTHER = 'did:plc:other'
const IDS = ['evening', 'morning', 'mood-sample', 'e|vil', '']
const URIS = [T('a'), T('b'), T('c'), '']
const TIMES = ['7:00', '07:00', '20:30', ' 8:15 ', '24:00', '12:60', '1:5', 'x', 7, null, ['9:00'], '23:59', '00:00', '19:5', '2:30', '20:30', '9:07 ', '٧:٠٠']
const WINDOWS = [
  { from: '09:00', to: '20:00' }, { start: '09:00', end: '20:00' }, { from: '08:00', start: '09:00', to: '21:00', end: '20:00' }, { from: '10:00', to: '10:00' },
  { from: 'nope', to: '20:00' }, null, 'x', { from: null, start: '9:00', to: '20:00' }, { from: 9, to: '10:00' }, { from: '22:00', to: '06:00' }, [], {},
]
const REMINDS = [true, false, null, 1, 0, 'yes', '']

// The local day `days` days before `iso`, as the JS works it out.
function dayBefore(iso, days) {
  return pinned(iso, () => {
    const d = new Date()
    d.setDate(d.getDate() - days)
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
  })
}

function drawFields(r) {
  const f = {}
  if (r.chance(0.5)) f.times = r.chance(0.15) ? r.pick([null, '7:00', 5]) : r.some(TIMES, 0, 6)
  if (r.chance(0.4)) f.window = r.pick(WINDOWS)
  if (r.chance(0.35)) f.remind = r.pick(REMINDS)
  return f
}

// What a sequence starts with in storage: nothing, texts the store writes,
// and texts it reads past (not JSON, the wrong kind of JSON, let-go lists
// with keys it refuses, a shortcuts switch of every spelling).
function drawStored(r, now) {
  const stored = {}
  const who = r.pick([DID, DID, OTHER])
  if (r.chance(0.45)) {
    const all = {}
    for (const id of r.some(IDS.slice(0, 4), 0, 3)) {
      const s = {}
      if (r.chance(0.7)) s.times = r.some(TIMES, 0, 5)
      if (r.chance(0.4)) s.window = r.pick(WINDOWS.filter((w) => w !== null))
      if (r.chance(0.4)) s.remind = r.pick(REMINDS)
      if (r.chance(0.1)) s.reminders = ['x']
      all[id] = s
    }
    stored[`tracker-checkin-device-${who}`] = r.chance(0.08) ? r.pick(['not json', '[]', 'null', '5', '"x"', '']) : JSON.stringify(all)
  }
  if (r.chance(0.45)) {
    const later = {}
    for (let i = 0; i < r.int(0, 4); i++) {
      const date = r.chance(0.85) ? dayBefore(now, r.int(0, 20)) : r.pick(['2026-1-8', 'nope'])
      later[`${r.pick(IDS.slice(0, 4))}|${date}`] = r.some(URIS.slice(0, 3), 0, 3)
    }
    stored[`tracker-checkin-later-${who}`] = r.chance(0.08) ? r.pick(['not json', '[]', '7']) : JSON.stringify(later)
  }
  if (r.chance(0.45)) {
    const list = []
    for (let i = 0; i < r.int(0, 5); i++) {
      list.push(r.chance(0.8) ? `${r.pick(IDS.slice(0, 4))}|${dayBefore(now, r.int(0, 6))}|${r.int(1, 3)}` : r.pick(['not a key', 5, null, 'evening|2026-1-8|1', 'a|2026-10-18|', '|2026-10-18|1']))
    }
    if (list.length && r.chance(0.3)) list.push(list[0])
    stored[`tracker-home-letgo-${who}`] = r.chance(0.08) ? r.pick(['not json', '{}', '"x"']) : JSON.stringify(list)
  }
  if (r.chance(0.3)) stored['tracker-keyboard-shortcuts'] = r.pick(['0', '1', 'x', '', 'false'])
  return stored
}

function drawLetGoKey(r, now) {
  if (r.chance(0.15)) return r.pick(['not a key', 'evening|2026-10-18|', 'evening|2026-1-8|1', '|2026-10-18|1', 'evening|2026-10-18|1|x', '', 'e\nv|2026-10-18|2'])
  return `${r.pick(['evening', 'morning', 'mood-sample'])}|${dayBefore(now, r.int(-1, 6))}|${r.pick(['1', '2', '01', '10'])}`
}

function drawDeviceSteps(r, nows) {
  let now = nows[0]
  const steps = []
  if (r.chance(0.9)) steps.push({ do: 'bind', did: r.chance(0.85) ? DID : r.pick([OTHER, null, '']) })
  for (let i = 0; i < r.int(3, 11); i++) {
    const roll = r.next()
    if (roll < 0.04) steps.push({ do: 'bind', did: r.pick([DID, OTHER, null, '']) })
    else if (roll < 0.07 && nows.length > 1) {
      now = r.pick(nows)
      steps.push({ do: 'clock', now })
    } else if (roll < 0.3) steps.push({ do: 'set', id: r.pick(IDS), fields: drawFields(r) })
    else if (roll < 0.36) steps.push({ do: 'forgetCheckin', id: r.pick(IDS) })
    else if (roll < 0.58) {
      const date = r.chance(0.85) ? dayBefore(now, r.int(-1, 17)) : r.pick(['2026-1-8', '', 'nope'])
      const s = { do: 'setLater', id: r.pick(IDS), date, uri: r.pick(URIS) }
      if (r.chance(0.6)) s.on = r.chance(0.7)
      steps.push(s)
    } else if (roll < 0.64) steps.push({ do: 'clearLater', id: r.pick(IDS), date: dayBefore(now, r.int(0, 15)) })
    else if (roll < 0.84) {
      const s = { do: 'setLetGo', key: drawLetGoKey(r, now) }
      if (r.chance(0.6)) s.on = r.chance(0.7)
      steps.push(s)
    } else if (roll < 0.9) steps.push({ do: 'shortcuts', on: r.chance(0.5) })
    else steps.push({ do: 'forgetAccount', did: r.pick([DID, DID, OTHER, '']) })
  }
  return steps
}

// The spec's own sequences (02 §5.11) and check-checkin's and check-home's.
function listedDeviceSequences(now) {
  const key = `evening|${dayBefore(now, 0)}|1`
  return [
    {
      name: '02 §5.11, check-checkin "device · what stays on this device"',
      steps: [
        { do: 'bind', did: DID },
        { do: 'set', id: 'mood-sample', fields: { window: { start: '09:00', end: '20:00' } } },
        { do: 'set', id: 'evening', fields: { times: ['7:00', '20:30', '07:00'] } },
        { do: 'set', id: 'evening', fields: { window: { from: 'nope', to: '20:00' } } },
        { do: 'set', id: 'evening', fields: { remind: true } },
        { do: 'forgetAccount', did: DID },
        { do: 'bind', did: null },
      ],
    },
    {
      name: '02 §5.11 Let go, check-home "let go: kept on this device"',
      steps: [
        { do: 'bind', did: DID },
        { do: 'setLetGo', key, on: true },
        { do: 'setLetGo', key: 'not a key', on: true },
        { do: 'setLetGo', key, on: false },
        { do: 'setLetGo', key, on: true },
        { do: 'forgetAccount', did: DID },
        { do: 'bind', did: null },
      ],
    },
    {
      name: '02 §5.11 keyboard shortcuts',
      steps: [{ do: 'shortcuts', on: false }, { do: 'shortcuts', on: true }, { do: 'shortcuts', on: true }, { do: 'bind', did: DID }, { do: 'shortcuts', on: false }],
    },
    {
      name: '02 §5.11 Later',
      steps: [
        { do: 'bind', did: DID },
        { do: 'setLater', id: 'evening', date: dayBefore(now, 0), uri: T('a') },
        { do: 'setLater', id: 'evening', date: dayBefore(now, 0), uri: T('a') },
        { do: 'setLater', id: 'evening', date: dayBefore(now, 15), uri: T('b') },
        { do: 'setLater', id: 'morning', date: dayBefore(now, 14), uri: T('b') },
        { do: 'setLater', id: 'morning', date: dayBefore(now, 0), uri: T('c') },
        { do: 'setLater', id: 'evening', date: '2026-1-8', uri: T('a') },
        { do: 'setLater', id: 'evening', date: dayBefore(now, 0), uri: T('a'), on: false },
        { do: 'clearLater', id: 'morning', date: dayBefore(now, 0) },
        { do: 'clearLater', id: 'morning', date: dayBefore(now, 0) },
      ],
    },
    {
      name: 'no account bound: every write refused, every read empty',
      steps: [
        { do: 'set', id: 'evening', fields: { times: ['07:00'] } },
        { do: 'setLater', id: 'evening', date: dayBefore(now, 0), uri: T('a') },
        { do: 'setLetGo', key },
        { do: 'clearLater', id: 'evening', date: dayBefore(now, 0) },
        { do: 'forgetCheckin', id: 'evening' },
        { do: 'bind', did: '' },
        { do: 'set', id: 'evening', fields: { remind: true } },
      ],
    },
    {
      name: 'a check-in forgotten: its settings, Later and Let go, and no other’s',
      steps: [
        { do: 'bind', did: DID },
        { do: 'set', id: 'evening', fields: { times: ['20:30'], remind: 1 } },
        { do: 'set', id: 'evening-2', fields: { times: ['21:00'] } },
        { do: 'setLater', id: 'evening', date: dayBefore(now, 0), uri: T('a') },
        { do: 'setLater', id: 'evening-2', date: dayBefore(now, 0), uri: T('a') },
        { do: 'setLetGo', key },
        { do: 'setLetGo', key: `evening-2|${dayBefore(now, 1)}|1` },
        { do: 'forgetCheckin', id: 'evening' },
        { do: 'forgetCheckin', id: 'evening' },
        { do: 'set', id: 'evening-2', fields: { times: null, window: null, remind: false } },
      ],
    },
    {
      name: 'another account: forgotten without touching the bound one',
      steps: [
        { do: 'bind', did: DID },
        { do: 'set', id: 'evening', fields: { times: ['20:30'] } },
        { do: 'forgetAccount', did: OTHER },
        { do: 'bind', did: OTHER },
        { do: 'set', id: 'morning', fields: { times: ['07:00'] } },
        { do: 'bind', did: DID },
        { do: 'bind', did: DID },
        { do: 'forgetAccount', did: '' },
      ],
    },
  ]
}

// The state of the store after a step: its snapshot, the settings it reads
// for each check-in it holds and the step's own, and storage.
function deviceState(device, memory, step) {
  const snap = device.getCheckinDevice()
  const ids = new Set(Object.keys(snap.checkins))
  if (typeof step?.id === 'string') ids.add(step.id)
  const settings = {}
  for (const id of ids) settings[id] = device.deviceSettingsFor(id)
  return { snapshot: clone(snap), settings, stored: Object.fromEntries(memory) }
}

async function deviceSequences(fail, { zone, nows, seed, count }, more = ONCE) {
  const text = await deviceBundle(fail)
  const run = async (name, startNow, stored, steps) => {
    const memory = new Map(Object.entries(stored))
    globalThis.localStorage = {
      getItem: (k) => (memory.has(k) ? memory.get(k) : null),
      setItem: (k, v) => memory.set(k, String(v)),
      removeItem: (k) => memory.delete(k),
    }
    globalThis.__checkinDevice = { forgot: [] }
    let now = startNow
    // The module reads the shortcuts switch as it loads, and no clock.
    const device = await instance(text)
    const out = { name, now: startNow, stored, steps: [] }
    for (const step of steps) {
      const row = { ...step }
      globalThis.__checkinDevice.forgot = []
      pinned(now, () => {
        switch (step.do) {
          case 'clock':
            now = step.now
            break
          case 'bind':
            device.initCheckinDevice(step.did)
            break
          case 'set':
            row.result = device.setCheckinDevice(step.id, clone(step.fields))
            break
          case 'forgetCheckin':
            device.forgetCheckinDevice(step.id)
            break
          case 'setLater':
            row.result = 'on' in step ? device.setLater(step.id, step.date, step.uri, step.on) : device.setLater(step.id, step.date, step.uri)
            break
          case 'clearLater':
            device.clearLater(step.id, step.date)
            break
          case 'setLetGo':
            row.result = 'on' in step ? device.setLetGo(step.key, step.on) : device.setLetGo(step.key)
            break
          case 'shortcuts':
            device.setKeyboardShortcuts(step.on)
            break
          case 'forgetAccount':
            device.forgetCheckinDeviceAccount(step.did)
            break
          default:
            fail(`device: no step ${step.do}`)
        }
      })
      if (step.do === 'forgetAccount') row.forgot = globalThis.__checkinDevice.forgot
      Object.assign(row, deviceState(device, memory, step))
      out.steps.push(row)
    }
    return out
  }
  const sequences = []
  if (zone === 'Europe/London') for (const s of listedDeviceSequences(nows[0])) sequences.push(await run(s.name, nows[0], {}, s.steps))
  // The prunes' cut-offs, at each moment: Let go keeps 3 days back and not
  // 4, Later 14 and not 15, a day the clocks change included.
  for (const now of nows) {
    const letGo = [2, 3, 4].map((d) => `evening|${dayBefore(now, d)}|1`)
    const later = Object.fromEntries([13, 14, 15].map((d) => [`evening|${dayBefore(now, d)}`, [T('a')]]))
    const stored = { [`tracker-home-letgo-${DID}`]: JSON.stringify(letGo), [`tracker-checkin-later-${DID}`]: JSON.stringify(later) }
    const steps = [
      { do: 'bind', did: DID },
      { do: 'setLetGo', key: `morning|${dayBefore(now, 0)}|1` },
      { do: 'setLater', id: 'morning', date: dayBefore(now, 0), uri: T('b') },
    ]
    sequences.push(await run(`the prunes at ${now}`, now, stored, steps))
  }
  for (let t = 0; t < more.times; t++) {
    const r = random(seed + more.seed + t)
    for (let i = 0; i < count; i++) {
      const start = r.pick(nows)
      const stored = r.chance(0.6) ? drawStored(r, start) : {}
      sequences.push(await run(`drawn ${t}.${i}`, start, stored, drawDeviceSteps(r, [start, ...nows.filter((n) => n !== start)])))
    }
  }
  return {
    about:
      'state/checkinDevice.js, bundled, over a localStorage of its own. `now`: the clock when the sequence starts (a `clock` step moves it). `stored`: localStorage before the steps. A step: what it did (`bind` did, `set` id fields, `forgetCheckin` id, `setLater` id date uri on?, `clearLater` id date, `setLetGo` key on?, `shortcuts` on, `forgetAccount` did, `clock` now), `result` for the calls that answer, `forgot` (the DIDs forgetPushAccount was told) for forgetAccount, then `snapshot` (getCheckinDevice()), `settings` (deviceSettingsFor of each id the snapshot holds and of the step\'s id) and `stored` (localStorage after).',
    zone,
    sequences,
  }
}

// Instants near each zone's clock changes, a day before them, and 3 and 14
// days after (where the prunes' cut-offs fall on the day of the change).
const LONDON_NOWS = [NOW, '2026-10-25T00:30:00.000Z', '2026-10-25T01:30:00.000Z', '2026-10-28T23:59:59.999Z', '2026-11-08T00:30:00.000Z', '2026-03-29T00:30:00.000Z', '2026-04-12T00:10:00.000Z', '2026-04-01T23:30:00.000Z', '2027-01-01T00:00:00.000Z']
const SANTIAGO_NOWS = ['2026-09-09T03:30:00.000Z', '2026-09-20T03:30:00.000Z', '2026-09-06T04:30:00.000Z', '2026-04-08T03:30:00.000Z', '2026-04-19T03:30:00.000Z', '2026-04-05T03:30:00.000Z', '2026-10-18T19:20:00.000Z']

/* ---- the composer's registry (state/uiStore.js) --------------------------------------- */

// A handler is `record` (notes each payload's n), `echo` (notes it, and for an
// n that leaves 1 by 4, below 100, opens n + 100 from inside the handler) or
// `none` (clears it). A payload is `{ n }`, or `{}` when `n` is left out.
function drawComposeSteps(r) {
  const steps = []
  let n = 0
  for (let i = 0; i < r.int(2, 16); i++) {
    const roll = r.next()
    if (roll < 0.65) steps.push(r.chance(0.08) ? { do: 'open' } : { do: 'open', n: n++ })
    else steps.push({ do: 'handler', kind: r.pick(['record', 'record', 'echo', 'none']) })
  }
  return steps
}

async function jsCompose(load, fail, more = ONCE) {
  const text = fs.readFileSync(path.join(ROOT, 'src/state/uiStore.js'), 'utf8')
  const run = async (name, steps) => {
    const ui = await instance(text)
    const got = []
    const handlers = {
      record: (p) => got.push(p.n ?? null),
      echo: (p) => {
        got.push(p.n ?? null)
        if (typeof p.n === 'number' && p.n < 100 && p.n % 4 === 1) ui.openBskyCompose({ n: p.n + 100 })
      },
      none: null,
    }
    return {
      name,
      steps: steps.map((step) => {
        if (step.do === 'open') ui.openBskyCompose('n' in step ? { n: step.n } : undefined)
        else ui.setBskyComposeHandler(handlers[step.kind])
        return { ...step, got: [...got], pending: ui.pendingBskyCompose() }
      }),
    }
  }
  const sequences = [
    await run('02 §5.12, check-shell "uiStore · the composer registry"', [
      { do: 'handler', kind: 'none' }, ...Array.from({ length: 7 }, (_, n) => ({ do: 'open', n })), { do: 'handler', kind: 'record' },
      { do: 'open', n: 9 }, { do: 'handler', kind: 'none' }, { do: 'open' },
    ]),
    await run('a handler that opens from inside itself, while the queue is handed over', [
      { do: 'open', n: 1 }, { do: 'open', n: 2 }, { do: 'open', n: 5 }, { do: 'handler', kind: 'echo' }, { do: 'open', n: 9 }, { do: 'open', n: 4 },
    ]),
  ]
  for (let t = 0; t < more.times; t++) {
    const r = random(707 + more.seed + t)
    for (let i = 0; i < 60; i++) sequences.push(await run(`drawn ${t}.${i}`, drawComposeSteps(r)))
  }
  return {
    about:
      'state/uiStore.js. A step: `open` (openBskyCompose({ n }), or with no payload when `n` is left out) or `handler` (setBskyComposeHandler of `record`, `echo` or `none`, as the header of store-device.mjs says); then `got`, every payload a handler has had so far (its `n`, null for none), and `pending`, pendingBskyCompose().',
    maxQueued: 5,
    sequences,
  }
}

/* ---- registration ------------------------------------------------------------------------ */

const FIXTURES = {
  'js-store-device-setup': { zone: 'Europe/London', depth: 2, build: (load, fail, more) => jsSetup(load, fail, more) },
  'js-store-device-settings': { zone: 'Europe/London', depth: 4, build: (load, fail, more) => deviceSequences(fail, { zone: 'Europe/London', nows: LONDON_NOWS, seed: 808, count: 70 }, more) },
  'js-store-device-settings-santiago': { zone: 'America/Santiago', depth: 4, build: (load, fail, more) => deviceSequences(fail, { zone: 'America/Santiago', nows: SANTIAGO_NOWS, seed: 909, count: 30 }, more) },
  'js-store-device-compose': { zone: 'Europe/London', depth: 4, build: (load, fail, more) => jsCompose(load, fail, more) },
}

export default function register({ fixture, load, fail }) {
  for (const [name, { zone, depth, build }] of Object.entries(FIXTURES)) fixture(name, () => build(load, fail, ONCE), { zone, depth })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many drawn cases from seeds moved on by `seed`. Nothing here writes a
 * file. A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs the Swift suites with
 * TRACKERKIT_STORE_DEVICE_FIXTURES naming that folder (JSStoreDeviceFixture.swift):
 *
 *   for (const name of names) fs.writeFileSync(`${dir}/${name}.json`, JSON.stringify(await build(name, { load, fail, times: 20, seed: 1000 })))
 *
 * `load` is import() of a path from the repo root and `fail` throws. Run each
 * in the zone `zones[name]` gives (TZ).
 */
export const names = Object.keys(FIXTURES)
export const zones = Object.fromEntries(Object.entries(FIXTURES).map(([name, f]) => [name, f.zone]))
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name].build(load, fail, { times, seed })
}
