// ios/Tools/workout-import-fixture.mjs: the track, GPX and FIT builders and
// the trackers of scripts/check-workout-import.mjs, copied VERBATIM so the
// export's routes part (export-trackerkit-data.mjs, `--part routes`) writes
// the import bench's own files (`run.gpx`, `rides.fit`, `broken.gpx`,
// `plan.gpx`) and what its `filesFor` hands `importCandidates`, without
// changing scripts/ (C-149 and C-178 in docs/ios/port/00-conventions.md §7;
// 05 §4.2 step 0; 09 §5.6.1).
//
// One block, byte for byte the script's lines 69–166 (64–161 at web 2ac5180,
// until web D-60 pinned the script's times above it), between
// the BEGIN and END markers: `const EARTH = 6371008.8` to the end of
// `filesFor()` (then a blank line and `// Every time a point carried`): dest,
// isoOf, DOOR, loop, gpxText, RUN_T0, RUN_TRACK, RUN_GPX, FIT_T0, at,
// fitSpec, FIT, FIT_POINTS, PLAN_GPX, the trackers (ME, NS, RUNNING,
// CYCLING, SPACE_RUN, workout, running, cycling), NOW, read and filesFor.
// The lines outside the markers only import what the block uses and export
// what it defines. export-trackerkit-data.mjs finds the block in the script
// by its first line and the line that follows it, compares it with the copy
// on every run and stops if they differ: re-copy the block then, and update
// the line range above.
//
// Nothing here reads the clock or the zone; the export imports it in its
// routes part, under TZ=Europe/London as the bench pins it.

import * as RP from '../../src/utils/routeParse.js'
import * as W from '../../src/utils/workout.js'
import { previewFile } from '../../src/services/routeParse.worker.js'

// ---- BEGIN verbatim: scripts/check-workout-import.mjs ----
const EARTH = 6371008.8
const RAD = Math.PI / 180
function dest(p, bearing, metres) {
  const d = metres / EARTH
  const th = bearing * RAD
  const la1 = p.lat * RAD
  const lo1 = p.lon * RAD
  const la2 = Math.asin(Math.sin(la1) * Math.cos(d) + Math.cos(la1) * Math.sin(d) * Math.cos(th))
  const lo2 = lo1 + Math.atan2(Math.sin(th) * Math.sin(d) * Math.cos(la1), Math.cos(d) - Math.sin(la1) * Math.sin(la2))
  return { lat: la2 / RAD, lon: lo2 / RAD }
}
const isoOf = (ms) => new Date(ms).toISOString()
const DOOR = { lat: 51.5007, lon: -0.1246 }

// A loop of `metres` from the door and back, a point every `step` seconds,
// each with a height and a heart rate (a full track).
function loop(t0, metres, n, { step = 5, door = DOOR, hr = 140 } = {}) {
  const r = metres / (2 * Math.PI)
  const centre = dest(door, 90, r)
  const out = []
  for (let k = 0; k <= n; k++) {
    const p = k === 0 || k === n ? { ...door } : dest(centre, 270 + (360 * k) / n, r)
    out.push({ ...p, t: t0 + k * step * 1000, ele: 20 + 5 * Math.sin(k / 30), hr: hr + (k % 20), cad: 85 })
  }
  return out
}

function gpxText({ time = null, name = null, tracks = [] }) {
  const pt = (p) =>
    `<trkpt lat="${p.lat.toFixed(7)}" lon="${p.lon.toFixed(7)}">${p.ele != null ? `<ele>${p.ele.toFixed(1)}</ele>` : ''}${p.t != null ? `<time>${isoOf(p.t)}</time>` : ''}${
      p.hr != null ? `<extensions><gpxtpx:TrackPointExtension><gpxtpx:hr>${p.hr}</gpxtpx:hr><gpxtpx:cad>${p.cad}</gpxtpx:cad></gpxtpx:TrackPointExtension></extensions>` : ''
    }</trkpt>`
  const meta = `<metadata>${name ? `<name>${name}</name>` : ''}${time != null ? `<time>${isoOf(time)}</time>` : ''}</metadata>`
  const trks = tracks.map((t) => `<trk>${t.type ? `<type>${t.type}</type>` : ''}<trkseg>${t.points.map(pt).join('\n')}</trkseg></trk>`).join('\n')
  return `<?xml version="1.0" encoding="UTF-8"?>\n<gpx version="1.1" creator="check-workout-import" xmlns="http://www.topografix.com/GPX/1/1" xmlns:gpxtpx="http://www.garmin.com/xmlschemas/TrackPointExtension/v1">${meta}\n${trks}\n</gpx>\n`
}

