// F-ids (01 §6.1 to §6.4 and §6.7, K1.3): what the web's own code answers
// for the ids, the scaled integers and the space URIs, so the Swift ports
// are checked against the JS row by row and not against a second reading of
// the spec.
//
//   js-ids-hash.json    SHA-256 as WebCrypto gives it (what tid.js asks), and tid.js's base32
//   js-ids-keys.json    tid.js#deterministicEntryRkey and #deterministicRkey,
//                       checkin.js#occurrenceRkey and #isValidCheckinId
//   js-ids-tid.json     tid.js#generateTid, with its clock id and the clock pinned
//   js-ids-scale.json   scale.js: toStored, fromStored, formatStored, and its clamp of `scale`
//   js-ids-space.json   spaceUri.js: every function, over whole and broken URIs
//
// Every case is either on a list of awkward inputs or drawn from a seeded
// generator (mulberry32), so a second run writes the same bytes. Nothing
// reads the clock or Math.random: generateTid is given both.
//
// How values are spelled, because JSON cannot hold them all:
// - a double is its 64 bits as 16 hex digits (`x`, `stored`, `real`): exact,
//   and it can be NaN, an infinity or -0;
// - bytes are hex (`b`, `h`);
// - a number past 2^53 is a decimal string (`us`);
// - an argument the JS was not given (`undefined`) is a key left out.
// The Swift suites that read these are in Tests/TrackerKitTests/Util/.

import fs from 'node:fs'
import path from 'node:path'
import { createRequire } from 'node:module'
import { fileURLToPath, pathToFileURL } from 'node:url'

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

const view = new DataView(new ArrayBuffer(8))
const bitsOf = (x) => {
  view.setFloat64(0, x)
  return view.getBigUint64(0).toString(16).padStart(16, '0')
}
const fromBits = (hi, lo) => {
  view.setUint32(0, hi >>> 0)
  view.setUint32(4, lo >>> 0)
  return view.getFloat64(0)
}
const hex = (bytes) => Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('')
const utf8 = (s) => new TextEncoder().encode(s)
const sha256 = async (bytes) => new Uint8Array(await crypto.subtle.digest('SHA-256', bytes))

const B32 = 'abcdefghijklmnopqrstuvwxyz234567'
const word = (r, alphabet, n) => Array.from({ length: n }, () => r.pick([...alphabet])).join('')
const day = (r) => `${r.int(2019, 2031)}-${String(r.int(1, 12)).padStart(2, '0')}-${String(r.int(1, 28)).padStart(2, '0')}`

/* ---- SHA-256 and base32 ---------------------------------------------------- */

// tid.js keeps its base32 to itself. This takes the function out of the
// file's own text, so the rows below are still the web's answers.
function tidBase32(fail) {
  const source = fs.readFileSync(path.join(ROOT, 'src/utils/tid.js'), 'utf8')
  const alphabet = /^const B32_LOWER = '([a-z2-7]{32})'$/m.exec(source)
  const fn = /^function base32FromBytes\(bytes\) \{\n[\s\S]*?\n\}$/m.exec(source)
  if (!alphabet || !fn) fail('src/utils/tid.js no longer holds B32_LOWER and base32FromBytes the way ids.mjs reads them.')
  return new Function(`const B32_LOWER = '${alphabet[1]}'\n${fn[0]}\nreturn base32FromBytes`)()
}

