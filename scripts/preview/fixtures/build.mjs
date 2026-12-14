#!/usr/bin/env node
// The preview harness's sample workout files (P8.6, D-28 decision 4), for
// Import from a file: `shoot.mjs --upload scripts/preview/fixtures/<file>`.
//
//   run-morning.gpx  one run, about 36 hours before the moment: imported,
//                    it is no backfill (it started within 48 hours)
//   run-archive.gpx  two runs, three and four weeks before: an archive, so
//                    both import as backfill (kept out of the feeds)
//   rides.fit        one FIT activity holding two sessions, a ride and
//                    then a run (a brick), about 30 hours before; on a
//                    Running tracker the ride reads "This is a ride" and
//                    starts unchecked
//   broken.gpx       run-morning's text cut off inside a point, a fifth in:
//                    the sheet says it can't be read, naming it
//
// Every track is synthetic (fixture.mjs#routeLoop: a closed loop from the
// same made-up door in the North Atlantic, no address), written by the same
// GPX writer the routes variant reads its rows from (fixture.mjs#gpxText),
// and the FIT bytes by routeParse.js#encodeFitForTest (TEST ONLY), so nothing
// here is a real person's track. Times are UTC, as a watch writes them.
//
// `sampleFiles(now)` builds them for any moment (shoot.mjs's
// `--upload fixture:<name>` builds them for the run's own --now and --tz).
// Run as a script, it writes the committed copies beside it for the
// artboards' moment read as UTC (2026-10-18T20:20Z, the harness's default
// in a container on UTC), so those read as recent only at that moment:
//
//   node scripts/preview/fixtures/build.mjs        → writes the four files
//   node scripts/preview/fixtures/build.mjs --check → exits 1 if a committed file differs
//
// Deterministic: the same moment gives the same bytes.

