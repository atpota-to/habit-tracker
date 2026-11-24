// F-feed-item (06 §1.1, §1.2, §2.1, §2.2, §5.0, §5.7; build unit 2g, its
// third builder): what the web's own feed.js and feedItem.js answer, for the
// Swift port in Util/Social/Feed/FeedItem.swift to be held against.
//
//   js-feed-item-accounts.json   buildFeed, myFeedItems (the privacy gate, with and without includeUnlisted,
//                                totalOf, from and to) and feedItemFor over check-social-models' account and
//                                drawn ones
//   js-feed-item-texts.json      the words of drawn rows: feedEntryText, feedDetailText, whoOf, trackOf,
//                                clockOf, stampOf, engagementWord, isTextPayload, isNotes
//   js-feed-item-texts-de.json   feedEntryText of the same rows' number readings in de-DE
//   js-feed-item-records.json    feedItemFromRecords, entriesFromItems, trackerFromRow and runningItem
//
// Every case is on a list of awkward inputs or drawn from a seeded generator
// (mulberry32), so a second run writes the same bytes.
//
// How values are spelled. A number (`num`) is itself when it is a whole
// number JSON holds exactly, else the 16 hex digits of its bits, as a string.
// An item is spelled key by key (`spellItem`): its numbers so, its `tracker`
// and `entry` records as their URIs. A tracker is in its persisted form
// ({ uri, rkey, substrate, value }, with `space` when it has one); an entry
// is { uri, rkey, value }. A moment is whole milliseconds since 1970. A text
// that holds half of a surrogate pair (feedItem.js's cuts make one where they
// fall inside a pair) is written without that half, and its row says so in
// `lone` (06 §6 item 3: the port leaves the half out).
//
// A row is only ever an input the Swift port is meant to answer as the JS
// does. Left out, as the Swift is narrower there on purpose:
// - an entry with no `uri` (the JS store's optimistic entry; a RepoRecord
//   always has one, so `myFeedItems` gives the entry's URI, 06 §2.2), and an
//   `rkey` that is empty;
// - an entry `date`, `createdAt`, a milestone's `doneAt`, a tracker's `name`,
//   `icon`, `unit`, `color` or `inputMethod` that is truthy and no string, a
//   `scale` that is no whole number, or a `value` that is no number, where
//   an item hands it on (the item's fields are typed; `texts` holds the
//   readings of such values, which agree);
// - two items of different trackers whose `createdAt` is the same text,
//   where entriesByTracker's key order is not the trackers' (06 §6 item 7):
//   every account here builds entriesByTracker in the trackers' order;
// - a count that is no whole number, and a `result` that names a member of
//   Object.prototype;
// - a discovery row whose `kind` is no substrate: the JS hands it on, the
//   port reads the record's `$type`, then the URI (06 §2.2); `rows` marks
//   those and holds what the port reads.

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

const view = new DataView(new ArrayBuffer(8))
const bitsOf = (x) => {
  view.setFloat64(0, x)
  return view.getBigUint64(0).toString(16).padStart(16, '0')
}
const num = (x) => (Number.isInteger(x) && Math.abs(x) <= 2 ** 53 && !Object.is(x, -0) ? x : bitsOf(x))

function spell(v) {
  if (v === undefined) return undefined
  if (typeof v === 'number') return num(v)
  if (Array.isArray(v)) return v.map((x) => (x === undefined ? null : spell(x)))
  if (v && typeof v === 'object') {
    const out = {}
    for (const k of Object.keys(v)) {
      const x = spell(v[k])
      if (x !== undefined) out[k] = x
    }
    return out
  }
  return v
}

function spellItem(it) {
  if (it == null) return null
  const out = {}
  for (const k of Object.keys(it)) {
    if (k === 'tracker' || k === 'entry') {
      out[k] = it[k]?.uri ?? null
      continue
    }
    const x = spell(it[k])
    if (x !== undefined) out[k] = x
  }
  return out
}

// A text without the halves of surrogate pairs it holds alone.
const LONE = /[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]/g
const clean = (s) => (typeof s === 'string' ? s.replace(LONE, '') : s)
const hasLone = (s) => typeof s === 'string' && s.replace(LONE, '') !== s

const KNOWN = {
  'src/utils/feed.js': ['buildFeed'],
  'src/utils/feedItem.js': [
    'clockOf', 'engagementWord', 'entriesFromItems', 'feedDetailText', 'feedEntryText', 'feedItemFor', 'feedItemFromRecords', 'isNotes',
    'isTextPayload', 'myFeedItems', 'runningItem', 'stampOf', 'trackOf', 'trackerFromRow', 'whoOf',
  ],
}

// Every export is read by a builder below; a new one stops the run.
async function modules(load, fail) {
  const out = {}
  for (const [file, known] of Object.entries(KNOWN)) {
    const m = await load(file)
    const added = Object.keys(m).filter((k) => !known.includes(k))
    const gone = known.filter((k) => !(k in m))
    if (added.length) fail(`${file} exports ${added.join(', ')}, which this exporter does not read: add it here, to the Swift port and to its suite`)
    if (gone.length) fail(`${file} no longer exports ${gone.join(', ')}`)
    Object.assign(out, m)
  }
  return out
}

