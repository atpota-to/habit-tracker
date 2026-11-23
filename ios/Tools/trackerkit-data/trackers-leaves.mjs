// F-leaves (05 §4.2 step 1, §5.15, §5.17; unit 2e): what the web's own code
// answers for the modules of 05 that lean on nothing else in 05, so their
// Swift ports are checked against the JS row by row.
//
//   js-leaves-connection.json              connection.js: every export, in Europe/London
//   js-leaves-connection-los-angeles.json  connection.js's local days again, eight hours behind UTC
//   js-leaves-trackers.json                trackers.js and folders.js: every export
//   js-leaves-quicklog.json                quicklog.js: every export
//   js-leaves-entries.json                 guardrails.js and entryActions.js: every export
//   js-leaves-people.json                  youNotifications.js and firstRunProfile.js (the pure half), isEmojiGlyph
//   js-leaves-landing-london.json          landingSample.js: landingMoment, and buildLandingWeek by its digest
//   js-leaves-landing-los-angeles.json     the same, eight hours behind UTC
//
// Every case is either on a list of awkward inputs or drawn from a seeded
// generator (mulberry32), so a second run writes the same bytes. Nothing
// reads the clock or Math.random: every `now` is on a list.
//
// How values are spelled, because JSON cannot hold them all:
// - an argument or a key the JS was not given (`undefined`) is a key left out;
// - an answer that is `undefined` is `undef: true`, so `null` can be told from it;
// - a moment is whole milliseconds since 1970;
// - a string JS cut inside a surrogate pair is written without the lone
//   half, and the row says so (`lone`).
// The Swift suites that read these are ConnectionTests, BoardGroupsTests,
// FolderMembersTests, QuickLogTests, EntryGuardrailsTests, EntryActionsTests,
// YouNotificationsTests, FirstRunProfileTests, EmojiSearchTests and
// LandingTests (JSLeavesFixture.swift).

import { createHash } from 'node:crypto'

const NS = 'to.atpota.tracker'
const DID = 'did:plc:test'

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
  for (const name of Object.keys(module)) if (!read.includes(name)) fail(`${file} exports ${name}, which trackers-leaves.mjs does not read: add its rows, and its port`)
  for (const name of read) if (!(name in module)) fail(`${file} no longer exports ${name}`)
}

const isPlain = (v) => v !== null && typeof v === 'object' && !Array.isArray(v)
// Whether a value is one JSON holds: no function, no class instance.
const jsonable = (v) => {
  if (v === null || ['string', 'boolean'].includes(typeof v)) return true
  if (typeof v === 'number') return Number.isFinite(v)
  if (Array.isArray(v)) return v.every(jsonable)
  if (isPlain(v)) return Object.getPrototypeOf(v) === Object.prototype && Object.values(v).every(jsonable)
  return false
}
// An answer that may be `undefined`: `{ r }`, or `{ undef: true }`.
const answer = (v) => (v === undefined ? { undef: true } : { r: v })

const absentOr = (r, list, p = 0.2) => (r.chance(p) ? r.pick([undefined, undefined, null]) : r.pick(list))

/* ---- timestamps ---------------------------------------------------------------- */

// The timestamps JSDate.parse reads (01 §3.6): a date, or a date and a time
// with a T or a space between, with or without an offset.
const ISO_STAMP = /^\d{4}-\d{2}-\d{2}(?:[Tt ]\d{2}:\d{2}(?::\d{2}(?:\.\d+)?)?(?:[Zz]|[+-]\d{2}(?::?\d{2})?)?)?$/
// What is no time at all. Each must be NaN to V8 too.
const BROKEN_STAMPS = ['garbage', 'nope', ' ', 'Invalid Date', '2026-13-01T00:00:00Z', '2026-10-18T25:00:00Z', ' 2026-10-18T08:00:00Z', '2026-10-18T08:00:00Z ', '2026-10-18T08', 'T08:00:00Z', '18/10/2026', 'null', 'undefined', '2026-10-18Tnoon', 'yesterday']
// What V8's older parser reads and JSDate.parse does not (01 §3.6): the
// port has no day for these, and each row says so (`v8`).
const V8_ONLY_STAMPS = ['May 1, 2024', '2024/05/01', 'Wed, 01 May 2024 10:00:00 GMT', '1 May 2024 10:00 UTC', '2024', '2024-05', '2024-05-01 10:00:00 +0000', '2024-5-1', 'Mon May 06 2024 12:00:00 GMT+0100']