import { readFileSync, writeFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

import { ARTBOARD_NOW, ROUTE_HOME, gpxText, routeLoop } from '../fixture.mjs'
import { encodeFitForTest } from '../../../src/utils/routeParse.js'

const HERE = dirname(fileURLToPath(import.meta.url))
const HOUR = 3600 * 1000
const DAY = 24 * HOUR
const isoOf = (ms) => new Date(ms).toISOString().replace('.000Z', 'Z')

/** The files, in the order a run lists them, and what each one is. */
export const SAMPLE_FILES = Object.freeze({
  'run-morning.gpx': 'one run, about 36 hours before: no backfill',
  'run-archive.gpx': 'two runs, three and four weeks before: backfill',
  'rides.fit': 'a FIT activity of two sessions, a ride then a run, about 30 hours before',
  'broken.gpx': 'run-morning.gpx cut off inside a point: it can’t be read',
})

/** What each sample holds, for check-preview-social: [file, [[sport, start ms offset from now, metres, moving s]]]. */
export function sampleSpec(now) {
  const t = typeof now === 'number' ? now : now.getTime()
  // On the minute, as a watch's start button lands.
  const minute = (ms) => Math.round(ms / 60000) * 60000
  return {
    morning: { start: minute(t - 36 * HOUR), metres: 8400, moving: 2550, gain: 70, hr: 153, cad: 85, seed: 5101 },
    archive: [
      { start: minute(t - 30 * DAY - 12 * HOUR - 50 * 60000), metres: 6400, moving: 2040, gain: 55, hr: 149, cad: 84, seed: 5201 },
      { start: minute(t - 23 * DAY - 12 * HOUR - 50 * 60000), metres: 9000, moving: 2880, gain: 90, hr: 151, cad: 84, seed: 5202 },
    ],
    // The ride, then five minutes in the hall, then the run.
    ride: { start: minute(t - 30 * HOUR - 20 * 60000), metres: 24600, moving: 3300, gain: 180, hr: 139, cad: 86, seed: 5301 },
    brickRun: { metres: 5100, moving: 1560, gain: 25, hr: 158, cad: 86, seed: 5302, gapS: 300 },
  }
}

const loopOf = (w, start = w.start) => routeLoop(w.seed, w.metres, { ...ROUTE_HOME, startMs: start, movingS: w.moving, gain: w.gain, hr: w.hr, cad: w.cad })

// Several tracks in one GPX file: the writer's single track, its trk
// repeated (one per workout) under one metadata.
function gpxMany(name, time, tracks) {
  const texts = tracks.map((tr) => gpxText({ name: tr.name, time, type: tr.type, points: tr.points }))
  const head = texts[0].slice(0, texts[0].indexOf('  <trk>'))
  const trks = texts.map((x) => x.slice(x.indexOf('  <trk>'), x.indexOf('</gpx>')))
  return head.replace(/<name>[^<]*<\/name>/, `<name>${name}</name>`) + trks.join('') + '</gpx>\n'
}

// One session's FIT records from a loop: one a second at most (a point
// sharing the last one's second is left out), with the distance so far.
function fitRecords(points) {
  const out = []
  let dist = 0
  let prev = null
  let last = null
  for (const p of points) {
    if (prev) dist += hav(prev, p)
    prev = p
    const s = Math.floor(Date.parse(p.time) / 1000)
    if (last === s) continue
    last = s
    out.push({ time: p.time, lat: p.lat, lon: p.lon, ele: p.ele, hr: p.hr, cad: p.cad, dist: Math.round(dist * 100) / 100 })
  }
  return out
}
const hav = (a, b) => {
  const R = 6371008.8
  const r = Math.PI / 180
  const s = Math.sin(((b.lat - a.lat) * r) / 2) ** 2 + Math.cos(a.lat * r) * Math.cos(b.lat * r) * Math.sin(((b.lon - a.lon) * r) / 2) ** 2
  return 2 * R * Math.asin(Math.min(1, Math.sqrt(s)))
}
const maxOf = (xs) => xs.reduce((a, b) => (b > a ? b : a), -Infinity)
const meanOf = (xs) => Math.round(xs.reduce((a, b) => a + b, 0) / xs.length)

/**
 * The four sample files for the moment `now` (a Date or ms):
 * Map<name, { name, mimeType, buffer (a Buffer) }>, in SAMPLE_FILES' order.
 */
export function sampleFiles(now) {
  const spec = sampleSpec(now)
  const files = new Map()
  const put = (name, mimeType, bytes) => files.set(name, { name, mimeType, buffer: Buffer.from(bytes) })

  const morningPts = loopOf(spec.morning)
  const morning = gpxText({ name: 'Morning run', time: isoOf(spec.morning.start), type: 'running', points: morningPts })
  put('run-morning.gpx', 'application/gpx+xml', morning)

  const archive = gpxMany(
    'Runs',
    isoOf(spec.archive[spec.archive.length - 1].start + spec.archive[spec.archive.length - 1].moving * 1000),
    spec.archive.map((w) => ({ name: 'Morning run', type: 'running', points: loopOf(w) })),
  )
  put('run-archive.gpx', 'application/gpx+xml', archive)

  // rides.fit: the ride's session, then the run's, in one activity.
  const ride = spec.ride
  const run = { ...spec.brickRun, start: ride.start + (ride.moving + spec.brickRun.gapS) * 1000 }
  const sessions = []
  const records = []
  const laps = []
  for (const [w, sport] of [
    [ride, 2],
    [run, 1],
  ]) {
    const recs = fitRecords(loopOf(w, w.start))
    records.push(...recs)
    const end = w.start + w.moving * 1000
    const total = recs[recs.length - 1].dist
    const hrs = recs.map((r) => r.hr)
    const lap = { start: isoOf(w.start), time: isoOf(end), elapsed: w.moving, timer: w.moving, distance: total }
    laps.push(lap)
    sessions.push({
      start: isoOf(w.start),
      time: isoOf(end),
      sport,
      elapsed: w.moving,
      timer: w.moving,
      distance: total,
      calories: Math.round((w.moving / 60) * (sport === 2 ? 10.5 : 12.5)),
      hr: meanOf(hrs),
      hrMax: maxOf(hrs),
      cadence: w.cad,
      ascent: w.gain,
    })
  }
  const lastEnd = run.start + run.moving * 1000
  const fit = encodeFitForTest(
    {
      fileId: { type: 4, manufacturer: 255, product: 1, serialNumber: 3141592653, timeCreated: isoOf(lastEnd) },
      records,
      laps,
      sessions,
      activity: { time: isoOf(lastEnd), sessions: sessions.length },
    },
    { compressed: true },
  )
  put('rides.fit', 'application/vnd.ant.fit', fit)

  // Cut off inside a trkpt a fifth of the way in: no closing tags at all.
  const cut = morning.indexOf('<trkpt', Math.floor(morning.length / 5)) + 30
  put('broken.gpx', 'application/gpx+xml', morning.slice(0, cut))

  return files
}

/** The moment the committed copies are built for: the artboards' moment read as UTC. */
export const SAMPLE_NOW = Date.parse(`${ARTBOARD_NOW}Z`)

/** Where the committed copies live (this folder). */
export const FIXTURES_DIR = HERE

// ------------------------------------------------------------------------ CLI
if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  const check = process.argv.includes('--check')
  let bad = 0
  for (const f of sampleFiles(SAMPLE_NOW).values()) {
    const path = join(HERE, f.name)
    if (check) {
      let old = null
      try {
        old = readFileSync(path)
      } catch {}
      const same = old && Buffer.compare(old, f.buffer) === 0
      if (!same) bad++
      console.log(`${same ? 'same   ' : 'DIFFERS'} ${f.name} (${f.buffer.length} bytes)`)
    } else {
      writeFileSync(path, f.buffer)
      console.log(`wrote ${f.name} (${f.buffer.length} bytes)`)
    }
  }
  process.exit(bad ? 1 : 0)
}
