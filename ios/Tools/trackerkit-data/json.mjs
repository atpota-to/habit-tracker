// F-json (00 §3.1 and §3.1b, 01 §4.2, K1.2): what JSON.parse and
// JSON.stringify answer, so the Swift reader and writer behind TrackerJSON
// and OrderedJSON are checked against the engine and not against a second
// reading of the grammar.
//
//   js-json.json   JSON.parse of whole and broken texts (is it JSON, and what
//                  JSON.stringify writes back, plain, with two spaces, and with
//                  the keys sorted), the double each number spelling is,
//                  JSON.stringify at other indents, and of numbers no text
//                  can spell (NaN, the infinities, -0)
//
// Every case is either on a list of awkward inputs or drawn from a seeded
// generator (mulberry32), so a second run writes the same bytes. Nothing
// reads the clock or Math.random.
//
// How values are spelled:
// - a JSON text is a string (`text`), so its key order, its spacing and the
//   way it writes a number all reach the Swift side as they are;
// - a double is its 64 bits as 16 hex digits (`x`): exact, and it can be NaN,
//   an infinity or -0;
// - a whole number is decimal digits (`i`), past 2^53 too.
// The Swift suites that read this are JSONValueTests and OrderedJSONTests in
// Tests/TrackerKitTests/Model/.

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

/* ---- walking a parsed value ------------------------------------------------- */

// `o[k] = v` would set the prototype for the key "__proto__", which
// JSON.parse makes an ordinary key.
const define = (o, k, v) => Object.defineProperty(o, k, { value: v, enumerable: true, writable: true, configurable: true })

const isObject = (v) => v !== null && typeof v === 'object' && !Array.isArray(v)

// The same value with every object's keys put in again in sorted order
// (Array#sort's default: by UTF-16 code unit). The engine then lists the
// array-index keys first, in number order, as it always does.
function sorted(v) {
  if (Array.isArray(v)) return v.map(sorted)
  if (!isObject(v)) return v
  const out = {}
  for (const k of Object.keys(v).sort()) define(out, k, sorted(v[k]))
  return out
}

// Does a string or a key hold half of a surrogate pair? JSON.parse makes one
// from an escape (`"\ud83d"`); a Swift String cannot hold it.
function hasLone(v) {
  if (typeof v === 'string') return !v.isWellFormed()
  if (Array.isArray(v)) return v.some(hasLone)
  if (isObject(v)) return Object.keys(v).some((k) => !k.isWellFormed() || hasLone(v[k]))
  return false
}

// The value with each lone surrogate replaced by U+FFFD, which is what the
// string becomes the moment it is written as UTF-8. null when two keys of
// one object become the same key that way.
function wellFormed(v) {
  if (typeof v === 'string') return v.toWellFormed()
  if (Array.isArray(v)) {
    const out = []
    for (const x of v) {
      const w = wellFormed(x)
      if (w === undefined) return undefined
      out.push(w)
    }
    return out
  }
  if (!isObject(v)) return v
  const out = {}
  for (const k of Object.keys(v)) {
    const key = k.toWellFormed()
    if (Object.hasOwn(out, key)) return undefined
    const w = wellFormed(v[k])
    if (w === undefined) return undefined
    define(out, key, w)
  }
  return out
}

// Does an object hold two keys that are one string to Swift? Its `==` is
// canonical equivalence ("é" is "e" + U+0301), so a Swift dictionary keeps
// one of them where JS keeps both.
function hasEquivalentKeys(v) {
  if (Array.isArray(v)) return v.some(hasEquivalentKeys)
  if (!isObject(v)) return false
  const keys = Object.keys(v)
  if (new Set(keys.map((k) => k.normalize('NFC'))).size !== keys.length) return true
  return keys.some((k) => hasEquivalentKeys(v[k]))
}

/* ---- one row ----------------------------------------------------------------- */

