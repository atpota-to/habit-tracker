// F-store-entries (02 §1.8, §2.9, §2.13, §2.21, §2.25; unit 3l of K3.4):
// trackerStore.js's entry actions run as they are, step by step, so the Swift
// store's entry writers (Store/TrackerStore+Number.swift, +List.swift,
// +Dataset.swift, +Game.swift, +Entries.swift and Store/Pure/GameScoring.swift)
// are checked against the JS after every step.
//
//   js-store-entries-steps.json   sequences of entry actions over one account's
//                                 trackers and entries (number, counter, toggle,
//                                 connected, archived, list, dataset, game and
//                                 time trackers, two kept in a space), with the
//                                 clock moving between some; after each step,
//                                 what the action answered and what the store
//                                 did and holds
//
//   js-store-entries-milestones.json
//                                 the store's project-step helpers
//                                 (Store/Pure/MilestoneOps.swift): stripLinkedDone,
//                                 keepReachableLinks and the steps each of
//                                 moveMilestone, moveMilestoneTo and
//                                 reorderMilestones hands putProject, lifted out of
//                                 trackerStore.js as check-timeprojgame.mjs lifts
//                                 the moves, over 02 §5.8's lists and drawn ones
//
// How it is run: trackerStore.js is bundled (esbuild, as store-core.mjs does)
// with its outbox in memory, its toasts and haptics recorded, and its new
// record keys (`generateRkey`) taken from the sequence's own list of TIDs, in
// order, as the Swift rig's `SequenceIDSource` hands them out, and
// `localStorage` its own, empty at each sequence's start. The account is
// signed in with a fake agent whose reads answer the account's records (the
// `pds` trackers and entries) and whose writes are never made: the flush's
// timer never fires, so every write stays queued. `Date.now()` is pinned and
// moves only at a `wait` step.
//
// How a step is spelled: `do` is the action (the JS export's name) and the
// rest its arguments: `tracker` names one of `trackers` (the store's copy when
// it is loaded, else the record as written there; `passed` overrides keys of
// its value for this call only, to show which copy an action reads); `entry` is
// the entry handed in as `{ rkey, value }` (from the store, or as it was last
// seen before a delete; a step may spell one whole, which `restoreEntry` puts
// in the store as it is: a record no writer of the app makes); `session` the
// key of a match. A JSON `null` argument is the JS's `null`; an argument left
// out is `undefined`. Two are typed in Swift where the JS takes any value
// (00 C-7): `setEntryVisibility`'s word (any but `public` is `unlisted` on
// both sides) and a game's result (`setGameResult` clears for any word that is
// not one, as Swift's nil does; `endGameSession` and `logGameSession` are
// handed only `win`, `loss`, `draw` or none, the only ones the JS's callers
// pass). And `editDay`'s note and `editListEntry`'s title, which the JS reads
// with `String(x)`, are run with `''` where the step says `null`: no caller
// hands either a `null`, and Swift's `.some(nil)` is that `''` (02 §2.25 #22).
//
// After the step: `answer` is what the action answered (left out for
// `undefined`); `rows` the step tracker's list, as `order` (its keys in order,
// or null when the store holds no list under the tracker) and `set` (the rows
// whose value this step made or changed, by key); `ops` the outbox ops the step
// queued or replaced (`key`, `type`, `space` when there is one, and `record`
// for a put, or `"row"` when the record is the value `set` holds for its key);
// `queued` how many ops the account has; `toasts` and `haptics` those this step
// raised; `conflicts` the store's double stops when the step changed them
// (`loadedConflicts` are those every sequence starts with).
//
// Every sequence is either on a list of awkward ones (02 §5.16 #1-6 and
// #9-11, §2.25's entry quirks, 01 correction 10, check-shell's entry cases,
// the game helpers) or drawn from a seeded generator (mulberry32), so a second
// run writes the same bytes.

import path from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')
const NS = 'to.atpota.tracker'
const STORE_JS = 'src/state/trackerStore.js'
const TID_JS = 'src/utils/tid.js'
const ME = 'did:plc:me'
const START = Date.UTC(2026, 9, 18, 19, 20) // 2026-10-18T19:20:00.000Z, 20:20 in London
const TODAY = '2026-10-18'
const YESTERDAY = '2026-10-17'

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

/* ---- the account ------------------------------------------------------------ */

const C = (name) => `${NS}.${name}`
const PERSONAL = `at://${ME}/space/${NS}.personal/self`
const MADE = '2026-09-01T08:00:00.000Z'

// Each tracker: its substrate, key and value; `space` for one kept in a space;
// `loaded: false` for one the store does not hold (handed in as it is).
const TRACKERS = {
  run: { substrate: 'number', rkey: '3kruntrack22', value: { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, entry: { min: 0, max: 500 }, visibility: 'public' } },
  capped: { substrate: 'number', rkey: '3kcappedtr22', value: { name: 'Capped', inputMethod: 'value', unit: 'km', scale: 0, entry: { max: 10 } } },
  water: { substrate: 'number', rkey: '3kwatertrk22', value: { name: 'Water', inputMethod: 'counter', scale: 0 } },
  stretch: { substrate: 'number', rkey: '3kstretchk22', value: { name: 'Stretch', inputMethod: 'toggle', scale: 0, visibility: 'unlisted' } },
  steps: { substrate: 'number', rkey: '3kstepstrk22', value: { name: 'Posts', inputMethod: 'value', connection: { collection: 'app.bsky.feed.post', metric: 'count', connectedAt: '2026-10-01T00:00:00.000Z' } } },
  old: { substrate: 'number', rkey: '3koldtrack22', value: { name: 'Old', inputMethod: 'counter', archivedAt: '2026-10-10T08:00:00.000Z' } },
  garden: { substrate: 'list', rkey: '3kgardenlst2', value: { name: 'Garden', inputMethod: 'note', visibility: 'public' } },
  mood: { substrate: 'list', rkey: '3kmoodlist22', value: { name: 'Mood', inputMethod: 'choice', vocabulary: ['good', 'meh', 'bad'] } },
  oldlist: { substrate: 'list', rkey: '3koldlist222', value: { name: 'Old notes', inputMethod: 'note', archivedAt: '2026-10-10T08:00:00.000Z' } },
  lift: { substrate: 'dataset', rkey: '3kliftdata22', value: { name: 'Lift', inputMethod: 'form', fields: [{ key: 'reps', label: 'Reps', type: 'number' }, { key: 'weight', label: 'Weight', type: 'number', scale: 1 }, { key: 'exercise', label: 'Exercise', type: 'text' }] } },
  darts: { substrate: 'game', rkey: '3kdartsgam22', value: { name: 'Darts', inputMethod: 'scorecard', format: 'versus', roundFields: [{ key: 'score', label: 'Score', type: 'number' }], scoring: { key: 'score', aggregation: 'sum', direction: 'high' } } },
  golf: { substrate: 'game', rkey: '3kgolfgame22', value: { name: 'Golf', inputMethod: 'scorecard', format: 'solo', roundFields: [{ key: 'strokes', label: 'Strokes', type: 'number' }], scoring: { key: 'strokes', aggregation: 'sum', direction: 'low' } } },
  bowl: { substrate: 'game', rkey: '3kbowlgame22', value: { name: 'Bowls', inputMethod: 'scorecard', format: 'versus', roundFields: [{ key: 'pins', label: 'Pins', type: 'number', scale: 1 }], scoring: { key: 'pins', aggregation: 'mean', direction: 'high' } } },
  rounds: { substrate: 'game', rkey: '3kroundsgm22', value: { name: 'Rounds', inputMethod: 'scorecard', format: 'versus', roundFields: [{ key: 'score', label: 'Score', type: 'number' }], scoring: { key: 'score', aggregation: 'count', direction: 'high' } } },
  chess: { substrate: 'game', rkey: '3kchessgam22', value: { name: 'Chess', inputMethod: 'scorecard', format: 'versus', resultMode: 'manual', roundFields: [] } },
  cricket: { substrate: 'game', rkey: '3kcricketg22', value: { name: 'Cricket', inputMethod: 'scorecard', format: 'versus', entryMode: 'cricket' } },
  oldgame: { substrate: 'game', rkey: '3koldgame222', value: { name: 'Old game', inputMethod: 'scorecard', format: 'solo', archivedAt: '2026-10-10T08:00:00.000Z' } },
  reading: { substrate: 'time', rkey: '3kreadtime22', value: { name: 'Reading', inputMethod: 'clock', categories: ['Deep'] } },
  secret: { substrate: 'number', rkey: '3ksecretnm22', space: PERSONAL, loaded: false, value: { name: 'Secret', inputMethod: 'counter', visibility: 'unlisted' } },
  secretlist: { substrate: 'list', rkey: '3ksecretls22', space: PERSONAL, loaded: false, value: { name: 'Diary', inputMethod: 'note' } },
}

