// F-store-load (02 §1.4, §1.9, §2.5 to §2.8, §2.9's time shape; unit 3k of
// K3.4, its second half): trackerStore.js's load, its time sessions and its
// running clock run as they are, step by step, so the Swift store
// (Store/TrackerStore+Load.swift, +Time.swift) is checked against the JS
// after every step.
//
//   js-store-load-steps.json   sequences of steps over a small PDS of the
//                              account's own: records put there, reads that
//                              fail or are held in flight and let go, loads,
//                              the clock (start, stop, cancel, restore, the
//                              category and the note), time sessions (add,
//                              edit, delete, a double stop resolved), writes
//                              queued and drained, the device going offline,
//                              time passing, a snapshot painted, sign-out and
//                              sign-in; after each, what the store holds
//
// How it is run: trackerStore.js is bundled (esbuild, as
// scripts/check-shell.mjs#bundleStore does) with its outbox in memory (in
// IndexedDB's order), its toasts recorded, `generateRkey` handing out the
// fixture's `tids` in order, and `enqueuePut`, `known`, the flush timer,
// `setSync` and `getSync` exported. `localStorage` is a map of the
// exporter's while the sequences run (the snapshot a `paint` step writes,
// and what `persist()` writes). The account is signed in with a fake agent
// over a PDS in memory: `listRecords` answers a collection's records in the
// order they were first put, `getRecord` a record or `RecordNotFound`, and a
// write lands there (a put's `cid` is `bafypreview<n>`, n counting the
// puts), as TrackerKit's PreviewStoreServices answers. A read can be made to
// fail (`fail`, the next `times` reads of that collection, or all of them)
// or held in flight until a `release` step lets it go (or fails it).
// `setTimeout` is the exporter's own: only the flush's debounce fires, and
// only at a `tick`. `Date.now()` is pinned to `start` and moves only at a
// `wait`.
//
// Every sequence is either on a list of awkward ones (02 §5.16 #7, #8, #12,
// §5.17, §5.18 rows 8 to 12, §5.24, §5.26, and the clock a load settles) or
// drawn from a seeded generator (mulberry32), so a second run writes the
// same bytes.
//
// After each step, under `after`: `status`, `retrying`, `error`, `loadedAt`
// and `settledAt` (ISO, or null), `trackers` (their URIs, in order),
// `entries` (by tracker URI: each entry's `rkey` and `value`), `folders`
// (URIs), `preferences` and `progress` (`uri`, `cid`, `value`, or null),
// `known` (sorted), `running` (the clock, or null), `conflicts` (sorted by
// tracker URI), `queued` (`key`, `type`, a put's `record`, in the drain's
// order), `toasts` (`message`, `kind`), `calls` (the writes the step made)
// and `loads` (the loads it started): the first step of a sequence has every
// key, a later one only the keys whose value changed, so a reader carries the
// last value of each on. `result` is what the step's call answered (absent
// for none), on every step that has one.

import path from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')
const NS = 'to.atpota.tracker'
const STORE_JS = 'src/state/trackerStore.js'
const ME = 'did:plc:me'
const START = Date.UTC(2026, 9, 18, 19, 20) // 2026-10-18T19:20:00.000Z
const TIDS = Array.from({ length: 24 }, (_, i) => `3ksession${String(i + 1).padStart(4, '0')}`)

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

const ONCE = { times: 1, seed: 0 }

/* ---- the records ------------------------------------------------------------ */

const C = (name) => `${NS}.${name}`
const PERSONAL = `at://${ME}/space/${NS}.personal/self`
const publicUri = (collection, rkey) => `at://${ME}/${collection}/${rkey}`
const spaceUri = (space, collection, rkey) => `${space}/${ME}/${collection}/${rkey}`
const iso = (ms) => new Date(ms).toISOString()
const at = (minutes) => iso(START + minutes * 60000)

const timeTracker = (name, extra = {}) => ({
  $type: C('time'), name, inputMethod: 'clock', visibility: 'unlisted', createdAt: '2026-10-01T08:00:00.000Z', updatedAt: '2026-10-01T08:00:00.000Z', ...extra,
})
const session = (trackerUri, start, end, seconds, extra = {}) => ({
  $type: C('entry'), tracker: trackerUri, trackerKind: 'time', date: '2026-10-18', value: seconds, startedAt: start, endedAt: end, visibility: 'unlisted', createdAt: end, ...extra,
})
const folder = (name, updatedAt = '2026-10-18T19:20:00.000Z') => ({ $type: C('folder'), name, members: [], createdAt: '2026-10-01T08:00:00.000Z', updatedAt })
const PREFS = { $type: C('preferences'), onboardedAt: '2026-10-01T08:00:00.000Z', theme: 'dark' }
const timer = (trackerUri, startedAt, extra = {}) => ({ $type: C('timer'), tracker: trackerUri, startedAt, createdAt: startedAt, ...extra })