function parseRow(text, { two = true } = {}) {
  if (!text.isWellFormed()) throw new Error(`the text ${JSON.stringify(text)} holds half a surrogate pair, which this file cannot carry`)
  let value
  try {
    value = JSON.parse(text)
  } catch {
    return { text, ok: false }
  }
  const row = { text, ok: true }
  if (hasLone(value)) {
    value = wellFormed(value)
    if (value === undefined) return null
    row.lone = true
  }
  if (hasEquivalentKeys(value)) row.equivalentKeys = true
  row.compact = JSON.stringify(value)
  if (two) row.two = JSON.stringify(value, null, 2)
  row.sorted = JSON.stringify(sorted(value))
  return row
}

/* ---- the awkward texts -------------------------------------------------------- */

const NUMBER_TEXTS = [
  '0', '-0', '0.0', '-0.0', '0e0', '0e-5', '0.0e+5', '-0e99999999999999999999', '1', '-1', '7', '42', '-3', '1.0', '1.5', '-1.5',
  '1.50', '3.00000', '-7.0', '1e2', '1E2', '1e+2', '1E+2', '1e-2', '100e-2', '0.1e1', '10e-1', '15e-1', '1e0', '1.5e1', '1.25e2',
  '0.1', '0.2', '0.30000000000000004', '4.35', '1.005', '123.456', '14.1', '71.8', '0.000001', '0.0000001', '1e-7', '1e21', '1e22',
  '1e16', '1e15', '1e18', '1e19', '123456789012345680000', '123456789012345678901234567890', '0.000000000000000000000001',
  '9007199254740991', '9007199254740992', '9007199254740993', '-9007199254740993', '9007199254740993.0', '9.007199254740993e15',
  '9007199254740993.5', '900719925474099.3e1', '9223372036854775807', '9223372036854775808', '-9223372036854775808',
  '-9223372036854775809', '9223372036854775807.0', '9223372036854775806.9', '9.223372036854775807e18', '92233720368547758070e-1',
  '18446744073709551615', '18446744073709551616', '123456789012345678e1', '1234567890123456789e1',
  '100000000000000000000000000000000000000000e-23', '1000000000000000000000e-3', '7.0000000000000001', '1.0000000000000002',
  '1.00000000000000011102230246251565404236316680908203125', '1.00000000000000011102230246251565404236316680908203126',
  '4503599627370496.5', '4503599627370497.5', '0.5', '2.5', '-2.5', '5e-324', '2.5e-324', '2.4e-324', '2.4703282292062328e-324',
  '4.9e-324', '1e-323', '1e-400', '-1e-400', '2.2250738585072014e-308', '2.225073858507201e-308', '1.7976931348623157e308',
  '1.7976931348623158e308', '1.7976931348623159e308', '1e308', '1e309', '1e400', '-1e400', '1e99999999999999999999',
  '1e-99999999999999999999', '179769313486231570000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000',
  '0.00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001',
  '3.14159', '-3.14159', '6.02214076e23', '2.718281828459045', '1234567.891', '0.1e-1', '12e3', '12E-3', '5e0', '5E0', '-5e-0',
  '999999999999999999', '1000000000000000000', '999999999999999999999', '0.999999999999999999999', '72057594037927936',
  '72057594037927937', '1e23', '8.41e21', '4.2e-9', '100', '1000000', '2000.5', '625', '4000', '15',
]

