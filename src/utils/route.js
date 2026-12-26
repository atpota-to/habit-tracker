// Routes (pure, D-28, P8.6): a workout's route, and what its GPX and FIT
// import shares with the app (the readers are ./routeParse.js).
//
// ROUTES ARE OFF UNLESS TURNED ON. A workout tracker (a dataset with
// entryMode 'workout', utils/workout.js) keeps no route until its owner turns
// routes on (`routes: { visibility }` on the record, workout.js#routesOf);
// then each workout written from then on keeps one:
//
//   public    in the public entry (`route`, the entry lexicon's #route), its
//             first and last ROUTE_TRIM_METRES cut off along the path before
//             it is written: on the firehose for good once written.
//   private   in the row's private part (`…entryPart` in the owner's personal
//             space, P8.3), whole. fieldPrivacy.js routes it there.
//
// A ROUTE IS A SIMPLIFIED LINE, NEVER THE FULL TRACK: `{ polyline, trimmed? }`
// and nothing else (Google's encoded polyline at precision 5, latitude before
// longitude, at most ROUTE_MAX_POINTS points; `trimmed` the metres cut from
// each end, on a public route). `storedRoute` is the ONLY producer of a
// route a caller writes: it trims along the ORIGINAL full path first, then
// simplifies, then encodes, and checks the decoded ends against the cut. The
// full track (every point, its times, heart rate and elevation) lives only in
// memory while a file is read: never in a record, the outbox, the snapshot,
// storage, a URL or a post. `isRouteShape` refuses a route carrying anything
// but its two keys.
//
// THE TRIM is measured ALONG THE PATH (the decided rule, D-28), on a path
// filtered of GPS wander (a point counts only once it is ROUTE_JITTER_METRES
// from the last one counted, from each end in turn), which only ever cuts
// more than the raw path would. Then the cut goes on from each end until the
// line is also clear of a ROUTE_TRIM_METRES circle round the original start
// and end (`clearOfEnds`): a watch left at the door while it finds its
// satellites wanders tens of metres there, and along the path that wander
// counts as distance, so the along-path cut alone could stop near the door.
// And no single point stands for the door: a track's first or last fix can
// be a bad one (a stale last-known position, a phone's network fix before
// the GPS locked, a placeholder at lat 0, lon 0), so the trim runs from the
// ends left once those are dropped (`despike`), the circle test is against
// every point recorded in the first and last ROUTE_END_POINTS and
// ROUTE_END_SECONDS (`endMarks`), and the points are read in time order
// (`inTimeOrder`: a file's segments out of order put the door mid-file).
// All of it only ever cuts more. None of it hides a loop that passes the
// door again mid-way: that pass still shows (an open question for the owner).
//
// IMPORT. The readers live in ./routeParse.js (`parseWorkoutFile`, `parseGpx`,
// `parseFit`, `summarise`, `sourceIdOf`, `previewWorkouts`, the file's
// problems), which only the import's worker and its fallback load, so the
// app's first chunk never carries them. What an import shares with the
// rest of the app stays here: `importRkey` (a workout's deterministic rkey,
// a valid TID from its start and its source, so importing it again upserts
// the same record), `importTimes`, `sameWorkout` and `sameDistance` (another
// source of one workout), `hash32` and the geometry above.
//
// Pure (architecture rule 10): no DOM, state, storage or clock (`now` is a
// parameter). It imports only ./tid.js, so api/og.js can import it at the
// edge. Frozen after P8.6's core with routeParse.js, workout.js,
// fieldPrivacy.js, units.js, figures.js and trackerMetrics.js.
// scripts/check-routes.mjs asserts it.

import { tidFrom } from './tid.js'

// ---- the record --------------------------------------------------------------------