async function hashFixture(fail) {
  const r = random(21)
  const bytes = (n, fill) => Uint8Array.from({ length: n }, () => fill ?? r.int(0, 255))

  // Every length through two blocks, so both sides of each padding rule
  // (55 | 56 and 119 | 120 bytes) and of each block's end are there; then
  // the same edges in longer messages, and the same lengths all zeros and
  // all ones.
  const messages = []
  for (let n = 0; n <= 130; n++) messages.push(bytes(n))
  for (const n of [183, 184, 191, 192, 193, 255, 256, 257, 447, 448, 511, 512, 513, 1000, 2048, 4097]) messages.push(bytes(n))
  for (const n of [1, 55, 56, 63, 64, 65, 119, 120, 128]) messages.push(bytes(n, 0), bytes(n, 255))
  const sha = []
  for (const m of messages) sha.push({ b: hex(m), h: hex(await sha256(m)) })

  const base32FromBytes = tidBase32(fail)
  const inputs = []
  for (let n = 0; n <= 40; n++) inputs.push(bytes(n))
  for (let n = 1; n <= 11; n++) inputs.push(bytes(n, 0), bytes(n, 255))
  for (let i = 0; i < 40; i++) inputs.push(bytes(r.int(41, 120)))
  for (const m of messages.slice(0, 12)) inputs.push(await sha256(m))

  return {
    about:
      'sha256: crypto.subtle.digest("SHA-256", b), which is what tid.js asks for; b and h are bytes as hex. base32: tid.js#base32FromBytes(b), the whole string.',
    sha256: sha,
    base32: inputs.map((b) => ({ b: hex(b), s: base32FromBytes(b) })),
  }
}

/* ---- the worked-out record keys --------------------------------------------- */

// Text whose UTF-8 is not its UTF-16: the same letter spelled two ways, a
// surrogate pair, a joined emoji, three scripts.
const ODD_TEXT = ['\u00fc', 'u\u0308', '\u00e9', 'e\u0301', '\ud83c\udfc3', '\ud83d\udc69\u200d\ud83d\udc69\u200d\ud83d\udc67', '\u65e5\u672c\u8a9e', '\u0440\u0443\u0441', '\u0639\u0631\u0628\u064a', '\u212a', 'K']

const CHECKIN_IDS = [
  'morning', 'evening', 'weekend-review', 'm', '0', '3kabcdefghijk', 'a-', 'a--b', 'x-1', 'a-2026-10-18', `${'a'.repeat(31)}z`, 'a'.repeat(32),
  'a'.repeat(33), 'Morning', 'mornIng', '-x', '-', '', 'my_id', 'a b', ' a', 'a ', 'ab\n', '\nab', 'a.b', 'a:b', '\u00e9vening', 'e\u0301', '\u0661\u0662', 'a\u0301',
]
const DAYS = [
  '2026-10-20', '2026-10-18', '2028-02-29', '2024-02-29', '2000-02-29', '2026-12-31', '2026-01-01', '9999-12-31', '0100-01-01', '1900-02-28',
  '2026-02-29', '2026-02-30', '2100-02-29', '1900-02-29', '2026-04-31', '2026-06-31', '2026-13-01', '2026-00-10', '2026-10-00', '2026-10-32', '0099-12-31',
  '0050-05-01', '0000-01-01', '2026-1-2', '2026-1-02', '2026-10-2', '26-10-20', '12026-10-20', '2026/10/20', '20261020', '2026-10-20T00:00', ' 2026-10-20',
  '2026-10-20 ', '2026-10-20\n', '\u0662\u0660\u0662\u0666-\u0661\u0660-\u0662\u0660', '', 'today',
]
const COUNTS = [1, 2, 9, 10, 42, 99, 0, 100, -1, 101, 1000]