const trackerUri = (t) => (t.space ? `${t.space}/${ME}/${C(t.substrate)}/${t.rkey}` : `at://${ME}/${C(t.substrate)}/${t.rkey}`)
const entryUri = (rkey) => `at://${ME}/${C('entry')}/${rkey}`

/** The account's entries as the PDS holds them (`rkey` `day:` is the day's own key). */
function seedEntries() {
  const U = (name) => trackerUri(TRACKERS[name])
  const E = (name, rkey, value) => ({ tracker: name, rkey, value: { $type: C('entry'), tracker: U(name), trackerKind: TRACKERS[name].substrate, ...value } })
  const darts = (rkey, date, mine, opp, extra) => E('darts', rkey, {
    date,
    rounds: mine.map((m, i) => ({ index: i, fields: [{ key: 'score', value: m }], oppFields: [{ key: 'score', value: opp[i] }] })),
    startedAt: `${date}T18:00:00.000Z`,
    visibility: 'unlisted',
    createdAt: `${date}T18:00:00.000Z`,
    ...extra,
  })
  return [
    E('run', 'day:2026-10-16', { date: '2026-10-16', value: 50, visibility: 'public', createdAt: '2026-10-16T07:00:00.000Z' }),
    E('run', 'day:2026-10-17', { date: YESTERDAY, value: 120, visibility: 'unlisted', createdAt: '2026-10-17T07:00:00.000Z', note: 'easy' }),
    E('run', 'day:2026-10-10', { date: '2026-10-10', value: 80, visibility: 'public', createdAt: '2026-10-10T12:00:00.000Z', auto: true, backfill: true }),
    E('water', 'day:2026-10-18', { date: TODAY, value: 3, visibility: 'unlisted', createdAt: '2026-10-18T08:00:00.000Z' }),
    E('stretch', 'day:2026-10-17', { date: YESTERDAY, value: 1, visibility: 'unlisted', createdAt: '2026-10-17T21:00:00.000Z' }),
    E('steps', 'day:2026-10-17', { date: YESTERDAY, value: 7, visibility: 'unlisted', createdAt: '2026-10-17T22:00:00.000Z' }),
    E('garden', '3kgardenent1', { date: YESTERDAY, value: 1, visibility: 'public', createdAt: '2026-10-17T16:00:00.000Z', note: 'Weeded' }),
    E('garden', '3kgardenent2', { date: TODAY, value: 1, visibility: 'public', createdAt: '2026-10-18T09:00:00.000Z', note: 'Watered', title: 'Evening', images: [{ alt: 'beds', image: { $link: 'bafyimg1' } }] }),
    E('mood', '3kmoodentr01', { date: TODAY, value: 1, visibility: 'unlisted', createdAt: '2026-10-18T07:30:00.000Z', choice: 'good' }),
    E('lift', '3kliftrow001', { date: YESTERDAY, fields: [{ key: 'reps', value: 5 }, { key: 'weight', value: 600 }], visibility: 'unlisted', createdAt: '2026-10-17T18:00:00.000Z', note: 'warm up' }),
    darts('3kdartsm0001', TODAY, [60], [45]),
    darts('3kdartsm0002', YESTERDAY, [60, 40], [30, 20], { endedAt: '2026-10-17T19:00:00.000Z', result: 'win', value: 100 }),
    darts('3kdartsm0003', '2026-10-16', [80], [20], { endedAt: '2026-10-16T19:00:00.000Z', result: 'loss', value: 80 }),
    E('golf', '3kgolfm00001', { date: YESTERDAY, rounds: [{ index: 0, fields: [{ key: 'strokes', value: 4 }] }], startedAt: '2026-10-17T10:00:00.000Z', endedAt: '2026-10-17T12:00:00.000Z', visibility: 'unlisted', createdAt: '2026-10-17T10:00:00.000Z', value: 4 }),
    E('bowl', '3kbowlm00001', { date: TODAY, rounds: [{ index: 0, fields: [{ key: 'pins', value: 75 }], oppFields: [{ key: 'pins', value: 80 }] }, { index: 1, fields: [{ key: 'pins', value: 82 }] }], startedAt: '2026-10-18T17:00:00.000Z', visibility: 'unlisted', createdAt: '2026-10-18T17:00:00.000Z', value: 79 }),
    E('cricket', '3kcrickm0001', { date: TODAY, rounds: [{ index: 0, fields: [{ key: 'n20', value: 3 }], oppFields: [{ key: 'n19', value: 2 }] }, { index: 1, fields: [{ key: 'n20', value: 2 }] }], startedAt: '2026-10-18T18:30:00.000Z', visibility: 'unlisted', createdAt: '2026-10-18T18:30:00.000Z', value: 40 }),
    E('chess', '3kchessm0001', { date: YESTERDAY, rounds: [], startedAt: '2026-10-17T20:00:00.000Z', endedAt: '2026-10-17T21:00:00.000Z', result: 'draw', opponent: 'Mira', visibility: 'unlisted', createdAt: '2026-10-17T20:00:00.000Z' }),
    E('reading', '3kreadses001', { date: TODAY, value: 60, startedAt: '2026-10-18T10:00:00.000Z', endedAt: '2026-10-18T10:01:00.000Z', visibility: 'unlisted', createdAt: '2026-10-18T10:01:00.000Z' }),
    E('reading', '3kreadses002', { date: TODAY, value: 30, startedAt: '2026-10-18T10:00:00.000Z', endedAt: '2026-10-18T10:00:30.000Z', visibility: 'unlisted', createdAt: '2026-10-18T10:00:30.000Z' }),
    E('reading', '3kreadses003', { date: TODAY, value: 600, startedAt: '2026-10-18T11:00:00.000Z', endedAt: '2026-10-18T11:10:00.000Z', visibility: 'unlisted', createdAt: '2026-10-18T11:10:00.000Z' }),
  ]
}

/* ---- the awkward ones ------------------------------------------------------- */

const IMG = (n) => ({ alt: `p${n}`, image: { $link: `bafyimg${n}` } })
const SIX = [1, 2, 3, 4, 5, 6].map(IMG)

// A day entry of a number tracker whose `value` no writer of the app stores
// (a hand-written record could), spelled whole for `restoreEntry`.
const ODD_DAY = (name, rkey, value) => ({
  rkey,
  value: { $type: C('entry'), tracker: trackerUri(TRACKERS[name]), trackerKind: 'number', date: TODAY, value, visibility: 'unlisted', createdAt: '2026-10-18T06:00:00.000Z' },
})
// A darts match whose rounds are not all objects, spelled whole.
const ODD_MATCH = {
  rkey: '3koddmatch01',
  value: {
    $type: C('entry'), tracker: trackerUri(TRACKERS.darts), trackerKind: 'game', date: TODAY,
    rounds: ['ab', [7, 8], null, 5, true, { index: 9, fields: [{ key: 'score', value: 4 }] }],
    startedAt: '2026-10-18T19:00:00.000Z', visibility: 'unlisted', createdAt: '2026-10-18T19:00:00.000Z',
  },
}