/* ---- records ---------------------------------------------------------------- */

const NS = 'to.atpota.tracker'
const DID = 'did:plc:alex'
const MIRA = 'did:plc:mira'
const SPACE = `at://${DID}/space/${NS}.personal/self`
const GROUP = `at://${DID}/space/${NS}.group/3kgroup`
const persisted = (t) => ({ uri: t.uri, rkey: t.rkey, substrate: t.substrate, ...(t.space ? { space: t.space } : {}), value: t.value })
const persistedEntry = (e) => ({ uri: e.uri, rkey: e.rkey, value: e.value })
const at = (day, hh, mm) => new Date(2026, 9, day, hh, mm).toISOString()

// check-social-models' records (06 §5.0).
function socialAccount() {
  const T = (substrate, rkey, value, { space = null } = {}) => ({
    substrate,
    uri: space ? `${space}/${DID}/${NS}.${substrate}/${rkey}` : `at://${DID}/${NS}.${substrate}/${rkey}`,
    rkey,
    ...(space ? { space } : {}),
    value: { $type: `${NS}.${substrate}`, visibility: 'public', createdAt: '2026-09-01T08:00:00.000Z', ...value },
  })
  const E = (t, rkey, value) => ({
    uri: t.space ? `${t.space}/${DID}/${NS}.entry/${rkey}` : `at://${DID}/${NS}.entry/${rkey}`,
    rkey,
    value: { $type: `${NS}.entry`, tracker: t.uri, trackerKind: t.substrate, visibility: t.value.visibility, ...value },
  })
  const run = T('number', 'run', { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, color: 'brick', goal: { type: 'reach', aggregation: 'sum', targetValue: 2000, period: 'week' } })
  const water = T('number', 'water', { name: 'Water', inputMethod: 'counter', unit: 'glasses', scale: 0, color: 'slate' })
  const stretch = T('number', 'stretch', { name: 'Stretch', inputMethod: 'toggle', scale: 0 })
  const mood = T('number', 'mood', { name: 'Mood', inputMethod: 'rating', scale: 0, rating: { min: 1, max: 5 }, visibility: 'unlisted' })
  const read = T('time', 'read', { name: 'Reading', inputMethod: 'clock', categories: ['Papers', 'Novel'], color: 'plum' })
  const garden = T('list', 'garden', { name: 'Garden log', inputMethod: 'note' })
  const lifts = T('dataset', 'lifts', {
    name: 'Lifts',
    inputMethod: 'form',
    fields: [{ key: 'exercise', label: 'Exercise', type: 'text' }, { key: 'reps', label: 'Reps', type: 'number', scale: 0 }],
    rollups: [{ key: 'volume', label: 'Volume', expr: 'reps * 2' }],
  })
  const shed = T('project', 'shed', { name: 'Shed', milestones: [{ id: 'm1', title: 'Pour the base', done: true, doneAt: at(17, 15, 0), order: 0 }, { id: 'm2', title: 'Walls', order: 1 }] })
  const secret = T('number', 'secret', { name: 'Secret', inputMethod: 'value', unit: 'mg', scale: 0 }, { space: SPACE })
  const entriesByTracker = {
    [run.uri]: [
      E(run, 'r1', { date: '2026-10-17', value: 84, createdAt: at(17, 7, 40) }),
      E(run, 'r2', { date: '2026-10-18', value: 59, createdAt: at(18, 7, 40), note: 'Canal loop' }),
      E(run, 'r3', { date: '2026-10-16', value: 50, createdAt: at(16, 7, 40), visibility: 'unlisted' }),
      E(run, 'r4', { date: '2026-10-10', value: 30, createdAt: at(10, 7, 40), backfill: true }),
    ],
    [water.uri]: [E(water, 'w1', { date: '2026-10-18', value: 6, createdAt: at(18, 12, 0) })],
    [stretch.uri]: [E(stretch, 's1', { date: '2026-10-18', value: 1, createdAt: at(18, 8, 0) }), E(stretch, 's2', { date: '2026-10-17', value: 0, createdAt: at(17, 8, 0) })],
    [mood.uri]: [E(mood, 'm1', { date: '2026-10-18', value: 4, createdAt: at(18, 20, 0) })],
    [read.uri]: [
      E(read, 't1', { date: '2026-10-18', value: 3960, startedAt: at(18, 18, 0), endedAt: at(18, 19, 6), choice: 'Papers', createdAt: at(18, 19, 6) }),
      E(read, 't2', { date: '2026-10-17', value: 2520, startedAt: at(17, 21, 0), endedAt: at(17, 21, 42), choice: 'Novel', createdAt: at(17, 21, 42) }),
    ],
    [garden.uri]: [
      E(garden, 'g1', { date: '2026-10-18', value: 1, title: 'Beds', note: 'Canal loop, finally dry', createdAt: at(18, 16, 0) }),
      E(garden, 'g2', { date: '2026-10-15', value: 1, note: 'Mulched', createdAt: at(15, 16, 0) }),
      E(garden, 'g3', { date: '2026-10-14', value: 1, createdAt: at(14, 16, 0) }),
    ],
    [lifts.uri]: [E(lifts, 'l1', { date: '2026-10-17', fields: [{ key: 'exercise', text: 'Squat' }, { key: 'reps', value: 5 }], note: 'Felt good', createdAt: at(17, 18, 0) })],
    [secret.uri]: [E(secret, 'x1', { date: '2026-10-18', value: 3, createdAt: at(18, 9, 0) })],
  }
  return { name: 'check-social-models', trackers: [run, water, stretch, mood, read, garden, lifts, shed, secret], entriesByTracker }
}

