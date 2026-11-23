// F-social-basics (06 §5.5, §5.6, §5.19; unit 2d of K2.8): what the web's
// own code answers for moderation, notifications and the effective profile,
// so the Swift ports (Util/Social/Moderation.swift, Notifications.swift and
// EffectiveProfile.swift) are checked against the JS row by row.
//
//   js-social-basics-moderation.json        moderation.js: every export
//   js-social-basics-notifications.json     notifications.js: every export, in en_US
//   js-social-basics-notifications-gb.json  notifications.js#groupByDay again, in en_GB (the older days' words)
//   js-social-basics-profile.json           profile.js: effectiveProfile and the two caps
//
// Every case is either on a list of awkward inputs or drawn from a seeded
// generator (mulberry32), so a second run writes the same bytes. Nothing
// reads the clock or Math.random: every `now` is on a list.
//
// How values are spelled, because JSON cannot hold them all:
// - an argument or a key the JS was not given (`undefined`) is a key left out;
// - a time that is NaN is `null`, any other is whole milliseconds since 1970;
// - a string JS cut inside a surrogate pair is written without the lone
//   half, and the row says so (`lone`).
// The Swift suites that read these are ModerationTests, NotificationsTests
// and EffectiveProfileTests.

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

// A row with the keys whose value is undefined left out, in the order given.
const row = (fields) => Object.fromEntries(Object.entries(fields).filter(([, v]) => v !== undefined))

const LONE = /[\ud800-\udbff](?![\udc00-\udfff])|(?<![\ud800-\udbff])[\udc00-\udfff]/g
// The text without half a surrogate pair, and whether it held one.
const withoutLone = (s) => {
  const out = s.replace(LONE, '')
  return [out, out !== s]
}

// Stops when a module exports a name this file does not read, so a new
// function cannot go unported unnoticed.
function readsAll(fail, file, module, read) {
  for (const name of Object.keys(module)) if (!read.includes(name)) fail(`${file} exports ${name}, which social-basics.mjs does not read: add its rows, and its port`)
  for (const name of read) if (!(name in module)) fail(`${file} no longer exports ${name}`)
}

/* ---- moderation ---------------------------------------------------------------- */

const ME = 'did:plc:alexrivera'
const MIRA = 'did:plc:miraokafor'
const M_ENTRY = `at://${MIRA}/${NS}.entry/3kabc`
const M_TRACKER = `at://${MIRA}/${NS}.number/3ktrk`
const M_COMMENT = `at://${MIRA}/${NS}.comment/3kcom`
const M_CHALLENGE = `at://${MIRA}/${NS}.challenge/3kchl`
const M_SPACE_COMMENT = `at://${MIRA}/space/${NS}.group/3kgrp/${MIRA}/${NS}.comment/3kcom`
const LONG_REPLY = 'This is a very long reply that keeps on going well past the length a single line can carry'

// check-moderation's six targets (06 §5.5).
const account = { type: 'account', did: MIRA, handle: 'miraokafor.bsky.social', name: 'Mira Okafor' }
const tracker = { type: 'tracker', did: MIRA, uri: M_TRACKER, collection: `${NS}.number`, handle: 'miraokafor.bsky.social', name: 'Mira Okafor', label: 'Morning run' }
const entry = { type: 'entry', did: MIRA, uri: M_ENTRY, collection: `${NS}.entry`, name: 'Mira Okafor', label: 'Run 8.4 km' }
const reply = { type: 'comment', did: MIRA, uri: M_COMMENT, collection: `${NS}.comment`, name: 'Sam Lee', label: 'Dry at last. Same loop tomorrow?' }
const note = { ...reply, noun: 'note' }
const challenge = { type: 'challenge', did: MIRA, uri: M_CHALLENGE, collection: `${NS}.challenge`, label: 'Autumn kilometres' }

// A handle and a name as people and other apps write them: with the "@",
// with space of every kind around and inside, empty, and with what looks
// like an "@" or like "Someone" and is not.
const HANDLES = [
  'miraokafor.bsky.social', '@miraokafor.bsky.social', 'sam.bsky.social', '@sam.bsky.social', 'a.b', '@', '@@x', '@ x', ' @spaced.test ', '  ', '', '\u00a0@nbsp.test', '\ufeff@bom.test',
  'two  words\n.test', '@\u0301x.test', 'é.test', '\uff20wide.test', '\u200b@zwsp.test', 'x@y', '@\t',
]
const NAMES = [
  'Mira Okafor', 'Sam Lee', 'Ana Ruiz', 'Someone', 'someone', 'Someone ', '\u00a0Someone', 'Some one', 'Someone else', 'Some\u00adone', '@sam.bsky.social', '@', ' @spaced', '\ufeff@bom', '\uff20wide', '\u0301@x',
  '  Mira   Okafor ', 'Ana\u2028Ruiz', 'Tab\tbed\nname', '', ' ', '\u00a0', '\u3000\u2003', '\u200b', '\u0085', '🏃🏽‍♀️', 'e\u0301', 'Zoë “Zed” O’Neil', '0', 'null',
]
const absentOr = (r, list, p = 0.2) => (r.chance(p) ? r.pick([undefined, undefined, null]) : r.pick(list))

// Text for a snippet: words with the marks its tail drops, and gaps of
// every kind of space, two of them not JS space (U+0085, U+200B).
const S_WORDS = ['one', 'two', 'three,', 'four.', 'five;', 'six:', 'seven!', 'eight?', 'nine-', 'a', 'to', 'loop', 'tomorrow?', '-', '...', '?!', '😀', '🏃🏽‍♀️', '𝒳𝒴', 'é', 'e\u0301', '’', '“x”', '…', 'word', 'longerword']
const S_GAPS = [' ', ' ', ' ', ' ', ' ', '  ', '\n', '\t', '\u00a0', '\u3000', '\ufeff', '\u2028', ' \n ', '\u0085', '\u200b', '']
const unitsOf = (s) => s.length
function words(r, units, list = S_WORDS, gaps = S_GAPS) {
  let s = ''
  while (unitsOf(s) < units) s += r.pick(list) + r.pick(gaps)
  return s
}