const VALID = [
  'null', 'true', 'false', '"x"', '""', ' 1 ', '\n\t\r 1 \r\n', '[]', '{}', '[ ]', '{ }', '[[]]', '[{}]', '{"a":{}}', '{"":1}',
  '{"a":[]}', '[null]', '[true,false,null]', '[[[[[[[[[[1]]]]]]]]]]', '{"a":{"b":{"c":{"d":[{"e":null}]}}}}',
  // 00 §3.1b's vector: array-index keys first, in number order, then the rest as first written; the last "b" wins.
  '{"b":1,"2":2,"a":3,"1":4,"01":5,"b":6}',
  // What is an array index (0 to 4294967294, written the one way) and what only looks like one.
  '{"10":1,"9":2,"1":3,"0":4,"-1":5,"1.0":6,"4294967294":7,"4294967295":8,"4294967296":9,"00":10,"1e3":11,"+1":12," 1":13,"x":14,"":15,"-0":16,"0x1":17,"١":18}',
  '{"z":{"2":"b","1":"a","k":null},"3":[{"b":1,"1":2,"a":3,"0":4}],"a":{"y":1,"x":2}}',
  '{"b":2,"a":1}', '{"a":1,"b":2}', '{"B":1,"a":2,"A":3,"b":4,"_":5,"$type":6,"~":7,"1a":8,"a1":9,"é":10,"z":11}',
  // The same key twice: its first place, its last value, whatever each value is.
  '{"a":1,"b":2,"a":3}', '{"1":"a","1":"b","0":"c"}', '{"a":{"x":1},"a":{"y":2}}', '{"a":[1],"a":2,"a":null}',
  '{"\\u0061":1,"a":2}', '{"a":1,"\\u0061":2,"b":3}', '{"k":1,"k":2,"k":3,"k":4}',
  // Two spellings of one letter are two keys to JS.
  '{"é":1,"e\u0301":2}', '[{"\u00c5":1,"\u212b":2,"A\u030a":3}]',
  // The first spelling written again after the second, and K beside the Kelvin sign: Swift's dictionary has one
  // key for each pair, and which value it keeps depends on the order they were written in.
  '{"é":1,"e\u0301":2,"é":3}', '{"K":1,"\u212a":2}', '{"e\u0301":{"é":1,"e\u0301":2},"é":[1],"a":{"\u212a":1,"K":2,"\u212a":3}}',
  '{"__proto__":1,"a":2}', '{"__proto__":{"x":1}}', '{"a":{"__proto__":null}}', '{"constructor":1,"toString":2,"hasOwnProperty":3,"valueOf":4}',
  // Strings: every escape, both cases of hex, pairs, and what is written back raw.
  '"\\"\\\\\\/\\b\\f\\n\\r\\t"', '"\\u0041\\u00e9\\u00E9\\u2028\\u2029\\ud83d\\ude00\\uD83D\\uDE00"', '"\\u0000"', '"a\\u0000b"',
  '"\\u001f"', '"\\u007f"', '"\\u0080"', '"\\ufeff"', '"\\uffff"', '"\\ufffd"', '"\\u0008\\u0009\\u000a\\u000b\\u000c\\u000d\\u000e"',
  '"é ñ 日本 😀 e\u0301 \u2028 \u2029 \u007f \u00a0 \ufeff Ａ"', '"/"', '"\\/"', '"a/b"', '"<script>"', '"\\u003c"', '"\'"', '" "',
  '"tab\\tnew\\nline"', '{"a/b":"c/d"}', '{"\\n":"\\t"}', '{"\\"":"\\\\"}', '"\\ud83d\\ude00\\ud83d\\ude00"',
  // Half a pair: JSON.parse keeps it, UTF-8 cannot.
  '"\\ud83d"', '"\\ude00"', '"\\ud83dx"', '"x\\ud83d"', '"\\ud83d\\u0041"', '"\\ud83d\\ud83d\\ude00"', '"\\ude00\\ud83d"', '"a\\udfffb"',
  '"\\ud83d\\n"', '"\\ud800\\udbff"', '"\\udc00\\udfff"', '{"\\ud800":1}', '["\\ud83d","\\ude00"]', '"\\ud83d\\\\ude00"',
  // Spacing: the four characters JSON allows, anywhere between tokens.
  '{ "a" : [ 1 , 2 ] , "b" : { } }', '\t{\n\t"a"\r\n:\r1\n}\t', '[\n  1,\n  2\n]', ' [ ] ', ' { } ', '[1,[2,[3,[4]]],{"a":[]}]',
  `[${NUMBER_TEXTS.join(', ')}]`,
  '{"value":1.0}', '{"value":1.5}', '{"scale":"2"}', '{"name":"x","color":null}',
  '{"$type":"to.atpota.tracker.number","name":"Run","inputMethod":"value","unit":"km","scale":1,"visibility":"public","createdAt":"2026-10-01T08:00:00.000Z","share":{"enabled":true,"every":3,"trigger":"goal","futureShareKey":7},"goal":{"type":"reach","aggregation":"sum","targetValue":4000,"futureGoalKey":"x"},"futureField":{"a":[1,2,{"b":null}]}}',
]