const SUBSTRATES = ['number', 'number', 'number', 'time', 'list', 'dataset', 'game', 'project']
const VISIBILITIES = ['public', 'public', 'public', 'unlisted', '', null, undefined, 'PUBLIC', ' public']
const STAMPS = [
  '2026-10-18T07:40:00.000Z',
  '2026-10-18T07:40:00Z',
  '2026-10-18T07:40:00.000+01:00',
  '2026-10-17T23:30:00.000Z',
  '2026-10-18T12:00:00',
  '2026-10-18T7:40:00.000Z',
  '2026-10-25T00:30:00.000Z',
  '2026-10-25T01:30:00.000Z',
  '2026-10-16T20:00:00.000Z',
]

function drawAccount(r, n) {
  const trackers = []
  const entriesByTracker = {}
  const count = r.int(1, 7)
  let seq = 0
  for (let k = 0; k < count; k++) {
    const substrate = r.pick(SUBSTRATES)
    const rkey = `t${k}`
    const placed = r.chance(0.2) ? r.pick(['field', 'uri', 'both', 'empty']) : null
    const space = placed ? r.pick([SPACE, GROUP]) : null
    const uri = placed === 'uri' || placed === 'both' ? `${space}/${DID}/${NS}.${substrate}/${rkey}` : `at://${DID}/${NS}.${substrate}/${rkey}`
    const value = { $type: `${NS}.${substrate}` }
    const visibility = r.pick(VISIBILITIES)
    if (visibility !== undefined) value.visibility = visibility
    if (r.chance(0.9)) value.name = r.pick(['Run', 'Water', 'Garden log', 'Reading', '', 'Lifts', 'Kitchen'])
    if (r.chance(0.4)) value.icon = r.pick(['🏃', '', '💧'])
    if (r.chance(0.6)) value.unit = r.pick(['km', 'gl', ''])
    if (r.chance(0.6)) value.scale = r.pick([0, 1, 2, 3, null])
    if (r.chance(0.5)) value.color = r.pick(['brick', 'moss', '', null])
    if (substrate === 'number' && r.chance(0.9)) value.inputMethod = r.pick(['value', 'counter', 'toggle', 'rating', ''])
    if (substrate === 'time') value.inputMethod = 'clock'
    if (substrate === 'project') {
      value.milestones = Array.from({ length: r.int(0, 4) }, (_, i) => {
        const m = { id: `m${i}`, title: r.pick(['Pour the base', 'Walls', '', undefined]) }
        if (m.title === undefined) delete m.title
        const done = r.pick([true, false, 1, 'yes', undefined])
        if (done !== undefined) m.done = done
        if (r.chance(0.7)) m.doneAt = r.pick([...STAMPS, ''])
        if (r.chance(0.2)) m.trackerUri = `at://${DID}/${NS}.number/t0`
        return m
      })
      if (r.chance(0.1)) value.milestones.push(5, 'x')
    }
    const t = { substrate, uri, rkey, value }
    if (placed === 'field' || placed === 'both') t.space = space
    if (placed === 'empty') t.space = ''
    trackers.push(t)
    if (r.chance(0.08)) trackers.push({ ...t, value: { ...t.value, name: 'Twin', visibility: r.pick(['public', 'unlisted']) } })
    if (substrate === 'project' || r.chance(0.1)) continue
    const list = []
    const days = ['2026-10-14', '2026-10-15', '2026-10-16', '2026-10-17', '2026-10-18', '2026-10-18']
    for (let e = 0; e < r.int(0, 5); e++) {
      const erkey = r.chance(0.05) && list.length ? list[0].rkey : `e${n}-${++seq}`
      const ev = { $type: `${NS}.entry`, tracker: uri, trackerKind: substrate }
      if (r.chance(0.92)) ev.date = r.pick(days)
      else if (r.chance(0.5)) ev.date = ''
      if (r.chance(0.85)) ev.createdAt = `${ev.date || '2026-10-18'}T${String(r.int(6, 22)).padStart(2, '0')}:${String(r.int(0, 59)).padStart(2, '0')}:00.000Z`
      if (substrate !== 'dataset') ev.value = r.pick([1, 0, 5, 59, 84, 3960, 2.5, -3])
      if (r.chance(0.4)) ev.note = r.pick(['Canal loop', '', 'Mulched'])
      if (r.chance(0.3)) ev.title = r.pick(['Beds', ''])
      if (r.chance(0.3)) ev.choice = r.pick(['Papers', 'Novel', ''])
      if (r.chance(0.3)) ev.visibility = r.pick(['public', 'unlisted', '', null])
      if (r.chance(0.12)) ev.backfill = r.pick([true, 1, false, ''])
      if (substrate === 'dataset' || r.chance(0.05)) ev.fields = r.pick([[{ key: 'exercise', text: 'Squat' }, { key: 'reps', value: 5 }], [], null])
      if (substrate === 'time' && r.chance(0.8)) {
        ev.startedAt = `${ev.date || '2026-10-18'}T18:00:00.000Z`
        ev.endedAt = `${ev.date || '2026-10-18'}T19:06:00.000Z`
      }
      if (substrate === 'game' && r.chance(0.7)) ev.result = r.pick(['win', 'loss', 'draw', ''])
      if (r.chance(0.1)) ev.images = [{ alt: 'Beds', image: { $type: 'blob', ref: { $link: 'bafy' }, mimeType: 'image/jpeg', size: 10 } }]
      const space2 = placed === 'uri' || placed === 'both' ? space : null
      list.push({ uri: space2 ? `${space2}/${DID}/${NS}.entry/${erkey}` : `at://${DID}/${NS}.entry/${erkey}`, rkey: erkey, value: ev })
    }
    // In the trackers' order (the first record of a URI), as the port walks them.
    if (!(uri in entriesByTracker)) entriesByTracker[uri] = list
  }
  if (r.chance(0.2)) entriesByTracker[`at://${DID}/${NS}.number/stray`] = [{ uri: `at://${DID}/${NS}.entry/stray`, rkey: 'stray', value: { date: '2026-10-18', value: 1 } }]
  return { name: `drawn ${n}`, trackers, entriesByTracker }
}