/** The metres cut along the path from each end of a public route (the copy's "500 m"). */
export const ROUTE_TRIM_METRES = 500
/** Cut this much further than the trim, so the encoding's rounding never brings an end inside it. */
export const ROUTE_TRIM_MARGIN = 5
/** GPS wander: a point counts along the path only once it is this far from the last one counted. */
export const ROUTE_JITTER_METRES = 5
/** A hop faster than this (m/s, both points timed) is a bad fix, not a move. */
export const ROUTE_SPIKE_SPEED = 30
/** A hop longer than this, and ROUTE_SPIKE_FACTOR times the track's median hop, is a bad fix (with or without times). */
export const ROUTE_SPIKE_METRES = 200
export const ROUTE_SPIKE_FACTOR = 20
/** A time gap longer than this (s) between two points cuts a track in two (a stale fix, or a pause before the start). */
export const ROUTE_SPIKE_GAP = 300
/** The points read as the door at each end: the first and last this many... */
export const ROUTE_END_POINTS = 10
/** ...and those of the first and last this many seconds. */
export const ROUTE_END_SECONDS = 30
/** A piece cut off at an end by a bad hop is dropped when it holds at most this share of the points (or ROUTE_END_POINTS). */
export const ROUTE_SPIKE_SHARE = 0.1
/** The most points a stored route keeps. */
export const ROUTE_MAX_POINTS = 500
/** The lexicon's #route.polyline maxLength (600 points at the worst case of 12 characters). */
export const ROUTE_MAX_CHARS = 7200
/** The most points a route read from a record may decode to (the lexicon's sizing). */
export const ROUTE_LEXICON_POINTS = 600
/** The stored polyline's precision (1e-5 degrees, about a metre). */
export const ROUTE_PRECISION = 5
/** The OG card's coarse route: at most this many characters (before URL encoding). */
export const OG_ROUTE_MAX_CHARS = 600
/** The OG card's coarse route is cut this much further along the stored line (its rounding is about 8 m). */
export const OG_ROUTE_EXTRA_TRIM = 25
/** An import that started more than this long before it was imported is a backfill (kept out of the feeds). */
export const IMPORT_BACKFILL_MS = 48 * 3600 * 1000
/** The file input's accept list. */
export const IMPORT_ACCEPT = '.gpx,.fit,application/gpx+xml,application/vnd.ant.fit'

const EARTH_RADIUS = 6371008.8
const RAD = Math.PI / 180

const isObj = (x) => !!x && typeof x === 'object' && !Array.isArray(x)
const isNum = (n) => typeof n === 'number' && Number.isFinite(n)
const validPos = (lat, lon) => isNum(lat) && isNum(lon) && Math.abs(lat) <= 90 && Math.abs(lon) <= 180
// A position a device recorded: exactly lat 0, lon 0 is a placeholder (a
// GPX writer's "no fix yet", a FIT record zeroed), never a place.
const realPos = (lat, lon) => validPos(lat, lon) && !(lat === 0 && lon === 0)

// A point with a position: { lat, lon } (the object itself), or [lat, lon].
function toPos(p) {
  if (Array.isArray(p)) return validPos(p[0], p[1]) ? { lat: p[0], lon: p[1] } : null
  return p && validPos(p.lat, p.lon) ? p : null
}

/** The points of a list that have a position, in order (objects kept as they are; [lat, lon] pairs as objects). */
export function positions(points) {
  const out = []
  for (const p of Array.isArray(points) ? points : []) {
    const q = toPos(p)
    if (q) out.push(q)
  }
  return out
}

/**
 * Points in time order: a stable sort by `t` (ms) when every one carries a
 * time (an edited or merged file may hold a workout's segments out of
 * order), else the list as it is. The same array when already in order.
 */
export function inTimeOrder(points) {
  const list = Array.isArray(points) ? points : []
  let sorted = true
  for (let i = 0; i < list.length; i++) {
    if (!isNum(list[i]?.t)) return list
    if (i && list[i].t < list[i - 1].t) sorted = false
  }
  return sorted ? list : list.slice().sort((a, b) => a.t - b.t)
}

// ---- distance ------------------------------------------------------------------------

/** The great-circle distance between two points ({ lat, lon }), in metres. */
export function haversine(a, b) {
  const dLat = (b.lat - a.lat) * RAD
  const dLon = (b.lon - a.lon) * RAD
  const s = Math.sin(dLat / 2) ** 2 + Math.cos(a.lat * RAD) * Math.cos(b.lat * RAD) * Math.sin(dLon / 2) ** 2
  return 2 * EARTH_RADIUS * Math.asin(Math.min(1, Math.sqrt(s)))
}