const AWKWARD = [
  {
    name: '02 §5.16 #1: a number day upserted, added to, then cleared',
    steps: [
      { do: 'logNumber', tracker: 'run', value: 5 },
      { do: 'logNumber', tracker: 'run', value: 3, opts: { op: 'add' } },
      { do: 'clearDay', tracker: 'run' },
      { do: 'logNumber', tracker: 'run', value: 7, opts: { date: YESTERDAY, note: 'felt good' } },
      { do: 'logNumber', tracker: 'run', value: 10, opts: { date: '', op: 'add', note: '' } },
    ],
  },
  {
    name: '02 §5.16 #2-4: the guardrail, an archived tracker, a connected one',
    steps: [
      { do: 'logNumber', tracker: 'capped', value: 11 },
      { do: 'logNumber', tracker: 'capped', value: 10 },
      { do: 'logNumber', tracker: 'capped', value: 1, opts: { op: 'add' } },
      { do: 'logNumber', tracker: 'run', value: -1 },
      { do: 'logNumber', tracker: 'run', value: 501 },
      { do: 'logNumber', tracker: 'old', value: 1 },
      { do: 'logNumber', tracker: 'steps', value: 1 },
      { do: 'clearDay', tracker: 'steps', date: YESTERDAY },
      { do: 'editDay', tracker: 'steps', date: YESTERDAY, value: 3 },
      { do: 'stepCounter', tracker: 'steps', delta: 1 },
      { do: 'stepCounter', tracker: 'old', delta: 1 },
      { do: 'clearDay', tracker: 'old', date: TODAY },
      { do: 'logNumber', tracker: 'garden', value: 1 },
      { do: 'clearDay', tracker: 'garden' },
    ],
  },
  {
    name: '02 §5.16 #5: ten taps of a counter, then one down past 0',
    steps: [
      ...Array.from({ length: 10 }, (_, i) => [{ do: 'stepCounter', tracker: 'water', delta: 1 }, ...(i < 9 ? [{ do: 'wait', ms: 1000 }] : [])]).flat(),
      { do: 'stepCounter', tracker: 'water', delta: -20 },
      { do: 'stepCounter', tracker: 'water', delta: 2, opts: { note: 'two' } },
      { do: 'clearDay', tracker: 'water' },
      { do: 'stepCounter', tracker: 'water', delta: 1 },
      { do: 'stepCounter', tracker: 'water', delta: 1, opts: { date: YESTERDAY } },
    ],
  },
  {
    name: '02 §5.16 #6: a toggle done and undone, and yesterday’s left',
    steps: [
      { do: 'tapToggle', tracker: 'stretch', opts: { note: 'hips' } },
      { do: 'tapToggle', tracker: 'stretch' },
      { do: 'tapToggle', tracker: 'stretch' },
      { do: 'untapToggle', tracker: 'stretch' },
      { do: 'tapToggle', tracker: 'old' },
      { do: 'tapToggle', tracker: 'steps' },
    ],
  },
  {
    name: '02 §5.16 #9: list entries',
    steps: [
      { do: 'addListEntry', tracker: 'garden', fields: { text: '  ', choice: '' } },
      { do: 'addListEntry', tracker: 'garden', fields: { text: ' Planted garlic ', images: SIX } },
      { do: 'addListEntry', tracker: 'mood', fields: { choice: ' meh ', title: '  ' } },
      { do: 'addListEntry', tracker: 'garden', fields: { text: 'Mulched', title: ' Beds ', date: YESTERDAY, images: [] } },
      { do: 'addListEntry', tracker: 'oldlist', fields: { text: 'x' } },
      { do: 'editListEntry', tracker: 'garden', entry: '3kgardenent2', fields: { text: ' Watered twice ' } },
      { do: 'editListEntry', tracker: 'garden', entry: '3kgardenent2', fields: { title: null } },
      { do: 'editListEntry', tracker: 'garden', entry: '3kgardenent2', fields: { title: '', images: [] } },
      { do: 'editListEntry', tracker: 'garden', entry: '3kgardenent1', fields: { text: '', choice: null } },
      { do: 'editListEntry', tracker: 'mood', entry: '3kmoodentr01', fields: { text: 'tired', choice: '' } },
      { do: 'editListEntry', tracker: 'garden', entry: '3kgardenent1', fields: { images: SIX } },
    ],
  },
  {
    name: '02 §5.16 #10: dataset rows',
    steps: [
      { do: 'addRow', tracker: 'lift', fields: { fields: [{ key: 'reps', value: 5 }, { value: 3 }] } },
      { do: 'addRow', tracker: 'lift', fields: { fields: [{ value: 3 }, { key: null, value: 1 }] } },
      { do: 'addRow', tracker: 'lift', fields: { fields: [{ key: 'exercise', text: 'Squat' }], note: '  heavy ', date: YESTERDAY, images: SIX } },
      { do: 'editRow', tracker: 'lift', entry: '3kliftrow001', fields: { note: '' } },
      { do: 'editRow', tracker: 'lift', entry: '3kliftrow001', fields: { fields: [{ key: 'reps', value: 6 }, { text: 'gone' }], note: ' strong ' } },
      { do: 'editRow', tracker: 'lift', entry: '3kliftrow001', fields: { fields: [] } },
      { do: 'deleteRow', tracker: 'lift', entry: '3kliftrow001' },
      { do: 'restoreEntry', tracker: 'lift', entry: '3kliftrow001' },
    ],
  },
  {
    name: '02 §5.16 #11: a delete undone before a flush, and visibility',
    steps: [
      { do: 'deleteListEntry', tracker: 'garden', entry: '3kgardenent2' },
      { do: 'restoreEntry', tracker: 'garden', entry: '3kgardenent2' },
      { do: 'restoreEntry', tracker: 'garden', entry: '3kgardenent2' },
      { do: 'setEntryVisibility', tracker: 'garden', entry: '3kgardenent2', visibility: 'public' },
      { do: 'setEntryVisibility', tracker: 'garden', entry: '3kgardenent2', visibility: 'friends' },
      { do: 'setEntryVisibility', tracker: 'mood', entry: '3kmoodentr01', visibility: 'unlisted' },
      { do: 'deleteTimeEntry', tracker: 'reading', entry: '3kreadses002' },
      { do: 'restoreEntry', tracker: 'reading', entry: '3kreadses002' },
    ],
  },
  {
    name: '01 correction 10 and 02 §2.25 #4-5: edits keep createdAt, no updatedAt, which copy is read',
    steps: [
      { do: 'editDay', tracker: 'run', date: YESTERDAY, value: 130 },
      { do: 'wait', ms: 60000 },
      { do: 'editDay', tracker: 'run', date: YESTERDAY, value: 131, opts: { note: '  hilly  ' } },
      { do: 'editDay', tracker: 'run', date: YESTERDAY, value: 132, opts: { note: '' } },
      { do: 'editDay', tracker: 'run', date: '2026-10-10', value: 90 },
      { do: 'editDay', tracker: 'run', date: '2026-10-11', value: 20, opts: { note: null } },
      { do: 'editDay', tracker: 'run', date: '2026-10-12', value: 900 },
      { do: 'editDay', tracker: 'old', date: TODAY, value: 2 },
      { do: 'logNumber', tracker: 'run', value: 20, passed: { visibility: 'unlisted', entry: { max: 10 } } },
      { do: 'logNumber', tracker: 'run', value: 9, passed: { visibility: 'unlisted', entry: { max: 10 }, unit: '' } },
      { do: 'logNumber', tracker: 'old', value: 1, passed: { archivedAt: null } },
      { do: 'logNumber', tracker: 'run', value: 1, passed: { archivedAt: '2026-10-01T00:00:00.000Z', connection: { collection: 'x.y.z' } } },
      { do: 'stepCounter', tracker: 'water', delta: 1, passed: { visibility: 'public' } },
      { do: 'setEntryVisibility', tracker: 'lift', entry: '3kliftrow001', visibility: 'public' },
    ],
  },
  {
    name: 'a toggle reads the day as the JS compares it ((v || 0) >= 1), and a null note or title clears',
    steps: [
      { do: 'restoreEntry', tracker: 'stretch', entry: ODD_DAY('stretch', '3koddtoggl01', '1') },
      { do: 'tapToggle', tracker: 'stretch' },
      { do: 'restoreEntry', tracker: 'stretch', entry: ODD_DAY('stretch', '3koddtoggl02', true) },
      { do: 'tapToggle', tracker: 'stretch' },
      { do: 'restoreEntry', tracker: 'stretch', entry: ODD_DAY('stretch', '3koddtoggl03', [1]) },
      { do: 'tapToggle', tracker: 'stretch', opts: { note: 'list' } },
      { do: 'restoreEntry', tracker: 'stretch', entry: ODD_DAY('stretch', '3koddtoggl04', '0') },
      { do: 'tapToggle', tracker: 'stretch' },
      { do: 'clearDay', tracker: 'stretch' },
      { do: 'restoreEntry', tracker: 'stretch', entry: ODD_DAY('stretch', '3koddtoggl05', 'abc') },
      { do: 'tapToggle', tracker: 'stretch' },
      { do: 'restoreEntry', tracker: 'stretch', entry: ODD_DAY('stretch', '3koddtoggl06', [2, 3]) },
      { do: 'tapToggle', tracker: 'stretch' },
      { do: 'restoreEntry', tracker: 'stretch', entry: ODD_DAY('stretch', '3koddtoggl06', [2, 3]) },
      { do: 'tapToggle', tracker: 'stretch' },
      { do: 'restoreEntry', tracker: 'old', entry: ODD_DAY('old', '3koddtoggl07', '5') },
      { do: 'tapToggle', tracker: 'old' },
      { do: 'restoreEntry', tracker: 'steps', entry: ODD_DAY('steps', '3koddtoggl08', '1') },
      { do: 'tapToggle', tracker: 'steps' },
      { do: 'editDay', tracker: 'run', date: YESTERDAY, value: 121, opts: { note: null } },
      { do: 'editDay', tracker: 'run', date: TODAY, value: 2, opts: { note: null } },
      { do: 'editListEntry', tracker: 'garden', entry: '3kgardenent2', fields: { title: null, text: 'kept' } },
    ],
  },
  {
    name: 'a round taken out of a match whose rounds are not all objects: the rest spread as the JS spreads them',
    steps: [
      { do: 'restoreEntry', tracker: 'darts', entry: ODD_MATCH },
      { do: 'deleteGameRound', tracker: 'darts', session: '3koddmatch01', index: 2 },
      { do: 'deleteGameRound', tracker: 'darts', session: '3koddmatch01', index: 9 },
    ],
  },
  {
    name: 'applyPreset',
    steps: [
      { do: 'applyPreset', tracker: 'water', preset: null },
      { do: 'applyPreset', tracker: 'water', preset: { value: null } },
      { do: 'applyPreset', tracker: 'water', preset: { value: 2, op: 'add', note: 'coffee' } },
      { do: 'applyPreset', tracker: 'water', preset: { value: 2, op: 'add', note: 'coffee' }, note: '  tea  ' },
      { do: 'applyPreset', tracker: 'water', preset: { value: 0 }, note: '   ' },
      { do: 'applyPreset', tracker: 'capped', preset: { value: 12, op: 'set' } },
    ],
  },
  {
    name: 'a scored versus match: rounds, the end, corrections',
    steps: [
      { do: 'startGameSession', tracker: 'darts', fields: { opponent: '  Mira ' } },
      { do: 'addGameRound', tracker: 'darts', session: 'NEW', round: { fields: [{ key: 'score', value: 60 }, { value: 1 }], oppFields: [{ key: 'score', value: 41 }], note: 'dropped' } },
      { do: 'addGameRound', tracker: 'darts', session: 'NEW', round: { fields: [{ key: 'score', value: 26 }], oppFields: [] } },
      { do: 'editGameRound', tracker: 'darts', session: 'NEW', index: 1, round: { fields: [{ key: 'score', value: 45 }], oppFields: [{ key: 'score', value: 100 }] } },
      { do: 'wait', ms: 600000 },
      { do: 'endGameSession', tracker: 'darts', session: 'NEW' },
      { do: 'editGameRound', tracker: 'darts', session: 'NEW', index: 0, round: { fields: [{ key: 'score', value: 140 }], oppFields: [{ key: 'score', value: 41 }] } },
      { do: 'deleteGameRound', tracker: 'darts', session: 'NEW', index: 0 },
      { do: 'setGameResult', tracker: 'darts', session: 'NEW', result: 'draw' },
      { do: 'addGameRound', tracker: 'darts', session: 'NEW', round: { fields: [{ key: 'score', value: 1 }] } },
      { do: 'setGameResult', tracker: 'darts', session: 'NEW', result: 'forfeit' },
      { do: 'setGameOpponent', tracker: 'darts', session: 'NEW', opponent: '   ' },
      { do: 'setGameOpponent', tracker: 'darts', session: 'NEW', opponent: ' Jonas ' },
      { do: 'editGameRound', tracker: 'darts', session: '3kdartsm0003', index: 0, round: { fields: [{ key: 'score', value: 10 }], oppFields: [{ key: 'score', value: 20 }] } },
      { do: 'addGameRound', tracker: 'darts', session: '3kdartsm0002', round: { fields: [{ key: 'score', value: 0 }], oppFields: [{ key: 'score', value: 99 }] } },
      { do: 'editGameRound', tracker: 'darts', session: '3kdartsm0001', index: 7, round: { fields: [] } },
      { do: 'addGameRound', tracker: 'darts', session: 'nope', round: { fields: [] } },
      { do: 'endGameSession', tracker: 'darts', session: '3kdartsm0001', fields: { result: 'loss' } },
      { do: 'deleteGameSession', tracker: 'darts', session: '3kdartsm0002' },
      { do: 'cancelGameSession', tracker: 'darts', session: '3kdartsm0001' },
    ],
  },
  {
    name: 'solo, manual, count, mean and Cricket games',
    steps: [
      { do: 'addGameRound', tracker: 'golf', session: '3kgolfm00001', round: { fields: [{ key: 'strokes', value: 5 }] } },
      { do: 'startGameSession', tracker: 'golf', fields: { date: YESTERDAY } },
      { do: 'addGameRound', tracker: 'golf', session: 'NEW', round: { fields: [{ key: 'strokes', value: 3 }], oppFields: [{ key: 'strokes', value: 9 }] } },
      { do: 'endGameSession', tracker: 'golf', session: 'NEW' },
      { do: 'endGameSession', tracker: 'chess', session: '3kchessm0001' },
      { do: 'logGameSession', tracker: 'chess', fields: { rounds: [], opponent: 'Ana', result: 'win' } },
      { do: 'logGameSession', tracker: 'chess', fields: { rounds: [{ fields: [] }], result: null } },
      { do: 'addGameRound', tracker: 'rounds', session: 'NONE', round: { fields: [] } },
      { do: 'logGameSession', tracker: 'rounds', fields: { rounds: [{ fields: [] }, { fields: [{ key: 'score', value: 2 }] }, { oppFields: [{ key: 'score', value: 9 }] }] } },
      { do: 'addGameRound', tracker: 'bowl', session: '3kbowlm00001', round: { fields: [{ key: 'pins', value: 90 }], oppFields: [{ key: 'pins', value: 60 }] } },
      { do: 'endGameSession', tracker: 'bowl', session: '3kbowlm00001' },
      { do: 'deleteGameRound', tracker: 'bowl', session: '3kbowlm00001', index: 1 },
      { do: 'addGameRound', tracker: 'cricket', session: '3kcrickm0001', round: { fields: [{ key: 'n19', value: 3 }, { key: 'bull', value: 1 }], oppFields: [{ key: 'n20', value: 3 }] } },
      { do: 'endGameSession', tracker: 'cricket', session: '3kcrickm0001' },
      { do: 'logGameSession', tracker: 'cricket', fields: { rounds: [], opponent: 'Bo' } },
      { do: 'startGameSession', tracker: 'oldgame' },
      { do: 'logGameSession', tracker: 'oldgame', fields: { rounds: [] } },
    ],
  },
  {
    name: 'trackers kept in a space, and the day moving past midnight',
    steps: [
      { do: 'stepCounter', tracker: 'secret', delta: 2 },
      { do: 'logNumber', tracker: 'secret', value: 4, opts: { op: 'add' } },
      { do: 'clearDay', tracker: 'secret' },
      { do: 'addListEntry', tracker: 'secretlist', fields: { text: 'a private page' } },
      { do: 'wait', ms: 4 * 3600000 },
      { do: 'tapToggle', tracker: 'stretch' },
      { do: 'stepCounter', tracker: 'water', delta: 1 },
      { do: 'addListEntry', tracker: 'garden', fields: { text: 'after midnight' } },
    ],
  },
]

