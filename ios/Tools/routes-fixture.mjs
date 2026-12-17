// ios/Tools/routes-fixture.mjs: the track, GPX and FIT builders of
// scripts/check-routes.mjs, copied VERBATIM so the export's routes part
// (export-trackerkit-data.mjs, `--part routes`) writes the bench's own files
// without changing scripts/ (C-149 and C-178 in
// docs/ios/port/00-conventions.md §7; 05 §4.2 step 0; 09 §5).
//
// Two blocks, each byte for byte the script's lines between its BEGIN and END
// markers (the line ranges at web 2ac5180):
//   1. lines 67–254, `const EARTH = 6371008.8` to the end of `pausedRun()`
//      (then a blank line and `// ---- the record`): dest, rng, DOOR, T0, loop,
//      wander, cumulative, alongOf, trimReading, assertTrimmed, isoOf,
//      gpxPoint, gpxText, pausedRun;
//   2. lines 904–932, `// The FIT file: a run then a ride` to the end of
//      `fitSpec()` (then a blank line and `group('parseFit:`): FIT_T0, at,
//      fitSpec.
// The lines outside the markers only import what the blocks use and export
// what they define. export-trackerkit-data.mjs finds each block in the script
// by its first line and the line that follows it, compares it with the copy
// on every run and stops if they differ: re-copy the block then, and update
// the line ranges above.
//
// Nothing here reads the clock or the zone; the export imports it in its
// routes part, under TZ=Europe/London as the bench pins it.

import * as RG from '../../src/utils/route.js'
import * as RP from '../../src/utils/routeParse.js'

// The bench's one namespace over route.js and routeParse.js, and its `ok`
// (here a throw, so assertTrimmed works outside the bench).
const R = { ...RG, ...RP }
const ok = (cond, what) => {
  if (!cond) throw new Error(what)
}

// ---- BEGIN verbatim: scripts/check-routes.mjs, block 1 ----
const EARTH = 6371008.8
const RAD = Math.PI / 180

// The point `metres` from `p` on `bearing` (degrees), on the sphere route.js measures on.
function dest(p, bearing, metres) {
  const d = metres / EARTH
  const th = bearing * RAD
  const la1 = p.lat * RAD
  const lo1 = p.lon * RAD
  const la2 = Math.asin(Math.sin(la1) * Math.cos(d) + Math.cos(la1) * Math.sin(d) * Math.cos(th))
  const lo2 = lo1 + Math.atan2(Math.sin(th) * Math.sin(d) * Math.cos(la1), Math.cos(d) - Math.sin(la1) * Math.sin(la2))
  return { lat: la2 / RAD, lon: lo2 / RAD }
}

