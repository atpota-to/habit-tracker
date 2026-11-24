// F-groups (06 §5.13, §5.14; unit 2l of K2.8, its second part): what the
// web's own groups.js and challengeEdit.js answer, so the Swift ports
// (Util/Social/Groups/Groups.swift, GroupsJoin.swift, GroupsDraft.swift and
// Util/Social/Challenges/ChallengeEdit.swift) are checked against the JS row
// by row.
//
//   js-groups-words.json            the small words: ordinal, joinedCount, people and member words, dayOf,
//                                   dayIso, tidTime, the hash label, eyebrowFor, groupLine, copyWords,
//                                   checkinWords, actionWords
//   js-groups-window.json           phaseOf, windowDays, whenWords, wholeMonth, joinable and daysLogged over
//                                   drawn windows and moments, in Europe/London
//   js-groups-window-auckland.json  the same windows and wall times in Pacific/Auckland
//   js-groups-rules.json            the rule in words (whatWords, ruleLine, ruleSentence, rowLine, boardNote,
//                                   hasTarget, rankOrder, boardMeasure, fmtFor, joinSentence, qualifyWords,
//                                   challengeColor, challengeGlyph, notInvited), en_US
//   js-groups-rules-gb.json         the same challenges in en_GB
//   js-groups-boards.json           rankRows, gapWords (its defaults, a figure formatter and a days one),
//                                   standingFor, boardValue, boardSelfValue and togetherWords over drawn boards
//   js-groups-join.json             joinModel and colorTrackerFor over drawn challenges, trackers and check-ins
//   js-groups-draft.json            starting one, per drawn draft: metricOf, winOptions, targetKind, goalForWin,
//                                   scratchTemplate, draftProblem, draftBlocker, challengeFields, draftRule (en_GB)
//   js-groups-start.json            starting one, the rest: sourceTrackers, SCRATCH_KINDS, goalForWin of hand-made
//                                   metrics, bindsAsIs, takePartWords, setupLeaves, defaultDates, emptyDraft,
//                                   groupChoices (en_GB)
//   js-groups-edit.json             challengeEdit.js: LOCK, othersJoined, targetField, targetToStored,
//                                   editModel, editFields, leaveModel
//
// Every case is either on a list of awkward inputs or drawn from a seeded
// generator (mulberry32), so a second run writes the same bytes. Nothing
// reads the clock or Math.random: every `now` is on a list, built as a
// local wall time in the file's zone and written as milliseconds.
//
// How values are spelled, because JSON cannot hold them all:
// - a key the JS was not given (`undefined`) is a key left out;
// - a number is itself when it is whole, else the 16 hex digits of its bits
//   (as js-goals-*.json spell one), so NaN, -0 and a fraction survive; where
//   a figure may be `undefined` it is written `null` and `undefined` is
//   meant (the readers say so);
// - an edit's field set to `undefined` (the JS's "take the key off") is
//   `{ remove: true }`, one set is `{ set: value }`.
// What the port reads more narrowly than the JS (06 §2.8's build
// corrections) is left out of the draws: a date part that names no day
// (month 13), an entry's date that is no string, a cadence of `null`.
// The Swift suites that read these are GroupsTests and ChallengeEditTests
// (JSGroupsFixture.swift).

const NS = 'to.atpota.tracker'
const DID = 'did:plc:alex'
const MIRA = 'did:plc:mira'
const PERSONAL = `at://${DID}/space/${NS}.personal/self`
const GROUP = `at://${DID}/space/${NS}.group/3kgroup`
const OTHER_GROUP = `at://${MIRA}/space/${NS}.group/3kother`
const AUCKLAND = 'Pacific/Auckland'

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

const view = new DataView(new ArrayBuffer(8))
const bitsOf = (x) => {
  view.setFloat64(0, x)
  return view.getBigUint64(0).toString(16).padStart(16, '0')
}
// A number as the fixtures spell it; null for null and undefined.
const num = (x) => (x == null ? null : Number.isInteger(x) && Math.abs(x) <= 2 ** 53 && !Object.is(x, -0) ? x : bitsOf(x))
// A value with the keys whose value is undefined left out, and numbers spelled.
function spell(v) {
  if (typeof v === 'number') return num(v)
  if (Array.isArray(v)) return v.map((x) => (x === undefined ? null : spell(x)))
  if (v && typeof v === 'object') {
    const out = {}
    for (const [k, x] of Object.entries(v)) if (x !== undefined) out[k] = spell(x)
    return out
  }
  return v
}
// A record value as JSON holds it: numbers left as they are (they are whole
// or plain fractions JSON writes exactly), undefined keys left out.
const json = (v) => (v === undefined ? undefined : JSON.parse(JSON.stringify(v)))
const row = (fields) => Object.fromEntries(Object.entries(fields).filter(([, v]) => v !== undefined))

// Stops when a module exports a name this file does not read, so a new
// function cannot go unported unnoticed.
function readsAll(fail, file, module, read) {
  for (const name of Object.keys(module)) if (!read.includes(name)) fail(`${file} exports ${name}, which groups.mjs does not read: add its rows, and its port`)
  for (const name of read) if (!(name in module)) fail(`${file} no longer exports ${name}`)
}

const GROUPS_READ = [
  'NAME_MAX', 'SCRATCH_KINDS', 'actionWords', 'bindsAsIs', 'boardMeasure', 'boardNote', 'boardSelfValue', 'boardValue', 'challengeColor',
  'challengeFields', 'challengeGlyph', 'checkinWords', 'colorTrackerFor', 'copyWords', 'dayIso', 'dayMonth', 'dayOf', 'daysLogged',
  'defaultDates', 'draftBlocker', 'draftProblem', 'draftRule', 'emptyDraft', 'eyebrowFor', 'fmtFor', 'gapWords', 'goalForWin',
  'groupChoices', 'groupLine', 'hasTarget', 'joinModel', 'joinSentence', 'joinable', 'joinedCount', 'longDay', 'memberWords', 'metricOf',
  'monthOf', 'notInvited', 'ordinal', 'peopleWords', 'phaseOf', 'qualifyWords', 'rankOrder', 'rankRows', 'rowLine', 'ruleLine',
  'ruleSentence', 'scratchTemplate', 'setupLeaves', 'sourceTrackers', 'standingFor', 'takePartWords', 'targetKind', 'tidTime',
  'togetherWords', 'whatWords', 'whenWords', 'wholeMonth', 'winOptions', 'windowDays',
]
const EDIT_READ = ['LOCK', 'editFields', 'editModel', 'leaveModel', 'othersJoined', 'targetField', 'targetToStored']

/* ---- what the draws are made of ----------------------------------------------- */

