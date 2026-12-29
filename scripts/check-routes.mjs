#!/usr/bin/env node
/**
 * check-routes — a workout's route and its GPX and FIT import (D-28, P8.6):
 * every export of src/utils/route.js (the encoded polyline, simplify, the
 * trim, the stored route, the OG card's coarse line, the drawing's
 * projection, the import's rkey) and of src/utils/routeParse.js (the GPX
 * and FIT readers, a workout's summary, its source id), read here as one
 * namespace `R`, and the route parts of src/utils/workout.js (routesOf,
 * cleanRoutes, importFields, importSportLine, routeLabel). The GPX text and
 * the FIT bytes are built here; the trim is measured on the DECODED stored
 * string against the original track, along the path and as the crow flies.
 *
 *   node scripts/check-routes.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'Europe/London'

import { readFileSync, readdirSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import * as RG from '../src/utils/route.js'
import * as RP from '../src/utils/routeParse.js'
import * as W from '../src/utils/workout.js'
import { tidFrom, generateTid } from '../src/utils/tid.js'

let failures = 0
let checks = 0
function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}
function eq(a, b, what) {
  ok(JSON.stringify(a) === JSON.stringify(b), `${what}: got ${JSON.stringify(a)}, want ${JSON.stringify(b)}`)
}
function near(a, b, eps, what) {
  ok(typeof a === 'number' && typeof b === 'number' && Math.abs(a - b) <= eps, `${what}: got ${a}, want ${b} ± ${eps}`)
}
function throwsCode(fn, code, what) {
  let got = null
  try {
    fn()
    got = 'no throw'
  } catch (e) {
    got = e?.code ?? `no code (${e?.message})`
  }
  ok(got === code, `${what}: got ${got}, want ${code}`)
}
function group(name, fn) {
  const before = failures
  try {
    fn()
  } catch (e) {
    failures++
    console.error(`  ✗ ${name} threw: ${e.stack || e}`)
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}

const root = fileURLToPath(new URL('..', import.meta.url))
// route.js and routeParse.js as one namespace (no name is in both: asserted below).
const R = { ...RG, ...RP }
const lex = (n) => JSON.parse(readFileSync(`${root}lexicons/app.ethogram.${n}.json`, 'utf8'))

// ---- building tracks -------------------------------------------------------------------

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

// ---- the record ---------------------------------------------------------------------------

group('pure (architecture rule 10): route.js imports only tid.js, routeParse.js only route.js, and tid.js nothing', () => {
  const importsOf = (src) => [...src.matchAll(/^import .* from '([^']+)'/gm)].map((m) => m[1])
  const src = readFileSync(`${root}src/utils/route.js`, 'utf8')
  const parseSrc = readFileSync(`${root}src/utils/routeParse.js`, 'utf8')
  eq(importsOf(src), ['./tid.js'], 'route.js imports')
  eq(importsOf(parseSrc), ['./route.js'], 'routeParse.js imports')
  for (const [file, text] of [['route.js', src], ['routeParse.js', parseSrc]]) {
    const code = text.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/.*$/gm, '')
    for (const banned of ['document.', 'window.', 'DOMParser', 'localStorage', 'sessionStorage', 'indexedDB', 'Date.now', 'new Date()', 'fetch(', 'crypto.subtle', 'Math.random', 'console.']) {
      ok(!code.includes(banned), `${file} never uses ${banned}`)
    }
  }
  const tid = readFileSync(`${root}src/utils/tid.js`, 'utf8')
  eq([...tid.matchAll(/^import .* from '([^']+)'/gm)].length, 0, 'tid.js imports nothing (api/og.js can bundle route.js at the edge)')
  // The card's line in a colour of the owner's own (D-37): customColor.js is bundled at the edge too.
  const customSrc = readFileSync(`${root}src/utils/customColor.js`, 'utf8')
  eq([...customSrc.matchAll(/^import .* from '([^']+)'/gm)].length, 0, 'customColor.js imports nothing (api/og.js bundles it at the edge)')
  // The test-only FIT encoder is never called by the app.
  const callers = []
  const walk = (dir) => {
    for (const name of readdirSync(dir, { withFileTypes: true })) {
      const p = `${dir}/${name.name}`
      if (name.isDirectory()) walk(p)
      else if (/\.(jsx?|mjs)$/.test(name.name) && !p.endsWith('/utils/routeParse.js') && readFileSync(p, 'utf8').includes('encodeFitForTest')) callers.push(p)
    }
  }
  walk(`${root}src`)
  eq(callers, [], 'nothing in src/ calls encodeFitForTest')
})

group('the split: the readers in routeParse.js, only the import loads them', () => {
  const PARSER = ['FILE_PROBLEMS', 'FIT_EPOCH', 'encodeFitForTest', 'fileProblemLine', 'gpxTokensForTest', 'importProblem', 'isFileProblem', 'parseFit', 'parseGpx', 'parseWorkoutFile', 'previewWorkouts', 'sourceIdOf', 'sportFromFit', 'summarise']
  eq(Object.keys(RP).sort(), PARSER, "routeParse.js's exports")
  eq(Object.keys(RG).filter((k) => k in RP), [], 'no name is in both')
  for (const k of ['hash32', 'importRkey', 'importTimes', 'sameWorkout', 'sameDistance', 'storedRoute', 'despike', 'inTimeOrder', 'haversine', 'pathDistance', 'projectRoute', 'coarseRoute']) ok(typeof RG[k] === 'function', `route.js keeps ${k}`)
  // Who imports the readers: only the import's worker, its fallback and its sheet's model.
  const importers = []
  const walk = (dir) => {
    for (const name of readdirSync(dir, { withFileTypes: true })) {
      const p = `${dir}/${name.name}`
      if (name.isDirectory()) walk(p)
      else if (/\.(jsx?|mjs)$/.test(name.name) && /^import .* from '[^']*routeParse\.js'/m.test(readFileSync(p, 'utf8'))) importers.push(p.slice(root.length))
    }
  }
  walk(`${root}src`)
  walk(`${root}api`)
  eq(importers.sort(), ['src/services/routeFiles.js', 'src/services/routeParse.worker.js', 'src/utils/workoutImport.js'], 'what imports routeParse.js')
})


group('the constants and their parity with the lexicons', () => {
  eq(R.ROUTE_TRIM_METRES, 500, 'the trim is 500 m')
  ok(R.ROUTE_TRIM_MARGIN > 0 && R.ROUTE_TRIM_MARGIN <= 10, 'a small margin past the trim')
  eq(R.ROUTE_MAX_POINTS, 500, 'at most 500 points kept')
  eq(R.ROUTE_PRECISION, 5, 'precision 5')
  eq(R.ROUTE_LEXICON_POINTS, 600, 'the lexicon is sized for 600 points')
  eq(R.ROUTE_MAX_CHARS, 7200, '600 points at 12 characters')
  eq(R.ROUTE_MAX_CHARS, lex('entry').defs.route.properties.polyline.maxLength, "ROUTE_MAX_CHARS is the entry lexicon's #route.polyline maxLength")
  eq(Object.keys(lex('entry').defs.route.properties), ['polyline', 'trimmed'], "the lexicon's #route holds polyline and trimmed only")
  eq([...W.ROUTE_VISIBILITIES], lex('dataset').defs.routeSettings.properties.visibility.knownValues, "ROUTE_VISIBILITIES is the dataset lexicon's #routeSettings knownValues")
  ok(Object.isFrozen(W.ROUTE_VISIBILITIES), 'ROUTE_VISIBILITIES is frozen')
  eq(R.OG_ROUTE_MAX_CHARS, 600, 'the OG line is at most 600 characters')
  ok(R.OG_ROUTE_EXTRA_TRIM >= 10, "the OG line is cut past its coarser rounding")
  eq(R.IMPORT_BACKFILL_MS, 48 * 3600 * 1000, 'an import 48 hours old is a backfill')
  eq(R.FIT_EPOCH, 631065600, 'the FIT epoch (1989-12-31)')
  ok(/\.gpx/.test(R.IMPORT_ACCEPT) && /\.fit/.test(R.IMPORT_ACCEPT), 'the file input takes .gpx and .fit')
  ok(Object.isFrozen(R.FILE_PROBLEMS), 'FILE_PROBLEMS is frozen')
  eq(Object.keys(R.FILE_PROBLEMS), ['unknown', 'damaged', 'empty', 'too-big'], 'the four ways a file fails')
  eq(R.fileProblemLine('big.gpx', 'too-big'), 'Couldn’t read big.gpx: it’s too big to read in this browser.', 'a file too big to read off the page')
})

group('positions, haversine and pathDistance', () => {
  const a = { lat: 51.5, lon: -0.1 }
  eq(R.positions([a, [51.6, -0.2], { lat: 91, lon: 0 }, [0, 181], null, { lat: 'x', lon: 1 }, { lat: 1 }]).length, 2, 'only points with a position on the globe')
  ok(R.positions([a])[0] === a, 'an object point is kept as it is')
  eq(R.positions([[51.6, -0.2]]), [{ lat: 51.6, lon: -0.2 }], 'a [lat, lon] pair becomes an object')
  eq(R.positions(null), [], 'nothing → []')
  eq(R.haversine(a, a), 0, 'a point to itself is 0')
  near(R.haversine({ lat: 0, lon: 0 }, { lat: 1, lon: 0 }), (2 * Math.PI * EARTH) / 360, 1e-6, 'a degree of latitude')
  near(R.haversine(a, dest(a, 37, 1234.5)), 1234.5, 1e-6, 'agrees with the destination formula')
  near(R.haversine(a, { lat: 48.85, lon: 2.35 }), R.haversine({ lat: 48.85, lon: 2.35 }, a), 1e-9, 'symmetric')
  eq(R.pathDistance([]), 0, 'no points → 0')
  eq(R.pathDistance([a]), 0, 'one point → 0')
  const b = dest(a, 90, 300)
  const c = dest(b, 0, 400)
  near(R.pathDistance([a, b, c]), 700, 1e-6, 'the sum of the hops')
  near(R.pathDistance([a, null, b, { lat: 200, lon: 0 }, c]), 700, 1e-6, 'points with no position are skipped')
})

group('the encoded polyline: Google’s algorithm, round trip within precision', () => {
  const google = [
    [38.5, -120.2],
    [40.7, -120.95],
    [43.252, -126.453],
  ]
  eq(R.encodePolyline(google), '_p~iF~ps|U_ulLnnqC_mqNvxq`@', "Google's own example")
  eq(R.decodePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@'), google.map(([lat, lon]) => ({ lat, lon })), "Google's example decodes, latitude first")
  eq(R.encodePolyline([]), '', 'no points → ""')
  eq(R.decodePolyline(''), [], '"" → []')
  const rand = rng(7)
  const pts = []
  let p = { lat: -33.86, lon: 151.21 }
  for (let i = 0; i < 500; i++) {
    p = dest(p, rand() * 360, rand() * 400)
    pts.push(p)
  }
  pts.push({ lat: 89.99999, lon: -179.99999 }, { lat: -89.99999, lon: 179.99999 }, { lat: 0, lon: 0 })
  const s = R.encodePolyline(pts)
  const back = R.decodePolyline(s)
  eq(back.length, pts.length, 'every point comes back')
  let worst = 0
  pts.forEach((q, i) => (worst = Math.max(worst, Math.abs(q.lat - back[i].lat), Math.abs(q.lon - back[i].lon))))
  ok(worst <= 0.5e-5 + 1e-12, `round trip within half the precision (worst ${worst})`)
  ok([...s].every((ch) => ch.charCodeAt(0) >= 63 && ch.charCodeAt(0) <= 126), 'ASCII 63 to 126 only')
  ok(!/[/:-]/.test(s), "never a '/', ':' or '-' (the space URI scans and the SQL comment strip are safe)")
  eq(R.encodePolyline(R.decodePolyline(s)), s, 're-encoding the decoded line gives the same string')
  const s4 = R.encodePolyline(pts, 4)
  const back4 = R.decodePolyline(s4, 4)
  let worst4 = 0
  pts.forEach((q, i) => (worst4 = Math.max(worst4, Math.abs(q.lat - back4[i].lat), Math.abs(q.lon - back4[i].lon))))
  ok(worst4 <= 0.5e-4 + 1e-12, `precision 4 round trip within 5e-5 (worst ${worst4})`)
  ok(s4.length < s.length, 'precision 4 is shorter')
  // Malformed strings decode to nothing.
  for (const bad of ['?', '_', '_p~iF~ps|U_', ' abc', 'AĀ', '_p~iF~ps|U_ulLnnqC_mqNvxq', 42, null]) eq(R.decodePolyline(bad), [], `malformed ${JSON.stringify(bad)} → []`)
  // Off the globe → [] (80 degrees at precision 6 reads as 800 at precision 5).
  eq(R.decodePolyline(R.encodePolyline([[80, 0], [80.1, 0]], 6)), [], 'a position off the globe → []')
  ok(R.decodePolyline(R.encodePolyline([[80, 0], [80.1, 0]], 6), 6).length === 2, 'read at its own precision it is fine')
})

group('isRouteShape and isPublicRoute: the lexicon’s #route and nothing else', () => {
  const line = R.encodePolyline([[51.5, -0.1], [51.51, -0.11], [51.52, -0.1]])
  ok(R.isRouteShape({ polyline: line }), 'a private route (no trimmed)')
  ok(R.isRouteShape({ polyline: line, trimmed: 500 }), 'a public route')
  ok(R.isRouteShape({ polyline: line, trimmed: 0 }), 'trimmed 0 is a shape (not a public route)')
  for (const extra of ['t', 'times', 'ele', 'hr', 'points', 'count', 'name', 'startedAt']) ok(!R.isRouteShape({ polyline: line, [extra]: 1 }), `never a route carrying ${extra}`)
  ok(!R.isRouteShape({ polyline: line, trimmed: 500.5 }), 'trimmed is a whole number')
  ok(!R.isRouteShape({ polyline: line, trimmed: -1 }), 'trimmed is 0 or more')
  ok(!R.isRouteShape({ polyline: line, trimmed: '500' }), 'trimmed is a number')
  ok(!R.isRouteShape({ trimmed: 500 }), 'a polyline is required')
  ok(!R.isRouteShape({ polyline: '' }), 'an empty polyline is no route')
  ok(!R.isRouteShape({ polyline: R.encodePolyline([[51.5, -0.1]]) }), 'one point is no route')
  ok(!R.isRouteShape({ polyline: '_p~iF~ps|U_' }), 'a malformed polyline is no route')
  ok(!R.isRouteShape(null) && !R.isRouteShape('x') && !R.isRouteShape([line]), 'not an object, no route')
  const many = Array.from({ length: 601 }, (_, i) => [51.5 + i * 1e-5, -0.1])
  const s601 = R.encodePolyline(many)
  ok(s601.length <= R.ROUTE_MAX_CHARS, '601 small steps fit the characters')
  ok(!R.isRouteShape({ polyline: s601 }), 'but more than 600 points is no route')
  ok(R.isRouteShape({ polyline: R.encodePolyline(many.slice(0, 600)) }), '600 points is a route')
  ok(!R.isRouteShape({ polyline: 'A'.repeat(R.ROUTE_MAX_CHARS + 1) }), 'longer than the lexicon allows is no route')
  ok(R.isPublicRoute({ polyline: line, trimmed: 500 }), 'trimmed 500 → public')
  ok(R.isPublicRoute({ polyline: line, trimmed: 800 }), 'trimmed more → public')
  ok(!R.isPublicRoute({ polyline: line, trimmed: 499 }), 'trimmed less → never public')
  ok(!R.isPublicRoute({ polyline: line }), 'untrimmed → never public')
  ok(!R.isPublicRoute({ polyline: line, trimmed: 500, t: [1] }), 'a full-track key → never public')
})

group('simplify: both ends kept, the path’s own points in order, fits maxPoints', () => {
  const rand = rng(11)
  const pts = []
  let p = { lat: 51.5, lon: -0.1 }
  for (let i = 0; i < 5000; i++) {
    p = dest(p, 60 + Math.sin(i / 40) * 80 + (rand() - 0.5) * 40, 4 + rand() * 4)
    pts.push({ ...p, t: i })
  }
  const index = new Map(pts.map((q, i) => [q, i]))
  for (const max of [500, 80, 10, 2, 1, 0]) {
    const out = R.simplify(pts, { maxPoints: max })
    const want = Math.max(2, max || R.ROUTE_MAX_POINTS)
    ok(out.length <= want && out.length >= 2, `maxPoints ${max}: ${out.length} points, at most ${want}`)
    ok(out[0] === pts[0] && out[out.length - 1] === pts[pts.length - 1], `maxPoints ${max}: both ends kept`)
    const idx = out.map((q) => index.get(q))
    ok(idx.every((i) => i !== undefined), `maxPoints ${max}: only the path's own points`)
    ok(idx.every((i, k) => k === 0 || i > idx[k - 1]), `maxPoints ${max}: in order`)
  }
  ok(R.simplify(pts).length <= R.ROUTE_MAX_POINTS, 'defaults to ROUTE_MAX_POINTS')
  ok(R.simplify(pts, { maxPoints: 500 }).length > 100, 'a wiggly path keeps a good many points')
  const straight = Array.from({ length: 50 }, (_, i) => dest({ lat: 51.5, lon: -0.1 }, 45, i * 20))
  eq(R.simplify(straight).length, 2, 'a straight line is its two ends')
  eq(R.simplify([pts[0]]).length, 1, 'one point stays one point')
  eq(R.simplify([]), [], 'none → []')
  eq(R.simplify([pts[0], null, pts[1]]).length, 2, 'points with no position are left out')
  // A larger tolerance never keeps more.
  ok(R.simplify(pts, { tolerance: 20 }).length <= R.simplify(pts, { tolerance: 2 }).length, 'a larger tolerance keeps fewer')
})

group('trimEnds: nothing within the trim of either end along the path; a short track keeps nothing', () => {
  const track = loop(DOOR, 8000, 1600)
  const cum = cumulative(track)
  const total = cum[cum.length - 1]
  for (const jitter of [0, 5]) {
    const kept = R.trimEnds(track, 500, { jitter })
    ok(kept.length > 100, `jitter ${jitter}: a good part of the loop is kept (${kept.length})`)
    const index = new Map(track.map((q, i) => [q, i]))
    const idx = kept.map((q) => index.get(q))
    ok(idx.every((i) => i !== undefined), `jitter ${jitter}: the track's own points, never moved or made up`)
    ok(idx.every((i, k) => k === 0 || i === idx[k - 1] + 1), `jitter ${jitter}: contiguous`)
    ok(idx.every((i) => cum[i] >= 500 && total - cum[i] >= 500), `jitter ${jitter}: every kept point at least 500 m along the path from each end`)
    // Unfiltered, the cut stops at the first point past 500 m; the wander
    // filter only ever cuts more, by about a hop or two.
    const slack = jitter ? 2 * jitter + 10 : 0
    ok(cum[idx[0] - 1] < 500 + slack && total - cum[idx[idx.length - 1] + 1] < 500 + slack, `jitter ${jitter}: and no more than that is cut (to within ${slack} m)`)
  }
  // The trim on a path with wander at the door: the filtered path never cuts less.
  const rand = rng(3)
  const wobbly = [...wander(DOOR, 30, 120, rand, T0 - 200000), ...track]
  const wcum = cumulative(wobbly)
  const wtotal = wcum[wcum.length - 1]
  const kept = R.trimEnds(wobbly, 500, { jitter: 5 })
  const windex = new Map(wobbly.map((q, i) => [q, i]))
  ok(
    kept.every((q) => wcum[windex.get(q)] >= 500 && wtotal - wcum[windex.get(q)] >= 500),
    'with wander: every kept point at least 500 m along the raw path from each end',
  )
  ok(R.trimEnds(wobbly, 500, { jitter: 5 }).length <= R.trimEnds(wobbly, 500).length, 'the wander filter only ever cuts more')
  // Short tracks.
  const line = (m) => Array.from({ length: 101 }, (_, i) => dest(DOOR, 90, (m * i) / 100))
  eq(R.trimEnds(line(1000), 500), [], 'a 1000 m track keeps nothing (no longer than twice the trim)')
  eq(R.trimEnds(line(990), 500), [], 'a 990 m track keeps nothing')
  ok(R.trimEnds(line(1100), 500).length >= 2, 'an 1100 m track keeps its middle')
  eq(R.trimEnds([DOOR], 500), [], 'one point keeps nothing')
  eq(R.trimEnds(line(500), 0).length, 101, 'a cut of 0 keeps the whole track')
  eq(R.trimEnds(line(3000), 2000), [], 'a cut longer than half the track keeps nothing')
})

group('clearOfEnds: the ends cut back until clear of the start and end as the crow flies', () => {
  const track = loop(DOOR, 8000, 1600)
  const kept = R.clearOfEnds(track, [track[0], track[track.length - 1]], 505)
  ok(kept.length > 100, 'a good part is kept')
  ok(R.haversine(kept[0], DOOR) >= 505 && R.haversine(kept[kept.length - 1], DOOR) >= 505, 'first and last at least 505 m from the door')
  ok(R.haversine(track[track.indexOf(kept[0]) - 1], DOOR) < 505, 'no more is cut than needed')
  const index = new Map(track.map((q, i) => [q, i]))
  ok(kept.every((q, k) => k === 0 || index.get(q) === index.get(kept[k - 1]) + 1), 'contiguous, the track’s own points')
  // A pass near the door mid-way is kept (the open question): out 2 km, back past the door, out 2 km.
  const out = Array.from({ length: 201 }, (_, i) => dest(DOOR, 0, i * 10))
  const back = Array.from({ length: 401 }, (_, i) => dest(out[200], 180, i * 10))
  const kept2 = R.clearOfEnds([...out, ...back.slice(1)], [DOOR, back[400]], 500)
  ok(kept2.some((q) => R.haversine(q, DOOR) < 50), 'a pass by the door mid-way is not cut')
  eq(R.clearOfEnds([DOOR, dest(DOOR, 0, 100)], [DOOR], 500), [], 'nothing clear → []')
})

group('a line made to take for ever is given up on, and every other is as it was', () => {
  // Split at its last point every time: a zigzag whose swing only grows.
  const zigzag = (n) => Array.from({ length: n }, (_, i) => ({ lat: 51.5 + (i % 2 ? 1 : -1) * 0.0001 * (1 + i / 40), lon: -0.1 + i * 0.000001, t: i * 1000 }))
  const timed = (fn) => {
    const at = performance.now()
    const out = fn()
    return { out, ms: performance.now() - at }
  }
  const long = zigzag(60000)
  const a = timed(() => R.simplify(long))
  ok(a.ms < 20000, `60,000 zigzags are simplified in seconds (${Math.round(a.ms)} ms)`)
  eq(a.out.length, 500, 'to as many points as a route may have')
  ok(a.out[0] === long[0] && a.out[499] === long[59999], 'both ends kept')
  const index = new Map(long.map((q, i) => [q, i]))
  ok(a.out.every((q, k) => k === 0 || index.get(q) > index.get(a.out[k - 1])), 'the line’s own points, in order')
  ok(a.out.every((q, k) => k === 0 || Math.abs(index.get(q) - index.get(a.out[k - 1]) - 59999 / 499) <= 1), 'evenly along it')
  // Points that all say one time are all ends.
  const still = loop(DOOR, 60000, 24000).map((q) => ({ ...q, t: 1000 }))
  const b = timed(() => R.storedRoute(still, 'public'))
  ok(b.ms < 20000, `24,000 points of one time are answered in seconds (${Math.round(b.ms)} ms)`)
  eq(b.out, null, 'and a public line that can’t be shown clear of them isn’t kept')
  // A day at a point a second is nowhere near either.
  const day = loop(DOOR, 200000, 86400)
  const c = timed(() => R.storedRoute(day, 'public'))
  ok(R.isPublicRoute(c.out) && R.decodePolyline(c.out.polyline).length > 100, `a day’s walk keeps its route (${Math.round(c.ms)} ms)`)
})

group('the trim measure itself catches an untrimmed line (so the checks below can fail)', () => {
  const track = loop(DOOR, 10000, 2000)
  const whole = R.storedRoute(track, 'private').polyline
  const w = trimReading(track, whole, { crow: 'all' })
  ok(w.off === 0 && w.worstAlong < 1 && w.worstCrow < 1, `a whole line reads as touching the door (${w.worstAlong.toFixed(2)} m)`)
  const cum = cumulative(track)
  const short = R.encodePolyline(track.filter((_, i) => cum[i] >= 450 && cum[cum.length - 1] - cum[i] >= 450))
  const r = trimReading(track, short, { crow: 'all' })
  ok(r.worstAlong < 500 && r.worstAlong >= 449, `a line cut 450 m reads 450 m along (${r.worstAlong.toFixed(1)} m)`)
  const elsewhere = R.encodePolyline([dest(DOOR, 0, 5000), dest(DOOR, 0, 6000)])
  ok(trimReading(track, elsewhere).off === 2, 'points off the path are counted as off it')
})

group('storedRoute: the only route a caller writes (public trimmed, private whole, off nothing)', () => {
  const track = loop(DOOR, 10000, 2000)
  const pub = R.storedRoute(track, 'public')
  ok(pub && R.isPublicRoute(pub), 'public → a trimmed route')
  eq(Object.keys(pub), ['polyline', 'trimmed'], 'public: exactly polyline and trimmed')
  eq(pub.trimmed, R.ROUTE_TRIM_METRES, 'trimmed says 500')
  ok(pub.polyline.length <= R.ROUTE_MAX_CHARS, 'within the lexicon’s characters')
  ok(R.decodePolyline(pub.polyline).length <= R.ROUTE_MAX_POINTS, 'at most 500 points')
  assertTrimmed(track, pub.polyline, { crow: 'all', what: 'a 10 km loop, public' })
  const priv = R.storedRoute(track, 'private')
  ok(priv && R.isRouteShape(priv) && !R.isPublicRoute(priv), 'private → a whole route, never one that reads as public')
  eq(Object.keys(priv), ['polyline'], 'private: the polyline alone')
  const dec = R.decodePolyline(priv.polyline)
  ok(R.haversine(dec[0], track[0]) < 1 && R.haversine(dec[dec.length - 1], track[track.length - 1]) < 1, 'private keeps the whole line, ends and all')
  for (const off of [null, undefined, 'off', 'unlisted', 'Public', true]) eq(R.storedRoute(track, off), null, `${JSON.stringify(off)} → no route`)
  ok(!/"t"|"ele"|"hr"|"cad"/.test(JSON.stringify([pub, priv])), 'nothing of the full track rides along (no times, heights or heart rate)')
  // Same input, same output.
  eq(R.storedRoute(track, 'public'), pub, 'deterministic')
  // Short and still tracks.
  const line = (m, n = 200) => Array.from({ length: n + 1 }, (_, i) => dest(DOOR, 90, (m * i) / n))
  eq(R.storedRoute(line(1000), 'public'), null, 'a 1000 m track keeps no public route')
  ok(R.storedRoute(line(1000), 'private') != null, 'a 1000 m track keeps a private one')
  ok(R.storedRoute(line(3000), 'public') != null, 'a 3 km out-and-gone keeps a public one')
  assertTrimmed(line(3000), R.storedRoute(line(3000), 'public').polyline, { crow: 'all', what: 'a 3 km line, public' })
  const still = Array.from({ length: 50 }, (_, i) => ({ ...DOOR, t: T0 + i * 1000 }))
  eq(R.storedRoute(still, 'public'), null, 'a track that never moves keeps no public route')
  eq(R.storedRoute(still, 'private'), null, 'nor a private one (an indoor workout)')
  eq(R.storedRoute([DOOR], 'private'), null, 'one point → nothing')
  eq(R.storedRoute([], 'public'), null, 'no points → nothing')
  // A loop that never goes 505 m from its door keeps no public route (1.5 km
  // round is 477 m across), though it is longer than twice the trim.
  eq(R.storedRoute(loop(DOOR, 1500, 300), 'public'), null, 'a 1.5 km loop (never 500 m from the door) keeps no public route')
  ok(R.storedRoute(loop(DOOR, 1500, 300), 'private') != null, 'it keeps a private one')
  const small = loop(DOOR, 2500, 500)
  const smallPub = R.storedRoute(small, 'public')
  ok(smallPub && R.isPublicRoute(smallPub), 'a 2.5 km loop (796 m across) keeps its far side')
  if (smallPub) assertTrimmed(small, smallPub.polyline, { crow: 'all', what: 'a 2.5 km loop, public' })
  // Wander at the door: up to a 60 m box, the first stored point is still 500 m away.
  for (const box of [10, 30, 60]) {
    const rand = rng(100 + box)
    const wob = [...wander(DOOR, box, 120, rand, T0 - 200000), ...loop(DOOR, 10000, 2000), ...wander(DOOR, box, 60, rand, T0 + 10100000)]
    const r = R.storedRoute(wob, 'public')
    ok(r && R.isPublicRoute(r), `wander in a ${box} m box: still a public route`)
    if (r) assertTrimmed(wob, r.polyline, { crow: 'all', what: `wander in a ${box} m box` })
  }
  // A big track: 50,000 points still fits, simplified.
  const rand = rng(5)
  const big = []
  let p = { ...DOOR }
  for (let i = 0; i < 50000; i++) {
    p = dest(p, (i / 50) % 360 + (rand() - 0.5) * 30, 3)
    big.push(p)
  }
  const bigPub = R.storedRoute(big, 'public')
  ok(bigPub && bigPub.polyline.length <= R.ROUTE_MAX_CHARS && R.decodePolyline(bigPub.polyline).length <= R.ROUTE_MAX_POINTS, '50,000 points: a route that fits')
  if (bigPub) assertTrimmed(big, bigPub.polyline, { crow: 'ends', what: '50,000 points, public' })
  // Wild jumps (the worst case for characters) still fit the lexicon.
  const jumps = Array.from({ length: 2000 }, () => ({ lat: (rand() - 0.5) * 160, lon: (rand() - 0.5) * 340 }))
  const jp = R.storedRoute(jumps, 'private')
  ok(jp && jp.polyline.length <= R.ROUTE_MAX_CHARS && R.isRouteShape(jp), 'wild jumps: fewer points so it fits the characters')
  // [lat, lon] pairs are read too.
  ok(R.storedRoute(track.map((q) => [q.lat, q.lon]), 'public')?.polyline === pub.polyline, '[lat, lon] pairs give the same route')
})

group('the constants of the trim against bad fixes, and of one workout from two sources', () => {
  eq(R.ROUTE_JITTER_METRES, 5, 'GPS wander under 5 m is not distance')
  eq(R.ROUTE_SPIKE_SPEED, 30, 'a hop faster than 30 m/s is a bad fix')
  eq([R.ROUTE_SPIKE_METRES, R.ROUTE_SPIKE_FACTOR], [200, 20], 'a hop over 200 m and 20 times the median is a bad fix')
  eq(R.ROUTE_SPIKE_GAP, 300, 'a gap over 300 s cuts the track')
  eq(R.ROUTE_SPIKE_SHARE, 0.1, 'a piece of at most a tenth of the points is dropped')
  eq([R.ROUTE_END_POINTS, R.ROUTE_END_SECONDS], [10, 30], 'the door is the first and last 10 points and 30 s')
  eq([R.SAME_WORKOUT_SECONDS, R.SAME_WORKOUT_RATIO], [60, 0.02], 'the same workout: within 60 s and 2 %')
})

group('inTimeOrder: a stable sort by time when every point has one', () => {
  const a = { lat: 1, lon: 1, t: 1000 }
  const b = { lat: 2, lon: 2, t: 2000 }
  const c = { lat: 3, lon: 3, t: 3000 }
  const inOrder = [a, b, c]
  ok(R.inTimeOrder(inOrder) === inOrder, 'already in order: the same array')
  const shuffled = [c, a, b]
  const sorted = R.inTimeOrder(shuffled)
  eq(sorted.map((p) => p.t), [1000, 2000, 3000], 'out of order: sorted by t')
  ok(sorted !== shuffled && shuffled[0] === c, '…a new array, the input untouched')
  const tie = [{ ...b, id: 'x' }, a, { ...b, id: 'y' }]
  eq(R.inTimeOrder(tie).map((p) => p.id ?? '-'), ['-', 'x', 'y'], 'two at one time keep their order')
  const untimed = [c, { lat: 4, lon: 4 }, a]
  ok(R.inTimeOrder(untimed) === untimed, 'any point without a time: the list as it is')
  eq(R.inTimeOrder(null), [], 'not a list: none')
})

group('sameDistance: within 2 % of the larger, both above 0', () => {
  ok(R.sameDistance(10000, 9800), '200 m of 10 km: the same (2 %, inclusive)')
  ok(R.sameDistance(9800, 10000), '…either way round')
  ok(!R.sameDistance(10000, 9799), 'just over 2 %: not')
  ok(!R.sameDistance(10000, 0) && !R.sameDistance(null, 10000) && !R.sameDistance(undefined, undefined), 'no distance on either: never the same distance')
  ok(R.sameDistance(10000, 9600, 0.05) && !R.sameDistance(10000, 9600), 'a ratio of its own')
})

// A one-way run `km` east of `home`, a point every `step` m, `dt` s apart (null: untimed), wiggling `wiggle` degrees.
const HOME = { lat: 51.5, lon: -0.1 }
function oneWay({ km = 6, step = 8, dt = 3, bearing = 90, wiggle = 0 } = {}) {
  const out = []
  const k = Math.round((km * 1000) / step)
  let p = { ...HOME }
  for (let i = 0; i <= k; i++) {
    out.push({ ...p, ...(dt != null ? { t: T0 + i * dt * 1000 } : {}) })
    p = dest(p, bearing + (wiggle ? Math.sin(i / 15) * wiggle : 0), step)
  }
  return out
}
const north = (p, m) => dest(p, 0, m)

// The least distance along the TRUE track (no bad fixes) from either end of
// a point on it (within 3 m of one of its points); Infinity off it.
function alongTrue(track, q) {
  const cum = cumulative(track)
  const total = cum[cum.length - 1]
  let best = Infinity
  for (let i = 0; i < track.length; i++) if (R.haversine(track[i], q) <= 3) best = Math.min(best, cum[i], total - cum[i])
  return best
}

// Every decoded point of a public route is at least 500 m from the TRUE door
// and the TRUE destination, as the crow flies and along the path.
function assertClearOfTrueEnds(what, real, route) {
  ok(!!route && R.isPublicRoute(route), `${what}: a public route`)
  if (!route) return
  const dec = R.decodePolyline(route.polyline)
  const door = real[0]
  const dst = real[real.length - 1]
  const crow = Math.min(...dec.map((d) => Math.min(R.haversine(d, door), R.haversine(d, dst))))
  const along = Math.min(...dec.map((d) => alongTrue(real, d)))
  ok(crow >= R.ROUTE_TRIM_METRES, `${what}: as the crow flies (nearest ${crow.toFixed(0)} m)`)
  ok(along >= R.ROUTE_TRIM_METRES, `${what}: along the path (nearest ${along.toFixed(0)} m)`)
}

group('despike: a bad fix at either end is dropped, the rest kept as it is', () => {
  const real = oneWay({ km: 3, wiggle: 20 })
  eq(R.despike(real), real, 'a clean track: every point')
  ok(R.despike(real)[0] === real[0], '…the track’s own points')
  const t = (s) => ({ t: real[0].t + s * 1000 })
  const te = (s) => ({ t: real[real.length - 1].t + s * 1000 })
  eq(R.despike([{ ...north(HOME, 2000), ...t(-1) }, ...real]), real, 'a stale first fix 2 km off: dropped')
  eq(R.despike([...real, { ...north(real[real.length - 1], 1000), ...te(1) }]), real, 'a bad last fix 1 km off: dropped')
  const stale = north(HOME, 1500)
  eq(R.despike([...Array.from({ length: 5 }, (_, i) => ({ ...stale, ...t(i - 5) })), ...real]), real, 'a stale cluster of 5 points 1.5 km off: dropped')
  eq(R.despike([{ ...north(HOME, 150), ...t(-3600) }, ...real]), real, 'a fix 150 m off an hour early (over the gap): dropped')
  eq(R.despike([{ ...north(HOME, 150), ...t(-1) }, ...real]), real, 'a fix 150 m off a second early (faster than 30 m/s): dropped')
  const untimed = real.map(({ t: _t, ...p }) => p)
  eq(R.despike([north(HOME, 2000), ...untimed]), untimed, 'untimed: a hop over 200 m and 20 times the median, dropped')
  ok(R.despike([north(HOME, 150), ...untimed]).length === untimed.length + 1, 'untimed, 150 m: kept (only the trim’s end marks guard it)')
  // A piece past an end's share is a part of the workout, never dropped.
  const half = Math.floor(real.length / 2)
  const jumped = [...real.slice(0, half), ...real.slice(half).map((p) => ({ ...north(p, 2000), t: p.t }))]
  eq(R.despike(jumped).length, jumped.length, 'a jump mid-way (more than a tenth either side): nothing dropped')
  eq(R.despike([real[0], real[1]]), [real[0], real[1]], 'fewer than three points: as they are')
  eq(R.despike([{ lat: 'x' }, real[0], null]), [real[0]], 'only points with a position')
})

group('storedRoute (public) against bad fixes: never within 500 m of the TRUE door or destination', () => {
  for (const dt of [3, 1, null]) {
    const tag = dt == null ? 'untimed' : `${dt} s`
    const real = oneWay({ dt, wiggle: 20 })
    const tb = (i, s) => (dt != null ? { t: real[i].t + s * 1000 } : {})
    const last = real.length - 1
    const check = (what, input) => assertClearOfTrueEnds(`[${tag}] ${what}`, real, R.storedRoute(input, 'public'))
    check('a clean 6 km one way', real)
    for (const off of [100, 200, 300, 400, 2000, 3000]) {
      check(`a stale first fix ${off} m off`, [{ ...north(HOME, off), ...tb(0, -1) }, ...real])
      check(`a bad last fix ${off} m off`, [...real, { ...north(real[last], off), ...tb(last, 1) }])
    }
    check('a (0,0) first point', [{ lat: 0, lon: 0, ...tb(0, -1) }, ...real])
    check('a (0,0) last point', [...real, { lat: 0, lon: 0, ...tb(last, 1) }])
    check('(0,0) at both ends', [{ lat: 0, lon: 0, ...tb(0, -1) }, ...real, { lat: 0, lon: 0, ...tb(last, 1) }])
    const stale = north(HOME, 1500)
    check('a stale cluster of 5 points 1.5 km off', [...Array.from({ length: 5 }, (_, i) => ({ ...stale, ...tb(0, i - 5) })), ...real])
    check('a fix 150 m off stamped an hour early', [{ ...north(HOME, 150), ...tb(0, -3600) }, ...real])
    check('both ends 2 km off', [{ ...north(HOME, 2000), ...tb(0, -1) }, ...real, { ...north(real[last], -2000), ...tb(last, 1) }])
    if (dt != null) {
      const conv = Array.from({ length: 20 }, (_, i) => ({ ...north(HOME, 300 - i * 15), t: real[0].t - (20 - i) * 1000 }))
      check('a slow convergence from 300 m', [...conv, ...real])
    }
  }
  // The private route is the whole line from the first real point (a (0,0) one is no position).
  const real = oneWay({ wiggle: 20 })
  const priv = R.decodePolyline(R.storedRoute([{ lat: 0, lon: 0, t: real[0].t - 1000 }, ...real], 'private').polyline)
  ok(R.haversine(priv[0], real[0]) < 1 && R.haversine(priv[priv.length - 1], real[real.length - 1]) < 1, 'private: the whole line, from the first real point to the last')
})

group('the readers: segments out of time order, and (0,0), give the run itself', () => {
  const real = oneWay({ wiggle: 20 })
  const half = Math.floor(real.length / 2)
  const seg = (s) => `<trkseg>${s.map((p) => `<trkpt lat="${p.lat.toFixed(7)}" lon="${p.lon.toFixed(7)}"><time>${new Date(p.t).toISOString()}</time></trkpt>`).join('')}</trkseg>`
  const gpx = (segs) => `<?xml version="1.0"?><gpx version="1.1" creator="x" xmlns="http://www.topografix.com/GPX/1/1"><trk><type>running</type>${segs.join('')}</trk></gpx>`
  const outOfOrder = R.previewWorkouts(R.parseGpx(gpx([seg(real.slice(half)), seg(real.slice(0, half))])), { sport: 'run', routes: 'public' })[0]
  const inOrder = R.previewWorkouts(R.parseGpx(gpx([seg(real.slice(0, half)), seg(real.slice(half))])), { sport: 'run', routes: 'public' })[0]
  eq([outOfOrder.summary.startedAt, outOfOrder.summary.endedAt], [new Date(real[0].t).toISOString(), new Date(real[real.length - 1].t).toISOString()], 'trksegs out of time order: startedAt and endedAt the earliest and latest')
  near(outOfOrder.summary.distance, R.pathDistance(real) - R.haversine(real[half - 1], real[half]), 1, '…the distance within the segments')
  eq(outOfOrder.rkey, inOrder.rkey, '…the same rkey as in order')
  eq(outOfOrder.route.polyline, inOrder.route.polyline, '…the same route as in order')
  assertClearOfTrueEnds('GPX segments out of order', real, outOfOrder.route)
  // (0,0) first: GPX.
  const zero = [{ lat: 0, lon: 0, t: real[0].t - 1000 }, ...real]
  const zeroGpx = `<?xml version="1.0"?><gpx version="1.1"><trk><type>running</type><trkseg>${zero.map((p) => `<trkpt lat="${p.lat}" lon="${p.lon}"><time>${new Date(p.t).toISOString()}</time></trkpt>`).join('')}</trkseg></trk></gpx>`
  const z = R.previewWorkouts(R.parseGpx(zeroGpx), { sport: 'run', routes: 'public' })[0]
  near(z.summary.distance, R.pathDistance(real), 1, 'parseGpx drops (0,0): the distance is the run’s, not some 5,700 km')
  eq(z.summary.startedAt, new Date(real[0].t).toISOString(), '…it started at the first real point')
  assertClearOfTrueEnds('GPX (0,0) first', real, z.route)
  // FIT: a stale first fix, a bad last fix, a (0,0) record.
  const isoT = (ms) => new Date(ms).toISOString()
  for (const [what, recs] of [
    ['FIT stale first fix 2 km off', [{ ...north(HOME, 2000), t: real[0].t - 1000 }, ...real]],
    ['FIT bad last fix 1 km off', [...real, { ...north(real[real.length - 1], 1000), t: real[real.length - 1].t + 1000 }]],
    ['FIT (0,0) first', [{ lat: 0, lon: 0, t: real[0].t - 1000 }, ...real]],
  ]) {
    const start = recs[0].t
    const end = recs[recs.length - 1].t
    const bytes = R.encodeFitForTest({
      fileId: { type: 4, manufacturer: 1, product: 1, serialNumber: 12345, timeCreated: isoT(start) },
      records: recs.map((p) => ({ time: isoT(p.t), lat: p.lat, lon: p.lon })),
      sessions: [{ start: isoT(start), time: isoT(end), sport: 1, elapsed: (end - start) / 1000, timer: (end - start) / 1000 }],
      activity: { time: isoT(end), sessions: 1 },
    })
    const w = R.previewWorkouts(R.parseFit(bytes), { sport: 'run', routes: 'public' })[0]
    if (what === 'FIT (0,0) first') near(w.summary.distance, R.pathDistance(real), 1, 'parseFit drops (0,0): the distance is the run’s')
    assertClearOfTrueEnds(what, real, w.route)
  }
})

group('coarseRoute: the OG card’s line, from a stored public polyline, under 600 characters', () => {
  // A 500-point line, as long as a stored one may be.
  const rand = rng(21)
  const raw = []
  let p = { lat: 40.7, lon: -74.0 }
  for (let i = 0; i < 500; i++) {
    p = dest(p, rand() * 360, 50 + rand() * 150)
    raw.push(p)
  }
  const line500 = R.encodePolyline(raw)
  eq(R.decodePolyline(line500).length, 500, 'the line has 500 points')
  const c = R.coarseRoute(line500)
  ok(typeof c === 'string' && c.length > 0 && c.length < R.OG_ROUTE_MAX_CHARS, `under 600 characters (${c?.length})`)
  ok(R.decodePolyline(c, 4).length >= 2 && R.decodePolyline(c, 4).length <= 80, 'at most 80 points at precision 4')
  ok([...c].every((ch) => ch.charCodeAt(0) >= 63 && ch.charCodeAt(0) <= 126), 'ASCII 63 to 126 (the URL encodes it)')
  ok(encodeURIComponent(c).length < 1800, 'encoded for a URL, well under the edge limit')
  ok(R.coarseRoute(line500, { maxChars: 120 }).length <= 120, 'maxChars is kept, fewer points if needed')
  ok(R.decodePolyline(R.coarseRoute(line500, { maxPoints: 20 }), 4).length <= 20, 'maxPoints is kept')
  // From a real stored route: still clear of the original ends.
  const track = loop(DOOR, 12000, 3000)
  const pub = R.storedRoute(track, 'public')
  const coarse = R.coarseRoute(pub.polyline)
  ok(coarse && coarse.length < R.OG_ROUTE_MAX_CHARS, 'a stored loop’s coarse line')
  assertTrimmed(track, coarse, { precision: 4, tol: 10, crow: 'all', what: 'the coarse line of a 12 km loop' })
  for (const bad of ['', '?', '_p~iF~ps|U_', null, 7]) eq(R.coarseRoute(bad), null, `malformed ${JSON.stringify(bad)} → null`)
  eq(R.coarseRoute(R.encodePolyline([DOOR, dest(DOOR, 0, 30)])), null, 'a line shorter than its extra cut → null')
})

group('routeBounds and projectRoute: equirectangular, the aspect kept, fits the box, y down', () => {
  // A 2 km east by 1 km north rectangle, from its south-west corner.
  // Built on latitude and longitude (a great circle heading east drifts south).
  const sw = { lat: 51.5, lon: -0.1 }
  const dLat = 1000 / EARTH / RAD
  const dLon = 2000 / (EARTH * Math.cos((51.5 + dLat / 2) * RAD)) / RAD
  const se = { lat: 51.5, lon: -0.1 + dLon }
  const ne = { lat: 51.5 + dLat, lon: -0.1 + dLon }
  const nw = { lat: 51.5 + dLat, lon: -0.1 }
  const rect = []
  const edge = (a, b, n) => {
    for (let i = 0; i < n; i++) rect.push({ lat: a.lat + ((b.lat - a.lat) * i) / n, lon: a.lon + ((b.lon - a.lon) * i) / n })
  }
  edge(sw, se, 40)
  edge(se, ne, 20)
  edge(ne, nw, 40)
  edge(nw, sw, 20)
  rect.push({ ...sw })
  const b = R.routeBounds(rect)
  near(b.minLat, 51.5, 1e-9, 'minLat')
  near(b.minLon, -0.1, 1e-9, 'minLon')
  near(b.maxLat, nw.lat, 1e-9, 'maxLat')
  near(b.maxLon, se.lon, 1e-9, 'maxLon')
  eq(R.routeBounds([]), null, 'no points → null')
  eq(R.routeBounds(R.encodePolyline(rect)).minLat, 51.5, 'a polyline is read too')
  const pr = R.projectRoute(rect, { width: 300, height: 300, pad: 10, decimals: 3 })
  eq(pr.viewBox, '0 0 300 300', 'viewBox')
  eq([pr.width, pr.height], [300, 300], 'width and height')
  near(pr.box.width, 280, 0.01, 'the wide side fills the box less the pad')
  near(pr.box.width / pr.box.height, 2, 0.02, 'the aspect kept (2 km by 1 km)')
  near(pr.box.x, 10, 0.01, 'left at the pad')
  near(pr.box.y + pr.box.height / 2, 150, 0.01, 'centred vertically')
  const coords = [...pr.d.matchAll(/[ML](-?[\d.]+) (-?[\d.]+)/g)].map((m) => [Number(m[1]), Number(m[2])])
  ok(pr.d.startsWith('M') && coords.length >= 4, 'an SVG path: M then L')
  ok(coords.every(([x, y]) => x >= 10 - 0.01 && x <= 290 + 0.01 && y >= 10 - 0.01 && y <= 290 + 0.01), 'every point inside the box less the pad')
  ok(coords.every(([x, y]) => x >= pr.box.x - 0.01 && x <= pr.box.x + pr.box.width + 0.01 && y >= pr.box.y - 0.01 && y <= pr.box.y + pr.box.height + 0.01), 'and inside its own box')
  near(pr.start.x, pr.box.x, 0.01, 'the start (south-west) is left')
  near(pr.start.y, pr.box.y + pr.box.height, 0.01, 'and bottom: y down, north up')
  eq(pr.end, pr.start, 'a closed loop ends where it starts')
  const northY = Math.min(...coords.map((c) => c[1]))
  near(northY, pr.box.y, 0.01, 'the north edge is the top')
  // Tall into wide.
  const tall = [sw, dest(sw, 0, 3000), dest(dest(sw, 0, 3000), 90, 500)]
  const pt = R.projectRoute(tall, { width: 300, height: 100 })
  near(pt.box.height, 100, 0.1, 'a tall route fills the height')
  near(pt.box.width / pt.box.height, 500 / 3000, 0.01, 'and keeps its aspect')
  near(pt.box.x + pt.box.width / 2, 150, 0.1, 'centred across')
  // A polyline in, the same drawing out.
  const s = R.encodePolyline(rect)
  eq(R.projectRoute(s, { width: 120, height: 80, pad: 4 }), R.projectRoute(R.decodePolyline(s), { width: 120, height: 80, pad: 4 }), 'a polyline projects as its points')
  eq(R.projectRoute([sw]), null, 'one point → null')
  eq(R.projectRoute([sw, { ...sw }]), null, 'one place → null')
  eq(R.projectRoute('?'), null, 'a malformed polyline → null')
  // A line due east (no height) still draws, centred.
  const flat = R.projectRoute([sw, se], { width: 100, height: 50 })
  near(flat.box.width, 100, 0.1, 'a line due east fills the width')
  near(flat.start.y, 25, 0.1, 'centred vertically')
  ok(!/-0(?![.\d])/.test(R.projectRoute(rect, { width: 64, height: 64, pad: 2 }).d), 'never prints -0')
})

// ---- reading files ------------------------------------------------------------------------

group('parseGpx: tracks, segments, extensions, pauses; the summary worked out by hand', () => {
  const run = pausedRun()
  const ride = Array.from({ length: 50 }, (_, i) => ({ ...dest({ lat: 51.6, lon: -0.3 }, 0, i * 70), t: Date.parse('2026-10-18T09:00:00Z') + i * 10000, ele: null, hr: null, cad: null }))
  const text = gpxText({
    name: 'Saturday &amp; Sunday',
    time: Date.parse('2026-10-18T12:00:00Z'),
    tracks: [
      { name: 'Morning run &amp; coffee &#8217;n&#x27;', type: 'running', segs: [run.seg1, run.seg2] },
      { name: 'Ride', type: 'cycling', segs: [ride] },
      { name: 'Coded', type: '9', segs: [ride.slice(0, 5)] },
    ],
  })
  const g = R.parseGpx(text)
  eq(g.format, 'gpx', 'format')
  eq(g.name, 'Saturday & Sunday', 'the metadata name, entities decoded')
  eq(g.time, '2026-10-18T12:00:00.000Z', 'the metadata time')
  eq(g.workouts.length, 3, 'one workout per trk (the CDATA and the comment hold none)')
  const w = g.workouts[0]
  eq(w.name, 'Morning run & coffee ’n\'', 'the trk name, entities decoded')
  eq([w.sport, w.sourceSport], ['run', 'running'], 'the type → run')
  eq(w.points.length, run.all.length, 'every trkpt, both segments')
  eq([w.points[0].seg, w.points[run.seg1.length - 1].seg, w.points[run.seg1.length].seg], [0, 0, 1], 'seg numbers the trksegs')
  near(w.points[3].lat, run.all[3].lat, 1e-7, 'lon before lat is read')
  near(w.points[1].lon, run.all[1].lon, 1e-7, "single-quoted attributes are read")
  eq([w.points[5].hr, w.points[5].cad], [run.all[5].hr, 85], 'the TrackPointExtension’s hr and cad')
  eq(w.points[5].t, run.all[5].t, 'the time')
  near(w.points[70].ele, 21, 1e-9, 'the height')
  eq(w.startedAt, isoOf(run.all[0].t), 'startedAt is the first point’s time')
  eq(w.endedAt, isoOf(run.all[run.all.length - 1].t), 'endedAt is the last’s')
  eq([w.totals, w.laps], [null, []], 'GPX holds no totals or laps')
  eq([g.workouts[1].sport, g.workouts[2].sport, g.workouts[2].sourceSport], ['ride', null, '9'], 'cycling → ride; a numeric type → no sport')

  const s = R.summarise(w)
  near(s.distance, 159 * 30 + 30 * 30, 0.5, 'distance: within each segment only (not the 200 m gap)')
  near(s.distance, R.pathDistance(w.points.slice(0, run.seg1.length)) + R.pathDistance(w.points.slice(run.seg1.length)), 1e-6, 'distance is the path within segments')
  eq(s.moving, 990 + 400 + 5 + 200 + 300, 'moving: the 60 s stop and the gap left out, the 5 s stop kept')
  near(s.elevation, 30, 1e-9, 'elevation: the 30 m climb, the ±0.8 m noise never counted')
  const hrs = run.all.map((q) => q.hr)
  near(s.hr, hrs.reduce((a, b) => a + b, 0) / hrs.length, 1e-9, 'hr: the mean')
  eq(s.hrMax, Math.max(...hrs), 'hrMax: the most')
  eq([s.cadence, s.cadenceUnit], [170, 'spm'], 'a run’s strides a minute doubled to steps')
  eq(s.calories, null, 'no calories in a GPX')
  eq([s.sport, s.sportNamed, s.points], ['run', true, run.all.length], 'its sport, named, and how many points')
  eq([s.startedAt, s.endedAt], [w.startedAt, w.endedAt], 'its times')
  const sr = R.summarise(g.workouts[1])
  eq([sr.sport, sr.cadence, sr.cadenceUnit, sr.hr, sr.hrMax, sr.elevation], ['ride', null, null, null, null, null], 'a ride with no extensions: none of those figures')
  near(sr.distance, 49 * 70, 0.5, 'the ride’s distance from its path')
  eq(sr.moving, 490, 'its moving time from its times')
  eq(R.summarise(g.workouts[2]).sportNamed, false, 'a numeric type names no sport')

  // GPX 1.0's top-level time, a prefixed root, self-closing points.
  const g10 = R.parseGpx('<gpx:gpx version="1.0" xmlns:gpx="x"><gpx:time>2026-10-01T06:00:00Z</gpx:time><gpx:trk><gpx:trkseg><gpx:trkpt lat="1" lon="2"/><gpx:trkpt lat="1.001" lon="2"/></gpx:trkseg></gpx:trk></gpx:gpx>')
  eq(g10.time, '2026-10-01T06:00:00.000Z', 'GPX 1.0’s top-level time')
  eq(g10.workouts[0].points.length, 2, 'self-closing trkpts, a prefixed root')
  eq(g10.workouts[0].startedAt, null, 'no times → no start')
  // A rte with no trk.
  const rte = R.parseGpx('<gpx><rte><name>Plan</name><rtept lat="51.5" lon="-0.1"></rtept><rtept lat="51.6" lon="-0.1"></rtept></rte></gpx>')
  eq([rte.workouts.length, rte.workouts[0].name, rte.workouts[0].points.length], [1, 'Plan', 2], 'a file of routes alone gives its routes')
  eq(R.importProblem(R.summarise(rte.workouts[0])), 'no-start', 'which can’t be imported: no time to key them by')
  // A trk wins over a rte.
  eq(R.parseGpx(`<gpx><rte><rtept lat="1" lon="1"/></rte><trk><trkseg>${gpxPoint({ lat: 2, lon: 2, t: T0 }, 0)}</trkseg></trk></gpx>`).workouts[0].points[0].lat, 2, 'a track wins over a route')
  // Failing files.
  throwsCode(() => R.parseGpx('hello'), 'unknown', 'not GPX → unknown')
  throwsCode(() => R.parseGpx('<kml><Placemark/></kml>'), 'unknown', 'KML → unknown')
  throwsCode(() => R.parseGpx(text.slice(0, Math.floor(text.length / 2))), 'damaged', 'cut short → damaged')
  throwsCode(() => R.parseGpx('<gpx><trk><trkseg></trk></gpx>'), 'damaged', 'unclosed → damaged')
  eq(R.parseGpx('<gpx><metadata/></gpx>').workouts, [], 'a GPX with no track reads as none')
  // A big GPX reads (linear: 50,000 points).
  const pts = Array.from({ length: 50000 }, (_, i) => ({ ...dest(DOOR, (i / 100) % 360, 3 * i), t: T0 + i * 1000, ele: 10, hr: 140, cad: 85 }))
  const bigText = gpxText({ tracks: [{ type: 'running', segs: [pts] }] })
  const started = process.hrtime.bigint()
  const big = R.parseGpx(bigText)
  const ms = Number(process.hrtime.bigint() - started) / 1e6
  eq(big.workouts[0].points.length, 50000, `50,000 points read (${(bigText.length / 1e6).toFixed(1)} MB in ${ms.toFixed(0)} ms)`)
})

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

group('parseFit: two sessions, compressed timestamps, big endian, developer fields', () => {
  const spec = fitSpec()
  const plain = R.encodeFitForTest(spec)
  const fancy = R.encodeFitForTest(spec, { bigEndian: true, compressed: true, developer: true })
  const short = R.encodeFitForTest(spec, { headerSize: 12, compressed: true })
  ok(fancy.length !== plain.length, 'the fancy file is laid out differently')
  const f = R.parseFit(plain)
  eq(JSON.stringify(R.parseFit(fancy)), JSON.stringify(f), 'big endian, compressed timestamps and developer fields read the same')
  eq(JSON.stringify(R.parseFit(short)), JSON.stringify(f), 'a 12-byte header reads the same')
  eq(JSON.stringify(R.parseFit(plain.buffer)), JSON.stringify(f), 'an ArrayBuffer reads the same')
  eq(f.format, 'fit', 'format')
  eq(f.fileId, { type: 4, manufacturer: 1, product: 3113, serialNumber: 3912345678, timeCreated: at(5700) }, 'file_id')
  eq(f.time, at(5700), 'the file’s time is time_created')
  eq(f.activity, { timestamp: at(5700), timer: null, sessions: 2 }, 'activity')
  eq(f.workouts.length, 2, 'one workout per session')
  const [run, ride] = f.workouts
  eq([run.sport, run.sourceSport, ride.sport, ride.sourceSport], ['run', 1, 'ride', 2], 'their sports')
  eq([run.startedAt, run.endedAt, ride.startedAt, ride.endedAt], [at(0), at(1800), at(2100), at(5700)], 'their times from the sessions')
  eq([run.points.length, ride.points.length], [361, 361], 'each holds the records in its time')
  const fr = R.parseFit(fancy).workouts[0].points
  eq(fr.map((p) => p.t), spec.records.slice(0, 361).map((r) => Date.parse(r.time)), 'every compressed timestamp comes back exactly')
  const p0 = run.points[0]
  near(p0.lat, 51.5, 1e-7, 'semicircles → degrees (lat)')
  near(p0.lon, -0.12, 1e-7, 'semicircles → degrees (lon)')
  near(run.points[100].ele, 40, 0.2, 'altitude: raw / 5 - 500')
  eq([p0.hr, p0.cad, p0.dist, p0.speed], [140, 84.5, 0, 2.8], 'heart rate, cadence with its fraction, distance (cm → m), speed (mm/s → m/s)')
  near(run.points[360].dist, 5040, 1e-9, 'distance along the records')
  eq(Object.keys(p0).sort(), ['cad', 'dist', 'ele', 'hr', 'lat', 'lon', 'seg', 'speed', 't'], 'a point’s keys (no message sequence)')
  eq(run.totals, { distance: 5012.34, elapsed: 1800, timer: 1795.5, moving: null, ascent: 42, hr: 151, hrMax: 178, cadence: 84.5, calories: 412 }, 'the run’s session totals')
  eq(ride.totals.cadence, 88, 'the ride’s cadence')
  eq([run.laps.length, ride.laps.length], [1, 1], 'each its lap')
  near(run.laps[0].distance, 5012.34, 1e-9, 'a lap’s distance')

  const s = R.summarise(run)
  eq([s.distance, s.moving, s.elevation, s.hr, s.hrMax, s.cadence, s.cadenceUnit, s.calories], [5012.34, 1795.5, 42, 151, 178, 169, 'spm', 412], 'the run: the session’s figures, strides doubled to steps')
  eq([s.startedAt, s.endedAt, s.sport, s.sportNamed, s.points], [at(0), at(1800), 'run', true, 361], 'the run’s times and sport')
  const sr = R.summarise(ride)
  eq([sr.distance, sr.moving, sr.elevation, sr.cadence, sr.cadenceUnit, sr.calories], [25123.45, 3540, 210, 88, 'rpm', 650], 'the ride: rpm as it is')

  // A FIT of records alone is one workout with no totals.
  const recOnly = R.parseFit(R.encodeFitForTest({ fileId: spec.fileId, records: spec.records.slice(0, 361) }))
  eq([recOnly.workouts.length, recOnly.workouts[0].sport, recOnly.workouts[0].totals], [1, null, null], 'records alone: one workout, no sport, no totals')
  const so = R.summarise(recOnly.workouts[0], { sport: 'run' })
  eq(so.distance, 5040, 'its distance from the records’ own')
  eq(so.moving, 1800, 'its moving time from the times')
  eq([so.cadence, so.cadenceUnit, so.sportNamed], [169, 'spm', false], 'its cadence by the tracker’s sport; no sport named')
  // Two files chained.
  const a = R.encodeFitForTest({ ...spec, sessions: [spec.sessions[0]], records: spec.records.slice(0, 361) })
  const b = R.encodeFitForTest({ ...spec, sessions: [spec.sessions[1]], records: spec.records.slice(361) })
  const chained = new Uint8Array(a.length + b.length)
  chained.set(a)
  chained.set(b, a.length)
  eq(R.parseFit(chained).workouts.map((w) => w.sport), ['run', 'ride'], 'chained files are read in turn')
  // A relative time_created (seconds since power-on) is no date.
  const rel = R.parseFit(R.encodeFitForTest(fitSpec({ timeCreated: '1995-06-01T00:00:00Z' })))
  eq([rel.fileId.timeCreated, rel.time], [null, null], 'a time_created before 1998 is a relative time: null')
  // Failing files.
  throwsCode(() => R.parseFit(R.encodeFitForTest(spec, { badCrc: true })), 'damaged', 'a bad file CRC → damaged')
  const badHeader = plain.slice()
  badHeader[12] ^= 0xff
  throwsCode(() => R.parseFit(badHeader), 'damaged', 'a bad header CRC → damaged')
  throwsCode(() => R.parseFit(plain.slice(0, plain.length - 20)), 'damaged', 'cut short → damaged')
  const corrupt = plain.slice()
  corrupt[200] ^= 0x01
  throwsCode(() => R.parseFit(corrupt), 'damaged', 'a flipped bit → damaged')
  throwsCode(() => R.parseFit(new Uint8Array(40).fill(7)), 'unknown', 'not FIT → unknown')
  throwsCode(() => R.parseFit(new Uint8Array(4)), 'unknown', 'too short → unknown')
  throwsCode(() => R.parseFit('text'), 'unknown', 'not bytes → unknown')
})

group('parseWorkoutFile and fileProblemLine', () => {
  const fit = R.encodeFitForTest(fitSpec())
  eq(R.parseWorkoutFile(fit).format, 'fit', 'FIT bytes → FIT')
  const gpx = gpxText({ tracks: [{ type: 'running', segs: [pausedRun().seg1] }] })
  eq(R.parseWorkoutFile(gpx).format, 'gpx', 'text → GPX')
  eq(R.parseWorkoutFile(new TextEncoder().encode(gpx)).format, 'gpx', 'GPX bytes → GPX')
  eq(R.parseWorkoutFile(new TextEncoder().encode(gpx).buffer).workouts.length, 1, 'an ArrayBuffer of GPX')
  throwsCode(() => R.parseWorkoutFile('<gpx><metadata/></gpx>'), 'empty', 'a GPX with no track → empty')
  throwsCode(() => R.parseWorkoutFile(R.encodeFitForTest({ fileId: { manufacturer: 1 } })), 'empty', 'a FIT with no records → empty')
  throwsCode(() => R.parseWorkoutFile(new Uint8Array([0x50, 0x4b, 3, 4, 1, 2, 3, 4, 5, 6, 7, 8])), 'unknown', 'a zip → unknown')
  throwsCode(() => R.parseWorkoutFile(null), 'unknown', 'nothing → unknown')
  eq(R.fileProblemLine('morning.fit', 'damaged'), 'Couldn’t read morning.fit: it’s damaged or incomplete.', 'damaged, naming the file')
  eq(R.fileProblemLine('notes.txt', 'unknown'), 'Couldn’t read notes.txt: it isn’t a GPX or FIT file.', 'unknown')
  eq(R.fileProblemLine('plan.gpx', 'empty'), 'Couldn’t read plan.gpx: it holds no workouts.', 'empty')
  eq(R.fileProblemLine('', 'what'), 'Couldn’t read this file: it isn’t a GPX or FIT file.', 'no name, an unknown code')
  ok(Object.values(R.FILE_PROBLEMS).every((s) => !/—/.test(s) && s === s.trim()), 'no em dashes (spec §7)')
})

group('sportFromFit: codes, profile names and GPX types', () => {
  const codes = { 1: 'run', 2: 'ride', 5: 'swim', 11: 'walk', 15: 'row', 17: 'hike' }
  for (const [c, s] of Object.entries(codes)) eq(R.sportFromFit(Number(c)), s, `code ${c}`)
  for (const c of [0, 3, 4, 6, 10, 12, 16, 254, 255, -1, 1.5, NaN]) eq(R.sportFromFit(c), null, `code ${c} → null`)
  const words = { running: 'run', Running: 'run', RUNNING: 'run', TrailRun: 'run', 'trail running': 'run', cycling: 'ride', biking: 'ride', Ride: 'ride', MountainBikeRide: 'ride', EBikeRide: 'ride', VirtualRide: 'ride', swimming: 'swim', 'open water swimming': 'swim', walking: 'walk', Walk: 'walk', hiking: 'hike', Hike: 'hike', rowing: 'row', 'indoor-rowing': 'row' }
  for (const [w, s] of Object.entries(words)) eq(R.sportFromFit(w), s, `"${w}"`)
  for (const w of ['', '9', 'transition', 'yoga', 'kayaking', 'generic']) eq(R.sportFromFit(w), null, `"${w}" → null`)
  for (const x of [null, undefined, {}, ['run']]) eq(R.sportFromFit(x), null, `${JSON.stringify(x)} → null`)
})

group('the word tables read their own keys only, never a name every object inherits', () => {
  const INHERITED = ['constructor', '__proto__', 'toString', 'valueOf', 'hasOwnProperty', 'isPrototypeOf']
  for (const w of INHERITED) eq(R.sportFromFit(w), null, `sportFromFit("${w}") → null`)
  for (const c of ['constructor', '__proto__', 'toString', 'unknown', 'damaged', 'empty', 'too-big']) ok(R.isFileProblem(c) === Object.keys(R.FILE_PROBLEMS).includes(c), `isFileProblem("${c}")`)
  for (const x of [null, undefined, 1, {}, ['damaged']]) eq(R.isFileProblem(x), false, `isFileProblem(${JSON.stringify(x)}) → false`)
  for (const c of INHERITED) eq(R.fileProblemLine('a.gpx', c), 'Couldn’t read a.gpx: it isn’t a GPX or FIT file.', `fileProblemLine("${c}") reads as unknown`)
  const g = R.parseGpx(gpxText({ name: 'Fun &constructor; &amp; &tostring; run', tracks: [{ name: '&constructor;', type: 'constructor', segs: [pausedRun().seg1] }] }))
  eq(g.name, 'Fun &constructor; & &tostring; run', 'an entity named after an inherited property stays as written')
  eq([g.workouts[0].name, g.workouts[0].sport], ['&constructor;', null], 'a track named &constructor;, of type constructor: no sport')
})

group('summarise: what it reads first, and the cadence per sport', () => {
  const pts = Array.from({ length: 61 }, (_, i) => ({ ...dest(DOOR, 0, i * 10), t: T0 + i * 10000, cad: 80, dist: i * 11, hr: 0, ele: null, seg: 0 }))
  eq(R.summarise({ points: pts, totals: { distance: 999 } }).distance, 999, 'the source’s total first')
  eq(R.summarise({ points: pts, totals: { distance: 0 } }).distance, 660, 'then the records’ distance')
  near(R.summarise({ points: pts.map((p) => ({ ...p, dist: null })) }).distance, 600, 1e-6, 'then the path')
  eq(R.summarise({ points: pts, totals: { timer: 1234.5 } }).moving, 1234.5, 'the timer first')
  eq(R.summarise({ points: pts }).moving, 600, 'then the times')
  eq(R.summarise({ points: pts }).hr, null, 'a heart rate of 0 is no reading')
  eq(R.summarise({ points: pts, sport: 'swim' }).cadence, null, 'a swim takes no cadence')
  eq(R.summarise({ points: pts, sport: 'row' }).cadence, 80, 'a row’s strokes as they are')
  eq(R.summarise({ points: pts, sport: 'walk' }).cadence, 160, 'a walk’s strides doubled')
  eq(R.summarise({ points: pts, sport: 'hike' }).cadenceUnit, 'spm', 'a hike’s in spm')
  eq(R.summarise({ points: pts }, { sport: 'ride' }).cadenceUnit, 'rpm', 'no sport in the file: the tracker’s')
  eq(R.summarise({ points: pts, sport: 'run' }, { sport: 'ride' }).cadenceUnit, 'spm', 'the file’s sport wins')
  eq(R.summarise({ points: pts }).cadence, null, 'no sport anywhere: no cadence')
  const e = R.summarise(null)
  eq([e.distance, e.moving, e.elevation, e.startedAt, e.points, e.sportNamed], [null, null, null, null, 0, false], 'nothing → nulls')
  eq(R.summarise({ points: [], sourceSport: 3 }).sportNamed, true, 'a FIT code the app has no words for is still named')
  eq(R.summarise({ points: [], sourceSport: 0 }).sportNamed, false, 'FIT’s generic names none')
  eq(R.summarise({ points: [], sourceSport: 'kayaking' }).sportNamed, true, 'a GPX word the app doesn’t know is named')
})

group('importProblem', () => {
  eq(R.importProblem({ startedAt: at(0), distance: 10 }), null, 'a start and a distance')
  eq(R.importProblem({ startedAt: at(0), moving: 10 }), null, 'a start and a time')
  eq(R.importProblem({ startedAt: null, distance: 10 }), 'no-start', 'no start')
  eq(R.importProblem({ startedAt: 'soon', distance: 10 }), 'no-start', 'a start that isn’t a date')
  eq(R.importProblem({ startedAt: at(0), distance: 0, moving: null }), 'no-figures', 'no distance and no time')
  eq(R.importProblem(null), 'no-start', 'nothing')
})

// ---- keying an import ---------------------------------------------------------------------

const TID_RE = /^[234567abcdefghij][234567abcdefghijklmnopqrstuvwxyz]{12}$/
const B32 = '234567abcdefghijklmnopqrstuvwxyz'
function tidParts(s) {
  let n = 0n
  for (const c of s) n = n * 32n + BigInt(B32.indexOf(c))
  return { micros: Number(n >> 10n), clock: Number(n & 0x3ffn) }
}

group('hash32: FNV-1a, 32 bits', () => {
  eq(R.hash32(''), 0x811c9dc5, 'the offset basis')
  eq(R.hash32('a'), 0xe40c292c, '"a"')
  eq(R.hash32('foobar'), 0xbf9cf968, '"foobar"')
  eq(R.hash32(null), 0x811c9dc5, 'nothing hashes as ""')
  ok(R.hash32('fit:1') !== R.hash32('fit:2'), 'different strings differ')
})

group('sourceIdOf: deterministic, hashed, distinct across files', () => {
  const fitA = R.parseFit(R.encodeFitForTest(fitSpec()))
  const fitA2 = R.parseFit(R.encodeFitForTest(fitSpec(), { bigEndian: true, compressed: true }))
  const fitB = R.parseFit(R.encodeFitForTest(fitSpec({ serialNumber: 3912345679 })))
  const fitC = R.parseFit(R.encodeFitForTest(fitSpec({ timeCreated: at(5701) })))
  const id = R.sourceIdOf(fitA)
  ok(/^fit:[0-9a-f]{8}$/.test(id), `a FIT id is 'fit:' and 8 hex (${id})`)
  eq(R.sourceIdOf(fitA2), id, 'the same file laid out otherwise: the same id')
  eq(R.sourceIdOf(R.parseFit(R.encodeFitForTest(fitSpec()))), id, 'deterministic')
  ok(R.sourceIdOf(fitB) !== id && R.sourceIdOf(fitC) !== id, 'another device or another file: another id')
  ok(!id.includes('3912345678'), 'the serial number is never in clear')
  eq(R.sourceIdOf(fitA, fitA.workouts[1]), id, 'one file’s sessions share its id (their starts key them apart)')
  // No time_created: the session's start.
  const rel = R.parseFit(R.encodeFitForTest(fitSpec({ timeCreated: '1995-06-01T00:00:00Z' })))
  const r0 = R.sourceIdOf(rel, rel.workouts[0])
  const r1 = R.sourceIdOf(rel, rel.workouts[1])
  ok(r0 && r1 && r0 !== r1 && r0 !== id, 'no time_created: keyed by each session’s start')
  // GPX.
  const run = pausedRun()
  const text = gpxText({ time: Date.parse('2026-10-18T12:00:00Z'), tracks: [{ type: 'running', segs: [run.seg1] }, { type: 'running', segs: [run.seg2] }] })
  const g = R.parseGpx(text)
  const gid = R.sourceIdOf(g)
  ok(/^gpx:[0-9a-f]{8}$/.test(gid), `a GPX id is 'gpx:' and 8 hex (${gid})`)
  eq(R.sourceIdOf(R.parseGpx(text)), gid, 'deterministic')
  ok(R.sourceIdOf(g, g.workouts[1]) !== gid, 'two tracks in one file: two ids')
  const other = R.parseGpx(gpxText({ time: Date.parse('2026-10-19T12:00:00Z'), tracks: [{ type: 'running', segs: [run.seg1] }] }))
  ok(R.sourceIdOf(other) !== gid, 'another file’s time: another id')
  ok(R.sourceIdOf(g) !== id, 'a GPX and a FIT never share an id')
  eq(R.sourceIdOf(null), null, 'nothing → null')
  eq(R.sourceIdOf({ format: 'gpx', workouts: [] }), null, 'no workout → null')
  eq(R.sourceIdOf({ format: 'gpx', workouts: [{ points: [] }] }), null, 'nothing to key it by → null')
  eq(R.sourceIdOf({ format: 'kml', workouts: [{ points: [{ lat: 1, lon: 1 }] }] }), null, 'an unknown format → null')
})

group('importRkey: a valid TID from the start and the source, ordered by start', () => {
  const id = 'fit:0a1b2c3d'
  const k = R.importRkey(id, at(0))
  ok(TID_RE.test(k), `a valid TID (${k})`)
  eq(k, R.importRkey(id, at(0)), 'deterministic')
  eq(R.importRkey(id, new Date(at(0))), k, 'a Date')
  eq(R.importRkey(id, Date.parse(at(0))), k, 'ms')
  eq(R.importRkey(id, '2026-10-17T08:00:00+01:00'), k, 'any ISO form of the same moment')
  const parts = tidParts(k)
  eq(parts.micros, Date.parse(at(0)) * 1000, 'its time is the start in microseconds')
  eq(parts.clock, R.hash32(id) & 0x3ff, 'its clock id is 10 bits of the source id’s hash')
  eq(k, tidFrom(Date.parse(at(0)) * 1000, R.hash32(id) & 0x3ff), 'tid.js#tidFrom')
  ok(R.importRkey('fit:00000001', at(0)) !== R.importRkey('fit:00000002', at(0)), 'two sources at one moment: two rkeys')
  ok(R.importRkey(id, at(0)) !== R.importRkey(id, at(1)), 'one source at two moments: two rkeys')
  // Ordered by start, whatever the source.
  const rand = rng(9)
  const rows = Array.from({ length: 40 }, (_, i) => ({ start: Date.parse('2019-03-01T00:00:00Z') + Math.floor(rand() * 2e11), id: `gpx:${i}` }))
  const byKey = rows.map((r) => ({ ...r, key: R.importRkey(r.id, r.start) })).sort((a, b) => (a.key < b.key ? -1 : a.key > b.key ? 1 : 0))
  ok(byKey.every((r, i) => i === 0 || r.start >= byKey[i - 1].start), 'imports sort by their start')
  ok(byKey.every((r) => TID_RE.test(r.key)), 'every one a valid TID')
  ok(R.importRkey(id, '2099-01-01T00:00:00Z') > R.importRkey(id, '2026-01-01T00:00:00Z'), 'a later start sorts later')
  ok(R.importRkey(id, Date.parse(at(0)) + 0.9) === k, 'to the millisecond')
  for (const [sid, when] of [[null, at(0)], ['', at(0)], [7, at(0)], [id, null], [id, 'never'], [id, -1], [id, NaN]]) eq(R.importRkey(sid, when), null, `${JSON.stringify(sid)}, ${JSON.stringify(when)} → null`)
  ok(TID_RE.test(generateTid()), 'generateTid is a valid TID too (the same encoding)')
  for (const bad of [-1, 1.5, NaN, 2 ** 53, '1']) eq(tidFrom(bad), null, `tidFrom(${bad}) → null`)
  eq(tidFrom(0, 0), '2222222222222', 'tidFrom(0, 0)')
  eq(tidFrom(0, 1024 + 5), tidFrom(0, 5), 'the clock id is masked to 10 bits')
})

group('sameWorkout: starts within 60 s and distances within 2 %', () => {
  const a = { startedAt: at(0), distance: 10000 }
  ok(R.sameWorkout(a, { startedAt: at(59), distance: 10150 }), '59 s and 1.5 % → the same')
  ok(R.sameWorkout(a, { startedAt: at(-60), distance: 9804 }), '60 s and just under 2 % → the same')
  ok(!R.sameWorkout(a, { startedAt: at(61), distance: 10000 }), '61 s → not')
  ok(!R.sameWorkout(a, { startedAt: at(0), distance: 10300 }), '3 % → not')
  ok(R.sameWorkout(a, { startedAt: at(30) }), 'no distance on one: the start alone')
  ok(R.sameWorkout({ startedAt: at(0), distance: 0 }, { startedAt: at(10), distance: 5000 }), 'a distance of 0: the start alone')
  ok(!R.sameWorkout(a, { startedAt: null, distance: 10000 }), 'no start → not')
  ok(!R.sameWorkout(null, a), 'nothing → not')
  ok(R.sameWorkout(a, { startedAt: at(100), distance: 10000 }, { seconds: 120 }), 'the window is a parameter')
})

group('importTimes: the local day, createdAt = startedAt, backfill past 48 hours', () => {
  const s = { startedAt: '2026-10-17T23:30:00Z', endedAt: '2026-10-18T00:20:00Z' }
  const now = Date.parse('2026-10-18T09:00:00Z')
  eq(R.importTimes(s, { now }), { date: '2026-10-18', startedAt: '2026-10-17T23:30:00.000Z', endedAt: '2026-10-18T00:20:00.000Z', createdAt: '2026-10-17T23:30:00.000Z', backfill: false }, 'a start after local midnight is that local day (BST)')
  eq(R.importTimes(s, { now: Date.parse('2026-10-19T23:29:59Z') }).backfill, false, 'under 48 hours → not a backfill')
  eq(R.importTimes(s, { now: Date.parse('2026-10-19T23:30:01Z') }).backfill, true, 'over 48 hours → a backfill')
  eq(R.importTimes(s, { now: new Date('2026-10-30T00:00:00Z') }).backfill, true, 'a Date for now')
  eq(R.importTimes(s, { now: '2026-10-18T00:00:00Z' }).backfill, false, 'an ISO now')
  eq(R.importTimes(s).backfill, true, 'no now → a backfill (kept out of the feeds)')
  eq(R.importTimes({ startedAt: s.startedAt, endedAt: '2026-10-17T23:00:00Z' }, { now }).endedAt, null, 'an end before the start → none')
  eq(R.importTimes({ startedAt: s.startedAt }, { now }).endedAt, null, 'no end → none')
  eq(R.importTimes({ startedAt: '2026-11-04T10:00:00Z' }, { now }).date, '2026-11-04', 'GMT after the clocks go back')
  eq(R.importTimes({ startedAt: null }), null, 'no start → null')
})

group('previewWorkouts: the figures, keys and route, never the points', () => {
  const parsed = R.parseFit(R.encodeFitForTest(fitSpec()))
  const off = R.previewWorkouts(parsed, { sport: 'run' })
  eq(off.length, 2, 'one per workout')
  eq(off.map((w) => w.index), [0, 1], 'their index')
  eq(off.map((w) => w.route), [null, null], 'routes off → no route')
  eq(off[0].rkey, R.importRkey(R.sourceIdOf(parsed, parsed.workouts[0]), at(0)), 'the rkey')
  eq(off[0].sourceId, R.sourceIdOf(parsed, parsed.workouts[0]), 'the source id')
  ok(off[0].rkey !== off[1].rkey && TID_RE.test(off[1].rkey), 'two sessions, two valid rkeys')
  eq(off[0].summary, R.summarise(parsed.workouts[0], { sport: 'run' }), 'the summary')
  eq(off.map((w) => w.problem), [null, null], 'no problem')
  const pub = R.previewWorkouts(parsed, { routes: 'public' })
  ok(pub.every((w) => R.isPublicRoute(w.route)), 'public → trimmed routes')
  eq(pub[0].route, R.storedRoute(parsed.workouts[0].points, 'public'), 'storedRoute’s')
  assertTrimmed(parsed.workouts[0].points, pub[0].route.polyline, { crow: 'all', what: 'a FIT run’s public route' })
  const priv = R.previewWorkouts(parsed, { routes: 'private' })
  ok(priv.every((w) => R.isRouteShape(w.route) && w.route.trimmed === undefined), 'private → whole routes')
  const json = JSON.stringify([off, pub, priv])
  ok(!/"lat"|"lon"|"ele"|"laps"|"totals"/.test(json), 'no point, lap or total in it (what a worker hands back)')
  ok(pub.every((w) => typeof w.summary.points === 'number'), 'points is a count')
  const rte = R.parseGpx('<gpx><rte><rtept lat="51.5" lon="-0.1"/><rtept lat="51.6" lon="-0.1"/></rte></gpx>')
  eq(R.previewWorkouts(rte).map((w) => [w.problem, w.rkey]), [['no-start', null]], 'no start: no rkey, the problem')
  eq(R.previewWorkouts(null), [], 'nothing → []')
})

// ---- the workout parts (workout.js) ------------------------------------------------------

const RUN = {
  uri: 'at://did:plc:me/app.ethogram.dataset/3run',
  value: { $type: 'app.ethogram.dataset', name: 'Running', inputMethod: 'form', entryMode: 'workout', sport: 'run', fields: W.workoutColumns('run'), routes: { visibility: 'public' } },
}
const RIDE = {
  uri: 'at://did:plc:me/app.ethogram.dataset/3ride',
  value: { $type: 'app.ethogram.dataset', name: 'Cycling', inputMethod: 'form', entryMode: 'workout', sport: 'ride', fields: W.workoutColumns('ride', W.WORKOUT_KEYS), routes: { visibility: 'private' } },
}
const FORM = { uri: 'at://did:plc:me/app.ethogram.dataset/3lift', value: { $type: 'app.ethogram.dataset', name: 'Lifts', inputMethod: 'form', fields: [{ key: 'reps', label: 'Reps', type: 'number' }], routes: { visibility: 'public' } } }

group('routesOf: the stored setting, on a workout only', () => {
  eq(W.routesOf(RUN), 'public', 'a store record')
  eq(W.routesOf(RIDE.value), 'private', 'a bare value')
  eq(W.routesOf({ substrate: 'dataset', config: { entryMode: 'workout', sport: 'run', routes: { visibility: 'private' } } }), 'private', 'a draft’s config')
  eq(W.routesOf({ value: { ...RUN.value, routes: undefined } }), null, 'no routes → off')
  eq(W.routesOf({ value: { ...RUN.value, routes: { visibility: 'unlisted' } } }), null, 'a visibility it doesn’t know → off')
  eq(W.routesOf({ value: { ...RUN.value, routes: 'public' } }), null, 'not an object → off')
  eq(W.routesOf(FORM), null, 'a plain form never has routes')
  eq(W.routesOf({ substrate: 'number', value: { ...RUN.value } }), null, 'another substrate never has routes')
  eq(W.routesOf(null), null, 'nothing → off')
})

group('cleanRoutes: delete only, the same record when nothing changes', () => {
  const v = RUN.value
  ok(W.cleanRoutes('dataset', v) === v, 'a workout with routes: the same record')
  const noRoutes = { ...v }
  delete noRoutes.routes
  ok(W.cleanRoutes('dataset', noRoutes) === noRoutes, 'no routes key: the same record (rule 1)')
  ok(W.cleanRoutes('dataset', FORM.value) !== FORM.value && !('routes' in W.cleanRoutes('dataset', FORM.value)), 'a plain form: dropped')
  ok(!('routes' in W.cleanRoutes('number', { ...v })), 'another substrate: dropped')
  ok(!('routes' in W.cleanRoutes('dataset', v, { inSpace: true })), 'a tracker in a space: dropped')
  ok(!('routes' in W.cleanRoutes('dataset', { ...v, routes: undefined })), 'an undefined value: the key dropped (IndexedDB keeps it)')
  ok(!('routes' in W.cleanRoutes('dataset', { ...v, routes: null })), 'null: dropped')
  ok(!('routes' in W.cleanRoutes('dataset', { ...v, routes: { visibility: 'unlisted' } })), 'an unknown visibility: dropped')
  eq(W.cleanRoutes('dataset', { ...v, routes: { visibility: 'private', trim: 900 } }).routes, { visibility: 'private' }, 'extra keys: exactly { visibility }')
  eq(Object.keys(W.cleanRoutes('dataset', { ...v, routes: { visibility: 'private', trim: 900 } })), Object.keys(v), 'the key order kept')
  eq(W.cleanRoutes('dataset', null), null, 'nothing → nothing')
  const { routes: _r, ...rest } = v
  eq(W.cleanRoutes('dataset', { ...v, routes: 7 }), rest, 'never adds')
})

group('importFields: the tracker’s columns only, at their scale, never a value', () => {
  const s = { distance: 10200.4, moving: 3130.6, elevation: 42.4, hr: 151.3, hrMax: 178, cadence: 169, cadenceUnit: 'spm', calories: 412 }
  eq(W.importFields(RUN, s), [
    { key: 'distance', value: 10200400 },
    { key: 'moving', value: 3131 },
    { key: 'elevation', value: 42400 },
    { key: 'hr', value: 151 },
  ], 'a run’s default columns, in order, at their scales')
  eq(W.importFields(RIDE, { ...s, cadence: 88, cadenceUnit: 'rpm' }).map((f) => f.key), W.WORKOUT_KEYS, 'every column on: every figure')
  eq(W.importFields(RIDE, s).find((f) => f.key === 'cadence'), undefined, 'a run’s spm never into a ride’s rpm')
  eq(W.importFields(RUN, { ...s, moving: W.MAX_MOVING + 1 }).find((f) => f.key === 'moving'), undefined, 'over 99:59:59: dropped')
  eq(W.importFields(RUN, { ...s, moving: W.MAX_MOVING }).find((f) => f.key === 'moving').value, W.MAX_MOVING, 'at 99:59:59: kept')
  eq(W.importFields(RUN, { ...s, elevation: 0 }).find((f) => f.key === 'elevation').value, 0, 'a flat run: 0 m gained')
  eq(W.importFields(RUN, { ...s, distance: null, hr: 0 }).map((f) => f.key), ['moving', 'elevation'], 'nothing the summary doesn’t hold')
  ok(W.importFields(RIDE, { ...s, cadenceUnit: 'rpm' }).every((f) => !('value' in f) || typeof f.value === 'number'), 'figures only')
  ok(!W.importFields(RUN, s).some((f) => 'text' in f || 'choice' in f), 'no text or choice')
  const retyped = { value: { ...RUN.value, fields: [{ key: 'distance', label: 'Distance', type: 'number', unit: 'km', scale: 2 }] } }
  eq(W.importFields(retyped, s), [], 'a column not in the workout’s own unit gets nothing')
  eq(W.importFields(FORM, s), [], 'a plain form → []')
  eq(W.importFields(RUN, null), [], 'no summary → []')
  // From a FIT file end to end.
  const run = R.summarise(R.parseFit(R.encodeFitForTest(fitSpec())).workouts[0])
  eq(W.importFields(RUN, run), [
    { key: 'distance', value: 5012340 },
    { key: 'moving', value: 1796 },
    { key: 'elevation', value: 42000 },
    { key: 'hr', value: 151 },
  ], 'a FIT run’s row')
})

group('importSportLine and routeLabel', () => {
  eq(W.importSportLine(RUN, { sport: 'ride' }), 'This is a ride.', 'another known sport')
  eq(W.importSportLine(RUN, { sport: null, sportNamed: true }), 'This isn’t a run.', 'a sport the app doesn’t know')
  eq(W.importSportLine(RUN, { sport: 'run', sportNamed: true }), null, 'its own sport')
  eq(W.importSportLine(RUN, { sport: null, sportNamed: false }), null, 'names none')
  eq(W.importSportLine({ value: { ...RUN.value, sport: 'kayak' } }, { sport: 'ride' }), null, 'a tracker sport the app doesn’t know: nothing to compare')
  eq(W.importSportLine(FORM, { sport: 'ride' }), null, 'a plain form')
  eq(W.importSportLine(RIDE, R.summarise(R.parseFit(R.encodeFitForTest(fitSpec())).workouts[0])), 'This is a run.', 'a FIT run offered to a ride')
  eq(W.routeLabel(RUN, { day: 'Saturday', distance: '10.2 km' }), 'Route of the run on Saturday, 10.2 km', 'a weekday')
  eq(W.routeLabel(RIDE, { day: 'Today' }), 'Route of the ride today', 'today, no distance')
  eq(W.routeLabel('swim', { day: 'Yesterday', distance: '1,500 m' }), 'Route of the swim yesterday, 1,500 m', 'yesterday, a sport id')
  eq(W.routeLabel({ value: { ...RUN.value, sport: 'kayak' } }, { day: '3 Oct' }), 'Route of the workout on 3 Oct', 'a sport the app doesn’t know')
  eq(W.routeLabel(RUN), 'Route of the run', 'no day, no distance')
  ok(![W.routeLabel(RUN, { day: 'Saturday', distance: '10.2 km' }), W.importSportLine(RUN, { sport: 'ride' })].some((s) => /—/.test(s)), 'no em dashes')
})

// ---- the GPX tokenizer ---------------------------------------------------------------------

// The expression parseGpx ran before its scanner (routeParse.js's
// tokenizer), kept as the reference: the scanner must find the same
// matches, each [index, end (lastIndex), group 1 … group 5], undefined for
// a group that took no part. parseGpx reads the text only through these
// matches (and its `<gpx` sniff), so the same matches give the same result
// or the same thrown code.
const GPX_TOKENS_RE = /<!\[CDATA\[([\s\S]*?)\]\]>|<!--[\s\S]*?-->|<\?[\s\S]*?\?>|<![^>]*>|<(\/?)([A-Za-z_][\w.:-]*)((?:[^>"']|"[^"]*"|'[^']*')*?)(\/?)>/g
function regexTokens(text) {
  const re = new RegExp(GPX_TOKENS_RE.source, 'g')
  const out = []
  for (let m = re.exec(text); m; m = re.exec(text)) out.push([m.index, re.lastIndex, m[1], m[2], m[3], m[4], m[5]])
  return out
}
// The first match where two lists differ, or -1 (=== on each value, so '' and undefined differ).
function firstDifference(a, b) {
  for (let k = 0; k < Math.max(a.length, b.length); k++) {
    const x = a[k]
    const y = b[k]
    if (!x || !y || x.length !== y.length || x.some((v, j) => v !== y[j])) return k
  }
  return -1
}
const showMatch = (m) => (m ? `[${m.map((v) => (v === undefined ? 'undefined' : JSON.stringify(v))).join(', ')}]` : 'none')
const showText = (text) => JSON.stringify(text.length > 120 ? `${text.slice(0, 120)}…` : text)

// Text for the tokenizer: its syntax one character at a time and whole,
// names, quotes, white space, entities, astral characters and lone
// surrogates. Half the strings are of a few characters alone, so their
// `<`s, quotes and `>`s meet often (a scan failing where an earlier one
// failed, a quote closed by another tag's). Wrapped so the `<gpx` sniff
// passes, mostly.
const TOKEN_PIECES = [
  '<', '<', '<', '>', '>', '!', '?', '[', ']', '-', '"', '"', "'", "'", '/', '/', '=', ' ', ' ', '\n', '\t', '\r', '\u00a0',
  'a', 'b', 'trk', 'trkpt', 'gpx', 'x:y', 'A9', '_n', '.', ':', '9', 'é',
  '<![CDATA[', ']]>', ']]', '<!--', '-->', '--', '<?', '?>', '<!', '</', '/>', '<a', '</a', '<gpx', '<gpx>', '</gpx>',
  'lat="1"', "lon='2'", '="', "='", '&amp;', '&lt;', '&#x1F600;', '&#55357;', '&#56832;', '&', ';',
  '\u{1F600}', '\ud83d', '\ude00',
]
const TOKEN_CHARS = ['<', '<', '>', '"', "'", '/', 'a', ' ', '!', '?', '-', '[', ']', 'CDATA[']
function tokenText(rand) {
  const pieces = rand() < 0.5 ? TOKEN_PIECES : TOKEN_CHARS
  const count = Math.floor(rand() * rand() * 48)
  let s = ''
  for (let k = 0; k < count; k++) s += pieces[Math.floor(rand() * pieces.length)]
  const wrap = Math.floor(rand() * 5)
  if (wrap === 0) return s
  if (wrap === 1) return `<gpx>${s}`
  if (wrap === 2) return `<gpx>${s}</gpx>`
  const at = Math.floor(rand() * (s.length + 1))
  return `${s.slice(0, at)}<gpx${wrap === 3 ? ' ' : '/'}${s.slice(at)}`
}
// Every string over `alphabet` of at most `max` letters, to `fn`.
function everyString(alphabet, max, fn) {
  const idx = []
  for (let len = 0; len <= max; len++) {
    idx.length = len
    idx.fill(0)
    for (;;) {
      fn(idx.map((k) => alphabet[k]).join(''))
      let k = len - 1
      while (k >= 0 && ++idx[k] === alphabet.length) idx[k--] = 0
      if (k < 0) break
    }
  }
}

// Text where no `<` matches, each 300 KB at `k` = 1 (the `<gpx>` before
// it aside): the expression took time quadratic in it (Node 22: 4 to 77 s
// each at 300 KB).
const UNMATCHED = [
  ['<a b', (k) => '<a b'.repeat(75000 * k)],
  ['<a b="<a b=\'<a ', (k) => '<a b="<a b=\'<a '.repeat(20000 * k)],
  ['an unclosed <!-- then <a', (k) => `<!--${'<a'.repeat(150000 * k)}`],
  ['an unclosed <![CDATA[ then <a', (k) => `<![CDATA[${'<a'.repeat(150000 * k)}`],
  ['an unclosed <? then <a', (k) => `<?${'<a'.repeat(150000 * k)}`],
  ['<!--', (k) => '<!--'.repeat(75000 * k)],
  ['<![CDATA[', (k) => '<![CDATA['.repeat(33334 * k)],
  ['<?', (k) => '<?'.repeat(150000 * k)],
  ['<! with no >', (k) => '<!'.repeat(150000 * k)],
  ['<a "', (k) => '<a "'.repeat(75000 * k)],
  ["<a '", (k) => "<a '".repeat(75000 * k)],
  ['<a b=" then <a ', (k) => `<a b="${'<a '.repeat(100000 * k)}`],
  ['one long name, <aaa…', (k) => `<${'a'.repeat(300000 * k)}`],
  ['<a/ ', (k) => '<a/ '.repeat(75000 * k)],
  ["<a b='x' with no >", (k) => "<a b='x'".repeat(37500 * k)],
  ['<a "<a \' alternating', (k) => '<a "<a \''.repeat(37500 * k)],
]

group('the GPX tokenizer: the same matches as the expression, on generated text, the samples and every GPX built here', () => {
  const callers = []
  const walk = (dir) => {
    for (const name of readdirSync(dir, { withFileTypes: true })) {
      const p = `${dir}/${name.name}`
      if (name.isDirectory()) walk(p)
      else if (/\.(jsx?|mjs)$/.test(name.name) && !p.endsWith('/utils/routeParse.js') && readFileSync(p, 'utf8').includes('gpxTokensForTest')) callers.push(p)
    }
  }
  walk(`${root}src`)
  eq(callers, [], 'nothing in src/ calls gpxTokensForTest')
  eq(R.gpxTokensForTest('<gpx a="1"><!-- c --><![CDATA[x]]><b/></gpx>'), [
    [0, 11, undefined, '', 'gpx', ' a="1"', ''],
    [11, 21, undefined, undefined, undefined, undefined, undefined],
    [21, 34, 'x', undefined, undefined, undefined, undefined],
    [34, 38, undefined, '', 'b', '', '/'],
    [38, 44, undefined, '/', 'gpx', '', ''],
  ], 'a tag, a comment, CDATA, a self-closing tag and a closing one')
  ok(R.gpxTokensForTest('<gpx>').every((m) => m.length === 7) && R.gpxTokensForTest('<x>')[0][6] === '' && R.gpxTokensForTest('<!>')[0][3] === undefined, '…undefined for a group that took no part, \'\' for one that matched nothing')

  let texts = 0
  let matches = 0
  let differ = 0
  const examples = []
  const compare = (text, what) => {
    const want = regexTokens(text)
    const got = R.gpxTokensForTest(text)
    texts++
    matches += want.length
    const k = firstDifference(want, got)
    if (k < 0) return
    differ++
    if (examples.length < 3) examples.push(`${what} ${showText(text)}: match ${k}, want ${showMatch(want[k])}, got ${showMatch(got[k])}`)
  }
  // Generated text, and parseGpx on it: a result or a coded throw, never another error.
  const rand = rng(1217)
  let uncoded = 0
  for (let k = 0; k < 60000; k++) {
    const text = tokenText(rand)
    compare(text, 'generated')
    try {
      R.parseGpx(text)
    } catch (e) {
      if (e?.code !== 'unknown' && e?.code !== 'damaged') uncoded++
    }
  }
  eq(uncoded, 0, 'parseGpx on generated text throws only unknown or damaged')
  // Every short string over a tag's letters, and over the syntax's pieces.
  everyString(['<', 'a', '"', "'", '>', '/', ' '], 6, (text) => compare(text, 'every string'))
  everyString(['<', '>', '"', '/', 'a', '<!--', '-->', '<![CDATA[', ']]>', '<?', '?>', '<!'], 4, (text) => compare(text, 'every string'))
  // The unmatched texts the time check reads, at 3 KB.
  for (const [what, body] of UNMATCHED) compare(`<gpx>${body(0.01)}`, `small ${what}`)
  // The preview harness's samples (a FIT file read as text too).
  const fixtures = `${root}scripts/preview/fixtures/`
  const samples = readdirSync(fixtures).filter((f) => /\.(gpx|fit)$/.test(f))
  ok(samples.filter((f) => f.endsWith('.gpx')).length >= 3, `the samples: ${samples.join(', ')}`)
  for (const f of samples) compare(readFileSync(`${fixtures}${f}`, f.endsWith('.fit') ? 'latin1' : 'utf8'), f)
  // Every GPX the groups above build.
  const run = pausedRun()
  const ride = Array.from({ length: 50 }, (_, i) => ({ ...dest({ lat: 51.6, lon: -0.3 }, 0, i * 70), t: Date.parse('2026-10-18T09:00:00Z') + i * 10000, ele: null, hr: null, cad: null }))
  const parseGroupText = gpxText({
    name: 'Saturday &amp; Sunday',
    time: Date.parse('2026-10-18T12:00:00Z'),
    tracks: [
      { name: 'Morning run &amp; coffee &#8217;n&#x27;', type: 'running', segs: [run.seg1, run.seg2] },
      { name: 'Ride', type: 'cycling', segs: [ride] },
      { name: 'Coded', type: '9', segs: [ride.slice(0, 5)] },
    ],
  })
  const real = oneWay({ wiggle: 20 })
  const half = Math.floor(real.length / 2)
  const seg = (s) => `<trkseg>${s.map((p) => `<trkpt lat="${p.lat.toFixed(7)}" lon="${p.lon.toFixed(7)}"><time>${new Date(p.t).toISOString()}</time></trkpt>`).join('')}</trkseg>`
  const gpx = (segs) => `<?xml version="1.0"?><gpx version="1.1" creator="x" xmlns="http://www.topografix.com/GPX/1/1"><trk><type>running</type>${segs.join('')}</trk></gpx>`
  const zero = [{ lat: 0, lon: 0, t: real[0].t - 1000 }, ...real]
  const pts = Array.from({ length: 50000 }, (_, i) => ({ ...dest(DOOR, (i / 100) % 360, 3 * i), t: T0 + i * 1000, ele: 10, hr: 140, cad: 85 }))
  const built = [
    parseGroupText,
    parseGroupText.slice(0, Math.floor(parseGroupText.length / 2)),
    '<gpx:gpx version="1.0" xmlns:gpx="x"><gpx:time>2026-10-01T06:00:00Z</gpx:time><gpx:trk><gpx:trkseg><gpx:trkpt lat="1" lon="2"/><gpx:trkpt lat="1.001" lon="2"/></gpx:trkseg></gpx:trk></gpx:gpx>',
    '<gpx><rte><name>Plan</name><rtept lat="51.5" lon="-0.1"></rtept><rtept lat="51.6" lon="-0.1"></rtept></rte></gpx>',
    `<gpx><rte><rtept lat="1" lon="1"/></rte><trk><trkseg>${gpxPoint({ lat: 2, lon: 2, t: T0 }, 0)}</trkseg></trk></gpx>`,
    'hello',
    '<kml><Placemark/></kml>',
    '<gpx><trk><trkseg></trk></gpx>',
    '<gpx><metadata/></gpx>',
    '<gpx><rte><rtept lat="51.5" lon="-0.1"/><rtept lat="51.6" lon="-0.1"/></rte></gpx>',
    gpxText({ tracks: [{ type: 'running', segs: [pts] }] }),
    gpx([seg(real.slice(half)), seg(real.slice(0, half))]),
    gpx([seg(real.slice(0, half)), seg(real.slice(half))]),
    `<?xml version="1.0"?><gpx version="1.1"><trk><type>running</type><trkseg>${zero.map((p) => `<trkpt lat="${p.lat}" lon="${p.lon}"><time>${new Date(p.t).toISOString()}</time></trkpt>`).join('')}</trkseg></trk></gpx>`,
    gpxText({ tracks: [{ type: 'running', segs: [run.seg1] }] }),
    gpxText({ name: 'Fun &constructor; &amp; &tostring; run', tracks: [{ name: '&constructor;', type: 'constructor', segs: [run.seg1] }] }),
    gpxText({ time: Date.parse('2026-10-18T12:00:00Z'), tracks: [{ type: 'running', segs: [run.seg1] }, { type: 'running', segs: [run.seg2] }] }),
    gpxText({ time: Date.parse('2026-10-19T12:00:00Z'), tracks: [{ type: 'running', segs: [run.seg1] }] }),
  ]
  for (const text of built) compare(text, 'built here')
  // check-workout-import's: its run.gpx and plan.gpx from its own builders,
  // and every GPX written whole in it.
  const wi = readFileSync(`${root}scripts/check-workout-import.mjs`, 'utf8')
  const from = wi.indexOf('const EARTH = 6371008.8')
  const to = wi.indexOf('// ---- the trackers')
  ok(from > 0 && to > from, 'check-workout-import’s builders are found')
  const wiFiles = from > 0 && to > from ? new Function('RP', `${wi.slice(from, to)}\nreturn [RUN_GPX, PLAN_GPX]`)(RP) : []
  const wiLiterals = [...wi.matchAll(/'([^'\n]*<gpx[^'\n]*)'/g)].map((m) => m[1])
  ok(wiFiles.length === 2 && wiLiterals.length >= 3, `check-workout-import’s GPX: ${wiFiles.length} built, ${wiLiterals.length} written whole`)
  for (const text of [...wiFiles, ...wiLiterals]) compare(text, 'check-workout-import')
  ok(differ === 0, `${texts.toLocaleString('en-GB')} texts, ${matches.toLocaleString('en-GB')} matches: the scanner’s are the expression’s (${differ} differ${examples.length ? `: ${examples.join('; ')}` : ''})`)
})

group('the GPX tokenizer reads in linear time: 300 KB where no `<` matches, well under a second each', () => {
  // Each at 30, 60, 120 and 300 KB, stopping at the first over a second: a
  // quadratic reader fails within seconds rather than taking minutes (the
  // expression took 2.9 s at 120 KB of `<a b`).
  ladder: for (const [what, body] of UNMATCHED) {
    for (const k of [0.1, 0.2, 0.4, 1]) {
      const text = `<gpx>${body(k)}`
      if (k === 1) ok(text.length >= 300000, `${what}: ${text.length.toLocaleString('en-GB')} characters`)
      const started = process.hrtime.bigint()
      let code = null
      try {
        R.parseGpx(text)
      } catch (e) {
        code = e?.code ?? null
      }
      const ms = Number(process.hrtime.bigint() - started) / 1e6
      eq(code, 'damaged', `${what}, ${text.length.toLocaleString('en-GB')} characters: damaged (the <gpx> left open)`)
      ok(ms < 1000, `${what}, ${text.length.toLocaleString('en-GB')} characters: read in ${ms.toFixed(0)} ms (under 1,000)`)
      if (ms >= 1000) break ladder
    }
  }
})

console.log(`\n${failures ? `✗ ${failures} of ${checks} checks failed` : `✓ all ${checks} checks pass`}`)
process.exit(failures ? 1 : 0)