/** The length of a path in metres: the points with a position, one after another (0 for fewer than two). */
export function pathDistance(points) {
  const pts = positions(points)
  let d = 0
  for (let i = 1; i < pts.length; i++) d += haversine(pts[i - 1], pts[i])
  return d
}

// Cumulative distance along `pts` (positions), counting a point only once it
// is `jitter` metres from the last counted one. Every value is at most the
// raw path's distance to that point (each hop is a chord of the raw path).
function alongFiltered(pts, jitter) {
  const out = new Float64Array(pts.length)
  let anchor = 0
  let total = 0
  for (let i = 1; i < pts.length; i++) {
    const d = haversine(pts[anchor], pts[i])
    if (d >= jitter) {
      total += d
      anchor = i
    }
    out[i] = total
  }
  return out
}

// ---- simplifying ---------------------------------------------------------------------

// Local metres for a list of positions (equirectangular about the middle latitude).
function localXY(pts) {
  let lo = Infinity
  let hi = -Infinity
  for (const p of pts) {
    if (p.lat < lo) lo = p.lat
    if (p.lat > hi) hi = p.lat
  }
  const k = Math.cos(((lo + hi) / 2) * RAD)
  const xs = new Float64Array(pts.length)
  const ys = new Float64Array(pts.length)
  for (let i = 0; i < pts.length; i++) {
    xs[i] = pts[i].lon * RAD * EARTH_RADIUS * k
    ys[i] = pts[i].lat * RAD * EARTH_RADIUS
  }
  return { xs, ys }
}

// Squared distance from (px, py) to the segment (ax, ay)-(bx, by).
function segDist2(px, py, ax, ay, bx, by) {
  const dx = bx - ax
  const dy = by - ay
  const len = dx * dx + dy * dy
  let t = len > 0 ? ((px - ax) * dx + (py - ay) * dy) / len : 0
  if (t < 0) t = 0
  else if (t > 1) t = 1
  const ex = ax + t * dx - px
  const ey = ay + t * dy - py
  return ex * ex + ey * ey
}

// The most points, counted once for each segment they are measured against,
// one simplifying goes over. A day of a watch's points takes a few million; a
// line made to split at its last point every time would take the square of its
// length, hours for one file.
const MAX_MEASURES = 100_000_000

// null once `budget.left` has run out.
function douglasPeucker(pts, tolerance, budget) {
  const n = pts.length
  if (n <= 2) return pts.slice()
  const { xs, ys } = localXY(pts)
  const keep = new Uint8Array(n)
  keep[0] = 1
  keep[n - 1] = 1
  const tol2 = tolerance * tolerance
  const stack = [0, n - 1]
  while (stack.length) {
    const b = stack.pop()
    const a = stack.pop()
    budget.left -= b - a
    if (budget.left <= 0) return null
    let max = -1
    let at = -1
    for (let i = a + 1; i < b; i++) {
      const d = segDist2(xs[i], ys[i], xs[a], ys[a], xs[b], ys[b])
      if (d > max) {
        max = d
        at = i
      }
    }
    if (at > 0 && max > tol2) {
      keep[at] = 1
      stack.push(a, at, at, b)
    }
  }
  const out = []
  for (let i = 0; i < n; i++) if (keep[i]) out.push(pts[i])
  return out
}

// `count` of a longer list, both ends and those evenly between them.
function evenly(pts, count) {
  if (pts.length <= count) return pts
  return Array.from({ length: count }, (_, i) => pts[Math.floor((i * (pts.length - 1)) / (count - 1))])
}

/**
 * A path simplified (Douglas-Peucker on local metres) to at most
 * `maxPoints` (at least 2), its tolerance (metres, from `tolerance`) raised
 * until it fits. Both ends are always kept, and every point kept is one of
 * the path's own. The points with a position only. A line that would take too
 * long (MAX_MEASURES) keeps evenly spaced points instead.
 */
export function simplify(points, { maxPoints = ROUTE_MAX_POINTS, tolerance = 1 } = {}) {
  const pts = positions(points)
  const max = Math.max(2, Math.floor(Number(maxPoints) || ROUTE_MAX_POINTS))
  let tol = tolerance > 0 ? tolerance : 1
  const budget = { left: MAX_MEASURES }
  let out = douglasPeucker(pts, tol, budget)
  if (!out) return evenly(pts, max)
  while (out.length > max) {
    tol *= 1.5
    const next = douglasPeucker(out, tol, budget)
    if (!next) return evenly(out, max)
    out = next
  }
  return out
}