// Local wall times, built in the file's zone when the file runs.
const WALLS = [
  [2026, 9, 18, 20, 20], [2026, 9, 18, 0, 5], [2026, 9, 31, 21, 0], [2026, 10, 1, 0, 10], [2026, 10, 2, 9, 0], [2026, 9, 31, 10, 0],
  [2026, 8, 10, 10, 0], [2026, 9, 25, 10, 0], [2026, 9, 25, 0, 30], [2026, 10, 30, 23, 59], [2026, 9, 1, 0, 0], [2026, 9, 12, 12, 0],
  [2026, 2, 29, 1, 30], [2027, 0, 1, 0, 0], [2026, 10, 15, 6, 0], [2026, 9, 20, 23, 30], [2026, 9, 3, 18, 0], [2026, 11, 31, 23, 59],
]
const DAYS = [
  '2026-09-20', '2026-09-30', '2026-10-01', '2026-10-03', '2026-10-12', '2026-10-17', '2026-10-18', '2026-10-19', '2026-10-20',
  '2026-10-25', '2026-10-31', '2026-11-01', '2026-11-02', '2026-11-16', '2026-11-17', '2026-11-30', '2026-12-31', '2027-01-01',
  '2026-02-28', '2026-02-30', '2027-02-01', '2026-03-29',
]
function dateOf(r, dayIso) {
  const key = r.pick(DAYS)
  return r.pick([
    () => dayIso(key) ?? `${key}T12:00:00.000Z`,
    () => dayIso(key) ?? `${key}T12:00:00.000Z`,
    () => key,
    () => `${key}T00:00:00+13:00`,
    () => `${key}T23:00:00.000Z`,
    () => `${key}T11:00:00.000Z`,
    () => undefined,
    () => '',
    () => 'nope',
    () => 20261001,
    () => [key],
  ])()
}
const UNITS = ['km', ' km ', '', undefined, 'glasses', 'miles', 'coffees', 'kg', 'h', 'pages']
const SCALES = [undefined, 0, 1, 2, 3, 4, '1', 2.5, -1, 9, null]
const INPUTS = [undefined, 'value', 'toggle', 'counter', 'clock', 'note', 'rating', 'form', 'choice']
const SUBSTRATES = ['number', 'number', 'number', 'time', 'list', 'dataset', 'project', 'game', undefined, 'bogus']
const FREQS = ['daily', 'weekly', 'monthly', 'yearly', 'bogus', undefined, 'constructorx']
function goalOf(r) {
  return r.pick([
    () => undefined,
    () => null,
    () => ({}),
    () => ({ type: 'streak' }),
    () => ({ type: 'streak', cadence: row({ frequency: r.pick(FREQS), timesPerPeriod: r.pick([undefined, 1, 2, 3, 0, -2, '4', 2.7]) }) }),
    () => row({
      type: 'reach',
      basis: r.pick(['value', 'count', undefined, 'field']),
      aggregation: r.pick(['sum', 'mean', 'latest', undefined, 'median']),
      direction: r.pick(['increase', 'decrease', undefined]),
      targetValue: r.pick([undefined, undefined, 0, 1000, 36000, 30, 1, 750, -5, '200', 12345, 4000, 3600, 1e21]),
    }),
    () => row({ type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: r.pick([undefined, 1000, 36000, 30]) }),
    () => row({ type: 'limit', targetValue: r.pick([undefined, 2, 3, 0, 25]), cadence: r.chance(0.8) ? row({ frequency: r.pick(FREQS) }) : undefined }),
    () => ({ type: 'range', min: 1, max: 5 }),
    () => ({ type: 'other' }),
    () => 'reach',
  ])()
}
function templateOf(r) {
  if (r.chance(0.12)) return r.pick([undefined, {}, 'km'])
  return row({ unit: r.pick(UNITS), scale: r.pick(SCALES), inputMethod: r.pick(INPUTS), color: r.pick([undefined, undefined, 'moss', '#123456', 'nope']) })
}
function challengeValue(r, dayIso) {
  return row({
    name: r.pick(['Autumn kilometres', '', undefined, '🏃', 'Crew', 'Read every day']),
    substrate: r.pick(SUBSTRATES),
    goal: goalOf(r),
    template: templateOf(r),
    startDate: dateOf(r, dayIso),
    endDate: dateOf(r, dayIso),
    color: r.pick([undefined, undefined, undefined, 'slate', ' MOSS ', '#aa3311', 'grey', 'bogus']),
    visibility: r.pick([undefined, 'public', 'unlisted']),
  })
}
const challengeUri = (r, rkey) =>
  r.pick([`at://${MIRA}/${NS}.challenge/${rkey}`, `at://${DID}/${NS}.challenge/${rkey}`, `${GROUP}/${MIRA}/${NS}.challenge/${rkey}`, `${PERSONAL}/${DID}/${NS}.challenge/${rkey}`])

/* ---- the social fixture's trackers ------------------------------------------- */

const T = (substrate, rkey, value, { space = null } = {}) => ({
  substrate,
  uri: space ? `${space}/${DID}/${NS}.${substrate}/${rkey}` : `at://${DID}/${NS}.${substrate}/${rkey}`,
  rkey,
  ...(space ? { space } : {}),
  value: { $type: `${NS}.${substrate}`, visibility: 'public', createdAt: '2026-09-01T08:00:00.000Z', ...value },
})
function drawTracker(r, i) {
  const substrate = r.pick(['number', 'number', 'number', 'time', 'list', 'dataset', 'project', 'game'])
  const space = r.pick([null, null, null, null, GROUP, PERSONAL, OTHER_GROUP])
  return T(
    substrate,
    `t${i}`,
    row({
      name: r.pick(['Run', 'Reading', 'Garden log', '', '  Mood words ', '🏃', undefined, 'Water']),
      inputMethod: r.pick(INPUTS),
      unit: r.pick(UNITS),
      scale: r.pick(SCALES),
      rating: r.chance(0.2) ? { min: 1, max: r.pick([5, 10]) } : undefined,
      visibility: r.pick(['public', 'public', 'unlisted', undefined]),
      archivedAt: r.chance(0.12) ? '2026-10-01T00:00:00.000Z' : undefined,
      connection: substrate === 'number' && r.chance(0.12) ? { collection: 'app.bsky.feed.post', metric: 'count' } : undefined,
      icon: r.pick([undefined, undefined, '🏃', '📖', '']),
      color: r.pick([undefined, 'brick', 'plum', 'grey', '#2244aa']),
      goal: r.chance(0.3) ? goalOf(r) : undefined,
      categories: substrate === 'time' && r.chance(0.5) ? ['Fiction', 'Non-fiction'] : undefined,
    }),
    { space },
  )
}

/* ---- the small words ------------------------------------------------------- */