/* ---- drawn sequences --------------------------------------------------------- */

const NUMBERS = ['run', 'capped', 'water', 'stretch', 'steps', 'old', 'secret']
const LISTS = ['garden', 'mood', 'oldlist', 'secretlist']
const GAMES = ['darts', 'golf', 'bowl', 'rounds', 'chess', 'cricket', 'oldgame']
const DATES = [undefined, undefined, TODAY, YESTERDAY, '2026-10-01', '']
const NOTES = [undefined, undefined, '', 'felt good', '  padded  ', null]
const TEXTS = [undefined, '', '  ', 'Planted', '  Weeded beds  ', null]
const opt = (o) => Object.fromEntries(Object.entries(o).filter(([, v]) => v !== undefined))

function drawRound(r, key) {
  const cell = () => (r.chance(0.15) ? r.pick([{ value: 3 }, null, 'x', { key: null, value: 1 }]) : { key: r.chance(0.85) ? key : 'other', value: r.int(0, 60) })
  const round = { fields: Array.from({ length: r.int(0, 2) }, cell) }
  if (r.chance(0.7)) round.oppFields = Array.from({ length: r.int(0, 2) }, cell)
  if (r.chance(0.1)) round.fields = 'not a list'
  return round
}

function cricketRound(r) {
  const side = () => Array.from({ length: r.int(0, 2) }, () => ({ key: r.pick(['n20', 'n19', 'n18', 'n17', 'n16', 'n15', 'bull']), value: r.int(0, 3) }))
  return { fields: side(), oppFields: side() }
}

