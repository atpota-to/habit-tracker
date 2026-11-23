// F-core (00 §3.10, K1.1): what JavaScript itself answers for the helpers in
// TrackerKit's Util/Core, so the Swift ports are checked against the engine
// and not against a second reading of the spec.
//
//   js-core-number.json      Math.round, String(x), x.toFixed(d)
//   js-core-coercion.json    !!v, Number(v) and String(v) of JSON values, and Number(string) at length
//   js-core-text.json        \s, trim, slice, lastIndexOf, Array.from, UTF-8 length, clampText, graphemesOf, ===
//   js-core-url.json         encodeURIComponent, decodeURIComponent, URLSearchParams both ways, og.js#qs
//   js-core-collation.json   String#localeCompare: pairs, whole lists sorted by it, and the same
//                            with { sensitivity: 'base' }
//   js-core-format.json      format.js (formatNum, formatCompact, formatReading, pluralize, relativeTime)
//                            and toLocaleString in seven locales
//   js-core-date-<zone>.json new Date(y, m, d, …), the getters, setDate / setMonth / setFullYear /
//                            setHours, dates.js (dayKey, parseDayKey, weekWindow), Date.parse,
//                            toISOString and toLocaleDateString, one file per time zone, with the
//                            zone's changes of offset as Node's time zone database has them
//
// Every case is either on a list of awkward inputs or drawn from a seeded
// generator (mulberry32), so a second run writes the same bytes. Nothing
// reads the clock or Math.random.
//
// How values are spelled, because JSON cannot hold them all:
// - a double is its 64 bits as 16 hex digits (`x`, `r`): exact, and it can
//   be NaN, an infinity or -0;
// - an instant is whole milliseconds since 1970 (`t`), null for an Invalid Date;
// - a string a JS `slice` may have cut inside a surrogate pair is its UTF-16
//   code units as numbers.
// The Swift suites that read these are in Tests/TrackerKitTests/Util/Core/.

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

/* ---- numbers ---------------------------------------------------------------- */

// The doubles every number function is asked about: the specs' own examples,
// the edges of each rule, and the places a formatter usually goes wrong.
const AWKWARD_NUMBERS = [
  0, -0, 1, -1, 5, 0.5, -0.5, 1.5, -1.5, 2.5, -2.5, 3.5, -3.5, 0.49999999999999994, -0.49999999999999994,
  0.5000000000000001, -0.5000000000000001, 0.2, -0.2, -0.6, -2.6, 2.4999999999999996, 4503599627370495.5,
  4503599627370496, 4503599627370497, -4503599627370495.5, 9007199254740991, 9007199254740992, 9007199254740994,
  -9007199254740992, 1e21, -1e21, 999999999999999900000, 1.0000000000000001e21, 1e22, 1.5e21, 123456789012345680000,
  1.2345678901234568e20, 1e16, 1e15, 12345678901234567890, 1e-7, 1e-6, 9.999999999999999e-7, 0.000001, 0.0000012, 5e-7,
  1.23e-18, 1e-10, 5e-324, 1e-323, 2.2250738585072014e-308, 2.225073858507201e-308, 1.7976931348623157e308,
  4.9e-324, 0.1, 0.2, 0.3, 0.1 + 0.2, 0.7, 0.07, 100 / 3, 1 / 3, 2 / 3, 26.75, 14.1, 71.8, 0.82, 4.35, 1.005, 1.0005,
  2.0015, 1.0004999, 0.0005, -0.0005, -1.0005, 0.0004, -0.0004, 8.345, 2.345, 1.45, 1.25, -1.25, 0.125, 2.675, 72.35,
  9.995, 9.996, 0.995, 0.9995, 99.995, 0.05, 0.005, -0.001, 0.045, 1.255, 10.235, 1.15, 1.35, 1.55, 123.456, 1234.5678,
  1234567.891, 12345.67, 2000.5, 1234.56789, 1250, 12000, 100000, 999, 999.9, 999.95, 999.999, 999.9995, 1000, 999999,
  999999.5, 1e6, 1e9, 1e12, 999999999, 1.5e9, 2.3e6, -3.14159, 3.14159, 19.999, 20, 7, 42, 1e300, 1e100, 1e23, 1e25,
  8.41e21, 2 ** 60, 2 ** 64, 2 ** 70, 2 ** -10, 2 ** -30, 2 ** -1022, 2 ** -1074, 2 ** 1023, 6.02214076e23,
  1.7976931348623155e308, 4.2e-9, 0.1 * 3, 0.57 * 100, 1.1 * 1.1, 33.33, 66.67, 0.615, 10.5, 11.5, 0.15, 0.25, 0.35,
  // Exactly half way between the two shortest candidates: the even digit wins.
  2804449.60400390625, -2189366.94580078125, 123760.567626953125, 219279587856445.125, 594160216655568.25, 2.00000762939453125,
  NaN, Infinity, -Infinity,
]

function generatedNumbers(seed, count) {
  const r = random(seed)
  const out = []
  while (out.length < count) {
    const kind = out.length % 7
    let x
    if (kind === 0) {
      // any finite double at all
      x = fromBits(r.int(0, 0xffffffff), r.int(0, 0xffffffff))
      if (!Number.isFinite(x)) continue
    } else if (kind === 1) {
      // an everyday magnitude with a full mantissa
      x = (1 + r.next()) * 2 ** r.int(-40, 70) * (r.chance(0.3) ? -1 : 1)
    } else if (kind === 2) {
      // a short decimal, as a person types one
      const digits = r.int(0, 6)
      x = (r.int(0, 10 ** r.int(1, 8)) / 10 ** digits) * (r.chance(0.3) ? -1 : 1)
    } else if (kind === 3) {
      // a tie in decimal: …5 one place past where it will be rounded
      const digits = r.int(0, 5)
      x = ((2 * r.int(0, 50000) + 1) / (2 * 10 ** digits)) * (r.chance(0.3) ? -1 : 1)
    } else if (kind === 4) {
      // a whole number, small or past 2^53
      x = Math.trunc((r.next() - 0.3) * 10 ** r.int(1, 24))
    } else if (kind === 5) {
      // a half or a quarter: exact ties in binary
      x = (r.int(-200000, 200000) + r.pick([0.5, 0.25, 0.75, 0.125])) * 2 ** r.int(-3, 3)
    } else {
      // 18 significant digits ending in 5, exactly: where 17 digits are
      // needed, the two candidates are equally near and the even one is the answer
      const wholeDigits = r.int(1, 15)
      const bits = 18 - wholeDigits
      x = (r.int(10 ** (wholeDigits - 1), 10 ** wholeDigits - 1) + (2 * r.int(0, 2 ** (bits - 1) - 1) + 1) / 2 ** bits) * (r.chance(0.3) ? -1 : 1)
    }
    out.push(x)
  }
  return out
}

function numberFixture() {
  const numbers = [...AWKWARD_NUMBERS, ...generatedNumbers(11, 720)]
  const r = random(12)
  const fixed = []
  for (const x of AWKWARD_NUMBERS) for (const d of [0, 1, 2, 3]) fixed.push({ x: bitsOf(x), d, s: x.toFixed(d) })
  for (const x of generatedNumbers(13, 900)) {
    const d = r.chance(0.85) ? r.int(0, 6) : r.pick([7, 10, 15, 17, 20, 25, 50, 100])
    fixed.push({ x: bitsOf(x), d, s: x.toFixed(d) })
  }
  return {
    about: 'Math.round(x), String(x) and x.toFixed(d). x and r are doubles as 16 hex digits of their bits.',
    round: numbers.map((x) => ({ x: bitsOf(x), r: bitsOf(Math.round(x)) })),
    string: numbers.map((x) => ({ x: bitsOf(x), s: String(x) })),
    fixed,
  }
}

/* ---- text -------------------------------------------------------------------- */

const SPACES = ['\t', '\n', '\u000b', '\u000c', '\r', ' ', '\u00a0', '\u1680', '\u2000', '\u2003', '\u200a', '\u2028', '\u2029', '\u202f', '\u205f', '\u3000', '\ufeff']
// Look like whitespace, and are not, to JS.
const NOT_SPACES = ['\u0085', '\u180e', '\u200b', '\u200c', '\u200d', '\u2060', '\u001f', '\u0000']
const WORDS = [
  'a', 'b', 'Run', 'km', 'x', 'Garden log', 'Canal loop', 'é', 'e\u0301', 'ñ', 'Ünï', 'a\u0308\u0301', 'ß', 'ﬁ', '読', '中文', 'かな',
  '각', '\u1100\u1161\u11a8', 'क्ष', 'नमस्ते', 'ก็', 'مرحبا', 'שלום', '😀', '🏃', '🏃🏽‍♀️', '👨‍👩‍👧', '🇬🇧', '🇬🇧🇫🇷', '❤️', '🏳️‍🌈',
  '👍🏿', '𝒳', '𐍈', '🧑‍🤝‍🧑', '’', '“x”', '–', '…', '·', '0', '42', '-', '_', '%', '+', '&', '=', '?', '#', '/', "'", '~', '*',
]

function randomText(r, { spaces = true, max = 6 } = {}) {
  let s = ''
  const parts = r.int(0, max)
  for (let i = 0; i < parts; i++) {
    if (spaces && r.chance(0.45)) {
      const run = r.int(1, 3)
      for (let j = 0; j < run; j++) s += r.chance(0.85) ? r.pick(SPACES) : r.pick(NOT_SPACES)
    }
    s += r.pick(WORDS)
  }
  if (spaces && r.chance(0.5)) s += r.chance(0.85) ? r.pick(SPACES) : r.pick(NOT_SPACES)
  return s
}

const unitsOf = (s) => Array.from({ length: s.length }, (_, i) => s.charCodeAt(i))
const pointsOf = (s) => Array.from(s, (c) => c.codePointAt(0))

// Consonants stacked with a joining sign (UAX #29 rule GB9c): one cluster to
// Intl.Segmenter in twenty scripts, where a Swift Character knows six.
const STACKED_WORDS = [
  'ស្រី', 'ខ្មែរ', 'កម្ពុជា', 'ကမ္ဘာ', 'မြန်မာ', 'သင်္ဘော', 'ᨲ᩠ᩅ', 'ᬓ᭄ᬱ', 'ᮊ᮪ᮊ', 'ꦏ꧀ꦠ', 'ꯀ꫶ꯀ', 'क्षत्रिय', 'स्त्री', 'স্ত্রী', 'ક્ષ', 'କ୍ଷ', 'క్ష', 'ക്ഷ',
  '\u{11103}\u{11133}\u{11107}', '\u{11f04}\u{11f42}\u{11f12}', '\u{11a0b}\u{11a47}\u{11a0c}', 'ក\u17d2', '\u17d2ក', 'ក\u200d\u17d2ក', 'ក\u17d2\u200dក', 'ក\u17d2\u200cក',
  'ក\u17d2a', 'a\u17d2ក', 'ក\u17c6\u17d2ក', 'ក\u17b6\u17d2ក', 'ក\u17d2ក\u17d2ក\u17d2ក', 'ក\u094dक', 'क\u17d2ក', 'က\u103a\u1039က',
]
// The letters, marks and digits of the blocks those scripts are in, and of four that stack nothing.
const STACKING_BLOCKS = [
  [0x900, 0x97f], [0x980, 0x9ff], [0xa80, 0xaff], [0xb00, 0xb7f], [0xc00, 0xc7f], [0xd00, 0xd7f], [0x1000, 0x109f], [0x1780, 0x17ff], [0x1a20, 0x1aaf], [0x1b00, 0x1b7f],
  [0x1b80, 0x1bbf], [0xa980, 0xa9df], [0xa9e0, 0xa9ff], [0xaa60, 0xaa7f], [0xaae0, 0xaaff], [0xabc0, 0xabff], [0x10a00, 0x10a5f], [0x11100, 0x1114f], [0x11380, 0x113ff],
  [0x11900, 0x1195f], [0x11a00, 0x11a4f], [0x11a50, 0x11aaf], [0x11f00, 0x11f5f], [0xe00, 0xe7f], [0xe80, 0xeff], [0xb80, 0xbff], [0xd80, 0xdff],
]
const JOINING_SIGNS = [0x94d, 0x9cd, 0xacd, 0xb4d, 0xc4d, 0xd4d, 0x1039, 0x17d2, 0x1a60, 0x1b44, 0x1bab, 0xa9c0, 0xaaf6, 0x10a3f, 0x11133, 0x113d0, 0x1193e, 0x11a47, 0x11a99, 0x11f42].map((cp) =>
  String.fromCodePoint(cp),
)

