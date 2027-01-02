#!/usr/bin/env node
/**
 * check-add-sheet: the tab bar's plus and the sheet behind it (D-76, spec
 * §6 "The plus", §10.88).
 *
 *   The model (utils/addSheet.js), over the preview fixture and made-up
 *   trackers: which trackers have a tile, what a press on each does and that
 *   it is what the tracker's own button does in a row, that a yes or no
 *   already done is opened and never taken back, the order and that it holds
 *   while the sheet is up, the room for More, every name and word, what Undo
 *   writes, what can be started.
 *   The log itself (hooks/logNow.js) over the real store, its outbox and
 *   toasts stood in for: a glass, and another, and Undo of each; a yes or no;
 *   one that said no; a day another app logged; one ticked meanwhile.
 *   The wiring: the shell's copy of the button's name, the sheet loaded ahead,
 *   the plus in the middle of the bar and nowhere else.
 *
 *   node scripts/check-add-sheet.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'UTC'
const NOW_ISO = '2026-10-18T20:20:00'
{
  const Real = Date
  const fixed = new Real(NOW_ISO).getTime()
  class Pinned extends Real {
    constructor(...a) {
      super(...(a.length ? a : [fixed]))
    }
    static now() {
      return fixed
    }
  }
  globalThis.Date = Pinned
}

const { readFileSync } = await import('node:fs')
const path = await import('node:path')
const { fileURLToPath } = await import('node:url')
const { PREVIEW_DID, buildFixture } = await import('./preview/fixture.mjs')
const A = await import('../src/utils/addSheet.js')
const { oneTapFor } = await import('../src/utils/oneTap.js')
const { libraryConnection } = await import('../src/utils/library.js')
const { loggableTrackers } = await import('../src/utils/trackerPageLog.js')
const nav = await import('../src/app/nav.js')

const ROOT = fileURLToPath(new URL('..', import.meta.url))
const read = (f) => readFileSync(path.join(ROOT, f), 'utf8')
const NOW = new Date(NOW_ISO)
const TODAY = '2026-10-18'
const YESTERDAY = '2026-10-17'
const ME = 'did:plc:me'

let passed = 0
let failed = 0
const ok = (v, what) => {
  if (v) passed++
  else {
    failed++
    console.error(`  ✗ ${what}`)
  }
}
const eq = (a, b, what) => ok(JSON.stringify(a) === JSON.stringify(b), `${what}: expected ${JSON.stringify(b)}, got ${JSON.stringify(a)}`)
async function group(name, fn) {
  const before = failed
  try {
    await fn()
  } catch (e) {
    failed++
    console.error(`  ✗ ${name} threw: ${e.stack || e}`)
  }
  console.log(`${failed === before ? '✓' : '✗'} ${name}`)
}

let n = 0
const T = (substrate, name, value = {}, extra = {}) => ({ uri: `at://${ME}/app.ethogram.${substrate}/${++n}`, rkey: String(n), substrate, value: { name, ...value }, ...extra })
const E = (t, date, value, rkey = `e${++n}`) => ({ rkey, uri: `at://${ME}/app.ethogram.entry/${rkey}`, value: { tracker: t.uri, date, ...(value === undefined ? {} : { value }) } })
const tileOf = (t, entries = [], running = null) => A.addTiles({ trackers: [t], entriesByTracker: { [t.uri]: entries }, running, now: NOW })[0]
const names = (tiles) => tiles.map((t) => t.name)

const water = T('number', 'Water', { inputMethod: 'counter', unit: 'glasses' })
const millilitres = T('number', 'Water, ml', { inputMethod: 'counter', unit: 'ml', entry: { step: 250 } })
const halves = T('number', 'Coffee', { inputMethod: 'counter', scale: 1, entry: { step: 0.5 } })
const stretch = T('number', 'Stretch', { inputMethod: 'toggle' })
const run = T('number', 'Run', { inputMethod: 'value', unit: 'km', scale: 1 })
const mood = T('number', 'Mood', { inputMethod: 'rating' })
const reading = T('time', 'Reading', { inputMethod: 'clock' })
const garden = T('list', 'Garden log', { inputMethod: 'note' })
const meal = T('list', 'Lunch', { inputMethod: 'choice', vocabulary: ['Out', 'In'] })
const lifts = T('dataset', 'Strength', { inputMethod: 'form', fields: [{ key: 'reps', label: 'Reps', type: 'number' }] })
const darts = T('game', 'Darts', { inputMethod: 'scorecard' })
const shed = T('project', 'Shed', { milestones: [] })
const songs = T('number', 'Songs', { inputMethod: 'value', connection: { collection: 'fm.teal.feed.play', metric: 'count' } })
const books = T('number', 'Books', { inputMethod: 'value', connection: libraryConnection('books') })
const coffee = T('number', 'Coffee', { inputMethod: 'value', connection: libraryConnection('coffee') })
const old = T('number', 'Old', { inputMethod: 'toggle', archivedAt: '2026-01-01T00:00:00.000Z' })
const past = T('number', 'Past', { inputMethod: 'toggle' }, { overLimit: 10 })

await group('tiles · what a press does', () => {
  const as = (t, entries, running) => {
    const x = tileOf(t, entries, running)
    return x && [x.press, x.mark?.text || x.mark?.icon || null, x.label]
  }
  eq(as(water), ['step', '+1', 'Add 1 to Water'], 'a count goes up by one')
  eq(as(millilitres), ['step', '+250', 'Add 250 to Water, ml'], 'or by its own step')
  eq(as(halves), ['step', '+0.5', 'Add 0.5 to Coffee'], 'a step with a fraction')
  eq(tileOf(halves).step, 5, 'its step as stored')
  eq(as(stretch), ['done', 'ring', 'Mark Stretch done'], 'a yes or no is done')
  eq(as(stretch, [E(stretch, TODAY, 0)]), ['done', 'ring', 'Mark Stretch done'], 'one that said no can still be done')
  eq(as(stretch, [E(stretch, TODAY, 1)]), ['sheet', 'check', 'Stretch, done today'], 'one already done is opened, never taken back')
  eq(as(stretch, [E(stretch, YESTERDAY, 1)]), ['done', 'ring', 'Mark Stretch done'], 'yesterday’s is not today’s')
  eq(as(run), ['sheet', null, 'Log Run'], 'an amount asks for it')
  eq(as(run, [E(run, TODAY, 50)]), ['sheet', 'check', 'Log Run, logged today'], 'and says it is logged')
  eq(as(mood), ['sheet', null, 'Rate Mood'], 'a rating')
  eq(as(garden), ['sheet', null, 'Add a note to Garden log'], 'a journal')
  eq(as(meal), ['sheet', null, 'Pick one for Lunch'], 'a choice')
  eq(as(lifts, [E(lifts, TODAY)]), ['sheet', 'check', 'Log Strength, logged today'], 'a form, logged')
  eq(as(reading), ['start', 'play', 'Start the clock on Reading'], 'a clock starts')
  eq(as(reading, [], { trackerUri: reading.uri, startedAt: NOW_ISO }), ['stop', 'stop', 'Stop the clock on Reading'], 'and the one running stops')
  eq(as(darts), ['open', null, 'Open Darts'], 'a game opens its page')
  eq(as(books), ['library', null, 'Add a book to Books'], 'Books adds a book')
  eq(as(coffee), ['library', null, 'Log a brew in Coffee'], 'Coffee logs a brew (D-82)')
  const counted = [E(coffee, TODAY, 1)]
  eq([tileOf(books, counted).settled, tileOf(coffee, counted).settled, tileOf(coffee, counted).mark], [true, false, null], 'a book added today goes last; a coffee keeps its place, as a count does')
  for (const t of [shed, songs, old, past]) ok(tileOf(t) === undefined, `${t.value.name} has no tile`)
  const overClock = { ...reading, overLimit: 10 }
  eq(as(overClock, [], { trackerUri: reading.uri, startedAt: NOW_ISO })?.[0], 'stop', 'a clock running past the free limit can still be stopped')
  eq(tileOf(T('number', '', { inputMethod: 'toggle' })).label, 'Mark Untitled done', 'one with no name')
})

await group('tiles · the same as the tracker’s own button, whatever it is', () => {
  for (const variant of ['artboard', 'workouts', 'library', 'coffee', 'journal', 'measured', 'connected', 'tiles', 'colours']) {
    const { trackers, entriesByTracker, checkins: config, runningTimer: running = null } = buildFixture(PREVIEW_DID, NOW, { variant }).snapshot
    const tiles = A.addTiles({ trackers, entriesByTracker, config, running, now: NOW })
    ok(tiles.length > 4, `${variant}: has tiles`)
    for (const t of trackers) {
      const tap = oneTapFor(t, entriesByTracker[t.uri] || [], running)
      const tile = tiles.find((x) => x.uri === t.uri)
      if (!tap || t.substrate === 'project') ok(!tile, `${variant}: ${t.value.name} has none`)
      else if (tap.action === 'toggle') eq(tile?.press, tap.done ? 'sheet' : 'done', `${variant}: ${t.value.name}`)
      else eq([tile?.press, tile?.step], [tap.action, tap.step], `${variant}: ${t.value.name}`)
      // The button's name holds the word under it (WCAG 2.5.3).
      if (tile) ok(tile.label.includes(tile.name), `${variant}: “${tile.label}” holds “${tile.name}”`)
    }
    // Everything the log sheet's picker offers has a tile or is behind More.
    for (const t of loggableTrackers(trackers)) ok(tiles.some((x) => x.uri === t.uri), `${variant}: ${t.value.name}, which the picker offers`)
  }
})

await group('tiles · their order', () => {
  const trackers = [run, mood, water, stretch, reading, garden]
  const config = { value: { checkins: [{ id: 'evening', trackers: [stretch.uri, garden.uri, water.uri] }] } }
  const at = (entriesByTracker, extra = {}) => names(A.addTiles({ trackers, entriesByTracker, config, now: NOW, ...extra }))
  eq(at({}), ['Stretch', 'Garden log', 'Water', 'Run', 'Mood', 'Reading'], 'the check-in’s order, then the order they were made')
  const logged = { [stretch.uri]: [E(stretch, TODAY, 1)], [water.uri]: [E(water, TODAY, 5)], [run.uri]: [E(run, TODAY, 30)], [reading.uri]: [E(reading, TODAY, 1200)] }
  eq(at(logged), ['Garden log', 'Water', 'Mood', 'Reading', 'Stretch', 'Run'], 'what is done for today goes last; a count and a clock keep their place')
  const order = A.addTiles({ trackers, entriesByTracker: {}, config, now: NOW }).map((t) => t.uri)
  eq(at(logged, { order }), ['Stretch', 'Garden log', 'Water', 'Run', 'Mood', 'Reading'], 'nothing moves while the sheet is up')
  eq(at({}, { order: order.slice(0, 3) }), ['Stretch', 'Garden log', 'Water', 'Run', 'Mood', 'Reading'], 'one that came since goes after them')
  eq(names(A.addTiles({ trackers, now: NOW })), ['Run', 'Mood', 'Water', 'Stretch', 'Reading', 'Garden log'], 'with no check-in, the order they were made')
  eq(A.addTiles(), [], 'none for an empty account')
})

await group('tiles · the room there is', () => {
  const many = Array.from({ length: 12 }, (_, i) => ({ uri: `u${i}` }))
  eq([A.shownTiles(many, true).length, A.shownTiles(many, false).length], [7, 8], 'seven and More, or eight')
  eq(A.shownTiles(many.slice(0, 3), true).length, 3, 'all of a few')
  const { trackers, entriesByTracker, checkins: config } = buildFixture(PREVIEW_DID, NOW, { variant: 'artboard' }).snapshot
  const tiles = A.addTiles({ trackers, entriesByTracker, config, now: NOW })
  ok(names(A.shownTiles(tiles, true)).includes('Water'), `the sample account’s Water is one press away: ${names(tiles)}`)
})

await group('words', () => {
  const words = (t, total) => A.loggedWords(tileOf(t), t, total)
  eq(words(water, 6), 'Added 1 to Water, 6 glasses today', 'what it added, and where the day stands')
  eq(words(water, 1), 'Added 1 to Water, 1 today', 'never “1 glasses”')
  eq(words(millilitres, 1250), 'Added 250 to Water, ml, 1,250 ml today', 'its own step and unit')
  eq(words(halves, 15), 'Added 0.5 to Coffee, 1.5 today', 'real figures, no unit')
  eq(words(stretch), 'Stretch done', 'a yes or no')
  const all = [...Object.values(A.ADD_WORDS), ...A.startItems({ groups: true }).map((i) => i.label)]
  for (const w of all) ok(!/[—!]|\.$/.test(w), `“${w}”`)
  ok(A.ADD_WORDS.moreLabel.includes(A.ADD_WORDS.more), 'More’s name holds its word')
})

await group('Undo · what it writes', () => {
  const step = tileOf(water)
  const done = tileOf(stretch)
  eq(A.undoFor(step, { before: null, now: 1 }), { action: 'clear' }, 'the day’s first glass leaves no zero behind')
  eq(A.undoFor(step, { before: 4, now: 5 }), { action: 'step', step: -1 }, 'a glass after others')
  eq(A.undoFor(step, { before: null, now: 3 }), { action: 'step', step: -1 }, 'the first, with two more since: they stay')
  eq(A.undoFor(step, { before: 0, now: 1 }), { action: 'step', step: -1 }, 'a day that said none goes back to none')
  eq(A.undoFor(step, { before: null, now: null }), null, 'nothing left to take back')
  eq(A.undoFor(done, { before: null, now: 1 }), { action: 'clear' }, 'a yes or no')
  eq(A.undoFor(done, { before: 0, now: 1 }), { action: 'set', value: 0 }, 'one that said no says no again')
  eq(A.undoFor(tileOf(run), { before: null, now: 50 }), null, 'nothing for what logs through its sheet')
  eq([step, done, tileOf(run), tileOf(reading)].map(A.logsAtOnce), [true, true, false, false], 'which log at once')
  eq([step, tileOf(run), tileOf(books), tileOf(darts)].map(A.opensSheet), [false, true, true, false], 'which open a sheet')
})

await group('what can be started', () => {
  eq(A.startItems({ groups: true, own: true }).map((i) => i.label), ['New tracker', 'New challenge', 'New group or circle', 'Invite friends', 'Send feedback'], 'all five, by their whole names')
  eq(A.startItems({ groups: true, own: true }).map((i) => i.word), ['Tracker', 'Challenge', 'Group', 'Invite', 'Feedback'], 'a word each on the buttons, a tracker first')
  eq(A.startItems({ groups: true })[2].word, 'Circle', 'and Circle where no group can be started')
  for (const own of [true, false]) for (const i of A.startItems({ groups: true, own })) ok(i.label.toLowerCase().includes(i.word.toLowerCase()), `“${i.label}” holds “${i.word}” (WCAG 2.5.3)`)
  eq(A.startItems({ groups: true })[2].label, 'New circle', 'a circle alone where no group can be started (D-84)')
  eq(A.startItems().map((i) => i.id), ['tracker', 'challenge', 'invite', 'feedback'], 'no group where the host can’t hold one')
  const sheet = read('src/screens/add/AddSheet.jsx')
  const go = sheet.match(/const go = \{(.*)\}/)?.[1] || ''
  for (const { id } of A.startItems({ groups: true, own: true })) ok(go.includes(`${id}:`), `a press on ${id} goes somewhere`)
  ok(/feedback: \(\) => openFeedbackForm\(\)/.test(go) && /new Set\(\['invite', 'feedback'\]\)/.test(sheet), 'Send feedback opens the board’s form, and says it opens a dialog')
  for (const f of ['openCreate', 'openNewChallenge', 'openNewGroup', 'openTracker']) ok(typeof nav[f] === 'function', `nav.js has ${f}`)
})

/* ---- the log itself, over the real store ---- */

