// Reading a workout file (pure, D-28 decision 4, P8.6): the GPX and FIT
// readers and a workout's figures, split from ./route.js so only the import
// loads them (its Web Worker, services/routeParse.worker.js, and that
// worker's fallback on the page, services/routeFiles.js), never the app's
// first chunk.
//
// `parseWorkoutFile` reads a GPX file (`parseGpx`, a small tokenizer, no
// DOMParser) or a FIT file (`parseFit`, a minimal decoder) into
// `{ format, name, time, workouts: [track] }`, each track a workout (a GPX
// trk, a FIT session) with its points `{ lat, lon, ele, t, hr, cad, dist,
// seg }` (t in ms; any may be null) and, for FIT, the session's own totals.
// `summarise` gives a workout's figures in base units (metres, seconds),
// `sourceIdOf` its source id (route.js#importRkey keys it), and
// `previewWorkouts` all of it at once without the points, with the route
// route.js#storedRoute gives, which is what the worker hands back to the
// page. workout.js#importFields maps a summary onto a tracker's columns.
// The full track (every point, its times, heart rate and elevation) lives
// only in memory while a file is read: never in a record, the outbox, the
// snapshot, storage, a URL or a post.
//
// Pure (architecture rule 10): no DOM, state, storage or clock. It imports
// only ./route.js (the geometry, the stored route and the import's key).
// Frozen after P8.6's core with route.js. scripts/check-routes.mjs asserts it.

import { hash32, haversine, importRkey, inTimeOrder, positions, storedRoute } from './route.js'

const isObj = (x) => !!x && typeof x === 'object' && !Array.isArray(x)
const isNum = (n) => typeof n === 'number' && Number.isFinite(n)
const validPos = (lat, lon) => isNum(lat) && isNum(lon) && Math.abs(lat) <= 90 && Math.abs(lon) <= 180
// A position a device recorded: exactly lat 0, lon 0 is a placeholder (a
// GPX writer's "no fix yet", a FIT record zeroed), never a place.
const realPos = (lat, lon) => validPos(lat, lon) && !(lat === 0 && lon === 0)

// ---- reading a file ------------------------------------------------------------------------

/** Why a file couldn't be read: its code's words (fileProblemLine names the file). */
export const FILE_PROBLEMS = Object.freeze({
  unknown: 'it isn’t a GPX or FIT file',
  damaged: 'it’s damaged or incomplete',
  empty: 'it holds no workouts',
  // Never thrown by a reader: services/routeFiles.js refuses a file over its
  // MAIN_THREAD_MAX_BYTES where there is no worker to read it off the page.
  'too-big': 'it’s too big to read in this browser',
})

// A code is one of FILE_PROBLEMS' own keys, never an inherited name
// ("constructor", "__proto__"): the word tables here are read by own key only.
const hasOwn = (table, key) => Object.prototype.hasOwnProperty.call(table, key)
export const isFileProblem = (code) => typeof code === 'string' && hasOwn(FILE_PROBLEMS, code)

function fileError(code) {
  const known = isFileProblem(code)
  const e = new Error(known ? FILE_PROBLEMS[code] : FILE_PROBLEMS.unknown)
  e.code = known ? code : 'unknown'
  return e
}

/** The line that says a file couldn't be read, naming it: "Couldn’t read morning.fit: it’s damaged or incomplete." */
export function fileProblemLine(name, code) {
  const why = isFileProblem(code) ? FILE_PROBLEMS[code] : FILE_PROBLEMS.unknown
  const who = String(name || '').trim() || 'this file'
  return `Couldn’t read ${who}: ${why}.`
}

const iso = (ms) => (isNum(ms) ? new Date(ms).toISOString() : null)

// The earliest and latest time (ms) among points, [null, null] for none.
function timeSpan(points) {
  let first = null
  let last = null
  for (const p of points) {
    if (!isNum(p?.t)) continue
    if (first == null || p.t < first) first = p.t
    if (last == null || p.t > last) last = p.t
  }
  return [first, last]
}

const ENTITIES = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'" }
function decodeEntities(s) {
  if (s.indexOf('&') < 0) return s
  return s.replace(/&(#x[0-9a-f]+|#\d+|[a-z]+);/gi, (m, e) => {
    if (e[0] === '#') {
      const n = e[1] === 'x' || e[1] === 'X' ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10)
      return Number.isFinite(n) && n > 0 && n <= 0x10ffff ? String.fromCodePoint(n) : m
    }
    const name = e.toLowerCase()
    return hasOwn(ENTITIES, name) ? ENTITIES[name] : m
  })
}

const ATTR_RES = new Map()
const attrOf = (attrs, name) => {
  let re = ATTR_RES.get(name)
  if (!re) ATTR_RES.set(name, (re = new RegExp(`(?:^|\\s)${name}\\s*=\\s*(?:"([^"]*)"|'([^']*)')`)))
  const m = re.exec(attrs)
  return m ? (m[1] ?? m[2]) : null
}

const numOf = (s) => {
  if (s == null) return null
  const t = String(s).trim()
  if (!t) return null
  const n = Number(t)
  return Number.isFinite(n) ? n : null
}

const timeOf = (s) => {
  const t = String(s ?? '').trim()
  if (!t) return null
  const ms = Date.parse(t)
  return Number.isFinite(ms) ? ms : null
}

function emptyPoint(lat, lon, seg) {
  return { lat, lon, ele: null, t: null, hr: null, cad: null, dist: null, seg }
}

// ---- the GPX tokenizer ----------------------------------------------------------------------