// A deterministic generator (mulberry32).
function rng(seed) {
  let a = seed >>> 0
  return () => {
    a = (a + 0x6d2b79f5) >>> 0
    let t = a
    t = Math.imul(t ^ (t >>> 15), t | 1)
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61)
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

const DOOR = { lat: 51.5007, lon: -0.1246 }
const T0 = Date.parse('2026-10-17T07:00:00Z')

// A circular loop of `metres` round, starting and ending at `door`, `n`
// points, each with a time, a height and a heart rate (a full track).
function loop(door, metres, n, { t0 = T0, step = 5 } = {}) {
  const r = metres / (2 * Math.PI)
  const centre = dest(door, 90, r)
  const out = []
  for (let k = 0; k <= n; k++) {
    const a = 270 + (360 * k) / n
    const p = k === 0 || k === n ? { ...door } : dest(centre, a, r)
    out.push({ ...p, t: t0 + k * step * 1000, ele: 20 + 5 * Math.sin(k / 30), hr: 140 + (k % 20), cad: 85, dist: null, seg: 0 })
  }
  return out
}

// `count` points of GPS wander inside a `box`-metre square round `p`.
function wander(p, box, count, rand, t0) {
  const out = []
  for (let i = 0; i < count; i++) {
    const q = dest(dest(p, 0, (rand() - 0.5) * box), 90, (rand() - 0.5) * box)
    out.push({ ...q, t: t0 + i * 1000, ele: 20, hr: 90, cad: null, dist: null, seg: 0 })
  }
  return out
}

// Cumulative distance along a track (haversine, as route.js measures).
function cumulative(track) {
  const cum = [0]
  for (let i = 1; i < track.length; i++) cum.push(cum[i - 1] + R.haversine(track[i - 1], track[i]))
  return cum
}

// How far along the ORIGINAL track a point `q` is, from its start and from
// its end: the least along-path position of q's projection onto every
// segment within `tol` metres of q (the conservative reading where the path
// passes itself). null when no segment is that near (q isn't on the path).
function alongOf(track, cum, q, tol) {
  const k = Math.cos(q.lat * RAD)
  const xy = (p) => ({ x: (p.lon - q.lon) * RAD * EARTH * k, y: (p.lat - q.lat) * RAD * EARTH })
  const total = cum[cum.length - 1]
  let fromStart = Infinity
  let fromEnd = Infinity
  for (let i = 0; i + 1 < track.length; i++) {
    const a = xy(track[i])
    const b = xy(track[i + 1])
    const dx = b.x - a.x
    const dy = b.y - a.y
    const len2 = dx * dx + dy * dy
    let t = len2 > 0 ? -(a.x * dx + a.y * dy) / len2 : 0
    t = Math.max(0, Math.min(1, t))
    const ex = a.x + t * dx
    const ey = a.y + t * dy
    if (Math.hypot(ex, ey) > tol) continue
    const at = cum[i] + t * (cum[i + 1] - cum[i])
    fromStart = Math.min(fromStart, at)
    fromEnd = Math.min(fromEnd, total - at)
  }
  return fromStart === Infinity ? null : { fromStart, fromEnd }
}

// How near a stored line's DECODED points come to the original track's
// ends: { points, off (points on no segment of the path), worstAlong (the
// least distance along the path from either end), worstCrow (as the crow
// flies from either end: every point when `crow` is 'all', the line's own
// ends when 'ends') }.
function trimReading(track, polyline, { tol = 2, precision = R.ROUTE_PRECISION, crow = 'ends' } = {}) {
  const cum = cumulative(track)
  const pts = R.decodePolyline(polyline, precision)
  const start = track[0]
  const end = track[track.length - 1]
  let worstAlong = Infinity
  let worstCrow = Infinity
  let off = 0
  pts.forEach((p, i) => {
    const a = alongOf(track, cum, p, tol)
    if (!a) {
      off++
      return
    }
    worstAlong = Math.min(worstAlong, a.fromStart, a.fromEnd)
    if (crow === 'all' || (crow === 'ends' && (i === 0 || i === pts.length - 1))) {
      worstCrow = Math.min(worstCrow, R.haversine(p, start), R.haversine(p, end))
    }
  })
  return { points: pts.length, off, worstAlong, worstCrow }
}

// Every decoded point of a stored line is at least `metres` along the
// original path from its start and its end, and (when `crow`) as the crow
// flies from both.
function assertTrimmed(track, polyline, { metres = R.ROUTE_TRIM_METRES, tol = 2, precision = R.ROUTE_PRECISION, crow = 'ends', what }) {
  const { points, off, worstAlong, worstCrow } = trimReading(track, polyline, { tol, precision, crow })
  ok(points >= 2, `${what}: decodes to a line (${points} points)`)
  ok(off === 0, `${what}: every decoded point lies on the original path (${off} off it)`)
  ok(worstAlong >= metres, `${what}: no point within ${metres} m of either end along the path (nearest ${worstAlong.toFixed(1)} m)`)
  if (crow) ok(worstCrow >= metres, `${what}: no ${crow === 'all' ? 'point' : 'end'} within ${metres} m of the original start or end as the crow flies (nearest ${worstCrow.toFixed(1)} m)`)
}

// ---- building GPX text -------------------------------------------------------------------

const isoOf = (ms) => new Date(ms).toISOString()

function gpxPoint(p, i, { quote = '"' } = {}) {
  const q = quote
  const pos = i % 7 === 3 ? `lon=${q}${p.lon.toFixed(7)}${q} lat=${q}${p.lat.toFixed(7)}${q}` : `lat=${q}${p.lat.toFixed(7)}${q} lon=${q}${p.lon.toFixed(7)}${q}`
  const ele = p.ele != null ? `<ele>${p.ele.toFixed(1)}</ele>` : ''
  const time = p.t != null ? `<time>${isoOf(p.t)}</time>` : ''
  const ext =
    p.hr != null || p.cad != null
      ? `<extensions><gpxtpx:TrackPointExtension>${p.hr != null ? `<gpxtpx:hr>${p.hr}</gpxtpx:hr>` : ''}${p.cad != null ? `<gpxtpx:cad>${p.cad}</gpxtpx:cad>` : ''}</gpxtpx:TrackPointExtension></extensions>`
      : ''
  return `<trkpt ${pos}>${ele}${time}${ext}</trkpt>`
}

function gpxText({ name = null, time = null, tracks = [] }) {
  const meta = `<metadata>${name != null ? `<name>${name}</name>` : ''}<desc><![CDATA[Exported <trk> & more]]></desc>${time != null ? `<time>${isoOf(time)}</time>` : ''}</metadata>`
  const trks = tracks
    .map(
      (t) =>
        `<trk>${t.name != null ? `<name>${t.name}</name>` : ''}${t.type != null ? `<type>${t.type}</type>` : ''}<!-- <trkpt lat="0" lon="0"></trkpt> -->${t.segs
          .map((seg) => `<trkseg>${seg.map((p, i) => gpxPoint(p, i, { quote: i % 5 === 1 ? "'" : '"' })).join('\n')}</trkseg>`)
          .join('')}</trk>`,
    )
    .join('\n')
  return `<?xml version="1.0" encoding="UTF-8"?>\n<gpx version="1.1" creator="check-routes" xmlns="http://www.topografix.com/GPX/1/1" xmlns:gpxtpx="http://www.garmin.com/xmlschemas/TrackPointExtension/v1">${meta}\n${trks}\n</gpx>\n`
}

// The run with pauses: a list of [seconds, metres] steps east along a line,
// then a second trkseg 300 s and 200 m on. Its figures are worked out by
// hand below.
function pausedRun() {
  const steps1 = [...Array(99).fill([10, 30]), ...Array(6).fill([10, 0]), ...Array(40).fill([10, 30]), [5, 0], ...Array(20).fill([10, 30])]
  const steps2 = Array(30).fill([10, 30])
  const seg1 = []
  let p = { lat: 51.48, lon: -0.2 }
  let t = Date.parse('2026-10-17T08:00:00Z')
  seg1.push({ ...p, t })
  for (const [dt, m] of steps1) {
    t += dt * 1000
    if (m) p = dest(p, 90, m)
    seg1.push({ ...p, t })
  }
  const seg2 = []
  t += 300 * 1000
  p = dest(p, 90, 200)
  seg2.push({ ...p, t })
  for (const [dt, m] of steps2) {
    t += dt * 1000
    p = dest(p, 90, m)
    seg2.push({ ...p, t })
  }
  const all = [...seg1, ...seg2]
  // Heights: ±0.8 m of noise (never counted), a 30 m climb, noise, a descent, flat.
  all.forEach((q, i) => {
    q.ele = i < 60 ? 10 + (i % 2 ? 0.8 : 0) : i < 90 ? 10 + (i - 59) : i <= 120 ? 40 + (i % 2 ? 0.8 : 0) : i <= 140 ? 40 - (i - 120) : 20
    q.hr = 130 + (i % 21)
    q.cad = 85
  })
  return { seg1, seg2, all }
}
// ---- END verbatim ----

// ---- BEGIN verbatim: scripts/check-routes.mjs, block 2 ----
// The FIT file: a run then a ride (a brick), records every 5 s and 10 s.
const FIT_T0 = '2026-10-17T07:00:00.000Z'
const at = (s) => new Date(Date.parse(FIT_T0) + s * 1000).toISOString()
function fitSpec({ serialNumber = 3912345678, timeCreated = at(5700), manufacturer = 1 } = {}) {
  const records = []
  let p = { lat: 51.5, lon: -0.12 }
  for (let k = 0; k <= 360; k++) {
    if (k) p = dest(p, 0, 14)
    records.push({ time: at(k * 5), lat: p.lat, lon: p.lon, ele: 20 + k * 0.2, hr: 140 + (k % 30), cad: 84, frac: 0.5, dist: 14 * k, speed: 2.8 })
  }
  let q = dest(p, 90, 300)
  for (let k = 0; k <= 360; k++) {
    if (k) q = dest(q, 90, 70)
    records.push({ time: at(2100 + k * 10), lat: q.lat, lon: q.lon, ele: 60, hr: 125 + (k % 15), cad: 88, dist: 70 * k, speed: 7 })
  }
  return {
    fileId: { type: 4, manufacturer, product: 3113, serialNumber, timeCreated },
    records,
    laps: [
      { start: at(0), time: at(1800), elapsed: 1800, timer: 1795.5, distance: 5012.34 },
      { start: at(2100), time: at(5700), elapsed: 3600, timer: 3540, distance: 25123.45 },
    ],
    sessions: [
      { start: at(0), time: at(1800), sport: 1, elapsed: 1800, timer: 1795.5, distance: 5012.34, calories: 412, hr: 151, hrMax: 178, cadence: 84, frac: 0.5, ascent: 42 },
      { start: at(2100), time: at(5700), sport: 2, elapsed: 3600, timer: 3540, distance: 25123.45, calories: 650, hr: 132, hrMax: 160, cadence: 88, ascent: 210 },
    ],
    activity: { time: at(5700), sessions: 2 },
  }
}
// ---- END verbatim ----

export { EARTH, RAD, dest, rng, DOOR, T0, loop, wander, cumulative, alongOf, trimReading, assertTrimmed, isoOf, gpxPoint, gpxText, pausedRun }
export { FIT_T0, at, fitSpec }