/* ---- js-feed-item-accounts ----------------------------------------------------- */

function accountsFixture(m, fail, { times = 1 } = {}) {
  const r = random(2721)
  const NOW = new Date(2026, 9, 18, 20, 12)
  const accounts = [socialAccount()]
  for (let i = 0; i < 22 * times; i++) accounts.push(drawAccount(r, i))
  const totalOf = (t, e, d, now) => (t.value.name === 'Water' ? '' : t.value.name === 'Reading' ? null : `${e.length} for ${t.value.name} on ${d} at ${now.getTime()}`)
  const optionSets = [
    { did: DID, handle: 'alex.test', includeUnlisted: true, totalOf: true },
    { did: DID, handle: 'alex.test' },
    { did: DID, handle: 'alex.test', includeUnlisted: true },
    { did: DID, handle: 'alex.test', totalOf: true },
    { from: '2026-10-17', to: '2026-10-17' },
    { from: '', to: null, includeUnlisted: true, totalOf: true },
    { from: '2026-10-16' },
  ]
  const cases = accounts.map((a) => {
    const days = m.buildFeed(a.trackers, a.entriesByTracker)
    // Two items of different trackers with one createdAt are ordered by the
    // walk; the port walks the trackers' order, so the keys are in it.
    const keys = Object.keys(a.entriesByTracker)
    const order = [...new Set(a.trackers.map((t) => t.uri))].filter((u) => keys.includes(u))
    if (keys.filter((k) => order.includes(k)).join() !== order.join()) fail(`${a.name}: entriesByTracker is not in the trackers' order`)
    // The first option set's items whole; the others' as [id, uri, total]:
    // the gate and the bounds choose among items made the same way.
    const mine = optionSets.map((o, k) => {
      const got = m.myFeedItems(a.trackers, a.entriesByTracker, { ...o, now: NOW, totalOf: o.totalOf ? totalOf : null })
      return k === 0 ? got.map(spellItem) : got.map((it) => [it.id, it.uri, it.total])
    })
    const pairs = []
    a.trackers.forEach((t, k) => {
      for (const e of (a.entriesByTracker[t.uri] || []).slice(0, 1)) pairs.push([k, e.rkey, spellItem(m.feedItemFor(t, e))])
    })
    return {
      name: a.name,
      trackers: a.trackers.map(persisted),
      entriesByTracker: Object.fromEntries(Object.entries(a.entriesByTracker).map(([k, v]) => [k, v.map(persistedEntry)])),
      days: days.map((d) => [d.date, d.items.map(spellItem)]),
      mine,
      forEntry: pairs,
    }
  })
  return {
    about:
      'feed.js#buildFeed and feedItem.js#myFeedItems and #feedItemFor over accounts (check-social-models\' first, at NOW_SOCIAL, then drawn), in London. Each case: trackers (persisted form) and entriesByTracker (entries as { uri, rkey, value }, keys in the trackers\' order); days: buildFeed as [date, items]; mine: myFeedItems with each of `options` in turn (now = `now`; totalOf, where set, is `${entries.length} for ${name} on ${date} at ${now ms}`, \'\' for a tracker named Water and null for one named Reading), the first option set\'s items whole, the others\' as [id, uri, total]; forEntry: [the tracker\'s index in trackers, entry rkey, feedItemFor(tracker, entry)] for the first entry of each tracker. Items are spelled (`spellItem`).',
    now: NOW.getTime(),
    options: optionSets.map((o) => ({ ...o, totalOf: !!o.totalOf })),
    cases,
  }
}