const READING = { collection: C('time'), rkey: '3ktimeaaaa22' }
const PIANO = { collection: C('time'), rkey: '3ktimebbbb22' }
const OLD = { collection: C('time'), rkey: '3ktimecccc22' }
const R = publicUri(C('time'), READING.rkey)
const P = publicUri(C('time'), PIANO.rkey)
const O = publicUri(C('time'), OLD.rkey)
const GONE = publicUri(C('time'), '3ktimexxxx22')
const SECRET = spaceUri(PERSONAL, C('time'), '3kspacetrk22')
const LOST = spaceUri(PERSONAL, C('time'), '3kspacetrk23')
const SECRET_ROW = { substrate: 'time', uri: SECRET, cid: null, rkey: '3kspacetrk22', space: PERSONAL, value: timeTracker('Secret') }

const seedTrackers = { do: 'seed', records: [
  { ...READING, cid: 'bafyreading', value: timeTracker('Reading') },
  { ...PIANO, cid: 'bafypiano', value: timeTracker('Piano') },
  { ...OLD, cid: 'bafyold', value: timeTracker('Old', { archivedAt: '2026-10-10T08:00:00.000Z' }) },
] }
const seedPrefs = { do: 'seed', records: [{ collection: C('preferences'), rkey: 'self', cid: 'cp', value: PREFS }] }
const fail = (collection, status, message = 'refused', extra = {}) => ({ do: 'fail', collection, error: { status, message }, ...extra })
const ENTRY = C('entry')