function stackedText(r) {
  const pools = STACKING_BLOCKS.map(([from, to]) => {
    const out = []
    for (let cp = from; cp <= to; cp++) {
      const c = String.fromCodePoint(cp)
      if (/\p{L}|\p{M}|\p{N}/u.test(c)) out.push(c)
    }
    return out
  })
  const extras = ['\u200d', '\u200c', 'a', ' ', '\u0301', '😀', '\ufe0f']
  return () => {
    const pool = r.pick(pools)
    const own = JOINING_SIGNS.filter((sign) => pool.includes(sign))
    let s = ''
    const n = r.int(1, 7)
    for (let i = 0; i < n; i++) {
      const kind = r.next()
      if (kind < 0.55) s += r.pick(pool)
      else if (kind < 0.8) s += r.pick([...own, '\u200d', ...(r.chance(0.1) ? JOINING_SIGNS : [])])
      else if (kind < 0.9) s += r.pick(extras)
      else s += r.pick(r.pick(pools))
    }
    return s
  }
}

async function textFixture(load) {
  const { clampText, graphemesOf } = await load('src/utils/trackerDraft.js')
  const { utf8Len } = await load('src/utils/richtext.js')

  // Every code point \s matches, and every one trim strips (the same set).
  const whitespace = []
  const trimmed = []
  for (let cp = 0; cp <= 0x10ffff; cp++) {
    if (cp >= 0xd800 && cp <= 0xdfff) continue
    const c = String.fromCodePoint(cp)
    if (/\s/.test(c)) whitespace.push(cp)
    if (c.trim() === '') trimmed.push(cp)
  }

  const r = random(21)
  const strings = [
    '', ' ', '  a \u00a0\u3000 b\n', '\ufeffx\u0085', 'a😀b', '🏃🏽‍♀️', 'é', '’', '\r\n', ' \u0301x ', '\u200b a \u200b',
    'a\u2028b\u2029c', '\t\ttabs\t\t', 'no-space', '   ', '\u180e\u180e', ...SPACES, ...NOT_SPACES,
  ]
  while (strings.length < 380) strings.push(randomText(r))
  const cases = strings.map((s) => ({
    s,
    trim: s.trim(),
    trimEnd: s.trimEnd(),
    collapse: s.replace(/\s+/g, ' '),
    strip: s.replace(/\s+/g, ''),
    utf16: s.length,
    scalars: pointsOf(s),
    utf8: utf8Len(s),
  }))

  // slice(0, n) in UTF-16 units and in code points, n on both sides of every edge.
  const prefix = []
  const sliceable = ['', 'a😀b', '😀', '🏃🏽‍♀️', 'abc', 'é😀', '👨‍👩‍👧 family', '𝒳𝒳𝒳']
  while (sliceable.length < 90) sliceable.push(randomText(r, { spaces: false, max: 5 }))
  for (const s of sliceable) {
    const ns = new Set([0, 1, 2, 3, s.length - 1, s.length, s.length + 2, -1, -2, r.int(-6, 12), r.int(0, s.length + 1)])
    for (const n of ns) prefix.push({ s, n, utf16: unitsOf(s.slice(0, n)), scalar: Array.from(s).slice(0, n).join('') })
  }

  const lastIndex = []
  const needles = [' ', 'a', '😀', '-', 'é', '\u00a0', 'x', '🏃']
  for (const s of ['', ' ', 'a b c', 'no', '😀 a 😀 b', 'a😀', 'trailing ', ' leading', 'x-y-z', 'ééé']) {
    for (const needle of needles) lastIndex.push({ s, needle, i: s.lastIndexOf(needle) })
  }
  while (lastIndex.length < 260) {
    const s = randomText(r, { max: 7 })
    const needle = r.pick(needles)
    lastIndex.push({ s, needle, i: s.lastIndexOf(needle) })
  }

  // trackerDraft.js#clampText: graphemes and bytes, each limit able to bite first.
  const clamp = []
  const clampable = [
    ['abcdef', 3, null], ['abcdef', 10, 4], ['読'.repeat(40), 40, 80], ['😀'.repeat(45), 40, 80], ['👨‍👩‍👧'.repeat(6), 40, 80],
    ['x'.repeat(50), 40, 80], ['', 5, 5], ['abc', 0, null], ['abc', 5, 0], ['é'.repeat(10), 10, 7], ['e\u0301'.repeat(10), 4, 100],
    ['🇬🇧🇫🇷🇩🇪', 2, null], ['🇬🇧🇫🇷🇩🇪', 5, 9], ['क्षत्रिय', 2, null], ['각각각', 2, 7], ['\r\n\r\n', 1, null], ['a\u0308\u0301bc', 1, 4],
    ['🏳️‍🌈🏳️‍🌈', 1, null], ['👍🏿👍🏿', 1, 7], ['❤️❤️', 1, null], ['ก็ก็', 1, null],
  ]
  while (clampable.length < 300) clampable.push([randomText(r, { max: 8 }), r.int(0, 12), r.chance(0.3) ? null : r.int(0, 40)])
  for (const [s, g, b] of clampable) clamp.push({ s, g, b, r: b == null ? clampText(s, g) : clampText(s, g, b) })

  // trackerDraft.js#graphemesOf, and clampText again, where consonants stack.
  // Their own generator, so the rows above stay as they were.
  const stacked = stackedText(random(22))
  const graphemeStrings = ['', 'abc', 'e\u0301', '🏃🏽‍♀️', '👨‍👩‍👧ab', '🇬🇧🇫🇷', '\r\n', '각', '\u1100\u1161\u11a8', 'ก็', ...STACKED_WORDS]
  while (graphemeStrings.length < 300) graphemeStrings.push(stacked())
  const graphemes = graphemeStrings.map((s) => ({ s, g: graphemesOf(s) }))
  const rc = random(23)
  for (const s of STACKED_WORDS) for (const g of [1, 2, 3]) clamp.push({ s, g, b: null, r: clampText(s, g) })
  for (let i = 0; i < 160; i++) {
    const s = stacked() + (rc.chance(0.5) ? stacked() : '')
    const g = rc.int(0, 5)
    const b = rc.chance(0.4) ? null : rc.int(0, 30)
    clamp.push({ s, g, b, r: b == null ? clampText(s, g) : clampText(s, g, b) })
  }

  // === on strings: the same code units, whatever they look like.
  const twins = [
    ['é', 'e\u0301'], ['é', 'é'], ['Å', '\u212b'], ['ñ', 'n\u0303'], ['각', '\u1100\u1161\u11a8'], ['a', 'a'], ['a', 'A'], ['', ''],
    ['ﬁ', 'fi'], ['a\u0301\u0328', 'a\u0328\u0301'], ['Ω', '\u2126'], ['x', 'x '],
  ]
  const equal = twins.map(([a, b]) => ({ a, b, eq: a === b }))
  while (equal.length < 120) {
    const a = randomText(r, { max: 3 })
    const b = r.chance(0.4) ? a : r.chance(0.5) ? a.normalize('NFD') : randomText(r, { max: 3 })
    equal.push({ a, b, eq: a === b })
  }

  return {
    about:
      'JS strings: the code points \\s matches and trim strips; per string trim, trimEnd, replace(/\\s+/g, " " | ""), length, Array.from and richtext.js#utf8Len; slice(0, n) as UTF-16 units and Array.from(s).slice(0, n).join(""); lastIndexOf; trackerDraft.js#clampText(s, g, b); trackerDraft.js#graphemesOf(s); a === b.',
    whitespace,
    trimmed,
    cases,
    prefix,
    lastIndex,
    clamp,
    graphemes,
    equal,
  }
}

/* ---- URLs -------------------------------------------------------------------- */