/* ---- js-feed-item-texts ----------------------------------------------------- */

const WORDS = [
  'Canal loop, finally dry',
  'Beds',
  '  spaced   out\twords\n',
  ' nbsp ',
  'x'.repeat(40),
  `${'x'.repeat(24)}😀tail`,
  `${'x'.repeat(23)}😀tail`,
  `${'x'.repeat(19)}😀`,
  `${'x'.repeat(20)} 😀😀😀`,
  `${'x'.repeat(24)} 😀😀😀`,
  `${'x'.repeat(23)} ${'y'.repeat(9)}`,
  `${'x'.repeat(25)}  ${'y'.repeat(9)}`,
  'Squat',
  '漢字'.repeat(15),
  '👩‍👩‍👧'.repeat(6),
  '',
  ' ',
  '​',
  '﻿word',
]

function drawItem(r) {
  const it = {}
  const set = (k, v) => {
    if (v !== undefined) it[k] = v
  }
  set('id', `i${r.int(0, 9999)}`)
  set('type', r.pick(['entry', 'entry', 'milestone', undefined]))
  set('substrate', r.pick(['number', 'number', 'time', 'list', 'dataset', 'game', 'project', undefined, 'hologram']))
  set('inputMethod', r.pick(['toggle', 'value', 'counter', 'rating', undefined, '']))
  set('value', r.pick([0, 1, 5, 59, 84, 141, 1234567, 3960, 2520, 59.5, -3, 0.1, 1e21, undefined, null, '5', 'abc', '', true, [5], ' ']))
  set('scale', r.pick([0, 1, 2, 3, 6, 9, -1, 2.5, '2', undefined, null]))
  set('unit', r.pick(['km', 'glasses', '', undefined]))
  set('title', r.chance(0.4) ? r.pick(WORDS) : undefined)
  set('note', r.chance(0.4) ? r.pick(WORDS) : undefined)
  set('choice', r.chance(0.3) ? r.pick(WORDS) : undefined)
  set('result', r.pick(['win', 'loss', 'draw', '', 'forfeit', undefined]))
  if (r.chance(0.4)) {
    set('fields', Array.from({ length: r.int(0, 3) }, () => {
      const f = { key: r.pick(['exercise', 'reps', 'note']) }
      if (r.chance(0.4)) f.text = r.pick([...WORDS.slice(0, 3), '', 5])
      if (r.chance(0.3)) f.choice = r.pick(['Easy', '', 'Hard'])
      if (r.chance(0.5)) f.value = r.pick([5, 0, null, 'x', true, 2.5])
      return f
    }))
  }
  set('actorDid', r.pick([DID, MIRA, 'did:plc:abcdefghijklmnopqrstuvwxyz', 'did:web:x', `did:${'x'.repeat(13)}😀z`, '', undefined]))
  set('actorHandle', r.pick(['mira.test', '', undefined, undefined]))
  set('actorName', r.pick(['Mira', 'Mira Okafor', '', undefined]))
  set('name', r.pick(['Reading', 'Garden log', '', undefined]))
  set('startedAt', r.pick([...STAMPS, 'nope', '', undefined, undefined]))
  set('createdAt', r.pick([...STAMPS, 'nope', '', undefined]))
  set('likeCount', r.pick([0, 1, 2, 10, -1, undefined, null]))
  set('commentCount', r.pick([0, 1, 3, undefined, null]))
  return it
}

function textsRows(m, { times = 1, onlyNumbers = false } = {}) {
  const r = random(2722)
  const items = [
    { id: 'a', substrate: 'list', note: 'x'.repeat(40) },
    { id: 'b', type: 'milestone' },
    { id: 'c', substrate: 'game' },
    { id: 'd', substrate: 'project' },
    { id: 'e', substrate: 'game', result: 'win' },
    { id: 'f', substrate: 'dataset', fields: [{ key: 'reps', value: 5 }] },
    { id: 'g', actorDid: DID },
    { id: 'h', actorHandle: 'mira.test' },
    { id: 'i', actorName: 'Mira' },
    { id: 'j' },
    { id: 'k', likeCount: 2, commentCount: 1 },
    { id: 'l', likeCount: 1, commentCount: 3 },
    // A cut inside a pair after a space, at each length the words are cut to.
    { id: 'm', substrate: 'list', note: `${'x'.repeat(23)} 😀tail` },
    { id: 'n', substrate: 'project', title: `${'x'.repeat(21)} 😀tail` },
    { id: 'o', substrate: 'game', result: `${'x'.repeat(17)} 😀tail` },
    // Exactly as long as the cut, and one past it.
    { id: 'p', substrate: 'list', note: 'y'.repeat(26) },
    { id: 'q', substrate: 'list', note: 'y'.repeat(27) },
    { id: 'r', substrate: 'dataset', fields: [{ key: 'a', text: 'y'.repeat(24) }] },
    { id: 's', type: 'milestone', title: 'y'.repeat(26) },
    // A yes/no between nothing and one.
    { id: 't', substrate: 'number', inputMethod: 'toggle', value: 0.5 },
    { id: 'u', substrate: 'number', inputMethod: 'toggle', value: '0.5' },
    { id: 'v', inputMethod: 'toggle', value: -1 },
    // A row's cells: a null value is no word, a 0 is "0".
    { id: 'w', substrate: 'dataset', note: 'n', fields: [{ key: 'a', value: null }, { key: 'b', value: 0 }, { key: 'c', choice: 'Hard', value: 3 }] },
  ]
  for (let i = 0; i < 260 * times; i++) items.push(drawItem(r))
  const rows = []
  for (const it of items) {
    if (onlyNumbers && !(it.substrate === 'number' || it.substrate === undefined || it.substrate === 'hologram')) continue
    const outs = onlyNumbers
      ? [m.feedEntryText(it)]
      : [
          m.feedEntryText(it),
          m.feedDetailText(it),
          m.whoOf(it, DID),
          m.whoOf(it, null),
          m.whoOf(it, ''),
          m.trackOf(it),
          m.clockOf(it),
          m.stampOf(it.createdAt),
          m.stampOf(it.startedAt),
          m.engagementWord(it),
          m.isTextPayload(it),
          m.isNotes(it),
        ]
    const lone = outs.map((o, k) => (hasLone(o) ? k : -1)).filter((k) => k >= 0)
    rows.push({ item: it, out: outs.map(clean), ...(lone.length ? { lone } : {}) })
  }
  return rows
}

