// Pure view helpers for the HOME area — the Tracks multitrack, the Log, the
// Ledger and the Mark sheet (docs/multitrack.md §G, §F, §H).
//
// PRESENTATION ONLY. Nothing here writes: it reads a tracker + its entries and
// returns the numbers a screen needs to draw or the argument a store call
// wants. Derivation lives in `utils/goals.js`, `utils/metrics.js`,
// `utils/analytics.js` and `utils/timeline.js`; this module only composes them.
// It imports no store, no service and no component.

import { fromStored, toStored } from './scale.js'
import { substrateOf, inputMethodOf } from '../constants/kinds.js'
import { deriveGoalStatus } from './goals.js'
import { todayValueScaled, allTimeMaxScaled } from './metrics.js'
import { hasConnection } from './connection.js'
import { dayKey, dayName, hoursMins, keptOn, paceFor } from './timeline.js'
import { formatNum } from './format.js'

/* ==========================================================================
   The zoom words (§G "Tracks", Week.dc.html's 40px row)
   ========================================================================== */

export const ZOOM_WORDS = [
  { id: 'day', label: 'Day' },
  { id: 'week', label: 'Week' },
  { id: 'year', label: 'Year' },
]

/* ==========================================================================
   The armed time track — which clock the Record button starts
   ========================================================================== */

// Device-local, per DID: which time track this person last put on the clock.
// It is a convenience, not data — it never leaves the browser.
export const LAST_CLOCK_KEY = 'tracker-last-clock'

function readMap() {
  if (typeof localStorage === 'undefined') return {}
  try {
    const raw = localStorage.getItem(LAST_CLOCK_KEY)
    const parsed = raw ? JSON.parse(raw) : null
    return parsed && typeof parsed === 'object' ? parsed : {}
  } catch {
    return {}
  }
}

/** The tracker uri this DID last recorded against, or null. */
export function readLastClock(did) {
  if (!did) return null
  const v = readMap()[did]
  return typeof v === 'string' ? v : null
}

/** Remember the track a clock was started on (best effort; private mode is fine). */
export function writeLastClock(did, uri) {
  if (!did || !uri || typeof localStorage === 'undefined') return
  try {
    localStorage.setItem(LAST_CLOCK_KEY, JSON.stringify({ ...readMap(), [did]: uri }))
  } catch {
    /* storage disabled — the armed track just does not survive a reload */
  }
}

/* ==========================================================================
   The clock
   ========================================================================== */

/** Whole seconds since an ISO start. */
export function elapsedSeconds(startedAt, now = Date.now()) {
  const t = Date.parse(startedAt || '')
  if (!Number.isFinite(t)) return 0
  return Math.max(0, Math.floor((now - t) / 1000))
}

/** '0:42' — the transport's reading (§I: a figure, never the word "recording"). */
export const clockReading = (secs) => hoursMins(secs)

/* ==========================================================================
   Lane input — which mechanic a track's today column accepts (§E.4)
   ========================================================================== */

/**
 * The input method the today column of a lane accepts, or null when the lane
 * takes none (a connected track logs itself, an archived one refuses, and only
 * `number` has a per-day figure to set).
 */
export function laneInputFor(tracker) {
  if (!tracker || tracker.value?.archivedAt) return null
  if (substrateOf(tracker) !== 'number') return null
  if (hasConnection(tracker)) return null
  const input = inputMethodOf(tracker) || 'value'
  // The lexicon still lists the retired 'timer' input; old records read as value.
  return input === 'timer' ? 'value' : input
}

/**
 * The scaled-integer bounds the today column drags over, or null when it takes
 * no input. Explicit guardrails win (`value.entry.min/max/step` are the
 * track's own hard bounds); otherwise the lane spans a comfortable range around
 * the goal target and the biggest figure ever logged.
 */
