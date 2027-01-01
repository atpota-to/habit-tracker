// Import from a file (pure, D-28 decision 4, P8.6): what the import sheet
// (screens/tracker/workout/ImportSheet.jsx) lists and writes, from the
// previews its files were read into (services/routeFiles.js#readWorkoutFiles,
// in a Web Worker over utils/routeParse.js#previewWorkouts: figures, keys and the
// stored-shape route, never a point or a time series).
//
//   importCandidates(tracker, files, { held, rows, trackersByUri, now })
//     → { found, problems }: one line per workout found, newest first (as
//       History reads), with its day, its row's figure, the one note it
//       needs (another sport, already here, already in another tracker) and
//       whether it starts checked; one line per file or workout that can't
//       be imported, in file order (each names its file).
//   importRows(tracker, picked) → the store's input
//       (trackerStore#importWorkouts): rkey, times, the columns the tracker
//       has on, and the route as the tracker's routes say (none when off, a
//       trimmed one when Public, the whole line when private).
//   importPrivacyLine(writeState) → the sheet's one privacy sentence.
//
// "Already here" is a hint read from what this device holds (the snapshot
// included): a workout read as new is never called new (architecture rule
// 9), and re-importing one upserts the same rkey anyway, never a duplicate.
// Another source of the same workout (a FIT of a GPX already imported, a
// run logged by hand, a re-export chosen beside its original) has another
// rkey, so it starts unchecked with its note rather than being written twice.
//
// Pure (architecture rule 10): no DOM, state or clock (`now` is a
// parameter). scripts/check-workout-import.mjs asserts it.

import { clockTime } from './timeOfDay.js'
import { routeDayWords } from './dates.js'
import { importTimes, isPublicRoute, isRouteShape, sameDistance, sameWorkout } from './route.js'
import { fileProblemLine } from './routeParse.js'
import { countWords, getSport, importFields, importSportLine, isWorkout, routeLabel, rowFigure, rowReading, sportOf, WORKOUT_FALLBACK } from './workout.js'
import { routeVisibility } from './fieldPrivacy.js'
import { ROUTES_UNAVAILABLE_NOTE, routePublicWords } from './trackerForm.js'
import { SPACE_COPY } from '../constants/spaces.js'
import { dayWords } from './trackerPage.js'

const isObj = (x) => !!x && typeof x === 'object' && !Array.isArray(x)

/** A workout tracker's sport words (the fallback's for one the app doesn't know). */
const sportWords = (tracker) => sportOf(tracker) || WORKOUT_FALLBACK

// ---- the words ---------------------------------------------------------------------

/** The sheet's title: "Import runs" ("Import workouts" for a sport the app doesn't know). */
export function importTitle(tracker) {
  return `Import ${sportWords(tracker).plural}`
}

/**
 * The list's legend: "2 runs found". Given the list itself (importCandidates's
 * `found`), it counts in the neutral noun when any of them is another sport
 * or names one the app doesn't know (workout.js#importSportLine: "This is a
 * ride."), so a count is never false: "3 workouts found" over a run and a
 * ride on Running. A bare count reads in the tracker's sport.
 */
export function foundWords(found, tracker) {
  const list = Array.isArray(found) ? found : null
  const n = list ? list.length : found
  const mixed = !!list && list.some((f) => isObj(f) && importSportLine(tracker, f.summary))
  return `${countWords(n, mixed ? WORKOUT_FALLBACK : sportWords(tracker))} found`
}

/** The commit button: "Import 2 runs" ("Import runs" with none picked, when it is disabled). */
export function commitWords(k, tracker) {
  return k > 0 ? `Import ${countWords(k, sportWords(tracker))}` : importTitle(tracker)
}

/** The polite status while files are read: "Reading 1 file", "Reading 3 files". */
export function readingWords(n) {
  const k = Math.max(1, Math.round(Number(n) || 0))
  return `Reading ${k} ${k === 1 ? 'file' : 'files'}`
}

/** The toast once they are written: "Imported 2 runs". */
export function importedWords(k, tracker) {
  return `Imported ${countWords(k, sportWords(tracker))}`
}

/** The chooser's words: "Choose files", then "Choose more files". */
export function chooseWords(hasFiles) {
  return hasFiles ? 'Choose more files' : 'Choose files'
}

/** The sheet's description: what it takes. */
export const IMPORT_DESCRIPTION = 'GPX or FIT files, several at once.'

/** Said while routes wait for the private space (the commit waits too). */
export const IMPORT_WAITING_WORDS = 'Waiting for your private space.'

/** Said when the store wrote nothing (every workout skipped). */
export const IMPORT_NOTHING_WORDS = 'Nothing was imported. Try again.'