async function keysFixture(load, fail) {
  const { deterministicEntryRkey, deterministicRkey } = await load('src/utils/tid.js')
  const { occurrenceRkey, isValidCheckinId } = await load('src/utils/checkin.js')
  const server = createRequire(import.meta.url)(path.join(ROOT, 'backend/lib/push-schedule.js'))
  const base32FromBytes = tidBase32(fail)
  const r = random(31)

  const did = () => r.pick(['did:plc:abc', 'did:plc:me', 'did:plc:you', 'did:plc:alexrivera', 'did:web:example.com', `did:plc:${word(r, B32, 24)}`])
  const tid = () => `3${word(r, '234567abcdefghijklmnopqrstuvwxyz', 12)}`
  const recordUri = (collection) => `at://${did()}/${NS}.${collection}/${r.chance(0.15) ? r.pick(ODD_TEXT) : tid()}`
  const spaceUri = () => (r.chance(0.5) ? `at://${did()}/space/${NS}.personal/self` : `at://${did()}/space/${NS}.group/${tid()}`)
  const trackerUri = () => (r.chance(0.25) ? `${spaceUri()}/${did()}/${NS}.number/${tid()}` : recordUri('number'))

  // 01 §6.2's rows first, then draws.
  const entryInputs = [
    ['at://did:plc:abc/to.atpota.tracker.number/3kabc', '2026-10-20'],
    ['at://did:plc:abc/to.atpota.tracker.number/3kabc', '2026-10-21'],
    ['at://did:plc:x/to.atpota.tracker.number/\u00fc', '2028-02-29'],
    ['at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.number/secret', '2026-01-01'],
    ['', ''],
    ['at://did:plc:x/to.atpota.tracker.number/u\u0308', '2028-02-29'],
  ]
  while (entryInputs.length < 160) entryInputs.push([trackerUri(), r.chance(0.05) ? r.pick(['', '2026-1-2', 'today']) : day(r)])
  const entryRkey = []
  for (const [uri, date] of entryInputs) entryRkey.push({ uri, date, rkey: await deterministicEntryRkey(uri, date) })

  const inputs = [
    'did:plc:me|did:plc:you',
    'did:plc:me|at://did:plc:you/to.atpota.tracker.entry/3kabc',
    'did:plc:me|at://did:plc:you/to.atpota.tracker.challenge/3kxyz',
    '',
    'hello',
    '|',
    ' ',
    'a\tb\nc',
    ...ODD_TEXT,
    'x'.repeat(55),
    'x'.repeat(56),
    'x'.repeat(64),
    'x'.repeat(1000),
    '\u00e9'.repeat(500),
  ]
  while (inputs.length < 150) {
    const kind = inputs.length % 4
    if (kind === 0) inputs.push(`${did()}|${did()}`)
    else if (kind === 1) inputs.push(`${did()}|${recordUri('entry')}`)
    else if (kind === 2) inputs.push(`${did()}|${r.chance(0.3) ? `${spaceUri()}/${did()}/${NS}.challenge/${tid()}` : recordUri('challenge')}`)
    else inputs.push(Array.from({ length: r.int(1, 40) }, () => (r.chance(0.2) ? r.pick(ODD_TEXT) : word(r, 'abcxyz019:/.|- ', 1))).join(''))
  }
  const rkey = []
  for (const input of inputs) {
    const key = await deterministicRkey(input)
    // The function taken out of tid.js's text is the one tid.js runs.
    if (base32FromBytes(await sha256(utf8(input))).slice(0, 13) !== key) fail(`base32FromBytes as ids.mjs reads it is not tid.js's own (${JSON.stringify(input)}).`)
    rkey.push({ input, rkey: key })
  }

  // The app's rule and the server's are one rule: the Swift port is one
  // function for both (00 §4.1).
  const occurrence = []
  const add = (id, date, n) => {
    const key = occurrenceRkey(id, date, n)
    if (server.occurrenceRkey(id, date, n) !== key) fail(`checkin.js and push-schedule.js disagree about occurrenceRkey(${JSON.stringify([id, date, n])}).`)
    occurrence.push({ id, date, n, rkey: key })
  }
  for (const id of CHECKIN_IDS) add(id, '2026-10-20', 1)
  for (const date of DAYS) add('morning', date, 1)
  for (const n of COUNTS) add('morning', '2026-10-20', n)
  for (let i = 0; i < 400; i++) add(r.pick(CHECKIN_IDS), r.chance(0.4) ? day(r) : r.pick(DAYS), r.chance(0.6) ? r.int(1, 99) : r.pick(COUNTS))

  return {
    about:
      'entryRkey: await tid.js#deterministicEntryRkey(uri, date). rkey: await tid.js#deterministicRkey(input). occurrence: checkin.js#occurrenceRkey(id, date, n), null where it refuses; backend/lib/push-schedule.js gives the same for every row. checkinId: checkin.js#isValidCheckinId(id).',
    entryRkey,
    rkey,
    occurrence,
    checkinId: CHECKIN_IDS.map((id) => ({ id, valid: isValidCheckinId(id) })),
  }
}

/* ---- TIDs -------------------------------------------------------------------- */

const SORTABLE = '234567abcdefghijklmnopqrstuvwxyz'
// The 13 characters of a number's low 65 bits: used only to check, against
// the TID tid.js made, the microseconds this file says it stands for.
const encodeTid = (n) => Array.from({ length: 13 }, (_, i) => SORTABLE[Number((n >> BigInt(5 * (12 - i))) & 31n)]).join('')