const two = (n) => String(n).padStart(2, '0')
// An instant written the ways a record can hold it.
function stampOf(r, ms) {
  const d = new Date(ms)
  const iso = d.toISOString()
  switch (r.int(0, 9)) {
    case 0: case 1: case 2: case 3:
      return iso
    case 4:
      // Microseconds and "+00:00", as Postgres and Python print.
      return `${iso.slice(0, 23)}${r.int(0, 999).toString().padStart(3, '0')}+00:00`
    case 5:
      return `${iso.slice(0, 19)}+0000`
    case 6: {
      // The same instant on another meridian.
      const minutes = r.pick([330, -480, 60, -210, 765, -720])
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

// Stops on a string only V8's older parser reads: JSDate.parse would give
// no date where the JS gives one, and the row would be wrong on purpose.
function stampGuard(fail) {
  for (const s of BROKEN_STAMPS) if (!Number.isNaN(Date.parse(s))) fail(`${JSON.stringify(s)} is a time to V8: it is no broken stamp`)
  for (const s of V8_ONLY_STAMPS) if (Number.isNaN(Date.parse(s)) || ISO_STAMP.test(s)) fail(`${JSON.stringify(s)} is not a time only V8's older parser reads`)
  // Whether the string is one both sides read, or neither does.
  return (s) => {
    if (typeof s !== 'string' || !s || Number.isNaN(Date.parse(s)) || ISO_STAMP.test(s)) return false
    if (V8_ONLY_STAMPS.includes(s)) return true
    return fail(`${JSON.stringify(s)} is a time only V8's older parser reads, which JSDate.parse does not take`)
  }
}

/* ---- connection.js -------------------------------------------------------------- */

const POST = 'app.bsky.feed.post'
const PLAY = 'fm.teal.alpha.feed.play'

// What JSON itself holds of `o[k]`: an object's own key, a list's item or
// length, a string's length. The JS reads a property, so it also finds what
// a value inherits; the port finds only these (05 open question 7).
function ownMember(o, k) {
  if (o == null) return undefined
  if (Array.isArray(o)) return k === 'length' ? o.length : /^(0|[1-9]\d*)$/.test(k) && Number(k) < o.length ? o[Number(k)] : undefined
  if (typeof o === 'string') return k === 'length' ? o.length : undefined
  if (typeof o === 'object') return Object.prototype.hasOwnProperty.call(o, k) ? o[k] : undefined
  return undefined
}
const ownByPath = (obj, path) => (!path ? undefined : String(path).split('.').reduce((o, k) => ownMember(o, k), obj))
// Whether the JS's answer for a path is the one the value holds itself.
const readsOwn = (getByPath, obj, path) => {
  const js = getByPath(obj, path)
  const own = ownByPath(obj, path)
  return js === undefined ? own === undefined : jsonable(js) && JSON.stringify(js) === JSON.stringify(own)
}

// A Bluesky post and a teal.fm play, in the key order their apps write.
const samplePost = {
  $type: POST,
  text: 'Dry at last. Same loop tomorrow? A long line of text that runs well past forty characters 😀 and on',
  langs: ['en', 'fr'],
  facets: [{ index: { byteStart: 0, byteEnd: 3 }, features: [{ $type: 'app.bsky.richtext.facet#link', uri: 'https://example.com' }] }],
  embed: { $type: 'app.bsky.embed.images', images: [{ alt: 'A hill', image: { $type: 'blob', ref: { $link: 'bafkrei' }, mimeType: 'image/jpeg', size: 4821 }, aspectRatio: { width: 4, height: 3 } }] },
  reply: { root: { uri: 'at://did:plc:a/app.bsky.feed.post/1', cid: 'bafy1' }, parent: { uri: 'at://did:plc:a/app.bsky.feed.post/2', cid: 'bafy2' } },
  labels: null,
  tags: [],
  createdAt: '2026-10-18T19:02:00.000Z',
}
const samplePlay = {
  $type: PLAY,
  artistName: 'Nick Drake',
  artists: [{ artistName: 'Nick Drake', artistMbId: 'x' }],
  duration: 245,
  playedTime: '2026-10-18T19:02:00Z',
  createdAt: '2026-10-18T19:05:00Z',
  trackName: 'Things Behind the Sun (a long title, remastered for the anniversary edition)',
  empty: '',
}

async function connectionFixture(load, fail, more = ONCE, { daysOnly = false } = {}) {
  const { times, seed } = more
  const C = await load('src/utils/connection.js')
  readsAll(fail, 'connection.js', C, [
    'hasConnection', 'KNOWN_SOURCES', 'knownSource', 'usualDateField', 'countsRecords', 'unitFor', 'getByPath', 'recordLocalDate', 'localDateOf',
    'FILTER_OPS', 'matchesFilters', 'flattenPaths', 'deriveEntries', 'cleanConnection', 'summarizeEntries', 'looksLikeNsid', 'previewWindowStart', 'summarizePreview',
  ])
  const v8Only = stampGuard(fail)
  const zone = Intl.DateTimeFormat().resolvedOptions().timeZone
  // Stops on a path that reads what a value inherits, or a character of a
  // string: the port reads neither (00 C-52), so the row would differ on
  // purpose. `paths` below holds the rows that say so.
  const within = (what, rec, path) => {
    if (!readsOwn(C.getByPath, rec, path)) fail(`${what}: the path ${JSON.stringify(path)} reads past what ${JSON.stringify(rec)} holds itself`)
  }

  /* -- a record's day ---------------------------------------------------------- */

  const rd = random(201 + seed)
  const from = Date.parse('2026-09-20T00:00:00Z')
  const instant = (r) =>
    r.chance(0.85)
      ? from + r.int(0, 30 * 86400000)
      : r.pick([Date.parse('2026-03-29T00:59:59.999Z'), Date.parse('2026-03-29T01:00:00Z'), Date.parse('2026-10-25T00:30:00Z'), Date.parse('2026-10-25T01:30:00Z'), Date.parse('2026-11-01T08:59:59Z'), Date.parse('2026-11-01T09:00:00Z'), Date.parse('2025-12-31T23:59:59Z'), Date.parse('2027-01-01T07:59:59Z'), 1, -1000, 86399999])
  const stamp = (r) => (r.chance(0.08) ? r.pick(BROKEN_STAMPS) : stampOf(r, instant(r)))
  const at = '2026-10-01T10:00:00Z'
  const dateCases = [
    // 05 §2.21.2's rules: [record, dateField].
    [{ createdAt: '2026-10-18T19:02:00Z' }], [{ createdAt: '2026-10-18T23:30:00Z' }], [{ createdAt: '2026-10-18T06:59:59Z' }], [{ createdAt: '2026-10-18T07:00:00Z' }],
    [{ playedTime: '2026-10-18T10:00:00Z', createdAt: at }, 'playedTime'], [{ createdAt: at }, 'playedTime'], [{ indexedAt: '2026-10-02T10:00:00Z' }, 'playedTime'],
    [{ createdAt: at, indexedAt: '2026-10-02T10:00:00Z' }, 'missing'], [{ createdAt: null, indexedAt: '2026-10-02T10:00:00Z' }], [{ createdAt: '', indexedAt: '2026-10-02T10:00:00Z' }],
    // A date field that is there but empty does not fall back.
    [{ playedTime: '', createdAt: at }, 'playedTime'], [{ playedTime: null, createdAt: at }, 'playedTime'], [{ playedTime: 0, createdAt: at }, 'playedTime'], [{ playedTime: false, createdAt: at }, 'playedTime'],
    [{ playedTime: 'garbage', createdAt: at }, 'playedTime'],
    // No field named, an empty one, one that is nowhere.
    [{ createdAt: at }, ''], [{ createdAt: at }, 'a.b.c'], [{}, 'createdAt'], [{}],
    // A path into the record.
    [{ meta: { at: '2026-10-05T23:59:59+01:00' } }, 'meta.at'], [{ list: ['2026-10-18T10:00:00Z'] }, 'list.0'], [{ list: ['2026-10-18T10:00:00Z'] }, 'list'], [{ list: ['2026-10-18', 'x'] }, 'list'], [{ list: [] }, 'list'],
    [{ createdAt: at }, 'createdAt.length'], [{ list: [at, at] }, 'list.length'],
    // A number is milliseconds since 1970; true is 1.
    [{ t: 1792350000000 }, 't'], [{ t: 1792350000000.9 }, 't'], [{ t: -1 }, 't'], [{ t: -86400001 }, 't'], [{ t: 1 }, 't'], [{ t: 0.5 }, 't'], [{ t: 8.64e15 }, 't'], [{ t: 8640000000000001 }, 't'], [{ t: -8.64e15 }, 't'],
    [{ t: 1e300 }, 't'], [{ t: true }, 't'], [{ t: -62198755200000 }, 't'], [{ t: 253402300800000 }, 't'], [{ t: 32503680000000 }, 't'],
    // What is no date.
    [{ t: {} }, 't'], [{ t: { $date: at } }, 't'], [{ t: [] }, 't'], [{ t: [[]] }, 't'], [{ t: ['x'] }, 't'],
    // A record that is no object.
    [null], [undefined], [at], [[at]], [5], [true], [null, 'createdAt'], ['2026', 'length'],
    // The forms a timestamp comes in.
    [{ createdAt: '2026-10-18T08:00:00.123456+00:00' }], [{ createdAt: '2026-10-18T08:00:00+0000' }], [{ createdAt: '2026-10-18 08:00:00+00' }], [{ createdAt: '2026-10-18 08:00:00' }], [{ createdAt: '2026-10-18T08:00:00' }],
    [{ createdAt: '2026-10-18' }], [{ createdAt: '2026-10-18T23:30:00-05:00' }], [{ createdAt: '2026-10-18t08:00:00z' }], [{ createdAt: '2026-10-18T24:00:00Z' }], [{ createdAt: '2026-03-29T01:30:00' }], [{ createdAt: '2026-10-25T01:30:00' }],
    [{ createdAt: '0999-06-01T12:00:00Z' }], [{ createdAt: '9999-12-31T23:59:59.999Z' }], [{ createdAt: '1970-01-01T00:00:00.000Z' }], [{ createdAt: '1969-12-31T23:59:59.000Z' }],
    ...BROKEN_STAMPS.map((s) => [{ createdAt: s }]),
    ...V8_ONLY_STAMPS.map((s) => [{ createdAt: s }]),
  ]
  const FIELDS = ['createdAt', 'createdAt', 'playedTime', 'indexedAt', 'meta.at', 'missing', '', undefined]
  while (dateCases.length < (daysOnly ? 150 : 260) * times) {
    const stampOr = (p) => (rd.chance(p) ? (rd.chance(0.8) ? stamp(rd) : rd.pick([instant(rd), '', null, 0, false, instant(rd) + 0.25])) : undefined)
    const rec = row({ createdAt: stampOr(0.75), playedTime: stampOr(0.4), indexedAt: stampOr(0.35), meta: rd.chance(0.25) ? row({ at: stampOr(0.9) }) : undefined })
    const field = rd.pick(FIELDS)
    dateCases.push(field === undefined ? [rec] : [rec, field])
  }
  const dates = dateCases.map(([rec, ...rest]) => {
    const field = rest[0]
    within('a dates row', rec, rest.length ? field : 'createdAt')
    const r = rest.length ? C.recordLocalDate(rec, field) : C.recordLocalDate(rec)
    // The value the JS hands `new Date`, to tell a string only V8 reads.
    const raw = C.getByPath(rec, rest.length ? field : 'createdAt') ?? rec?.createdAt ?? rec?.indexedAt
    const v8 = v8Only(Array.isArray(raw) ? String(raw) : raw)
    return row({ rec, field, r, v8: v8 || undefined })
  })

  const localCases = [undefined, null, '', ...BROKEN_STAMPS, ...V8_ONLY_STAMPS, at, '2026-10-18T23:30:00Z', '2026-10-18', '2026-10-18T08:00:00', '2026-03-29T01:30:00', '2026-10-25T01:30:00', '1970-01-01T00:00:00.000Z']
  while (localCases.length < 70 * times) localCases.push(stamp(rd))
  const localDates = localCases.map((iso) => row({ iso, r: C.localDateOf(iso), v8: v8Only(iso) || undefined }))

  /* -- records to entries ------------------------------------------------------- */

  // check-connection's own cases (05 §5.15).
  const day = (y, m, d, h = 12) => new Date(y, m, d, h).toISOString()
  const play = (artistName, y, m, d) => ({ artistName, playedTime: day(y, m, d) })
  const benchPlays = [play('Nick Drake', 2026, 8, 1), play('Bon Iver', 2026, 9, 10), play('Nick Drake', 2026, 9, 12), play('Neil Young', 2026, 9, 12), play('Bon Iver', 2026, 9, 14)]
  const benchConn = { collection: PLAY, metric: 'distinct', field: 'artistName', dateField: 'playedTime' }
  const langPost = (langs, d) => ({ text: 'x', langs, createdAt: day(2026, 9, d) })
  const off = (n, h = 12) => new Date(2026, 9, 18 - n, h).toISOString()
  const benchPosts = [off(0), off(0, 9), off(0, 8), off(1), off(3), off(3), off(10), off(40)].map((createdAt) => ({ text: 'x', createdAt }))

  // Three pools of records, read by many connections each.
  const rp = random(202 + seed)
  const TEXTS = ['x', 'Dry at last', 'Bonjour le monde', '', 'Live at Leeds', 'live', '0', 'é', 'é', '😀', 'A link https://example.com']
  const LANGS = [['en'], ['en'], ['fr'], ['en', 'fr'], [], ['en', 'en'], [null, 'de'], ['de', ''], undefined, null, [['en']], [{ code: 'en' }], [{ code: 'en', n: 1 }], [5, '5', true, 'true']]
  const EMBEDS = [undefined, undefined, { $type: 'app.bsky.embed.external', external: { uri: 'https://example.com' } }, { $type: 'app.bsky.embed.images', images: [{ alt: 'A hill' }, { alt: '' }] }, { $type: 'app.bsky.embed.record' }, null, 'embed']
  const NUMS = [1, 2, 2.5, 0, -1, '3', ' 4 ', '', 'x', null, true, false, undefined, 1e3, '1e2', '0x10', [5], [1, 2], {}, 0.1, 0.2, 1e21, -0.4]
  const posts = Array.from({ length: 36 }, () =>
    row({ $type: POST, text: rp.pick(TEXTS), langs: rp.pick(LANGS), lang: rp.pick(['en', 'en', 'fr', '', undefined, null, 5]), embed: rp.pick(EMBEDS), reply: rp.chance(0.25) ? { parent: { uri: `at://did:plc:a/${POST}/${rp.int(1, 3)}` } } : undefined, n: rp.pick(NUMS), createdAt: stamp(rp), indexedAt: rp.chance(0.3) ? stamp(rp) : undefined }),
  )
  const ARTISTS = ['Nick Drake', 'Bon Iver', 'Neil Young', 'nick drake', 'Nick Drake ', 'Björk', 'Björk', '', null, undefined, 7, '7', true, 'true']
  const plays = Array.from({ length: 36 }, () => {
    const artistName = rp.pick(ARTISTS)
    return row({ $type: PLAY, artistName, artists: rp.chance(0.7) ? [row({ artistName }), ...(rp.chance(0.3) ? [{ artistName: rp.pick(ARTISTS.slice(0, 3)) }] : [])] : rp.pick([undefined, [], null]), duration: rp.pick([245, 180, 0, 61.5, '200', null, undefined, 'long']), trackName: rp.pick(TEXTS), playedTime: rp.chance(0.9) ? stamp(rp) : rp.pick(['', null, undefined, 0]), createdAt: stamp(rp) })
  })
  // What a collection can hold besides well-formed records, and figures no record can store.
  const junk = [
    null, 'abc', 5, true, [], [{ createdAt: at }], {}, { createdAt: at }, { createdAt: at, n: 5e18 }, { createdAt: at, n: 5e18 }, { createdAt: '2026-10-02T10:00:00Z', n: 1e300 }, { createdAt: '2026-10-03T10:00:00Z', n: 1e308 }, { createdAt: '2026-10-03T11:00:00Z', n: 1e308 },
    { createdAt: '2026-10-04T10:00:00Z', n: 2 ** 53 }, { createdAt: '2026-10-04T11:00:00Z', n: 1 }, { createdAt: '2026-10-05T10:00:00Z', n: -0.4 }, { createdAt: '2026-10-06T10:00:00Z', n: 0.5 }, { createdAt: '2026-10-06T11:00:00Z', n: 1.005 },
    { createdAt: 1792350000000, n: 1 }, { createdAt: true, n: 1 }, { createdAt: { when: at }, n: 1 }, { createdAt: [at], n: 1 }, { indexedAt: at, n: 1 }, { createdAt: 'garbage', indexedAt: at, n: 1 },
    { createdAt: at, n: { a: 1, b: [1, 2] } }, { createdAt: '2026-10-07T10:00:00Z', n: { a: 1, b: [1, 2] } }, { createdAt: at, m: [[1, 2], [1, 2], '1,2'] }, { createdAt: '2026-10-08T10:00:00Z', m: ['[1,2]', '{"a":1}', { a: 1 }] },
    { createdAt: '2026-10-09T10:00:00Z', m: [5, '5', 5.0, true, 'true', null, '', [], {}] },
    { createdAt: at, n: null }, { createdAt: at, n: '' }, { createdAt: at }, { createdAt: at, n: 'NaN' }, { createdAt: at, n: 'Infinity' }, { createdAt: at, n: '12px' }, { createdAt: at, n: false }, { createdAt: at, n: [] },
  ]
  const pools = { posts, plays, junk }

  const FILTERS = [
    undefined, undefined, [], null, 'x', {},
    [{ path: 'embed.$type', op: 'eq', equals: 'app.bsky.embed.external' }], [{ path: 'reply', op: 'absent' }], [{ path: 'reply', op: 'exists' }], [{ path: 'langs', op: 'eq', equals: 'en' }], [{ path: 'langs', op: 'neq', equals: 'en' }],
    [{ path: 'langs', op: 'contains', equals: 'e' }], [{ path: 'text', op: 'contains', equals: 'Live' }], [{ path: 'text', op: 'contains', equals: '' }], [{ path: 'langs', op: 'absent' }], [{ path: 'langs.length', op: 'eq', equals: '2' }],
    [{ path: 'langs', op: 'eq', equals: 'en' }, { path: 'reply', op: 'absent' }], [{ path: 'n', op: 'eq', equals: 1 }], [{ path: 'n', op: 'eq', equals: '1' }], [{ path: 'n', op: 'neq' }], [{ path: 'n', equals: 'true' }], [{ path: 'n', op: 'nonsense', equals: '2.5' }],
    [null], [{ path: 'text', op: 'exists' }, null], [5], ['x'], [[]], [{}], [{ op: 'exists' }], [{ op: 'absent' }], [{ path: 'text', op: 5, equals: 'x' }], [{ path: 5, op: 'exists' }], [{ path: 'artistName', op: 'eq', equals: 7 }], [{ path: 'artistName', op: 'eq', equals: true }],
    [{ path: 'artistName', op: 'eq', equals: null }], [{ path: 'artistName', op: 'contains', equals: 'Bjö' }], [{ path: 'artists', op: 'eq', equals: '[object Object]' }], [{ path: 'artists.0.artistName', op: 'eq', equals: 'Nick Drake' }], [{ path: 'duration', op: 'neq', equals: '245' }],
    [{ path: 'embed.images', op: 'contains', equals: 'object' }], [{ path: 'langs', op: 'eq', equals: '' }], [{ path: 'langs', op: 'neq', equals: '' }], [{ path: 'langs', op: 'contains', equals: 'de' }], [{ path: 'langs', op: 'eq', equals: ['en'] }], [{ path: 'langs', op: 'eq', equals: 'en,fr' }],
  ]
  const deriveCases = [
    // check-connection: [records, connection, scale, opts].
    [benchPlays, benchConn, 0], [benchPlays, benchConn, 0, { since: '2026-10-11' }], [benchPlays, { ...benchConn, metric: 'count' }, 0, { since: '2026-10-11' }],
    [[langPost(['en'], 1), langPost(['en'], 2), langPost(['en', 'fr'], 3), langPost(['fr'], 4), langPost([], 5)], { collection: POST, metric: 'distinct', field: 'langs' }, 0],
    [[{ n: 1, createdAt: day(2026, 9, 1) }, { n: '1', createdAt: day(2026, 9, 2) }], { collection: 'a.b.c', metric: 'distinct', field: 'n' }, 0],
    [benchPosts, { collection: POST, metric: 'count' }, 0],
    // No connection, no records.
    [benchPosts, null], [benchPosts, undefined], [benchPosts, {}], [benchPosts, { collection: '' }], [benchPosts, { metric: 'count' }], [[], { collection: POST }], [benchPosts, { collection: 5 }], [benchPosts, { collection: POST }, 0, {}], [benchPosts, { collection: POST }, 0, { since: '' }],
    // The scale, held to 0...6.
    [benchPosts, { collection: POST }, 2], [benchPosts, { collection: POST }, 6], [benchPosts, { collection: POST }, 9], [benchPosts, { collection: POST }, -1], [benchPosts, { collection: POST }],
  ]
  const poolCases = []
  const rc = random(203 + seed)
  const POOL_FIELDS = { posts: ['langs', 'langs.0', 'lang', 'text', 'n', 'embed.$type', 'embed.images', 'reply.parent.uri', 'text.length', 'missing', undefined, '', 5], plays: ['artistName', 'artists', 'artists.0.artistName', 'duration', 'trackName', 'missing', undefined], junk: ['n', 'n.a', 'm', 'm.0', 'm.length', undefined] }
  const POOL_DATES = { posts: [undefined, undefined, 'createdAt', 'indexedAt', '', 'missing', 5], plays: ['playedTime', 'playedTime', undefined, 'createdAt'], junk: [undefined, 'createdAt', 'indexedAt', 'createdAt.when'] }
  const METRICS = ['count', 'distinct', 'distinct', 'sum', 'sum', undefined, 'nonsense', '', null, 5, 'Count']
  const SINCES = [undefined, undefined, undefined, '2026-10-01', '2026-10-11', '2026-09-30', '2027-01-01', '', '2026-10', 'x']
  for (const pool of Object.keys(pools)) {
    for (const metric of ['count', 'distinct', 'sum']) for (const field of POOL_FIELDS[pool]) poolCases.push([pool, row({ collection: 'a.b.c', metric, field, dateField: POOL_DATES[pool][0] }), 0])
    for (const scale of [0, 1, 2, 3, 6]) poolCases.push([pool, row({ collection: 'a.b.c', metric: 'sum', field: pool === 'plays' ? 'duration' : 'n', dateField: POOL_DATES[pool][0] }), scale])
  }
  if (!daysOnly) for (const filters of FILTERS) poolCases.push([rc.pick(['posts', 'posts', 'plays']), row({ collection: 'a.b.c', filters }), 0])
  while (poolCases.length < (daysOnly ? 60 : 150) * times) {
    const pool = rc.pick(['posts', 'posts', 'plays', 'plays', 'junk'])
    const connection = row({ collection: 'a.b.c', metric: rc.pick(METRICS), field: rc.pick(POOL_FIELDS[pool]), dateField: rc.pick(POOL_DATES[pool]), filters: rc.chance(0.4) ? rc.pick(FILTERS) : undefined })
    const since = rc.pick(SINCES)
    poolCases.push([pool, connection, rc.pick([0, 0, 0, 1, 2]), since === undefined ? undefined : { since }])
  }
  // A day's figure as a record can hold it, or not: past an Int, the port leaves the day out.
  const storable = (v) => Number.isFinite(v) && v >= -(2 ** 63) && v < 2 ** 63
  const derived = (records, connection, scale, opts) => {
    if (isPlain(connection)) {
      const read = [connection.field, connection.dateField || 'createdAt', ...(Array.isArray(connection.filters) ? connection.filters.map((f) => f?.path) : [])]
      for (const rec of records) for (const path of read) within('a derive row', rec, path)
    }
    const args = [records, connection]
    if (scale !== undefined || opts !== undefined) args.push(scale)
    if (opts !== undefined) args.push(opts)
    const out = C.deriveEntries(...args)
    for (const e of out) if (e.synthetic !== true || e.rkey !== `conn-${e.value.date}`) fail('connection.js#deriveEntries no longer marks an entry synthetic, or keys it another way')
    const left = out.filter((e) => !storable(e.value.value)).map((e) => e.value.date)
    return row({ connection, scale, since: opts?.since, entries: out.filter((e) => storable(e.value.value)).map((e) => [e.value.date, e.value.value === 0 ? 0 : e.value.value]), left: left.length ? left : undefined })
  }
  const derive = [
    ...deriveCases.map(([records, connection, scale, opts]) => ({ records, ...derived(records, connection, scale, opts) })),
    ...poolCases.map(([pool, connection, scale, opts]) => ({ pool, ...derived(pools[pool], connection, scale, opts) })),
  ]
  if (!derive.some((d) => d.left)) fail('no derive row holds a figure past what a record stores')

  /* -- the window and the preview ------------------------------------------------ */

  const NOWS = [new Date(2026, 9, 18, 20, 20), new Date(2026, 9, 18, 20, 12), new Date(2026, 9, 18, 0, 0), new Date(2026, 9, 25, 1, 30), new Date(2026, 2, 29, 2, 30), new Date(2026, 11, 31, 23, 59, 59, 999), new Date(2026, 0, 1, 0, 0)]
  const rw = random(204 + seed)
  const CONNECTED = [undefined, null, '', 'garbage', at, '2026-10-10T11:00:00.000Z', '2026-10-18T23:30:00Z', '2026-10-18', 1792350000000, 0, true, {}, ['2026-10-10T11:00:00Z']]
  const windowCases = [
    // check-social-models (05 §5.15): [connection, now].
    [{ connectedAt: new Date(2026, 9, 10, 12, 0).toISOString() }, new Date(2026, 9, 18, 20, 12)], [{}, new Date(2026, 9, 18, 20, 12)], [null, new Date(2026, 9, 18, 20, 12)], [undefined, new Date(2026, 9, 18, 20, 12)],
    ...CONNECTED.map((connectedAt) => [row({ connectedAt }), NOWS[0]]),
  ]
  while (windowCases.length < 50 * times) windowCases.push([row({ connectedAt: rw.chance(0.7) ? stamp(rw) : rw.pick(CONNECTED) }), rw.pick(NOWS)])
  const windows = windowCases.map(([connection, now]) => row({ connection, now: now.getTime(), r: C.previewWindowStart(connection, now), v8: v8Only(connection?.connectedAt) || undefined }))

  if (daysOnly) {
    return {
      about: `connection.js's local days again, in ${zone}: \`dates\`, \`localDates\`, \`pools\`, \`derive\` and \`windows\` as in js-leaves-connection.json.`,
      zone,
      dates,
      localDates,
      pools,
      derive,
      windows,
    }
  }

  /* -- a tracker's connection ----------------------------------------------------- */

  const rt = random(205 + seed)
  const CONNECTIONS = [
    undefined, undefined, null, {}, 'app.bsky.feed.post', [], 5, { collection: '' }, { collection: null }, { collection: POST }, { collection: POST, metric: 'count' }, { collection: POST, metric: 'distinct' }, { collection: POST, metric: 'sum' },
    { collection: POST, metric: 'nonsense' }, { collection: POST, metric: '' }, { collection: POST, metric: null }, { collection: POST, metric: 5 }, { collection: ` ${POST} ` }, { collection: PLAY }, { collection: PLAY, metric: 'distinct' },
    { collection: 'xyz.statusphere.status' }, { collection: 5 }, { collection: true }, { collection: 'app.bsky.feed.like', metric: 'count' }, { collection: 'app.bsky.graph.follow' }, { collection: 'app.bsky.feed.repost' }, { metric: 'count' },
  ]
  const UNITS = [undefined, '', 'posts', 'posts', 'post', 'plays', 'likes', 'follows', 'reposts', 'records', 'record', 'kg', 'artists', 'Posts', ' posts', 5, 0, true, null]
  const COUNTS = [1, 1, 1, 0, 2, -1, 1.5, undefined, null]
  const trackerOf = (connection, unit) => ({ substrate: 'number', uri: `at://${DID}/${NS}.number/t`, rkey: 't', value: row({ name: 'X', inputMethod: 'value', unit, connection }) })
  const trackerCases = [
    // check-connection (05 §5.15): [tracker, n].
    ...[1, 2, 0].map((n) => [trackerOf({ collection: POST, metric: 'count' }, 'posts'), n]), [trackerOf(undefined, 'kg'), 1], [trackerOf({ collection: PLAY, metric: 'distinct' }, 'artists'), 1],
    [trackerOf({ collection: 'a.b.c', metric: 'distinct' }), 1], [trackerOf({ collection: 'a.b.c', metric: 'sum' }), 1], [trackerOf(undefined), 1], [null, 1], [undefined, 1], [{ substrate: 'number', uri: `at://${DID}/${NS}.number/t`, rkey: 't' }, 1],
  ]
  for (const connection of CONNECTIONS) trackerCases.push([trackerOf(connection, 'posts'), 1], [trackerOf(connection, 'records'), 1])
  for (const unit of UNITS) trackerCases.push([trackerOf({ collection: POST }, unit), 1], [trackerOf({ collection: 'x.y.z' }, unit), 1])
  for (const n of COUNTS) trackerCases.push([trackerOf({ collection: PLAY }, 'plays'), n])
  while (trackerCases.length < 190 * times) trackerCases.push([trackerOf(rt.pick(CONNECTIONS), rt.pick(UNITS)), rt.pick(COUNTS)])
  const trackers = trackerCases.map(([t, n]) => {
    const unit = C.unitFor(t, n)
    // The JS hands back the unit as the record holds it; the port answers with its text.
    return row({ t, n: n === null ? undefined : n, zero: n === null || undefined, has: C.hasConnection(t), counts: C.countsRecords(t), unit: typeof unit === 'string' ? unit : String(unit) })
  })

  const SOURCES = [...C.KNOWN_SOURCES.map((s) => s.collection), ` ${POST} `, `${POST}\n`, '﻿' + PLAY, 'App.bsky.feed.post', `${POST}.x`, 'app.bsky.feed', 'xyz.statusphere.status', '', ' ', undefined, null, 'post', 'Bluesky posts']
  const sources = SOURCES.map((c) => row({ c, name: C.knownSource(c)?.name ?? null, dateField: C.usualDateField(c) }))

  /* -- a path into a record -------------------------------------------------------- */

  const O = { ...samplePost, play: samplePlay, n: 5, f: false, z: 0, s: '', nil: null, '': { '': 'empty keys' }, 'a.b': 'a dot in a key', 10: 'ten', 2: 'two', length: 'own length', deep: { a: { b: { c: { d: { e: 'six down' } } } } }, 'é': 'decomposed', list: [[1, 2], [3], [], 'x', null, { k: 'v' }] }
  const PATHS = [
    undefined, null, '', '.', '..', 'text', 'text.length', 'text.0', 'text.x', 'langs', 'langs.0', 'langs.1', 'langs.2', 'langs.length', 'langs.-1', 'langs.01', 'langs.1.0', 'langs. 1', 'langs.1e0', 'langs.00', 'langs.0.length',
    'embed.$type', 'embed.images', 'embed.images.0.alt', 'embed.images.alt', 'embed.images.0.image.ref.$link', 'embed.images.0.aspectRatio.width', 'embed.images.length', 'reply.parent.uri', 'reply.parent.missing', 'reply.missing.uri',
    'labels', 'labels.x', 'tags', 'tags.0', 'tags.length', 'n', 'n.x', 'n.toString', 'f', 'f.x', 'z', 's', 's.length', 'nil', 'nil.x', 'missing', 'missing.x.y', '.', '..x', 'a.b', 'a', '10', '2', 'length', 'length.length',
    'deep.a.b.c.d.e', 'deep.a.b.c.d.e.length', 'deep.a.b.c.d.e.f', 'é', 'é', 'list.0.1', 'list.1.0', 'list.2.0', 'list.3', 'list.3.length', 'list.4', 'list.4.x', 'list.5.k', 'list.6', 'play.artists.0.artistName', 'play.duration', 'play.empty',
    // What a JS value inherits, which the port does not read.
    'constructor', 'toString', 'text.constructor', 'langs.map', 'langs.constructor.name', 'n.constructor', 'hasOwnProperty', 'text.toUpperCase', 'langs.0.0', 'embed.__proto__', 'constructor.name', 'valueOf',
  ]
  const pathObjects = [O, null, undefined, 'abc', '😀a', [1, [2, 3]], 5, true, [], {}]
  const pathCases = PATHS.map((path) => [0, path])
  for (let of = 1; of < pathObjects.length; of++) for (const path of ['length', '0', '1.0', 'x', '', 'length.x', 'toString']) pathCases.push([of, path])
  const pathRows = pathCases.map(([of, path]) => {
    const o = pathObjects[of]
    const js = C.getByPath(o, path)
    const own = ownByPath(o, path)
    if (!jsonable(own) && own !== undefined) fail(`ownByPath(${JSON.stringify(path)}) is not JSON`)
    const beyond = !(js === undefined ? own === undefined : jsonable(js) && JSON.stringify(js) === JSON.stringify(own))
    return row({ of, path: path === null ? undefined : path, ...answer(own), beyond: beyond || undefined })
  })
  if (!pathRows.some((p) => p.beyond)) fail('no path row reads what a value inherits')
  const paths = { objects: pathObjects.map((o) => row({ o })), rows: pathRows }

  /* -- conditions ------------------------------------------------------------------ */

  const filterRecords = [samplePost, samplePlay, { text: 'Live at Leeds', langs: [], n: 1 }, { langs: ['en', null, 5, true, ['de'], { a: 1 }], n: '1', text: null }, { langs: 'en', n: true, text: '' }, { n: 2.5, text: 5 }, {}, null, undefined, 'abc', [{ text: 'in a list' }]]
  for (const rec of filterRecords) for (const list of FILTERS) if (Array.isArray(list)) for (const f of list) within('a filters row', rec, f?.path)
  const filters = {
    records: filterRecords.map((rec) => row({ rec })),
    lists: FILTERS.map((list) => row({ filters: list })),
    matches: filterRecords.map((rec) => FILTERS.map((list) => C.matchesFilters(rec, list))),
  }

  /* -- a sample record's fields ------------------------------------------------------ */

  const long = (n, tail = '') => 'x'.repeat(n) + tail
  const flattenCases = [
    samplePost, samplePlay, O, {}, [], null, 'a string', 5, [samplePlay], [[samplePlay]], [1, 2], { a: [] }, { a: [[]] }, { a: [[{ b: 1 }]] }, { a: [{ b: 1 }, { c: 2 }] }, { a: [null, { b: 1 }] }, { a: ['x', { b: 1 }] },
    { a: null, b: true, c: false, d: 0, e: 1.5, f: 1e21, g: -3, h: '' }, { 10: 'ten', 2: 'two', b: 'b', a: 'a', 1: 'one' }, { '': 'empty key', x: { '': 'nested empty key' } }, { '': { '': { a: 1 } } }, { 'a.b': { c: 1 } },
    // Five levels are walked; the sixth is left out.
    { a: { b: { c: { d: { e: 'five' } } } } }, { a: { b: { c: { d: { e: { f: 'six' } } } } } }, { a: { b: { c: { d: { e: [1] } } } } }, { a: [{ b: [{ c: [{ d: 'through lists' }] }] }] }, { a: [{ b: [{ c: [{ d: [{ e: 1 }] }] }] }] },
    // The preview is cut past 40 UTF-16 units, pairs and all.
    { a: long(40), b: long(41), c: long(39), d: long(38, '😀'), e: long(39, '😀'), f: long(38, '😀y'), g: '😀'.repeat(20), h: '😀'.repeat(21), i: long(37, 'éxx'), j: 12345678901234567890, k: 1234567890123456789012345678901234567890123 },
  ]
  const flatten = flattenCases.map((value) => {
    // The record as text: its key order is what the walk follows.
    const text = JSON.stringify(value)
    let lone = false
    const r = C.flattenPaths(JSON.parse(text)).map((p) => {
      const [preview, cut] = withoutLone(p.preview)
      lone = lone || cut
      return row({ path: p.path, preview, array: p.array })
    })
    return row({ text, r, lone: lone || undefined })
  })
  if (!flatten.some((f) => f.lone)) fail('no flatten row cuts inside a surrogate pair')
  if (C.flattenPaths(undefined).length || C.flattenPaths(samplePost, 'pre').some((p) => !p.path.startsWith('pre'))) fail('connection.js#flattenPaths no longer reads no record as none, or its prefix')

  /* -- a connection to store --------------------------------------------------------- */

  const rk = random(206 + seed)
  const stored = { collection: POST, metric: 'count', filters: [{ path: 'embed.$type', op: 'eq', equals: 'app.bsky.embed.external' }], connectedAt: '2026-10-06T09:00:00.000Z' }
  const DRAFT_FILTERS = [
    undefined, [], null, 'ab', [{ id: 'r1', path: 'embed.$type', op: 'eq', equals: 'app.bsky.embed.external' }], [{ id: 'r1', path: ' langs ', op: 'contains', equals: 'e' }], [{ path: 'reply', op: 'absent', equals: 'dropped' }], [{ path: 'reply', op: 'exists' }],
    [{ path: '', op: 'eq', equals: 'en' }], [{ path: '  ', equals: 'en' }], [{ path: 'langs', op: 'eq', equals: '' }], [{ path: 'langs', op: 'eq' }], [{ path: 'langs', op: 'eq', equals: null }], [{ path: 'langs', equals: 'en' }], [{ path: 'langs', op: '', equals: 'en' }],
    [{ path: 'n', op: 'eq', equals: 0 }], [{ path: 'n', op: 'neq', equals: false }], [{ path: 'n', op: 'eq', equals: 5 }], [{ path: 'n', op: 'nonsense', equals: 'x' }], [{ path: 'n', op: 'nonsense' }], [{ path: 'n', op: 5, equals: 'x' }], [{ path: 'n', op: 'eq', equals: ['a', 'b'] }], [{ path: 'n', op: 'eq', equals: {} }],
    [null, { path: 'a', op: 'exists' }, 5, 'x', [], { op: 'exists' }], [{ path: 'a', op: 'exists' }, { path: 'b', op: 'absent' }, { path: 'c', op: 'eq', equals: ' spaced ' }],
  ]
  const cleanCases = [
    // check-connection (05 §5.15).
    { collection: PLAY, metric: 'count', dateField: ' ' }, { collection: POST, metric: 'count', dateField: '' }, stored, { ...stored, filters: stored.filters.map((f, i) => ({ id: `row${i}`, ...f })) },
    null, undefined, {}, { collection: '' }, { collection: '   ' }, { metric: 'sum', field: 'n' }, { collection: ` ${POST}\n` }, { collection: POST, metric: '' }, { collection: POST, metric: null }, { collection: POST, metric: 'nonsense', field: ' n ' }, { collection: POST, metric: 5, field: 'n' },
    { collection: POST, metric: 'count', field: 'dropped' }, { collection: POST, metric: 'sum' }, { collection: POST, metric: 'sum', field: '' }, { collection: POST, metric: 'sum', field: ' ' }, { collection: POST, metric: 'distinct', field: ' langs ' },
    { collection: PLAY }, { collection: PLAY, dateField: 'createdAt' }, { collection: PLAY, dateField: ' createdAt ' }, { collection: PLAY, dateField: 'playedTime' }, { collection: POST, dateField: 'indexedAt' }, { collection: POST, dateField: null }, { collection: 'x.y.z', dateField: ' at ' },
    { collection: POST, connectedAt: '2026-10-06T09:00:00.000Z', backfilledAt: '2026-10-07T09:00:00.000Z', unknown: 1 },
  ]
  for (const f of DRAFT_FILTERS) cleanCases.push(row({ collection: POST, metric: 'count', filters: f }))
  while (cleanCases.length < 110 * times) {
    cleanCases.push(row({ collection: rk.pick([POST, PLAY, ` ${PLAY} `, 'x.y.z', '', ' ']), metric: rk.pick(METRICS), field: rk.pick([undefined, 'n', ' n ', '', ' ', null]), dateField: rk.pick([undefined, '', ' ', 'createdAt', 'playedTime', 'indexedAt', null]), filters: rk.pick(DRAFT_FILTERS), connectedAt: rk.chance(0.3) ? at : undefined }))
  }
  const clean = cleanCases.map((draft) => row({ draft: draft === null ? undefined : draft, none: draft === null || undefined, r: C.cleanConnection(draft) }))

  /* -- the rest ----------------------------------------------------------------------- */

  const NSIDS = [POST, ` ${PLAY} `, 'app.bsky', '1app.bsky.x', '', undefined, null, 'a.b.c', 'A.B.C', 'a-b.c-d.e-f', 'a.b.c.', '.a.b.c', 'a..b.c', 'a.b.1c', 'a.b.c1', 'a.b.-c', 'a.b.c-', 'a_b.c.d', 'a.b.c d', 'a.b.c\n', '\na.b.c', 'a.b.c\nx.y.z', 'é.b.c', 'a.b.ć', 'a.K.c', 'a.b.ſ', 'a.b.c.d.e.f.g', 'a', 'a.b', 'app.bsky.feed.post#main', `at://did/${POST}`, '﻿a.b.c ', 'a.b.c​']
  const nsid = NSIDS.map((s) => row({ s, r: C.looksLikeNsid(s) }))

  const entriesOf = (pairs) => pairs.map(([date, value]) => ({ value: { date, value } }))
  const rs = random(207 + seed)
  const dayNear = () => new Date(2026, 9, 18 - rs.int(-2, 20)).toISOString().slice(0, 10)
  const pairsOf = () => Array.from({ length: rs.int(0, 9) }, () => [dayNear(), rs.pick([1, 2, 3, 10, 25, 15, 0, 245, 1234, 9007199254740991, -4])])
  const previewCases = [
    // check-social-models (05 §5.15): [res, connection, scale, now].
    [{ records: 9, capped: false, entries: [['2026-10-09', 25], ['2026-10-10', 15], ['2026-10-18', 10]] }, { metric: 'sum', connectedAt: new Date(2026, 9, 10, 12, 0).toISOString() }, 1, new Date(2026, 9, 18, 20, 12)],
    [{ records: 9, capped: false, entries: [['2026-10-09', 25], ['2026-10-10', 15], ['2026-10-18', 10]] }, {}, 0, new Date(2026, 9, 18, 20, 12)],
    [null, {}, 0, new Date(2026, 9, 18, 20, 12)], [{}, {}, 0, new Date(2026, 9, 18, 20, 12)], [{ records: 3, capped: true, entries: [] }, null, 2, NOWS[0]],
  ]
  while (previewCases.length < 60 * times) {
    previewCases.push([{ records: rs.int(0, 4000), capped: rs.chance(0.2), entries: pairsOf() }, rs.chance(0.15) ? rs.pick([null, undefined]) : row({ metric: rs.pick(['count', 'sum', 'distinct', undefined]), connectedAt: rs.chance(0.6) ? stamp(rs) : rs.pick([undefined, '', 'garbage']) }), rs.pick([0, 0, 1, 2, 3, 6]), rs.pick(NOWS)])
  }
  const previews = previewCases.map(([res, connection, scale, now]) => {
    const js = res && { ...res, entries: res.entries && entriesOf(res.entries) }
    const out = C.summarizePreview(js, connection, scale, now)
    if (res?.entries) {
      const sum = C.summarizeEntries(js.entries, connection?.metric || 'count')
      if (sum.days !== out.days || sum.total / 10 ** scale !== out.total) fail('connection.js#summarizePreview no longer reads summarizeEntries')
    }
    v8Only(connection?.connectedAt)
    return row({ res: res === null ? undefined : res, connection: connection === null ? undefined : connection, scale, now: now.getTime(), r: out && { records: out.records, capped: out.capped, days: out.days, total: out.total, past: out.past } })
  })
  if (C.summarizeEntries([]).metric !== 'count' || C.summarizeEntries([], 'sum').metric !== 'sum') fail('connection.js#summarizeEntries no longer hands its metric back')

  return {
    about:
      `connection.js, in ${zone}. knownSources: KNOWN_SOURCES. filterOps: FILTER_OPS. sources: knownSource(c)?.name and usualDateField(c). trackers: hasConnection(t), countsRecords(t) and unitFor(t, n) as \`has\`, \`counts\` and \`unit\` (the unit as text), \`n\` being null where \`zero\` is true. paths: getByPath(objects[of].o, path) for what JSON itself holds; a row marked \`beyond\` is one where the JS found something a value inherits (a method, a character of a string), which the port does not read, and its answer here is what the value holds itself. dates: recordLocalDate(rec, field), \`field\` left out where the JS was given none. localDates: localDateOf(iso). A row marked \`v8\` has a timestamp only V8's older parser reads (01 §3.6): \`r\` is the JS's day, and the port has none. filters: matchesFilters(records[i].rec, lists[j].filters) as matches[i][j]. flatten: flattenPaths(JSON.parse(text)), the record given as text so that its key order is the JS's. pools: three lists of records. derive: deriveEntries(records, connection, scale, { since }) as [date, value] pairs, over \`records\` or over the pool named; \`left\` are the days whose figure is past what a record stores (beyond an Int, or not finite), which the port leaves out. clean: cleanConnection(draft), the draft being null where \`none\` is true. nsid: looksLikeNsid(s). windows: previewWindowStart(connection, now). previews: summarizePreview(res, connection, scale, now), a preview's entries as [date, value] pairs; null with no preview. A key left out is an argument or a property the JS was not given.`,
    zone,
    knownSources: C.KNOWN_SOURCES,
    filterOps: C.FILTER_OPS,
    sources,
    trackers,
    paths,
    dates,
    localDates,
    filters,
    flatten,
    pools,
    derive,
    clean,
    nsid,
    windows,
    previews,
  }
}

/* ---- trackers.js and folders.js --------------------------------------------------------- */

const GROUP_SPACE = `at://did:plc:auth/space/${NS}.group/3kgrp`
const OWN_SPACE = `at://${DID}/space/${NS}.personal/self`
const uriOf = (collection, rkey, space) => (space ? `${space}/${DID}/${NS}.${collection}/${rkey}` : `at://${DID}/${NS}.${collection}/${rkey}`)

async function trackersFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const T = await load('src/utils/trackers.js')
  const F = await load('src/utils/folders.js')
  readsAll(fail, 'trackers.js', T, ['isSpaceDescriptor', 'trackerFolders', 'groupTracks', 'archivedTracks', 'matchesQuery', 'folderWords'])
  readsAll(fail, 'folders.js', F, ['isChallengeUri', 'seedMembers', 'folderCandidates', 'shownMembers', 'outsideMembers', 'setMember', 'moveMember'])

  const r = random(301 + seed)
  const SUBSTRATES = ['number', 'number', 'number', 'time', 'list', 'dataset', 'game', 'project']
  const NAMES = ['Run', 'Water', 'Floss', 'Mood', 'Garden log', 'Reading', 'Strength', 'Kitchen reno', '', undefined]
  const ARCHIVED = [undefined, undefined, undefined, undefined, undefined, undefined, '2026-09-01T10:00:00.000Z', '2026-10-01T09:00:00.000Z', '2026-10-01T09:00:00.000Z', '2025-12-31T23:59:59.000Z', '2026-10-01', '', null, 0, false, true, 5]
  const FOLDER_NAMES = ['Health', 'Morning', 'Everything else', '', undefined, null, 0, 5, 'Folder']
  const challengeUri = uriOf('challenge', 'c1')
  const spaceChallengeUri = uriOf('challenge', 'c2', GROUP_SPACE)

  // A store's trackers and folders. Each tracker carries its place (`i`), so
  // two that share a URI, which no store holds but a list can, stay two.
  function world(n) {
    const trackers = []
    for (let i = 0; i < n; i++) {
      const twin = i > 0 && r.chance(0.07) ? trackers[r.int(0, i - 1)] : null
      const substrate = twin ? twin.substrate : r.pick(SUBSTRATES)
      const space = twin ? twin.space : r.chance(0.15) ? r.pick([GROUP_SPACE, OWN_SPACE]) : undefined
      const rkey = twin ? twin.rkey : `t${i}`
      trackers.push(row({ substrate, uri: uriOf(substrate, rkey, space), rkey, space, value: row({ name: r.pick(NAMES), archivedAt: r.pick(ARCHIVED), i }) }))
    }
    const member = () => (r.chance(0.8) ? r.pick(trackers).uri : r.pick([uriOf('number', 'gone'), challengeUri, spaceChallengeUri, 5, null, '', 'not a uri']))
    const folders = Array.from({ length: r.int(0, 5) }, (_, j) => {
      const space = r.chance(0.2) ? GROUP_SPACE : undefined
      const members = r.pick([undefined, null, [], ...Array.from({ length: 6 }, () => Array.from({ length: r.int(1, 6) }, member))])
      return row({ uri: uriOf('folder', `f${j}`, space), rkey: `f${j}`, space, value: row({ name: r.pick(FOLDER_NAMES), members }) })
    })
    return { trackers, folders }
  }

  // The folders of check-tracker-models' "trackers and folders" (05 §5.17), over eight trackers like its own.
  const bench = (() => {
    const t = (substrate, rkey, value, space) => row({ substrate, uri: uriOf(substrate, rkey, space), rkey, space, value })
    const trackers = [
      t('number', 'run', { name: 'Run', i: 0 }), t('number', 'water', { name: 'Water', i: 1 }), t('number', 'floss', { name: 'Floss', i: 2 }), t('time', 'reading', { name: 'Reading', i: 3 }),
      t('list', 'garden', { name: 'Garden log', description: 'Greenhouse beds, mostly', i: 4 }), t('number', 'old', { name: 'Old one', archivedAt: '2026-09-10T08:00:00.000Z', i: 5 }),
      t('number', 'older', { name: 'Older one', archivedAt: '2026-08-01T08:00:00.000Z', i: 6 }), t('number', 'sp', { name: 'Secret', i: 7 }, GROUP_SPACE),
    ]
    const [, water, floss, reading, , oldOne] = trackers
    const folders = [
      { uri: uriOf('folder', 'f1'), rkey: 'f1', value: { name: 'Health', members: [water.uri, floss.uri, oldOne.uri, challengeUri] } },
      { uri: uriOf('folder', 'f2'), rkey: 'f2', value: { name: 'Empty', members: [] } },
      { uri: uriOf('folder', 'f3'), rkey: 'f3', value: { name: 'Gone', members: [uriOf('number', 'nope')] } },
      { uri: uriOf('folder', 'f4'), rkey: 'f4', value: { members: [reading.uri, water.uri] } },
      { uri: uriOf('folder', 'd1', GROUP_SPACE), rkey: 'd1', space: GROUP_SPACE, value: { name: 'Run crew', members: [water.uri] } },
    ]
    return { trackers, folders }
  })()

  const worlds = [bench, { trackers: [], folders: [] }, { trackers: world(4).trackers, folders: [] }]
  while (worlds.length < 26 * times) worlds.push(world(r.int(1, 12)))

  const groupsOf = (trackers, groups) => groups.map((g) => ({ key: g.key, name: g.name === null ? null : String(g.name), tracks: g.tracks.map((t) => trackers.indexOf(t)) }))
  const lists = worlds.map(({ trackers, folders }) => {
    const index = (list) => list.map((t) => trackers.indexOf(t))
    // A folder whose URI is in a space but which names none: the JS takes it for the public repo, and the
    // port for the space its URI is in (`RepoRecord.spaceURI`). No store holds one; no such folder is here.
    for (const record of [...trackers, ...folders]) if (/^at:\/\/[^/]+\/space\//.test(record.uri) !== !!record.space) fail('a record of the trackers fixture is in a space by its URI or by its `space`, and not both')
    const folderUris = [...new Set(folders.map((f) => f.uri)), 'at://nowhere', '']
    const members = r.pick([[], ...folders.map((f) => F.seedMembers(f, trackers)), ...Array.from({ length: 2 }, () => Array.from({ length: r.int(1, 7) }, () => (trackers.length && r.chance(0.85) ? r.pick(trackers).uri : challengeUri)))])
    const candidates = F.folderCandidates(trackers, null)
    const shown = (u) => candidates.some((t) => t.uri === u)
    const drawn = members.filter(shown).length
    const moves = [[0, 0], [0, 1], [1, 0], [0, drawn - 1], [drawn - 1, 0], [0, drawn], [-1, 0], [1, drawn + 3], [r.int(0, 3), r.int(0, 3)], [r.int(0, 6), r.int(0, 6)]]
    const sets = [...members.slice(0, 2), uriOf('number', 'new'), challengeUri].flatMap((uri) => [[uri, true], [uri, false]])
    return {
      trackers,
      folders,
      groups: groupsOf(trackers, T.groupTracks(trackers, folders)),
      byFolder: folderUris.map((folderUri) => ({ folderUri, groups: groupsOf(trackers, T.groupTracks(trackers, folders, folderUri)) })),
      archived: index(T.archivedTracks(trackers)),
      trackerFolders: T.trackerFolders(folders).map((f) => folders.indexOf(f)),
      descriptors: folders.map((f) => T.isSpaceDescriptor(f)),
      words: T.folderWords(folders).map((w) => ({ id: w.id, label: String(w.label) })),
      seeds: folders.map((f) => F.seedMembers(f, trackers)),
      candidates: [index(candidates), ...folders.map((f) => index(F.folderCandidates(trackers, f)))],
      members,
      shown: index(F.shownMembers(members, candidates)),
      outside: index(F.outsideMembers(members, candidates)),
      moves: moves.map(([from, to]) => ({ from, to, r: F.moveMember(members, from, to, shown) })),
      sets: sets.map(([uri, into]) => ({ uri, into, r: F.setMember(members, uri, into) })),
    }
  })
  if (T.groupTracks(null, null).length || T.archivedTracks(undefined).length || T.folderWords(null).length || T.trackerFolders(undefined).length || T.isSpaceDescriptor(null)) fail('trackers.js no longer reads no list as an empty one')
  if (F.seedMembers(null, null).length || F.folderCandidates(null).length || F.shownMembers(null, null).length || F.outsideMembers(null, null).length || F.setMember(null, 'u', false).length || F.moveMember(null, 0, 1, () => true).length) fail('folders.js no longer reads no list as an empty one')
  const m0 = ['a']
  if (F.setMember(m0, 'a', true) !== m0 || F.moveMember(m0, 0, 9, () => true) !== m0) fail('folders.js no longer hands back the same list when nothing changes')

  // matchesQuery: every tracker against every query.
  const QUERY_VALUES = [
    { name: 'Garden log', description: 'Greenhouse beds, mostly' }, { name: 'Café Münster', description: 'ÉCOLE du soir' }, { name: 'Café', description: 'decomposed' }, { name: 'ΟΔΟΣ ΣΟΦΟΣ' },
    { name: 'İstanbul', description: 'İ dotted' }, { name: 'STRASSE', description: 'straße' }, { name: 5, description: true }, { description: 'only a description' }, { name: 'Only a name' }, {}, { name: '', description: '' },
    { name: 'Run  twice', description: 'a b\tc' }, { name: '🏃 Run', description: 'é é' }, { name: null, description: null }, { name: 'undefined' }, { name: 'KK' },
  ]
  const QUERIES = [
    '', 'gar', 'greenhouse beds', 'GARDEN', 'zzz', '  ', undefined, null, 'beds   garden', ' log\tgarden\n', 'log garden zzz', 'café', 'cafe', 'CAFÉ', 'café', 'münster', 'MÜNSTER', 'école', 'e', '́', 'é',
    'σοφοσ', 'σοφος', 'οδος', 'Σ', 'i̇stanbul', 'istanbul', 'İ', 'i', 'strasse', 'STRASSE', 'straße', 'STRAßE', '5', 'true', 'only', 'ONLY A', 'undefined', 'null',
    'a b c', 'a b', ' garden ', 'gar​den', '🏃', 'run 🏃', 'k', 'K', 'KK', 'twice run', 'run  twice', ' ',
  ]
  const queryTrackers = [...QUERY_VALUES.map((value, i) => ({ substrate: 'list', uri: uriOf('list', `q${i}`), rkey: `q${i}`, value })), null, { substrate: 'list', uri: uriOf('list', 'bare'), rkey: 'bare' }]
  const query = {
    trackers: queryTrackers.map((t) => row({ t: t === null ? undefined : t })),
    queries: QUERIES.map((q) => row({ q: q === null ? undefined : q })),
    matches: queryTrackers.map((t) => QUERIES.map((q) => T.matchesQuery(t, q))),
  }

  const URIS = [
    challengeUri, spaceChallengeUri, uriOf('number', 'water'), uriOf('number', 'sp', GROUP_SPACE), GROUP_SPACE, undefined, null, '', 'at://', `at://${DID}/${NS}.challenge`, `at://${DID}/${NS}.challenge/`, `at://${DID}/${NS}.challenge/c1/extra`,
    `at:///${NS}.challenge/c1`, `at://${DID}//${NS}.challenge/c1`, `https://${DID}/${NS}.challenge/c1`, ` ${challengeUri}`, `${challengeUri}\n`, `at://${DID}/${NS}.Challenge/c1`, `at://${DID}/${NS}.challenges/c1`, `at://${DID}/́${NS}.challenge/c1`,
    `at://${DID}/space/${NS}.challenge/c1`, `${GROUP_SPACE}/${DID}/${NS}.challenge`, `${GROUP_SPACE}/${DID}//c1`, `${GROUP_SPACE}/${DID}/${NS}.challenge/c1/more`, `at://a/space`, `at://a/space/${NS}.challenge`,
  ]
  const challenges = URIS.map((uri) => row({ uri: uri === null ? undefined : uri, r: F.isChallengeUri(uri) }))

  return {
    about:
      'trackers.js and folders.js. lists: a store\'s `trackers` and `folders`, and for them groupTracks(trackers, folders) as `groups`, each group\'s `tracks` named by their place in `trackers`; `byFolder`, the same with each `folderUri`; archivedTracks as `archived`; trackerFolders as places in `folders`; isSpaceDescriptor of each folder as `descriptors`; folderWords as `words`; seedMembers(folder, trackers) of each folder as `seeds`; `candidates`, folderCandidates(trackers, null) and then of each folder; and for the list `members`, with the trackers folderCandidates(trackers, null) gives as the ones shown: shownMembers as `shown`, outsideMembers as `outside`, moveMember(members, from, to, isShown) as `moves` and setMember(members, uri, into) as `sets`. A name that is not a string is written as its text. query: matchesQuery(trackers[i].t, queries[j].q) as matches[i][j]. challenges: isChallengeUri(uri). A key left out is an argument or a property the JS was not given.',
    lists,
    query,
    challenges,
  }
}

/* ---- quicklog.js ---------------------------------------------------------------------- */

async function quicklogFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const Q = await load('src/utils/quicklog.js')
  readsAll(fail, 'quicklog.js', Q, [
    'QL_MODES', 'normalizeQuickLog', 'referencedUris', 'findItemSize', 'findTap', 'modeFor', 'resolveLayout', 'stripUri', 'setUriSize', 'setTap', 'moveTopTo', 'moveChildTo', 'addFolder', 'updateFolder', 'ungroupFolder', 'assignFolder',
    'tapOptions', 'resolveTap', 'applyMode',
  ])
  const r = random(401 + seed)

  // A folder with no id gets one from generateRkey, which reads the clock.
  // The row writes those ids `new0`, `new1`, in the order they were made;
  // the port is handed a maker that counts the same way.
  function normalized(raw) {
    const out = Q.normalizeQuickLog(raw)
    const folders = Array.isArray(raw?.items) ? raw.items.filter((it) => it && typeof it === 'object' && it.type === 'folder') : []
    let made = 0
    let at = 0
    for (const item of out.items) {
      if (item.type !== 'folder') continue
      if (!folders[at].id) item.id = `new${made++}`
      at++
    }
    return out
  }

  // Two spellings of one character are two URIs to the JS (`===`, a Set, `includes`) and one to Swift's `==`: a composed and a
  // decomposed e with an acute, K and the Kelvin sign, a Hangul syllable and its two jamo. Written with escapes, so that nothing
  // which normalizes this file's text can turn one into the other.
  const SPELLED = ['at://d/c/\u00e9', 'at://d/c/e\u0301', 'at://d/c/K', 'at://d/c/\u212a', 'at://d/c/\uac00', 'at://d/c/\u1100\u1161']
  if (new Set(SPELLED).size !== SPELLED.length || new Set(SPELLED.map((u) => u.normalize('NFC'))).size !== SPELLED.length / 2) fail('SPELLED is no longer three pairs of spellings')
  // The committed rows draw from plain names; a larger run draws from the first pair of spellings too.
  const URIS = times > 1 ? ['a', 'b', 'c', 'd', 'e', 'f', 'g', SPELLED[0], SPELLED[1]] : ['a', 'b', 'c', 'd', 'e', 'f', 'g']
  const wildTracker = () =>
    r.pick([
      null, 'junk', 5, [], {}, { uri: 5 }, { type: 'tracker' }, { uri: r.pick(URIS) }, { type: 'tracker', uri: r.pick(URIS), size: r.pick(['square', 'full', 'huge', 5, null, undefined]) },
      row({ type: r.pick(['tracker', 'other', undefined]), uri: r.pick(URIS), size: r.pick(['square', 'full']), tap: r.pick(['p1', 'done', 'missed', '', null, 0, 5, undefined]), presetId: r.pick(['old', '', undefined, undefined]), extra: r.pick([undefined, 1]) }),
    ])
  const wildItem = () =>
    r.chance(0.3)
      ? row({ type: 'folder', id: r.pick(['f', 'g', '', undefined, null, 0, 7]), name: r.pick(['Morning', '', undefined, null, 5]), icon: r.pick(['☀️', '', undefined, null]), items: r.pick([undefined, null, 'x', [], ...Array.from({ length: 4 }, () => Array.from({ length: r.int(0, 4) }, wildTracker))]), extra: r.pick([undefined, true]) })
      : wildTracker()
  const normalizeCases = [
    // 05 §5.17's row.
    { items: [{ type: 'tracker', uri: 'a', size: 'square', presetId: 'p1' }, { type: 'folder', id: 'f', name: '', items: [{ uri: 'b' }, { uri: 5 }, 'junk'] }, null, { uri: 'c', size: 'huge' }], removed: ['d', 7] },
    null, undefined, {}, 'abc', 5, [], { items: 'abc', removed: 'abc' }, { items: null, removed: null }, { items: [], removed: [] }, { removed: ['a', null, 5, ['b'], { uri: 'c' }, '', 'a'] },
    { items: [{ type: 'folder' }, { type: 'folder', id: 'kept' }, { type: 'folder', id: '' }, { type: 'Folder', uri: 'a' }, { type: 'folder', uri: 'a' }] },
    { items: [{ uri: 'a', tap: null, presetId: 'old' }, { uri: 'b', tap: '', presetId: 'old' }, { uri: 'c', tap: 0, presetId: 'old' }, { uri: 'd', tap: 'p1', presetId: 'old' }, { uri: 'e', presetId: '' }] },
  ]
  while (normalizeCases.length < 70 * times) normalizeCases.push(row({ items: r.pick([undefined, ...Array.from({ length: 5 }, () => Array.from({ length: r.int(0, 6) }, wildItem))]), removed: r.chance(0.6) ? Array.from({ length: r.int(0, 3) }, () => r.pick([...URIS, 7, null])) : undefined }))
  const normalize = normalizeCases.map((raw) => row({ raw: raw === null ? undefined : raw, r: normalized(raw) }))

  // Well-formed arrangements, as the store holds one after normalizing, and what each function makes of them.
  const tracker = () => row({ type: 'tracker', uri: r.pick(URIS), size: r.pick(['full', 'full', 'square']), tap: r.pick([undefined, undefined, 'p1', 'p2', 'done', 'missed']) })
  const state = () =>
    Q.normalizeQuickLog({
      items: Array.from({ length: r.int(0, 6) }, () => (r.chance(0.3) ? { type: 'folder', id: r.pick(['f', 'g', 'h']), name: r.pick(['Morning', 'Evening']), icon: r.pick([undefined, '☀️']), items: Array.from({ length: r.int(0, 4) }, tracker) } : tracker())),
      removed: Array.from({ length: r.int(0, 3) }, () => r.pick(URIS)),
    })
  const n = normalized(normalizeCases[0])
  const states = [n, { items: [], removed: [] }]
  while (states.length < 18 * times) states.push(state())
  // Arrangements that hold one spelling of a URI where the other is asked for, removed or live. They come last, so the draws above stay as they were.
  const [E1, E2, K1, K2, H1, H2] = SPELLED
  const spelledFrom = states.length
  states.push(
    Q.normalizeQuickLog({ items: [{ type: 'tracker', uri: E1, size: 'square', tap: 'p1' }, { type: 'tracker', uri: E2 }], removed: [] }),
    Q.normalizeQuickLog({ items: [{ type: 'folder', id: 'f', name: 'Morning', items: [{ uri: E1, size: 'square', tap: 'p2' }, { uri: K1 }] }, { type: 'tracker', uri: H2 }], removed: [E2, K2] }),
    Q.normalizeQuickLog({ items: [{ type: 'tracker', uri: K2, size: 'square' }, { type: 'folder', id: 'g', name: 'Evening', items: [{ uri: K1 }, { uri: H1, tap: 'done' }] }, { type: 'tracker', uri: K2 }], removed: [H2, H2] }),
    Q.normalizeQuickLog({ items: [], removed: [E1] }),
    // A folder whose trackers differ only by spelling: a move among them changes the list, though Swift's `==` calls the two lists equal.
    Q.normalizeQuickLog({ items: [{ type: 'folder', id: 'h', name: 'Twins', items: [{ uri: E1 }, { uri: E2 }, { uri: K1 }, { uri: K2 }] }, { type: 'tracker', uri: H1 }, { type: 'tracker', uri: H2 }], removed: [] }),
  )

  const active = (uris) => uris.map((uri) => ({ substrate: 'number', uri, rkey: uri, value: { name: uri } }))
  const ops = []
  const push = (on, op, args, result) => ops.push(row({ on, op, ...args, r: result }))
  states.forEach((s, on) => {
    const { items } = s
    // The first state is 05 §5.17's and gets every call; the rest get a helping.
    const spelled = on >= spelledFrom
    const whole = on === 0 || spelled
    const some = (list, count) => (whole ? list : Array.from({ length: count }, () => r.pick(list)))
    const uris = spelled ? SPELLED : whole ? ['a', 'b', 'c', 'd', 'z'] : [r.pick(URIS), r.pick([...URIS, 'z'])]
    const folderIds = [...new Set(items.filter((it) => it.type === 'folder').map((it) => it.id)), 'nope']
    // A Set's values, in the order they were first added.
    const referenced = [...Q.referencedUris(items)]
    if (referenced.some((uri) => typeof uri !== 'string')) fail('quicklog.js#referencedUris holds something that is no URI')
    push(on, 'referenced', {}, referenced)
    for (const uri of uris) {
      const tap = Q.findTap(items, uri)
      push(on, 'find', { uri }, row({ size: Q.findItemSize(items, uri) ?? undefined, tap, mode: Q.modeFor(s, uri) }))
      push(on, 'strip', { uri }, Q.stripUri(items, uri))
      // A spelled arrangement gets one of each kind of change: what it is there for is which items a URI finds.
      for (const size of spelled ? ['square'] : some(['full', 'square'], 1)) push(on, 'setSize', { uri, size }, Q.setUriSize(items, uri, size))
      for (const tapTo of spelled ? ['p9', undefined] : some(['p9', '', undefined], 1)) push(on, 'setTap', { uri, tap: tapTo }, Q.setTap(items, uri, tapTo))
      for (const folderId of spelled ? [undefined, folderIds[0]] : some([undefined, '', ...folderIds], 2)) push(on, 'assign', { uri, folderId }, Q.assignFolder(items, uri, folderId))
      for (const mode of some(Q.QL_MODES, 2)) push(on, 'mode', { uri, mode }, Q.applyMode(s, uri, mode))
    }
    const lives = spelled ? [[E2], [E1], [E1, E2], [E2, E1], SPELLED, [...SPELLED].reverse(), [K2, H1, 'a'], []] : whole ? [['a', 'b', 'e', 'd']] : [URIS, [r.pick(URIS), r.pick(URIS), r.pick(URIS)]]
    for (const list of lives) push(on, 'resolve', { active: list }, Q.resolveLayout(s, active(list)))
    // Of the calls that name no URI, these arrangements get the moves alone: the arrangements above have the rest.
    if (spelled) {
      for (const [from, to] of [[0, 1], [1, 0], [0, items.length - 1]]) push(on, 'moveTop', { from, to }, Q.moveTopTo(items, from, to))
      for (const folderId of folderIds) for (const [from, to] of [[0, 1], [1, 0], [2, 3], [0, 3], [0, 0], [0, 9]]) push(on, 'moveChild', { folderId, from, to }, Q.moveChildTo(items, folderId, from, to))
      return
    }
    for (const [from, to] of some([[0, 0], [0, 1], [1, 0], [0, items.length - 1], [items.length - 1, 0], [0, items.length], [-1, 0], [r.int(0, 5), r.int(0, 5)]], 3)) push(on, 'moveTop', { from, to }, Q.moveTopTo(items, from, to))
    for (const folderId of some(folderIds, 2)) {
      for (const [from, to] of some([[0, 1], [1, 0], [0, 0], [0, 3], [2, 0], [0, 9]], 2)) push(on, 'moveChild', { folderId, from, to }, Q.moveChildTo(items, folderId, from, to))
      push(on, 'ungroup', { folderId }, Q.ungroupFolder(items, folderId))
      for (const patch of some([{ name: 'Renamed' }, { icon: '🌙' }, { name: 'Both', icon: '🌙' }], 1)) push(on, 'update', { folderId, ...patch }, Q.updateFolder(items, folderId, patch))
    }
    for (const name of some(['Lunch', '  Spaced  ', '', '   ', undefined], 1)) {
      const added = Q.addFolder(items, name)
      // The new folder's id is generateRkey's: written `new0` here.
      if (added.items.at(-1).id !== added.id || !/^[2-7a-z]{13}$/.test(added.id)) fail('quicklog.js#addFolder no longer names its new folder by a TID')
      added.items.at(-1).id = 'new0'
      push(on, 'addFolder', { name }, added.items)
    }
  })
  // 05 §5.17's moves of a plain list.
  if (Q.moveTopTo(['x', 'y', 'z'], 0, 2).join() !== 'y,z,x' || Q.moveTopTo(['x', 'y'], 1, 1).join() !== 'x,y') fail('quicklog.js#moveTopTo no longer moves as 05 §5.17 says')
  for (const mode of Q.QL_MODES) if (!['off', 'full', 'square'].includes(mode)) fail(`quicklog.js has a mode ${mode} the port does not`)

  // One-tap actions, by substrate and input method.
  const presets = [{ id: 'p1', value: 2 }, { id: 'p2', label: 'Big', value: 5 }]
  const t = (substrate, value) => ({ substrate, uri: uriOf(substrate, 't'), rkey: 't', value })
  const TAP_TRACKERS = [
    // 05 §5.17's rows.
    t('number', { inputMethod: 'counter', presets }), t('number', { inputMethod: 'toggle' }),
    t('number', { inputMethod: 'toggle', presets }), t('number', { inputMethod: 'value', presets }), t('number', { inputMethod: 'rating', presets: [] }), t('number', { inputMethod: 'value' }), t('number', {}),
    t('number', { inputMethod: 'value', presets: [{ id: 'a', label: '', value: 0 }, { id: 'b', value: 12.5 }, { id: 'c' }, { label: 'No id', value: 1 }, { id: 'e', label: 5, value: 1 }, { id: 'f', label: 'x', value: null }] }),
    t('number', { inputMethod: 'value', presets: [{ label: 'First has no id' }, { id: 'second', label: 'Second' }] }),
    t('time', { inputMethod: 'clock', presets }), t('time', {}), t('project', { presets }), t('list', { inputMethod: 'note' }), t('list', { inputMethod: 'toggle' }), t('dataset', { inputMethod: 'form' }), t('game', { inputMethod: 'scorecard' }), t('game', { presets }),
  ]
  const TAP_ITEMS = [undefined, null, { type: 'tracker', uri: 'a', size: 'square' }, ...['p1', 'p2', 'nope', 'missed', 'done', '', 'second', 'c'].map((tap) => ({ type: 'tracker', uri: 'a', size: 'square', tap })), { type: 'folder', id: 'f', name: 'F', items: [] }]
  const labelFor = (p) => `#${p.id ?? ''}`
  const taps = TAP_TRACKERS.map((tracker) => {
    const plain = Q.tapOptions(tracker)
    return row({
      t: tracker,
      options: plain.options.map((o) => row({ value: o.value, label: String(o.label) })),
      def: plain.def,
      labelled: Q.tapOptions(tracker, labelFor).options.map((o) => o.label),
      resolved: TAP_ITEMS.map((item) => row({ item: item === null ? undefined : item, tap: Q.resolveTap(tracker, item) })),
    })
  })

  return {
    about:
      'quicklog.js. modes: QL_MODES. normalize: normalizeQuickLog(raw); a folder that had no id is given `new0`, `new1`, ... in the order they were made, where the JS made a TID. states: arrangements as normalizeQuickLog returns them. ops: for the state `on`, by `op`: referenced (referencedUris, the values of the Set in the order they were added), find (findItemSize, findTap and modeFor of `uri` as `size`, `tap` and `mode`), strip (stripUri), setSize (setUriSize), setTap (setTap), assign (assignFolder), mode (applyMode, the whole state), resolve (resolveLayout against trackers with the URIs of `active`), moveTop (moveTopTo), moveChild (moveChildTo), ungroup (ungroupFolder), update (updateFolder with { name, icon }), addFolder (addFolder\'s items, the new folder\'s id written `new0`). taps: tapOptions(t) as `options` and `def`, its labels with labelFor = (p) => `#${p.id ?? \'\'}` as `labelled`, and resolveTap(t, item) for each `item` as `resolved`. A key left out is an argument or a property the JS was not given, or an answer that is undefined.',
    modes: Q.QL_MODES,
    normalize,
    states,
    ops,
    taps,
  }
}

/* ---- guardrails.js and entryActions.js ---------------------------------------------------- */

async function entriesFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const G = await load('src/utils/guardrails.js')
  const E = await load('src/utils/entryActions.js')
  readsAll(fail, 'guardrails.js', G, ['checkGuardrail', 'hasGuardrail'])
  readsAll(fail, 'entryActions.js', E, ['editTargetFor', 'deleteActionFor', 'photoCount', 'deletedWords', 'deleteEntry', 'liveEntryFor', 'readingOf'])
  const r = random(501 + seed)

  /* -- guardrails ---------------------------------------------------------------- */

  const BOUNDS = [
    null, undefined, {}, { min: 400, max: 1200 }, { max: 30 }, { min: 0 }, { step: 1 }, { min: null, max: null }, { min: '400' }, { max: '12a' }, { min: true }, { max: [500] }, { min: 12.5 }, { max: 12345 }, { min: -10, max: 10 }, { min: 5, max: 1 },
    'abc', [1], { max: 0 }, { max: 1e21 }, { min: { a: 1 } }, { max: '' }, { min: ' 7 ' }, { min: 1234567, max: 7654321 }, { min: false },
  ]
  const FINALS = [1300, 350, 30, 31, 0, -1, 20000, 12345, 400, 1200, 1, 5, 1234566, 7654322, null, undefined]
  const guardCases = [
    // 05 §5.17's rows: [entry, final, scale, unit].
    [{ min: 400, max: 1200 }, 1300, 1, 'kg'], [{ min: 400, max: 1200 }, 350, 1, 'kg'], [{ max: 30 }, 30], [{ max: 12345 }, 20000, 1], [null, 5], [{ min: 0 }, 5], [{ step: 1 }, 5], [undefined, 5],
    [{ min: 400, max: 1200 }, 400, 1, 'kg'], [{ min: 400, max: 1200 }, 1200, 1, 'kg'], [{ min: 400, max: 1200 }, null, 1, 'kg'], [{ min: 400, max: 1200 }, undefined], [{ min: 5, max: 1 }, 3], [{ max: 30 }, 31, 0, ' '], [{ max: 30 }, 31, 0, ''],
    [{ max: 1234567 }, 2000000, 3, 'ml'], [{ max: 1234567 }, 2000000, 6], [{ max: 1234567 }, 2000000, 9], [{ max: 1234567 }, 2000000, -2], [{ min: 1 }, 0, 6, 'g'],
  ]
  for (const entry of BOUNDS) for (const final of [1300, 0, -1]) guardCases.push([entry, final])
  while (guardCases.length < 260 * times) {
    const c = [r.pick(BOUNDS), r.pick(FINALS)]
    if (r.chance(0.7)) c.push(r.pick([0, 0, 1, 2, 3, 6, 9]))
    if (c.length === 3 && r.chance(0.6)) c.push(r.pick(['', 'kg', ' ', 'glasses']))
    guardCases.push(c)
  }
  const guardrails = guardCases.map(([entry, final, ...rest]) => {
    const out = G.checkGuardrail(entry, final, ...rest)
    if (out.ok !== (out.message === undefined)) fail('guardrails.js#checkGuardrail no longer answers ok, or not with a message')
    return row({ entry: entry === null ? undefined : entry, final: final === null ? undefined : final, scale: rest[0], unit: rest[1], ok: out.ok, message: out.message, has: G.hasGuardrail(entry) })
  })

  /* -- entry actions ------------------------------------------------------------- */

  const t = (substrate, rkey, value) => ({ substrate, uri: uriOf(substrate, rkey), rkey, value })
  const blob = (cid) => ({ $type: 'blob', ref: { $link: cid }, mimeType: 'image/jpeg', size: 1234 })
  const TRACKERS = [
    t('number', 'run', { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1 }), t('number', 'floss', { name: 'Floss', inputMethod: 'toggle', scale: 0 }), t('number', 'water', { name: 'Water', inputMethod: 'counter', unit: 'glasses' }),
    t('number', 'mood', { name: 'Mood', inputMethod: 'rating', scale: 0 }), t('number', 'odd', { name: 'Odd', inputMethod: 'value', unit: 5, scale: '2' }), t('number', 'fine', { name: 'Fine', inputMethod: 'value', unit: 'kg', scale: 3 }),
    t('number', 'bare', {}), t('time', 'reading', { name: 'Reading', inputMethod: 'clock' }), t('time', 'tog', { name: 'Odd clock', inputMethod: 'toggle' }), t('list', 'garden', { name: 'Garden log', inputMethod: 'note' }),
    t('list', 'ltog', { name: 'Odd list', inputMethod: 'toggle' }), t('dataset', 'strength', { name: 'Strength', inputMethod: 'form' }), t('game', 'darts', { name: 'Darts', inputMethod: 'scorecard', unit: 'pts' }),
    t('game', 'gtog', { name: 'Odd game', inputMethod: 'toggle' }), t('project', 'kitchen', { name: 'Kitchen reno' }), t('project', 'ptog', { name: 'Odd project', inputMethod: 'toggle', unit: 'steps', scale: 2 }),
  ]
  const e = (rkey, value) => row({ rkey, value })
  const ENTRIES = [undefined, null, e('e1', { date: '2026-10-14', value: 80 }), e('', {}), e('e2', { date: '', value: 1 }), e('e3'), e(undefined, { date: '2026-10-15' }), e('e4', { date: null })]
  const OPTS = [undefined, {}, { milestoneId: 'm1' }, { item: { date: '2026-10-17' } }, { milestoneId: '', item: { date: '' } }, { item: {} }, { milestoneId: null, item: null }, { milestoneId: 'm2', item: { date: '2026-10-17' } }]
  const edits = []
  for (const tracker of TRACKERS) {
    for (const entry of ENTRIES) {
      for (const opts of OPTS) {
        const out = opts === undefined ? E.editTargetFor(tracker, entry) : E.editTargetFor(tracker, entry, opts)
        if (out.uri !== tracker.uri) fail('entryActions.js#editTargetFor no longer names the tracker')
        if (out.kind === 'entry' && (out.entry !== (entry ?? null) || out.item !== (opts?.item ?? null))) fail('entryActions.js#editTargetFor no longer hands the entry and the line on')
        edits.push(row({ t: tracker.rkey, entry: entry === null ? undefined : entry, milestoneId: opts?.milestoneId ?? undefined, item: opts?.item ?? undefined, kind: out.kind, date: out.date ?? undefined, rkey: out.rkey ?? undefined }))
      }
    }
  }
  const actions = TRACKERS.map((tracker) => ({ t: tracker.rkey, r: E.deleteActionFor(tracker) }))

  const IMAGES = [undefined, null, [], 'abc', {}, 5, [{ image: blob('c1'), alt: 'Rows' }, { image: blob('c2') }], [{ alt: 'no blob' }], [{ image: blob('c1') }, null, 'x', { image: null }, { image: '' }, { image: 'cid' }, { image: 0 }, { image: {} }, [], { image: [] }], [{ image: true }]]
  const photos = [...IMAGES.map((images) => e('p', row({ date: '2026-10-14', images }))), undefined, null, e('p')].map((entry) => row({ entry: entry === null ? undefined : entry, r: E.photoCount(entry) }))
  const words = [-1, 0, 1, 2, 3, 10, 100].map((n) => ({ n, r: E.deletedWords(n) }))
  if (E.deletedWords() !== E.deletedWords(0)) fail('entryActions.js#deletedWords reads no count and none differently')

  // liveEntryFor: a tracker's entries and a line's rkey or date.
  const liveEntries = [
    e('a1', { date: '2026-10-14', value: 1 }), e('a2', { date: '2026-10-15', value: 2 }), e('a3', { date: '2026-10-15', value: 3 }), e('a2', { date: '2026-10-16', value: 4 }), e('a5', { value: 5 }), e('a6', { date: null, value: 6 }), e('a7', { date: '', value: 7 }),
  ]
  const REFS = [undefined, {}, { date: '2026-10-15' }, { rkey: 'a2' }, { rkey: 'a2', date: '2026-10-14' }, { rkey: 'gone' }, { date: '2026-10-01' }, { date: '' }, { rkey: '' }, { date: null }, { rkey: null }, { rkey: 'a5' }, { rkey: 'a6', date: '2026-10-16' }]
  const live = []
  for (const tracker of [TRACKERS[0], TRACKERS[7], TRACKERS[9], TRACKERS[11], TRACKERS[12], TRACKERS[14]]) {
    for (const ref of REFS) {
      const found = ref === undefined ? E.liveEntryFor(tracker, liveEntries) : E.liveEntryFor(tracker, liveEntries, ref)
      live.push(row({ t: tracker.rkey, rkey: ref?.rkey ?? undefined, date: ref?.date ?? undefined, r: found ? liveEntries.indexOf(found) : -1 }))
    }
  }
  if (E.liveEntryFor(null, liveEntries, { rkey: 'a1' }) !== null || E.liveEntryFor(TRACKERS[0], null, { date: 'x' }) !== null) fail('entryActions.js#liveEntryFor no longer reads no tracker, or no entries, as nothing')

  // readingOf: a figure read up close.
  const VALUES = [80, 0, 1, 2, 2100, 59, 60, 3600, 3660, 86399, '80', null, undefined, true, false, 1.5, -5, 'abc', [3], 12345678, 0.4, 999, 1000, 123456]
  const readings = []
  for (const tracker of TRACKERS) {
    for (const value of VALUES) readings.push(row({ t: tracker.rkey, entry: e('r', row({ date: '2026-10-14', value })), r: E.readingOf(tracker, e('r', row({ date: '2026-10-14', value }))) }))
    readings.push({ t: tracker.rkey, r: E.readingOf(tracker, null) }, { t: tracker.rkey, milestone: true, r: E.readingOf(tracker, null, { milestone: true }) }, { t: tracker.rkey, entry: e('r'), r: E.readingOf(tracker, e('r')) })
  }

  // deleteEntry: what it calls, what it says, and whether it asked.
  const byKey = Object.fromEntries(TRACKERS.map((tr) => [tr.rkey, tr]))
  const withPhotos = e('ph', { date: '2026-10-14', value: 1, note: 'Bean rows', images: [{ image: blob('c1'), alt: 'Rows' }, { image: blob('c2') }] })
  const onePhoto = e('p1', { date: '2026-10-14', value: 1, images: [{ image: blob('c1') }] })
  const plain = e('pl', { date: '2026-10-14', value: 1, note: 'Watered' })
  const DELETES = [
    // 05 §5.17's rows: [tracker, entry, { milestoneId, confirm, toast }].
    ['run', e('d1', { date: '2026-10-15', value: 80 }), { toast: true }], ['reading', e('d2', { date: '2026-10-15', value: 2100 }), { toast: true }], ['kitchen', undefined, { toast: true, milestoneId: 'm2' }],
    ['garden', undefined, { toast: true }], ['kitchen', plain, { toast: true }], [undefined, plain, { toast: true }],
    // With photos (check-journalboard).
    ['garden', withPhotos, { toast: true }], ['garden', withPhotos, { toast: true, confirm: 'no' }], ['garden', withPhotos, { toast: true, confirm: 'yes' }], ['strength', { ...withPhotos, rkey: 'r1' }, { toast: true, confirm: 'yes' }],
    ['garden', plain, { toast: true, confirm: 'yes' }], ['garden', onePhoto, { toast: true, confirm: 'yes' }], ['run', { ...withPhotos, rkey: 'n1' }, { toast: true, confirm: 'yes' }], ['run', { ...withPhotos, rkey: 'n1' }, { toast: true }],
    // The rest.
    ['run', e('d3', { value: 80 }), { toast: true }], ['run', e('d4', { date: '', value: 80 }), { toast: true }], ['run', e('d5', { date: '2026-10-15' }), {}], ['darts', e('d6', { date: '2026-10-15' }), { toast: true }], ['strength', e('d7', { date: '2026-10-15' }), { toast: true }],
    ['garden', plain, {}], ['garden', withPhotos, { confirm: 'yes' }], ['kitchen', plain, { milestoneId: 'm1', confirm: 'no' }], ['run', undefined, { milestoneId: 'm1', toast: true }], ['run', plain, { milestoneId: '', toast: true }], ['floss', e('', { date: '2026-10-15' }), { toast: true }],
  ]
  // How long the web keeps a toast handed these arguments: the delay of the
  // timer toastStore.js#pushToast starts for it (no timer: it stays). The
  // toast store is asked, so its default is its own and is typed nowhere.
  const T = await load('src/state/toastStore.js')
  if (typeof T.pushToast !== 'function' || typeof T.dismissToast !== 'function') fail('toastStore.js no longer exports pushToast and dismissToast')
  function staysFor(args) {
    const real = globalThis.setTimeout
    const delays = []
    globalThis.setTimeout = (fn, ms) => (delays.push(ms), 0)
    let id
    try {
      id = T.pushToast(...args)
    } finally {
      globalThis.setTimeout = real
    }
    T.dismissToast(id)
    if (delays.length > 1 || (delays.length && !(Number.isInteger(delays[0]) && delays[0] > 0))) fail('toastStore.js#pushToast times a toast another way now')
    return delays[0]
  }
  if (staysFor(['x', 'info', 0]) !== undefined) fail('toastStore.js#pushToast no longer keeps a toast with a ttl of 0 up')

  const deletes = []
  for (const [key, entry, opts] of DELETES) {
    const tracker = key ? byKey[key] : null
    const calls = []
    const names = ['clearDay', 'deleteTimeEntry', 'deleteListEntry', 'deleteRow', 'deleteGameSession', 'toggleMilestone', 'restoreEntry']
    // What each call was handed after the tracker: a date, a milestone id, or the entry (by its rkey).
    const told = Object.fromEntries(names.map((name) => [name, async (tr, arg) => calls.push([name, tr === tracker ? null : 'ANOTHER TRACKER', arg && typeof arg === 'object' ? (arg === entry ? `entry ${arg.rkey}` : 'ANOTHER ENTRY') : arg ?? null])]))
    const toasts = []
    let asked
    const deps = row({
      actions: told,
      toast: opts.toast ? (...a) => toasts.push(a) : undefined,
      milestoneId: opts.milestoneId,
      confirm: opts.confirm ? async (w) => ((asked = w.photos), opts.confirm === 'yes') : undefined,
    })
    const result = await E.deleteEntry(tracker, entry ?? null, deps)
    const said = []
    for (const args of toasts) {
      const [text, kind, ttl, action, ...more] = args
      if (more.length || (action && (Object.keys(action).join() !== 'label,onAction' || typeof action.onAction !== 'function'))) fail('entryActions.js#deleteEntry hands its toast something else now')
      const stays = staysFor(args)
      // The port hands its toast a time every time (00 §3.12: to ToastCenter.push no time is a toast that stays), so the JS must not hand one that stays.
      if (stays === undefined) fail('entryActions.js#deleteEntry shows a toast that stays now')
      said.push(row({ text, kind, ttl, undo: action?.label, stays }))
      if (action) await action.onAction()
    }
    if (calls.some((c) => c[1] !== null || c[2] === 'ANOTHER ENTRY')) fail('entryActions.js#deleteEntry called the store with another tracker or entry')
    deletes.push(row({ t: key, entry, milestoneId: opts.milestoneId, confirm: opts.confirm, toast: opts.toast || undefined, r: result, calls: calls.map(([name, , arg]) => [name, arg]), toasts: said, asked }))
  }
  if ((await E.deleteEntry(byKey.run, plain)) !== false || (await E.deleteEntry(byKey.run, plain, {})) !== false) fail('entryActions.js#deleteEntry no longer refuses without the store calls')

  return {
    about:
      'guardrails.js and entryActions.js, in en_US. guardrails: checkGuardrail(entry, final, scale, unit) as `ok` and `message`, and hasGuardrail(entry) as `has`. trackers: the trackers the rows below name by `t` (their rkey). edits: editTargetFor(tracker, entry, { milestoneId, item }) as `kind`, `date` and `rkey`. actions: deleteActionFor(tracker). photos: photoCount(entry). words: deletedWords(n). liveEntries and live: liveEntryFor(tracker, liveEntries, { rkey, date }) as the place of the entry it found in `liveEntries`, -1 for none. readings: readingOf(tracker, entry, { milestone }). deletes: deleteEntry(tracker, entry, { actions, toast, milestoneId, confirm }) as `r`; `confirm` is how the confirm handed in answers (none where the key is left out) and `asked` the photo count it was told; `toast` says a toast function was handed in; `calls` are the store calls in order, each with what it was handed after the tracker (a date, a milestone id, or `entry <rkey>` for the entry itself), the Undo\'s `restoreEntry` last where a toast offered one and it was pressed; `toasts` are the toast\'s arguments (`ttl` in milliseconds, left out where the JS handed none; `undo` the action\'s label) and `stays`, how many milliseconds state/toastStore.js#pushToast keeps a toast handed those arguments (the delay of the timer it starts: its own default where there is no `ttl`, and at least ACTION_TTL where there is an action). A key left out is an argument or a property the JS was not given.',
    guardrails,
    trackers: TRACKERS,
    edits,
    actions,
    photos,
    words,
    liveEntries,
    live,
    readings,
    deletes,
  }
}

/* ---- youNotifications.js, firstRunProfile.js and isEmojiGlyph -------------------------------- */

async function peopleFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const Y = await load('src/utils/youNotifications.js')
  const P = await load('src/utils/firstRunProfile.js')
  const M = await load('src/constants/emojis.js')
  readsAll(fail, 'youNotifications.js', Y, ['notificationTitle', 'notificationQuote', 'notificationMeta', 'actorInitials'])
  readsAll(fail, 'firstRunProfile.js', P, ['isRecordNotFound', 'probeBskyProfile', 'inviterName', 'inviterHandle', 'profileWrite'])
  readsAll(fail, 'emojis.js', M, ['EMOJI_CATEGORIES', 'ALL_EMOJIS', 'SUGGESTED_EMOJIS', 'isEmojiGlyph'])
  const v8Only = stampGuard(fail)
  const zone = Intl.DateTimeFormat().resolvedOptions().timeZone

  /* -- the Notifications page's rows ------------------------------------------------ */

  const r = random(601 + seed)
  const at = (h, mi) => new Date(2026, 9, 18, h, mi).toISOString()
  const TYPES = ['challenge_invite', 'challenge_join', 'follow', 'like', 'comment', 'referral']
  const ODD_TYPES = ['mystery', '', 'Follow', 'LIKE', 'liKe', 'comment ', 'reply']
  const HANDLES = [
    'sam.bsky.social', 'mira', 'miraokafor.bsky.social', 'a', '@already.at', '@@x', '@', '', ' spaced', 'é.test', 'é.test', 'ßeta.test', 'ﬁsh.test', 'ŉa.test', 'ǆx.test', 'ıi.test', 'ςσ.test', 'ǰ.test', 'ᾳ.test',
    'աb.test', 'ⓐⓑ.test', '😀a.test', 'a😀.test', '𐐨𐐩.test', 'x', '1a', '@́x', 'i̇x', 'ǅa',
  ]
  const DIDS = ['did:plc:zq3abc', 'did:plc:mira', 'did:web:example.com', 'did:plc:', 'did', '', 'zq', ':', 'did:plc:ß', 'did:plc:a😀', 'no colons here', 'did:plc:x:', 'a:b:c:de']
  const RECORDS = [
    {}, { name: 'Autumn kilometres' }, { name: 'Sunday long runs' }, { name: '' }, { name: 0 }, { name: 5 }, { name: null }, { name: true }, { name: ['a', 'b'] }, { name: { a: 1 } }, { name: '“quoted”' },
    { text: '  Nice hill repeats,\n how long was the climb?  ' }, { text: 'Dry at last' }, { text: '' }, { text: ' ' }, { text: 0 }, { text: 7 }, { text: 'line\nbreak\ttab nbsp　wide' }, { text: 'a\u0085b​c' }, { text: null }, { text: false },
    { text: true }, { text: ['x', 'y'] }, { text: { a: 1 } }, { text: '﻿ bom ﻿' }, { name: 'N', text: 'T' }, 'abc', ['x'], 7, true,
  ]
  const NAMES = [undefined, undefined, '', 'Mira Okafor', 'Jonas Berg', ' Sam Lee ', '  ', ' ', '​', 'Zoë “Zed” O’Neil', '\n\tTabbed\n']
  const rowCases = [
    // 05 §5.14 and check-friends: [n, name].
    [{ type: 'comment', actor_handle: 'sam.bsky.social', record: { text: '  Nice hill repeats,\n how long was the climb?  ' }, indexed_at: at(18, 50) }],
    [{ type: 'challenge_invite', actor_handle: 'mira', record: { name: 'Autumn kilometres' } }], [{ type: 'follow' }], [{ type: 'like', record: { text: 'not a reply' } }], [{ actor_handle: 'sam.bsky.social' }], [{ actor_did: 'did:plc:zq3abc' }], [{}],
    [{ type: 'comment', actor_handle: 'miraokafor.bsky.social', record: { text: 'Dry at last' } }, 'Mira Okafor'], [{ type: 'comment', actor_handle: 'miraokafor.bsky.social', record: { text: 'Dry at last' } }],
    [{ type: 'challenge_invite', actor_handle: 'jonas', record: { name: 'Sunday long runs' } }, 'Jonas Berg'], [{ type: 'follow' }, ''], [null], [undefined], [null, 'Mira Okafor'],
    ...TYPES.map((type) => [{ type, actor_handle: 'sam.test' }]), ...TYPES.map((type) => [{ type }, 'Sam Lee']), ...ODD_TYPES.map((type) => [{ type, actor_handle: 'sam.test', record: { text: 'x', name: 'y' } }]),
    ...HANDLES.map((actor_handle) => [{ type: 'follow', actor_handle, actor_did: 'did:plc:zq3abc' }]), ...DIDS.map((actor_did) => [{ type: 'like', actor_did }]),
    ...RECORDS.flatMap((record) => [[{ type: 'challenge_invite', actor_handle: 'mira', record }], [{ type: 'comment', record }]]),
    ...NAMES.map((name) => [{ type: 'like', actor_handle: 'sam.test' }, name]),
  ]
  const from = Date.parse('2026-10-01T00:00:00Z')
  while (rowCases.length < 330 * times) {
    const n = row({
      type: r.chance(0.85) ? r.pick(TYPES) : absentOr(r, ODD_TYPES, 0.3),
      actor_did: absentOr(r, DIDS, 0.3),
      actor_handle: absentOr(r, HANDLES, 0.3),
      record: r.chance(0.6) ? r.pick([...RECORDS, null]) : undefined,
      indexed_at: r.chance(0.7) ? (r.chance(0.1) ? r.pick(BROKEN_STAMPS) : stampOf(r, from + r.int(0, 20 * 86400000))) : r.pick([undefined, null, '']),
      created_at: r.chance(0.3) ? stampOf(r, from + r.int(0, 20 * 86400000)) : undefined,
    })
    rowCases.push(r.chance(0.5) ? [n] : [n, r.pick(NAMES)])
  }
  const notifications = rowCases.map(([n, ...rest]) => {
    if (v8Only(n?.indexed_at || n?.created_at)) fail('a notification row holds a timestamp only V8 reads')
    const name = rest[0]
    const title = rest.length ? Y.notificationTitle(n, name) : Y.notificationTitle(n)
    const [initials, lone] = withoutLone(Y.actorInitials(n))
    return row({ n: n === null ? undefined : n, name, title, quote: Y.notificationQuote(n), meta: Y.notificationMeta(n, false), metaNew: Y.notificationMeta(n, true), initials, lone: lone || undefined })
  })
  if (!notifications.some((x) => x.lone)) fail('no notification row cuts its initials inside a surrogate pair')

  /* -- first run's profile step ---------------------------------------------------------- */

  const errors = [
    // 05 §5.13.3's: the probe's errors.
    { code: 'RecordNotFound', status: 400 }, { status: 502 }, { message: 'Failed to fetch' }, null, undefined, {},
    { error: 'RecordNotFound' }, { status: 404 }, { status: 400 }, { status: 0 }, { code: 'recordnotfound' }, { code: 'RecordNotFound ' }, { code: '' }, { error: '' }, { code: 'InvalidRequest', error: 'RecordNotFound' }, { code: 'RecordNotFound', error: 'Other' },
    { message: 'Could not locate record: at://did:plc:x/app.bsky.actor.profile/self' }, { message: 'COULD NOT LOCATE RECORD' }, { message: 'could not locate  record' }, { message: 'could not locate\nrecord' }, { message: 'Record not found' }, { message: '' },
    { message: 'xcould not locate recordx' }, { message: 'Could Not Locate Record' }, { message: 'could not locate recorđ' }, { message: 'cöuld not locate record' }, { message: 'could not locate record́' }, { status: 500, message: 'could not locate record' },
    { code: 'ExpiredToken', status: 401, message: 'Token expired' }, { code: 'RecordNotFound', status: 502 },
  ]
  const notFound = errors.map((e) => row({ e: e === null ? undefined : e, r: P.isRecordNotFound(e) }))

  const REFS = ['mira.bsky.social', '@mira.bsky.social', ' mira ', 'did:plc:x', 'DID:plc:x', ' did:plc:x', '', '  ', undefined, null, '@@x', '@', ' @spaced', 'did:', 'did', '@did:plc:x', '́@x', '﻿mira']
  const P_HANDLES = [undefined, undefined, 'mira.bsky.social', '@mira', '', '@', '@@x', null]
  const P_NAMES = [undefined, undefined, 'Mira Okafor', '', ' ', null]
  const rp = random(602 + seed)
  const inviterCases = [
    // 05 §5.13.3's rows: [ref, profile].
    [{ did: 'did:plc:x', ref: 'did:plc:x' }, null], [{ did: 'did:plc:x', ref: 'mira.bsky.social' }, null], [{ did: 'did:plc:x', ref: 'did:plc:x' }, { displayName: 'Mira Okafor', handle: 'mira.bsky.social' }],
    [{ did: 'did:plc:x', ref: 'did:plc:x' }, { handle: 'mira.bsky.social' }], [null, null], [undefined, undefined], [{}, {}], [{ did: 'did:plc:x' }, { displayName: '' }],
    ...REFS.map((ref) => [row({ did: 'did:plc:x', ref }), undefined]), ...P_HANDLES.map((handle) => [{ did: 'did:plc:x', ref: 'ref.test' }, row({ handle })]), ...P_NAMES.map((displayName) => [{ ref: 'ref.test' }, row({ displayName, handle: 'h.test' })]),
  ]
  while (inviterCases.length < 100 * times) inviterCases.push([rp.chance(0.1) ? rp.pick([null, undefined]) : row({ did: 'did:plc:x', ref: rp.pick(REFS) }), rp.chance(0.3) ? rp.pick([null, undefined]) : row({ displayName: rp.pick(P_NAMES), handle: rp.pick(P_HANDLES) })])
  const inviters = inviterCases.map(([ref, profile]) => row({ ref: ref === null ? undefined : ref, profile: profile === null ? undefined : profile, name: P.inviterName(ref, profile), handle: P.inviterHandle(ref, profile) }))

  const draft = { displayName: 'Alex Rivera', description: 'Runs on Sundays' }
  const writeCases = [
    // 05 §5.13.3's rows: [mode, draft, typed].
    ['sync', draft, { name: true, bio: true }], ['import', draft, {}], ['fresh', draft, {}], ['fresh', draft, { name: true }],
  ]
  for (const mode of ['sync', 'import', 'fresh']) {
    for (const d of [undefined, {}, draft, { displayName: 'Only a name' }, { description: 'Only a bio' }, { displayName: '', description: '' }]) {
      for (const typed of [undefined, {}, { name: true }, { bio: true }, { name: true, bio: true }, { name: false, bio: false }]) writeCases.push([mode, d, typed])
    }
  }
  const writes = writeCases.map(([mode, d, typed]) => {
    const args = [mode]
    if (d !== undefined || typed !== undefined) args.push(d)
    if (typed !== undefined) args.push(typed)
    return row({ mode, draft: d, typed, r: P.profileWrite(...args) })
  })
  // Any mode but the first two is the last one.
  if (JSON.stringify(P.profileWrite('other', draft, { name: true })) !== JSON.stringify(P.profileWrite('fresh', draft, { name: true }))) fail('firstRunProfile.js#profileWrite no longer reads an unknown mode as fresh')

  /* -- the emoji catalogue ------------------------------------------------------------------ */

  const GLYPHS = ['PenLine', '💧', '', 'a b', undefined, null, ' ', 'pen-line', 'Pen_Line', 'pen line', ' PenLine ', '﻿PenLine', 'x', '-', '0', 'pén', 'pén', 'K', 'ſ', '❤️', '1️⃣', 'a\nb', 'Pen\n', 'star.fill', '​']
  const glyphs = GLYPHS.map((s) => row({ s: s === null ? undefined : s, r: M.isEmojiGlyph(s) }))
  const catalogue = {
    categories: M.EMOJI_CATEGORIES.map((c) => ({ id: c.id, label: c.label, icon: c.icon, count: c.emojis.length, first: c.emojis[0], last: c.emojis.at(-1) })),
    all: M.ALL_EMOJIS.length,
    first: M.ALL_EMOJIS[0],
    last: M.ALL_EMOJIS.at(-1),
    // Every 97th entry: enough to tell an entry dropped or out of place.
    every97th: M.ALL_EMOJIS.filter((_, i) => i % 97 === 0).map(([emoji]) => emoji),
    suggested: M.SUGGESTED_EMOJIS,
  }

  return {
    about:
      `youNotifications.js (in ${zone}), firstRunProfile.js (its pure half) and constants/emojis.js. notifications: for a row \`n\` and the actor's display \`name\` (left out where the JS was given none): notificationTitle(n, name), notificationQuote(n), notificationMeta(n, false) as \`meta\` and (n, true) as \`metaNew\`, and actorInitials(n). \`lone\` says the JS initials hold one more UTF-16 unit, the first half of a surrogate pair the cut fell inside, which the row leaves out. notFound: isRecordNotFound(e). inviters: inviterName(ref, profile) and inviterHandle(ref, profile) as \`name\` and \`handle\`, null for none. writes: profileWrite(mode, draft, typed). glyphs: isEmojiGlyph(s). catalogue: EMOJI_CATEGORIES by id, label, icon, how many emoji, and the first and last entry of each; ALL_EMOJIS by its length, its first and last entry and every 97th emoji; SUGGESTED_EMOJIS. A key left out is an argument or a property the JS was not given.`,
    zone,
    notifications,
    notFound,
    inviters,
    writes,
    glyphs,
    catalogue,
  }
}