async function moderationFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const M = await load('src/utils/moderation.js')
  readsAll(fail, 'moderation.js', M, ['REPORT_TYPES', 'whoWords', 'personWords', 'blockWords', 'ownerWords', 'snippet', 'canReportTarget', 'reportSubject', 'reportTitle', 'reportDetail', 'reportFailure', 'FAILURE_WORDS', 'reportDraftKey'])

  // The words beside a Block.
  const block = [{ following: true }, { following: false }, {}].map((args) => ({ ...args, words: M.blockWords(args) }))
  if (M.blockWords() !== M.blockWords({})) fail('moderation.js#blockWords reads no argument and an empty one differently')

  // A person, three ways: whoWords, personWords and ownerWords of { handle, name }.
  const rp = random(101 + seed)
  const people = [
    // 06 §5.5's rows.
    { handle: '@miraokafor.bsky.social' }, { name: 'Mira Okafor' }, {}, null, undefined,
    { name: 'Mira Okafor', handle: 'miraokafor.bsky.social' }, { name: 'Someone', handle: 'sam.bsky.social' }, { name: '@sam.bsky.social' },
    { name: null, handle: null }, { name: '', handle: '' }, { name: ' ', handle: '@' }, { name: 'Someone' }, { name: '@x', handle: '@@x' },
  ]
  for (const handle of HANDLES) people.push({ handle }, { handle, name: 'Mira Okafor' })
  for (const name of NAMES) people.push({ name }, { name, handle: 'sam.bsky.social' })
  while (people.length < 160 * times) people.push(row({ handle: absentOr(rp, HANDLES), name: absentOr(rp, NAMES) }))
  const person = people.map((p) => row({ p, who: M.whoWords(p), person: M.personWords(p), owner: M.ownerWords(p) }))

  // snippet(text, max). Most rows have a small limit, so the cut, the last
  // space before it and the half-way line are all inside a short string.
  const rs = random(102 + seed)
  const pairAt = (units) => `${'y'.repeat(units)}😀zz zz`
  const snippets = [
    // 06 §5.5's rows and check-moderation's.
    ['short one'], ['one two three, four five six seven eight nine ten eleven twelve', 30], ['a'.repeat(68)], ['  a   b  '], [null], [undefined],
    ['one two three four five six seven eight nine ten eleven twelve thirteen', 30], [LONG_REPLY], ['Dry at last. Same loop tomorrow?'],
    // The edges of the count.
    ['x'.repeat(59)], ['x'.repeat(60)], ['x'.repeat(61)], ['😀'.repeat(30)], ['😀'.repeat(31)], [`x${'😀'.repeat(30)}`], [''], ['   '], ['\u00a0\ufeff'],
    // Where the last space is against the half of max: 30 is not past it, 31 is.
    [`${'a'.repeat(30)} ${'b'.repeat(40)}`], [`${'a'.repeat(31)} ${'b'.repeat(40)}`], [`${'a'.repeat(29)} ${'b'.repeat(40)}`], [`${'a'.repeat(58)} ${'b'.repeat(9)}`], [`${'a'.repeat(59)} ${'b'.repeat(9)}`],
    ['aaaa bbbbbbbb', 10], ['aaaaa bbbbbbb', 10], ['aaaaaa bbbbbb', 10], ['aaaaaaaa bbbb', 10], ['aaaaaaaaa bbb', 10], ['a b c d e f g h i j', 10], ['abcdefghij klm', 11], ['abcde fghijklm', 11],
    // What the tail drops, and what it does not.
    ['one, two; three: four! five? six- seven... eight', 20], ['aaaaaaaa, bbbbbbb', 10], ['aaaaaaaa,.;:!?-b', 10], ['aaaaaa -  - bbbbb', 10], ['aaaaaaaa…bbbbbbb', 10], ['aaaaaaaa’ bbbbbbb', 10], ['aaaaaaa\u0085 bbbbbbb', 10],
    ['aaaaaaa\u200b bbbbbbb', 10], [',,,,,,,,,,,,,,,,,,,,', 10], ['. . . . . . . . . . .', 10], ['-----------', 6], ['a.........b', 6],
    // Every kind of space is one space before anything is counted.
    ['a\u00a0\u3000b\n\nc\td\u2028e\ufefff', 8], ['a\u0085b\u200bc d e f g h', 8], ['  lead and trail  ', 12], ['\n\nline\n\nbreaks\n\nhere\n\n', 9],
    // A cut inside a surrogate pair: the JS keeps the first half.
    [pairAt(58)], [pairAt(59)], [pairAt(57)], ['aaaa😀bbbbbb', 6], ['aaaa😀bbbbbb', 7], ['aaa 😀bbbbbb', 6], ['a, 😀bbbbbbb', 5], ['aaaaaaa, 😀bb', 11], ['aaaaaaa 😀😀😀', 10], ['aaaaaaa 😀😀😀', 11], ['🏃🏽‍♀️🏃🏽‍♀️🏃🏽‍♀️', 9], ['🏃🏽‍♀️ 🏃🏽‍♀️ 🏃🏽‍♀️', 10],
    // Limits no caller passes: the JS still answers.
    ['abc def', 0], ['abc def', 1], ['abc def', 2], ['abc def', 3], ['abc def', 6], ['abc def', 7], ['abc def', 8], ['abc def', -1], ['abc def', -2], ['abc def', -3], ['abc def', -4], ['abc def', -7], ['abc def', -8], ['abc def', -100],
    ['', 0], ['', -1], ['a', 0], ['a', -1], ['ab😀', -1], ['ab😀cd', -3], ['a😀bcd', -3], ['a😀bcd', -4], ['😀😀😀', -2], ['😀😀😀', -3], ['a b c d', -1], ['a b c d', -2], ['a, b, c, d', -3],
  ]
  while (snippets.length < 330 * times) {
    const max = rs.chance(0.8) ? rs.int(3, 40) : rs.pick([60, 60, 0, 1, 2, -1, -5])
    const text = words(rs, Math.max(0, max) + rs.int(-3, 14))
    snippets.push(rs.chance(0.1) && max === 60 ? [text] : [text, max])
  }
  const snippet = snippets.map(([text, max]) => {
    const [r, lone] = withoutLone(max === undefined ? M.snippet(text) : M.snippet(text, max))
    return row({ text, max, r, lone: lone || undefined })
  })
  if (!snippet.some((s) => s.lone)) fail('no snippet row cuts inside a surrogate pair')

  // A target and what the sheet makes of it.
  const rt = random(103 + seed)
  const TYPES = ['account', 'tracker', 'entry', 'comment', 'challenge']
  const ODD_TYPES = ['post', '', 'Account', 'ACCOUNT', 'trac\u212aer', 'account ', ' entry', 'comments', 'e\u0301ntry', 'note']
  const DIDS = [MIRA, MIRA, MIRA, MIRA, ME, 'd', '', 'did:web:example.com', 'did:plc:\u212aelvin', 'did:plc:Kelvin']
  const URI_OF = { account: undefined, tracker: M_TRACKER, entry: M_ENTRY, comment: M_COMMENT, challenge: M_CHALLENGE }
  const ODD_URIS = ['https://example.com', '', 'at:/x', 'AT://x', 'at://', 'at://\u0301x', ' at://x', 'at:\u2215\u2215x', M_SPACE_COMMENT, 'at', 'x at://y']
  const COLLS = [`${NS}.number`, `${NS}.entry`, `${NS}.comment`, `${NS}.challenge`, '', 'app.bsky.feed.post']
  const LABELS = [
    'Morning run', 'Run 8.4 km', 'Dry at last. Same loop tomorrow?', 'Autumn kilometres', LONG_REPLY, '', '   ', '  spaced   out \n label ', 'x'.repeat(59), 'x'.repeat(60), 'x'.repeat(61), pairAt(58), pairAt(59),
    `${'word, '.repeat(9)}tail`, '“quoted”', 'Garden log · beds', '0', '🏃🏽‍♀️ 5 km', `${'a'.repeat(31)} ${'b'.repeat(40)}`, `${'a'.repeat(28)}, ${'b'.repeat(40)}`,
  ]
  const TRACKER_NAMES = ['Garden log', '', '  ', ' Old   name ']
  const NOUNS = ['note', 'note', 'Note', 'reply', '', 'note ', 'n\u043ete', 'notes']
  const VIEWERS = [ME, ME, ME, MIRA, null, undefined, '', 'did:plc:other', 'did:plc:Kelvin', 'did:plc:\u212aelvin']

  const targets = [
    // 06 §5.5's rows, check-moderation's: [target, viewer].
    ...[account, tracker, entry, reply, note, challenge].flatMap((t) => [[t, ME], [{ ...t, did: ME }, ME], [t, null], [t], [t, MIRA]]),
    [{ ...entry, uri: undefined }, ME], [{ ...entry, uri: 'https://example.com' }, ME], [{ type: 'post', did: MIRA, uri: M_ENTRY }, ME], [{ type: 'account' }, ME],
    [{ ...entry, collection: undefined }], [{ ...entry, uri: null }],
    [{ type: 'account', did: MIRA, handle: 'miraokafor.bsky.social' }], [{ type: 'account', did: MIRA }], [{ type: 'account', did: MIRA, name: 'Mira Okafor' }],
    [{ ...tracker, label: undefined, trackerName: 'Garden log' }], [{ ...tracker, label: undefined }],
    [{ ...entry, name: undefined, handle: 'miraokafor.bsky.social' }], [{ ...challenge, name: 'Ana Ruiz' }], [{ ...reply, label: LONG_REPLY }],
    [{ type: 'tracker', did: 'd' }], [null], [undefined], [null, ME], [{}], [{ did: MIRA }], [{ type: 'entry' }],
    // An account that has a record's address, and a record in a space.
    [{ ...account, uri: M_ENTRY, collection: `${NS}.entry` }, ME], [{ type: 'comment', did: MIRA, uri: M_SPACE_COMMENT, collection: `${NS}.comment`, label: 'In a group', noun: 'note' }, ME],
    // Only a tracker falls back to trackerName; a label of spaces is still a label.
    [{ ...entry, label: undefined, trackerName: 'Garden log' }], [{ ...tracker, label: '   ', trackerName: 'Garden log' }], [{ ...tracker, label: '', trackerName: '  Garden   log ' }], [{ ...challenge, label: null, trackerName: 'x' }],
    // The title already shows the handle, or does not.
    [{ type: 'account', did: MIRA, handle: '@miraokafor.bsky.social', name: 'Someone' }], [{ type: 'account', did: MIRA, handle: 'sam.bsky.social', name: '@sam.bsky.social' }], [{ type: 'account', did: MIRA, handle: '@', name: 'Mira' }],
    [{ type: 'account', did: MIRA, handle: ' sam.bsky.social ', name: '  ' }],
    // The viewer's own, spelled another way, is someone else's.
    [{ ...account, did: 'did:plc:Kelvin' }, 'did:plc:\u212aelvin'], [{ ...account, did: 'did:plc:Kelvin' }, 'did:plc:Kelvin'], [{ ...account, did: 'did:plc:e\u0301' }, 'did:plc:\u00e9'],
    [{ ...entry, type: 'trac\u212aer' }, ME], [{ ...reply, noun: 'n\u043ete' }, ME], [{ ...entry, uri: 'at://\u0301x' }, ME], [{ ...entry, uri: 'at:\u2215\u2215x' }, ME],
  ]
  while (targets.length < 330 * times) {
    const type = rt.chance(0.85) ? rt.pick(TYPES) : rt.chance(0.2) ? undefined : rt.pick(ODD_TYPES)
    const uri = rt.chance(0.7) ? URI_OF[type] : rt.chance(0.3) ? rt.pick([undefined, null]) : rt.pick([...ODD_URIS, M_ENTRY, M_COMMENT])
    const t = row({
      type,
      did: rt.chance(0.1) ? rt.pick([undefined, null]) : rt.pick(DIDS),
      uri,
      collection: absentOr(rt, COLLS, 0.3),
      handle: absentOr(rt, HANDLES, 0.45),
      name: absentOr(rt, NAMES, 0.35),
      label: absentOr(rt, LABELS, 0.2),
      trackerName: rt.chance(0.25) ? rt.pick(TRACKER_NAMES) : undefined,
      noun: rt.chance(0.3) ? rt.pick(NOUNS) : undefined,
    })
    const viewer = rt.pick(VIEWERS)
    targets.push(viewer === undefined ? [t] : [t, viewer])
  }
  const target = targets.map(([t, ...rest]) => {
    const viewer = rest.length ? rest[0] : undefined
    const can = rest.length ? M.canReportTarget(t, viewer) : M.canReportTarget(t)
    const subject = M.reportSubject(t)
    if ((subject !== null) !== M.canReportTarget(t)) fail('moderation.js#reportSubject no longer follows canReportTarget with no viewer')
    const title = M.reportTitle(t)
    const [detail, lone] = withoutLone(M.reportDetail(t))
    if (withoutLone(title)[1]) fail(`reportTitle cut inside a surrogate pair: ${JSON.stringify(t)}`)
    return row({ t, viewer, can, subject, title, detail, key: M.reportDraftKey(t), lone: lone || undefined })
  })

  // reportFailure(err, { online }): every status and code against each other.
  const failure = []
  for (const online of [undefined, true, false]) {
    for (const status of [undefined, 401, 429, 500, 503, 200, 0, 404, 400]) {
      for (const code of [undefined, 'not_configured', 'not-configured', 'rate_limited', 'rate-limited', 'Not_Configured', '', 'other', 'not_configured ']) {
        const err = row({ status, code })
        const r = online === undefined ? M.reportFailure(err) : M.reportFailure(err, { online })
        failure.push(row({ status, code, online, r }))
      }
    }
  }
  for (const online of [undefined, false]) {
    for (const err of [null, undefined, new TypeError('Failed to fetch')]) {
      const r = online === undefined ? M.reportFailure(err) : M.reportFailure(err, { online })
      if (r !== (online === false ? 'offline' : 'error')) fail('moderation.js#reportFailure reads an error with no status and no code as something else')
    }
  }
  for (const r of new Set(failure.map((f) => f.r))) if (!(r in M.FAILURE_WORDS)) fail(`moderation.js#FAILURE_WORDS has no words for ${r}`)

  return {
    about:
      'moderation.js. types: REPORT_TYPES. failureWords: FAILURE_WORDS, in its own key order. block: blockWords({ following }). person: whoWords(p), personWords(p) and ownerWords(p) of { handle, name } as `who`, `person` and `owner`. snippet: snippet(text, max), `max` left out where the JS was given none. target: for a target `t` and a `viewer`, canReportTarget(t, viewer) as `can`, then reportSubject(t), reportTitle(t), reportDetail(t) and reportDraftKey(t) as `subject`, `title`, `detail` and `key`. failure: reportFailure({ status, code }, { online }). A key left out is an argument or a property the JS was not given. `lone` says the JS text (`r`, `detail`) holds one more UTF-16 unit, the first half of a surrogate pair the cut fell inside, just before the ellipsis, which the row leaves out.',
    types: M.REPORT_TYPES,
    failureWords: M.FAILURE_WORDS,
    block,
    person,
    snippet,
    target,
    failure,
  }
}