// tid.js's state is the module's own (`_lastMicros`, and `_clockId` drawn
// once from Math.random), so each sequence loads its own copy of the module
// with the draw decided. `ms` is what Date.now() answers at each call.
async function tidSequence(fail, clock, times, serial) {
  const realRandom = Math.random
  const realNow = Date.now
  let mod
  Math.random = () => (clock + 0.5) / 1024
  try {
    mod = await import(`${pathToFileURL(path.join(ROOT, 'src/utils/tid.js')).href}?ids=${serial}`)
  } finally {
    Math.random = realRandom
  }
  const steps = []
  let last = 0n
  for (const ms of times) {
    let tid
    Date.now = () => ms
    try {
      tid = mod.generateTid()
    } finally {
      Date.now = realNow
    }
    // The module's rule, in whole numbers: this many microseconds, or one
    // more than last time.
    let micros = BigInt(ms) * 1000n
    if (micros <= last) micros = last + 1n
    last = micros
    if (encodeTid((micros << 10n) | BigInt(clock)) !== tid) fail(`generateTid at ${ms} ms with clock ${clock} gave ${tid}, which is not ${micros} microseconds: JS doubles are no longer exact there.`)
    steps.push({ ms, us: String(micros), tid })
  }
  return { clock, steps }
}

async function tidFixture(fail) {
  const r = random(41)
  let serial = 0
  const sequences = []
  const run = async (clock, times) => sequences.push(await tidSequence(fail, clock, times, ++serial))

  // One call each: the TID of a moment. 01 §6.3's rows, the ends of the
  // clock id, then moments from 1970 to the last JS date. From the year
  // 2540 the number has a 65th bit.
  const T = 1792497600000 // 2026-10-20T12:00:00Z
  for (const [ms, clock] of [[1700000000000, 0], [1760000000000, 512], [T, 7], [T, 0], [T, 1], [T, 1023], [T, 1022], [T, 511]]) await run(clock, [ms])
  const edges = [
    0, 1, 2, 999, 1000, 1001, 86400000, 946684800000, 4102444800000, 9007199254740, 9007199254741, 17592186044415, 17592186044416,
    18014398509481, 18014398509482, 20000000000000, 36028797018963, 36028797018964, 50000000000000, 72057594037927, 253402300800000, 1000000000000000,
    8640000000000000,
  ]
  for (const ms of edges) await run(r.int(0, 1023), [ms])
  for (let i = 0; i < 90; i++) await run(r.int(0, 1023), [Date.UTC(r.int(2020, 2099), 0, 1) + r.int(0, 366 * 86400000)])

  // Many calls: the same millisecond again, the clock going back, a long
  // run inside one millisecond, then forward by less than the run used up.
  await run(7, [T, T, T - 1000])
  await run(7, [T, T + 1, T + 1, T, T + 2, T + 2, T + 2, T + 3])
  await run(0, Array.from({ length: 40 }, () => T))
  await run(1023, [0, 0, 0, 1, 1, 0, 2])
  await run(5, [T + 5, T, T, T, T + 5, T + 6])
  for (let i = 0; i < 40; i++) {
    let ms = Date.UTC(r.int(2020, 2099), 0, 1) + r.int(0, 366 * 86400000)
    const times = []
    const length = r.int(2, 30)
    while (times.length < length) {
      const move = r.int(0, 9)
      if (move < 4) ms += 0
      else if (move < 6) ms += 1
      else if (move < 7) ms += r.int(2, 5000)
      else if (move < 9) ms -= r.int(1, 3)
      else ms -= r.int(1000, 86400000)
      times.push(ms)
    }
    await run(r.int(0, 1023), times)
  }

  return {
    about:
      'tid.js#generateTid. Each sequence is one fresh copy of the module with its clock id drawn as `clock`; steps are its calls in order: `ms` is what Date.now() answered, `tid` what generateTid() returned, `us` the microseconds that TID holds (a decimal string: ms * 1000, or one more than the step before when that is not later).',
    sequences,
  }
}

/* ---- scaled integers ---------------------------------------------------------- */