const INVALID = [
  '', ' ', '\n', 'nul', 'nulll', 'True', 'NULL', 'tru', 'falsee', 'undefined', 'NaN', 'Infinity', '-Infinity', '+1', '.5', '1.', '1.e5',
  '1e', '1e+', '1e-', '1E', '-', '--1', '- 1', '01', '-01', '00', '0x10', '1_000', '1,5', '0b1', '1e5.5', '1.5.5', '1 2', '1,', '1e5e5',
  '-0x', '0.', '5.', '-.5', '+0', '1e+-2', '1ee2', '1.2e', '١', '1٢', '１',
  '[', ']', '[1', '[1,', '[1,]', '[,1]', '[1 2]', '[1,,2]', '[1;2]', '[,]', '[-]', '[+]', '[.]', '[e]', '[0e]', '[1E+]', '[1.0e]', '[-.5]',
  '[5.]', '[0.]', '[01]', '[1,2,3', '[1]]', '[] []', '[[]', '[]]', '[1}', '[:1]', '["a":1]',
  '{', '}', '{"a"', '{"a":', '{"a":1', '{"a":1,', '{"a":1,}', '{,"a":1}', '{"a" 1}', '{"a":1 "b":2}', '{a:1}', "{'a':1}", '{"a":1}}',
  '{"a":1}{"b":2}', '{"a":1,"a"}', '{"a":[1,2}', '[{"a":1]', '{"a":"b":"c"}', '{"a"::1}', '{1:2}', '{null:1}', '{"a":}', '{"a",1}',
  '{"a":1;"b":2}', '{[1]:2}', '{"a":1,,"b":2}', '{:1}', '{"a":1]',
  '"', '"abc', '"abc\\', '"abc\\"', '"\\x41"', '"\\u12"', '"\\u12G4"', '"\\u 123"', '"\\U0041"', '"\\a"', "\"\\'\"", '"\\0"', '"\\v"',
  '"\\u"', '"\\u123"', '"\\ud83d\\u"', '"\\ud83d\\uZZZZ"', '"\\ud83d\\ude0"', '"a\tb"', '"a\nb"', '"a\rb"', '"a\u0001b"', '"a\u001fb"',
  '"a\u0000b"', '"a\bb"', '"a\fb"', "'abc'", '"a""b"', '"a" "b"', 'nullx', 'truefalse', '1true', 'null null', 'true,', '"a":1',
  '// c\n1', '/* c */ 1', '1 // c', '1 /* c */', '# c\n1', '\u000b1', '\u000c1', '\u00a01', '\u20281', '\u20291', '1\u000b', '1\u00a0',
  ' \ufeff1', '1\ufeff', '\u00001', '1\u0000', '[1\u0000]', '\u3000null', 'null\u0085',
]

/* ---- the generated texts ------------------------------------------------------ */