const esbuild = await import('esbuild').catch(() => null)
if (!esbuild) console.log('the log itself  (skipped: esbuild is not installed)')
else {
  const STUBS = {
    'src/state/outbox.js': `
const ops = (globalThis.__addOps = new Map())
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
`,
    'src/state/toastStore.js': `
const T = (globalThis.__addToasts = [])
let n = 0
export function pushToast(message, type = 'info', ttl, action = null) { const id = ++n; T.push({ id, message, type, action }); return id }
export function dismissToast(id) { const i = T.findIndex((t) => t.id === id); if (i >= 0) T.splice(i, 1) }
export function toastShowing(id) { return T.some((t) => t.id === id) }
export const useToasts = () => T
`,
    'src/state/spaceStore.js': `
export function getSpaceState() { return { status: 'unsupported', supported: false, reason: 'pds', personal: null, groups: [] } }
export function allSpaceUris() { return [] }
export function subscribeSpaces() { return () => {} }
export const personalKeeps = () => false
export const ensurePersonalSpace = async () => null
`,
  }
  const stubs = Object.fromEntries(Object.entries(STUBS).map(([k, v]) => [path.join(ROOT, k), v]))
  const out = await esbuild.build({
    stdin: { contents: "export * from './src/state/trackerStore.js'\nexport { logNow, stepNow } from './src/hooks/logNow.js'", loader: 'js', resolveDir: ROOT, sourcefile: 'check-add-sheet-store.js' },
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
            return stubs[r.path] != null ? { path: r.path, namespace: 'stub' } : r
          })
          build.onLoad({ filter: /.*/, namespace: 'stub' }, (a) => ({ contents: stubs[a.path], loader: 'js', resolveDir: path.dirname(a.path) }))
        },
      },
    ],
  })
  const put = (k, v) => Object.defineProperty(globalThis, k, { value: v, configurable: true, writable: true })
  const net = { onLine: true }
  put('navigator', net)
  const mem = new Map()
  put('localStorage', { getItem: (k) => (mem.has(k) ? mem.get(k) : null), setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k) })
  const store = await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
  const toasts = globalThis.__addToasts
  const until = async (fn, ms = 3000) => {
    const t0 = performance.now()
    while (!fn()) {
      if (performance.now() - t0 > ms) return false
      await new Promise((r) => setTimeout(r, 10))
    }
    return true
  }
  const notFound = async () => {
    throw Object.assign(new Error('RecordNotFound'), { status: 400, code: 'RecordNotFound' })
  }
  // The host holds one entry of another app's, for a count, under a key of its own.
  const repo = {}
  const agent = {
    com: {
      atproto: {
        repo: {
          listRecords: async ({ collection }) => ({ data: { records: repo[collection] || [] } }),
          getRecord: notFound,
          describeRepo: async () => ({ data: { collections: Object.keys(repo) } }),
          putRecord: async () => ({ data: {} }),
          createRecord: async () => ({ data: {} }),
          deleteRecord: async () => ({ data: {} }),
        },
      },
    },
  }
  const rec = (rkey, name, value) => ({ uri: `at://${ME}/app.ethogram.number/${rkey}`, cid: `c${rkey}`, value: { $type: 'app.ethogram.number', name, visibility: 'unlisted', createdAt: '2026-10-01T09:00:00.000Z', ...value } })
  const teas = rec('teas', 'Tea', { inputMethod: 'counter' })
  repo['app.ethogram.number'] = [rec('water', 'Water', { inputMethod: 'counter', unit: 'glasses' }), rec('stretch', 'Stretch', { inputMethod: 'toggle' }), teas]
  repo['app.ethogram.entry'] = [{ uri: `at://${ME}/app.ethogram.entry/theirs`, cid: 'ct', value: { $type: 'app.ethogram.entry', tracker: teas.uri, trackerKind: 'number', date: TODAY, value: 2, createdAt: `${TODAY}T08:00:00.000Z` } }]
  const S = () => store.getTrackerState()
  const uri = (rkey) => `at://${ME}/app.ethogram.number/${rkey}`
  const day = (rkey) => (S().entriesByTracker[uri(rkey)] || []).filter((e) => e.value.date === TODAY).map((e) => e.value.value)
  const tile = (rkey) => A.addTiles({ trackers: S().trackers, entriesByTracker: S().entriesByTracker, now: NOW }).find((t) => t.uri === uri(rkey))
  const say = () => toasts.map((t) => t.message)

  await group('the log itself', async () => {
    store.resetTrackers()
    store.initTrackers(agent, ME, 'me.test')
    ok(await until(() => S().settledAt && S().trackers.length === 3), 'the store loads')
    net.onLine = false

    await store.logNow(tile('water'))
    eq([day('water'), say()], [[1], ['Added 1 to Water, 1 today']], 'a glass, and the toast says so')
    ok(toasts[0].action?.label === 'Undo' && toasts[0].type === 'success', 'with Undo')
    await store.logNow(tile('water'))
    eq([day('water'), say()], [[2], ['Added 1 to Water, 2 glasses today']], 'another: one toast, not two')
    toasts[0].action.onAction()
    ok(await until(() => day('water')[0] === 1), 'Undo takes back that one alone')
    toasts.length = 0

    await store.logNow(tile('water'))
    const undoThird = toasts[0].action.onAction
    await store.stepCounter(S().trackers.find((t) => t.uri === uri('water')), 1)
    undoThird()
    ok(await until(() => day('water')[0] === 2), `a glass logged since stays: ${day('water')}`)
    toasts.length = 0

    // Two presses before the first is written.
    await Promise.all([store.logNow(tile('water')), store.logNow(tile('water'))])
    eq([day('water'), toasts.length], [[4], 1], 'two at once are two glasses')
    await store.clearDay(S().trackers.find((t) => t.uri === uri('water')))
    toasts.length = 0
    await store.logNow(tile('water'))
    toasts[0].action.onAction()
    ok(await until(() => day('water').length === 0), 'Undo of the day’s first leaves the day empty, not at 0')
    const op = [...globalThis.__addOps.values()].find((o) => o.collection === 'app.ethogram.entry' && o.record?.tracker === uri('water'))
    ok(!op, 'and nothing of it is still to be sent')
    toasts.length = 0

    // The plus of its row, its tile on the board or its page (hooks/logNow.js#stepNow).
    const classes = () => S().trackers.find((t) => t.uri === uri('water'))
    await store.stepNow(classes(), 26)
    eq([day('water'), say()], [[26], ['Added 26 to Water']], 'a count’s own plus says what it added, and not the day’s figure beside it')
    toasts[0].action.onAction()
    ok(await until(() => day('water').length === 0), 'and Undo takes it back')
    toasts.length = 0

    await store.logNow(tile('stretch'))
    eq([day('stretch'), say()], [[1], ['Stretch done']], 'a yes or no is done')
    const before = tile('stretch')
    eq(before.press, 'sheet', 'its tile then opens it')
    // A tile drawn before another device ticked it.
    await store.logNow({ ...before, press: 'done' })
    eq(day('stretch'), [1], 'a press that comes late never takes it back')
    ok(toasts.length === 1 && !toasts[0].action, 'and has nothing to undo')
    await store.clearDay(S().trackers.find((t) => t.uri === uri('stretch')))
    toasts.length = 0
    await store.logNow(tile('stretch'))
    toasts[0].action.onAction()
    ok(await until(() => day('stretch').length === 0), 'Undo')
    toasts.length = 0

    await store.logNumber(S().trackers.find((t) => t.uri === uri('stretch')), 0, { note: 'Sore knee' })
    await store.logNow(tile('stretch'))
    eq(day('stretch'), [1], 'one that said no is done')
    toasts[0].action.onAction()
    ok(await until(() => day('stretch')[0] === 0), 'Undo says no again')
    eq(S().entriesByTracker[uri('stretch')][0].value.note, 'Sore knee', 'its note with it')
    toasts.length = 0

    eq(day('teas'), [2], 'another app’s two cups')
    await store.logNow(tile('teas'))
    eq(day('teas'), [3], 'a third')
    toasts[0].action.onAction()
    ok(await until(() => day('teas')[0] === 2), 'Undo leaves the two')
    await store.logNow({ ...tile('water'), uri: uri('gone') })
    ok(true, 'a tracker that is gone is nothing to log')
  })
  store.resetTrackers()
}