export function laneScrub(tracker, entries) {
  const input = laneInputFor(tracker)
  if (!input) return null
  const v = tracker.value || {}
  const scale = v.scale || 0
  const today = todayValueScaled(entries)
  const value = today == null ? 0 : today

  if (input === 'toggle') return { input, value, min: 0, max: 1, step: 1, scale }

  if (input === 'rating') {
    const r = v.rating || {}
    const rmin = Number.isFinite(Number(r.min)) ? Number(r.min) : 1
    const rmax = Number.isFinite(Number(r.max)) ? Number(r.max) : 5
    return {
      input,
      value,
      min: toStored(rmin, scale),
      max: toStored(Math.max(rmax, rmin + 1), scale),
      step: toStored(1, scale) || 1,
      scale,
    }
  }

  const cfg = v.entry || {}
  const one = toStored(1, scale) || 1
  const status = deriveGoalStatus(tracker, entries)
  const target = Number.isFinite(status?.target) ? toStored(status.target, scale) : null
  const min = Number.isFinite(cfg.min) ? cfg.min : 0
  let max = Number.isFinite(cfg.max) ? cfg.max : null
  if (max == null) {
    const base = Math.max(target || 0, allTimeMaxScaled(entries) || 0, value || 0, one * 10)
    max = Math.ceil(base * 1.5)
  }
  if (max <= min) max = min + one
  const step =
    input === 'counter'
      ? toStored(Number(cfg.step) > 0 ? Number(cfg.step) : 1, scale) || 1
      : Number.isFinite(cfg.step) && cfg.step > 0
        ? cfg.step
        : Math.max(1, Math.round((max - min) / 100))
  return { input, value, min, max, step, target, scale }
}

/* ==========================================================================
   Folders — the multitrack's 24px divider rows (§G "Tracks")
   ========================================================================== */

/**
 * The tracks in drawing order, cut into folder groups. A group with a null
 * `name` is the ungrouped run and draws no divider. With `folderUri` set only
 * that folder's tracks come back, in one unnamed group (the filter already
 * names it).
 *
 * @returns {Array<{ key: string, name: string|null, tracks: Array }>}
 */
export function groupTracks(trackers, folders, folderUri = null) {
  const live = (trackers || []).filter((t) => !t.value?.archivedAt)
  if (folderUri) {
    const f = (folders || []).find((x) => x.uri === folderUri)
    const members = new Set(f?.value?.members || [])
    return [{ key: 'folder', name: null, tracks: live.filter((t) => members.has(t.uri)) }]
  }
  const groups = []
  const claimed = new Set()
  for (const f of folders || []) {
    const members = f.value?.members || []
    const tracks = members.map((u) => live.find((t) => t.uri === u)).filter(Boolean)
    if (!tracks.length) continue
    for (const t of tracks) claimed.add(t.uri)
    groups.push({ key: f.uri, name: f.value?.name || 'Folder', tracks })
  }
  const rest = live.filter((t) => !claimed.has(t.uri))
  if (rest.length) groups.push({ key: 'ungrouped', name: groups.length ? 'Everything else' : null, tracks: rest })
  return groups
}

/**
 * The archived tracks, newest archive first. `groupTracks` draws the LIVE
 * board and drops these on purpose; the home screen reads them separately so
 * an archived track (and the Unarchive row inside it) stays reachable.
 */
export function archivedTracks(trackers) {
  return (trackers || [])
    .filter((t) => t.value?.archivedAt)
    .slice()
    .sort((a, b) => String(b.value?.archivedAt || '').localeCompare(String(a.value?.archivedAt || '')))
}

/** Does a track's name or description hold every word of the query? */
export function matchesQuery(tracker, query) {
  const q = String(query || '').trim().toLowerCase()
  if (!q) return true
  const hay = `${tracker?.value?.name || ''} ${tracker?.value?.description || ''}`.toLowerCase()
  return q.split(/\s+/).every((w) => hay.includes(w))
}