// A workout in a file that can't be imported, by importProblem's code.
const WORKOUT_PROBLEMS = Object.freeze({
  'no-start': ['it has no start time', 'they have no start time'],
  'no-figures': ['it has no distance or time', 'they have no distance or time'],
})

/**
 * The line for the workouts of one file that can't be imported:
 * "Couldn’t import a workout in plan.gpx: it has no start time.",
 * "Couldn’t import 2 workouts in rides.fit: they have no distance or time."
 */
export function workoutProblemLine(name, code, n = 1) {
  const why = typeof code === 'string' && Object.prototype.hasOwnProperty.call(WORKOUT_PROBLEMS, code) ? WORKOUT_PROBLEMS[code] : WORKOUT_PROBLEMS['no-figures']
  const who = String(name || '').trim() || 'this file'
  const k = Math.max(1, Math.round(Number(n) || 1))
  return k === 1 ? `Couldn’t import a workout in ${who}: ${why[0]}.` : `Couldn’t import ${k} workouts in ${who}: ${why[1]}.`
}

/**
 * The sheet's one privacy sentence, as a PrivacyNote takes it: { kind,
 * text, notEncrypted? }, or null (routes off, or a tracker in a space: no
 * route is written, so the sheet says nothing). `writeState` is
 * trackerStore#routeWriteState's: 'public', 'private', 'unavailable'
 * (private routes where the part can't be written: none is saved),
 * 'loading' (waiting for the private space), null. `kind` 'note' is a plain
 * line, no icon.
 */
export function importPrivacyNote(writeState) {
  if (writeState === 'public') return { kind: 'public', text: routePublicWords() }
  if (writeState === 'private') return { kind: 'space', text: 'Routes are kept in your private space.', notEncrypted: SPACE_COPY.notEncrypted }
  if (writeState === 'unavailable') return { kind: 'note', text: ROUTES_UNAVAILABLE_NOTE }
  if (writeState === 'loading') return { kind: 'note', text: IMPORT_WAITING_WORDS }
  return null
}

/** importPrivacyNote's words as one string (the not-encrypted sentence after a private one), or null. */
export function importPrivacyLine(writeState) {
  const n = importPrivacyNote(writeState)
  if (!n) return null
  return n.notEncrypted ? `${n.text} ${n.notEncrypted}` : n.text
}

// ---- the list -----------------------------------------------------------------------

// A row's figures as an import compares them: { startedAt (null for a row
// logged by hand, which asks no start), date, distance (metres) }.
function rowShape(tracker, row) {
  const v = row?.value || {}
  const r = rowReading(tracker, row)
  return { startedAt: v.startedAt || null, date: v.date || null, distance: r?.distance ?? null }
}

// Is a row this found workout? One with a start: sameWorkout (within 60 s
// and 2 %). One logged by hand (no start): the same local day and a
// distance within 2 % (a manual row with no distance is never matched).
function rowIsWorkout(shape, workout) {
  if (shape.startedAt) return sameWorkout(shape, workout)
  return !!shape.date && shape.date === workout.date && sameDistance(shape.distance, workout.distance)
}

// A Map of rkey → tracker uri from what the store holds (heldEntryRkeys), or an object of the same.
function holderOf(held, rkey) {
  if (!rkey || !held) return null
  if (typeof held.get === 'function') return held.get(rkey) ?? null
  if (isObj(held)) return held[rkey] ?? null
  return null
}

function nameOf(trackersByUri, uri) {
  const t = !trackersByUri ? null : typeof trackersByUri.get === 'function' ? trackersByUri.get(uri) : trackersByUri[uri]
  return String(t?.value?.name || '').trim() || 'another tracker'
}