const AWKWARD = [
  {
    name: '02 §5.17 rows 1 to 3: a start, a second start, a blip under a second',
    steps: [
      seedTrackers, { do: 'init' },
      { do: 'startClock', tracker: R },
      { do: 'wait', ms: 600000 },
      { do: 'startClock', tracker: P, category: 'Deep' },
      { do: 'tick' },
      { do: 'stopClock' },
      { do: 'startClock', tracker: R },
      { do: 'wait', ms: 400 },
      { do: 'stopClock' },
      { do: 'startClock', tracker: R },
      { do: 'wait', ms: 499 },
      { do: 'stopClock' },
      { do: 'startClock', tracker: R },
      { do: 'wait', ms: 500 },
      { do: 'stopClock' },
      { do: 'tick' },
      { do: 'load' },
    ],
  },
  {
    name: '02 §5.17 rows 4 and 7: an archived tracker’s clock, restoreClock',
    steps: [
      seedTrackers, { do: 'init' },
      { do: 'startClock', tracker: O },
      { do: 'wait', ms: 60000 },
      { do: 'stopClock' },
      { do: 'startClock', tracker: R },
      { do: 'cancelClock' },
      { do: 'restoreClock', running: { trackerUri: P, startedAt: 'not a date' } },
      { do: 'restoreClock', running: { trackerUri: '', startedAt: at(-60) } },
      { do: 'restoreClock', running: { trackerUri: P, startedAt: at(-60), category: 'Scales' } },
      { do: 'restoreClock', running: { trackerUri: R, startedAt: at(-30) } },
      { do: 'setClockNote', value: 'arpeggios' },
      { do: 'setClockCategory', value: null },
      { do: 'stopClock' },
    ],
  },
  {
    name: '02 §5.17 rows 5 and 6: a space tracker’s clock; before hydration',
    steps: [
      { do: 'paint', snapshot: { trackers: [SECRET_ROW] } },
      { do: 'offline' },
      { do: 'init' },
      { do: 'startClock', tracker: SECRET, category: 'Focus' },
      { do: 'setClockCategory', value: 'Deep' },
      { do: 'wait', ms: 120000 },
      { do: 'stopClock' },
      { do: 'startClock', tracker: GONE },
      { do: 'wait', ms: 60000 },
      { do: 'stopClock' },
      { do: 'online' },
      { do: 'tick' },
      { do: 'load' },
      { do: 'stopClock' },
      { do: 'startClock', tracker: LOST },
      { do: 'wait', ms: 60000 },
      { do: 'stopClock' },
      { do: 'settleLocalClock' },
      { do: 'cancelClock' },
      { do: 'tick' },
    ],
  },
  {
    name: '02 §5.16 #7, #8: a session added and edited',
    steps: [
      seedTrackers, { do: 'init' },
      { do: 'addTimeEntry', tracker: R, startedAt: '2026-10-18T23:30:00.000Z', endedAt: '2026-10-19T00:15:30.400Z', category: '  Deep ', note: ' read ' },
      { do: 'addTimeEntry', tracker: R, startedAt: '2026-10-18T08:00:00.000Z', endedAt: '2026-10-18T08:00:10.000Z', durationSeconds: 59.5 },
      { do: 'addTimeEntry', tracker: R, startedAt: 'x', endedAt: '2026-10-18T08:00:00.000Z' },
      { do: 'addTimeEntry', tracker: O, startedAt: '2026-10-18T08:00:00.000Z', endedAt: '2026-10-18T09:00:00.000Z' },
      { do: 'addTimeEntry', tracker: publicUri(C('number'), '3kruntrack22a'), startedAt: '2026-10-18T08:00:00.000Z', endedAt: '2026-10-18T09:00:00.000Z' },
      { do: 'editTimeEntry', tracker: R, rkey: 'tid:1', startedAt: '2026-10-18T10:00:00Z', category: '' },
      { do: 'editTimeEntry', tracker: R, rkey: 'tid:1', endedAt: '2026-10-18T10:30:00.000Z', note: null },
      { do: 'editTimeEntry', tracker: R, rkey: 'tid:1', endedAt: 'soon' },
      { do: 'tick' },
      { do: 'load' },
      { do: 'deleteTimeEntry', tracker: R, rkey: 'tid:2' },
      { do: 'tick' },
    ],
  },
  {
    name: '02 §5.16 #12: a double stop',
    steps: [
      seedTrackers,
      { do: 'seed', records: [
        { collection: ENTRY, rkey: '3kentrys1aa2', cid: 'bafys1', value: session(R, '2026-10-18T08:00:00.000Z', '2026-10-18T08:01:00.000Z', 60) },
        { collection: ENTRY, rkey: '3kentrys2aa2', cid: 'bafys2', value: session(R, '2026-10-18T08:00:00.000Z', '2026-10-18T08:00:30.000Z', 30) },
        { collection: ENTRY, rkey: '3kentrys3aa2', cid: 'bafys3', value: session(R, '2026-10-18T09:00:00.000Z', '2026-10-18T09:10:00.000Z', 600) },
        { collection: ENTRY, rkey: '3kentryp1aa2', cid: 'bafyp1', value: session(P, '2026-10-18T07:00:00.000Z', '2026-10-18T07:05:00.000Z', 300) },
        { collection: ENTRY, rkey: '3kentryp2aa2', cid: 'bafyp2', value: session(P, '2026-10-18T07:00:00.000Z', '2026-10-18T07:05:00.000Z', 300) },
      ] },
      { do: 'init' },
      { do: 'resolveTimerConflict', tracker: R, drop: ['3kentrys1aa2'], keep: 'gone' },
      { do: 'resolveTimerConflict', tracker: GONE, drop: ['3kentrys1aa2'] },
      { do: 'resolveTimerConflict', tracker: R, drop: ['3kentrys1aa2', '3kmissing222'], keep: '3kentrys2aa2' },
      { do: 'editTimeEntry', tracker: P, rkey: '3kentryp2aa2', startedAt: '2026-10-18T07:00:01.000Z' },
      { do: 'tick' },
      { do: 'load' },
    ],
  },
  {
    name: '02 §5.18 rows 8 and 9: the overlay, a partial load, a failed entries read',
    steps: [
      { do: 'seed', records: [{ collection: C('folder'), rkey: '3kfolderaaa22', cid: 'bafyf1', value: folder('Mornings') }] },
      { do: 'init' },
      { do: 'put', collection: C('folder'), rkey: '3kfolderbbb22', record: folder('Evenings', '2026-10-18T19:30:00.000Z') },
      { do: 'load' },
      { do: 'seed', records: [{ collection: C('folder'), rkey: '3kfolderccc22', cid: 'bafyf3', value: folder('Noons') }] },
      fail(C('folder'), 500),
      { do: 'wait', ms: 5000 },
      { do: 'load' },
      { do: 'clearFailures' },
      fail(ENTRY, 502, 'Upstream failure', { times: 1 }),
      { do: 'wait', ms: 5000 },
      { do: 'load' },
      { do: 'tick' },
      { do: 'load' },
    ],
  },
  {
    name: '02 §5.18 rows 10 to 12: a singleton read, a superseded load, a reset mid-load',
    steps: [
      seedPrefs, { do: 'init' },
      { do: 'seed', records: [{ collection: C('preferences'), rkey: 'self', cid: 'cp2', value: { ...PREFS, theme: 'light' } }] },
      fail(C('preferences'), 500, 'refused', { times: 1 }),
      { do: 'load' },
      fail(C('preferences'), 404, 'Could not locate record', { times: 1 }),
      { do: 'load' },
      { do: 'hold', collection: ENTRY },
      { do: 'load' },
      { do: 'seed', records: [{ collection: C('folder'), rkey: '3kfolderbbb22', cid: 'bafyf2', value: folder('Evenings') }] },
      { do: 'wait', ms: 5000 },
      { do: 'load' },
      { do: 'wait', ms: 5000 },
      { do: 'release', collection: ENTRY },
      { do: 'hold', collection: ENTRY },
      { do: 'load' },
      { do: 'reset' },
      { do: 'release', collection: ENTRY },
    ],
  },
  {
    name: '02 §5.24: retrying',
    steps: [
      fail(ENTRY, 502, 'Upstream failure', { times: 1 }),
      { do: 'init' },
      { do: 'hold', collection: ENTRY },
      { do: 'load' },
      { do: 'release', collection: ENTRY, error: { status: 503, message: 'Still failing' } },
      { do: 'hold', collection: ENTRY },
      { do: 'hold', collection: ENTRY },
      { do: 'load' },
      { do: 'load' },
      { do: 'release', collection: ENTRY, error: { status: 503, message: 'Down' } },
      { do: 'release', collection: ENTRY, error: { status: 503, message: 'Down' } },
      { do: 'hold', collection: ENTRY },
      { do: 'load' },
      { do: 'release', collection: ENTRY },
      { do: 'hold', collection: ENTRY },
      { do: 'load' },
      { do: 'release', collection: ENTRY, error: { status: 500, message: 'Server error' } },
    ],
  },
  {
    name: '02 §5.26: the early preferences',
    steps: [
      seedPrefs,
      { do: 'hold', collection: C('preferences') },
      { do: 'hold', collection: ENTRY },
      { do: 'init' },
      { do: 'release', collection: C('preferences') },
      { do: 'release', collection: ENTRY, error: { status: 502, message: 'Upstream failure' } },
      { do: 'seed', records: [{ collection: C('preferences'), rkey: 'self', cid: 'cp2', value: { ...PREFS, theme: 'light' } }] },
      { do: 'hold', collection: ENTRY },
      { do: 'load' },
      { do: 'release', collection: ENTRY },
    ],
  },
  {
    name: '02 §2.8: two clocks, the later runs; a leaked singleton',
    steps: [
      { do: 'paint', snapshot: { trackers: [SECRET_ROW], runningTimer: { trackerUri: SECRET, startedAt: at(-20), category: 'Deep', note: null } } },
      { do: 'seed', records: [{ ...PIANO, cid: 'bafypiano', value: timeTracker('Piano') }, { collection: C('timer'), rkey: 'self', cid: 'bafyt', value: timer(P, at(-10)) }] },
      { do: 'init' },
      { do: 'tick' },
      { do: 'seed', records: [{ collection: C('timer'), rkey: 'self', cid: 'bafyt2', value: timer(SECRET, at(-5)) }] },
      { do: 'load' },
      { do: 'tick' },
      { do: 'seed', records: [{ collection: C('timer'), rkey: 'self', cid: 'bafyt3', value: timer(P, iso(START - 5 * 60000 + 999)) }] },
      { do: 'load' },
      { do: 'load' },
    ],
  },
]