/* ---- notifications -------------------------------------------------------------- */

const N_MIRA = 'did:plc:mira'
const N_ALEX = 'did:plc:alex'
const CH = `at://${N_MIRA}/${NS}.challenge/c1`
const N_ENTRY = `at://${N_ALEX}/${NS}.entry/r2`
const N_RUN = `at://${N_ALEX}/${NS}.number/run`

// check-social-models' `at(day, hh, mm)`: a local time in October 2026, as an ISO instant.
const at = (day, h, mi) => new Date(2026, 9, day, h, mi).toISOString()

// check-social-models' ten rows (06 §5.6).
const pinnedRows = () => [
  { id: 1, type: 'challenge_invite', actor_did: N_MIRA, actor_handle: 'mira.test', subject_uri: CH, record: { name: 'Autumn kilometres' }, indexed_at: at(18, 9, 0) },
  { id: 2, type: 'challenge_join', actor_did: N_MIRA, subject_uri: CH, subject_collection: `${NS}.challenge`, indexed_at: at(18, 8, 30) },
  { id: 3, type: 'follow', actor_did: N_MIRA, actor_handle: 'mira.test', indexed_at: at(17, 22, 0) },
  { id: 4, type: 'like', actor_did: N_MIRA, actor_handle: 'mira.test', subject_uri: N_ENTRY, indexed_at: at(17, 21, 0) },
  { id: 5, type: 'comment', actor_did: N_MIRA, actor_handle: 'mira.test', subject_uri: N_ENTRY, subject_collection: `${NS}.entry`, record: { text: 'Dry at last' }, created_at: at(15, 10, 0) },
  { id: 6, type: 'referral', actor_did: 'did:plc:sam', indexed_at: at(15, 9, 0) },
  { id: 7, type: 'mystery', actor_handle: 'sam.test', subject_uri: N_RUN, subject_collection: `${NS}.number`, indexed_at: at(12, 9, 0) },
  { id: 8, type: 'like', actor_handle: 'sam.test', indexed_at: at(12, 8, 0) },
  { id: 9, type: 'challenge_invite', record: {} },
  { id: 10, type: 'follow', indexed_at: at(18, 7, 0) },
]