/**
 * The workouts the files hold, as the sheet lists them, newest first by
 * their start (History's order; two that start together keep file order).
 * `files` is
 * readWorkoutFiles's answer: [{ name, workouts?: previewWorkouts's [{
 * summary, sourceId, rkey, problem, route }], problem?: a FILE_PROBLEMS
 * code }]. opts: { held (trackerStore#heldEntryRkeys: Map<rkey,
 * trackerUri>), rows (this tracker's rows as the store holds them), trackersByUri
 * (for the name of the tracker another workout is already in), now }.
 *
 * → { found: [{ id (the rkey), fileName, day, time, label, figure, note,
 *     already: 'here' | 'elsewhere' | 'listed' | null, elsewhereName?,
 *     checked, disabled, route?: { polyline, trimmed?, label }, summary,
 *     startedAt, endedAt }], problems: [line] }
 *
 * `note` is the one line a row needs: "Already in Cycling." (held by another
 * tracker: disabled, never written here), else the sport's line ("This is a
 * ride.", workout.js#importSportLine), else "Already here." (this tracker
 * holds its rkey, or a row of it with a start is the same workout,
 * route.js#sameWorkout: within 60 s and 2 %, or a row logged by hand, with
 * no start, is on the same day within 2 % of its distance), else "Also in
 * pauses.gpx." (the same workout, by sameWorkout, is listed above it from
 * that file under another key: a GPX and its re-export, a GPX and a FIT of
 * one run; `already` 'listed'); a row with a note, or listed twice, starts
 * unchecked. `label` is the day, with the start time when
 * two found share it. A workout found twice under one key (the same file
 * chosen again) is listed once.
 * `route` is the drawing's, only when the preview carries one, its name in
 * the file's sport when the app knows it ("Route of the ride on Thursday").
 */
export function importCandidates(tracker, files, { held = null, rows = [], trackersByUri = null, now = new Date() } = {}) {
  const found = []
  const problems = []
  if (!isWorkout(tracker)) return { found, problems }
  const own = tracker?.uri || null
  const shapes = (Array.isArray(rows) ? rows : []).map((r) => rowShape(tracker, r))
  const ownRkeys = new Set((Array.isArray(rows) ? rows : []).map((r) => r?.rkey).filter(Boolean))
  const seen = new Set()
  for (const file of Array.isArray(files) ? files : []) {
    if (!isObj(file)) continue
    const name = String(file.name || '').trim()
    if (file.problem) {
      problems.push(fileProblemLine(name, file.problem))
      continue
    }
    const cant = new Map()
    for (const w of Array.isArray(file.workouts) ? file.workouts : []) {
      if (!isObj(w)) continue
      const times = w.problem ? null : importTimes(w.summary, { now })
      if (w.problem || !times || !w.rkey) {
        const code = w.problem || 'no-start'
        cant.set(code, (cant.get(code) || 0) + 1)
        continue
      }
      if (seen.has(w.rkey)) continue
      seen.add(w.rkey)
      const fields = importFields(tracker, w.summary)
      // Read in the file's sport when the app knows it and it isn't the
      // tracker's ("24.6 km · 55:00 · 26.8 km/h" for a ride found on Running:
      // its own speed, not a run's pace); the stored figures are the same.
      const fileSport = getSport(w.summary?.sport) && w.summary.sport !== tracker?.value?.sport ? w.summary.sport : null
      const reader = fileSport ? { ...tracker, value: { ...tracker.value, sport: fileSport } } : tracker
      const figure = rowFigure(reader, { value: { fields } }) || ''
      const holder = holderOf(held, w.rkey)
      const shape = { startedAt: times.startedAt, date: times.date, distance: w.summary?.distance ?? null }
      let already = null
      let elsewhereName
      if (holder && holder !== own) {
        already = 'elsewhere'
        elsewhereName = nameOf(trackersByUri, holder)
      } else if ((holder && holder === own) || ownRkeys.has(w.rkey) || shapes.some((s) => rowIsWorkout(s, shape))) {
        already = 'here'
      }
      const sportLine = importSportLine(tracker, w.summary)
      const note = already === 'elsewhere' ? `Already in ${elsewhereName}.` : sportLine || (already === 'here' ? 'Already here.' : null)
      const day = dayWords(times.date, now)
      const item = {
        id: w.rkey,
        fileName: name,
        date: times.date,
        day,
        time: clockTime(times.startedAt),
        label: day,
        figure,
        note,
        already,
        checked: !note,
        disabled: already === 'elsewhere',
        summary: w.summary,
        startedAt: times.startedAt,
        endedAt: times.endedAt,
      }
      if (already === 'elsewhere') item.elsewhereName = elsewhereName
      if (isRouteShape(w.route)) {
        const distance = rowReading(reader, { value: { fields } })?.distanceText || ''
        // Named for what the file says it is ("Route of the ride…" on a ride
        // found in a run's file), its day in the words every route's name uses
        // (dates.js#routeDayWords: "on Thursday"), not the line's "Thu 15".
        const named = getSport(w.summary?.sport) ? w.summary.sport : tracker
        item.route = { polyline: w.route.polyline, ...(w.route.trimmed !== undefined ? { trimmed: w.route.trimmed } : {}), label: routeLabel(named, { day: routeDayWords(times.date, now), distance }) }
      }
      found.push(item)
    }
    for (const [code, n] of cant) problems.push(workoutProblemLine(name, code, n))
  }
  // Newest first, as History reads (sort is stable: two that start together
  // keep file order).
  const at = (f) => {
    const t = Date.parse(f.startedAt)
    return Number.isFinite(t) ? t : -Infinity
  }
  found.sort((a, b) => at(b) - at(a))
  // The same workout found twice in these files under two keys (a GPX and
  // its re-export, a GPX and a FIT of one run: route.js#sameWorkout): the one
  // listed lower reads "Also in pauses.gpx.", naming the file of the one
  // above, and starts unchecked, so what starts checked writes it once.
  for (let i = 1; i < found.length; i++) {
    const f = found[i]
    if (f.already) continue
    const shape = { startedAt: f.startedAt, distance: f.summary?.distance ?? null }
    const twin = found.slice(0, i).find((g) => sameWorkout({ startedAt: g.startedAt, distance: g.summary?.distance ?? null }, shape))
    if (!twin) continue
    f.already = 'listed'
    if (!f.note) f.note = `Also in ${String(twin.fileName || '').trim() || 'another file'}.`
    f.checked = false
  }
  // Two found on one day are told apart by their start.
  const perDay = new Map()
  for (const f of found) perDay.set(f.date, (perDay.get(f.date) || 0) + 1)
  for (const f of found) if (perDay.get(f.date) > 1 && f.time) f.label = `${f.day}, ${f.time}`
  return { found, problems }
}