/* ---- landingSample.js ------------------------------------------------------------------- */

// The value with every object's keys in sorted order, so that its JSON is
// one text whatever order the keys were made in.
const sortedKeys = (v) => (Array.isArray(v) ? v.map(sortedKeys) : isPlain(v) ? Object.fromEntries(Object.keys(v).sort().map((k) => [k, sortedKeys(v[k])])) : v)

async function landingFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const L = await load('src/utils/landingSample.js')
  readsAll(fail, 'landingSample.js', L, ['LANDING_WEEK_DID', 'LANDING_TIME', 'landingMoment', 'buildLandingWeek'])
  const zone = Intl.DateTimeFormat().resolvedOptions().timeZone
  const r = random(701 + seed)

  const visits = [
    // check-welcome's MOMENTS, then every visit of its week: Monday 19 to Sunday 25 October 2026.
    new Date(2026, 9, 18, 20, 20), new Date(2026, 9, 19, 6, 30), new Date(2026, 9, 21, 13, 0), new Date(2026, 9, 24, 23, 59),
    ...[19, 20, 21, 22, 23, 24, 25].flatMap((d) => [[0, 5], [7, 30], [13, 0], [20, 25], [23, 59]].map(([h, mi]) => new Date(2026, 9, d, h, mi))),
    // A Sunday through its hours, to the minute the sample is drawn at and past it.
    ...[[0, 0], [7, 4], [7, 5], [7, 12], [7, 59], [8, 0], [9, 59], [10, 0], [12, 30], [13, 11], [15, 59], [16, 0], [20, 19], [20, 20], [20, 58], [20, 59], [21, 9], [21, 10], [23, 59]].map(([h, mi]) => new Date(2026, 9, 18, h, mi)),
    new Date(2026, 9, 18, 20, 19, 59, 999), new Date(2026, 9, 18, 7, 12, 0, 1), new Date(2026, 9, 18, 7, 11, 59, 999),
    // The days the clocks change, here and elsewhere, and the turn of a year.
    ...[[2026, 2, 28], [2026, 2, 29], [2026, 2, 30], [2026, 9, 24], [2026, 9, 25], [2026, 9, 26], [2026, 2, 7], [2026, 2, 8], [2026, 2, 9], [2026, 9, 31], [2026, 10, 1], [2026, 10, 2], [2026, 11, 31], [2027, 0, 1], [2024, 1, 29], [2025, 2, 1]].flatMap(([y, m, d]) => [[0, 30], [1, 30], [2, 30], [12, 0], [21, 30]].map(([h, mi]) => new Date(y, m, d, h, mi))),
  ]
  const first = Date.parse('2026-01-01T00:00:00Z')
  while (visits.length < 220 * times) visits.push(new Date(first + r.int(0, 730 * 86400000)))

  const moments = visits.map((now) => {
    const at = L.landingMoment(now)
    if (at.getDay() !== 0 || at.getHours() !== L.LANDING_TIME[0] || at.getMinutes() !== L.LANDING_TIME[1]) {
      // Only where the clocks skip 20:20 on a Sunday, which no zone here does.
      fail(`landingSample.js#landingMoment(${now.toISOString()}) is not a Sunday at the sample's time`)
    }
    return [now.getTime(), at.getTime()]
  })
  if (Number.isNaN(L.landingMoment(new Date(NaN)).getTime())) fail('landingSample.js#landingMoment no longer reads an invalid date as now')

  // The week itself, by its digest: SHA-256 of its JSON with every object's
  // keys sorted. Built at the visit and at the visit's moment.
  const weekAt = [...visits.slice(0, 70), ...visits.slice(0, 40).map((now) => L.landingMoment(now)), ...visits.slice(70).filter((_, i) => i % 3 === 0)]
  const weeks = weekAt.map((now) => {
    const week = L.buildLandingWeek(now)
    const text = JSON.stringify(sortedKeys(week))
    if (text !== JSON.stringify(sortedKeys(L.buildLandingWeek(new Date(now))))) fail('landingSample.js#buildLandingWeek is not the same twice')
    return {
      now: now.getTime(),
      sha256: createHash('sha256').update(text).digest('hex'),
      bytes: Buffer.byteLength(text),
      entries: Object.values(week.entriesByTracker).reduce((n, list) => n + list.length, 0),
      occurrences: week.checkinRecords.length,
      today: week.today,
    }
  })

  return {
    about:
      `landingSample.js, in ${zone}. did: LANDING_WEEK_DID. time: LANDING_TIME. moments: [now, landingMoment(now)], both in milliseconds. weeks: buildLandingWeek(now) by its digest: \`sha256\` and \`bytes\` of JSON.stringify of the week with every object's keys in sorted order (a tracker as { substrate, uri, rkey, cid, value }, an entry as { uri, rkey, value }), with how many \`entries\` and \`occurrences\` it holds and its \`today\`. landing-weeks-london.json holds four weeks whole.`,
    zone,
    did: L.LANDING_WEEK_DID,
    time: L.LANDING_TIME,
    moments,
    weeks,
  }
}