const KEY_TEXTS = [
  '"a"', '"b"', '"c"', '"name"', '"value"', '"$type"', '"createdAt"', '"goal"', '"0"', '"1"', '"2"', '"7"', '"10"', '"11"', '"01"',
  '"9"', '"4294967294"', '"4294967295"', '"-1"', '"1.5"', '""', '"é"', '"\\u0061"', '"A"', '"Z"', '"z"', '"_"', '"__proto__"',
  '"\\ud83d\\ude00"', '"😀"', '"Ａ"', '"x y"', '"\\n"', '"a/b"', '"\\u00e9"', '"日本"', '"ß"', '"aa"', '"ab"', '"B"',
]
const STRING_PARTS = [
  'a', 'b', 'Run', 'km', ' ', 'at://did:plc:me/to.atpota.tracker.number/3kabc', '2026-10-20', '\\n', '\\"', '\\\\', '\\/', '/', '\\u00e9',
  '\\u0041', '\\ud83d\\ude00', '\\t', '\\b', '\\f', '\\r', '\\u0000', '\\u001f', '\\u2028', 'é', '日', '😀', '\u2028', '\u007f', 'ß',
  'e\u0301', '\\uD83D\\uDE00', "'", '<', '&', '{', '[', ',', ':', 'null', '1',
]
const SPACES = [' ', '\n', '\t', '\r\n', '  ', '\r', ' \n ']

function generator(seed) {
  const r = random(seed)
  const ws = () => (r.chance(0.72) ? '' : r.pick(SPACES))
  const number = () => {
    const roll = r.next()
    if (roll < 0.4) return r.pick(NUMBER_TEXTS)
    if (roll < 0.7) return String(r.int(-1000, 100000))
    if (roll < 0.8) return `${r.int(0, 999)}.${String(r.int(0, 99999)).padStart(r.int(1, 6), '0')}`
    if (roll < 0.9) return `${r.chance(0.5) ? '-' : ''}${r.int(1, 9)}${r.chance(0.5) ? `.${r.int(0, 999999)}` : ''}${r.pick(['e', 'E'])}${r.pick(['', '+', '-'])}${r.int(0, 30)}`
    // any double at all, as JS writes it
    const x = fromBits(Math.floor(r.next() * 0x7ff00000) | (r.chance(0.5) ? 0x80000000 : 0), Math.floor(r.next() * 4294967296))
    return String(x)
  }
  const string = () => {
    let out = '"'
    for (let n = r.int(0, 4); n > 0; n--) out += r.pick(STRING_PARTS)
    return `${out}"`
  }
  const scalar = () => {
    const roll = r.next()
    if (roll < 0.12) return r.pick(['null', 'true', 'false'])
    if (roll < 0.55) return number()
    return string()
  }
  const value = (depth) => {
    const roll = r.next()
    if (depth >= 4 || roll < 0.42) return scalar()
    if (roll < 0.68) {
      const items = []
      for (let n = r.int(0, 4); n > 0; n--) items.push(ws() + value(depth + 1) + ws())
      return `[${items.length ? items.join(',') : ws()}]`
    }
    const members = []
    for (let n = r.int(0, 7); n > 0; n--) members.push(`${ws()}${r.pick(KEY_TEXTS)}${ws()}:${ws()}${value(depth + 1)}${ws()}`)
    return `{${members.length ? members.join(',') : ws()}}`
  }
  return { r, document: () => ws() + value(0) + ws() }
}

// One small edit to a text: a character gone, one more, or one changed.
// Most break the JSON; whether one does is JSON.parse's to say.
const EDIT_CHARS = Array.from('{}[],:"\\0123456789.-+eEtrufalsnxX \n\t\'/')
function edited(text, r) {
  const points = Array.from(text)
  const at = r.int(0, Math.max(0, points.length - 1))
  const roll = r.next()
  if (roll < 0.34 && points.length) points.splice(at, 1)
  else if (roll < 0.67) points.splice(at, 0, r.pick(EDIT_CHARS))
  else if (points.length) points[at] = r.pick(EDIT_CHARS)
  return points.join('')
}

/* ---- the fixture -------------------------------------------------------------- */