// ---- trimming --------------------------------------------------------------------------

/**
 * A path with `metres` cut along it from each end: the path's own points
 * (never moved or made up) that are at least `metres` along the path from
 * its start AND from its end. Distance along the path is counted on the path
 * filtered of wander (`jitter`: a point counts once it is that far from the
 * last one counted, from each end in turn), which is never more than the raw
 * path's, so a kept point is at least `metres` along the raw path from each
 * end too. [] when nothing is left (a path no longer than twice `metres`
 * keeps no route) or fewer than two points would be.
 */
export function trimEnds(points, metres = ROUTE_TRIM_METRES, { jitter = 0 } = {}) {
  const pts = positions(points)
  if (pts.length < 2) return []
  const cut = Math.max(0, Number(metres) || 0)
  if (cut === 0) return pts.slice()
  const j = Math.max(0, Number(jitter) || 0)
  const fwd = alongFiltered(pts, j)
  const bwd = alongFiltered(pts.slice().reverse(), j)
  const n = pts.length
  const out = []
  for (let i = 0; i < n; i++) {
    if (fwd[i] >= cut && bwd[n - 1 - i] >= cut) out.push(pts[i])
  }
  return out.length >= 2 ? out : []
}

// ---- the encoded polyline --------------------------------------------------------------

function encodeSigned(v) {
  let z = v < 0 ? -2 * v - 1 : 2 * v
  let out = ''
  while (z >= 32) {
    out += String.fromCharCode((z % 32) + 32 + 63)
    z = Math.floor(z / 32)
  }
  return out + String.fromCharCode(z + 63)
}

/**
 * Points ({ lat, lon } or [lat, lon]) in Google's encoded polyline algorithm
 * at `precision` (5: 1e-5 degrees), latitude before longitude. A string of
 * ASCII 63 to 126 ('' for no points).
 */
export function encodePolyline(points, precision = ROUTE_PRECISION) {
  const f = 10 ** precision
  let out = ''
  let pLat = 0
  let pLon = 0
  for (const p of positions(points)) {
    const lat = Math.round(p.lat * f)
    const lon = Math.round(p.lon * f)
    out += encodeSigned(lat - pLat) + encodeSigned(lon - pLon)
    pLat = lat
    pLon = lon
  }
  return out
}

// The points of a polyline, or null when it is malformed (a character out of
// range, a value cut short, an odd count, a position off the globe).
function decodeStrict(str, precision = ROUTE_PRECISION) {
  if (typeof str !== 'string') return null
  const f = 10 ** precision
  const vals = []
  let acc = 0
  let mul = 1
  let open = false
  for (let i = 0; i < str.length; i++) {
    const c = str.charCodeAt(i) - 63
    if (c < 0 || c > 63) return null
    acc += (c % 32) * mul
    if (c >= 32) {
      mul *= 32
      open = true
      if (mul > 2 ** 35) return null
      continue
    }
    vals.push(acc % 2 ? -(acc + 1) / 2 : acc / 2)
    acc = 0
    mul = 1
    open = false
  }
  if (open || vals.length % 2) return null
  const out = []
  let lat = 0
  let lon = 0
  for (let i = 0; i < vals.length; i += 2) {
    lat += vals[i]
    lon += vals[i + 1]
    const p = { lat: lat / f, lon: lon / f }
    if (!validPos(p.lat, p.lon)) return null
    out.push(p)
  }
  return out
}

/** A polyline's points ({ lat, lon }, in order) at `precision`; [] when it is empty or malformed. */
export function decodePolyline(str, precision = ROUTE_PRECISION) {
  return decodeStrict(str, precision) || []
}

/**
 * Is this a route a record may carry (the lexicon's #route): an object with
 * `polyline` (a well-formed precision-5 polyline of 2 to ROUTE_LEXICON_POINTS
 * points, at most ROUTE_MAX_CHARS characters) and optionally `trimmed` (a
 * whole number of metres, 0 or more), and NOTHING else: never times,
 * elevation, heart rate or a point count, so the full track can't ride along.
 */
