// F-page-state (12 §1.4, §8.2, §8.4, §13; build unit 2t of K2.9): what the
// web's own hooks and screen parts do, step by step, for the Swift values
// that stand in for them (Util/Games/GameMatchState.swift, CricketTurn.swift,
// Util/Trackers/PhotoViewerState.swift, Util/Time/ClockWords.swift).
//
//   js-page-state-match.json    hooks/useGameMatch.js and game/GameFoot.jsx: how a match's end is
//                               toasted (`end`), a deleted round's toast and its Undo's writes
//                               (`rounds`), the foot's words over a tracker's matches (`foot`), and
//                               sequences of writes and discards with their answers, the toasts pushed
//                               and dismissed, and time moved by hand (`sequences`); and the same on a
//                               page of three parts that each call the hook, closed and opened again
//                               (`parts`)
//   js-page-state-cricket.json  hooks/useCricketTurn.js inside game/Scorecard.jsx#CricketBoard: turns
//                               pressed, cleared, scored (answered `{ ok: false }` or not), thrown by
//                               either side, while writes run and as the match changes, with every word
//                               the board shows after each step (`boards`); and the hook alone over keys
//                               the board never offers (`turns`)
//   js-page-state-photo.json    journal/PhotoViewer.jsx with Journal.jsx's `viewer` around it: opened,
//                               stepped by its buttons and the arrow keys, closed, its entry gone and
//                               back, its photos fewer, with what the sheet shows after each step
//   js-page-state-clock.json    hooks/useTrackerClock.js's stopClockWithToast and startClockWithToast,
//                               and hooks/useArmedClock.js's stop: what each toasts, over clocks of every
//                               length and trackers of every name; and its lastCategoryFor over a
//                               tracker's categories and its sessions' (`lastCategory`)
//
// The hooks and parts are bundled (esbuild) as they are, with a small React
// that re-renders on every state change and runs effects in order (as
// scripts/check-tracker-models.mjs renders its hooks), and with stand-ins for
// what lies under them: the store (state/trackerStore.js: a state this file
// sets, and writes that record their arguments and answer as each step says,
// held open until released when it says so), the toasts (state/toastStore.js:
// pushToast and dismissToast, recorded, ids from 1), the account, a photo's
// URL (hooks/useJournalPhotos.js#usePhotoUrl: loaded, loading or failed, as
// the step says), src/ui (each component a name that renders nothing; this
// file reads the props it was handed) and the CSS. Everything under src/utils
// and src/constants is the real module. Nothing reads the real clock: while a
// step runs, `Date.now` is pinned, and `setTimeout` is a clock moved by hand.
//
// Every sequence is either on a list of awkward ones or drawn from a seeded
// generator (mulberry32), so a second run writes the same bytes.
//
// How values are spelled: an entry is `{ rkey, value }`, a game tracker
// `{ k, v }` (its record key and value; the URI is the test account's). A
// toast is `{ message, type, ttl, action }`, `action` its button's label.
//
// What is left out on purpose (the Swift ports' headers say why):
// - a key of a Cricket turn that names a member of Object.prototype
//   (`constructor`), and a tracker name, an opponent or a result that is no
//   string, or a result that names such a member;
// - a round's `index` that is not a number, text that reads as one, null or
//   missing.
// The Swift suites that read these are GameMatchStateTests, CricketTurnTests,
// PhotoViewerStateTests and ClockWordsTests, through JSPageStateFixture.

import path from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')
const NS = 'to.atpota.tracker'
const DID = 'did:plc:test'
const CRICKET = ['n20', 'n19', 'n18', 'n17', 'n16', 'n15', 'bull']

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

// How much is drawn. The committed files are one helping; `build` below asks
// for more, from other seeds.
const ONCE = { times: 1, seed: 0 }

/* ---- a small React ------------------------------------------------------------ */

const REACT = `
let current = null
let ids = 0
function slot(init) {
  const inst = current
  if (!inst) throw new Error('a hook outside a render')
  const i = inst.i++
  if (!(i in inst.hooks)) inst.hooks[i] = init()
  return [inst.hooks[i], inst]
}
const changed = (a, b) => !a || !b || a.length !== b.length || a.some((x, i) => !Object.is(x, b[i]))
export function useState(init) {
  const [s, inst] = slot(() => ({ value: typeof init === 'function' ? init() : init }))
  if (!s.set) {
    s.set = (v) => {
      const next = typeof v === 'function' ? v(s.value) : v
      if (Object.is(next, s.value) || inst.dead) return
      s.value = next
      if (inst.busy) inst.dirty = true
      else inst.render()
    }
  }
  return [s.value, s.set]
}
export function useRef(init) {
  const [s] = slot(() => ({ current: init }))
  return s
}
export function useMemo(fn, deps) {
  const [s] = slot(() => ({ deps: null, value: undefined, init: true }))
  if (s.init || changed(s.deps, deps)) {
    s.value = fn()
    s.deps = deps
    s.init = false
  }
  return s.value
}
export function useCallback(fn, deps) {
  return useMemo(() => fn, deps)
}
export function useId() {
  const [s] = slot(() => ({ id: ':r' + ids++ + ':' }))
  return s.id
}
export function useEffect(effect, deps) {
  const [s, inst] = slot(() => ({ deps: null, cleanup: null, init: true }))
  if (s.init || !deps || changed(s.deps, deps)) {
    s.init = false
    s.deps = deps
    s.effect = effect
    inst.pending.push(s)
  }
}
export const useLayoutEffect = useEffect
export function renderHook(fn) {
  const inst = { hooks: [], i: 0, pending: [], busy: false, dirty: false, dead: false }
  inst.render = () => {
    inst.busy = true
    try {
      let guard = 0
      do {
        inst.dirty = false
        inst.i = 0
        inst.pending = []
        current = inst
        try {
          inst.result = fn()
        } finally {
          current = null
        }
        for (const s of inst.pending) {
          if (typeof s.cleanup === 'function') s.cleanup()
          const c = s.effect()
          s.cleanup = typeof c === 'function' ? c : null
        }
        if (++guard > 50) throw new Error('a render loop')
      } while (inst.dirty)
    } finally {
      inst.busy = false
    }
  }
  inst.unmount = () => {
    inst.dead = true
    for (const s of inst.hooks) if (s && typeof s.cleanup === 'function') s.cleanup()
  }
  return inst
}
export default { useState, useRef, useMemo, useCallback, useId, useEffect, useLayoutEffect }
`

const JSX = `
export const Fragment = Symbol.for('page-state.fragment')
export function jsx(type, props, key) { return { type, props: props || {}, key } }
export const jsxs = jsx
`

// src/ui: each component is a function that renders nothing, named so a tree
// can be searched for it.
const UI_NAMES = ['Button', 'Checkbox', 'ChoiceCard', 'ChoiceGroup', 'Field', 'FieldLabel', 'Menu', 'PickGroup', 'PrivacyNote', 'ResponsiveSheet', 'Segmented', 'Select']
const UI = `
const named = (name) => { const f = function () { return null }; Object.defineProperty(f, 'name', { value: name }); return f }
${UI_NAMES.map((n) => `export const ${n} = named('${n}')`).join('\n')}
const icons = {}
export const Icons = new Proxy({}, { get: (_, k) => (icons[k] ??= named('Icon.' + String(k))) })
`

const G = 'globalThis.__pageState'
const STORE = `
const G = () => ${G}
const write = (name) => (...a) => G().write(name, a)
export const useTrackers = () => G().state
export const useClock = () => ({ running: G().state.runningTimer || null })
export const getTrackerState = () => G().state
export const entriesFor = (uri) => G().state.entriesByTracker[uri] || []
export const trackerByUri = (uri) => (G().state.trackers || []).find((t) => t.uri === uri) || null
export const startGameSession = write('startGameSession')
export const addGameRound = write('addGameRound')
export const editGameRound = write('editGameRound')
export const deleteGameRound = write('deleteGameRound')
export const endGameSession = write('endGameSession')
export const deleteGameSession = write('deleteGameSession')
export const restoreEntry = write('restoreEntry')
export const setGameResult = write('setGameResult')
export const setGameOpponent = write('setGameOpponent')
export const startClock = write('startClock')
export const stopClock = write('stopClock')
`
const TOASTS = `
export const pushToast = (message, type, ttl, action) => ${G}.push(message, type, ttl, action)
export const dismissToast = (id) => ${G}.dismiss(id)
`
const AUTH = `export const useAuth = () => ${G}.auth`
const PHOTOS = `
export const usePhotoUrl = (did, img) => ${G}.photoUrl(img)
export const useJournalPhotos = () => ({})
export default useJournalPhotos
`
const OVERLAYS = `export const openLogSheet = () => {}`
const CSS = `export default new Proxy({}, { get: (_, k) => String(k) })`