const DOUBLES = [
  0, -0, 1, -1, 5, 0.5, 1.5, -2.5, 0.1, 0.2, 0.1 + 0.2, 1e21, -1e21, 999999999999999900000, 1e22, 123456789012345680000, 1e16, 1e15,
  1e-7, 1e-6, 0.000001, 5e-324, 1.7976931348623157e308, 2.2250738585072014e-308, 9007199254740991, 9007199254740992, 9007199254740994,
  -9007199254740992, 2 ** 63, -(2 ** 63), 2 ** 64, 4503599627370495.5, 14.1, 4.35, 1.005, 100 / 3, 6.02214076e23, 1e300, 1e-300, 2 ** -1074,
  NaN, Infinity, -Infinity,
]

// Whole numbers past what a double holds exactly: JS reads the nearest
// double, and writes that.
const WHOLES = [
  '0', '1', '-1', '9007199254740991', '9007199254740992', '9007199254740993', '9007199254740994', '9007199254740995',
  '-9007199254740993', '9223372036854775807', '-9223372036854775808', '9223372036854775806', '1000000000000000000',
  '999999999999999999', '72057594037927937', '4611686018427387905', '-4611686018427387905', '1234567890123456789',
  '18014398509481985', '100000000000000000', '123456789012345678',
]

// The exact whole number a JSON number spells, as decimal digits, when it
// spells one and 64 bits hold it; undefined otherwise. The engine has no
// answer to this (it only has the double), so it is worked out from the text
// with BigInt.
function wholeOf(text) {
  const m = /^(-?)(\d+)(?:\.(\d+))?(?:[eE]([+-]?\d+))?$/.exec(text)
  if (!m) return undefined
  let digits = (m[2] + (m[3] || '')).replace(/^0+/, '')
  if (!digits) return '0'
  let tens = Number(m[4] || 0) - (m[3] || '').length
  const zeros = /0*$/.exec(digits)[0].length
  digits = digits.slice(0, digits.length - zeros)
  tens += zeros
  if (tens < 0 || digits.length + tens > 19) return undefined
  const n = BigInt(digits) * 10n ** BigInt(tens) * (m[1] ? -1n : 1n)
  return n >= -(2n ** 63n) && n <= 2n ** 63n - 1n ? String(n) : undefined
}

