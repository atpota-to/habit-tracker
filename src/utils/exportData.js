// Client-side data export. Your records already live in your own PDS — these
// helpers just serialize what the store holds into a local download.

import { fromStored } from './scale.js'
import { substrateOf } from '../constants/kinds.js'
import { gameSessionTotal } from './analytics.js'
import { cricketState } from './cricket.js'
import { resolveMilestones, stepsInOrder } from './project.js'
import { figureUnit, isMeasured, storedToDisplayNumber } from './figures.js'
import { privateFieldKeys, privatePartsHold, publicRow, publicValueOf, routeHold, unjoinRow } from './fieldPrivacy.js'
import { isMovingField } from './workout.js'
import { markOver } from './limits.js'

export function downloadFile(filename, mime, content) {
  const blob = new Blob([content], { type: mime })
  const url = URL.createObjectURL(blob)
  const a = document.createElement('a')
  a.href = url
  a.download = filename
  document.body.appendChild(a)
  a.click()
  a.remove()
  URL.revokeObjectURL(url)
}

const slug = (s) =>
  String(s || 'tracker')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 60) || 'tracker'

// A spreadsheet runs a cell opening with one of these (their wide forms and
// a tab too) as a formula; an apostrophe before it makes it the text it is.
const FORMULA = /^[=+\-@\t\r\n＝＋－＠]/
const NUMBER = /^[+-]?(\d+\.?\d*|\.\d+)(e[+-]?\d+)?$/i