function textsFixture(m, fail, more) {
  return {
    about:
      'feedItem.js\'s words of rows (06 §5.7\'s twelve and eleven made for the edges first, the rest drawn), in London: each { item, out } with out [feedEntryText, feedDetailText, whoOf(item, DID), whoOf(item, null), whoOf(item, \'\'), trackOf, clockOf, stampOf(item.createdAt), stampOf(item.startedAt), engagementWord, isTextPayload, isNotes], DID did:plc:alex. lone: the outputs that held half a surrogate pair, written without it.',
    rows: textsRows(m, more),
  }
}

function textsDeFixture(m, fail, more) {
  return {
    about: 'feedEntryText of the number rows of js-feed-item-texts (the same draws), in de-DE: each { item, out: [feedEntryText] }.',
    rows: textsRows(m, { ...more, onlyNumbers: true }),
  }
}

/* ---- js-feed-item-records ----------------------------------------------------- */

const SUBSTRATE_NAMES = ['number', 'time', 'list', 'dataset', 'game', 'project']
const substrateOfCollection = (c) => (typeof c === 'string' && c.startsWith(`${NS}.`) && SUBSTRATE_NAMES.includes(c.slice(NS.length + 1)) ? c.slice(NS.length + 1) : null)
function collectionOfUri(uri) {
  const s = String(uri || '')
  if (s.includes('/space/')) {
    const parts = s.slice(5).split('/')
    return parts.length >= 7 ? parts[parts.length - 2] : null
  }
  if (!s.startsWith('at://')) return null
  const parts = s.slice(5).split('/')
  return parts.length === 3 && parts.every(Boolean) ? parts[1] : null
}