/* ---- registration -------------------------------------------------------------------- */

const LA = 'America/Los_Angeles'

const FIXTURES = {
  'js-leaves-connection': { run: (load, fail, more) => connectionFixture(load, fail, more) },
  'js-leaves-connection-los-angeles': { run: (load, fail, more) => connectionFixture(load, fail, more, { daysOnly: true }), zone: LA },
  'js-leaves-trackers': { run: (load, fail, more) => trackersFixture(load, fail, more), depth: 3 },
  'js-leaves-quicklog': { run: (load, fail, more) => quicklogFixture(load, fail, more) },
  'js-leaves-entries': { run: (load, fail, more) => entriesFixture(load, fail, more) },
  'js-leaves-people': { run: (load, fail, more) => peopleFixture(load, fail, more) },
  'js-leaves-landing-london': { run: (load, fail, more) => landingFixture(load, fail, more) },
  'js-leaves-landing-los-angeles': { run: (load, fail, more) => landingFixture(load, fail, more), zone: LA },
}

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, { run, zone = LONDON, depth = 2 }] of Object.entries(FIXTURES)) fixture(name, () => run(load, fail), { zone, depth })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws from seeds moved on by `seed`. Nothing here writes a file.
 * A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs the Swift suites with
 * TRACKERKIT_LEAVES_FIXTURES naming that folder (JSLeavesFixture.swift):
 *
 *   for (const name of names) fs.writeFileSync(`${dir}/${name}.json`, JSON.stringify(await build(name, { load, fail, times: 20, seed: 1000 })))
 *
 * Run it with TZ set to `zoneOf(name)`, as the tool runs this module.
 * `load` is import() of a path from the repo root and `fail` throws.
 */
export const names = Object.keys(FIXTURES)
export const zoneOf = (name) => FIXTURES[name].zone || 'Europe/London'
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name].run(load, fail, { times, seed })
}