async function wordsFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const G = await load('src/utils/groups.js')
  const E = await load('src/utils/challengeEdit.js')
  readsAll(fail, 'groups.js', G, GROUPS_READ)
  readsAll(fail, 'challengeEdit.js', E, EDIT_READ)
  const r = random(seed + 101)

  // A number argument: `{ n }` a number, `{ s }` a string the JS coerces, `{}` none.
  const NUMBERS = [
    ...[1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101, 111, 0, -1, 1.7, 1001, -11, -12, -21, 112, 113, 1e21, -0.5, 2.5, 0.1].map((n) => ({ n })),
    ...[214, 1200, 15400, 999, 1000, 1049, 1050, 1250, 9949, 9950, 9999, 10000, 15500, 999999, -5, 1e9, Infinity, -Infinity, NaN, 1949.9].map((n) => ({ n })),
    { s: 'x' }, { s: '12' }, { s: '' }, { s: ' 7 ' }, { s: '1e3' }, { s: '-0' }, {},
  ]
  for (let i = 0; i < 40 * times; i++) NUMBERS.push({ n: r.pick([r.int(-200, 200), r.int(0, 2000000), r.next() * 20000, -r.next() * 30]) })
  const arg = (a) => ('s' in a ? a.s : a.n)
  const numbers = NUMBERS.map((a) => ({ ...('s' in a ? { s: a.s } : 'n' in a ? { n: num(a.n) } : {}), ordinal: G.ordinal(arg(a)), joined: G.joinedCount(arg(a)) }))

  const counts = [0, 1, 2, 3, 6, 11, 21, 214, -1].map((n) => ({ n, people: G.peopleWords(n), members: G.memberWords(n) }))

  const DAY_IN = [
    '2026-11-01T12:00:00.000Z', '2026-09-30T23:00:00.000Z', '2026-10-01T00:00:00+13:00', '', '2026-10-01', '2026-10-1', ' 2026-10-01', '2026-13-45',
    '٢٠٢٦-١٠-٠١', '2026-10-01x', 'nope', '20261001', '2026-10-01T', '0000-01-01', '9999-12-31', '2026-02-30', '2026-02-29', '2028-02-29', '2026-00-10',
    '2026-10-00', '2026-10-32', '2026-04-31', '2026-06-30', '1900-02-29', '2000-02-29', '2026-10-01\n', 'é2026-10-01', '2026-10-01é',
  ]
  for (let i = 0; i < 40 * times; i++) {
    const y = r.pick(['2026', '2028', '1900', '2000', '0000', '9999', '2100', '20x6'])
    const m = String(r.int(0, 14)).padStart(2, '0')
    const d = String(r.int(0, 33)).padStart(2, '0')
    DAY_IN.push(r.pick([`${y}-${m}-${d}`, `${y}-${m}-${d}T08:00:00Z`, `${y}-${m}-${d}`]))
  }
  const days = DAY_IN.map((s) => ({ s, dayOf: G.dayOf(s), dayIso: G.dayIso(s) ?? null }))
  days.push({ dayOf: G.dayOf(undefined), dayIso: G.dayIso(undefined) ?? null })

  // tidTime: the bench's TID, the alphabet's ends, and drawn keys.
  const TID_CHARS = '234567abcdefghijklmnopqrstuvwxyz'
  const tid = (ms) => {
    let n = (BigInt(ms * 1000) << 10n) | 7n
    let out = ''
    for (let i = 0; i < 13; i++) {
      out = TID_CHARS[Number(n & 31n)] + out
      n >>= 5n
    }
    return out
  }
  const TIDS = [tid(Date.UTC(2026, 9, 3, 9, 30)), '3l3qo2vutsw2b', 'self', '', '2222222222222', '2222222222223', '22222222222a2', 'zzzzzzzzzzzzz',
    '7zzzzzzzzzzzz', '3L3QO2VUTSW2B', '3l3qo2vutsw2', '3l3qo2vutsw2bb', '3l3qo2vutsw1b', '3l3qo2vutsw8b', '222222222222z', '2222222222a22']
  for (let i = 0; i < 60 * times; i++) TIDS.push(Array.from({ length: 13 }, () => TID_CHARS[r.int(0, 31)]).join(''))
  const tids = TIDS.map((k) => ({ k, t: num(G.tidTime(k)) }))
  tids.push({ t: num(G.tidTime(undefined)) })

  // The hash label, through challengeColor of a challenge with no colour and no tracker.
  const KEYS = ['at://a/b/c', `at://${MIRA}/${NS}.challenge/c1`, 'x', 'Named', 'Autumn kilometres', '🏃', 'é', 'é', 'K', 'K', '𝟘𝟙', 'a'.repeat(300)]
  for (let i = 0; i < 40 * times; i++) KEYS.push(`at://did:plc:${r.int(0, 99999).toString(36)}/${NS}.challenge/${r.int(0, 1e9).toString(36)}`)
  const hashes = KEYS.map((k) => ({ k, uri: G.challengeColor({ uri: k, value: {} }), name: G.challengeColor({ uri: '', value: { name: k } }) }))
  hashes.push({ none: G.challengeColor(null), noName: G.challengeColor({ uri: '', value: {} }) })

  const eyebrows = []
  for (const space of [false, true, undefined]) for (const visibility of ['public', 'unlisted', undefined, 'Unlisted']) for (const count of [undefined, null, 0, 1, 6, 214]) {
    eyebrows.push(row({ space, visibility, count, r: G.eyebrowFor(row({ space, visibility, count })) }))
  }
  eyebrows.push({ empty: true, r: G.eyebrowFor() })

  const lines = []
  for (const members of [undefined, null, 0, 1, 2, 4]) for (const together of [undefined, '', '268 km together']) for (const running of [undefined, '', 'Crew 400 km']) {
    lines.push(row({ members, together, running, r: G.groupLine(row({ members, together, running })) }))
  }
  lines.push({ empty: true, r: G.groupLine() })

  const copies = [undefined, '', 'Run', 'Garden log'].map((alsoAsks) => row({ alsoAsks, r: G.copyWords(row({ alsoAsks })) }))
  copies.push({ empty: true, r: G.copyWords() })
  const checkins = [null, {}, { name: '' }, { name: '   ' }, { name: 'Evening' }, { name: ' Morning ' }, { id: 'x', name: 'Mood' }].map((c) => ({ c, r: G.checkinWords(c) }))

  const MAINS = [
    [{ kind: 'start', label: 'Start' }, 'Reading'], [{ kind: 'stop', label: 'Stop' }, 'Reading'], [{ kind: 'sheet', label: 'Add a note' }, 'Garden log'],
    [{ kind: 'sheet', label: 'Pick one' }, 'Mood words'], [{ kind: 'sheet', label: 'Log Run' }, 'Run'], [{ kind: 'unarchive', label: 'Unarchive' }, 'Run'],
    [{ kind: 'milestone', label: 'Mark Tiles done' }, 'Kitchen reno'], [null, 'Run'], [{ kind: 'sheet', label: 'Write an entry' }, 'Journal'],
    [{ kind: 'sheet', label: 'Log' }, 'Run x'], [{ kind: 'sheet', label: 'Do thing' }, 'Run'], [{ kind: 'sheet', label: 'Do thing' }, ''],
    [{ kind: 'sheet', label: '' }, 'Run'], [{ kind: 'sheet' }, 'Run'], [{ label: 'Start' }, '  Reading  '], [{ kind: 'start', label: 'Start' }, null],
    [{ kind: 'sheet', label: 'Log café' }, 'café'], [{ kind: 'sheet', label: 'Log Run' }, 'run'], [{ kind: 'stop', label: 'Stop' }, 'Stop'],
  ]
  const actions = MAINS.map(([main, name]) => row({ main, name, r: G.actionWords(main, name) }))

  return {
    about: 'The small words of groups.js. numbers: an argument `n` (a number) or `s` (a string the JS coerces with Number), or none (undefined); ordinal and joinedCount of it. dayOf and dayIso of strings (the last row: undefined); tidTime (`t`, null for none). hashes: challengeColor of a challenge with no colour, by its URI and by its name. The rest: an argument left out is a key left out.',
    nameMax: G.NAME_MAX,
    numbers,
    counts,
    days,
    tids,
    hashes,
    eyebrows,
    lines,
    copies,
    checkins,
    actions,
  }
}

/* ---- the window ------------------------------------------------------------ */