export function isRouteShape(route) {
  if (!isObj(route)) return false
  for (const k of Object.keys(route)) if (k !== 'polyline' && k !== 'trimmed') return false
  if (route.trimmed !== undefined && !(Number.isInteger(route.trimmed) && route.trimmed >= 0)) return false
  const s = route.polyline
  if (typeof s !== 'string' || s.length < 2 || s.length > ROUTE_MAX_CHARS) return false
  const pts = decodeStrict(s)
  return !!pts && pts.length >= 2 && pts.length <= ROUTE_LEXICON_POINTS
}

/** Is this a route a PUBLIC entry may carry: a route (`isRouteShape`) that says at least ROUTE_TRIM_METRES were cut from each end? */
export function isPublicRoute(route) {
  return isRouteShape(route) && route.trimmed >= ROUTE_TRIM_METRES
}

// Does a polyline go anywhere (not every point at one place, once rounded)?
const hasLength = (polyline) => pathDistance(decodeStrict(polyline) || []) > 0

// The polyline of at most ROUTE_MAX_POINTS points (fewer if needed) that fits
// ROUTE_MAX_CHARS, or null.
function fitPolyline(pts) {
  let max = ROUTE_MAX_POINTS
  while (max >= 2) {
    const s = encodePolyline(simplify(pts, { maxPoints: max }))
    if (s.length <= ROUTE_MAX_CHARS) return s
    max = Math.floor(max * 0.8)
  }
  return null
}

/**
 * A track with the bad fixes at its ends dropped: a piece at the start or
 * the end cut off from the rest by an implausible hop (faster than
 * ROUTE_SPIKE_SPEED between two timed points, longer than
 * ROUTE_SPIKE_METRES and ROUTE_SPIKE_FACTOR times the median hop, or more
 * than ROUTE_SPIKE_GAP seconds after the last point), when it holds at most
 * ROUTE_SPIKE_SHARE of the points (or ROUTE_END_POINTS): a stale
 * last-known position, a network fix before the GPS locked, a fix left over
 * at the stop. The track's own points, contiguous; [] when nothing is left.
 * It only ever drops points from the ends, so a trim from what is left cuts
 * at least as much along the path as a trim from the original ends.
 */
export function despike(points) {
  const pts = positions(points)
  const n = pts.length
  if (n < 3) return pts
  const hops = new Float64Array(n - 1)
  for (let i = 0; i < n - 1; i++) hops[i] = haversine(pts[i], pts[i + 1])
  const median = Float64Array.from(hops).sort()[(n - 1) >> 1]
  const far = Math.max(ROUTE_SPIKE_METRES, ROUTE_SPIKE_FACTOR * median)
  const jump = (i) => {
    if (hops[i] > far) return true
    const a = pts[i].t
    const b = pts[i + 1].t
    if (!isNum(a) || !isNum(b)) return false
    const dt = (b - a) / 1000
    return dt > ROUTE_SPIKE_GAP || (dt > 0 && hops[i] / dt > ROUTE_SPIKE_SPEED)
  }
  const limit = Math.max(ROUTE_END_POINTS, Math.floor(n * ROUTE_SPIKE_SHARE))
  let from = 0
  for (let i = 0; i < Math.min(limit, n - 1); i++) if (jump(i)) from = i + 1
  let to = n - 1
  for (let i = n - 2; i >= Math.max(0, n - 1 - limit); i--) if (jump(i)) to = i
  return to - from >= 1 ? pts.slice(from, to + 1) : []
}

// The points that stand for the door at each end, so no single bad fix can:
// the first and last ROUTE_END_POINTS of the track and of what despike
// kept, and the points of the kept track's first and last ROUTE_END_SECONDS.
function endMarks(full, core) {
  const marks = new Set()
  for (const list of [full, core]) {
    const k = Math.min(ROUTE_END_POINTS, list.length)
    for (let i = 0; i < k; i++) {
      marks.add(list[i])
      marks.add(list[list.length - 1 - i])
    }
  }
  let t0 = null
  let t1 = null
  for (const p of core) {
    if (!isNum(p.t)) continue
    if (t0 == null) t0 = p.t
    t1 = p.t
  }
  const span = ROUTE_END_SECONDS * 1000
  if (t0 != null) for (const p of core) if (isNum(p.t) && (p.t - t0 <= span || t1 - p.t <= span)) marks.add(p)
  return [...marks]
}