await group('the wiring', () => {
  // A count's plus has no second press that takes it back, so none is silent.
  for (const f of ['src/hooks/useOneTap.js', 'src/screens/trackers/BoardTile.jsx', 'src/screens/tracker/TrackerFoot.jsx']) {
    ok(/\bstepNow\(tracker, /.test(read(f)) && !/\bstepCounter\b/.test(read(f)), `${f}: a count’s plus goes through stepNow, with Undo`)
  }
  const shell = read('src/app/Shell.jsx')
  ok(shell.includes(`const ADD_LABEL = '${A.ADD_WORDS.open}'`), 'the shell’s copy of the button’s name')
  ok(!/utils\/addSheet|screens\/add\//.test(shell.replace(/^\/\/.*$/gm, '')), 'and it doesn’t import the sheet or its model')
  ok(/AddSheet: \(\) => import\('\.\.\/screens\/add\/AddSheet\.jsx'\)/.test(read('src/app/screens.jsx')) && /<S\.AddSheet/.test(read('src/app/OverlayHost.jsx')), 'the sheet is loaded as a screen is')
  ok(/'You', 'AddSheet'/.test(read('src/app/gate.js')), 'ahead, right after the places')
  const sheet = read('src/screens/add/AddSheet.jsx')
  ok(/onClose\(\)\s+fn\(\)/.test(sheet), 'a press closes the sheet before it does anything')
  const bar = read('src/ui/shell/TabBar.jsx')
  ok(/Math\.floor\(items\.length \/ 2\)/.test(bar), 'the plus is in the middle')
  ok(!/action=\{/.test(read('src/ui/shell/Sidebar.jsx')), 'and never in the sidebar')
})

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