function moments() {
  return WALLS.map(([y, m, d, h, mi]) => new Date(y, m, d, h, mi).getTime())
}

async function windowFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const G = await load('src/utils/groups.js')
  const r = random(seed + 202)
  const nows = moments()
  const windows = []
  const fixed = [
    { startDate: G.dayIso('2026-10-01'), endDate: G.dayIso('2026-10-31') },
    { startDate: G.dayIso('2026-11-01'), endDate: G.dayIso('2026-11-30') },
    { endDate: G.dayIso('2026-10-20') },
    { startDate: G.dayIso('2026-10-25') },
    { startDate: G.dayIso('2026-10-25'), endDate: G.dayIso('2026-10-20') },
    {},
    { endDate: G.dayIso('2026-10-18') },
    { endDate: G.dayIso('2026-10-19') },
    { startDate: '2026-10-01T11:00:00.000Z', endDate: '2026-10-31T12:00:00.000Z', substrate: 'number' },
    { startDate: '2026-03-01', endDate: '2026-03-31', substrate: 'game' },
    { startDate: '2026-02-01', endDate: '2026-02-30', substrate: 'list' },
    { startDate: '2026-11-01', endDate: '2026-11-31', substrate: 'time' },
  ]
  for (const v of fixed) for (const now of nows.slice(0, 6)) windows.push({ v, now })
  for (let i = 0; i < 160 * times; i++) {
    const v = row({ substrate: r.pick(SUBSTRATES), startDate: dateOf(r, G.dayIso), endDate: dateOf(r, G.dayIso) })
    windows.push({ v, now: r.pick(nows) })
  }
  const rows = windows.map(({ v, now }) => {
    const at = new Date(now)
    const w = G.windowDays(v, at)
    return {
      v,
      now,
      phase: G.phaseOf(v, at),
      w: [w.total, w.elapsed, w.left, w.startsIn],
      when: G.whenWords(v, at),
      whole: G.wholeMonth(v),
      joinable: G.joinable(v, at),
    }
  })
  rows.push({ none: true, now: nows[0], phase: G.phaseOf(null, new Date(nows[0])), when: G.whenWords(null, new Date(nows[0])), whole: G.wholeMonth(null), joinable: G.joinable(null, new Date(nows[0])) })

  // daysLogged: check-groups' miss rows, then drawn entries.
  const logged = []
  const bench = [
    { value: { date: '2026-10-12', value: 0 } },
    { value: { date: '2026-10-13', value: 1 } },
    { value: { date: '2026-10-13', value: 1 } },
    { value: { date: '2026-10-14' } },
    { value: { date: '2026-10-11', value: 1 } },
  ]
  const benchV = { startDate: G.dayIso('2026-10-12'), endDate: G.dayIso('2026-10-31'), goal: { type: 'streak' } }
  logged.push({ v: benchV, entries: bench, now: nows[0] })
  const VALUES = [undefined, null, 0, 1, 2, -1, '0', 'x', '', true, false, 0.5, -0.5, [], [3]]
  for (let i = 0; i < 90 * times; i++) {
    const v = row({ startDate: dateOf(r, G.dayIso), endDate: dateOf(r, G.dayIso), goal: { type: 'streak' } })
    const entries = Array.from({ length: r.int(0, 8) }, () => ({ value: row({ date: r.pick([...DAYS, '', undefined, '2026-10-18', '2026-1-05']), value: r.pick(VALUES) }) }))
    logged.push({ v, entries, now: r.pick(nows) })
  }
  const days = logged.map(({ v, entries, now }) => {
    const a = G.daysLogged(entries, v, new Date(now))
    const b = G.daysLogged(entries, v, new Date(now), { misses: true })
    return { v, entries: json(entries), now, r: [a.done, a.of], misses: [b.done, b.of] }
  })
  return {
    about: 'phaseOf, windowDays ([total, elapsed, left, startsIn], null for none), whenWords, wholeMonth and joinable of a challenge value `v` at `now` (ms); the `none` row is a null value. days: daysLogged of entries (`{ value }`) at now, as [done, of], without and with misses.',
    windows: rows,
    days,
  }
}

/* ---- the rule in words ------------------------------------------------------ */

async function rulesFixture(load, fail, more = ONCE, count = 170) {
  const { times, seed } = more
  const G = await load('src/utils/groups.js')
  const r = random(seed + 303)
  const nows = moments()
  const FIGURES = [0, 1, 52, 47.6, 1.005, -0.004, 3960, 1234567.891, -2.5, 0.125, NaN, undefined, 1e21, 59.99999, 2.345]
  const KINDS = [undefined, 'reach', 'streak', 'days', 'limit']

  const bench = [
    { substrate: 'number', goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase' }, template: { inputMethod: 'value', unit: 'km', scale: 1 }, startDate: '2026-10-01T11:00:00.000Z', endDate: '2026-10-31T12:00:00.000Z', visibility: 'public' },
    { substrate: 'number', goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 1000 }, template: { inputMethod: 'value', unit: 'km', scale: 1 }, startDate: G.dayIso('2026-11-01'), endDate: G.dayIso('2026-11-30') },
    { substrate: 'time', goal: { type: 'streak', cadence: { frequency: 'daily' } }, template: { inputMethod: 'clock', categories: ['Fiction', 'Non-fiction'] }, startDate: '2026-10-01T11:00:00.000Z', endDate: '2026-10-31T12:00:00.000Z' },
    { substrate: 'number', template: { unit: 'km', scale: 1 }, goal: { type: 'reach', aggregation: 'sum', targetValue: 4000 }, startDate: G.dayIso('2026-09-20'), endDate: G.dayIso('2026-10-20') },
    { substrate: 'number', template: { unit: 'km' }, goal: { type: 'reach', aggregation: 'sum' } },
    { substrate: 'number', template: { unit: 'coffees' }, goal: { type: 'limit', targetValue: 2, cadence: { frequency: 'daily' } } },
    { substrate: 'number', template: { unit: 'kg', scale: 1 }, goal: { type: 'reach', direction: 'decrease', targetValue: 750 } },
  ]
  const values = bench.map((v) => ({ v, uri: `at://${MIRA}/${NS}.challenge/b`, now: nows[0] }))
  for (let i = 0; i < count * times; i++) values.push({ v: challengeValue(r, G.dayIso), uri: challengeUri(r, `c${i}`), now: r.pick(nows) })
  const trackerFor = (i) => (i % 3 === 0 ? null : row({ uri: `at://${DID}/${NS}.number/t${i}`, value: row({ name: r.pick(['Run', '', undefined, 'Reading', 42]), color: r.pick([undefined, 'plum', '#2244aa', 'grey']) }) }))
  const GLYPHS = [undefined, 'run', 'book']
  const VIEWERS = [undefined, DID, MIRA, 'did:plc:sam', '']

  const rows = values.map(({ v, uri, now }, i) => {
    const at = new Date(now)
    const c = { uri, value: r.chance(0.2) ? { ...v, allowlist: r.pick([[], [MIRA], [DID, MIRA], 'did:plc:alex', [5, MIRA]]) } : v }
    const tracker = trackerFor(i)
    const glyph = r.pick(GLYPHS)
    return row({
      uri,
      v: c.value,
      now,
      what: G.whatWords(c.value),
      rule: G.ruleLine(c.value),
      sentence: G.ruleSentence(c.value, at),
      row: G.rowLine(c.value, at),
      note: [G.boardNote(c.value), G.boardNote(c.value, { days: true })],
      target: G.hasTarget(c.value),
      order: G.rankOrder(c.value),
      measure: G.boardMeasure(c.value),
      join: G.joinSentence(c),
      qualify: G.qualifyWords(c, tracker),
      tracker: tracker ?? undefined,
      color: G.challengeColor(c, tracker),
      glyph,
      glyphs: G.challengeGlyph(c.value, glyph ?? null),
      invited: VIEWERS.map((d) => G.notInvited(c, d)),
    })
  })
  // fmtFor depends on the substrate, the template's scale and the kind only.
  const fmts = []
  for (let i = 0; i < 70 * times; i++) {
    const v = row({ substrate: r.pick(SUBSTRATES), template: templateOf(r) })
    const out = {}
    for (const kind of KINDS) out[kind ?? 'none'] = FIGURES.map((n) => G.fmtFor(v, kind)(n))
    fmts.push({ v, r: out })
  }
  fmts.push({ none: true, r: Object.fromEntries(KINDS.map((kind) => [kind ?? 'none', FIGURES.map((n) => G.fmtFor(null, kind)(n))])) })
  rows.push({ none: true, what: G.whatWords(null), rule: G.ruleLine(null), sentence: G.ruleSentence(null, new Date(nows[0])), row: G.rowLine(null, new Date(nows[0])), note: [G.boardNote(null), G.boardNote(null, { days: true })], order: G.rankOrder(null), measure: G.boardMeasure(null), join: G.joinSentence(null), qualify: G.qualifyWords(null, null), glyphs: G.challengeGlyph(null), invited: VIEWERS.map((d) => G.notInvited(null, d)) })
  return {
    about: 'Per challenge (`uri`, value `v`, moment `now` in ms): whatWords, ruleLine, ruleSentence and rowLine at now, boardNote (without and with days), hasTarget, rankOrder, boardMeasure, joinSentence, qualifyWords with `tracker` (none: no tracker), challengeColor with that tracker, challengeGlyph with `glyph` (none: no tracker glyph), notInvited for the viewers [undefined, did:plc:alex, did:plc:mira, did:plc:sam, ""]. The `none` row is a null challenge. fmts: fmtFor(v, kind) of each of `figures` for each kind of `kinds` ("none" is no kind; a figure written null is undefined); the `none` row is a null challenge.',
    figures: FIGURES.map(num),
    kinds: KINDS.map((k) => k ?? 'none'),
    viewers: VIEWERS.map((d) => d ?? null),
    rows,
    fmts,
  }
}