// 01 §6.4's values, the edges of Math.round and of what an Int holds, and
// the decimals whose product with a power of ten is not the decimal's.
const SCALE_VALUES = [
  1.5, 2.675, 1.005, 0.1 + 0.2, -1.5, -2.5, 2.5, 72.35, 3, 3.14159, 3.7, 1e21, 4.2, 42, 15, 2675, -25, 5, 1234567, 7, 0, -0, 1, -1, 0.5, -0.5,
  0.49999999999999994, -0.49999999999999994, 0.5000000000000001, 14.1, 71.8, 0.82, 2.18, 8.345, 1.255, 9.995, 0.005, 0.045, 0.615, 1.15, 4.35, 0.57, 1e-7,
  -1e-7, 123456.789, 0.000001, 0.0000005, 0.00000049, 999999.9999995, 4503599627370495.5, 4503599627370496, 9007199254740991, 9007199254740992,
  9007199254740993, 9.2e18, 9223372036854774784, 9223372036854775808, -9223372036854775808, -9223372036854777856, 1e19, 1e300, -1e300, 5e-324,
  1.7976931348623157e308, NaN, Infinity, -Infinity,
]

// What a record may hold where a scale belongs. `undefined` is the argument
// left out.
const ODD_SCALES = [undefined, null, -1, -3, 7, 9, 100, 2.9, 0.5, -0.5, 6.999, 5.999999999999999, 1e21, -1e21, '2', '', '6', 'two', true, false, [], [2], {}]

// A scale as a double, for the forms JSON cannot hold.
const SCALE_NUMBERS = [0, -0, 1, 2, 3, 4, 5, 6, 7, 6.5, 6.999, 5.999999999999999, 0.9, -0.9, -1, 2.9, 1e21, -1e21, 1e300, 5e-324, 9007199254740992, NaN, Infinity, -Infinity]

// Values that are not numbers yet: scale.js runs Number() over them.
const UNCOERCED = ['4.2', '42', '', ' 12 ', '1e3', '0x10', '-7', '.5', '5.', 'abc', '12px', 'Infinity', null, true, false, [], [5], ['5', '6'], {}]

function generatedValues(seed, count) {
  const r = random(seed)
  const out = []
  while (out.length < count) {
    const kind = out.length % 6
    let x
    if (kind === 0) {
      // a short decimal, as a person types one
      x = (r.int(0, 10 ** r.int(1, 7)) / 10 ** r.int(0, 6)) * (r.chance(0.3) ? -1 : 1)
    } else if (kind === 1) {
      // a decimal ending in 5 one place past some scale: a tie, or just off one
      const digits = r.int(0, 6)
      x = ((2 * r.int(0, 500000) + 1) / (2 * 10 ** digits)) * (r.chance(0.3) ? -1 : 1)
    } else if (kind === 2) {
      // a whole number, small or large
      x = Math.trunc((r.next() - 0.3) * 10 ** r.int(1, 18))
    } else if (kind === 3) {
      // a half or a quarter: exact ties in binary
      x = r.int(-200000, 200000) + r.pick([0.5, 0.25, 0.75, 0.125])
    } else if (kind === 4) {
      // an everyday magnitude with a full mantissa
      x = (1 + r.next()) * 2 ** r.int(-30, 62) * (r.chance(0.3) ? -1 : 1)
    } else {
      // any finite double at all
      x = fromBits(r.int(0, 0xffffffff), r.int(0, 0xffffffff))
      if (!Number.isFinite(x)) continue
    }
    out.push(x)
  }
  return out
}