function csvCell(v) {
  const raw = v == null ? '' : String(v)
  const s = FORMULA.test(raw) && !NUMBER.test(raw) ? `'${raw}` : raw
  return /[",\r\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s
}

// Local wall-clock time (HH:MM:SS) from an ISO timestamp, matching the date
// column (a local civil date). Always 24-hour, whatever the app shows times in
// (utils/timeOfDay.js): a file is read by other programs.
const localTime = (iso) => (iso ? new Date(iso).toTimeString().slice(0, 8) : '')

// A measured figure in the exporter's unit (D-25), float noise stripped but
// never rounded to the screen's places: a spreadsheet keeps the precision.
const csvNum = (n) => (n == null ? '' : Number(Number(n).toPrecision(12)))

// The decimals a game's score is stored at: the scored round field's own
// scale, 0 for a round count (trackerStore#scoringScale, utils/game.js#scoreScale).
function gameScale(v) {
  const sc = v.scoring || null
  if (!sc?.key || sc.aggregation === 'count') return 0
  return (v.roundFields || []).find((f) => f?.key === sc.key)?.scale || 0
}

// One CSV per tracker, columns shaped by substrate: Number is one row/day of
// real (unscaled) values; Time is one row per session (whole seconds, scale 0
// by definition — no unscaling); List is a text timeline; Dataset spreads its
// fields into dynamic columns (each unscaled by its own field scale); Game is
// one row per match (who against, the result, both scores as real values
// from the rounds, the round count); Project lists its milestones (there are
// no entries — the milestones ARE the data), in the order they are drawn, a
// linked step's `done` derived from its tracker's goal (never stored) when
// `ctx` ({ trackers, entriesByTracker }) is given. A measured tracker or
// column (D-24, D-25) is in the exporter's units (their own pin, else their
// system's), the unit named in its column head; a free-text one is as stored.
// A form's rows are the owner's joined ones (D-26, P8.3), so a private
// column's values are in its own column like any other. A workout (D-28) is
// a form: its moving time is whole seconds as stored, its head saying so
// ("moving (seconds)"), and its distance in the unit its sport reads (a
// swim's "distance (m)").
// The JSON exports below are the raw records. Pure: returns the CSV text.
export function trackerCsv(tracker, entries, ctx = null) {
  const substrate = substrateOf(tracker)
  const v = tracker.value || {}
  let head
  let rows

  if (substrate === 'time') {
    head = ['date', 'startedAt', 'endedAt', 'durationSeconds', 'category', 'note']
    rows = (entries || []).map((e) => {
      const ev = e.value || {}
      return [ev.date, ev.startedAt || ev.createdAt || '', ev.endedAt || '', ev.value ?? '', ev.choice || '', ev.note || '']
    })
  } else if (substrate === 'list') {
    head = ['date', 'time', 'title', 'text', 'choice']
    rows = (entries || []).map((e) => {
      const ev = e.value || {}
      return [ev.date, localTime(ev.createdAt), ev.title || '', ev.note || '', ev.choice || '']
    })
  } else if (substrate === 'dataset') {
    const fields = v.fields || []
    const keys = fields.map((f) => f.key)
    const scaleByKey = Object.fromEntries(fields.map((f) => [f.key, f.scale || 0]))
    const measured = new Set(keys.filter((k) => isMeasured(tracker, { field: k })))
    const seconds = new Set(fields.filter((f) => isMovingField(tracker, f) && (f.unit || 's') === 's' && !f.scale).map((f) => f.key))
    head = ['date', 'time', ...keys.map((k) => (measured.has(k) ? `${k} (${figureUnit(tracker, { field: k })})` : seconds.has(k) ? `${k} (seconds)` : k)), 'note']
    rows = (entries || []).map((e) => {
      const ev = e.value || {}
      const byKey = Object.fromEntries((ev.fields || []).map((fv) => [fv.key, fv]))
      const cells = keys.map((k) => {
        const fv = byKey[k]
        if (!fv) return ''
        if (fv.value != null) return measured.has(k) ? csvNum(storedToDisplayNumber(tracker, fv.value, { field: k })) : fromStored(fv.value, scaleByKey[k] || 0)
        return fv.text ?? fv.choice ?? ''
      })
      return [ev.date, localTime(ev.createdAt), ...cells, ev.note || '']
    })
  } else if (substrate === 'game') {
    const cricket = v.entryMode === 'cricket'
    const scoring = v.scoring || null
    const scale = gameScale(v)
    const versus = v.format !== 'solo'
    const real = (n) => (n == null || !Number.isFinite(n) ? '' : Number(n.toFixed(Math.max(0, scale))))
    head = ['date', 'startedAt', 'endedAt', 'opponent', 'result', 'score', 'opponentScore', 'rounds', 'note']
    rows = (entries || []).map((e) => {
      const ev = e.value || {}
      let mine = null
      let opp = null
      if (cricket) {
        const cs = cricketState(e)
        mine = cs.mine.points
        opp = versus ? cs.opp.points : null
      } else if (scoring?.key || scoring?.aggregation === 'count') {
        mine = gameSessionTotal(e, scoring, { side: 'mine', scale })
        opp = versus ? gameSessionTotal(e, scoring, { side: 'opp', scale }) : null
      }
      return [ev.date, ev.startedAt || ev.createdAt || '', ev.endedAt || '', ev.opponent || '', ev.result || '', real(mine), real(opp), (ev.rounds || []).length, ev.note || '']
    })
  } else if (substrate === 'project') {
    head = ['title', 'done', 'linkedTrackerUri']
    // A linked step stores no `done` (the store strips it): read it as the page does.
    const steps = ctx ? resolveMilestones(tracker, ctx.trackers || [], ctx.entriesByTracker || {}, ctx.now, { partsState: ctx.partsState }) : v.milestones || []
    rows = stepsInOrder(steps).map((m) => [m.title || '', m.done ? 'true' : '', m.trackerUri || ''])
  } else if (isMeasured(tracker)) {
    // a measured number: the exporter owns it, so their pin applies
    const u = figureUnit(tracker)
    head = ['date', `value (${u})`, 'unit', 'note', 'auto', 'backfill']
    rows = (entries || []).map((e) => {
      const ev = e.value || {}
      return [ev.date, csvNum(storedToDisplayNumber(tracker, ev.value || 0)), u, ev.note || '', ev.auto ? 'true' : '', ev.backfill ? 'true' : '']
    })
  } else {
    // number
    const scale = v.scale || 0
    head = ['date', 'value', 'unit', 'note', 'auto', 'backfill']
    rows = (entries || []).map((e) => {
      const ev = e.value || {}
      return [ev.date, fromStored(ev.value || 0, scale), v.unit || '', ev.note || '', ev.auto ? 'true' : '', ev.backfill ? 'true' : '']
    })
  }

  return [head, ...rows].map((r) => r.map(csvCell).join(',')).join('\n')
}

// The one-tracker spreadsheet download (tracker settings, More). `ctx` as trackerCsv's.
export function exportTrackerCsv(tracker, entries, ctx = null) {
  downloadFile(`${slug(tracker?.value?.name)}.csv`, 'text/csv;charset=utf-8', trackerCsv(tracker, entries, ctx))
}

// The one-tracker JSON document (pure; the download below writes it): the
// raw records (tracker + entries) exactly as they live in the PDS. A form
// row with private values (D-26, P8.3) is two records, so each entry is its
// public record alone (`publicValueOf`) and its private part, from the
// personal space, is listed apart in `parts` by the same rkey. `parts` is
// there only when some row has one, so any other tracker's file is as it was.
export function trackerJsonDocument(tracker, entries, now = new Date()) {
  const list = entries || []
  const parts = list.filter((e) => e?.part).map((e) => ({ rkey: e.part.rkey || e.rkey, value: unjoinRow(e).part }))
  return {
    exportedAt: now.toISOString(),
    tracker: { uri: tracker.uri, value: tracker.value },
    entries: list.map((e) => ({ rkey: e.rkey, value: publicValueOf(e) })),
    ...(parts.length ? { parts } : {}),
  }
}

// The one-tracker JSON download (tracker settings, More).
export function exportTrackerJson(tracker, entries) {
  const doc = trackerJsonDocument(tracker, entries)
  downloadFile(`${slug(tracker.value?.name)}.json`, 'application/json', JSON.stringify(doc, null, 2))
}

// The owner's entries as their public records: a joined form row (D-26) back
// to its public entry, so a private value is only ever in `entryParts`, its
// own record. The same map when no row has a part.
function publicEntries(byTracker) {
  const src = byTracker || {}
  let out = null
  for (const [uri, rows] of Object.entries(src)) {
    if (!Array.isArray(rows) || !rows.some((r) => r?.part)) continue
    if (!out) out = { ...src }
    out[uri] = rows.map(publicRow)
  }
  return out || src
}

// Everything the store holds about the account, as one document (pure; the
// whole-account download below writes it). Every record kind the store
// loads is here: blocks, the progress, referral and profile singletons and
// the running clock included (data-map §4.2 listed them missing). Each entry
// is its public record, and a form row's private part (D-26, P8.3) is in
// `entryParts` beside them, as the store reads it from the personal space.
// `folders` are the public folder records (an area's public members), and an
// area's private part (D-27, P8.4: its whole order, trackers kept in the
// personal space included) is in `folderParts`, read from there too, as are
// the private check-ins and the settings kept there (D-50: this account's
// check-in times among them). What the app limits (D-43) is no part of a
// record, so the store's marks stay out.
export function exportDocument(state = {}, now = new Date()) {
  return {
    exportedAt: now.toISOString(),
    trackers: markOver(state.trackers || [], new Set()),
    entriesByTracker: publicEntries(state.entriesByTracker),
    entryParts: state.entryParts || [],
    folderParts: state.folderParts || [],
    folders: state.folders || [],
    challenges: state.challenges || [],
    participations: state.participations || [],
    follows: state.follows || [],
    likes: state.likes || [],
    blocks: state.blocks || [],
    dashboards: markOver(state.dashboards || [], new Set()),
    widgets: state.widgets || [],
    preferences: state.preferences ?? null,
    profile: state.profile ?? null,
    progress: state.progress ?? null,
    referral: state.referral ?? null,
    runningTimer: state.runningTimer ?? null,
    // The check-in setup singletons, as the two records they are, and every
    // occurrence. What only this device holds (Later, reminders) stays out.
    checkins: state.checkinSetup ?? null,
    privateCheckins: state.privateCheckins ?? null,
    checkinRecords: state.checkinRecords || [],
    privateSettings: state.privateSettings ?? null,
  }
}

const COUNT_WORDS = ['no', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten']
const andNames = (xs) => (xs.length <= 1 ? xs.join('') : `${xs.slice(0, -1).join(', ')} and ${xs[xs.length - 1]}`)

/**
 * Whether Your data's file holds every private value (D-26, P8.3): null when
 * nothing waits (no form outside a space with a private column and rows, or
 * the parts read), else `{ hold, names }`: `hold` 'loading' while this
 * session may still read the parts (the download waits), 'unavailable'
 * where they can't be read on this device (it downloads without them), and
 * `names` the columns held back, by their form ("Ride’s Heart rate").
 * A workout whose routes are private (D-28, P8.6) and that has imported
 * rows (`auto`: only an import carries a route) waits the same way, named
 * "Cycling’s routes". `partsState` is trackerStore#getPartsState's
 * `{ read, reachable }`.
 */
export function accountPartsHold(state = {}, partsState = undefined) {
  let hold = null
  const names = []
  const held = (h) => {
    if (h && hold !== 'loading') hold = h
  }
  for (const t of state.trackers || []) {
    const entries = state.entriesByTracker?.[t?.uri]
    if (!Array.isArray(entries) || !entries.length) continue
    const name = String(t.value?.name || '').trim() || 'Untitled'
    const h = privatePartsHold(t, entries, partsState)
    if (h) {
      held(h)
      for (const k of privateFieldKeys(t)) {
        const label = String((t.value?.fields || []).find((f) => f?.key === k)?.label || '').trim() || k
        names.push(`${name}’s ${label}`)
      }
    }
    const r = entries.some((e) => e?.value?.auto) ? routeHold(t, entries, partsState) : null
    if (r) {
      held(r)
      names.push(`${name}’s routes`)
    }
  }
  return hold && names.length ? { hold, names } : null
}

/**
 * Your data's note while the file can't hold every private value
 * (`accountPartsHold`): "The file waits for Ride’s Heart rate: it’s kept in
 * your private space, which hasn’t loaded yet." or "The file won’t have
 * Ride’s Heart rate: it’s kept in your private space, which isn’t
 * available here." (a workout's "Cycling’s routes: they’re kept…"); more
 * than three names count the columns and name the routes apart ("three
 * columns and Cycling’s routes"); '' otherwise.
 */
export function accountExportNote(held) {
  if (!held?.names?.length) return ''
  const n = held.names.length
  // A workout's routes (D-28) are named apart from the columns, so only
  // columns are ever counted as columns.
  const isRoutes = (x) => String(x).endsWith('’s routes')
  const columns = held.names.filter((x) => !isRoutes(x))
  const routes = held.names.filter(isRoutes)
  const count = (k) => COUNT_WORDS[k] || k
  const cols = n > 3 && columns.length > 1 ? [`${count(columns.length)} columns`] : columns
  const rts = n > 3 && routes.length > 2 ? [`the routes of ${count(routes.length)} workouts`] : routes
  const list = andNames([...cols, ...rts])
  // One column is "it"; a workout's routes are "they".
  const they = n === 1 && !routes.length ? 'it’s' : 'they’re'
  return held.hold === 'loading'
    ? `The file waits for ${list}: ${they} kept in your private space, which hasn’t loaded yet.`
    : `The file won’t have ${list}: ${they} kept in your private space, which isn’t available here.`
}

// Everything the store holds, for a whole-account local backup.
export function exportAllJson(state) {
  const doc = exportDocument(state)
  downloadFile('tracker-data.json', 'application/json', JSON.stringify(doc, null, 2))
}