/* ---- boards ---------------------------------------------------------------- */

async function boardsFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const G = await load('src/utils/groups.js')
  const r = random(seed + 404)
  const nows = moments()
  const daysFmt = (n) => {
    const k = Math.round(Number(n) || 0)
    return `${k} ${k === 1 ? 'day' : 'days'}`
  }
  const autumn = { substrate: 'number', goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase' }, template: { inputMethod: 'value', unit: 'km', scale: 1 }, startDate: '2026-10-01T11:00:00.000Z', endDate: '2026-10-31T12:00:00.000Z' }
  const D13 = [
    { id: 'jb', current: 58.3 }, { id: 'mo', current: 52.0 }, { id: 'you', current: 47.6, you: true }, { id: 'ar', current: 31.0 }, { id: 'sl', current: 22.4 }, { id: 'tk', current: 9.8 },
  ]
  const boards = [{ v: autumn, rows: [D13[4], D13[2], D13[0], D13[5], D13[1], D13[3]] }]
  const FIG = [undefined, null, NaN, 0, -0, 1, 3, 5, 5, 8, 10, 47.6, 52, 58.3, 3600, 7200, 0.5, 0.9, 121, 140.5, 6.4, -3, 1e300, -1e300]
  for (let i = 0; i < 150 * times; i++) {
    const v = challengeValue(r, G.dayIso)
    const n = r.int(0, 7)
    const you = r.chance(0.8) ? r.int(0, Math.max(0, n - 1)) : -1
    const rows = Array.from({ length: n }, (_, j) => row({
      id: `r${j}`,
      current: r.pick(FIG),
      progress: r.chance(0.5) ? r.pick([undefined, null, 0, 0.5, 0.9, 1, NaN]) : undefined,
      you: j === you ? true : r.chance(0.05) ? false : undefined,
      status: r.chance(0.3) ? row({ current: r.pick(FIG) }) : undefined,
    }))
    boards.push({ v, rows })
  }
  const STATUS_TYPES = ['reach', 'streak', 'limit', 'project', undefined, 'none']
  const out = boards.map(({ v, rows }, i) => {
    const ranked = G.rankRows(rows, v)
    const unit = r.pick(['km', '', 'h', 'coffees'])
    const now = r.pick(nows)
    const status = r.chance(0.85) ? row({ type: r.pick(STATUS_TYPES), current: r.pick(FIG), target: r.pick([undefined, null, 0, 100, 400, 12.5, 1000, NaN]), indeterminate: r.chance(0.1) ? true : undefined }) : null
    const entries = r.chance(0.6) ? Array.from({ length: r.int(0, 6) }, () => ({ value: row({ date: r.pick(DAYS), value: r.pick([undefined, 0, 1, 2, -1]) }) })) : null
    const standingBoard = G.standingFor({ v, board: ranked })
    const standing = G.standingFor({ v, status, entries, now: new Date(now) })
    return row({
      v,
      rows: spell(rows),
      ranked: ranked.map((x) => [x.id, x.rank]),
      gap: G.gapWords(ranked, v),
      gapFmt: G.gapWords(ranked, v, G.fmtFor(v, 'reach'), unit),
      gapDays: G.gapWords(ranked, v, daysFmt, ''),
      unit,
      standingBoard: standingBoard && [standingBoard.strong, standingBoard.rest, standingBoard.kind],
      status: status ? spell(status) : null,
      entries: entries ?? undefined,
      now,
      standing: standing && [standing.strong, standing.rest, standing.kind],
      value: G.boardValue(v, status),
      self: num(G.boardSelfValue(v, { status, entries, now: new Date(now) })),
      together: G.togetherWords(rows, v),
      i,
    })
  })
  return {
    about: 'Per board: a challenge value `v` and its `rows` (`{ id, current, progress?, you?, status?: { current } }`, figures spelled, null for undefined where a key is left out), rankRows as [id, rank], gapWords with its defaults (`gap`), with fmtFor(v, "reach") and `unit` (`gapFmt`), and with a days formatter and no unit (`gapDays`); standingFor of the ranked board (`standingBoard`), and of `status` (null: none; its type, current, target, indeterminate) with `entries` (null: none) at `now` (`standing`), as [strong, rest, kind]; boardValue of the status; boardSelfValue (null: none); togetherWords of the rows.',
    boards: out,
  }
}

/* ---- joining ---------------------------------------------------------------- */