function drawStep(r, sessions, deleted) {
  const roll = r.next()
  const tracker = (list) => (r.chance(0.92) ? r.pick(list) : r.pick(Object.keys(TRACKERS)))
  const entryOf = (name) => {
    const own = sessions[name] || []
    if (deleted.length && r.chance(0.15)) return r.pick(deleted)
    if (r.chance(0.25)) return 'NEW'
    return own.length && r.chance(0.9) ? r.pick(own) : 'nope'
  }
  const passed = () => (r.chance(0.12) ? r.pick([{ visibility: 'public' }, { archivedAt: null }, { entry: { max: 3 } }, { archivedAt: '2026-10-01T00:00:00.000Z' }]) : undefined)
  if (roll < 0.14) {
    const t = tracker(NUMBERS)
    return opt({ do: 'logNumber', tracker: t, value: r.pick([0, 1, 5, 11, -3, 499, 501, 1000]), opts: opt({ op: r.pick([undefined, 'set', 'add']), date: r.pick(DATES), note: r.pick(NOTES) }), passed: passed() })
  }
  if (roll < 0.24) return opt({ do: 'stepCounter', tracker: tracker(NUMBERS), delta: r.pick([1, 1, -1, 5, -20]), opts: opt({ date: r.pick(DATES), note: r.pick([undefined, '', 'n']) }), passed: passed() })
  if (roll < 0.3) return opt({ do: r.pick(['tapToggle', 'untapToggle']), tracker: tracker(['stretch', 'stretch', 'water', 'steps', 'old']), opts: opt({ note: r.pick([undefined, 'hips']) }) })
  if (roll < 0.35) return opt({ do: 'clearDay', tracker: tracker(NUMBERS), date: r.pick(DATES) })
  if (roll < 0.4) return opt({ do: 'editDay', tracker: tracker(NUMBERS), date: r.pick([TODAY, YESTERDAY, '2026-10-10']), value: r.pick([0, 4, 12, 600]), opts: opt({ note: r.pick(NOTES) }), passed: passed() })
  if (roll < 0.46) {
    const images = r.chance(0.3) ? SIX.slice(0, r.int(0, 6)) : undefined
    return opt({ do: 'addListEntry', tracker: tracker(LISTS), fields: opt({ text: r.pick(TEXTS), title: r.pick(TEXTS), choice: r.pick([undefined, '', ' good ', null]), date: r.pick(DATES), images }) })
  }
  if (roll < 0.51) {
    const t = tracker(LISTS)
    const images = r.chance(0.25) ? SIX.slice(0, r.int(0, 6)) : undefined
    return { do: 'editListEntry', tracker: t, entry: entryOf(t), fields: opt({ text: r.pick(TEXTS), title: r.pick(TEXTS), choice: r.pick([undefined, '', ' bad ', null]), images }) }
  }
  if (roll < 0.55) {
    const fields = Array.from({ length: r.int(0, 3) }, () => r.pick([{ key: 'reps', value: r.int(1, 12) }, { key: 'weight', value: r.int(100, 900) }, { key: 'exercise', text: 'Row' }, { value: 1 }, { key: null }]))
    return opt({ do: 'addRow', tracker: tracker(['lift']), fields: opt({ fields, note: r.pick(NOTES), date: r.pick(DATES), images: r.chance(0.2) ? SIX : undefined }) })
  }
  if (roll < 0.59) {
    const t = tracker(['lift'])
    return { do: 'editRow', tracker: t, entry: entryOf(t), fields: opt({ fields: r.chance(0.6) ? [{ key: 'reps', value: r.int(1, 12) }, { value: 2 }] : undefined, note: r.pick(NOTES) }) }
  }
  if (roll < 0.64) {
    const t = r.pick([...LISTS, 'lift', 'reading', 'run'])
    return { do: r.pick(['deleteListEntry', 'deleteRow', 'deleteTimeEntry']), tracker: t, entry: entryOf(t) }
  }
  if (roll < 0.68) {
    const t = r.pick([...LISTS, 'lift', 'reading', 'darts', 'run'])
    return { do: 'restoreEntry', tracker: t, entry: deleted.length ? r.pick(deleted) : entryOf(t) }
  }
  if (roll < 0.71) {
    const t = r.pick([...LISTS, 'lift', 'run', 'darts'])
    return { do: 'setEntryVisibility', tracker: t, entry: entryOf(t), visibility: r.pick(['public', 'unlisted', 'friends']) }
  }
  if (roll < 0.75) return opt({ do: 'startGameSession', tracker: tracker(GAMES), fields: opt({ opponent: r.pick([undefined, '', ' Mira ']), date: r.pick(DATES) }) })
  if (roll < 0.86) {
    const t = tracker(GAMES)
    const key = TRACKERS[t]?.value?.scoring?.key || 'score'
    const round = t === 'cricket' ? cricketRound(r) : drawRound(r, key)
    const kind = r.pick(['addGameRound', 'addGameRound', 'editGameRound', 'deleteGameRound'])
    return opt({ do: kind, tracker: t, session: entryOf(t), index: kind === 'addGameRound' ? undefined : r.int(0, 2), round: kind === 'deleteGameRound' ? undefined : round })
  }
  if (roll < 0.9) {
    const t = tracker(GAMES)
    return { do: 'endGameSession', tracker: t, session: entryOf(t), fields: opt({ result: r.pick([undefined, undefined, 'win', 'loss', null]) }) }
  }
  if (roll < 0.93) {
    const t = tracker(GAMES)
    return r.chance(0.5)
      ? { do: 'setGameResult', tracker: t, session: entryOf(t), result: r.pick(['win', 'loss', 'draw', 'x', null]) }
      : { do: 'setGameOpponent', tracker: t, session: entryOf(t), opponent: r.pick(['', ' Bo ', null]) }
  }
  if (roll < 0.96) {
    const t = tracker(GAMES)
    const key = TRACKERS[t]?.value?.scoring?.key || 'score'
    const rounds = Array.from({ length: r.int(0, 3) }, () => (t === 'cricket' ? cricketRound(r) : drawRound(r, key)))
    return { do: 'logGameSession', tracker: t, fields: opt({ rounds, opponent: r.pick([undefined, ' Ana ']), result: r.pick([undefined, 'draw', 'win', null]), date: r.pick(DATES) }) }
  }
  return { do: 'wait', ms: r.pick([1000, 60000, 3600000, 4 * 3600000]) }
}

function drawSequence(r, n) {
  // The keys each tracker's list holds, as far as the generator can tell
  // (seeded rows; a new key is spelled NEW until it is known).
  const sessions = {}
  for (const e of seedEntries()) (sessions[e.tracker] ||= []).push(e.rkey.startsWith('day:') ? 'nope' : e.rkey)
  const deleted = ['3kgardenent1', '3kliftrow001', '3kdartsm0002', '3kreadses002']
  const steps = Array.from({ length: r.int(6, 14) }, () => drawStep(r, sessions, deleted))
  return { name: `drawn ${n}`, steps }
}

/* ---- the run ------------------------------------------------------------------ */