/** One drawn step. */
function drawStep(r, state) {
  const trackers = [R, P, O, GONE, SECRET, LOST]
  const roll = r.next()
  const when = () => at(r.pick([-90, -30, -1, 0, 5]) + r.pick([0, 0.0001, 0.5]))
  if (roll < 0.1) return { do: 'load' }
  if (roll < 0.17) {
    const collection = r.pick([ENTRY, C('time'), C('folder'), C('preferences'), C('timer'), C('checkin'), C('profile')])
    const status = r.pick([500, 503, 404, 400])
    return fail(collection, status, status === 404 ? 'Could not locate record' : `Failed ${status}`, r.chance(0.5) ? { times: 1 } : {})
  }
  if (roll < 0.2) return { do: 'clearFailures' }
  if (roll < 0.32) {
    const category = r.chance(0.3) ? r.pick(['Deep', ' Focus ', '']) : undefined
    return { do: 'startClock', tracker: r.pick(trackers), ...(category !== undefined ? { category } : {}) }
  }
  if (roll < 0.42) return { do: 'stopClock' }
  if (roll < 0.45) return { do: 'cancelClock' }
  if (roll < 0.48) return { do: r.chance(0.5) ? 'setClockCategory' : 'setClockNote', value: r.pick(['Deep', '', null]) }
  if (roll < 0.5) return { do: 'restoreClock', running: { trackerUri: r.pick([...trackers, '']), startedAt: r.chance(0.8) ? when() : 'x' } }
  if (roll < 0.58) {
    const extra = r.chance(0.3) ? { durationSeconds: r.pick([59.5, 0.4, -3, 3600]) } : {}
    return { do: 'addTimeEntry', tracker: r.pick(trackers), startedAt: when(), endedAt: r.chance(0.9) ? when() : 'x', ...(r.chance(0.4) ? { category: r.pick(['  Deep ', '', 'Scales']) } : {}), ...extra }
  }
  if (roll < 0.63) {
    const step = { do: 'editTimeEntry', tracker: r.pick([R, P, SECRET]), rkey: `tid:${r.int(1, 4)}` }
    if (r.chance(0.5)) step.startedAt = when()
    if (r.chance(0.4)) step.endedAt = when()
    if (r.chance(0.3)) step.category = r.pick(['Deep', '', null])
    if (r.chance(0.2)) step.note = r.pick(['n', null])
    return step
  }
  if (roll < 0.66) return { do: 'deleteTimeEntry', tracker: r.pick([R, P, SECRET]), rkey: `tid:${r.int(1, 4)}` }
  if (roll < 0.68) return { do: 'resolveTimerConflict', tracker: r.pick([R, P]), drop: [`tid:${r.int(1, 3)}`], ...(r.chance(0.5) ? { keep: `tid:${r.int(1, 3)}` } : {}) }
  if (roll < 0.76) return { do: 'tick' }
  if (roll < 0.84) return { do: 'wait', ms: r.pick([400, 499, 500, 1000, 60000, 600000]) }
  if (roll < 0.88) return { do: state.online ? 'offline' : 'online' }
  if (roll < 0.92) {
    return { do: 'seed', records: [{ collection: C('timer'), rkey: 'self', cid: `bafyt${r.int(1, 99)}`, value: timer(r.pick([P, R, SECRET]), when()) }] }
  }
  if (roll < 0.95) return { do: 'put', collection: C('folder'), rkey: r.pick(['3kfolderaaa22', '3kfolderbbb22']), record: folder(r.pick(['A', 'B'])) }
  return { do: 'reinit' }
}