// parseGpx's tokenizer: a scanner that finds, left to right, the matches
// this expression finds run with its g flag (parseGpx once ran it so):
//   /<!\[CDATA\[([\s\S]*?)\]\]>|<!--[\s\S]*?-->|<\?[\s\S]*?\?>|<![^>]*>|<(\/?)([A-Za-z_][\w.:-]*)((?:[^>"']|"[^"]*"|'[^']*')*?)(\/?)>/g
// Each match is shaped as RegExp#exec's: m[1] to m[5] its groups (undefined
// for one that took no part), m.index its start and m.end its end (the
// expression's lastIndex), counted in UTF-16 code units as the expression
// counts. At each `<`, in this order: a CDATA section to the first `]]>`, a
// comment to the first `-->`, a processing instruction to the first `?>`,
// `<!` to the first `>` (a declaration, or a CDATA section or comment left
// open), else a tag: an optional `/`, a name (the longest), then its
// attributes up to the first `>` outside quotes, self-closing when `/` is
// just before it. A quote left open, or the end of the text, and the `<`
// matches nothing: it stays text.
//
// The expression tries every such `<` against the rest of the text, so a
// file of them takes time quadratic in its length (Node 22: 300 KB of
// `<a "` in 27 s, a few MB in hours). The scanner reads it in linear time.
// Each terminator's search keeps its last answer, which holds until a `<`
// passes it (the `<`s come in order). An attribute scan from a position
// goes the same way whatever `<` it began at, so the positions a failed
// scan walked are marked and a later scan that reaches one fails there: no
// position is walked by two failed scans, and none inside a match again.
// scripts/check-routes.mjs keeps the expression and checks the two agree,
// match for match. One input differs: where a tag's attributes, closed or
// not, run to millions of characters (Node 22: from about 8 MB outside
// quotes), the expression ran out of backtracking stack and threw a
// RangeError, which the import read as a damaged file; the scanner reads on.