async function scaleFixture(load) {
  const { toStored, fromStored, formatStored } = await load('src/utils/scale.js')
  const r = random(51)
  // A row's scale: left out when the JS was not given one.
  const withScale = (row, s, rest) => (s === undefined ? { ...row, ...rest } : { ...row, s, ...rest })
  const call = (fn, value, s) => (s === undefined ? fn(value) : fn(value, s))
  // clampScale is the module's own: read it through toStored(1, s), which is 10 ** clamp.
  const clampOf = (s) => String(call(toStored, 1, s)).length - 1
  const three = (value, s) => ({ stored: bitsOf(call(toStored, value, s)), real: bitsOf(call(fromStored, value, s)), text: call(formatStored, value, s) })

  const pairs = []
  for (const x of SCALE_VALUES) for (let s = 0; s <= 6; s++) pairs.push([x, s])
  for (const s of ODD_SCALES) for (const x of [3.7, 1.5, -2.5, 15, 1234567]) pairs.push([x, s])
  for (const x of generatedValues(52, 900)) pairs.push([x, r.chance(0.9) ? r.int(0, 6) : r.pick(ODD_SCALES)])

  // Whole numbers, as a record stores them, for formatStored's Int form.
  const ints = [0, 1, -1, 5, -5, 15, -25, 125, 2675, 1234567, 7, 99, 100, 999999, 1000000, 1000001, -1000000, 9007199254740991, -9007199254740991]
  // + 0: a draw just below zero would be -0, which JSON cannot hold.
  while (ints.length < 220) ints.push(Math.trunc((r.next() - 0.3) * 10 ** r.int(1, 15)) + 0)
  const intRows = []
  for (const i of ints) for (const s of [r.int(0, 6), r.pick([0, 1, 2, 6, undefined, null, 9, -1])]) intRows.push(withScale({ i }, s, { f: call(formatStored, i, s) }))
  for (const [i, s] of [[15, 1], [2675, 2], [-25, 1], [5, 0], [1, 3], [5, 2], [125, 2], [-5, 1], [0, 2], [1234567, 6], [7, 9], [15, 0.5]]) intRows.push({ i, s, f: formatStored(i, s) })

  const coerced = []
  for (const v of UNCOERCED) {
    for (const s of [0, 1, 2, undefined]) {
      coerced.push(withScale({ v, x: bitsOf(Number(v)) }, s, three(v, s)))
    }
  }

  return {
    about:
      'scale.js. x, stored and real are doubles as 16 hex digits of their bits; s is the scale argument as given (any JSON; left out where the JS was given none). clampNumber: the scale x clamps to c. clampJSON: the scale s clamps to c. rows: toStored(x, s), fromStored(x, s) and formatStored(x, s) are stored, real and text. ints: formatStored(i, s) is f, i a whole number as a record holds one. coerced: v is not a number; x is Number(v), and stored, real and text are the three functions of (v, s).',
    clampNumber: SCALE_NUMBERS.map((x) => ({ x: bitsOf(x), c: clampOf(x) })),
    clampJSON: [...ODD_SCALES, 0, 1, 2, 3, 4, 5, 6].map((s) => withScale({}, s, { c: clampOf(s) })),
    rows: pairs.map(([x, s]) => withScale({ x: bitsOf(x) }, s, three(x, s))),
    ints: intRows,
    coerced,
  }
}

/* ---- space URIs --------------------------------------------------------------- */