// The timestamps JSDate.parse reads (01 §3.6): a date, or a date and a time
// with a T or a space between, with or without an offset.
const ISO_STAMP = /^\d{4}-\d{2}-\d{2}(?:[Tt ]\d{2}:\d{2}(?::\d{2}(?:\.\d+)?)?(?:[Zz]|[+-]\d{2}(?::?\d{2})?)?)?$/
// What is no time at all. Each must be NaN to V8 too (a bare "0" or "2026"
// is a year to its older parser, so none of those is here).
const BROKEN_STAMPS = ['garbage', 'nope', ' ', 'Invalid Date', '2026-13-01T00:00:00Z', '2026-10-18T25:00:00Z', ' 2026-10-18T08:00:00Z', '2026-10-18T08:00:00Z ', '2026-10-18T08', 'T08:00:00Z', '18/10/2026', 'null', 'undefined', '2026-10-18Tnoon', 'yesterday']

const two = (n) => String(n).padStart(2, '0')
// An instant written the ways a row can hold it.
function stampOf(r, ms) {
  const d = new Date(ms)
  const iso = d.toISOString()
  switch (r.int(0, 9)) {
    case 0: case 1: case 2:
      return iso
    case 3: case 4:
      // PostgREST's timestamptz: microseconds and "+00:00".
      return `${iso.slice(0, 23)}${r.int(0, 999).toString().padStart(3, '0')}+00:00`
    case 5:
      return `${iso.slice(0, 19)}+00:00`
    case 6: {
      // The same instant on another meridian.
      const minutes = r.pick([330, -480, 60, -210, 765])
      const shifted = new Date(ms + minutes * 60000).toISOString().slice(0, 23)
      const abs = Math.abs(minutes)
      return `${shifted}${minutes < 0 ? '-' : '+'}${two(Math.floor(abs / 60))}:${two(abs % 60)}`
    }
    case 7:
      // No offset: local time.
      return `${d.getFullYear()}-${two(d.getMonth() + 1)}-${two(d.getDate())}T${two(d.getHours())}:${two(d.getMinutes())}:${two(d.getSeconds())}`
    case 8:
      // A date alone: midnight UTC.
      return iso.slice(0, 10)
    default:
      return `${iso.slice(0, 19).replace('T', ' ')}+00`
  }
}