function drawSequence(r, n) {
  const steps = []
  if (r.chance(0.5)) {
    const running = r.chance(0.5) ? { trackerUri: r.pick([SECRET, R]), startedAt: at(-r.int(1, 40)), category: null, note: null } : null
    steps.push({ do: 'paint', snapshot: { trackers: [SECRET_ROW], ...(running ? { runningTimer: running } : {}) } })
  }
  steps.push(seedTrackers)
  if (r.chance(0.4)) steps.push(seedPrefs)
  if (r.chance(0.4)) steps.push({ do: 'seed', records: [{ collection: C('timer'), rkey: 'self', cid: 'bafyt0', value: timer(r.pick([P, SECRET]), at(-r.int(1, 40))) }] })
  steps.push({ do: 'init' })
  const state = { online: true }
  const length = r.int(6, 18)
  for (let i = 0; i < length; i++) {
    const step = drawStep(r, state)
    // A sign-out and sign-in again only online, after a drain: the Swift
    // paint lays queued ops over the snapshot (00 C-43), which the JS does
    // not, so the two paint alike only with nothing queued.
    if (step.do === 'reinit') {
      if (!state.online) continue
      steps.push({ do: 'tick' }, { do: 'reset' }, { do: 'init' })
      continue
    }
    if (step.do === 'offline') state.online = false
    if (step.do === 'online') state.online = true
    steps.push(step)
  }
  return { name: `drawn ${n}`, steps }
}

/* ---- the run ------------------------------------------------------------------ */

const OUTBOX_IN_MEMORY = `
const ops = (globalThis.__storeLoadOps = new Map())
export const opKey = (did, collection, rkey, space = null) => (space ? did + '::' + space + '::' + collection + '::' + rkey : did + '::' + collection + '::' + rkey)
export async function addOp(op) { ops.set(op.key, op) }
export async function addOps(list) { for (const op of list) ops.set(op.key, op) }
export async function deleteOp(key) { ops.delete(key) }
export async function deleteOpIf(key, op) { const cur = ops.get(key); if (!cur) return; const same = op?.id != null || cur.id != null ? cur.id === op?.id : cur.ts === op?.ts; if (same) ops.delete(key) }
export async function getOps(did) { return [...ops.values()].filter((o) => o.did === did).sort((a, b) => a.ts - b.ts || (a.key < b.key ? -1 : a.key > b.key ? 1 : 0)) }
export async function getOp(key) { return ops.get(key) }
export async function countOps(did) { return (await getOps(did)).length }
`
const TOASTS = `
const T = (globalThis.__storeLoadToasts = [])
let n = 0
export const ACTION_TTL = 8000
export function pushToast(message, type = 'info') { const id = ++n; T.push({ id, message, type }); return id }
export function dismissToast(id) { const i = T.findIndex((t) => t.id === id); if (i >= 0) T.splice(i, 1) }
export function toastShowing(id) { return T.some((t) => t.id === id) }
export function holdToast() {}
export const useToasts = () => T
`
const PRIVATE = ['enqueuePut', 'known', '_flushTimer', 'setSync', 'getSync']

async function bundleStore(fail) {
  let esbuild
  try {
    esbuild = await import('esbuild')
  } catch {
    fail('esbuild is not installed. Run npm install in the repo root (Vite brings it).')
  }
  const fs = await import('node:fs')
  const entry = path.join(ROOT, STORE_JS)
  const tidPath = path.join(ROOT, 'src/utils/tid.js')
  const tidText = fs.readFileSync(tidPath, 'utf8')
  const tidLine = 'export const generateRkey = generateTid'
  if (!tidText.includes(tidLine)) fail(`src/utils/tid.js no longer has \`${tidLine}\``)
  const standIns = {
    [path.join(ROOT, 'src/state/outbox.js')]: OUTBOX_IN_MEMORY,
    [path.join(ROOT, 'src/state/toastStore.js')]: TOASTS,
    [tidPath]: tidText.replace(tidLine, 'export const generateRkey = () => globalThis.__storeLoadTid()'),
  }
  let out
  try {
    out = await esbuild.build({
      entryPoints: [entry],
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
            build.onLoad({ filter: /.*/, namespace: 'stand-in' }, (a) => ({ contents: standIns[a.path], loader: 'js', resolveDir: path.dirname(a.path) }))
            build.onLoad({ filter: /trackerStore\.js$/ }, (a) => (a.path === entry ? { contents: `${fs.readFileSync(entry, 'utf8')}\nexport { ${PRIVATE.join(', ')} }\n`, loader: 'js' } : null))
          },
        },
      ],
    })
  } catch (err) {
    fail(`${STORE_JS} did not bundle:\n${err.message}`)
  }
  return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
}