// 01 §6.7's table and extras.
const SPACE_URIS = [
  'at://did:plc:me/space/to.atpota.tracker.personal/self',
  'at://did:plc:me/space/to.atpota.tracker.group/3kgrp/did:plc:you/to.atpota.tracker.number/3krec',
  'at://did:plc:me/to.atpota.tracker.number/3krec',
  'at://did:plc:me/space',
  'at://did:plc:me/space/to.atpota.tracker.group',
  'at://did:plc:me/space/to.atpota.tracker.group/3kgrp/did:plc:you',
  'at:/did:plc:me/space/x/y',
  'did:plc:me',
  'at://',
  '',
  null,
  'at://did:plc:me/space/a/b/c/d/e/f/g',
  'at://did/c/',
  'at://did:plc:me/space//x',
  'at://did/c/r',
  'at://did/c',
  'a/b/c/d/e',
  'x',
  // The scheme and the marker are exact: case, a space, one letter more.
  'AT://did:plc:me/space/to.atpota.tracker.group/3kgrp',
  'at://did:plc:me/Space/to.atpota.tracker.group/3kgrp',
  'at://did:plc:me/spaces/to.atpota.tracker.group/3kgrp',
  'at://did:plc:me/ space/to.atpota.tracker.group/3kgrp',
  ' at://did:plc:me/space/to.atpota.tracker.group/3kgrp',
  'at:///space/to.atpota.tracker.group/3kgrp',
  'at://space/space/space/space',
  'at://did:plc:me/space/to.atpota.tracker.group/3kgrp/',
  'at://did:plc:me/space/to.atpota.tracker.group/3kgrp//to.atpota.tracker.number/3krec',
  'at://did:plc:me/space/to.atpota.tracker.group/3kgrp/did:plc:you//3krec',
  'at://did:plc:me/space/to.atpota.tracker.group/3kgrp/did:plc:you/to.atpota.tracker.number/',
  'at://did:plc:me/space/to.atpota.tracker.group/self',
  'at://did:plc:me/space/group/Self',
  'at://did:plc:me/space/nodots/3kgrp',
  'at://did:plc:me/space/ends.with.dot./3kgrp',
  'at://did:plc:me/space/./3kgrp',
  'at://did:plc:me/space/com.example.other/self/did:plc:you/com.example.thing/abc',
  // An accent typed after a slash, or after the marker, is its own code
  // unit in JS: the slash still cuts, and `space` + accent is not `space`.
  'at://\u0301did:plc:me/space/to.atpota.tracker.group/3kgrp',
  'at://did:plc:me/\u0301space/to.atpota.tracker.group/3kgrp',
  'at://did:plc:me/space\u0301/to.atpota.tracker.group/3kgrp',
  'at://did:plc:me/space/\u0301to.atpota.tracker.group/3kgrp',
  'at://did:plc:me/space/to.atpota.tracker.group/self\u0301',
  'at://did:plc:me/space/to.atpota.tracker.group/3kgrp/did:plc:you/to.atpota.tracker.number/\u0301',
  'at://did:plc:me/to.atpota.tracker.number/\u0301',
  'at://did:plc:me/space/to.atpota.tracker.gro\u00fcp/3kgrp/did:plc:you/to.atpota.tracker.number/\ud83c\udfc3',
  'at://did:plc:me/space/to.atpota.tracker.\u200dgroup/se\u200dlf',
]

const SEGMENTS = [
  'did:plc:me', 'did:plc:you', 'did:web:example.com', 'space', 'space', 'space', 'Space', 'spaces', 'to.atpota.tracker.personal', 'to.atpota.tracker.group',
  'to.atpota.tracker.number', 'to.atpota.tracker.entry', 'self', 'self', '3kgrp', '3krec', '', '', 'a', 'x.y.', '.', ' ', 'a b', '%2F', '?q=1', '#frag', '\u00fc', 'e\u0301',
  '\u0301', 'self\u0301', '\ud83d\udc69\u200d\ud83d\udc69\u200d\ud83d\udc67',
]