const N_TYPES = ['challenge_invite', 'challenge_join', 'follow', 'like', 'comment', 'referral']
const N_ODD_TYPES = ['mystery', '', 'Follow', 'LIKE', 'li\u212ae', 'follow ', ' like', 'challenge-invite', 'reply']
const N_HANDLES = ['mira.test', 'mira.test', 'sam.test', 'a', '@already.at', 'é.test', ' spaced ', '']
const N_DIDS = [N_MIRA, N_MIRA, 'did:plc:sam', 'did:s', '']
const N_URIS = [CH, N_ENTRY, N_RUN, 'u', `at://x/${NS}.entry/1`, 'at://x/y/1', '']
const N_COLLS = [`${NS}.challenge`, `${NS}.entry`, `${NS}.number`, `${NS}.comment`, '', `to.atpota.trac\u212aer.entry`, `to.atpota.trac\u212aer.challenge`, `${NS}.Entry`, `${NS}.entry `, 'entry']
// `record` is a jsonb column: an object when the consumer wrote it, and
// here anything JSON can be, with a name and a text of every kind.
const N_RECORDS = [
  {}, { name: 'Autumn kilometres' }, { name: 'Read every day' }, { name: '' }, { name: ' ' }, { name: 0 }, { name: 5 }, { name: 12.5 }, { name: 1e21 }, { name: 123456789012345680000 }, { name: 0.1 }, { name: -3 }, { name: null }, { name: true }, { name: false },
  { name: ['a', ['b', null], 'c'] }, { name: [] }, { name: [null] }, { name: { a: 1 } }, { name: {} }, { name: '“quoted”' }, { name: 'null' }, { name: '0' },
  { text: 'Dry at last' }, { text: '' }, { text: '  spaced  ' }, { text: 0 }, { text: 7 }, { text: 'line\nbreak' }, { text: null }, { text: false }, { text: true }, { text: ['x', 'y'] }, { text: { a: 1 } }, { text: '🏃🏽‍♀️' },
  { name: 'N', text: 'T' }, { $type: `${NS}.challenge`, name: 'Typed', createdAt: '2026-10-01T11:00:00.000Z' }, { Name: 'wrong case', Text: 'wrong case' },
  'abc', '', ['x'], [], 7, 0, true, false,
]

