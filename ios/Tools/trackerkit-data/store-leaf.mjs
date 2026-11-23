// F-store-leaf (02 §1.17, §2.22 to §2.24; unit 3h of K3.3): what the web's own
// small stores do, step by step, so the Swift ports (Store/ToastCenter.swift,
// SyncStatus.swift, CelebrationCenter.swift, ShareLedger.swift and the state
// half of SpaceStore.swift) are checked against the JS one step at a time.
//
//   js-store-leaf-toasts.json       state/toastStore.js: pushToast, holdToast, dismissToast, and which toasts are up
//                                   after each step, with time moved by hand
//   js-store-leaf-sync.json         state/syncStore.js: setSync and the state after each step, with time moved by hand
//   js-store-leaf-celebration.json  state/celebrationStore.js: celebrate, retractCelebration, clearCelebration,
//                                   holdCelebrations and its releases, and the state after each step
//   js-store-leaf-share.json        state/shareStore.js over a localStorage of its own: every answer, and the texts
//                                   it left
//   js-store-leaf-spaces.json       state/spaceStore.js: what initSpaces paints from each cached text before it reads
//                                   the network, allSpaceUris, the text writeCache writes back, resetSpaces
//
// Every sequence is either on a list of awkward ones or drawn from a seeded
// generator (mulberry32), so a second run writes the same bytes. Nothing
// reads the clock or Math.random: while a store's steps run, `setTimeout`,
// `clearTimeout` and `Date.now` are a clock this file moves (`advance`), and
// localStorage is a Map.
//
// How a store is loaded. Each imports React for its hook, so it is bundled
// (esbuild) with `react` replaced by a `useSyncExternalStore` that answers
// the snapshot, which is how `useToasts()` reads the list here. Each store's
// state is its module's, so every sequence gets a module of its own.
// spaceStore.js keeps `writeCache` private: its bundle exports it as well,
// unchanged. Nothing else of any store is altered.
//
// How values are spelled, because JSON cannot hold them all:
// - an argument the JS was not given (`undefined`) is a key left out; `null`
//   is null (a toast's `ttl: null` is no timer, a missing `ttl` the default);
// - `every` (shareStore) is the 16 hex digits of the double's bits, so it
//   can be NaN, an infinity or -0;
// - a `stored` text that is missing (`getItem` answers null) is a key left
//   out;
// - a celebration's payload, and a shareStore step's account and tracker,
//   are named by their place in a list at the top of the file.
//
// What is left out on purpose:
// - toasts: a `ttl` that is NaN or a fraction of a millisecond (a Swift
//   `Duration` is the app's `.milliseconds(n)`), and one past 2^31 - 1 ms,
//   which a browser's `setTimeout` runs at once;
// - celebrations: a payload with a key `id` (the JS overwrites it with the
//   celebration's id; the Swift keeps the id beside the payload);
// - shareStore: a stored text the JS throws on (`null`, a number, an object
//   with no `counts` when a log is counted) and a count that is not a whole
//   number (`"3"`, 2.5), to which the JS adds 1 as it would to anything.
//   Only this store writes the key; the Swift reads all of these as empty,
//   which its own tests say;
// - spaceStore: a cache whose `personal` is truthy and not a string, whose
//   `groups` is truthy and not a list of `{ uri, authority, skey, mine }`
//   with three strings and a boolean, or whose `labelsBySpace` is truthy and
//   not an object of strings and nulls. The JS paints whatever is there and
//   fails later (`groups.map`); only this store writes the cache, and the
//   Swift reads those loosely, which its own tests say.
// The Swift suites that read these are SmallStoresTests, SharingStoreTests
// and SpaceStoreTests, through JSStoreLeafFixture.

import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')
const NS = 'to.atpota.tracker'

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

// How much is drawn. The committed files are one helping from the seeds as
// they are written; `build` below can ask for more, from other seeds.
const ONCE = { times: 1, seed: 0 }

// The 16 hex digits of a double's bits.
function bits(x) {
  const view = new DataView(new ArrayBuffer(8))
  view.setFloat64(0, x)
  return view.getBigUint64(0).toString(16).padStart(16, '0')
}

/* ---- loading a store -------------------------------------------------------- */

const REACT = `
export const useSyncExternalStore = (subscribe, getSnapshot) => getSnapshot()
export const useEffect = () => {}
`