/** The folder filter's words: All · <folder names>. Empty when there are none. */
export function folderWords(folders) {
  const list = (folders || []).filter((f) => (f.value?.members || []).length > 0)
  if (!list.length) return []
  return [{ id: 'all', label: 'All' }, ...list.map((f) => ({ id: f.uri, label: f.value?.name || 'Folder' }))]
}

/* ==========================================================================
   One entry as a feed item — what LogDetailSheet reads (utils/feed.js shape)
   ========================================================================== */

export function feedItemFor(tracker, entry) {
  if (!tracker || !entry) return null
  const ev = entry.value || {}
  return {
    id: `${tracker.uri}-${entry.rkey || ev.date}`,
    type: 'entry',
    uri: tracker.uri,
    rkey: entry.rkey,
    substrate: substrateOf(tracker),
    inputMethod: inputMethodOf(tracker),
    icon: tracker.value?.icon || '',
    name: tracker.value?.name || 'Untitled',
    date: ev.date,
    createdAt: ev.createdAt || `${ev.date}T12:00:00`,
    value: ev.value,
    title: ev.title || '',
    note: ev.note || '',
    choice: ev.choice || '',
    images: ev.images || [],
    scale: tracker.value?.scale || 0,
    unit: tracker.value?.unit || '',
  }
}

/* ==========================================================================
   The desktop Ledger's month (§F, Desktop-Log.dc.html)
   ========================================================================== */

/** The whole local month an anchor falls in — `ledgerRows` reads start/end only. */
export function monthWindow(anchor = new Date()) {
  const start = new Date(anchor.getFullYear(), anchor.getMonth(), 1)
  const end = new Date(anchor.getFullYear(), anchor.getMonth() + 1, 1)
  return { start, end }
}

const MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December']

/** 'September 2026 · day 19' — the Ledger's caps title. */
export function monthTitle(window, now = new Date()) {
  const d = window?.start || now
  const same = d.getFullYear() === now.getFullYear() && d.getMonth() === now.getMonth()
  return `${MONTHS[d.getMonth()]} ${d.getFullYear()}${same ? ` · day ${now.getDate()}` : ''}`
}

function entriesBetween(entries, from, to) {
  return (entries || []).filter((e) => {
    const d = e?.value?.date
    return d != null && d >= from && d <= to
  })
}

/**
 * The Ledger's double-ruled totals row: one figure per track for the month,
 * plus the share of goal-days kept. Every figure carries its unit and its
 * scope reads from the row's own caps label ("Month").
 */
export function ledgerTotals(trackers, entriesByTracker, { window, now = new Date() } = {}) {
  if (!window) return null
  const from = dayKey(window.start)
  const last = new Date(window.end.getTime() - 86400000)
  const to = dayKey(last)
  const cells = (trackers || []).map((t) => {
    const within = entriesBetween(entriesByTracker?.[t.uri], from, to)
    const substrate = substrateOf(t)
    const scale = t.value?.scale || 0
    const unit = t.value?.unit || ''
    if (substrate === 'time') return hoursMins(within.reduce((n, e) => n + (Number(e.value?.value) || 0), 0))
    if (substrate === 'list') return `${within.length} note${within.length === 1 ? '' : 's'}`
    if (substrate === 'dataset') return `${within.length} session${within.length === 1 ? '' : 's'}`
    if (substrate === 'game') return `${within.length} played`
    if (substrate === 'project') {
      const done = (t.value?.milestones || []).filter((m) => m.done && !m.trackerUri).length
      return `${done} step${done === 1 ? '' : 's'}`
    }
    const input = inputMethodOf(t)
    const reals = within.map((e) => fromStored(Number(e.value?.value) || 0, scale))
    if (input === 'toggle') return `${reals.filter((n) => n > 0).length} kept`
    if (input === 'rating') {
      if (!reals.length) return ''
      const mean = reals.reduce((a, b) => a + b, 0) / reals.length
      return `${mean.toFixed(1)} avg`
    }
    const sum = reals.reduce((a, b) => a + b, 0)
    return `${formatNum(scale > 0 ? Math.round(sum * 10) / 10 : sum)}${unit ? ` ${unit}` : ''}`
  })

  // Kept: the share of goal-days met across the month so far.
  let kept = 0
  let total = 0
  for (let d = new Date(window.start); d < window.end; d = new Date(d.getTime() + 86400000)) {
    const key = dayKey(d)
    if (key > dayKey(now)) break
    const k = keptOn(trackers, entriesByTracker, key, now)
    kept += k.kept
    total += k.total
  }
  return { label: 'Month', cells, kept: total ? `${Math.round((kept / total) * 100)}%` : '' }
}