async function notificationsFixture(load, fail, more = ONCE, { groupsOnly = false } = {}) {
  const { times, seed } = more
  const N = await load('src/utils/notifications.js')
  readsAll(fail, 'notifications.js', N, ['TYPE_WORD', 'notificationTime', 'textFor', 'targetFor', 'clockFor', 'groupByDay'])
  for (const s of BROKEN_STAMPS) if (!Number.isNaN(Date.parse(s))) fail(`${JSON.stringify(s)} is a time to V8: it is no broken stamp`)
  const checked = (s) => {
    if (typeof s === 'string' && s && !Number.isNaN(Date.parse(s)) && !ISO_STAMP.test(s)) fail(`${JSON.stringify(s)} is a time only V8's older parser reads, which JSDate.parse does not take`)
    return s
  }
  const time = (n) => {
    checked(n?.indexed_at || n?.created_at)
    const t = N.notificationTime(n)
    return Number.isNaN(t) ? null : t
  }

  // One row at a time: notificationTime, textFor, targetFor and clockFor.
  const r = random(111 + seed)
  const from = Date.parse('2026-10-01T00:00:00Z')
  const instant = () => (r.chance(0.85) ? from + r.int(0, 20 * 86400000) : r.pick([Date.parse('2026-03-29T00:59:59.999Z'), Date.parse('2026-03-29T01:00:00Z'), Date.parse('2026-10-25T00:30:00Z'), Date.parse('2026-10-25T01:30:00Z'), Date.parse('2025-12-31T23:59:59Z'), Date.parse('2027-01-01T00:00:00Z'), 1, -1000, 86399999, Date.parse('2001-09-09T01:46:40Z')]))
  const stamp = () => (r.chance(0.1) ? r.pick(BROKEN_STAMPS) : stampOf(r, instant()))
  const rows = [
    ...pinnedRows(),
    // 06 §5.6's loose rows.
    null, undefined, {}, { type: 'comment' }, { type: 'referral', actor_handle: 'a' }, { indexed_at: 'garbage' },
    { type: 'comment', subject_uri: `at://x/${NS}.entry/1` }, { type: 'comment', subject_uri: 'at://x/y/1', subject_collection: `${NS}.entry` }, { type: 'challenge_join', subject_uri: 'u' }, { type: 'referral', actor_did: 'did:s' },
    // Which of the two times is read: indexed_at when it is there at all, even broken.
    { indexed_at: at(18, 9, 0), created_at: at(15, 10, 0) }, { indexed_at: '', created_at: at(15, 10, 0) }, { indexed_at: null, created_at: at(15, 10, 0) }, { indexed_at: 'garbage', created_at: at(15, 10, 0) },
    { indexed_at: '', created_at: '' }, { indexed_at: null, created_at: null }, { created_at: 'nope' }, { indexed_at: ' ' },
    // The epoch is no time: 0 is falsy.
    { indexed_at: '1970-01-01T00:00:00.000Z' }, { indexed_at: '1970-01-01T00:00:00.001Z' }, { indexed_at: '1969-12-31T23:59:59.000Z' }, { indexed_at: '1970-01-01T01:00:00+01:00' }, { indexed_at: '1970-01-01' },
    // The forms a timestamp comes in.
    { indexed_at: '2026-10-18T08:00:00.123456+00:00' }, { indexed_at: '2026-10-18T08:00:00+00:00' }, { indexed_at: '2026-10-18 08:00:00+00' }, { indexed_at: '2026-10-18T08:00:00' }, { indexed_at: '2026-10-18' },
    { indexed_at: '2026-10-18T23:30:00-05:00' }, { indexed_at: '2026-10-18T08:00:00.5Z' }, { indexed_at: '2026-10-18t08:00:00z' }, { indexed_at: '2026-10-18T24:00:00Z' }, { indexed_at: '2026-03-29T01:30:00' }, { indexed_at: '2026-10-25T01:30:00' },
    { indexed_at: '0999-06-01T12:00:00Z' }, { indexed_at: '9999-12-31T23:59:59.999Z' },
    // A follow or a referral leads to a person, whatever else the row holds.
    { type: 'follow', actor_did: N_MIRA, actor_handle: '', subject_uri: CH }, { type: 'follow', actor_did: '', actor_handle: 'mira.test', subject_uri: CH }, { type: 'referral', actor_did: null, subject_uri: N_ENTRY, subject_collection: `${NS}.entry` },
    // The subject decides only after the type.
    { type: 'like', subject_uri: CH, subject_collection: `${NS}.challenge` }, { type: 'challenge_invite', subject_uri: N_ENTRY, subject_collection: `${NS}.entry` }, { type: 'comment', subject_uri: CH, subject_collection: `${NS}.challenge` },
    { type: 'comment', subject_uri: N_ENTRY, subject_collection: `to.atpota.trac\u212aer.entry` }, { type: 'li\u212ae', subject_uri: N_ENTRY }, { type: 'mystery', subject_uri: '' , subject_collection: `${NS}.entry` }, { type: 'like', subject_uri: null },
  ]
  for (const record of N_RECORDS) rows.push({ type: 'challenge_invite', actor_handle: 'mira.test', record }, { type: 'comment', record })
  while (rows.length < 330 * times) {
    rows.push(row({
      id: r.chance(0.8) ? rows.length + 1 : r.pick([undefined, 'row-7', null, 12.5]),
      key: r.chance(0.1) ? `k${rows.length}` : undefined,
      type: r.chance(0.8) ? r.pick(N_TYPES) : absentOr(r, N_ODD_TYPES, 0.3),
      actor_did: absentOr(r, N_DIDS, 0.25),
      actor_handle: absentOr(r, N_HANDLES, 0.3),
      subject_uri: absentOr(r, N_URIS, 0.3),
      subject_collection: absentOr(r, N_COLLS, 0.4),
      record: r.chance(0.5) ? r.pick([...N_RECORDS, null]) : undefined,
      indexed_at: r.chance(0.75) ? stamp() : r.pick([undefined, null, '']),
      created_at: r.chance(0.4) ? stamp() : r.pick([undefined, undefined, null, '']),
    }))
  }
  const one = rows.map((n) => row({ n, t: time(n), text: N.textFor(n), target: N.targetFor(n), clock: N.clockFor(n) }))

  // groupByDay(items, now). A list is short, so a day's rows and their order can be read.
  const rg = random(112 + seed)
  const stampNear = (now) => {
    if (rg.chance(0.12)) return rg.pick(['', null, undefined, ...BROKEN_STAMPS.slice(0, 4)])
    // Today, yesterday and the days around them, and now and then a far day.
    const ms = rg.chance(0.9) ? now + rg.int(-4 * 86400000, 86400000) : now + rg.int(-400, 40) * 86400000
    return stampOf(rg, ms)
  }
  const lists = [
    // 06 §5.6's two.
    [new Date(2026, 9, 18, 20, 12), pinnedRows()],
    [new Date(2026, 9, 18, 20, 12), [{ indexed_at: at(18, 9, 0) }, { indexed_at: at(16, 9, 0) }, {}, { created_at: 'nope' }, { indexed_at: at(17, 23, 30) }]],
    [new Date(2026, 9, 18, 20, 12), []],
    [new Date(2026, 9, 18, 20, 12), [{}, { indexed_at: '' }, { indexed_at: 'garbage' }, { indexed_at: '1970-01-01T00:00:00.000Z' }]],
    // The first minutes of a day, and the day the clocks change: yesterday is the day before, not 24 hours back.
    [new Date(2026, 9, 25, 0, 30), [{ indexed_at: '2026-10-24T23:10:00.000Z' }, { indexed_at: '2026-10-24T22:59:59.999Z' }, { indexed_at: '2026-10-23T23:00:00.000Z' }, { indexed_at: '2026-10-23T22:59:59.000Z' }]],
    [new Date(2026, 9, 25, 23, 59), [{ indexed_at: '2026-10-25T00:30:00.000Z' }, { indexed_at: '2026-10-25T01:30:00.000Z' }, { indexed_at: '2026-10-24T23:00:00.000Z' }, { indexed_at: '2026-10-24T22:59:00.000Z' }, { indexed_at: '2026-10-26T00:00:00.000Z' }]],
    [new Date(2026, 2, 29, 12, 0), [{ indexed_at: '2026-03-29T00:59:59.000Z' }, { indexed_at: '2026-03-29T01:00:00.000Z' }, { indexed_at: '2026-03-28T23:59:59.000Z' }, { indexed_at: '2026-03-27T12:00:00.000Z' }]],
    [new Date(2026, 2, 30, 0, 30), [{ indexed_at: '2026-03-29T22:59:00.000Z' }, { indexed_at: '2026-03-29T23:00:00.000Z' }, { indexed_at: '2026-03-28T12:00:00.000Z' }]],
    [new Date(2026, 0, 1, 0, 5), [{ indexed_at: '2025-12-31T23:59:00.000Z' }, { indexed_at: '2026-01-01T00:01:00.000Z' }, { indexed_at: '2025-12-30T10:00:00.000Z' }, { created_at: '2025-01-01T00:00:00.000Z' }]],
    [new Date(2026, 2, 1, 9, 0), [{ indexed_at: '2026-02-28T09:00:00.000Z' }, { indexed_at: '2026-02-27T09:00:00.000Z' }, { indexed_at: '2026-03-01T08:00:00.000Z' }]],
    [new Date(2024, 2, 1, 9, 0), [{ indexed_at: '2024-02-29T09:00:00.000Z' }, { indexed_at: '2024-02-28T09:00:00.000Z' }]],
    // A row from after now, a year that is not four digits, and one day held many times.
    [new Date(2026, 9, 18, 20, 12), [{ indexed_at: at(19, 9, 0) }, { indexed_at: at(18, 23, 59) }, { indexed_at: '2027-10-18T09:00:00.000Z' }, { indexed_at: '2025-10-18T09:00:00.000Z' }]],
    [new Date(2026, 9, 18, 20, 12), [{ indexed_at: '0999-06-01T12:00:00Z' }, { indexed_at: at(18, 9, 0) }, { indexed_at: '9999-12-31T12:00:00.000Z' }, { indexed_at: '1600-01-01T12:00:00.000Z' }]],
    [new Date(2026, 9, 18, 20, 12), [{ id: 'a', indexed_at: at(17, 9, 0) }, { id: 'b', indexed_at: at(18, 9, 0) }, { id: 'c', indexed_at: at(17, 10, 0) }, { id: 'd' }, { id: 'e', indexed_at: at(18, 8, 0) }, { id: 'f', created_at: 'x' }, { id: 'g', indexed_at: at(17, 8, 0) }]],
  ]
  const NOWS = [new Date(2026, 9, 18, 20, 12), new Date(2026, 9, 18, 0, 0), new Date(2026, 9, 25, 1, 30), new Date(2026, 2, 29, 2, 30), new Date(2026, 11, 31, 23, 59), new Date(2026, 6, 1, 12, 0), new Date(2026, 9, 26, 0, 10)]
  while (lists.length < (groupsOnly ? 30 : 48) * times) {
    const now = rg.pick(NOWS)
    const items = Array.from({ length: rg.int(0, 9) }, (_, i) => row({ id: i + 1, indexed_at: stampNear(now.getTime()), created_at: rg.chance(0.2) ? stampNear(now.getTime()) : undefined }))
    lists.push([now, items])
  }
  // Days from before the Gregorian calendar was adopted (15 October 1582). A JS date counts them in
  // that calendar all the same, the ten days the change skipped among them, and so do their words.
  const noon = (day) => ({ indexed_at: `${day}T12:00:00Z` })
  lists.push(
    [new Date(2026, 9, 18, 20, 12), ['1000-01-01', '1100-03-01', '1200-02-29', '1500-03-01', '1582-10-04', '1582-10-05', '1582-10-14', '1582-10-15', '1582-10-16', '1700-03-01'].map(noon)],
    // Years before 1000 write a shorter key, which sorts as text and cannot be read back.
    [new Date(2026, 9, 18, 20, 12), ['0001-01-01', '1000-01-01', '0010-01-01', '0999-12-31', '0100-01-01', '0000-06-01', '9999-12-31', '0099-12-31'].map(noon)],
  )
  const ro = random(113 + seed)
  const first = Date.parse('1000-01-01T12:00:00Z')
  const change = Date.parse('1582-10-15T00:00:00Z')
  for (let i = 0; i < 6 * times; i++) {
    const day = () => (ro.chance(0.3) ? change + ro.int(-40, 40) * 86400000 + ro.int(0, 86399999) : first + ro.int(0, 250000) * 86400000 + ro.int(0, 86399999))
    lists.push([ro.pick(NOWS), Array.from({ length: ro.int(1, 6) }, (_, n) => ({ id: n + 1, indexed_at: stampOf(ro, day()) }))])
  }
  const groups = lists.map(([now, items]) => {
    for (const n of items) checked(n?.indexed_at || n?.created_at)
    const days = N.groupByDay(items, now)
    if (days.reduce((sum, d) => sum + d.rows.length, 0) !== items.length) fail('notifications.js#groupByDay lost a row')
    return {
      now: now.getTime(),
      items,
      days: days.map((d) => ({ key: d.key, label: d.label, today: d.today, count: d.count, countText: d.countText, rows: d.rows.map((line) => ({ i: items.indexOf(line.n), at: line.at ? line.at.getTime() : null })) })),
    }
  })
  if (N.groupByDay(null, new Date(2026, 9, 18)).length !== 0 || N.groupByDay(undefined, new Date(2026, 9, 18)).length !== 0) fail('notifications.js#groupByDay no longer reads no list as an empty one')

  const locale = Intl.DateTimeFormat().resolvedOptions().locale.replace('-', '_')
  if (groupsOnly) {
    return {
      about: 'notifications.js#groupByDay(items, now) in another locale: the words of a day older than yesterday are the locale\'s. As `groups` in js-social-basics-notifications.json.',
      locale,
      groups,
    }
  }
  return {
    about:
      'notifications.js, in the zone the tool built it in (Europe/London). typeWord: TYPE_WORD, in its own key order. rows: for a row `n` (a trackerapp_notifications row, or null), notificationTime(n) as `t` (whole milliseconds, 0 when the row has no time, null for NaN), textFor(n), targetFor(n) and clockFor(n) as `text`, `target` and `clock`. groups: groupByDay(items, now), `now` in milliseconds; a day\'s `rows` name each row by its place in `items` (`i`) with its time (`at`, null where it has none). `locale` is the locale the older days\' words are in. A key left out is a column the row does not have. Every timestamp is one JSDate.parse reads (01 §3.6) or one V8 calls NaN.',
    locale,
    typeWord: N.TYPE_WORD,
    rows: one,
    groups,
  }
}