async function joinFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const G = await load('src/utils/groups.js')
  const r = random(seed + 505)
  const nows = moments()
  const pool = Array.from({ length: 24 }, (_, i) => drawTracker(r, i))
  const challenges = []
  for (let i = 0; i < 90 * times; i++) {
    // A challenge set up like one of the pool's trackers, so some count.
    const base = r.pick(pool)
    const v = row({
      name: r.pick(['100 km in November', 'Crew', '']),
      substrate: r.chance(0.85) ? base.substrate : r.pick(SUBSTRATES),
      template: r.chance(0.8) ? row({ inputMethod: base.value.inputMethod, unit: base.value.unit, scale: base.value.scale, rating: base.value.rating }) : templateOf(r),
      goal: r.chance(0.6) ? goalOf(r) : undefined,
      startDate: dateOf(r, G.dayIso),
      endDate: dateOf(r, G.dayIso),
      color: r.pick([undefined, undefined, 'slate']),
    })
    const uri = r.pick([`at://${MIRA}/${NS}.challenge/j${i}`, `${GROUP}/${MIRA}/${NS}.challenge/j${i}`, `${PERSONAL}/${DID}/${NS}.challenge/j${i}`, `${OTHER_GROUP}/${MIRA}/${NS}.challenge/j${i}`])
    const trackers = Array.from({ length: r.int(0, 8) }, () => r.pick(pool))
    const checkins = r.chance(0.85)
      ? Array.from({ length: r.int(0, 4) }, (_, k) => row({
          id: r.pick([`c${k}`, 'evening', undefined, 7]),
          name: r.pick(['Evening', 'Morning', '', undefined]),
          trackers: r.chance(0.9) ? Array.from({ length: r.int(0, 4) }, () => r.pick(pool).uri) : r.pick([undefined, pool[0].uri]),
        }))
      : []
    challenges.push({ c: { uri, value: v }, trackers, checkins, now: r.pick(nows) })
  }
  const rows = challenges.map(({ c, trackers, checkins, now }) => {
    const m = G.joinModel(c, trackers, { checkins })
    const tracker = r.chance(0.3) ? r.pick(pool) : null
    return row({
      c,
      trackers: trackers.map((t) => t.rkey),
      checkins,
      now,
      options: m.options.map((o) => [o.value, o.title, o.description]),
      defaultValue: m.defaultValue,
      copy: [m.copy.title, m.copy.description],
      checkin: m.checkin,
      tracker: tracker?.rkey ?? undefined,
      colorTracker: G.colorTrackerFor(c, tracker, trackers)?.uri ?? null,
      color: G.challengeColor(c, tracker),
    })
  })
  return {
    about: 'A pool of drawn trackers (`pool`, by rkey). Per challenge `c` ({ uri, value }), its `trackers` (rkeys of the pool, in order) and `checkins`: joinModel (options as [value, title, description], defaultValue, copy [title, description], checkin or null); with `tracker` (an rkey of the pool, or none) colorTrackerFor (its uri, or null) and challengeColor.',
    pool,
    rows,
  }
}

/* ---- starting one ------------------------------------------------------------ */