// The run in run.gpx: a 10.2 km loop on Saturday 17 October 2026 at 08:00 (London, BST), a point every 5 s.
const RUN_T0 = Date.parse('2026-10-17T07:00:00Z')
const RUN_TRACK = loop(RUN_T0, 10200, 626)
const RUN_GPX = gpxText({ time: RUN_T0, name: 'Morning run by the river', tracks: [{ type: 'running', points: RUN_TRACK }] })

// rides.fit: a run then a ride (a brick) on Thursday 15 October.
const FIT_T0 = '2026-10-15T06:30:00.000Z'
const at = (s) => new Date(Date.parse(FIT_T0) + s * 1000).toISOString()
function fitSpec({ serialNumber = 3912345678 } = {}) {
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
    fileId: { type: 4, manufacturer: 1, product: 3113, serialNumber, timeCreated: at(5700) },
    records,
    sessions: [
      { start: at(0), time: at(1800), sport: 1, elapsed: 1800, timer: 1795.5, distance: 5012.34, calories: 412, hr: 151, hrMax: 178, cadence: 84, frac: 0.5, ascent: 42 },
      { start: at(2100), time: at(5700), sport: 2, elapsed: 3600, timer: 3540, distance: 25123.45, calories: 650, hr: 132, hrMax: 160, cadence: 88, ascent: 210 },
    ],
    activity: { time: at(5700), sessions: 2 },
  }
}
const FIT = RP.encodeFitForTest(fitSpec())
const FIT_POINTS = fitSpec().records

// A GPX of planned routes (rte, no times): it reads, but nothing in it can be imported.
const PLAN_GPX = `<?xml version="1.0"?><gpx version="1.1"><rte><rtept lat="51.5" lon="-0.12"/><rtept lat="51.51" lon="-0.12"/><rtept lat="51.52" lon="-0.11"/></rte></gpx>`

// ---- the trackers ---------------------------------------------------------------------------

const ME = 'did:plc:me'
const NS = 'app.ethogram'
const RUNNING = `at://${ME}/${NS}.dataset/running`
const CYCLING = `at://${ME}/${NS}.dataset/cycling`
const SPACE_RUN = `at:space/${ME}/${NS}.personal/self/${ME}/${NS}.dataset/sr`
function workout(uri, sport, keys, routes, extra = {}) {
  const value = { $type: `${NS}.dataset`, name: W.getSport(sport)?.name || 'Workout', entryMode: 'workout', sport, fields: W.workoutColumns(sport, keys), visibility: 'public', ...extra }
  if (routes) value.routes = { visibility: routes }
  return { uri, rkey: uri.split('/').pop(), value }
}
const running = (routes = 'public', keys = ['distance', 'moving', 'hr']) => workout(RUNNING, 'run', keys, routes)
const cycling = workout(CYCLING, 'ride', ['distance', 'moving', 'elevation', 'hr'], 'private', { name: 'Cycling' })
const NOW = new Date('2026-10-17T18:00:00Z')

// The files as readWorkoutFiles reads them, through the same parser the worker runs.
const read = (input, routes, sport = 'run') => previewFile(input, { sport, routes })
function filesFor(routes, sport = 'run') {
  return [
    { name: 'run.gpx', ...read(RUN_GPX, routes, sport) },
    { name: 'rides.fit', ...read(FIT, routes, sport) },
    { name: 'broken.gpx', ...read('<?xml version="1.0"?><gpx><trk><trkseg><trkpt lat="51.5" lon="-0.1">', routes, sport) },
  ]
}
// ---- END verbatim ----

export { EARTH, RAD, dest, isoOf, DOOR, loop, gpxText, RUN_T0, RUN_TRACK, RUN_GPX, FIT_T0, at, fitSpec, FIT, FIT_POINTS, PLAN_GPX }
export { ME, NS, RUNNING, CYCLING, SPACE_RUN, workout, running, cycling, NOW, read, filesFor }