// The store's own source, bundled, as text. `append` is added to the end of
// the store's file (an export of something it keeps private).
async function bundle(rel, fail, append = '') {
  let esbuild
  try {
    esbuild = await import('esbuild')
  } catch {
    fail('esbuild is not installed. Run npm install in the repo root (Vite brings it).')
  }
  const entry = path.join(ROOT, rel)
  try {
    const out = await esbuild.build({
      entryPoints: [entry],
      bundle: true,
      write: false,
      format: 'esm',
      platform: 'node',
      logLevel: 'silent',
      // As in a browser that is online when the page loads.
      define: { 'navigator.onLine': 'true', 'import.meta.env': '{}' },
      plugins: [
        {
          name: 'store-leaf',
          setup(build) {
            build.onResolve({ filter: /^react$/ }, () => ({ path: 'react', namespace: 'react-stub' }))
            build.onLoad({ filter: /.*/, namespace: 'react-stub' }, () => ({ contents: REACT, loader: 'js' }))
            if (append) {
              build.onLoad({ filter: /\.js$/ }, (args) => (args.path === entry ? { contents: fs.readFileSync(entry, 'utf8') + append, loader: 'js' } : null))
            }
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

/* ---- a clock moved by hand ---------------------------------------------------- */

// Runs `fn(clock)` with `setTimeout`, `clearTimeout` and `Date.now` standing
// for a clock that only `clock.advance(ms)` moves, and puts the real ones
// back. `fn` must not await: nothing else may see these.
//
// A timer runs when the clock reaches its time, the earliest first and, of
// two for the same millisecond, the one set first; while it runs,
// `Date.now()` is the timer's time. A delay below 0 is 0, as in a browser.
function byHand(fn) {
  const real = { setTimeout: globalThis.setTimeout, clearTimeout: globalThis.clearTimeout, now: Date.now }
  let now = Date.UTC(2026, 9, 18, 19, 20)
  let made = 0
  const timers = new Map()
  globalThis.setTimeout = (run, ms) => {
    made += 1
    timers.set(made, { at: now + Math.max(0, Number(ms) || 0), run })
    return made
  }
  globalThis.clearTimeout = (id) => {
    timers.delete(id)
  }
  Date.now = () => now
  const advance = (ms) => {
    const end = now + ms
    for (;;) {
      let due = null
      for (const [id, t] of timers) if (t.at <= end && (!due || t.at < due.at)) due = { id, ...t }
      if (!due) break
      timers.delete(due.id)
      now = Math.max(now, due.at)
      due.run()
    }
    now = end
  }
  try {
    return fn({ advance })
  } finally {
    globalThis.setTimeout = real.setTimeout
    globalThis.clearTimeout = real.clearTimeout
    Date.now = real.now
  }
}

/* ---- toastStore ------------------------------------------------------------------ */

const TOAST_WORDS = ['Saved', 'Unblocked @sam.', 'Signed out', 'Couldn’t queue an offline change.', 'Level 7 · Sapling', 'Shared to Bluesky', '']
const TOAST_TYPES = [undefined, 'info', 'success', 'error']
const TOAST_TTLS = [undefined, undefined, undefined, null, 0, 1, 40, 100, 1000, 2500, 3500, 6000, 7999, 8000, 8001, 12000, -5]
const TOAST_LABELS = ['Undo', 'See it']
const TOAST_WAITS = [0, 1, 10, 39, 40, 41, 60, 90, 100, 500, 999, 1000, 2500, 3499, 3500, 3501, 4500, 7999, 8000, 8001, 12000, 20000]

const push = (message, rest = {}) => ({ do: 'push', message, ...rest })
const hold = (id, held) => ({ do: 'hold', id, held })
const dismiss = (id) => ({ do: 'dismiss', id })
const advance = (ms) => ({ do: 'advance', ms })

// The awkward ones. The first is check-shell's group, its sleeps as steps.
const TOAST_LISTED = [
  {
    name: 'check-shell: a toast waits while held, and an action buys time',
    steps: [
      push('Saved', { type: 'info', ttl: 40 }), hold(1, true), advance(90), hold(1, false), advance(90),
      push('Unblocked @sam.', { type: 'info', ttl: 40, action: 'Undo' }), advance(90), dismiss(2), hold(2, true), hold(2, false),
      push('Signed out', { type: 'info', ttl: 0 }), hold(3, true), hold(3, false), advance(20), dismiss(3),
    ],
  },
  { name: 'the defaults: a plain notice, gone at 3500 ms', steps: [push('Saved'), advance(3499), advance(1)] },
  { name: 'ids count from 1, and a toast with no ttl stays', steps: [push('a'), push('b', { ttl: null }), push('c', { ttl: 0 }), advance(3500), advance(100000), dismiss(2), dismiss(3)] },
  { name: 'held, it keeps what it had left', steps: [push('Saved', { ttl: 100 }), advance(30), hold(1, true), advance(1000), hold(1, false), advance(69), advance(1)] },
  { name: 'held twice is held once, and so is let go', steps: [push('Saved', { ttl: 100 }), advance(30), hold(1, true), advance(10), hold(1, true), advance(10), hold(1, false), advance(10), hold(1, false), advance(59), advance(1)] },
  { name: 'held in its last millisecond', steps: [push('Saved', { ttl: 100 }), advance(99), hold(1, true), advance(500), hold(1, false), advance(0), advance(1)] },
  { name: 'held, let go and held again', steps: [push('Saved', { ttl: 100 }), advance(40), hold(1, true), advance(5), hold(1, false), advance(40), hold(1, true), advance(5), hold(1, false), advance(19), advance(1)] },
  { name: 'an action buys time only up to 8000 ms', steps: [push('a', { ttl: 40, action: 'Undo' }), push('b', { ttl: 12000, action: 'See it' }), advance(7999), advance(1), advance(3999), advance(1)] },
  { name: 'an action with no ttl buys nothing: the toast stays', steps: [push('a', { ttl: null, action: 'Undo' }), push('b', { ttl: 0, action: 'Undo' }), advance(100000), hold(1, true), hold(1, false), advance(100000)] },
  { name: 'a ttl below nothing', steps: [push('a', { ttl: -5 }), push('b', { ttl: -5, action: 'Undo' }), advance(0), advance(7999), advance(1)] },
  { name: 'a ttl below nothing, held before it goes', steps: [push('a', { ttl: -5 }), hold(1, true), advance(100), hold(1, false), advance(0)] },
  { name: 'a toast that is not there', steps: [dismiss(1), hold(1, true), hold(7, false), push('a', { ttl: 40 }), dismiss(7), hold(7, true), advance(40), dismiss(1), hold(1, true), hold(1, false)] },
  { name: 'dismissed while held', steps: [push('a', { ttl: 40 }), hold(1, true), dismiss(1), hold(1, false), advance(1000), push('b', { ttl: 40 }), advance(40)] },
  { name: 'each kind, and no close button', steps: [push('a', { type: 'success', ttl: 2500 }), push('b', { type: 'error' }), push('c', { type: 'info', ttl: 0, dismissible: false }), push('d', { dismissible: true }), advance(2500), advance(1000)] },
  { name: 'two that go in the same millisecond', steps: [push('a', { ttl: 100 }), push('b', { ttl: 100 }), advance(99), advance(1)] },
  { name: 'the later one first', steps: [push('a', { ttl: 1000 }), advance(100), push('b', { ttl: 40 }), advance(40), advance(859), advance(1)] },
]

function drawnToasts(r) {
  const steps = []
  let pushed = 0
  const anId = () => (pushed && r.chance(0.93) ? r.int(1, pushed) : r.int(0, pushed + 2))
  const count = r.int(4, 14)
  while (steps.length < count) {
    const roll = r.next()
    if (!pushed || roll < 0.3) {
      pushed += 1
      steps.push(push(r.pick(TOAST_WORDS), { type: r.pick(TOAST_TYPES), ttl: r.pick(TOAST_TTLS), action: r.chance(0.3) ? r.pick(TOAST_LABELS) : undefined, dismissible: r.pick([undefined, undefined, true, false]) }))
    } else if (roll < 0.55) steps.push(hold(anId(), r.chance(0.55)))
    else if (roll < 0.65) steps.push(dismiss(anId()))
    else steps.push(advance(r.pick(TOAST_WAITS)))
  }
  return steps
}

async function toastsFixture(load, fail, more = ONCE) {
  const text = await bundle('src/state/toastStore.js', fail)
  const run = async (name, steps) => {
    const store = await instance(text)
    return byHand((clock) => ({
      name,
      steps: steps.map((step) => {
        let made
        if (step.do === 'push') {
          const action = step.action ? { label: step.action, onAction() {} } : undefined
          const options = step.dismissible === undefined ? undefined : { dismissible: step.dismissible }
          const id = store.pushToast(step.message, step.type, step.ttl, action, options)
          const toast = store.useToasts().find((t) => t.id === id)
          if (!toast || toast.message !== step.message || (toast.action?.label ?? undefined) !== step.action) fail(`toasts: ${name}: the toast pushed is not in the list as it was pushed`)
          made = { id, toast: { kind: toast.type, dismissible: toast.dismissible } }
        } else if (step.do === 'hold') store.holdToast(step.id, step.held)
        else if (step.do === 'dismiss') store.dismissToast(step.id)
        else clock.advance(step.ms)
        const up = store.useToasts().map((t) => t.id)
        if (up.some((id) => !store.toastShowing(id))) fail(`toasts: ${name}: toastShowing disagrees with the list`)
        return { ...step, ...made, up }
      }),
    }))
  }
  const sequences = []
  for (const s of TOAST_LISTED) sequences.push(await run(s.name, s.steps))
  const r = random(0x70a57 + more.seed)
  for (let n = 0; n < 110 * more.times; n++) sequences.push(await run(`drawn ${n + 1}`, drawnToasts(r)))
  const store = await instance(text)
  return { actionTTL: store.ACTION_TTL, sequences }
}

/* ---- syncStore --------------------------------------------------------------------- */

const SYNC_WAITS = [0, 1, 500, 1500, 2999, 3000, 3001, 3050, 6000]
const set = (patch) => ({ do: 'set', ...patch })

// The first is check-shell's group ("syncStore · waited"), its sleep a step.
const SYNC_LISTED = [
  {
    name: 'check-shell: waited',
    steps: [set({ pending: 0, syncing: false }), set({ pending: 1 }), set({ pending: 0 }), set({ pending: 1 }), set({ syncing: true }), set({ online: false }), advance(3050), set({ online: true, pending: 0, syncing: false })],
  },
  { name: 'check-shell: the online flag follows the browser', steps: [set({ online: true }), set({ online: false }), set({ online: true })] },
  { name: 'a busy spell is timed from its first busy set', steps: [set({ pending: 1 }), advance(2000), set({ pending: 2 }), advance(999), advance(1)] },
  { name: 'a break starts the wait again', steps: [set({ pending: 1 }), advance(2999), set({ pending: 0 }), set({ pending: 1 }), advance(2999), advance(1)] },
  { name: 'a flush alone is busy', steps: [set({ syncing: true }), advance(3000), set({ syncing: false }), set({ syncing: true }), advance(2999), advance(1)] },
  { name: 'waited stays while it is busy, and goes the moment it is not', steps: [set({ pending: 3 }), advance(3000), set({ pending: 2 }), set({ syncing: true }), advance(10000), set({ pending: 0 }), set({ syncing: false }), set({ pending: 1 }), advance(2999)] },
  { name: 'offline is not busy', steps: [set({ online: false }), advance(10000), set({ pending: 1 }), advance(3000)] },
  { name: 'fewer than none is not busy', steps: [set({ pending: -1 }), advance(3000), set({ pending: -1, syncing: true }), advance(3000)] },
  { name: 'a patch of nothing', steps: [set({}), set({ pending: 1 }), set({}), advance(3000), set({})] },
]

function drawnSync(r) {
  const steps = []
  const count = r.int(4, 12)
  while (steps.length < count) {
    if (r.chance(0.35)) {
      steps.push(advance(r.pick(SYNC_WAITS)))
      continue
    }
    const patch = {}
    if (r.chance(0.25)) patch.online = r.chance(0.5)
    if (r.chance(0.6)) patch.pending = r.pick([0, 0, 0, 1, 1, 2, 5, -1])
    if (r.chance(0.4)) patch.syncing = r.chance(0.5)
    steps.push(set(patch))
  }
  return steps
}

async function syncFixture(load, fail, more = ONCE) {
  const text = await bundle('src/state/syncStore.js', fail)
  const run = async (name, steps) => {
    const store = await instance(text)
    const first = { ...store.getSync() }
    if (first.online !== true || first.pending !== 0 || first.syncing !== false || first.waited !== false) fail(`sync: ${name}: the store did not start online, with nothing queued`)
    return byHand((clock) => ({
      name,
      steps: steps.map((step) => {
        if (step.do === 'set') {
          const { do: _, ...patch } = step
          store.setSync(patch)
        } else clock.advance(step.ms)
        const { online, pending, syncing, waited } = store.getSync()
        return { ...step, state: { online, pending, syncing, waited } }
      }),
    }))
  }
  const sequences = []
  for (const s of SYNC_LISTED) sequences.push(await run(s.name, s.steps))
  const r = random(0x5a11c + more.seed)
  for (let n = 0; n < 110 * more.times; n++) sequences.push(await run(`drawn ${n + 1}`, drawnSync(r)))
  const store = await instance(text)
  return { waitMs: store.WAIT_MS, sequences }
}

/* ---- celebrationStore ---------------------------------------------------------------- */

const PAYLOADS = [
  { title: 'Goal reached · Stretch', kind: 'goal' },
  { title: 'Goal reached · Water', kind: 'goal' },
  { title: 'Project complete', kind: 'project' },
  { title: '30 days · Run', kind: 'streak' },
  { title: '', kind: 'goal' },
  {},
]
// A step names its payload by its place in this list, and so does the state.
const celebrate = (payload) => ({ do: 'celebrate', payload: PAYLOADS.indexOf(payload) })
const retract = (id) => ({ do: 'retract', id })
const clear = () => ({ do: 'clear' })
const holdAll = () => ({ do: 'hold' })
const release = (hold) => ({ do: 'release', hold })

// The first is check-shell's group; the next three are 02 §5.22's.
const CELEBRATION_LISTED = [
  { name: 'check-shell: retractCelebration', steps: [celebrate(PAYLOADS[0]), retract(1), celebrate(PAYLOADS[1]), clear(), retract(2), holdAll(), celebrate(PAYLOADS[2]), retract(3), release(0)] },
  { name: 'during a hold only the last one waits', steps: [holdAll(), celebrate(PAYLOADS[0]), celebrate(PAYLOADS[1]), release(0), release(0)] },
  { name: 'holds nest: the last release says it', steps: [holdAll(), holdAll(), celebrate(PAYLOADS[0]), release(0), release(0), release(1), release(1)] },
  { name: 'a hold keeps what was pending before it', steps: [celebrate(PAYLOADS[0]), holdAll(), release(0), holdAll(), celebrate(PAYLOADS[1]), release(1)] },
  { name: 'taking back the one before the last', steps: [holdAll(), celebrate(PAYLOADS[0]), celebrate(PAYLOADS[1]), retract(1), release(0)] },
  { name: 'taking back the pending one during a hold', steps: [celebrate(PAYLOADS[0]), holdAll(), retract(1), celebrate(PAYLOADS[1]), retract(1), release(0)] },
  { name: 'an id never given, and none', steps: [retract(null), retract(99), retract(0), celebrate(PAYLOADS[3]), retract(null), retract(99), clear(), retract(1), retract(1)] },
  { name: 'clearing with nothing pending', steps: [clear(), celebrate(PAYLOADS[5]), clear(), clear(), holdAll(), clear(), celebrate(PAYLOADS[4]), clear(), release(0)] },
]

function drawnCelebration(r) {
  const steps = []
  let made = 0
  let holds = 0
  const count = r.int(4, 14)
  while (steps.length < count) {
    const roll = r.next()
    if (roll < 0.3) {
      made += 1
      steps.push(celebrate(r.pick(PAYLOADS)))
    } else if (roll < 0.5) steps.push(retract(r.chance(0.1) ? null : made && r.chance(0.85) ? r.int(1, made) : r.int(0, made + 2)))
    else if (roll < 0.62) steps.push(clear())
    else if (roll < 0.8 || !holds) {
      holds += 1
      steps.push(holdAll())
    } else steps.push(release(r.int(0, holds - 1)))
  }
  return steps
}

async function celebrationFixture(load, fail, more = ONCE) {
  const text = await bundle('src/state/celebrationStore.js', fail)
  const run = async (name, steps) => {
    const store = await instance(text)
    const releases = []
    return {
      name,
      steps: steps.map((step) => {
        let made
        if (step.do === 'celebrate') made = { id: store.celebrate(PAYLOADS[step.payload]) }
        else if (step.do === 'retract') store.retractCelebration(step.id)
        else if (step.do === 'clear') store.clearCelebration()
        else if (step.do === 'hold') releases.push(store.holdCelebrations())
        else releases[step.hold]()
        const { pending, held, retracted } = store.getCelebration()
        let waiting = null
        if (pending) {
          const { id, ...payload } = pending
          waiting = { id, payload: PAYLOADS.findIndex((p) => JSON.stringify(p) === JSON.stringify(payload)) }
          if (waiting.payload < 0) fail(`celebration: ${name}: the pending payload is none of the list`)
        }
        return { ...step, ...made, state: { pending: waiting, held, retracted } }
      }),
    }
  }
  const sequences = []
  for (const s of CELEBRATION_LISTED) sequences.push(await run(s.name, s.steps))
  const r = random(0xce1eb + more.seed)
  for (let n = 0; n < 110 * more.times; n++) sequences.push(await run(`drawn ${n + 1}`, drawnCelebration(r)))
  return { payloads: PAYLOADS, sequences }
}

/* ---- shareStore ------------------------------------------------------------------------ */

const ME = 'did:plc:me'
const MIRA = 'did:plc:mira'
const RUN = `at://${ME}/${NS}.number/run1`
const READ = `at://${ME}/${NS}.list/read1`
const WATER = `at://${ME}/${NS}.number/water1`
// A step names its account and its tracker by their places in these lists.
const SHARE_DIDS = [ME, MIRA, '']
const SHARE_URIS = [RUN, READ, WATER, '']
const SHARE_EVENTS = ['goal', 'record', 'streak-7', 'streak-30', '']
const SHARE_EVERY = [undefined, undefined, 1, 2, 3, 3, 5, 0, -0, 2.9, 0.5, 1.5, -1, -2.5, NaN, Infinity, -Infinity, 1e9, 2 ** 53]

const who = (did, uri) => ({ did: SHARE_DIDS.indexOf(did), uri: SHARE_URIS.indexOf(uri) })
const bump = (did, uri, every) => ({ do: 'bump', ...who(did, uri), every: every === undefined ? undefined : bits(every) })
const has = (did, uri) => ({ do: 'has', ...who(did, uri) })
const mark = (did, uri) => ({ do: 'mark', ...who(did, uri) })
const fired = (did, uri, event) => ({ do: 'fired', ...who(did, uri), event })
const latch = (did, uri, event) => ({ do: 'latch', ...who(did, uri), event })

// Texts the store could have left for an account, and ones it reads as
// nothing.
const SHARE_STORED = [
  undefined, undefined, undefined, '', 'not json', '{"counts":',
  '{"counts":{},"posted":{}}',
  JSON.stringify({ counts: { [RUN]: 2 }, posted: {} }),
  JSON.stringify({ counts: { [RUN]: 5, [READ]: 1 }, posted: { [RUN]: true } }),
  JSON.stringify({ counts: { [RUN]: 8 }, posted: { [RUN]: true, [READ]: true }, milestones: { [`${RUN}::goal`]: true, [`${READ}::streak-7`]: true } }),
  JSON.stringify({ counts: { [RUN]: 0, [READ]: -1, [WATER]: -4 }, posted: {} }),
  JSON.stringify({ counts: { [RUN]: 2999999 }, posted: { [RUN]: false, [READ]: 0, [WATER]: 'yes' }, milestones: { [`${RUN}::goal`]: null, [`${RUN}::record`]: 1 } }),
  JSON.stringify({ counts: {}, posted: {}, version: 2, note: { kept: ['as', 'it', 'is'] } }),
  JSON.stringify({ counts: { [RUN]: 1 } }),
  JSON.stringify({ posted: { [RUN]: true }, counts: { [READ]: 3 }, milestones: {} }),
]

// The second is 02 §5.15's.
const SHARE_LISTED = [
  { name: 'a first log', stored: {}, steps: [has(ME, RUN), bump(ME, RUN), has(ME, RUN), mark(ME, RUN), has(ME, RUN), has(ME, READ), has(MIRA, RUN)] },
  { name: '02 §5.15: every 3, every 0, every 2.9', stored: {}, steps: [bump(ME, RUN, 3), bump(ME, RUN, 3), bump(ME, RUN, 3), bump(ME, READ, 0), bump(ME, READ, 0), bump(ME, WATER, 2.9), bump(ME, WATER, 2.9), bump(ME, WATER, 2.9), bump(ME, WATER, 2.9)] },
  { name: 'no account, or no tracker', stored: {}, steps: [bump('', RUN), bump(ME, ''), bump('', ''), mark('', RUN), mark(ME, ''), latch('', RUN, 'goal'), latch(ME, '', 'goal'), has('', RUN), has(ME, ''), fired('', RUN, 'goal'), fired(ME, '', 'goal')] },
  { name: 'a milestone fires once', stored: {}, steps: [fired(ME, RUN, 'goal'), latch(ME, RUN, 'goal'), fired(ME, RUN, 'goal'), fired(ME, RUN, 'streak-7'), fired(ME, READ, 'goal'), latch(ME, RUN, 'streak-7'), latch(ME, RUN, ''), fired(ME, RUN, ''), has(ME, RUN)] },
  { name: 'each account its own', stored: {}, steps: [bump(ME, RUN, 2), bump(MIRA, RUN, 2), bump(ME, RUN, 2), mark(MIRA, RUN), has(ME, RUN), has(MIRA, RUN), latch(ME, RUN, 'goal'), fired(MIRA, RUN, 'goal')] },
  { name: 'a text that does not read is nothing', stored: { [ME]: 'not json', [MIRA]: '' }, steps: [has(ME, RUN), fired(ME, RUN, 'goal'), bump(ME, RUN), bump(MIRA, RUN), mark(MIRA, RUN)] },
  { name: 'what is there is kept', stored: { [ME]: SHARE_STORED[12] }, steps: [bump(ME, RUN), mark(ME, RUN), latch(ME, RUN, 'goal')] },
  { name: 'what is there is read as JS reads it', stored: { [ME]: SHARE_STORED[11] }, steps: [has(ME, RUN), has(ME, READ), has(ME, WATER), fired(ME, RUN, 'goal'), fired(ME, RUN, 'record'), bump(ME, RUN, 1e6), mark(ME, RUN), has(ME, RUN)] },
  { name: 'a count below one', stored: { [ME]: SHARE_STORED[10] }, steps: [bump(ME, RUN, 2), bump(ME, READ, 2), bump(ME, READ, Infinity), bump(ME, WATER, 3), bump(ME, WATER, 3), bump(ME, WATER, 3), bump(ME, WATER, 3)] },
  { name: 'no window', stored: {}, steps: [bump(ME, RUN, NaN), bump(ME, RUN, Infinity), bump(ME, RUN, -Infinity), bump(ME, RUN, -0), bump(ME, RUN, -2.5), bump(ME, RUN, 0.5), bump(ME, RUN, 2 ** 53)] },
]

function drawnShare(r) {
  const stored = {}
  for (const did of [ME, MIRA]) {
    const text = r.pick(SHARE_STORED)
    if (text !== undefined) stored[did] = text
  }
  const steps = []
  const count = r.int(4, 14)
  while (steps.length < count) {
    const did = r.pick([ME, ME, ME, MIRA, ''])
    const uri = r.pick([RUN, RUN, READ, WATER, ''])
    const roll = r.next()
    if (roll < 0.45) steps.push(bump(did, uri, r.pick(SHARE_EVERY)))
    else if (roll < 0.6) steps.push(has(did, uri))
    else if (roll < 0.72) steps.push(mark(did, uri))
    else if (roll < 0.87) steps.push(fired(did, uri, r.pick(SHARE_EVENTS)))
    else steps.push(latch(did, uri, r.pick(SHARE_EVENTS)))
  }
  return { stored, steps }
}

const fromBits = (hex) => {
  const view = new DataView(new ArrayBuffer(8))
  view.setBigUint64(0, BigInt(`0x${hex}`))
  return view.getFloat64(0)
}

// Runs `fn` with `localStorage` a Map holding `texts` (key to text), and
// answers what `fn` did with what the Map holds afterwards.
function withStorage(texts, fn) {
  const had = Object.getOwnPropertyDescriptor(globalThis, 'localStorage')
  const held = new Map(Object.entries(texts))
  Object.defineProperty(globalThis, 'localStorage', {
    configurable: true,
    value: { getItem: (k) => (held.has(k) ? held.get(k) : null), setItem: (k, v) => void held.set(k, String(v)), removeItem: (k) => void held.delete(k) },
  })
  try {
    return { result: fn(), left: Object.fromEntries(held) }
  } finally {
    if (had) Object.defineProperty(globalThis, 'localStorage', had)
    else delete globalThis.localStorage
  }
}

async function shareFixture(load, fail, more = ONCE) {
  const store = await load('src/state/shareStore.js')
  const run = (name, stored, steps) => {
    const texts = Object.fromEntries(Object.entries(stored).map(([did, text]) => [`tracker-share-${did}`, text]))
    const { result, left } = withStorage(texts, () =>
      steps.map((step) => {
        const did = SHARE_DIDS[step.did]
        const uri = SHARE_URIS[step.uri]
        let answer
        try {
          if (step.do === 'bump') answer = step.every === undefined ? store.bumpAndShouldShare(did, uri) : store.bumpAndShouldShare(did, uri, fromBits(step.every))
          else if (step.do === 'has') answer = { is: store.hasSharedBefore(did, uri) }
          else if (step.do === 'mark') store.markSharedBefore(did, uri)
          else if (step.do === 'fired') answer = { is: store.hasFiredMilestone(did, uri, step.event) }
          else store.markMilestone(did, uri, step.event)
        } catch (err) {
          fail(`share: ${name}: ${step.do} threw (${err.message}); the sequence holds a text this file says it leaves out`)
        }
        if (answer && 'count' in answer && !Number.isSafeInteger(answer.count)) fail(`share: ${name}: a count of ${answer.count}`)
        return { ...step, ...answer }
      }),
    )
    return { name, stored: texts, steps: result, left }
  }
  const sequences = SHARE_LISTED.map((s) => run(s.name, s.stored, s.steps))
  const r = random(0x5a4e + more.seed)
  for (let n = 0; n < 110 * more.times; n++) {
    const { stored, steps } = drawnShare(r)
    sequences.push(run(`drawn ${n + 1}`, stored, steps))
  }
  return { dids: SHARE_DIDS, uris: SHARE_URIS, sequences }
}

/* ---- spaceStore ---------------------------------------------------------------------------- */

const PERSONAL = `at://${ME}/space/${NS}.personal/self`
const CREW = `at://${ME}/space/${NS}.group/3kcrew`
const CLUB = `at://${MIRA}/space/${NS}.group/3kclub`
const TEAM = `at://did:plc:jonas/space/${NS}.group/3kteam`
const crew = { uri: CREW, authority: ME, skey: '3kcrew', mine: true }
const club = { uri: CLUB, authority: MIRA, skey: '3kclub', mine: false }
const team = { uri: TEAM, authority: 'did:plc:jonas', skey: '3kteam', mine: false }

// Cached texts: the ones no cache is painted from, the ones this store
// writes, and ones it could not have written that a Swift value still holds.
const SPACE_LISTED = [
  undefined, '', 'not json', '{"supported":', 'null', 'false', '0', '""', 'true', '5', '"spaces"', '[]', '[1]', '{}',
  JSON.stringify({ supported: false, personal: null, groups: [], labelsBySpace: {} }),
  JSON.stringify({ supported: true, personal: null, groups: [], labelsBySpace: {} }),
  JSON.stringify({ supported: true, personal: PERSONAL, groups: [], labelsBySpace: {} }),
  JSON.stringify({ supported: true, personal: PERSONAL, groups: [crew, club], labelsBySpace: { [CREW]: 'Crew', [CLUB]: null } }),
  JSON.stringify({ supported: true, personal: null, groups: [club, team, crew], labelsBySpace: { [CLUB]: 'Book club', [TEAM]: '', [PERSONAL]: 'Not a group' } }),
  JSON.stringify({ supported: false, personal: PERSONAL, groups: [crew], labelsBySpace: { [CREW]: 'Crew' } }),
  JSON.stringify({ supported: 1, personal: PERSONAL }),
  JSON.stringify({ supported: 'yes', groups: [crew] }),
  JSON.stringify({ supported: 0, personal: '', groups: null, labelsBySpace: null }),
  JSON.stringify({ supported: '', personal: 0, groups: 0, labelsBySpace: 0 }),
  JSON.stringify({ supported: null, personal: false, groups: '', labelsBySpace: '' }),
  JSON.stringify({ supported: [], personal: PERSONAL, groups: false, labelsBySpace: false }),
  JSON.stringify({ supported: {}, labelsBySpace: { [CREW]: 'Crew' } }),
  JSON.stringify({ personal: PERSONAL, groups: [crew] }),
  JSON.stringify({ supported: true, personal: PERSONAL, groups: [{ ...crew, uri: '' }, club], labelsBySpace: {} }),
  JSON.stringify({ supported: true, personal: PERSONAL, groups: [crew, crew], labelsBySpace: {}, status: 'checking', reason: 'pds', busy: true, error: 'x', errorStatus: 502, membersBySpace: { [CREW]: [{ did: ME, read: true, write: true }] } }),
]

function drawnSpaces(r) {
  const groups = [crew, club, team].filter(() => r.chance(0.5))
  const labels = {}
  for (const uri of [CREW, CLUB, TEAM, PERSONAL]) if (r.chance(0.35)) labels[uri] = r.pick(['Crew', 'Book club', 'Crew two', '', null])
  const cache = {}
  if (r.chance(0.9)) cache.supported = r.pick([true, true, true, false, false, 1, 0, 'yes', '', null])
  if (r.chance(0.85)) cache.personal = r.pick([PERSONAL, PERSONAL, null, null, '', 0, false])
  if (r.chance(0.85)) cache.groups = r.chance(0.9) ? groups : r.pick([null, 0, '', false])
  if (r.chance(0.85)) cache.labelsBySpace = r.chance(0.9) ? labels : r.pick([null, 0, '', false])
  return JSON.stringify(cache)
}

const spaceState = (s) => ({
  status: s.status, supported: s.supported, reason: s.reason, personal: s.personal, groups: s.groups, membersBySpace: s.membersBySpace,
  labelsBySpace: s.labelsBySpace, busy: s.busy, error: s.error, errorStatus: s.errorStatus,
})

async function spacesFixture(load, fail, more = ONCE) {
  const text = await bundle('src/state/spaceStore.js', fail, '\nexport { writeCache as __writeCache }\n')
  // A session whose backend asked for no space grant: the refresh that
  // follows the paint answers without a network call.
  const client = { agent: {} }
  const key = (did) => `tracker-spaces-${did}`

  // One account's cache painted, written back and forgotten. The paint and
  // the write are read before initSpaces's first await gives way, so the
  // refresh has changed nothing yet.
  const paint = async (stored, did, forget) => {
    const store = await instance(text)
    let calls = 0
    store.subscribeSpaces(() => {
      calls += 1
    })
    const { result } = withStorage(stored === undefined ? {} : { [key(did)]: stored }, () => {
      const pending = store.initSpaces(client, did)
      const painted = spaceState(store.getSpaceState())
      const paintCalls = calls
      const uris = store.allSpaceUris()
      store.__writeCache()
      const rewritten = localStorage.getItem(key(did))
      // The same account again: nothing is painted and nobody is told.
      const again = store.initSpaces(client, did)
      const againCalls = calls - paintCalls
      return { pending, again, painted, paintCalls, uris, rewritten, againCalls }
    })
    // Let the two refreshes finish (they write the cache; a Map of their own).
    const { result: after } = await withStorageAsync({ [key(did)]: result.rewritten }, async () => {
      await result.pending
      await result.again
      const before = calls
      store.resetSpaces({ forgetCache: forget })
      return { state: spaceState(store.getSpaceState()), calls: calls - before, text: localStorage.getItem(key(did)) }
    })
    if (JSON.stringify(after.state) !== JSON.stringify(IDLE)) fail(`spaces: after a reset the state is ${JSON.stringify(after.state)}`)
    if ((after.text === null) !== forget) fail('spaces: resetSpaces did not keep or forget the cache as asked')
    if (after.calls !== 1 || result.paintCalls !== 1 || result.againCalls !== 0) fail('spaces: the listener was not called once for a paint and once for a reset')
    unrepresentable(result.painted, fail)
    return { did, stored, painted: result.painted, uris: result.uris, rewritten: result.rewritten, forget }
  }

  // A second account bound with no reset between: what its cache does not
  // paint is still the first one's.
  const rebind = async (first, second) => {
    const store = await instance(text)
    const stored = {}
    if (first.stored !== undefined) stored[key(first.did)] = first.stored
    if (second.stored !== undefined) stored[key(second.did)] = second.stored
    const { result } = withStorage(stored, () => {
      const a = store.initSpaces(client, first.did)
      const b = store.initSpaces(client, second.did)
      const painted = spaceState(store.getSpaceState())
      store.__writeCache()
      return { a, b, painted, uris: store.allSpaceUris(), rewritten: localStorage.getItem(key(second.did)), firstText: localStorage.getItem(key(first.did)) ?? undefined }
    })
    await withStorageAsync({}, async () => {
      await result.a
      await result.b
    })
    if (result.firstText !== first.stored) fail('spaces: binding a second account rewrote the first one’s cache')
    unrepresentable(result.painted, fail)
    return { first, second, painted: result.painted, uris: result.uris, rewritten: result.rewritten }
  }

  const rows = []
  let n = 0
  for (const stored of SPACE_LISTED) rows.push(await paint(stored, ME, n++ % 2 === 0))
  const r = random(0x5bace + more.seed)
  for (let i = 0; i < 90 * more.times; i++) rows.push(await paint(drawnSpaces(r), r.pick([ME, ME, MIRA]), r.chance(0.5)))

  const full = SPACE_LISTED[17]
  const rebinds = [
    await rebind({ did: ME, stored: full }, { did: MIRA, stored: undefined }),
    await rebind({ did: ME, stored: full }, { did: MIRA, stored: 'null' }),
    await rebind({ did: ME, stored: full }, { did: MIRA, stored: '{}' }),
    await rebind({ did: ME, stored: full }, { did: MIRA, stored: JSON.stringify({ supported: true, personal: null, groups: [club], labelsBySpace: {} }) }),
    await rebind({ did: ME, stored: undefined }, { did: MIRA, stored: full }),
    await rebind({ did: ME, stored: undefined }, { did: MIRA, stored: undefined }),
  ]
  for (let i = 0; i < 16 * more.times; i++) rebinds.push(await rebind({ did: ME, stored: r.chance(0.8) ? drawnSpaces(r) : undefined }, { did: MIRA, stored: r.chance(0.6) ? drawnSpaces(r) : undefined }))
  return { idle: IDLE, rows, rebinds }
}

const IDLE = { status: 'idle', supported: false, reason: null, personal: null, groups: [], membersBySpace: {}, labelsBySpace: {}, busy: false, error: null, errorStatus: null }

// Stops on a painted state a Swift value could not hold: the lists above
// are meant to stay inside what the header says is compared.
function unrepresentable(s, fail) {
  const isGroup = (g) => g && typeof g === 'object' && typeof g.uri === 'string' && typeof g.authority === 'string' && typeof g.skey === 'string' && typeof g.mine === 'boolean' && Object.keys(g).length === 4
  if (s.personal !== null && typeof s.personal !== 'string') fail(`spaces: painted a personal of ${JSON.stringify(s.personal)}`)
  if (!Array.isArray(s.groups) || !s.groups.every(isGroup)) fail(`spaces: painted groups of ${JSON.stringify(s.groups)}`)
  const labels = s.labelsBySpace
  if (!labels || typeof labels !== 'object' || Array.isArray(labels) || !Object.values(labels).every((v) => v === null || typeof v === 'string')) fail(`spaces: painted labels of ${JSON.stringify(labels)}`)
}

async function withStorageAsync(texts, fn) {
  const had = Object.getOwnPropertyDescriptor(globalThis, 'localStorage')
  const held = new Map(Object.entries(texts))
  Object.defineProperty(globalThis, 'localStorage', {
    configurable: true,
    value: { getItem: (k) => (held.has(k) ? held.get(k) : null), setItem: (k, v) => void held.set(k, String(v)), removeItem: (k) => void held.delete(k) },
  })
  try {
    return { result: await fn(), left: Object.fromEntries(held) }
  } finally {
    if (had) Object.defineProperty(globalThis, 'localStorage', had)
    else delete globalThis.localStorage
  }
}

/* ---- the outputs -------------------------------------------------------------------------- */

const FIXTURES = {
  'js-store-leaf-toasts': toastsFixture,
  'js-store-leaf-sync': syncFixture,
  'js-store-leaf-celebration': celebrationFixture,
  'js-store-leaf-share': shareFixture,
  'js-store-leaf-spaces': spacesFixture,
}

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, build] of Object.entries(FIXTURES)) fixture(name, () => build(load, fail), { zone: LONDON, depth: name === 'js-store-leaf-spaces' ? 2 : 4 })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many drawn sequences from seeds moved on by `seed`. Nothing here writes
 * a file. A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs the Swift suites with
 * TRACKERKIT_STORE_LEAF_FIXTURES naming that folder (JSStoreLeafFixture.swift):
 *
 *   for (const name of names) fs.writeFileSync(`${dir}/${name}.json`, JSON.stringify(await build(name, { load, fail, times: 20, seed: 1000 })))
 *
 * `load` is import() of a path from the repo root and `fail` throws.
 */
export const names = Object.keys(FIXTURES)
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name](load, fail, { times, seed })
}