// Lets every promise the steps started settle that nothing holds: the fake
// answers at once, so a few turns of the event loop are enough.
async function settle() {
  for (let i = 0; i < 40; i++) await new Promise((r) => setImmediate(r))
}

const byCodeUnit = (a, b) => (a < b ? -1 : a > b ? 1 : 0)

async function runAll(store, sequences, fail) {
  const ops = globalThis.__storeLoadOps
  const toasts = globalThis.__storeLoadToasts
  for (const name of PRIVATE) if (!(name in store)) fail(`${STORE_JS} no longer has ${name}`)

  // The PDS: by collection, by rkey, in the order first put.
  let pds = new Map()
  let written = 0
  let rules = []
  let holds = []
  let calls = []
  let loads = 0
  let tids = []
  const errorOf = (e) => Object.assign(new Error(e.message), e.status != null ? { status: e.status } : {}, e.code != null ? { error: e.code } : {})
  const recordsOf = (collection) => [...(pds.get(collection)?.values() || [])]
  async function answer(collection) {
    const hold = holds.find((h) => h.collection === collection && !h.taken)
    if (hold) {
      hold.taken = true
      await new Promise((resolve, reject) => {
        hold.waiter = { resolve, reject }
        if (hold.outcome) hold.outcome(hold.waiter)
      })
    }
    const i = rules.findIndex((x) => x.collection === collection)
    if (i >= 0) {
      const rule = rules[i]
      if (rule.left != null && --rule.left <= 0) rules.splice(i, 1)
      throw errorOf(rule.error)
    }
  }
  const put = (collection, rkey, record) => {
    written += 1
    const list = pds.get(collection) || new Map()
    list.set(rkey, { uri: publicUri(collection, rkey), cid: `bafypreview${written}`, value: record })
    pds.set(collection, list)
  }
  const repo = {
    listRecords: async (a) => {
      if (a.collection === ENTRY) loads += 1
      await answer(a.collection)
      return { data: { records: recordsOf(a.collection) } }
    },
    getRecord: async (a) => {
      await answer(a.collection)
      const found = pds.get(a.collection)?.get(a.rkey)
      if (!found) throw Object.assign(new Error('Could not locate record'), { status: 400, error: 'RecordNotFound' })
      return { data: found }
    },
    putRecord: async (a) => {
      calls.push({ kind: 'put', collection: a.collection, rkey: a.rkey })
      put(a.collection, a.rkey, a.record)
      return { data: { uri: publicUri(a.collection, a.rkey), cid: `bafypreview${written}` } }
    },
    deleteRecord: async (a) => {
      calls.push({ kind: 'delete', collection: a.collection, rkey: a.rkey })
      pds.get(a.collection)?.delete(a.rkey)
      return { data: {} }
    },
  }
  // A write into a space is counted as PreviewStoreServices counts it, and
  // kept nowhere: no load here reads a space.
  const spaceWrite = (kind) => async (a) => {
    calls.push({ kind, collection: a.collection, rkey: a.rkey, space: a.space })
    if (kind === 'put') written += 1
    return { data: {} }
  }
  const agent = { com: { atproto: { repo, space: { putRecord: spaceWrite('put'), deleteRecord: spaceWrite('delete') } } } }

  // The clock, the timers and localStorage, the exporter's while it runs.
  const RealDate = Date
  const realSetTimeout = globalThis.setTimeout
  const realClearTimeout = globalThis.clearTimeout
  const storage0 = Object.getOwnPropertyDescriptor(globalThis, 'localStorage')
  const nav0 = Object.getOwnPropertyDescriptor(globalThis, 'navigator')
  let now = START
  class Pinned extends RealDate {
    constructor(...a) {
      super(...(a.length ? a : [now]))
    }
    static now() {
      return now
    }
  }
  let timers = []
  let timerSeq = 0
  let storage = new Map()
  const localStorage = {
    getItem: (k) => (storage.has(k) ? storage.get(k) : null),
    setItem: (k, v) => storage.set(k, String(v)),
    removeItem: (k) => storage.delete(k),
  }

  // A step's `rkey` of `tid:n` is the n-th TID the sequence handed out.
  const rkeyOf = (rkey) => (rkey?.startsWith('tid:') ? TIDS[Number(rkey.slice(4)) - 1] : rkey)
  const trackerOf = (uri) => store.getTrackerState().trackers.find((t) => t.uri === uri) || { uri, rkey: uri.split('/').pop(), substrate: uri.split('/').at(-2) === C('time') ? 'time' : 'number', value: {} }
  const entryOf = (uri, rkey) => (store.getTrackerState().entriesByTracker[uri] || []).find((e) => e.rkey === rkeyOf(rkey)) || { rkey: rkeyOf(rkey), value: {} }
  const plain = (v) => (v == null ? null : JSON.parse(JSON.stringify(v)))
  const ok = (v) => (v == null ? null : { ok: v.ok, ...(v.rkey ? { rkey: v.rkey } : {}) })
  const row = (r) => (r ? { uri: r.uri, cid: r.cid || null, value: r.value } : null)

  let last = {}
  // The keys that changed since the step before (every key on a first step).
  const delta = (seen) => {
    const changed = {}
    for (const [k, v] of Object.entries(seen)) if (JSON.stringify(v) !== JSON.stringify(last[k])) changed[k] = v
    last = seen
    return changed
  }
  const observe = () => {
    const s = store.getTrackerState()
    const entries = {}
    for (const uri of Object.keys(s.entriesByTracker).sort(byCodeUnit)) entries[uri] = s.entriesByTracker[uri].map((e) => ({ rkey: e.rkey, value: e.value }))
    const queued = [...ops.values()]
      .filter((o) => o.did === ME)
      .sort((a, b) => a.ts - b.ts || byCodeUnit(a.key, b.key))
      .map((o) => ({ key: o.key, type: o.type, ...(o.type === 'put' ? { record: o.record } : {}) }))
    return {
      status: s.status,
      retrying: s.retrying,
      error: s.error,
      loadedAt: s.loadedAt == null ? null : iso(s.loadedAt),
      settledAt: s.settledAt == null ? null : iso(s.settledAt),
      trackers: s.trackers.map((t) => t.uri),
      entries,
      folders: s.folders.map((f) => f.uri),
      preferences: row(s.preferences),
      progress: row(s.progress),
      known: [...store.known].sort(byCodeUnit),
      running: plain(s.runningTimer),
      conflicts: [...s.timerConflicts].sort((a, b) => byCodeUnit(a.trackerUri, b.trackerUri)),
      queued,
      toasts: toasts.map((t) => ({ message: t.message, kind: t.type })),
      calls,
      loads,
    }
  }

  const out = []
  try {
    globalThis.Date = Pinned
    globalThis.setTimeout = (fn, ms) => {
      const id = ++timerSeq
      timers.push({ id, fn, ms })
      return { id }
    }
    globalThis.clearTimeout = (t) => {
      timers = timers.filter((x) => x.id !== t?.id)
    }
    Object.defineProperty(globalThis, 'localStorage', { value: localStorage, configurable: true, writable: true })
    globalThis.__storeLoadTid = () => {
      const next = tids.shift()
      if (next == null) fail('a sequence drew more TIDs than the fixture hands out')
      return next
    }
    for (const seq of sequences) {
      store.resetTrackers()
      await settle()
      ops.clear()
      toasts.length = 0
      timers = []
      now = START
      pds = new Map()
      written = 0
      rules = []
      holds = []
      storage = new Map()
      tids = [...TIDS]
      last = {}
      Object.defineProperty(globalThis, 'navigator', { value: { onLine: true }, configurable: true, writable: true })
      store.setSync({ online: true, pending: 0, syncing: false })
      const steps = []
      // The JS's optimistic entry row (`{ rkey, value }`) names no space, so
      // a load's overlay (02 §2.6 `isIt`) takes a space tracker's entry for a
      // public one: its queued put lists it twice, and a public delete of the
      // same key takes it out. The Swift row has its space-form URI (00 §3.3)
      // and is neither. So before a load with such an op queued, the run
      // drains, as a `tick` step of its own (02, Build corrections).
      const spaceRows = () => {
        const keys = new Set()
        for (const [uri, list] of Object.entries(store.getTrackerState().entriesByTracker)) {
          if (uri.includes('/space/')) for (const e of list) keys.add(e.rkey)
        }
        return keys
      }
      const confusable = () => {
        const rows = spaceRows()
        return [...ops.values()].some((o) => o.did === ME && o.collection === ENTRY && ((o.type === 'put' && o.space) || rows.has(o.rkey)))
      }
      const plan = [...seq.steps]
      for (let n = 0; n < plan.length; n++) {
        const step = plan[n]
        if (step.do === 'load' && globalThis.navigator.onLine && confusable()) {
          plan.splice(n, 0, { do: 'tick' })
          n -= 1
          continue
        }
        calls = []
        loads = 0
        let result
        switch (step.do) {
          case 'seed':
            for (const r of step.records) {
              const list = pds.get(r.collection) || new Map()
              list.set(r.rkey, { uri: publicUri(r.collection, r.rkey), cid: r.cid ?? null, value: r.value })
              pds.set(r.collection, list)
            }
            break
          case 'paint':
            storage.set(`tracker-cache-v2-${ME}`, JSON.stringify(step.snapshot))
            break
          case 'init':
            store.initTrackers(agent, ME, 'me.test')
            break
          case 'reset':
            store.resetTrackers()
            break
          case 'load':
            store.load().catch(() => {})
            break
          case 'fail':
            rules.push({ collection: step.collection, error: step.error, left: step.times ?? null })
            break
          case 'clearFailures':
            rules = []
            break
          case 'hold':
            holds.push({ collection: step.collection, taken: false, waiter: null, outcome: null })
            break
          case 'release': {
            const hold = holds.find((h) => h.collection === step.collection)
            if (!hold) fail(`${seq.name}: nothing held for ${step.collection}`)
            holds.splice(holds.indexOf(hold), 1)
            hold.outcome = (w) => (step.error ? w.reject(errorOf(step.error)) : w.resolve())
            if (hold.waiter) hold.outcome(hold.waiter)
            break
          }
          case 'offline':
            globalThis.navigator.onLine = false
            break
          case 'online':
            globalThis.navigator.onLine = true
            break
          case 'wait':
            now += step.ms
            break
          case 'tick': {
            const due = timers.filter((t) => t.ms === 200)
            timers = timers.filter((t) => t.ms !== 200)
            for (const t of due) t.fn()
            break
          }
          case 'put':
            await store.enqueuePut(step.collection, step.rkey, step.record, null)
            break
          case 'startClock':
            result = ok(await store.startClock(trackerOf(step.tracker), { category: step.category, note: step.note }))
            break
          case 'stopClock':
            result = ok(await store.stopClock())
            break
          case 'cancelClock':
            await store.cancelClock()
            break
          case 'settleLocalClock':
            result = await store.settleLocalClock()
            break
          case 'restoreClock':
            result = ok(await store.restoreClock(step.running))
            break
          case 'setClockCategory':
            store.setClockCategory(step.value)
            break
          case 'setClockNote':
            store.setClockNote(step.value)
            break
          case 'addTimeEntry': {
            const { startedAt, endedAt, category, note, durationSeconds } = step
            result = ok(await store.addTimeEntry(trackerOf(step.tracker), { startedAt, endedAt, category, note, durationSeconds }))
            break
          }
          case 'editTimeEntry': {
            const opts = {}
            for (const k of ['startedAt', 'endedAt', 'category', 'note']) if (k in step) opts[k] = step[k]
            result = ok(await store.editTimeEntry(trackerOf(step.tracker), entryOf(step.tracker, step.rkey), opts))
            break
          }
          case 'deleteTimeEntry':
            await store.deleteTimeEntry(trackerOf(step.tracker), entryOf(step.tracker, step.rkey))
            break
          case 'resolveTimerConflict':
            result = ok(await store.resolveTimerConflict(step.tracker, step.drop.map(rkeyOf), step.keep ? { keep: rkeyOf(step.keep) } : {}))
            break
          default:
            fail(`unknown step ${step.do}`)
        }
        await settle()
        steps.push({ ...step, ...(result === undefined ? {} : { result }), after: delta(observe()) })
      }
      // Nothing may stay held past its sequence.
      if (holds.length) fail(`${seq.name}: a read is still held`)
      out.push({ name: seq.name, steps })
    }
  } finally {
    store.resetTrackers()
    globalThis.Date = RealDate
    globalThis.setTimeout = realSetTimeout
    globalThis.clearTimeout = realClearTimeout
    delete globalThis.__storeLoadTid
    if (storage0) Object.defineProperty(globalThis, 'localStorage', storage0)
    else delete globalThis.localStorage
    if (nav0) Object.defineProperty(globalThis, 'navigator', nav0)
    else delete globalThis.navigator
  }
  return out
}