/* ---- the effective profile ------------------------------------------------------- */

const BLOB = { $type: 'blob', ref: { $link: 'bafkreihdwdcefgh4dqkjv67uzcmw7ojee6xedzdetojuzjevtenxquvyku' }, mimeType: 'image/jpeg', size: 4821 }
const BANNER = { $type: 'blob', ref: { $link: 'bafkreigh2akiscaildcqabsyg3dfr6chu3fgpregiymsck7e7aqa4s52zy' }, mimeType: 'image/png', size: 90210 }

const isObject = (v) => v !== null && typeof v === 'object' && !Array.isArray(v)
// A profile record as a typed lens holds it (01 §4.3): a name or a bio that
// is not a string, and an avatar or a banner that is not an object, read as
// missing. Every other key is as it was.
function asLensReads(value) {
  if (!isObject(value)) return value
  const out = { ...value }
  for (const key of ['displayName', 'description']) if (key in out && typeof out[key] !== 'string') delete out[key]
  for (const key of ['avatar', 'banner']) if (key in out && !isObject(out[key])) delete out[key]
  return out
}

async function profileFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const P = await load('src/utils/profile.js')
  readsAll(fail, 'profile.js', P, ['DISPLAY_NAME_MAX', 'BIO_MAX', 'effectiveProfile'])

  const r = random(121 + seed)
  const V_NAMES = ['Alex R', 'Alex R', '', ' ', '  Alex  ', 'Zoë “Zed” O’Neil', '🏃🏽‍♀️', '0', 'false', null]
  const V_BIOS = ['Runs slowly.', 'Runs slowly.', '', ' ', 'Two\nlines', '0', null]
  // What a record can hold where a string or a blob belongs.
  const JUNK_TEXT = [5, 0, 12.5, true, false, ['x'], [], { a: 1 }, {}]
  const JUNK_BLOB = ['bafkrei', '', 5, 0, true, false, ['x'], []]
  const BLOBS = [BLOB, BLOB, BANNER, {}, { ref: 'bafkrei' }, null]
  const S_HANDLES = ['alex.test', 'alex.test', 'alexrivera.bsky.social', '', null]
  const S_NAMES = ['Alex Rivera', 'Alex Rivera', '', ' ', null]
  const S_AVATARS = ['https://x/me.jpg', 'https://cdn.bsky.app/img/avatar/plain/did:plc:alex/bafkrei@jpeg', '', null]
  const S_BIOS = ['Runner, lifter, slow gardener.', '', null]

  const custom = { displayName: 'Alex R', description: 'Runs slowly.' }
  const session = { handle: 'alex.test', displayName: 'Alex Rivera', avatar: 'https://x/me.jpg' }
  const cases = [
    // 06 §5.19's rows: [value, session].
    [custom, session], [null, session], [null, { handle: 'alex.test' }], [{}, session],
    // No session, or none of it.
    [custom], [custom, null], [custom, {}], [undefined, undefined], [null, null], [undefined, session], [{}, {}], [null, { displayName: 'Alex Rivera' }], [null, { handle: '', displayName: '' }],
    // Each field falls back on its own.
    [{ displayName: 'Alex R' }, { ...session, description: 'Runner, lifter, slow gardener.' }], [{ description: 'Runs slowly.' }, { ...session, description: 'Runner, lifter, slow gardener.' }],
    [{ displayName: '', description: '' }, { ...session, description: 'Runner, lifter, slow gardener.' }], [{ displayName: ' ', description: ' ' }, session], [{ displayName: null, description: null }, session],
    [{ displayName: '' }, { handle: 'alex.test', displayName: '' }], [{ displayName: '' }, { handle: '', displayName: '' }],
    // Any key makes it the account's own profile.
    [{ $type: `${NS}.profile` }, session], [{ createdAt: '2026-09-01T08:00:00.000Z' }, session], [{ unknown: null }, session], [{ displayName: '' }, session],
    // The blobs, and the Bluesky picture beside them.
    [{ ...custom, avatar: BLOB, banner: BANNER }, session], [{ avatar: BLOB }, { handle: 'alex.test' }], [{ banner: BANNER }, { ...session, avatar: '' }], [{ avatar: {} }, session], [{ avatar: null, banner: null }, session],
    [{ $type: `${NS}.profile`, displayName: 'Alex R', description: 'Runs slowly.', avatar: BLOB, banner: BANNER, createdAt: '2026-09-01T08:00:00.000Z', updatedAt: '2026-10-01T08:00:00.000Z' }, { ...session, description: 'Runner, lifter, slow gardener.' }],
  ]
  for (const junk of JUNK_TEXT) cases.push([{ displayName: junk }, session], [{ description: junk }, { ...session, description: 'Runner, lifter, slow gardener.' }])
  for (const junk of JUNK_BLOB) cases.push([{ avatar: junk }, session], [{ banner: junk, displayName: 'Alex R' }, session])
  while (cases.length < 260 * times) {
    const value = r.chance(0.15)
      ? r.pick([undefined, null, {}])
      : row({
          $type: r.chance(0.5) ? `${NS}.profile` : undefined,
          displayName: r.chance(0.7) ? (r.chance(0.08) ? r.pick(JUNK_TEXT) : r.pick(V_NAMES)) : undefined,
          description: r.chance(0.6) ? (r.chance(0.08) ? r.pick(JUNK_TEXT) : r.pick(V_BIOS)) : undefined,
          avatar: r.chance(0.5) ? (r.chance(0.12) ? r.pick(JUNK_BLOB) : r.pick(BLOBS)) : undefined,
          banner: r.chance(0.3) ? (r.chance(0.12) ? r.pick(JUNK_BLOB) : r.pick(BLOBS)) : undefined,
          createdAt: r.chance(0.3) ? '2026-09-01T08:00:00.000Z' : undefined,
        })
    const sess = r.chance(0.12)
      ? r.pick([undefined, null, {}])
      : row({ handle: absentOr(r, S_HANDLES, 0.1), displayName: absentOr(r, S_NAMES, 0.25), avatar: absentOr(r, S_AVATARS, 0.3), description: absentOr(r, S_BIOS, 0.5) })
    cases.push(sess === undefined ? [value] : [value, sess])
  }
  const rows = cases.map(([value, ...rest]) => {
    const sess = rest.length ? rest[0] : undefined
    const js = P.effectiveProfile(value, sess)
    // The same call for the record as a lens reads it. Whether the account
    // has a profile of its own is asked of the record as it is.
    const r = { ...P.effectiveProfile(asLensReads(value), sess), hasCustom: js.hasCustom }
    const coerced = JSON.stringify(r) !== JSON.stringify(js)
    return row({ value, session: sess, r, coerced: coerced || undefined, js: coerced ? js : undefined })
  })
  if (!rows.some((x) => x.coerced)) fail('no profile row holds a field of the wrong kind')

  return {
    about:
      'profile.js. limits: DISPLAY_NAME_MAX and BIO_MAX. rows: effectiveProfile(value, session) as `r`, `value` being the profile record\'s value and `session` the Bluesky side ({ handle, displayName, avatar, description }); a key left out is an argument or a property the JS was not given. A row marked `coerced` has a record whose name or bio is not a string, or whose avatar or banner is not an object: `js` is what the JS answered (it hands the value on as it is), and `r` is its answer for the record as a typed lens reads it, with that field missing, which is what EffectiveProfile.resolve answers (06 §2.13); `hasCustom` is the same in both.',
    limits: { displayNameMax: P.DISPLAY_NAME_MAX, bioMax: P.BIO_MAX },
    rows,
  }
}