const OUTBOX_IN_MEMORY = `
const ops = (globalThis.__storeEntriesOps = new Map())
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
const T = (globalThis.__storeEntriesToasts = [])
let n = 0
export const ACTION_TTL = 8000
export function pushToast(message, type = 'info') { const id = ++n; T.push({ id, message, type }); return id }
export function dismissToast(id) { const i = T.findIndex((t) => t.id === id); if (i >= 0) T.splice(i, 1) }
export function toastShowing(id) { return T.some((t) => t.id === id) }
export function holdToast() {}
export const useToasts = () => T
`
const HAPTICS = `
const H = (globalThis.__storeEntriesHaptics = [])
export function setHapticsEnabled() {}
export function isHapticsSupported() { return false }
export function haptic(kind = 'light') { H.push(kind) }
`
const tidStandIn = (real) => `
export * from ${JSON.stringify(real)}
export function generateRkey() {
  const tids = globalThis.__storeEntriesTids
  if (!tids.length) throw new Error('a TID was drawn that the sequence did not hand out')
  return tids.shift()
}
`

async function bundleStore(fail) {
  let esbuild
  try {
    esbuild = await import('esbuild')
  } catch {
    fail('esbuild is not installed. Run npm install in the repo root (Vite brings it).')
  }
  const entry = path.join(ROOT, STORE_JS)
  const tid = path.join(ROOT, TID_JS)
  const standIns = {
    [path.join(ROOT, 'src/state/outbox.js')]: OUTBOX_IN_MEMORY,
    [path.join(ROOT, 'src/state/toastStore.js')]: TOASTS,
    [path.join(ROOT, 'src/utils/haptics.js')]: HAPTICS,
    [tid]: tidStandIn(tid),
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
          },
        },
      ],
    })
  } catch (err) {
    fail(`${STORE_JS} did not bundle:\n${err.message}`)
  }
  return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
}

// Lets every promise the steps started settle: nothing they wait for is a
// timer, so a few turns of the event loop are enough.
async function settle() {
  for (let i = 0; i < 40; i++) await new Promise((r) => setImmediate(r))
}

const plain = (x) => (x === undefined ? undefined : JSON.parse(JSON.stringify(x)))
// Two values the same as JSON, whatever order their keys are in (a record
// that loses and gets back a key, as withRounds does with `result`, holds
// the same value with its keys in another order).
const canon = (x) => JSON.stringify(x, (_, v) => (v && typeof v === 'object' && !Array.isArray(v) ? Object.fromEntries(Object.entries(v).sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0))) : v))
const same = (a, b) => canon(a) === canon(b)

async function runAll(store, sequences, deterministicEntryRkey, fail) {
  const ops = globalThis.__storeEntriesOps
  const toasts = globalThis.__storeEntriesToasts
  const haptics = globalThis.__storeEntriesHaptics

  // The account's records, with each number entry at its day's own key.
  const seeded = []
  for (const e of seedEntries()) {
    const rkey = e.rkey.startsWith('day:') ? await deterministicEntryRkey(e.value.tracker, e.rkey.slice(4)) : e.rkey
    seeded.push({ ...e, rkey })
  }
  const trackers = Object.fromEntries(
    Object.entries(TRACKERS).map(([name, t]) => [name, { ...t, uri: trackerUri(t), collection: C(t.substrate), value: { $type: C(t.substrate), ...t.value, createdAt: MADE } }]),
  )
  const list = async (a) => {
    const records = []
    for (const t of Object.values(trackers)) if (t.loaded !== false && t.collection === a?.collection) records.push({ uri: t.uri, cid: `bafy${t.rkey}`, value: t.value })
    if (a?.collection === C('entry')) for (const e of seeded) records.push({ uri: entryUri(e.rkey), cid: `bafy${e.rkey}`, value: e.value })
    return { data: { records, collections: [] } }
  }
  const none = async () => {
    throw Object.assign(new Error('Could not locate record'), { status: 400, error: 'RecordNotFound' })
  }
  const never = async () => fail('a write was made: the flush should never run')
  const repo = { listRecords: list, describeRepo: list, getRecord: none, putRecord: never, deleteRecord: never, createRecord: never }
  const agent = { com: { atproto: { repo, space: { putRecord: never, deleteRecord: never } } } }

  const RealDate = Date
  const realSetTimeout = globalThis.setTimeout
  const realClearTimeout = globalThis.clearTimeout
  let now = START
  class Pinned extends RealDate {
    constructor(...a) {
      super(...(a.length ? a : [now]))
    }
    static now() {
      return now
    }
  }
  const nav0 = Object.getOwnPropertyDescriptor(globalThis, 'navigator')
  // localStorage is the exporter's, empty at each sequence's start, so no
  // snapshot (this run's, or one another exporter left in the process)
  // paints a sequence, as none paints the Swift rig's.
  const storage0 = Object.getOwnPropertyDescriptor(globalThis, 'localStorage')
  const stored = new Map()
  const localStorage = {
    getItem: (k) => (stored.has(k) ? stored.get(k) : null),
    setItem: (k, v) => void stored.set(k, String(v)),
    removeItem: (k) => void stored.delete(k),
    clear: () => stored.clear(),
    key: (i) => [...stored.keys()][i] ?? null,
    get length() {
      return stored.size
    },
  }
  const TIDS = Array.from({ length: 40 }, (_, i) => `3knewtid${String(i + 1).padStart(3, '0')}22`)

  const out = []
  let loadedConflicts = null
  try {
    globalThis.Date = Pinned
    Object.defineProperty(globalThis, 'localStorage', { value: localStorage, configurable: true, writable: true })
    globalThis.setTimeout = () => ({ id: 0 })
    globalThis.clearTimeout = () => {}
    for (const seq of sequences) {
      store.resetTrackers()
      await settle()
      ops.clear()
      stored.clear()
      now = START
      Object.defineProperty(globalThis, 'navigator', { value: { onLine: true }, configurable: true, writable: true })
      globalThis.__storeEntriesTids = [...TIDS]
      store.initTrackers(agent, ME, 'me.test')
      await settle()
      const state0 = store.getTrackerState()
      if (state0.status !== 'ready') fail(`${seq.name}: the store did not load (${state0.status})`)
      if (ops.size) fail(`${seq.name}: the load queued ${ops.size} ops`)
      toasts.length = 0
      haptics.length = 0
      let conflicts = plain(state0.timerConflicts)
      if (!loadedConflicts) loadedConflicts = conflicts
      else if (!same(loadedConflicts, conflicts)) fail(`${seq.name}: the load found other double stops`)
      const seen = new Map() // rkey -> the entry as last seen
      const remember = () => {
        for (const rows of Object.values(store.getTrackerState().entriesByTracker)) for (const e of rows) seen.set(e.rkey, { rkey: e.rkey, value: plain(e.value) })
      }
      remember()
      let lastNew = null
      const steps = []
      for (const raw of seq.steps) {
        const step = plain(raw)
        const state = store.getTrackerState()
        const def = step.tracker ? trackers[step.tracker] : null
        if (step.tracker && !def) fail(`${seq.name}: no tracker ${step.tracker}`)
        let t = def ? state.trackers.find((x) => x.uri === def.uri) || { substrate: def.substrate, uri: def.uri, rkey: def.rkey, cid: null, value: def.value, ...(def.space ? { space: def.space } : {}) } : null
        if (t && step.passed) t = { ...t, value: { ...t.value, ...step.passed } }
        const rows = () => (def ? store.getTrackerState().entriesByTracker[def.uri] : undefined)
        // The entry handed in: the store's row, or the one last seen, or one
        // made up for a key the store never held.
        const resolve = (rkey) => {
          const key = rkey === 'NEW' ? lastNew || 'nope' : rkey
          const row = (rows() || []).find((e) => e.rkey === key)
          return row ? { rkey: row.rkey, value: plain(row.value) } : seen.get(key) || { rkey: key, value: { $type: C('entry'), tracker: def?.uri, trackerKind: def?.substrate, date: TODAY, value: 1 } }
        }
        if (typeof step.entry === 'string') step.entry = resolve(step.entry)
        if (step.session !== undefined) step.session = step.session === 'NEW' ? lastNew || 'nope' : step.session
        const beforeRows = new Map((rows() || []).map((e) => [e.rkey, canon(e.value)]))
        const beforeOps = new Map([...ops.values()].map((o) => [o.key, o.id]))
        const o = step.opts
        const f = step.fields
        let result
        switch (step.do) {
          case 'logNumber': result = await store.logNumber(t, step.value, o); break
          case 'applyPreset': result = await store.applyPreset(t, step.preset, step.note); break
          case 'clearDay': result = await store.clearDay(t, step.date); break
          case 'editDay': result = await store.editDay(t, step.date, step.value, o?.note === null ? { ...o, note: '' } : o); break
          case 'tapToggle': result = await store.tapToggle(t, rows() || [], o); break
          case 'untapToggle': result = await store.untapToggle(t, rows() || []); break
          case 'stepCounter': result = await store.stepCounter(t, step.delta, o); break
          case 'addListEntry': result = await store.addListEntry(t, f); break
          case 'editListEntry': result = await store.editListEntry(t, step.entry, f?.title === null ? { ...f, title: '' } : f); break
          case 'deleteListEntry': result = await store.deleteListEntry(t, step.entry); break
          case 'addRow': result = await store.addRow(t, f); break
          case 'editRow': result = await store.editRow(t, step.entry, f); break
          case 'deleteRow': result = await store.deleteRow(t, step.entry); break
          case 'deleteTimeEntry': result = await store.deleteTimeEntry(t, step.entry); break
          case 'restoreEntry': result = await store.restoreEntry(t, step.entry); break
          case 'setEntryVisibility': result = await store.setEntryVisibility(t, step.entry, step.visibility); break
          case 'startGameSession': result = await store.startGameSession(t, f); break
          case 'addGameRound': result = await store.addGameRound(t, { rkey: step.session }, step.round); break
          case 'editGameRound': result = await store.editGameRound(t, { rkey: step.session }, step.index, step.round); break
          case 'deleteGameRound': result = await store.deleteGameRound(t, { rkey: step.session }, step.index); break
          case 'endGameSession': result = await store.endGameSession(t, { rkey: step.session }, f); break
          case 'setGameResult': result = await store.setGameResult(t, { rkey: step.session }, step.result); break
          case 'setGameOpponent': result = await store.setGameOpponent(t, { rkey: step.session }, step.opponent); break
          case 'deleteGameSession': result = await store.deleteGameSession(t, { rkey: step.session }); break
          case 'cancelGameSession': result = await store.cancelGameSession(t, { rkey: step.session }); break
          case 'logGameSession': result = await store.logGameSession(t, f); break
          case 'wait': now += step.ms; break
          default: fail(`unknown step ${step.do}`)
        }
        await settle()
        if (result?.rkey) lastNew = result.rkey
        const after = rows()
        const set = {}
        for (const e of after || []) if (beforeRows.get(e.rkey) !== canon(e.value)) set[e.rkey] = plain(e.value)
        const changed = [...ops.values()]
          .filter((op) => beforeOps.get(op.key) !== op.id)
          .sort((a, b) => (a.key < b.key ? -1 : a.key > b.key ? 1 : 0))
          .map((op) => ({ key: op.key, type: op.type, ...(op.space ? { space: op.space } : {}), ...(op.type === 'put' ? { record: same(op.record, set[op.rkey]) ? 'row' : plain(op.record) } : {}) }))
        const state1 = store.getTrackerState()
        steps.push({
          ...step,
          ...(result === undefined ? {} : { answer: plain(result) }),
          rows: { order: after ? after.map((e) => e.rkey) : null, set },
          ops: changed,
          queued: [...ops.values()].filter((op) => op.did === ME).length,
          toasts: toasts.map((x) => ({ message: x.message, kind: x.type })),
          haptics: [...haptics],
          ...(same(state1.timerConflicts, conflicts) ? {} : { conflicts: plain(state1.timerConflicts) }),
        })
        conflicts = plain(state1.timerConflicts)
        toasts.length = 0
        haptics.length = 0
        remember()
      }
      out.push({ name: seq.name, steps })
    }
  } finally {
    store.resetTrackers()
    globalThis.Date = RealDate
    globalThis.setTimeout = realSetTimeout
    globalThis.clearTimeout = realClearTimeout
    if (nav0) Object.defineProperty(globalThis, 'navigator', nav0)
    else delete globalThis.navigator
    if (storage0) Object.defineProperty(globalThis, 'localStorage', storage0)
    else delete globalThis.localStorage
  }
  return { trackers, entries: seeded.map((e) => ({ uri: entryUri(e.rkey), rkey: e.rkey, value: e.value })), tids: TIDS, loadedConflicts, sequences: out }
}