function jsonFixture() {
  const parse = []
  const seen = new Set()
  const add = (text, opts) => {
    if (seen.has(text)) return
    seen.add(text)
    const row = parseRow(text, opts)
    if (row) parse.push(row)
  }
  for (const text of VALID) add(text)
  for (const text of INVALID) add(text)
  // Every character JSON.stringify escapes, and its neighbours, written by the engine itself.
  for (let cp = 0; cp <= 0xa0; cp++) add(JSON.stringify(`a${String.fromCodePoint(cp)}b`), { two: false })
  for (const cp of [0x2027, 0x2028, 0x2029, 0x202a, 0xd7ff, 0xe000, 0xfeff, 0xfffd, 0xffff, 0x10000, 0x1f600, 0x10ffff]) {
    add(JSON.stringify(String.fromCodePoint(cp)), { two: false })
  }

  const { r, document } = generator(0x4a534f4e)
  const whole = []
  for (let n = 0; n < 260; n++) {
    const text = document()
    whole.push(text)
    add(text, { two: n % 3 === 0 })
  }
  for (let n = 0; n < 700; n++) add(edited(whole[n % whole.length], r), { two: false })

  // Objects with more keys than a reader would walk one by one: keys that
  // come back, array indexes among them, and one with every key new.
  const wide = random(0x77696465)
  for (const [members, pool] of [[40, 25], [120, 60], [300, 4000], [17, 16], [18, 17], [64, 9]]) {
    const parts = []
    for (let n = 0; n < members; n++) {
      const k = wide.int(0, pool - 1)
      const key = wide.chance(0.3) ? String(k) : wide.chance(0.1) ? `0${k}` : `k${k}`
      parts.push(`${JSON.stringify(key)}:${n}`)
    }
    add(`{${parts.join(',')}}`, { two: false })
  }

  const numbers = []
  const spellings = new Set(NUMBER_TEXTS)
  const g = generator(0x6e756d73)
  for (let n = 0; n < 500; n++) {
    const roll = g.r.next()
    if (roll < 0.25) {
      // around the whole numbers a double stops holding
      const base = BigInt(g.r.pick(['9007199254740992', '9223372036854775807', '1000000000000000000', '4611686018427387904', '72057594037927936']))
      spellings.add(`${g.r.chance(0.5) ? '-' : ''}${base + BigInt(g.r.int(-40, 40))}${g.r.pick(['', '', '.0', '.5', 'e0', '.000', 'e1', 'e-1'])}`)
    } else if (roll < 0.45) {
      let digits = String(g.r.int(1, 9))
      for (let k = g.r.int(0, 40); k > 0; k--) digits += g.r.int(0, 9)
      const cut = g.r.int(1, digits.length)
      spellings.add(`${digits.slice(0, cut)}${cut < digits.length ? `.${digits.slice(cut)}` : ''}${g.r.chance(0.5) ? `e${g.r.int(-45, 45)}` : ''}`)
    } else {
      const x = fromBits(Math.floor(g.r.next() * 0x7ff00000) | (g.r.chance(0.5) ? 0x80000000 : 0), Math.floor(g.r.next() * 4294967296))
      spellings.add(String(x))
      if (g.r.chance(0.3)) spellings.add(x.toExponential())
      if (g.r.chance(0.3) && Math.abs(x) < 1e21 && Math.abs(x) > 1e-7) spellings.add(x.toFixed(g.r.int(0, 20)))
    }
  }
  for (const text of spellings) {
    const x = JSON.parse(text)
    if (typeof x !== 'number') throw new Error(`${text} is not a JSON number`)
    const row = { text, x: bitsOf(x) }
    const i = wholeOf(text)
    if (i !== undefined) row.i = i
    numbers.push(row)
  }

  const indents = [
    '{"a":1,"b":[1,2,{"c":null,"d":[]}],"e":{},"f":[],"g":"x","h":{"i":{"j":[[],[1],{}]}}}', '[]', '{}', '[[]]', '[{}]', '{"a":[]}', '1', '"x"',
    'null', '[1,[2,[3]]]', '{"2":{"1":true,"0":false},"1":[null]}', VALID.at(-1),
  ].map((text) => ({ text, out: [-1, 0, 1, 2, 4, 9, 10, 11, 100].map((n) => ({ n, s: JSON.stringify(JSON.parse(text), null, n) })) }))

  return {
    about:
      'JSON.parse and JSON.stringify (Node). parse: is `text` JSON (`ok`), and if so JSON.stringify of what it parsed to: `compact`, `two` with two spaces (not on every row), and `sorted`, with the keys of each object put in again in sorted order first. In a `lone` row the text makes half a surrogate pair, and the three are of the value with each half replaced by U+FFFD. In an `equivalentKeys` row an object holds two keys that are one string to Swift. numbers: `x` is the double JSON.parse reads `text` as, and `i` the whole number the text spells exactly, where it spells one that 64 bits hold. indents: JSON.stringify(JSON.parse(text), null, n). doubles: JSON.stringify(x). wholes: JSON.stringify(Number(i)), the digits JS writes for a whole number it holds as a double.',
    parse,
    numbers,
    indents,
    doubles: DOUBLES.map((x) => ({ x: bitsOf(x), s: JSON.stringify(x) })),
    wholes: WHOLES.map((i) => ({ i, s: JSON.stringify(Number(i)) })),
  }
}

/* ---- registration ------------------------------------------------------------- */

export default function register({ fixture, LONDON }) {
  fixture('js-json', () => jsonFixture(), { zone: LONDON, depth: 2 })
}