const C_BANG = 33 // !
const C_DQ = 34 // "
const C_SQ = 39 // '
const C_SLASH = 47 // /
const C_GT = 62 // >
const C_QUESTION = 63 // ?
// [A-Za-z_] and [\w.:-] (charCodeAt past the end is NaN: neither).
const isNameStart = (c) => (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c === 95
const isNameChar = (c) => isNameStart(c) || (c >= 48 && c <= 57) || c === 58 || c === 46 || c === 45

function gpxMatch(index, end, g1, g2, g3, g4, g5) {
  const m = [undefined, g1, g2, g3, g4, g5]
  m.index = index
  m.end = end
  return m
}

// `next()` gives the next match in `src`, then null.
function gpxTokenizer(src) {
  const n = src.length
  let pos = 0
  // A terminator's last search: the first `term` at or after `from` (-1:
  // none), which is also the answer from anywhere up to it.
  const cdataEnd = { from: Infinity, at: -1 }
  const commentEnd = { from: Infinity, at: -1 }
  const piEnd = { from: Infinity, at: -1 }
  const declarationEnd = { from: Infinity, at: -1 }
  const find = (term, from, memo) => {
    if (from < memo.from || (memo.at >= 0 && memo.at < from)) {
      memo.from = from
      memo.at = src.indexOf(term, from)
    }
    return memo.at
  }
  // A bit per position an attribute scan walked on its way to failing.
  // deadEnd walks a failed scan again from `from` to `to` (exclusive),
  // marking each position it stops at; the quoted text it skips is not
  // walked (a scan from inside it goes another way).
  let dead = null
  const deadEnd = (from, to) => {
    if (!dead) dead = new Uint32Array((n >>> 5) + 1)
    for (let q = from; q < to; q++) {
      dead[q >>> 5] |= 1 << (q & 31)
      const c = src.charCodeAt(q)
      if (c === C_DQ || c === C_SQ) {
        const close = src.indexOf(c === C_DQ ? '"' : "'", q + 1)
        if (close < 0) break
        q = close
      }
    }
    return null
  }
  const tagAt = (i) => {
    let p = i + 1
    const closing = src.charCodeAt(p) === C_SLASH ? '/' : ''
    if (closing) p++
    if (!isNameStart(src.charCodeAt(p))) return null
    const nameStart = p++
    while (isNameChar(src.charCodeAt(p))) p++
    const name = src.slice(nameStart, p)
    const attrs = p
    for (; p < n; p++) {
      if (dead && dead[p >>> 5] & (1 << (p & 31))) return deadEnd(attrs, p)
      const c = src.charCodeAt(p)
      if (c === C_GT) return gpxMatch(i, p + 1, undefined, closing, name, src.slice(attrs, p), '')
      if (c === C_SLASH && src.charCodeAt(p + 1) === C_GT) return gpxMatch(i, p + 2, undefined, closing, name, src.slice(attrs, p), '/')
      if (c === C_DQ || c === C_SQ) {
        const close = src.indexOf(c === C_DQ ? '"' : "'", p + 1)
        if (close < 0) return deadEnd(attrs, p + 1)
        p = close
      }
    }
    return deadEnd(attrs, n)
  }
  const matchAt = (i) => {
    const c1 = src.charCodeAt(i + 1)
    if (c1 !== C_BANG && c1 !== C_QUESTION) return tagAt(i)
    if (src.startsWith('<![CDATA[', i)) {
      const close = find(']]>', i + 9, cdataEnd)
      if (close >= 0) return gpxMatch(i, close + 3, src.slice(i + 9, close))
    }
    if (src.startsWith('<!--', i)) {
      const close = find('-->', i + 4, commentEnd)
      if (close >= 0) return gpxMatch(i, close + 3)
    }
    if (src.startsWith('<?', i)) {
      const close = find('?>', i + 2, piEnd)
      if (close >= 0) return gpxMatch(i, close + 2)
    }
    if (src.startsWith('<!', i)) {
      const close = find('>', i + 2, declarationEnd)
      return close >= 0 ? gpxMatch(i, close + 1) : null
    }
    return null // `<?` with no `?>` after it: no tag starts with `?` either
  }
  return () => {
    for (let i = src.indexOf('<', pos); i >= 0; i = src.indexOf('<', i + 1)) {
      const m = matchAt(i)
      if (m) {
        pos = m.end
        return m
      }
    }
    pos = n
    return null
  }
}

/**
 * A GPX file's workouts: { format: 'gpx', name, time (ISO: the metadata's,
 * or GPX 1.0's top-level), workouts: [{ sport, sourceSport (the trk's type
 * text), name, startedAt, endedAt, points, totals: null, laps: [] }] }. Each
 * trk is a workout, its trksegs joined (`seg` on each point: a gap between
 * them is a pause); a file with no track but a route (rte) gives its routes,
 * which have no times and so can't be imported as workouts. Reads trkpt and
 * rtept lat and lon, ele, time and the Garmin TrackPointExtension's hr and
 * cad (also plain heartrate, cadence); a point at exactly lat 0, lon 0 is
 * left out (a writer's "no fix yet"), and a workout's points are in time
 * order when every one has a time (inTimeOrder), its start and end the
 * earliest and latest. A small tokenizer, not DOMParser.
 * The names may name a place: show them, never write them. Throws an Error
 * with `code` 'unknown' (not GPX) or 'damaged' (cut short, unclosed).
 */
export function parseGpx(text) {
  const src = String(text ?? '')
  if (!/<(?:[\w.-]+:)?gpx[\s>/]/.test(src)) throw fileError('unknown')
  const next = gpxTokenizer(src)
  const stack = []
  let text_ = ''
  let last = 0
  let fileName = null
  let fileTime = null
  const tracks = []
  const routes = []
  let cur = null
  let pt = null
  let m
  const local = (n) => {
    const i = n.lastIndexOf(':')
    return (i >= 0 ? n.slice(i + 1) : n).toLowerCase()
  }
  const startPoint = (attrs) => {
    const lat = numOf(attrOf(attrs, 'lat'))
    const lon = numOf(attrOf(attrs, 'lon'))
    return emptyPoint(lat, lon, cur ? Math.max(0, cur.seg) : 0)
  }
  const endPoint = () => {
    if (pt && cur && realPos(pt.lat, pt.lon)) cur.points.push(pt)
    pt = null
  }
  while ((m = next())) {
    if (m.index > last) text_ += decodeEntities(src.slice(last, m.index))
    last = m.end
    if (m[1] !== undefined) {
      text_ += m[1]
      continue
    }
    if (m[3] === undefined) continue // a comment, a processing instruction, a doctype
    const closing = m[2] === '/'
    const name = local(m[3])
    const selfClosing = m[5] === '/'
    if (!closing) {
      const parent = stack[stack.length - 1]
      if (name === 'trk' || name === 'rte') {
        cur = { kind: name, name: null, type: null, points: [], seg: name === 'rte' ? 0 : -1 }
      } else if (name === 'trkseg' && cur) cur.seg++
      else if ((name === 'trkpt' && parent === 'trkseg') || (name === 'rtept' && parent === 'rte')) {
        pt = startPoint(m[4])
        if (selfClosing) endPoint()
      }
      if (!selfClosing) stack.push(name)
      else if (name === 'trk' || name === 'rte') {
        cur = null
      }
      text_ = ''
      continue
    }
    if (stack[stack.length - 1] !== name) throw fileError('damaged')
    stack.pop()
    const parent = stack[stack.length - 1]
    const value = text_.trim()
    text_ = ''
    if (pt) {
      if (name === 'ele') pt.ele = numOf(value)
      else if (name === 'time') pt.t = timeOf(value)
      else if (name === 'hr' || name === 'heartrate') pt.hr = numOf(value)
      else if (name === 'cad' || name === 'cadence') pt.cad = numOf(value)
      else if (name === 'trkpt' || name === 'rtept') endPoint()
      continue
    }
    if (name === 'time' && (parent === 'metadata' || parent === 'gpx')) fileTime = timeOf(value) ?? fileTime
    else if (name === 'name' && parent === 'metadata') fileName = value || fileName
    else if (cur && name === 'name' && parent === cur.kind) cur.name = value || null
    else if (cur && name === 'type' && parent === cur.kind) cur.type = value || null
    else if (cur && (name === 'trk' || name === 'rte')) {
      ;(name === 'trk' ? tracks : routes).push(cur)
      cur = null
    }
  }
  if (stack.length) throw fileError('damaged')
  const chosen = tracks.some((t) => t.points.length) ? tracks : routes
  const workouts = chosen
    .filter((t) => t.points.length)
    .map((t) => {
      // In time order (an edited or merged file may hold the segments out of it).
      const points = inTimeOrder(t.points)
      const [first, last] = timeSpan(points)
      const type = t.type && !/^\d+$/.test(t.type) ? t.type : null
      return {
        sport: sportFromFit(type),
        sourceSport: t.type,
        name: t.name,
        startedAt: iso(first),
        endedAt: iso(last),
        points,
        totals: null,
        laps: [],
      }
    })
  return { format: 'gpx', name: fileName, time: iso(fileTime), workouts }
}

// ---- FIT ---------------------------------------------------------------------------------

/** Seconds from the Unix epoch to the FIT epoch (1989-12-31T00:00:00Z). */
export const FIT_EPOCH = 631065600

const SEMI = 180 / 2 ** 31

// FIT base types (the low 5 bits): [size, invalid].
const BASE = {
  0: [1, 0xff], // enum
  1: [1, 0x7f], // sint8
  2: [1, 0xff], // uint8
  3: [2, 0x7fff], // sint16
  4: [2, 0xffff], // uint16
  5: [4, 0x7fffffff], // sint32
  6: [4, 0xffffffff], // uint32
  7: [1, null], // string
  8: [4, null], // float32
  9: [8, null], // float64
  10: [1, 0], // uint8z
  11: [2, 0], // uint16z
  12: [4, 0], // uint32z
  13: [1, 0xff], // byte
  14: [8, null], // sint64
  15: [8, null], // uint64
  16: [8, null], // uint64z
}

const CRC_TABLE = [0x0000, 0xcc01, 0xd801, 0x1400, 0xf001, 0x3c00, 0x2800, 0xe401, 0xa001, 0x6c00, 0x7800, 0xb401, 0x5000, 0x9c01, 0x8801, 0x4400]

function fitCrc(u8, from, to) {
  let crc = 0
  for (let i = from; i < to; i++) {
    const b = u8[i]
    let tmp = CRC_TABLE[crc & 0xf]
    crc = (crc >> 4) & 0x0fff
    crc = crc ^ tmp ^ CRC_TABLE[b & 0xf]
    tmp = CRC_TABLE[crc & 0xf]
    crc = (crc >> 4) & 0x0fff
    crc = crc ^ tmp ^ CRC_TABLE[(b >> 4) & 0xf]
  }
  return crc
}

function toBytes(input) {
  if (input instanceof Uint8Array) return input
  if (input instanceof ArrayBuffer) return new Uint8Array(input)
  if (ArrayBuffer.isView(input)) return new Uint8Array(input.buffer, input.byteOffset, input.byteLength)
  return null
}

function readField(view, u8, p, size, base, little) {
  const spec = BASE[base]
  if (!spec) return null
  const [bs, invalid] = spec
  if (base === 7) {
    let s = ''
    for (let i = 0; i < size && u8[p + i]; i++) s += String.fromCharCode(u8[p + i])
    return s || null
  }
  if (size < bs) return null
  let v
  switch (base) {
    case 0:
    case 2:
    case 10:
    case 13:
      v = view.getUint8(p)
      break
    case 1:
      v = view.getInt8(p)
      break
    case 3:
      v = view.getInt16(p, little)
      break
    case 4:
    case 11:
      v = view.getUint16(p, little)
      break
    case 5:
      v = view.getInt32(p, little)
      break
    case 6:
    case 12:
      v = view.getUint32(p, little)
      break
    case 8:
      v = view.getFloat32(p, little)
      return Number.isFinite(v) ? v : null
    case 9:
      v = view.getFloat64(p, little)
      return Number.isFinite(v) ? v : null
    default:
      return null // 64-bit integers: nothing read here needs them
  }
  return v === invalid ? null : v
}

// A FIT date_time in ms, or null: a value below 0x10000000 is seconds since
// the device powered on (the profile's min), not a date.
const FIT_MIN_DATE = 0x10000000
const fitTime = (s) => (isNum(s) && s >= FIT_MIN_DATE ? (s + FIT_EPOCH) * 1000 : null)
const scaled = (v, scale, offset = 0) => (isNum(v) ? v / scale - offset : null)

/**
 * A FIT file's workouts (a minimal decoder: the header and both CRCs,
 * definition and data messages, little and big endian, compressed timestamp
 * headers, developer fields skipped, chained files read in turn):
 * { format: 'fit', name: null, time (file_id's time_created, ISO), fileId:
 * { type, manufacturer, product, serialNumber, timeCreated }, activity, workouts:
 * [{ sport (sportFromFit), sourceSport (the FIT code), subSport, name: null,
 * startedAt, endedAt, points (its records), totals: { distance, elapsed,
 * timer, moving, ascent, hr, hrMax, cadence, calories }, laps }] }. Each
 * session is a workout (one file may hold several), holding the records in
 * its time, in time order; a file of records with no session is one workout
 * with no totals. Units: distance m (cm in the file), times s (ms), altitude
 * m (raw / 5 - 500), positions degrees (semicircles), invalid sentinels null,
 * and a position of exactly 0, 0 none.
 * Throws an Error with `code` 'unknown' (not FIT) or 'damaged' (a CRC that
 * doesn't match, cut short, a data message with no definition).
 */
export function parseFit(input) {
  const u8 = toBytes(input)
  if (!u8 || u8.length < 12) throw fileError('unknown')
  const view = new DataView(u8.buffer, u8.byteOffset, u8.byteLength)
  const acc = { fileId: null, activity: null, records: [], sessions: [], laps: [] }
  let pos = 0
  let files = 0
  while (pos < u8.length) {
    const hs = u8[pos]
    const isFit = u8.length - pos >= 12 && hs >= 12 && u8[pos + 8] === 0x2e && u8[pos + 9] === 0x46 && u8[pos + 10] === 0x49 && u8[pos + 11] === 0x54
    if (!isFit) {
      if (files) break // trailing bytes after a whole file
      throw fileError('unknown')
    }
    const dataSize = view.getUint32(pos + 4, true)
    const start = pos + hs
    const end = start + dataSize
    if (hs > u8.length - pos || end + 2 > u8.length) throw fileError('damaged')
    if (hs >= 14) {
      const hcrc = view.getUint16(pos + 12, true)
      if (hcrc !== 0 && hcrc !== fitCrc(u8, pos, pos + 12)) throw fileError('damaged')
    }
    if (view.getUint16(end, true) !== fitCrc(u8, pos, end)) throw fileError('damaged')
    readFitMessages(u8, view, start, end, acc)
    pos = end + 2
    files++
  }
  return fitWorkouts(acc)
}

function readFitMessages(u8, view, start, end, acc) {
  const defs = new Array(16)
  let lastTs = null
  let seq = 0
  let p = start
  const need = (n) => {
    if (p + n > end) throw fileError('damaged')
  }
  while (p < end) {
    const h = u8[p++]
    if (!(h & 0x80) && h & 0x40) {
      // A definition message.
      need(5)
      const dev = !!(h & 0x20)
      const local = h & 0x0f
      const little = u8[p + 1] === 0
      const global = view.getUint16(p + 2, little)
      const n = u8[p + 4]
      p += 5
      need(n * 3)
      const fields = []
      let size = 0
      for (let i = 0; i < n; i++) {
        fields.push({ num: u8[p], size: u8[p + 1], base: u8[p + 2] & 0x1f })
        size += u8[p + 1]
        p += 3
      }
      let devSize = 0
      if (dev) {
        need(1)
        const nd = u8[p++]
        need(nd * 3)
        for (let i = 0; i < nd; i++) {
          devSize += u8[p + 1]
          p += 3
        }
      }
      defs[local] = { global, little, fields, size, devSize }
      continue
    }
    const compressed = !!(h & 0x80)
    const local = compressed ? (h >> 5) & 0x03 : h & 0x0f
    const def = defs[local]
    if (!def) throw fileError('damaged')
    need(def.size + def.devSize)
    const msg = {}
    for (const f of def.fields) {
      msg[f.num] = readField(view, u8, p, f.size, f.base, def.little)
      p += f.size
    }
    p += def.devSize
    if (compressed) {
      const offset = h & 0x1f
      if (lastTs != null) {
        const low = lastTs % 32
        let ts = lastTs - low + offset
        if (offset < low) ts += 32
        lastTs = ts
        msg[253] = ts
      }
    } else if (isNum(msg[253])) lastTs = msg[253]
    fitMessage(def.global, msg, acc, seq++)
  }
}

function fitMessage(global, m, acc, seq) {
  if (global === 0) {
    if (!acc.fileId) acc.fileId = { type: m[0] ?? null, manufacturer: m[1] ?? null, product: m[2] ?? null, serialNumber: m[3] ?? null, timeCreated: iso(fitTime(m[4])) }
  } else if (global === 20) {
    const lat = isNum(m[0]) ? m[0] * SEMI : null
    const lon = isNum(m[1]) ? m[1] * SEMI : null
    const hasPos = realPos(lat, lon)
    const cad = isNum(m[4]) ? m[4] + (isNum(m[53]) ? m[53] / 128 : 0) : null
    acc.records.push({
      lat: hasPos ? lat : null,
      lon: hasPos ? lon : null,
      ele: scaled(m[78], 5, 500) ?? scaled(m[2], 5, 500),
      t: fitTime(m[253]),
      hr: isNum(m[3]) && m[3] > 0 ? m[3] : null,
      cad,
      dist: scaled(m[5], 100),
      speed: scaled(m[73], 1000) ?? scaled(m[6], 1000),
      seg: 0,
      seq,
    })
  } else if (global === 19) {
    acc.laps.push({ start: fitTime(m[2]), ts: fitTime(m[253]), elapsed: scaled(m[7], 1000), timer: scaled(m[8], 1000), distance: scaled(m[9], 100), seq })
  } else if (global === 18) {
    acc.sessions.push({
      start: fitTime(m[2]),
      ts: fitTime(m[253]),
      sport: m[5] ?? null,
      subSport: m[6] ?? null,
      elapsed: scaled(m[7], 1000),
      timer: scaled(m[8], 1000),
      moving: scaled(m[59], 1000),
      distance: scaled(m[9], 100),
      calories: m[11] ?? null,
      hr: isNum(m[16]) && m[16] > 0 ? m[16] : null,
      hrMax: isNum(m[17]) && m[17] > 0 ? m[17] : null,
      cadence: isNum(m[18]) ? m[18] + (isNum(m[92]) ? m[92] / 128 : 0) : null,
      ascent: m[22] ?? null,
      seq,
    })
  } else if (global === 34) {
    acc.activity = { timestamp: iso(fitTime(m[253])), timer: scaled(m[0], 1000), sessions: m[1] ?? null }
  }
}

function fitWorkouts(acc) {
  const { fileId, records, sessions, laps } = acc
  const strip = (r) => {
    const { seq: _seq, ...rest } = r
    return rest
  }
  const workouts = []
  const timed = (s) => isNum(s.start) && isNum(s.elapsed)
  let prevSeq = -1
  const sorted = sessions.slice().sort((a, b) => (isNum(a.start) && isNum(b.start) ? a.start - b.start : a.seq - b.seq))
  for (const s of sorted) {
    const endMs = timed(s) ? s.start + s.elapsed * 1000 : s.ts
    const inTime = (r) => isNum(r.t) && r.t >= s.start && r.t <= endMs
    const recs = inTimeOrder(timed(s) ? records.filter(inTime) : records.filter((r) => r.seq > prevSeq && r.seq < s.seq))
    prevSeq = s.seq
    const lapsIn = laps.filter((l) => (timed(s) && isNum(l.start) ? l.start >= s.start && l.start <= endMs : l.seq < s.seq))
    const startMs = isNum(s.start) ? s.start : recs.find((r) => isNum(r.t))?.t ?? null
    const lastT = [...recs].reverse().find((r) => isNum(r.t))?.t ?? null
    workouts.push({
      sport: sportFromFit(s.sport),
      sourceSport: s.sport,
      subSport: s.subSport,
      name: null,
      startedAt: iso(startMs),
      endedAt: iso(isNum(endMs) ? endMs : lastT),
      points: recs.map(strip),
      totals: { distance: s.distance, elapsed: s.elapsed, timer: s.timer, moving: s.moving, ascent: s.ascent, hr: s.hr, hrMax: s.hrMax, cadence: s.cadence, calories: s.calories },
      laps: lapsIn.map(strip),
    })
  }
  if (!sessions.length && records.length) {
    const recs = inTimeOrder(records)
    const [first, last] = timeSpan(recs)
    workouts.push({
      sport: null,
      sourceSport: null,
      subSport: null,
      name: null,
      startedAt: iso(first),
      endedAt: iso(last),
      points: recs.map(strip),
      totals: null,
      laps: laps.map(strip),
    })
  }
  return { format: 'fit', name: null, time: fileId?.timeCreated ?? null, fileId, activity: acc.activity, workouts }
}

/**
 * A workout file's workouts, whichever it is: FIT by its header's ".FIT",
 * else GPX text (UTF-8). `input` is bytes (Uint8Array, ArrayBuffer) or the
 * text. Throws an Error with `code` 'unknown', 'damaged' or 'empty' (a file
 * that reads but holds no workout); fileProblemLine words it.
 */
export function parseWorkoutFile(input) {
  let parsed
  if (typeof input === 'string') parsed = parseGpx(input)
  else {
    const u8 = toBytes(input)
    if (!u8) throw fileError('unknown')
    const fit = u8.length >= 12 && u8[8] === 0x2e && u8[9] === 0x46 && u8[10] === 0x49 && u8[11] === 0x54
    parsed = fit ? parseFit(u8) : parseGpx(new TextDecoder('utf-8').decode(u8))
  }
  if (!parsed.workouts.length) throw fileError('empty')
  return parsed
}

// ---- a workout's figures --------------------------------------------------------------------

const SPORT_CODES = Object.freeze({ 1: 'run', 2: 'ride', 5: 'swim', 11: 'walk', 15: 'row', 17: 'hike' })
const SPORT_NAMES = Object.freeze({
  run: 'run',
  running: 'run',
  trail_run: 'run',
  trail_running: 'run',
  virtual_run: 'run',
  treadmill_running: 'run',
  ride: 'ride',
  cycling: 'ride',
  biking: 'ride',
  road_biking: 'ride',
  mountain_biking: 'ride',
  mountain_bike_ride: 'ride',
  gravel_ride: 'ride',
  e_bike_ride: 'ride',
  virtual_ride: 'ride',
  indoor_cycling: 'ride',
  swim: 'swim',
  swimming: 'swim',
  lap_swimming: 'swim',
  open_water_swimming: 'swim',
  pool_swimming: 'swim',
  walk: 'walk',
  walking: 'walk',
  hike: 'hike',
  hiking: 'hike',
  row: 'row',
  rowing: 'row',
  indoor_rowing: 'row',
})

/**
 * A FIT sport code (or its profile name, or a GPX type's word: "running",
 * Strava's "TrailRun") → the app's sport: 1 running → run, 2 cycling → ride,
 * 5 swimming → swim, 11 walking → walk, 17 hiking → hike, 15 rowing → row;
 * anything else null (generic, training, a sport the app has no words for).
 */
export function sportFromFit(code) {
  if (typeof code === 'number') return hasOwn(SPORT_CODES, code) ? SPORT_CODES[code] : null
  if (typeof code !== 'string') return null
  const word = code
    .trim()
    .replace(/([a-z])([A-Z])/g, '$1_$2')
    .replace(/^E([A-Z])/, 'E_$1')
    .toLowerCase()
    .replace(/[\s-]+/g, '_')
  return hasOwn(SPORT_NAMES, word) ? SPORT_NAMES[word] : null
}

// Cadence a minute in the file → the sport's: a run's, walk's and hike's is
// strides a minute in FIT and Garmin's GPX (per foot), so twice that is steps
// a minute; a ride's rpm and a row's strokes a minute are as they are; a
// swim takes none.
function cadenceFor(raw, sport) {
  if (!(isNum(raw) && raw > 0)) return { cadence: null, cadenceUnit: null }
  if (sport === 'run' || sport === 'walk' || sport === 'hike') return { cadence: raw * 2, cadenceUnit: 'spm' }
  if (sport === 'ride') return { cadence: raw, cadenceUnit: 'rpm' }
  if (sport === 'row') return { cadence: raw, cadenceUnit: 'spm' }
  return { cadence: null, cadenceUnit: null }
}

const mean = (xs) => (xs.length ? xs.reduce((a, b) => a + b, 0) / xs.length : null)

function elevationGain(points, threshold = 2) {
  let ref = null
  let gain = 0
  let n = 0
  for (const p of points) {
    if (!isNum(p?.ele)) continue
    n++
    if (ref == null) {
      ref = p.ele
      continue
    }
    const d = p.ele - ref
    if (d >= threshold) {
      gain += d
      ref = p.ele
    } else if (d <= -threshold) ref = p.ele
  }
  return n >= 2 ? gain : null
}

// Distance within each segment (a gap between segments is not run).
function segmentDistance(points) {
  let d = 0
  let prev = null
  for (const p of points) {
    if (!validPos(p?.lat, p?.lon)) continue
    if (prev && (prev.seg ?? 0) === (p.seg ?? 0)) d += haversine(prev, p)
    prev = p
  }
  return d
}

// Moving seconds from the points' times: every interval within a segment,
// less stretches slower than 0.5 m/s that last over 10 s (a pause).
function movingFromPoints(points) {
  let moving = 0
  let slow = 0
  let prev = null
  let any = false
  for (const p of points) {
    if (!isNum(p?.t)) continue
    if (prev && (prev.seg ?? 0) === (p.seg ?? 0)) {
      const dt = (p.t - prev.t) / 1000
      if (dt > 0) {
        any = true
        const dd = isNum(p.dist) && isNum(prev.dist) ? p.dist - prev.dist : validPos(p.lat, p.lon) && validPos(prev.lat, prev.lon) ? haversine(prev, p) : null
        if (dd != null && dd / dt < 0.5) slow += dt
        else {
          if (slow <= 10) moving += slow
          slow = 0
          moving += dt
        }
      }
    } else {
      if (slow <= 10) moving += slow
      slow = 0
    }
    prev = p
  }
  if (slow <= 10) moving += slow
  return any ? moving : null
}

/**
 * A workout's figures in base units, from a parsed track (one of a parsed
 * file's `workouts`): { sport (the source's, or null), startedAt, endedAt
 * (ISO), distance (metres: the source's total, else its records' distance,
 * else the path within segments), moving (seconds: the timer time, else the
 * times less pauses, under 0.5 m/s for over 10 s), elevation (metres gained,
 * the source's total ascent, else smoothed with a 2 m threshold), hr and
 * hrMax (bpm), cadence and cadenceUnit ('spm' for a run, walk, hike or row,
 * a run's from strides doubled; 'rpm' for a ride; none for a swim, by the
 * source's sport, else `sport`, the tracker's), calories (kcal), points (how
 * many have a position), sportNamed (did the source name a sport at all,
 * known or not: workout.js#importSportLine) }. A figure the source doesn't
 * hold is null; nothing is rounded (workout.js#importFields rounds into the
 * record).
 */
export function summarise(track, { sport = null } = {}) {
  const pts = Array.isArray(track?.points) ? track.points : []
  const tot = isObj(track?.totals) ? track.totals : {}
  const times = []
  for (const p of pts) if (isNum(p?.t)) times.push(p.t)
  const startedAt = track?.startedAt || (times.length ? iso(times[0]) : null)
  const endedAt = track?.endedAt || (times.length ? iso(times[times.length - 1]) : null)
  let recDist = null
  for (const p of pts) if (isNum(p?.dist) && (recDist == null || p.dist > recDist)) recDist = p.dist
  const path = segmentDistance(pts)
  const distance = tot.distance > 0 ? tot.distance : recDist > 0 ? recDist : path > 0 ? path : null
  const fromPoints = movingFromPoints(pts)
  const moving = tot.timer > 0 ? tot.timer : fromPoints > 0 ? fromPoints : null
  const elevation = isNum(tot.ascent) ? tot.ascent : elevationGain(pts)
  const hrs = pts.map((p) => p?.hr).filter((h) => isNum(h) && h > 0)
  const hr = isNum(tot.hr) ? tot.hr : mean(hrs)
  const hrMax = isNum(tot.hrMax) ? tot.hrMax : hrs.length ? hrs.reduce((a, b) => (b > a ? b : a)) : null
  const cads = pts.map((p) => p?.cad).filter((c) => isNum(c) && c > 0)
  const src = track?.sport || null
  const { cadence, cadenceUnit } = cadenceFor(isNum(tot.cadence) && tot.cadence > 0 ? tot.cadence : mean(cads), src || sport || null)
  const calories = isNum(tot.calories) && tot.calories > 0 ? tot.calories : null
  return { sport: src, sportNamed: !!src || sportNamedBy(track?.sourceSport), startedAt, endedAt, distance, moving, elevation, hr, hrMax, cadence, cadenceUnit, calories, points: positions(pts).length }
}

// Did the source name a sport (one the app may have no words for: a FIT
// session's transition or training)? Not FIT's generic (0), nor a GPX type
// that is only a number (an app's own code, meaning unknown).
function sportNamedBy(code) {
  if (typeof code === 'number') return Number.isInteger(code) && code > 0 && code !== 0xff
  return typeof code === 'string' && !!code.trim() && !/^\d+$/.test(code.trim())
}

/** Why a summarised workout can't be imported: 'no-start' (no time to key it by), 'no-figures' (no distance and no time), or null. */
export function importProblem(summary) {
  if (!summary?.startedAt || !Number.isFinite(Date.parse(summary.startedAt))) return 'no-start'
  if (!(summary.distance > 0) && !(summary.moving > 0)) return 'no-figures'
  return null
}

// ---- keying an import -----------------------------------------------------------------------

const hex8 = (n) => n.toString(16).padStart(8, '0')

/**
 * A workout's source id, deterministic and hashed (it never goes in a
 * record; only 10 bits of its hash reach the rkey): FIT from file_id's
 * manufacturer, serial_number and time_created, else the manufacturer and
 * the session's start; GPX from the metadata time and the workout's first
 * point's time and position. 'fit:…' or 'gpx:…'; null when there is nothing
 * to key it by. `workout` defaults to the file's first.
 */
export function sourceIdOf(parsed, workout = parsed?.workouts?.[0]) {
  if (!parsed || !isObj(workout)) return null
  if (parsed.format === 'fit') {
    const f = parsed.fileId || {}
    const parts = f.serialNumber != null && f.timeCreated ? [f.manufacturer ?? '', f.serialNumber, f.timeCreated] : workout.startedAt ? [f.manufacturer ?? '', workout.startedAt] : null
    return parts ? `fit:${hex8(hash32(parts.join('|')))}` : null
  }
  if (parsed.format === 'gpx') {
    const first = (workout.points || []).find((p) => validPos(p?.lat, p?.lon))
    const t = (workout.points || []).find((p) => isNum(p?.t))?.t
    if (!first && !isNum(t)) return null
    const parts = [parsed.time ?? '', isNum(t) ? iso(t) : '', first ? first.lat.toFixed(5) : '', first ? first.lon.toFixed(5) : '']
    return `gpx:${hex8(hash32(parts.join('|')))}`
  }
  return null
}

/**
 * What a sheet (or the Web Worker reading the files) needs of a parsed file,
 * with the points left behind: [{ index, summary, sourceId, rkey, problem,
 * route }], `route` the route storedRoute gives for `routes` (the tracker's
 * setting, workout.js#routesOf; null when off). `sport` is the tracker's
 * (summarise's cadence when the file names none).
 */
export function previewWorkouts(parsed, { sport = null, routes = null } = {}) {
  return (parsed?.workouts || []).map((w, index) => {
    const summary = summarise(w, { sport })
    const sourceId = sourceIdOf(parsed, w)
    const problem = importProblem(summary)
    return {
      index,
      summary,
      sourceId,
      rkey: problem === 'no-start' ? null : importRkey(sourceId, summary.startedAt),
      problem,
      route: routes ? storedRoute(w.points, routes) : null,
    }
  })
}

// ---- a FIT file for tests (TEST ONLY) ---------------------------------------------------------

/**
 * TEST ONLY (scripts/check-routes.mjs and the preview harness's sample
 * files; nothing in the app calls it): a small FIT activity file's bytes
 * from { fileId: { type, manufacturer, product, serialNumber, timeCreated
 * (ISO) }, records: [{ time (ISO), lat, lon, ele, hr, cad, frac, dist (m),
 * speed (m/s) }], laps: [{ start, time, elapsed, timer, distance }],
 * sessions: [{ start, time, sport, elapsed, timer, distance, calories, hr,
 * hrMax, cadence, frac, ascent }], activity: { time, sessions } }. opts:
 * { bigEndian (every definition), compressed (records within 31 s of the
 * last timestamp use a compressed timestamp header), developer (records
 * carry a 2-byte developer field), headerSize (12 or 14), badCrc }.
 */
export function encodeFitForTest(spec = {}, { bigEndian = false, compressed = false, developer = false, headerSize = 14, badCrc = false } = {}) {
  const little = !bigEndian
  const data = []
  const T = { enum: [0x00, 1], u8: [0x02, 1], u16: [0x84, 2], s32: [0x85, 4], u32: [0x86, 4], u32z: [0x8c, 4] }
  const INVALID = { enum: 0xff, u8: 0xff, u16: 0xffff, s32: 0x7fffffff, u32: 0xffffffff, u32z: 0 }
  const putInt = (out, v, size) => {
    const b = new DataView(new ArrayBuffer(size))
    if (size === 1) b.setUint8(0, v & 0xff)
    else if (size === 2) b.setUint16(0, v & 0xffff, little)
    else b.setUint32(0, v >>> 0, little)
    for (let i = 0; i < size; i++) out.push(b.getUint8(i))
  }
  const define = (local, global, fields) => {
    data.push(0x40 | local | (developer && global === 20 ? 0x20 : 0), 0, little ? 0 : 1)
    const g = []
    putInt(g, global, 2)
    data.push(...g, fields.length)
    for (const [num, type] of fields) data.push(num, T[type][1], T[type][0])
    if (developer && global === 20) data.push(1, 0, 2, 0)
  }
  const write = (header, fields, values, global) => {
    data.push(header)
    fields.forEach(([, type], i) => {
      const v = values[i]
      putInt(data, v == null || !Number.isFinite(v) ? INVALID[type] : Math.round(v), T[type][1])
    })
    if (developer && global === 20) data.push(0xab, 0xcd)
  }
  const secs = (s) => (s ? Math.round(Date.parse(s) / 1000) - FIT_EPOCH : null)
  const semi = (d) => (isNum(d) ? Math.round(d / SEMI) : null)
  const alt = (m) => (isNum(m) ? (m + 500) * 5 : null)
  const f = spec.fileId || {}
  const FILE = [[0, 'enum'], [1, 'u16'], [2, 'u16'], [3, 'u32z'], [4, 'u32']]
  define(0, 0, FILE)
  write(0, FILE, [f.type ?? 4, f.manufacturer, f.product, f.serialNumber, secs(f.timeCreated)], 0)
  const REC = [[253, 'u32'], [0, 's32'], [1, 's32'], [2, 'u16'], [3, 'u8'], [4, 'u8'], [53, 'u8'], [5, 'u32'], [6, 'u16']]
  const REC_C = REC.slice(1)
  define(1, 20, REC)
  if (compressed) define(2, 20, REC_C)
  let lastTs = null
  for (const r of spec.records || []) {
    const ts = secs(r.time)
    const vals = [semi(r.lat), semi(r.lon), alt(r.ele), r.hr, r.cad, isNum(r.frac) ? r.frac * 128 : null, isNum(r.dist) ? r.dist * 100 : null, isNum(r.speed) ? r.speed * 1000 : null]
    if (compressed && lastTs != null && ts != null && ts - lastTs >= 0 && ts - lastTs < 32) {
      write(0x80 | (2 << 5) | (ts & 0x1f), REC_C, vals, 20)
    } else write(1, REC, [ts, ...vals], 20)
    if (ts != null) lastTs = ts
  }
  const LAP = [[253, 'u32'], [2, 'u32'], [7, 'u32'], [8, 'u32'], [9, 'u32']]
  if ((spec.laps || []).length) define(4, 19, LAP)
  for (const l of spec.laps || []) write(4, LAP, [secs(l.time), secs(l.start), isNum(l.elapsed) ? l.elapsed * 1000 : null, isNum(l.timer) ? l.timer * 1000 : null, isNum(l.distance) ? l.distance * 100 : null], 19)
  const SES = [[253, 'u32'], [2, 'u32'], [5, 'enum'], [7, 'u32'], [8, 'u32'], [9, 'u32'], [11, 'u16'], [16, 'u8'], [17, 'u8'], [18, 'u8'], [92, 'u8'], [22, 'u16']]
  if ((spec.sessions || []).length) define(5, 18, SES)
  for (const s of spec.sessions || []) {
    write(5, SES, [secs(s.time), secs(s.start), s.sport, isNum(s.elapsed) ? s.elapsed * 1000 : null, isNum(s.timer) ? s.timer * 1000 : null, isNum(s.distance) ? s.distance * 100 : null, s.calories, s.hr, s.hrMax, s.cadence, isNum(s.frac) ? s.frac * 128 : null, s.ascent], 18)
  }
  const ACT = [[253, 'u32'], [1, 'u16']]
  if (spec.activity) {
    define(6, 34, ACT)
    write(6, ACT, [secs(spec.activity.time), spec.activity.sessions], 34)
  }
  const hs = headerSize === 12 ? 12 : 14
  const out = new Uint8Array(hs + data.length + 2)
  const view = new DataView(out.buffer)
  out[0] = hs
  out[1] = 0x20
  view.setUint16(2, 2132, true)
  view.setUint32(4, data.length, true)
  out.set([0x2e, 0x46, 0x49, 0x54], 8)
  if (hs === 14) view.setUint16(12, fitCrc(out, 0, 12), true)
  out.set(data, hs)
  view.setUint16(hs + data.length, fitCrc(out, 0, hs + data.length) ^ (badCrc ? 0x5a5a : 0), true)
  return out
}

// ---- the GPX tokenizer's matches for tests (TEST ONLY) -----------------------------------------

/**
 * TEST ONLY (scripts/check-routes.mjs; nothing in the app calls it): every
 * match parseGpx's tokenizer finds in `text`, in order, each [index, end,
 * group 1, …, group 5] as the expression in the tokenizer's comment gives
 * them (undefined for a group that took no part).
 */
export function gpxTokensForTest(text) {
  const next = gpxTokenizer(String(text ?? ''))
  const out = []
  for (let m = next(); m; m = next()) out.push([m.index, m.end, m[1], m[2], m[3], m[4], m[5]])
  return out
}