// The most distances clearOfEnds measures.
const MAX_CROSSINGS = 50_000_000

/**
 * A path's points with more cut from each end until its first and last are
 * at least `metres` (as the crow flies) from every point of `ends` (the
 * original start and end): the path's own points, contiguous; [] when fewer
 * than two are left. A pass near an end mid-way is kept. A path that isn't
 * clear within MAX_CROSSINGS distances is cut whole: a file whose points all
 * say one time is nothing but ends, each to be measured against every other.
 */
export function clearOfEnds(points, ends, metres = ROUTE_TRIM_METRES) {
  const pts = positions(points)
  const marks = positions(ends)
  let left = MAX_CROSSINGS
  const near = (p) => {
    if (left <= 0) return true
    const at = marks.findIndex((e) => haversine(p, e) < metres)
    left -= at < 0 ? marks.length : at
    return at >= 0
  }
  let i = 0
  let j = pts.length - 1
  while (i <= j && near(pts[i])) i++
  while (j >= i && near(pts[j])) j--
  return j - i >= 1 ? pts.slice(i, j + 1) : []
}

/**
 * THE route a workout writes, from its FULL track (points with lat and lon;
 * nothing else is read), for the tracker's routes setting:
 *
 *   'public'   { polyline, trimmed: ROUTE_TRIM_METRES }: the bad fixes at
 *              its ends dropped (despike: a stale position, a fix before
 *              the GPS locked), the track cut ROUTE_TRIM_METRES +
 *              ROUTE_TRIM_MARGIN along the path from each end (trimEnds,
 *              on the original points, wander filtered), and on until it is
 *              that far as the crow flies from every point recorded at
 *              either end (clearOfEnds over endMarks: the first and last
 *              ROUTE_END_POINTS before and after despike, and the first and
 *              last ROUTE_END_SECONDS), then simplified, then encoded;
 *              checked after encoding, so each decoded end is still at least
 *              ROUTE_TRIM_METRES from those points, along the path and as
 *              the crow flies. null when the track is too short to keep
 *              anything (about 1 km or less, or a loop that never goes 500 m
 *              from its start).
 *   'private'  { polyline }: the whole track simplified and encoded.
 *   anything else (off)  null.
 *
 * Either way the points are read in time order (inTimeOrder) and a point at
 * exactly lat 0, lon 0 is no position. null too for a track with no length
 * (every point at one place: an indoor workout's, or a watch that never
 * moved).
 *
 * The only producer of a route a caller writes: never build one by hand.
 */
export function storedRoute(points, visibility) {
  if (visibility !== 'public' && visibility !== 'private') return null
  const full = inTimeOrder(positions(points).filter((p) => realPos(p.lat, p.lon)))
  if (full.length < 2) return null
  if (visibility === 'private') {
    const polyline = fitPolyline(full)
    return polyline && hasLength(polyline) ? { polyline } : null
  }
  const cut = ROUTE_TRIM_METRES + ROUTE_TRIM_MARGIN
  // No one point stands for the door: the trim runs from the ends left once
  // the bad fixes there are dropped, and the line is then cut back until
  // it is clear of every point recorded at either end (endMarks).
  const core = despike(full)
  if (core.length < 2) return null
  const ends = endMarks(full, core)
  const kept = clearOfEnds(trimEnds(core, cut, { jitter: ROUTE_JITTER_METRES }), ends, cut)
  if (kept.length < 2) return null
  const polyline = fitPolyline(kept)
  const dec = polyline ? decodeStrict(polyline) : null
  if (!dec || dec.length < 2 || !(pathDistance(dec) > 0)) return null
  // Each decoded end is the kept end rounded; it must stay past the trim,
  // along the path and from the original ends.
  const first = dec[0]
  const last = dec[dec.length - 1]
  if (cut - haversine(first, kept[0]) < ROUTE_TRIM_METRES) return null
  if (cut - haversine(last, kept[kept.length - 1]) < ROUTE_TRIM_METRES) return null
  if (ends.some((e) => haversine(first, e) < ROUTE_TRIM_METRES || haversine(last, e) < ROUTE_TRIM_METRES)) return null
  return { polyline, trimmed: ROUTE_TRIM_METRES }
}