/**
 * The store's input for the workouts picked (importCandidates's `found`
 * items, or previews with { rkey, summary, route }): [{ rkey, startedAt,
 * endedAt, fields, route? }], `fields` only the columns the tracker has on
 * (workout.js#importFields: no `value`), `route` exactly { polyline,
 * trimmed? } as the tracker's routes say now (fieldPrivacy.js#routeVisibility):
 * none when off or in a space, a trimmed one (route.js#isPublicRoute) when
 * Public, the whole line when private. A disabled item (already in another
 * tracker) and one with no start or no figure are left out.
 */
export function importRows(tracker, picked) {
  if (!isWorkout(tracker)) return []
  const rv = routeVisibility(tracker)
  const out = []
  for (const p of Array.isArray(picked) ? picked : []) {
    if (!isObj(p) || p.disabled) continue
    const rkey = p.rkey || p.id
    const times = importTimes(p.summary || { startedAt: p.startedAt, endedAt: p.endedAt })
    if (typeof rkey !== 'string' || !rkey || !times) continue
    const fields = importFields(tracker, p.summary)
    if (!fields.length) continue
    const row = { rkey, startedAt: times.startedAt, endedAt: times.endedAt, fields }
    const r = p.route
    const route = isObj(r) ? { polyline: r.polyline, ...(r.trimmed !== undefined ? { trimmed: r.trimmed } : {}) } : null
    if (rv === 'public' && route && isPublicRoute(route)) row.route = route
    else if (rv === 'private' && route && isRouteShape({ polyline: route.polyline })) row.route = { polyline: route.polyline }
    out.push(row)
  }
  return out
}

/* ---- the files being read --------------------------------------------------- */

/**
 * The sheet's reads: `reads`, the files' answers in the order read, and one
 * ticket per read in flight, so a read of every file again (the routes
 * setting changed) neither hides one of more files still running nor drops
 * one that answered before it. Pure: each step gives a new state.
 */
export const EMPTY_READS = Object.freeze({ reads: [], outstanding: [], generation: 0, last: 0, fresh: 0 })

/** Begins a read of `count` files: more of them, or with `replace` every file held, which drops the answers still to come. */
export function beginRead(state, count, { replace = false } = {}) {
  const generation = state.generation + (replace ? 1 : 0)
  const ticket = { id: state.last + 1, generation, count, replace }
  return { state: { ...state, generation, last: ticket.id, outstanding: [...state.outstanding, ticket], fresh: replace ? 0 : state.fresh }, ticket }
}

/** Takes a read's answers; the same reads when it is stale (every file was read again since). */
export function finishRead(state, ticket, results) {
  if (!state.outstanding.some((t) => t.id === ticket.id)) return state
  const next = { ...state, outstanding: state.outstanding.filter((t) => t.id !== ticket.id) }
  if (ticket.generation !== state.generation) return next
  // Files chosen since a read again began may have answered first: they stay, after its own.
  const kept = ticket.replace ? state.reads.slice(state.reads.length - state.fresh) : state.reads
  return { ...next, reads: ticket.replace ? [...results, ...kept] : [...kept, ...results], fresh: state.fresh + results.length }
}

/** How many files are being read. */
export function readsPending(state) {
  return state.outstanding.reduce((n, t) => (t.generation === state.generation ? n + t.count : n), 0)
}