/** The unit line under a track's name in the Ledger head ("km · pace 2.9"). */
export function ledgerUnit(tracker) {
  const substrate = substrateOf(tracker)
  const pace = paceFor(tracker)
  const scale = tracker.value?.scale || 0
  if (substrate === 'time') return pace ? `h:mm · goal ${hoursMins(pace)}` : 'h:mm'
  if (substrate === 'list') return 'notes'
  if (substrate === 'dataset') return 'rows'
  if (substrate === 'game') return 'matches'
  if (substrate === 'project') return 'steps'
  const input = inputMethodOf(tracker)
  if (input === 'rating') return 'word'
  if (input === 'toggle') return 'kept'
  const unit = tracker.value?.unit || ''
  if (pace) return `${unit ? `${unit} · ` : ''}pace ${formatNum(Math.round(pace * 10) / 10)}`
  return unit || (scale > 0 ? 'figure' : 'count')
}

/* ==========================================================================
   The window's range, and the two kept phrases (§I, Desktop-Timeline.dc.html)
   ========================================================================== */

/**
 * 'Mon 14 – Sun 20' — the span the desktop top bar prints after the window's
 * name ("Week 38 · Mon 14 – Sun 20"). A day or a year names itself, so they
 * return ''.
 */
export function windowRange(zoom, window) {
  if (!window || zoom !== 'week') return ''
  const last = new Date(window.end.getTime() - 86400000)
  return `${dayName(window.start)} – ${dayName(last)}`
}

/**
 * A Log day head's count in the artboard's two voices: a finished day reads
 * '5 of 6 kept', today reads '2 of 6 so far' (Log.dc.html). `keptSummary`
 * writes the past day as '… kept so far', which is a day that is over.
 */
export function keptPhrase(text, today) {
  if (!text) return text
  return today ? text : String(text).replace(/ so far$/, '')
}

/** The same fix over a whole run of `logLines` days. */
export function keptDays(days) {
  return (days || []).map((d) => (d.today ? d : { ...d, kept: keptPhrase(d.kept, false) }))
}

/**
 * The Ledger's cell text without the unit the column head already carries
 * ("6 glasses" under a "glasses · goal 8" head reads "6"; Desktop-Log.dc.html).
 * Only a number track's own unit is stripped — a duration, a rating word and a
 * count keep every word they have.
 */
export function ledgerCells(tracker, cells) {
  if (!tracker) return cells
  const unit = substrateOf(tracker) === 'number' ? String(tracker?.value?.unit || '').trim() : ''
  if (!unit) return cells
  const tail = ` ${unit}`
  return (cells || []).map((c) => (c.text && c.text.endsWith(tail) ? { ...c, text: c.text.slice(0, -tail.length) } : c))
}

const MONTHS_SHORT = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']

/** 'Sep 1 to 20' — the span the Ledger is showing (Desktop-Log.dc.html). */
export function monthSpan(window, now = new Date()) {
  if (!window) return ''
  const start = window.start
  const last = new Date(Math.min(window.end.getTime() - 86400000, now.getTime()))
  return `${MONTHS_SHORT[start.getMonth()]} ${start.getDate()} to ${last.getDate()}`
}