/* ---- registration -------------------------------------------------------------------- */

const FIXTURES = {
  'js-social-basics-moderation': { run: (load, fail, more) => moderationFixture(load, fail, more) },
  'js-social-basics-notifications': { run: (load, fail, more) => notificationsFixture(load, fail, more) },
  'js-social-basics-notifications-gb': { run: (load, fail, more) => notificationsFixture(load, fail, more, { groupsOnly: true }), locale: 'en_GB' },
  'js-social-basics-profile': { run: (load, fail, more) => profileFixture(load, fail, more) },
}

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, { run, locale = 'en_US' }] of Object.entries(FIXTURES)) fixture(name, () => run(load, fail), { zone: LONDON, locale, depth: 2 })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws from seeds moved on by `seed`. Nothing here writes a file.
 * A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs the three Swift suites with
 * TRACKERKIT_SOCIAL_BASICS_FIXTURES naming that folder
 * (JSSocialBasicsFixture.swift):
 *
 *   for (const name of names) fs.writeFileSync(`${dir}/${name}.json`, JSON.stringify(await build(name, { load, fail, times: 20, seed: 1000 })))
 *
 * Run it with TZ=Europe/London, and LC_ALL=en_GB.UTF-8 for the file whose
 * `locale` says so, as the tool runs this module. `load` is import() of a
 * path from the repo root and `fail` throws.
 */
export const names = Object.keys(FIXTURES)
export const localeOf = (name) => FIXTURES[name].locale || 'en_US'
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name].run(load, fail, { times, seed })
}