async function spaceFixture(load) {
  const { buildSpaceUri, buildSpaceRecordUri, isSpaceUri, parseSpaceUri, spaceOfUri, rkeyOfUri, shortSpaceLabel, sameRepo } = await load('src/utils/spaceUri.js')
  const r = random(61)

  const uris = [...SPACE_URIS]
  while (uris.length < 700) {
    const count = r.int(0, 9)
    const segments = Array.from({ length: count }, (_, i) => (i === 1 && r.chance(0.6) ? 'space' : r.pick(SEGMENTS)))
    const scheme = r.chance(0.8) ? 'at://' : r.pick(['at:/', 'AT://', '', 'at:///', 'https://', 'at://at://'])
    uris.push(scheme + segments.join('/') + (r.chance(0.1) ? '/' : ''))
  }

  // null where the JS was handed nothing or something falsy; '' is falsy too.
  const part = (pool) => (r.chance(0.12) ? r.pick([null, '']) : r.pick(pool))
  const build = [
    ['did:plc:me', 'to.atpota.tracker.personal', 'self'],
    ['', 'x', 'y'],
    ['x', '', 'y'],
    ['x', 'y', ''],
    [null, 'x', 'y'],
    ['x', null, 'y'],
    ['x', 'y', null],
    [null, null, null],
  ]
  while (build.length < 80) build.push([part(['did:plc:me', 'did:plc:you', 'e\u0301']), part(['to.atpota.tracker.personal', 'to.atpota.tracker.group', 'x']), part(['self', '3kgrp', '\u0301'])])
  const personal = 'at://did:plc:me/space/to.atpota.tracker.personal/self'
  const buildRecord = [
    [personal, 'did:plc:me', 'to.atpota.tracker.entry', '3kabc'],
    [null, 'a', 'b', 'c'],
    ['', 'a', 'b', 'c'],
    [personal, '', 'b', 'c'],
    [personal, 'a', null, 'c'],
    [personal, 'a', 'b', ''],
  ]
  while (buildRecord.length < 80) {
    buildRecord.push([part([personal, 'at://did:plc:me/space/to.atpota.tracker.group/3kgrp', 'not a uri']), part(['did:plc:me', 'did:plc:you']), part(['to.atpota.tracker.entry', 'to.atpota.tracker.number']), part(['3kabc', '\u00fc'])])
  }

  // sameRepo takes the records, and reads their `space`.
  const spaces = [null, '', 'a', 'b', personal, 'at://did:plc:me/space/to.atpota.tracker.group/3kgrp', '\u00e9', 'e\u0301', '\u212a', 'K', 'self']
  const same = []
  for (const a of spaces) for (const b of spaces) same.push({ a, b, same: sameRepo({ space: a }, { space: b }) })
  // A record that is not there at all is the public repo, like one with no space.
  const absent = spaces.map((b) => ({ a: null, b, same: sameRepo(undefined, { space: b }) }))

  // NewChallenge.jsx hands sameRepo two URIs (`sameRepo(tracker.uri,
  // challenge.uri)`), not two records. A string has no `space`, so `uris`
  // is true whatever the two are. `records` is what the two records give.
  const group = 'at://did:plc:me/space/to.atpota.tracker.group/3kgrp'
  const tracker = (space) => (space ? `${space}/did:plc:me/${NS}.number/3kaaa` : `at://did:plc:me/${NS}.number/3kaaa`)
  const challenge = (space) => (space ? `${space}/did:plc:me/${NS}.challenge/3kbbb` : `at://did:plc:me/${NS}.challenge/3kbbb`)
  const repos = [null, group, personal, 'at://did:plc:you/space/to.atpota.tracker.group/3kgrp']
  const uriPairs = []
  for (const a of repos) {
    for (const b of repos) {
      const [t, c] = [tracker(a), challenge(b)]
      uriPairs.push({ a: t, b: c, uris: sameRepo(t, c), records: sameRepo({ uri: t, space: spaceOfUri(t) }, { uri: c, space: spaceOfUri(c) }) })
    }
  }

  return {
    about:
      'spaceUri.js. uris: isSpaceUri, parseSpaceUri, spaceOfUri, rkeyOfUri and shortSpaceLabel of uri (null is a value that is not a string). build: buildSpaceUri(...a). buildRecord: buildSpaceRecordUri(...a). sameRepo: sameRepo({ space: a }, { space: b }); in `absent` the first record is undefined. uriPairs: a is the URI of a tracker and b of a challenge; uris is sameRepo(a, b), the URIs handed over as NewChallenge.jsx does, and records is sameRepo of the two records, each with its space.',
    uris: uris.map((uri) => ({
      uri,
      isSpace: isSpaceUri(uri),
      parse: parseSpaceUri(uri),
      spaceOf: spaceOfUri(uri),
      rkeyOf: rkeyOfUri(uri),
      shortLabel: shortSpaceLabel(uri),
    })),
    build: build.map((a) => ({ a, uri: buildSpaceUri(...a) })),
    buildRecord: buildRecord.map((a) => ({ a, uri: buildSpaceRecordUri(...a) })),
    sameRepo: same,
    absent,
    uriPairs,
  }
}

/* ---- registration ------------------------------------------------------------- */

export default function register({ fixture, load, fail, LONDON }) {
  fixture('js-ids-hash', () => hashFixture(fail), { zone: LONDON, depth: 2 })
  fixture('js-ids-keys', () => keysFixture(load, fail), { zone: LONDON, depth: 2 })
  fixture('js-ids-tid', () => tidFixture(fail), { zone: LONDON, depth: 2 })
  fixture('js-ids-scale', () => scaleFixture(load), { zone: LONDON, depth: 2 })
  fixture('js-ids-space', () => spaceFixture(load), { zone: LONDON, depth: 2 })
}