async function steps(load, fail, { times, seed }) {
  const store = await bundleStore(fail)
  const { deterministicEntryRkey } = await load(TID_JS)
  const sequences = [...AWKWARD]
  for (let t = 0; t < times; t++) {
    const r = random(0x3e17 + seed + t)
    for (let i = 0; i < 24; i++) sequences.push(drawSequence(r, sequences.length - AWKWARD.length))
  }
  const run = await runAll(store, sequences, deterministicEntryRkey, fail)
  return {
    about:
      'trackerStore.js bundled (its outbox in memory, its toasts and haptics recorded, generateRkey handing out `tids` in order, setTimeout and Date.now the exporter\'s), signed in as did:plc:me over a fake agent whose reads answer `trackers` (those not `loaded: false`) and `entries`; each sequence starts from resetTrackers and initTrackers, and nothing is ever flushed. Steps and what each records: see ios/Tools/trackerkit-data/store-entries.mjs.',
    did: ME,
    start: new Date(START).toISOString(),
    ...run,
  }
}

/* ---- the project-step helpers (MilestoneOps) ------------------------------------ */

// The store's private helpers and its three moves, lifted out of
// trackerStore.js's text and run over stand-ins for what they call, as
// check-timeprojgame.mjs runs the moves: `currentTracker` finds nothing (so
// the project handed in is the one read), `putProject` records the steps it
// is handed (what a move writes, before putProject's own filters), and
// `stepsInOrder` and `spaceOfUri` are the real ones.
function liftMilestoneOps(src, spaceOfUri, stepsInOrder, fail) {
  const grab = (name) => {
    const at = src.search(new RegExp(`^(export )?function ${name}\\(`, 'm'))
    if (at < 0) fail(`store-entries: no ${name} in ${STORE_JS}`)
    let i = src.indexOf('{', src.indexOf(')', at))
    let depth = 0
    for (; i < src.length; i++) {
      if (src[i] === '{') depth++
      else if (src[i] === '}' && --depth === 0) break
    }
    return src.slice(at, i + 1).replace(/^export /, '')
  }
  const names = ['canReference', 'stripLinkedDone', 'keepReachableLinks', 'moveMilestone', 'moveMilestoneTo', 'reorderMilestones']
  const body = names.map(grab).join('\n')
  const written = []
  // eslint-disable-next-line no-new-func
  const fns = new Function('spaceOfUri', 'stepsInOrder', 'currentTracker', 'putProject', `${body}\nreturn { ${names.join(', ')} }`)(
    spaceOfUri,
    stepsInOrder,
    () => null,
    (_t, ms) => {
      written.push(ms)
      return Promise.resolve()
    },
  )
  return { ...fns, written }
}

const SP_GROUP = `at://${ME}/space/${NS}.group/3kgroupspc22`
const SP_OTHER = `at://did:plc:ana/space/${NS}.group/3kanagroup22`
const LINKS = [
  `at://${ME}/${C('number')}/3kruntrack22`,
  `${PERSONAL}/${ME}/${C('number')}/3ksecretnm22`,
  `${SP_GROUP}/${ME}/${C('list')}/3kgrouplst22`,
  `${SP_OTHER}/did:plc:ana/${C('number')}/3kanatrack22`,
  PERSONAL,
  '',
  7,
  'not a uri',
]
const SPACES = [null, '', PERSONAL, SP_GROUP, SP_OTHER]

