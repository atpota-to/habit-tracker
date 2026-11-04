// The import sheet's parser (D-28 decision 4, P8.6), a module Web Worker so
// a 50 MB GPX or FIT file never freezes the page. services/routeFiles.js
// builds it lazily and posts one file at a time:
//
//   → { id, input (a GPX file's text, or a FIT file's bytes, transferred),
//       sport (the tracker's sport id, summarise's cadence when the file
//       names none), routes ('public' | 'private' | null: the stored route
//       for the tracker's setting) }
//   ← { id, workouts: [{ index, summary, sourceId, rkey, problem, route }] }
//     or { id, problem: a FILE_PROBLEMS code }
//   → { ping: true } first ← { pong: true }: it loaded (routeFiles.js parses
//     on the main thread when no answer comes)
//
// ONLY previews come back: a workout's summary figures, its source id and
// rkey, why it can't be imported, and its route in the stored shape (`{
// polyline, trimmed? }`, route.js#storedRoute: trimmed when Public, whole
// when private, none when off). Never a point, a point's time or heart rate,
// the file's or a track's name (a GPX name can name a place), or the clock:
// the full track lives only here, only while the file is read. Its only
// import is the pure model.
import { FILE_PROBLEMS, parseWorkoutFile, previewWorkouts } from '../utils/routeParse.js'

const SUMMARY_KEYS = ['sport', 'sportNamed', 'startedAt', 'endedAt', 'distance', 'moving', 'elevation', 'hr', 'hrMax', 'cadence', 'cadenceUnit', 'calories', 'points']

// The figures, and nothing else, of a summary.
function pickSummary(s) {
  const out = {}
  for (const k of SUMMARY_KEYS) {
    const v = s?.[k]
    out[k] = v === undefined ? null : v
  }
  return out
}

// A route in its stored shape only.
function pickRoute(r) {
  if (!r || typeof r.polyline !== 'string') return null
  return Number.isInteger(r.trimmed) ? { polyline: r.polyline, trimmed: r.trimmed } : { polyline: r.polyline }
}

/** One file's previews (also run on the main thread where a worker can't be: routeFiles.js). */
export function previewFile(input, { sport = null, routes = null } = {}) {
  try {
    const parsed = parseWorkoutFile(input)
    const workouts = previewWorkouts(parsed, { sport, routes }).map((w) => ({
      index: w.index,
      summary: pickSummary(w.summary),
      sourceId: w.sourceId ?? null,
      rkey: w.rkey ?? null,
      problem: w.problem ?? null,
      route: pickRoute(w.route),
    }))
    return { workouts }
  } catch (e) {
    return { problem: e?.code && FILE_PROBLEMS[e.code] ? e.code : 'damaged' }
  }
}

// In a worker (not when the main thread imports this for its fallback).
const inWorker = typeof self !== 'undefined' && typeof self.postMessage === 'function' && typeof window === 'undefined' && typeof document === 'undefined'
if (inWorker) {
  self.onmessage = (ev) => {
    const { id, ping, input, sport, routes } = ev.data || {}
    // The sheet's first message: the worker loaded and answers.
    if (ping) {
      self.postMessage({ pong: true })
      return
    }
    self.postMessage({ id, ...previewFile(input, { sport, routes }) })
  }
}