function recordsFixture(m, fail, { times = 1 } = {}) {
  const r = random(2723)
  const ENTRY_URIS = [
    `at://${MIRA}/${NS}.entry/3kabc`,
    `${SPACE}/${DID}/${NS}.entry/3kspace`,
    'garbage',
    'at://',
    'at:///x/y',
    `at://${MIRA}/${NS}.entry`,
    `at://${MIRA}/a/b/c/d`,
    '',
  ]
  // 06 §5.7's first, then drawn.
  const fromRecords = [
    {
      entry: { uri: `at://${MIRA}/${NS}.entry/3kabc`, value: { tracker: `at://${MIRA}/${NS}.number/run`, trackerKind: 'number', date: '2026-10-18', value: 84, note: 'Canal loop', createdAt: at(18, 20, 12) } },
      tracker: { value: { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, color: 'moss', engagement: 'followers' } },
      profile: { handle: 'mira.test', displayName: 'Mira Okafor', avatar: 'https://x/a.jpg' },
    },
    {
      entry: { uri: `at://${MIRA}/${NS}.entry/3kabc`, value: { tracker: `at://${MIRA}/${NS}.number/run`, trackerKind: 'number', date: '2026-10-18', value: 84, note: 'Canal loop', createdAt: at(18, 20, 12) } },
      tracker: null,
      profile: null,
      did: 'did:plc:other',
      rkey: 'r',
    },
    { entry: null, tracker: null, profile: null },
  ]
  for (let i = 0; i < 70 * times; i++) {
    const ev = {}
    const maybe = (k, list) => {
      const v = r.pick(list)
      if (v !== undefined) ev[k] = v
    }
    maybe('tracker', [`at://${MIRA}/${NS}.number/run`, '', null, undefined])
    maybe('trackerKind', ['number', 'time', 'list', 'dataset', 'game', '', undefined, 'hologram'])
    maybe('date', ['2026-10-18', '', undefined])
    maybe('value', [84, 0, 2.5, null, undefined])
    maybe('title', ['Beds', '', undefined])
    maybe('note', ['Canal loop', '', null, undefined])
    maybe('choice', ['Papers', '', undefined])
    maybe('fields', [[{ key: 'reps', value: 5 }], [], null, undefined])
    maybe('startedAt', [at(18, 18, 0), '', undefined])
    maybe('endedAt', [at(18, 19, 6), null, undefined])
    maybe('images', [[{ alt: 'A', image: { $type: 'blob', ref: { $link: 'c1' }, mimeType: 'image/jpeg', size: 1 } }], undefined])
    maybe('createdAt', [at(18, 20, 12), '', undefined])
    const entry = r.chance(0.1) ? { uri: r.pick(ENTRY_URIS) } : { uri: r.pick(ENTRY_URIS), value: ev }
    let tracker = null
    if (r.chance(0.7)) {
      const tv = {}
      const put = (k, list) => {
        const v = r.pick(list)
        if (v !== undefined) tv[k] = v
      }
      put('name', ['Run', '', undefined])
      put('inputMethod', ['value', '', null, undefined])
      put('icon', ['🏃', '', undefined])
      put('color', ['moss', '', null, undefined])
      put('unit', ['km', '', undefined])
      put('scale', [1, 0, 3, null, undefined])
      put('engagement', ['followers', '', null, undefined])
      put('goal', [{ type: 'reach', targetValue: 8 }, null, undefined])
      put('rating', [{ min: 1, max: 5, labels: ['a'] }, undefined])
      put('fields', [[{ key: 'reps', label: 'Reps', type: 'number' }], { key: 'x' }, undefined])
      tracker = r.chance(0.1) ? {} : { value: tv }
    }
    let profile = null
    if (r.chance(0.7)) {
      profile = {}
      for (const [k, list] of [['handle', ['mira.test', '', undefined]], ['displayName', ['Mira Okafor', '', undefined]], ['avatar', ['https://x/a.jpg', '', undefined]]]) {
        const v = r.pick(list)
        if (v !== undefined) profile[k] = v
      }
    }
    fromRecords.push({ entry, tracker, profile, did: r.pick([null, '', 'did:plc:other', undefined]), rkey: r.pick([null, '', 'rk', undefined]) })
  }
  const recordRows = fromRecords.map((c) => ({
    ...c,
    out: spellItem(m.feedItemFromRecords(c.entry, c.tracker, c.profile, { ...(c.did !== undefined ? { did: c.did } : {}), ...(c.rkey !== undefined ? { rkey: c.rkey } : {}) })),
  }))

  // entriesFromItems: 06 §5.7's list, then drawn.
  const first = m.feedItemFromRecords(fromRecords[0].entry, fromRecords[0].tracker, fromRecords[0].profile)
  const lists = [
    [
      { ...first, fields: null },
      { id: `at://${MIRA}/${NS}.entry/3kdef`, uri: `at://${MIRA}/${NS}.entry/3kdef`, date: '2026-10-17', value: 50, createdAt: at(17, 8, 0) },
      { id: 'x', uri: 'at://x/y/z' },
    ],
    // An AppView row of an entry indexed with no value holds `value: null`
    // (and `createdAt: null` with no stamp either), copied as null; a row
    // without the keys has none.
    [
      { id: `at://${MIRA}/${NS}.entry/n1`, uri: `at://${MIRA}/${NS}.entry/n1`, trackerUri: `at://${MIRA}/${NS}.number/run`, date: '2026-10-18', value: null, createdAt: null },
      { id: `at://${MIRA}/${NS}.entry/n2`, trackerUri: `at://${MIRA}/${NS}.number/run`, date: '2026-10-17' },
      { id: `at://${MIRA}/${NS}.entry/n3`, uri: `at://${MIRA}/${NS}.entry/n3`, trackerUri: `at://${MIRA}/${NS}.dataset/lifts`, date: '2026-10-17', value: null, createdAt: at(17, 8, 0), fields: [{ key: 'reps', value: 5 }] },
    ],
  ]
  for (let i = 0; i < 40 * times; i++) {
    lists.push(
      Array.from({ length: r.int(0, 5) }, (_, k) => {
        const it = { id: r.pick([`at://${MIRA}/${NS}.entry/i${k}`, 'x/y', 'plain', '']) }
        const put = (key, list) => {
          const v = r.pick(list)
          if (v !== undefined) it[key] = v
        }
        put('uri', [`at://${MIRA}/${NS}.entry/u${k}`, 'a/b/', '', undefined])
        put('trackerUri', [`at://${MIRA}/${NS}.number/run`, `at://${MIRA}/${NS}.list/notes`, '', null, undefined])
        put('date', ['2026-10-17', undefined])
        put('value', [50, 2.5, 0, undefined])
        put('createdAt', [at(17, 8, 0), undefined])
        put('note', ['n', '', null, undefined])
        put('title', ['t', '', undefined])
        put('choice', ['c', '', undefined])
        put('fields', [[{ key: 'reps', value: 5 }], [], null, undefined])
        return it
      }),
    )
  }
  const entryLists = lists.map((items) => ({ items, out: spell(m.entriesFromItems(items)) }))

  // trackerFromRow
  const rows = [
    { uri: 'at://a/b/c', kind: 'time', record: { name: 'R' } },
    {},
    null,
  ]
  for (let i = 0; i < 40 * times; i++) {
    const row = {}
    const uri = r.pick([`at://${MIRA}/${NS}.number/run`, `at://${MIRA}/${NS}.list/notes`, `${SPACE}/${DID}/${NS}.time/t`, 'at://a/b/c', 'garbage', '', undefined])
    if (uri !== undefined) row.uri = uri
    const kind = r.pick([...SUBSTRATE_NAMES, 'hologram', '', undefined])
    if (kind !== undefined) row.kind = kind
    if (r.chance(0.8)) row.record = r.chance(0.5) ? { name: 'R', $type: r.pick([`${NS}.dataset`, `${NS}.nope`, 'app.bsky.feed.post']) } : { name: 'S' }
    rows.push(row)
  }
  const trackerRows = rows.map((row) => {
    const out = m.trackerFromRow(row)
    const known = SUBSTRATE_NAMES.includes(row?.kind)
    // What the port reads where the row's kind is no substrate.
    const port = out && !known ? (substrateOfCollection(row.record?.$type) ?? substrateOfCollection(collectionOfUri(row.uri))) : null
    return { row, out, ...(out && !known ? { deviates: true, port } : {}) }
  })

  // runningItem
  const NOW = new Date(2026, 9, 18, 20, 12)
  const read = { substrate: 'time', uri: `at://${DID}/${NS}.time/read`, rkey: 'read', value: { name: 'Reading', inputMethod: 'clock', categories: ['Papers', 'Novel'], color: 'plum' } }
  const bare = { substrate: 'time', uri: `at://${DID}/${NS}.time/bare`, rkey: 'bare', value: {} }
  const trackers = [read, bare, { ...read, value: { ...read.value, name: 'Second' } }]
  const clocks = [
    [{ trackerUri: read.uri, startedAt: at(18, 19, 30), category: 'Novel' }, NOW.getTime(), DID],
    [null, NOW.getTime(), null],
    [{ trackerUri: 'at://x/y/z', startedAt: at(18, 19, 0) }, NOW.getTime(), null],
  ]
  const STARTS = [at(18, 19, 30), at(18, 20, 12), at(18, 21, 0), '2026-10-18T19:00:00', '2026-10-18T19:00:00.4Z', '2026-10-17T23:30:00.000Z', 'garbage', '', at(25, 0, 30)]
  for (let i = 0; i < 40 * times; i++) {
    const clock = { trackerUri: r.pick([read.uri, bare.uri, '', 'at://x/y/z']), startedAt: r.pick(STARTS) }
    const category = r.pick(['Novel', '', null, undefined])
    if (category !== undefined) clock.category = category
    const now = new Date(2026, 9, r.pick([18, 19, 25]), r.int(0, 23), r.int(0, 59), r.int(0, 59), r.int(0, 999))
    clocks.push([clock, now.getTime(), r.pick([DID, null])])
  }
  const runningRows = clocks.map(([clock, now, did]) => ({ clock, now, did, out: spellItem(m.runningItem(clock, trackers, new Date(now), did)) }))

  return {
    about:
      'feedItem.js#feedItemFromRecords (06 §5.7\'s three first): each { entry, tracker, profile, did, rkey (absent: not passed), out }. entriesFromItems: each { items (as they are), out (spelled) } (06 §5.7\'s list, the null value and stamp rows, then drawn). trackerFromRow: each { row, out }, and where the row\'s kind is no substrate, deviates and port (the substrate the port reads from the record\'s $type, else the URI, null for none). runningItem over `runningTrackers`: each { clock, now (ms), did, out }. Items spelled (`spellItem`), in London.',
    fromRecords: recordRows,
    entriesFromItems: entryLists,
    trackerFromRow: trackerRows,
    runningTrackers: trackers.map(persisted),
    running: runningRows,
  }
}