/**
 * The OG card's coarse line, from a STORED public route's polyline (never a
 * track): cut OG_ROUTE_EXTRA_TRIM further along it from each end (so the
 * coarser rounding never comes nearer the original ends than the trim),
 * simplified to `maxPoints`, encoded at `precision` (4) and at most
 * `maxChars` (OG_ROUTE_MAX_CHARS) long, fewer points if needed. null when
 * the polyline is malformed or too short. The URL must encodeURIComponent it.
 */
export function coarseRoute(polyline, { maxPoints = 80, precision = 4, maxChars = OG_ROUTE_MAX_CHARS } = {}) {
  const pts = decodeStrict(polyline)
  if (!pts || pts.length < 2) return null
  const kept = trimEnds(pts, OG_ROUTE_EXTRA_TRIM)
  if (kept.length < 2) return null
  let max = Math.max(2, Math.floor(maxPoints))
  while (max >= 2) {
    const s = encodePolyline(simplify(kept, { maxPoints: max }), precision)
    if (s.length <= maxChars) return s
    max = Math.floor(max * 0.8)
  }
  return null
}

// ---- drawing -----------------------------------------------------------------------------

const asPoints = (points, precision) => (typeof points === 'string' ? decodePolyline(points, precision) : positions(points))

/** A route's bounds { minLat, maxLat, minLon, maxLon } (points, or a polyline at `precision`); null for none. */
export function routeBounds(points, { precision = ROUTE_PRECISION } = {}) {
  const pts = asPoints(points, precision)
  if (!pts.length) return null
  const b = { minLat: Infinity, maxLat: -Infinity, minLon: Infinity, maxLon: -Infinity }
  for (const p of pts) {
    if (p.lat < b.minLat) b.minLat = p.lat
    if (p.lat > b.maxLat) b.maxLat = p.lat
    if (p.lon < b.minLon) b.minLon = p.lon
    if (p.lon > b.maxLon) b.maxLon = p.lon
  }
  return b
}

const roundTo = (n, d) => {
  const f = 10 ** d
  const r = Math.round(n * f) / f
  return Object.is(r, -0) ? 0 : r
}

/**
 * A route projected into a `width` x `height` box less `pad` on each side:
 * equirectangular, longitude scaled by the cosine of the middle latitude,
 * the aspect kept and the line centred, y down (north up). `points` are
 * points or a polyline (at `precision`). Returns { d (an SVG path), start
 * and end ({ x, y }), box (the drawn line's { x, y, width, height }), width,
 * height, viewBox }, coordinates rounded to `decimals`; null for fewer than
 * two points or a route that is one point.
 */
export function projectRoute(points, { width = 100, height = 100, pad = 0, precision = ROUTE_PRECISION, decimals = 1 } = {}) {
  const pts = asPoints(points, precision)
  if (pts.length < 2) return null
  const b = routeBounds(pts)
  const k = Math.cos(((b.minLat + b.maxLat) / 2) * RAD)
  const spanX = (b.maxLon - b.minLon) * k
  const spanY = b.maxLat - b.minLat
  if (!(spanX > 0) && !(spanY > 0)) return null
  const innerW = Math.max(0, width - 2 * pad)
  const innerH = Math.max(0, height - 2 * pad)
  const scale = Math.min(spanX > 0 ? innerW / spanX : Infinity, spanY > 0 ? innerH / spanY : Infinity)
  const drawnW = spanX * scale
  const drawnH = spanY * scale
  const left = pad + (innerW - drawnW) / 2
  const top = pad + (innerH - drawnH) / 2
  const at = (p) => ({ x: roundTo(left + (p.lon - b.minLon) * k * scale, decimals), y: roundTo(top + (b.maxLat - p.lat) * scale, decimals) })
  let d = ''
  let last = null
  for (const p of pts) {
    const q = at(p)
    if (last && last.x === q.x && last.y === q.y) continue
    d += `${last ? 'L' : 'M'}${q.x} ${q.y}`
    last = q
  }
  return {
    d,
    start: at(pts[0]),
    end: at(pts[pts.length - 1]),
    box: { x: roundTo(left, decimals), y: roundTo(top, decimals), width: roundTo(drawnW, decimals), height: roundTo(drawnH, decimals) },
    width,
    height,
    viewBox: `0 0 ${width} ${height}`,
  }
}