async function draftFixture(load, fail, more = ONCE, part = 'drafts') {
  const { times, seed } = more
  const G = await load('src/utils/groups.js')
  const r = random(seed + 606)
  const nows = moments()
  const pool = Array.from({ length: 30 }, (_, i) => drawTracker(r, i))
  const spaceOfT = (t) => t?.space || null
  const metricRow = (m) => m && [m.substrate, m.inputMethod, m.unit, m.scale, m.rating]

  const drafts = []
  const kinds = [...G.SCRATCH_KINDS.map((k) => k.id), 'bogus', undefined, null]
  for (let i = 0; i < 200 * times; i++) {
    const now = r.pick(nows)
    const empty = G.emptyDraft(new Date(now))
    const source = r.pick(['tracker', 'tracker', 'scratch', 'scratch', null])
    const t = r.pick(pool)
    const d = {
      ...empty,
      source,
      trackerUri: source === 'tracker' ? (r.chance(0.9) ? t.uri : 'at://nope/x/y') : r.pick([null, t.uri]),
      kind: source === 'scratch' ? r.pick(kinds) : r.pick([null, 'amount']),
      unit: r.pick(['', 'km', ' km ', 'ignored', 'glasses']),
      scale: r.pick([0, '1', 1, 2, '9', 'x', 3.7, -1, '']),
      win: r.pick([null, 'most', 'reach', 'daily', 'average', 'bogus', '']),
      target: r.pick(['', '100', '0', '-3', 'abc', ' 12 ', '1.005', '10', '30.7', '1.25', '1e3', 'Infinity']),
      name: r.pick(['', '  ', '  100 km in November  ', 'Autumn kilometres', '🏃'.repeat(120), 'x']),
      start: r.pick([empty.start, '2026-11-01', '2026-09-01', '', '2026-1-1', '2026-02-30']),
      end: r.pick([empty.end, '2026-11-30', '2026-10-01', '2026-10-17', '', 'nope', '2026-10-18']),
      where: r.pick(['public', 'public', 'group']),
      group: r.pick([null, null, GROUP, '']),
      groupName: r.pick(['', '  ', 'Crew']),
      invitees: r.pick([[], [], [{ did: MIRA, handle: 'mira.bsky.social' }, { did: MIRA, handle: '' }], [{ did: DID, handle: 'alex' }, { did: MIRA, handle: 'm' }], [{ did: '', handle: 'x' }]]),
      takePart: true,
    }
    drafts.push({ d, now, myDid: r.pick([undefined, DID, 'did:plc:other', '']) })
  }
  const rows = drafts.map(({ d, now, myDid }) => {
    const at = new Date(now)
    const m = G.metricOf(d, pool)
    const fields = G.challengeFields(d, { trackers: pool, myDid })
    const problems = [undefined, 'what', 'rules', 'who'].map((step) => {
      const p = G.draftProblem(d, row({ trackers: pool, now: at, step }))
      return p && [p.step, p.field, p.message]
    })
    return row({
      d: json(d),
      now,
      myDid,
      metric: metricRow(m),
      wins: G.winOptions(m).map((w) => [w.id, w.title, w.description]),
      targetKind: G.targetKind(m),
      goal: G.goalForWin(d.win, m, d.target),
      template: G.scratchTemplate(m),
      problems,
      blocker: G.draftBlocker(d, { trackers: pool, now: at }),
      fields: fields && json(fields),
      rule: G.draftRule(d, { trackers: pool }),
    })
  })
  rows.push({ none: true, now: nows[0], metric: null, problems: [undefined, 'what', 'rules', 'who'].map((step) => { const p = G.draftProblem(null, row({ now: new Date(nows[0]), step })); return p && [p.step, p.field, p.message] }), fields: G.challengeFields(null), rule: G.draftRule(null) })

  // goalForWin over hand-made metrics and targets.
  const METRICS = [
    { substrate: 'number', inputMethod: 'value', unit: 'km', scale: 1 }, { substrate: 'number', inputMethod: 'value', unit: '', scale: 2 },
    { substrate: 'number', inputMethod: 'counter', unit: 'x', scale: 0 }, { substrate: 'number', inputMethod: 'toggle', unit: '', scale: 0 },
    { substrate: 'number', inputMethod: 'rating', unit: '', scale: 0 }, { substrate: 'time', inputMethod: 'clock', unit: '', scale: 0 },
    { substrate: 'list', inputMethod: 'note', unit: '', scale: 0 }, { substrate: 'dataset', inputMethod: 'form', unit: '', scale: 0 },
    { substrate: 'project', inputMethod: null, unit: '', scale: 0 }, { substrate: 'game', inputMethod: 'scorecard', unit: '', scale: 6 },
  ]
  const goals = []
  for (const [mi, m] of METRICS.entries()) {
    for (const win of [null, '', 'most', 'reach', 'daily', 'average', 'bogus']) for (const target of win === 'reach' ? [undefined, '', '100', '1.005', '30.7', '0', '-1', 'x', '1.25', '1e300', '1e17', ' 12 '] : [undefined, '100']) {
      goals.push(row({ mi, win, target, goal: json(G.goalForWin(win, m, target)) ?? null }))
    }
  }
  const metrics = METRICS.map((m) => ({ m, wins: G.winOptions(m).map((w) => [w.id, w.title, w.description]), kind: G.targetKind(m), template: json(G.scratchTemplate(m)) }))
  metrics.push({ none: true, goal: G.goalForWin('most', null), wins: G.winOptions(null), kind: G.targetKind(null), template: G.scratchTemplate(null) })

  // Taking part: each pool tracker against each kind of draft.
  const DRAFTS = [{ where: 'public' }, { where: 'group', group: GROUP }, { where: 'group', group: null }, { where: 'group', group: OTHER_GROUP }, { where: 'group', group: PERSONAL }, null]
  const parts = []
  for (const t of [...pool, null]) for (const d of DRAFTS) {
    const w = G.takePartWords(t, d, spaceOfT)
    parts.push({ t: t?.rkey ?? null, d, binds: G.bindsAsIs(t, d, spaceOfT), leaves: G.setupLeaves(t, d, spaceOfT), words: [w.label, w.description] })
  }

  const dates = moments().map((now) => {
    const d = G.defaultDates(new Date(now))
    const e = G.emptyDraft(new Date(now))
    return { now, dates: [d.start, d.end], empty: e }
  })

  // groupChoices: check-groups' rows, then drawn names and keys.
  const TID_CHARS = '234567abcdefghijklmnopqrstuvwxyz'
  const tid = (ms) => {
    let n = (BigInt(Math.round(ms) * 1000) << 10n) | 7n
    let out = ''
    for (let i = 0; i < 13; i++) {
      out = TID_CHARS[Number(n & 31n)] + out
      n >>= 5n
    }
    return out
  }
  const t0 = Date.UTC(2026, 9, 3, 9, 30)
  const grp = (skey, name, uriKey = skey) => row({ uri: `at://did:plc:me/space/${NS}.group/${uriKey}`, skey, name })
  const choiceSets = [
    [grp(tid(t0), 'Morning run crew')],
    [grp(tid(t0), '')],
    [grp(tid(t0), ''), grp(tid(t0 + 9 * 86400000), '')],
    [grp(tid(t0), 'Crew'), grp(tid(t0 + 60000), 'Crew'), grp('notatid', 'Crew')],
    [grp(undefined, 'Crew', tid(t0)), grp(undefined, 'Crew', tid(t0 + 86400000))],
    [grp('', 'Crew', tid(t0)), grp('', 'Crew', tid(t0 + 86400000))],
    [grp(null, ' Crew ', tid(t0)), grp(tid(t0 + 3 * 3600000), 'Crew')],
    [],
  ]
  for (let i = 0; i < 40 * times; i++) {
    choiceSets.push(Array.from({ length: r.int(1, 5) }, () => {
      const when = t0 + r.int(-40, 40) * r.pick([3600000, 86400000, 60000])
      return grp(r.pick([tid(when), undefined, 'self', '']), r.pick(['Crew', 'Crew', '', '  ', undefined, 'Run club', 'Crew (1)']), tid(when + r.int(0, 3) * 86400000))
    }))
  }
  const choices = choiceSets.map((groups) => ({ groups, r: G.groupChoices(groups).map((c) => [c.value, c.label]) }))

  if (part === 'drafts') {
    return {
      about: 'A pool of drawn trackers (`pool`). Per draft `d` (emptyDraft at `now` with drawn fields; scale and target as the JS holds them) and `myDid`: metricOf over the pool as [substrate, inputMethod, unit, scale, rating] (null: none), winOptions as [id, title, description], targetKind, goalForWin(d.win, metric, d.target), scratchTemplate(metric), draftProblem at each of [all, what, rules, who] as [step, field, message] (null: none), draftBlocker, challengeFields (null: none; myDid among the options) and draftRule; the `none` row is a null draft.',
      pool,
      drafts: rows,
    }
  }
  return {
    about: 'A pool of drawn trackers (`pool`, the drafts file\'s). metrics: winOptions, targetKind and scratchTemplate of hand-made metrics (the `none` row: none, with goalForWin("most", none)). goals: goalForWin of metric `mi`, a win and a target (left out: undefined). parts: per pool tracker (rkey, null: none) and draft (`where`, `group`): bindsAsIs, setupLeaves and takePartWords [label, description], with spaceOf(t) = t.space. dates: defaultDates and emptyDraft at each moment. choices: groupChoices of groups `{ uri, skey?, name? }` as [value, label].',
    pool,
    nameMax: G.NAME_MAX,
    scratchKinds: G.SCRATCH_KINDS,
    sources: G.sourceTrackers(pool).map((t) => t.rkey),
    metrics,
    goals,
    parts,
    dates,
    choices,
  }
}

/* ---- the owner's edit, and leaving ---------------------------------------------- */