/* ---- registration ------------------------------------------------------------ */

const LONDON_ZONE = 'Europe/London'
const FIXTURES = {
  'js-feed-item-accounts': { run: accountsFixture, depth: 3 },
  'js-feed-item-texts': { run: textsFixture },
  'js-feed-item-texts-de': { run: textsDeFixture, locale: 'de_DE' },
  'js-feed-item-records': { run: recordsFixture, depth: 2 },
}

async function run(name, load, fail, more) {
  const m = await modules(load, fail)
  return FIXTURES[name].run(m, fail, more)
}

export default function register({ fixture, load, fail }) {
  for (const [name, { zone = LONDON_ZONE, locale = 'en_US', depth = 2 }] of Object.entries(FIXTURES)) {
    fixture(name, () => run(name, load, fail), { zone, locale, depth })
  }
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws. Nothing here writes a file. A script outside the repo
 * imports this, writes each answer as `<name>.json` into a scratch folder,
 * and runs the suite with TRACKERKIT_FEED_ITEM_FIXTURES naming that folder
 * (FeedItemTests.swift), each in a process whose TZ and LC_ALL are its
 * file's (`localeOf`).
 */
export const names = Object.keys(FIXTURES)
export const localeOf = (name) => FIXTURES[name].locale || 'en_US'
export function build(name, { load, fail, times = 1 }) {
  return run(name, load, fail, { times })
}