// ---- keying an import -----------------------------------------------------------------------

/** FNV-1a, 32 bits (synchronous, so a sheet can say "Already here" at once). */
export function hash32(str) {
  let h = 0x811c9dc5
  const s = String(str ?? '')
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i)
    h = Math.imul(h, 0x01000193)
  }
  return h >>> 0
}


/**
 * An imported workout's rkey: a valid TID from its start (an ISO string, a
 * Date or ms; to the millisecond, as microseconds) and
 * a 10-bit clock id from its source id's hash, so the same workout always
 * gets the same rkey (importing it again upserts it) and imports sort by
 * their start. null without a source id or a start. The companion app keys
 * by the platform's workout UUID the same way (docs/design/companion-app.md).
 */
export function importRkey(sourceId, startedAt) {
  if (typeof sourceId !== 'string' || !sourceId) return null
  const ms = startedAt instanceof Date ? startedAt.getTime() : typeof startedAt === 'number' ? startedAt : Date.parse(startedAt)
  if (!Number.isFinite(ms) || ms < 0) return null
  return tidFrom(Math.trunc(ms) * 1000, hash32(sourceId) & 0x3ff)
}

/** Two workouts' starts this close (s) may be the same workout (sameWorkout). */
export const SAME_WORKOUT_SECONDS = 60
/** Two workouts' distances this close (a share of the larger) may be the same workout. */
export const SAME_WORKOUT_RATIO = 0.02

/** Are two distances (metres, both above 0) within `ratio` (2 %) of the larger? */
export function sameDistance(da, db, ratio = SAME_WORKOUT_RATIO) {
  if (!(da > 0) || !(db > 0)) return false
  return Math.abs(da - db) <= ratio * Math.max(da, db)
}

/**
 * Are two workouts the same one, from different sources (a GPX and a FIT of
 * one run, or the companion app's)? Their starts within `seconds` (60) and
 * their distances within `ratio` (2 %) of the larger; without a distance on
 * either, the start alone. Each is { startedAt, distance (metres) }.
 */
export function sameWorkout(a, b, { seconds = SAME_WORKOUT_SECONDS, ratio = SAME_WORKOUT_RATIO } = {}) {
  const ta = Date.parse(a?.startedAt)
  const tb = Date.parse(b?.startedAt)
  if (!Number.isFinite(ta) || !Number.isFinite(tb) || Math.abs(ta - tb) > seconds * 1000) return false
  const da = a?.distance
  const db = b?.distance
  if (!(da > 0) || !(db > 0)) return true
  return sameDistance(da, db, ratio)
}

const two = (n) => String(n).padStart(2, '0')

/**
 * An import's times: { date (startedAt's local day, as a time session's),
 * startedAt, endedAt (ISO; endedAt null when unknown), createdAt (=
 * startedAt, so importing it again writes the same record), backfill (true
 * when it started more than IMPORT_BACKFILL_MS before `now`, or `now` is
 * missing: kept out of the feeds, as connected history is) }. null without
 * a start.
 */
export function importTimes(summary, { now } = {}) {
  const ms = Date.parse(summary?.startedAt)
  if (!Number.isFinite(ms)) return null
  const d = new Date(ms)
  const date = `${d.getFullYear()}-${two(d.getMonth() + 1)}-${two(d.getDate())}`
  const end = Date.parse(summary?.endedAt)
  const at = now == null ? NaN : now instanceof Date ? now.getTime() : typeof now === 'number' ? now : Date.parse(now)
  const startedAt = new Date(ms).toISOString()
  return {
    date,
    startedAt,
    endedAt: Number.isFinite(end) && end >= ms ? new Date(end).toISOString() : null,
    createdAt: startedAt,
    backfill: !Number.isFinite(at) || at - ms > IMPORT_BACKFILL_MS,
  }
}