async function editFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const G = await load('src/utils/groups.js')
  const E = await load('src/utils/challengeEdit.js')
  const r = random(seed + 707)
  const nows = moments()
  const change = (fields, key) => (!fields || !(key in fields) ? undefined : fields[key] === undefined ? { remove: true } : { set: fields[key] })

  const joined = [[6, true], [1, true], [0, false], [null, true], [undefined, false], [NaN, false], [Infinity, true], [2.7, true], ['4', false], [-3, false], [1e300, true], [-1e300, true]]
    .map(([count, ownerIn]) => row({ count: typeof count === 'string' ? count : num(count), string: typeof count === 'string' ? true : undefined, ownerIn, r: num(E.othersJoined(count, ownerIn)) }))

  const values = []
  for (let i = 0; i < 120 * times; i++) {
    const v = row({
      substrate: r.pick(['number', 'number', 'time', 'list', 'dataset', 'project', undefined]),
      goal: r.pick([
        () => undefined,
        () => ({ type: 'reach', aggregation: 'sum' }),
        () => row({ type: 'reach', basis: r.pick(['value', 'count', undefined]), aggregation: r.pick(['sum', 'mean', undefined]), direction: 'increase', targetValue: r.pick([1000, 36000, 30, 1, 0, -2, '400', 12345, 7, 5400]) }),
        () => ({ type: 'streak', cadence: { frequency: 'daily' } }),
        () => ({ type: 'limit', targetValue: 2 }),
      ])(),
      template: row({ unit: r.pick(UNITS), scale: r.pick(SCALES) }),
      startDate: dateOf(r, G.dayIso),
      endDate: dateOf(r, G.dayIso),
      description: r.pick([undefined, '', 'Canal loop counts.', '  Canal loop counts.  ', 42]),
      name: 'x',
    })
    values.push(v)
  }
  const targets = values.map((v) => {
    const f = E.targetField(v)
    return { field: f && [f.kind, num(f.value), f.unit, num(f.step)], stored: [12.5, 31.7, 100, 0.05, 1.005, 0, -1, NaN, Infinity, 1e19, 1e300].map((x) => num(E.targetToStored(v, x))) }
  })

  const models = []
  for (let i = 0; i < values.length; i++) {
    const v = values[i]
    const c = { uri: `at://${DID}/${NS}.challenge/e${i}`, value: v }
    for (let k = 0; k < 2; k++) {
      const now = r.pick(nows)
      const others = r.pick([0, 0, 1, 3, 213, null])
      const m = E.editModel(c, { now: new Date(now), others })
      const draft = row({
        name: r.pick(['  120 km in November ', 'x', '', '  ', undefined, '🏃'.repeat(110)]),
        about: r.chance(0.03) ? `${'é'.repeat(1499)}x\u0301yz` : r.pick(['Canal loop counts.', '', undefined, '  Canal loop counts.  ', ' x ']),
        start: r.pick([undefined, '', '2026-11-01', '2026-11-02', '2026-10-01', '2026-10-18', 'nope', '2026-02-30', G.dayOf(v.startDate) || undefined]),
        end: r.pick([undefined, '', '2026-11-30', '2026-12-02', '2026-10-30', '2026-11-20', '2026-10-17', 'nope', '2026-02-30', G.dayOf(v.endDate) || undefined]),
        target: r.pick([undefined, null, '', '120', '0', 'abc', ' 12 ', '500', '1.005', '100', '1e30']),
      })
      const { fields, problem } = E.editFields(c, draft, m)
      models.push({
        vi: i,
        now,
        others,
        model: {
          phase: m.phase,
          start: [m.start.editable, m.start.reason, m.start.min ?? null],
          end: [m.end.editable, m.end.reason, m.end.min ?? null],
          target: m.target && [m.target.kind, num(m.target.value), m.target.unit, num(m.target.step), m.target.editable, m.target.reason],
        },
        draft: json(draft),
        fields: fields && row({ name: fields.name, description: change(fields, 'description'), startDate: change(fields, 'startDate'), endDate: change(fields, 'endDate'), goal: fields.goal && json(fields.goal) }),
        problem: problem && [problem.field, problem.message],
      })
    }
  }

  // leaveModel: drawn copies, participations and names.
  const leaves = []
  const CHALLENGES = [`at://${MIRA}/${NS}.challenge/nov`, `at://ana/${NS}.challenge/dec`, 'at://x/c/y', 'at://b/c/z', '']
  const TRACKERS = [`at://${DID}/${NS}.number/c`, `at://${DID}/${NS}.number/else`]
  const NAMES = { [`at://ana/${NS}.challenge/dec`]: 'December climb', 'at://x/c/y': '   ', 'at://b/c/z': '' }
  for (let i = 0; i < 160 * times; i++) {
    const challenge = r.chance(0.95) ? { uri: r.pick(CHALLENGES.slice(0, 4).concat([CHALLENGES[0]])) } : null
    const tracker = r.chance(0.9) ? row({ uri: r.pick(TRACKERS), value: row({ source: r.chance(0.8) ? row({ uri: r.pick([challenge?.uri, challenge?.uri, 'at://else']) }) : undefined }) }) : null
    const participation = r.chance(0.9) ? { value: row({ joinedVia: r.pick(['clone', 'clone', 'bind', undefined]) }) } : null
    const participations = Array.from({ length: r.int(0, 5) }, () => ({ value: row({ challenge: r.pick(CHALLENGES), tracker: r.pick([...TRACKERS, undefined]) }) }))
    const entries = r.pick([0, 1, 2, 12, 1500, 1234567, -3])
    const named = r.chance(0.6)
    const m = E.leaveModel({ challenge, participation, tracker, entries, participations, nameOf: named ? (u) => NAMES[u] ?? '' : null })
    leaves.push({ challenge, participation, tracker, entries, participations, named, r: [m.copy, m.entries, m.label, m.also, m.note] })
  }

  return {
    about: 'LOCK; othersJoined of `count` (a string where `string`; null for undefined) and ownerIn. values: challenge values; challenge `i` is { uri: at://did:plc:alex/to.atpota.tracker.challenge/e<i>, value: values[i] }. targets: per value, targetField as [kind, value, unit, step] (null: none), targetToStored of 12.5, 31.7, 100, 0.05, 1.005, 0, -1, NaN, Infinity, 1e19 and 1e300 (null: none). models: editModel of challenge `vi` at `now` with `others` as { phase, start, end: [editable, reason, min], target: [kind, value, unit, step, editable, reason] }, then editFields of `draft` with it: `fields` (a changed key as { set } or { remove: true }, an unchanged one left out; goal the whole goal) or the problem [field, message]. leaves: leaveModel with nameOf naming `at://ana/…/dec` "December climb", the others "   " or "" (when `named`), as [copy, entries, label, also, note].',
    lock: E.LOCK,
    joined,
    values,
    targets,
    models,
    leaves,
  }
}

/* ---- the registry ------------------------------------------------------------- */

const FIXTURES = {
  'js-groups-words': { run: (load, fail, more) => wordsFixture(load, fail, more) },
  'js-groups-window': { run: (load, fail, more) => windowFixture(load, fail, more) },
  'js-groups-window-auckland': { run: (load, fail, more) => windowFixture(load, fail, more), zone: AUCKLAND },
  'js-groups-rules': { run: (load, fail, more) => rulesFixture(load, fail, more) },
  'js-groups-rules-gb': { run: (load, fail, more) => rulesFixture(load, fail, more, 110), locale: 'en_GB' },
  'js-groups-boards': { run: (load, fail, more) => boardsFixture(load, fail, more) },
  'js-groups-join': { run: (load, fail, more) => joinFixture(load, fail, more), locale: 'en_GB' },
  'js-groups-draft': { run: (load, fail, more) => draftFixture(load, fail, more, 'drafts'), locale: 'en_GB' },
  'js-groups-start': { run: (load, fail, more) => draftFixture(load, fail, more, 'start'), locale: 'en_GB' },
  'js-groups-edit': { run: (load, fail, more) => editFixture(load, fail, more) },
}

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, { run, locale = 'en_US', zone = LONDON }] of Object.entries(FIXTURES)) fixture(name, () => run(load, fail), { zone, locale, depth: 2 })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws from seeds moved on by `seed`. Nothing here writes a file.
 * A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs the Swift suites with
 * TRACKERKIT_GROUPS_FIXTURES naming that folder (JSGroupsFixture.swift):
 *
 *   for (const name of names) fs.writeFileSync(`${dir}/${name}.json`, JSON.stringify(await build(name, { load, fail, times: 20, seed: 1000 })))
 *
 * Run it with the zone and locale `zoneOf` and `localeOf` give, as the tool
 * runs this module. `load` is import() of a path from the repo root and
 * `fail` throws.
 */
export const names = Object.keys(FIXTURES)
export const localeOf = (name) => FIXTURES[name].locale || 'en_US'
export const zoneOf = (name) => FIXTURES[name].zone || 'Europe/London'
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name].run(load, fail, { times, seed })
}