async function steps(load, fail, { times, seed }) {
  const store = await bundleStore(fail)
  const sequences = [...AWKWARD]
  for (let t = 0; t < times; t++) {
    const r = random(0x10ad + seed + t)
    for (let i = 0; i < 24; i++) sequences.push(drawSequence(r, sequences.length - AWKWARD.length))
  }
  return {
    about:
      'trackerStore.js bundled (its outbox in memory in IndexedDB order, its toasts recorded, generateRkey the fixture\'s tids, setTimeout, Date.now and localStorage the exporter\'s), signed in as did:plc:me with a fake agent over a PDS in memory; each sequence starts from resetTrackers, online, with an empty PDS. Steps and what each records: see ios/Tools/trackerkit-data/store-load.mjs.',
    did: ME,
    start: new Date(START).toISOString(),
    tids: TIDS,
    sequences: await runAll(store, sequences, fail),
  }
}

const FIXTURES = { 'js-store-load-steps': steps }

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, build] of Object.entries(FIXTURES)) fixture(name, () => build(load, fail, ONCE), { zone: LONDON, depth: 4 })
}

/**
 * A larger comparison than the committed one: `times` as many drawn
 * sequences, from seeds moved on by `seed`. Nothing here writes a file. A
 * script outside the repo imports this, writes the answer as
 * `js-store-load-steps.json` into a scratch folder, and runs the Swift suite
 * with TRACKERKIT_STORE_LOAD_FIXTURES naming that folder
 * (JSStoreLoadFixture.swift).
 */
export const names = Object.keys(FIXTURES)
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name](load, fail, { times, seed })
}