async function urlFixture(load) {
  const { ogImageUrl } = await load('src/utils/og.js')
  const r = random(31)
  const texts = [
    '', 'a b+c/d?e=f&g~h*i-j_k.l!m\'n(o)p', '🏃 é ’', 'did:plc:preview7harness7fixturez', "did:plc:abc!*'()~ +", 'c++ a&b',
    '2026-10-18T19:20:00.123+00:00', 'Run · km & “x”', 'tracker://oauth/callback', 'a%b', '100%', '%41', 'x=y', '\u0000\u0001\u007f',
    'ABCxyz019-_.~', '!*\'()', ';,/?:@&=+$#', '[]{}|\\^`<>"', '\t\n\r', '\u00a0\u2028\ufeff', '𝒳𐍈', 'at://did:plc:me/space/to.atpota.tracker.personal/self',
  ]
  while (texts.length < 240) texts.push(randomText(r, { max: 5 }))

  const component = texts.map((s) => ({ s, enc: encodeURIComponent(s) }))
  const form = texts.map((s) => ({ s, enc: new URLSearchParams({ k: s }).toString().slice(2) }))

  // decodeURIComponent: what encodeURIComponent wrote, then the same damaged.
  const decodable = [
    'a%3Ab', '%E0%A4%A', '%', '%4', '%zz', '%41%42', 'a+b', '%2B', '%e2%82%ac', '%E2%82%AC', '%C3%A9', '%c3%A9', '%C3', '%C3%', '%C3%4', '%C3x',
    '%80', '%BF', '%C0%80', '%C1%BF', '%E0%80%80', '%E0%9F%BF', '%ED%A0%80', '%ED%BF%BF', '%EF%BF%BD', '%F0%9F%8F%83', '%F0%9F%8F', '%F0%80%80%80',
    '%F4%8F%BF%BF', '%F4%90%80%80', '%F5%80%80%80', '%F8%88%80%80%80', '%FF', '%FE', '%00', '%7F', 'é%C3%A9', '%E2%82%ACé', '%25', '%2525', 'a%', 'a%2',
    '%C3%A9%', '%E2%82', '%E2%82%', '%E2%82%4', '%E2%82%41', '%E2%41%AC', '%C3%C3%A9', '%F0%9F%98%80%F0%9F%98', '%f0%9f%98%80', '100%25', '%20+%20',
  ]
  while (decodable.length < 330) {
    const encoded = encodeURIComponent(randomText(r, { max: 3 }))
    const kind = r.int(0, 5)
    if (kind === 0) decodable.push(encoded)
    else if (kind === 1) decodable.push(encoded.toLowerCase())
    else if (kind === 2) decodable.push(encoded.slice(0, r.int(0, encoded.length)))
    else if (kind === 3) {
      const at = r.int(0, encoded.length)
      decodable.push(encoded.slice(0, at) + r.pick(['%', '%8', '%G1', '%80', '%C3', '%FF', '%ED%A0%80', '%E2%82']) + encoded.slice(at))
    } else if (kind === 4) decodable.push(encoded.replace(/%[0-9A-F]{2}/, ''))
    else decodable.push(randomText(r, { max: 3 }).replace(/%/g, '') + encoded)
  }
  const decode = decodable.map((s) => {
    let result = null
    try {
      result = decodeURIComponent(s)
    } catch {}
    return { s, r: result }
  })

  // An XRPC or BFF query (appViewService.js#buildXrpcUrl, oauth-client-backend.js#proxyCall).
  const names = ['q', 'cursor', 'repo', 'collection', 'limit', 'actors', 'reverse', 'rkey', 'a b', 'ключ', 'k&k', 'k=k', 'e', 'f', 'g']
  const value = () => {
    const kind = r.int(0, 7)
    if (kind === 0) return null
    if (kind === 1) return r.int(-5, 1000)
    if (kind === 2) return r.chance(0.5)
    if (kind === 3) return Array.from({ length: r.int(0, 3) }, () => r.pick(texts))
    if (kind === 4) return ''
    return r.pick(texts)
  }
  const query = [
    { items: [['q', 'c++ a&b'], ['cursor', '2026-10-18T19:20:00.123+00:00'], ['r', 'did:plc:x']] },
    { items: [['a', 1], ['b', null], ['d', 'x y'], ['e', false], ['f', ''], ['g', ['p', 'q']]] },
    { items: [] },
    { items: [['only', null]] },
  ]
  while (query.length < 200) {
    const keys = [...new Set(Array.from({ length: r.int(0, 6) }, () => r.pick(names)))]
    query.push({ items: keys.map((k) => [k, value()]) })
  }
  for (const row of query) {
    row.q = new URLSearchParams(Object.fromEntries(row.items.filter(([, v]) => v != null))).toString()
  }

  // og.js#qs, read off ogImageUrl: a null or empty value drops the pair.
  const dropEmpty = [{ pairs: [['kind', 'log'], ['title', 'Run · km & “x”'], ['value', '0'], ['subtitle', ''], ['handle', null], ['unit', null]] }]
  while (dropEmpty.length < 140) {
    const keys = [...new Set(Array.from({ length: r.int(0, 6) }, () => r.pick(['kind', 'title', 'subtitle', 'value', 'unit', 'handle', 'to', 'ref', 'a b'])))]
    dropEmpty.push({ pairs: keys.map((k) => [k, r.chance(0.15) ? null : r.chance(0.15) ? '' : r.pick(texts)]) })
  }
  for (const row of dropEmpty) {
    const url = ogImageUrl(Object.fromEntries(row.pairs))
    row.q = url.slice(url.indexOf('?') + 1)
  }

  // new URLSearchParams(string): the parser.
  const parsable = [
    '', '?', '??a=1', 'a=1', '?a=1', 'a=1&b=2', 'a=1&a=2', 'a', 'a=', '=a', '=', '&', '&&a=1&&', 'a=b=c', 'a+b=c+d', 'a%20b=c%2Bd', 'a=%', 'a=%4', 'a=%zz',
    'a=%C3%A9', 'a=%C3', 'a=%FF', 'a=%E2%82', 'a=%ED%A0%80', 'a=%F0%9F%8F%83', 'a=%F4%90%80%80', 'é=ü', 'session=abc&did=did%3Aplc%3Aalex&signin=n1',
    'error=access_denied&error_description=The+user+said+no', 'a=1?b=2', 'ref=mira.test&to=%2Fprofile%2Fdid%3Aplc%3Amira', 'a=%00', '%EF%BB%BFa=1', 'a;b=c', 'a=1#frag',
  ]
  // Node's URLSearchParams is not the standard's in one corner: where a name
  // or a value holds an escape that decodeURIComponent refuses and also a
  // character past U+007F, Node cuts that character to its low byte
  // ("a=%C3é" reads U+FFFD U+FFFD; a browser, and FormURLEncoding.decodeForm,
  // read U+FFFD "é"). Such a query has no place here: the row would hold
  // Node's mistake.
  const nodeLeavesTheStandard = (q) =>
    q
      .replace(/^\?/, '')
      .split('&')
      .flatMap((pair) => (pair.includes('=') ? [pair.slice(0, pair.indexOf('=')), pair.slice(pair.indexOf('=') + 1)] : [pair]))
      .some((side) => {
        if (!/%[0-9a-f]{2}/i.test(side) || !/[^\u0000-\u007f]/.test(side)) return false
        try {
          decodeURIComponent(side.replace(/\+/g, ' '))
          return false
        } catch {
          return true
        }
      })
  for (const q of parsable) if (nodeLeavesTheStandard(q)) throw new Error(`core.mjs: ${JSON.stringify(q)} is a query Node's URLSearchParams reads wrongly; take it off the list`)
  while (parsable.length < 300) {
    const pieces = []
    const n = r.int(0, 5)
    for (let i = 0; i < n; i++) {
      const side = () => {
        const raw = r.pick(texts)
        const kind = r.int(0, 4)
        if (kind === 0) return new URLSearchParams({ k: raw }).toString().slice(2)
        if (kind === 1) return encodeURIComponent(raw)
        if (kind === 2) return raw.replace(/[&#]/g, '')
        if (kind === 3) return r.pick(['%', '%C3', '%E2%82', '%FF%FE', '%41', '+', '%2B', '%26', '%3D', ''])
        return raw.replace(/[&=#]/g, '')
      }
      pieces.push(r.chance(0.8) ? `${side()}=${side()}` : side())
    }
    const q = (r.chance(0.1) ? '?' : '') + pieces.join(r.chance(0.9) ? '&' : '&&')
    if (!nodeLeavesTheStandard(q)) parsable.push(q)
  }
  const parse = parsable.map((q) => ({ q, pairs: [...new URLSearchParams(q)] }))

  return {
    about:
      'encodeURIComponent(s); new URLSearchParams({ k: s }) for one value; decodeURIComponent(s), null where it throws; an XRPC query (null values dropped, String(v) of the rest); og.js#qs (null and "" dropped); [...new URLSearchParams(q)].',
    component,
    form,
    decode,
    query,
    dropEmpty,
    parse,
  }
}

/* ---- localeCompare ------------------------------------------------------------- */

function collationFixture() {
  const r = random(41)
  // A second generator for the rows added later (the other Latin letters,
  // typed punctuation, the base comparison), so the first rows stay as they were.
  const rr = random(42)
  const sign = (a, b) => Math.sign(a.localeCompare(b))
  const pairs = []
  const add = (a, b) => pairs.push({ a, b, c: sign(a, b) })

  // 01 §6.10's rows, and the edges of each level.
  const fixedPairs = [
    ['ab', 'aB'], ['a', 'A'], ['B', 'a'], ['Z', 'a'], ['2026-10-20T08:00:00+01:00', '2026-10-20T08:00:00.000Z'], ['x10', 'x9'], ['', 'a'], ['abc', 'ab'],
    ['2026-10-20', '2026-10-20T00:00:00.000Z'], ['_', '-'], ['a-b', 'ab'], ['3kabc', '3kAbc'], ['morning-2026-10-01-1', 'evening-2026-10-01-1'],
    ['x-2026-10-01-10', 'x-2026-10-01-9'], ['é', 'f'], ['a b', 'ab'], ['', ''], ['a', 'a'], ['A', 'a'], ['aB', 'Ab'], ['ab', 'AB'], ['aBc', 'Abd'],
    ['a\u0001b', 'ab'], ['a\tb', 'ab'], ['a\tb', 'a b'], ['a\nb', 'a\tb'], ['\r', '\n'], ['\u000b', '\u000c'], ['\u007f', ''], ['\u0000a', 'a'], [' ', '_'], ['$', '0'],
    ['~', '$'], ['%', '`'], ['é', 'è'], ['e', 'é'], ['é', 'E'], ['É', 'e'], ['ea', 'éa'], ['eb', 'éa'], ['Ea', 'éa'], ['éA', 'Ea'], ['aé', 'áe'], ['ae', 'áé'],
    ['Aé', 'aE'], ['é', 'e\u0301'], ['a\u0301\u0302', 'a\u0302\u0301'], ['\u0301', ''], ['\u0301', 'a'], ['a', 'a\u0301'], ['ab', 'a\u0301'], ['ø', 'o'], ['ø', 'p'],
    ['ø', 'oz'], ['Ø', 'ø'], ['ø', 'ö'], ['ł', 'l'], ['Łukasz', 'Lukasz'], ['Łukasz', 'Mira'], ['đ', 'd'], ['ħ', 'h'], ['æ', 'ae'], ['æ', 'af'], ['æ', 'ad'], ['Æ', 'æ'],
    ['œ', 'oe'], ['ß', 'ss'], ['ß', 'st'], ['ß', 'sr'], ['ß', 's'], ['Straße', 'Strasse'], ['Åsa', 'Asa'], ['Åsa', 'Zed'], ['Zoë', 'Zoe'], ['Zoë', 'Zof'],
    ['José', 'Jose'], ['José', 'Josef'], ['Müller', 'Mueller'], ['Müller', 'Muller'], ['Ünal', 'unal'], ['Ünal', 'Unal'], ['Chloé', 'Chloe2'], ['naïve', 'naive'],
    ['🏃 Run', 'Apple'], ['🏃 Run', '1 mile'], ['🏃 Run', '🏃 Walk'], ['😀', 'a'], ['😀', '0'], ['a\u200db', 'ab'], ['a\u00adb', 'ab'], ['a\ufe0f', 'a'],
  ]
  for (const [a, b] of fixedPairs) add(a, b)

  // Any printable ASCII, with the odd control character.
  const printable = Array.from({ length: 95 }, (_, i) => String.fromCharCode(32 + i))
  const controls = ['\t', '\n', '\u000b', '\u000c', '\r', '\u0000', '\u0001', '\u0008', '\u000e', '\u001f', '\u007f']
  const asciiText = (max) => {
    let s = ''
    const n = r.int(0, max)
    for (let i = 0; i < n; i++) s += r.chance(0.04) ? r.pick(controls) : r.pick(printable)
    return s
  }
  const nearby = (s, alphabet) => {
    // the same string with one place changed, cut or added: ties at the first level
    const at = r.int(0, s.length)
    const kind = r.int(0, 3)
    if (kind === 0) return s.slice(0, at) + r.pick(alphabet) + s.slice(at + 1)
    if (kind === 1) return s.slice(0, at)
    if (kind === 2) return s + r.pick(alphabet)
    return Array.from(s, (c) => (r.chance(0.3) ? (c === c.toLowerCase() ? c.toUpperCase() : c.toLowerCase()) : c)).join('')
  }
  for (let i = 0; i < 420; i++) {
    const a = asciiText(8)
    add(a, r.chance(0.5) ? asciiText(8) : nearby(a, printable))
  }
  // The same change, drawn from the second generator.
  const nearbyOf = (s) => {
    const at = rr.int(0, s.length)
    const kind = rr.int(0, 3)
    if (kind === 0) return s.slice(0, at) + rr.pick(printable) + s.slice(at + 1)
    if (kind === 1) return s.slice(0, at)
    if (kind === 2) return s + rr.pick(printable)
    return Array.from(s, (c) => (rr.chance(0.3) ? (c === c.toLowerCase() ? c.toUpperCase() : c.toLowerCase()) : c)).join('')
  }
  // What the model sorts: day keys, timestamps, record keys.
  const stamp = () => {
    const d = `2026-${String(r.int(1, 12)).padStart(2, '0')}-${String(r.int(1, 28)).padStart(2, '0')}`
    const kind = r.int(0, 4)
    if (kind === 0) return d
    const t = `${d}T${String(r.int(0, 23)).padStart(2, '0')}:${String(r.int(0, 59)).padStart(2, '0')}:${String(r.int(0, 59)).padStart(2, '0')}`
    if (kind === 1) return `${t}.${String(r.int(0, 999)).padStart(3, '0')}Z`
    if (kind === 2) return `${t}Z`
    if (kind === 3) return `${t}+0${r.int(0, 9)}:00`
    return `${r.pick(['morning', 'evening', 'mood-sample', 'a', 'x'])}-${d}-${r.int(1, 12)}`
  }
  for (let i = 0; i < 160; i++) add(stamp(), stamp())
  const rkey = () => Array.from({ length: 13 }, () => r.pick('234567abcdefghijklmnopqrstuvwxyz'.split(''))).join('')
  for (let i = 0; i < 60; i++) add(rkey(), rkey())

  // Latin names with accents: every accent here decomposes to an ASCII
  // letter and marks of U+0300 to U+036F, or is one of ø ł đ ħ æ œ ß.
  const letters = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('')
  const accented = 'áàâäãåāăąçćčďéèêëēėęěğíìîïīńñňóòôöõőřśšşťúùûüūůűýÿžźżÁÀÂÄÃÅÇĆČÉÈÊËĚÍÎÏÑÓÔÖÕŘŚŠÚÛÜŮÝŽøØłŁđĐħĦæÆœŒß'.split('')
  const marks = ['\u0301', '\u0300', '\u0302', '\u0308', '\u0303', '\u030a', '\u030c', '\u0327', '\u0328', '\u0304', '\u0306', '\u0307', '\u030b', '\u0323', '\u0338', '\u0335']
  const name = (max) => {
    let s = ''
    const n = r.int(1, max)
    for (let i = 0; i < n; i++) {
      const kind = r.int(0, 9)
      if (kind < 6) s += r.pick(letters)
      else if (kind < 8) s += r.pick(accented)
      else if (kind === 8) s += r.pick(letters) + r.pick(marks) + (r.chance(0.2) ? r.pick(marks) : '')
      else s += r.pick([' ', '-', "'", '.'])
    }
    return s
  }
  const nameAlphabet = [...letters, ...accented]
  for (let i = 0; i < 420; i++) {
    const a = name(7)
    const kind = r.int(0, 3)
    add(a, kind === 0 ? name(7) : kind === 1 ? nearby(a, nameAlphabet) : kind === 2 ? a.normalize('NFD') : a.normalize('NFD').replace(/[\u0300-\u036f]/g, ''))
  }

  // A name behind an emoji or a symbol sorts before every digit and letter.
  // (Not ™ or №: ICU reads those as the letters TM and No, which
  // jsLocaleCompare does not promise.)
  const marksOfInterest = ['🏃', '😀', '🧘', '📚', '💧', '🌱', '★', '→', '✓', '♥', '§', '©', '🇬🇧', '🏳️‍🌈', '👍🏿']
  const plain = () => r.pick(letters.concat('0123456789'.split(''))) + asciiText(4).replace(/[^ -~]/g, '')
  for (let i = 0; i < 100; i++) {
    const mark = r.pick(marksOfInterest)
    if (r.chance(0.5)) add(`${mark} ${plain()}`, plain())
    else add(`${mark} ${plain()}`, `${mark} ${plain()}`)
  }

  // Whole orders, so every pair of single characters is checked and not only
  // the pairs the generator happened to draw: each list sorted by
  // localeCompare, the strings that compare equal grouped together.
  const ordered = (list) => {
    const sorted = [...list].sort((a, b) => a.localeCompare(b) || (a < b ? -1 : a > b ? 1 : 0))
    const groups = []
    for (const s of sorted) {
      const group = groups[groups.length - 1]
      if (group && group[0].localeCompare(s) === 0) group.push(s)
      else groups.push([s])
    }
    return groups
  }
  const isAccent = (c) => c >= '\u0300' && c <= '\u036f'
  const latin = [...letters, 'ø', 'Ø', 'ł', 'Ł', 'đ', 'Đ', 'ħ', 'Ħ', 'æ', 'Æ', 'œ', 'Œ', 'ß', 'ẞ']
  for (const [from, to] of [[0xc0, 0x17f], [0x1cd, 0x1dc], [0x1e00, 0x1ef9]]) {
    for (let cp = from; cp <= to; cp++) {
      const c = String.fromCodePoint(cp)
      const [base, ...rest] = c.normalize('NFD')
      if (rest.length && /^[a-zA-Z]$/.test(base) && rest.every(isAccent)) latin.push(c)
    }
  }
  // The Latin letters that are not a plain letter with accents: every such
  // letter of six blocks, and the capital or small form of each. ICU gives
  // each a place between two letters of the alphabet (ı, ŋ, ə, the ʻokina),
  // or reads it as other letters (ð as d, ĳ as ij, ʰ as h).
  const LATIN_BLOCKS = [[0xa0, 0xff], [0x100, 0x17f], [0x180, 0x24f], [0x250, 0x2af], [0x2b0, 0x2ff], [0x1e00, 0x1eff]]
  const oneCodePoint = (s) => Array.from(s).length === 1
  const otherLetters = new Set()
  for (const [from, to] of LATIN_BLOCKS) {
    for (let cp = from; cp <= to; cp++) {
      const c = String.fromCodePoint(cp)
      if (/\p{L}/u.test(c) && c.normalize('NFD') === c) otherLetters.add(c)
    }
  }
  for (const c of [...otherLetters]) {
    for (const partner of [c.toUpperCase(), c.toLowerCase()]) {
      if (partner !== c && oneCodePoint(partner) && partner.normalize('NFD') === partner && /\p{Script=Latin}/u.test(partner)) otherLetters.add(partner)
    }
  }
  // What a keyboard types in place of ASCII: every assigned character that
  // is not a letter in Latin-1 Supplement, Spacing Modifier Letters and
  // General Punctuation (curly quotes, dashes, the ellipsis, the spaces).
  const SIGN_BLOCKS = [[0xa0, 0xff], [0x2b0, 0x2ff], [0x2000, 0x206f]]
  const signs = []
  for (const [from, to] of SIGN_BLOCKS) {
    for (let cp = from; cp <= to; cp++) {
      const c = String.fromCodePoint(cp)
      if (!/\p{Cn}|\p{L}/u.test(c)) signs.push(c)
    }
  }
  const asciiSigns = printable.filter((c) => !/[a-zA-Z0-9]/.test(c))

  const orders = [
    { name: 'the empty string and every ASCII character', groups: ordered(['', ...Array.from({ length: 128 }, (_, i) => String.fromCharCode(i))]) },
    { name: 'a, and a with each accent of U+0300 to U+036F', groups: ordered(['a', ...Array.from({ length: 112 }, (_, i) => `a${String.fromCharCode(0x300 + i)}`)]) },
    { name: 'the Latin letters, plain and accented', groups: ordered(latin) },
    // U+0363 to U+036F are letters to ICU, not accents: each beside its letter.
    {
      name: 'the combining small letters among their letters',
      groups: ordered(
        Array.from('aeioucdhmrtvx', (letter, i) => {
          const above = String.fromCharCode(0x363 + i)
          return [`q${letter}`, `q${letter.toUpperCase()}`, `q${above}`, `q${letter}\u0301`, `q${above}z`, `q${letter}y`]
        }).flat(),
      ),
    },
    { name: 'line breaks, the space and the underscore', groups: ordered(['\t', '\n', '\u000b', '\u000c', '\r', '\u0085', '\u2028', '\u2029', ' ', '_', 'a\u0085', 'a\u2028b', 'a b']) },
    { name: 'the other Latin letters among a to z', groups: ordered([...letters, ...otherLetters]) },
    { name: 'the signs of Latin-1 Supplement, Spacing Modifier Letters and General Punctuation among the ASCII signs', groups: ordered([...asciiSigns, '0', '1', '2', '3', '4', '9', 'a', 'A', 'z', '\u1680', '\u3000', '..', '...', '!!', '?!', '1\u20442', "''", ...signs]) },
    { name: 'the fullwidth forms among their ASCII characters', groups: ordered([...printable, ...Array.from({ length: 94 }, (_, i) => String.fromCharCode(0xff01 + i))]) },
    // "l·" is ŀ to ICU, but only with the dot right after the l.
    { name: 'l with a middle dot', groups: ordered(['l', 'L', 'l·', 'L·', 'ŀ', 'Ŀ', 'l\u0387', 'l\u0301·', 'ŀ\u0301', 'l·\u0301', 'l\u200d·', 'l ·', 'l-', 'la', 'lz', '·', 'a·', 'col·lecció', 'coŀlecció', 'collecció', 'col-lecció', 'colmena']) },
  ]

  // Names with the other Latin letters and with typed punctuation.
  const others = [...otherLetters]
  const typed = ['’', '‘', '“', '”', '–', '—', '…', '\u00a0', '\u202f', '\u2009', '\u3000', '·', '•', '¿', '¡', '«', '»', '½', '²', '°', '‑', '‐', "'", '"', '-', '.', ' ', '..', '...', '1/2', '1\u20442', '!', '?', '′', '″', '„']
  const digraphs = ['l·', 'L·', 'ss', 'ae', 'oe', 'ij', 'dz', 'ts', 'lj', 'nj', 'll', 'IJ', 'Dz', 'DZ', 'SS', 'AE', 'ʼn']
  const piece = (kind) => {
    if (kind < 5) return rr.pick(letters)
    if (kind < 8) return rr.pick(others)
    if (kind === 8) return rr.pick(accented)
    if (kind === 9) return rr.pick(letters) + rr.pick(marks)
    if (kind === 10) return rr.pick(others) + rr.pick(marks)
    if (kind === 11) return rr.pick(digraphs)
    return rr.pick(typed)
  }
  const made = (max, kinds) => Array.from({ length: rr.int(1, max) }, () => piece(rr.int(0, kinds))).join('')
  const changed = (s, kinds) => {
    const chars = Array.from(s)
    const at = rr.int(0, chars.length)
    const kind = rr.int(0, 5)
    if (kind === 0) return chars.slice(0, at).join('') + piece(rr.int(0, kinds)) + chars.slice(at + 1).join('')
    if (kind === 1) return chars.slice(0, at).join('')
    if (kind === 2) return s + piece(rr.int(0, kinds))
    if (kind === 3) return chars.map((c) => (rr.chance(0.3) ? (c === c.toLowerCase() ? c.toUpperCase() : c.toLowerCase()) : c)).join('')
    if (kind === 4) return s.normalize('NFD')
    return s.normalize('NFKD')
  }
  for (const [a, b] of [
    ['Yıldız', 'Yusuf'], ['Kıvanç', 'Kubra'], ['Guðrún', 'Gunnar'], ['Əli', 'Zaur'], ['Əli', 'Elif'], ['ĳs', 'ik'], ['Ŋaire', 'Nora'], ['Þór', 'Zeynep'], ['ı', 'j'], ['ð', 'e'],
    ['Kaʻahumanu', 'Kahu'], ['Kaʻahumanu', 'Kai'], ['Oʻzbek', 'Oz'], ['O’Brian', "O'Brien"], ['O’Brien', "O'Brien"], ['O’Brien', 'O(Brien'], ['a\u00a0b', 'a b'], ['a\u00a0b', 'a c'],
    ['Wait…', 'Wait...'], ['Wait…', 'Wait.'], ['Mon–Fri', 'Mon-Fri'], ['Mon–Fri', 'Mon,'], ['¿Qué?', 'Que'], ['½ cup', '1/2 cup'], ['Ａ', 'b'], ['Ａ', 'a'], ['ａ', 'A'],
  ]) add(a, b)
  for (let i = 0; i < 420; i++) {
    const a = made(6, 11)
    add(a, rr.chance(0.4) ? made(6, 11) : changed(a, 11))
  }
  for (let i = 0; i < 300; i++) {
    const a = made(6, 12).replace(/[\u0300-\u036f]/g, '')
    add(a, rr.chance(0.4) ? made(6, 12).replace(/[\u0300-\u036f]/g, '') : changed(a, 12))
  }
  // ASCII with one character from outside it: the quick comparison of two
  // ASCII strings has to give way at the right byte.
  const outside = [...others, 'é', 'e\u0301', '\u0301', '\u200d', '\u00a0', 'ａ', 'Ｚ', '１', '！', '\u3000', '’', '—', '…', '·']
  const put = (s) => {
    const at = rr.int(0, s.length)
    return s.slice(0, at) + rr.pick(outside) + s.slice(at)
  }
  const plainText = () => Array.from({ length: rr.int(0, 7) }, () => (rr.chance(0.06) ? rr.pick(controls) : rr.chance(0.6) ? rr.pick(letters) : rr.pick(printable))).join('')
  for (let i = 0; i < 240; i++) {
    const a = plainText()
    const b = rr.chance(0.5) ? plainText() : nearbyOf(a)
    const kind = rr.int(0, 2)
    add(kind === 1 ? a : put(a), kind === 0 ? b : put(b))
  }

  // localeCompare(b, 'en', { sensitivity: 'base' }) (checkinSetup.js#trackerChoices):
  // letters only, 0 where only an accent or a capital differs.
  const baseSign = (a, b) => Math.sign(a.localeCompare(b, 'en', { sensitivity: 'base' }))
  const base = []
  const addBase = (a, b) => base.push({ a, b, c: baseSign(a, b) })
  for (const [a, b] of [
    ['Résumé', 'resume'], ['Run', 'run'], ['Run', 'Rún'], ['run', 'Run 2'], ['a-b', 'ab'], ['a b', 'ab'], ['', ''], ['', 'a'], ['B', 'a'], ['Zoë', 'zoe'], ['Zoë', 'Zof'],
    ['ß', 'SS'], ['æ', 'AE'], ['ø', 'O'], ['ĳ', 'IJ'], ['ð', 'D'], ['ı', 'i'], ['Ｒｕｎ', 'run'], ['Mom’s', "Mom's"], ['a\u0001b', 'AB'], ['Untitled', 'untitled '], ['x10', 'X9'],
  ]) addBase(a, b)
  for (let i = 0; i < 260; i++) {
    const a = plainText()
    addBase(a, rr.chance(0.4) ? plainText() : nearbyOf(a))
  }
  for (let i = 0; i < 260; i++) {
    const a = made(6, 12)
    addBase(a, rr.chance(0.4) ? made(6, 12) : changed(a, 12))
  }

  return {
    about:
      'String#localeCompare with no locale and no options (ICU root collation). pairs: Math.sign(a.localeCompare(b)) for ASCII of every kind, the day keys, timestamps and record keys the model sorts, Latin names with accents, names behind an emoji or a symbol, names with the other Latin letters and with typed punctuation, and ASCII with one character from outside it. orders: whole lists sorted by localeCompare, the strings that compare equal in one group. base: Math.sign(a.localeCompare(b, "en", { sensitivity: "base" })).',
    orders,
    pairs,
    base,
  }
}

/* ---- numbers in words: format.js and toLocaleString ---------------------------- */

const NUMBER_LOCALES = ['en_US', 'en_GB', 'de_DE', 'fr_FR', 'es_ES', 'en_IN', 'sv_SE']

async function formatFixture(load, atClock) {
  const { formatNum, formatCompact, formatReading, pluralize, relativeTime } = await load('src/utils/format.js')
  const r = random(51)
  const finite = AWKWARD_NUMBERS.filter((x) => Number.isFinite(x))
  const numbers = [...AWKWARD_NUMBERS, ...generatedNumbers(52, 300)]
  const cell = (x) => (x == null ? null : bitsOf(x))

  const formatNumRows = [null, ...numbers].map((x) => ({ x: cell(x), s: formatNum(x) }))
  const formatCompactRows = [null, ...numbers].map((x) => ({ x: cell(x), s: formatCompact(x) }))

  const units = ['', 'ml', 'km', 'glasses', 'kg', '%']
  const formatReadingRows = [
    { x: cell(2000), unit: 'ml', s: formatReading(2000, 'ml') },
    { x: null, unit: 'ml', s: formatReading(null, 'ml') },
    { x: null, unit: '', dash: '', s: formatReading(null, '', '') },
    { x: cell(NaN), unit: 'km', s: formatReading(NaN, 'km') },
    { x: cell(0), unit: '', s: formatReading(0, '') },
  ]
  for (const x of generatedNumbers(53, 120)) {
    const unit = r.pick(units)
    if (r.chance(0.2)) formatReadingRows.push({ x: cell(x), unit, dash: '-', s: formatReading(x, unit, '-') })
    else formatReadingRows.push({ x: cell(x), unit, s: formatReading(x, unit) })
  }

  const pluralizeRows = []
  for (const n of [0, 1, 2, 3, -1, 10, 21, 100, 1000, 1000000]) {
    pluralizeRows.push({ n, one: 'chart', many: null, s: pluralize(n, 'chart') })
    pluralizeRows.push({ n, one: 'entry', many: 'entries', s: pluralize(n, 'entry', 'entries') })
    pluralizeRows.push({ n, one: 'day', many: '', s: pluralize(n, 'day', '') })
  }

  // relativeTime at a pinned clock. Only the words that are not localized
  // are kept here ("now", minutes, hours, days, and the two that are not a
  // date); from a week on it is toLocaleDateString, which the date fixtures cover.
  const now = Date.parse('2026-10-18T19:20:00.000Z')
  const relative = []
  const ago = [0, 1, 44, 44.999, 45, 59, 60, 61, 119, 120, 3599, 3600, 3601, 7199, 7200, 86399, 86400, 86401, 172799, 172800, 604799, -1, -3600, -86400 * 30]
  while (ago.length < 200) ago.push(r.chance(0.5) ? r.int(0, 7200) : r.int(0, 604799))
  await atClock(new Date(now), () => {
    for (const seconds of ago) {
      const iso = new Date(now - Math.round(seconds * 1000)).toISOString()
      relative.push({ iso, now, s: relativeTime(iso) })
    }
    for (const iso of [null, '', 'nope', '2026-13-01', '2026-10-18T25:00:00Z', '2026-10-18T19:19:30', '2026-10-18T20:00:00+01:00', '2026-10-18']) {
      relative.push({ iso, now, s: relativeTime(iso) })
    }
  })

  // toLocaleString in other locales: the same two option sets format.js and
  // the social modules use, with the locale named.
  const max3 = []
  const fixed = []
  for (const locale of NUMBER_LOCALES) {
    const tag = locale.replace('_', '-')
    const english = locale === 'en_US'
    const pool = english ? [...AWKWARD_NUMBERS, ...generatedNumbers(54, 200)] : [...finite.filter((_, i) => i % 2 === 0), ...generatedNumbers(54, 40)]
    const rr = random(55)
    for (const x of pool) {
      max3.push({ l: locale, x: bitsOf(x), s: x.toLocaleString(tag, { maximumFractionDigits: 3 }) })
      const d = rr.chance(0.8) ? rr.int(0, 4) : rr.pick([5, 6, 8, 12, 20])
      fixed.push({ l: locale, x: bitsOf(x), d, s: x.toLocaleString(tag, { minimumFractionDigits: d, maximumFractionDigits: d }) })
    }
  }

  return {
    about:
      'format.js in en-US: formatNum(x), formatCompact(x), formatReading(x, unit, dash), pluralize(n, one, many) and relativeTime(iso) at `now`; then, for each locale `l`, max3: x.toLocaleString(l, { maximumFractionDigits: 3 }) and fixed: x.toLocaleString(l, { minimumFractionDigits: d, maximumFractionDigits: d }). x is a double as 16 hex digits of its bits, null for none.',
    locale: 'en_US',
    formatNum: formatNumRows,
    formatCompact: formatCompactRows,
    formatReading: formatReadingRows,
    pluralize: pluralizeRows,
    relative,
    max3,
    fixed,
  }
}

/* ---- dates, one zone at a time --------------------------------------------------- */

// name → zone, the years its generated instants are drawn from, and how many of each.
const DATE_ZONES = [
  { name: 'london', zone: 'Europe/London', full: true },
  { name: 'los-angeles', zone: 'America/Los_Angeles' },
  { name: 'santiago', zone: 'America/Santiago' }, // the clocks skip midnight
  { name: 'lord-howe', zone: 'Australia/Lord_Howe' }, // a half-hour change, UTC+10:30 and +11
  { name: 'st-johns', zone: 'America/St_Johns' }, // UTC-3:30, changes at 00:01 until 2011
  { name: 'chatham', zone: 'Pacific/Chatham' }, // UTC+12:45 and +13:45
  { name: 'apia', zone: 'Pacific/Apia' }, // skipped 30 December 2011 whole
]

// Each DateTemplate of DateWords.swift, as the options the web passes.
const WORD_TEMPLATES = {
  EEEE: { weekday: 'long' },
  EEEEdMMMM: { weekday: 'long', day: 'numeric', month: 'long' },
  EEEEdMMMMy: { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' },
  dMMMM: { day: 'numeric', month: 'long' },
  MMMM: { month: 'long' },
  MMMd: { month: 'short', day: 'numeric' },
  dMMM: { day: 'numeric', month: 'short' },
  MMMyy: { month: 'short', year: '2-digit' },
  EEEMMMd: { weekday: 'short', month: 'short', day: 'numeric' },
  EEEMMMdy: { weekday: 'short', month: 'short', day: 'numeric', year: 'numeric' },
  MMMdy: { month: 'short', day: 'numeric', year: 'numeric' },
  jmm: { hour: 'numeric', minute: '2-digit' },
}

// Locales whose clock is 24-hour: `hour: 'numeric'` writes 9:05 there, where
// the locale's own pattern would pad the hour (09:05).
const CLOCK_LOCALES = ['en_GB', 'de_DE', 'fr_FR', 'es_ES', 'ja_JP', 'da_DK']

// The years whose changes of offset each file lists (`offsets`), so a test
// can tell a rule that is wrong from a time zone database that is not Node's.
const OFFSETS_FROM = 1971
const OFFSETS_TO = 2038

// Every change of offset between two years, to the millisecond.
function transitions(fromYear, toYear) {
  const out = []
  const end = Date.UTC(toYear, 0, 1)
  let t = Date.UTC(fromYear, 0, 1)
  let offset = new Date(t).getTimezoneOffset()
  for (; t < end; t += 3600000) {
    const next = new Date(t + 3600000).getTimezoneOffset()
    if (next === offset) continue
    let lo = t
    let hi = t + 3600000
    while (hi - lo > 1) {
      const mid = Math.floor((lo + hi) / 2)
      if (new Date(mid).getTimezoneOffset() === offset) lo = mid
      else hi = mid
    }
    out.push({ at: hi, before: -offset * 60000, after: -next * 60000 })
    offset = next
  }
  return out
}

const two = (n) => String(n).padStart(2, '0')
const time = (d) => (Number.isNaN(d.getTime()) ? null : d.getTime())

async function dateFixture(load, { zone, full }, seed) {
  const { dayKey, parseDayKey, weekWindow } = await load('src/utils/dates.js')
  const r = random(seed)
  const scale = full ? 1 : 0.55
  const count = (n) => Math.round(n * scale)

  // The changes this zone's clocks make: the latest ones, the ones 2026 has,
  // and a spread of the older ones.
  const all = transitions(OFFSETS_FROM, OFFSETS_TO)
  const chosen = new Map()
  for (const tr of all) if (new Date(tr.at).getUTCFullYear() === 2026) chosen.set(tr.at, tr)
  for (const tr of all.slice(-4)) chosen.set(tr.at, tr)
  for (const tr of all.slice(0, 2)) chosen.set(tr.at, tr)
  for (let i = 0; i < (full ? 14 : 8) && all.length; i++) {
    const tr = r.pick(all)
    chosen.set(tr.at, tr)
  }
  const changes = [...chosen.values()].sort((a, b) => a.at - b.at)
  const instant = () => (r.chance(0.7) ? Date.UTC(r.int(1975, 2037), 0, 1) + r.int(0, 366 * 86400000) : Date.UTC(r.int(2025, 2027), 0, 1) + r.int(0, 366 * 86400000))
  const nearChange = () => {
    if (!changes.length) return instant()
    const tr = r.pick(changes)
    return tr.at + r.int(-3 * 3600000, 3 * 3600000)
  }

  // new Date(y, m, d, h, mi, s, ms): fields of every size, then wall times in
  // and around each change (the skipped hour, the repeated hour).
  const make = []
  const pushMake = (a) => make.push({ a, t: time(new Date(...a)) })
  for (const a of [
    [2026, 2, 29, 1, 30], [2026, 2, 29, 0, 90], [2026, 9, 25, 1, 30], [2026, 9, 25, 0, 0], [2026, 9, 25, 2, 0], [2026, 0, 32, 12], [2026, 1, 30],
    [2026, 11, 31, 23, 60], [2026, 8, 6], [2026, 0, 1], [2026, 12, 1], [2026, -1, 1], [2026, 0, 0], [2026, 0, -1], [2026, 24, 31, 24], [2026, 1, 29], [2024, 1, 29],
    [2026, 9, 18, 20, 20, 0, 0], [2026, 9, 18, 0, 0, 0, -1], [2026, 9, 18, 23, 59, 59, 1000], [2026, 5, 15, -1], [2026, 5, 15, 48], [2026, 5, 15, 0, -1], [2026, 5, 15, 0, 0, -1],
    [0, 0, 1], [50, 5, 15, 12], [99, 11, 31, 23, 59], [100, 0, 1], [-1, 0, 1], [1900, 0, 1], [1969, 11, 31, 23, 59, 59, 999], [1970, 0, 1], [2038, 0, 19, 3, 14, 8],
    [9999, 11, 31], [1, 0, 1],
  ]) pushMake(a)
  for (let i = 0; i < count(220); i++) {
    const year = r.chance(0.85) ? r.int(1972, 2037) : r.pick([r.int(0, 99), r.int(100, 1800), r.int(1801, 1971), r.int(2038, 2400)])
    const a = [year, r.int(-14, 26), r.int(-40, 70)]
    const extra = r.int(0, 4)
    if (extra >= 1) a.push(r.int(-30, 54))
    if (extra >= 2) a.push(r.int(-90, 150))
    if (extra >= 3) a.push(r.int(-90, 150))
    if (extra >= 4) a.push(r.int(-1500, 2500))
    pushMake(a)
  }
  for (const tr of changes) {
    // Wall times from two hours before the earlier reading of the change to
    // two hours after the later one.
    const low = tr.at + Math.min(tr.before, tr.after) - 2 * 3600000
    const high = tr.at + Math.max(tr.before, tr.after) + 2 * 3600000
    const steps = full ? 14 : 9
    for (let i = 0; i < steps; i++) {
      const wall = new Date(i === 0 ? tr.at + tr.before : i === 1 ? tr.at + tr.after : i === 2 ? tr.at + tr.before - 1 : low + r.int(0, high - low))
      const a = [wall.getUTCFullYear(), wall.getUTCMonth(), wall.getUTCDate(), wall.getUTCHours(), wall.getUTCMinutes()]
      if (r.chance(0.4) || i === 2) a.push(wall.getUTCSeconds(), wall.getUTCMilliseconds())
      pushMake(a)
    }
  }

  // The getters, the day key and toISOString of an instant.
  const parts = []
  const pushParts = (t) => {
    const d = new Date(t)
    parts.push({
      t,
      p: [d.getFullYear(), d.getMonth(), d.getDate(), d.getHours(), d.getMinutes(), d.getSeconds(), d.getMilliseconds(), d.getDay()],
      key: dayKey(d),
      iso: d.toISOString(),
    })
  }
  for (const t of [0, -1, 1, 1792351200000, 1792497600000, 1792497600999, 951782400000, 4102444800000, -2208988800000, 253402300799999]) pushParts(t)
  if (full) for (const t of [-5364662400000, -3852662400000, -62135596800000, -62198755200000, 8.64e15, -8.64e15, 253402300800000, -62167219200001]) pushParts(t)
  for (let i = 0; i < count(150); i++) pushParts(instant())
  for (const tr of changes) for (const t of [tr.at - 1, tr.at, tr.at + r.int(1, 7200000), tr.at - r.int(1, 7200000)]) pushParts(t)

  // setDate, setMonth, setFullYear, setHours(0, 0, 0, 0) and the week's Monday.
  const arith = []
  const ops = {
    days: (d, n) => d.setDate(d.getDate() + n),
    months: (d, n) => d.setMonth(d.getMonth() + n),
    years: (d, n) => d.setFullYear(d.getFullYear() + n),
    startOfDay: (d) => d.setHours(0, 0, 0, 0),
  }
  const pushArith = (t, op, n = 0) => {
    if (op === 'startOfWeek') {
      arith.push({ t, op, n, r: weekWindow(new Date(t), new Date(t)).start.getTime() })
      return
    }
    const d = new Date(t)
    ops[op](d, n)
    arith.push({ t, op, n, r: time(d) })
  }
  const jan31 = new Date(2026, 0, 31, 9, 30).getTime()
  const leap = new Date(2024, 1, 29, 12).getTime()
  for (const n of [1, -1, 2, 13, -2, 25]) pushArith(jan31, 'months', n)
  for (const n of [1, -1, 4, -4, 2]) pushArith(leap, 'years', n)
  for (const n of [0, 1, -1, 28, 29, 365, -366, 1000]) pushArith(jan31, 'days', n)
  for (let i = 0; i < count(150); i++) pushArith(r.chance(0.6) ? instant() : nearChange(), 'days', r.chance(0.6) ? r.int(-10, 10) : r.int(-800, 800))
  for (let i = 0; i < count(70); i++) pushArith(r.chance(0.7) ? instant() : nearChange(), 'months', r.int(-40, 40))
  // Before 1970 only in the full zone: the tz database still revises other zones' early years.
  for (let i = 0; i < count(50); i++) pushArith(r.chance(0.7) ? instant() : nearChange(), 'years', full ? r.int(-60, 20) : r.int(-4, 20))
  for (let i = 0; i < count(70); i++) pushArith(r.chance(0.4) ? instant() : nearChange(), 'startOfDay')
  for (let i = 0; i < count(70); i++) pushArith(r.chance(0.4) ? instant() : nearChange() + r.int(-4, 4) * 86400000, 'startOfWeek')
  for (const tr of changes) {
    // the same wall time the day before, on to the day of the change and past it
    const wall = tr.at + Math.min(tr.before, tr.after) + r.int(0, Math.abs(tr.after - tr.before))
    const dayBefore = new Date(wall - 86400000)
    const from = new Date(dayBefore.getUTCFullYear(), dayBefore.getUTCMonth(), dayBefore.getUTCDate(), dayBefore.getUTCHours(), dayBefore.getUTCMinutes()).getTime()
    pushArith(from, 'days', 1)
    pushArith(from, 'days', 2)
    pushArith(tr.at + 3600000, 'startOfDay')
    pushArith(tr.at + 86400000, 'startOfWeek')
  }

  // dates.js#parseDayKey and `${key}T${HH}:${MM}:00`.
  const parseLocal = []
  const pushLocal = (key, h = 0, mi = 0) => {
    const d = h === 0 && mi === 0 ? parseDayKey(key) : new Date(`${key}T${two(h)}:${two(mi)}:00`)
    parseLocal.push({ key, h, mi, t: time(d) })
  }
  for (const key of ['2026-02-31', '2026-13-01', '2026-01-32', '2026-01-00', '2026-00-10', '2026-04-31', '2026-09-19', '2026-10-18', '2026-03-29', '2026-10-25', '2026-09-06', '2024-02-29', '2026-02-29', '2026-02-30', '0050-01-01', '1999-12-31', '2026-1-5', '2026-10-18T', '20261018', '', '2026-10-1x', '9999-12-31', '0000-01-01']) pushLocal(key)
  for (const [h, mi] of [[12, 0], [7, 30], [23, 59], [24, 0], [1, 30], [2, 30], [0, 1]]) for (const key of ['2026-10-18', '2026-03-29', '2026-10-25', '2026-09-06', '2026-02-31']) pushLocal(key, h, mi)
  for (const tr of changes) {
    const wall = new Date(tr.at + Math.min(tr.before, tr.after) + r.int(0, Math.max(1, Math.abs(tr.after - tr.before)) - 1))
    pushLocal(`${wall.getUTCFullYear()}-${two(wall.getUTCMonth() + 1)}-${two(wall.getUTCDate())}`, wall.getUTCHours(), wall.getUTCMinutes())
  }
  for (let i = 0; i < count(40); i++) pushLocal(`${r.int(1972, 2037)}-${two(r.int(1, 12))}-${two(r.int(1, 31))}`, r.chance(0.5) ? 0 : r.int(0, 23), r.chance(0.5) ? 0 : r.int(0, 59))

  // Date.parse of the forms JSDate.parse takes, each a real calendar date
  // (the forms it refuses on purpose are tested by hand), and of text that
  // is no date to V8 either.
  const parse = []
  const pushParse = (s) => {
    const t = Date.parse(s)
    parse.push({ s, t: Number.isNaN(t) ? null : t })
  }
  for (const s of [
    '2026-10-20', '2026-10-20T00:00:00', '2026-10-20T12:00:00.123456Z', '2026-10-20T12:00:00+02:00', '2026-10-20T12:00Z', '2026-10-20T12:00:00.5Z', '2026-10-20T12:00:00z',
    '2026-10-20t12:00:00Z', 'nope', '', '2026-10-20T24:00:00Z', '2026-10-20T24:00', '2026-10-20T24:00:01Z', '2026-10-20T24:01:00Z', '2026-10-20T23:60:00Z', '2026-10-20T23:59:60Z',
    '2026-10-20T12:00:00-00:00', '2026-10-20T12:00:00+23:59', '2026-10-20T12:00:00+24:00', '2026-10-20T12:00:00+12:60', '2026-10-20T12:00:00+02', '2026-10-20T12', '2026-10-20T1:00',
    '2026-10-20T12:00:00.', '2026-10-20T12:00:00.1', '2026-10-20T12:00:00.123456789Z', '2026-10-20T12:00:00,5Z', '2026-10-20T', 'T12:00', '2026-10-20T12:00:00Zjunk',
    '2026-10-20T12:00:00 Z', '2026-10-20T12:00:00+2:00', '2026-10-20T12:00:00+02:0', '2026-10-20T12:0', '2026-10-20T12:00:0', '2026-10-20T12:00:00.5', '2026-13-01', '2026-00-10',
    '2026-01-00', '2026-02-32', '2026-13-01T00:00:00Z', '2026-1-5T00:00:00', '2024-02-29', '2024-02-29T23:59:59.999Z', '0000-01-01', '0099-12-31T00:00:00Z', '9999-12-31T23:59:59.999Z',
    '0050-01-01T00:00:00', '2026-03-29T01:30:00', '2026-10-25T01:30:00', '2026-09-06T00:00:00', '2026-10-18T20:20', '1970-01-01T00:00:00.000Z', '1969-12-31T23:59:59.999Z',
    '2026-10-20T12:00:00.000+01:00', '2026-10-20T12:00:00.9999Z', '2026-10-20T12:00.5Z', '2026-10-20T12:00:00.5+01:00', '２０２６-10-20T12:00:00Z', '2026-10-20T12:00:00ZZ', '2026-10-20T12:00:00+0a:00',
    // 24:00:00 after a T: every digit of a fraction has to be 0.
    '2026-10-20T24:00:00.0001Z', '2026-10-20T24:00:00.0009Z', '2026-10-20T24:00:00.00000000001', '2026-10-20T24:00:00.000Z', '2026-10-20T24:00:00.0000000Z', '2026-10-20T24:00:00.000',
    '2026-10-20T24:00:00.001Z', '2026-10-20T24:00:00.100Z',
    // An offset with no colon (strftime's %z).
    '2026-10-20T12:00:00+0200', '2026-10-20T12:00+0200', '2026-10-20T12:00:00.5-0330', '2026-10-20T12:00:00.123+0000', '2026-10-20T12:00:00-0000', '2026-10-20T12:00:00+2359',
    '2026-10-20T12:00:00+2360', '2026-10-20T12:00:00+0060', '2026-10-20T12:00:00+2400', '2026-10-20T12:00:00+020', '2026-10-20T12:00:00+02000', '2026-10-20T24:00:00+0200',
    '2026-10-20t12:00:00+0200', '2026-10-20T12:00:00+02a0', '2026-10-20T12:00:00+0200Z',
    // A space where the T is (Python's str(datetime), Postgres): local with no offset.
    '2026-10-20 12:00', '2026-10-20 12:00:00', '2026-10-20 12:00:00.123456', '2026-10-20 12:00:00.5', '2026-10-20 12:00:00Z', '2026-10-20 12:00:00z', '2026-10-20 12:00Z',
    '2026-10-20 12:00:00+02:00', '2026-10-20 12:00:00+0200', '2026-10-20 12:00:00+02', '2026-10-20 12:00:00-08', '2026-10-20 12:00:00.123456+00', '2026-10-20 12:00:00.123456+00:00',
    '2026-10-20 12:00+02:00', '2026-10-20 12:00+0200', '2026-10-20 12:00+02', '2026-10-20 24:00:00', '2026-10-20 24:00', '2026-10-20 24:00:00.0001', '2026-10-20 24:00:00.000Z',
    '2026-10-20 24:00:00.001', '2026-10-20 24:00:01', '2026-10-20 24:01:00', '2026-10-20 23:60:00', '2026-10-20 23:59:60', '2026-10-20 12:00:00.', '2026-10-20 12:00.5',
    '2026-10-20 12:00:00,5', '2026-10-20 12:00:00x', '2026-10-20 12:00:00+', '2026-10-20 12:00:00+02:00:00', '2026-10-20 12:00:00+12:60',
    '2026-10-20 12', '2026-13-01 12:00:00', '2026-10-32 12:00:00', '2026-10-00 12:00:00', '2026-00-10 12:00:00', '2026-03-29 01:30:00', '2026-10-25 01:30:00',
    '2026-09-06 00:00:00', '2024-02-29 12:00:00', '0100-01-01 00:00:00', '9999-12-31 23:59:59.999', '2026-10-20 12:00:00ZZ', '2026-10-20 12:00:00+0a', '2026-10-20_12:00:00',
  ]) pushParse(s)
  const daysIn = (y, m) => new Date(Date.UTC(y, m, 0)).getUTCDate()
  for (let i = 0; i < count(170); i++) {
    const y = r.chance(0.9) ? r.int(1972, 2037) : r.int(0, 9999)
    const m = r.int(1, 12)
    let s = `${String(y).padStart(4, '0')}-${two(m)}-${two(r.int(1, daysIn(y, m)))}`
    const form = r.int(0, 9)
    if (form >= 1) {
      s += `${r.chance(0.95) ? 'T' : 't'}${two(r.int(0, 23))}:${two(r.int(0, 59))}`
      if (form >= 3) s += `:${two(r.int(0, 59))}`
      if (form >= 5) s += `.${String(r.int(0, 10 ** r.int(1, 7) - 1)).padStart(r.int(1, 7), '0')}`
      const zone = r.int(0, 3)
      if (zone === 1) s += r.chance(0.9) ? 'Z' : 'z'
      if (zone === 2) s += `${r.pick(['+', '-'])}${two(r.int(0, 14))}:${r.pick(['00', '30', '45', two(r.int(0, 59))])}`
    }
    if (r.chance(0.08)) {
      // Damaged. V8's fallback parser still reads some of these (a trailing
      // space, a slash); JSDate.parse does not, on purpose, so only the ones
      // that are no date to V8 either are kept.
      s = r.pick([`${s} `, ` ${s}x`, s.replace('-', '/'), s.replace(':', '.'), `${s}Z0`, s.slice(0, -1) + ':'])
      if (!Number.isNaN(Date.parse(s))) continue
    }
    pushParse(s)
  }
  for (const tr of changes) {
    const wall = new Date(tr.at + Math.min(tr.before, tr.after) + r.int(0, Math.max(1, Math.abs(tr.after - tr.before)) - 1))
    pushParse(`${wall.toISOString().slice(0, 19)}`)
    pushParse(`${wall.toISOString().slice(0, 16)}`)
  }
  // The two forms other apps' timestamps come in (connection.js#recordLocalDate):
  // a space where the T is, and an offset with no colon. Their own generator,
  // so the rows above stay as they were.
  const rp = random(seed + 200)
  for (let i = 0; i < count(170); i++) {
    const spaced = rp.chance(0.6)
    // Before a space V8 reads a year below 100 as a month or as 19xx; JSDate.parse refuses those.
    const y = rp.chance(0.9) ? rp.int(1972, 2037) : rp.int(spaced ? 100 : 0, 9999)
    const m = rp.int(1, 12)
    let s = `${String(y).padStart(4, '0')}-${two(m)}-${two(rp.int(1, daysIn(y, m)))}${spaced ? ' ' : rp.chance(0.95) ? 'T' : 't'}${two(rp.int(0, 23))}:${two(rp.int(0, 59))}`
    const form = rp.int(0, 5)
    if (form >= 1) s += `:${two(rp.int(0, 59))}`
    if (form >= 3) s += `.${String(rp.int(0, 10 ** rp.int(1, 7) - 1)).padStart(rp.int(1, 7), '0')}`
    const zone = rp.int(0, spaced ? 5 : 4)
    const hours = `${rp.pick(['+', '-'])}${two(rp.int(0, 14))}`
    const minutes = rp.pick(['00', '30', '45', two(rp.int(0, 59))])
    if (zone === 1) s += rp.chance(0.9) ? 'Z' : 'z'
    if (zone === 2) s += `${hours}:${minutes}`
    if (zone === 3 || zone === 4) s += `${hours}${minutes}`
    if (zone === 5) s += hours
    if (rp.chance(0.08)) {
      s = rp.pick([`${s}x`, s.replace(':', '.'), `${s}Z0`, `${s.slice(0, -1)}:`, s.replace('-', '/').replace('-', '/') + '/'])
      if (!Number.isNaN(Date.parse(s))) continue
    }
    pushParse(s)
  }
  for (const tr of changes) {
    const wall = new Date(tr.at + Math.min(tr.before, tr.after) + rp.int(0, Math.max(1, Math.abs(tr.after - tr.before)) - 1))
    if (wall.getUTCFullYear() >= 100) pushParse(wall.toISOString().slice(0, 19).replace('T', ' '))
  }

  // toLocaleDateString / toLocaleTimeString in en-US for every template.
  const words = []
  const sample = [1792351200000, 1789828320000, 1798761600000, 1782820800000, 1767225600000]
  while (sample.length < (full ? 14 : 6)) sample.push(Date.UTC(r.int(2024, 2028), 0, 1) + r.int(0, 365 * 86400000))
  for (const t of sample) {
    for (const [template, options] of Object.entries(WORD_TEMPLATES)) {
      const d = new Date(t)
      words.push({ t, template, s: template === 'jmm' ? d.toLocaleTimeString('en-US', options) : d.toLocaleDateString('en-US', options) })
    }
  }
  // The time of day where the clock is 24-hour, at hours on both sides of 10
  // and at midnight: `hour: 'numeric'` is never padded.
  const rw = random(seed + 300)
  const day = new Date(2026, 0, 15).getTime()
  const clockTimes = [day, day + 5 * 60000, day + (8 * 60 + 5) * 60000, day + (9 * 60 + 59) * 60000, day + 10 * 3600000, day + (20 * 60 + 20) * 60000]
  while (clockTimes.length < (full ? 16 : 9)) clockTimes.push(Date.UTC(rw.int(2024, 2028), 0, 1) + rw.int(0, 365 * 86400000))
  for (const l of CLOCK_LOCALES) {
    for (const t of clockTimes) words.push({ t, template: 'jmm', l, s: new Date(t).toLocaleTimeString(l.replace('_', '-'), WORD_TEMPLATES.jmm) })
  }

  return {
    about:
      'JS dates in one zone. tz: the time zone database Node read. offsets: the zone\'s offset from UTC in minutes at `from` (`first`) and after each change until `to`, as [instant, minutes]. make: new Date(...a).getTime(). parts: getFullYear, getMonth, getDate, getHours, getMinutes, getSeconds, getMilliseconds, getDay, dates.js#dayKey and toISOString of t. arith: t after setDate(getDate() + n) | setMonth | setFullYear | setHours(0, 0, 0, 0) | dates.js#weekWindow(t).start. parseLocal: dates.js#parseDayKey(key), or new Date(`${key}T${HH}:${MM}:00`). parse: Date.parse(s). words: toLocaleDateString("en-US", options) for each DateTemplate (jmm: toLocaleTimeString), in the locale `l` where a row names one. Instants are ms since 1970, null for an Invalid Date.',
    zone,
    tz: process.versions.tz,
    offsets: {
      from: Date.UTC(OFFSETS_FROM, 0, 1),
      to: Date.UTC(OFFSETS_TO, 0, 1),
      // 0 - x, not -x: UTC itself would come out as -0, which JSON cannot hold.
      first: 0 - new Date(Date.UTC(OFFSETS_FROM, 0, 1)).getTimezoneOffset(),
      changes: all.map((tr) => [tr.at, 0 + tr.after / 60000]),
    },
    make,
    parts,
    arith,
    parseLocal,
    parse,
    words,
  }
}

/* ---- coercions ---------------------------------------------------------------- */

// What a record may hold where the web's code writes !!v, Number(v) or
// String(v). No object here has its own `toString` or `valueOf`: with one,
// Number and String throw.
const COERCED_VALUES = [
  null, true, false, 0, 1, -1, 5, 42, 1.5, -2.5, 0.1, 1e21, 1e-7, 123456789012345680000, 9007199254740991, 9007199254740992, -9007199254740992,
  '', ' ', '\t\n', 'a', '0', '00', '0.0', 'false', 'null', 'undefined', 'NaN', '[object Object]', '5', '4.2', 'abc', 'é', '​',
  [], [5], ['5'], [null], [[]], [[7]], [1, 2], [true], [false], [' 12 '], ['0x10'], [[['1e3']]], [''], [' '], [[], []], [null, null], [null, 5], [{}], [1.5], [0],
  ['abc'], [1, [2, 3]], [1, null, [2, 3]], [[null]], ['a', ['b', ['c']]], [1e21], [1e-7], [true, false], ['', ''], [[5]], [['5', '6']], [[[]]], [[], 5], [5, []],
  ['Infinity'], ['-0'], [0.5], [-7], [123456789012345680000], [{ a: 1 }, 2], [null, null, null], [[null, null]],
  {}, { a: 1 }, { value: 5 }, { length: 0 }, { 0: 5 }, { a: { b: [] } },
]

// Whole numbers past 2^53 as a record's JSON spells them: JS holds the
// nearest double, the even one from half way.
const BIG_WHOLE_NUMBERS = [
  '9007199254740993', '9007199254740994', '9007199254740995', '9007199254740997', '-9007199254740993', '-9007199254740995', '18014398509481985',
  '18014398509481986', '18014398509481987', '36028797018963969', '36028797018963972', '1152921504606846977', '4611686018427387905', '9223372036854775295',
  '9223372036854775296', '9223372036854775297', '9223372036854775807', '-9223372036854775807', '-9223372036854775808', '1234567890123456789',
  '-1234567890123456789', '999999999999999999', '1000000000000000001',
]

// Strings Number() is asked about: every part of the grammar and what is
// just outside it, the edges of what a double holds, and the spellings
// another reader would take for a number.
const NUMBER_STRINGS = [
  '', ' ', '  ', '\t', '\n', '\t\n\u000b\u000c\r ', ' ', '　', '﻿', '  ', '​', '\u0085', '᠎', '0', '-0', '+0', '00', '000', '007', '-007',
  '0.0', '-0.0', '0.', '.0', '-.0', '0e0', '-0e5', '0e-5', '0.000e-5', '0e99999999999999999999', '-0e-99999999999999999999', '1', '-1', '+1', '42', ' 42 ', '\n42\t',
  ' 42　', '﻿42', '42﻿', '​42', '42​', '\u008542', '᠎42', '4 2', '4\t2', '1.5', '.5', '5.', '-.5', '+.5', '-5.', '.', '+', '-', '+.',
  '-.', 'e', 'E', 'e5', '.e5', '+e5', '1e', '1E', '1e+', '1e-', '1e5', '1E5', '1e+5', '1e-5', '1e05', '1e+05', '1e-05', '1.e5', '.5e1', '5.e-1', '1e1.5', '1e5e5',
  '1ee5', '1e++5', '1e+-5', '1e 5', '1 e5', '--1', '++1', '+-1', '-+1', '1-', '1+', '- 1', '+ 1', '1.2.3', '..5', '5..', '1,5', '1,000', '1_000', '1__0', '_1', '1_',
  '$5', '5%', '5px', '12px', 'abc', 'a1', '1a', '4.2', '0.1', '0.2', '0.3', '0.30000000000000004', '0.1e1', '10e-1', '1e21', '1e-7', '0.0000001', '1e22', '1e23',
  '8.5e22', '9.5e22', '1e308', '1e309', '-1e309', '1e400', '-1e400', '1e-400', '-1e-400', '1e-323', '1e-324', '-1e-324', '1e-325', '4.9e-324', '5e-324', '3e-324',
  '2e-324', '2.5e-324', '2.4e-324', '2.47e-324', '2.48e-324', '2.4703282292062327e-324', '2.4703282292062328e-324', '1.5e-323', '7.4e-324', '7.5e-324',
  '2.2250738585072011e-308', '2.2250738585072012e-308', '2.2250738585072014e-308', '2.225073858507201e-308', '2.2250738585072009e-308', '1.7976931348623157e308',
  '1.7976931348623158e308', '1.7976931348623159e308', '1.797693134862315807e308', '1.797693134862315808e308', '1.8e308', '17976931348623157e292',
  '0.00000000000000000000017976931348623157e330', '9007199254740991', '9007199254740992', '9007199254740993', '9007199254740994', '9007199254740995',
  '9007199254740993.0', '9007199254740993.000000000000000000000000000001', '9007199254740992.999999999999999999999999999999', '9007199254740993e0',
  '900719925474099.3e1', '18014398509481985', '18014398509481986', '18014398509481987', '123456789012345678901234567890', '1.0000000000000001',
  '1.00000000000000011', '1.00000000000000011102230246251565404236316680908203125', '1.00000000000000011102230246251565404236316680908203124',
  '1.00000000000000011102230246251565404236316680908203126', '1.00000000000000033306690738754696212708950042724609375', '0.5', '0.49999999999999994',
  '0.499999999999999944488848768742172978818416595458984375', '0x', '0X', '0x0', '0x00', '0x10', '0X10', '0x1A', '0x1a', '0X1f', '0xFF', '0xff', '0xfF', '0xg',
  '0x1g', '0x1.8', '0x1p3', '0x1e3', '-0x10', '+0x10', '0x-10', '0x 10', ' 0x10 ', '00x10', '0x1fffffffffffff', '0x20000000000000', '0x20000000000001',
  '0x20000000000002', '0x20000000000003', '0x3fffffffffffff', '0x40000000000001', '0x40000000000002', '0x40000000000003', '0x7ffffffffffffc00',
  '0x7ffffffffffffdff', '0x7ffffffffffffe00', '0xffffffffffffffff', '0x10000000000000000', '0b', '0B', '0b0', '0b1', '0b101', '0B11', '0b102', '0b2', '-0b1',
  '0b1.1', '0o', '0O', '0o0', '0o7', '0o17', '0O17', '0o8', '0o18', '-0o7', '010', '08', '0e', '0b1e3', '0o1e3', 'Infinity', '+Infinity', '-Infinity',
  ' Infinity ', 'infinity', 'INFINITY', 'Infinit', 'Infinityx', 'Infinity5', 'InfinityE1', 'Infinity.', '.Infinity', '--Infinity', '+-Infinity', 'Inf', 'inf',
  '-inf', 'INF', '∞', 'NaN', 'nan', '-NaN', 'true', 'false', 'null', 'undefined', '[object Object]', '1 2', '1 2', '١٢٣', '１２３',
  '½', '²', '1́', '−1', '1e−5', '0x١', '1😀', '1\u0000', '\u00001', '1\n\n', '\n\n1', '1\r\n', 'e', 'E5', '+e', '1.e', '1.e+',
  '.e', '5e', '5e.', '5.5.', '5e5.', '5e5.5', '0.1.', '1d5', '1f', '1L', '1n', '0n', '1e5n', '0x10n', '#10', '1/2', '1:2', '(1)', '[1]', '"1"', "'1'",
]

// x = m * 2^e, for a finite x above zero.
function binaryParts(x) {
  view.setFloat64(0, x)
  const bits = view.getBigUint64(0)
  const biased = Number((bits >> 52n) & 0x7ffn)
  const fraction = bits & 0xfffffffffffffn
  return biased === 0 ? [fraction, -1074] : [fraction | (1n << 52n), biased - 1075]
}

// m * 2^e exactly, as a whole number of digits and a power of ten.
function exactDecimal(m, e) {
  if (e >= 0) return [(m << BigInt(e)).toString(), 0]
  return [(m * 5n ** BigInt(-e)).toString(), e]
}

// The same number written out, where that is not too long, or with its exponent.
function spellDecimal(r, digits, exp10) {
  if (exp10 === 0) return digits
  const point = digits.length + exp10
  const long = point > 0 ? `${digits.slice(0, point)}.${digits.slice(point)}` : `0.${'0'.repeat(-point)}${digits}`
  if (long.length <= 120 && r.chance(0.7)) return long
  // Move the point somewhere inside the digits: the same value.
  if (r.chance(0.5)) return `${digits}e${exp10}`
  const cut = r.int(1, digits.length)
  return `${digits.slice(0, cut)}${cut < digits.length ? `.${digits.slice(cut)}` : ''}e${exp10 + digits.length - cut}`
}

// The point half way from x to the next double up, a hair above it and a
// hair below it: where Number() has to round to the even one, up and down.
// `deep` puts the hair past 800 digits, where a reader that stops counting
// digits loses it.
function midpointStrings(r, x, deep) {
  const [m, e] = binaryParts(x)
  const [digits, exp10] = exactDecimal(2n * m + 1n, e - 1)
  const zeros = deep ? Math.max(0, 810 - digits.length) + r.int(0, 40) : r.int(0, 4)
  const above = `${digits}${'0'.repeat(zeros)}${r.int(1, 9)}`
  const below = (BigInt(digits) * 10n ** BigInt(zeros + 1) - BigInt(r.int(1, 9))).toString()
  return [spellDecimal(r, digits, exp10), spellDecimal(r, above, exp10 - zeros - 1), spellDecimal(r, below, exp10 - zeros - 1)]
}

function generatedNumberStrings(seed) {
  const r = random(seed)
  const out = []
  const digitRun = (n) => Array.from({ length: n }, () => r.int(0, 9)).join('')
  const sign = () => r.pick(['', '', '', '-', '+'])
  const anyDouble = () => {
    for (;;) {
      const x = Math.abs(fromBits(r.int(0, 0xffffffff), r.int(0, 0xffffffff)))
      if (Number.isFinite(x) && x > 0) return x
    }
  }
  const everyday = () => (1 + r.next()) * 2 ** r.int(-40, 70)
  const subnormal = () => fromBits(r.int(0, 0xfffff), r.int(0, 0xffffffff)) || 5e-324
  const smallNormal = () => fromBits(r.int(0x00100000, 0x004fffff), r.int(0, 0xffffffff))
  const large = () => fromBits(r.int(0x7fb00000, 0x7fefffff), r.int(0, 0xffffffff))

  // A double as JS writes it reads back as itself, in each way JS writes one.
  for (let i = 0; i < 240; i++) {
    const x = r.pick([anyDouble, everyday, everyday, subnormal, large])() * (r.chance(0.3) ? -1 : 1)
    const kind = i % 4
    if (kind === 0) out.push(String(x))
    else if (kind === 1) out.push(x.toExponential(r.int(0, 20)))
    else if (kind === 2) out.push(x.toPrecision(r.int(1, 21)))
    else out.push(x.toFixed(r.int(0, 20)))
  }

  // Digits as a person or another app writes them.
  for (let i = 0; i < 260; i++) {
    let s = sign() + digitRun(r.int(0, r.pick([3, 8, 25])))
    if (r.chance(0.55)) s += `.${digitRun(r.int(0, r.pick([3, 8, 25])))}`
    if (r.chance(0.4)) s += `${r.pick(['e', 'E'])}${r.pick(['', '', '+', '-'])}${r.int(0, r.pick([9, 40, 400]))}`
    out.push(s)
  }

  // Where a double starts and stops: 1e308 and 1e-324, each way.
  for (let i = 0; i < 120; i++) {
    const digits = `${r.int(1, 9)}${r.chance(0.6) ? `.${digitRun(r.int(1, 18))}` : ''}`
    out.push(`${sign()}${digits}e${r.chance(0.5) ? r.int(300, 312) : -r.int(300, 345)}`)
  }

  // Half way between two doubles, and a hair to each side.
  for (let i = 0; i < 130; i++) out.push(...midpointStrings(r, r.pick([everyday, everyday, everyday, everyday, everyday, anyDouble, subnormal, smallNormal, large])(), false))
  for (const x of [5e-324, 1e-323, 2.225073858507201e-308, 2.2250738585072014e-308, 1.7976931348623155e308, 1.7976931348623157e308, 1, 9007199254740992, 0.1, 1e23]) {
    out.push(...midpointStrings(r, x, false))
  }
  for (let i = 0; i < 10; i++) out.push(...midpointStrings(r, r.pick([everyday, subnormal, smallNormal, anyDouble])(), true))
  // Zero and the smallest double: half way is 2^-1075.
  const [half, halfExp] = exactDecimal(1n, -1075)
  out.push(`${half}e${halfExp}`, `${half}1e${halfExp - 1}`, `${BigInt(half) - 1n}e${halfExp}`, `${half}${'0'.repeat(400)}1e${halfExp - 401}`)

  // Very long runs of digits.
  for (let i = 0; i < 16; i++) {
    const n = r.pick([300, 310, 400, 799, 800, 801, 802, 1000])
    const kind = i % 4
    if (kind === 0) out.push(`${r.int(1, 9)}${digitRun(n)}`)
    else if (kind === 1) out.push(`0.${'0'.repeat(r.int(0, 330))}${digitRun(n)}`)
    else if (kind === 2) out.push(`${r.int(1, 9)}${digitRun(n)}e-${n + r.int(-20, 340)}`)
    else out.push(`${'0'.repeat(n)}${digitRun(20)}.${'0'.repeat(n)}${r.int(1, 9)}`)
  }

  // 0x, 0o and 0b: short, around 2^53 where the whole number is rounded,
  // and around 2^1024.
  const RADIX = [['0x', '0123456789abcdefABCDEF', 16], ['0X', '0123456789abcdef', 16], ['0o', '01234567', 8], ['0O', '01234567', 8], ['0b', '01', 2], ['0B', '01', 2]]
  for (let i = 0; i < 150; i++) {
    const [prefix, alphabet, base] = r.pick(RADIX)
    const kind = i % 5
    let body
    if (kind < 2) {
      body = Array.from({ length: r.int(1, 14) }, () => r.pick([...alphabet])).join('')
    } else if (kind === 2) {
      // 54 to 70 bits: past what a double holds whole
      const n = (1n << BigInt(r.int(53, 69))) + BigInt(r.int(0, 0xffffffff)) * BigInt(r.int(1, 0xffffffff)) + BigInt(r.int(0, 7))
      body = n.toString(base)
    } else if (kind === 3) {
      // exactly half way between two doubles, then one more and one less
      const [m, e] = binaryParts(2 ** r.int(53, 80) * (1 + r.next()))
      body = (((2n * m + 1n) << BigInt(e - 1)) + BigInt(r.pick([0, 0, 1, -1]))).toString(base)
    } else {
      body = ((1n << BigInt(r.int(1010, 1030))) - (r.chance(0.5) ? 1n << BigInt(r.int(900, 975)) : 0n)).toString(base)
    }
    if (r.chance(0.12)) body += r.pick(['g', '8', '2', '.', ' ', 'p3', '_', 'x'])
    out.push(prefix + (r.chance(0.2) ? '0'.repeat(r.int(1, 4)) : '') + body)
  }

  // A good spelling with one thing wrong, or with space around it.
  const good = out.filter((s) => s.length <= 40)
  const ODD = ['x', 'e', 'E', '.', '+', '-', ' ', '_', ',', '0', 'I', 'n', 'p', ' ', '​', '́']
  for (let i = 0; i < 260; i++) {
    let s = r.pick(good)
    const kind = i % 4
    if (kind === 0) {
      const at = r.int(0, s.length)
      s = s.slice(0, at) + r.pick(ODD) + s.slice(at)
    } else if (kind === 1 && s.length > 1) {
      const at = r.int(0, s.length - 1)
      s = s.slice(0, at) + s.slice(at + 1)
    } else if (kind === 2) {
      const pad = () => Array.from({ length: r.int(0, 3) }, () => (r.chance(0.85) ? r.pick(SPACES) : r.pick(NOT_SPACES))).join('')
      s = pad() + s + pad()
    } else {
      s = r.chance(0.5) ? s.toUpperCase() : s.toLowerCase()
    }
    out.push(s)
  }
  return out
}

function coercionFixture() {
  const three = (v) => ({ n: bitsOf(Number(v)), s: String(v), t: !!v })
  const strings = [...new Set([...NUMBER_STRINGS, ...generatedNumberStrings(81)])]
  return {
    about:
      'What JS makes of a value: n is Number(v) (a double as 16 hex digits of its bits), s is String(v), t is !!v. undefined: of undefined, a key a record does not have. values: of v, any JSON. numbers: of the double x (16 hex digits), which may be NaN, an infinity or -0. wholes: of JSON.parse(i), i a whole number past 2^53 in decimal digits. strings: n and t of the string v (its s is itself).',
    undefined: three(undefined),
    values: COERCED_VALUES.map((v) => ({ v, ...three(v) })),
    numbers: [...AWKWARD_NUMBERS, ...generatedNumbers(82, 210)].map((x) => ({ x: bitsOf(x), ...three(x) })),
    wholes: BIG_WHOLE_NUMBERS.map((i) => ({ i, ...three(JSON.parse(i)) })),
    strings: strings.map((v) => ({ v, n: bitsOf(Number(v)), t: !!v })),
  }
}

/* ---- registration ------------------------------------------------------------------ */

export default function register({ fixture, load, atClock, LONDON }) {
  fixture('js-core-number', () => numberFixture(), { zone: LONDON, depth: 2 })
  fixture('js-core-coercion', () => coercionFixture(), { zone: LONDON, depth: 2 })
  fixture('js-core-text', () => textFixture(load), { zone: LONDON, depth: 2 })
  fixture('js-core-url', () => urlFixture(load), { zone: LONDON, depth: 2 })
  fixture('js-core-collation', () => collationFixture(), { zone: LONDON, depth: 3 })
  fixture('js-core-format', () => formatFixture(load, atClock), { zone: LONDON, depth: 2 })
  DATE_ZONES.forEach((entry, index) => {
    fixture(`js-core-date-${entry.name}`, () => dateFixture(load, entry, 61 + index), { zone: entry.zone, depth: 2 })
  })
}
