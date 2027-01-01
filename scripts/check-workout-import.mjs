#!/usr/bin/env node
/**
 * check-workout-import — Import from a file (D-28 decision 4, P8.6): the
 * import sheet's pure model (src/utils/workoutImport.js: importCandidates,
 * importRows, importPrivacyLine and the sheet's words) and the file reader
 * it runs on (src/services/routeFiles.js#readWorkoutFiles and its worker,
 * src/services/routeParse.worker.js, here on the main-thread path since node
 * has no Worker). The GPX text and the FIT bytes are built here
 * (routeParse.js#encodeFitForTest). It asserts what the sheet lists (days,
 * figures, the sport's line, newest first, Already here by rkey and by the
 * same workout (or a row logged by hand on that day at that distance),
 * Already in another tracker, the lines for files that can't be read, what
 * starts checked), what it writes (only the columns the tracker has on, no
 * `value`, the route as the tracker's routes say: none when off, trimmed
 * 500 m when Public, whole only when private) and that no point, point time
 * or heart-rate series is anywhere in what comes back.
 *
 *   node scripts/check-workout-import.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'Europe/London'

import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import * as R from '../src/utils/route.js'
import * as RP from '../src/utils/routeParse.js'
import * as W from '../src/utils/workout.js'
import * as I from '../src/utils/workoutImport.js'
import { MAIN_THREAD_MAX_BYTES, readWorkoutFiles, sniffFormat } from '../src/services/routeFiles.js'
import { previewFile } from '../src/services/routeParse.worker.js'
import { ROUTES_UNAVAILABLE_NOTE, routePublicWords } from '../src/utils/trackerForm.js'
import { SPACE_COPY } from '../src/constants/spaces.js'
import { setUnitsViewer } from '../src/utils/units.js'
import { setTimeFormatViewer } from '../src/utils/timeOfDay.js'

// The times below are written as the artboards write them (20:30); how each reads
// by default, 8:30 PM, is check-time-format's (D-64).
setTimeFormatViewer('24h')

// The reader's system (the store keeps it current in the app): metric, then imperial in one group.
setUnitsViewer({ system: 'metric', did: 'did:plc:me' })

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
async function group(name, fn) {
  const before = failures
  try {
    await fn()
  } catch (e) {
    failures++
    console.error(`  ✗ ${name} threw: ${e.stack || e}`)
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}

const root = fileURLToPath(new URL('..', import.meta.url))

// ---- building tracks, GPX text and FIT bytes ----------------------------------------------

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

// Every time a point carried, as ISO and as ms.
const POINT_TIMES = [...RUN_TRACK.map((p) => p.t), ...FIT_POINTS.map((r) => Date.parse(r.time))]
function leaks(json, { allow = [] } = {}) {
  const out = []
  for (const k of ['"lat"', '"lon"', '"ele"', '"t":', '"points":[', '"cad"', '"seg"', '"dist"', '"hrs"', 'river']) if (json.includes(k)) out.push(k)
  for (const t of POINT_TIMES) {
    const iso = isoOf(t)
    if (allow.includes(iso)) continue
    if (json.includes(iso) || json.includes(String(t))) out.push(iso)
  }
  return out
}

// ---- the groups -------------------------------------------------------------------------------

await group('pure (architecture rule 10): workoutImport.js imports only utils and constants', () => {
  const src = readFileSync(`${root}src/utils/workoutImport.js`, 'utf8')
  const imports = [...src.matchAll(/^import .* from '([^']+)'/gm)].map((m) => m[1])
  ok(imports.length > 0, 'it imports')
  for (const p of imports) ok(/^\.\/[\w]+\.js$/.test(p) || /^\.\.\/constants\/[\w]+\.js$/.test(p), `${p} is a util or a constant`)
  const code = src.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/.*$/gm, '')
  for (const banned of ['document.', 'window.', 'localStorage', 'sessionStorage', 'indexedDB', 'Date.now', 'fetch(', 'Math.random', 'console.', 'Worker']) ok(!code.includes(banned), `never ${banned}`)
  const worker = readFileSync(`${root}src/services/routeParse.worker.js`, 'utf8')
  eq([...worker.matchAll(/^import .* from '([^']+)'/gm)].map((m) => m[1]), ['../utils/routeParse.js'], 'the worker imports only the pure reader')
  const wcode = worker.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/.*$/gm, '')
  for (const banned of ['Date.now', 'new Date(', 'performance.', 'localStorage', 'indexedDB']) ok(!wcode.includes(banned), `the worker never reads ${banned}`)
  const files = readFileSync(`${root}src/services/routeFiles.js`, 'utf8').replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/.*$/gm, '')
  ok(!files.includes('file.type') && !files.includes('.type ==='), 'routeFiles never reads a file’s type')
  ok(/new Worker\(new URL\('\.\/routeParse\.worker\.js', import\.meta\.url\), \{ type: 'module' \}\)/.test(files), 'a module worker built from its URL')
  ok(!/^const .*new Worker/m.test(files) && !/^let .*new Worker/m.test(files), 'built inside the call, never at import')
})

await group('sniffFormat: the bytes first, then the extension, never the type', () => {
  const head = (s) => new TextEncoder().encode(s)
  eq(sniffFormat(FIT.subarray(0, 64), 'x.gpx'), 'fit', 'FIT bytes win over a .gpx name')
  eq(sniffFormat(head('<?xml version="1.0"?><gpx>'), 'x.fit'), 'gpx', 'XML wins over a .fit name')
  eq(sniffFormat(head('  \n<gpx version="1.1">'), ''), 'gpx', 'a bare <gpx after white space')
  eq(sniffFormat(new Uint8Array([0xef, 0xbb, 0xbf, ...head('<?xml ?>')]), ''), 'gpx', 'after a byte order mark')
  eq(sniffFormat(head('hello'), 'Morning.FIT'), 'fit', 'else the extension, any case')
  eq(sniffFormat(head('hello'), 'run.gpx'), 'gpx', 'a .gpx name')
  eq(sniffFormat(head('hello'), 'notes.txt'), null, 'neither')
  eq(sniffFormat(new Uint8Array(0), 'x.tcx'), null, 'nothing')
})

await group('readWorkoutFiles (the main-thread path): previews, problems, the order given', async () => {
  const mk = (bytes, name, type = '') => new File([bytes], name, { type })
  const out = await readWorkoutFiles(
    [mk(RUN_GPX, 'run.gpx', 'application/gpx+xml'), mk(FIT, 'rides.fit', ''), mk(FIT, 'renamed.gpx', 'text/xml'), mk('not a workout', 'notes.txt', 'application/gpx+xml'), mk('', 'empty.gpx'), mk('<?xml version="1.0"?><gpx><trk><trkseg><trkpt lat="5', 'broken.gpx'), mk(PLAN_GPX, 'plan.gpx')],
    { sport: 'run', routes: 'public' },
  )
  eq(out.map((f) => f.name), ['run.gpx', 'rides.fit', 'renamed.gpx', 'notes.txt', 'empty.gpx', 'broken.gpx', 'plan.gpx'], 'one answer per file, in order')
  eq(out[0].workouts.length, 1, 'the GPX: one workout')
  eq(out[1].workouts.length, 2, 'the FIT: two sessions, two workouts')
  eq(out[2].workouts?.map((w) => w.rkey), out[1].workouts.map((w) => w.rkey), 'a FIT named .gpx reads as FIT, same rkeys')
  eq(out[3].problem, 'unknown', 'a text file, whatever its type says: unknown')
  eq(out[4].problem, 'empty', 'an empty file: empty')
  eq(out[5].problem, 'damaged', 'a GPX cut short: damaged')
  eq(out[6].workouts?.map((w) => w.problem), ['no-start'], 'planned routes read, but have no start')
  const w = out[0].workouts[0]
  eq(Object.keys(w), ['index', 'summary', 'sourceId', 'rkey', 'problem', 'route'], 'a preview’s keys')
  eq(Object.keys(w.summary), ['sport', 'sportNamed', 'startedAt', 'endedAt', 'distance', 'moving', 'elevation', 'hr', 'hrMax', 'cadence', 'cadenceUnit', 'calories', 'points'], 'a summary’s keys (figures only)')
  ok(typeof w.summary.points === 'number', 'points is a count, never a list')
  eq(Object.keys(w.route), ['polyline', 'trimmed'], 'a public route: polyline and trimmed only')
  eq(w.route.trimmed, 500, 'trimmed 500 m')
  ok(R.isPublicRoute(w.route), 'a route a public entry may carry')
  eq(leaks(JSON.stringify(out), { allow: [w.summary.startedAt, w.summary.endedAt, ...out[1].workouts.flatMap((x) => [x.summary.startedAt, x.summary.endedAt])] }), [], 'no point, point time, name or series in any answer')
  const off = await readWorkoutFiles([mk(RUN_GPX, 'run.gpx')], { sport: 'run', routes: null })
  eq(off[0].workouts[0].route, null, 'routes off: no route computed')
  const priv = await readWorkoutFiles([mk(RUN_GPX, 'run.gpx')], { sport: 'run', routes: 'private' })
  eq(Object.keys(priv[0].workouts[0].route), ['polyline'], 'private: the whole line, untrimmed')
  eq(await readWorkoutFiles([], {}), [], 'no files, nothing')
  let seen = 0
  await readWorkoutFiles([mk(RUN_GPX, 'a.gpx'), mk(FIT, 'b.fit')], { onFile: () => seen++ })
  eq(seen, 2, 'onFile after each')
  // Too big to read on the page (no worker): refused unread, with its line; the rest keep their answers.
  const gpxBytes = new TextEncoder().encode(RUN_GPX).length
  const atLimit = RUN_GPX + ' '.repeat(MAIN_THREAD_MAX_BYTES.gpx - gpxBytes)
  const overLimit = atLimit + ' '
  const bigFit = new Uint8Array(MAIN_THREAD_MAX_BYTES.fit + 1)
  bigFit.set(FIT)
  const big = await readWorkoutFiles([mk(RUN_GPX, 'run.gpx'), mk(overLimit, 'big-ride.gpx'), mk(atLimit, 'just-fits.gpx'), mk(bigFit, 'big.fit'), mk(FIT, 'rides.fit')], { sport: 'run', routes: 'public' })
  eq(big.map((f) => [f.name, f.problem ?? null, f.workouts?.length ?? null]), [['run.gpx', null, 1], ['big-ride.gpx', 'too-big', null], ['just-fits.gpx', null, 1], ['big.fit', 'too-big', null], ['rides.fit', null, 2]], 'a GPX past MAIN_THREAD_MAX_BYTES.gpx and a FIT past .fit: too-big; one at the limit reads; the rest keep their own answers, in order')
  eq(big[2].workouts[0].rkey, out[0].workouts[0].rkey, 'the one at the limit: the same workout')
  eq(I.importCandidates(running(), big, { now: NOW }).problems, ['Couldn’t read big-ride.gpx: it’s too big to read in this browser.', 'Couldn’t read big.fit: it’s too big to read in this browser.'], 'the sheet’s lines, naming each')
})

await group('importCandidates: the list, its days, figures and what starts checked', () => {
  const files = filesFor('public')
  const { found, problems } = I.importCandidates(running(), files, { held: new Map(), rows: [], trackersByUri: new Map(), now: NOW })
  eq(found.length, 3, 'three workouts found (the run, and the FIT’s run and ride)')
  // Newest first, as History reads: Saturday's run, then Thursday's ride (08:05) and run (07:30).
  const [run, ride, fitRun] = found
  eq(found.map((f) => f.fileName), ['run.gpx', 'rides.fit', 'rides.fit'], 'newest first')
  eq(found.map((f) => f.startedAt), [...found.map((f) => f.startedAt)].sort().reverse(), 'by their start')
  eq(run.day, 'Today', 'the run is today')
  eq(run.label, 'Today', 'its label is the day')
  eq(fitRun.day, 'Thu 15', 'this month: History’s weekday and date')
  eq(fitRun.label, 'Thu 15, 07:30', 'two on one day: told apart by their start')
  eq(ride.label, 'Thu 15, 08:05', 'the ride’s')
  eq(run.figure, '10.2 km · 52:10 · 5:07 /km', 'the run’s row figure (rowFigure over the row it would write)')
  eq(fitRun.figure, '5.01 km · 29:56 · 5:58 /km', 'the FIT run’s figure from its session totals')
  eq([run.note, run.checked, run.disabled, run.already], [null, true, false, null], 'the run: no note, checked')
  eq([fitRun.note, fitRun.checked], [null, true], 'the FIT run: checked')
  eq([ride.note, ride.checked, ride.disabled], ['This is a ride.', false, false], 'the ride: another sport, unchecked, still pickable')
  eq(run.id, files[0].workouts[0].rkey, 'its id is the rkey')
  ok(/^[234567abcdefghij][234567abcdefghijklmnopqrstuvwxyz]{12}$/.test(run.id), 'a valid TID')
  eq(Object.keys(run.route), ['polyline', 'trimmed', 'label'], 'the drawing’s route')
  eq(run.route.label, 'Route of the run today, 10.2 km', 'its accessible name')
  eq(ride.route.label, 'Route of the ride on Thursday, 25.12 km', 'a ride found in a run’s file is named a ride')
  eq(ride.figure, '25.12 km · 59:00 · 25.5 km/h', 'a ride found on Running reads its own speed, not a run’s pace')
  eq(problems, ['Couldn’t read broken.gpx: it’s damaged or incomplete.'], 'the broken file’s line, naming it')
  // Other days.
  const days = (iso) => I.importCandidates(running(), [{ name: 'x.gpx', workouts: [{ ...files[0].workouts[0], summary: { ...files[0].workouts[0].summary, startedAt: iso, endedAt: null } }] }], { now: NOW }).found[0].day
  eq(days('2026-10-16T07:00:00Z'), 'Yesterday', 'yesterday')
  eq(days('2026-09-26T07:00:00Z'), 'Sat 26 Sep', 'another month')
  eq(days('2025-12-31T09:00:00Z'), 'Wed 31 Dec 2025', 'another year, with the year')
  eq(days('2026-10-16T23:30:00Z'), 'Today', 'a local day (London): 00:30 on the 17th')
})

await group('importCandidates: Already here (the rkey, the same workout), Already in another tracker', () => {
  const files = filesFor('public')
  const [runRkey, fitRunRkey, rideRkey] = [files[0].workouts[0].rkey, files[1].workouts[0].rkey, files[1].workouts[1].rkey]
  // The run's rkey held by this tracker.
  const held = new Map([[runRkey, RUNNING]])
  let { found } = I.importCandidates(running(), files, { held, rows: [], now: NOW })
  eq([found[0].note, found[0].already, found[0].checked, found[0].disabled], ['Already here.', 'here', false, false], 'held here: Already here, unchecked, can be picked again (it upserts)')
  // A row of this tracker that is the same workout from another source (a FIT of the GPX run): within 60 s and 2 %.
  const same = { rkey: '3lzzzzzzzzzz2', value: { date: '2026-10-17', startedAt: '2026-10-17T07:00:40.000Z', fields: [{ key: 'distance', value: 10150000 }] } }
  ;({ found } = I.importCandidates(running(), files, { held: new Map(), rows: [same], now: NOW }))
  eq([found[0].note, found[0].already], ['Already here.', 'here'], 'the same workout (40 s, 0.5 %): Already here')
  const late = { rkey: 'x', value: { startedAt: '2026-10-17T07:01:30.000Z', fields: [{ key: 'distance', value: 10200000 }] } }
  const far = { rkey: 'y', value: { startedAt: '2026-10-17T07:00:10.000Z', fields: [{ key: 'distance', value: 9800000 }] } }
  const manual = { rkey: 'z', value: { date: '2026-10-17', fields: [{ key: 'distance', value: 10200000 }] } }
  ;({ found } = I.importCandidates(running(), files, { rows: [late, far], now: NOW }))
  eq([found[0].note, found[0].checked], [null, true], '90 s off or 4 % off: not the same')
  ;({ found } = I.importCandidates(running(), files, { rows: [manual], now: NOW }))
  eq([found[0].note, found[0].already, found[0].checked, found[0].disabled], ['Already here.', 'here', false, false], 'a row logged by hand (no start) on that day within 2 %: Already here')
  const manualFar = { rkey: 'w', value: { date: '2026-10-17', fields: [{ key: 'distance', value: 9800000 }] } }
  const manualDay = { rkey: 'v', value: { date: '2026-10-16', fields: [{ key: 'distance', value: 10200000 }] } }
  const manualNone = { rkey: 'u', value: { date: '2026-10-17', fields: [{ key: 'moving', value: 3130 }] } }
  ;({ found } = I.importCandidates(running(), files, { rows: [manualFar, manualDay, manualNone], now: NOW }))
  eq([found[0].note, found[0].checked], [null, true], 'by hand 4 % off, on another day, or with no distance: not the same')
  // Batch: the same run in two files under two keys (a re-export: another source id, so another rkey).
  const twin = { name: 'run-reexport.gpx', workouts: files[0].workouts.map((w) => ({ ...w, rkey: '3mzzzzzzzzzz2', sourceId: 'gpx:deadbeef', summary: { ...w.summary, startedAt: new Date(Date.parse(w.summary.startedAt) + 20000).toISOString(), distance: w.summary.distance * 1.01 } })) }
  ;({ found } = I.importCandidates(running(), [files[0], twin], { now: NOW }))
  eq(found.map((f) => [f.fileName, f.note, f.already, f.checked, f.disabled]), [['run-reexport.gpx', null, null, true, false], ['run.gpx', 'Also in run-reexport.gpx.', 'listed', false, false]], 'a re-export beside its original (20 s, 1 %): newest first, the one listed lower reads Also in, unchecked, still pickable')
  ;({ found } = I.importCandidates(running(), [twin, files[0]], { now: NOW }))
  eq(found.map((f) => [f.fileName, f.note, f.checked]), [['run-reexport.gpx', null, true], ['run.gpx', 'Also in run-reexport.gpx.', false]], 'the order the files are chosen in doesn’t change it')
  const sameStart = { ...twin, workouts: twin.workouts.map((w) => ({ ...w, summary: { ...w.summary, startedAt: files[0].workouts[0].summary.startedAt } })) }
  ;({ found } = I.importCandidates(running(), [files[0], sameStart], { now: NOW }))
  eq(found.map((f) => [f.fileName, f.note, f.checked]), [['run.gpx', null, true], ['run-reexport.gpx', 'Also in run.gpx.', false]], 'the same start: file order, the later file reads Also in')
  const notTwin = { ...twin, workouts: twin.workouts.map((w) => ({ ...w, summary: { ...w.summary, distance: w.summary.distance * 1.05 } })) }
  ;({ found } = I.importCandidates(running(), [files[0], notTwin], { now: NOW }))
  eq(found.map((f) => f.note), [null, null], '5 % off: two workouts, no notes')
  const rowsBoth = I.importRows(running(), I.importCandidates(running(), [files[0], twin], { now: NOW }).found.filter((f) => f.checked))
  eq(rowsBoth.length, 1, 'importRows over what starts checked writes the workout once')
  // The ride's rkey held by Cycling.
  const trackersByUri = new Map([[CYCLING, cycling]])
  ;({ found } = I.importCandidates(running(), files, { held: new Map([[rideRkey, CYCLING], [fitRunRkey, RUNNING]]), rows: [], trackersByUri, now: NOW }))
  const ride = found[1]
  eq([ride.note, ride.already, ride.elsewhereName, ride.checked, ride.disabled], ['Already in Cycling.', 'elsewhere', 'Cycling', false, true], 'held by Cycling: Already in Cycling, disabled (its reason beats the sport’s line)')
  eq([found[2].note, found[2].checked], ['Already here.', false], 'the FIT run held here')
  // An object of rkeys works as the Map does; an unnamed tracker reads "another tracker".
  ;({ found } = I.importCandidates(running(), files, { held: { [rideRkey]: CYCLING }, now: NOW }))
  eq(found[1].note, 'Already in another tracker.', 'a tracker not loaded: another tracker')
  // The same file chosen twice: listed once.
  ;({ found } = I.importCandidates(running(), [...files, { name: 'run copy.gpx', ...read(RUN_GPX, 'public') }], { now: NOW }))
  eq(found.length, 3, 'the same workout twice is listed once')
  // On Cycling, the FIT's run is the other sport and its ride is the tracker's.
  ;({ found } = I.importCandidates(cycling, [{ name: 'rides.fit', ...read(FIT, 'private', 'ride') }], { now: NOW }))
  eq(found.map((f) => f.note), [null, 'This is a run.'], 'on Cycling, newest first: the ride, then the run, the other sport')
  eq(found[0].figure, '25.12 km · 59:00 · 25.5 km/h', 'a ride reads its speed')
  eq(found[1].figure, '5.01 km · 29:56 · 5:58 /km', 'a run found on Cycling reads its own pace, not a ride’s speed')
  // An imperial reader's figures and route name (the record stays in metres).
  const metricRun = I.importCandidates(running(), files, { now: NOW }).found[0]
  setUnitsViewer({ system: 'imperial' })
  const imp = I.importCandidates(running(), files, { now: NOW }).found[0]
  eq([imp.figure, imp.route.label], ['6.34 mi · 52:10 · 8:14 /mi', 'Route of the run today, 6.34 mi'], 'imperial: miles')
  eq(I.importRows(running(), [imp])[0].fields, I.importRows(running(), [metricRun])[0].fields, 'the stored figures are the same in either system')
  ok(/0\.3 mi/.test(I.importPrivacyLine('public')), 'the trim in miles')
  setUnitsViewer({ system: 'metric' })
})

await group('importCandidates: problems, routes off, not a workout', () => {
  const plan = { name: 'plan.gpx', ...read(PLAN_GPX, 'public') }
  const nofig = { name: 'still.fit', workouts: [{ index: 0, summary: { startedAt: '2026-10-17T07:00:00Z', distance: 0, moving: null }, sourceId: 'fit:1', rkey: '3m3eb5xzzzzz2', problem: 'no-figures', route: null }, { index: 1, summary: {}, sourceId: 'fit:1', rkey: null, problem: 'no-figures', route: null }] }
  const bad = [{ name: 'notes.txt', problem: 'unknown' }, { name: 'empty.gpx', problem: 'empty' }, { name: '', problem: 'weird' }]
  const { found, problems } = I.importCandidates(running(), [plan, nofig, ...bad], { now: NOW })
  eq(found, [], 'nothing to import')
  eq(
    problems,
    [
      'Couldn’t import a workout in plan.gpx: it has no start time.',
      'Couldn’t import 2 workouts in still.fit: they have no distance or time.',
      'Couldn’t read notes.txt: it isn’t a GPX or FIT file.',
      'Couldn’t read empty.gpx: it holds no workouts.',
      'Couldn’t read this file: it isn’t a GPX or FIT file.',
    ],
    'one line per file, naming it',
  )
  const off = I.importCandidates(running(null), filesFor(null), { now: NOW })
  ok(off.found.length === 3 && off.found.every((f) => !('route' in f)), 'routes off: no route on any line')
  eq(I.importCandidates({ uri: 'x', value: { fields: [] } }, filesFor('public'), { now: NOW }), { found: [], problems: [] }, 'not a workout: nothing')
  eq(I.importCandidates(running(), null, {}), { found: [], problems: [] }, 'no files')
})

await group('importRows: only the columns on, no value, the route as the tracker’s routes say', () => {
  const pub = filesFor('public')
  const { found } = I.importCandidates(running(), pub, { now: NOW })
  const rows = I.importRows(running(), found)
  eq(rows.length, 3, 'every picked workout (the caller picks)')
  const [run, ride, fitRun] = rows
  eq(Object.keys(run), ['rkey', 'startedAt', 'endedAt', 'fields', 'route'], 'a row’s keys')
  eq(run.rkey, found[0].id, 'its rkey')
  eq(run.startedAt, '2026-10-17T07:00:00.000Z', 'its start')
  eq(run.endedAt, '2026-10-17T07:52:10.000Z', 'its end')
  eq(run.fields.map((f) => f.key), ['distance', 'moving', 'hr'], 'only the columns Running has on (no elevation, calories or cadence)')
  ok(run.fields.every((f) => Object.keys(f).join() === 'key,value' && Number.isSafeInteger(f.value)), 'each { key, value }, a whole number')
  eq(run.fields.find((f) => f.key === 'moving').value, 3130, 'moving in whole seconds')
  ok(Math.abs(run.fields.find((f) => f.key === 'distance').value - 10200000) < 20000, 'distance in metres at scale 3')
  ok(rows.every((r) => !('value' in r)), 'never a value (R15)')
  eq(fitRun.fields.map((f) => f.key), ['distance', 'moving', 'hr'], 'the FIT run: the same columns')
  eq(fitRun.fields.find((f) => f.key === 'hr').value, 151, 'the session’s average heart rate')
  eq(Object.keys(run.route), ['polyline', 'trimmed'], 'public: the trimmed route')
  eq(run.route.trimmed, 500, 'trimmed 500')
  ok(R.isPublicRoute(run.route), 'a public route')
  // No stored point within 500 m (as the crow flies) of the original start or end.
  const dec = R.decodePolyline(run.route.polyline)
  const ends = [RUN_TRACK[0], RUN_TRACK[RUN_TRACK.length - 1]]
  ok(dec.length >= 2 && dec.every((p) => ends.every((e) => R.haversine(p, e) >= 500)), 'no point of the public route within 500 m of the door')
  eq(leaks(JSON.stringify(rows), { allow: rows.flatMap((r) => [r.startedAt, r.endedAt]) }), [], 'no point, point time or series anywhere in the output')
  ok(!JSON.stringify(rows).includes('—'), 'no em dash')
  // Off.
  const off = I.importRows(running(null), found)
  ok(off.length === 3 && off.every((r) => !('route' in r)), 'routes off: no route, though the preview had one')
  // Private: the whole line, untrimmed.
  const privFiles = filesFor('private')
  const privFound = I.importCandidates(running('private'), privFiles, { now: NOW }).found
  const priv = I.importRows(running('private'), privFound)
  eq(Object.keys(priv[0].route), ['polyline'], 'private: polyline only, no trimmed')
  const whole = R.decodePolyline(priv[0].route.polyline)
  ok(R.haversine(whole[0], RUN_TRACK[0]) < 2 && R.haversine(whole[whole.length - 1], RUN_TRACK[RUN_TRACK.length - 1]) < 2, 'whole: it starts and ends at the door')
  // A preview read for one setting written under another.
  const untrimmedAsPublic = I.importRows(running('public'), privFound)
  ok(untrimmedAsPublic.every((r) => !('route' in r)), 'an untrimmed route never goes public (the setting changed after reading)')
  const trimmedAsPrivate = I.importRows(running('private'), found)
  eq(Object.keys(trimmedAsPrivate[0].route), ['polyline'], 'a trimmed one kept private loses its trimmed mark')
  // In a space: no route (routes aren't offered there).
  const space = { ...running('public'), uri: SPACE_RUN }
  ok(I.importRows(space, found).every((r) => !('route' in r)), 'a workout in a space: no route')
  // Disabled ones and ones with no figure are left out; a ride's cadence never goes into a run's spm.
  eq(I.importRows(running(), [{ ...found[0], disabled: true }, found[1]]).map((r) => r.rkey), [found[1].id], 'a disabled one is left out')
  eq(I.importRows(running('public', ['cadence']), [found[1]]), [], 'a ride’s rpm never fills a run’s spm column: nothing to write')
  eq(I.importRows(running('public', ['distance', 'moving', 'cadence']), [found[2]])[0].fields.map((f) => f.key), ['distance', 'moving', 'cadence'], 'a run’s cadence (spm) fills it')
  eq(I.importRows({ value: {} }, found), [], 'not a workout: nothing')
  eq(ride.fields.map((f) => f.key), ['distance', 'moving', 'hr'], 'a ride picked into Running writes Running’s columns')
})

await group('the words: the title, the legend, the commit, reading, the toast, the privacy sentence', () => {
  eq(I.importTitle(running()), 'Import runs', 'the title')
  eq(I.importTitle(cycling), 'Import rides', 'a ride’s')
  eq(I.importTitle(workout(RUNNING, 'kayak', ['distance'], null)), 'Import workouts', 'a sport the app doesn’t know')
  eq(I.foundWords(3, running()), '3 runs found', 'the legend')
  eq(I.foundWords(1, running()), '1 run found', 'one')
  const listed = I.importCandidates(running(), filesFor('public'), { now: NOW }).found
  eq(I.foundWords(listed, running()), '3 workouts found', 'the list with a ride in it: the neutral noun, never "3 runs"')
  eq(I.foundWords(listed.filter((f) => !f.note), running()), '2 runs found', 'the list all runs: runs')
  eq(I.foundWords([{ summary: { sport: null, sportNamed: 'kayaking' } }], running()), '1 workout found', 'a sport the app doesn’t know: workout')
  eq(I.foundWords([{ summary: { sport: null } }], running()), '1 run found', 'a file that names no sport (most GPX): the tracker’s')
  const onCycling = I.importCandidates(cycling, [{ name: 'rides.fit', ...read(FIT, 'private', 'ride') }], { now: NOW }).found
  eq(I.foundWords(onCycling, cycling), '2 workouts found', 'on Cycling, a ride and a run: workouts')
  eq(I.commitWords(2, running()), 'Import 2 runs', 'the commit')
  eq(I.commitWords(1, cycling), 'Import 1 ride', 'one ride')
  eq(I.commitWords(0, running()), 'Import runs', 'none picked (disabled)')
  eq(I.readingWords(1), 'Reading 1 file', 'reading one')
  eq(I.readingWords(3), 'Reading 3 files', 'reading three')
  eq(I.importedWords(2, running()), 'Imported 2 runs', 'the toast')
  eq([I.chooseWords(false), I.chooseWords(true)], ['Choose files', 'Choose more files'], 'the chooser')
  eq(I.importPrivacyLine('public'), routePublicWords(), 'public: what Public means for a route')
  ok(/public for good/.test(I.importPrivacyLine('public')) && /500 m/.test(I.importPrivacyLine('public')), 'public for good, 500 m cut off')
  eq(I.importPrivacyLine('private'), `Routes are kept in your private space. ${SPACE_COPY.notEncrypted}`, 'private: with the not-encrypted sentence')
  eq(I.importPrivacyLine('unavailable'), ROUTES_UNAVAILABLE_NOTE, 'unavailable: no route is saved')
  eq(I.importPrivacyLine('loading'), 'Waiting for your private space.', 'loading: waiting')
  for (const c of ['constructor', '__proto__', 'toString', 'what']) eq(I.workoutProblemLine('a.gpx', c), 'Couldn’t import a workout in a.gpx: it has no distance or time.', `workoutProblemLine("${c}") reads as no figures`)
  eq(I.importPrivacyLine(null), null, 'routes off: nothing')
  eq(I.importPrivacyLine(undefined), null, 'nothing')
  eq(I.importPrivacyNote('private'), { kind: 'space', text: 'Routes are kept in your private space.', notEncrypted: SPACE_COPY.notEncrypted }, 'the note a PrivacyNote takes')
  eq(I.importPrivacyNote('public').kind, 'public', 'a globe for public')
  eq(I.importPrivacyNote('unavailable').kind, 'note', 'a plain line where no route is saved')
  // No em dash in any word the sheet prints.
  const words = [
    I.importTitle(running()),
    I.foundWords(2, running()),
    I.foundWords(listed, running()),
    I.commitWords(2, running()),
    I.readingWords(2),
    I.importedWords(2, running()),
    I.IMPORT_DESCRIPTION,
    I.IMPORT_WAITING_WORDS,
    I.IMPORT_NOTHING_WORDS,
    I.workoutProblemLine('a.gpx', 'no-start'),
    I.workoutProblemLine('a.gpx', 'no-figures', 3),
    ...['public', 'private', 'unavailable', 'loading'].map(I.importPrivacyLine),
    ...I.importCandidates(running(), filesFor('public'), { now: NOW }).found.map((f) => `${f.label} ${f.figure} ${f.note || ''} ${f.route?.label || ''}`),
  ]
  ok(words.every((w) => typeof w === 'string' && !w.includes('—') && !w.includes('–')), 'no em or en dash')
  const src = readFileSync(`${root}src/utils/workoutImport.js`, 'utf8')
  const literals = [...src.matchAll(/'([^'\n]*)'|`([^`\n]*)`/g)].map((m) => m[1] ?? m[2])
  ok(literals.every((l) => !l.includes('—')), 'no em dash in a string of the source')
})

await group('the files being read: one ticket per read (beginRead, finishRead)', () => {
  const names = (st) => st.reads.map((f) => f.name).join(' ')
  const files = (...n) => n.map((name) => ({ name, workouts: [] }))
  // a and b read; the routes setting changes, so both are read again; c is chosen meanwhile.
  const run = (order) => {
    const first = I.beginRead(I.EMPTY_READS, 2)
    let st = I.finishRead(first.state, first.ticket, files('a', 'b'))
    const again = I.beginRead(st, 2, { replace: true })
    const more = I.beginRead(again.state, 1)
    st = more.state
    eq([names(st), I.readsPending(st)], ['a b', 3], 'three files out')
    const answers = { again: [again.ticket, files('a2', 'b2')], more: [more.ticket, files('c')] }
    for (const k of order) st = I.finishRead(st, ...answers[k])
    return [names(st), I.readsPending(st)]
  }
  eq(run(['more', 'again']), ['a2 b2 c', 0], 'one chosen meanwhile stays when it answers first')
  eq(run(['again', 'more']), ['a2 b2 c', 0], 'and when it answers last')
  const old = I.beginRead(I.EMPTY_READS, 2)
  const next = I.beginRead(old.state, 2, { replace: true })
  let st = I.finishRead(next.state, old.ticket, files('stale'))
  eq([names(st), I.readsPending(st)], ['', 2], 'an answer from before the files were read again is dropped')
  st = I.finishRead(st, next.ticket, files('a'))
  eq([names(st), I.readsPending(st), I.finishRead(st, next.ticket, files('a')) === st], ['a', 0, true], 'and one answer is taken once')
  const hook = readFileSync(`${root}src/hooks/useWorkoutImport.js`, 'utf8')
  ok(hook.includes('beginRead(latest.current') && hook.includes('finishRead(latest.current'), 'which the sheet reads through')
})

await group('the overlay: openImportSheet opens the import sheet, which needs an account', async () => {
  const ov = await import('../src/app/overlays.js')
  ov.closeAllOverlays()
  const id = ov.openImportSheet(RUNNING)
  const o = ov.getOverlays().open.find((x) => x.id === id)
  eq([o?.kind, o?.payload], ['import', { trackerUri: RUNNING }], 'an import overlay for the tracker')
  ok(ov.OVERLAY_NEEDS_ACCOUNT.includes('import'), 'signed out it is closed at once')
  eq(ov.findOverlay('import', (p) => p.trackerUri === RUNNING), id, 'found by kind and tracker')
  ov.closeAllOverlays()
})

console.log(`\n${failures ? '✗' : '✓'} check-workout-import: ${checks - failures}/${checks} checks passed`)
process.exit(failures ? 1 : 0)