// 02 §5.8's lists and check-timeprojgame.mjs's, then the awkward ones.
function milestoneCases() {
  const step = (id, order) => ({ id, title: id, ...(order === undefined ? {} : { order }) })
  const ABC = [step('A', 2), step('B', 0), step('C', 1)]
  const SP = `${PERSONAL}/${ME}/${C('number')}/3ksecretnm22`
  const RUN = `at://${ME}/${C('number')}/3kruntrack22`
  return [
    { op: 'strip', milestones: [{ id: 'a', done: true, doneAt: 'x', trackerUri: 'N' }, { id: 'b', done: true, doneAt: 'y' }] },
    { op: 'strip', milestones: [{ id: 'a', title: 'A', done: true, doneAt: 'X' }, { id: 'b', title: 'B', trackerUri: 'U', done: true, doneAt: 'Y', order: 1 }, 'junk', null] },
    { op: 'strip', milestones: [{ id: 'a', trackerUri: '', done: true, doneAt: 'x' }, { id: 'b', trackerUri: 7, done: false }, { id: 'c', trackerUri: null, done: true }, 5, [1], true] },
    { op: 'reach', milestones: [{ id: 'a', trackerUri: SP, title: 'S', done: true }, { id: 'b', trackerUri: RUN }], space: null },
    { op: 'reach', milestones: [{ id: 'a', trackerUri: SP, title: 'S' }], space: PERSONAL },
    { op: 'reach', milestones: [{ id: 'a', trackerUri: SP, doneAt: 'x' }, { id: 'b', trackerUri: SP_GROUP }, { id: 'c', trackerUri: 7 }, null, 'x'], space: SP_GROUP },
    { op: 'reach', milestones: [{ id: 'a', trackerUri: SP }], space: '' },
    { op: 'move', milestones: ABC, id: 'C', dir: -1 },
    { op: 'moveTo', milestones: ABC, id: 'A', to: 0 },
    { op: 'move', milestones: ABC, id: 'B', dir: -1 },
    { op: 'reorder', milestones: ABC, ids: ['A'] },
    { op: 'move', milestones: ABC, id: 'A', dir: 1 },
    { op: 'move', milestones: ABC, id: 'A', dir: 0 },
    { op: 'move', milestones: ABC, id: 'Z', dir: 1 },
    { op: 'move', milestones: [], id: 'A', dir: 0 },
    { op: 'moveTo', milestones: ABC, id: 'B', to: 99 },
    { op: 'moveTo', milestones: ABC, id: 'A', to: -5 },
    { op: 'moveTo', milestones: ABC, id: 'A', to: 2 },
    { op: 'moveTo', milestones: ABC, id: 'Z', to: 0 },
    { op: 'reorder', milestones: ABC, ids: ['C', 'B', 'A'] },
    { op: 'reorder', milestones: ABC, ids: [] },
    { op: 'reorder', milestones: ABC, ids: ['Z', 'B', 'B', 'A'] },
    { op: 'reorder', milestones: [step('A'), { ...step('A'), title: 'again' }, step('B')], ids: ['A'] },
    { op: 'reorder', milestones: [step('A'), { ...step('A'), title: 'again' }, step('B')], ids: ['B'] },
    { op: 'reorder', milestones: [step('A'), null], ids: ['A'] },
    { op: 'reorder', milestones: [step('A'), 'xy', 5, [1], { title: 'no id' }, { id: 5 }], ids: ['5', 'A'] },
    { op: 'move', milestones: [step('a'), null, step('b')], id: 'b', dir: -1 },
    { op: 'move', milestones: [step('a'), null, step('b')], id: 'a', dir: 1 },
    { op: 'move', milestones: [step('a'), 'xy', 5, [1], step('b')], id: 'b', dir: -1 },
    { op: 'moveTo', milestones: [step('a'), true, step('b')], id: 'b', to: 0 },
    { op: 'move', milestones: [step('é'), step('é')], id: 'é', dir: -1 },
    { op: 'reorder', milestones: [step('é'), step('é')], ids: ['é'] },
    { op: 'move', milestones: [{ id: 'a', trackerUri: SP, done: true, order: '2' }, { id: 'b', order: true }, { id: 'c', order: 'x' }, { id: 'd', order: null }], id: 'd', dir: -2 },
  ]
}

function drawMilestones(r) {
  const ids = ['a', 'b', 'c', 'd', 'e']
  const orders = [undefined, undefined, 0, 1, 2, 3, 5, -1, 1.5, '2', 'x', '', null, true]
  const item = () => {
    if (r.chance(0.06)) return r.pick([null, 'xy', 5, [1, 2], true, {}])
    const m = {}
    if (r.chance(0.92)) m.id = r.chance(0.06) ? r.pick([5, null, '']) : r.pick(ids)
    m.title = `Step ${r.int(1, 9)}`
    const order = r.pick(orders)
    if (order !== undefined) m.order = order
    if (r.chance(0.4)) m.trackerUri = r.pick(LINKS)
    if (r.chance(0.5)) m.done = r.chance(0.6)
    if (r.chance(0.3)) m.doneAt = '2026-10-17T10:00:00.000Z'
    if (r.chance(0.15)) m.weight = r.int(0, 3)
    return m
  }
  return Array.from({ length: r.int(0, 7) }, item)
}

function drawMilestoneCase(r) {
  const milestones = drawMilestones(r)
  const known = milestones.map((m) => m?.id).filter((x) => typeof x === 'string')
  const id = () => (known.length && r.chance(0.85) ? r.pick(known) : r.pick(['a', 'z', '']))
  const roll = r.next()
  if (roll < 0.15) return { op: 'strip', milestones }
  if (roll < 0.35) return { op: 'reach', milestones, space: r.pick(SPACES) }
  if (roll < 0.6) return { op: 'move', milestones, id: id(), dir: r.pick([-1, -1, 1, 1, 0, -2, 2, 9]) }
  if (roll < 0.8) return { op: 'moveTo', milestones, id: id(), to: r.pick([0, 1, 2, 3, -1, 6, 99]) }
  const ids = r.chance(0.4) ? r.shuffle([...known]) : Array.from({ length: r.int(0, 5) }, id)
  return { op: 'reorder', milestones, ids }
}

async function milestones(load, fail, { times, seed }) {
  const { readFileSync } = await import('node:fs')
  const { stepsInOrder } = await load('src/utils/project.js')
  const { spaceOfUri } = await load('src/utils/spaceUri.js')
  const M = liftMilestoneOps(readFileSync(path.join(ROOT, STORE_JS), 'utf8'), spaceOfUri, stepsInOrder, fail)
  const cases = [...milestoneCases()]
  for (let t = 0; t < times; t++) {
    const r = random(0x3e18 + seed + t)
    r.shuffle = (list) => {
      for (let i = list.length - 1; i > 0; i--) {
        const j = r.int(0, i)
        ;[list[i], list[j]] = [list[j], list[i]]
      }
      return list
    }
    for (let i = 0; i < 220; i++) cases.push(drawMilestoneCase(r))
  }
  const run = (c) => {
    const input = plain(c.milestones)
    switch (c.op) {
      case 'strip': return { result: plain(M.stripLinkedDone(input)) }
      case 'reach': return { result: plain(M.keepReachableLinks(input, c.space)) }
      default: {
        const before = M.written.length
        const project = { uri: `at://${ME}/${C('project')}/3kprojectp22`, value: { milestones: input } }
        try {
          if (c.op === 'move') M.moveMilestone(project, c.id, c.dir)
          else if (c.op === 'moveTo') M.moveMilestoneTo(project, c.id, c.to)
          else M.reorderMilestones(project, c.ids)
        } catch (err) {
          if (!(err instanceof TypeError)) throw err
          return { result: null, threw: true }
        }
        return { result: M.written.length === before ? null : plain(M.written.at(-1)) }
      }
    }
  }
  return {
    about:
      'trackerStore.js#stripLinkedDone, keepReachableLinks (with canReference and the real spaceOfUri), and moveMilestone, moveMilestoneTo and reorderMilestones (with the real stepsInOrder, currentTracker finding nothing and putProject recording the steps it is handed), lifted out of the store\'s text. `op`: strip, reach (`space`), move (`id`, `dir`), moveTo (`id`, `to`) or reorder (`ids`). `result`: the steps answered or written; null when a move wrote nothing, with `threw` when the JS threw (a TypeError reading `id` of null).',
    cases: cases.map((c) => ({ ...c, ...run(c) })),
  }
}

const FIXTURES = { 'js-store-entries-steps': steps, 'js-store-entries-milestones': milestones }

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, build] of Object.entries(FIXTURES)) fixture(name, () => build(load, fail, ONCE), { zone: LONDON, depth: name === 'js-store-entries-milestones' ? 2 : 4 })
}

/**
 * A larger comparison than the committed one: `times` as many drawn
 * sequences, from seeds moved on by `seed`. Nothing here writes a file. A
 * script outside the repo imports this, writes the answer as
 * `js-store-entries-steps.json` into a scratch folder, and runs the Swift suite
 * with TRACKERKIT_STORE_ENTRIES_FIXTURES naming that folder
 * (JSStoreEntriesFixture.swift):
 *
 *   fs.writeFileSync(`${dir}/js-store-entries-steps.json`, JSON.stringify(await build('js-store-entries-steps', { load, fail, times: 20, seed: 1000 })))
 */
export const names = Object.keys(FIXTURES)
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name](load, fail, { times, seed })
}