const STUBS = {
  'src/state/trackerStore.js': STORE,
  'src/state/toastStore.js': TOASTS,
  'src/hooks/useAuth.js': AUTH,
  'src/hooks/useJournalPhotos.js': PHOTOS,
  'src/app/overlays.js': OVERLAYS,
  'src/ui/index.js': UI,
}

const ENTRY = `
export { useGameMatch } from './src/hooks/useGameMatch.js'
export { useCricketTurn } from './src/hooks/useCricketTurn.js'
export { lastCategoryFor, startClockWithToast, stopClockWithToast } from './src/hooks/useTrackerClock.js'
export { useArmedClock } from './src/hooks/useArmedClock.js'
export { CricketBoard } from './src/screens/tracker/game/Scorecard.jsx'
export { default as GameFoot } from './src/screens/tracker/game/GameFoot.jsx'
export { default as PhotoViewer } from './src/screens/tracker/journal/PhotoViewer.jsx'
export { elapsedSeconds } from './src/utils/clock.js'
export { liveMatchRkey } from './src/utils/game.js'
export { renderHook } from 'react'
`

let bundled = null
function hooks(fail) {
  bundled ??= (async () => {
    let esbuild
    try {
      esbuild = await import('esbuild')
    } catch {
      fail('esbuild is not installed. Run npm install in the repo root (Vite brings it).')
    }
    const stubs = Object.fromEntries(Object.entries(STUBS).map(([k, v]) => [path.join(ROOT, k), v]))
    let out
    try {
      out = await esbuild.build({
        stdin: { contents: ENTRY, loader: 'js', resolveDir: ROOT, sourcefile: 'page-state-entry.js' },
        bundle: true,
        write: false,
        format: 'esm',
        platform: 'node',
        jsx: 'automatic',
        // A component is found in a tree by its function's name.
        keepNames: true,
        logLevel: 'silent',
        define: { 'import.meta.env': '{}' },
        plugins: [
          {
            name: 'page-state',
            setup(build) {
              build.onResolve({ filter: /^react$/ }, () => ({ path: 'react', namespace: 'mini' }))
              build.onResolve({ filter: /^react\/jsx-runtime$/ }, () => ({ path: 'jsx', namespace: 'mini' }))
              build.onLoad({ filter: /.*/, namespace: 'mini' }, (a) => ({ contents: a.path === 'jsx' ? JSX : REACT, loader: 'js' }))
              build.onResolve({ filter: /\.css$/ }, (a) => ({ path: a.path, namespace: 'css' }))
              build.onLoad({ filter: /.*/, namespace: 'css' }, () => ({ contents: CSS, loader: 'js' }))
              build.onResolve({ filter: /^\./ }, async (args) => {
                if (args.pluginData?.skip) return undefined
                const r = await build.resolve(args.path, { resolveDir: args.resolveDir, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
                if (stubs[r.path] != null) return { path: r.path, namespace: 'stub' }
                return r
              })
              build.onLoad({ filter: /.*/, namespace: 'stub' }, (a) => ({ contents: stubs[a.path], loader: 'js' }))
            },
          },
        ],
      })
    } catch (err) {
      fail(`the hooks did not bundle:\n${err.message}`)
    }
    return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
  })()
  return bundled
}

/* ---- the world the hooks see ------------------------------------------------------ */

// A fresh world for one row or sequence: the store's state, its writes, the
// toasts, a clock moved by hand.
function world() {
  const w = {
    state: { trackers: [], entriesByTracker: {}, folders: [], runningTimer: null },
    auth: { session: { did: DID, handle: 'me.test' } },
    calls: [],
    toasts: [],
    dismissed: [],
    nextToast: 1,
    // name → (args) → answer; a write with none answers undefined.
    answers: {},
    held: [],
    hold: false,
    photoUrl: () => ({ src: null, failed: false, fail() {} }),
    write(name, args) {
      w.calls.push([name, ...args])
      const answer = w.answers[name] ? w.answers[name](...args) : undefined
      if (!w.hold) return Promise.resolve(answer)
      return new Promise((resolve) => w.held.push(() => resolve(answer)))
    },
    push(message, type, ttl, action) {
      const id = w.nextToast++
      w.toasts.push({ id, message, type, ttl, action })
      return id
    },
    dismiss(id) {
      w.dismissed.push(id)
    },
  }
  globalThis.__pageState = w
  return w
}

// Lets every promise that can settle, settle.
const settle = async () => {
  for (let i = 0; i < 20; i++) await new Promise((r) => setImmediate(r))
}

// `setTimeout` and `Date.now` as a clock this file moves, for as long as
// `fn` runs (it may await).
async function byHand(fn) {
  const real = { setTimeout: globalThis.setTimeout, clearTimeout: globalThis.clearTimeout, now: Date.now }
  let now = Date.UTC(2026, 9, 18, 19, 20)
  let made = 0
  const timers = new Map()
  globalThis.setTimeout = (f, ms = 0) => {
    const id = ++made
    timers.set(id, { at: now + Math.max(0, ms), f, id })
    return id
  }
  globalThis.clearTimeout = (id) => timers.delete(id)
  Date.now = () => now
  const clock = {
    advance(ms) {
      const until = now + ms
      for (;;) {
        const due = [...timers.values()].filter((t) => t.at <= until).sort((a, b) => a.at - b.at || a.id - b.id)[0]
        if (!due) break
        timers.delete(due.id)
        now = due.at
        due.f()
      }
      now = until
    },
  }
  try {
    return await fn(clock)
  } finally {
    globalThis.setTimeout = real.setTimeout
    globalThis.clearTimeout = real.clearTimeout
    Date.now = real.now
  }
}

/* ---- reading a tree ------------------------------------------------------------- */

const isElement = (x) => x && typeof x === 'object' && 'type' in x && 'props' in x
function walk(node, fn) {
  if (Array.isArray(node)) return node.forEach((n) => walk(n, fn))
  if (!isElement(node)) return
  fn(node)
  for (const v of Object.values(node.props)) if (Array.isArray(v) || isElement(v)) walk(v, fn)
}
function findAll(tree, pred) {
  const out = []
  walk(tree, (el) => pred(el) && out.push(el))
  return out
}
const find = (tree, pred) => findAll(tree, pred)[0] || null
function text(node) {
  if (node == null || node === false || node === true) return ''
  if (typeof node === 'string' || typeof node === 'number') return String(node)
  if (Array.isArray(node)) return node.map(text).join('')
  return isElement(node) ? text(node.props.children) : ''
}
const named = (name) => (el) => typeof el.type === 'function' && el.type.name === name
const toast = (t) => (t ? { message: t.message, type: t.type, ttl: t.ttl, action: t.action?.label } : null)

/* ---- records ------------------------------------------------------------------------ */

const trackerOf = ({ k, v }) => ({ uri: `at://${DID}/${NS}.game/${k}`, rkey: k, substrate: 'game', value: v })
const pointsField = (key, extra = {}) => ({ key, label: key === 'pts' ? 'Points' : 'Strokes', type: 'number', scale: 0, ...extra })

// The game trackers every match file draws from.
const GAMES = [
  { k: 'g0', v: { name: 'Darts', format: 'versus', entryMode: 'cricket', resultMode: 'derived', roundFields: CRICKET.map((key) => ({ key, label: key, type: 'number' })) } },
  { k: 'g1', v: { name: 'Scrabble', format: 'versus', resultMode: 'derived', roundFields: [pointsField('pts')], scoring: { key: 'pts', aggregation: 'sum', direction: 'high' } } },
  { k: 'g2', v: { name: 'Golf', format: 'solo', resultMode: 'none', roundFields: [pointsField('strokes', { unit: 'strokes', scale: 1 })], scoring: { key: 'strokes', aggregation: 'sum', direction: 'low' } } },
  { k: 'g3', v: { name: 'Chess', format: 'versus', resultMode: 'manual', roundFields: [], scoring: { aggregation: 'count' } } },
  { k: 'g4', v: { name: 'Cards', format: 'versus', resultMode: 'manual', roundFields: [pointsField('pts')] } },
  { k: 'g5', v: { name: 'Mini golf', format: 'versus', resultMode: 'derived', roundFields: [pointsField('strokes')], scoring: { key: 'strokes', aggregation: 'sum', direction: 'low' } } },
  { k: 'g6', v: { format: 'versus', roundFields: [pointsField('pts')], scoring: { key: 'pts', aggregation: 'sum' } } },
  { k: 'g7', v: { name: '', format: 'versus', entryMode: 'cricket', resultMode: 'manual' } },
  { k: 'g8', v: { name: 'Pool', format: 'versus', resultMode: 'derived', roundFields: [pointsField('pts')], scoring: { key: 'pts', aggregation: 'last' } } },
]
const OPPONENTS = ['Sam', '  Ada  ', '', 'Zoë', 'Them', 'you', '李雷', 'Sam ', 'Jo-Ann O’Neil']
const RESULTS = ['win', 'loss', 'draw', 'forfeit', '']

function rounds(r, game, n) {
  const cricket = game.v.entryMode === 'cricket'
  const key = game.v.scoring?.key || 'pts'
  const out = []
  for (let i = 0; i < n; i++) {
    const cell = () => (cricket ? { key: r.pick(CRICKET), value: r.int(1, 3) } : { key, value: r.int(0, 40) })
    const round = { index: i }
    if (cricket) {
      round[r.chance(0.5) ? 'fields' : 'oppFields'] = Array.from({ length: r.int(1, 3) }, cell)
      if (!round.fields) round.fields = []
    } else {
      round.fields = [cell()]
      if (game.v.format !== 'solo' && r.chance(0.85)) round.oppFields = [cell()]
    }
    out.push(round)
  }
  return out
}

// Every target closed by one side, then some points: a decided match.
function closedOut(side, extra) {
  const cells = CRICKET.map((key) => ({ key, value: 3 }))
  const rs = [{ index: 0, [side]: cells, ...(side === 'fields' ? {} : { fields: [] }) }]
  if (extra) rs.push({ index: 1, [side]: [{ key: 'n20', value: extra }], ...(side === 'fields' ? {} : { fields: [] }) })
  return rs
}

function match(r, game, rkey, { live = false } = {}) {
  const value = { $type: `${NS}.entry`, tracker: trackerOf(game).uri, trackerKind: 'game', date: `2026-10-${String(r.int(10, 18)).padStart(2, '0')}`, createdAt: `2026-10-18T1${r.int(0, 9)}:00:00.000Z`, rounds: rounds(r, game, r.int(0, 6)) }
  if (r.chance(0.75)) value.opponent = r.pick(OPPONENTS)
  if (!live) {
    value.endedAt = '2026-10-18T20:00:00.000Z'
    const result = r.pick(RESULTS)
    if (result || r.chance(0.3)) value.result = result
  }
  return { rkey, value }
}

/* ---- the match: useGameMatch and GameFoot ---------------------------------------- */

async function endRows(H, r, times) {
  const rows = []
  const awkward = [
    // The web's words: "Won 112 to 98 against Sam", "Match over, 72", "Match over".
    [1, { rounds: [{ index: 0, fields: [{ key: 'pts', value: 112 }], oppFields: [{ key: 'pts', value: 98 }] }], opponent: 'Sam', result: 'win' }],
    [2, { rounds: [{ index: 0, fields: [{ key: 'strokes', value: 720 }] }] }],
    [3, {}],
    [3, { rounds: [{ index: 0, fields: [] }, { index: 1, fields: [] }], result: 'draw' }],
    [0, { rounds: closedOut('fields', 2), opponent: 'Ada', result: 'win' }],
    [0, { rounds: [], opponent: '', result: 'loss' }],
    [4, { rounds: [{ index: 0, fields: [{ key: 'pts', value: 3 }] }], opponent: '  ', result: 'draw' }],
    [1, { rounds: [{ index: 0, fields: [{ key: 'pts', value: 3000 }], oppFields: [{ key: 'pts', value: 1234 }] }], opponent: 'Zoë', result: 'forfeit' }],
    [1, { rounds: [{ index: 0, fields: [{ key: 'pts', value: 5 }] }], opponent: 'Sam' }],
    [1, null],
    [0, null],
  ]
  const cases = awkward.map(([g, v]) => ({ g, done: v && { rkey: 'm1', value: { trackerKind: 'game', ...v } }, ok: true }))
  for (let i = 0; i < 100 * times; i++) {
    const g = r.int(0, GAMES.length - 1)
    cases.push({ g, done: r.chance(0.04) ? null : match(r, GAMES[g], 'm1'), ok: r.chance(0.9) })
  }
  for (const c of cases) {
    const w = world()
    const tracker = trackerOf(GAMES[c.g])
    const session = { rkey: 'm1', value: { trackerKind: 'game', rounds: [] } }
    w.state.entriesByTracker[tracker.uri] = [session]
    w.answers.endGameSession = () => {
      w.state.entriesByTracker[tracker.uri] = c.done ? [c.done] : []
      return { ok: c.ok }
    }
    const h = H.renderHook(() => H.useGameMatch(tracker))
    h.render()
    const answer = await h.result.end(session, undefined)
    await settle()
    rows.push({ g: c.g, done: c.done, ok: c.ok, answer, toast: toast(w.toasts[0]) })
  }
  return rows
}

async function roundRows(H, r, times) {
  const rows = []
  const awkward = [
    // A round from the middle, put back where it was.
    { g: 1, rounds: [0, 1, 2].map((i) => ({ index: i, fields: [{ key: 'pts', value: 10 + i }], oppFields: [{ key: 'pts', value: 20 + i }] })), index: 1, ok: true, at: 'after' },
    // Undo after a round was added since.
    { g: 1, rounds: [0, 1].map((i) => ({ index: i, fields: [{ key: 'pts', value: 10 + i }] })), index: 0, ok: true, at: 'added' },
    // The last round; the match gone by Undo; a refused delete; no round there.
    { g: 2, rounds: [{ index: 0, fields: [{ key: 'strokes', value: 41 }] }], index: 0, ok: true, at: 'after' },
    { g: 2, rounds: [{ index: 0, fields: [{ key: 'strokes', value: 41 }] }], index: 0, ok: true, at: 'gone' },
    { g: 1, rounds: [{ index: 0, fields: [{ key: 'pts', value: 1 }] }], index: 0, ok: false, at: 'after' },
    { g: 1, rounds: [{ index: 0, fields: [{ key: 'pts', value: 1 }] }], index: 3, ok: true, at: 'after' },
    { g: 1, rounds: [{ index: 0, fields: [{ key: 'pts', value: 1 }] }], index: -1, ok: true, at: 'after' },
    // A neighbour that spells a cell the other way (é, or e and U+0301), in
    // a choice and in a key: the JS compares the rounds' texts, so Undo
    // writes it again in its own spelling.
    { g: 1, rounds: [{ index: 0, fields: [{ key: 'c', choice: 'café' }] }, { index: 1, fields: [{ key: 'c', choice: 'café' }] }], index: 0, ok: true, at: 'after' },
    { g: 1, rounds: [{ index: 0, fields: [{ key: 'c', choice: 'café' }] }, { index: 1, fields: [{ key: 'c', choice: 'café' }] }], index: 1, ok: true, at: 'after' },
    { g: 1, rounds: [{ index: 0, fields: [{ key: 'café', value: 1 }] }, { index: 1, fields: [{ key: 'café', value: 1 }] }], index: 0, ok: true, at: 'after' },
    // Rounds stored out of order, by text, with none; one that is no object.
    { g: 1, rounds: [{ index: 2, fields: [{ key: 'pts', value: 3 }] }, { index: '0', fields: [{ key: 'pts', value: 1 }] }, { fields: [{ key: 'pts', value: 9 }] }, { index: 1, fields: [{ key: 'pts', value: 2 }] }], index: 2, ok: true, at: 'after' },
    { g: 1, rounds: [5, { index: 1, fields: [{ key: 'pts', value: 2 }] }], index: 0, ok: true, at: 'after' },
    { g: 1, rounds: [null, { index: 1, fields: [{ key: 'pts', value: 2 }] }], index: 0, ok: true, at: 'after' },
    { g: 0, rounds: [{ index: 0, fields: [{ key: 'n20', value: 2 }] }, { index: 1, fields: [], oppFields: [{ key: 'bull', value: 1 }] }], index: 1, ok: true, at: 'after' },
  ]
  const cases = [...awkward]
  for (let i = 0; i < 70 * times; i++) {
    const g = r.int(0, GAMES.length - 1)
    const rs = rounds(r, GAMES[g], r.int(0, 5))
    if (r.chance(0.2) && rs.length > 1) rs.reverse()
    if (r.chance(0.1) && rs.length) rs[r.int(0, rs.length - 1)].index = String(rs[r.int(0, rs.length - 1)].index)
    cases.push({ g, rounds: rs, index: r.int(-1, rs.length), ok: r.chance(0.9), at: r.pick(['after', 'after', 'added', 'gone', 'changed']) })
  }
  for (const c of cases) {
    const w = world()
    const game = GAMES[c.g]
    const tracker = trackerOf(game)
    const before = { rkey: 'm1', value: { trackerKind: 'game', rounds: c.rounds } }
    w.state.entriesByTracker[tracker.uri] = [before]
    // The store's deleteGameRound: the round at that place goes, the rest renumbered.
    const after = { rkey: 'm1', value: { trackerKind: 'game', rounds: c.rounds.filter((_, i) => i !== c.index).map((x, i) => (x && typeof x === 'object' ? { ...x, index: i } : x)) } }
    w.answers.deleteGameRound = () => {
      if (c.ok) w.state.entriesByTracker[tracker.uri] = [after]
      return { ok: c.ok }
    }
    w.answers.editGameRound = () => ({ ok: true })
    w.answers.addGameRound = () => ({ ok: true })
    const h = H.renderHook(() => H.useGameMatch(tracker))
    h.render()
    await h.result.deleteRound(before, c.index)
    await settle()
    const pushed = w.toasts[0] || null
    let now = null
    let ops = null
    if (pushed) {
      now = c.at === 'gone' ? null : c.at === 'added' ? { rkey: 'm1', value: { ...after.value, rounds: [...after.value.rounds, ...rounds(r, game, 1).map((x) => ({ ...x, index: after.value.rounds.length }))] } } : c.at === 'changed' ? { rkey: 'm1', value: { ...after.value, rounds: rounds(r, game, r.int(0, 3)) } } : after
      w.state.entriesByTracker[tracker.uri] = now ? [now] : []
      w.calls = []
      await pushed.action.onAction()
      await settle()
      ops = w.calls.map(([name, , , ...rest]) => (name === 'editGameRound' ? { op: 'edit', index: rest[0], round: rest[1] } : { op: 'add', round: rest[0] }))
    }
    rows.push({ g: c.g, before, index: c.index, ok: c.ok, toast: toast(pushed), now, ops })
  }
  return rows
}

async function footRows(H, r, times) {
  const rows = []
  const cases = [
    // No match; a match in play against someone, solo, unnamed, named "Them".
    { g: 1, entries: [] },
    { g: 1, entries: [{ rkey: 'm1', value: { trackerKind: 'game', date: '2026-10-18', createdAt: '2026-10-18T19:00:00.000Z', opponent: 'Sam', rounds: [{ index: 0, fields: [{ key: 'pts', value: 12 }], oppFields: [{ key: 'pts', value: 9 }] }] } }] },
    { g: 2, entries: [{ rkey: 'm1', value: { trackerKind: 'game', date: '2026-10-18', createdAt: '2026-10-18T19:00:00.000Z', rounds: [] } }] },
    { g: 3, entries: [{ rkey: 'm1', value: { trackerKind: 'game', date: '2026-10-18', createdAt: '2026-10-18T19:00:00.000Z', rounds: [] } }] },
    { g: 4, entries: [{ rkey: 'm1', value: { trackerKind: 'game', date: '2026-10-18', createdAt: '2026-10-18T19:00:00.000Z', opponent: 'Them', rounds: [] } }] },
    { g: 0, entries: [{ rkey: 'm1', value: { trackerKind: 'game', date: '2026-10-18', createdAt: '2026-10-18T19:00:00.000Z', opponent: 'Ada', rounds: closedOut('oppFields', 1) } }] },
    { g: 6, entries: [] },
    { g: 7, entries: [{ rkey: 'm1', value: { trackerKind: 'game', date: '2026-10-18', createdAt: '2026-10-18T19:00:00.000Z', opponent: '  Jo  ', rounds: [] } }] },
  ]
  for (let i = 0; i < 50 * times; i++) {
    const g = r.int(0, GAMES.length - 1)
    const entries = Array.from({ length: r.int(0, 3) }, (_, j) => match(r, GAMES[g], `m${j}`, { live: r.chance(0.5) }))
    cases.push({ g, entries })
  }
  for (const c of cases) {
    const w = world()
    const tracker = trackerOf(GAMES[c.g])
    w.state.entriesByTracker[tracker.uri] = c.entries
    const h = H.renderHook(() => H.GameFoot({ tracker }))
    h.render()
    const tree = h.result
    const primary = find(tree, (el) => el.props['data-primary'] === '')
    const past = find(tree, (el) => typeof el.props['aria-label'] === 'string' && el.props['aria-label'].startsWith('Log a past one'))
    const status = find(tree, (el) => el.type === 'span' && el.props['aria-live'] === 'polite')
    const endSheet = find(tree, named('EndSheet'))
    let sheetLine = null
    if (endSheet) {
      const e = H.renderHook(() => endSheet.type(endSheet.props))
      e.render()
      sheetLine = e.result.props.description ?? null
    }
    rows.push({ g: c.g, entries: c.entries, live: H.liveMatchRkey(c.entries), primary: text(primary?.props.children), past: past?.props['aria-label'] ?? null, status: text(status?.props.children), endSheet: sheetLine })
  }
  return rows
}

// Writes one at a time, and the one discard Undo per tracker. A step's `do`:
// `start`, `add` (a round), `end`, `discard` (the match in play, or `gone`:
// one no longer in the store), `drop` (dropDiscardUndo), `undo` (the
// `toast`th toast's button, counted from 1), `release` (the oldest write
// held open), `advance` (`ms`). With `hold`, the store's answer waits for a
// `release`. After a step: `answers` (the steps, by place, whose call has
// answered, and what), `busy`, the toasts pushed and dismissed so far.
async function sequenceRows(H, r, times, fail) {
  const awkward = [
    // Discard, then start: the start takes the Undo down.
    [{ do: 'discard' }, { do: 'start' }],
    // Discard, Undo, start: nothing to take down.
    [{ do: 'discard' }, { do: 'undo', toast: 1 }, { do: 'start' }],
    // The hold runs out at 6 s, though the toast is still up.
    [{ do: 'discard' }, { do: 'advance', ms: 5999 }, { do: 'drop' }],
    [{ do: 'discard' }, { do: 'advance', ms: 6000 }, { do: 'drop' }],
    // Two discards: the second takes the first's toast down; the first's timer does not let the second go.
    [{ do: 'discard' }, { do: 'undo', toast: 1 }, { do: 'advance', ms: 3000 }, { do: 'discard' }, { do: 'advance', ms: 3500 }, { do: 'drop' }],
    // A write while one runs is refused, and so is a start: its discard Undo stays.
    [{ do: 'discard' }, { do: 'add', hold: true }, { do: 'start' }, { do: 'add' }, { do: 'release' }, { do: 'start' }],
    [{ do: 'end', hold: true }, { do: 'discard' }, { do: 'release' }, { do: 'discard' }],
    // A match that is gone: nothing deleted, nothing toasted.
    [{ do: 'discard', gone: true }, { do: 'drop' }],
  ]
  const steps = ['start', 'add', 'end', 'discard', 'drop', 'undo', 'release', 'advance']
  const seqs = awkward.map((s) => s)
  for (let i = 0; i < 40 * times; i++) {
    seqs.push(Array.from({ length: r.int(2, 9) }, () => {
      const d = r.pick(steps)
      const step = { do: d }
      if (['start', 'add', 'end', 'discard'].includes(d) && r.chance(0.35)) step.hold = true
      if (d === 'discard' && r.chance(0.1)) step.gone = true
      if (d === 'undo') step.toast = r.int(1, 3)
      if (d === 'advance') step.ms = r.pick([1000, 2000, 5999, 6000, 7000])
      return step
    }))
  }
  const out = []
  for (const seq of seqs) {
    out.push(
      await byHand(async (clock) => {
        const w = world()
        const tracker = trackerOf(GAMES[1])
        const live = { rkey: 'm1', value: { trackerKind: 'game', date: '2026-10-18', createdAt: '2026-10-18T19:00:00.000Z', rounds: [] } }
        w.state.entriesByTracker[tracker.uri] = [live]
        w.answers.deleteGameSession = () => {
          w.state.entriesByTracker[tracker.uri] = []
        }
        w.answers.restoreEntry = (_, e) => {
          w.state.entriesByTracker[tracker.uri] = [e]
        }
        // As the store answers: a write to a match that is gone is refused.
        const there = (s) => (w.state.entriesByTracker[tracker.uri] || []).some((e) => e.rkey === s?.rkey)
        w.answers.startGameSession = () => ({ ok: true, rkey: 'm2' })
        w.answers.addGameRound = (_, s) => ({ ok: there(s) })
        w.answers.endGameSession = (_, s) => ({ ok: there(s) })
        const h = H.renderHook(() => H.useGameMatch(tracker))
        h.render()
        const answers = []
        const rows = []
        for (const [place, step] of seq.entries()) {
          w.hold = !!step.hold
          const m = h.result
          const call = (p) => p.then((a) => answers.push({ step: place, answer: a ?? null }))
          if (step.do === 'start') call(m.start(''))
          else if (step.do === 'add') call(m.addRound(live, { fields: [] }))
          else if (step.do === 'end') call(m.end(live, undefined))
          else if (step.do === 'discard') call(m.discard(step.gone ? { rkey: 'gone', value: {} } : live))
          else if (step.do === 'drop') m.dropDiscardUndo()
          else if (step.do === 'undo') {
            // Only a toast still up can be pressed.
            const t = w.toasts.find((x) => x.id === step.toast && !w.dismissed.includes(x.id))
            if (t?.action) await t.action.onAction()
          } else if (step.do === 'release') w.held.shift()?.()
          else if (step.do === 'advance') clock.advance(step.ms)
          else fail(`a step ${step.do}`)
          w.hold = false
          await settle()
          rows.push({ answers: answers.splice(0), busy: h.result.busy, pushed: w.toasts.map((t) => t.id), dismissed: [...w.dismissed], calls: w.calls.map((c) => c[0]) })
          w.calls = []
        }
        // Whatever is still held answers, so nothing is left open, and the
        // hook's module lets go of its discard toast before the next sequence.
        while (w.held.length) w.held.shift()()
        await settle()
        h.result.dropDiscardUndo()
        h.unmount()
        return { steps: seq, after: rows, toasts: w.toasts.map(toast) }
      }),
    )
  }
  return out
}

// The same steps on a page whose three parts each call useGameMatch, as
// GameParts (the top: the scorecard, the rounds, the Cricket board),
// GameFoot and MatchSheet do: a step's `part` names the one that acts
// (`top`, `foot`, `sheet`). A fourth step, `reopen`, closes the page (all
// three unmount; a write still held runs on) and opens it again. Each hook
// keeps its own `busy`; the discard toasts are the module's, one map for the
// app. After a step, `busy` is each open part's.
async function partRows(H, r, times, fail) {
  const PARTS = ['top', 'foot', 'sheet']
  const awkward = [
    // A round held open at the top: the foot's End is a write of its own, answered and toasted.
    [{ part: 'top', do: 'add', hold: true }, { part: 'foot', do: 'end' }, { do: 'release' }],
    // The foot's End held open: the top still adds; the foot's own next write is refused.
    [{ part: 'foot', do: 'end', hold: true }, { part: 'top', do: 'add' }, { part: 'foot', do: 'add' }, { do: 'release' }],
    // A discard, the page opened again, a start there: it takes the old Undo down.
    [{ part: 'foot', do: 'discard' }, { do: 'reopen' }, { part: 'sheet', do: 'start' }],
    [{ part: 'foot', do: 'discard' }, { do: 'reopen' }, { part: 'sheet', do: 'drop' }],
    // The sheet's drop takes down the foot's discard Undo; the top's start then has none to take.
    [{ part: 'foot', do: 'discard' }, { part: 'sheet', do: 'drop' }, { part: 'top', do: 'start' }],
    // A discard held open while the page closes: it toasts and holds once released, and the new page's start takes that down.
    [{ part: 'foot', do: 'discard', hold: true }, { do: 'reopen' }, { do: 'release' }, { part: 'foot', do: 'start' }],
    // Discard, reopen, the hold runs out, start: nothing to take down.
    [{ part: 'foot', do: 'discard' }, { do: 'reopen' }, { do: 'advance', ms: 6000 }, { part: 'sheet', do: 'start' }],
  ]
  const steps = ['start', 'add', 'end', 'discard', 'drop', 'undo', 'release', 'advance', 'reopen']
  const seqs = awkward.map((s) => s)
  for (let i = 0; i < 40 * times; i++) {
    seqs.push(Array.from({ length: r.int(2, 10) }, () => {
      const d = r.pick(steps)
      const step = { do: d }
      if (['start', 'add', 'end', 'discard', 'drop'].includes(d)) step.part = r.pick(PARTS)
      if (['start', 'add', 'end', 'discard'].includes(d) && r.chance(0.35)) step.hold = true
      if (d === 'discard' && r.chance(0.1)) step.gone = true
      if (d === 'undo') step.toast = r.int(1, 3)
      if (d === 'advance') step.ms = r.pick([1000, 2000, 5999, 6000, 7000])
      return step
    }))
  }
  const out = []
  for (const seq of seqs) {
    out.push(
      await byHand(async (clock) => {
        const w = world()
        const tracker = trackerOf(GAMES[1])
        const live = { rkey: 'm1', value: { trackerKind: 'game', date: '2026-10-18', createdAt: '2026-10-18T19:00:00.000Z', rounds: [] } }
        w.state.entriesByTracker[tracker.uri] = [live]
        w.answers.deleteGameSession = () => {
          w.state.entriesByTracker[tracker.uri] = []
        }
        w.answers.restoreEntry = (_, e) => {
          w.state.entriesByTracker[tracker.uri] = [e]
        }
        const there = (s) => (w.state.entriesByTracker[tracker.uri] || []).some((e) => e.rkey === s?.rkey)
        w.answers.startGameSession = () => ({ ok: true, rkey: 'm2' })
        w.answers.addGameRound = (_, s) => ({ ok: there(s) })
        w.answers.endGameSession = (_, s) => ({ ok: there(s) })
        const open = () =>
          Object.fromEntries(
            PARTS.map((p) => {
              const h = H.renderHook(() => H.useGameMatch(tracker))
              h.render()
              return [p, h]
            }),
          )
        let page = open()
        const answers = []
        const rows = []
        for (const [place, step] of seq.entries()) {
          w.hold = !!step.hold
          const m = step.part ? page[step.part].result : null
          const call = (p) => p.then((a) => answers.push({ step: place, answer: a ?? null }))
          if (step.do === 'start') call(m.start(''))
          else if (step.do === 'add') call(m.addRound(live, { fields: [] }))
          else if (step.do === 'end') call(m.end(live, undefined))
          else if (step.do === 'discard') call(m.discard(step.gone ? { rkey: 'gone', value: {} } : live))
          else if (step.do === 'drop') m.dropDiscardUndo()
          else if (step.do === 'undo') {
            const t = w.toasts.find((x) => x.id === step.toast && !w.dismissed.includes(x.id))
            if (t?.action) await t.action.onAction()
          } else if (step.do === 'release') w.held.shift()?.()
          else if (step.do === 'advance') clock.advance(step.ms)
          else if (step.do === 'reopen') {
            for (const h of Object.values(page)) h.unmount()
            page = open()
          } else fail(`a step ${step.do}`)
          w.hold = false
          await settle()
          rows.push({
            answers: answers.splice(0),
            busy: Object.fromEntries(PARTS.map((p) => [p, page[p].result.busy])),
            pushed: w.toasts.map((t) => t.id),
            dismissed: [...w.dismissed],
            calls: w.calls.map((c) => c[0]),
          })
          w.calls = []
        }
        while (w.held.length) w.held.shift()()
        await settle()
        page.top.result.dropDiscardUndo()
        for (const h of Object.values(page)) h.unmount()
        return { steps: seq, after: rows, toasts: w.toasts.map(toast) }
      }),
    )
  }
  return out
}

/* ---- the turn: useCricketTurn in CricketBoard ----------------------------------- */

// A step's `do`: `bump` (the target `key`'s button), `throw` (`side` picked),
// `score` (the Score button; the store answers `answer`, and on an answer
// that is not `{ ok: false }` the match gains the round, as the store adds
// it), `clear` (the Clear button, when it is there), `busy` (`on`), `match`
// (another match: `rkey`, `rounds`).
async function boardRows(H, r, times) {
  const ANSWERS = [{ ok: true }, { ok: false }, null, {}]
  const awkward = [
    [{ do: 'bump', key: 'n20' }, { do: 'bump', key: 'n20' }, { do: 'bump', key: 'bull' }, { do: 'score', answer: { ok: true } }],
    [{ do: 'bump', key: 'bull' }, { do: 'bump', key: 'n15' }, { do: 'score', answer: { ok: false } }, { do: 'clear' }, { do: 'score', answer: { ok: true } }],
    [{ do: 'throw', side: 'opp' }, { do: 'bump', key: 'n19' }, { do: 'score', answer: {} }, { do: 'busy', on: true }, { do: 'bump', key: 'n18' }, { do: 'score', answer: { ok: true } }, { do: 'busy', on: false }],
    [{ do: 'bump', key: 'n17' }, { do: 'match', rkey: 'm2', rounds: [] }, { do: 'score', answer: { ok: true } }],
  ]
  const seqs = awkward.map((steps) => ({ opponent: 'Sam', rounds: [], steps }))
  seqs.push({ opponent: '', rounds: closedOut('fields', 0), steps: [{ do: 'throw', side: 'opp' }, { do: 'bump', key: 'n20' }, { do: 'clear' }] })
  seqs.push({ opponent: 'Ada', rounds: closedOut('oppFields', 3), steps: [{ do: 'bump', key: 'n20' }, { do: 'bump', key: 'n20' }, { do: 'bump', key: 'n20' }, { do: 'bump', key: 'n20' }, { do: 'score', answer: { ok: true } }] })
  for (let i = 0; i < 20 * times; i++) {
    const steps = Array.from({ length: r.int(3, 12) }, () => {
      const d = r.pick(['bump', 'bump', 'bump', 'bump', 'throw', 'score', 'score', 'clear', 'busy', 'match'])
      if (d === 'bump') return { do: d, key: r.pick(CRICKET) }
      if (d === 'throw') return { do: d, side: r.pick(['mine', 'opp']) }
      if (d === 'score') return { do: d, answer: r.pick(ANSWERS) }
      if (d === 'busy') return { do: d, on: r.chance(0.5) }
      if (d === 'match') return r.chance(0.5) ? { do: d, rkey: 'm1', rounds: rounds(r, GAMES[0], r.int(0, 8)) } : { do: d, rkey: r.pick(['m2', 'm3', '']), rounds: rounds(r, GAMES[0], r.int(0, 8)) }
      return { do: d }
    })
    seqs.push({ opponent: r.pick(OPPONENTS), rounds: rounds(r, GAMES[0], r.int(0, 12)), steps })
  }
  const out = []
  for (const seq of seqs) {
    const w = world()
    const tracker = trackerOf(GAMES[0])
    let session = { rkey: 'm1', value: { trackerKind: 'game', opponent: seq.opponent, rounds: seq.rounds } }
    let busy = false
    const written = []
    const match = {
      get busy() {
        return busy
      },
      addRound: async (s, round) => {
        written.push(round)
        return written.answer
      },
    }
    const h = H.renderHook(() => H.CricketBoard({ tracker, session, match }))
    h.render()
    const read = () => {
      const tree = h.result
      const seg = find(tree, named('Segmented'))
      const buttons = findAll(tree, (el) => el.type === 'button')
      const status = find(tree, (el) => el.type === 'p' && el.props.role === 'status')
      const score = find(tree, (el) => named('Button')(el) && text(el.props.children) === 'Score the turn')
      const clear = find(tree, (el) => named('Button')(el) && text(el.props.children) === 'Clear')
      return {
        thrower: seg.props.value,
        options: seg.props.items.map((x) => x.label),
        targets: buttons.map((b) => b.props['aria-label']),
        status: text(status.props.children),
        scoreInert: !!score.props['aria-disabled'],
        clear: !!clear,
      }
    }
    const rows = []
    for (const step of seq.steps) {
      let wrote = null
      if (step.do === 'bump') {
        const label = CRICKET.indexOf(step.key)
        findAll(h.result, (el) => el.type === 'button')[label].props.onClick()
      } else if (step.do === 'throw') find(h.result, named('Segmented')).props.onChange(step.side)
      else if (step.do === 'score') {
        written.length = 0
        written.answer = step.answer
        const btn = find(h.result, (el) => named('Button')(el) && text(el.props.children) === 'Score the turn')
        await btn.props.onClick()
        await settle()
        wrote = written[0] ?? null
        // The store adds the round to the match, as addGameRound does.
        if (wrote && step.answer?.ok !== false) {
          session = { ...session, value: { ...session.value, rounds: [...session.value.rounds, { index: session.value.rounds.length, ...wrote }] } }
          h.render()
        }
      } else if (step.do === 'clear') {
        const btn = find(h.result, (el) => named('Button')(el) && text(el.props.children) === 'Clear')
        if (btn) btn.props.onClick()
      } else if (step.do === 'busy') {
        busy = step.on
        h.render()
      } else if (step.do === 'match') {
        session = { rkey: step.rkey, value: { trackerKind: 'game', opponent: seq.opponent, rounds: step.rounds } }
        h.render()
      }
      rows.push({ wrote, ...read() })
    }
    h.unmount()
    out.push({ opponent: seq.opponent, rounds: seq.rounds, steps: seq.steps, after: rows })
  }
  return out
}

// The hook alone, with keys the board never offers: array indices go first.
async function turnRows(H, r, times) {
  const KEYS = ['20', '19', '0', '007', '7', 'x', 'bull', 'n20', '4294967294', '4294967295', '-1', '1.5', '', 'é', 'é']
  const awkward = [['20', '20', '19'], ['bull', '20', 'n20', '3', '10', 'x', '2'], ['4294967295', '4294967294', '0', '007', '-1']]
  const seqs = awkward.map((keys) => keys.map((key) => ({ do: 'bump', key })).concat([{ do: 'commit', answer: { ok: false } }, { do: 'commit', answer: { ok: true } }]))
  for (let i = 0; i < 25 * times; i++) {
    seqs.push(Array.from({ length: r.int(2, 10) }, () => (r.chance(0.75) ? { do: 'bump', key: r.pick(KEYS) } : r.chance(0.7) ? { do: 'commit', answer: r.pick([{ ok: true }, { ok: false }, null]) } : { do: 'clear' })))
  }
  const out = []
  for (const steps of seqs) {
    const h = H.renderHook(() => H.useCricketTurn({ rkey: 'm1', value: { rounds: [] } }, { busy: false }))
    h.render()
    const rows = []
    for (const step of steps) {
      let wrote = null
      if (step.do === 'bump') h.result.bump(step.key)
      else if (step.do === 'clear') h.result.clear()
      else {
        await h.result.commit(async (who, fields) => {
          wrote = { thrower: who, fields }
          return step.answer
        })
        await settle()
      }
      rows.push({ wrote, pending: Object.entries(h.result.pending), count: h.result.pendingCount, thrower: h.result.thrower })
    }
    out.push({ steps, after: rows })
  }
  return out
}

/* ---- the photo viewer -------------------------------------------------------------- */

const ALTS = ['A dog on the beach', '  spaced  ', '', null, 'Zoë’s “cake”', '海']
const STATES = ['loaded', 'loading', 'failed']

// A step's `do`: `open` (`index`), `close`, `prev`, `next` (the foot's
// buttons, or Close with one photo), `key` (`key` pressed while the sheet is
// open), `gone` and `back` (the entry leaves the page and comes back), `fewer`
// (its photos cut to `count`).
async function photoRows(H, r, times) {
  const awkward = [
    { alts: ['A dog', '', 'Cake'], states: ['loaded', 'loading', 'failed'], steps: [{ do: 'open', index: 0 }, { do: 'next' }, { do: 'next' }, { do: 'next' }, { do: 'prev' }, { do: 'key', key: 'ArrowLeft' }, { do: 'key', key: 'ArrowLeft' }, { do: 'close' }] },
    { alts: ['Only one'], states: ['loaded'], steps: [{ do: 'open', index: 0 }, { do: 'key', key: 'ArrowRight' }, { do: 'next' }] },
    { alts: ['a', 'b', 'c', 'd'], states: ['loaded', 'loaded', 'loaded', 'loaded'], steps: [{ do: 'open', index: 3 }, { do: 'fewer', count: 2 }, { do: 'prev' }, { do: 'open', index: 3 }, { do: 'key', key: 'ArrowRight' }, { do: 'gone' }, { do: 'back' }] },
    { alts: ['a', null], states: ['failed', 'loading'], steps: [{ do: 'open', index: 1 }, { do: 'prev' }, { do: 'gone' }, { do: 'key', key: 'ArrowRight' }, { do: 'back' }, { do: 'key', key: 'ArrowRight' }] },
    { alts: [], states: [], steps: [{ do: 'open', index: 0 }, { do: 'next' }] },
  ]
  const seqs = [...awkward]
  for (let i = 0; i < 40 * times; i++) {
    const n = r.int(0, 4)
    const steps = Array.from({ length: r.int(2, 10) }, () => {
      const d = r.pick(['open', 'close', 'prev', 'next', 'next', 'prev', 'key', 'gone', 'back', 'fewer'])
      if (d === 'open') return { do: d, index: r.int(0, n) }
      if (d === 'key') return { do: d, key: r.pick(['ArrowLeft', 'ArrowRight', 'Enter']) }
      if (d === 'fewer') return { do: d, count: r.int(0, n) }
      return { do: d }
    })
    seqs.push({ alts: Array.from({ length: n }, () => r.pick(ALTS)), states: Array.from({ length: n }, () => r.pick(STATES)), steps })
  }
  const out = []
  for (const seq of seqs) {
    const w = world()
    let photos = seq.alts.map((alt, i) => ({ image: { $type: 'blob', ref: { $link: `cid${i}` }, mimeType: 'image/jpeg', size: 1000 }, ...(alt == null ? {} : { alt }) }))
    const states = [...seq.states]
    w.photoUrl = (img) => {
      const s = states[photos.indexOf(img)]
      return { src: s === 'loaded' ? 'blob:photo' : null, failed: s === 'failed', fail() {} }
    }
    let listener = null
    globalThis.document = {
      addEventListener: (type, fn) => {
        if (type === 'keydown') listener = fn
      },
      removeEventListener: (type, fn) => {
        if (type === 'keydown' && listener === fn) listener = null
      },
    }
    let viewer = null
    let found = true
    const props = () => {
      const open = !!viewer && found
      return { open, onClose: () => (viewer = null), did: DID, photos: open ? photos : [], index: viewer?.index || 0, onIndex: (index) => (viewer = viewer ? { ...viewer, index } : viewer), when: open ? 'Thursday 15 October, 20:43' : '' }
    }
    const h = H.renderHook(() => H.PhotoViewer(props()))
    h.render()
    const read = () => {
      const tree = h.result
      const sheet = tree.props
      const footer = sheet.footer
      const steps = findAll(footer, named('Button'))
      const figure = find(tree, (el) => el.type === 'figure')
      let picture = null
      let caption = null
      if (figure) {
        const pic = find(figure, named('Picture'))
        const p = H.renderHook(() => pic.type(pic.props))
        p.render()
        const img = find(p.result, (el) => el.type === 'img')
        const wait = find(p.result, (el) => el.type === 'span' && el.props.role === 'img')
        picture = img ? { loaded: true, label: img.props.alt } : { loaded: false, label: wait.props['aria-label'], words: text(find(wait, (el) => el.type === 'span' && !el.props.role)?.props.children) }
        caption = text(find(figure, (el) => el.type === 'figcaption').props.children)
      }
      const live = find(tree, (el) => el.type === 'p' && el.props['aria-live'] === 'polite')
      return {
        open: sheet.open,
        index: viewer?.index ?? null,
        title: sheet.title,
        foot: steps.length === 2 ? { first: !!steps[0].props['aria-disabled'], last: !!steps[1].props['aria-disabled'] } : text(steps[0]?.props.children),
        picture,
        caption,
        said: text(live.props.children),
      }
    }
    const rows = []
    for (const step of seq.steps) {
      const open = !!viewer && found
      if (step.do === 'open') viewer = { rkey: 'e1', index: step.index }
      else if (step.do === 'close') viewer = null
      else if (step.do === 'prev' || step.do === 'next') {
        if (open) {
          const buttons = findAll(h.result.props.footer, named('Button'))
          if (buttons.length === 2) buttons[step.do === 'prev' ? 0 : 1].props.onClick()
          else buttons[0]?.props.onClick()
        }
      } else if (step.do === 'key') {
        if (open && listener) listener({ key: step.key, altKey: false, ctrlKey: false, metaKey: false, defaultPrevented: false, target: { tagName: 'BUTTON' }, preventDefault() {} })
      } else if (step.do === 'gone') found = false
      else if (step.do === 'back') found = true
      else if (step.do === 'fewer') {
        photos = photos.slice(0, step.count)
        states.length = step.count
      }
      h.render()
      rows.push(read())
    }
    h.unmount()
    delete globalThis.document
    out.push({ alts: seq.alts, states: seq.states, steps: seq.steps, after: rows })
  }
  return out
}

/* ---- the clock's words ---------------------------------------------------------------- */

const NOW = Date.UTC(2026, 9, 18, 19, 20)
const AGO = [0, 1, 59, 60, 61, 3599, 3600, 3660, 3965, 7199, 86399, 86400, 360000, 360000 * 3 + 7]
const NAMES = ['Reading', '', null, 'Zoë’s run', '  spaced  ', '📚 Books', 'Run'.repeat(30)]

async function clockRows(H, r, times) {
  const startedAt = () => (r.chance(0.05) ? r.pick(['', 'not a date', new Date(NOW + 90000).toISOString()]) : new Date(NOW - (r.chance(0.5) ? r.pick(AGO) : r.int(0, 400000)) * 1000 - r.int(0, 999)).toISOString())
  const time = (name, k) => ({ uri: `at://${DID}/${NS}.time/${k}`, rkey: k, substrate: 'time', value: { name, categories: ['Fiction', 'Papers'] } })
  const pinned = async (fn) => {
    const real = Date.now
    Date.now = () => NOW
    try {
      return await fn()
    } finally {
      Date.now = real
    }
  }
  const stop = []
  const start = []
  const armed = []
  for (let i = 0; i < 70 * times; i++) {
    // stopClockWithToast: the running clock, its tracker found (with a name) or not.
    const w = world()
    const name = r.pick(NAMES)
    const known = r.chance(0.85)
    const at = startedAt()
    w.state.trackers = known ? [time(name ?? undefined, 't1')] : []
    w.state.runningTimer = { trackerUri: `at://${DID}/${NS}.time/t1`, startedAt: at, category: null }
    const ok = r.chance(0.9)
    w.answers.stopClock = () => ({ ok })
    await pinned(() => H.stopClockWithToast())
    stop.push({ startedAt: at, seconds: H.elapsedSeconds(at, NOW), name: known ? name : undefined, known, ok, toast: toast(w.toasts[0]) })
  }
  for (let i = 0; i < 70 * times; i++) {
    // startClockWithToast over another tracker's clock (or this one's, or none).
    const w = world()
    const other = r.pick(NAMES)
    const name = r.pick(NAMES)
    const known = r.chance(0.85)
    const at = startedAt()
    const running = r.pick(['other', 'other', 'other', 'same', 'none'])
    const me = time(name ?? undefined, 't2')
    w.state.trackers = known ? [time(other ?? undefined, 't1'), me] : [me]
    w.state.entriesByTracker = {}
    w.state.runningTimer = running === 'none' ? null : { trackerUri: `at://${DID}/${NS}.time/${running === 'same' ? 't2' : 't1'}`, startedAt: at, category: null }
    const ok = r.chance(0.9)
    w.answers.startClock = () => ({ ok })
    await pinned(() => H.startClockWithToast(me))
    start.push({ startedAt: at, seconds: H.elapsedSeconds(at, NOW), running, other: known ? other : undefined, known, name, ok, toast: toast(w.toasts[0]) })
  }
  for (let i = 0; i < 30 * times; i++) {
    // useArmedClock's stop.
    const w = world()
    const at = startedAt()
    const running = r.chance(0.85)
    w.state.trackers = [time('Reading', 't1')]
    w.state.runningTimer = running ? { trackerUri: `at://${DID}/${NS}.time/t1`, startedAt: at, category: 'Fiction' } : null
    const ok = r.chance(0.9)
    w.answers.stopClock = () => ({ ok })
    const h = H.renderHook(() => H.useArmedClock())
    await pinned(async () => {
      h.render()
      await h.result.stop()
    })
    h.unmount()
    armed.push({ startedAt: running ? at : undefined, seconds: running ? H.elapsedSeconds(at, NOW) : 0, ok, toast: toast(w.toasts[0]) })
  }
  return { now: new Date(NOW).toISOString(), stop, start, armed }
}

// hooks/useTrackerClock.js#lastCategoryFor(tracker), the category a start
// with none given takes, over the store's entries for the tracker in the
// store's order: `categories` as the record holds it (left out, a list, a
// name in it twice or spelled the other way, a string, a falsy or other
// value) and each entry's `choice` (left out, null, "", a category, one no
// longer listed; a number or true beside a list). Never a number beside a
// string, whose text the JS would search for the number's: the answer is
// always a string or null (the exporter stops otherwise).
async function lastCategoryRows(H, r, times, fail) {
  const NFC = 'caf\u00e9'
  const NFD = 'cafe\u0301'
  const awkward = [
    { categories: undefined, choices: ['Fiction'] },
    { categories: [], choices: ['Fiction'] },
    { categories: ['Fiction', 'Papers'], choices: [] },
    // The last session's category wins.
    { categories: ['Fiction', 'Papers'], choices: ['Fiction', 'Papers'] },
    // One no longer listed is passed over for an earlier one; nothing listed is none.
    { categories: ['Fiction', 'Papers'], choices: ['Papers', 'Poetry'] },
    { categories: ['Fiction'], choices: ['Poetry', null, '', undefined] },
    // The store's order, not the sessions' times.
    { categories: ['Fiction', 'Papers'], choices: ['Papers', 'Fiction'], startedAt: ['2026-10-18T10:00:00.000Z', '2026-10-17T10:00:00.000Z'] },
    // Spelled the other way: another category to the JS.
    { categories: [NFC], choices: [NFD] },
    { categories: [NFC, NFD], choices: [NFD] },
    // What is no category is passed over.
    { categories: ['Fiction', 'Papers'], choices: ['Papers', 5, true] },
    // A string where the list goes: the JS searches its text.
    { categories: 'Fiction, Papers', choices: ['Fic'] },
    { categories: 'Fiction', choices: ['Papers'] },
    { categories: '', choices: ['Fiction'] },
    { categories: 5, choices: ['Fiction'] },
    { categories: true, choices: ['Fiction'] },
    { categories: { 0: 'Fiction' }, choices: ['Fiction'] },
    { categories: null, choices: ['Fiction'] },
  ]
  const NAMES = ['Fiction', 'Papers', 'Poetry', 'Run', NFC, NFD, '']
  const cases = [...awkward]
  for (let i = 0; i < 60 * times; i++) {
    const text = r.chance(0.1)
    const categories = text ? r.pick(['Fiction, Papers', 'Run', NFC, 'Poetry and Papers']) : r.chance(0.08) ? r.pick([undefined, null, 0, {}]) : Array.from({ length: r.int(0, 3) }, () => r.pick(NAMES))
    const pool = text ? [...NAMES, null, undefined, 'Fic', 'ers'] : [...NAMES, ...NAMES, null, undefined, 5, true]
    cases.push({ categories, choices: Array.from({ length: r.int(0, 5) }, () => r.pick(pool)) })
  }
  const rows = []
  for (const c of cases) {
    const w = world()
    const value = { name: 'Reading' }
    if (c.categories !== undefined) value.categories = c.categories
    const tracker = { uri: `at://${DID}/${NS}.time/t1`, rkey: 't1', substrate: 'time', value }
    const entries = c.choices.map((choice, i) => {
      const v = { trackerKind: 'time', tracker: tracker.uri, value: 60 }
      if (choice !== undefined) v.choice = choice
      if (c.startedAt) v.startedAt = c.startedAt[i]
      return { rkey: `e${i}`, value: v }
    })
    w.state.entriesByTracker[tracker.uri] = entries
    const answer = H.lastCategoryFor(tracker)
    if (answer !== null && typeof answer !== 'string') fail(`lastCategoryFor answered ${JSON.stringify(answer)}`)
    rows.push({ categories: c.categories, entries, answer })
  }
  return rows
}

/* ---- the outputs ------------------------------------------------------------------------ */

async function make(name, { fail, times, seed }) {
  const H = await hooks(fail)
  const r = random(0x2b7 + seed + name.length * 7919)
  if (name === 'js-page-state-match') {
    return {
      games: GAMES,
      end: await endRows(H, r, times),
      rounds: await roundRows(H, r, times),
      foot: await footRows(H, r, times),
      sequences: await sequenceRows(H, r, times, fail),
      parts: await partRows(H, r, times, fail),
    }
  }
  if (name === 'js-page-state-cricket') return { game: GAMES[0], boards: await boardRows(H, r, times), turns: await turnRows(H, r, times) }
  if (name === 'js-page-state-photo') return { sequences: await photoRows(H, r, times) }
  if (name === 'js-page-state-clock') return { ...(await clockRows(H, r, times)), lastCategory: await lastCategoryRows(H, r, times, fail) }
  return fail(`no output ${name}`)
}

/** The same outputs with more draws, written nowhere: for a larger comparison. */
export function build(name, { fail, times = 10, seed = 1 }) {
  return make(name, { fail, times, seed })
}

export default function register({ fixture, fail }) {
  for (const [name, depth] of [['js-page-state-match', 3], ['js-page-state-cricket', 3], ['js-page-state-photo', 3], ['js-page-state-clock', 2]]) {
    fixture(name, () => make(name, { fail, ...ONCE }), { depth })
  }
}
